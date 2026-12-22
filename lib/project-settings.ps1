# Project settings - what DevTools knows about one project.
#
# Two sources, with the same fields:
#   1. Your own profile, saved on this computer. It wins.
#   2. .devtools.json in the project folder, shared with everyone who clones it.
#
# .devtools.json comes from a repository, so it is treated as untrusted: its
# editor must be one DevTools knows, and its commands run only after approval.

function Get-ProjectSettingFields {
    return @('editor', 'dev', 'docs', 'notes', 'start')
}

function New-ProjectSettings {
    return [pscustomobject]@{ editor = ''; dev = ''; docs = ''; notes = ''; start = @(); workflows = [ordered]@{}; Problems = @() }
}

function ConvertTo-ProjectSettings {
    <#
    .SYNOPSIS
        Reads settings from a parsed JSON object, keeping only valid values. Pure function.
    #>
    param($Source, [switch]$Untrusted)

    $settings = New-ProjectSettings
    if (-not $Source) { return $settings }

    foreach ($field in @('editor', 'dev', 'docs', 'notes')) {
        $value = $Source.$field
        if ($null -eq $value) { continue }

        # One line each, so a setting can never draw over what the screen says around it.
        if ($value -isnot [string] -or $value -match '[\x00-\x1F\x7F]') {
            $settings.Problems += "`"$field`" must be one line of text."
            continue
        }

        $settings.$field = $value.Trim()
    }

    if ($settings.editor) {
        $settings.editor = $settings.editor.ToLower()
        if ($Untrusted -and $settings.editor -notin @(Get-KnownEditors | ForEach-Object { $_.Command })) {
            $settings.Problems += "`"editor`" is not an editor DevTools knows: $($settings.editor)"
            $settings.editor = ''
        }
    }

    if ($null -ne $Source.start) {
        $steps = ConvertTo-WorkflowSteps -Steps @($Source.start)
        $settings.start = @($steps.Steps)
        $settings.Problems += @($steps.Problems)
    }

    if ($Source.workflows -is [System.Management.Automation.PSCustomObject]) {
        foreach ($workflow in $Source.workflows.PSObject.Properties) {
            if ($workflow.Name -notmatch '^[A-Za-z0-9][A-Za-z0-9_-]{0,30}$') {
                $settings.Problems += 'A workflow name may use letters, numbers, - and _.'
                continue
            }

            $steps = ConvertTo-WorkflowSteps -Steps @($workflow.Value)
            $settings.workflows[$workflow.Name.ToLower()] = @($steps.Steps)
            $settings.Problems += @($steps.Problems)
        }
    }

    return $settings
}

function Get-ProjectFileSettings {
    <#
    .SYNOPSIS
        Reads .devtools.json from a project folder.
    #>
    param([Parameter(Mandatory = $true)][string]$ProjectPath)

    $path = Join-Path $ProjectPath '.devtools.json'
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return (New-ProjectSettings) }

    try {
        $source = Get-Content -LiteralPath $path -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
        if ($source -isnot [System.Management.Automation.PSCustomObject]) { throw 'not an object' }
    }
    catch {
        $settings = New-ProjectSettings
        $settings.Problems = @('.devtools.json is not valid JSON, so it was ignored.')
        return $settings
    }

    return (ConvertTo-ProjectSettings -Source $source -Untrusted)
}

function Get-ProjectProfile {
    <#
    .SYNOPSIS
        Returns your saved profile for a project, or $null.
    #>
    param([Parameter(Mandatory = $true)][string]$ProjectPath)

    return @(Read-LocalData -Name 'project-profiles' | Where-Object { Test-SamePath $_.Path $ProjectPath })[0]
}

function Save-ProjectProfile {
    param(
        [Parameter(Mandatory = $true)]$Project,
        [Parameter(Mandatory = $true)][hashtable]$Values
    )

    $entry = [ordered]@{ Name = $Project.Name; Path = $Project.FullName }
    foreach ($field in Get-ProjectSettingFields) {
        $value = $Values[$field]
        if ($field -eq 'start') { if (@($value | Where-Object { $_ }).Count -gt 0) { $entry[$field] = @($value) } }
        elseif (-not [string]::IsNullOrWhiteSpace($value)) { $entry[$field] = "$value".Trim() }
    }

    $others = @(Read-LocalData -Name 'project-profiles' | Where-Object { -not (Test-SamePath $_.Path $Project.FullName) })

    # A profile with nothing in it is the same as no profile.
    if ($entry.Count -gt 2) { $others += [pscustomobject]$entry }
    Save-LocalData -Name 'project-profiles' -Items $others
}

