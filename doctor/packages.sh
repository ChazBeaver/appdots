#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
# appdots/doctor/packages.sh
# 1. Every requirement of this machine's selected groups is present
#    (packages/groups.txt, packages/names.tsv). Works on any platform.
# 2. Where a package manager is supported, report top-level packages that no
#    group, Omarchy manifest, or sibling repo declares.
#
# Filters (linux):
#   - Omarchy base and hardware/optional manifests (/usr/share/omarchy/install/,
#     or the older ~/.local/share/omarchy location on pre-package installs)
#   - Hard-coded arch-base essentials (kernel, firmware, microcode, bootloader, etc.)
#   - Sibling repo: hyprdots's declared packages, IF hyprdots exists on this machine
#
# Sibling repo discovery is via the shared env file (~/.dotfiles-env.sh) which
# both repos write to. On a mac (no hyprdots), or a fresh box where hyprdots
# isn't checked out yet, the sibling filter is silently skipped.

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-${(%):-%N}}")" &>/dev/null && pwd)"
APPDOTS_DIR="$(cd -- "$SCRIPT_DIR/.." &>/dev/null && pwd)"
ENV_FILE="${APPDOTS_ENV_FILE:-$HOME/.dotfiles-env.sh}"

# shellcheck source=../lib/log.sh
source "$APPDOTS_DIR/lib/log.sh"
# shellcheck source=../lib/detect.sh
source "$APPDOTS_DIR/lib/detect.sh"
# shellcheck source=../lib/selection.sh
source "$APPDOTS_DIR/lib/selection.sh"
# shellcheck source=../lib/requirements.sh
source "$APPDOTS_DIR/lib/requirements.sh"

OS="$(detect_os)"
BACKEND="$(detect_package_backend)"

# Hardcoded essentials installed by pacstrap or required for any working
# Arch-based system. These don't appear in Omarchy's manifest because Omarchy
# starts from an already-bootstrapped Arch base.
ARCH_ESSENTIALS=(
  base base-devel
  linux linux-firmware
  amd-ucode intel-ucode
  efibootmgr btrfs-progs
  limine limine-mkinitcpio-hook limine-snapper-sync
  snapper
  zram-generator
  pipewire pipewire-alsa pipewire-pulse pipewire-jack
  gst-plugin-pipewire libpulse
  sof-firmware
  webkit2gtk webkit2gtk-4.1
  crypto++
  git
  omarchy
  omarchy-keyring
)

extract_packages_from_script() {
  local script="$1"
  [ -f "$script" ] || return 0
  awk '
    /^PACMAN_PKGS=\(/ { in_list = 1; next }
    /^AUR_PKGS=\(/    { in_list = 1; next }
    /^\)/             { in_list = 0; next }
    in_list {
      sub(/#.*/, "")
      gsub(/[[:space:]]/, "")
      if (length($0) > 0) print $0
    }
  ' "$script" | sort -u
}

# Read the Omarchy manifest: one package per line, # comments, blank lines.
# Strip whitespace per-line (NOT all whitespace globally — that would collapse
# the file into one mega-string).
extract_omarchy_base() {
  local file="$1"
  [ -f "$file" ] || return 0
  awk '
    {
      gsub(/\r$/, "")          # strip CR if present (CRLF tolerance)
      sub(/#.*/, "")           # strip inline comments
      gsub(/^[[:space:]]+|[[:space:]]+$/, "")  # trim outer whitespace
      if (length($0) > 0) print $0
    }
  ' "$file" | sort -u
}

resolve_sibling_dir() {
  if [ -r "$ENV_FILE" ]; then
    # shellcheck disable=SC1090
    source "$ENV_FILE" 2>/dev/null || true
  fi
  if [ -n "${HYPR_DOTS_DIR:-}" ] && [ -d "$HYPR_DOTS_DIR" ]; then
    echo "$HYPR_DOTS_DIR"
  fi
}

echo
log_info "Package drift check ($OS, backend: $BACKEND)"
echo

applied_lines="$(selection_groups)" || exit 1
applied="$(printf '%s' "$applied_lines" | tr '\n' ' ')"
log_info "Selected groups: $applied"
drift=0
# shellcheck disable=SC2086
if ! (IFS=' '; requirements_report $applied); then
  case "$BACKEND" in
    pacman|apt|brew) log_info "Fix: ./install.sh reinstall   (installs what the selected groups are missing). Items marked 'install it by hand' need that. Edit packages/groups.txt if one is no longer wanted." ;;
    *) log_info "Fix: install the missing programs with this system's package manager, then rerun ./doctor.sh" ;;
  esac
  echo
  drift=1
fi

if [ "$BACKEND" = brew ]; then
  declared_formulae="$(declared_packages formula | sort -u)"
  declared_casks="$(declared_packages cask | sort -u)"
  leaf_formulae="$(brew leaves 2>/dev/null | sort -u)"
  installed_casks="$(brew list --cask 2>/dev/null | sort -u)"

  extra_f="$(comm -23 <(echo "$leaf_formulae") <(echo "$declared_formulae"))"
  extra_c="$(comm -23 <(echo "$installed_casks") <(echo "$declared_casks"))"

  [ -n "$extra_f" ]   && { log_warn "Formulae installed but not declared:";     echo "$extra_f"   | sed 's/^/  + /'; echo; drift=1; }
  [ -n "$extra_c" ]   && { log_warn "Casks installed but not declared:";        echo "$extra_c"   | sed 's/^/  + /'; echo; drift=1; }

  [ "$drift" -eq 0 ] && log_ok "Package set matches declarations."
  exit "$drift"
fi

if [ "$BACKEND" != pacman ]; then
  [ "$drift" -eq 0 ] && log_ok "Every requirement of the selected groups is present."
  exit "$drift"
fi

# ---- pacman: undeclared top-level packages ----

appdots_declared="$( { declared_packages pacman; declared_packages aur; } | sort -u)"

# Omarchy moved from a git checkout under ~/.local/share to a system package
# under /usr/share; accept whichever manifest exists.
omarchy_base_file=""
for candidate in \
  "${OMARCHY_PATH:-/usr/share/omarchy}/install/omarchy-base.packages" \
  "$HOME/.local/share/omarchy/install/omarchy-base.packages"; do
  if [ -f "$candidate" ]; then
    omarchy_base_file="$candidate"
    break
  fi
done
if [ -n "$omarchy_base_file" ]; then
  log_info "Omarchy manifest: $omarchy_base_file (filtering its packages)"
else
  log_warn "No Omarchy base manifest found — drift report won't filter Omarchy's packages"
fi
omarchy_base="$(
  extract_omarchy_base "$omarchy_base_file"
  if [ -n "$omarchy_base_file" ]; then
    extract_omarchy_base "$(dirname "$omarchy_base_file")/omarchy-other.packages"
  fi
)"

