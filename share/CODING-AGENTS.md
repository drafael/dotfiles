# Coding-agent setup with bootstrap scripts

The [workstation bootstrap scripts](../README.md#bootstrap-scripts) run [`bootstrap/coding-agents.sh`](../bootstrap/coding-agents.sh). Herdr's Codex, Claude Code, OpenCode, and Copilot setup requires Python 3.11+ and jq; the bootstrap scripts do not install or upgrade Python automatically.

To provision coding agents separately, run from the repository root:

```sh
./bootstrap/coding-agents.sh
```

## Authentication

Start each agent and follow its authentication flow:

```sh
claude
codex
opencode
pi
```

Omarchy installs these agents through its existing `mise` launchers the first time each command runs. Other platforms use the agents' official installers when the bootstrap scripts run.

## OpenCode installation and upgrades

Fresh installations outside Omarchy use the official [OpenCode V2 installer](https://opencode.ai/docs/), `https://opencode.ai/v2/install`, with `--no-modify-path`. It installs `opencode` in `~/.opencode/bin`; bootstrap already adds that directory to `PATH`. The old `/install` endpoint installs V1 only. Existing V2 installations are left untouched; existing V1 installations migrate automatically as described below. Omarchy keeps its existing agent launchers without migration.

Upstream also recommends `brew install anomalyco/tap/opencode-v2` for Homebrew users. The current npm package is `@opencode/cli`, not V1's `opencode-ai`; it requires its postinstall script. The updater recognizes both V2 package names, but npm updates remain skipped under its unreviewed-lifecycle policy. mise installs V2 only with mise 2026.10.9 or later. Bootstrap keeps its supported native installer rather than switching installation owners.

When bootstrap finds V1, it snapshots the global configuration directory (`$XDG_CONFIG_HOME/opencode`, defaulting to `~/.config/opencode`), the additional `OPENCODE_CONFIG_DIR` directory when configured, `${XDG_STATE_HOME:-$HOME/.local/state}/opencode/kv.json` when present, and the old version. The directories are saved as `config/` and `config-override/` respectively; project configuration and separately specified `OPENCODE_CONFIG` files are not copied. The snapshot is saved in a private `opencode-v1.*` directory under the reported `~/.dotfiles-backups/<timestamp>/` location. A symlinked configuration root is copied as directory contents without replacing the original link. If the backup fails, migration does not run.

Bootstrap then runs the official `opencode upgrade --major`, which keeps the detected installation owner: native installs are replaced in place, npm-family installs move from `opencode-ai` to `@opencode/cli`, and Homebrew installs move to `anomalyco/tap/opencode-v2`. Upstream attempts to restore package-managed V1 if V2 installation fails. Bootstrap independently verifies that the active `opencode` reports V2; a failed command, missing executable, or V1 still on `PATH` stops setup with the backup location. Older V1 releases without `--major` must first be updated through their installation owner. Unknown or unsupported installations are not silently replaced with a different owner. Bootstrap does not perform its own automatic rollback; inspect the backup and installation before retrying.

Read the [V1 migration guide](https://opencode.ai/docs/migrate-v1/) before running bootstrap on an existing V1 setup. V1 and V2 share the `opencode` command and configuration locations. V2 changes the plugin and server APIs and migrates global terminal preferences into `cli.json` on first startup. Bootstrap installs the matching RevDiff integration, but does not start an interactive OpenCode session or port arbitrary third-party plugins. Start `opencode` once, verify credentials and settings, and rerun bootstrap if Herdr deferred its V2 registration until preference migration. Do not assume V1 plugins work in V2.

## Herdr installation and updates

The bootstrap scripts require both [Herdr TUI](https://herdr.dev/docs/install/) (`herdr`) and the [Herdr GUI](https://herdr.dev/download/) (`herdr-app`). macOS uses the Homebrew formula `herdr` and cask `herdr-app`. Ubuntu, Fedora, Arch, and Omarchy use their official checksum-verifying installers: `https://herdr.dev/install.sh` for the TUI and `https://releases.herdr.dev/app/install.sh` for the GUI. Existing commands on `PATH` are left untouched, regardless of installation method; each missing command is installed independently. Omarchy keeps its existing agent launchers.

The GUI installer adds a Linux app launcher and installs herdr-core if it is missing. The macOS GUI cask requires Apple Silicon; Intel Macs need a manual source build that provides `herdr-app` on `PATH` before bootstrap. Start the TUI manually with `herdr`. The default bootstrap starts the installed GUI when needed for Neovim setup, except on headless Linux. Bootstrap installs the TUI's Pi, Codex, Claude Code, OpenCode, and GitHub Copilot CLI integrations without launching the TUI or replacing tmux.

Update the Homebrew TUI with `./update.sh` or `brew upgrade herdr`, not `herdr update`. Direct Linux TUI installations use `herdr update` separately; `./update.sh` does not update those installations. The GUI supports automatic updates; its Homebrew cask is also included in the updater's package catalog. Intel Macs may require a TUI source build with Rust and Zig when no Homebrew bottle is available.

## Herdr GUI configuration

`.config/herdr-app/` contains the portable GUI preferences, the original Catppuccin layout, the `catppuccin-nvim` and `catppuccin-nvim-gitview` variants, five personal Catppuccin mods, icons, and all four flavor themes. Frappé is the default theme in `settings.json` and the layout's dark theme; the layout retains Latte for light appearance. Shared preferences include dark appearance, disabled ligatures, and disabled telemetry. Fonts use Herdr's defaults; workstation-specific fonts, binary paths, worktree paths, and remote-host definitions are not included. Platform-specific shipped keyboard bindings are not copied.

`bootstrap/link-dotfiles.sh` links an explicit list of portable assets: `settings.json` and the individual personal layout, theme, and mod entries into `${HERDR_APP_HOME:-${XDG_CONFIG_HOME:-$HOME/.config}/herdr-app}`. The home and its `layouts`, `themes`, and `mods` directories remain real. Conflicting managed entries are backed up under `~/.dotfiles-backups/`; directory symlinks require manual migration. Shipped files, layout click state, sessions, sockets, caches, and window state remain machine-local and are not tracked. The mods' generated type declarations and editor configuration are ignored. Extra files in the checkout are not discovered or linked, even if they sit alongside the managed layouts, themes, or mods. Remote machines and connections come from each destination machine's own Herdr/core configuration, not from this repository.

On a fresh machine, the default Herdr layout gets Frappé from settings. To select the full Catppuccin layout after opening the GUI, run `herdr-app do layout.switch --name catppuccin`. Dotfile linking does not copy the runtime state that records the selected layout or launch the app; the GUI mod setup steps below start it when needed. The Catppuccin tab bar's `content.props.panels` in `layouts/catppuccin.json` pins the Files and Changes buttons on every machine, overriding the machine-local welcome selection. Set it to `["files"]`, `["changes"]`, or `[]` to choose the buttons; remove the property to follow Herdr's welcome choices again. Bootstrap already links the layout and its tab mod, so no `shared.json` copy or startup-state edit is needed. Panel open/closed state remains local and remembered per space. The Files and Changes mods run shell/Git commands and read project files; submitting a commit message stages all changes and commits them. These personal clones do not automatically receive shipped-mod fixes.

## Herdr Neovim GUI restore

The default bootstrap runs `bootstrap/herdr-nvim.sh` after linking the GUI configuration. It restores [herdr-nvim](https://github.com/ChmaraX/herdr-nvim) **v1.3.1**, the release used by the tracked `catppuccin-nvim` layout. The two upstream mods and their Neovim runtime stay machine-local; the installer downloads the platform bundle and verifies its SHA-256. No Rust build is needed.

The installer requires a running Herdr GUI and Neovim 0.10+. Do not switch layouts during setup: upstream edits the layout on screen. Bootstrap installs Neovim through `terminal-tools.sh`. If the GUI is installed but not running, it launches `herdr-app` in the background with the selected `HERDR_APP_HOME`, keeps it alive after bootstrap exits, and waits up to 30 seconds for `herdr-app status`. An already-running GUI is reused. On a new workstation:

```sh
./bootstrap/bootstrap.sh
# Only if setup was deferred: open the GUI, then finish setup:
./bootstrap/herdr-nvim.sh
```

On Linux without `DISPLAY` or `WAYLAND_DISPLAY`, a closed GUI is not launched. If the GUI is missing or does not respond after launch, setup is deferred too. Launch attempts are logged in `<HERDR_APP_HOME>/bootstrap-launch.log`. In these cases, the Neovim step prints the finish command and returns successfully without installing the mod. When it is running, the script backs up `keys.json` and `catppuccin-nvim.json`, selects that layout, invokes the pinned official installer, checks the installed runtime and Neovim version, and checks both mods. Repeating it reapplies the same release and repairs its setup. Existing shortcuts are preserved; upstream reports conflicts instead of overwriting them. With free keys, Files / Cmd-E toggles the tree and Neovim, Cmd-O opens the agent-file picker, and Cmd-Shift-E focuses the tree.

`HERDR_APP_HOME` selects a custom GUI home; otherwise `$XDG_CONFIG_HOME/herdr-app` is used. The original `catppuccin` layout remains available. Running this step alone selects `catppuccin-nvim`; the following Gitview step selects the combined layout. If installation or a runtime/mod check fails, the script restores the previous layout selection when possible and reports the configuration backup. It does not roll back partial upstream installer changes; inspect them before retrying. Third-party mod code runs Neovim, `hc`, Git and local file operations, and can read project files and agent session logs.

## Herdr Gitview GUI restore

The default bootstrap runs `bootstrap/herdr-gitview.sh` after `herdr-nvim.sh`. It restores [herdr-gitview](https://github.com/ChmaraX/herdr-gitview) **v0.6.0** and selects the tracked `catppuccin-nvim-gitview` layout. The combined layout retains Neovim's Files panel and pane header, replacing only the Changes panel with Gitview. The original layouts remain available.

Gitview uses the same GUI startup, readiness wait, and headless deferral as Neovim. If setup was deferred, open the GUI, then run:

```sh
./bootstrap/herdr-nvim.sh
./bootstrap/herdr-gitview.sh
```

Gitview requires the linked combined layout, completed Neovim setup, and `git`, `hc`, `bash`, `curl`, and `jq` on PATH. The script backs up the combined layout and existing keys before selecting it, invokes the pinned official checksum-verifying release installer, validates the installed engine with a read-only Git status of this checkout, and checks all nine mods. Repeating the step reapplies the same release. Failure restores the previous layout selection when possible and reports the backup; it does not roll back partial installer changes.

The tracked layout already contains Gitview's Changes entry, making the installer's atomic layout patch a no-op and preserving its dotfile symlink. Binaries, generated absolute paths in `mods/gitview/config.json`, cached images, review notes, traces, and platform-specific key bindings stay machine-local. No Rust toolchain is needed. Existing shortcuts are kept. With free keys, Cmd-Shift-G toggles Changes and Cmd-G opens Gitview in a tab; Linux uses Ctrl-Alt-Shift-G and Ctrl-Alt-G.

Gitview runs programs and reads project files. Staging, unstaging, discarding, and committing modify the chosen repository; discard asks for confirmation. Commit uses staged changes, or stages and commits everything when nothing is staged. Notes can be pasted into an agent's input or submitted explicitly. Diagnostic traces are local under `<HERDR_APP_HOME>/data/gitview/trace`; the command palette can turn tracing off. The upstream GUI is tested on macOS; Linux bundles are available, but upstream marks the Linux GUI untested.

## Herdr configuration

[`bootstrap/link-dotfiles.sh`](../bootstrap/link-dotfiles.sh) links [`.config/herdr/config.toml`](../.config/herdr/config.toml) to `${XDG_CONFIG_HOME:-$HOME/.config}/herdr/config.toml` on every supported platform. The initial settings keep onboarding disabled and accept both `Ctrl-Space` and `Ctrl-B` as the prefix. Other settings use Herdr's built-in defaults.

The containing Herdr directory stays real and machine-local: sockets, logs, session files, recovery snapshots, and plugin state are not linked into the checkout. An existing directory symlink or non-directory path stops linking for manual resolution rather than moving runtime data. A conflicting `config.toml` is backed up under `~/.dotfiles-backups/` before replacement. Correct file links remain unchanged on reruns. An explicit `HERDR_CONFIG_PATH` still overrides Herdr's active config path; the bootstrap scripts leave that custom file untouched.

Herdr's settings UI writes through the file symlink, so preference changes appear in `git diff`. Review them before committing, and keep secrets and machine-specific paths out of the shared file. The source directory's `.gitignore` allows only `config.toml` and `.gitignore` to be tracked. Avoid editing settings while the bootstrap scripts replace the config link.

To link configuration separately and validate it:

```sh
./bootstrap/link-dotfiles.sh
herdr config check
```

TUI configuration linking does not launch, stop, or reload Herdr. Apply changes to an already-running default session with `herdr server reload-config`, or use `herdr --session NAME server reload-config` for a named session. These commands reload configuration; they do not upgrade Herdr or reinstall agent integrations.

## Pi installation and migration

For a missing Pi installation, the bootstrap scripts use the [pi.dev installer](https://pi.dev/docs/latest/quickstart#1-install-pi), which pins all dependencies; update it later with `pi update`. The installer may prompt to start Pi immediately: choose **n** to let the bootstrap scripts continue. Existing Pi installations are left untouched. To migrate an existing npm installation to the managed installer, run `curl -fsSL https://pi.dev/install.sh | sh` separately and confirm migration; the installer verifies the managed release before removing the npm installation. Direct npm installation remains supported upstream but no longer pins transitive dependencies.

## RevDiff and Pi packages

The bootstrap scripts also install [RevDiff](https://github.com/umputun/revdiff). macOS uses its Homebrew formula; Linux installs the checksummed release archive in `~/.local/bin`. Claude Code and Codex receive the `revdiff` and `revdiff-planning` marketplace plugins. Pi receives the RevDiff package plus the [pi-subagents](https://github.com/nicobailon/pi-subagents), [pi-web-access](https://github.com/nicobailon/pi-web-access), [pi-intercom](https://github.com/nicobailon/pi-intercom), and [pi-voice-stt](https://github.com/cgarrot/pi-voice-stt) npm packages. OpenCode receives the version-matched RevDiff integration: V1 gets the command, tool, and plan-review plugin; V2 gets an automatically discovered CLI plugin providing `/revdiff` and plan review, with no agent-callable tool or `cli.json` registration. V2 uses `OPENCODE_CONFIG_DIR`, then `$XDG_CONFIG_HOME/opencode`, then `~/.config/opencode`; V1 uses the fixed default directory. Start a new agent session after running the bootstrap scripts; in Codex, open `/hooks` and trust the RevDiff planning hook before using automatic Plan-mode review.

## Shared harness configuration

The bootstrap scripts clone [drafael/coding-harness](https://github.com/drafael/coding-harness) to `~/code/harness`, preferring SSH and warning before falling back to HTTPS. Existing HTTPS or SSH checkouts are left at their current revision.

The bootstrap scripts link the harness skills into `~/.agents/skills` and `~/.claude/skills`. They also link the shared Pi themes, prompts, `stt.json`, and `AGENTS.md` under `~/.pi/agent`, create `~/.agents/AGENTS.md`, and link `CLAUDE.md` to `~/.claude/CLAUDE.md`. These conflicting paths are backed up under `~/.dotfiles-backups/` before replacement.

### Pi extension links

Pi's `extensions/` stays a real, machine-local directory. The bootstrap scripts link each Git-tracked, direct `.ts` or `.js` harness extension individually; untracked source experiments are not linked. Herdr generates its own regular `herdr-agent-state.ts` there, outside the harness checkout. `PI_CODING_AGENT_DIR` overrides the extension directory and Herdr integration destination; the other harness links keep their existing destinations. Do not also load the linked files through Pi's `settings.extensions` or a local package declaration, which can load them twice.

An existing whole-directory symlink is migrated only if it points to the expected harness directory and contains no extra entries. The old link is backed up without changing its target. Identical regular extension copies are backed up and replaced with file links. Modified files, foreign links, directories at extension filenames, and a versioned `herdr-agent-state.ts` are conflicts: the bootstrap scripts stop for manual resolution rather than overwriting them. Unrelated local extensions stay untouched. Backups live outside Pi's discovery directory; their location is printed by the bootstrap scripts. After a source rename or removal, broken extension links are reported and left for manual retirement.

## Herdr integrations

Each Herdr integration is attempted independently. A Claude configuration conflict, for example, does not prevent OpenCode or Copilot setup. After attempting all five integrations, the bootstrap scripts report any failures and return the first failure's exit status. Conflicting files and symlinks remain untouched for manual resolution; rerunning leaves complete integrations unchanged.

### Pi

After establishing the links, the bootstrap scripts run `herdr integration install pi` only if the integration is missing. Existing regular integration files are preserved. After upgrading Herdr, refresh explicitly with the same command, then restart Pi or run `/reload`. `herdr integration status` reports the integration version; the bootstrap scripts do not parse that human-readable output or upgrade integrations automatically. Live status reporting and session resume require Pi to run inside Herdr.

### Codex

Codex integration setup requires Python 3.11+ (standard-library TOML parsing) and jq on `PATH`; the bootstrap scripts check this prerequisite rather than installing or upgrading Python automatically. They inspect `${CODEX_HOME:-$HOME/.codex}/herdr-agent-state.sh`, `hooks.json`, and `config.toml` before invoking Herdr. A structurally complete integration is left untouched. A missing or recognized partial integration is installed or repaired with `herdr integration install codex`, after backing up existing affected files under `~/.dotfiles-backups/`. Herdr merges its SessionStart registration and enables `[features].hooks`; unrelated settings and hooks are preserved by its native installer.

Malformed configuration, symlinked managed paths, an unrecognized script at Herdr's filename, and explicitly disabled `features.hooks = false` stop Codex setup before native writes. If hooks are disabled intentionally, review that choice before enabling them and rerunning. The bootstrap scripts validate all three artifacts after installation: Herdr's own status can report "current" even when the hook registration is missing. Native installation is not a multi-file transaction; on failure, inspect the reported partial state and backups before retrying. Native uninstall leaves `config.toml` unchanged and is not a rollback substitute. Do not run the bootstrap scripts concurrently with other Codex configuration writers. Integration versions are not upgraded automatically; refresh explicitly after Herdr upgrades, as with Pi.

### Claude Code

Claude Code integration setup uses the same Python 3.11+ and jq prerequisites. The bootstrap scripts inspect `${CLAUDE_CONFIG_DIR:-$HOME/.claude}/hooks/herdr-agent-state.sh` and `settings.json`. A complete integration is left untouched, including older script versions. Missing or recognized partial installations are backed up and installed or repaired with `herdr integration install claude`. Herdr merges its SessionStart registration while preserving unrelated settings, plugins, and hooks. The generated script and its directory stay machine-local; existing harness skills and instruction links are unchanged, including their destinations when `CLAUDE_CONFIG_DIR` is set.

Claude setup stops before Herdr writes if settings are malformed, `disableAllHooks` is true, managed paths are symlinks, the script is unrecognized, or a registration for that script has a custom command or matcher. The bootstrap scripts preserve Herdr's native `^(startup|resume|clear|compact|fork)$` matcher rather than broadening it. Resolve custom or legacy registrations manually before rerunning; the bootstrap scripts will not silently broaden their scope. Installation is validated structurally; Herdr's status alone does not detect missing registration or disabled hooks.

Claude backups are saved under `~/.dotfiles-backups/`, with their location printed. On installation failure, inspect both affected paths and the backups before retrying; the bootstrap scripts do not automatically uninstall or restore files. Do not run the bootstrap scripts concurrently with other Claude settings writers. After upgrading Herdr, refresh explicitly with `herdr integration install claude`; the bootstrap scripts do not upgrade complete integrations automatically or restart sessions. Verify activation with a new Claude session inside Herdr. The hook reports session identity; managed or project policies can still prevent execution, and the bootstrap scripts do not validate live hook delivery or session resume.

### OpenCode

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

## Pi Voice STT

Pi Voice STT uses the harness provider profiles and the plugin's platform capture defaults: `avfoundation` / `:0` on macOS and `pulse` / `default` on Linux (PulseAudio or PipeWire's PulseAudio compatibility service). Microphone capture requires `ffmpeg`, a working input device, and the selected provider's API key (the shared default uses `GROQ_API_KEY`). On Linux, check that `ffmpeg -devices` lists `pulse`; ALSA-only systems can use `capture.inputFormat: "alsa"` and `capture.input: "default"` in a machine-specific config selected with `PI_STT_CONFIG`. Audio-file transcription does not require microphone capture. The bootstrap scripts do not test microphones or configure audio services. If an older harness checkout lacks `stt.json`, the bootstrap scripts warn and leave the local STT config untouched; update the checkout manually and rerun the bootstrap scripts.
