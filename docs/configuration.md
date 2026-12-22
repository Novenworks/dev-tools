# DevTools Configuration

DevTools stores settings in `config.json` at the installation root. This file is local and gitignored.

The first time you run `dev`, a guided setup creates it.

---

## Settings

| Key | Description | Example |
| --- | --- | --- |
| `workspacePath` | Root folder for your projects | `C:\\Projects` |
| `githubOwners` | GitHub usernames or orgs to clone from | `["Novenworks"]` |
| `defaultEditor` | Editor command for Open Project | `cursor`, `code`, `explorer` |
| `autoBackupMessage` | Default commit message for backup | `Auto backup` |
| `autoUpdate` | Reserved for future auto-update behavior | `false` |
| `syncConcurrency` | How many repositories `dev sync` refreshes at once (default 8, range 1-32, 1 = sequential) |
| `deployments` | Deployment Manager settings (optional) | see below |
| `backup` | Secondary backup remote settings (optional) | see below |
| `workspaceProfiles`, `activeWorkspace` | Saved workspaces. Managed by `dev workspace` | |

---

## Project settings

A project can have its own editor, dev server, docs, notes, and start steps. There are two places for them:

1. **Your profile**, set with `dev profile <name>` and saved in `config/project-profiles.json`. It wins.
2. **`.devtools.json`** in the project folder, shared with everyone who clones the project.

```json
{
  "editor": "code",
  "dev": "npm run dev",
  "docs": "docs/README.md",
  "notes": "Ask Sam before changing the checkout.",
  "start": ["editor", "docs", "dev"],
  "workflows": {
    "review": ["github", "editor", "run: npm test"]
  }
}
```

| Field | Value |
| --- | --- |
| `editor` | An editor DevTools knows, such as `cursor`, `code`, `zed`, `webstorm`, or `nvim` |
| `dev` | The command that starts the dev server |
| `docs` | A web address, or a document inside the project (`.md`, `.txt`, `.html`, `.pdf`) |
| `notes` | One line, shown in Project Info |
| `start` | The steps for `dev start` |
| `workflows` | More lists of steps, for `dev start <name> --workflow <workflow>` |

Steps are `editor`, `folder`, `dev`, `docs`, `github`, a web address, or `run: <command>`. The dev server always runs last.

`.devtools.json` can come from someone else, so DevTools treats it with care. Its commands run only after you approve them, and unknown editors or steps are ignored with a message.

---

## Local data

Everything in the `config/` folder belongs to you and is ignored by Git.

| File | Content |
| --- | --- |
| `recent-projects.json` | Recent projects |
| `favorites.json` | Favorites |
| `project-profiles.json` | Your project profiles |
| `approved-commands.json` | Which project commands you approved |
| `enabled-plugins.json`, `plugins/` | Your plugins |

If one of these files is damaged, DevTools keeps a copy next to it and starts a new one.

---

## Deployment settings

The `deployments` section is optional. Configuration files written before Deployment Manager shipped keep working — every missing field falls back to a safe default.

```json
{
  "deployments": {
    "provider": "vercel",
    "vercelTeam": "your-team-slug",
    "repositoryFilters": {
      "includeNamePatterns": ["*demo*"],
      "includeRepositories": [],
      "excludeRepositories": [],
      "includeForks": false,
      "includeArchived": false
    },
    "productionBranchOverrides": {},
    "projectMappings": {},
    "httpHealthCheck": true,
    "deploymentTimeoutSeconds": 600,
    "pollIntervalSeconds": 10,
    "maxRepositoriesPerOwner": 1000
  }
}
```

| Key | Description | Default |
| --- | --- | --- |
| `provider` | Deployment provider | `vercel` |
| `vercelTeam` | Vercel team slug or id. A slug is not a secret. | `""` (personal account) |
| `repositoryFilters.includeNamePatterns` | Wildcard patterns that make a repository a candidate | `["*demo*"]` |
| `repositoryFilters.includeRepositories` | Always a candidate, even if archived, a fork, or a template | `[]` |
| `repositoryFilters.excludeRepositories` | Never a candidate. Wins over every other rule. | `[]` |
| `repositoryFilters.includeForks` | Consider forks | `false` |
| `repositoryFilters.includeArchived` | Consider archived repositories | `false` |
| `productionBranchOverrides` | Per-repository production branch, keyed by `Repo` or `Owner/Repo` | `{}` |
| `projectMappings` | Explicit repository to Vercel project mapping | `{}` |
| `httpHealthCheck` | Run one lightweight HTTP check during `dev deploy verify` | `true` |
| `deploymentTimeoutSeconds` | How long sync waits for a deployment | `600` |
| `pollIntervalSeconds` | How often sync checks deployment state | `10` |
| `maxRepositoriesPerOwner` | Upper bound when enumerating an owner | `1000` |

Repository names in the filter lists match either `Repo-Name` or `Owner/Repo-Name`, case-insensitively.

### Vercel token

Your Vercel token is **never** stored in `config.json`. DevTools reads it from the `VERCEL_TOKEN` environment variable only, and never writes it to a log or report.

```powershell
$env:VERCEL_TOKEN = "your-token"
```

`VERCEL_TEAM_ID` overrides `vercelTeam` when set.

See [deployments.md](deployments.md) for the full guide.

---

## Backup settings

GitHub (`origin`) is always DevTools' primary remote. The `backup` section is optional and lets you configure **one** secondary remote — GitLab or Bitbucket — that `dev backup` pushes to in addition to GitHub. Configuration files written before this shipped keep working: the section is optional and every missing field falls back to a safe default (no secondary remote configured).

```json
{
  "backup": {
    "provider": "",
    "namespaceOrWorkspace": "",
    "protocol": "ssh",
    "remoteName": "backup"
  }
}
```

| Key | Description | Default |
| --- | --- | --- |
| `provider` | Secondary provider: `gitlab`, `bitbucket`, or `""` for none | `""` |
| `namespaceOrWorkspace` | GitLab namespace/group, or Bitbucket workspace slug. Not a secret — just a path segment. | `""` |
| `protocol` | `ssh` or `https` — which URL DevTools builds when adding the remote | `ssh` |
| `remoteName` | The git remote name DevTools looks for and pushes to | `backup` |

Run `dev backup setup` to fill this in interactively; run `dev backup status` to see which repositories currently have a `remoteName` remote configured.

### No credentials are ever stored

DevTools never stores a GitLab or Bitbucket token, password, or app password anywhere — not in `config.json`, not in a constructed URL. The `backup` remote's URL lives only in each repository's own `.git/config`, exactly like `origin` does. Authentication for pushes to it relies entirely on whatever you already use for git: an SSH key/agent, or Git Credential Manager for HTTPS.

`dev backup setup` also does not create the destination repository — it only wires the local git remote. Create an empty repository with the same name on GitLab or Bitbucket first; setup shows you the exact URL it expects before adding the remote.

---

## Local data

| File | Purpose |
| --- | --- |
| `config/recent-projects.json` | Recent Projects history (not committed) |
| `reports/deployments/latest.json` | Latest deployment report (not committed) |

---

## Changing settings

Prefer the guided menus:

```powershell
dev configure    # Full setup wizard
dev settings     # Change one setting at a time
```

Manual editing of `config.json` is supported but rarely needed.

If the file gets damaged, run `dev configure`. DevTools keeps the damaged file next to it as `config.damaged-<date>.json`, so you can copy back sections such as `deployments` and `backup`.

---

## See also

- [Installation](installation.md)
- [Command reference](commands.md)
- [Deployment Manager](deployments.md)
