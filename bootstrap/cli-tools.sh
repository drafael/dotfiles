#!/bin/sh

set -eu

BOOTSTRAP_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
# shellcheck source=lib.sh
. "$BOOTSTRAP_DIR/lib.sh"

usage() {
  printf '%s\n' \
    'Usage: cli-tools.sh' \
    '' \
    'Install missing command-line tools without upgrading installed tools.'
}

install_starship() {
  if command -v starship >/dev/null 2>&1; then
    return
  fi
  mkdir -p "$HOME/.local/bin"
  download_installer Starship sh https://starship.rs/install.sh -y -b "$HOME/.local/bin"
}

install_ubuntu_glab() {
  info 'Ensuring GitLab CLI is installed'
  sudo systemctl enable --now snapd.socket >/dev/null 2>&1 || warn 'could not start snapd.socket; snap may already be active'
  if ! sudo snap list glab >/dev/null 2>&1; then
    sudo snap install glab
  fi
  sudo snap connect glab:ssh-keys >/dev/null 2>&1 || warn 'could not grant glab access to SSH keys'
  sudo snap connect glab:password-manager-service >/dev/null 2>&1 || warn 'could not connect glab to the desktop keyring; it may use plaintext credential storage'
}

install_ubuntu_yazi() {
  if command -v yazi >/dev/null 2>&1; then
    return
  fi

  info 'Configuring the official Yazi APT repository'
  keyring=/usr/share/keyrings/yazi-keyring.gpg
  source_list=/etc/apt/sources.list.d/yazi.list
  source_entry='deb [signed-by=/usr/share/keyrings/yazi-keyring.gpg] https://yazi-rs.github.io/builds/ stable main'

  if [ ! -s "$keyring" ]; then
    download -fsSL https://yazi-rs.github.io/builds/yazi-keyring.gpg | sudo tee "$keyring" >/dev/null
  fi
  if ! grep -Fqx "$source_entry" "$source_list" 2>/dev/null; then
    printf '%s\n' "$source_entry" | sudo tee "$source_list" >/dev/null
  fi
  ensure_ubuntu_packages yazi
  require_command yazi
}

install_optional_ubuntu_resvg() {
  if command -v resvg >/dev/null 2>&1; then
    return
  fi
  if apt-cache show resvg >/dev/null 2>&1; then
    ensure_ubuntu_packages resvg
  else
    warn 'resvg is unavailable from the configured Ubuntu repositories; Yazi SVG previews will be unavailable'
  fi
}

install_linux_lazygit() {
  if command -v lazygit >/dev/null 2>&1; then
    return
  fi

  case $(uname -m) in
    x86_64|amd64) release_arch=x86_64 ;;
    aarch64|arm64) release_arch=arm64 ;;
    *) fail "LazyGit does not publish a supported Linux archive for $(uname -m)" ;;
  esac
  install_github_release_archive LazyGit jesseduffield/lazygit lazygit_ "_linux_${release_arch}.tar.gz" lazygit
}

install_linux_diffbandit() {
  command -v diffbandit >/dev/null 2>&1 && return

  case $(uname -m) in
    x86_64|amd64) release_arch=x86_64 ;;
    aarch64|arm64) release_arch=aarch64 ;;
    *) fail "DiffBandit does not publish a supported Linux archive for $(uname -m)" ;;
  esac
  install_github_release_archive DiffBandit CoreyKaylor/diffbandit diffbandit-v "-${release_arch}-unknown-linux-gnu.tar.gz" diffbandit
}

install_linux_mdc() {
  if command -v mdc >/dev/null 2>&1; then
    return
  fi

  case $(uname -m) in
    x86_64|amd64) release_arch=amd64 ;;
    aarch64|arm64) release_arch=arm64 ;;
    *) fail "Midday Commander does not publish a supported Linux archive for $(uname -m)" ;;
  esac
  install_github_release_archive 'Midday Commander' kooler/MiddayCommander MiddayCommander_ "_linux_${release_arch}.tar.gz" mdc
}

install_macos_media_tool() {
  ensure_brew_formulas "$1"
  refresh_standard_paths
  command -v "$2" >/dev/null 2>&1 || brew link --force --overwrite "$1"
}

install_macos_cli_tools() {
  run_step 'CLI packages' ensure_bootstrap_packages brew-formula cli

  if ! command -v ffmpeg >/dev/null 2>&1; then
    run_step ffmpeg install_macos_media_tool ffmpeg-full ffmpeg
  fi
  if ! command -v magick >/dev/null 2>&1 && ! command -v convert >/dev/null 2>&1; then
    run_step imagemagick install_macos_media_tool imagemagick-full magick
  fi
}

