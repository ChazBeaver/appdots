# ------------------------------------------------------------
# Linux Zsh Plugins (package-manager installed)
# Loads only if packages exist
# ------------------------------------------------------------

# Guard: only run in interactive shells
[[ -o interactive ]] || return

# -----------------------------
# zsh-autosuggestions
# -----------------------------
# Arch installs under /usr/share/zsh/plugins; Debian-based systems (a
# Raspberry Pi, for example) use /usr/share/zsh-autosuggestions.
ZSH_AUTOSUGGESTIONS_FILE=""
for _candidate in \
  /usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh \
  /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh; do
  if [[ -r "$_candidate" ]]; then
    ZSH_AUTOSUGGESTIONS_FILE="$_candidate"
    break
  fi
done
unset _candidate

if [[ -n "$ZSH_AUTOSUGGESTIONS_FILE" ]]; then
  source "$ZSH_AUTOSUGGESTIONS_FILE"

  # nicer defaults
  ZSH_AUTOSUGGEST_STRATEGY=(history completion)
  ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg=#666666'
fi
