# Called after analysis and tests. A fresh project avoids stale debug or native assets.
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot\..").Path
$work = (New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid()))).FullName
try {
    $src = (New-Item -ItemType Directory -Path "$work\src").FullName
    foreach ($item in 'assets','lib','licenses','LICENSE','pubspec.yaml','pubspec.lock','l10n.yaml','.metadata') {
        Copy-Item -LiteralPath "$root\$item" -Destination $src -Recurse
    }
    & robocopy.exe "$root\windows" "$src\windows" /E /XD ephemeral /NFL /NDL /NJH /NJS /NP
    if ($LASTEXITCODE -ge 8) { throw 'Cannot copy Windows project' }
    New-Item -ItemType Directory -Path "$src\third_party\mpv" -Force | Out-Null
    Copy-Item "$root\third_party\mpv\libmpv-2.dll" "$src\third_party\mpv"
    New-Item -ItemType Directory -Path "$src\third_party\mihomo" -Force | Out-Null
    Copy-Item -LiteralPath "$root\third_party\mihomo\mihomo.exe" -Destination "$src\third_party\mihomo"
    New-Item -ItemType Directory -Path "$src\third_party\metacubexd" -Force | Out-Null
    Copy-Item -LiteralPath "$root\third_party\metacubexd\ui.tgz" -Destination "$src\third_party\metacubexd"
    Push-Location $src
    try {
        flutter pub get --enforce-lockfile
        if ($LASTEXITCODE) { throw 'Locked dependency resolution failed' }
        # The Trakt Client ID is public; without one the app still builds, but Trakt sign-in
        # stays disabled.
        $buildArgs = @('build', 'windows', '--release', '--no-pub')
        if ($env:TRAKT_CLIENT_ID) { $buildArgs += "--dart-define=TRAKT_CLIENT_ID=$env:TRAKT_CLIENT_ID" }
        flutter @buildArgs
        if ($LASTEXITCODE) { throw 'Release build failed' }
    } finally { Pop-Location }
    $payload = "$src\build\windows\x64\runner\Release"
    foreach ($file in 'SealPlayer.exe','libmpv-2.dll','mihomo\mihomo.exe','data\app.so','data\icudtl.dat','data\flutter_assets\NOTICES.Z') {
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
    Copy-Item "$root\third_party\vulkan\VulkanRT-License.txt" "$payload\licenses\VulkanRT-License.txt" -Force
    $toolsVersion = (Get-Content "$vs\VC\Auxiliary\Build\Microsoft.VCToolsVersion.default.txt" -Raw).Trim()
    & "$PSScriptRoot\check_payload.ps1" $payload "$vs\VC\Tools\MSVC\$toolsVersion\bin\Hostx64\x64\dumpbin.exe"
    $out = (New-Item -ItemType Directory -Path "$work\out").FullName
    $iscc = @((Get-Command ISCC.exe -ErrorAction SilentlyContinue).Source,"$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe","${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe") | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
    if (!$iscc) { throw 'Install Inno Setup 6 before packaging' }
    & $iscc /Qp "/DSourceDir=$payload" "/DOutputDir=$out" "$root\installer\installer.iss"
    if ($LASTEXITCODE) { throw 'Installer compile failed' }
    $name = 'SealPlayer-2.2.0-windows-x64'
    if (!(Test-Path "$out\$name-setup.exe")) { throw 'Installer output name mismatch' }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::CreateFromDirectory($payload, "$out\$name.zip")
    & python -I -X utf8 "$PSScriptRoot\network_source.py" "$out\SealPlayer-2.2.0-network-source.zip"
    if ($LASTEXITCODE) { throw 'Verified network source companion required' }
    $sums = Get-ChildItem $out -File | Sort-Object Name | ForEach-Object { '{0}  {1}' -f (Get-FileHash $_.FullName).Hash.ToLowerInvariant(),$_.Name }
    $sums | Set-Content -Encoding ascii "$out\SHA256SUMS.txt"
    $dist = [IO.Directory]::CreateDirectory("$root\build\dist\2.2.0-candidate").FullName
    Copy-Item "$out\*" $dist -Force
    Write-Host "Packages: $dist"
} finally {
    # Flutter creates plugin junctions into the pub cache. RD removes junctions without following them.
    & "$env:SystemRoot\System32\cmd.exe" /d /c "rd /s /q `"$work`""
}
