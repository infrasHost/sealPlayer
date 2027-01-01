# Checks and builds the app. CI runs this same script.
#   tool/build.ps1              analyze, test, installer and portable ZIP
#   tool/build.ps1 -IncludeMsix also package the Microsoft Store release
#   tool/build.ps1 -SkipBuild   analyze and test only
[CmdletBinding(DefaultParameterSetName='Build')]
param(
    [Parameter(ParameterSetName='Build')][switch]$IncludeMsix,
    [Parameter(ParameterSetName='Checks')][switch]$SkipBuild
)
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..')

function Step($name, [scriptblock]$body) {
    Write-Host "== $name"
    & $body
    if ($LASTEXITCODE -ne 0) { throw "$name failed" }
}

Step 'fetch dependencies' { & powershell -NoProfile -ExecutionPolicy Bypass -File tool/fetch_deps.ps1 }
Step 'pub get' { flutter pub get --enforce-lockfile }
Step 'analyze' { flutter analyze --no-pub }
Step 'test' { flutter test --no-pub }
if (-not $SkipBuild) {
    $packageArgs = @()
    if ($IncludeMsix) { $packageArgs += '-IncludeMsix' }
    Step 'package' { & powershell -NoProfile -ExecutionPolicy Bypass -File tool/package.ps1 @packageArgs }
}
