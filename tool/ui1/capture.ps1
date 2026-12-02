param(
  [Parameter(Mandatory = $true)][string]$Title,
  [Parameter(Mandatory = $true)][string]$Out,
  [int]$Width = 1280,
  [int]$Height = 720,
  [int]$WaitMs = 700,
  [switch]$NoResize,
  [int]$ProcessId
)

Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class U {
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern uint GetDpiForWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr ctx);
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
}
"@
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms

[void][U]::SetProcessDpiAwarenessContext([IntPtr](-4))
$h = [IntPtr]::Zero
if ($ProcessId) {
  $proc = Get-Process -Id $ProcessId -ErrorAction Stop
  if ($proc.MainWindowTitle -ne $Title) { throw "pid $ProcessId has title '$($proc.MainWindowTitle)', not '$Title'" }
} else {
  $proc = Get-Process | Where-Object { $_.MainWindowTitle -eq $Title } | Select-Object -First 1
}
if ($proc) { $h = $proc.MainWindowHandle }
if ($h -eq [IntPtr]::Zero) { throw "window not found: $Title" }

if (-not $NoResize -and -not [U]::IsIconic($h)) { [void][U]::ShowWindow($h, 9) }
[void][U]::SetForegroundWindow($h)
[void][U]::SetWindowPos($h, [IntPtr](-1), 20, 20, 0, 0, 0x0013)  # topmost, keep size/pos
Start-Sleep -Milliseconds 250

$scale = [U]::GetDpiForWindow($h) / 96.0
if ($scale -le 0) { $scale = 1.0 }
$pxW = [int][Math]::Round($Width * $scale)
$pxH = [int][Math]::Round($Height * $scale)
if (-not $NoResize) {
  for ($i = 0; $i -lt 3; $i++) {
    $wr = New-Object U+RECT
    $cr = New-Object U+RECT
    [void][U]::GetWindowRect($h, [ref]$wr)
    [void][U]::GetClientRect($h, [ref]$cr)
    $dw = ($wr.Right - $wr.Left) - ($cr.Right - $cr.Left)
    $dh = ($wr.Bottom - $wr.Top) - ($cr.Bottom - $cr.Top)
    [void][U]::SetWindowPos($h, [IntPtr](-1), 20, 20, $pxW + $dw, $pxH + $dh, 0x0010)
    Start-Sleep -Milliseconds 200
  }
}
Start-Sleep -Milliseconds $WaitMs

# Actual on-screen pixels of this window only (brought topmost, so nothing covers it).
$r = New-Object U+RECT
[void][U]::GetWindowRect($h, [ref]$r)
$w = $r.Right - $r.Left
$hh = $r.Bottom - $r.Top
$bmp = New-Object System.Drawing.Bitmap $w, $hh
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($r.Left, $r.Top, 0, 0, $bmp.Size)
$dir = Split-Path -Parent $Out
if ($dir) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
$bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose()
$bmp.Dispose()
[void][U]::SetWindowPos($h, [IntPtr](-2), 0, 0, 0, 0, 0x0013)  # drop topmost
Write-Output "saved window pid=$($proc.Id) $Out (${w}x${hh} physical, scale $scale)"
