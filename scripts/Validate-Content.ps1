[CmdletBinding()]
param([string]$ContentRoot, [switch]$CheckSchemas)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
if (!$ContentRoot) { $ContentRoot = Join-Path $PSScriptRoot '..\..\Barony-Content' }

function Assert-PlainEntry([string]$Path) {
    $entry = Get-Item -LiteralPath $Path -Force
    if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Links are unsupported: $Path" }
}

function Read-ContentObject([string]$Path, [string[]]$Fields, [string[]]$Optional = @()) {
    Assert-PlainEntry $Path
    $file = Get-Item -LiteralPath $Path
    if ($file.Length -ge 65536) { throw "File must be smaller than 64 KiB: $Path" }
    $raw = [Text.UTF8Encoding]::new($false,$true).GetString([IO.File]::ReadAllBytes($file.FullName))
    # Typed documents are flat. Restrict the token set before ConvertFrom-Json
    # can silently accept comments, trailing commas or duplicate properties.
    $key = '"[a-z_][a-z0-9_]*"'
    $value = '(?:"[a-zA-Z0-9_./-]+"|0|-?[1-9][0-9]*|true|false)'
    $pair = "$key\s*:\s*$value"
    if ($raw -cmatch '[^\x20-\x7e\r\n\t]' -or $raw -cnotmatch "^\s*\{\s*$pair(?:\s*,\s*$pair)*\s*\}\s*$") {
        throw "Expected a flat JSON object in UTF-8 without BOM: $Path"
    }
    $names = @([regex]::Matches($raw, '"([a-z_][a-z0-9_]*)"\s*:') | ForEach-Object { $_.Groups[1].Value })
    $expected = $Fields + @($Optional | Where-Object { $names -ccontains $_ })
    if ($names.Count -ne $expected.Count -or (Compare-Object $expected $names -CaseSensitive)) {
        throw "Unexpected, missing or duplicate property in $Path"
    }
    $raw | ConvertFrom-Json
}

function Get-RuntimeFiles([string]$Relative, [int]$Depth = 0) {
    $path = Join-Path $root $Relative
    if (!(Test-Path -LiteralPath $path) -and $Relative -cin 'lua','patches') { return }
    Assert-PlainEntry $path
    if ($Depth -gt 12) { throw "Too many directory levels in $Relative" }
    foreach ($entry in Get-ChildItem -LiteralPath $path -Force) {
        Assert-PlainEntry $entry.FullName
        $file = "$Relative/$($entry.Name)"
        if ($entry.PSIsContainer) {
            if ($Relative -cnotmatch '^game(/|$)' -and $entry.Name -cnotmatch '^[a-z][a-z0-9_]*$') {
                throw "Invalid content folder $file"
            }
            Get-RuntimeFiles $file ($Depth + 1)
        } elseif ($entry.Name -ceq '.gitkeep' -and !$entry.Length) { continue }
        elseif ($file -cmatch '^game/') {
            if ($file -cnotmatch '^game/(books|data|images|items|lang|maps|models|music|sound)/([a-zA-Z0-9_][a-zA-Z0-9_. -]*/)*[a-zA-Z0-9_][a-zA-Z0-9_. -]*\.(json|txt|png|bmp|jpg|tga|vox|lmp|ogg|wav|mp3|ttf)$') {
                throw "Undeclared game asset type or directory: $file"
            }
            $file
        } elseif ($file -cmatch '^(definitions|patches)/([a-z][a-z0-9_]*/)+[a-z][a-z0-9_]*\.json$' -or
                  $file -cmatch '^lua/([a-z][a-z0-9_]*/)+[a-z][a-z0-9_]*\.lua$') {
            if ($entry.Length -ge 65536 -or !$entry.Length) { throw "Expected 1 byte to under 64 KiB: $file" }
            $file
        } else { throw "Invalid content path: $file" }
    }
}

