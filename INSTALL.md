# Installing Appdots

`./install.sh` is the one entry point, by hand or from Setupdots. It records
what to install, then backs up conflicting files, installs packages, applies
system scripts, registers the checkout, links configs, and finishes with
`doctor.sh`. There is no separate bootstrap script any more.

```bash
./install.sh list              # show the profiles and groups
./install.sh lite              # install a profile (lite or full)
./install.sh add devops        # add a group to what is already installed
./install.sh remove devops     # stop managing a group
./install.sh lite add devops   # both at once
./install.sh reinstall         # install again whatever is already selected
./install.sh check lite        # prerequisite check only; changes nothing
```

Run from a terminal, these ask for your sudo password once, up front, and keep
that authorization alive until the install finishes. Nothing is asked where no
packages are installed.
Add `--non-interactive` to any of them for a fully unattended run, which is
also what Setupdots uses: the same selection, never a prompt, stdin closed, and
a private log. It needs sudo that works without a password where packages are
installed; Setupdots' `scripts/unattended-sudo.sh` can grant and remove that.
`./install.sh` with no arguments prints this help and installs nothing. The
option forms used below (`--profile`, `--with`, `--without`, `--list`,
`--check`) mean the same as the words and stay valid; `--list` prints the
tab-separated form for other programs.

## Profiles, groups, and add-ons

What gets installed is chosen by name; the names live in plain lists:

| File | Holds |
| --- | --- |
| `packages/groups.txt` | Every application under a `[group]` heading. Move a line to move an application. |
| `packages/profiles.txt` | Each profile as a list of groups: `lite = core`, `full = core editor workstation`. |
| `packages/names.tsv` | Only the applications whose command or package name differs per package manager. |
| `packages/paths.tsv` | Which group owns each managed config, bin script, and system script. |

- `lite` is the `core` group: the shell essentials for any machine, including
  a headless one.
- `full` is everything except `devops`: `core`, `editor`, and `workstation`.
  It is the default.
- Any group can be added to or taken away from a machine by name, for example
  `./install.sh add workstation` or `./install.sh remove editor`. `devops` is
  never part of a profile; it is only ever added by name.

A profile name (`./install.sh lite`) starts a fresh selection. `add` and
`remove` adjust the selection already recorded on the machine, so add-ons
accumulate. `remove`
unlinks that group's configs and stops checking it; it does not uninstall
packages. An unknown profile or group stops with exit 2 before any link,
package, or the selection changes (a private run log is still written). Naming
the same group in `--with` and `--without` is rejected. The selection is recorded in `$XDG_STATE_HOME/appdots/selection`
(outside Git); `sync.sh` and `doctor.sh` follow it. A machine with no record is
treated as `full`, so existing installations behave as before.

`--list` prints tab-separated rows that callers can rely on: `default`,
`profile NAME groups`, `group NAME applications`, and `packages BACKEND names`.

## Package managers and other systems

Appdots does not need Omarchy. It installs with pacman (Arch, Omarchy), apt
(Debian, Ubuntu, Raspberry Pi OS), or Homebrew (macOS), and on any other Linux
it links configs and reports what to install.

`--packages install` uses the machine's package manager and installs only
requirements that are not already present. A requirement
with a command counts as present when that command is on `PATH`, however it
got there: macOS's own `git`, for example, is not replaced by Homebrew's.
`ssh` is only ever checked, never installed. `--packages
check` installs nothing: it links the selected configs, runs no system script,
needs no sudo, and leaves it to `doctor.sh` to name each missing program.

**apt.** Package names that differ on Debian are in the `apt` column of
`packages/names.tsv`. Packages are installed one at a time so a name a release
does not carry cannot block the others. Debian calls two commands `batcat` and
`fdfind`; the installer links them as `bat` and `fd` in `~/.local/bin`. An
application marked `manual` in the `apt` column has no apt package (for
example yazi, kubectl, terraform, helm, k9s, ghostty): it is reported, and the
run stays incomplete until you install it by hand and `./doctor.sh` passes.
The apt names have not yet been verified on a real Debian system.

