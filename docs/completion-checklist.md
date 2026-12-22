# Completion Checklist and Handoff

Every documented requirement, whether it is done, and how that was checked. Read this first when you
continue the work. Update it in the same pull request as the change.

**Sources:** [roadmap](roadmap.md), [milestones](../.github/milestones.md),
[issue drafts](../.github/ISSUES_TO_CREATE.md), and [PROJECT_CONTEXT](../PROJECT_CONTEXT.md).

**Status words:** *Done* means implemented and checked as described. *Open* means not finished.
*Held* means it waits for the owner. *Not applicable* means the product has no such part.

---

## v0.5.x: Stabilization

| Requirement | Status | How it was checked |
| --- | --- | --- |
| First launch always reaches setup or Home | Done | `Test-Workspace.ps1` runs a real first launch with typed answers |
| Damaged `config.json` gets a clear next step | Done | `Test-Core.ps1` |
| Home, Menu, and Quick Actions never nest | Done | `Test-Workspace.ps1` moves between all three in one run |
| Clone and backup show overall progress, no raw Git output | Done | `Test-Core.ps1`, `Test-Backup.ps1` |
| Installer warns about other `dev` commands | Done | Code review. Needs the clean Windows run below |
| Installer checks every launcher file | Done | `Test-Workspace.ps1` |
| README screenshots | Open | |
| Clean Windows install test | Open | |
| Sync measured at about 300 repositories | Open | |
| Favorites | Done | `Test-Workspace.ps1` |
| Project profiles and `.devtools.json` | Done | `Test-Workspace.ps1` |
| Workspace profiles | Done | `Test-Workspace.ps1` |
| Project launch workflows and dev server | Done | `Test-Workspace.ps1`. Opening a new terminal window needs a manual check |
| Choose an editor per project or per open | Done | `Test-Workspace.ps1` |
| Self-update shows versions, asks, explains rollback | Done | `Test-Core.ps1` with local Git remotes |
| Guided publish | Done | `Test-Workspace.ps1` with a local remote. GitHub calls are mocked |

## v1.0: Stable public release

| Requirement | Status | How it was checked |
| --- | --- | --- |
| Installation package on GitHub Releases | Open | |
| Security policy review | Open | |
| Release checklist | Open | |
| Complete documentation | Open | |

## Future ideas

| Requirement | Status | How it was checked |
| --- | --- | --- |
| Plugin system | Done | `Test-Workspace.ps1`, [docs/plugins.md](plugins.md) |
| Project summaries | Done | `Test-Workspace.ps1`. The Claude Code call itself is mocked in tests |
| macOS and Linux | Open | Works on Linux. Needs its own CI job |
| Landing page | Open | |

## Held for the owner

| Item | Why |
| --- | --- |
| StackPort desktop app, provider migration, backup snapshots | [The plan](platform-portability-roadmap.md) says "proposed for owner review" and gives no permission for provider writes, paid hosting, or DNS |
| Renaming DevTools to StackPort | The same document asks for a separate, coordinated change |

## Not applicable

DevTools is a program that runs on your own computer. It has no server, database, user accounts, admin
area, or public API, and nothing in the roadmap asks for one. Settings are local files. Signing in to
GitHub and Vercel is handled by their own tools.
