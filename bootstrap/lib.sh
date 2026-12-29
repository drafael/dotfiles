#!/bin/sh

# Shared bootstrap primitives. Executable category scripts set BOOTSTRAP_DIR
# before sourcing this file.

DOTFILES_DIR=$(CDPATH= cd -- "$BOOTSTRAP_DIR/.." && pwd)
EXPECTED_DOTFILES_DIR="$HOME/.dotfiles"
BACKUP_BASE="$HOME/.dotfiles-backups"
BACKUP_DIR=""
PLATFORM=""
XDG_CONFIG_HOME=${XDG_CONFIG_HOME:-"$HOME/.config"}

# Keep user-installed tools and platform package locations visible when a
# category script is run directly from a fresh shell.
PATH="$HOME/.local/bin:$HOME/.opencode/bin:$HOME/.local/share/pi-node/current/bin:$HOME/.local/share/mise/shims:/snap/bin:$PATH"
export PATH XDG_CONFIG_HOME

# shellcheck source=packages.sh
. "$BOOTSTRAP_DIR/packages.sh"

# Only fixed package names from packages.sh are split here.
ensure_bootstrap_packages() {
  group_manager=$1
  group_name=$2
  # shellcheck disable=SC2046
  set -- $(bootstrap_packages "$PLATFORM" "$group_manager" "$group_name")
  [ "$#" -gt 0 ] || fail "empty package group: $PLATFORM/$group_manager/$group_name"
  case $group_manager in
    brew-formula) ensure_brew_formulas "$@" ;;
    brew-cask) ensure_brew_casks "$@" ;;
    system)
      case $PLATFORM in
        ubuntu) ensure_ubuntu_packages "$@" ;;
        fedora) ensure_fedora_packages "$@" ;;
        arch) ensure_arch_packages "$@" ;;
        omarchy) ensure_omarchy_packages "$@" ;;
      esac
      ;;
    *) fail "unsupported package group manager: $group_manager" ;;
  esac
}

openmono_font_directory() {
  case $PLATFORM in
    macos) printf '%s\n' "$HOME/Library/Fonts/OpenMono" ;;
    *) printf '%s\n' "${XDG_DATA_HOME:-$HOME/.local/share}/fonts/OpenMono" ;;
  esac
}

info() {
  printf '\n==> %s\n' "$*"
}

warn() {
  printf 'warning: %s\n' "$*" >&2
}

fail() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

require_command() {
  command -v "$1" >/dev/null 2>&1 || fail "required command not found: $1"
}

link_herdr_app_config() {
  herdr_app_dir=${HERDR_APP_HOME:-$XDG_CONFIG_HOME/herdr-app}
  # Keep shipped mods, layout click state, and runtime files in real directories.
  for herdr_app_subdir in '' layouts themes mods; do
    herdr_app_path="$herdr_app_dir${herdr_app_subdir:+/$herdr_app_subdir}"
    if [ -L "$herdr_app_path" ] || { [ -e "$herdr_app_path" ] && [ ! -d "$herdr_app_path" ]; }; then
      fail "Herdr GUI configuration directory must be a real directory; migrate manually: $herdr_app_path"
    fi
    mkdir -p "$herdr_app_path"
  done
  # Explicit portable assets only: ignored workstation files may also exist
  # in the checkout, so never discover managed entries with a wildcard.
  for herdr_app_entry in \
    settings.json \
    themes/catppuccin-latte.json themes/catppuccin-frappe.json \
    themes/catppuccin-macchiato.json themes/catppuccin-mocha.json \
    layouts/dev.json; do
    herdr_app_source="$DOTFILES_DIR/.config/herdr-app/$herdr_app_entry"
    if [ "$herdr_app_entry" = settings.json ] && [ "$PLATFORM" = macos ]; then
      herdr_app_source="$DOTFILES_DIR/.config/herdr-app/settings.macos.json"
    fi
    [ -e "$herdr_app_source" ] || continue
    # Standalone restorers fill gaps, never replace personal preferences.
    if [ "${1:-}" = missing ] &&
      { [ -e "$herdr_app_dir/$herdr_app_entry" ] || [ -L "$herdr_app_dir/$herdr_app_entry" ]; }; then
      continue
    fi
    link_path_resolved "$herdr_app_source" "$herdr_app_dir/$herdr_app_entry"
  done

  # Retire only links installed by this checkout, including dangling ones.
  # Leave local copies, foreign links and Herdr's layout state alone.
  for herdr_app_entry in \
    layouts/catppuccin.json layouts/catppuccin.svg \
    layouts/catppuccin-nvim.json layouts/catppuccin-nvim-gitview.json \
    mods/catppuccin-agents mods/catppuccin-changes mods/catppuccin-chrome \
    mods/catppuccin-files mods/catppuccin-status mods/catppuccin-tabs; do
    herdr_app_path="$herdr_app_dir/$herdr_app_entry"
    if [ -L "$herdr_app_path" ] && [ "$(readlink "$herdr_app_path")" = "$DOTFILES_DIR/.config/herdr-app/$herdr_app_entry" ]; then
      backup_path "$herdr_app_path"
    fi
  done
}

