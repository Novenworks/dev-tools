#Requires -Version 5.1

<#
.SYNOPSIS
    Syncs a workspace with hundreds of repositories, checks every result, and prints the time.
.DESCRIPTION
    Remotes are local folders, so the times leave out network waiting. -LatencyMs
    adds a wait to every fetch, to show how much refreshing several at once helps.
#>
param([int]$Count = 300, [int]$LatencyMs = 0, [int[]]$Concurrency = @(8))

$ErrorActionPreference = 'Continue'
$ProjectRoot = Split-Path -Parent $PSScriptRoot
$base = Join-Path ([System.IO.Path]::GetTempPath()) "devtools-large-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
$workspace = Join-Path $base 'workspace'
New-Item -ItemType Directory -Force -Path $workspace | Out-Null
$tool = Join-Path $base 'tool'
New-Item -ItemType Directory -Force -Path $tool | Out-Null
foreach ($item in @('lib', 'commands', 'dev-core.ps1', 'config.example.json', 'VERSION')) { Copy-Item -LiteralPath (Join-Path $ProjectRoot $item) -Destination $tool -Recurse }
$failed = $false

try {
    # One seed, copied for every project, is far faster than building each one.
    $seed = Join-Path $base 'seed'
    & git init --quiet -b main $seed
    foreach ($pair in @(@('user.email', 'test@example.com'), @('user.name', 'Test'), @('gc.auto', '0'))) { & git -C $seed config $pair[0] $pair[1] }
    Set-Content -LiteralPath (Join-Path $seed 'a.txt') -Value 'one'
    & git -C $seed add .; & git -C $seed commit --quiet -m one
    & git clone --quiet --bare $seed (Join-Path $base 'remote.git') 2>&1 | Out-Null
    & git -C $seed remote add origin placeholder
    & git -C $seed config branch.main.remote origin; & git -C $seed config branch.main.merge refs/heads/main
    & git -C $seed update-ref refs/remotes/origin/main HEAD
    Set-Content -LiteralPath (Join-Path $seed 'b.txt') -Value 'two'
    & git -C $seed add .; & git -C $seed commit --quiet -m two
    & git clone --quiet --bare $seed (Join-Path $base 'remote-new.git') 2>&1 | Out-Null
    & git -C $seed reset --quiet --hard HEAD~1

    $config = Get-Content -LiteralPath (Join-Path $tool 'config.example.json') -Raw | ConvertFrom-Json
    $config.workspacePath = $workspace
    $config.githubOwners = @('test')

    foreach ($level in $Concurrency) {
        Get-ChildItem -LiteralPath $workspace -Force | Remove-Item -Recurse -Force
        for ($i = 1; $i -le $Count; $i++) {
            $path = Join-Path $workspace ('project-{0:d3}' -f $i)
            Copy-Item -LiteralPath $seed -Destination $path -Recurse -Force
            # Every third has an update waiting. Every tenth has unsaved work.
            $remote = Join-Path $base $(if ($i % 3 -eq 0) { 'remote-new.git' } else { 'remote.git' })
            $gitConfig = Join-Path $path '.git/config'
            $text = (Get-Content -LiteralPath $gitConfig -Raw).Replace('placeholder', $remote.Replace('\', '/'))
            if ($LatencyMs -gt 0) { $text += "[remote `"origin`"]`n`tuploadpack = `"sleep $($LatencyMs / 1000); git-upload-pack`"`n" }
            [System.IO.File]::WriteAllText($gitConfig, $text)
            if ($i % 10 -eq 0) { Set-Content -LiteralPath (Join-Path $path 'a.txt') -Value 'my work' }
        }

        $config | Add-Member -NotePropertyName syncConcurrency -NotePropertyValue $level -Force
        $config | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $tool 'config.json') -Encoding UTF8

        foreach ($command in @('sync', 'status')) {
            $timer = [System.Diagnostics.Stopwatch]::StartNew()
            $output = '' | & (Get-Process -Id $PID).Path -NoProfile -ExecutionPolicy Bypass -File (Join-Path $tool 'dev-core.ps1') $command 2>&1 | Out-String
            $timer.Stop()
            Write-Host ("RESULT: dev {0}, {1} repositories, {2} at once, {3} ms wait: {4:n1} s" -f $command, $Count, $level, $LatencyMs, $timer.Elapsed.TotalSeconds)
        }

        $wrong = 0
        for ($i = 1; $i -le $Count; $i++) {
            $path = Join-Path $workspace ('project-{0:d3}' -f $i)
            $shouldUpdate = ($i % 3 -eq 0 -and $i % 10 -ne 0)
            $updated = Test-Path -LiteralPath (Join-Path $path 'b.txt')
            $kept = $i % 10 -ne 0 -or (Get-Content -LiteralPath (Join-Path $path 'a.txt')) -eq 'my work'
            if ($updated -ne $shouldUpdate -or -not $kept) { $wrong++ }
        }

        if ($wrong -eq 0) { Write-Host "PASS: every repository ended in the right state ($level at once)" -ForegroundColor Green }
        else { Write-Host "FAIL: $wrong repositories ended in the wrong state" -ForegroundColor Red; Write-Host $output; $failed = $true }
    }
}
finally { Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue }

if ($failed) { exit 1 }
Write-Host 'Result: PASS' -ForegroundColor Green
exit 0
