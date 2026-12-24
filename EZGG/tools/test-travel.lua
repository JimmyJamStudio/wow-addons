-- Offline test of FP.Travel (Travel Mode / mount-speed gear swap & auto-lock) in Macros.lua.
--   luajit tools/test-travel.lua addon/EZGG
local dir = (arg[1] or "addon/EZGG") .. "/"
local FP = { db = {} }
local handlers = {}
function FP:On(ev, fn) handlers[ev] = handlers[ev] or {}; table.insert(handlers[ev], fn); return true end
local printed = {}
function FP:Print(m) printed[#printed + 1] = m end
function FP:Schedule(_, _, fn) fn() end
local function fire(ev) for _, fn in ipairs(handlers[ev] or {}) do fn(ev) end end
local function fails(c, m) if not c then print("FAIL: " .. m); os.exit(1) end end

local ITEM_INFO = {
    [11122] = { "INVTYPE_TRINKET", 134000, "Carrot on a Stick" },
    [20001] = { "INVTYPE_HAND",    134001, "Swift Rider Gloves" },
    [20002] = { "INVTYPE_HAND",    134002, "Devilsaur Gauntlets" },
    [20003] = { "INVTYPE_FEET",    134003, "Mithril Spur Boots" },
    [20004] = { "INVTYPE_FEET",    134004, "Combat Boots" },
    [20005] = { "INVTYPE_TRINKET", 134005, "Blackhand's Breadth" },
}
local LINK = {
    [11122] = "|cff1eff00|Hitem:11122::::::::60:::::::|h[Carrot on a Stick]|h|r",
    [20001] = "|cff0070dd|Hitem:20001::::::::60:::::::|h[Swift Rider Gloves]|h|r",
    [20002] = "|cff0070dd|Hitem:20002::::::::60:::::::|h[Devilsaur Gauntlets]|h|r",
    [20003] = "|cff0070dd|Hitem:20003:464:::::::60:::::::|h[Mithril Spur Boots]|h|r", -- enchant 464 = Mithril Spurs!
    [20004] = "|cff0070dd|Hitem:20004::::::::60:::::::|h[Combat Boots]|h|r",
    [20005] = "|cff0070dd|Hitem:20005::::::::60:::::::|h[Blackhand's Breadth]|h|r",
}

C_Item = {
    GetItemInfoInstant = function(id)
        local d = ITEM_INFO[id]
        if not d then return nil end
        return id, "Armor", "Mail", d[1], d[2]
    end,
}

-- Equipped combat gear & bag travel gear (including a custom +5% mount speed Forever glove via tooltip!)
local equipped = {
    [10] = LINK[20002], -- Devilsaur Gauntlets
    [8]  = LINK[20004], -- Combat Boots
    [14] = LINK[20005], -- Blackhand's Breadth
}
local bagSlots = {
    [0] = {
        { itemID = 11122, hyperlink = LINK[11122] },
        { itemID = 20001, hyperlink = LINK[20001] },
        { itemID = 20003, hyperlink = LINK[20003] },
    },
}

local cursor
function GetInventoryItemLink(_, slot) return equipped[slot] end
function CursorHasItem() return cursor ~= nil end
function ClearCursor() cursor = nil end
function EquipCursorItem(invSlot)
    if not cursor then return end
    local old = equipped[invSlot]
    local b, s = cursor.bag, cursor.slot
    equipped[invSlot] = bagSlots[b][s].hyperlink
    bagSlots[b][s] = old and { itemID = tonumber(old:match("item:(%d+)")), hyperlink = old } or nil
    cursor = nil
end
C_Container = {
    GetContainerNumSlots = function(b) return bagSlots[b] and 4 or 0 end,
    GetContainerItemInfo = function(b, s) return bagSlots[b] and bagSlots[b][s] end,
    PickupContainerItem = function(b, s)
        if bagSlots[b] and bagSlots[b][s] then cursor = { bag = b, slot = s } end
    end,
}
C_TooltipInfo = {
    GetBagItem = function(b, s)
        local it = bagSlots[b] and bagSlots[b][s]
        if it and it.itemID == 20001 then
            return { lines = { { leftText = "Equip: Increases mount speed by 5%." } } }
        end
        return { lines = {} }
    end,
    GetInventoryItem = function() return { lines = {} } end,
}

local mounted, inCombat = false, false
function IsMounted() return mounted end
function InCombatLockdown() return inCombat end
NUM_BAG_SLOTS = 0

assert(loadfile(dir .. "Macros.lua"))("EZGG", FP)
local Travel = FP.Travel
fails(Travel ~= nil, "FP.Travel loaded")

-- 0a. Logging in finds the gear and protects it, without putting it on
fire("PLAYER_ENTERING_WORLD")
fails(FP.db.travel.slots[14] and FP.db.travel.slots[14].id == 11122 and Travel.LockedItems()[11122], "found and locked at login")
fails(equipped[14] == LINK[20005] and equipped[10] == LINK[20002], "nothing is worn until you mount")
fails(#printed == 1, "says so once")
FP.db.travel, printed = nil, {}

-- 0. Fresh install: mounting alone finds the gear and swaps, with no setup
do
    local ITEM = C_Item.GetItemInfo
    local need, bind = {}, {}
    function UnitLevel() return 60 end
    C_Item.GetItemInfo = function(link)
        local id = tonumber(link:match("item:(%d+)"))
        return "x", link, 3, 60, need[id] or 1, nil, nil, nil, nil, nil, nil, nil, nil, bind[id] or 1
    end
    local function ride() mounted = true; Travel.SyncMounted(); local w = { equipped[10], equipped[8], equipped[14] }; mounted = false; Travel.SyncMounted(); return w end
    printed = {}
    local w = ride()
    fails(w[1] == LINK[20001] and w[2] == LINK[20003] and w[3] == LINK[11122], "first ride wears all three pieces")
    fails(equipped[10] == LINK[20002] and equipped[8] == LINK[20004] and equipped[14] == LINK[20005], "and they come off again")
    fails(#printed == 1 and printed[1]:find("Found mount%-speed gear"), "says what it found, once")
    ride()
    fails(#printed == 1, "the next ride is quiet")

    -- A slot you cleared stays empty; a piece you get later is picked up
    local db = FP.db.travel
    db.slots[8], db.emptied[8] = nil, true
    db.slots[10] = nil
    w = ride()
    fails(w[2] == LINK[20004] and not db.slots[8], "a cleared slot isn't refilled")
    fails(w[1] == LINK[20001], "an empty slot is filled when you mount")

    -- Not without asking: too high level, or an unbound bind-on-equip item
    FP.db.travel = nil
    need[20001], bind[20003] = 61, 2
    w = ride()
    fails(w[1] == LINK[20002] and w[2] == LINK[20004] and w[3] == LINK[11122], "skips gear you can't wear or that would bind")
    need, bind = {}, {}

    -- An older setup keeps its picks and gets its empty slots filled, also when 0.3.48 had
    -- marked them as cleared; auto-swap off does nothing
    FP.db.travel = { autoSwap = true, slots = { [14] = { id = 11122, link = LINK[11122], name = "Carrot on a Stick" } },
        cleared = { [8] = true, [10] = true, [13] = true } }
    w = ride()
    fails(w[1] == LINK[20001] and w[2] == LINK[20003] and w[3] == LINK[11122], "an existing setup gets its empty slots filled")
    fails(FP.db.travel.slots[14].id == 11122 and not FP.db.travel.slots[13], "and keeps its own picks")
    FP.db.travel = { autoSwap = false, slots = {} }
    w = ride()
    fails(w[3] == LINK[20005] and next(FP.db.travel.slots) == nil, "auto-swap off: nothing is found or worn")

    -- "Cannot be used while mounted" isn't mount-speed gear
    local old = C_TooltipInfo.GetBagItem
    C_TooltipInfo.GetBagItem = function() return { lines = { { leftText = "Cannot be used while mounted." } } } end
    FP.db.travel = nil
    ride()
    fails(not FP.db.travel.slots[10], "a 'cannot be used while mounted' item is left alone")
    C_TooltipInfo.GetBagItem = old
    C_Item.GetItemInfo, UnitLevel = ITEM, nil
    FP.db.travel, printed = nil, {}
end

-- 1. Auto-detect finds Carrot (11122), Mithril Spurs boots (enchant 464), and custom +5% mount speed gloves (tooltip)!
local nFound = Travel.AutoDetect(true)
fails(nFound == 3, "AutoDetect found all 3 mount-speed pieces, got " .. nFound)
fails(FP.db.travel.slots[10].id == 20001, "Hands slot picked custom +5% mount speed gloves")
fails(FP.db.travel.slots[8].id == 20003, "Feet slot picked Mithril Spurs boots (enchant 464)")
fails(FP.db.travel.slots[14].id == 11122, "Trinket 2 slot picked Carrot on a Stick (11122)")

-- 2. Auto-lock covers all 3 Travel items
local locks = Travel.LockedItems()
fails(locks[20001] and locks[20003] and locks[11122], "All 3 travel items auto-locked")

-- 3. Mounting auto-equips travel gear and saves normal combat gear (and auto-locks saved combat gear!)
mounted = true
Travel.SyncMounted()
fails(FP.db.travel.wearing == true, "Travel mode active while mounted")
fails(equipped[10] == LINK[20001] and equipped[8] == LINK[20003] and equipped[14] == LINK[11122],
    "Mounted: equipped all 3 travel items")
fails(Travel.LockedReason(20002) and Travel.LockedReason(20005),
    "Saved combat gear in bags is auto-locked while wearing travel gear")

-- 4. Dismounting IN COMBAT defers restore until PLAYER_REGEN_ENABLED, then restores combat gear automatically!
mounted = false
inCombat = true
Travel.SyncMounted()
fails(equipped[10] == LINK[20001] and FP.db.travel.wearing == true, "Dismount in combat waits safely")
inCombat = false
fire("PLAYER_REGEN_ENABLED")
fails(FP.db.travel.wearing == false, "Post-combat cleared wearing flag")
fails(equipped[10] == LINK[20002] and equipped[8] == LINK[20004] and equipped[14] == LINK[20005],
    "Post-combat automatically restored Devilsaur Gauntlets, Combat Boots, and Blackhand's Breadth")

-- 5. Manual Toggle while dismounted is NOT undone by subsequent UNIT_AURA / SyncMounted!
mounted = false
Travel.Toggle()
fails(FP.db.travel.wearing == true and equipped[10] == LINK[20001], "Manual toggle equipped Travel Gear while dismounted")
fire("UNIT_AURA")
fails(FP.db.travel.wearing == true and equipped[10] == LINK[20001], "UNIT_AURA while dismounted did NOT undo manual toggle")
Travel.Toggle()
fails(FP.db.travel.wearing == false and equipped[10] == LINK[20002], "Second manual toggle restored normal gear")

-- 5b. Battlegrounds: no auto-swap onto Travel Gear unless "Also in battlegrounds & arenas" is on
local inPvP = true
FP.UI = FP.UI or {}
FP.UI.InPvPMatch = function() return inPvP end
fails(Travel.BlockedHere(), "blocked in a battleground by default")
mounted = true
Travel.SyncMounted()
fails(FP.db.travel.wearing == false and equipped[14] == LINK[20005], "mounting in a BG keeps your trinket on")
mounted = false; Travel.SyncMounted()
FP.db.travel.pvpSwap = true
fails(not Travel.BlockedHere(), "setting turns it back on")
mounted = true; Travel.SyncMounted()
fails(FP.db.travel.wearing == true, "swaps in a BG when allowed")
-- Entering a BG while wearing Travel Gear (setting off): normal gear goes back on
FP.db.travel.pvpSwap = nil
mounted = false
fire("PLAYER_ENTERING_WORLD")
fails(FP.db.travel.wearing == false and equipped[10] == LINK[20002], "ported into a BG in Travel Gear: normal gear restored")
inPvP = false
fails(not Travel.BlockedHere(), "outside battlegrounds as normal")
mounted = false; Travel.SyncMounted()

-- 6. Fallback to PickupInventoryItem works when EquipCursorItem is nil (Midnight 12.0 resilience)
local savedEquipCursor = EquipCursorItem
EquipCursorItem = nil
function PickupInventoryItem(invSlot)
    if not cursor then return end
    local old = equipped[invSlot]
    local b, s = cursor.bag, cursor.slot
    equipped[invSlot] = bagSlots[b][s].hyperlink
    bagSlots[b][s] = old and { itemID = tonumber(old:match("item:(%d+)")), hyperlink = old } or nil
    cursor = nil
end
Travel.EquipTravel(false)
fails(FP.db.travel.wearing == true and equipped[14] == LINK[11122], "PickupInventoryItem fallback swapped Carrot into Trinket 2")
Travel.RestoreNormal(false)
fails(FP.db.travel.wearing == false and equipped[14] == LINK[20005], "PickupInventoryItem fallback restored Trinket 2")
EquipCursorItem = savedEquipCursor

-- 6b. Normal gear banked while wearing Travel Gear: auto-retry after combat stays quiet after the first warning
Travel.EquipTravel(false)
fails(FP.db.travel.wearing == true, "Travel Gear on before banking normal gear")
local bankedBag = bagSlots[0]
bagSlots[0] = {}
local function countMissingMsgs()
    local n = 0
    for _, m in ipairs(printed) do if m:find("Normal gear not found in bags", 1, true) then n = n + 1 end end
    return n
end
local before = countMissingMsgs()
fire("PLAYER_REGEN_ENABLED")
fire("PLAYER_REGEN_ENABLED")
fire("PLAYER_REGEN_ENABLED")
fails(countMissingMsgs() - before == 1, "missing normal gear reported once, not after every fight (got " .. (countMissingMsgs() - before) .. ")")
fails(FP.db.travel.wearing == true and next(FP.db.travel.savedNormal) ~= nil, "saved normal gear info kept for later")
Travel.Toggle()
fails(countMissingMsgs() - before == 2, "an explicit Restore click still reports the missing gear")
bagSlots[0] = bankedBag
fire("PLAYER_REGEN_ENABLED")
fails(FP.db.travel.wearing == false and equipped[10] == LINK[20002], "quiet retry restores once the gear is back in the bags")

Travel.EquipTravel(false)
local allGear = bagSlots[0]
bagSlots[0] = { allGear[1] }
fire("PLAYER_REGEN_ENABLED")
fails(FP.db.travel.wearing and next(FP.db.travel.savedNormal), "Partial restore keeps missing slots pending")
allGear[1], bagSlots[0] = bagSlots[0][1], allGear
fire("PLAYER_REGEN_ENABLED")
fails(not FP.db.travel.wearing and not next(FP.db.travel.savedNormal), "Retry clears remaining slots")

-- 7. Already wearing Travel Gear with NO saved normal gear does NOT falsely flip db.wearing = true
FP.db.travel.savedNormal = {}
FP.db.travel.normalSlots = {}
equipped[10] = LINK[20001]
equipped[8]  = LINK[20003]
equipped[14] = LINK[11122]
bagSlots[0] = {}
local okAlready = Travel.EquipTravel(false)
fails(okAlready == false and FP.db.travel.wearing == false,
    "Already wearing Travel Gear with no saved normal gear does NOT fake mode flip")

-- 8. Action Bar Spell Rank Checker & 1-Click Upgrader (FP.SpellRanks)
local SR = FP.SpellRanks
fails(SR ~= nil, "FP.SpellRanks loaded")

local spellbook = {
    [1] = { name = "Aimed Shot",  sub = "Rank 4", spellID = 20902, icon = 135130 },
    [2] = { name = "Aimed Shot",  sub = "Rank 6", spellID = 20904, icon = 135130 },
    [3] = { name = "Multi-Shot",  sub = "Rank 3", spellID = 14289, icon = 132330 },
    [4] = { name = "Multi-Shot",  sub = "Rank 4", spellID = 14290, icon = 132330 },
    [5] = { name = "Wing Clip",   sub = "Rank 1", spellID = 2974,  icon = 132309 },
    [6] = { name = "Wing Clip",   sub = "Rank 3", spellID = 14268, icon = 132309 },
}
local actionBar = {
    [1] = { "spell", 20902 }, -- Aimed Shot Rank 4 (outdated -> Rank 6)
    [2] = { "spell", 14290 }, -- Multi-Shot Rank 4 (already max!)
    [3] = { "spell", 2974 },  -- Wing Clip Rank 1 (intentional downrank!)
    [5] = { "macro", 10 },    -- Macro with Multi-Shot(Rank 3)!
}
local macroStore = {
    [10] = { "Burst", 134400, "#showtooltip\n/cast Multi-Shot(Rank 3)" },
}
local pickedSpellID
C_SpellBook = {
    GetNumSpellBookSkillLines = function() return 1 end,
    GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = #spellbook } end,
    GetSpellBookItemInfo = function(i) return { itemType = 1, spellID = spellbook[i].spellID, iconID = spellbook[i].icon } end,
    GetSpellBookItemName = function(i) return spellbook[i].name, spellbook[i].sub end,
    PickupSpellBookItem = function(i) pickedSpellID = spellbook[i].spellID end,
}
function GetActionInfo(slot)
    local a = actionBar[slot]
    if a then return a[1], a[2] end
end
function PlaceAction(slot)
    if pickedSpellID then actionBar[slot] = { "spell", pickedSpellID }; pickedSpellID = nil end
end
function GetMacroInfo(id)
    local m = macroStore[id]
    if m then return m[1], m[2], m[3] end
end
function EditMacro(id, name, icon, body)
    macroStore[id] = { name, icon, body }
    return id
end

local foundOutdated = SR.Scan(false)
fails(#foundOutdated == 3, "SpellRanks found 3 outdated entries (Aimed Shot R4, Wing Clip R1, Multi-Shot R3 macro), got " .. #foundOutdated)

-- Ignore intentional downrank (Wing Clip Rank 1)
SR.SetIgnored("Wing Clip:1", true)
fails(SR.Count() == 2, "Ignoring Wing Clip Rank 1 leaves 2 outdated entries, got " .. SR.Count())

-- Upgrade All upgrades BOTH Aimed Shot R4 -> R6 on Bar 1 Slot 1 AND Multi-Shot(Rank 3) -> (Rank 4) in macro!
local realUpdate, updateCalls = FP.Macros.Update, 0
FP.Macros.Update = function(...) updateCalls = updateCalls + 1; return realUpdate(...) end
local nUp = SR.UpgradeAll()
FP.Macros.Update = realUpdate
fails(nUp == 2, "UpgradeAll upgraded 2 entries, got " .. nUp)
fails(updateCalls == 1, "UpgradeAll refreshes the window once, not per slot (got " .. updateCalls .. ")")
fails(actionBar[1][2] == 20904, "Action slot 1 upgraded to Aimed Shot Rank 6 (20904)")
fails(actionBar[3][2] == 2974, "Ignored Wing Clip Rank 1 left untouched")
fails(macroStore[10][3]:find("Multi%-Shot%(Rank 4%)") ~= nil, "Ranked macro upgraded to Multi-Shot(Rank 4)")
fails(SR.Count() == 0, "Zero non-ignored outdated spells remain")

-- 7. Mounting in fishing gear: Fishing hands over your real gloves, so Travel remembers
-- those (not the fishing gloves) and puts them back at dismount.
FP.db.travel.savedNormal, FP.db.travel.normalSlots, FP.db.travel.wearing = {}, {}, false
mounted = false; Travel.SyncMounted()
LINK[99001] = "|cff1eff00|Hitem:99001::::::::60:::::::|h[Fishing Gloves]|h|r"
equipped[10] = LINK[99001]
bagSlots[0] = { { itemID = 20001, hyperlink = LINK[20001] }, { itemID = 20002, hyperlink = LINK[20002] } }
local took
FP.Fishing = {
    GearOn = function() return took == nil end,
    TakeOffGear = function(_, travelTakes) took = (travelTakes and travelTakes(10)) and "handoff" or "plain" end,
    ClaimHandoff = function(slot)
        if slot == 10 and took == "handoff" then
            took = "claimed"
            return { id = 20002, link = LINK[20002], name = "Devilsaur Gauntlets" }
        end
    end,
    LockedItems = function() return { [20002] = "Your gear (back on after fishing)" } end,
}
fails(Travel.LockedReason(20002) ~= nil, "fishing's saved gear is locked through Travel's lock list")
mounted = true; Travel.SyncMounted()
fails(took == "claimed", "mounting takes the fishing gear off and Travel claims the gloves slot")
fails(equipped[10] == LINK[20001], "travel gloves go on over the fishing gloves")
fails(FP.db.travel.savedNormal[10] and FP.db.travel.savedNormal[10].id == 20002, "Travel remembers Devilsaur, not the fishing gloves")
mounted = false; Travel.SyncMounted()
fails(equipped[10] == LINK[20002], "dismounting puts Devilsaur Gauntlets back on")
FP.Fishing = nil

-- 8. The game quietly refuses the swap back (loading screen, casting): EZGG keeps remembering
-- your normal gear, tries again, then says which slots are still in Travel Gear.
FP.db.travel.savedNormal, FP.db.travel.normalSlots, FP.db.travel.wearing = {}, {}, false
mounted = true; Travel.SyncMounted()
fails(equipped[10] == LINK[20001] and FP.db.travel.wearing, "mounted in Travel Gear again")
local realEquip, realPickupInv = EquipCursorItem, PickupInventoryItem
local function refuse() cursor = nil end   -- the call works, the item never moves
EquipCursorItem, PickupInventoryItem = refuse, refuse
printed = {}
mounted = false; Travel.SyncMounted()
fails(equipped[10] == LINK[20001], "swap back refused by the game")
fails(FP.db.travel.wearing == true and FP.db.travel.savedNormal[10] and FP.db.travel.savedNormal[10].id == 20002,
    "a refused swap isn't counted as done: normal gloves still remembered")
fails(printed[#printed] and printed[#printed]:find("Still in Travel Gear", 1, true) and printed[#printed]:find("Hands", 1, true),
    "after the retries you're told which slot is still in Travel Gear")
EquipCursorItem, PickupInventoryItem = realEquip, realPickupInv
fire("PLAYER_REGEN_ENABLED")
fails(equipped[10] == LINK[20002] and FP.db.travel.wearing == false and next(FP.db.travel.savedNormal) == nil,
    "the next try (after a fight) puts the normal gear back on")

-- 9. Dismounted during a loading screen (summon, queue port, zoning into a dungeon): no
-- dismount event comes, so the zone-in check swaps you back before the first pull.
mounted = true; Travel.SyncMounted()
fails(equipped[10] == LINK[20001], "mounted in Travel Gear before the port")
mounted = false
fire("PLAYER_ENTERING_WORLD")
fails(equipped[10] == LINK[20002] and FP.db.travel.wearing == false, "on foot after a loading screen: normal gear back on")
mounted = true; Travel.SyncMounted()
fails(equipped[10] == LINK[20001], "mounting after the port still swaps to Travel Gear")
mounted = false; Travel.SyncMounted()

-- 10. Hearthstone off a mount: the cast dismounts you at its start. The swap back waits for
-- the cast to end instead of fighting it (and the teleport after it).
local casting = nil
UnitCastingInfo = function() return casting end
local function saidStill()
    for _, m in ipairs(printed) do if m:find("Still in Travel Gear", 1, true) then return true end end
    return false
end
-- 10a. The hearth is cancelled: gear swaps back when the cast stops.
mounted = true; Travel.SyncMounted()
fails(equipped[10] == LINK[20001], "mounted in Travel Gear before the hearth")
printed = {}
casting = "Hearthstone"
mounted = false; Travel.SyncMounted()
fails(equipped[10] == LINK[20001] and FP.db.travel.wearing, "no swap while the Hearthstone is casting")
Travel.ConfirmRestore()
fails(not saidStill(), "no 'Still in Travel Gear' warning while casting")
casting = nil
fire("UNIT_SPELLCAST_INTERRUPTED")
fails(equipped[10] == LINK[20002] and FP.db.travel.wearing == false, "cast cancelled: normal gear back on")
-- 10b. The hearth goes through: the world is left, the gear swaps back on arrival.
mounted = true; Travel.SyncMounted()
casting = "Hearthstone"
mounted = false; Travel.SyncMounted()
fire("PLAYER_LEAVING_WORLD")
casting = nil
fire("UNIT_SPELLCAST_STOP")
fails(equipped[10] == LINK[20001] and FP.db.travel.wearing, "no swap during the teleport's loading screen")
fire("PLAYER_ENTERING_WORLD")
fails(equipped[10] == LINK[20002] and FP.db.travel.wearing == false and not saidStill(),
    "arrived from the hearth: normal gear back on, no false warning")
-- 10c. A manual click while casting still swaps straight away.
mounted = true; Travel.SyncMounted()
mounted = false
casting = "Hearthstone"
Travel.Toggle()
fails(equipped[10] == LINK[20002], "Restore Normal Gear by hand works mid-cast")
casting = nil
UnitCastingInfo = nil

-- 11. The automatic checks find your normal gear already on all the time: no chat line for it.
-- Clicking Restore yourself still says so.
fails(equipped[10] == LINK[20002], "normal gloves on before the quiet check")
FP.db.travel.wearing = true
FP.db.travel.savedNormal[10] = { id = 20002, link = LINK[20002], name = "Devilsaur Gauntlets" }
printed = {}
fire("PLAYER_REGEN_ENABLED")
fails(#printed == 0 and FP.db.travel.wearing == false, "after a fight, already in normal gear: nothing printed")
FP.db.travel.wearing = true
FP.db.travel.savedNormal[10] = { id = 20002, link = LINK[20002], name = "Devilsaur Gauntlets" }
fire("PLAYER_ENTERING_WORLD")
fails(#printed == 0, "after a loading screen, already in normal gear: nothing printed")
FP.db.travel.savedNormal[10] = { id = 20002, link = LINK[20002], name = "Devilsaur Gauntlets" }
Travel.RestoreNormal(false)
fails(printed[#printed] and printed[#printed]:find("Already wearing your normal", 1, true), "a click on Restore still answers")

-- 12. Died on a mount: the game refuses gear changes while you're dead or a ghost. EZGG waits
-- quietly (no "Still in Travel Gear" warning) and swaps back once you're alive.
local dead = false
function UnitIsDeadOrGhost() return dead end
local realEquip = EquipCursorItem
EquipCursorItem = function(invSlot) if dead then cursor = nil; return end realEquip(invSlot) end
mounted = true; Travel.SyncMounted()
fails(FP.db.travel.wearing == true and equipped[10] == LINK[20001], "riding in Travel Gear before dying")
printed = {}
dead = true
mounted = false; Travel.SyncMounted()
fire("PLAYER_REGEN_ENABLED")
fails(equipped[10] == LINK[20001] and FP.db.travel.wearing == true, "dead: gear left alone, still owed a swap back")
fails(not saidStill() and #printed == 0, "dead: nothing printed")
fire("PLAYER_ALIVE") -- released spirit: still a ghost
fails(equipped[10] == LINK[20001], "released spirit as a ghost: still waiting")
Travel.Toggle()
fails(printed[#printed] and printed[#printed]:find("can't change gear while dead", 1, true),
    "a click while dead explains why nothing happened")
dead = false
fire("PLAYER_UNGHOST")
fails(equipped[10] == LINK[20002] and FP.db.travel.wearing == false, "alive again: normal gear back on")
fails(not saidStill(), "no 'Still in Travel Gear' warning after dying")
EquipCursorItem = realEquip
UnitIsDeadOrGhost = nil

-- 13. Your normal trinket went to the bank while you rode, and you put on another one. The
-- old one never comes back, but that mustn't stop the next rides from swapping.
do
    local OTHER = "|cff0070dd|Hitem:20006::::::::60:::::::|h[Other Trinket]|h|r"
    ITEM_INFO[20006] = { "INVTYPE_TRINKET", 134006, "Other Trinket" }
    local function bagSlot(link)
        for s = 1, 4 do if bagSlots[0][s] and bagSlots[0][s].hyperlink == link then return s end end
    end
    local db = FP.db.travel
    equipped[8], equipped[14] = LINK[20004], LINK[20005]
    bagSlots[0][3] = { itemID = 11122, hyperlink = LINK[11122] }
    bagSlots[0][4] = { itemID = 20003, hyperlink = LINK[20003] }
    db.savedNormal, db.normalSlots = {}, {}
    fails(not db.wearing and equipped[14] == LINK[20005], "normal trinket on before the bank test")
    mounted = true; Travel.SyncMounted()
    fails(equipped[14] == LINK[11122], "riding with the Carrot")
    local s = bagSlot(LINK[20005])
    local banked = bagSlots[0][s]
    bagSlots[0][s] = nil
    mounted = false; Travel.SyncMounted()
    fails(equipped[14] == LINK[11122] and db.wearing, "nothing to swap back to: Carrot stays on")
    bagSlots[0][s] = { itemID = 11122, hyperlink = LINK[11122] }
    equipped[14] = OTHER
    mounted = true; Travel.SyncMounted()
    fails(equipped[14] == LINK[11122], "the next ride still swaps the Carrot in")
    mounted = false; Travel.SyncMounted()
    fails(equipped[14] == OTHER and not db.wearing, "and the new trinket comes back")

    -- On foot with another trinket on: the banked one is forgotten
    db.wearing, db.savedNormal[14] = true, { id = 20005, link = LINK[20005], name = "Blackhand's Breadth" }
    fire("PLAYER_REGEN_ENABLED")
    fails(not db.wearing and not db.savedNormal[14] and equipped[14] == OTHER, "a banked trinket isn't waited for")

    -- The game refuses the first swap: tried again shortly after
    local real, refuse = EquipCursorItem, 3
    EquipCursorItem = function(inv)
        if refuse > 0 then refuse = refuse - 1; cursor = nil; return end
        real(inv)
    end
    mounted = true; Travel.SyncMounted()
    fails(equipped[14] == LINK[11122] and equipped[10] == LINK[20001], "a refused swap is tried again")
    EquipCursorItem = real
    mounted = false; Travel.SyncMounted()
    fails(equipped[14] == OTHER and equipped[10] == LINK[20002], "and swaps back")

    -- Zoned in already mounted, normal gear on
    mounted = true
    fire("PLAYER_ENTERING_WORLD")
    fails(equipped[14] == LINK[11122], "mounted after a loading screen: Travel Gear goes on")
    mounted = false; Travel.SyncMounted()
    fails(equipped[14] == OTHER, "off again on foot")
    bagSlots[0][s] = bagSlots[0][s] or banked
end

print("OK travel & spellranks")
