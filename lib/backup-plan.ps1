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

function Test-SecretLikeFileName {
    <#
    .SYNOPSIS
        Returns true when a file name usually means credentials. Pure function.
    .DESCRIPTION
        Matches names only, never contents. Templates such as .env.example are
        meant to be shared, so they are allowed.
    #>
    param([Parameter(Mandatory = $true)][AllowEmptyString()][string]$Path)

    $name = @($Path -split '[\\/]')[-1]

    if ($name -match '\.(example|sample|template|dist)$') { return $false }
    if ($name -match '^\.env(\..+)?$' -or $name -match '\.env$') { return $true }
    if ($name -match '\.(pem|key|p12|pfx|jks|keystore|ppk)$') { return $true }
    if ($name -match '^id_(rsa|dsa|ecdsa|ed25519)$') { return $true }

    return ($name -in @('.dev.vars', '.netrc', '.pypirc', '.git-credentials', 'credentials.json', 'secrets.json', 'secrets.yml', 'secrets.yaml'))
}

function ConvertFrom-GitPorcelainZ {
    <#
    .SYNOPSIS
        Parses `git status --porcelain=v1 -z` into changed files. Pure function.
    .DESCRIPTION
        The NUL-separated form is used because it never quotes or escapes names.
        IsNew is true for files the last commit does not contain.
    #>
    param([AllowEmptyString()][string]$Text = '')

    $files = @()
    $fields = @($Text -split "`0")

    for ($i = 0; $i -lt $fields.Count; $i++) {
        $field = $fields[$i]
        if ($field.Length -lt 4) { continue }

        $code = $field.Substring(0, 2)

        # Renames and copies are followed by a second field: the original name.
        $isRenamed = $code -match '[RC]'
        if ($isRenamed) { $i++ }

        $files += [pscustomobject]@{
            Path      = $field.Substring(3)
            IsNew     = ($isRenamed -or $code -match '[?A]')
            IsDeleted = ($code[1] -eq 'D' -or $code -eq 'D ')
        }
    }

    return $files
}

function Get-CommitCountMissingFromRemote {
    <#
    .SYNOPSIS
        Counts commits that no branch on the named remote contains.
    .DESCRIPTION
        Uses the local copy of the remote's branches, so it needs no network.
        -AllBranches checks every local branch instead of only the current one.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$RepoPath,
        [Parameter(Mandatory = $true)][string]$RemoteName,
        [switch]$AllBranches
    )

    $from = if ($AllBranches) { '--branches' } else { 'HEAD' }
    $result = Invoke-DevToolsGit -RepoPath $RepoPath -GitArgs @('rev-list', '--count', $from, '--not', "--remotes=$RemoteName")

    # A repository without commits has nothing to push.
    if (-not $result.Success -or $result.Output -notmatch '^\d+$') { return 0 }

    return [int]$result.Output
}

function Get-UnpushedSecretFiles {
    <#
    .SYNOPSIS
        Finds secret-looking files added by commits that were never pushed.
    .DESCRIPTION
        A file that was committed and later deleted is still in the history.
        The second -c lists files that a merge commit itself added. Without it,
        Git shows nothing for merges.
        -AllBranches matches the secondary push, which sends every branch.
        -RemoteName skips only commits that this remote already has. Empty skips none.
        Without it, commits on any remote are skipped.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$RepoPath,
        [switch]$AllBranches,
        [AllowEmptyString()][string]$RemoteName
    )

    $range = @($(if ($AllBranches) { '--branches' } else { 'HEAD' }))
    if (-not $PSBoundParameters.ContainsKey('RemoteName')) { $range += @('--not', '--remotes') }
    elseif ($RemoteName) { $range += @('--not', "--remotes=$RemoteName") }

    $result = Invoke-DevToolsGit -RepoPath $RepoPath -GitArgs (
        @('-c', 'core.quotepath=false', 'log') + $range + @('-c', '--diff-filter=ACR', '--name-only', '--format=')
    )

    return @(
        $result.Lines | Select-Object -Unique | Where-Object { Test-SecretLikeFileName -Path $_ } |
            ForEach-Object { [pscustomobject]@{ Path = $_; IsNew = $true; IsDeleted = $false } }
    )
}

function Get-DeletedBranchReason {
    return 'Its GitHub branch was deleted, and uploading would bring it back. Move the work to another branch, or run dev repos.'
}

function Test-RemoteBranchDeleted {
    <#
    .SYNOPSIS
        Asks the remote whether a branch that was uploaded before is gone now.
    .DESCRIPTION
        The local copy of the remote's branches is only as new as the last sync.
        Exit code 2 means the remote answered and has no such branch. When it
        cannot be reached, the upload itself reports the problem.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$RepoPath,
        [Parameter(Mandatory = $true)][string]$RemoteName,
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Branch
    )

    if (-not $Branch -or -not (Test-RepositoryRefExists -RepoPath $RepoPath -Ref "refs/remotes/$RemoteName/$Branch")) { return $false }
    return ((Invoke-DevToolsGit -RepoPath $RepoPath -GitArgs @('ls-remote', '--exit-code', '--heads', $RemoteName, "refs/heads/$Branch")).ExitCode -eq 2)
}

