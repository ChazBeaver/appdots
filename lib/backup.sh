#!/usr/bin/env bash
# appdots/lib/backup.sh
# Backup helpers. Source this; do not execute.
# Depends on: lib/log.sh

backup_item() {
  local target="$1"
  if [ -e "$target" ] && [ ! -L "$target" ]; then
    if [ -e "$target.bak" ] || [ -L "$target.bak" ]; then
      log_warn "Backup already exists: $target.bak (skipped)"
    else
      mv "$target" "$target.bak"
      log_backup "$target → $target.bak"
    fi
  fi
}

# backup_selected_items REPO OS
# Move aside real files that sync would replace, for selected groups only.
# Depends on: lib/selection.sh, lib/items.sh
backup_selected_items() {
  local repo="$1" os="$2" applied source target group
  applied="$(selection_groups)" || return 2
  while IFS=$'\t' read -r source target group; do
    printf '%s\n' "$applied" | grep -Fxq -- "$group" || continue
    case "$target" in "$HOME/Library/"*|"$HOME/.local/bin/"*) continue ;; esac
    backup_item "$target"
  done < <(managed_items "$repo" "$os")
}
