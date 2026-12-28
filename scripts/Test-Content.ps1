[CmdletBinding()]
param([string]$Log)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$valid = & "$PSScriptRoot\Validate-Content.ps1" -CheckSchemas
function Assert-Rejected([scriptblock]$Action, [string]$Reason) {
    try { & $Action | Out-Null }
    catch {
        if ($_.Exception.Message -notmatch $Reason) { throw }
        return
    }
    throw "Expected rejection: $Reason"
}

# Exercise the real tools in a disposable sibling layout without the game.
$temp = (Get-Item -LiteralPath ([IO.Path]::GetTempPath())).FullName
$leaf = 'Barony-Test-' + [guid]::NewGuid().ToString('N')
$root = Join-Path $temp $leaf
New-Item -ItemType Directory -Path $root | Out-Null
try {
    $scripts = "$root\Barony\scripts"
    $source = "$root\Barony-Content"
    $runtime = "$root\BaronyDev\runtime-fmod"
    $target = "$runtime\data\gameplaymodifiers.json"
    $file = "$source\game\data\gameplaymodifiers.json"
    $manifest = "$source\content.json"
    New-Item -ItemType Directory -Path $scripts,"$runtime\mods\Other","$runtime\data","$source\game\data" -Force | Out-Null
    New-Item -ItemType File -Path "$runtime\barony.exe","$runtime\mods\Other\keep","$runtime\data\original.json" | Out-Null
    Copy-Item -LiteralPath "$PSScriptRoot\Deploy-Content.ps1","$PSScriptRoot\Validate-Content.ps1" -Destination $scripts
    Copy-Item -LiteralPath "$PSScriptRoot\..\..\Barony-Content\content.json" -Destination $manifest
    Copy-Item -LiteralPath $valid.File -Destination $file
    New-Item -ItemType Directory -Path "$source\definitions" | Out-Null
    Copy-Item -LiteralPath "$PSScriptRoot\..\..\Barony-Content\definitions\classes" -Destination "$source\definitions\classes" -Recurse
    $settings = Get-Content -LiteralPath $manifest -Raw | ConvertFrom-Json
    $settings.enabled = $true
    $settings | ConvertTo-Json -Compress | Set-Content -LiteralPath $manifest -Encoding ASCII
    Copy-Item -LiteralPath "$PSScriptRoot/../tests/content/definitions/abilities" -Destination "$source/definitions/abilities" -Recurse
    Copy-Item -LiteralPath "$PSScriptRoot/New-Ability.ps1" -Destination $scripts
    & "$scripts/New-Ability.ps1" -Id preview_focus -Event class_start -Class wizard -Power 7 6>$null
    if (!(Test-Path "$source/definitions/abilities/wizard/preview_focus.json") -or
        !(Test-Path "$source/lua/abilities/wizard/preview_focus.lua")) { throw 'Class ability paths do not match.' }
    & "$scripts/New-Ability.ps1" -Id preview_shared -Event class_start 6>$null
    if (!(Test-Path "$source/definitions/abilities/shared/preview_shared.json") -or
        !(Test-Path "$source/lua/abilities/shared/preview_shared.lua")) { throw 'Shared ability paths do not match.' }
    Assert-Rejected { & "$scripts/New-Ability.ps1" -Id rally -Event class_start } 'already exists'
    Assert-Rejected { & "$scripts/New-Ability.ps1" -Id test -Event class_start -Class '../other' } 'Invalid ability class'
    Assert-Rejected { & "$scripts/New-Ability.ps1" -Id preview_focus -Event class_start } 'already exists'
    Assert-Rejected { & "$scripts/New-Ability.ps1" -Id wrong -Event rally_cast -Class wizard } 'Invalid ability'
    if (Test-Path "$source/lua/abilities/wizard/wrong.lua") { throw 'Unexpected script after failed creation.' }
    $release = "$root\BaronyDev\build-fmod\Release"
    New-Item -ItemType Directory -Path "$scripts\windows","$runtime\sound",$release -Force | Out-Null
    New-Item -ItemType File -Path "$runtime\SDL2_ttf.dll","$release\barony.exe","$release\fmod.dll" | Out-Null
    Copy-Item -LiteralPath "$PSScriptRoot\windows\Common.ps1" -Destination "$scripts\windows"
    Copy-Item -LiteralPath "$PSScriptRoot\Launch-Content.ps1" -Destination $scripts
    $launch = "$scripts\Launch-Content.ps1"
    $deploy = "$scripts\Deploy-Content.ps1"
    & $launch -PrepareOnly
    if (Test-Path $target) { throw 'Preparing a direct mount installed an override.' }
    & $deploy 6>$null
    & $launch -Vanilla -PrepareOnly 6>$null
    if (Test-Path $target) { throw 'Vanilla failed to retire a legacy deployment.' }
    & $deploy 6>$null
    & $deploy 6>$null
    if ((Get-FileHash $target).Hash -cne $valid.SHA256 -or (Test-Path "$runtime\mods\Overhaul")) {
        throw 'Expected only a native game deployment.'
    }
    $scroll = "$source/definitions/items/scrolls/scroll_magicmapping.json"
    New-Item -ItemType Directory -Path (Split-Path $scroll) -Force | Out-Null
    $check = "$scripts/Validate-Content.ps1"
    $previousDigest = (& $check).PackageSHA256
    $base = 'scroll_magic_mapping_base_radius'
    $bonus = 'scroll_magic_mapping_radius_per_beatitude'
    foreach ($pair in @(@(16,8), @(0,0), @(32,16), @(0,8), @(46340,$null), @($null,8))) {
        $sample = @{version=1;id="scroll_magicmapping"}
        if ($null -ne $pair[0]) { $sample[$base] = $pair[0] }
        if ($null -ne $pair[1]) { $sample[$bonus] = $pair[1] }
        $sample | ConvertTo-Json -Compress | Set-Content $scroll -Encoding ASCII
        & $deploy 6>$null
        $newDigest = (& $check).PackageSHA256
        if ($previousDigest -eq $newDigest) { throw 'Item change was not detected.' }
        $previousDigest = $newDigest
    }
    function Test-SettingEdit($Id, $Changes, [switch]$Invalid) {
        $path = Join-Path "$source/definitions" "$Id.json"
        $original = Get-Content $path -Raw
        $data = $original | ConvertFrom-Json
        foreach ($key in $Changes.Keys) { $data.$key = $Changes[$key] }
        try {
            $data | ConvertTo-Json -Compress | Set-Content $path -Encoding ASCII
            if ($Invalid) { Assert-Rejected { & $deploy 6>$null } 'flat JSON|integer from|Invalid class|Invalid ability class|Unsupported equipment' }
            else { & $deploy 6>$null }
        } finally { Set-Content $path $original -Encoding ASCII }
    }
    foreach ($chance in 0,100) { Test-SettingEdit abilities/cook/double_strength @{cook_double_percent=$chance} }
    Test-SettingEdit classes/cook @{cook_str=-1;cook_pans=0}
    Test-SettingEdit abilities/captain/rally @{captain_rally_cost=20}
    Test-SettingEdit classes/captain @{captain_hp=45;captain_weapon='iron_spear';captain_offhand='steel_shield'}
    Test-SettingEdit classes/captain @{captain_armor='steel_halberd'} -Invalid
    Test-SettingEdit classes/captain @{captain_leadership=101} -Invalid
    Test-SettingEdit classes/captain @{captain_mp=-1} -Invalid
    $check = "$scripts\Validate-Content.ps1"
    $beforeEdit = (& $check).PackageSHA256
    $sampleClass = "$source\definitions\classes\captain.json"
    $originalClass = Get-Content $sampleClass -Raw
    $editedClass = $originalClass | ConvertFrom-Json
    $editedClass.captain_hp = 1 + ($editedClass.captain_hp % 100)
    $editedClass | ConvertTo-Json -Compress | Set-Content $sampleClass -Encoding ASCII
    if ((& $check).PackageSHA256 -eq $beforeEdit) { throw 'Class edit left the package digest unchanged.' }
    [IO.File]::WriteAllText($sampleClass,$originalClass.Replace([Environment]::NewLine,[string][char]10))
    if ((& $check).PackageSHA256 -ne $beforeEdit) { throw 'Line endings changed the package digest.' }
    $extra = "$source\definitions\classes\other.json"
    Set-Content $extra '{}' -Encoding ASCII
    Assert-Rejected { & $check } 'Invalid definition'
    $ability = "$source/definitions/abilities/passives/bonus.json"
    $lua = "$source/lua/abilities/bonus.lua"
    $data = "$source/definitions/traits/test.json"
    $asset = "$source/game/images/sprite.png"
    foreach ($path in $ability,$lua,$data,$asset) {
        New-Item -ItemType Directory -Path (Split-Path $path) -Force | Out-Null
    }
    Set-Content $extra '{"version":1,"id":"other"}' -Encoding ASCII
    Set-Content $ability '{"version":1,"id":"bonus","event":"class_start","class":"wizard","script":"lua/abilities/bonus.lua","power":2,"data":"traits/test"}' -Encoding ASCII
    Assert-Rejected { & $check } 'missing script'
    Set-Content $lua 'local ctx = ...; return { hp = ctx.data.value }' -Encoding ASCII
    Assert-Rejected { & $check -WarningAction SilentlyContinue } 'Missing ability data'
    Set-Content $data '{"version":1,"id":"test","value":5}' -Encoding ASCII
    [IO.File]::WriteAllBytes($asset,[byte[]](0,255,13,10))
    $inventory = & $check -WarningAction SilentlyContinue
    foreach ($relative in 'definitions/traits/test.json','definitions/abilities/passives/bonus.json','lua/abilities/bonus.lua','game/images/sprite.png') {
        if ($inventory.Files -cnotcontains $relative) { throw "Missing runtime file $relative" }
    }
    $ref = Get-Content $ability -Raw
    Set-Content $ability ($ref.Replace('traits/test','definitions/traits/test.json')) -Encoding ASCII
    $null = & $check -WarningAction SilentlyContinue
    Set-Content $ability ($ref.Replace('traits/test','definitions/traits/../traits/test.json')) -Encoding ASCII
    Assert-Rejected { & $check } 'Missing ability data'
    New-Item -ItemType Directory -Path "$source/patches/balance/test" -Force | Out-Null
    Set-Content "$source/patches/balance/test/demo.json" '{"value":8}' -Encoding ASCII
    Set-Content $ability ($ref.Replace('traits/test','patches/balance/test/demo.json')) -Encoding ASCII
    $inventory = & $check -WarningAction SilentlyContinue
    if ($inventory.Files -cnotcontains 'patches/balance/test/demo.json') { throw 'Nested patch was missed.' }
    Set-Content $ability $ref -Encoding ASCII
    Move-Item "$source/patches/balance/test/demo.json" "$source/demo.json"
    $inventory = & $check -WarningAction SilentlyContinue
    Add-Content $lua '-- revised' -Encoding ASCII
    $luaHash = (& $check -WarningAction SilentlyContinue).PackageSHA256
    if ($inventory.PackageSHA256 -eq $luaHash) { throw 'Changed Lua did not change the digest.' }
    [IO.File]::WriteAllBytes($asset,[byte[]](0,255,10))
    if ((& $check -WarningAction SilentlyContinue).PackageSHA256 -eq $luaHash) { throw 'Binary asset was normalized as text.' }
    Set-Content "$source/definitions/abilities/bonus.json" (Get-Content $ability -Raw) -Encoding ascii
    Assert-Rejected { & $check } 'Duplicate definition'
    Move-Item "$source/definitions/abilities/bonus.json" "$source/duplicate.json"
    Move-Item -LiteralPath $extra -Destination "$source\other.json"
    $classPath = "$source\definitions\classes\cook.json"
    Move-Item -LiteralPath $classPath -Destination "$source\cook.json"
    Assert-Rejected { & $check } 'Missing class'
    Copy-Item -LiteralPath "$source\cook.json" -Destination $classPath
    $badClass = (Get-Content $classPath -Raw).Replace('"cook_mp"', '"cook_hp"')
    Set-Content $classPath $badClass -Encoding ASCII
    Assert-Rejected { & $check } 'duplicate property'
    Copy-Item -LiteralPath "$source\cook.json" -Destination $classPath -Force
    $settings.requires_engine_api = 4
    $settings | ConvertTo-Json -Compress | Set-Content $manifest -Encoding ASCII
    Assert-Rejected { & $check } 'Incompatible'
    Assert-Rejected { & $launch -PrepareOnly } 'Incompatible'
    & $launch -Vanilla -PrepareOnly 6>$null
    $settings.requires_engine_api = 3
    $settings | ConvertTo-Json -Compress | Set-Content $manifest -Encoding ASCII
    & $deploy 6>$null
    Test-SettingEdit classes/cook @{id='captain'} -Invalid
    $lastGood = (Get-FileHash $target).Hash
    foreach ($badCaptain in @(@{captain_rally_cost=0}, @{captain_rally_seconds=121}, @{captain_rally_ac=-1},
        @{captain_rally_mp_interval=0}, @{class='cook'})) {
        Test-SettingEdit abilities/captain/rally $badCaptain -Invalid
    }
    Test-SettingEdit abilities/captain/commanding_presence @{captain_presence_divisor=0} -Invalid
    Test-SettingEdit abilities/cook/double_strength @{cook_double_percent=101} -Invalid
    foreach ($badCook in @(@{cook_hp=0}, @{cook_rations=0}, @{cook_torches=5},
        @{cook_food_scrolls=-1}, @{cook_con=-11}, @{cook_lore=1.5})) {
        Test-SettingEdit classes/cook $badCook -Invalid
    }
    foreach ($field in $base,$bonus) {
        foreach ($badValue in '-1','1.5','"8"','true','46341',('1,"' + $field + '":2')) {
            '{"version":1,"id":"scroll_magicmapping","' + $field + '":' + $badValue + '}' |
                Set-Content $scroll -Encoding ASCII
            Assert-Rejected { & $deploy 6>$null } 'flat JSON|duplicate property|integer from 0'
        }
    }
    Set-Content $scroll '{"version":1,"id":"scroll_magicmapping"}' -Encoding ASCII
    $bad = @(
        '{"version":2}'
        '{"version":"1"}'
        '{"version":1,"global_xp_award_percent":100}'
        '{"version":1,"version":1}'
        '{"version":1,}'
        '{"version":1,"player_speed_max":50}'
        (' ' * 65536)
    )
    foreach ($json in $bad) {
        Set-Content -LiteralPath $file -Value $json -Encoding ASCII
        Assert-Rejected { & $deploy 6>$null } 'modifier version|JSON integers|duplicate property|flat JSON|64 KiB'
    }
    if ((Get-FileHash -LiteralPath $target).Hash -ne $lastGood) { throw 'Invalid inputs changed the deployment' }
    Copy-Item -LiteralPath $valid.File -Destination $file -Force
    & $deploy 6>$null
    Set-Content $target 'local edit'
    Assert-Rejected { & $deploy -Remove 6>$null } 'Local edits'
    Assert-Rejected { & $deploy 6>$null } 'Local edits'
    Copy-Item -LiteralPath $valid.File -Destination $target -Force
    $settings.enabled = $false
    $settings | ConvertTo-Json -Compress | Set-Content -LiteralPath $manifest -Encoding ASCII
    & $deploy 6>$null
    if (Test-Path $target) { throw 'Disabled profile left native content installed.' }
    $settings.enabled = $true
    $settings | ConvertTo-Json -Compress | Set-Content -LiteralPath $manifest -Encoding ASCII
    & $deploy 6>$null
    New-Item -ItemType File -Path "$source\game\unlisted.txt" | Out-Null
    Assert-Rejected { & $deploy 6>$null } 'Undeclared'
    & $deploy -Remove 6>$null
    & $deploy -Remove 6>$null
    if ((Test-Path $target) -or !(Test-Path "$runtime\mods\Other\keep") -or
        !(Test-Path "$runtime\data\original.json") -or (Test-Path "$runtime\mods\Overhaul")) {
        throw 'Removal scope failed'
    }
    Set-Content -LiteralPath $target -Value 'unmanaged'
    Assert-Rejected { & $deploy -Remove 6>$null } 'Unmanaged'
    Write-Host 'PASS: dynamic packages, classes, items, ability references, Lua and binary digests, launch and legacy recovery.'
} finally {
    $resolved = (Resolve-Path -LiteralPath $root).ProviderPath
    if ($resolved -eq (Join-Path $temp $leaf) -and $leaf -match '^Barony-Test-[a-f0-9]{32}$') {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}

if ($Log) {
    if (!$valid.Enabled) { throw 'Enable game content before checking a content run.' }
    $logPath = (Get-Item -LiteralPath $Log).FullName
    $lines = Get-Content -LiteralPath $logPath -Encoding UTF8
    $marker = "[Content] Mounted $($valid.Root) (schema $($valid.Schema), API $($valid.EngineAPI),"
    if (!($lines | Where-Object { $_.Contains($marker) })) { throw "Missing package marker $marker" }
    $counts = "files=$($valid.Files.Count), definitions=$($valid.Definitions.Count), Lua scripts=$(@($valid.Files -clike 'lua/*').Count), abilities=$($valid.Abilities.Count + $valid.NativeAbilities.Count)"
    if (!($lines | Where-Object { $_.Contains($marker) -and $_.Contains($counts) })) {
        throw "Runtime discovery differs from the verified inventory. Expected $counts"
    }
    $reads = @($lines -match 'Successfully read json file ')
    $expected = $valid.File.Replace('\','/')
    if (!($lines -match 'Barony version: v5\.0\.2\b') -or
        !($reads | Where-Object { $_.Replace('\','/').EndsWith($expected) })) {
        throw "No successful content read from $expected in this v5.0.2 log."
    }
    Write-Host "PASS: mounted package read from $expected"
}
