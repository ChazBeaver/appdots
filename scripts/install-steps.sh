#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
# appdots/scripts/install-steps.sh
# The install steps behind ./install.sh; not meant to be run directly.
# Runs: backup → packages → system tweaks → sync, for the selected groups.
#
# To install or change what is installed, run ./install.sh.
# For ongoing updates (after git pull) run ./sync.sh instead.

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-${(%):-%N}}")/.." &>/dev/null && pwd)"

# shellcheck source=lib/log.sh
source "$SCRIPT_DIR/lib/log.sh"
# shellcheck source=lib/detect.sh
source "$SCRIPT_DIR/lib/detect.sh"
# shellcheck source=lib/env.sh
source "$SCRIPT_DIR/lib/env.sh"
# shellcheck source=lib/selection.sh
source "$SCRIPT_DIR/lib/selection.sh"
# shellcheck source=lib/requirements.sh
source "$SCRIPT_DIR/lib/requirements.sh"
# shellcheck source=lib/items.sh
source "$SCRIPT_DIR/lib/items.sh"

OS="$(detect_os)"
ensure_appdots_env "$SCRIPT_DIR"

# Execute a stable copy so a git pull or edit cannot change a script while
# Bash is still reading it.
run_snapshot() {
  local script="$1"
  local snapshot status=0

  snapshot="$(mktemp)"
  cp -- "$script" "$snapshot"
  chmod 700 "$snapshot"
  bash "$snapshot" || status=$?
  rm -f -- "$snapshot"
  return "$status"
}

cat <<'EOF'

 _                 _       _
| |__   ___   ___ | |_ __| |_ _ __
| '_ \ / _ \ / _ \| __/ __| __| '_ \
| |_) | (_) | (_) | |_\__ \ |_| |_) |
|_.__/ \___/ \___/ \__|___/\__| .__/
                              |_|
            Installing Appdots

EOF

log_info "OS: $OS"
log_info "APP_DOTS_DIR: $APP_DOTS_DIR"

# Groups come from this machine's recorded selection (full when none exists).
# Change it with: ./install.sh PROFILE, ./install.sh add GROUP, ./install.sh remove GROUP
applied_groups="$(selection_groups)" || exit 2
PACKAGE_BACKEND="$(detect_package_backend)"
PACKAGE_MODE="$(package_mode)"
log_info "Groups: $(printf '%s' "$applied_groups" | tr '\n' ' ')"
log_info "Packages: $PACKAGE_MODE (backend: $PACKAGE_BACKEND)"
if [ "$PACKAGE_MODE" = install ] && { [ "$PACKAGE_BACKEND" = none ] || [ "$PACKAGE_BACKEND" = unsupported ]; }; then
  log_err "No package manager is supported here. Rerun with package mode 'check' to link configs and list what to install by hand."
  exit 4
fi
echo

# ---- 1. Backup ----
log_step "Step 1/4: Backup existing dotfiles"
"$SCRIPT_DIR/scripts/backup.sh"
echo

# ---- 2. Packages ----
pkg_script="$(package_script "$SCRIPT_DIR" || true)"
if [ "$PACKAGE_MODE" = check ]; then
  log_step "Step 2/4: Check requirements (nothing is installed in check mode)"
  # shellcheck disable=SC2086
  if requirements_report $(printf '%s' "$applied_groups" | tr '\n' ' '); then
    log_ok "Every requirement of the selected groups is present."
  else
    log_warn "Install the items above with this system's package manager; ./doctor.sh rechecks them."
  fi
elif [ -n "$pkg_script" ] && [ -f "$pkg_script" ]; then
  log_step "Step 2/4: Install packages ($OS, $PACKAGE_BACKEND)"
  run_snapshot "$pkg_script"
else
  log_warn "Step 2/4: No package script for $OS — skipping"
fi
echo

# ---- 3. System tweaks ----
# system/shared/ runs first, then system/$OS, for selected groups only.
# Scripts are run as temp copies, so they locate the repo via the exported
# APP_DOTS_DIR, not their own path. Check mode makes no system changes.
log_step "Step 3/4: Apply system tweaks (shared + $OS)"
ran_system=0
# Give the manifest its own descriptor so system scripts inherit the caller's stdin.
while IFS=$'\t' read -r script script_group <&3; do
  label="$(basename "$(dirname "$script")")/$(basename "$script")"
  if [ "$script_group" = unmapped ]; then
    log_err "No group owns system/$label; add it to packages/paths.tsv"
    exit 1
  fi
  printf '%s\n' "$applied_groups" | grep -Fxq -- "$script_group" || continue
  if [ "$PACKAGE_MODE" = check ]; then
    log_warn "Not run in check mode: system/$label (apply it by hand if wanted)"
    continue
  fi
  echo "  ▶ $label"
  run_snapshot "$script"
  ran_system=1
done 3< <(system_scripts "$SCRIPT_DIR" "$OS")
if [ "$ran_system" -eq 0 ]; then
  log_warn "Step 3/4: No system/ scripts ran"
fi
echo

# ---- 4. Sync ----
log_step "Step 4/4: Symlink sync"
"$SCRIPT_DIR/sync.sh"
echo

if [ "$OS" = "macos" ]; then
  log_info "macOS post-install notice:"
  echo "  If apps (e.g., Rectangle) don't pick up plist changes:"
  echo "  → restart the app, or run: killall cfprefsd"
  echo
fi

log_ok "Install steps complete."
log_info "From now on, just run ./sync.sh after git pull."
