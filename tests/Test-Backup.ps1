#Requires -Version 5.1

<#
.SYNOPSIS
    Validates redundant-backup git remote helpers, URL construction, and config defaults.
.DESCRIPTION
    Git-backed tests use real throwaway local repositories (no network access -
    a local bare repo stands in for the "backup" remote). Run standalone or
    through tests/Test-DevTools.ps1.
#>

$ProjectRoot = Split-Path -Parent $PSScriptRoot
$script:BackupTestFailed = $false
$script:BackupTestPassed = 0

function Write-BackupTestPass {
    param([Parameter(Mandatory = $true)][string]$Message)
    Write-Host "PASS: $Message" -ForegroundColor Green
    $script:BackupTestPassed++
}

function Write-BackupTestFailure {
    param([Parameter(Mandatory = $true)][string]$Message)
    Write-Host "FAIL: $Message" -ForegroundColor Red
    $script:BackupTestFailed = $true
}

function Assert-BackupTrue {
    param([bool]$Condition, [Parameter(Mandatory = $true)][string]$Label)

    if ($Condition) {
        Write-BackupTestPass $Label
        return
    }

    Write-BackupTestFailure $Label
}

function Assert-BackupEqual {
    param($Expected, $Actual, [Parameter(Mandatory = $true)][string]$Label)

    if ([string]$Expected -eq [string]$Actual) {
        Write-BackupTestPass $Label
        return
    }

    Write-BackupTestFailure "$Label (expected '$Expected' but got '$Actual')"
}

# ---------------------------------------------------------------------------
# Load redundant backup modules
# ---------------------------------------------------------------------------

$DevToolsRoot = $ProjectRoot
$script:DevToolsRoot = $ProjectRoot

. (Join-Path $ProjectRoot 'lib\utils.ps1')
. (Join-Path $ProjectRoot 'lib\ui.ps1')
. (Join-Path $ProjectRoot 'lib\config.ps1')
. (Join-Path $ProjectRoot 'lib\git.ps1')
. (Join-Path $ProjectRoot 'lib\repo-git.ps1')
. (Join-Path $ProjectRoot 'lib\deploy-config.ps1')
. (Join-Path $ProjectRoot 'lib\backup-remotes.ps1')
. (Join-Path $ProjectRoot 'lib\backup-plan.ps1')
. (Join-Path $ProjectRoot 'lib\backup-setup.ps1')

# ---------------------------------------------------------------------------
# New-BackupRemoteUrl - pure string construction, no network/filesystem
# ---------------------------------------------------------------------------

Assert-BackupEqual 'git@gitlab.com:novenworks/dev-tools.git' `
    (New-BackupRemoteUrl -Provider gitlab -NamespaceOrWorkspace 'novenworks' -RepoName 'dev-tools' -Protocol ssh) `
    'GitLab SSH URL'

Assert-BackupEqual 'https://gitlab.com/novenworks/dev-tools.git' `
    (New-BackupRemoteUrl -Provider gitlab -NamespaceOrWorkspace 'novenworks' -RepoName 'dev-tools' -Protocol https) `
    'GitLab HTTPS URL'

Assert-BackupEqual 'git@gitlab.com:group/subgroup/dev-tools.git' `
    (New-BackupRemoteUrl -Provider gitlab -NamespaceOrWorkspace 'group/subgroup' -RepoName 'dev-tools' -Protocol ssh) `
    'GitLab SSH URL supports nested subgroups'

Assert-BackupEqual 'git@bitbucket.org:novenworks/dev-tools.git' `
    (New-BackupRemoteUrl -Provider bitbucket -NamespaceOrWorkspace 'novenworks' -RepoName 'dev-tools' -Protocol ssh) `
    'Bitbucket SSH URL'

Assert-BackupEqual 'https://bitbucket.org/novenworks/dev-tools.git' `
    (New-BackupRemoteUrl -Provider bitbucket -NamespaceOrWorkspace 'novenworks' -RepoName 'dev-tools' -Protocol https) `
    'Bitbucket HTTPS URL'

# ---------------------------------------------------------------------------
# Get-BackupConfig - safe defaults regardless of what config.json contains
# ---------------------------------------------------------------------------

