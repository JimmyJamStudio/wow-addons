local _, FP = ...

---------------------------------------------------------------------------
-- Argent Dawn On/Off switch: a button that shows while you carry the Argent
-- Dawn Commission (or its Seal / Rune upgrade). Click it to put the trinket
-- on in place of your weakest trinket; click again to swap that trinket back.
-- Gear can't change in combat, so a click during a fight waits for it to end.
---------------------------------------------------------------------------
local D = {}
FP.Dawn = D

-- Best first: the Rune and the Seal replace the Commission.
local DAWN_ITEMS = { 19812, 13209, 12846 }
local IS_DAWN = { [19812] = true, [13209] = true, [12846] = true }
D.ITEMS, D.IS_DAWN = DAWN_ITEMS, IS_DAWN
local TRINKET1, TRINKET2 = 13, 14

-- Where Scourgestones drop.
local DAWN_ZONES = {
    ["Eastern Plaguelands"] = true, ["Western Plaguelands"] = true,
    ["Stratholme"] = true, ["Scholomance"] = true,
}
local DAWN_MAPS = { [1422] = true, [1423] = true }

local function cfg()
    FP.db.dawn = FP.db.dawn or {}
    local c = FP.db.dawn
    if c.shown == nil then c.shown = true end
    if c.replace == nil then c.replace = "auto" end   -- "auto" | 13 | 14
    return c
end
D.Config = cfg

-- pcall that hands back every result (GetItemInfo's equip slot is the 9th).
local function passOk(ok, ...)
    if ok then return ... end
    return nil
end
local function call(fn, ...)
    if not fn then return nil end
    return passOk(pcall(fn, ...))
end

local function inCombat() return InCombatLockdown and InCombatLockdown() and true or false end

local function itemName(id)
    if not id then return "?" end
    return (FP.Items and FP.Items.Name and FP.Items.Name(id))
        or (C_Item and C_Item.GetItemNameByID and call(C_Item.GetItemNameByID, id))
        or (GetItemInfo and call(GetItemInfo, id)) or ("item " .. id)
end

local function itemIcon(id)
    return (C_Item and C_Item.GetItemIconByID and call(C_Item.GetItemIconByID, id))
        or (GetItemIcon and call(GetItemIcon, id)) or "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function equippedID(slot)
    return GetInventoryItemID and call(GetInventoryItemID, "player", slot) or nil
end

-- A trinket that's only on for the ride (Carrot on a Stick): Travel Gear swaps it in and out,
-- so it's never the trinket to swap back to.
local function isTravelTrinket(id)
    local t = id and FP.db and FP.db.travel
    for _, item in pairs(t and t.slots or {}) do
        if item.id == id then return true end
    end
    return false
end

-- The trinket a slot really holds: under the Carrot, the one that comes back at dismount.
local function underTravel(slot, id)
    if not isTravelTrinket(id) then return id end
    local saved = FP.db.travel.savedNormal and FP.db.travel.savedNormal[slot]
    return saved and saved.id or nil
end

-- Bag slot of an item, or nil.
local function findInBags(itemID)
    if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo) then return nil end
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, (call(C_Container.GetContainerNumSlots, bag) or 0) do
            local info = call(C_Container.GetContainerItemInfo, bag, slot)
            if info and info.itemID == itemID then return bag, slot, info end
        end
    end
    return nil
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------
-- The Dawn trinket you're wearing: itemID, slot.
function D.Equipped()
    for _, s in ipairs({ TRINKET1, TRINKET2 }) do
        local id = equippedID(s)
        if id and IS_DAWN[id] then return id, s end
    end
    return nil
end

-- The best Dawn trinket in your bags.
function D.InBags()
    for _, id in ipairs(DAWN_ITEMS) do
        if findInBags(id) then return id end
    end
    return nil
end

