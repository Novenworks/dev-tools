#!/bin/sh
# DevTools install script for macOS and Linux. Windows uses install.ps1.

root="$(cd "$(dirname "$0")" && pwd)"

if ! command -v pwsh >/dev/null 2>&1; then
    echo "DevTools needs PowerShell 7. Install it from https://aka.ms/powershell and try again." >&2
    exit 1
fi

exec pwsh -NoProfile -File "$root/install.ps1"
