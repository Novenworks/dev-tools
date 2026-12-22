# Plugins - optional commands added by the user. See docs/plugins.md.
#
# A plugin is a folder with plugin.json and one PowerShell script. It runs with
# your full permissions, so nothing runs until you enable it, and a plugin whose
# files change is switched off until you enable it again.

function Get-PluginsFolder {
    return (Join-Path (Join-Path $DevToolsRoot 'config') 'plugins')
}

function Get-CoreCommandNames {
    return @(Get-ChildItem -LiteralPath (Join-Path $DevToolsRoot 'commands') -Filter '*.ps1' | ForEach-Object { $_.BaseName.ToLower() })
}

function Read-PluginManifest {
    <#
    .SYNOPSIS
        Reads and checks plugin.json. Problem is '' when the plugin can be used.
    #>
    param([Parameter(Mandatory = $true)][string]$Path)

    $plugin = [pscustomobject]@{ Name = (Split-Path -Leaf $Path); Description = ''; Version = ''; Script = ''; Path = $Path; Problem = '' }

    try { $manifest = Get-Content -LiteralPath (Join-Path $Path 'plugin.json') -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop }
    catch { $plugin.Problem = 'plugin.json is missing or is not valid JSON.'; return $plugin }

    $plugin.Description = "$($manifest.description)" -replace '[\x00-\x1F\x7F]', ' '
    $plugin.Version = "$($manifest.version)" -replace '[^0-9A-Za-z.+-]', ''
    $script = if ($manifest.script) { "$($manifest.script)" } else { 'plugin.ps1' }

    if ("$($manifest.name)" -cnotmatch '^[a-z][a-z0-9-]{1,30}$') {
        $plugin.Problem = 'Its name must be 2 to 31 lowercase letters, numbers, or dashes.'
        return $plugin
    }

    $plugin.Name = "$($manifest.name)"

    if ($plugin.Name -in (Get-CoreCommandNames)) { $plugin.Problem = "`"$($plugin.Name)`" is already a DevTools command." }
    elseif ($script -notmatch '^[A-Za-z0-9_-]+\.ps1$') { $plugin.Problem = 'Its script must be a .ps1 file in the plugin folder.' }
    elseif (-not (Test-Path -LiteralPath (Join-Path $Path $script) -PathType Leaf)) { $plugin.Problem = "Its script was not found: $script" }
    elseif ($manifest.minimumDevToolsVersion) {
        $needed = $null
        if (-not [version]::TryParse("$($manifest.minimumDevToolsVersion)", [ref]$needed)) { $plugin.Problem = 'minimumDevToolsVersion is not a version number.' }
        elseif ($needed -gt [version](Get-DevToolsVersion)) { $plugin.Problem = "It needs DevTools $needed or newer." }
    }

    $plugin.Script = Join-Path $Path $script
    return $plugin
}

function Get-PluginFingerprint {
    <#
    .SYNOPSIS
        Returns one hash over every file in a plugin folder.
    #>
    param([Parameter(Mandatory = $true)][string]$Path)

    $root = (Get-Item -LiteralPath $Path).FullName
    $lines = Get-ChildItem -LiteralPath $root -Recurse -File -Force | Sort-Object FullName | ForEach-Object {
        "$($_.FullName.Substring($root.Length).Replace('\', '/')) $((Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash)"
    }
    return (Get-TextHash -Text (@($lines) -join "`n"))
}

function Get-InstalledPlugins {
    <#
    .SYNOPSIS
        Lists plugins with a State of enabled, disabled, changed, or broken.
    #>
    $folder = Get-PluginsFolder
    if (-not (Test-Path -LiteralPath $folder)) { return @() }

    $approved = @(Read-LocalData -Name 'enabled-plugins')

    return @(Get-ChildItem -LiteralPath $folder -Directory | Sort-Object Name | ForEach-Object {
        $plugin = Read-PluginManifest -Path $_.FullName
        $entry = @($approved | Where-Object { $_.Name -eq $plugin.Name })[0]

        $state = if ($plugin.Problem) { 'broken' }
        elseif (-not $entry) { 'disabled' }
        elseif ($entry.Hash -ne (Get-PluginFingerprint -Path $plugin.Path)) { 'changed' }
        else { 'enabled' }

        $plugin | Add-Member -NotePropertyName 'State' -NotePropertyValue $state
        $plugin
    })
}

function Get-InstalledPlugin {
    param([Parameter(Mandatory = $true)][string]$Name)
    return @(Get-InstalledPlugins | Where-Object { $_.Name -ieq $Name })[0]
}

function Set-PluginApproval {
    param([Parameter(Mandatory = $true)][string]$Name, [string]$Hash = '')

    $items = @(Read-LocalData -Name 'enabled-plugins' | Where-Object { $_.Name -ne $Name })
    if ($Hash) { $items += [pscustomobject]@{ Name = $Name; Hash = $Hash } }
    Save-LocalData -Name 'enabled-plugins' -Items $items
}

function Enable-Plugin {
    param([Parameter(Mandatory = $true)]$Plugin)

    if ($Plugin.Problem) { ShowWarning "This plugin cannot be used: $($Plugin.Problem)"; return 1 }

    # Taken before asking, so a file that changes meanwhile is not approved by accident.
    $hash = Get-PluginFingerprint -Path $Plugin.Path
    ShowWarning "$($Plugin.Name) is code that runs with your permissions."
    ShowInfo "Read it first: $($Plugin.Script)"

    if (-not (Read-YesNo -Prompt "Enable $($Plugin.Name)?")) { ShowInfo 'Not enabled.'; return 0 }
    Set-PluginApproval -Name $Plugin.Name -Hash $hash
    ShowSuccess "Enabled. Run it with: dev $($Plugin.Name)"
    return 0
}

function Install-Plugin {
    <#
    .SYNOPSIS
        Copies a plugin folder into DevTools, then offers to enable it.
    #>
    param([Parameter(Mandatory = $true)][string]$Source)

    if (-not (Test-Path -LiteralPath $Source -PathType Container)) { ShowWarning "Folder not found: $Source"; return 1 }

    $candidate = Read-PluginManifest -Path (Get-Item -LiteralPath $Source).FullName
    if ($candidate.Problem) { ShowWarning "Not installed: $($candidate.Problem)"; return 1 }

    $target = Join-Path (Get-PluginsFolder) $candidate.Name
    if (Test-Path -LiteralPath $target) {
        ShowWarning "$($candidate.Name) is already installed. Remove it first: dev plugins remove $($candidate.Name)"
        return 1
    }

    Ensure-Directory -Path (Get-PluginsFolder)
    Copy-Item -LiteralPath $candidate.Path -Destination $target -Recurse
    $gitFolder = Join-Path $target '.git'
    if (Test-Path -LiteralPath $gitFolder) { Remove-Item -LiteralPath $gitFolder -Recurse -Force }

    ShowSuccess "Installed $($candidate.Name) $($candidate.Version). It is not enabled yet."
    return (Enable-Plugin -Plugin (Read-PluginManifest -Path $target))
}

function Invoke-Plugin {
    <#
    .SYNOPSIS
        Runs an enabled plugin. An error inside it never breaks DevTools itself.
    #>
    param([Parameter(Mandatory = $true)]$Plugin, [AllowEmptyCollection()][string[]]$Arguments = @())

    if ($Plugin.State -ne 'enabled') {
        $reason = switch ($Plugin.State) {
            'changed' { 'Its files changed since you enabled it.' }
            'broken' { $Plugin.Problem }
            default { 'It is not enabled.' }
        }
        ShowWarning "The plugin $($Plugin.Name) did not run. $reason"
        if ($Plugin.State -ne 'broken') { ShowInfo "Check it, then run: dev plugins enable $($Plugin.Name)" }
        return 1
    }

    $context = [pscustomobject]@{
        DevToolsVersion = Get-DevToolsVersion
        WorkspacePath   = $Config.workspacePath
        PluginPath      = $Plugin.Path
        Arguments       = @($Arguments)
    }

    try {
        $global:LASTEXITCODE = 0
        & $Plugin.Script -Context $context | Out-Host
        return $global:LASTEXITCODE
    }
    catch {
        ShowWarning "The plugin $($Plugin.Name) stopped with an error."
        ShowInfo $_.Exception.Message
        return 1
    }
}

function Show-InstalledPlugins {
    $plugins = @(Get-InstalledPlugins)

    if ($plugins.Count -eq 0) {
        ShowInfo 'No plugins installed. DevTools works fully without them.'
        ShowInfo 'Try the example: dev plugins install examples/plugins/hello'
        Write-Host ''
        return
    }

    foreach ($plugin in $plugins) {
        $color = if ($plugin.State -eq 'enabled') { 'Green' } elseif ($plugin.State -eq 'disabled') { 'Gray' } else { 'Yellow' }
        Write-Host "  $($plugin.Name) $($plugin.Version)  [$($plugin.State)]" -ForegroundColor $color
        if ($plugin.Description) { ShowInfo "  $($plugin.Description)" }
        if ($plugin.Problem) { ShowInfo "  $($plugin.Problem)" }
        if ($plugin.State -eq 'changed') { ShowInfo '  Its files changed, so it is switched off until you enable it again.' }
    }
    Write-Host ''
}

function Invoke-PluginsCommand {
    param([AllowEmptyCollection()][string[]]$Arguments = @())

    $action = if ($Arguments.Count -gt 0) { $Arguments[0].ToLower() } else { 'list' }
    $value = (@($Arguments | Select-Object -Skip 1) -join ' ').Trim()

    if ($action -eq 'list') {
        ShowCommandScreen -Heading 'Plugins' -Description @('Optional commands you added to DevTools.')
        Show-InstalledPlugins
        ShowInfo 'dev plugins install <folder> | enable <name> | disable <name> | remove <name>'
        return 0
    }

    if ($action -notin @('install', 'enable', 'disable', 'remove') -or -not $value) {
        ShowInfo 'Usage: dev plugins [list | install <folder> | enable <name> | disable <name> | remove <name>]'
        return 1
    }

    if ($action -eq 'install') {
        # The example ships with DevTools, so its path also works from any other folder.
        $bundled = Join-Path $DevToolsRoot $value
        if (-not (Test-Path -LiteralPath $value) -and (Test-Path -LiteralPath $bundled)) { $value = $bundled }
        return (Install-Plugin -Source $value)
    }

    $plugin = Get-InstalledPlugin -Name $value
    if (-not $plugin) { ShowWarning "No plugin named `"$value`" is installed."; return 1 }

    switch ($action) {
        'enable' { return (Enable-Plugin -Plugin $plugin) }
        'disable' {
            Set-PluginApproval -Name $plugin.Name
            ShowSuccess "Disabled $($plugin.Name)."
            return 0
        }
        'remove' {
            if (-not (Read-YesNo -Prompt "Remove $($plugin.Name) and its folder from DevTools?")) { ShowInfo 'Nothing was removed.'; return 0 }
            Set-PluginApproval -Name $plugin.Name
            Remove-Item -LiteralPath $plugin.Path -Recurse -Force
            ShowSuccess "Removed $($plugin.Name)."
            return 0
        }
    }
}
