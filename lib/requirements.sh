#!/usr/bin/env bash
# appdots/lib/requirements.sh
# What each group needs, resolved for this machine's package manager.
# Source this; do not execute. Depends on: lib/detect.sh, lib/selection.sh.

# pacman, apt, brew, or none (a Linux with neither pacman nor apt: report-only).
detect_package_backend() {
  if [ -n "${APPDOTS_PACKAGE_BACKEND:-}" ]; then printf '%s\n' "$APPDOTS_PACKAGE_BACKEND"; return; fi
  case "$(detect_os)" in
    macos) echo brew ;;
    linux)
      if command -v pacman >/dev/null 2>&1; then echo pacman
      elif command -v apt-get >/dev/null 2>&1; then echo apt
      else echo none; fi ;;
    *) echo unsupported ;;
  esac
}

# install where a backend exists, otherwise check. An explicit request wins.
package_mode() {
  case "${DOTFILES_INSTALL_PACKAGES:-}" in
    install|check) printf '%s\n' "$DOTFILES_INSTALL_PACKAGES"; return ;;
  esac
  case "$(detect_package_backend)" in pacman|apt|brew) echo install ;; *) echo check ;; esac
}

# package_script REPO: the install-mechanics script for this package manager.
package_script() {
  case "$(detect_package_backend)" in
    pacman) printf '%s\n' "$1/packages/linux/core.sh" ;;
    apt) printf '%s\n' "$1/packages/linux/apt.sh" ;;
    brew) printf '%s\n' "$1/packages/macos/core.sh" ;;
    *) return 1 ;;
  esac
}

# requirement_rows GROUP...: group<TAB>app<TAB>command<TAB>package for this OS.
# package is a name, aur:NAME, cask:NAME, "system", or "manual" (this package
# manager does not carry it). Applications that do not
# apply to this OS are omitted. With no arguments, every group is listed.
requirement_rows() {
  local os backend dir wanted='' group
  os="$(detect_os)" backend="$(detect_package_backend)" dir="$(selection_data_dir)"
  # Join with spaces explicitly: "$*" follows the caller's IFS, and a newline
  # inside an awk -v value is rejected by some awks.
  for group in "$@"; do wanted="${wanted:+$wanted }$group"; done
  awk -F '\t' -v os="$os" -v backend="$backend" -v wanted="$wanted" '
    BEGIN { n = split(wanted, list, / +/); for (i = 1; i <= n; i++) if (length(list[i])) want[list[i]] = 1; all = (wanted == "") }
    FNR == NR {
      if ($0 ~ /^#/ || NF < 6) next
      command[$1] = $2; pacman[$1] = $3; brew[$1] = $4; apt[$1] = $5; platform[$1] = $6; next
    }
    { sub(/#.*/, ""); gsub(/^[ \t]+|[ \t]+$/, "") }
    /^\[.*\]$/ { group = substr($0, 2, length($0) - 2); next }
    !length($0) || !(all || (group in want)) { next }
    {
      app = $0
      where = (app in platform) ? platform[app] : "all"
      if (where != "all" && where != os) next
      cmd = (app in command) ? command[app] : app
      if (backend == "brew") pkg = (app in brew) ? brew[app] : app
      else if (backend == "apt") pkg = (app in apt) ? apt[app] : app
      else pkg = (app in pacman) ? pacman[app] : app
      printf "%s\t%s\t%s\t%s\n", group, app, cmd, pkg
    }' "$dir/names.tsv" "$dir/groups.txt"
}

# requirement_state COMMAND PACKAGE: prints present, missing, or unverified.
requirement_state() {
  local command_name="$1" package="$2" backend
  if [ "$command_name" != - ]; then
    if command -v "$command_name" >/dev/null 2>&1; then echo present; else echo missing; fi
    return
  fi
  backend="$(detect_package_backend)"
  case "$package" in system|manual) echo unverified; return ;; esac
  case "$backend" in
    apt) if dpkg-query -W -f '${Status}' -- "$package" 2>/dev/null | grep -q 'install ok installed'; then echo present; else echo missing; fi ;;
    pacman) if pacman -Q -- "${package#aur:}" >/dev/null 2>&1; then echo present; else echo missing; fi ;;
    brew)
      case "$package" in
        cask:*) if brew list --cask "${package#cask:}" >/dev/null 2>&1; then echo present; else echo missing; fi ;;
        *) if brew list --formula "$package" >/dev/null 2>&1; then echo present; else echo missing; fi ;;
      esac ;;
    *) echo unverified ;;
  esac
}

