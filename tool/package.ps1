# IncludeMsix adds the Store package to the desktop release. Explicit identity arguments build only an MSIX.
[CmdletBinding(DefaultParameterSetName='Desktop')]
param(
    [Parameter(Position=0)][string]$Dist,
    [Parameter(ParameterSetName='Desktop')][switch]$IncludeMsix,
    [Parameter(Mandatory, ParameterSetName='MSIX')][ValidatePattern('^[a-zA-Z0-9.-]{3,50}$')][string]$MsixName,
    [Parameter(Mandatory, ParameterSetName='MSIX')][ValidatePattern('\S')][string]$Publisher,
    [Parameter(Mandatory, ParameterSetName='MSIX')][ValidatePattern('\S')][string]$PublisherDisplayName,
    [Parameter(Mandatory, ParameterSetName='MSIX')][ValidatePattern('\S')][string]$DisplayName
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot\..").Path
$msixOnly = $PSCmdlet.ParameterSetName -eq 'MSIX'
if ((Get-Content -LiteralPath "$root\pubspec.yaml" -Raw) -notmatch '(?m)^version: +([1-9]\d*\.\d+\.\d+)\+\d+\s*$') {
    throw 'Expected a release version in pubspec.yaml (major.minor.patch+build)'
}
$version = $Matches[1]

function Copy-Packages([string]$Source, [string]$Destination) {
    $files = Get-ChildItem -LiteralPath $Source -File | Sort-Object Name
    $sums = $files | ForEach-Object {
        '{0}  {1}' -f (Get-FileHash -LiteralPath $_.FullName).Hash.ToLowerInvariant(), $_.Name
    }
    $path = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)
    [IO.Directory]::CreateDirectory($path) | Out-Null
    Copy-Item -LiteralPath $files.FullName -Destination $path -Force
    $sums | Set-Content -LiteralPath "$path\SHA256SUMS.txt" -Encoding ascii
    Write-Host "Packages: $path"
}

$gitHash = $null
if (Get-Command git -ErrorAction SilentlyContinue) {
    $gitHash = git -C $root rev-parse --short=7 HEAD 2>$null
    if ($LASTEXITCODE) { $gitHash = $null }
}
function Find-MakeAppx {
    $kits = Get-ItemPropertyValue -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows Kits\Installed Roots' -Name KitsRoot10
    # desktop7:Shortcut was added in SDK build 19645.
    $makeappx = Get-ChildItem -LiteralPath "$kits\bin" -Directory |
        Where-Object { $_.Name -match '^\d+\.\d+\.\d+\.\d+$' -and [version]$_.Name -ge [version]'10.0.19645.0' } |
        Sort-Object { [version]$_.Name } -Descending |
        ForEach-Object { Join-Path $_.FullName 'x64\MakeAppx.exe' } |
        Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
    if (!$makeappx) { throw 'Install a Windows SDK with x64 MakeAppx and desktop7:Shortcut support' }
    return $makeappx
}