**No supported package manager.** On a Linux with neither pacman nor apt,
`check` is the default, and asking for `install` fails with exit 4 before any
link, package, or selection change. After such a run the installer exits
nonzero while any requirement of the selected groups is missing: install those
with the system's package manager, set zsh as the login shell
(`chsh -s "$(command -v zsh)"`), and rerun `./doctor.sh`. Requirements without a command to look for (zsh plugins) are
listed as unverifiable rather than failed. Debian-based systems ship an older
Neovim; the check prints the version found so you can confirm it suits the
`editor` group's config.

## Platform prerequisites

The prerequisites below apply to install mode on a supported package manager.

- **Arch/Omarchy Linux:** prepare a complete system update and any required
  reboot before starting. Use Omarchy's supported updater on Omarchy, or a
  complete `pacman -Syu` on other supported Arch systems. The installer checks
  the existing package database for known pending updates, Omarchy's reboot
  marker, kernel mismatch, and a replaced running Hyprland executable. A clear
  cached database does **not** establish that remote repositories are current.
- **macOS:** install Homebrew and Python 3 first, prepare non-interactive
  administrative access for casks, and set zsh as the login shell. Homebrew's
  formula/cask installations and `brew update` failures propagate.
- Both platforms require Git, sudo, a writable home directory, and network
  access for packages. Linux checks authorization for the selected groups' missing pacman packages
  and any required login-shell change. Future declared AUR packages require yay.

In unattended mode, Linux package additions use the existing sync databases;
they never run `pacman -Sy`, an OS updater, or a reboot. Privileged operations
use `sudo -n`, and yay receives non-interactive sudo flags. Setupdots must own
the preceding full update/reboot sequence before it can coordinate this path.
A manual `./install.sh` run on pacman performs a complete supported update and
stops on update failure instead of refreshing the database alone.

This entrypoint covers Appdots' existing responsibilities and existing doctor
checks. It does not yet implement the separately planned Git identity workflow,
font ownership changes, or a full machine reproduction claim.

## Calling contract

```bash
./install.sh --list
./install.sh --check [--profile NAME] [--with GROUP] [--without GROUP] [--packages install|check]
./install.sh --non-interactive [the same selection options]
# Optional parent directory for this run's private logs:
./install.sh --non-interactive --log-dir /path/outside/git/install-logs
./install.sh --help
```

`--check` evaluates the requested selection without recording it.

Run as the intended user, not root. Python 3 is required for this entrypoint.
`--check` runs prerequisites only, without registration, installation, or log
files. It is not a simulation of package resolution or a guarantee of eventual
success. A normal run checks prerequisites again, then installs and verifies.
There is no automatic rollback: after a failure, inspect the log, resolve the
reported prerequisite or drift, and rerun. Successful stages are not skipped
based on a past receipt.

The installer runs stages with stdin closed and no controlling terminal,
disables Git/SSH credential prompts, and stops at the first failed stage.
It never asks for a sudo password or grants privileges. Prepare required Git
credentials, SSH host keys, and non-interactive privilege access before calling
it. A terminal's cached sudo authorization may not apply to a detached process.

Logs default to `$XDG_STATE_HOME/appdots/install-logs/run-*/`, or
`~/.local/state/appdots/install-logs/run-*/`. The printed run directory is
private (0700); `output.log` and `result.json` are private (0600). Keep custom
log directories outside Git. The JSON records the repository, overall exit
code, the requested selection, and each attempted stage's exit code. It is a troubleshooting record,
not proof that later configuration still matches. No environment dump or
shell tracing is enabled. A lock prevents concurrent runs of this repository.

Exit zero means all stages passed. Child failures retain their nonzero exit
status. The entrypoint itself uses 2 for invalid arguments, 3 for a detected
reboot/session-restart prerequisite, 4 for missing prerequisites, 75 for an
already-running installer, and 130/143 for interruption. Other failures are
nonzero; callers must never interpret an unrecognized nonzero value as success.
A failure before log creation is reported on stderr and may have no run record.

Personal files and browser bookmarks are outside this installer. Their transfer
and import remain a separate future Setupdots project milestone.
