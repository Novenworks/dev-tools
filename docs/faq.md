# Questions

## About DevTools

**Who is it for?**
Anyone with more Git projects than they can keep in their head: freelancers with client work, small teams, students, and people whose pull requests are merged while they do something else.

**When is it not worth it?**
With two or three projects, `git pull` is enough. If you prefer windows and buttons, [GitHub Desktop](https://desktop.github.com) is a good choice. You can also use both.

**What does it cost?**
Nothing. The code is open under the MIT license.

**Does it replace Git?**
No. It runs the Git you already have. Your projects stay normal Git projects, and you can use any other tool next to it.

**Does it work with private repositories?**
Yes, when you are signed in to the GitHub command line tool with access to them.

**Does it work on macOS or Linux?**
Yes, with PowerShell 7. See the [installation guide](installation.md#macos-and-linux). Windows comes first, so report anything that looks wrong elsewhere.

## Safety

**Can sync damage my work?**
Sync moves a project forward only when it has no changes, no commits of its own, and nothing unfinished. It never stashes, resets, cleans, rebases, or forces. A [test](https://github.com/Novenworks/dev-tools/blob/main/tests/Test-Repos.ps1) reads the code on every change and fails if one of these commands appears.

**Is backup safe?**
It lists the files and commits and asks before it saves or uploads anything. Projects that are not safe to back up are skipped, with the reason.

**What leaves my computer?**
No usage data, and there is no DevTools account. The [security page](../SECURITY.md) lists every service it can reach, and when.

**Why does `dev start` ask before it runs a command?**
The command comes from the project, and a project you downloaded could contain anything. DevTools shows it once, remembers your answer, and asks again if the command changes.

## Use

**What is the difference between backup and publish?**
Backup saves unfinished work in all your projects at once, with one shared message. Publish takes one project online with a message you write, creates the repository if needed, and can open a pull request.

**How long does a sync take?**
Our test with 300 projects takes 93 seconds on a Windows test machine, eight projects at a time. That test does not use the internet, so yours also waits for GitHub.

**Do I need Node.js, Vercel, or Claude Code?**
No. Each is used by one optional part. Everything else works without them.

**How do I update?**
Run `dev self update`. If you installed from a zip, it tells you when there is a new one. Extract it over the same folder and your settings stay.

**How do I remove it?**
Run `dev self uninstall`, then delete its folder. Your projects are not touched.
