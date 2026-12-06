#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
fixture="$(mktemp -d)"
trap 'rm -rf -- "$fixture"' EXIT
mkdir -p "$fixture/repo/scripts" "$fixture/repo/lib" "$fixture/repo/packages/macos" "$fixture/repo/packages/linux" "$fixture/bin"
cp "$repo/install.sh" "$fixture/repo/"
cp "$repo/scripts/"* "$fixture/repo/scripts/"
cp "$repo/lib/"{log,detect,selection,requirements,sudo-once}.sh "$fixture/repo/lib/"
cp "$repo/packages/"{groups.txt,profiles.txt,names.tsv,paths.tsv} "$fixture/repo/packages/"
export ENTRY_TRACE="$fixture/trace" XDG_STATE_HOME="$fixture/state"
export APPDOTS_SELECTION_FILE="$fixture/selection"
cat > "$fixture/repo/packages/macos/core.sh" <<'EOF'
#!/usr/bin/env bash
printf 'packages %s\n' "$*" >> "$ENTRY_TRACE"
[[ "$DOTFILES_NONINTERACTIVE" == 1 && "$1" == --check ]] || exit 99
exit "${CHECK_EXIT:-0}"
EOF
cp "$fixture/repo/packages/macos/core.sh" "$fixture/repo/packages/linux/"
cat > "$fixture/repo/scripts/install-steps.sh" <<'EOF'
#!/usr/bin/env bash
printf 'steps\n' >> "$ENTRY_TRACE"
cp -- "$APPDOTS_SELECTION_FILE" "$ENTRY_TRACE.selection"
[[ "$DOTFILES_NONINTERACTIVE" == 1 ]] || exit 99
exit "${STEPS_EXIT:-0}"
EOF
cat > "$fixture/repo/doctor.sh" <<'EOF'
#!/usr/bin/env bash
printf 'doctor\n' >> "$ENTRY_TRACE"
exit "${DOCTOR_EXIT:-0}"
EOF
cat > "$fixture/bin/uname" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "${FIXTURE_OS:-Darwin}"
EOF
cat > "$fixture/bin/id" <<'EOF'
#!/usr/bin/env bash
[[ "$1" != -u ]] || { printf '1000\n'; exit; }
printf 'fixture-user\n'
EOF
cat > "$fixture/bin/getent" <<'EOF'
#!/usr/bin/env bash
printf 'fixture-user:x:1000:1000::/unused:%s\n' "$(command -v zsh || printf /usr/bin/zsh)"
EOF
printf '%s\n' '#!/usr/bin/env bash' 'printf "UserShell: /bin/zsh\n"' > "$fixture/bin/dscl"
printf '%s\n' '#!/usr/bin/env bash' '[[ "$1" == -n && "$2" == -l ]]' > "$fixture/bin/sudo"
chmod +x "$fixture/repo/"*.sh "$fixture/bin/"*
export PATH="$fixture/bin:$PATH"
run_install() {
  local expected="$1" status=0; shift
  : > "$ENTRY_TRACE"
  "$fixture/repo/install.sh" --non-interactive "$@" > "$fixture/output" 2>&1 || status=$?
  [[ "$status" == "$expected" ]] || { cat "$fixture/output"; printf 'FAIL: status %s, expected %s (%s)\n' "$status" "$expected" "$*" >&2; exit 1; }
}
run_install 0
[[ "$(cat "$ENTRY_TRACE")" == $'packages --check\nsteps\ndoctor' ]]
FIXTURE_OS=Linux run_install 0
[[ "$(cat "$ENTRY_TRACE")" == $'packages --check\nsteps\ndoctor' ]]
CHECK_EXIT=4 run_install 4
[[ "$(cat "$ENTRY_TRACE")" == 'packages --check' ]]
STEPS_EXIT=42 run_install 42
! grep -q '^doctor' "$ENTRY_TRACE"
DOCTOR_EXIT=43 run_install 43
grep -q '^doctor' "$ENTRY_TRACE"
FIXTURE_OS=FreeBSD run_install 4
[[ ! -s "$ENTRY_TRACE" ]]