function Get-RepositoryBackupItem {
    <#
    .SYNOPSIS
        Describes the backup work for one repository, or returns $null when there is none.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$RepoPath,
        [Parameter(Mandatory = $true)][string]$Name,
        [string]$SecondaryRemoteName = ''
    )

    $facts = Get-RepositoryFacts -RepoPath $RepoPath -Name $Name
    $unreadable = (-not $facts.IsGitRepository) -or (-not [string]::IsNullOrWhiteSpace($facts.GitError))

    $unpushedCount = 0
    $needsSecondary = $false

    if (-not $unreadable) {
        if ($facts.RemoteName -eq 'origin') {
            $unpushedCount = Get-CommitCountMissingFromRemote -RepoPath $RepoPath -RemoteName 'origin'
        }

        if ($SecondaryRemoteName -and (Test-GitRemoteExists -RepoPath $RepoPath -RemoteName $SecondaryRemoteName)) {
            $needsSecondary = (Get-CommitCountMissingFromRemote -RepoPath $RepoPath -RemoteName $SecondaryRemoteName -AllBranches) -gt 0
        }
    }

    $needsPrimary = $facts.IsDirty -or $unpushedCount -gt 0

    if (-not $needsPrimary -and -not $needsSecondary -and -not $unreadable) {
        return $null
    }

    $blockReason = Get-BackupBlockReason -Facts $facts
    $files = @()
    $secretFiles = @()

    if (-not $blockReason) {
        # Untracked folders are expanded, so every file "git add ." would stage is listed.
        # Not Invoke-DevToolsGit: it trims output, and a leading space is part of the status code.
        $raw = & git -C $RepoPath status --porcelain=v1 -z --untracked-files=all 2>$null

        if ($LASTEXITCODE -eq 0) {
            $files = @(ConvertFrom-GitPorcelainZ -Text (@($raw) -join "`n"))

            # A tracked file was committed on purpose, so only new files stop a backup.
            $secretFiles = @($files | Where-Object { $_.IsNew -and -not $_.IsDeleted -and (Test-SecretLikeFileName -Path $_.Path) })

            if ($secretFiles.Count -gt 0) {
                $blockReason = 'It has new files that look like secrets. Add them to .gitignore, or commit and push them yourself if they are safe to share.'
            }
        }
        else {
            $blockReason = 'Git could not list the changed files.'
        }
    }

    # Usually a merged pull request. Pushing would bring the deleted branch back.
    # A new clone of an empty repository looks the same, but has no remote branches at all.
    if (-not $blockReason -and $needsPrimary -and $facts.UpstreamConfigured -and -not $facts.UpstreamExists) {
        $known = Invoke-DevToolsGit -RepoPath $RepoPath -GitArgs @('for-each-ref', '--count=1', "refs/remotes/$($facts.RemoteName)")
        if ($known.Output) { $blockReason = Get-DeletedBranchReason }
    }

    if (-not $blockReason -and ($unpushedCount -gt 0 -or $needsSecondary)) {
        $secretFiles = @(Get-UnpushedSecretFiles -RepoPath $RepoPath -AllBranches:$needsSecondary)

        if ($secretFiles.Count -gt 0) {
            $blockReason = 'Commits that were never pushed add files that look like secrets. Remove them from those commits, or push yourself if they are safe to share.'
        }
    }

    return [pscustomobject]@{
        Name           = $Name
        Path           = $RepoPath
        Branch         = $facts.CurrentBranch
        Files          = $files
        SecretFiles    = $secretFiles
        UnpushedCount  = $unpushedCount
        NeedsPrimary   = $needsPrimary
        NeedsSecondary = $needsSecondary
        BlockReason    = $blockReason
    }
}

function Get-UnreviewedBackupFiles {
    <#
    .SYNOPSIS
        Returns files that appeared after the user approved the list. Pure function.
    #>
    param(
        [Parameter(Mandatory = $true)]$Approved,
        $Current
    )

    if (-not $Current) { return @() }

    $approvedPaths = @($Approved.Files | ForEach-Object { $_.Path })
    return @($Current.Files | Where-Object { $_.Path -cnotin $approvedPaths } | ForEach-Object { $_.Path })
}

function Show-BackupFileList {
    param(
        [AllowEmptyCollection()][array]$Files = @(),
        [int]$MaxItems = 20
    )

    foreach ($file in @($Files | Select-Object -First $MaxItems)) {
        $label = if ($file.IsDeleted) { 'deleted' } elseif ($file.IsNew) { 'new' } else { 'changed' }
        ShowInfo ('  {0,-8} {1}' -f $label, $file.Path)
    }

    if ($Files.Count -gt $MaxItems) {
        ShowInfo "  ...and $($Files.Count - $MaxItems) more. Run git status in this repository to see them all."
    }
}

function Show-BackupError {
    param([AllowEmptyString()][AllowNull()][string]$Output = '')

    foreach ($line in @(Get-GitErrorLines -Output $Output)) {
        ShowInfo "  $line"
    }
}

function Get-WorkspaceBackupItems {
    param(
        [Parameter(Mandatory = $true)][string]$WorkspacePath,
        [string]$SecondaryRemoteName = ''
    )

    $items = @()
    $repos = @(Get-WorkspaceGitRepos -WorkspacePath $WorkspacePath)
    $index = 0

    foreach ($repo in $repos) {
        $index++
        Write-Progress -Activity 'Looking for unsaved work' -Status (Format-StepProgress -Index $index -Total $repos.Count -Text $repo.Name) -PercentComplete (100 * $index / $repos.Count)
        $item = Get-RepositoryBackupItem -RepoPath $repo.FullName -Name $repo.Name -SecondaryRemoteName $SecondaryRemoteName
        if ($item) { $items += $item }
    }

    Write-Progress -Activity 'Looking for unsaved work' -Completed

    return $items
}
