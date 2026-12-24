# DevTools Roadmap

Public summary of DevTools milestones. Detailed issue tracking lives in GitHub Issues and [`.github/milestones.md`](../.github/milestones.md).

---

## v0.4.0 — Developer Command Center

**Status:** Shipped.

**Completed:**

- Global install
- Recent Projects
- Project Info
- Quick Actions
- `dev test`
- `dev self`
- Automated validation
- GitHub Actions CI
- Documentation structure
- Improved installation flow

---

## v0.5.0 — Repository Intelligence

**Status:** Shipped.

**Completed:**

- One shared repository state model behind status, sync, repair, and reporting
- `dev sync` — fetch, classify, and fast-forward only what is safe (`dev update` still works)
- Repository Health (`dev status`) with counts and filters for large workspaces
- Detailed classifications replacing "Could not update"
- Guided upstream repair for deleted remote branches
- Safe merged-branch cleanup
- Repository maintenance menu (`dev repos`) and single-repository actions
- Diagnostic report export (`reports/repositories/`)
- Progress feedback at ~300-repository scale
- Deployment Manager (`dev deploy`) — audit, plan, sync, and verify Vercel projects
- Behavioral test suite with local Git fixtures

---

## v0.5.x — Stabilization

**Status:** Shipped in v1.0.0.

**Done:**

- Favorites, project profiles, `.devtools.json`, and workspaces
- `dev start` with dev server detection
- Guided publish
- Safer installer and self-update
- First-run and navigation fixes
- Progress for clone and backup
- README screenshots
- Clean Windows install test
- Sync checked with 300 repositories

---

## v1.0.0 — Stable Public Release

**Status:** Current release.

**Goals:**

- Stable command interface
- Complete documentation
- Mature onboarding
- Reliable automated validation
- Contributor-friendly workflow
- Installation packaging

---

## Future ideas

All shipped: plugins, macOS and Linux support, project summaries, dev server launch, and the [website](https://github.com/Novenworks/dev-tools/blob/main/docs/design/website.md).

The [StackPort proposal](platform-portability-roadmap.md) waits for a decision by the owner.

See [completion-checklist.md](completion-checklist.md) for the status of every item, and [`.github/ISSUES_TO_CREATE.md`](../.github/ISSUES_TO_CREATE.md) for issue drafts.