# Reuse or start the installed GUI for both mod restorers. Callers provide
# HERDR_APP_HOME and check their prerequisites first. A false result means
# setup can be deferred; a successful call leaves its JSON in HERDR_APP_STATUS.
herdr_app_ready() {
  if HERDR_APP_STATUS=$(herdr-app status 2>/dev/null); then
    return 0
  fi
  case $PLATFORM in
    ubuntu|fedora|arch|omarchy)
      if [ -z "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]; then
        warn 'no Linux desktop display is available; not launching the Herdr GUI'
        return 1
      fi
      ;;
  esac
  require_command nohup
  herdr_app_launch_log="$HERDR_APP_HOME/bootstrap-launch.log"
  info 'Opening the Herdr GUI for mod setup'
  # Keep the GUI alive after bootstrap exits, retaining its selected home.
  (umask 077; exec nohup herdr-app </dev/null >>"$herdr_app_launch_log" 2>&1) &
  herdr_app_wait=0
  # Read by both mod restorers; lib.sh is also linted independently.
  # shellcheck disable=SC2034
  until HERDR_APP_STATUS=$(herdr-app status 2>/dev/null); do
    if [ "$herdr_app_wait" -ge 30 ]; then
      warn "Herdr GUI did not respond within 30 seconds; see $herdr_app_launch_log"
      return 1
    fi
    sleep 1
    herdr_app_wait=$((herdr_app_wait + 1))
  done
}

detect_platform() {
  case $(uname -s) in
    Darwin)
      PLATFORM=macos
      ;;
    Linux)
      [ -r /etc/os-release ] || fail '/etc/os-release is missing'
      # shellcheck disable=SC1091
      . /etc/os-release
      if command -v omarchy >/dev/null 2>&1 || [ "${ID:-}" = omarchy ]; then
        PLATFORM=omarchy
      elif [ "${ID:-}" = ubuntu ]; then
        major_version=${VERSION_ID%%.*}
        [ "$major_version" -ge 24 ] 2>/dev/null || fail 'Ubuntu 24.04 or newer is required'
        PLATFORM=ubuntu
      elif [ "${ID:-}" = fedora ]; then
        [ ! -e /run/ostree-booted ] || fail 'Fedora Atomic is not supported; use a mutable Fedora Workstation installation'
        major_version=${VERSION_ID%%.*}
        [ "$major_version" -ge 43 ] 2>/dev/null || fail 'Fedora 43 or newer is required'
        PLATFORM=fedora
      elif [ "${ID:-}" = arch ]; then
        PLATFORM=arch
      else
        fail "unsupported Linux distribution: ${PRETTY_NAME:-${ID:-unknown}}"
      fi
      ;;
    *)
      fail "unsupported operating system: $(uname -s)"
      ;;
  esac
}

