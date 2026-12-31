#!/bin/sh
set -eu

repository=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/opencode-bootstrap-test.XXXXXX")
trap 'rm -rf "$work"' EXIT HUP INT TERM
cp "$repository/bootstrap/lib.sh" "$repository/bootstrap/packages.sh" "$work/"
sed '$d' "$repository/bootstrap/coding-agents.sh" >"$work/coding-agents.sh"
cat >>"$work/coding-agents.sh" <<'EOF'
PLATFORM=${TEST_PLATFORM:-macos}
install_pi() { : >"$HOME/pi-attempted"; }
install_agents
finish_steps
EOF
sed '$d' "$repository/bootstrap/coding-agents.sh" >"$work/revdiff.sh"
printf '\ninstall_opencode_revdiff_integration\n' >>"$work/revdiff.sh"
mkdir -p "$work/bin" "$work/home"
for tool in claude codex pi herdr herdr-app npm; do
  printf '#!/bin/sh\nexit 99\n' >"$work/bin/$tool"
  chmod +x "$work/bin/$tool"
done
cat >"$work/bin/curl" <<'EOF'
#!/bin/sh
set -eu
printf '%s\n' "$*" >>"$CALLS"
[ "${CURL_FAIL:-0}" = 0 ] || exit 22
[ "$1" = -fsSL ]
[ "$2" = https://opencode.ai/v2/install ]
[ "$3" = -o ]
cat >"$4" <<'INSTALLER'
#!/bin/bash
set -eu
[ "$#" -eq 1 ] && [ "$1" = --no-modify-path ]
[ "${INSTALLER_FAIL:-0}" = 0 ] || exit 42
[ "${INSTALLER_NO_BINARY:-0}" = 0 ] || exit 0
mkdir -p "$HOME/.opencode/bin"
printf '#!/bin/sh\nprintf "2.4.2\\n"\n' >"$HOME/.opencode/bin/opencode"
chmod +x "$HOME/.opencode/bin/opencode"
INSTALLER
EOF
chmod +x "$work/bin/curl"
export HOME="$work/home" PATH="$work/bin:/usr/bin:/bin" CALLS="$work/calls"
: >"$CALLS"

for platform in macos ubuntu fedora arch; do
  TEST_PLATFORM=$platform sh "$work/coding-agents.sh"
  [ "$("$HOME/.opencode/bin/opencode" --version)" = 2.4.2 ]
  rm "$HOME/.opencode/bin/opencode"
done
[ "$(wc -l <"$CALLS" | tr -d ' ')" = 4 ]

# Existing V2 installations must not be reinstalled.
for version in 2.4.2 'opencode v2.4.2'; do
  printf '#!/bin/sh\nprintf "%s\\n"\n' "$version" >"$work/bin/opencode"
  chmod +x "$work/bin/opencode"
  sh "$work/coding-agents.sh"
  [ "$(opencode --version)" = "$version" ]
done
rm "$work/bin/opencode"
TEST_PLATFORM=omarchy sh "$work/coding-agents.sh"
[ ! -e "$HOME/.opencode/bin/opencode" ]
[ "$(wc -l <"$CALLS" | tr -d ' ')" = 4 ]

if CURL_FAIL=1 sh "$work/coding-agents.sh" >"$work/error" 2>&1; then exit 1; fi
grep -Fq 'failed to download the OpenCode installer' "$work/error"
if INSTALLER_FAIL=1 sh "$work/coding-agents.sh" >"$work/error" 2>&1; then exit 1; fi
grep -Fq 'OpenCode installer failed with status 42' "$work/error"
if INSTALLER_NO_BINARY=1 sh "$work/coding-agents.sh" >"$work/error" 2>&1; then exit 1; fi
grep -Fq 'required command not found: opencode' "$work/error"

# Exercise automatic V1 migration through the public install_agents entrypoint.
# The external upgrader checks that snapshots exist before it is allowed to run.
cat >"$work/migration-fixture" <<'EOF'
#!/bin/sh
set -eu
case "$*" in
  --version) cat "$MIGRATION_STATE/version" ;;
  'upgrade --help')
    [ "$MIGRATION_MODE" != unsupported ] || exit 0
    if [ "$(cat "$MIGRATION_STATE/version")" = 1.17.9 ]; then
      printf '%s\n' 'opencode upgrade [target]' '  -m, --method'
    else
      printf '%s\n' '--major' >&2
    fi
    ;;
  upgrade|'upgrade --major')
    snapshot=$(find "$HOME/.dotfiles-backups" -name version.txt -print)
    [ -f "$snapshot" ]
    [ "$(cat "$snapshot")" = "$INITIAL_VERSION" ]
    if [ -d "$MIGRATION_CONFIG" ]; then
      cmp "${snapshot%/*}/$MIGRATION_SNAPSHOT_DIR/opencode.json" "$MIGRATION_CONFIG/opencode.json"
      cmp "${snapshot%/*}/$MIGRATION_SNAPSHOT_DIR/plugins/custom.js" "$MIGRATION_CONFIG/plugins/custom.js"
    fi
    if [ -n "${OPENCODE_CONFIG_DIR:-}" ]; then
      cmp "${snapshot%/*}/config/opencode.json" "$XDG_CONFIG_HOME/opencode/opencode.json"
    fi
    if [ -f "$MIGRATION_PREFERENCES" ]; then
      cmp "${snapshot%/*}/kv.json" "$MIGRATION_PREFERENCES"
    fi
    printf '%s\n' "$*" >>"$MIGRATION_STATE/calls"
    if [ "$#" = 1 ]; then
      case $MIGRATION_MODE in
        legacy) printf '1.19.6\n' >"$MIGRATION_STATE/version" ;;
        legacy-direct) printf '2.4.2\n' >"$MIGRATION_STATE/version" ;;
        legacy-failed) exit 42 ;;
        legacy-stuck) exit 0 ;;
        *) exit 99 ;;
      esac
      exit 0
    fi
    case ${MIGRATION_MODE:-} in
      failed) exit 42 ;;
      silent) exit 0 ;;
      missing) rm "$0"; exit 0 ;;
    esac
    printf '2.4.2\n' >"$MIGRATION_STATE/version"
    ;;
  *) exit 99 ;;
