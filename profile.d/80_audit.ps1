# Reads "winget list" output into a table of Id -> Version, Available, Source for the given ids.
# The output is a fixed-width table whose header (column names may be localized) sits above a
# line of dashes. Each row is located by its Id and the other columns are read at their offset
# from the Id column, so a name with wide characters before it does not shift them. The
# Available column only exists when some package has an update.
function script:ConvertFrom-AuditWingetList {
    param([string[]]$Lines, [string[]]$Ids)

    $packages = @{}
    $headerIndex = -1
    for ($i = 0; $i -lt $Lines.Count - 1; $i++) {
        if ($Lines[$i + 1] -match '^-{10,}\s*$') { $headerIndex = $i; break }
    }
    if ($headerIndex -lt 0) { return $packages }

    $columns = @([regex]::Matches($Lines[$headerIndex], '\S+') | ForEach-Object Index)
    if ($columns.Count -lt 4) { return $packages }
    $idStart = $columns[1]
    $offsets = @($columns | ForEach-Object { $_ - $idStart })
    $fields = if ($columns.Count -ge 5) { @{ Version = 2; Available = 3; Source = 4 } } else { @{ Version = 2; Source = 3 } }

    $rows = $Lines[($headerIndex + 2)..($Lines.Count - 1)]
    foreach ($id in $Ids | Select-Object -Unique) {
        $pattern = '(?<=\s)' + [regex]::Escape($id) + '(?=\s)'
        foreach ($row in $rows) {
            $m = [regex]::Match($row, $pattern, 'IgnoreCase')
            if (-not $m.Success) { continue }
            $values = @{}
            foreach ($field in $fields.Keys) {
                $column = $fields[$field]
                $start = $m.Index + $offsets[$column]
                $end = if ($column + 1 -lt $offsets.Count) { $m.Index + $offsets[$column + 1] } else { $row.Length }
                $values[$field] = if ($start -lt $row.Length) {
                    $row.Substring($start, [Math]::Min($end, $row.Length) - $start).Trim()
                } else { '' }
            }
            $packages[$id] = [pscustomobject]@{
                Version   = $values.Version
                Available = $values.Available
                Source    = $values.Source
            }
            break
        }
    }
    $packages
}

