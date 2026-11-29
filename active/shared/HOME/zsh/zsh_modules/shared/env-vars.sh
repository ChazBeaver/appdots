# Shared defaults; ~/.zshrc loads ~/.dotfiles-env.sh before the modules.
# Neovim belongs to the editor group; a lite machine falls back to vim or vi.
if command -v nvim >/dev/null 2>&1; then
  export EDITOR=nvim
elif command -v vim >/dev/null 2>&1; then
  export EDITOR=vim
else
  export EDITOR=vi
fi
export VISUAL="$EDITOR"
export TERM=xterm-256color
