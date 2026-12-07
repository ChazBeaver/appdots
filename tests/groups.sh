#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
# Groups, profiles, and group-aware linking. Child processes get a fixture
# home and selection record; this shell's HOME and the real machine record are
# never used or changed.

repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
fixture="$(mktemp -d)"
trap 'rm -rf -- "$fixture"' EXIT
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
home="$fixture/home"
mkdir -p "$home" "$fixture/bin"
export APPDOTS_SELECTION_FILE="$fixture/selection"

source "$repo/lib/log.sh"
source "$repo/lib/detect.sh"
source "$repo/lib/selection.sh"
source "$repo/lib/requirements.sh"
source "$repo/lib/items.sh"

# --- The shipped lists are consistent ---
known_groups="$(groups_list)"
for profile in $(profiles_list); do
  for group in $(profile_groups "$profile"); do
    grep -Fxq -- "$group" <<< "$known_groups" || fail "profile $profile lists unknown group $group"
  done
done
[[ "$(profile_groups lite | tr '\n' ' ')" == 'core ' ]] || fail 'lite must be the core group only'
! profile_groups full | grep -Fxq devops || fail 'full must not include the devops add-on'
all_apps="$(for group in $known_groups; do group_apps "$group"; done)"
[[ -z "$(sort <<< "$all_apps" | uniq -d)" ]] || fail "application listed in two groups: $(sort <<< "$all_apps" | uniq -d | tr '\n' ' ')"
while IFS=$'\t' read -r app command_name pacman brew apt os; do
  [[ -z "$app" || "$app" == \#* ]] && continue
  grep -Fxq -- "$app" <<< "$all_apps" || fail "names.tsv describes $app, which no group lists"
  [[ "$os" == all || "$os" == linux || "$os" == macos ]] || fail "names.tsv: bad os for $app"
  [[ -n "$command_name" && -n "$pacman" && -n "$brew" && -n "$apt" ]] || fail "names.tsv: empty field for $app"
done < "$repo/packages/names.tsv"
while IFS=$'\t' read -r path group; do
  [[ -z "$path" || "$path" == \#* ]] && continue
  grep -Fxq -- "$group" <<< "$known_groups" || fail "paths.tsv: unknown group $group for $path"
  [[ -e "$repo/$path" ]] || fail "paths.tsv: $path does not exist"
done < "$repo/packages/paths.tsv"
# Every linked item and system script has an owning group, on both platforms.
for os in linux macos; do
  unmapped="$(HOME="$home" managed_items "$repo" "$os" | awk -F '\t' '$3 == "unmapped" {print $1}')"
  [[ -z "$unmapped" ]] || fail "no group owns ($os): $unmapped"
  unmapped="$(system_scripts "$repo" "$os" | awk -F '\t' '$2 == "unmapped" {print $1}')"
  [[ -z "$unmapped" ]] || fail "no group owns system script ($os): $unmapped"
done

# --- Selection rules ---
selection_merge '' '' ''
[[ "$SEL_RECORDED" == false && "$(selection_groups | tr '\n' ' ')" == "$(profile_groups full | tr '\n' ' ')" ]] || fail 'no record must mean full'
selection_merge lite 'devops,editor' ''
[[ "$(selection_groups | tr '\n' ' ')" == 'core devops editor ' ]] || fail 'add-ons did not join the lite profile'
selection_write "$SEL_PROFILE" "$SEL_WITH" "$SEL_WITHOUT"
selection_merge '' '' editor
[[ "$(selection_groups | tr '\n' ' ')" == 'core devops ' ]] || fail '--without did not remove a recorded add-on'
selection_merge full '' ''
[[ "$SEL_WITH" == '' && "$(selection_groups | tr '\n' ' ')" == 'core editor workstation ' ]] || fail 'an explicit profile must start fresh'
if selection_validate lite 'nope' '' 2>/dev/null; then fail 'unknown group validated'; fi
if selection_validate nope '' '' 2>/dev/null; then fail 'unknown profile validated'; fi
rm -f "$fixture/selection"
# A selected group is found every time, including ones that are not last.
for _ in $(seq 1 200); do
  selection_has_group core || fail 'selection_has_group lost a selected group'
done
status=0; selection_has_group devops || status=$?
[[ "$status" == 1 ]] || fail "unselected group returned $status, expected 1"

# A record that no longer makes sense is an error with the fix named, never
# a silent failure or a silently skipped check.
bad_record() { # LABEL then record lines
  local label="$1" status=0 script; shift
  printf '%s\n' "$@" > "$fixture/selection"
  for script in sync.sh doctor/symlinks.sh doctor/packages.sh doctor/default-shell.sh doctor/herdr-integrations.sh; do
    status=0
    HOME="$home" XDG_STATE_HOME="$fixture/state" bash "$repo/$script" > "$fixture/bad.out" 2>&1 || status=$?
    [[ "$status" != 0 ]] || { cat "$fixture/bad.out"; fail "$label: $script accepted the record"; }
    grep -q 'Invalid Appdots selection' "$fixture/bad.out" || { cat "$fixture/bad.out"; fail "$label: $script did not explain the record"; }
    grep -q 'Fix: ./install.sh' "$fixture/bad.out" || fail "$label: $script did not name the fix"
  done
  [[ -z "$(find "$home" -type l)" ]] || fail "$label: sync changed links despite the invalid record"
}
bad_record 'unknown profile' 'profile=bogus' 'with=' 'without='
bad_record 'unknown add-on' 'profile=lite' 'with=nope' 'without='
bad_record 'nothing selected' 'profile=lite' 'with=' 'without=core'
# Hand-edited records: Windows line endings and a missing final newline.
printf 'profile=lite\r\nwith=devops\r\nwithout=\r\n' > "$fixture/selection"
unset SEL_PROFILE; selection_read
[[ "$(selection_groups | tr '\n' ' ')" == 'core devops ' ]] || fail 'CRLF record misread'
printf 'profile=lite' > "$fixture/selection"
unset SEL_PROFILE; selection_read
[[ "$(selection_groups | tr '\n' ' ')" == 'core ' ]] || fail 'record without a final newline misread'
rm -f "$fixture/selection"
unset SEL_PROFILE

# --- Requirements follow the lists ---
linux_rows() { APPDOTS_PACKAGE_BACKEND="${1:-pacman}" requirement_rows "${@:2}"; }
base_apps="$(linux_rows pacman core | cut -f2)"
for app in zsh zsh-autosuggestions zsh-autocomplete bash starship fzf eza bat tree jq yq git ripgrep yazi; do
  grep -Fxq -- "$app" <<< "$base_apps" || fail "lite is missing $app"
done
! grep -Fxq neovim <<< "$base_apps" || fail 'neovim must not be in lite'
[[ "$(uname -s)" != Linux ]] || ! grep -Fxq zsh-syntax-highlighting <<< "$base_apps" || fail 'macOS-only application required on Linux'
[[ "$(linux_rows pacman core | awk -F '\t' '$2 == "ripgrep" {print $3}')" == rg ]] || fail 'command exception not applied'
[[ "$(linux_rows pacman devops | awk -F '\t' '$2 == "aws-cli" {print $4}')" == aws-cli-v2 ]] || fail 'pacman name exception not applied'
[[ "$(linux_rows brew devops | awk -F '\t' '$2 == "kubectl" {print $4}')" == kubernetes-cli ]] || fail 'Homebrew name exception not applied'
[[ "$(linux_rows apt editor | awk -F '\t' '$2 == "fd" {print $4}')" == fd-find ]] || fail 'apt name exception not applied'
# FiraCode: macOS keeps its cask; on Linux hyprdots owns the font (its ADR-0002).
[[ "$(uname -s)" != Linux ]] || ! linux_rows pacman workstation | grep -q $'\tttf-firacode-nerd\t' ||
  fail 'appdots still declares the FiraCode font on Linux'
grep -q $'^ttf-firacode-nerd\t-\tttf-firacode-nerd\tcask:font-fira-code-nerd-font\tmanual\tmacos$' "$repo/packages/names.tsv" ||
  fail 'the macOS FiraCode cask row changed'
[[ "$(linux_rows apt core | awk -F '\t' '$2 == "yazi" {print $4}')" == manual ]] || fail 'application without an apt package is not marked manual'
! APPDOTS_PACKAGE_BACKEND=apt packages_to_install apt core | grep -Fxq manual || fail 'a manual marker was offered to apt as a package name'
for tool in kubectl terraform ssh helm k9s podman ansible aws-cli github-cli; do
  linux_rows pacman devops | cut -f2 | grep -Fxq -- "$tool" || fail "devops is missing $tool"
done
# Several groups resolve under the scripts' IFS (newline and tab), with an
# awk that rejects a newline inside a -v value, as some systems' awk does.
real_awk="$(command -v awk)"
mkdir -p "$fixture/strict"
printf '%s\n' '#!/usr/bin/env bash' 'for argument in "$@"; do case "$argument" in *"' '"*=*) ;; esac; done' \
  'previous=""' 'for argument in "$@"; do' '  if [[ "$previous" == -v && "$argument" == *$'"'"'\n'"'"'* ]]; then echo "awk: newline in string" >&2; exit 2; fi' \
  '  previous="$argument"' 'done' "exec \"$real_awk\" \"\$@\"" > "$fixture/strict/awk"
chmod +x "$fixture/strict/awk"
multi="$(PATH="$fixture/strict:$PATH" APPDOTS_PACKAGE_BACKEND=pacman requirement_rows core editor workstation | cut -f1 | sort -u | tr '\n' ' ')"
[[ "$multi" == 'core editor workstation ' ]] || fail "several groups did not resolve under IFS=newline: $multi"
[[ "$(APPDOTS_PACKAGE_BACKEND=pacman requirement_rows devops | awk -F '\t' '$2 == "ssh" {print $4}')" == system ]] || fail 'ssh must be check-only'
# A list that cannot be read is an error, not "nothing to install".
if APPDOTS_PACKAGES_DIR="$fixture/missing-lists" packages_to_install pacman core > /dev/null 2>&1; then fail 'unreadable lists resolved to an empty package list'; fi

# Moving one line between groups is the whole edit.
cp -r "$repo/packages" "$fixture/lists"
awk '$0 == "yazi" {next} {print} $0 == "[workstation]" {print "yazi"}' "$repo/packages/groups.txt" > "$fixture/lists/groups.txt"
! APPDOTS_PACKAGES_DIR="$fixture/lists" requirement_rows core | cut -f2 | grep -Fxq yazi || fail 'moved application is still in its old group'
APPDOTS_PACKAGES_DIR="$fixture/lists" requirement_rows workstation | cut -f2 | grep -Fxq yazi || fail 'moved application did not reach its new group'

# --- Group-aware linking in a fixture home ---
os="$(detect_os)"
run() { HOME="$home" XDG_STATE_HOME="$fixture/state" "$@"; }
link_count() { find "$home" -type l | wc -l | tr -d ' '; }
expected_full="$(HOME="$home" managed_items "$repo" "$os" | wc -l | tr -d ' ')"
run bash "$repo/sync.sh" > "$fixture/sync.out" 2>&1 || { cat "$fixture/sync.out"; fail 'full sync failed'; }
[[ "$(link_count)" == "$expected_full" ]] || fail "full sync linked $(link_count) items, expected $expected_full"
[[ -L "$home/.config/nvim" && -L "$home/.config/ghostty" && -L "$home/.zshrc" ]] || fail 'full sync missed a config'
run bash "$repo/doctor/symlinks.sh" > "$fixture/doctor.out" 2>&1 || { cat "$fixture/doctor.out"; fail 'doctor rejected a full sync'; }

selection_write lite '' ''
run bash "$repo/sync.sh" > "$fixture/sync.out" 2>&1 || { cat "$fixture/sync.out"; fail 'lite sync failed'; }
[[ -L "$home/.zshrc" && -L "$home/.gitconfig" && -L "$home/.config/starship.toml" && -L "$home/.config/yazi" ]] || fail 'lite sync missed a core config'
[[ ! -e "$home/.config/nvim" && ! -e "$home/.config/ghostty" && ! -e "$home/.local/bin/herdr-fzf" ]] || fail 'lite sync left editor/workstation links'
expected_lite="$(HOME="$home" managed_items "$repo" "$os" | awk -F '\t' '$3 == "core"' | wc -l | tr -d ' ')"
[[ "$(link_count)" == "$expected_lite" ]] || fail "lite sync left $(link_count) links, expected $expected_lite"
run bash "$repo/doctor/symlinks.sh" > "$fixture/doctor.out" 2>&1 || { cat "$fixture/doctor.out"; fail 'doctor reported unselected groups as drift'; }
# A real file at an unselected target is not Appdots' to remove or back up.
mkdir -p "$home/.config/nvim"; printf 'mine\n' > "$home/.config/nvim/init.lua"
run bash "$repo/scripts/backup.sh" > /dev/null 2>&1
run bash "$repo/sync.sh" > /dev/null 2>&1
[[ "$(cat "$home/.config/nvim/init.lua")" == mine && ! -e "$home/.config/nvim.bak" ]] || fail 'unselected real config was touched'
rm -rf "$home/.config/nvim"
# A leftover link for an unselected group is drift that sync repairs.
ln -s "$repo/active/shared/.config/ghostty" "$home/.config/ghostty"
if run bash "$repo/doctor/symlinks.sh" > "$fixture/doctor.out" 2>&1; then fail 'doctor accepted a link for an unselected group'; fi
run bash "$repo/sync.sh" > /dev/null 2>&1
[[ ! -e "$home/.config/ghostty" ]] || fail 'sync kept a link for an unselected group'

# An add-on added later links its configs without disturbing the rest.
selection_write lite editor ''
run bash "$repo/sync.sh" > /dev/null 2>&1
[[ -L "$home/.config/nvim" && ! -e "$home/.config/ghostty" && -L "$home/.zshrc" ]] || fail 'adding the editor add-on did not link only its config'

# --- Check mode: configs are linked, nothing is installed or changed ---
for tool in sudo pacman yay brew apt apt-get chsh omarchy; do
  printf '%s\n' '#!/usr/bin/env bash' "printf '%s\\n' \"$tool \$*\" >> \"$fixture/forbidden\"" 'exit 99' > "$fixture/bin/$tool"
done
chmod +x "$fixture/bin/"*
rm -rf "$home"; mkdir -p "$home"
selection_write lite '' ''
status=0
PATH="$fixture/bin:$PATH" APPDOTS_PACKAGE_BACKEND=none run bash "$repo/scripts/install-steps.sh" > "$fixture/steps.out" 2>&1 || status=$?
[[ "$status" == 0 ]] || { cat "$fixture/steps.out"; fail "check-mode install exited $status"; }
[[ ! -e "$fixture/forbidden" ]] || fail "check mode ran a privileged or package command: $(cat "$fixture/forbidden")"
[[ -L "$home/.zshrc" && ! -e "$home/.config/nvim" ]] || fail 'check-mode install did not link exactly the lite configs'
grep -q 'Not run in check mode: system/' "$fixture/steps.out" || fail 'check mode did not name the skipped system script'
# Explicitly asking to install where no package manager is supported fails first.
rm -rf "$home"; mkdir -p "$home"
status=0
PATH="$fixture/bin:$PATH" APPDOTS_PACKAGE_BACKEND=none DOTFILES_INSTALL_PACKAGES=install run bash "$repo/scripts/install-steps.sh" > "$fixture/steps.out" 2>&1 || status=$?
[[ "$status" == 4 ]] || fail "install mode without a package manager exited $status, expected 4"
[[ -z "$(find "$home" -type l)" && ! -e "$fixture/forbidden" ]] || fail 'failed install-mode request still changed the home directory'


# --- The core group works without Neovim (the editor group) ---
mkdir -p "$fixture/tools" "$fixture/work"
for tool in git sh bash env dirname basename cat sed awk grep tr uname id; do
  ln -s "$(command -v "$tool")" "$fixture/tools/$tool"
done
printf '%s\n' '#!/bin/sh' 'echo edited > "$1"' > "$fixture/tools/fallback-editor"
chmod +x "$fixture/tools/fallback-editor"
git -C "$fixture/work" init -q
( unset GIT_EDITOR; cd "$fixture/work" && : > file && HOME="$home" PATH="$fixture/tools" GIT_CONFIG_GLOBAL="$repo/active/shared/HOME/gitconfig/.gitconfig" \
    GIT_CONFIG_NOSYSTEM=1 VISUAL=fallback-editor git -c user.name=t -c user.email=t@example.invalid -c core.hooksPath=/dev/null \
    -c commit.gpgsign=false add file > /dev/null 2>&1 &&
  HOME="$home" PATH="$fixture/tools" GIT_CONFIG_GLOBAL="$repo/active/shared/HOME/gitconfig/.gitconfig" GIT_CONFIG_NOSYSTEM=1 \
    VISUAL=fallback-editor git -c user.name=t -c user.email=t@example.invalid -c core.hooksPath=/dev/null \
    -c commit.gpgsign=false commit -q > "$fixture/commit.out" 2>&1 ) || { cat "$fixture/commit.out" 2>/dev/null; fail 'git commit needs Neovim on a lite machine'; }
if command -v zsh > /dev/null 2>&1; then
  ln -s "$(command -v zsh)" "$fixture/tools/zsh"
  editor="$(PATH="$fixture/tools" zsh -fc 'source "$1"; print -r -- "$EDITOR/$VISUAL"' zsh "$repo/active/shared/HOME/zsh/zsh_modules/shared/env-vars.sh")"
  [[ "$editor" == vi/vi ]] || fail "EDITOR without Neovim or Vim is $editor, expected vi"
  aliases="$(PATH="$fixture/tools" zsh -fc 'source "$1" 2>/dev/null; alias vim 2>/dev/null; true' zsh "$repo/active/shared/HOME/zsh/zsh_modules/shared/alias.sh")"
  [[ -z "$aliases" ]] || fail 'vim is aliased to Neovim when Neovim is absent'
fi

printf '%s\n' 'PASS: list consistency, selection rules, requirement lookup, one-line moves, group-aware sync/backup/doctor, invalid records, add-ons, check mode, and a Neovim-free core'
