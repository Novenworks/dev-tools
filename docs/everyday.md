# Everyday use

Five situations and the commands that get you through them. Every screen below was recorded on Windows with a small demo workspace.

## You come back and others kept working

```powershell
dev sync
dev status
```

`dev sync` brings every project you left clean up to date. `dev status` then lists only the projects that need you, and why.

![dev status lists three projects that need attention: unsaved changes, a commit that is not on GitHub, and a branch that was deleted](screenshots/status.png)

A plain `git pull` in every folder does not tell you this. For the same seven projects it prints:

![git pull says Already up to date five times and never names a project](screenshots/pull.png)

Two of the projects that are "already up to date" hold work that exists only on that computer.

## You switch computers

Before you leave:

```powershell
dev backup
```

It shows every file and every commit that exists only on this computer. Nothing is uploaded until you agree. A project with a merge conflict or with new files that look like secrets is skipped, with the reason.

![dev backup lists one new file and one saved commit, then asks](screenshots/backup.png)

On the other computer, `dev clone` downloads the projects that are missing and `dev sync` updates the rest.

## Your pull request was merged

GitHub deleted the branch, and your copy is still on it. The next `git pull` fails with a message about a ref that was not fetched.

```powershell
dev repos
```

Choose **Repair broken upstreams**. DevTools checks that nothing on the branch is missing from main, shows what it will do, and asks. If something would be left behind, it refuses.

![DevTools finds the deleted branch, shows the safety checks, and moves the project back to main](screenshots/repair.png)

The old branch stays on your computer. **Branch cleanup** in the same menu removes it later, if Git can prove that it was merged.

## You return to an old project

```powershell
dev summary docs-site
dev start docs-site
```

`dev summary` shows the last commits and what was never finished. `dev start` opens the editor, the dev server, and the docs together. A command that comes from the project is shown to you first and runs only if you agree.

![dev start opens the editor, then shows the command it would run and asks](screenshots/start.png)

You do not need the exact name. `dev open docs` finds it too.

## You have something to show

```powershell
dev publish client-portal
```

It takes a project online one question at a time: save your changes, create a private repository if there is none, upload, and open a pull request. Say no at any point and it stops there.

![dev publish lists the file it will save and asks for a description](screenshots/publish.png)

## More

- Pin the projects you use most with `dev favorites`.
- Keep work and personal projects apart with `dev workspace`.
- Give a project its own editor, dev server, and notes with `dev profile`. See [configuration](configuration.md#project-settings).
- Add your own commands with [plugins](plugins.md).
- See the [command reference](commands.md) for everything else.
