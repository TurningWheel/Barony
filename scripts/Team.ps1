[CmdletBinding()]
param([ValidateSet('Doctor','Test','Update','Feature','Prepare','Smoke','Native','Check','Status','Paths')][string]$Action='Doctor',
      [ValidatePattern('^(feature|fix|refactor|tooling|docs|hotfix)/[a-z0-9-]+$')][string]$Name,
      [ValidateSet('Barony','Barony-Content','Both')][string]$Project='Both')
$ErrorActionPreference = 'Stop'
$source = (Resolve-Path "$PSScriptRoot\..\..").Path
$repos = if ($Project -eq 'Both') { 'Barony','Barony-Content' } else { $Project }
function Invoke-TeamGit([string]$Path, [string[]]$Arguments) {
    $result = git -C $Path @Arguments
    if ($LASTEXITCODE) { throw "Git failed in $Path ($Arguments)" }
    $result
}
if ($Action -eq 'Paths') {
    $package = & "$PSScriptRoot/Validate-Content.ps1"
    Write-Host "Content root $($package.Root)"
    Write-Host "Runtime files=$($package.Files.Count) enabled=$($package.Enabled)"
    $package.Files
    return
}
if ($Action -eq 'Check') {
    foreach ($repo in $repos) {
        $path = Join-Path $source $repo
        $stable = if ($repo -eq 'Barony') { 'master' } else { 'main' }
        Write-Host "$repo against origin/$stable"
        Invoke-TeamGit $path @('status','--short','--branch','--untracked-files=all')
        Invoke-TeamGit $path @('fetch','--no-tags','origin',"refs/heads/$stable")
        $tip = Invoke-TeamGit $path @('rev-parse','FETCH_HEAD')
        $base = Invoke-TeamGit $path @('merge-base','HEAD',$tip)
        $counts = (Invoke-TeamGit $path @('rev-list','--left-right','--count',"HEAD...$tip")) -split '\s+'
        Write-Host "Base $base, stable $tip, ahead $($counts[0]), behind $($counts[1])"
        if ($base -eq $tip) { continue }

        $incoming = @(Invoke-TeamGit $path @('diff','--no-renames','--name-only',$base,$tip,'--'))
        $local = @(Invoke-TeamGit $path @('diff','--no-renames','--name-only',$base,'--'))
        $local += Invoke-TeamGit $path @('diff','--cached','--no-renames','--name-only',$base,'--')
        $local += Invoke-TeamGit $path @('ls-files','--others','--exclude-standard')
        foreach ($file in $incoming) {
            if ($file -in $local) { Write-Warning "Potential overlap in $repo/$file" }
        }
    }
    return
}
if ($Action -eq 'Status') {
    foreach ($repo in $repos) {
        $path = Join-Path $source $repo
        $branch = Invoke-TeamGit $path @('branch','--show-current')
        $head = Invoke-TeamGit $path @('rev-parse','HEAD')
        $edits = @(Invoke-TeamGit $path @('status','--porcelain','--untracked-files=all'))
        Write-Host "$repo  $branch  $head  ($($edits.Count) pending paths)"
    }
    $package = & "$PSScriptRoot\Validate-Content.ps1"
    Write-Host "Content $($package.Version) enabled=$($package.Enabled) SHA256 $($package.PackageSHA256)"
    Write-Host "Runtime files=$($package.Files.Count), definitions=$($package.Definitions.Count), abilities=$($package.Abilities.Count + $package.NativeAbilities.Count)"
    foreach ($ability in $package.NativeAbilities.Values | Sort-Object id) {
        Write-Host "  $($ability.id)  native  $($ability.class)  $($package.Definitions['abilities/' + $ability.id])"
    }
    foreach ($ability in $package.Abilities.Values | Sort-Object id) {
        Write-Host "  $($ability.id)  $($ability.event)  $($ability.class)  $($ability.script)"
    }
    return
}
if ($Action -eq 'Native') { & "$PSScriptRoot\Test-NativeContent.ps1"; return }
if ($Action -eq 'Smoke') {
    $package = & "$PSScriptRoot\Validate-Content.ps1"
    if (!$package.Enabled) { throw 'Enable the package to compare both launch modes.' }
    & "$PSScriptRoot\Launch-Content.ps1" -Vanilla -SmokeTest
    & "$PSScriptRoot\Launch-Content.ps1" -SmokeTest
    & "$PSScriptRoot\Test-Content.ps1" -Log "$source\BaronyDev\runtime-fmod\log.txt"
    return
}
if ($Action -eq 'Test') {
    & "$PSScriptRoot/Test-AgentGuidance.ps1"
    $workspace = Get-Content -LiteralPath "$source\Barony\Barony.code-workspace" -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($task in $workspace.tasks.tasks) {
        $script = Split-Path $task.args[4] -Leaf
        if (!(Test-Path -LiteralPath "$PSScriptRoot\$script" -PathType Leaf)) { throw "Missing VS Code task script $script" }
    }
    foreach ($association in $workspace.settings.'json.schemas') {
        if (!(Test-Path -LiteralPath (Join-Path "$source/Barony-Content" $association.url) -PathType Leaf)) {
            throw "Missing workspace schema $($association.url)"
        }
    }
    $schema = Get-Content "$source/Barony-Content/schemas/abilities/ability.schema.json" -Raw -Encoding UTF8 | ConvertFrom-Json
    $classNames = [IO.File]::ReadAllText("$source/Barony/src/content/ClassNames.hpp")
    $compiled = @('all') + @([regex]::Matches($classNames, '"class_([a-z0-9_]+)"') | ForEach-Object { $_.Groups[1].Value })
    $classOptions = ($workspace.tasks.inputs | Where-Object id -eq 'abilityClass').options
    $eventOptions = ($workspace.tasks.inputs | Where-Object id -eq 'abilityEvent').options
    if ((Compare-Object $compiled $schema.properties.class.enum -CaseSensitive) -or
        (Compare-Object $classOptions $schema.properties.class.enum -CaseSensitive) -or
        (Compare-Object $eventOptions $schema.properties.event.enum -CaseSensitive)) {
        throw 'Ability choices differ between VS Code, the private schema or native class names.'
    }
    & "$PSScriptRoot\Test-Content.ps1"
    foreach ($file in Get-ChildItem $PSScriptRoot -Filter '*.ps1' -Recurse) {
        $errors = $null
        $null = [Management.Automation.Language.Parser]::ParseFile($file.FullName,[ref]$null,[ref]$errors)
        if ($errors) { throw "$file $errors" }
    }
    return
}
if ($Action -eq 'Doctor') { & "$PSScriptRoot\Test-Setup.ps1"; return }
if ($Action -eq 'Prepare') { & "$PSScriptRoot\Launch-Content.ps1" -PrepareOnly; return }
if ($Action -eq 'Feature' -and !$Name) { throw 'Supply -Name feature/example' }
$plans = foreach ($repo in $repos) {
    $path = Join-Path $source $repo
    $stable = if ($repo -eq 'Barony') { 'master' } else { 'main' }
    $branch = Invoke-TeamGit $path @('branch','--show-current')
    if (!$branch -or $branch -in 'master','main' -or (Invoke-TeamGit $path @('status','--porcelain'))) {
        throw "Need a clean feature worktree at $path"
    }
    if ($Action -eq 'Feature') {
        if ((Invoke-TeamGit $path @('branch','--list',$Name)) -or
            (Invoke-TeamGit $path @('ls-remote','--heads','origin',"refs/heads/$Name"))) {
            throw "$Name exists in $repo locally or on origin"
        }
    }
    [pscustomobject]@{Path=$path;Stable=$stable;Tip=$null}
}
foreach ($plan in $plans) {
    Invoke-TeamGit $plan.Path @('fetch','origin',$plan.Stable)
    $plan.Tip = Invoke-TeamGit $plan.Path @('rev-parse','FETCH_HEAD')
    if ($Action -eq 'Update') {
        $head = Invoke-TeamGit $plan.Path @('rev-parse','HEAD')
        $base = Invoke-TeamGit $plan.Path @('merge-base','HEAD',$plan.Tip)
        if ($base -ne $head -and $base -ne $plan.Tip) { throw "Diverged history at $($plan.Path). Both checkouts preserved." }
    }
}
foreach ($plan in $plans) {
    if ($Action -eq 'Feature') { Invoke-TeamGit $plan.Path @('switch','-c',$Name,$plan.Tip) }
    else { Invoke-TeamGit $plan.Path @('merge','--ff-only',$plan.Tip) }
}
