#!/bin/sh

set -eu

BOOTSTRAP_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
# shellcheck source=lib.sh
. "$BOOTSTRAP_DIR/lib.sh"

usage() {
  printf '%s\n' \
    'Usage: terminal-tools.sh' \
    '' \
    'Install missing Neovim and platform terminal tools (Ghostty and Rex on macOS).'
}

nvim_version_is_supported() {
  command -v nvim >/dev/null 2>&1 || return 1
  version=$(nvim --version | awk 'NR == 1 { sub(/^v/, "", $2); split($2, part, "."); print part[1] "." part[2] }')
  major=${version%%.*}
  minor=${version#*.}
  case "$major:$minor" in
    *[!0-9:]*|:*) return 1 ;;
  esac
  [ "$major" -gt 0 ] || [ "$minor" -ge 11 ]
}

install_ubuntu_neovim() {
  if nvim_version_is_supported; then
    return
  fi

  case $(uname -m) in
    x86_64|amd64) archive=nvim-linux-x86_64.tar.gz ;;
    aarch64|arm64) archive=nvim-linux-arm64.tar.gz ;;
    *) fail "Neovim does not publish a supported Linux archive for $(uname -m)" ;;
  esac

  info 'Installing current Neovim for Ubuntu'
  temp_dir=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-neovim.XXXXXX")
  metadata="$temp_dir/release.json"
  download -fsSL https://api.github.com/repos/neovim/neovim/releases/latest -o "$metadata"
  asset_data=$(python3 - "$archive" "$metadata" <<'PY'
import json
import sys

name = sys.argv[1]
with open(sys.argv[2], encoding="utf-8") as release_file:
    assets = json.load(release_file)["assets"]
for asset in assets:
    if asset["name"] == name:
        digest = asset.get("digest", "")
        if not digest.startswith("sha256:"):
            raise SystemExit(f"release asset {name} has no SHA-256 digest")
        print(asset["browser_download_url"])
        print(digest.removeprefix("sha256:"))
        break
else:
    raise SystemExit(f"release asset not found: {name}")
PY
)
  download_url=$(printf '%s\n' "$asset_data" | sed -n '1p')
  expected_digest=$(printf '%s\n' "$asset_data" | sed -n '2p')
  download -fsSL "$download_url" -o "$temp_dir/$archive"
  printf '%s  %s\n' "$expected_digest" "$archive" >"$temp_dir/checksum"
  check_download "$temp_dir" sha256sum
  tar -xzf "$temp_dir/$archive" -C "$temp_dir"

  install_root="$HOME/.local/share/dotfiles"
  extracted_dir=${archive%.tar.gz}
  rm -rf "$install_root/nvim"
  mkdir -p "$install_root"
  mv "$temp_dir/$extracted_dir" "$install_root/nvim"
  rm -rf "$temp_dir"
  link_path "$install_root/nvim/bin/nvim" "$HOME/.local/bin/nvim"
}

install_terminal_tools() {
  info "Ensuring terminal tools are installed on $PLATFORM"
  case $PLATFORM in
    macos)
      run_step neovim ensure_bootstrap_packages brew-formula terminal
      run_step terminals ensure_bootstrap_packages brew-cask terminal
      ;;
    ubuntu)
      run_step terminals ensure_bootstrap_packages system terminal
      run_step neovim install_ubuntu_neovim
      ;;
    fedora)
      ensure_bootstrap_packages system terminal
      if ! nvim_version_is_supported; then
        fail 'Fedora Neovim must be at least 0.11; update the Fedora package or install a supported release separately'
      fi
      ;;
    arch)
      ensure_bootstrap_packages system terminal
      ;;
    omarchy)
      ensure_bootstrap_packages system terminal
      ;;
  esac
}

main() {
  case ${1:-} in
    -h|--help) usage; exit 0 ;;
    '') ;;
    *) fail "unknown option: $1" ;;
  esac

  bootstrap_init
  install_terminal_tools
  refresh_standard_paths
  run_step nvim require_command nvim
  finish_steps 'Terminal tools'
}

main "$@"
