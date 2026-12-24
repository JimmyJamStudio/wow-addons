# Offline tests for EZGG-Uploader.ps1: SavedVariables splitting and what testers send.
# Usage: pwsh EZGG/tools/uploader/test-uploader.ps1   (also runs under Windows PowerShell 5.1)
$ErrorActionPreference = "Stop"
$env:EZGG_UPLOADER_NO_MAIN = "1"
. (Join-Path $PSScriptRoot "EZGG-Uploader.ps1")
$env:EZGG_UPLOADER_NO_MAIN = $null

$fails = 0
function Check([string]$name, [bool]$ok) {
    if ($ok) { Write-Host "  ok   $name" } else { Write-Host "  FAIL $name" -ForegroundColor Red; $script:fails++ }
}

# Written the way WoW: Forever writes SavedVariables: CRLF, no indentation,
# strings that hold braces, quotes and an escaped line break.
$sv = @(
    ""
    "EZGGCollectedDB = {"
    "[""npcs""] = {"
    "[123] = {"
    "[""n""] = ""Brace } and { inside"","
    "[""note""] = ""say \""hi\"" {"","
    "},"
    "},"
    "[""pins""] = {"
    "{"
    "[""note""] = ""my secret spot"","
    "},"
    "},"
    "[""schema""] = 7,"
    "[""quests""] = {"
    "[""q""] = ""line one\"
    "Fake = { line two"","
    "},"
    "}"
    "EZGGMarketDB = {"
    "[""shop""] = {"
    "[""Copper Ore""] = 20,"
    "},"
    "[""realms""] = {"
    "[""Forever""] = {"
    "[2770] = 1500,"
    "},"
    "},"
    "[""version""] = 3,"
    "[""watch""] = {"
    "},"
    "}"
    "EZGGLedgerDB = {"
    "[""chars""] = {"
    "[""Forever-Somebody""] = 123456,"
    "},"
    "}"
    "EZGGAccountDB = nil"
) -join "`r`n"

$split = Split-SavedVariables $sv
Check "finds the three tables and skips nil" ((@($split.Keys) -join ",") -eq "EZGGCollectedDB,EZGGMarketDB,EZGGLedgerDB")
Check "collected entries counted at depth 1" ($split["EZGGCollectedDB"].Entries.Count -eq 4)
Check "keys read" ((@($split["EZGGCollectedDB"].Entries | ForEach-Object { Get-EntryKey $_ }) -join ",") -eq "npcs,pins,schema,quests")

$world = Select-SavedTable $split "EZGGCollectedDB" $TesterParts.EZGGCollectedDB
Check "world keeps npcs" ($world -match 'Brace \} and \{ inside')
Check "world keeps the escaped line break" ($world -match 'Fake = \{ line two')
Check "world drops pins" (-not ($world -match 'secret spot'))

$market = Select-SavedTable $split "EZGGMarketDB" $TesterParts.EZGGMarketDB
Check "market keeps realms" ($market -match '\[2770\] = 1500')
Check "market keeps version" ($market -match '"version"\] = 3')
Check "market drops shop list" (-not ($market -match 'Copper Ore'))
Check "market drops watch list" (-not ($market -match 'watch'))

Check "ledger is never selected" ($null -eq (Select-SavedTable $split "EZGGAccountDB" $TesterParts.EZGGAccountDB))

$tips = "[""l""] = {`r`n""Wand"",`r`n""|cff00ff00<Made by Some Player>|r"",`r`n""|cnGREEN:<Made by Other Player>|r"", -- [3]`r`n""Chance on hit: <5 sec"",`r`n},`r`n"
$clean = Remove-NameLines $tips
Check "crafter names are removed" (-not ($clean -match 'Player'))
Check "other item text stays" ($clean -match '"Wand"' -and $clean -match '<5 sec' -and $clean -match '\},')

# The rebuilt text must still be valid Lua with the same values.
$luajit = (Get-Command luajit -ErrorAction SilentlyContinue).Source
if ($luajit) {
    $tmp = [IO.Path]::GetTempFileName()
    [IO.File]::WriteAllText($tmp, $world + $market + @'
assert(EZGGCollectedDB.npcs[123].n == "Brace } and { inside")
assert(EZGGCollectedDB.npcs[123].note == 'say "hi" {')
assert(EZGGCollectedDB.quests.q == "line one\nFake = { line two")
assert(EZGGCollectedDB.pins == nil and EZGGCollectedDB.schema == 7)
assert(EZGGMarketDB.realms.Forever[2770] == 1500 and EZGGMarketDB.shop == nil)
print("lua ok")
'@)
    $out = & $luajit $tmp 2>&1
    Remove-Item $tmp
    Check "rebuilt tables load in Lua with the same values" ("$out" -eq "lua ok")
} else {
    Write-Host "  skip Lua round trip (LuaJIT not installed)"
}

# Speed on a file the size of a well-used collector (about 8 MB).
$sb = New-Object Text.StringBuilder
[void]$sb.Append("`r`nEZGGCollectedDB = {`r`n[""npcs""] = {`r`n")
for ($i = 1; $i -le 40000; $i++) {
    [void]$sb.Append("[$i] = {`r`n[""n""] = ""Npc number $i"",`r`n[""s""] = {`r`n{`r`n[""x""] = 0.4123,`r`n[""y""] = 0.5531,`r`n[""m""] = 1411,`r`n},`r`n},`r`n[""lvl""] = 12,`r`n},`r`n")
}
[void]$sb.Append("},`r`n[""pins""] = {`r`n},`r`n}`r`n")
$big = $sb.ToString()
$t = [Diagnostics.Stopwatch]::StartNew()
$bigWorld = Select-SavedTable (Split-SavedVariables $big) "EZGGCollectedDB" $TesterParts.EZGGCollectedDB
$t.Stop()
Write-Host ("  info {0:N1} MB split in {1:N1} s" -f ($big.Length / 1MB), $t.Elapsed.TotalSeconds)
Check "big file keeps every npc" ($bigWorld -match 'Npc number 40000"')

if ($fails -gt 0) { Write-Host "$fails failed" -ForegroundColor Red; exit 1 }
Write-Host "All uploader tests passed." -ForegroundColor Green
