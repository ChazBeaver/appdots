# Appdots

A modular dotfiles system for managing application configurations across Linux and macOS.

Bash installers symlink configs into `$HOME` and `~/.config/`, install
OS-appropriate packages, and check drift with a built-in doctor. Linux package
setup targets Arch/Omarchy; macOS package setup uses Homebrew.

For complete terminal examples, see the [manual operations guide](MANUAL.md)
and [shell command reference](SHELL.md). They cover individual scripts,
repairs, installed helpers, shell functions, aliases, and their prerequisites.

---

## 📦 What's Inside

| Scope | Platform | What it manages |
|:------|:---------|:----------------|
| `active/shared/` | Both | Ghostty, Starship, Yazi, Zsh, Bash, Git, Herdr |
| `active/linux/` | Linux | Neovim (Linux), xdg-terminals |
| `active/macos/` | macOS | Neovim (macOS), AeroSpace, Rectangle preferences |

---

[INSTALL.md](INSTALL.md) is the full installer reference: profiles, package
managers, the unattended `--non-interactive` form, private logs, failures, and
recovery.

## 🛡 Commit guard

A pre-commit hook installed on every machine (it is in the `core` group)
checks each commit in every repository and blocks files that look like
secrets, by name (`.env`, private keys, `*.tfstate`, `.kube/config`) or by
content (GitHub, GitLab, AWS, AI-provider and other tokens, private keys). The
rules are plain lists under `active/shared/.config/git/hooks/patterns/`. A
deliberate override is `git commit --no-verify`. See
[MANUAL.md](MANUAL.md#git-guard-and-application-shortcuts).

## 🧩 Groups, profiles, and add-ons

Every application and config belongs to a group, and a machine installs a
profile (a list of groups) plus any add-on groups you ask for.

| Group | What it is | Part of |
|:------|:-----------|:--------|
| `core` | Zsh, Starship, fzf, eza, bat, tree, jq, yq, Git, ripgrep, Yazi, and their configs | `lite`, `full` |
| `editor` | Neovim, its build tools, and the Neovim config | `full` |
| `workstation` | Ghostty, Herdr, fonts, KeePassXC, LibreOffice, agents, toys, macOS apps and defaults | `full` |
| `devops` | kubectl, Terraform, Helm, k9s, Podman, Ansible, AWS CLI, GitHub CLI, ssh | add-on only |

```bash
./install.sh list           # show the menu
./install.sh lite           # shell essentials (headless box, Raspberry Pi)
./install.sh full           # the workstation install
./install.sh add devops     # add a group at any time
```

Add `--non-interactive` for the unattended run Setupdots uses.

To change what a group contains, edit `packages/groups.txt`: it is a plain
list of names, and moving an application to another group is moving one line.
`packages/profiles.txt` lists the groups in each profile. Packages install
with pacman, apt, or Homebrew; Omarchy is not required. Anything a package
manager does not carry is listed for you to install by hand. See
[INSTALL.md](INSTALL.md) for the details.

## 🚀 Quick Start

### Fresh machine (first time)

```bash
mkdir -p ~/Projects/home
git clone <repo-url> ~/Projects/home/appdots
cd ~/Projects/home/appdots
./install.sh full        # or: ./install.sh lite
```

There are three commands: `./install.sh` (install or change what is
installed), `./sync.sh` (re-link after a `git pull` or an edit), and
`./doctor.sh` (read-only health check).

`install.sh` records the profile, then runs these steps and `doctor.sh`:
1. **Backup** — renames any conflicting real files to `.bak`
2. **Packages** — installs the selected groups' missing programs via `pacman`/`yay` or `apt` (Linux) or `brew` (macOS)
3. **System tweaks** — applies the selected groups' OS-level settings from `system/<os>/`
4. **Sync** — symlinks the selected groups' configs into place

Bootstrap installs the machine's recorded selection, which is the `full`
profile unless `./install.sh` recorded another.

### After a git pull

```bash
./sync.sh
```

Idempotent — safe to run as many times as you like.

---

## 🗂 Backup Before Sync

```bash
bash scripts/backup.sh
```

Renames any real (non-symlink) files that sync would replace, appending `.bak`. Run this manually before your first sync on a machine with existing configs.

---

## 🔍 Diagnostics

Run all regression fixtures with `./test.sh`. The runner uses isolated test
data; it does not install packages or apply configuration to the desktop.
See [the manual](MANUAL.md#install-update-and-diagnose) for individual suites.

```bash
./doctor.sh
```

Runs six checks:

Every check follows the groups selected on this machine; a check that belongs to an unselected group reports that it was skipped.

- **`doctor/default-shell.sh`** — verifies the account login shell is the installed zsh and names the fix (`./install.sh reinstall`, or `chsh` where packages are not installed for you)
- **`doctor/symlinks.sh`** — verifies every symlink of the selected groups exists and points correctly, and that no link remains for an unselected group
- **`doctor/packages.sh`** — checks that every program the selected groups need is present, and separately reports undeclared top-level packages. Omarchy base/hardware manifests and Hyprdots package/plugin declarations establish ownership.
- **`doctor/git-guard.sh`** — verifies the commit guard is in force: Git's global hooks path points at the managed hooks, the pre-commit hook can run, and it has secret patterns to scan with
- **`doctor/herdr-integrations.sh`** — verifies each Herdr agent integration declared in `integrations/herdr.sh` is installed and still at the reviewed version (see [Herdr agent integrations](#-herdr-agent-integrations))
- **`doctor/omarchy-vendored.sh`** — verifies every stored Mac palette renders for Ghostty and Neovim; on Linux, also checks that every installed Linux palette has a Mac counterpart

Exit code is non-zero if drift is detected. Run `./sync.sh` to fix symlink
drift. For login-shell drift, run the applicable `system/<os>/*default-shell.sh`
script described in the [manual](MANUAL.md#packages-and-system-settings).

---

## 🔧 How It Works

### Scopes

Each `active/<scope>/` directory mirrors into your home using three sub-structures:

| Sub-path | What happens |
|:---------|:-------------|
| `active/<scope>/HOME/<bucket>/<file>` | Symlinked to `~/<file>` |
| `active/<scope>/.config/<entry>` | Symlinked to `~/.config/<entry>` |
| `active/<scope>/library/<path>` | Symlinked to `~/Library/<path>` (macOS only) |

`sync.sh` processes `shared/` first, then the OS-specific scope. Later entries win on conflict.

Ghostty explicitly launches the appdots-managed `ghostty-shell` helper. As a
defensive fallback, the managed interactive Bash configuration immediately
hands off to zsh if a terminal starts Bash before its launch configuration has
converged. An already-running shell process must be restarted once; all later
interactive sessions enter zsh automatically.

### Zsh modules

`~/.zshrc` loads `~/.dotfiles-env.sh` once, then sources `shared/*.sh`
alphabetically, followed by the current OS's `linux/*.sh` or `macos/*.sh`.
The module tree lives at `active/shared/HOME/zsh/zsh_modules/` and is linked
to `~/zsh_modules`.

| Module | Responsibility |
| --- | --- |
| `shared/00-function-registry.sh` | Function registration and the `fn` command palette; loads first. |
| `shared/git-core.sh` | Common Git safeguards, push/pull/stash commands, recent-commit diffs, and `gfn`. |
| `shared/git-branches.sh` | Branch creation, selection, review, merging, and cleanup. |
| `shared/git-repos.sh` | `gr*` operations on direct child repositories of a directory. |
| `shared/home-repos.sh` | `home-*` maintenance of installed repositories from `~/.dotfiles-env.sh`. |
| `shared/functions.sh` | General navigation, application, and utility functions. |
| `shared/fzf.sh` | Fuzzy finder settings, file/directory pickers, and history search. |
| Other shared modules | Aliases, editor/terminal defaults, history settings, and the prompt. |
| `linux/` and `macos/` | Platform-specific functions, aliases, environment, and plugins. |

Each public function keeps its `_ad_register` help immediately beside its
definition. Git and home modules share safeguards from `git-core.sh`; they
define commands at startup and perform repository operations only when called.
The `home-*` commands deliberately reread the repository registry on each call.
See [the shell reference](SHELL.md) for inspection and reload examples.

### bin/

Scripts in `bin/` are symlinked into `~/.local/bin/` with `.sh` stripped from the name, making them available as bare commands:

| Path | Symlinked as |
|:-----|:------------|
| `bin/shared/<script>.sh` | `~/.local/bin/<script>` |
| `bin/linux/<script>.sh` | `~/.local/bin/<script>` (Linux only) |
| `bin/macos/<script>.sh` | `~/.local/bin/<script>` (macOS only) |

### Themes on macOS

Omarchy owns themes on Linux. On macOS the `theme` command (`bin/macos/theme.sh`)
honours the same file contract for the apps appdots themes there, Ghostty and
Neovim, so both read their theme from `~/.local/state/omarchy/current/theme/`
on either OS and need no per-OS config. Nothing is downloaded on the Mac.

Herdr follows along too, with no generated file of its own. Its own config
already sets `theme.name = "terminal"` (see `~/.config/herdr/config.toml`
`[theme]`), which makes Herdr's UI colors mirror whatever ANSI palette its
host terminal (Ghostty) is currently rendering. Herdr only re-reads that
palette on a resize or `SIGWINCH` though, so `theme set` signals the attached
Herdr client after reloading Ghostty (`notify_herdr` in `theme.sh`, found by
walking the process ancestry for the nearest `herdr` client; a no-op outside
a Herdr pane). Herdr's per-color `[theme.custom]` overrides are left alone,
since there is no per-theme file to render them into.

| Piece | Where | Notes |
|:------|:------|:------|
| Palettes | `active/macos/.config/omarchy/themes/<slug>/colors.toml` | one file per theme, copied from the theme installed on Linux |
| Templates | `active/macos/.config/omarchy/themed/*.tpl` | verbatim copies of Omarchy's `ghostty.conf.tpl` and `neovim.lua.tpl` |
| Palette resolver | `bin/macos/omarchy-theme-color.sh` | verbatim copy of Omarchy's; needs Homebrew `bash` |
| Drift check | `doctor/omarchy-vendored.sh` | missing Mac counterparts or palettes/templates that cannot render both apps; intentional color differences are allowed |

```bash
theme list                 # available themes, * marks the active one   (Neovim: <leader>tt)
theme current              # active slug (fails if no theme has been set)
theme set catppuccin        # render ghostty.conf and neovim.lua, activate
theme pick                 # requires fzf; zsh alias: tt
```

To add a theme for the Mac, copy its `colors.toml` from `~/.config/omarchy/themes/<slug>/`
on Linux into a folder of the same name under the palettes directory. Only
six-digit hex colours are rendered, so a palette cannot inject anything into
the generated files. After a set, Ghostty's config is reloaded through System Events when run
inside Ghostty (macOS asks once to allow Ghostty under Accessibility);
Neovim re-applies immediately from `<leader>tt`, or on the next focus.

Every installed Linux theme with `colors.toml` should have a Mac counterpart,
including stock themes under `/usr/share/omarchy/themes`. Existing working
Mac palettes can retain their own colors. Doctor checks coverage and renders
both configs with the same code as `theme set`; it does not require byte-for-byte
matches with Linux palettes, resolver, or templates. It also checks stored
palettes on a Mac without Omarchy installed.

### system/

OS mutation scripts run by `./install.sh` in alphabetical order,
`system/shared/` first and then `system/<os>/`. They are never run by
`sync.sh`. The scripts are idempotent and safe to re-run, but are only
necessary when installing a machine. The installer runs a temp copy of each
script, so scripts that need the repo use the exported `APP_DOTS_DIR`.

| Path | Purpose |
|:-----|:--------|
| `system/shared/20-herdr-integrations.sh` | Install missing Herdr agent integrations |
| `system/linux/10-default-shell.sh` | Set zsh as default login shell |
| `system/macos/00-default-shell.sh` | Set zsh as default login shell |
| `system/macos/10-apply-defaults.sh` | Apply macOS system defaults |
| `system/macos/20-apply-symbolic-hotkeys.sh` | Configure keyboard shortcuts |
| `system/macos/30-dock.sh` | Dock layout and behavior |
| `system/macos/40-login-items.sh` | Login items |
| `system/macos/50-browser.sh` | Placeholder: prints a notice; does not change the default browser |

---

## 🪟 Herdr workspace layout

`herdr-workspace` (from `bin/shared/`) creates a workspace with the standard
two tabs: `chat` for the agent and `repo` for your shell.

| Key | Runs | Effect |
|:----|:-----|:-------|
| `prefix+shift+c` | `herdr-workspace new` | Prompts for a name (default: current directory), creates the workspace in the active pane's directory, names the tabs |
| `prefix+shift+l` | `herdr-workspace layout` | Adds the missing tabs to the current workspace, e.g. one herdr created for a worktree |
| `prefix+shift+w` | built-in `new_workspace` | Bare workspace with one unnamed tab |
| `prefix+ctrl+t` | `herdr-workspace worktree` | Prompts for a branch; creates a worktree with `chat` and `repo` tabs |
| `prefix+shift+t` | built-in `remove_worktree` | Remove a worktree through Herdr |
| `prefix+t` | `herdr-fzf worktree` | Picks an existing worktree; opens it and ensures `chat` and `repo` tabs |

`layout` only renames the first tab when it still has its default numeric or
empty label and the `chat` tab is missing. It preserves custom names and adds
only missing standard tabs, so it is safe to run twice. Change `FIRST_TAB` and
`EXTRA_TABS` at the top of the script to alter the layout.

Worktree creation and selection live in these Herdr shortcuts. Raw
`herdr worktree create/open` commands bypass the layout helper.
For local branching, review, and worktree-aware merges, see the
[local workflow](SHELL.md#a-local-branch-and-worktree-workflow) (`gbc`, `gbi`,
`gmi`, and `gmo`).

---

## 🤝 Herdr agent integrations

Herdr can show each pane's agent state (working, blocked, idle) for Claude
Code, Codex, and OpenCode. That needs a small session-start hook installed
into each agent's own config directory:

```bash
herdr integration install claude
herdr integration install codex
herdr integration install opencode
```

### Why this is an install script, not a symlinked config

- Herdr **generates** the hook files and stamps each with a
  `HERDR_INTEGRATION_VERSION`. Reinstalling or upgrading overwrites them, so
  committing them here would only drift from what herdr ships.
- The install also **merges entries into files appdots does not own**
  (`~/.claude/settings.json`, `~/.codex/config.toml`,
  `~/.config/opencode/tui.jsonc`) and writes absolute `$HOME` paths into them.

So the repo persists the *intent* instead: `integrations/herdr.sh` lists the
agents and the hook version that was last read and approved.

### How it behaves

| Piece | Behaviour |
|:------|:----------|
| `integrations/herdr.sh` | Declares `agent=version` pairs. The version is the reviewed pin. |
| `system/shared/20-herdr-integrations.sh` | Run by `./install.sh`. Installs integrations that are **missing** for agents on `PATH`. Never rewrites an existing hook. Skips agents not installed yet. |
| `doctor/herdr-integrations.sh` | Fails when a declared agent has no hook, when the installed version differs from the pin, or when herdr reports it has a newer hook than the one installed. |

### Why the pin matters

The hooks run with your user privileges at every agent session start, before
any permission prompt. As reviewed, they are harmless: they exit unless
launched inside a Herdr pane, then send pane id, agent name, session id, and a
state word to Herdr's local socket (`~/.config/herdr/herdr.sock`, mode 0600).
No network, no file writes beyond a temp copy of stdin. The pin exists so a
future herdr release cannot change that behaviour without you noticing.

### Upgrading a hook

When `./doctor.sh` reports a version mismatch or that herdr wants to upgrade:

1. Read the new hook. It is short. `herdr integration status` prints the path.
2. If herdr has not yet installed it: `herdr integration install <agent>`.
3. Update the pin in `integrations/herdr.sh` to the new version.
4. Re-run `./doctor.sh`.

### Installing an agent later

If Claude Code or Codex was not on the machine when `./install.sh` ran, the
integration is skipped. After installing the agent, run the system script directly:

```bash
./system/shared/20-herdr-integrations.sh
```

---

## 🔧 Environment

`./install.sh` creates or repairs `APP_DOTS_DIR` and the `appdots` alias in
`~/.dotfiles-env.sh` before any install step runs. `sync.sh` converges the
same file on later runs. This file is shared with hyprdots so both repos can
filter each other's package declarations from drift reports. Each personal
repo's installer registers its checkout with an exported `*_DIR` path here;
these entries are the installed-repository registry used by `home-pull`.

Personal repositories live at `~/Projects/home/<repo>` on every machine.
Only a subset may be installed; `~/.dotfiles-env.sh` records that installed
set. [ADR-0001](docs/adr/0001-personal-repository-layout.md) records the
directory convention and registry decision.

Bootstrap and sync create `~/Projects/home` if needed and create or repair
only this repo's `APP_DOTS_DIR` export and `appdots` alias in the registry.
They remove duplicate entries for those keys and preserve other repos'
entries. Create the parent before cloning, as shown in Quick Start; these
scripts register their current checkout and do not move it.

Make sure it's sourced in your shell rc:

```bash
# ~/.zshrc or ~/.bashrc
[ -f ~/.dotfiles-env.sh ] && source ~/.dotfiles-env.sh
```

The `appdots` alias drops you into the repo directory from anywhere.

---

## 🧭 Shell Function Palette

Run `fn` to browse the public appdots functions loaded on the current platform.
It includes functions defined in appdots' managed Zsh modules and skips system
functions and functions from other files. The palette searches function names,
groups, descriptions, usage, aliases, and former names.
Rows use short descriptions; full details stay searchable. Press `Ctrl-E` for
an explanation with an example for any function, `Ctrl-F` for its live
definition, or `?` for the help preview.
Enter inserts the function name into the prompt. It never executes a selection.
Use `fn` for functions, `gfn` for Git functions, and `fh` to find history.

```zsh
fn                  # browse everything
fn branch           # begin with a search
fn --list git       # printable, non-interactive view
fn --source gbs     # inspect one function
gfn                 # browse Git helpers with short descriptions
gfn push            # exactly match the clean push helpers
gfn --list          # print every Git helper, ordered by section
```

Git functions use consistent families: `gb*` operates on branches, `gr*`
operates across child repositories, and other Git operations use a compact
`g*` mnemonic.

| Former name | Current name | Purpose |
|:------------|:-------------|:--------|
| `dirgcm` | `grc` | Commit and push child repositories |
| `dirgpull` | `grp` | Fast-forward child repositories |
| `dirgpullr` | `grr` | Rebase child repositories |
| `repos-update` | `home-pull` (`hp`) | Pull installed personal repositories |
| `gbra` | `grs` | Audit child repository status |
| `gps`, `gpush` | `gpp` | Push the current branch |
| `gpull` | `gpl` | Pull the current branch |
| `stashpull` | `gsp` | Stash, pull, and restore work |
| `mm` | `gmm` | Merge `origin/main` into the current branch |
| `gbdiff` | `gdf` | List files changed across recent commits |
| `gbls` | `gbo` | List old remote branches |
| `gbcvm` | `gbv` | Compare the current branch with its base |
| `gfh`, `gbh` | `gfn` | Browse and search Git functions |
| `fd` | `fda` | Broad fuzzy directory search |
| `hf` | `fh` | Fuzzy history search |
| `list-functions` | `fn` | Browse appdots functions |

Aliases and former names are searchable in `fn`; the former names are
intentionally no longer callable.

---

## 🔄 Update Installed Repositories

Run `home-pull` (or `hp`, for "home pull") in Zsh to update the repositories
registered in `~/.dotfiles-env.sh`. It reloads the file on every invocation,
discovers its exported `*_DIR` paths, and fast-forwards each clean checkout
from the current branch's configured upstream. Duplicate paths are updated once; missing
checkouts are skipped. Failures are reported without stopping later updates,
and the command returns nonzero if any repository needs attention.

Opening a terminal no longer pulls repositories. `home-pull` does not
stash changes, rebase commits, or run installers/sync scripts. See
[manual repository updates](MANUAL.md#update-installed-repositories) for use
and recovery, or find it with `fn home-pull` / `gfn home-pull`.

After reviewing configuration changes, use `home-sync` to run each
installed repository's `./sync.sh`. Use `home-doctor` (`hd`) to run each
repository's `./doctor.sh` and check the installed machine. Both use the same
registry as `home-pull`, run from each repository root in registry order,
skip missing checkouts/scripts, and continue after failures. Any failed
script makes the command return nonzero; the summary counts all results.
Sync applies checked-out files, including uncommitted changes, and can reload
the desktop. These helpers do not pull or substitute installers for missing
scripts. Find them with `fn home-sync` / `fn home-doctor`.

Use `home-status` (`hs`) to inspect all registered checkouts without fetching.
It prints each branch and upstream, cached ahead/behind counts, and staged,
unstaged, and untracked file changes. Dirty and detached checkouts are valid
reports; unreadable/broken repositories count as failures, and later repos
are still checked. Run it before pulling or applying configuration changes.

---

## 📁 Repo Layout

```
appdots/
├── active/
│   ├── shared/          # Configs for all platforms
│   ├── linux/           # Linux-specific configs
│   └── macos/           # macOS-specific configs
├── bin/
│   ├── shared/          # Cross-platform scripts → ~/.local/bin/
│   ├── linux/           # Linux scripts          → ~/.local/bin/
│   └── macos/           # macOS scripts          → ~/.local/bin/
├── doctor/
│   ├── default-shell.sh       # Login-shell drift check
│   ├── git-guard.sh           # Commit guard (secret scan) is in force
│   ├── herdr-integrations.sh  # Herdr agent hook drift check
│   ├── packages.sh            # Package drift check
│   └── symlinks.sh            # Symlink drift check
├── integrations/
│   └── herdr.sh         # Declared Herdr agent integrations + reviewed versions
├── lib/
│   ├── backup.sh        # Backup helpers
│   ├── detect.sh        # OS detection
│   ├── herdr.sh         # Herdr integration status parsing
│   ├── items.sh         # Every linked item and its owning group
│   ├── link.sh          # Symlink creation logic
│   ├── log.sh           # Emoji logging helpers
│   ├── requirements.sh  # What each group needs on this package manager
│   └── selection.sh     # Groups, profiles, and this machine's selection
├── packages/
│   ├── groups.txt       # Applications by group (edit this list)
│   ├── profiles.txt     # Profiles as lists of groups
│   ├── names.tsv        # Command/package names that differ from the app name
│   ├── paths.tsv        # Which group owns each managed path
│   ├── linux/core.sh    # pacman / AUR install mechanics
│   ├── linux/apt.sh     # apt install mechanics (Debian, Ubuntu, Raspberry Pi OS)
│   └── macos/core.sh    # Homebrew install mechanics
├── system/
│   ├── shared/          # One-time setup scripts for all platforms
│   ├── linux/           # One-time Linux setup scripts
│   └── macos/           # One-time macOS setup scripts
├── scripts/
│   ├── install-steps.sh # The steps behind install.sh: backup + packages + system + sync
│   └── backup.sh        # Move conflicting real files aside (run by the install steps)
├── install.sh           # Install a profile, add or remove groups
├── doctor.sh            # Run all diagnostics
├── test.sh              # Run all isolated regression suites
└── sync.sh              # Symlink sync (run after git pull)
```

---

## 🔄 Relationship with Hyprdots

`appdots` and `hyprdots` are sibling repos. Both write their install path to `~/.dotfiles-env.sh` so each repo's `doctor/packages.sh` can filter out the other's declared packages from drift reports, preventing false positives. Hyprdots reads Appdots' declarations through `./install.sh --list`. Cross-platform command-line tools, including the `devops` group, belong here; Omarchy desktop packages belong in hyprdots. The same split applies to configuration: application configs that work on macOS and Linux alike (with Linux overrides under `active/linux/`) belong here, while Linux and Omarchy system settings such as Hyprland, the audio stack, Bluetooth, sleep hooks, and device rules belong in hyprdots.

Both repos share the same `lib/` architecture and shell conventions.

---

## 📜 License

MIT License
