# Shell command reference

These are Appdots' public Zsh functions and aliases. Install with `./sync.sh`
and open a new Zsh terminal. Most interactive pickers require `fzf`; preview
commands may also use `bat` and `tree`. The startup modules source definitions
and settings; do not execute `functions.sh`, `alias.sh`, registry, completion,
history, environment, plugin-loader, or prompt modules with Bash.

To inspect just the shared functions in a minimal shell:

```zsh
zsh -f
source ~/Projects/home/appdots/active/shared/HOME/zsh/zsh_modules/shared/00-function-registry.sh
source ~/Projects/home/appdots/active/shared/HOME/zsh/zsh_modules/shared/functions.sh
for module in ~/Projects/home/appdots/active/shared/HOME/zsh/zsh_modules/shared/git-*.sh \
              ~/Projects/home/appdots/active/shared/HOME/zsh/zsh_modules/shared/home-repos.sh; do
  source "$module"
done
unset module
source ~/Projects/home/appdots/active/shared/HOME/zsh/zsh_modules/shared/fzf.sh
fn --list
```

Type `exit` to leave that inspection shell. Normal startup also loads the
current OS's modules. Repository aliases (`appdots`, `hyprdots`, `agentdots`,
`wikinotes`, `w`) come from each repo's installer and `~/.dotfiles-env.sh`.

## Discover and inspect

```zsh
fn                         # pick a command to insert into the prompt
fn branch                  # start with a search term
fn --list                  # printable list; no picker
fn --list --group git      # all Git families
fn --source gbs            # show the live definition
fn --help                  # full palette options
gfn                        # Git-specific guide/picker
gfn push                   # search Git help
gfn --list                 # printable Git guide
```

In `fn` and `gfn`, Ctrl-E prints an example and Ctrl-F shows the function
definition. Every example explains when to use the command, gives a
concrete invocation, and describes its effect. `fn` lists registered public
functions from appdots' managed Zsh modules; it skips system functions and
functions defined in other files. Neither key runs the selected function.
Enter still inserts its name into the prompt; add arguments before executing
it. `?` toggles detailed help.
Former names in the README are searchable metadata, not callable aliases.

## Navigation, files, and applications

Each row is an independent invocation. Missing paths/tools must be created
or installed first; `mkcd` and `notes` create their own target directories.

| Example | Result/prerequisite |
| --- | --- |
| `home` | Pick an immediate child of `~/Projects/home` and cd into it. |
| `home-sync` | Run each registered checkout's `./sync.sh` from its root. Apply checked-out config, including uncommitted edits; skip missing scripts and continue after failures. |
| `home-doctor` or `hd` | Run each registered checkout's `./doctor.sh` from its root. Skip missing scripts, check every available repo, and return nonzero if any doctor fails. |
| `work` | Linux: pick an immediate child of `~/Projects/work`. |
| `reporoot` or `rr` | Change to the root of the current Git checkout at any location. Linked worktrees and nested repositories use their own roots. Outside a checkout, report an error and keep the current directory. |
| `mkcd ~/Projects/home/scratch-example` | Create the directory and cd into it. |
| `fda ~/Projects` | Pick any directory under the supplied root (default: home). |
| `FD_MAX_RESULTS=5000 fda --all` | Search from `/`, excluding runtime trees and limiting results. |
| `fcd ~/Projects` | Pick a non-hidden directory under a root (default: current directory). |
| `fe .` | Pick a file and open it in Neovim. |
| `fh` | Pick from this shell's history and insert the command into the prompt. |
| `y ~/Downloads` | Open Yazi, then adopt its final directory when it exits. |
| `notes` | Open Yazi in `~/Documents/notes` on Linux or `~/Projects/work/notes` on macOS; this is separate from Wikinotes. |
| `note` | Create a Markdown note named for the current date and time (for example `2026-12-11_034507PM.md`) in the same notes directory (`$NOTES_DIR`) and open it in `$EDITOR`. |
| `todo` | Open the to-do list, `00-to-do-list.md`, from the same notes directory in `$EDITOR`; create it when missing. |
| `cx` | Launch the installed Codex CLI in `~/.codex`, then return; it takes no forwarded arguments. |
| `edit-zshrc` | Edit `~/.zshrc` via Vim (normally aliased to Neovim). |
| `printcolors` | Display terminal colors 0–255. |
| `cam` or `cam overlay` | Linux: call external `webcam-launch` in overlay mode; requires that helper, which this repo does not ship. |
| `edit-ghostty` | macOS: edit `~/Library/Application Support/com.mitchellh.ghostty/config`; this is a legacy path, while the managed config is `~/.config/ghostty/config`. Use `nvim ~/.config/ghostty/config` for the managed file. |