function D.InDawnZone()
    local zone = GetRealZoneText and call(GetRealZoneText)
    if type(zone) == "string" and DAWN_ZONES[zone] then return true end
    local map = C_Map and C_Map.GetBestMapForUnit and call(C_Map.GetBestMapForUnit, "player")
    return map and DAWN_MAPS[map] or false
end

local function itemLevel(id)
    if not id then return -1 end
    local lvl = C_Item and C_Item.GetDetailedItemLevelInfo and call(C_Item.GetDetailedItemLevelInfo, id)
    if type(lvl) ~= "number" and GetItemInfo then lvl = select(4, call(GetItemInfo, id)) end
    return tonumber(lvl) or 0
end

local function itemQuality(id)
    local q = C_Item and C_Item.GetItemQualityByID and call(C_Item.GetItemQualityByID, id)
    if type(q) ~= "number" and GetItemInfo then q = select(3, call(GetItemInfo, id)) end
    return tonumber(q) or 0
end

-- The trinket slot to give up: an empty one, your choice, or the lower item level
-- (then lower quality; the bottom slot on a tie).
function D.WorstSlot()
    local a, b = equippedID(TRINKET1), equippedID(TRINKET2)
    if not a then return TRINKET1 end
    if not b then return TRINKET2 end
    local pick = cfg().replace
    if pick == TRINKET1 or pick == TRINKET2 then return pick end
    -- On a mount, judge the trinket you'll get back, not the Carrot.
    a, b = underTravel(TRINKET1, a), underTravel(TRINKET2, b)
    local la, lb = itemLevel(a), itemLevel(b)
    if la ~= lb then return la < lb and TRINKET1 or TRINKET2 end
    local qa, qb = itemQuality(a), itemQuality(b)
    if qa ~= qb then return qa < qb and TRINKET1 or TRINKET2 end
    return TRINKET2
end

---------------------------------------------------------------------------
-- Swapping
---------------------------------------------------------------------------
local function equipToSlot(itemID, slot)
    local equip = (C_Item and C_Item.EquipItemByName) or EquipItemByName
    if equip and pcall(equip, itemID, slot) then return true end
    local bag, bslot = findInBags(itemID)
    local pickup = (C_Container and C_Container.PickupContainerItem) or PickupContainerItem
    if not (bag and pickup and EquipCursorItem) then return false end
    if CursorHasItem and CursorHasItem() and ClearCursor then ClearCursor() end
    pcall(pickup, bag, bslot)
    local ok = pcall(EquipCursorItem, slot)
    if CursorHasItem and CursorHasItem() and ClearCursor then ClearCursor() end
    return ok
end

-- Take whatever is in a slot off into the bags.
local function unequip(slot)
    if not PickupInventoryItem then return false end
    if CursorHasItem and CursorHasItem() and ClearCursor then ClearCursor() end
    pcall(PickupInventoryItem, slot)
    if not (CursorHasItem and CursorHasItem()) then return false end
    if PutItemInBackpack then pcall(PutItemInBackpack) end
    for bag = 1, (NUM_BAG_SLOTS or 4) do
        if not (CursorHasItem and CursorHasItem()) then break end
        local inv = ContainerIDToInventoryID and call(ContainerIDToInventoryID, bag)
            or (C_Container and C_Container.ContainerIDToInventoryID and call(C_Container.ContainerIDToInventoryID, bag))
        if inv and PutItemInBag then pcall(PutItemInBag, inv) end
    end
    if CursorHasItem and CursorHasItem() then
        if ClearCursor then ClearCursor() end
        return false
    end
    return true
end

