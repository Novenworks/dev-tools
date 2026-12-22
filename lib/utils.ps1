function Invoke-WithUtf8 {
    <#
    .SYNOPSIS
        Runs a script block that starts another program, exchanging text with it as UTF-8.
    .DESCRIPTION
        Windows PowerShell 5.1 sends ASCII and reads the old console code page,
        which damages accents and curly quotes. The console is put back afterwards.
    #>
    param([Parameter(Mandatory = $true)][scriptblock]$Action)

    $utf8 = New-Object System.Text.UTF8Encoding($false)
    $OutputEncoding = $utf8
    $previous = [Console]::OutputEncoding
    if ($previous.CodePage -eq 65001) { return (& $Action) }

    try {
        # Without a console there is nothing to set. The program still runs.
        try { [Console]::OutputEncoding = $utf8 } catch { $null = $_ }
        return (& $Action)
    }
    finally {
        try { [Console]::OutputEncoding = $previous } catch { $null = $_ }
    }
}

function Get-DevToolsRepositoryUrl {
    return 'https://github.com/Novenworks/dev-tools'
}

function Test-DevToolsInstallationRoot {
    param(
        [Parameter(Mandatory = $true)][string]$Path
    )

    $devCmdPath = Join-Path $Path 'dev.cmd'
    $devCorePath = Join-Path $Path 'dev-core.ps1'

    return (Test-Path -LiteralPath $devCmdPath) -and (Test-Path -LiteralPath $devCorePath)
}

function Get-DevToolsRoot {
    <#
    .SYNOPSIS
        Returns the DevTools installation root directory.
    .DESCRIPTION
        Canonical root detection based on the running installation, not the current working directory.
    #>
    if ($script:DevToolsRoot) {
        $candidate = $script:DevToolsRoot
        if (Test-DevToolsInstallationRoot -Path $candidate) {
            return $candidate
        }
    }

    if ($PSScriptRoot -and ((Split-Path -Leaf $PSScriptRoot) -eq 'lib')) {
        $candidate = Split-Path -Parent $PSScriptRoot
        if (Test-DevToolsInstallationRoot -Path $candidate) {
            return $candidate
        }
    }

    $devCommand = Get-Command -Name 'dev' -CommandType Application -ErrorAction SilentlyContinue |
        Select-Object -First 1

    if ($devCommand -and $devCommand.Source) {
        $candidate = Split-Path -Parent $devCommand.Source
        if (Test-DevToolsInstallationRoot -Path $candidate) {
            return $candidate
        }
    }

    return $null
}

function Test-CommandExists {
    <#
    .SYNOPSIS
        Returns true when a command is available on PATH.
    #>
    param(
        [Parameter(Mandatory = $true)]
        [string]$Name
    )

    return $null -ne (Get-Command $Name -ErrorAction SilentlyContinue)
}

function Get-ToolVersionLine {
    <#
    .SYNOPSIS
        Returns the first line of a tool's version output, or null when unavailable.
    #>
    param(
        [Parameter(Mandatory = $true)]
        [string]$Command,

        [string[]]$ArgumentList = @('--version')
    )

    if (-not (Test-CommandExists $Command)) {
        return $null
    }

    $previousErrorAction = $ErrorActionPreference
    $ErrorActionPreference = 'SilentlyContinue'

    try {
        $output = & $Command @ArgumentList 2>$null | Select-Object -First 1
        if (-not $output) {
            return $null
        }

        return ($output.ToString().Trim())
    }
    catch {
        return $null
    }
    finally {
        $ErrorActionPreference = $previousErrorAction
    }
}

function Get-ToolVersionNumber {
    <#
    .SYNOPSIS
        Extracts a version number from common CLI version output.
    #>
    param(
        [Parameter(Mandatory = $true)]
        [string]$Command,

        [string[]]$ArgumentList = @('--version')
    )

    $line = Get-ToolVersionLine -Command $Command -ArgumentList $ArgumentList
    if (-not $line) {
        return $null
    }

    if ($line -match '(\d+(?:\.\d+)+)') {
        return $Matches[1]
    }

    return $line
}

function Test-ClaudeDesktopInstalled {
    <#
    .SYNOPSIS
        Checks common Claude Desktop install locations.
    #>
    if (-not (Test-DevToolsIsWindows)) {
        return ((Get-DevToolsPlatform) -eq 'macos' -and (Test-Path '/Applications/Claude.app'))
    }

    $candidates = @(
        (Join-Path $env:LOCALAPPDATA 'Programs\Claude\Claude.exe'),
        (Join-Path $env:ProgramFiles 'Claude\Claude.exe'),
        (Join-Path ${env:ProgramFiles(x86)} 'Claude\Claude.exe')
    )

    foreach ($path in $candidates) {
        if ($path -and (Test-Path $path)) {
            return $true
        }
    }

    return $false
}

function Get-KnownEditors {
    <#
    .SYNOPSIS
        Lists editors DevTools knows. Terminal editors run inside this window.
    #>
    return @(
        @('cursor', 'Cursor', $false), @('code', 'VS Code', $false), @('explorer', (Get-FileManagerName), $false),
        @('claude', 'Claude Code', $true), @('windsurf', 'Windsurf', $false), @('zed', 'Zed', $false),
        @('subl', 'Sublime Text', $false), @('code-insiders', 'VS Code Insiders', $false), @('idea', 'IntelliJ IDEA', $false),
        @('webstorm', 'WebStorm', $false), @('pycharm', 'PyCharm', $false), @('rider', 'Rider', $false),
        @('nvim', 'Neovim', $true), @('vim', 'Vim', $true), @('nano', 'nano', $true)
    ) | ForEach-Object { [pscustomobject]@{ Command = $_[0]; Label = $_[1]; InTerminal = $_[2] } }
}

