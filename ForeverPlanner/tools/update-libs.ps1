# Refresh the libraries embedded in addon/ForeverPlanner/libs from the copies
# installed in the game's AddOns folder.
#
# Embedded so players don't have to install ProfessionDB plus its Ace3 and
# VersionCheck dependencies. We embed only what the recipe database needs:
# LibStub, LibProfessionDB-1.0.lua and its WoW Forever data. ProfessionDB.lua
# (the VersionCheck hook that needs Ace3) is left out.
#
# Usage:  pwsh tools/update-libs.ps1 [-AddOns <path to Interface\AddOns>]
param(
    [string]$AddOns = "D:\Warcraft\World of Warcraft\_forever_\Interface\AddOns"
)
$ErrorActionPreference = "Stop"

$src  = Join-Path $AddOns "ProfessionDB"
$libs = Join-Path $PSScriptRoot "..\addon\ForeverPlanner\libs"
$libs = [System.IO.Path]::GetFullPath($libs)
$toc  = Join-Path $src "ProfessionDB_Camelot.toc"   # the Forever TOC
if (-not (Test-Path $toc)) { throw "ProfessionDB not found at $src" }

$dest = Join-Path $libs "LibProfessionDB"
if (Test-Path $dest) { Remove-Item $dest -Recurse -Force }
New-Item -ItemType Directory -Force $dest | Out-Null
New-Item -ItemType Directory -Force (Join-Path $libs "LibStub") | Out-Null

Copy-Item (Join-Path $src "libs\LibStub\LibStub.lua") (Join-Path $libs "LibStub\LibStub.lua") -Force
Copy-Item (Join-Path $src "LibProfessionDB-1.0.lua") $dest -Force
Copy-Item (Join-Path $src "LICENSE") $dest -Force

# Data files in the TOC's own order (core before locale names).
$version = ""
$files = @()
foreach ($line in Get-Content $toc) {
    if ($line -match '^## Version:\s*(.+)$') { $version = $Matches[1].Trim() }
    if ($line -match '^Data\\Forever\\') { $files += $line.Trim() }
}
foreach ($f in $files) {
    $to = Join-Path $dest $f
    New-Item -ItemType Directory -Force (Split-Path $to) | Out-Null
    Copy-Item (Join-Path $src $f) $to -Force
}

# One XML that loads the library, then its data.
$xml = @('<Ui xmlns="http://www.blizzard.com/wow/ui/">',
         '    <Script file="LibProfessionDB-1.0.lua"/>')
foreach ($f in $files) { $xml += "    <Script file=`"$f`"/>" }
$xml += '</Ui>'
Set-Content -Path (Join-Path $dest "LibProfessionDB.xml") -Value $xml -Encoding utf8NoBOM

$note = @"
Embedded copy of LibProfessionDB-1.0 from ProfessionDB $version by Pimptasty (MIT, see LICENSE).
https://www.curseforge.com/wow/addons/professiondb (project 1558781)
Only the library and its WoW Forever data are included. Refresh with tools/update-libs.ps1.
"@
Set-Content -Path (Join-Path $dest "SOURCE.txt") -Value $note -Encoding utf8NoBOM

Write-Host "Embedded ProfessionDB $version : $($files.Count) data files -> $dest"
