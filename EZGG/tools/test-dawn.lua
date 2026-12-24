-- Offline test of Dawn.lua (Argent Dawn On/Off button) with stubbed WoW APIs.
--   luajit tools/test-dawn.lua addon/EZGG
local dir = (arg[1] or "addon/EZGG") .. "/"
local handlers, printed = {}, {}
local FP = { db = {} }
function FP:On(ev, fn) handlers[ev] = handlers[ev] or {}; table.insert(handlers[ev], fn) end
function FP:Print(m) printed[#printed + 1] = m end
function FP:Schedule(_, _, fn) fn() end
local function fire(ev, ...) for _, fn in ipairs(handlers[ev] or {}) do fn(ev, ...) end end
local function fails(c, m) if not c then print("FAIL: " .. m); os.exit(1) end end
local function lastPrint() return printed[#printed] or "" end

-- A do-anything frame
local function mock()
    local f = { shown = false, text = "" }
    return setmetatable(f, { __index = function(t, k)
        if k == "Show" then return function(s) s.shown = true end end
        if k == "Hide" then return function(s) s.shown = false end end
        if k == "IsShown" then return function(s) return s.shown end end
        if k == "SetText" then return function(s, x) s.text = x end end
        if k == "GetStringWidth" then return function() return 40 end end
        if k == "GetWidth" then return function() return 58 end end
        if k == "GetFont" then return function() return "Fonts\\ARIALN.TTF" end end
        if k == "GetScale" then return function() return 1 end end
        if k == "CreateTexture" or k == "CreateFontString" then return function() return mock() end end
        if k == "SetDesaturated" then return function(s, v) s.desat = v end end
        return function() end
    end })
end
function CreateFrame() return mock() end
UIParent = mock()
GameTooltip = mock()
GameTooltip.IsOwned = function() return false end
local borders = {}
FP.Theme = {
    C = { HUD_BG = {}, ACCENT_BORDER = "accentBorder", ACCENT = "accent", GOLD = "gold" },
    Backdrop = function() end,
    SetBorderColor = function(f, c) borders[f] = c end,
    FormatHint = function(s) return s end,
}

-- Items: [id] = { name, ilvl, quality }
local ITEMS = {
    [12846] = { "Argent Dawn Commission", 1, 2 },
    [13209] = { "Seal of the Dawn", 1, 2 },
    [11815] = { "Hand of Justice", 58, 3 },
    [13965] = { "Blackhand's Breadth", 62, 3 },
    [1404]  = { "Tidal Charm", 30, 2 },
    [11122] = { "Carrot on a Stick", 99, 2 },
    [2589]  = { "Linen Cloth", 5, 1, "" },
}
FP.Items = { Name = function(id) return ITEMS[id] and ITEMS[id][1] or ("item " .. id) end }
function GetItemInfo(id) local i = ITEMS[id]; if i then return i[1], nil, i[3], i[2], nil, nil, nil, nil, i[4] or "INVTYPE_TRINKET" end end
C_Item = {
    GetItemIconByID = function(id) return "icon" .. id end,
    EquipItemByName = function(id, slot)
        -- find in bags, swap with the slot
        for b, list in pairs(BAGS) do
            for s, bid in pairs(list) do
                if bid == id then
                    list[s] = EQUIP[slot]
                    EQUIP[slot] = id
                    fire("PLAYER_EQUIPMENT_CHANGED", slot)
                    return
                end
            end
        end
    end,
}
EQUIP = { [13] = 11815, [14] = 1404 }
BAGS = { [0] = { 12846 } }
function GetInventoryItemID(_, slot) return EQUIP[slot] end
C_Container = {
    GetContainerNumSlots = function(bag) return BAGS[bag] and 16 or 0 end,
    GetContainerItemInfo = function(bag, slot)
        local id = BAGS[bag] and BAGS[bag][slot]
        return id and { itemID = id } or nil
    end,
}
local combat = false
function InCombatLockdown() return combat end
local zone = "Durotar"
function GetRealZoneText() return zone end
function GetTime() return 100 end

assert(loadfile(dir .. "Dawn.lua"))("EZGG", FP)
local D = FP.Dawn

-- 1. Carrying the Commission: the button shows, OFF
fire("PLAYER_ENTERING_WORLD")
fails(D.State() == "off", "button shows OFF while the Commission is in your bags")
fails(D.WorstSlot() == 14, "Tidal Charm (ilvl 30) is the weakest trinket")

-- 2. Click: on, in place of Tidal Charm
D.Toggle()
fails(EQUIP[14] == 12846 and EQUIP[13] == 11815, "Commission went into the bottom slot")
fails(BAGS[0][1] == 1404, "Tidal Charm went to the bag")
fails(D.State() == "on", "button shows ON")
fails(lastPrint():find("in place of Tidal Charm", 1, true), "says what it replaced: " .. lastPrint())

-- 3. Click again: Tidal Charm back
D.Toggle()
fails(EQUIP[14] == 1404 and BAGS[0][1] == 12846, "Tidal Charm swapped back")
fails(FP.db.dawn.restore == nil, "record cleared")
fails(D.State() == "off", "OFF again")

-- 4. In combat: waits for the fight to end
combat = true
D.Toggle()
fails(EQUIP[14] == 1404, "no swap in combat")
fails(lastPrint():find("when combat ends", 1, true), "says it'll wait")
combat = false
fire("PLAYER_REGEN_ENABLED")
fails(EQUIP[14] == 12846, "swapped on after combat")
D.Toggle()
fails(EQUIP[14] == 1404, "and back off")
-- A second click in combat cancels
combat = true
D.Toggle(); D.Toggle()
fails(lastPrint():find("cancelled", 1, true), "second click cancels: " .. lastPrint())
combat = false
fire("PLAYER_REGEN_ENABLED")
fails(EQUIP[14] == 1404, "cancelled switch does nothing")

-- 5. Choosing the slot
D.Config().replace = 13
fails(D.WorstSlot() == 13, "right-click choice: top slot")
D.Config().replace = "auto"
EQUIP[14] = 13965   -- Blackhand's Breadth (62) beats Hand of Justice (58)
fails(D.WorstSlot() == 13, "Hand of Justice is now weakest")
EQUIP[14] = 1404
EQUIP[13] = nil
fails(D.WorstSlot() == 13, "an empty slot is used first")
D.Toggle()
fails(EQUIP[13] == 12846, "Commission into the empty slot")
EQUIP[13] = 11815; BAGS[0][2] = nil   -- reset by hand below
FP.db.dawn.restore = nil

-- 6. The upgrade wins: Seal of the Dawn in bags is preferred
EQUIP = { [13] = 11815, [14] = 1404 }
BAGS = { [0] = { 12846, 13209 } }
fails(D.InBags() == 13209, "Seal of the Dawn preferred over the Commission")

-- 7. Swapped off by hand: the record is forgotten. Put on by hand: EZGG saw what it replaced.
D.Toggle()
fails(EQUIP[14] == 13209, "Seal on")
EQUIP[14] = 1404; BAGS[0] = { 12846, 13209 }; fire("PLAYER_EQUIPMENT_CHANGED", 14)
fails(FP.db.dawn.restore == nil, "manual swap clears the record")
EQUIP[14] = 13209; BAGS[0] = { 12846, 1404 }; fire("PLAYER_EQUIPMENT_CHANGED", 14)
fails(FP.db.dawn.restore and FP.db.dawn.restore.itemID == 1404, "a Dawn trinket put on by hand remembers what it replaced")
D.Toggle()
fails(EQUIP[14] == 1404, "and swaps that back")

-- 7b. On before EZGG was watching (nothing remembered): your best bag trinket goes on
FP.db.dawn.restore, FP.db.dawn.seen = nil, {}
EQUIP = { [13] = 11815, [14] = 12846 }
BAGS = { [0] = { 1404, 2589, 13965 } }
printed = {}
D.Toggle()
fails(EQUIP[14] == 13965, "best trinket in the bags (Blackhand's Breadth, 62) goes on, got " .. tostring(EQUIP[14]) .. " / " .. table.concat(printed, " // "))
fails(lastPrint():find("best trinket", 1, true), "says it picked your best trinket: " .. lastPrint())
-- No trinket in the bags at all: just take it off
EQUIP = { [13] = 11815, [14] = 12846 }
BAGS = { [0] = { 2589 } }
PickupInventoryItem = function(slot) CURSOR = EQUIP[slot]; EQUIP[slot] = nil end
CursorHasItem = function() return CURSOR ~= nil end
PutItemInBackpack = function() table.insert(BAGS[0], CURSOR); CURSOR = nil end
D.Toggle()
fails(EQUIP[14] == nil and BAGS[0][2] == 12846, "no other trinket: Commission goes back to the bags")

-- 7c. The game put it in the other slot than asked: the record follows the real slot
EQUIP = { [13] = 11815, [14] = 1404 }
BAGS = { [0] = { 12846 } }
fire("PLAYER_ENTERING_WORLD")
FP.db.dawn.restore = nil
local realEquip = C_Item.EquipItemByName
C_Item.EquipItemByName = function(id) return realEquip(id, 13) end
D.Toggle()
C_Item.EquipItemByName = realEquip
fails(EQUIP[13] == 12846, "game used the top slot")
fails(FP.db.dawn.restore.slot == 13 and FP.db.dawn.restore.itemID == 11815, "record moved to the top slot and Hand of Justice")
D.Toggle()
fails(EQUIP[13] == 11815 and EQUIP[14] == 1404, "Hand of Justice back in the top slot")

-- 8. Zones: gold OFF in the Plaguelands and a chat nudge on arrival
EQUIP = { [13] = 11815, [14] = 1404 }
BAGS = { [0] = { 12846 } }
zone = "Eastern Plaguelands"
printed = {}
fire("ZONE_CHANGED_NEW_AREA")
fails(D.InDawnZone(), "Eastern Plaguelands is a Dawn zone")
fails(lastPrint():find("Scourgestones drop here", 1, true), "nudge on arrival: " .. lastPrint())
D.Toggle()
zone = "Orgrimmar"
printed = {}
fire("ZONE_CHANGED_NEW_AREA")
fails(lastPrint():find("Left the Plaguelands", 1, true), "nudge on leaving with it on")
D.Toggle()

-- 9. Not carried: hidden. Hidden by choice: hidden.
BAGS = { [0] = {} }
fails(D.State() == nil, "no Commission, no button")
BAGS = { [0] = { 12846 } }
D.Config().shown = false
fails(D.State() == nil, "hidden when turned off")

-- 10. The Carrot goes on over the Commission for a ride: turning Dawn off afterwards puts your
-- real trinket back, not the Carrot
D.Config().shown = true
local function equip(id, slot) C_Item.EquipItemByName(id, slot) end
local function reset()
    EQUIP = { [13] = 13965, [14] = 11815 }
    BAGS = { [0] = { 12846, 11122, 1404 } }
    FP.db.dawn.restore, FP.db.dawn.seen = nil, nil
    FP.db.travel = { slots = { [14] = { id = 11122 } }, savedNormal = {} }
    fire("PLAYER_ENTERING_WORLD")
end
reset()
D.Toggle()
fails(EQUIP[14] == 12846, "Commission on before the ride")
equip(11122, 14); equip(12846, 14)          -- mount, dismount
D.Toggle()
fails(EQUIP[14] == 11815, "Hand of Justice back after a ride, got " .. tostring(EQUIP[14]))
-- The Carrot saved by an older version isn't used; nor is it ever your "best" trinket
reset()
EQUIP[14] = 12846; BAGS[0] = { 11815, 11122, 1404 }
FP.db.dawn.restore = { slot = 14, itemID = 11122, dawnID = 12846 }
FP.db.dawn.seen = { [13] = 13965, [14] = 11122 }
D.Toggle()
fails(EQUIP[14] == 11815, "old saved Carrot ignored, best real trinket on, got " .. tostring(EQUIP[14]))
-- Turned on while mounted: remembers the trinket under the Carrot, and stays on at dismount
reset()
equip(11122, 14); FP.db.travel.savedNormal[14] = { id = 11815 }
D.Toggle()
fails(EQUIP[14] == 12846 and not FP.db.travel.savedNormal[14], "Dawn on mid-ride, and Travel leaves it on")
D.Toggle()
fails(EQUIP[14] == 11815, "then off: Hand of Justice, got " .. tostring(EQUIP[14]))
-- Same, with the Commission itself under the Carrot
reset()
D.Toggle()
equip(11122, 14); FP.db.travel.savedNormal[14] = { id = 12846 }
D.Toggle(); D.Toggle()
fails(EQUIP[14] == 11815, "Commission under the Carrot: still Hand of Justice, got " .. tostring(EQUIP[14]))
FP.db.travel = nil

print("OK test-dawn")