# requirement_status GROUP...: state<TAB>group<TAB>app<TAB>command<TAB>package
requirement_status() {
  local rows group app command_name package
  rows="$(requirement_rows "$@")" || return 1
  [ -n "$rows" ] || return 0
  while IFS=$'\t' read -r group app command_name package; do
    printf '%s\t%s\t%s\t%s\t%s\n' "$(requirement_state "$command_name" "$package")" "$group" "$app" "$command_name" "$package"
  done <<EOF_ROWS
$rows
EOF_ROWS
}

# packages_to_install KIND GROUP...: installable package names of one kind
# (pacman, aur, apt, formula, cask) whose requirement is not already present.
packages_to_install() {
  local kind="$1" statuses state group app command_name package
  shift
  statuses="$(requirement_status "$@")" || return 1
  [ -n "$statuses" ] || return 0
  while IFS=$'\t' read -r state group app command_name package; do
    [ "$state" = missing ] || continue
    case "$kind:$package" in
      *:system|*:manual) ;;
      pacman:aur:*|formula:cask:*) ;;
      aur:aur:*) printf '%s\n' "${package#aur:}" ;;
      cask:cask:*) printf '%s\n' "${package#cask:}" ;;
      pacman:*|formula:*|apt:*) printf '%s\n' "$package" ;;
    esac
  done <<EOF_STATUSES
$statuses
EOF_STATUSES
}

# declared_packages KIND: every package of one kind in every group, for
# recognising installed packages that some group owns.
declared_packages() {
  local kind="$1" group app command_name package
  requirement_rows | while IFS=$'\t' read -r group app command_name package; do
    case "$kind:$package" in
      *:system|*:manual) ;;
      pacman:aur:*|aur:aur:*) printf '%s\n' "${package#aur:}" ;;
      cask:cask:*) printf '%s\n' "${package#cask:}" ;;
      formula:cask:*|aur:*|cask:*) ;;
      pacman:*|formula:*|apt:*) printf '%s\n' "$package" ;;
    esac
  done
}

# requirements_report GROUP...: name every missing or unverifiable requirement.
# Returns 1 when something is missing. Depends on: lib/log.sh.
requirements_report() {
  local statuses state group app command_name package backend missing=0 hint
  backend="$(detect_package_backend)"
  statuses="$(requirement_status "$@")" || { log_err 'Could not read the requirement lists in packages/.'; return 1; }
  while IFS=$'\t' read -r state group app command_name package; do
    case "$state" in
      missing)
        hint="$package"
        [ "$command_name" = - ] || hint="command '$command_name'"
        [ "$package" != manual ] || hint="$hint; $backend has no package for it, install it by hand"
        log_err "Missing ($group): $app — $hint"
        missing=1 ;;
      unverified)
        log_warn "Cannot verify here ($group): $app — no command to look for; confirm it by hand" ;;
    esac
    if [ "$app" = neovim ] && [ "$state" = present ] && { [ "$backend" = none ] || [ "$backend" = apt ]; }; then
      log_info "Neovim found: $(nvim --version 2>/dev/null | head -n 1); confirm it is new enough for the managed config"
    fi
  done <<EOF_STATUSES
$statuses
EOF_STATUSES
  return "$missing"
}
