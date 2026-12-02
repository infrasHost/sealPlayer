# Cache verified archives; extract only the files shipped with the app.
param([string]$Root = "$PSScriptRoot\..", [switch]$MpvOnly)
$ErrorActionPreference = 'Stop'
$Root = [IO.Path]::GetFullPath($Root)
function Install-Archive($url, $hash, [hashtable]$members) {
    $dir = Join-Path $Root "build\downloads\$hash"
    $archive = Join-Path $dir ([IO.Path]::GetFileName($url))
    $stage = New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid()))
    try {
        if (!(Test-Path -LiteralPath $archive)) {
            $download = Join-Path $stage.FullName 'download'
            & curl.exe --fail --location --silent --show-error --connect-timeout 20 --max-time 600 --retry 3 --output $download $url
            if ($LASTEXITCODE -ne 0) { throw "Download failed: $url" }
            if ((Get-FileHash $download).Hash -ne $hash) { throw "SHA256 mismatch: $url" }
            [IO.Directory]::CreateDirectory($dir) | Out-Null
            [IO.File]::Copy($download, $archive)
        }
        if ((Get-FileHash -LiteralPath $archive).Hash -ne $hash) { throw "SHA256 mismatch: $archive" }
        $out = New-Item -ItemType Directory -Path (Join-Path $stage.FullName 'extracted')
        $names = @($members.Keys)
        & "$env:SystemRoot\System32\tar.exe" -xf $archive -C $out.FullName @names
        if ($LASTEXITCODE -ne 0) { throw "Extract failed: $archive" }
        foreach ($name in $names) {
            $dest = Join-Path $Root $members[$name]
            [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest)) | Out-Null
            Copy-Item -LiteralPath (Join-Path $out.FullName $name) -Destination $dest -Force
        }
        Write-Host "Verified: $([IO.Path]::GetFileName($archive))"
    } finally { Remove-Item -LiteralPath $stage.FullName -Recurse -Force }
}
Install-Archive 'https://github.com/shinchiro/mpv-winbuild-cmake/releases/download/20261108/mpv-dev-x86_64-20261108-git-55d3feb45c.7z' '7c147cb7ceaba717414e782ef4398de728f679db6e86daaa8aeb175670cb7994' @{'libmpv-2.dll'='third_party/mpv/libmpv-2.dll'}
if ($MpvOnly) { return }
$lock = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot 'mihomo-phase1.lock.json') | ConvertFrom-Json
$core = $lock.mihomo
Install-Archive $core.url $core.archiveSha256 @{$core.member='third_party/mihomo/mihomo.exe'}
if ((Get-FileHash -LiteralPath (Join-Path $Root 'third_party/mihomo/mihomo.exe')).Hash -ne $core.binarySha256) { throw 'Unexpected mihomo binary' }
# Cache the locked panel bundle as a single file; it is verified again on open.
$panel = $lock.metacubexd
$panelDir = Join-Path $Root "build\downloads\$($panel.archiveSha256)"
$panelArchive = Join-Path $panelDir 'ui.tgz'
if (!(Test-Path -LiteralPath $panelArchive)) {
    [IO.Directory]::CreateDirectory($panelDir) | Out-Null
    $part = "$panelArchive.part"
    & curl.exe --fail --location --silent --show-error --connect-timeout 20 --max-time 600 --retry 3 --output $part $panel.url
    if ($LASTEXITCODE -ne 0) { throw "Download failed: $($panel.url)" }
    if ((Get-FileHash -LiteralPath $part).Hash -ne $panel.archiveSha256) { throw "SHA256 mismatch: $panel.url" }
    [IO.File]::Move($part, $panelArchive)
}
if ((Get-FileHash -LiteralPath $panelArchive).Hash -ne $panel.archiveSha256) { throw "SHA256 mismatch: $panelArchive" }
$panelOut = Join-Path $Root 'third_party/metacubexd/ui.tgz'
[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($panelOut)) | Out-Null
[IO.File]::Copy($panelArchive, $panelOut, $true)
Write-Host 'Verified: ui.tgz'
$fonts = @{}
foreach ($weight in 'Regular','Medium','Semibold') { $fonts["MiSans/ttf/MiSans-$weight.ttf"] = "assets/fonts/MiSans-$weight.ttf" }
Install-Archive 'https://hyperos.mi.com/font-download/MiSans.zip' 'b6aa1fc827035922612df8edf36e5609bca1c5441e25cd57572204569b7b81d9' $fonts
$vk = 'VulkanRT-X64-1.4.363.0-Components'
Install-Archive "https://sdk.lunarg.com/sdk/download/1.4.363.0/windows/$vk.zip" 'a25a927aa8b9f0371048f1861cf88ac3b9bc9b1fb332c42d897c8ab32695769a' @{
    "$vk/x64/vulkan-1.dll"='third_party/vulkan/vulkan-1.dll'
    "$vk/VulkanRT-License.txt"='third_party/vulkan/VulkanRT-License.txt'
}