$emptyBackupConfig = Get-BackupConfig -ConfigObject ([pscustomobject]@{})
Assert-BackupEqual '' $emptyBackupConfig.Provider 'Get-BackupConfig: absent section defaults to no provider'
Assert-BackupEqual 'backup' $emptyBackupConfig.RemoteName 'Get-BackupConfig: absent section defaults remote name to "backup"'
Assert-BackupEqual 'ssh' $emptyBackupConfig.Protocol 'Get-BackupConfig: absent section defaults protocol to ssh'

$nullBackupConfig = Get-BackupConfig -ConfigObject $null
Assert-BackupEqual '' $nullBackupConfig.Provider 'Get-BackupConfig: null config object does not throw'

$populatedSource = [pscustomobject]@{
    backup = [pscustomobject]@{
        provider             = 'GitLab'
        namespaceOrWorkspace = 'novenworks'
        protocol             = 'HTTPS'
        remoteName           = 'mirror'
    }
}
$populatedBackupConfig = Get-BackupConfig -ConfigObject $populatedSource
Assert-BackupEqual 'gitlab' $populatedBackupConfig.Provider 'Get-BackupConfig: provider is normalized to lowercase'
Assert-BackupEqual 'novenworks' $populatedBackupConfig.NamespaceOrWorkspace 'Get-BackupConfig: namespace passes through'
Assert-BackupEqual 'https' $populatedBackupConfig.Protocol 'Get-BackupConfig: protocol is normalized to lowercase'
Assert-BackupEqual 'mirror' $populatedBackupConfig.RemoteName 'Get-BackupConfig: custom remote name passes through'

# ---------------------------------------------------------------------------
# Git-backed tests: real throwaway local repositories, fully offline
# ---------------------------------------------------------------------------

$tempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("devtools-backup-test-$([guid]::NewGuid())")
$repoPath = Join-Path $tempRoot 'repo'
$bareBackupPath = Join-Path $tempRoot 'bare-backup.git'
$bareOriginPath = Join-Path $tempRoot 'bare-origin.git'

New-Item -ItemType Directory -Force -Path $repoPath | Out-Null

