# Local, current-user packaging smoke. Never upgrade or remove an existing install.
param([string]$Dist = "$PSScriptRoot\..\build\dist\2.10.0-candidate", [string]$Version = '2.10.0')
$ErrorActionPreference = 'Stop'
$distPath = (Resolve-Path $Dist).Path
$name = "SealPlayer-$Version-windows-x64"
$key = 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{8D3B2E5A-7C41-4F0B-9A6E-3C1D5B7E2F90}_is1'
foreach ($hive in 'HKCU:','HKLM:') {
    if (Test-Path -LiteralPath "$hive\$key") { throw 'Existing installation: smoke test cancelled' }
}
if (Get-Process -Name SealPlayer -ErrorAction SilentlyContinue) { throw 'Close the player before running the installer smoke' }
$work = (New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid()))).FullName
$install = "$work\installed"
$expected = "$work\zip"
$succeeded = $false
try {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::ExtractToDirectory("$distPath\$name.zip", $expected)
    $setup = Start-Process -Wait -PassThru "$distPath\$name-setup.exe" -ArgumentList "/CURRENTUSER /VERYSILENT /SUPPRESSMSGBOXES /NORESTART /NOICONS /DIR=`"$install`" /LOG=`"$work\install.log`""
    if ($setup.ExitCode) { throw "Installer exit $($setup.ExitCode)" }
    if ((Get-Content "$expected\install-mode.txt" -Raw).Trim() -cne 'portable' -or (Get-Content "$install\install-mode.txt" -Raw).Trim() -cne 'installed') { throw 'Incorrect installation markers' }
    if ((Get-ItemPropertyValue -LiteralPath "HKCU:\$key" -Name InstallLocation).TrimEnd('\') -ne $install) { throw 'Incorrect uninstall registration' }
    $files = @(Get-ChildItem $expected -Recurse -File)
    foreach ($file in $files) {
        $rel = $file.FullName.Substring($expected.Length+1)
        if ($rel -eq 'install-mode.txt') { continue }
        if ((Get-FileHash -LiteralPath $file.FullName).Hash -ne (Get-FileHash -LiteralPath "$install\$rel").Hash) { throw "Installed payload differs: $rel" }
    }
    $uninstall = Start-Process -Wait -PassThru "$install\unins000.exe" -ArgumentList '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART'
    if ($uninstall.ExitCode -or (Test-Path -LiteralPath "$install\SealPlayer.exe") -or (Test-Path -LiteralPath "HKCU:\$key")) { throw 'Uninstall did not remove the test installation' }
    Write-Host "Current-user silent install and uninstall passed; $($files.Count) payload files matched the zip"
    $succeeded = $true
} finally {
    if ($succeeded) { Remove-Item -LiteralPath $work -Recurse -Force }
    else { Write-Warning "Preserved smoke workspace for diagnosis: $work" }
}
