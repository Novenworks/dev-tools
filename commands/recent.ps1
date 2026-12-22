Invoke-RecentProjectsFlow

if ($script:NextScreen) {
    Invoke-DevToolsSubcommand -CommandName $script:NextScreen
    exit 0
}
