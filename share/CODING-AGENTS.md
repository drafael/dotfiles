# Coding-agent setup with bootstrap scripts

The [workstation bootstrap scripts](../README.md#bootstrap-scripts) run [`bootstrap/coding-agents.sh`](../bootstrap/coding-agents.sh).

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

If V1 lacks `--major`, bootstrap first runs `opencode upgrade` once. If that activates V2, bootstrap skips the major upgrade. If the updated V1 still lacks `--major`, update it with its package manager and rerun bootstrap.

For V1 releases that support it, bootstrap runs `opencode upgrade --major`, which keeps the detected installation owner: native installs are replaced in place, npm-family installs move from `opencode-ai` to `@opencode/cli`, and Homebrew installs move to `anomalyco/tap/opencode-v2`. Upstream attempts to restore package-managed V1 if V2 installation fails. Bootstrap independently verifies that the active `opencode` reports V2; a failed command, missing executable, or V1 still on `PATH` stops setup with the backup location. Unknown or unsupported installations are not silently replaced with a different owner. Bootstrap does not perform its own automatic rollback; inspect the backup and installation before retrying.

Read the [V1 migration guide](https://opencode.ai/docs/migrate-v1/) before running bootstrap on an existing V1 setup. V1 and V2 share the `opencode` command and configuration locations. V2 changes the plugin and server APIs and migrates global terminal preferences into `cli.json` on first startup. Bootstrap installs the matching RevDiff integration, but does not start an interactive OpenCode session or port arbitrary third-party plugins. Start `opencode` once, verify credentials and settings, and rerun bootstrap if Herdr deferred its V2 registration until preference migration. Do not assume V1 plugins work in V2.

## Herdr

See the [Herdr guide](HERDR.md) for installation, updates, TUI/GUI configuration, Neovim/Gitview restore, full keybindings, and [agent integration prerequisites and recovery](HERDR.md#agent-integrations).

## Pi installation and migration

For a missing Pi installation, the bootstrap scripts use the [pi.dev installer](https://pi.dev/docs/latest/quickstart#1-install-pi), which pins all dependencies; update it later with `pi update`. The installer may prompt to start Pi immediately: choose **n** to let the bootstrap scripts continue. Existing Pi installations are left untouched. To migrate an existing npm installation to the managed installer, run `curl -fsSL https://pi.dev/install.sh | sh` separately and confirm migration; the installer verifies the managed release before removing the npm installation. Direct npm installation remains supported upstream but no longer pins transitive dependencies.

## RevDiff and Pi packages

The bootstrap scripts also install [RevDiff](https://github.com/umputun/revdiff). macOS uses its Homebrew formula; Linux installs the checksummed release archive in `~/.local/bin`. Claude Code and Codex receive the `revdiff` and `revdiff-planning` marketplace plugins. Pi receives the RevDiff package plus the [pi-subagents](https://github.com/nicobailon/pi-subagents), [pi-web-access](https://github.com/nicobailon/pi-web-access), [pi-intercom](https://github.com/nicobailon/pi-intercom), and [pi-voice-stt](https://github.com/cgarrot/pi-voice-stt) npm packages. OpenCode receives the version-matched RevDiff integration: V1 gets the command, tool, and plan-review plugin; V2 gets an automatically discovered CLI plugin providing `/revdiff` and plan review, with no agent-callable tool or `cli.json` registration. V2 uses `OPENCODE_CONFIG_DIR`, then `$XDG_CONFIG_HOME/opencode`, then `~/.config/opencode`; V1 uses the fixed default directory. Start a new agent session after running the bootstrap scripts; in Codex, open `/hooks` and trust the RevDiff planning hook before using automatic Plan-mode review.

## Shared harness configuration

The bootstrap scripts clone [drafael/coding-harness](https://github.com/drafael/coding-harness) to `~/code/harness`, preferring SSH and warning before falling back to HTTPS. Existing HTTPS or SSH checkouts are left at their current revision.

The bootstrap scripts link `~/code/harness/skills` into `~/.agents/skills`, the shared user skill location supported by [Pi](https://docs.pi.dev/latest/skills), [Codex](https://learn.chatgpt.com/docs/build-skills), and [OpenCode](https://opencode.ai/docs/skills/). They do not create skill links under `~/.codex`, `~/.pi/agent`, or `~/.config/opencode`, and leave existing agent-specific skill paths untouched.

Claude setup is unchanged: `~/code/harness/.claude/skills` links into `~/.claude/skills`. That source directory contains versioned skill symlinks; bootstrap does not regenerate them. Checkouts without the shared or Claude skills directory must be updated manually before rerunning bootstrap. Existing equivalent relative links are preserved; conflicting shared or Claude skill paths are backed up under `~/.dotfiles-backups/` before replacement.

The bootstrap scripts also link the shared Pi themes, prompts, `stt.json`, and `AGENTS.md` under `~/.pi/agent`, create `~/.agents/AGENTS.md`, and link `CLAUDE.md` to `~/.claude/CLAUDE.md`, backing up conflicting paths before replacement.

### Pi extension links

Pi's `extensions/` stays a real, machine-local directory. The bootstrap scripts link each Git-tracked, direct `.ts` or `.js` harness extension individually; untracked source experiments are not linked. Herdr's [Pi integration](HERDR.md#pi) generates its own regular `herdr-agent-state.ts` there, outside the harness checkout. `PI_CODING_AGENT_DIR` overrides the extension directory and Herdr integration destination; the other harness links keep their existing destinations. Do not also load the linked files through Pi's `settings.extensions` or a local package declaration, which can load them twice.

An existing whole-directory symlink is migrated only if it points to the expected harness directory and contains no extra entries. The old link is backed up without changing its target. Identical regular extension copies are backed up and replaced with file links. Modified files, foreign links, directories at extension filenames, and a versioned `herdr-agent-state.ts` are conflicts: the bootstrap scripts stop for manual resolution rather than overwriting them. Unrelated local extensions stay untouched. Backups live outside Pi's discovery directory; their location is printed by the bootstrap scripts. After a source rename or removal, broken extension links are reported and left for manual retirement.

## Pi Voice STT

Pi Voice STT uses the harness provider profiles and the plugin's platform capture defaults: `avfoundation` / `:0` on macOS and `pulse` / `default` on Linux (PulseAudio or PipeWire's PulseAudio compatibility service). Microphone capture requires `ffmpeg`, a working input device, and the selected provider's API key (the shared default uses `GROQ_API_KEY`). On Linux, check that `ffmpeg -devices` lists `pulse`; ALSA-only systems can use `capture.inputFormat: "alsa"` and `capture.input: "default"` in a machine-specific config selected with `PI_STT_CONFIG`. Audio-file transcription does not require microphone capture. The bootstrap scripts do not test microphones or configure audio services. If an older harness checkout lacks `stt.json`, the bootstrap scripts warn and leave the local STT config untouched; update the checkout manually and rerun the bootstrap scripts.
