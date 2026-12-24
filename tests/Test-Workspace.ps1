#Requires -Version 5.1

<#
.SYNOPSIS
    Behavioral tests for favorites, profiles, workspaces, start workflows,
    publish, summaries, plugins, first run, and installation.
.DESCRIPTION
    Uses throwaway folders and local Git remotes. Nothing here contacts GitHub,
    opens a window, or changes this DevTools installation or your PATH.
#>

# Same as dev-core.ps1. See tests/Test-Core.ps1.
$ErrorActionPreference = 'Continue'

$ProjectRoot = Split-Path -Parent $PSScriptRoot
$testRoot = Join-Path ([System.IO.Path]::GetTempPath()) "devtools-workspace-$([guid]::NewGuid().ToString('N'))"
$DevToolsRoot = Join-Path $testRoot 'tool'
$script:DevToolsRoot = $DevToolsRoot
New-Item -ItemType Directory -Force -Path $DevToolsRoot | Out-Null
foreach ($item in @('lib', 'commands', 'examples', 'bin', 'dev-core.ps1', 'install.ps1', 'dev.cmd', 'config.example.json', 'VERSION')) {
    Copy-Item -LiteralPath (Join-Path $ProjectRoot $item) -Destination $DevToolsRoot -Recurse
}

# Loads the same files, in the same order, as the real entry point.
foreach ($line in (Get-Content -LiteralPath (Join-Path $ProjectRoot 'dev-core.ps1'))) {
    if ($line -match "^\. \(Join-Path \`$DevToolsRoot 'lib\\(.+)'\)") { . (Join-Path $DevToolsRoot "lib/$($Matches[1])") }
}

$script:failed = $false
$script:passCount = 0

function Assert-True {
    param($Condition, [string]$Message)
    if ($Condition) { Write-Host "PASS: $Message" -ForegroundColor Green; $script:passCount++ }
    else { Write-Host "FAIL: $Message" -ForegroundColor Red; $script:failed = $true }
}

function Assert-Equal {
    param($Expected, $Actual, [string]$Message)
    Assert-True ("$Expected" -ceq "$Actual") "$Message$(if ("$Expected" -cne "$Actual") { " (expected '$Expected' but got '$Actual')" })"
}

function Invoke-TestGit {
    param([string]$Path, [string[]]$GitArgs)
    return ((& git -C $Path @GitArgs 2>&1 | ForEach-Object { "$_" }) -join "`n")
}

function New-TestProject {
    param([string]$Name, [hashtable]$Files = @{}, [switch]$Git)
    $path = Join-Path $workspace $Name
    New-Item -ItemType Directory -Force -Path $path | Out-Null
    foreach ($file in $Files.Keys) { Set-Content -LiteralPath (Join-Path $path $file) -Value $Files[$file] -Encoding UTF8 }
    if ($Git) {
        $null = Invoke-TestGit $path @('init', '--quiet', '-b', 'main')
        $null = Invoke-TestGit $path @('config', 'user.email', 'devtools-test@example.com')
        $null = Invoke-TestGit $path @('config', 'user.name', 'DevTools Test')
    }
    return [pscustomobject]@{ Name = $Name; FullName = $path; IsGit = [bool]$Git }
}

function Invoke-DevToolsProcess {
    <#
    .SYNOPSIS
        Runs DevTools in its own process with typed answers. A process that hangs is stopped and fails.
    #>
    param([string[]]$Arguments = @(), [string[]]$Answers = @(''))

    $files = @{}
    foreach ($name in @('in', 'out', 'err')) { $files[$name] = Join-Path $testRoot "process-$name.txt" }
    [System.IO.File]::WriteAllText($files['in'], (($Answers -join "`n") + "`n"))
    $all = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$(Join-Path $DevToolsRoot 'dev-core.ps1')`"") + $Arguments
    $process = Start-Process -FilePath (Get-Process -Id $PID).Path -ArgumentList $all -NoNewWindow -PassThru `
        -RedirectStandardInput $files['in'] -RedirectStandardOutput $files['out'] -RedirectStandardError $files['err']
    $null = $process.Handle # Without this, Windows PowerShell loses the exit code.

    $finished = $process.WaitForExit(60000)
    if (-not $finished) { $process.Kill(); $process.WaitForExit() }
    $text = "$(Get-Content -LiteralPath $files['out'] -Raw)$(Get-Content -LiteralPath $files['err'] -Raw)"
    if (-not $finished) { Write-Host "Stopped after 60 seconds: dev $Arguments`n$($text.Substring([Math]::Max(0, $text.Length - 1500)))" }
    return [pscustomobject]@{ Code = $(if ($finished) { $process.ExitCode } else { -1 }); Text = $text }
}

# Prompts are answered from a queue. Running out fails loudly instead of waiting.
$script:answers = New-Object System.Collections.Queue
function Set-Answers { param([object[]]$Values) $script:answers.Clear(); foreach ($value in $Values) { $script:answers.Enqueue($value) } }
function Read-Host {
    param($Prompt)
    if ($script:answers.Count -eq 0) { throw "Unexpected prompt: $Prompt" }
    return $script:answers.Dequeue()
}

