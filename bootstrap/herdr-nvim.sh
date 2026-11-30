#!/bin/sh

set -eu

BOOTSTRAP_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
# shellcheck source=lib.sh
. "$BOOTSTRAP_DIR/lib.sh"

# Restore the release used by this layout, not an unreviewed future installer.
HERDR_NVIM_VERSION=v1.3.1

usage() {
  printf '%s\n' \
    'Usage: herdr-nvim.sh' \
    '' \
    'Restore herdr-nvim and select the portable catppuccin-nvim GUI layout.' \
    'Fills missing GUI configuration links without replacing existing preferences.' \
    'Opens the installed GUI and waits up to 30 seconds; details go to a private log.' \
    'Headless Linux and unavailable GUIs defer setup with a finish command.' \
    'Uses the pinned official checksum-verifying installer. Requires Neovim 0.10+.' \
    'Existing key bindings are preserved. Does not copy sessions.'
}

defer_setup() {
  printf '%s\n' \
    'herdr-nvim setup deferred: open the Herdr GUI, then run:' \
    "  $BOOTSTRAP_DIR/herdr-nvim.sh"
}

main() {
  case ${1:-} in
    -h|--help) usage; exit 0 ;;
    '') ;;
    *) fail "unknown option: $1" ;;
  esac

  bootstrap_init
  HERDR_APP_HOME=${HERDR_APP_HOME:-$XDG_CONFIG_HOME/herdr-app}
  export HERDR_APP_HOME
  if ! command -v herdr-app >/dev/null 2>&1; then
    defer_setup
    return
  fi
  require_command curl
  require_command jq
  if [ ! -f "$HERDR_APP_HOME/layouts/catppuccin-nvim.json" ]; then
    info 'Preparing missing Herdr GUI configuration links'
    link_herdr_app_config missing
  fi
  [ -f "$HERDR_APP_HOME/layouts/catppuccin-nvim.json" ] ||
    fail "catppuccin-nvim layout is unavailable; inspect $DOTFILES_DIR/.config/herdr-app and $HERDR_APP_HOME"
  if ! herdr_app_ready; then
    defer_setup
    return
  fi
  herdr_nvim_previous=$(printf '%s\n' "$HERDR_APP_STATUS" | jq -er '.layout | strings | select(length > 0)') ||
    fail 'Herdr GUI status does not name the active layout'

  # The upstream installer merges free keys and edits only the shown layout.
  # Back up both before switching; leave all machine-local runtime files alone.
  backup_copy "$HERDR_APP_HOME/layouts/catppuccin-nvim.json"
  if [ -f "$HERDR_APP_HOME/keys.json" ]; then
    backup_copy "$HERDR_APP_HOME/keys.json"
  fi
  printf 'Herdr nvim setup backup: %s\n' "$BACKUP_DIR"
  herdr_nvim_log=$(mktemp "$HERDR_APP_HOME/bootstrap-herdr-nvim.XXXXXX")
  printf 'Herdr nvim setup log: %s\n' "$herdr_nvim_log"
  if [ "$herdr_nvim_previous" != catppuccin-nvim ]; then
    herdr-app 'do' layout.switch --name catppuccin-nvim
  fi

  info "Restoring herdr-nvim $HERDR_NVIM_VERSION"
  # Isolate download_installer's fail/exit so selection can be restored after
  # a failed install. Keep full diagnostics, including upstream reload warnings.
  if {
    (download_installer herdr-nvim sh \
      "https://raw.githubusercontent.com/ChmaraX/herdr-nvim/$HERDR_NVIM_VERSION/install.sh" \
      --app --version "$HERDR_NVIM_VERSION" -- \
      --home "$HERDR_APP_HOME" --app-bin "$(command -v herdr-app)") &&
    "$HERDR_APP_HOME/mods/herdr-nvim/bin/herdr-nvim" app-nvim-check &&
    herdr-app check "$HERDR_APP_HOME/mods/herdr-nvim" &&
    herdr-app check "$HERDR_APP_HOME/mods/herdr-nvim-header"
  } >"$herdr_nvim_log" 2>&1; then
    info "Restored herdr-nvim $HERDR_NVIM_VERSION in catppuccin-nvim (Files / Cmd-E, Cmd-O, Cmd-Shift-E)"
  else
    cat "$herdr_nvim_log" >&2
    if [ "$herdr_nvim_previous" != catppuccin-nvim ]; then
      herdr-app 'do' layout.switch --name "$herdr_nvim_previous" || warn 'could not restore the previous GUI layout selection'
    fi
    fail "herdr-nvim setup failed; inspect partial installer changes and the backup in $BACKUP_DIR before retrying; full log: $herdr_nvim_log"
  fi
}

main "$@"
