-- EZGG: dungeon quest prep (/ezgg dungeons, /ezgg mara)
-- Tracks faction-specific, shared (cross-faction), and WoW Forever-exclusive
-- dungeon quests with live quest-log progress, prep steps, TomTom arrows to
-- quest givers, and optional HUD tracking.
--
-- Quest IDs, NPC names, required levels, prerequisites, and coordinates verified
-- against QuestieDB's WoW Forever 1.60.1 data (2026-12-05).
local _, FP = ...
local D = {}
FP.Dungeons = D

-- Zones: { areaID, uiMapID, name, color, areaColor, parentKey }
-- Distinct colors per zone (and parent > subzone) so pickup locations are scannable at a glance.
local Z = {
    DESOLACE    = { 405,   1443, "Desolace",            "|cffe5a95c", "|cffefd1a3" },
    ORGRIMMAR   = { 1637,  1454, "Orgrimmar",           "|cfff87171", "|cfffcb4b4" },
    THUNDERBLUFF= { 1638,  1456, "Thunder Bluff",       "|cfffb923c", "|cfffdba74" },
    STORMWIND   = { 1519,  1453, "Stormwind City",      "|cff60a5fa", "|cffa5ccfc" },
    IRONFORGE   = { 1537,  1455, "Ironforge",           "|cff60a5fa", "|cffa5ccfc" },
    MULGORE     = { 215,   1412, "Mulgore",             "|cff4ade80", "|cff96f2b4" },
    DUSTWALLOW  = { 15,    1445, "Dustwallow Marsh",    "|cff60a5fa", "|cffa5ccfc" },
    SHENDRALAS  = { 16651, 2652, "Shen'dralas",         "|cffc084fc", "|cffe0c3fe", "DESOLACE" },
    MARAUDON    = { 2100,  nil,  "Maraudon",            "|cff38bdf8", "|cff8cd9fb" },
    SWAMP       = { 8,     1435, "Swamp of Sorrows",    "|cff4ade80", "|cff86efac" },
    HINTERLANDS = { 47,    1425, "The Hinterlands",     "|cff34d399", "|cff6ee7b7" },
    TANARIS     = { 440,   1446, "Tanaris",             "|cfffbbf24", "|cfffde68a" },
    FERALAS     = { 357,   1444, "Feralas",             "|cff2dd4bf", "|cff99f6e4" },
    AZSHARA     = { 16,    1447, "Azshara",             "|cfff472b6", "|cfff9a8d4" },
    ALTERAC     = { 36,    1416, "Alterac Mountains",   "|cff94a3b8", "|cffcbd5e1" },
    FELWOOD     = { 361,   1448, "Felwood",             "|cffa3e635", "|cffd9f99d" },
    UNGORO      = { 490,   1449, "Un'Goro Crater",      "|cff22c55e", "|cff86efac" },
    WPL         = { 28,    1422, "Western Plaguelands", "|cffc084fc", "|cffe9d5ff" },
    EPL         = { 139,   1423, "Eastern Plaguelands", "|cffe879f9", "|cfff5d0fe" },
    BURNING     = { 46,    1428, "Burning Steppes",     "|cfff97316", "|cfffdba74" },
    SEARING     = { 51,    1427, "Searing Gorge",       "|cfffb923c", "|cfffdba74" },
    BADLANDS    = { 3,     1418, "Badlands",            "|cffe5a95c", "|cffefd1a3" },
    DUNMOROGH   = { 1,     1426, "Dun Morogh",          "|cff67e8f9", "|cffbae6fd" },
    MOONGLADE   = { 493,   1450, "Moonglade",           "|cff34d399", "|cff6ee7b7" },
    WINTERSPRING= { 618,   1452, "Winterspring",        "|cff93c5fd", "|cffdbeafe" },
    SUNKENTEMPLE= { 1417,  nil,  "Sunken Temple",       "|cff2dd4bf", "|cff99f6e4" },
    BRD         = { 1584,  nil,  "Blackrock Depths",    "|cfff97316", "|cfffdba74" },
    BRS         = { 1583,  nil,  "Blackrock Spire",     "|cfff97316", "|cfffdba74" },
    SCHOLO      = { 2057,  nil,  "Scholomance",         "|cffc084fc", "|cffe9d5ff" },
    STRAT       = { 2017,  nil,  "Stratholme",          "|cffe879f9", "|cfff5d0fe" },
    DIREMAUL    = { 2557,  nil,  "Dire Maul",           "|cff34d399", "|cff6ee7b7" },
    UNDERCITY   = { 1497,  1458, "Undercity",           "|cffc084fc", "|cffe9d5ff" },
}

local function zonePlainName(z)
    if not z then return "?" end
    local p = z[6] and Z[z[6]]
    if p then return p[3] .. " > " .. z[3] end
    return z[3] or "?"
end

local function formatZone(where, includeCoords)
    if not (where and where[1]) then return "" end
    local z, x, y, area = where[1], where[2], where[3], where[5]
    local p = z[6] and Z[z[6]]
    local out
    if p then
        out = string.format("%s%s|r |cff646c7a>|r %s%s|r", p[4] or "|cffc8d0dc", p[3], z[4] or "|cffc8d0dc", z[3])
    else
        out = string.format("%s%s|r", z[4] or "|cffc8d0dc", z[3])
    end
    if area and area ~= "" then
        out = out .. string.format(" |cff646c7a·|r %s%s|r", z[5] or "|cffb0b8c4", area)
    end
    if includeCoords and x and y then
        out = out .. string.format(" |cff7c8594(%.0f, %.0f)|r", x, y)
    end
    return out
end

