[CmdletBinding()]
param([string]$Probe, [switch]$FixturesOnly, [string]$ContentRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/windows/Common.ps1"
$fixtures = "$BaronyRoot/tests/content"
if (!$Probe) {
    $tools = Get-BaronyTools
    $out = "$BaronyDev\build-probe"
    Assert-BaronyDirectory $out
    & $tools.CMake -S $fixtures -B $out -G 'Visual Studio 18 2026' -A x64 "-DCMAKE_PREFIX_PATH:PATH=$BaronyDev\deps"
    if ($LASTEXITCODE) { throw 'Configure failed. Prepare the Windows dependencies first.' }
    & $tools.CMake --build $out --config Release
    if ($LASTEXITCODE) { throw 'Content probe compilation failed.' }
    $Probe = "$out\Release\content-probe.exe"
    Copy-Item -LiteralPath "$BaronyDev\runtime-fmod\physfs.dll" -Destination "$out\Release" -Force
}
$Probe = (Resolve-Path -LiteralPath $Probe).Path
function Assert-Probe([string]$Root, [int]$Code, [string]$Pattern, [string]$Class) {
    $result = if ($Class) { & $Probe $Root $Class } else { & $Probe $Root }
    if ($LASTEXITCODE -ne $Code -or "$result" -notmatch $Pattern) {
        throw "Native check expected exit $Code and $Pattern, got $LASTEXITCODE and $result"
    }
}
function Assert-Paths([string]$Directory, [string[]]$Files) {
    $opened = @(& $Probe $Directory --files)
    if ($LASTEXITCODE -or $opened.Count -ne $Files.Count -or (Compare-Object $Files $opened -CaseSensitive)) {
        throw "PhysFS could not open the exact launch inventory. Native files: $opened"
    }
}
function New-SyntheticSkins([string]$Directory) {
    [void][IO.Directory]::CreateDirectory($Directory)
    # One occupied voxel plus the 256-entry RGB palette.
    $bytes = New-Object byte[] 781
    $bytes[0] = $bytes[4] = $bytes[8] = 1
    foreach ($slot in 0..67) { [IO.File]::WriteAllBytes("$Directory/$slot.vox",$bytes) }
}
function Test-ContentFolders([string]$Source, [string]$Layout) {
    # Mirror the directory names in a disposable package, including empty authoring folders.
    # Each file has a known path independent of the validator and the engine.
    $expected = @('content.json','game/data/gameplaymodifiers.json','definitions/classes/captain.json','definitions/classes/cook.json')
    [void][IO.Directory]::CreateDirectory("$Layout/definitions/classes")
    [void][IO.Directory]::CreateDirectory("$Layout/game/data")
    Set-Content "$Layout/content.json" $manifest -Encoding ascii
    Set-Content "$Layout/game/data/gameplaymodifiers.json" $globals -Encoding ascii
    Copy-Item "$fixtures/definitions/classes/captain.json","$fixtures/definitions/classes/cook.json" -Destination "$Layout/definitions/classes"
    $index = 0
    foreach ($tree in 'definitions','lua','patches','game') {
        if (!(Test-Path -LiteralPath "$Source/$tree")) { continue }
        foreach ($dir in Get-ChildItem -LiteralPath "$Source/$tree" -Recurse -Directory -Force) {
            $relative = $dir.FullName.Substring($Source.Length + 1).Replace('\','/')
            $id = 'folder_' + (++$index)
            [void][IO.Directory]::CreateDirectory("$Layout/$relative")
            if ($relative -ceq 'game/models/monster_skins') {
                New-SyntheticSkins "$Layout/$relative"
                foreach ($slot in 0..67) { $expected += "$relative/$slot.vox" }
                continue
            }
            $ext = 'json'
            $record = [ordered]@{id=$id;version=1}
            if ($relative -cmatch '^definitions/abilities(/|$)') {
                $script = "lua/abilities/shared/$id.lua"
                [void][IO.Directory]::CreateDirectory("$Layout/lua/abilities/shared")
                Set-Content "$Layout/$script" 'return {}' -Encoding ascii
                $expected += $script
                $record += @{event='class_start';class='wizard';power=1;script=$script}
            }
            $text = switch ($tree) {
                'game' { $ext='txt'; 'asset path test' }
                'lua' { $ext='lua'; 'return {}' }
                default { $record | ConvertTo-Json -Compress }
            }
            $file = "$relative/$id.$ext"
            Set-Content "$Layout/$file" $text -Encoding ascii
            $expected += $file
        }
    }
    $listing = & "$PSScriptRoot/Validate-Content.ps1" -ContentRoot $Layout -WarningAction SilentlyContinue
    if (Compare-Object $expected $listing.Files -CaseSensitive) { throw 'Launcher missed a runtime directory.' }
    Assert-Paths $Layout $expected
    Write-Host "PASS: launcher and PhysFS read samples in all $index runtime subdirectories."
}
$tempRoot = [IO.Path]::GetTempPath()
$root = Join-Path $tempRoot ("Barony-Native-" + [guid]::NewGuid().ToString('N'))
$classes = "$root/definitions/classes"
$globalPath = "$root/game/data/gameplaymodifiers.json"
New-Item -ItemType Directory -Path $classes,"$root/game/data" -Force | Out-Null
try {
    $manifest = '{"enabled":true,"id":"barony-overhaul","version":"0.0.1","base_game":"5.0.2","content_schema":5,"requires_engine_api":3}'
    $globals = '{"version":1}'
    Set-Content "$root/content.json" $manifest -Encoding ascii
    Set-Content $globalPath $globals -Encoding ascii
    Copy-Item "$fixtures/definitions/classes/captain.json","$fixtures/definitions/classes/cook.json" -Destination $classes
    Assert-Probe $root 0 '20 10 3 2 8 5' '--native-abilities'
    Copy-Item "$fixtures/definitions/abilities" -Destination "$root/definitions/abilities" -Recurse
    Assert-Probe $root 0 '34 34 34 34 34 51' '--native-abilities'
    $rally = "$root/definitions/abilities/captain/rally.json"
    $baseRally = Get-Content $rally -Raw
    Set-Content $rally ($baseRally.Replace('"captain_rally_cost": 34','"captain_rally_cost": 0')) -Encoding ascii
    Assert-Probe $root 1 'captain_rally_cost'
    Set-Content $rally $baseRally -Encoding ascii
    Assert-Probe $root 0 '^51 34 iron_spear 16 8$'
    Assert-Probe $root 0 'start 0 0 rally 0 0 ration 1' cook
    $cook = Get-Content "$classes/cook.json" -Raw
    foreach ($bad in '"cook_hp": 0','"cook_hp": false','"cook_hp": 32, "cook_hp": 22') {
        Set-Content "$classes/cook.json" ($cook -replace '"cook_hp": 51',$bad) -Encoding ascii
        Assert-Probe $root 1 'cook_hp|duplicate key'
    }
    Set-Content "$classes/cook.json" $cook -Encoding ascii
    Set-Content $globalPath '{"version":1,"global_xp_award_percent":175}' -Encoding ascii
    Assert-Probe $root 1 'unexpected property'
    Set-Content $globalPath $globals -Encoding ascii
    $skins = "$root/game/models/monster_skins"
    [void][IO.Directory]::CreateDirectory($skins)
    [IO.File]::WriteAllBytes("$skins/1.vox",[byte[]](0))
    Assert-Probe $root 1 'monster_skins/0.vox'
    New-SyntheticSkins $skins
    [IO.File]::WriteAllBytes("$skins/67.vox",[byte[]](0))
    Assert-Probe $root 1 'monster_skins/67.vox'
    New-SyntheticSkins $skins
    Assert-Probe $root 0 'monster_skins/67.vox' '--files'
    $items = "$root/definitions/items/scrolls"
    New-Item -ItemType Directory -Path $items -Force | Out-Null
    $scroll = "$items/scroll_magicmapping.json"
    Set-Content $scroll '{"version":1,"id":"scroll_magicmapping","scroll_magic_mapping_base_radius":0,"scroll_magic_mapping_radius_per_beatitude":4}' -Encoding ascii
    Assert-Probe $root 0 '^51 34 iron_spear 0 4$'
    Set-Content $scroll '{"version":1,"id":"scroll_magicmapping"}' -Encoding ascii
    Set-Content "$root/content.json" ($manifest.Replace('api":3','api":4')) -Encoding ascii
    Assert-Probe $root 1 'Incompatible'
    Set-Content "$root/content.json" $manifest -Encoding ascii
    Move-Item "$classes/captain.json" "$root/absent.json"
    Assert-Probe $root 1 'Missing.*captain'
    Move-Item "$root/absent.json" "$classes/captain.json"
    Assert-Probe $root 0 '^51 34 iron_spear 16 8$'
    $abilities = "$root/definitions/abilities/passives"
    $scripts = "$root/lua/abilities/shared/examples"
    $data = "$root/definitions/training/bonus"
    New-Item -ItemType Directory -Path $abilities,$scripts,$data -Force | Out-Null
    $sample = '{"version":1,"id":"focus","class":"wizard","event":"class_start","power":3,"script":"lua/abilities/shared/examples/focus.lua","data":"training/extra"}'
    Set-Content "$abilities/focus.json" $sample -Encoding ascii
    Assert-Probe $root 1 'missing script'
    $lua = "$scripts/focus.lua"
    $good = 'local ctx = ...; return {hp = ctx.power, mp = ctx.data.tiers[1].bonus}'
    Set-Content $lua $good -Encoding ascii
    Assert-Probe $root 1 'data reference'
    Set-Content "$data/extra.json" '{"version":1,"id":"extra","tiers":[{"bonus":7}]}' -Encoding ascii
    Assert-Probe $root 0 'start 3 7' wizard
    Assert-Probe $root 0 'start 0 0' warrior
    Set-Content "$abilities/focus.json" ($sample.Replace('training/extra','definitions/training/bonus/extra.json')) -Encoding ascii
    Assert-Probe $root 0 'start 3 7' wizard
    foreach ($invalidPath in 'definitions/training/bonus/Extra.json','../extra.json','definitions/training/../training/bonus/extra.json') {
        Set-Content "$abilities/focus.json" ($sample.Replace('training/extra',$invalidPath)) -Encoding ascii
        Assert-Probe $root 1 'data reference'
    }
    New-Item -ItemType Directory -Path "$root/patches/balance/traits","$root/game/images/Spell Icons" -Force | Out-Null
    Set-Content "$root/patches/balance/traits/extra.json" '{"tiers":[{"bonus":11}]}' -Encoding ascii
    Set-Content "$abilities/focus.json" ($sample.Replace('training/extra','patches/balance/traits/extra.json')) -Encoding ascii
    Assert-Probe $root 0 'start 3 11' wizard
    Set-Content "$abilities/focus.json" $sample -Encoding ascii
    [IO.File]::WriteAllBytes("$root/game/images/Spell Icons/demo-icon.png",[byte[]](0,255,13,10))
    Assert-Probe $root 0 'game/images/Spell Icons/demo-icon.png' '--files'
    Assert-Probe $root 0 'definitions/items/scrolls/scroll_magicmapping.json' '--files'
    Set-Content "$abilities/restore.json" '{"version":1,"id":"restore","class":"captain","event":"rally_cast","power":8,"script":"lua/abilities/shared/examples/restore.lua"}' -Encoding ascii
    Set-Content "$scripts/restore.lua" 'local ctx = ...; return {mp = ctx.power}' -Encoding ascii
    Set-Content "$abilities/lunch.json" '{"version":1,"id":"lunch","class":"cook","event":"ration_buff","power":6,"script":"lua/abilities/shared/examples/lunch.lua"}' -Encoding ascii
    Set-Content "$scripts/lunch.lua" 'local ctx = ...; return {minutes = ctx.power + ctx.minutes}' -Encoding ascii
    Assert-Probe $root 0 'start 3 7 rally 0 8 ration 7' wizard
    foreach ($bad in 'return {','return os.time()', 'return io.open("x")','return require("x")','return {hp = 1.5}',
            'return {mp = 101}', 'return {gold = 99}', 'return 1', 'while true do end',
            'local x = "abc"; for i=1,25 do x=x..x end; return {}') {
        Set-Content $lua $bad -Encoding ascii
        Assert-Probe $root 1 'focus.lua'
    }
    Set-Content $lua 'local ctx = ...; if ctx.hp == 17 then return {hp = -1} end; return {}' -Encoding ascii
    Assert-Probe $root 8 'expected hp' wizard
    Set-Content $lua $good -Encoding ascii
    foreach ($bad in $sample.Replace('class_start','unknown'),$sample.Replace('wizard','wizrad'),$sample.Replace('"power":3','"power":103')) {
        Set-Content "$abilities/focus.json" $bad -Encoding ascii
        Assert-Probe $root 1 'focus.json'
    }
    Set-Content "$abilities/focus.json" $sample -Encoding ascii
    Set-Content "$root/definitions/abilities/focus.json" $sample -Encoding ascii
    Assert-Probe $root 1 'Duplicate definition'
    # Exercise recovery and leave the last native process status successful for GitHub's pwsh runner.
    Move-Item "$root/definitions/abilities/focus.json" "$root/duplicate.json"
    Assert-Probe $root 0 'start 3 7 rally 0 8 ration 7' wizard
    if (!$FixturesOnly) {
        $package = & "$PSScriptRoot/Validate-Content.ps1" -ContentRoot $ContentRoot
        $candidate = $package.Root
        if (!$package.Enabled) {
            # Enable only a disposable copy for the same preflight as an active package.
            $candidate = "$root/disabled"
            foreach ($file in $package.Files) {
                $dest = Join-Path $candidate $file
                [void][IO.Directory]::CreateDirectory((Split-Path $dest))
                Copy-Item -LiteralPath (Join-Path $package.Root $file) -Destination $dest
            }
            $meta = Get-Content "$candidate/content.json" -Raw | ConvertFrom-Json
            $meta.enabled = $true
            $meta | ConvertTo-Json -Compress | Set-Content "$candidate/content.json" -Encoding ascii
        }
        Assert-Probe $candidate 0 '^\d+ \d+ (steel_halberd|iron_spear) \d+ \d+$'
        Assert-Paths $candidate $package.Files
        Write-Host "PASS: PhysFS opened all $($package.Files.Count) runtime files in the launch inventory."
        Test-ContentFolders $package.Root "$root/layout"
    }
    Write-Host 'PASS: native mounts, nested data, all three Lua events, limits, lobby compatibility and invalid packages.'
} finally {
    $path = Get-Item -LiteralPath $root
    if ($path.Parent.FullName -eq (Get-Item $tempRoot).FullName -and $path.Name -match '^Barony-Native-[a-f0-9]{32}$') {
        Remove-Item -LiteralPath $path.FullName -Recurse -Force
    }
}