If an fzf preview is hidden, press `?`.
The generic Ctrl-Y binding copies the selection and keeps the picker open.
It tries `wl-copy`, `pbcopy`, `xclip`, then `xsel` until a copy succeeds.
One of those commands must be available with a working clipboard connection.
In pickers other than `fn` and `gfn`, Ctrl-E opens the selection with `vim`.
Ctrl-V opens the selection with `code`.

## Git functions

Run commands for one repository inside its Git checkout.
Commands that name `origin` require that remote to exist.
Remote operations need a working connection and any required authentication.
Examples with `main` require that branch to exist.
Replace `main` with the necessary base branch for your repository.

When you omit BASE, the helpers select local `main`, then `master`, then the
current branch. They use the first available branch in that order.
The optional TARGET in `gmo` uses the same order.
`gbv` selects the base name this way, then prefers its cached origin reference.

| Example | Effect |
| --- | --- |
| `home-pull` or `hp` | Pull installed personal repositories, which live under `~/Projects/home`. Read exported `*_DIR` paths from `~/.dotfiles-env.sh` and fast-forward clean checkouts from their upstreams. Skip missing paths, update duplicates once, and report failures while continuing. |
| `home-status` or `hs` | Print Git branch/upstream, cached ahead/behind counts, and staged/unstaged/untracked changes for each registered checkout. No fetching or index refresh; a dirty checkout is a successful report. |
| `grs ~/Projects/home` | Print clean or changes for each direct child repository, then summarize failures and skips. A clean checkout can still have unpushed commits. |
| `grp ~/Projects/home` | Fetch/prune and fast-forward each child repository; reports failures. |
| `grr ~/Projects/home` | Fetch/prune and rebase with autostash in each child repository. |
| `grc ~/Projects/home 'chore: clarify manual usage'` | **Stage all changes, commit, and push in every child repo**, using Git staging/commit and `gpp`. Clean checkouts still push existing commits. Use only when all those changes are intended. |
| `gpp` | Push the current branch to origin and set upstream tracking. |
| `gpl` | Pull `origin/<current-branch>` using the configured pull policy, regardless of the branch upstream. |
| `gsp` | Stash tracked changes, run `git pull` with the configured remote and branch, then restore the new stash. Untracked files stay in the checkout. |
| `gmm` | Fetch origin and merge `origin/main` into the current branch. |
| `gbc feature/my-change` | Create and switch to a branch from local main/master; optional second argument selects another local base. Requires a clean checkout. |
| `gbi` or `gbi feature/my-change main` | Review a local branch's committed changes: commits, diffstat, and full patch against local main/master or the second argument. |
| `gmi` or `gmi main` | Merge local main/master (or the argument) into the current topic branch. No fetch. |
| `gmo` or `gmo feature/my-change main` | Merge the current/named topic into local main/master or the second argument, using the target's worktree when already checked out. |
| `gdf` or `gdf 3` | List file names with net changes from `HEAD~1` or `HEAD~3` to `HEAD`. The selected ancestor must exist. |
| `gbl` or `gbl ~/Projects/home/appdots` | List local and origin branches without fetching. |
| `gbs` or `gbs ~/Projects/home/appdots` | Pick a branch and insert a switch command; it runs only when you accept the prompt. |
| `gbu main` | Check out main, then pull origin/main. A failed pull does not undo the branch switch. |
| `gbo` | Fetch all remotes, prune stale references, and list branches whose tip commit is over 30 days old. Exclude remote main and HEAD references. |
| `gbv main` | List committed file changes from the common ancestor of HEAD and cached origin/main, or local main if that remote reference is absent. |
| `gbp` | Fetch/prune remote refs and report local branches whose upstream is gone. |
| `gbr main` | Fetch all remotes, prune stale references, and report unmerged, merged, and missing-upstream local branches against local main. |
| `gbd main` | Fetch all remotes and prune stale references. Select merged local branches with Tab, then press Enter to put a deletion command at the prompt. |

The `gr*` directory argument defaults to the current directory. Only direct
children with their own `.git` directory/file are in scope, including linked
worktrees; ordinary directories inside a repository are skipped. Invalid
parent directories fail before any action. Each helper summarizes successes,
failures, and skips, and returns nonzero if any repository failed. A failure
in one child does not stop the other children from being processed.

`grc` keeps its stage/commit/push behavior. Missing origin, detached HEAD, or
an unfinished Git operation fails before staging that child. A commit failure
leaves staged work intact; a push failure leaves its commit intact. Re-running
on a clean checkout retries the push without creating an empty commit.
`grp` and `grr` fetch only when a child is detached, and refuse an unfinished
Git operation. `grs` reports Git status errors as failures rather than clean.

