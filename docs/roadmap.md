# Roadmap

DevTools 1.0 is complete. Commands, settings, and exit codes keep working until 2.0.

What comes next depends on what people run into. [Tell us what you need](https://github.com/Novenworks/dev-tools/issues/new/choose), or add a thumbs up to an [existing request](https://github.com/Novenworks/dev-tools/issues).

## Now

- **More real computers.** Every change is tested on Windows Server 2022 and 2025, macOS, and Linux. Reports from Windows 10 and 11 desktops help most.
- **Fixes for 1.0.** They come before anything new.

## Ideas

These are not promised and have no date.

- **Install with winget or Scoop** instead of a zip.
- **Signed releases,** so Windows can show who made the download. Today each one has a checksum.
- **Look inside files for secrets.** Backup and publish check only file names today.
- **Download from GitLab and Bitbucket.** Today they work as a second place for backups.
- **Compare two computers** and see which one has the newest work.
- **A desktop app.** There is a [proposal](platform-portability-roadmap.md), and no decision yet.

## Not planned

- Replacing Git, GitHub Desktop, or your editor.
- Committing, uploading, or merging without asking you.
- An account, or collecting data about how you use DevTools.

## Done

| Version | What it brought |
| --- | --- |
| [1.0](../CHANGELOG.md#v100) | Favorites, project profiles, `dev start`, guided publish, summaries, plugins, workspaces, a zip download, macOS and Linux |
| [0.5](../CHANGELOG.md#v050) | Safe sync, repository health, branch repair and cleanup, reports, Vercel deployments |
| [0.4](../CHANGELOG.md#v040) | The `dev` command in every window, recent projects, project info, automatic tests |
| [0.3](../CHANGELOG.md#v030) | The first public version: setup, Doctor, clone, status, and backup |

The [completion checklist](completion-checklist.md) shows how each part was checked.
