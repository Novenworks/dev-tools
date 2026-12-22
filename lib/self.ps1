function Get-DevToolsUserPath {
    <#
    .SYNOPSIS
        Reads the User PATH as it is written, with %VARIABLES% left in place.
    .DESCRIPTION
        The normal way to read it returns expanded values. Saving those back
        would replace entries such as %USERPROFILE%\bin with a fixed folder.
    #>
    return [string](Get-Item -LiteralPath 'HKCU:\Environment').GetValue('Path', '', 'DoNotExpandEnvironmentNames')
}

function Set-DevToolsUserPath {
    param([Parameter(Mandatory = $true)][AllowEmptyString()][string]$Value)

    $key = Get-Item -LiteralPath 'HKCU:\Environment'
    $kind = if ($key.GetValueNames() -contains 'Path') { $key.GetValueKind('Path') } else { 'ExpandString' }
    if ($Value -match '%') { $kind = 'ExpandString' }
    Set-ItemProperty -LiteralPath 'HKCU:\Environment' -Name 'Path' -Value $Value -Type $kind -ErrorAction Stop

    # Removing a variable that does not exist changes nothing, but tells Windows to reload PATH.
    [Environment]::SetEnvironmentVariable('DEVTOOLS_PATH_REFRESH', $null, 'User')
}

function Get-DevToolsLinkPath {
    <#
    .SYNOPSIS
        Returns where the dev command lives on macOS and Linux.
    #>
    return (Join-Path $HOME '.local/bin/dev')
}

function Get-DevToolsLinkTarget {
    param([Parameter(Mandatory = $true)][string]$Path)

    $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if (-not $item -or -not $item.LinkTarget) { return '' }
    return [System.IO.Path]::GetFullPath($item.LinkTarget, (Split-Path -Parent $Path))
}

function Get-DevToolsUserPathEntries {
    $userPath = Get-DevToolsUserPath

    if ([string]::IsNullOrWhiteSpace($userPath)) {
        return @()
    }

    return @(
        $userPath -split ';' |
            ForEach-Object { $_.Trim() } |
            Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    )
}

