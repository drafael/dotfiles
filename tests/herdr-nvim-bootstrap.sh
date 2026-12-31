#!/bin/sh
set -eu

repository=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/herdr-nvim-bootstrap-test.XXXXXX")
trap 'rm -rf "$work"' EXIT HUP INT TERM
mkdir -p "$work/bootstrap" "$work/bin"
cp "$repository/bootstrap/lib.sh" "$repository/bootstrap/packages.sh" "$work/bootstrap/"
sed '$d' "$repository/bootstrap/herdr-nvim.sh" >"$work/bootstrap/herdr-nvim.sh"
printf '\nbootstrap_init() { PLATFORM=${TEST_PLATFORM:-macos}; }\nmain "$@"\n' >>"$work/bootstrap/herdr-nvim.sh"
ln -s "$(command -v jq)" "$work/bin/jq"
cat >"$work/bin/herdr-app" <<'EOF'
#!/bin/sh
set -eu
if [ "$#" -eq 0 ]; then
  printf 'launch\n' >>"$CALLS"
  if [ "${LAUNCH_FAIL:-0}" = 1 ]; then printf 'fixture launch failure\n' >&2; exit 42; fi
  printf '%s\n' "$HERDR_APP_HOME" >"$STATE/started"
  exit 0
fi
printf '%s\n' "$*" >>"$CALLS"
case $1 in
  status)
    if [ "${STATUS_FAIL:-0}" = 1 ]; then
      [ -f "$STATE/started" ] && [ "${STARTUP_TIMEOUT:-0}" = 0 ] || exit 1
      attempts=0
      if [ -f "$STATE/startup-polls" ]; then attempts=$(cat "$STATE/startup-polls"); fi
      attempts=$((attempts + 1))
      printf '%s\n' "$attempts" >"$STATE/startup-polls"
      [ "$attempts" -ge 3 ] || exit 1
    fi
    if [ "${INVALID_STATUS:-0}" = 1 ]; then printf '{}\n'; else cat "$STATE/layout.json"; fi
    ;;
  do)
    [ "$2" = layout.switch ] && [ "$3" = --name ]
    jq -n --arg name "$4" '{layout:$name}' >"$STATE/layout.json"
    ;;
  check)
    printf '%s\n' 'WARN fixture: a reload stranded script tasks' >&2
    [ -f "$2/main.js" ]
    [ "${CHECK_FAIL:-0}" = 0 ]
    ;;
  *) exit 99 ;;