-- On: put the Dawn trinket on; remember what it replaced.
function D.On()
    local id = D.InBags()
    if not id then return false end
    local slot = D.WorstSlot()
    local prev = equippedID(slot)
    local old, empty = cfg().restore, prev == nil or nil
    local riding = isTravelTrinket(prev)
    if riding then
        -- Clicked on a mount: what it really replaces is the trinket you'd get back at dismount.
        prev = underTravel(slot, prev)
        if IS_DAWN[prev or 0] then prev = old and old.slot == slot and old.itemID or nil end
    end
    cfg().restore = { slot = slot, itemID = prev, dawnID = id, empty = empty }
    if not equipToSlot(id, slot) then
        cfg().restore = old
        FP:Print("Couldn't put " .. itemName(id) .. " on. Is the item locked or your bags busy?")
        return false
    end
    -- Leave the Dawn trinket on at dismount, instead of swapping the old one over it.
    if riding and FP.db.travel.savedNormal then FP.db.travel.savedNormal[slot] = nil end
    FP:Print(string.format("|cff33f29eArgent Dawn on:|r %s%s. Click the Dawn button again to swap back.",
        itemName(id), prev and (" in place of " .. itemName(prev)) or ""))
    return true
end

-- Is this a trinket (and not a Dawn one)?
local function isTrinket(id)
    if not id or IS_DAWN[id] then return false end
    local loc = C_Item and C_Item.GetItemInventoryTypeByID and call(C_Item.GetItemInventoryTypeByID, id)
    if loc == 12 then return true end   -- Enum.InventoryType.IndexTrinketType
    local equipLoc = GetItemInfo and select(9, call(GetItemInfo, id))
    return equipLoc == "INVTYPE_TRINKET"
end

-- The best trinket in your bags (highest item level, then quality), Dawn and mount ones aside.
function D.BestBagTrinket()
    if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo) then return nil end
    local best, bl, bq
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, (call(C_Container.GetContainerNumSlots, bag) or 0) do
            local info = call(C_Container.GetContainerItemInfo, bag, slot)
            local id = info and info.itemID
            if id and isTrinket(id) and not isTravelTrinket(id) then
                local l, q = itemLevel(id), itemQuality(id)
                if not best or l > bl or (l == bl and q > bq) then best, bl, bq = id, l, q end
            end
        end
    end
    return best
end

-- Off: swap back the trinket the Dawn one replaced. If EZGG never saw that (it went on
-- before EZGG was watching), put on your best trinket from your bags instead.
function D.Off()
    local id, slot = D.Equipped()
    if not id then return false end
    local r = cfg().restore
    local back = r and r.slot == slot and r.itemID or nil
    if isTravelTrinket(back) then back = nil end   -- saved by 0.3.50 and earlier
    if back and not findInBags(back) then
        FP:Print(string.format("%s isn't in your bags any more, so here's your best trinket instead.", itemName(back)))
        back = nil
    end
    local guessed = false
    if not back and not (r and r.slot == slot and r.itemID == nil and r.empty) then
        back = D.BestBagTrinket()
        guessed = back ~= nil
    end
    if back then
        if equipToSlot(back, slot) then
            cfg().restore = nil
            FP:Print(string.format("|cffc4c9d2Argent Dawn off:|r %s is %s.", itemName(back),
                guessed and "on (your best trinket in your bags)" or "back on"))
            return true
        end
        FP:Print("Couldn't put " .. itemName(back) .. " on. Is the item locked or your bags busy?")
        return false
    end
    -- The slot was empty before, or there's no other trinket in your bags: just take it off.
    if unequip(slot) then
        cfg().restore = nil
        FP:Print("|cffc4c9d2Argent Dawn off:|r " .. itemName(id) .. " is back in your bags.")
        return true
    end
    FP:Print("No room in your bags for " .. itemName(id) .. ".")
    return false
end

local pending   -- "on" | "off" while waiting for combat to end

function D.Toggle()
    local want = D.Equipped() and "off" or "on"
    if inCombat() then
        if pending == want then pending = nil else pending = want end
        FP:Print(pending and ("Argent Dawn: will switch " .. pending .. " when combat ends.") or "Argent Dawn: switch cancelled.")
        D.Update()
        return
    end
    pending = nil
    if want == "on" then D.On() else D.Off() end
    D.Update()
end

