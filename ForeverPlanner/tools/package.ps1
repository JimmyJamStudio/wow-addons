# Build clean release zips for Forever Planner:
#   1. dist/ForeverPlanner-<version>.zip                    (CurseForge / manual AddOns zip)
#   2. dist/ForeverPlanner-<version>-Windows-Installer.zip  (Easy double-click Windows installer)
#
# Usage:  pwsh ForeverPlanner/tools/package.ps1
$ErrorActionPreference = "Stop"

$toolsDir   = $PSScriptRoot
$projectDir = Split-Path -Parent $toolsDir
$repoDir    = Split-Path -Parent $projectDir
$addonSrc   = Join-Path $projectDir "addon\ForeverPlanner"
$distDir    = Join-Path $projectDir "dist"

# 1. Syntax-check every Lua file
Write-Host "== Checking Lua syntax..." -ForegroundColor Cyan
& pwsh -NoProfile -File (Join-Path $repoDir "tools\check-lua.ps1")
if ($LASTEXITCODE -ne 0) { exit 1 }

# 2. Run all offline LuaJIT tests (if LuaJIT is installed)
$luajit = (Get-Command luajit -ErrorAction SilentlyContinue).Source
if (-not $luajit) {
    $guess = Join-Path $env:LOCALAPPDATA "Programs\LuaJIT\bin\luajit.exe"
    if (Test-Path $guess) { $luajit = $guess }
}
if ($luajit) {
    Write-Host "== Running offline unit tests..." -ForegroundColor Cyan
    Push-Location $projectDir
    try {
        $tests = @(
            @("tools\test-questmarks.lua", "addon\ForeverPlanner"),
            @("tools\test-keep.lua",       "addon\ForeverPlanner"),
            @("tools\test-attune.lua",     "addon\ForeverPlanner\Attune.lua"),
            @("tools\test-shopping.lua",   "addon\ForeverPlanner\Goals.lua"),
            @("tools\test-trade.lua",      "addon\ForeverPlanner")
        )
        foreach ($t in $tests) {
            & $luajit $t[0] $t[1] | Out-Null
            if ($LASTEXITCODE -ne 0) {
                Write-Host "FAIL: $($t[0])" -ForegroundColor Red
                exit 1
            }
            Write-Host "  OK $($t[0])" -ForegroundColor Green
        }
    } finally { Pop-Location }
}

# 3. Read version from ForeverPlanner.toc
$version = "0.1.0"
$tocFile = Join-Path $addonSrc "ForeverPlanner.toc"
$verLine = Get-Content $tocFile | Where-Object { $_ -match "^##\s*Version:\s*(.+)$" } | Select-Object -First 1
if ($verLine -match "^##\s*Version:\s*(.+)$") { $version = $Matches[1].Trim() }

New-Item -ItemType Directory -Path $distDir -Force | Out-Null
$stageBase = Join-Path $distDir "_stage"
if (Test-Path $stageBase) { Remove-Item $stageBase -Recurse -Force }

try {
    # --- Package 1: Pure CurseForge / AddOns zip ---
    $cfStage = Join-Path $stageBase "cf"
    $cfAddon = Join-Path $cfStage "ForeverPlanner"
    New-Item -ItemType Directory -Path $cfStage -Force | Out-Null
    Copy-Item -Path $addonSrc -Destination $cfAddon -Recurse -Force

    $cfZip = Join-Path $distDir "ForeverPlanner-$version.zip"
    if (Test-Path $cfZip) { Remove-Item $cfZip -Force }
    Compress-Archive -Path $cfAddon -DestinationPath $cfZip -CompressionLevel Optimal

    # --- Package 2: Friendly Windows Installer zip ---
    $instStage = Join-Path $stageBase "installer"
    New-Item -ItemType Directory -Path $instStage -Force | Out-Null
    Copy-Item -Path $addonSrc -Destination (Join-Path $instStage "ForeverPlanner") -Recurse -Force
    Copy-Item -Path (Join-Path $toolsDir "Install ForeverPlanner.bat") -Destination $instStage -Force
    Copy-Item -Path (Join-Path $toolsDir "install.ps1") -Destination $instStage -Force

    $howTo = @"
Forever Planner v$version (WoW: Forever)
========================================

EASY INSTALL (Windows):
  1. Right-click this zip file and choose "Extract All..." first.
  2. Open the extracted folder and double-click:
        Install ForeverPlanner.bat
  3. It will auto-find your WoW: Forever folder -- press Enter to install!
  4. Launch WoW: Forever and type /fp in chat.

MANUAL INSTALL:
  Copy the "ForeverPlanner" folder into:
    World of Warcraft\_forever_\Interface\AddOns\ForeverPlanner

TIPS IN GAME:
  - /fp         Open options (restock, don't-sell guard, quest marks)
  - /fp craft   Crafting planner, craft goals, Craftsman's Writs & Merchant's Favor
  - /fp marks   See quest enemies & pickups currently being watched
  - /fp tweaks  Recommended visual & QoL console commands (optional one-click Apply)
  - Press V     Turn on enemy nameplates so quest mobs get floating raid icons!

Works standalone. Automatically enhances itself if you also have QuestieDB, Auctionator, or TomTom.
"@
    Set-Content -Path (Join-Path $instStage "HOW TO INSTALL.txt") -Value $howTo -Encoding UTF8

    $instZip = Join-Path $distDir "ForeverPlanner-$version-Windows-Installer.zip"
    if (Test-Path $instZip) { Remove-Item $instZip -Force }
    Compress-Archive -Path (Join-Path $instStage "*") -DestinationPath $instZip -CompressionLevel Optimal

    Write-Host ""
    Write-Host "Built release packages in $distDir :" -ForegroundColor Green
    Get-Item $cfZip, $instZip | ForEach-Object {
        Write-Host ("  {0}  ({1:N0} KB)" -f $_.Name, ($_.Length / 1KB))
    }
} finally {
    if (Test-Path $stageBase) { Remove-Item $stageBase -Recurse -Force }
}
