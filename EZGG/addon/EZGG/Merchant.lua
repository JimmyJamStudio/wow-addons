-- EZGG: restock panel beside the vendor window, with "Buy" buttons
local _, FP = ...
local M = {}
FP.Merchant = M

local panel, rows
local open = false
local autoBoughtThisVisit = false
local shiftAtOpen = false
local autoBuyRetried = false
local justBought = {}

local function itemInfo(index)
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local ok, info = pcall(C_MerchantFrame.GetItemInfo, index)
        if ok and type(info) == "table" then return info end
    end
    if GetMerchantItemInfo then
        local name, _, price, stackCount, numAvailable, isPurchasable, isUsable, hasExtendedCost = GetMerchantItemInfo(index)
        if name then
            return { name = name, price = price, stackCount = stackCount, numAvailable = numAvailable,
                     isPurchasable = isPurchasable, isUsable = isUsable, hasExtendedCost = hasExtendedCost }
        end
    end
    return nil
end

local function itemID(index)
    if GetMerchantItemID then
        local id = GetMerchantItemID(index)
        if id then return id end
    end
    local link = GetMerchantItemLink and GetMerchantItemLink(index)
    return link and tonumber(link:match("item:(%d+)"))
end

---------------------------------------------------------------------------
-- Who sells what. Vendors you've talked to are remembered:
-- FP.db.vendors[npcID] = { name, sub, map = uiMapID, cats = { food = true, ... } }
-- QuestieDB fills the gaps for towns you haven't shopped in yet.
---------------------------------------------------------------------------
local current   -- the vendor window that's open: { id, name }

local function npcFromGUID(guid)
    if not guid then return nil end
    local kind, _, _, _, _, id = strsplit("-", guid)
    if kind == "Creature" then return tonumber(id) end
end

function M.PlayerMap()
    return C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
end

local QDB = function() return _G.LibQuestieDB end

-- uiMapID -> QuestieDB AreaID (zone), from QuestieDB's own zone table.
local mapToArea
local function areaForMap(map)
    if not map then return nil end
    if mapToArea == nil then
        mapToArea = false
        local Q = QDB()
        local zone = Q and Q.Support and Q.Support.Get and Q.Support.Get("ZoneDB")
        local src = zone and zone.private and zone.private.uiMapIdToAreaId
        local load = loadstring or load
        if type(src) == "string" and load then
            local fn = load(src)
            local ok, t = pcall(fn or error)
            if ok and type(t) == "table" then mapToArea = t end
        end
        local over = zone and zone.private and zone.private.uiMapIdToAreaIdOverride
        if mapToArea and type(over) == "string" then
            local fn = load(over)
            local ok, t = pcall(fn or error)
            if ok and type(t) == "table" then for k, v in pairs(t) do mapToArea[k] = v end end
        end
    end
    return mapToArea and mapToArea[map]
end

-- AreaID -> uiMapID (the zone or city map, for arrows). Uses QuestieDB when installed,
-- otherwise the zones shipped in TradeData.lua (FP.ZONES: every place the add-on points at).
local areaToMap
function M.MapForArea(area)
    if not areaToMap then
        areaForMap(0)   -- loads the table
        if not mapToArea then
            local z = FP.ZONES and FP.ZONES[area]
            return z and z[1]
        end
        areaToMap = {}
        local zoneTypes
        if Enum and Enum.UIMapType and Enum.UIMapType.Zone and Enum.UIMapType.City then
            zoneTypes = { [Enum.UIMapType.Zone] = true, [Enum.UIMapType.City] = true }
        end
        for map, a in pairs(mapToArea) do
            local info = C_Map.GetMapInfo and C_Map.GetMapInfo(map)
            local good = info and (not zoneTypes or zoneTypes[info.mapType])
            if good and a and (not areaToMap[a] or map < areaToMap[a]) then areaToMap[a] = map end
        end
    end
    local z = FP.ZONES and FP.ZONES[area]
    return areaToMap[area] or (z and z[1])
end

