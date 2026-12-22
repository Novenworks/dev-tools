function Invoke-DevToolsMenuAction {
    param(
        [Parameter(Mandatory = $true)]
        [scriptblock]$Action
    )

    & $Action
    Wait-ForKey
}

function Invoke-MainMenu {
    while ($true) {
        ShowHeader -Clear -Menu

        ShowMainMenuOptions

        $choice = Read-Host 'Choose an option'

        switch ($choice) {
            '1' { $script:NextScreen = 'home'; return }
            '2' { $script:NextScreen = 'quick'; return }
            '3' {
                Invoke-RecentProjectsFlow
                if ($script:NextScreen) { return }
                Wait-ForKey
            }
            '4' { Invoke-DevToolsMenuAction { Invoke-ProjectInfoFlow } }
            '5' { Invoke-DevToolsMenuAction { . (Join-Path $DevToolsRoot 'commands\doctor.ps1') } }
            '6' {
                Invoke-DevToolsMenuAction {
                    . (Join-Path $DevToolsRoot 'commands\configure.ps1')
                    $script:Config = Set-ScriptConfig
                }
            }
            '7' { Invoke-DevToolsMenuAction { . (Join-Path $DevToolsRoot 'commands\settings.ps1') } }
            '8' { Invoke-DevToolsMenuAction { . (Join-Path $DevToolsRoot 'commands\clone.ps1') } }
            '9' { Invoke-DevToolsMenuAction { . (Join-Path $DevToolsRoot 'commands\sync.ps1') } }
            '10' { Invoke-RepositoryHealthFlow }
            '11' { Invoke-RepositoryMaintenanceMenu }
            '12' { Invoke-DevToolsMenuAction { . (Join-Path $DevToolsRoot 'commands\backup.ps1') } }
            '13' { Invoke-DevToolsMenuAction { . (Join-Path $DevToolsRoot 'commands\open.ps1') } }
            '14' { Invoke-DeploymentManagerMenu -ConfigObject $Config | Out-Null }
            '15' { Invoke-FavoritesFlow }
            '16' { Invoke-DevToolsMenuAction { $null = Invoke-StartCommand } }
            '17' { Invoke-DevToolsMenuAction { $null = Invoke-SummaryCommand } }
            '18' { Invoke-DevToolsMenuAction { $null = Invoke-ProjectProfileFlow } }
            '19' { Invoke-DevToolsMenuAction { $null = Invoke-PublishFlow } }
            '20' { Invoke-WorkspaceMenu }
            '21' { Invoke-DevToolsMenuAction { $null = Invoke-PluginsCommand } }
            '22' { Invoke-DevToolsMenuAction { . (Join-Path $DevToolsRoot 'commands\help.ps1') } }
            '23' { return }
            default {
                ShowError 'That option is not available. Please choose a number from the menu.'
                Wait-ForKey
            }
        }
    }
}

Invoke-MainMenu
