param(
    [Parameter(Mandatory=$true)][ValidateSet('Install','Uninstall')][string]$Action,
    [string]$GameRoot
)
$ErrorActionPreference = 'Stop'
$exeName = 'ProjectWingman-Win64-Shipping.exe'
if ($GameRoot) {
    $candidate = (Get-Item -LiteralPath $GameRoot).FullName
    $candidates = @($candidate)
} else {
    # Accept an extracted setup folder within the game tree, or its contents
    # copied directly into the game root or Win64 directory.
    $directory = Get-Item -LiteralPath $PSScriptRoot
    $candidates = @(while ($directory) {
        $directory.FullName
        $directory = $directory.Parent
    })
}
$bin = $null
foreach ($candidate in $candidates) {
    foreach ($path in @($candidate, (Join-Path $candidate 'ProjectWingman\Binaries\Win64'))) {
        if (Test-Path -LiteralPath (Join-Path $path $exeName) -PathType Leaf) {
            $bin = $path
            break
        }
    }
    if ($bin) { break }
}
if (!$bin) { throw 'Place the setup folder in the Project Wingman game directory, or drag the game directory onto the .cmd file.' }
$exe = Join-Path $bin $exeName
if (Get-Process -Name 'ProjectWingman-Win64-Shipping' -ErrorAction SilentlyContinue | Where-Object Path -eq $exe) {
    throw 'Close this copy of Project Wingman before changing its mods.'
}
$payload = Join-Path $PSScriptRoot 'payload'
$name = 'YawAutoPilotHUD'
$mod = "Mods\$name"
$modFiles = @("$mod\Scripts\main.lua","$mod\enabled.txt")
$loaderFiles = @('UE4SS-settings.ini','Mods\mods.txt','UE4SS.dll','dwmapi.dll')
$receipt = Join-Path $bin "$name.install.json"
$mutex = [Threading.Mutex]::new($false,'Local\ProjectWingmanModSetup')
try { $locked = $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $locked = $true }
if (!$locked) { $mutex.Dispose(); throw 'Another Project Wingman mod installer is running.' }
function Hash-File($path) { (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash }
function Remove-EmptyParents {
    foreach ($sub in @("$mod\Scripts",$mod,'Mods')) {
        $path = Join-Path $bin $sub
        if ((Test-Path -LiteralPath $path -PathType Container) -and !@(Get-ChildItem -LiteralPath $path -Force).Count) {
            [IO.Directory]::Delete($path)
        }
    }
}
try {
    if (Test-Path -LiteralPath $receipt) {
        $state = Get-Content -LiteralPath $receipt -Raw | ConvertFrom-Json
        if ($state.format -ne 1) { throw 'Unsupported installation receipt.' }
        foreach ($item in $state.owned) {
            if (($modFiles + $loaderFiles) -notcontains $item.name -or $item.sha256 -notmatch '^[a-fA-F0-9]{64}$') { throw 'Invalid installation receipt.' }
        }
    } else { $state = $null }

    if ($Action -eq 'Uninstall') {
        if (!$state) { Write-Host "$name has no installation receipt."; return }
        $modsDir = Join-Path $bin 'Mods'
        $list = Join-Path $bin 'Mods\mods.txt'
        $otherMods = @()
        if (Test-Path -LiteralPath $modsDir) {
            $otherMods = @(Get-ChildItem -LiteralPath $modsDir -Directory | Where-Object Name -ne $name)
        }
        $shared = $otherMods.Count -gt 0 -or ((Test-Path -LiteralPath $list) -and
            @(Get-Content -LiteralPath $list | Where-Object { $_ -match '^\s*(?![;#])[^:;#]+\s*:\s*[01]' -and $_ -notmatch "^\s*${name}\s*:" }).Count -gt 0)
        $kept = @()
        foreach ($item in $state.owned) {
            $path = Join-Path $bin $item.name
            if (!(Test-Path -LiteralPath $path -PathType Leaf)) { continue }
            if ($shared -and $loaderFiles -contains $item.name) { Write-Host "Shared loader retained: $($item.name)"; continue }
            if ((Hash-File $path) -ne $item.sha256) { $kept += $item; Write-Host "Edited file retained: $($item.name)"; continue }
            [IO.File]::Delete($path)
        }
        Remove-EmptyParents
        if ($kept.Count) { Write-Host 'Review retained files before removing the receipt.' }
        else { [IO.File]::Delete($receipt) }
        Write-Host 'Uninstall finished.'
        return
    }

    $modernDll = Join-Path $bin 'ue4ss\UE4SS.dll'
    if (Test-Path -LiteralPath $modernDll) { throw 'A different UE4SS layout is installed. No files changed.' }
    $plan = @()
    foreach ($rel in ($loaderFiles + $modFiles)) {
        $src = Join-Path $payload $rel
        $dst = Join-Path $bin $rel
        $hash = Hash-File $src
        if (Test-Path -LiteralPath $dst) {
            if ($rel -in @('UE4SS-settings.ini','Mods\mods.txt')) { continue }
            if ((Hash-File $dst) -ne $hash) { throw "Existing file differs: $dst" }
        } else { $plan += [pscustomobject]@{name=$rel;sha256=$hash} }
    }
    if ($state -and !$plan.Count) { Write-Host "$name is installed and its payload matches."; return }
    $owned = @()
    if ($state) { $owned = @($state.owned | Where-Object { $plan.name -notcontains $_.name }) }
    $owned += $plan
    $written = @()
    $tmpReceipt = "$receipt.$PID.tmp"
    try {
        $json = @{format=1;owned=@($owned)} | ConvertTo-Json -Depth 4
        [IO.File]::WriteAllText($tmpReceipt,$json)
        foreach ($item in $plan) {
            $dst = Join-Path $bin $item.name
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dst))
            $src = Join-Path $payload $item.name
            [IO.File]::Copy($src,$dst,$false)
            $written += $dst
            if ((Hash-File $dst) -ne $item.sha256) { throw "Copy verification failed: $dst" }
        }
        if ($state) { [IO.File]::Replace($tmpReceipt,$receipt,"$tmpReceipt.bak"); [IO.File]::Delete("$tmpReceipt.bak") }
        else { [IO.File]::Move($tmpReceipt,$receipt) }
    } catch {
        foreach ($dst in $written) { [IO.File]::Delete($dst) }
        Remove-EmptyParents
        throw
    } finally { if ([IO.File]::Exists($tmpReceipt)) { [IO.File]::Delete($tmpReceipt) } }
    Write-Host "$name installed: $bin"
} finally {
    $mutex.ReleaseMutex()
    $mutex.Dispose()
}
