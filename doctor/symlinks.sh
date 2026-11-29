#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
# appdots/doctor/symlinks.sh
# Verify every symlink sync.sh would create for the selected groups exists and
# points correctly, and that no link remains for a group that is not selected.
# Read-only. Distinguishes:
#   - DRIFT (error)   : user symlink missing, wrong target, or replaced by a real file
#   - EXTERNAL (info) : user symlink correctly points at the repo source, but the
#                       repo source itself is a symlink to a missing external path
#                       (e.g. /usr/share/aether/shaders/foo.glsl when aether isn't
#                       installed). This is an environment issue, not sync drift.

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-${(%):-%N}}")" &>/dev/null && pwd)"
APPDOTS_DIR="$(cd -- "$SCRIPT_DIR/.." &>/dev/null && pwd)"

# shellcheck source=../lib/log.sh
source "$APPDOTS_DIR/lib/log.sh"
# shellcheck source=../lib/detect.sh
source "$APPDOTS_DIR/lib/detect.sh"
# shellcheck source=../lib/selection.sh
source "$APPDOTS_DIR/lib/selection.sh"
# shellcheck source=../lib/items.sh
source "$APPDOTS_DIR/lib/items.sh"

OS="$(detect_os)"
DRIFT=0
EXTERNAL=0

is_internal_path() {
  case "$1" in
    "$APPDOTS_DIR"/*) return 0 ;;
    *) return 1 ;;
  esac
}

check_link() {
  local source="$1"   # path inside the repo
  local target="$2"   # path in the user's home

  if [ ! -L "$target" ]; then
    if [ -e "$target" ]; then
      log_err "Not a symlink (real file): $target"
    else
      log_err "Missing: $target (should link to $source)"
    fi
    DRIFT=1
    return
  fi

  local actual
  actual="$(readlink "$target")"
  if [ "$actual" != "$source" ]; then
    log_err "Wrong target: $target → $actual (expected $source)"
    DRIFT=1
    return
  fi

  # User symlink looks right. Now check whether the chain ultimately resolves.
  if [ ! -e "$target" ]; then
    if [ -L "$source" ]; then
      local source_target
      source_target="$(readlink "$source")"
      if ! is_internal_path "$source_target"; then
        log_info "External target unresolved: $target → $source → $source_target (target missing on this system)"
        EXTERNAL=1
        return
      fi
    fi
    log_err "Dangling symlink: $target → $source (repo source missing)"
    DRIFT=1
  fi
}

echo
log_info "Symlink drift check"
echo

applied="$(selection_groups)" || exit 1
log_info "Selected groups: $(printf '%s' "$applied" | tr '\n' ' ')"
while IFS=$'\t' read -r source target group; do
  if [ "$group" = unmapped ]; then
    log_err "No group owns ${source#"$APPDOTS_DIR/"}; add it to packages/paths.tsv"
    DRIFT=1
  elif printf '%s\n' "$applied" | grep -Fxq -- "$group"; then
    check_link "$source" "$target"
  elif [ -L "$target" ] && [ "$(readlink "$target")" = "$source" ]; then
    log_err "Linked but its group ($group) is not selected: $target"
    DRIFT=1
  fi
done < <(managed_items "$APPDOTS_DIR" "$OS")

echo
if [ "$DRIFT" -eq 0 ] && [ "$EXTERNAL" -eq 0 ]; then
  log_ok "No symlink drift detected."
  exit 0
elif [ "$DRIFT" -eq 0 ]; then
  log_ok "No sync drift. (Some external targets unresolved — env issue, not sync.)"
  exit 0
else
  log_warn "Symlink drift detected. Run ./sync.sh to fix."
  exit 1
fi
