#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
# The global pre-commit guard against a fixture repository with its own Git
# configuration. Token-shaped strings are assembled at run time so that this
# file never contains one itself.
repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
fixture="$(mktemp -d)"
trap 'rm -rf -- "$fixture"' EXIT
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
command -v zsh >/dev/null 2>&1 || { printf '%s\n' 'SKIP: zsh is not installed; the guard is a zsh script'; exit 0; }
hooks="$repo/active/shared/.config/git/hooks"
[[ -x "$hooks/pre-commit" ]] || fail 'the guard is not executable'
export GIT_CONFIG_GLOBAL="$fixture/gitconfig" GIT_CONFIG_NOSYSTEM=1
unset GIT_EDITOR
printf '[user]\n\tname = Fixture\n\temail = fixture@example.invalid\n[init]\n\tdefaultBranch = main\n[core]\n\thooksPath = %s\n' "$hooks" > "$GIT_CONFIG_GLOBAL"
work="$fixture/work"
git init -q "$work"
commit() { # EXPECTED-STATUS then git-commit arguments
  local expected="$1" status=0; shift
  git -C "$work" add -A
  git -C "$work" commit -q -m test "$@" > "$fixture/output" 2>&1 || status=$?
  [[ "$status" == "$expected" ]] || { cat "$fixture/output" >&2; fail "commit exited $status, expected $expected"; }
}
unstage() { git -C "$work" reset -q; rm -f -- "$work/$1"; }
repeat() { local out='' i; for ((i = 0; i < $2; i++)); do out+="$1"; done; printf '%s' "$out"; }

# Ordinary content, including documentation placeholders, commits.
printf 'export TOKEN=<token>\npassword: glpat-xxxxxxxxxxxxxxxx\n' > "$work/readme.md"
commit 0

# Secret-shaped content is blocked, whichever provider it looks like.
check_blocked() { # LABEL CONTENT
  printf '%s\n' "$2" > "$work/leak.txt"
  commit 1
  grep -q "Blocked: 'leak.txt'" "$fixture/output" || { cat "$fixture/output" >&2; fail "$1 was not reported"; }
  unstage leak.txt
}
check_blocked 'GitHub token' "gh$(printf p)_$(repeat A 36)"
check_blocked 'GitLab token' "glpat$(printf -- -)$(repeat B 20)"
check_blocked 'AWS key id' "AKIA$(repeat C 16)"
check_blocked 'AI provider key' "sk$(printf -- -)$(repeat d 24)"
check_blocked 'private key' "-----BEGIN OPENSSH PRIVATE$(printf ' ')KEY-----"
check_blocked 'Vault token' "hvs$(printf .)$(repeat E 26)"
check_blocked 'Docker Hub token' "dckr_pat$(printf _)$(repeat F 24)"
check_blocked 'personal Gmail address' "contact: someone$(printf @)gmail.com"
check_blocked 'home path with the user name' "cd /home/$(printf chaz)/projects"
check_blocked 'kubeconfig client key' "    client-key-data: $(repeat G 60)"
grep -q -- '--no-verify' "$fixture/output" || fail 'the way to override a false alarm is not shown'

# Portable paths and placeholder addresses are fine.
printf 'cd "$HOME/projects"\nmail: chaz@email.com\npath: /home/user/example\n' > "$work/portable.txt"
commit 0
# A commit authored with a personal address is blocked whatever it contains.
printf 'again\n' >> "$work/portable.txt"
git -C "$work" add -A
if GIT_AUTHOR_EMAIL="someone$(printf @)gmail.com" git -C "$work" commit -q -m test > "$fixture/output" 2>&1; then fail 'a commit authored with a personal address was allowed'; fi
grep -q "author or committer" "$fixture/output" || { cat "$fixture/output" >&2; fail 'the identity block was not explained'; }
commit 0

# Files that usually hold secrets are blocked by name, even when harmless inside.
for name in .env config/.env.production id_ed25519 keys/server.p12 vault.kdbx terraform.tfstate infra/prod.tfstate.backup .kube/config .netrc .aws/credentials .zsh_history; do
  mkdir -p "$work/$(dirname "$name")"
  printf 'harmless\n' > "$work/$name"
  commit 1
  grep -q "usually holds secrets" "$fixture/output" || { cat "$fixture/output" >&2; fail "$name was not blocked by name"; }
  git -C "$work" reset -q; rm -f -- "$work/$name"
done
# Look-alike names that are safe to commit pass.
for name in .env.example docs/environment.md id_ed25519.pub certs/ca.pem main.tf variables.tfvars; do
  mkdir -p "$work/$(dirname "$name")"
  printf 'harmless\n' > "$work/$name"
done
commit 0

# A deliberate override still works, and the repository's own hook still runs.
printf '%s\n' "AKIA$(repeat H 16)" > "$work/known.txt"
commit 1
commit 0 --no-verify
printf '#!/bin/sh\nexit 7\n' > "$work/.git/hooks/pre-commit"; chmod +x "$work/.git/hooks/pre-commit"
printf 'more\n' >> "$work/readme.md"
commit 1
grep -q "running repo's own pre-commit hook" "$fixture/output" || fail "the repository's own hook was not run"

# Without any content patterns the guard refuses instead of passing blind.
mkdir -p "$fixture/empty/patterns/active"
cp "$hooks/pre-commit" "$fixture/empty/"
git config --file "$GIT_CONFIG_GLOBAL" core.hooksPath "$fixture/empty"
rm -f -- "$work/.git/hooks/pre-commit"
printf 'again\n' >> "$work/readme.md"
commit 1
grep -q 'refusing' "$fixture/output" || fail 'missing patterns did not stop the commit'

printf '%s\n' 'PASS: commit guard content patterns, sensitive file names, safe look-alikes, override, repo hooks, and missing patterns'