function Get-Inventory {
    [string[]]$paths = @('content.json'; Get-RuntimeFiles 'definitions'; Get-RuntimeFiles 'game'; Get-RuntimeFiles 'lua'; Get-RuntimeFiles 'patches')
    [Array]::Sort($paths,[StringComparer]::Ordinal)
    $seen = @{}
    foreach ($file in $paths) {
        if ($seen.ContainsKey($file)) { throw "Case collision: $file" }
        $seen[$file] = $true
    }
    $paths
}

# Hash the complete launch inventory twice. Normalize only text, preserving binary assets byte for byte.
function Get-PackageDigest([string[]]$Files) {
    $algorithm = [Security.Cryptography.SHA256]::Create()
    try {
        $listing = foreach ($relative in $Files) {
            $path = Join-Path $root $relative
            Assert-PlainEntry $path
            if ($relative -cmatch '\.(json|lua|txt)$') {
                $text = [Text.UTF8Encoding]::new($false,$true).GetString([IO.File]::ReadAllBytes($path))
                if ($text.Contains([char]0) -or $text.StartsWith([string][char]0xFEFF,[StringComparison]::Ordinal)) {
                    throw "Expected UTF-8 without BOM or NUL: $relative"
                }
                $bytes = [Text.Encoding]::UTF8.GetBytes($text.Replace("`r`n",[string][char]10))
                $hex = [BitConverter]::ToString($algorithm.ComputeHash($bytes)).Replace('-','')
            } else { $hex = (Get-FileHash -LiteralPath $path).Hash }
            "$relative $hex"
        }
        $inputBytes = [Text.Encoding]::UTF8.GetBytes(($listing -join [char]10))
        [BitConverter]::ToString($algorithm.ComputeHash($inputBytes)).Replace('-','')
    } finally { $algorithm.Dispose() }
}

$root = (Get-Item -LiteralPath $ContentRoot).FullName
Assert-PlainEntry $root
# Keep non-runtime project files out of both the package and multiplayer signature.
$files = @(Get-Inventory)
if ($files -cmatch '^game/models/monster_skins/') {
    foreach ($slot in 0..67) {
        $path = "game/models/monster_skins/$slot.vox"
        if ($files -cnotcontains $path) { throw "Missing monster skin $path" }
        $reader = [IO.BinaryReader]::new([IO.File]::OpenRead("$root/$path"))
        try {
            $size = 1
            foreach ($axis in 1..3) {
                $n = $reader.ReadInt32()
                if ($n -lt 1 -or $n -gt 64) { throw "Invalid dimensions in $path" }
                $size *= $n
            }
            if ($reader.BaseStream.Length -ne (780 + $size)) { throw "Invalid size in $path" }
        } finally { $reader.Dispose() }
    }
}
$digest = Get-PackageDigest $files
$manifest = Read-ContentObject "$root/content.json" @('id','version','base_game','content_schema','requires_engine_api','enabled')
if ($manifest.id -isnot [string] -or $manifest.id -cne 'barony-overhaul' -or
    $manifest.base_game -isnot [string] -or $manifest.base_game -cne '5.0.2' -or
    $manifest.version -isnot [string] -or $manifest.version -cnotmatch '^\d+\.\d+\.\d+(-poc\.\d+)?$' -or
    ($manifest.content_schema -isnot [int] -and $manifest.content_schema -isnot [long]) -or $manifest.content_schema -ne 5 -or
    ($manifest.requires_engine_api -isnot [int] -and $manifest.requires_engine_api -isnot [long]) -or $manifest.requires_engine_api -ne 3 -or
    $manifest.enabled -isnot [bool]) { throw 'Incompatible game content manifest.' }
