# Security Policy

## Supported versions

Only the latest release gets security fixes.

## Report a problem

Please do not open a public issue for a security problem.

Use [private vulnerability reporting](https://github.com/Novenworks/dev-tools/security/advisories/new). If that page is not available to you, open an issue that says only that you have a security report, without details, and a maintainer will arrange a private channel.

Tell us what you did, what happened, and which version you use (`dev self version`). Never include real tokens or passwords.

## What DevTools can reach

DevTools runs on your computer with your permissions. It has no server and sends no usage data. It connects to:

| Service | When | How it signs in |
| --- | --- | --- |
| Your Git remotes | Clone, sync, backup, publish | Your own Git and SSH setup |
| GitHub | Sign-in, listing repositories, publish, update check | GitHub CLI |
| Vercel | `dev deploy`, only if you set it up | `VERCEL_TOKEN`, read from the environment |
| Your live sites | `dev deploy verify` | None |
| Claude | `dev summary --ai`, only after you agree | Your own Claude Code |

## What it protects

- Tokens are never written to a file, a report, or the screen. Remote addresses are shown and saved without passwords.
- `dev backup` and `dev publish` stop when new files look like secrets. This check reads file names, not contents, so read the list before you confirm.
- Commands that come from a project (`package.json`, `.devtools.json`) run only after you approve that exact command.
- Plugins run only after you enable them, and are switched off when their files change.
- Sync only fast-forwards. DevTools never force-pushes, and never deletes work that is not merged.
- The installer changes only your own PATH and needs no administrator rights.

## What it does not protect

- A plugin or project command that you approve has your full permissions.
- DevTools relies on the security of Git, GitHub CLI, and PowerShell on your computer. Keep them updated.
- Releases are not signed. Each one has a SHA-256 file, which detects a damaged download but does not prove who made it.
