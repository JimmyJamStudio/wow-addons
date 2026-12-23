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
FP.SOURCE_FIXES = { notInForever = NOT_IN_FOREVER, replace = REPLACE }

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
end
