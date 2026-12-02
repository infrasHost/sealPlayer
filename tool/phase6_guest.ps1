#Requires -Version 5.1
# Run only inside a disposable, disconnected VMware Windows test guest.
[CmdletBinding()]param([switch]$RunInstallTest, [switch]$AllowExisting)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$dist=$PSScriptRoot
$lines=New-Object Collections.Generic.List[string]
function Record([string]$text){ $lines.Add($text); Write-Host $text }
function Fingerprint([string[]]$values){
    $sha=[Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes(($values -join "`n")))).Replace('-','').ToLowerInvariant() } finally {$sha.Dispose()}
}
$stage='isolation'; $rc=2
try {
    if ($AllowExisting -and $RunInstallTest) { throw 'gate' }
    $machine=Get-CimInstance Win32_ComputerSystem
    $os=Get-CimInstance Win32_OperatingSystem
    if ("$($machine.Manufacturer) $($machine.Model)" -notmatch 'VMware' -or $env:PROCESSOR_ARCHITECTURE -ne 'AMD64' -or $os.ProductType -ne 1) { throw 'gate' }
    $build=[int]$os.BuildNumber
    if($build -ne 17763 -and $build -lt 22000){throw 'gate'}
    if (@(Get-NetAdapter | Where-Object Status -eq 'Up').Count -or @(Get-NetRoute | Where-Object DestinationPrefix -in '0.0.0.0/0','::/0').Count){throw 'gate'}
    Record "PASS VMware Windows client x64 build $build; no active adapters/default routes. Snapshot must be confirmed manually."
    $stage='clean guest'; $sub='Software\Microsoft\Windows\CurrentVersion\Uninstall\{8D3B2E5A-7C41-4F0B-9A6E-3C1D5B7E2F90}_is1'
    if (!$AllowExisting) {
        if((Test-Path "HKCU:\$sub") -or (Test-Path "HKLM:\$sub") -or (Test-Path "HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\{8D3B2E5A-7C41-4F0B-9A6E-3C1D5B7E2F90}_is1") -or (Test-Path "$env:APPDATA\infrasHost\Seal Player") -or (Test-Path "$env:TEMP\SealPlayerImages") -or (Get-Process -Name SealPlayer,mihomo -ErrorAction SilentlyContinue)){throw 'gate'}
        Record 'PASS clean installation/data/process checks'
    } else { Record 'NOTE after-run comparison only; no install test allowed' }
    $stage='package hashes'; $name='SealPlayer-2.2.0-windows-x64'
    $sums=@{}; foreach($line in (Get-Content -LiteralPath "$dist\SHA256SUMS.txt")){
        if($line -notmatch '^([0-9a-fA-F]{64})  ([A-Za-z0-9._-]+)$' -or $sums.ContainsKey($Matches[2])){throw 'manifest'}
        $sums[$Matches[2]]=$Matches[1]
    }
    foreach($file in "$name-setup.exe","$name.zip"){
        $h=(Get-FileHash -LiteralPath "$dist\$file").Hash
        if ($h -ne $sums[$file]) {throw 'hash'};Record "PASS $file $h"
    }
    $old='SealPlayer-2.1.1-windows-x64-setup.exe'
    if((Get-FileHash -LiteralPath "$dist\$old").Hash -ne '111fc290c812fa1c7872aa177ae878992fb2e239021d5f2cb308b61c689c0a53'){throw 'old installer hash'}
    Record 'PASS archived 2.1.1 installer SHA-256'
    $stage='installer identity';$v=(Get-Item -LiteralPath "$dist\$name-setup.exe").VersionInfo
    # Inno pads version resource strings with trailing ASCII spaces.
    if($v.CompanyName.TrimEnd([char]32) -cne 'infrasHost' -or $v.ProductName.TrimEnd([char]32) -cne 'Seal Player' -or "$($v.ProductMajorPart).$($v.ProductMinorPart).$($v.ProductBuildPart)" -ne '2.2.0'){throw 'resource'}
    $stage='portable contents';Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive=[IO.Compression.ZipFile]::OpenRead("$dist\$name.zip")
    try {
        $names=@($archive.Entries | ForEach-Object {$_.FullName.Replace('\','/')} | Where-Object { $_ -notlike '*/' })
        if(Compare-Object (Get-Content -LiteralPath "$dist\release-files.txt") $names){throw 'manifest'}
        Record "PASS portable file allowlist ($($names.Count) files), installer version resource"
    }finally{$archive.Dispose()}
    $stage='system baseline'
    function Baseline {
        $values=Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
        $settings=foreach($k in 'ProxyEnable','ProxyServer','ProxyOverride','AutoConfigURL','AutoDetect'){ $v=$values.PSObject.Properties[$k]; if ($v){"${k}=$($v.Value)"}else{"${k}=<absent>"} }
        $winhttp=@(& netsh.exe winhttp show proxy); if($LASTEXITCODE){throw 'netsh'}
        $dns=@(Get-DnsClientServerAddress | Sort-Object InterfaceIndex,AddressFamily | ForEach-Object {"$($_.InterfaceIndex):$($_.AddressFamily):$($_.ServerAddresses -join ',')"})
        $services=@(Get-CimInstance Win32_Service | Sort-Object Name | ForEach-Object {$_.Name})
        $drivers=@(Get-CimInstance Win32_SystemDriver | Sort-Object Name | ForEach-Object {$_.Name})
        $fw=@(Get-NetFirewallRule | Sort-Object Name | ForEach-Object {"$($_.Name):$($_.Enabled):$($_.Action)"})
        foreach($k in 'settings','winhttp','dns','services','drivers','fw'){ "$k $(Fingerprint (Get-Variable -Name $k -ValueOnly))" }
    }
    $before=@(Baseline);foreach($line in $before){Record "BASE $line"}
    if($RunInstallTest){
        $stage='current-user install/uninstall'; & "$dist\test_install.ps1" -Dist $dist -Version '2.2.0' | Out-Null
        Record 'PASS silent current-user install, file hashes match ZIP, uninstall'
        $after=@(Baseline);if(Compare-Object $before $after){throw 'baseline'};Record 'PASS baseline fingerprints unchanged after install/uninstall'
    }else{Record 'UNTESTED installation/uninstallation (preflight only)'}
    Record 'UNTESTED manual: clean startup, OOBE modes, upgrade, playback, panel, tray, uninstall data retention/deletion. Record individually.'
    Record 'RESULT automatic checks passed; manual acceptance pending';$rc=0
} catch { Record "BLOCKED/FAIL: $stage. No subsequent check is a pass." }
$report=Join-Path $dist ('RESULT-PHASE6-'+[Guid]::NewGuid().ToString('N').Substring(0,8)+'.txt');[IO.File]::WriteAllLines($report,$lines);exit $rc
