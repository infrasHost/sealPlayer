# Distinguish app-local, API-set and system DLLs. This is not a Win10 compatibility test.
param(
    [Parameter(Mandatory)][string]$Payload,
    [Parameter(Mandatory)][string]$Dumpbin,
    [switch]$Msix
)
$ErrorActionPreference = 'Stop'
foreach ($file in 'msvcp140.dll','vcruntime140.dll','vcruntime140_1.dll','vulkan-1.dll') {
    if (!(Test-Path -LiteralPath "$Payload\$file" -PathType Leaf)) { throw "Missing app-local dependency: $file" }
}
$version = (Get-Item -LiteralPath "$Payload\SealPlayer.exe").VersionInfo
$appVersion = "$($version.ProductMajorPart).$($version.ProductMinorPart).$($version.ProductBuildPart)"
$fullVersion = "$appVersion+$($version.ProductPrivatePart)"
if ($version.ProductName -ne 'Seal Player' -or $version.CompanyName -ne 'infrasHost' -or
    $version.ProductVersion -cne $fullVersion -or
    !(Select-String -LiteralPath "$PSScriptRoot\..\pubspec.yaml" -Pattern "^version: +$([regex]::Escape($fullVersion))\s*$" -CaseSensitive -Quiet)) {
    throw 'Wrong executable version resource'
}
$base = (Resolve-Path -LiteralPath $Payload).Path.TrimEnd('\')
$expected = Get-Content -LiteralPath "$PSScriptRoot\release-files.txt"
if ($Msix) {
    $expected = $expected | Where-Object { $_ -notin 'SealPlayerUpdater.exe','install-mode.txt','release-files.txt' }
    $expected += 'AppxManifest.xml','StoreAssets/SealPlayer.ico'
    $manifest = [xml][IO.File]::ReadAllText("$base\AppxManifest.xml")
    if ($manifest.Package.Identity.Version -ne "$appVersion.0" -or $manifest.Package.Identity.ProcessorArchitecture -cne 'x64') {
        throw 'MSIX identity does not match the x64 executable version'
    }
    $sourceIcon = Get-FileHash -LiteralPath "$PSScriptRoot\..\windows\runner\resources\app_icon.ico"
    if ((Get-FileHash -LiteralPath "$base\StoreAssets\SealPlayer.ico").Hash -ne $sourceIcon.Hash) {
        throw 'Unexpected MSIX shortcut icon'
    }
    Add-Type -AssemblyName System.Drawing
    foreach ($size in 44,50,150) {
        $name = "StoreAssets/Logo$size.png"
        $expected += $name
        $logo = [Drawing.Image]::FromFile("$base\$name")
        try {
            if ($logo.Width -ne $size -or $logo.Height -ne $size -or $logo.RawFormat.Guid -ne [Drawing.Imaging.ImageFormat]::Png.Guid) {
                throw "Wrong MSIX logo format or size: $name"
            }
        } finally { $logo.Dispose() }
    }
} else {
    $helper = (Get-Item -LiteralPath "$base\SealPlayerUpdater.exe").VersionInfo
    if ($helper.ProductName -ne 'Seal Player Updater' -or $helper.ProductVersion -ne '1.0.0.0') { throw 'Incompatible updater protocol' }
    if ((Get-Content -Raw -LiteralPath "$base\install-mode.txt").Trim() -cne 'portable') { throw 'Incorrect portable marker' }
    if ((Get-FileHash "$base\release-files.txt").Hash -ne (Get-FileHash "$PSScriptRoot\release-files.txt").Hash) { throw 'Unexpected embedded release manifest' }
}
$all = @(Get-ChildItem -LiteralPath $base -Recurse -File -Force)
$names = @($all | ForEach-Object { $_.FullName.Substring($base.Length+1).Replace('\','/') })
$difference = @(Compare-Object $expected $names)
if ($difference) {
    foreach ($entry in $difference) {
        $kind = if ($entry.SideIndicator -eq '<=') { 'Missing' } else { 'Unexpected' }
        Write-Host "${kind} release file: $($entry.InputObject)"
    }
    throw 'Payload differs from the reviewed channel allowlist'
}
$pin = Get-Content "$PSScriptRoot\mihomo-phase1.lock.json" -Raw | ConvertFrom-Json
foreach ($pair in @(@('mihomo/mihomo.exe',$pin.mihomo.binarySha256),@('libmpv-2.dll',$pin.libmpv.binarySha256))) {
    if ((Get-FileHash -LiteralPath (Join-Path $base $pair[0])).Hash -ne $pair[1]) { throw "Pinned dependency mismatch: $($pair[0])" }
}
foreach ($item in $pin.geodata.files.PSObject.Properties) {
    $file = Join-Path $base "mihomo/$($item.Name)"
    if ((Get-FileHash -LiteralPath $file).Hash -ne $item.Value) { throw "Geo data mismatch: $($item.Name)" }
}
foreach ($name in $names | Where-Object { $_ -like 'licenses/*' }) {
    if ((Get-FileHash "$base/$name").Hash -ne (Get-FileHash "$base/data/flutter_assets/$name").Hash) { throw "In-app license mismatch: $name" }
}
# Flutter embeds an ELF64 x86-64 AOT image; it is not a Windows DLL.
$aot = [IO.File]::OpenRead("$base/data/app.so")
try { $hdr = New-Object byte[] 20; if ($aot.Read($hdr,0,20) -ne 20 -or [BitConverter]::ToString($hdr,0,6) -ne '7F-45-4C-46-02-01' -or [BitConverter]::ToUInt16($hdr,18) -ne 62) { throw 'Wrong AOT image architecture' } } finally { $aot.Dispose() }
$images = $all | Where-Object Extension -in '.dll','.exe'
foreach ($image in $images) {
    $br = New-Object IO.BinaryReader([IO.File]::OpenRead($image.FullName))
    try {
        if ($br.ReadUInt16() -ne 0x5a4d) { throw 'Missing MZ header' }
        $br.BaseStream.Position = 60; $pe = $br.ReadInt32(); $br.BaseStream.Position = $pe
        if ($br.ReadUInt32() -ne 0x4550 -or $br.ReadUInt16() -ne 0x8664) { throw "Not an x64 PE: $($image.Name)" }
    } finally { $br.Dispose() }
    $imports = & $Dumpbin /nologo /dependents $image.FullName
    if ($LASTEXITCODE) { throw "Cannot inspect $($image.Name)" }
    foreach ($line in $imports) {
        if ($line -notmatch '^\s+([\w.-]+\.dll)\s*$') { continue }
        $dll = $Matches[1]
        if ($image.Name -eq 'SealPlayerUpdater.exe' -and $dll -notin 'ktmw32.dll','version.dll','shell32.dll','ole32.dll','kernel32.dll','advapi32.dll') {
            throw "Updater must be standalone: $dll"
        }
        if ($dll -match '^(api|ext)-ms-' -or (Test-Path -LiteralPath "$Payload\$dll")) { continue }
        if ($image.Name -eq 'dartjni.dll' -and $dll -eq 'jvm.dll') {
            # Optional JNI native asset, not a runner/plugin dependency. Verify launch without JVM separately.
            Write-Host 'Optional JNI bridge imports jvm.dll'; continue
        }
        if (!(Test-Path -LiteralPath "$env:SystemRoot\System32\$dll")) { throw "Unresolved import: $($image.Name) -> $dll" }
    }
}
Write-Host "PE dependencies checked: $($images.Count) images"
