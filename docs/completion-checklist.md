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
| Installer warns about other `dev` commands | Done | Code review, and the clean install test |
| Installer checks every launcher file | Done | `Test-Workspace.ps1` |
| README screenshots | Done | Recorded on Windows by `tools/Capture-Screens.ps1` |
| Clean Windows install test | Done | `Test-CleanInstall.ps1` in CI: zip, install, new terminal, setup, commands, uninstall. Windows Server 2022 and 2025. Not run on a Windows 11 desktop |
| Sync measured at about 300 repositories | Done | `Test-LargeWorkspace.ps1` in CI, with local remotes. [Results](testing.md) |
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
| Installation package on GitHub Releases | Done | [v1.0.0](https://github.com/Novenworks/dev-tools/releases/tag/v1.0.0). `release.yml` publishes the zip that it tested. The published file was downloaded, matched its checksum, and was installed and removed on Linux |
| Security policy review | Done | [SECURITY.md](../SECURITY.md) |
| Release checklist | Done | [releasing.md](releasing.md) |
| Complete documentation | Done | Links checked. README, installation, commands, configuration, testing, releasing |

## Future ideas

| Requirement | Status | How it was checked |
| --- | --- | --- |
| Plugin system | Done | `Test-Workspace.ps1`, [docs/plugins.md](plugins.md) |
| Project summaries | Done | `Test-Workspace.ps1`. The Claude Code call itself is mocked in tests |
| macOS and Linux | Done | Full test suite and clean install in CI on both |
| Landing page | Done | https://devtools-by-novenworks.vercel.app, from `website/`. Checked at 16 widths, by keyboard, with reduced motion, and without JavaScript. See [design notes](https://github.com/Novenworks/dev-tools/blob/main/docs/design/website.md) |
| Documentation, changelog, and roadmap on the website | Done | Written from the Markdown files by `tools/render-docs.mjs`. CI fails when a page is out of date or a link leads nowhere |

## Audit of 1.0.0

After the release, the published zip was checked against every document, without using this checklist. These points did not hold. All are fixed in 1.0.1, each with a test that fails on 1.0.0.

| Found | Now |
| --- | --- |
| A file that looks like a secret, added by a merge commit, passed the check of `dev publish` and `dev backup` | Files added by merge commits are checked too |
| `dev backup` could bring back a branch that was deleted on GitHub | Skipped, also when the deletion is newer than the last sync |
| `backup`, `clone`, `sync`, `info`, `inventory`, and `open` returned 0 after some failures | They return 1. See [Compatibility](commands.md#compatibility) |
| Doctor called a missing editor ready | It says which editor was not found |
| Settings and setup showed a PowerShell error when no owner was given | They explain it, and the old value stays |
| Status icons were never emoji | They are in Windows Terminal and VS Code |

## Held for the owner

| Item | Why |
| --- | --- |
| StackPort desktop app, provider migration, backup snapshots | [The plan](platform-portability-roadmap.md) says "proposed for owner review" and gives no permission for provider writes, paid hosting, or DNS |
| Renaming DevTools to StackPort | The same document asks for a separate, coordinated change |

## Not applicable

DevTools is a program that runs on your own computer. It has no server, database, user accounts, admin
area, or public API, and nothing in the roadmap asks for one. Settings are local files. Signing in to
GitHub and Vercel is handled by their own tools.
