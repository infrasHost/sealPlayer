# Distinguish app-local, API-set and system DLLs. This is not a Win10 compatibility test.
param([Parameter(Mandatory)][string]$Payload, [Parameter(Mandatory)][string]$Dumpbin)
$ErrorActionPreference = 'Stop'
foreach ($file in 'msvcp140.dll','vcruntime140.dll','vcruntime140_1.dll','vulkan-1.dll') {
    if (!(Test-Path -LiteralPath "$Payload\$file" -PathType Leaf)) { throw "Missing app-local dependency: $file" }
}
$version = (Get-Item -LiteralPath "$Payload\SealPlayer.exe").VersionInfo
if ($version.ProductName -ne 'Seal Player' -or $version.CompanyName -ne 'infrasHost' -or $version.ProductMajorPart -ne 2 -or $version.ProductMinorPart -ne 1 -or $version.ProductBuildPart -ne 1) { throw 'Wrong executable version resource' }
$images = Get-ChildItem $Payload -File | Where-Object Extension -in '.dll','.exe'
foreach ($image in $images) {
    $imports = & $Dumpbin /nologo /dependents $image.FullName
    if ($LASTEXITCODE) { throw "Cannot inspect $($image.Name)" }
    foreach ($line in $imports) {
        if ($line -notmatch '^\s+([\w.-]+\.dll)\s*$') { continue }
        $dll = $Matches[1]
        if ($dll -match '^(api|ext)-ms-' -or (Test-Path -LiteralPath "$Payload\$dll")) { continue }
        if ($image.Name -eq 'dartjni.dll' -and $dll -eq 'jvm.dll') {
            # Optional JNI native asset, not a runner/plugin dependency. Verify launch without JVM separately.
            Write-Host 'Optional JNI bridge imports jvm.dll'; continue
        }
        if (!(Test-Path -LiteralPath "$env:SystemRoot\System32\$dll")) { throw "Unresolved import: $($image.Name) -> $dll" }
    }
}
Write-Host "PE dependencies checked: $($images.Count) images"