function Invoke-ProfileAudit {
    <#
    .SYNOPSIS
        Report which optional tools the profile found, and how to install the missing ones.
    .DESCRIPTION
        Reads the tool registry in tools.ps1 and the lookup results from startup. Each missing
        tool is listed with what it does, an install command, and its project page. The report
        reflects what this shell saw when it started, so open a new shell after installing.
        It also warns when micro is installed but EDITOR is set to something else.
    .PARAMETER CheckVersions
        Also ask winget (one "winget list" run) for the installed and latest version of each
        tool. Tools that were not installed with winget are marked as not checkable.
    .PARAMETER Update
        Check versions, list the winget upgrades that would run, and run them after a
        Continue / Cancel prompt. Implies -CheckVersions.
    .PARAMETER PassThru
        Also return one object per tool (Name, Found, Path, Description, Install, Url, and with
        -CheckVersions also WingetId, Version, Available).
    .NOTES
        Requires: winget for -CheckVersions and -Update
        Aliases: audit
    #>
    [CmdletBinding()]
    param([switch]$CheckVersions, [switch]$Update, [switch]$PassThru)

    if ($Update) { $CheckVersions = $true }
    if ($CheckVersions -and -not $global:ProfileTools.winget) {
        Write-Warning 'winget was not found, so versions cannot be checked.'
        $CheckVersions = $false
        $Update = $false
    }

    $packages = @{}
    if ($CheckVersions) {
        $ids = @($global:ProfileToolSpecs | Where-Object { $_.Winget -and $global:ProfileTools[$_.Name] } | ForEach-Object Winget)
        if ($ids) {
            Write-Host "$($PSStyle.Foreground.BrightBlack)Asking winget for installed versions...$($PSStyle.Reset)"
            $previousEncoding = [Console]::OutputEncoding
            [Console]::OutputEncoding = [Text.Encoding]::UTF8
            try {
                $listing = & $global:ProfileTools.winget list --accept-source-agreements --disable-interactivity 2>&1 | ForEach-Object { "$_" }
            }
            finally {
                [Console]::OutputEncoding = $previousEncoding
            }
            $packages = ConvertFrom-AuditWingetList -Lines $listing -Ids $ids
        }
    }

    $results = foreach ($spec in $global:ProfileToolSpecs) {
        $path = $global:ProfileTools[$spec.Name]
        $result = [ordered]@{
            Name        = $spec.Name
            Found       = [bool]$path
            Path        = $path
            Description = $spec.Description
            Install     = $spec.Hint ?? "winget install --id $($spec.Winget) --exact"
            Url         = $spec.Url
        }
        if ($CheckVersions) {
            # Only a row from the winget source can be upgraded; an entry winget merely sees in
            # the installed programs list (no source) came from some other installer.
            $package = $path -and $spec.Winget ? $packages[$spec.Winget] : $null
            $managed = $package -and $package.Source -eq 'winget'
            $result.WingetId = $managed ? $spec.Winget : $null
            $result.Version = $package.Version
            $result.Available = $managed ? $package.Available : $null
        }
        [pscustomobject]$result
    }

    $green = $PSStyle.Foreground.Green
    $red = $PSStyle.Foreground.Red
    $yellow = $PSStyle.Foreground.Yellow
    $dim = $PSStyle.Foreground.BrightBlack
    $reset = $PSStyle.Reset
    $width = ($results.Name | Measure-Object -Property Length -Maximum).Maximum

    # The version column, as plain text (for padding) and colored.
    $versions = @{}
    if ($CheckVersions) {
        foreach ($tool in $results | Where-Object Found) {
            $versions[$tool.Name] = if (-not $tool.WingetId) {
                , ('not from winget, cannot check', $dim)
            }
            elseif ($tool.Available) {
                , ("$($tool.Version) → $($tool.Available)", $yellow)
            }
            else {
                , ("$($tool.Version) latest", $green)
            }
        }
    }
    $versionWidth = ($versions.Values | ForEach-Object { $_[0].Length } | Measure-Object -Maximum).Maximum

    Write-Host "`nProfile tool audit`n"
    foreach ($tool in $results) {
        $name = $tool.Name.PadRight($width)
        if ($tool.Found) {
            $version = if ($versions[$tool.Name]) {
                $text, $color = $versions[$tool.Name]
                "$color$($text.PadRight($versionWidth))$reset  "
            }
            Write-Host "  $green✓$reset $name  $version$dim$($tool.Path)$reset"
        }
        else {
            Write-Host "  $red✗$reset $name  $($tool.Description)"
            Write-Host "      $dim install:$reset $($tool.Install)"
            Write-Host "      $dim    more:$reset $($tool.Url)"
        }
    }

    $found = @($results | Where-Object Found).Count
    Write-Host "`n$found of $($results.Count) tools found."
    if ($found -lt $results.Count) {
        Write-Host 'Fragments that need a missing tool are skipped. Open a new shell after installing.'
    }
    if ($CheckVersions) {
        $outdated = @($results | Where-Object Available | Select-Object -ExpandProperty WingetId -Unique)
        $unchecked = @($results | Where-Object { $_.Found -and -not $_.WingetId }).Count
        $summary = $outdated ? "$($outdated.Count) winget package(s) can be updated" : 'All winget packages are up to date'
        if ($unchecked) { $summary += "; $unchecked tool(s) were not installed with winget and were not checked" }
        Write-Host "$summary."
        if ($outdated -and -not $Update) { Write-Host "Run ${dim}audit -Update$reset to update them." }
    }
    Write-Host ''

    # Settings the profile cannot make for you: warn, and leave the change to the user.
    if ($global:ProfileTools.micro -and $env:EDITOR -notmatch '(?i)(^|[\\/\s"''])micro(-edit\.ps1|\.exe|\.cmd)?("|\s|$)') {
        $current = if ($env:EDITOR) { "'$env:EDITOR'" } else { 'not set' }
        Write-Warning "micro is installed but is not your default editor (EDITOR is $current). Set it with: [Environment]::SetEnvironmentVariable('EDITOR', 'micro', 'User')"
    }

    if ($Update -and $outdated) {
        # Tools that share a package (git and file are both Git.Git) are updated once.
        Write-Host 'These updates would run:'
        foreach ($id in $outdated) {
            $tool = $results | Where-Object WingetId -EQ $id | Select-Object -First 1
            Write-Host "  winget upgrade --id $id --exact   $dim$($tool.Version) → $($tool.Available)$reset"
        }
        Write-Host "${dim}A program that is running (this shell's tools, Claude Code) may fail to update until it is closed.$reset`n"

        if (-not (& $script:ConsoleIO.Interactive)) {
            Write-Warning 'Not an interactive terminal, so nothing was updated.'
        }
        else {
            $answer = Read-ConsoleSelect -Title 'Run these updates?' -Items 'Continue', 'Cancel' -Transient
            if ($answer.Cancelled -or $answer.Index -ne 0) {
                Write-Host 'Cancelled, nothing was updated.'
            }
            else {
                $failed = foreach ($id in $outdated) {
                    Write-Host "`n${yellow}Updating $id$reset"
                    & $global:ProfileTools.winget upgrade --id $id --exact --accept-source-agreements --accept-package-agreements
                    if ($LASTEXITCODE -ne 0) { $id }
                }
                Write-Host ''
                if ($failed) { Write-Warning "winget reported a failure for: $($failed -join ', ')" }
                Write-Host 'Open a new shell to pick up the updated tools.'
            }
        }
    }

    if ($PassThru) { $results }
}

Set-Alias -Name audit -Value Invoke-ProfileAudit