`gbd` offers only branches merged into the selected local base.
It excludes main, master, develop, trunk, the base, and branches checked out
in any worktree. Closing a terminal does not remove its worktree.
The function puts a quoted `git branch -d` command at the prompt for review.
A missing upstream alone does not make a branch eligible for deletion.
The command uses the base checkout when one exists.
Git can still refuse deletion if the configured upstream does not contain
the branch commits. Inspect that case before you continue.

`gbr` uses merge status to group branches, without an age limit.
Its merged list marks branches checked out in worktrees.
Both `gbr` and `gbd` compare against the selected local base after a fetch.
That fetch updates remote references; it does not update the local base branch.

`gbs` selects one branch and puts a switch command at the prompt.
An origin selection prepares a command to create a local tracking branch.
If that local branch already exists, select its local entry.
Check the prepared command before you run it.

For pull/merge failures, inspect `git status` in the affected repo. Resolve
conflicted files and use `git rebase --continue` or `git merge --continue`
as appropriate, or abort that operation with `git rebase --abort` / `git
merge --abort`. After failed `gsp`, inspect `git stash list` and `git stash
show -p 'stash@{0}'` before applying a saved stash yourself.
Previously staged changes can return as unstaged changes after `gsp`.

### A local branch and worktree workflow

`gbc`, `gbi`, `gmi`, and `gmo` operate locally without fetching or pushing.
`gmm` retains its existing fetch-and-merge behavior for origin/main.
Use Conventional Branch names such as `feature/my-change`,
`bugfix/tab-shortcuts`, or `chore/update-notes`.

