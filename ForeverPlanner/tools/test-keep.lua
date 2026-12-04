-- Offline test of Keep.lua (items not to sell) with stubbed WoW APIs.
--   luajit tools/test-keep.lua addon/ForeverPlanner
local dir = (arg[1] or "addon/ForeverPlanner") .. "/"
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
        function t:SetSize() end
        function t:SetPoint() end
        function t:SetShown(v) self.shown = v end
        return t
    end
    return b
end
local btns = { button(0, 1), button(0, 2), button(0, 3), button(0, 4) }
ContainerFrameCombinedBags = {
    IsShown = function() return true end,
    EnumerateValidItems = function() local i = 0; return function() i = i + 1; if btns[i] then return i, btns[i] end end end,
}
C_Container = { GetContainerItemID = function(_, slot) return slot end }
function hooksecurefunc() end
local buyback = {}
function GetNumBuybackItems() return #buyback end
function GetBuybackItemLink(i) return "|Hitem:" .. buyback[i] .. ":|h" end
local boughtBack
function BuybackItem(i) boughtBack = buyback[i] end
StaticPopupDialogs = {}
local popup
function StaticPopup_Show(name, a, b) popup = { name = name, a = a, b = b }; return popup end

assert(loadfile(dir .. "Keep.lua"))("ForeverPlanner", FP)
local K = FP.Keep
fire("PLAYER_LOGIN")

local r = K.Reasons(1)
fails(r and r[1].text:find("The Dragon's Eye") and r[1].text:find("20/20") and r[1].need == 20, "quest item kept")
fails(K.Reasons(2) and K.Reasons(2)[1].need == 36, "goal material kept")
fails(K.Reasons(3) and K.Reasons(3)[1].text:find("Writ"), "writ item kept")
fails(not K.Reasons(4), "linen not kept")
fails(btns[1].fpKeep.shown and btns[2].fpKeep.shown and not btns[4].fpKeep, "bag marks")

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
StaticPopupDialogs.FOREVERPLANNER_SOLD_KEPT.OnAccept(nil, 1)
fails(boughtBack == 1, "buyback")

-- Turned off: nothing kept, no marks.
FP.db.keep.on = false
K.Changed()
fails(not K.Reasons(2) and not btns[2].fpKeep.shown, "off")
print("OK keep")