try {
    git init --quiet $bareOriginPath --bare | Out-Null
    git init --quiet $bareBackupPath --bare | Out-Null

    Push-Location $repoPath
    try {
        git init --quiet -b main . | Out-Null
        git config user.email 'devtools-test@example.com' | Out-Null
        git config user.name 'DevTools Test' | Out-Null
        Set-Content -Path (Join-Path $repoPath 'README.md') -Value 'test'
        git add . | Out-Null
        git commit --quiet -m 'initial commit' | Out-Null
        git tag v0.0.1 | Out-Null
        git remote add origin $bareOriginPath | Out-Null
    }
    finally {
        Pop-Location
    }

    Assert-BackupTrue (Test-GitRemoteExists -RepoPath $repoPath -RemoteName 'origin') 'Test-GitRemoteExists: true for an existing remote'
    Assert-BackupTrue (-not (Test-GitRemoteExists -RepoPath $repoPath -RemoteName 'backup')) 'Test-GitRemoteExists: false for a remote that has not been added yet'

    $addResult = Add-GitRemote -RepoPath $repoPath -RemoteName 'backup' -Url $bareBackupPath
    Assert-BackupTrue $addResult 'Add-GitRemote: adding a new remote succeeds'
    Assert-BackupEqual $bareBackupPath (Get-GitRemoteUrl -RepoPath $repoPath -RemoteName 'backup') 'Get-GitRemoteUrl: round-trips the URL just added'

    $updateResult = Add-GitRemote -RepoPath $repoPath -RemoteName 'backup' -Url $bareBackupPath
    Assert-BackupTrue $updateResult 'Add-GitRemote: re-adding the same remote updates instead of failing'

    $originPush = Invoke-GitPushToRemote -RepoPath $repoPath -RemoteName 'origin' -Branch 'main'
    Assert-BackupTrue $originPush.Success 'Invoke-GitPushToRemote: first push to origin succeeds with -u'

    $backupPush = Invoke-GitBackupPush -RepoPath $repoPath -RemoteName 'backup'
    Assert-BackupTrue $backupPush.Success 'Invoke-GitBackupPush: pushes all branches and tags successfully'
    Assert-BackupTrue $backupPush.BranchesOk 'Invoke-GitBackupPush: branches push succeeds'
    Assert-BackupTrue $backupPush.TagsOk 'Invoke-GitBackupPush: tags push succeeds'

    Push-Location $bareBackupPath
    try {
        $backupTags = git tag
        Assert-BackupTrue ($backupTags -contains 'v0.0.1') 'Invoke-GitBackupPush: tag exists on the backup remote'
    }
    finally {
        Pop-Location
    }

    $missingRemotePush = Invoke-GitPushToRemote -RepoPath $repoPath -RemoteName 'backup' -Branch 'does-not-exist-locally'
    Assert-BackupTrue (-not $missingRemotePush.Success) 'Invoke-GitPushToRemote: pushing an unknown local branch fails without throwing'

    $detachedPush = Invoke-GitPushToRemote -RepoPath $repoPath -RemoteName 'origin' -Branch ''
    Assert-BackupTrue (-not $detachedPush.Success) 'Invoke-GitPushToRemote: empty branch (detached HEAD) is rejected without throwing'
    Assert-BackupEqual 'detached-head' $detachedPush.Reason 'Invoke-GitPushToRemote: detached HEAD reason is reported'

    Push-Location $repoPath
    try {
        git rm --cached --quiet backup 2>$null | Out-Null
    }
    catch {
        # ignore - not a real git command misuse path, just clearing state defensively
    }
    finally {
        Pop-Location
    }

    $summary = @(Get-WorkspaceBackupSummary -WorkspacePath $tempRoot -RemoteName 'backup')
    Assert-BackupTrue ($summary.Count -ge 1) 'Get-WorkspaceBackupSummary: finds the repo under the workspace path'
    $summaryRow = $summary | Where-Object { $_.Name -eq 'repo' } | Select-Object -First 1
    Assert-BackupTrue ($null -ne $summaryRow -and $summaryRow.HasBackup) 'Get-WorkspaceBackupSummary: reports HasBackup true when a backup remote exists'
}
finally {
    Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
}

# ---------------------------------------------------------------------------
# Backup plan - pure logic
# ---------------------------------------------------------------------------

foreach ($name in @('.env', '.env.local', 'app/.env.production', 'prod.env', '.ENV', 'certs\server.pem', 'deploy.key', 'id_ed25519', '.dev.vars', 'credentials.json')) {
    Assert-BackupTrue (Test-SecretLikeFileName -Path $name) "Secrets: $name is flagged"
}

foreach ($name in @('.env.example', '.env.local.sample', 'environment.ts', 'src/env.ts', 'keyboard.ts', 'id_ed25519.pub', 'README.md')) {
    Assert-BackupTrue (-not (Test-SecretLikeFileName -Path $name)) "Secrets: $name is allowed"
}

$parsedFiles = @(ConvertFrom-GitPorcelainZ -Text " M a b.txt`0?? new.txt`0R  .env`0old.txt`0 D gone.pem`0")
Assert-BackupEqual 'a b.txt,new.txt,.env,gone.pem' (($parsedFiles | ForEach-Object { $_.Path }) -join ',') 'Porcelain: paths parse, and a rename consumes its original name'
Assert-BackupEqual 'False,True,True,False' (($parsedFiles | ForEach-Object { $_.IsNew }) -join ',') 'Porcelain: new and renamed files are marked new'
Assert-BackupEqual 'False,False,False,True' (($parsedFiles | ForEach-Object { $_.IsDeleted }) -join ',') 'Porcelain: deletions are marked'

$approvedItem = [pscustomobject]@{ Files = @([pscustomobject]@{ Path = 'a.txt' }) }
$laterItem = [pscustomobject]@{ Files = @([pscustomobject]@{ Path = 'a.txt' }, [pscustomobject]@{ Path = 'b.txt' }) }
Assert-BackupEqual 'b.txt' ((Get-UnreviewedBackupFiles -Approved $approvedItem -Current $laterItem) -join ',') 'Review: a file that appears after approval is caught'
Assert-BackupEqual 0 @(Get-UnreviewedBackupFiles -Approved $approvedItem -Current $approvedItem).Count 'Review: an unchanged list passes'

