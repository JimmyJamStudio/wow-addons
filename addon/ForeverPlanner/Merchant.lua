-- Forever Planner: restock panel beside the vendor window, with "Buy" buttons
local _, FP = ...
local M = {}
FP.Merchant = M

local MAX_ROWS = 8
local panel, rows
local open = false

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

-- For each short category, the best thing this vendor sells for it and how
-- much to buy to reach the restock target.
function M.Offers()
    local short = FP.Restock.Shortages()
    if #short == 0 then return {} end
    local wanted = FP.Items.WantedAmmo()
    local best = {}
    for index = 1, (GetMerchantNumItems and GetMerchantNumItems() or 0) do
        local id, info = itemID(index), itemInfo(index)
        if id and info and (info.price or 0) > 0 and not info.hasExtendedCost
            and info.isUsable ~= false and info.isPurchasable ~= false then
            local cats, c = FP.Items.CategoriesOf(id, wanted)
            for _, row in ipairs(short) do
                if cats[row.key] then
                    -- Prefer the highest-level item you can use; cheaper on ties.
                    local rank = c and (row.key == "petfood" and c.itemLevel or c.minLevel) or 0
                    local cur = best[row.key]
                    if not cur or rank > cur.rank or (rank == cur.rank and info.price < cur.info.price) then
                        best[row.key] = { row = row, index = index, id = id, info = info, rank = rank }
                    end
                end
            end
        end
    end

    local offers = {}
    for _, row in ipairs(short) do
        local o = best[row.key]
        if o then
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

---------------------------------------------------------------------------
-- Panel
---------------------------------------------------------------------------
local function build()
    panel = CreateFrame("Frame", "ForeverPlannerMerchantPanel", UIParent)
    panel:SetSize(300, 60)
    panel:SetFrameStrata("HIGH")
    local bg = panel:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.05, 0.05, 0.08, 0.92)
    local edge = panel:CreateTexture(nil, "BORDER")
    edge:SetPoint("TOPLEFT"); edge:SetPoint("TOPRIGHT"); edge:SetHeight(2)
    edge:SetColorTexture(0.2, 1, 0.6, 0.8)

    panel.title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    panel.title:SetPoint("TOPLEFT", 10, -8)
    panel.title:SetText("Forever Planner: restock")

    rows = {}
    for i = 1, MAX_ROWS do
        local r = CreateFrame("Frame", nil, panel)
        r:SetSize(280, 24)
        r:SetPoint("TOPLEFT", 10, -26 - (i - 1) * 26)
        r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.text:SetPoint("LEFT")
        r.text:SetWidth(190)
        r.text:SetJustifyH("LEFT")
        r.button = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
        r.button:SetSize(86, 22)
        r.button:SetPoint("RIGHT")
        r.button:SetScript("OnEnter", function(self)
            if self.offer then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetMerchantItem(self.offer.index)
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine(string.format("Buys %d for %s", self.offer.buys * self.offer.per, FP.Money(self.offer.cost)), 0.2, 1, 0.6)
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
    end
end

function M.Update()
    if not open or not FP.db.triggers.vendor then
        if panel then panel:Hide() end
        return
    end
    local offers = M.Offers()
    if #offers == 0 then
        if panel then panel:Hide() end
        return
    end
    if not panel then build() end
    panel:ClearAllPoints()
    if MerchantFrame and MerchantFrame:IsShown() then
        panel:SetPoint("TOPLEFT", MerchantFrame, "TOPRIGHT", 4, 0)
    else
        panel:SetPoint("CENTER", UIParent, "CENTER", 300, 0)
    end
    for i, r in ipairs(rows) do
        local o = offers[i]
        if o then
            r.text:SetText(string.format("%s %d/%d: |cffffffff%s|r", o.row.label, o.row.count, o.row.target, o.info.name or FP.Items.Name(o.id)))
            r.button:SetText("Buy " .. (o.buys * o.per))
            r.button.offer = o
            r.button:Enable()
            r:Show()
        else
            r.button.offer = nil
            r:Hide()
        end
    end
    panel:SetHeight(32 + math.min(#offers, MAX_ROWS) * 26)
    panel:Show()
end

FP:On("MERCHANT_SHOW", function()
    open = true
    FP:Schedule("merchant", 0.3, M.Update)
end)
FP:On("MERCHANT_UPDATE", function() if open then FP:Schedule("merchant", 0.3, M.Update) end end)
FP:On("MERCHANT_CLOSED", function()
    open = false
    if panel then panel:Hide() end
end)
