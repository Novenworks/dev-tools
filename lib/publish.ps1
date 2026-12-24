# Guided publish - put one project on GitHub, or send its latest work there.
#
# Every step that changes something shows what it will do and asks first.
# It never force pushes, merges, or publishes files that look like secrets.

function Get-PublishPlan {
    <#
    .SYNOPSIS
        Works out what publishing a project needs. Read-only.
    #>
    param([Parameter(Mandatory = $true)]$Project)

    $plan = [pscustomobject]@{
        IsRepository = $false; Branch = ''; DefaultBranch = ''; HasOrigin = $false; HasCommits = $false
        Files = @(); SecretFiles = @(); UnpushedCount = 0; BlockReason = ''
    }

    if (-not (Test-ProjectIsGitRepo -Path $Project.FullName)) { return $plan }

    $facts = Get-RepositoryFacts -RepoPath $Project.FullName -Name $Project.Name
    $plan.IsRepository = $true
    $plan.Branch = $facts.CurrentBranch
    $plan.HasOrigin = Test-GitRemoteExists -RepoPath $Project.FullName -RemoteName 'origin'
    $plan.HasCommits = (Invoke-DevToolsGit -RepoPath $Project.FullName -GitArgs @('rev-parse', '--verify', '--quiet', 'HEAD')).Success
    if ($plan.HasOrigin) { $plan.DefaultBranch = Get-RepositoryDefaultBranch -RepoPath $Project.FullName -RemoteName 'origin' }

    $item = Get-RepositoryBackupItem -RepoPath $Project.FullName -Name $Project.Name
    if ($item) {
        $plan.Files = @($item.Files)
        $plan.SecretFiles = @($item.SecretFiles)
        $plan.UnpushedCount = $item.UnpushedCount
        $plan.BlockReason = $item.BlockReason
    }

    # The backup plan skips commits that any remote has. Here, only what GitHub has counts:
    # a secret on a private backup remote would still be new to a public repository.
    if (-not $plan.BlockReason -and $plan.HasCommits) {
        $plan.SecretFiles = @(Get-UnpushedSecretFiles -RepoPath $Project.FullName -RemoteName $(if ($plan.HasOrigin) { 'origin' } else { '' }))
        if ($plan.SecretFiles.Count -gt 0) { $plan.BlockReason = 'Its history contains files that look like secrets. Remove them from the history first.' }
    }

    if (-not $plan.BlockReason -and $facts.Behind -gt 0) {
        $plan.BlockReason = 'GitHub has newer commits. Run dev sync first, then publish.'
    }

    return $plan
}

function Test-RepositoryNameValid {
    param([AllowEmptyString()][string]$Name)
    return ($Name -match '^[A-Za-z0-9._-]{1,100}$' -and $Name -notin @('.', '..') -and $Name -notmatch '\.git$')
}

function Invoke-PublishCommit {
    <#
    .SYNOPSIS
        Shows the changed files and commits them after approval. Returns saved, cancelled, or failed.
    #>
    param([Parameter(Mandatory = $true)]$Project, [Parameter(Mandatory = $true)]$Plan)

    ShowSection -Label 'Files to save in this version'
    Show-BackupFileList -Files $Plan.Files
    Write-Host ''

    $message = "$(Read-Host 'Describe this change (Enter to cancel)')".Trim()
    if (-not $message) { ShowInfo 'Cancelled. Nothing was changed.'; return 'cancelled' }

    if (-not (Read-YesNo -Prompt "Commit $($Plan.Files.Count) file(s) to $($Plan.Branch)?")) {
        ShowInfo 'Cancelled. Nothing was changed.'
        return 'cancelled'
    }

    # The approval covers the files shown above, so look again before staging.
    $current = Get-RepositoryBackupItem -RepoPath $Project.FullName -Name $Project.Name
    if (-not $current -or $current.BlockReason -or @(Get-UnreviewedBackupFiles -Approved $Plan -Current $current).Count -gt 0) {
        ShowWarning 'The files changed while you were reviewing them. Run dev publish again.'
        return 'failed'
    }

    $result = Invoke-DevToolsGit -RepoPath $Project.FullName -GitArgs @('add', '.')
    if ($result.Success) { $result = Invoke-DevToolsGitCommit -RepoPath $Project.FullName -Message $message }
    if (-not $result.Success) {
        ShowWarning 'Git could not save this version.'
        Show-BackupError -Output $result.Output
        return 'failed'
    }

    ShowSuccess 'Saved.'
    return 'saved'
}

function Invoke-PublishNewRepository {
    param([Parameter(Mandatory = $true)]$Project)

    if (-not (Test-RequireGh)) { return 1 }
    if (-not (Test-GhAuthenticated)) {
        ShowWarning 'You are not signed in to GitHub yet. Run Doctor to sign in.'
        return 1
    }

    $owners = @($Config.githubOwners)
    $owner = Read-ConfigValue -Prompt 'GitHub owner' -CurrentValue "$($owners[0])"
    $name = Read-ConfigValue -Prompt 'Repository name' -CurrentValue ($Project.Name -replace '[^A-Za-z0-9._-]', '-')

    if ($owner -notmatch '^[A-Za-z0-9][A-Za-z0-9-]{0,38}$' -or -not (Test-RepositoryNameValid -Name $name)) {
        ShowWarning 'That owner or repository name is not valid on GitHub. Nothing was created.'
        return 1
    }

    $isPublic = Read-YesNo -Prompt 'Make it public? Anyone could read the code.'
    $visibility = if ($isPublic) { 'public' } else { 'private' }

    Write-Host ''
    ShowInfo "This creates $owner/$name on GitHub ($visibility) and uploads this branch."
    if (-not (Read-YesNo -Prompt 'Continue?')) { ShowInfo 'Cancelled. Nothing was created.'; return 0 }

    $output = & gh repo create "$owner/$name" "--$visibility" --source $Project.FullName --remote origin --push 2>&1 | ForEach-Object { "$_" }
    if ($LASTEXITCODE -ne 0) {
        ShowWarning 'GitHub did not finish publishing this project.'
        foreach ($line in @(Get-GitErrorLines -Output ($output -join "`n"))) { ShowInfo $line }
        ShowInfo 'If the repository was created, run dev publish again to upload.'
        return 1
    }

    ShowSuccess "Published: https://github.com/$owner/$name"
    return 0
}

