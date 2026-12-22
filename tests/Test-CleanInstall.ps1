#Requires -Version 5.1

<#
.SYNOPSIS
    Installs the release zip the way a new user would, and uses it.
.DESCRIPTION
    Changes the user PATH of this computer, so it only runs in GitHub Actions
    or with -AllowPathChanges. It removes what it added when it ends.
#>
param(
    [Parameter(Mandatory = $true)][string]$Package,
    [switch]$AllowPathChanges
)

$ErrorActionPreference = 'Continue'
if (-not $env:GITHUB_ACTIONS -and -not $AllowPathChanges) {
    Write-Host 'This test changes your user PATH. Add -AllowPathChanges to run it here.'
    exit 1
}

$onWindows = $env:OS -eq 'Windows_NT'
$runner = (Get-Process -Id $PID).Path
$failures = 0

function Assert-Step {
    param($Condition, [string]$Message, [string]$Detail = '')
    if ($Condition) { Write-Host "PASS: $Message" -ForegroundColor Green; return }
    Write-Host "FAIL: $Message" -ForegroundColor Red
    if ($Detail) { Write-Host $Detail }
    $script:failures++
}

function Get-RawUserPath {
    if (-not $onWindows) { return '' }
    return [string](Get-Item 'HKCU:\Environment').GetValue('Path', '', 'DoNotExpandEnvironmentNames')
}

function Invoke-NewTerminal {
    <#
    .SYNOPSIS
        Runs "dev" with the PATH a newly opened terminal would have.
    #>
    param([string[]]$Arguments = @(), [string[]]$Answers = @(''))

    $before = $env:PATH
    try {
        if ($onWindows) { $env:PATH = "$([Environment]::GetEnvironmentVariable('Path', 'Machine'));$([Environment]::GetEnvironmentVariable('Path', 'User'))" }
        else { $env:PATH = "$HOME/.local/bin:$before" }
        $text = ($Answers -join "`n") | & dev @Arguments 2>&1 | Out-String
        return [pscustomobject]@{ Code = $LASTEXITCODE; Text = $text }
    }
    finally { $env:PATH = $before }
}

# A folder with a space, as in many Windows user names.
$base = Join-Path ([System.IO.Path]::GetTempPath()) "Dev Tools $([guid]::NewGuid().ToString('N').Substring(0, 8))"
$root = Join-Path $base 'dev-tools'
$workspace = Join-Path $base 'My Projects'
New-Item -ItemType Directory -Force -Path $base | Out-Null

$originalPath = Get-RawUserPath
if ($onWindows) {
    # An entry with a variable shows whether the installer keeps PATH as written.
    $marker = '%USERPROFILE%\devtools-path-check'
    Set-ItemProperty 'HKCU:\Environment' -Name Path -Value ("$originalPath;$marker".TrimStart(';')) -Type ExpandString
}

try {
    Write-Host "System: $([Environment]::OSVersion.VersionString), PowerShell $($PSVersionTable.PSVersion)"

    if ($onWindows) { Expand-Archive -LiteralPath $Package -DestinationPath $base }
    else { & unzip -q $Package -d $base }
    Assert-Step (Test-Path -LiteralPath (Join-Path $root 'VERSION')) 'The zip extracts to a dev-tools folder'
    Assert-Step (-not (Test-Path -LiteralPath (Join-Path $root 'config.json'))) 'The zip contains no personal settings'

    if ($onWindows) { $output = & $runner -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'install.ps1') 2>&1 | Out-String }
    else { $output = & sh (Join-Path $root 'install.sh') 2>&1 | Out-String }
    Assert-Step ($LASTEXITCODE -eq 0 -and $output -match 'DevTools is installed') 'The installer finishes and all its checks pass' $output

    if ($onWindows) {
        $path = Get-RawUserPath
        Assert-Step ($path -like "*$marker*") 'Other PATH entries are kept as written' $path
        Assert-Step ($path -like "*$root*") 'DevTools is on the user PATH' $path
    }

    $version = (Get-Content -LiteralPath (Join-Path $root 'VERSION') -Raw).Trim()
    $result = Invoke-NewTerminal -Arguments @('self', 'version')
    Assert-Step ($result.Code -eq 0 -and $result.Text -match [regex]::Escape("v$version")) 'A new terminal finds dev' $result.Text

    # Setup: folder, owner, editor, message, save, continue. Then the menu, and exit.
    $result = Invoke-NewTerminal -Answers @($workspace, 'octocat', 'explorer', '', 'y', '', '2', '23')
    Assert-Step ($result.Text -match 'Setup Wizard' -and $result.Text -match 'System Status') 'The first launch leads through setup to Home' $result.Text
    $config = Get-Content -LiteralPath (Join-Path $root 'config.json') -Raw | ConvertFrom-Json
    Assert-Step ($config.workspacePath -eq $workspace -and @($config.githubOwners)[0] -eq 'octocat') 'Setup saves the answers, without editing any file'
    Assert-Step (Test-Path -LiteralPath $workspace) 'Setup creates the workspace folder'

    # One real public repository, then the everyday commands.
    & git clone --quiet --depth 1 https://github.com/octocat/Hello-World.git (Join-Path $workspace 'Hello-World') 2>&1 | Out-Null
    foreach ($case in @(
        @{ Arguments = @('doctor'); Expected = 'Git' }
        @{ Arguments = @('sync'); Expected = 'Hello-World' }
        @{ Arguments = @('status'); Expected = 'Repository Health' }
        @{ Arguments = @('info', 'Hello-World'); Expected = 'octocat/Hello-World' }
        @{ Arguments = @('summary', 'Hello-World'); Expected = 'commit' }
        @{ Arguments = @('favorites', 'add', 'Hello-World'); Expected = 'Added Hello-World' }
        @{ Arguments = @('help'); Expected = 'Welcome to DevTools' }
    )) {
        $result = Invoke-NewTerminal -Arguments $case.Arguments
        Assert-Step ($result.Text -match $case.Expected -and $result.Text -notmatch 'is not recognized|ParserError|Exception') "dev $($case.Arguments -join ' ')" $result.Text
    }

    $result = Invoke-NewTerminal -Arguments @('self', 'uninstall') -Answers @('y')
    if ($onWindows) { Assert-Step ((Get-RawUserPath) -notlike "*$root*" -and (Get-RawUserPath) -like "*$marker*") 'Uninstall removes only DevTools from PATH' $result.Text }
    else { Assert-Step (-not (Test-Path -LiteralPath "$HOME/.local/bin/dev")) 'Uninstall removes the dev command' $result.Text }
}
finally {
    if ($onWindows) { Set-ItemProperty 'HKCU:\Environment' -Name Path -Value $originalPath -Type ExpandString }
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
}

if ($failures -gt 0) { Write-Host "Result: FAIL ($failures)" -ForegroundColor Red; exit 1 }
Write-Host 'Result: PASS' -ForegroundColor Green
exit 0
