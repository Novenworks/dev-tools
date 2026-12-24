# DevTools - manage local GitHub workspaces from one place

param(
    [Parameter(Position = 0)]
    [string]$Command = 'home',
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$CommandArgs
)

$script:DevToolsRoot = $PSScriptRoot
$DevToolsRoot = $script:DevToolsRoot
# Without arguments the parameter is $null, and @($null) would count as one.
$script:DevToolsCommandArgs = @($CommandArgs | Where-Object { $null -ne $_ })

. (Join-Path $DevToolsRoot 'lib\utils.ps1')
. (Join-Path $DevToolsRoot 'lib\platform.ps1')
. (Join-Path $DevToolsRoot 'lib\copy.ps1')
. (Join-Path $DevToolsRoot 'lib\ui.ps1')
. (Join-Path $DevToolsRoot 'lib\config.ps1')
. (Join-Path $DevToolsRoot 'lib\local-data.ps1')
. (Join-Path $DevToolsRoot 'lib\git.ps1')
. (Join-Path $DevToolsRoot 'lib\repo-git.ps1')
. (Join-Path $DevToolsRoot 'lib\repo-parallel.ps1')
. (Join-Path $DevToolsRoot 'lib\repo-state.ps1')
. (Join-Path $DevToolsRoot 'lib\repo-sync.ps1')
. (Join-Path $DevToolsRoot 'lib\repo-repair.ps1')
. (Join-Path $DevToolsRoot 'lib\repo-report.ps1')
. (Join-Path $DevToolsRoot 'lib\github.ps1')
. (Join-Path $DevToolsRoot 'lib\backup-remotes.ps1')
. (Join-Path $DevToolsRoot 'lib\backup-plan.ps1')
. (Join-Path $DevToolsRoot 'lib\doctor.ps1')
. (Join-Path $DevToolsRoot 'lib\deploy-config.ps1')
. (Join-Path $DevToolsRoot 'lib\backup-setup.ps1')
. (Join-Path $DevToolsRoot 'lib\deploy-github.ps1')
. (Join-Path $DevToolsRoot 'lib\deploy-vercel.ps1')
. (Join-Path $DevToolsRoot 'lib\deploy-model.ps1')
. (Join-Path $DevToolsRoot 'lib\deploy-report.ps1')
. (Join-Path $DevToolsRoot 'lib\deploy.ps1')
. (Join-Path $DevToolsRoot 'lib\home.ps1')
. (Join-Path $DevToolsRoot 'lib\projects.ps1')
. (Join-Path $DevToolsRoot 'lib\recent.ps1')
. (Join-Path $DevToolsRoot 'lib\project-info.ps1')
. (Join-Path $DevToolsRoot 'lib\favorites.ps1')
. (Join-Path $DevToolsRoot 'lib\project-settings.ps1')
. (Join-Path $DevToolsRoot 'lib\workflows.ps1')
. (Join-Path $DevToolsRoot 'lib\workspaces.ps1')
. (Join-Path $DevToolsRoot 'lib\publish.ps1')
. (Join-Path $DevToolsRoot 'lib\summary.ps1')
. (Join-Path $DevToolsRoot 'lib\plugins.ps1')
. (Join-Path $DevToolsRoot 'lib\repo-ui.ps1')
. (Join-Path $DevToolsRoot 'lib\test.ps1')
. (Join-Path $DevToolsRoot 'lib\self.ps1')

$script:BlankReads = 0

function Read-Host {
    <#
    .SYNOPSIS
        Asks for input. Stops DevTools when input has ended, so a menu can never repeat forever.
    .DESCRIPTION
        When DevTools runs from a script, every question after the last answer reads as
        blank. A few are allowed, so commands that only wait for Enter finish normally.
    #>
    param([Parameter(Position = 0)][string]$Prompt)

    $answer = if ($Prompt) { Microsoft.PowerShell.Utility\Read-Host -Prompt $Prompt } else { Microsoft.PowerShell.Utility\Read-Host }
    if ($answer -or -not [Console]::IsInputRedirected) { $script:BlankReads = 0; return $answer }

    $script:BlankReads++
    if ($script:BlankReads -gt 20) {
        Write-Host ''
        ShowWarning 'DevTools stopped because there was no more input.'
        exit 1
    }
    return ''
}

$commandName = $Command.ToLower()

$configSetup = Initialize-DevToolsConfig
$script:FirstRun = $configSetup.Created

try {
    $Config = if ($script:FirstRun) { Get-DefaultDevToolsConfig } else { Get-DevToolsConfig }
}
catch {
    if ($script:FirstRun) {
        ShowError 'config.example.json is damaged. Download DevTools again.'
        exit 1
    }
    else {
        ShowWarning 'Your settings file (config.json) could not be used.'
        ShowInfo $_.Exception.Message

        # The commands that explain or repair DevTools must work without it.
        if ($commandName -notin @('configure', 'doctor', 'help', 'self', 'test')) {
            ShowInfo 'Run: dev configure'
            exit 1
        }

        Write-Host ''
        $Config = Get-DevToolsRecoveryConfig
    }
}

if ($script:FirstRun -and $commandName -notin @('self', 'test')) {
    . (Join-Path $DevToolsRoot 'commands\configure.ps1')
    $Config = Set-ScriptConfig
    $script:FirstRun = $false
    $commandName = 'home'
}

$commandFile = Join-Path $DevToolsRoot "commands\$commandName.ps1"

if ($commandName -notmatch '^[a-z][a-z0-9-]*$' -or -not (Test-Path -LiteralPath $commandFile)) {
    # Plugins are only looked at when no built-in command has this name.
    $plugin = Get-InstalledPlugin -Name $commandName
    if ($plugin) { exit (Invoke-Plugin -Plugin $plugin -Arguments $script:DevToolsCommandArgs) }

    ShowError "Unknown command: $Command"
    ShowInfo 'Valid commands: home, menu, quick, open, recent, favorites, start, profile, info, summary, clone, sync, update, status, repos, publish, backup, inventory, deploy, workspace, configure, settings, doctor, plugins, self, test, help'
    exit 1
}

# Home, Menu, and Quick Actions lead to each other. Each one names the next
# screen and ends, so moving between them never nests one inside another.
$screen = $commandName
while ($screen -in @('home', 'menu', 'quick')) {
    $script:NextScreen = ''
    . (Join-Path $DevToolsRoot "commands\$screen.ps1")
    $screen = $script:NextScreen
}

if ($commandName -in @('home', 'menu', 'quick')) { exit $(if ($script:BlankReads -gt 20) { 1 } else { 0 }) }

$global:LASTEXITCODE = 0
. $commandFile

# "exit" in a command file ends only that file. These commands always end with
# one, so their result is passed on. Others may leave a code from a Git call.
$waits = $commandName -in @('open', 'info', 'clone', 'sync', 'update')
$reportsResult = $waits -or $commandName -in @('favorites', 'workspace', 'start', 'summary', 'plugins', 'profile', 'publish', 'backup', 'inventory', 'self', 'test', 'deploy')
$result = $LASTEXITCODE
if ($script:BlankReads -gt 20) { exit 1 }

if ($waits -or (-not $reportsResult -and $commandName -notin @('configure', 'settings', 'status', 'repos'))) {
    Wait-ForKey
}

if ($reportsResult) { exit $result }
