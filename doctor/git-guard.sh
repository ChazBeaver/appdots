#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
# appdots/doctor/git-guard.sh
# Verify the global commit guard is actually in force on this machine: Git is
# pointed at the managed hooks folder, the pre-commit hook can run, and it has
# secret patterns to scan with. Read-only.
#
# The guard itself is active/shared/.config/git/hooks/pre-commit; the managed
# .gitconfig sets core.hooksPath to ~/.config/git/hooks.

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" &>/dev/null && pwd)"
APPDOTS_DIR="$(cd -- "$SCRIPT_DIR/.." &>/dev/null && pwd)"
source "$APPDOTS_DIR/lib/log.sh"
source "$APPDOTS_DIR/lib/selection.sh"
selection_gate core "$(basename "$0")"

echo
log_info "Commit guard check"
echo

drift=0
problem() { log_err "$1"; drift=1; }
expected="$HOME/.config/git/hooks"
configured="$(git config --global --get core.hooksPath 2>/dev/null || true)"
configured="${configured/#\~/$HOME}"

if [ -z "$configured" ]; then
  problem "Git has no global core.hooksPath, so no commit is being checked for secrets. Fix: ./sync.sh (links the managed .gitconfig)."
elif [ "$configured" != "$expected" ]; then
  problem "Git's global core.hooksPath is $configured, not $expected; the managed guard is not the one running. Fix: ./sync.sh, then check ~/.gitconfig."
fi
hook="$expected/pre-commit"
if [ ! -x "$hook" ]; then
  problem "The guard is missing or not executable: $hook. Fix: ./sync.sh."
fi
if ! command -v zsh >/dev/null 2>&1; then
  problem "zsh is not installed; the guard is a zsh script, so every commit would fail. Fix: ./install.sh reinstall."
fi
pattern_count="$(cat "$expected"/patterns/active/*.txt 2>/dev/null | grep -cvE '^[[:space:]]*(#|$)' || true)"
if [ "${pattern_count:-0}" -eq 0 ]; then
  problem "The guard has no active secret patterns in $expected/patterns/active, so it refuses every commit. Fix: ./sync.sh."
fi

if [ "$drift" -eq 0 ]; then
  log_ok "Commit guard is active: $pattern_count secret patterns, checked before every commit in every repository."
  log_info "A repository that sets its own core.hooksPath bypasses it; a deliberate override is: git commit --no-verify"
fi
exit "$drift"
