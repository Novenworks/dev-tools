#Requires -Version 5.1

<#
.SYNOPSIS
    Records what DevTools really prints for a demo workspace, for the screenshots in the docs.
.DESCRIPTION
    Runs a temporary copy of DevTools. The copy also prints its questions, which
    normally bypass the output, and marks where the screen is cleared.
    tools/render-screens.js turns the result into images.
#>
param([Parameter(Mandatory = $true)][string]$OutputFile, [string]$Workspace = 'C:\Projects', [string]$Screen = '', [string]$Keep = '')

$ErrorActionPreference = 'Continue'
$root = Split-Path -Parent $PSScriptRoot
$tool = Join-Path ([System.IO.Path]::GetTempPath()) 'devtools-capture'

# The second half of this file: one screen, in its own process, with typed answers on stdin.
if ($Screen) {
    $arguments = @($Screen -split ' ' | Where-Object { $_ })
    $lines = New-Object System.Collections.ArrayList
    $line = @()
    $kept = $false
    & (Join-Path $tool 'dev-core.ps1') @arguments 6>&1 | ForEach-Object {
        $message = $_.MessageData
        if ($message -isnot [System.Management.Automation.HostInformationMessage]) { return }
        if ($kept) { return }
        if ($message.Message -eq '<<CLEAR>>') {
            # Normally the last screen counts. -Keep names a text on an earlier one.
            if ($Keep -and (@($lines | ForEach-Object { $_ } | ForEach-Object { $_.t }) -join ' ') -match $Keep) { $kept = $true; return }
            $lines.Clear(); $line = @(); return
        }
        $parts = "$($message.Message)" -split "`r?`n"
        for ($i = 0; $i -lt $parts.Count; $i++) {
            $line += @{ t = $parts[$i]; c = "$($message.ForegroundColor)" }
            if ($i -lt $parts.Count - 1 -or -not $message.NoNewLine) { [void]$lines.Add(@($line)); $line = @() }
        }
    }
    ConvertTo-Json -InputObject @($lines) -Depth 5 -Compress | Set-Content -LiteralPath $OutputFile -Encoding UTF8
    exit 0
}

if (Test-Path -LiteralPath $Workspace) { throw "$Workspace already exists. Choose another folder." }
Remove-Item -LiteralPath $tool -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $tool, $Workspace | Out-Null
foreach ($item in @('lib', 'commands', 'examples', 'dev.cmd', 'dev-core.ps1', 'config.example.json', 'VERSION')) { Copy-Item -LiteralPath (Join-Path $root $item) -Destination $tool -Recurse }

$corePath = Join-Path $tool 'dev-core.ps1'
$core = Get-Content -LiteralPath $corePath -Raw
$anchor = '$answer = if ($Prompt) { '
if (-not $core.Contains($anchor)) { throw 'dev-core.ps1 changed. Update tools/Capture-Screens.ps1.' }
$core = $core.Replace($anchor, '$answer = if ($Prompt) { Write-Host "${Prompt}: "; ')
$core = $core.Replace('$script:BlankReads = 0', "function Clear-Screen { Write-Host '<<CLEAR>>' }`n`$script:BlankReads = 0")
Set-Content -LiteralPath $corePath -Value $core -Encoding UTF8

# A small workspace where every state comes from real Git history.
function Invoke-DemoGit { param([string]$Path, [string[]]$GitArgs) & git -C $Path @GitArgs 2>&1 | Out-Null }
$remotes = Join-Path $tool 'remotes'
New-Item -ItemType Directory -Force -Path $remotes | Out-Null
$demo = @(
    @{ Name = 'storefront'; State = 'current'; Files = @{ 'package.json' = '{ "name": "storefront", "scripts": { "dev": "next dev" }, "dependencies": { "next": "16.0.0", "react": "19.2.0" } }'; 'next.config.js' = 'module.exports = {}'; 'tsconfig.json' = '{}' } }
    @{ Name = 'booking-api'; State = 'behind'; Files = @{ 'package.json' = '{ "name": "booking-api", "scripts": { "dev": "node --watch server.js" } }' } }
    @{ Name = 'client-portal'; State = 'changed'; Files = @{ 'package.json' = '{ "name": "client-portal", "scripts": { "dev": "vite" } }' } }
    @{ Name = 'design-tokens'; State = 'current'; Files = @{ 'tokens.json' = '{}' } }
    @{ Name = 'docs-site'; State = 'ahead'; Files = @{ 'index.md' = '# Docs' } }
    @{ Name = 'invoice-tool'; State = 'gone'; Files = @{ 'app.py' = 'print()' } }
    @{ Name = 'photo-archive'; State = 'current'; Files = @{ 'index.html' = '<p>Photos</p>' } }
)