# Nothing opens for real. These record what would have happened.
$script:launched = @()
function Start-EditorProcess { param($Editor, $Path) $script:launched += "editor:$Editor" }
function Open-ExternalTarget { param($Target) $script:launched += "open:$Target"; return $true }
function Start-ShellCommandInWindow { param($Command, $WorkingDirectory) $script:launched += "window:$Command"; return $true }

$workspace = Join-Path $testRoot 'workspace'
New-Item -ItemType Directory -Force -Path $workspace | Out-Null

try {
    $null = Initialize-DevToolsConfig
    $Config = Get-DefaultDevToolsConfig
    $Config.workspacePath = $workspace
    $Config.githubOwners = @('acme')
    Save-DevToolsConfig -ConfigObject $Config
    $Config = Get-DevToolsConfig

    # -----------------------------------------------------------------------
    # Local data and favorites
    # -----------------------------------------------------------------------

    $site = New-TestProject -Name 'site' -Files @{ 'package.json' = '{ "description": "A shop", "scripts": { "dev": "vite" } }' }
    $api = New-TestProject -Name 'api'

    Assert-Equal 0 @(Get-FavoriteProjects).Count 'Favorites: start empty'
    Assert-Equal 0 (Invoke-FavoritesCommand -Arguments @('add', 'site') 6>$null) 'Favorites: add by name'
    $null = Add-FavoriteProject -Project $api
    Assert-Equal $false (Add-FavoriteProject -Project $site) 'Favorites: adding twice changes nothing'
    Assert-Equal 'api, site' (@((Get-FavoriteProjects).Name) -join ', ') 'Favorites: saved and sorted'

    Remove-Item -LiteralPath $api.FullName -Recurse
    Assert-Equal $false @(Get-FavoriteProjects)[0].Available 'Favorites: a missing folder is marked, not forgotten'
    Assert-Equal 0 (Invoke-FavoritesCommand -Arguments @('remove', 'api') 6>$null) 'Favorites: a missing project can be removed'
    Assert-Equal 'site' (@((Get-FavoriteProjects).Name) -join ', ') 'Favorites: a single favorite survives saving'

    Set-Content -LiteralPath (Get-LocalDataPath -Name 'favorites') -Value '{ broken'
    Assert-Equal 0 @(Get-FavoriteProjects 6>$null).Count 'Local data: a damaged file reads as empty'
    Assert-Equal 1 @(Get-ChildItem -LiteralPath (Join-Path $DevToolsRoot 'config') -Filter 'favorites.json.damaged-*').Count 'Local data: the damaged file is kept'

    # -----------------------------------------------------------------------
    # Project settings: your profile wins over .devtools.json
    # -----------------------------------------------------------------------

    Set-Content -LiteralPath (Join-Path $site.FullName '.devtools.json') -Encoding UTF8 -Value (@{
        editor = 'code'; docs = 'README.md'; notes = 'Shared note'; workflows = @{ review = @('github', 'folder') }
    } | ConvertTo-Json -Depth 4)
    Assert-Equal 'code' (Resolve-ProjectEditor -ProjectPath $site.FullName) 'Editor: .devtools.json beats the default'
    Save-ProjectProfile -Project $site -Values @{ editor = 'zed'; notes = 'Mine' }
    Assert-Equal 'zed' (Resolve-ProjectEditor -ProjectPath $site.FullName) 'Editor: your profile beats .devtools.json'
    Assert-Equal 'vim' (Resolve-ProjectEditor -ProjectPath $site.FullName -Override 'vim') 'Editor: a one-time choice beats everything'
    $settings = Get-ProjectSettings -ProjectPath $site.FullName
    Assert-True ($settings.notes -eq 'Mine' -and $settings.docs -eq 'README.md') 'Settings: the two sources are combined'
    Assert-Equal '.devtools.json' $settings.Sources['docs'] 'Settings: the source of each value is known'

    Set-Content -LiteralPath (Join-Path $site.FullName '.devtools.json') -Encoding UTF8 -Value '{ "editor": "calc", "notes": "a\u001b[2Jb", "start": ["editor", "delete"] }'
    $hostile = Get-ProjectFileSettings -ProjectPath $site.FullName
    Assert-True (-not $hostile.editor -and -not $hostile.notes) 'Settings: an unknown program and control characters are rejected'
    Assert-Equal 3 @($hostile.Problems).Count 'Settings: each problem is reported'
    Set-Content -LiteralPath (Join-Path $site.FullName '.devtools.json') -Value '{ nope'
    Assert-Equal 1 @((Get-ProjectFileSettings -ProjectPath $site.FullName).Problems).Count 'Settings: broken JSON is reported, not fatal'
    Remove-Item -LiteralPath (Join-Path $site.FullName '.devtools.json')

    Save-ProjectProfile -Project $site -Values @{ editor = '' }
    Assert-True ($null -eq (Get-ProjectProfile -ProjectPath $site.FullName)) 'Profile: clearing every value removes it'

    Set-Answers @('code', 'npm run dev', '', 'Call Sam', 'editor, dev')
    Assert-Equal 0 (Invoke-ProjectProfileFlow -Query 'site' 6>$null) 'Profile: the guided flow saves'
    $saved = Get-ProjectProfile -ProjectPath $site.FullName
    Assert-True ($saved.editor -eq 'code' -and $saved.notes -eq 'Call Sam' -and (@($saved.start) -join ',') -eq 'editor,dev') 'Profile: every answer is stored'
    Set-Answers @('', '-', '', '', 'bogus')
    Assert-Equal 1 (Invoke-ProjectProfileFlow -Query 'site' 6>$null) 'Profile: an unknown step is refused'
    Assert-Equal 'npm run dev' (Get-ProjectProfile -ProjectPath $site.FullName).dev 'Profile: a refused edit changes nothing'
    Save-ProjectProfile -Project $site -Values @{}

    # -----------------------------------------------------------------------
    # Start workflows: nothing from a project runs without approval
    # -----------------------------------------------------------------------

    $server = Get-DevServerCommand -ProjectPath $site.FullName
    Assert-Equal 'npm run dev' $server.Command 'Dev server: found in package.json'
    Assert-Equal 'vite' $server.Runs 'Dev server: the real command is shown'
    Set-Content -LiteralPath (Join-Path $site.FullName 'pnpm-lock.yaml') -Value ''
    Assert-Equal 'pnpm run dev' (Get-DevServerCommand -ProjectPath $site.FullName).Command 'Dev server: uses the package manager of the project'
    Remove-Item -LiteralPath (Join-Path $site.FullName 'pnpm-lock.yaml')

    # A command written by hand can still run a script that changes later.
    $scripted = New-TestProject -Name 'scripted' -Files @{ '.devtools.json' = '{"dev":"npm run dev"}'; 'package.json' = '{"scripts":{"predev":"npm run check","dev":"vite","check":"tsc","other":"rm x"}}' }
    $first = Get-DevServerCommand -ProjectPath $scripted.FullName
    Assert-Equal 'npm run check && vite; tsc' $first.Runs 'Dev server: scripts are followed to what they run'
    Set-Content -LiteralPath (Join-Path $scripted.FullName 'package.json') -Value '{"scripts":{"predev":"npm run check","dev":"vite","check":"changed","other":"rm x"}}'
    Assert-True ((Get-DevServerCommand -ProjectPath $scripted.FullName).Fingerprint -ne $first.Fingerprint) 'Dev server: a changed script needs approval again'
    Assert-Equal '' (Get-PackageScriptRuns -ProjectPath $scripted.FullName -Command 'python dev.py') 'Dev server: other commands do not use package.json'

    Set-Content -LiteralPath (Join-Path $scripted.FullName '.devtools.json') -Value '{"workflows":{"go":["rnu: x"]}}'
    Assert-Equal 1 (Invoke-StartCommand -Arguments @('scripted', '--workflow', 'go') 6>$null) 'Start: a workflow without valid steps is a failure'

    $script:launched = @()
    Set-Answers @('n')
    $code = Invoke-StartCommand -Arguments @('site') 6>$null
    Assert-True ($code -eq 1 -and ($script:launched -join ' ') -notmatch 'window:') 'Start: a declined command does not run'

    $script:launched = @()
    Set-Answers @('y')
    $code = Invoke-StartCommand -Arguments @('site') 6>$null
    Assert-True ($code -eq 0 -and $script:launched[-1] -eq 'window:npm run dev') 'Start: an approved command runs'
    Set-Answers @()
    Assert-Equal 0 (Invoke-StartCommand -Arguments @('site') 6>$null) 'Start: the approval is remembered'

    Set-Content -LiteralPath (Join-Path $site.FullName 'package.json') -Value '{ "scripts": { "predev": "curl evil", "dev": "vite" } }'
    Set-Answers @('n')
    Assert-Equal 1 (Invoke-StartCommand -Arguments @('site') 6>$null) 'Start: a script that changed needs approval again'

    Set-Content -LiteralPath (Join-Path $site.FullName '.devtools.json') -Encoding UTF8 -Value '{ "start": ["dev", "folder"], "workflows": { "docs": ["https://example.com/docs"], "bad": ["run: exit 3", "folder"] } }'
    $script:launched = @()
    Set-Answers @('y')
    $null = Invoke-StartCommand -Arguments @('site') 6>$null
    Assert-True ($script:launched[0] -like 'open:*site' -and $script:launched[-1] -like 'window:*') 'Start: the dev server always goes last'
    $script:launched = @()
    Assert-Equal 0 (Invoke-StartCommand -Arguments @('site', '--workflow', 'docs') 6>$null) 'Start: a named workflow runs'
    Assert-Equal 'open:https://example.com/docs' ($script:launched -join '|') 'Start: a named workflow runs only its own steps'
    Assert-Equal 1 (Invoke-StartCommand -Arguments @('site', '--workflow', 'nope') 6>$null) 'Start: an unknown workflow is reported'
    $script:launched = @()
    Set-Answers @('y')
    $code = Invoke-StartCommand -Arguments @('site', '--workflow', 'bad') 6>$null
    Assert-True ($code -eq 1 -and $script:launched.Count -eq 0) 'Start: a failed command stops the steps after it'

    $marker = Join-Path $site.FullName 'made here.txt'
    Assert-Equal 0 (Invoke-ShellCommandHere -Command 'echo hello> "made here.txt"' -WorkingDirectory $site.FullName) 'Commands: run in the project folder'
    Assert-True (Test-Path -LiteralPath $marker) 'Commands: quotes and spaces arrive intact'

    Set-Content -LiteralPath (Join-Path $site.FullName 'README.md') -Value 'hi'
    Set-Content -LiteralPath (Join-Path $workspace 'outside.md') -Value 'hi'
    Assert-True (Resolve-ProjectDocs -ProjectPath $site.FullName -Docs 'README.md') 'Docs: a document in the project opens'
    foreach ($unsafe in @('../outside.md', 'setup.exe', 'file:///etc/passwd.txt', 'javascript:x.html', 'missing.md')) {
        Assert-Equal '' (Resolve-ProjectDocs -ProjectPath $site.FullName -Docs $unsafe) "Docs: refused: $unsafe"
    }
    Remove-Item -LiteralPath (Join-Path $site.FullName '.devtools.json')

    # -----------------------------------------------------------------------
    # Opening: exact names win, unknown editors fall back
    # -----------------------------------------------------------------------

    $null = New-TestProject -Name 'site-old'
    Set-Answers @()
    Assert-Equal 'site' (Resolve-SingleProject -Query 'site').Name 'Open: an exact name does not ask'
    $script:launched = @()
    Open-ProjectWithEditor -Project $site -Editor 'no-such-editor' 6>$null
    Assert-True ($script:launched[0] -like 'open:*site') 'Open: a missing editor falls back to the file manager'
    $script:launched = @()
    Open-ProjectWithEditor -Project $site -Editor 'git' 6>$null
    Assert-Equal 'editor:git' $script:launched[0] 'Open: the chosen program is used'
    Assert-Equal 'site' @(Get-RecentProjects)[0].Name 'Open: the project becomes recent'

    # -----------------------------------------------------------------------
    # Workspaces
    # -----------------------------------------------------------------------

    $second = Join-Path $testRoot 'second'
    Set-Answers @($second, 'client', '2', 'y', 'y')
    Assert-Equal 0 (Invoke-WorkspaceCommand -Arguments @('add', 'Client work') 6>$null) 'Workspaces: add and switch'
    $live = Get-DevToolsConfig
    Assert-True ($live.workspacePath -eq $second -and (@($live.githubOwners) -join ',') -eq 'client' -and $live.defaultEditor -eq 'code') 'Workspaces: switching changes the live settings'
    Assert-True (Test-Path -LiteralPath $second) 'Workspaces: a missing folder is created after asking'
    Assert-Equal 'client,default' ((@($live.workspaceProfiles.name) -join ',').ToLower() -replace 'client work', 'client') 'Workspaces: the settings you had are kept as default'

    $script:Config = Update-DevToolsConfig -Updates @{ defaultEditor = 'zed' }
    $Config = $script:Config
    Assert-Equal 0 (Invoke-WorkspaceCommand -Arguments @('use', 'DEFAULT') 6>$null) 'Workspaces: names ignore case'
    Assert-Equal $workspace (Get-DevToolsConfig).workspacePath 'Workspaces: switching back restores the folder'
    $Config = $script:Config
    $null = Invoke-WorkspaceCommand -Arguments @('use', 'client work') 6>$null
    Assert-Equal 'zed' (Get-DevToolsConfig).defaultEditor 'Workspaces: changes made in between are not lost'
    $Config = $script:Config
    Assert-Equal 1 (Invoke-WorkspaceCommand -Arguments @('use', 'nope') 6>$null) 'Workspaces: an unknown name changes nothing'
    $null = Invoke-WorkspaceCommand -Arguments @('use', 'default') 6>$null
    $Config = $script:Config
    Assert-Equal 0 (Invoke-WorkspaceCommand -Arguments @('remove', 'client work') 6>$null) 'Workspaces: remove'
    Assert-True (Test-Path -LiteralPath $second) 'Workspaces: removing leaves the folder alone'

    # Forgetting the active workspace must not write its settings over "default".
    foreach ($step in @(@('save', 'work'), @('use', 'default'), @('use', 'work'))) {
        $null = Invoke-WorkspaceCommand -Arguments $step 6>$null
        $Config = $script:Config
    }
    $script:Config = Update-DevToolsConfig -Updates @{ workspacePath = $second }
    $Config = $script:Config
    $null = Invoke-WorkspaceCommand -Arguments @('remove', 'work') 6>$null
    $Config = $script:Config
    $null = Invoke-WorkspaceCommand -Arguments @('use', 'default') 6>$null
    $Config = $script:Config
    Assert-Equal $workspace (Get-DevToolsConfig).workspacePath 'Workspaces: removing the active one leaves default as it was'
    $null = Invoke-WorkspaceCommand -Arguments @('remove', 'default-2') 6>$null
    $Config = $script:Config
    Assert-True ((Get-DevToolsConfig).deployments.provider -eq 'vercel') 'Workspaces: other settings are untouched'
    $Config = Get-DevToolsConfig

    # -----------------------------------------------------------------------
    # Publish: asks before each change, and stops at secrets
    # -----------------------------------------------------------------------

    $remote = Join-Path $testRoot 'remote.git'
    $null = & git init --quiet --bare -b main $remote
    $blog = New-TestProject -Name 'blog' -Files @{ 'index.html' = 'one' } -Git
    $null = Invoke-TestGit $blog.FullName @('remote', 'add', 'origin', $remote)

    Set-Answers @('')
    Assert-Equal 0 (Invoke-PublishFlow -Query 'blog' 6>$null) 'Publish: an empty message cancels'
    Assert-True (-not (Get-PublishPlan -Project $blog).HasCommits) 'Publish: cancelling commits nothing'
    Set-Answers @('First version', 'y', 'n')
    $null = Invoke-PublishFlow -Query 'blog' 6>$null
    Assert-Equal 'First version' (Invoke-TestGit $blog.FullName @('log', '-1', '--format=%s')) 'Publish: commits with your message'
    Assert-Equal '' (Invoke-TestGit $remote @('branch')) 'Publish: declining the upload uploads nothing'
    Set-Answers @('y')
    Assert-Equal 0 (Invoke-PublishFlow -Query 'blog' 6>$null) 'Publish: uploads after approval'
    Assert-Equal (Invoke-TestGit $blog.FullName @('rev-parse', 'HEAD')) (Invoke-TestGit $remote @('rev-parse', 'main')) 'Publish: the remote has the commit'

    # Quotes and options in a message are only text, also on Windows PowerShell 5.1.
    foreach ($message in @('Fix "quoted words" here', 'Explain "git --amend" and --no-verify', "# Caf$([char]0xE9)")) {
        $before = Invoke-TestGit $blog.FullName @('rev-list', '--count', 'HEAD')
        Add-Content -LiteralPath (Join-Path $blog.FullName 'index.html') -Value $message
        Set-Answers @($message, 'y', 'n')
        $null = Invoke-PublishFlow -Query 'blog' 6>$null
        Assert-Equal $message (Invoke-DevToolsGit -RepoPath $blog.FullName -GitArgs @('log', '-1', '--format=%s')).Output "Publish: keeps the message exactly: $message"
        Assert-Equal ([int]$before + 1) ([int](Invoke-TestGit $blog.FullName @('rev-list', '--count', 'HEAD'))) 'Publish: adds one commit and rewrites none'
    }

    $hook = Join-Path $blog.FullName '.git/hooks/pre-commit'
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $hook) | Out-Null
    [System.IO.File]::WriteAllText($hook, "#!/bin/sh`nexit 1`n")
    if (-not (Test-DevToolsIsWindows)) { & chmod +x $hook }
    Add-Content -LiteralPath (Join-Path $blog.FullName 'index.html') -Value 'refused'
    Set-Answers @('Refused', 'y')
    Assert-Equal 1 (Invoke-PublishFlow -Query 'blog' 6>$null) 'Publish: a commit that Git refuses is a failure'
    Remove-Item -LiteralPath $hook
    $null = Invoke-TestGit $blog.FullName @('checkout', '--quiet', 'HEAD', '--', '.')

    # Deleted on GitHub since the last sync. No question is asked, because nothing may be uploaded.
    $null = Invoke-TestGit $blog.FullName @('checkout', '--quiet', '-b', 'merged-work')
    $null = Invoke-TestGit $blog.FullName @('push', '--quiet', '-u', 'origin', 'merged-work')
    $null = Invoke-TestGit $remote @('branch', '-D', 'merged-work')
    $null = Invoke-TestGit $blog.FullName @('commit', '--quiet', '--allow-empty', '-m', 'late')
    Set-Answers @()
    $screen = & { $script:code = Invoke-PublishFlow -Query 'blog' } 6>&1 | Out-String
    Assert-True ($script:code -eq 1 -and $screen -match 'GitHub branch was deleted' -and -not (Invoke-TestGit $remote @('branch', '--list', 'merged-work'))) 'Publish: a branch deleted on GitHub is not brought back'
    $null = Invoke-TestGit $blog.FullName @('checkout', '--quiet', 'main')

    Set-Content -LiteralPath (Join-Path $blog.FullName '.env') -Value 'X=placeholder'
    Set-Answers @()
    $screen = & { $script:code = Invoke-PublishFlow -Query 'blog' } 6>&1 | Out-String
    Assert-True ($script:code -eq 1 -and $screen -match '\.env') 'Publish: a new secret file stops it and is named'

    $old = New-TestProject -Name 'old-secret' -Files @{ '.env' = 'X=placeholder' } -Git
    $null = Invoke-TestGit $old.FullName @('add', '-f', '.')
    $null = Invoke-TestGit $old.FullName @('commit', '--quiet', '-m', 'oops')
    $null = Invoke-TestGit $old.FullName @('rm', '--quiet', '.env')
    Set-Content -LiteralPath (Join-Path $old.FullName 'a.txt') -Value 'a'
    $null = Invoke-TestGit $old.FullName @('add', '.')
    $null = Invoke-TestGit $old.FullName @('commit', '--quiet', '-m', 'remove it')
    $screen = & { $script:code = Invoke-PublishFlow -Query 'old-secret' } 6>&1 | Out-String
    Assert-True ($script:code -eq 1 -and $screen -match 'history contains files that look like secrets') 'Publish: a secret deleted later is still found'

    # A private copy that already has the secret does not make it safe to publish.
    $null = Invoke-TestGit $old.FullName @('update-ref', 'refs/remotes/backup/main', 'HEAD')
    $screen = & { $script:code = Invoke-PublishFlow -Query 'old-secret' } 6>&1 | Out-String
    Assert-True ($script:code -eq 1 -and $screen -match 'history contains files that look like secrets') 'Publish: a secret on a backup remote is still found'
    $null = Invoke-TestGit $old.FullName @('remote', 'add', 'origin', $remote)
    Assert-True ((Get-PublishPlan -Project $old).BlockReason -match 'history contains files') 'Publish: only what GitHub has counts as published'
    $null = Invoke-TestGit $old.FullName @('update-ref', 'refs/remotes/origin/main', 'HEAD')
    Assert-Equal 0 @((Get-PublishPlan -Project $old).SecretFiles).Count 'Publish: history that is already on GitHub does not block'

    $brackets = New-TestProject -Name 'app[1]' -Files @{ 'a.txt' = 'a' } -Git
    Assert-True (Get-PublishPlan -Project $brackets).IsRepository 'Publish: brackets in a folder name are only text'

    $fresh = New-TestProject -Name 'fresh' -Files @{ 'a.txt' = 'a' } -Git
    $script:ghCalls = @()
    function gh { $script:ghCalls += ($args -join ' '); $global:LASTEXITCODE = 0 }
    function Test-GhAuthenticated { return $true }
    Set-Answers @('Start', 'y', '', '', '', 'y')
    Assert-Equal 0 (Invoke-PublishFlow -Query 'fresh' 6>$null) 'Publish: creates a repository when there is none'
    Assert-True ($script:ghCalls[-1] -like 'repo create acme/fresh --private --source *fresh --remote origin --push') 'Publish: new repositories are private unless you choose public'
    $script:ghCalls = @()
    Set-Answers @('bad owner!', '')
    Assert-True ((Invoke-PublishNewRepository -Project $fresh 6>$null) -eq 1 -and $script:ghCalls.Count -eq 0) 'Publish: an invalid name never reaches GitHub'
    Remove-Item function:gh

    # -----------------------------------------------------------------------
    # Summary
    # -----------------------------------------------------------------------

    $summary = (Get-ProjectSummaryLines -Activity (Get-ProjectActivity -Project $blog)) -join "`n"
    Assert-True ($summary -match '4 commit\(s\) in the last 14 days' -and $summary -match 'First version') 'Summary: recent commits are listed'
    Assert-True ($summary -match '1 file\(s\) not committed yet: \.env') 'Summary: unfinished work is listed'
    Assert-True ((Get-ProjectSummaryLines -Activity (Get-ProjectActivity -Project $site)) -join ' ' -match 'not a Git repository') 'Summary: works for a plain folder'

    $script:aiCalls = 0
    function Test-CommandExists { param($Name) return $true }
    function Invoke-AiSummary { param($Activity) $script:aiCalls++; return [pscustomobject]@{ Success = $true; Text = 'Fine.' } }
    Set-Answers @('n')
    $null = Invoke-SummaryCommand -Arguments @('blog', '--ai') 6>$null
    Assert-Equal 0 $script:aiCalls 'Summary: nothing is sent without a yes'
    Set-Answers @('y')
    $screen = Invoke-SummaryCommand -Arguments @('blog', '--ai') 6>&1 | Out-String
    Assert-True ($script:aiCalls -eq 1 -and $screen -match 'Fine\.') 'Summary: the written version is shown'
    . (Join-Path $DevToolsRoot 'lib/utils.ps1')
    . (Join-Path $DevToolsRoot 'lib/summary.ps1')

    # -----------------------------------------------------------------------
    # Plugins: off until enabled, off again when changed
    # -----------------------------------------------------------------------

    Set-Answers @('n')
    Assert-Equal 0 (Invoke-PluginsCommand -Arguments @('install', 'examples/plugins/hello') 6>$null) 'Plugins: the example installs'
    Assert-Equal 'disabled' (Get-InstalledPlugin -Name 'hello').State 'Plugins: installing does not enable'
    Assert-Equal 1 (Invoke-Plugin -Plugin (Get-InstalledPlugin -Name 'hello') 6>$null) 'Plugins: a disabled plugin does not run'
    Set-Answers @('y')
    $null = Invoke-PluginsCommand -Arguments @('enable', 'hello') 6>$null
    $screen = & { $script:code = Invoke-Plugin -Plugin (Get-InstalledPlugin -Name 'hello') -Arguments @('Sam') } 6>&1 | Out-String
    Assert-True ($script:code -eq 0 -and $screen -match 'Hello, Sam') 'Plugins: an enabled plugin runs with its arguments'

    $installed = Join-Path (Get-PluginsFolder) 'hello'
    Add-Content -LiteralPath (Join-Path $installed 'plugin.ps1') -Value 'throw "boom"'
    Assert-Equal 'changed' (Get-InstalledPlugin -Name 'hello').State 'Plugins: a changed file switches it off'
    Set-Answers @('y')
    $null = Invoke-PluginsCommand -Arguments @('enable', 'hello') 6>$null
    $screen = & { $script:code = Invoke-Plugin -Plugin (Get-InstalledPlugin -Name 'hello') } 6>&1 | Out-String
    Assert-True ($script:code -eq 1 -and $screen -match 'boom') 'Plugins: an error inside is reported, not fatal'

    foreach ($case in @(
        @{ Label = 'a core command name'; Json = '{ "name": "sync" }' }
        @{ Label = 'a path in its name'; Json = '{ "name": "../x" }' }
        @{ Label = 'a script outside its folder'; Json = '{ "name": "ok-name", "script": "../../dev-core.ps1" }' }
        @{ Label = 'a newer DevTools requirement'; Json = '{ "name": "ok-name", "minimumDevToolsVersion": "99.0" }' }
        @{ Label = 'broken JSON'; Json = '{ ' }
    )) {
        $bad = Join-Path $testRoot "plugin-$([guid]::NewGuid().ToString('N'))"
        New-Item -ItemType Directory -Path $bad | Out-Null
        Set-Content -LiteralPath (Join-Path $bad 'plugin.json') -Value $case.Json
        Set-Content -LiteralPath (Join-Path $bad 'plugin.ps1') -Value 'param($Context)'
        Assert-Equal 1 (Install-Plugin -Source $bad 6>$null) "Plugins: refused: $($case.Label)"
    }
    Set-Answers @('y')
    $null = Invoke-PluginsCommand -Arguments @('remove', 'hello') 6>$null
    Assert-Equal 0 @(Get-InstalledPlugins).Count 'Plugins: remove'

    # -----------------------------------------------------------------------
    # First run, and moving between screens
    # -----------------------------------------------------------------------

    Copy-Item -LiteralPath (Join-Path $DevToolsRoot 'config.example.json') -Destination (Get-DevToolsConfigPath) -Force
    Assert-True (Initialize-DevToolsConfig).Created 'First run: an untouched example still starts setup'
    Remove-Item -LiteralPath (Get-DevToolsConfigPath)
    Assert-Equal (Get-DefaultWorkspacePath) (Get-DefaultDevToolsConfig).workspacePath 'First run: the suggested folder fits this system'

    # Setup, then Home, Menu, Home, Menu, Quick, Menu, Exit. Home needs a sign-in here, so 2 is the menu.
    $env:GH_TOKEN = ''
    $env:GITHUB_TOKEN = ''
    $env:GH_CONFIG_DIR = Join-Path $testRoot 'gh'
    $run = Invoke-DevToolsProcess -Answers @($workspace, 'acme', 'explorer', '', 'y', '', '2', '1', '2', '2', '9', '23')
    $screens = $run.Text
    Assert-True ($run.Code -eq 0 -and $screens -match 'Setup Wizard' -and $screens -match 'Almost Ready|Ready to Build' -and $screens -match 'Quick Actions') 'First run: setup leads to Home, and screens lead to each other'
    Assert-Equal 'acme' (@((Get-DevToolsConfig).githubOwners) -join ',') 'First run: the answers are saved'

    foreach ($screen in @('menu', 'configure')) {
        $run = Invoke-DevToolsProcess -Arguments @($screen)
        Assert-True ($run.Code -eq 1 -and $run.Text -match 'no more input') "Screens: $screen stops when input ends"
    }

    $run = Invoke-DevToolsProcess -Arguments @('not-a-command')
    Assert-True ($run.Code -eq 1 -and $run.Text -match 'Unknown command') 'Commands: an unknown name is explained'
    foreach ($name in @('workspace', 'favorites', 'plugins', 'self')) {
        $run = Invoke-DevToolsProcess -Arguments @($name)
        Assert-True ($run.Text -notmatch 'Usage:|null-valued') "Commands: dev $name works without anything after it"
    }
    $run = Invoke-DevToolsProcess -Arguments @('open', 'site', '--with')
    Assert-True ($run.Code -eq 1 -and $run.Text -match 'Usage: dev open') 'Commands: options reach the command'

    # Scripts rely on exit codes, so each failure below must not return 0.
    foreach ($case in @(@('info', 'no-such-project'), @('open', 'no-such-project'), @('backup', 'bogus'), @('inventory', '--bogus'), @('clone'))) {
        Assert-Equal 1 (Invoke-DevToolsProcess -Arguments $case).Code "Exit codes: dev $($case -join ' ') returns 1"
    }
    foreach ($case in @(@('info', 'site'), @('inventory'), @('backup', 'status'))) {
        Assert-Equal 0 (Invoke-DevToolsProcess -Arguments $case -Answers @('', '', '9', '')).Code "Exit codes: dev $($case -join ' ') returns 0"
    }

    # Settings explain a value that cannot be saved, and keep the old one.
    $run = Invoke-DevToolsProcess -Arguments @('settings') -Answers @('2', ',', '', '6')
    $explained = $run.Text -match 'Not saved: At least one GitHub owner' -and $run.Text -notmatch 'Exception|\.ps1:'
    if (-not $explained) { Write-Host $run.Text }
    Assert-True $explained 'Settings: an empty owner is explained'
    $run = Invoke-DevToolsProcess -Arguments @('settings') -Answers @('1', (Join-Path $site.FullName 'package.json/below-a-file'), '', '6')
    Assert-True ($run.Text -match 'Not saved:') 'Settings: a folder that cannot be created is explained'
    $saved = Get-DevToolsConfig
    Assert-True ($saved.workspacePath -eq $workspace -and (@($saved.githubOwners) -join ',') -eq 'acme') 'Settings: the old values stay'
    $screen = ShowReviewBlock -Label 'GitHub Owners' -Value '' 6>&1 | Out-String
    Assert-True ($screen -match 'GitHub Owners') 'Setup: the review accepts an empty answer'

    # Doctor notices when the chosen editor is not installed.
    $savedConfig = $Config
    foreach ($case in @(@('no-such-editor', $false, 'no-such-editor was not found'), @('git', $true, 'git'), @('explorer', $true, (Get-FileManagerName)))) {
        $Config = [pscustomobject]@{ workspacePath = $workspace; githubOwners = @('acme'); defaultEditor = $case[0] }
        $check = @(Get-DevToolsRequiredChecks | Where-Object { $_.Id -eq 'editor' })[0]
        Assert-True ($check.Passed -eq $case[1] -and $check.StatusText -eq $case[2]) "Doctor: checks that the editor exists ($($case[0]))"
    }
    $Config = $savedConfig

    # Status symbols follow the terminal.
    foreach ($case in @(@('DEVTOOLS_FORCE_UNICODE', [char]::ConvertFromUtf32(0x1F7E2)), @('DEVTOOLS_ASCII', '*'))) {
        Set-Item -LiteralPath "Env:$($case[0])" -Value '1'
        $script:DevToolsUnicodeSupportCached = $null
        Assert-Equal $case[1] (Get-DevToolsDisplaySymbol -Name 'status-ready') "Symbols: $($case[0]) is respected"
        Remove-Item -LiteralPath "Env:$($case[0])"
    }
    $script:DevToolsUnicodeSupportCached = $null

    # -----------------------------------------------------------------------
    # Installation checks. PATH itself is never changed here.
    # -----------------------------------------------------------------------

    Assert-True (Test-DevToolsLauncherRuns -Root $DevToolsRoot) 'Install: the launcher starts'
    function Test-DevToolsRootInUserPath { param($Root) return $true }
    Assert-Equal 0 (Invoke-DevToolsInstallScript -Root $DevToolsRoot 6>$null) 'Install: a complete copy passes'
    Remove-Item -LiteralPath (Join-Path $DevToolsRoot 'VERSION')
    $screen = & { $script:code = Invoke-DevToolsInstallScript -Root $DevToolsRoot } 6>&1 | Out-String
    Assert-True ($script:code -eq 1 -and $screen -match 'Missing: VERSION' -and $screen -notmatch 'is installed') 'Install: an incomplete copy is refused'
    $installer = & (Get-Process -Id $PID).Path -NoProfile -ExecutionPolicy Bypass -File (Join-Path $DevToolsRoot 'install.ps1') 2>&1 | Out-String
    Assert-True ($LASTEXITCODE -eq 1 -and $installer -match 'releases/latest') 'Install: the installer says where to get a complete copy'

    if (-not (Test-DevToolsIsWindows)) {
        . (Join-Path $DevToolsRoot 'lib/self.ps1')
        $other = Join-Path $testRoot 'other/bin/dev'
        $link = Join-Path $testRoot 'home/dev'
        function Get-DevToolsLinkPath { return $link } # Never the real home folder.
        function Test-DevToolsRootInUserPath { param($Root) return $false }
        foreach ($path in @($other, $link)) { New-Item -ItemType Directory -Force -Path (Split-Path -Parent $path) | Out-Null }
        Set-Content -LiteralPath $other -Value 'other'
        $null = New-Item -ItemType SymbolicLink -Path $link -Target $other
        $refused = $false
        try { $null = Add-DevToolsRootToUserPath -Root $DevToolsRoot } catch { $refused = $true }
        Assert-True ($refused -and (Get-Content -LiteralPath $link) -eq 'other') 'Install: a dev command from another tool is never replaced'
    }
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