refresh_standard_paths() {
  if [ -x /opt/homebrew/bin/brew ]; then
    PATH="/opt/homebrew/bin:/opt/homebrew/sbin:$PATH"
  elif [ -x /usr/local/bin/brew ]; then
    PATH="/usr/local/bin:/usr/local/sbin:$PATH"
  fi
  PATH="$HOME/.local/bin:$HOME/.opencode/bin:$HOME/.local/share/pi-node/current/bin:$HOME/.local/share/mise/shims:/snap/bin:$PATH"
  export PATH
  hash -r 2>/dev/null || true
}

bootstrap_init() {
  [ "$(id -u)" -ne 0 ] || fail 'run this script as your normal user, not root'
  [ "$DOTFILES_DIR" = "$EXPECTED_DOTFILES_DIR" ] || fail "clone this repository to $EXPECTED_DOTFILES_DIR before running bootstrap"
  detect_platform
  refresh_standard_paths
}

download_installer() {
  label=$1
  shell_command=$2
  url=$3
  shift 3

  require_command curl
  installer=$(mktemp "${TMPDIR:-/tmp}/dotfiles-installer.XXXXXX")
  info "Installing $label"
  if ! curl -fsSL "$url" -o "$installer"; then
    rm -f "$installer"
    fail "failed to download the $label installer"
  fi
  if "$shell_command" "$installer" "$@"; then
    :
  else
    status=$?
    rm -f "$installer"
    fail "$label installer failed with status $status"
  fi
  rm -f "$installer"
}

install_github_release_archive() {
  label=$1
  repository=$2
  archive_prefix=$3
  archive_suffix=$4
  binary_name=$5

  temp_dir=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-release.XXXXXX")
  metadata="$temp_dir/release.json"
  curl -fsSL "https://api.github.com/repos/$repository/releases/latest" -o "$metadata"

  release_tag=$(jq -er '.tag_name' "$metadata") || fail "could not determine the latest $label release"
  release_version=${release_tag#v}
  archive="${archive_prefix}${release_version}${archive_suffix}"
  archive_url=$(jq -er --arg name "$archive" '.assets[] | select(.name == $name) | .browser_download_url' "$metadata") ||
    fail "$label release asset not found: $archive"
  checksums_url=$(jq -er '(([.assets[] | select(.name == "checksums.txt" or .name == "SHA256SUMS.txt")][0] // [.assets[] | select(.name | endswith("_checksums.txt"))][0]).browser_download_url // empty)' "$metadata") ||
    fail "$label release checksums were not published"

  info "Installing $label $release_tag"
  curl -fsSL "$archive_url" -o "$temp_dir/$archive"
  curl -fsSL "$checksums_url" -o "$temp_dir/checksums.txt"
  checksum_line=$(awk -v name="$archive" '$2 == name { print; exit }' "$temp_dir/checksums.txt")
  [ -n "$checksum_line" ] || fail "$label checksum not found for $archive"
  printf '%s\n' "$checksum_line" >"$temp_dir/checksum"
  (cd "$temp_dir" && sha256sum -c checksum)

  mkdir -p "$temp_dir/extracted" "$HOME/.local/bin"
  tar -xzf "$temp_dir/$archive" -C "$temp_dir/extracted"
  binary_source=$(find "$temp_dir/extracted" -type f -name "$binary_name" -print | head -1)
  [ -n "$binary_source" ] || fail "$binary_name was not found in $archive"
  install -m 0755 "$binary_source" "$HOME/.local/bin/$binary_name"
  rm -rf "$temp_dir"
  refresh_standard_paths
  require_command "$binary_name"
}

ensure_homebrew() {
  refresh_standard_paths
  if command -v brew >/dev/null 2>&1; then
    return
  fi

  require_command curl
  download_installer Homebrew /bin/bash https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh
  refresh_standard_paths
  require_command brew
}

ensure_brew_formulas() {
  ensure_homebrew
  missing_packages=""
  for package_name in "$@"; do
    if ! brew list --formula "$package_name" >/dev/null 2>&1; then
      missing_packages="$missing_packages $package_name"
    fi
  done
  if [ -n "$missing_packages" ]; then
    # Package names are fixed by these bootstrap scripts.
    # shellcheck disable=SC2086
    brew install $missing_packages
  fi
}

ensure_brew_casks() {
  ensure_homebrew
  missing_packages=""
  for package_name in "$@"; do
    if ! brew list --cask "$package_name" >/dev/null 2>&1; then
      missing_packages="$missing_packages $package_name"
    fi
  done
  if [ -n "$missing_packages" ]; then
    # Package names are fixed by these bootstrap scripts.
    # shellcheck disable=SC2086
    brew install --cask $missing_packages
  fi
}

ensure_ubuntu_packages() {
  missing_packages=""
  for package_name in "$@"; do
    if ! dpkg-query -W -f='${Status}' "$package_name" 2>/dev/null | grep -q 'install ok installed'; then
      missing_packages="$missing_packages $package_name"
    fi
  done
  if [ -n "$missing_packages" ]; then
    sudo apt-get update
    # Package names are fixed by these bootstrap scripts.
    # shellcheck disable=SC2086
    sudo apt-get install -y $missing_packages
  fi
}

ensure_fedora_packages() {
  missing_packages=""
  for package_name in "$@"; do
    if ! rpm -q "$package_name" >/dev/null 2>&1; then
      missing_packages="$missing_packages $package_name"
    fi
  done
  if [ -n "$missing_packages" ]; then
    # Package names are fixed by these bootstrap scripts.
    # shellcheck disable=SC2086
    sudo dnf install -y $missing_packages
  fi
}

ensure_arch_packages() {
  missing_packages=""
  for package_name in "$@"; do
    if ! pacman -Q "$package_name" >/dev/null 2>&1; then
      missing_packages="$missing_packages $package_name"
    fi
  done
  if [ -n "$missing_packages" ]; then
    # Package names are fixed by these bootstrap scripts.
    # shellcheck disable=SC2086
    sudo pacman -S --needed --noconfirm $missing_packages
  fi
}

ensure_omarchy_packages() {
  # omarchy pkg add is the supported idempotent package entry point and keeps
  # Omarchy's package lifecycle intact.
  omarchy pkg add "$@"
}

ensure_curl() {
  if command -v curl >/dev/null 2>&1; then
    return
  fi

  case $PLATFORM in
    macos) fail 'curl is required but is not available' ;;
    ubuntu) ensure_ubuntu_packages curl ca-certificates ;;
    fedora) ensure_fedora_packages curl ca-certificates ;;
    arch) ensure_arch_packages curl ca-certificates ;;
    omarchy) ensure_omarchy_packages curl ca-certificates ;;
  esac
  require_command curl
}

