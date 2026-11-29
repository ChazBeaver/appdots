#!/usr/bin/env bash
# appdots/lib/selection.sh
# Groups, profiles, and this machine's applied selection. Source this; do not
# execute. Data files are parsed, never sourced. Bash 3.2 compatible.
#
# Data (packages/):  groups.txt   [group] headings with application names
#                    profiles.txt name = group group ...
#                    paths.tsv    repository path<TAB>group
# Machine record:    $XDG_STATE_HOME/appdots/selection (outside Git)
#                    profile=NAME / with=GROUP ... / without=GROUP ...
# No record means the full profile with no add-ons.

_selection_repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"

selection_data_dir() { printf '%s\n' "${APPDOTS_PACKAGES_DIR:-$_selection_repo/packages}"; }

selection_file() {
  printf '%s\n' "${APPDOTS_SELECTION_FILE:-${XDG_STATE_HOME:-$HOME/.local/state}/appdots/selection}"
}

# All group names, in file order.
groups_list() {
  awk '{ sub(/#.*/, ""); gsub(/^[ \t]+|[ \t]+$/, "") }
       /^\[[a-z][a-z0-9-]*\]$/ { print substr($0, 2, length($0) - 2) }' \
    "$(selection_data_dir)/groups.txt"
}

# group_apps GROUP: application names in one group.
group_apps() {
  awk -v want="$1" '{ sub(/#.*/, ""); gsub(/^[ \t]+|[ \t]+$/, "") }
       /^\[.*\]$/ { current = substr($0, 2, length($0) - 2); next }
       length($0) && current == want { print }' "$(selection_data_dir)/groups.txt"
}

profiles_list() {
  awk -F= '{ sub(/#.*/, "") } NF >= 2 { gsub(/[ \t]/, "", $1); if (length($1)) print $1 }' \
    "$(selection_data_dir)/profiles.txt"
}

# profile_groups NAME: groups of one profile, one per line; status 1 if unknown.
profile_groups() {
  awk -F= -v want="$1" '{ sub(/#.*/, "") }
       NF >= 2 { name = $1; gsub(/[ \t]/, "", name)
                 if (name == want) { found = 1; n = split($2, parts, /[ \t]+/)
                   for (i = 1; i <= n; i++) if (length(parts[i])) print parts[i] } }
       END { exit found ? 0 : 1 }' "$(selection_data_dir)/profiles.txt"
}

_selection_known() { # LIST-COMMAND NAME
  "$1" | grep -Fxq -- "$2"
}

# selection_validate PROFILE "WITH ..." "WITHOUT ...": status 2 names the first
# unknown profile or group on stderr.
selection_validate() {
  local profile="$1" name old_ifs="$IFS"
  _selection_known profiles_list "$profile" || { printf 'Unknown profile: %s\n' "$profile" >&2; return 2; }
  IFS=' '
  for name in $2 $3; do
    IFS="$old_ifs"
    _selection_known groups_list "$name" || { printf 'Unknown group: %s\n' "$name" >&2; return 2; }
    IFS=' '
  done
  IFS="$old_ifs"
  for name in $(profile_groups "$profile"); do
    _selection_known groups_list "$name" || { printf 'Profile %s lists unknown group: %s\n' "$profile" "$name" >&2; return 2; }
  done
}

# selection_read: sets SEL_PROFILE, SEL_WITH, SEL_WITHOUT (space-separated).
selection_read() {
  local file key value
  file="$(selection_file)"
  SEL_PROFILE=full SEL_WITH='' SEL_WITHOUT='' SEL_RECORDED=false
  # A caller that resolved a request but must not record it yet (preflight)
  # hands it to child scripts through the environment.
  if [ "${APPDOTS_SELECTION_PENDING:-0}" = 1 ]; then
    SEL_PROFILE="${APPDOTS_PENDING_PROFILE:-full}"
    SEL_WITH="${APPDOTS_PENDING_WITH:-}" SEL_WITHOUT="${APPDOTS_PENDING_WITHOUT:-}"
    return 0
  fi
  [ -r "$file" ] || return 0
  SEL_RECORDED=true
  while IFS='=' read -r key value || [ -n "$key" ]; do
    value="${value%$'\r'}"
    case "$key" in
      profile) SEL_PROFILE="$value" ;;
      with) SEL_WITH="$value" ;;
      without) SEL_WITHOUT="$value" ;;
    esac
  done < "$file"
}

selection_write() { # PROFILE "WITH ..." "WITHOUT ..."
  local file temporary
  file="$(selection_file)"
  mkdir -p -- "$(dirname -- "$file")" || return 1
  temporary="$(mktemp "${file}.XXXXXX")" || return 1
  printf 'profile=%s\nwith=%s\nwithout=%s\n' "$1" "$2" "$3" > "$temporary" || { rm -f -- "$temporary"; return 1; }
  mv -- "$temporary" "$file"
}

