#!/bin/sh

set -eu

BOOTSTRAP_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
# shellcheck source=lib.sh
. "$BOOTSTRAP_DIR/lib.sh"

HARNESS_DIR="$HOME/code/harness"
HARNESS_HTTPS_URL=https://github.com/drafael/coding-harness.git
HARNESS_SSH_URL=git@github.com:drafael/coding-harness.git
REVDIFF_REPOSITORY=umputun/revdiff
REVDIFF_URL=https://github.com/umputun/revdiff

usage() {
  printf '%s\n' \
    'Usage: coding-agents.sh' \
    '' \
    'Install missing coding-agent tools, integrations, and shared harness configuration.' \
    'Automatically migrate OpenCode V1 to V2 after a configuration backup (except Omarchy).' \
    'Herdr Codex, Claude, OpenCode, and Copilot setup requires Python 3.11+ and jq; configuration is validated before Herdr writes.'
}

ensure_javascript_prerequisite() {
  if command -v npm >/dev/null 2>&1; then
    return
  fi
  info 'JavaScript tooling is required for npm-based coding agents'
  run_step javascript.sh "$BOOTSTRAP_DIR/javascript.sh"
  refresh_standard_paths
  require_command npm
}

ensure_git() {
  if command -v git >/dev/null 2>&1; then
    return
  fi

  case $PLATFORM in
    macos) ensure_brew_formulas git ;;
    ubuntu) ensure_ubuntu_packages git ;;
    fedora) ensure_fedora_packages git ;;
    arch) ensure_arch_packages git ;;
    omarchy) ensure_omarchy_packages git ;;
  esac
  require_command git
}

harness_origin_is_expected() {
  case $1 in
    https://github.com/drafael/coding-harness|https://github.com/drafael/coding-harness.git|git@github.com:drafael/coding-harness|git@github.com:drafael/coding-harness.git|ssh://git@github.com/drafael/coding-harness|ssh://git@github.com/drafael/coding-harness.git)
      return 0
      ;;
    *) return 1 ;;
  esac
}

clone_harness() {
  mkdir -p "$(dirname -- "$HARNESS_DIR")"
  ssh_command='ssh -o BatchMode=yes -o ConnectTimeout=5'
  if GIT_SSH_COMMAND=$ssh_command git ls-remote "$HARNESS_SSH_URL" HEAD >/dev/null 2>&1; then
    info 'Cloning coding harness over SSH'
    GIT_SSH_COMMAND=$ssh_command git clone "$HARNESS_SSH_URL" "$HARNESS_DIR"
  else
    warn 'GitHub SSH access is unavailable; cloning the coding harness over HTTPS'
    git clone "$HARNESS_HTTPS_URL" "$HARNESS_DIR"
  fi
}

ensure_harness_checkout() {
  ensure_git
  if [ -e "$HARNESS_DIR" ] || [ -L "$HARNESS_DIR" ]; then
    [ -d "$HARNESS_DIR/.git" ] || fail "$HARNESS_DIR exists but is not a Git checkout"
    harness_origin=$(git -C "$HARNESS_DIR" remote get-url origin 2>/dev/null || true)
    harness_origin_is_expected "$harness_origin" ||
      fail "$HARNESS_DIR has unexpected origin: ${harness_origin:-none}"
  else
    clone_harness
  fi

  for skills_directory in skills .claude/skills; do
    [ -d "$HARNESS_DIR/$skills_directory" ] ||
      fail "coding harness skills directory not found: $HARNESS_DIR/$skills_directory; update the checkout and rerun"
  done
  for harness_directory in themes extensions; do
    [ -d "$HARNESS_DIR/.pi/agent/$harness_directory" ] ||
      fail "coding harness directory not found: $HARNESS_DIR/.pi/agent/$harness_directory"
  done
  [ -f "$HARNESS_DIR/AGENTS.md" ] || fail "coding harness file not found: $HARNESS_DIR/AGENTS.md"
  [ -f "$HARNESS_DIR/CLAUDE.md" ] || fail "coding harness file not found: $HARNESS_DIR/CLAUDE.md"
}

