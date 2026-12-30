-- Offline unit tests for EZGG Market.lua & MarketUI.lua (AH scanner, analytics, stock chart).
--   luajit tools/test-market.lua addon/EZGG
local dir = arg[1] or "addon/EZGG"

local FP = { db = {} }
local handlers = {}
local printed = {}
function FP:Print(m) printed[#printed + 1] = m end
function FP:On(ev, fn) handlers[ev] = handlers[ev] or {}; handlers[ev][#handlers[ev] + 1] = fn end
function FP:Schedule(_, _, fn) if fn then fn() end end
local function fire(ev, ...)
    for _, fn in ipairs(handlers[ev] or {}) do fn(ev, ...) end
end
local function fails(c, m) if not c then print("FAIL: " .. m); os.exit(1) end end

local nowT = 1796800000
_G.time = function() return nowT end
local nowGT = 100
_G.GetTime = function() return nowGT end
_G.GetRealmName = function() return "Forever" end
_G.UnitFactionGroup = function() return "Horde" end
_G.NUM_BAG_SLOTS = 1

local bags = { [13468] = 8, [14047] = 40 } -- 8 Black Lotus, 40 Runecloth in bags
local itemCountCalls = 0
_G.C_Item = { GetItemCount = function(id) itemCountCalls = itemCountCalls + 1; return bags[id] or 0 end }
_G.C_Container = {
    GetContainerNumSlots = function(b) return b == 0 and 2 or 0 end,
    GetContainerItemInfo = function(b, s)
        if b == 0 and s == 1 then return { itemID = 13468, stackCount = 8, isBound = false } end
        if b == 0 and s == 2 then return { itemID = 14047, stackCount = 40, isBound = false } end
    end,
}

-- Mock Classic Legacy AH Full Scan (GetAll)
local ahList = {
    -- Black Lotus (13468) spiking HIGH (+40% above 45g baseline -> 63g!)
    { "Black Lotus", 134206, 1, 2, true, 1, 0, 630000, 100, 630000, 0, false, "", "Alch", "", 0, 13468 },
    { "Black Lotus", 134206, 2, 2, true, 1, 0, 1300000, 100, 1300000, 0, false, "", "Alch", "", 0, 13468 },
    -- Plaguebloom (13466) dipping LOW (-36% below 1g 50s baseline -> 96s!)
    { "Plaguebloom", 134218, 5, 1, true, 1, 0, 48000, 100, 48000, 0, false, "", "Herb", "", 0, 13466 },
    { "Plaguebloom", 134218, 10, 1, true, 1, 0, 100000, 100, 100000, 0, false, "", "Herb", "", 0, 13466 },
    -- Runecloth (14047) steady near fair value (12s each, healthy supply)
    { "Runecloth", 132903, 200, 1, true, 1, 0, 240000, 100, 240000, 0, false, "", "Tailor", "", 0, 14047 },
}
local queriedGetAll = false
_G.CanSendAuctionQuery = function() return true, true end
_G.QueryAuctionItems = function(_, _, _, _, _, _, getAll)
    queriedGetAll = getAll and true or false
end
_G.GetNumAuctionItems = function() return #ahList, #ahList end
_G.GetAuctionItemInfo = function(_, idx)
    local row = ahList[idx]
    if not row then return nil end
    return unpack(row)
end

assert(loadfile(dir .. "/Market.lua"))("EZGG", FP)
local M = FP.Market
do
    local function coins(amount, compact)
        return (M.FormatGold(amount, compact):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
    end
    local gold = [[|TInterface\MoneyFrame\UI-GoldIcon:11:11|t]]
    local silver = [[|TInterface\MoneyFrame\UI-SilverIcon:11:11|t]]
    local copper = [[|TInterface\MoneyFrame\UI-CopperIcon:11:11|t]]
    fails(coins(0) == "--", "Missing price stays blank")
    fails(coins(8672) == "86"..silver.." 72"..copper, "Silver and copper icons")
    fails(coins(8672, true) == "86"..silver, "Compact silver omits copper")
    fails(coins(1009999, true) == "100"..gold, "Compact large amount shows gold alone")
    fails(coins(10203) == "1"..gold.." 2"..silver, "Gold and silver icons")
end
fails(M ~= nil, "FP.Market loaded")

-- 1. Seed 5 prior days of historical candles so analytics have a real baseline
local DAY = 86400
for d = 5, 1, -1 do
    local ts = nowT - d * DAY
    M.RecordItemSnapshot(13468, "Black Lotus", 134206, 2, { 450000, 470000 }, 6, 4, ts)
    M.RecordItemSnapshot(13466, "Plaguebloom", 134218, 1, { 15000, 16000 }, 60, 12, ts)
    M.RecordItemSnapshot(14047, "Runecloth",   132903, 1, { 1200, 1300 }, 240, 20, ts)
end

-- 2. Run a live Fast Full Scan (AUCTION_HOUSE_SHOW -> StartFullScan -> AUCTION_ITEM_LIST_UPDATE)
fire("AUCTION_HOUSE_SHOW")
fails(M.IsAHOpen() == true, "AH open state tracked")
fails(M.StartFullScan() == true and queriedGetAll, "StartFullScan issues GetAll QueryAuctionItems")
fire("AUCTION_ITEM_LIST_UPDATE") -- processes synchronously when headless (no CreateFrame yet)
fails(not M.ScanState().active, "Full scan finishes cleanly")

-- 3. Verify analytics: Plaguebloom = BUY (-36%), Black Lotus = SELL (+40%), Runecloth = FAIR
local aPlague = M.Analyze(13466)
fails(aPlague and aPlague.curMin == 9600, "Plaguebloom unit buyout is 96s (48000 / 5), got " .. tostring(aPlague and aPlague.curMin))
fails(aPlague.signal == "BUY" and aPlague.pctVsAvg == -36, "Plaguebloom triggers BUY LOW (-36%), got " .. tostring(aPlague.signal) .. " " .. tostring(aPlague.pctVsAvg))

local aLotus = M.Analyze(13468)
fails(aLotus and aLotus.curMin == 630000, "Black Lotus unit buyout is 63g")
fails(aLotus.signal == "SELL" and aLotus.pctVsAvg == 40, "Black Lotus triggers SELL HIGH (+40%), got " .. tostring(aLotus.signal) .. " " .. tostring(aLotus.pctVsAvg))
fails(aLotus.inBags == 8 and aLotus.bagValue == 8 * 630000, "Black Lotus calculates bag stock value")

local aCloth = M.Analyze(14047)
fails(aCloth and aCloth.signal == "FAIR", "Runecloth is FAIR value")

-- 4. Verify Radar buckets (Price Drops & Rises Movers + Sell Bags + Watchlist)
M.SetWatched(13466, true)
local radar = M.Radar()
fails(#radar.drops == 1 and radar.drops[1].id == 13466, "Price Drops surfaces dipping Plaguebloom (-36%)")
fails(#radar.rises == 1 and radar.rises[1].id == 13468, "Price Rises surfaces surging Black Lotus (+40%)")
fails(#radar.deals == 1 and radar.deals[1].id == 13466, "Hot Deals alias still surfaces Plaguebloom")
fails(#radar.sellBags >= 1 and radar.sellBags[1].id == 13468, "Sell Bags surfaces spiking Black Lotus first")
fails(#radar.watchlist == 1 and radar.watchlist[1].id == 13466, "Watchlist includes starred Plaguebloom")

-- 5. Verify live M.Price(id) returns EZGG scanned price (replacing Auctionator!)
local p, ts = M.Price(13466)
fails(p == 9600 and ts == nowT, "M.Price returns live scanned unit buyout")

-- 5b. Analyze results are cached per item until its record changes or the day rolls over,
--     and Radar counts bags once per update instead of once per item.
do
    local a1 = M.Analyze(13466)
    fails(M.Analyze(13466) == a1, "Analyze result is cached")
    itemCountCalls = 0
    local r1 = M.Radar()
    local r2 = M.Radar("plague")
    fails(itemCountCalls == 0, "Radar does not call GetItemCount per item, got " .. itemCountCalls)
    fails(r2.all[1] == a1 and #r2.all == 1, "Radar reuses cached analyses (and search filters them)")
    fails(r1.sellBags[1] and r1.sellBags[1].id == 13468 and r1.sellBags[1].inBags == 8, "Radar bag counts from one bag scan")
    M.RecordItemSnapshot(13466, "Plaguebloom", 134218, 1, { 9000 }, 5, 1, nowT)
    local a2 = M.Analyze(13466)
    fails(a2 ~= a1 and a2.curMin == 9000, "a new scan of the item invalidates its cached analysis")
    fails(M.Analyze(13468) == M.Analyze(13468), "other items stay cached")
    nowT = nowT + DAY
    fails(M.Analyze(13466) ~= a2, "the cache is recomputed when the day rolls over")
    nowT = nowT - DAY
    M.RecordItemSnapshot(13466, "Plaguebloom", 134218, 1, { 9600 }, 15, 2, nowT)
end

-- 5b2. Bank items are counted apart from bags: "In bags" is only what you can post right now.
do
    FP.db.bank = { all = { [13466] = 12, [13468] = 2 } } -- last bank visit: 12 Plaguebloom, 2 Lotus
    local aP = M.Analyze(13466)
    fails(aP.inBags == 0 and aP.inBank == 12, "Plaguebloom: 0 in bags, 12 in bank, got " .. aP.inBags .. "/" .. aP.inBank)
    fails(aP.bagValue == 12 * aP.curMin, "held value counts the bank stock")
    local aL = M.Analyze(13468)
    fails(aL.inBags == 8 and aL.inBank == 2, "Black Lotus: 8 in bags + 2 in bank")
    local r = M.Radar()
    local pl
    for _, a in ipairs(r.sellBags) do if a.id == 13466 then pl = a end end
    fails(pl and pl.inBags == 0 and pl.inBank == 12, "Radar lists bank-only stock with its bank count, not as bag stock")
    FP.db.bank = nil
    fails(M.Analyze(13466).inBank == 0, "no bank visit yet: nothing in bank")

    -- Posting an item takes it out of the bags: the open Market window redraws on BAG_UPDATE_DELAYED.
    local origUI = FP.MarketUI
    local redraws = 0
    FP.MarketUI = { Update = function() redraws = redraws + 1 end }
    fire("BAG_UPDATE_DELAYED")
    fails(redraws == 1, "BAG_UPDATE_DELAYED redraws the Market window, got " .. redraws)
    FP.MarketUI = origUI
end

-- 5c. Old prices: a dip seen 40 days ago is not a deal today, and M.Price flags/drops old data.
do
    for d = 44, 41, -1 do
        M.RecordItemSnapshot(7777, "Old Dip", 134400, 1, { 100000 }, 20, 4, nowT - d * DAY)
    end
    M.RecordItemSnapshot(7777, "Old Dip", 134400, 1, { 50000 }, 20, 4, nowT - 40 * DAY)
    local a = M.Analyze(7777)
    fails(a.stale and a.signal == "STALE", "40-day-old dip is flagged stale, got " .. tostring(a.signal))
    local r = M.Radar("old dip")
    fails(#r.deals == 0 and #r.drops == 0 and #r.rises == 0, "stale data never lists as a deal or mover")
    local p7, t7, stale7 = M.Price(7777)
    fails(p7 == 50000 and t7 == nowT - 40 * DAY and stale7 == true, "M.Price keeps the price but flags it stale")
    local pf, _, stalef = M.Price(13468)
    fails(pf == 630000 and stalef == false, "fresh price is not stale")
    M.RecordItemSnapshot(7778, "Ancient", 134400, 1, { 70000 }, 1, 1, nowT - 50 * DAY)
    fails(M.Price(7778) == nil, "a price older than the 45-day history window is ignored")
    local rdb = M.DB()
    rdb.items[7777], rdb.items[7778] = nil, nil
end

-- 5d. Outliers and resets. A full scan only sees each item's cheapest listing, so the signals
--     must not be fooled by one silly listing, a bought-out-and-relisted floor or vendor items.
do
    local function seed(id, name, lows, today, vol, lots)
        for i, lo in ipairs(lows) do
            M.RecordItemSnapshot(id, name, 134400, 1, { lo }, vol or 10, lots or 1, nowT - (#lows - i + 1) * DAY)
        end
        M.RecordItemSnapshot(id, name, 134400, 1, { today }, vol or 10, lots or 1, nowT)
        return M.Analyze(id)
    end
    -- One 55g day among 5s days doesn't make today's normal 5s a "-99%" drop (median baseline).
    local a = seed(9101, "Cat Figurine", { 500, 500, 550000, 500, 500 }, 500)
    fails(a.signal ~= "BUY" and a.pctVsAvg == 0, "one spiky day doesn't poison the baseline, got " .. a.signal .. " " .. a.pctVsAvg)
    -- 50s for days, then 42g in one scan: a reset, flagged SPIKE, not SELL.
    a = seed(9102, "Crimson Lotus", { 5000, 5000, 5000, 5000, 5000 }, 420000)
    fails(a.signal == "SPIKE" and a.advice:find("reset", 1, true), "a one-scan jump to 84x is a SPIKE, got " .. a.signal)
    -- Already up the day before and up a bit more today: a real rise, SELL.
    a = seed(9103, "Slow Climber", { 10000, 10000, 10000, 10000, 25000 }, 30000)
    fails(a.signal == "SELL", "a rise seen on two scans is SELL, got " .. a.signal)
    -- A vendor sells it for 25c: AH prices above that are noise.
    EZGGMarketDB.vendor = EZGGMarketDB.vendor or {}
    EZGGMarketDB.vendor[9104] = 25
    a = seed(9104, "Gustberry Juice", { 6600, 6600, 6600, 6600, 6600 }, 19000)
    fails(a.signal == "VENDOR" and a.advice:find("vendor", 1, true), "vendor items say so, got " .. a.signal)
    -- A floor that swings +-40% every day: -30% today is normal for it, not a deal.
    a = seed(9105, "Jumpy Boots", { 10000, 14000, 6000, 14000, 6000 }, 7000)
    fails(a.signal ~= "BUY" and a.swing == 40, "moves within the usual swing aren't BUY, got " .. a.signal .. " swing " .. tostring(a.swing))
    -- A drop seen in this scan only is still a BUY (it's buyable now) with a caution.
    a = seed(9106, "Sudden Dip", { 10000, 10000, 10000, 10000, 10000 }, 3000)
    fails(a.signal == "BUY" and a.advice:find("one cheap listing", 1, true), "a new drop is BUY with a caution, got " .. a.signal)
    -- 5s for days with one 62g reset in between, then one 1g lot: still a SPIKE. The earlier
    -- reset day mustn't make 1g look like an established price.
    a = seed(9107, "Reset Twice", { 500, 500, 628100, 500, 500, 500, 500 }, 10100)
    fails(a.signal == "SPIKE" and not a.advice:find("single listing", 1, true),
        "a jump after an earlier one-day reset is a SPIKE, got " .. a.signal .. ": " .. tostring(a.advice))
    -- ...and its 7-day typical price ignores that day, where the plain average doesn't.
    fails(a.med7 == 500 and a.avg7 > 50000, "7-day typical is the median daily low, got " .. tostring(a.med7))
    -- A rise seen twice says it's worth farming; one seen once says to sell, not farm.
    a = seed(9108, "Twice Up", { 10000, 10000, 10000, 10000, 15000 }, 15000, 10, 6)
    fails(a.signal == "SELL" and a.advice:find("worth farming", 1, true), "a held rise is worth farming, got " .. tostring(a.advice))
    a = seed(9109, "Once Up", { 10000, 10000, 10000, 10000, 10000 }, 15000, 10, 6)
    fails(a.signal == "SELL" and a.advice:find("before farming", 1, true), "a one-scan rise says sell, not farm, got " .. tostring(a.advice))
    -- One seller's price, even held for days, isn't a market to farm for.
    a = seed(9110, "Lone Seller", { 100, 100, 100, 100, 1300 }, 1300)
    fails(a.signal == "SELL" and a.advice:find("Limited price data", 1, true) and not a.advice:find("one seller", 1, true),
        "one browse result cannot establish seller count")

    fails(#M.Radar("Reset Twice", {hideSpikes=true}).all == 0, "hide spikes even in All")
    fails(#M.Radar("Sudden Dip", {signal="BUY",units=10,days=6,minMove=70,maxMove=70}).drops == 1, "inclusive filters")
    for _, filter in ipairs({{signal="SELL"}, {units=11}, {days=7}, {minMove=71}, {maxMove=69}}) do
        local filtered = M.Radar("Sudden Dip", filter)
        fails(#filtered.all + #filtered.deals + #filtered.drops == 0, "filters apply before categorization")
    end
    fails(not M.MatchesFilters({stale=true,pctVsAvg=0}, {fresh=true}), "exclude stale prices")
    fails(#M.Radar("Reset Twice").all == 1, "filters preserve history")

    local r = M.Radar()
    local pos = {}
    for i, x in ipairs(r.rises) do pos[x.id] = i end
    for _, x in ipairs(r.drops) do pos[x.id] = -1 end
    fails(pos[9101] == nil and pos[9104] == nil and pos[9105] == nil, "no fake movers from spiky days, vendor items or normal swings")
    fails(pos[9106] == -1, "the new drop is in Price Drops")
    fails(pos[9102] and pos[9103] and pos[13468] and pos[9102] > pos[9103] and pos[9102] > pos[13468],
        "a SPIKE lists below the real rises")
    for _, id in ipairs({ 9101, 9102, 9103, 9104, 9105, 9106 }) do M.DB().items[id] = nil end
    EZGGMarketDB.vendor[9104] = nil
end

-- 6. Full UI + Stock Chart build & render smoke test against REAL Theme.lua!
local function makeObj(kind, name)
    local o = { _shown = true, _w = 200, _h = 20, _text = "", _scripts = {} }
    function o:SetSize(w, h) self._w, self._h = w, h end
    function o:SetWidth(w) self._w = w end
    function o:SetHeight(h) self._h = h end
    function o:GetWidth() return self._w end
    function o:GetHeight() return self._h end
    function o:GetStringWidth() return #self._text * 6 end
    function o:GetStringHeight() return 14 end
    function o:SetPoint() end
    function o:SetAllPoints() end
    function o:ClearAllPoints() end
    function o:SetFrameStrata() end
    function o:SetFrameLevel() end
    function o:GetFrameLevel() return 1 end
    function o:SetClampedToScreen() end
    function o:SetMovable() end
    function o:EnableMouse() end
    function o:EnableMouseWheel() end
    function o:RegisterForDrag() end
    function o:RegisterForClicks() end
    function o:SetScript(ev, fn) self._scripts[ev] = fn end
    function o:HookScript(ev, fn) self._scripts[ev] = fn end
    function o:Show() self._shown = true end
    function o:Hide() self._shown = false end
    function o:SetShown(v) self._shown = v and true or false end
    function o:IsShown() return self._shown end
    function o:SetEnabled(v) self._enabled = v end
    function o:Enable() self._enabled = true end
    function o:Disable() self._enabled = false end
    function o:SetFontString(fs) self._fs = fs end
    function o:GetFontString() return self._fs end
    function o:SetFontObject() end
    function o:SetAutoFocus() end
    function o:SetTextInsets() end
    function o:SetNumeric() end
    function o:SetMaxLetters() end
    function o:ClearFocus() end
    function o:SetDesaturated() end
    function o:SetAlpha() end
    function o:SetColorTexture() end
    function o:SetTexture() end
    function o:SetTexCoord() end
    function o:SetVertexColor() end
    function o:SetText(t) self._text = tostring(t or "") end
    function o:GetText() return self._text end
    function o:SetTextColor() end
    function o:SetJustifyH() end
    function o:SetWordWrap() end
    function o:SetVerticalScroll(y) self.scroll = y end
    function o:GetVerticalScroll() return self.scroll or 0 end
    function o:SetScrollChild(c) self._child = c end
    function o:CreateTexture() return makeObj("Texture") end
    function o:CreateFontString() return makeObj("FontString") end
    if name then _G[name] = o end
    return o
end
_G.tinsert = table.insert
_G.UISpecialFrames = {}
_G.UIParent = makeObj("Frame", "UIParent")
local marketRows = {}
_G.CreateFrame = function(kind, name, parent)
    local frame = makeObj(kind, name)
    if kind == "Button" and EZGGMarketFrame and parent and parent == EZGGMarketFrame.sideBody then
        marketRows[#marketRows + 1] = frame
    end
    return frame
end

assert(loadfile(dir .. "/Theme.lua"))("EZGG", FP)
assert(loadfile(dir .. "/MarketUI.lua"))("EZGG", FP)
FP.MarketUI.Show(13466)
fails(_G.EZGGMarketFrame and _G.EZGGMarketFrame:IsShown(), "MarketUI + Stock Chart builds and opens cleanly")

local insight = EZGGMarketFrame.insight
fails(insight.hdr:GetText():find("Below average") and insight.sub:GetText():find("14 days"),
    "Market insight uses the same comparison as the drop badge")
FP.MarketUI.Show(13468)
fails(insight.hdr:GetText():find("Above average"), "Rising price agrees with the insight")
FP.MarketUI.Show(13466)

-- Typing in the search box filters through a short debounce, not once per keystroke.
do
    local search = _G.EZGGMarketFrame.search
    local onText = search and search._scripts and search._scripts.OnTextChanged
    fails(onText ~= nil, "search box has an OnTextChanged handler")
    local origSchedule, keys = FP.Schedule, {}
    FP.Schedule = function(_, key, _, fn) keys[#keys + 1] = key; fails(fn == FP.MarketUI.Update, "debounced call is UI.Update") end
    search:SetText("lot")
    onText(search)
    fails(#keys == 1 and keys[1] == "marketSearch", "search typing is debounced")
    FP.Schedule = origSchedule
    search:SetText("")
    onText(search)
end

-- 7. Modern C_AuctionHouse (WoW: Forever 1.60.1) full browse scan + docked Scan AH button (does NOT pop hub!)
do
    local w = EZGGMarketFrame
    local function click(k, mouse) local b = w.filters[k]; b._scripts.OnClick(b, mouse or "LeftButton") end
    click("toggle")
    click("steady")
    click("SELL")
    fails(EZGGMarketDB.filters.units == 5 and EZGGMarketDB.filters.signal == "SELL", "saved signal and preset")
    click("units", "RightButton")
    fails(EZGGMarketDB.filters.units == 2, "reverse supply cycle")
    w.search:SetText("Plaguebloom")
    w.search._scripts.OnTextChanged(w.search)
    fails(not w.hdr.marketItem and w.sideEmpty:IsShown(), "no stale detail on filtered empty state")
    FP.MarketUI.Show(13466)
    fails(w.hdr.marketItem == 13466 and EZGGMarketDB.filters.signal == "SELL", "Crafting links preserve filters")
    click("reset")
    fails(not EZGGMarketDB.filters and w.hdr.marketItem == 13466, "reset keeps search")
    local oldTip = GameTooltip
    GameTooltip = {
        SetOwner = function(t, f) t.owner = f end, IsOwned = function(t, f) return t.owner == f end,
        SetItemByID = function(t, id) t.item = id end, Show = function() end, Hide = function(t) t.owner = nil end,
    }
    w.hdr._scripts.OnEnter(w.hdr)
    fails(GameTooltip.item == 13466, "native tooltip for selected item")
    C_Item.GetItemInfo = function() return "Example", nil, 2, 35, 30, "Armor", "Mail", 1, "INVTYPE_CHEST" end
    fire("GET_ITEM_INFO_RECEIVED", 13466, true)
    fails(w.hdr.details:GetText():find("Mail") and w.hdr.details:GetText():find("Requires level 30"), "item cache refresh")
    w.hdr._scripts.OnLeave(w.hdr)
    C_Item.GetItemInfo = nil
    w.search:SetText("")
    w.search._scripts.OnTextChanged(w.search)
    click("toggle")
    for _, tab in ipairs(w.tabBtns) do
        if tab._tkey == "all" then tab._scripts.OnClick() end
    end
    local first
    for _, row in ipairs(marketRows) do if row.marketItem and row:IsShown() then first = row; break end end
    first._scripts.OnEnter(first)
    local oldID = GameTooltip.item
    w.sideScroll:SetVerticalScroll(39*4)
    w.sideDraw()
    fails(GameTooltip.item ~= oldID and GameTooltip.item == first.marketItem, "scroll refreshes a recycled item's tooltip")
    first._scripts.OnLeave(first)
    GameTooltip = oldTip
    w.tabBtns[1]._scripts.OnClick()
end
_G.EZGGMarketFrame:Hide()
_G.CanSendAuctionQuery = nil
_G.QueryAuctionItems = nil
_G.AuctionHouseFrame = makeObj("Frame", "AuctionHouseFrame")
_G.AuctionHouseFrame:Show()

local browseSent, moreRequested, hasFull, readyFlag = 0, 0, false, true
local batch1 = {
    { itemKey = { itemID = 13468 }, minPrice = 420000, totalQuantity = 5 }, -- Black Lotus 42g
}
local batch2 = {
    { itemKey = { itemID = 13464 }, minPrice = 8500, totalQuantity = 44 },  -- Golden Sansam 85s
}
local browseAll = batch1 -- GetBrowseResults() returns every page received so far
_G.C_AuctionHouse = {
    IsThrottledMessageSystemReady = function() return readyFlag end,
    SendBrowseQuery = function() browseSent = browseSent + 1 end,
    GetBrowseResults = function() return browseAll end,
    HasFullBrowseResults = function() return hasFull end,
    RequestMoreBrowseResults = function() moreRequested = moreRequested + 1 end,
    GetItemKeyInfo = function(k)
        if k.itemID == 13468 then return { itemName = "Black Lotus", iconFileID = 134224, quality = 2 } end
        if k.itemID == 13464 then return { itemName = "Golden Sansam", iconFileID = 134212, quality = 1 } end
    end,
}

fire("AUCTION_HOUSE_SHOW")
fails(M.IsAHOpen() and M.CanFullScan(), "Modern C_AuctionHouse enables Scan AH when AuctionHouseFrame is open")
local dock = _G.EZGGAHDock
fails(dock and dock:IsShown() and dock.scanBtn, "Docked EZGG Market | Scan AH bar attaches to AuctionHouseFrame")

-- Click docked Scan AH -> scans in place WITHOUT opening EZGGMarketFrame!
dock.scanBtn._scripts.OnClick(dock.scanBtn)
fails(browseSent == 1, "Clicking docked Scan AH starts C_AuctionHouse.SendBrowseQuery")
fails(not _G.EZGGMarketFrame:IsShown(), "Clicking docked Scan AH does NOT pop the Market Hub over the AH")
fails(dock.scanBtn:GetText():find("Scan", 1, true), "Docked Scan AH button shows scanning progress")

-- Batch 1 arrives while throttled -> waits for AUCTION_HOUSE_THROTTLED_SYSTEM_READY, then requests batch 2!
readyFlag = false
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
fails(moreRequested == 0 and M.ScanState().pendingMore == true, "Waits cleanly when AH throttle is busy")
readyFlag = true
fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
fails(moreRequested == 1, "Resumes RequestMoreBrowseResults automatically when throttle clears")

-- Batch 2 arrives through _ADDED and the client ALSO fires _UPDATED (full list re-read):
-- each page is counted once and "request more" is sent once per page.
browseAll = { batch1[1], batch2[1] }
fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", batch2)
fails(moreRequested == 2 and M.ScanState().active, "page 2 requests page 3 once")
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", batch2)
fails(moreRequested == 2, "duplicate page notices don't request more again, got " .. moreRequested)
fails(M.ScanState().cursor == 2, "duplicate page notices don't count items twice, got " .. tostring(M.ScanState().cursor))
-- The server reports everything is in: the next notice completes the full scan!
hasFull = true
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
fails(not M.ScanState().active, "Modern AH full scan completes cleanly on HasFullBrowseResults")
fails(M.Price(13468) == 420000 and M.Price(13464) == 8500, "Modern AH scan stores Black Lotus (42g) & Golden Sansam (85s)")
fails(M.GetRecord(13468).vol == 5 and M.GetRecord(13468).cnt == 1 and M.GetRecord(13464).vol == 44,
    "each listing is counted once in volume")

-- Passive browse capture (no scan running) redraws the Market window through a 0.3s debounce.
do
    local origSchedule, origUpdate = FP.Schedule, FP.MarketUI.Update
    local scheduledKeys, directUpdates = {}, 0
    FP.Schedule = function(_, key, delay) scheduledKeys[#scheduledKeys + 1] = key .. "@" .. delay end
    FP.MarketUI.Update = function() directUpdates = directUpdates + 1 end
    fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", batch2)
    fails(directUpdates == 0 and #scheduledKeys == 2 and scheduledKeys[1] == "marketUIUpdate@0.3",
        "browse capture schedules a debounced Market redraw instead of redrawing per event")
    FP.Schedule, FP.MarketUI.Update = origSchedule, origUpdate
end
fails(dock.scanBtn:GetText() == "Scan AH", "Docked Scan AH button resets to 'Scan AH' after scan finishes")

-- 7b. Selling: the scan waits while the Sell tab is open (posts and scan requests share the AH
--     request budget), and Blizzard's Sell tab survives a nil deposit from the Forever client.
do
    local sellShown = true
    local sellFrame = {
        IsVisible = function() return sellShown end,
        GetDepositAmount = function() return nil end, -- CalculateCommodityDeposit returned nil
    }
    local itemFrame = {
        IsVisible = function() return false end,
        GetDepositAmount = function() return 1250 end,
    }
    _G.AuctionHouseFrame.CommoditiesSellFrame = sellFrame
    _G.AuctionHouseFrame.ItemSellFrame = itemFrame
    local schedule, pending = FP.Schedule
    FP.Schedule = function(self, key, delay, fn)
        if key == "marketAuctionUI" then pending = pending or fn
        else schedule(self, key, delay, fn) end
    end
    fire("AUCTION_HOUSE_SHOW")
    fails(pending and sellFrame:GetDepositAmount() == nil, "leave sell frames alone while Blizzard opens bags")
    fire("AUCTION_HOUSE_CLOSED")
    pending()
    fails(sellFrame:GetDepositAmount() == nil, "closing before the next frame cancels pending setup")
    pending = nil
    fire("AUCTION_HOUSE_SHOW")
    FP.Schedule = schedule
    pending()
    fails(sellFrame:GetDepositAmount() == 0, "a nil deposit reads as 0, so GetMoney() >= deposit can't error")
    fails(itemFrame:GetDepositAmount() == 1250, "a real deposit passes through unchanged")
    fire("AUCTION_HOUSE_SHOW")
    fails(sellFrame:GetDepositAmount() == 0, "guard is installed once (re-showing the AH doesn't wrap it again)")

    hasFull = false
    local sent0, more0 = browseSent, moreRequested
    printed = {}
    fails(M.StartFullScan() == true, "scan can start with the Sell tab open")
    fails(browseSent == sent0 and M.ScanState().pendingStart, "scan sends nothing while you're on the Sell tab")
    local note = false
    for _, m in ipairs(printed) do if m:find("paused", 1, true) then note = true end end
    fails(note, "the player is told the scan is paused while selling")
    fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY") -- e.g. after your own post goes through
    fails(browseSent == sent0, "the throttle clearing doesn't make the scan jump in between your posts")
    sellShown = false
    fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
    fails(browseSent == sent0 + 1, "leaving the Sell tab resumes the scan")
    sellShown = true
    fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", { { itemKey = { itemID = 14047 }, minPrice = 1300, totalQuantity = 20 } })
    fails(moreRequested == more0 and M.ScanState().pendingMore, "back on the Sell tab: the next page waits too")
    M.CancelScan()
    _G.AuctionHouseFrame.CommoditiesSellFrame = nil
    _G.AuctionHouseFrame.ItemSellFrame = nil
end

-- A failed page is retried once. If still interrupted, keep partial prices
-- but never advertise a complete scan or replace its timestamp and totals.
do
    local realTimer, retry = _G.C_Timer
    _G.C_Timer = { After = function(_, fn) retry = fn end }
    local db = M.DB()
    local full, total, scans = db.lastFullScan, db.lastScanTotal, db.scanCount
    nowT = nowT + 10
    hasFull = false
    M.StartFullScan()
    fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", batch1)
    local requested = moreRequested
    fire("AUCTION_HOUSE_BROWSE_FAILURE")
    fails(M.ScanState().active and retry, "retry on partial browse failure")
    retry()
    fails(moreRequested == requested + 1, "next page requested again")
    fire("AUCTION_HOUSE_BROWSE_FAILURE")
    fails(not M.ScanState().active and db.partialScan and M.GetRecord(13468).last == nowT,
        "partial scan saves the item and warns")
    fails(db.lastFullScan == full and db.lastScanTotal == total and db.scanCount == scans,
        "partial results leave last complete scan intact")
    M.StartFullScan()
    fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", batch1)
    fire("AUCTION_HOUSE_BROWSE_FAILURE")
    retry()
    hasFull = true
    fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    retry() -- the timeout for the retried page must leave the completed scan alone
    fails(not db.partialScan and db.lastFullScan == nowT and db.scanCount == scans + 1,
        "next full scan clears the warning")
    _G.C_Timer = realTimer
end

-- 8. Built-in AH Shopping List: Crafting Queue mats + Custom items + 1-click AH Search & Qty Prefill + Auto-Checkoff!
FP.Goals = {
    Shopping = function()
        return {
            { id = 13468, name = "Black Lotus", need = 2, have = 0, short = 2, source = "ah", fromBank = 0 },
            { id = 13464, name = "Golden Sansam", need = 10, have = 4, short = 6, source = "ah", fromBank = 2 },
            { id = 18256, name = "Imbued Vial", need = 2, have = 0, short = 2, source = "vendor", fromBank = 0 }, -- vendor skipped!
        }
    end,
}
M.AddShopItem("Major Mana Potion", 5, 13444)
local sRows, sRemain, sEst = M.ShoppingItems()
fails(#sRows == 4 and sRemain == 4, "ShoppingItems includes all Craft mats (AH first, vendor underneath) + Custom items")
fails(sRows[4] and sRows[4].id == 18256 and sRows[4].isVendor == true, "Vendor-tagged craft mat sorts cleanly after AH/custom items")
fails(sEst == (420000 * 2 + 8500 * 6), "ShoppingItems estimates AH gold cost from non-vendor live Market prices")

-- Open docked Shopping List drawer and click a crafting mat -> jumps AH to item & prefills exact qty!
local selectedItemKey, prefilledQty = nil, nil
_G.AuctionHouseFrame.SelectBrowseResult = function(_, rowData)
    selectedItemKey = rowData and rowData.itemKey
end
_G.AuctionHouseFrame.CommoditiesBuyFrame = makeObj("Frame")
_G.AuctionHouseFrame.CommoditiesBuyFrame:Show()
_G.AuctionHouseFrame.CommoditiesBuyFrame.BuyDisplay = {
    QuantityInput = {
        SetQuantity = function(_, q) prefilledQty = q end,
    },
}
_G.C_AuctionHouse.MakeItemKey = function(id) return { itemID = id, itemLevel = 0, itemSuffix = 0 } end
local purchaseHooks = {}
_G.hooksecurefunc = function(tbl, fnName, cb)
    local orig = tbl[fnName]
    tbl[fnName] = function(...)
        if orig then orig(...) end
        cb(...)
    end
end
-- Simulate live commodity results arriving -> Quick Buy quotes exact total, Start -> Price Updated -> Confirm buys!
local startBuyCalls, confirmBuyCalls = 0, 0
_G.C_AuctionHouse.GetNumCommoditySearchResults = function(id) return id == 13468 and 2 or 0 end
_G.C_AuctionHouse.GetCommoditySearchResultsQuantity = function(id) return id == 13468 and 5 or 0 end
_G.C_AuctionHouse.GetCommoditySearchResultInfo = function(id, idx)
    if id == 13468 and idx == 1 then return { unitPrice = 400000, quantity = 1 } end
    if id == 13468 and idx == 2 then return { unitPrice = 420000, quantity = 4 } end
end
_G.C_AuctionHouse.StartCommoditiesPurchase = function() startBuyCalls = startBuyCalls + 1 end
_G.C_AuctionHouse.ConfirmCommoditiesPurchase = function() confirmBuyCalls = confirmBuyCalls + 1 end

-- An item the game has no AH info for yet: SelectBrowseResult would do nothing, so EZGG searches
-- itself, then opens the item in the AH window when ITEM_KEY_ITEM_INFO_RECEIVED arrives.
local searched
_G.C_AuctionHouse.SendSearchQuery = function(key) searched = key end
selectedItemKey = nil
fails(M.SearchOnAH({ id = 13444, name = "Major Mana Potion", need = 5 }), "search starts without AH item info")
fails(searched and searched.itemID == 13444 and selectedItemKey == nil, "searches directly while the AH window can't open it yet")
fire("ITEM_KEY_ITEM_INFO_RECEIVED", 13443)
fails(selectedItemKey == nil, "another item's info doesn't open anything")
fire("ITEM_KEY_ITEM_INFO_RECEIVED", 13444)
fails(selectedItemKey and selectedItemKey.itemID == 13444, "opens the item in the AH window once its info arrives")
M.CancelQuickBuy()
_G.C_AuctionHouse.SendSearchQuery = nil
selectedItemKey = nil

fire("AUCTION_HOUSE_SHOW")
fails(_G.EZGGShopDrawer and _G.EZGGShopDrawer:IsShown(), "Shopping Drawer auto-opens on AH show when items are needed")
fails(dock.shopBtn and dock.shopBtn:GetText() == "Shop (4)", "Dock Shop pill shows live remaining count: Shop (4)")

-- Click "Next Item ->" -> jumps AH to Black Lotus, prefills qty=2, AND quotes 40g + 42g = 82g on Quick Buy!
_G.EZGGShopDrawer.nextBtn._scripts.OnClick(_G.EZGGShopDrawer.nextBtn)
fails(selectedItemKey and selectedItemKey.itemID == 13468, "1-click Next Item jumps AuctionHouseFrame straight to Black Lotus")
fails(prefilledQty == 2, "1-click automatically prefills exact remaining quantity (2) into Blizzard's Commodity Buy box!")
fails(M.QuickBuyState().stage == "ready" and M.QuickBuyState().totalPrice == 820000,
    "Quick Buy quotes exact multi-lot total (40g + 42g = 82g) for 2 Black Lotus")

-- A synchronous auction API failure must leave the drawer usable.
local realStart = C_AuctionHouse.StartCommoditiesPurchase
C_AuctionHouse.StartCommoditiesPurchase = function() error("unavailable") end
fails(not M.ExecuteQuickBuyClick() and M.QuickBuyState().stage == "idle", "Start exception resets lock")
C_AuctionHouse.StartCommoditiesPurchase = realStart
_G.EZGGShopDrawer.nextBtn._scripts.OnClick(_G.EZGGShopDrawer.nextBtn)

-- Click Quick Buy ("Buy x2") -> StartCommoditiesPurchase -> COMMODITY_PRICE_UPDATED -> Click CONFIRM -> Purchased!
_G.EZGGShopDrawer.buyBtn._scripts.OnClick(_G.EZGGShopDrawer.buyBtn)
fails(startBuyCalls == 1 and M.QuickBuyState().stage == "locking", "Quick Buy click 1 locks live price via StartCommoditiesPurchase")
fire("COMMODITY_PRICE_UPDATED", 505000, 1009999)
fails(_G.EZGGShopDrawer.buyBtn:GetText():find("100|r|T.-GoldIcon.-99|r|T.-SilverIcon.-99|r|T.-CopperIcon"), "Confirmation includes every coin")
fails(M.QuickBuyState().stage == "confirm" and _G.EZGGShopDrawer.buyBtn:GetText():find("CONFIRM x2", 1, true),
    "Price lock flips Quick Buy button to glowing gold CONFIRM x2")
-- The second half of a double-click (same instant as the price lock) must not confirm an unseen total.
_G.EZGGShopDrawer.buyBtn._scripts.OnClick(_G.EZGGShopDrawer.buyBtn)
fails(confirmBuyCalls == 0, "A click right as the price locks is ignored (no double-click confirm)")
nowGT = nowGT + 1
_G.EZGGShopDrawer.buyBtn._scripts.OnClick(_G.EZGGShopDrawer.buyBtn)
fails(confirmBuyCalls == 1 and M.QuickBuyState().stage == "pending", "Waiting for server")
fails(not M.ExecuteQuickBuyClick() and confirmBuyCalls == 1, "Double confirm blocked")
fails(not M.SearchOnAH({id=13468}), "Other searches cannot replace pending purchase")
fire("COMMODITY_PURCHASE_FAILED")
fails(M.QuickBuyState().stage == "ready", "Failure requires a new price lock")
M.ExecuteQuickBuyClick()
fire("COMMODITY_PRICE_UPDATED", 410000, 820000)
nowGT = nowGT + 1
M.ExecuteQuickBuyClick()
fails(confirmBuyCalls == 2, "Can confirm again after failure and fresh quote")
fire("COMMODITY_PURCHASE_SUCCEEDED")
local _, sRemainAfter = M.ShoppingItems()
fails(sRemainAfter == 3, "Buying 2 Black Lotus immediately checks it off as Bought (in mail) -> 3 items remaining!")
fails(dock.shopBtn:GetText() == "Shop (3)", "Dock Shop pill immediately updates to Shop (3)")

-- Per-stack (item) listings, the way Forever sells many Classic trade goods: no commodity
-- results ever come, ITEM_SEARCH_RESULTS_UPDATED does. Quick Buy offers the cheapest stack
-- per unit (never your own), buys it with PlaceBid on a second click, then the next one.
do
    local timers = {}
    local realTimer = _G.C_Timer
    _G.C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
    local stacks = {
        { auctionID = 501, quantity = 5, buyoutAmount = 50000 },                            -- 1g each
        { auctionID = 502, quantity = 20, buyoutAmount = 160000, containsOwnerItem = true }, -- yours: skip
        { auctionID = 503, quantity = 3, buyoutAmount = 27000 },                            -- 90s each: best
        { auctionID = 504, quantity = 1, bidAmount = 100 },                                 -- bid only: skip
    }
    local loaded = false
    C_AuctionHouse.GetNumItemSearchResults = function(key) return (loaded and key.itemID == 13464) and #stacks or 0 end
    C_AuctionHouse.GetItemSearchResultInfo = function(_, i) return stacks[i] end
    local bids, refreshes = {}, 0
    C_AuctionHouse.PlaceBid = function(id, amount) bids[#bids + 1] = { id, amount } end
    C_AuctionHouse.RefreshItemSearchResults = function() refreshes = refreshes + 1 end

    local drawer = _G.EZGGShopDrawer
    drawer.nextBtn._scripts.OnClick(drawer.nextBtn)
    local qb = M.QuickBuyState()
    fails(qb.id == 13464 and qb.stage == "searching", "Next Item moves on to Golden Sansam, got " .. tostring(qb.id))
    local want = qb.wantQty
    fails(want >= 4, "Golden Sansam still needs at least 4, got " .. tostring(want))

    -- No results within 6 seconds: the button says so instead of "Searching AH..." forever.
    timers[#timers]()
    fails(qb.stage == "noquote" and drawer.buyBtn:GetText():find("No price", 1, true), "a search with no answer stops saying Searching")

    loaded = true
    fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 13464, itemLevel = 0 })
    fails(qb.kind == "item" and qb.stage == "ready" and qb.auctionID == 503 and qb.buyQty == 3 and qb.totalPrice == 27000,
        "the cheapest stack per unit is offered (not yours, not bid-only), got " .. tostring(qb.auctionID))
    fails(drawer.buyBtn:GetText():find("Buy stack of 3", 1, true), "button names the stack: " .. drawer.buyBtn:GetText())
    drawer.buyBtn._scripts.OnClick(drawer.buyBtn)
    fails(qb.stage == "confirm" and drawer.buyBtn:GetText():find("CONFIRM stack of 3", 1, true) and #bids == 0,
        "click 1 asks to confirm, buys nothing yet")
    drawer.buyBtn._scripts.OnClick(drawer.buyBtn)
    fails(#bids == 0, "a double-click doesn't confirm")
    nowGT = nowGT + 1
    drawer.buyBtn._scripts.OnClick(drawer.buyBtn)
    fails(#bids == 1 and bids[1][1] == 503 and bids[1][2] == 27000 and qb.stage == "pending", "click 2 buys out the stack")

    -- Bought: counted, and the next stack is fetched while more are needed.
    table.remove(stacks, 3)
    fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 503)
    fails(qb.wantQty == want - 3 and qb.stage == "searching" and refreshes == 1, "after a stack, the next one is fetched")
    fails(printed[#printed]:find("Bought 3x", 1, true), "the purchase is reported")
    fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 13464, itemLevel = 0 })
    fails(qb.stage == "ready" and qb.auctionID == 501, "next cheapest stack offered")

    -- The AH refuses (sold to someone else): look again rather than sit stuck.
    drawer.buyBtn._scripts.OnClick(drawer.buyBtn)
    nowGT = nowGT + 1
    drawer.buyBtn._scripts.OnClick(drawer.buyBtn)
    fails(#bids == 2 and qb.stage == "pending", "second stack bought")
    fire("AUCTION_HOUSE_SHOW_ERROR", 1)
    fails(qb.stage == "searching" and refreshes == 2, "a refused buyout searches again")
    -- Results for another item don't touch this one.
    fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 999 })
    fails(qb.stage == "searching", "other items' results are ignored")

    M.CancelQuickBuy()
    _G.C_Timer = realTimer
end

-- Price history pruning: stale candles and items unseen for 45+ days are dropped; watched items stay.
do
    local rdb, root = M.DB()
    local DAY = 86400
    rdb.items[1] = { last = nowT - 60 * DAY, hist = { { d = math.floor((nowT - 60 * DAY) / DAY) } } }
    rdb.items[2] = { last = nowT - 60 * DAY, hist = {} }
    root.watch[2] = true
    rdb.items[3] = { last = nowT, hist = { { d = math.floor((nowT - 50 * DAY) / DAY) }, { d = math.floor(nowT / DAY) } } }
    M.PruneHistory(nowT)
    fails(rdb.items[1] == nil, "item unseen for 60 days is pruned")
    fails(rdb.items[2] ~= nil, "watched item is kept")
    fails(rdb.items[3] and #rdb.items[3].hist == 1, "50-day-old candle trimmed, today's kept")
    root.watch[2] = nil
end

-- 10. Neutral Auction House (Booty Bay, Gadgetzan, Everlook): its own prices and a 15% cut.
do
    fire("AUCTION_HOUSE_CLOSED")
    local sub, zone = "", "Orgrimmar"
    _G.GetSubZoneText = function() return sub end
    _G.GetRealZoneText = function() return zone end
    fails(M.DetectHouse() == "Horde", "Orgrimmar's AH is the Horde house")
    sub = "Booty Bay"
    fails(M.DetectHouse() == "Neutral", "Booty Bay's AH is neutral")
    sub, zone = "", "Tanaris"
    fails(M.DetectHouse() == "Neutral", "An AH in Tanaris (Gadgetzan) is neutral")
    zone = "Somewhere"
    local oldMap = _G.C_Map
    _G.C_Map = {
        GetBestMapForUnit = function() return 9001 end,
        GetMapInfo = function(m) if m == 9001 then return { name = "Frostsaber Rock", parentMapID = 1452 } end end,
    }
    fails(M.DetectHouse() == "Neutral", "A map inside Winterspring (Everlook) is neutral")
    _G.C_Map = oldMap

    local hordeRune = M.Price(14047)
    fails(hordeRune and M.House() == "Horde" and M.AHCut() == 0.05, "Horde house by default, 5% cut")

    sub, zone = "Gadgetzan", "Tanaris"
    printed = {}
    fire("AUCTION_HOUSE_SHOW")
    fails(M.House() == "Neutral" and M.IsHouseLocked() and M.AHCut() == 0.15, "At Gadgetzan: Neutral house, 15% cut")
    fails(printed[1] and printed[1]:find("Neutral Auction House", 1, true), "Chat says the neutral AH is kept apart")
    fails(M.Price(14047) == nil, "The neutral house starts without the Horde house's prices")
    M.RecordItemSnapshot(14047, "Runecloth", 132903, 1, { 2500 }, 30, 3, nowT)
    fails(M.Price(14047) == 2500, "Neutral scan saves a neutral price")
    fails(M.Price(14047, "Horde") == hordeRune, "Neutral scan leaves the Horde price alone")
    fails(M.SetViewNeutral(false) == false and M.House() == "Neutral", "Can't switch houses while one is open")
    fire("AUCTION_HOUSE_CLOSED")
    fails(M.House() == "Horde" and M.Price(14047) == hordeRune, "Closing the AH goes back to the Horde house")
    fails(M.SetViewNeutral(true) and M.House() == "Neutral" and M.Price(14047) == 2500, "Pick the neutral house while no AH is open")
    fails(M.HouseName() == "Neutral AH" and M.HouseName("Horde") == "Horde AH" and M.OtherHouse() == "Horde", "House names")

    -- Item tooltips show the house you're looking at, plus the other one when EZGG has its price.
    local cb
    _G.Enum = _G.Enum or {}
    _G.Enum.TooltipDataType = { Item = 0 }
    _G.TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) cb = fn end }
    fire("PLAYER_LOGIN")
    local tt = { lines = {} }
    function tt:AddDoubleLine(l, r)
        if l:find(" AH") then fails(r:find("Icon:"), "Auction prices occupy the right column") end
        self.lines[#self.lines + 1] = l
    end
    cb(tt, { id = 14047 })
    fails(tt.lines[1]:find("EZGG") and tt.lines[2]:find("Neutral AH"), "Tooltip names the neutral house under EZGG")
    fails(tt.lines[3]:find("Horde AH"), "Tooltip adds the Horde house's price")
    M.SetViewNeutral(false)
    tt.lines = {}
    cb(tt, { id = 14047 })
    fails(tt.lines[2]:find("Horde AH") and tt.lines[3]:find("Neutral AH"), "From the Horde house: neutral price second")
    tt.lines = {}
    cb(tt, { id = 13466 })
    fails(#tt.lines == 2, "Header and one quote when the other house has no price")
    tt.lines = {}
    cb(tt, { id = 99999999 })
    fails(#tt.lines == 0, "No empty market header")
    _G.TooltipDataProcessor = nil
    sub, zone = "", "Orgrimmar"
end

-- Several scans a day: hourly points (latest in the hour wins, 48 hours kept) and
-- today's candle keeps the day's low plus the latest scan.
do
    local id = 990001
    local t0 = 1699923600 -- 01:00 UTC, so all three scans share a day
    M.RecordItemSnapshot(id, "Hourly Test", 1, 1, { 500 }, 3, 1, t0)
    M.RecordItemSnapshot(id, "Hourly Test", 1, 1, { 450 }, 3, 1, t0 + 600)
    M.RecordItemSnapshot(id, "Hourly Test", 1, 1, { 700 }, 2, 1, t0 + 3600)
    local rec = M.GetRecord(id)
    fails(#rec.hr == 2, "two hours scanned give two hourly points, got " .. #rec.hr)
    fails(rec.hr[1].lo == 450, "the later scan in the same hour wins")
    fails(rec.hr[2].lo == 700, "next hour is its own point")
    local c = rec.hist[#rec.hist]
    fails(c.lo == 450 and c.last == 700, "day keeps its low (450) and the latest scan (700)")
    M.RecordItemSnapshot(id, "Hourly Test", 1, 1, { 650 }, 2, 1, t0 + 3 * 86400)
    fails(#rec.hr == 1 and rec.hr[1].lo == 650, "hourly points older than 48 hours are dropped")
    rec.hr[1].t = t0
    M.PruneHistory(t0 + 3 * 86400)
    fails(rec.hr == nil, "login prune clears expired hourly points")
    M.DB().items[id] = nil
end

-- Farming ranks even cheap cloth. Keep known vendor and crafted inputs out,
-- and don't put one-scan spikes or old quotes ahead of normal rises.
do
    local library = { GetRecipes = function() return {
        {craftedItemId=9998, reagents={[2589]=2, [2592]=2, [8167]=1, [9999]=1}},
        {craftedItemId=9997, reagents={[9998]=2, [9996]=1, [9995]=1, [9994]=1, [9993]=1, [9992]=1}},
    } end }
    FP.Crafting = {Lib=function() return library end}
    FP.Profit = {LOOKUP_PROFS={{id=197}}}
    local items = {}
    local function item(id, price, pct, qty)
        local a = {id=id, name=tostring(id), curMin=price, pctVsAvg=pct, baselineDays=14, volNow=qty}
        items[#items+1] = a
        return a
    end
    item(2589,25,25,400)
    item(2592,160,5,200)
    item(8167,285,-27,100)
    item(9999,500,100,100).vendor=100
    item(9998,999,300,100)
    item(9996,900,400,100).signal="SPIKE"
    item(9995,1000,99,100).stale=true
    item(9994,1500,85,1)
    item(9993,130,0,6)
    item(9992,190,12,60).baselineDays=30
    local first = {top=2589, change=9996, name=2589, price=9994, cheap=2589, value=9994, supply=2589, scarce=9994}
    for order, expected in pairs(first) do
        local up = M.FarmList(items,"up",order)
        local down = M.FarmList(items,"down",order)
        local all = M.FarmList(items,"all",order)
        fails(#up==4 and up[1].id==expected, "rise sort " .. order)
        for _,a in ipairs(up) do fails(M.MaterialMove(a)>0, "positive only " .. order) end
        fails(#down==1 and down[1].id==8167, "drops only include Turtle Scale " .. order)
        fails(#all==8, "flat, stale and missing history are available under All mats " .. order)
    end
    fails(M.FarmList(items,"all","value")[8].id==9995, "no estimated proceeds for stale quotes")
    fails(#M.FarmList({items[1]},"down")==0, "no fallback to opposite moves")
    fails(not M.MaterialMove({baselineDays=30,pctVsAvg=88}), "no comparison without earlier recent observations")
    fails(M.FarmValue(285)==5415, "20 at 2s85c after 5% cut")
    M.SetViewNeutral(true)
    fails(M.FarmValue(285)==4845, "20 at 2s85c after neutral cut")
    M.SetViewNeutral(false)
    _G.EZGGCollectedDB={npcs={{n="Bandit",drops={[2589]=4},s={[1]={}}}},maps={{name="Test zone"}}}
    fails(M.FarmSource(2589):find("Bandit in Test zone"), "show an observed material source")
end

print("OK market")
