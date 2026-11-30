# Compatibility entry point for players built before the release packaging script.
$ErrorActionPreference = 'Stop'
& "$PSScriptRoot\fetch_deps.ps1" -MpvOnly
