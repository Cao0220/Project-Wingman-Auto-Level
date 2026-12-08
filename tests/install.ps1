$ErrorActionPreference = 'Stop'
$project = Split-Path $PSScriptRoot -Parent
$expectedScript = (Get-FileHash "$project\YawAutoPilotHUD\Scripts\main.lua").Hash
$r=Join-Path $env:TEMP ('PW-Public-QA-'+[Guid]::NewGuid().ToString('N'))
$root1=Join-Path $r 'Steam Library\Project Wingman'
$bin1=Join-Path $root1 'ProjectWingman\Binaries\Win64'
$bin2=Join-Path $r 'Game & Tools (QA)\ProjectWingman\Binaries\Win64'
foreach($b in @($bin1,$bin2)){
 [void][IO.Directory]::CreateDirectory($b)
 [IO.File]::WriteAllBytes((Join-Path $b 'ProjectWingman-Win64-Shipping.exe'),[byte[]]@())
}
$setupZip = Join-Path $project 'dist\YawAutoPilotHUD-Windows.zip'
$modZip = Join-Path $project 'dist\YawAutoPilotHUD-ModOnly.zip'
Expand-Archive -LiteralPath $setupZip -DestinationPath $root1
$setup=Join-Path $root1 'YawAutoPilotHUD-Setup'
function Assert-Mod($b) {
 if((Get-FileHash "$b\Mods\YawAutoPilotHUD\Scripts\main.lua").Hash -ne $expectedScript){throw 'Wrong flight controller'}
 if(!(Test-Path "$b\Mods\YawAutoPilotHUD\enabled.txt")){throw 'No enabled marker'}
}
function Assert-Install($b) {
 Assert-Mod $b
 foreach($f in @('dwmapi.dll','UE4SS.dll','UE4SS-settings.ini')){if((Get-FileHash (Join-Path $b $f)).Hash -ne (Get-FileHash (Join-Path "$setup\payload" $f)).Hash){throw "Mismatch: $f"}}
 if(!(Test-Path "$b\YawAutoPilotHUD.install.json")){throw 'No receipt'}
}
& "$setup\Install.cmd"
if($LASTEXITCODE){throw 'Drop-folder installation failed'}
Assert-Install $bin1
& "$setup\Install.cmd"
if($LASTEXITCODE){throw 'Repeat installation failed'}
& "$setup\Uninstall.cmd"
if($LASTEXITCODE -or @(Get-ChildItem $bin1).Count -ne 1){throw 'Drop-folder uninstall failed'}
Write-Output 'PASS: folder copied to game root, Install.cmd, repeat install, uninstall'
$root2=Join-Path $r 'Game & Tools (QA)'
[void][IO.Directory]::CreateDirectory("$bin2\Mods\Existing")
[IO.File]::WriteAllText("$bin2\Mods\mods.txt","Existing : 1")
& "$setup\Install.cmd" "$root2"
if($LASTEXITCODE){throw 'Folder argument installation failed'}
Assert-Install $bin2
& "$setup\Uninstall.cmd" "$root2"
if($LASTEXITCODE -or !(Test-Path "$bin2\UE4SS.dll") -or !(Test-Path "$bin2\Mods\Existing") -or [IO.File]::ReadAllText("$bin2\Mods\mods.txt") -ne 'Existing : 1' -or (Test-Path "$bin2\Mods\YawAutoPilotHUD")){throw 'Shared loader or mod handling failed'}
Write-Output 'PASS: drop game folder onto script, preserve existing mod and loader'
Expand-Archive -LiteralPath $modZip -DestinationPath "$bin2\Mods"
Assert-Mod $bin2
Write-Output 'PASS: mod-only extraction into Mods'