$payload = Join-Path $root 'game/data/gameplaymodifiers.json'
if ($files -cnotcontains 'game/data/gameplaymodifiers.json') { throw 'Missing gameplaymodifiers.json' }
$before = (Get-FileHash -LiteralPath $payload).Hash
$radiusFields = @('scroll_magic_mapping_base_radius','scroll_magic_mapping_radius_per_beatitude')
$ranges = @{
    captain_rally_cost = @(1, 100)
    captain_rally_seconds = @(1, 120)
    captain_rally_ac = @(0, 100)
    captain_rally_mp_interval = @(1, 60)
    captain_presence_divisor = @(1, 100)
    captain_hp = @(1, 999)
    captain_mp = @(0, 999)
    captain_str = @(-10, 10)
    captain_dex = @(-10, 10)
    captain_con = @(-10, 10)
    captain_intelligence = @(-10, 10)
    captain_per = @(-10, 10)
    captain_cha = @(-10, 10)
    captain_leadership = @(0, 100)
    captain_ranged = @(0, 100)
    captain_sword = @(0, 100)
    captain_polearm = @(0, 100)
    captain_shield = @(0, 100)
    captain_unarmed = @(0, 100)
    captain_bread = @(0, 100)
    captain_fish = @(0, 100)
    cook_hp = @(1, 999)
    cook_mp = @(0, 999)
    cook_str = @(-10, 10)
    cook_dex = @(-10, 10)
    cook_con = @(-10, 10)
    cook_intelligence = @(-10, 10)
    cook_per = @(-10, 10)
    cook_cha = @(-10, 10)
    cook_alchemy = @(0, 100)
    cook_lore = @(0, 100)
    cook_unarmed = @(0, 100)
    cook_pans = @(0, 100)
    cook_food_scrolls = @(0, 100)
    cook_fruit_juice = @(0, 100)
    cook_rations = @(1, 4)
    cook_torches = @(1, 4)
    cook_double_percent = @(0, 100)
}
$equipment = @{
    captain_weapon = @('steel_halberd', 'iron_spear')
    captain_offhand = @('bronze_shield', 'steel_shield')
    captain_helm = @('leather_helm', 'iron_helm')
    captain_armor = @('iron_breastpiece', 'leather_breastpiece')
    captain_boots = @('leather_boots', 'iron_boots')
}
$config = Read-ContentObject $payload @('version')
$remaining = @('cook','captain')
$definitions = @{}
$abilities = @{}
$nativeAbilities = @{}
$abilitySettings = @{
    rally = @{ owner = 'captain'; fields = @('captain_rally_cost','captain_rally_seconds','captain_rally_ac','captain_rally_mp_interval') }
    commanding_presence = @{ owner = 'captain'; fields = @('captain_presence_divisor') }
    double_strength = @{ owner = 'cook'; fields = @('cook_double_percent') }
}
$reserved = @($abilitySettings.Values | ForEach-Object { $_.fields })
$patches = @($files -clike 'patches/*')
foreach ($path in $patches) {
    $text = Get-Content -LiteralPath (Join-Path $root $path) -Raw -Encoding UTF8
    $object = $text | ConvertFrom-Json
    if ($object -isnot [pscustomobject] -or $text -cnotmatch '^\s*\{') {
        throw "Expected a JSON object in $path"
    }
}
$native = @('classes/captain','classes/cook','items/scroll_magicmapping')
$events = @('class_start','ration_buff','rally_cast')
$targets = @('all','barbarian','warrior','healer','rogue','wanderer','cleric','merchant','wizard','arcanist','joker','sexton','ninja','monk','conjurer','accursed','mesmer','brewer','machinist','punisher','shaman','hunter','bard','sapper','scion','hermit','paladin','cook','captain')
if ($CheckSchemas) {
    $schema = Get-Content "$root/schemas/abilities/ability.schema.json" -Raw -Encoding UTF8 | ConvertFrom-Json
    $required = @('id','version','class','event','power','script')
    if ($schema.additionalProperties -ne $false -or
        (Compare-Object $required $schema.required -CaseSensitive) -or
        (Compare-Object ($required + 'data') $schema.properties.PSObject.Properties.Name -CaseSensitive) -or
        (Compare-Object $events $schema.properties.event.enum -CaseSensitive) -or
        (Compare-Object $targets $schema.properties.class.enum -CaseSensitive) -or
        $schema.properties.power.minimum -ne 0 -or $schema.properties.power.maximum -ne 100) {
        throw 'Ability schema and validator disagree. Check script fields, targets, events and power limits.'
    }
    $itemSchema = Get-Content "$root/schemas/items/scrolls/scroll_magicmapping.schema.json" -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($field in $radiusFields) {
        $rule = $itemSchema.properties.$field
        if ($rule.type -cne 'integer' -or $rule.minimum -ne 0 -or $rule.maximum -ne 46340) {
            throw "Scroll schema and validator disagree about $field."
        }
    }
}
foreach ($file in $files) {
    if ($file -cnotmatch '^definitions/([^/]+)/(.*/)?([^/]+)\.json$') { continue }
    $category = $Matches[1]
    $id = $Matches[3]
    $key = "$category/$id"
    if ($definitions.ContainsKey($key)) { throw "Duplicate definition $key in $file" }
    $definitions[$key] = $file
    $entry = Get-Item -LiteralPath (Join-Path $root $file)
    $isSetting = $category -ceq 'abilities' -and $abilitySettings.ContainsKey($id)
    if ($category -ceq 'abilities' -and !$isSetting) {
        $record = Read-ContentObject $entry.FullName @('version','id','class','event','power','script') @('data')
        if ($events -cnotcontains $record.event -or $targets -cnotcontains $record.class -or
            ($record.event -ceq 'rally_cast' -and $record.class -cnotin 'captain','all') -or
            ($record.power -isnot [int] -and $record.power -isnot [long]) -or $record.power -lt 0 -or $record.power -gt 100 -or
            $record.script -cnotmatch '^lua/abilities/' -or $files -cnotcontains $record.script) {
            throw "Invalid ability event, class, power or missing script in $file"
        }
        $abilities[$id] = $record
        if ($abilities.Count -gt 128) { throw 'At most 128 active abilities' }
    } elseif ($key -ceq 'items/scroll_magicmapping') {
        $record = Read-ContentObject $entry.FullName @('version','id') $radiusFields
        foreach ($field in $radiusFields) {
            if ($record.PSObject.Properties.Name -ccontains $field) {
                $value = $record.$field
                if (($value -isnot [int] -and $value -isnot [long]) -or $value -lt 0 -or $value -gt 46340) {
                    throw "$field must be an integer from 0 through 46340."
                }
            }
        }
    } elseif (!$isSetting -and $key -notin $native) {
        # Arbitrary nested data is also checked by the native parser for duplicates and depth.
        $record = Get-Content -LiteralPath $entry.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
    } else {
        $record = $null
    }
    if (!$isSetting -and $key -cnotin 'classes/cook','classes/captain') {
        if ($null -eq $record -or !$record.PSObject.Properties['id'] -or !$record.PSObject.Properties['version'] -or
            $record.id -isnot [string] -or $record.id -cne $id -or
            ($record.version -isnot [int] -and $record.version -isnot [long]) -or $record.version -ne 1) {
            throw "Invalid definition id or version in $file"
        }
        continue
    }
    $metadata = @('version','id')
    if ($isSetting) {
        $fields = $abilitySettings[$id].fields
        $metadata += 'class'
    } else {
        $remaining = @($remaining | Where-Object { $_ -cne $id })
        $fields = @(($ranges.Keys + $equipment.Keys) | Where-Object { $_.StartsWith($id + '_') -and $_ -cnotin $reserved })
    }
    if ($CheckSchemas) {
        # Editor schemas belong to the checkout. Runtime packages intentionally omit them.
        $schema = Get-Content -LiteralPath "$root/schemas/$category/$id.schema.json" -Raw -Encoding UTF8 | ConvertFrom-Json
        $required = $metadata + $fields
        $validId = if ($isSetting) {
            $schema.properties.id.const -ceq $id -and $schema.properties.version.const -eq 1 -and
                $schema.properties.class.const -ceq $abilitySettings[$id].owner
        } else {
            $schema.properties.id.enum[0] -ceq $id -and $schema.properties.version.enum[0] -eq 1
        }
        if ($schema.additionalProperties -ne $false -or
            (Compare-Object $required $schema.required -CaseSensitive) -or
            (Compare-Object $required $schema.properties.PSObject.Properties.Name -CaseSensitive) -or
            !$validId) {
            throw "Schema does not match the registered $key fields."
        }
        foreach ($field in $fields) {
            $rule = $schema.properties.$field
            if ($equipment.ContainsKey($field)) {
                if ($rule.type -cne 'string' -or (Compare-Object $equipment[$field] $rule.enum -CaseSensitive)) {
                    throw "Equipment choices differ for $field."
                }
            } elseif ($rule.type -cne 'integer' -or $rule.minimum -ne $ranges[$field][0] -or
                      $rule.maximum -ne $ranges[$field][1]) { throw "Integer limits differ for $field." }
        }
    }
    $record = Read-ContentObject $entry.FullName ($metadata + $fields)
    if ($record.id -isnot [string] -or $record.id -cne $id -or ($record.version -isnot [int] -and $record.version -isnot [long]) -or $record.version -ne 1) {
        throw "Invalid class or ability id or version in $entry"
    }
    if ($isSetting) {
        if ($record.class -cne $abilitySettings[$id].owner) { throw "Invalid ability class in $entry" }
        $nativeAbilities[$id] = $record
    }
    foreach ($field in $fields) {
        $value = $record.$field
        if ($equipment.ContainsKey($field)) {
            if ($value -isnot [string] -or $equipment[$field] -cnotcontains $value) {
                throw "Unsupported equipment for $field in $entry"
            }
            continue
        }
        $min, $max = $ranges[$field]
        if (($value -isnot [int] -and $value -isnot [long]) -or $value -lt $min -or $value -gt $max) {
            throw "$entry $field must be an integer from $min through $max."
        }
    }
}
if ($remaining.Count) { throw "Missing class definitions: $remaining" }
$usedScripts = @()
$usedData = @()
foreach ($ability in $abilities.Values) {
    $usedScripts += $ability.script
    if ($ability.PSObject.Properties['data']) {
        if ($definitions.Keys -ccontains $ability.data) {
            $usedData += $definitions[$ability.data]
        } elseif ($definitions.Values -ccontains $ability.data -or $patches -ccontains $ability.data) {
            $usedData += $ability.data
        } else { throw "Missing ability data: $($ability.data)" }
    }
}
$unbound = @($definitions.Keys | Where-Object { $_ -cnotin $native -and $_ -cnotmatch '^abilities/' -and $definitions[$_] -cnotin $usedData })
$unbound += @($patches | Where-Object { $_ -cnotin $usedData })
$unused = @($files | Where-Object { $_ -cmatch '^lua/' -and $_ -cnotin $usedScripts })
if ($unbound.Count) { Write-Warning "Registered data with no gameplay consumer: $($unbound -join ', ')" }
if ($unused.Count) { Write-Warning "Lua scripts with no ability binding: $($unused -join ', ')" }
if (($config.version -isnot [int] -and $config.version -isnot [long]) -or $config.version -ne 1) {
    throw 'Expected modifier version 1 as a JSON integer.'
}
if ((Get-PackageDigest @(Get-Inventory)) -cne $digest -or (Get-FileHash -LiteralPath $payload).Hash -cne $before) { throw 'Content changed during validation. Retry.' }
[pscustomobject]@{
    Id = $manifest.id
    Version = $manifest.version
    BaseGame = $manifest.base_game
    Enabled = $manifest.enabled
    RelativePath = 'data/gameplaymodifiers.json'
    Files = $files
    Definitions = $definitions
    Abilities = $abilities
    ClassTargets = $targets
    NativeAbilityIds = @($abilitySettings.Keys)
    NativeAbilities = $nativeAbilities
    Patches = $patches
    File = $payload
    PackageSHA256 = $digest
    SHA256 = $before
    Root = $root
    Schema = $manifest.content_schema
    EngineAPI = $manifest.requires_engine_api
}
