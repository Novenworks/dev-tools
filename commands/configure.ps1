function Read-WizardSetting {
    param(
        [Parameter(Mandatory = $true)][string]$Label,
        [Parameter(Mandatory = $true)][string]$Explanation,
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$CurrentValue,
        [string]$Hint = 'Or type a new value:'
    )

    Write-Host $Label -ForegroundColor Cyan
    ShowInfo $Explanation
    Write-Host ''
    return (Read-SettingValue -Label $Label -CurrentValue $CurrentValue -Hint $Hint)
}

function Invoke-ConfigureWizard {
    while ($true) {
        ShowCommandScreen -Heading 'Setup Wizard' -Description @(
            "Let's configure DevTools for your computer."
            'This usually takes less than a minute.'
        )

        $currentOwners = (@($Config.githubOwners) | ForEach-Object { $_.ToString() }) -join ', '

        # The example owner is not yours, so first setup suggests the signed-in account.
        if ($script:FirstRun) { $currentOwners = Get-GhUserName }

        $workspacePath = Read-WizardSetting `
            -Label 'Workspace' `
            -Explanation 'This is where DevTools stores and manages your Git repositories.' `
            -CurrentValue $Config.workspacePath `
            -Hint 'Or type a new workspace path:'

        $ownersInput = Read-WizardSetting `
            -Label 'GitHub Owners' `
            -Explanation 'Enter one or more GitHub usernames or organizations separated by commas.' `
            -CurrentValue $currentOwners `
            -Hint 'Or type one or more owners separated by commas:'

        # A few tries, so input that ended can never loop forever.
        for ($try = 0; $try -lt 3 -and [string]::IsNullOrWhiteSpace($ownersInput); $try++) {
            ShowWarning 'At least one GitHub owner is needed. Your own user name is fine.'
            $ownersInput = "$(Read-Host 'GitHub Owners')"
        }

        Write-Host 'Default Editor' -ForegroundColor Cyan
        ShowInfo 'Choose which editor opens when selecting Open Project.'
        Write-Host ''
        $defaultEditor = Read-EditorSetting -CurrentEditor $Config.defaultEditor

        $autoBackupMessage = Read-WizardSetting `
            -Label 'Backup Message' `
            -Explanation 'This message is used when creating automatic backup commits.' `
            -CurrentValue $Config.autoBackupMessage `
            -Hint 'Or type a new backup message:'

        $githubOwners = @(
            $ownersInput.Split(',') |
                ForEach-Object { $_.Trim() } |
                Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
        )

        Write-Host ''
        ShowScreenTitle -Title 'Everything look good?'
        ShowReviewBlock -Label 'Workspace' -Value $workspacePath
        ShowReviewBlock -Label 'GitHub Owners' -Value ($githubOwners -join ', ')
        ShowReviewBlock -Label 'Default Editor' -Value (Get-EditorDisplayName -Editor $defaultEditor)
        ShowReviewBlock -Label 'Backup Message' -Value $autoBackupMessage

        if (-not (ShowSavePrompt)) {
            continue
        }

        # Start from the current file, so settings this wizard does not ask about
        # (deployments, backup, syncConcurrency) are kept.
        try { $newConfig = Import-DevToolsConfigRaw }
        catch { $newConfig = [pscustomobject]@{ autoUpdate = $false } }

        $answers = @{
            workspacePath     = $workspacePath
            githubOwners      = $githubOwners
            defaultEditor     = $defaultEditor
            autoBackupMessage = $autoBackupMessage
        }

        foreach ($key in $answers.Keys) {
            $newConfig | Add-Member -NotePropertyName $key -NotePropertyValue $answers[$key] -Force
        }

        try {
            Save-DevToolsConfig -ConfigObject $newConfig
            $script:Config = Set-ScriptConfig
            Ensure-Directory -Path $script:Config.workspacePath

            Write-Host ''
            Show-SavedConfiguration

            if ($script:FirstRun) {
                ShowSuccess 'Welcome to DevTools.'
                $script:FirstRun = $false
            }

            Wait-ForKey -Message 'Press Enter to return.'
            return
        }
        catch {
            ShowWarning $_.Exception.Message
            ShowInfo 'Please review your settings and try again.'
            Wait-ForKey -Message 'Press Enter to continue'
        }
    }
}

Invoke-ConfigureWizard
