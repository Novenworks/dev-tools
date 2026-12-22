function Invoke-HomeDashboard {
    while ($true) {
        $screen = Show-HomeScreen
        $choice = Read-Host 'Choose an option'

        if ($choice -match '^[Oo]$' -and @(Get-RecentProjects).Count -gt 0) {
            Invoke-RecentProjectsPicker
            continue
        }

        $selected = @($screen.Actions | Where-Object { $_.Key -eq $choice } | Select-Object -First 1)

        if (-not $selected) {
            ShowWarning 'Please choose a number from the menu.'
            Wait-ForKey -Message 'Press Enter to try again'
            continue
        }

        switch ($selected.Action) {
            'fix-primary' {
                Invoke-HomePrimaryFix -CheckId $selected.CheckId
            }
            'menu' {
                $script:NextScreen = 'menu'
                return
            }
            'doctor' {
                . (Join-Path $DevToolsRoot 'commands\doctor.ps1')
                Wait-ForKey -Message 'Press Enter to return to Home'
            }
            'configure' {
                . (Join-Path $DevToolsRoot 'commands\configure.ps1')
                $script:Config = Set-ScriptConfig
            }
            'settings' {
                . (Join-Path $DevToolsRoot 'commands\settings.ps1')
            }
            'quick' {
                $script:NextScreen = 'quick'
                return
            }
            'recent' {
                Invoke-RecentProjectsFlow
                if ($script:NextScreen) { return }
                Wait-ForKey -Message 'Press Enter to return to Home'
            }
            'exit' { return }
        }
    }
}

Invoke-HomeDashboard
