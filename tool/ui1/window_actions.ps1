param(
  [Parameter(Mandatory = $true)][string]$Action,
  [string]$Title = "Seal Player UI-1 After",
  [int]$X,
  [int]$Y,
  [int]$X2,
  [int]$Y2,
  [int]$Width,
  [int]$Height,
  [string]$Text
)

Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class W {
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
  [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref POINT p);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint flags, uint dx, uint dy, uint data, UIntPtr extra);
  [DllImport("user32.dll")] public static extern uint GetDpiForWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr ctx);
  [DllImport("user32.dll")] public static extern bool IsZoomed(IntPtr h);
}
"@
Add-Type -AssemblyName System.Windows.Forms

[void][W]::SetProcessDpiAwarenessContext([IntPtr](-4))

$p = Get-Process | Where-Object { $_.MainWindowTitle -eq $Title } | Select-Object -First 1
if (-not $p) { throw "window not found: $Title" }
$h = $p.MainWindowHandle
$scale = [W]::GetDpiForWindow($h) / 96.0
if ($scale -le 0) { $scale = 1.0 }

function Origin() {
  $pt = New-Object W+POINT
  [void][W]::ClientToScreen($h, [ref]$pt)
  return $pt
}

switch ($Action) {
  "rect" {
    $r = New-Object W+RECT
    [void][W]::GetWindowRect($h, [ref]$r)
    Write-Output "rect $($r.L),$($r.T) $($r.R - $r.L)x$($r.B - $r.T) iconic=$([W]::IsIconic($h)) zoomed=$([W]::IsZoomed($h))"
  }
  "caption" {
    # Real pointer click on a caption button: 0 minimize, 1 maximize/restore, 2 close.
    [void][W]::SetForegroundWindow($h)
    $r = New-Object W+RECT
    [void][W]::GetWindowRect($h, [ref]$r)
    $bw = [int](46 * $scale)
    $o = Origin
    $client = New-Object W+RECT
    [void][W]::GetClientRect($h, [ref]$client)
    $cx = $o.X + $client.R - [int](12 * $scale) - [int]($bw * (3 - $X - 0.5))
    $cy = $o.Y + [int](32 * $scale)
    [void][W]::SetCursorPos($cx, $cy)
    Start-Sleep -Milliseconds 200
    [W]::mouse_event(0x0002, 0, 0, 0, [UIntPtr]::Zero)
    Start-Sleep -Milliseconds 80
    [W]::mouse_event(0x0004, 0, 0, 0, [UIntPtr]::Zero)
    Start-Sleep -Milliseconds 700
    $r2 = New-Object W+RECT
    [void][W]::GetWindowRect($h, [ref]$r2)
    Write-Output "caption click $X at $cx,$cy iconic=$([W]::IsIconic($h)) zoomed=$([W]::IsZoomed($h)) rect $($r2.L),$($r2.T) $($r2.R - $r2.L)x$($r2.B - $r2.T)"
  }
  "drag" {
    [void][W]::ShowWindow($h, 9)
    [void][W]::SetForegroundWindow($h)
    Start-Sleep -Milliseconds 250
    $o = Origin
    [void][W]::SetCursorPos($o.X + [int]($X * $scale), $o.Y + [int]($Y * $scale))
    Start-Sleep -Milliseconds 150
    [W]::mouse_event(0x0002, 0, 0, 0, [UIntPtr]::Zero)
    for ($i = 1; $i -le 12; $i++) {
      $nx = $o.X + [int](($X + ($X2 - $X) * $i / 12) * $scale)
      $ny = $o.Y + [int](($Y + ($Y2 - $Y) * $i / 12) * $scale)
      [void][W]::SetCursorPos($nx, $ny)
      Start-Sleep -Milliseconds 30
    }
    [W]::mouse_event(0x0004, 0, 0, 0, [UIntPtr]::Zero)
    Start-Sleep -Milliseconds 300
    Write-Output "dragged $X,$Y -> $X2,$Y2"
  }
  "min" { [void][W]::ShowWindow($h, 6); Start-Sleep -Milliseconds 500; Write-Output "minimized" }
  "max" { [void][W]::ShowWindow($h, 3); Start-Sleep -Milliseconds 500; Write-Output "maximized" }
  "restore" { [void][W]::ShowWindow($h, 9); [void][W]::SetForegroundWindow($h); Start-Sleep -Milliseconds 400; Write-Output "restored" }
  "resize" {
    [void][W]::ShowWindow($h, 9)
    [void][W]::SetForegroundWindow($h)
    $pxW = [int][Math]::Round($Width * $scale)
    $pxH = [int][Math]::Round($Height * $scale)
    for ($i = 0; $i -lt 2; $i++) {
      $wr = New-Object W+RECT
      $cr = New-Object W+RECT
      $r = New-Object W+RECT
      [void][W]::GetWindowRect($h, [ref]$wr)
      [void][W]::GetClientRect($h, [ref]$cr)
      $dw = ($wr.R - $wr.L) - ($cr.R - $cr.L)
      $dh = ($wr.B - $wr.T) - ($cr.B - $cr.T)
      [void][W]::SetWindowPos($h, [IntPtr]::Zero, 20, 20, $pxW + $dw, $pxH + $dh, 0x0040)
      Start-Sleep -Milliseconds 150
    }
    Write-Output "resized client ${Width}x${Height} logical"
  }
  "click" {
    [void][W]::SetForegroundWindow($h)
    Start-Sleep -Milliseconds 200
    $o = Origin
    [void][W]::SetCursorPos($o.X + [int]($X * $scale), $o.Y + [int]($Y * $scale))
    Start-Sleep -Milliseconds 100
    [W]::mouse_event(0x0002, 0, 0, 0, [UIntPtr]::Zero)
    [W]::mouse_event(0x0004, 0, 0, 0, [UIntPtr]::Zero)
    Start-Sleep -Milliseconds 250
    Write-Output "clicked $X,$Y"
  }
  "type" {
    [void][W]::SetForegroundWindow($h)
    Start-Sleep -Milliseconds 150
    [System.Windows.Forms.SendKeys]::SendWait($Text)
    Start-Sleep -Milliseconds 300
    Write-Output "typed $Text"
  }
  default { throw "unknown action $Action" }
}
