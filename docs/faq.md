# DevTools FAQ

Common questions about DevTools. For installation, see [installation.md](installation.md). For commands, see [commands.md](commands.md).

---

## General

**What is DevTools?**  
A PowerShell CLI for managing local GitHub workspaces — clone, update, check status, open projects, and back up changes from one menu.

**Who is it for?**  
Developers, freelancers, students, and builders who work across multiple repositories.

**What version is current?**  
See the `VERSION` file in the repository.

---

## Installation

**How do I install DevTools?**

```powershell
git clone https://github.com/Novenworks/dev-tools.git
cd dev-tools
powershell -ExecutionPolicy Bypass -File install.ps1
```

Close and reopen PowerShell, then run `dev`.

**Why do I need to reopen PowerShell?**  
PATH changes apply to new shell sessions. The installer updates your user PATH; existing windows keep the old PATH.

**Why use `dev.cmd` instead of running a `.ps1` file directly?**  
PowerShell may prefer `dev.ps1` over `dev.cmd` on PATH, which can trigger execution policy errors. DevTools uses `dev.cmd` as the global launcher.

---

## Usage

**Does DevTools replace Git?**  
No. DevTools wraps common Git and GitHub CLI workflows. You still use Git underneath.

**Does it work with private repositories?**  
Yes, when you are signed in to GitHub CLI with access.

**Does it work on macOS or Linux?**  
Yes, with PowerShell 7. See [installation.md](installation.md#macos-and-linux). Windows comes first.

**What is the difference between backup and publish?**  
Backup saves unfinished work in all your repositories at once, with one shared message. Publish takes one project online with a message you write, creates the repository if needed, and can open a pull request.

**Why does `dev start` ask before running a command?**  
The command comes from the project, and a project you cloned could contain anything. DevTools shows it once, remembers your answer, and asks again only if the command changes.

**Is backup safe?**  
Yes. Backup lists the files and asks for confirmation before committing or pushing. Repositories that are not safe to back up are skipped with a reason.

**Why did backup skip my repository?**  
It has conflicts, an unfinished merge or rebase, no current branch, a branch that was deleted on GitHub, or files that look like secrets. The message says which. For a secret, add the file to `.gitignore` and run backup again. If the file is safe to share, commit and push it yourself once.

**Do I need Node.js?**  
No. Node.js is optional. Doctor reports optional tools.

**What is `dev self`?**  
Commands that manage DevTools itself — test the installation, inspect PATH, update safely, and more. Separate from `dev doctor`, which checks your development environment.

**What is `dev test`?**  
Runs automated validation (syntax, required files, config). Safe to run from any directory after global install.

---

## Deployments

**Do I need Vercel to use DevTools?**  
No. Deployment Manager is optional. `dev doctor` stays green and every other command works without it.

**Where does DevTools store my Vercel token?**  
Nowhere. It is read from the `VERCEL_TOKEN` environment variable each time, and is never written to `config.json`, a report, or a log.

**Will `dev deploy audit` change anything?**  
No. `audit`, `plan`, `verify`, and `status` are read-only. Only `dev deploy sync` can create a Vercel project, and it shows the plan and asks first — the default answer is No.

**Will running sync twice create duplicate projects?**  
No. Sync is idempotent. On a second run the project already exists, audits as `READY`, and nothing happens.

**Why did a repository come back as `AMBIGUOUS_MATCH`?**  
Two or more Vercel projects could belong to it. DevTools refuses to guess. Add a `projectMappings` entry, or connect the correct project to GitHub in Vercel.

**Why was my repository skipped?**  
By default only repositories with `demo` in the name are candidates. Add it to `includeRepositories`, or widen `includeNamePatterns`. See [deployments.md](deployments.md).

---

## Troubleshooting

**`dev` is not recognized after install**  
Close and reopen PowerShell. Run `dev self path` to diagnose PATH and launcher resolution.

**Execution policy errors**  
Use global `dev` (routes through `dev.cmd`) or run `.\dev.cmd` from the repo folder.

---

## See also

- [Installation guide](installation.md)
- [Command reference](commands.md)
- [Deployment Manager](deployments.md)
- [Roadmap](roadmap.md)
- [README](../README.md)