esac
EOF
for scenario in default xdg override linked empty backup-failed failed silent missing unsupported invalid \
  legacy legacy-direct legacy-failed legacy-stuck; do
  HOME="$work/migration-$scenario-home"
  export HOME
  unset XDG_CONFIG_HOME XDG_STATE_HOME OPENCODE_CONFIG_DIR
  MIGRATION_STATE="$HOME/test-state"
  MIGRATION_MODE=$scenario
  MIGRATION_CONFIG="$HOME/.config/opencode"
  MIGRATION_SNAPSHOT_DIR=config
  MIGRATION_PREFERENCES="$HOME/.local/state/opencode/kv.json"
  case $scenario in
    xdg)
      XDG_CONFIG_HOME="$HOME/config with spaces"; export XDG_CONFIG_HOME
      XDG_STATE_HOME="$HOME/state with spaces"; export XDG_STATE_HOME
      MIGRATION_CONFIG="$XDG_CONFIG_HOME/opencode"
      MIGRATION_PREFERENCES="$XDG_STATE_HOME/opencode/kv.json"
      ;;
    override)
      XDG_CONFIG_HOME="$HOME/global-config"; export XDG_CONFIG_HOME
      mkdir -p "$XDG_CONFIG_HOME/opencode"
      printf '{"globalSetting":"preserve"}\n' >"$XDG_CONFIG_HOME/opencode/opencode.json"
      OPENCODE_CONFIG_DIR="$HOME/OpenCode's config"; export OPENCODE_CONFIG_DIR
      MIGRATION_CONFIG=$OPENCODE_CONFIG_DIR
      MIGRATION_SNAPSHOT_DIR=config-override
      ;;
    linked)
      mkdir -p "$HOME/.config" "$HOME/shared-config"
      ln -s "$HOME/shared-config" "$MIGRATION_CONFIG"
      ;;
  esac
  mkdir -p "$MIGRATION_STATE"
  case $scenario in
    legacy*) INITIAL_VERSION=1.17.9 ;;
    invalid) INITIAL_VERSION=unknown ;;
    *) INITIAL_VERSION=1.19.6 ;;
  esac
  export INITIAL_VERSION
  printf '%s\n' "$INITIAL_VERSION" >"$MIGRATION_STATE/version"
  : >"$MIGRATION_STATE/calls"
  if [ "$scenario" != empty ]; then
    mkdir -p "$MIGRATION_CONFIG/plugins" "$(dirname "$MIGRATION_PREFERENCES")"
    printf '{"model":"user-model"}\n' >"$MIGRATION_CONFIG/opencode.json"
    printf '// user plugin\n' >"$MIGRATION_CONFIG/plugins/custom.js"
    printf '{"theme":"user-theme"}\n' >"$MIGRATION_PREFERENCES"
  fi
  if [ "$scenario" = backup-failed ]; then
    printf 'not a directory\n' >"$HOME/.dotfiles-backups"
  fi
  export MIGRATION_STATE MIGRATION_MODE MIGRATION_CONFIG MIGRATION_PREFERENCES MIGRATION_SNAPSHOT_DIR
  cp "$work/migration-fixture" "$work/bin/opencode"
  chmod +x "$work/bin/opencode"

  status=0
  sh "$work/coding-agents.sh" >"$work/migration-output" 2>&1 || status=$?
  [ -f "$HOME/pi-attempted" ]
  case $scenario in
    backup-failed)
      [ "$status" = 1 ]
      [ ! -s "$MIGRATION_STATE/calls" ]
      continue
      ;;
    unsupported|invalid)
      [ "$status" = 1 ]
      [ ! -s "$MIGRATION_STATE/calls" ]
      [ ! -e "$HOME/.dotfiles-backups" ]
      continue
      ;;
    failed|silent|missing|legacy-failed|legacy-stuck)
      [ "$status" = 1 ]
      grep -Eq '^error: OpenCode .*backup: ' "$work/migration-output"
      if [ "$scenario" = legacy-stuck ]; then
        grep -Fq 'still lacks upgrade --major' "$work/migration-output"
      fi
      ;;
    *)
      if [ "$status" != 0 ]; then
        cat "$work/migration-output" >&2
        exit 1
      fi
      [ "$(opencode --version)" = 2.4.2 ]
      # A second bootstrap neither migrates again nor creates another backup.
      sh "$work/coding-agents.sh"
      ;;
  esac
  case $scenario in
    legacy) printf 'upgrade\nupgrade --major\n' ;;
    legacy-*) printf 'upgrade\n' ;;
    *) printf 'upgrade --major\n' ;;
  esac >"$MIGRATION_STATE/expected"
  cmp "$MIGRATION_STATE/expected" "$MIGRATION_STATE/calls"
  snapshot=$(find "$HOME/.dotfiles-backups" -name version.txt -print)
  [ "$(cat "$snapshot")" = "$INITIAL_VERSION" ]
  [ -n "$(find "${snapshot%/*}" -prune -type d -perm 0700 -print)" ]
  if [ "$scenario" != empty ]; then
    cmp "${snapshot%/*}/$MIGRATION_SNAPSHOT_DIR/opencode.json" "$MIGRATION_CONFIG/opencode.json"
    cmp "${snapshot%/*}/$MIGRATION_SNAPSHOT_DIR/plugins/custom.js" "$MIGRATION_CONFIG/plugins/custom.js"
    cmp "${snapshot%/*}/kv.json" "$MIGRATION_PREFERENCES"
  fi
done
unset XDG_CONFIG_HOME XDG_STATE_HOME OPENCODE_CONFIG_DIR
HOME="$work/home"; export HOME
rm "$work/bin/opencode"

# Omarchy must not migrate even when a V1 command is already present.
printf '#!/bin/sh\nexit 99\n' >"$work/bin/opencode"
chmod +x "$work/bin/opencode"
TEST_PLATFORM=omarchy sh "$work/coding-agents.sh"
rm "$work/bin/opencode"

# Fake only the external clone/setup boundary. Bootstrap must recognize the
# upstream V2 layout, not demand the obsolete V1 files or config registration.
cat >"$work/bin/git" <<'EOF'
#!/bin/sh
set -eu
printf '%s\n' "$*" >>"$CLONES"
[ "$1" = clone ]
mkdir -p "$5/plugins/opencode"
cp "$SETUP_FIXTURE" "$5/plugins/opencode/setup.sh"
EOF
cat >"$work/setup-fixture" <<'EOF'
#!/bin/bash
set -eu
[ "${SETUP_FAIL:-0}" = 0 ] || exit 42
version=$(opencode --version)
case $version in
  2.*)
    root="${OPENCODE_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/opencode}/plugins/revdiff"
    mkdir -p "$root/scripts"
    for file in tui.ts claims.ts launcher.ts package.json scripts/launch-revdiff.sh scripts/agentdeck-window.sh; do
      printf 'fixture\n' >"$root/$file"
    done
    ;;
  1.*)
    root="$HOME/.config/opencode"
    mkdir -p "$root/commands" "$root/tools" "$root/plugins"
    for file in commands/revdiff.md tools/revdiff.ts tools/launch-revdiff.sh plugins/revdiff-plan-review.ts plugins/launch-plan-review.sh; do
      printf 'fixture\n' >"$root/$file"
    done
    printf '{"plugin":["./plugins/revdiff-plan-review.ts"]}\n' >"$root/opencode.json"
    ;;
  *) exit 99 ;;
esac
EOF
chmod +x "$work/bin/git"
export SETUP_FIXTURE="$work/setup-fixture" CLONES="$work/clones"
printf '#!/bin/sh\nprintf "2.4.2\\n"\n' >"$work/bin/opencode"
chmod +x "$work/bin/opencode"
: >"$CLONES"
for destination in default xdg override; do
  unset XDG_CONFIG_HOME OPENCODE_CONFIG_DIR
  HOME="$work/$destination-home"
  export HOME
  root="$HOME/.config/opencode"
  case $destination in
    xdg) XDG_CONFIG_HOME="$HOME/config with spaces"; export XDG_CONFIG_HOME; root="$XDG_CONFIG_HOME/opencode" ;;
    override)
      XDG_CONFIG_HOME="$HOME/unused"; export XDG_CONFIG_HOME
      OPENCODE_CONFIG_DIR="$HOME/OpenCode's config"; export OPENCODE_CONFIG_DIR; root=$OPENCODE_CONFIG_DIR
      ;;
  esac
  sh "$work/revdiff.sh"
  [ -f "$root/plugins/revdiff/tui.ts" ]
  [ ! -e "$root/opencode.json" ]
  [ ! -e "$root/cli.json" ]
  before=$(wc -l <"$CLONES")
  sh "$work/revdiff.sh"
  [ "$(wc -l <"$CLONES")" = "$before" ]
  rm "$root/plugins/revdiff/claims.ts"
  sh "$work/revdiff.sh"
  [ -f "$root/plugins/revdiff/claims.ts" ]
done

# V1 still uses its own layout. It must not satisfy a subsequent V2 check.
unset OPENCODE_CONFIG_DIR XDG_CONFIG_HOME
HOME="$work/v1-home"; export HOME
printf '#!/bin/sh\nprintf "1.19.6\\n"\n' >"$work/bin/opencode"
sh "$work/revdiff.sh"
[ -f "$HOME/.config/opencode/plugins/revdiff-plan-review.ts" ]
before=$(wc -l <"$CLONES")
sh "$work/revdiff.sh"
[ "$(wc -l <"$CLONES")" = "$before" ]
printf '#!/bin/sh\nprintf "2.4.2\\n"\n' >"$work/bin/opencode"
if SETUP_FAIL=1 sh "$work/revdiff.sh" >"$work/error" 2>&1; then exit 1; fi
grep -Fq 'OpenCode RevDiff integration failed with status 42' "$work/error"
sh "$work/revdiff.sh"
[ -f "$HOME/.config/opencode/plugins/revdiff/tui.ts" ]

printf 'OpenCode V2 installation, automatic V1 migration, backups, failures, Omarchy, and V1/V2 RevDiff layout checks passed.\n'
