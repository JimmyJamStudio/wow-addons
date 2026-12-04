# Rebuild docs/WRITS.md, docs/data/writs.json and addon/ForeverPlanner/TradeData.lua from the installed QuestieDB
# (Forever data) and the embedded LibProfessionDB.
#   pwsh ForeverPlanner/tools/writs/build-writs.ps1 [-QuestieDB <folder>]
param(
    [string]$QuestieDB = "D:\Warcraft\World of Warcraft\_forever_\Interface\AddOns\QuestieDB"
)
$ErrorActionPreference = "Stop"
$here = $PSScriptRoot
$docs = Join-Path $here "..\..\docs"
$tmp = Join-Path ([IO.Path]::GetTempPath()) "fp-writs"
New-Item -ItemType Directory -Force $tmp, (Join-Path $docs "data") | Out-Null

$luajit = (Get-Command luajit -ErrorAction SilentlyContinue).Source
if (-not $luajit) { $luajit = "$env:LOCALAPPDATA\Programs\LuaJIT\bin\luajit.exe" }

python (Join-Path $here "qdb.py") (Join-Path $QuestieDB "QuestieDB_Forever.toc") "$tmp\qdb.json"
& $luajit (Join-Path $here "crafted.lua") | Out-File -Encoding utf8NoBOM "$tmp\crafted.tsv"
python (Join-Path $here "writs.py") "$tmp\qdb.json" (Join-Path $QuestieDB "src\corrections\enum\zones.lua") "$tmp\crafted.tsv" (Join-Path $docs "data\writs.json")
python (Join-Path $here "writs_md.py") (Join-Path $docs "data\writs.json") | Out-File -Encoding utf8NoBOM (Join-Path $docs "WRITS.md")
& $luajit (Join-Path $here "trade-recipes.lua") | Out-File -Encoding utf8NoBOM "$tmp\trade.tsv"
python (Join-Path $here "gen-trade.py") "$tmp\qdb.json" (Join-Path $docs "data\writs.json") "$tmp\trade.tsv" (Join-Path $here "honored.txt") (Join-Path $here "..\..\addon\ForeverPlanner\TradeData.lua") (Join-Path $QuestieDB "support\Forever\Zones\areaIdToUiMapId.lua")
Write-Host "Wrote docs/WRITS.md, docs/data/writs.json and addon/ForeverPlanner/TradeData.lua"
