# Get started

From download to your first sync. You need Windows with PowerShell 5.1 or later, which Windows already includes. On macOS or Linux, follow the [installation guide](installation.md#macos-and-linux) and come back for step 3.

DevTools also uses [Git](https://git-scm.com/downloads) and the [GitHub command line tool](https://cli.github.com/). If one is missing, `dev doctor` tells you and helps you install it.

## 1. Download

Download [dev-tools.zip](https://github.com/Novenworks/dev-tools/releases/latest/download/dev-tools.zip) and extract it to a folder you want to keep, such as `C:\Tools`. DevTools runs from there.

## 2. Install

Open PowerShell in the extracted `dev-tools` folder and run:

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1
```

This adds one folder to your own PATH. It needs no administrator rights and changes nothing else.

## 3. Set up

Open a new PowerShell window and type:

```powershell
dev
```

The first time, DevTools asks for the folder that holds your projects, the GitHub accounts they belong to, and your editor. Press Enter to keep a suggestion.

![Setup asks for the workspace folder and then for the GitHub owners](screenshots/configure.png)

## 4. Check your computer

```powershell
dev doctor
```

Doctor checks Git, the GitHub command line tool, your GitHub sign-in, and your settings. When something is missing, it says what it is for and offers to fix it.

![Doctor lists Git, GitHub CLI, the sign-in, the workspace and the settings, each with its status](screenshots/doctor.png)

## 5. Get your projects

Already have them in the folder? Skip this step. Otherwise:

```powershell
dev clone
```

This downloads every repository of the GitHub accounts you entered that is not in the folder yet, so a large account can take a while. Folders that already exist are left as they are.

## 6. Sync

```powershell
dev sync
```

Every project that is safe to update is updated. The others are left exactly as they are, each with the reason.

![dev sync updates one project, finds three current, and skips three with a reason](screenshots/sync.png)

That is the whole idea. Next, see how it fits into [everyday work](everyday.md).

## If something goes wrong

[Troubleshooting](troubleshooting.md) covers the common problems. To remove DevTools, run `dev self uninstall` and delete its folder. Your projects are not touched.
