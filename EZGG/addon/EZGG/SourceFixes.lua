-- EZGG: corrections to where LibProfessionDB says WoW Forever recipes come from.
-- The library takes its sources from Wrath and Cataclysm server databases, so NPCs that
-- only exist in later expansions leak in ("Thrallmar Peon" for eleven Dire Maul patterns).
-- Checked on 23 December 2026 against QuestieDB's Forever data (NPCs that aren't in it) and
-- AtlasLoot Classic (chest contents). Kept out of libs/, which tools/update-libs.ps1 replaces.
local _, FP = ...

-- Not in WoW Forever: trainers, vendors and mobs from The Burning Crusade and later.
local NOT_IN_FOREVER = {}
for _, id in ipairs({
    15420, 16224, 16577, 16591, 16635, 16667, 16722, 16810, 16855, 17102, 17585, 17657, 17904, 18753,
    20124, 20125, 21432, 21643, 21655, 23010, 23012, 23064, 26081, 29505, 29506, 29507, 29508,
    29509, 38561, 40226, 40589, 41435, 45546, 45558, 46359, 48060, 49918, 50129, 54232, 56069,
}) do NOT_IN_FOREVER[id] = true end

-- Chests the library doesn't know (game object IDs, the same as Questie's).
local CACHE, TRIBUTE = 179501, 179564
local NAMES = {
    [CACHE] = "Knot Thimblejack's Cache (Dire Maul North)",
    [TRIBUTE] = "Gordok Tribute chest (Dire Maul North)",
}

-- [recipe spell] = its real source, replacing what the library lists.
local REPLACE = {
    [22866] = { c = { CACHE } },   -- Belt of the Archmage
    [22867] = { c = { CACHE } },   -- Felcloth Gloves
    [22868] = { c = { CACHE } },   -- Inferno Gloves
    [22869] = { c = { CACHE } },   -- Mooncloth Gloves
    [22870] = { c = { CACHE } },   -- Cloak of Warding
    [22921] = { c = { CACHE } },   -- Girdle of Insight
    [22922] = { c = { CACHE } },   -- Mongoose Boots
    [22923] = { c = { CACHE } },   -- Swift Flight Bracers
    [22926] = { c = { CACHE } },   -- Chromatic Cloak
    [22927] = { c = { CACHE } },   -- Hide of the Wild
    [22928] = { c = { CACHE } },   -- Shifting Cloak
    [23079] = { c = { TRIBUTE } }, -- Major Recombobulator
}

-- [recipe spell] = a source for Forever recipes the library has none for.
-- 1254967: MetaBot, Wowhead and Method list Spectral Researcher (AtlasLoot: Scholomance trash).
local ADD = {
    [1254967] = { d = { 10499 } }, -- Pristine Scorpid Leggings
}
NAMES[10499] = "Spectral Researcher (Scholomance)"

-- The Merchant's Favor recipe vendors. The library only saw the Alliance's; each has a
-- Horde twin in The Barrens with the same recipes and prices (QuestieDB lists both, and
-- all 308 prices in AtlasLoot match). [Alliance NPC] = { Horde NPC, name }
local HORDE_TWIN = {
    [256729] = { 248196, "Apothecary Durelle" },
    [256730] = { 248197, "Gor'mak" },
    [256731] = { 248198, "Aza'bek" },
    [256732] = { 248199, "Beneris" },
    [256733] = { 248200, "Fizzlefuse" },
    [256734] = { 248201, "Pawani" },
    [256735] = { 248202, "Jim'bek" },
}
-- Not on record at Gor'mak.
local ALLIANCE_ONLY = { [1317963] = true, [1317964] = true }
FP.SOURCE_FIXES = { notInForever = NOT_IN_FOREVER, replace = REPLACE }

