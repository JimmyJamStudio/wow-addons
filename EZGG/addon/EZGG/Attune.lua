-- EZGG: attunement tracker (/ezgg attune)
-- Steps are quest IDs, so progress comes from the game itself
-- (C_QuestLog.IsQuestFlaggedCompleted), not from guesses.
--
-- Source for every quest ID, NPC, coordinate, level, XP, and objective:
-- QuestieDB's WoW Forever data (verified against QuestieDB v1.1.11).
-- If QuestieDB is installed, the add-on also checks each quest's name and level
-- against it at runtime and flags any mismatch.
local _, FP = ...
local A = {}
FP.Attune = A

-- Zones: { areaID, name, color } — matches Dungeons.lua's color-coded zone palette.
local Z = {
    BADLANDS     = { 3,    "Badlands",             "|cfff97316" },
    ORGRIMMAR    = { 1637, "Orgrimmar",            "|cfff87171" },
    DESOLACE     = { 405,  "Desolace",             "|cffe5a95c" },
    WPL          = { 28,   "Western Plaguelands",  "|cffc084fc" },
    DUSTWALLOW   = { 15,   "Dustwallow Marsh",     "|cff60a5fa" },
    WINTERSPRING = { 618,  "Winterspring",         "|cff67e8f9" },
    SWAMP        = { 8,    "Swamp of Sorrows",     "|cff4ade80" },
    TANARIS      = { 440,  "Tanaris",              "|cfffbbf24" },
    WETLANDS     = { 11,   "Wetlands",             "|cff2dd4bf" },
    BURNING      = { 46,   "Burning Steppes",      "|cfff97316" },
    REDRIDGE     = { 44,   "Redridge Mountains",   "|cfffb923c" },
    STORMWIND    = { 1519, "Stormwind City",       "|cff60a5fa" },
    IRONFORGE    = { 1537, "Ironforge",            "|cff60a5fa" },
    EPL          = { 139,  "Eastern Plaguelands",  "|cffc084fc" },
    SILITHUS     = { 1377, "Silithus",             "|cfffbbf24" },
    STRANGLETHORN= { 33,   "Stranglethorn Vale",   "|cff4ade80" },
    FERALAS      = { 357,  "Feralas",              "|cff4ade80" },
    BRM          = { 25,   "Blackrock Mountain",   "|cfff97316" },
    BRS          = { 1583, "Blackrock Spire",      "|cff38bdf8" },
    BRD          = { 1584, "Blackrock Depths",     "|cff38bdf8" },
    STRAT        = { 2017, "Stratholme",           "|cff38bdf8" },
    SCHOLO       = { 2057, "Scholomance",          "|cff38bdf8" },
    DM           = { 2557, "Dire Maul",            "|cff38bdf8" },
}

-- Verified { questLevel, baseXP } from QuestieDB's WoW Forever 1.60.1 tables.
-- Live GetQuestLogRewardXP(id) overrides these whenever the quest is in your log.
local QUEST_XP = {
    [4182]  = { 54, 5450 }, [4183]  = { 54, 4100 }, [4184]  = { 54, 4100 },
    [4185]  = { 54,  540 }, [4186]  = { 54, 5450 }, [4223]  = { 54,  540 },
    [4224]  = { 54,  540 }, [4241]  = { 54, 5450 }, [4242]  = { 54, 5450 },
    [4264]  = { 58, 6200 }, [4282]  = { 58, 6200 }, [4322]  = { 58, 7750 },
    [4742]  = { 60, 8300 }, [4743]  = { 60, 9950 }, [4903]  = { 60, 8300 },
    [4941]  = { 60, 6600 }, [4974]  = { 60, 9950 }, [6402]  = { 60,  660 },
    [6403]  = { 60, 9950 }, [6501]  = { 60, 6600 }, [6502]  = { 60, 8300 },
    [6566]  = { 60,  660 }, [6567]  = { 60, 3300 }, [6568]  = { 60, 4950 },
    [6569]  = { 60, 6600 }, [6570]  = { 60, 4950 }, [6582]  = { 60, 6600 },
    [6583]  = { 60, 6600 }, [6584]  = { 60, 6600 }, [6585]  = { 60, 6600 },
    [6601]  = { 60, 4950 }, [6602]  = { 60, 9950 }, [7761]  = { 60, 6600 },
    [7848]  = { 60, 6600 }, [99435] = { 60, 9950 },
}

local function formatNum(n)
    n = math.floor((n or 0) + 0.5)
    local s = tostring(n)
    return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

local function formatZone(w, includeCoords)
    if not (w and w[1]) then return "" end
    local z, x, y = w[1], w[2], w[3]
    local out = string.format("%s%s|r", z[3] or "|cffd6e0ec", z[2] or "?")
    if includeCoords and x and y then
        out = out .. string.format(" |cffb4c0d0(%.0f, %.0f)|r", x, y)
    end
    return out
end

local function formatWhereLine(w, includeCoords)
    if not (w and w[1]) then return nil end
    local npc = w[4]
    local ztxt = formatZone(w, includeCoords)
    if npc and npc ~= "" then
        return "|cffe4ebf5" .. npc .. "|r · " .. ztxt
    end
    return ztxt
end

local function formatTurnIn(e, includeCoords)
    local dest = e.turnin or e.where
    if not (dest and dest[1]) then return nil end
    local line = formatWhereLine(dest, includeCoords)
    if not line then return nil end
    if e.turnin then
        return "|cff9eb2ccTurn in:|r " .. line
    end
    return "|cff9eb2ccReturn to|r " .. line
end

