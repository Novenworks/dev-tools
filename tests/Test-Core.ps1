#Requires -Version 5.1

<#
.SYNOPSIS
    Behavioral tests for configuration recovery, clone, self-update, Home, and
    the screens that print remote URLs.
.DESCRIPTION
    Uses throwaway folders and Git repositories. Nothing here contacts GitHub or
    changes this DevTools installation.
#>

# Same as dev-core.ps1. With 'Stop', Windows PowerShell 5.1 turns any line Git
# writes to its error stream into an exception, which never happens in the app.
$ErrorActionPreference = 'Continue'

$ProjectRoot = Split-Path -Parent $PSScriptRoot
$DevToolsRoot = $ProjectRoot
$script:DevToolsRoot = $ProjectRoot

foreach ($file in @('utils', 'copy', 'ui', 'config', 'git', 'repo-git', 'repo-state', 'github', 'backup-remotes', 'doctor', 'deploy-config', 'backup-setup', 'home', 'projects', 'recent', 'project-info', 'self')) {
    . (Join-Path $ProjectRoot "lib/$file.ps1")
}

$script:failed = $false
$script:passCount = 0

function Assert-CoreTrue {
    param($Condition, [string]$Message)

    if ($Condition) {
        Write-Host "PASS: $Message" -ForegroundColor Green
        $script:passCount++
    }
    else {
        Write-Host "FAIL: $Message" -ForegroundColor Red
        $script:failed = $true
    }
}

function Assert-CoreEqual {
    param($Expected, $Actual, [string]$Message)
    Assert-CoreTrue ("$Expected" -ceq "$Actual") "$Message$(if ("$Expected" -cne "$Actual") { " (expected '$Expected' but got '$Actual')" })"
}

function Invoke-CoreGit {
    param([string]$Path, [string[]]$GitArgs)

    $previousPreference = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { return ((& git -C $Path @GitArgs 2>&1 | ForEach-Object { "$_" }) -join "`n") }
    finally { $ErrorActionPreference = $previousPreference }
}

function New-CoreRepo {
    param([string]$Path)

    New-Item -ItemType Directory -Force -Path $Path | Out-Null
    $null = Invoke-CoreGit $Path @('init', '--quiet', '-b', 'main')
    $null = Invoke-CoreGit $Path @('config', 'user.email', 'devtools-test@example.com')
    $null = Invoke-CoreGit $Path @('config', 'user.name', 'DevTools Test')
    Set-Content -LiteralPath (Join-Path $Path 'file.txt') -Value 'one'
    $null = Invoke-CoreGit $Path @('add', '.')
    $null = Invoke-CoreGit $Path @('commit', '--quiet', '-m', 'initial')
}

$testRoot = Join-Path ([System.IO.Path]::GetTempPath()) "devtools-core-$([guid]::NewGuid().ToString('N'))"
New-Item -ItemType Directory -Force -Path $testRoot | Out-Null

