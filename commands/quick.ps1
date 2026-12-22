function Show-QuickActionsMenu {
    ShowContextHeader -Clear

    Write-Host 'Quick Actions' -ForegroundColor Cyan
    Write-Host ''
    Write-Host 'What would you like to do?' -ForegroundColor DarkGray
    Write-Host ''
    Write-Host '  1  Open Recent Project'
    Write-Host '  2  Open Project Search'
    Write-Host '  3  Repository Health'
    Write-Host '  4  Sync Repositories'
    Write-Host '  5  Clone Missing Repositories'
    Write-Host '  6  Repository Maintenance'
    Write-Host '  7  Favorites'
    Write-Host '  8  Start a Project'
    Write-Host '  9  Main Menu'
    Write-Host '  10 Exit'
    Write-Host ''
    Write-Host 'Type a number and press Enter.' -ForegroundColor DarkGray
    Write-Host ''
}

function Invoke-QuickActions {
    while ($true) {
        Show-QuickActionsMenu
        $choice = Read-Host 'Choose an option'

        switch ($choice) {
            '1' {
                Invoke-RecentProjectsFlow
                if ($script:NextScreen) { return }
            }
            '2' { Invoke-OpenProjectFlow }
            '3' { Invoke-DevToolsSubcommand -CommandName 'status' }
            '4' { Invoke-DevToolsSubcommand -CommandName 'sync' }
            '5' { Invoke-DevToolsSubcommand -CommandName 'clone' }
            '6' { Invoke-DevToolsSubcommand -CommandName 'repos' }
            '7' { Invoke-FavoritesFlow }
            '8' {
                $null = Invoke-StartCommand
                Wait-ForKey -Message 'Press Enter to continue'
            }
            '9' {
                $script:NextScreen = 'menu'
                return
            }
            '10' { return }
            default {
                ShowWarning 'Please choose a number from the menu.'
                Wait-ForKey -Message 'Press Enter to try again'
            }
        }
    }
}

Invoke-QuickActions
