$words = @()
$editor = ''
$arguments = @($script:DevToolsCommandArgs | Where-Object { $_ })

for ($i = 0; $i -lt $arguments.Count; $i++) {
    if ($arguments[$i] -ne '--with') { $words += $arguments[$i]; continue }

    $i++
    if ($i -ge $arguments.Count) {
        ShowInfo 'Usage: dev open <project> [--with <editor>]'
        exit 1
    }
    $editor = $arguments[$i]
}

if ($words.Count -gt 0) {
    $project = Resolve-SingleProject -Query ($words -join ' ')
    if (-not $project) { exit 1 }
    if (-not (Open-ProjectWithEditor -Project $project -Editor $editor -PassThru)) { exit 1 }
}
elseif ($editor) {
    ShowInfo 'Usage: dev open <project> [--with <editor>]'
    exit 1
}
else {
    Invoke-OpenProjectFlow
}

exit 0
