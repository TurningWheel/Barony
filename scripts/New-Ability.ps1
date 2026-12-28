# Create a working example in the paired private checkout. Never replace existing authored files.
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][string]$Id,
    [Parameter(Mandatory)][ValidateSet('class_start','ration_buff','rally_cast')][string]$Event,
    [string]$Class = 'all',
    [ValidateRange(1,100)][int]$Power = 1
)
$ErrorActionPreference = 'Stop'
if ($Id -cnotmatch '^[a-z][a-z0-9_]*$' -or $Id -match '^(con|prn|aux|nul|com[0-9]|lpt[0-9])$') {
    throw 'Choose a lower-case ability id beginning with a letter, using letters, digits and underscores.'
}
$Event = $Event.ToLowerInvariant()
$check = "$PSScriptRoot/Validate-Content.ps1"
$package = & $check
if ($package.Abilities.ContainsKey($Id) -or $Id -cin $package.NativeAbilityIds) { throw "Ability already exists: $Id" }
if ($package.ClassTargets -cnotcontains $Class) { throw "Invalid ability class: $Class" }
$owner = if ($Class -ceq 'all') { 'shared' } else { $Class }
$relative = "lua/abilities/$owner/$Id.lua"
$script = Join-Path $package.Root $relative
$definition = Join-Path $package.Root "definitions/abilities/$owner/$Id.json"
foreach ($file in $script,$definition) {
    if (Test-Path -LiteralPath $file) { throw "Existing file preserved: $file" }
}
$effect = switch ($Event) {
    'class_start' { 'hp' }
    'rally_cast' { 'mp' }
    'ration_buff' { 'minutes' }
}
if (!$PSCmdlet.ShouldProcess($package.Root, "Create ability $Id for $Class on $Event")) { return }
$json = [ordered]@{version=1;id=$Id;event=$Event;class=$Class;power=$Power;script=$relative} | ConvertTo-Json
$lua = "local ctx = ...`nreturn { $effect = ctx.power }"
$created = @()
try {
    foreach ($path in $script,$definition) {
        [void][IO.Directory]::CreateDirectory((Split-Path $path))
        $text = if ($path -eq $script) { $lua } else { $json }
        $bytes = [Text.Encoding]::UTF8.GetBytes($text.Replace("`r`n","`n") + "`n")
        $file = [IO.File]::Open($path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        $created += $path
        try { $file.Write($bytes,0,$bytes.Length) } finally { $file.Dispose() }
    }
    $null = & $check
} catch {
    foreach ($path in $created) { Remove-Item -LiteralPath $path -Force }
    throw
}
Write-Host "Created $definition and $script. Review the effect, run Barony Test native loader and relaunch."
