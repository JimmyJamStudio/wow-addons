-- EZGG: Market Analytics & Stock Chart Window (/ezgg market, /ezgg ah)
-- Docked onto Blizzard's Auction House when open AND accessible anywhere for
-- inspecting price/volume history charts, Hot Deals (Buy Low), Sell High bag
-- alerts, and Crafting Queue material trends.
local _, FP = ...
local UI = {}
FP.MarketUI = UI

local WIN_W, WIN_H = 926, 586
local SIDE_W = 276
local RIGHT_X = SIDE_W + 22
local RIGHT_W = WIN_W - RIGHT_X - 14 -- 614px

local QUALITY_HEX = {
    [0] = "|cff9d9d9d",
    [1] = "|cffffffff",
    [2] = "|cff1eff00",
    [3] = "|cff0070dd",
    [4] = "|cffa335ee",
    [5] = "|cffff8000",
}

local win, ahDock, shopDrawer
local activeTab = "movers"
local farmDirection, farmSort = "up", "top"
local sourceItem, sourceText
local userPickedTab = false
local dropsShown = 10
local risesShown = 10
local activeRange = 14      -- 0 (48 hours, hourly) | 7 | 14 | 30 | 45 days
local selectedID = nil
local linkedID -- Explicit item from Crafting, until the user changes the list.
local activeShopKey = nil
local searchQuery = ""
local sideRows = {}
local shopRows = {}
local chartPool = { bars = {}, dots = {}, lines = {}, hits = {}, grid = {} }

local function M() return FP.Market end

local function dayLabel(dayNum)
    if not dayNum then return "" end
    local ts = dayNum * 86400
    local dateFn = date or (_G.os and _G.os.date)
    if dateFn then
        local ok, s = pcall(dateFn, "%b %d", ts)
        if ok and s then return s end
    end
    return "D" .. tostring(dayNum)
end

local function hourLabel(ts)
    local dateFn = date or (_G.os and _G.os.date)
    if dateFn and ts then
        local ok, s = pcall(dateFn, "%a %H:%M", ts)
        if ok and s then return s end
    end
    return ""
end

-- Chart points: { p = price plotted, lo, med, hi, v, label, last }. Days plot the day's
-- lowest price, except today, which plots the latest scan. The 48H view plots one point
-- per hour you scanned in.
local function chartPoints(analysis)
    local pts = {}
    local now = (time and time()) or 0
    if activeRange == 0 then
        for _, h in ipairs(analysis.hours or {}) do
            if h.t and h.t >= now - 2 * 86400 then
                pts[#pts + 1] = { p = h.lo or h.med, lo = h.lo, med = h.med, hi = h.hi, v = h.v,
                                  label = hourLabel(h.t) }
            end
        end
        return pts
    end
    local full = analysis.hist or {}
    local nFull = #full
    if nFull == 0 then return pts end
    local today = math.floor(now / 86400)
    local latestDay = full[nFull].d or 0
    for i = 1, nFull do
        local c = full[i]
        if activeRange >= 45 or (latestDay - (c.d or latestDay)) <= activeRange then
            local isToday = c.d == today and c.last
            pts[#pts + 1] = { p = (isToday and c.last) or c.lo or c.med, lo = c.lo, med = c.med, hi = c.hi,
                              v = c.v, label = dayLabel(c.d), last = isToday and c.last or nil }
        end
    end
    if #pts == 0 then
        local c = full[nFull]
        pts[1] = { p = c.lo or c.med, lo = c.lo, med = c.med, hi = c.hi, v = c.v, label = dayLabel(c.d) }
    end
    return pts
end

---------------------------------------------------------------------------
-- Stock Chart Renderer (Price Line + Average Reference + Volume Histogram)
---------------------------------------------------------------------------
local function clearChartPool()
    for _, t in ipairs(chartPool.bars)  do t:Hide() end
    for _, t in ipairs(chartPool.dots)  do t:Hide() end
    for _, t in ipairs(chartPool.lines) do t:Hide() end
    for _, t in ipairs(chartPool.hits)  do t:Hide() end
end

local function ensurePoolTex(pool, i, parent, layer)
    if pool[i] then return pool[i] end
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    pool[i] = t
    return t
end

local function ensureHitCol(i, parent)
    if chartPool.hits[i] then return chartPool.hits[i] end
    local b = CreateFrame("Button", nil, parent)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(0.20, 0.95, 0.62, 0.08)
    chartPool.hits[i] = b
    return b
end

local function renderChart(canvas, analysis, farmDetail)
    clearChartPool()
    local pts = (canvas and analysis and analysis.hist and #analysis.hist > 0) and chartPoints(analysis) or {}
    if canvas and canvas.emptyFs and canvas.emptyFs.defaultText then
        canvas.emptyFs:SetText(canvas.emptyFs.defaultText)
    end
    if #pts == 0 then
        if canvas and canvas.emptyFs then
            if analysis and activeRange == 0 then
                canvas.emptyFs:SetText("|cff8a909eNo scans of this item in the last 48 hours.\nScan the AH a few times a day to see hour-by-hour prices.|r")
            end
            canvas.emptyFs:Show()
        end
        if canvas and canvas.avgLine then canvas.avgLine:Hide() end
        if canvas and canvas.avgLbl  then canvas.avgLbl:Hide() end
        return
    end
    if canvas.emptyFs then canvas.emptyFs:Hide() end

    local n = #pts
    local plotL, plotR = 12, 68  -- leave 68px on right for gold/silver Y-axis labels
    local plotT, plotB = 12, 20  -- leave 20px at bottom for date labels
    local cw = (canvas:GetWidth() or 588) - plotL - plotR
    local ch = (canvas:GetHeight() or 212) - plotT - plotB
    local priceH = math.floor(ch * 0.68)
    local volH   = math.floor(ch * 0.26)
    local volBaseY = plotB
    local priceBaseY = plotB + volH + 8

    -- Min/Max price and Max volume across sliced range
    local minP, maxP, maxV = math.huge, 0, 1
    for _, c in ipairs(pts) do
        local p = c.p or 1
        if p < minP then minP = p end
        if p > maxP then maxP = p end
        if (c.v or 0) > maxV then maxV = c.v or 0 end
    end
    local showBaseline = not farmDetail or M().MaterialMove(analysis) ~= nil
    if showBaseline and analysis.baseline and analysis.baseline > 0 then
        minP = math.min(minP, analysis.baseline)
        maxP = math.max(maxP, analysis.baseline)
    end
    if maxP <= minP then
        minP = math.max(1, math.floor(minP * 0.85))
        maxP = math.ceil(maxP * 1.15) + 1
    else
        local pad = (maxP - minP) * 0.14
        minP = math.max(1, minP - pad)
        maxP = maxP + pad
    end
    local spanP = math.max(maxP - minP, 1)

    -- Update Y-axis price labels (High / Mid / Low)
    local Mk = M()
    if canvas.yHigh then canvas.yHigh:SetText(Mk.FormatGold(maxP, true)) end
    if canvas.yMid  then canvas.yMid:SetText(Mk.FormatGold((maxP + minP) * 0.5, true)) end
    if canvas.yLow  then canvas.yLow:SetText(Mk.FormatGold(minP, true)) end

    -- Farm uses the same reference as its direction filter and usual price tile.
    local avgY = priceBaseY + ((analysis.baseline - minP) / spanP) * priceH
    if canvas.avgLine then
        canvas.avgLine:ClearAllPoints()
        canvas.avgLine:SetPoint("BOTTOMLEFT", canvas, "BOTTOMLEFT", plotL, avgY)
        canvas.avgLine:SetPoint("BOTTOMRIGHT", canvas, "BOTTOMRIGHT", -plotR, avgY)
        canvas.avgLine:SetShown(showBaseline)
    end
    if canvas.avgLbl then
        canvas.avgLbl:ClearAllPoints()
        canvas.avgLbl:SetPoint("BOTTOMLEFT", canvas, "BOTTOMLEFT", plotL + 4, avgY + 2)
        local label = farmDetail and "Usual " or "Avg "
        canvas.avgLbl:SetText("|cffffd240" .. label .. Mk.FormatGold(analysis.baseline, not farmDetail) .. "|r")
        canvas.avgLbl:SetShown(showBaseline)
    end

    -- Determine line color (emerald when Buy/Up, coral when Dip/Sell spike)
    local lr, lg, lb = 0.20, 0.95, 0.62
    if analysis.signal == "SELL" then
        lr, lg, lb = 1.00, 0.78, 0.25
    elseif analysis.trend == "DOWN" and analysis.signal ~= "BUY" then
        lr, lg, lb = 0.98, 0.45, 0.35
    end

    -- Compute (x, y) pixel centers for each candle
    local coords = {}
    local colW = cw / math.max(n, 1)
    local barW = math.max(4, math.min(22, math.floor(colW * 0.56)))

    for i, c in ipairs(pts) do
        local cx = plotL + (i - 0.5) * colW
        local p = c.p or minP
        local cy = priceBaseY + ((p - minP) / spanP) * priceH
        coords[i] = { x = cx, y = cy, c = c }

        -- 1. Supply Volume Histogram Bar along bottom
        local vh = math.max(2, math.floor(((c.v or 0) / maxV) * volH))
        local vb = ensurePoolTex(chartPool.bars, i, canvas, "ARTWORK")
        vb:ClearAllPoints()
        vb:SetSize(barW, vh)
        vb:SetPoint("BOTTOM", canvas, "BOTTOMLEFT", cx, volBaseY)
        vb:SetColorTexture(0.24, 0.54, 0.78, 0.42)
        vb:Show()

        -- 2. Subtle vertical stem / dot for price point
        local dot = ensurePoolTex(chartPool.dots, i, canvas, "OVERLAY")
        dot:ClearAllPoints()
        local isLatest = (i == n)
        local dSz = isLatest and 7 or 5
        dot:SetSize(dSz, dSz)
        dot:SetPoint("CENTER", canvas, "BOTTOMLEFT", cx, cy)
        if isLatest then
            dot:SetColorTexture(1, 1, 1, 1)
        else
            dot:SetColorTexture(lr, lg, lb, 0.95)
        end
        dot:Show()

        -- 3. Interactive hover column with full daily candle tooltip
        local hit = ensureHitCol(i, canvas)
        hit:ClearAllPoints()
        hit:SetSize(math.max(8, colW), ch)
        hit:SetPoint("BOTTOMLEFT", canvas, "BOTTOMLEFT", plotL + (i - 1) * colW, plotB)
        local cRef = c
        local itemTitle = analysis.name
        hit:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(itemTitle .. " — " .. cRef.label, 0.2, 0.95, 0.62)
            if cRef.last then
                GameTooltip:AddDoubleLine("Latest scan:", Mk.FormatGold(cRef.last), 0.80, 0.85, 0.92, 1, 1, 1)
                GameTooltip:AddDoubleLine("Lowest today:", Mk.FormatGold(cRef.lo), 0.80, 0.85, 0.92, 1, 1, 1)
            else
                GameTooltip:AddDoubleLine("Min Buyout:", Mk.FormatGold(cRef.lo), 0.80, 0.85, 0.92, 1, 1, 1)
            end
            if cRef.med then
                GameTooltip:AddDoubleLine("Median:", Mk.FormatGold(cRef.med), 0.80, 0.85, 0.92, 1, 1, 1)
            end
            if cRef.hi and cRef.hi ~= cRef.lo then
                GameTooltip:AddDoubleLine("High:", Mk.FormatGold(cRef.hi), 0.80, 0.85, 0.92, 1, 1, 1)
            end
            GameTooltip:AddDoubleLine("Listed Volume:", tostring(cRef.v or 0) .. " units", 0.55, 0.78, 0.96, 1, 1, 1)
            GameTooltip:Show()
        end)
        hit:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        hit:Show()
    end

    -- 4. Connecting line segments between consecutive days
    local lineIdx = 0
    for i = 1, n - 1 do
        local a, b = coords[i], coords[i + 1]
        if canvas.CreateLine then
            lineIdx = lineIdx + 1
            local ln = chartPool.lines[lineIdx]
            if not ln then
                ln = canvas:CreateLine(nil, "OVERLAY")
                chartPool.lines[lineIdx] = ln
            end
            ln:SetThickness(2)
            ln:SetColorTexture(lr, lg, lb, 0.92)
            ln:SetStartPoint("BOTTOMLEFT", canvas, a.x, a.y)
            ln:SetEndPoint("BOTTOMLEFT", canvas, b.x, b.y)
            ln:Show()
        else
            -- Fallback stepped connector (also renders crisply in offline simulator!)
            local dx, dy = b.x - a.x, b.y - a.y
            local steps = math.max(3, math.min(10, math.ceil(math.abs(dx) / 5)))
            for s = 0, steps - 1 do
                lineIdx = lineIdx + 1
                local seg = ensurePoolTex(chartPool.lines, lineIdx, canvas, "OVERLAY")
                local t = (s + 0.5) / steps
                seg:ClearAllPoints()
                seg:SetSize(math.max(3, math.ceil(dx / steps) + 1), 2)
                seg:SetPoint("CENTER", canvas, "BOTTOMLEFT", a.x + dx * t, a.y + dy * t)
                seg:SetColorTexture(lr, lg, lb, 0.88)
                seg:Show()
            end
        end
    end

    -- X-axis date labels (start, middle, latest)
    if canvas.xStart then canvas.xStart:SetText(pts[1].label) end
    if canvas.xMid   then canvas.xMid:SetText(n >= 3 and pts[math.ceil(n / 2)].label or "") end
    if canvas.xEnd   then canvas.xEnd:SetText(n >= 2 and pts[n].label or "") end
