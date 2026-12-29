# Herdr workstation guide

Herdr provides a persistent terminal workspace through the TUI (`herdr`) and desktop GUI (`herdr-app`). This guide covers this repository's setup, portable configuration, GUI mods, shortcuts, and coding-agent integrations.

Run bootstrap commands from the dotfiles checkout root (normally `~/.dotfiles`). For a compact daily reference, see the [README](../README.md#daily-commands).

- [Installation and updates](#installation-and-updates)
- [TUI configuration](#tui-configuration) and [GUI configuration](#gui-configuration)
- [Neovim restore](#neovim-gui-restore) and [Gitview restore](#gitview-gui-restore)
- [Keyboard reference](#keyboard-reference)
- [Agent integrations](#agent-integrations)

## Installation and updates

The bootstrap scripts require both [Herdr TUI](https://herdr.dev/docs/install/) (`herdr`) and the [Herdr GUI](https://herdr.dev/download/) (`herdr-app`). macOS uses the Homebrew formula `herdr` and cask `herdr-app`. Ubuntu, Fedora, Arch, and Omarchy use their official checksum-verifying installers: `https://herdr.dev/install.sh` for the TUI and `https://releases.herdr.dev/app/install.sh` for the GUI. Existing commands on `PATH` are left untouched, regardless of installation method; each missing command is installed independently. Omarchy keeps its existing agent launchers.

The GUI installer adds a Linux app launcher and installs herdr-core if it is missing. The macOS GUI cask requires Apple Silicon; Intel Macs need a manual source build that provides `herdr-app` on `PATH` before bootstrap. Start the TUI manually with `herdr`. The default bootstrap starts the installed GUI when needed for Neovim setup, except on headless Linux. Bootstrap installs the TUI's Pi, Codex, Claude Code, OpenCode, and GitHub Copilot CLI integrations without launching the TUI or replacing tmux.

Update the Homebrew TUI with `./update.sh` or `brew upgrade herdr`, not `herdr update`. Direct Linux TUI installations use `herdr update` separately; `./update.sh` does not update those installations. The GUI supports automatic updates; its Homebrew cask is also included in the updater's package catalog. Intel Macs may require a TUI source build with Rust and Zig when no Homebrew bottle is available.

## TUI configuration

[`bootstrap/link-dotfiles.sh`](../bootstrap/link-dotfiles.sh) links [`.config/herdr/config.toml`](../.config/herdr/config.toml) to `${XDG_CONFIG_HOME:-$HOME/.config}/herdr/config.toml` on every supported platform. The initial settings keep onboarding disabled and accept both `Ctrl-Space` and `Ctrl-B` as the prefix. Other settings use Herdr's built-in defaults.

The containing Herdr directory stays real and machine-local: sockets, logs, session files, recovery snapshots, and plugin state are not linked into the checkout. An existing directory symlink or non-directory path stops linking for manual resolution rather than moving runtime data. A conflicting `config.toml` is backed up under `~/.dotfiles-backups/` before replacement. Correct file links remain unchanged on reruns. An explicit `HERDR_CONFIG_PATH` still overrides Herdr's active config path; the bootstrap scripts leave that custom file untouched.

Herdr's settings UI writes through the file symlink, so preference changes appear in `git diff`. Review them before committing, and keep secrets and machine-specific paths out of the shared file. The source directory's `.gitignore` allows only `config.toml` and `.gitignore` to be tracked. Avoid editing settings while the bootstrap scripts replace the config link.

To link configuration separately and validate it:

```sh
./bootstrap/link-dotfiles.sh
herdr config check
```

TUI configuration linking does not launch, stop, or reload Herdr. Apply changes to an already-running default session with `herdr server reload-config`, or use `herdr --session NAME server reload-config` for a named session. These commands reload configuration; they do not upgrade Herdr or reinstall agent integrations.

## GUI configuration

`.config/herdr-app/` contains the portable GUI preferences, the original Catppuccin layout, the `catppuccin-nvim` and `catppuccin-nvim-gitview` variants, personal Catppuccin mods, including an Agents panel with the same heading height as Spaces, icons, and all four flavor themes. Frappé is the default theme in `settings.json` and the layout's dark theme; the layout retains Latte for light appearance. Shared preferences include dark appearance, disabled ligatures, and disabled telemetry. On macOS, `settings.macos.json` sets the terminal and panel fonts. Other platforms use Herdr's default fonts. Binary paths, worktree paths, and remote-host definitions are not included. Platform-specific shipped keyboard bindings are not copied.

`bootstrap/link-dotfiles.sh` links an explicit list of portable assets: `settings.json` and the individual personal layout, theme, and mod entries into `${HERDR_APP_HOME:-${XDG_CONFIG_HOME:-$HOME/.config}/herdr-app}`. On macOS, the `settings.json` destination links to the repository's `settings.macos.json`; on other platforms it links to the default `settings.json`. The home and its `layouts`, `themes`, and `mods` directories remain real. Conflicting managed entries are backed up under `~/.dotfiles-backups/`; directory symlinks require manual migration. Shipped files, layout click state, sessions, sockets, caches, and window state remain machine-local and are not tracked. The mods' generated type declarations and editor configuration are ignored. Extra files in the checkout are not discovered or linked, even if they sit alongside the managed layouts, themes, or mods. Remote machines and connections come from each destination machine's own Herdr/core configuration, not from this repository.

Edit `settings.macos.json` to change macOS fonts (`font` for terminal/code text, `ui_font` for panel UI). Keep both font fields absent from the default settings to retain Herdr's defaults elsewhere. The two files otherwise share the same preferences. Run `./bootstrap/link-dotfiles.sh` to migrate an existing settings link; it backs up the previous link. Settings apply live where layouts/mods do not override them.

When a required layout is missing, `herdr-nvim.sh` and `herdr-gitview.sh` create missing GUI asset links automatically. They leave existing preferences and links untouched, and do not link shell or TUI configuration. Use `link-dotfiles.sh` explicitly to refresh all managed assets, with backups for conflicting entries.

On a fresh machine, the default Herdr layout gets Frappé from settings. To select the full Catppuccin layout after opening the GUI, run `herdr-app do layout.switch --name catppuccin`. Dotfile linking does not copy the runtime state that records the selected layout or launch the app; the GUI mod setup steps below start it when needed. The Catppuccin tab bar's `content.props.panels` in `layouts/catppuccin.json` pins the Files and Changes buttons on every machine, overriding the machine-local welcome selection. Set it to `["files"]`, `["changes"]`, or `[]` to choose the buttons; remove the property to follow Herdr's welcome choices again. Bootstrap already links the layout and its tab mod, so no `shared.json` copy or startup-state edit is needed. Panel open/closed state remains local and remembered per space. The Files and Changes mods run shell/Git commands and read project files; submitting a commit message stages all changes and commits them. These personal clones do not automatically receive shipped-mod fixes.

## Neovim GUI restore

The default bootstrap runs `bootstrap/herdr-nvim.sh` after linking the GUI configuration. It restores [herdr-nvim](https://github.com/ChmaraX/herdr-nvim) **v1.3.1**, the release used by the tracked `catppuccin-nvim` layout. The two upstream mods and their Neovim runtime stay machine-local; the installer downloads the platform bundle and verifies its SHA-256. No Rust build is needed.

The installer requires a running Herdr GUI and Neovim 0.10+. Do not switch layouts during setup: upstream edits the layout on screen. Bootstrap installs Neovim through `terminal-tools.sh`. If the GUI is installed but not running, it launches `herdr-app` in the background with the selected `HERDR_APP_HOME`, keeps it alive after bootstrap exits, and waits up to 30 seconds for `herdr-app status`. An already-running GUI is reused. On a new workstation:

```sh
./bootstrap/bootstrap.sh
# Only if setup was deferred: open the GUI, then finish setup:
./bootstrap/herdr-nvim.sh
```

On Linux without `DISPLAY` or `WAYLAND_DISPLAY`, a closed GUI is not launched. If the GUI is missing or does not respond after launch, setup is deferred too. Launch attempts are logged in `<HERDR_APP_HOME>/bootstrap-launch.log`. In these cases, the Neovim step prints the finish command and returns successfully without installing the mod. When it is running, the script backs up `keys.json` and `catppuccin-nvim.json`, selects that layout, invokes the pinned official installer, checks the installed runtime and Neovim version, and checks both mods. Repeating it reapplies the same release and repairs its setup. Existing shortcuts are preserved; upstream reports conflicts instead of overwriting them. With free keys, Files / Cmd-E toggles the tree and Neovim, Cmd-O opens the agent-file picker, and Cmd-Shift-E focuses the tree.

Installer output and mod-check diagnostics, including upstream scheduler/reload warnings, are saved to a private `<HERDR_APP_HOME>/bootstrap-herdr-nvim.*` log. The script prints its path and a concise result; on failure it also prints the captured diagnostics. Logs retain warnings rather than treating them as fixed.

`HERDR_APP_HOME` selects a custom GUI home; otherwise `$XDG_CONFIG_HOME/herdr-app` is used. The original `catppuccin` layout remains available. Running this step alone selects `catppuccin-nvim`; the following Gitview step selects the combined layout. If installation or a runtime/mod check fails, the script restores the previous layout selection when possible and reports the configuration backup. It does not roll back partial upstream installer changes; inspect them before retrying. Third-party mod code runs Neovim, `hc`, Git and local file operations, and can read project files and agent session logs.

## Gitview GUI restore

The default bootstrap runs `bootstrap/herdr-gitview.sh` after `herdr-nvim.sh`. It restores [herdr-gitview](https://github.com/ChmaraX/herdr-gitview) **v0.7.0** and selects the tracked `catppuccin-nvim-gitview` layout. Based on Herdr 0.1.21's default layout, it uses the stock sidebar, tab bar, and pane headers with Catppuccin Frappé in dark mode and Latte in light mode. **Files** opens the Neovim tree and **Changes** opens Gitview. If either button is missing, open **Welcome** from the command palette and enable both under **Choose your panels**. The older layouts remain available; `catppuccin-nvim` still uses the custom Neovim pane header. Each desktop tab keeps its own repository and review state. Close and reopen Changes if you want it to use the terminal's current directory.

Gitview uses the same GUI startup, readiness wait, and headless deferral as Neovim. Detailed installer/check output goes to a private `<HERDR_APP_HOME>/bootstrap-herdr-gitview.*` log and is also printed on failure. If setup was deferred, open the GUI, then run:

```sh
./bootstrap/herdr-nvim.sh
./bootstrap/herdr-gitview.sh
```

Gitview requires the linked combined layout, completed Neovim setup, and `git`, `hc`, `bash`, `curl`, and `jq` on PATH. The script backs up the combined layout and existing keys before selecting it, invokes the pinned official checksum-verifying release installer, validates the installed engine with a read-only Git status of this checkout, and checks all nine mods. Repeating the step reapplies the same release. Failure restores the previous layout selection when possible and reports the backup; it does not roll back partial installer changes.

The tracked layout already contains Gitview's Changes entry, making the installer's atomic layout patch a no-op and preserving its dotfile symlink. Binaries, generated absolute paths in `mods/gitview/config.json`, cached images, review notes, traces, and platform-specific key bindings stay machine-local. No Rust toolchain is needed. Existing shortcuts are kept. With free keys, Cmd-Shift-G toggles Changes and Cmd-G opens Gitview in a tab; Linux uses Ctrl-Alt-Shift-G and Ctrl-Alt-G.

In local spaces, select a changed text file to see a side-by-side **DiffBandit** preview in the Changes sidebar or Gitview tab. The header shows `DiffBandit` when the pager is active. The preview uses `nvim -l` and `diffbandit pager` on `PATH` without opening an editor. Press `D` for the interactive comparison in the current tab’s Neovim, or `Enter` to edit normally.

Gitview keeps its own preview for remote spaces, conflicts, binary files, and truncated diffs. It also falls back to that preview if the pager is unavailable. If you reinstall Gitview outside bootstrap, rerun `bootstrap/herdr-gitview.sh` to restore the integration from `bootstrap/herdr-diffbandit/`.

Gitview runs programs and reads project files. Staging, unstaging, discarding, and committing modify the chosen repository; discard asks for confirmation. Commit uses staged changes, or stages and commits everything when nothing is staged. Notes can be pasted into an agent's input or submitted explicitly. Diagnostic traces are local under `<HERDR_APP_HOME>/data/gitview/trace`; the command palette can turn tracing off. Upstream provides desktop bundles and GUI tests for macOS and Linux.

## Keyboard reference

### TUI keys

Run `herdr` from a regular shell to launch or reattach to the persistent terminal session. This configuration accepts **Ctrl-Space or Ctrl-B** as the prefix: press and release it, then press the action key.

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

See [Herdr configuration](#tui-configuration) for local overrides and the [upstream keyboard guide](https://herdr.dev/tui/docs/keyboard/) for navigation modes and terminal key limitations. `herdr --default-config` prints the installed version's defaults.

### Desktop GUI keys

Run `herdr-app` to open the desktop client. It has no prefix: press each shortcut directly. The following are **macOS defaults**; GUI shortcuts are platform-specific and remain machine-local. Check `<HERDR_APP_HOME>/keys.json` (default `~/.config/herdr-app/keys.json`) for your bindings. Mod installers preserve shortcuts already in use.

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

### Neovim keys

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

See [Neovim restore and configuration](#neovim-gui-restore) for setup and recovery.

### Gitview keys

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
| `D` | File list or diff | Open the selected comparison in DiffBandit (local spaces only). Press `<Space>gc` in Neovim to close the diff. |
| `s` / `u` / `x` | File list or diff | Stage / unstage / discard the selected item or shown file |
| `c`, then message and `Enter` | File list | Write a commit message and commit; Shift-Enter adds a newline |
| `t` | File list | Toggle flat list / tree |
| `w` | File list | Toggle uncommitted changes / comparison against the base branch |
| `l` | File list | Open history |
| `n` | File list | Open review notes |
| `J` / `K` | Diff | Next / previous file |
| `h` / `l`, `←` / `→` | Diff | Scroll both code columns horizontally. DiffBandit keeps the line numbers and connectors fixed. |
| `m` | Diff | Toggle diff / preview for Markdown, images, SVG, or HTML |
| `v` or mouse drag, then `a` | Staged/unstaged, base comparison, or History commit diff | Select lines and write a review note; Enter saves it, Esc cancels |
| `p` | File list or diff | Choose an agent for the notes; Enter pastes without submitting, Shift-Enter submits |
| `?` | File list or diff | Show all keys for that view |

For a daily review: open Changes, select a file, inspect its diff, stage it with `s`, then press `c` in the list to write the commit message. Use Enter on a file to edit it in Neovim.

See [Gitview restore and configuration](#gitview-gui-restore) for setup, local traces, and recovery.

## Agent integrations

Codex, Claude Code, OpenCode, and Copilot setup requires Python 3.11+ and jq; bootstrap does not install or upgrade Python automatically.

Each Herdr integration is attempted independently. A Claude configuration conflict, for example, does not prevent OpenCode or Copilot setup. After attempting all five integrations, the bootstrap scripts report any failures and return the first failure's exit status. Conflicting files and symlinks remain untouched for manual resolution; rerunning leaves complete integrations unchanged.

### Pi

After establishing the [shared harness and Pi extension links](CODING-AGENTS.md#pi-extension-links), the bootstrap scripts run `herdr integration install pi` only if the integration is missing. Existing regular integration files are preserved. After upgrading Herdr, refresh explicitly with the same command, then restart Pi or run `/reload`. `herdr integration status` reports the integration version; the bootstrap scripts do not parse that human-readable output or upgrade integrations automatically. Live status reporting and session resume require Pi to run inside Herdr.

### Codex

Codex integration setup requires Python 3.11+ (standard-library TOML parsing) and jq on `PATH`; the bootstrap scripts check this prerequisite rather than installing or upgrading Python automatically. They inspect `${CODEX_HOME:-$HOME/.codex}/herdr-agent-state.sh`, `hooks.json`, and `config.toml` before invoking Herdr. A structurally complete integration is left untouched. A missing or recognized partial integration is installed or repaired with `herdr integration install codex`, after backing up existing affected files under `~/.dotfiles-backups/`. Herdr merges its SessionStart registration and enables `[features].hooks`; unrelated settings and hooks are preserved by its native installer.

Malformed configuration, symlinked managed paths, an unrecognized script at Herdr's filename, and explicitly disabled `features.hooks = false` stop Codex setup before native writes. If hooks are disabled intentionally, review that choice before enabling them and rerunning. The bootstrap scripts validate all three artifacts after installation: Herdr's own status can report "current" even when the hook registration is missing. Native installation is not a multi-file transaction; on failure, inspect the reported partial state and backups before retrying. Native uninstall leaves `config.toml` unchanged and is not a rollback substitute. Do not run the bootstrap scripts concurrently with other Codex configuration writers. Integration versions are not upgraded automatically; refresh explicitly after Herdr upgrades, as with Pi.

### Claude Code

Claude Code integration setup uses the same Python 3.11+ and jq prerequisites. The bootstrap scripts inspect `${CLAUDE_CONFIG_DIR:-$HOME/.claude}/hooks/herdr-agent-state.sh` and `settings.json`. A complete integration is left untouched, including older script versions. Missing or recognized partial installations are backed up and installed or repaired with `herdr integration install claude`. Herdr merges its SessionStart registration while preserving unrelated settings, plugins, and hooks. The generated script and its directory stay machine-local; existing harness skills and instruction links are unchanged, including their destinations when `CLAUDE_CONFIG_DIR` is set.

Claude setup stops before Herdr writes if settings are malformed, `disableAllHooks` is true, managed paths are symlinks, the script is unrecognized, or a registration for that script has a custom command or matcher. The bootstrap scripts preserve Herdr's native `^(startup|resume|clear|compact|fork)$` matcher rather than broadening it. Resolve custom or legacy registrations manually before rerunning; the bootstrap scripts will not silently broaden their scope. Installation is validated structurally; Herdr's status alone does not detect missing registration or disabled hooks.

Claude backups are saved under `~/.dotfiles-backups/`, with their location printed. On installation failure, inspect both affected paths and the backups before retrying; the bootstrap scripts do not automatically uninstall or restore files. Do not run the bootstrap scripts concurrently with other Claude settings writers. After upgrading Herdr, refresh explicitly with `herdr integration install claude`; the bootstrap scripts do not upgrade complete integrations automatically or restart sessions. Verify activation with a new Claude session inside Herdr. The hook reports session identity; managed or project policies can still prevent execution, and the bootstrap scripts do not validate live hook delivery or session resume.

#### Claude settings symlink conflict

A linked `settings.json` is not automatically replaced or written through. Inspect the path reported by the error:

```sh
settings="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json"
ls -ld "$settings"
readlink "$settings"
```

If sharing settings is intentional, keep the link and manage the Herdr hook registration in that shared configuration yourself. To opt into machine-local settings instead, back up both the link and its target contents, replace only the link with a regular copy of the target (preserving permissions), then rerun `./bootstrap/coding-agents.sh`. Restore a missing target before attempting a copy. Do not delete the shared target or the entire Claude directory. Rerunning bootstrap alone does not convert symlinks.

### OpenCode

For OpenCode installation and V1-to-V2 migration, see the [coding-agent guide](CODING-AGENTS.md#opencode-installation-and-upgrades).

OpenCode integration setup also requires Python 3.11+ and jq. It checks three generated files (`plugins/herdr-agent-state.js`, `herdr-tui-session.js`, and `herdr-opencode/tui.js`), the V1 registration in `tui.jsonc` or `tui.json`, and the V2 registration in `cli.json` when migration allows it. These cover the server plugin and both TUI entrypoints. Complete installations are left untouched, regardless of script version; missing or recognized partial installations are backed up and installed or repaired with `herdr integration install opencode`. Native merging preserves unrelated plugin entries, options, and JSONC comments. Other OpenCode configuration files and local plugins are not replaced.

Herdr intentionally leaves `cli.json` absent while V1 preferences in `tui.json` or `${XDG_STATE_HOME:-$HOME/.local/state}/opencode/kv.json` await migration. This is a complete V1 installation, not an error, and does not block the later Copilot integration step. To enable V2, start the V2 `opencode` command once to migrate preferences, then rerun the bootstrap scripts (`opencode2` is an older compatibility name). An existing `cli.json` without the Herdr registration still needs repair; the bootstrap scripts do not create placeholder preferences to bypass migration.

Herdr setup selects `OPENCODE_CONFIG_DIR` first, then `$XDG_CONFIG_HOME/opencode`, then `~/.config/opencode`. Herdr's current installer hardcodes `HOME/.config/opencode`, so the bootstrap scripts use a temporary HOME alias for custom destinations and remove it afterward. The alias retains the real state-home path for migration checks. Generated references stay relative; no temporary paths are stored in the integration. These overrides apply to Herdr setup; other OpenCode setup steps are unchanged.

Malformed JSON/JSONC, invalid plugin lists, symlinked managed paths, unrecognized generated files, and custom Herdr references or options stop setup before native writes. Legacy `herdr-agent-state.ts` in `plugins/`, or `herdr-agent-state.js`/`.ts` in `plugin/`, must be retired manually to avoid duplicate discovery. Existing affected files are copied to `~/.dotfiles-backups/` before changes. On failure, inspect the reported paths and backups before retrying; the bootstrap scripts validate generated files and applicable registrations but do not roll back automatically. Avoid concurrent OpenCode configuration writers. The bootstrap scripts do not restart sessions or upgrade complete integrations automatically. Verify live reporting and session selection with a new OpenCode session inside Herdr; the bootstrap scripts check structural installation, not live TUI behavior.

After upgrading Herdr, refresh explicitly with `herdr integration install opencode` for the default destination. For a custom destination, back up the five affected files first, then use this native refresh command; it does not perform the bootstrap scripts' preflight or backups:

```sh
(
  set -eu
  config_dir=${OPENCODE_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/opencode}
  config_dir=$(CDPATH= cd -- "$config_dir" && pwd)
  state_home=${XDG_STATE_HOME:-$HOME/.local/state}
  native_home=$(mktemp -d "${TMPDIR:-/tmp}/herdr-opencode-home.XXXXXX")
  trap 'rm -rf "$native_home"' EXIT
  trap 'exit 1' HUP INT TERM
  mkdir "$native_home/.config"
  ln -s "$config_dir" "$native_home/.config/opencode"
  HOME="$native_home" XDG_STATE_HOME="$state_home" herdr integration install opencode
)
```

### GitHub Copilot CLI

GitHub Copilot CLI integration setup uses the same Python 3.11+ and jq prerequisites. It selects `${COPILOT_HOME:-$HOME/.copilot}` and inspects `hooks/herdr-agent-state.sh` plus `settings.json`. Copilot uses a flat `hooks.SessionStart` array with `type: "command"`, a `bash` command, and `timeoutSec`; it does not use Claude's nested hook groups or the script's `session` argument. The bootstrap scripts configure the integration without installing or authenticating Copilot CLI, and they do not configure an editor extension. New Copilot home directories are created with mode 700; existing directory permissions are unchanged. Copilot's `config.json` and repository-level hooks are not modified.

Complete Copilot integrations are left untouched, including older script versions and local script edits. Missing or recognized partial installations are backed up and installed or repaired with `herdr integration install copilot`. Unrelated settings, Bash hooks, and PowerShell hooks are preserved. Invalid configuration, symlinked managed paths, unrecognized scripts, `disableAllHooks: true`, duplicate Herdr registrations, and custom Herdr commands or matchers stop setup before native writes. Herdr compares command text when merging: an equivalent non-native command spelling is preserved when complete, but a missing script with that registration requires manual resolution to avoid appending a duplicate hook.

Existing affected files are copied to `~/.dotfiles-backups/`, with their location printed. The bootstrap scripts validate both artifacts after native installation; on failure, inspect the reported partial state and backups before retrying. There is no automatic uninstall or rollback. Avoid concurrent Copilot settings writers. After upgrading Herdr, refresh explicitly with `herdr integration install copilot`, setting `COPILOT_HOME` for custom destinations. The bootstrap scripts do not upgrade complete integrations automatically or restart sessions. The hook reports session identity; verify live delivery and resume with a new Copilot session inside Herdr. Structural checks do not prove live integration behavior.