link_harness_extensions() {
  pi_agent_dir=${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}
  pi_extensions="$pi_agent_dir/extensions"
  harness_extensions="$HARNESS_DIR/.pi/agent/extensions"
  extension_files=$(harness_extension_files "$HARNESS_DIR") || fail 'cannot list versioned harness extensions'

  # Resolve the nearest existing ancestor before creating any custom agent path.
  pi_existing_parent=$pi_agent_dir
  while [ ! -e "$pi_existing_parent" ] && [ ! -L "$pi_existing_parent" ]; do
    pi_existing_parent=$(dirname -- "$pi_existing_parent")
  done
  pi_resolved_parent=$(resolved_existing_path "$pi_existing_parent") || fail "cannot resolve Pi agent directory: $pi_agent_dir"
  harness_resolved=$(resolved_existing_path "$HARNESS_DIR")
  case "$pi_resolved_parent/" in
    "$harness_resolved/"*) fail 'Pi agent directory must be outside the harness checkout' ;;
  esac

  if [ -L "$pi_extensions" ]; then
    symlink_points_to_path "$pi_extensions" "$harness_extensions" ||
      fail "unexpected Pi extensions directory symlink: $pi_extensions"
    # Converting the container must not silently hide extra files in its target.
    for extension_entry in "$harness_extensions"/* "$harness_extensions"/.[!.]* "$harness_extensions"/..?*; do
      if [ ! -e "$extension_entry" ] && [ ! -L "$extension_entry" ]; then continue; fi
      printf '%s\n' "$extension_files" | grep -Fxq -- ".pi/agent/extensions/${extension_entry##*/}" ||
        fail "unexpected entry in symlinked harness extensions: $extension_entry"
    done
  elif [ -e "$pi_extensions" ] && [ ! -d "$pi_extensions" ]; then
    fail "Pi extensions path is not a directory: $pi_extensions"
  fi

  if [ -L "$pi_extensions/herdr-agent-state.ts" ] ||
    { [ -e "$pi_extensions/herdr-agent-state.ts" ] && [ ! -f "$pi_extensions/herdr-agent-state.ts" ]; }; then
    fail "conflicting Herdr Pi integration: $pi_extensions/herdr-agent-state.ts"
  fi

  # Preflight every versioned destination before backing up or replacing any.
  while IFS= read -r extension_file; do
    [ -n "$extension_file" ] || continue
    extension_name=${extension_file##*/}
    [ "$extension_name" != herdr-agent-state.ts ] || fail 'herdr-agent-state.ts is reserved for Herdr'
    [ -f "$HARNESS_DIR/$extension_file" ] || fail "missing versioned harness extension: $extension_file"
    if symlink_points_to_path "$pi_extensions/$extension_name" "$HARNESS_DIR/$extension_file"; then
      continue
    fi
    if [ -L "$pi_extensions/$extension_name" ]; then
      fail "conflicting Pi extension: $pi_extensions/$extension_name"
    elif [ -e "$pi_extensions/$extension_name" ]; then
      [ -f "$pi_extensions/$extension_name" ] || fail "conflicting Pi extension: $pi_extensions/$extension_name"
      require_command cmp
      cmp -s "$pi_extensions/$extension_name" "$HARNESS_DIR/$extension_file" ||
        fail "conflicting Pi extension: $pi_extensions/$extension_name"
    fi
  done <<EOF
$extension_files
EOF

  ensure_real_directory "$pi_extensions"
  while IFS= read -r extension_file; do
    [ -n "$extension_file" ] || continue
    run_step "${extension_file##*/}" link_path_resolved "$HARNESS_DIR/$extension_file" "$pi_extensions/${extension_file##*/}"
  done <<EOF
$extension_files
EOF

  finish_steps 'Pi extensions'

  # Renames/removals need an explicit retirement decision, never a file sweep.
  for extension_entry in "$pi_extensions"/*.ts "$pi_extensions"/*.js; do
    if [ -L "$extension_entry" ] && [ ! -e "$extension_entry" ]; then
      warn "broken Pi extension link; review manually: $extension_entry"
    fi
  done
}

link_harness_configuration() {
  info 'Linking coding harness configuration'
  select_backup_dir
  run_step extensions link_harness_extensions
  extensions_status=$STEP_STATUS
  run_step 'Agent skills' link_path_resolved "$HARNESS_DIR/skills" "$HOME/.agents/skills"
  run_step 'Claude skills' link_path_resolved "$HARNESS_DIR/.claude/skills" "$HOME/.claude/skills"
  # Pi's extension preflight also checks that its agent directory is safe.
  if [ "$extensions_status" = 0 ]; then
    run_step themes link_path_resolved "$HARNESS_DIR/.pi/agent/themes" "$HOME/.pi/agent/themes"
    if [ -d "$HARNESS_DIR/.pi/agent/prompts" ]; then
      run_step prompts link_path_resolved "$HARNESS_DIR/.pi/agent/prompts" "$HOME/.pi/agent/prompts"
    else
      warn "harness prompts directory not found; skipping shared Pi prompts: $HARNESS_DIR/.pi/agent/prompts"
    fi
    if [ -f "$HARNESS_DIR/.pi/agent/stt.json" ]; then
      run_step stt.json link_path_resolved "$HARNESS_DIR/.pi/agent/stt.json" "$HOME/.pi/agent/stt.json"
    else
      warn "harness stt.json not found; update $HARNESS_DIR to enable shared Pi Voice STT configuration"
    fi
    run_step 'Pi AGENTS.md' link_path_resolved "$HARNESS_DIR/AGENTS.md" "$HOME/.pi/agent/AGENTS.md"
  fi
  run_step AGENTS.md link_path_resolved "$HARNESS_DIR/AGENTS.md" "$HOME/.agents/AGENTS.md"
  run_step CLAUDE.md link_path_resolved "$HARNESS_DIR/CLAUDE.md" "$HOME/.claude/CLAUDE.md"
  finish_steps 'Harness links'
}

provision_harness() {
  ensure_harness_checkout
  link_harness_configuration
  if [ -d "$BACKUP_DIR" ]; then
    printf 'Existing harness configuration was saved under %s\n' "$BACKUP_DIR"
  fi
}

upgrade_opencode() {
  opencode upgrade "$@" || fail "OpenCode migration failed; backup: $opencode_migration_backup. Check command -v opencode and opencode --version. Repair the existing installation before retrying; keep the backup until V2 works."
  hash -r 2>/dev/null || true
  # V1 can exit zero after an installation failure. Check the active command.
  opencode_version=$(opencode --version) || fail "OpenCode is unavailable after migration; backup: $opencode_migration_backup"
}

install_herdr() {
  if ! command -v herdr >/dev/null 2>&1; then
    case $PLATFORM in
      macos)
        info 'Installing Herdr with Homebrew'
        ensure_brew_formulas herdr
        ;;
      ubuntu|fedora|arch|omarchy)
        ensure_curl
        download_installer Herdr sh https://herdr.dev/install.sh
        ;;
    esac
    require_command herdr
  fi
}

install_herdr_app() {
  if ! command -v herdr-app >/dev/null 2>&1; then
    case $PLATFORM in
      macos)
        info 'Installing Herdr GUI with Homebrew'
        ensure_brew_casks herdr-app
        ;;
      ubuntu|fedora|arch|omarchy)
        ensure_curl
        download_installer 'Herdr GUI' sh https://releases.herdr.dev/app/install.sh
        ;;
    esac
    require_command herdr-app
  fi
}

install_claude() {
  if ! command -v claude >/dev/null 2>&1; then
    ensure_curl
    download_installer 'Claude Code' /bin/bash https://claude.ai/install.sh
  fi
}

install_opencode() {
  if ! command -v opencode >/dev/null 2>&1; then
    ensure_curl
    download_installer OpenCode /bin/bash https://opencode.ai/v2/install --no-modify-path
    require_command opencode
  fi
  opencode_version=$(opencode --version) || fail 'cannot read the installed OpenCode version'
  case $opencode_version in
    2.*|v2.*|opencode\ 2.*|opencode\ v2.*) ;;
    1.*|v1.*|opencode\ 1.*|opencode\ v1.*)
      opencode_upgrade_help=$(opencode upgrade --help 2>&1) || opencode_upgrade_help=''
      [ -n "$opencode_upgrade_help" ] || fail 'cannot inspect OpenCode upgrade options'
      create_backup_dir
      opencode_migration_backup=$(mktemp -d "$BACKUP_DIR/opencode-v1.XXXXXX")
      opencode_config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/opencode"
      if [ -d "$opencode_config_dir" ]; then
        cp -Rp "$opencode_config_dir/." "$opencode_migration_backup/config"
      fi
      # OPENCODE_CONFIG_DIR supplements global config in V1, rather than
      # replacing it. Preserve both roots when an override is configured.
      if [ -n "${OPENCODE_CONFIG_DIR:-}" ] && [ "$OPENCODE_CONFIG_DIR" != "$opencode_config_dir" ] && [ -d "$OPENCODE_CONFIG_DIR" ]; then
        cp -Rp "$OPENCODE_CONFIG_DIR/." "$opencode_migration_backup/config-override"
      fi
      opencode_preferences="${XDG_STATE_HOME:-$HOME/.local/state}/opencode/kv.json"
      if [ -f "$opencode_preferences" ]; then
        cp -p "$opencode_preferences" "$opencode_migration_backup/kv.json"
      fi
      printf '%s\n' "$opencode_version" >"$opencode_migration_backup/version.txt"
      printf 'OpenCode V1 migration backup: %s\n' "$opencode_migration_backup"
      info 'Migrating OpenCode V1 to V2 using its existing installation owner'
      # Older V1 releases need a regular upgrade before they can migrate.
      case $opencode_upgrade_help in
        *--major*) upgrade_opencode --major ;;
        *)
          info 'Updating OpenCode V1 to enable upgrade --major'
          upgrade_opencode
          case $opencode_version in
            1.*|v1.*|opencode\ 1.*|opencode\ v1.*)
              if ! opencode upgrade --help 2>&1 | grep -q -- '--major'; then
                fail "OpenCode $opencode_version still lacks upgrade --major; update it manually and rerun bootstrap; backup: $opencode_migration_backup"
              fi
              upgrade_opencode --major
              ;;
          esac
          ;;
      esac
      case $opencode_version in
        2.*|v2.*|opencode\ 2.*|opencode\ v2.*) ;;
        *) fail "OpenCode migration did not activate V2; backup: $opencode_migration_backup" ;;
      esac
      info 'OpenCode V2 installed; start opencode once to migrate terminal preferences and verify third-party plugins'
      ;;
    *) fail "unrecognized OpenCode version: $opencode_version" ;;
  esac
}

install_pi() {
  if ! command -v pi >/dev/null 2>&1; then
    ensure_curl
    download_installer Pi sh https://pi.dev/install.sh
    refresh_standard_paths
    require_command pi
  fi
}

install_codex() {
  if ! command -v codex >/dev/null 2>&1; then
    ensure_javascript_prerequisite
    info 'Installing Codex CLI'
    install_npm_global @openai/codex@latest
    reshim_mise_if_available
    finish_steps 'Codex prerequisites'
  fi
}

install_agents() {
  run_step herdr install_herdr
  run_step herdr-app install_herdr_app
  if [ "$PLATFORM" = omarchy ]; then
    info 'Keeping Omarchy coding-agent launchers'
    command -v codex >/dev/null 2>&1 || run_step codex omarchy-mise-install codex
  else
    for agent in claude opencode pi codex; do
      run_step "$agent" "install_$agent"
    done
  fi
}

agent_failed() {
  case " $failed_agents " in
    *" $1 "*) return 0 ;;
    *) return 1 ;;
  esac
}

ensure_revdiff_prerequisites() {
  ensure_curl
  case $PLATFORM in
    macos) ensure_brew_formulas jq ;;
    ubuntu) ensure_ubuntu_packages jq tar ;;
    fedora) ensure_fedora_packages jq tar ;;
    arch) ensure_arch_packages jq tar ;;
    omarchy) ensure_omarchy_packages jq tar ;;
  esac
}

install_revdiff() {
  if command -v revdiff >/dev/null 2>&1; then
    return
  fi

  ensure_revdiff_prerequisites
  if [ "$PLATFORM" = macos ]; then
    ensure_brew_formulas umputun/apps/revdiff
  else
    case $(uname -m) in
      x86_64|amd64) release_arch=amd64 ;;
      aarch64|arm64) release_arch=arm64 ;;
      *) fail "RevDiff does not publish a supported Linux archive for $(uname -m)" ;;
    esac
    install_github_release_archive RevDiff "$REVDIFF_REPOSITORY" revdiff_ "_linux_${release_arch}.tar.gz" revdiff
  fi

  refresh_standard_paths
  require_command revdiff
}

command_output_contains() {
  expected_text=$1
  shift
  "$@" 2>/dev/null | grep -Fq "$expected_text"
}

install_claude_revdiff_plugins() {
  if ! command_output_contains "$REVDIFF_REPOSITORY" claude plugin marketplace list --json; then
    info 'Adding the RevDiff marketplace to Claude Code'
    claude plugin marketplace add --scope user "$REVDIFF_REPOSITORY"
  fi

  for plugin_name in revdiff revdiff-planning; do
    plugin_id="$plugin_name@revdiff"
    if ! command_output_contains "$plugin_id" claude plugin list --json; then
      info "Installing $plugin_id for Claude Code"
      run_step "$plugin_id" claude plugin install --scope user --yes "$plugin_id"
    fi
  done
  finish_steps 'Claude plugins'
}

install_codex_revdiff_plugins() {
  if ! command_output_contains "$REVDIFF_REPOSITORY" codex plugin marketplace list --json; then
    info 'Adding the RevDiff marketplace to Codex'
    codex plugin marketplace add "$REVDIFF_REPOSITORY"
  fi

  for plugin_name in revdiff revdiff-planning; do
    plugin_id="$plugin_name@revdiff"
    if ! command_output_contains "$plugin_id" codex plugin list --json; then
      info "Installing $plugin_id for Codex"
      run_step "$plugin_id" codex plugin add "$plugin_id"
    fi
  done
  finish_steps 'Codex plugins'
}

install_pi_package() {
  package_label=$1
  package_name=$2
  package_source=$3
  if command_output_contains "$package_name" pi list; then
    return
  fi
  info "Installing $package_label for Pi"
  pi install "$package_source" || {
    package_status=$?
    hint "Check pi list for a partial $package_label install and verify access to the package source. Retry separately with: pi install $package_source"
    return "$package_status"
  }
}

install_pi_packages() {
  require_command pi
  if [ "${revdiff_status:-0}" = 0 ]; then
    run_step RevDiff install_pi_package RevDiff revdiff "$REVDIFF_URL"
  fi
  for package in pi-subagents pi-web-access pi-intercom pi-voice-stt; do
    run_step "$package" install_pi_package "$package" "$package" "npm:$package"
  done
  finish_steps 'Pi packages'
}

install_herdr_pi_integration() {
  herdr_pi_dir=${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}
  herdr_pi_extension="$herdr_pi_dir/extensions/herdr-agent-state.ts"
  if [ ! -d "$herdr_pi_dir/extensions" ] || [ -L "$herdr_pi_dir/extensions" ]; then
    fail 'Herdr Pi integration requires a real extensions directory'
  fi
  if [ -L "$herdr_pi_extension" ] || { [ -e "$herdr_pi_extension" ] && [ ! -f "$herdr_pi_extension" ]; }; then
    fail "conflicting Herdr Pi integration: $herdr_pi_extension"
  fi
  if [ -f "$herdr_pi_extension" ]; then
    return
  fi

  info 'Installing the Herdr integration for Pi'
  herdr integration install pi
  if [ ! -f "$herdr_pi_extension" ] || [ -L "$herdr_pi_extension" ]; then
    fail 'Herdr Pi integration file was not created as a regular file'
  fi
}

install_herdr_codex_integration() {
  require_command jq
  herdr_codex_inspection=$(herdr_codex_state) || fail 'cannot inspect Herdr Codex integration; Python 3.11+ is required'
  herdr_codex_status=$(printf '%s\n' "$herdr_codex_inspection" | jq -r .state)
  case $herdr_codex_status in
    complete) return ;;
    missing|partial) ;;
    conflict) fail "Herdr Codex integration conflict: $(printf '%s\n' "$herdr_codex_inspection" | jq -r .reason)" ;;
    *) fail 'unexpected Herdr Codex inspection result' ;;
  esac

  herdr_codex_home=$(printf '%s\n' "$herdr_codex_inspection" | jq -r .home)
  herdr_codex_backed_up=false
  for herdr_codex_file in herdr-agent-state.sh hooks.json config.toml; do
    if [ -f "$herdr_codex_home/$herdr_codex_file" ]; then
      backup_copy "$herdr_codex_home/$herdr_codex_file"
      herdr_codex_backed_up=true
    fi
  done
  mkdir -p "$herdr_codex_home"
  info 'Installing or repairing the Herdr integration for Codex'
  herdr_codex_result=0
  CODEX_HOME="$herdr_codex_home" herdr integration install codex || herdr_codex_result=$?
  if [ "$herdr_codex_result" = 0 ]; then
    if herdr_codex_after=$(CODEX_HOME="$herdr_codex_home" herdr_codex_state); then
      if [ "$(printf '%s\n' "$herdr_codex_after" | jq -r .state)" != complete ]; then
        warn "Herdr Codex integration validation failed: $(printf '%s\n' "$herdr_codex_after" | jq -r .reason)"
        herdr_codex_result=1
      fi
    else
      warn 'cannot validate Herdr Codex integration after installation'
      herdr_codex_result=1
    fi
  fi
  if [ "$herdr_codex_backed_up" = true ]; then
    printf 'Codex configuration backup: %s\n' "$BACKUP_DIR"
  fi
  if [ "$herdr_codex_result" != 0 ]; then
    warn "Herdr may have partially changed herdr-agent-state.sh, hooks.json, or config.toml in $herdr_codex_home; inspect them before retrying"
    return "$herdr_codex_result"
  fi
}

install_herdr_claude_integration() {
  require_command jq
  herdr_claude_inspection=$(herdr_claude_state) || fail 'cannot inspect Herdr Claude integration; Python 3.11+ is required'
  herdr_claude_status=$(printf '%s\n' "$herdr_claude_inspection" | jq -r .state)
  case $herdr_claude_status in
    complete) return ;;
    missing|partial) ;;
    conflict) fail "Herdr Claude integration conflict: $(printf '%s\n' "$herdr_claude_inspection" | jq -r .reason). Recovery: $DOTFILES_DIR/share/HERDR.md#claude-code" ;;
    *) fail 'unexpected Herdr Claude inspection result' ;;
  esac

  herdr_claude_home=$(printf '%s\n' "$herdr_claude_inspection" | jq -r .home)
  herdr_claude_backed_up=false
  for herdr_claude_file in hooks/herdr-agent-state.sh settings.json; do
    if [ -f "$herdr_claude_home/$herdr_claude_file" ]; then
      backup_copy "$herdr_claude_home/$herdr_claude_file"
      herdr_claude_backed_up=true
    fi
  done
  mkdir -p "$herdr_claude_home"
  info 'Installing or repairing the Herdr integration for Claude Code'
  herdr_claude_result=0
  CLAUDE_CONFIG_DIR="$herdr_claude_home" herdr integration install claude || herdr_claude_result=$?
  if [ "$herdr_claude_result" = 0 ]; then
    if herdr_claude_after=$(CLAUDE_CONFIG_DIR="$herdr_claude_home" herdr_claude_state); then
      if [ "$(printf '%s\n' "$herdr_claude_after" | jq -r .state)" != complete ]; then
        warn "Herdr Claude integration validation failed: $(printf '%s\n' "$herdr_claude_after" | jq -r .reason)"
        herdr_claude_result=1
      fi
    else
      warn 'cannot validate Herdr Claude integration after installation'
      herdr_claude_result=1
    fi
  fi
  if [ "$herdr_claude_backed_up" = true ]; then
    printf 'Claude configuration backup: %s\n' "$BACKUP_DIR"
  fi
  if [ "$herdr_claude_result" != 0 ]; then
    warn "Herdr may have partially changed hooks/herdr-agent-state.sh or settings.json in $herdr_claude_home; inspect them before retrying"
    return "$herdr_claude_result"
  fi
}

install_herdr_opencode_integration() {
  require_command jq
  herdr_opencode_inspection=$(herdr_opencode_state) || fail 'cannot inspect Herdr OpenCode integration; Python 3.11+ is required'
  herdr_opencode_status=$(printf '%s\n' "$herdr_opencode_inspection" | jq -r .state)
  case $herdr_opencode_status in
    complete) return ;;
    missing|partial) ;;
    conflict) fail "Herdr OpenCode integration conflict: $(printf '%s\n' "$herdr_opencode_inspection" | jq -r .reason)" ;;
    *) fail 'unexpected Herdr OpenCode inspection result' ;;
  esac

  herdr_opencode_home=$(printf '%s\n' "$herdr_opencode_inspection" | jq -r .home)
  herdr_opencode_state_home=$(printf '%s\n' "$herdr_opencode_inspection" | jq -r .state_home)
  herdr_opencode_backed_up=false
  for herdr_opencode_file in plugins/herdr-agent-state.js herdr-tui-session.js herdr-opencode/tui.js tui.jsonc cli.json; do
    if [ -f "$herdr_opencode_home/$herdr_opencode_file" ]; then
      backup_copy "$herdr_opencode_home/$herdr_opencode_file"
      herdr_opencode_backed_up=true
    fi
  done
  mkdir -p "$herdr_opencode_home"
  info 'Installing or repairing the Herdr integration for OpenCode'
  herdr_opencode_result=0
  (
    if [ "$herdr_opencode_home" = "$HOME/.config/opencode" ]; then
      herdr integration install opencode
    else
      # Herdr hardcodes HOME/.config/opencode. Its generated references are
      # relative, so an owned alias lets it merge the actual custom directory.
      herdr_opencode_native_home=$(mktemp -d "${TMPDIR:-/tmp}/herdr-opencode-home.XXXXXX") || exit 1
      trap 'rm -rf "$herdr_opencode_native_home"' EXIT
      trap 'exit 1' HUP INT TERM
      mkdir -p "$herdr_opencode_native_home/.config" &&
        ln -s "$herdr_opencode_home" "$herdr_opencode_native_home/.config/opencode" &&
        HOME="$herdr_opencode_native_home" XDG_STATE_HOME="$herdr_opencode_state_home" herdr integration install opencode
    fi
  ) || herdr_opencode_result=$?
  if [ "$herdr_opencode_result" = 0 ]; then
    if herdr_opencode_after=$(OPENCODE_CONFIG_DIR="$herdr_opencode_home" herdr_opencode_state); then
      if [ "$(printf '%s\n' "$herdr_opencode_after" | jq -r .state)" != complete ]; then
        warn "Herdr OpenCode integration validation failed: $(printf '%s\n' "$herdr_opencode_after" | jq -r .reason)"
        herdr_opencode_result=1
      fi
    else
      warn 'cannot validate Herdr OpenCode integration after installation'
      herdr_opencode_result=1
    fi
  fi
  if [ "$herdr_opencode_backed_up" = true ]; then
    printf 'OpenCode configuration backup: %s\n' "$BACKUP_DIR"
  fi
  if [ "$herdr_opencode_result" != 0 ]; then
    warn "Herdr may have partially changed its OpenCode plugins, tui.jsonc, or cli.json in $herdr_opencode_home; inspect them before retrying"
    return "$herdr_opencode_result"
  fi
}

install_herdr_copilot_integration() {
  require_command jq
  herdr_copilot_inspection=$(herdr_copilot_state) || fail 'cannot inspect Herdr Copilot integration; Python 3.11+ is required'
  herdr_copilot_status=$(printf '%s\n' "$herdr_copilot_inspection" | jq -r .state)
  case $herdr_copilot_status in
    complete) return ;;
    missing|partial) ;;
    conflict) fail "Herdr Copilot integration conflict: $(printf '%s\n' "$herdr_copilot_inspection" | jq -r .reason)" ;;
    *) fail 'unexpected Herdr Copilot inspection result' ;;
  esac

  herdr_copilot_home=$(printf '%s\n' "$herdr_copilot_inspection" | jq -r .home)
  herdr_copilot_backed_up=false
  for herdr_copilot_file in hooks/herdr-agent-state.sh settings.json; do
    if [ -f "$herdr_copilot_home/$herdr_copilot_file" ]; then
      backup_copy "$herdr_copilot_home/$herdr_copilot_file"
      herdr_copilot_backed_up=true
    fi
  done
  if [ ! -d "$herdr_copilot_home" ]; then
    mkdir -p "$(dirname -- "$herdr_copilot_home")"
    mkdir -m 700 "$herdr_copilot_home"
  fi
  info 'Installing or repairing the Herdr integration for GitHub Copilot CLI'
  herdr_copilot_result=0
  COPILOT_HOME="$herdr_copilot_home" herdr integration install copilot || herdr_copilot_result=$?
  if [ "$herdr_copilot_result" = 0 ]; then
    if herdr_copilot_after=$(COPILOT_HOME="$herdr_copilot_home" herdr_copilot_state); then
      if [ "$(printf '%s\n' "$herdr_copilot_after" | jq -r .state)" != complete ]; then
        warn "Herdr Copilot integration validation failed: $(printf '%s\n' "$herdr_copilot_after" | jq -r .reason)"
        herdr_copilot_result=1
      fi
    else
      warn 'cannot validate Herdr Copilot integration after installation'
      herdr_copilot_result=1
    fi
  fi
  if [ "$herdr_copilot_backed_up" = true ]; then
    printf 'Copilot configuration backup: %s\n' "$BACKUP_DIR"
  fi
  if [ "$herdr_copilot_result" != 0 ]; then
    warn "Herdr may have partially changed hooks/herdr-agent-state.sh or settings.json in $herdr_copilot_home; inspect them before retrying"
    return "$herdr_copilot_result"
  fi
}

opencode_revdiff_is_installed() {
  opencode_version=$(opencode --version) || return 1
  case $opencode_version in
    2.*|v2.*|opencode\ 2.*|opencode\ v2.*)
      opencode_config_dir="${OPENCODE_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/opencode}"
      # V2 discovers this CLI-only plugin automatically; no config entry or
      # V1 command/tool files are installed by RevDiff's version-aware setup.
      for relative_path in tui.ts claims.ts launcher.ts package.json scripts/launch-revdiff.sh scripts/agentdeck-window.sh; do
        [ -f "$opencode_config_dir/plugins/revdiff/$relative_path" ] || return 1
      done
      return 0
      ;;
    1.*|v1.*|opencode\ 1.*|opencode\ v1.*) ;;
    *) return 1 ;;
  esac
  opencode_config_dir="$HOME/.config/opencode"
  for relative_path in \
    commands/revdiff.md \
    tools/revdiff.ts \
    tools/launch-revdiff.sh \
    plugins/revdiff-plan-review.ts \
    plugins/launch-plan-review.sh; do
    [ -f "$opencode_config_dir/$relative_path" ] || return 1
  done

  grep -Fq './plugins/revdiff-plan-review.ts' "$opencode_config_dir/opencode.json" 2>/dev/null ||
    grep -Fq './plugins/revdiff-plan-review.ts' "$opencode_config_dir/opencode.jsonc" 2>/dev/null
}

install_opencode_revdiff_integration() {
  if opencode_revdiff_is_installed; then
    return
  fi

  temp_dir=$(mktemp -d "${TMPDIR:-/tmp}/revdiff-plugin.XXXXXX")
  info 'Installing the RevDiff integration for OpenCode'
  if git clone --depth 1 "$REVDIFF_URL.git" "$temp_dir/revdiff" &&
    bash "$temp_dir/revdiff/plugins/opencode/setup.sh" &&
    opencode_revdiff_is_installed; then
    rm -rf "$temp_dir"
  else
    status=$?
    rm -rf "$temp_dir"
    fail "OpenCode RevDiff integration failed with status $status"
  fi
}

install_revdiff_integrations() {
  if [ "$revdiff_status" = 0 ]; then
    run_step 'RevDiff plugins' install_revdiff_plugins
  fi
  if ! agent_failed pi; then
    run_step 'Pi packages' install_pi_packages
  fi
  finish_steps 'Agent plugins'
}

install_revdiff_plugins() {
  ensure_revdiff_prerequisites
  ensure_git
  for agent in claude codex opencode; do
    if agent_failed "$agent"; then continue; fi
    if ! command -v "$agent" >/dev/null 2>&1; then
      run_step "$agent" require_command "$agent"
    elif [ "$agent" = opencode ]; then
      run_step opencode install_opencode_revdiff_integration
    else
      run_step "$agent" "install_${agent}_revdiff_plugins"
    fi
  done
  finish_steps 'RevDiff integrations'
}

install_herdr_integrations() {
  for herdr_agent in pi codex claude opencode copilot; do
    if agent_failed "$herdr_agent"; then continue; fi
    if [ "$herdr_agent" = pi ] && [ "$harness_status" != 0 ]; then continue; fi
    run_step "$herdr_agent" "install_herdr_${herdr_agent}_integration"
  done
  finish_steps 'Herdr integration setup'
}

main() {
  case ${1:-} in
    -h|--help) usage; exit 0 ;;
    '') ;;
    *) fail "unknown option: $1" ;;
  esac

  bootstrap_init
  install_agents
  # Only agent names are recorded so far. Don't run integrations against a
  # failed or partially migrated installation, even if its binary still exists.
  failed_agents=$FAILED_STEPS
  run_step RevDiff install_revdiff
  revdiff_status=$STEP_STATUS
  run_step 'Agent plugins' install_revdiff_integrations
  run_step harness provision_harness
  harness_status=$STEP_STATUS
  if ! agent_failed herdr; then
    run_step 'Herdr integrations' install_herdr_integrations
  fi
  finish_steps 'Coding agents'
}

main "$@"