end

---------------------------------------------------------------------------
-- Window Construction (/ezgg market)
---------------------------------------------------------------------------
-- Browse data is grouped by item ID. Let the client render the base item's
-- stats, requirements and effects on demand, including after a cache miss.
local hovered
local function showItem(frame)
    local id = frame.marketItem
    if not (GameTooltip and id and id > 0) then return end
    hovered = frame
    GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
    if GameTooltip.SetItemByID then
        GameTooltip:SetItemByID(id)
    else
        GameTooltip:SetHyperlink("item:" .. id)
    end
    GameTooltip:Show()
end

local function leaveItem(frame)
    if hovered == frame then
        hovered = nil
        if GameTooltip and GameTooltip:IsOwned(frame) then GameTooltip:Hide() end
    end
end

local function itemHover(frame)
    frame:SetScript("OnEnter", showItem)
    frame:SetScript("OnLeave", leaveItem)
    frame:HookScript("OnHide", leaveItem)
end

local function bindItem(frame, id)
    if frame.marketItem == id then return end
    frame.marketItem = id
    if hovered == frame then
        if id then showItem(frame) else leaveItem(frame) end
    end
end

local function itemDetails(id)
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local parts = {}
    if get and id then
        local name, _, _, level, required, kind, sub, _, slot = get(id)
        if name then
            parts[1] = (sub and sub ~= "" and sub) or kind
            if slot and slot ~= "" and level and level > 0 then parts[#parts + 1] = "Item level " .. level end
            if required and required > 0 then parts[#parts + 1] = "Requires level " .. required end
        end
    end
    parts[#parts + 1] = "|cff8a909eHover for stats|r"
    win.hdr.details:SetText(table.concat(parts, " · "))
end

FP:On("GET_ITEM_INFO_RECEIVED", function(_, id, ok)
    if ok and win and win:IsShown() and win.hdr and id == win.hdr.marketItem then itemDetails(id) end
    if ok and hovered and hovered.marketItem == id and GameTooltip:IsOwned(hovered) then showItem(hovered) end
end)

local function ensureSideRow(i)
    if sideRows[i] then return sideRows[i] end
    local b = CreateFrame("Button", nil, win.sideBody)
    itemHover(b)
    b:SetSize(SIDE_W - 28, 38)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.hl = b:CreateTexture(nil, "HIGHLIGHT")
    b.hl:SetAllPoints()
    b.hl:SetColorTexture(1, 1, 1, 0.06)
    b.bar = b:CreateTexture(nil, "OVERLAY")
    b.bar:SetPoint("TOPLEFT", 0, -2)
    b.bar:SetPoint("BOTTOMLEFT", 0, 2)
    b.bar:SetWidth(2)
    b.bar:SetColorTexture(0.20, 0.95, 0.62, 1)

    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(24, 24)
    b.icon:SetPoint("LEFT", 6, 0)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    b.title = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.title:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 6, -1)
    b.title:SetWidth(142)
    b.title:SetJustifyH("LEFT")
    b.title:SetWordWrap(false)

    b.sub = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    b.sub:SetPoint("TOPLEFT", b.title, "BOTTOMLEFT", 0, -2)
    b.sub:SetWidth(142)
    b.sub:SetJustifyH("LEFT")
    b.sub:SetWordWrap(false)

    b.price = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.price:SetPoint("TOPRIGHT", -6, -5)
    b.price:SetWidth(76)
    b.price:SetJustifyH("RIGHT")
    b.price:SetWordWrap(false)

    b.badge = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    b.badge:SetPoint("BOTTOMRIGHT", -6, 5)
    b.badge:SetWidth(76)
    b.badge:SetJustifyH("RIGHT")
    b.badge:SetWordWrap(false)

    sideRows[i] = b
    return b
end

local function farmColor(move)
    if not move or move == 0 then return "|cff9aa4b4" end
    return move > 0 and "|cffffdc70" or "|cff5ce6a8"
end

local function makeKPITile(parent, x, w, label)
    local T = FP.Theme
    local tile = CreateFrame("Frame", nil, parent)
    tile:SetSize(w, 46)
    tile:SetPoint("TOPLEFT", x, 0)
    T.Backdrop(tile, { 0.06, 0.08, 0.12, 0.84 }, T.C.BORDER, nil, { noShadow = true })
    tile.lbl = tile:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    tile.lbl:SetPoint("TOPLEFT", 8, -6)
    tile.lbl:SetWidth(w - 14)
    tile.lbl:SetJustifyH("LEFT")
    tile.lbl:SetWordWrap(false)
    tile.lbl:SetText(label)
    tile.val = tile:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    tile.val:SetPoint("BOTTOMLEFT", 8, 7)
    tile.val:SetWidth(w - 14)
    tile.val:SetJustifyH("LEFT")
    tile.val:SetWordWrap(false)
    return tile
end

local thresholds = {
    { "units", "Supply", "", { 2, 5, 10, 20, 50, 100 }, "Minimum units listed across all prices. A stack can come from one seller." },
    { "days", "History", "d", { 2, 3, 5, 7, 14, 30 }, "Minimum number of days with a price observation." },
    { "minMove", "Min move", "%", { 10, 15, 20, 30, 50, 75 }, "Minimum rise or drop against the usual price." },
    { "maxMove", "Max move", "%", { 25, 50, 75, 100, 150, 200, 500 }, "Exclude extreme changes in either direction." },
}

local function buildFilters(T, sideBox)
    local controls = {}
    win.filters = controls
    local panel = CreateFrame("Frame", nil, win)
    panel:SetPoint("TOPLEFT", 12, -122)
    panel:SetSize(SIDE_W, 100)
    panel:Hide()
    local function apply(f)
        local _, root = M().DB()
        linkedID = nil
        root.filters = next(f) and f or nil
        dropsShown, risesShown, userPickedTab = 10, 10, true
        win.sideScroll:SetVerticalScroll(0)
        UI.Update()
    end
    local function button(parent, key, label, x, y, width, tip, click)
        local b = T.Button(parent, width, 22, label, { small = true })
        controls[key] = b
        b:SetPoint("TOPLEFT", x, y)
        b:SetScript("OnClick", function(_, mouse)
            local _, root = M().DB()
            click(root.filters or {}, mouse)
        end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(tip, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        return b
    end
    button(win, "any", "Any", 12, -96, 54, "Show all signals in this tab.", function(f) f.signal = nil; apply(f) end)
    button(win, "BUY", "Buy", 70, -96, 54, "Only items with a BUY signal.", function(f) f.signal = "BUY"; apply(f) end)
    button(win, "SELL", "Sell", 128, -96, 54, "Only SELL signals. Use Bags to limit results to items you own.", function(f) f.signal = "SELL"; apply(f) end)
    local directions = {
        {"up", "Rises", "Rises", "Only materials above their usual price over the last 14 days."},
        {"down", "Drops", "Drops", "Only materials below their usual price over the last 14 days."},
        {"all", "All mats", "All materials", "Includes flat prices, old quotes and materials without recent history."},
    }
    local orders = {
        {"top", "Top moves", "Top moves", "Rank by percent change, with thin supply and possible spikes lower down."},
        {"change", "By change", "Biggest % change"},
        {"price", "High price", "Unit price, high to low"},
        {"cheap", "Low price", "Unit price, low to high"},
        {"value", "Net 20", "Net for 20, high to low", "List estimated proceeds from selling 20 units after the AH cut."},
        {"supply", "Most listed", "Most units listed"},
        {"scarce", "Fewest listed", "Fewest units listed"},
        {"name", "Name A-Z", "Name A-Z"},
    }
    local function farmMenu(key, title, x, width, choices, current, set)
        local b = button(win, key, "", x, -96, width, title, function()
            local entries = {{header = title}}
            for _, choice in ipairs(choices) do
                local label = choice[3]
                if choice[1] == current() then label = "|cff33f29e" .. label .. "|r" end
                entries[#entries+1] = {text = label, value = choice[1], tip = choice[4]}
            end
            GameTooltip:Hide()
            FP.UI.PickList(controls[key], entries, function(value)
                set(value)
                selectedID, linkedID = nil, nil
                win.sideScroll:SetVerticalScroll(0)
                UI.Update()
            end)
        end)
        local text = b:GetFontString()
        text:ClearAllPoints()
        text:SetPoint("LEFT", 4, 0)
        text:SetPoint("RIGHT", -15, 0)
        local arrow = T.Chevron(b, 11)
        arrow:SetPoint("RIGHT", -4, 0)
        b:SetScript("OnHide", function()
            local menu = _G.EZGGPickList
            if menu and menu.anchor == b then FP.UI.HidePickList() end
        end)
        return function(show)
            b:SetShown(show)
            if show then
                for _, choice in ipairs(choices) do
                    if choice[1] == current() then b:SetText(choice[2]); break end
                end
            end
        end
    end
    local showDirection = farmMenu("direction", "Price vs usual", 12, 78, directions,
        function() return farmDirection end, function(v) farmDirection = v end)
    local showOrder = farmMenu("order", "Sort materials", 94, 104, orders,
        function() return farmSort end, function(v) farmSort = v end)
    button(win, "toggle", "Filters", 186, -96, 102, "Adjust supply, history and price changes across all tabs.", function()
        panel:SetShown(not panel:IsShown())
        sideBox:ClearAllPoints()
        sideBox:SetPoint("TOPLEFT", 12, panel:IsShown() and -226 or -122)
        sideBox:SetPoint("BOTTOMLEFT", 12, 12)
        UI.Update()
    end)
    for i, def in ipairs(thresholds) do
        local key, choices = def[1], def[4]
        local b = button(panel, key, "", (i-1)%2 * 140, -math.floor((i-1)/2)*26, 136,
            def[5] .. "\nLeft-click to advance, right-click to go back.", function(f, mouse)
                local index = 0
                for j, v in ipairs(choices) do if f[key] == v then index = j end end
                f[key] = choices[(index + (mouse == "RightButton" and -1 or 1)) % (#choices + 1)]
                if f.minMove and f.maxMove and f.minMove > f.maxMove then
                    f[key == "minMove" and "maxMove" or "minMove"] = nil
                end
                apply(f)
            end)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end
    button(panel, "hideSpikes", "Hide spikes", 0, -52, 136, "Exclude one-scan price spikes.", function(f)
        f.hideSpikes = not f.hideSpikes or nil; apply(f)
    end)
    button(panel, "fresh", "Fresh only", 140, -52, 136, "Hide items marked Old price.", function(f)
        f.fresh = not f.fresh or nil; apply(f)
    end)
    button(panel, "steady", "Steady prices", 0, -78, 136, "Require 5 units and 3 days of history. Hide stale prices, spikes and moves over 100%.", function(f)
        apply({signal = f.signal, units = 5, days = 3, maxMove = 100, hideSpikes = true, fresh = true})
    end)
    button(panel, "reset", "Reset filters", 140, -78, 136, "Clear all filters. Keep the search text.", function() apply({}) end)
    win.updateFilters = function(f)
        f = f or {}
        local farm = activeTab == "farm"
        controls.any:SetShown(not farm)
        controls.BUY:SetShown(not farm)
        controls.SELL:SetShown(not farm)
        showDirection(farm)
        showOrder(farm)
        controls.toggle:ClearAllPoints()
        controls.toggle:SetPoint("TOPLEFT", farm and 202 or 186, -96)
        controls.toggle:SetWidth(farm and 86 or 102)
        controls.any:SetActive(not f.signal)
        controls.BUY:SetActive(f.signal == "BUY")
        controls.SELL:SetActive(f.signal == "SELL")
        local count = 0
        for key in pairs(f) do if key ~= "signal" then count = count + 1 end end
        controls.toggle:SetText((panel:IsShown() and "Close" or "Filters") .. (count > 0 and (" (" .. count .. ")") or ""))
        controls.toggle:SetActive(count > 0 or panel:IsShown())
        for _, def in ipairs(thresholds) do
            local b, value = controls[def[1]], f[def[1]]
            b:SetText(def[2] .. "  " .. (value and (value .. def[3] .. (def[1] == "maxMove" and "" or "+")) or "Any"))
            b:SetActive(value ~= nil)
        end
        controls.hideSpikes:SetActive(f.hideSpikes or false)
        controls.fresh:SetActive(f.fresh or false)
    end
end

local function buildWindow()
    if win then return win end
    local T = FP.Theme
    win = T.Window("EZGGMarketFrame", WIN_W, WIN_H, "Market Analytics")
    if T.AttachHub then T.AttachHub(win, "market") end

    -- Header action buttons
    win.tipBtn = T.Button(win.header, 108, 22, "Tooltips: ON", { small = true })
    win.tipBtn:SetPoint("RIGHT", win.close, "LEFT", -10, 0)
    win.tipBtn:SetScript("OnClick", function()
        local _, root = M().DB()
        root.tooltips = not (root.tooltips ~= false)
        UI.Update()
    end)

    win.tipBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Item tooltips", 0.2, 0.95, 0.62)
        GameTooltip:AddLine("Show AH prices and average disenchant proceeds on gear. Hold Shift while hovering over gear to compare materials, vendor value and AH proceeds.", 0.85, 0.88, 0.94, true)
        GameTooltip:AddLine("Type /ezgg de to check or change an item's disenchant rule.", 0.85, 0.88, 0.94, true)
        GameTooltip:Show()
    end)
    win.tipBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    win.scanBtn = T.Button(win.header, 118, 22, "Scan AH", { small = true, primary = true })
    win.scanBtn:SetPoint("RIGHT", win.tipBtn, "LEFT", -6, 0)
    win.scanBtn:SetScript("OnClick", function()
        M().StartFullScan()
    end)
    win.scanBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Fast Full Auction House Scan", 0.2, 0.95, 0.62)
        GameTooltip:AddLine("Talk to any Auctioneer and click to snapshot every listed item in ~2 seconds. Passive browse capture also updates prices whenever you search the AH normally!", 0.85, 0.88, 0.94, true)
        GameTooltip:Show()
    end)
    win.scanBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    win.profitBtn = T.Button(win.header, 100, 22, "Craft profits", { small = true })
    win.profitBtn:SetPoint("RIGHT", win.scanBtn, "LEFT", -6, 0)
    win.profitBtn:SetScript("OnClick", function()
        if FP.CraftUI and FP.CraftUI.ShowProfit then FP.CraftUI.ShowProfit() end
    end)
    win.profitBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Craft profits", 1, 1, 1)
        T.AddTipBody(GameTooltip, "What each recipe you know earns at these prices: sale price after the AH cut, minus the materials.\nClick: jump to Crafting -> Profit for your professions")
        GameTooltip:Show()
    end)
    win.profitBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    win.goldBtn = T.Button(win.header, 60, 22, "Gold", { small = true })
    win.goldBtn:SetPoint("RIGHT", win.profitBtn, "LEFT", -6, 0)
    win.goldBtn:SetScript("OnClick", function()
        local Lg = FP.Ledger
        if not Lg then return end
        if Lg.IsPanelShown() then Lg.HidePanel() else Lg.ShowPanel(win) end
        UI.Update()
    end)
    win.goldBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Gold ledger", 1, 1, 1)
        T.AddTipBody(GameTooltip, "Money in and out by where it came from (AH sales, vendors, loot, quests, repairs...), today, yesterday, 7 or 30 days, for this character or all of them.\nClick: show or hide the gold ledger")
        GameTooltip:Show()
    end)
    win.goldBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    win.statusText = win.header:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    -- Between the title and the buttons: it gives way (cut short) rather than run into the title.
    win.statusText:SetPoint("RIGHT", win.goldBtn, "LEFT", -10, 0)
    if win.title then
        win.statusText:SetPoint("LEFT", win.title, "RIGHT", 12, 0)
    else
        win.statusText:SetWidth(170)
    end
    win.statusText:SetJustifyH("RIGHT")
    win.statusText:SetWordWrap(false)

    -- Left Sidebar: Search box + Radar Tabs + Scrollable Item List
    win.search = T.Input(win, SIDE_W - 98, 22, { placeholder = "Search items..." })
    win.search:SetPoint("TOPLEFT", 12, -44)

    -- Which Auction House to show: your faction's or the neutral one (Booty Bay,
    -- Gadgetzan, Everlook). Locked to the open AH while you're at one.
    win.houseBtn = T.Button(win, 94, 22, "Horde AH", { small = true })
    win.houseBtn:SetPoint("LEFT", win.search, "RIGHT", 4, 0)
    win.houseBtn:SetScript("OnClick", function()
        local Mk = M()
        if Mk.IsHouseLocked() then
            FP:Print("You're at the " .. Mk.HouseName() .. ": EZGG shows its prices while it's open.")
            return
        end
        Mk.SetViewNeutral(not Mk.IsNeutral())
        linkedID = nil
        UI.Update()
        if FP.CraftUI and FP.CraftUI.Update then FP.CraftUI.Update() end
    end)
    win.houseBtn:SetScript("OnEnter", function(self)
        local Mk = M()
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Showing the " .. Mk.HouseName(), 1, 1, 1)
        T.AddTipBody(GameTooltip, "Booty Bay, Gadgetzan and Everlook share one neutral Auction House with its own prices and a 15% cut (5% at your faction's). EZGG keeps their prices apart and scans whichever one you're standing at.\n" ..
            (Mk.IsHouseLocked() and "Locked to the AH you have open." or "Click: switch to the " .. Mk.HouseName(Mk.OtherHouse())))
        GameTooltip:Show()
    end)
    win.houseBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- HookScript, not SetScript: SetScript would drop T.Input's hook that hides the placeholder.
    win.search:HookScript("OnTextChanged", function(self)
        searchQuery = self:GetText() or ""
        linkedID = nil
        if win.sideScroll then win.sideScroll:SetVerticalScroll(0) end
        dropsShown = 10
        risesShown = 10
        -- Typing fires once per key: filter shortly after (the latest text is read when it runs).
        if FP.Schedule then
            FP:Schedule("marketSearch", 0.15, UI.Update)
        else
            UI.Update()
        end
    end)

    local tabDefs = {
        { key = "movers", label = "Movers", w = 72, tip = "Items whose price dropped or rose the most against their usual price (needs 2+ days of scans)." },
        { key = "farm", label = "Farm", w = 52, tip = "Raw crafting materials, including low-level cloth. Compare price moves or the value of 20 after the AH cut." },
        { key = "sell",   label = "Bags",   w = 58, tip = "What's in your bags and what it sells for." },
        { key = "watch",  label = "Watch",  w = 68, tip = "Items on your watchlist." },
        { key = "all",    label = "All",    w = 66, tip = "Every item from your last Auction House scan." },
    }
    win.tabBtns = {}
    local tx = 12
    for _, td in ipairs(tabDefs) do
        local tb = T.Button(win, td.w, 22, td.label, { small = true })
        tb:SetPoint("TOPLEFT", tx, -70)
        tb._tkey = td.key
        local tk = td.key
        tb:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:AddLine(td.label .. (self._count and string.format("  |cffffffff(%d)|r", self._count) or ""), 0.2, 0.95, 0.62)
            GameTooltip:AddLine(td.tip, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        tb:SetScript("OnLeave", function() GameTooltip:Hide() end)
        tb:SetScript("OnClick", function()
            if tk == "farm" then selectedID, sourceItem = nil, nil end
            activeTab = tk
            linkedID = nil
            userPickedTab = true
            UI.Update()
            if win.sideScroll then win.sideScroll:SetVerticalScroll(0) end
        end)
        win.tabBtns[#win.tabBtns + 1] = tb
        tx = tx + td.w + 4
    end

    local sideBox = CreateFrame("Frame", nil, win)
    sideBox:SetPoint("TOPLEFT", 12, -122)
    sideBox:SetPoint("BOTTOMLEFT", 12, 12)
    sideBox:SetWidth(SIDE_W)
    buildFilters(T, sideBox)
    T.Backdrop(sideBox, { 0.05, 0.06, 0.09, 0.84 }, T.C.BORDER, nil, { noShadow = true })

    win.sideScroll = CreateFrame("ScrollFrame", "EZGGMarketSideScroll", sideBox, "UIPanelScrollFrameTemplate")
    win.sideScroll:SetPoint("TOPLEFT", 4, -4)
    win.sideScroll:SetPoint("BOTTOMRIGHT", -20, 4)
    T.StyleScrollBar(win.sideScroll)
    win.sideBody = CreateFrame("Frame", nil, win.sideScroll)
    win.sideBody:SetSize(SIDE_W - 26, 440)
    win.sideScroll:SetScrollChild(win.sideBody)
    win.sideScroll:HookScript("OnVerticalScroll", function() if win.sideDraw then win.sideDraw() end end)

    win.sideEmpty = win.sideBody:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    win.sideEmpty:SetPoint("TOPLEFT", 10, -18)
    win.sideEmpty:SetWidth(SIDE_W - 46)
    win.sideEmpty:SetJustifyH("LEFT")
    win.sideEmpty:SetWordWrap(true)
    win.sideEmpty:Hide()

    local function makeSideSectionHeader()
        local h = CreateFrame("Frame", nil, win.sideBody)
        h:SetSize(SIDE_W - 28, 22)
        local bg = h:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.09, 0.11, 0.15, 0.92)
        local bar = h:CreateTexture(nil, "ARTWORK")
        bar:SetPoint("TOPLEFT"); bar:SetPoint("BOTTOMLEFT"); bar:SetWidth(2)
        h.bar = bar
        local txt = h:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        txt:SetPoint("LEFT", 7, 0)
        txt:SetPoint("RIGHT", -6, 0)
        txt:SetJustifyH("LEFT")
        txt:SetWordWrap(false)
        h.text = txt
        h:Hide()
        return h
    end

    win.moversHdrDrops  = makeSideSectionHeader()
    win.moversHdrDrops.bar:SetColorTexture(0.20, 0.95, 0.62, 0.95)
    win.moversMoreDrops = T.Button(win.sideBody, SIDE_W - 36, 20, "Show 10 more", { small = true })
    win.moversMoreDrops:Hide()
    win.moversMoreDrops:SetScript("OnClick", function(self)
        if self._collapse then
            dropsShown = 10
        else
            dropsShown = dropsShown + 10
        end
        UI.Update()
    end)

    win.moversHdrRises  = makeSideSectionHeader()
    win.moversHdrRises.bar:SetColorTexture(1.00, 0.82, 0.25, 0.95)
    win.moversMoreRises = T.Button(win.sideBody, SIDE_W - 36, 20, "Show 10 more", { small = true })
    win.moversMoreRises:Hide()
    win.moversMoreRises:SetScript("OnClick", function(self)
        if self._collapse then
            risesShown = 10
        else
            risesShown = risesShown + 10
        end
        UI.Update()
    end)

    -- Right Detail & Stock Chart Pane
    local right = CreateFrame("Frame", nil, win)
    right:SetPoint("TOPLEFT", RIGHT_X, -44)
    right:SetPoint("BOTTOMRIGHT", -12, 12)
    T.Backdrop(right, { 0.05, 0.06, 0.09, 0.58 }, T.C.BORDER, nil, { noShadow = true })
    win.right = right

    -- Scan Progress Bar (only shown during active scan)
    win.scanBar = T.ProgressBar(right, RIGHT_W - 20, 7)
    win.scanBar:SetPoint("TOPLEFT", 10, -8)
    win.scanBar:Hide()

    -- Item Header Card
    local hdr = CreateFrame("Frame", nil, right)
    hdr:SetPoint("TOPLEFT", 10, -10)
    hdr:SetPoint("TOPRIGHT", -10, -10)
    hdr:SetHeight(66)
    hdr:EnableMouse(true)
    itemHover(hdr)
    T.Backdrop(hdr, { 0.07, 0.09, 0.13, 0.84 }, T.C.BORDER_MED, T.C.ACCENT, { noShadow = true })

    hdr.icon = hdr:CreateTexture(nil, "ARTWORK")
    hdr.icon:SetSize(38, 38)
    hdr.icon:SetPoint("LEFT", 12, 0)
    hdr.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    hdr.title = hdr:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    hdr.title:SetPoint("TOPLEFT", hdr, "TOPLEFT", 60, -7)
    hdr.title:SetWidth(340)
    hdr.title:SetJustifyH("LEFT")
    hdr.title:SetWordWrap(false)

    hdr.meta = hdr:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hdr.meta:SetPoint("TOPLEFT", hdr.title, "BOTTOMLEFT", 0, -4)
    hdr.meta:SetWidth(360)
    hdr.meta:SetJustifyH("LEFT")
    hdr.meta:SetWordWrap(false)
    hdr.details = hdr:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hdr.details:SetPoint("TOPLEFT", hdr.meta, "BOTTOMLEFT", 0, -3)
    hdr.details:SetWidth(340)
    hdr.details:SetJustifyH("LEFT")
    hdr.details:SetWordWrap(false)

    hdr.watchBtn = T.Button(hdr, 84, 22, "Watch", { small = true })
    hdr.watchBtn:SetPoint("TOPRIGHT", -10, -10)
    hdr.watchBtn:SetScript("OnClick", function()
        if selectedID then M().ToggleWatched(selectedID) end
    end)

    hdr.shopBtn = T.Button(hdr, 74, 22, "+ Shop", { small = true })
    hdr.shopBtn:SetPoint("RIGHT", hdr.watchBtn, "LEFT", -6, 0)
    hdr.shopBtn:SetScript("OnClick", function()
        if selectedID then
            local a = M().Analyze(selectedID)
            M().AddShopItem(a and a.name or "", 1, selectedID)
            FP:Print("|cff33f29eAdded|r " .. (a and a.name or ("item " .. selectedID)) .. " to your EZGG AH Shopping List.")
        end
    end)

    hdr.signalBadge = hdr:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hdr.signalBadge:SetPoint("BOTTOMRIGHT", -12, 10)
    hdr.signalBadge:SetWidth(180)
    hdr.signalBadge:SetJustifyH("RIGHT")
    win.hdr = hdr

    -- 4 KPI Stat Tiles
    local kpiRow = CreateFrame("Frame", nil, right)
    kpiRow:SetPoint("TOPLEFT", 10, -84)
    kpiRow:SetSize(RIGHT_W - 20, 48)
    local tw = math.floor((RIGHT_W - 20 - 18) / 4) -- ~144px each
    win.kpiMin  = makeKPITile(kpiRow, 0,              tw, "CURRENT MIN")
    win.kpiAvg  = makeKPITile(kpiRow, (tw + 6) * 1,   tw, "7-DAY TYPICAL")
    win.kpiSpan = makeKPITile(kpiRow, (tw + 6) * 2,   tw, "LOW / HIGH")
    win.kpiVol  = makeKPITile(kpiRow, (tw + 6) * 3,   tw, "LISTED SUPPLY")

    -- Chart Header + Timeframe Pills (7D / 14D / 30D / ALL)
    local cHdr = right:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cHdr:SetPoint("TOPLEFT", 12, -142)
    cHdr:SetText("|cff33f29ePRICE & VOLUME HISTORY|r  |cff7c8594(hover a bar for details)|r")

    win.rangeBtns = {}
    local rDefs = { { 0, "48H" }, { 7, "7D" }, { 14, "14D" }, { 30, "30D" }, { 45, "ALL" } }
    for idx, rd in ipairs(rDefs) do
        local rb = T.Button(right, 38, 18, rd[2], { small = true })
        rb:SetPoint("TOPRIGHT", -10 - (#rDefs - idx) * 42, -138)
        if rd[1] == 0 then
            rb:HookScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:AddLine("Last 48 hours", 1, 1, 1)
                GameTooltip:AddLine("One point per hour you scanned in. Scan a few times a day to see prices move within the day.", 0.8, 0.85, 0.92, true)
                GameTooltip:Show()
            end)
            rb:HookScript("OnLeave", function() GameTooltip:Hide() end)
        end
        rb._days = rd[1]
        local dVal = rd[1]
        rb:SetScript("OnClick", function()
            activeRange = dVal
            UI.Update()
        end)
        win.rangeBtns[idx] = rb
    end

    -- Stock Chart Canvas
    local canvas = CreateFrame("Frame", nil, right)
    canvas:SetPoint("TOPLEFT", 10, -162)
    canvas:SetSize(RIGHT_W - 20, 224)
    T.Backdrop(canvas, { 0.04, 0.05, 0.08, 0.90 }, T.C.BORDER_MED, nil, { noShadow = true })

    -- Horizontal gridlines
    for _, frac in ipairs({ 0.25, 0.50, 0.75 }) do
        local g = canvas:CreateTexture(nil, "BACKGROUND", nil, 2)
        g:SetHeight(1)
        g:SetPoint("BOTTOMLEFT", 12, math.floor(224 * frac))
        g:SetPoint("BOTTOMRIGHT", -68, math.floor(224 * frac))
        g:SetColorTexture(1, 1, 1, 0.06)
    end

    -- Gold Average Reference Line
    canvas.avgLine = canvas:CreateTexture(nil, "ARTWORK")
    canvas.avgLine:SetHeight(1)
    canvas.avgLine:SetColorTexture(1.00, 0.82, 0.25, 0.55)
    canvas.avgLine:Hide()

    canvas.avgLbl = canvas:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    canvas.avgLbl:SetJustifyH("LEFT")
    canvas.avgLbl:Hide()

    -- Y-Axis Price Labels (right edge)
    canvas.yHigh = canvas:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    canvas.yHigh:SetPoint("TOPRIGHT", -6, -12)
    canvas.yHigh:SetWidth(60)
    canvas.yHigh:SetJustifyH("RIGHT")

    canvas.yMid = canvas:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    canvas.yMid:SetPoint("RIGHT", -6, 16)
    canvas.yMid:SetWidth(60)
    canvas.yMid:SetJustifyH("RIGHT")

    canvas.yLow = canvas:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    canvas.yLow:SetPoint("BOTTOMRIGHT", -6, 66)
    canvas.yLow:SetWidth(60)
    canvas.yLow:SetJustifyH("RIGHT")

    -- X-Axis Date Labels (bottom edge)
    canvas.xStart = canvas:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    canvas.xStart:SetPoint("BOTTOMLEFT", 12, 4)
    canvas.xMid = canvas:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    canvas.xMid:SetPoint("BOTTOM", -28, 4)
    canvas.xEnd = canvas:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    canvas.xEnd:SetPoint("BOTTOMRIGHT", -70, 4)

    canvas.emptyFs = canvas:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    canvas.emptyFs:SetPoint("CENTER", 0, 0)
    canvas.emptyFs:SetWidth(420)
    canvas.emptyFs:SetJustifyH("CENTER")
    canvas.emptyFs:SetText("|cff8a909eNo Auction House history yet.\nVisit any Auctioneer and click |cff33f29eScan AH|r (or browse normally) to start tracking price & volume charts!|r")
    canvas.emptyFs.defaultText = canvas.emptyFs:GetText()
    win.canvas = canvas

    -- Bottom Actionable Insight Card
    local insight = CreateFrame("Frame", nil, right)
    insight:SetPoint("TOPLEFT", canvas, "BOTTOMLEFT", 0, -10)
    insight:SetPoint("BOTTOMRIGHT", -10, 10)
    T.Backdrop(insight, { 0.06, 0.08, 0.12, 0.84 }, T.C.BORDER, nil, { noShadow = true })

    insight.hdr = insight:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    insight.hdr:SetPoint("TOPLEFT", 12, -10)
    insight.hdr:SetText("|cff33f29eMARKET INSIGHT|r")

    insight.body = insight:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    insight.body:SetPoint("TOPLEFT", 12, -28)
    insight.body:SetWidth(RIGHT_W - 44)
    insight.body:SetJustifyH("LEFT")
    insight.body:SetWordWrap(true)
    insight.body:SetTextColor(0.88, 0.91, 0.96)

    insight.sub = insight:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    insight.sub:SetPoint("BOTTOMLEFT", 12, 10)
    insight.sub:SetWidth(RIGHT_W - 44)
    insight.sub:SetJustifyH("LEFT")
    win.insight = insight

    return win
end

---------------------------------------------------------------------------
-- Live Update & Refresh
---------------------------------------------------------------------------
local function formatScanLabel(st)
    if st.stage == "querying" then return "Scanning...", 1, 10 end
    if st.total and st.total > 0 then
        local pct = st.maxPct or math.min(99, math.floor((st.cursor / st.total) * 100))
        return string.format("Scan %d%%", pct), pct, 100
    end
    -- Scan #1 (unknown server total): show smoothly climbing live item count instead of guessing %!
    local cur = st.cursor or 0
    return (cur > 0 and string.format("Scan %d", cur) or "Scanning..."), math.min(90, 15 + math.floor(cur / 40)), 100
end

function UI.UpdateScanBar()
    local st = M().ScanState()
    if win then
        if st.active then
            local lbl, pCur, pMax = formatScanLabel(st)
            win.scanBtn:SetEnabled(false)
            win.scanBtn:SetText(lbl)
            win.scanBar:Show()
            win.scanBar:SetProgress(pCur, pMax)
        else
            win.scanBar:Hide()
            local can = M().CanFullScan()
            win.scanBtn:SetEnabled(can and true or false)
            win.scanBtn:SetText(M().IsAHOpen() and "Scan AH" or "At AH to Scan")
        end
    end
    if ahDock and ahDock.scanBtn then
        if st.active then
            local lbl = formatScanLabel(st)
            ahDock.scanBtn:SetEnabled(false)
            ahDock.scanBtn:SetText(lbl)
        else
            local can = M().CanFullScan()
            ahDock.scanBtn:SetEnabled(can and true or false)
            ahDock.scanBtn:SetText("Scan AH")
        end
    end
end

-- "In bags: 3 · In bank: 5" for an analysed item, or nil when you hold none. Bank counts come
-- from your last bank visit, so they're labelled separately from what you can post right now.
local function heldText(a)
    local parts = {}
    if (a.inBags or 0) > 0 then parts[#parts + 1] = string.format("|cff33f29eIn bags: %d|r", a.inBags) end
    if (a.inBank or 0) > 0 then parts[#parts + 1] = string.format("|cff6bb0ffIn bank: %d|r", a.inBank) end
    return #parts > 0 and table.concat(parts, " · ") or nil
end

function UI.Update()
    if not (win and win:IsShown()) then return end
    local Mk = M()
    local rdb, root = Mk.DB()

    UI.UpdateScanBar()
    win.tipBtn:SetText((root.tooltips ~= false) and "Tooltips: ON" or "Tooltips: OFF")
    win.tipBtn:SetActive(root.tooltips ~= false)
    win.statusText:SetText(rdb.partialScan and "|cffffb84dIncomplete scan · Scan AH again|r"
        or string.format("%d items · Last full scan: %s", Mk.CountItems(), Mk.FormatAge(rdb.lastFullScan)))
    if win.goldBtn then win.goldBtn:SetActive(FP.Ledger and FP.Ledger.IsPanelShown() or false) end
    if win.houseBtn then
        win.houseBtn:SetText(Mk.HouseName())
        win.houseBtn:SetActive(Mk.IsNeutral())
    end

    win.updateFilters(root.filters)
    local filters = root.filters
    if activeTab == "farm" and filters and filters.signal then
        -- Direction and sort replace the Buy / Sell signal buttons here.
        filters = {}
        for k,v in pairs(root.filters) do if k ~= "signal" then filters[k] = v end end
    end
    local radar = Mk.Radar(searchQuery, filters)
    local farm = activeTab == "farm" and Mk.FarmList(radar.all, farmDirection, farmSort) or nil
    local noMoves = farm and #farm == 0 and farmDirection ~= "all" and #radar.all > 0
    local dropsList = radar.drops or {}
    local risesList = radar.rises or {}
    local moversTotal = #dropsList + #risesList
    local tabCounts = {
        movers = moversTotal,
        farm = farm and #farm,
        sell   = #radar.sellBags,
        watch  = #radar.watchlist,
        all    = #radar.all,
    }
    local tabBase = { movers = "Movers", farm = "Farm", sell = "Bags", watch = "Watch", all = "All" }
    local function fmtTabCount(n)
        if n >= 1000 then return string.format("%.1fk", n / 1000) end
        return tostring(n)
    end
    -- Each tab is sized to its label. When the labels with counts don't all fit
    -- across the side panel, the counts move into the tabs' tooltips instead.
    local function layoutTabs(withCounts)
        local widths, total = {}, 0
        for i, tb in ipairs(win.tabBtns) do
            local k = tb._tkey
            local n = tabCounts[k] or 0
            local text = (withCounts and n > 0) and string.format("%s (%s)", tabBase[k], fmtTabCount(n)) or tabBase[k]
            tb:SetText(text)
            local fs = tb.GetFontString and tb:GetFontString()
            local textW = fs and fs.GetStringWidth and fs:GetStringWidth() or (#text * 6)
            widths[i] = math.max(36, math.ceil(textW) + 12)
            total = total + widths[i] + (i > 1 and 4 or 0)
        end
        return widths, total
    end
    local widths, total = layoutTabs(true)
    local countsShown = true
    if total > SIDE_W then
        widths = layoutTabs(false)
        countsShown = false
    end
    local tx = 12
    for i, tb in ipairs(win.tabBtns) do
        local k = tb._tkey
        tb:SetActive(k == activeTab)
        tb:SetWidth(widths[i])
        tb:ClearAllPoints()
        tb:SetPoint("TOPLEFT", tx, -70)
        tx = tx + widths[i] + 4
        tb._count = (not countsShown) and tabCounts[k] or nil
    end

    local isMovers = (activeTab == "movers")
    local list = farm or (activeTab == "sell" and radar.sellBags)
        or (activeTab == "watch" and radar.watchlist)
        or radar.all
    local curCount = isMovers and moversTotal or #list

    -- Auto-fallback to "All" ONLY on initial auto-open before the user clicks a filter tab
    if not root.filters and not userPickedTab and curCount == 0 and activeTab ~= "all" and #radar.all > 0 and (searchQuery or "") == "" then
        activeTab = "all"
        isMovers = false
        list = radar.all
        curCount = #list
        for _, tb in ipairs(win.tabBtns) do tb:SetActive(tb._tkey == "all") end
    end

    -- A link from Crafting can open an item outside the current filters.
    local function containsSelection(rows, limit)
        for i = 1, math.min(#rows, limit or #rows) do
            if rows[i].id == selectedID then return true end
        end
    end
    if linkedID and Mk.Summary(linkedID) then
        selectedID = linkedID
    elseif curCount == 0 then
        selectedID = nil
    elseif isMovers then
        if not containsSelection(dropsList, dropsShown) and not containsSelection(risesList, risesShown) then
            selectedID = (dropsList[1] or risesList[1]).id
        end
    elseif not containsSelection(list) then
        selectedID = list[1].id
    end

    local T = FP.Theme
    local function renderSideRow(rowIdx, a, yPos)
        local r = ensureSideRow(rowIdx)
        bindItem(r, a.id)
        local isSel = (a.id == selectedID)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 2, yPos)

        r.icon:SetTexture(a.icon or 134400)
        local qCol = not farm and QUALITY_HEX[a.quality] or "|cffffffff"
        local star = a.watched and "|cffffd240* |r" or ""
        r.title:SetText(star .. qCol .. a.name .. "|r")

        local subStr = string.format("Vol %d · %dd hist", a.volNow, a.days)
        local heldStr = heldText(a)
        if farm then
            subStr = string.format("%d listed", a.volNow)
            if not a.stale then
                if a.signal == "SPIKE" then subStr = subStr .. "  |cffffb84dSpike?|r"
                elseif a.volNow < 5 then subStr = subStr .. "  |cffffb84dThin|r" end
            end
        elseif heldStr then
            subStr = heldStr .. " · Vol " .. a.volNow
        elseif a.craftMat then
            subStr = "|cff6bb0ffCraft Queue mat|r · Vol " .. a.volNow
        end
        r.sub:SetText(subStr)
        if farm and farmSort == "value" then
            r.price:SetText(Mk.FormatGold(not a.stale and Mk.FarmValue(a.curMin)))
        else
            r.price:SetText(Mk.FormatGold(a.curMin, not farm))
        end

        if a.stale then
            r.badge:SetText("|cff646c7aOld price|r")
        elseif farm then
            local move = Mk.MaterialMove(a)
            local label = not move and "No trend" or move == 0 and "0%" or string.format("%+d%%", move)
            r.badge:SetText(farmColor(move) .. label .. "|r")
        elseif a.signal == "SPIKE" then
            r.badge:SetText(string.format("|cffff9f43+%d%% SPIKE?|r", a.pctVsAvg))
        elseif a.signal == "VENDOR" then
            r.badge:SetText("|cff8a909eVENDOR|r")
        elseif a.days >= 2 and a.pctVsAvg <= -15 then
            r.badge:SetText(string.format("|cff33f29e%d%% DROP|r", a.pctVsAvg))
        elseif a.days >= 2 and a.pctVsAvg >= 15 then
            r.badge:SetText(string.format("|cffffd240+%d%% RISE|r", a.pctVsAvg))
        elseif a.days >= 2 and a.pctVsAvg <= -3 then
            r.badge:SetText(string.format("|cff5ce6a8%d%%|r", a.pctVsAvg))
        elseif a.days >= 2 and a.pctVsAvg >= 3 then
            r.badge:SetText(string.format("|cffffdc70+%d%%|r", a.pctVsAvg))
        elseif a.signal == "LOW_SUPPLY" then
            r.badge:SetText("|cff6bb0ffLOW SUP|r")
        elseif a.days >= 2 then
            r.badge:SetText(string.format("|cff8a909e%s%d%%|r", a.pctVsAvg >= 0 and "+" or "", a.pctVsAvg))
        else
            r.badge:SetText("|cff646c7a1d base|r")
        end

        if isSel then
            if T and T.MEDIA and T.WindowSkin and T.WindowSkin() ~= "slate" then
                r.bg:SetTexture(T.MEDIA.ROW_ACTIVE)
                r.bg:SetTexCoord(0, 1, 0, 1)
            else
                r.bg:SetColorTexture(0.13, 0.19, 0.26, 0.96)
            end
            r.bar:Show()
        else
            r.bg:SetColorTexture(0, 0, 0, 0)
            r.bar:Hide()
        end

        local itemID = a.id
        r:SetScript("OnClick", function()
            linkedID = nil
            selectedID = itemID
            UI.Update()
        end)
        r:Show()
    end

    -- Render sidebar rows
    local y = -2
    local usedRows = 0
    if win.moversHdrDrops then win.moversHdrDrops:Hide() end
    if win.moversMoreDrops then win.moversMoreDrops:Hide() end
    if win.moversHdrRises then win.moversHdrRises:Hide() end
    if win.moversMoreRises then win.moversMoreRises:Hide() end

    win.sideDraw = nil
    if isMovers then
        if #dropsList > 0 then
            local showD = math.min(#dropsList, dropsShown)
            win.moversHdrDrops:ClearAllPoints()
            win.moversHdrDrops:SetPoint("TOPLEFT", 2, y)
            win.moversHdrDrops.text:SetText(string.format("|cff33f29eTOP PRICE DROPS|r  |cff8a909e(%d of %d)|r", showD, #dropsList))
            win.moversHdrDrops:Show()
            y = y - 24
            for i = 1, showD do
                usedRows = usedRows + 1
                renderSideRow(usedRows, dropsList[i], y)
                y = y - 39
            end
            if #dropsList > showD then
                local rem = #dropsList - showD
                win.moversMoreDrops._collapse = false
                win.moversMoreDrops:SetText(string.format("Show %d more drops (%d left)", math.min(10, rem), rem))
                win.moversMoreDrops:ClearAllPoints()
                win.moversMoreDrops:SetPoint("TOPLEFT", 6, y - 2)
                win.moversMoreDrops:Show()
                y = y - 26
            elseif dropsShown > 10 and #dropsList > 10 then
                win.moversMoreDrops._collapse = true
                win.moversMoreDrops:SetText("Show top 10 drops only")
                win.moversMoreDrops:ClearAllPoints()
                win.moversMoreDrops:SetPoint("TOPLEFT", 6, y - 2)
                win.moversMoreDrops:Show()
                y = y - 26
            end
            y = y - 6
        end

        if #risesList > 0 then
            local showR = math.min(#risesList, risesShown)
            win.moversHdrRises:ClearAllPoints()
            win.moversHdrRises:SetPoint("TOPLEFT", 2, y)
            win.moversHdrRises.text:SetText(string.format("|cffffd240TOP PRICE RISES|r  |cff8a909e(%d of %d)|r", showR, #risesList))
            win.moversHdrRises:Show()
            y = y - 24
            for i = 1, showR do
                usedRows = usedRows + 1
                renderSideRow(usedRows, risesList[i], y)
                y = y - 39
            end
            if #risesList > showR then
                local rem = #risesList - showR
                win.moversMoreRises._collapse = false
                win.moversMoreRises:SetText(string.format("Show %d more rises (%d left)", math.min(10, rem), rem))
                win.moversMoreRises:ClearAllPoints()
                win.moversMoreRises:SetPoint("TOPLEFT", 6, y - 2)
                win.moversMoreRises:Show()
                y = y - 26
            elseif risesShown > 10 and #risesList > 10 then
                win.moversMoreRises._collapse = true
                win.moversMoreRises:SetText("Show top 10 rises only")
                win.moversMoreRises:ClearAllPoints()
                win.moversMoreRises:SetPoint("TOPLEFT", 6, y - 2)
                win.moversMoreRises:Show()
                y = y - 26
            end
        end
    else
        -- Only the rows in view are drawn, so a full AH scan scrolls to the end
        -- without a frame per item. Scrolling redraws through win.sideDraw.
        local function drawVisible()
            local h = win.sideScroll:GetHeight() or 0
            if h <= 0 then h = 420 end
            local fit = math.ceil(h / 39) + 4
            local first = math.max(1, math.floor((win.sideScroll:GetVerticalScroll() or 0) / 39) - 1)
            first = math.max(1, math.min(first, #list - fit + 1))
            local n = 0
            for i = first, math.min(#list, first + fit - 1) do
                n = n + 1
                renderSideRow(n, list[i], -2 - (i - 1) * 39)
            end
            for i = n + 1, #sideRows do sideRows[i]:Hide() end
            return n
        end
        win.sideDraw = drawVisible
        usedRows = drawVisible()
        y = -2 - #list * 39
    end

    for i = usedRows + 1, #sideRows do sideRows[i]:Hide() end
    if win.sideEmpty then
        if usedRows == 0 then
            local ac = (T and T.AccentHex and T.AccentHex()) or "|cff33f29e"
            local msg
            if noMoves then
                local direction = farmDirection == "up" and "rises" or "drops"
                msg = ac .. "No " .. direction .. " found|r\n\nChoose All mats to see both directions, flat prices and materials without a recent comparison."
            elseif filters and next(filters) then
                msg = ac .. "No matches in this tab|r\n\nTry All, clear the search text, or open Filters and choose Reset filters."
            elseif (searchQuery or "") ~= "" then
                msg = ac .. "No Matches|r\n\n|cff9aa4b4No items in this tab match \"" .. tostring(searchQuery) .. "\". Try clearing the search box or switching to All.|r"
            elseif activeTab == "movers" then
                msg = ac .. "No Price Movers Yet|r\n\n|cff9aa4b4Top Price Drops & Top Price Rises unlock automatically once EZGG has 2+ days of AH scan history to compare against each item's rolling average.\n\nScan the AH again on another day to see what's dipping and what's surging to farm, or click All to browse today's prices.|r"
            elseif activeTab == "farm" then
                msg = ac .. "No material prices yet|r\n\nOpen the Auction House and click Scan AH to start tracking raw materials."
            elseif activeTab == "sell" then
                msg = ac .. "No Bag Opportunities|r\n\n|cff9aa4b4Items in your bags worth >=50s on the AH (or currently rising above average) will appear here after an AH scan.|r"
            elseif activeTab == "watch" then
                msg = ac .. "Watchlist Empty|r\n\n|cff9aa4b4Pick any item from All and click Watch to pin it here, or track a recipe in Crafting to auto-watch its materials.|r"
            else
                msg = ac .. "No AH Data Yet|r\n\n|cff9aa4b4Visit an Auctioneer and click Scan AH to capture a full server price & supply snapshot.|r"
            end
            win.sideEmpty:SetText(msg)
            win.sideEmpty:Show()
        else
            win.sideEmpty:Hide()
        end
    end
    win.sideBody:SetHeight(math.max(-y + 6, win.sideScroll:GetHeight() or 0))

    -- Range pill highlight
    for _, rb in ipairs(win.rangeBtns) do
        rb:SetActive(rb._days == activeRange)
    end

    -- Render Right Detail & Stock Chart
    local sel = selectedID and Mk.Analyze(selectedID) or nil
    bindItem(win.hdr, sel and sel.id)
    local farmDetail = farm and not linkedID
    local farmMove = farmDetail and Mk.MaterialMove(sel)
    win.kpiAvg.lbl:SetText(farmDetail and "USUAL (14D)" or "7-DAY TYPICAL")
    if not sel then
        win.hdr.details:SetText("")
        win.hdr.icon:SetTexture(133784)
        win.hdr.title:SetText("|cff9aa4b4No Item Selected|r")
        win.hdr.meta:SetText("Scan the Auction House or browse items to populate price & volume charts.")
        win.hdr.watchBtn:Hide()
        if win.hdr.shopBtn then win.hdr.shopBtn:Hide() end
        win.hdr.signalBadge:SetText("")
        win.kpiMin.val:SetText("|cff7c8594--|r")
        win.kpiAvg.val:SetText("|cff7c8594--|r")
        win.kpiSpan.val:SetText("|cff7c8594--|r")
        win.kpiVol.val:SetText("|cff7c8594--|r")
        renderChart(win.canvas, nil)
        win.insight.hdr:SetText("Market overview")
        if noMoves then
            win.hdr.meta:SetText("No materials match this direction.")
            win.insight.hdr:SetText("Comparing prices")
            win.insight.body:SetText("Rises are above the usual price. Drops are below it.")
            win.insight.sub:SetText("Scan on at least two different days within 14 days to compare prices.")
            return
        end
        if (filters and next(filters)) or searchQuery ~= "" then
            win.hdr.meta:SetText("No items match this view.")
            win.insight.body:SetText("Try a different tab or adjust your search and filters.")
            win.insight.sub:SetText("Reset filters keeps your saved prices and watchlist.")
            return
        end
        win.insight.body:SetText("Open the Auction House in any capital city and click |cff33f29eScan AH|r to capture a full server price & volume snapshot in ~2 seconds.")
        win.insight.sub:SetText("Tip: Prices also automatically update whenever you browse the Auction House normally.")
        return
    end

    local qCol = QUALITY_HEX[sel.quality] or "|cffffffff"
    win.hdr.icon:SetTexture(sel.icon or 134400)
    win.hdr.title:SetText(qCol .. sel.name .. "|r")
    itemDetails(sel.id)
    local selHeld = heldText(sel)
    local bagTxt = selHeld
        and string.format("  ·  %s (%s)", selHeld, Mk.FormatGold(sel.bagValue, true))
        or ""
    win.hdr.meta:SetText(string.format("Updated %s  ·  %d day%s tracked%s",
        Mk.FormatAge(sel.last), sel.days, sel.days == 1 and "" or "s", bagTxt))

    local isW = Mk.IsWatched(sel.id)
    win.hdr.watchBtn:Show()
    win.hdr.watchBtn:SetText(isW and "Watching" or "+ Watch")
    win.hdr.watchBtn:SetActive(isW)
    if win.hdr.shopBtn then win.hdr.shopBtn:Show() end

    if farmDetail and not sel.stale then
        local badge = not farmMove and "NEED MORE HISTORY" or farmMove == 0 and "AT USUAL PRICE"
            or string.format("%+d%% VS USUAL", farmMove)
        win.hdr.signalBadge:SetText(farmColor(farmMove) .. badge .. "|r")
    elseif sel.signal == "BUY" then
        win.hdr.signalBadge:SetText(string.format("|cff33f29ePRICE DROP (%d%% vs avg)|r", sel.pctVsAvg))
    elseif sel.signal == "SELL" then
        win.hdr.signalBadge:SetText(string.format("|cffffd240PRICE RISE (+%d%% vs avg)|r", sel.pctVsAvg))
    elseif sel.signal == "SPIKE" then
        win.hdr.signalBadge:SetText(string.format("|cffff9f43ONE-SCAN SPIKE (+%d%%)|r", sel.pctVsAvg))
    elseif sel.signal == "VENDOR" then
        win.hdr.signalBadge:SetText("|cff8a909eVENDOR ITEM|r")
    elseif sel.signal == "LOW_SUPPLY" then
        win.hdr.signalBadge:SetText("|cff6bb0ffLOW SUPPLY|r")
    elseif sel.signal == "NEW" then
        win.hdr.signalBadge:SetText("|cff8a909eBASELINE (1d)|r")
    elseif sel.signal == "STALE" then
        win.hdr.signalBadge:SetText("|cff8a909eOLD PRICE (rescan)|r")
    else
        win.hdr.signalBadge:SetText(string.format("|cff9aa4b4FAIR (%s%d%%)|r", sel.pctVsAvg >= 0 and "+" or "", sel.pctVsAvg))
    end

    win.kpiMin.val:SetText(Mk.FormatGold(sel.curMin))
    local typical = sel.med7 or sel.avg7
    if farmDetail then typical = farmMove and sel.baseline end
    win.kpiAvg.val:SetText(Mk.FormatGold(typical))
    win.kpiSpan.val:SetText(Mk.FormatGold(sel.allLow, true) .. " |cff646c7a/|r " .. Mk.FormatGold(sel.allHigh, true))
    win.kpiVol.val:SetText(string.format("|cffffffff%d|r |cff8a909e(avg %d)|r", sel.volNow, sel.avgVol))

    renderChart(win.canvas, sel, farmDetail)

    if farmDetail then
        local warning = sel.signal == "SPIKE" and "Possible price spike" or sel.volNow < 5 and "Thin supply"
        local net = sel.stale and "Old price" or ("Net for 20 after AH cut  " .. Mk.FormatGold(Mk.FarmValue(sel.curMin)))
        if warning and not sel.stale then net = net .. "    |cffffb84d" .. warning .. "|r" end
        win.insight.hdr:SetText(net)
        local body = sel.stale and "Scan the AH again before planning a farm."
            or "Scan on another day for a comparison."
        local previous = sel.hist and sel.hist[#sel.hist-1]
        if farmMove and previous and previous.last and previous.last > 0 and previous.d then
            body = string.format("Previous scan day (%s)   %s each",
                dayLabel(previous.d), Mk.FormatGold(previous.last))
        end
        if sourceItem ~= sel.id then sourceItem, sourceText = sel.id, Mk.FarmSource(sel.id) end
        if sourceText then body = body .. "\n|cff8fd8ff" .. sourceText .. "|r" end
        win.insight.body:SetText(body)
        win.insight.sub:SetText("Usual price uses the median of earlier daily lows over 14 days. Supply shows listings only.")
        return
    end

    local trendBadge = sel.stale and "Scan needed" or sel.days < 2 and "First scan"
        or sel.pctVsAvg < 0 and "|cff33f29eBelow average|r"
        or sel.pctVsAvg > 0 and "|cffffd240Above average|r"
        or "|cff8a909eAt average|r"
    win.insight.hdr:SetText("|cff33f29eMARKET INSIGHT|r  ·  " .. trendBadge)
    win.insight.body:SetText(sel.advice or "")
    win.insight.sub:SetText(sel.days < 2 and "Scan again on another day for a comparison."
        or sel.baselineDays == 30 and "Compared with the 30-day average. No earlier scans in the past 14 days."
        or "Compared with earlier daily lows from the past 14 days. The 7-day typical price is the middle daily low, so one odd day doesn't move it.")
end

function UI.Show(itemID)
    linkedID = itemID
    if not win then buildWindow() end
    -- Asked for an item's prices: leave the gold ledger for the chart.
    if itemID and FP.Ledger and FP.Ledger.IsPanelShown() then FP.Ledger.HidePanel() end
    win:Show()
    UI.Update()
end

-- The Market window on its gold ledger (/ezgg gold).
function UI.ShowGold()
    if not win then buildWindow() end
    win:Show()
    if FP.Ledger then FP.Ledger.ShowPanel(win) end
    UI.Update()
end

function UI.ShowFarm(query)
    if not win then buildWindow() end
    if FP.Ledger and FP.Ledger.IsPanelShown() then FP.Ledger.HidePanel() end
    activeTab, userPickedTab, selectedID, linkedID = "farm", true, nil, nil
    sourceItem = nil
    searchQuery = query or ""
    if searchQuery ~= "" then farmDirection = "all" end
    win.search:SetText(searchQuery)
    win.sideScroll:SetVerticalScroll(0)
    UI.Show()
end

function UI.Toggle()
    if not win then buildWindow() end
    if win:IsShown() then
        win:Hide()
    else
        win:Show()
        UI.Update()
    end
end

---------------------------------------------------------------------------
-- Docked Quick Bar + Built-In 1-Click AH Shopping List Drawer
---------------------------------------------------------------------------
local SHOP_W = 268

local function ensureShopRow(i)
    if shopRows[i] then return shopRows[i] end
    local r = CreateFrame("Button", nil, shopDrawer.body)
    itemHover(r)
    r:SetSize(SHOP_W - 44, 40)   -- the list's inner width (wider rows cut off the ok/x button)

    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    r.hl = r:CreateTexture(nil, "HIGHLIGHT")
    r.hl:SetAllPoints()
    r.hl:SetColorTexture(0.20, 0.95, 0.62, 0.09)

    r.bar = r:CreateTexture(nil, "OVERLAY")
    r.bar:SetPoint("TOPLEFT", 0, -2)
    r.bar:SetPoint("BOTTOMLEFT", 0, 2)
    r.bar:SetWidth(2)
    r.bar:SetColorTexture(0.20, 0.95, 0.62, 1)

    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(24, 24)
    r.icon:SetPoint("LEFT", 6, 0)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 6, -1)
    r.name:SetWidth(116)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)

    r.sub = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    r.sub:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2)
    r.sub:SetWidth(116)
    r.sub:SetJustifyH("LEFT")
    r.sub:SetWordWrap(false)

    r.qty = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.qty:SetPoint("TOPRIGHT", -24, -5)
    r.qty:SetWidth(46)
    r.qty:SetJustifyH("RIGHT")
    r.qty:SetWordWrap(false)

    r.cost = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    r.cost:SetPoint("BOTTOMRIGHT", -24, 5)
    r.cost:SetWidth(54)
    r.cost:SetJustifyH("RIGHT")
    r.cost:SetWordWrap(false)

    r.actBtn = CreateFrame("Button", nil, r)
    r.actBtn:SetSize(18, 18)
    r.actBtn:SetPoint("RIGHT", -3, 0)
    r.actBtn.txt = r.actBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.actBtn.txt:SetPoint("CENTER", 0, 0)
    local ahl = r.actBtn:CreateTexture(nil, "HIGHLIGHT")
    ahl:SetAllPoints()
    ahl:SetColorTexture(1, 1, 1, 0.14)
    r.actBtn:SetScript("OnEnter", function(self)
        if not (GameTooltip and self.tip) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    r.actBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    shopRows[i] = r
    return r
end

local function ensureShopDrawer()
    local parent = _G.AuctionHouseFrame or _G.AuctionFrame
    if shopDrawer or not (parent and CreateFrame and FP.Theme) then return shopDrawer end
    local T = FP.Theme
    local d = CreateFrame("Frame", "EZGGShopDrawer", parent)
    d:SetSize(SHOP_W, 470)
    d:SetPoint("TOPLEFT", parent, "TOPRIGHT", 6, 0)
    d:SetFrameStrata("HIGH")
    T.Backdrop(d, { 0.05, 0.07, 0.10, 0.97 }, T.C.ACCENT_BORDER, T.C.ACCENT, { noShadow = true })

    d.title = d:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    d.title:SetPoint("TOPLEFT", 12, -10)
    d.title:SetText("|cff33f29eEZGG Shopping List|r")

    local closeBtn = T.Button(d, 20, 20, "x", { small = true })
    closeBtn:SetPoint("TOPRIGHT", -8, -7)
    closeBtn:SetScript("OnClick", function() d:Hide() end)

    d.summary = d:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    d.summary:SetPoint("TOPLEFT", 12, -28)
    d.summary:SetWidth(SHOP_W - 24)
    d.summary:SetJustifyH("LEFT")
    d.summary:SetWordWrap(false)

    -- Quick Add bar (type item name or Shift-click item link + qty)
    local addBox = T.Input(d, 146, 22, { small = true })
    addBox:SetPoint("TOPLEFT", 10, -48)
    addBox:SetText("")
    addBox.ph = addBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    addBox.ph:SetPoint("LEFT", 6, 0)
    addBox.ph:SetText("Add item name...")

    local qtyBox = T.Input(d, 40, 22, { small = true, numeric = true, align = "CENTER", maxLetters = 4 })
    qtyBox:SetPoint("LEFT", addBox, "RIGHT", 4, 0)
    qtyBox:SetText("1")

    local function submitAdd()
        local txt = (addBox:GetText() or ""):match("^%s*(.-)%s*$")
        local qty = tonumber(qtyBox:GetText()) or 1
        if txt ~= "" then
            M().AddShopItem(txt, qty)
            addBox:SetText("")
            qtyBox:SetText("1")
            addBox.ph:Show()
            addBox:ClearFocus()
            qtyBox:ClearFocus()
        end
    end
    addBox:SetScript("OnTextChanged", function(self)
        local t = self:GetText() or ""
        if self.ph then self.ph:SetShown(t == "") end
    end)
    addBox:SetScript("OnEnterPressed", submitAdd)
    qtyBox:SetScript("OnEnterPressed", submitAdd)
    addBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    qtyBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    local addBtn = T.Button(d, 52, 22, "+ Add", { small = true })
    addBtn:SetPoint("LEFT", qtyBox, "RIGHT", 4, 0)
    addBtn:SetScript("OnClick", submitAdd)

    local div = T.Divider(d, SHOP_W - 20)
    div:SetPoint("TOPLEFT", 10, -78)

    local listBox = CreateFrame("Frame", nil, d)
    listBox:SetPoint("TOPLEFT", 10, -84)
    listBox:SetPoint("BOTTOMRIGHT", -10, 74)
    T.Backdrop(listBox, { 0.04, 0.05, 0.08, 0.72 }, T.C.BORDER, nil, { noShadow = true })

    local scroll = CreateFrame("ScrollFrame", "EZGGShopScroll", listBox, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 4, -4)
    scroll:SetPoint("BOTTOMRIGHT", -20, 4)
    T.StyleScrollBar(scroll)
    local body = CreateFrame("Frame", nil, scroll)
    body:SetSize(SHOP_W - 44, 300)
    scroll:SetScrollChild(body)
    d.scroll = scroll
    d.body = body

    d.emptyFs = d:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    d.emptyFs:SetPoint("CENTER", scroll, "CENTER", 0, 12)
    d.emptyFs:SetWidth(SHOP_W - 44)
    d.emptyFs:SetJustifyH("CENTER")
    d.emptyFs:SetText("No missing crafting mats or custom items yet.\n\nQueue recipes in |cff33f29eCrafting|r or add items above — click any row to search and buy directly!")

    -- Direct 2-click Quick Buy button for the selected commodity (Start -> Confirm!)
    local buyBtn = T.Button(d, SHOP_W - 20, 24, "Click any item to search & buy", { small = true, primary = true })
    buyBtn:SetPoint("BOTTOMLEFT", 10, 40)
    buyBtn:SetEnabled(false)
    buyBtn:SetScript("OnClick", function()
        M().ExecuteQuickBuyClick()
    end)
    d.buyBtn = buyBtn

    -- Bottom action row: Next Item -> + Reset checks
    local nextBtn = T.Button(d, 162, 24, "Next Item ->", { small = true })
    nextBtn:SetPoint("BOTTOMLEFT", 10, 10)
    nextBtn:SetScript("OnClick", function()
        local rows = M().ShoppingItems()
        for _, row in ipairs(rows) do
            if not row.done then
                activeShopKey = row.key
                M().SearchOnAH(row)
                UI.UpdateShopping()
                return
            end
        end
        FP:Print("|cff33f29eEZGG Shopping List:|r Everything on your list is bought!")
    end)
    d.nextBtn = nextBtn

    local resetBtn = T.Button(d, 78, 24, "Reset", { small = true })
    resetBtn:SetPoint("BOTTOMRIGHT", -10, 10)
    resetBtn:SetScript("OnClick", function()
        M().ResetShopBought()
    end)
    d.resetBtn = resetBtn

    d:Hide()
    shopDrawer = d
    return d
end

function UI.UpdateShopping()
    local Mk = M()
    local rows, remainCount, totalCost = Mk.ShoppingItems()

    -- Update the Shop (N) count pill on the AH dock bar
    if ahDock and ahDock.shopBtn then
        if remainCount > 0 then
            ahDock.shopBtn:SetText(string.format("Shop (%d)", remainCount))
            ahDock.shopBtn:SetActive(shopDrawer and shopDrawer:IsShown() or false)
        else
            ahDock.shopBtn:SetText("Shop")
            ahDock.shopBtn:SetActive(shopDrawer and shopDrawer:IsShown() or false)
        end
    end

    if not (shopDrawer and shopDrawer:IsShown()) then return end

    -- Sync Quick Buy button state (idle -> searching -> Buy xN -> CONFIRM xN!)
    if shopDrawer.buyBtn and Mk.QuickBuyState then
        local qb = Mk.QuickBuyState()
        shopDrawer.buyBtn:SetWarning(false)
        local stack = qb.kind == "item"   -- per-stack listing: one stack per purchase
        if stack and qb.stage == "confirm" and qb.buyQty > 0 then
            shopDrawer.buyBtn:SetEnabled(true)
            shopDrawer.buyBtn:SetWarning(true)
            shopDrawer.buyBtn:SetText(string.format("CONFIRM stack of %d (%s)", qb.buyQty, Mk.ExactGold(qb.totalPrice)))
        elseif stack and qb.stage == "ready" and qb.buyQty > 0 then
            shopDrawer.buyBtn:SetEnabled(true)
            local left = (qb.wantQty or 0) > qb.buyQty and string.format(" · need %d", qb.wantQty) or ""
            shopDrawer.buyBtn:SetText(string.format("Buy stack of %d (%s)%s", qb.buyQty, Mk.FormatGold(qb.totalPrice, true), left))
        elseif qb.stage == "noquote" then
            shopDrawer.buyBtn:SetEnabled(false)
            shopDrawer.buyBtn:SetText("No price from the AH yet: click the item again")
        elseif qb.stage == "confirm" and qb.buyQty > 0 then
            shopDrawer.buyBtn:SetEnabled(true)
            shopDrawer.buyBtn:SetWarning(true)
            shopDrawer.buyBtn:SetText(string.format("CONFIRM x%d (%s)", qb.buyQty, Mk.ExactGold(qb.totalPrice)))
        elseif qb.stage == "pending" then
            shopDrawer.buyBtn:SetEnabled(false)
            shopDrawer.buyBtn:SetText("Waiting for purchase...")
        elseif qb.stage == "locking" then
            shopDrawer.buyBtn:SetEnabled(false)
            shopDrawer.buyBtn:SetText("Locking live price...")
        elseif qb.stage == "ready" and qb.buyQty > 0 then
            shopDrawer.buyBtn:SetEnabled(true)
            shopDrawer.buyBtn:SetText(string.format("Buy x%d (%s)", qb.buyQty, Mk.FormatGold(qb.totalPrice, true)))
        elseif qb.stage == "ready" then
            shopDrawer.buyBtn:SetEnabled(false)
            shopDrawer.buyBtn:SetText("None listed on AH right now")
        elseif qb.stage == "searching" then
            shopDrawer.buyBtn:SetEnabled(false)
            shopDrawer.buyBtn:SetText("Searching AH...")
        else
            shopDrawer.buyBtn:SetEnabled(false)
            shopDrawer.buyBtn:SetText("Click an item above to Buy")
        end
    end

    if #rows == 0 then
        shopDrawer.summary:SetText("All caught up — add crafts or custom items.")
        shopDrawer.emptyFs:Show()
        shopDrawer.nextBtn:SetEnabled(false)
        for _, r in ipairs(shopRows) do r:Hide() end
        return
    end

    shopDrawer.emptyFs:Hide()
    local goalSum = Mk.ActiveCraftGoalSummary and Mk.ActiveCraftGoalSummary()
    local estTxt = totalCost > 0 and ("  ·  AH Est: " .. Mk.FormatGold(totalCost, true)) or ""
    if goalSum then
        shopDrawer.summary:SetText("|cff6bb0ff" .. goalSum .. "|r" .. estTxt)
    else
        shopDrawer.summary:SetText(string.format("%d item%s left to buy%s",
            remainCount, remainCount == 1 and "" or "s", estTxt))
    end
    shopDrawer.nextBtn:SetEnabled(remainCount > 0)
    shopDrawer.nextBtn:SetText(remainCount > 0 and ("Next Item -> (" .. remainCount .. ")") or "All Bought!")

    local y = 0
    for i, item in ipairs(rows) do
        local r = ensureShopRow(i)
        bindItem(r, item.id)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 0, y)
        local isSel = (item.key == activeShopKey)
        if item.done then
            r.bg:SetColorTexture(0.06, 0.14, 0.10, 0.55)
            r.bar:SetColorTexture(0.20, 0.95, 0.62, 0.75)
            r.bar:Show()
        elseif isSel then
            r.bg:SetColorTexture(0.11, 0.22, 0.18, 0.85)
            r.bar:SetColorTexture(0.20, 0.95, 0.62, 1.0)
            r.bar:Show()
        else
            r.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.03 or 0.01)
            r.bar:Hide()
        end

        r.icon:SetTexture(item.icon or 134400)
        if r.icon.SetDesaturated then r.icon:SetDesaturated(item.done and true or false) end
        local qCol = item.done and "|cff6e7888" or (QUALITY_HEX[item.quality] or "|cffffffff")
        r.name:SetText(qCol .. tostring(item.name) .. "|r")

        local tag
        if item.done then
            tag = (item.others or 0) > 0 and "|cff33f29eBought by another character (in mail)|r"
                or "|cff33f29eBought (in mail)|r"
        elseif item.isVendor then
            tag = "|cff8a909eVendor item|r · or click for AH"
        elseif item.source == "craft" then
            tag = item.bank > 0
                and string.format("|cff6bb0ffCraft|r · |cffffd240%d in bank|r", item.bank)
                or "|cff6bb0ffCrafting Queue|r · Click to buy"
        else
            tag = "|cff9aa4b4Custom|r · Click to buy"
        end
        if not item.done and (item.bought or 0) > 0 then
            tag = tag .. string.format(" · |cff33f29e%d in mail|r", item.bought)
        end
        if not item.done and (item.others or 0) > 0 then
            tag = tag .. string.format(" · |cff33f29e%d in another character's mail|r", item.others)
        end
        r.sub:SetText(tag)

        if item.done then
            r.qty:SetText("|cff33f29eOK " .. item.need .. "|r")
            r.cost:SetText("")
        else
            r.qty:SetText("|cffffd240x" .. item.remain .. "|r")
            r.cost:SetText(item.estCost > 0 and Mk.FormatGold(item.estCost, true) or "|cff646c7a--|r")
        end

        local itemRef = item
        r:SetScript("OnClick", function()
            activeShopKey = itemRef.key
            Mk.SearchOnAH(itemRef)
            UI.UpdateShopping()
        end)

        -- Right mini action button: remove custom item (x), or toggle bought checkmark (✓) for craft mat
        if item.source == "custom" then
            r.actBtn.tip = "Remove from the list"
        elseif item.done then
            r.actBtn.tip = "Not bought after all: put it back on the list"
        else
            r.actBtn.tip = "Mark as bought (you already have it)"
        end
        if item.source == "custom" and not item.done then
            r.actBtn.txt:SetText("|cff8a909ex|r")
            r.actBtn:SetScript("OnClick", function() Mk.RemoveShopItem(itemRef.key) end)
        elseif item.source == "custom" and item.done then
            r.actBtn.txt:SetText("|cff8a909ex|r")
            r.actBtn:SetScript("OnClick", function() Mk.RemoveShopItem(itemRef.key) end)
        else
            r.actBtn.txt:SetText(item.done and "|cff33f29eOK|r" or "|cff7c8594ok|r")
            r.actBtn:SetScript("OnClick", function()
                if itemRef.done then
                    Mk.MarkShopBought(itemRef.key, -(itemRef.bought or 0))
                else
                    Mk.MarkShopBought(itemRef.key, itemRef.remain)
                end
            end)
        end
        r:Show()
        y = y - 41
    end
    for i = #rows + 1, #shopRows do shopRows[i]:Hide() end
    shopDrawer.body:SetHeight(math.max(-y + 6, 344))
end

function UI.OpenShoppingDrawer(forceOpen)
    local d = ensureShopDrawer()
    if not d then return false end
    if forceOpen then
        d:Show()
    else
        d:SetShown(not d:IsShown())
    end
    UI.UpdateShopping()
    return true
end

local function ensureAHDock()
    local parent = _G.AuctionHouseFrame or _G.AuctionFrame
    if ahDock or not (parent and CreateFrame and FP.Theme) then return ahDock end
    local T = FP.Theme
    local bar = CreateFrame("Frame", "EZGGAHDock", parent)
    bar:SetSize(304, 28)
    bar:SetPoint("BOTTOMRIGHT", parent, "TOPRIGHT", -4, 2)
    T.Backdrop(bar, { 0.06, 0.08, 0.12, 0.96 }, T.C.ACCENT_BORDER, T.C.ACCENT, { noShadow = true })

    local openBtn = T.Button(bar, 104, 20, "EZGG Market", { small = true })
    openBtn:SetPoint("LEFT", 5, 0)
    openBtn:SetScript("OnClick", function() UI.Toggle() end)

    local scanBtn = T.Button(bar, 88, 20, "Scan AH", { small = true, primary = true })
    scanBtn:SetPoint("LEFT", openBtn, "RIGHT", 4, 0)
    scanBtn:SetScript("OnClick", function()
        M().StartFullScan()
    end)

    local shopBtn = T.Button(bar, 94, 20, "Shop", { small = true })
    shopBtn:SetPoint("LEFT", scanBtn, "RIGHT", 4, 0)
    shopBtn:SetScript("OnClick", function()
        UI.OpenShoppingDrawer(false)
    end)

    bar.openBtn = openBtn
    bar.scanBtn = scanBtn
    bar.shopBtn = shopBtn
    ahDock = bar
    return bar
end

function UI.OnAHShow()
    local d = ensureAHDock()
    if d then d:Show() end
    UI.UpdateScanBar()
    -- Auto-open the docked Shopping List drawer if you have missing Crafting Queue mats or custom items!
    local _, remain = M().ShoppingItems()
    if remain > 0 then
        UI.OpenShoppingDrawer(true)
    else
        UI.UpdateShopping()
    end
    if win and win:IsShown() then UI.Update() end
end

function UI.OnAHClosed()
    if ahDock then ahDock:Hide() end
    if shopDrawer then shopDrawer:Hide() end
    UI.UpdateScanBar()
    if win and win:IsShown() then UI.Update() end
end
