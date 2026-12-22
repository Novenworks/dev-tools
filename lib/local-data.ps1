# Local data - small JSON files in the gitignored config/ folder.
#
# config.json holds settings. These files hold what DevTools remembers:
# favorites, project profiles, approved commands, and plugins.

function Get-LocalDataPath {
    param([Parameter(Mandatory = $true)][string]$Name)
    return (Join-Path (Join-Path $DevToolsRoot 'config') "$Name.json")
}

function Read-LocalData {
    <#
    .SYNOPSIS
        Reads one data file as a list. A missing file is an empty list.
    .DESCRIPTION
        A damaged file is copied aside first, so the next save cannot lose it.
    #>
    param([Parameter(Mandatory = $true)][string]$Name)

    $path = Get-LocalDataPath -Name $Name
    if (-not (Test-Path -LiteralPath $path)) { return @() }

    try {
        $data = Get-Content -LiteralPath $path -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
    }
    catch {
        $copy = "$path.damaged-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
        Move-Item -LiteralPath $path -Destination $copy -Force -ErrorAction SilentlyContinue
        ShowWarning "A saved list could not be read. It was kept as $(Split-Path -Leaf $copy)."
        return @()
    }

    return @($data | Where-Object { $null -ne $_ })
}

function Save-LocalData {
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [AllowEmptyCollection()][array]$Items = @()
    )

    $path = Get-LocalDataPath -Name $Name
    Ensure-Directory -Path (Split-Path -Parent $path)

    # Written to a second file first, so an interrupted save cannot damage the real one.
    $temporaryPath = "$path.tmp"
    Set-Content -LiteralPath $temporaryPath -Value (ConvertTo-Json -InputObject @($Items) -Depth 8) -Encoding UTF8 -ErrorAction Stop
    Move-Item -LiteralPath $temporaryPath -Destination $path -Force -ErrorAction Stop
}

function Test-SamePath {
    param([AllowEmptyString()][string]$First, [AllowEmptyString()][string]$Second)

    $a = $First.TrimEnd('\', '/')
    $b = $Second.TrimEnd('\', '/')

    if ((Get-DevToolsPlatform) -eq 'linux') { return $a -ceq $b }
    return $a -ieq $b
}

function Get-TextHash {
    param([Parameter(Mandatory = $true)][AllowEmptyString()][string]$Text)

    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $bytes = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($Text))
        return ([System.BitConverter]::ToString($bytes) -replace '-', '').ToLower()
    }
    finally { $sha.Dispose() }
}
