[CmdletBinding()]
param([switch]$Offline, [switch]$DownloadOnly, [string]$SteamPath)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\Common.ps1"
$cache = Join-Path $BaronyDev downloads
$deps = Join-Path $BaronyDev deps
foreach ($path in $BaronyDev,$cache,$deps,"$deps\include","$deps\lib","$deps\bin") {
    Assert-BaronyDirectory $path
}
$lock = Get-Content -LiteralPath "$PSScriptRoot\dependencies.json" -Raw | ConvertFrom-Json

function Get-VerifiedDownload($Package, [string]$Name) {
    $file = Join-Path $cache $Name
    if (!(Test-Path -LiteralPath $file)) {
        if ($Offline) { throw "Not cached: $Name. Run setup online once." }
        Write-Host "Downloading $Name"
        $part = "$file.partial-$([guid]::NewGuid().ToString('N'))"
        & curl.exe --fail --silent --show-error --location --proto '=https' --retry 3 --connect-timeout 20 --max-time 300 --output $part $Package.url
        if ($LASTEXITCODE) { throw "Download failed: $($Package.url)" }
        if ((Get-FileHash -LiteralPath $part).Hash -ne $Package.sha256) { throw "Unexpected SHA-256 for $Name. Left untrusted download unused: $part" }
        [IO.File]::Move($part,$file)
    }
    if ((Get-FileHash -LiteralPath $file).Hash -ne $Package.sha256) {
        throw "Cache mismatch. Move $file aside and retry online."
    }
}

[void][IO.Directory]::CreateDirectory($cache)
Get-VerifiedDownload $lock.lua ([IO.Path]::GetFileName($lock.lua.url))
foreach ($a in $lock.archives) { Get-VerifiedDownload $a "$($a.name).zip" }
foreach ($h in $lock.headers) { Get-VerifiedDownload $h ([IO.Path]::GetFileName($h.path)) }
Write-Host 'All dependency downloads verified.'
if ($DownloadOnly) { return }

$tools = Get-BaronyTools
$steam = Find-BaronyGame $SteamPath
foreach ($sub in 'include\GL','include\KHR','lib','bin') {
    [void][IO.Directory]::CreateDirectory("$deps\$sub")
}
foreach ($a in $lock.archives) {
    Assert-BaronyDirectory "$cache\$($a.folder)"
    & tar.exe -xf "$cache\$($a.name).zip" -C $cache
    if ($LASTEXITCODE) { throw "Extraction failed for $($a.name)" }
    $folder = Join-Path $cache $a.folder
    if ($a.name -like 'SDL2*') {
        Copy-Item -Path "$folder\include\*.h" -Destination "$deps\include" -Force
        Copy-Item -Path "$folder\lib\x64\*.lib" -Destination "$deps\lib" -Force
        Copy-Item -LiteralPath "$folder\lib\x64\$($a.name).dll" -Destination "$deps\bin" -Force
    } elseif ($a.name -eq 'glew') {
        Copy-Item -Path "$folder\include\GL\*.h" -Destination "$deps\include\GL" -Force
        Copy-Item -LiteralPath "$folder\lib\Release\x64\glew32.lib" -Destination "$deps\lib" -Force
    } elseif ($a.name -eq 'rapidjson') {
        Copy-Item -LiteralPath "$folder\include\rapidjson" -Destination "$deps\include" -Recurse -Force
    }
}
foreach ($h in $lock.headers) {
    $name = [IO.Path]::GetFileName($h.path)
    Copy-Item -LiteralPath "$cache\$name" -Destination "$deps\include\$($h.path)" -Force
}

# Match the installed game's x64 exports. Ignore dumpbin's metadata and RVA headers.
foreach ($name in 'physfs','libpng16','zlib') {
    $dll = "$steam\$name.dll"
    Assert-BaronyX64 $tools $dll
    $rows = & $tools.Dump /exports $dll
    if ($LASTEXITCODE) { throw "Cannot read exports from $dll" }
    $symbols = @(foreach ($row in $rows) {
        if ($row -match '^\s*\d+\s+[0-9a-f]+\s+[0-9a-f]{8,16}\s+([A-Za-z_]\w*)\s*$') { $Matches[1] }
    })
    if ($symbols.Count -eq 0) { throw "No supported exports in $dll" }
    $def = "$deps\lib\$name.def"
    @("LIBRARY $name.dll",'EXPORTS') + $symbols | Set-Content -LiteralPath $def -Encoding ASCII
    & $tools.Lib /nologo /machine:x64 "/def:$def" "/out:$deps\lib\$name.lib"
    if ($LASTEXITCODE) { throw "Import library generation failed for $dll" }
}
