# Regenerates windows/runner/resources/app_icon.ico from assets/logo.svg.
# Uses the Edge browser that ships with Windows to rasterize, so no image tools are needed.
# Usage: tool/make_icon.ps1
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$svg = Join-Path $root 'assets\logo.svg'
$ico = Join-Path $root 'windows\runner\resources\app_icon.ico'

$edge = "$env:ProgramFiles (x86)\Microsoft\Edge\Application\msedge.exe"
if (-not (Test-Path $edge)) { $edge = "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe" }
if (-not (Test-Path $edge)) { throw 'Microsoft Edge not found' }

$sizes = 16, 24, 32, 48, 64, 128, 256
$tmp = Join-Path ([IO.Path]::GetTempPath()) ("sealplayer-icon-" + [Guid]::NewGuid())
New-Item -ItemType Directory $tmp | Out-Null
try {
    $html = Join-Path $tmp 'icon.html'
    foreach ($s in $sizes) {
        @"
<!doctype html><html><body style="margin:0;background:transparent">
<img src="file:///$($svg -replace '\\','/')" width="$s" height="$s" style="display:block">
</body></html>
"@ | Set-Content -Encoding utf8 $html
        $png = Join-Path $tmp "$s.png"
        & $edge --headless=new --disable-gpu --hide-scrollbars --default-background-color=00000000 `
            --window-size=$s,$s --screenshot="$png" "file:///$($html -replace '\\','/')" | Out-Null
        if (-not (Test-Path $png)) { throw "render failed at $s" }
    }

    # ICO container: header, one entry per PNG, then the PNG payloads.
    $bytes = New-Object IO.MemoryStream
    $w = New-Object IO.BinaryWriter($bytes)
    $w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$sizes.Count)
    $offset = 6 + 16 * $sizes.Count
    foreach ($s in $sizes) {
        $data = [IO.File]::ReadAllBytes((Join-Path $tmp "$s.png"))
        $w.Write([byte]($(if ($s -ge 256) { 0 } else { $s })))
        $w.Write([byte]($(if ($s -ge 256) { 0 } else { $s })))
        $w.Write([byte]0); $w.Write([byte]0)
        $w.Write([uint16]1); $w.Write([uint16]32)
        $w.Write([uint32]$data.Length); $w.Write([uint32]$offset)
        $offset += $data.Length
    }
    foreach ($s in $sizes) { $w.Write([IO.File]::ReadAllBytes((Join-Path $tmp "$s.png"))) }
    $w.Flush()
    [IO.File]::WriteAllBytes($ico, $bytes.ToArray())
    Write-Host "wrote $ico ($($sizes.Count) sizes)"
}
finally {
    Remove-Item -Recurse -Force $tmp
}
