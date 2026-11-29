#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
source "$REPO_DIR/lib/log.sh"
source "$REPO_DIR/lib/detect.sh"
export APP_DOTS_DIR="$REPO_DIR" DOTFILES_NONINTERACTIVE=1
source "$REPO_DIR/lib/selection.sh"
source "$REPO_DIR/lib/requirements.sh"
os="$(detect_os)"

# Combine the caller's request with this machine's recorded selection. Unknown
# names stop here with status 2, before anything is changed.
resolve_request() {
  selection_merge "${DOTFILES_INSTALL_PROFILE:-}" "${DOTFILES_INSTALL_WITH:-}" "${DOTFILES_INSTALL_WITHOUT:-}"
  selection_validate "$SEL_PROFILE" "$SEL_WITH" "$SEL_WITHOUT" || exit 2
  selection_groups >/dev/null 2>&1 || { log_err 'The request selects no groups.'; exit 2; }
  case "${DOTFILES_INSTALL_PACKAGES:-}" in ''|install|check) ;; *) log_err 'Package mode must be install or check.'; exit 2 ;; esac
}

case "${1:-}" in
  list)
    selection_list
    # Every package any group declares for this machine's package manager, so
    # sibling repositories can detect double ownership without parsing our files.
    printf 'packages\t%s\t%s\n' "$(detect_package_backend)" \
      "$( { declared_packages pacman; declared_packages aur; declared_packages apt; declared_packages formula; declared_packages cask; } | sort -u | tr '\n' ' ' | sed 's/ $//')"
    ;;
  preflight)
    resolve_request
    [[ "$(id -u)" != 0 ]] || { log_err 'Run as the target user, not root.'; exit 4; }
    [[ "$os" == linux || "$os" == macos ]] || { log_err 'Supported platforms: Linux and macOS.'; exit 4; }
    [[ -w "$HOME" ]] || { log_err 'The user home directory is not writable.'; exit 4; }
    backend="$(detect_package_backend)" mode="$(package_mode)"
    log_info "Profile: $SEL_PROFILE; groups: $(selection_groups | tr '\n' ' '); packages: $mode (backend: $backend)"
    if [[ "$mode" == check ]]; then
      # Report-only platforms and explicit check runs link configs without
      # privileges, package changes, or system scripts.
      for command_name in git python3; do
        command -v "$command_name" >/dev/null || { log_err "Missing prerequisite: $command_name"; exit 4; }
      done
      log_ok 'Check-mode prerequisites are ready; no packages will be installed.'
      exit 0
    fi
    [[ "$backend" == pacman || "$backend" == apt || "$backend" == brew ]] || {
      log_err "No supported package manager here. Use --packages check to link configs and list missing programs."; exit 4;
    }
    for command_name in git sudo python3; do
      command -v "$command_name" >/dev/null || { log_err "Missing prerequisite: $command_name"; exit 4; }
    done
    # The package check must see the requested selection, which is not recorded yet.
    APPDOTS_SELECTION_PENDING=1 APPDOTS_PENDING_PROFILE="$SEL_PROFILE" \
      APPDOTS_PENDING_WITH="$SEL_WITH" APPDOTS_PENDING_WITHOUT="$SEL_WITHOUT" \
      bash "$(package_script "$REPO_DIR")" --check
    account_user="$(id -un)"
    if [[ "$os" == linux ]]; then
      current_shell="$(getent passwd "$account_user" | cut -d: -f7)"
      [[ -n "$current_shell" ]] || { log_err 'Cannot determine the account shell.'; exit 4; }
      zsh_path="$(command -v zsh || printf /usr/bin/zsh)"
      if [[ "$current_shell" != "$zsh_path" ]]; then
        sudo -n -l -- "$(command -v chsh)" -s "$zsh_path" "$account_user" >/dev/null || { log_err 'Authorize the login-shell change before installation.'; exit 4; }
      fi
      if ! grep -Fxq "$zsh_path" /etc/shells; then
        sudo -n -l -- "$(command -v tee)" -a /etc/shells >/dev/null || { log_err 'Authorize registration of zsh in /etc/shells before installation.'; exit 4; }
      fi
    else
      current_shell="$(dscl . -read "/Users/$account_user" UserShell | awk '{print $2}')"
      [[ "$current_shell" == */zsh ]] || { log_err 'Set zsh as the login shell before unattended macOS installation.'; exit 4; }
    fi
    log_ok 'Unattended installation prerequisites are ready.'
    ;;
  mode) package_mode ;;  # install or check, for the manual run's sudo decision
  record)
    # Used by a manual ./install.sh run, which then runs the install steps in the terminal.
    resolve_request
    selection_write "$SEL_PROFILE" "$SEL_WITH" "$SEL_WITHOUT"
    log_info "Installing profile $SEL_PROFILE; groups: $(selection_groups | tr '\n' ' ')" ;;
  install)
    resolve_request
    selection_write "$SEL_PROFILE" "$SEL_WITH" "$SEL_WITHOUT"
    exec "$REPO_DIR/scripts/install-steps.sh" ;;
  verify) exec "$REPO_DIR/doctor.sh" ;;
  *) log_err 'Expected list, mode, preflight, record, install, or verify.'; exit 2 ;;
esac