function Invoke-PublishPush {
    param([Parameter(Mandatory = $true)]$Project, [Parameter(Mandatory = $true)]$Plan)

    if (Test-RemoteBranchDeleted -RepoPath $Project.FullName -RemoteName 'origin' -Branch $Plan.Branch) {
        ShowWarning "Not uploaded: $(Get-DeletedBranchReason)"
        return 1
    }

    Write-Host ''
    ShowInfo "This uploads $($Plan.UnpushedCount) commit(s) on $($Plan.Branch) to GitHub."
    if ($Plan.Branch -eq $Plan.DefaultBranch) { ShowInfo "$($Plan.Branch) is the main branch, so this may go live if the site deploys from it." }
    if (-not (Read-YesNo -Prompt 'Upload now?')) { ShowInfo 'Not uploaded. Your work is saved on this computer.'; return 0 }

    $result = Invoke-GitPushToRemote -RepoPath $Project.FullName -RemoteName 'origin' -Branch $Plan.Branch
    if (-not $result.Success) {
        ShowWarning 'The upload did not finish.'
        Show-BackupError -Output $result.Output
        return 1
    }

    ShowSuccess 'Uploaded to GitHub.'
    return 0
}

function Invoke-PublishPullRequestOffer {
    param([Parameter(Mandatory = $true)]$Project, [Parameter(Mandatory = $true)]$Plan)

    if (-not $Plan.DefaultBranch -or $Plan.Branch -eq $Plan.DefaultBranch) { return }
    if (-not (Test-CommandExists 'gh')) { return }
    if (-not (Read-YesNo -Prompt "Open a pull request into $($Plan.DefaultBranch) in your browser?")) { return }

    Push-Location -LiteralPath $Project.FullName
    try {
        $output = & gh pr create --web --base $Plan.DefaultBranch 2>&1 | ForEach-Object { "$_" }
        if ($LASTEXITCODE -ne 0) {
            ShowWarning 'The pull request page could not be opened.'
            foreach ($line in @(Get-GitErrorLines -Output ($output -join "`n"))) { ShowInfo $line }
        }
    }
    finally { Pop-Location }
}

function Invoke-PublishFlow {
    param([string]$Query = '')

    if (-not (Test-RequireGit)) { return 1 }

    if ($Query) { $project = Resolve-SingleProject -Query $Query }
    else {
        $project = Select-Project -Heading 'Publish a Project' -Description @(
            'Put a project on GitHub, or upload its latest changes.'
            'Search by project name, or press Enter to list all projects.'
        )
    }
    if (-not $project) { return 1 }

    ShowCommandScreen -Heading "Publish: $($project.Name)" -Description @('DevTools asks before each step that changes something.')
    $plan = Get-PublishPlan -Project $project

    if (-not $plan.IsRepository) {
        ShowInfo 'This folder is not a Git repository yet.'
        if (-not (Read-YesNo -Prompt 'Start tracking it with Git?')) { ShowInfo 'Cancelled. Nothing was changed.'; return 0 }

        $result = Invoke-DevToolsGit -RepoPath $project.FullName -GitArgs @('init', '-b', 'main')
        if (-not $result.Success) { ShowWarning 'Git could not start here.'; Show-BackupError -Output $result.Output; return 1 }
        $plan = Get-PublishPlan -Project $project
    }

    if ($plan.BlockReason) {
        ShowWarning "Not published: $($plan.BlockReason)"
        Show-BackupFileList -Files $plan.SecretFiles
        return 1
    }

    if ($plan.Files.Count -gt 0) {
        $saved = Invoke-PublishCommit -Project $project -Plan $plan
        if ($saved -ne 'saved') { return $(if ($saved -eq 'cancelled') { 0 } else { 1 }) }
        $plan = Get-PublishPlan -Project $project
        if ($plan.BlockReason) { ShowWarning "Saved, but not uploaded: $($plan.BlockReason)"; return 1 }
    }

    if (-not $plan.HasCommits) { ShowInfo 'There is nothing to publish yet. Add some files first.'; return 0 }
    if (-not $plan.HasOrigin) { return (Invoke-PublishNewRepository -Project $project) }

    if ($plan.UnpushedCount -eq 0) { ShowSuccess 'Everything is already on GitHub.' }
    else {
        $exitCode = Invoke-PublishPush -Project $project -Plan $plan
        if ($exitCode -ne 0) { return $exitCode }
        if ((Get-CommitCountMissingFromRemote -RepoPath $project.FullName -RemoteName 'origin') -gt 0) { return 0 }
    }

    Invoke-PublishPullRequestOffer -Project $project -Plan $plan
    return 0
}
