-- Offline unit tests for Crafting.lua:
--   1. Profession Cooldowns (Refined Deeprock Salt / Salt Shaker, Mooncloth, Transmutes):
--      locked skill prep checklist, unlocked ready state, live countdown timer, HUD pinning & usable Salt Shaker button.
--   2. Specializations (Leatherworking / Blacksmithing / Engineering):
--      Horde vs Alliance unlock quests & trainers, live IsPlayerSpell detection, live bag+bank requirement counts.
--   3. QuestieDB NPC location lookup (C.NpcLocation) & C.FormatCD formatting.

local dir = arg[1] or "addon/EZGG"
local function fails(cond, msg)
    if not cond then
        io.stderr:write("FAIL: " .. tostring(msg) .. "\n")
        os.exit(1)
    end
end

local nowEpoch, nowGetTime = 1700000000, 500
function time() return nowEpoch end
function GetTime() return nowGetTime end
local playerLevel, playerFaction = 53, "Horde"
function UnitLevel() return playerLevel end
function UnitFactionGroup() return playerFaction end
local playerSpells = {}
function IsPlayerSpell(id) return playerSpells[id] == true end
function IsSpellKnown(id) return playerSpells[id] == true end

local bagItems, bankItems = {}, {}
local itemCD = {}
C_Container = {
    GetContainerNumSlots = function(b) return b == 0 and 20 or 0 end,
    GetContainerItemInfo = function(b, slot)
        if b ~= 0 then return nil end
        return bagItems[slot]
    end,
    GetItemCooldown = function(id)
        local c = itemCD[id]
        if c then return c[1], c[2], 1 end
        return 0, 0, 1
    end,
}
C_Item = {
    GetItemNameByID = function(id)
        return ({
            [15846] = "Salt Shaker",
            [8150]  = "Deeprock Salt",
            [15407] = "Cured Rugged Hide",
            [8193]  = "Nightscape Tunic",
            [8197]  = "Nightscape Boots",
            [8175]  = "Nightscape Pants",
            [8189]  = "Turtle Scale Breastplate",
            [8191]  = "Turtle Scale Helm",
            [8167]  = "Turtle Scale",
            [4304]  = "Thick Leather",
            [8169]  = "Thick Hide",
            [8153]  = "Wildvine",
            [14526] = "Pattern: Mooncloth",
            [14256] = "Felcloth",
        })[id]
    end,
}

local skillLines = {
    { "Professions", true, 0, 0 },
    { "Leatherworking", false, 235, 300 },
}
function GetNumSkillLines() return #skillLines end
function GetSkillLineInfo(i)
    local s = skillLines[i]
    return s[1], s[2], nil, s[3], nil, nil, s[4]
end
function GetProfessions() return 1 end
function GetProfessionInfo(i)
    if i == 1 then return "Leatherworking", 133611, skillLines[2][3], 300, 0, 0, 165 end
end

_G.LibQuestieDB = {
    Npc = {
        spawns = function(id)
            if id == 7870 then return { [440] = { { 63.4, 59.1 } } } end -- Caryssia Moonhunter (Feralas/Tanaris stub)
            if id == 7867 then return { [357] = { { 74.5, 42.9 } } } end -- Thorkaf Dragoneye
        end,
    },
}

local FP = {
    db = {
        bank = { all = bankItems },
        learned = {},
        profCDs = {},
        trackedCDs = {},
    },
    Items = {
        BagIDs = function() return { 0 } end,
        CountAll = function()
            local c = {}
            for _, slot in pairs(bagItems) do
                c[slot.itemID] = (c[slot.itemID] or 0) + (slot.stackCount or 1)
            end
            return c
        end,
    },
    ZONES = {
        [440] = { 1446, "Tanaris" },
        [357] = { 1444, "Feralas" },
    },
}
local handlers = {}
function FP:On(ev, fn) handlers[ev] = handlers[ev] or {}; table.insert(handlers[ev], fn) end
local function fire(ev, ...) for _, fn in ipairs(handlers[ev] or {}) do fn(ev, ...) end end
function FP:Print() end
function FP:Schedule(_, _, fn) if fn then fn() end end
FP.Goals = { Update = function() end }

