[CmdletBinding()]
param([ValidatePattern('^(feature|fix|refactor|tooling|docs|hotfix)/[a-z0-9-]+$')][string]$Branch='tooling/onboarding',
      [switch]$Setup, [switch]$Open)
$ErrorActionPreference = 'Stop'
$base = (Resolve-Path "$PSScriptRoot\..\..").Path
if ((Split-Path $base -Leaf) -eq 'source' -and (Split-Path (Split-Path $base) -Leaf) -eq 'BaronyDev') {
    throw 'Run Start-Team from the stable checkout.'
}
$source = Join-Path $base 'BaronyDev\source'
$pending = foreach ($repo in 'Barony','Barony-Content') {
    $stable = Join-Path $base $repo
    $work = Join-Path $source $repo
    $expected = if ($repo -eq 'Barony') { 'master' } else { 'main' }
    if (!(Test-Path -LiteralPath "$stable\.git" -PathType Container)) { throw "Clone $repo into $base first." }
    $current = git -C $stable branch --show-current
    if ($LASTEXITCODE -or $current -ne $expected) { throw "Check stable branch in $stable" }
    if (Test-Path -LiteralPath $work) {
        $common = git -C $work rev-parse --path-format=absolute --git-common-dir
        if ($LASTEXITCODE -or [IO.Path]::GetFullPath($common) -ne "$stable\.git") { throw "Unrelated directory at $work" }
        $active = git -C $work branch --show-current
        if ($LASTEXITCODE -or !$active -or $active -in 'master','main') { throw "Check development branch in $work" }
        Write-Host "Keeping $work on $active"
        continue
    }
    $dirty = git -C $stable status --porcelain
    if ($LASTEXITCODE -or $dirty) { throw "Preserve outstanding edits in $stable before setup." }
    $existing = git -C $stable branch --list $Branch
    if ($LASTEXITCODE -or $existing) { throw "Check existing branch $Branch in $repo" }
    [pscustomobject]@{Stable=$stable; Work=$work}
}
foreach ($plan in $pending) {
    git -C $plan.Stable worktree add -b $Branch $plan.Work HEAD
    if ($LASTEXITCODE) { throw "Worktree creation failed for $($plan.Work). Existing files preserved." }
}
$engine = "$source\Barony"
$workspace = "$engine\Barony.code-workspace"
if ($Setup -or $Open) {
    if (!(Test-Path -LiteralPath $workspace -PathType Leaf)) {
        throw "Missing $workspace. Check the paired revisions before setup."
    }
}
if ($Setup) {
    & "$engine\scripts\Team.ps1" Test
    & "$engine\scripts\Setup.ps1"
    & "$engine\scripts\Test-Setup.ps1" -Prepared
}
Write-Host "Open $workspace"
if ($Open) {
    $editor = Get-Command code.cmd -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (!$editor) {
        Write-Warning 'VS Code CLI unavailable. Use File > Open Workspace from File with the path above.'
        return
    }
    & $editor.Source $workspace
    if ($LASTEXITCODE) { throw "VS Code could not open $workspace" }
}
