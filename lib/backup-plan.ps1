# Backup plan - decides what "dev backup" may touch, before anything changes.
#
# Read-only. Nothing in this file stages, commits, or pushes.

function Get-BackupBlockReason {
    <#
    .SYNOPSIS
        Explains why a repository must not be backed up right now, or returns ''.
    .DESCRIPTION
        Committing in the middle of a merge or rebase would save conflict markers
        as if they were finished work. Pure function over repository facts.
    #>
    param([Parameter(Mandatory = $true)]$Facts)

    switch (Get-RepositoryHealthCode -Facts $Facts) {
        'InvalidRepository' { return 'Git could not read this repository.' }
        'Conflicts' { return 'It has merge conflicts. Resolve them first.' }
        'MergeInProgress' { return 'A merge is in progress. Finish or abort it first.' }
        'RebaseInProgress' { return 'A rebase is in progress. Finish or abort it first.' }
        'OperationInProgress' { return 'A cherry-pick, revert, or bisect is in progress. Finish or abort it first.' }
        'DetachedHead' { return 'It is not on a branch. Switch to a branch first.' }
    }

    if (-not [string]::IsNullOrWhiteSpace($Facts.GitError)) {
        return 'Git could not read this repository.'
    }

    return ''
}

function Get-RepositoryBackupItem {
    <#
    .SYNOPSIS
        Describes the backup work for one repository, or returns $null when there is none.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$RepoPath,
        [Parameter(Mandatory = $true)][string]$Name
    )

    $facts = Get-RepositoryFacts -RepoPath $RepoPath -Name $Name
    $unreadable = (-not $facts.IsGitRepository) -or (-not [string]::IsNullOrWhiteSpace($facts.GitError))

    if (-not $facts.IsDirty -and -not $unreadable) {
        return $null
    }

    return [pscustomobject]@{
        Name        = $Name
        Path        = $RepoPath
        Branch      = $facts.CurrentBranch
        BlockReason = (Get-BackupBlockReason -Facts $facts)
    }
}

function Get-WorkspaceBackupItems {
    param([Parameter(Mandatory = $true)][string]$WorkspacePath)

    $items = @()

    foreach ($repo in @(Get-WorkspaceGitRepos -WorkspacePath $WorkspacePath)) {
        $item = Get-RepositoryBackupItem -RepoPath $repo.FullName -Name $repo.Name
        if ($item) { $items += $item }
    }

    return $items
}
