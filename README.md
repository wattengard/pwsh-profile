# pwsh-profile

A highly opinionated PowerShell 7 profile, organized rc.d style. Take what you like; it is built around one person's habits.

## Install

```powershell
pwsh -File .\install.ps1
```

This backs up any existing `$PROFILE` to `$PROFILE.bak`, then overwrites it with a single line that dot-sources `bootstrap.ps1` from this repo. Use `-WhatIf` to preview.

The line checks that `bootstrap.ps1` exists first. If `$PROFILE` is shared between machines (for example through OneDrive) and the repo is not cloned at that path on this one, you get a warning and a plain PowerShell instead of an error. Clone the repo to the same path (or run `install.ps1` from where you cloned it) to enable the profile there. Note that running `install.ps1` rewrites the shared file with that machine's path.

## Layout

| Path | Purpose |
| --- | --- |
| `install.ps1` | Points `$PROFILE` at `bootstrap.ps1` |
| `bootstrap.ps1` | Dot-sources `config.ps1`, `tools.ps1`, then every `profile.d\*.ps1` in name order |
| `config.ps1` | Every setting with its default, type and allowed values; also applies your local overrides |
| `config.local.ps1` | Your own overrides. Not in the repo (git ignores it), so `git pull` never touches it. Copy `config.local.ps1.example` to start |
| `tools.ps1` | Registry of optional external tools (eza, fzf, ...); detects them and records their paths |
| `profile.d/` | Profile fragments, loaded in order (`00_prompt.ps1`, ...) |
| `.config/` | The tools' own config files, one folder per tool (see [Tool configs](#tool-configs)) |
| `bin/` | Scripts that run outside the profile, such as the `EDITOR` launcher `micro-edit.ps1` |
| `CLAUDE.md` | Working rules and conventions for contributors and Claude Code (fragment layout, testing, commit style) |

## Commands

