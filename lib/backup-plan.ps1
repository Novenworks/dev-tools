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
                $blockReason = 'It has new files that look like secrets. Add them to .gitignore, or commit them yourself if they are safe to share.'
            }
        }
        else {
            $blockReason = 'Git could not list the changed files.'
        }
    }

    return [pscustomobject]@{
        Name        = $Name
        Path        = $RepoPath
        Branch      = $facts.CurrentBranch
        Files       = $files
        SecretFiles = $secretFiles
        BlockReason = $blockReason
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

function Get-BackupErrorLines {
    <#
    .SYNOPSIS
        Picks the useful lines from failed Git output, without credentials. Pure function.
    #>
    param([AllowEmptyString()][AllowNull()][string]$Output = '')

    $lines = @($Output -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    $important = @($lines | Where-Object { $_ -match '^(fatal:|error:|remote:|!)' })
    if ($important.Count -gt 0) { $lines = $important }

    return @($lines | Select-Object -First 3 | ForEach-Object { $_ -replace '://[^/@\s]+@', '://' })
}

function Show-BackupError {
    param([AllowEmptyString()][AllowNull()][string]$Output = '')

    foreach ($line in @(Get-BackupErrorLines -Output $Output)) {
        ShowInfo "  $line"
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
