#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
# appdots/packages/macos/core.sh
# Homebrew install mechanics. The package lists are data, not code:
#   packages/groups.txt   which applications belong to which group
#   packages/names.tsv    formula/cask names that differ from the application name
# Only requirements of this machine's selected groups that are not already
# present are installed. Written for the system Bash 3.2.

repo_dir="${APP_DOTS_DIR:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)}"
source "$repo_dir/lib/log.sh"
source "$repo_dir/lib/detect.sh"
source "$repo_dir/lib/selection.sh"
source "$repo_dir/lib/requirements.sh"

group_lines="$(selection_groups)" || exit 2
selected_groups="$(printf '%s' "$group_lines" | tr '\n' ' ')"

# Resolve into variables first so a failure stops here instead of looking
# like "nothing to install".
load_package_lists() {
  local old_ifs="$IFS" name formula_lines cask_lines
  BREW_FORMULAE=()
  BREW_CASKS=()
  IFS=' '
  # shellcheck disable=SC2086
  set -- $selected_groups
  IFS="$old_ifs"
  formula_lines="$(packages_to_install formula "$@")" || { log_err 'Could not resolve the package lists.'; exit 1; }
  cask_lines="$(packages_to_install cask "$@")" || { log_err 'Could not resolve the package lists.'; exit 1; }
  while IFS= read -r name; do
    [[ -z "$name" ]] || BREW_FORMULAE+=("$name")
  done <<EOF_FORMULAE
$formula_lines
EOF_FORMULAE
  while IFS= read -r name; do
    [[ -z "$name" ]] || BREW_CASKS+=("$name")
  done <<EOF_CASKS
$cask_lines
EOF_CASKS
}

failures=()

case "${1:-}" in
  --check) check_only=true ;;
  '') check_only=false ;;
  *) printf 'Usage: %s [--check]\n' "$0" >&2; exit 2 ;;
esac
[[ $# -le 1 ]] || exit 2
if [[ "${DOTFILES_NONINTERACTIVE:-0}" == 1 || "$check_only" == true ]]; then
  command -v brew >/dev/null || { log_err 'Install Homebrew before unattended installation.'; exit 4; }
  # Cask installers can need privileges; test from the detached installer context.
  sudo -n true </dev/null || { log_err 'Unattended Homebrew casks require non-interactive sudo authorization.'; exit 4; }
  export NONINTERACTIVE=1 HOMEBREW_NO_AUTO_UPDATE=1
fi
[[ "$check_only" != true ]] || exit 0

install_homebrew() {
  if command -v brew >/dev/null 2>&1; then
    return
  fi
  echo "==> Installing Homebrew"
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

  # Add brew to PATH for this session (Apple Silicon vs Intel)
  if [[ -x /opt/homebrew/bin/brew ]]; then
    eval "$(/opt/homebrew/bin/brew shellenv)"
  elif [[ -x /usr/local/bin/brew ]]; then
    eval "$(/usr/local/bin/brew shellenv)"
  fi
}

is_formula_installed() {
  brew list --formula "$1" >/dev/null 2>&1
}

is_cask_installed() {
  brew list --cask "$1" >/dev/null 2>&1
}

echo "==> Ensuring Homebrew"
install_homebrew

echo
echo "==> Updating Homebrew"
brew update

# Resolve the lists only now: presence checks need a working Homebrew.
load_package_lists

echo
echo "==> Installing Brew formulae"
for pkg in ${BREW_FORMULAE[@]+"${BREW_FORMULAE[@]}"}; do
  if is_formula_installed "$pkg"; then
    echo "  ✓ Already installed: $pkg"
  else
    echo "  + Installing: $pkg"
    if ! brew install "$pkg"; then
      echo "  ✗ Failed: $pkg"
      failures+=("$pkg")
    fi
  fi
done

echo
echo "==> Installing Brew casks"
for pkg in ${BREW_CASKS[@]+"${BREW_CASKS[@]}"}; do
  if is_cask_installed "$pkg"; then
    echo "  ✓ Already installed: $pkg"
  else
    echo "  + Installing (cask): $pkg"
    if ! brew install --cask "$pkg"; then
      echo "  ✗ Failed: $pkg"
      failures+=("$pkg")
    fi
  fi
done

echo
if (( ${#failures[@]} )); then
  printf 'Package installation failed: %s\n' "${failures[*]}" >&2
  exit 1
fi
echo "🎉 macOS packages done."