esac
EOF
cat >"$work/bin/curl" <<'EOF'
#!/bin/sh
set -eu
printf '%s\n' "$*" >>"$DOWNLOADS"
[ "${CURL_FAIL:-0}" = 0 ] || exit 22
[ "$1" = -fsSL ]
[ "$2" = https://raw.githubusercontent.com/ChmaraX/herdr-nvim/v1.3.1/install.sh ]
[ "$3" = -o ]
cp "$INSTALLER_FIXTURE" "$4"
EOF
cat >"$work/installer" <<'EOF'
#!/bin/sh
set -eu
[ "$#" -eq 8 ]
[ "$1" = --app ] && [ "$2" = --version ] && [ "$3" = v1.3.1 ] && [ "$4" = -- ]
[ "$5" = --home ] && [ "$6" = "$HERDR_APP_HOME" ]
[ "$7" = --app-bin ] && [ "$8" = "$TEST_BIN/herdr-app" ]
# The shared layout already has the tree and keeps Herdr's stock pane header.
[ "$(jq -r '.. | objects | select(.id? == "files") | .content.mod' "$HERDR_APP_HOME/layouts/dev.json")" = herdr-nvim ]
[ "$(jq -r '.. | objects | select(.id? == "main") | .content.pane.header.content.mod' "$HERDR_APP_HOME/layouts/dev.json")" = sheet-pane ]
# Configuration must already be backed up and the intended layout selected.
[ "$(jq -r .layout "$STATE/layout.json")" = dev ]
find "$HOME/.dotfiles-backups" -name keys.json -print | grep -q .
[ "${INSTALLER_FAIL:-0}" = 0 ] || exit 42
for mod in herdr-nvim herdr-nvim-header; do
  mkdir -p "$HERDR_APP_HOME/mods/$mod"
  printf '// installed fixture\n' >"$HERDR_APP_HOME/mods/$mod/main.js"
done
mkdir -p "$HERDR_APP_HOME/mods/herdr-nvim/bin"
cat >"$HERDR_APP_HOME/mods/herdr-nvim/bin/herdr-nvim" <<'NVIM'
#!/bin/sh
set -eu
[ "$*" = app-nvim-check ]
[ "${RUNTIME_FAIL:-0}" = 0 ]
printf '{"ok":true}\n'
NVIM
chmod +x "$HERDR_APP_HOME/mods/herdr-nvim/bin/herdr-nvim"
jq '.global["cmd-e"] //= "mod.open:herdr-nvim"' "$HERDR_APP_HOME/keys.json" >"$STATE/keys-next"
cp "$STATE/keys-next" "$HERDR_APP_HOME/keys.json"
printf 'installed\n' >>"$STATE/installs"
EOF
# Keep readiness tests fast while still allowing the background launcher to
# execute; count sleeps to prove the startup timeout is bounded.
REAL_SLEEP=$(command -v sleep)
export REAL_SLEEP
cat >"$work/bin/sleep" <<'EOF'
#!/bin/sh
set -eu
[ "$1" = 1 ]
printf '.\n' >>"$STATE/sleeps"
exec "$REAL_SLEEP" 0.01
EOF
chmod +x "$work/bin/herdr-app" "$work/bin/curl" "$work/bin/sleep"
export TEST_BIN="$work/bin" INSTALLER_FIXTURE="$work/installer"
export PATH="$work/bin:/usr/bin:/bin"

fixture() {
  unset STATUS_FAIL INVALID_STATUS CURL_FAIL INSTALLER_FAIL CHECK_FAIL RUNTIME_FAIL LAUNCH_FAIL STARTUP_TIMEOUT
  unset XDG_CONFIG_HOME HERDR_APP_HOME DISPLAY WAYLAND_DISPLAY TEST_PLATFORM
  HOME="$work/$1-home"
  STATE="$HOME/test-state"
  CALLS="$STATE/calls"
  DOWNLOADS="$STATE/downloads"
  HERDR_APP_HOME="$HOME/.config/herdr-app"
  export HOME STATE CALLS DOWNLOADS HERDR_APP_HOME
  mkdir -p "$HERDR_APP_HOME/layouts" "$STATE"
  cp "$repository/.config/herdr-app/layouts/dev.json" "$HERDR_APP_HOME/layouts/"
  printf '{"global":{"cmd-o":"user-command"},"terminal":{"cmd-c":"terminal.copy"}}\n' >"$HERDR_APP_HOME/keys.json"
  cp "$HERDR_APP_HOME/keys.json" "$STATE/keys-before.json"
  printf '{"layout":"main"}\n' >"$STATE/layout.json"
  printf '{"machine-local":"keep"}\n' >"$HERDR_APP_HOME/shared.json"
  : >"$CALLS"
  : >"$DOWNLOADS"
}

run_expect() {
  expected=$1
  shift
  status=0
  sh "$work/bootstrap/herdr-nvim.sh" "$@" >"$work/output" 2>"$work/error" || status=$?
  if [ "$status" -ne "$expected" ]; then
    printf 'expected status %s, got %s\n' "$expected" "$status" >&2
    cat "$work/output" "$work/error" >&2
    exit 1
  fi
}

for platform in macos ubuntu fedora arch omarchy; do
  fixture "$platform"
  TEST_PLATFORM=$platform run_expect 0
  [ "$(jq -r .layout "$STATE/layout.json")" = dev ]
  [ "$(jq -r '.global["cmd-o"]' "$HERDR_APP_HOME/keys.json")" = user-command ]
  [ "$(jq -r '.global["cmd-e"]' "$HERDR_APP_HOME/keys.json")" = mod.open:herdr-nvim ]
  grep -Fxq "check $HERDR_APP_HOME/mods/herdr-nvim" "$CALLS"
  grep -Fxq "check $HERDR_APP_HOME/mods/herdr-nvim-header" "$CALLS"
  grep -Fq machine-local "$HERDR_APP_HOME/shared.json"
  snapshot=$(find "$HOME/.dotfiles-backups" -name keys.json -print)
  cmp "$snapshot" "$STATE/keys-before.json"
  run_expect 0
  [ "$(grep -c '^do layout.switch' "$CALLS")" = 1 ]
  [ "$(wc -l <"$STATE/installs" | tr -d ' ')" = 2 ]
  [ "$(grep -Fxc launch "$CALLS")" = 0 ]
done

# Direct mod setup fills missing GUI links without replacing personal settings
# or touching shell/TUI configuration.
fixture auto-links
mkdir -p "$work/.config/herdr-app/layouts"
cp "$repository/.config/herdr-app/layouts/dev.json" "$work/.config/herdr-app/layouts/"
printf '{"source":true}\n' >"$work/.config/herdr-app/settings.json"
cp "$work/.config/herdr-app/settings.json" "$work/.config/herdr-app/settings.macos.json"
printf '{"personal":true}\n' >"$HERDR_APP_HOME/settings.json"
printf 'keep my shell\n' >"$HOME/.zshrc"
rm "$HERDR_APP_HOME/layouts/dev.json"
run_expect 0
[ -L "$HERDR_APP_HOME/layouts/dev.json" ]
grep -Fxq '{"personal":true}' "$HERDR_APP_HOME/settings.json"
grep -Fxq 'keep my shell' "$HOME/.zshrc"
[ ! -e "$HOME/.config/herdr" ]
rm -rf "$work/.config"

fixture log-creation-failure
cat >"$TEST_BIN/mktemp" <<'EOF'
#!/bin/sh
printf 'fixture log creation failure\n' >&2
exit 1
EOF
chmod +x "$TEST_BIN/mktemp"
run_expect 1
rm "$TEST_BIN/mktemp"
grep -Fq 'fixture log creation failure' "$work/error"
[ "$(jq -r .layout "$STATE/layout.json")" = main ]
[ ! -s "$DOWNLOADS" ]

fixture private-log
run_expect 0
if grep -Fq 'WARN fixture: a reload stranded script tasks' "$work/error"; then exit 1; fi
setup_log=$(find "$HERDR_APP_HOME" -name 'bootstrap-herdr-nvim.*' -type f -print)
[ -n "$setup_log" ]
[ -n "$(find "$setup_log" -perm 0600 -print)" ]
grep -Fq 'WARN fixture: a reload stranded script tasks' "$setup_log"
grep -Fq "$setup_log" "$work/output"

fixture custom
XDG_CONFIG_HOME="$HOME/other-config"; export XDG_CONFIG_HOME
mv "$HERDR_APP_HOME" "$HOME/Herdr's custom GUI home"
HERDR_APP_HOME="$HOME/Herdr's custom GUI home"; export HERDR_APP_HOME
run_expect 0
[ -f "$HERDR_APP_HOME/mods/herdr-nvim/main.js" ]
[ ! -e "$XDG_CONFIG_HOME/herdr-app" ]

fixture xdg
XDG_CONFIG_HOME="$HOME/xdg-config"; export XDG_CONFIG_HOME
mkdir -p "$XDG_CONFIG_HOME"
mv "$HERDR_APP_HOME" "$XDG_CONFIG_HOME/herdr-app"
unset HERDR_APP_HOME
run_expect 0
[ -f "$XDG_CONFIG_HOME/herdr-app/mods/herdr-nvim/main.js" ]

for platform in macos ubuntu fedora arch omarchy; do
  fixture "start-$platform"
  DISPLAY=:test; export DISPLAY
  TEST_PLATFORM=$platform STATUS_FAIL=1 run_expect 0
  grep -Fxq launch "$CALLS"
  [ "$(cat "$STATE/started")" = "$HERDR_APP_HOME" ]
  [ -s "$STATE/sleeps" ]
  [ -s "$DOWNLOADS" ]
  [ "$(jq -r .layout "$STATE/layout.json")" = dev ]
  [ -n "$(find "$HERDR_APP_HOME/bootstrap-launch.log" -perm 0600 -print)" ]
done
fixture wayland
WAYLAND_DISPLAY=wayland-test; export WAYLAND_DISPLAY
TEST_PLATFORM=ubuntu STATUS_FAIL=1 run_expect 0
grep -Fxq launch "$CALLS"
[ -s "$DOWNLOADS" ]

fixture headless
TEST_PLATFORM=ubuntu STATUS_FAIL=1 run_expect 0
grep -Fq 'setup deferred' "$work/output"
grep -Fq 'no Linux desktop display' "$work/error"
[ "$(grep -Fxc launch "$CALLS")" = 0 ]
[ ! -s "$DOWNLOADS" ]
[ ! -e "$HOME/.dotfiles-backups" ]

for failure in LAUNCH_FAIL STARTUP_TIMEOUT; do
  fixture "$failure"
  export "$failure=1"
  STATUS_FAIL=1 run_expect 0
  grep -Fq 'setup deferred' "$work/output"
  grep -Fq 'did not respond within 30 seconds' "$work/error"
  grep -Fxq launch "$CALLS"
  [ "$(wc -l <"$STATE/sleeps" | tr -d ' ')" = 30 ]
  [ ! -s "$DOWNLOADS" ]
  [ ! -e "$HOME/.dotfiles-backups" ]
done
fixture no-app
mv "$TEST_BIN/herdr-app" "$TEST_BIN/herdr-app-away"
run_expect 0
grep -Fq 'setup deferred' "$work/output"
[ ! -s "$DOWNLOADS" ]
mv "$TEST_BIN/herdr-app-away" "$TEST_BIN/herdr-app"

for problem in invalid-status missing-layout backup-failure; do
  fixture "$problem"
  case $problem in
    invalid-status) export INVALID_STATUS=1 ;;
    missing-layout) rm "$HERDR_APP_HOME/layouts/dev.json" ;;
    backup-failure) printf 'not a directory\n' >"$HOME/.dotfiles-backups" ;;
  esac
  run_expect 1
  [ ! -s "$DOWNLOADS" ]
  [ "$(jq -r .layout "$STATE/layout.json")" = main ]
