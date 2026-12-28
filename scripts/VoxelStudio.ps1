[CmdletBinding()]
param([switch]$Test, [switch]$Play, [switch]$Deploy, [switch]$Restore, [string]$SteamPath, [switch]$FellBeast, [switch]$Dwarves, [switch]$MonsterSkins)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\windows\Common.ps1"
$studio = "$BaronyDev\VoxelStudio"
$runtime = "$BaronyDev\runtime-voxel"
$exe = "$studio\VoxelStudio.exe"
$creature = 'goblin'
$project = 'UrukHai'
$room = 'voxelstudio'
$sprite = 36
$parts = 'Head','Torso','ArmLeft','ArmRight','ArmLeftBent','ArmRightBent','LegLeft','LegRight','Head_F','Torso_F','LegLeft_F','LegRight_F'
if ($FellBeast) {
    $exe = "$studio\FellBeastStudio.exe"
    $creature = 'cockatrice'
    $project = 'FellBeast'
    $room = 'fellbeast'
    $sprite = 90
    $parts = 'Head','Torso','ArmLeft','ArmRight','WingLeft','WingRight','LegLeft','LegRight'
}
if ($Dwarves) {
    if ($FellBeast) { throw 'Select one studio project.' }
    $exe = "$studio\DwarfStudio.exe"
    $room = 'dwarves'
    $common = 'Head','Torso','ArmLeft','ArmRight','LegLeft','LegRight'
    $sets = @(
        @{ Creature='shopkeeper'; Project='DwarfMerchant'; Parts=$common }
        @{ Creature='automaton'; Project='DwarfGuard'; Parts=$common+@('ArmLeftBent','ArmRightBent','Head_F') }
    )
} else {
    $sets = @(@{ Creature=$creature; Project=$project; Parts=$parts })
}
if ($MonsterSkins) {
    if ($FellBeast -or $Dwarves -or $Play -or $Deploy -or $Restore) {
        throw 'The monster skin editor supports interactive editing and -Test only.'
    }
    $exe = "$studio\MonsterSkinStudio.exe"
    $sets = @()
    $skinRoot = Join-Path (Split-Path $BaronyRoot) 'Barony-Content\game\models\monster_skins'
    Assert-BaronyDirectory $skinRoot
    if (!(Test-Path -LiteralPath "$skinRoot\0.vox")) { throw "Missing monster skins in $skinRoot" }
}
function Get-VoxelFilename([string]$Creature,[string]$Part) {
    if ($Creature -ne 'goblin') { return "${Creature}_$($Part.ToLowerInvariant().Replace('_f','_F')).vox" }
    return "Goblin$Part.vox"
}

# Small v2.0 LMP room. The eastern island keeps the model in view across a gap.
function Write-VoxelRoom([string]$Path) {
    $stream = [IO.MemoryStream]::new()
    $writer = [IO.BinaryWriter]::new($stream)
    try {
        $header = 'BARONY LMPV2.0' + 'Voxel Studio'.PadRight(32,[char]0) + 'Workshop'.PadRight(32,[char]0)
        $writer.Write([Text.Encoding]::ASCII.GetBytes($header))
        $writer.Write([int]12)
        $writer.Write([int]11)
        for ($x=0; $x -lt 12; $x++) {
            for ($y=0; $y -lt 11; $y++) {
                $edge = $x -lt 2 -or $x -gt 9 -or $y -lt 2 -or $y -gt 8
                $island = $x -eq 7 -and $y -eq 5
                $floor = if (!$FellBeast -and !$Dwarves -and $x -ge 6 -and !$edge -and !$island) { 0 } else { 4 }
                $wall = if ($edge) { 12 } else { 0 }
                $writer.Write([int]$floor)
                $writer.Write([int]$wall)
                $writer.Write([int]8)
            }
        }
        $startX = if ($FellBeast) { 4 } else { 5 }
        $entities = @(@(1,$startX,5),@($sprite,7,5),@(5,5,2),@(7,5,8),@(6,9,4),@(6,9,6))
        if ($Dwarves) {
            $entities = @(@(1,4,5),@(35,7,4),@(93,7,6),@(5,6,2),@(7,6,8),@(6,9,4),@(6,9,6))
        }
        $writer.Write([int]$entities.Count)
        foreach ($entry in $entities) {
            $writer.Write([int]$entry[0])
            if ($entry[0] -in @($sprite,35,93)) {
                # files.cpp loadMap v2.0 monster payload. Zero slots prevent random hats and ranged gear.
                $writer.Write([int]0)
                $writer.Write([byte[]]::new(128))
                foreach ($stat in 60,60,60,10,10,1,0,1,0,10,0,1,0) { $writer.Write([int]$stat) }
                $writer.Write([byte[]]::new((12+96)*4))
                $flags = [byte[]]::new(32*4)
                $flags[21*4] = 1 # STAT_FLAG_DISABLE_MINIBOSS
                if ($FellBeast -or $Dwarves) {
                    $flags[0] = 1 # Stationary NPC in the display room
                    $flags[20*4] = 1 # MONSTER_FORCE_PLAYER_ALLY
                }
                $writer.Write($flags)
            }
            $writer.Write([int]($entry[1]*16))
            $writer.Write([int]($entry[2]*16))
        }
        $writer.Flush()
        [IO.File]::WriteAllBytes($Path,$stream.ToArray())
    } finally { $writer.Dispose(); $stream.Dispose() }
}

