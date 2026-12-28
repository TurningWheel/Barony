[CmdletBinding()]
param([string]$SteamPath, [switch]$Fallback, [switch]$MissingOnly, [switch]$Steamworks, [switch]$VoxelStudio)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\windows\Common.ps1"
$steam = Find-BaronyGame $SteamPath
if ($Steamworks -and $Fallback) { throw 'Choose one runtime profile.' }
$runtime = if ($Steamworks) { "$BaronyDev\runtime-steam" } elseif ($Fallback) { "$BaronyDev\runtime" } else { "$BaronyDev\runtime-fmod" }
if ($Steamworks) { Assert-BaronyDirectory $runtime }
if ($VoxelStudio) {
    if ($Steamworks -or $Fallback) { throw 'Choose one runtime profile.' }
    $runtime = "$BaronyDev\runtime-voxel"
    $MissingOnly = $true
}
Assert-BaronyStopped $runtime
$folders = 'books','data','fonts','images','items','lang','maps','models','music','sound','themes'
$files = @('gamecontrollerdb.txt','npcnames-female.txt','npcnames-male.txt','playernames-female.txt','playernames-male.txt',
           'physfs.dll','libpng16.dll','zlib.dll','zlib1.dll','glew32.dll') | ForEach-Object { "$steam\$_" }
$files += @(Get-ChildItem -LiteralPath $steam -Filter 'LICENSE*.txt' -File | ForEach-Object { $_.FullName })
if ($Steamworks) {
    $files += "$steam\steam_appid.txt"
    $files += 'barony.exe','fmod.dll','steam_api64.dll' | ForEach-Object { "$BaronyDev\build-steam\Release\$_" }
}
$lock = Get-Content -LiteralPath "$PSScriptRoot\windows\dependencies.json" -Raw | ConvertFrom-Json
foreach ($a in $lock.archives) {
    if ($a.name -notlike 'SDL2*') { continue }
    $dll = "$BaronyDev\deps\bin\$($a.name).dll"
    if (!(Test-Path -LiteralPath $dll)) {
        # Support the verified original layout before its first setup refresh.
        $dll = "$BaronyDev\$($a.folder)\lib\x64\$($a.name).dll"
    }
    $files += $dll
}
foreach ($file in $files) {
    if (!(Test-Path -LiteralPath $file -PathType Leaf)) { throw "Missing $file. Run Setup.ps1." }
}
foreach ($dir in $folders) {
    if (!(Test-Path -LiteralPath "$steam\$dir" -PathType Container)) { throw "Missing asset folder $steam\$dir" }
    Assert-BaronyDirectory "$runtime\$dir"
}
[void][IO.Directory]::CreateDirectory($runtime)
# Never follow a directory junction inside an existing destination.
foreach ($dir in $folders) {
    if (Test-Path -LiteralPath "$runtime\$dir") {
        $link = Get-ChildItem -LiteralPath "$runtime\$dir" -Recurse -Force -Attributes ReparsePoint | Select-Object -First 1
        if ($link) { throw "Refusing to sync through a link: $($link.FullName)" }
    }
}
$options = @('/E','/XJ','/R:1','/W:1','/NFL','/NDL','/NJH','/NJS','/XF','gameplaymodifiers.json')
if ($VoxelStudio) { $options += 'models.cache' }
if ($MissingOnly) { $options += '/XC','/XN','/XO' }
Write-Host "Copying selected assets from $steam into $runtime"
foreach ($dir in $folders) {
    & robocopy.exe "$steam\$dir" "$runtime\$dir" @options | Out-Host
    if ($LASTEXITCODE -ge 8) { throw "Asset copy failed for $dir (robocopy $LASTEXITCODE)." }
}
foreach ($file in $files) {
    $dest = Join-Path $runtime ([IO.Path]::GetFileName($file))
    if (Test-Path -LiteralPath $dest) {
        if ($MissingOnly) { continue }
        if ((Get-Item -LiteralPath $dest -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Unexpected link: $dest" }
    }
    Copy-Item -LiteralPath $file -Destination $dest -Force
}