-- Guideline when adding future dungeons: for any quest giver inside a cave,
-- temple, or outer dungeon tunnel (e.g. Cavindra in Maraudon, WC/BFD/BRD caves),
-- point `where` to the surface cave/tunnel entrance coords and note the interior
-- NPC coords in `prep`/`todo` so TomTom arrows never strand players on top of a mountain!
D.LIST = {
    {
        key = "maraudon",
        name = "Maraudon",
        levels = "42-52",
        where = { Z.DESOLACE, 29.1, 62.6, "Maraudon stone cave gate (west Valley of Spears)", "Valley of Spears" },
        quests = {
            -- Shared (both factions)
            {
                id = 7067, title = "The Pariah's Instructions", level = 39, faction = "Shared",
                where = { Z.DESOLACE, 50.4, 86.7, "Centaur Pariah", "South Desolace (patrols)" },
                useItems = { 17757, 17781 }, -- Amulet of Spirits, The Pariah's Instructions
                prep = "In the outer entrance caves: kill The Nameless Prophet for the Amulet of Spirits.",
                todo = "Use the Amulet of Spirits on all 5 Centaur Khans (Kolk, Gelk, Magra, Maraudos, Veng) to collect their gems, combine into the Amulet of Union, and return to the Centaur Pariah.",
                reward = "Mark of the Chosen",
            },
            {
                id = 7028, title = "Twisted Evils", level = 41, faction = "Shared",
                where = { Z.DESOLACE, 62.2, 39.6, "Willow", "East Desolace" },
                todo = "Collect 15 Theradric Crystal Carvings from mobs in either wing of Maraudon.",
                reward = "Acumen Robes, Sprightring Helm, Relentless Chain, or Hulkstone Pauldrons",
            },
            {
                id = 7044, title = "Legends of Maraudon", level = 41, faction = "Shared",
                where = { Z.DESOLACE, 29.1, 62.6, "Cavindra (enter stone cave gate here)", "Valley of Spears > Cave" },
                turnin = { Z.MARAUDON, nil, nil, "Celebras the Redeemed", "Inside (after Celebras)" },
                prep = "Ride west through Valley of Spears to the stone cave gate at 29.1, 62.6, then go inside to Cavindra (31.9, 63.8).",
                todo = "Loot the Celebrian Rod from Noxxion (Orange wing) and Celebrian Diamond from Lord Vyletongue (Purple wing), then speak to Celebras the Redeemed after defeating Celebras the Cursed.",
                reward = "Unlocks The Scepter of Celebras",
            },
            {
                id = 7046, title = "The Scepter of Celebras", level = 41, faction = "Shared",
                inside = true, pre = { 7044 },
                preSteps = {
                    {
                        id = 7044, title = "Legends of Maraudon", level = 41,
                        where = { Z.DESOLACE, 29.1, 62.6, "Cavindra (enter stone cave gate here)", "Valley of Spears > Cave" },
                        turnin = { Z.MARAUDON, nil, nil, "Celebras the Redeemed", "Inside (after Celebras)" },
                        todo = "Enter the stone cave gate at 29.1, 62.6 (west end of Valley of Spears) to reach Cavindra (31.9, 63.8) inside; loot Celebrian Rod (Noxxion) and Celebrian Diamond (Lord Vyletongue), then turn in to Celebras the Redeemed.",
                    },
                },
                where = { Z.MARAUDON, nil, nil, "Celebras the Redeemed", "Inside (after Celebras)" },
                todo = "Follow Celebras the Redeemed through his ritual in the chamber to forge the Scepter.",
                reward = "Scepter of Celebras (opens a portal straight to Earth Song Falls on future runs)",
            },
            {
                id = 7066, title = "Seed of Life", level = 45, faction = "Shared",
                inside = true,
                where = { Z.MARAUDON, nil, nil, "Zaetar's Spirit", "Earth Song Falls (after Princess)" },
                turnin = { Z.MOONGLADE, 36.2, 41.8, "Keeper Remulos", "Nighthaven" },
                todo = "Pick up from Zaetar's Spirit after defeating Princess Theradras, then turn in to Keeper Remulos in Moonglade.",
                reward = "XP, coin, and Cenarion Circle reputation",
            },
            {
                id = 93404, title = "Rot and Regret", level = 35, faction = "Shared", forever = true,
                pre = { 93594 },
                preSteps = {
                    {
                        id = 92914, title = "Strange Pylons", level = 35,
                        where = { Z.SHENDRALAS, 43.7, 34.7, "Shen'dralar Pylon", "Clickable object" },
                        turnin = { Z.SHENDRALAS, 35.2, 46.6, "Mordent Evenshade", "Temple" },
                        todo = "Click a Shen'dralar Pylon (43.7, 34.7 or 73.6, 23.1) and explore Shen'dralas to find the other pylons.",
                    },
                    {
                        id = 96010, title = "Fragments of the Pylons", level = 35,
                        where = { Z.SHENDRALAS, 35.2, 46.6, "Mordent Evenshade", "Temple" },
                        todo = "Recover shards and fragments of the pylons from the Magram and Gelkis villages, then return to Mordent Evenshade.",
                    },
                    {
                        id = 96018, title = "Powering the Pylons", level = 35,
                        where = { Z.SHENDRALAS, 35.2, 46.6, "Mordent Evenshade", "Temple" },
                        useItems = { 255662, 255667 }, -- Mana Sieve
                        todo = "Get the Mana Sieve inside the Shen'dralas temple, collect Ancient Mana Crystals, empower the pylons, and return to Mordent Evenshade.",
                    },
                    {
                        id = 93016, title = "A Brief History Lesson", level = 35,
                        where = { Z.SHENDRALAS, 35.2, 46.6, "Mordent Evenshade", "Temple" },
                        todo = "Speak with Mordent Evenshade in Shen'dralas about the repaired crystals.",
                    },
                    {
                        id = 93394, title = "Meeting the Magister", level = 35,
                        where = { Z.SHENDRALAS, 35.2, 46.6, "Mordent Evenshade", "Temple" },
                        turnin = { Z.SHENDRALAS, 53.3, 76.0, "Magister Kirandis", "Inside Temple" },
                        todo = "Locate Magister Kirandis inside the temple of Shen'dralas.",
                    },
                    {
                        id = 93341, title = "Forlorn Gardens", level = 35,
                        where = { Z.SHENDRALAS, 53.3, 76.0, "Mithera", "South Temple" },
                        objShort = "Investigate the Forlorn Gardens near Shen'dralas",
                        todo = "Investigate the Forlorn Gardens near Shen'dralas and return to Mithera at the temple.",
                    },
                    {
                        id = 93594, title = "Word of the Woods", level = 35,
                        where = { Z.SHENDRALAS, 53.3, 76.0, "Mithera", "South Temple" },
                        turnin = { Z.SHENDRALAS, 69.7, 71.8, "Woodwyrd", "Forlorn Gardens" },
                        todo = "Find Woodwyrd in the Forlorn Gardens at Shen'dralas (69.7, 71.8) to unlock Rot and Regret.",
                    },
                },
                where = { Z.SHENDRALAS, 69.7, 71.8, "Woodwyrd", "Forlorn Gardens" },
                todo = "Recover a Vial of Earth Song Water inside Maraudon and return it to Woodwyrd at the Forlorn Gardens.",
                reward = "Continues the Shen'dralas questline (Passing the Blame)",
            },

            -- Horde-specific
            {
                id = 7068, title = "Shadowshard Fragments", level = 39, faction = "Horde",
                where = { Z.ORGRIMMAR, 39.2, 86.3, "Uthel'nay", "Valley of Spirits" },
                prep = "Outer Purple caves (before the instance portal): loot 10 Shadowshard Fragments from Shadowshard Rumblers and Smashers.",
                todo = "Collect 10 Shadowshard Fragments in the outer Purple caves and return to Uthel'nay in Orgrimmar.",
                reward = "Zealous Shadowshard Pendant or Prodigious Shadowshard Pendant",
            },
            {
                id = 7029, title = "Vyletongue Corruption", level = 41, faction = "Horde",
                where = { Z.DESOLACE, 23.2, 70.3, "Vark Battlescar", "Shadowprey Village" },
                useItems = { 17696, 17693 }, -- Filled Cerulean Vial, Coated Cerulean Vial
                prep = "Fill the Coated Cerulean Vial at the orange pool just outside the Orange wing entrance before zoning in!",
                todo = "Use the filled vial on 8 corrupted Spewed Larva plants inside the Orange wing and slay the spawned elementals.",
                reward = "Woodseed Hoop, Sagebrush Girdle, or Branchclaw Gauntlets",
            },
            {
                id = 96776, title = "An'she's Radiance", level = 43, faction = "Horde", forever = true,
                where = { Z.MULGORE, 32.6, 24.2, "Olana Brighthoof", "North Mulgore" },
                todo = "Interact with and recover the crystal An'she's Radiance behind Landslide inside Maraudon.",
                reward = "WoW: Forever Horde dungeon quest reward",
            },
            {
                id = 7064, title = "Corruption of Earth and Seed", level = 45, faction = "Horde",
                where = { Z.DESOLACE, 26.9, 77.7, "Selendra", "Shadowprey Village" },
                todo = "Defeat Princess Theradras in Earth Song Falls (inner Maraudon).",
                reward = "Thrash Blade, Verdant Keeper's Aim, or Resurgence Rod + Cenarion Circle rep",
            },

            -- Alliance-specific
            {
                id = 7070, title = "Shadowshard Fragments", level = 39, faction = "Alliance",
                where = { Z.DUSTWALLOW, 66.4, 49.3, "Archmage Tervosh", "Theramore Isle" },
                prep = "Outer Purple caves (before the instance portal): loot 10 Shadowshard Fragments from Shadowshard Rumblers and Smashers.",
                todo = "Collect 10 Shadowshard Fragments in the outer Purple caves and return to Archmage Tervosh.",
                reward = "Zealous Shadowshard Pendant or Prodigious Shadowshard Pendant",
            },
            {
                id = 7041, title = "Vyletongue Corruption", level = 41, faction = "Alliance",
                where = { Z.DESOLACE, 68.5, 8.9, "Talendria", "Nijel's Point" },
                useItems = { 17696, 17693 }, -- Filled Cerulean Vial, Coated Cerulean Vial
                prep = "Fill the Coated Cerulean Vial at the orange pool just outside the Orange wing entrance before zoning in!",
                todo = "Use the filled vial on 8 corrupted plants inside the Orange wing and slay the spawned elementals.",
                reward = "Woodseed Hoop, Sagebrush Girdle, or Branchclaw Gauntlets",
            },
            {
                id = 7065, title = "Corruption of Earth and Seed", level = 45, faction = "Alliance",
                where = { Z.DESOLACE, 63.8, 10.7, "Keeper Marandis", "Nijel's Point" },
                todo = "Defeat Princess Theradras in Earth Song Falls (inner Maraudon).",
                reward = "Thrash Blade, Verdant Keeper's Aim, or Resurgence Rod + Cenarion Circle rep",
            },
        },
    },
    {
        key = "sunkentemple",
        name = "Sunken Temple",
        levels = "48-55",
        where = { Z.SWAMP, 69.5, 53.5, "Sunken Temple ruins (swim underwater into entrance)", "Pool of Tears" },
        quests = {
            -- Shared (both factions)
            {
                id = 1446, title = "Jammal'an the Prophet", level = 38, faction = "Shared",
                where = { Z.HINTERLANDS, 33.8, 75.2, "Atal'ai Exile", "Shadra'Alor" },
                todo = "Defeat Jammal'an the Prophet inside Sunken Temple (after killing the 6 Troll mini-bosses to break his barrier) and loot his head.",
                reward = "Kilt of the Atal'ai Prophet or Rainstrider Leggings",
            },
            {
                id = 3446, title = "Into the Depths", level = 46, faction = "Shared",
                pre = { 3444 },
                preSteps = {
                    {
                        id = 3444, title = "The Stone Circle", level = 46,
                        where = { Z.TANARIS, 52.7, 45.9, "Marvon Rivetseeker", "Broken Pillar" },
                        todo = "Retrieve Marvon's Chest from Ratchet (The Barrens 62.5, 38.5) and return to Marvon Rivetseeker in Tanaris.",
                    },
                },
                where = { Z.TANARIS, 52.7, 45.9, "Marvon Rivetseeker", "Broken Pillar" },
                turnin = { Z.SUNKENTEMPLE, nil, nil, "Altar of Hakkar", "Pit of Refuse" },
                objShort = "Find the Altar of Hakkar (lowest level)",
                todo = "Locate and inspect the Altar of Hakkar in the Pit of Refuse (lowest level of Sunken Temple).",
                reward = "XP & coin",
            },
            {
                id = 3447, title = "Secret of the Circle", level = 46, faction = "Shared",
                pre = { 3444 },
                preSteps = {
                    {
                        id = 3444, title = "The Stone Circle", level = 46,
                        where = { Z.TANARIS, 52.7, 45.9, "Marvon Rivetseeker", "Broken Pillar" },
                        todo = "Retrieve Marvon's Chest from Ratchet (The Barrens 62.5, 38.5) and return to Marvon Rivetseeker in Tanaris.",
                    },
                },
                where = { Z.TANARIS, 52.7, 45.9, "Marvon Rivetseeker", "Broken Pillar" },
                turnin = { Z.SUNKENTEMPLE, nil, nil, "Idol of Hakkar", "Lower ring" },
                objShort = "Statues: S -> N -> SW -> SE -> NW -> NE, kill Atal'alarion",
                prep = "Statue order on the lower ring: South -> North -> SW -> SE -> NW -> NE (spawns Atal'alarion and the Idol).",
                todo = "Activate the 6 Troll statues in order (S -> N -> SW -> SE -> NW -> NE), defeat Atal'alarion, and interact with the Idol of Hakkar.",
                reward = "Marvon's Chest (rare ring, cloak, or neck)",
            },
            {
                id = 3528, title = "The God Hakkar", level = 40, faction = "Shared",
                pre = { 4787 },
                useItems = { 10662 }, -- Filled Egg of Hakkar
                preSteps = {
                    {
                        id = 3520, title = "Screecher Spirits", level = 40,
                        where = { Z.TANARIS, 67.0, 22.4, "Yeh'kinya", "Steamwheedle Port" },
                        useItems = { 10699 }, -- Yeh'kinya's Bramble
                        todo = "Kill Vale Screechers in Feralas, use Yeh'kinya's Bramble on 3 spawned spirits, and speak with them.",
                    },
                    {
                        id = 3527, title = "The Prophecy of Mosh'aru", level = 40,
                        where = { Z.TANARIS, 67.0, 22.4, "Yeh'kinya", "Steamwheedle Port" },
                        todo = "Collect the 1st and 2nd Mosh'aru Tablets inside Zul'Farrak (Theka the Martyr & Hydromancer Velratha).",
                    },
                    {
                        id = 4787, title = "The Ancient Egg", level = 40,
                        where = { Z.TANARIS, 67.0, 22.4, "Yeh'kinya", "Steamwheedle Port" },
                        todo = "Retrieve the Ancient Egg from the cave at the top of Jintha'Alor in The Hinterlands (57.7, 86.7).",
                    },
                },
                where = { Z.TANARIS, 67.0, 22.4, "Yeh'kinya", "Steamwheedle Port" },
                prep = "Bring the Filled Egg of Hakkar to the Hall of Ritual inside Sunken Temple.",
                todo = "Use the Filled Egg of Hakkar at the Brazier in the Hall of Ritual, defeat the Avatar of Hakkar, and claim the Essence of Hakkar.",
                reward = "Avenguard Helm, Lifeforce Dirk, or Gemburst Circlet",
            },
            {
                id = 3373, title = "The Essence of Eranikus", level = 48, faction = "Shared",
                inside = true,
                useItems = { 10454 }, -- Essence of Eranikus
                where = { Z.SUNKENTEMPLE, nil, nil, "Shade of Eranikus", "Drops Essence of Eranikus" },
                turnin = { Z.SUNKENTEMPLE, nil, nil, "Essence Font", "Shade of Eranikus' room" },
                objShort = "Click the Essence Font in Shade of Eranikus' room",
                todo = "Loot and click Essence of Eranikus after defeating Shade of Eranikus, then click the Essence Font right in his room.",
                reward = "Chained Essence of Eranikus (AoE poison trinket)",
            },

            -- Horde-specific
            {
                id = 1445, title = "The Temple of Atal'Hakkar", level = 38, faction = "Horde",
                pre = { 1444 },
                preSteps = {
                    {
                        id = 1424, title = "Pool of Tears", level = 38,
                        where = { Z.SWAMP, 47.9, 54.8, "Fel'zerul", "Stonard" },
                        todo = "Collect 10 Atal'ai Artifacts underwater around the Pool of Tears (outside Sunken Temple) and return to Fel'zerul.",
                    },
                    {
                        id = 1429, title = "The Atal'ai Exile", level = 38,
                        where = { Z.SWAMP, 47.9, 54.8, "Fel'zerul", "Stonard" },
                        turnin = { Z.HINTERLANDS, 33.8, 75.2, "Atal'ai Exile", "Shadra'Alor" },
                        todo = "Travel to The Hinterlands and speak with the Atal'ai Exile at Shadra'Alor (33.8, 75.2).",
                    },
                    {
                        id = 1444, title = "Return to Fel'Zerul", level = 38,
                        where = { Z.HINTERLANDS, 33.8, 75.2, "Atal'ai Exile", "Shadra'Alor" },
                        turnin = { Z.SWAMP, 47.9, 54.8, "Fel'zerul", "Stonard" },
                        todo = "Return to Fel'zerul in Stonard (Swamp of Sorrows 47.9, 54.8).",
                    },
                },
                where = { Z.SWAMP, 47.9, 54.8, "Fel'zerul", "Stonard" },
                todo = "Collect 20 Fetish of Hakkar from trolls and mobs inside Sunken Temple.",
                reward = "Guardian Talisman",
            },

            -- Alliance-specific
            {
                id = 1475, title = "Into The Temple of Atal'Hakkar", level = 41, faction = "Alliance",
                pre = { 1469 },
                preSteps = {
                    {
                        id = 1448, title = "In Search of The Temple", level = 38,
                        where = { Z.STORMWIND, 69.5, 40.4, "Brohann Caskbelly", "Dwarven District" },
                        todo = "Find the Temple of Atal'Hakkar in the Pool of Tears (Swamp of Sorrows 69.5, 53.5) and report back to Brohann Caskbelly.",
                    },
                    {
                        id = 1449, title = "To The Hinterlands", level = 38,
                        where = { Z.STORMWIND, 69.5, 40.4, "Brohann Caskbelly", "Dwarven District" },
                        turnin = { Z.HINTERLANDS, 11.8, 46.8, "Falstad Wildhammer", "Aerie Peak" },
                        todo = "Speak with Falstad Wildhammer at Aerie Peak in The Hinterlands (11.8, 46.8).",
                    },
                    {
                        id = 1450, title = "Gryphon Master Talonaxe", level = 38,
                        where = { Z.HINTERLANDS, 11.8, 46.8, "Falstad Wildhammer", "Aerie Peak" },
                        turnin = { Z.HINTERLANDS, 9.8, 44.5, "Gryphon Master Talonaxe", "Aerie Peak" },
                        todo = "Speak with Gryphon Master Talonaxe at Aerie Peak (9.8, 44.5).",
                    },
                    {
                        id = 1451, title = "Rhapsody Shindigger", level = 38,
                        where = { Z.HINTERLANDS, 9.8, 44.5, "Gryphon Master Talonaxe", "Aerie Peak" },
                        turnin = { Z.HINTERLANDS, 26.9, 48.6, "Rhapsody Shindigger", "Shindigger's Camp" },
                        todo = "Find Rhapsody Shindigger at Shindigger's Camp in The Hinterlands (26.9, 48.6).",
                    },
                    {
                        id = 1452, title = "Rhapsody's Kalimdor Kocktail", level = 38,
                        where = { Z.HINTERLANDS, 26.9, 48.6, "Rhapsody Shindigger", "Shindigger's Camp" },
                        todo = "Collect 3 Roc Gizzards (Tanaris), 3 Ironjaw Bashes / Boar Lung, and 3 Scorpok Pincers (Blasted Lands) for Rhapsody.",
                    },
                    {
                        id = 1469, title = "Rhapsody's Tale", level = 38,
                        where = { Z.HINTERLANDS, 26.9, 48.6, "Rhapsody Shindigger", "Shindigger's Camp" },
                        turnin = { Z.STORMWIND, 69.5, 40.4, "Brohann Caskbelly", "Dwarven District" },
                        todo = "Return to Brohann Caskbelly in Stormwind City (69.5, 40.4).",
                    },
                },
                where = { Z.STORMWIND, 69.5, 40.4, "Brohann Caskbelly", "Dwarven District" },
                todo = "Collect 10 Atal'ai Tablets inside Sunken Temple.",
                reward = "Guardian Talisman",
            },

            -- Level 50 Class Quests (filtered automatically to your class)
            {
                id = 8232, title = "The Green Drake", level = 50, faction = "Shared", class = "HUNTER",
                pre = { 8231 },
                preSteps = {
                    {
                        id = 8151, title = "The Hunter's Charm", level = 50,
                        where = { Z.ORGRIMMAR, 66.1, 18.5, "Hunter Trainer (capital city)", "Valley of Honor" },
                        turnin = { Z.AZSHARA, 42.4, 42.6, "Ogtinc", "Central Azshara" },
                        todo = "Pick up from any capital Hunter Trainer and travel to Ogtinc in Azshara (42.4, 42.6).",
                    },
                    {
                        id = 8153, title = "Courser Antlers", level = 50,
                        where = { Z.AZSHARA, 42.4, 42.6, "Ogtinc", "Central Azshara" },
                        todo = "Collect 2 Perfect Courser Antlers from Mosshoof Coursers in Azshara and return to Ogtinc.",
                    },
                    {
                        id = 8231, title = "Wavethrashing", level = 50,
                        where = { Z.AZSHARA, 42.4, 42.6, "Ogtinc", "Central Azshara" },
                        todo = "Collect 6 Wavethrasher Scales from Wavethrashers along the Azshara coast and return to Ogtinc.",
                    },
                },
                where = { Z.AZSHARA, 42.4, 42.6, "Ogtinc", "Central Azshara" },
                todo = "Defeat Morphaz inside Sunken Temple and loot the Tooth of Morphaz.",
                reward = "Devilsaur Eye, Devilsaur Tooth, or Hunting Spear",
            },
            {
                id = 8425, title = "Voodoo Feathers", level = 50, faction = "Shared", class = "WARRIOR",
                pre = { 8424 },
                preSteps = {
                    {
                        id = 8417, title = "A Troubled Spirit", level = 50,
                        where = { Z.SWAMP, 34.3, 66.1, "Warrior Trainer -> Fallen Hero", "West Swamp of Sorrows" },
                        turnin = { Z.SWAMP, 34.3, 66.1, "Fallen Hero of the Horde", "Blasted Lands Border" },
                        todo = "Speak with any Warrior Trainer, then talk to Fallen Hero of the Horde at the Swamp of Sorrows / Blasted Lands border (34.3, 66.1).",
                    },
                    {
                        id = 8423, title = "Warrior Kinship", level = 50,
                        where = { Z.SWAMP, 34.3, 66.1, "Fallen Hero of the Horde", "Blasted Lands Border" },
                        todo = "Slay 7 Helboars in Blasted Lands and return to Fallen Hero of the Horde.",
                    },
                    {
                        id = 8424, title = "War on the Shadowsworn", level = 50,
                        where = { Z.SWAMP, 34.3, 66.1, "Fallen Hero of the Horde", "Blasted Lands Border" },
                        todo = "Slay Shadowsworn cultists in Blasted Lands and return to Fallen Hero of the Horde.",
                    },
                },
                where = { Z.SWAMP, 34.3, 66.1, "Fallen Hero of the Horde", "Blasted Lands Border" },
                todo = "Collect 2 Amber, 2 Blue, and 2 Green Voodoo Feathers from the 6 Troll mini-bosses inside Sunken Temple.",
                reward = "Diamond Flask, Razorsteel Shoulders, or Fury Visor",
            },
            {
                id = 8236, title = "The Azure Key", level = 50, faction = "Shared", class = "ROGUE",
                pre = { 8235 },
                preSteps = {
                    {
                        id = 8233, title = "A Simple Request", level = 50,
                        where = { Z.ALTERAC, 86.0, 78.9, "Rogue Trainer -> Ravenholdt", "Ravenholdt Manor" },
                        turnin = { Z.ALTERAC, 86.0, 78.9, "Lord Jorach Ravenholdt", "Ravenholdt Manor" },
                        todo = "Speak with any Rogue Trainer, then visit Lord Jorach Ravenholdt in Alterac Mountains (86.0, 78.9).",
                    },
                    {
                        id = 8234, title = "Sealed Azure Bag", level = 50,
                        where = { Z.ALTERAC, 86.0, 78.9, "Lord Jorach Ravenholdt", "Ravenholdt Manor" },
                        turnin = { Z.AZSHARA, 29.3, 40.2, "Archmage Xylem", "Xylem's Tower" },
                        todo = "Pickpocket a Sealed Azure Bag from Timbermaw Shamans in Azshara and bring it to Archmage Xylem (29.3, 40.2).",
                    },
                    {
                        id = 8235, title = "Encoded Fragments", level = 50,
                        where = { Z.AZSHARA, 29.3, 40.2, "Archmage Xylem", "Xylem's Tower" },
                        todo = "Collect 10 Encoded Fragments from Forest Oozes in Azshara and return to Archmage Xylem.",
                    },
                },
                where = { Z.AZSHARA, 29.3, 40.2, "Archmage Xylem", "Xylem's Tower" },
                turnin = { Z.ALTERAC, 86.0, 78.9, "Lord Jorach Ravenholdt", "Ravenholdt Manor" },
                todo = "Defeat Morphaz inside Sunken Temple, loot the Azure Key, and return it to Lord Jorach Ravenholdt.",
                reward = "Ebon Mask, Whisperwalk Boots, or Duskbat Drape",
            },
            {
                id = 8253, title = "Destroy Morphaz", level = 50, faction = "Shared", class = "MAGE",
                pre = { 8252 },
                preSteps = {
                    {
                        id = 8250, title = "Magecraft", level = 50,
                        where = { Z.AZSHARA, 28.1, 50.1, "Mage Trainer -> Sanath Lim-yo", "Base of Xylem's Tower" },
                        turnin = { Z.AZSHARA, 28.1, 50.1, "Sanath Lim-yo", "Base of Xylem's Tower" },
                        todo = "Speak with any Mage Trainer, then talk to Sanath Lim-yo in Azshara (28.1, 50.1) for teleport access to Archmage Xylem.",
                    },
                    {
                        id = 8251, title = "Magic Dust", level = 50,
                        where = { Z.AZSHARA, 29.3, 40.2, "Archmage Xylem", "Xylem's Tower" },
                        todo = "Collect 10 Glittering Dust from Blood Elves in Azshara and return to Archmage Xylem.",
                    },
                    {
                        id = 8252, title = "The Siren's Coral", level = 50,
                        where = { Z.AZSHARA, 29.3, 40.2, "Archmage Xylem", "Xylem's Tower" },
                        todo = "Collect 6 Enchanted Coral from Spitelash Sirens in Azshara and return to Archmage Xylem.",
                    },
                },
                where = { Z.AZSHARA, 29.3, 40.2, "Archmage Xylem", "Xylem's Tower" },
                todo = "Defeat Morphaz inside Sunken Temple and loot the Arcane Shard.",
                reward = "Glacial Spike, Arcane Crystal Pendant, or Fire Ruby",
            },
            {
                id = 8257, title = "Blood of Morphaz", level = 50, faction = "Shared", class = "PRIEST",
                pre = { 8256 },
                preSteps = {
                    {
                        id = 8254, title = "Cenarion Aid", level = 50,
                        where = { Z.AZSHARA, 42.4, 42.6, "Priest Trainer -> Ogtinc", "Central Azshara" },
                        turnin = { Z.AZSHARA, 42.4, 42.6, "Ogtinc", "Central Azshara" },
                        todo = "Speak with any Priest Trainer, then visit Ogtinc in Azshara (42.4, 42.6).",
                    },
                    {
                        id = 8255, title = "Of Coursers We Know", level = 50,
                        where = { Z.AZSHARA, 42.4, 42.6, "Ogtinc", "Central Azshara" },
                        todo = "Collect 4 Healthy Courser Glands from Mosshoof Coursers in Azshara and return to Ogtinc.",
                    },
                    {
                        id = 8256, title = "The Ichor of Undeath", level = 50,
                        where = { Z.AZSHARA, 42.4, 42.6, "Ogtinc", "Central Azshara" },
                        todo = "Collect 8 Ichor of Undeath from Scourge in Western Plaguelands and return to Ogtinc.",
                    },
                },
                where = { Z.AZSHARA, 42.4, 42.6, "Ogtinc", "Central Azshara" },
                turnin = { Z.FELWOOD, 51.2, 82.1, "Greta Mosshoof", "Emerald Sanctuary" },
                todo = "Defeat Morphaz inside Sunken Temple, loot Blood of Morphaz, and turn in to Greta Mosshoof in Felwood (51.2, 82.1).",
                reward = "Blessed Prayer Beads, Woestave, or Circle of Hope",
            },
            {
                id = 8422, title = "Trolls of a Feather", level = 50, faction = "Shared", class = "WARLOCK",
                pre = { 8421 },
                preSteps = {
                    {
                        id = 8419, title = "An Imp's Request", level = 50,
                        where = { Z.FELWOOD, 41.4, 45.0, "Warlock Trainer -> Impsy", "Central Felwood" },
                        turnin = { Z.FELWOOD, 41.4, 45.0, "Impsy", "Central Felwood" },
                        todo = "Speak with any Warlock Trainer, then bring 1 Felcloth to Impsy in Felwood (41.4, 45.0).",
                    },
                    {
                        id = 8420, title = "Hot and Itchy", level = 50,
                        where = { Z.FELWOOD, 41.4, 45.0, "Impsy", "Central Felwood" },
                        todo = "Collect Felcloth from satyrs in Felwood and return to Impsy.",
                    },
                    {
                        id = 8421, title = "The Wrong Stuff", level = 50,
                        where = { Z.FELWOOD, 41.4, 45.0, "Impsy", "Central Felwood" },
                        todo = "Collect 10 Rotting Wood and 4 Bloodvenom Essence in Felwood and return to Impsy.",
                    },
                },
                where = { Z.FELWOOD, 41.4, 45.0, "Impsy", "Central Felwood" },
                todo = "Collect 2 Amber, 2 Blue, and 2 Green Voodoo Feathers from the 6 Troll mini-bosses inside Sunken Temple.",
                reward = "Abyss Shard, Robe of Servitude, or Soul Harvester",
            },
            {
                id = 9053, title = "A Better Ingredient", level = 50, faction = "Shared", class = "DRUID",
                pre = { 9051 },
                preSteps = {
                    {
                        id = 9063, title = "Torwa Pathfinder", level = 50,
                        where = { Z.UNGORO, 71.6, 76.0, "Druid Trainer -> Torwa", "Marshal's Refuge" },
                        turnin = { Z.UNGORO, 71.6, 76.0, "Torwa Pathfinder", "East Un'Goro" },
                        todo = "Speak with any Druid Trainer, then visit Torwa Pathfinder in Un'Goro Crater (71.6, 76.0).",
                    },
                    {
                        id = 9052, title = "Bloodpetal Poison", level = 50,
                        where = { Z.UNGORO, 71.6, 76.0, "Torwa Pathfinder", "East Un'Goro" },
                        todo = "Collect 8 Bloodpetal Sprouts and 8 Gorishi Stingers in Un'Goro Crater and return to Torwa.",
                    },
                    {
                        id = 9051, title = "Toxic Test", level = 50,
                        where = { Z.UNGORO, 71.6, 76.0, "Torwa Pathfinder", "East Un'Goro" },
                        todo = "Use the Devilsaur Barb on Devilsaurs in Un'Goro Crater and return to Torwa Pathfinder.",
                    },
                },
                where = { Z.UNGORO, 71.6, 76.0, "Torwa Pathfinder", "East Un'Goro" },
                todo = "Defeat Atal'alarion inside Sunken Temple and loot the Putrid Vine.",
                reward = "Grizzled Pelt, Forest's Embrace, or Moonshadow Stave",
            },
            {
                id = 8413, title = "Da Voodoo", level = 50, faction = "Horde", class = "SHAMAN",
                pre = { 8412 },
                preSteps = {
                    {
                        id = 8410, title = "Elemental Mastery", level = 50,
                        where = { Z.ALTERAC, 80.5, 66.9, "Shaman Trainer -> Bath'rah", "Ruins of Alterac" },
                        turnin = { Z.ALTERAC, 80.5, 66.9, "Bath'rah the Windwatcher", "Ruins of Alterac" },
                        todo = "Speak with a Shaman Trainer, then visit Bath'rah the Windwatcher in Alterac Mountains (80.5, 66.9).",
                    },
                    {
                        id = 8411, title = "Mastering the Elements", level = 50,
                        where = { Z.ALTERAC, 80.5, 66.9, "Bath'rah the Windwatcher", "Alterac Mountains" },
                        todo = "Bring Bath'rah 1 Elemental Fire, 1 Elemental Water, 1 Elemental Air, and 1 Elemental Earth.",
                    },
                    {
                        id = 8412, title = "Spirit Totem", level = 50,
                        where = { Z.ALTERAC, 80.5, 66.9, "Bath'rah the Windwatcher", "Alterac Mountains" },
                        todo = "Use the Spirit Totem while killing 8 Bloodshot/Infected mobs in Western Plaguelands and return to Bath'rah.",
                    },
                },
                where = { Z.ALTERAC, 80.5, 66.9, "Bath'rah the Windwatcher", "Alterac Mountains" },
                todo = "Collect 2 Amber, 2 Blue, and 2 Green Voodoo Feathers from the 6 Troll mini-bosses inside Sunken Temple.",
                reward = "Azurite Fists, Wildstaff, or Enamored Water Spirit",
            },
            {
                id = 8418, title = "Forging the Mightstone", level = 50, faction = "Alliance", class = "PALADIN",
                pre = { 8416 },
                preSteps = {
                    {
                        id = 8415, title = "Chillwind Point", level = 50,
                        where = { Z.WPL, 42.7, 84.0, "Paladin Trainer -> Ashlam", "Chillwind Camp" },
                        turnin = { Z.WPL, 42.7, 84.0, "Commander Ashlam Valorfist", "Chillwind Camp" },
                        todo = "Speak with a Paladin Trainer, then visit Commander Ashlam Valorfist at Chillwind Camp (42.7, 84.0).",
                    },
                    {
                        id = 8414, title = "Dispelling Evil", level = 50,
                        where = { Z.WPL, 42.7, 84.0, "Commander Ashlam Valorfist", "Chillwind Camp" },
                        turnin = { Z.WPL, 52.1, 83.3, "High Priest Thel'danis", "Western Plaguelands" },
                        todo = "Slay 20 Plaguelands undead and turn in to High Priest Thel'danis in Western Plaguelands (52.1, 83.3).",
                    },
                    {
                        id = 8416, title = "Inert Scourgestones", level = 50,
                        where = { Z.WPL, 52.1, 83.3, "High Priest Thel'danis", "Western Plaguelands" },
                        turnin = { Z.WPL, 42.7, 84.0, "Commander Ashlam Valorfist", "Chillwind Camp" },
                        todo = "Bring 12 Corruptor's/Invader's Scourgestones to Commander Ashlam Valorfist at Chillwind Camp.",
                    },
                },
                where = { Z.WPL, 42.7, 84.0, "Commander Ashlam Valorfist", "Chillwind Camp" },
                todo = "Collect 2 Amber, 2 Blue, and 2 Green Voodoo Feathers from the 6 Troll mini-bosses inside Sunken Temple.",
                reward = "Chivalrous Signet, Lightforged Blade, or Sanctified Orb",
            },
        },
    },
    {
        key = "brd",
        name = "Blackrock Depths",
        short = "BRD",
        levels = "52-60",
        where = { Z.SEARING, 34.8, 85.3, "Blackrock Mountain north entrance (head down to BRD)", "Blackrock Mountain" },
        quests = {
            -- Shared (both factions)
            {
                id = 3802, title = "Dark Iron Legacy", level = 48, faction = "Shared",
                pre = { 3801 },
                preSteps = {
                    {
                        id = 3801, title = "Dark Iron Legacy", level = 48,
                        where = { Z.BURNING, 29.4, 38.3, "Franclorn Forgewright (talk while dead!)", "Blackrock Mountain tomb" },
                        objShort = "Die near Blackrock Mountain and speak to Franclorn's ghost on the center tomb",
                        todo = "Enter Blackrock Mountain as a ghost (die nearby), walk onto the central suspended tomb, and speak with Franclorn Forgewright.",
                    },
                },
                where = { Z.BURNING, 29.4, 38.3, "Franclorn Forgewright (talk while dead!)", "Blackrock Mountain tomb" },
                turnin = { Z.BRD, nil, nil, "Monument of Franclorn Forgewright", "Shrine of Thaurissan (inside)" },
                prep = "Must be a ghost to accept from Franclorn on the central tomb inside Blackrock Mountain!",
                todo = "Slay Fineous Darkvire inside BRD for the hammer Ironfel, then place it on the Monument of Franclorn Forgewright.",
                reward = "Shadowforge Key (opens locked gates & shortcuts inside BRD)",
            },
            {
                id = 4136, title = "Ribbly Screwspigot", level = 48, faction = "Shared",
                where = { Z.BURNING, 66.1, 21.9, "Yuka Screwspigot", "Flame Crest" },
                todo = "Find Ribbly Screwspigot in the Grim Guzzler tavern inside BRD, speak with him to start the fight, and loot Ribbly's Head.",
                reward = "XP & coin",
            },
            {
                id = 4123, title = "The Heart of the Mountain", level = 50, faction = "Shared",
                where = { Z.BURNING, 65.2, 23.9, "Maxwort Uberglint", "Flame Crest" },
                prep = "Save Relic Coffer Keys dropped by dwarves in BRD (12 coffers in the Vault; Watchman Doomgrip spawns after opening them).",
                todo = "Unlock the Dark Coffer in the Vault inside BRD and return the Heart of the Mountain to Maxwort Uberglint.",
                reward = "XP & coin",
            },
            {
                id = 4201, title = "The Love Potion", level = 50, faction = "Shared",
                inside = true,
                where = { Z.BRD, nil, nil, "Mistress Nagmara", "Grim Guzzler tavern" },
                turnin = { Z.BRD, nil, nil, "Mistress Nagmara", "Grim Guzzler tavern" },
                todo = "Bring 4 Gromsblood, 10 Giant Silver Veins (Un'Goro Crater), and Nagmara's Filled Vial to Mistress Nagmara in the Grim Guzzler.",
                reward = "Nagmara's Lingering Love & Grim Guzzler back-door shortcut",
            },
            {
                id = 4024, title = "A Taste of Flame", level = 52, faction = "Shared",
                preAny = { 4022, 4023 },
                useItems = { 11445 }, -- Altered Black Dragonflight Molt
                preSteps = {
                    {
                        id = 4022, title = "A Taste of Flame", level = 52,
                        where = { Z.BURNING, 95.1, 31.6, "Cyrus Therepentous", "Slither Rock cave" },
                        objShort = "Show Cyrus the Black Dragonflight Molt (from Searing Gorge chain)",
                        todo = "Bring the Black Dragonflight Molt from Kalaran Windblade's Searing Gorge chain to Cyrus Therepentous in the northeast cave (Burning Steppes 95.1, 31.6).",
                    },
                },
                where = { Z.BURNING, 95.1, 31.6, "Cyrus Therepentous", "Slither Rock cave" },
                prep = "Bring the Altered Black Dragonflight Molt to use on Bael'Gar's corpse.",
                todo = "Slay Bael'Gar inside BRD, use the Altered Black Dragonflight Molt on his remains, and return the Encased Fiery Essence to Cyrus.",
                reward = "Flameweave Cuffs, Molten Fists, or Rubidium Hammer",
            },

            -- Horde-specific
            {
                id = 97197, title = "Fragment of the Firelands", level = 46, faction = "Horde", forever = true,
                where = { Z.MULGORE, 33.4, 22.5, "Alaana Stormwalker", "North Mulgore" },
                todo = "Recover a Fragment of the Firelands inside Blackrock Depths and return it to Alaana Stormwalker in Mulgore.",
                reward = "WoW: Forever Horde dungeon quest reward",
            },
            {
                id = 4081, title = "KILL ON SIGHT: Dark Iron Dwarves", level = 48, faction = "Horde",
                where = { Z.BADLANDS, 5.8, 47.6, "Wanted Poster (Kargath)", "Kargath" },
                turnin = { Z.BADLANDS, 5.8, 47.5, "Warlord Goretooth", "Kargath" },
                todo = "Slay 15 Anvilrage Guardsmen, 10 Anvilrage Wardens, and 5 Anvilrage Footmen inside BRD and report to Warlord Goretooth.",
                reward = "XP, coin & unlocks High Ranking Dark Iron Officials",
            },
            {
                id = 4082, title = "KILL ON SIGHT: High Ranking Dark Iron Officials", level = 50, faction = "Horde",
                pre = { 4081 },
                where = { Z.BADLANDS, 5.8, 47.6, "Wanted Poster (Kargath)", "Kargath" },
                turnin = { Z.BADLANDS, 5.8, 47.5, "Warlord Goretooth", "Kargath" },
                todo = "Slay 10 Anvilrage Medics, 10 Anvilrage Soldiers, and 10 Anvilrage Officers inside BRD and report to Warlord Goretooth.",
                reward = "XP, coin & unlocks Operation: Death to Angerforge chain",
            },
            {
                id = 4132, title = "Operation: Death to Angerforge", level = 52, faction = "Horde",
                pre = { 4121 },
                preSteps = {
                    {
                        id = 4122, title = "Grark Lorkrub", level = 52,
                        where = { Z.BADLANDS, 5.9, 47.6, "Lexlort", "Kargath" },
                        turnin = { Z.BURNING, 40.2, 34.2, "Grark Lorkrub", "Blackrock Stronghold" },
                        objShort = "Find Grark Lorkrub at Blackrock Stronghold (Burning Steppes 40, 34)",
                        todo = "Pick up from Lexlort in Kargath and locate Grark Lorkrub in Blackrock Stronghold (Burning Steppes 40.2, 34.2).",
                    },
                    {
                        id = 4121, title = "Precarious Predicament", level = 52,
                        where = { Z.BURNING, 40.2, 34.2, "Grark Lorkrub", "Blackrock Stronghold" },
                        turnin = { Z.BADLANDS, 5.9, 47.6, "Lexlort", "Kargath" },
                        todo = "Escort Grark Lorkrub through Burning Steppes and Blackrock Mountain into Searing Gorge, then return to Lexlort in Kargath.",
                    },
                },
                where = { Z.BADLANDS, 5.8, 47.5, "Warlord Goretooth", "Kargath" },
                todo = "Slay General Angerforge inside BRD and return to Warlord Goretooth.",
                reward = "Warstrife Leggings or Gargoyle Slashers",
            },
            {
                id = 3907, title = "Disharmony of Fire", level = 48, faction = "Horde",
                pre = { 3906 },
                preSteps = {
                    {
                        id = 3906, title = "Disharmony of Flame", level = 48,
                        where = { Z.BADLANDS, 3.3, 48.3, "Thunderheart", "Kargath" },
                        todo = "Slay Overmaster Pyron right outside the BRD instance portal and return to Thunderheart in Kargath.",
                    },
                },
                where = { Z.BADLANDS, 3.3, 48.3, "Thunderheart", "Kargath" },
                todo = "Slay Lord Incendius inside BRD and loot the Tablet of Seven from his remains.",
                reward = "Ogre Forged Hauberk, Blazing Emblem, or Pyremail Wristguards",
            },
            {
                id = 7201, title = "The Last Element", level = 48, faction = "Horde",
                pre = { 3906 },
                preSteps = {
                    {
                        id = 3906, title = "Disharmony of Flame", level = 48,
                        where = { Z.BADLANDS, 3.3, 48.3, "Thunderheart", "Kargath" },
                        todo = "Slay Overmaster Pyron right outside the BRD instance portal and return to Thunderheart in Kargath.",
                    },
                },
                where = { Z.BADLANDS, 2.9, 47.8, "Shadowmage Vivian Lagrave", "Kargath" },
                todo = "Collect 10 Essence of the Elements from golems and elementals inside BRD.",
                reward = "XP & coin",
            },
            {
                id = 4134, title = "Lost Thunderbrew Recipe", level = 50, faction = "Horde",
                where = { Z.BADLANDS, 2.9, 47.8, "Shadowmage Vivian Lagrave", "Kargath" },
                todo = "Smash the Thunderbrew kegs in the Grim Guzzler to summon Hurley Blackbreath and loot the Lost Thunderbrew Recipe.",
                reward = "XP & coin",
            },
            {
                id = 4063, title = "The Rise of the Machines", level = 52, faction = "Horde",
                pre = { 4062 },
                preSteps = {
                    {
                        id = 4061, title = "The Rise of the Machines (1)", level = 52,
                        where = { Z.BADLANDS, 3.0, 47.8, "Hierophant Theodora Mulvadania", "Kargath" },
                        todo = "Collect 10 Fractured Elemental Shards from golems and elementals in Burning Steppes and return to Theodora.",
                    },
                    {
                        id = 4062, title = "The Rise of the Machines (2)", level = 52,
                        where = { Z.BADLANDS, 3.0, 47.8, "Hierophant Theodora Mulvadania", "Kargath" },
                        turnin = { Z.BADLANDS, 25.9, 44.9, "Lotwil Veriatus", "Central Badlands" },
                        objShort = "Deliver Elemental Shard Sample to Lotwil Veriatus (Badlands 26, 45)",
                        todo = "Deliver the Elemental Shard Sample to Lotwil Veriatus in Central Badlands (25.9, 44.9).",
                    },
                },
                where = { Z.BADLANDS, 25.9, 44.9, "Lotwil Veriatus", "Central Badlands" },
                todo = "Slay Golem Lord Argelmach for his head and collect 10 Intact Elemental Cores from golems in the Manufactory inside BRD.",
                reward = "XP & coin",
            },
            {
                id = 4003, title = "The Royal Rescue", level = 48, faction = "Horde",
                pre = { 4002 },
                preSteps = {
                    {
                        id = 3981, title = "Commander Gor'shak", level = 48,
                        where = { Z.BADLANDS, 6.0, 47.7, "Galamav the Marksman", "Kargath" },
                        turnin = { Z.BRD, nil, nil, "Commander Gor'shak", "Prison block (inside BRD)" },
                        objShort = "Find Commander Gor'shak in the BRD prison block",
                        todo = "Find Commander Gor'shak in the Detention Block inside Blackrock Depths (requires 3906 Disharmony of Flame first).",
                    },
                    {
                        id = 3982, title = "What Is Going On? (1)", level = 48, inside = true,
                        where = { Z.BRD, nil, nil, "Commander Gor'shak", "Prison block (inside BRD)" },
                        todo = "Defend Commander Gor'shak in his cell against waves of Anvilrage guards.",
                    },
                    {
                        id = 4001, title = "What Is Going On? (2)", level = 48, inside = true,
                        where = { Z.BRD, nil, nil, "Commander Gor'shak", "Prison block (inside BRD)" },
                        turnin = { Z.ORGRIMMAR, 31.7, 37.8, "Thrall", "Valley of Wisdom" },
                        todo = "Speak with Kharan Mighthammer in the nearby prison cell, then report to Thrall in Orgrimmar.",
                    },
                    {
                        id = 4002, title = "The Eastern Kingdom", level = 48,
                        where = { Z.ORGRIMMAR, 31.7, 37.8, "Thrall", "Valley of Wisdom" },
                        objShort = "Speak with Thrall in Orgrimmar",
                        todo = "Speak with Thrall in Orgrimmar to receive The Royal Rescue.",
                    },
                },
                where = { Z.ORGRIMMAR, 31.7, 37.8, "Thrall", "Valley of Wisdom" },
                turnin = { Z.BRD, nil, nil, "Princess Moira Bronzebeard", "Imperial Seat (after Emperor)" },
                prep = "Do NOT kill Princess Moira during the Emperor Dagran Thaurissan fight!",
                todo = "Slay Emperor Dagran Thaurissan while keeping Princess Moira alive, then speak with her.",
                reward = "Unlocks The Princess Saved? (Thrall's Resolve / Eye of Orgrimmar)",
            },
            {
                id = 4004, title = "The Princess Saved?", level = 48, faction = "Horde",
                inside = true, pre = { 4003 },
                where = { Z.BRD, nil, nil, "Princess Moira Bronzebeard", "Imperial Seat (after Emperor)" },
                turnin = { Z.ORGRIMMAR, 31.7, 37.8, "Thrall", "Valley of Wisdom" },
                objShort = "Return to Thrall in Orgrimmar",
                todo = "Pick up from Princess Moira after defeating Emperor Dagran Thaurissan, then return to Thrall in Orgrimmar.",
                reward = "Thrall's Resolve or Eye of Orgrimmar",
            },

            -- Alliance-specific
            {
                id = 4263, title = "Incendius!", level = 48, faction = "Alliance",
                pre = { 4262 },
                preSteps = {
                    {
                        id = 4262, title = "Overmaster Pyron", level = 48,
                        where = { Z.BURNING, 85.4, 70.1, "Jalinda Sprig", "Morgan's Vigil" },
                        todo = "Slay Overmaster Pyron right outside the BRD instance portal and return to Jalinda Sprig.",
                    },
                },
                where = { Z.BURNING, 85.4, 70.1, "Jalinda Sprig", "Morgan's Vigil" },
                todo = "Slay Lord Incendius inside BRD and return to Jalinda Sprig.",
                reward = "Ogre Forged Hauberk, Blazing Emblem, or Pyremail Wristguards",
            },
            {
                id = 4286, title = "The Good Stuff", level = 50, faction = "Alliance",
                where = { Z.BURNING, 84.6, 68.7, "Oralius", "Morgan's Vigil" },
                todo = "Collect 20 Dark Iron Fanny Packs from Dark Iron dwarves inside BRD.",
                reward = "XP & coin",
            },
            {
                id = 4126, title = "Hurley Blackbreath", level = 50, faction = "Alliance",
                where = { Z.DUNMOROGH, 46.8, 52.4, "Ragnar Thunderbrew", "Kharanos" },
                todo = "Smash the Thunderbrew kegs in the Grim Guzzler to summon Hurley Blackbreath and loot the Lost Thunderbrew Recipe.",
                reward = "XP & coin",
            },
            {
                id = 4362, title = "The Fate of the Kingdom", level = 50, faction = "Alliance",
                pre = { 4361 },
                preSteps = {
                    {
                        id = 3702, title = "The Smoldering Ruins of Thaurissan (1)", level = 50,
                        where = { Z.IRONFORGE, 38.4, 55.3, "Royal Historian Archesonus", "The High Seat" },
                        objShort = "Listen to Royal Historian Archesonus in Ironforge",
                        todo = "Listen to Royal Historian Archesonus in Ironforge.",
                    },
                    {
                        id = 3701, title = "The Smoldering Ruins of Thaurissan (2)", level = 50,
                        where = { Z.IRONFORGE, 38.4, 55.3, "Royal Historian Archesonus", "The High Seat" },
                        todo = "Inspect 12 Thaurissan Relics in the Ruins of Thaurissan (Burning Steppes) and return to Archesonus.",
                    },
                    {
                        id = 4341, title = "Kharan Mighthammer", level = 50,
                        where = { Z.IRONFORGE, 39.1, 56.2, "King Magni Bronzebeard", "The High Seat" },
                        turnin = { Z.BRD, nil, nil, "Kharan Mighthammer", "Prison block (inside BRD)" },
                        objShort = "Find Kharan Mighthammer in the BRD prison block",
                        todo = "Find Kharan Mighthammer in the Detention Block inside BRD.",
                    },
                    {
                        id = 4342, title = "Kharan's Tale", level = 50, inside = true,
                        where = { Z.BRD, nil, nil, "Kharan Mighthammer", "Prison block (inside BRD)" },
                        todo = "Listen to Kharan Mighthammer's story in his cell.",
                    },
                    {
                        id = 4361, title = "The Bearer of Bad News", level = 50, inside = true,
                        where = { Z.BRD, nil, nil, "Kharan Mighthammer", "Prison block (inside BRD)" },
                        turnin = { Z.IRONFORGE, 39.1, 56.2, "King Magni Bronzebeard", "The High Seat" },
                        objShort = "Report back to King Magni Bronzebeard in Ironforge",
                        todo = "Return to King Magni Bronzebeard in Ironforge.",
                    },
                },
                where = { Z.IRONFORGE, 39.1, 56.2, "King Magni Bronzebeard", "The High Seat" },
                turnin = { Z.BRD, nil, nil, "Princess Moira Bronzebeard", "Imperial Seat (after Emperor)" },
                prep = "Do NOT kill Princess Moira during the Emperor Dagran Thaurissan fight!",
                todo = "Slay Emperor Dagran Thaurissan while keeping Princess Moira alive, then speak with her.",
                reward = "Unlocks The Princess's Surprise (Songstone of Ironforge / Magni's Will)",
            },
            {
                id = 4363, title = "The Princess's Surprise", level = 50, faction = "Alliance",
                inside = true, pre = { 4362 },
                where = { Z.BRD, nil, nil, "Princess Moira Bronzebeard", "Imperial Seat (after Emperor)" },
                turnin = { Z.IRONFORGE, 39.1, 56.2, "King Magni Bronzebeard", "The High Seat" },
                objShort = "Return to King Magni Bronzebeard in Ironforge",
                todo = "Pick up from Princess Moira after defeating Emperor Dagran Thaurissan, then return to King Magni in Ironforge.",
                reward = "Songstone of Ironforge or Magni's Will",
            },
            {
                id = 4322, title = "Jail Break!", level = 50, faction = "Alliance",
                inside = true, pre = { 4282 },
                preSteps = {
                    {
                        id = 4241, title = "Marshal Windsor", level = 48,
                        where = { Z.BURNING, 84.7, 69.0, "Marshal Maxwell", "Morgan's Vigil" },
                        turnin = { Z.BRD, nil, nil, "Marshal Windsor", "Prison block (inside BRD)" },
                        objShort = "Find Marshal Windsor in the BRD prison block",
                        todo = "Find Marshal Windsor in the Detention Block inside BRD (part of Onyxia attunement; see /ezgg attune).",
                    },
                    {
                        id = 4242, title = "Abandoned Hope", level = 48, inside = true,
                        where = { Z.BRD, nil, nil, "Marshal Windsor", "Prison block (inside BRD)" },
                        turnin = { Z.BURNING, 84.7, 69.0, "Marshal Maxwell", "Morgan's Vigil" },
                        objShort = "Report back to Marshal Maxwell at Morgan's Vigil",
                        todo = "Return to Marshal Maxwell at Morgan's Vigil.",
                    },
                    {
                        id = 4264, title = "A Crumpled Up Note", level = 50, inside = true,
                        where = { Z.BRD, nil, nil, "Dark Iron mobs (random drop)", "Inside BRD" },
                        turnin = { Z.BRD, nil, nil, "Marshal Windsor", "Prison block (inside BRD)" },
                        objShort = "Loot A Crumpled Up Note in BRD and bring it to Marshal Windsor",
                        todo = "Loot A Crumpled Up Note from Dark Iron mobs inside BRD and bring it to Marshal Windsor.",
                    },
                    {
                        id = 4282, title = "A Shred of Hope", level = 50, inside = true,
                        where = { Z.BRD, nil, nil, "Marshal Windsor", "Prison block (inside BRD)" },
                        todo = "Kill General Angerforge and Golem Lord Argelmach for Marshal Windsor's Lost Information, then return to Windsor.",
                    },
                },
                where = { Z.BRD, nil, nil, "Marshal Windsor", "Prison block (inside BRD)" },
                turnin = { Z.BURNING, 84.7, 69.0, "Marshal Maxwell", "Morgan's Vigil" },
                attuneTag = "Ony Attune",
                todo = "Escort Marshal Windsor out of BRD (needs Prison Cell Key from High Interrogator Gerstahn), then turn in to Marshal Maxwell.",
                reward = "Continues Alliance Onyxia Attunement (/ezgg attune)",
            },
        },
    },
    {
        key = "brs",
        name = "Blackrock Spire (LBRS & UBRS)",
        short = "LBRS / UBRS",
        levels = "55-60",
        where = { Z.BURNING, 29.0, 38.0, "Blackrock Mountain (upper balcony chain -> BRS portal)", "Blackrock Mountain" },
        quests = {
            -- Lower Blackrock Spire (LBRS)
            {
                id = 4862, title = "[LBRS] En-Ay-Es-Tee-Why", level = 55, faction = "Shared",
                where = { Z.BURNING, 65.1, 23.9, "Kibler", "Flame Crest" },
                todo = "Loot 15 Spire Spider Eggs from the spider area in Lower Blackrock Spire (LBRS).",
                reward = "Smolderweb Carrier (pet) & XP",
            },
            {
                id = 4729, title = "[LBRS] Kibler's Exotic Pets", level = 55, faction = "Shared",
                where = { Z.BURNING, 65.1, 23.9, "Kibler", "Flame Crest" },
                todo = "Use the Empty Worg Cage on a Bloodaxe Worg Pup near Mother Smolderweb / Quartermaster Zigris in LBRS.",
                reward = "Worg Carrier (pet)",
            },
            {
                id = 4866, title = "[LBRS] Mother's Milk", level = 55, faction = "Shared",
                where = { Z.BURNING, 65.0, 23.8, "Ragged John", "Flame Crest" },
                todo = "Get poisoned by Mother Smolderweb in LBRS and return to Ragged John while still carrying her venom (don't cleanse or die!).",
                reward = "XP & Gold",
            },
            {
                id = 4724, title = "[LBRS] The Pack Mistress", level = 55, faction = "Horde",
                where = { Z.BADLANDS, 5.8, 47.6, "Lexlort", "Kargath" },
                todo = "Slay Halycon, pack mistress of the Bloodaxe worgs, in Lower Blackrock Spire (LBRS).",
                reward = "Pre-BiS Ring / Neck",
            },
            {
                id = 4701, title = "[LBRS] Put Her Down", level = 55, faction = "Alliance",
                where = { Z.BURNING, 85.8, 69.0, "Helendis Riverhorn", "Morgan's Vigil" },
                todo = "Slay Halycon in Lower Blackrock Spire (LBRS).",
                reward = "Pre-BiS Ring / Neck",
            },
            {
                id = 4768, title = "[LBRS] The Darkstone Tablet", level = 57, faction = "Horde",
                where = { Z.BADLANDS, 2.9, 47.8, "Shadowmage Vivian Lagrave", "Kargath" },
                todo = "Loot the Darkstone Tablet from the chest near Warmaster Voone / Shadow Hunter Vosh'gajin in LBRS.",
                reward = "XP & Gold",
            },
            {
                id = 4764, title = "[LBRS] Doomrigger's Clasp", level = 57, faction = "Alliance",
                where = { Z.BURNING, 84.8, 69.0, "Mayara Brightwing", "Morgan's Vigil" },
                todo = "Loot Doomrigger's Clasp from the chest near Quartermaster Zigris in Lower Blackrock Spire (LBRS).",
                reward = "XP & Gold",
            },
            {
                id = 4788, title = "[LBRS] The Final Tablets", level = 40, faction = "Shared",
                where = { Z.TANARIS, 52.5, 26.9, "Prospector Ironboot", "Gadgetzan" },
                todo = "Retrieve the Fifth and Sixth Mosh'aru Tablets from LBRS (follow-up after The First and the Second in Hinterlands).",
                reward = "Pre-BiS / XP",
            },
            {
                id = 4903, title = "[LBRS] Warlord's Command", level = 55, faction = "Horde",
                where = { Z.BADLANDS, 5.8, 47.6, "Warlord Goretooth", "Kargath" },
                attuneTag = "Ony Attune",
                todo = "Kill Highlord Omokk, War Master Voone, and Overlord Wyrmthalak in LBRS and loot the Important Blackrock Documents.",
                reward = "Starts Horde Onyxia Attunement (/ezgg attune) + Omokk's Girth Restrainer",
            },
            {
                id = 5081, title = "[LBRS] Maxwell's Mission", level = 55, faction = "Alliance",
                where = { Z.BURNING, 84.7, 69.0, "Marshal Maxwell", "Morgan's Vigil" },
                todo = "Kill War Master Voone, Highlord Omokk, and Overlord Wyrmthalak in Lower Blackrock Spire.",
                reward = "Pre-BiS Boots / Ring",
            },
            {
                id = 4742, title = "[LBRS] Seal of Ascension (UBRS Key)", level = 57, faction = "Shared",
                where = { Z.BRS, nil, nil, "Vaelan (Scarshield Infiltrator)", "Inside LBRS (first ramp)" },
                inside = true,
                todo = "Collect Unadorned Seal of Ascension + Gemstones of Spirestone (Omokk), Smolderthorn (Voone), and Bloodaxe (Wyrmthalak) in LBRS.",
                reward = "Unlocks UBRS Key chain (only 1 player per group needs the key)",
            },
            {
                id = 4867, title = "[LBRS] Urok Doomhowl", level = 55, faction = "Shared",
                where = { Z.BRS, nil, nil, "Warosh", "Inside LBRS (near ogre bridge)" },
                inside = true,
                todo = "Place Omokk's Head on the Roughshod Pike in the ogre mound, survive the waves, defeat Urok Doomhowl, and loot Warosh's Mojo.",
                reward = "Pre-BiS Gloves / Belt / XP",
            },
            {
                id = 4982, title = "[LBRS] Bijou's Belongings", level = 55, faction = "Horde",
                where = { Z.BRS, nil, nil, "Bijou", "Inside LBRS (near Highlord Omokk)" },
                inside = true,
                todo = "Recover Bijou's Belongings from the ogre area inside Lower Blackrock Spire.",
                reward = "Unlocks Bijou's Reconnaissance Report",
            },
            {
                id = 5001, title = "[LBRS] Bijou's Belongings", level = 55, faction = "Alliance",
                where = { Z.BRS, nil, nil, "Bijou", "Inside LBRS (near Highlord Omokk)" },
                inside = true,
                todo = "Recover Bijou's Belongings from the ogre area inside Lower Blackrock Spire.",
                reward = "Unlocks Message to Maxwell",
            },
            -- Upper Blackrock Spire (UBRS)
            {
                id = 4974, title = "[UBRS] For The Horde!", level = 55, faction = "Horde",
                pre = { 4941 },
                where = { Z.ORGRIMMAR, 31.8, 37.8, "Thrall", "Valley of Wisdom" },
                attuneTag = "Ony Attune",
                todo = "Slay Warchief Rend Blackhand in Upper Blackrock Spire (UBRS) and bring his head to Thrall.",
                reward = "Blackhand's Breadth (+2% Crit Trinket!) + Continues Onyxia Attunement",
            },
            {
                id = 5102, title = "[UBRS] General Drakkisath's Demise", level = 55, faction = "Alliance",
                where = { Z.BURNING, 84.7, 69.0, "Marshal Maxwell", "Morgan's Vigil" },
                todo = "Slay General Drakkisath in Upper Blackrock Spire (UBRS) after completing Maxwell's Mission / Seal of Ascension.",
                reward = "Blackhand's Breadth (+2% Crit Trinket!)",
            },
            {
                id = 5160, title = "[UBRS] The Matron Protectorate", level = 57, faction = "Shared",
                where = { Z.BRS, nil, nil, "Awbee", "Inside UBRS (behind Rend / Gyth)" },
                inside = true,
                turnin = { Z.WINTERSPRING, 54.5, 51.2, "Haleh", "Top of Mazthoril, Winterspring" },
                todo = "Speak with Awbee inside UBRS after Warchief Rend Blackhand and bring Awbee's Scale to Haleh in Winterspring.",
                reward = "Unlocks Wrath of the Blue Flight (Pre-BiS items)",
            },
            {
                id = 5124, title = "[UBRS] Fiery Plate Gauntlets", level = 55, faction = "Shared",
                where = { Z.BURNING, 65.1, 23.9, "Tinkee Steamboil", "Flame Crest" },
                todo = "Collect Enchanted Thorium / Flameheart drops in Upper Blackrock Spire for Tinkee Steamboil.",
                reward = "Plans: Fiery Plate Gauntlets / XP",
            },
            {
                id = 5127, title = "[UBRS] The Demon Forge", level = 55, faction = "Shared",
                where = { Z.BURNING, 65.1, 23.9, "Tinkee Steamboil", "Flame Crest" },
                todo = "Kill Goraluk Anvilcrack in UBRS and forge the Demon Forged Breastplate / collect his hammer.",
                reward = "Blacksmithing Plans / XP",
            },
            {
                id = 6602, title = "[UBRS] Blood of the Black Dragon Champion", level = 55, faction = "Horde",
                pre = { 6601 },
                where = { Z.DESOLACE, 54.0, 2.0, "Rexxar (patrols road)", "Desolace" },
                attuneTag = "Ony Attune",
                todo = "Slay General Drakkisath in UBRS and loot the Blood of the Black Dragon Champion for Rexxar.",
                reward = "Drakefire Amulet (Onyxia's Lair Key!)",
            },
            {
                id = 6502, title = "[UBRS] Drakefire Amulet", level = 50, faction = "Alliance",
                pre = { 6501 },
                where = { Z.WINTERSPRING, 54.5, 51.2, "Haleh (top of Mazthoril)", "Winterspring" },
                attuneTag = "Ony Attune",
                todo = "Slay General Drakkisath in UBRS and bring the Blood of the Black Dragon Champion to Haleh.",
                reward = "Drakefire Amulet (Onyxia's Lair Key!)",
            },
        },
    },
    {
        key = "scholo",
        name = "Scholomance",
        short = "Scholomance",
        levels = "58-60",
        where = { Z.WPL, 69.0, 73.0, "Caer Darrow Keep (needs Skeleton Key)", "Caer Darrow" },
        quests = {
            {
                id = 5533, title = "Scholomance (Skeleton Key Chain)", level = 55, faction = "Horde",
                where = { Z.WPL, 83.2, 68.9, "High Executor Derrington", "The Bulwark" },
                todo = "Start the Skeleton Key chain (leads through Skeletal Fragments -> Mold Rhymes With... -> Fire Plume Forged -> Araj's Scarab -> The Key to Scholomance).",
                reward = "Skeleton Key (opens Scholomance door!)",
            },
            {
                id = 5537, title = "Skeletal Fragments", level = 55, faction = "Shared",
                where = { Z.WPL, 83.2, 68.9, "Apothecary Dithers / Alchemist Arbington", "The Bulwark / Chillwind Camp" },
                todo = "Collect 15 Skeletal Fragments from skeletons in Andorhal (Western Plaguelands) to forge the Skeleton Key.",
                reward = "Continues Skeleton Key chain",
            },
            {
                id = 5505, title = "The Key to Scholomance", level = 55, faction = "Shared",
                where = { Z.WPL, 83.2, 68.9, "Apothecary Dithers / Alchemist Arbington", "The Bulwark / Chillwind Camp" },
                todo = "Defeat Araj the Summoner in Andorhal for Araj's Scarab to complete the Skeleton Key.",
                reward = "Skeleton Key",
            },
            {
                id = 5382, title = "Doctor Theolen Krastinov, the Butcher", level = 55, faction = "Shared",
                where = { Z.WPL, 70.4, 73.9, "Eva Sarkhoff (outside Scholomance)", "Caer Darrow" },
                todo = "Slay Doctor Theolen Krastinov inside Scholomance and burn Eva's & Lucien's remains.",
                reward = "Unlocks Krastinov's Bag of Horrors & Mirah's Song!",
            },
            {
                id = 5384, title = "Kirtonos the Herald", level = 56, faction = "Shared",
                pre = { 5382 },
                where = { Z.WPL, 70.4, 73.9, "Eva Sarkhoff (outside Scholomance)", "Caer Darrow" },
                todo = "Place Blood of Innocents at the brazier on the porch inside Scholomance to summon and kill Kirtonos the Herald.",
                reward = "Mirah's Song (BiS Pre-Raid Sword!) or Band of Flesh",
            },
            {
                id = 5343, title = "Barov Family Fortune (Horde)", level = 56, faction = "Horde",
                where = { Z.WPL, 83.0, 71.9, "Alexi Barov", "The Bulwark" },
                todo = "Retrieve the 4 Barov Family Deeds scattered inside Scholomance (Brill, Tarren Mill, Southshore, Caer Darrow).",
                reward = "Barov Peasant Caller (trinket)",
            },
            {
                id = 5341, title = "Barov Family Fortune (Alliance)", level = 56, faction = "Alliance",
                where = { Z.WPL, 42.9, 84.4, "Weldon Barov", "Chillwind Camp" },
                todo = "Retrieve the 4 Barov Family Deeds scattered inside Scholomance.",
                reward = "Barov Peasant Caller (trinket)",
            },
            {
                id = 5529, title = "Plagued Hatchlings", level = 55, faction = "Shared",
                where = { Z.EPL, 81.5, 59.8, "Betina Bigglezink", "Light's Hope Chapel" },
                todo = "Slay 20 Plagued Hatchlings inside Scholomance.",
                reward = "XP & Argent Dawn rep",
            },
            {
                id = 5511, title = "The Key to Scholomance (Ras Frostwhisper)", level = 57, faction = "Shared",
                where = { Z.WPL, 70.6, 73.9, "Magistrate Marduke", "Caer Darrow" },
                todo = "Complete the Ras Frostwhisper chain (Human Remains -> Soulbound Keepsake -> Lich, Ras Frostwhisper) inside Scholomance.",
                reward = "Pre-BiS Helm / Chest / Cloak",
            },
            {
                id = 5466, title = "The Lich, Ras Frostwhisper", level = 57, faction = "Shared",
                where = { Z.WPL, 70.6, 73.9, "Magistrate Marduke", "Caer Darrow" },
                todo = "Use the Soulbound Keepsake on Ras Frostwhisper inside Scholomance to make him mortal, then slay him and loot his head.",
                reward = "Darrowspike / Crown of Caer Darrow / Ornate Adamantium Breastplate",
            },
            {
                id = 5385, title = "The Remains of Trey Lightforge", level = 55, faction = "Shared",
                where = { Z.WPL, 70.4, 73.9, "Eva Sarkhoff", "Caer Darrow" },
                todo = "Complete the follow-up quests around Caer Darrow & Scholomance.",
                reward = "XP & Gold",
            },
        },
    },
    {
        key = "strat",
        name = "Stratholme",
        short = "Stratholme",
        levels = "58-60",
        where = { Z.EPL, 30.8, 14.3, "Stratholme Main Gate (Live) / Service Gate 47.9, 23.9 (UD)", "Stratholme" },
        quests = {
            {
                id = 5282, title = "The Restless Souls (Egan's Blaster)", level = 55, faction = "Shared",
                where = { Z.EPL, 14.5, 33.7, "Egan", "Plaguewood" },
                todo = "Use Egan's Blaster on Spectral/Ghostly Citizens inside Stratholme Live Side to free 15 Restless Souls.",
                reward = "Pre-BiS Cloak / Hammer",
            },
            {
                id = 5263, title = "Above and Beyond", level = 55, faction = "Shared",
                where = { Z.EPL, 81.5, 59.8, "Duke Nicholas Zverenhoff", "Light's Hope Chapel" },
                todo = "Slay Baron Rivendare in Stratholme Undead Side and bring his head to Light's Hope Chapel.",
                reward = "Seal of the Dawn / Rune of the Dawn (BiS vs Undead trinket!)",
            },
            {
                id = 5251, title = "The Archivist", level = 55, faction = "Shared",
                where = { Z.EPL, 81.5, 59.8, "Duke Nicholas Zverenhoff", "Light's Hope Chapel" },
                todo = "Kill Archivist Galford in Stratholme Live Side and burn the Scarlet Archives.",
                reward = "Unlocks The Truth Comes Crashing Down (Balnazzar)",
            },
            {
                id = 5262, title = "The Truth Comes Crashing Down", level = 55, faction = "Shared",
                pre = { 5251 },
                where = { Z.STRAT, nil, nil, "Head of Balnazzar (drops from Balnazzar)", "Stratholme Live Side" },
                inside = true,
                todo = "Loot the Head of Balnazzar in Stratholme Live Side and turn in at Light's Hope Chapel.",
                reward = "Pre-BiS Helm / Chest / Ring",
            },
            {
                id = 5212, title = "The Flesh Does Not Lie", level = 55, faction = "Shared",
                where = { Z.EPL, 81.5, 59.8, "Betina Bigglezink", "Light's Hope Chapel" },
                todo = "Collect 20 Plagued Flesh Samples from undead mobs inside Stratholme.",
                reward = "Unlocks The Active Agent",
            },
            {
                id = 5213, title = "The Active Agent", level = 55, faction = "Shared",
                pre = { 5212 },
                where = { Z.EPL, 81.5, 59.8, "Betina Bigglezink", "Light's Hope Chapel" },
                todo = "Loot the Scourge Data from the Ziggurat inside Stratholme Undead Side.",
                reward = "Argent Dawn Rep & Pre-BiS",
            },
            {
                id = 5214, title = "The Great Fras Siabi", level = 55, faction = "Shared",
                where = { Z.EPL, 81.5, 59.8, "Smokey LaRue", "Light's Hope Chapel" },
                todo = "Loot Siabi's Premium Tobacco from Fras Siabi's shop just inside Stratholme Live Side.",
                reward = "Smokey's Lighter (trinket)",
            },
            {
                id = 5243, title = "Houses of the Holy", level = 55, faction = "Shared",
                where = { Z.EPL, 81.5, 59.8, "Leonid Barthalomew", "Light's Hope Chapel" },
                todo = "Collect 5 Stratholme Holy Water from supply crates scattered throughout Stratholme.",
                reward = "Stratholme Holy Water x5 + Argent Dawn rep",
            },
            {
                id = 5225, title = "Target: Gahrron's Withering / Ramstein", level = 56, faction = "Shared",
                where = { Z.EPL, 81.5, 59.8, "Light's Hope Chapel", "Eastern Plaguelands" },
                todo = "Clear the Stratholme Undead Side bosses (Magistrate Barthilas, Nerub'enkan, Ramstein) along the way to Baron Rivendare.",
                reward = "Argent Dawn rep & Pre-BiS drops",
            },
            {
                id = 5242, title = "A Final Blow", level = 56, faction = "Shared",
                where = { Z.EPL, 26.5, 74.8, "Tirion Fordring", "Thondroril River" },
                todo = "Slay Grand Crusader Dathrohan / Balnazzar & Scarlet leaders in Stratholme Live Side.",
                reward = "Mark of Fordring (BiS Melee/Hunter Neck!)",
            },
        },
    },
    {
        key = "dm",
        name = "Dire Maul (East, West & North)",
        short = "Dire Maul",
        levels = "55-60",
        where = { Z.FERALAS, 59.0, 44.0, "Dire Maul Courtyard (East / West / North portals)", "Feralas" },
        quests = {
            -- Dire Maul East
            {
                id = 7441, title = "Pusillin and the Elder Azj'Tordin", level = 54, faction = "Shared",
                where = { Z.FERALAS, 76.7, 37.3, "Azj'Tordin", "Lariss Pavilion" },
                todo = "Chase and slay Pusillin in Dire Maul East to loot the Book of Incantations AND the Crescent Key (opens DM West & North!).",
                reward = "Crescent Key (opens DM West & North!)",
            },
            {
                id = 7488, title = "Lethtendris's Web (Horde)", level = 54, faction = "Horde",
                where = { Z.FERALAS, 75.3, 43.8, "Talo Thornhoof", "Camp Mojache" },
                todo = "Slay Lethtendris in Dire Maul East and loot Lethtendris's Web.",
                reward = "XP & Gold",
            },
            {
                id = 7489, title = "Lethtendris's Web (Alliance)", level = 54, faction = "Alliance",
                where = { Z.FERALAS, 30.6, 42.7, "Latronicus Moonspear", "Feathermoon Stronghold" },
                todo = "Slay Lethtendris in Dire Maul East and loot Lethtendris's Web.",
                reward = "XP & Gold",
            },
            {
                id = 7461, title = "The Madness Within", level = 56, faction = "Shared",
                where = { Z.DIREMAUL, nil, nil, "Shen'dralar Ancient", "Inside DM West (courtyard)" },
                inside = true,
                todo = "Disable the 5 Pylons in Dire Maul West, then slay Immol'thar and Prince Tortheldrin.",
                reward = "Pre-BiS Trinket / Ring / Boots",
            },
            {
                id = 7462, title = "The Treasure of the Shen'dralar", level = 56, faction = "Shared",
                pre = { 7461 },
                where = { Z.DIREMAUL, nil, nil, "Shen'dralar Ancient", "Inside DM West" },
                inside = true,
                todo = "Claim the Treasure of the Shen'dralar in the Athenaeum after defeating Prince Tortheldrin.",
                reward = "Pre-BiS Reward",
            },
            {
                id = 7481, title = "Elven Legends (Alliance)", level = 56, faction = "Alliance",
                where = { Z.FERALAS, 30.6, 42.7, "Scholar Runethread", "Feathermoon Stronghold" },
                todo = "Find Kariel Winthalus's skeletal remains inside Dire Maul West.",
                reward = "Pre-BiS / XP",
            },
            {
                id = 7482, title = "Elven Legends (Horde)", level = 56, faction = "Horde",
                where = { Z.FERALAS, 75.7, 43.8, "Sage Korolusk", "Camp Mojache" },
                todo = "Find Kariel Winthalus's skeletal remains inside Dire Maul West.",
                reward = "Pre-BiS / XP",
            },
            -- Dire Maul North & Tribute
            {
                id = 5526, title = "Shards of the Felvine", level = 56, faction = "Shared",
                where = { Z.FERALAS, 75.0, 44.0, "Camp Mojache / Feathermoon", "Feralas" },
                todo = "Collect a Felvine Shard inside Dire Maul East (after killing Alzzin the Wildshaper) using the Relic Bundle.",
                reward = "Pre-BiS / XP",
            },
            {
                id = 7703, title = "Unfinished Gordok Business", level = 56, faction = "Shared",
                where = { Z.DIREMAUL, nil, nil, "Captain Kromcrush", "Inside DM North (after becoming King!)" },
                inside = true,
                todo = "Complete a Dire Maul North Tribute Run (leave guards alive, kill King Gordok) to become King of the Gordok, then talk to Captain Kromcrush for the Tribute Chest & follow-up!",
                reward = "Gordok Tribute Chest (BiS Rings, Buffs, & Pre-BiS Weapons!)",
            },
            -- Class Trinket Books (DM Library)
            {
                id = 7501, title = "The Greatest Race of Hunters", level = 54, faction = "Shared", class = "HUNTER",
                where = { Z.DIREMAUL, nil, nil, "Lorekeeper Lydros (needs book drop)", "DM West Library" },
                inside = true,
                todo = "Bring 'The Greatest Race of Hunters' book (drops in Dire Maul / AH) to Lorekeeper Lydros in the Dire Maul Library.",
                reward = "Royal Seal of Eldre'Thalas (BiS Hunter Trinket!)",
            },
            {
                id = 7498, title = "Garona: A Study on Stealth and Treachery", level = 54, faction = "Shared", class = "ROGUE",
                where = { Z.DIREMAUL, nil, nil, "Lorekeeper Lydros (needs book drop)", "DM West Library" },
                inside = true,
                todo = "Bring the Rogue Dire Maul class book to Lorekeeper Lydros in the Dire Maul Library.",
                reward = "Royal Seal of Eldre'Thalas (Rogue Trinket)",
            },
            {
                id = 7499, title = "Codex of Defense", level = 54, faction = "Shared", class = "WARRIOR",
                where = { Z.DIREMAUL, nil, nil, "Lorekeeper Lydros (needs book drop)", "DM West Library" },
                inside = true,
                todo = "Bring Codex of Defense to Lorekeeper Lydros in the Dire Maul Library.",
                reward = "Royal Seal of Eldre'Thalas (Warrior Trinket)",
            },
            {
                id = 7500, title = "The Arcanist's Cookbook", level = 54, faction = "Shared", class = "MAGE",
                where = { Z.DIREMAUL, nil, nil, "Lorekeeper Lydros (needs book drop)", "DM West Library" },
                inside = true,
                todo = "Bring The Arcanist's Cookbook to Lorekeeper Lydros in the Dire Maul Library.",
                reward = "Royal Seal of Eldre'Thalas (Mage Trinket)",
            },
            {
                id = 7502, title = "Harnessing Shadows", level = 54, faction = "Shared", class = "WARLOCK",
                where = { Z.DIREMAUL, nil, nil, "Lorekeeper Lydros (needs book drop)", "DM West Library" },
                inside = true,
                todo = "Bring Harnessing Shadows to Lorekeeper Lydros in the Dire Maul Library.",
                reward = "Royal Seal of Eldre'Thalas (Warlock Trinket)",
            },
            {
                id = 7503, title = "Holy Bologna: What the Light Won't Tell You", level = 54, faction = "Shared", class = "PRIEST",
                where = { Z.DIREMAUL, nil, nil, "Lorekeeper Lydros (needs book drop)", "DM West Library" },
                inside = true,
                todo = "Bring Holy Bologna to Lorekeeper Lydros in the Dire Maul Library.",
                reward = "Royal Seal of Eldre'Thalas (Priest Trinket)",
            },
            {
                id = 7504, title = "The Light and How to Swing It", level = 54, faction = "Shared", class = "PALADIN",
                where = { Z.DIREMAUL, nil, nil, "Lorekeeper Lydros (needs book drop)", "DM West Library" },
                inside = true,
                todo = "Bring The Light and How to Swing It to Lorekeeper Lydros in the Dire Maul Library.",
                reward = "Royal Seal of Eldre'Thalas (Paladin Trinket)",
            },
            {
                id = 7505, title = "Frost Shock and You", level = 54, faction = "Shared", class = "SHAMAN",
                where = { Z.DIREMAUL, nil, nil, "Lorekeeper Lydros (needs book drop)", "DM West Library" },
                inside = true,
                todo = "Bring Frost Shock and You to Lorekeeper Lydros in the Dire Maul Library.",
                reward = "Royal Seal of Eldre'Thalas (Shaman Trinket)",
            },
            {
                id = 7506, title = "The Emerald Dream...", level = 54, faction = "Shared", class = "DRUID",
                where = { Z.DIREMAUL, nil, nil, "Lorekeeper Lydros (needs book drop)", "DM West Library" },
                inside = true,
                todo = "Bring The Emerald Dream... to Lorekeeper Lydros in the Dire Maul Library.",
                reward = "Royal Seal of Eldre'Thalas (Druid Trinket)",
            },
        },
    },
}

