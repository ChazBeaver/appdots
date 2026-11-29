#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
# The Debian/Ubuntu/Raspberry Pi OS package path, with stubbed sudo, apt-get,
# and dpkg-query. Child processes get a fixture home; nothing real is installed.

repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
fixture="$(mktemp -d)"
trap 'rm -rf -- "$fixture"' EXIT
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
mkdir -p "$fixture/bin" "$fixture/home" "$fixture/lists"
export APT_TRACE="$fixture/trace" FIXTURE_BIN="$fixture/bin"

printf '[base]\nfixture-cmd\nfixture-manual\nbat\n' > "$fixture/lists/groups.txt"
printf 'full = base\n' > "$fixture/lists/profiles.txt"
printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
  fixture-cmd fixture-cmd fixture-cmd fixture-cmd fixture-cmd-deb all \
  fixture-manual fixture-manual fixture-manual fixture-manual manual all \
  bat bat bat bat bat all > "$fixture/lists/names.tsv"

cat > "$fixture/bin/sudo" <<'STUB'
#!/usr/bin/env bash
printf 'sudo %s\n' "$*" >> "$APT_TRACE"
if [[ "${1:-}" == -n ]]; then
  [[ "${DENY_SUDO:-0}" == 0 ]] || exit 1
  shift
elif [[ "${REQUIRE_NONINTERACTIVE:-0}" == 1 ]]; then
  exit 99
fi
exec "$@"
STUB
cat > "$fixture/bin/apt-get" <<'STUB'
#!/usr/bin/env bash
printf 'apt-get %s\n' "$*" >> "$APT_TRACE"
[[ "${DEBIAN_FRONTEND:-}" == noninteractive ]] || exit 98
case "$1" in
  update) exit "${UPDATE_EXIT:-0}" ;;
  install)
    package="${!#}"
    [[ "$package" != "${BROKEN_PACKAGE:-}" ]] || exit 100
    case "$package" in
      fixture-cmd-deb) printf '#!/bin/sh\n' > "$FIXTURE_BIN/fixture-cmd"; chmod +x "$FIXTURE_BIN/fixture-cmd" ;;
      bat) printf '#!/bin/sh\n' > "$FIXTURE_BIN/batcat"; chmod +x "$FIXTURE_BIN/batcat" ;;
    esac ;;
  *) exit 97 ;;
esac
STUB
printf '%s\n' '#!/usr/bin/env bash' 'exit 1' > "$fixture/bin/dpkg-query"
chmod +x "$fixture/bin/"*

# A PATH without the real bat, so the Debian name (batcat) is what gets linked.
tools="$fixture/tools"
mkdir -p "$tools"
for tool in bash env awk sed grep tr cut sort uniq cat mkdir ln rm mktemp mv dirname basename head uname id find readlink chmod printf true; do
  path="$(type -P "$tool" 2>/dev/null || true)"
  [[ "$path" != /* ]] || ln -s "$path" "$tools/$tool"
done
run() { # EXPECTED-STATUS [ARGUMENT]
  local expected="$1" status=0; shift
  : > "$APT_TRACE"
  HOME="$fixture/home" PATH="$fixture/bin:$tools" APP_DOTS_DIR="$repo" APPDOTS_PACKAGES_DIR="$fixture/lists" \
    APPDOTS_SELECTION_FILE="$fixture/no-selection" APPDOTS_PACKAGE_BACKEND=apt \
    bash "$repo/packages/linux/apt.sh" "$@" > "$fixture/output" 2>&1 || status=$?
  [[ "$status" == "$expected" ]] || { cat "$fixture/output" >&2; fail "apt.sh exited $status, expected $expected ($*)"; }
}
reset() { rm -f "$fixture/bin/fixture-cmd" "$fixture/bin/batcat" "$fixture/home/.local/bin/bat"; }

# Check only: authorization is probed, nothing is installed or linked.
DOTFILES_NONINTERACTIVE=1 run 0 --check
! grep -q '^apt-get' "$APT_TRACE" || fail 'check ran apt-get'
[[ ! -e "$fixture/home/.local/bin/bat" ]] || fail 'check created a link'
DOTFILES_NONINTERACTIVE=1 DENY_SUDO=1 run 4
! grep -q '^apt-get' "$APT_TRACE" || fail 'apt ran without authorization'

# Unattended install: never a password prompt, one package at a time, and a
# name marked "manual" is never handed to apt.
DOTFILES_NONINTERACTIVE=1 REQUIRE_NONINTERACTIVE=1 run 0
grep -q '^apt-get update$' "$APT_TRACE" || fail 'package index was not refreshed'
grep -q '^apt-get install -y --no-install-recommends -- fixture-cmd-deb$' "$APT_TRACE" || fail 'apt name exception was not installed'
grep -q '^apt-get install -y --no-install-recommends -- bat$' "$APT_TRACE" || fail 'bat was not installed'
! grep -q 'manual' "$APT_TRACE" || fail 'a manual marker reached apt'
grep -q 'Missing (base): fixture-manual' "$fixture/output" || fail 'the hand-install item was not reported'
grep -q 'install it by hand' "$fixture/output" || fail 'the hand-install hint is missing'
[[ "$(readlink "$fixture/home/.local/bin/bat")" == "$fixture/bin/batcat" ]] || fail 'the Debian batcat name was not linked as bat'

# Already present: no index refresh, no installs.
DOTFILES_NONINTERACTIVE=1 run 0
! grep -q '^apt-get' "$APT_TRACE" || fail 'present requirements still ran apt-get'

# A manual run may prompt: plain sudo, same packages.
reset
run 0
grep -q '^sudo env DEBIAN_FRONTEND=noninteractive apt-get install' "$APT_TRACE" || fail 'manual run did not use plain sudo'

# One failing package does not block the rest, and the run reports failure.
reset
DOTFILES_NONINTERACTIVE=1 BROKEN_PACKAGE=bat run 1
grep -q '^apt-get install -y --no-install-recommends -- fixture-cmd-deb$' "$APT_TRACE" || fail 'a failing package blocked another'
grep -q 'Package installation failed: bat' "$fixture/output" || fail 'the failed package was not named'
reset
DOTFILES_NONINTERACTIVE=1 UPDATE_EXIT=42 run 42
! grep -q '^apt-get install' "$APT_TRACE" || fail 'installation continued after a failed index refresh'

printf '%s\n' 'PASS: apt check, authorization, unattended and manual installs, manual-only items, Debian command names, and failures'