install_mise() {
  if command -v mise >/dev/null 2>&1; then
    return
  fi
  ensure_curl
  download_installer mise sh https://mise.run
  refresh_standard_paths
  require_command mise
}

reshim_mise_if_available() {
  if command -v mise >/dev/null 2>&1; then
    mise reshim
  fi
}

create_backup_dir() {
  if [ -n "$BACKUP_DIR" ]; then
    return
  fi

  timestamp=$(date '+%Y%m%d-%H%M%S')
  BACKUP_DIR="$BACKUP_BASE/$timestamp"
  suffix=0
  while [ -e "$BACKUP_DIR" ]; do
    suffix=$((suffix + 1))
    BACKUP_DIR="$BACKUP_BASE/$timestamp-$suffix"
  done
  mkdir -p "$BACKUP_DIR"
}

backup_path() {
  backup_source=$1
  backup_relative=${backup_source#"$HOME"/}
  create_backup_dir
  backup_destination="$BACKUP_DIR/$backup_relative"
  mkdir -p "$(dirname -- "$backup_destination")"
  mv "$backup_source" "$backup_destination"
  printf 'backed up %s -> %s\n' "$backup_source" "$backup_destination"
}

backup_copy() {
  copy_source=$1
  copy_relative=${copy_source#"$HOME"/}
  create_backup_dir
  copy_destination="$BACKUP_DIR/$copy_relative"
  mkdir -p "$(dirname -- "$copy_destination")"
  cp -p "$copy_source" "$copy_destination"
  printf 'backed up %s -> %s\n' "$copy_source" "$copy_destination"
}

link_path() {
  link_source=$1
  link_destination=$2

  if [ -L "$link_destination" ] && [ "$(readlink "$link_destination")" = "$link_source" ]; then
    printf 'linked     %s\n' "$link_destination"
    return
  fi

  if [ -e "$link_destination" ] || [ -L "$link_destination" ]; then
    backup_path "$link_destination"
  fi

  mkdir -p "$(dirname -- "$link_destination")"
  ln -s "$link_source" "$link_destination"
  printf 'linked     %s -> %s\n' "$link_destination" "$link_source"
}

resolved_existing_path() {
  resolve_input=$1
  if [ -d "$resolve_input" ]; then
    (CDPATH= cd -- "$resolve_input" && pwd -P)
    return
  fi
  [ -e "$resolve_input" ] || return 1
  resolve_parent=$(CDPATH= cd -- "$(dirname -- "$resolve_input")" && pwd -P) || return 1
  printf '%s/%s\n' "$resolve_parent" "$(basename -- "$resolve_input")"
}

symlink_points_to_path() {
  checked_link=$1
  expected_path=$2
  [ -L "$checked_link" ] || return 1

  raw_target=$(readlink "$checked_link")
  case $raw_target in
    /*) candidate_path=$raw_target ;;
    *) candidate_path="$(dirname -- "$checked_link")/$raw_target" ;;
  esac

  resolved_candidate=$(resolved_existing_path "$candidate_path") || return 1
  resolved_expected=$(resolved_existing_path "$expected_path") || return 1
  [ "$resolved_candidate" = "$resolved_expected" ]
}

link_path_resolved() {
  resolved_link_source=$1
  resolved_link_destination=$2
  if symlink_points_to_path "$resolved_link_destination" "$resolved_link_source"; then
    printf 'linked     %s\n' "$resolved_link_destination"
    return
  fi
  link_path "$resolved_link_source" "$resolved_link_destination"
}

herdr_codex_state() {
  require_command python3
  python3 "$BOOTSTRAP_DIR/herdr-codex-state.py" "${CODEX_HOME:-$HOME/.codex}"
}

herdr_claude_state() {
  require_command python3
  python3 "$BOOTSTRAP_DIR/herdr-claude-state.py" "${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
}

herdr_opencode_state() {
  require_command python3
  python3 "$BOOTSTRAP_DIR/herdr-opencode-state.py" -- \
    "${OPENCODE_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/opencode}" \
    "${XDG_STATE_HOME:-$HOME/.local/state}"
}

herdr_copilot_state() {
  require_command python3
  python3 "$BOOTSTRAP_DIR/herdr-copilot-state.py" -- "${COPILOT_HOME:-$HOME/.copilot}"
}

harness_extension_files() {
  git -C "$1" -c core.quotePath=false ls-files -- \
    ':(glob).pi/agent/extensions/*.ts' ':(glob).pi/agent/extensions/*.js'
}

ensure_real_directory() {
  directory_path=$1
  if [ -d "$directory_path" ] && [ ! -L "$directory_path" ]; then
    return
  fi
  if [ -e "$directory_path" ] || [ -L "$directory_path" ]; then
    backup_path "$directory_path"
  fi
  mkdir -p "$directory_path"
}

set_java_environment() {
  JAVA_HOME=""
  case $PLATFORM in
    macos)
      if [ -x /usr/libexec/java_home ] && /usr/libexec/java_home -v 25 >/dev/null 2>&1; then
        JAVA_HOME=$(/usr/libexec/java_home -v 25)
      fi
      ;;
    ubuntu|fedora)
      for candidate in /usr/lib/jvm/java-25-openjdk*; do
        if [ -x "$candidate/bin/java" ]; then
          JAVA_HOME=$candidate
          break
        fi
      done
      ;;
    arch|omarchy)
      JAVA_HOME=/usr/lib/jvm/java-25-openjdk
      ;;
  esac

  if [ -n "$JAVA_HOME" ] && [ -x "$JAVA_HOME/bin/java" ]; then
    PATH="$JAVA_HOME/bin:$PATH"
    export JAVA_HOME PATH
  fi
}

first_line() {
  "$@" 2>&1 | awk 'NF { print; exit }'
}
