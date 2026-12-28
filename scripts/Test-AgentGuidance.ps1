# Verify the authoritative team instructions and the entry points used by different editors.
[CmdletBinding()]
param([switch]$EngineOnly, [switch]$Refresh)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$engine = (Get-Item -LiteralPath "$PSScriptRoot/..").FullName
$roots = @($engine)
if (!$EngineOnly) { $roots += Join-Path (Split-Path $engine) 'Barony-Content' }
$encoding = [Text.UTF8Encoding]::new($false, $true)

function Read-Guide([string]$File) {
    $entry = Get-Item -LiteralPath $File -Force
    if ($entry.PSIsContainer -or ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Expected a regular instruction file at $File"
    }
    $text = $encoding.GetString([IO.File]::ReadAllBytes($entry.FullName)).Replace("`r`n","`n")
    if ([string]::IsNullOrWhiteSpace($text) -or $text[0] -eq [char]0xFEFF) {
        throw "Expected nonempty UTF-8 without BOM at $File"
    }
    return $text
}

# Never copy private instructions into the public repo. Review edits to both originals first.
$policy = Read-Guide "$engine/AGENTS.md"
$team = Read-Guide "$engine/TEAM.md"
foreach ($root in $roots) {
    if ((Read-Guide "$root/AGENTS.md") -cne $policy -or (Read-Guide "$root/TEAM.md") -cne $team) {
        throw "AGENTS.md or TEAM.md differs across repositories. Reconcile the originals before refreshing."
    }
    foreach ($dir in $root,"$root/.github") {
        $entry = Get-Item -LiteralPath $dir -Force
        if (!$entry.PSIsContainer -or ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Refusing to follow a link at $dir"
        }
    }
}
$expected = [ordered]@{
    'CLAUDE.md' = "@AGENTS.md`n"
    'GEMINI.md' = "@./AGENTS.md`n"
    '.github/copilot-instructions.md' = "<!-- Generated from AGENTS.md by Test-AgentGuidance.ps1 -Refresh -->`n$policy"
}
foreach ($root in $roots) {
    foreach ($file in $expected.Keys) {
        $path = Join-Path $root $file
        $existing = if (Test-Path -LiteralPath $path) { Read-Guide $path } else { '' }
        if ($existing -ceq $expected[$file]) { continue }
        if (!$Refresh) { throw "Missing or stale $path. Review AGENTS.md and run scripts/Test-AgentGuidance.ps1 -Refresh." }
        [IO.File]::WriteAllText($path,$expected[$file],$encoding)
        if ((Read-Guide $path) -cne $expected[$file]) { throw "Could not update $path" }
        Write-Host "Updated $path"
    }
}
Write-Host "PASS: shared policy, handbook and assistant entry points checked in $($roots.Count) repository checkout(s)."
