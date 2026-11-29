#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
# appdots/scripts/backup.sh
# Runs automatically at the start of ./install.sh; can also be run by hand.
# Back up any real (non-symlink) files that sync.sh would replace.

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-${(%):-%N}}")/.." &>/dev/null && pwd)"

# shellcheck source=lib/log.sh
source "$SCRIPT_DIR/lib/log.sh"
# shellcheck source=lib/detect.sh
source "$SCRIPT_DIR/lib/detect.sh"
# shellcheck source=lib/backup.sh
source "$SCRIPT_DIR/lib/backup.sh"
# shellcheck source=lib/selection.sh
source "$SCRIPT_DIR/lib/selection.sh"
# shellcheck source=lib/items.sh
source "$SCRIPT_DIR/lib/items.sh"

OS="$(detect_os)"

cat <<'EOF'
                       _       _
  __ _ _ __  _ __   __| | ___ | |_ ___
 / _` | '_ \| '_ \ / _` |/ _ \| __/ __|
| (_| | |_) | |_) | (_| | (_) | |_\__ \
 \__,_| .__/| .__/ \__,_|\___/ \__|___/
      |_|   |_|
 _                _                     _
| |__   __ _  ___| | ___   _ _ __   ___| |__
| '_ \ / _` |/ __| |/ / | | | '_ \ / __| '_ \
| |_) | (_| | (__|   <| |_| | |_) |\__ \ | | |
|_.__/ \__,_|\___|_|\_\\__,_| .__(_)___/_| |_|
                            |_|
EOF

echo
log_info "Backing up dotfiles before sync..."
echo

backup_selected_items "$SCRIPT_DIR" "$OS"

echo
log_ok "Backup complete. You're ready to run ./sync.sh"
