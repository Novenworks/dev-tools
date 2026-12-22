# Workspace profiles - switch between sets of folder, GitHub owners, and editor.
#
# Stored in config.json. The active values stay in the normal settings, so every
# other command keeps reading the same three fields it always has.

function Get-WorkspaceProfiles {
    return @($Config.workspaceProfiles | Where-Object { $_ -and $_.name })
}

function Get-ActiveWorkspaceName {
    return "$($Config.activeWorkspace)"
}

function Test-WorkspaceProfileName {
    param([AllowEmptyString()][string]$Name)
    return $Name -match '^[A-Za-z0-9][A-Za-z0-9 _-]{0,30}$'
}

function New-WorkspaceProfile {
    param([Parameter(Mandatory = $true)][string]$Name, [Parameter(Mandatory = $true)]$Source)

    return [pscustomobject]@{
        name          = $Name
        workspacePath = "$($Source.workspacePath)"
        githubOwners  = @($Source.githubOwners)
        defaultEditor = "$($Source.defaultEditor)"
    }
}

function Set-WorkspaceProfileEntry {
    <#
    .SYNOPSIS
        Adds or replaces one entry in a list of workspace profiles. Pure function.
    #>
    param([AllowEmptyCollection()][array]$Profiles = @(), [Parameter(Mandatory = $true)]$Entry)
    return @(@($Profiles | Where-Object { $_.name -ine $Entry.name }) + $Entry | Sort-Object name)
}

function Get-CurrentWorkspaceName {
    <#
    .SYNOPSIS
        Returns the active workspace, or an unused name for settings that were never saved as one.
    #>
    $name = Get-ActiveWorkspaceName
    if ($name) { return $name }

    $taken = @(Get-WorkspaceProfiles | ForEach-Object { $_.name })
    $name = 'default'
    for ($i = 2; $taken -contains $name; $i++) { $name = "default-$i" }
    return $name
}

function Get-WorkspaceProfilesWithCurrent {
    <#
    .SYNOPSIS
        Returns the profiles, with today's settings written into the active one.
    .DESCRIPTION
        Settings and Configure change the live values. Without this, switching
        away would throw those changes out. Settings that were never saved as a
        profile are kept as "default", or "default-2" when that name is taken.
    #>
    $profiles = @(Get-WorkspaceProfiles)
    $active = Get-CurrentWorkspaceName
    return @(Set-WorkspaceProfileEntry -Profiles $profiles -Entry (New-WorkspaceProfile -Name $active -Source $Config))
}

function Save-CurrentWorkspaceProfile {
    param([Parameter(Mandatory = $true)][string]$Name)

    $profiles = @(Get-WorkspaceProfiles)
    if (Get-ActiveWorkspaceName) { $profiles = @(Get-WorkspaceProfilesWithCurrent) }
    $profiles = Set-WorkspaceProfileEntry -Profiles $profiles -Entry (New-WorkspaceProfile -Name $Name -Source $Config)
    $script:Config = Update-DevToolsConfig -Updates @{ workspaceProfiles = @($profiles); activeWorkspace = $Name }
}

function Switch-WorkspaceProfile {
    <#
    .SYNOPSIS
        Makes a saved workspace the active one. Returns false when the name is unknown.
    #>
    param([Parameter(Mandatory = $true)][string]$Name)

    $target = @(Get-WorkspaceProfiles | Where-Object { $_.name -ieq $Name })[0]
    if (-not $target) { return $false }

    if ($target.name -ieq (Get-ActiveWorkspaceName)) { return $true }

    $script:Config = Update-DevToolsConfig -Updates @{
        workspaceProfiles = @(Get-WorkspaceProfilesWithCurrent)
        activeWorkspace   = $target.name
        workspacePath     = $target.workspacePath
        githubOwners      = @($target.githubOwners)
        defaultEditor     = $target.defaultEditor
    }
    return $true
}

function Remove-WorkspaceProfile {
    <#
    .SYNOPSIS
        Forgets a saved workspace. Its folder and repositories are not touched.
    #>
    param([Parameter(Mandatory = $true)][string]$Name)

    $profiles = @(Get-WorkspaceProfiles)
    $remaining = @($profiles | Where-Object { $_.name -ine $Name })
    if ($remaining.Count -eq $profiles.Count) { return $false }

    $updates = @{ workspaceProfiles = $remaining }
    if ($Name -ieq (Get-ActiveWorkspaceName)) { $updates.activeWorkspace = '' }
    $script:Config = Update-DevToolsConfig -Updates $updates
    return $true
}

function Show-WorkspaceProfiles {
    $profiles = @(Get-WorkspaceProfiles)
    $active = Get-ActiveWorkspaceName

    if ($profiles.Count -eq 0) {
        ShowInfo 'No saved workspaces yet.'
        ShowInfo 'Save the one you use now with: dev workspace save <name>'
        Write-Host ''
        return
    }

    for ($i = 0; $i -lt $profiles.Count; $i++) {
        $entry = $profiles[$i]
        $isActive = $entry.name -ieq $active
        # The live settings are the truth for the active one.
        if ($isActive) { $entry = New-WorkspaceProfile -Name $entry.name -Source $Config }
        $color = if ($isActive) { 'Green' } else { 'Gray' }
        Write-Host ("  {0}  {1}{2}" -f ($i + 1), $entry.name, $(if ($isActive) { '  (active)' } else { '' })) -ForegroundColor $color
        ShowInfo "   $($entry.workspacePath)  |  $(@($entry.githubOwners) -join ', ')  |  $(Get-EditorDisplayName -Editor $entry.defaultEditor)"
    }
    Write-Host ''
}