New Herdr tabs start your normal Zsh shell without pulling repositories.
Run `home-pull` (or `hp`) explicitly when you want updates to installed personal
repositories; see [repository updates](MANUAL.md#update-installed-repositories).

For a separate worktree, use Herdr: press `Ctrl+Space`, then `Ctrl+T`, and
enter a branch name. It starts from the current branch's committed tip.
To select a different base explicitly, the existing helper also accepts:

```zsh
herdr-workspace worktree feature/my-change main
```

Herdr chooses the path and focuses a workspace with `chat` and `repo` tabs.
Use `chat` for the agent and `repo` for Git and tests. Both tabs start in the
new checkout; no agent is launched automatically. The original checkout stays
on its branch. For a branch in the current checkout instead, use
`gbc feature/my-change` from a clean checkout.

In the topic checkout, edit and test your change, then stage only the intended
files and make a Conventional Commit. For example, after editing `README.md`:

```zsh
git add README.md
git commit -m 'chore: clarify setup instructions'
gbi                 # review committed changes against local main/master
gmi                 # optional: bring newer local main/master commits into this branch
# Run the project's tests again if that merge brought in changes.
gmo                 # merge this topic back into local main/master
```

`gbi` reviews committed work; use `git diff` and `git diff --cached` before
committing. Local review can simply be reading `gbi`, running tests, and
choosing when to run `gmo`. A hosted PR/MR approval process can be added later.

`gmo` uses a fast-forward when possible and otherwise creates a merge commit
with a `chore: merge ...` subject. If the target branch is already checked out,
the merge runs in that checkout and your shell stays in the topic worktree.
If it is not checked out anywhere, this checkout switches to the target first.
From main, use `gmo feature/my-change` to name the topic explicitly. The branch
and worktree remain available after merging; cleanup is a separate action.

Creation/merges refuse unfinished Git operations and uncommitted files in the
checkouts they modify. `gmo` also checks the topic checkout, including untracked
files. Nothing is stashed automatically. If a merge conflicts, the error names
the checkout where you should run `git status`, resolve and `git merge
--continue`, or run `git merge --abort`.

`gmi` uses **local** main; the older `gmm` fetches **origin/main**.
Similarly, `gbi` always reviews against a local branch, while the older `gbv`
prefers origin's base when present. `gbu`, `gbp`, `gbr`, and `gbd` also use the
network. `gbl` and `gbs` list cached local and origin branches without fetching.

`gdf` follows the first parent for each step in `HEAD~NUMBER`.
Its output shows the net difference between the two commits.
A file that changed and then returned to its earlier contents is absent.
Both `gdf` and `gbv` exclude uncommitted changes.

Find these helpers with `gfn`, `gfn merge`, `gfn old`, or `gfn diff`. Merge
functions have their own `git/merge` group: `gmm` merges remote main, `gmi`
merges local main in, and `gmo` merges a branch out into main.

The picker shows one short description per row, without wrapping, usage
syntax, or former names. Search still covers full descriptions, usage, and
former names. Ctrl-E explains when and how to use the selected command, with
an example and its expected effect. For instance, the `gdf` explanation shows
`gdf 3` and explains that it lists net file changes between HEAD~3 and HEAD.
Ctrl-F prints the live function definition. `?` toggles a full-width preview
below the list. For full descriptions without the picker, use `gfn --list old`.

To load the updated functions and help display in an existing shell:

```zsh
source ~/zsh_modules/shared/00-function-registry.sh
for module in ~/zsh_modules/shared/git-*.sh ~/zsh_modules/shared/home-repos.sh; do
  source "$module"
done
unset module
```

The loop loads shared Git safeguards along with all Git and home workflows.
Reloading preserves other registered functions and removes retired `gps`,
`gbm`, `gml`, `gwc`, and `gwo` definitions from the shell. `gps` remains a
search term for `gpp`; removed names are not callable aliases.

## Shell aliases

| Examples | Expansion / effect |
| --- | --- |
| `cl`; `h sync` | Clear screen; search shell history for `sync`. |
| `..`; `...`; `....`; `.....` | Cd up 1, 2, 3, or 4 levels. |
| `bd`; `root` | Cd to previous directory; cd home. |
| `hp` | Run `home-pull` to pull installed personal repositories. |
| `hs` | Run `home-status` to inspect registered repositories without fetching. |
| `hd` | Run `home-doctor` to check installed configuration. `home-sync` has no short alias. |
| `doc`; `pro`; `pic`; `dow`; `bak` | Cd to Documents, Projects, Pictures, Downloads, or Backups under home. |
| `chx ./example.sh`; `chax ./example.sh` | Add execute permission for the default classes, or explicitly all users. |
| `v`; `vim README.md`; `vimdiff README.md MANUAL.md` | Neovim on the current directory, a file, or two files in diff mode. |
| `ls`; `la`; `tree .` | Eza listings/tree (requires `eza`); OS modules override the shared tree alias. |
| `k get pods`; `hr` | `kubectl get pods` (requires configured cluster access); start Herdr. |
| `matrix` | Linux: run `cmatrix -b -s -u 6`; exit with a key. |
| `here`; `tt` | macOS: open current directory in Finder; run `theme pick`. |

The numeric aliases apply permissions **recursively**. These examples target
only a disposable file; do not use them on a repo or your home directory:

```zsh
permission_example=$(mktemp)
000 "$permission_example"   # no permissions
644 "$permission_example"   # owner read/write; everyone else read
666 "$permission_example"   # everyone read/write
755 "$permission_example"   # owner write; everyone read/execute
777 "$permission_example"   # everyone read/write/execute
rm "$permission_example"
```

## Git aliases

These are subcommands (`git ss`, not `ss`). Inspect the installed list with
`git alias`. Commit examples assume you have intentionally staged changes.

| Examples | Meaning |
| --- | --- |
| `git alias`; `git econfig` | List aliases; edit global Git configuration. |
| `git s`; `git ss`; `git ssb` | Status; short status; short status with branch. |
| `git a README.md`; `git aa` | Stage one file; stage all changes. |
| `git co`; `git com 'chore: explain setup'`; `git coma 'chore: explain setup'` | Commit via editor; commit staged files with message; stage tracked changes and commit with message. |
| `git unstage` | Unstage all paths under the current directory, preserving working files. |
| `git uncommit` | Soft-reset one commit, keeping its changes staged; only use when intentionally rewriting local history. |
| `git cleandir` | Discard unstaged tracked-file changes under the current directory. |
| `git rb main`; `git rbi HEAD~3` | Rebase onto main; interactively rewrite the last three commits. |
| `git rba`; `git rbc`; `git rbs` | Abort, continue, or skip the current rebase step. Skipping drops that commit's changes. |
| `git pr` | Pull with rebase. |
| `git branches`; `git branchrename chore/manual-usage` | List all branches; rename the current branch. |
| `git remoteurl`; `git remotestatus` | Print origin URL; query origin's remote status. |
| `git unpushed`; `git lg` | Show commits not on remotes; decorated graph of recent commits. |
| `git todosfind`; `git todoscount`; `git todosnamefiles` | Find TODO/FIXME lines; counts per file; matching filenames. No matches returns nonzero. |
| `git difftool-s`; `git diff-s` | Open staged changes in the configured diff tool; print staged diff. |

Four stored aliases need special treatment:

- `reset` cannot override Git's builtin `reset`. `git reset` runs the builtin,
  not the configured `reset --hard HEAD` alias. To deliberately discard all
  tracked changes, the actual command is `git reset --hard HEAD`.
- `branchesdiffed`, `branchesundiffed`, and `totalcommits` contain PowerShell
  pipelines but are not shell aliases (`!` is missing). They do not work as
  intended in this config. Use these working terminal equivalents:

```bash
git branch --format='%(refname:short)' | grep -F indiff
git branch --format='%(refname:short)' | grep -Fv indiff
git rev-list --all --count
```

This reference covers Appdots' commands; third-party programs have their own
help. For installed script entrypoints and repair procedures, see
[MANUAL.md](MANUAL.md).
