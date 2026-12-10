# Appdots agent instructions

Appdots is the application-config layer for Linux and macOS: shell, Ghostty,
Neovim, Git, Yazi, Starship, Herdr, and a declared application list, all
symlinked into `$HOME` by `sync.sh`. Everything is organised into groups, and
a machine installs a profile (a list of groups) plus optional add-on groups,
so the same checkout serves a full desktop, a Mac, or a lite Raspberry Pi.
`README.md` explains the layout, scopes, and groups; this file covers only
what an agent must do differently here.

## Boundaries

- Managed application configs live under `active/<scope>/` and `bin/<scope>/`
  and map to fixed places in `$HOME` (see README "Scopes"). Installer code,
  tests, and documentation support those scopes. Appdots owns application
  configs meant to work on macOS and Linux alike; `active/linux/` holds only
  Linux overrides of those same applications. Linux and Omarchy system
  settings (Hyprland, the Omarchy shell, the audio stack, Bluetooth, sleep
  hooks, device rules) belong to hyprdots, even when they configure a single
  program; global agent rules and portable skills belong to
  agentdots. Repository procedures belong in `.agents/skills/`.
- The global commit guard (`active/shared/.config/git/hooks/pre-commit` and
  its `patterns/` lists) protects every repository on the machine, most of
  which are public. Keep it in the `core` group, keep it failing closed when
  patterns are missing, and add a case to `tests/git-guard.sh` with any new
  rule. Never use `--no-verify` yourself, and never weaken a rule to get a
  commit through; report the match instead.
- Never commit secrets, credentials, browser or password-manager state, or
  shell history. `.gitignore` already lists the known ones; extend it before
  adding a new config directory.
- Do not commit or push unless asked. Leave changes in the working tree and
  offer a Conventional Commit message labeled with the repository name.

## Verify every change

```bash
./test.sh       # run every isolated regression fixture; no desktop changes
./sync.sh       # relink the selected groups after adding, moving, or renaming a managed file
./doctor.sh     # symlinks, requirements, login shell; must end with "All checks passed"
./install.sh list     # read-only: the profiles, groups, and their applications
```

`MANUAL.md` describes the individual suites and diagnostic checks. Fixture
tests validate behavior in isolation; doctor checks the installed machine.

`./install.sh` installs packages and changes system settings; `system/`
scripts run from it and never from sync. Do not run an install (`./install.sh`
with a profile, `add`, `remove`, or `reinstall`) to test a change;
`./install.sh list` and `./install.sh check` are read-only.

Three commands are meant for the user: `install.sh`, `sync.sh`, `doctor.sh`.
Everything else that runs lives under `scripts/` (the install steps, backup)
and is called by those. Do not add another top-level script; extend one of
the three.

## Where a change goes

- Cross-platform config goes in `active/shared/`; OS-only config in
  `active/linux/` or `active/macos/`. A file in an OS scope overrides the
  shared one, so never keep two copies when one scope-specific override
  will do.
- Shell behavior lives in `active/shared/HOME/zsh/zsh_modules/<scope>/`.
  A public function is registered with `_ad_register` immediately after its
  definition so `fn` and `gfn` can find it; a renamed function keeps its
  former name in the registry's legacy field rather than as a callable alias.
- Scripts in `bin/<scope>/` are linked to `~/.local/bin/` with `.sh`
  stripped, so name them for the command they become.
- Applications go in `packages/groups.txt`, one name per line under a
  `[group]` heading. Never add a package to `packages/<os>/core.sh`; those
  scripts are install mechanics and read the lists. Add a row to
  `packages/names.tsv` only when the command or a package-manager name
  differs from the application name.
- Declare every program a group needs, including ones Omarchy's base already
  ships (fzf, eza, git): a lite machine has no Omarchy to provide them, and
  installation skips whatever is already present. Do not declare a program
  that hyprdots declares; one repository owns each program.
- Every new managed path (a config under `active/`, a `bin/` script, a
  `system/` script) needs a row in `packages/paths.tsv` naming its group.
  `tests/groups.sh` fails otherwise, and sync refuses to link an unmapped path.
- Profiles are lists of groups in `packages/profiles.txt`. `full` is the
  default and must keep installing what a workstation needs; `devops` is an
  add-on that no profile includes. Ask before changing what `lite` or `full`
  contain or which groups are add-ons.

## Groups and the applied selection

- A machine's selection (profile, added groups, removed groups) is recorded
  outside Git in `$XDG_STATE_HOME/appdots/selection`. No record means `full`.
  `sync.sh`, `scripts/backup.sh`, `scripts/install-steps.sh`, and every doctor check read it, so
  anything new that links, installs, or verifies must go through
  `lib/selection.sh`, `lib/items.sh`, and `lib/requirements.sh` instead of
  walking `active/` or listing packages itself.
- Only `./install.sh --non-interactive` writes the selection: with no options
  it records the current one (`full` when there is none), and `--profile`,
  `--with`, or `--without` change it. `--check` and `--list` never write it.
  Do not edit the record by hand or change it on the working machine to test
  something; fixtures set `APPDOTS_SELECTION_FILE`.
- The `core` group must work without the others: guard anything in shared
  shell modules or the Git config that calls a program from another group
  (Neovim, Herdr, Ghostty).
- Appdots must work without Omarchy. Packages install through pacman, apt,
  or Homebrew (`lib/requirements.sh` picks the backend); never call `omarchy`
  or assume its base packages outside a branch that detected it. A new
  application needs its apt name checked too: add it to the `apt` column of
  `packages/names.tsv` when it differs, or mark it `manual` when apt has none.
- On a Linux with neither pacman nor apt the package mode is `check`: configs
  are linked, nothing is installed, no system script runs, and doctor names
  what is missing. Keep that path free of sudo and package-manager calls.
- A manual install asks for sudo once through `lib/sudo-once.sh`; the
  unattended form (`--non-interactive`) must never prompt and must stop with
  exit 4 when a privilege is missing. Do not add a prompt to the unattended
  path or a password to any file.
- `./install.sh` is the single entry point. The word forms (`lite`,
  `add devops`, `list`, `check`) and the option forms are one parser; a manual
  run and `--non-interactive` must keep doing the same thing apart from
  prompting. Do not add a second way to install.

## Code conventions

- Bash with `set -euo pipefail` and `IFS=$'\n\t'`; log through `lib/log.sh`
  helpers rather than bare `echo`. `lib/` files are sourced, never executed.
- Every `doctor/*.sh` is a standalone read-only check that exits non-zero
  on drift and names the command that fixes it.
- Prefer zsh-portable constructs in shell modules; the managed Bash config
  exists only to hand off to zsh.
