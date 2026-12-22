# Platform helpers - the only place that knows which operating system this is.
#
# Windows is the main platform. macOS and Linux need PowerShell 7.

function Get-DevToolsPlatform {
    <#
    .SYNOPSIS
        Returns 'windows', 'macos', or 'linux'.
    #>
    # Windows PowerShell 5.1 has no $IsWindows, and it only runs on Windows.
    if ($PSVersionTable.PSVersion.Major -lt 6 -or $IsWindows) { return 'windows' }
    if ($IsMacOS) { return 'macos' }
    return 'linux'
}

function Test-DevToolsIsWindows {
    return (Get-DevToolsPlatform) -eq 'windows'
}

function Get-FileManagerName {
    switch (Get-DevToolsPlatform) {
        'windows' { return 'Explorer' }
        'macos' { return 'Finder' }
        default { return 'the file manager' }
    }
}

function Get-DefaultWorkspacePath {
    if (Test-DevToolsIsWindows) { return 'C:\Projects' }
    return (Join-Path $HOME 'Projects')
}

function Get-ExternalOpenCommand {
    <#
    .SYNOPSIS
        Returns the command that opens a folder, file, or link outside the terminal.
    .DESCRIPTION
        Returns $null when this computer has none, for example a server without a desktop.
    #>
    switch (Get-DevToolsPlatform) {
        'windows' { return 'explorer' }
        'macos' { return 'open' }
        default {
            if (Test-CommandExists 'xdg-open') { return 'xdg-open' }
            return $null
        }
    }
}

function Open-ExternalTarget {
    <#
    .SYNOPSIS
        Opens a folder, a document, or a web address with the system default app.
    .DESCRIPTION
        Returns false, and prints the location, when nothing here can open it.
    #>
    param([Parameter(Mandatory = $true)][string]$Target)

    $command = Get-ExternalOpenCommand

    if (-not $command) {
        ShowInfo "Open this yourself: $Target"
        return $false
    }

    try {
        # Explorer opens folders. Links and documents go to their default app.
        if ($command -eq 'explorer' -and -not (Test-Path -LiteralPath $Target -PathType Container)) {
            Start-Process $Target -ErrorAction Stop
        }
        else {
            $null = & $command $Target 2>&1
        }

        return $true
    }
    catch {
        ShowWarning 'It could not be opened automatically.'
        ShowInfo "Open this yourself: $Target"
        return $false
    }
}

function Get-PackageInstallCommand {
    <#
    .SYNOPSIS
        Returns the command that installs a tool here, or '' when there is no safe automatic way.
    #>
    param([Parameter(Mandatory = $true)][ValidateSet('gh', 'node')][string]$Tool)

    switch (Get-DevToolsPlatform) {
        'windows' {
            if (-not (Test-CommandExists 'winget')) { return '' }
            $package = @{ gh = 'GitHub.cli'; node = 'OpenJS.NodeJS.LTS' }[$Tool]
            return "winget install $package -e --accept-source-agreements --accept-package-agreements"
        }
        'macos' {
            if (-not (Test-CommandExists 'brew')) { return '' }
            return "brew install $Tool"
        }
        default { return '' }
    }
}

function Get-ToolDownloadUrl {
    param([Parameter(Mandatory = $true)][ValidateSet('git', 'gh', 'node')][string]$Tool)

    return @{
        git  = 'https://git-scm.com/downloads'
        gh   = 'https://cli.github.com'
        node = 'https://nodejs.org/en/download'
    }[$Tool]
}

function Invoke-ShellCommandHere {
    <#
    .SYNOPSIS
        Runs one command line in this window, inside a folder, and returns its exit code.
    .DESCRIPTION
        Callers must have shown the command and received approval first.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Command,
        [Parameter(Mandatory = $true)][string]$WorkingDirectory
    )

    if (Test-DevToolsIsWindows) {
        $process = Start-Process -FilePath $env:ComSpec -ArgumentList "/d /s /c `"$Command`"" -WorkingDirectory $WorkingDirectory -NoNewWindow -Wait -PassThru
        return $process.ExitCode
    }

    Push-Location -LiteralPath $WorkingDirectory
    try {
        & sh -c $Command | Out-Host
        return $LASTEXITCODE
    }
    finally { Pop-Location }
}

function Get-TerminalLaunch {
    <#
    .SYNOPSIS
        Describes how to run a command in a new terminal window, or returns $null.
    .DESCRIPTION
        Builds the launch only; Start-ShellCommandInWindow carries it out.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Command,
        [Parameter(Mandatory = $true)][string]$WorkingDirectory
    )

    switch (Get-DevToolsPlatform) {
        'windows' {
            # cmd keeps the window open and is not affected by the script execution policy.
            return [pscustomobject]@{ FilePath = $env:ComSpec; Arguments = @("/d /s /k `"$Command`"") }
        }
        'macos' {
            $quoted = "'" + $WorkingDirectory.Replace("'", "'\''") + "'"
            return [pscustomobject]@{
                FilePath  = 'osascript'
                Arguments = @('-e', 'on run argv', '-e', 'tell application "Terminal" to do script (item 1 of argv)', '-e', 'end run', "cd $quoted && $Command")
            }
        }
        default {
            if (-not $env:DISPLAY -and -not $env:WAYLAND_DISPLAY) { return $null }

            foreach ($terminal in @('x-terminal-emulator', 'konsole', 'xterm')) {
                if (Test-CommandExists $terminal) {
                    return [pscustomobject]@{ FilePath = $terminal; Arguments = @('-e', 'sh', '-c', $Command) }
                }
            }

            return $null
        }
    }
}

function Start-ShellCommandInWindow {
    <#
    .SYNOPSIS
        Starts a long-running command in its own window. Returns false when there is no window to use.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Command,
        [Parameter(Mandatory = $true)][string]$WorkingDirectory
    )

    $launch = Get-TerminalLaunch -Command $Command -WorkingDirectory $WorkingDirectory
    if (-not $launch) { return $false }

    try {
        if (Test-DevToolsIsWindows) {
            Start-Process -FilePath $launch.FilePath -ArgumentList $launch.Arguments -WorkingDirectory $WorkingDirectory -ErrorAction Stop
        }
        elseif ((Get-DevToolsPlatform) -eq 'macos') {
            $null = & $launch.FilePath @($launch.Arguments) 2>&1
            return ($LASTEXITCODE -eq 0)
        }
        else {
            $info = [System.Diagnostics.ProcessStartInfo]::new($launch.FilePath)
            $info.WorkingDirectory = $WorkingDirectory
            $info.UseShellExecute = $false
            foreach ($argument in $launch.Arguments) { $info.ArgumentList.Add($argument) }
            $null = [System.Diagnostics.Process]::Start($info)
        }

        return $true
    }
    catch { return $false }
}

function Invoke-DevToolsSubcommand {
    <#
    .SYNOPSIS
        Runs another DevTools command in its own process.
    #>
    param([Parameter(Mandatory = $true)][string]$CommandName)

    if (Test-DevToolsIsWindows) {
        & (Join-Path $DevToolsRoot 'dev.cmd') $CommandName
        return
    }

    & (Get-Process -Id $PID).Path -NoProfile -File (Join-Path $DevToolsRoot 'dev-core.ps1') $CommandName
}
