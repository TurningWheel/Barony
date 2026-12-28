# Produce a local content-only ZIP and a record of the paired code revisions.
[CmdletBinding()]
param([switch]$Preview)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\windows\Common.ps1"
$package = & "$PSScriptRoot\Validate-Content.ps1" -CheckSchemas
$revisions = [ordered]@{}
foreach ($repo in $BaronyRoot,$package.Root) {
    $head = git -C $repo rev-parse HEAD
    if ($LASTEXITCODE) { throw "Cannot identify $repo." }
    $changes = git -C $repo status --porcelain --untracked-files=all
    if ($LASTEXITCODE) { throw "Cannot check $repo." }
    if ($changes -and !$Preview) { throw "Uncommitted changes in $repo. Use -Preview for local checks." }
    $revisions[(Split-Path $repo -Leaf)] = [ordered]@{revision=$head;dirty=[bool]$changes}
}
$files = $package.Files
foreach ($file in $files) {
    git -C $package.Root check-ignore --quiet -- $file
    if ($LASTEXITCODE -eq 0) { throw "Ignored runtime file $file. Review authorship and opt in the exact path before packaging." }
    if ($LASTEXITCODE -ne 1) { throw "Could not verify Git rules for $file." }
}
$base = "$BaronyDev\packages"
Assert-BaronyDirectory $BaronyDev
Assert-BaronyDirectory $base
$kind = if ($Preview) { 'preview' } else { 'candidate' }
$folder = Join-Path $base ("$($package.Id)-$($package.Version)-$kind-" + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($folder)
$hashes = [ordered]@{}
foreach ($file in $files) {
    $target = Join-Path $folder $file
    [void][IO.Directory]::CreateDirectory((Split-Path $target))
    Copy-Item -LiteralPath (Join-Path $package.Root $file) -Destination $target
    $hashes[$file] = (Get-FileHash -LiteralPath $target).Hash
}
$staged = & "$PSScriptRoot\Validate-Content.ps1" -ContentRoot $folder
if ($staged.PackageSHA256 -ne $package.PackageSHA256) { throw 'Package changed during staging. Retry.' }
foreach ($file in $files) {
    if ((Get-FileHash -LiteralPath (Join-Path $package.Root $file)).Hash -ne $hashes[$file]) {
        throw 'Sources changed while packaging. Discard the local copy and retry.'
    }
}
# Compile and run the same Lua and JSON reader as the game on the staged files before zipping.
& "$PSScriptRoot/Test-NativeContent.ps1" -ContentRoot $folder | Out-Host
$metadata = [ordered]@{
    type=$kind;version=$package.Version;game=$package.BaseGame;schema=$package.Schema
    packageSHA256=$package.PackageSHA256;api=$package.EngineAPI;repositories=$revisions;files=$hashes
}
[IO.File]::WriteAllText("$folder\build-info.json",($metadata | ConvertTo-Json -Depth 5),[Text.UTF8Encoding]::new($false))
Add-Type -AssemblyName System.IO.Compression.FileSystem
[IO.Compression.ZipFile]::CreateFromDirectory($folder,"$folder.zip")
Write-Host "Local $kind at $folder.zip"
$folder
