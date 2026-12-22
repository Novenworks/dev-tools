function Test-ProjectIsGitRepo {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    return Test-Path (Join-Path $Path '.git')
}

function Get-WorkspaceProjects {
    param(
        [Parameter(Mandatory = $true)]
        [string]$WorkspacePath
    )

    if (-not (Test-Path $WorkspacePath)) {
        return @()
    }

    $entries = @()

    foreach ($dir in Get-ChildItem -Path $WorkspacePath -Directory -ErrorAction SilentlyContinue) {
        $isGit = Test-ProjectIsGitRepo -Path $dir.FullName
        $entries += [pscustomobject]@{
            Name     = $dir.Name
            FullName = $dir.FullName
            IsGit    = $isGit
        }
    }

    return @($entries | Sort-Object { -not $_.IsGit }, Name)
}

function Get-ProjectSearchRank {
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][string]$Query
    )

    if ([string]::IsNullOrWhiteSpace($Query)) {
        return 0
    }

    if ($Name.Equals($Query, [System.StringComparison]::OrdinalIgnoreCase)) {
        return 0
    }

    if ($Name.StartsWith($Query, [System.StringComparison]::OrdinalIgnoreCase)) {
        return 1
    }

    if ($Name.IndexOf($Query, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) {
        return 2
    }

    return 99
}

function Search-WorkspaceProjects {
    param(
        [Parameter(Mandatory = $true)][string]$WorkspacePath,
        [string]$Query
    )

    $all = @(Get-WorkspaceProjects -WorkspacePath $WorkspacePath)

    if ([string]::IsNullOrWhiteSpace($Query)) {
        return $all
    }

    $normalized = $Query.Trim()
    $matches = @()

    foreach ($project in $all) {
        $rank = Get-ProjectSearchRank -Name $project.Name -Query $normalized
        if ($rank -lt 99) {
            $matches += [pscustomobject]@{
                Name     = $project.Name
                FullName = $project.FullName
                IsGit    = $project.IsGit
                Rank     = $rank
            }
        }
    }

    return @(
        $matches |
            Sort-Object Rank, { -not $_.IsGit }, Name |
            ForEach-Object {
                [pscustomobject]@{
                    Name     = $_.Name
                    FullName = $_.FullName
                    IsGit    = $_.IsGit
                }
            }
    )
}

function Get-ProjectTypeLabel {
    param(
        [Parameter(Mandatory = $true)][bool]$IsGit
    )

    if ($IsGit) {
        return '[git]'
    }

    return '[folder]'
}

function Show-ProjectSearchResults {
    param(
        [Parameter(Mandatory = $true)][array]$Projects
    )

    Write-Host 'Results' -ForegroundColor Cyan
    Write-Host ''

    for ($i = 0; $i -lt $Projects.Count; $i++) {
        $project = $Projects[$i]
        $typeLabel = Get-ProjectTypeLabel -IsGit $project.IsGit
        Write-Host ("  {0}  {1} {2}" -f ($i + 1), $project.Name, $typeLabel)
    }

    Write-Host ''
}

function Show-ProjectNoMatchMenu {
    param(
        [Parameter(Mandatory = $true)][string]$Query
    )

    ShowWarning "No projects found for `"$Query`"."
    ShowInfo 'Try a different search.'
    Write-Host ''
    Write-Host '  1  Search again'
    Write-Host '  2  List all projects'
    Write-Host '  3  Return'
    Write-Host ''
}

function Search-Projects {
    param(
        [Parameter(Mandatory = $true)][string]$WorkspacePath,
        [string]$Query
    )

    return Search-WorkspaceProjects -WorkspacePath $WorkspacePath -Query $Query
}

function Start-EditorProcess {
    <#
    .SYNOPSIS
        Starts an editor on a folder. Terminal editors take over this window until they close.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Editor,
        [Parameter(Mandatory = $true)][string]$Path
    )

    $source = @(Get-Command -Name $Editor -CommandType Application -ErrorAction Stop)[0].Source
    $known = @(Get-KnownEditors | Where-Object { $_.Command -eq $Editor })[0]
    $options = @{ FilePath = $source; WorkingDirectory = $Path; NoNewWindow = $true; ErrorAction = 'Stop' }

    # Claude Code works in the current folder. Its argument would be a question, not a path.
    if ($Editor -ne 'claude') { $options.ArgumentList = "`"$Path`"" }
    if ($known -and $known.InTerminal) { $options.Wait = $true }

    Start-Process @options
}