function Invoke-VoxelStudio {
    foreach ($dir in $BaronyDev,$studio) { Assert-BaronyDirectory $dir }
    [void][IO.Directory]::CreateDirectory($studio)
    foreach ($set in $sets) {
        Assert-BaronyDirectory "$studio\$($set.Project)"
        $stock = "$BaronyDev\runtime-fmod\models\creatures\$($set.Creature)"
        if (!(Test-Path "$stock\$(Get-VoxelFilename $set.Creature Head)")) { throw 'Prepare runtime-fmod with Sync.ps1 first.' }
    }
    $sources = Get-ChildItem "$PSScriptRoot\voxel\*.cs" -File
    # A running editor owns its executable. Use that same build for its play button.
    $editorOpen = $Play -and (Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension($exe)) -ErrorAction SilentlyContinue |
        Where-Object Path -eq $exe)
    if (!$editorOpen -and (!(Test-Path $exe) -or ($sources | Where-Object LastWriteTimeUtc -gt (Get-Item $exe).LastWriteTimeUtc))) {
        $compiler = "$env:windir\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
        & $compiler /nologo /target:winexe /optimize+ "/out:$exe" $sources.FullName
        if ($LASTEXITCODE) { throw 'Studio build failed. Close the editor before rebuilding.' }
    }
    if (!($Test -or $Play -or $Deploy -or $Restore)) {
        Start-Process -FilePath $exe -WorkingDirectory $studio
        return
    }
    $checks = if ($Test) { '--test','--test-ui' } else { '--validate' }
    if ($Dwarves) { $checks = @($checks) + @($checks | ForEach-Object { "$_ --guard" }) }
    foreach ($mode in $checks) {
        $check = Start-Process $exe -ArgumentList $mode -WindowStyle Hidden -PassThru -Wait
        if ($check.ExitCode) { throw "Validation failed. See $studio\test-error.txt" }
    }
    Write-Host "Validated native parts and preview in $studio"
    if (!($Play -or $Deploy -or $Restore)) { return }
    Assert-BaronyStopped $runtime
    if (!(Test-Path "$runtime\.voxel-ready")) {
        & "$PSScriptRoot\Sync.ps1" -VoxelStudio -SteamPath $SteamPath
        Set-Content "$runtime\.voxel-ready" -Value 'Isolated FMOD test runtime' -Encoding ascii
    }
    foreach ($dir in "$runtime\models","$runtime\models\creatures","$runtime\maps") {
        Assert-BaronyDirectory $dir
    }
    $manifest = Get-Content "$runtime\models\models.txt"
    $copies = @{}
    $partCount = 0
    foreach ($set in $sets) {
        $kind = $set.Creature
        $id = $set.Project
        $target = "$runtime\models\creatures\$kind"
        Assert-BaronyDirectory $target
        foreach ($part in $set.Parts) {
            $name = Get-VoxelFilename $kind $part
            if ($manifest -cnotcontains "models/creatures/$kind/$name") { throw "Missing index for $name" }
            $src = if ($Restore) { "$BaronyDev\runtime-fmod\models\creatures\$kind\$name" } else { "$studio\$id\$id$part.vox" }
            $copies["$target\$name"] = $src
            $partCount++
            # Seasonal files take precedence over the base model even with a fresh cache.
            if ($kind -eq 'shopkeeper') {
                foreach ($season in 'merry','scarony') {
                    $relative = "themes\$season\models\creatures\$kind"
                    if (!(Test-Path -LiteralPath "$runtime\$relative\$name")) { continue }
                    $folder = $runtime
                    foreach ($segment in $relative.Split('\')) {
                        $folder = Join-Path $folder $segment
                        Assert-BaronyDirectory $folder
                    }
                    $copies["$folder\$name"] = if ($Restore) { "$BaronyDev\runtime-fmod\$relative\$name" } else { $src }
                }
            }
        }
    }
    foreach ($name in 'barony.exe','fmod.dll') {
        $copies["$runtime\$name"] = "$BaronyDev\build-fmod\Release\$name"
    }
    foreach ($dst in $copies.Keys) {
        if (!(Test-Path -LiteralPath $copies[$dst] -PathType Leaf)) { throw "Missing $($copies[$dst])" }
        if ((Get-Item -LiteralPath $dst -Force -ErrorAction SilentlyContinue).Attributes -band [IO.FileAttributes]::ReparsePoint) {
            throw "Unexpected link at $dst"
        }
    }
    foreach ($dst in $copies.Keys) {
        Copy-Item -LiteralPath $copies[$dst] -Destination $dst -Force
        if ((Get-FileHash $dst).Hash -ne (Get-FileHash $copies[$dst]).Hash) { throw "Verification failed for $dst" }
    }
    if (Test-Path "$runtime\models.cache") {
        Move-Item -LiteralPath "$runtime\models.cache" -Destination "$studio\previous.cache" -Force
    }
    Write-VoxelRoom "$runtime\maps\$room.lmp"
    Write-Host "Verified $partCount model parts and $($copies.Count-2-$partCount) seasonal overrides for $room"
    if ($Play) {
        Start-Process -FilePath "$runtime\barony.exe" -WorkingDirectory $runtime -ArgumentList '-windowed','-size=1280x720',"-map=$room",'-quickstart=barbarian'
    }
}
try { Invoke-VoxelStudio } catch {
    if ($Play) {
        Add-Type -AssemblyName System.Windows.Forms
        [void][Windows.Forms.MessageBox]::Show($_.Exception.Message,'Voxel Studio')
    }
    throw
}
