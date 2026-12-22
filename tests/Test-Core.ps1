#Requires -Version 5.1

<#
.SYNOPSIS
    Behavioral tests for configuration recovery, clone, self-update, Home, and
    the screens that print remote URLs.
.DESCRIPTION
    Uses throwaway folders and Git repositories. Nothing here contacts GitHub or
    changes this DevTools installation.
#>

$ErrorActionPreference = 'Stop'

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
