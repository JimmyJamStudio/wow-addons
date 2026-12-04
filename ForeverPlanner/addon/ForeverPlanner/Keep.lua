-- Forever Planner: items not to sell. Quest turn-ins (items your quests still need),
-- the item each Craftsman's Writ you carry asks for, and craft-goal materials.
-- Marks them on tooltips and in the default bags, and if one is sold anyway,
-- warns and offers to buy it back.
local _, FP = ...
local K = {}
FP.Keep = K

local function cfg() return FP.db and FP.db.keep or {} end

---------------------------------------------------------------------------
-- What to keep: [itemID] = { { kind, text }, ... }
---------------------------------------------------------------------------
local cache, dirty = nil, true

-- "5/20 Black Dragonspawn Eye" or "Black Dragonspawn Eye: 5/20" -> "black dragonspawn eye"
local function objectiveName(text)
    text = (text or ""):gsub("^%s*%d+%s*/%s*%d+%s*", ""):gsub("%s*:?%s*%d+%s*/%s*%d+%s*$", "")
    text = text:gsub("%s*%(.-%)%s*$", "")
    return text:lower()
end

-- need: how many this reason uses (nil when unknown). The same quest can arrive twice
-- (from the objective text, with counts, and from QuestieDB, without): keep one.
local function add(out, id, kind, text, need)
    if not id then return end
    local list = out[id]
    if not list then list = {}; out[id] = list end
    for _, r in ipairs(list) do
        local short, long = r.text, text
        if #short > #long then short, long = long, short end
        if r.kind == kind and long:sub(1, #short) == short then
            if need and not r.need then r.text, r.need = text, need end
            return
        end
    end
    list[#list + 1] = { kind = kind, text = text, need = need }
end

-- Items your quests still need. Matched by name against what you carry (works with
-- no other add-ons); QuestieDB, if installed, adds the item IDs of objectives you
-- haven't picked up yet, so AH tooltips show them too.
local function questItems(out)
    local QL = C_QuestLog
    if not (QL and QL.GetNumQuestLogEntries and QL.GetInfo) then return end
    local Q = _G.LibQuestieDB and _G.LibQuestieDB.Quest
    local byName
    local function carried()
        if byName then return byName end
        byName = {}
        local bags, bank = FP.Crafting.Inventory()
        for _, t in ipairs({ bags, bank }) do
            for id in pairs(t) do
                local n = FP.Items.Name(id)
                if n then byName[n:lower()] = id end
            end
        end
        return byName
    end
    local n = QL.GetNumQuestLogEntries()
    for i = 1, n or 0 do
        local info = QL.GetInfo(i)
        local qid = info and not info.isHeader and info.questID
        if qid and qid > 0 then
            local title = info.title or ("quest " .. qid)
            local objs = QL.GetQuestObjectives and QL.GetQuestObjectives(qid) or {}
            for _, o in ipairs(objs) do
                if o.type == "item" then
                    local id = carried()[objectiveName(o.text)]
                    local count = o.numRequired and o.numRequired > 0
                        and string.format(" (%d/%d)", o.numFulfilled or 0, o.numRequired) or ""
                    if id then add(out, id, "quest", "Quest: " .. title .. count, o.numRequired) end
                end
            end
            if Q then
                local ok, o = pcall(Q.objectives, qid)
                for _, it in ipairs(ok and o and o[3] or {}) do
                    local id = type(it) == "table" and it[1] or it
                    if type(id) == "number" then add(out, id, "quest", "Quest: " .. title) end
                end
                local ok2, req = pcall(Q.requiredSourceItems, qid)
                for _, id in ipairs(ok2 and req or {}) do
                    if type(id) == "number" then add(out, id, "quest", "Quest: " .. title) end
                end
            end
        end
    end
end

-- The item each writ in your bags asks for (until it's delivered today).
local function writItems(out)
    local T = FP.Trade
    if not (T and T.HeldWrits) then return end
    for _, h in ipairs((T.HeldWrits())) do
        local w = h.writ
        if not T.DoneToday(w) then
            add(out, w.need, "writ", string.format("Craftsman's Writ: %s (%d)", w.name, w.n or 1), w.n or 1)
        end
    end
end

-- Materials your craft goals use.
local function goalItems(out)
    local G = FP.Goals
    if not (G and G.Shopping) then return end
    local ok, lines = pcall(G.Shopping)
    for _, l in ipairs(ok and lines or {}) do
        if l.need > 0 then add(out, l.id, "goal", string.format("Craft goals use %d", l.need), l.need) end
    end
end

local function build()
    local out = {}
    local c = cfg()
    if c.on then
        pcall(questItems, out)
        pcall(writItems, out)
        if c.goals then pcall(goalItems, out) end
    end
    return out
end

function K.All()
    if dirty or not cache then cache, dirty = build(), false end
    return cache
end

-- Reasons to keep this item, or nil.
function K.Reasons(id) return id and K.All()[id] end

---------------------------------------------------------------------------
-- Tooltip
---------------------------------------------------------------------------
local function addLines(tt, id)
    local r = K.Reasons(id)
    if not r then return end
    tt:AddLine("Forever Planner: don't sell, you still need it", 1, 0.5, 0.15)
    for _, x in ipairs(r) do tt:AddLine("  " .. x.text, 1, 0.82, 0.5) end
    tt:Show()
end

local function itemIDFromLink(link) return link and tonumber(link:match("item:(%d+)")) end

FP:On("PLAYER_LOGIN", function()
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, d)
            if not (tt and tt.AddLine) then return end
            local id = d and d.id
            if not id and tt.GetItem then id = itemIDFromLink(select(2, tt:GetItem())) end
            if id then pcall(addLines, tt, id) end
        end)
    elseif GameTooltip and GameTooltip.HookScript then
        GameTooltip:HookScript("OnTooltipSetItem", function(tt)
            pcall(addLines, tt, itemIDFromLink(select(2, tt:GetItem())))
        end)
    end
end)

---------------------------------------------------------------------------
-- Marks in the default bags (other bag add-ons still get the tooltip line)
---------------------------------------------------------------------------
local ICON = "Interface\\GossipFrame\\AvailableQuestIcon"

local function containerFrames()
    local frames = {}
    for i = 1, (NUM_CONTAINER_FRAMES or 13) do
        local f = _G["ContainerFrame" .. i]
        if f then frames[#frames + 1] = f end
    end
    if ContainerFrameCombinedBags then frames[#frames + 1] = ContainerFrameCombinedBags end
    return frames
end

-- Every item button of a bag frame with its bag and slot.
local function buttons(f, fn)
    if f.EnumerateValidItems then
        for _, b in f:EnumerateValidItems() do
            local bag = b.GetBagID and b:GetBagID() or (b:GetParent() and b:GetParent():GetID())
            fn(b, bag, b:GetID())
        end
    elseif f.GetName and f:GetName() then
        for i = 1, (f.size or 36) do
            local b = _G[f:GetName() .. "Item" .. i]
            if b then fn(b, f:GetID(), b:GetID()) end
        end
    end
end

local function slotItem(bag, slot)
    if C_Container and C_Container.GetContainerItemID then return C_Container.GetContainerItemID(bag, slot) end
    if GetContainerItemID then return GetContainerItemID(bag, slot) end
end

local function markButton(b, bag, slot)
    local show = cfg().on and cfg().bags and bag and slot and K.Reasons(slotItem(bag, slot))
    if show and not b.fpKeep then
        b.fpKeep = b:CreateTexture(nil, "OVERLAY", nil, 7)
        b.fpKeep:SetTexture(ICON)
        b.fpKeep:SetSize(14, 14)
        b.fpKeep:SetPoint("TOPLEFT", 1, -1)
    end
    if b.fpKeep then b.fpKeep:SetShown(show and true or false) end
end

function K.MarkBags()
    for _, f in ipairs(containerFrames()) do
        if f:IsShown() then pcall(buttons, f, markButton) end
    end
end

local hookedFrames = {}
local function hookBags()
    for _, f in ipairs(containerFrames()) do
        if not hookedFrames[f] and f.UpdateItems then
            hookedFrames[f] = true
            hooksecurefunc(f, "UpdateItems", function(self) pcall(buttons, self, markButton) end)
        end
    end
    if ContainerFrame_Update and not hookedFrames.classic then
        hookedFrames.classic = true
        hooksecurefunc("ContainerFrame_Update", function(f) pcall(buttons, f, markButton) end)
    end
end

---------------------------------------------------------------------------
-- Sold anyway: warn and offer the buyback
---------------------------------------------------------------------------
local atMerchant, before = false, {}

local function bagCounts()
    return FP.Items.CountAll(FP.Items.BagIDs())
end

local function buybackIndex(id)
    if not (GetNumBuybackItems and GetBuybackItemLink) then return nil end
    for i = GetNumBuybackItems(), 1, -1 do
        if itemIDFromLink(GetBuybackItemLink(i)) == id then return i end
    end
end

-- How many of an item its reasons use together, or nil when one of them is unknown.
local function needed(reasons)
    local total = 0
    for _, r in ipairs(reasons) do
        if not r.need then return nil end
        total = total + r.need
    end
    return total
end

-- Kept items in your bags when the vendor opened, with their reasons (an item you
-- sell out of drops off the keep list, so the reasons are remembered here).
local function snapshot()
    before = {}
    local counts = bagCounts()
    for id, r in pairs(K.All()) do before[id] = { n = counts[id] or 0, reasons = r } end
end

if StaticPopupDialogs then
    StaticPopupDialogs.FOREVERPLANNER_SOLD_KEPT = {
        text = "You sold %s.\n\n%s\n\nBuy it back?",
        button1 = "Buy back",
        button2 = "No",
        OnAccept = function(_, data)
            local i = data and buybackIndex(data)
            if i and BuybackItem then BuybackItem(i) else FP:Print("It's no longer on the buyback tab.") end
        end,
        timeout = 0, whileDead = true, hideOnEscape = true, showAlert = true, preferredIndex = 3,
    }
end

local function checkSold()
    if not atMerchant or not cfg().on or not cfg().warn then return end
    local counts = bagCounts()
    local _, bank = FP.Crafting.Inventory()
    for id, was in pairs(before) do
        local now = counts[id] or 0
        -- Selling spares is fine: warn only when bags + bank drop below what's needed.
        local need = needed(was.reasons)
        local short = not need or now + (bank[id] or 0) < need
        if now < was.n and short and buybackIndex(id) then
            local name = FP.Items.Name(id) or ("item " .. id)
            local why = {}
            for _, r in ipairs(was.reasons) do why[#why + 1] = r.text end
            FP:Print(string.format("|cffff6020You sold %s, which you still need|r (%s). It's on the vendor's buyback tab.",
                name, table.concat(why, "; ")))
            if FP.db.sound and PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then PlaySound(SOUNDKIT.RAID_WARNING) end
            if StaticPopup_Show then
                local dlg = StaticPopup_Show("FOREVERPLANNER_SOLD_KEPT", name, table.concat(why, "\n"))
                if dlg then dlg.data = id end
            end
            break
        end
    end
    snapshot()
end

---------------------------------------------------------------------------
-- Updates
---------------------------------------------------------------------------
function K.Changed()
    dirty = true
    FP:Schedule("keep", 0.3, function()
        K.MarkBags()
        if atMerchant then checkSold() end
    end)
end

-- Kept items in your bags, for /fp keep.
function K.PrintList()
    if not cfg().on then FP:Print("Marking items not to sell is off (/fp options).") return end
    local counts, n = bagCounts(), 0
    for id, r in pairs(K.All()) do
        if (counts[id] or 0) > 0 then
            n = n + 1
            local why = {}
            for _, x in ipairs(r) do why[#why + 1] = x.text end
            FP:Print(string.format("%s x%d: %s", FP.Items.Name(id) or id, counts[id], table.concat(why, "; ")))
        end
    end
    if n == 0 then FP:Print("Nothing in your bags is needed for quests, writs or goals.") end
end

FP:On("PLAYER_LOGIN", function()
    hookBags()
    K.Changed()
end)
FP:On("MERCHANT_SHOW", function()
    atMerchant = true
    dirty = true
    snapshot()
end)
FP:On("MERCHANT_CLOSED", function() atMerchant = false end)
-- Bags change on a sale; quests change on accept, progress and turn-in.
for _, ev in ipairs({ "BAG_UPDATE_DELAYED", "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED" }) do
    FP:On(ev, K.Changed)
end
FP:On("BAG_OPEN", function() hookBags(); K.Changed() end)
