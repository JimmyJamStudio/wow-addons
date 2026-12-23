-- Offline test of SourceFixes.lua against the real embedded LibProfessionDB data.
--   luajit tools/test-sources.lua addon/EZGG
local dir = arg[1] or "addon/EZGG"
local function fails(c, m) if not c then io.stderr:write("FAIL: " .. tostring(m) .. "\n"); os.exit(1) end end
local lib = { sources = {}, sourceNames = {} }
function lib:LoadSourceNames(t) for id, n in pairs(t) do self.sourceNames[id] = n end end
function lib:LoadSources(t) for id, k in pairs(t) do self.sources[id] = self.sources[id] or {}; for a, b in pairs(k) do self.sources[id][a] = b end end end
setmetatable(lib, { __index = function() return function() end end }) -- other loaders: not needed here
function LibStub() return lib end
local core = dir .. "/libs/LibProfessionDB/Data/Forever/_core/"
assert(loadfile(core .. "Sources.lua"))()
assert(loadfile(core .. "SourceNames.lua"))()
lib.vendorCosts = { [1213622] = { [256732] = { { c = 3402, n = 240 } } } }
lib.sourceFactions = {}
lib.sources[1213622] = { v = { 256732 } }  -- Alynsia, Alliance
lib.sources[1317963] = { v = { 256730 } }

local FP = {}
assert(loadfile(dir .. "/SourceFixes.lua"))("EZGG", FP)
local before = 0
for _ in pairs(lib.sources) do before = before + 1 end
local salt = lib.sources[2158].dn
FP.ApplySourceFixes(lib)
FP.ApplySourceFixes(lib) -- twice is the same as once

for spell, kinds in pairs(lib.sources) do
    for _, key in ipairs({ "t", "v", "d" }) do
        for _, id in ipairs(kinds[key] or {}) do
            fails(not FP.SOURCE_FIXES.notInForever[id], "recipe " .. spell .. " still lists NPC " .. id)
        end
        fails(not kinds[key] or #kinds[key] > 0, "no empty lists")
    end
end
for spell in pairs(FP.SOURCE_FIXES.replace) do
    local s = lib.sources[spell]
    fails(s and not s.d and #s.c == 1 and lib.sourceNames[s.c[1]], "recipe " .. spell .. " comes from a named chest")
end
fails(lib.sourceNames[lib.sources[22927].c[1]]:find("Knot Thimblejack", 1, true), "Hide of the Wild: Knot Thimblejack's Cache")
fails(lib.sources[19075].d[2] == 7027, "Heavy Scorpid Leggings still drops from Blackrock Slayer")
fails(#lib.sources[10003].t > 0, "a specialization recipe keeps its real trainers")
fails(lib.sources[2158].dn == salt, "untouched totals stay the same")
local after = 0
for _ in pairs(lib.sources) do after = after + 1 end
fails(after == before + 1, "no recipe entry disappears, one is added")
fails(lib.sources[1254967].d[1] == 10499 and lib.sourceNames[10499]:find("Spectral Researcher", 1, true), "Pristine Scorpid Leggings drops from Spectral Researcher")

local favor = lib.sources[1213622].v
fails(#favor == 2 and favor[2] == 248199 and lib.sourceNames[248199] == "Beneris", "the Horde twin is added once")
fails(lib.vendorCosts[1213622][248199][1].n == 240 and lib.sourceFactions[248199] == "Horde", "with its price and faction")
fails(#lib.sources[1317963].v == 1, "recipes not on record at the Horde vendor stay Alliance only")

-- Recipes the library has no source for: QuestieDB first, then the built-in list.
local items = { [1] = 250000, [2] = 250001, [3] = 238300, [4] = 250003, [5] = 250004, [6] = 250005, [1263034] = 273092 }
local own = { [7] = { trainer = { { id = 5, name = "Bob" }, total = 1 } } }
local L2 = { GetRecipeSources = function(_, id) return own[id] end, GetRecipeItem = function(_, id) return items[id] end }
fails(FP.RecipeSources(L2, 7).trainer[1].name == "Bob", "the library's own source wins")
fails(FP.RecipeSources(L2, 1263034).drop[1].name == "Sneed", "without QuestieDB: the built-in list")
fails(FP.RecipeSources(L2, 1263034).drop[1].zone == "The Deadmines", "with its dungeon")
fails(#FP.RecipeSources(L2, 1257378).drop == 4 and FP.RecipeSources(L2, 1257378).drop.total == 4, "several bosses")
fails(FP.RecipeSources(L2, 1301445).vendor[1].name:find("Nightclaw", 1, true), "Nightclaw Druids patterns")
fails(FP.RecipeSources(L2, 1301534).vendor[1].faction == "Alliance", "Kirin Tor is Alliance only")
fails(FP.RecipeSources(L2, 99) == nil, "unknown stays unknown")

_G.C_Map = { GetAreaInfo = function(id) return id == 209 and "Shadowfang Keep" or nil end }
local by = function(t) return function(id) return t[id] end end
_G.LibQuestieDB = {
    Item = { vendors = by({ [250000] = { 10, 11 }, [238300] = { 10 } }), npcDrops = by({ [250001] = { 20, 21, 16224 }, [250004] = { 21 }, [250005] = { 20 } }),
             questRewards = by({ [250003] = { 77 } }), objectDrops = function() error("a broken read is ignored") end },
    Npc = { name = by({ [10] = "Vendor A", [11] = "Vendor H", [20] = "Wolf" }), zoneID = by({ [20] = 209, [21] = 209 }),
            friendlyToFaction = by({ [10] = "A", [11] = "H", [20] = "AH" }) },
    Quest = { name = by({ [77] = "A Task" }), startedBy = by({ [77] = { { 10 } } }) },
}
local v = FP.RecipeSources(L2, 1).vendor
fails(#v == 2 and v[1].faction == "Alliance" and v[2].faction == "Horde", "vendors know their faction")
local d = FP.RecipeSources(L2, 2).drop
fails(#d == 1 and d.total == 2 and d[1].zone == "Shadowfang Keep" and not d.oneMob, "drops: named ones shown, later expansions left out")
fails(FP.RecipeSources(L2, 3) == nil, "Season of Discovery recipe items are left out")
local q = FP.RecipeSources(L2, 4).quest[1]
fails(q.name == "A Task" and FP.SourceNpc("quest", q) == 10, "a quest points to its quest giver, not to NPC 77")
fails(FP.RecipeSources(L2, 5).drop[1].name == "Unnamed monsters" and FP.RecipeSources(L2, 5).drop[1].zone == "Shadowfang Keep", "nameless monsters keep their zone")
fails(FP.RecipeSources(L2, 6).drop.oneMob, "a single sighting is marked")
fails(FP.SourceNpc("container", { id = 5 }) == nil and FP.SourceNpc("drop", { id = 5 }) == 5 and FP.SourceNpc("vendor", { name = "x" }) == nil, "who to walk to")
own[8] = { vendor = { { id = 11 }, total = 1 } }
fails(FP.RecipeSources(L2, 8).vendor[1].name == "Vendor H", "a nameless source gets QuestieDB's name")
print("OK sources")