$msixDist = "$root\build\msix\$version.0"
if ($msixOnly) {
    if ($Dist) { $msixDist = $Dist }
    $makeappx = Find-MakeAppx
} else {
    if ($IncludeMsix -and $Dist) {
        $msixDist = Join-Path $Dist 'msix'
        $Dist = Join-Path $Dist 'desktop'
    }
    if (!$Dist) { $Dist = "$root\build\dist\$version-candidate" }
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
}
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
    Copy-Item "$root\third_party\vulkan\VulkanRT-License.txt" "$payload\licenses\VulkanRT-License.txt" -Force
    $toolsVersion = (Get-Content "$vs\VC\Auxiliary\Build\Microsoft.VCToolsVersion.default.txt" -Raw).Trim()
    $dumpbin = "$vs\VC\Tools\MSVC\$toolsVersion\bin\Hostx64\x64\dumpbin.exe"
    if (!$msixOnly) {
        Copy-Item "$PSScriptRoot\release-files.txt" $payload
        Set-Content -LiteralPath "$payload\install-mode.txt" -Encoding ascii -Value portable
        & "$PSScriptRoot\check_payload.ps1" $payload $dumpbin
        $out = (New-Item -ItemType Directory -Path "$work\desktop").FullName
        Write-Host "ISCC: $iscc"
        & $iscc "/DSourceDir=$payload" "/DOutputDir=$out" "$root\installer\installer.iss"
        if ($LASTEXITCODE) { throw 'Installer compile failed' }
        $name = "SealPlayer-$version-windows-x64"
        if (!(Test-Path "$out\$name-setup.exe")) { throw 'Installer output name mismatch' }
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [IO.Compression.ZipFile]::CreateFromDirectory($payload, "$out\$name.zip")
        Copy-Packages $out $Dist
    }

    # Finish the desktop release before finding MakeAppx or changing the temporary payload.
    if ($IncludeMsix) {
        $makeappx = Find-MakeAppx
        $MsixName = 'Cettiidae.SealPlayer'
        $Publisher = 'CN=B388CDB5-9DFE-4FB3-975D-7FA383848901'
        $PublisherDisplayName = 'Cettiidae'
        $DisplayName = 'Seal Player'
        Remove-Item -LiteralPath "$payload\install-mode.txt", "$payload\release-files.txt"
    }
    if ($IncludeMsix -or $msixOnly) {
        Remove-Item -LiteralPath "$payload\SealPlayerUpdater.exe"
        $manifest = [xml][IO.File]::ReadAllText("$root\installer\AppxManifest.xml.in")
        $package = $manifest.Package
        $package.Identity.SetAttribute('Name', $MsixName)
        $package.Identity.SetAttribute('Publisher', $Publisher)
        # The Store reserves the fourth version component.
        $package.Identity.SetAttribute('Version', "$version.0")
        $package.Properties.DisplayName = $DisplayName
        $package.Properties.PublisherDisplayName = $PublisherDisplayName
        $package.Applications.Application.VisualElements.SetAttribute('DisplayName', $DisplayName)
        $manifest.Save("$payload\AppxManifest.xml")

        Add-Type -AssemblyName System.Drawing
        $assets = (New-Item -ItemType Directory -Path "$payload\StoreAssets").FullName
        Copy-Item -LiteralPath "$src\windows\runner\resources\app_icon.ico" -Destination "$assets\SealPlayer.ico"
        # make_icon.ps1 stores the 256px PNG last. Windows PowerShell's
        # Icon.ToBitmap cannot decode this PNG-compressed ICO frame.
        $icon = [IO.File]::ReadAllBytes("$assets\SealPlayer.ico")
        $entry = 6 + 16 * ([BitConverter]::ToUInt16($icon, 4) - 1)
        $offset = [BitConverter]::ToInt32($icon, $entry + 12)
        $length = [BitConverter]::ToInt32($icon, $entry + 8)
        $png = [IO.MemoryStream]::new($icon, $offset, $length, $false)
        try {
            $bitmap = [Drawing.Image]::FromStream($png)
            if ($bitmap.Width -ne 256 -or $bitmap.Height -ne 256) { throw 'Expected a 256px app icon' }
            foreach ($size in 44,50,150) {
                $logo = [Drawing.Bitmap]::new($bitmap, $size, $size)
                try { $logo.Save("$assets\Logo$size.png", [Drawing.Imaging.ImageFormat]::Png) }
                finally { $logo.Dispose() }
            }
        } finally {
            if ($bitmap) { $bitmap.Dispose() }
            $png.Dispose()
        }
        & "$PSScriptRoot\check_payload.ps1" $payload $dumpbin -Msix
        $out = (New-Item -ItemType Directory -Path "$work\msix").FullName
        Write-Host "MakeAppx: $makeappx"
        & $makeappx pack /d $payload /p "$out\SealPlayer-$version.0-x64.msix" /h SHA256
        if ($LASTEXITCODE) { throw 'MSIX packaging failed' }
        Copy-Packages $out $msixDist
    }
} finally {
    $resolved = (Resolve-Path -LiteralPath $work).Path
    if ($resolved -ne $work -or (Split-Path -Parent $resolved) -ne (Resolve-Path -LiteralPath ([IO.Path]::GetTempPath())).Path.TrimEnd('\')) {
        throw 'Unexpected packaging workspace'
    }
    [IO.Directory]::Delete($resolved, $true)
}
