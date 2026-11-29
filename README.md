# Workstation dotfiles

A personal terminal and Java development environment for macOS, Ubuntu, Fedora Workstation, Arch Linux, and Omarchy 4. The bootstrap scripts install the core tools, back up conflicting files, and link this repository's configuration.

See [Supported platforms](share/PLATFORMS.md) for the operating systems, shells, terminals, and coding-agent installation methods covered by the bootstrap scripts.

## Bootstrap scripts

### 1. Install Git

Use the command for the target platform:

```sh
# macOS
xcode-select --install

# Ubuntu
sudo apt update && sudo apt install git

# Arch
sudo pacman -S git
```

Omarchy already includes Git.

### 2. Clone and run the bootstrap scripts

```sh
git clone https://github.com/drafael/dotfiles.git ~/.dotfiles
cd ~/.dotfiles
./bootstrap/bootstrap.sh
```

On macOS, the script installs Homebrew when needed and uses its unversioned `node` and `bun` formulas for the current releases by default. To manage both runtimes with `mise` instead, run:

```sh
./bootstrap/bootstrap.sh --javascript-runtime-manager=mise
```

Package installation and login-shell changes may request your password. Each script installs missing tools without upgrading tools that are already present, except that `coding-agents.sh` automatically migrates OpenCode V1 to V2 after backing up its configuration (outside Omarchy). If a package or download fails, fix the reported problem and run the same command again.

The default bootstrap scripts install:

- Git, Git LFS, GitHub CLI (`gh`), GitLab CLI (`glab`), Starship, tmux, Neovim, fzf, fd, zoxide, and ripgrep
- btop, htop, LazyGit, Tig, Midnight Commander, Yazi, Midday Commander (`mdc`), jq, tree, and wget
- Yazi preview support through FFmpeg, 7-Zip, Poppler, `resvg`, and ImageMagick where platform packages are available
- Node.js and Bun runtimes, plus TypeScript, TypeScript Language Server, and `tsx`
- Ghostty on macOS and Arch, or Kitty on Ubuntu and Fedora
- Fira Code, JetBrains Mono, Cascadia Code, Source Code Pro, Hack, FiraCode Nerd Font, and the regular and monospace symbols-only Nerd Fonts
- [JDK 25 and the platform-appropriate Java build tools](share/JAVA.md)
- 1Password desktop app and CLI (`op`); pass `--onepassword-cli-only` on headless Linux
- Claude Code, Codex, OpenCode, and Pi outside Omarchy
- Herdr TUI and Herdr GUI (`herdr-app`) through Homebrew on macOS or their official installers on Linux
- Catppuccin GUI layouts with herdr-nvim and herdr-gitview; bootstrap starts the installed GUI when needed, except on headless Linux
- RevDiff plus its Claude Code, Codex, OpenCode, and Pi integrations, including automatic plan review where supported

The bootstrap scripts can be run independently by category:

| Script | Responsibility |
| --- | --- |
| `cli-tools.sh` | Git clients, terminal utilities, file managers, Yazi preview support, and command-line prerequisites |
| `javascript.sh` | Node.js, Bun, TypeScript, TypeScript Language Server, and `tsx` |
| `java.sh` | JDK 25, Maven, and Gradle where supported |
| `fonts.sh` | Programming fonts and Nerd Font symbol families |
| `terminal-tools.sh` | Neovim and the platform terminal |
| `coding-agents.sh` | Claude Code, Codex, OpenCode, Pi, Herdr TUI and GUI, RevDiff integrations, and shared harness configuration |
| `link-dotfiles.sh` | Repository configuration links and shell integration |
| `herdr-nvim.sh` | Start the installed GUI if needed, restore the pinned Neovim mod, and select `catppuccin-nvim` |
| `herdr-gitview.sh` | Restore pinned Gitview after Neovim setup and select `catppuccin-nvim-gitview` |
| `verify.sh` | Read-only installed-version summary |
| `containers.sh` | Optional Docker- or Podman-based runtime and local Kubernetes tools |
| `gui-editors.sh` | Optional IntelliJ IDEA, VS Code, Cursor, and Zed installation |
| `1password.sh` | 1Password desktop app and CLI (`op`); `--cli-only` for headless Linux |

