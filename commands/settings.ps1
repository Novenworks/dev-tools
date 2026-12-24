function Save-Setting {
    param([Parameter(Mandatory = $true)][hashtable]$Updates)

    try {
        # First, so a folder that cannot be created never becomes the saved workspace.
        $folder = $Updates['workspacePath']
        if ($folder) {
            if (-not (Test-Path -LiteralPath $folder)) { New-Item -ItemType Directory -Force -Path $folder -ErrorAction Stop | Out-Null }
            if (-not (Test-Path -LiteralPath $folder -PathType Container)) { throw "The folder $folder could not be created." }
        }

        $script:Config = Update-DevToolsConfig -Updates $Updates
        Show-SavedConfiguration
    }
    catch {
        ShowWarning "Not saved: $($_.Exception.Message)"
    }

    Wait-ForKey
}

function Show-SettingsMenu {
    while ($true) {
        ShowCommandScreen -Heading 'Settings' -Description @(
            'Update your DevTools preferences.'
        ) -Clear

        Write-Host '  1  Workspace'
        Write-Host '  2  GitHub Owners'
        Write-Host '  3  Default Editor'
        Write-Host '  4  Backup Commit Message'
        Write-Host '  5  About DevTools'
        Write-Host '  6  Back'
        Write-Host ''

        $choice = Read-Host 'Choose an option'

        switch ($choice) {
            '1' {
                $value = Read-SettingValue -Label 'Workspace' -CurrentValue $Config.workspacePath -Hint 'Or enter a new location.'
                Save-Setting -Updates @{ workspacePath = $value }
            }
            '2' {
                $currentOwners = (@($Config.githubOwners) -join ', ')
                $value = Read-SettingValue -Label 'GitHub Owners' -CurrentValue $currentOwners -Hint 'Or enter a new value.'
                $owners = @($value.Split(',') | ForEach-Object { $_.Trim() } | Where-Object { $_ })
                Save-Setting -Updates @{ githubOwners = $owners }
            }
            '3' {
                $value = Read-EditorSetting -CurrentEditor $Config.defaultEditor
                Save-Setting -Updates @{ defaultEditor = $value }
            }
            '4' {
                $value = Read-SettingValue -Label 'Backup Commit Message' -CurrentValue $Config.autoBackupMessage -Hint 'Or enter a new value.'
                Save-Setting -Updates @{ autoBackupMessage = $value }
            }
            '5' {
                ShowContextHeader -Clear
                ShowAboutScreen
                Wait-ForKey
            }
            '6' { return }
            default {
                ShowWarning 'Please choose a number from the menu.'
                Wait-ForKey -Message 'Press Enter to try again'
            }
        }
    }
}

Show-SettingsMenu