function Get-ProjectSettings {
    <#
    .SYNOPSIS
        Combines .devtools.json with your own profile, and records where each value came from.
    #>
    param([Parameter(Mandatory = $true)][string]$ProjectPath)

    $file = Get-ProjectFileSettings -ProjectPath $ProjectPath
    $personal = ConvertTo-ProjectSettings -Source (Get-ProjectProfile -ProjectPath $ProjectPath)
    $sources = @{}

    foreach ($field in Get-ProjectSettingFields) {
        if (@($personal.$field | Where-Object { $_ }).Count -gt 0) {
            $file.$field = $personal.$field
            $sources[$field] = 'your profile'
        }
        elseif (@($file.$field | Where-Object { $_ }).Count -gt 0) {
            $sources[$field] = '.devtools.json'
        }
    }

    $file | Add-Member -NotePropertyName 'Sources' -NotePropertyValue $sources
    return $file
}

function Resolve-ProjectEditor {
    <#
    .SYNOPSIS
        Chooses the editor: this one time, then the project, then your default.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$ProjectPath,
        [string]$Override = ''
    )

    if ($Override) { return $Override.ToLower() }

    $settings = Get-ProjectSettings -ProjectPath $ProjectPath
    if ($settings.editor) { return $settings.editor }
    return $Config.defaultEditor
}

function Show-ProjectSettings {
    param([Parameter(Mandatory = $true)][string]$ProjectPath)

    $settings = Get-ProjectSettings -ProjectPath $ProjectPath
    $labels = @{ editor = 'Editor'; dev = 'Dev server'; docs = 'Docs'; notes = 'Notes'; start = 'Start steps' }

    foreach ($field in Get-ProjectSettingFields) {
        if (-not $settings.Sources.ContainsKey($field)) { continue }
        $value = if ($field -eq 'editor') { Get-EditorDisplayName -Editor $settings.editor } else { @($settings.$field) -join ', ' }
        Write-Host $labels[$field] -ForegroundColor Cyan
        Write-Host "  $value  (from $($settings.Sources[$field]))" -ForegroundColor DarkGray
        Write-Host ''
    }

    foreach ($problem in $settings.Problems) { ShowWarning ".devtools.json: $problem" }
    return
}

function Read-OptionalSetting {
    <#
    .SYNOPSIS
        Prompts for a value where Enter keeps it and a single dash clears it.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Label,
        [Parameter(Mandatory = $true)][string]$Hint,
        [AllowEmptyString()][AllowNull()][string]$CurrentValue = ''
    )

    Write-Host $Label -ForegroundColor Cyan
    ShowInfo $Hint
    if ($CurrentValue) { ShowInfo "Current: $CurrentValue" }

    $answer = "$(Read-Host $Label)".Trim()
    Write-Host ''
    if (-not $answer) { return $CurrentValue }
    if ($answer -eq '-') { return '' }
    return $answer
}

function Invoke-ProjectProfileFlow {
    param([string]$Query = '')

    if ($Query) { $project = Resolve-SingleProject -Query $Query }
    else {
        $project = Select-Project -Heading 'Project Profile' -Description @(
            'Save an editor, a dev server command, docs, and notes for one project.'
            'Search by project name, or press Enter to list all projects.'
        )
    }

    if (-not $project) { return 1 }

    ShowCommandScreen -Heading "Profile: $($project.Name)" -Description @(
        'Saved on this computer only. Press Enter to keep a value, or type - to clear it.'
    )
    Show-ProjectSettings -ProjectPath $project.FullName

    $current = ConvertTo-ProjectSettings -Source (Get-ProjectProfile -ProjectPath $project.FullName)
    $values = @{}
    $values.editor = Read-OptionalSetting -Label 'Editor' -Hint "For example: $((@(Get-KnownEditors | Select-Object -First 6).Command) -join ', '). Empty uses your default." -CurrentValue $current.editor
    $values.dev = Read-OptionalSetting -Label 'Dev server command' -Hint 'For example: npm run dev. Empty lets DevTools detect it.' -CurrentValue $current.dev
    $values.docs = Read-OptionalSetting -Label 'Docs' -Hint 'A web address, or a file in the project such as docs/README.md.' -CurrentValue $current.docs
    $values.notes = Read-OptionalSetting -Label 'Notes' -Hint 'Anything you want to see in Project Info.' -CurrentValue $current.notes

    $stepText = Read-OptionalSetting -Label 'Start steps' -Hint 'Separated by commas: editor, folder, dev, docs, github. Empty uses editor, dev, docs.' -CurrentValue (@($current.start) -join ', ')
    $steps = ConvertTo-WorkflowSteps -Steps @($stepText -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })

    if ($steps.Problems.Count -gt 0) {
        foreach ($problem in $steps.Problems) { ShowWarning $problem }
        ShowInfo 'Nothing was saved. Run dev profile again.'
        return 1
    }

    $values.start = @($steps.Steps)
    Save-ProjectProfile -Project $project -Values $values
    ShowSuccess "Saved the profile for $($project.Name)."
    return 0
}