Run a category from the repository root when only that part of the workstation needs provisioning, for example:

```sh
./bootstrap/java.sh
./bootstrap/link-dotfiles.sh
```

To restore the Neovim and Gitview GUI setup on a new workstation, run the default bootstrap. It starts the installed Herdr GUI when needed, waits up to 30 seconds for it to respond, restores Neovim, then restores Gitview and selects `catppuccin-nvim-gitview`. On headless Linux or if startup fails, open Herdr later and run `./bootstrap/herdr-nvim.sh`, then `./bootstrap/herdr-gitview.sh`. Both steps preserve existing shortcuts and leave terminal sessions and machine-local state out of Git. See [Neovim restore](share/CODING-AGENTS.md#herdr-neovim-gui-restore) and [Gitview restore](share/CODING-AGENTS.md#herdr-gitview-gui-restore).

The [CI workflow for the bootstrap scripts](.github/workflows/bootstrap.yml) checks POSIX shell syntax and non-installing `--help` paths on Ubuntu and macOS, runs ShellCheck on Ubuntu, and checks Fedora detection and package names in a Fedora container. It does not run a privileged workstation install or exercise Arch and Omarchy at runtime.

`containers.sh` and `gui-editors.sh` are optional and are not called by the default bootstrap scripts. The default bootstrap scripts include 1Password; on headless Linux, use `./bootstrap/bootstrap.sh --onepassword-cli-only`. Arch and Omarchy ARM64 use signature-verified vendor releases; Fedora uses 1Password's signed RPM repository, and Omarchy x86-64 uses its signed repository packages. See [share/INSTALL.md](share/INSTALL.md#1password) for installation and update requirements. Install the Docker-compatible container stack, or select Podman explicitly:

```sh
./bootstrap/containers.sh
./bootstrap/containers.sh --runtime=podman
```

The container script installs runtime packages and command-line tools but does not deliberately start runtimes or services, grant Docker group access, or create Kubernetes clusters. Ubuntu installs Yazi from its official APT repository; unavailable optional preview dependencies such as `resvg` produce a warning instead of failing the bootstrap scripts.

`link-dotfiles.sh` links each portable top-level entry under `.config` into `${XDG_CONFIG_HOME:-$HOME/.config}`. Ghostty and Kitty are handled separately so each platform receives the correct terminal configuration; Omarchy retains its terminal configuration. Herdr links only `config.toml`, keeping its sockets, logs, and session data outside the checkout; see [Herdr configuration](share/CODING-AGENTS.md#herdr-configuration). Root Git files remain explicit, Zsh platforms receive `.zshrc`, and Omarchy receives a managed source block in `~/.bashrc`.

When a destination already exists, the script moves it to:

```text
~/.dotfiles-backups/YYYYMMDD-HHMMSS/
```

A numeric suffix is added if two runs start during the same second. Correct symlinks remain unchanged, and stale links are not removed automatically. Most configuration directories are linked wholesale, so application changes within them write directly into this repository.

### 3. Start the configured shell

On macOS, Ubuntu, Fedora, or Arch:

```sh
exec zsh
```

On Omarchy, open a new terminal.

## Finish setup

### Configure Git identity

Create `~/.gitconfig.local`; the tracked Git configuration includes it automatically:

```ini
[user]
    name = YOUR NAME
    email = YOUR EMAIL
```

### Authenticate Git hosts

This Git configuration pushes to GitHub over SSH. Authenticate the hosts you use:

```sh
gh auth login --git-protocol ssh
glab auth login --hostname gitlab.com --git-protocol ssh
# Self-managed GitLab:
glab auth login --hostname gitlab.example.com --git-protocol ssh
```

See [share/GIT.md](share/GIT.md) for verification, SSH keys, personal access tokens, separate API or SSH hosts, and credential storage.

### Authenticate coding agents

The bootstrap scripts set up Claude Code, Codex, OpenCode, and Pi, link the shared coding harness, and configure RevDiff and Herdr integrations. Authenticate each agent after setup; GitHub Copilot CLI installation remains separate. See the [coding-agent setup guide](share/CODING-AGENTS.md) for installation, authentication, integration, and recovery details.

## JavaScript runtimes and TypeScript

On macOS, the bootstrap scripts install the current Node.js and Bun releases with Homebrew's unversioned `node` and `bun` formulas by default. Pass `--javascript-runtime-manager=mise` to install the latest supported Node.js LTS release and latest Bun release through `mise` instead. Linux platforms use `mise`. The bootstrap scripts also install the TypeScript compiler, TypeScript Language Server, and `tsx`. Verify them with:

```sh
node --version
npm --version
bun --version
tsc --version
typescript-language-server --version
tsx --version
```

Keep ESLint, Prettier, test runners, and framework tooling in each project so their versions remain reproducible. Follow the package manager and lockfile already used by the project.

## Local customization

Use untracked local files for machine-specific settings:

- `~/.zshrc.local` for Zsh exports and commands
- `~/.gitconfig.local` for Git identity and credentials
- `~/.bashrc` for additional Omarchy Bash settings

The tmux project launcher scans `~/code` and `~/src` by default. Override its roots before starting tmux:

```sh
export TMUX_PROJECT_DIRS="$HOME/code:$HOME/src"
```

Add this export to `~/.zshrc.local`, or to `~/.bashrc` on Omarchy.

## Daily commands

### Tmux

Tmux uses `Ctrl-Space` as its prefix.

| Command or binding | Action |
| --- | --- |
| `tc NAME` | Create a tmux session |
| `ta NAME` | Attach to a tmux session |
| `tl` | List tmux sessions |
| `tk NAME` | Kill a tmux session |
| `prefix`, `\|` / `-` | Split right or below |
| `Ctrl-h/j/k/l` | Navigate Neovim splits and tmux panes |
| `Ctrl-Shift-h/j/k/l` | Resize Neovim splits or tmux panes |
| `prefix`, `f` | Search tmux objects with fzf |
| `prefix`, `p` | Open the project launcher |
| `prefix`, `T` | Toggle the dark and light themes |
| `prefix`, `S` | Move or hide the status line |
| `prefix`, `r` | Reload tmux configuration |

See [share/TMUX.md](share/TMUX.md) for every binding, clipboard behavior, project discovery, and terminal troubleshooting.

### Herdr TUI (`herdr`)

Run `herdr` from a regular shell to launch or reattach to the persistent terminal session. This configuration accepts **Ctrl-Space or Ctrl-B** as the prefix: press and release it, then press the action key. Inside tmux, use Ctrl-B for Herdr so tmux does not intercept Ctrl-Space.

| Command or binding | Action |
| --- | --- |
| `herdr` | Launch or reattach to the default session |
| `herdr --session NAME` | Launch or attach to a separate named session |
| `prefix`, `?` | Show active keybindings |
| `prefix`, `q` | Detach; panes keep running |
| `prefix`, `w` | Open the workspace picker |
| `prefix`, `Shift-N` | Create a workspace |
| `prefix`, `Shift-W` | Rename the workspace |
| `prefix`, `Shift-D` | Close the workspace |
| `prefix`, `c` | Create a tab |
| `prefix`, `n` / `p` | Next / previous tab |
| `prefix`, `1`–`9` | Select a tab |
| `prefix`, `Shift-T` | Rename the tab |
| `prefix`, `v` / `-` | Split right / below |
| `prefix`, `h/j/k/l` | Focus the left / down / up / right pane |
| `prefix`, `z` | Toggle pane zoom |
| `prefix`, `r` | Enter pane resize mode |
| `prefix`, `x` | Close the focused pane |
| `prefix`, `Shift-X` | Close the tab |
| `prefix`, `b` | Toggle the sidebar |
| `prefix`, `s` | Open settings |
| `prefix`, `Shift-R` | Reload configuration |

Closing a pane or tab ends its programs; detaching does not. `prefix`, `e` edits scrollback, not a herdr-nvim sidebar: the TUI Neovim/Gitview plugins are not installed by this bootstrap.

See [Herdr configuration](share/CODING-AGENTS.md#herdr-configuration) for local overrides and the [upstream keyboard guide](https://herdr.dev/tui/docs/keyboard/) for navigation modes and terminal key limitations. `herdr --default-config` prints the installed version's defaults.

### Herdr desktop GUI (`herdr-app`)

Run `herdr-app` to open the desktop client. It has no tmux-style prefix: press each shortcut directly. The following are **macOS defaults**; GUI shortcuts are platform-specific and remain machine-local. Check `<HERDR_APP_HOME>/keys.json` (default `~/.config/herdr-app/keys.json`) for your bindings. Mod installers preserve shortcuts already in use.

| Command or binding | Action |
| --- | --- |
| `herdr-app` | Open the desktop GUI |
| `Cmd-N` | Create a space |
| `Ctrl-1`–`Ctrl-9` | Select a space |
| `Cmd-Alt-[` / `Cmd-Alt-]` | Previous / next space |
| `Cmd-[` / `Cmd-]` | Previous / next agent |
| `Shift-F2` | Rename the space |
| `Cmd-T` / `F2` / `Cmd-W` | Create / rename / close a tab |
| `Ctrl-Tab` / `Ctrl-Shift-Tab` | Next / previous tab |
| `Cmd-1`–`Cmd-9` | Select a tab |
| `Cmd-D` / `Cmd-Shift-D` | Split right / below |
| `Cmd-Alt-arrow` | Focus the neighboring pane |
| `Cmd-Alt-Shift-arrow` | Swap panes in that direction |
| `Cmd-Shift-Enter` | Toggle pane zoom |
| `Cmd-Shift-W` | Close the focused pane |
| `Cmd-B` | Toggle the spaces/agents sidebar |
| `Cmd-Shift-P` | Open the command palette |
| `Cmd-Shift-L` | Cycle layouts |
| `Cmd-,` | Open settings |
| `Cmd-/` | Show help |
| `Cmd-F` | Search the focused terminal's screen and scrollback |
| `Cmd-C` / `Cmd-V` | Copy the terminal selection / paste into the terminal |
| `Cmd-Q` | Quit the GUI; core terminals keep running |

Closing a pane or tab ends its terminals. To select the combined mod layout explicitly, run `herdr-app do layout.switch --name catppuccin-nvim-gitview`. The next two sections cover its editor and Git-review bindings.

### Herdr GUI: Neovim (`herdr-nvim`)

Use the `catppuccin-nvim-gitview` layout, or `catppuccin-nvim` for Neovim without Gitview. These are desktop GUI bindings, not Herdr TUI bindings. The `Cmd` shortcuts below are for macOS.

Neovim's leader is `<Space>`; `<Space>ac` means press Space, then `a`, then `c`.

| Binding | Where | Action |
| --- | --- | --- |
| `Cmd-E` / Files button | GUI | Toggle the Files tree and the tab's persistent Neovim |
| `Cmd-Shift-E` | GUI | Focus the Files tree on Neovim's current file |
| `Cmd-O` | GUI | Pick a recently agent-touched file; type to fuzzy-search the repository |
| `<Space>ac` | Neovim, normal or visual mode | Comment on the current line or selection |
| `<Space>al` | Neovim | List comments; Enter edits one, `d` deletes it |
| `<Space>as` | Neovim | Paste comments into the agent's input **without submitting** |
| `<Space>aS` | Neovim | Send comments and **submit immediately** |
| `<Space>ai` | Neovim, normal or visual mode | Insert a file/line reference into the agent's input without submitting |
| `?` | Files tree | Show tree navigation and file-operation keys |

`<Space>e` remains the Oil explorer in this configuration; use `Cmd-Shift-E` for Herdr's tree. Hiding Neovim keeps its buffers and cursor; closing its Herdr tab stops it and discards unsaved buffers. Comments are in memory and cleared after a successful send by default.

See [Neovim restore and configuration](share/CODING-AGENTS.md#herdr-neovim-gui-restore) for setup and recovery.

### Herdr GUI: Git review (`herdr-gitview`)

Use the `catppuccin-nvim-gitview` layout. Click Changes or use the panel shortcut:

| macOS | Linux | Action |
| --- | --- | --- |
| `Cmd-Shift-G` | `Ctrl-Alt-Shift-G` | Show/focus or hide the Changes panel |
| `Cmd-G` | `Ctrl-Alt-G` | Open or focus the Gitview tab; press again inside it to close it |

**Commit uses staged changes; if nothing is staged, it stages and commits all changes.** Discard asks for confirmation. The following keys act only while the indicated Gitview view has focus, not while typing in Neovim or a text field.

| Binding | Where | Action |
| --- | --- | --- |
| `j` / `k`, `↑` / `↓` | File list or diff | Move between files in the list, or lines in the diff |
| `Enter` | File list or diff | Edit a file in Neovim (at the cursor line from the diff); toggle a folder or expand an unchanged-lines fold |
| `s` / `u` / `x` | File list or diff | Stage / unstage / discard the selected item or shown file |
| `c`, then message and `Enter` | File list | Write a commit message and commit; Shift-Enter adds a newline |
| `t` | File list | Toggle flat list / tree |
| `w` | File list | Toggle uncommitted changes / comparison against the base branch |
| `l` | File list | Open history |
| `n` | File list | Open review notes |
| `J` / `K` | Diff | Next / previous file |
| `m` | Diff | Toggle diff / preview for Markdown, images, SVG, or HTML |
| `v` or mouse drag, then `a` | Staged/unstaged diff | Select lines and write a review note; Enter saves it, Esc cancels |
| `p` | File list or diff | Choose an agent for the notes; Enter pastes without submitting, Shift-Enter submits |
| `?` | File list or diff | Show all keys for that view |

For a daily review: open Changes, select a file, inspect its diff, stage it with `s`, then press `c` in the list to write the commit message. Use Enter on a file to edit it in Neovim.

See [Gitview restore and configuration](share/CODING-AGENTS.md#herdr-gitview-gui-restore) for setup, local traces, and recovery.

### Markdown preview in Neovim

Press `<Space>tm` to toggle Markview preview; it remains off by default. The pinned `markview-smart-tables.nvim` renderer fits tables to the window and wraps their cells without changing prose wrapping. Moving the cursor onto a table reveals its source for navigation and editing; moving away restores the fitted table.

Smart tables require Neovim 0.11 or newer. A file containing only a table falls back to Markview's stock rendering because the fitted display needs a neighboring line to anchor to. After pulling this configuration, restart Neovim and run `:Lazy install` if the new dependency has not been installed automatically.

## Update or recover

Update the repository and reapply the setup with:

```sh
cd ~/.dotfiles
git pull --ff-only
./bootstrap/bootstrap.sh
```

The bootstrap scripts normally install only missing tools. The exception is [OpenCode V1 to V2 migration](share/CODING-AGENTS.md#opencode-installation-and-upgrades): `coding-agents.sh` backs up V1 configuration and migrates through the existing installation owner, except on Omarchy. Reruns leave existing V2 installations and correct symlinks unchanged. Inspect `~/.dotfiles-backups/` to restore a configuration that the bootstrap scripts replaced.

To update installed tools separately, run as your normal user:

```sh
./update.sh                    # Tools managed by bootstrap scripts, including installed optional apps
./update.sh --scope=all        # All packages in supported managers and recognized tools
```

The updater requires `python3` and `jq`. It disables Homebrew confirmations and sudo, does not force apps to quit, and reports privileged or unsupported updates as skipped. It does not install missing tools, change installation methods, or update project dependencies. Package-manager dependencies and dependants can still change. Exit statuses are `0` for completion, `1` for update failures, `2` for skipped targets without failures, and `3` for setup or usage errors. See [Unattended tool updates](share/INSTALL.md#unattended-tool-updates) for supported update paths and limits.

On Omarchy, run `omarchy update` for system updates. Do not use `pacman -Syu` directly. If `omarchy reinstall configs` resets personal links, rerun the bootstrap scripts.

## Troubleshooting

- Restart Ghostty or Kitty after terminal configuration changes.
- Run `tmux -V`; this configuration requires tmux 3.3 or newer.
- Run `infocmp tmux-256color` if colors or modified keys are wrong.
- On Ubuntu, rerun the bootstrap scripts if the verified Neovim download was interrupted.
- Review [share/TMUX.md](share/TMUX.md) for terminfo and remote-host instructions.
- Review [share/INSTALL.md](share/INSTALL.md) for optional editors, containers, terminals, and CLI tools.
