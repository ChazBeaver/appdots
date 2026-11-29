# Chaz's imports from ~/.bashrc
alias cl='clear'
alias h='history | grep '
# Directories
alias ..='cd ..'
alias ...='cd ../..'
alias ....='cd ../../..'
alias .....='cd ../../../..'
alias bd='cd "$OLDPWD"'
alias root='cd ~'
alias doc='cd ~/Documents'
alias pro='cd ~/Projects'
alias pic='cd ~/Pictures'
alias dow='cd ~/Downloads'
alias bak='cd ~/Backups'
# Actions
alias chx='chmod +x'
alias chax='chmod a+x'
alias 000='chmod -R 000'
alias 644='chmod -R 644'
alias 666='chmod -R 666'
alias 755='chmod -R 755'
alias 777='chmod -R 777'
# Applications
# Neovim belongs to the editor group; without it vim and vimdiff stay as installed.
if command -v nvim >/dev/null 2>&1; then
  alias v='nvim .'
  alias vim='nvim'
  alias vimdiff='nvim -d'
fi
alias tree='tree -C'
# alias fzf='fzf --layout=reverse --height=80%'
alias k='kubectl'
alias hr='herdr'
# Personal
alias rr='reporoot'
alias hp='home-pull'
alias hs='home-status'
alias hd='home-doctor'
