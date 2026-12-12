#!/bin/sh
set -eu

repository=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/openmono-bootstrap-test.XXXXXX")
trap 'rm -rf "$work"' EXIT HUP INT TERM
mkdir -p "$work/tmp"
cp "$repository/bootstrap/lib.sh" "$repository/bootstrap/packages.sh" "$work/"
sed '$d' "$repository/bootstrap/fonts.sh" >"$work/fonts.sh"

# Use the release's directory layout and style counts without downloading fonts.
version=$(awk -F= '/^OPENMONO_VERSION=/ {print $2}' "$work/fonts.sh")
fixture_sha256=$(python3 - "$work/bundle.zip" "$version" <<'PY'
import hashlib
import sys
import zipfile
from pathlib import Path

archive, version = sys.argv[1:]
with zipfile.ZipFile(archive, "w") as zf:
    for family, count in (("OpenMono", 90), ("OpenMonoKinky", 90), ("OpenMonoNerd", 8)):
        for index in range(1, count + 1):
            zf.writestr(f"{family}-{version}/ttf/{family}-{index}.ttf", family)
        zf.writestr(f"{family}-{version}/woff2/{family}-Regular.woff2", family)
print(hashlib.sha256(Path(archive).read_bytes()).hexdigest())
PY
)

cat >>"$work/fonts.sh" <<'SH'
PLATFORM=$TEST_PLATFORM
OPENMONO_SHA256=$FIXTURE_SHA256
ensure_bootstrap_packages() { :; }
sudo() { :; }
install_ubuntu_source_code_pro() { :; }
install_linux_nerd_fonts() { :; }
install_packaged_nerd_font_fallback_config() { :; }
# The checksum tool for the other platform may not be installed on this runner.
if ! command -v shasum >/dev/null 2>&1; then
  shasum() { [ "$1 $2" = '-a 256' ]; shift 2; sha256sum "$@"; }
fi
if ! command -v sha256sum >/dev/null 2>&1; then
  sha256sum() { shasum -a 256 "$@"; }
fi
curl() {
  [ "$1" = -fsSL ]
  [ "$2" = "https://github.com/anomalyco/openmono/releases/download/v$OPENMONO_VERSION/OpenMonoAll-$OPENMONO_VERSION.zip" ]
  [ "$3" = -o ]
  printf 'download\n' >>"$DOWNLOADS"
  cp "$FIXTURE" "$4"
}
install_fonts
SH

export TMPDIR="$work/tmp" FIXTURE="$work/bundle.zip" FIXTURE_SHA256="$fixture_sha256" DOWNLOADS="$work/downloads"
for platform in macos ubuntu fedora arch omarchy; do
  export HOME="$work/$platform home" TEST_PLATFORM="$platform"
  unset XDG_DATA_HOME
  case $platform in
    macos) destination="$HOME/Library/Fonts/OpenMono" ;;
    ubuntu) destination="$HOME/.local/share/fonts/OpenMono" ;;
    *) export XDG_DATA_HOME="$HOME/xdg data"; destination="$XDG_DATA_HOME/fonts/OpenMono" ;;
  esac
  : >"$DOWNLOADS"

  sh "$work/fonts.sh"
  [ "$(find "$destination" -type f -name '*.ttf' | wc -l | tr -d ' ')" = 188 ]
  [ -f "$destination/OpenMono-90.ttf" ]
  [ -f "$destination/OpenMonoKinky-90.ttf" ]
  [ -f "$destination/OpenMonoNerd-8.ttf" ]
  [ -z "$(find "$destination" -type f ! -name '*.ttf' -print)" ]

  sh "$work/fonts.sh"
  [ "$(grep -c '^download$' "$DOWNLOADS")" = 1 ]

  rm "$destination/OpenMonoKinky-90.ttf"
  sh "$work/fonts.sh"
  [ -f "$destination/OpenMonoKinky-90.ttf" ]
  [ "$(grep -c '^download$' "$DOWNLOADS")" = 2 ]
done

printf 'corrupt archive\n' >"$work/corrupt.zip"
if HOME="$work/corrupt home" XDG_DATA_HOME= FIXTURE="$work/corrupt.zip" sh "$work/fonts.sh" >"$work/failure.log" 2>&1; then
  printf 'OpenMono install accepted a corrupt archive\n' >&2
  exit 1
fi
grep -Fq 'FAILED' "$work/failure.log"
[ ! -e "$work/corrupt home/.local/share/fonts/OpenMono" ]
[ -z "$(find "$TMPDIR" -name 'dotfiles-openmono.*' -print)" ]
printf 'OpenMono all-family install, rerun, repair, and checksum checks passed.\n'
