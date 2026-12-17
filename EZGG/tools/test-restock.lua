-- Offline unit tests for Restock.lua:
--   1. LevelNotes respects ExpectedVendorRank (no false "upgrade" nag for lvl 45 food/drink at 60).
--   2. LevelNotes combines food & drink into one sentence instead of repeating itself, and names
--      the available vendor tier instead of "; you're 60".
--   3. CityReminder, LeavingWarning, and low-stock alerts report count/target consistently in
--      both chat and on-screen alerts (matching the counter tooltip and vendor panel).
-- Usage: luajit tools/test-restock.lua addon/EZGG

local dir = (arg[1] or "addon/EZGG"):gsub("[/\\]+$", "") .. "/"
local function fails(cond, msg)
    if not cond then
        io.stderr:write("FAIL: " .. tostring(msg) .. "\n")
        os.exit(1)
    end
end

local playerLevel = 60
local now = 1000
function UnitLevel() return playerLevel end
function UnitExists() return false end
function GetInventoryItemID() return nil end
function IsResting() return false end
function GetTime() return now end
function time() return 1700000000 end
function geterrorhandler() return function(e) error(e, 0) end end
C_Timer = { After = function(_, fn) fn() end }
DEFAULT_CHAT_FRAME = { AddMessage = function() end }

-- Catalog of test items: [id] = { name, classID, subClassID, ilvl, minLevel, spell }
local ITEMS = {
    [159]   = { "Refreshing Spring Water", 0, 5, 1,  0,  "Drink" },
    [117]   = { "Tough Jerky",             0, 5, 1,  0,  "Food" },
    [1708]  = { "Sweet Nectar",            0, 5, 35, 25, "Drink" },
    [3771]  = { "Wild Hog Shank",          0, 5, 35, 25, "Food" },
    [1645]  = { "Moonberry Juice",         0, 5, 45, 35, "Drink" },
    [4599]  = { "Cured Ham Steak",         0, 5, 45, 35, "Food" },
    [8766]  = { "Morning Glory Dew",       0, 5, 55, 45, "Drink" },
    [8952]  = { "Roasted Quail",           0, 5, 55, 45, "Food" },
    [99055] = { "Forever Feast Bread",     0, 5, 60, 55, "Food" },
    [13444] = { "Major Mana Potion",       0, 1, 55, 49, "Restore Mana" },
}

C_Item = {
    GetItemInfoInstant = function(id)
        local t = ITEMS[id]
        if not t then return nil end
        return id, nil, nil, nil, nil, t[2], t[3]
    end,
    GetItemInfo = function(id)
        local t = ITEMS[id]
        if not t then return nil end
        return t[1], nil, 1, t[4], t[5]
    end,
    GetItemSpell = function(id)
        local t = ITEMS[id]
        return t and t[6] or nil
    end,
}

local bags = {}
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and #bags or 0 end,
    GetContainerItemInfo = function(bag, slot)
        if bag ~= 0 then return nil end
        return bags[slot]
    end,
}

