#!/bin/sh

set -eu

BOOTSTRAP_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
# shellcheck source=lib.sh
. "$BOOTSTRAP_DIR/lib.sh"

NERD_FONTS_REPOSITORY=ryanoasis/nerd-fonts
# Ubuntu 24.04 has no Source Code Pro package, so pin Adobe's upstream OTF release.
SOURCE_CODE_PRO_VERSION=2.042R-u_1.062R-i
SOURCE_CODE_PRO_ARCHIVE="OTF-source-code-pro-$SOURCE_CODE_PRO_VERSION.zip"
SOURCE_CODE_PRO_SHA256=754a2e3ebb945ae905d720ac5896b3b34acc9546dd6551ef9536869788629dae
SOURCE_CODE_PRO_URL="https://github.com/adobe-fonts/source-code-pro/releases/download/2.042R-u/1.062R-i/1.026R-vf/$SOURCE_CODE_PRO_ARCHIVE"
OPENMONO_VERSION=1.002
OPENMONO_ARCHIVE="OpenMonoAll-$OPENMONO_VERSION.zip"
OPENMONO_SHA256=7e2d83fd685043fc03f1d73791f0aa8ba3c481d11e31377014f9c8f27e8c3a0e
OPENMONO_URL="https://github.com/anomalyco/openmono/releases/download/v$OPENMONO_VERSION/$OPENMONO_ARCHIVE"

usage() {
  printf '%s\n' \
    'Usage: fonts.sh' \
    '' \
    'Install Fira Code, JetBrains Mono, Cascadia Code, Source Code Pro,' \
    'FiraCode Nerd Font, symbols-only Nerd Fonts, and the full OpenMono bundle' \
    '(OpenMono, OpenMono Kinky, and OpenMono Nerd).' \
    'Font installation does not change the selected terminal or desktop font.'
}

font_family_is_available() {
  family_name=$1
  fc-list : family 2>/dev/null | grep -Fq "$family_name"
}

install_nerd_font_fallback_config() {
  fallback_source=$1
  fallback_destination="$XDG_CONFIG_HOME/fontconfig/conf.d/10-nerd-font-symbols.conf"
  fallback_temp=$(mktemp "${TMPDIR:-/tmp}/dotfiles-nerd-font-fallback.XXXXXX")
  sed 's#<family>Symbols Nerd Font</family>#<family>Symbols Nerd Font Mono</family>#g' \
    "$fallback_source" >"$fallback_temp"
  grep -Fq '<family>Symbols Nerd Font Mono</family>' "$fallback_temp" || {
    rm -f "$fallback_temp"
    fail 'Nerd Fonts fallback configuration does not define the monospace symbols family'
  }
  mkdir -p "$(dirname -- "$fallback_destination")"
  if ! cmp -s "$fallback_temp" "$fallback_destination"; then
    cp -f "$fallback_temp" "$fallback_destination"
  fi
  rm -f "$fallback_temp"
}

install_packaged_nerd_font_fallback_config() {
  fallback_source=/usr/share/fontconfig/conf.avail/10-nerd-font-symbols.conf
  [ -f "$fallback_source" ] || fail "Nerd Fonts fallback configuration not found: $fallback_source"
  install_nerd_font_fallback_config "$fallback_source"
}

install_linux_nerd_font_asset() {
  metadata=$1
  temp_dir=$2
  asset_name=$3
  destination=$4

  asset_url=$(jq -er --arg name "$asset_name" '.assets[] | select(.name == $name) | .browser_download_url' "$metadata") ||
    fail "Nerd Fonts release asset not found: $asset_name"
  asset_digest=$(jq -er --arg name "$asset_name" '.assets[] | select(.name == $name) | .digest // empty' "$metadata") ||
    fail "Nerd Fonts release asset has no digest: $asset_name"
  case $asset_digest in
    sha256:*) expected_digest=${asset_digest#sha256:} ;;
    *) fail "Nerd Fonts release asset has no SHA-256 digest: $asset_name" ;;
  esac

  archive="$temp_dir/$asset_name"
  extracted="$temp_dir/${asset_name%.tar.xz}"
  download -fsSL "$asset_url" -o "$archive"
  printf '%s  %s\n' "$expected_digest" "$asset_name" >"$temp_dir/checksum"
  check_download "$temp_dir" sha256sum

  mkdir -p "$extracted"
  tar -xJf "$archive" -C "$extracted"
  if ! find "$extracted" -type f \( -name '*.ttf' -o -name '*.otf' \) -print | grep -q .; then
    fail "no font files found in $asset_name"
  fi

  rm -rf "$destination"
  mkdir -p "$destination"
  find "$extracted" -type f \( -name '*.ttf' -o -name '*.otf' \) -exec cp -f {} "$destination/" \;
}

