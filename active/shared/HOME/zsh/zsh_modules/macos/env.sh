export KITTY_CONFIG_DIRECTORY="$HOME/.config/kitty"

# appdots links bin/shared/* and bin/macos/* into here (see sync.sh); without
# this the `theme` command and everything else there is "command not found".
[[ ":$PATH:" != *":$HOME/.local/bin:"* ]] && export PATH="$HOME/.local/bin:$PATH"

# Where notes live on macOS; the notes and note functions read it.
export NOTES_DIR="$HOME/Projects/work/notes"