function Invoke-AddWorkspaceFlow {
    param([Parameter(Mandatory = $true)][string]$Name)

    if (@(Get-WorkspaceProfilesWithCurrent | Where-Object { $_.name -ieq $Name }).Count -gt 0) {
        ShowWarning "A workspace named `"$Name`" already exists."
        return 1
    }

    $path = Read-SettingValue -Label 'Workspace folder' -CurrentValue $Config.workspacePath -Hint 'Or type the folder for this workspace:'
    $ownerText = Read-SettingValue -Label 'GitHub Owners' -CurrentValue (@($Config.githubOwners) -join ', ') -Hint 'Or type one or more owners separated by commas:'
    $editor = Read-EditorSetting -CurrentEditor $Config.defaultEditor
    $owners = @($ownerText.Split(',') | ForEach-Object { $_.Trim() } | Where-Object { $_ })

    if ($owners.Count -eq 0) {
        ShowWarning 'At least one GitHub owner is required. Nothing was saved.'
        return 1
    }

    $entry = New-WorkspaceProfile -Name $Name -Source ([pscustomobject]@{ workspacePath = $path; githubOwners = $owners; defaultEditor = $editor })
    $active = Get-CurrentWorkspaceName
    $script:Config = Update-DevToolsConfig -Updates @{
        workspaceProfiles = @(Set-WorkspaceProfileEntry -Profiles @(Get-WorkspaceProfilesWithCurrent) -Entry $entry)
        activeWorkspace   = $active
    }
    ShowSuccess "Saved the workspace `"$Name`"."

    if (Read-YesNo -Prompt 'Switch to it now?' -Default $true) { return (Invoke-UseWorkspace -Name $Name) }
    return 0
}

function Invoke-UseWorkspace {
    param([Parameter(Mandatory = $true)][string]$Name)

    if (-not (Switch-WorkspaceProfile -Name $Name)) {
        ShowWarning "There is no workspace named `"$Name`"."
        Show-WorkspaceProfiles
        return 1
    }

    ShowSuccess "Now using $(Get-ActiveWorkspaceName): $($Config.workspacePath)"
    if (-not (Test-Path -LiteralPath $Config.workspacePath)) {
        if (Read-YesNo -Prompt 'That folder does not exist yet. Create it?' -Default $true) { Ensure-Directory -Path $Config.workspacePath }
    }
    return 0
}

function Invoke-WorkspaceMenu {
    while ($true) {
        ShowCommandScreen -Heading 'Workspaces' -Description @('Switch between sets of folder, GitHub owners, and editor.')
        Show-WorkspaceProfiles
        $profiles = @(Get-WorkspaceProfiles)

        Write-Host '  A  Add a workspace'
        if ($profiles.Count -gt 0) { Write-Host '  R  Remove a workspace' }
        Write-Host '  B  Back'
        Write-Host ''
        $choice = "$(Read-Host 'Workspace number or letter')".Trim()

        if ($choice -match '^[Bb]?$') { return }

        if ($choice -match '^[Aa]$') {
            $name = "$(Read-Host 'Name for the new workspace')".Trim()
            if (Test-WorkspaceProfileName -Name $name) { $null = Invoke-AddWorkspaceFlow -Name $name }
            else { ShowWarning 'Use up to 31 letters, numbers, spaces, - or _.' }
            continue
        }

        $removing = $choice -match '^[Rr]$' -and $profiles.Count -gt 0
        if ($removing) { $choice = "$(Read-Host 'Number to remove')".Trim() }
        $selected = Get-ListItemByNumber -Items $profiles -Choice $choice

        if (-not $selected) { ShowWarning 'Choose a number from the list, or a letter.'; continue }

        if ($removing) {
            $null = Remove-WorkspaceProfile -Name $selected.name
            ShowSuccess "Removed `"$($selected.name)`". Its folder was not touched."
        }
        else { $null = Invoke-UseWorkspace -Name $selected.name }
    }
}

function Invoke-WorkspaceCommand {
    param([AllowEmptyCollection()][string[]]$Arguments = @())

    if ($Arguments.Count -eq 0) { Invoke-WorkspaceMenu; return 0 }

    $action = $Arguments[0].ToLower()
    $name = (@($Arguments | Select-Object -Skip 1) -join ' ').Trim()

    if ($action -eq 'list') { Show-WorkspaceProfiles; return 0 }

    if ($action -notin @('save', 'add', 'use', 'remove') -or -not $name) {
        ShowInfo 'Usage: dev workspace [list | use <name> | add <name> | save <name> | remove <name>]'
        return 1
    }

    if ($action -in @('save', 'add') -and -not (Test-WorkspaceProfileName -Name $name)) {
        ShowWarning 'Use up to 31 letters, numbers, spaces, - or _.'
        return 1
    }

    switch ($action) {
        'use' { return (Invoke-UseWorkspace -Name $name) }
        'add' { return (Invoke-AddWorkspaceFlow -Name $name) }
        'save' {
            Save-CurrentWorkspaceProfile -Name $name
            ShowSuccess "Saved your current settings as `"$name`"."
            return 0
        }
        'remove' {
            if (Remove-WorkspaceProfile -Name $name) { ShowSuccess "Removed `"$name`". Its folder was not touched."; return 0 }
            ShowWarning "There is no workspace named `"$name`"."
            return 1
        }
    }
}