$errorLines = @(Get-GitErrorLines -Output "Enumerating objects`nfatal: unable to access 'https://user:PLACEHOLDER@example.com/a.git/': 403")
Assert-BackupEqual "fatal: unable to access 'https://example.com/a.git/': 403" ($errorLines -join '|') 'Errors: the useful line is kept and credentials are removed'

# ---------------------------------------------------------------------------
# dev backup, end to end: the real command against throwaway repositories
# ---------------------------------------------------------------------------

$flowRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("devtools-backup-flow-$([guid]::NewGuid())")
$flowRunner = (Get-Process -Id $PID).Path
$flowHarness = Join-Path $flowRoot 'run-backup.ps1'

function Invoke-FlowGit {
    param([string]$Path, [string[]]$GitArgs)
    # Expected failures (a conflicting merge, for example) must not stop the tests.
    $previousPreference = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { return (& git -C $Path @GitArgs 2>&1 | Out-String).Trim() }
    finally { $ErrorActionPreference = $previousPreference }
}

function New-FlowRepo {
    # A committed repository whose 'main' is already pushed to a local bare remote.
    param([string]$Workspace, [string]$Name)

    $path = Join-Path (Join-Path $flowRoot $Workspace) $Name
    $bare = Join-Path $flowRoot "$Name.git"
    New-Item -ItemType Directory -Force -Path $path | Out-Null
    git init --quiet --bare $bare | Out-Null
    git init --quiet -b main $path | Out-Null
    $null = Invoke-FlowGit $path @('config', 'user.email', 'devtools-test@example.com')
    $null = Invoke-FlowGit $path @('config', 'user.name', 'DevTools Test')
    Set-Content -LiteralPath (Join-Path $path 'file.txt') -Value 'one'
    $null = Invoke-FlowGit $path @('add', '.')
    $null = Invoke-FlowGit $path @('commit', '--quiet', '-m', 'initial')
    $null = Invoke-FlowGit $path @('remote', 'add', 'origin', $bare)
    $null = Invoke-FlowGit $path @('push', '--quiet', '-u', 'origin', 'main')
    return $path
}

function Invoke-BackupFlow {
    # Runs commands/backup.ps1 in a child process, answering the prompt with Y.
    param([string]$Workspace)

    $text = & $flowRunner -NoProfile -ExecutionPolicy Bypass -File $flowHarness $ProjectRoot (Join-Path $flowRoot $Workspace) 2>&1 | Out-String
    $script:flowExit = $LASTEXITCODE
    return $text
}

New-Item -ItemType Directory -Force -Path $flowRoot | Out-Null

Set-Content -LiteralPath $flowHarness -Encoding ASCII -Value @'
$DevToolsRoot = $args[0]
$script:DevToolsRoot = $DevToolsRoot
$script:DevToolsCommandArgs = @()
foreach ($file in @('utils', 'ui', 'config', 'git', 'repo-git', 'repo-state', 'deploy-config', 'backup-remotes', 'backup-plan', 'backup-setup')) {
    . (Join-Path $DevToolsRoot "lib\$file.ps1")
}
$Config = [pscustomobject]@{ workspacePath = $args[1]; githubOwners = @('test'); autoBackupMessage = 'Auto backup' }
function Read-Host { param($Prompt) if ($Prompt) { 'Y' } }
. (Join-Path $DevToolsRoot 'commands\backup.ps1')
exit $LASTEXITCODE
'@

