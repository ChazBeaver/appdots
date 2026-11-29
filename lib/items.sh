#!/usr/bin/env bash
# appdots/lib/items.sh
# The single list of everything Appdots links into $HOME, with owning groups.
# Source this; do not execute. Depends on: lib/selection.sh.
#
# Layout rules (unchanged):
#   active/<scope>/HOME/<bucket>/<item>  -> ~/<item>   (dotfiles: ~/<name>)
#   active/<scope>/.config/<entry>       -> ~/.config/<entry>
#     (a directory holding .appdots-link-contents links its children instead)
#   active/macos/library/**/<file>       -> ~/Library/**/<file>   (macOS only)
#   bin/shared/<f>, bin/<os>/<f>         -> ~/.local/bin/<f without .sh>

_items_scope() { # SCOPE_DIR OS: source<TAB>target
  local scope="$1" os="$2" entry base item name
  if [ -d "$scope/HOME" ]; then
    while IFS= read -r entry; do
      base="$(basename "$entry")"
      if [ -d "$entry" ] && [[ "$base" != .* ]]; then
        while IFS= read -r item; do
          printf '%s\t%s\n' "$item" "$HOME/$(basename "$item")"
        done < <(find "$entry" -mindepth 1 -maxdepth 1 | sort)
      else
        printf '%s\t%s\n' "$entry" "$HOME/$base"
      fi
    done < <(find "$scope/HOME" -mindepth 1 -maxdepth 1 | sort)
  fi
  if [ -d "$scope/.config" ]; then
    while IFS= read -r entry; do
      name="$(basename "$entry")"
      if [ -d "$entry" ] && [ -f "$entry/.appdots-link-contents" ]; then
        while IFS= read -r item; do
          printf '%s\t%s\n' "$item" "$HOME/.config/$name/$(basename "$item")"
        done < <(find "$entry" -mindepth 1 -maxdepth 1 ! -name .appdots-link-contents | sort)
      else
        printf '%s\t%s\n' "$entry" "$HOME/.config/$name"
      fi
    done < <(find "$scope/.config" -mindepth 1 -maxdepth 1 | sort)
  fi
  if [ "$os" = macos ] && [ -d "$scope/library" ]; then
    while IFS= read -r item; do
      printf '%s\t%s\n' "$item" "$HOME/Library/${item#"$scope/library/"}"
    done < <(find "$scope/library" -mindepth 1 -type f | sort)
  fi
}

# managed_items REPO OS: source<TAB>target<TAB>group for every linkable item.
# An item no row of packages/paths.tsv covers has the group "unmapped".
managed_items() {
  local repo="$1" os="$2" dir file name source target group
  {
    _items_scope "$repo/active/shared" "$os"
    _items_scope "$repo/active/$os" "$os"
    for dir in "$repo/bin/shared" "$repo/bin/$os"; do
      [ -d "$dir" ] || continue
      while IFS= read -r file; do
        name="$(basename "$file")"
        printf '%s\t%s\n' "$file" "$HOME/.local/bin/${name%.sh}"
      done < <(find "$dir" -mindepth 1 -maxdepth 1 -type f | sort)
    done
  } | while IFS=$'\t' read -r source target; do
    group="$(path_group "${source#"$repo/"}")"
    printf '%s\t%s\t%s\n' "$source" "$target" "${group:-unmapped}"
  done
}

# system_scripts REPO OS: script<TAB>group, shared first, in name order.
system_scripts() {
  local repo="$1" os="$2" dir script group
  for dir in "$repo/system/shared" "$repo/system/$os"; do
    [ -d "$dir" ] || continue
    while IFS= read -r script; do
      group="$(path_group "${script#"$repo/"}")"
      printf '%s\t%s\n' "$script" "${group:-unmapped}"
    done < <(find "$dir" -mindepth 1 -maxdepth 1 -type f -name '*.sh' | sort)
  done
}
