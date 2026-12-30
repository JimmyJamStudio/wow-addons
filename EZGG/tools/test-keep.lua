-- Offline test of Keep.lua (items not to sell) with stubbed WoW APIs.
--   luajit tools/test-keep.lua addon/EZGG
local dir = (arg[1] or "addon/EZGG") .. "/"
local FP = { db = { keep = { on = true, goals = true, bags = true, warn = true }, sound = false } }
local handlers = {}
function FP:On(ev, fn) handlers[ev] = handlers[ev] or {}; table.insert(handlers[ev], fn); return true end
local printed = {}
function FP:Print(m) printed[#printed + 1] = m end
function FP:Schedule(_, _, fn) fn() end
local function fire(ev) for _, fn in ipairs(handlers[ev] or {}) do fn(ev) end end
local function fails(c, m) if not c then print("FAIL: " .. m); os.exit(1) end end

-- Items: 1 Black Dragonspawn Eye (quest), 2 Thick Leather (goal), 3 Dark Leather Tunic (writ), 4 Linen Cloth (nothing)
local NAMES = { [1] = "Black Dragonspawn Eye", [2] = "Thick Leather", [3] = "Dark Leather Tunic", [4] = "Linen Cloth" }
local bags, bank = { [1] = 20, [2] = 30, [3] = 1, [4] = 10, [900] = 1 }, { [2] = 10 }
FP.Items = {
    Name = function(id) return NAMES[id] or ("Craftsman's Writ " .. id) end,
    CountAll = function() return bags end,
    BagIDs = function() return {} end,
}
FP.Crafting = { Inventory = function() return bags, bank end }
FP.Trade = {
    HeldWrits = function()
        return { { item = 900, count = 1, writ = { name = "Dark Leather Tunic", need = 3, n = 1, quest = 5 } } }
    end,
    DoneToday = function() return false end,
}
FP.Goals = { Shopping = function() return { { id = 2, need = 36 } } end }
C_QuestLog = {
    GetNumQuestLogEntries = function() return 2 end,
    GetInfo = function(i)
        if i == 1 then return { isHeader = true, title = "Winterspring" } end
        return { questID = 4084, title = "The Dragon's Eye" }
    end,
    GetQuestObjectives = function() return { { type = "item", text = "20/20 Black Dragonspawn Eye", numFulfilled = 20, numRequired = 20 } } end,
}
-- Bags: one combined frame, slot i holds item i
local function button(bag, slot)
    local b = { slot = slot, bag = bag }
    function b:GetBagID() return self.bag end
    function b:GetID() return self.slot end
    function b:CreateTexture()
        local t = { shown = false }
        function t:SetTexture() end
        function t:SetVertexColor(red) self.red = red end
        function t:SetSize() end
        function t:SetPoint() end
        function t:SetShown(v) self.shown = v end
        return t
    end
    return b
end
local btns = { button(0, 1), button(0, 2), button(0, 3), button(0, 4) }
ContainerFrameCombinedBags = {
    UpdateItems = function() end,
    IsShown = function() return true end,
    EnumerateValidItems = function() local i = 0; return function() i = i + 1; if btns[i] then return i, btns[i] end end end,
}
C_Container = { GetContainerItemID = function(_, slot) return slot end }
function ContainerFrame_Update() end
function hooksecurefunc(target, method)
    fails(target ~= "ContainerFrame_Update" and method ~= "UpdateItems", "no synchronous bag update hooks")
end
local buyback = {}
function GetNumBuybackItems() return #buyback end
function GetBuybackItemLink(i) return "|Hitem:" .. buyback[i] .. ":|h" end
local boughtBack, boughtSlots = nil, {}
function BuybackItem(i) boughtBack = buyback[i]; boughtSlots[#boughtSlots + 1] = i end
StaticPopupDialogs = {}
local popup
function StaticPopup_Show(name, a, b) popup = { name = name, a = a, b = b }; return popup end

assert(loadfile(dir .. "Keep.lua"))("EZGG", FP)
local K = FP.Keep
local itemTooltip
Enum = { TooltipDataType = { Item = 1 } }
TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) itemTooltip = fn end }
fire("PLAYER_LOGIN")

local r = K.Reasons(1)
fails(r and r[1].text:find("The Dragon's Eye") and r[1].text:find("20/20") and r[1].need == 20, "quest item kept")
fails(K.Reasons(2) and K.Reasons(2)[1].need == 36, "goal material kept")
fails(K.Reasons(3) and K.Reasons(3)[1].text:find("Writ"), "writ item kept")
fails(not K.Reasons(4), "linen not kept")
fails(K.OverlayFor(btns[1]).shown and K.OverlayFor(btns[2]).shown and not K.OverlayFor(btns[4]), "bag marks")
fails(btns[1].fpKeep == nil and btns[2].fpKeep == nil, "never writes fields onto Blizzard bag buttons (zero taint)")

