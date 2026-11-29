#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
# appdots/packages/linux/core.sh
# Arch/Omarchy install mechanics. The package lists are data, not code:
#   packages/groups.txt   which applications belong to which group
#   packages/names.tsv    package names that differ from the application name
# Only requirements of this machine's selected groups that are not already
# present are installed. Environment-specific desktop packages live in hyprdots.

repo_dir="${APP_DOTS_DIR:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)}"
source "$repo_dir/lib/log.sh"
source "$repo_dir/lib/detect.sh"
source "$repo_dir/lib/selection.sh"
source "$repo_dir/lib/requirements.sh"

# Resolve into variables first so a failure stops here instead of looking
# like "nothing to install".
group_lines="$(selection_groups)" || exit 2
selected_groups=()
while IFS= read -r selected_group; do
  selected_groups+=("$selected_group")
done <<< "$group_lines"

pacman_lines="$(packages_to_install pacman "${selected_groups[@]}")" || { log_err 'Could not resolve the package lists.'; exit 1; }
aur_lines="$(packages_to_install aur "${selected_groups[@]}")" || { log_err 'Could not resolve the package lists.'; exit 1; }
PACMAN_PKGS=()
while IFS= read -r package_name; do
  [[ -z "$package_name" ]] || PACMAN_PKGS+=("$package_name")
done <<< "$pacman_lines"
AUR_PKGS=()
while IFS= read -r package_name; do
  [[ -z "$package_name" ]] || AUR_PKGS+=("$package_name")
done <<< "$aur_lines"

failures=()

case "${1:-}" in
  --check) check_only=true ;;
  '') check_only=false ;;
  *) printf 'Usage: %s [--check]\n' "$0" >&2; exit 2 ;;
esac
[[ $# -le 1 ]] || exit 2

if [[ "${DOTFILES_NONINTERACTIVE:-0}" == 1 || "$check_only" == true ]]; then
  source "$repo_dir/lib/unattended.sh"
  command -v pacman >/dev/null || { log_err 'Arch Linux with pacman is required.'; exit 4; }
  unattended_linux_ready
  if (( ${#PACMAN_PKGS[@]} )); then
    sudo -n -l -- "$(command -v pacman)" -S --needed --noconfirm -- "${PACMAN_PKGS[@]}" >/dev/null || {
      log_err 'Authorize unattended pacman installation before running this installer.'; exit 4;
    }
  fi
  if (( ${#AUR_PKGS[@]} )); then
    command -v yay >/dev/null || { log_err 'Install yay before unattended installation.'; exit 4; }
  fi
  [[ "$check_only" != true ]] || exit 0
  # Use the existing sync databases. Never refresh them without a full upgrade.
  if (( ${#PACMAN_PKGS[@]} )); then
    sudo -n pacman -S --needed --noconfirm -- "${PACMAN_PKGS[@]}"
  fi
  if (( ${#AUR_PKGS[@]} )); then
    yay -S --needed --noconfirm --sudoflags=-n --nosudoloop -- "${AUR_PKGS[@]}"
  fi
  hash -r
  requirements_report "${selected_groups[@]}" || { log_err 'Requirements are still missing after installation.'; exit 1; }
  exit 0
fi

is_installed() {
  pacman -Q "$1" >/dev/null 2>&1
}

install_yay() {
  if command -v yay >/dev/null 2>&1; then
    return
  fi
  echo "==> Installing yay (AUR helper)"
  sudo pacman -S --needed --noconfirm git base-devel
  local tmp_dir
  tmp_dir=$(mktemp -d)
  git clone https://aur.archlinux.org/yay.git "$tmp_dir/yay"
  pushd "$tmp_dir/yay" >/dev/null
  makepkg -si --noconfirm
  popd >/dev/null
  rm -rf "$tmp_dir"
}

echo "==> Updating the system before installing packages"
if [[ -d /usr/share/omarchy ]]; then
  if ! command -v omarchy >/dev/null 2>&1; then
    echo "Omarchy is present but its update command is unavailable" >&2
    exit 1
  fi
  omarchy update -y
  # Do not install further packages into a system awaiting a required reboot.
  kernel_seen=false
  current_kernel_found=false
  running_kernel="$(uname -r)"
  for kernel_image in /usr/lib/modules/*/vmlinuz; do
    [[ -f "$kernel_image" ]] || continue
    pacman -Qo "$kernel_image" >/dev/null 2>&1 || continue
    kernel_seen=true
    [[ "$(basename "$(dirname "$kernel_image")")" != "$running_kernel" ]] || current_kernel_found=true
  done
  if [[ -f "$HOME/.local/state/omarchy/reboot-required" ]] ||
     [[ "$kernel_seen" == true && "$current_kernel_found" == false ]]; then
    echo "A reboot is required before installing Appdots packages. Reboot and rerun bootstrap." >&2
    exit 1
  fi
else
  sudo pacman -Syu --noconfirm
fi

echo "==> Installing PACMAN packages"
(( ${#PACMAN_PKGS[@]} )) || echo "  ✓ Nothing to install"
for pkg in ${PACMAN_PKGS[@]+"${PACMAN_PKGS[@]}"}; do
  if is_installed "$pkg"; then
    echo "  ✓ Already installed: $pkg"
  else
    echo "  + Installing: $pkg"
    if ! sudo pacman -S --needed --noconfirm "$pkg"; then
      echo "  ✗ Failed: $pkg"
      failures+=("$pkg")
    fi
  fi
done

if (( ${#AUR_PKGS[@]} )); then
  echo
  echo "==> Ensuring AUR helper (yay)"
  install_yay

  echo
  echo "==> Installing AUR packages"
  for pkg in "${AUR_PKGS[@]}"; do
    if is_installed "$pkg"; then
      echo "  ✓ Already installed: $pkg"
    else
      echo "  + Installing (AUR): $pkg"
      if ! yay -S --needed --noconfirm "$pkg"; then
        echo "  ✗ Failed: $pkg"
        failures+=("$pkg")
      fi
    fi
  done
fi

echo
if (( ${#failures[@]} )); then
  printf 'Package installation failed: %s\n' "${failures[*]}" >&2
  exit 1
fi
echo "🎉 Linux packages done."