try {
    # -----------------------------------------------------------------------
    # Screens never print credentials stored in a remote URL
    # -----------------------------------------------------------------------

    $workspace = Join-Path $testRoot 'urls'
    $tokenRepo = Join-Path $workspace 'site'
    New-CoreRepo $tokenRepo
    $null = Invoke-CoreGit $tokenRepo @('remote', 'add', 'origin', 'https://user:PLACEHOLDER@github.com/acme/site.git')
    $null = Invoke-CoreGit $tokenRepo @('remote', 'add', 'backup', 'https://user:PLACEHOLDER@gitlab.com/acme/site.git')

    $statusScreen = Invoke-BackupStatusCommand -ConfigObject ([pscustomobject]@{}) -WorkspacePath $workspace 6>&1 | Out-String
    Assert-CoreTrue ($statusScreen -match 'gitlab\.com/acme/site' -and $statusScreen -notmatch 'PLACEHOLDER') 'Remote URLs: backup status hides credentials'

    $metadata = Get-ProjectGitMetadata -ProjectPath $tokenRepo
    Assert-CoreEqual 'https://github.com/acme/site.git' $metadata.Remote 'Remote URLs: project info hides credentials'
    Assert-CoreEqual 'https://github.com/acme/site' $metadata.GitHubUrl 'Remote URLs: a remote with credentials still opens on GitHub'
    Assert-CoreEqual 'https://github.com/acme/site.git' (Get-DevToolsSelfGitDetails -Root $tokenRepo).Remote 'Remote URLs: self info hides credentials'

    # Setup prints the current URL before offering to replace it.
    $setupScreen = & {
        function Read-ConfigValue { param($Prompt, $CurrentValue) if ($Prompt -match 'provider') { '1' } elseif ($Prompt -match 'connection') { '2' } else { 'acme' } }
        function Read-YesNo { return $false }
        function Update-DevToolsConfig { param($Updates) }
        Invoke-BackupSetupCommand -ConfigObject ([pscustomobject]@{}) -WorkspacePath $workspace
    } 6>&1 | Out-String
    Assert-CoreTrue ($setupScreen -match "Current 'backup' remote: https://gitlab\.com" -and $setupScreen -notmatch 'PLACEHOLDER') 'Remote URLs: backup setup hides credentials'

    # -----------------------------------------------------------------------
    # Clone notices when a folder belongs to another owner's repository
    # -----------------------------------------------------------------------

    $cloneRoot = Join-Path $testRoot 'clone'
    New-CoreRepo (Join-Path $cloneRoot 'site')
    $null = Invoke-CoreGit (Join-Path $cloneRoot 'site') @('remote', 'add', 'origin', 'git@github.com:first/site.git')
    New-CoreRepo (Join-Path $cloneRoot 'local')
    New-Item -ItemType Directory -Path (Join-Path $cloneRoot 'notes') | Out-Null

    $cloneScreen = & {
        $Config = [pscustomobject]@{ workspacePath = $cloneRoot; githubOwners = @('first', 'second') }
        function Test-RequireGh { return $true }
        function Test-GhAuthenticated { return $true }
        function Get-GithubReposForOwner { param($Owner) if ($Owner -eq 'first') { @('first/site', 'first/local', 'first/notes') } else { @('second/site') } }
        function Invoke-QuietCommand { throw 'Nothing should be downloaded in this test.' }
        Push-Location
        try { . (Join-Path $ProjectRoot 'commands/clone.ps1') } finally { Pop-Location }
    } 6>&1 | Out-String

    Assert-CoreTrue ($cloneScreen -match 'Already local: first/site') 'Clone: the matching repository is already local'
    Assert-CoreTrue ($cloneScreen -match 'Not downloaded: second/site\. The folder with this name already holds first/site') 'Clone: a same-named repository from another owner is reported'
    Assert-CoreTrue ($cloneScreen -match 'Not downloaded: first/notes') 'Clone: a folder that is not a repository is reported'
    Assert-CoreTrue ($cloneScreen -match 'Already local: first/local') 'Clone: a repository without a GitHub remote is left alone'
    Assert-CoreTrue ($cloneScreen -match 'Issues: 2') 'Clone: these count as issues'

    # -----------------------------------------------------------------------
    # Self-update fast-forwards, or stops and says why
    # -----------------------------------------------------------------------

    $upstream = Join-Path $testRoot 'upstream'
    $install = Join-Path $testRoot 'install'
    New-CoreRepo $upstream
    $null = Invoke-CoreGit $testRoot @('clone', '--quiet', $upstream, $install)
    $null = Invoke-CoreGit $install @('config', 'user.email', 'devtools-test@example.com')
    $null = Invoke-CoreGit $install @('config', 'user.name', 'DevTools Test')
    function Get-DevToolsRoot { return $install }

    $null = Invoke-CoreGit $upstream @('commit', '--quiet', '--allow-empty', '-m', 'two')
    Assert-CoreEqual 0 (Invoke-DevToolsSelfUpdate 6>$null) 'Self update: a plain update succeeds'
    Assert-CoreEqual (Invoke-CoreGit $upstream @('rev-parse', 'HEAD')) (Invoke-CoreGit $install @('rev-parse', 'HEAD')) 'Self update: the installation moved forward'

    $null = Invoke-CoreGit $upstream @('commit', '--quiet', '--allow-empty', '-m', 'three')
    $null = Invoke-CoreGit $install @('commit', '--quiet', '--allow-empty', '-m', 'local')
    $null = Invoke-CoreGit $install @('config', 'pull.rebase', 'false')
    $installHead = Invoke-CoreGit $install @('rev-parse', 'HEAD')
    $updateScreen = Invoke-DevToolsSelfUpdate 6>&1 | Out-String
    Assert-CoreEqual $installHead (Invoke-CoreGit $install @('rev-parse', 'HEAD')) 'Self update: a diverged installation is not merged'
    Assert-CoreTrue ($updateScreen -match 'update failed' -and $updateScreen -match 'fatal:') 'Self update: the reason for a failure is shown'

    # -----------------------------------------------------------------------
    # Home runs the system check once per screen
    # -----------------------------------------------------------------------

    $script:statusCalls = 0
    $realSystemStatus = ${function:Get-DevToolsSystemStatus}
    function Get-DevToolsSystemStatus {
        $script:statusCalls++
        $check = [pscustomobject]@{ Id = 'gh-auth'; Label = 'GitHub Login'; Passed = $false; StatusText = 'Not signed in' }
        return [pscustomobject]@{ RequiredReady = 5; RequiredAttention = 1; OptionalInstalled = 0; OptionalMissing = 0; OverallStatus = 'Almost Ready'; RequiredChecks = @($check); OptionalChecks = @() }
    }
    function ShowHomeLanding { }
    $Config = [pscustomobject]@{ workspacePath = $testRoot; githubOwners = @('acme'); defaultEditor = 'cursor' }

    $homeScreen = @(Show-HomeScreen 6>$null)[-1]
    Assert-CoreEqual 1 $script:statusCalls 'Home: the system check runs once per screen'
    Assert-CoreEqual 'fix-primary' @($homeScreen.Actions)[0].Action 'Home: the fix for the failing check is still offered'
    ${function:Get-DevToolsSystemStatus} = $realSystemStatus

    # -----------------------------------------------------------------------
    # A damaged config.json can be repaired from inside DevTools
    # -----------------------------------------------------------------------

    $toolRoot = Join-Path $testRoot 'tool'
    New-Item -ItemType Directory -Path $toolRoot | Out-Null
    foreach ($item in @('lib', 'commands', 'dev-core.ps1', 'config.example.json', 'VERSION')) {
        Copy-Item -LiteralPath (Join-Path $ProjectRoot $item) -Destination $toolRoot -Recurse
    }

    $toolConfig = Join-Path $toolRoot 'config.json'
    $runner = (Get-Process -Id $PID).Path

    function Invoke-ToolCommand {
        # Windows PowerShell wraps lines from a child's error stream, so do not stop on them.
        param([string[]]$Arguments, [string]$Answers = '')
        $previousPreference = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $output = $Answers | & $runner -NoProfile -ExecutionPolicy Bypass -File (Join-Path $toolRoot 'dev-core.ps1') @Arguments 2>&1 | Out-String
            return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = $output }
        }
        finally { $ErrorActionPreference = $previousPreference }
    }

    foreach ($case in @(@{ Label = 'broken JSON'; Text = '{ "workspacePath": "C:\Projects", ' }, @{ Label = 'an empty file'; Text = '' })) {
        Set-Content -LiteralPath $toolConfig -Value $case.Text -Encoding ASCII
        $blocked = Invoke-ToolCommand @('status')
        Assert-CoreTrue ($blocked.ExitCode -eq 1 -and $blocked.Output -match 'Run: dev configure') "Config: with $($case.Label), other commands point to configure"
        $help = Invoke-ToolCommand @('help')
        Assert-CoreTrue ($help.Output -match 'Typical workflow') "Config: with $($case.Label), help still works"
        $version = Invoke-ToolCommand @('self', 'version')
        Assert-CoreTrue ($version.Output -match 'v\d+\.\d+') "Config: with $($case.Label), self still works"
    }

    # The rest runs in this process, against the copied installation.
    $DevToolsRoot = $toolRoot
    $script:DevToolsRoot = $toolRoot
    $newWorkspace = Join-Path $testRoot 'new-workspace'

    function Invoke-TestWizard {
        & {
            function Read-WizardSetting { param($Label, $Explanation, $CurrentValue, $Hint) if ($Label -eq 'Workspace') { $newWorkspace } elseif ($Label -eq 'GitHub Owners') { 'acme' } else { $CurrentValue } }
            function Read-EditorSetting { param($CurrentEditor) return $CurrentEditor }
            function ShowSavePrompt { return $true }
            function Wait-ForKey { param($Message) }
            $source = Get-Content -LiteralPath (Join-Path $toolRoot 'commands/configure.ps1') -Raw
            # Keep the stub above instead of the prompt the script defines.
            $source = $source.Replace('function Read-WizardSetting {', 'function Read-WizardSettingOriginal {')
            . ([scriptblock]::Create($source))
        } 6>&1 | Out-String
    }

    Set-Content -LiteralPath $toolConfig -Value '{ "workspacePath": "C:\Projects", ' -Encoding ASCII
    $script:Config = Get-DevToolsRecoveryConfig
    $Config = $script:Config
    $wizardScreen = Invoke-TestWizard
    Assert-CoreEqual $newWorkspace (Get-DevToolsConfig).workspacePath 'Config: configure repairs a damaged file'
    Assert-CoreEqual 1 @(Get-ChildItem -LiteralPath $toolRoot -Filter 'config.damaged-*.json').Count 'Config: the damaged file is kept'
    Assert-CoreTrue ($wizardScreen -match 'config\.damaged-') 'Config: the user is told where the old file is'
    Assert-CoreTrue (-not (Test-Path -LiteralPath "$toolConfig.tmp")) 'Config: no temporary file is left behind'

    $null = Update-DevToolsConfig -Updates @{ syncConcurrency = 3; deployments = @{ vercelTeam = 'acme-team' } }
    $Config = Get-DevToolsConfig
    $null = Invoke-TestWizard
    $kept = Get-DevToolsConfig
    Assert-CoreTrue ($kept.syncConcurrency -eq 3 -and $kept.deployments.vercelTeam -eq 'acme-team') 'Config: configure keeps settings it does not ask about'
    Assert-CoreEqual 1 @(Get-ChildItem -LiteralPath $toolRoot -Filter 'config.damaged-*.json').Count 'Config: a healthy file is not copied'

    Set-Content -LiteralPath $toolConfig -Value '{ "workspacePath": "D:\\Work", "githubOwners": [], "syncConcurrency": 2 }' -Encoding ASCII
    $partial = Get-DevToolsRecoveryConfig
    Assert-CoreTrue ($partial.workspacePath -eq 'D:\Work' -and $partial.syncConcurrency -eq 2 -and @($partial.githubOwners).Count -gt 0) 'Config: readable values survive when others are missing'
}
catch {
    Write-Host "FAIL: Unhandled test error: $($_.Exception.Message)`n$($_.ScriptStackTrace)" -ForegroundColor Red
    $script:failed = $true
}
finally {
    Remove-Item -LiteralPath $testRoot -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ''
Write-Host "Assertions passed: $script:passCount"

if ($script:failed) {
    Write-Host 'Result: FAIL' -ForegroundColor Red
    exit 1
}

Write-Host 'Result: PASS' -ForegroundColor Green
exit 0
