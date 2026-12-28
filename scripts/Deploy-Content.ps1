[CmdletBinding()]
param([switch]$Remove)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

# Manage only the optional native file. Never mirror the base data directory.
$workspace = (Get-Item -LiteralPath "$PSScriptRoot\..\..").FullName
$dev = Join-Path $workspace 'BaronyDev'
$runtime = Join-Path $dev 'runtime-fmod'
$work = Join-Path $dev 'content-staging'
$target = Join-Path $runtime 'data\gameplaymodifiers.json'
$receipt = Join-Path $work 'runtime-fmod-gameplaymodifiers.sha256'

function Assert-PlainPath([string]$Path, [bool]$Directory) {
    $entry = Get-Item -LiteralPath $Path -Force
    if ($entry.PSIsContainer -ne $Directory -or ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Unexpected type or link: $Path"
    }
}

foreach ($dir in $dev,$runtime,"$runtime\data") { Assert-PlainPath $dir $true }
Assert-PlainPath "$runtime\barony.exe" $false
if (Get-Process -Name barony -ErrorAction SilentlyContinue | Where-Object { !$_.Path -or $_.Path -eq "$runtime\barony.exe" }) {
    throw 'Close the development game before changing content.'
}
if (!$Remove) {
    $content = & "$PSScriptRoot\Validate-Content.ps1"
    $Remove = !$content.Enabled
}
if (Test-Path -LiteralPath $work) { Assert-PlainPath $work $true }
$existing = Test-Path -LiteralPath $target
if ($existing -ne (Test-Path -LiteralPath $receipt)) {
    throw "Unmanaged file or missing deployment state. Inspect $target and $receipt before retrying."
}
if ($existing) {
    Assert-PlainPath $target $false
    Assert-PlainPath $receipt $false
    $previous = (Get-FileHash -LiteralPath $target).Hash
    if ([IO.File]::ReadAllText($receipt).Trim() -cne $previous) {
        throw "Local edits detected at $target. Preserve them before replacing the file."
    }
}
if ($Remove -and !$existing) { Write-Verbose 'No legacy deployment to retire.'; return }
if (!$Remove -and $existing -and $previous -ceq $content.SHA256) {
    Write-Host "Legacy gameplay modifiers are current."
    return
}

# The old file and receipt stay outside the game as a rollback pair.
$transaction = Join-Path $work ("game-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $transaction -Force | Out-Null
$backup = Join-Path $transaction 'previous.json'
$oldReceipt = Join-Path $transaction 'previous.sha256'
$staged = Join-Path $transaction 'new.json'
$newReceipt = Join-Path $transaction 'new.sha256'
if (!$Remove) {
    Copy-Item -LiteralPath $content.File -Destination $staged
    if ((Get-FileHash -LiteralPath $staged).Hash -cne $content.SHA256) { throw 'Source changed while staging. Retry.' }
    Set-Content -LiteralPath $newReceipt -Value $content.SHA256 -Encoding ASCII
}

$installed = $false
try {
    if ($existing) {
        [IO.File]::Move($target,$backup)
        [IO.File]::Move($receipt,$oldReceipt)
    }
    if (!$Remove) {
        [IO.File]::Move($staged,$target)
        $installed = $true
        [IO.File]::Move($newReceipt,$receipt)
    }
} catch {
    if ($installed) { [IO.File]::Move($target,$staged) }
    if (Test-Path -LiteralPath $backup) { [IO.File]::Move($backup,$target) }
    if (Test-Path -LiteralPath $oldReceipt) { [IO.File]::Move($oldReceipt,$receipt) }
    throw
}
if ($Remove) { Write-Host "Retired legacy gameplay modifiers. Previous file saved at $backup" }
else { Write-Host "Installed $($content.Version) in $target." }
