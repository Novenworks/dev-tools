# DevTools Smoke Test Checklist

Run this checklist on your own computer before a release, for the parts that changed. CI already covers installation from the zip, setup, and the main commands. See [releasing.md](../releasing.md).

**Estimated time:** 5–10 minutes

---

## General

| Field | Value |
| --- | --- |
| Release Version | |
| Date | |
| Tester | |
| Operating System | |
| PowerShell Version | |
| Git Version | |
| GitHub CLI Version | |
| Notes | |

---

## Launch

- [ ] DevTools starts successfully
- [ ] Home screen loads
- [ ] Header displays correctly
- [ ] No parser errors
- [ ] No unexpected warnings
- [ ] No execution policy errors when using global `dev`

**Commands to try:**

```powershell
cd C:\Projects\dev-tools
.\dev.cmd
```

---

## Global install

- [ ] `powershell -ExecutionPolicy Bypass -File install.ps1` completes successfully
- [ ] Post-install validation shows dev.cmd, dev-core.ps1, and user PATH
- [ ] After reopening PowerShell, `dev` works from any directory
- [ ] `dev self path` shows safe resolution to dev.cmd
- [ ] No execution policy error when running global `dev`

**Install flow:**

```powershell
git clone https://github.com/Novenworks/dev-tools.git
cd dev-tools
powershell -ExecutionPolicy Bypass -File install.ps1
```

Close and reopen PowerShell, then:

```powershell
dev
dev test
dev self path
```

---

## Home

- [ ] Home dashboard loads
- [ ] Workspace displayed
- [ ] GitHub owners displayed
- [ ] Repository count displayed
- [ ] System Status displayed
- [ ] When all required checks pass, shows **Ready to Build**
- [ ] When ready, shows “Everything required is ready.” (no parameter errors)
- [ ] Status icons render without errors (emoji or ASCII fallback)
- [ ] Recent Projects section appears after opening a project
- [ ] Press **O** opens recent project picker when recents exist
- [ ] Menu options respond correctly

**Command:**

```powershell
.\dev.cmd home
```

---

## Configure

- [ ] Configure launches
- [ ] Existing values load
- [ ] Press Enter keeps values
- [ ] Saving configuration works
- [ ] Home updates after configuration

**Command:**

```powershell
.\dev.cmd configure
```

---

## Settings

- [ ] Settings opens
- [ ] Each setting can be edited
- [ ] About screen loads
- [ ] Configuration persists after restart

**Command:**

```powershell
.\dev.cmd settings
```

---

## Doctor

- [ ] Doctor runs successfully
- [ ] Required checks display
- [ ] Optional checks display
- [ ] Status summary appears
- [ ] Interactive fixes behave correctly
- [ ] GitHub login prompt works

**Command:**

```powershell
.\dev.cmd doctor
```

---

## Repositories

- [ ] Clone works
- [ ] `dev sync` refreshes remote state and shows compact per-repository lines
- [ ] `dev update` still works and behaves the same as `dev sync`
- [ ] Progress shows `[n/total] Refreshed <name>` while fetching, then `[n/total] Checking <name>...`, and never looks frozen
- [ ] Sync is noticeably faster than a sequential run (`"syncConcurrency": 1` in `config.json` to compare)
- [ ] Setting `"syncConcurrency": 1` still produces the same per-repository results, just slower
- [ ] Updated repositories report a commit count
- [ ] Skipped repositories give a real reason, never "could not update"
- [ ] The sync summary counts add up to the repository total
- [ ] "Review repositories needing attention" shows explanation, work-safety note, and next step
- [ ] `dev status` opens Repository Health on the repositories needing attention
- [ ] Filters 1-8 work, D shows details, R refreshes, E exports a report
- [ ] Backup lists the files and prompts before committing
- [ ] Backup skips a repository with a new `.env` and names the file
- [ ] Backup completes successfully

**Commands:**

```powershell
.\dev.cmd clone
.\dev.cmd sync
.\dev.cmd update
.\dev.cmd status
.\dev.cmd backup
```

---

## Redundant Backup

A secondary backup remote is optional. Run this section against a real throwaway GitLab or Bitbucket repository — the push itself can't be safely automated in CI.

- [ ] `dev backup status` reports "not configured" and 0 repos when no `backup` section exists yet
- [ ] `dev backup setup` prompts for provider, namespace/workspace, and connection type, and shows the exact expected repository URL before adding the remote
- [ ] `dev backup setup` does not push and does not contact any provider API — it only runs `git remote add`/`set-url`
- [ ] After setup, `git remote -v` shows a `backup` remote with the expected URL
- [ ] `dev backup status` now reports the repo as configured
- [ ] `dev backup` pushes the current branch to `origin`, then pushes all branches and tags to `backup`
- [ ] Repeat `dev backup setup` on an already-configured repo — it shows the current URL and asks before replacing it
- [ ] Point the `backup` remote at an unreachable path and confirm `dev backup` still reports the GitHub push as successful, with only the secondary marked failed
- [ ] `dev doctor` shows a "Redundant Backup" section without changing the overall Ready to Build status
- [ ] No GitLab/Bitbucket token, password, or PAT is ever requested, displayed, or written to `config.json`

**Commands:**

```powershell
.\dev.cmd backup setup
.\dev.cmd backup status
.\dev.cmd backup
.\dev.cmd doctor
```

---

## Repository Maintenance