What the profile adds to the shell. Each one needs the tool in the second column and is skipped without it (see [Optional tools](#optional-tools)).

| Command | Needs | What it does |
| --- | --- | --- |
| `dir` | eza | Compact long listing with icons |
| `cat`, `type` | bat | Syntax-highlighted file view |
| `head`, `tail` | bat | First or last lines of a file or piped input (`-n 20`; `tail -f` follows a file without highlighting) |
| `clipcat` | bat | Copy a file's text to the clipboard, keeping the encoding |
| `cd`, `cdi` | zoxide | `cd` jumps to the best match for a partial name; `cdi` picks from a list (needs fzf) |
| `y` | yazi | File manager that changes to its last directory on quit |
| `micro` | micro | Opens in its own terminal window when run inside Claude Code (where micro stops responding), and waits for it to close; plain micro everywhere else. Call `micro.exe` to skip the wrapper. `EDITOR` gets the same treatment through `bin\micro-edit.ps1`, which is what makes Ctrl+G in Claude Code work |
| `rg` | ripgrep | Search, but declines inside the users folder (see [ripgrep](#ripgrep)) |
| `rgf` | ripgrep, fzf | Live grep: type to re-run `rg`, Enter opens the match in micro |
| `wgs <query>` | winget, fzf | Search winget packages and install the one you pick |
| `dhs <query>` | fzf | Search Docker Hub, pick an image and get its `docker run` (or `podman run`, see `PROFILE_CONTAINER_RUNTIME`) command printed, not run. `dhs --run <query>` runs the picked image instead |
| `tellme <question>` | claude | Terse one-shot answer from Claude (see [tellme](#tellme)) |
| `cld [profile] [args]` | claude | Start Claude Code with its config folder switched, for several subscriptions: `cld` uses `$HOME\.claude`, `cld work` uses `$HOME\.claude-work`. Other arguments go to claude (`cld work --resume`) |
| `cpath <file>` | | Copy the full path of a file or folder to the clipboard |
| `cfg` | | Interactive settings screen (see [Changing settings from the shell](#changing-settings-from-the-shell)) |
| `banner` | | Show the startup banner (PowerShell logo and system info) |
| `audit` | | Report missing optional tools with install hints, check and update winget versions (see [Audit](#audit)) |

Key bindings are listed under [Key bindings](#key-bindings).

## Configuration

Settings are environment variables with defaults, defined in `config.ps1`. Do not edit that file to change your own settings, because pulling updates would overwrite them. Put overrides in `config.local.ps1` instead:

```powershell
Copy-Item config.local.ps1.example config.local.ps1
```

Keep only the lines you want, one per setting, in the form `$env:NAME = 'value'`:

```powershell
$env:PROFILE_ICONS = 'plain'
$env:PROMPT_GIT_MESSAGE_WIDTH = '100'
```

`config.local.ps1` is applied on every load, so editing or removing a line and reloading the profile (`. $PROFILE`) takes effect, and a new default from a `git pull` reaches everything you have not overridden. Precedence, highest first: `config.local.ps1`, then a value in the environment when the shell started, then the default. A value typed into a running session (`$env:PROMPT_GIT_MESSAGE = '0'`) wins until you reload. A broken `config.local.ps1` produces a warning and the defaults still apply.

### Changing settings from the shell

You do not have to edit the file by hand. These commands create and update `config.local.ps1` for you, leave anything else in it untouched, and apply the change to the running shell straight away:

| Command | What it does |
| --- | --- |
| `cfg` (`Edit-ProfileConfig`) | Interactive settings screen. `Up`/`Down` choose a setting, `Enter` changes it (a toggle flips, a choice opens a list, a number opens a spinner), `D` resets it to the default, `Esc` leaves |
| `Get-ProfileConfig [name]` | Lists settings with their value, default and where the value comes from (`default`, `local`, `session` or `environment`). Accepts wildcards |
| `Set-ProfileConfig NAME VALUE` | Sets one setting. The value is validated first, and Tab completes names and values. `-Reset` (or setting the default) removes the line so it follows the default again. Supports `-WhatIf` |

A setting that is back on its default is not written to the file, so `config.local.ps1` only ever lists what you changed.

| Variable | Default | Purpose |
| --- | --- | --- |
| `PROMPT_GIT_MESSAGE` | `1` | Show the current commit subject, right-aligned on the first prompt line (`0` to disable) |
| `PROMPT_GIT_MESSAGE_WIDTH` | `72` | Max characters of the subject before it is cut with `…`. It is also cut to fit next to the path and branch, and left out when fewer than 12 characters would fit |
| `PROMPT_GIT_STATE` | `1` | Show working tree state after the branch: staged, modified, untracked, conflicts, ahead/behind (`0` to disable) |
| `PROMPT_GIT_STATE_TIMEOUT_MS` | `150` | How long the prompt waits for `git status` before showing the last known state |
| `PROMPT_TAB_TITLE` | `1` | Set the terminal tab title: the prompt's path outside a git repo, `repo (branch state)` inside one, e.g. `pwsh-profile (main ↑1 ✎ ?)` (`0` to disable). State uses plain Unicode (`✕` conflicts, `↑n`/`↓n` ahead/behind, `✓` staged, `✎` modified, `?` untracked) and follows `PROMPT_GIT_STATE` |
| `PROFILE_BANNER` | `1` | Show the PowerShell logo with user, PowerShell and OS versions, uptime and current directory when an interactive shell starts (`0` to disable). Needs a truecolor terminal; the glyphs follow `PROFILE_ICONS`. `banner` shows it on demand either way |
| `PROFILE_CONTAINER_RUNTIME` | `docker` | Runtime named in the command the Docker Hub picker (`dhs`) prepares: `docker` or `podman`. Podman gets fully qualified image names (`docker.io/library/nginx`), since it does not assume Docker Hub for short names. Applies immediately |
| `PROFILE_ICONS` | `nerd` | Icon style: `nerd` uses Nerd Font glyphs in the prompt, `dir` (eza) and the `Ctrl+G` branch picker; `plain` uses ASCII and standard arrows, for terminals whose font is not a Nerd Font. It applies immediately; only the `cdi` preview reads it at load. yazi draws its own icons and is not affected |
| `PROFILE_UPDATE_CHECK` | `1` | Check in the background whether the profile is behind `main` on GitHub (only when it runs from a git clone) and show a clock icon in the prompt when it is, see [Update check](#update-check) (`0` to disable). Read when the shell starts |
| `PROFILE_UPDATE_CHECK_HOURS` | `12` | Minimum hours between update checks. Read when the shell starts |
| `PROFILE_RG_ALLOW_USERS` | `0` | Let `rg` and `rgf` search inside the users folder (`C:\Users` and below). Off by default, see [ripgrep](#ripgrep). Applies immediately |
| `PROFILE_TELLME_MODEL` | `sonnet` | Claude model `tellme` asks: `sonnet`, `haiku` (cheapest, but thinks more and is less terse) or `opus`. Applies immediately |
| `PROFILE_TELLME_EFFORT` | `low` | Thinking effort `tellme` asks for: `low` (cheapest and fastest), `medium` or `high`. Raise it if answers carry reasoning or are wrong. Applies immediately |
The branch, in-progress operation and commit subject are read straight from `.git` without spawning git. The working tree state is the exception that proves the rule: it needs one `git status` per prompt, so it is time-capped, cached, and can be turned off.

### Update check

When the profile runs from a git clone, a shell start that is due for a check (at most every `PROFILE_UPDATE_CHECK_HOURS`) starts one hidden `git fetch` of `main` plus a count of the commits you are missing. It is fire and forget: it never prompts for credentials, ssh gives up after 10 seconds, and a check that has not finished when the shell closes is simply lost. The prompt collects the result and, when you are behind, adds a clock icon and the number of missing commits after the branch (`update:3` with `PROFILE_ICONS=plain`). The count is also in `$ProfileUpdateBehind` (0 when up to date or unknown). Update with `git pull` in the clone, then open a new shell (or `. $PROFILE`); the icon goes away on its own, since a saved count only counts for the commit it was measured on.

The last check and its result are remembered in `.git\pwsh-profile-update`, so a new terminal shows the icon without checking again. The fetch moves your `origin/main` ref, like running `git fetch`. Being ahead of `main` (local commits) is not "behind".

## Optional tools

`tools.ps1` holds a registry of the external programs the profile can use: name, description, project URL and winget package id. Each one is looked up once at startup. The result is `$ProfileTools`, a hashtable of tool name to full path, with `$null` for a missing tool. Fragments gate anything that depends on a tool:

```powershell
if ($ProfileTools.eza) {
    # aliases and functions that use eza
}
```

To support a new tool, add an entry to `$ProfileToolSpecs` in `tools.ps1`.

### Audit

Run `audit` (`Invoke-ProfileAudit`) to see which tools were found. Each missing tool is listed with what it does, an install command and its project page. It reports what the current shell saw at startup, so open a new shell after installing. `audit -PassThru` also returns the results as objects. It also warns when micro is installed but `EDITOR` is set to something else, with the command to change it permanently (the profile never changes your saved environment variables for you).

`audit -CheckVersions` also asks winget (a single `winget list`) for the installed and latest version of each tool: up to date, an available update (`0.74.4 → 0.75.0`), or not checkable when the tool was not installed with winget (`winget` itself, or a tool from another installer). `audit -Update` does the same check, lists the `winget upgrade` commands it would run (a package shared by two tools, like Git for `git` and `file`, is updated once) and runs them after a Continue / Cancel prompt.

## Tool configs

The tools' own settings live in the repo under `.config\<tool>\`, and the matching `50_*` fragment points the tool there through its environment variable, so a clone gets the same setup. A variable already set in your environment wins, so you can still override one.

| Tool | Config | Variable |
| --- | --- | --- |
| bat | `.config\bat\config` | `BAT_CONFIG_PATH` |
| eza | `.config\eza\` (`theme.yml`) | `EZA_CONFIG_DIR` |
| fzf | `.config\fzf\fzfrc` | `FZF_DEFAULT_OPTS_FILE` |
| git (delta) | `.config\git\delta`, only when delta is installed | an include entry added to `GIT_CONFIG_COUNT` |
| lazygit | `.config\lazygit\config.yml`, plus `delta.yml` when delta is installed | `LG_CONFIG_FILE` (comma-separated files) |
| micro | `.config\micro\` | `MICRO_CONFIG_HOME` |
| ripgrep | `.config\ripgrep\ripgreprc` | `RIPGREP_CONFIG_PATH` |
| yazi | `.config\yazi\` | `YAZI_CONFIG_HOME` |

zoxide has no config file (it is set through `_ZO_*` variables in its fragment), fd has none either (its options are in `profile.d/50_fd.ps1`), claude is configured through the `PROFILE_TELLME_*` settings (for `tellme`) and keeps its own config folders, which `cld` switches between with `CLAUDE_CONFIG_DIR`, and winget and file are left on their own system configs. Git keeps your own config entirely; only the delta settings are layered on top, and only when delta is installed. They are added as an include through `GIT_CONFIG_COUNT`, which supplements your config rather than replacing it, but for the few keys the file sets (`core.pager`, `interactive.diffFilter` and `delta.*`) it wins over yours. Files a tool writes into its folder (micro's buffer history, yazi's state) are git-ignored. A shell that was already running when a tool config changed may still hold the old variables, so open a new terminal to pick up the repo configs.

## Key bindings

Set up in `profile.d/10_psreadline.ps1` (PSReadLine), `profile.d/50_fzf.ps1`, `profile.d/50_git.ps1` and `profile.d/50_dockerhub.ps1`:

| Key | Action |
| --- | --- |
| `Up` / `Down` | Search history for the text already typed |
| `Tab` | Navigable completion menu |
| `Ctrl+R` | Search history with fzf (needs fzf); `Ctrl+R` again inside fzf toggles between recency and match order. The chosen command is placed on the command line, not run |
| `Ctrl+G` | Pick a git branch with fzf (needs git and fzf) and put `git switch ...` on the command line, without running it. Local branches show a desktop icon, remote ones a globe; `Ctrl+P` toggles a log preview. A remote branch with no local copy gives `git switch --track origin/<name>`. Remote branches are as of your last fetch |

Predictions from history show inline as gray text (`Right Arrow` accepts). Lines that look like they contain secrets (password, token, API key, ...) are kept out of the history file. The PSReadLine part only applies in an interactive console.

## Adding a fragment

Drop a `NN_name.ps1` file in `profile.d/`. Lower numbers load first. A fragment that throws produces a warning and the rest still load.

For a tool integration, also add the tool to `tools.ps1`, guard the fragment with `if (-not $ProfileTools.<tool>) { return }`, and add rows to the tables here. [CLAUDE.md](CLAUDE.md) has the full conventions: numbering, file layout, naming, load-twice safety and how to test.

## Tools used

Every tool is optional. A fragment that depends on one is skipped when it is not installed (see [Optional tools](#optional-tools)).

| Tool | What it does | Used for |
| --- | --- | --- |
| [bat](https://github.com/sharkdp/bat) | A `cat` clone with syntax highlighting and git integration | `cat`, `type`, `head`, `tail`, `clipcat` |
| [Catppuccin](https://catppuccin.com) | A pastel color theme | Mocha theme for bat, fzf, ripgrep and micro |
| [Claude Code](https://claude.com/claude-code) | Anthropic's coding agent | `tellme` (see [tellme](#tellme)), `cld` |
| [delta](https://github.com/dandavison/delta) | A syntax-highlighting pager for git diffs | Git uses it for `git diff`, `show` and `log -p` when installed (see [Tool configs](#tool-configs)) |
| [eza](https://github.com/eza-community/eza) | A modern replacement for `ls` with icons and git awareness | `dir` |
| [fd](https://github.com/sharkdp/fd) | A fast, friendly `find` alternative | With fzf, plain `fzf` lists files through fd (hidden files included, `.git` and `.gitignore`d files left out) |
| [fzf](https://github.com/junegunn/fzf) | A command-line fuzzy finder | `Ctrl+R` history search, the `Ctrl+G` branch picker, and picking a package in `wgs` |
| [Git for Windows](https://gitforwindows.org) | Git and a bundled Unix toolset | `git status` for the prompt's working tree state, and its `file.exe` gives yazi mime-type detection |
| [lazygit](https://github.com/jesseduffield/lazygit) | A terminal UI for git | Its settings come from `.config\lazygit`, and diffs use delta when it is installed |
| [micro](https://micro-editor.github.io) | A modern terminal text editor with familiar key bindings | Sets `EDITOR` to the `bin\micro-edit.ps1` launcher when it is not already set, and `micro` is a wrapper that opens its own window inside Claude Code. Its settings, bindings and a Catppuccin Mocha color scheme come from `.config\micro` (`file:line:col` works on the command line). `Ctrl+Shift+S` saves and quits in one step, which submits the prompt when micro is the Ctrl+G editor |
| [Nerd Fonts](https://www.nerdfonts.com) | Fonts patched with icon glyphs | Prompt branch icon and the icons in eza |
| [pure](https://github.com/sindresorhus/pure) | A minimal two-line zsh prompt | Inspiration for the prompt in `00_prompt.ps1` |
| [ripgrep](https://github.com/BurntSushi/ripgrep) | Fast recursive search that respects `.gitignore` | `rg` and `rgf` (see [ripgrep](#ripgrep)) |
| [winget](https://github.com/microsoft/winget-cli) | The Windows package manager | `wgs <query>` searches and installs |
| [yazi](https://github.com/sxyazi/yazi) | A fast terminal file manager | `y`. Text, source and config files open in micro, and `g` `l` opens the current folder in lazygit (both say so if the tool is missing) |
| [zoxide](https://github.com/ajeetdsouza/zoxide) | A smarter `cd` that learns the directories you use most | Replaces `cd` (real paths, `cd -` and `cd ..` work as usual) and adds `cdi`. Home and temp folders are never learned |

### ripgrep

Its settings come from `.config\ripgrep`. `rg` is an alias for `Invoke-Rg`, which declines to search when the search path, or the current folder when none is given, is under the users folder (`C:\Users` and below). Searching there reads every file, and in OneDrive-synced folders that makes OneDrive download them all. Set `PROFILE_RG_ALLOW_USERS` to `1` to allow it, or call `rg.exe` directly for a one-off.

`rgf` (`Search-FileContent`) is a live grep: type to re-run `rg` in fzf, with a bat preview. Enter opens the match in micro at that line. It needs fzf; without micro it returns the file and line.

### tellme

`tellme how to list running containers in podman` asks Claude and prints a terse, copy-ready answer: commands in one code block, no reasoning or extras. The words after `tellme` are the question, no quotes needed.

It runs `claude -p` with tools, MCP servers, skills and session history switched off, so it is a plain one-shot question. The model and thinking effort come from `PROFILE_TELLME_MODEL` (`sonnet` by default) and `PROFILE_TELLME_EFFORT` (`low`). It runs from the temp folder, because Claude Code loads the working folder's `CLAUDE.md` and project context as input, which made each call about ten times more expensive inside a big repo.
## License

[MIT](LICENSE)
