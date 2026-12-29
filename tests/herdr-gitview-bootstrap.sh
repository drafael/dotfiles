#!/bin/sh
set -eu

repository=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/herdr-gitview-bootstrap-test.XXXXXX")
work=$(CDPATH= cd -- "$work" && pwd)
trap 'rm -rf "$work"' EXIT HUP INT TERM
mkdir -p "$work/bootstrap" "$work/bin"
cp "$repository/bootstrap/lib.sh" "$repository/bootstrap/packages.sh" "$work/bootstrap/"
cp -R "$repository/bootstrap/herdr-diffbandit" "$work/bootstrap/"
sed '$d' "$repository/bootstrap/herdr-gitview.sh" >"$work/bootstrap/herdr-gitview.sh"
printf '\nbootstrap_init() { PLATFORM=${TEST_PLATFORM:-macos}; }\nmain "$@"\n' >>"$work/bootstrap/herdr-gitview.sh"
ln -s "$(command -v jq)" "$work/bin/jq"
cat >"$work/bin/herdr-app" <<'EOF'
#!/bin/sh
set -eu
if [ "$#" -eq 0 ]; then
  printf 'launch\n' >>"$CALLS"
  if [ "${LAUNCH_FAIL:-0}" = 1 ]; then exit 42; fi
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
    [ "${CHECK_FAIL:-}" != "${2##*/}" ]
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
[ "$2" = https://raw.githubusercontent.com/ChmaraX/herdr-gitview/v0.7.0/install.sh ]
[ "$3" = -o ]
cp "$INSTALLER_FIXTURE" "$4"
EOF
cat >"$work/bin/hc" <<'EOF'
#!/bin/sh
exit 99
EOF
cat >"$work/installer" <<'EOF'
#!/bin/sh
set -eu
[ "$#" -eq 3 ]
[ "$1" = --app ] && [ "$2" = --version ] && [ "$3" = v0.7.0 ]
[ "$HERDR_APP_BIN" = "$TEST_BIN/herdr-app" ]
[ "$(jq -r .layout "$STATE/layout.json")" = catppuccin-nvim-gitview ]
find "$HOME/.dotfiles-backups" -name catppuccin-nvim-gitview.json -print | grep -q .
[ "${INSTALLER_FAIL:-0}" = 0 ] || exit 42
# Match upstream's layout patch contract: an already-patched Changes slot is
# untouched. This is important because atomic replacement would break its link.
[ "$(jq -r '.. | objects | select(.id? == "changes") | .content.mod' "$HERDR_APP_HOME/layouts/catppuccin-nvim-gitview.json")" = gitview ]
for mod in gitview gitview-agents gitview-ask gitview-diff gitview-keys gitview-mark gitview-sidebar gitview-tab gitview-tracing; do
  mkdir -p "$HERDR_APP_HOME/mods/$mod"
  printf '// installed fixture\n' >"$HERDR_APP_HOME/mods/$mod/main.js"
done
printf 'export const MODES = { files: {keys: []}, commit: {keys: []} };\n' >"$HERDR_APP_HOME/mods/gitview/modes.js"
cat >"$HERDR_APP_HOME/mods/gitview-diff/main.js" <<'JS'
const KEYS = [];
this.col = COL_FALLBACK;
this.col = col;
this.width = width;
this.view = view;
diff = await gv(args);
this.diff = diff;
this.maxCols = diffs.widestColumns(this.diff.rows);
const ctx = {
      offsetX: this.scroll.left,
};
diffHeader(t, this.view, {});
JS
cat >"$HERDR_APP_HOME/mods/gitview-diff/diffview.js" <<'JS'
row.child(
      h_flex()
);
JS
cat >"$HERDR_APP_HOME/mods/gitview-diff/engine.js" <<'JS'
export async function gv(args) {
  return exec("/usr/bin/env", [...hostEnv(cfg), cfg.bin, "json", ...args]);
}
JS
mkdir -p "$HERDR_APP_HOME/mods/gitview/bin"
cat >"$HERDR_APP_HOME/mods/gitview/bin/herdr-gitview" <<'BIN'
#!/bin/sh
set -eu
[ "$*" = "json status --repo $TEST_REPO" ]
[ "${RUNTIME_FAIL:-0}" = 0 ] || exit 1
if [ "${JSON_ERROR:-0}" = 1 ]; then printf '{"error":"fixture Git failure"}\n'; exit 0; fi
if [ "${BAD_STATUS:-0}" = 1 ]; then printf '{}\n'; exit 0; fi
jq -n --arg root "$TEST_REPO" '{root:$root,sections:[]}'
BIN
chmod +x "$HERDR_APP_HOME/mods/gitview/bin/herdr-gitview"
if [ ! -f "$HERDR_APP_HOME/keys.json" ]; then printf '{}\n' >"$HERDR_APP_HOME/keys.json"; fi
jq '.global["cmd-g"] //= "mod.open:gitview-tab" | .global["cmd-shift-g"] //= "mod.open:gitview-sidebar"' "$HERDR_APP_HOME/keys.json" >"$STATE/keys-next"
cp "$STATE/keys-next" "$HERDR_APP_HOME/keys.json"
printf 'installed\n' >>"$STATE/installs"
EOF
REAL_SLEEP=$(command -v sleep)
export REAL_SLEEP
cat >"$work/bin/sleep" <<'EOF'
#!/bin/sh
set -eu
[ "$1" = 1 ]
printf '.\n' >>"$STATE/sleeps"
exec "$REAL_SLEEP" 0.01
EOF
chmod +x "$work/bin/herdr-app" "$work/bin/curl" "$work/bin/hc" "$work/bin/sleep"
export TEST_BIN="$work/bin" TEST_REPO="$work" INSTALLER_FIXTURE="$work/installer"
export PATH="$work/bin:/usr/bin:/bin"

fixture() {
  unset STATUS_FAIL INVALID_STATUS CURL_FAIL INSTALLER_FAIL CHECK_FAIL RUNTIME_FAIL JSON_ERROR BAD_STATUS LAUNCH_FAIL STARTUP_TIMEOUT
  unset XDG_CONFIG_HOME HERDR_APP_HOME HERDR_APP_BIN DISPLAY WAYLAND_DISPLAY TEST_PLATFORM
  HOME="$work/$1-home"
  STATE="$HOME/test-state"
  CALLS="$STATE/calls"
  DOWNLOADS="$STATE/downloads"
  HERDR_APP_HOME="$HOME/.config/herdr-app"
  export HOME STATE CALLS DOWNLOADS HERDR_APP_HOME
  mkdir -p "$HERDR_APP_HOME/layouts" "$STATE" "$HERDR_APP_HOME/mods/herdr-nvim/bin" "$HERDR_APP_HOME/mods/herdr-nvim-header"
  cp "$repository/.config/herdr-app/layouts/catppuccin-nvim-gitview.json" "$STATE/source-layout.json"
  ln -s "$STATE/source-layout.json" "$HERDR_APP_HOME/layouts/catppuccin-nvim-gitview.json"
  printf '#!/bin/sh\nexit 0\n' >"$HERDR_APP_HOME/mods/herdr-nvim/bin/herdr-nvim"
  chmod +x "$HERDR_APP_HOME/mods/herdr-nvim/bin/herdr-nvim"
  printf '// existing Neovim header\n' >"$HERDR_APP_HOME/mods/herdr-nvim-header/main.js"
  printf '{"global":{"cmd-o":"user-command","cmd-e":"mod.open:herdr-nvim"},"terminal":{"cmd-c":"terminal.copy"}}\n' >"$HERDR_APP_HOME/keys.json"
  cp "$HERDR_APP_HOME/keys.json" "$STATE/keys-before.json"
  printf '{"layout":"catppuccin-nvim"}\n' >"$STATE/layout.json"
  printf '{"machine-local":"keep"}\n' >"$HERDR_APP_HOME/shared.json"
  : >"$CALLS"
  : >"$DOWNLOADS"
}

run_expect() {
  expected=$1
  shift
  status=0
  sh "$work/bootstrap/herdr-gitview.sh" "$@" >"$work/output" 2>"$work/error" || status=$?
  if [ "$status" -ne "$expected" ]; then
    printf 'expected status %s, got %s\n' "$expected" "$status" >&2
    cat "$work/output" "$work/error" >&2
    exit 1
  fi
}

for platform in macos ubuntu fedora arch omarchy; do
  fixture "$platform"
  TEST_PLATFORM=$platform run_expect 0
  [ "$(jq -r .layout "$STATE/layout.json")" = catppuccin-nvim-gitview ]
  [ "$(jq -r '.global["cmd-o"]' "$HERDR_APP_HOME/keys.json")" = user-command ]
  [ "$(jq -r '.global["cmd-e"]' "$HERDR_APP_HOME/keys.json")" = mod.open:herdr-nvim ]
  [ "$(jq -r '.global["cmd-g"]' "$HERDR_APP_HOME/keys.json")" = mod.open:gitview-tab ]
  grep -Fq machine-local "$HERDR_APP_HOME/shared.json"
  grep -Fq 'existing Neovim header' "$HERDR_APP_HOME/mods/herdr-nvim-header/main.js"
  for mod in gitview gitview-agents gitview-ask gitview-diff gitview-keys gitview-mark gitview-sidebar gitview-tab gitview-tracing; do
    grep -Fxq "check $HERDR_APP_HOME/mods/$mod" "$CALLS"
  done
  snapshot=$(find "$HOME/.dotfiles-backups" -name keys.json -print)
  cmp "$snapshot" "$STATE/keys-before.json"
  snapshot=$(find "$HOME/.dotfiles-backups" -name catppuccin-nvim-gitview.json -print)
  cmp "$snapshot" "$STATE/source-layout.json"
  run_expect 0
  [ "$(readlink "$HERDR_APP_HOME/layouts/catppuccin-nvim-gitview.json")" = "$STATE/source-layout.json" ]
  sh "$work/bootstrap/herdr-diffbandit/install.sh"
  [ "$(grep -Fc 'MODES.files.keys.push(diffBandit)' "$HERDR_APP_HOME/mods/gitview/modes.js")" = 1 ]
  [ "$(grep -Fc 'KEYS.unshift(diffBandit)' "$HERDR_APP_HOME/mods/gitview-diff/main.js")" = 1 ]
  grep -Fq 'setShared("gitview.previewOff", ["markdown", "html"])' "$HERDR_APP_HOME/mods/gitview-diff/main.js"
  grep -Fq 'diff = await previewDiff(this, args)' "$HERDR_APP_HOME/mods/gitview-diff/main.js"
  grep -Fq '...hostEnv(cfg), ...prefix, cfg.bin' "$HERDR_APP_HOME/mods/gitview-diff/engine.js"
  grep -Fq 'this.diff.scrollCols ?? diffs.widestColumns' "$HERDR_APP_HOME/mods/gitview-diff/main.js"
  [ "$(grep -Fc 'row.gutter ? bands(' "$HERDR_APP_HOME/mods/gitview-diff/diffview.js")" = 1 ]
  cmp "$repository/bootstrap/herdr-diffbandit/bands.js" "$HERDR_APP_HOME/mods/gitview-diff/bands.js"
  cmp "$repository/bootstrap/herdr-diffbandit/preview.lua" "$HERDR_APP_HOME/mods/gitview-diff/preview.lua"
  cmp "$repository/bootstrap/herdr-diffbandit/open.lua" "$HERDR_APP_HOME/mods/gitview/diffbandit.lua"
  [ "$(grep -c '^do layout.switch' "$CALLS")" = 1 ]
  [ "$(wc -l <"$STATE/installs" | tr -d ' ')" = 2 ]
  [ "$(grep -Fxc launch "$CALLS")" = 0 ]
done

# Direct mod setup fills missing GUI links without replacing personal settings
# or touching shell/TUI configuration.
fixture auto-links
mkdir -p "$work/.config/herdr-app/layouts" "$work/.config/herdr-app/mods/catppuccin-tabs"
cp "$repository/.config/herdr-app/layouts/catppuccin-nvim-gitview.json" "$work/.config/herdr-app/layouts/"
printf '{"source":true}\n' >"$work/.config/herdr-app/settings.json"
cp "$work/.config/herdr-app/settings.json" "$work/.config/herdr-app/settings.macos.json"
printf '// portable tab mod\n' >"$work/.config/herdr-app/mods/catppuccin-tabs/main.js"
printf '{"personal":true}\n' >"$HERDR_APP_HOME/settings.json"
printf 'keep my shell\n' >"$HOME/.zshrc"
rm "$HERDR_APP_HOME/layouts/catppuccin-nvim-gitview.json"
run_expect 0
[ -L "$HERDR_APP_HOME/layouts/catppuccin-nvim-gitview.json" ]
[ -L "$HERDR_APP_HOME/mods/catppuccin-tabs" ]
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
[ "$(jq -r .layout "$STATE/layout.json")" = catppuccin-nvim ]
[ ! -s "$DOWNLOADS" ]

fixture private-log
run_expect 0
if grep -Fq 'WARN fixture: a reload stranded script tasks' "$work/error"; then exit 1; fi
setup_log=$(find "$HERDR_APP_HOME" -name 'bootstrap-herdr-gitview.*' -type f -print)
[ -n "$setup_log" ]
[ -n "$(find "$setup_log" -perm 0600 -print)" ]
grep -Fq 'WARN fixture: a reload stranded script tasks' "$setup_log"
grep -Fq "$setup_log" "$work/output"

fixture custom
XDG_CONFIG_HOME="$HOME/other-config"; export XDG_CONFIG_HOME
mv "$HERDR_APP_HOME" "$HOME/Herdr's custom GUI home"
HERDR_APP_HOME="$HOME/Herdr's custom GUI home"; export HERDR_APP_HOME
STATUS_FAIL=1 run_expect 0
[ "$(cat "$STATE/started")" = "$HERDR_APP_HOME" ]
[ -f "$HERDR_APP_HOME/mods/gitview/main.js" ]
[ ! -e "$XDG_CONFIG_HOME/herdr-app" ]

fixture xdg
XDG_CONFIG_HOME="$HOME/xdg config"; export XDG_CONFIG_HOME
mkdir -p "$XDG_CONFIG_HOME"
mv "$HERDR_APP_HOME" "$XDG_CONFIG_HOME/herdr-app"
unset HERDR_APP_HOME
run_expect 0
[ -f "$XDG_CONFIG_HOME/herdr-app/mods/gitview/main.js" ]

fixture keys-conflict
jq '.global["cmd-g"] = "user-g" | .global["cmd-shift-g"] = "user-shift-g"' "$HERDR_APP_HOME/keys.json" >"$STATE/conflicts"
cp "$STATE/conflicts" "$HERDR_APP_HOME/keys.json"
run_expect 0
[ "$(jq -r '.global["cmd-g"]' "$HERDR_APP_HOME/keys.json")" = user-g ]
[ "$(jq -r '.global["cmd-shift-g"]' "$HERDR_APP_HOME/keys.json")" = user-shift-g ]
fixture no-keys
rm "$HERDR_APP_HOME/keys.json"
run_expect 0
[ "$(jq -r '.global["cmd-g"]' "$HERDR_APP_HOME/keys.json")" = mod.open:gitview-tab ]

for platform in macos ubuntu fedora arch omarchy; do
  fixture "start-$platform"
  DISPLAY=:test; export DISPLAY
  TEST_PLATFORM=$platform STATUS_FAIL=1 run_expect 0
  grep -Fxq launch "$CALLS"
  [ "$(cat "$STATE/started")" = "$HERDR_APP_HOME" ]
  [ -s "$STATE/sleeps" ]
  [ -s "$DOWNLOADS" ]
done
fixture wayland
WAYLAND_DISPLAY=wayland-test; export WAYLAND_DISPLAY
TEST_PLATFORM=ubuntu STATUS_FAIL=1 run_expect 0
grep -Fxq launch "$CALLS"
fixture headless
rm -rf "$HERDR_APP_HOME/mods/herdr-nvim" "$HERDR_APP_HOME/mods/herdr-nvim-header"
TEST_PLATFORM=ubuntu STATUS_FAIL=1 run_expect 0
grep -Fq 'setup deferred' "$work/output"
grep -Fq 'herdr-nvim.sh' "$work/output"
[ "$(grep -Fxc launch "$CALLS")" = 0 ]
[ ! -s "$DOWNLOADS" ]
[ ! -e "$HOME/.dotfiles-backups" ]
for failure in LAUNCH_FAIL STARTUP_TIMEOUT; do
  fixture "$failure"
  export "$failure=1"
  STATUS_FAIL=1 run_expect 0
  grep -Fq 'setup deferred' "$work/output"
  grep -Fq 'did not respond within 30 seconds' "$work/error"
  [ "$(wc -l <"$STATE/sleeps" | tr -d ' ')" = 30 ]
  [ ! -s "$DOWNLOADS" ]
done
fixture no-app
mv "$TEST_BIN/herdr-app" "$TEST_BIN/herdr-app-away"
run_expect 0
grep -Fq 'setup deferred' "$work/output"
[ ! -s "$DOWNLOADS" ]
mv "$TEST_BIN/herdr-app-away" "$TEST_BIN/herdr-app"

for problem in invalid-status missing-layout missing-nvim missing-nvim-header backup-failure; do
  fixture "$problem"
  case $problem in
    invalid-status) export INVALID_STATUS=1 ;;
    missing-layout) rm "$HERDR_APP_HOME/layouts/catppuccin-nvim-gitview.json" ;;
    missing-nvim) rm "$HERDR_APP_HOME/mods/herdr-nvim/bin/herdr-nvim" ;;
    missing-nvim-header) rm "$HERDR_APP_HOME/mods/herdr-nvim-header/main.js" ;;
    backup-failure) printf 'not a directory\n' >"$HOME/.dotfiles-backups" ;;
  esac
  run_expect 1
  [ ! -s "$DOWNLOADS" ]
  [ "$(jq -r .layout "$STATE/layout.json")" = catppuccin-nvim ]
done
for failure in CURL_FAIL INSTALLER_FAIL RUNTIME_FAIL JSON_ERROR BAD_STATUS; do
  fixture "$failure"
  export "$failure=1"
  run_expect 1
  [ "$(jq -r .layout "$STATE/layout.json")" = catppuccin-nvim ]
  grep -Fq 'inspect partial installer changes' "$work/error"
  snapshot=$(find "$HOME/.dotfiles-backups" -name keys.json -print)
  cmp "$snapshot" "$STATE/keys-before.json"
done
for mod in gitview gitview-agents gitview-ask gitview-diff gitview-keys gitview-mark gitview-sidebar gitview-tab gitview-tracing; do
  fixture "check-$mod"
  CHECK_FAIL=$mod run_expect 1
  grep -Fq 'WARN fixture: a reload stranded script tasks' "$work/error"
  [ "$(jq -r .layout "$STATE/layout.json")" = catppuccin-nvim ]
done
fixture help
run_expect 0 --help
[ ! -s "$CALLS" ]
run_expect 1 --unknown
[ ! -s "$CALLS" ]
printf 'Herdr Gitview restore, pinned installer, preserved links/keys/Neovim, GUI startup/deferral, overrides, backups, runtime and all mod failures passed.\n'