---------------------------------------------------------------------------
-- Live quest status & XP (from WoW's quest log, completion flags, & QuestieDB XP)
---------------------------------------------------------------------------
-- Verified { questLevel, baseXP } from QuestieDB's WoW Forever 1.60.1 tables.
-- Live GetQuestLogRewardXP(id) overrides these whenever the quest is in your log.
local QUEST_XP = {
    [1424]  = { 43, 4450 }, [1429]  = { 44, 3750 }, [1444]  = { 44, 3750 },
    [1445]  = { 50, 5900 }, [1446]  = { 53, 6550 }, [1448]  = { 43, 3600 },
    [1449]  = { 43, 1800 }, [1450]  = { 43,  890 }, [1451]  = { 43, 1800 },
    [1452]  = { 43, 3600 }, [1469]  = { 43, 2700 }, [1475]  = { 50, 7100 },
    [3373]  = { 55, 2800 }, [3444]  = { 51, 4900 }, [3446]  = { 51, 4900 },
    [3447]  = { 51, 6100 }, [3520]  = { 44, 3750 }, [3527]  = { 47, 5250 },
    [3528]  = { 53, 7900 }, [4787]  = { 50, 5900 }, [7028]  = { 47, 5250 },
    [7029]  = { 47, 5250 }, [7041]  = { 47, 5250 }, [7044]  = { 49, 3400 },
    [7046]  = { 49, 5700 }, [7064]  = { 51, 6100 }, [7065]  = { 51, 6100 },
    [7066]  = { 51, 6100 }, [7067]  = { 48, 5450 }, [7068]  = { 42, 3450 },
    [7070]  = { 42, 3450 }, [8151]  = { 52,  510 }, [8153]  = { 52, 5100 },
    [8231]  = { 52, 5100 }, [8232]  = { 52, 6350 }, [8233]  = { 52,  510 },
    [8234]  = { 52, 5100 }, [8235]  = { 52, 5100 }, [8236]  = { 52, 6350 },
    [8250]  = { 52,  510 }, [8251]  = { 52, 5100 }, [8252]  = { 52, 5100 },
    [8253]  = { 52, 6350 }, [8254]  = { 52,  510 }, [8255]  = { 52, 5100 },
    [8256]  = { 52, 5100 }, [8257]  = { 52, 6350 }, [8410]  = { 52, 3800 },
    [8411]  = { 52, 3800 }, [8412]  = { 52, 5100 }, [8413]  = { 52, 6350 },
    [8414]  = { 52, 5100 }, [8415]  = { 52,  510 }, [8416]  = { 52, 2550 },
    [8417]  = { 52,  510 }, [8418]  = { 52, 6350 }, [8419]  = { 52, 3800 },
    [8420]  = { 52, 3800 }, [8421]  = { 52, 5100 }, [8422]  = { 52, 6350 },
    [8423]  = { 52, 5100 }, [8424]  = { 52, 5100 }, [8425]  = { 52, 6350 },
    [9051]  = { 52, 5100 }, [9052]  = { 52, 5100 }, [9053]  = { 52, 6350 },
    [9063]  = { 52,  510 }, [92914] = { 43, 3600 }, [93016] = { 43,  360 },
    [93341] = { 43, 1800 }, [93394] = { 43,  360 }, [93594] = { 43,  360 },
    [96010] = { 41, 2450 }, [96018] = { 43, 3600 },
    -- Blackrock Depths quests & prerequisite chains
    [3701]  = { 54, 5450 }, [3702]  = { 54,  540 }, [3801]  = { 52,  510 },
    [3802]  = { 52, 5100 }, [3906]  = { 52, 5100 }, [3907]  = { 56, 7300 },
    [3981]  = { 52, 5100 }, [3982]  = { 54, 4100 }, [4001]  = { 54,  540 },
    [4002]  = { 54,  540 }, [4003]  = { 59, 8050 }, [4004]  = { 60, 9950 },
    [4022]  = { 54, 5450 }, [4023]  = { 54, 5450 }, [4024]  = { 58, 6200 },
    [4061]  = { 54, 5450 }, [4062]  = { 54, 1350 }, [4063]  = { 58, 6200 },
    [4081]  = { 52, 5100 }, [4082]  = { 54, 5450 }, [4121]  = { 58, 7750 },
    [4122]  = { 58, 6200 }, [4123]  = { 55, 5650 }, [4126]  = { 55, 5650 },
    [4132]  = { 58, 7750 }, [4134]  = { 55, 5650 }, [4136]  = { 53, 2650 },
    [4201]  = { 54, 5450 }, [4241]  = { 54, 5450 }, [4242]  = { 54, 5450 },
    [4262]  = { 52, 5100 }, [4263]  = { 56, 5800 }, [4264]  = { 58, 6200 },
    [4282]  = { 58, 6200 }, [4286]  = { 56, 5800 }, [4322]  = { 58, 7750 },
    [4341]  = { 59, 6400 }, [4342]  = { 59, 1600 }, [4361]  = { 59, 6400 },
    [4362]  = { 59, 8050 }, [4363]  = { 59, 9650 }, [7201]  = { 54, 5450 },
    [7848]  = { 60, 6600 },
    -- LBRS / UBRS
    [4701]  = { 59, 6400 }, [4729]  = { 59, 6400 }, [4742]  = { 60, 8300 },
    [4743]  = { 60, 9950 }, [4768]  = { 60, 8300 }, [4788]  = { 58, 7750 },
    [4862]  = { 59, 6400 }, [4903]  = { 60, 8300 }, [4974]  = { 60, 9950 },
    [4982]  = { 59, 6400 }, [5081]  = { 60, 8300 }, [5102]  = { 60, 9950 },
    [5124]  = { 60, 8300 }, [5127]  = { 60, 8300 }, [6502]  = { 60, 8300 },
    [6602]  = { 60, 9950 },
    -- Scholomance
    [5341]  = { 60, 6600 }, [5343]  = { 60, 6600 }, [5382]  = { 60, 6600 },
    [5384]  = { 60, 8300 }, [5385]  = { 57, 7550 }, [5466]  = { 60, 9950 },
    [5505]  = { 60, 9950 }, [5511]  = { 60, 9950 }, [5529]  = { 58, 6200 },
    [5533]  = { 55,  560 }, [5537]  = { 57, 4500 },
    -- Stratholme
    [5212]  = { 60, 6600 }, [5213]  = { 60, 6600 }, [5214]  = { 60, 8300 },
    [5225]  = { 58, 6200 }, [5242]  = { 58, 9300 }, [5243]  = { 60, 6600 },
    [5251]  = { 60, 8300 }, [5262]  = { 60, 8300 }, [5263]  = { 60, 8300 },
    [5282]  = { 60, 8300 },
    -- Dire Maul
    [5526]  = { 60, 8300 }, [7441]  = { 58, 7750 }, [7461]  = { 60, 9950 },
    [7462]  = { 60,  660 }, [7481]  = { 60, 8300 }, [7482]  = { 60, 8300 },
    [7488]  = { 57, 7550 }, [7489]  = { 57, 7550 }, [7498]  = { 60, 6600 },
    [7499]  = { 60, 6600 }, [7500]  = { 60, 6600 }, [7501]  = { 60, 6600 },
    [7502]  = { 60, 6600 }, [7503]  = { 60, 6600 }, [7504]  = { 60, 6600 },
    [7505]  = { 60, 6600 }, [7506]  = { 60, 6600 }, [7703]  = { 60, 8300 },
}

local function formatNum(n)
    n = math.floor((n or 0) + 0.5)
    local s = tostring(n)
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
    return out
end

local function scaleClassicXP(baseXP, questLevel, playerLevel)
    if not (baseXP and baseXP > 0) then return 0 end
    if playerLevel >= 60 then return 0 end
    local diff = playerLevel - (questLevel or playerLevel)
    local mult = 1.0
    if diff >= 10 then mult = 0.1
    elseif diff == 9 then mult = 0.2
    elseif diff == 8 then mult = 0.4
    elseif diff == 7 then mult = 0.6
    elseif diff == 6 then mult = 0.8 end
    if mult == 1.0 then return baseXP end
    return math.floor((baseXP * mult) / 5 + 0.5) * 5
end

local function isCompleted(id)
    if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
        local ok, yes = pcall(C_QuestLog.IsQuestFlaggedCompleted, id)
        if ok then return yes and true or false end
    end
    if IsQuestFlaggedCompleted then return IsQuestFlaggedCompleted(id) and true or false end
    return false
end

local function isInLog(id)
    if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then
        local ok, i = pcall(C_QuestLog.GetLogIndexForQuestID, id)
        return ok and i and i > 0
    end
    return GetQuestLogIndexByID and (GetQuestLogIndexByID(id) or 0) > 0
end

-- Returns (xpForCurrentLevel, baseXP) for a quest ID.
function D.QuestXP(id, playerLevel)
    local lvl = playerLevel or (UnitLevel and UnitLevel("player")) or 60
    local entry = QUEST_XP[id]
    local base = entry and entry[2] or nil
    if lvl >= 60 then return 0, base end
    if GetQuestLogRewardXP and isInLog(id) then
        local ok, live = pcall(GetQuestLogRewardXP, id)
        if ok and type(live) == "number" and live > 0 then
            return live, base or live
        end
    end
    if entry then
        return scaleClassicXP(entry[2], entry[1], lvl), entry[2]
    end
    return nil, nil
end

local function formatXPText(xp, withPct)
    if not (xp and xp > 0) then return nil end
    local txt = formatNum(xp) .. " XP"
    if withPct and UnitXPMax then
        local ok, mx = pcall(UnitXPMax, "player")
        if ok and type(mx) == "number" and mx > 0 then
            local pct = (xp / mx) * 100
            txt = string.format("%s (%.1f%% of lvl)", txt, pct)
        end
    end
    return txt
end

local function questObjectives(id)
    if not (C_QuestLog and C_QuestLog.GetQuestObjectives) then return nil, false end
    local ok, list = pcall(C_QuestLog.GetQuestObjectives, id)
    if not ok or type(list) ~= "table" then return nil, false end
    local parts = {}
    local allDone = #list > 0
    for _, o in ipairs(list) do
        if o.text and o.text ~= "" then
            local formatted = FP.FormatObjective and FP.FormatObjective(o)
            parts[#parts + 1] = formatted or ((o.finished and "|cff33f29e" or "|cffdce3ee") .. o.text .. "|r")
        end
        if not o.finished then allDone = false end
    end
    return (#parts > 0 and table.concat(parts, "\n") or nil), allDone
end

local function isReadyToTurnIn(id, allObjDone)
    if C_QuestLog and C_QuestLog.IsComplete then
        local ok, yes = pcall(C_QuestLog.IsComplete, id)
        if ok and yes then return true end
    end
    if IsQuestComplete then
        local ok, yes = pcall(IsQuestComplete, id)
        if ok and yes then return true end
    end
    return allObjDone and true or false
end

local function formatPickup(q, includeCoords)
    if not q.where then return nil end
    local npc = q.where[4]
    local ztxt = formatZone(q.where, includeCoords)
    if npc and npc ~= "" then
        return "|cff7c8594Start:|r |cffc8d0dc" .. npc .. "|r · " .. ztxt
    end
    return "|cff7c8594Start:|r " .. ztxt
end

local function formatTurnIn(q, includeCoords)
    local dest = q.turnin or q.where
    if not dest then return nil end
    local npc = dest[4]
    local ztxt = formatZone(dest, includeCoords)
    if q.turnin then
        return "|cff7c8594Turn in:|r " .. (npc and ("|cffc8d0dc" .. npc .. "|r · ") or "") .. ztxt
    end
    return "|cff7c8594Return to|r " .. (npc and ("|cffc8d0dc" .. npc .. "|r · ") or "quest giver · ") .. ztxt
end

-- The first quest in q.pre (or q.preAny, when none is done) that still has to be finished.
local function missingPrereq(q)
    for _, id in ipairs(q.pre or {}) do
        if not isCompleted(id) then return id end
    end
    if q.preAny then
        for _, id in ipairs(q.preAny) do if isCompleted(id) then return nil end end
        return q.preAny[1]
    end
    return nil
end

local function prereqsMet(q)
    if q.preAny then
        local anyOk = false
        for _, pid in ipairs(q.preAny) do
            if isCompleted(pid) then anyOk = true; break end
        end
        if not anyOk then return false end
    end
    if not q.pre then return true end
    for _, pid in ipairs(q.pre) do
        if not isCompleted(pid) then return false end
    end
    return true
end

local STATE_ORDER = { ready = 1, active = 2, prereq = 3, inside = 4, level = 5, other = 6, done = 7 }

local function buildPrereqRows(parent, level)
    if not (parent.preSteps and #parent.preSteps > 0) then return nil end
    -- If the parent quest is already done, in log, other faction/class, or prereqs met, hide prereq steps.
    if parent.state == "done" or parent.state == "active" or parent.state == "other" or prereqsMet(parent) then return nil end
    -- Auto-skip optional earlier breadcrumbs if a later step in the chain is already completed or in log!
    local total = #parent.preSteps
    local skipBefore = 0
    for idx = total, 1, -1 do
        local ps = parent.preSteps[idx]
        if isCompleted(ps.id) or isInLog(ps.id) then
            skipBefore = idx
            break
        end
    end
    local steps, blocked = {}, false
    for idx, ps in ipairs(parent.preSteps) do
        local done = isCompleted(ps.id) or (idx < skipBefore)
        if not done then
            local e = setmetatable({}, { __index = ps })
            e.isPrereqStep = true
            e.stepNum = idx
            e.stepTotal = total
            e.parentTitle = parent.title
            e.faction = parent.faction
            e.class = parent.class
            e.forever = parent.forever
            if isInLog(ps.id) then
                e.state = "active"
                local prog, allDone = questObjectives(ps.id)
                e.progress = prog
                e.complete = isReadyToTurnIn(ps.id, allDone)
                blocked = true
            elseif level < (ps.level or 1) then
                e.state = "level"
                blocked = true
            elseif blocked or missingPrereq(ps) then
                e.state = "later"
                blocked = true
            elseif ps.inside then
                e.state = "inside"
                blocked = true
            else
                e.state = "ready"
                blocked = true
            end
            steps[#steps + 1] = e
        end
    end
    return #steps > 0 and steps or nil
end

-- Part numbers ("2/5") for chains whose quests all share one title, such as Unending Torment.
-- Worked out once per dungeon: the data doesn't change while you play.
local function chainParts(dungeon)
    if dungeon.chainParts then return dungeon.chainParts end
    local node = {}
    for _, q in ipairs(dungeon.quests or {}) do node[q.id] = q end
    for _, q in ipairs(dungeon.quests or {}) do
        local prev
        for _, st in ipairs(q.preSteps or {}) do
            node[st.id] = node[st.id] or { title = st.title, pre = st.pre or (prev and { prev }) or nil }
            prev = st.id
        end
    end
    local place, longest = {}, {}
    for id, q in pairs(node) do
        local n, root, seen = 1, id, { [id] = true }
        while true do
            local before
            for _, pid in ipairs(node[root].pre or {}) do
                if node[pid] and node[pid].title == q.title and not seen[pid] then before = pid; break end
            end
            if not before then break end
            n, root, seen[before] = n + 1, before, true
        end
        place[id] = { n = n, root = root }
        longest[root] = math.max(longest[root] or 1, n)
    end
    local parts = {}
    for id, p in pairs(place) do
        if longest[p.root] > 1 then parts[id] = p.n .. "/" .. longest[p.root] end
    end
    dungeon.chainParts = parts
    return parts
end

local function titleWithPart(e)
    return e.part and string.format("%s (%s)", e.title, e.part) or e.title
end

-- What to do first for a locked quest: the earliest unfinished quest in front of it.
-- Second result: that quest's ID when EZGG knows nothing else about it.
local function firstBlocker(e, byID)
    local seen, cur = {}, e
    while cur and not seen[cur] do
        seen[cur] = true
        local step = cur.prereqRows and cur.prereqRows[1]
        if step and step.state ~= "later" then return step end
        local id = missingPrereq(step or cur)
        if not id then return nil end
        if not byID[id] then return nil, id end
        if byID[id].state ~= "prereq" then return byID[id] end
        cur = byID[id]
    end
    return nil
end

-- Puts each locked quest right after the quest it waits on, so a chain reads top to bottom.
local function inChainOrder(list, byID)
    local kids, roots, out = {}, {}, {}
    for _, e in ipairs(list) do
        local before
        if e.state == "prereq" then
            local step = e.prereqRows and e.prereqRows[1]
            before = byID[missingPrereq(step or e) or 0]
        end
        if before and before ~= e then
            kids[before] = kids[before] or {}
            table.insert(kids[before], e)
        else
            roots[#roots + 1] = e
        end
    end
    local function add(e)
        out[#out + 1] = e
        for _, k in ipairs(kids[e] or {}) do add(k) end
    end
    for _, e in ipairs(roots) do add(e) end
    return #out == #list and out or list -- quests that wait on each other: keep the plain order
end

-- Returns enriched quest entries for a dungeon, filtered to the player's faction
-- and class unless includeOtherFaction is true. Uncompleted prerequisite steps
-- are attached directly beneath their parent quest (auto-hiding each step once completed).
function D.Quests(dungeon, includeOtherFaction, hideDone)
    local faction = (UnitFactionGroup and UnitFactionGroup("player")) or "Horde"
    local _, playerClass = nil, nil
    if UnitClass then _, playerClass = UnitClass("player") end
    local level = (UnitLevel and UnitLevel("player")) or 60
    local parents, byID = {}, {}
    local parts = chainParts(dungeon)
    for _, q in ipairs(dungeon.quests or {}) do
        local forFaction = (q.faction == "Shared" or q.faction == faction)
        local forClass = (not q.class) or (not playerClass) or (q.class == playerClass)
        local forMe = forFaction and forClass
        if forMe or includeOtherFaction then
            local e = setmetatable({}, { __index = q })
            e.forMe = forMe
            e.part = parts[q.id]
            if not forMe then
                e.state = "other"
            elseif isCompleted(q.id) then
                e.state = "done"
            elseif isInLog(q.id) then
                e.state = "active"
                local prog, allDone = questObjectives(q.id)
                e.progress = prog
                e.complete = isReadyToTurnIn(q.id, allDone)
            elseif level < (q.level or 1) then
                e.state = "level"
            elseif not prereqsMet(q) then
                e.state = "prereq"
            elseif q.inside then
                e.state = "inside"
            else
                e.state = "ready"
            end
            if not (hideDone and e.state == "done") then
                e.prereqRows = buildPrereqRows(e, level)
                for _, step in ipairs(e.prereqRows or {}) do step.part = parts[step.id] end
                parents[#parents + 1] = e
                byID[e.id] = e
            end
        end
    end
    table.sort(parents, function(a, b)
        local oa, ob = STATE_ORDER[a.state] or 9, STATE_ORDER[b.state] or 9
        if oa ~= ob then return oa < ob end
        local za = a.where and zonePlainName(a.where[1]) or ""
        local zb = b.where and zonePlainName(b.where[1]) or ""
        if za ~= zb then return za < zb end
        if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
        if (a.title or "") ~= (b.title or "") then return (a.title or "") < (b.title or "") end
        return a.id < b.id
    end)
    for _, e in ipairs(parents) do
        if e.state == "prereq" then e.blocker, e.blockerID = firstBlocker(e, byID) end
    end
    return inChainOrder(parents, byID)
end

-- Why a quest is locked: what to finish first, and where that one starts.
local function lockedText(e)
    local b = e.blocker
    if not b then
        local id = e.blockerID
        local title = id and C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(id)
        return id and ("Locked until you finish " .. (title or ("quest #" .. id))) or "Locked: another quest comes first"
    end
    local text = "Locked until you finish " .. titleWithPart(b)
    local who, area = b.where and b.where[4], b.where and b.where[5]
    if b.state == "active" then
        return text .. " · in your log"
    elseif b.state == "level" then
        return text .. string.format(" · needs level %d", b.level or 1)
    elseif b.state == "inside" then
        local other = area and area ~= "Inside dungeon" and area:match("^Inside (.+)$")
        return text .. " · inside " .. (other or "the dungeon") .. (who and (" · " .. who) or "")
    elseif b.state == "ready" and who then
        return text .. " · get it from " .. who
    end
    return text
end

-- A long chain shows only its next few steps, so it doesn't bury the other quests.
local LONG_CHAIN, LONG_CHAIN_SHOWN = 8, 3
local function shownSteps(e)
    local n = e.prereqRows and #e.prereqRows or 0
    return n > LONG_CHAIN and LONG_CHAIN_SHOWN or n, n
end

-- Flattened display list: each parent quest followed immediately by any remaining prereq steps.
function D.DisplayRows(dungeon, includeOtherFaction, hideDone)
    local out = {}
    for _, p in ipairs(D.Quests(dungeon, includeOtherFaction, hideDone)) do
        out[#out + 1] = p
        for i = 1, (shownSteps(p)) do out[#out + 1] = p.prereqRows[i] end
    end
    return out
end

-- list: an already-built D.Quests(dungeon, false) result, so D.Summary doesn't build it twice
-- (done parents never have prereq rows and aren't "ready", so hideDone changes nothing here).
local function collectReadyPickups(dungeon, list)
    local out, seen = {}, {}
    local function consider(e)
        if e.state == "ready" and e.where and e.where[2] and e.where[3] and not seen[e.id] then
            seen[e.id] = true
            out[#out + 1] = e
        end
    end
    if list then
        for _, p in ipairs(list) do
            consider(p)
            for _, sub in ipairs(p.prereqRows or {}) do consider(sub) end
        end
    else
        for _, e in ipairs(D.DisplayRows(dungeon, false, true)) do consider(e) end
    end
    return out
end

function D.Summary(dungeon)
    local list = D.Quests(dungeon, false)
    local mainIDs = {}
    for _, e in ipairs(list) do mainIDs[e.id] = true end
    local total, done, active, ready, inside, insideTotal, prereq, prereqToGet = 0, 0, 0, 0, 0, 0, 0, 0
    local xpActive, xpLeft = 0, 0
    local seenPreID = {}
    for _, e in ipairs(list) do
        total = total + 1
        local qxp = D.QuestXP(e.id) or 0
        if e.state == "done" then done = done + 1
        elseif e.state == "active" then
            active = active + 1
            xpActive = xpActive + qxp
            xpLeft = xpLeft + qxp
        elseif e.state == "ready" then
            ready = ready + 1
            xpLeft = xpLeft + qxp
        elseif e.state == "inside" then
            inside = inside + 1
            insideTotal = insideTotal + 1
            xpLeft = xpLeft + qxp
        elseif e.state == "prereq" then
            prereq = prereq + 1
            xpLeft = xpLeft + qxp
            if e.inside then insideTotal = insideTotal + 1 end
            local step = e.prereqRows and e.prereqRows[1]
            if step and step.state == "ready" and not mainIDs[step.id] and not seenPreID[step.id] then
                seenPreID[step.id] = true
                prereqToGet = prereqToGet + 1
            end
        end
    end
    local readyPickups = collectReadyPickups(dungeon, list)
    return {
        total = total, done = done, active = active, ready = ready,
        inside = inside, insideTotal = insideTotal, prereq = prereq, prereqToGet = prereqToGet,
        xpActive = xpActive, xpLeft = xpLeft,
        readyArrows = #readyPickups, list = list,
    }
end

---------------------------------------------------------------------------
-- Waypoints (TomTom -> WoW map pin -> chat coordinates)
---------------------------------------------------------------------------
local function uiMapFor(zone)
    if not zone then return nil end
    if type(zone[2]) == "number" then return zone[2] end
    if FP.Merchant and FP.Merchant.MapForArea then
        local ok, map = pcall(FP.Merchant.MapForArea, zone[1])
        if ok and map then return map end
    end
    local z = FP.ZONES and zone[1] and FP.ZONES[zone[1]]
    return z and z[1] or nil
end

function D.Waypoint(where, title, quiet, multi)
    if not where then return false end
    local zone, x, y, npc = where[1], where[2], where[3], where[4]
    local zname = zonePlainName(zone)
    if not (x and y) then
        if not quiet then FP:Print(string.format("%s: %s (%s).", title or "Quest", npc or "inside dungeon", zname)) end
        return false
    end
    local label = string.format("%s — %s", title or "Quest", npc or zname)
    local map = uiMapFor(zone)
    if map and FP.Waypoint and FP.Waypoint.Add then
        if FP.Waypoint.Add(map, x, y, { title = label, quiet = quiet, multi = multi }) then
            return true
        end
    end
    if map and TomTom and TomTom.AddWaypoint then
        local ok = pcall(TomTom.AddWaypoint, TomTom, map, x / 100, y / 100, { title = label, persistent = false, minimap = true, world = true })
        if ok then
            if not quiet then FP:Print(string.format("TomTom arrow set: %s (%s %.1f, %.1f).", label, zname, x, y)) end
            return true
        end
    end
    if map and C_Map and C_Map.SetUserWaypoint and UiMapPoint then
        pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(map, x / 100, y / 100))
        if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
            pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
        end
        if not quiet then FP:Print(string.format("Map pin set: %s (%s %.1f, %.1f).", label, zname, x, y)) end
        return true
    end
    if not quiet then FP:Print(string.format("%s: %s, %s %.1f, %.1f.", title or "Quest", npc or "", zname, x, y)) end
    return true
end

function D.WaypointAllReady(dungeon)
    local pickups = collectReadyPickups(dungeon)
    if #pickups > 0 and FP.Waypoint and FP.Waypoint.ClearAll and not (FP.Waypoint.ShouldUseTomTom and FP.Waypoint.ShouldUseTomTom()) then
        FP.Waypoint.ClearAll(true)
    end
    local count, preCount = 0, 0
    for _, e in ipairs(pickups) do
        local label = e.isPrereqStep
            and string.format("Pre %d/%d: %s", e.stepNum, e.stepTotal, e.title)
            or e.title
        if D.Waypoint(e.where, label, true, true) then
            count = count + 1
            if e.isPrereqStep then preCount = preCount + 1 end
        end
    end
    if count == 0 then
        FP:Print(dungeon.name .. ": no outside pickups or prereq steps left to grab!")
    else
        local preNote = preCount > 0 and string.format(" (including %d prereq %s)", preCount, preCount == 1 and "step" or "steps") or ""
        local kind = (FP.Waypoint and not (FP.Waypoint.ShouldUseTomTom and FP.Waypoint.ShouldUseTomTom())) and "EZGG arrows"
            or ((TomTom and TomTom.AddWaypoint) and "TomTom arrows" or "waypoints")
        FP:Print(string.format("%s: set %d pickup %s%s.", dungeon.name, count, kind, preNote))
    end
    return count
end

---------------------------------------------------------------------------
-- Tracker lines (shown on the HUD Goal Tracker when pinned)
---------------------------------------------------------------------------
function D.SetTracked(key, on)
    FP.db.dungeons = FP.db.dungeons or {}
    FP.db.dungeons[key] = on and true or nil
    if FP.Goals then FP.Goals.Update() end
    D.Update()
end

local function trackerTipBody(dg, q)
    local parts = {}
    if q.isPrereqStep and q.parentTitle then
        parts[#parts + 1] = string.format("|cffb894ffOutside chain step (%d/%d) — unlocks:|r |cffffffff%s|r", q.stepNum or 1, q.stepTotal or 1, q.parentTitle)
    end
    if q.where then
        local npc = q.where[4]
        local ztxt = formatZone(q.where, true)
        parts[#parts + 1] = "Pickup: " .. (npc and ("|cffe6ebf2" .. npc .. "|r · ") or "") .. ztxt
    end
    local ti = formatTurnIn(q, true)
    if ti then parts[#parts + 1] = ti end
    local qxp = D.QuestXP(q.id)
    local xpStr = formatXPText(qxp, true)
    if xpStr then parts[#parts + 1] = "|cffb48effXP:|r " .. xpStr end
    if q.prep then parts[#parts + 1] = "|cffffd240Prep:|r " .. q.prep end
    if q.todo then parts[#parts + 1] = q.todo end
    local nav = (q.state == "active" and q.turnin) or q.where
    if nav and nav[2] and nav[3] then
        local targetWord = (q.state == "active") and "turn-in arrow" or "pickup arrow"
        local right = q.state == "active" and "share or open guide" or ("open " .. dg.name .. " quests")
        parts[#parts + 1] = "|cff8a909eLeft-click: set " .. targetWord .. "  ·  Right-click: " .. right .. ".|r"
    elseif q.state == "active" then
        parts[#parts + 1] = "|cff8a909eLeft-click: dungeon quests  ·  Right-click: share and more.|r"
    else
        parts[#parts + 1] = "|cff8a909eClick: open " .. dg.name .. " quests.|r"
    end
    return table.concat(parts, "\n")
end

local function bagItemCount(id)
    if not id then return 0 end
    if C_Item and C_Item.GetItemCount then
        local ok, n = pcall(C_Item.GetItemCount, id, false, false, false)
        if ok and n then return n end
    end
    if GetItemCount then return GetItemCount(id, false) or 0 end
    return 0
end

local function usableItemForQuest(q)
    if not (q and q.id) then return nil end
    -- 1. Automatic lookup via WoW's quest log special item API (works for any quest).
    local logIdx
    if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then
        local ok, idx = pcall(C_QuestLog.GetLogIndexForQuestID, q.id)
        if ok then logIdx = idx end
    elseif GetQuestLogIndexByID then
        logIdx = GetQuestLogIndexByID(q.id)
    end
    if logIdx and logIdx > 0 and GetQuestLogSpecialItemInfo then
        local ok, link = pcall(GetQuestLogSpecialItemInfo, logIdx)
        if ok and type(link) == "string" then
            local itemID = tonumber(link:match("item:(%d+)"))
            if itemID and bagItemCount(itemID) > 0 then return itemID end
        end
    end
    -- 2. Explicit fallback list for Classic/Forever dungeon quests without SpecialItemInfo.
    if q.useItems then
        for _, itemID in ipairs(q.useItems) do
            if bagItemCount(itemID) > 0 then return itemID end
        end
    end
    return nil
end

local function dungeonQuestBadge(q, isDungeon)
    local lvl = (q.id and QUEST_XP[q.id] and QUEST_XP[q.id][1]) or q.min
    if not (lvl and lvl > 0) then
        return isDungeon and "|cff6bb0ff[D]|r " or ""
    end
    local col = "|cffffd200"
    if GetQuestDifficultyColor then
        local ok, c = pcall(GetQuestDifficultyColor, lvl)
        if ok and c and c.r then
            col = string.format("|cff%02x%02x%02x",
                math.floor(c.r * 255 + 0.5),
                math.floor(c.g * 255 + 0.5),
                math.floor(c.b * 255 + 0.5))
        end
    end
    return string.format("%s[%d%s]|r ", col, lvl, isDungeon and "D" or "")
end

-- Some dungeon records only name the prerequisite by ID.
local function unlockHint(e)
    if e.blocker then return "After " .. titleWithPart(e.blocker) end
    if e.blockerID then
        local title = C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(e.blockerID)
        return "After " .. (title or ("quest #" .. e.blockerID))
    end
    return "Complete a prerequisite first"
end

function D.TrackerLines()
    local out, keys, meta = {}, {}, {}
    FP.db.dungeons = FP.db.dungeons or {}
    for _, dg in ipairs(D.LIST) do
        if FP.db.dungeons[dg.key] then
            local s = D.Summary(dg)
            local hdrIdx = #out + 1
            keys[hdrIdx] = dg.key
            local dgKey, dgName = dg.key, dg.name:gsub(" %(.+%)$", "")
            local hdrTip = "Click to open the " .. dgName .. " quest prep list."
            if (s.xpLeft or 0) > 0 then
                local xpLines = {}
                if (s.xpActive or 0) > 0 then
                    xpLines[#xpLines + 1] = "XP in log: |cffb48eff" .. formatXPText(s.xpActive, true) .. "|r"
                end
                xpLines[#xpLines + 1] = "Remaining dungeon quest XP: |cffb48eff" .. formatXPText(s.xpLeft, true) .. "|r"
                hdrTip = table.concat(xpLines, "\n") .. "\n" .. hdrTip
            end
            meta[hdrIdx] = {
                section = true,
                progCur = s.done,
                progMax = s.total,
                click = function() D.Show(dgKey) end,
                tip = dgName .. " dungeon quests",
                tipBody = hdrTip,
            }
            local dgIcon = (FP.Theme and FP.Theme.IconTag and FP.Theme.ICON)
                and (FP.Theme.IconTag(FP.Theme.ICON.DUNGEON, 12) .. " ") or ""
            local pipGet  = (FP.Theme and FP.Theme.IconTag and FP.Theme.ICON) and (FP.Theme.IconTag(FP.Theme.ICON.QUEST_GET, 12) .. " ") or ""
            local pipLog  = (FP.Theme and FP.Theme.IconTag and FP.Theme.ICON) and (FP.Theme.IconTag(FP.Theme.ICON.QUEST_LOG, 12) .. " ") or ""
            local pipTurn = (FP.Theme and FP.Theme.IconTag and FP.Theme.ICON) and (FP.Theme.IconTag(FP.Theme.ICON.QUEST_TURN, 12) .. " ") or ""
            local acHex = (FP.Theme and FP.Theme.AccentHex and FP.Theme.AccentHex()) or "|cff33f29e"
            if s.done == s.total then
                out[hdrIdx] = dgIcon .. string.format("%s%s quests: all done|r", acHex, dgName)
            else
                -- Only main quests count toward the total. Chain steps appear beneath their locked quest.
                local locked = s.total - s.done - s.active - s.ready - s.inside
                local parts = { string.format("%s%d/%d done|r", acHex, s.done, s.total) }
                if s.active > 0 then
                    parts[#parts + 1] = string.format("|cffffd240%d in log|r", s.active)
                end
                if s.ready > 0 then
                    parts[#parts + 1] = string.format("%d to get", s.ready)
                end
                if s.inside > 0 then
                    parts[#parts + 1] = string.format("|cff6bb0ff%d inside|r", s.inside)
                end
                if locked > 0 then
                    parts[#parts + 1] = string.format("|cffb894ff%d locked|r", locked)
                end
                out[hdrIdx] = dgIcon .. acHex .. dgName .. "|r"
                meta[hdrIdx].sub = table.concat(parts, " · ")
                local shownMainID = {}
                for _, e in ipairs(s.list) do
                    if e.state == "ready" or e.state == "active" then
                        shownMainID[e.id] = true
                    end
                end
                for _, e in ipairs(s.list) do
                    local qref, lineText, subText, rail
                    local badge = dungeonQuestBadge(e, true)
                    if e.state == "ready" then
                        lineText = pipGet .. badge .. "|cffff9f43Get:|r " .. e.title
                        subText = formatPickup(e, false)
                        rail = "ready"
                        qref = e
                    elseif e.state == "active" then
                        local ti = formatTurnIn(e, false)
                        local inDungeonTurnIn = e.turnin and e.turnin[2] == nil
                        -- Zero-objective "find/interact inside dungeon" quests (e.g. Into the Depths,
                        -- Secret of the Circle) report IsComplete()==true in WoW immediately on pickup;
                        -- keep them as active dungeon objectives rather than misleading "Turn in" outside.
                        if inDungeonTurnIn and not e.progress then
                            lineText = pipLog .. badge .. "|cffffd200" .. e.title .. "|r"
                            local obj = e.objShort and ("|cffdce3ee" .. e.objShort .. "|r") or nil
                            subText = obj or ti
                            rail = "active"
                        elseif e.complete then
                            lineText = pipTurn .. badge .. "|cff33f29e" .. e.title .. "|r"
                            subText = ti or "|cff33f29eReady to turn in|r"
                            rail = "done"
                        else
                            lineText = pipLog .. badge .. "|cffffd200" .. e.title .. "|r"
                            local obj = e.progress or (e.objShort and ("|cffdce3ee" .. e.objShort .. "|r")) or nil
                            if obj and ti then
                                subText = obj .. "\n" .. ti
                            else
                                subText = obj or ti
                            end
                            rail = "active"
                        end
                        qref = e
                    elseif e.state == "inside" then
                        lineText = badge .. "|cff6bb0ffInside:|r " .. e.title
                        local npc = e.where and e.where[4]
                        local area = e.where and e.where[5]
                        local ti = e.turnin and formatTurnIn(e, false) or nil
                        subText = "|cff8a909e" .. (npc or "Inside dungeon") .. (area and (" · " .. area) or "") .. "|r"
                        if ti then subText = subText .. "\n" .. ti end
                        rail = "inside"
                        qref = e
                    elseif e.state == "prereq" then
                        local step = e.prereqRows and e.prereqRows[1]
                        if step and step.state ~= "later" and not shownMainID[step.id] then
                            shownMainID[step.id] = true
                            local action, detail, icon = "Get", formatPickup(step, false), pipGet
                            if step.state == "active" then
                                action = step.complete and "Turn in" or "In log"
                                local stepTi = formatTurnIn(step, false)
                                if step.complete then
                                    detail = stepTi
                                elseif step.progress and stepTi then
                                    detail = step.progress .. "\n" .. stepTi
                                else
                                    detail = step.progress or stepTi
                                end
                                icon = step.complete and pipTurn or pipLog
                            elseif step.state == "level" then
                                action, icon = "Level " .. step.level, ""
                            elseif step.state == "inside" then
                                action, icon = "Inside:", ""
                            end
                            lineText = badge .. "|cffb894ffLocked:|r " .. e.title
                            subText = string.format("%s|cffb894ffChain %d/%d|r · %s %s", icon, step.stepNum, step.stepTotal, action, step.title)
                            if detail then subText = subText .. "\n" .. detail end
                            rail = "prereq"
                            qref = step
                        else
                            lineText = badge .. "|cffb894ffLocked:|r " .. e.title
                            local hint = unlockHint(e)
                            subText = (e.inside and "|cff6bb0ffInside|r · " or "") .. "|cffc4c9d2" .. hint .. "|r"
                            rail = "prereq"
                            qref = e
                        end
                    elseif e.state == "level" then
                        lineText = badge .. "|cffb894ffLevel " .. e.level .. ":|r " .. e.title
                        rail, qref = "prereq", e
                    end
                    if lineText and qref then
                        if qref.attuneTag then
                            lineText = lineText .. " |cffb18ce0[" .. qref.attuneTag .. "]|r"
                        end
                        local qxp = D.QuestXP(e.id)
                        local sfx = (qxp and qxp > 0) and ((FP.ShortXP and FP.ShortXP(qxp))
                            or (qxp >= 1000 and string.format("%.1fk", math.floor(qxp / 100 + 0.5) / 10) or tostring(qxp)))
                        if sfx then
                            lineText = lineText .. " |cffb48eff" .. sfx .. " XP|r"
                        end
                        local idx = #out + 1
                        out[idx] = lineText
                        local useItem = (qref.state == "active") and usableItemForQuest(qref) or nil
                        local navDest = (qref.state == "active" and qref.turnin) or qref.where
                        meta[idx] = {
                            indent = 8,
                            rail = rail,
                            sub = subText,
                            questID = qref.id,
                            useItem = useItem,
                            click = function()
                                if qref.state ~= "prereq" and qref.state ~= "level" and navDest and navDest[2] and navDest[3] then
                                    D.Waypoint(navDest, qref.title, false)
                                else
                                    D.Show(dgKey)
                                end
                            end,
                            rightClick = function() D.Show(dgKey) end,
                            tip = qref.isPrereqStep
                                and string.format("Step %d/%d: %s", qref.stepNum, qref.stepTotal, qref.title)
                                or qref.title,
                            tipBody = trackerTipBody(dg, qref),
                        }
                    end
                end
            end
        end
    end
    return out, keys, meta
end

-- Returns { main = { [qid] = dgName }, prereq = { [qid] = dgName } } for currently tracked dungeons.
-- Main quests already shown in a tracked dungeon section are de-duped from Zone Quests,
-- while open-world prereq quests still appear in their zone with a "[Dungeon pre]" tag.
function D.TrackedQuestRoles()
    local main, prereq = {}, {}
    if not (FP.db and FP.db.dungeons) then return main, prereq end
    for _, dg in ipairs(D.LIST) do
        if FP.db.dungeons[dg.key] then
            for _, q in ipairs(dg.quests or {}) do
                if q.id then main[q.id] = dg.name end
                local pre = q.preSteps or q.prereqs
                if pre then
                    for _, step in ipairs(pre) do
                        if step.id and not main[step.id] then
                            prereq[step.id] = dg.name
                        end
                    end
                end
            end
        end
    end
    return main, prereq
end

-- Full lookup across all dungeons (even unpinned ones), so the quest tracker can keep
-- copies of related dungeon quests & prerequisites under their dungeon section and resolve
-- their start/turn-in locations without external addons.
local allRolesCache, allRolesListCount
local function getAllRolesCache()
    local n = #(D.LIST or {})
    if allRolesCache and allRolesListCount == n then return allRolesCache end
    local main, prereq, byID = {}, {}, {}
    local function addRole(tbl, qid, entry)
        local list = tbl[qid]
        if not list then list = {}; tbl[qid] = list end
        for _, cur in ipairs(list) do if cur.key == entry.key then return end end
        list[#list + 1] = entry
    end
    for _, dg in ipairs(D.LIST or {}) do
        for _, q in ipairs(dg.quests or {}) do
            if q.id then
                addRole(main, q.id, { key = dg.key, name = dg.name, quest = q })
                if not byID[q.id] then byID[q.id] = q end
            end
            local pre = q.preSteps or q.prereqs
            if pre then
                for _, step in ipairs(pre) do
                    if step.id then
                        addRole(prereq, step.id, { key = dg.key, name = dg.name, quest = step })
                        if not byID[step.id] then byID[step.id] = step end
                    end
                end
            end
        end
    end
    allRolesCache = { main = main, prereq = prereq, byID = byID }
    allRolesListCount = n
    return allRolesCache
end

function D.AllQuestRoles()
    local c = getAllRolesCache()
    return c.main, c.prereq
end

function D.QuestTurnIn(qid)
    local q = qid and getAllRolesCache().byID[qid]
    if not q then return nil end
    local dest = q.turnin or q.where
    if not (dest and dest[1] and dest[2] and dest[3]) then return nil end
    local map = uiMapFor(dest[1])
    if not map then return nil end
    return { map = map, x = dest[2], y = dest[3], name = dest[4], zone = zonePlainName(dest[1]) }
end

---------------------------------------------------------------------------
-- Window (/ezgg dungeons, /ezgg mara)
---------------------------------------------------------------------------
local WIDTH, ROW_H = 700, 40
local SIDE_W = 204
local WIN_W  = SIDE_W + WIDTH + 22 -- 926px total: 204px scrollable sidebar + 700px detail pane
local RIGHT_X = SIDE_W + 22
local win, scroll, content, summaryText, skillBar, trackBox, hideDoneBox, otherBox, arrowsBtn, entranceBtn, t05ChainBtn, shareBtn
local sideScroll, sideBody, sideFilterBtns = nil, nil, {}
local sideFilter = "all" -- "all" | "classic" | "forever"
local tabs, sideRows, rows = {}, {}, {}
local selectedKey = nil
local showOtherFaction = false

local function dungeonFactionTag(dg)
    local hasH, hasA, hasS = false, false, false
    for _, q in ipairs(dg.quests or {}) do
        if q.faction == "Shared" then hasS = true
        elseif q.faction == "Horde" then hasH = true
        elseif q.faction == "Alliance" then hasA = true end
    end
    if not hasS and hasH and not hasA then return "Horde" end
    if not hasS and hasA and not hasH then return "Alliance" end
    return nil
end

local function defaultDungeonKey()
    local lvl = (UnitLevel and UnitLevel("player")) or 60
    local fac = (UnitFactionGroup and UnitFactionGroup("player")) or "Horde"
    -- Pick the dungeon whose level bracket best fits the player's current level & faction
    local bestKey, bestScore = "maraudon", 9999
    for _, dg in ipairs(D.LIST) do
        local onlyFac = dungeonFactionTag(dg)
        if not onlyFac or onlyFac == fac then
            local a, b = tostring(dg.levels or "50-60"):match("(%d+)%D+(%d+)")
            local lo, hi = tonumber(a) or 50, tonumber(b) or 60
            local mid = (lo + hi) * 0.5
            local dist = (lvl >= lo and lvl <= hi) and (math.abs(lvl - mid) * 0.25) or (math.abs(lvl - mid) + 10)
            if dg.forever then dist = dist + 0.5 end -- slightly prefer classic bracket tie-break
            if dist < bestScore then
                bestScore = dist
                bestKey = dg.key
            end
        end
    end
    return bestKey
end
D.DefaultDungeonKey = defaultDungeonKey

local STATE_BADGE = {
    ready  = { "|cffffffffGet now|r",  1.00 },
    active = { "|cffffd200In log|r",   1.00 },
    prereq = { "|cffb894ffPrereq|r",   0.94 },
    inside = { "|cff6bb0ffInside|r",   0.92 },
    later  = { "|cff7a8290Then|r",     0.72 },
    level  = { "|cffff8040Lvl %d|r",   0.78 },
    other  = { "|cff7a8290Other|r",    0.65 },
    done   = { "|cff33f29eDone|r",     0.42 },
}

local FACTION_TAG = {
    Shared   = "|cff4de6c8[Shared]|r",
    Horde    = "|cffff6b6b[Horde]|r",
    Alliance = "|cff6ba8ff[Alliance]|r",
}

local CLASS_TAG = {
    HUNTER  = "|cffabd473[Hunter]|r",
    WARRIOR = "|cffc79c6e[Warrior]|r",
    ROGUE   = "|cfffff569[Rogue]|r",
    MAGE    = "|cff69ccf0[Mage]|r",
    PRIEST  = "|cffffffff[Priest]|r",
    WARLOCK = "|cff9482c9[Warlock]|r",
    DRUID   = "|cffff7d0a[Druid]|r",
    SHAMAN  = "|cff0070de[Shaman]|r",
    PALADIN = "|cfff58cba[Paladin]|r",
}

local function currentDungeon()
    if not selectedKey then selectedKey = defaultDungeonKey() end
    for _, dg in ipairs(D.LIST) do
        if dg.key == selectedKey then return dg end
    end
    return D.LIST[1]
end

local function questTooltip(row)
    local e = row.quest
    if not e then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    if e.isAttHeader and e.att then
        GameTooltip:AddLine(e.att.name .. " Attunement", 0.2, 0.95, 0.62)
        GameTooltip:AddLine(string.format("%d/%d steps done", e.done or 0, e.total or 0), 0.78, 0.82, 0.88)
        if e.att.reward then GameTooltip:AddLine("Reward: " .. e.att.reward, 0.95, 0.85, 0.40, true) end
        GameTooltip:AddLine(FP.Theme.FormatHint("Click row: expand/collapse  ·  Track button: show on HUD tracker."), 1, 1, 1, true)
        GameTooltip:Show()
        return
    end
    if e.isSetHeader and e.set then
        GameTooltip:AddLine(e.set.name, 0.2, 0.95, 0.62)
        GameTooltip:AddLine(string.format("%s  ·  %d/%d owned", e.set.tierLabel or "Dungeon Set", e.owned, e.total), 0.78, 0.82, 0.88)
        if e.set.note then GameTooltip:AddLine(e.set.note, 0.95, 0.85, 0.40, true) end
        GameTooltip:AddLine(FP.Theme.FormatHint("Click row: expand/collapse  ·  Pin button: show on HUD tracker."), 1, 1, 1, true)
        GameTooltip:Show()
        return
    end
    if e.isSetPiece then
        if GameTooltip.SetItemByID and e.id then
            GameTooltip:SetItemByID(e.id)
            GameTooltip:AddLine(" ")
        else
            GameTooltip:AddLine(e.name or ("Item " .. tostring(e.id)), 1, 1, 1)
        end
        GameTooltip:AddLine(string.format("%s  ·  %s", e.setName or "Dungeon Set", e.slot or ""), 0.82, 0.86, 0.92)
        if e.sourceText then GameTooltip:AddLine("Source: " .. e.sourceText, 0.95, 0.82, 0.30, true) end
        if e.questNote then GameTooltip:AddLine("Quest: " .. e.questNote, 0.78, 0.65, 1.0, true) end
        if e.where and e.where[2] and e.where[3] then
            GameTooltip:AddLine(FP.Theme.FormatHint("Click: set TomTom arrow to " .. (e.where[4] or "location") .. "."), 1, 1, 1, true)
        end
        GameTooltip:Show()
        return
    end
    if e.isPrereqStep then
        GameTooltip:AddLine(string.format("Step %d/%d: %s", e.stepNum, e.stepTotal, e.title), 0.78, 0.65, 1.0)
        GameTooltip:AddLine("Prerequisite for: " .. (e.parentTitle or ""), 0.82, 0.86, 0.92)
    else
        GameTooltip:AddLine(e.title, 1, 1, 1)
    end
    local meta = string.format("Req. level %d  ·  %s%s%s  ·  Quest %d",
        e.level or 1, e.faction or "Shared",
        e.class and ("  ·  " .. e.class:sub(1, 1) .. e.class:sub(2):lower()) or "",
        e.forever and "  ·  WoW: Forever" or "", e.id)
    GameTooltip:AddLine(meta, 0.82, 0.86, 0.92)
    if e.where then
        local npc = e.where[4]
        local ztxt = formatZone(e.where, true)
        GameTooltip:AddLine("Pickup: " .. (npc and ("|cffe6ebf2" .. npc .. "|r · ") or "") .. ztxt, 0.72, 0.78, 0.86, true)
    end
    local ti = formatTurnIn(e, true)
    if ti then
        GameTooltip:AddLine(ti, 0.72, 0.78, 0.86, true)
    end
    if e.state == "prereq" then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(lockedText(e), 0.78, 0.65, 1.0, true)
    end
    if e.preNote then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Prerequisite: " .. e.preNote, 0.78, 0.65, 1.0, true)
    end
    if e.prep then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Prep: " .. e.prep, 1.0, 0.82, 0.25, true)
    end
    if e.todo then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(e.todo, 0.94, 0.95, 0.98, true)
    end
    if e.progress then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Progress: " .. e.progress, 0.2, 0.95, 0.62, true)
    end
    if e.id and FP.PartySync then
        local pLine = FP.PartySync.FormatPartyLine and FP.PartySync.FormatPartyLine(e.id)
        local pres = FP.PartySync.QuestPresence and FP.PartySync.QuestPresence(e.id)
        if pLine or (pres and (#pres.have > 0 or #pres.missing > 0)) then
            GameTooltip:AddLine(" ")
            if pLine then GameTooltip:AddLine(pLine, 0.72, 0.86, 1.0, true) end
            if pres and #pres.missing > 0 then
                GameTooltip:AddLine("Missing in party: " .. table.concat(pres.missing, ", "), 1.0, 0.72, 0.35, true)
            end
        end
    end
    local qxp = D.QuestXP(e.id)
    local xpStr = formatXPText(qxp, true)
    if xpStr then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("XP: " .. xpStr, 0.72, 0.58, 1.0)
    end
    if e.reward then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Reward: " .. e.reward, 0.2, 0.95, 0.62, true)
    end
    if e.where and e.where[2] and e.where[3] then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(FP.Theme.FormatHint(TomTom and "Click: set TomTom arrow to quest giver." or "Click: set map pin / print coords."), 1, 1, 1, true)
    end
    GameTooltip:Show()
end

local function getRow(i)
    local r = rows[i]
    if r then return r end
    local T = FP.Theme
    r = CreateFrame("Button", nil, content)
    r:SetWidth(WIDTH - 52)
    r:SetHeight(ROW_H)
    if T then T.RowHighlight(r, i) end
    r.div = T and T.Divider(r) or nil
    if r.div then
        r.div:SetPoint("BOTTOMLEFT", 4, 0)
        r.div:SetPoint("BOTTOMRIGHT", -4, 0)
    end
    -- Vertical purple connector bar shown on indented prerequisite sub-rows.
    r.preBar = r:CreateTexture(nil, "ARTWORK")
    r.preBar:SetPoint("TOPLEFT", 18, 0)
    r.preBar:SetPoint("BOTTOMLEFT", 18, 0)
    r.preBar:SetWidth(2)
    r.preBar:SetColorTexture(0.72, 0.58, 1.0, 0.55)
    r.preBar:Hide()

    r.state = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.state:SetPoint("TOPLEFT", 8, -7)
    r.state:SetWidth(58)
    r.state:SetJustifyH("LEFT")

    r.title = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.title:SetPoint("TOPLEFT", 70, -6)
    r.title:SetWidth(312)
    r.title:SetJustifyH("LEFT")
    r.title:SetWordWrap(true)

    r.where = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.where:SetPoint("TOPRIGHT", -8, -7)
    r.where:SetWidth(244)
    if r.where.SetSpacing then r.where:SetSpacing(2) end
    r.where:SetJustifyH("RIGHT")
    r.where:SetWordWrap(true)

    r.sub = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    r.sub:SetPoint("TOPLEFT", 70, -24)
    r.sub:SetWidth(WIDTH - 130)
    r.sub:SetJustifyH("LEFT")
    r.sub:SetWordWrap(true)

    r.pinBtn = T and T.Button(r, 76, 20, "Track", { small = true }) or nil
    if r.pinBtn then
        r.pinBtn:SetPoint("RIGHT", -8, 0)
        r.pinBtn:Hide()
        r.pinBtn:SetScript("OnClick", function(self)
            if self._attKey and FP.Attune and FP.Attune.SetTracked then
                local cur = FP.db.attune and FP.db.attune[self._attKey]
                FP.Attune.SetTracked(self._attKey, not cur)
                D.Update()
            elseif self._setKey then
                local cur = FP.db.dungeonSets and FP.db.dungeonSets[self._setKey]
                D.SetTrackedSet(self._setKey, not cur)
            end
        end)
    end

    r:SetScript("OnEnter", function(self) if self.quest then questTooltip(self) end end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:SetScript("OnClick", function(self)
        local q = self.quest
        if not q then return end
        if q.onClick then
            q.onClick()
            return
        end
        if q.isSetHeader and q.set then
            D._collapsedSets = D._collapsedSets or {}
            D._collapsedSets[q.set.key] = not D._collapsedSets[q.set.key]
            D.Update()
            return
        end
        local nav = (q.state == "active" and q.turnin) or q.where
        if nav then D.Waypoint(nav, q.title or q.name, false) end
    end)
    rows[i] = r
    return r
end

local function ensureSideRow(i)
    if sideRows[i] then return sideRows[i] end
    local b = CreateFrame("Button", nil, sideBody)
    b:SetSize(SIDE_W - 28, 34)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.sep = b:CreateTexture(nil, "BORDER")
    b.sep:SetPoint("BOTTOMLEFT", 6, 0)
    b.sep:SetPoint("BOTTOMRIGHT", -4, 0)
    b.sep:SetHeight(1)
    b.sep:SetColorTexture(1, 1, 1, 0.045)
    b.hl = b:CreateTexture(nil, "HIGHLIGHT")
    b.hl:SetAllPoints()
    b.hl:SetColorTexture(1, 1, 1, 0.08)
    b.bar = b:CreateTexture(nil, "OVERLAY")
    b.bar:SetPoint("TOPLEFT", 0, -2)
    b.bar:SetPoint("BOTTOMLEFT", 0, 2)
    b.bar:SetWidth(3)
    b.bar:SetColorTexture(0.20, 0.95, 0.62, 1)

    b.title = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.title:SetPoint("TOPLEFT", 8, -4)
    b.title:SetPoint("RIGHT", -4, 0)
    b.title:SetJustifyH("LEFT")
    b.title:SetWordWrap(false)
    if b.title.SetShadowOffset then b.title:SetShadowOffset(1, -1) end
    if b.title.SetShadowColor then b.title:SetShadowColor(0, 0, 0, 0.90) end

    b.sub = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.sub:SetPoint("BOTTOMLEFT", 8, 4)
    b.sub:SetPoint("RIGHT", -44, 0)
    b.sub:SetJustifyH("LEFT")
    b.sub:SetWordWrap(false)
    if b.sub.SetFont then pcall(b.sub.SetFont, b.sub, "Fonts\\FRIZQT__.TTF", 10, "") end

    b.count = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.count:SetPoint("BOTTOMRIGHT", -6, 4)
    b.count:SetWidth(40)
    b.count:SetJustifyH("RIGHT")
    b.count:SetWordWrap(false)
    if b.count.SetFont then pcall(b.count.SetFont, b.count, "Fonts\\FRIZQT__.TTF", 10, "") end

    sideRows[i] = b
    return b
end

local function levelRangeColor(levelsStr, playerLvl)
    local lo, hi = tostring(levelsStr or ""):match("(%d+)%s*%-%s*(%d+)")
    lo, hi = tonumber(lo), tonumber(hi)
    if not (lo and hi and playerLvl and playerLvl > 0) then return "|cff9aa6b8" end
    if playerLvl >= lo - 3 and playerLvl <= hi + 3 then
        return "|cffffd240" -- right in your level bracket!
    elseif playerLvl < lo - 3 then
        return "|cffff7b54" -- higher than your level
    else
        return "|cffb4bccb" -- outleveled
    end
end

-- Sidebar progress badges for all 28 dungeons, cached until the quest state they count
-- (quest log contents, completions, level) changes: see invalidateSummaries below.
local summaryCache = {}
local function cachedSummary(dg)
    local s = summaryCache[dg]
    if not s then
        s = D.Summary(dg)
        summaryCache[dg] = s
    end
    return s
end

local function updateSidebar()
    if not sideBody then return end
    for _, fb in ipairs(sideFilterBtns) do
        fb:SetActive(fb._fkey == sideFilter)
    end
    for _, tab in ipairs(tabs) do
        tab:SetActive(tab._key == selectedKey)
    end

    local fac = (UnitFactionGroup and UnitFactionGroup("player")) or "Horde"
    local pLvl = (UnitLevel and UnitLevel("player")) or 60
    local T = FP.Theme
    local acHex = (T and T.AccentHex and T.AccentHex()) or "|cff33f29e"
    local acRGB = (T and T.AccentRGB and T.AccentRGB()) or { 0.20, 0.95, 0.62, 1 }
    local y = -2
    local idx = 0
    for _, dg in ipairs(D.LIST) do
        local pass = (sideFilter == "all")
            or (sideFilter == "forever" and dg.forever)
            or (sideFilter == "classic" and not dg.forever)
        if pass then
            idx = idx + 1
            local r = ensureSideRow(idx)
            local isSel = (dg.key == selectedKey)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 2, y)

            local isPinned = (FP.db and FP.db.dungeons and FP.db.dungeons[dg.key]) and true or false
            local pinMark = isPinned and (acHex .. "* |r") or ""
            local fTag = dg.forever and " |cff4de6ff[F]|r" or ""
            r.title:SetText(pinMark .. (dg.short or dg.name) .. fTag)

            local onlyFac = dungeonFactionTag(dg)
            local oppositeFac = (onlyFac and onlyFac ~= fac and not showOtherFaction)
            local facBadge = ""
            if onlyFac == "Horde" then
                facBadge = (fac == "Horde") and " · |cfff87171Horde|r" or " · |cffd08a8aHorde|r"
            elseif onlyFac == "Alliance" then
                facBadge = (fac == "Alliance") and " · |cff60a5faAlliance|r" or " · |cff8fb4e6Alliance|r"
            end
            local lvCol = oppositeFac and "|cffa3acbb" or levelRangeColor(dg.levels, pLvl)
            r.sub:SetText(string.format("%sLv %s|r%s", lvCol, dg.levels or "?", facBadge))

            -- Right-aligned quest progress badge (Done / 3/10 / 10q)
            local s = cachedSummary(dg)
            if s and s.total and s.total > 0 then
                if s.done >= s.total then
                    r.count:SetText(acHex .. "Done|r")
                elseif (s.done or 0) > 0 or (s.active or 0) > 0 then
                    r.count:SetText(string.format("%s%d|r|cffb4bccb/%d|r", acHex, s.done or 0, s.total))
                else
                    r.count:SetText(string.format("|cffaeb8c9%dq|r", s.total))
                end
            else
                r.count:SetText(string.format("|cffa3acbb%dq|r", #(dg.quests or {})))
            end

            r.bar:SetColorTexture(acRGB[1], acRGB[2], acRGB[3], 1)
            if isSel then
                if T and T.MEDIA and T.WindowSkin and T.WindowSkin() ~= "slate" then
                    r.bg:SetTexture(T.MEDIA.ROW_ACTIVE)
                    r.bg:SetTexCoord(0, 1, 0, 1)
                else
                    r.bg:SetColorTexture(0.13, 0.19, 0.26, 0.96)
                end
                r.bar:Show()
                r.title:SetTextColor(1, 0.96, 0.86)
            else
                r.bg:SetColorTexture(1, 1, 1, (idx % 2 == 0) and 0.025 or 0.0)
                r.bar:Hide()
                if oppositeFac then
                    r.title:SetTextColor(0.74, 0.78, 0.85)
                else
                    r.title:SetTextColor(0.93, 0.95, 0.98)
                end
            end

            local dgRef = dg
            r:SetScript("OnClick", function()
                selectedKey = dgRef.key
                D.Update()
                scroll:SetVerticalScroll(0)
            end)
            r:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(dgRef.name, acRGB[1], acRGB[2], acRGB[3])
                local tag = dgRef.forever and "WoW: Forever Custom Dungeon" or "Classic Dungeon"
                GameTooltip:AddLine(string.format("%s  ·  Levels %s", tag, dgRef.levels or "?"), 0.85, 0.88, 0.94)
                if s and s.total and s.total > 0 then
                    GameTooltip:AddLine(string.format("Quests: %d/%d done  ·  %d in log  ·  %d to pick up",
                        s.done or 0, s.total, s.active or 0, s.ready or 0), 0.72, 0.84, 0.96)
                end
                if onlyFac then
                    GameTooltip:AddLine(onlyFac .. "-only dungeon quests", onlyFac == "Horde" and 0.97 or 0.38, onlyFac == "Horde" and 0.44 or 0.65, onlyFac == "Horde" and 0.44 or 0.98)
                end
                GameTooltip:Show()
            end)
            r:SetScript("OnLeave", function() GameTooltip:Hide() end)
            r:Show()
            y = y - 35
        end
    end
    for i = idx + 1, #sideRows do sideRows[i]:Hide() end
    sideBody:SetHeight(math.max(-y + 6, 420))
end

local function build()
    local T = FP.Theme
    win = T.Window("EZGGDungeons", WIN_W, 586, "Dungeon Quests & Sets")
    if T.AttachHub then T.AttachHub(win, "dungeons") end

    entranceBtn = T.Button(win.header, 76, 22, "Entrance", { small = true })
    entranceBtn:SetPoint("RIGHT", win.close, "LEFT", -10, 0)
    entranceBtn:SetScript("OnClick", function()
        local dg = currentDungeon()
        if dg and dg.where then D.Waypoint(dg.where, dg.name .. " entrance", false) end
    end)
    entranceBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Set a map arrow to the dungeon entrance.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    entranceBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    t05ChainBtn = T.Button(win.header, 142, 22, "Tier 0.5 Quest Chain", { small = true, primary = true })
    t05ChainBtn:SetPoint("RIGHT", win.close, "LEFT", -10, 0)
    t05ChainBtn:SetScript("OnClick", function()
        if FP.Attune and FP.Attune.Show then FP.Attune.Show("t05") end
    end)
    t05ChainBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Tier 0.5 (Dungeon Set 2) Quest Chain", 0.2, 0.95, 0.62)
        GameTooltip:AddLine("Opens the full 29-step Tier 0.5 upgrade quest checklist with turn-in waypoints and tracker pinning.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    t05ChainBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    t05ChainBtn:Hide()

    arrowsBtn = T.Button(win.header, 118, 22, "Arrows: pickups", { small = true, primary = true })
    arrowsBtn:SetPoint("RIGHT", entranceBtn, "LEFT", -6, 0)
    arrowsBtn:SetScript("OnClick", function()
        local dg = currentDungeon()
        if dg then D.WaypointAllReady(dg) end
    end)
    arrowsBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Set map arrows for every outside quest and active prerequisite step you still need to pick up for this dungeon.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    arrowsBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Left Sidebar: Sets / Attunements + All/Classic/Forever filter + scrollable 28-dungeon list
    local setsTab = T.Tab(win, 98, 22, "Dungeon Sets")
    setsTab:SetPoint("TOPLEFT", 12, -44)
    setsTab:SetScript("OnClick", function()
        selectedKey = "sets"
        D.Update()
        scroll:SetVerticalScroll(0)
    end)
    setsTab._key = "sets"
    tabs[1] = setsTab

    local attuneTab = T.Tab(win, 100, 22, "Attunements")
    attuneTab:SetPoint("LEFT", setsTab, "RIGHT", 4, 0)
    attuneTab:SetScript("OnClick", function()
        if FP.Attune and T and T.OpenHub then
            T.OpenHub("attune")
            return
        end
        selectedKey = "attune"
        D.Update()
        scroll:SetVerticalScroll(0)
    end)
    attuneTab._key = "attune"
    tabs[2] = attuneTab

    local fDefs = {
        { key = "all",     label = "All",     w = 54 },
        { key = "classic", label = "Classic", w = 70 },
        { key = "forever", label = "Forever", w = 70 },
    }
    sideFilterBtns = {}
    local fx = 12
    for _, fd in ipairs(fDefs) do
        local fb = T.Button(win, fd.w, 20, fd.label, { small = true })
        fb:SetPoint("TOPLEFT", fx, -70)
        fb._fkey = fd.key
        local fk = fd.key
        fb:SetScript("OnClick", function()
            sideFilter = fk
            updateSidebar()
            if sideScroll then sideScroll:SetVerticalScroll(0) end
        end)
        sideFilterBtns[#sideFilterBtns + 1] = fb
        fx = fx + fd.w + 4
    end

    local sideBox = CreateFrame("Frame", nil, win)
    sideBox:SetPoint("TOPLEFT", 12, -94)
    sideBox:SetPoint("BOTTOMLEFT", 12, 12)
    sideBox:SetWidth(SIDE_W)
    T.Backdrop(sideBox, { 0.05, 0.06, 0.09, 0.88 }, T.C.BORDER, nil, { noShadow = true })

    sideScroll = CreateFrame("ScrollFrame", "EZGGDungeonsSideScroll", sideBox, "UIPanelScrollFrameTemplate")
    sideScroll:SetPoint("TOPLEFT", 4, -4)
    sideScroll:SetPoint("BOTTOMRIGHT", -20, 4)
    T.StyleScrollBar(sideScroll)
    sideBody = CreateFrame("Frame", nil, sideScroll)
    sideBody:SetSize(SIDE_W - 26, 440)
    sideScroll:SetScrollChild(sideBody)

    -- Right Detail Pane (keeps full 680px layout cleanly aligned!)
    summaryText = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    summaryText:SetPoint("TOPLEFT", RIGHT_X, -46)
    summaryText:SetWidth(WIDTH - 24)
    summaryText:SetJustifyH("LEFT")

    trackBox = T.Checkbox(win, "Show on tracker", nil, nil, { small = true })
    trackBox:SetPoint("TOPLEFT", RIGHT_X, -66)
    trackBox:SetScript("OnClick", function(self)
        local v = self:GetChecked() and true or false
        self:SetChecked(v)
        D.SetTracked(currentDungeon().key, v)
    end)

    hideDoneBox = T.Checkbox(win, "Hide done", nil, nil, { small = true })
    hideDoneBox:SetPoint("TOPLEFT", RIGHT_X + 136, -66)
    hideDoneBox:SetScript("OnClick", function(self)
        local v = self:GetChecked() and true or false
        self:SetChecked(v)
        FP.db.dungeonHideDone = v or nil
        D.Update()
    end)

    otherBox = T.Checkbox(win, "All classes/factions", nil, nil, { small = true })
    otherBox:SetPoint("TOPLEFT", RIGHT_X + 236, -66)
    otherBox:SetScript("OnClick", function(self)
        showOtherFaction = self:GetChecked() and true or false
        self:SetChecked(showOtherFaction)
        D.Update()
    end)

    shareBtn = T.Button(win, 118, 20, "Share party", { small = true })
    shareBtn:SetPoint("TOPRIGHT", -14, -64)
    shareBtn:SetScript("OnClick", function()
        if FP.PartySync and FP.PartySync.ShareMissing then
            FP.PartySync.ShareMissing(currentDungeon())
        end
    end)
    shareBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Share dungeon quests with party", 0.2, 0.95, 0.62)
        GameTooltip:AddLine("Shares shareable quests for this dungeon from your Quest Log that synced party members are missing (or all shareable quests if no one else is synced).", 0.85, 0.88, 0.94, true)
        GameTooltip:Show()
    end)
    shareBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    skillBar = T.ProgressBar(win, WIDTH - 24, 6)
    skillBar:SetPoint("TOPLEFT", RIGHT_X, -90)

    scroll = CreateFrame("ScrollFrame", "EZGGDungeonsScroll", win, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", RIGHT_X, -101)
    scroll:SetPoint("BOTTOMRIGHT", -30, 14)
    T.StyleScrollBar(scroll)
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(WIDTH - 52, 1)
    scroll:SetScrollChild(content)
end

local renderSets
local renderAttunements

function D.Update()
    if not (win and win:IsShown()) then return end
    updateSidebar()
    if selectedKey == "sets" and renderSets then
        renderSets()
        return
    end
    if selectedKey == "attune" and renderAttunements then
        renderAttunements()
        return
    end
    arrowsBtn:Show()
    entranceBtn:Show()
    if t05ChainBtn then t05ChainBtn:Hide() end
    trackBox:Show()
    otherBox:Show()
    if shareBtn then
        local inGrp = (IsInGroup and IsInGroup()) or (IsInRaid and IsInRaid())
        shareBtn:Show()
        shareBtn:SetEnabled(inGrp and true or false)
        local pCount = FP.PartySync and FP.PartySync.PeerCount and FP.PartySync.PeerCount() or 0
        shareBtn:SetText(pCount > 0 and string.format("Share (%d synced)", pCount) or "Share party")
    end
    local dg = currentDungeon()
    local s = D.Summary(dg)
    summaryCache[dg] = s
    local faction = (UnitFactionGroup and UnitFactionGroup("player")) or "Horde"
    local preNeed = s.prereqToGet or 0
    local toGet = s.ready + preNeed
    local inLeft = s.insideTotal or s.inside or 0
    local sumParts = { string.format("|cff33f29e%d|r/%d ready/done", s.active + s.done, s.total) }
    if toGet > 0 then
        local preTag = preNeed > 0 and string.format(" |cffb894ff(%d prereq)|r", preNeed) or ""
        sumParts[#sumParts + 1] = string.format("|cffffd200%d|r to pick up%s", toGet, preTag)
    end
    if inLeft > 0 then
        sumParts[#sumParts + 1] = string.format("|cff6bb0ff%d|r inside", inLeft)
    end
    if (s.xpLeft or 0) > 0 then
        sumParts[#sumParts + 1] = string.format("|cffb48eff%s XP|r left", formatNum(s.xpLeft))
    end
    summaryText:SetText(string.format("|cffffffff%s|r |cff8a909e(%s · %s)|r  —  %s",
        dg.name, dg.levels, faction, table.concat(sumParts, "  ·  ")))
    local arrowN = s.readyArrows or s.ready
    arrowsBtn:SetText(arrowN > 0 and string.format("Arrows (%d)", arrowN) or "All grabbed")
    arrowsBtn:SetEnabled(arrowN > 0)
    skillBar:SetProgress(s.active + s.done, s.total)
    local hideDone = FP.db.dungeonHideDone and true or false
    trackBox:SetChecked(FP.db.dungeons and FP.db.dungeons[dg.key] and true or false)
    hideDoneBox:SetChecked(hideDone)
    otherBox:SetChecked(showOtherFaction)

    local list = D.DisplayRows(dg, showOtherFaction, hideDone)
    local y = 0
    for i, e in ipairs(list) do
        local r = getRow(i)
        if r.pinBtn then r.pinBtn:Hide() end
        local st = STATE_BADGE[e.state] or STATE_BADGE.ready
        local isSub = e.isPrereqStep and true or false
        r.quest = e
        r.preBar:SetShown(isSub)
        if r.preBar and isSub then r.preBar:SetColorTexture(0.72, 0.58, 1.0, 0.55) end
        r.where:ClearAllPoints()
        r.where:SetPoint("TOPRIGHT", -8, -7)
        if r.div then
            -- Keep parent tightly joined to its attached prereq steps; draw divider at end of group.
            local nextRow = list[i + 1]
            r.div:SetShown(not (nextRow and nextRow.isPrereqStep))
        end

        local stateX = isSub and 28 or 8
        local titleX = isSub and 90 or 70
        r.state:ClearAllPoints()
        r.state:SetPoint("TOPLEFT", stateX, -7)
        local inDungeonTurnIn = e.turnin and e.turnin[2] == nil
        if e.state == "active" and e.complete and not (inDungeonTurnIn and not e.progress) then
            r.state:SetText("|cff33f29eTurn in|r")
        else
            r.state:SetText(st[1]:format(e.level or 1))
        end

        r.title:ClearAllPoints()
        r.title:SetPoint("TOPLEFT", titleX, -6)
        r.title:SetWidth(isSub and 280 or 300)
        r.where:SetWidth(258)
        if isSub then
            r.title:SetText(string.format("|cffb894ffStep %d/%d:|r %s", e.stepNum, e.stepTotal, titleWithPart(e)))
        else
            local ftag = FACTION_TAG[e.faction] or ""
            local ctag = e.class and (" " .. (CLASS_TAG[e.class] or ("[" .. e.class .. "]"))) or ""
            local evTag = e.forever and " |cffffd240[Forever]|r" or ""
            local attTag = e.attuneTag and (" |cffc95bff[" .. e.attuneTag .. "]|r") or ""
            r.title:SetText(string.format("%s %s%s%s%s", titleWithPart(e), ftag, ctag, evTag, attTag))
        end

        local whereText = ""
        if e.where then
            local npc = e.where[4]
            local ztxt = formatZone(e.where, true)
            -- Keep the coordinate pair on a single line in narrow columns.
            ztxt = ztxt:gsub("(%d+), (%d+)", "%1,%2")
            if npc and npc ~= "" then
                whereText = "|cffe2e7f0" .. npc .. "|r\n" .. ztxt
            else
                whereText = ztxt
            end
        end
        r.where:SetText(whereText)

        local subLine
        if e.progress then
            subLine = "|cff33f29e" .. e.progress .. "|r"
        elseif isSub then
            subLine = e.todo or ""
        elseif e.state == "prereq" and e.prereqRows and e.prereqRows[1].state ~= "later" then
            local shown, left = shownSteps(e)
            subLine = shown < left
                and string.format("|cffb894ff%d quests to do first. The next %d:|r", left, shown)
                or string.format("|cffb894ff%d %s to do first:|r", left, left == 1 and "quest" or "quests")
        elseif e.state == "prereq" then
            subLine = "|cffb894ff" .. lockedText(e) .. "|r" .. ((e.todo and e.todo ~= "") and ("\n" .. e.todo) or "")
        elseif e.prep then
            subLine = "|cffffd240Prep:|r " .. e.prep
        elseif e.reward then
            subLine = "|cff8a909eReward:|r " .. e.reward
        else
            subLine = e.todo or ""
        end
        local qxp = D.QuestXP(e.id)
        if qxp and qxp > 0 then
            local xpPrefix = "|cffb48eff" .. formatNum(qxp) .. " XP|r"
            subLine = (subLine ~= "") and (xpPrefix .. " |cff646c7a·|r " .. subLine) or xpPrefix
        end
        r.sub:SetWidth(WIDTH - titleX - 60)
        r.sub:SetText(subLine)

        -- Dynamically size the row so wrapped titles, locations, and prep lines never clip.
        local titleH = r.title.GetStringHeight and r.title:GetStringHeight() or 14
        local whereH = r.where.GetStringHeight and r.where:GetStringHeight() or 14
        local topH = math.max(titleH, whereH, 14)
        r.sub:ClearAllPoints()
        r.sub:SetPoint("TOPLEFT", titleX, -(6 + topH + 5))
        local subH = r.sub.GetStringHeight and r.sub:GetStringHeight() or 14
        local minH = isSub and 36 or ROW_H
        local rowH = math.max(minH, 6 + topH + 5 + subH + 9)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 0, y)
        r:SetHeight(rowH)
        y = y - rowH

        r:SetAlpha(st[2])
        r:Show()
    end
    for i = #list + 1, #rows do
        rows[i]:Hide()
        rows[i].quest = nil
        if rows[i].pinBtn then rows[i].pinBtn:Hide() end
    end
    content:SetHeight(math.max(-y, 1))
end

---------------------------------------------------------------------------
-- Level 52-60 Endgame Dungeon Sets (Tier 0, Tier 0.5 upgrade quests, & BRD/Scholo/Strat)
---------------------------------------------------------------------------
local LOC = {
    SCHOLO = { Z.WPL,     69.4, 72.9, "Scholomance entrance",       "Caer Darrow" },
    STRAT  = { Z.EPL,     31.0, 14.0, "Stratholme entrance",        "North EPL" },
    LBRS   = { Z.BURNING, 29.4, 38.3, "Blackrock Mountain (LBRS)",  "Blackrock Mountain" },
    UBRS   = { Z.BURNING, 29.4, 38.3, "Blackrock Mountain (UBRS)",  "Blackrock Mountain" },
    BRD    = { Z.BURNING, 29.4, 38.3, "Blackrock Mountain (BRD)",   "Blackrock Mountain" },
    MOKVAR = { Z.ORGRIMMAR, 35.0, 38.3, "Mokvar",                   "Valley of Wisdom" },
    DELIANA= { Z.IRONFORGE, 43.5, 52.6, "Deliana",                  "Hall of Explorers" },
    MUX    = { Z.TANARIS,   52.5, 27.2, "Mux Manascrambler",        "Gadgetzan" },
    ANTHION= { Z.EPL,       26.1, 11.3, "Anthion Harmon",           "Outside Stratholme" },
    BODLEY = { Z.BURNING,   29.4, 38.3, "Bodley (spirit in BRM)",   "Blackrock Mountain" },
}

local DG_COLOR = {
    Scholomance = "|cffc084fc",
    Stratholme  = "|cffe879f9",
    LBRS        = "|cfff97316",
    UBRS        = "|cfffb923c",
    BRD         = "|cfff87171",
    ["LBRS / UBRS"]       = "|cfff97316",
    ["UBRS / Stratholme"] = "|cffe879f9",
    ["Scholo / Strat"]    = "|cffc084fc",
    ["LBRS / Scholo / Strat"] = "|cffc084fc",
    ["LBRS / Strat"]      = "|cffe879f9",
}

local ARMOR_CLASSES = {
    Cloth   = { MAGE = true, PRIEST = true, WARLOCK = true },
    Leather = { ROGUE = true, DRUID = true, HUNTER = true, SHAMAN = true },
    Mail    = { HUNTER = true, SHAMAN = true, WARRIOR = true, PALADIN = true },
    Plate   = { WARRIOR = true, PALADIN = true },
}

local function dgWhere(dg)
    if dg:find("Scholo") then return LOC.SCHOLO end
    if dg:find("Strat") then return LOC.STRAT end
    if dg:find("UBRS") then return LOC.UBRS end
    if dg:find("LBRS") then return LOC.LBRS end
    if dg:find("BRD") then return LOC.BRD end
    return LOC.UBRS
end

local function makeD1(key, name, cls, faction, pieces)
    local out = {}
    for _, p in ipairs(pieces) do
        out[#out + 1] = {
            id = p[1], slot = p[2], name = p[3], dungeon = p[4], boss = p[5],
            boe = p[6] and true or false, where = dgWhere(p[4]),
        }
    end
    return {
        key = key, name = name, class = cls, faction = faction or "Shared",
        tier = "D1", tierLabel = "Tier 0 (Lv 52-60)",
        note = "Drops in 5/10-man endgame dungeons (LBRS, UBRS, Scholomance, Stratholme). Belt & Bracers are BoE and can also be bought on the AH.",
        pieces = out,
    }
end

-- Build a Tier 0.5 (Dungeon Set 2) set linked directly to its Tier 0 piece IDs + upgrade quest stages.
local D2_STAGE = {
    Wrist     = { stage = 1, quest = "An Earnest Proposition (Stage 1)", npc = "faction", note = "Turn in T0 Bracers + 15 Silithus/Winterspring/EPL drops (20g) to Mokvar (Orgrimmar) or Deliana (Ironforge)." },
    Waist     = { stage = 2, quest = "Just Compensation (Stage 2)",      npc = "mux",     note = "Ectoplasmic Distiller questline (Mux Manascrambler in Tanaris) -> turn in T0 Belt & Gloves to Mokvar/Deliana." },
    Hands     = { stage = 2, quest = "Just Compensation (Stage 2)",      npc = "mux",     note = "Ectoplasmic Distiller questline (Mux Manascrambler in Tanaris) -> turn in T0 Belt & Gloves to Mokvar/Deliana." },
    Feet      = { stage = 3, quest = "Anthion's Parting Words (Stage 3)",npc = "anthion", note = "45-min Baron Run + BRD Arena + Anthion Harmon (EPL) -> turn in T0 Boots, Legs & Shoulders." },
    Legs      = { stage = 3, quest = "Anthion's Parting Words (Stage 3)",npc = "anthion", note = "45-min Baron Run + BRD Arena + Anthion Harmon (EPL) -> turn in T0 Boots, Legs & Shoulders." },
    Shoulders = { stage = 3, quest = "Anthion's Parting Words (Stage 3)",npc = "anthion", note = "45-min Baron Run + BRD Arena + Anthion Harmon (EPL) -> turn in T0 Boots, Legs & Shoulders." },
    Head      = { stage = 4, quest = "Saving the Best for Last (Stage 4)",npc = "bodley", note = "Bodley's Lord Valthalak Amulet chain (BRD/LBRS/Dire Maul/Scholo/UBRS) -> turn in T0 Helm & Chest." },
    Chest     = { stage = 4, quest = "Saving the Best for Last (Stage 4)",npc = "bodley", note = "Bodley's Lord Valthalak Amulet chain (BRD/LBRS/Dire Maul/Scholo/UBRS) -> turn in T0 Helm & Chest." },
}

local function makeD2(key, name, cls, faction, d1Set, pieces)
    local d1BySlot = {}
    for _, p in ipairs(d1Set.pieces) do d1BySlot[p.slot] = p end
    local out = {}
    for _, p in ipairs(pieces) do
        local slot = p[2]
        local base = d1BySlot[slot]
        local st = D2_STAGE[slot]
        out[#out + 1] = {
            id = p[1], slot = slot, name = p[3],
            reqItem = base and base.id or nil,
            reqName = base and base.name or nil,
            reqSource = base and (base.dungeon .. " · " .. base.boss) or nil,
            stage = st and st.stage or 1,
            quest = st and st.quest or "Dungeon Set 2 questline",
            questNote = st and st.note or nil,
            npcKey = st and st.npc or "faction",
        }
    end
    return {
        key = key, name = name, class = cls, faction = faction or "Shared",
        tier = "D2", tierLabel = "Tier 0.5 (Lv 60 Quest Upgrade)",
        note = "Upgrades your Tier 0 pieces via the Mokvar (Horde, Orgrimmar 35, 38) / Deliana (Alliance, Ironforge 44, 53) quest chain.",
        pieces = out,
    }
end

local D1_HUNTER = makeD1("d1_hunter", "Beaststalker Armor", "HUNTER", "Shared", {
    { 16677, "Head",      "Beaststalker's Cap",      "Scholomance",       "Darkmaster Gandling" },
    { 16679, "Shoulders", "Beaststalker's Mantle",   "LBRS",              "Overlord Wyrmthalak" },
    { 16674, "Chest",     "Beaststalker's Tunic",    "UBRS",              "General Drakkisath" },
    { 16681, "Wrist",     "Beaststalker's Bindings", "UBRS / Stratholme", "Trash (BoE / AH)", true },
    { 16676, "Hands",     "Beaststalker's Gloves",   "LBRS",              "War Master Voone" },
    { 16680, "Waist",     "Beaststalker's Belt",     "LBRS / UBRS",       "Trash (BoE / AH)", true },
    { 16678, "Legs",      "Beaststalker's Pants",    "Stratholme",        "Baron Rivendare" },
    { 16675, "Feet",      "Beaststalker's Boots",    "Stratholme",        "Nerub'enkan" },
})
local D1_WARRIOR = makeD1("d1_warrior", "Battlegear of Valor", "WARRIOR", "Shared", {
    { 16731, "Head",      "Helm of Valor",        "Scholomance",  "Darkmaster Gandling" },
    { 16733, "Shoulders", "Spaulders of Valor",   "UBRS",         "Warchief Rend Blackhand" },
    { 16730, "Chest",     "Breastplate of Valor", "UBRS",         "General Drakkisath" },
    { 16735, "Wrist",     "Bracers of Valor",     "LBRS / UBRS",  "Trash (BoE / AH)", true },
    { 16737, "Hands",     "Gauntlets of Valor",   "Stratholme",   "Ramstein the Gorger" },
    { 16736, "Waist",     "Belt of Valor",        "LBRS / Strat", "Trash (BoE / AH)", true },
    { 16732, "Legs",      "Legplates of Valor",   "Stratholme",   "Baron Rivendare" },
    { 16734, "Feet",      "Boots of Valor",       "Scholomance",  "Kirtonos the Herald" },
})
local D1_ROGUE = makeD1("d1_rogue", "Shadowcraft Armor", "ROGUE", "Shared", {
    { 16707, "Head",      "Shadowcraft Cap",       "Scholomance",  "Darkmaster Gandling" },
    { 16708, "Shoulders", "Shadowcraft Spaulders", "Stratholme",   "Cannon Master Willey" },
    { 16721, "Chest",     "Shadowcraft Tunic",     "UBRS",         "General Drakkisath" },
    { 16710, "Wrist",     "Shadowcraft Bracers",   "Scholo / Strat","Trash / Malicia (BoE / AH)", true },
    { 16712, "Hands",     "Shadowcraft Gloves",    "LBRS",         "Shadow Hunter Vosh'gajin" },
    { 16713, "Waist",     "Shadowcraft Belt",      "LBRS / UBRS",  "Trash (BoE / AH)", true },
    { 16709, "Legs",      "Shadowcraft Pants",     "Stratholme",   "Baron Rivendare" },
    { 16711, "Feet",      "Shadowcraft Boots",     "Scholomance",  "Rattlegore" },
})
local D1_MAGE = makeD1("d1_mage", "Magister's Regalia", "MAGE", "Shared", {
    { 16686, "Head",      "Magister's Crown",    "Scholomance", "Darkmaster Gandling" },
    { 16689, "Shoulders", "Magister's Mantle",   "Scholomance", "Ras Frostwhisper" },
    { 16688, "Chest",     "Magister's Robes",    "UBRS",        "General Drakkisath" },
    { 16683, "Wrist",     "Magister's Bindings", "LBRS / UBRS", "Trash (BoE / AH)", true },
    { 16684, "Hands",     "Magister's Gloves",   "Scholomance", "Doctor Theolen Krastinov" },
    { 16685, "Waist",     "Magister's Belt",     "LBRS / Scholo / Strat", "Trash (BoE / AH)", true },
    { 16687, "Legs",      "Magister's Leggings", "Stratholme",  "Baron Rivendare" },
    { 16682, "Feet",      "Magister's Boots",    "Stratholme",  "Hearthsinger Forresten" },
})
local D1_PRIEST = makeD1("d1_priest", "Vestments of the Devout", "PRIEST", "Shared", {
    { 16693, "Head",      "Devout Crown",   "Scholomance", "Darkmaster Gandling" },
    { 16695, "Shoulders", "Devout Mantle",  "UBRS",        "Solakar Flamewreath" },
    { 16690, "Chest",     "Devout Robe",    "UBRS",        "General Drakkisath" },
    { 16697, "Wrist",     "Devout Bracers", "Stratholme",  "Trash (BoE / AH)", true },
    { 16692, "Hands",     "Devout Gloves",  "Stratholme",  "Archivist Galford" },
    { 16696, "Waist",     "Devout Belt",    "LBRS / UBRS", "Trash (BoE / AH)", true },
    { 16694, "Legs",      "Devout Skirt",   "Stratholme",  "Baron Rivendare" },
    { 16691, "Feet",      "Devout Sandals", "Stratholme",  "Maleki the Pallid" },
})
local D1_WARLOCK = makeD1("d1_warlock", "Dreadmist Raiment", "WARLOCK", "Shared", {
    { 16698, "Head",      "Dreadmist Mask",     "Scholomance",    "Darkmaster Gandling" },
    { 16701, "Shoulders", "Dreadmist Mantle",   "Scholomance",    "Jandice Barov" },
    { 16700, "Chest",     "Dreadmist Robe",     "UBRS",           "General Drakkisath" },
    { 16703, "Wrist",     "Dreadmist Bracers",  "LBRS / UBRS",    "Trash (BoE / AH)", true },
    { 16705, "Hands",     "Dreadmist Wraps",    "Scholomance",    "Lorekeeper Polkelt" },
    { 16702, "Waist",     "Dreadmist Belt",     "Scholo / Strat", "Trash (BoE / AH)", true },
    { 16699, "Legs",      "Dreadmist Leggings", "Stratholme",     "Baron Rivendare" },
    { 16704, "Feet",      "Dreadmist Sandals",  "Stratholme",     "Baroness Anastari" },
})
local D1_DRUID = makeD1("d1_druid", "Wildheart Raiment", "DRUID", "Shared", {
    { 16720, "Head",      "Wildheart Cowl",      "Scholomance",    "Darkmaster Gandling" },
    { 16718, "Shoulders", "Wildheart Spaulders", "LBRS",           "Gizrul the Slavener" },
    { 16706, "Chest",     "Wildheart Vest",      "UBRS",           "General Drakkisath" },
    { 16714, "Wrist",     "Wildheart Bracers",   "Scholo / Strat", "Trash (BoE / AH)", true },
    { 16717, "Hands",     "Wildheart Gloves",    "Stratholme",     "The Unforgiven" },
    { 16716, "Waist",     "Wildheart Belt",      "Scholomance",    "Trash / The Ravenian (BoE / AH)", true },
    { 16719, "Legs",      "Wildheart Kilt",      "Stratholme",     "Baron Rivendare" },
    { 16715, "Feet",      "Wildheart Boots",     "LBRS",           "Mother Smolderweb" },
})
local D1_SHAMAN = makeD1("d1_shaman", "The Elements", "SHAMAN", "Horde", {
    { 16667, "Head",      "Coif of Elements",      "Scholomance",    "Darkmaster Gandling" },
    { 16669, "Shoulders", "Pauldrons of Elements", "UBRS",           "Gyth" },
    { 16666, "Chest",     "Vest of Elements",      "UBRS",           "General Drakkisath" },
    { 16671, "Wrist",     "Bindings of Elements",  "Scholo / Strat", "Trash (BoE / AH)", true },
    { 16672, "Hands",     "Gauntlets of Elements", "UBRS",           "Pyroguard Emberseer" },
    { 16673, "Waist",     "Cord of Elements",      "LBRS / UBRS",    "Trash (BoE / AH)", true },
    { 16668, "Legs",      "Kilt of Elements",      "Stratholme",     "Baron Rivendare" },
    { 16670, "Feet",      "Boots of Elements",     "LBRS",           "Highlord Omokk" },
})
local D1_PALADIN = makeD1("d1_paladin", "Lightforge Armor", "PALADIN", "Alliance", {
    { 16727, "Head",      "Lightforge Helm",        "Scholomance", "Darkmaster Gandling" },
    { 16729, "Shoulders", "Lightforge Spaulders",   "UBRS",        "The Beast" },
    { 16726, "Chest",     "Lightforge Breastplate", "UBRS",        "General Drakkisath" },
    { 16722, "Wrist",     "Lightforge Bracers",     "Scholomance", "Trash / Alexei Barov (BoE / AH)", true },
    { 16724, "Hands",     "Lightforge Gauntlets",   "Stratholme",  "Timmy the Cruel" },
    { 16723, "Waist",     "Lightforge Belt",        "Stratholme",  "Trash (BoE / AH)", true },
    { 16728, "Legs",      "Lightforge Legplates",   "Stratholme",  "Baron Rivendare" },
    { 16725, "Feet",      "Lightforge Boots",       "Stratholme",  "Balnazzar" },
})

D.SETS = {
    -- Tier 0 (Dungeon Set 1)
    D1_HUNTER, D1_WARRIOR, D1_ROGUE, D1_MAGE, D1_PRIEST, D1_WARLOCK, D1_DRUID, D1_SHAMAN, D1_PALADIN,

    -- Tier 0.5 (Dungeon Set 2 — Quest Upgrades from Tier 0)
    makeD2("d2_hunter", "Beastmaster Armor", "HUNTER", "Shared", D1_HUNTER, {
        { 22013, "Head",      "Beastmaster's Cap" },
        { 22016, "Shoulders", "Beastmaster's Mantle" },
        { 22060, "Chest",     "Beastmaster's Tunic" },
        { 22011, "Wrist",     "Beastmaster's Bindings" },
        { 22015, "Hands",     "Beastmaster's Gloves" },
        { 22010, "Waist",     "Beastmaster's Belt" },
        { 22017, "Legs",      "Beastmaster's Pants" },
        { 22061, "Feet",      "Beastmaster's Boots" },
    }),
    makeD2("d2_warrior", "Battlegear of Heroism", "WARRIOR", "Shared", D1_WARRIOR, {
        { 21999, "Head",      "Helm of Heroism" },
        { 22001, "Shoulders", "Spaulders of Heroism" },
        { 21997, "Chest",     "Breastplate of Heroism" },
        { 21996, "Wrist",     "Bracers of Heroism" },
        { 21998, "Hands",     "Gauntlets of Heroism" },
        { 21994, "Waist",     "Belt of Heroism" },
        { 22000, "Legs",      "Legplates of Heroism" },
        { 21995, "Feet",      "Boots of Heroism" },
    }),
    makeD2("d2_rogue", "Darkmantle Armor", "ROGUE", "Shared", D1_ROGUE, {
        { 22005, "Head",      "Darkmantle Cap" },
        { 22008, "Shoulders", "Darkmantle Spaulders" },
        { 22009, "Chest",     "Darkmantle Tunic" },
        { 22004, "Wrist",     "Darkmantle Bracers" },
        { 22006, "Hands",     "Darkmantle Gloves" },
        { 22002, "Waist",     "Darkmantle Belt" },
        { 22007, "Legs",      "Darkmantle Pants" },
        { 22003, "Feet",      "Darkmantle Boots" },
    }),
    makeD2("d2_mage", "Sorcerer's Regalia", "MAGE", "Shared", D1_MAGE, {
        { 22065, "Head",      "Sorcerer's Crown" },
        { 22068, "Shoulders", "Sorcerer's Mantle" },
        { 22069, "Chest",     "Sorcerer's Robes" },
        { 22063, "Wrist",     "Sorcerer's Bindings" },
        { 22066, "Hands",     "Sorcerer's Gloves" },
        { 22062, "Waist",     "Sorcerer's Belt" },
        { 22067, "Legs",      "Sorcerer's Leggings" },
        { 22064, "Feet",      "Sorcerer's Boots" },
    }),
    makeD2("d2_priest", "Vestments of the Virtuous", "PRIEST", "Shared", D1_PRIEST, {
        { 22080, "Head",      "Virtuous Crown" },
        { 22082, "Shoulders", "Virtuous Mantle" },
        { 22083, "Chest",     "Virtuous Robe" },
        { 22079, "Wrist",     "Virtuous Bracers" },
        { 22081, "Hands",     "Virtuous Gloves" },
        { 22078, "Waist",     "Virtuous Belt" },
        { 22085, "Legs",      "Virtuous Skirt" },
        { 22084, "Feet",      "Virtuous Sandals" },
    }),
    makeD2("d2_warlock", "Deathmist Raiment", "WARLOCK", "Shared", D1_WARLOCK, {
        { 22074, "Head",      "Deathmist Mask" },
        { 22073, "Shoulders", "Deathmist Mantle" },
        { 22075, "Chest",     "Deathmist Robe" },
        { 22071, "Wrist",     "Deathmist Bracers" },
        { 22077, "Hands",     "Deathmist Wraps" },
        { 22070, "Waist",     "Deathmist Belt" },
        { 22072, "Legs",      "Deathmist Leggings" },
        { 22076, "Feet",      "Deathmist Sandals" },
    }),
    makeD2("d2_druid", "Feralheart Raiment", "DRUID", "Shared", D1_DRUID, {
        { 22109, "Head",      "Feralheart Cowl" },
        { 22112, "Shoulders", "Feralheart Spaulders" },
        { 22113, "Chest",     "Feralheart Vest" },
        { 22108, "Wrist",     "Feralheart Bracers" },
        { 22110, "Hands",     "Feralheart Gloves" },
        { 22106, "Waist",     "Feralheart Belt" },
        { 22111, "Legs",      "Feralheart Kilt" },
        { 22107, "Feet",      "Feralheart Boots" },
    }),
    makeD2("d2_shaman", "The Five Thunders", "SHAMAN", "Horde", D1_SHAMAN, {
        { 22097, "Head",      "Coif of The Five Thunders" },
        { 22101, "Shoulders", "Pauldrons of The Five Thunders" },
        { 22102, "Chest",     "Vest of The Five Thunders" },
        { 22095, "Wrist",     "Bindings of The Five Thunders" },
        { 22099, "Hands",     "Gauntlets of The Five Thunders" },
        { 22098, "Waist",     "Cord of The Five Thunders" },
        { 22100, "Legs",      "Kilt of The Five Thunders" },
        { 22096, "Feet",      "Boots of The Five Thunders" },
    }),
    makeD2("d2_paladin", "Soulforge Armor", "PALADIN", "Alliance", D1_PALADIN, {
        { 22091, "Head",      "Soulforge Helm" },
        { 22093, "Shoulders", "Soulforge Spaulders" },
        { 22089, "Chest",     "Soulforge Breastplate" },
        { 22088, "Wrist",     "Soulforge Bracers" },
        { 22090, "Hands",     "Soulforge Gauntlets" },
        { 22086, "Waist",     "Soulforge Belt" },
        { 22092, "Legs",      "Soulforge Legplates" },
        { 22087, "Feet",      "Soulforge Boots" },
    }),

    -- Lv 52-60 Classic Dungeon Sets (BRD Arena / Scholomance)
    {
        key = "set_gladiator", name = "The Gladiator", armor = "Mail", faction = "Shared",
        tier = "BRD", tierLabel = "BRD Arena (Lv 52-57 · Mail)",
        note = "Drops from the Ring of Law Arena bosses inside Blackrock Depths.",
        pieces = {
            { id = 11729, slot = "Head",  name = "Savage Gladiator Helm",     dungeon = "BRD", boss = "Hedrum the Creeper",  where = LOC.BRD },
            { id = 11726, slot = "Chest", name = "Savage Gladiator Chain",    dungeon = "BRD", boss = "Gorosh the Dervish",  where = LOC.BRD },
            { id = 11730, slot = "Hands", name = "Savage Gladiator Grips",    dungeon = "BRD", boss = "Eviscerator",         where = LOC.BRD },
            { id = 11728, slot = "Legs",  name = "Savage Gladiator Leggings", dungeon = "BRD", boss = "Ok'thor the Breaker", where = LOC.BRD },
            { id = 11731, slot = "Feet",  name = "Savage Gladiator Greaves",  dungeon = "BRD", boss = "Anub'shiah",          where = LOC.BRD },
        },
    },
    {
        key = "set_bloodmail", name = "Bloodmail Regalia", armor = "Mail", faction = "Shared",
        tier = "Scholo", tierLabel = "Scholomance (Lv 56-60 · Mail)",
        note = "Drops from the 6 Scholomance mini-bosses (Malicia, Krastinov, Polkelt, Ravenian, Alexei & Illucia Barov).",
        pieces = {
            { id = 14611, slot = "Chest", name = "Bloodmail Hauberk",   dungeon = "Scholomance", boss = "6 Scholomance Mini-Bosses", where = LOC.SCHOLO },
            { id = 14615, slot = "Hands", name = "Bloodmail Gauntlets", dungeon = "Scholomance", boss = "6 Scholomance Mini-Bosses", where = LOC.SCHOLO },
            { id = 14614, slot = "Waist", name = "Bloodmail Belt",      dungeon = "Scholomance", boss = "6 Scholomance Mini-Bosses", where = LOC.SCHOLO },
            { id = 14612, slot = "Legs",  name = "Bloodmail Legguards", dungeon = "Scholomance", boss = "6 Scholomance Mini-Bosses", where = LOC.SCHOLO },
            { id = 14616, slot = "Feet",  name = "Bloodmail Boots",     dungeon = "Scholomance", boss = "6 Scholomance Mini-Bosses", where = LOC.SCHOLO },
        },
    },
    {
        key = "set_cadaverous", name = "Cadaverous Garb", armor = "Leather", faction = "Shared",
        tier = "Scholo", tierLabel = "Scholomance (Lv 56-60 · Leather)",
        note = "Drops from the 6 Scholomance mini-bosses.",
        pieces = {
            { id = 14637, slot = "Chest", name = "Cadaverous Armor",    dungeon = "Scholomance", boss = "6 Scholomance Mini-Bosses", where = LOC.SCHOLO },
            { id = 14640, slot = "Hands", name = "Cadaverous Gloves",   dungeon = "Scholomance", boss = "6 Scholomance Mini-Bosses", where = LOC.SCHOLO },
            { id = 14636, slot = "Waist", name = "Cadaverous Belt",     dungeon = "Scholomance", boss = "6 Scholomance Mini-Bosses", where = LOC.SCHOLO },
            { id = 14638, slot = "Legs",  name = "Cadaverous Leggings", dungeon = "Scholomance", boss = "6 Scholomance Mini-Bosses", where = LOC.SCHOLO },
            { id = 14641, slot = "Feet",  name = "Cadaverous Walkers",  dungeon = "Scholomance", boss = "6 Scholomance Mini-Bosses", where = LOC.SCHOLO },
        },
    },
    {
        key = "set_necropile", name = "Necropile Raiment", armor = "Cloth", faction = "Shared",
        tier = "Scholo", tierLabel = "Scholomance (Lv 56-60 · Cloth)",
        note = "Drops from the 6 Scholomance mini-bosses.",
        pieces = {
            { id = 14633, slot = "Shoulders", name = "Necropile Mantle",   dungeon = "Scholomance", boss = "6 Scholomance Mini-Bosses", where = LOC.SCHOLO },
            { id = 14626, slot = "Chest",     name = "Necropile Robe",     dungeon = "Scholomance", boss = "6 Scholomance Mini-Bosses", where = LOC.SCHOLO },
            { id = 14629, slot = "Wrist",     name = "Necropile Cuffs",    dungeon = "Scholomance", boss = "6 Scholomance Mini-Bosses", where = LOC.SCHOLO },
            { id = 14632, slot = "Legs",      name = "Necropile Leggings", dungeon = "Scholomance", boss = "6 Scholomance Mini-Bosses", where = LOC.SCHOLO },
            { id = 14631, slot = "Feet",      name = "Necropile Boots",    dungeon = "Scholomance", boss = "6 Scholomance Mini-Bosses", where = LOC.SCHOLO },
        },
    },
    {
        key = "set_deathbone", name = "Deathbone Guardian", armor = "Plate", faction = "Shared",
        tier = "Scholo", tierLabel = "Scholomance (Lv 56-60 · Plate)",
        note = "Drops from the 6 Scholomance mini-bosses.",
        pieces = {
            { id = 14624, slot = "Chest", name = "Deathbone Chestplate", dungeon = "Scholomance", boss = "6 Scholomance Mini-Bosses", where = LOC.SCHOLO },
            { id = 14622, slot = "Hands", name = "Deathbone Gauntlets",  dungeon = "Scholomance", boss = "6 Scholomance Mini-Bosses", where = LOC.SCHOLO },
            { id = 14620, slot = "Waist", name = "Deathbone Girdle",     dungeon = "Scholomance", boss = "6 Scholomance Mini-Bosses", where = LOC.SCHOLO },
            { id = 14623, slot = "Legs",  name = "Deathbone Legguards",  dungeon = "Scholomance", boss = "6 Scholomance Mini-Bosses", where = LOC.SCHOLO },
            { id = 14621, slot = "Feet",  name = "Deathbone Sabatons",   dungeon = "Scholomance", boss = "6 Scholomance Mini-Bosses", where = LOC.SCHOLO },
        },
    },
}

local function ownsItem(id)
    if not id then return false end
    if C_Item and C_Item.GetItemCount then
        local ok, n = pcall(C_Item.GetItemCount, id, true, false, true)
        if ok and n and n > 0 then return true end
    end
    if GetItemCount then
        local ok, n = pcall(GetItemCount, id, true)
        if ok and n and n > 0 then return true end
    end
    if IsEquippedItem then
        local ok, eq = pcall(IsEquippedItem, id)
        if ok and eq then return true end
    end
    return false
end

local function d2Location(npcKey)
    local faction = (UnitFactionGroup and UnitFactionGroup("player")) or "Horde"
    if npcKey == "mux" then return LOC.MUX end
    if npcKey == "anthion" then return LOC.ANTHION end
    if npcKey == "bodley" then return LOC.BODLEY end
    return (faction == "Alliance") and LOC.DELIANA or LOC.MOKVAR
end

function D.VisibleSets(includeAll)
    local faction = (UnitFactionGroup and UnitFactionGroup("player")) or "Horde"
    local _, pClass = nil, nil
    if UnitClass then _, pClass = UnitClass("player") end
    local out = {}
    for _, s in ipairs(D.SETS) do
        local fOk = (s.faction == "Shared" or s.faction == faction)
        local cOk = true
        if s.class and pClass then
            cOk = (s.class == pClass)
        elseif s.armor and pClass and ARMOR_CLASSES[s.armor] then
            cOk = ARMOR_CLASSES[s.armor][pClass] and true or false
        end
        if includeAll or (fOk and cOk) then
            out[#out + 1] = s
        end
    end
    return out
end

function D.SetProgress(setDef)
    local owned, total, pieces = 0, #setDef.pieces, {}
    for _, p in ipairs(setDef.pieces) do
        local have = ownsItem(p.id)
        local haveBase = p.reqItem and ownsItem(p.reqItem) or false
        if have then owned = owned + 1 end
        local e = setmetatable({}, { __index = p })
        e.isSetPiece = true
        e.setName = setDef.name
        e.owned = have
        e.haveBase = haveBase
        if setDef.tier == "D2" then
            e.where = d2Location(p.npcKey)
            e.state = have and "done" or (haveBase and "ready" or "prereq")
            local npc = e.where and e.where[4] or "Mokvar/Deliana"
            e.sourceText = string.format("%s (%s)", p.quest or "Tier 0.5 quest", npc)
            if not have and not haveBase and p.reqName then
                e.questNote = string.format("First get %s (%s). Then: %s", p.reqName, p.reqSource or "T0 drop", p.questNote or "")
            end
        else
            e.state = have and "done" or "ready"
            e.sourceText = string.format("%s · %s", p.dungeon or "Dungeon", p.boss or "Boss")
        end
        pieces[#pieces + 1] = e
    end
    return owned, total, pieces
end

-- Returns { [tier0ItemID] = reasonString } for the player's class's Tier 0 pieces
-- that haven't been upgraded to Tier 0.5 yet (consumed by Keep.lua to warn "DO NOT SELL!").
function D.Tier0UpgradeKeepItems()
    local out = {}
    for _, s in ipairs(D.VisibleSets(false)) do
        if s.tier == "D2" then
            for _, p in ipairs(s.pieces or {}) do
                if p.reqItem and not ownsItem(p.id) then
                    local qLabel = p.quest and (" — " .. p.quest) or ""
                    out[p.reqItem] = string.format("Tier 0.5 Upgrade%s: Needed to upgrade to %s!", qLabel, p.name or "Tier 0.5")
                end
            end
        end
    end
    return out
end

function D.SetTrackedSet(key, on)
    FP.db.dungeonSets = FP.db.dungeonSets or {}
    if key == "_autoT05" then
        FP.db.dungeonSets._hideAutoT05 = (not on) and true or nil
    else
        FP.db.dungeonSets[key] = on and true or nil
    end
    if FP.Goals then FP.Goals.Update() end
    D.Update()
end

-- t05 comes from FP.Attune.ActiveT05Step(): phase "pickup" (not in the log yet),
-- "objectives" (in the log, work left) or "turnin" (in the log and complete).
local T05_BADGE = {
    pickup     = "|cffffd240! Pick up:|r ",
    objectives = "|cffffd240T0.5 Quest:|r ",
    turnin     = "|cff33f29e? Turn in:|r ",
}
local T05_DEST_PREFIX = {
    pickup     = "|cffffd240Pick up from:|r ",
    objectives = "|cff6bb0ffGo to:|r ",
    turnin     = "|cff33f29eTurn in:|r ",
}
local T05_RAIL = { pickup = "ready", objectives = "active", turnin = "done" }

local function appendT05QuestRow(out, meta, t05)
    local e = t05.step
    local phase = t05.phase or "objectives"
    local qIdx = #out + 1
    out[qIdx] = (T05_BADGE[phase] or T05_BADGE.objectives) .. "|cffffffff" .. (e.title or "Tier 0.5 Upgrade") .. "|r"
    local subParts = {}
    if phase == "objectives" and t05.progress and t05.progress ~= "" then
        subParts[#subParts + 1] = t05.progress
    end
    if t05.destText then
        subParts[#subParts + 1] = (T05_DEST_PREFIX[phase] or T05_DEST_PREFIX.objectives) .. t05.destText
    end
    local eRef, destRef = e, t05.dest
    meta[qIdx] = {
        indent  = 8,
        rail    = T05_RAIL[phase] or "active",
        sub     = #subParts > 0 and table.concat(subParts, "\n") or nil,
        questID = t05.questID,
        click   = function()
            -- dest is in Attune's { zone, x, y, label } format: let Attune set the arrow.
            if destRef and destRef[2] and destRef[3] and FP.Attune and FP.Attune.WaypointTo then
                FP.Attune.WaypointTo(destRef, eRef.title or "Tier 0.5", eRef.dungeon)
            elseif FP.Attune and FP.Attune.Show then
                FP.Attune.Show("t05")
            end
        end,
        rightClick = function()
            if FP.Attune and FP.Attune.Show then FP.Attune.Show("t05") end
        end,
        tip     = string.format("Tier 0.5 Upgrade (%d/%d) — %s", t05.doneCount, t05.total, e.title or ""),
        tipBody = (t05.tipBody or "") .. (destRef and destRef[2] and destRef[3] and "\n|cffbcc3cfLeft-click to set a waypoint.|r" or "")
            .. (phase == "pickup" and "\n|cffbcc3cfRight-click to open the Tier 0.5 chain.|r"
                or "\n|cffbcc3cfRight-click to share or open the Tier 0.5 chain.|r"),
    }
end

function D.SetTrackerLines()
    local out, keys, meta = {}, {}, {}
    FP.db.dungeonSets = FP.db.dungeonSets or {}
    local shownT05 = (FP.db.attune and FP.db.attune.t05) and true or false
    -- The Tier 0.5 step (A.Steps over the whole chain: 200+ API calls) is only needed when
    -- something shows it: an incomplete tracked Tier 0/0.5 set, or the auto section, which
    -- appears while a Tier 0.5 quest is in the log.
    local t05
    if not shownT05 and FP.Attune and FP.Attune.ActiveT05Step then
        local wantT05 = false
        for _, setDef in ipairs(D.SETS) do
            if FP.db.dungeonSets[setDef.key] and (setDef.tier == "D1" or setDef.tier == "D2") then
                wantT05 = true
                break
            end
        end
        if not wantT05 and not FP.db.dungeonSets._hideAutoT05 then
            wantT05 = (not FP.Attune.T05QuestInLog) or FP.Attune.T05QuestInLog()
        end
        if wantT05 then t05 = FP.Attune.ActiveT05Step() end
    end
    for _, setDef in ipairs(D.SETS) do
        if FP.db.dungeonSets[setDef.key] then
            local owned, total, pieces = D.SetProgress(setDef)
            local hdrIdx = #out + 1
            keys[hdrIdx] = setDef.key
            meta[hdrIdx] = {
                section = true,
                progCur = owned,
                progMax = total,
                click = function() D.Show("sets") end,
                tip = setDef.name,
                tipBody = string.format("%s — %d/%d owned.\nClick to open Dungeon Sets (/ezgg sets).",
                    setDef.tierLabel or "Dungeon Set", owned, total),
            }
            local setIcon = (FP.Theme and FP.Theme.IconTag and FP.Theme.ICON)
                and (FP.Theme.IconTag(FP.Theme.ICON.SETS, 12) .. " ") or ""
            if owned == total then
                out[hdrIdx] = string.format("%s|cff33f29e%s: %d/%d complete!|r", setIcon, setDef.name, owned, total)
            else
                out[hdrIdx] = string.format("%s|cff33f29e%s|r  |cff9aa4b4%d/%d owned|r", setIcon, setDef.name, owned, total)
                if not shownT05 and t05 and t05.step and (setDef.tier == "D1" or setDef.tier == "D2") then
                    appendT05QuestRow(out, meta, t05)
                    shownT05 = true
                end
                for _, p in ipairs(pieces) do
                    if not p.owned then
                        local idx = #out + 1
                        local itemTitle = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(p.id)) or p.name
                        local tag
                        if setDef.tier == "D2" then
                            tag = p.haveBase and "|cff4de6c8Upgrade:|r " or "|cffffd240Need T0:|r "
                        else
                            tag = "|cff8a909e" .. p.slot .. ":|r "
                        end
                        out[idx] = tag .. itemTitle
                        local subText
                        if setDef.tier == "D2" then
                            local dest = p.where
                            local zStr = dest and formatZone(dest, false) or ""
                            if p.haveBase then
                                subText = string.format("|cffb894ff%s|r · %s", p.quest or "Upgrade quest", zStr)
                            else
                                subText = string.format("|cff9aa4b4Get %s (%s)|r", p.reqName or "T0", p.reqSource or "dungeon")
                            end
                        else
                            local dc = DG_COLOR[p.dungeon] or "|cff6bb0ff"
                            subText = string.format("%s%s|r |cff646c7a·|r |cffc8d0dc%s|r", dc, p.dungeon or "", p.boss or "")
                        end
                        local pRef = p
                        local pRail = (setDef.tier == "D2" and (p.haveBase and "done" or "active")) or "ready"
                        meta[idx] = {
                            indent = 8,
                            rail = pRail,
                            sub = subText,
                            itemID = p.id,
                            click = function()
                                if pRef.where and pRef.where[2] and pRef.where[3] then
                                    D.Waypoint(pRef.where, itemTitle, false)
                                else
                                    D.Show("sets")
                                end
                            end,
                            rightClick = function() D.Show("sets") end,
                            tip = itemTitle,
                            tipBody = (p.sourceText or "") .. (p.questNote and ("\n" .. p.questNote) or "")
                                .. "\n|cff8a909eLeft-click: set arrow  ·  Right-click: open Dungeon Sets.|r",
                        }
                    end
                end
            end
        end
    end

    -- Auto-populate a compact Tier 0.5 Set Quest section whenever you pick up an active
    -- Tier 0.5 upgrade quest (even if you haven't manually pinned Dungeon Sets or Attunements!).
    if not shownT05 and t05 and t05.step and not FP.db.dungeonSets._hideAutoT05 then
        local _, pClass = nil, nil
        if UnitClass then _, pClass = UnitClass("player") end
        local setTitle = "Dungeon Set 2 (Tier 0.5)"
        if pClass then
            for _, setDef in ipairs(D.SETS) do
                if setDef.tier == "D2" and setDef.class == pClass then
                    setTitle = setDef.name .. " (Tier 0.5)"
                    break
                end
            end
        end
        local setIcon = (FP.Theme and FP.Theme.IconTag and FP.Theme.ICON)
            and (FP.Theme.IconTag(FP.Theme.ICON.SETS, 12) .. " ") or ""
        local hdrIdx = #out + 1
        keys[hdrIdx] = "_autoT05"
        out[hdrIdx] = string.format("%s|cffb894ff%s|r  |cff9aa4b4%d/%d steps|r", setIcon, setTitle, t05.doneCount, t05.total)
        meta[hdrIdx] = {
            section = true,
            progCur = t05.doneCount,
            progMax = t05.total,
            click   = function() if FP.Attune and FP.Attune.Show then FP.Attune.Show("t05") else D.Show("sets") end end,
            tip     = setTitle,
            tipBody = "Auto-shown because you have an active Tier 0.5 upgrade quest in your Quest Log.\nClick to open the full Tier 0.5 chain (/ezgg t05) or click x to hide.",
        }
        appendT05QuestRow(out, meta, t05)
    end

    return out, keys, meta
end

renderSets = function()
    arrowsBtn:Hide()
    entranceBtn:Hide()
    if t05ChainBtn then t05ChainBtn:Show() end
    trackBox:Hide()
    otherBox:Show()
    if shareBtn then shareBtn:Hide() end
    local hideDone = FP.db.dungeonHideDone and true or false
    hideDoneBox:SetChecked(hideDone)
    otherBox:SetChecked(showOtherFaction)

    local sets = D.VisibleSets(showOtherFaction)
    local totalOwned, totalPieces, pinnedCount = 0, 0, 0
    FP.db.dungeonSets = FP.db.dungeonSets or {}
    local display = {}
    D._collapsedSets = D._collapsedSets or {}

    for _, setDef in ipairs(sets) do
        local owned, total, pieces = D.SetProgress(setDef)
        totalOwned = totalOwned + owned
        totalPieces = totalPieces + total
        if FP.db.dungeonSets[setDef.key] then pinnedCount = pinnedCount + 1 end
        display[#display + 1] = {
            isSetHeader = true, set = setDef, owned = owned, total = total,
            pinned = FP.db.dungeonSets[setDef.key] and true or false,
            collapsed = D._collapsedSets[setDef.key] and true or false,
        }
        if not D._collapsedSets[setDef.key] then
            for _, p in ipairs(pieces) do
                if not (hideDone and p.owned) then
                    display[#display + 1] = p
                end
            end
        end
    end

    local _, pClass = nil, nil
    if UnitClass then _, pClass = UnitClass("player") end
    local clsLabel = pClass and (pClass:sub(1, 1) .. pClass:sub(2):lower()) or "All"
    summaryText:SetText(string.format("|cffffffffLv 52-60 Dungeon Sets|r |cff8a909e(%s · %d sets)|r  —  |cff33f29e%d|r/%d pieces owned  ·  |cff6bb0ff%d|r pinned to tracker",
        showOtherFaction and "All classes" or clsLabel, #sets, totalOwned, totalPieces, pinnedCount))
    skillBar:SetProgress(totalOwned, math.max(totalPieces, 1))

    local y = 0
    for i, e in ipairs(display) do
        local r = getRow(i)
        r.quest = e
        r.preBar:SetShown(e.isSetPiece and true or false)
        if r.preBar and e.isSetPiece then
            r.preBar:SetColorTexture(0.20, 0.95, 0.62, 0.35)
        end
        if r.div then
            local nxt = display[i + 1]
            r.div:SetShown(not (nxt and nxt.isSetPiece))
        end

        if e.isSetHeader then
            local s = e.set
            r.state:ClearAllPoints()
            r.state:SetPoint("TOPLEFT", 8, -8)
            r.state:SetText(e.collapsed and "|cff8a909e[+]|r" or "|cff33f29e[-]|r")

            r.title:ClearAllPoints()
            r.title:SetPoint("TOPLEFT", 36, -6)
            r.title:SetWidth(360)
            local ctag = s.class and (" " .. (CLASS_TAG[s.class] or ("[" .. s.class .. "]"))) or ""
            local ttag = string.format(" |cff8a909e[%s]|r", s.tierLabel or s.tier or "Set")
            r.title:SetText(string.format("|cff33f29e%s|r%s%s", s.name, ctag, ttag))

            r.where:SetText(string.format("|cffffffff%d/%d|r |cff8a909eowned|r", e.owned, e.total))
            r.where:ClearAllPoints()
            r.where:SetPoint("TOPRIGHT", -92, -7)

            r.sub:SetWidth(WIDTH - 120)
            r.sub:SetText("|cff8a909e" .. (s.note or "") .. "|r")

            if r.pinBtn then
                r.pinBtn._attKey = nil
                r.pinBtn._setKey = s.key
                r.pinBtn:SetText(e.pinned and "|cff33f29eTracked|r" or "Track")
                r.pinBtn:Show()
            end

            local titleH = r.title.GetStringHeight and r.title:GetStringHeight() or 14
            r.sub:ClearAllPoints()
            r.sub:SetPoint("TOPLEFT", 36, -(6 + titleH + 2))
            local subH = r.sub.GetStringHeight and r.sub:GetStringHeight() or 12
            local rowH = math.max(38, 6 + titleH + 2 + subH + 6)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, y)
            r:SetHeight(rowH)
            y = y - rowH
            r:SetAlpha(1)
            r:Show()
        else
            if r.pinBtn then r.pinBtn:Hide() end
            r.where:ClearAllPoints()
            r.where:SetPoint("TOPRIGHT", -8, -7)

            r.state:ClearAllPoints()
            r.state:SetPoint("TOPLEFT", 26, -7)
            local badge, alpha
            if e.owned then
                badge, alpha = "|cff33f29eOwned|r", 0.42
            elseif e.haveBase then
                badge, alpha = "|cff4de6c8Upgrade|r", 1.00
            elseif e.reqItem then
                badge, alpha = "|cffffd240Need T0|r", 0.94
            else
                badge, alpha = "|cffffffffNeed|r", 1.00
            end
            r.state:SetText(badge)

            r.title:ClearAllPoints()
            r.title:SetPoint("TOPLEFT", 86, -6)
            r.title:SetWidth(296)
            local icon = (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(e.id))
                or (GetItemIcon and GetItemIcon(e.id))
            local iconTag = icon and ("|T" .. icon .. ":14|t ") or ""
            local itemName = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(e.id)) or e.name
            r.title:SetText(string.format("%s%s |cff7c8594(%s)|r", iconTag, itemName, e.slot or ""))

            if e.reqItem then
                local dest = e.where
                local npc = dest and dest[4] or "Mokvar / Deliana"
                r.where:SetText("|cffb894ff" .. (e.quest or "Upgrade Quest") .. "|r\n|cffe2e7f0" .. npc .. "|r · " .. formatZone(dest, true))
                if e.owned then
                    r.sub:SetText("|cff33f29eUpgraded & owned|r")
                elseif e.haveBase then
                    r.sub:SetText("|cff4de6c8You have " .. (e.reqName or "Tier 0 piece") .. "!|r " .. (e.questNote or ""))
                else
                    r.sub:SetText("|cffffd240Needs:|r " .. (e.reqName or "Tier 0") .. " |cff8a909e(" .. (e.reqSource or "") .. ")|r")
                end
            else
                local dc = DG_COLOR[e.dungeon] or "|cff6bb0ff"
                r.where:SetText("|cffe2e7f0" .. (e.boss or "") .. "|r\n" .. dc .. (e.dungeon or "") .. "|r")
                r.sub:SetText(e.boe and "|cff4de6c8BoE trash drop — also tradable / available on the Auction House.|r"
                    or "|cff8a909eClick row to set a map arrow to the dungeon entrance.|r")
            end

            r.sub:SetWidth(WIDTH - 146)
            local titleH = r.title.GetStringHeight and r.title:GetStringHeight() or 14
            local whereH = r.where.GetStringHeight and r.where:GetStringHeight() or 14
            local topH = math.max(titleH, whereH, 14)
            r.sub:ClearAllPoints()
            r.sub:SetPoint("TOPLEFT", 86, -(6 + topH + 3))
            local subH = r.sub.GetStringHeight and r.sub:GetStringHeight() or 12
            local rowH = math.max(38, 6 + topH + 3 + subH + 6)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, y)
            r:SetHeight(rowH)
            y = y - rowH
            r:SetAlpha(alpha)
            r:Show()
        end
    end
    for i = #display + 1, #rows do
        rows[i]:Hide()
        rows[i].quest = nil
        if rows[i].pinBtn then rows[i].pinBtn:Hide() end
    end
    content:SetHeight(math.max(-y, 1))
end

renderAttunements = function()
    arrowsBtn:Hide()
    entranceBtn:Hide()
    trackBox:Hide()
    otherBox:Hide()
    if shareBtn then shareBtn:Hide() end
    local A = FP.Attune
    if not (A and A.LIST) then
        summaryText:SetText("|cffff8040Attunements module isn't loaded.|r")
        return
    end
    local hideDone = FP.db.dungeonHideDone and true or false
    hideDoneBox:SetChecked(hideDone)
    FP.db.attune = FP.db.attune or {}
    D._collapsedAttune = D._collapsedAttune or {}

    local totalDone, totalSteps, pinnedCount, totalXP = 0, 0, 0, 0
    local display = {}
    local attList = (A.VisibleList and A.VisibleList()) or A.LIST
    for _, att in ipairs(attList) do
        local done, total, _, steps, xpLeft = A.Summary(att)
        totalDone = totalDone + done
        totalSteps = totalSteps + total
        totalXP = totalXP + (xpLeft or 0)
        local pinned = FP.db.attune[att.key] and true or false
        if pinned then pinnedCount = pinnedCount + 1 end
        local collapsed = D._collapsedAttune[att.key] and true or false
        display[#display + 1] = {
            isAttHeader = true, att = att, done = done, total = total,
            xpLeft = xpLeft or 0, pinned = pinned, collapsed = collapsed,
        }
        if not collapsed then
            local stepNum = 0
            for _, s in ipairs(steps) do
                if not s.optional then stepNum = stepNum + 1 end
                if not (hideDone and s.state == "done") then
                    display[#display + 1] = { isAttStep = true, att = att, step = s, num = stepNum }
                end
            end
        end
    end

    local faction = (UnitFactionGroup and UnitFactionGroup("player")) or "Horde"
    local xpStr = totalXP > 0 and ("  ·  |cffb48eff" .. formatNum(totalXP) .. " XP|r left") or ""
    local attNames = {}
    for _, att in ipairs(attList) do attNames[#attNames + 1] = att.name end
    summaryText:SetText(string.format("|cffffffffAttunements|r |cff8a909e(%s · %s)|r  —  |cff33f29e%d|r/%d steps%s%s",
        faction, #attNames > 0 and table.concat(attNames, ", ") or "None", totalDone, totalSteps, xpStr,
        pinnedCount > 0 and string.format("  ·  |cff33f29e%d on tracker|r", pinnedCount) or ""))
    skillBar:SetProgress(totalDone, math.max(totalSteps, 1))

    local ATT_STATE = {
        done   = { "|cff33f29eDone|r",    0.45 },
        active = { "|cffffd200In log|r",  1.00 },
        ready  = { "|cffffffffNext|r",    1.00 },
        level  = { "|cffff8040Lvl %d|r",  0.80 },
        later  = { "|cff7a8290Later|r",   0.65 },
    }
    local y = 0
    for i, e in ipairs(display) do
        local r = getRow(i)
        if r.preBar then r.preBar:Hide() end
        if e.isAttHeader then
            local att = e.att
            r.quest = {
                isAttHeader = true,
                att = att,
                done = e.done,
                total = e.total,
                xpLeft = e.xpLeft,
                onClick = function()
                    D._collapsedAttune[att.key] = not D._collapsedAttune[att.key]
                    D.Update()
                end,
            }
            if r.pinBtn then
                r.pinBtn._setKey = nil
                r.pinBtn._attKey = att.key
                r.pinBtn:SetText(e.pinned and "|cff33f29eTracked|r" or "Track")
                r.pinBtn:Show()
            end

            local arrow = e.collapsed and "|cff8a909e[+]|r" or "|cff33f29e[-]|r"
            r.state:ClearAllPoints()
            r.state:SetPoint("TOPLEFT", 8, -9)
            r.state:SetText(arrow .. " |cffc95bffRaid|r")
            r.title:ClearAllPoints()
            r.title:SetPoint("TOPLEFT", 70, -8)
            r.title:SetWidth(420)
            local xTag = e.xpLeft > 0 and ("  |cffb48eff· " .. formatNum(e.xpLeft) .. " XP|r") or ""
            r.title:SetText(string.format("|cff33f29e%s|r  |cffffffff%d/%d|r%s", att.name, e.done, e.total, xTag))
            r.where:ClearAllPoints()
            r.where:SetPoint("TOPRIGHT", -92, -7)
            r.where:SetText("")
            r.sub:SetWidth(WIDTH - 164)
            r.sub:ClearAllPoints()
            r.sub:SetPoint("TOPLEFT", 70, -24)
            r.sub:SetText("|cff8a909eReward:|r |cffd6dde8" .. (att.reward or "") .. "|r")
            local rowH = 44
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, y)
            r:SetHeight(rowH)
            y = y - rowH
            r:SetAlpha(1)
            r:Show()
        else
            if r.pinBtn then r.pinBtn:Hide() end
            local s = e.step
            local st = ATT_STATE[s.state] or ATT_STATE.later
            r.quest = {
                id = s.active or (s.quests and s.quests[1]), title = s.title, todo = s.todo, progress = s.progress,
                where = s.where, turnin = s.turnin, state = s.state, complete = s.complete,
                min = s.level, note = s.note,
                onClick = function() A.Waypoint(s) end,
            }
            r.state:ClearAllPoints()
            r.state:SetPoint("TOPLEFT", 18, -7)
            local inDungeonTurnIn = s.turnin and s.turnin[2] == nil
            if s.state == "active" and s.complete and not (inDungeonTurnIn and not s.progress) then
                r.state:SetText("|cff33f29eTurn in|r")
            else
                r.state:SetText(st[1]:format(s.level or 60))
            end
            r.title:ClearAllPoints()
            r.title:SetPoint("TOPLEFT", 84, -6)
            r.title:SetWidth(298)
            local nTag = s.optional and "|cffffd240[Optional]|r " or string.format("|cff7c8594%d.|r ", e.num)
            r.title:SetText(nTag .. s.title)

            r.where:ClearAllPoints()
            r.where:SetPoint("TOPRIGHT", -8, -7)

            local dest = (s.state == "active" and s.complete and s.turnin) or s.where
            if dest and dest[1] then
                local npc = dest[4]
                local ztxt = formatZone(dest, true)
                r.where:SetText(npc and ("|cffe2e7f0" .. npc .. "|r\n" .. ztxt) or ztxt)
            elseif s.dungeon then
                r.where:SetText("|cff38bdf8" .. s.dungeon .. "|r")
            else
                r.where:SetText("")
            end

            local detail = s.progress and ("|cff33f29e" .. s.progress .. "|r") or (s.todo or "")
            if s.xp and s.xp > 0 then
                detail = "|cffb48eff" .. formatNum(s.xp) .. " XP|r |cff646c7a·|r " .. detail
            end
            r.sub:SetWidth(WIDTH - 146)
            r.sub:SetText(detail)
            local titleH = r.title.GetStringHeight and r.title:GetStringHeight() or 14
            local whereH = r.where.GetStringHeight and r.where:GetStringHeight() or 14
            local topH = math.max(titleH, whereH, 14)
            r.sub:ClearAllPoints()
            r.sub:SetPoint("TOPLEFT", 84, -(6 + topH + 3))
            local subH = r.sub.GetStringHeight and r.sub:GetStringHeight() or 12
            local rowH = math.max(38, 6 + topH + 3 + subH + 7)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, y)
            r:SetHeight(rowH)
            y = y - rowH
            r:SetAlpha(st[2])
            r:Show()
        end
    end
    for i = #display + 1, #rows do
        rows[i]:Hide()
        rows[i].quest = nil
        if rows[i].pinBtn then rows[i].pinBtn:Hide() end
    end
    content:SetHeight(math.max(-y, 1))
end

function D.Show(key)
    if key then selectedKey = key elseif not selectedKey then selectedKey = defaultDungeonKey() end
    if not win then build() end
    win:Show()
    D.Update()
end

function D.Toggle(key)
    if key then selectedKey = key elseif not selectedKey then selectedKey = defaultDungeonKey() end
    if not win then build() end
    if win:IsShown() then
        win:Hide()
    else
        win:Show()
        D.Update()
    end
end

-- Quest IDs in the log, sorted: QUEST_LOG_UPDATE fires on every objective tick, but the
-- sidebar counts only change when quests enter or leave the log. nil = can't tell.
local function questLogSignature()
    local QL = C_QuestLog
    if not (QL and QL.GetNumQuestLogEntries and QL.GetInfo) then return nil end
    local ok, n = pcall(QL.GetNumQuestLogEntries)
    if not ok or type(n) ~= "number" then return nil end
    local ids = {}
    for i = 1, n do
        local okI, info = pcall(QL.GetInfo, i)
        local qid = okI and type(info) == "table" and not info.isHeader and info.questID
        if qid then ids[#ids + 1] = qid end
    end
    table.sort(ids)
    return table.concat(ids, ",")
end

local lastLogSig
local SUMMARY_EVENTS = { QUEST_ACCEPTED = true, QUEST_TURNED_IN = true, QUEST_REMOVED = true, PLAYER_LEVEL_UP = true }
local function invalidateSummaries(event)
    if event == "QUEST_LOG_UPDATE" then
        local sig = questLogSignature()
        if sig and sig == lastLogSig then return end
        lastLogSig = sig
    elseif not SUMMARY_EVENTS[event] then
        return
    end
    summaryCache = {}
end

-- Goals.lua rebuilds the tracker itself (shared "goals" debounce) on quest-log and bag
-- events; level-ups and gear changes (owned set pieces) need a nudge when something's tracked.
local GOALS_WATCHES = { QUEST_LOG_UPDATE = true, QUEST_ACCEPTED = true, QUEST_TURNED_IN = true, QUEST_REMOVED = true, BAG_UPDATE_DELAYED = true }
local function soon(event)
    invalidateSummaries(event)
    if win and win:IsShown() then
        FP:Schedule("dungeons", 0.4, function()
            if win and win:IsShown() then D.Update() end
        end)
    end
    if GOALS_WATCHES[event] or not (FP.Goals and FP.Goals.Update) then return end
    local tracked = (FP.db and FP.db.dungeons and next(FP.db.dungeons))
        or (FP.db and FP.db.dungeonSets and next(FP.db.dungeonSets))
    if tracked then FP:Schedule("goals", 0.5, FP.Goals.Update) end
end
for _, ev in ipairs({ "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED", "PLAYER_LEVEL_UP", "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED" }) do
    FP:On(ev, soon)
end