function Get-ListItemByNumber {
    <#
    .SYNOPSIS
        Returns the item for a typed number, or $null when it is not on the list. Pure function.
    #>
    param([AllowEmptyCollection()][array]$Items = @(), [AllowEmptyString()][AllowNull()][string]$Choice = '')

    if ($Choice -notmatch '^\d{1,6}$') { return $null }
    $index = [int]$Choice - 1
    if ($index -lt 0 -or $index -ge $Items.Count) { return $null }
    return $Items[$index]
}

function Resolve-EditorChoice {
    <#
    .SYNOPSIS
        Maps a wizard selection to a defaultEditor command name.
    #>
    param(
        [Parameter(Mandatory = $true)]
        [string]$Choice
    )

    switch ($Choice.Trim()) {
        '1' { return 'cursor' }
        '2' { return 'code' }
        '3' { return 'explorer' }
        '4' { return 'claude' }
        'cursor' { return 'cursor' }
        'code' { return 'code' }
        'explorer' { return 'explorer' }
        'claude' { return 'claude' }
        default { return $Choice.Trim().ToLower() }
    }
}

function Get-EditorDisplayName {
    <#
    .SYNOPSIS
        Returns a friendly label for a configured editor command.
    #>
    param(
        [Parameter(Mandatory = $true)]
        [string]$Editor
    )

    $known = @(Get-KnownEditors | Where-Object { $_.Command -eq $Editor.ToLower() })[0]
    if ($known) { return $known.Label }
    return $Editor
}

function Ensure-Directory {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    if (-not (Test-Path $Path)) {
        New-Item -ItemType Directory -Force -Path $Path | Out-Null
    }
}

function Invoke-QuietCommand {
    param(
        [Parameter(Mandatory = $true)]
        [string]$FilePath,

        [Parameter()]
        [string[]]$ArgumentList = @()
    )

    $previousErrorAction = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'

    try {
        & $FilePath @ArgumentList
        return $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $previousErrorAction
    }
}

function Read-SettingValue {
    <#
    .SYNOPSIS
        Prompts for a setting with current value and Enter-to-keep behavior.
    #>
    param(
        [Parameter(Mandatory = $true)]
        [string]$Label,

        [string]$CurrentValue,

        [string]$Hint = 'Or type a new value:'
    )

    Write-Host $Label -ForegroundColor Cyan
    Write-Host ''
    Write-Host 'Current' -ForegroundColor DarkGray
    Write-Host "  $CurrentValue" -ForegroundColor DarkGray
    Write-Host ''
    Write-Host 'Press Enter to keep.' -ForegroundColor DarkGray
    Write-Host $Hint -ForegroundColor DarkGray
    Write-Host ''

    $input = Read-Host $Label
    if ([string]::IsNullOrWhiteSpace($input)) {
        return $CurrentValue
    }

    return $input.Trim()
}

function Read-EditorSetting {
    param(
        [Parameter(Mandatory = $true)]
        [string]$CurrentEditor
    )

    Write-Host 'Default Editor' -ForegroundColor Cyan
    Write-Host ''
    Write-Host 'Current' -ForegroundColor DarkGray
    Write-Host "  $(Get-EditorDisplayName -Editor $CurrentEditor)" -ForegroundColor DarkGray
    Write-Host ''
    Write-Host 'Press Enter to keep.' -ForegroundColor DarkGray
    Write-Host 'Or choose a new editor:' -ForegroundColor DarkGray
    Write-Host ''
    Write-Host '  1  Cursor'
    Write-Host '  2  VS Code'
    Write-Host "  3  $(Get-FileManagerName)"
    Write-Host '  4  Claude Code (if available)'
    Write-Host '  Or type another editor command, such as zed or webstorm.'
    Write-Host ''

    $choice = Read-Host 'Default Editor'
    if ([string]::IsNullOrWhiteSpace($choice)) {
        return $CurrentEditor
    }

    return (Resolve-EditorChoice -Choice $choice)
}

function Read-ConfigValue {
    <#
    .SYNOPSIS
        Prompts for a value and uses the current value when Enter is pressed.
    #>
    param(
        [Parameter(Mandatory = $true)]
        [string]$Prompt,

        [string]$CurrentValue
    )

    $display = if ($CurrentValue) { " [$CurrentValue]" } else { '' }
    $input = Read-Host "$Prompt$display"

    if ([string]::IsNullOrWhiteSpace($input)) {
        return $CurrentValue
    }

    return $input.Trim()
}

function Read-YesNo {
    <#
    .SYNOPSIS
        Prompts for a yes/no answer.
    #>
    param(
        [Parameter(Mandatory = $true)]
        [string]$Prompt,

        [bool]$Default = $false
    )

    $hint = if ($Default) { '(Y/n)' } else { '(y/N)' }
    $answer = Read-Host "$Prompt $hint"

    if ([string]::IsNullOrWhiteSpace($answer)) {
        return $Default
    }

    return $answer -match '^[Yy]$'
}
