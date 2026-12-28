[CmdletBinding(DefaultParameterSetName='Audio')]
param(
    [Parameter(ParameterSetName='Audio')][switch]$Build,
    [Parameter(ParameterSetName='Audio')][switch]$Vanilla,
    [Parameter(ParameterSetName='Audio')][string]$ContentRoot,
    [Parameter(ParameterSetName='Silent',Mandatory=$true)][switch]$Fallback,
    [switch]$PrepareOnly,
    [switch]$SmokeTest
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\windows\Common.ps1"
if ($SmokeTest -and $PrepareOnly) { throw 'Choose either -SmokeTest or -PrepareOnly.' }
$mountRoot = $null
$dev = $BaronyDev
$runtime = if ($Fallback) { "$dev\runtime" } else { "$dev\runtime-fmod" }
$exe = "$runtime\barony.exe"
Assert-BaronyStopped $runtime
foreach ($path in $exe,"$runtime\fmod.dll") {
    if ((Test-Path -LiteralPath $path) -and ((Get-Item -LiteralPath $path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Refusing to overwrite a link: $path"
    }
}
if (!$Fallback) {
    if (!$Vanilla) {
        $package = & "$PSScriptRoot\Validate-Content.ps1" -ContentRoot $ContentRoot
        if ($package.Enabled) { $mountRoot = $package.Root }
    } elseif ($ContentRoot) { throw 'Choose a package or -Vanilla.' }
    if ($Build) { & "$PSScriptRoot\Build.ps1" }
    $release = "$dev\build-fmod\Release"
    foreach ($file in 'barony.exe','fmod.dll') {
        if (!(Test-Path -LiteralPath "$release\$file")) { throw "Missing $file. Run scripts\Setup.ps1 first." }
    }
    if (!(Test-Path "$runtime\SDL2_ttf.dll") -or !(Test-Path "$runtime\sound")) {
        & "$PSScriptRoot\Sync.ps1" -MissingOnly
    }
    Copy-Item -LiteralPath "$release\fmod.dll","$release\barony.exe" -Destination $runtime -Force
    # Retire only previously managed overrides, respecting receipt checks.
    & "$PSScriptRoot\Deploy-Content.ps1" -Remove
} elseif ($PrepareOnly) {
    Copy-Item -LiteralPath "$dev\build\Release\barony.exe" -Destination $runtime -Force
}
if (!(Test-Path -LiteralPath $exe -PathType Leaf)) { throw 'Missing executable. Run Setup.ps1 with the requested profile.' }
if ($PrepareOnly) { return }
$log = "$runtime\log.txt"
if (Test-Path -LiteralPath $log) {
    Move-Item -LiteralPath $log -Destination "$runtime\log.previous.txt" -Force
}
$previousRoot = $env:BARONY_CONTENT_ROOT
$previousDigest = $env:BARONY_CONTENT_SHA256
try {
    $env:BARONY_CONTENT_ROOT = $mountRoot
    $env:BARONY_CONTENT_SHA256 = if ($mountRoot) { $package.PackageSHA256 } else { $null }
    $options = @{ FilePath=$exe; WorkingDirectory=$runtime; PassThru=$true }
    if ($SmokeTest) { $options.WindowStyle = 'Hidden' }
    $process = Start-Process @options
} finally {
    $env:BARONY_CONTENT_ROOT = $previousRoot
    $env:BARONY_CONTENT_SHA256 = $previousDigest
}
try {
    $timer = [Diagnostics.Stopwatch]::StartNew()
    while ($timer.Elapsed.TotalSeconds -lt 90) {
        if ($process.WaitForExit(500)) { throw "Game exited with $($process.ExitCode). Check $log" }
        if (!(Test-Path -LiteralPath $log)) { continue }
        $lines = @(Get-Content -LiteralPath $log -Encoding UTF8)
        if (!$Fallback -and ($lines -match 'DISABLING AUDIO|\[FMOD\].*ailed to create')) {
            throw "Audio initialization failed. Check $log"
        }
        if ($lines -match 'running main loop\.') {
            if ($SmokeTest -and ($lines -match 'themes[/\\](merry|scarony)[/\\]')) {
                throw 'A seasonal asset path appeared in the startup log.'
            }
            if (!$Fallback) {
                $device = $lines -match '\[FMOD\]: Current audio device: \d+'
                if (!$device -or !($lines -match '\[FMOD\] Audio device found:')) {
                    throw "No FMOD output device confirmed. Check $log"
                }
                Write-Host $device[-1]
            }
            $mounted = @($lines | Where-Object { $_.Contains('[Content] Mounted ') })
            if ($mountRoot) {
                $marker = "[Content] Mounted $mountRoot (schema $($package.Schema), API $($package.EngineAPI),"
                if (!($mounted | Where-Object { $_.Contains($marker) })) {
                    throw "The game did not confirm the selected package. Close it and rebuild with -Build. Check $log"
                }
            } elseif ($mounted.Count) { throw "Unexpected package in the base profile. Check $log" }
            $process.Refresh()
            $process | Select-Object Id,Path,MainWindowTitle,Responding
            return
        }
    }
    throw "Startup not confirmed within 90 seconds. Check $log and the game window."
} finally {
    if ($SmokeTest -and !$process.HasExited) {
        $null = $process.CloseMainWindow()
        if (!$process.WaitForExit(8000)) {
            $process.Kill()
            $process.WaitForExit()
        }
    }
}