local printed, screenAlerts = {}, {}
local FP = {
    CATEGORIES = {
        { key = "food",    label = "Food",         short = "Food" },
        { key = "drink",   label = "Drink",        short = "Drink" },
        { key = "manapot", label = "Mana potions", short = "MP pots" },
    },
    db = {
        cats = {
            food    = { enabled = true, min = 10, target = 20 },
            drink   = { enabled = true, min = 10, target = 20 },
            manapot = { enabled = true, min = 5,  target = 8 },
        },
        tracked = {},
        triggers = { city = true, leaving = true, low = true, bank = true, pet = true },
        screenAlert = true,
        sound = false,
        seen = {},
    },
    Merchant = {
        Update = function() end,
        SellersText = function(cat)
            if cat == "manapot" then return "Evie Whirlbrew (Alchemy Supplies)" end
            return nil
        end,
    },
    ScreenAlert = function(msg, _, kind)
        screenAlerts[#screenAlerts + 1] = { msg = msg, kind = kind }
    end,
}
function FP:On() return true end
function FP:Schedule(_, _, fn) fn() end
function FP:Print(msg) printed[#printed + 1] = msg end

assert(loadfile(dir .. "Items.lua"))("EZGG", FP)
assert(loadfile(dir .. "Restock.lua"))("EZGG", FP)
local I, R = FP.Items, FP.Restock

local function setBags(list)
    bags = list
    FP:Refresh()
end

-- 1. Level 60 with lvl 45 food & lvl 45 drink: NO upgrade warning!
playerLevel = 60
setBags({
    { itemID = 8952, stackCount = 18 },
    { itemID = 8766, stackCount = 40 },
    { itemID = 13444, stackCount = 6 },
})
local notes = R.LevelNotes()
fails(#notes == 0, "lvl 60 with lvl 45 food & drink should produce no LevelNotes, got: " .. tostring(notes[1]))

-- 2. Level 60 with lvl 35 food & lvl 35 drink: ONE combined sentence, names lvl 45 available.
setBags({
    { itemID = 4599, stackCount = 15 },
    { itemID = 1645, stackCount = 20 },
    { itemID = 13444, stackCount = 6 },
})
notes = R.LevelNotes()
fails(#notes == 1, "both behind at same tier should combine into 1 sentence, got " .. #notes)
fails(notes[1] == "Your best food and drink are for level 35 (level 45 is available). Time for an upgrade.",
    "unexpected combined note: " .. tostring(notes[1]))

-- 3. Level 60 with lvl 25 food & lvl 35 drink: ONE combined sentence with both levels.
setBags({
    { itemID = 3771, stackCount = 15 },
    { itemID = 1645, stackCount = 20 },
})
notes = R.LevelNotes()
fails(#notes == 1, "both behind at different levels should still combine into 1 sentence, got " .. #notes)
fails(notes[1] == "Your best food is for level 25 and drink is for level 35 (level 45 is available). Time for an upgrade.",
    "unexpected mixed combined note: " .. tostring(notes[1]))

-- 4. Level 40 with lvl 25 food & lvl 35 drink: only food warned (lvl 35 available).
playerLevel = 40
setBags({
    { itemID = 3771, stackCount = 15 },
    { itemID = 1645, stackCount = 20 },
})
notes = R.LevelNotes()
fails(#notes == 1 and notes[1] == "Your best food is for level 25 (level 35 is available). Time for an upgrade.",
    "unexpected single-category note: " .. tostring(notes[1]))

-- 5. Level 20 with minLevel=0 starter food: displays "level 1", never "level 0".
playerLevel = 20
setBags({
    { itemID = 117, stackCount = 15 },
})
notes = R.LevelNotes()
fails(#notes == 1 and notes[1] == "Your best food is for level 1 (level 15 is available). Time for an upgrade.",
    "minLevel 0 food should display as level 1, got: " .. tostring(notes[1]))

-- 6. Level 25 with lvl 15/25 grace check: level 30 with lvl 25 food has no nag; level 25 with lvl 15 food has grace.
playerLevel = 25
ITEMS[1205] = { "Melon Juice", 0, 5, 25, 15, "Drink" }
setBags({ { itemID = 1205, stackCount = 15 } })
notes = R.LevelNotes()
fails(#notes == 0, "lvl 25 with lvl 15 drink should stay within grace window, got: " .. tostring(notes[1]))

-- 7. Forever unlimited lvl 55 vendor food raises expected tier to 55 for food only.
playerLevel = 60
I.Remember("food", 99055, I.Classify(99055), true)
setBags({
    { itemID = 8952, stackCount = 18 },
    { itemID = 8766, stackCount = 40 },
})
notes = R.LevelNotes()
fails(#notes == 1 and notes[1] == "Your best food is for level 45 (level 55 is available). Time for an upgrade.",
    "unlimited lvl 55 vendor food should warn for food only, got: " .. tostring(notes[1]))
FP.db.seen = {}

-- 8. Consistent count/target (4/8) across CityReminder, LeavingWarning, checkLow, and ScreenAlert.
printed, screenAlerts = {}, {}
setBags({
    { itemID = 8952, stackCount = 18 },
    { itemID = 8766, stackCount = 40 },
    { itemID = 13444, stackCount = 6 },
})
-- Drop from 6 -> 4 (crosses below min=5, target=8)
printed, screenAlerts = {}, {}
now = now + 200
setBags({
    { itemID = 8952, stackCount = 18 },
    { itemID = 8766, stackCount = 40 },
    { itemID = 13444, stackCount = 4 },
})
fails(#printed == 1 and printed[1] == "Running low on mana potions (4/8, min 5).",
    "unexpected checkLow chat: " .. tostring(printed[1]))
fails(#screenAlerts == 1 and screenAlerts[1].msg == "Low: MP pots 4/8",
    "unexpected checkLow banner: " .. tostring(screenAlerts[1] and screenAlerts[1].msg))

-- CityReminder: chat + banner both show 4/8, and NO food/drink upgrade spam at 60!
printed, screenAlerts = {}, {}
now = now + 200
R.CityReminder()
fails(#printed == 1 and printed[1] == "You're in town. Restock: Mana potions 4/8 (Evie Whirlbrew (Alchemy Supplies)).",
    "unexpected CityReminder chat: " .. tostring(printed[1]))
fails(#screenAlerts == 1 and screenAlerts[1].msg == "Restock: MP pots 4/8",
    "unexpected CityReminder banner: " .. tostring(screenAlerts[1] and screenAlerts[1].msg))

-- LeavingWarning: chat + banner both show 4/8.
printed, screenAlerts = {}, {}
now = now + 200
R.LeavingWarning("Leaving town")
fails(#printed == 1 and printed[1] == "Leaving town while short on Mana potions 4/8.",
    "unexpected LeavingWarning chat: " .. tostring(printed[1]))
fails(#screenAlerts == 1 and screenAlerts[1].msg == "Still short! Restock: MP pots 4/8",
    "unexpected LeavingWarning banner: " .. tostring(screenAlerts[1] and screenAlerts[1].msg))

print("OK restock tests")