done

for failure in CURL_FAIL INSTALLER_FAIL CHECK_FAIL RUNTIME_FAIL; do
  fixture "$failure"
  export "$failure=1"
  run_expect 1
  [ "$(jq -r .layout "$STATE/layout.json")" = main ]
  grep -Fq 'inspect partial installer changes' "$work/error"
  if [ "$failure" = CHECK_FAIL ]; then grep -Fq 'WARN fixture: a reload stranded script tasks' "$work/error"; fi
  snapshot=$(find "$HOME/.dotfiles-backups" -name keys.json -print)
  cmp "$snapshot" "$STATE/keys-before.json"
done
fixture help
run_expect 0 --help
[ ! -s "$CALLS" ]
run_expect 1 --unknown
[ ! -s "$CALLS" ]

# Exercise the real orchestrator with harmless category commands: restoration
# must follow linking and precede verification, not run against missing assets.
chain="$work/chain"
mkdir -p "$chain/bootstrap"
cp "$repository/bootstrap/lib.sh" "$repository/bootstrap/packages.sh" "$chain/bootstrap/"
sed '$d' "$repository/bootstrap/bootstrap.sh" >"$chain/bootstrap/bootstrap.sh"
printf '\nbootstrap_init() { PLATFORM=ubuntu; }\nmain "$@"\n' >>"$chain/bootstrap/bootstrap.sh"
CHAIN_CALLS="$chain/calls"; export CHAIN_CALLS
for category in cli-tools 1password javascript java fonts terminal-tools coding-agents link-dotfiles herdr-nvim herdr-gitview verify; do
  printf '#!/bin/sh\nprintf "%%s\\n" "${0##*/}" >>"$CHAIN_CALLS"\n' >"$chain/bootstrap/$category.sh"
  chmod +x "$chain/bootstrap/$category.sh"