install_ubuntu_source_code_pro() {
  font_family_is_available 'Source Code Pro' && return

  info "Installing Source Code Pro $SOURCE_CODE_PRO_VERSION"
  temp_dir=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-source-code-pro.XXXXXX")
  download -fsSL "$SOURCE_CODE_PRO_URL" -o "$temp_dir/$SOURCE_CODE_PRO_ARCHIVE"
  printf '%s  %s\n' "$SOURCE_CODE_PRO_SHA256" "$SOURCE_CODE_PRO_ARCHIVE" >"$temp_dir/checksum"
  check_download "$temp_dir" sha256sum
  unzip -q "$temp_dir/$SOURCE_CODE_PRO_ARCHIVE" -d "$temp_dir/extracted"

  source_dir="$temp_dir/extracted/OTF"
  if ! find "$source_dir" -type f -name '*.otf' -print | grep -q .; then
    fail "no OpenType fonts found in $SOURCE_CODE_PRO_ARCHIVE"
  fi

  destination=${XDG_DATA_HOME:-"$HOME/.local/share"}/fonts/SourceCodePro
  rm -rf "$destination"
  mkdir -p "$destination"
  find "$source_dir" -type f -name '*.otf' -exec cp -f {} "$destination/" \;
  rm -rf "$temp_dir"
  fc-cache -f
  font_family_is_available 'Source Code Pro' || fail 'Source Code Pro was not installed'
}

openmono_bundle_is_complete() {
  openmono_check_dir=$1
  # Each family's minimum is the style count in the pinned all-family release.
  for openmono_style_count in OpenMono:90 OpenMonoKinky:90 OpenMonoNerd:8; do
    set -- "$openmono_check_dir/${openmono_style_count%:*}"-*.ttf
    [ "$#" -ge "${openmono_style_count#*:}" ] || return 1
    for openmono_font do
      [ -f "$openmono_font" ] && [ -s "$openmono_font" ] || return 1
    done
  done
}

