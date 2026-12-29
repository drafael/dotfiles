#!/bin/sh

set -eu

BOOTSTRAP_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
# shellcheck source=lib.sh
. "$BOOTSTRAP_DIR/lib.sh"

# Restore the reviewed release used by the combined portable layout.
HERDR_GITVIEW_VERSION=v0.7.0

usage() {
  printf '%s\n' \
    'Usage: herdr-gitview.sh' \
    '' \
    'Restore herdr-gitview and select the portable catppuccin-nvim-gitview layout.' \
    'Requires completed bootstrap/herdr-nvim.sh setup; fills missing GUI links.' \
    'Opens the installed GUI if needed and waits up to 30 seconds.' \
    'Headless Linux and unavailable GUIs defer setup with finish commands.' \
    'Uses the pinned official checksum-verifying installer; no Rust build.' \
    'Existing key bindings and preferences are preserved. Details go to a private log.' \
    'Does not copy sessions or caches.'
}

defer_setup() {
  printf '%s\n' \
    'herdr-gitview setup deferred: open the Herdr GUI, then run:' \
    "  $BOOTSTRAP_DIR/herdr-nvim.sh" \
    "  $BOOTSTRAP_DIR/herdr-gitview.sh"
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
  for herdr_gitview_command in curl jq git bash hc; do
    require_command "$herdr_gitview_command"
  done
  if [ ! -f "$HERDR_APP_HOME/layouts/catppuccin-nvim-gitview.json" ]; then
    info 'Preparing missing Herdr GUI configuration links'
    link_herdr_app_config missing
  fi
  [ -f "$HERDR_APP_HOME/layouts/catppuccin-nvim-gitview.json" ] ||
    fail "catppuccin-nvim-gitview layout is unavailable; inspect $DOTFILES_DIR/.config/herdr-app and $HERDR_APP_HOME"
  if ! herdr_app_ready; then
    defer_setup
    return
  fi
  if [ ! -x "$HERDR_APP_HOME/mods/herdr-nvim/bin/herdr-nvim" ] ||
    [ ! -f "$HERDR_APP_HOME/mods/herdr-nvim-header/main.js" ]; then
    fail 'herdr-nvim setup is missing; run bootstrap/herdr-nvim.sh first'
  fi
  herdr_gitview_previous=$(printf '%s\n' "$HERDR_APP_STATUS" | jq -er '.layout | strings | select(length > 0)') ||
    fail 'Herdr GUI status does not name the active layout'

  backup_copy "$HERDR_APP_HOME/layouts/catppuccin-nvim-gitview.json"
  if [ -f "$HERDR_APP_HOME/keys.json" ]; then
    backup_copy "$HERDR_APP_HOME/keys.json"
  fi
  printf 'Herdr gitview setup backup: %s\n' "$BACKUP_DIR"
  herdr_gitview_log=$(mktemp "$HERDR_APP_HOME/bootstrap-herdr-gitview.XXXXXX")
  printf 'Herdr gitview setup log: %s\n' "$herdr_gitview_log"
  if [ "$herdr_gitview_previous" != catppuccin-nvim-gitview ]; then
    herdr-app 'do' layout.switch --name catppuccin-nvim-gitview
  fi

  info "Restoring herdr-gitview $HERDR_GITVIEW_VERSION"
  # The prepatched layout makes upstream's Changes edit a no-op, preserving
  # its dotfile symlink. Runtime binaries/config and platform keys stay local.
  # Isolate fail/exit so a failed install can restore the previous selection.
  if {
    (
      HERDR_APP_BIN=$(command -v herdr-app)
      export HERDR_APP_BIN
      download_installer herdr-gitview sh \
        "https://raw.githubusercontent.com/ChmaraX/herdr-gitview/$HERDR_GITVIEW_VERSION/install.sh" \
        --app --version "$HERDR_GITVIEW_VERSION"
    ) &&
    sh "$BOOTSTRAP_DIR/herdr-diffbandit/install.sh" &&
    herdr_gitview_status=$("$HERDR_APP_HOME/mods/gitview/bin/herdr-gitview" json status --repo "$DOTFILES_DIR") &&
    printf '%s\n' "$herdr_gitview_status" | jq -e '(has("error") | not) and (.root | type == "string") and (.sections | type == "array")' >/dev/null &&
    (
      for herdr_gitview_mod in gitview gitview-agents gitview-ask gitview-diff \
        gitview-keys gitview-mark gitview-sidebar gitview-tab gitview-tracing; do
        herdr-app check "$HERDR_APP_HOME/mods/$herdr_gitview_mod" || exit 1
      done
    )
  } >"$herdr_gitview_log" 2>&1; then
    info "Restored herdr-gitview $HERDR_GITVIEW_VERSION in catppuccin-nvim-gitview (Changes / Cmd-Shift-G, Cmd-G; D for DiffBandit)"
  else
    cat "$herdr_gitview_log" >&2
    if [ "$herdr_gitview_previous" != catppuccin-nvim-gitview ]; then
      herdr-app 'do' layout.switch --name "$herdr_gitview_previous" || warn 'could not restore the previous GUI layout selection'
    fi
    fail "herdr-gitview setup failed; inspect partial installer changes and the backup in $BACKUP_DIR before retrying; full log: $herdr_gitview_log"
  fi
}

main "$@"