install_ubuntu_cli_tools() {
  run_step prerequisites ensure_bootstrap_packages system prerequisites
  run_step universe sudo add-apt-repository -y universe
  run_step 'CLI packages' ensure_bootstrap_packages system cli

  run_step glab install_ubuntu_glab
  run_step starship install_starship
  run_step yazi install_ubuntu_yazi
  run_step resvg install_optional_ubuntu_resvg
  run_step lazygit install_linux_lazygit
  run_step mdc install_linux_mdc
  if [ -x /usr/bin/fdfind ]; then
    run_step fd link_path /usr/bin/fdfind "$HOME/.local/bin/fd"
  fi
}

install_fedora_yazi() {
  command -v yazi >/dev/null 2>&1 && return

  case $(uname -m) in
    x86_64|aarch64) release_arch=$(uname -m) ;;
    *) fail "Yazi does not publish a supported Linux archive for $(uname -m)" ;;
  esac
  asset="yazi-${release_arch}-unknown-linux-gnu.zip"
  temp_dir=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-yazi.XXXXXX")
  metadata="$temp_dir/release.json"
  download -fsSL https://api.github.com/repos/sxyazi/yazi/releases/latest -o "$metadata"
  asset_url=$(jq -er --arg name "$asset" '.assets[] | select(.name == $name) | .browser_download_url' "$metadata") ||
    fail "Yazi release asset not found: $asset"
  asset_digest=$(jq -er --arg name "$asset" '.assets[] | select(.name == $name) | .digest | select(type == "string" and test("^sha256:[0-9a-fA-F]{64}$"))' "$metadata") ||
    fail "Yazi release asset has no SHA-256 digest: $asset"
  download -fsSL "$asset_url" -o "$temp_dir/$asset"
  printf '%s  %s\n' "${asset_digest#sha256:}" "$asset" >"$temp_dir/checksum"
  check_download "$temp_dir" sha256sum
  unzip -q "$temp_dir/$asset" -d "$temp_dir/extracted"
  release_dir="$temp_dir/extracted/${asset%.zip}"
  if [ ! -f "$release_dir/yazi" ] || [ ! -f "$release_dir/ya" ]; then
    fail "unexpected Yazi archive layout: $asset"
  fi
  ensure_real_directory "$HOME/.local/bin"
  install -m 0755 "$release_dir/yazi" "$HOME/.local/bin/yazi"
  if ! command -v ya >/dev/null 2>&1; then
    install -m 0755 "$release_dir/ya" "$HOME/.local/bin/ya"
  fi
  rm -rf "$temp_dir"
  refresh_standard_paths
}

install_fedora_cli_tools() {
  run_step 'CLI packages' ensure_bootstrap_packages system cli
  command -v wget >/dev/null 2>&1 || run_step wget ensure_fedora_packages wget1-wget
  command -v ffmpeg >/dev/null 2>&1 || run_step ffmpeg ensure_fedora_packages ffmpeg-free
  run_step starship install_starship
  run_step yazi install_fedora_yazi
  run_step lazygit install_linux_lazygit
  run_step mdc install_linux_mdc
  if ! command -v resvg >/dev/null 2>&1; then
    warn 'resvg is unavailable from the Fedora repositories; Yazi SVG previews will be unavailable'
  fi
}

install_arch_cli_tools() {
  run_step 'CLI packages' ensure_bootstrap_packages system cli
  run_step mdc install_linux_mdc
}

install_omarchy_cli_tools() {
  run_step 'CLI packages' ensure_bootstrap_packages system cli
  command -v gh >/dev/null 2>&1 || run_step gh omarchy-mise-install gh
  run_step mdc install_linux_mdc
}

verify_cli_commands() {
  for command_name in git git-lfs gh glab starship tmux fzf fd zoxide rg btop htop lazygit diffbandit tig mc yazi mdc jq tree wget; do
    require_command "$command_name"
  done
  require_command file
  require_command ffmpeg
  if ! command -v 7zz >/dev/null 2>&1 && ! command -v 7z >/dev/null 2>&1; then
    fail 'required command not found: 7zz or 7z'
  fi
  require_command pdftotext
  if ! command -v magick >/dev/null 2>&1 && ! command -v convert >/dev/null 2>&1; then
    fail 'required command not found: magick or convert'
  fi
}

install_cli_tools() {
  info "Ensuring command-line tools are installed on $PLATFORM"
  case $PLATFORM in
    macos) install_macos_cli_tools ;;
    ubuntu) install_ubuntu_cli_tools ;;
    fedora) install_fedora_cli_tools ;;
    arch) install_arch_cli_tools ;;
    omarchy) install_omarchy_cli_tools ;;
  esac
  if [ "$PLATFORM" != macos ]; then
    run_step diffbandit install_linux_diffbandit
  fi
  refresh_standard_paths
  run_step verification verify_cli_commands
  finish_steps 'CLI tools'
}

main() {
  case ${1:-} in
    -h|--help) usage; exit 0 ;;
    '') ;;
    *) fail "unknown option: $1" ;;
  esac

  bootstrap_init
  install_cli_tools
}

main "$@"