FP:On("PLAYER_REGEN_ENABLED", function()
    if not pending then return end
    local want = pending
    pending = nil
    local on = D.Equipped() ~= nil
    if want == "on" and not on then D.On() elseif want == "off" and on then D.Off() end
    D.Update()
end)

-- Watch the trinket slots, so EZGG knows what a Dawn trinket replaced however it went on
-- (the button, by hand, or the game picking the other slot), and forgets once it's off.
local function watchSlot(slot)
    local c = cfg()
    c.seen = c.seen or {}
    local cur = equippedID(slot)
    if isTravelTrinket(cur) then return end   -- mounted: the slot's real trinket comes back
    if cur and IS_DAWN[cur] then
        local r = c.restore
        if not (r and r.slot == slot) then
            local prev = c.seen[slot]
            if isTravelTrinket(prev) then prev = nil end
            c.restore = { slot = slot, itemID = prev or nil, dawnID = cur, empty = prev == false or nil }
        end
    else
        c.seen[slot] = cur or false
        local r = c.restore
        if r and r.slot == slot then c.restore = nil end
    end
end
D._WatchSlot = watchSlot

FP:On("PLAYER_EQUIPMENT_CHANGED", function(_, slot)
    if slot ~= TRINKET1 and slot ~= TRINKET2 then return end
    if FP.db then watchSlot(slot) end
    FP:Schedule("dawnbtn", 0.1, D.Update)
end)

-- At login: note the trinkets you're wearing (a Dawn one keeps any older record).
FP:On("PLAYER_ENTERING_WORLD", function()
    if not FP.db then return end
    local c = cfg()
    c.seen = c.seen or {}
    for _, s in ipairs({ TRINKET1, TRINKET2 }) do
        local cur = equippedID(s)
        if cur and not IS_DAWN[cur] and not isTravelTrinket(cur) then c.seen[s] = cur end
    end
end)

---------------------------------------------------------------------------
-- The button
---------------------------------------------------------------------------
local btn
local T

