#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
# appdots/packages/linux/apt.sh
# Debian, Ubuntu, and Raspberry Pi OS install mechanics. The package lists are
# data, not code:
#   packages/groups.txt   which applications belong to which group
#   packages/names.tsv    apt names that differ from the application name
# Only requirements of this machine's selected groups that are not already
# present are installed. An application marked "manual" in the apt column has
# no apt package; it is reported, and ./doctor.sh keeps reporting it until it
# is installed by hand.

repo_dir="${APP_DOTS_DIR:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)}"
source "$repo_dir/lib/log.sh"
source "$repo_dir/lib/detect.sh"
source "$repo_dir/lib/selection.sh"
source "$repo_dir/lib/requirements.sh"

case "${1:-}" in
  --check) check_only=true ;;
  '') check_only=false ;;
  *) printf 'Usage: %s [--check]\n' "$0" >&2; exit 2 ;;
esac
[[ $# -le 1 ]] || exit 2

# Debian names two commands differently (batcat, fdfind). Link the usual names
# into ~/.local/bin, which the managed shell puts on PATH, before deciding what
# is missing and again after installing.
link_debian_names() {
  local pair real name
  mkdir -p "$HOME/.local/bin"
  for pair in batcat:bat fdfind:fd; do
    real="${pair%%:*}" name="${pair##*:}"
    if ! command -v "$name" >/dev/null 2>&1 && command -v "$real" >/dev/null 2>&1; then
      ln -s "$(command -v "$real")" "$HOME/.local/bin/$name"
      log_link "$(command -v "$real") → $HOME/.local/bin/$name"
    fi
  done
}
case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) export PATH="$HOME/.local/bin:$PATH" ;; esac

group_lines="$(selection_groups)" || exit 2
selected_groups=()
while IFS= read -r selected_group; do
  selected_groups+=("$selected_group")
done <<< "$group_lines"

command -v apt-get >/dev/null || { log_err 'apt-get is required.'; exit 4; }
unattended=false
[[ "${DOTFILES_NONINTERACTIVE:-0}" != 1 && "$check_only" != true ]] || unattended=true
if [[ "$unattended" == true ]]; then
  # Never prompt: privileges must already be available without a password.
  sudo -n true </dev/null || { log_err 'Unattended apt installation requires non-interactive sudo authorization.'; exit 4; }
  [[ "$check_only" != true ]] || exit 0
  sudo_command=(sudo -n)
else
  sudo_command=(sudo)
fi

[[ "$check_only" == true ]] || link_debian_names
package_lines="$(packages_to_install apt "${selected_groups[@]}")" || { log_err 'Could not resolve the package lists.'; exit 1; }
APT_PKGS=()
while IFS= read -r package_name; do
  [[ -z "$package_name" ]] || APT_PKGS+=("$package_name")
done <<< "$package_lines"

failures=()
if (( ${#APT_PKGS[@]} )); then
  echo "==> Refreshing the apt package index"
  "${sudo_command[@]}" env DEBIAN_FRONTEND=noninteractive apt-get update
  echo "==> Installing apt packages"
  # One at a time, so a name this release does not carry cannot block the rest.
  for pkg in "${APT_PKGS[@]}"; do
    echo "  + Installing: $pkg"
    if ! "${sudo_command[@]}" env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends -- "$pkg"; then
      echo "  ✗ Failed: $pkg"
      failures+=("$pkg")
    fi
  done
else
  echo "==> Nothing to install with apt"
fi
hash -r
link_debian_names

echo
if (( ${#failures[@]} )); then
  printf 'Package installation failed: %s\n' "${failures[*]}" >&2
  exit 1
fi
if ! requirements_report "${selected_groups[@]}"; then
  log_warn 'apt does not carry the items above; install them by hand, then run ./doctor.sh.'
  # Missing hand-installed programs do not undo what was installed; doctor is the gate.
fi
echo "🎉 apt packages done."
