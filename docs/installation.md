# Installing DevTools

DevTools can run directly from a cloned folder or be added to your user PATH so you can type `dev` from any terminal.

For a quick overview, see the [README](../README.md).

---

## Install from a zip

1. Download `dev-tools.zip` from the [latest release](https://github.com/Novenworks/dev-tools/releases/latest).
2. Extract it to a folder you want to keep, such as `C:\Tools`. DevTools runs from there.
3. Open PowerShell in the extracted `dev-tools` folder and run:

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1
```

Close and reopen PowerShell, then run `dev`.

To check the download, compare this with the `.sha256` file from the same release:

```powershell
Get-FileHash dev-tools.zip
```

To update, download the new zip and extract it over the same folder. Your settings are kept.

---

## Install with Git

`dev self update` can then install updates for you.

```powershell
git clone https://github.com/Novenworks/dev-tools.git
cd dev-tools
powershell -ExecutionPolicy Bypass -File install.ps1
```

Close and reopen PowerShell, then run:

```powershell
dev
```

The installer:

1. Detects the DevTools root from the script location
2. Checks that the folder is complete, and stops without changing anything when it is not
3. Warns about every other `dev` command it finds
4. Adds the DevTools root to your **User** PATH only, and leaves your other entries exactly as they are
5. Never modifies the system (Machine) PATH
6. Does not require admin privileges
7. Starts `dev` once to check that it works, and reports success only when every check passes

It does not create `config.json`. The guided setup does that the first time you run `dev`.

---

## macOS and Linux

Install [PowerShell 7](https://aka.ms/powershell) and Git, then:

```bash
git clone https://github.com/Novenworks/dev-tools.git
cd dev-tools
sh install.sh
```

This links `~/.local/bin/dev` to the DevTools folder. If that folder is not on your PATH, the installer prints the line to add to your shell profile. An existing `dev` that is not DevTools is never replaced.

---

## Requirements

- Windows with PowerShell 5.1 or later, or macOS or Linux with PowerShell 7
- Git and GitHub CLI (for full workspace features)

---

## Why `dev.cmd` is the global launcher

PowerShell may prefer `dev.ps1` over `dev.cmd` when both exist on PATH, which can trigger execution policy errors.

DevTools uses this architecture:

| File | Role |
| --- | --- |
| `dev.cmd` | Public global launcher on PATH |
| `dev-core.ps1` | Real PowerShell entrypoint (not on PATH directly) |

`dev.cmd` runs:

```cmd
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0dev-core.ps1" %*
```

There is no root-level `dev.ps1` in the repository.

---

## Run locally without installing

```powershell
git clone https://github.com/Novenworks/dev-tools.git
cd dev-tools
.\dev.cmd
```

Use `dev.cmd` to avoid execution policy friction even before global install.

---

## Alternative: `dev self install`

From an already-cloned folder:

```powershell
.\dev.cmd self install
```

Then close and reopen PowerShell and run:

```powershell
dev
```

### What `dev self install` does

1. Detects the DevTools installation root from the running script location
2. Verifies `dev.cmd` and `dev-core.ps1` exist
3. Checks whether that folder is already on your **User** PATH
4. Asks before continuing when another `dev` command exists
5. Adds the folder to your **User** PATH if needed
6. Never modifies the system (Machine) PATH
7. Runs the same checks as `install.ps1`

### Already installed

If DevTools is already on your user PATH, you will see:

```text
DevTools is already installed for your user account.
```

### Another `dev` command on PATH

If a different `dev` command already exists elsewhere, `dev self install` shows it and asks whether to continue.

The standalone `install.ps1` script warns about conflicts but still adds DevTools to your user PATH.

Check details with:

```powershell
dev self path
```

---

## Update

```powershell
dev self update
```

DevTools shows your version, the latest version, and what changed, then asks. It refuses to update a copy with local changes.

### Go back to an earlier version

After an update, DevTools prints the exact command for your copy. It looks like this:

```powershell
git -C "C:\path\to\dev-tools" reset --keep <previous-commit>
```

`--keep` stops instead of overwriting local changes. Your settings are not part of Git, so they stay.

---

## Uninstall from PATH

Remove DevTools from your user PATH without deleting the repository:

```powershell
dev self uninstall
```

This removes only the exact DevTools installation path. Other PATH entries are not changed.

Close and reopen PowerShell after uninstalling.

---

## Inspect PATH status

```powershell
dev self path
```

Shows:

- DevTools root directory
- Whether the root is on your user PATH (Yes/No)
- Resolved `dev` command path in the current session
- Resolved `dev.cmd` command path
- Whether `dev` appears to resolve safely to DevTools
- Conflicting `dev.ps1`, `dev.cmd`, or other `dev` commands earlier on PATH

---

## Execution policy

Do not change your global PowerShell execution policy for DevTools.

Use the installer:

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1
```

Or the launcher:

```powershell
.\dev.cmd
```

After global install, type `dev` — it routes through `dev.cmd` automatically.

---

## After installing

1. Close and reopen PowerShell
2. Run `dev`
3. Complete **Configure**
4. Run **Doctor**
5. Run **Clone** to download repositories

If `dev` does not work in a new shell, run `dev self path` for diagnostics.

See [commands.md](commands.md) for the full command reference.
