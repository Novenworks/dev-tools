# Favorites - projects pinned for quick access.

function Get-FavoriteProjects {
    <#
    .SYNOPSIS
        Returns favorite projects. Folders that are missing right now stay saved but are marked.
    #>
    return @(
        Read-LocalData -Name 'favorites' | Where-Object { $_.Path } | ForEach-Object {
            [pscustomobject]@{
                Name      = $_.Name
                FullName  = $_.Path
                IsGit     = (Test-ProjectIsGitRepo -Path $_.Path)
                Available = (Test-Path -LiteralPath $_.Path)
            }
        }
    )
}

function Test-FavoriteProject {
    param([Parameter(Mandatory = $true)][string]$Path)
    return @(Read-LocalData -Name 'favorites' | Where-Object { Test-SamePath $_.Path $Path }).Count -gt 0
}

function Add-FavoriteProject {
    param([Parameter(Mandatory = $true)]$Project)

    if (Test-FavoriteProject -Path $Project.FullName) { return $false }

    $items = @(Read-LocalData -Name 'favorites') + [pscustomobject]@{ Name = $Project.Name; Path = $Project.FullName }
    Save-LocalData -Name 'favorites' -Items @($items | Sort-Object Name)
    return $true
}

function Remove-FavoriteProject {
    param([Parameter(Mandatory = $true)][string]$Path)

    $items = @(Read-LocalData -Name 'favorites')
    $remaining = @($items | Where-Object { -not (Test-SamePath $_.Path $Path) })
    if ($remaining.Count -eq $items.Count) { return $false }

    Save-LocalData -Name 'favorites' -Items $remaining
    return $true
}

function Switch-FavoriteProject {
    <#
    .SYNOPSIS
        Pins a project, or unpins it when it is already a favorite.
    #>
    param([Parameter(Mandatory = $true)]$Project)

    if (Remove-FavoriteProject -Path $Project.FullName) {
        ShowSuccess "Removed $($Project.Name) from favorites."
        return
    }

    $null = Add-FavoriteProject -Project $Project
    ShowSuccess "Added $($Project.Name) to favorites."
}

function Invoke-FavoritesFlow {
    while ($true) {
        $favorites = @(Get-FavoriteProjects)

        ShowCommandScreen -Heading 'Favorites' -Description @('Projects you pinned for quick access.')

        if ($favorites.Count -eq 0) {
            ShowInfo 'No favorites yet. Press A to add one.'
        }

        for ($i = 0; $i -lt $favorites.Count; $i++) {
            $suffix = if ($favorites[$i].Available) { '' } else { '  (folder not found)' }
            Write-Host ("  {0}  {1}{2}" -f ($i + 1), $favorites[$i].Name, $suffix)
        }

        Write-Host ''
        Write-Host '  A  Add a favorite'
        if ($favorites.Count -gt 0) { Write-Host '  R  Remove a favorite' }
        Write-Host '  B  Back'
        Write-Host ''

        $choice = "$(Read-Host 'Project number or letter')".Trim()

        if ($choice -match '^[Bb]?$') { return }

        if ($choice -match '^[Aa]$') {
            $project = Select-Project -Heading 'Add a Favorite' -Description @('Search by project name, or press Enter to list all projects.')
            if ($project) {
                if (Add-FavoriteProject -Project $project) { ShowSuccess "Added $($project.Name) to favorites." }
                else { ShowInfo "$($project.Name) is already a favorite." }
            }
            continue
        }

        $removing = $choice -match '^[Rr]$' -and $favorites.Count -gt 0
        if ($removing) { $choice = "$(Read-Host 'Number to remove')".Trim() }

        $selected = Get-ListItemByNumber -Items $favorites -Choice $choice
        if (-not $selected) {
            ShowWarning 'Choose a number from the list, or a letter.'
            continue
        }

        if ($removing) {
            $null = Remove-FavoriteProject -Path $selected.FullName
            ShowSuccess "Removed $($selected.Name) from favorites."
            continue
        }

        if (-not $selected.Available) {
            ShowWarning "The folder for $($selected.Name) was not found: $($selected.FullName)"
            continue
        }

        Open-ProjectWithEditor -Project $selected
        return
    }
}

function Invoke-FavoritesCommand {
    param([AllowEmptyCollection()][string[]]$Arguments = @())

    if ($Arguments.Count -eq 0) {
        Invoke-FavoritesFlow
        return 0
    }

    $action = $Arguments[0].ToLower()
    $query = (@($Arguments | Select-Object -Skip 1) -join ' ').Trim()

    if ($action -eq 'list') {
        foreach ($favorite in @(Get-FavoriteProjects)) { Write-Host "$($favorite.Name)  $($favorite.FullName)" }
        return 0
    }

    if ($action -notin @('add', 'remove') -or -not $query) {
        ShowInfo 'Usage: dev favorites [list | add <project> | remove <project>]'
        return 1
    }

    if ($action -eq 'remove') {
        # Matched against the favorites, so a deleted project can still be removed.
        $match = @(Get-FavoriteProjects | Where-Object { $_.Name -ieq $query })
        if ($match.Count -eq 0) {
            ShowWarning "`"$query`" is not a favorite."
            return 1
        }

        $null = Remove-FavoriteProject -Path $match[0].FullName
        ShowSuccess "Removed $($match[0].Name) from favorites."
        return 0
    }

    $project = Resolve-SingleProject -Query $query
    if (-not $project) { return 1 }

    if (Add-FavoriteProject -Project $project) { ShowSuccess "Added $($project.Name) to favorites." }
    else { ShowInfo "$($project.Name) is already a favorite." }
    return 0
}
