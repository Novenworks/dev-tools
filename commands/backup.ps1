# dev backup - safe backup workflow, with an optional secondary remote.
#
# Backup never commits or pushes without confirmation. "setup" and "status"
# are read-only/local-only (no push); only the default flow pushes.

$backupArgs = @($script:DevToolsCommandArgs)
$backupSubCommand = ''

foreach ($argument in $backupArgs) {
    if ([string]::IsNullOrWhiteSpace($argument)) { continue }
    $backupSubCommand = ([string]$argument).ToLower()
    break
}

switch ($backupSubCommand) {
    'setup' {
        ShowCommandScreen -Heading 'Backup Setup' -Description @(
            'Configure an optional secondary remote (GitLab or Bitbucket).'
        )
        $exitCode = Invoke-BackupSetupCommand -ConfigObject $Config -WorkspacePath $Config.workspacePath
        Wait-ForKey
        exit $exitCode
    }
    'status' {
        ShowCommandScreen -Heading 'Backup Status' -Description @(
            'Which repositories have a secondary backup remote configured.'
        )
        $exitCode = Invoke-BackupStatusCommand -ConfigObject $Config -WorkspacePath $Config.workspacePath
        Wait-ForKey
        exit $exitCode
    }
    '' {
        # falls through to the default backup-and-push flow below
    }
    default {
        ShowError "Unknown backup command: $backupSubCommand"
        ShowInfo 'Valid: dev backup, dev backup setup, dev backup status'
        Wait-ForKey
        exit 1
    }
}

ShowCommandScreen -Heading 'Backup Changes' -Description @(
    'Save work that exists only on this computer.'
)

if (-not (Test-RequireGit)) {
    Wait-ForKey
    exit 1
}

$backupConfig = Get-BackupConfig -ConfigObject $Config
$secondaryLabel = if ($backupConfig.Provider) { Get-BackupProviderDisplayName -Provider $backupConfig.Provider } else { 'Backup' }

ShowInfo 'Looking for unsaved work...'
$backupItems = @(Get-WorkspaceBackupItems -WorkspacePath $Config.workspacePath -SecondaryRemoteName $backupConfig.RemoteName)
$changedRepos = @($backupItems | Where-Object { -not $_.BlockReason })
$blockedRepos = @($backupItems | Where-Object { $_.BlockReason })

if ($blockedRepos.Count -gt 0) {
    ShowSection -Label 'Skipped - needs your attention'
    foreach ($repo in $blockedRepos) {
        Write-Host "  $($repo.Name)" -ForegroundColor Yellow
        ShowInfo "  $($repo.BlockReason)"
        Show-BackupFileList -Files $repo.SecretFiles
    }

    Write-Host ''
}

if ($changedRepos.Count -eq 0 -and $blockedRepos.Count -gt 0) {
    ShowWarning 'Nothing was backed up. Fix the repositories above, then run dev backup again.'
    Wait-ForKey
    exit 1
}

if ($changedRepos.Count -eq 0) {
    ShowSuccess 'Everything looks good. No backup needed right now.'

    $localOnly = @(Get-WorkspaceGitRepos -WorkspacePath $Config.workspacePath | Where-Object {
        -not (Test-GitRemoteExists -RepoPath $_.FullName -RemoteName 'origin')
    })

    if ($localOnly.Count -gt 0) {
        ShowInfo "Not on GitHub, because no 'origin' remote is set: $(($localOnly | ForEach-Object { $_.Name }) -join ', ')"
    }

    Wait-ForKey
    exit 0
}

ShowSection -Label 'Repositories'
foreach ($repo in $changedRepos) {
    Write-Host "  $($repo.Name) ($($repo.Branch))" -ForegroundColor Yellow
    Show-BackupFileList -Files $repo.Files

    if ($repo.UnpushedCount -gt 0) {
        ShowInfo "  $($repo.UnpushedCount) saved commit(s) not on GitHub yet"
    }

    if ($repo.NeedsSecondary) {
        ShowInfo "  Not fully copied to $secondaryLabel yet"
    }
}

Write-Host ''
Write-Host '[Y] Yes' -ForegroundColor Green
Write-Host '[N] Cancel' -ForegroundColor DarkGray
Write-Host ''
$confirm = Read-Host 'Create backup commits and push them now?'

if ($confirm -notmatch '^[Yy]$') {
    ShowInfo 'Backup cancelled. Your changes are still on your computer.'
    Wait-ForKey
    exit 0
}

Write-Host ''

$timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm'
$message = "$($Config.autoBackupMessage) $timestamp"

$rows = @()
$primaryOk = 0
$primaryTotal = 0
$secondaryOk = 0
$secondaryTotal = 0

$backupIndex = 0

