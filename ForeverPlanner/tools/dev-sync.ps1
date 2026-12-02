# Turn the latest in-game capture (ForeverPlannerDump, /fpdev) into
# RecipeFixes.lua, then syntax-check. Local dev tool.
#
# Usage:  pwsh ForeverPlanner/tools/dev-sync.ps1 [-Watch] [-Wtf <path to WTF\Account>]
#   -Watch  keep running and sync again every time the dump file changes
#           (that is, after each /reload in game). Ctrl+C to stop.
param(
    [switch]$Watch,
    [string]$Wtf = "D:\Warcraft\World of Warcraft\_forever_\WTF\Account"
)
$ErrorActionPreference = "Stop"
$project = Split-Path $PSScriptRoot -Parent
$repo = Split-Path $project -Parent

$luajit = (Get-Command luajit -ErrorAction SilentlyContinue).Source
if (-not $luajit) { $luajit = Join-Path $env:LOCALAPPDATA "Programs\LuaJIT\bin\luajit.exe" }
if (-not (Test-Path $luajit)) { Write-Host "LuaJIT isn't installed: winget install DEVCOM.LuaJIT"; exit 1 }

function Find-Dump {
    Get-ChildItem -Path $Wtf -Recurse -Filter "ForeverPlannerDump.lua" -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Directory.Name -eq "SavedVariables" } |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
}

function Sync($dump) {
    Write-Host ""
    Write-Host "== $(Get-Date -Format 'HH:mm:ss') syncing $($dump.FullName)"
    Push-Location $project
    try {
        $report = & $luajit tools/verify-recipes.lua $dump.FullName --write
        $report | Select-String -Pattern '^==|^  [a-z-]+ +\d+$|^Wrote' | ForEach-Object { Write-Host $_.Line }
    } finally { Pop-Location }
    & pwsh -NoProfile -File (Join-Path $repo "tools\check-lua.ps1") | Write-Host
    $changed = git -C $repo status --short -- "ForeverPlanner/addon/ForeverPlanner/RecipeFixes.lua"
    if ($changed) { Write-Host "RecipeFixes.lua changed. Review with: git -C $repo diff ForeverPlanner/addon/ForeverPlanner/RecipeFixes.lua" }
    else { Write-Host "RecipeFixes.lua unchanged: the data already matches the game." }
}

$dump = Find-Dump
if (-not $dump) { Write-Host "No ForeverPlannerDump.lua under $Wtf. In game: /fpdev, Capture all."; exit 1 }
Sync $dump
if (-not $Watch) { exit 0 }

Write-Host "Watching for new captures (Ctrl+C to stop)..."
$last = $dump.LastWriteTime
while ($true) {
    Start-Sleep -Seconds 3
    $d = Find-Dump
    if ($d -and $d.LastWriteTime -gt $last) {
        Start-Sleep -Seconds 2   # let the game finish writing
        $last = $d.LastWriteTime
        Sync $d
    }
}
