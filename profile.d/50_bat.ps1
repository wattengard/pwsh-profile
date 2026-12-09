if (-not $ProfileTools.bat) { return }

# Style, paging and theme come from the repo's .config\bat\config, unless BAT_CONFIG_PATH is already set.
if (-not $env:BAT_CONFIG_PATH) {
    $batConfig = Get-ProfileToolConfig 'bat\config'
    if ($batConfig) { $env:BAT_CONFIG_PATH = $batConfig }
    Remove-Variable batConfig
}

function Invoke-Bat {
    <#
    .SYNOPSIS
        bat as a drop-in cat/type with line numbers and git change marks.
    .DESCRIPTION
        Prints files with syntax highlighting, line numbers, git change marks and a filename
        header, in the Catppuccin Mocha theme, without borders or a pager (set in
        .config\bat\config). Piped input and extra arguments are passed through to bat.
    .NOTES
        Requires: bat
        Aliases: cat, type
    #>
    if ($MyInvocation.ExpectingInput) {
        $input | bat @args
    }
    else {
        bat @args
    }
}

function script:Split-LineCountArgs {
    # Pulls head/tail's own options out of the arguments meant for bat: -n N (or the
    # traditional -N) for the line count, and -f for tail's follow mode. A param block would
    # bind bat's flags to them by position, and an advanced function refuses piped input.
    param([object[]]$Arguments)
    $result = @{ Lines = 10; Follow = $false; Rest = [System.Collections.Generic.List[object]]::new() }
    for ($i = 0; $i -lt $Arguments.Count; $i++) {
        $arg = $Arguments[$i]
        $count = 0
        if ("$arg" -match '^-([1-9]\d*)$') {
            $result.Lines = [int]$Matches[1]
        }
        elseif ($arg -ceq '-n' -and $i + 1 -lt $Arguments.Count -and
            [int]::TryParse("$($Arguments[$i + 1])", [ref]$count) -and $count -gt 0) {
            $result.Lines = $count
            $i++
        }
        elseif ($arg -ceq '-f') {
            $result.Follow = $true
        }
        else {
            $result.Rest.Add($arg)
        }
    }
    $result
}

function Get-FileHead {
    <#
    .SYNOPSIS
        The first lines of each file or of piped input, through bat.
    .DESCRIPTION
        Runs bat with --line-range :N (10 lines by default; -n N or -N to change), so the output
        keeps bat's highlighting and style. Several files each get their own first N lines. Other
        arguments are passed through to bat. Shadows Git for Windows' head.exe.
    .NOTES
        Requires: bat
        Aliases: head
    #>
    $opts = Split-LineCountArgs $args
    $rest = $opts.Rest
    if ($MyInvocation.ExpectingInput) {
        $input | bat --line-range ":$($opts.Lines)" @rest
    }
    else {
        bat --line-range ":$($opts.Lines)" @rest
    }
}

function Get-FileTail {
    <#
    .SYNOPSIS
        The last lines of each file or of piped input, through bat.
    .DESCRIPTION
        Runs bat with --line-range -N: (10 lines by default; -n N or -N to change), so the output
        keeps bat's highlighting and style. Several files each get their own last N lines. Other
        arguments are passed through to bat. bat cannot follow a file, so -f prints the last N
        lines and keeps printing what is appended, through Get-Content -Wait and without
        highlighting. Shadows Git for Windows' tail.exe.
    .NOTES
        Requires: bat
        Aliases: tail
    #>
    $opts = Split-LineCountArgs $args
    $rest = $opts.Rest
    if ($opts.Follow) {
        Get-Content -LiteralPath $rest -Tail $opts.Lines -Wait
    }
    elseif ($MyInvocation.ExpectingInput) {
        $input | bat --line-range "-$($opts.Lines):" @rest
    }
    else {
        bat --line-range "-$($opts.Lines):" @rest
    }
}

function Copy-FileToClipboard {
    <#
    .SYNOPSIS
        Copy the text of one or more files to the clipboard, keeping the encoding.
    .DESCRIPTION
        Reads the files through bat without decorations, so the clipboard gets plain text. bat
        only converts UTF-16 files to UTF-8 when it colors the output, so it runs with colors on
        and the color codes are stripped afterwards (literal color codes in a file go too). The
        console output encoding is set to UTF-8 while the output is decoded and restored after.
    .NOTES
        Requires: bat
        Aliases: clipcat
    #>
    param(
        [Parameter(Mandatory, Position = 0, ValueFromRemainingArguments)]
        [string[]]$Path
    )
    $previousEncoding = [Console]::OutputEncoding
    try {
        [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
        $text = & $ProfileTools.bat --style=plain --color=always --paging=never --decorations=always @Path
    }
    finally {
        [Console]::OutputEncoding = $previousEncoding
    }
    if ($LASTEXITCODE -ne 0) { return }
    Set-Clipboard -Value (($text -join [Environment]::NewLine) -replace '\e\[[0-9;]*m')
}

Remove-Alias cat -Force -ErrorAction Ignore
Remove-Alias type -Force -ErrorAction Ignore
Set-Alias -Name cat -Value Invoke-Bat
Set-Alias -Name type -Value Invoke-Bat
Set-Alias -Name head -Value Get-FileHead
Set-Alias -Name tail -Value Get-FileTail
Set-Alias -Name clipcat -Value Copy-FileToClipboard
