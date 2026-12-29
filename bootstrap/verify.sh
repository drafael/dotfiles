#!/bin/sh

set -eu

BOOTSTRAP_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
# shellcheck source=lib.sh
. "$BOOTSTRAP_DIR/lib.sh"

HARNESS_DIR="$HOME/code/harness"

usage() {
  printf '%s\n' \
    'Usage: verify.sh' \
    '' \
    'Print installed tool versions without changing the workstation.'
}

print_command_version() {
  command_name=$1
  if ! command -v "$command_name" >/dev/null 2>&1; then
    warn "$command_name is not available"
    return
  fi

  case $command_name in
    git) first_line git --version ;;
    git-lfs) first_line git lfs version ;;
    gh)
      if [ "$PLATFORM" = omarchy ]; then
        printf 'gh: Omarchy lazy launcher available\n'
      else
        first_line gh --version
      fi
      ;;
    glab) first_line glab --version ;;
    mise) first_line mise --version ;;
    node) first_line node --version ;;
    npm) first_line npm --version ;;
    bun) first_line bun --version ;;
    tsc) first_line tsc --version ;;
    typescript-language-server) first_line typescript-language-server --version ;;
    tsx) first_line tsx --version ;;
    tmux) first_line tmux -V ;;
    nvim) first_line nvim --version ;;
    btop) first_line btop --version ;;
    htop) first_line htop --version ;;
    lazygit) first_line lazygit --version ;;
    diffbandit) first_line diffbandit --version ;;
    tig) first_line tig --version ;;
    mc) first_line mc --version ;;
    yazi) first_line yazi --version ;;
    mdc) first_line mdc --version ;;
    jq) first_line jq --version ;;
    tree) first_line tree --version ;;
    wget) first_line wget --version ;;
    fzf) first_line fzf --version ;;
    fd) first_line fd --version ;;
    zoxide) first_line zoxide --version ;;
    rg) first_line rg --version ;;
    revdiff) first_line revdiff --version ;;
    herdr) first_line herdr --version ;;
    herdr-app) first_line herdr-app --version ;;
    op) printf 'op: %s\n' "$(op --version)" ;;
    java) first_line java -version ;;
    javac) first_line javac -version ;;
    mvn) first_line mvn -version ;;
    gradle) first_line gradle --version ;;
  esac
}

dependency_state() {
  for dependency_command in "$@"; do
    if command -v "$dependency_command" >/dev/null 2>&1; then
      printf 'ok'
      return
    fi
  done
  printf 'missing'
}

font_family_state() {
  verified_family=$1
  if ! command -v fc-list >/dev/null 2>&1; then
    printf 'unknown'
  elif fc-list -q "$verified_family" 2>/dev/null; then
    printf 'ok'
  else
    printf 'missing'
  fi
}

print_font_support() {
  printf 'Font support: jetbrains-mono=%s cascadia-code=%s source-code-pro=%s nerd-symbols-mono=%s openmono=%s openmono-kinky=%s openmono-nerd=%s\n' \
    "$(font_family_state 'JetBrains Mono')" \
    "$(font_family_state 'Cascadia Code')" \
    "$(font_family_state 'Source Code Pro')" \
    "$(font_family_state 'Symbols Nerd Font Mono')" \
    "$(font_family_state 'OpenMono')" \
    "$(font_family_state 'OpenMono Kinky')" \
    "$(font_family_state 'OpenMono Nerd')"
}

print_yazi_support() {
  file_state=$(dependency_state file)
  printf 'Yazi support: file=%s ffmpeg=%s 7zip=%s poppler=%s resvg=%s imagemagick=%s fd=%s rg=%s fzf=%s zoxide=%s\n' \
    "$file_state" \
    "$(dependency_state ffmpeg)" \
    "$(dependency_state 7zz 7z)" \
    "$(dependency_state pdftotext)" \
    "$(dependency_state resvg)" \
    "$(dependency_state magick convert)" \
    "$(dependency_state fd)" \
    "$(dependency_state rg)" \
    "$(dependency_state fzf)" \
    "$(dependency_state zoxide)"
  if [ "$file_state" = missing ]; then
    warn 'file is required for Yazi file type detection'
  fi
}

verify_harness_link() {
  harness_link_source=$1
  harness_link_destination=$2
  if symlink_points_to_path "$harness_link_destination" "$harness_link_source"; then
    printf 'harness link: %s\n' "$harness_link_destination"
  else
    warn "$harness_link_destination does not link to $harness_link_source"
  fi
}

