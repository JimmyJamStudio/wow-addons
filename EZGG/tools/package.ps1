# Build clean release zips for EZGG:
#   1. dist/EZGG-<version>.zip                    (CurseForge / manual AddOns zip)
#   2. dist/EZGG-<version>-Windows-Installer.zip  (Easy double-click Windows installer)
#
# Usage:  pwsh EZGG/tools/package.ps1
$ErrorActionPreference = "Stop"

$toolsDir   = $PSScriptRoot
$projectDir = Split-Path -Parent $toolsDir
$repoDir    = Split-Path -Parent $projectDir
$addonSrc   = Join-Path $projectDir "addon\EZGG"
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
if (-not $luajit -and $env:CI) {
    Write-Host "LuaJIT isn't installed on the build server, so lint and tests can't run." -ForegroundColor Red
    exit 1
}
if ($luajit) {
    Write-Host "== Running static global/lint checks..." -ForegroundColor Cyan
    $addonLua = Get-ChildItem -Path $addonSrc -Filter "*.lua" -File | Select-Object -ExpandProperty FullName
    & $luajit (Join-Path $toolsDir "lint-lua.lua") $addonLua
    if ($LASTEXITCODE -ne 0) { exit 1 }

    Write-Host "== Running offline unit tests..." -ForegroundColor Cyan
    Push-Location $projectDir
    try {
        $tests = @(
            @("tools\test-questmarks.lua", "addon\EZGG"),
            @("tools\test-keep.lua",       "addon\EZGG"),
            @("tools\test-attune.lua",     "addon\EZGG\Attune.lua"),
            @("tools\test-dungeons.lua",   "addon\EZGG"),
            @("tools\test-merchant.lua",   "addon\EZGG"),
            @("tools\test-shopping.lua",   "addon\EZGG\Goals.lua"),
            @("tools\test-trade.lua",      "addon\EZGG"),
            @("tools\test-tracker.lua",    "addon\EZGG"),
            @("tools\test-crafting.lua",   "addon\EZGG"),
            @("tools\test-mount.lua",      "addon\EZGG"),
            @("tools\test-travel.lua",     "addon\EZGG"),
            @("tools\test-collector.lua",  "addon\EZGG"),
            @("tools\test-secrets.lua",    "addon\EZGG"),
            @("tools\test-undermine.lua",  "addon\EZGG"),
            @("tools\test-tooltips.lua",   "addon\EZGG"),
            @("tools\test-profit.lua",     "addon\EZGG"),
            @("tools\test-lookup.lua",     "addon\EZGG"),
            @("tools\test-ledger.lua",     "addon\EZGG"),
            @("tools\test-gather.lua",     "addon\EZGG"),
            @("tools\test-raid.lua",       "addon\EZGG"),
            @("tools\test-combatlog.lua",  "addon\EZGG"),
            @("tools\test-talents.lua",    "addon\EZGG"),
            @("tools\test-partywatch.lua", "addon\EZGG"),
            @("tools\test-rep.lua",       "addon\EZGG"),
            @("tools\test-session.lua",   "addon\EZGG"),
            @("tools\test-gear.lua",      "addon\EZGG"),
            @("tools\test-shottimer.lua", "addon\EZGG"),
            @("tools\test-blocked.lua",   "addon\EZGG"),
            @("tools\test-questdata.lua",   "addon\EZGG"),
            @("tools\test-questpins.lua",   "addon\EZGG"),
            @("tools\test-questinfo.lua",   "addon\EZGG"),
            @("tools\test-dawn.lua",       "addon\EZGG"),
            @("tools\test-queue.lua",      "addon\EZGG"),
            @("tools\test-bars.lua",       "addon\EZGG"),
            @("tools\test-waypoint.lua",   "addon\EZGG"),
            @("tools\test-market.lua",     "addon\EZGG"),
            @("tools\test-disenchant.lua", "addon\EZGG"),
            @("tools\test-fishing.lua",    "addon\EZGG"),
            @("tools\test-core.lua",       "addon\EZGG"),
            @("tools\test-restock.lua",    "addon\EZGG"),
            @("tools\test-market-mail.lua", "addon\EZGG"),
            @("tools\test-news.lua",       "addon\EZGG"),
            @("tools\test-sources.lua",    "addon\EZGG")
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

# The data uploader isn't part of the add-on, but its tests run with the rest.
Write-Host "== Testing the data uploader..." -ForegroundColor Cyan
& pwsh -NoProfile -File (Join-Path $toolsDir "uploader\test-uploader.ps1") | Out-Null
if ($LASTEXITCODE -ne 0) { Write-Host "FAIL: tools\uploader\test-uploader.ps1" -ForegroundColor Red; exit 1 }
Write-Host "  OK tools\uploader\test-uploader.ps1" -ForegroundColor Green

# 3. Read version from EZGG.toc
$version = "0.1.0"
$tocFile = Join-Path $addonSrc "EZGG.toc"
$verLine = Get-Content $tocFile | Where-Object { $_ -match "^##\s*Version:\s*(.+)$" } | Select-Object -First 1
if ($verLine -match "^##\s*Version:\s*(.+)$") { $version = $Matches[1].Trim() }

# Players see News.lua's card after updating; a release without one says nothing.
$newsFile = Join-Path $addonSrc "News.lua"
if (-not (Select-String -Path $newsFile -SimpleMatch "version = `"$version`"" -Quiet)) {
    Write-Host "Note: News.lua has no 'What's new' card for $version. Add one before releasing if anything changes how EZGG works." -ForegroundColor Yellow
}

New-Item -ItemType Directory -Path $distDir -Force | Out-Null
$stageBase = Join-Path $distDir "_stage"
if (Test-Path $stageBase) { Remove-Item $stageBase -Recurse -Force }

try {
    # --- Package 1: Pure CurseForge / AddOns zip ---
    $cfStage = Join-Path $stageBase "cf"
    $cfAddon = Join-Path $cfStage "EZGG"
    New-Item -ItemType Directory -Path $cfStage -Force | Out-Null
    Copy-Item -Path $addonSrc -Destination $cfAddon -Recurse -Force

    $cfZip = Join-Path $distDir "EZGG-$version.zip"
    if (Test-Path $cfZip) { Remove-Item $cfZip -Force }
    Compress-Archive -Path $cfAddon -DestinationPath $cfZip -CompressionLevel Optimal

    # --- Package 2: Friendly Windows Installer zip ---
    $instStage = Join-Path $stageBase "installer"
    New-Item -ItemType Directory -Path $instStage -Force | Out-Null
    Copy-Item -Path $addonSrc -Destination (Join-Path $instStage "EZGG") -Recurse -Force
    Copy-Item -Path (Join-Path $toolsDir "Install EZGG.bat") -Destination $instStage -Force
    Copy-Item -Path (Join-Path $toolsDir "install.ps1") -Destination $instStage -Force

    $howTo = @"
EZGG v$version (WoW: Forever)
========================================

EASY INSTALL (Windows):
  1. Right-click this zip file and choose "Extract All..." first.
  2. Open the extracted folder and double-click:
        Install EZGG.bat
  3. The Setup window will auto-find your WoW: Forever folder -- click
     "Install EZGG" and check the Recommended Companion Add-ons!
  4. Launch WoW: Forever and type /ezgg in chat.

MANUAL INSTALL:
  Copy the "EZGG" folder into:
    World of Warcraft\_forever_\Interface\AddOns\EZGG

RECOMMENDED COMPANION ADD-ONS (OPTIONAL):
  EZGG works on its own, and automatically unlocks extra features
  if you also install these free WoW: Forever add-ons from CurseForge:

  - TomTom       On-screen arrows to dungeon quest givers, writs & attunements
                 https://www.curseforge.com/wow/addons/tomtom

  - QuestieDB    Quest-drop mob marks, item/vendor sources, pet food & inns
                 https://www.curseforge.com/wow/addons/questiedb
                 (Or install Questie -- it pulls in QuestieDB automatically:
                  https://www.curseforge.com/wow/addons/questie)

  - Auctionator  Live AH prices & one-click goal/writ auction house searches
                 https://www.curseforge.com/wow/addons/auctionator

TIPS IN GAME:
  - /ezgg           Open the Hub and return to your last tab
  - /ezgg home      Find shortcuts and see your progress
  - /ezgg tour      Take the quick tour
  - /ezgg settings  Select Simple & Search to find a feature
  - /ezgg dungeons  Dungeon quest prep by faction with prereqs & arrows (or /ezgg mara)
  - /ezgg craft     Crafting planner, craft goals, Craftsman's Writs & Merchant's Favor
  - /ezgg marks     See quest enemies & pickups currently being watched
  - /ezgg tweaks    Recommended visual & QoL console commands (optional one-click Apply)
  - Press V       Turn on enemy nameplates so quest mobs get floating raid icons!
"@
    Set-Content -Path (Join-Path $instStage "HOW TO INSTALL.txt") -Value $howTo -Encoding UTF8

    $instZip = Join-Path $distDir "EZGG-$version-Windows-Installer.zip"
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
