#!/usr/bin/env bash
# appdots/lib/link.sh
# Symlink creation logic. Source this; do not execute.
# Depends on: lib/log.sh, lib/detect.sh

# link_item SOURCE TARGET
# Create a symlink SOURCE -> TARGET. Replaces wrong symlinks or real files
# in-place. Refuses to touch protected macOS Library roots.
link_item() {
  local source="$1"
  local target="$2"

  # Safety: never replace macOS Library roots themselves
  # (file-level items inside Preferences / Application Support are allowed)
  case "$target" in
    "$HOME/Library" | "$HOME/Library/Preferences" | "$HOME/Library/Application Support")
      log_err "Refusing to modify protected path: $target"
      return 1
      ;;
  esac

  # Already linked correctly? No-op.
  if [ -L "$target" ] && [ "$(readlink "$target" 2>/dev/null || true)" = "$source" ]; then
    log_ok "Already linked: $target"
    return 0
  fi

  # Exists but wrong? Remove and relink.
  if [ -L "$target" ]; then
    rm -f "$target"
    log_replace "Replacing symlink: $target"
  elif [ -e "$target" ]; then
    rm -rf "$target"
    log_clean "Removed existing file/dir: $target"
  fi

  mkdir -p "$(dirname "$target")"
  ln -s "$source" "$target"
  log_link "$source → $target"
}

# unlink_item SOURCE TARGET
# Remove TARGET only when it is the symlink Appdots created for SOURCE.
unlink_item() {
  local source="$1"
  local target="$2"
  if [ -L "$target" ] && [ "$(readlink "$target" 2>/dev/null || true)" = "$source" ]; then
    rm -f "$target"
    log_clean "Unlinked (group not selected): $target"
  fi
}

# sync_selected_items REPO OS
# Link every managed item whose group is selected on this machine and remove
# Appdots' own links for groups that are not. Returns 1 if any item has no
# group in packages/paths.tsv.
# Depends on: lib/selection.sh, lib/items.sh
sync_selected_items() {
  local repo="$1" os="$2" applied source target group status=0
  applied="$(selection_groups)" || { log_err "Nothing was linked or unlinked."; return 2; }
  log_info "Selected groups: $(printf '%s' "$applied" | tr '\n' ' ')"
  while IFS=$'\t' read -r source target group; do
    if [ "$group" = unmapped ]; then
      log_err "No group owns ${source#"$repo/"}; add it to packages/paths.tsv"
      status=1
    elif printf '%s\n' "$applied" | grep -Fxq -- "$group"; then
      case "$source" in "$repo/bin/"*) chmod +x "$source" ;; esac
      link_item "$source" "$target"
    else
      unlink_item "$source" "$target"
    fi
  done < <(managed_items "$repo" "$os")
  return "$status"
}