try {
    # A repository that is mid-merge must never be committed or pushed.
    $conflicted = New-FlowRepo 'unsafe' 'conflicted'
    $null = Invoke-FlowGit $conflicted @('checkout', '--quiet', '-b', 'side')
    Set-Content -LiteralPath (Join-Path $conflicted 'file.txt') -Value 'side'
    $null = Invoke-FlowGit $conflicted @('commit', '--quiet', '-am', 'side')
    $null = Invoke-FlowGit $conflicted @('checkout', '--quiet', 'main')
    Set-Content -LiteralPath (Join-Path $conflicted 'file.txt') -Value 'main'
    $null = Invoke-FlowGit $conflicted @('commit', '--quiet', '-am', 'main')
    $null = Invoke-FlowGit $conflicted @('push', '--quiet', 'origin', 'main')
    $null = Invoke-FlowGit $conflicted @('merge', 'side')
    $conflictedHead = Invoke-FlowGit $conflicted @('rev-parse', 'HEAD')

    $detached = New-FlowRepo 'unsafe' 'detached'
    $null = Invoke-FlowGit $detached @('checkout', '--quiet', '--detach')
    Set-Content -LiteralPath (Join-Path $detached 'file.txt') -Value 'two'
    $detachedHead = Invoke-FlowGit $detached @('rev-parse', 'HEAD')

    $normal = New-FlowRepo 'unsafe' 'normal'
    Set-Content -LiteralPath (Join-Path $normal 'file.txt') -Value 'two'

    $unsafeOutput = Invoke-BackupFlow 'unsafe'
    Assert-BackupEqual $conflictedHead (Invoke-FlowGit $conflicted @('rev-parse', 'HEAD')) 'Backup: a conflicted repository is not committed'
    Assert-BackupTrue ((Invoke-FlowGit $conflicted @('status', '--porcelain')) -match 'UU file\.txt') 'Backup: a conflicted repository is left mid-merge'
    Assert-BackupEqual 'main' (Invoke-FlowGit (Join-Path $flowRoot 'conflicted.git') @('show', 'main:file.txt')) 'Backup: conflict markers are not pushed'
    Assert-BackupEqual $detachedHead (Invoke-FlowGit $detached @('rev-parse', 'HEAD')) 'Backup: a detached repository is not committed'
    Assert-BackupTrue ($unsafeOutput -match 'merge conflicts' -and $unsafeOutput -match 'not on a branch') 'Backup: skipped repositories say why'
    Assert-BackupEqual 'two' (Invoke-FlowGit (Join-Path $flowRoot 'normal.git') @('show', 'main:file.txt')) 'Backup: other repositories are still backed up'
    $unsafeCode = $script:flowExit
    Assert-BackupTrue ($unsafeOutput -notmatch 'Backup complete' -and $unsafeCode -eq 1) 'Backup: a run with skipped repositories is not called complete and returns 1'

    # New files that look like secrets stop the repository, wherever they are.
    $leaky = New-FlowRepo 'secrets' 'leaky'
    New-Item -ItemType Directory -Force -Path (Join-Path $leaky 'config/deep') | Out-Null
    Set-Content -LiteralPath (Join-Path $leaky 'config/deep/.env') -Value 'PLACEHOLDER=1'
    Set-Content -LiteralPath (Join-Path $leaky 'file.txt') -Value 'two'

    $shared = New-FlowRepo 'secrets' 'shared'
    Set-Content -LiteralPath (Join-Path $shared '.env.example') -Value 'PLACEHOLDER='
    Set-Content -LiteralPath (Join-Path $shared 'my notes.txt') -Value 'note'

    $ignored = New-FlowRepo 'secrets' 'ignored'
    Set-Content -LiteralPath (Join-Path $ignored '.gitignore') -Value '.env'
    Set-Content -LiteralPath (Join-Path $ignored '.env') -Value 'PLACEHOLDER=1'

    $secretOutput = Invoke-BackupFlow 'secrets'
    Assert-BackupEqual 'file.txt' (Invoke-FlowGit (Join-Path $flowRoot 'leaky.git') @('ls-tree', '-r', '--name-only', 'main')) 'Backup: a new .env is never pushed'
    Assert-BackupTrue ($secretOutput -match 'look like secrets' -and $secretOutput -match 'config/deep/\.env') 'Backup: the file that looks like a secret is named'
    Assert-BackupTrue ($secretOutput -match 'new\s+my notes\.txt') 'Backup: files are listed before the prompt'
    Assert-BackupTrue ((Invoke-FlowGit (Join-Path $flowRoot 'shared.git') @('ls-tree', '--name-only', 'main')) -match '\.env\.example') 'Backup: .env.example is allowed'
    Assert-BackupTrue ((Invoke-FlowGit (Join-Path $flowRoot 'ignored.git') @('ls-tree', '--name-only', 'main')) -match '\.gitignore') 'Backup: an ignored .env does not block the repository'

    # A commit that fails must be counted as a failure, with the reason shown.
    $hooked = New-FlowRepo 'failing' 'hooked'
    $hookPath = Join-Path $hooked '.git/hooks/pre-commit'
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $hookPath) | Out-Null
    [System.IO.File]::WriteAllText($hookPath, "#!/bin/sh`necho 'error: hook says no' >&2`nexit 1`n")
    if (Get-Command chmod -ErrorAction SilentlyContinue) { chmod +x $hookPath }
    Set-Content -LiteralPath (Join-Path $hooked 'file.txt') -Value 'two'

    $failingOutput = Invoke-BackupFlow 'failing'
    Assert-BackupTrue ($failingOutput -match 'Primary: 0/1' -and $failingOutput -notmatch 'Backup complete') 'Backup: a failed commit is not reported as complete'
    Assert-BackupTrue ($failingOutput -match 'hook says no') 'Backup: the reason for a failed commit is shown'

    # A push that fails is remembered, and retried by the next run.
    $offline = New-FlowRepo 'retry' 'offline'
    $offlineBare = Join-Path $flowRoot 'offline.git'
    $null = Invoke-FlowGit $offline @('remote', 'set-url', 'origin', (Join-Path $flowRoot 'missing.git'))
    Set-Content -LiteralPath (Join-Path $offline 'file.txt') -Value 'two'

    $firstRun = Invoke-BackupFlow 'retry'
    Assert-BackupTrue ($firstRun -match 'Primary: 0/1' -and $firstRun -match 'fatal:') 'Backup: a failed push is reported with its reason'

    $null = Invoke-FlowGit $offline @('remote', 'set-url', 'origin', $offlineBare)
    $secondRun = Invoke-BackupFlow 'retry'
    Assert-BackupTrue ($secondRun -match '1 saved commit' -and $secondRun -match 'Backup complete') 'Backup: the next run finds and pushes the saved commit'
    Assert-BackupEqual 'two' (Invoke-FlowGit $offlineBare @('show', 'main:file.txt')) 'Backup: the retried commit reaches GitHub'
    Assert-BackupTrue ((Invoke-BackupFlow 'retry') -match 'No backup needed') 'Backup: nothing is left to do after a successful retry'

    # A secondary remote added later receives existing history, without a new commit.
    $null = New-FlowRepo 'retry' 'unlinked'
    $null = Invoke-FlowGit (Join-Path $flowRoot 'retry/unlinked') @('remote', 'remove', 'origin')
    $secondaryBare = Join-Path $flowRoot 'offline-secondary.git'
    git init --quiet --bare $secondaryBare | Out-Null
    $null = Invoke-FlowGit $offline @('remote', 'add', 'backup', $secondaryBare)
    $headBefore = Invoke-FlowGit $offline @('rev-parse', 'HEAD')
    $secondaryRun = Invoke-BackupFlow 'retry'
    Assert-BackupTrue ($secondaryRun -match 'Secondary: 1/1' -and $secondaryRun -match 'Backup complete') 'Backup: a new secondary remote is filled'
    Assert-BackupEqual $headBefore (Invoke-FlowGit $secondaryBare @('rev-parse', 'main')) 'Backup: the secondary copy matches, with no extra commit'
    $idleRun = Invoke-BackupFlow 'retry'
    Assert-BackupTrue ($idleRun -match 'No backup needed' -and $idleRun -match 'Not on GitHub.*unlinked') 'Backup: repositories that are not on GitHub are named'

    # A secret committed earlier but never pushed must not go out on the retry.
    $committed = New-FlowRepo 'committed-secret' 'committed'
    Set-Content -LiteralPath (Join-Path $committed '.env') -Value 'PLACEHOLDER=1'
    $null = Invoke-FlowGit $committed @('add', '.')
    $null = Invoke-FlowGit $committed @('commit', '--quiet', '-m', 'oops')
    $committedRun = Invoke-BackupFlow 'committed-secret'
    Assert-BackupTrue ($committedRun -match 'never pushed add files that look like secrets') 'Backup: an unpushed commit with a secret is stopped'
    Assert-BackupEqual 'file.txt' (Invoke-FlowGit (Join-Path $flowRoot 'committed.git') @('ls-tree', '-r', '--name-only', 'main')) 'Backup: the committed secret is not pushed'

    # The secondary push sends every branch, so a secret on another branch counts.
    $sideSecret = New-FlowRepo 'side-secret' 'sidebranch'
    $null = Invoke-FlowGit $sideSecret @('checkout', '--quiet', '-b', 'wip')
    Set-Content -LiteralPath (Join-Path $sideSecret '.env') -Value 'PLACEHOLDER=1'
    $null = Invoke-FlowGit $sideSecret @('add', '.')
    $null = Invoke-FlowGit $sideSecret @('commit', '--quiet', '-m', 'wip')
    $null = Invoke-FlowGit $sideSecret @('checkout', '--quiet', 'main')
    $sideBare = Join-Path $flowRoot 'side-secondary.git'
    git init --quiet --bare $sideBare | Out-Null
    $null = Invoke-FlowGit $sideSecret @('remote', 'add', 'backup', $sideBare)
    $null = Invoke-BackupFlow 'side-secret'
    Assert-BackupEqual '' (Invoke-FlowGit $sideBare @('branch', '--list')) 'Backup: a secret on another branch does not reach the secondary remote'

    # A branch deleted on GitHub after a merge must not be brought back.
    $merged = New-FlowRepo 'gone' 'merged'
    $mergedBare = Join-Path $flowRoot 'merged.git'
    $null = Invoke-FlowGit $merged @('checkout', '--quiet', '-b', 'feature')
    Set-Content -LiteralPath (Join-Path $merged 'file.txt') -Value 'two'
    $null = Invoke-FlowGit $merged @('commit', '--quiet', '-am', 'feature')
    $null = Invoke-FlowGit $merged @('push', '--quiet', '-u', 'origin', 'feature')
    $null = Invoke-FlowGit $mergedBare @('branch', '-D', 'feature')
    $null = Invoke-FlowGit $merged @('fetch', '--quiet', '--prune')
    $goneRun = Invoke-BackupFlow 'gone'
    Assert-BackupTrue ($goneRun -match 'GitHub branch was deleted' -and $goneRun -notmatch 'No backup needed') 'Backup: a deleted GitHub branch is explained'
    Assert-BackupEqual '' (Invoke-FlowGit $mergedBare @('branch', '--list', 'feature')) 'Backup: a deleted GitHub branch is not recreated'
    Assert-BackupEqual 1 $script:flowExit 'Backup: returns 1 when nothing could be backed up'

    Set-Content -LiteralPath (Join-Path $merged 'file.txt') -Value 'three'
    $null = Invoke-BackupFlow 'gone'
    Assert-BackupEqual '' (Invoke-FlowGit $mergedBare @('branch', '--list', 'feature')) 'Backup: uncommitted changes do not bring a deleted branch back'

    # The deletion happened after the last sync, so only GitHub knows about it.
    $stale = New-FlowRepo 'stale' 'stale'
    $staleBare = Join-Path $flowRoot 'stale.git'
    $null = Invoke-FlowGit $stale @('checkout', '--quiet', '-b', 'feature')
    $null = Invoke-FlowGit $stale @('push', '--quiet', '-u', 'origin', 'feature')
    $null = Invoke-FlowGit $staleBare @('branch', '-D', 'feature')
    Set-Content -LiteralPath (Join-Path $stale 'file.txt') -Value 'two'
    $staleHead = Invoke-FlowGit $stale @('rev-parse', 'HEAD')
    $staleRun = Invoke-BackupFlow 'stale'
    Assert-BackupTrue ($staleRun -match 'GitHub branch was deleted' -and -not (Invoke-FlowGit $staleBare @('branch', '--list', 'feature'))) 'Backup: a branch deleted since the last sync is not recreated'
    Assert-BackupEqual $staleHead (Invoke-FlowGit $stale @('rev-parse', 'HEAD')) 'Backup: nothing is committed for a deleted branch'

    # A new clone of an empty repository is not a deleted branch.
    $emptyBare = Join-Path $flowRoot 'empty.git'
    git init --quiet --bare $emptyBare | Out-Null
    $null = Invoke-FlowGit $emptyBare @('symbolic-ref', 'HEAD', 'refs/heads/main')
    New-Item -ItemType Directory -Force -Path (Join-Path $flowRoot 'empty') | Out-Null
    $empty = Join-Path $flowRoot 'empty/empty'
    $null = Invoke-FlowGit $flowRoot @('clone', '--quiet', $emptyBare, $empty)
    foreach ($pair in @(@('user.email', 'test@example.com'), @('user.name', 'Test'), @('commit.gpgsign', 'false'))) { $null = Invoke-FlowGit $empty (@('config') + $pair) }
    Set-Content -LiteralPath (Join-Path $empty 'file.txt') -Value 'first'
    $emptyRun = Invoke-BackupFlow 'empty'
    Assert-BackupTrue ($emptyRun -match 'Backup complete' -and $script:flowExit -eq 0) 'Backup: the first upload to an empty repository works and returns 0'

    # A merge commit can add a file that none of its parents had.
    $evil = New-FlowRepo 'merge-secret' 'merge-secret'
    $null = Invoke-FlowGit $evil @('checkout', '--quiet', '-b', 'side')
    Set-Content -LiteralPath (Join-Path $evil 'side.txt') -Value 'side'
    $null = Invoke-FlowGit $evil @('add', '.')
    $null = Invoke-FlowGit $evil @('commit', '--quiet', '-m', 'side')
    $null = Invoke-FlowGit $evil @('checkout', '--quiet', 'main')
    Set-Content -LiteralPath (Join-Path $evil 'known.pem') -Value 'PLACEHOLDER'
    $null = Invoke-FlowGit $evil @('add', '.')
    $null = Invoke-FlowGit $evil @('commit', '--quiet', '-m', 'known')
    $null = Invoke-FlowGit $evil @('push', '--quiet', 'origin', 'main')
    $null = Invoke-FlowGit $evil @('checkout', '--quiet', 'side')
    $null = Invoke-FlowGit $evil @('merge', '--no-commit', '--no-ff', 'main')
    $null = Invoke-FlowGit $evil @('commit', '--quiet', '-m', 'clean merge')
    Assert-BackupEqual 0 @(Get-UnpushedSecretFiles -RepoPath $evil).Count 'Backup: a merge that brings in a file GitHub already has is fine'
    $null = Invoke-FlowGit $evil @('checkout', '--quiet', 'main')
    $null = Invoke-FlowGit $evil @('merge', '--no-commit', '--no-ff', 'side')
    Set-Content -LiteralPath (Join-Path $evil '.env') -Value 'PLACEHOLDER=1'
    $null = Invoke-FlowGit $evil @('add', '.')
    $null = Invoke-FlowGit $evil @('commit', '--quiet', '-m', 'merge')
    $evilRun = Invoke-BackupFlow 'merge-secret'
    Assert-BackupTrue ($evilRun -match 'look like secrets' -and (Invoke-FlowGit (Join-Path $flowRoot 'merge-secret.git') @('ls-tree', '--name-only', 'main')) -notmatch '\.env') 'Backup: a secret added by a merge commit is not pushed'
}
finally {
    Remove-Item -LiteralPath $flowRoot -Recurse -Force -ErrorAction SilentlyContinue
}

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------

Write-Host ''
Write-Host 'Backup Test Summary' -ForegroundColor Cyan
Write-Host "Assertions passed: $($script:BackupTestPassed)"

if ($script:BackupTestFailed) {
    Write-Host 'Result: FAIL' -ForegroundColor Red
    exit 1
}

Write-Host 'Result: PASS' -ForegroundColor Green
exit 0