_selection_words() { # print the unique words of "$1" that are not in "$2"
  local word out='' old_ifs="$IFS"
  IFS=' '
  for word in $1; do
    case " $2 " in *" $word "*) continue ;; esac
    case " $out " in *" $word "*) continue ;; esac
    out="${out:+$out }$word"
  done
  IFS="$old_ifs"
  printf '%s\n' "$out"
}

# selection_merge NEW_PROFILE "ADD ..." "REMOVE ...": combine a request with the
# recorded selection and set SEL_*. An explicit profile starts a fresh
# selection; otherwise add-ons accumulate on the recorded one.
selection_merge() {
  local new_profile="$1" add="$2" remove="$3"
  add="$(printf '%s' "$add" | tr ',' ' ')" remove="$(printf '%s' "$remove" | tr ',' ' ')"
  selection_read
  if [ -n "$new_profile" ]; then
    SEL_PROFILE="$new_profile" SEL_WITH='' SEL_WITHOUT=''
  fi
  SEL_WITH="$(_selection_words "$SEL_WITH $add" "$remove")"
  SEL_WITHOUT="$(_selection_words "$SEL_WITHOUT $remove" "$add")"
}

# selection_groups: applied groups, one per line, using SEL_* when
# selection_merge or selection_read already ran in this shell.
# Status 2 with an explanation when the selection names an unknown profile or
# group, or leaves no group selected.
selection_groups() {
  local group listed result=''
  [ -n "${SEL_PROFILE:-}" ] || selection_read
  if ! selection_validate "$SEL_PROFILE" "$SEL_WITH" "$SEL_WITHOUT"; then
    _selection_invalid
    return 2
  fi
  listed="$(profile_groups "$SEL_PROFILE"; _selection_words "$SEL_WITH" '' | tr ' ' '\n')"
  while IFS= read -r group; do
    [ -n "$group" ] || continue
    case " $SEL_WITHOUT " in *" $group "*) continue ;; esac
    case "
$result
" in *"
$group
"*) continue ;; esac
    result="${result:+$result
}$group"
  done <<EOF_GROUPS
$listed
EOF_GROUPS
  if [ -z "$result" ]; then
    printf '%s\n' 'The selection leaves no group selected.' >&2
    _selection_invalid
    return 2
  fi
  printf '%s\n' "$result"
}

_selection_invalid() {
  printf 'Invalid Appdots selection (profile=%s with=%s without=%s), recorded in %s\n' \
    "$SEL_PROFILE" "$SEL_WITH" "$SEL_WITHOUT" "$(selection_file)" >&2
  printf '%s\n' 'Fix: ./install.sh --non-interactive --profile full   (or another profile from ./install.sh --list)' >&2
}

# selection_has_group GROUP: 0 selected, 1 not selected, 2 invalid selection.
# The list is captured first; matching inside a pipeline can lose a result.
selection_has_group() {
  local applied
  applied="$(selection_groups)" || return 2
  case "
$applied
" in *"
$1
"*) return 0 ;; esac
  return 1
}

# selection_gate GROUP LABEL: for a check that belongs to one group. Returns 0
# to continue; exits 0 when the group is not selected and 1 when the selection
# itself is invalid. Depends on: lib/log.sh.
selection_gate() {
  local status=0
  selection_has_group "$1" || status=$?
  case "$status" in
    0) return 0 ;;
    1) log_info "$2: the $1 group is not selected on this machine; skipped."; exit 0 ;;
    *) exit 1 ;;
  esac
}

# path_group REPOSITORY-RELATIVE-PATH: owning group, or nothing if unmapped.
path_group() {
  awk -F '\t' -v path="$1" '
    /^#/ || NF < 2 { next }
    path == $1 || index(path, $1 "/") == 1 { if (length($1) > best) { best = length($1); group = $2 } }
    END { if (best) print group }' "$(selection_data_dir)/paths.tsv"
}

# selection_list: the menu in a stable form for callers such as Setupdots.
#   default<TAB>PROFILE
#   profile<TAB>NAME<TAB>group group ...
#   group<TAB>NAME<TAB>app app ...
selection_list() {
  local name
  printf 'default\tfull\n'
  for name in $(profiles_list); do
    printf 'profile\t%s\t%s\n' "$name" "$(profile_groups "$name" | tr '\n' ' ' | sed 's/ $//')"
  done
  for name in $(groups_list); do
    printf 'group\t%s\t%s\n' "$name" "$(group_apps "$name" | tr '\n' ' ' | sed 's/ $//')"
  done
}
