function Initialize-DevToolsConfig {
    $configPath = Join-Path $DevToolsRoot 'config.json'
    $examplePath = Join-Path $DevToolsRoot 'config.example.json'

    if (-not (Test-Path $examplePath)) {
        throw "Missing config.example.json in $DevToolsRoot"
    }

    if (Test-Path $configPath) {
        # A file that is still the untouched example means setup never finished.
        $isExample = (Get-Content -LiteralPath $configPath -Raw) -eq (Get-Content -LiteralPath $examplePath -Raw)
        return [pscustomobject]@{
            Created = $isExample
            Path    = $configPath
        }
    }

    Copy-Item -Path $examplePath -Destination $configPath
    return [pscustomobject]@{
        Created = $true
        Path    = $configPath
    }
}

function Get-DefaultDevToolsConfig {
    $examplePath = Join-Path $DevToolsRoot 'config.example.json'
    $default = Get-Content -Path $examplePath -Raw | ConvertFrom-Json
    $default.workspacePath = Get-DefaultWorkspacePath
    return $default
}

function Get-DevToolsConfigPath {
    return Join-Path $DevToolsRoot 'config.json'
}

function Get-DevToolsRepositoryUrl {
    return 'https://github.com/Novenworks/dev-tools'
}

function Test-DevToolsConfigFileExists {
    return Test-Path (Get-DevToolsConfigPath)
}

function Test-DevToolsConfigValid {
    param(
        [Parameter(Mandatory = $true)]
        $ConfigObject
    )

    $errors = @()

    if (-not $ConfigObject.workspacePath -or [string]::IsNullOrWhiteSpace($ConfigObject.workspacePath)) {
        $errors += 'Workspace path is required.'
    }

    if (-not $ConfigObject.githubOwners -or @($ConfigObject.githubOwners).Count -eq 0) {
        $errors += 'At least one GitHub owner is required.'
    }
    else {
        foreach ($owner in @($ConfigObject.githubOwners)) {
            if ([string]::IsNullOrWhiteSpace($owner)) {
                $errors += 'GitHub owner names cannot be blank.'
                break
            }
        }
    }

    if (-not $ConfigObject.defaultEditor -or [string]::IsNullOrWhiteSpace($ConfigObject.defaultEditor)) {
        $errors += 'Default editor is required.'
    }

    if (-not $ConfigObject.autoBackupMessage -or [string]::IsNullOrWhiteSpace($ConfigObject.autoBackupMessage)) {
        $errors += 'Auto backup message is required.'
    }

    return [pscustomobject]@{
        Valid  = ($errors.Count -eq 0)
        Errors = $errors
    }
}

function Import-DevToolsConfigRaw {
    $configPath = Get-DevToolsConfigPath

    if (-not (Test-Path $configPath)) {
        throw 'config.json not found. Run dev to create and configure it automatically.'
    }

    try { $raw = Get-Content -Path $configPath -Raw | ConvertFrom-Json }
    catch { throw "config.json is not valid JSON. $($_.Exception.Message)" }

    if ($raw -isnot [System.Management.Automation.PSCustomObject]) {
        throw 'config.json is empty or is not a settings file.'
    }

    if (-not $raw.defaultEditor) {
        $raw | Add-Member -NotePropertyName 'defaultEditor' -NotePropertyValue 'cursor' -Force
    }

    if (-not $raw.autoBackupMessage) {
        $raw | Add-Member -NotePropertyName 'autoBackupMessage' -NotePropertyValue 'Auto backup' -Force
    }

    if ($null -eq $raw.autoUpdate) {
        $raw | Add-Member -NotePropertyName 'autoUpdate' -NotePropertyValue $false -Force
    }

    # Configs written before Deployment Manager shipped have no "deployments"
    # section. They keep working: the section is optional and every field falls
    # back to a safe default when it is read.

    return $raw
}

function Get-DevToolsConfig {
    $raw = Import-DevToolsConfigRaw
    $validation = Test-DevToolsConfigValid -ConfigObject $raw

    if (-not $validation.Valid) {
        throw ($validation.Errors -join ' ')
    }

    return $raw
}

