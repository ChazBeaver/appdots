#!/usr/bin/env bash
set -euo pipefail
# appdots/system/linux/10-default-shell.sh
# Set zsh as the default login shell.

account_user="$(id -un)"
current_shell="$(getent passwd "$account_user" | cut -d: -f7)"

if ! zsh_path="$(command -v zsh)"; then
  echo "Cannot configure the login shell: the package step did not install zsh." >&2
  exit 1
fi

# Both the attended installer and unattended preflight arrange sudo up front.
if ! grep -qxF "$zsh_path" /etc/shells; then
  printf '%s\n' "$zsh_path" | sudo -n tee -a /etc/shells >/dev/null
fi

if [[ "$current_shell" == "$zsh_path" ]]; then
  echo "✓ zsh is already the default shell"
  exit 0
fi

echo "==> Changing default shell to $zsh_path"
sudo -n chsh -s "$zsh_path" "$account_user"

current_shell="$(getent passwd "$account_user" | cut -d: -f7)"
if [[ "$current_shell" != "$zsh_path" ]]; then
  echo "✗ Login shell is still $current_shell; expected $zsh_path" >&2
  exit 1
fi

echo "✓ Log out and back in for the change to take effect."