local function build()
    if btn then return btn end
    T = FP.Theme
    local b = CreateFrame("Button", "EZGGDawnButton", UIParent)
    b:SetSize(52, 52)
    b:SetFrameStrata("MEDIUM")
    b:SetClampedToScreen(true)
    b:SetMovable(true)
    b:EnableMouse(true)
    b:EnableMouseWheel(true)
    b:RegisterForDrag("LeftButton")
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    T.Backdrop(b, T.C.HUD_BG, T.C.ACCENT_BORDER, T.C.ACCENT)

    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 6, -5)
    b.icon:SetPoint("BOTTOMRIGHT", -6, 7)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    if T.UtilityTrim then T.UtilityTrim(b) end

    local tagBg = b:CreateTexture(nil, "OVERLAY")
    tagBg:SetPoint("BOTTOMLEFT", 2, 2)
    tagBg:SetPoint("BOTTOMRIGHT", -2, 2)
    tagBg:SetHeight(12)
    tagBg:SetColorTexture(0.025, 0.037, 0.05, 0.91)
    b.tag = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.tag:SetPoint("CENTER", tagBg, "CENTER", 0, 0)
    b.tag:SetWordWrap(false)
    local tagFont = "Fonts\\ARIALN.TTF"
    if not pcall(b.tag.SetFont, b.tag, tagFont, 9, "OUTLINE") then tagFont = (b.tag:GetFont()) or "Fonts\\FRIZQT__.TTF" end
    -- Shrink the label until it fits the button.
    function b.SetTag(text)
        b.tag:SetText(text)
        local sz = 9
        pcall(b.tag.SetFont, b.tag, tagFont, sz, "OUTLINE")
        while sz > 6.5 and b.tag:GetStringWidth() > b:GetWidth() - 6 do
            sz = sz - 0.5
            pcall(b.tag.SetFont, b.tag, tagFont, sz, "OUTLINE")
        end
    end

    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 1, -3)
    hl:SetPoint("BOTTOMRIGHT", -1, 1)
    hl:SetColorTexture(1, 0.86, 0.62, 0.10)

    b:SetScript("OnDragStart", function(self) FP.Layout.StartButtonDrag("dawnBtn", self) end)
    b:SetScript("OnDragStop", function(self) FP.Layout.StopButtonDrag("dawnBtn", self) end)
    b:SetScript("OnMouseWheel", function(self, delta)
        if inCombat() or not (IsControlKeyDown and IsControlKeyDown()) then return end
        local nxt = math.floor(((self:GetScale() or 1) + delta * 0.05) * 100 + 0.5) / 100
        if FP.Layout and FP.Layout.SetHUDScale then FP.Layout.SetHUDScale("dawnBtn", self, nxt)
        else self:SetScale(math.max(0.7, math.min(1.6, nxt))) end
    end)
    b:SetScript("OnClick", function(self, button)
        if FP.Layout.JustDragged(self) then return end
        if not FP.Layout.IsUseClick(button) then
            local c = cfg()
            local function mark(v) return (c.replace == v) and "|cff33f29e> |r" or "    " end
            FP.UI.PickList(self, {
                { header = "Replace which trinket" },
                { text = mark("auto") .. "Lowest item level (auto)", value = function() c.replace = "auto" end },
                { text = mark(TRINKET1) .. "Top trinket slot", value = function() c.replace = TRINKET1 end },
                { text = mark(TRINKET2) .. "Bottom trinket slot", value = function() c.replace = TRINKET2 end },
                { divider = true },
                FP.Layout.ClickModeEntry(),
                { text = "Hide this button", value = function() c.shown = false; D.Update()
                    FP:Print("Argent Dawn button hidden. Bring it back with /ezgg dawn.") end },
            }, function(fn) fn() end)
            return
        end
        D.Toggle()
    end)
    b:SetScript("OnEnter", function(self) D.ShowTooltip(self) end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)

    btn = b
    if FP.Layout then FP.Layout.ApplyHUD("dawnBtn", b) else b:SetPoint("CENTER", UIParent, "CENTER", 373, -116) end
    return b
end

function D.ShowTooltip(self)
    local use, edit = FP.Layout.ClickWords()
    local id, slot = D.Equipped()
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    if id then
        GameTooltip:AddLine("Argent Dawn: ON", 0.20, 0.95, 0.62)
        GameTooltip:AddLine(itemName(id) .. " is on: Scourgestones drop for you.", 0.85, 0.88, 0.94, true)
        local r = cfg().restore
        local best = D.BestBagTrinket()
        if r and r.slot == slot and r.itemID and findInBags(r.itemID) then
            GameTooltip:AddLine(use .. ": swap " .. itemName(r.itemID) .. " back on", 1, 1, 1, true)
        elseif r and r.slot == slot and r.empty then
            GameTooltip:AddLine(use .. ": take it off (the slot was empty)", 1, 1, 1, true)
        elseif best then
            GameTooltip:AddLine(use .. ": put on " .. itemName(best) .. " (your best trinket in your bags)", 1, 1, 1, true)
        else
            GameTooltip:AddLine(use .. ": take it off", 1, 1, 1, true)
        end
    else
        local bagID = D.InBags()
        GameTooltip:AddLine("Argent Dawn: OFF", 0.75, 0.78, 0.84)
        if bagID then
            local s = D.WorstSlot()
            local cur = equippedID(s)
            GameTooltip:AddLine(use .. ": put " .. itemName(bagID) .. " on" ..
                (cur and (" in place of " .. itemName(cur)) or ""), 1, 1, 1, true)
        end
        if D.InDawnZone() then
            GameTooltip:AddLine("You're where Scourgestones drop.", 1, 0.82, 0.25, true)
        end
    end
    if pending then GameTooltip:AddLine("Switching " .. pending .. " when combat ends.", 1, 0.82, 0.25) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(FP.Theme.FormatHint(edit .. ": which trinket / hide"), 1, 1, 1, true)
    GameTooltip:AddLine(FP.Theme.FormatHint(FP.Layout.MOVE_HINT), 1, 1, 1, true)
    GameTooltip:Show()
