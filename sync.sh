#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
# appdots/sync.sh
# Declarative symlink sync. Idempotent, safe to run repeatedly.
# Does NOT run imperative OS mutations — ./install.sh does that.

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-${(%):-%N}}")" &>/dev/null && pwd)"

# shellcheck source=lib/log.sh
source "$SCRIPT_DIR/lib/log.sh"
# shellcheck source=lib/detect.sh
source "$SCRIPT_DIR/lib/detect.sh"
# shellcheck source=lib/link.sh
source "$SCRIPT_DIR/lib/link.sh"
# shellcheck source=lib/env.sh
source "$SCRIPT_DIR/lib/env.sh"
# shellcheck source=lib/selection.sh
source "$SCRIPT_DIR/lib/selection.sh"
# shellcheck source=lib/items.sh
source "$SCRIPT_DIR/lib/items.sh"

OS="$(detect_os)"

cat <<'EOF'

  ___  __________________ _____ _____ _____
 / _ \ | ___ \ ___ \  _  \  _  |_   _/  ___|
/ /_\ \| |_/ / |_/ / | | | | | | | | \ `--.
|  _  ||  __/|  __/| | | | | | | | |  `--. \
| | | || |   | |   | |/ /\ \_/ / | | /\__/ /
\_| |_/\_|   \_|   |___/  \___/  \_/ \____/

                Syncing Appdots

EOF

# ---- Persist APP_DOTS_DIR + alias ----
ensure_appdots_env "$SCRIPT_DIR"
log_info "APP_DOTS_DIR: $APP_DOTS_DIR"

# ---- Symlink sync for the groups selected on this machine ----
# No recorded selection means the full profile. See packages/profiles.txt.
log_step "Linking dotfiles and bin scripts..."
sync_selected_items "$SCRIPT_DIR" "$OS"

echo
log_ok "Sync complete."
log_info "Open a new terminal session to use the synced shell config."
