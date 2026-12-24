# Windows x64 only. Build two inert fixture players and exercise the release
# updater in a unique workspace. No installed player or Flutter is involved.
$ErrorActionPreference = 'Stop'
$project = (Resolve-Path -LiteralPath "$PSScriptRoot\..").Path
$review = "$project\docs\local\online-update-review\updater"
$work = [IO.Directory]::CreateDirectory("$review\run-$([guid]::NewGuid().ToString('N').Substring(0,8))").FullName
$helper = 'SealPlayerUpdater.exe'
$player = 'SealPlayer.exe'
$manifest = "$PSScriptRoot\release-files.txt"
$report = "$work\results.txt"
$pending = [System.Collections.Generic.List[Diagnostics.Process]]::new()
$passed = 0
function Assert-True($ok, $message) {
    if (!$ok) { throw $message }
}
function Pass($message) {
    $script:passed++
    Write-Host "PASS $message"
    Add-Content -LiteralPath $report -Value "PASS $message" -Encoding utf8
}
function Build($source, $out) {
    & cmake -S $source -B $out -A x64 | Out-Host
    Assert-True ($LASTEXITCODE -eq 0) 'CMake configuration failed'
    & cmake --build $out --config Release | Out-Host
    Assert-True ($LASTEXITCODE -eq 0) 'Build failed'
}
function Run($exe, [string[]]$arguments, [switch]$Async) {
    $start = [Diagnostics.ProcessStartInfo]::new()
    $start.FileName = $exe
    $start.WorkingDirectory = [IO.Path]::GetDirectoryName($exe)
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.Arguments = ($arguments | ForEach-Object { '"' + $_ + '"' }) -join ' '
    $proc = [Diagnostics.Process]::Start($start)
    $pending.Add($proc)
    if ($Async) { return $proc }
    Assert-True ($proc.WaitForExit(20000)) "Timed out: $exe"
    return $proc.ExitCode
}
function Wait-For([scriptblock]$condition, $description, [int]$seconds = 15) {
    $deadline = [datetime]::UtcNow.AddSeconds($seconds)
    while (!(& $condition)) {
        if ([datetime]::UtcNow -gt $deadline) { throw "Timed out waiting for $description" }
        Start-Sleep -Milliseconds 50
    }
}
function Make-Case($label) {
    $script:base = "$work\$label"
    $script:root = "$base\Seal $([char]0x6d77)$([char]0x8c79)"
    $script:stage = "$base\.seal-update-$([guid]::NewGuid().ToString('N'))"
    $script:fresh = "$stage\new"
    $script:backup = "$stage\backup"
    Copy-Item -LiteralPath "$work\payload" -Destination $root -Recurse
    [IO.Directory]::CreateDirectory($stage) | Out-Null
    Copy-Item -LiteralPath "$work\payload" -Destination $fresh -Recurse
    Copy-Item -LiteralPath "$work\players\Release\new.exe" -Destination "$fresh\$player" -Force
    Copy-Item -LiteralPath "$root\$helper" -Destination $stage
    $script:log = "$stage\update.log"
    $script:ready = "$stage\ready"
    $script:account = "$base\user-data"
    [IO.File]::WriteAllText($account, 'server settings watch-history token=secret')
}
function Check([string]$bytes = '12345', [string]$path = $root) {
    Run "$root\$helper" @('--check', $path, $bytes)
}
function Apply([int]$oldPid, $target = '2.9.0', $source = $fresh, $destination = $backup, $launch = $player) {
    Run "$stage\$helper" @('--apply', $oldPid, $root, $source, $destination, $target, $launch) -Async
}
function Begin-Update($mode = 'ok', $action = '--hold') {
    [IO.File]::WriteAllText("$base\mode", $mode)
    $script:old = Run "$root\$player" @($action) -Async
    if ($action -eq '--family') { Wait-For { Test-Path -LiteralPath "$base\child" } 'child' }
    $script:apply = Apply $old.Id
    Wait-For { (Test-Path -LiteralPath $ready) -or $apply.HasExited } 'ready'
    if (!(Test-Path -LiteralPath $ready)) {
        if (Test-Path -LiteralPath $log) { Get-Content $log | Out-Host }
        throw "Rejected before ready, code $($apply.ExitCode)"
    }
    Assert-True ((Get-Item -LiteralPath $ready).Length -eq 0) 'Nonempty ready'
}
function Exit-Old {
    [IO.File]::WriteAllText("$base\exit", '')
    Assert-True ($old.WaitForExit(5000)) 'Fixture exit failed'
}
function Check-Version($dir, $expected) {
    $v = (Get-Item -LiteralPath "$dir\$player").VersionInfo.ProductMinorPart
    Assert-True ($v -eq $expected) "Unexpected player version $v at $dir"
}
function Check-Data {
    Assert-True ([IO.File]::ReadAllText($account) -ceq 'server settings watch-history token=secret') 'User data changed'
    if (Test-Path -LiteralPath $log) {
        foreach ($line in [IO.File]::ReadAllLines($log)) {
            Assert-True ($line -cmatch '^[a-z_]+ [0-9]+$') "Unexpected log entry: $line"
        }
    }
}
function Check-Recovery {
    Wait-For { Test-Path -LiteralPath "$base\restarted" } 'old player restart' 25
    Check-Version $root 8
    Check-Version $fresh 9
    Assert-True (!(Test-Path -LiteralPath $backup)) 'Backup still present'
    Check-Data
}

