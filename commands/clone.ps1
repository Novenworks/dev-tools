ShowCommandScreen -Heading 'Clone Repositories' -Description @(
    "Checking GitHub for repositories you don't have locally."
)

if (-not (Test-RequireGit)) { exit 1 }
if (-not (Test-RequireGh)) { exit 1 }

if (-not (Test-GhAuthenticated)) {
    ShowWarning 'You are not signed in to GitHub yet.'
    ShowInfo 'Next step: run Doctor and sign in to GitHub.'
    exit 1
}

Ensure-Directory -Path $Config.workspacePath
Set-Location $Config.workspacePath

$downloaded = 0
$skipped = 0
$issues = 0

$repositories = @()

foreach ($owner in $Config.githubOwners) {
    ShowInfo "Checking $owner on GitHub..."

    try { $repositories += @(Get-GithubReposForOwner -Owner $owner) }
    catch {
        ShowWarning $_.Exception.Message
        $issues++
    }
}

$total = $repositories.Count
if ($total -gt 0) { Write-Host '' }

for ($i = 0; $i -lt $total; $i++) {
    $nameWithOwner = $repositories[$i]
    $target = Join-Path $Config.workspacePath ($nameWithOwner -split '/')[1]

    if (Test-Path -LiteralPath $target) {
        $conflict = Get-CloneFolderConflict -Path $target -NameWithOwner $nameWithOwner

        if ($conflict) {
            ShowWarning (Format-StepProgress -Index ($i + 1) -Total $total -Text $conflict)
            $issues++
            continue
        }

        ShowInfo (Format-StepProgress -Index ($i + 1) -Total $total -Text "Already local: $nameWithOwner")
        $skipped++
        continue
    }

    ShowInfo (Format-StepProgress -Index ($i + 1) -Total $total -Text "Downloading: $nameWithOwner")
    $result = Invoke-GithubClone -NameWithOwner $nameWithOwner -Target $target

    if ($result.Success) {
        ShowSuccess "Downloaded: $nameWithOwner"
        $downloaded++
    }
    else {
        ShowWarning "Could not download: $nameWithOwner"
        foreach ($line in @(Get-GitErrorLines -Output $result.Output)) { ShowInfo $line }
        $issues++
    }
}

Write-Host ''
ShowScreenTitle -Title 'Finished.'
ShowSummary -Lines @(
    "Downloaded: $downloaded"
    "Skipped: $skipped"
    "Issues: $issues"
)

exit $(if ($issues -gt 0) { 1 } else { 0 })