print_harness_status() {
  if [ -d "$HARNESS_DIR/.git" ] && command -v git >/dev/null 2>&1; then
    harness_origin=$(git -C "$HARNESS_DIR" remote get-url origin 2>/dev/null || printf 'unknown')
    printf 'coding harness: %s (%s)\n' "$HARNESS_DIR" "$harness_origin"
  elif [ -d "$HARNESS_DIR/.git" ]; then
    printf 'coding harness: %s (origin unavailable without Git)\n' "$HARNESS_DIR"
  else
    warn "coding harness checkout is not available at $HARNESS_DIR"
  fi

  verify_harness_link "$HARNESS_DIR/skills" "$HOME/.agents/skills"
  verify_harness_link "$HARNESS_DIR/.claude/skills" "$HOME/.claude/skills"
  verify_harness_link "$HARNESS_DIR/.pi/agent/themes" "$HOME/.pi/agent/themes"
  verify_harness_link "$HARNESS_DIR/.pi/agent/prompts" "$HOME/.pi/agent/prompts"
  pi_extensions="${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}/extensions"
  if [ -d "$pi_extensions" ] && [ ! -L "$pi_extensions" ]; then
    printf 'Pi extensions directory: %s\n' "$pi_extensions"
  else
    warn "$pi_extensions must be a real directory"
  fi
  if extension_files=$(harness_extension_files "$HARNESS_DIR" 2>/dev/null); then
    while IFS= read -r extension_file; do
      [ -n "$extension_file" ] || continue
      verify_harness_link "$HARNESS_DIR/$extension_file" "$pi_extensions/${extension_file##*/}"
    done <<EOF
$extension_files
EOF
  else
    warn 'cannot list versioned harness extensions'
  fi
  if [ -f "$pi_extensions/herdr-agent-state.ts" ] && [ ! -L "$pi_extensions/herdr-agent-state.ts" ]; then
    printf 'Herdr Pi integration: present (%s)\n' "$pi_extensions/herdr-agent-state.ts"
  else
    warn 'Herdr Pi integration is missing or is not a regular file'
  fi
  verify_harness_link "$HARNESS_DIR/AGENTS.md" "$HOME/.pi/agent/AGENTS.md"
  verify_harness_link "$HARNESS_DIR/AGENTS.md" "$HOME/.agents/AGENTS.md"
  verify_harness_link "$HARNESS_DIR/CLAUDE.md" "$HOME/.claude/CLAUDE.md"
}

main() {
  case ${1:-} in
    -h|--help) usage; exit 0 ;;
    '') ;;
    *) fail "unknown option: $1" ;;
  esac

  bootstrap_init
  refresh_standard_paths
  set_java_environment
  info 'Installed versions'

  if command -v mise >/dev/null 2>&1; then
    print_command_version mise
  elif [ "$PLATFORM" != macos ]; then
    warn 'mise is not available'
  fi

  for command_name in git git-lfs gh glab node npm bun tsc typescript-language-server tsx tmux nvim btop htop lazygit diffbandit tig mc yazi mdc jq tree wget fzf fd zoxide rg revdiff java javac mvn; do
    print_command_version "$command_name"
  done
  print_yazi_support
  print_font_support

  print_command_version herdr
  print_command_version herdr-app
  print_command_version op

  if [ "$PLATFORM" != ubuntu ] && [ "$PLATFORM" != fedora ]; then
    print_command_version gradle
  fi

  print_harness_status

  if command -v jq >/dev/null 2>&1 && herdr_codex_inspection=$(herdr_codex_state); then
    herdr_codex_status=$(printf '%s\n' "$herdr_codex_inspection" | jq -r .state)
    printf 'Herdr Codex integration: %s\n' "$herdr_codex_status"
    if [ "$herdr_codex_status" != complete ]; then
      warn "$(printf '%s\n' "$herdr_codex_inspection" | jq -r .reason)"
    fi
  else
    warn 'cannot inspect Herdr Codex integration; Python 3.11+ and jq are required'
  fi

  if command -v jq >/dev/null 2>&1 && herdr_claude_inspection=$(herdr_claude_state); then
    herdr_claude_status=$(printf '%s\n' "$herdr_claude_inspection" | jq -r .state)
    printf 'Herdr Claude integration: %s\n' "$herdr_claude_status"
    if [ "$herdr_claude_status" != complete ]; then
      warn "$(printf '%s\n' "$herdr_claude_inspection" | jq -r .reason)"
    fi
  else
    warn 'cannot inspect Herdr Claude integration; Python 3.11+ and jq are required'
  fi

  if command -v jq >/dev/null 2>&1 && herdr_opencode_inspection=$(herdr_opencode_state); then
    herdr_opencode_status=$(printf '%s\n' "$herdr_opencode_inspection" | jq -r .state)
    printf 'Herdr OpenCode integration: %s\n' "$herdr_opencode_status"
    if [ "$herdr_opencode_status" != complete ]; then
      warn "$(printf '%s\n' "$herdr_opencode_inspection" | jq -r .reason)"
    fi
  else
    warn 'cannot inspect Herdr OpenCode integration; Python 3.11+ and jq are required'
  fi

  if command -v jq >/dev/null 2>&1 && herdr_copilot_inspection=$(herdr_copilot_state); then
    herdr_copilot_status=$(printf '%s\n' "$herdr_copilot_inspection" | jq -r .state)
    printf 'Herdr Copilot integration: %s\n' "$herdr_copilot_status"
    if [ "$herdr_copilot_status" != complete ]; then
      warn "$(printf '%s\n' "$herdr_copilot_inspection" | jq -r .reason)"
    fi
  else
    warn 'cannot inspect Herdr Copilot integration; Python 3.11+ and jq are required'
  fi
  if command -v copilot >/dev/null 2>&1; then
    printf 'copilot: installed\n'
  else
    warn 'copilot is not available; install GitHub Copilot CLI separately'
  fi

  if [ "$PLATFORM" = omarchy ]; then
    printf 'Claude Code, Codex, OpenCode, and Pi install through Omarchy when first launched.\n'
  else
    for agent in claude codex opencode pi; do
      if command -v "$agent" >/dev/null 2>&1; then
        printf '%s: installed\n' "$agent"
      else
        warn "$agent is not available in the current PATH"
      fi
    done
  fi
}

main "$@"