local function addHordeVendors(lib)
    for spellID, kinds in pairs(lib.sources) do
        local ids = not ALLIANCE_ONLY[spellID] and kinds.v
        local have = {}
        for _, id in ipairs(ids or {}) do have[id] = true end
        for i = 1, #(ids or {}) do
            local ally = ids[i]
            local twin = HORDE_TWIN[ally]
            if twin and not have[twin[1]] then
                ids[#ids + 1] = twin[1]
                if kinds.vn then kinds.vn = kinds.vn + 1 end
                local prices = type(lib.vendorCosts) == "table" and lib.vendorCosts[spellID]
                if prices then prices[twin[1]] = prices[ally] end
            end
        end
    end
    for _, twin in pairs(HORDE_TWIN) do
        lib.sourceNames[twin[1]] = twin[2]
        if type(lib.sourceFactions) == "table" then lib.sourceFactions[twin[1]] = "Horde" end
    end
end

-- Patches the library's tables in place; running it twice changes nothing.
function FP.ApplySourceFixes(lib)
    if not (lib and type(lib.sources) == "table" and type(lib.sourceNames) == "table") then return end
    for spellID, kinds in pairs(lib.sources) do
        -- Only NPC lists: quest and container IDs are numbered separately.
        for _, key in ipairs({ "t", "v", "d" }) do
            local ids = kinds[key]
            if ids then
                local keep = {}
                for _, id in ipairs(ids) do if not NOT_IN_FOREVER[id] then keep[#keep + 1] = id end end
                local removed = #ids - #keep
                if removed > 0 then
                    local total = kinds[key .. "n"]
                    if total then kinds[key .. "n"] = math.max(#keep, total - removed) end
                    kinds[key] = #keep > 0 and keep or nil
                    if #keep == 0 then kinds[key .. "n"] = nil end
                end
            end
        end
    end
    for spellID, kinds in pairs(REPLACE) do
        if lib.sources[spellID] then
            local copy = {}
            for key, ids in pairs(kinds) do copy[key] = { ids[1] } end
            lib.sources[spellID] = copy
        end
    end
    for spellID, kinds in pairs(ADD) do
        if not lib.sources[spellID] then
            local copy = {}
            for key, ids in pairs(kinds) do copy[key] = { ids[1] } end
            lib.sources[spellID] = copy
        end
    end
    for id, name in pairs(NAMES) do lib.sourceNames[id] = name end
    addHordeVendors(lib)
end

---------------------------------------------------------------------------
-- Recipes the library has no source for (most of the ones new in WoW Forever)
---------------------------------------------------------------------------
-- First QuestieDB, read live when it's installed (its data isn't copied, see
-- docs/FOREVER-NOTES.md). Without it, this short list, from AtlasLoot Classic.
-- { kind, who, { recipe spells }, where, npcID, faction }
local KNOWN = {
    { "drop", "Sneed", { 1257376, 1263034 }, "The Deadmines", 643 },
    { "drop", "Gilnid", { 1257377, 1257378, 1263041 }, "The Deadmines", 1763 },
    { "drop", "Rhahk'Zor", { 1257378 }, "The Deadmines", 644 },
    { "drop", "Cookie", { 1257380, 1257381, 1262978 }, "The Deadmines", 645 },
    { "drop", "Edwin VanCleef", { 1257394, 1257399 }, "The Deadmines", 639 },
    { "drop", "Fel Steed or Shadow Charger", { 1252238, 1257376, 1257377, 1257378, 1257379, 1257380, 1257381,
        1257395, 1257398, 1257399 }, "Shadowfang Keep", 3865 },
    { "drop", "Commander Springvale", { 1262996 }, "Shadowfang Keep", 4278 },
    { "drop", "Razorclaw the Butcher", { 1263031 }, "Shadowfang Keep", 3886 },
    { "drop", "Jergosh the Invoker", { 1257378 }, "Ragefire Chasm", 11518 },
    { "drop", "Bazzalan", { 1257379, 1257380 }, "Ragefire Chasm", 11519 },
    { "drop", "Ghamoo-ra", { 1257395, 1257396 }, "Blackfathom Deeps", 4887 },
    { "drop", "Lady Sarevess", { 1257397 }, "Blackfathom Deeps", 4831 },
    { "drop", "Gelihast", { 1257414, 1257415 }, "Blackfathom Deeps", 6243 },
    { "drop", "Old Serra'kis", { 1257414, 1257416 }, "Blackfathom Deeps", 4830 },
    { "drop", "Lorgus Jett", { 1257414, 1257416 }, "Blackfathom Deeps", 12902 },
    { "drop", "Twilight Lord Kelris", { 1257416 }, "Blackfathom Deeps", 4832 },
    { "drop", "Aku'mai", { 1257415, 1257417 }, "Blackfathom Deeps", 4829 },
    { "drop", "Targorr the Dread", { 1257396 }, "The Stockade", 1696 },
    { "drop", "Bazil Thredd", { 1257413, 1257418 }, "The Stockade", 1716 },
    { "drop", "Charlga Razorflank", { 1263056 }, "Razorfen Kraul", 4421 },
    { "drop", "Rath'mael", { 1263005, 1263056 }, "Ruins of Lordaeron" },
    { "drop", "Relic Guardian", { 1262975 }, "Excavation Site: Wetlands" },
    { "drop", "Unstable Sentinel", { 1263032 }, "City of Dalaran" },
    { "drop", "Shade of the Archmage", { 1263056 }, "City of Dalaran" },
    { "drop", "Nanaya", { 1263082 }, "Shaper's Terrace" },
    { "drop", "Slavecrusher Grox", { 1291341 }, "Krol'dok Stronghold" },
    { "drop", "Ambassador Flamelash", { 1263071 }, "Blackrock Depths", 9156 },
    { "drop", "Golem Lord Argelmach", { 1263073 }, "Blackrock Depths", 8983 },
    { "drop", "Doctor Theolen Krastinov", { 1263001 }, "Scholomance", 11261 },
    { "drop", "Ras Frostwhisper", { 1263078 }, "Scholomance", 10508 },
    { "drop", "Vectus", { 1263079 }, "Scholomance", 10432 },
    { "drop", "Baroness Anastari", { 1263080 }, "Stratholme", 10436 },
    { "drop", "Ezra Grimm", { 1263083 }, "Stratholme", 11058 },
    { "drop", "Mother Smolderweb", { 1249114 }, "Lower Blackrock Spire", 10596 },
    { "drop", "Quartermaster Zigris", { 1263067 }, "Lower Blackrock Spire", 9736 },
    { "drop", "Pyroguard Emberseer", { 1249112 }, "Upper Blackrock Spire", 9816 },
    { "drop", "Dungeon monsters", { 1254968 }, "Upper Blackrock Spire" },
    { "drop", "Dungeon monsters", { 1252364 }, "Blackrock Depths" },
    { "drop", "Dungeon monsters", { 1248668 }, "Scholomance" },
    { "drop", "Dungeon monsters", { 1248599, 1254970, 1257495 }, "Stratholme" },
    { "drop", "Dungeon monsters", { 1252350, 1255014, 1266934 }, "Blackmaw Hold" },
    { "drop", "Raid monsters", { 1306532 }, "Barrow Deeps" },
    -- Faction rewards. AtlasLoot doesn't name the vendor or say which standing you need.
    { "vendor", "Barkskin Burrow reputation reward", { 1257492, 1294014, 1294054 } },
    { "vendor", "Durotar Supply and Logistics (Merchant's Favor)", { 1266924, 1266925 }, nil, nil, "Horde" },
    { "vendor", "Sutara Plainstalker (Earthen Ring)", { 1301526, 1301527, 1301528, 1301529, 1301530, 1301531,
        1301532, 1301533 }, nil, 264078, "Horde" },
    { "vendor", "Archmage Alvareaux (Kirin Tor)", { 1301534, 1301535, 1301536, 1301537, 1301538, 1301539,
        1301540, 1301541 }, nil, 32287, "Alliance" },
}
-- Cloudy (1301421-1301444) and Azure (1301445-1301469) crafting patterns.
local NIGHTCLAW = { "vendor", "Nightclaw Druids reputation reward", {} }
for id = 1301421, 1301469 do if id ~= 1301467 then NIGHTCLAW[3][#NIGHTCLAW[3] + 1] = id end end
KNOWN[#KNOWN + 1] = NIGHTCLAW
-- The 72 crafted Raid Tier 1 patterns and plans, all seen in this vendor's list by EZGG's collector.
-- She takes Malleable Essence of Nature: 8 for legs, 6 for the rest.
local TIER1 = { "vendor", "Aisarra Nightmeadow", {}, "Mount Hyjal", 264797 }
for id = 1292920, 1292988 do if id ~= 1292922 then TIER1[3][#TIER1[3] + 1] = id end end
for id = 1299914, 1299917 do TIER1[3][#TIER1[3] + 1] = id end
KNOWN[#KNOWN + 1] = TIER1

local known   -- [recipe spell] = the same shape lib:GetRecipeSources returns
local function knownSources(spellID)
    if not known then
        known = {}
        for _, k in ipairs(KNOWN) do
            for _, spell in ipairs(k[3]) do
                local s = known[spell] or {}
                known[spell] = s
                local list = s[k[1]] or { total = 0 }
                s[k[1]] = list
                list[#list + 1] = { id = k[5], name = k[2], zone = k[4], faction = k[6] }
                list.total = #list
            end
        end
    end
    return known[spellID]
end

-- Recipe items from 200000 to here are Season of Discovery's: the client and QuestieDB
-- still carry them, with vendors and drops that aren't in WoW Forever.
local FIRST_FOREVER_ITEM, FIRST_SOD_ITEM = 245000, 200000
local FACTION = { A = "Alliance", H = "Horde" }

local function areaName(areaID)
    if not areaID then return nil end
    if FP.ZONES and FP.ZONES[areaID] then return FP.ZONES[areaID][2] end
    if C_Map and C_Map.GetAreaInfo then
        local ok, name = pcall(C_Map.GetAreaInfo, areaID)
        if ok and type(name) == "string" and name ~= "" then return name end
    end
end

local function questieField(entity, field, id)
    local DB = _G.LibQuestieDB and _G.LibQuestieDB[entity]
    if not (DB and DB[field]) then return nil end
    local ok, v = pcall(DB[field], id)
    if ok then return v end
end

local function questieSources(itemID)
    if not itemID or (itemID >= FIRST_SOD_ITEM and itemID < FIRST_FOREVER_ITEM) then return nil end
    local out, any = {}, false
    for _, f in ipairs({ { "vendor", "vendors", "Npc" }, { "quest", "questRewards", "Quest" },
                         { "drop", "npcDrops", "Npc" }, { "container", "objectDrops", "Object" } }) do
        local kind, entity = f[1], f[3]
        local ids = questieField("Item", f[2], itemID)
        if type(ids) == "table" and #ids > 0 then
            local list, total, zone = {}, 0, nil
            for _, id in ipairs(ids) do
                if entity ~= "Npc" or not NOT_IN_FOREVER[id] then
                    total = total + 1
                    local name = questieField(entity, "name", id)
                    local where = entity == "Npc" and areaName(questieField("Npc", "zoneID", id)) or nil
                    zone = zone or where
                    if type(name) == "string" and name ~= "" then
                        list[#list + 1] = { id = id, name = name, zone = where,
                            faction = kind == "vendor" and FACTION[questieField("Npc", "friendlyToFaction", id) or ""] or nil }
                    end
                end
            end
            if #list == 0 and kind == "drop" and total > 0 then
                -- Seen dropping, but nobody has recorded the monster's name yet.
                list[1], total = { name = "Unnamed monsters", zone = zone }, 1
            end
            if #list > 0 then
                list.total = total
                list.oneMob = kind == "drop" and total == 1 or nil
                out[kind], any = list, true
            end
        end
    end
    return any and out or nil
end

-- Where a recipe comes from: lib:GetRecipeSources, and for recipes it doesn't know,
-- QuestieDB and then the list above. Entries can also have a zone (dungeon monsters have
-- no spot on a map). Treat the result as read-only.
local filled = {}
function FP.RecipeSources(lib, spellID)
    local own = lib and lib.GetRecipeSources and lib:GetRecipeSources(spellID)
    if own then
        -- A few of the library's sources have no name; QuestieDB may know it.
        for kind, list in pairs(own) do
            for _, s in ipairs(list) do
                if not s.name then
                    local name = questieField(kind == "quest" and "Quest" or kind == "container" and "Object" or "Npc", "name", s.id)
                    if type(name) == "string" and name ~= "" then s.name = name end
                end
            end
        end
        return own
    end
    if filled[spellID] == nil then
        filled[spellID] = questieSources(lib and lib.GetRecipeItem and lib:GetRecipeItem(spellID))
            or knownSources(spellID) or false
    end
    return filled[spellID] or nil
end

-- The NPC to walk to for a source. A quest source's ID is the quest's, so this is who gives it.
function FP.SourceNpc(kind, s)
    if not (s and s.id) or kind == "container" then return nil end
    if kind ~= "quest" then return s.id end
    local givers = questieField("Quest", "startedBy", s.id)
    return type(givers) == "table" and type(givers[1]) == "table" and givers[1][1] or nil
end