foreach ($repo in $changedRepos) {
    $backupIndex++
    ShowInfo (Format-StepProgress -Index $backupIndex -Total $changedRepos.Count -Text "Saving $($repo.Name)...")

    # The approval covers the files shown above, so look again before staging.
    $current = Get-RepositoryBackupItem -RepoPath $repo.Path -Name $repo.Name -SecondaryRemoteName $backupConfig.RemoteName
    $changedSinceReview = ''

    if ($current -and $current.BlockReason) {
        $changedSinceReview = $current.BlockReason
    }
    elseif (@(Get-UnreviewedBackupFiles -Approved $repo -Current $current).Count -gt 0) {
        $changedSinceReview = 'New files appeared after you reviewed the list. Run dev backup again.'
    }
    elseif ($current -and ($current.Branch -ne $repo.Branch -or $current.UnpushedCount -gt $repo.UnpushedCount)) {
        $changedSinceReview = 'Its branch or commits changed after you reviewed the list. Run dev backup again.'
    }
    elseif ($repo.NeedsPrimary -and (Test-RemoteBranchDeleted -RepoPath $repo.Path -RemoteName 'origin' -Branch $repo.Branch)) {
        $changedSinceReview = Get-DeletedBranchReason
    }

    if ($changedSinceReview) {
        ShowWarning "Skipped $($repo.Name): $changedSinceReview"
        $repo.BlockReason = $changedSinceReview
        $blockedRepos += $repo
        continue
    }

    Push-Location -LiteralPath $repo.Path
    try {
        # Counted before any step can fail, so a failure is never reported as 0/0.
        if ($repo.NeedsPrimary) { $primaryTotal++ }

        if ($repo.Files.Count -gt 0) {
            $addOutput = (git add . 2>&1 | ForEach-Object { "$_" }) -join "`n"
            $addExit = $LASTEXITCODE
            if ($addExit -ne 0) {
                ShowWarning "Could not prepare $($repo.Name)"
                Show-BackupError -Output $addOutput
                $rows += [pscustomobject]@{ Name = $repo.Name; HasPrimary = $true; PrimaryOk = $false; HasSecondary = $false; SecondaryOk = $false }
                continue
            }

            $commit = Invoke-DevToolsGitCommit -RepoPath $repo.Path -Message $message
            if (-not $commit.Success) {
                ShowWarning "Could not save $($repo.Name)"
                Show-BackupError -Output $commit.Output
                $rows += [pscustomobject]@{ Name = $repo.Name; HasPrimary = $true; PrimaryOk = $false; HasSecondary = $false; SecondaryOk = $false }
                continue
            }
        }

        $primaryRowOk = $false

        if ($repo.NeedsPrimary) {
            $primaryResult = Invoke-GitPushToRemote -RepoPath $repo.Path -RemoteName 'origin' -Branch $repo.Branch
            $primaryRowOk = $primaryResult.Success

            if ($primaryRowOk) {
                $primaryOk++
                ShowSuccess "Saved: $($repo.Name)"
            }
            else {
                ShowWarning "Could not upload $($repo.Name) to GitHub"
                Show-BackupError -Output $primaryResult.Output
            }
        }

        $hasSecondary = Test-GitRemoteExists -RepoPath $repo.Path -RemoteName $backupConfig.RemoteName
        $secondaryRowOk = $false

        if ($hasSecondary) {
            $secondaryTotal++
            # Attempted independently of the primary result: the local commit
            # already exists, so a failed GitHub push should not cost the user
            # their secondary copy too.
            $secondaryResult = Invoke-GitBackupPush -RepoPath $repo.Path -RemoteName $backupConfig.RemoteName
            $secondaryRowOk = $secondaryResult.Success

            if ($secondaryRowOk) {
                $secondaryOk++
            }
            else {
                ShowWarning "Could not upload $($repo.Name) to $secondaryLabel"
                Show-BackupError -Output $secondaryResult.Output
            }
        }

        $rows += [pscustomobject]@{
            Name         = $repo.Name
            HasPrimary   = $repo.NeedsPrimary
            PrimaryOk    = $primaryRowOk
            HasSecondary = $hasSecondary
            SecondaryOk  = $secondaryRowOk
        }
    }
    finally {
        Pop-Location
    }
}

Write-Host ''
ShowSection -Label 'Summary'

foreach ($row in $rows) {
    Write-Host "$($row.Name)" -ForegroundColor Cyan

    if ($row.HasPrimary) {
        $primaryIcon = if ($row.PrimaryOk) { Get-UiIcon -Name 'pass' } else { Get-UiIcon -Name 'fail' }
        $primaryColor = if ($row.PrimaryOk) { 'Green' } else { 'Yellow' }
        Write-Host "  $primaryIcon GitHub" -ForegroundColor $primaryColor
    }

    if ($row.HasSecondary) {
        $secondaryIcon = if ($row.SecondaryOk) { Get-UiIcon -Name 'pass' } else { Get-UiIcon -Name 'warn' }
        $secondaryColor = if ($row.SecondaryOk) { 'Green' } else { 'Yellow' }
        $secondarySuffix = if ($row.SecondaryOk) { '' } else { ' failed' }
        Write-Host "  $secondaryIcon $secondaryLabel$secondarySuffix" -ForegroundColor $secondaryColor
    }

    Write-Host ''
}

if ($primaryTotal -gt 0) {
    ShowInfo "Primary: $primaryOk/$primaryTotal"
}
if ($secondaryTotal -gt 0) {
    ShowInfo "Secondary: $secondaryOk/$secondaryTotal"
}

if ($blockedRepos.Count -gt 0) {
    ShowInfo "Skipped: $($blockedRepos.Count)"
}

$complete = $blockedRepos.Count -eq 0 -and $primaryOk -eq $primaryTotal -and $secondaryOk -eq $secondaryTotal
if ($complete) { ShowSuccess 'Backup complete.' }
else { ShowWarning 'Backup finished with some issues.' }

Wait-ForKey
exit $(if ($complete) { 0 } else { 1 })
