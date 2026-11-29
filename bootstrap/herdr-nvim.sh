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
    'Requires linked dotfiles. Opens the installed GUI and waits up to 30 seconds.' \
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
  [ -f "$HERDR_APP_HOME/layouts/catppuccin-nvim.json" ] ||
    fail 'catppuccin-nvim layout is missing; run bootstrap/link-dotfiles.sh first'
  if ! herdr_nvim_status=$(herdr-app status 2>/dev/null); then
    case $PLATFORM in
      ubuntu|fedora|arch|omarchy)
        if [ -z "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]; then
          warn 'no Linux desktop display is available; not launching the Herdr GUI'
          defer_setup
          return
        fi
        ;;
    esac
    require_command nohup
    herdr_nvim_launch_log="$HERDR_APP_HOME/bootstrap-launch.log"
    info 'Opening the Herdr GUI for Neovim setup'
    # Keep the GUI alive after bootstrap exits, retaining its selected home.
    (umask 077; exec nohup herdr-app </dev/null >>"$herdr_nvim_launch_log" 2>&1) &
    herdr_nvim_wait=0
    until herdr_nvim_status=$(herdr-app status 2>/dev/null); do
      if [ "$herdr_nvim_wait" -ge 30 ]; then
        warn "Herdr GUI did not respond within 30 seconds; see $herdr_nvim_launch_log"
        defer_setup
        return
      fi
      sleep 1
      herdr_nvim_wait=$((herdr_nvim_wait + 1))
    done
  fi
  herdr_nvim_previous=$(printf '%s\n' "$herdr_nvim_status" | jq -er '.layout | strings | select(length > 0)') ||
    fail 'Herdr GUI status does not name the active layout'

  # The upstream installer merges free keys and edits only the shown layout.
  # Back up both before switching; leave all machine-local runtime files alone.
  backup_copy "$HERDR_APP_HOME/layouts/catppuccin-nvim.json"
  if [ -f "$HERDR_APP_HOME/keys.json" ]; then
    backup_copy "$HERDR_APP_HOME/keys.json"
  fi
  printf 'Herdr nvim setup backup: %s\n' "$BACKUP_DIR"
  if [ "$herdr_nvim_previous" != catppuccin-nvim ]; then
    herdr-app 'do' layout.switch --name catppuccin-nvim
  fi

  # Isolate download_installer's fail/exit so selection can be restored after
  # a failed install. The installer itself checks each bundle's SHA-256.
  if (download_installer herdr-nvim sh \
      "https://raw.githubusercontent.com/ChmaraX/herdr-nvim/$HERDR_NVIM_VERSION/install.sh" \
      --app --version "$HERDR_NVIM_VERSION" -- \
      --home "$HERDR_APP_HOME" --app-bin "$(command -v herdr-app)") &&
    "$HERDR_APP_HOME/mods/herdr-nvim/bin/herdr-nvim" app-nvim-check &&
    herdr-app check "$HERDR_APP_HOME/mods/herdr-nvim" &&
    herdr-app check "$HERDR_APP_HOME/mods/herdr-nvim-header"; then
    info "Restored herdr-nvim $HERDR_NVIM_VERSION in catppuccin-nvim (Files / Cmd-E, Cmd-O, Cmd-Shift-E)"
  else
    if [ "$herdr_nvim_previous" != catppuccin-nvim ]; then
      herdr-app 'do' layout.switch --name "$herdr_nvim_previous" || warn 'could not restore the previous GUI layout selection'
    fi
    fail "herdr-nvim setup failed; inspect partial installer changes and the backup in $BACKUP_DIR before retrying"
  fi
}

main "$@"