function ConvertTo-NormalizedDirectoryPath {
    param(
        [Parameter(Mandatory = $true)][string]$Path
    )

    try {
        $fullPath = [System.IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($Path))
        return $fullPath.TrimEnd('\', '/')
    }
    catch {
        return $Path.Trim().TrimEnd('\', '/')
    }
}

function Test-DevToolsRootInUserPath {
    param(
        [Parameter(Mandatory = $true)][string]$Root
    )

    if (-not (Test-DevToolsIsWindows)) {
        return (Get-DevToolsLinkTarget -Path (Get-DevToolsLinkPath)) -ceq (Join-Path $Root 'bin/dev')
    }

    $normalizedRoot = ConvertTo-NormalizedDirectoryPath -Path $Root

    foreach ($entry in Get-DevToolsUserPathEntries) {
        if ((ConvertTo-NormalizedDirectoryPath -Path $entry) -eq $normalizedRoot) {
            return $true
        }
    }

    return $false
}

function Get-DevToolsPathInstallState {
    param(
        [Parameter(Mandatory = $true)][string]$Root
    )

    return [pscustomobject]@{
        Root            = $Root
        DevCmdPath      = Join-Path $Root 'dev.cmd'
        DevCorePath     = Join-Path $Root 'dev-core.ps1'
        LegacyDevPs1Path = Join-Path $Root 'dev.ps1'
        InUserPath      = (Test-DevToolsRootInUserPath -Root $Root)
    }
}

function Get-DevToolsCommandResolution {
    $commands = @(Get-Command -Name 'dev' -CommandType Application -ErrorAction SilentlyContinue -All)

    return @(
        $commands |
            ForEach-Object {
                $source = $_.Source
                $commandRoot = Split-Path -Parent $source

                if (-not (Test-DevToolsIsWindows)) {
                    $target = Get-DevToolsLinkTarget -Path $source
                    if ($target) { $commandRoot = Split-Path -Parent (Split-Path -Parent $target) }
                }

                $commandRoot = ConvertTo-NormalizedDirectoryPath -Path $commandRoot
                $isDevTools = (Test-DevToolsInstallationRoot -Path $commandRoot)

                [pscustomobject]@{
                    Source     = $source
                    Root       = $commandRoot
                    IsDevTools = $isDevTools
                    Extension  = [System.IO.Path]::GetExtension($source).ToLower()
                }
            }
    )
}

function Get-DevToolsEarlierPathConflicts {
    param(
        [Parameter(Mandatory = $true)][string]$Root
    )

    $normalizedRoot = ConvertTo-NormalizedDirectoryPath -Path $Root
    $entries = @(
        $env:PATH -split [regex]::Escape([System.IO.Path]::PathSeparator) |
            ForEach-Object { $_.Trim() } |
            Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    )

    $devToolsIndex = -1
    for ($index = 0; $index -lt $entries.Count; $index++) {
        if ((ConvertTo-NormalizedDirectoryPath -Path $entries[$index]) -eq $normalizedRoot) {
            $devToolsIndex = $index
            break
        }
    }

    $conflicts = @()
    $commandNames = if (Test-DevToolsIsWindows) { @('dev.cmd', 'dev.ps1', 'dev.exe', 'dev.bat') } else { @('dev') }

    for ($index = 0; $index -lt $entries.Count; $index++) {
        if ($devToolsIndex -ge 0 -and $index -ge $devToolsIndex) {
            break
        }

        $entry = ConvertTo-NormalizedDirectoryPath -Path $entries[$index]

        foreach ($commandName in $commandNames) {
            $commandPath = Join-Path $entry $commandName

            # On macOS and Linux our own link is not a conflict.
            if ((Get-DevToolsPlatform) -ne 'windows' -and (Get-DevToolsLinkTarget -Path $commandPath) -ceq (Join-Path $normalizedRoot 'bin/dev')) { return @($conflicts) }

            if (Test-Path -LiteralPath $commandPath) {
                $conflicts += [pscustomobject]@{
                    PathEntry  = $entry
                    CommandPath = $commandPath
                    CommandName = $commandName
                    IsDevTools = (Test-DevToolsInstallationRoot -Path $entry)
                }
            }
        }
    }

    return @($conflicts)
}

function Test-DevToolsCommandResolvesSafely {
    param(
        [Parameter(Mandatory = $true)][string]$Root
    )

    $commands = @(Get-DevToolsCommandResolution)
    $normalizedRoot = ConvertTo-NormalizedDirectoryPath -Path $Root

    if ($commands.Count -eq 0) {
        return $false
    }

    $first = $commands[0]

    return $first.IsDevTools `
        -and ($first.Root -eq $normalizedRoot) `
        -and ($first.Extension -eq $(if (Test-DevToolsIsWindows) { '.cmd' } else { '' }))
}

function Test-DevToolsConflictingDevCommand {
    param(
        [Parameter(Mandatory = $true)][string]$Root
    )

    $normalizedRoot = ConvertTo-NormalizedDirectoryPath -Path $Root
    $conflicts = @()

    foreach ($command in Get-DevToolsCommandResolution) {
        if ($command.Root -eq $normalizedRoot) {
            continue
        }

        $conflicts += $command
    }

    return @($conflicts)
}

function Add-DevToolsRootToUserPath {
    param(
        [Parameter(Mandatory = $true)][string]$Root
    )

    $normalizedRoot = ConvertTo-NormalizedDirectoryPath -Path $Root

    if (Test-DevToolsRootInUserPath -Root $normalizedRoot) {
        return $false
    }

    if (-not (Test-DevToolsIsWindows)) {
        $link = Get-DevToolsLinkPath
        $launcher = Join-Path $normalizedRoot 'bin/dev'

        # A link to nowhere is a leftover. Anything else belongs to someone else.
        $existing = Get-Item -LiteralPath $link -Force -ErrorAction SilentlyContinue
        if ($existing) {
            $target = Get-DevToolsLinkTarget -Path $link
            $isOther = -not $target
            if ($target -and (Test-Path -LiteralPath $target)) {
                $isOther = -not (Test-DevToolsInstallationRoot -Path (Split-Path -Parent (Split-Path -Parent $target)))
            }
            if ($isOther) {
                throw "$link already exists and is not DevTools. Move it, then install again."
            }
            Remove-Item -LiteralPath $link -Force
        }

        Ensure-Directory -Path (Split-Path -Parent $link)
        & chmod +x $launcher
        $null = New-Item -ItemType SymbolicLink -Path $link -Target $launcher -ErrorAction Stop
        return $true
    }

    $entries = @(Get-DevToolsUserPathEntries)

    if ($entries.Count -eq 0) {
        $newPath = $normalizedRoot
    }
    else {
        $newPath = ($entries + $normalizedRoot) -join ';'
    }

    Set-DevToolsUserPath -Value $newPath
    return $true
}

function Remove-DevToolsRootFromUserPath {
    param(
        [Parameter(Mandatory = $true)][string]$Root
    )

    $normalizedRoot = ConvertTo-NormalizedDirectoryPath -Path $Root

    if (-not (Test-DevToolsIsWindows)) {
        if (-not (Test-DevToolsRootInUserPath -Root $normalizedRoot)) { return $false }
        Remove-Item -LiteralPath (Get-DevToolsLinkPath) -Force
        return $true
    }

    $entries = @(Get-DevToolsUserPathEntries)
    $remaining = @(
        $entries | Where-Object {
            (ConvertTo-NormalizedDirectoryPath -Path $_) -ne $normalizedRoot
        }
    )

    if ($remaining.Count -eq $entries.Count) {
        return $false
    }

    $newPath = if ($remaining.Count -eq 0) { '' } else { ($remaining -join ';') }
    Set-DevToolsUserPath -Value $newPath
    return $true
}

function Get-DevToolsLauncherName {
    if (Test-DevToolsIsWindows) { return 'dev.cmd' }
    return 'bin/dev'
}

function Test-DevToolsLauncherRuns {
    <#
    .SYNOPSIS
        Starts the installed launcher once and checks that it reports this version.
    #>
    param([Parameter(Mandatory = $true)][string]$Root)

    try {
        $output = & (Join-Path $Root (Get-DevToolsLauncherName)) self version 2>&1 | Out-String
        return ($LASTEXITCODE -eq 0 -and $output -match [regex]::Escape("v$((Get-Content -LiteralPath (Join-Path $Root 'VERSION') -Raw).Trim())"))
    }
    catch { return $false }
}

function Test-DevToolsInstallValidation {
    param(
        [Parameter(Mandatory = $true)][string]$Root,
        [switch]$RunLauncher
    )

    $files = @((Get-DevToolsLauncherName), 'dev-core.ps1', 'VERSION', 'config.example.json', 'commands/home.ps1', 'lib/utils.ps1')
    $checks = @(
        foreach ($file in $files) {
            [pscustomobject]@{ Label = "$file exists"; Passed = (Test-Path -LiteralPath (Join-Path $Root $file)) }
        }

        [pscustomobject]@{ Label = 'No dev.ps1 that could run instead'; Passed = -not (Test-Path -LiteralPath (Join-Path $Root 'dev.ps1')) }
        [pscustomobject]@{
            Label  = $(if (Test-DevToolsIsWindows) { 'User PATH contains DevTools' } else { "$(Get-DevToolsLinkPath) points to DevTools" })
            Passed = (Test-DevToolsRootInUserPath -Root $Root)
        }

        if ($RunLauncher) { [pscustomobject]@{ Label = 'The dev command starts'; Passed = (Test-DevToolsLauncherRuns -Root $Root) } }
    )

    return @($checks)
}

function Get-DevToolsInstallConflicts {
    <#
    .SYNOPSIS
        Lists other dev commands on PATH, each one once.
    #>
    param([Parameter(Mandatory = $true)][string]$Root)

    return @(
        @(Get-DevToolsEarlierPathConflicts -Root $Root | ForEach-Object { $_.CommandPath }) +
        @(Test-DevToolsConflictingDevCommand -Root $Root | ForEach-Object { $_.Source }) |
            Where-Object { $_ } | Sort-Object -Unique
    )
}

function Show-DevToolsShellPathHint {
    <#
    .SYNOPSIS
        On macOS and Linux, says how to add the link folder to PATH when it is missing.
    #>
    if (Test-DevToolsIsWindows) { return }

    $folder = Split-Path -Parent (Get-DevToolsLinkPath)
    if (($env:PATH -split ':') -contains $folder) { return }

    ShowWarning "$folder is not on your PATH yet."
    ShowInfo 'Add this line to your shell profile (~/.zshrc or ~/.bashrc):'
    Write-Host '  export PATH="$HOME/.local/bin:$PATH"' -ForegroundColor Cyan
    Write-Host ''
}

function Invoke-DevToolsInstallScript {
    param(
        [Parameter(Mandatory = $true)][string]$Root
    )

    Write-Host ''
    Write-Host 'Installing DevTools...' -ForegroundColor Cyan
    Write-Host ''

    $normalizedRoot = ConvertTo-NormalizedDirectoryPath -Path $Root

    $missing = @(Test-DevToolsInstallValidation -Root $normalizedRoot | Where-Object { $_.Label -match ' exists$' -and -not $_.Passed })
    if ($missing.Count -gt 0) {
        ShowError 'This DevTools folder is incomplete, so nothing was changed.'
        foreach ($check in $missing) { ShowInfo "Missing: $($check.Label -replace ' exists$', '')" }
        ShowInfo "Download it again: $(Get-DevToolsRepositoryUrl)/releases/latest"
        return 1
    }

    if (Test-DevToolsRootInUserPath -Root $normalizedRoot) {
        ShowSuccess 'DevTools is already installed for your user account.'
        ShowInfo "Location: $normalizedRoot"
        Write-Host ''
    }
    else {
        $conflicts = @(Get-DevToolsInstallConflicts -Root $normalizedRoot)

        if ($conflicts.Count -gt 0) {
            ShowWarning 'This computer already has another dev command:'
            foreach ($conflict in $conflicts) { ShowInfo $conflict }
            Write-Host ''
            ShowInfo 'DevTools will still be installed, but typing dev may start the other one.'
            ShowInfo 'After reopening your terminal, run dev self path to see which one wins.'
            Write-Host ''
        }

        try { $null = Add-DevToolsRootToUserPath -Root $normalizedRoot }
        catch {
            ShowError "DevTools could not be installed: $($_.Exception.Message)"
            return 1
        }

        ShowSuccess 'Added the dev command to your user account.'
        Write-Host ''
    }

    Write-Host 'Checking the installation' -ForegroundColor Cyan
    $failed = 0

    foreach ($check in (Test-DevToolsInstallValidation -Root $normalizedRoot -RunLauncher)) {
        if (-not $check.Passed) { $failed++ }
        $symbol = if ($check.Passed) { '*' } else { 'x' }
        $color = if ($check.Passed) { 'Green' } else { 'Yellow' }
        Write-Host "  $symbol $($check.Label)" -ForegroundColor $color
    }

    Write-Host ''

    if ($failed -gt 0) {
        ShowWarning "DevTools is not ready: $failed check(s) did not pass."
        ShowInfo "See docs/installation.md, or ask for help: $(Get-DevToolsRepositoryUrl)/issues"
        return 1
    }

    ShowSuccess 'DevTools is installed.'
    Write-Host ''
    Show-DevToolsShellPathHint
    Write-Host 'Close and reopen your terminal, then run:' -ForegroundColor DarkGray
    Write-Host '  dev' -ForegroundColor Cyan
    Write-Host ''
    return 0
}

function Invoke-DevToolsSelfInstall {
    $root = Get-DevToolsRoot

    if (-not $root) {
        ShowError 'Unable to determine the DevTools installation root.'
        return 1
    }

    if (-not (Test-DevToolsRootInUserPath -Root $root)) {
        $conflicts = @(Get-DevToolsInstallConflicts -Root (ConvertTo-NormalizedDirectoryPath -Path $root))

        if ($conflicts.Count -gt 0) {
            ShowWarning 'Another dev command is already on your PATH:'
            foreach ($conflict in $conflicts) { ShowInfo $conflict }
            Write-Host ''

            if (-not (Read-YesNo -Prompt 'Install DevTools anyway? Typing dev may start the other one.')) {
                ShowInfo 'Nothing was changed. Run dev self path for details.'
                return 1
            }
        }
    }

    return (Invoke-DevToolsInstallScript -Root $root)
}

function Invoke-DevToolsSelfUninstall {
    $root = Get-DevToolsRoot

    if (-not $root) {
        ShowError 'Unable to determine the DevTools installation root.'
        return 1
    }

    $removed = Remove-DevToolsRootFromUserPath -Root $root

    if (-not $removed) {
        ShowInfo 'DevTools is not currently on your user PATH.'
        ShowInfo "Location: $(ConvertTo-NormalizedDirectoryPath -Path $root)"
        return 0
    }

    Write-Host ''
    ShowSuccess 'DevTools was removed from your user PATH.'
    ShowInfo 'Close and reopen PowerShell for the change to take effect.'
    Write-Host ''
    return 0
}

function Invoke-DevToolsSelfPath {
    $root = Get-DevToolsRoot

    if (-not $root) {
        ShowError 'Unable to determine the DevTools installation root.'
        return 1
    }

    $state = Get-DevToolsPathInstallState -Root $root
    $commands = @(Get-DevToolsCommandResolution)
    $devCmdCommand = Get-Command -Name 'dev.cmd' -CommandType Application -ErrorAction SilentlyContinue |
        Select-Object -First 1
    $pathConflicts = @(Get-DevToolsEarlierPathConflicts -Root $root)
    $resolvesSafely = Test-DevToolsCommandResolvesSafely -Root $root

    ShowCommandScreen -Heading 'DevTools PATH' -Description @(
        'Installation and PATH details for this DevTools copy.'
        $(if (Test-DevToolsIsWindows) { 'Typing dev should start dev.cmd, which avoids execution policy errors.' } else { 'Typing dev should start the bin/dev launcher.' })
    )

    Write-Host 'DevTools Root' -ForegroundColor Cyan
    Write-Host "  $(ConvertTo-NormalizedDirectoryPath -Path $state.Root)" -ForegroundColor DarkGray
    Write-Host ''
    Write-Host $(if (Test-DevToolsIsWindows) { 'User PATH contains DevTools root' } else { "$(Get-DevToolsLinkPath) points to DevTools" }) -ForegroundColor Cyan
    Write-Host ("  {0}" -f $(if ($state.InUserPath) { 'Yes' } else { 'No' })) -ForegroundColor DarkGray
    Write-Host ''
    Write-Host 'Resolved dev command path' -ForegroundColor Cyan

    if ($commands.Count -eq 0) {
        Write-Host '  Not detected on PATH in this session.' -ForegroundColor DarkGray
        Write-Host '  Close and reopen PowerShell after installing.' -ForegroundColor DarkGray
    }
    else {
        foreach ($command in $commands) {
            $label = if ($command.IsDevTools) { 'DevTools' } else { 'Other' }
            Write-Host "  [$label] $($command.Source)" -ForegroundColor DarkGray
        }
    }

    if (Test-DevToolsIsWindows) {
        Write-Host ''
        Write-Host 'Resolved dev.cmd command path' -ForegroundColor Cyan

        if ($devCmdCommand -and $devCmdCommand.Source) {
            Write-Host "  $($devCmdCommand.Source)" -ForegroundColor DarkGray
        }
        else {
            Write-Host '  Not detected on PATH in this session.' -ForegroundColor DarkGray
        }
    }

    Write-Host ''
    Write-Host 'dev resolves safely' -ForegroundColor Cyan
    Write-Host ("  {0}" -f $(if ($resolvesSafely) { 'Yes' } else { 'No' })) -ForegroundColor DarkGray

    if (-not $resolvesSafely) {
        Write-Host "  Expected: $(Get-DevToolsLauncherName) in the DevTools root folder." -ForegroundColor DarkGray
    }

    if (Test-Path -LiteralPath $state.LegacyDevPs1Path) {
        Write-Host ''
        Write-Host 'Conflicting root dev.ps1' -ForegroundColor Cyan
        Write-Host "  Found: $($state.LegacyDevPs1Path)" -ForegroundColor DarkGray
        Write-Host '  Remove dev.ps1 from the DevTools root to avoid PowerShell preferring it over dev.cmd.' -ForegroundColor DarkGray
    }

    if ($pathConflicts.Count -gt 0) {
        Write-Host ''
        Write-Host 'Earlier PATH conflicts' -ForegroundColor Cyan

        foreach ($conflict in $pathConflicts) {
            Write-Host "  $($conflict.CommandPath)" -ForegroundColor DarkGray
        }
    }

    Write-Host ''
    return 0
}

function Invoke-DevToolsSelfTest {
    return Invoke-DevToolsTestSuite
}

function Invoke-DevToolsSelfVersion {
    $root = Get-DevToolsRoot

    ShowCommandScreen -Heading (Get-ProductName) -Description @(
        'Version information for this DevTools installation.'
    )

    Write-Host 'Version' -ForegroundColor Cyan
    Write-Host "  v$(Get-DevToolsVersion)" -ForegroundColor DarkGray
    Write-Host ''
    Write-Host 'Repository' -ForegroundColor Cyan
    Write-Host "  $(Get-DevToolsRepositoryUrl)" -ForegroundColor DarkGray

    if ($root) {
        Write-Host ''
        Write-Host 'Installation Path' -ForegroundColor Cyan
        Write-Host "  $(ConvertTo-NormalizedDirectoryPath -Path $root)" -ForegroundColor DarkGray
    }

    Write-Host ''
    return 0
}

function Invoke-DevToolsGitCommand {
    param(
        [Parameter(Mandatory = $true)][string]$Root,
        [Parameter(Mandatory = $true)][string[]]$GitArgs
    )

    if (-not (Test-CommandExists 'git')) {
        return [pscustomobject]@{
            ExitCode = 1
            Output   = ''
        }
    }

    Push-Location $Root
    try {
        $output = & git @GitArgs 2>$null
        return [pscustomobject]@{
            ExitCode = $LASTEXITCODE
            Output   = ($output | Out-String).Trim()
        }
    }
    catch {
        return [pscustomobject]@{
            ExitCode = 1
            Output   = ''
        }
    }
    finally {
        Pop-Location
    }
}

function Get-DevToolsSelfGitDetails {
    param(
        [Parameter(Mandatory = $true)][string]$Root
    )

    if (-not (Test-Path (Join-Path $Root '.git'))) {
        return [pscustomobject]@{
            IsRepo     = $false
            Remote     = 'Unknown'
            Branch     = 'Unknown'
            LastCommit = 'Unknown'
            TreeStatus = 'Unknown'
        }
    }

    $remote = 'Unknown'
    $branch = 'Unknown'
    $lastCommit = 'Unknown'
    $treeStatus = 'Unknown'

    $remoteResult = Invoke-DevToolsGitCommand -Root $Root -GitArgs @('remote', 'get-url', 'origin')
    if ($remoteResult.ExitCode -eq 0 -and -not [string]::IsNullOrWhiteSpace($remoteResult.Output)) {
        $remote = Get-SanitizedRemoteUrl -Url $remoteResult.Output
    }

    $branchResult = Invoke-DevToolsGitCommand -Root $Root -GitArgs @('branch', '--show-current')
    if ($branchResult.ExitCode -eq 0 -and -not [string]::IsNullOrWhiteSpace($branchResult.Output)) {
        $branch = $branchResult.Output
    }

    $commitResult = Invoke-DevToolsGitCommand -Root $Root -GitArgs @('log', '-1', '--format=%h %s (%cr)')
    if ($commitResult.ExitCode -eq 0 -and -not [string]::IsNullOrWhiteSpace($commitResult.Output)) {
        $lastCommit = $commitResult.Output
    }

    $statusResult = Invoke-DevToolsGitCommand -Root $Root -GitArgs @('status', '--porcelain')
    if ($statusResult.ExitCode -eq 0) {
        if ([string]::IsNullOrWhiteSpace($statusResult.Output)) {
            $treeStatus = 'Clean'
        }
        else {
            $treeStatus = 'Modified'
        }
    }

    return [pscustomobject]@{
        IsRepo     = $true
        Remote     = $remote
        Branch     = $branch
        LastCommit = $lastCommit
        TreeStatus = $treeStatus
    }
}

function Invoke-DevToolsSelfInfo {
    $root = Get-DevToolsRoot
    $configPath = if (Get-Command Get-DevToolsConfigPath -ErrorAction SilentlyContinue) {
        Get-DevToolsConfigPath
    }
    elseif ($root) {
        Join-Path $root 'config.json'
    }
    else {
        'Unknown'
    }

    $gitDetails = if ($root) {
        Get-DevToolsSelfGitDetails -Root $root
    }
    else {
        $null
    }

    ShowCommandScreen -Heading 'DevTools Self Info' -Description @(
        'Installation details for this DevTools copy.'
    )

    Write-Host 'Installation Path' -ForegroundColor Cyan
    Write-Host "  $(if ($root) { ConvertTo-NormalizedDirectoryPath -Path $root } else { 'Unknown' })" -ForegroundColor DarkGray
    Write-Host ''
    Write-Host 'Config Path' -ForegroundColor Cyan
    Write-Host "  $configPath" -ForegroundColor DarkGray
    Write-Host ''
    Write-Host 'Version' -ForegroundColor Cyan
    Write-Host "  v$(Get-DevToolsVersion)" -ForegroundColor DarkGray
    Write-Host ''
    Write-Host 'Git Remote' -ForegroundColor Cyan
    Write-Host "  $(if ($gitDetails) { $gitDetails.Remote } else { 'Unknown' })" -ForegroundColor DarkGray
    Write-Host ''
    Write-Host 'Current Branch' -ForegroundColor Cyan
    Write-Host "  $(if ($gitDetails) { $gitDetails.Branch } else { 'Unknown' })" -ForegroundColor DarkGray
    Write-Host ''
    Write-Host 'Last Commit' -ForegroundColor Cyan
    Write-Host "  $(if ($gitDetails) { $gitDetails.LastCommit } else { 'Unknown' })" -ForegroundColor DarkGray
    Write-Host ''
    Write-Host 'Working Tree Status' -ForegroundColor Cyan
    Write-Host "  $(if ($gitDetails) { $gitDetails.TreeStatus } else { 'Unknown' })" -ForegroundColor DarkGray
    Write-Host ''
    return 0
}

function Invoke-DevToolsSelfDoctor {
    $root = Get-DevToolsRoot

    ShowCommandScreen -Heading 'DevTools Self Doctor' -Description @(
        'Checks this DevTools installation itself.'
        'This is different from dev doctor, which checks your development environment.'
    )

    $checks = @(
        [pscustomobject]@{ Label = 'DevTools root found'; Passed = [bool]$root }
        [pscustomobject]@{ Label = "$(Get-DevToolsLauncherName) exists"; Passed = [bool]($root -and (Test-Path (Join-Path $root (Get-DevToolsLauncherName)))) }
        [pscustomobject]@{ Label = 'dev-core.ps1 exists'; Passed = [bool]($root -and (Test-Path (Join-Path $root 'dev-core.ps1'))) }
        [pscustomobject]@{ Label = 'dev.ps1 absent (avoids PATH conflict)'; Passed = [bool]($root -and -not (Test-Path (Join-Path $root 'dev.ps1'))) }
        [pscustomobject]@{ Label = 'VERSION exists'; Passed = [bool]($root -and (Test-Path (Join-Path $root 'VERSION'))) }
        [pscustomobject]@{ Label = 'config.example.json exists'; Passed = [bool]($root -and (Test-Path (Join-Path $root 'config.example.json'))) }
        [pscustomobject]@{ Label = 'tests/Test-DevTools.ps1 exists'; Passed = [bool]($root -and (Test-Path (Join-Path $root 'tests\Test-DevTools.ps1'))) }
    )

    foreach ($check in $checks) {
        $symbol = if ($check.Passed) { '*' } else { 'x' }
        $color = if ($check.Passed) { 'Green' } else { 'Yellow' }
        Write-Host "  $symbol $($check.Label)" -ForegroundColor $color
    }

    if ($root) {
        $gitDetails = Get-DevToolsSelfGitDetails -Root $root
        $gitRepoSymbol = if ($gitDetails.IsRepo) { '*' } else { 'o' }
        $remoteSymbol = if ($gitDetails.Remote -ne 'Unknown') { '*' } else { 'o' }

        Write-Host "  $gitRepoSymbol Git repository detected" -ForegroundColor $(if ($gitDetails.IsRepo) { 'Green' } else { 'DarkGray' })
        Write-Host "  $remoteSymbol GitHub remote configured" -ForegroundColor $(if ($gitDetails.Remote -ne 'Unknown') { 'Green' } else { 'DarkGray' })

        if ($gitDetails.IsRepo) {
            ShowInfo "Branch: $($gitDetails.Branch)"
            ShowInfo "Working tree: $($gitDetails.TreeStatus)"
        }
    }

    Write-Host ''
    return 0
}

function Get-LatestDevToolsRelease {
    <#
    .SYNOPSIS
        Returns the version number of the latest GitHub release, or '' when it cannot be read.
    #>
    if (-not (Test-CommandExists 'gh')) { return '' }
    $tag = "$(gh api repos/Novenworks/dev-tools/releases/latest --jq .tag_name 2>$null)".Trim()
    if ($LASTEXITCODE -ne 0 -or $tag -notmatch '^v?(\d+\.\d+\.\d+)$') { return '' }
    return $Matches[1]
}

function Show-DevToolsVersionPair {
    param([Parameter(Mandatory = $true)][string]$Current, [AllowEmptyString()][string]$Latest = '')
    ShowInfo "Installed: v$Current"
    ShowInfo "Latest:    $(if ($Latest) { "v$Latest" } else { 'could not be checked' })"
    Write-Host ''
}

function Invoke-DevToolsPackageUpdate {
    <#
    .SYNOPSIS
        Handles copies installed from the release zip, which have no Git history to update.
    #>
    param([Parameter(Mandatory = $true)][string]$Root)

    $current = Get-DevToolsVersion
    $latest = Get-LatestDevToolsRelease
    Show-DevToolsVersionPair -Current $current -Latest $latest
    $page = "$(Get-DevToolsRepositoryUrl)/releases/latest"

    if ($latest -and [version]$latest -le [version]$current) { ShowSuccess 'DevTools is up to date.'; return 0 }
    if (-not $latest) { ShowInfo "See if there is a newer version: $page"; return 1 }

    ShowInfo 'This copy came from a download, so it is updated the same way:'
    ShowInfo "1. Download the zip from $page"
    ShowInfo "2. Extract it over $Root"
    ShowInfo 'Your settings, favorites, and plugins are not in the zip, so they stay.'
    return 0
}

function Invoke-DevToolsSelfUpdate {
    param([switch]$Yes, [switch]$CheckOnly)

    $root = Get-DevToolsRoot

    if (-not $root) {
        ShowError 'Unable to determine the DevTools installation root.'
        return 1
    }

    if (-not (Test-Path (Join-Path $root '.git'))) { return (Invoke-DevToolsPackageUpdate -Root $root) }

    if (-not (Test-CommandExists 'git')) {
        ShowError 'Git is required to update DevTools.'
        return 1
    }

    ShowInfo 'Checking for updates...'
    $fetch = Invoke-DevToolsGit -RepoPath $root -GitArgs @('fetch', '--quiet')
    $counts = Invoke-DevToolsGit -RepoPath $root -GitArgs @('rev-list', '--left-right', '--count', 'HEAD...@{upstream}')

    if (-not $fetch.Success -or -not $counts.Success) {
        ShowError 'DevTools could not check for updates. Nothing was changed.'
        $output = if ($fetch.Success) { $counts.Output } else { $fetch.Output }
        foreach ($line in @(Get-GitErrorLines -Output $output)) { ShowInfo $line }
        return 1
    }

    $current = (Get-Content -LiteralPath (Join-Path $root 'VERSION') -Raw -ErrorAction SilentlyContinue)
    $current = if ($current) { $current.Trim() } else { 'unknown' }
    $latestFile = Invoke-DevToolsGit -RepoPath $root -GitArgs @('show', '@{upstream}:VERSION')
    $latest = if ($latestFile.Success) { $latestFile.Output.Trim() } else { '' }
    $ahead, $behind = @($counts.Output -split '\s+' | ForEach-Object { [int]$_ })
    Show-DevToolsVersionPair -Current $current -Latest $latest

    if ($behind -eq 0) { ShowSuccess 'DevTools is up to date.'; return 0 }

    if ($ahead -gt 0) {
        ShowWarning "This copy has $ahead commit(s) of its own, so it cannot be updated safely. Nothing was changed."
        ShowInfo "Its folder: $root"
        return 1
    }

    ShowInfo "$behind new change(s):"
    foreach ($line in @((Invoke-DevToolsGit -RepoPath $root -GitArgs @('log', '-6', '--no-merges', '--format=%s', 'HEAD..@{upstream}')).Lines)) { ShowInfo "  - $line" }
    Write-Host ''

    if ($CheckOnly) { ShowInfo 'Install it with: dev self update'; return 0 }

    $status = Invoke-DevToolsGit -RepoPath $root -GitArgs @('status', '--porcelain')
    if (-not $status.Success -or $status.Output) {
        ShowWarning 'DevTools has local changes, so it was not updated.'
        ShowInfo "Commit or remove them first: $root"
        return 1
    }

    if (-not $Yes -and -not (Read-YesNo -Prompt 'Update now?' -Default $true)) { ShowInfo 'Not updated.'; return 0 }

    $previous = (Invoke-DevToolsGit -RepoPath $root -GitArgs @('rev-parse', '--short', 'HEAD')).Output
    # Fast-forward only, so an update can never create a merge in this folder.
    $merge = Invoke-DevToolsGit -RepoPath $root -GitArgs @('merge', '--ff-only', '@{upstream}')

    if (-not $merge.Success) {
        ShowError 'DevTools update failed. Nothing was changed.'
        foreach ($line in @(Get-GitErrorLines -Output $merge.Output)) { ShowInfo $line }
        return 1
    }

    ShowSuccess "DevTools is updated$(if ($latest) { " to v$latest" })."
    ShowInfo 'If something is wrong, go back to the version you had with:'
    Write-Host "  git -C `"$root`" reset --keep $previous" -ForegroundColor Cyan
    Write-Host ''
    return 0
}

function Show-DevToolsSelfMenuOptions {
    Write-Host '  1  Test DevTools'
    Write-Host '  2  Update DevTools'
    Write-Host '  3  Version'
    Write-Host '  4  Doctor'
    Write-Host '  5  Info'
    Write-Host '  6  Back'
    Write-Host ''
    Write-Host 'Type a number and press Enter.' -ForegroundColor DarkGray
    Write-Host ''
}

function Invoke-DevToolsSelfMenu {
    while ($true) {
        ShowCommandScreen -Heading 'DevTools Self' -Description @(
            'Manage, inspect, and safely update this DevTools installation.'
        )

        Show-DevToolsSelfMenuOptions
        $choice = Read-Host 'Choose an option'

        switch ($choice) {
            '1' {
                Invoke-DevToolsSelfTest | Out-Null
                Wait-ForKey -Message 'Press Enter to continue'
            }
            '2' {
                Invoke-DevToolsSelfUpdate | Out-Null
                Wait-ForKey -Message 'Press Enter to continue'
            }
            '3' {
                Invoke-DevToolsSelfVersion | Out-Null
                Wait-ForKey -Message 'Press Enter to continue'
            }
            '4' {
                Invoke-DevToolsSelfDoctor | Out-Null
                Wait-ForKey -Message 'Press Enter to continue'
            }
            '5' {
                Invoke-DevToolsSelfInfo | Out-Null
                Wait-ForKey -Message 'Press Enter to continue'
            }
            '6' { return }
            default {
                ShowWarning 'Please choose a number from the menu.'
                Wait-ForKey -Message 'Press Enter to try again'
            }
        }
    }
}
