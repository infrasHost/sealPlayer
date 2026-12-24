# Called after analysis and tests. A fresh project avoids stale debug or native assets.
param([string]$Dist = "$PSScriptRoot\..\build\dist\2.9.2-candidate")
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot\..").Path
$gitHash = $null
if (Get-Command git -ErrorAction SilentlyContinue) {
    $gitHash = git -C $root rev-parse --short=7 HEAD 2>$null
    if ($LASTEXITCODE) { $gitHash = $null }
}
# Prefer installed 7 even when an older ISCC is on PATH.
$iscc = @(
    "$env:ProgramFiles\Inno Setup 7\ISCC.exe"
    "$env:LOCALAPPDATA\Programs\Inno Setup 7\ISCC.exe"
    "${env:ProgramFiles(x86)}\Inno Setup 7\ISCC.exe"
    (Get-Command ISCC.exe -CommandType Application -ErrorAction SilentlyContinue).Source
    "$env:ProgramFiles\Inno Setup 6\ISCC.exe"
    "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe"
    "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe"
) | Where-Object { $_ -and (Test-Path -LiteralPath $_ -PathType Leaf) } | Select-Object -First 1
if (!$iscc) { throw 'Install Inno Setup 7 (or 6) before packaging' }
$work = (New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid()))).FullName
try {
    $src = (New-Item -ItemType Directory -Path "$work\src").FullName
    foreach ($item in 'assets','lib','licenses','LICENSE','pubspec.yaml','pubspec.lock','l10n.yaml','.metadata') {
        Copy-Item -LiteralPath "$root\$item" -Destination $src -Recurse
    }
    & robocopy.exe "$root\windows" "$src\windows" /E /XD ephemeral /NFL /NDL /NJH /NJS /NP
    if ($LASTEXITCODE -ge 8) { throw 'Cannot copy Windows project' }
    New-Item -ItemType Directory -Path "$src\tool" | Out-Null
    Copy-Item "$PSScriptRoot\release-files.txt" "$src\tool"
    New-Item -ItemType Directory -Path "$src\third_party\mpv" -Force | Out-Null
    Copy-Item "$root\third_party\mpv\libmpv-2.dll" "$src\third_party\mpv"
    New-Item -ItemType Directory -Path "$src\third_party\mihomo" -Force | Out-Null
    foreach ($name in 'mihomo.exe','GeoIP.dat','GeoSite.dat') {
        Copy-Item -LiteralPath "$root\third_party\mihomo\$name" -Destination "$src\third_party\mihomo"
    }
    Push-Location $src
    try {
        flutter pub get --enforce-lockfile
        if ($LASTEXITCODE) { throw 'Locked dependency resolution failed' }
        # Only public desktop IDs. Omit empty values to retain built-in defaults.
        $buildArgs = @('build', 'windows', '--release', '--no-pub')
        if ($gitHash) { $buildArgs += "--dart-define=SEAL_GIT_HASH=$gitHash" }
        foreach ($key in 'TRAKT_CLIENT_ID','SIMKL_CLIENT_ID','WETRAKR_CLIENT_ID') {
            $value = [Environment]::GetEnvironmentVariable($key)
            if ($value) { $buildArgs += "--dart-define=$key=$value" }
        }
        flutter @buildArgs
        if ($LASTEXITCODE) { throw 'Release build failed' }
    } finally { Pop-Location }
    $payload = "$src\build\windows\x64\runner\Release"
    foreach ($file in 'SealPlayer.exe','SealPlayerUpdater.exe','libmpv-2.dll','mihomo\mihomo.exe','mihomo\GeoIP.dat','mihomo\GeoSite.dat','data\app.so','data\icudtl.dat','data\flutter_assets\NOTICES.Z') {
        if (!(Test-Path -LiteralPath "$payload\$file" -PathType Leaf)) { throw "Missing release file: $file" }
    }
    $debugFiles = Get-ChildItem $payload -File -Recurse | Where-Object { $_.Name -match '^(kernel_blob.bin|vm_snapshot_data|isolate_snapshot_data)$|\.(pdb|dill|log|hive|ps1)$' }
    if ($debugFiles) { throw "Unexpected release files: $($debugFiles.Name -join ', ')" }
    $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    $vs = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if (!$vs) { throw 'Missing Visual C++ x64 toolchain' }
    $redist = Get-ChildItem "$vs\VC\Redist\MSVC" -Directory | Where-Object { $_.Name -match '^\d+\.\d+\.\d+$' -and (Test-Path "$($_.FullName)\x64\Microsoft.VC*.CRT") } | Sort-Object { [version]$_.Name } -Descending | Select-Object -First 1
    if (!$redist) { throw 'Missing official Visual C++ redistributable' }
    foreach ($dll in 'msvcp140.dll','vcruntime140.dll','vcruntime140_1.dll') { Copy-Item "$($redist.FullName)\x64\Microsoft.VC*.CRT\$dll" $payload -ErrorAction Stop }
    Copy-Item "$root\third_party\vulkan\vulkan-1.dll" $payload
    foreach ($item in 'README.md','LICENSE','licenses') { Copy-Item "$root\$item" $payload -Recurse }
    Copy-Item "$PSScriptRoot\release-files.txt" $payload
    Set-Content -LiteralPath "$payload\install-mode.txt" -Encoding ascii -Value portable
    Copy-Item "$root\third_party\vulkan\VulkanRT-License.txt" "$payload\licenses\VulkanRT-License.txt" -Force
    $toolsVersion = (Get-Content "$vs\VC\Auxiliary\Build\Microsoft.VCToolsVersion.default.txt" -Raw).Trim()
    & "$PSScriptRoot\check_payload.ps1" $payload "$vs\VC\Tools\MSVC\$toolsVersion\bin\Hostx64\x64\dumpbin.exe"
    $out = (New-Item -ItemType Directory -Path "$work\out").FullName
    Write-Host "ISCC: $iscc"
    & $iscc "/DSourceDir=$payload" "/DOutputDir=$out" "$root\installer\installer.iss"
    if ($LASTEXITCODE) { throw 'Installer compile failed' }
    $name = 'SealPlayer-2.9.2-windows-x64'
    if (!(Test-Path "$out\$name-setup.exe")) { throw 'Installer output name mismatch' }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::CreateFromDirectory($payload, "$out\$name.zip")
    $sums = Get-ChildItem $out -File | Sort-Object Name | ForEach-Object { '{0}  {1}' -f (Get-FileHash $_.FullName).Hash.ToLowerInvariant(),$_.Name }
    $sums | Set-Content -Encoding ascii "$out\SHA256SUMS.txt"
    $destination = [IO.Directory]::CreateDirectory($Dist).FullName
    Copy-Item "$out\*" $destination -Force
    Write-Host "Packages: $destination"
} finally {
    $resolved = (Resolve-Path -LiteralPath $work).Path
    if ($resolved -ne $work -or (Split-Path -Parent $resolved) -ne (Resolve-Path -LiteralPath ([IO.Path]::GetTempPath())).Path.TrimEnd('\')) {
        throw 'Unexpected packaging workspace'
    }
    [IO.Directory]::Delete($resolved, $true)
}