done
sh "$chain/bootstrap/bootstrap.sh" >/dev/null
python3 - "$CHAIN_CALLS" <<'PY'
import sys
from pathlib import Path
calls = Path(sys.argv[1]).read_text().splitlines()
assert calls.index('link-dotfiles.sh') < calls.index('herdr-nvim.sh') < calls.index('herdr-gitview.sh') < calls.index('verify.sh')
PY
run_partial_bootstrap() {
  : >"$CHAIN_CALLS"
  status=0
  sh "$chain/bootstrap/bootstrap.sh" --javascript-runtime-manager=mise >"$chain/output" 2>"$chain/error" || status=$?
  [ "$status" = 42 ]
  grep -Fxq 'verify.sh' "$CHAIN_CALLS"
  if grep -Fq 'Next steps' "$chain/output"; then exit 1; fi
}

# A broken category must not stop later categories or hide the first failure.
printf 'exit 42\n' >>"$chain/bootstrap/cli-tools.sh"
printf 'exit 17\n' >>"$chain/bootstrap/fonts.sh"
run_partial_bootstrap
grep -Fxq 'herdr-gitview.sh' "$CHAIN_CALLS"
grep -Fq 'Bootstrap failed for: cli-tools.sh fonts.sh' "$chain/error"

printf 'exit 1\n' >>"$chain/bootstrap/javascript.sh"
run_partial_bootstrap
grep -Fxq '  ~/.dotfiles/bootstrap/javascript.sh --runtime-manager mise' "$chain/error"
if grep -Fxq '  ~/.dotfiles/bootstrap/java.sh' "$chain/error"; then exit 1; fi

printf 'exit 1\n' >>"$chain/bootstrap/herdr-nvim.sh"
run_partial_bootstrap
if grep -Fxq 'herdr-gitview.sh' "$CHAIN_CALLS"; then exit 1; fi

printf 'exit 1\n' >>"$chain/bootstrap/link-dotfiles.sh"
export HERDR_APP_HOME="$chain/gui"
run_partial_bootstrap
if grep -Fxq 'herdr-nvim.sh' "$CHAIN_CALLS"; then exit 1; fi

mkdir -p "$chain/.config/herdr-app/layouts" "$HERDR_APP_HOME/layouts" "$HERDR_APP_HOME/mods"
: >"$chain/.config/herdr-app/layouts/dev.json"
ln -s "$chain/.config/herdr-app/layouts/dev.json" "$HERDR_APP_HOME/layouts/dev.json"
run_partial_bootstrap
grep -Fxq 'herdr-nvim.sh' "$CHAIN_CALLS"

printf 'Herdr nvim bootstrap restore, GUI auto-start/readiness, headless deferral, pinned installer, backups, overrides, failures, and category order checks passed.\n'
