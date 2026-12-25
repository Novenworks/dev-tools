# Changelog

All notable changes to DevTools are documented here.

## v1.0.1

*24 December 2026*

Update if you use `dev publish` or `dev backup`: 1.0.0 could upload a secret in one case.

### Security

- `dev publish` and `dev backup` now also stop for a file that looks like a secret when a merge commit added it. If you merged by hand and uploaded with 1.0.0, look for such files on GitHub. A secret that was uploaded has to be replaced, because deleting the file does not remove it from the history

### Fixed

- `dev backup` and `dev publish` no longer bring back a branch that was deleted on GitHub, even when it was deleted after your last sync
- `dev backup` works for the first upload to an empty repository
- `backup`, `clone`, `sync`, `info`, `inventory`, and `open` return 1 when they fail or leave something undone, as documented. Scripts that call them may now see failures that were hidden before. See [Compatibility](docs/commands.md#compatibility)
- Doctor and Home notice when your editor is not installed
- `dev settings` and setup explain a missing owner or an impossible folder instead of showing a PowerShell error
- Redirecting a screen to a file on Windows, as in `dev home > home.txt`, no longer adds errors about the console
- Status icons are emoji in Windows Terminal and VS Code, as documented. `DEVTOOLS_ASCII=1` turns them off

## v1.0.0

*22 December 2026*

**Stable Public Release**

Everyday project work joins repository maintenance: favorites, project profiles, one-command start,
guided publish, and plugins. DevTools now also installs from a zip and runs on macOS and Linux.
Commands, settings, and exit codes stay compatible until 2.0.

### Added

- A zip on GitHub Releases, so you can install without cloning. Every release zip is installed and used on Windows before it is published
- [Security policy](SECURITY.md)
- `dev favorites`: pin projects
- `dev profile` and `.devtools.json`: an editor, dev server, docs, notes, and start steps per project
- `dev start`: open the editor, dev server, and docs of a project. Commands that come from a project need your approval
- `dev workspace`: switch between saved folders, owners, and editors
- `dev publish`: commit, create a private repository, upload, and open a pull request, with a question before each step
- `dev summary`: recent work and unfinished changes. `--ai` writes it as text with Claude Code, after asking
- `dev plugins`: add your own commands. See `docs/plugins.md`
- `dev open <name> --with <editor>`
- macOS and Linux support with PowerShell 7 (`install.sh`)
- `dev self update --check` and `--yes`

### Changed

- `dev self update` shows both versions and what changed, asks first, and explains how to go back. Scripts that relied on it not asking need `--yes`
- `dev self install` asks when another `dev` command exists, instead of refusing
- `dev clone` and `dev backup` show overall progress and hide raw Git output unless something fails
- `dev open` with an exact project name opens it without asking, even when longer names also match
- Failed `dev self`, `dev test`, `dev deploy`, and `dev open` commands now return a failing exit code. They returned 0 before
- Main Menu has 23 options. 1 to 14 are unchanged
- `dev backup` lists the files it will save before asking
- `dev backup` includes commits that were saved but never pushed, to GitHub or to the secondary remote
- New deployment statuses `LINKED_TO_OTHER_REPOSITORY` and `MAPPING_NOT_FOUND`
- `dev deploy sync` and `dev deploy verify` return exit code 1 when something is not confirmed live. Scripts that relied on 0 need to account for this
- Fetches no longer wait for a typed username or password. Sign in with GitHub CLI or your credential manager first
- Settings no longer offers Automatic Updates, which never did anything. The `autoUpdate` key stays reserved

### Fixed

- Setup now runs after a normal install. The installer created `config.json` itself, so the wizard was skipped
- The installer keeps PATH entries such as `%USERPROFILE%\bin` as written. It used to replace them with a fixed folder
- The installer no longer reports success when one of its checks failed
- Claude Code opens in the project folder. It used to receive the folder path as a question
- Setup and menus stop when input ends, such as in a script. They used to repeat forever
- Open Project no longer prints its list twice
- `dev backup` saves your message exactly as typed. Quotes in it could be read as Git options on Windows PowerShell 5.1
- Accents in commit messages are shown correctly on Windows PowerShell 5.1
- `dev self` without anything after it opens its menu
- Project folders with brackets in their name are recognized
- Moving between Home, the menu, and Quick Actions no longer stacks one inside another
- `dev backup` no longer commits and pushes conflict markers, or commits while a merge, rebase, cherry-pick, revert, or bisect is unfinished, or while no branch is checked out
- `dev backup` stops a repository whose new files look like secrets, such as a `.env` missing from `.gitignore`
- `dev backup` no longer says "Backup complete" after a failed commit, and shows why Git failed
- `dev deploy` no longer reports or deploys to a Vercel project that is connected to a different repository
- `dev deploy` reads every page of a Vercel account with more than 100 projects, and stops with an error if the list is incomplete
- `dev deploy` no longer treats a failed Vercel lookup as "never deployed"
- `dev deploy` reports a GitHub error as `UNKNOWN` instead of `NOT_DEPLOYABLE`
- `dev deploy` no longer plans a new project when a `projectMappings` entry is misspelled
- Remote URLs are shown without the username, password, or token stored in them
- `dev configure`, `dev doctor`, `dev help`, `dev self`, and `dev test` work when `config.json` is damaged. The damaged file is kept as a copy
- `dev configure` keeps the settings it does not ask about, such as `deployments` and `backup`
- `dev sync` no longer freezes on a remote that stops responding
- `dev clone` warns when a folder already holds a repository from a different owner
- `dev self update` never creates a merge, and shows why an update failed
- Home runs its system check once per screen instead of three times

## v0.5.0

*6 September 2026*

**Repository Intelligence**

DevTools no longer treats `git pull` as the whole synchronization model. It now fetches, inspects,
classifies, safely updates, reports, and helps repair — which matters most in large workspaces with
hundreds of repositories, including branches created by AI coding agents.

### Added

- `dev sync` — refreshes GitHub state and safely fast-forwards only the repositories that can be updated without touching local work
- `dev repos` — Repository Maintenance menu: sync, health, review attention, repair upstreams, branch cleanup, report export, and single-repository actions
- Repository Health (`dev status`) — workspace counts plus filters for all, attention, modified, behind, ahead, diverged, broken upstreams, and conflicts/operations in progress
- One shared repository state model consumed by status, sync, Project Info, repair, and reports (`lib/repo-git.ps1`, `lib/repo-state.ps1`, `lib/repo-sync.ps1`, `lib/repo-repair.ps1`, `lib/repo-report.ps1`, `lib/repo-ui.ps1`)
- Detailed classifications: Updated, Current, Local changes, Ahead, Behind, Diverged, Missing upstream, Upstream gone, Detached HEAD, Conflicts, Merge in progress, Rebase in progress, Operation in progress, No remote, Sign-in required, Remote unavailable, Refresh failed, Not a repository, and Git error
- A plain-language explanation, a "your work is safe" note, and a recommended action for every unhealthy state
- Guided upstream repair for branches whose remote branch was deleted after a merged pull request
- Safe merged-branch cleanup that only offers deletion when Git can prove a branch is fully merged
- Single-repository actions menu, reachable from Project Info and Repository Maintenance
- Diagnostic reports in the gitignored `reports/repositories/` folder (`latest.json` and a pasteable `latest.txt`)
- Compact progress output such as `[42/298] Checking bella-demo...` for large workspaces
- `tests/Test-Repos.ps1` — behavioral tests using throwaway Git repositories and local bare remotes, proving no local work is lost
- Parallel remote refresh (`lib/repo-parallel.ps1`) — `dev sync` fetches several repositories at once, so a workspace of hundreds is no longer bound by one network round trip at a time
- Optional `syncConcurrency` setting (default 8, range 1–32, 1 = fully sequential)

### Changed

- `dev update` now routes into the sync workflow and stays supported for existing scripts
- Repository state is read with Git plumbing (`status --porcelain=v2 --branch`, `rev-parse`, `for-each-ref`, `symbolic-ref`) instead of parsing localized Git prose
- Bulk updates are fast-forward only and never create a merge commit
- `Get-RepoStatusDetails` keeps its shape but is now a projection of the shared state model
- Main menu now has 16 options; Quick Actions surfaces Repository Health, Sync, and Repository Maintenance
- Sync refreshes remote state with `git fetch --prune` before classifying; Repository Health opens with a fast local read and refreshes on request
- Sync now runs in two phases: a parallel read-only refresh, then sequential inspection and fast-forward. Only the fetch is concurrent, so one repository is modified at a time and concurrency cannot change what sync decides
- A repository is never fetched twice: the prefetched result is passed into the facts gatherer

### Fixed

- `Could not update: repo-name` is replaced by an actionable reason, for example `Skipped: OldDemo - local changes` or `Skipped: AgentBranch - origin/claude/rebuild-homepage no longer exists`
- A failure in one repository no longer affects the rest of the batch

### Security

- Credentials embedded in remote URLs are stripped before anything is written to a report or shown in the UI
- Git error text in reports is sanitized and length-bounded

### Deployment Manager

Previously unreleased. Ships as part of v0.5.0.

#### Added

- `dev deploy` — interactive Deployment Manager for Vercel
- `dev deploy audit` — read-only portfolio audit comparing GitHub repositories against Vercel
- `dev deploy plan` — read-only dry run showing exactly what `sync` would create
- `dev deploy sync` — creates missing Vercel projects and starts first production deployments, always after explicit confirmation (`--apply` for automation)
- `dev deploy verify` — read-only production verification with an optional lightweight HTTP check
- `dev deploy status` and `dev deploy help`
- Conservative repository eligibility rules (`*demo*` by default), explicit include/exclude lists, and per-repository production branch overrides
- Remote deployability inspection through `gh api` with framework detection (Next.js, Nuxt, Astro, SvelteKit, Vite, React, Vue, static HTML)
- Safe repository-to-project matching: Git integration metadata, then explicit mapping, then a single unambiguous normalized name — otherwise `AMBIGUOUS_MATCH`
- Machine-readable reports in the gitignored `reports/deployments/latest.json`
- Deployment Tools readiness section in `dev doctor` (Vercel stays optional)
- Optional `deployments` section in `config.json`
- `tests/Test-Deploy.ps1` — Deployment Manager test suite with fully mocked GitHub and Vercel
- `docs/deployments.md` — full Deployment Manager guide

#### Changed

- Main menu now includes Deployment Manager (15 options)
- Saving preferences preserves settings owned by other features
- `dev test` also runs the Deployment Manager suite and scans for committed token literals

#### Security

- The Vercel token is read from `VERCEL_TOKEN` only. It is never stored in `config.json`, written to a report, or printed.

---

## v0.4.0

*27 June 2026*

**Developer Command Center**

### Added

- Global `dev` command support
- Safer CMD launcher to avoid PowerShell execution policy friction
- `dev test` command
- `dev self` namespace (test, update, version, doctor, info, PATH management)
- Recent Projects
- Project Info command
- Quick Actions improvements
- Automated validation test runner
- GitHub Actions CI
- Manual smoke test documentation
- `PROJECT_CONTEXT.md` as internal project source of truth
- Improved documentation structure

### Changed

- README now focuses more on public onboarding
- Documentation moved into dedicated `docs/` guides
- Installation flow simplified (`install.ps1` with clear next steps)
- Test runner now includes a Development Environment summary
- PSScriptAnalyzer missing state now explains how to install it
- PowerShell entrypoint renamed to `dev-core.ps1` for reliable global launch
- `dev self path` shows resolved launcher paths and PATH conflicts

### Fixed

- Home screen now handles zero attention items
- Global launcher now avoids execution policy errors
- GitHub login flow no longer exposes raw CLI output where avoidable
- Help screen parameter edge cases
- Unicode/status indicator fallback issues on legacy consoles

### Notes

This release moves DevTools from a repository utility toward a lightweight developer command center.

---

## v0.3.0

*27 June 2026*

First public polish release.

**Included:**

- Home dashboard
- Guided setup
- Doctor checks
- GitHub repository cloning
- Repository status
- Safe backup flow
- Settings and Help
- Beginner-friendly copy