install_openmono_fonts() (
  openmono_destination=$(openmono_font_directory)
  if openmono_bundle_is_complete "$openmono_destination"; then
    exit 0
  fi

  info "Installing OpenMono, OpenMono Kinky, and OpenMono Nerd $OPENMONO_VERSION"
  openmono_temp=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-openmono.XXXXXX")
  trap 'rm -rf "$openmono_temp"' EXIT
  trap 'exit 1' HUP INT TERM
  download -fsSL "$OPENMONO_URL" -o "$openmono_temp/$OPENMONO_ARCHIVE"
  printf '%s  %s\n' "$OPENMONO_SHA256" "$OPENMONO_ARCHIVE" >"$openmono_temp/checksum"
  if [ "$PLATFORM" = macos ]; then
    check_download "$openmono_temp" shasum -a 256
  else
    check_download "$openmono_temp" sha256sum
  fi

  unzip -qj "$openmono_temp/$OPENMONO_ARCHIVE" \
    "OpenMono-$OPENMONO_VERSION/ttf/*.ttf" \
    "OpenMonoKinky-$OPENMONO_VERSION/ttf/*.ttf" \
    "OpenMonoNerd-$OPENMONO_VERSION/ttf/*.ttf" -d "$openmono_temp/fonts"
  openmono_bundle_is_complete "$openmono_temp/fonts" || fail "incomplete font bundle in $OPENMONO_ARCHIVE"

  mkdir -p "$openmono_destination"
  install -m 0644 "$openmono_temp"/fonts/*.ttf "$openmono_destination/"
)

install_ubuntu_fonts() {
  run_step prerequisites ensure_ubuntu_packages software-properties-common
  run_step universe sudo add-apt-repository -y universe
  run_step 'Font packages' ensure_bootstrap_packages system fonts
  run_step 'Source Code Pro' install_ubuntu_source_code_pro
  run_step 'Nerd Fonts' install_linux_nerd_fonts
}

install_fedora_fonts() {
  run_step 'Font packages' ensure_bootstrap_packages system fonts
  run_step 'Nerd Fonts' install_linux_nerd_fonts
}

install_linux_nerd_fonts() {
  install_firacode_nerd=false
  install_symbols_nerd=false
  symbols_fallback_config="$XDG_CONFIG_HOME/fontconfig/conf.d/10-nerd-font-symbols.conf"
  font_family_is_available 'FiraCode Nerd Font Mono' || install_firacode_nerd=true
  if ! font_family_is_available 'Symbols Nerd Font Mono' ||
     ! grep -Fq '<family>Symbols Nerd Font Mono</family>' "$symbols_fallback_config" 2>/dev/null; then
    install_symbols_nerd=true
  fi
  if [ "$install_firacode_nerd" = false ] && [ "$install_symbols_nerd" = false ]; then
    return
  fi

  temp_dir=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-fonts.XXXXXX")
  metadata="$temp_dir/release.json"
  download -fsSL "https://api.github.com/repos/$NERD_FONTS_REPOSITORY/releases/latest" -o "$metadata"
  release_tag=$(jq -er '.tag_name' "$metadata") || fail 'could not determine the latest Nerd Fonts release'
  font_root=${XDG_DATA_HOME:-"$HOME/.local/share"}/fonts
  info "Installing Nerd Fonts $release_tag"

  if [ "$install_firacode_nerd" = true ]; then
    run_step FiraCode install_linux_nerd_font_asset "$metadata" "$temp_dir" FiraCode.tar.xz "$font_root/FiraCodeNerdFont"
  fi
  if [ "$install_symbols_nerd" = true ]; then
    symbols_extract_dir="$temp_dir/NerdFontsSymbolsOnly"
    install_linux_nerd_font_asset "$metadata" "$temp_dir" NerdFontsSymbolsOnly.tar.xz "$font_root/NerdFontsSymbolsOnly"
    fallback_config=$(find "$symbols_extract_dir" -type f -name 10-nerd-font-symbols.conf -print | head -1)
    [ -n "$fallback_config" ] || fail 'Nerd Fonts symbols fallback configuration was not found'
    install_nerd_font_fallback_config "$fallback_config"
  fi

  rm -rf "$temp_dir"
  fc-cache -f
  finish_steps 'Nerd Fonts'
  font_family_is_available 'FiraCode Nerd Font Mono' || fail 'FiraCode Nerd Font Mono was not installed'
  font_family_is_available 'Symbols Nerd Font Mono' || fail 'Symbols Nerd Font Mono was not installed'
  grep -Fq '<family>Symbols Nerd Font Mono</family>' "$symbols_fallback_config" ||
    fail 'Nerd Fonts monospace symbols fallback configuration was not installed'
}

verify_requested_fonts() {
  if ! command -v fc-list >/dev/null 2>&1; then
    warn 'fontconfig is unavailable; skipping font-family verification'
    return
  fi

  if command -v fc-cache >/dev/null 2>&1; then
    fc-cache -f
  fi
  for family_name in 'JetBrains Mono' 'Cascadia Code' 'Source Code Pro' 'Symbols Nerd Font Mono'; do
    font_family_is_available "$family_name" || fail "$family_name was not installed"
  done
  for family_name in 'OpenMono' 'OpenMono Kinky' 'OpenMono Nerd'; do
    fc-list -q "$family_name" || fail "$family_name was not installed"
  done
}

install_fonts() {
  info "Ensuring workstation fonts are installed on $PLATFORM"
  case $PLATFORM in
    macos)
      # Yazi uses Nerd Font icons. The symbols-only family can be selected as a
      # terminal fallback without replacing the primary text font.
      run_step 'Font packages' ensure_bootstrap_packages brew-cask fonts
      ;;
    ubuntu)
      install_ubuntu_fonts
      ;;
    fedora)
      install_fedora_fonts
      ;;
    arch)
      run_step 'Font packages' ensure_bootstrap_packages system fonts
      run_step fontconfig install_packaged_nerd_font_fallback_config
      ;;
    omarchy)
      # Keep Omarchy's selected system font and install the families only.
      run_step 'Font packages' ensure_bootstrap_packages system fonts
      run_step fontconfig install_packaged_nerd_font_fallback_config
      ;;
  esac
  run_step OpenMono install_openmono_fonts
  finish_steps Fonts
}

main() {
  case ${1:-} in
    -h|--help) usage; exit 0 ;;
    '') ;;
    *) fail "unknown option: $1" ;;
  esac

  bootstrap_init
  install_fonts
  verify_requested_fonts
}

main "$@"
