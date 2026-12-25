# DevTools

**Every project caught up. Unfinished work left alone.**

DevTools is a free command line tool for Windows that looks after a whole folder of Git projects. One command updates everything that is safe to update, and tells you why it skipped the rest.

[![300 threads rise from the command dev sync to a line for what GitHub has. The yellow ones hold unfinished work and stay where they are.](website/share.png)](https://devtools-by-novenworks.vercel.app)

[**Download for Windows**](https://github.com/Novenworks/dev-tools/releases/latest/download/dev-tools.zip) · [Website](https://devtools-by-novenworks.vercel.app) · [Get started](docs/getting-started.md) · [Documentation](#documentation) · Version v1.0.1

## Why

Run `git pull` in every folder and this is what you learn:

![git pull says Already up to date five times and never names a project](docs/screenshots/pull.png)

Two of those "already up to date" projects hold work that exists only on this computer. Another one is stuck on a branch that no longer exists. Here is DevTools with the same seven projects:

![dev sync updates one project, finds three current, and skips three, each with its name and the reason](docs/screenshots/sync.png)

**Sync never runs stash, reset, clean, rebase, or a forced push.** It moves a project forward only when nothing of yours is in the way. A [test](tests/Test-Repos.ps1) reads the code on every change and fails if one of these commands appears.

## Installation

You need Windows with PowerShell 5.1 or later, [Git](https://git-scm.com/downloads), and the [GitHub command line tool](https://cli.github.com/). No administrator rights.

1. Download [dev-tools.zip](https://github.com/Novenworks/dev-tools/releases/latest/download/dev-tools.zip) and extract it to a folder you want to keep.
2. Open PowerShell in the extracted `dev-tools` folder and run:

   ```powershell
   powershell -ExecutionPolicy Bypass -File install.ps1
   ```

3. Open a new window and type `dev`. It asks where your projects are and who owns them on GitHub.

The [installation guide](docs/installation.md) covers macOS, Linux, installing with Git, updating, and removing it.

## Quick Start

```powershell
dev doctor     # is this computer ready?
dev sync       # update everything that is safe to update
dev status     # which projects need me, and why?
```

![dev status lists three projects that need attention, with the branch and the reason](docs/screenshots/status.png)

## Commands

| Command | What it does |
| --- | --- |
| `dev sync` | Update every project that is safe to update |
| `dev status` | List the projects that need you, and why |
| `dev backup` | Upload work that exists only on this computer, after you agree |
| `dev repos` | Repair branches that were deleted on GitHub, and clean up merged ones |
| `dev clone` | Download the projects you are missing |
| `dev open` | Open a project by part of its name |
| `dev start` | Open the editor, dev server, and docs of a project together |
| `dev publish` | Commit, upload, and open a pull request, one question at a time |
| `dev summary` | See recent work and what is unfinished |
| `dev doctor` | Check that this computer is ready |

There is more, such as favorites, workspaces, plugins, and Vercel deployments. See [every command](docs/commands.md).

<details>
<summary>More screens: setup, backup, repair, start, publish, Home, Doctor</summary>

![Setup asks for the workspace folder and then for the GitHub owners](docs/screenshots/configure.png)

![dev backup lists one new file and one saved commit, then asks](docs/screenshots/backup.png)

![dev repos moves a project from a deleted branch back to main, after its safety checks](docs/screenshots/repair.png)

![dev start opens the editor, then shows the command it would run and asks](docs/screenshots/start.png)

![dev publish lists the file it will save and asks for a description](docs/screenshots/publish.png)

![Home shows that everything required is ready](docs/screenshots/home.png)

![Doctor lists each tool and setting with its status](docs/screenshots/doctor.png)

</details>

Every screen was recorded on Windows with a demo workspace. [How they are made](docs/screenshots/README.md).

## Is it for you?

**Yes,** if you have more projects than you can keep in your head: client work, side projects, two computers, or pull requests that get merged while you do something else.

**Probably not,** if you have two or three projects, or if you prefer windows and buttons. [GitHub Desktop](https://desktop.github.com) is good at that, and works next to DevTools.

## Safety

- Nothing is committed, uploaded, or created without asking you.
- Projects that are not safe to touch are skipped, with the reason.
- No account and no usage data. The [security policy](SECURITY.md) lists every service DevTools can reach.
- Backup and publish stop when a file name looks like a secret. They do not look inside files, so read the list before you agree.
- Commands that come from a project run only after you approve them.
- Every change is tested on Windows, macOS, and Linux, including a clean install and a sync of 300 projects. [How it is tested](docs/testing.md).

## Documentation

| Start | Look up | Extend |
| --- | --- | --- |
| [Get started](docs/getting-started.md) | [Commands](docs/commands.md) | [Plugins](docs/plugins.md) |
| [Everyday use](docs/everyday.md) | [Configuration](docs/configuration.md) | [Deployments](docs/deployments.md) |
| [Installation](docs/installation.md) | [Questions](docs/faq.md) | [Architecture](docs/architecture.md) |
| [Troubleshooting](docs/troubleshooting.md) | [Security](SECURITY.md) | [Contributing](CONTRIBUTING.md) |

The same pages are on the [website](https://devtools-by-novenworks.vercel.app/docs).

## Roadmap

1.0 is finished, and commands and settings keep working until 2.0. The [roadmap](docs/roadmap.md) lists what may come next, and the [changelog](CHANGELOG.md) what already did. Missing something? [Open an issue](https://github.com/Novenworks/dev-tools/issues/new/choose).

## License

[MIT](LICENSE). Made by [Novenworks](https://novenworks.com).
