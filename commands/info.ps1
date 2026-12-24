$query = $null

if ($script:DevToolsCommandArgs -and $script:DevToolsCommandArgs.Count -gt 0) {
    $query = ($script:DevToolsCommandArgs -join ' ').Trim()
}

if ($query) {
    $project = Resolve-SingleProject -Query $query
    if (-not $project) { exit 1 }
    Show-ProjectInfo -Project $project
}
else {
    Invoke-ProjectInfoFlow
}

exit 0
