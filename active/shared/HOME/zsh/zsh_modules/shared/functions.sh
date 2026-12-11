# ---------- home: fzf jump into ~/Projects/home (names only) ----------
home () {
  local base="$HOME/Projects/home"
  local choice
  [[ -d "$base" ]] || {
    echo "❌ Missing: $base"
    return 1
  }

  choice="$(
    for d in "$base"/*; do
      [[ -d "$d" ]] && basename "$d"
    done \
      | sort \
      | fzf \
          --height 60% \
          --reverse \
          --prompt='home> ' \
          --preview 'ls -la --color=always "$HOME/Projects/home/{}" | sed -n "1,120p"'
  )" || return 0

  cd "$base/$choice" || return 1
}

_ad_register home projects home 'Choose a home project; Select a directory directly below ~/Projects/home and change to it. Each installed repo also has a cd shortcut named after it (appdots, hyprdots, setupdots, agentdots, wikinotes, omarchy-theme-vault), defined in ~/.dotfiles-env.sh by its installer.' run '' \
    'When: You need to change to a project in ~/Projects/home.
The directory ~/Projects/home/appdots must exist for this example.
Example:
  home
Result: The fzf picker lists directories directly in ~/Projects/home.
The list excludes hidden directories.
Type part of a directory name to reduce the list.
Select appdots with the arrow keys.
Press Enter to change to ~/Projects/home/appdots.
The function uses ~/Projects/home as a fixed path.

Shortcuts: each installed repo's installer adds a cd alias with the repo's
name to ~/.dotfiles-env.sh, for example appdots or hyprdots. The other home
commands are home-pull (hp), home-status (hs), home-sync, and home-doctor (hd).'

cx() {
  local prev=$PWD
  cd ~/.codex && codex
  cd "$prev"
}

_ad_register cx apps cx 'Open Codex in ~/.codex; Start Codex from its configuration directory, then return to the original directory.' run '' \
    'When: You need to start Codex from its configuration directory.
The directory ~/.codex must exist.
Example:
  cx
Result: The function records the current directory.
It changes to ~/.codex and starts Codex there.
When Codex stops, the shell returns to the recorded directory.
Use cx without arguments.'

# Start a new timestamped note in the platform's notes directory.
note() {
  emulate -L zsh
  zmodload zsh/datetime

  local notes_dir="${NOTES_DIR:-}"
  [[ -n "$notes_dir" ]] || {
    echo "❌ NOTES_DIR is not set"
    return 1
  }
  mkdir -p "$notes_dir" || return 1

  # One clock reading names the file and writes its heading. The name is
  # year-first so files sort by date, with seconds so each note gets its
  # own file; the heading inside carries the date as written.
  local now=$EPOCHSECONDS name heading file
  strftime -s name '%Y-%m-%d_%I%M%S%p' $now
  strftime -s heading '%m/%d/%Y %I:%M %p' $now
  file="$notes_dir/$name.md"

  [[ -e "$file" ]] || printf '# %s\n\n' "$heading" > "$file" || return 1

  # "+" opens at the last line, below the heading.
  "${EDITOR:-vi}" + "$file"
}

_ad_register note projects note 'Start a new note; Create a Markdown file named for the current date and time in the notes directory and open it in the editor.' run '' \
    'When: You need to write a new note immediately.
Example:
  note
Result: At 3:45:07 PM on December 11, 2026 the function creates
2026-12-11_034507PM.md in the notes directory.
That directory is ~/Documents/notes on Linux.
On macOS it is ~/Projects/work/notes.
The file starts with the heading "# 12/11/2026 03:45 PM".
The editor opens the file with the cursor below the heading.
Each note gets its own file, and the names sort by date.
Use notes to browse existing notes.'

# Open the to-do list kept in the platform's notes directory.
todo() {
  emulate -L zsh

  local notes_dir="${NOTES_DIR:-}"
  [[ -n "$notes_dir" ]] || {
    echo "❌ NOTES_DIR is not set"
    return 1
  }
  mkdir -p "$notes_dir" || return 1

  # One fixed name, so the function and the desktop shortcut always open
  # the same file; "00-" sorts it above the dated notes.
  local file="$notes_dir/00-to-do-list.md"
  [[ -e "$file" ]] || printf '# To-do\n\n' > "$file" || return 1

  "${EDITOR:-vi}" "$file"
}

_ad_register todo projects todo 'Open the to-do list; Open 00-to-do-list.md from the notes directory in the editor, creating it when it is missing.' run '' \
    'When: You need to read or change your to-do list.
Example:
  todo
Result: The editor opens 00-to-do-list.md from the notes directory.
That directory is ~/Documents/notes on Linux.
On macOS it is ~/Projects/work/notes.
The function creates the file with a "# To-do" heading if it is missing.
Keep the file under that name so todo continues to find it.
Use notes to browse the other files in Yazi.'

reporoot() {
  emulate -L zsh
  local checkout_root

  checkout_root="$(git rev-parse --show-toplevel 2>/dev/null)" || {
    print -u2 -r -- "Not inside a Git checkout: $PWD"
    return 1
  }
  builtin cd -- "$checkout_root"
}

_ad_register reporoot projects reporoot 'Go to the Git checkout root; Change to the root of the current repository or linked worktree.' run rr \
    'When: You are in ~/Projects/home/example/src.
The repository root is ~/Projects/home/example.
Example:
  reporoot
Result: The shell changes to ~/Projects/home/example.
Git supplies the root path for the current checkout.
In a linked worktree, the function returns to the root of that worktree.
In a nested repository, it returns to the root of that repository.
It works with Git checkouts at any location.

Use rr to run the same function.
Outside a Git checkout, the function reports an error.
The shell keeps its current directory if Git cannot find a root.'

edit-zshrc() {
    vim $HOME/.zshrc
}

_ad_register edit-zshrc utilities edit-zshrc 'Edit Zsh startup configuration; Open ~/.zshrc with vim, which appdots maps to Neovim.' run '' \
    'When: You need to change the Zsh startup configuration in ~/.zshrc.
Example:
  edit-zshrc
Result: The function opens ~/.zshrc with vim.
In the managed shell, the vim alias selects Neovim.
Make the necessary changes in the editor.
Save the file with :w.
Close the editor with :q.
Open a new terminal session to use the new startup configuration.'

# Make a Dir and Jump to it Immediately
mkcd() {
  mkdir -p "$1" && cd "$1"
}

_ad_register mkcd projects 'mkcd DIRECTORY' 'Make and enter a directory; Create any missing parent directories, then change to the supplied path.' run '' \
    'When: You need to make a directory and change to it.
Example:
  mkcd ~/Projects/example
Result: The function makes ~/Projects/example if it does not exist.
It also makes the necessary parent directories.
The shell then changes to that directory.
If the directory already exists, the shell changes to it.
If mkdir fails, the shell stays in the original directory.
Use quotes for a path with spaces, for example: mkcd "example project".'

# Yazi launch and Change Directory when closed
y() {
  tmp="$(mktemp -t yazi-cwd.XXXXXX)"
  yazi "$@" --cwd-file="$tmp"
  if cwd="$(cat "$tmp")" && [ -n "$cwd" ] && [ "$cwd" != "$PWD" ]; then
    cd "$cwd"
  fi
  rm -f "$tmp"
}

_ad_register y apps 'y [PATH]' 'Browse and change directory; Open Yazi and change the shell to the final directory that Yazi reports.' run '' \
    'When: You need to use Yazi to select the next directory for the shell.
Example:
  y ~/Downloads
Result: The function opens Yazi at ~/Downloads.
Use Yazi to change to the necessary directory.
Close Yazi when you are ready to return to the shell.
The function reads the final directory path from Yazi.
The shell then changes to that directory.
Use y without a path to start in the current directory.'

# Print a list of Colors for testing
printcolors() {
  for i in {0..255}; do print -P "%F{$i}Color $i%f"; done
}

_ad_register printcolors utilities printcolors 'Show terminal colors; Print color numbers from 0 through 255 in their corresponding text colors.' view '' \
    'When: You need a color number for terminal text.
Example:
  printcolors
Result: The function prints color numbers from 0 to 255.
Each line uses the color that its number identifies.
Find the necessary color in the output.
Use its number in a terminal setting that accepts a color number.
The terminal theme can change the colors that these numbers show.'