-- Helper: builds the full 24-step Dungeon Set 2 (Tier 0.5) upgrade chain for Horde or Alliance.
-- Every quest ID verified against WoW: Forever 1.60.1 QuestieDB (8905..9020).
local function buildTier05(faction)
    local isHorde = (faction == "Horde")
    local rep = isHorde
        and { Z.ORGRIMMAR, 34.8, 38.2, "Mokvar, Grommash Hold" }
        or  { Z.IRONFORGE, 44.2, 52.0, "Deliana, The High Seat" }
    local mux     = { Z.TANARIS, 52.4, 27.2, "Mux Manascrambler, Gadgetzan" }
    local anthion = { Z.EPL, 28.2, 11.4, "Anthion Harmon, outside Stratholme" }
    -- Blackrock Mountain has no zone map of its own (AreaID 25 isn't in FP.ZONES and
    -- MapForArea can't resolve it), so point at the mountain on the Burning Steppes map,
    -- the same spot Dungeons.lua's LOC.BODLEY uses.
    local bodley  = { Z.BURNING, 29.4, 38.3, "Bodley (ghost), inside Blackrock Mountain" }
    local falrin  = { Z.DM, nil, nil, "Falrin Treeshaper", "Dire Maul Library (North/West)" }
    return {
        { quests = isHorde and { 8913, 8914, 8915, 8916, 8917, 8918, 8919, 8920 } or { 8905, 8906, 8907, 8908, 8909, 8910, 8911, 8912 },
          title = "An Earnest Proposition (Bracers Upgrade)", level = 58,
          where = rep,
          farm = isHorde
              and { Z.SILITHUS, 51.0, 42.0, "Silithus scorpids & spiders (15 Venom Samples)" }
              or  { Z.WINTERSPRING, 58.0, 42.0, "Winterspring bears & owls (15 Blood Samples)" },
          todo = isHorde
              and "Farm 15 Silithus Venom Samples in Silithus, then bring your Tier 0 Bracers + 20g to Mokvar in Grommash Hold, Orgrimmar."
              or  "Farm 15 Winterspring Blood Samples in Winterspring, then bring your Tier 0 Bracers + 20g to Deliana in Ironforge.",
          note = "Upgrades your Tier 0 Bracers to Tier 0.5! EZGG auto-marks your un-upgraded Tier 0 pieces DO NOT SELL." },
        { quests = isHorde and { 8923 } or { 8922 },
          title = "A Supernatural Device", level = 58,
          where = rep, turnin = mux,
          todo = "Deliver the sealed container to Mux Manascrambler in Gadgetzan, Tanaris." },
        { quests = { 8921 },
          title = "The Ectoplasmic Distiller", level = 58,
          where = mux,
          todo = "Bring Mux 1 Delicate Arcanite Converter, 4 Greater Eternal Essence, 10 Stonescale Oil, 25 Volcanic Ash (Burning Steppes), and 40g.",
          note = "KEEP the Ectoplasmic Distiller (auto-protected by EZGG) for the next step." },
        { quests = { 8924 },
          title = "Hunting for Ectoplasm", level = 58,
          where = mux,
          todo = "Use the Ectoplasmic Distiller near ghosts to gather 12 Scorched (Silithus), 12 Frozen (Winterspring), and 12 Stable (Eastern Plaguelands) Ectoplasm." },
        { quests = { 8925 },
          title = "A Portable Power Source", level = 58,
          where = { Z.BURNING, 40.0, 56.0, "Magma Lord Bokk, Burning Steppes" }, turnin = mux,
          todo = "Kill Magma Lord Bokk in Burning Steppes for his Magma Core and return to Mux in Gadgetzan." },
        { quests = { 8928 },
          title = "A Shifty Merchant", level = 58,
          where = { Z.STRANGLETHORN, 27.0, 77.2, "Krazek / Booty Bay" }, turnin = mux,
          todo = "Bring Mux a Goblin Rocket Fuel (or purchase the component in Booty Bay) to finish building the Extra-Dimensional Ghost Revealer.",
          note = "DO NOT SELL the Extra-Dimensional Ghost Revealer! You need it for Anthion & Bodley across the rest of the chain." },
        { quests = isHorde and { 8978 } or { 8977 },
          title = isHorde and "Return to Mokvar" or "Return to Deliana", level = 58,
          where = mux, turnin = rep,
          todo = "Bring the Extra-Dimensional Ghost Revealer back to " .. (isHorde and "Mokvar in Orgrimmar." or "Deliana in Ironforge.") },
        { quests = { 8926, 8927, 8931, 8932, 8933, 8934, 8935, 8936, 8937, 8938, 8939, 8940, 8941, 8942, 8943, 8944 },
          title = "Just Compensation (Gloves & Belt Upgrade)", level = 58,
          where = rep,
          todo = "Turn in your Tier 0 Gloves and Tier 0 Belt to upgrade both pieces to Tier 0.5!" },
        { quests = isHorde and { 8930 } or { 8929 },
          title = "In Search of Anthion", level = 58,
          where = rep, turnin = anthion,
          todo = "Travel to the Stratholme entrance in Eastern Plaguelands and use the Extra-Dimensional Ghost Revealer to speak with Anthion Harmon's ghost." },
        { quests = { 8945 },
          title = "Dead Man's Plea (45-Min Baron Run)", level = 58, dungeon = "Stratholme",
          where = anthion,
          todo = "Enter Stratholme (Service Entrance) and kill Baron Rivendare within 45 minutes to save Ysida Harmon before she is executed." },
        { quests = { 8946 },
          title = "Proof of Life", level = 58, dungeon = "Stratholme",
          where = { Z.STRAT, nil, nil, "Ysida Harmon", "Inside Stratholme (Baron courtyard)" }, turnin = anthion,
          todo = "Speak with Ysida Harmon after saving her in Stratholme, then return to Anthion Harmon outside." },
        { quests = { 8947 },
          title = "Anthion's Strange Request", level = 58,
          where = anthion,
          todo = "Bring Anthion 3 Dark Iron Bars, 20 Enchanted Leather, 3 Mooncloth, and 4 Cured Rugged Hides." },
        { quests = { 8948 },
          title = "Anthion's Old Friend", level = 58, dungeon = "Dire Maul",
          where = anthion, turnin = falrin,
          todo = "Deliver Anthion's note to Falrin Treeshaper inside the Dire Maul Library." },
        { quests = { 8949 },
          title = "Falrin's Vendetta", level = 58, dungeon = "Dire Maul",
          where = falrin,
          todo = "Collect 25 Ogre Warbeads from Gordok ogres in Dire Maul North/West and return to Falrin." },
        { quests = { 8950 },
          title = "The Instigator's Enchantment", level = 58, dungeon = "Dire Maul",
          where = falrin,
          todo = "Obtain the Jeweled Amulet / Banner materials for Falrin to forge the Banner of Provocation.",
          note = "DO NOT SELL the Banner of Provocation! You need it for the BRD Arena fight next." },
        { quests = { 9015 },
          title = "The Challenge (Theldren in BRD Arena)", level = 58, dungeon = "Blackrock Depths",
          where = { Z.BRD, nil, nil, "Ring of Law Arena", "Blackrock Depths" }, turnin = anthion,
          todo = "Plant the Banner of Provocation in the center of BRD's Ring of Law as Grimstone sentences you, defeat Theldren's team, loot the Top Piece of Lord Valthalak's Amulet, and return to Anthion.",
          note = "DO NOT SELL the Top Piece of Lord Valthalak's Amulet! Needed later to summon Lord Valthalak in UBRS." },
        { quests = { 8951, 8952, 8953, 8954, 8955, 8956, 8957, 8958, 8959, 9016, 9017, 9018, 9019, 9020 },
          title = "Anthion's Parting Words (Boots, Legs & Shoulders)", level = 58,
          where = anthion, turnin = rep,
          todo = "Return to " .. (isHorde and "Mokvar" or "Deliana") .. " with your Tier 0 Boots, Legs, and Shoulders to upgrade all 3 pieces to Tier 0.5!" },
        { quests = { 8960 },
          title = "Bodley's Unfortunate Fate", level = 58,
          where = rep, turnin = bodley,
          todo = "Inside Blackrock Mountain (on the upper balcony near the BRS entrance), use the Extra-Dimensional Ghost Revealer to speak with Bodley's ghost." },
        { quests = { 8961 },
          title = "Three Kings of Flame", level = 58, dungeon = "BRD / UBRS",
          where = bodley,
          todo = "Bring Bodley the Incendicite of Incendius (BRD), Ember of Emberseer (UBRS), Ash of Asharell (Silithus), and a Hallowed Brazier (Argent Dawn vendor)." },
        { quests = { 8962, 8963, 8964, 8965 },
          title = "Components of Importance", level = 58,
          where = bodley,
          todo = "Bring Bodley the requested dungeon/trade components to craft your first Brazier of Beckoning.",
          note = "DO NOT SELL the Brazier of Beckoning — needed to summon the next boss!" },
        { quests = { 8966, 8967, 8968, 8969 },
          title = "The Left Piece of Lord Valthalak's Amulet", level = 58, dungeon = "Scholo / LBRS / DM / Strat",
          where = bodley,
          todo = "Use your Brazier of Beckoning to summon and defeat the assigned Tier 0.5 boss (Kormok, Mor Grayhoof, Isalien, or Jarien & Sothos) and loot the Left Piece of Lord Valthalak's Amulet.",
          note = "DO NOT SELL the Left Piece of Lord Valthalak's Amulet!" },
        { quests = { 8970 },
          title = "I See Alcaz Island In Your Future...", level = 58,
          where = { Z.DUSTWALLOW, 77.0, 17.0, "Alcaz Island, Dustwallow Marsh" }, turnin = bodley,
          todo = "Gather 20 Bloodkelp from the Strashaz naga on Alcaz Island (bring a group) and return to Bodley." },
        { quests = { 8985, 8986, 8987, 8988 },
          title = "More Components of Importance", level = 58,
          where = bodley,
          todo = "Bring Bodley the second set of components to craft your next Brazier of Beckoning." },
        { quests = { 8989, 8990, 8991, 8992 },
          title = "The Right Piece of Lord Valthalak's Amulet", level = 58, dungeon = "Scholo / LBRS / DM / Strat",
          where = bodley,
          todo = "Use your Brazier of Beckoning to summon and defeat the second assigned Tier 0.5 boss and loot the Right Piece of Lord Valthalak's Amulet.",
          note = "DO NOT SELL the Right Piece of Lord Valthalak's Amulet!" },
        { quests = { 8994 },
          title = "Final Preparations", level = 58, dungeon = "LBRS / UBRS",
          where = bodley,
          todo = "Bring Bodley 40 Blackrock Bracers (from Blackrock Spire orcs) and 1 Flask of Supreme Power to assemble Lord Valthalak's Amulet." },
        { quests = { 8995 },
          title = "Mea Culpa, Lord Valthalak", level = 58, dungeon = "Upper Blackrock Spire",
          where = { Z.BRS, nil, nil, "Upper Blackrock Spire", "The Beast's room (UBRS)" }, turnin = bodley,
          todo = "Plant the Brazier of Beckoning in UBRS to summon and defeat Lord Valthalak, use Lord Valthalak's Amulet on his corpse, and return to Bodley." },
        { quests = { 8996 },
          title = "Return to Bodley (Brazier of Invocation)", level = 58,
          where = bodley,
          todo = "Turn in your Brazier of Beckoning to Bodley to receive the permanent reusable Brazier of Invocation!",
          note = "DO NOT SELL the Brazier of Invocation — lets you re-summon any Tier 0.5 boss forever!" },
        { quests = isHorde and { 8998 } or { 8997 },
          title = "Back to the Beginning", level = 58,
          where = bodley, turnin = rep,
          todo = "Return to " .. (isHorde and "Mokvar in Orgrimmar." or "Deliana in Ironforge.") },
        { quests = { 8999, 9000, 9001, 9002, 9003, 9004, 9005, 9006, 9007, 9008, 9009, 9010, 9011, 9012, 9013, 9014 },
          title = "Saving the Best for Last (Helm & Chest Upgrade)", level = 58,
          where = rep,
          todo = "Turn in your Tier 0 Helm and Tier 0 Chest to complete your full 8/8 Tier 0.5 (Dungeon Set 2) armor set!" },
    }
end

-- A step: quests (any one completes it), title, where (zone, x, y, label),
-- optional turnin (when turn-in NPC differs from where), todo (what to do),
-- level, dungeon, note, parallel (steps sharing a tag can be done in any order),
-- optional.
A.LIST = {
    {
        key = "onyxia",
        name = "Onyxia's Lair",
        reward = "Drakefire Amulet (keep it in your bags; it doesn't need to be worn)",
        Horde = {
            { quests = { 4903 }, title = "Warlord's Command", level = 55, dungeon = "Lower Blackrock Spire",
              where = { Z.BADLANDS, 5.8, 47.5, "Warlord Goretooth, Kargath" },
              todo = "Kill Highlord Omokk, War Master Voone and Overlord Wyrmthalak in Lower Blackrock Spire, and loot the Important Blackrock Documents (a small pile of documents in LBRS). Return to Goretooth.",
              note = "The quest can also start from the item Warlord Goretooth's Command." },
            { quests = { 4941 }, title = "Eitrigg's Wisdom", level = 55,
              where = { Z.ORGRIMMAR, 34.3, 39.4, "Eitrigg, Thrall's chamber" },
              turnin = { Z.ORGRIMMAR, 31.7, 37.8, "Thrall, Valley of Wisdom" },
              todo = "Talk to Eitrigg in Thrall's chamber, then turn in to Thrall." },
            { quests = { 4974 }, title = "For The Horde!", level = 55, dungeon = "Upper Blackrock Spire",
              where = { Z.ORGRIMMAR, 31.7, 37.8, "Thrall" },
              todo = "Kill Warchief Rend Blackhand in Upper Blackrock Spire and bring his head to Thrall." },
            { quests = { 6566 }, title = "What the Wind Carries", level = 55,
              where = { Z.ORGRIMMAR, 31.7, 37.8, "Thrall" },
              todo = "Listen to Thrall." },
            { quests = { 6567 }, title = "The Champion of the Horde", level = 55,
              where = { Z.DESOLACE, 54.0, 2.0, "Rexxar (walks the main road)" },
              todo = "Find Rexxar. He walks the road through Desolace between Stonetalon and Feralas; ride it end to end." },
            { quests = { 6568 }, title = "The Testament of Rexxar", level = 55,
              where = { Z.WPL, 50.8, 77.8, "Myranda the Hag, Sorrow Hill" },
              todo = "Take Rexxar's Letter to Myranda the Hag." },
            { quests = { 6569 }, title = "Oculus Illusions", level = 55, dungeon = "Blackrock Spire",
              where = { Z.WPL, 50.8, 77.8, "Myranda the Hag" },
              todo = "Collect 20 Black Dragonspawn Eyes from the Rage Talon dragonspawn in Blackrock Spire, then return to Myranda." },
            { quests = { 6570 }, title = "Emberstrife", level = 55,
              where = { Z.DUSTWALLOW, 56.7, 87.7, "Emberstrife's Den, the Wyrmbog" },
              todo = "Put on the Amulet of Draconic Subversion from Myranda and speak with Emberstrife." },
            { quests = { 6582 }, title = "The Test of Skulls, Scryer", level = 55, parallel = "skulls",
              where = { Z.WINTERSPRING, 52.7, 55.9, "Scryer (elite)" },
              turnin = { Z.DUSTWALLOW, 56.7, 87.7, "Emberstrife, Wyrmbog" },
              todo = "Kill Scryer, a blue drake champion, and bring his skull to Emberstrife. Bring a group." },
            { quests = { 6583 }, title = "The Test of Skulls, Somnus", level = 55, parallel = "skulls",
              where = { Z.SWAMP, 76.0, 66.6, "Somnus (elite)" },
              turnin = { Z.DUSTWALLOW, 56.7, 87.7, "Emberstrife, Wyrmbog" },
              todo = "Kill Somnus, the green drake champion, and bring his skull to Emberstrife. Bring a group." },
            { quests = { 6584 }, title = "The Test of Skulls, Chronalis", level = 55, parallel = "skulls",
              where = { Z.TANARIS, 64.2, 48.5, "Chronalis, Caverns of Time (elite)" },
              turnin = { Z.DUSTWALLOW, 56.7, 87.7, "Emberstrife, Wyrmbog" },
              todo = "Kill Chronalis and bring his skull to Emberstrife. Bring a group." },
            { quests = { 6585 }, title = "The Test of Skulls, Axtroz", level = 55,
              where = { Z.WETLANDS, 81.8, 48.2, "Axtroz, near Grim Batol (elite)" },
              turnin = { Z.DUSTWALLOW, 56.7, 87.7, "Emberstrife, Wyrmbog" },
              todo = "After the other three skulls: kill Axtroz, the red drake champion, and bring his skull to Emberstrife." },
            { quests = { 6601 }, title = "Ascension...", level = 55,
              where = { Z.DESOLACE, 54.0, 2.0, "Rexxar (walks the main road)" },
              todo = "Emberstrife sees through the charade. Take the Dull Drakefire Amulet to Rexxar." },
            { quests = { 6602 }, title = "Blood of the Black Dragon Champion", level = 55, dungeon = "Upper Blackrock Spire",
              where = { Z.DESOLACE, 54.0, 2.0, "Rexxar" },
              todo = "Kill General Drakkisath in Upper Blackrock Spire, loot his blood and bring it to Rexxar for the Drakefire Amulet." },
        },
        Alliance = {
            { quests = { 4182 }, title = "Dragonkin Menace", level = 48,
              where = { Z.BURNING, 85.8, 69.0, "Helendis Riverhorn, Morgan's Vigil" },
              todo = "Kill 15 Black Broodlings, 10 Black Dragonspawn, 4 Black Wyrmkin and 1 Black Drake in the Burning Steppes." },
            { quests = { 4183 }, title = "The True Masters (1)", level = 48,
              where = { Z.REDRIDGE, 24.9, 44.5, "Magistrate Solomon, Lakeshire" },
              todo = "Take Helendis Riverhorn's Letter to Magistrate Solomon." },
            { quests = { 4184 }, title = "The True Masters (2)", level = 48,
              where = { Z.STORMWIND, 80.2, 38.4, "Highlord Bolvar Fordragon, Stormwind Keep" },
              todo = "Take Solomon's Plea to Bolvar." },
            { quests = { 4185 }, title = "The True Masters (3)", level = 48,
              where = { Z.STORMWIND, 80.1, 38.2, "Lady Katrana Prestor" },
              turnin = { Z.STORMWIND, 80.2, 38.4, "Highlord Bolvar Fordragon, Stormwind Keep" },
              todo = "Speak with Lady Katrana Prestor, then with Bolvar." },
            { quests = { 4186 }, title = "The True Masters (4)", level = 48,
              where = { Z.REDRIDGE, 24.9, 44.5, "Magistrate Solomon, Lakeshire" },
              todo = "Take Bolvar's Decree to Magistrate Solomon." },
            { quests = { 4223 }, title = "The True Masters (5)", level = 48,
              where = { Z.BURNING, 84.7, 69.0, "Marshal Maxwell, Morgan's Vigil" },
              todo = "Speak with Marshal Maxwell." },
            { quests = { 4224 }, title = "The True Masters (6)", level = 48,
              where = { Z.BURNING, 65.0, 23.8, "Ragged John, northern cave" },
              turnin = { Z.BURNING, 84.7, 69.0, "Marshal Maxwell, Morgan's Vigil" },
              todo = "Hear Ragged John's story of Marshal Windsor, then return to Marshal Maxwell." },
            { quests = { 4241 }, title = "Marshal Windsor", level = 48, dungeon = "Blackrock Depths",
              where = { Z.BURNING, 84.7, 69.0, "Marshal Maxwell" },
              turnin = { Z.BRD, nil, nil, "Marshal Windsor", "Prison block (inside BRD)" },
              todo = "Find Marshal Windsor in the prison of Blackrock Depths." },
            { quests = { 4242 }, title = "Abandoned Hope", level = 48,
              where = { Z.BURNING, 84.7, 69.0, "Marshal Maxwell, Morgan's Vigil" },
              todo = "Give Marshal Maxwell the bad news." },
            { quests = { 4264 }, title = "A Crumpled Up Note", level = 50, dungeon = "Blackrock Depths",
              where = nil,
              turnin = { Z.BRD, nil, nil, "Marshal Windsor", "Prison block (inside BRD)" },
              todo = "A random drop from the Dark Iron mobs in Blackrock Depths (loot everything). Bring it to Marshal Windsor in his cell." },
            { quests = { 4282 }, title = "A Shred of Hope", level = 50, dungeon = "Blackrock Depths",
              turnin = { Z.BRD, nil, nil, "Marshal Windsor", "Prison block (inside BRD)" },
              todo = "Kill General Angerforge and Golem Lord Argelmach in Blackrock Depths for Windsor's Lost Information, then return to Windsor." },
            { quests = { 4322 }, title = "Jail Break!", level = 50, dungeon = "Blackrock Depths",
              turnin = { Z.BURNING, 84.7, 69.0, "Marshal Maxwell, Morgan's Vigil" },
              todo = "Escort Marshal Windsor out of Blackrock Depths while he frees his friends and gets his gear back. If he dies, the quest fails. Turn in to Marshal Maxwell.",
              note = "Windsor's cell must be opened: the Prison Cell Key drops from High Interrogator Gerstahn, or a rogue can pick the lock." },
            { quests = { 6402 }, title = "Stormwind Rendezvous", level = 50,
              where = { Z.STORMWIND, 74.2, 90.3, "Squire Rowe, city gates" },
              todo = "Speak with Squire Rowe so he can signal Marshal Windsor." },
            { quests = { 6403, 99435 }, title = "The Great Masquerade", level = 50,
              where = { Z.STORMWIND, 73.6, 91.0, "Reginald Windsor, city gates" },
              turnin = { Z.STORMWIND, 80.2, 38.4, "Highlord Bolvar Fordragon, Stormwind Keep" },
              todo = "Follow and protect Reginald Windsor to Stormwind Keep, where Lady Prestor is unmasked. Turn in to Bolvar.",
              note = "If it fails, Squire Rowe offers it again (quest 99435)." },
            { quests = { 6501 }, title = "The Dragon's Eye", level = 50,
              where = { Z.WINTERSPRING, 54.5, 51.2, "Haleh, top of Mazthoril" },
              todo = "Find someone who can restore the Fragment of the Dragon's Eye: Haleh, at the top of the Mazthoril caves." },
            { quests = { 6502 }, title = "Drakefire Amulet", level = 50, dungeon = "Upper Blackrock Spire",
              where = { Z.WINTERSPRING, 54.5, 51.2, "Haleh" },
              todo = "Kill General Drakkisath in Upper Blackrock Spire, loot the Blood of the Black Dragon Champion and bring it to Haleh." },
        },
        -- Both factions: Upper Blackrock Spire's door needs a Seal of Ascension.
        -- One per group is enough.
        extra = {
            { quests = { 4742 }, title = "Seal of Ascension (UBRS key, part 1)", level = 57, optional = true, dungeon = "Lower Blackrock Spire",
              turnin = { Z.BRS, nil, nil, "Vaelan", "Inside LBRS" },
              todo = "From Vaelan (a Scarshield Infiltrator) inside Lower Blackrock Spire: bring the Gemstones of Spirestone (Highlord Omokk), Smolderthorn (War Master Voone) and Bloodaxe (Overlord Wyrmthalak) plus an Unadorned Seal of Ascension (drops in LBRS).",
              note = "Upper Blackrock Spire's door needs it (still true on Forever, per players). Only one player in the group needs the key; get it if nobody in your group has one." },
            { quests = { 4743 }, title = "Seal of Ascension (UBRS key, part 2)", level = 57, optional = true,
              where = { Z.DUSTWALLOW, 56.7, 87.7, "Emberstrife, the Wyrmbog" },
              turnin = { Z.BRS, nil, nil, "Vaelan", "Inside LBRS" },
              todo = "Beat Emberstrife down, place the Unforged Seal of Ascension, then use the Orb of Draconic Energy on him to forge the seal. Return to Vaelan for the Seal of Ascension." },
        },
    },
    {
        key = "t05",
        name = "Dungeon Set 2 (Tier 0.5)",
        reward = "Full 8/8 Tier 0.5 Set + reusable Brazier of Invocation (keep Ghost Revealer & Amulet pieces!)",
        Horde = buildTier05("Horde"),
        Alliance = buildTier05("Alliance"),
    },
    {
        key = "mc",
        name = "Molten Core",
        unreleased = true,
        reward = "Direct Molten Core teleport via Lothos Riftwaker (Upcoming on Forever — subject to change)",
        Horde = {
            { quests = { 7848 }, title = "Attunement to the Core", level = 55, dungeon = "Blackrock Depths",
              where = { Z.BURNING, 29.0, 38.0, "Lothos Riftwaker, inside Blackrock Mountain" },
              todo = "Grab this quest from Lothos Riftwaker at the bottom of the chain inside Blackrock Mountain, then loot a Core Fragment right next to the Molten Core portal inside BRD and return to Lothos.",
              note = "Also listed in the Blackrock Depths dungeon checklist so you don't miss it on your BRD runs." },
        },
        Alliance = {
            { quests = { 7848 }, title = "Attunement to the Core", level = 55, dungeon = "Blackrock Depths",
              where = { Z.BURNING, 29.0, 38.0, "Lothos Riftwaker, inside Blackrock Mountain" },
              todo = "Grab this quest from Lothos Riftwaker at the bottom of the chain inside Blackrock Mountain, then loot a Core Fragment right next to the Molten Core portal inside BRD and return to Lothos.",
              note = "Also listed in the Blackrock Depths dungeon checklist so you don't miss it on your BRD runs." },
        },
    },
    {
        key = "bwl",
        name = "Blackwing Lair",
        unreleased = true,
        reward = "Direct Blackwing Lair teleport via the Orb of Command (Upcoming on Forever — subject to change)",
        Horde = {
            { quests = { 7761 }, title = "Blackhand's Command", level = 55, dungeon = "Upper Blackrock Spire",
              where = { Z.BURNING, 29.0, 38.0, "Scarshield Quartermaster (hallway right of UBRS entrance)" },
              turnin = { Z.BRS, nil, nil, "Orb of Command", "Behind General Drakkisath in UBRS" },
              todo = "Kill the Scarshield Quartermaster in the hallway just outside the BRS portal to loot Blackhand's Command, then touch the Orb of Command behind General Drakkisath in UBRS.",
              note = "You can complete this in the same UBRS run as your Onyxia attunement final step (Blood of the Black Dragon Champion)." },
        },
        Alliance = {
            { quests = { 7761 }, title = "Blackhand's Command", level = 55, dungeon = "Upper Blackrock Spire",
              where = { Z.BURNING, 29.0, 38.0, "Scarshield Quartermaster (hallway right of UBRS entrance)" },
              turnin = { Z.BRS, nil, nil, "Orb of Command", "Behind General Drakkisath in UBRS" },
              todo = "Kill the Scarshield Quartermaster in the hallway just outside the BRS portal to loot Blackhand's Command, then touch the Orb of Command behind General Drakkisath in UBRS.",
              note = "You can complete this in the same UBRS run as your Onyxia attunement final step (Blood of the Black Dragon Champion)." },
        },
    },
}

---------------------------------------------------------------------------
-- Progress & XP, from the game's quest flags
---------------------------------------------------------------------------
local function completed(id)
    if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
        local ok, yes = pcall(C_QuestLog.IsQuestFlaggedCompleted, id)
        if ok then return yes and true or false end
    end
    if IsQuestFlaggedCompleted then return IsQuestFlaggedCompleted(id) and true or false end
    return false
end

local function inLog(id)
    if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then
        local ok, i = pcall(C_QuestLog.GetLogIndexForQuestID, id)
        return ok and i and i > 0
    end
    return GetQuestLogIndexByID and (GetQuestLogIndexByID(id) or 0) > 0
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

-- Returns (xpForCurrentLevel, baseXP) for a quest ID.
function A.QuestXP(id, playerLevel)
    local lvl = playerLevel or (UnitLevel and UnitLevel("player")) or 60
    local entry = QUEST_XP[id]
    local base = entry and entry[2] or nil
    if lvl >= 60 then return 0, base end
    if GetQuestLogRewardXP and inLog(id) then
        local ok, live = pcall(GetQuestLogRewardXP, id)
        if ok and type(live) == "number" and live > 0 then
            return live, base or live
        end
    end
    if entry then return scaleClassicXP(entry[2], entry[1], lvl), entry[2] end
    return nil, nil
end

local function formatXPText(xp, withPct)
    if not (xp and xp > 0) then return nil end
    local txt = formatNum(xp) .. " XP"
    if withPct and UnitXPMax then
        local ok, mx = pcall(UnitXPMax, "player")
        if ok and type(mx) == "number" and mx > 0 then
            txt = string.format("%s (%.1f%% of lvl)", txt, (xp / mx) * 100)
        end
    end
    return txt
end

-- "5/20 Black Dragonspawn Eye" style progress for a quest in the log, plus allDone bool.
local function objectives(id)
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

-- Steps for the player's faction, each with .state:
-- "done", "active" (in the quest log), "ready" (can pick up now),
-- "level" (needs more levels), "later" (earlier steps first).
function A.Steps(att)
    local faction = UnitFactionGroup("player")
    local base = att[faction] or {}
    local level = UnitLevel("player")
    local out, blocked = {}, false
    local parallelDone = {}
    for _, s in ipairs(base) do
        local e = setmetatable({}, { __index = s })
        for _, q in ipairs(s.quests) do
            if completed(q) then e.state = "done" elseif inLog(q) then e.state, e.active = "active", q end
        end
        if not e.state then
            if blocked then e.state = "later"
            elseif level < s.level then e.state = "level"
            else e.state = "ready" end
        end
        if e.active then
            local prog, allDone = objectives(e.active)
            e.progress = prog
            e.complete = isReadyToTurnIn(e.active, allDone)
        end
        e.xp = A.QuestXP(e.active or s.quests[1], level)
        out[#out + 1] = e
        -- Anything not done blocks later steps, except steps in the same
        -- parallel group (the three Test of Skulls quests).
        if e.state ~= "done" then
            if s.parallel then parallelDone[s.parallel] = false else blocked = true end
        end
        local nextStep = base[#out + 1]
        if s.parallel and not (nextStep and nextStep.parallel == s.parallel) and parallelDone[s.parallel] == false then
            blocked = true
        end
    end
    local extraBlocked = false
    for _, s in ipairs(att.extra or {}) do
        local e = setmetatable({}, { __index = s })
        for _, q in ipairs(s.quests) do
            if completed(q) then e.state = "done" elseif inLog(q) then e.state, e.active = "active", q end
        end
        e.state = e.state or (extraBlocked and "later") or (level < s.level and "level" or "ready")
        if e.state ~= "done" then extraBlocked = true end
        if e.active then
            local prog, allDone = objectives(e.active)
            e.progress = prog
            e.complete = isReadyToTurnIn(e.active, allDone)
        end
        e.xp = A.QuestXP(e.active or s.quests[1], level)
        out[#out + 1] = e
    end
    return out
end

-- Done count, total, next step, steps, and remaining XP.
function A.Summary(att)
    local steps = A.Steps(att)
    local done, total, nextStep, xpLeft = 0, 0, nil, 0
    for _, e in ipairs(steps) do
        if not e.optional then
            total = total + 1
            if e.state == "done" then
                done = done + 1
            else
                xpLeft = xpLeft + (e.xp or 0)
            end
            if not nextStep and e.state ~= "done" then nextStep = e end
        end
    end
    for _, e in ipairs(steps) do
        if not e.optional and e.state == "active" then nextStep = e; break end
    end
    return done, total, nextStep, steps, xpLeft
end

-- Arrow to an Attune-format location { zone, x, y, label }. Returns true when it had coordinates.
function A.WaypointTo(w, title, dungeon)
    title = title or "Attunement"
    if not (w and w[1] and w[2] and w[3]) then
        FP:Print(title .. (dungeon and (": inside " .. dungeon .. ".") or ": no fixed location."))
        return false
    end
    if FP.Trade and FP.Trade.Waypoint then
        FP.Trade.Waypoint(title, w[4], w[1][1], w[2], w[3], w[1][2])
    else
        FP:Print(string.format("%s: %s (%s %.1f, %.1f)", title, w[4] or "", w[1][2] or "", w[2], w[3]))
    end
    return true
end

-- Arrow to a step's NPC (turn-in when complete, otherwise pickup/target).
function A.Waypoint(e)
    local w = (e.state == "active" and e.complete and e.turnin) or e.where or e.turnin
    A.WaypointTo(w, e.title, e.dungeon)
end

local function stepTipBody(e)
    local parts = {}
    if e.where then parts[#parts + 1] = "Location: " .. formatWhereLine(e.where, true) end
    local ti = formatTurnIn(e, true)
    if ti and e.turnin then parts[#parts + 1] = ti end
    local xpStr = formatXPText(e.xp, true)
    if xpStr then parts[#parts + 1] = "|cffb48effXP:|r " .. xpStr end
    if e.dungeon then parts[#parts + 1] = "Dungeon: |cff38bdf8" .. e.dungeon .. "|r" end
    if e.todo then parts[#parts + 1] = e.todo end
    if e.note then parts[#parts + 1] = "|cffffd240Note:|r " .. e.note end
    local nav = (e.state == "active" and e.complete and e.turnin) or e.where
    if nav and nav[2] and nav[3] then
        local verb = (e.state == "active" and e.complete) and "turn-in arrow" or "map arrow"
        parts[#parts + 1] = "|cff8a909eLeft-click: set " .. verb .. "  ·  Right-click: open Attunements.|r"
    else
        parts[#parts + 1] = "|cff8a909eClick: open Attunements (/ezgg attune).|r"
    end
    return table.concat(parts, "\n")
end

local function attuneStepBadge(e)
    local qid = e.active or (e.quests and e.quests[1])
    local lvl = (qid and QUEST_XP[qid] and QUEST_XP[qid][1]) or e.level
    if not (lvl and lvl > 0) then return "" end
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
    return string.format("%s[%d%s]|r ", col, lvl, e.dungeon and "D" or "")
end

local function attuneStepBadge(e)
    local qid = e.active or (e.quests and e.quests[1])
    local lvl = (qid and QUEST_XP[qid] and QUEST_XP[qid][1]) or e.level
    if not (lvl and lvl > 0) then return "" end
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
    return string.format("%s[%d%s]|r ", col, lvl, e.dungeon and "D" or "")
end

-- Lines for the on-screen HUD tracker.
-- Returns (out, keys, meta) matching Dungeons.TrackerLines so Attunements get
-- tinted section bands, emerald progress bars, status rails, XP, and click arrows.
function A.TrackerLines()
    local out, keys, meta = {}, {}, {}
    FP.db.attune = FP.db.attune or {}
    for _, att in ipairs(A.LIST) do
        if FP.db.attune[att.key] then
            local done, total, nxt, steps, xpLeft = A.Summary(att)
            local hdrIdx = #out + 1
            keys[hdrIdx] = att.key
            local hdrTip = "Click to open the attunement checklist (/ezgg attune)."
            if xpLeft and xpLeft > 0 then
                hdrTip = "Remaining chain XP: |cffb48eff" .. formatXPText(xpLeft, true) .. "|r\n" .. hdrTip
            end
            meta[hdrIdx] = {
                section = true,
                progCur = done,
                progMax = total,
                click = function()
                    if FP.Dungeons and FP.Dungeons.Show then FP.Dungeons.Show("attune") else A.Show() end
                end,
                tip = att.name .. " attunement",
                tipBody = hdrTip,
            }
            local attIcon = (FP.Theme and FP.Theme.IconTag and FP.Theme.ICON)
                and (FP.Theme.IconTag(FP.Theme.ICON.ATTUNE, 12) .. " ") or ""
            local pipGet  = (FP.Theme and FP.Theme.IconTag and FP.Theme.ICON) and (FP.Theme.IconTag(FP.Theme.ICON.QUEST_GET, 12) .. " ") or ""
            local pipLog  = (FP.Theme and FP.Theme.IconTag and FP.Theme.ICON) and (FP.Theme.IconTag(FP.Theme.ICON.QUEST_LOG, 12) .. " ") or ""
            local pipTurn = (FP.Theme and FP.Theme.IconTag and FP.Theme.ICON) and (FP.Theme.IconTag(FP.Theme.ICON.QUEST_TURN, 12) .. " ") or ""
            if done == total then
                out[hdrIdx] = attIcon .. string.format("|cff33f29e%s|r", att.name)
                meta[hdrIdx].sub = "|cff33f29eAttunement complete|r"
            else
                out[hdrIdx] = attIcon .. string.format("|cff33f29e%s|r", att.name)
                local xpBit = (xpLeft and xpLeft > 0) and (" · |cffb48eff" .. ((FP.ShortXP and FP.ShortXP(xpLeft)) or formatNum(xpLeft)) .. " XP|r") or ""
                meta[hdrIdx].sub = string.format("|cffc8d0dc%d/%d steps|r%s", done, total, xpBit)
                -- Show every currently active or ready step (so all 3 parallel Test of Skulls
                -- quests show at once), plus any active optional UBRS key step.
                local shown = {}
                for _, e in ipairs(steps) do
                    if (not e.optional and (e.state == "active" or e.state == "ready"))
                        or (e.optional and e.state == "active") then
                        shown[#shown + 1] = e
                    end
                end
                if #shown == 0 and nxt then shown[1] = nxt end

                for _, e in ipairs(shown) do
                    local inDungeonTurnIn = e.turnin and e.turnin[2] == nil
                    local lineText, subText, rail
                    local badge = attuneStepBadge(e)
                    local ti = formatTurnIn(e, false)
                    local loc = e.where and formatWhereLine(e.where, false)
                        or (e.dungeon and ("|cff38bdf8" .. e.dungeon .. "|r") or nil)
                    if e.state == "active" then
                        if e.complete and not (inDungeonTurnIn and not e.progress) then
                            lineText = pipTurn .. badge .. "|cff33f29e" .. e.title .. "|r"
                            subText = ti or loc or "|cff33f29eReady to turn in|r"
                            rail = "done"
                        else
                            lineText = pipLog .. badge .. "|cffffd200" .. e.title .. "|r"
                            subText = e.progress or ((e.turnin and ti) or loc)
                            rail = "active"
                        end
                    elseif e.state == "level" then
                        lineText = string.format("%s|cffff8040Lvl %d:|r %s", badge, e.level, e.title)
                        subText = loc
                        rail = "ready"
                    else
                        lineText = pipGet .. badge .. "|cffff9f43Get:|r " .. e.title
                        subText = loc
                        rail = "ready"
                    end
                    local sfx = (e.xp and e.xp > 0) and ((FP.ShortXP and FP.ShortXP(e.xp))
                        or (e.xp >= 1000 and string.format("%.1fk", math.floor(e.xp / 100 + 0.5) / 10) or tostring(e.xp)))
                    if sfx then
                        lineText = lineText .. " |cffb48eff" .. sfx .. " XP|r"
                    end
                    local idx = #out + 1
                    out[idx] = lineText
                    local stepRef = e
                    meta[idx] = {
                        indent = 8,
                        rail = rail,
                        sub = subText,
                        questID = e.active or (e.quests and e.quests[1]),
                        click = function()
                            local nav = (stepRef.state == "active" and stepRef.complete and stepRef.turnin) or stepRef.where
                            if nav and nav[2] and nav[3] then
                                A.Waypoint(stepRef)
                            elseif FP.Dungeons and FP.Dungeons.Show then
                                FP.Dungeons.Show("attune")
                            else
                                A.Show()
                            end
                        end,
                        rightClick = function()
                            if FP.Dungeons and FP.Dungeons.Show then FP.Dungeons.Show("attune") else A.Show() end
                        end,
                        tip = e.title,
                        tipBody = stepTipBody(e),
                    }
                end
            end
        end
    end
    return out, keys, meta
end

local t05Att, t05QuestSet
local function findT05()
    if t05Att then return t05Att end
    for _, a in ipairs(A.LIST) do
        if a.key == "t05" then t05Att = a; break end
    end
    return t05Att
end

-- Is any Tier 0.5 chain quest in the quest log? One pass over the log (or the chain's
-- quest IDs without C_QuestLog.GetInfo): far cheaper than A.Steps over all 29 steps.
function A.T05QuestInLog()
    local att = findT05()
    if not att then return false end
    if not t05QuestSet then
        t05QuestSet = {}
        for _, list in ipairs({ att.Horde or {}, att.Alliance or {}, att.extra or {} }) do
            for _, s in ipairs(list) do
                for _, q in ipairs(s.quests or {}) do t05QuestSet[q] = true end
            end
        end
    end
    local QL = C_QuestLog
    if QL and QL.GetNumQuestLogEntries and QL.GetInfo then
        local ok, n = pcall(QL.GetNumQuestLogEntries)
        if ok and type(n) == "number" then
            for i = 1, n do
                local okI, info = pcall(QL.GetInfo, i)
                local qid = okI and type(info) == "table" and not info.isHeader and info.questID
                if qid and t05QuestSet[qid] then return true end
            end
            return false
        end
    end
    for q in pairs(t05QuestSet) do
        if inLog(q) then return true end
    end
    return false
end

-- Live helper for Dungeons.lua Set Tracker: your current Tier 0.5 upgrade step, so tracked
-- Tier 0 / Tier 0.5 sets show the live upgrade quest right inside the Set section.
-- phase (A.Steps states: "ready" = can be picked up, "active" = in the quest log):
--   "pickup"     not in the log yet: go to the quest giver (dest = where)
--   "objectives" in the log, objectives left: progress + where to do them (farm or where)
--   "turnin"     in the log and complete: go to the turn-in NPC (turnin or where)
function A.ActiveT05Step()
    local att = findT05()
    if not att then return nil end
    local steps = A.Steps(att)
    local doneN, active = 0, nil
    for _, e in ipairs(steps) do
        if e.state == "done" then
            doneN = doneN + 1
        elseif (e.state == "ready" or e.state == "active") and not active then
            active = e
        end
    end
    if not active then return nil end
    local phase, dest
    if active.state == "ready" then
        phase, dest = "pickup", active.where
    elseif active.complete then
        phase, dest = "turnin", active.turnin or active.where
    else
        phase, dest = "objectives", active.farm or active.where
    end
    return {
        step      = active,
        phase     = phase,
        -- The quest actually in the log; before pickup only an unambiguous single-ID step
        -- (multi-ID steps are per-class variants, so quests[1] could be the wrong one).
        questID   = active.active or (#active.quests == 1 and active.quests[1]) or nil,
        progress  = active.progress,
        doneCount = doneN,
        total     = #steps,
        dest      = dest,
        destText  = dest and formatWhereLine(dest, true) or nil,
        turninText = formatTurnIn(active, false),
        tipBody   = stepTipBody(active),
    }
end

-- Returns { [qid] = chainName } for quests belonging to currently tracked attunement chains.
function A.TrackedQuestRoles()
    local main = {}
    if not (FP.db and FP.db.attune) then return main end
    local faction = (UnitFactionGroup and UnitFactionGroup("player")) or "Horde"
    for _, att in ipairs(A.LIST) do
        if FP.db.attune[att.key] then
            for _, list in ipairs({ att[faction] or {}, att.extra or {} }) do
                for _, s in ipairs(list) do
                    for _, qid in ipairs(s.quests or {}) do
                        main[qid] = att.name
                    end
                end
            end
        end
    end
    return main
end

function A.SetTracked(key, on)
    FP.db.attune = FP.db.attune or {}
    FP.db.attune[key] = on or nil
    if FP.Goals then FP.Goals.Update() end
    if A.Update then A.Update() end
    if FP.Dungeons and FP.Dungeons.Update then FP.Dungeons.Update() end
end

-- Runtime check against QuestieDB: same names and levels as when this was written?
function A.Verify()
    local Q = _G.LibQuestieDB and _G.LibQuestieDB.Quest
    if not (Q and Q.name) then return nil end
    local problems = {}
    for _, att in ipairs(A.LIST) do
        for _, faction in ipairs({ "Horde", "Alliance", "extra" }) do
            for _, s in ipairs(att[faction] or {}) do
                for _, q in ipairs(s.quests) do
                    local ok, name = pcall(Q.name, q)
                    local lok, lvl = pcall(Q.requiredLevel or function() end, q)
                    if not ok or not name then
                        problems[#problems + 1] = string.format("quest %d (%s) isn't in QuestieDB", q, s.title)
                    elseif lok and lvl and lvl ~= s.level then
                        problems[#problems + 1] = string.format("%s: level %d here, %d in QuestieDB", s.title, s.level, lvl)
                    end
                end
            end
        end
    end
    return problems
end

-- Goals.lua already rebuilds the tracker (shared "goals" debounce) on every quest-log and bag
-- event, so these only refresh the open window, plus (when a chain is tracked) the tracker
-- on level-up, which Goals doesn't watch (waits 2s for UnitLevel), and once more 1s after a
-- turn-in. All tracker refreshes go through the same "goals" key.
local function anyTracked()
    if not (FP.db and FP.db.attune) then return false end
    for _, att in ipairs(A.LIST) do
        if FP.db.attune[att.key] then return true end
    end
    return false
end
local function refreshWindow() if A.Update then A.Update() end end
local function refreshTrackerIfTracked()
    if FP.Goals and FP.Goals.Update and (anyTracked() or A.T05QuestInLog()) then
        FP:Schedule("goals", 0.05, FP.Goals.Update)
    end
end
FP:On("QUEST_TURNED_IN", function()
    FP:Schedule("attune", 1, refreshWindow)
    -- The completed flag can lag the turn-in a little: one late tracker pass, only for a tracked chain.
    if anyTracked() then FP:Schedule("attune_turnin", 1, refreshTrackerIfTracked) end
end)
FP:On("QUEST_ACCEPTED", function() FP:Schedule("attune", 1, refreshWindow) end)
FP:On("QUEST_LOG_UPDATE", function() FP:Schedule("attune", 2, refreshWindow) end)
FP:On("PLAYER_LEVEL_UP", function()
    FP:Schedule("attune_lvl", 2, function()
        refreshWindow()
        refreshTrackerIfTracked()
    end)
end)

---------------------------------------------------------------------------
-- Window (/ezgg attune)
---------------------------------------------------------------------------
-- Active attunements for UI display (hides unreleased MC/BWL unless player opts in).
function A.VisibleList()
    local showUp = FP.db and FP.db.attuneShowUpcoming
    local out = {}
    for _, att in ipairs(A.LIST) do
        if showUp or not att.unreleased then
            out[#out + 1] = att
        end
    end
    return out
end

local WIDTH, ROW_H = (FP.Theme and FP.Theme.HUB_W) or 926, 42
local win, scroll, content, trackBox, hideDoneBox, upcomingBox, header, rewardText, progBar
local tabs, rows = {}, {}
local selectedKey = "onyxia"

local function currentAttune()
    local vis = A.VisibleList()
    for _, att in ipairs(vis) do
        if att.key == selectedKey then return att end
    end
    selectedKey = vis[1] and vis[1].key or "onyxia"
    return vis[1] or A.LIST[1]
end

local STATE = {
    done   = { "|cff33f29eDONE|r",     0.58 },
    active = { "|cffffd200IN LOG|r",   1.00 },
    ready  = { "|cff33f29eNEXT|r",     1.00 },
    level  = { "|cffff944dLVL %d|r",   0.92 },
    later  = { "|cff94a3b8LATER|r",    0.90 },
}

local function stepTooltip(row)
    local e = row.step
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:AddLine(e.title, 1, 1, 1)
    GameTooltip:AddLine(string.format("Req. level %d  ·  Quest %s", e.level, table.concat(e.quests, " / ")), 0.82, 0.86, 0.92)
    if e.where then
        GameTooltip:AddLine("Location: " .. formatWhereLine(e.where, true), 0.78, 0.84, 0.90, true)
    end
    if e.turnin then
        GameTooltip:AddLine(formatTurnIn(e, true), 0.78, 0.84, 0.90, true)
    end
    if e.dungeon then GameTooltip:AddLine("Dungeon: " .. e.dungeon, 0.22, 0.74, 0.97) end
    local xpStr = formatXPText(e.xp, true)
    if xpStr then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("XP: " .. xpStr, 0.72, 0.58, 1.0)
    end
    if e.todo then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(e.todo, 0.94, 0.95, 0.98, true)
    end
    if e.progress then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Progress: " .. e.progress, 0.2, 0.95, 0.62, true)
    end
    if e.note then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Note: " .. e.note, 1, 0.82, 0.25, true)
    end
    local nav = (e.state == "active" and e.complete and e.turnin) or e.where
    if nav and nav[2] and nav[3] then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(FP.Theme.FormatHint(TomTom and "Click: set TomTom arrow." or "Click: set map pin / print coords."), 1, 1, 1, true)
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
    r.cardBg = r:CreateTexture(nil, "BACKGROUND")
    r.cardBg:SetPoint("TOPLEFT", 0, -1)
    r.cardBg:SetPoint("BOTTOMRIGHT", 0, 1)
    r.cardBg:SetColorTexture(0.035, 0.048, 0.072, 0.62)
    r.accentBar = r:CreateTexture(nil, "ARTWORK")
    r.accentBar:SetPoint("TOPLEFT", 0, -1)
    r.accentBar:SetPoint("BOTTOMLEFT", 0, 1)
    r.accentBar:SetWidth(3)
    r.accentBar:Hide()
    if T then T.RowHighlight(r, i) end
    r.div = T and T.Divider(r) or nil
    if r.div then
        r.div:SetPoint("BOTTOMLEFT", 4, 0)
        r.div:SetPoint("BOTTOMRIGHT", -4, 0)
    end
    r.state = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.state:SetPoint("TOPLEFT", 10, -8)
    r.state:SetWidth(54)
    r.state:SetJustifyH("LEFT")
    r.state:SetShadowColor(0, 0, 0, 0.9)
    r.state:SetShadowOffset(1, -1)
    r.title = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.title:SetPoint("TOPLEFT", 68, -7)
    r.title:SetWidth(410)
    r.title:SetJustifyH("LEFT")
    r.title:SetWordWrap(true)
    r.title:SetShadowColor(0, 0, 0, 0.9)
    r.title:SetShadowOffset(1, -1)
    r.where = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.where:SetPoint("TOPRIGHT", -10, -8)
    r.where:SetWidth(348)
    r.where:SetJustifyH("RIGHT")
    r.where:SetWordWrap(true)
    r.where:SetShadowColor(0, 0, 0, 0.9)
    r.where:SetShadowOffset(1, -1)
    r.todo = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.todo:SetPoint("TOPLEFT", 68, -25)
    r.todo:SetWidth(WIDTH - 134)
    r.todo:SetJustifyH("LEFT")
    r.todo:SetWordWrap(true)
    r.todo:SetTextColor(0.85, 0.89, 0.95)
    r.todo:SetShadowColor(0, 0, 0, 0.9)
    r.todo:SetShadowOffset(1, -1)
    r:SetScript("OnEnter", function(self) if self.step then stepTooltip(self) end end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:SetScript("OnClick", function(self) if self.step then A.Waypoint(self.step) end end)
    rows[i] = r
    return r
end

local function build()
    local T = FP.Theme
    win = T.Window("EZGGAttune", WIDTH, 560, "Attunements & Tier 0.5")
    if T.AttachHub then T.AttachHub(win, "attune") end

    local dgBtn = T.Button(win.header, 112, 22, "Dungeon quests", { small = true })
    dgBtn:SetPoint("RIGHT", win.close, "LEFT", -10, 0)
    dgBtn:SetScript("OnClick", function()
        if FP.Dungeons and FP.Dungeons.Show then FP.Dungeons.Show() end
    end)

    local setsBtn = T.Button(win.header, 102, 22, "Dungeon Sets", { small = true })
    setsBtn:SetPoint("RIGHT", dgBtn, "LEFT", -6, 0)
    setsBtn:SetScript("OnClick", function()
        if FP.Dungeons and FP.Dungeons.Show then FP.Dungeons.Show("sets") end
    end)

    -- Selector tabs (Onyxia's Lair | Tier 0.5 Quest Chain | Molten Core | Blackwing Lair)
    local tx = 14
    for i, att in ipairs(A.LIST) do
        local label = (att.key == "t05") and "Tier 0.5 Quest Chain" or att.name
        local tw = math.max(108, math.min(160, #label * 7 + 20))
        local tab = T.Tab(win, tw, 24, label)
        tab:SetPoint("TOPLEFT", tx, -43)
        tab:SetScript("OnClick", function()
            selectedKey = att.key
            A.Update()
            scroll:SetVerticalScroll(0)
        end)
        tab._key = att.key
        tabs[i] = tab
        tx = tx + tw + 4
    end

    local tabDiv = T.Divider(win)
    tabDiv:SetPoint("TOPLEFT", 14, -69)
    tabDiv:SetPoint("TOPRIGHT", -14, -69)

    header = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    header:SetPoint("TOPLEFT", 16, -76)
    header:SetWidth(WIDTH - 32)
    header:SetJustifyH("LEFT")
    header:SetWordWrap(false)

    rewardText = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    rewardText:SetPoint("TOPLEFT", 16, -94)
    rewardText:SetWidth(WIDTH - 32)
    rewardText:SetJustifyH("LEFT")
    rewardText:SetWordWrap(false)

    trackBox = T.Checkbox(win, "Show on tracker", nil, nil, { small = true })
    trackBox:SetPoint("TOPLEFT", 16, -114)
    trackBox:SetScript("OnClick", function(self)
        local v = self:GetChecked() and true or false
        self:SetChecked(v)
        A.SetTracked(currentAttune().key, v)
    end)

    hideDoneBox = T.Checkbox(win, "Hide done", nil, nil, { small = true })
    hideDoneBox:SetPoint("TOPLEFT", 156, -114)
    hideDoneBox:SetScript("OnClick", function(self)
        local v = self:GetChecked() and true or false
        self:SetChecked(v)
        FP.db.attuneHideDone = v or nil
        A.Update()
    end)

    upcomingBox = T.Checkbox(win, "Show upcoming raids (MC / BWL)", nil, nil, { small = true })
    upcomingBox:SetPoint("TOPLEFT", 268, -114)
    upcomingBox:SetScript("OnClick", function(self)
        local v = self:GetChecked() and true or false
        self:SetChecked(v)
        FP.db.attuneShowUpcoming = v or nil
        A.Update()
        if FP.Dungeons and FP.Dungeons.Update then FP.Dungeons.Update() end
    end)

    progBar = T.ProgressBar(win, WIDTH - 28, 6)
    progBar:SetPoint("TOPLEFT", 14, -138)

    scroll = CreateFrame("ScrollFrame", "EZGGAttuneScroll", win, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 14, -149)
    scroll:SetPoint("BOTTOMRIGHT", -30, 14)
    T.StyleScrollBar(scroll)
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(WIDTH - 52, 1)
    scroll:SetScrollChild(content)
end

function A.Update()
    if not (win and win:IsShown()) then return end
    local showUp = FP.db and FP.db.attuneShowUpcoming and true or false
    local att = currentAttune()
    for i, tab in ipairs(tabs) do
        local def = A.LIST[i]
        local showTab = showUp or not (def and def.unreleased)
        tab:SetShown(showTab)
        tab:SetActive(tab._key == att.key)
    end
    local done, total, _, steps, xpLeft = A.Summary(att)
    local faction = UnitFactionGroup("player") or "?"
    local xpTag = (xpLeft and xpLeft > 0) and ("  ·  |cffb48eff" .. formatNum(xpLeft) .. " XP|r left") or ""
    local upTag = att.unreleased and "  |cffffd240[Upcoming — subject to Forever changes]|r" or ""
    local T = FP.Theme
    local accentHex = (T and T.AccentHex and T.AccentHex()) or "|cff33f29e"
    local ar, ag, ab = 0.20, 0.95, 0.62
    local acc = T and T.AccentRGB and T.AccentRGB()
    if acc then ar, ag, ab = acc[1], acc[2], acc[3] end
    header:SetText(string.format("|cffffffff%s|r |cff9aa4b4(%s)|r  —  %s%d|r/%d steps done%s%s",
        att.name, faction, accentHex, done, total, xpTag, upTag))
    if rewardText then
        rewardText:SetText("|cff9eb2ccReward:|r |cffe6edf6" .. (att.reward or "") .. "|r")
    end
    if progBar then progBar:SetProgress(done, total) end
    local hideDone = FP.db.attuneHideDone and true or false
    trackBox:SetChecked(FP.db.attune and FP.db.attune[att.key] and true or false)
    if hideDoneBox then hideDoneBox:SetChecked(hideDone) end
    if upcomingBox then upcomingBox:SetChecked(showUp) end

    local i, y, stepNum = 0, 0, 0
    for _, e in ipairs(steps) do
        if not e.optional then stepNum = stepNum + 1 end
        if not (hideDone and e.state == "done") then
            i = i + 1
            local r = getRow(i)
            local st = STATE[e.state] or STATE.later
            r.step = e
            local inDungeonTurnIn = e.turnin and e.turnin[2] == nil
            local isTurnIn = (e.state == "active" and e.complete and not (inDungeonTurnIn and not e.progress))
            local isHighlight = (e.state == "ready" or e.state == "active")
            if isTurnIn then
                r.state:SetText("|cff33f29eTURN IN|r")
            elseif e.state == "ready" then
                r.state:SetText(accentHex .. "NEXT|r")
            else
                r.state:SetText(st[1]:format(e.level))
            end

            if r.cardBg then
                if isHighlight then
                    r.cardBg:SetColorTexture(0.06, 0.085, 0.12, 0.80)
                elseif i % 2 == 0 then
                    r.cardBg:SetColorTexture(0.04, 0.055, 0.082, 0.66)
                else
                    r.cardBg:SetColorTexture(0.03, 0.042, 0.064, 0.56)
                end
            end
            if r.accentBar then
                if isTurnIn then
                    r.accentBar:SetColorTexture(0.20, 0.95, 0.62, 0.95)
                    r.accentBar:Show()
                elseif e.state == "active" then
                    r.accentBar:SetColorTexture(1.00, 0.82, 0.20, 0.95)
                    r.accentBar:Show()
                elseif e.state == "ready" then
                    r.accentBar:SetColorTexture(ar, ag, ab, 0.95)
                    r.accentBar:Show()
                else
                    r.accentBar:Hide()
                end
            end

            local numColor = isHighlight and accentHex or "|cff94a3b8"
            local titleColor = isHighlight and "|cffffffff" or "|cffe8eef7"
            local numTag = e.optional and "|cffffd240[Optional · 1/group]|r "
                or string.format("%s%d.|r ", numColor, stepNum)
            r.title:SetText(numTag .. titleColor .. e.title .. "|r")

            local dest = (e.state == "active" and e.complete and e.turnin) or e.where
            if dest and dest[1] then
                local npc = dest[4]
                local ztxt = formatZone(dest, true)
                r.where:SetText(npc and ("|cfff0f4fa" .. npc .. "|r\n" .. ztxt) or ztxt)
            elseif e.dungeon then
                r.where:SetText("|cff38bdf8" .. e.dungeon .. "|r")
            else
                r.where:SetText("")
            end

            local detail = e.progress and ("|cff33f29e" .. e.progress .. "|r") or (e.todo or "")
            if e.turnin and not e.complete then
                local ti = formatTurnIn(e, false)
                if ti then detail = detail .. "\n" .. ti end
            end
            if e.xp and e.xp > 0 then
                detail = "|cffc4a2ff" .. formatNum(e.xp) .. " XP|r |cff8a98ac·|r " .. detail
            end
            r.todo:SetText(detail)
            r.todo:SetTextColor(isHighlight and 0.90 or 0.82, isHighlight and 0.93 or 0.87, isHighlight and 0.98 or 0.93)

            local titleH = r.title.GetStringHeight and r.title:GetStringHeight() or 14
            local whereH = r.where.GetStringHeight and r.where:GetStringHeight() or 14
            local topH = math.max(titleH, whereH, 14)
            r.todo:ClearAllPoints()
            r.todo:SetPoint("TOPLEFT", 68, -(8 + topH + 4))
            local subH = r.todo.GetStringHeight and r.todo:GetStringHeight() or 14
            local rowH = math.max(ROW_H, 8 + topH + 4 + subH + 9)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, y)
            r:SetHeight(rowH)
            y = y - rowH

            r:SetAlpha(st[2])
            r:Show()
        end
    end
    for j = i + 1, #rows do rows[j]:Hide(); rows[j].step = nil end
    content:SetHeight(math.max(-y, 1))
end

function A.Show(key)
    if key then selectedKey = key end
    if not win then build() end
    win:Show()
    A.Update()
    local problems = A.Verify()
    if problems and #problems > 0 then
        FP:Print("|cffff4040Attunement data differs from QuestieDB:|r " .. table.concat(problems, "; ") ..
            ". Please report this; the steps may need updating.")
    end
end

function A.Toggle(key)
    if key then selectedKey = key end
    if not win then build() end
    if win:IsShown() then win:Hide() else A.Show(key) end
end
