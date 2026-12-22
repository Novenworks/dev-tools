function Test-RequireGh {
    if (-not (Test-CommandExists 'gh')) {
        ShowError 'GitHub CLI is not installed yet. Run Doctor to install or set it up.'
        return $false
    }

    return $true
}

function Test-GhAuthenticated {
    if (-not (Test-CommandExists 'gh')) {
        return $false
    }

    $previousErrorAction = $ErrorActionPreference
    $ErrorActionPreference = 'SilentlyContinue'
    try {
        $null = gh auth status 2>&1 | Out-Null
        return $LASTEXITCODE -eq 0
    }
    finally {
        $ErrorActionPreference = $previousErrorAction
    }
}

function Get-CloneFolderConflict {
    <#
    .SYNOPSIS
        Explains why an existing folder is not the repository about to be cloned, or returns ''.
    .DESCRIPTION
        Two owners can have a repository with the same name, but the workspace
        holds one folder per name.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$NameWithOwner
    )

    if (-not (Test-Path -LiteralPath (Join-Path $Path '.git'))) {
        return "Not downloaded: $NameWithOwner. A folder with this name already exists and is not a Git repository."
    }

    # A remote that is missing or not on GitHub proves nothing, so it is left alone.
    $url = Get-SanitizedRemoteUrl -Url (Get-GitRemoteUrl -RepoPath $Path -RemoteName 'origin')
    if ($url -notmatch '(?i)github\.com[:/]+([^/]+/[^/]+?)(\.git)?/?$') { return '' }

    $existing = $Matches[1]
    if ($existing -ieq $NameWithOwner) { return '' }

    return "Not downloaded: $NameWithOwner. The folder with this name already holds $existing."
}

function Get-GithubReposForOwner {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Owner
    )

    $output = gh repo list $Owner --limit 1000 --json nameWithOwner --jq '.[].nameWithOwner' 2>$null
    if ($LASTEXITCODE -ne 0) {
        throw "Could not list repositories for $Owner. Sign in to GitHub from Doctor and try again."
    }

    if ([string]::IsNullOrWhiteSpace($output)) {
        return @()
    }

    return @($output -split "`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ })
}