- [ ] `dev repos` opens the maintenance menu
- [ ] Repair broken upstreams finds repositories whose remote branch was deleted
- [ ] A branch with unmerged commits is refused, with the reason shown
- [ ] A safe repair switches to the default branch and keeps the old branch on disk
- [ ] Branch cleanup lists safe-to-delete and needs-review counts
- [ ] Branch cleanup asks for confirmation and never deletes an unmerged branch
- [ ] Repository actions menu works (fetch, pull, push confirmation, switch branch, view branches)
- [ ] Push asks for explicit confirmation before pushing anything
- [ ] Export diagnostic report writes `reports/repositories/latest.json` and `latest.txt`
- [ ] The exported report contains no credentials or tokens

**Safety spot check** — pick a repository with uncommitted changes before running sync, then verify afterwards:

- [ ] Its uncommitted changes are still there
- [ ] `git log` is unchanged
- [ ] It was reported as skipped with "local changes"

**Command:**

```powershell
.\dev.cmd repos
```

---

## Open Project

- [ ] Open by number
- [ ] Open by full name
- [ ] Open by partial name
- [ ] Search returns expected results
- [ ] Invalid search handled gracefully
- [ ] Default editor opens correctly

**Command:**

```powershell
.\dev.cmd open
.\dev.cmd open walkreplay
```

---

## Recent Projects

- [ ] Recent project appears after opening a project
- [ ] Recent project can be opened by number
- [ ] Missing recent project path is handled gracefully
- [ ] Home shows recent projects when available
- [ ] Press O on Home opens recent picker

**Command:**

```powershell
.\dev.cmd recent
```

---

## Everyday project work

- [ ] `dev favorites add <name>`, then `dev favorites` opens it
- [ ] `dev start <name>` opens the editor, and the dev server in a **new terminal window** after you approve its command
- [ ] `dev profile <name>` saves an editor, and `dev open <name>` uses it
- [ ] `dev workspace add` and `use` switch folders
- [ ] `dev publish <name>` on a throwaway project commits, uploads, and opens a pull request, asking each time
- [ ] `dev summary <name>` shows recent work. With Claude Code installed, `--ai` asks first and then writes it
- [ ] `dev plugins` lists the example plugin as off until you enable it

---

## Project Info

- [ ] Info loads for Git repo
- [ ] Info loads for non-Git folder
- [ ] Partial name search works
- [ ] GitHub URL opens if available
- [ ] Stack detection shows inferred tags

**Commands:**

```powershell
.\dev.cmd info
.\dev.cmd info walkreplay
```

---

## Deployment Manager

Vercel is optional. Run this section only when you use Deployment Manager.

**Without a Vercel token:**

- [ ] `dev doctor` still reports the same overall status (Vercel does not make DevTools "not ready")
- [ ] Doctor shows `Vercel authentication  AUTH REQUIRED` with setup instructions
- [ ] No token value appears anywhere on screen

**With `$env:VERCEL_TOKEN` set:**

- [ ] `dev deploy` menu opens and every option returns cleanly
- [ ] `dev deploy status` shows provider, team, owners, and include patterns
- [ ] `dev deploy audit` completes and creates **nothing**
- [ ] Audit table stays readable with long repository names
- [ ] `dev deploy plan` lists proposed creations and ends with `NO CHANGES HAVE BEEN MADE.`
- [ ] `dev deploy sync` shows the plan and asks `Continue? [y/N]`
- [ ] Answering `n` (or pressing Enter) creates nothing
- [ ] `dev deploy verify` completes and creates nothing
- [ ] `reports/deployments/latest.json` is written and contains no token
- [ ] `git status` shows no new tracked files from the audit

**Commands:**

```powershell
.\dev.cmd deploy
.\dev.cmd deploy status
.\dev.cmd deploy audit
.\dev.cmd deploy plan
.\dev.cmd deploy verify
```

Do **not** run `dev deploy sync` to completion during a smoke test unless you intend to create real Vercel projects.

---

## Navigation

- [ ] Home
- [ ] Main Menu
- [ ] Quick Actions
- [ ] Recent Projects
- [ ] Project Info
- [ ] Deployment Manager
- [ ] Help
- [ ] Settings
- [ ] Exit

**Commands:**

```powershell
.\dev.cmd home
.\dev.cmd menu
.\dev.cmd quick
.\dev.cmd recent
.\dev.cmd info
.\dev.cmd deploy
.\dev.cmd help
.\dev.cmd settings
```

---

## Documentation

- [ ] README renders correctly
- [ ] Installation steps are accurate
- [ ] Commands are accurate
- [ ] Links work
- [ ] Screenshots are current

---

## Repository

- [ ] CHANGELOG updated
- [ ] Version number updated
- [ ] Roadmap reviewed
- [ ] Issues reviewed
- [ ] Milestones reviewed

**Files to check:**

- `VERSION`
- `CHANGELOG.md`
- `README.md`

---

## Release

Before publishing:

- [ ] All smoke tests passed
- [ ] Automated validation passed (`tests/Test-DevTools.ps1`)
- [ ] Git status clean
- [ ] Changes committed
- [ ] Changes pushed
- [ ] Release notes reviewed
- [ ] Screenshots are current
- [ ] README reviewed one final time

---

## Result

### Overall

- [ ] PASS
- [ ] FAIL

### If failed

Document:

| Field | Value |
| --- | --- |
| Issue | |
| Severity | |
| Suggested fix | |

Do not publish the release until critical failures are resolved or explicitly deferred with a documented reason.