Write-Host "Isolated test workspace: $work"
$fixture = [IO.Directory]::CreateDirectory("$work\fixture").FullName
@'
cmake_minimum_required(VERSION 3.15)
project(TestPlayer LANGUAGES CXX RC)
foreach(kind old new)
  add_executable(${kind} player.cpp version.rc)
  target_compile_features(${kind} PRIVATE cxx_std_17)
  set_property(TARGET ${kind} PROPERTY MSVC_RUNTIME_LIBRARY MultiThreaded)
endforeach()
target_compile_definitions(old PRIVATE MINOR=8)
target_compile_definitions(new PRIVATE MINOR=9)
'@ | Set-Content -LiteralPath "$fixture\CMakeLists.txt" -Encoding ascii
@'
#include <winres.h>
VS_VERSION_INFO VERSIONINFO
 FILEVERSION 2,MINOR,0,1
 PRODUCTVERSION 2,MINOR,0,1
 FILETYPE VFT_APP
BEGIN
 BLOCK "StringFileInfo"
 BEGIN
  BLOCK "040904e4"
  BEGIN
   VALUE "OriginalFilename", "SealPlayer.exe\0"
  END
 END
END
'@ | Set-Content -LiteralPath "$fixture\version.rc" -Encoding ascii
@'
#include <windows.h>
#include <fstream>
#include <string>
void flag(const char* name) { std::ofstream(name) << GetCurrentProcessId(); }
void hold(const wchar_t* file) {
  for (int i = 0; i < 2400 && GetFileAttributesW(file) == INVALID_FILE_ATTRIBUTES; ++i) Sleep(50);
}
int wmain(int argc, wchar_t** argv) {
  if (argc > 1) {
    if (std::wstring(argv[1]) == L"--child") {
      flag("../child");
      hold(L"../release");
      return 0;
    }
    if (std::wstring(argv[1]) == L"--family") {
      STARTUPINFOW si{sizeof(si)};
      PROCESS_INFORMATION pi{};
      wchar_t cmd[] = L"SealPlayer.exe --child";
      if (!CreateProcessW(nullptr, cmd, nullptr, nullptr, FALSE, CREATE_NO_WINDOW, nullptr, nullptr, &si, &pi)) return 1;
      CloseHandle(pi.hThread);
      CloseHandle(pi.hProcess);
    }
    hold(L"../exit");
    return 0;
  }
  if (MINOR == 8) { flag("../restarted"); return 0; }
  std::string mode;
  std::ifstream("../mode") >> mode;
  flag("../launched");
  if (mode == "crash") return 10;
  if (mode == "hang") { hold(L"../quit"); return 0; }
  wchar_t cwd[MAX_PATH];
  GetCurrentDirectoryW(MAX_PATH, cwd);
  auto args = std::wstring(L"SealPlayerUpdater.exe --started \"") + cwd + L"\" " + std::to_wstring(GetCurrentProcessId());
  STARTUPINFOW si{sizeof(si)};
  PROCESS_INFORMATION pi{};
  if (!CreateProcessW(nullptr, args.data(), nullptr, nullptr, FALSE, 0, nullptr, nullptr, &si, &pi)) return 2;
  WaitForSingleObject(pi.hProcess, 5000);
  CloseHandle(pi.hThread);
  CloseHandle(pi.hProcess);
  hold(L"../quit");
  return 0;
}
'@ | Set-Content -LiteralPath "$fixture\player.cpp" -Encoding ascii
try {
    Build "$project\windows\updater" "$work\build"
    Build $fixture "$work\players"
    foreach ($rel in (Get-Content -LiteralPath $manifest)) {
        $file = "$work\payload\$rel"
        [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($file)) | Out-Null
        [IO.File]::WriteAllText($file, 'fixture')
    }
    Copy-Item -LiteralPath $manifest -Destination "$work\payload" -Force
    Copy-Item -LiteralPath "$work\build\Release\$helper" -Destination "$work\payload" -Force
    Copy-Item -LiteralPath "$work\players\Release\old.exe" -Destination "$work\payload\$player" -Force
    'portable' | Set-Content -LiteralPath "$work\payload\install-mode.txt" -Encoding ascii
    Make-Case 'normal'
    $result = Check
    Assert-True ($result -eq 0) "--check failed: $result"
    Pass 'portable preflight, spaces and Chinese characters'
    Begin-Update
    $denied = $false
    try { [IO.File]::WriteAllText("$fresh\data\app.so", 'replacement') }
    catch [IO.IOException] { $denied = $true }
    Assert-True $denied 'Extracted file was writable during shutdown'
    Exit-Old
    Assert-True ($apply.WaitForExit(20000)) 'Update timed out'
    Get-Content -LiteralPath $log | Out-Host
    Assert-True ($apply.ExitCode -eq 0) "Update failed: $($apply.ExitCode)"
    Check-Version $root 9
    Check-Version $backup 8
    Check-Data
    Pass 'successful startup, complete backup, private data and log'
    $first = [int][IO.File]::ReadAllText("$base\launched")
    $result = Run "$root\$helper" @('--started', $root, $first)
    Assert-True ($result -eq 0 -and (Test-Path -LiteralPath $backup)) 'Duplicate start deleted backup'
    [IO.File]::WriteAllText("$base\quit", '')
    Wait-For { !(Get-Process -Id $first -ErrorAction SilentlyContinue) } 'new process exit'
    [IO.File]::Delete("$base\exit")
    $next = Run "$root\$player" @('--hold') -Async
    [IO.File]::WriteAllText("$backup\unrecognized", 'private')
    $result = Run "$root\$helper" @('--started', $root, $next.Id)
    Assert-True ([IO.File]::ReadAllText("$backup\unrecognized") -eq 'private') 'Deleted unknown file'
    [IO.File]::Delete("$backup\unrecognized")
    $held = [IO.File]::Open("$backup\data\app.so", 'Open', 'Read', 'None')
    try {
        $result = Run "$root\$helper" @('--started', $root, $next.Id)
        Check-Version $backup 8
        Assert-True (Test-Path -LiteralPath "$backup\licenses\SealPlayer.txt") 'Partial cleanup'
    } finally { $held.Dispose() }
    Pass 'cleanup preserves a backup with unexpected content or a locked file'
    $result = Run "$root\$helper" @('--started', $root, $next.Id)
    Assert-True ($result -eq 0 -and !(Test-Path -LiteralPath $stage)) 'Cleanup failed'
    Pass 'retained through first process, removed on next successful startup'

    Make-Case 'preflight'
    foreach ($bad in '18446744073709551615','18446744073709551616','-1','1.5','') {
        Assert-True ((Check $bad) -ne 0) 'Accepted invalid or excessive size'
    }
    Pass 'insufficient disk space, overflow and malformed byte counts'
    foreach ($bad in ([IO.Path]::GetPathRoot($root)), $env:SystemRoot, $env:USERPROFILE,
            '\\server\share', "\\?\$root", "$root\.", "$root\..", "$root\", "$root.", '.','') {
        Assert-True ((Check '1' $bad) -ne 0) 'Accepted unsafe path'
    }
    Pass 'wrong location, roots, UNC, device, relative and noncanonical paths'
    $attr = [IO.File]::GetAttributes($root)
    try {
        [IO.File]::SetAttributes($root, $attr -bor [IO.FileAttributes]::ReadOnly)
        Assert-True ((Check) -ne 0) 'Read-only directory accepted'
    } finally { [IO.File]::SetAttributes($root, $attr) }
    $acl = Get-Acl -LiteralPath $root
    $deny = [Security.AccessControl.FileSystemAccessRule]::new(
        [Security.Principal.WindowsIdentity]::GetCurrent().User, 'Delete', 'Deny')
    try {
        $restricted = Get-Acl -LiteralPath $root
        $restricted.AddAccessRule($deny)
        Set-Acl -LiteralPath $root -AclObject $restricted
        Assert-True ((Check) -ne 0) 'Denied ACL accepted'
    } finally { Set-Acl -LiteralPath $root -AclObject $acl }
    Assert-True ((Check) -eq 0) 'Could not recover original permissions'
    Pass 'read-only directory and denied DELETE permission'
    [IO.File]::WriteAllText("$root\install-mode.txt", 'installed')
    Assert-True ((Check) -ne 0) 'Installed location accepted'
    [IO.File]::WriteAllText("$root\install-mode.txt", 'portable')
    [IO.File]::WriteAllText("$root\unknown.txt", 'private')
    Add-Content -LiteralPath "$root\release-files.txt" -Value 'unknown.txt' -Encoding ascii
    Assert-True ((Check) -ne 0) 'Locally expanded allowlist accepted'
    [IO.File]::Delete("$root\unknown.txt")
    Assert-True ((Check) -ne 0) 'Corrupt installed manifest accepted'
    Copy-Item -LiteralPath $manifest -Destination $root -Force
    [IO.Directory]::CreateDirectory("$root\extra") | Out-Null
    Assert-True ((Check) -ne 0) 'Extra directory accepted'
    [IO.Directory]::Delete("$root\extra")
    Pass 'installed marker, edited allowlist, extra file and empty extra directory'
    Move-Item -LiteralPath "$root\data" -Destination "$base\other-data"
    New-Item -ItemType Junction -Path "$root\data" -Target "$base\other-data" | Out-Null
    try {
        Assert-True ((Check) -ne 0) 'Junction accepted'
    } finally { [IO.Directory]::Delete("$root\data") }
    Move-Item -LiteralPath "$base\other-data" -Destination "$root\data"
    New-Item -ItemType HardLink -Path "$base\linked" -Target "$root\data\app.so" | Out-Null
    Assert-True ((Check) -ne 0) 'Hardlink accepted'
    [IO.File]::Delete("$base\linked")
    Assert-True ((Check) -eq 0) 'Expected original payload after link tests'
    Pass 'reparse point and hard link in otherwise valid payload'

    foreach ($bad in 'pid','source','backup-path','target','launch','mode','duplicate','missing','protocol','manifest','extra','backup','ready') {
        Make-Case "invalid-$bad"
        $old = Run "$root\$player" @('--hold') -Async
        $options = @{oldPid = $old.Id}
        switch ($bad) {
            'pid' { $options.oldPid = $PID }
            'source' { $options.source = "$stage\..\new" }
            'backup-path' { $options.destination = "$base\outside" }
            'target' { $options.target = '2.9.00' }
            'launch' { $options.launch = '..\SealPlayer.exe' }
            'mode' { [IO.File]::WriteAllText("$fresh\install-mode.txt", 'installed') }
            'duplicate' { Copy-Item -LiteralPath "$root\$player" -Destination $fresh -Force; $options.target = '2.8.0' }
            'missing' { [IO.File]::Delete("$fresh\data\app.so") }
            'protocol' { Copy-Item -LiteralPath "$root\$player" -Destination "$fresh\$helper" -Force }
            'manifest' { [IO.File]::WriteAllText("$fresh\release-files.txt", 'SealPlayer.exe') }
            'extra' { [IO.File]::WriteAllText("$stage\private", 'secret') }
            'backup' { [IO.Directory]::CreateDirectory($backup) | Out-Null }
            'ready' { [IO.File]::WriteAllText($ready, 'stale') }
        }
        $rejected = Apply @options
        Assert-True ($rejected.WaitForExit(10000) -and $rejected.ExitCode -ne 0) "Accepted $bad"
        if ($bad -eq 'ready') { Assert-True ([IO.File]::ReadAllText($ready) -eq 'stale') 'Replaced stale marker' }
        else { Assert-True (!(Test-Path -LiteralPath $ready)) "Signalled ready for $bad" }
        Assert-True (!$old.HasExited) "Player exited for $bad"
        Exit-Old
        Check-Version $root 8
        Check-Data
    }
    Pass 'pre-ready rejections for PID, source, backup path, version, launch name, mode, downgrade, missing file, protocol, manifest, stage extras and collisions'

    Make-Case 'children'
    Begin-Update 'crash' '--family'
    Exit-Old
    Start-Sleep -Milliseconds 600
    Assert-True (!$apply.HasExited -and !(Test-Path -LiteralPath $backup)) 'Swapped before child exited'
    [IO.File]::WriteAllText("$base\release", '')
    Assert-True ($apply.WaitForExit(15000) -and $apply.ExitCode -ne 0) 'Failed to detect startup crash'
    Check-Recovery
    Pass 'bounded descendant wait, immediate new-player exit, rollback and old restart'

    Make-Case 'launch-denied'
    $acl = Get-Acl -LiteralPath "$fresh\$player"
    $deny = [Security.AccessControl.FileSystemAccessRule]::new(
        [Security.Principal.WindowsIdentity]::GetCurrent().User, 'ExecuteFile', 'Deny')
    try {
        $restricted = Get-Acl -LiteralPath "$fresh\$player"
        $restricted.AddAccessRule($deny)
        Set-Acl -LiteralPath "$fresh\$player" -AclObject $restricted
        Begin-Update
        Exit-Old
        Assert-True ($apply.WaitForExit(20000) -and $apply.ExitCode -ne 0) 'New exe unexpectedly launched'
        Check-Recovery
        Assert-True ((Get-Content -LiteralPath $log) -contains 'launch_new 5') 'Expected CreateProcess failure'
    } finally {
        if (Test-Path -LiteralPath "$fresh\$player") { Set-Acl -LiteralPath "$fresh\$player" -AclObject $acl }
    }
    Pass 'new executable denied execution after exchange, rollback and restart'

    Make-Case 'occupied'
    Begin-Update
    $held = [IO.File]::Open("$root\flutter_windows.dll", 'Open', 'Read', 'None')
    try {
        Exit-Old
        Assert-True ($apply.WaitForExit(15000) -and $apply.ExitCode -ne 0) 'Did not stop on locked DLL'
        Assert-True (!(Test-Path -LiteralPath $backup)) 'Swapped with locked DLL'
    } finally { $held.Dispose() }
    Check-Recovery
    Pass 'exclusive DLL lock times out before exchange'

    Make-Case 'second-rename'
    Begin-Update
    # A process holding new as its working directory denies the second
    # rename. Both directory names must remain visible to outside readers.
    $holder = [Diagnostics.ProcessStartInfo]::new()
    $holder.FileName = "$work\players\Release\old.exe"
    $holder.WorkingDirectory = $fresh
    $holder.UseShellExecute = $false
    $holder.CreateNoWindow = $true
    $holder.Arguments = '--hold'
    $blocker = [Diagnostics.Process]::Start($holder)
    $pending.Add($blocker)
    Exit-Old
    $deadline = [datetime]::UtcNow.AddSeconds(15)
    while (!$apply.HasExited -and [datetime]::UtcNow -lt $deadline) {
        Assert-True ([IO.Directory]::Exists($root) -and [IO.Directory]::Exists($fresh)) 'Exposed partial swap'
        Start-Sleep -Milliseconds 25
    }
    Assert-True ($apply.HasExited -and $apply.ExitCode -ne 0) 'Second rename unexpectedly succeeded'
    Assert-True ((Get-Content -LiteralPath $log) -match '^rename_in ') 'Expected second rename failure'
    $blocker.Kill()
    Check-Recovery
    Pass 'second rename blocked, transaction discarded and old player restarted'

    Make-Case 'late-backup'
    Begin-Update
    [IO.Directory]::CreateDirectory($backup) | Out-Null
    [IO.File]::WriteAllText("$backup\private", 'preserve')
    Exit-Old
    Assert-True ($apply.WaitForExit(10000) -and $apply.ExitCode -ne 0) 'Replaced occupied backup'
    Wait-For { Test-Path -LiteralPath "$base\restarted" } 'old player restart'
    Assert-True ([IO.File]::ReadAllText("$backup\private") -ceq 'preserve') 'Removed unrelated backup data'
    Check-Version $root 8
    Pass 'late backup conflict preserves unrelated content and restarts old version'

    Make-Case 'kill-before'
    Begin-Update
    $duplicate = Apply $old.Id
    Assert-True ($duplicate.WaitForExit(5000) -and $duplicate.ExitCode -ne 0) 'Concurrent updater admitted'
    $apply.Kill()
    Exit-Old
    Check-Recovery
    Pass 'concurrent apply rejected, forced termination after ready before exchange'

    Make-Case 'kill-after'
    Begin-Update 'hang'
    Exit-Old
    Wait-For { Test-Path -LiteralPath "$base\launched" } 'trial launch'
    Check-Version $root 9
    Check-Version $backup 8
    $apply.Kill()
    Check-Recovery
    Pass 'forced termination after exchange during hung trial, watchdog restarts old player'

    Make-Case 'kill-guard'
    Begin-Update 'hang'
    Exit-Old
    Wait-For { Test-Path -LiteralPath "$base\launched" } 'guarded trial launch'
    $guard = @(Get-Process -Name SealPlayerUpdater | Where-Object {
        $_.Path -eq "$stage\$helper" -and $_.Id -ne $apply.Id
    })
    Assert-True ($guard.Count -eq 1) 'No unique watchdog in the isolated stage'
    $guard[0].Kill()
    Assert-True ($apply.WaitForExit(15000) -and $apply.ExitCode -ne 0) 'Lost watchdog unnoticed'
    Check-Recovery
    Pass 'forced termination of monitor during trial aborts update safely'

    Make-Case 'player-timeout'
    Begin-Update
    Assert-True ($apply.WaitForExit(38000) -and $apply.ExitCode -ne 0) 'No timeout for running player'
    Assert-True (!$old.HasExited -and !(Test-Path -LiteralPath $backup)) 'Moved or killed live player'
    Check-Version $root 8
    Exit-Old
    Pass 'old player exit timeout preserves running process and old tree'

    Make-Case 'startup-timeout'
    Begin-Update 'hang'
    Exit-Old
    Assert-True ($apply.WaitForExit(57000) -and $apply.ExitCode -ne 0) 'No timeout for first frame'
    Check-Recovery
    Pass 'hung new player terminated after startup deadline, restored and relaunched old player'
} finally {
    foreach ($proc in $pending) {
        if (!$proc.HasExited) { $proc.Kill() }
        $proc.Dispose()
    }
    Write-Host "$passed passed. Report: $report"
}
