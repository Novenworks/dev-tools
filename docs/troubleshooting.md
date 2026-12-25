# Troubleshooting

Start with `dev doctor`. It checks the tools and settings DevTools needs and says how to fix what is missing.

## `dev` is not recognized

Close PowerShell and open a new window. A window that was already open does not know the new command.

Still not found? In the `dev-tools` folder, run:

```powershell
.\dev.cmd self path
```

It shows whether the folder is on your PATH and whether another `dev` command is in the way.

## PowerShell says that running scripts is disabled

Use the commands as they are written in this guide. This one installs DevTools without changing the rules on your computer:

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1
```

After that, `dev` works from any window.

## Git is not recognized

Install it from [git-scm.com](https://git-scm.com/downloads), open a new PowerShell window, and run `dev doctor`.

## You are not signed in to GitHub

Run `dev doctor` and follow the sign-in step, or run:

```powershell
gh auth login
```

## Sync skipped a project

It says why on the same line. The common reasons:

| Message | What it means | What to do |
| --- | --- | --- |
| local changes | You have changes that are not committed | Finish them, or save them with `dev backup` |
| local commits not pushed yet | Commits exist only on this computer | Upload them with `dev backup` |
| no longer exists | The branch was deleted on GitHub | `dev repos`, then **Repair broken upstreams** |

Every other state is explained in the [command reference](commands.md#classifications).

## Backup skipped a project

The project has a merge conflict, an unfinished merge or rebase, no current branch, a branch that was deleted on GitHub, or files that look like secrets. The message says which.

For a secret, add the file to `.gitignore` and run `dev backup` again. If the file is safe to share, commit and push it yourself once.

## The editor does not open

The command of your editor has to work in a terminal. Install it from inside the editor, or choose another one with `dev settings`.

## Status symbols look wrong

DevTools uses emoji in Windows Terminal and VS Code, and simple characters elsewhere. To always use simple characters:

```powershell
$env:DEVTOOLS_ASCII = '1'
```

## Settings are damaged

Run `dev configure`. DevTools keeps the damaged file next to the new one, so you can copy parts back.

## Vercel asks for a sign-in

`dev deploy` reads your token from the environment. A new window does not remember it. See [deployments](deployments.md#connecting-vercel).

## None of this helped

[Open an issue](https://github.com/Novenworks/dev-tools/issues/new/choose) and add what `dev self info` prints. Remove paths and names you do not want to share.
