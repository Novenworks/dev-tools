# Example DevTools plugin. See docs/plugins.md.

param([Parameter(Mandatory = $true)]$Context)

$name = if ($Context.Arguments.Count -gt 0) { $Context.Arguments -join ' ' } else { 'there' }
$projects = @(Get-ChildItem -LiteralPath $Context.WorkspacePath -Directory -ErrorAction SilentlyContinue)

Write-Host "Hello, $name." -ForegroundColor Cyan
Write-Host "  Your workspace has $($projects.Count) project folder(s)."