end

-- What the button should show: "on", "off", or nil (hidden).
function D.State()
    if not (FP.db and cfg().shown) then return nil end
    if D.Equipped() then return "on" end
    if D.InBags() then return "off" end
    return nil
end

local previewing = false

function D.Update()
    if not FP.db then return end
    local state = D.State()
    if previewing and not state then state = "off" end
    if not state then
        if btn then
            btn:Hide()
            if FP.Layout then FP.Layout.RefreshUtilityDock() end
        end
        return
    end
    local b = build()
    local id = D.Equipped() or D.InBags() or DAWN_ITEMS[3]
    b.icon:SetTexture(itemIcon(id))
    if pending then
        T.SetBorderColor(b, T.C.GOLD)
        b.SetTag("|cffffd240AFTER FIGHT|r")
        b.icon:SetDesaturated(false)
    elseif state == "on" then
        T.SetBorderColor(b, T.C.ACCENT)
        b.SetTag("|cff33f29eDAWN ON|r")
        b.icon:SetDesaturated(false)
    else
        -- Off: grey, unless you're in the Plaguelands, where it glows gold to remind you.
        local zone = D.InDawnZone()
        T.SetBorderColor(b, zone and T.C.GOLD or T.C.ACCENT_BORDER)
        b.SetTag(zone and "|cffffd240DAWN OFF|r" or "|cff9aa4b4DAWN OFF|r")
        b.icon:SetDesaturated(true)
    end
    b:Show()
    if FP.Layout then FP.Layout.RefreshUtilityDock() end
    if GameTooltip:IsOwned(b) then D.ShowTooltip(b) end
end

-- Entering or leaving the Plaguelands: a nudge in chat when the switch is the wrong way round.
local lastZoneState
local function zoneNudge()
    if not (FP.db and cfg().shown) then return end
    local inZone = D.InDawnZone() and true or false
    if lastZoneState == inZone then return end
    local first = lastZoneState == nil
    lastZoneState = inZone
    local on = D.Equipped() ~= nil
    if inZone and not on and D.InBags() then
        FP:Print("|cffffd240Scourgestones drop here|r and your Argent Dawn trinket is off. Click the Dawn button to put it on.")
    elseif not inZone and on and not first and cfg().restore then
        FP:Print("Left the Plaguelands with your Argent Dawn trinket on. Click the Dawn button to swap your trinket back.")
    end
end

for _, ev in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "ZONE_CHANGED_NEW_AREA", "GET_ITEM_INFO_RECEIVED" }) do
    FP:On(ev, function() FP:Schedule("dawnbtn", 0.2, D.Update) end)
end
for _, ev in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" }) do
    FP:On(ev, function() FP:Schedule("dawnzone", 1.5, zoneNudge) end)
end

if FP.Layout then
    FP.Layout.RegisterHUD({
        key = "dawnBtn", frameName = "EZGGDawnButton",
        label = "EZGG: Argent Dawn switch",
        defaultPoint = { "CENTER", "CENTER", 373, -116 },
        -- Until you place it yourself, it sits just right of the mount button, wherever that is.
        legacyPoint = function()
            local m = FP.Layout.GetHUD and FP.Layout.GetHUD("mountBtn")
            local p = (m and m.point) or (FP.db and FP.db.mountBtn and FP.db.mountBtn.point)
            if not (p and p[1] and p[3] and p[4]) then return nil end
            return { p[1], p[2], p[3] + 66, p[4] }
        end,
        getFrame = function() return build() end,
        preview = function() previewing = true; D.Update() end,
        endPreview = function() previewing = false; D.Update() end,
    })
end
