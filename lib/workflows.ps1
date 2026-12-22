# Launch workflows - "dev start" opens everything a project needs.

function ConvertTo-WorkflowSteps {
    <#
    .SYNOPSIS
        Checks a list of steps. Returns the valid ones and what is wrong with the rest. Pure function.
    #>
    param([AllowEmptyCollection()][array]$Steps = @())

    $valid = @()
    $problems = @()

    foreach ($step in $Steps) {
        $text = if ($step -is [string]) { $step.Trim() } else { '' }

        if ($text -in @('editor', 'folder', 'dev', 'docs', 'github')) { $valid += $text.ToLower() }
        elseif ($text -match '^https?://[^\s\x00-\x1F]+$') { $valid += $text }
        elseif ($text -match '^run:\s*[^\x00-\x1F\x7F]+$') { $valid += "run: $(($text -replace '^run:\s*', '').Trim())" }
        else { $problems += "Unknown start step: `"$(($text -replace '[\x00-\x1F\x7F]', ' '))`"" }
    }

    return [pscustomobject]@{ Steps = $valid; Problems = $problems }
}

function Get-PackageScriptRuns {
    <#
    .SYNOPSIS
        Lists what a command really runs through the scripts in package.json, or returns ''.
    .DESCRIPTION
        Follows scripts that start other scripts, and the pre and post scripts around them.
    #>
    param([Parameter(Mandatory = $true)][string]$ProjectPath, [Parameter(Mandatory = $true)][string]$Command)

    $packagePath = Join-Path $ProjectPath 'package.json'
    if (-not (Test-Path -LiteralPath $packagePath -PathType Leaf)) { return '' }
    try { $scripts = (Get-Content -LiteralPath $packagePath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop).scripts }
    catch { return '' }
    if ($scripts -isnot [System.Management.Automation.PSCustomObject]) { return '' }

    $names = @($scripts.PSObject.Properties | Where-Object { $_.Value -is [string] -and $_.Value } | ForEach-Object { $_.Name })
    $seen = @()
    $runs = @()
    $queue = @($Command)

    while ($queue.Count -gt 0) {
        $text = $queue[0]
        $queue = @($queue | Select-Object -Skip 1)
        if ($text -notmatch '\b(npm|pnpm|yarn|bun|npm-run-all|run-s|run-p)\b') { continue }

        foreach ($name in $names) {
            if ($seen -ccontains $name -or $text -cnotmatch "(?<![\w:./-])$([regex]::Escape($name))(?![\w:./-])") { continue }
            $seen += $name
            $parts = @(@("pre$name", $name, "post$name") | Where-Object { $names -ccontains $_ } | ForEach-Object { $scripts.$_ })
            $runs += $parts -join ' && '
            $queue += $parts
        }
    }

    return (($runs -join '; ') -replace '[\x00-\x1F\x7F]', ' ')
}

function New-ProjectCommandDefinition {
    param([Parameter(Mandatory = $true)][string]$ProjectPath, [Parameter(Mandatory = $true)][string]$Command, [Parameter(Mandatory = $true)][string]$Source)

    $runs = Get-PackageScriptRuns -ProjectPath $ProjectPath -Command $Command
    return [pscustomobject]@{ Command = $Command; Source = $Source; Runs = $runs; Fingerprint = "$Command`n$runs" }
}

function Get-DevServerCommand {
    <#
    .SYNOPSIS
        Finds the command that starts a project's dev server, or returns $null.
    .DESCRIPTION
        Fingerprint includes what the command really runs. A package.json script
        that changes later needs approval again, even though "npm run dev" did not change.
    #>
    param([Parameter(Mandatory = $true)][string]$ProjectPath, $Settings)

    if (-not $Settings) { $Settings = Get-ProjectSettings -ProjectPath $ProjectPath }

    if ($Settings.dev) {
        return New-ProjectCommandDefinition -ProjectPath $ProjectPath -Command $Settings.dev -Source $Settings.Sources['dev']
    }

    $packagePath = Join-Path $ProjectPath 'package.json'

    if (Test-Path -LiteralPath $packagePath -PathType Leaf) {
        try { $package = Get-Content -LiteralPath $packagePath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop }
        catch { $package = $null }

        $manager = 'npm'
        foreach ($lock in @(@('pnpm-lock.yaml', 'pnpm'), @('yarn.lock', 'yarn'), @('bun.lock', 'bun'), @('bun.lockb', 'bun'))) {
            if (Test-Path -LiteralPath (Join-Path $ProjectPath $lock[0])) { $manager = $lock[1]; break }
        }

        foreach ($name in @('dev', 'start', 'serve')) {
            $script = if ($package) { $package.scripts.$name } else { $null }
            if ($script -isnot [string] -or -not $script) { continue }

            return New-ProjectCommandDefinition -ProjectPath $ProjectPath -Command "$manager run $name" -Source 'package.json'
        }
    }

    if (Test-Path -LiteralPath (Join-Path $ProjectPath 'manage.py') -PathType Leaf) {
        return New-ProjectCommandDefinition -ProjectPath $ProjectPath -Command 'python manage.py runserver' -Source 'manage.py'
    }

    return $null
}

function Test-ProjectCommandApproved {
    param([Parameter(Mandatory = $true)][string]$ProjectPath, [Parameter(Mandatory = $true)][string]$Fingerprint)

    $hash = Get-TextHash -Text $Fingerprint
    return @(Read-LocalData -Name 'approved-commands' | Where-Object { (Test-SamePath $_.Path $ProjectPath) -and $_.Hash -eq $hash }).Count -gt 0
}

function Confirm-ProjectCommand {
    <#
    .SYNOPSIS
        Shows a project's command and asks before it runs for the first time.
    .DESCRIPTION
        The answer is remembered for this exact command in this exact folder.
    #>
    param(
        [Parameter(Mandatory = $true)]$Project,
        [Parameter(Mandatory = $true)]$Definition
    )

    if (Test-ProjectCommandApproved -ProjectPath $Project.FullName -Fingerprint $Definition.Fingerprint) { return $true }

    Write-Host ''
    ShowWarning "$($Project.Name) wants to run a command on this computer:"
    Write-Host "  $($Definition.Command)" -ForegroundColor Cyan
    if ($Definition.Runs) { ShowInfo "which runs: $($Definition.Runs)" }
    ShowInfo "It comes from $($Definition.Source). Only continue if you trust this project."
    Write-Host ''

    if (-not (Read-YesNo -Prompt 'Run it, and remember this answer?')) {
        ShowInfo 'Not run.'
        return $false
    }

    $items = @(Read-LocalData -Name 'approved-commands') + [pscustomobject]@{
        Path = $Project.FullName
        Hash = (Get-TextHash -Text $Definition.Fingerprint)
    }
    Save-LocalData -Name 'approved-commands' -Items $items
    return $true
}

function Resolve-ProjectDocs {
    <#
    .SYNOPSIS
        Returns a web address or a document inside the project, or '' when it is not safe to open.
    #>
    param([Parameter(Mandatory = $true)][string]$ProjectPath, [Parameter(Mandatory = $true)][string]$Docs)

    if ($Docs -match '^https?://\S+$') { return $Docs }

    # Only documents: opening another file type could run it.
    if ($Docs -notmatch '\.(md|markdown|txt|html?|pdf)$' -or $Docs -match ':') { return '' }

    $root = [System.IO.Path]::GetFullPath($ProjectPath).TrimEnd('\', '/') + [System.IO.Path]::DirectorySeparatorChar
    $full = [System.IO.Path]::GetFullPath((Join-Path $ProjectPath $Docs))
    if (-not $full.StartsWith($root, [System.StringComparison]::Ordinal) -or -not (Test-Path -LiteralPath $full -PathType Leaf)) { return '' }
    return $full
}

function Get-ProjectWorkflow {
    <#
    .SYNOPSIS
        Returns the steps for a named workflow, or for the default one, or $null when the name is unknown.
    #>
    param([Parameter(Mandatory = $true)][string]$ProjectPath, [Parameter(Mandatory = $true)]$Settings, [string]$Name = '')

    if ($Name -and $Name -ne 'start') {
        if (-not $Settings.workflows.Contains($Name.ToLower())) { return $null }
        return ,@($Settings.workflows[$Name.ToLower()])
    }

    if (@($Settings.start).Count -gt 0) { return ,@($Settings.start) }

    $steps = @('editor')
    if (Get-DevServerCommand -ProjectPath $ProjectPath -Settings $Settings) { $steps += 'dev' }
    if ($Settings.docs) { $steps += 'docs' }
    return ,$steps
}

function Invoke-DevServerStep {
    param([Parameter(Mandatory = $true)]$Project, $Settings)

    $definition = Get-DevServerCommand -ProjectPath $Project.FullName -Settings $Settings

    if (-not $definition) {
        ShowWarning 'No dev server was found for this project.'
        ShowInfo "Set one with: dev profile $($Project.Name)"
        return $false
    }

    if (-not (Confirm-ProjectCommand -Project $Project -Definition $definition)) { return $false }

    if ($definition.Source -eq 'package.json' -and -not (Test-Path -LiteralPath (Join-Path $Project.FullName 'node_modules'))) {
        ShowInfo "Packages are not installed here yet. If it fails, run: $(($definition.Command -split ' ')[0]) install"
    }

    if (Start-ShellCommandInWindow -Command $definition.Command -WorkingDirectory $Project.FullName) {
        ShowSuccess "Dev server starting in a new window: $($definition.Command)"
        return $true
    }

    ShowInfo "Starting the dev server here: $($definition.Command)"
    ShowInfo 'Press Ctrl+C to stop it.'
    $exitCode = Invoke-ShellCommandHere -Command $definition.Command -WorkingDirectory $Project.FullName
    return ($exitCode -eq 0)
}

function Invoke-ProjectWorkflow {
    <#
    .SYNOPSIS
        Runs a project's start steps. Returns 0 when every step worked.
    #>
    param([Parameter(Mandatory = $true)]$Project, [string]$Name = '')

    $settings = Get-ProjectSettings -ProjectPath $Project.FullName
    foreach ($problem in $settings.Problems) { ShowWarning ".devtools.json: $problem" }

    $steps = Get-ProjectWorkflow -ProjectPath $Project.FullName -Settings $settings -Name $Name

    if ($null -eq $steps) {
        ShowWarning "$($Project.Name) has no workflow named `"$Name`"."
        if ($settings.workflows.Count -gt 0) { ShowInfo "Available: $(@($settings.workflows.Keys) -join ', ')" }
        return 1
    }

    if (@($steps).Count -eq 0) {
        ShowWarning 'There is nothing to start: none of its steps are valid.'
        return 1
    }

    # A dev server without its own window blocks this one, so it always goes last.
    $ordered = @($steps | Where-Object { $_ -ne 'dev' }) + @($steps | Where-Object { $_ -eq 'dev' } | Select-Object -First 1)
    $failures = 0

    for ($i = 0; $i -lt $ordered.Count; $i++) {
        $step = $ordered[$i]
        Write-Host ''
        Write-Host "[$($i + 1)/$($ordered.Count)] $step" -ForegroundColor Cyan
        $worked = $true

        if ($step -eq 'editor') { $worked = Open-ProjectWithEditor -Project $Project -Quiet }
        elseif ($step -eq 'folder') { $worked = Open-ExternalTarget -Target $Project.FullName }
        elseif ($step -eq 'dev') { $worked = Invoke-DevServerStep -Project $Project -Settings $settings }
        elseif ($step -eq 'docs') {
            $target = if ($settings.docs) { Resolve-ProjectDocs -ProjectPath $Project.FullName -Docs $settings.docs } else { '' }
            if ($target) { $worked = Open-ExternalTarget -Target $target }
            else { ShowWarning 'The docs setting must be a web address or a document inside the project.'; $worked = $false }
        }
        elseif ($step -eq 'github') {
            $url = (Get-ProjectGitMetadata -ProjectPath $Project.FullName).GitHubUrl
            if ($url) { $worked = Open-ExternalTarget -Target $url }
            else { ShowWarning 'This project has no GitHub address.'; $worked = $false }
        }
        elseif ($step -match '^https?://') { $worked = Open-ExternalTarget -Target $step }
        elseif ($step -match '^run: (.+)$') {
            $command = $Matches[1]
            $definition = New-ProjectCommandDefinition -ProjectPath $Project.FullName -Command $command -Source 'its start steps'
            $worked = (Confirm-ProjectCommand -Project $Project -Definition $definition) -and
                ((Invoke-ShellCommandHere -Command $command -WorkingDirectory $Project.FullName) -eq 0)

            if (-not $worked) {
                ShowWarning 'This step did not finish, so the remaining steps were skipped.'
                return 1
            }
        }

        if (-not $worked) { $failures++ }
    }

    Write-Host ''
    if ($failures -eq 0) { ShowSuccess "$($Project.Name) is ready."; return 0 }
    ShowWarning "$failures step(s) did not finish. See above."
    return 1
}

function Invoke-StartCommand {
    param([AllowEmptyCollection()][string[]]$Arguments = @())

    $workflow = ''
    $words = @()

    for ($i = 0; $i -lt $Arguments.Count; $i++) {
        if ($Arguments[$i] -eq '--workflow') {
            $i++
            $workflow = if ($i -lt $Arguments.Count) { $Arguments[$i] } else { '' }
            if (-not $workflow) { ShowInfo 'Usage: dev start [project] [--workflow <name>]'; return 1 }
        }
        else { $words += $Arguments[$i] }
    }

    $query = ($words -join ' ').Trim()
    if ($query) { $project = Resolve-SingleProject -Query $query }
    else {
        $project = Select-Project -Heading 'Start a Project' -Description @(
            'Opens the editor, starts the dev server, and opens the docs.'
            'Search by project name, or press Enter to list all projects.'
        )
    }

    if (-not $project) { return 1 }
    return (Invoke-ProjectWorkflow -Project $project -Name $workflow)
}