foreach ($project in $demo) {
    $path = Join-Path $Workspace $project.Name
    $remote = Join-Path $remotes "$($project.Name).git"
    & git init --quiet --bare -b main $remote
    & git init --quiet -b main $path
    Invoke-DemoGit $path @('config', 'user.name', 'Demo')
    Invoke-DemoGit $path @('config', 'user.email', 'demo@example.com')
    foreach ($file in $project.Files.Keys) { Set-Content -LiteralPath (Join-Path $path $file) -Value $project.Files[$file] }
    Invoke-DemoGit $path @('add', '.')
    Invoke-DemoGit $path @('commit', '--quiet', '-m', 'First version')
    Invoke-DemoGit $path @('remote', 'add', 'origin', $remote)
    Invoke-DemoGit $path @('push', '--quiet', '-u', 'origin', 'main')

    if ($project.State -eq 'behind') {
        Set-Content -LiteralPath (Join-Path $path 'server.js') -Value '// update'
        Invoke-DemoGit $path @('add', '.')
        Invoke-DemoGit $path @('commit', '--quiet', '-m', 'Add the calendar endpoint')
        Invoke-DemoGit $path @('push', '--quiet')
        Invoke-DemoGit $path @('reset', '--quiet', '--hard', 'HEAD~1')
    }
    if ($project.State -eq 'changed') { Set-Content -LiteralPath (Join-Path $path 'login.css') -Value 'body {}' }
    if ($project.State -eq 'ahead') {
        Set-Content -LiteralPath (Join-Path $path 'install.md') -Value '# Install'
        Invoke-DemoGit $path @('add', '.')
        Invoke-DemoGit $path @('commit', '--quiet', '-m', 'Write the install guide')
    }
    if ($project.State -eq 'gone') {
        Invoke-DemoGit $path @('switch', '--quiet', '-c', 'fix-rounding')
        Invoke-DemoGit $path @('push', '--quiet', '-u', 'origin', 'fix-rounding')
        Invoke-DemoGit $path @('push', '--quiet', 'origin', '--delete', 'fix-rounding')
        Invoke-DemoGit $path @('fetch', '--quiet', '--prune')
    }
}

$config = Get-Content -LiteralPath (Join-Path $tool 'config.example.json') -Raw | ConvertFrom-Json
$config.workspacePath = $Workspace
$config.githubOwners = @('acme-studio')
$config.defaultEditor = 'explorer'
$config | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $tool 'config.json') -Encoding UTF8

$screens = [ordered]@{}

# What the usual script prints for the same folder: git pull in every project. It runs on a copy,
# because it changes the project that is behind.
$copy = Join-Path $tool 'loop'
Copy-Item -LiteralPath $Workspace -Destination $copy -Recurse
$screens['loop'] = @(foreach ($folder in Get-ChildItem -LiteralPath $copy -Directory) {
    foreach ($text in (& git -C $folder.FullName pull 2>&1)) { , @(@{ t = "$text"; c = '' }) }
})

foreach ($entry in @(
    @{ Name = 'home'; Command = 'home'; Answers = @('4') }
    @{ Name = 'doctor'; Command = 'doctor'; Answers = @('n', 'n', 'n', 'n') }
    @{ Name = 'sync'; Command = 'sync'; Answers = @('') }
    @{ Name = 'status'; Command = 'status'; Answers = @('') }
    @{ Name = 'open'; Command = 'open'; Answers = @('') }
    @{ Name = 'settings'; Command = 'settings'; Answers = @('') }
    @{ Name = 'configure'; Command = 'configure'; Answers = @('', '', '', '', 'y') }
    @{ Name = 'info'; Command = 'info storefront'; Answers = @('9') }
    @{ Name = 'start'; Command = 'start storefront'; Answers = @('n') }
    @{ Name = 'publish'; Command = 'publish client-portal'; Answers = @('Restyle the sign-in page', 'n') }
    @{ Name = 'summary'; Command = 'summary docs-site'; Answers = @('') }
    @{ Name = 'backup'; Command = 'backup'; Answers = @('n') }
    @{ Name = 'repair'; Command = 'repos'; Answers = @('4', '1', 'y'); Keep = 'Repaired' }
)) {
    $part = Join-Path $tool "$($entry.Name).json"
    $extra = @(if ($entry.Keep) { '-Keep'; $entry.Keep })
    ($entry.Answers -join "`n") | & (Get-Process -Id $PID).Path -NoProfile -ExecutionPolicy Bypass -File $PSCommandPath -OutputFile $part -Screen $entry.Command @extra | Out-Null
    # Screens end when their answers do. What was printed after that is not part of the picture.
    $screens[$entry.Name] = Get-Content -LiteralPath $part -Raw -Encoding UTF8 | ConvertFrom-Json
}

$result = [ordered]@{ version = (Get-Content -LiteralPath (Join-Path $tool 'VERSION') -Raw).Trim(); system = "$([Environment]::OSVersion.VersionString), PowerShell $($PSVersionTable.PSVersion)"; screens = $screens }
ConvertTo-Json -InputObject $result -Depth 8 -Compress | Set-Content -LiteralPath $OutputFile -Encoding UTF8
Remove-Item -LiteralPath $tool, $Workspace -Recurse -Force
Write-Host "Saved $OutputFile"
