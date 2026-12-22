#Requires -Version 5.1

<#
.SYNOPSIS
    Builds the release zip from the current commit.
.DESCRIPTION
    Uses "git archive", so only committed files are included: never your
    config.json, reports, or anything else that Git ignores.
#>
param([string]$OutputFolder = 'dist')

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$version = (Get-Content -LiteralPath (Join-Path $root 'VERSION') -Raw).Trim()

if (-not [System.IO.Path]::IsPathRooted($OutputFolder)) { $OutputFolder = Join-Path $root $OutputFolder }
New-Item -ItemType Directory -Force -Path $OutputFolder | Out-Null
$zip = Join-Path $OutputFolder "dev-tools-v$version.zip"

& git -C $root archive --format=zip --prefix=dev-tools/ --output=$zip HEAD
if ($LASTEXITCODE -ne 0) { throw 'git archive failed.' }

$hash = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLower()
Set-Content -LiteralPath "$zip.sha256" -Value "$hash  $(Split-Path -Leaf $zip)" -Encoding ASCII
Write-Host "Built $zip"
Write-Host "SHA-256 $hash"
