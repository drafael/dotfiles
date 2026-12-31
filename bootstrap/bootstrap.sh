#!/bin/sh

set -eu

BOOTSTRAP_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
# shellcheck source=lib.sh
. "$BOOTSTRAP_DIR/lib.sh"

JAVASCRIPT_RUNTIME_MANAGER=""
ONEPASSWORD_CLI_ONLY=false
retry_commands=''

usage() {
  printf '%s\n' \
    'Usage: bootstrap.sh [--javascript-runtime-manager=homebrew|mise] [--onepassword-cli-only]' \
    '' \
    'Provision the default command-line, 1Password, JavaScript, Java, font,' \
    'terminal, coding-agent, and dotfile environment. Optional GUI editors are' \
    'installed separately with gui-editors.sh.' \
    '' \
    'macOS uses Homebrew for current Node.js and Bun releases by default.' \
    'Pass mise to use mise instead. Linux platforms always use mise.' \
    'On headless Linux, pass --onepassword-cli-only to skip the desktop app.'
}

parse_arguments() {
  while [ "$#" -gt 0 ]; do
    case $1 in
      --javascript-runtime-manager=*)
        JAVASCRIPT_RUNTIME_MANAGER=${1#*=}
        [ -n "$JAVASCRIPT_RUNTIME_MANAGER" ] || fail 'missing value for --javascript-runtime-manager'
        ;;
      --javascript-runtime-manager)
        [ "$#" -ge 2 ] || fail 'missing value for --javascript-runtime-manager'
        shift
        JAVASCRIPT_RUNTIME_MANAGER=$1
        ;;
      --onepassword-cli-only)
        ONEPASSWORD_CLI_ONLY=true
        ;;
      -h|--help)
        usage
        exit 0
        ;;
      *) fail "unknown option: $1" ;;
    esac
    shift
  done
}

validate_arguments() {
  if [ "$ONEPASSWORD_CLI_ONLY" = true ] && [ "$PLATFORM" = macos ]; then
    fail '--onepassword-cli-only is intended for Linux hosts'
  fi
  case $JAVASCRIPT_RUNTIME_MANAGER in
    '') ;;
    homebrew)
      [ "$PLATFORM" = macos ] || fail 'Homebrew JavaScript runtimes are supported only on macOS'
      ;;
    mise) ;;
    *) fail "unsupported JavaScript runtime manager: $JAVASCRIPT_RUNTIME_MANAGER" ;;
  esac
}

run_category() {
  category_name=$1
  script_name=$2
  shift 2

  info "$category_name"
  run_step "$script_name" "$BOOTSTRAP_DIR/$script_name" "$@"
  if [ "$STEP_STATUS" != 0 ]; then
    # Only fixed script names and validated options reach this point.
    retry_commands="$retry_commands
  ~/.dotfiles/bootstrap/$script_name${*:+ $*}"
  fi
}

# A failed link for another app need not block the GUI installers. They
# require the managed layout and real runtime directories, not foreign links.
herdr_layout_is_linked() {
  app_dir=${HERDR_APP_HOME:-$XDG_CONFIG_HOME/herdr-app}
  for directory in "$app_dir" "$app_dir/layouts" "$app_dir/mods"; do
    if [ ! -d "$directory" ] || [ -L "$directory" ]; then return 1; fi
  done
  symlink_points_to_path "$app_dir/layouts/dev.json" "$DOTFILES_DIR/.config/herdr-app/layouts/dev.json"
}

main() {
  parse_arguments "$@"
  bootstrap_init
  validate_arguments

  info "Bootstrapping $PLATFORM from $DOTFILES_DIR"
  run_category 'Command-line tools' cli-tools.sh
  if [ "$ONEPASSWORD_CLI_ONLY" = true ]; then
    run_category '1Password CLI' 1password.sh --cli-only
  else
    run_category '1Password' 1password.sh
  fi

  if [ -n "$JAVASCRIPT_RUNTIME_MANAGER" ]; then
    run_category 'JavaScript and TypeScript' javascript.sh --runtime-manager "$JAVASCRIPT_RUNTIME_MANAGER"
  else
    run_category 'JavaScript and TypeScript' javascript.sh
  fi

  run_category 'Java development tools' java.sh
  run_category 'Fonts' fonts.sh
  run_category 'Terminal and editor tools' terminal-tools.sh
  run_category 'Coding agents' coding-agents.sh
  run_category 'Dotfile links' link-dotfiles.sh
  if [ "$STEP_STATUS" = 0 ] || herdr_layout_is_linked; then
    run_category 'Herdr Neovim GUI setup' herdr-nvim.sh
    if [ "$STEP_STATUS" = 0 ]; then
      run_category 'Herdr Gitview GUI setup' herdr-gitview.sh
    else
      warn 'Skipping Herdr Gitview: Herdr Neovim setup failed'
    fi
  else
    warn 'Skipping Herdr GUI setup: the managed layout is unavailable'
  fi
  run_category 'Installation verification' verify.sh

  if [ -n "$retry_commands" ]; then
    printf '\nAfter fixing the errors above, retry the failed categories:%s\n' "$retry_commands" >&2
    hint 'Rerun the original bootstrap command to include skipped dependencies and verify the result.'
  fi
  finish_steps 'Bootstrap'
  info 'Next steps'
  if [ "$PLATFORM" = omarchy ]; then
    printf '%s\n' '1. Open a new terminal.' '2. Run claude, codex, opencode, and pi once to install and authenticate them.'
  else
    printf '%s\n' '1. Run: exec zsh' '2. Run claude, codex, opencode, and pi to authenticate them.'
  fi
  printf '%s\n' \
    '3. In Codex, open /hooks and trust the RevDiff planning hook.' \
    '4. Add your Git identity to ~/.gitconfig.local.' \
    '5. If Herdr mod setup was deferred, open the GUI and run ./bootstrap/herdr-nvim.sh, then ./bootstrap/herdr-gitview.sh.'
}

main "$@"
