[CmdletBinding()]
param([string]$SteamPath, [string]$FmodRoot, [switch]$Fallback, [switch]$Prepared)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\windows\Common.ps1"

function Assert-MatchingFiles([string]$Source, [string]$Copy) {
    if ((Get-FileHash -LiteralPath $Source).Hash -ne (Get-FileHash -LiteralPath $Copy).Hash) {
        throw "Files differ: $Source and $Copy"
    }
}

$tools = Get-BaronyTools
$game = Find-BaronyGame $SteamPath
Write-Host "PASS: MSVC $($tools.Toolset), CMake, Windows SDK and Barony at $game"
if (!$Fallback) {
    $sdk = Find-BaronyFmod $tools $FmodRoot
    Write-Host "PASS: FMOD Core 2.02.14 x64 at $($sdk.Root)"
}
& "$PSScriptRoot\Test-Content.ps1"
if (!$Prepared) { return }

$runtime = if ($Fallback) { "$BaronyDev\runtime" } else { "$BaronyDev\runtime-fmod" }
$build = if ($Fallback) { "$BaronyDev\build" } else { "$BaronyDev\build-fmod" }
foreach ($name in 'Build.ps1','Launch.ps1','Sync.ps1') {
    Assert-MatchingFiles "$PSScriptRoot\windows\entrypoints\$name" "$BaronyDev\$name"
}
Assert-MatchingFiles "$build\Release\barony.exe" "$runtime\barony.exe"
Assert-BaronyX64 $tools "$runtime\barony.exe"
foreach ($name in 'maps\start.lmp','items\items.json','physfs.dll','libpng16.dll','glew32.dll','zlib.dll','zlib1.dll') {
    Assert-MatchingFiles "$game\$name" "$runtime\$name"
}
foreach ($name in 'SDL2','SDL2_net','SDL2_image','SDL2_ttf') { Assert-BaronyX64 $tools "$runtime\$name.dll" }
if (!$Fallback) {
    Assert-MatchingFiles $sdk.Dll "$runtime\fmod.dll"
    $content = & "$PSScriptRoot\Validate-Content.ps1"
    $target = "$runtime\$($content.RelativePath)"
    if (Test-Path -LiteralPath $target) { throw "Unexpected runtime override: $target" }
    Write-Host "PASS: package $($content.Version) validated for direct mounting."
}
Write-Host "PASS: checked launch shortcuts, Release executable, DLLs and sample assets in $runtime"