# --- Profiles, add-ons, and package modes ---
selection() { tr '\n' ' ' < "$fixture/selection"; }
rm -f "$fixture/selection"
# Unknown names stop with 2 before any stage changes or records anything.
run_install 2 --profile nope
[[ ! -s "$ENTRY_TRACE" && ! -e "$fixture/selection" ]]
run_install 2 --with nope
[[ ! -s "$ENTRY_TRACE" && ! -e "$fixture/selection" ]]
# No options and no record: the full profile, recorded before the install steps run.
run_install 0
[[ "$(selection)" == 'profile=full with= without= ' ]]
[[ "$(cat "$ENTRY_TRACE.selection")" == "$(cat "$fixture/selection")" ]]
# An add-on can be added later and accumulates; --without removes it again.
run_install 0 --with devops
[[ "$(selection)" == 'profile=full with=devops without= ' ]]
run_install 0 --without devops --without editor
[[ "$(selection)" == 'profile=full with= without=devops editor ' ]]
run_install 0 --with editor,devops
[[ "$(selection)" == 'profile=full with=editor devops without= ' ]]
# An explicit profile starts a fresh selection.
run_install 0 --profile lite
[[ "$(selection)" == 'profile=lite with= without= ' ]]
run_install 0 --with devops
[[ "$(selection)" == 'profile=lite with=devops without= ' ]]
# Adding and removing the same group in one request is a mistake.
run_install 2 --with editor --without editor
[[ "$(selection)" == 'profile=lite with=devops without= ' ]]
# A selection with no groups is rejected and leaves the record alone.
run_install 2 --profile lite --without core
[[ "$(selection)" == 'profile=lite with=devops without= ' ]]
# --list is stable, read-only, and exposes every profile and group.
"$fixture/repo/install.sh" --list > "$fixture/list"
grep -Fxq $'default\tfull' "$fixture/list"
grep -Fxq $'profile\tlite\tcore' "$fixture/list"
grep -q $'^group\tdevops\t' "$fixture/list"
[[ "$(selection)" == 'profile=lite with=devops without= ' ]]
# Check mode: no package preflight and no privileges required.
printf '%s\n' '#!/usr/bin/env bash' 'exit 99' > "$fixture/bin/sudo"
run_install 0 --packages check
[[ "$(cat "$ENTRY_TRACE")" == $'steps\ndoctor' ]]
# A Linux without a supported package manager: check by default, and an
# explicit install request fails before anything changes.
rm -f "$fixture/selection"
FIXTURE_OS=Linux APPDOTS_PACKAGE_BACKEND=none run_install 4 --packages install
[[ ! -s "$ENTRY_TRACE" && ! -e "$fixture/selection" ]]
FIXTURE_OS=Linux APPDOTS_PACKAGE_BACKEND=none run_install 0 --profile lite
[[ "$(cat "$ENTRY_TRACE")" == $'steps\ndoctor' ]]

# --- Word-style commands, by hand and unattended ---
rm -f "$fixture/selection"
"$fixture/repo/install.sh" list > "$fixture/list"
grep -q '^Profiles' "$fixture/list" && grep -Eq '^  full +core editor workstation +\[default\]$' "$fixture/list"
[[ ! -e "$fixture/selection" ]]
# The same words drive the unattended runner.
: > "$ENTRY_TRACE"
"$fixture/repo/install.sh" lite add devops --non-interactive > "$fixture/output" 2>&1
[[ "$(selection)" == 'profile=lite with=devops without= ' ]]
[[ "$(cat "$ENTRY_TRACE")" == $'packages --check\nsteps\ndoctor' ]]
# A manual run needs no Python: it records the selection, then runs the steps
# and doctor in the caller's terminal instead of detached.
manual() {
  local expected="$1" status=0; shift
  : > "$ENTRY_TRACE"
  DOTFILES_NONINTERACTIVE=1 "$fixture/repo/install.sh" "$@" > "$fixture/output" 2>&1 || status=$?
  [[ "$status" == "$expected" ]] || { cat "$fixture/output"; printf 'FAIL: manual status %s, expected %s (%s)\n' "$status" "$expected" "$*" >&2; exit 1; }
}
manual 0 full
[[ "$(selection)" == 'profile=full with= without= ' && "$(cat "$ENTRY_TRACE")" == $'steps\ndoctor' ]]
manual 0 add devops editor
[[ "$(selection)" == 'profile=full with=devops editor without= ' ]]
manual 0 remove devops
[[ "$(selection)" == 'profile=full with=editor without=devops ' ]]
manual 2 nope
[[ ! -s "$ENTRY_TRACE" && "$(selection)" == 'profile=full with=editor without=devops ' ]]
manual 2 add editor remove editor
manual 2 lite full
manual 2 --bogus
[[ ! -s "$ENTRY_TRACE" ]]
# reinstall runs the steps again without changing the selection.
manual 0 reinstall
[[ "$(selection)" == 'profile=full with=editor without=devops ' && "$(cat "$ENTRY_TRACE")" == $'steps\ndoctor' ]]
STEPS_EXIT=42 manual 42 lite
! grep -q '^doctor' "$ENTRY_TRACE"
# A manual run asks for sudo once up front, and not at all in check mode.
printf '%s\n' '#!/usr/bin/env bash' 'printf "sudo %s\n" "$*" >> "$ENTRY_TRACE.sudo"' '[[ "$1" == -v ]]' > "$fixture/bin/sudo"
: > "$ENTRY_TRACE.sudo"
manual 0 full
[[ "$(grep -c '^sudo -v$' "$ENTRY_TRACE.sudo")" == 1 ]] || { cat "$ENTRY_TRACE.sudo"; printf 'FAIL: manual run did not ask for sudo exactly once\n' >&2; exit 1; }
: > "$ENTRY_TRACE.sudo"
manual 0 full --packages check
[[ ! -s "$ENTRY_TRACE.sudo" ]] || { printf 'FAIL: check mode asked for sudo\n' >&2; exit 1; }
# No arguments: usage only.
: > "$ENTRY_TRACE"
"$fixture/repo/install.sh" > "$fixture/output" 2>&1
grep -q 'install.sh PROFILE' "$fixture/output" && [[ ! -s "$ENTRY_TRACE" ]]