function Open-ProjectWithEditor {
    <#
    .SYNOPSIS
        Opens a project. Returns true when an editor or the file manager was started.
    #>
    param(
        [Parameter(Mandatory = $true)]$Project,
        [string]$Editor = '',
        [switch]$SkipRecent,
        [switch]$Quiet
    )

    $editor = Resolve-ProjectEditor -ProjectPath $Project.FullName -Override $Editor
    $projectName = $Project.Name
    $editorName = Get-EditorDisplayName -Editor $editor
    $opened = $false

    if ($editor -ne 'explorer') {
        if (Get-Command -Name $editor -CommandType Application -ErrorAction SilentlyContinue) {
            ShowInfo "Opening $projectName in $editorName..."
            try {
                Start-EditorProcess -Editor $editor -Path $Project.FullName
                $opened = $true
            }
            catch { ShowWarning "$editorName could not start: $($_.Exception.Message)" }
        }
        else { ShowWarning "$editorName was not found on this computer." }
    }

    if (-not $opened) {
        ShowInfo "Opening $projectName in $(Get-FileManagerName)..."
        $opened = Open-ExternalTarget -Target $Project.FullName
    }

    if (-not $SkipRecent) {
        Add-RecentProject -Project $Project
    }

    if (-not $Quiet -and $opened) {
        Write-Host ''
        ShowSuccess 'Have a productive coding session.'
    }

    if ($Quiet) { return $opened }
}

function Select-EditorForOpen {
    <#
    .SYNOPSIS
        Asks which editor to use this one time. Returns '' when cancelled.
    #>
    $editors = @(Get-KnownEditors | Where-Object { $_.Command -eq 'explorer' -or (Test-CommandExists $_.Command) })
    Write-Host ''
    Write-Host 'Open with' -ForegroundColor Cyan
    Write-Host ''
    for ($i = 0; $i -lt $editors.Count; $i++) { Write-Host "  $($i + 1)  $($editors[$i].Label)" }
    Write-Host ''
    $selected = Get-ListItemByNumber -Items $editors -Choice (Read-Host 'Editor number')
    if ($selected) { return $selected.Command }
    ShowInfo 'Nothing was opened.'
    return ''
}