---------------------------------------------------------------------------
-- Town or campfire? Sleeping bags and campfires make you "rested" too, so
-- resting alone doesn't mean you're in town. We call it town when you're in a
-- capital, or near an innkeeper (QuestieDB spawns, scanned once per session
-- in the background).
---------------------------------------------------------------------------
local CAPITAL_AREAS = { [1519] = true, [1637] = true, [1537] = true, [1638] = true, [1657] = true, [1497] = true }
local INN_RADIUS = 8          -- map units (0-100 across the zone map)
local inns                    -- inns[areaID] = { {x, y}, ... } once the scan finishes
local scanning = false

local function scanInns()
    local Q = _G.LibQuestieDB
    local Npc = Q and Q.Npc
    if scanning or inns or not (Npc and Npc.GetAllIds and Npc.npcFlags and Npc.spawns and bit and bit.band) then return end
    scanning = true
    local flag = (Q.Enum and Q.Enum.npcFlags and Q.Enum.npcFlags.INNKEEPER) or 128
    local ok, ids = pcall(Npc.GetAllIds)
    if not ok or type(ids) ~= "table" then scanning = false; return end
    local found, i = {}, 1
    local ticker
    ticker = C_Timer.NewTicker(0.05, function()
        local stop = math.min(i + 400, #ids)
        for n = i, stop do
            local id = ids[n]
            local fok, flags = pcall(Npc.npcFlags, id)
            if fok and flags and bit.band(flags, flag) ~= 0 then
                local sok, spawns = pcall(Npc.spawns, id)
                for area, coords in pairs(sok and spawns or {}) do
                    found[area] = found[area] or {}
                    for _, c in ipairs(coords) do table.insert(found[area], { c[1], c[2] }) end
                end
            end
        end
        i = stop + 1
        if i > #ids then
            ticker:Cancel()
            inns, scanning = found, false
        end
    end)
end
M.ScanInns = scanInns

-- true (town), false (out in the wild), or nil (can't tell yet).
function M.InTown()
    local map = M.PlayerMap()
    local area = areaForMap(map)
    if not area then return nil end
    if CAPITAL_AREAS[area] then return true end
    local info = C_Map.GetMapInfo and C_Map.GetMapInfo(map)
    if info and Enum and Enum.UIMapType and info.mapType == Enum.UIMapType.City then return true end
    if not inns then scanInns(); return nil end
    local pos = C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(map, "player")
    if not pos then return nil end
    local px, py = pos:GetXY()
    if not (px and py) or (issecretvalue and (issecretvalue(px) or issecretvalue(py))) then return nil end
    px, py = px * 100, py * 100
    for _, c in ipairs(inns[area] or {}) do
        local dx, dy = c[1] - px, c[2] - py
        if dx * dx + dy * dy <= INN_RADIUS * INN_RADIUS then return true end
    end
    return false
end

local function friendly(npc)
    local NPC = QDB() and QDB().Npc
    local f = NPC and NPC.friendlyToFaction and NPC.friendlyToFaction(npc)
    if not f then return true end
    local mine = UnitFactionGroup("player") == "Horde" and "H" or "A"
    return f:find(mine, 1, true) ~= nil
end

-- Vendors in this zone that sell something for `cat`:
-- { [npcID] = { name, sub, visited } }, or an empty table.
function M.SellersHere(cat)
    local out = {}
    local map = M.PlayerMap()
    if not map then return out end
    for id, v in pairs(FP.db.vendors or {}) do
        if v.map == map and v.cats and v.cats[cat] then
            out[id] = { name = v.name, sub = v.sub, visited = true }
        end
    end
    -- QuestieDB: vendors here selling any item you've seen in this category.
    local Q = QDB()
    local area = areaForMap(map)
    if not (Q and Q.Item and Q.Item.vendors and Q.Npc and area) then return out end
    for itemID, s in pairs((FP.db.seen or {})[cat] or {}) do
        if FP.Items.CanUse(itemID, s.l) then
            local ok, npcs = pcall(Q.Item.vendors, itemID)
            for _, npc in ipairs(ok and npcs or {}) do
                if not out[npc] and not (FP.db.vendors and FP.db.vendors[npc]) then
                    local sok, spawns = pcall(Q.Npc.spawns, npc)
                    if sok and spawns and spawns[area] and friendly(npc) then
                        out[npc] = { name = Q.Npc.name(npc) or ("NPC " .. npc), sub = Q.Npc.subName and Q.Npc.subName(npc) }
                    end
                end
            end
        end
    end
    return out
end

-- "Innkeeper Allison, Elaine Trias (Cheese Merchant)" or nil.
function M.SellersText(cat, max)
    local list = {}
    for _, v in pairs(M.SellersHere(cat)) do list[#list + 1] = v end
    if #list == 0 then return nil end
    table.sort(list, function(a, b)
        if (a.visited or false) ~= (b.visited or false) then return a.visited and true or false end
        return a.name < b.name
    end)
    local parts = {}
    for i = 1, math.min(#list, max or 3) do
        local v = list[i]
        parts[i] = v.sub and v.sub ~= "" and (v.name .. " (" .. v.sub .. ")") or v.name
    end
    if #list > (max or 3) then parts[#parts + 1] = string.format("%d more", #list - (max or 3)) end
    return table.concat(parts, ", ")
end

-- Everything this vendor sells for gold, with its restock categories.
-- Also remembers each item for the "Buy" picker in the options, and what
-- this vendor sells for the city reminder.
-- Returns stock[cat] = { { index, id, info, rank, usable }, ... }.
function M.Stock()
    local stock = {}
    local wanted = FP.Items.WantedAmmo()
    local sells = {}
    for index = 1, (GetMerchantNumItems and GetMerchantNumItems() or 0) do
        local id, info = itemID(index), itemInfo(index)
        if id and info and (info.price or 0) > 0 and not info.hasExtendedCost and info.isPurchasable ~= false then
            local cats, c = FP.Items.CategoriesOf(id, wanted)
            local unlimited = (info.numAvailable == nil or info.numAvailable < 0)
            for cat in pairs(cats) do
                FP.Items.Remember(cat, id, c, unlimited)
                sells[cat] = true
                stock[cat] = stock[cat] or {}
                table.insert(stock[cat], { index = index, id = id, info = info,
                    rank = FP.Items.Rank(cat, c), usable = info.isUsable ~= false })
            end
        end
    end
    if current and current.id then
        FP.db.vendors = FP.db.vendors or {}
        local v = FP.db.vendors[current.id] or {}
        FP.db.vendors[current.id] = v
        v.name, v.map, v.cats = current.name, M.PlayerMap() or v.map, sells
        local NPC = QDB() and QDB().Npc
        v.sub = v.sub or (NPC and NPC.subName and NPC.subName(current.id))
    end
    current = current and { id = current.id, name = current.name, sells = sells }
    return stock
end

-- For each short category, what to buy here (your pick, or else the
-- highest-level item you can use, cheaper on ties) and how much to reach the
-- restock target.
function M.Offers()
    local stock = M.Stock()   -- always scan, so the options picker learns this vendor
    local short = FP.Restock.VendorNeeds()
    local offers = {}
    for _, row in ipairs(short) do
        local prefer = FP.Items.PICKABLE[row.key] and row.cfg.prefer
        local best, picked, few
        for _, s in ipairs(stock[row.key] or {}) do
            if prefer and s.id == prefer then picked = s end
            local usable = s.usable and (row.key ~= "lure" or FP.Items.CanUse(s.id))
            -- Vendors stock the strongest lure one at a time: only when there's enough of it.
            local n = s.info.numAvailable
            local scarce = row.key == "lure" and n and n >= 0 and n < row.target - row.count or false
            if usable and (not best or (few and not scarce) or (few == scarce and (s.rank > best.rank
                or (s.rank == best.rank and s.info.price < best.info.price)))) then
                best, few = s, scarce
            end
        end
        local choice = picked or best
        if choice then
            local rank = choice.rank or 0
            local expected = FP.Items.ExpectedVendorRank and FP.Items.ExpectedVendorRank(row.key)
            local below = expected ~= nil and rank < expected
            local o = { row = row, index = choice.index, id = choice.id, info = choice.info,
                        choices = stock[row.key], picked = picked ~= nil,
                        pickMissing = (prefer and not picked) and true or false,
                        rank = rank, expectedRank = expected,
                        belowBest = (not picked) and below or false,
                        pickedBelowBest = (picked ~= nil) and below or false }
            local per = math.max(o.info.stackCount or 1, 1)        -- items per purchase
            local need = math.max(row.target - row.count, 1)
            -- Filling a quiver: round down so the last lot doesn't spill into your bags.
            local buys = row.autoTarget and math.floor(need / per) or math.ceil(need / per)
            if o.info.numAvailable and o.info.numAvailable >= 0 then buys = math.min(buys, o.info.numAvailable) end
            local affordable = math.floor(GetMoney() / o.info.price)
            o.buys = math.min(buys, affordable)
            o.per = per
            o.cost = o.buys * o.info.price
            if o.buys > 0 then offers[#offers + 1] = o end
        end
    end

    -- Craft goal materials this vendor sells (Salt, Thread, dyes...).
    if FP.Goals and #FP.Goals.List() > 0 then
        local byID = {}
        for index = 1, (GetMerchantNumItems and GetMerchantNumItems() or 0) do
            local id, info = itemID(index), itemInfo(index)
            if id and info and (info.price or 0) > 0 and not info.hasExtendedCost and info.isPurchasable ~= false then
                byID[id] = { index = index, info = info }
            end
        end
        for _, l in ipairs(FP.Goals.Shopping()) do
            local s = byID[l.id]
            if s and l.short > 0 then
                local per = math.max(s.info.stackCount or 1, 1)
                local buys = math.ceil(l.short / per)
                if s.info.numAvailable and s.info.numAvailable >= 0 then buys = math.min(buys, s.info.numAvailable) end
                buys = math.min(buys, math.floor(GetMoney() / s.info.price))
                if buys > 0 then
                    offers[#offers + 1] = {
                        row = { key = "goal", label = "Goal", count = l.have, target = l.need, cfg = {} },
                        index = s.index, id = l.id, info = s.info, per = per, buys = buys,
                        cost = buys * s.info.price, goal = true,
                    }
                end
            end
        end
    end
    return offers
end

local function buy(o)
    if o.per > 1 then
        -- Sold in lots (e.g. 200 arrows): one call per lot.
        for _ = 1, o.buys do BuyMerchantItem(o.index) end
    else
        local maxStack = (GetMerchantItemMaxStack and GetMerchantItemMaxStack(o.index)) or 20
        local left = o.buys
        while left > 0 do
            local q = math.min(left, math.max(maxStack, 1))
            BuyMerchantItem(o.index, q)
            left = left - q
        end
    end
end

local function rankText(cat, rank)
    if FP.Items.RankLabel then return FP.Items.RankLabel(cat, rank) end
    return "lvl " .. math.max(rank or 0, 1)
end

-- Decide whether an offer qualifies for automatic purchase at a vendor.
-- Returns (true) or (false, reason).
function M.CanAutoBuy(o)
    local ab = FP.db and FP.db.autoBuy
    if not (ab and ab.enabled and o and (o.buys or 0) > 0) then return false, "disabled" end
    local cats = ab.cats or {}
    if o.goal then
        if not cats.goals then return false, "category" end
    elseif o.row and o.row.key and o.row.key:find("^item:") then
        if not cats.tracked then return false, "category" end
    else
        if not (o.row and cats[o.row.key]) then return false, "category" end
    end
    if ab.onlyLow and not o.goal and o.row and not o.row.low then
        return false, "not-low"
    end
    if ab.onlyBest ~= false and not o.goal then
        if o.pickMissing then return false, "pick-missing" end
        if o.belowBest then return false, "below-best" end
    end
    return true
end

-- Run opt-in automatic buying once when a vendor opens. Returns bought[], skipped[].
function M.AutoBuy(offers)
    local ab = FP.db and FP.db.autoBuy
    if not (ab and ab.enabled) then return {}, {} end
    offers = offers or M.Offers()
    local bought, skipped = {}, {}
    -- Apply category restrictions before merging overlapping targets.
    local plan, byID = {}, {}
    for _, o in ipairs(offers) do
        local ok, reason = M.CanAutoBuy(o)
        if ok then
            local entry = byID[o.id]
            if not entry then
                entry = { offer = o, keys = {} }
                plan[#plan + 1], byID[o.id] = entry, entry
            elseif o.buys * o.per > entry.offer.buys * entry.offer.per then
                entry.offer = o
            end
            table.insert(entry.keys, o.goal and ("goal:" .. o.id) or o.row.key)
        elseif reason == "below-best" then
            skipped[#skipped + 1] = string.format("%s (only %s; you can use %s)",
                o.row.label, rankText(o.row.key, o.rank), rankText(o.row.key, o.expectedRank))
        elseif reason == "pick-missing" then
            skipped[#skipped + 1] = string.format("%s (doesn't sell your pick: %s)",
                o.row.label, FP.Items.Name(o.row.cfg.prefer))
        end
    end
    local budget, totalCost = GetMoney(), 0
    for _, entry in ipairs(plan) do
        local o = entry.offer
        local lots = math.min(o.buys, math.floor(budget / o.info.price))
        if lots > 0 then
            local cost = lots * o.info.price
            buy({ index = o.index, per = o.per, buys = lots })
            budget, totalCost = budget - cost, totalCost + cost
            bought[#bought + 1] = { name = o.info.name or FP.Items.Name(o.id),
                qty = lots * o.per, cost = cost, id = o.id, key = o.row.key }
            for _, key in ipairs(entry.keys) do justBought[key] = true end
        end
    end
    if #bought > 0 then
        local parts = {}
        for _, b in ipairs(bought) do
            parts[#parts + 1] = string.format("%d %s", b.qty, b.name)
        end
        FP:Print(string.format("Auto-buy requested %s (estimated %s).", table.concat(parts, ", "), FP.Money(totalCost)))
    end
    if #skipped > 0 then
        FP:Print("|cffffa94dSkipped auto-buy:|r " .. table.concat(skipped, "; ") .. ".")
    end
    return bought, skipped
end

---------------------------------------------------------------------------
-- Panel
---------------------------------------------------------------------------
local function build()
    local T = FP.Theme
    panel = CreateFrame("Frame", "EZGGMerchantPanel", UIParent)
    panel:SetSize(378, 60)
    panel:SetFrameStrata("HIGH")
    T.Backdrop(panel, T.C.BG, T.C.BORDER_MED, T.C.ACCENT)

    panel.title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    panel.title:SetPoint("TOPLEFT", 10, -8)
    panel.title:SetText("|cff33f29eEZGG|r  |cff8a909erestock|r")

    rows = {}
end

-- One restock line. Rows are made as needed, so every offer gets one.
local function makeRow(i)
    local T = FP.Theme
    local r = CreateFrame("Frame", nil, panel)
    r:SetSize(358, 24)
    r:SetPoint("TOPLEFT", 10, -28 - (i - 1) * 26)
    r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.text:SetPoint("LEFT")
    r.text:SetWidth(236)
    r.text:SetJustifyH("LEFT")
    r.text:SetWordWrap(false)
    -- Choose which of this vendor's items to buy for this category.
    r.choose = T.Button(r, 22, 20, "v", { small = true })
    r.choose:SetPoint("LEFT", 240, 0)
    r.choose:SetScript("OnClick", function(self)
        local o = r.button.offer
        if not o then return end
        local choices = {}
        for _, s in ipairs(o.choices or {}) do
            choices[#choices + 1] = { id = s.id, name = s.info.name, level = s.rank }
        end
        table.sort(choices, function(a, b)
            if a.level ~= b.level then return a.level > b.level end
            return (a.name or "") < (b.name or "")
        end)
        FP.UI.PickList(self, FP.UI.BuyEntries(choices, o.row.key), function(value)
            o.row.cfg.prefer = value or nil
            M.Update()
            FP.UI.Update()
        end)
    end)
    r.choose:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Choose what to buy")
        GameTooltip:AddLine("Your pick is remembered for every vendor. Change it any time in /ezgg.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    r.choose:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.button = T.Button(r, 88, 20, "", { small = true, primary = true })
    r.button:SetPoint("RIGHT")
    r.button:SetScript("OnEnter", function(self)
        local o = self.offer
        if o then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetMerchantItem(o.index)
            GameTooltip:AddLine(" ")
            if o.goal then
                GameTooltip:AddLine(string.format("For your craft goals: %d of %d covered by bags + bank", o.row.count, o.row.target), 0.2, 1, 0.6, true)
            elseif o.belowBest then
                local cur = rankText(o.row.key, o.rank)
                local exp = rankText(o.row.key, o.expectedRank)
                GameTooltip:AddLine("WARNING: Lower tier than your level!", 1, 0.62, 0.22)
                GameTooltip:AddLine(string.format("This vendor only sells %s %s; you can use up to %s.", cur, o.row.label:lower(), exp), 1, 0.85, 0.55, true)
                if o.pickMissing then
                    GameTooltip:AddLine("Also doesn't sell your pick (" .. FP.Items.Name(o.row.cfg.prefer) .. ").", 1, 0.82, 0, true)
                end
                GameTooltip:AddLine("Click Buy anyway to purchase, or visit a higher-level vendor.", 0.78, 0.82, 0.88, true)
            elseif o.picked then
                if o.pickedBelowBest then
                    local cur = rankText(o.row.key, o.rank)
                    local exp = rankText(o.row.key, o.expectedRank)
                    GameTooltip:AddLine("Your pick (" .. cur .. " — you can now use up to " .. exp .. ")", 1, 0.82, 0.25, true)
                else
                    GameTooltip:AddLine("Your pick", 0.2, 1, 0.6)
                end
            elseif o.pickMissing then
                GameTooltip:AddLine("This vendor doesn't sell your pick (" .. FP.Items.Name(o.row.cfg.prefer) .. "), so this is the best one here you can use.", 1, 0.82, 0, true)
            elseif o.expectedRank then
                GameTooltip:AddLine("Highest tier for your level (" .. rankText(o.row.key, o.expectedRank) .. ")", 0.2, 1, 0.6)
            elseif o.row.key == "lure" then
                GameTooltip:AddLine(string.format("Best lure here for your Fishing skill (+%d)", o.rank or 0), 0.2, 1, 0.6)
            else
                GameTooltip:AddLine("Best for your level", 0.2, 1, 0.6)
            end
            GameTooltip:AddLine(string.format("Buys %d for %s", o.buys * o.per, FP.Money(o.cost)), 0.2, 1, 0.6)
            GameTooltip:Show()
        end
    end)
    r.button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.button:SetScript("OnClick", function(self)
        if self.offer then
            buy(self.offer)
            self:Disable()
        end
    end)
    rows[i] = r
    return r
end

function M.Update()
    if not open or not FP.db.triggers.vendor then
        if panel then panel:Hide() end
        return
    end
    local allOffers = M.Offers()
    local offers = {}
    for _, o in ipairs(allOffers) do
        local key = o.goal and ("goal:" .. o.id) or (o.row and o.row.key or o.id)
        if not justBought[key] then offers[#offers + 1] = o end
    end
    if #offers == 0 then
        if panel then panel:Hide() end
        return
    end
    if not panel then build() end
    local abOn = FP.db and FP.db.autoBuy and FP.db.autoBuy.enabled
    panel.title:SetText(abOn
        and "|cff33f29eEZGG|r  |cff8a909erestock|r  |cff33f29e[Auto-Buy ON]|r"
        or "|cff33f29eEZGG|r  |cff8a909erestock|r")
    panel:ClearAllPoints()
    if MerchantFrame and MerchantFrame:IsShown() then
        panel:SetPoint("TOPLEFT", MerchantFrame, "TOPRIGHT", 4, 0)
    else
        panel:SetPoint("CENTER", UIParent, "CENTER", 300, 0)
    end
    for i = #rows + 1, #offers do makeRow(i) end
    for i, r in ipairs(rows) do
        local o = offers[i]
        if o then
            local name = o.info.name or FP.Items.Name(o.id)
            local warn = o.belowBest or o.pickMissing
            if o.belowBest then
                local cur = rankText(o.row.key, o.rank)
                local exp = rankText(o.row.key, o.expectedRank)
                r.text:SetText(string.format("%s %d/%d: |cffffa94d%s|r |cffff6b35(%s < %s)|r",
                    o.row.label, o.row.count, o.row.target, name, cur, exp))
            elseif o.pickMissing then
                r.text:SetText(string.format("%s %d/%d: |cffffd240%s|r |cffc8a84b(not pick)|r",
                    o.row.label, o.row.count, o.row.target, name))
            else
                r.text:SetText(string.format("%s %d/%d: |cffffffff%s|r",
                    o.row.label, o.row.count, o.row.target, name))
            end
            r.choose:SetShown(FP.Items.PICKABLE[o.row.key] and true or false)
            local qty = o.buys * o.per
            r.button:SetText(warn and ("! Buy " .. qty) or ("Buy " .. qty))
            if r.button.SetWarning then r.button:SetWarning(warn) end
            r.button.offer = o
            r.button:Enable()
            r:Show()
        else
            r.button.offer = nil
            r:Hide()
        end
    end
    panel:SetHeight(32 + #offers * 26)
    panel:Show()
end

-- Closing a vendor while still short on things they don't sell: say who does.
local function afterVendor(v)
    if not (v and v.sells and FP.db.triggers.vendor) then return end
    local parts = {}
    for _, row in ipairs(FP.Restock.Shortages()) do
        if not v.sells[row.key] and FP.Items.PICKABLE[row.key] then
            local where = M.SellersText(row.key)
            parts[#parts + 1] = string.format("%s (%d/%d): %s", row.label, row.count, row.target,
                where and ("try " .. where) or "no seller known in this zone")
        end
    end
    if #parts > 0 then
        FP.Restock.Alert("vendor-missing", string.format("%s doesn't sell everything you're short on. %s.",
            v.name or "This vendor", table.concat(parts, "; ")), nil, false)
    end
end

local function onMerchantReady()
    if not open then return end
    local ab = FP.db and FP.db.autoBuy
    if ab and ab.enabled and not autoBoughtThisVisit then
        if shiftAtOpen or (IsShiftKeyDown and IsShiftKeyDown()) then
            autoBoughtThisVisit = true
            FP:Print("Auto-buy skipped (Shift held).")
        else
            FP.Items.missing = false
            local offers = M.Offers()
            if FP.Items.missing and not autoBuyRetried then
                autoBuyRetried = true
                FP:Schedule("merchant", 0.5, onMerchantReady)
                return
            end
            autoBoughtThisVisit = true
            local bought = M.AutoBuy(offers)
            if #bought > 0 then
                FP:Schedule("merchant-clear", 0.7, function()
                    justBought = {}
                    FP:Refresh()
                end)
            end
        end
    end
    M.Update()
end

FP:On("MERCHANT_SHOW", function()
    open = true
    shiftAtOpen = IsShiftKeyDown and IsShiftKeyDown()
    autoBoughtThisVisit = false
    autoBuyRetried = false
    justBought = {}
    current = { id = npcFromGUID(UnitGUID("npc")), name = UnitName("npc") }
    FP:Schedule("merchant", 0.3, onMerchantReady)
end)
FP:On("MERCHANT_UPDATE", function() if open then FP:Schedule("merchant", 0.3, M.Update) end end)
FP:On("MERCHANT_CLOSED", function()
    if not open then return end   -- MERCHANT_CLOSED can fire twice
    open = false
    autoBoughtThisVisit = false
    autoBuyRetried = false
    justBought = {}
    if panel then panel:Hide() end
    FP.UI.HidePickList()
    local v = current
    current = nil
    -- Let purchases land in the bags before judging what's still short.
    C_Timer.After(1, function() FP:Refresh(); afterVendor(v) end)
end)