function Get-DevToolsRecoveryConfig {
    <#
    .SYNOPSIS
        Returns default settings plus whatever can still be read from config.json.
    #>
    $recovered = Get-DefaultDevToolsConfig

    try { $raw = Import-DevToolsConfigRaw }
    catch { return $recovered }

    foreach ($property in $raw.PSObject.Properties) {
        if ([string]::IsNullOrWhiteSpace("$($property.Value)")) { continue }
        $recovered | Add-Member -NotePropertyName $property.Name -NotePropertyValue $property.Value -Force
    }

    return $recovered
}

function Backup-DamagedDevToolsConfig {
    <#
    .SYNOPSIS
        Keeps a copy of a config.json that cannot be read, before it is replaced.
    .DESCRIPTION
        Returns the path of the copy, or $null when the current file is fine.
    #>
    $configPath = Get-DevToolsConfigPath
    if (-not (Test-Path -LiteralPath $configPath)) { return $null }

    try {
        $null = Import-DevToolsConfigRaw
        return $null
    }
    catch {
        $copyPath = Join-Path $DevToolsRoot "config.damaged-$(Get-Date -Format 'yyyyMMdd-HHmmss').json"
        Copy-Item -LiteralPath $configPath -Destination $copyPath -Force
        return $copyPath
    }
}

function Save-DevToolsConfig {
    param(
        [Parameter(Mandatory = $true)]
        $ConfigObject
    )

    $validation = Test-DevToolsConfigValid -ConfigObject $ConfigObject
    if (-not $validation.Valid) {
        throw ($validation.Errors -join ' ')
    }

    $payload = [ordered]@{
        workspacePath     = $ConfigObject.workspacePath
        githubOwners      = @($ConfigObject.githubOwners)
        defaultEditor     = $ConfigObject.defaultEditor
        autoBackupMessage = $ConfigObject.autoBackupMessage
        autoUpdate        = [bool]$ConfigObject.autoUpdate
    }

    # Preserve settings owned by other features (for example "deployments") so
    # saving one preference never silently deletes another.
    foreach ($property in $ConfigObject.PSObject.Properties) {
        if ($payload.Contains($property.Name)) { continue }
        $payload[$property.Name] = $property.Value
    }

    $json = $payload | ConvertTo-Json -Depth 8
    $configPath = Get-DevToolsConfigPath
    $damagedCopy = Backup-DamagedDevToolsConfig

    # Written to a second file first, so an interrupted save cannot damage the real one.
    $temporaryPath = "$configPath.tmp"
    Set-Content -LiteralPath $temporaryPath -Value $json -Encoding UTF8 -ErrorAction Stop

    if (Test-Path -LiteralPath $configPath) {
        [System.IO.File]::Replace($temporaryPath, $configPath, [NullString]::Value)
    }
    else {
        [System.IO.File]::Move($temporaryPath, $configPath)
    }

    if ($damagedCopy) {
        ShowInfo "Your old settings file was kept as $(Split-Path -Leaf $damagedCopy)."
    }
}

function Update-DevToolsConfig {
    param(
        [hashtable]$Updates
    )

    $current = Import-DevToolsConfigRaw

    foreach ($key in $Updates.Keys) {
        $current | Add-Member -NotePropertyName $key -NotePropertyValue $Updates[$key] -Force
    }

    Save-DevToolsConfig -ConfigObject $current
    return (Set-ScriptConfig)
}

function Set-ScriptConfig {
    $script:Config = Get-DevToolsConfig
    return $script:Config
}

function Show-SavedConfiguration {
    ShowSuccess 'Configuration saved successfully.'
    ShowInfo "You're ready for the next step."
    ShowInfo "Workspace: $($Config.workspacePath)"
    ShowInfo "Owners: $(@($Config.githubOwners) -join ', ')"
    ShowInfo "Editor: $(Get-EditorDisplayName -Editor $Config.defaultEditor)"
    ShowInfo "Backup message: $($Config.autoBackupMessage)"
}
