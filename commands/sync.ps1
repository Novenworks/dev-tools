# Sync Repositories - fetch, classify, and safely fast-forward.
# `dev update` routes here so existing scripts keep working.

ShowCommandScreen -Heading 'Sync Repositories' -Description @(
    'Refresh GitHub state and safely update repositories that can be fast-forwarded'
    'without touching local work.'
    'DevTools never stashes, resets, force-pulls, merges, or pushes for you.'
)

if (-not (Test-RepositoryWorkspaceReady)) { exit 1 }

$results = @(Invoke-RepositorySyncFlow -SkipHeader)
exit $(if (Test-RepositorySyncComplete -Results $results) { 0 } else { 1 })