do
    local original, pending = FP.Schedule
    function FP:Schedule(key, delay, fn)
        fails(key == "keep" and delay > 0, "bag redraw runs after the bank event")
        pending = fn
    end
    for _, event in ipairs({"BANKFRAME_OPENED", "BANKFRAME_CLOSED", "BAG_OPEN", "BANKFRAME_OPENED"}) do
        K.OverlayFor(btns[1]).shown = false
        pending = nil
        fire(event)
        fails(pending and not K.OverlayFor(btns[1]).shown, "no inline overlay updates during " .. event)
        pending()
        fails(K.OverlayFor(btns[1]).shown, "marks restored after " .. event)
    end
    FP.Schedule = original
end

-- At a vendor: sell 4 spare Thick Leather (40 left with bank >= 36): no warning.
fire("MERCHANT_SHOW")
bags[2] = 26; buyback = { 2 }
fire("BAG_UPDATE_DELAYED")
fails(not popup, "selling spares is fine")
-- Sell all the Dragonspawn Eyes: warn, then buy back.
bags[1] = nil; buyback = { 2, 1 }
fire("BAG_UPDATE_DELAYED")
fails(popup and popup.a == "Black Dragonspawn Eye" and popup.b:find("Dragon's Eye"), "sold warning")
fails(printed[#printed]:find("still need"), "chat warning")
StaticPopupDialogs.EZGG_SOLD_KEPT.OnAccept(nil, 1)
fails(boughtBack == 1, "buyback")

-- Two kept items sold within one debounce: both are warned about and both offered for buyback.
popup, boughtSlots = nil, {}
local nPrinted = #printed
bags[2], bags[3] = nil, nil
buyback = { 1, 2, 3 }
fire("BAG_UPDATE_DELAYED")
fails(#printed - nPrinted == 2, "a chat warning for each kept item sold")
fails(popup and popup.name == "EZGG_SOLD_KEPT_MANY" and popup.a:find("Thick Leather", 1, true)
    and popup.a:find("Dark Leather Tunic", 1, true), "one popup names both sold items")
fails(type(popup.data) == "table" and #popup.data == 2, "popup carries both item IDs")
StaticPopupDialogs.EZGG_SOLD_KEPT_MANY.OnAccept(nil, popup.data)
fails(#boughtSlots == 2 and boughtSlots[1] == 3 and boughtSlots[2] == 2, "buys both back, highest slot first")
popup = nil
fire("BAG_UPDATE_DELAYED")
fails(not popup, "no repeat warning once the baseline is reset")
bags[2], bags[3] = 26, 1
fire("MERCHANT_CLOSED")

-- QuestieDB item quest references (quest starter + related quest not in log)
_G.LibQuestieDB = {
    Item = {
        startQuest = function(id) return id == 50 and 4726 or nil end,
        relatedQuests = function(id) return id == 51 and { 4726 } or nil end,
    },
    Quest = {
        name = function(q) return q == 4726 and "Broodling Essence" or nil end,
        questLevel = function(q) return q == 4726 and 52 or nil end,
        requiredRaces = function() return 0 end,
    },
}
local sLines = K.ItemQuestLines(50, nil)
fails(sLines and #sLines == 1 and sLines[1].text:find("Starts quest: %[52%] Broodling Essence"), "quest-starting item tooltip lists quest")
local rLines = K.ItemQuestLines(51, nil)
fails(rLines and #rLines == 1 and rLines[1].text:find("Quest: %[52%] Broodling Essence"), "related quest item tooltip lists quest")

-- Item locking + delete-popup blocking (protects items even when general quest-keep is off!)
local clearedCursor, hiddenPopup
function ClearCursor() clearedCursor = true end
function StaticPopup_Hide(w) hiddenPopup = w end
K.Lock(11122, "Mount speed (+3%)")
fails(K.IsLocked(11122) == "Mount speed (+3%)", "manual item lock stored")
fails(K.Reasons(11122) and K.Reasons(11122)[1].kind == "lock", "locked item appears in K.Reasons")
local blocked = K.CheckDelete("DELETE_GOOD_ITEM", 11122, "|Hitem:11122:|h[Carrot on a Stick]|h")
fails(blocked and clearedCursor and hiddenPopup == "DELETE_GOOD_ITEM", "delete blocked + cursor cleared + popup hidden")
K.Unlock(11122)
fails(not K.IsLocked(11122), "unlock clears manual lock")

-- Future-quest & Tier 0.5 key item protection ("DO NOT SELL" with explicit WHY!)
local doneQuests = {}
C_QuestLog.IsQuestFlaggedCompleted = function(q) return doneQuests[q] or false end
FP.Dungeons = {
    Tier0UpgradeKeepItems = function()
        return { [16681] = "Tier 0.5 Upgrade — An Earnest Proposition: Needed to upgrade to Beastmaster's Bindings!" }
    end,
}
K.Changed()
local amuletR = K.Reasons(22047)
fails(amuletR and amuletR[1].kind == "future" and amuletR[1].text:find("Lord Valthalak", 1, true),
    "Top Piece of Lord Valthalak's Amulet (22047) flagged DO NOT SELL with why")
local ghostR = K.Reasons(22115)
fails(ghostR and ghostR[1].kind == "future" and ghostR[1].text:find("Ghost Revealer", 1, true),
    "Extra-Dimensional Ghost Revealer (22115) flagged DO NOT SELL with why")
local t0R = K.Reasons(16681)
fails(t0R and t0R[1].kind == "future" and t0R[1].text:find("Beastmaster's Bindings", 1, true),
    "Un-upgraded Tier 0 armor piece (16681) dynamically flagged DO NOT SELL for Tier 0.5 upgrade")
-- Once downstream quest (8995) is completed, one-time amulet piece stops nagging automatically!
doneQuests[8995] = true
K.Changed()
fails(not K.Reasons(22047), "completed downstream quest (8995) clears Top Piece of Amulet warning")
fails(K.Reasons(22057) and K.Reasons(22057)[1].kind == "future", "reusable Brazier of Invocation (22057) stays protected permanently")

-- Cache of Mau'ari: locked by itself, so deleting it is blocked; /ezgg unlock still works.
clearedCursor, hiddenPopup = false, nil
fails(K.IsLocked(12384), "Cache of Mau'ari is locked")
fails(K.CheckDelete("DELETE_ITEM", 12384, "Cache of Mau'ari") and clearedCursor, "deleting the Cache is blocked")
bags[12384] = 1
local inList = false
for _, it in ipairs(K.LockedList()) do if it.id == 12384 and it.unlockable then inList = true end end
fails(inList, "a carried Cache is on the locked list")
fails(K.Unlock(12384) and not K.IsLocked(12384), "the Cache can be unlocked")
fails(not K.CheckDelete("DELETE_ITEM", 12384, "Cache of Mau'ari"), "and then deleted")
K.Lock(12384); FP.db.keep.locked[12384] = nil
fails(K.IsLocked(12384), "locking again brings the guard back")
bags[12384] = nil

-- Rep turn-ins are kept until Exalted with that faction.
local standing = {}
C_Reputation = { GetFactionDataByID = function(f) return standing[f] and { reaction = standing[f] } or nil end }
K.Changed()
fails(K.Reasons(21377) and K.Reasons(21377)[1].text:find("Timbermaw", 1, true), "feathers kept with an unknown faction")
standing[576] = 7
K.Changed()
fails(K.Reasons(21377), "feathers kept at Revered")
standing[576] = 8
K.Changed()
fails(not K.Reasons(21377) and not K.Reasons(21383), "Timbermaw items clear at Exalted")
fails(K.Reasons(12840) and K.Reasons(12431), "other turn-ins stay marked")
fails(not K.CheckDelete("DELETE_ITEM", 12840, "Minion's Scourgestone"), "turn-ins warn, but aren't blocked")
do
    local function tooltip(id)
        local lines = {}
        itemTooltip({ AddLine = function(_, text) lines[#lines + 1] = text end }, { id = id })
        return table.concat(lines, " ")
    end
    local beads = 263439
    local text = tooltip(beads)
    fails(text:find("Rep turn-in", 1, true) and text:find("DO NOT SELL") and text:find("Barkskin Burrow")
        and text:find("8 beads to Brerufa") and text:find("150 reputation"), "Barkskin beads have their own turn-in details")
    fails(tooltip(12840):find("Rep turn-in", 1, true) and not tooltip(12431):find("Rep turn-in", 1, true),
        "rep labels distinguish Scourgestones from E'ko")
    btns[4].slot = beads
    standing[2747] = 7
    fire("UPDATE_FACTION")
    local mark = K.OverlayFor(btns[4])
    fails(mark and mark.shown and mark.red < 1, "beads have a green bag mark at Revered")
    standing[2747] = 8
    fire("UPDATE_FACTION")
    fails(not mark.shown and not K.Reasons(beads) and K.Reasons(12840), "only Barkskin rep mark clears")
    btns[4].slot = 12431
    K.MarkBags()
    fails(mark.shown and mark.red == 1, "ordinary marks reset the slot color")
    btns[4].slot = 4
    K.MarkBags()
end

-- Secrets: items by ID, and by name when the ID isn't known.
NAMES[77] = "Ancient Hilt"
bags[77] = 1
FP.Secrets = { KeepItems = function() return { [264908] = { { why = "Secret: Dawn Waker", need = 1 } } }, { ["ancient hilt"] = "Secret: Dawn Waker" } end }
K.Changed()
fails(K.Reasons(264908) and K.Reasons(77) and K.Reasons(77)[1].text:find("Dawn Waker", 1, true), "secret items are kept")
fails(not K.Reasons(4), "linen still isn't kept")
FP.Secrets, bags[77] = nil, nil
K.Changed()

-- Blizzard reuses bag buttons: reopening a bag can put a marked button on an empty slot, no event
K.Lock(1, "test")
K.Changed()
fails(not K.MarksStale(), "freshly drawn marks are in place")
fails(K.OverlayFor(btns[1]).shown, "slot 1 is marked")
btns[1].slot, btns[4].slot = 4, 1
fails(K.MarksStale(), "shuffled buttons are noticed")
K.MarkBags()
fails(not K.OverlayFor(btns[1]).shown and K.OverlayFor(btns[4]).shown, "the mark follows the item to its new button")
local gone = table.remove(btns, 4)
fails(K.MarksStale(), "a button the bag stopped using is noticed")
K.MarkBags()
fails(not K.OverlayFor(gone).shown and not K.MarksStale(), "and loses its mark")
btns[1].slot, gone.slot = 1, 4
btns[4] = gone
K.Unlock(1)
K.MarkBags()

-- Turned off: quest/goal marks off, but locked items still protected!
K.Lock(11122, "Travel Gear")
FP.db.keep.on = false
K.Changed()
fails(not K.Reasons(2) and not K.OverlayFor(btns[2]).shown, "off")
fails(K.Reasons(11122) ~= nil, "locked item stays protected even when quest-keep is off")

-- Profession tool auto-locking (Salt Shaker, Philosopher's Stone, Runed Rods, Arclight Spanner, etc.)
local activeProfs = { { "Leatherworking", 165 }, { "Skinning", 393 } }
function GetProfessions()
    local a, b = activeProfs[1] and 1 or nil, activeProfs[2] and 2 or nil
    return a, b, nil, nil, nil, nil
end
function GetProfessionInfo(i)
    local p = activeProfs[i]
    if not p then return nil end
    return p[1], 0, 250, 300, 0, 0, p[2], 0
end
NAMES[15846] = "Salt Shaker"
bags[15846] = 1
K.Changed()

fails(K.IsLocked(15846) and K.IsLocked(15846):find("Salt Shaker", 1, true), "Leatherworker auto-locks Salt Shaker (15846)")
fails(K.Reasons(15846) and K.Reasons(15846)[1].kind == "lock", "Salt Shaker stays protected even when quest-keep is off")
fails(K.IsLocked(7005) and K.IsLocked(7005):find("Skinning", 1, true), "Skinner auto-locks Skinning Knife (7005)")
fails(not K.IsLocked(9149), "Non-Alchemist does NOT auto-lock Philosopher's Stone (9149)")

clearedCursor, hiddenPopup = false, nil
local shakerBlocked = K.CheckDelete("DELETE_GOOD_ITEM", 15846, "|Hitem:15846:|h[Salt Shaker]|h")
fails(shakerBlocked and clearedCursor and hiddenPopup == "DELETE_GOOD_ITEM", "Salt Shaker deletion is hard-blocked")

local foundShakerInList = false
for _, it in ipairs(K.LockedList()) do
    if it.id == 15846 and it.auto and it.unlockable then foundShakerInList = true end
end
fails(foundShakerInList, "Carried Salt Shaker appears in LockedList as auto + unlockable")

-- 1-click unlock override works on auto-locked profession tools
fails(K.Unlock(15846) == true, "K.Unlock overrides auto-locked Salt Shaker")
fails(not K.IsLocked(15846), "Unlocked Salt Shaker is no longer locked")
K.Lock(15846, "Keep my Salt Shaker")
fails(K.IsLocked(15846) == "Keep my Salt Shaker", "Re-locking clears unlockedAuto override")
K.Unlock(15846) -- clears manual lock and sets unlockedAuto
FP.db.keep.unlockedAuto[15846] = nil

-- Switch character to Engineer + Enchanter (no Leatherworking): Salt Shaker NOT locked, Spanner & Arcanite Rod ARE locked!
activeProfs = { { "Engineering", 202 }, { "Enchanting", 333 } }
fire("SKILL_LINES_CHANGED")
fails(not K.IsLocked(15846), "Engineer without Leatherworking can freely sell crafted Salt Shakers")
fails(K.IsLocked(6219) and K.IsLocked(6219):find("Arclight Spanner", 1, true), "Engineer auto-locks Arclight Spanner (6219)")
fails(K.IsLocked(16207) and K.IsLocked(16207):find("Runed Arcanite Rod", 1, true), "Enchanter auto-locks Runed Arcanite Rod (16207)")

print("OK keep")