function Resolve-SingleProject {
    <#
    .SYNOPSIS
        Finds one project from a typed name, asking when several match. Returns $null when none do.
    #>
    param([Parameter(Mandatory = $true)][string]$Query)

    $resolved = Resolve-ProjectFromQuery -Query $Query

    if ($resolved.Error -eq 'workspace') {
        ShowWarning 'Your workspace folder is not set up yet.'
        ShowInfo 'Next step: run Configure first.'
        return $null
    }

    $results = @($resolved.Projects)
    if ($results.Count -eq 0) {
        ShowWarning "No projects found for `"$Query`"."
        return $null
    }

    # An exact name wins, even when longer names also contain it.
    $exact = @($results | Where-Object { $_.Name -ieq $Query.Trim() })
    if ($exact.Count -eq 1) { return $exact[0] }
    return (Select-ProjectFromResults -Results $results -Prompt 'Multiple projects matched. Select a project:')
}

function Resolve-ProjectFromQuery {
    param(
        [Parameter(Mandatory = $true)][string]$Query
    )

    if (-not (Test-Path $Config.workspacePath)) {
        return [pscustomobject]@{
            Projects = @()
            Error    = 'workspace'
        }
    }

    $results = @(Search-Projects -WorkspacePath $Config.workspacePath -Query $Query.Trim())

    return [pscustomobject]@{
        Projects = $results
        Error    = $null
    }
}

function Select-ProjectFromResults {
    param(
        [Parameter(Mandatory = $true)][array]$Results,
        [Parameter(Mandatory = $true)][string]$Prompt
    )

    if ($Results.Count -eq 0) {
        return $null
    }

    if ($Results.Count -eq 1) {
        return $Results[0]
    }

    Show-ProjectSearchResults -Projects $Results
    Write-Host $Prompt -ForegroundColor DarkGray
    $choice = Read-Host 'Project number'

    if ($choice -match '^\d+$') {
        $index = [int]$choice - 1
        if ($index -ge 0 -and $index -lt $Results.Count) {
            return $Results[$index]
        }
    }

    ShowWarning 'Enter a valid project number from the list.'
    return $null
}

function Select-Project {
    param(
        [Parameter(Mandatory = $true)][string]$Heading,
        [Parameter(Mandatory = $true)][string[]]$Description,
        [string]$InitialQuery = '',
        [switch]$AllowExactConfirm
    )

    if (-not (Test-Path $Config.workspacePath)) {
        ShowWarning 'Your workspace folder is not set up yet.'
        ShowInfo 'Next step: run Configure first.'
        return $null
    }

    $projects = @(Get-WorkspaceProjects -WorkspacePath $Config.workspacePath)

    if ($projects.Count -eq 0) {
        ShowInfo 'No projects found yet.'
        ShowInfo 'Next step: run Clone missing repositories.'
        return $null
    }

    while ($true) {
        ShowCommandScreen -Heading $Heading -Description $Description

        if (-not [string]::IsNullOrWhiteSpace($InitialQuery)) {
            $searchTerm = $InitialQuery.Trim()
            $InitialQuery = ''
        }
        else {
            $query = Read-Host 'Search'
            $searchTerm = if ($null -eq $query) { '' } else { $query.Trim() }
        }

        $results = @(Search-Projects -WorkspacePath $Config.workspacePath -Query $searchTerm)

        if ($results.Count -eq 0) {
            Show-ProjectNoMatchMenu -Query $searchTerm
            $noMatchChoice = Read-Host 'Choose an option'

            switch ($noMatchChoice) {
                '1' { continue }
                '2' {
                    $results = @(Get-WorkspaceProjects -WorkspacePath $Config.workspacePath)
                    Show-ProjectSearchResults -Projects $results
                }
                '3' { return $null }
                default {
                    ShowWarning 'Please choose 1, 2, or 3.'
                    Wait-ForKey -Message 'Press Enter to try again'
                    continue
                }
            }
        }
        elseif ($AllowExactConfirm -and $results.Count -eq 1 -and -not [string]::IsNullOrWhiteSpace($searchTerm) -and (Get-ProjectSearchRank -Name $results[0].Name -Query $searchTerm) -eq 0) {
            $project = $results[0]

            if (ShowYesNoPrompt -Prompt "Open $($project.Name)?" -YesLabel '[Y] Yes' -NoLabel '[N] Search again') {
                return $project
            }

            continue
        }
        else {
            Show-ProjectSearchResults -Projects $results
        }

        $selected = Select-ProjectFromResults -Results $results -Prompt 'Select a project:'
        if ($selected) {
            return $selected
        }

        Wait-ForKey -Message 'Press Enter to try again'
    }
}

function Invoke-OpenProjectFlow {
    $favorites = @(Get-FavoriteProjects | Where-Object { $_.Available })
    $description = @('Search by project name, or press Enter to list all projects.')
    if ($favorites.Count -gt 0) { $description += "Favorites: $(@($favorites.Name) -join ', ')" }

    $project = Select-Project -Heading 'Open Project' -Description $description -AllowExactConfirm

    if ($project) {
        Open-ProjectWithEditor -Project $project
    }
}
