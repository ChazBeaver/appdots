#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
fixture="$(mktemp -d)"
trap 'rm -rf -- "$fixture"' EXIT
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

mkdir -p "$fixture/app/doctor" "$fixture/app/lib" "$fixture/app/packages/"{linux,macos} \
  "$fixture/sibling/packages/linux" "$fixture/sibling/config" "$fixture/omarchy/install" "$fixture/bin"
cp "$REPO_DIR/doctor/packages.sh" "$fixture/app/doctor/"
cp "$REPO_DIR/lib/"{log,detect,selection,requirements}.sh "$fixture/app/lib/"
# Plain-text lists: one applied group, one add-on group nobody selected.
printf '[base]\nfixture-shell\nfixture-font\n[devops]\nfixture-addon\n' > "$fixture/app/packages/groups.txt"
printf 'full = base\n' > "$fixture/app/packages/profiles.txt"
printf 'fixture-font\t-\tfixture-font-pkg\tcask:fixture-font-cask\tfixture-font-deb\tall\n' > "$fixture/app/packages/names.tsv"
export APPDOTS_SELECTION_FILE="$fixture/no-selection"
printf 'terraform # sibling package\n' > "$fixture/sibling/packages/linux/pacman.txt"
: > "$fixture/sibling/packages/linux/aur.txt"
printf 'sibling-font\n' > "$fixture/sibling/packages/linux/required.txt"
printf '{"plugins":{"example":{"packages":[{"name":"plugin-tool","source":"aur"}]}}}\n' > "$fixture/sibling/config/plugin-requirements.json"
printf 'export HYPR_DOTS_DIR="%s"\n' "$fixture/sibling" > "$fixture/env"
printf 'base-tool\n' > "$fixture/omarchy/install/omarchy-base.packages"
printf 'linux-omarchy\nvulkan-radeon\n' > "$fixture/omarchy/install/omarchy-other.packages"
printf 'fixture-shell\nfixture-font-pkg\nterraform\nplugin-tool\nsibling-font\nlinux-omarchy\nvulkan-radeon\nomarchy\ntransitive-dependency\n' > "$fixture/installed"
printf 'terraform\nplugin-tool\nlinux-omarchy\nvulkan-radeon\nomarchy\nsibling-font\n' > "$fixture/leaves"
cat > "$fixture/bin/pacman" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  -Qq) cat "$APPDOTS_TEST_FIXTURE/installed" ;;
  -Qqett) cat "$APPDOTS_TEST_FIXTURE/leaves" ;;
  '-Q -- '*) grep -Fxq -- "$3" "$APPDOTS_TEST_FIXTURE/installed" ;;
  *) exit 2 ;;
esac
EOF
cat > "$fixture/bin/uname" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "${APPDOTS_TEST_OS:-Linux}"
EOF
cat > "$fixture/bin/brew" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  leaves) : ;; # an installed formula required by another is not a leaf
  'list --cask') printf 'fixture-font-cask\n' ;;
  'list --cask fixture-font-cask') exit 0 ;;
  *) exit 2 ;;
esac
EOF
# The requirement with a command is present through PATH.
printf '#!/usr/bin/env bash\n' > "$fixture/bin/fixture-shell"
chmod +x "$fixture/bin/"*
export APPDOTS_TEST_FIXTURE="$fixture" APPDOTS_ENV_FILE="$fixture/env" OMARCHY_PATH="$fixture/omarchy"
export PATH="$fixture/bin:$PATH"
check() { bash "$fixture/app/doctor/packages.sh" > "$fixture/output" 2>&1; }

check || { cat "$fixture/output"; fail 'installed non-leaf/dependency or known sibling/Omarchy package reported as drift'; }
# A package Omarchy shipped earlier, listed in omarchy-shipped.txt, is not drift.
printf '# listed\nshipped-by-omarchy\n' > "$fixture/app/packages/linux/omarchy-shipped.txt"
printf 'shipped-by-omarchy\n' >> "$fixture/leaves"
check || { cat "$fixture/output"; fail 'a package Omarchy shipped was reported as undeclared'; }
printf 'unknown-app\n' >> "$fixture/leaves"
if check; then fail 'undeclared top-level package was accepted'; fi
grep -q '+ unknown-app' "$fixture/output" || fail 'missing extra-package diagnosis'
sed '/unknown-app/d' "$fixture/leaves" > "$fixture/updated"
mv "$fixture/updated" "$fixture/leaves"
# A requirement with a command is checked on PATH; one without, by package.
mv "$fixture/bin/fixture-shell" "$fixture/fixture-shell.off"
if check; then fail 'missing required command was accepted'; fi
grep -q 'Missing (base): fixture-shell' "$fixture/output" || fail 'missing absent-command diagnosis'
mv "$fixture/fixture-shell.off" "$fixture/bin/fixture-shell"
sed '/^fixture-font-pkg$/d' "$fixture/installed" > "$fixture/updated"
mv "$fixture/updated" "$fixture/installed"
if check; then fail 'missing command-less package was accepted'; fi
grep -q 'Missing (base): fixture-font' "$fixture/output" || fail 'missing absent-package diagnosis'
printf 'fixture-font-pkg\n' >> "$fixture/installed"
# An unselected add-on group is neither required nor reported as an extra.
! grep -q 'fixture-addon' "$fixture/output" || fail 'unselected add-on group was checked'
printf 'fixture-addon\n' >> "$fixture/leaves"
check || { cat "$fixture/output"; fail 'package owned by an unselected group reported as undeclared'; }

# Older sibling checkouts still use arrays; the compatibility path must work.
mv "$fixture/sibling/packages/linux/pacman.txt" "$fixture/sibling/packages/linux/pacman.old"
mv "$fixture/sibling/packages/linux/aur.txt" "$fixture/sibling/packages/linux/aur.old"
printf 'PACMAN_PKGS=(\nterraform\n)\nAUR_PKGS=(\n)\n' > "$fixture/sibling/packages/linux/core.sh"
check || { cat "$fixture/output"; fail 'legacy sibling arrays were not recognized'; }

APPDOTS_TEST_OS=Darwin check || { cat "$fixture/output"; fail 'present Homebrew requirements reported as drift'; }

# A Linux without a supported package manager only reports requirements.
APPDOTS_PACKAGE_BACKEND=none check || { cat "$fixture/output"; fail 'report-only platform failed with every command present'; }
grep -q 'Cannot verify here (base): fixture-font' "$fixture/output" || fail 'command-less requirement was not flagged as unverifiable'
mv "$fixture/bin/fixture-shell" "$fixture/fixture-shell.off"
if APPDOTS_PACKAGE_BACKEND=none check; then fail 'report-only platform accepted a missing command'; fi
grep -q 'Missing (base): fixture-shell' "$fixture/output" || fail 'report-only platform did not name the missing command'
printf 'PASS: requirement presence, ownership, genuine drift, add-on groups, legacy manifests, Homebrew, and report-only platforms\n'
