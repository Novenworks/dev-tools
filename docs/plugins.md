# DevTools Plugins

A plugin adds your own command to DevTools. DevTools works fully without any.

---

## Try the example

```powershell
dev plugins install examples/plugins/hello
dev hello
```

DevTools copies the folder, shows you where the script is, and asks before enabling it.

---

## Commands

| Command | Description |
| --- | --- |
| `dev plugins` | List installed plugins and their state |
| `dev plugins install <folder>` | Copy a plugin folder into DevTools |
| `dev plugins enable <name>` | Allow a plugin to run |
| `dev plugins disable <name>` | Stop a plugin from running |
| `dev plugins remove <name>` | Remove a plugin and its folder from DevTools |

---

## Write a plugin

A plugin is a folder with two files.

`plugin.json`:

```json
{
  "name": "hello",
  "description": "Counts the projects in your workspace.",
  "version": "1.0.0",
  "script": "plugin.ps1",
  "minimumDevToolsVersion": "0.5.0"
}
```

| Field | Required | Rules |
| --- | --- | --- |
| `name` | Yes | 2 to 31 lowercase letters, numbers, or dashes. It becomes `dev <name>`. |
| `script` | No | A `.ps1` file in the same folder. Default: `plugin.ps1`. |
| `description`, `version` | No | Shown in the list. |
| `minimumDevToolsVersion` | No | The plugin is refused on older versions. |

`plugin.ps1`:

```powershell
param([Parameter(Mandatory = $true)]$Context)

Write-Host "Your workspace is $($Context.WorkspacePath)"
```

`$Context` is the supported interface:

| Property | Value |
| --- | --- |
| `Arguments` | The words typed after the command |
| `WorkspacePath` | The workspace in use |
| `DevToolsVersion` | For example `0.5.0` |
| `PluginPath` | The folder of the plugin |

Everything else inside DevTools can change between versions. Use `exit 1` to report a failure.

---

## Safety

- A plugin runs with your full permissions. Read its script before you enable it.
- Nothing runs until you enable it. Installing alone is not enough.
- If any file of a plugin changes, DevTools switches it off until you enable it again.
- A plugin can never replace a built-in command.
- An error in a plugin does not stop DevTools.

Plugins are stored in `config/plugins`, which is local and ignored by Git.
