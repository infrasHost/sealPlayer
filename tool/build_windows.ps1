[CmdletBinding()]
param(
    [ValidateSet('Debug', 'Profile', 'Release')]
    [string]$Mode = 'Release',
    [switch]$NoPub
)

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$appRoot = Join-Path $repoRoot 'app'
$pubspecPath = Join-Path $appRoot 'pubspec.yaml'
$pubspec = Get-Content -Raw -LiteralPath $pubspecPath
$versionMatch = [regex]::Match(
    $pubspec,
    '(?m)^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$'
)
if (-not $versionMatch.Success) {
    throw 'app/pubspec.yaml version must use MAJOR.MINOR.PATCH+BUILD.'
}

$version = $versionMatch.Groups[1].Value
$buildNumber = $versionMatch.Groups[2].Value
$gitCommit = (& git -C $repoRoot rev-parse --short=8 HEAD 2>$null)
if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($gitCommit)) {
    $gitCommit = 'unknown'
} else {
    $gitCommit = $gitCommit.Trim().ToLowerInvariant()
    $gitStatus = & git -C $repoRoot status --porcelain
    if ($gitStatus) {
        $gitCommit = "$gitCommit-dirty"
    }
}

$flutterArgs = @(
    'build',
    'windows',
    "--$($Mode.ToLowerInvariant())",
    "--dart-define=SEALPLAYER_GIT_COMMIT=$gitCommit"
)
if ($NoPub) {
    $flutterArgs += '--no-pub'
}

Write-Host "Building SealPlayer v$version+$buildNumber · $gitCommit"
Push-Location $appRoot
try {
    & flutter @flutterArgs
    if ($LASTEXITCODE -ne 0) {
        throw "Flutter build failed with exit code $LASTEXITCODE."
    }
} finally {
    Pop-Location
}