# Omarchy manages Omarchy things: everything in its own package repository,
# and what an earlier Omarchy installed that its current lists no longer name
# (packages/linux/omarchy-shipped.txt), counts as known here.
omarchy_owned="$(
  pacman -Slq omarchy 2>/dev/null || true
  extract_omarchy_base "$APPDOTS_DIR/packages/linux/omarchy-shipped.txt"
)"

arch_essentials="$(printf '%s\n' "${ARCH_ESSENTIALS[@]}" | sort -u)"

sibling_dir="$(resolve_sibling_dir)"
sibling_declared=""
if [ -n "$sibling_dir" ]; then
  sibling_declared="$(
    if [ -f "$sibling_dir/packages/linux/pacman.txt" ] || [ -f "$sibling_dir/packages/linux/aur.txt" ]; then
      extract_omarchy_base "$sibling_dir/packages/linux/pacman.txt"
      extract_omarchy_base "$sibling_dir/packages/linux/aur.txt"
    else
      # Compatibility with older checkouts that declared Bash arrays.
      extract_packages_from_script "$sibling_dir/packages/linux/core.sh"
    fi
    # Packages hyprdots installs on every profile (its Linux monospace font).
    extract_omarchy_base "$sibling_dir/packages/linux/required.txt"
    if [ -f "$sibling_dir/config/plugin-requirements.json" ]; then
      jq -r '.plugins[] | .packages[]? | .name' "$sibling_dir/config/plugin-requirements.json"
    fi
  )"
  log_info "Sibling repo: $sibling_dir (filtering package and plugin declarations)"
else
  log_info "No sibling repo (hyprdots) on this machine — drift report won't filter its packages"
fi

# Presence includes dependencies and packages required by other packages.
# Keep the narrower top-level set only for detecting undeclared additions.
explicit_leaves="$(pacman -Qqett 2>/dev/null | sort -u)"

known="$(printf '%s\n%s\n%s\n%s\n%s\n' \
  "$appdots_declared" "$omarchy_base" "$omarchy_owned" "$arch_essentials" "$sibling_declared" \
  | sort -u | grep -v '^$')"

extra="$(comm -23 <(echo "$explicit_leaves") <(echo "$known"))"

if [ -n "$extra" ]; then
  log_warn "Installed but not declared anywhere known to appdots:"
  echo "$extra" | sed 's/^/  + /'
  log_info "Add it to a group in packages/groups.txt, or remove the package."
  echo
  drift=1
fi

[ "$drift" -eq 0 ] && log_ok "Package set matches declarations."
exit "$drift"