assert(loadfile(dir .. "/SourceFixes.lua"))("EZGG", FP)
assert(loadfile(dir .. "/Crafting.lua"))("EZGG", FP)
local C = FP.Crafting

-- 1. FormatCD formatting
fails(C.FormatCD(0) == "READY", "FormatCD(0) is READY, got " .. tostring(C.FormatCD(0)))
fails(C.FormatCD(259200) == "3d 0h" or C.FormatCD(259200) == "3d", "FormatCD(3d) formats days cleanly, got " .. tostring(C.FormatCD(259200)))
fails(C.FormatCD(3600 * 5 + 60 * 12) == "5h 12m", "FormatCD(5h 12m) is '5h 12m', got " .. tostring(C.FormatCD(3600 * 5 + 60 * 12)))

-- 2. Leatherworking 235 (< 250): Salt Shaker cooldown shows locked + prep checklist!
local lw = { id = 165, name = "Leatherworking", skill = 235 }
local cds = C.ProfessionCooldowns(lw)
fails(#cds == 1 and cds[1].cd.key == "lw_salt", "LW has 1 cooldown (Salt Shaker)")
fails(not cds[1].unlocked and cds[1].pointsLeft == 15, "At LW 235, Salt Shaker is locked (15 skill short)")
fails(not cds[1].hasTool and #cds[1].missingMats == 1 and #cds[1].prepMissing == 2,
    "Missing Salt Shaker and Deeprock Salt flagged in prep checklist")

-- Add Salt Shaker in bags and Deeprock Salt in bank, hit LW 250 -> ready (in bank)!
bagItems[1] = { itemID = 15846, stackCount = 1 }
bankItems[8150] = 3
lw.skill = 250
skillLines[2][3] = 250
cds = C.ProfessionCooldowns(lw)
fails(cds[1].unlocked and cds[1].ready and cds[1].canCraftNow and cds[1].hasTool and cds[1].mats[1].have == 3,
    "At LW 250 with Salt Shaker (bags) + Deeprock Salt (bank), cooldown is ready and craftable")
fails(not cds[1].readyInBags and #cds[1].inBank == 1 and cds[1].inBank[1]:find("Deeprock Salt", 1, true),
    "Deeprock Salt in bank sets readyInBags=false and flags '1 Deeprock Salt' in inBank")
fails(#C.ReadyCooldownActions() == 0, "Pop-up button does NOT appear while mats are still in the bank")

-- Pin Salt Shaker to HUD tracker -> exposes clickable usable item 15846 & notes bank!
C.SetTrackedCooldown("lw_salt", true)
local cdLines, cdKeys, cdMeta = C.TrackerCooldownLines()
fails(#cdLines >= 1 and cdKeys[1] == "lw_salt" and cdLines[1]:find("Refined Deeprock Salt") and cdLines[1]:find("READY"),
    "Pinned Salt Shaker cooldown renders READY header on HUD tracker")
fails(cdMeta[1] and cdMeta[1].useItem == 15846 and cdMeta[1].sub:find("Grab from bank", 1, true),
    "Pinned Salt Shaker points out Deeprock Salt in bank")

-- Move 1 Deeprock Salt from bank to bags -> readyInBags flips TRUE & pop-up button appears!
bagItems[5] = { itemID = 8150, stackCount = 1 }
local readyActs = C.ReadyCooldownActions()
fails(#readyActs == 1 and readyActs[1].cd.key == "lw_salt" and readyActs[1].readyInBags,
    "Moving Deeprock Salt to bags makes lw_salt appear in ReadyCooldownActions()")

-- Multi-profession test: add Tailoring (250) + learned Mooncloth (18560) + 2 Felcloth in bags -> BOTH pop up!
local origGetProf, origGetProfInfo = GetProfessions, GetProfessionInfo
function GetProfessions() return 1, 2 end
function GetProfessionInfo(i)
    if i == 1 then return "Leatherworking", 133611, skillLines[2][3], 300, 0, 0, 165 end
    if i == 2 then return "Tailoring", 136249, 250, 300, 0, 0, 197 end
end
playerSpells[18560] = true
bagItems[6] = { itemID = 14256, stackCount = 2 }
readyActs = C.ReadyCooldownActions()
fails(#readyActs == 2, "Dual-profession (LW + Tailoring) exposes BOTH ready cooldowns simultaneously")

-- Active 2-day cooldown on Salt Shaker -> Salt Shaker disappears, Mooncloth stays ready!
itemCD[15846] = { nowGetTime - 3600, 259200 } -- 71h remaining
cds = C.ProfessionCooldowns(lw)
fails(not cds[1].ready and cds[1].remaining > 250000, "Active Salt Shaker cooldown reports not ready and remaining seconds")
readyActs = C.ReadyCooldownActions()
fails(#readyActs == 1 and readyActs[1].cd.key == "tailor_mooncloth",
    "After Salt Shaker goes on CD, only Mooncloth remains in ReadyCooldownActions()")

-- Alchemy with Alchemist's Stone (13503) counts as Philosopher's Stone for Transmute!
local alchStatus = C.CooldownStatus(C.COOLDOWNS[3], { id = 171, name = "Alchemy", skill = 275 },
    { [13503] = 1, [12359] = 1, [12363] = 1 }, {})
playerSpells[17187] = true
alchStatus = C.CooldownStatus(C.COOLDOWNS[3], { id = 171, name = "Alchemy", skill = 275 },
    { [13503] = 1, [12359] = 1, [12363] = 1 }, {})
fails(alchStatus.hasTool and alchStatus.readyInBags,
    "Alchemist's Stone (13503) counts as Philosopher's Stone for readyInBags Alchemy Transmute")

-- Restore single-profession mocks for downstream tests
GetProfessions, GetProfessionInfo = origGetProf, origGetProfInfo
bagItems[5], bagItems[6] = nil, nil

-- 3. Specializations: Leatherworking (Horde vs Alliance), active detection, live bag+bank item counts
bagItems[2] = { itemID = 8193, stackCount = 1 } -- 1x Nightscape Tunic (for Elemental)
bankItems[8175] = 2                              -- 2x Nightscape Pants in bank (for Tribal)
local specs = C.Specializations(lw)
fails(#specs == 3 and not specs[1].known and not specs[2].known and not specs[3].known,
    "LW lists all 3 specs (Dragonscale, Elemental, Tribal) with none learned yet")
fails(specs[1].loc.npc == "Thorkaf Dragoneye" and specs[1].loc.zone == "Badlands",
    "Horde Dragonscale trainer is Thorkaf Dragoneye in Badlands")
fails(specs[3].loc.npc == "Se'Jib" and specs[3].loc.zone == "Stranglethorn Vale",
    "Horde Tribal trainer is Se'Jib in Stranglethorn Vale")
fails(specs[1].skillOk and specs[1].levelOk, "At LW 250 & lvl 53, LW specializations meet skill/level prereqs")

-- Check Alliance trainer swaps cleanly
playerFaction = "Alliance"
local specsA = C.Specializations(lw)
fails(specsA[1].loc.npc == "Peter Galen" and specsA[1].loc.zone == "Azshara",
    "Alliance Dragonscale trainer is Peter Galen in Azshara")
fails(specsA[3].loc.npc == "Caryssia Moonhunter" and specsA[3].loc.zone == "Feralas",
    "Alliance Tribal trainer is Caryssia Moonhunter in Feralas")

-- Learn Tribal Leatherworking (10660) -> active spec detected!
playerSpells[10660] = true
specs = C.Specializations(lw)
fails(specs[3].known and C.SpecName(10660) == "Tribal" and C.HasSpec(10660),
    "IsPlayerSpell(10660) marks Tribal Leatherworking active")

-- Blacksmithing has all 5 specs (Armorsmith, Weaponsmith, Axe/Hammer/Sword masters) & parent check!
local bsSpecs = C.Specializations({ id = 164, name = "Blacksmithing", skill = 260 })
fails(#bsSpecs == 5 and bsSpecs[3].spec.parentSpec == 9787 and not bsSpecs[3].parentOk,
    "Blacksmithing lists 5 specs and gates Master Axesmith behind Weaponsmith")
playerSpells[9787] = true -- learn Weaponsmith
bsSpecs = C.Specializations({ id = 164, name = "Blacksmithing", skill = 260 })
fails(bsSpecs[3].parentOk, "Learning Weaponsmith unlocks Master Axesmith parent requirement")

-- Engineering has Gnomish & Goblin
local engSpecs = C.Specializations({ id = 202, name = "Engineering", skill = 210 })
fails(#engSpecs == 2 and engSpecs[1].spec.short == "Gnomish" and engSpecs[2].spec.short == "Goblin",
    "Engineering lists Gnomish & Goblin specializations")

-- 4. QuestieDB NPC location lookup
local zname, areaID, x, y = C.NpcLocation(7870)
fails(zname == "Tanaris" and areaID == 440 and x == 63.4 and y == 59.1,
    "C.NpcLocation resolves NPC spawn zone & coords via QuestieDB")

-- 5. Concise item stat & buff summarizer (Cooking foods, Elixirs, Gear)
fails(C.ParseItemSummaryLines({
    { leftText = "Tender Wolf Steak" },
    { leftText = "Use: Restores 1392 health over 30 sec. If you spend at least 10 seconds eating you will become well fed and gain 12 Stamina and Spirit for 15 min." },
}) == "+12 Sta, +12 Spi", "Tender Wolf Steak parses real Classic Well Fed wording (+12 Sta, +12 Spi)")

fails(C.ParseItemSummaryLines({
    { leftText = "Grilled Squid" },
    { leftText = "Use: Restores 874 health over 27 sec. Also increases your Agility by 10 for 10 min." },
}) == "+10 Agi", "Grilled Squid parses +10 Agi")

fails(C.ParseItemSummaryLines({
    { leftText = "Nightfin Soup" },
    { leftText = "Use: Restores 874 health over 27 sec. Restores 8 mana per 5 sec for 10 min." },
}) == "+8 MP5", "Nightfin Soup parses +8 MP5")

fails(C.ParseItemSummaryLines({
    { leftText = "Elixir of the Mongoose" },
    { leftText = "Use: Increases Agility by 25 and improves your chance to get a critical strike by 2% for 1 hour." },
}) == "+25 Agi, +2% Crit", "Elixir of the Mongoose parses +25 Agi, +2% Crit")

fails(C.ParseItemSummaryLines({
    { leftText = "Devilsaur Gauntlets" },
    { leftText = "+9 Stamina" },
    { leftText = "Equip: +28 Attack Power." },
    { leftText = "Equip: Improves your chance to get a critical strike by 1%." },
}) == "+9 Sta, +28 AP, +1% Crit", "Devilsaur Gauntlets parses +9 Sta, +28 AP, +1% Crit")

fails(C.ParseItemSummaryLines({
    { leftText = "Alterac Swiss" },
    { leftText = "Use: Restores 2148 health over 30 sec. Must remain seated while eating." },
}) == "2148 HP", "Plain food falls back cleanly to 2148 HP")

fails(C.ParseItemSummaryLines({
    { leftText = "Spotted Yellowtail" },
    { leftText = "Use: Restores 1392 health over 30 sec. Must remain seated while eating." },
    { leftText = "If you spend at least 10 sec eating, you will become well fed and gain 22 Spell Damage for 15 min. Additionally, experience gained from kills is increased by 5%." },
}) == "+22 SP, +5% XP", "Forever Spotted Yellowtail parses +22 SP, +5% XP")

fails(C.ParseItemSummaryLines({
    { leftText = "Forever Caster Feast" },
    { leftText = "Use: Become well fed and gain 14 Spell Damage and 10 Spirit for 15 min." },
}) == "+14 SP, +10 Spi", "Multi-stat Forever Well Fed parses +14 SP, +10 Spi")

fails(C.ParseItemSummaryLines({
    { leftText = "Healer Food" },
    { leftText = "Use: Increases healing done by up to 33 and damage done by up to 11 for all magical spells and effects for 15 min." },
}) == "+33 Heal, +11 SP", "Split Heal + Spell Damage parses +33 Heal, +11 SP")

-- 6. Recipe Set / Family Grouping (Leatherworking iconic + dynamic Forever sets, Cooking stat roles)
local lwGroups = C.GroupRecipesBySet(165, {
    { name = "Devilsaur Gauntlets", req = 290, learned = true },
    { name = "Devilsaur Leggings", req = 300, learned = false },
    { name = "Stormshroud Armor", req = 285, learned = true },
    { name = "Stormshroud Pants", req = 295, learned = true },
    { name = "Black Dragonscale Breastplate", req = 290, learned = false },
    { name = "Heavy Armor Kit", req = 150, learned = true },
    { name = "Timberwolf Tunic", req = 260, learned = false },
    { name = "Timberwolf Boots", req = 265, learned = false },
})
local byName = {}
for _, g in ipairs(lwGroups) do byName[g.name] = g end
fails(byName["Devilsaur"] and #byName["Devilsaur"].items == 2 and byName["Devilsaur"].known == 1,
    "Leatherworking groups Devilsaur set (2 items, 1 known)")
fails(byName["Stormshroud"] and #byName["Stormshroud"].items == 2,
    "Leatherworking groups Stormshroud set")
fails(byName["Black Dragonscale"] and #byName["Black Dragonscale"].items == 1,
    "Leatherworking groups Black Dragonscale set")
fails(byName["Armor Kits"] and #byName["Armor Kits"].items == 1,
    "Leatherworking groups Armor Kits utility category")
fails(byName["Timberwolf"] and #byName["Timberwolf"].items == 2,
    "Dynamic set detector auto-groups unknown custom Forever sets sharing a prefix (Timberwolf)")

local cookGroups = C.GroupRecipesBySet(185, {
    { name = "Spotted Yellowtail", req = 225, _statSummary = "+22 SP, +5% XP" },
    { name = "Grilled Squid", req = 240, _statSummary = "+10 Agi" },
    { name = "Tender Wolf Steak", req = 225, _statSummary = "+12 Sta, +12 Spi" },
})
local cByName = {}
for _, g in ipairs(cookGroups) do cByName[g.name] = g end
fails(cByName["Spell Power & Caster Food"] and cByName["Spell Power & Caster Food"].items[1].name == "Spotted Yellowtail",
    "Cooking groups Spotted Yellowtail under Spell Power & Caster Food")
fails(cByName["Melee & Hunter Stat Food"] and cByName["Melee & Hunter Stat Food"].items[1].name == "Grilled Squid",
    "Cooking groups Grilled Squid under Melee & Hunter Stat Food")
fails(cByName["Stamina & Spirit Food"] and cByName["Stamina & Spirit Food"].items[1].name == "Tender Wolf Steak",
    "Cooking groups Tender Wolf Steak under Stamina & Spirit Food")

-- 7. Profession cooldown 32-bit GetTime() wrap-around (49.71d) unwrap + saved auto-heal
do
    local WRAP = 4294967.296
    local origGetTime, origTime, origCContainer = GetTime, time, C_Container
    local fakeNow = 1200.0
    local fakeUnix = 1797018900
    GetTime = function() return fakeNow end
    time = function() return fakeUnix end
    -- Simulate Salt Shaker started 24h BEFORE OS boot: start = fakeNow - 86400 + 2^32/1000
    local wrappedStart = (fakeNow - 86400) + WRAP
    local dur3d = 72 * 3600
    C_Container = {
        GetItemCooldown = function(id)
            if id == 15846 then return wrappedStart, dur3d, 1 end
            return 0, 0, 1
        end,
    }
    local saltCD = C.COOLDOWNS[1]
    local st = C.CooldownStatus(saltCD, { skill = 300 }, { [15846] = 1, [8150] = 2 }, {})
    -- Expected remaining: 48h (172800s), NOT 51d 17h!
    fails(st and math.abs(st.remaining - 172800) < 5,
        "Salt Shaker 32-bit wrapped start unwraps to ~48h instead of 51d, got " .. tostring(st and st.remaining))
    fails(C.FormatCD(st.remaining) == "2d 0h", "formatted unwrapped CD is 2d 0h, got " .. tostring(C.FormatCD(st.remaining)))

    -- Also verify auto-heal of an already-saved 51d wrapped timestamp when live API returns 0 (e.g. tool banked)
    C_Container = { GetItemCooldown = function() return 0, 0, 1 end }
    FP.db.profCDs[saltCD.key] = fakeUnix + math.floor(WRAP + 167877) -- ~51.65 days ahead
    local st2 = C.CooldownStatus(saltCD, { skill = 300 }, { [8150] = 2 }, { [15846] = 1 })
    fails(st2 and math.abs(st2.remaining - 167877) < 5,
        "Auto-heals already-saved 51d wrapped profCD timestamp down to ~1d 22h, got " .. tostring(st2 and st2.remaining))
    fails(FP.db.profCDs[saltCD.key] - fakeUnix < 200000, "Healed timestamp persisted back to FP.db.profCDs")

    GetTime, time, C_Container = origGetTime, origTime, origCContainer
end

-- NEW_RECIPE_LEARNED for a profession EZGG never scanned must NOT count as a scan
-- (the "open it once so EZGG can scan" prompt stays), but the new recipe is still known.
do
    local ENCH, NEWREC, NEWREC2, OTHER = 333, 990001, 990002, 990003
    local origProfs, origInfo, origLibStub = GetProfessions, GetProfessionInfo, _G.LibStub
    function GetProfessions() return 1 end
    function GetProfessionInfo() return "Enchanting", 1, 200, 300, 0, 0, ENCH end
    local fakeLib = {
        HasProfession = function() return true end,
        HasRecipe = function(_, prof, id) return prof == ENCH and (id == NEWREC or id == NEWREC2 or id == OTHER) end,
        GetRecipes = function() return {} end,
    }
    _G.LibStub = function() return fakeLib end
    FP.db.learned[ENCH] = nil
    FP.db.learnedUnscanned = nil

    fire("NEW_RECIPE_LEARNED", NEWREC)
    fails(not C.HasScan(ENCH), "a recipe learned before any scan doesn't make the profession look scanned")
    fails(FP.db.learned[ENCH] == nil, "no one-recipe learned cache is created for an unscanned profession")
    fails(C.IsLearned(ENCH, NEWREC), "the newly learned recipe still counts as learned before the scan")
    fails(not C.IsLearned(ENCH, OTHER), "other recipes aren't learned")

    -- Opening the profession performs the real scan: HasScan turns true and the interim list is dropped.
    C_TradeSkillUI = {
        GetBaseProfessionInfo = function() return { professionID = ENCH, skillLevel = 200 } end,
        GetAllRecipeIDs = function() return { NEWREC, OTHER } end,
        GetRecipeInfo = function(id) return { learned = (id == NEWREC) } end,
    }
    fire("TRADE_SKILL_SHOW")
    fails(C.HasScan(ENCH), "opening the profession scans it")
    fails(C.IsLearned(ENCH, NEWREC) and not C.IsLearned(ENCH, OTHER), "scan result drives IsLearned")
    fails(not (FP.db.learnedUnscanned and FP.db.learnedUnscanned[ENCH]), "interim learned list cleared by the scan")

    -- After a scan, newly learned recipes go straight into the scanned cache.
    fire("NEW_RECIPE_LEARNED", NEWREC2)
    fails(FP.db.learned[ENCH][NEWREC2] == true and C.IsLearned(ENCH, NEWREC2), "recipe learned after a scan joins the scan cache")

    C_TradeSkillUI = nil
    GetProfessions, GetProfessionInfo, _G.LibStub = origProfs, origInfo, origLibStub
end

-- C.UnwrapCooldownStart: shared by the HUD tracker's item-button swipe.
do
    local origGetTime = GetTime
    GetTime = function() return 1000 end
    local WRAP = 4294967.296
    fails(math.abs(C.UnwrapCooldownStart(1000 - 3600 + WRAP) - (1000 - 3600)) < 0.001, "wrapped start unwrapped")
    fails(C.UnwrapCooldownStart(990) == 990, "normal start untouched")
    fails(C.UnwrapCooldownStart(nil) == nil, "nil start untouched")
    GetTime = origGetTime
end

local originalCooldowns, scans = C.ProfessionCooldowns, 0
C.ProfessionCooldowns = function()
    scans = scans + 1
    return {}
end
fire("SPELL_UPDATE_COOLDOWN")
fails(scans == 1, "One cooldown snapshot per refresh")
C.ProfessionCooldowns = originalCooldowns

-- Skill-up chance: Classic (gray - skill) / (gray - yellow), plus Working Overtime per rank.
do
    local diff = { 255, 275, 285, 295 }   -- Heavy Scorpid Belt
    local function near(a, b) return math.abs(a - b) < 1e-9 end
    local origBonus = C.OvertimeBonus
    C.OvertimeBonus = function() return 0, 0 end
    fails(C.Chance(diff, 270, 255, true) == 1, "orange is 100%")
    fails(near(C.Chance(diff, 286, 255, true), 0.45), "green at 286 is 45%")
    fails(C.Chance(diff, 295, 255, true) == 0, "gray is 0%")
    C.OvertimeBonus = function() return 0.20, 2 end
    fails(near(C.Chance(diff, 286, 255, true), 0.65), "Working Overtime 2 adds 20%")
    fails(near(C.Chance(diff, 286, 255, true, true), 0.45), "noBonus leaves Working Overtime out")
    fails(C.Chance(diff, 295, 255, true) == 0, "Working Overtime never lifts gray")
    C.OvertimeBonus = origBonus
end

-- Legacy perks: found by name in the trait tree, value read from the tooltip at a rank,
-- else a per-rank guess.
do
    local nodes = {
        [1] = { currentRank = 2, maxRanks = 5, activeEntry = { entryID = 11 } },
        [2] = { currentRank = 1, maxRanks = 5, activeEntry = { entryID = 12 } },
    }
    local defs = { [11] = { spellID = 9001 }, [12] = { spellID = 1225451 } }
    C_Traits = {
        GetConfigIDBySystemID = function() return 77 end,
        GetConfigInfo = function() return { treeIDs = { 1187 } } end,
        GetTreeNodes = function() return { 1, 2 } end,
        GetNodeInfo = function(_, id) return nodes[id] end,
        GetEntryInfo = function(_, id) return { definitionID = id } end,
        GetDefinitionInfo = function(id) return defs[id] end,
    }
    C_Spell = { GetSpellName = function(id) return ({ [9001] = "Master Chef", [1225451] = "Working Overtime" })[id] end }
    C_TooltipInfo = { GetTraitEntry = function(entryID, rank)
        if entryID == 11 then return { lines = { { leftText = "Master Chef" }, { leftText = "Cooking recipes have a " .. (rank * 6) .. "% chance to create an extra result." } } } end
        return nil
    end }
    fire("TRAIT_CONFIG_UPDATED")
    local v, rank, max, best = C.MasterChef()
    fails(math.abs(v - 0.12) < 1e-9 and rank == 2 and max == 5 and math.abs(best - 0.30) < 1e-9,
        "Master Chef read from its tooltip: " .. tostring(v) .. " " .. tostring(best))
    local ob, orank = C.OvertimeBonus()
    fails(math.abs(ob - 0.10) < 1e-9 and orank == 1, "no tooltip: Working Overtime falls back to 10% per rank")
    C_Traits, C_Spell, C_TooltipInfo = nil, nil, nil
    fire("TRAIT_CONFIG_UPDATED")
    fails(C.MasterChef() == 0, "no Legacy tree: no Master Chef")
end

-- Craft buttons open a closed profession through a secure button (like the spellbook does),
-- never from add-on code: C_TradeSkillUI.OpenTradeSkill from add-on code taints the game's
-- window manager, and later every bag right-click is blocked until /reload.
do
    local inCombat = false
    local origCF, origUIParent, origICL, origPrint = _G.CreateFrame, _G.UIParent, _G.InCombatLockdown, FP.Print
    local said = {}
    function FP:Print(m) said[#said + 1] = m end
    _G.InCombatLockdown = function() return inCombat end
    _G.UIParent = { GetEffectiveScale = function() return 1 end }
    local made
    _G.CreateFrame = function(_, name, _, template)
        local f = { attrs = {}, scripts = {}, shown = false, template = template, name = name }
        function f:SetAttribute(k, v) self.attrs[k] = v end
        function f:GetAttribute(k) return self.attrs[k] end
        function f:SetScript(k, fn) self.scripts[k] = fn end
        function f:GetScript(k) return self.scripts[k] end
        function f:SetFrameStrata() end
        function f:RegisterForClicks() end
        function f:ClearAllPoints() self.point = nil end
        function f:SetPoint(...) self.point = { ... } end
        function f:SetSize(w, h) self.w, self.h = w, h end
        function f:Show() self.shown = true end
        function f:Hide() self.shown = false end
        made = f
        return f
    end
    local opened = false
    C_TradeSkillUI = {
        OpenTradeSkill = function() opened = true end,
        OpenRecipe = function() opened = true end,
    }
    local tips = 0
    local btn = { locked = false }
    function btn:GetLeft() return 100 end
    function btn:GetBottom() return 50 end
    function btn:GetWidth() return 60 end
    function btn:GetHeight() return 16 end
    function btn:GetEffectiveScale() return 1 end
    function btn:LockHighlight() self.locked = true end
    function btn:UnlockHighlight() self.locked = false end
    function btn:GetScript(k) if k == "OnEnter" then return function() tips = tips + 1 end end end

    -- Leatherworking (165) isn't open: the opener covers the button and casts the profession.
    C.CoverWithOpener(btn, 165, " to make Wicked Leather Belt")
    local o = made
    fails(o and o.template == "SecureActionButtonTemplate" and o.shown, "a secure opener covers the Craft button")
    fails(o.attrs.type1 == "spell" and o.attrs.spell1 == "Leatherworking", "it casts the profession spell: " .. tostring(o.attrs.spell1))
    fails(o.point and o.point[2] == UIParent and o.point[4] == 100 and o.point[5] == 50 and o.w == 60 and o.h == 16,
        "placed over the button by screen position, not anchored to it")
    fails(btn.locked, "the Craft button stays highlighted under it")
    o.scripts.OnEnter(o)
    fails(tips == 1, "the Craft button's tooltip still shows")
    o.scripts.PostClick(o)
    fails(not o.shown and not btn.locked, "after the click the opener steps aside")
    fails(said[#said] and said[#said]:find("Opened Leatherworking", 1, true) and said[#said]:find("Wicked Leather Belt", 1, true),
        "says the next click crafts: " .. tostring(said[#said]))

    -- Already open: the click goes to the Craft button itself.
    C_TradeSkillUI.GetBaseProfessionInfo = function() return { professionID = 165 } end
    C.CoverWithOpener(btn, 165)
    fails(not o.shown, "no opener when the profession is already open")
    C_TradeSkillUI.GetBaseProfessionInfo = nil

    -- Never shown in combat, and out of the way as soon as combat starts.
    inCombat = true
    C.CoverWithOpener(btn, 165)
    fails(not o.shown, "no opener in combat")
    inCombat = false
    C.CoverWithOpener(btn, 165)
    fails(o.shown, "covers again out of combat")
    fire("PLAYER_REGEN_DISABLED")
    fails(not o.shown, "entering combat hides the opener")
    C.CoverWithOpener(btn, 165)
    fire("TRADE_SKILL_SHOW")
    fails(not o.shown, "the profession opening hides it")

    fails(not opened, "EZGG never opens a profession window from add-on code")
    C_TradeSkillUI = nil
    _G.CreateFrame, _G.UIParent, _G.InCombatLockdown, FP.Print = origCF, origUIParent, origICL, origPrint
end

print("OK crafting")