# Exercise the real Linux system step through both forms used by Setupdots.
# Keep account changes, package transactions, registration, and sync in the fixture.
export FIXTURE_OS=Linux APPDOTS_PACKAGE_BACKEND=pacman
mkdir -p "$fixture/repo/system/linux" "$fixture/repo/system/shared"
cp "$repo/system/linux/10-default-shell.sh" "$fixture/repo/system/linux/"
cp "$repo/scripts/install-steps.sh" "$fixture/repo/scripts/"
cp "$repo/lib/items.sh" "$fixture/repo/lib/"
printf '%s\n' 'ensure_appdots_env() { export APP_DOTS_DIR="$1"; }' > "$fixture/repo/lib/env.sh"
for step in scripts/backup.sh packages/linux/core.sh sync.sh; do
  printf '#!/bin/sh\nexit 0\n' > "$fixture/repo/$step"
  chmod +x "$fixture/repo/$step"
done
printf '#!/bin/sh\nexit 99\n' > "$fixture/bin/chsh"
cp "$fixture/bin/chsh" "$fixture/bin/zsh"
chmod +x "$fixture/bin/"{chsh,zsh}
cat > "$fixture/bin/getent" <<'EOF'
#!/usr/bin/env bash
printf 'fixture-user:x:1000:1000::/unused:%s\n' "$(cat "$ENTRY_TRACE.shell")"
EOF
cat > "$fixture/bin/sudo" <<'EOF'
#!/usr/bin/env bash
[[ "$1" == -n ]] || exit 99
shift
case "$1" in
  true|-l|-v) ;;
  tee) [[ "$*" == 'tee -a /etc/shells' ]] && cat >/dev/null ;;
  chsh)
    [[ "$*" == "chsh -s $(command -v zsh) fixture-user" ]] || exit 99
    echo chsh >> "$ENTRY_TRACE"
    if [[ "${IGNORE_CHANGE:-0}" == 0 ]]; then printf '%s\n' "$3" > "$ENTRY_TRACE.shell"; fi
    ;;
  *) exit 99 ;;
esac
EOF
cat > "$fixture/repo/system/shared/20-herdr-integrations.sh" <<'EOF'
#!/usr/bin/env bash
if [[ "${DOTFILES_NONINTERACTIVE:-0}" != 1 ]]; then
  read -r answer && [[ "$answer" == fixture-input ]]
fi
EOF
printf '/bin/bash\n' > "$ENTRY_TRACE.shell"
: > "$ENTRY_TRACE"
DOTFILES_NONINTERACTIVE=0 "$fixture/repo/install.sh" full add devops <<<fixture-input > "$fixture/output" 2>&1
grep -Fxq chsh "$ENTRY_TRACE"
[[ "$(cat "$ENTRY_TRACE.shell")" == "$fixture/bin/zsh" ]]
run_install 0 --profile full
if grep -Fxq chsh "$ENTRY_TRACE"; then echo 'FAIL: changed an already configured shell' >&2; exit 1; fi
printf '/bin/bash\n' > "$ENTRY_TRACE.shell"
IGNORE_CHANGE=1 run_install 1 --profile full
grep -Fq 'Login shell is still /bin/bash' "$fixture/output"
run_install 0 --profile full
[[ "$(cat "$ENTRY_TRACE.shell")" == "$fixture/bin/zsh" ]]
printf '%s\n' 'PASS: owner entrypoint platform dispatch, install-step reuse, doctor failures, profiles, add-ons, package modes, and word-style manual commands'
