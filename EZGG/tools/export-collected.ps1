# Export & summarize EZGGCollectedDB from WoW: Forever SavedVariables.
# Usage:
#   pwsh EZGG/tools/export-collected.ps1
#   pwsh EZGG/tools/export-collected.ps1 -SavedVars "D:\...\WTF\Account\...\SavedVariables\EZGG.lua"
param(
    [string]$SavedVars,
    [string]$OutJson = (Join-Path (Split-Path -Parent $PSScriptRoot) "dist\collected-forever.json")
)
$ErrorActionPreference = "Stop"

if (-not $SavedVars) {
    $candidates = Get-ChildItem -Path "D:\Warcraft\World of Warcraft\_forever_\WTF\Account" -Recurse -Filter "EZGG.lua" -ErrorAction SilentlyContinue |
        # Account-wide only (Account\<name>\SavedVariables). The per-character copy
        # (Account\<name>\<realm>\<character>\SavedVariables) never holds EZGGCollectedDB.
        Where-Object { $_.Directory.Name -eq "SavedVariables" -and $_.Directory.Parent.Parent.Name -eq "Account" } |
        Sort-Object LastWriteTime -Descending
    if ($candidates) {
        $SavedVars = $candidates[0].FullName
    }
}

if (-not $SavedVars -or -not (Test-Path $SavedVars)) {
    Write-Host "No EZGG SavedVariables found yet. Play WoW: Forever, /reload or log out, then run this script again." -ForegroundColor Yellow
    exit 0
}

$luajit = (Get-Command luajit -ErrorAction SilentlyContinue).Source
if (-not $luajit) {
    $guess = Join-Path $env:LOCALAPPDATA "Programs\LuaJIT\bin\luajit.exe"
    if (Test-Path $guess) { $luajit = $guess }
}
if (-not $luajit) {
    Write-Host "LuaJIT not found in PATH or $env:LOCALAPPDATA\Programs\LuaJIT\bin\luajit.exe" -ForegroundColor Red
    exit 1
}

$luaScript = @'
local svPath, outPath = arg[1], arg[2]
local env = {}
local chunk, err = loadfile(svPath)
assert(chunk, err)
setfenv(chunk, env)
chunk()

local db = env.EZGGCollectedDB
if type(db) ~= "table" then
    print("EZGGCollectedDB is empty in " .. svPath)
    os.exit(0)
end

local function countKeys(t)
    local n = 0
    if type(t) == "table" then for _ in pairs(t) do n = n + 1 end end
    return n
end

local npcSpawns, exactSpawns, nearSpawns, corpseSpawns, vendors, drops = 0, 0, 0, 0, 0, 0
local byMap = {}
local listings, priced, limited, tokenCost = 0, 0, 0, 0
for _, rec in pairs(db.npcs or {}) do
    if rec.v then vendors = vendors + 1 end
    for _, slot in pairs(rec.sells or {}) do
        listings = listings + 1
        if type(slot) == "table" then
            if slot.p or slot.c then priced = priced + 1 end
            if slot.lim then limited = limited + 1 end
            if slot.c then tokenCost = tokenCost + 1 end
        end
    end
    drops = drops + countKeys(rec.drops)
    for mapID, list in pairs(rec.s or {}) do
        byMap[mapID] = (byMap[mapID] or 0) + #list
        for _, pt in ipairs(list) do
            npcSpawns = npcSpawns + 1
            local a = pt[3] or 2
            if a == 1 then exactSpawns = exactSpawns + 1
            elseif a == 2 then nearSpawns = nearSpawns + 1
            else corpseSpawns = corpseSpawns + 1 end
        end
    end
end

print(string.format("Source: %s", svPath))
print(string.format("Build:  %s (%s)  TOC %s",
    tostring(db.meta and db.meta.build or "?"),
    tostring(db.meta and db.meta.buildNum or "?"),
    tostring(db.meta and db.meta.toc or "?")))
print(string.format("Totals: %d NPCs (%d exact, %d near, %d loot) | %d objects | %d quests | %d vendors | %d drops | %d manual pins",
    countKeys(db.npcs), exactSpawns, nearSpawns, corpseSpawns, countKeys(db.objects),
    countKeys(db.quests), vendors, drops, #(db.pins or {})))
print(string.format("Vendor stock: %d listings, %d with prices (%d limited stock, %d token/currency costs)",
    listings, priced, limited, tokenCost))

local zones = {}
for m, c in pairs(byMap) do
    local name = (db.maps and db.maps[m] and db.maps[m].name) or ("Map " .. tostring(m))
    zones[#zones + 1] = { m = m, name = name, c = c }
end
table.sort(zones, function(a, b) return a.c > b.c end)
if #zones > 0 then
    print("Zones:")
    for _, z in ipairs(zones) do
        print(string.format("  [%d] %-24s %d spots", z.m, z.name, z.c))
    end
end

-- Minimal JSON encoder (handles mixed string/number keys cleanly)
local function esc(s)
    return '"' .. s:gsub('\\', '\\\\'):gsub('"', '\\"'):gsub('\n', '\\n'):gsub('\r', '\\r'):gsub('\t', '\\t') .. '"'
end
local function isArray(t)
    local n = 0
    for k in pairs(t) do
        if type(k) ~= "number" or k <= 0 or math.floor(k) ~= k then return false end
        if k > n then n = k end
    end
    return n > 0 and n == #t
end
local function toJson(v)
    local tv = type(v)
    if tv == "nil" then return "null"
    elseif tv == "boolean" then return v and "true" or "false"
    elseif tv == "number" then return tostring(v)
    elseif tv == "string" then return esc(v)
    elseif tv == "table" then
        if isArray(v) then
            local out = {}
            for i = 1, #v do out[i] = toJson(v[i]) end
            return "[" .. table.concat(out, ",") .. "]"
        else
            local keys = {}
            for k in pairs(v) do keys[#keys + 1] = k end
            table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
            local out = {}
            for _, k in ipairs(keys) do
                out[#out + 1] = esc(tostring(k)) .. ":" .. toJson(v[k])
            end
            return "{" .. table.concat(out, ",") .. "}"
        end
    end
    return "null"
end

if outPath and outPath ~= "" then
    local f = assert(io.open(outPath, "wb"))
    f:write(toJson(db))
    f:close()
    print("Exported JSON -> " .. outPath)
end
'@

$tmp = [System.IO.Path]::GetTempFileName() + ".lua"
New-Item -ItemType Directory -Path (Split-Path -Parent $OutJson) -Force | Out-Null
try {
    Set-Content -Path $tmp -Value $luaScript -Encoding UTF8
    & $luajit $tmp $SavedVars $OutJson
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
} finally {
    Remove-Item $tmp -Force -ErrorAction SilentlyContinue
}
