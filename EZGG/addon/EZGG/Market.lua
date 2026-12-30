-- EZGG: Auction House Scanner, Price/Volume History & Market Analytics (/ezgg market)
-- Scans WoW: Forever's Auction House (fast GetAll full scan + passive browse capture),
-- tracks 45-day daily price & supply volume history per item in EZGGMarketDB,
-- surfaces Buy Low deals & Sell High bag opportunities, and supplies live AH prices
-- to Crafting Goals, Shopping Lists, and Tooltips without requiring Auctionator.
local _, FP = ...
local M = {}
FP.Market = M

local MAX_HISTORY_DAYS = 45
local DAY_SEC = 86400
local HOUR_SEC = 3600
local HOURLY_KEEP_SEC = 2 * DAY_SEC -- hourly points (several scans a day) are kept this long
local PROCESS_BATCH_SIZE = 450 -- chunk size per frame so 25k auctions never freeze the client
local STALE_DAYS = 7           -- prices last seen longer ago than this never raise Buy/Sell signals
-- Signals. A full scan only sees each item's cheapest listing, and on a thin AH that floor
-- jumps around every day as single listings sell. So a move must beat both a fixed threshold
-- and twice the item's own usual day-to-day swing, and the baseline is the MEDIAN of past
-- days so one silly listing (a 200g grey, a 1c dump) can't drag it for two weeks.
local BUY_PCT, SELL_PCT = 22, 20 -- minimum % below / above the baseline for Buy / Sell
local MOVER_PCT = 10             -- minimum % move for the Movers list
local SPIKE_PCT = 100            -- doubled vs the baseline AND at least twice any earlier day's
                                 -- low is a SPIKE: usually the cheap ones were bought out and
                                 -- relisted high (a reset), not a real rise
local MAIL_KEEP_SEC = 30 * DAY_SEC -- AH mail is deleted after 30 days: forget undelivered purchases then
local MAIL_GRACE_SEC = 120     -- a purchase this new may not have reached the inbox yet

-- Cached M.Analyze results: [itemID] = { rec = record, day = day computed, a = analysis }.
-- Dropped when the item's record changes (RecordItemSnapshot / PruneHistory) or the day rolls over.
local analyzeCache = {}

local scanState = {
    active       = false,
    mode         = nil,    -- "modern" | "full" | "watch"
    stage        = "idle", -- "idle" | "querying" | "processing"
    cursor       = 0,
    total        = 0,
    batches      = 0,
    pendingStart = false,
    pendingMore  = false,
    agg          = nil,    -- [itemID] = { name, icon, q, prices={}, vol=0, cnt=0 }
    watchList    = nil,
    watchIdx     = 0,
    startedAt    = 0,
}

local ahOpen = false

local function isModernAH()
    return C_AuctionHouse and C_AuctionHouse.SendBrowseQuery and C_AuctionHouse.GetBrowseResults and true or false
end

---------------------------------------------------------------------------
-- SavedVariables & Realm Helpers (Account-Wide EZGGMarketDB)
---------------------------------------------------------------------------
local function currentDay(ts)
    return math.floor(((ts or (time and time()) or 0) / DAY_SEC))
end

---------------------------------------------------------------------------
-- Which Auction House. Booty Bay, Gadgetzan and Everlook share one neutral house between
-- the factions, with its own prices and a 15% cut (5% at your faction's house). Each house
-- keeps its own prices: "<realm>-Horde", "<realm>-Alliance", "<realm>-Neutral", where realm
-- is the ruleset on WoW: Forever ("PvE-Horde", see FP.Realm).
-- While an AH is open everything uses that house; otherwise the one you picked in the
-- Market window (your faction's by default).
---------------------------------------------------------------------------
local NEUTRAL = "Neutral"
local NEUTRAL_TOWNS = { ["Booty Bay"] = true, ["Gadgetzan"] = true, ["Everlook"] = true }
-- Those towns' zones have no faction Auction House, so the zone is enough.
local NEUTRAL_MAPS = { [1434] = true, [1446] = true, [1452] = true, [210] = true }  -- Stranglethorn, Tanaris, Winterspring, Cape of Stranglethorn
local NEUTRAL_ZONES = { ["Stranglethorn Vale"] = true, ["The Cape of Stranglethorn"] = true,
                        ["Tanaris"] = true, ["Winterspring"] = true }
local CUT = { faction = 0.05, neutral = 0.15 }
local openHouse   -- the house of the AH that's open, nil when none is

local function playerFaction()
    local f = UnitFactionGroup and UnitFactionGroup("player")
    return (f == "Alliance" or f == "Horde") and f or "Horde"
end

-- "Neutral" when you're at a neutral Auction House, otherwise your faction.
function M.DetectHouse()
    local sub = GetSubZoneText and GetSubZoneText()
    if sub and NEUTRAL_TOWNS[sub] then return NEUTRAL end
    local zone = GetRealZoneText and GetRealZoneText()
    if zone and NEUTRAL_ZONES[zone] then return NEUTRAL end
    local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    for _ = 1, 4 do
        if not map or map == 0 then break end
        if NEUTRAL_MAPS[map] then return NEUTRAL end
        local info = C_Map.GetMapInfo and C_Map.GetMapInfo(map)
        if not info then break end
        if info.name and (NEUTRAL_TOWNS[info.name] or NEUTRAL_ZONES[info.name]) then return NEUTRAL end
        map = info.parentMapID
    end
    return playerFaction()
end

-- The house EZGG shows prices for right now.
function M.House()
    if openHouse then return openHouse end
    return (EZGGMarketDB and EZGGMarketDB.viewNeutral) and NEUTRAL or playerFaction()
end

function M.IsNeutral(house) return (house or M.House()) == NEUTRAL end
function M.HouseName(house)
    house = house or M.House()
    return house == NEUTRAL and "Neutral AH" or (house .. " AH")
end
-- The other house to compare with: Neutral from a faction house and the other way round.
function M.OtherHouse(house)
    return M.IsNeutral(house) and playerFaction() or NEUTRAL
end
-- What the house keeps of a sale.
function M.AHCut(house) return M.IsNeutral(house) and CUT.neutral or CUT.faction end
function M.IsHouseLocked() return openHouse ~= nil end

-- Pick the house to look at while no AH is open. Returns false while one is open.
function M.SetViewNeutral(on)
    if openHouse then return false end
    EZGGMarketDB = EZGGMarketDB or {}
    EZGGMarketDB.viewNeutral = on and true or nil
    return true
end

local function realm()
    if FP.Realm then return FP.Realm() end
    return (GetRealmName and GetRealmName()) or "Forever"
end
local function realmKey(house) return realm() .. "-" .. (house or M.House()) end

-- Up to 0.3.49 the ruleset wasn't in the key ("-Horde") and the shopping list was one for the
-- whole account. That data goes to the ruleset (the list: and faction) you're on now.
local function adoptOldData(root)
    local r = realm()
    if r == "" or (IsLoggedIn and not IsLoggedIn()) then return end
    for _, house in ipairs({ "Horde", "Alliance", NEUTRAL }) do
        local old = root.realms["-" .. house]
        if old then
            local key = r .. "-" .. house
            local new = root.realms[key]
            if not (new and new.items and next(new.items)) then root.realms[key] = old end
            root.realms["-" .. house] = nil
        end
    end
end

-- The house's price table (default: the house shown now) and the account-wide root.
function M.DB(house)
    EZGGMarketDB = EZGGMarketDB or {}
    EZGGMarketDB.version = 1
    EZGGMarketDB.realms = EZGGMarketDB.realms or {}
    EZGGMarketDB.watch = EZGGMarketDB.watch or {}
    if EZGGMarketDB.realms["-Horde"] or EZGGMarketDB.realms["-Alliance"] or EZGGMarketDB.realms["-Neutral"] then
        adoptOldData(EZGGMarketDB)
    end
    if EZGGMarketDB.tooltips == nil then EZGGMarketDB.tooltips = true end
    local rk = realmKey(house)
    local rdb = EZGGMarketDB.realms[rk]
    if not rdb then
        rdb = { items = {}, lastFullScan = 0, scanCount = 0 }
        EZGGMarketDB.realms[rk] = rdb
    end
    rdb.items = rdb.items or {}
    return rdb, EZGGMarketDB
end

-- Your own shopping list, shared by your characters of this ruleset and faction (the ones
-- that can use the same Auction House and mail each other).
function M.Shop()
    local _, root = M.DB()
    root.shops = root.shops or {}
    local key = realmKey(playerFaction())
    local list = root.shops[key]
    if not list then
        list = {}
        root.shops[key] = list
    end
    if root.shop then
        for _, c in ipairs(root.shop) do list[#list + 1] = c end
        root.shop = nil
    end
    return list
end

function M.IsAHOpen()
    if ahOpen then return true end
    if _G.AuctionHouseFrame and _G.AuctionHouseFrame.IsShown and _G.AuctionHouseFrame:IsShown() then
        return true
    end
    if _G.AuctionFrame and _G.AuctionFrame.IsShown and _G.AuctionFrame:IsShown() then
        return true
    end
    return false
end

function M.ScanState()
    return scanState
end

---------------------------------------------------------------------------
-- Currency Formatting
---------------------------------------------------------------------------
-- Inline Blizzard coins keep market rows compact and preserve the colored numbers.
local GOLD = "|cffffd240%d|r|TInterface\\MoneyFrame\\UI-GoldIcon:11:11|t"
local SILVER = "|cffc8d2de%d|r|TInterface\\MoneyFrame\\UI-SilverIcon:11:11|t"
local COPPER = "|cffd68c54%d|r|TInterface\\MoneyFrame\\UI-CopperIcon:11:11|t"

function M.FormatGold(copper, compact)
    copper = math.floor(tonumber(copper) or 0)
    if copper <= 0 then return "|cff7c8594--|r" end
    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    local c = copper % 100
    if g > 0 then
        if s > 0 and not (compact and g >= 100) then
            return string.format(GOLD .. " " .. SILVER, g, s)
        end
        return string.format(GOLD, g)
    elseif s > 0 then
        if c > 0 and not compact then
            return string.format(SILVER .. " " .. COPPER, s, c)
        end
        return string.format(SILVER, s)
    end
    return string.format(COPPER, c)
end

function M.FormatAge(ts)
    if not (ts and ts > 0) then return "never" end
    local nowT = (time and time()) or ts
    local diff = math.max(0, nowT - ts)
    if diff < 60 then return "just now" end
    if diff < 3600 then return math.floor(diff / 60) .. "m ago" end
    if diff < 86400 then return math.floor(diff / 3600) .. "h ago" end
    return math.floor(diff / 86400) .. "d ago"
end

---------------------------------------------------------------------------
-- Recording & Daily History Candles
---------------------------------------------------------------------------
local function medianOf(sorted)
    local n = #sorted
    if n == 0 then return 0 end
    local mid = math.floor((n + 1) / 2)
    if n % 2 == 1 then return sorted[mid] end
    return math.floor((sorted[mid] + sorted[mid + 1]) * 0.5 + 0.5)
end

-- Record a single item's aggregated snapshot from a scan into EZGGMarketDB.
-- prices: array of unit buyout prices in copper (>0).
function M.RecordItemSnapshot(itemID, name, icon, quality, prices, totalVol, listingCount, ts)
    if not (itemID and itemID > 0 and prices and #prices > 0) then return nil end
    table.sort(prices)
    local lo = prices[1]
    local hi = prices[#prices]
    local med = medianOf(prices)
    local nowT = ts or (time and time()) or 0
    local day = currentDay(nowT)

    local rdb = M.DB()
    local rec = rdb.items[itemID]
    if not rec then
        rec = { hist = {} }
        rdb.items[itemID] = rec
    end
    analyzeCache[itemID] = nil
    if name and name ~= "" then rec.name = name end
    if icon then rec.icon = icon end
    if quality ~= nil then rec.q = quality end
    rec.last = nowT
    rec.min  = lo
    rec.med  = med
    rec.max  = hi
    rec.vol  = totalVol or #prices
    rec.cnt  = listingCount or #prices

    -- Update today's candle or append a new daily candle. lo is the day's lowest;
    -- last is the latest scan's cheapest, which the chart shows for today.
    local hist = rec.hist
    local lastC = hist[#hist]
    if lastC and lastC.d == day then
        lastC.lo  = math.min(lastC.lo or lo, lo)
        lastC.hi  = math.max(lastC.hi or hi, hi)
        lastC.med = med
        lastC.v   = math.max(lastC.v or 0, rec.vol)
        lastC.last = lo
    else
        hist[#hist + 1] = { d = day, lo = lo, hi = hi, med = med, v = rec.vol, last = lo }
        while #hist > MAX_HISTORY_DAYS do
            table.remove(hist, 1)
        end
    end

    -- Hourly points for the 48H chart: one per hour, the latest scan in that hour wins.
    local hour = math.floor(nowT / HOUR_SEC) * HOUR_SEC
    local hr = rec.hr or {}
    rec.hr = hr
    local at = #hr + 1
    while at > 1 and hr[at - 1].t >= hour do at = at - 1 end
    local same = hr[at]
    if same and same.t == hour then
        same.lo, same.med, same.hi, same.v = lo, med, hi, rec.vol
    else
        table.insert(hr, at, { t = hour, lo = lo, med = med, hi = hi, v = rec.vol })
    end
    while hr[1] and hr[1].t < nowT - HOURLY_KEEP_SEC do
        table.remove(hr, 1)
    end
    return rec
end

function M.GetRecord(itemID, house)
    if not itemID then return nil end
    local rdb = M.DB(house)
    return rdb.items[itemID]
end

-- Primary price lookup for Crafting Goals, Shopping Lists, and Tooltips!
-- Returns lowest unit buyout, when it was seen, and whether that is stale (older than
-- STALE_DAYS). Prices older than the history window (watched items keep their record)
-- are not returned at all.
function M.Price(itemID, house)
    local rec = M.GetRecord(itemID, house)
    if rec and rec.min and rec.min > 0 then
        local last = rec.last or 0
        local nowT = (time and time()) or last
        local age = nowT - last
        if age > MAX_HISTORY_DAYS * DAY_SEC then return nil end
        return rec.min, rec.last, age > STALE_DAYS * DAY_SEC
    end
    return nil
end

---------------------------------------------------------------------------
-- Watchlist & Bag Inventory Helpers
---------------------------------------------------------------------------
function M.IsWatched(itemID)
    local _, root = M.DB()
    return (itemID and root.watch[itemID]) and true or false
end

function M.SetWatched(itemID, on)
    if not itemID then return end
    local _, root = M.DB()
    root.watch[itemID] = on and true or nil
    if FP.MarketUI and FP.MarketUI.Update then FP.MarketUI.Update() end
end

function M.ToggleWatched(itemID)
    M.SetWatched(itemID, not M.IsWatched(itemID))
end

local function bagCount(itemID)
    if not itemID then return 0 end
    if C_Item and C_Item.GetItemCount then
        local ok, n = pcall(C_Item.GetItemCount, itemID, true)
        if ok and type(n) == "number" then return n end
    end
    if GetItemCount then
        local ok, n = pcall(GetItemCount, itemID, true)
        if ok and type(n) == "number" then return n end
    end
    return 0
end

-- EZGG's bank snapshot from your last bank visit: { [itemID] = count }, or nil before the first visit.
local function bankSnapshot()
    local bank = type(FP.db) == "table" and type(FP.db.bank) == "table" and FP.db.bank.all
    return type(bank) == "table" and bank or nil
end

local function bankCount(itemID)
    local bank = bankSnapshot()
    local n = bank and itemID and bank[itemID]
    return type(n) == "number" and n or 0
end

-- Every item in your bags, and EZGG's bank snapshot, in one pass:
-- bags { [itemID] = count }, bank { [itemID] = count } (without a client call per item).
local function inventoryCounts()
    local counts = {}
    local GetNumSlots = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
    local GetInfo = C_Container and C_Container.GetContainerItemInfo
    local GetID = (C_Container and C_Container.GetContainerItemID) or GetContainerItemID
    if GetNumSlots then
        -- Every carried bag, the reagent bag included, so materials there count as owned.
        for _, bag in ipairs((FP.Items and FP.Items.BagIDs) and FP.Items.BagIDs() or { 0, 1, 2, 3, 4 }) do
            local okN, slots = pcall(GetNumSlots, bag)
            for slot = 1, (okN and slots or 0) do
                local id, stack
                if GetInfo then
                    local okI, info = pcall(GetInfo, bag, slot)
                    if okI and type(info) == "table" then
                        id, stack = info.itemID, info.stackCount or 1
                    end
                elseif GetID then
                    local okID, iid = pcall(GetID, bag, slot)
                    if okID then id, stack = iid, 1 end
                end
                if id and id > 0 then
                    counts[id] = (counts[id] or 0) + (stack or 1)
                end
            end
        end
    end
    return counts, bankSnapshot() or {}
end

-- Gather missing reagents from EZGG's active Crafting Queue so they appear in Watchlist!
local function craftingMatIDs()
    local out = {}
    local fn = FP.Goals and (FP.Goals.Shopping or FP.Goals.ShoppingList)
    if fn then
        local ok, list = pcall(fn)
        if ok and type(list) == "table" then
            for _, row in ipairs(list) do
                if row.id and ((row.short or 0) > 0 or (row.need or 0) > (row.have or 0)) then
                    out[row.id] = true
                end
            end
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Built-In AH Shopping List (Crafting Queue Mats + Custom Items + 1-Click Buy)
---------------------------------------------------------------------------
-- Confirmation and receipts must include even a single copper.
function M.ExactGold(copper)
    local amount = math.floor(tonumber(copper) or 0)
    local text = M.FormatGold(amount)
    if amount >= 10000 and amount % 100 > 0 then
        text = text .. " " .. M.FormatGold(amount % 100)
    end
    return text
end

local boughtSession = {}    -- [key] = manual "bought" marks for rows without an itemID (session only)
local pendingPurchase = nil -- { id = itemID, qty = quantity } captured on ConfirmCommoditiesPurchase
local pendingPrefill = nil  -- { id = itemID, qty = quantity } for auto-filling AH qty box
local pendingSelect = nil   -- itemKey to open in the AH window once the game has its info
-- Live 2-click buy helper inside the EZGG Shopping Drawer. Two kinds of AH listing:
--   commodity: one price for any amount (StartCommoditiesPurchase -> Confirm).
--   item: separate stacks, each bought whole (PlaceBid with its buyout). Forever sells many
--   Classic trade goods this way. EZGG offers the cheapest stack per unit, one at a time.
local quickBuy = {
    stage      = "idle",    -- "idle" | "searching" | "ready" | "locking" | "confirm" | "pending" | "noquote"
    kind       = nil,       -- "commodity" | "item"
    auctionID  = nil,       -- item: the stack on offer
    itemKey    = nil,       -- item: the key its results came under
    seq        = 0,         -- bumped per search, so an old timer can't touch a newer one
    id         = nil,
    name       = nil,
    wantQty    = 0,
    buyQty     = 0,
    avail      = 0,
    unitPrice  = 0,
    totalPrice = 0,
}

function M.QuickBuyState()
    return quickBuy
end

function M.CancelQuickBuy()
    if (quickBuy.stage == "locking" or quickBuy.stage == "confirm")
        and C_AuctionHouse and C_AuctionHouse.CancelCommoditiesPurchase then
        pcall(C_AuctionHouse.CancelCommoditiesPurchase)
    end
    quickBuy.stage = "idle"
    quickBuy.id, quickBuy.name = nil, nil
    quickBuy.kind, quickBuy.auctionID, quickBuy.itemKey = nil, nil, nil
    quickBuy.wantQty, quickBuy.buyQty, quickBuy.avail = 0, 0, 0
    quickBuy.unitPrice, quickBuy.totalPrice = 0, 0
    if FP.MarketUI and FP.MarketUI.UpdateShopping then FP.MarketUI.UpdateShopping() end
end

local function refreshShopUI()
    if FP.MarketUI and FP.MarketUI.UpdateShopping then FP.MarketUI.UpdateShopping() end
end

-- Item (per-stack) listings: the stack with the cheapest price per unit that you can buy out
-- (not your own, has a buyout). Returns auctionID, stack size, buyout, unit price, total listed.
local function computeLiveItemQuote(itemKey)
    if not (itemKey and C_AuctionHouse and C_AuctionHouse.GetNumItemSearchResults
        and C_AuctionHouse.GetItemSearchResultInfo) then return nil end
    local okN, num = pcall(C_AuctionHouse.GetNumItemSearchResults, itemKey)
    num = (okN and type(num) == "number") and num or 0
    local best, bestUnit, listed
    listed = 0
    for i = 1, num do
        local okI, r = pcall(C_AuctionHouse.GetItemSearchResultInfo, itemKey, i)
        if okI and type(r) == "table" and r.auctionID and (r.quantity or 0) > 0 then
            listed = listed + r.quantity
            local buyout = r.buyoutAmount
            if buyout and buyout > 0 and not r.containsOwnerItem and not r.containsAccountItem then
                local unit = buyout / r.quantity
                if not best or unit < bestUnit or (unit == bestUnit and r.quantity < best.quantity) then
                    best, bestUnit = r, unit
                end
            end
        end
    end
    if not best then return nil, 0, 0, 0, listed end
    return best.auctionID, best.quantity, best.buyoutAmount, math.ceil(bestUnit), listed
end

-- Offer the cheapest stack from the item results we have (stage "ready"; buyQty 0 = none).
local function quoteItem(itemKey)
    local auctionID, qty, buyout, unit, listed = computeLiveItemQuote(itemKey)
    quickBuy.kind = "item"
    quickBuy.itemKey = itemKey
    quickBuy.auctionID = auctionID
    quickBuy.buyQty = auctionID and qty or 0
    quickBuy.totalPrice = auctionID and buyout or 0
    quickBuy.unitPrice = auctionID and unit or 0
    quickBuy.avail = listed or 0
    quickBuy.stage = "ready"
end

local function after(sec, fn)
    if C_Timer and C_Timer.After then C_Timer.After(sec, fn) end
end

-- Ask the AH for fresh item results (after a stack is bought), then wait for them.
local SEARCH_TIMEOUT = 6
local function watchSearch()
    quickBuy.seq = (quickBuy.seq or 0) + 1
    local seq = quickBuy.seq
    after(SEARCH_TIMEOUT, function()
        if quickBuy.seq == seq and quickBuy.stage == "searching" then
            quickBuy.stage = "noquote"
            refreshShopUI()
        end
    end)
end

local function researchItem()
    local key = quickBuy.itemKey
    quickBuy.stage = "searching"
    quickBuy.auctionID, quickBuy.buyQty, quickBuy.totalPrice = nil, 0, 0
    if key and C_AuctionHouse then
        if C_AuctionHouse.RefreshItemSearchResults then
            pcall(C_AuctionHouse.RefreshItemSearchResults, key)
        elseif C_AuctionHouse.SendSearchQuery then
            local sorts = {}
            if Enum and Enum.AuctionHouseSortOrder then
                sorts[1] = { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false }
            end
            pcall(C_AuctionHouse.SendSearchQuery, key, sorts, true)
        end
    end
    watchSearch()
end

local function computeLiveCommodityQuote(itemID, wantQty)
    if not (C_AuctionHouse and C_AuctionHouse.GetNumCommoditySearchResults and C_AuctionHouse.GetCommoditySearchResultInfo) then
        return 0, 0, 0, 0
    end
    local okN, num = pcall(C_AuctionHouse.GetNumCommoditySearchResults, itemID)
    num = (okN and type(num) == "number") and num or 0
    local okA, avail = pcall(C_AuctionHouse.GetCommoditySearchResultsQuantity or function() return 0 end, itemID)
    avail = (okA and type(avail) == "number") and avail or 0
    if num <= 0 then return 0, avail, 0, 0 end

    local need = math.max(1, wantQty or 1)
    local left = need
    local total = 0
    local taken = 0
    for i = 1, num do
        local okI, info = pcall(C_AuctionHouse.GetCommoditySearchResultInfo, itemID, i)
        if okI and type(info) == "table" and info.unitPrice and info.quantity and info.quantity > 0 then
            local use = math.min(left, info.quantity)
            total = total + use * info.unitPrice
            taken = taken + use
            left = left - use
            if left <= 0 then break end
        end
    end
    local avgUnit = (taken > 0) and math.ceil(total / taken) or 0
    if avail < taken then avail = taken end
    return taken, avail, avgUnit, total
end

local PENDING_TIMEOUT = 15

function M.ExecuteQuickBuyClick()
    if not (M.IsAHOpen() and C_AuctionHouse) then return false end
    if quickBuy.kind == "item" then
        -- Per-stack listing: click 1 shows the exact stack and price, click 2 buys it out.
        if quickBuy.stage == "ready" and quickBuy.auctionID and quickBuy.buyQty > 0 then
            quickBuy.stage = "confirm"
            quickBuy.confirmReadyAt = (GetTime and GetTime() or 0) + 0.6
            refreshShopUI()
            return true
        elseif quickBuy.stage == "confirm" and quickBuy.auctionID and quickBuy.buyQty > 0 then
            if not C_AuctionHouse.PlaceBid then return false end
            if GetTime and quickBuy.confirmReadyAt and GetTime() < quickBuy.confirmReadyAt then return false end
            local auctionID, buyout = quickBuy.auctionID, quickBuy.totalPrice
            pendingPurchase = { id = quickBuy.id, qty = quickBuy.buyQty, name = quickBuy.name,
                                total = buyout, auctionID = auctionID }
            quickBuy.stage = "pending"
            local ok, result = pcall(C_AuctionHouse.PlaceBid, auctionID, buyout)
            if not ok or result == false then
                pendingPurchase = nil
                FP:Print("|cffffd240EZGG Shop:|r Couldn't buy that stack. Picking the next cheapest.")
                researchItem()
                refreshShopUI()
                return false
            end
            local seq = quickBuy.seq
            after(PENDING_TIMEOUT, function()
                if quickBuy.seq == seq and quickBuy.stage == "pending" and pendingPurchase
                    and pendingPurchase.auctionID == auctionID then
                    pendingPurchase = nil
                    FP:Print("|cffffd240EZGG Shop:|r No word back from the AH on that stack. Check your mailbox before buying more.")
                    researchItem()
                    refreshShopUI()
                end
            end)
            refreshShopUI()
            return true
        end
        return false
    end
    if quickBuy.stage == "ready" and quickBuy.id and quickBuy.buyQty > 0 then
        if not C_AuctionHouse.StartCommoditiesPurchase then return false end
        quickBuy.stage = "locking"
        quickBuy.quotedUnit = quickBuy.unitPrice
        quickBuy.confirmReadyAt = nil
        if FP.MarketUI and FP.MarketUI.UpdateShopping then FP.MarketUI.UpdateShopping() end
        local ok, result = pcall(C_AuctionHouse.StartCommoditiesPurchase, quickBuy.id, quickBuy.buyQty)
        if not ok or result == false then
            M.CancelQuickBuy()
            FP:Print("Unable to lock the price. Select the item again.")
            return false
        end
        return true
    elseif quickBuy.stage == "confirm" and quickBuy.id and quickBuy.buyQty > 0 then
        if not C_AuctionHouse.ConfirmCommoditiesPurchase then return false end
        -- Ignore a confirm click that lands right after the server's price arrives (the
        -- second half of a double-click): the player must see the locked total first.
        if GetTime and quickBuy.confirmReadyAt and GetTime() < quickBuy.confirmReadyAt then return false end
        local id, qty = quickBuy.id, quickBuy.buyQty
        pendingPurchase = { id = id, qty = qty, name = quickBuy.name, total = quickBuy.totalPrice }
        quickBuy.stage = "pending"
        local ok, result = pcall(C_AuctionHouse.ConfirmCommoditiesPurchase, id, qty)
        if not ok or result == false then
            pendingPurchase = nil
            M.CancelQuickBuy()
            FP:Print("Confirmation failed. Check your purchases before trying again.")
            return false
        end
        if FP.MarketUI and FP.MarketUI.UpdateShopping then FP.MarketUI.UpdateShopping() end
        return true
    end
    return false
end

local function shopKey(itemID, name)
    if itemID and itemID > 0 then return "id:" .. itemID end
    return "name:" .. tostring(name or ""):lower()
end

local function lookupItemMeta(itemID, fallbackName)
    local name, icon, q = fallbackName, nil, 1
    if itemID and itemID > 0 then
        local rec = M.GetRecord(itemID)
        if rec then
            name = rec.name or name
            icon = rec.icon or icon
            q    = rec.q ~= nil and rec.q or q
        end
        if not name or not icon then
            local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
            if getInfo then
                local okI, iName, _, iQ, _, _, _, _, _, _, iTex = pcall(getInfo, itemID)
                if okI and iName and iName ~= "" then
                    name = name or iName
                    icon = icon or iTex
                    if iQ ~= nil then q = iQ end
                end
            end
        end
        if not name and C_Item and C_Item.GetItemNameByID then
            local okN, nStr = pcall(C_Item.GetItemNameByID, itemID)
            if okN and nStr and nStr ~= "" then name = nStr end
        end
        if not icon and C_Item and C_Item.GetItemIconByID then
            local okT, tex = pcall(C_Item.GetItemIconByID, itemID)
            if okT and tex then icon = tex end
        end
        if not icon then
            local getInst = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
            if getInst then
                local okIn, _, _, _, _, iTex = pcall(getInst, itemID)
                if okIn and iTex then icon = iTex end
            end
        end
    end
    return name or (itemID and ("Item " .. itemID)) or "Unknown", icon or 134400, q or 1
end

---------------------------------------------------------------------------
-- "In the mail" ledger (per character: FP.db.ahMail)
---------------------------------------------------------------------------
-- AH purchases wait in the mailbox, and Goals.Shopping only counts bags + bank, so every
-- purchase (Quick Buy, Blizzard's own Buy button, or a manual "ok" tick) is remembered:
--   { id, qty, t = time bought, base = bags+bank count then, bagBase = bags-only count then,
--     custom = how much of qty was bought for a custom shopping entry, manual = ticked by hand }
-- Delivery: per item, the oldest pending entry's bases are the counts last seen. Mail lands in
-- the bags, so a rise in BOTH the bags-only and bags+bank count is credited to the oldest
-- entries (partially, if only some of the mail was taken). A one-sided rise (taking items out
-- of the bank, bank contents loading) or any drop (mats crafted, sold) just moves the bases.
-- While the mailbox is open, pending qty that is no longer in any mail is delivered too
-- (taken and used before the bags were checked). Entries expire after 30 days (AH mail
-- retention), so nothing is stuck forever.
-- Remaining to buy = crafting shortfall (from bags+bank) - pending crafting part
--                  + custom qty - pending custom part.
-- Delivered items are in bags+bank, so they are never subtracted twice.
-- Custom entries (M.Shop) ignore bags, so they shrink instead: a purchase fills the
-- crafting-queue shortfall first and only what's left counts toward the custom entry; when that
-- part is delivered the entry's qty drops by it, and the entry is removed when it reaches 0.
local invReady = false -- bag counts are trusted once the bags have loaded after login

local function mailLedger()
    local db = FP.db
    if type(db) ~= "table" then return nil end
    if type(db.ahMail) ~= "table" then db.ahMail = {} end
    return db.ahMail
end

-- Bags-only and bags+bank counts of an item.
local function heldCounts(itemID)
    local all = bagCount(itemID)
    local bag
    if C_Item and C_Item.GetItemCount then
        local ok, n = pcall(C_Item.GetItemCount, itemID, false)
        if ok and type(n) == "number" then bag = n end
    end
    if not bag and GetItemCount then
        local ok, n = pcall(GetItemCount, itemID, false)
        if ok and type(n) == "number" then bag = n end
    end
    bag = bag or all
    if all < bag then all = bag end
    return bag, all
end

-- Undelivered qty of an item: the part bought for the crafting queue, and for a custom entry.
local function pendingFor(list, itemID)
    local craft, custom = 0, 0
    for _, e in ipairs(list or {}) do
        if e.id == itemID then
            local q = e.qty or 0
            local cu = math.min(q, e.custom or 0)
            custom = custom + cu
            craft = craft + q - cu
        end
    end
    return craft, custom
end

-- What your characters have bought for the shared list and not collected yet, so the others
-- don't buy it again: EZGGMarketDB.shopMail[<list>][<character>][itemID] = { q, t }.
local function shopMail()
    local _, root = M.DB()
    root.shopMail = root.shopMail or {}
    local key = realmKey(playerFaction())
    root.shopMail[key] = root.shopMail[key] or {}
    return root.shopMail[key], FP.CharacterName and FP.CharacterName() or "?"
end

local function shareMail()
    local all, me = shopMail()
    local mine
    for _, e in ipairs(mailLedger() or {}) do
        local cu = math.min(e.qty or 0, e.custom or 0)
        if e.id and cu > 0 then
            mine = mine or {}
            local x = mine[e.id] or { q = 0, t = 0 }
            x.q, x.t = x.q + cu, math.max(x.t, e.t or 0)
            mine[e.id] = x
        end
    end
    all[me] = mine
end

local function boughtByOthers(itemID)
    local all, me = shopMail()
    local nowT, n = (time and time()) or 0, 0
    for who, items in pairs(all) do
        local x = who ~= me and items[itemID]
        if x and nowT - (x.t or 0) <= MAIL_KEEP_SEC then n = n + (x.q or 0) end
    end
    return n
end

local function customShopQty(itemID)
    local n = 0
    for _, c in ipairs(M.Shop()) do
        if c.id == itemID then n = n + math.max(1, tonumber(c.qty) or 1) end
    end
    return n
end

local function craftShortFor(itemID)
    local fn = FP.Goals and (FP.Goals.Shopping or FP.Goals.ShoppingList)
    if not fn then return 0 end
    local ok, list = pcall(fn)
    if not (ok and type(list) == "table") then return 0 end
    for _, l in ipairs(list) do
        if l.id == itemID and l.source ~= "craft" then
            return l.short or math.max(0, (l.need or 0) - (l.have or 0))
        end
    end
    return 0
end

-- The part of a new purchase that goes to the custom entry (crafting shortfall first).
local function customShare(itemID, qty)
    local customQty = customShopQty(itemID)
    if customQty <= 0 then return 0 end
    local pendCraft, pendCustom = pendingFor(mailLedger(), itemID)
    local craftOpen = math.max(0, craftShortFor(itemID) - pendCraft)
    local customOpen = math.max(0, customQty - pendCustom - boughtByOthers(itemID))
    return math.min(customOpen, math.max(0, qty - craftOpen))
end

local function reduceCustomShop(itemID, n)
    local shop = M.Shop()
    local i = 1
    while n > 0 and i <= #shop do
        local c = shop[i]
        if c.id == itemID then
            local q = math.max(1, tonumber(c.qty) or 1)
            local take = math.min(q, n)
            n = n - take
            if q - take <= 0 then
                table.remove(shop, i)
            else
                c.qty = q - take
                i = i + 1
            end
        else
            i = i + 1
        end
    end
end

-- Mark d of an entry delivered: the crafting part arrives first, then the custom part.
local function deliverFrom(e, d)
    if d <= 0 then return end
    local cu = math.min(e.qty, e.custom or 0)
    local du = math.max(0, d - (e.qty - cu))
    e.qty = e.qty - d
    if du > 0 then
        e.custom = cu - du
        reduceCustomShop(e.id, du)
    end
end

local function creditOldest(group, amount, nowT, minAge)
    for _, e in ipairs(group) do
        if amount <= 0 then break end
        if e.qty > 0 and (not minAge or nowT - (e.t or 0) >= minAge) then
            local d = math.min(amount, e.qty)
            deliverFrom(e, d)
            amount = amount - d
        end
    end
end

-- Item counts across every mail in the inbox, or nil when the client can't show them all.
local function mailboxContents()
    local getNum, getItem = _G.GetInboxNumItems, _G.GetInboxItem
    if type(getNum) ~= "function" or type(getItem) ~= "function" then return nil end
    local ok, shown, total = pcall(getNum)
    if not ok or type(shown) ~= "number" then return nil end
    if type(total) == "number" and total > shown then return nil end
    local maxAtt = tonumber(_G.ATTACHMENTS_MAX_RECEIVE) or 16
    local counts = {}
    for i = 1, shown do
        for a = 1, maxAtt do
            local okI, _, itemID, _, count = pcall(getItem, i, a)
            if okI and type(itemID) == "number" and not (issecretvalue and issecretvalue(itemID)) and itemID > 0 then
                local n = (type(count) == "number" and count > 0) and count or 1
                counts[itemID] = (counts[itemID] or 0) + n
            end
        end
    end
    return counts
end

-- Expire old entries and credit deliveries. mailCounts (optional): inbox contents.
-- Returns true when the pending quantities changed.
local function reconcile(nowT, mailCounts)
    local list = mailLedger()
    if not list or #list == 0 then return false end
    nowT = nowT or (time and time()) or 0
    local changed = false
    for i = #list, 1, -1 do
        local e = list[i]
        if type(e) ~= "table" or not e.id or (tonumber(e.qty) or 0) <= 0
            or (nowT > 0 and nowT - (e.t or 0) > MAIL_KEEP_SEC) then
            table.remove(list, i)
            changed = true
        end
    end
    if not invReady or #list == 0 then return changed end

    local groups, order = {}, {}
    for _, e in ipairs(list) do
        local g = groups[e.id]
        if not g then
            g = {}
            groups[e.id] = g
            order[#order + 1] = e.id
        end
        g[#g + 1] = e
    end
    local now = {}
    for _, id in ipairs(order) do
        local g = groups[id]
        local head = g[1]
        local bag, all = heldCounts(id)
        now[id] = { bag, all }
        local bBase = math.min(head.bagBase or bag, bag)
        local aBase = math.min(head.base or all, all)
        local rise = math.max(0, math.min(bag - bBase, all - aBase))
        local before = 0
        for _, e in ipairs(g) do before = before + e.qty end
        creditOldest(g, rise, nowT)
        if mailCounts then
            local left = 0
            for _, e in ipairs(g) do left = left + e.qty end
            local missing = left - (mailCounts[id] or 0)
            if missing > 0 then creditOldest(g, missing, nowT, MAIL_GRACE_SEC) end
        end
        local after = 0
        for _, e in ipairs(g) do after = after + e.qty end
        if after ~= before then changed = true end
    end
    for i = #list, 1, -1 do
        if list[i].qty <= 0 then table.remove(list, i) end
    end
    -- The oldest pending entry of each item carries the counts last seen.
    local seen = {}
    for _, e in ipairs(list) do
        if not seen[e.id] then
            seen[e.id] = true
            e.bagBase, e.base = now[e.id][1], now[e.id][2]
        end
    end
    return changed
end

function M.ReconcileMail(nowT, mailCounts)
    local changed = reconcile(nowT, mailCounts)
    if changed then shareMail() end
    return changed
end

local function addToLedger(itemID, qty, manual)
    local list = mailLedger()
    if not (list and itemID and qty and qty > 0) then return end
    local share = customShare(itemID, qty)
    local bag, all = heldCounts(itemID)
    list[#list + 1] = {
        id = itemID, qty = qty, t = (time and time()) or 0,
        base = all, bagBase = bag, custom = share, manual = manual or nil,
    }
    shareMail()
end

-- Undo up to qty pending for an item, newest first.
local function removeFromLedger(itemID, qty)
    local list = mailLedger()
    if not list then return end
    for i = #list, 1, -1 do
        if qty <= 0 then break end
        local e = list[i]
        if e.id == itemID then
            local d = math.min(qty, e.qty or 0)
            e.qty = (e.qty or 0) - d
            e.custom = math.min(e.custom or 0, e.qty)
            qty = qty - d
            if e.qty <= 0 then table.remove(list, i) end
        end
    end
    shareMail()
end

-- Pending purchases, oldest first: { id, qty, t } (for display / tests).
function M.InTheMail()
    local out = {}
    for _, e in ipairs(mailLedger() or {}) do
        out[#out + 1] = { id = e.id, qty = e.qty, t = e.t, custom = e.custom, manual = e.manual }
    end
    return out
end

-- Returns combined AH shopping entries:
--   1) Active Crafting Queue missing materials (auto-synced with FP.Goals.Shopping();
--      AH/farm mats sort first, vendor-buyable mats stay visible underneath tagged isVendor!)
--   2) User's custom Shopping List items (M.Shop, shared by your characters here)
-- Each row: { key, id, name, icon, quality, need, bought, remain, bank, unitPrice, estCost, source, isVendor, done }
function M.ShoppingItems()
    local rows = {}
    local byKey = {}
    M.ReconcileMail()
    shareMail()
    local ledger = mailLedger()

    -- 1. Crafting Queue missing materials
    local shopFn = FP.Goals and (FP.Goals.Shopping or FP.Goals.ShoppingList)
    if shopFn then
        local ok, list = pcall(shopFn)
        if ok and type(list) == "table" then
            for _, l in ipairs(list) do
                local short = l.short or math.max(0, (l.need or 0) - (l.have or 0))
                if l.id and short > 0 and l.source ~= "craft" then
                    local k = shopKey(l.id)
                    local name, icon, q = lookupItemMeta(l.id, l.name)
                    -- Only the still-undelivered crafting part: delivered items are already in short.
                    local bought = (pendingFor(ledger, l.id))
                    local remain = math.max(0, short - bought)
                    local unitP = M.Price(l.id) or 0
                    local isVend = (l.source == "vendor")
                    local row = {
                        key       = k,
                        id        = l.id,
                        name      = name,
                        icon      = icon,
                        quality   = q,
                        need      = short,
                        bought    = bought,
                        remain    = remain,
                        bank      = l.fromBank or 0,
                        unitPrice = unitP,
                        estCost   = unitP * remain,
                        source    = "craft",
                        isVendor  = isVend,
                        done      = (remain <= 0),
                    }
                    byKey[k] = row
                    rows[#rows + 1] = row
                end
            end
        end
    end

    -- 2. Custom user shopping entries (supports itemID OR plain item name)
    local customLeft, othersLeft = {}, {}
    for _, c in ipairs(M.Shop()) do
        if c and (c.id or (c.name and c.name ~= "")) then
            local id = c.id
            -- Try matching custom text against scanned MarketDB so even typed names get 1-click itemID!
            if not id and c.name then
                local low = c.name:lower()
                local rdb = M.DB()
                for mid, rec in pairs(rdb.items or {}) do
                    if rec.name and rec.name:lower() == low then
                        id = mid
                        c.id = mid
                        break
                    end
                end
            end
            local k = shopKey(id, c.name)
            local qty = math.max(1, tonumber(c.qty) or 1)
            local existing = byKey[k]
            -- Undelivered purchases bought for custom entries of this item, shared across
            -- its custom entries in list order.
            local pendCustom, others = 0, 0
            if id then
                customLeft[id] = customLeft[id] or select(2, pendingFor(ledger, id))
                pendCustom = math.min(qty, customLeft[id])
                customLeft[id] = customLeft[id] - pendCustom
                -- The rest may already be in another of your characters' mail.
                othersLeft[id] = othersLeft[id] or boughtByOthers(id)
                others = math.min(qty - pendCustom, othersLeft[id])
                othersLeft[id] = othersLeft[id] - others
            else
                pendCustom = math.min(qty, boughtSession[k] or 0)
            end
            if existing then
                existing.need = existing.need + qty
                existing.bought = existing.bought + pendCustom
                existing.others = (existing.others or 0) + others
                existing.remain = existing.remain + math.max(0, qty - pendCustom - others)
                existing.estCost = existing.unitPrice * existing.remain
                existing.done = (existing.remain <= 0)
                existing.hasCustom = true
            else
                local name, icon, q = lookupItemMeta(id, c.name)
                local bought = pendCustom
                local remain = math.max(0, qty - bought - others)
                local unitP = (id and M.Price(id)) or 0
                local row = {
                    key       = k,
                    id        = id,
                    name      = name,
                    icon      = icon,
                    quality   = q,
                    need      = qty,
                    bought    = bought,
                    others    = others,
                    remain    = remain,
                    bank      = 0,
                    unitPrice = unitP,
                    estCost   = unitP * remain,
                    source    = "custom",
                    isVendor  = false,
                    hasCustom = true,
                    done      = (remain <= 0),
                }
                byKey[k] = row
                rows[#rows + 1] = row
            end
        end
    end

    -- Sort: unfinished AH/craft & custom items first, then unfinished vendor-buyable mats, then done!
    table.sort(rows, function(a, b)
        if a.done ~= b.done then return not a.done end
        if (a.isVendor and true or false) ~= (b.isVendor and true or false) then
            return not a.isVendor
        end
        if a.source ~= b.source then return a.source == "craft" end
        if a.estCost ~= b.estCost then return a.estCost > b.estCost end
        return tostring(a.name) < tostring(b.name)
    end)

    local remainingItems, totalCost = 0, 0
    for _, r in ipairs(rows) do
        if not r.done then
            remainingItems = remainingItems + 1
            if not r.isVendor then
                totalCost = totalCost + (r.estCost or 0)
            end
        end
    end
    return rows, remainingItems, totalCost
end

-- Compact summary of active Craft Goals (e.g. "Blue Suede Shoes x5") for the AH Shopping List header.
function M.ActiveCraftGoalSummary()
    local list = FP.db and FP.db.goals
    if type(list) ~= "table" or #list == 0 then return nil end
    local parts = {}
    for i = 1, math.min(#list, 2) do
        local g = list[i]
        local name = (FP.Goals and FP.Goals.GoalName and FP.Goals.GoalName(g))
            or (g.item and lookupItemMeta(g.item))
            or g.name
            or "Craft"
        local qty = tonumber(g.qty) or 1
        parts[#parts + 1] = (qty > 1) and (name .. " x" .. qty) or name
    end
    if #list > 2 then
        parts[#parts + 1] = "+" .. (#list - 2) .. " more"
    end
    return table.concat(parts, ", ")
end

function M.AddShopItem(nameOrLink, qty, explicitID)
    local shop = M.Shop()
    local q = math.max(1, math.floor(tonumber(qty) or 1))
    local itemID = tonumber(explicitID)
    local cleanName = tostring(nameOrLink or ""):match("^%s*(.-)%s*$")
    -- Parse item links if the player Shift-clicked an item into the box!
    if cleanName:find("|Hitem:", 1, true) then
        local lid = tonumber(cleanName:match("|Hitem:(%d+)"))
        local lname = cleanName:match("%[(.-)%]")
        if lid then itemID = lid end
        if lname and lname ~= "" then cleanName = lname end
    elseif tonumber(cleanName) and not itemID then
        itemID = tonumber(cleanName)
        cleanName = ""
    end
    if not itemID and cleanName == "" then return false end
    if itemID and cleanName == "" then
        cleanName = lookupItemMeta(itemID)
    end

    -- Merge if already in custom list
    local key = shopKey(itemID, cleanName)
    for _, c in ipairs(shop) do
        if shopKey(c.id, c.name) == key then
            c.qty = (tonumber(c.qty) or 1) + q
            if itemID and not c.id then c.id = itemID end
            if FP.MarketUI and FP.MarketUI.UpdateShopping then FP.MarketUI.UpdateShopping() end
            return true
        end
    end
    shop[#shop + 1] = { id = itemID, name = cleanName, qty = q }
    if FP.MarketUI and FP.MarketUI.UpdateShopping then FP.MarketUI.UpdateShopping() end
    return true
end

function M.RemoveShopItem(key)
    local shop = M.Shop()
    for i = #shop, 1, -1 do
        local c = shop[i]
        if shopKey(c.id, c.name) == key then
            table.remove(shop, i)
        end
    end
    boughtSession[key] = nil
    -- Purchases still in the mail no longer belong to a custom entry (they still cover crafting).
    local id = tonumber(tostring(key):match("^id:(%d+)$"))
    if id then
        for _, e in ipairs(mailLedger() or {}) do
            if e.id == id then e.custom = 0 end
        end
        for _, items in pairs((shopMail())) do items[id] = nil end
    end
    if FP.MarketUI and FP.MarketUI.UpdateShopping then FP.MarketUI.UpdateShopping() end
end

-- Manual "bought" tick: kept in the in-the-mail ledger like a real purchase (it clears itself
-- once the items reach your bags, or after 30 days). Rows without an itemID stay session-only.
function M.MarkShopBought(key, delta)
    if not key then return end
    delta = delta or 1
    local id = tonumber(tostring(key):match("^id:(%d+)$"))
    if id then
        if delta > 0 then
            addToLedger(id, delta, true)
        elseif delta < 0 then
            removeFromLedger(id, -delta)
        end
    else
        boughtSession[key] = math.max(0, (boughtSession[key] or 0) + delta)
    end
    if FP.MarketUI and FP.MarketUI.UpdateShopping then FP.MarketUI.UpdateShopping() end
end

-- Forget every bought mark, including purchases still waiting in the mail.
function M.ResetShopBought()
    boughtSession = {}
    if type(FP.db) == "table" then FP.db.ahMail = {} end
    shareMail()
    if FP.MarketUI and FP.MarketUI.UpdateShopping then FP.MarketUI.UpdateShopping() end
end

-- Auto-fill Blizzard's Modern AH Commodity Quantity box so buying a crafting mat is literally 1 click!
local function applyCommodityQuantityPrefill(expectedItemID)
    local pf = pendingPrefill
    if not (pf and pf.qty and pf.qty > 0) then return false end
    if expectedItemID and pf.id and expectedItemID ~= pf.id then return false end
    local ahf = _G.AuctionHouseFrame
    local cbf = ahf and ahf.CommoditiesBuyFrame
    local bd = cbf and cbf.BuyDisplay
    local qi = bd and bd.QuantityInput
    if not (cbf and cbf.IsShown and cbf:IsShown() and qi) then return false end

    local ok = false
    if qi.SetQuantity then
        ok = pcall(qi.SetQuantity, qi, pf.qty)
    elseif qi.InputBox and qi.InputBox.SetNumber then
        ok = pcall(qi.InputBox.SetNumber, qi.InputBox, pf.qty)
        if qi.OnQuantityChanged then pcall(qi.OnQuantityChanged, qi) end
    end
    if ok then
        pendingPrefill = nil
        return true
    end
    return false
end

-- 1-Click AH Search & Buy: jumps Blizzard's Auction House straight to the item + prefills qty!
function M.SearchOnAH(entry)
    if quickBuy.stage == "pending" then return false end
    if not entry then return false end
    if not M.IsAHOpen() then
        FP:Print("|cffffd240Open the Auction House first|r to search for " .. tostring(entry.name or "this item") .. ".")
        return false
    end
    local qty = math.max(1, entry.remain or entry.need or 1)
    local ahf = _G.AuctionHouseFrame

    -- 1. Modern AH (WoW: Forever 1.60.1 / C_AuctionHouse)
    if ahf and ahf.IsShown and ahf:IsShown() and C_AuctionHouse then
        if entry.id and entry.id > 0 and ahf.SelectBrowseResult then
            local itemKey
            if C_AuctionHouse.MakeItemKey then
                local okK, k = pcall(C_AuctionHouse.MakeItemKey, entry.id)
                if okK and k then itemKey = k end
            end
            itemKey = itemKey or { itemID = entry.id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }
            if quickBuy.stage == "locking" or quickBuy.stage == "confirm" then
                M.CancelQuickBuy()
            end
            quickBuy.stage = "searching"
            quickBuy.id = entry.id
            quickBuy.name = entry.name or lookupItemMeta(entry.id)
            quickBuy.wantQty = qty
            quickBuy.buyQty, quickBuy.avail, quickBuy.unitPrice, quickBuy.totalPrice = 0, 0, 0, 0
            quickBuy.kind, quickBuy.auctionID, quickBuy.itemKey = nil, nil, itemKey
            watchSearch()
            pendingPrefill = { id = entry.id, qty = qty }
            -- SelectBrowseResult does nothing until the game has the item's AH info (often not
            -- on the first search of a session): then search ourselves so the quote still
            -- arrives, and open it in the AH window once ITEM_KEY_ITEM_INFO_RECEIVED says it's in.
            local okInfo, keyInfo = pcall(C_AuctionHouse.GetItemKeyInfo or function() end, itemKey)
            if okInfo and keyInfo then
                pendingSelect = nil
                pcall(ahf.SelectBrowseResult, ahf, { itemKey = itemKey })
            else
                pendingSelect = itemKey
                if C_AuctionHouse.SendSearchQuery then
                    local sorts = {}
                    if Enum and Enum.AuctionHouseSortOrder then
                        sorts[1] = { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false }
                    end
                    pcall(C_AuctionHouse.SendSearchQuery, itemKey, sorts, true)
                end
            end
            -- Try immediate prefill AND follow up after COMMODITY_SEARCH_RESULTS_UPDATED / 0.25s
            if not applyCommodityQuantityPrefill(entry.id) and C_Timer and C_Timer.After then
                C_Timer.After(0.25, function() applyCommodityQuantityPrefill(entry.id) end)
            end
            -- If commodity results are already cached, quote immediately!
            local taken, avail, avgUnit, total = computeLiveCommodityQuote(entry.id, qty)
            if taken > 0 then
                quickBuy.stage = "ready"
                quickBuy.kind = "commodity"
                quickBuy.buyQty = taken
                quickBuy.avail = avail
                quickBuy.unitPrice = avgUnit
                quickBuy.totalPrice = total
            elseif computeLiveItemQuote(itemKey) then
                quoteItem(itemKey)   -- per-stack results already cached
            end
            if FP.MarketUI and FP.MarketUI.UpdateShopping then FP.MarketUI.UpdateShopping() end
            return true
        end
        -- Fallback for custom text entries without an itemID yet: run Browse search!
        if entry.name and entry.name ~= "" then
            if ahf.SearchBar and ahf.SearchBar.SearchBox and ahf.SearchBar.SearchBox.SetText then
                pcall(ahf.SearchBar.SearchBox.SetText, ahf.SearchBar.SearchBox, entry.name)
                if ahf.SearchBar.StartSearch then
                    pcall(ahf.SearchBar.StartSearch, ahf.SearchBar)
                    return true
                end
            end
            if C_AuctionHouse.SendBrowseQuery then
                pcall(C_AuctionHouse.SendBrowseQuery, {
                    searchString = entry.name, sorts = {}, filters = {}, itemClassFilters = {},
                })
                return true
            end
        end
    end

    -- 2. Legacy Classic AH fallback
    if _G.AuctionFrame and _G.AuctionFrame.IsShown and _G.AuctionFrame:IsShown() and entry.name then
        if _G.BrowseName and _G.BrowseName.SetText then
            pcall(_G.BrowseName.SetText, _G.BrowseName, entry.name)
            if _G.AuctionFrameBrowse_Search then pcall(_G.AuctionFrameBrowse_Search) end
            return true
        end
    end
    return false
end

---------------------------------------------------------------------------
-- Market Analytics Engine: Trends, Averages, Signals & Recommendations
---------------------------------------------------------------------------
-- Scratch lists reused by every analysis (a full scan re-analyzes thousands of items at once).
local baseVals, devs = {}, {}
local function clearList(t) for i = #t, 1, -1 do t[i] = nil end end

-- Everything but the bag count, cached per item (see analyzeCache).
local function analyzeCore(itemID)
    local rec = M.GetRecord(itemID)
    if not (rec and rec.min and rec.min > 0) then return nil end
    local today = currentDay()
    local cached = analyzeCache[itemID]
    if cached and cached.rec == rec and cached.day == today then return cached.a end
    local hist = rec.hist or {}
    local n = #hist

    local curMin = rec.min
    local curMed = rec.med or curMin
    local volNow = rec.vol or 0

    -- Compute 7-day & 30-day averages, all-time low/high, and average daily volume
    local sum7, cnt7 = 0, 0
    local sum30, cnt30 = 0, 0
    local sumVol, cntVol = 0, 0
    local allLow, allHigh = curMin, curMin

    -- Baseline: the median of the prior days' lows (last 14 days) when >= 2 days of history
    -- exist, so today's own dip/spike doesn't dilute the comparison and one odd day can't
    -- skew it either.
    clearList(baseVals)
    -- Ages count from today, not from the item's last candle, so old data never looks current.
    local latestDay = today
    local lastDay = (n > 0 and hist[n].d) or currentDay(rec.last)
    local ageDaysLast = math.max(0, today - math.max(lastDay or 0, currentDay(rec.last or 0)))
    local stale = ageDaysLast > STALE_DAYS

    for i = 1, n do
        local c = hist[i]
        local p = c.lo or c.med or curMin
        if p < allLow then allLow = p end
        if (c.hi or p) > allHigh then allHigh = c.hi or p end
        local ageDays = math.max(0, latestDay - (c.d or latestDay))
        if ageDays <= 7 then
            sum7 = sum7 + p; cnt7 = cnt7 + 1
        end
        if ageDays <= 30 then
            sum30 = sum30 + p; cnt30 = cnt30 + 1
        end
        sumVol = sumVol + (c.v or 0); cntVol = cntVol + 1
        if n >= 2 and i < n and ageDays <= 14 then
            baseVals[#baseVals + 1] = p
        end
    end

    local avg7  = (cnt7 > 0) and math.floor(sum7 / cnt7 + 0.5) or curMin
    -- The typical price of the last 7 days: the middle daily low, so one odd day can't drag it.
    local med7 = curMin
    if cnt7 > 0 then
        clearList(devs)
        for i = 1, n do
            if latestDay - (hist[i].d or latestDay) <= 7 then
                devs[#devs + 1] = hist[i].lo or hist[i].med or curMin
            end
        end
        table.sort(devs)
        med7 = math.floor(medianOf(devs) + 0.5)
    end
    local avg30 = (cnt30 > 0) and math.floor(sum30 / cnt30 + 0.5) or curMin
    local avgVol = (cntVol > 0) and math.floor(sumVol / cntVol + 0.5) or volNow
    local baseCnt = #baseVals
    table.sort(baseVals)
    local baseline = (baseCnt > 0) and medianOf(baseVals) or avg30

    -- How far this item's floor normally wanders from its baseline, in % (median of past
    -- days; needs 3+ of them). Signals and the Movers list must beat this.
    local swing = 0
    if baseCnt >= 3 and baseline > 0 then
        clearList(devs)
        for i = 1, baseCnt do devs[i] = math.abs(baseVals[i] / baseline - 1) * 100 end
        table.sort(devs)
        swing = medianOf(devs)
    end
    local buyGate  = math.max(BUY_PCT, 2 * swing)
    local sellGate = math.max(SELL_PCT, 2 * swing)
    -- Where the day before today stood (a drop seen in one scan only gets a caution), and the
    -- highest low of any earlier day (a price never seen within half of it is a spike).
    -- How many earlier days came within half of today's price: one odd day (itself a reset)
    -- mustn't make today's reset look like an established price.
    local prevPct, nearDays, prevNear = 0, 0, false
    if n >= 2 and baseline > 0 then
        prevPct = ((hist[n - 1].lo or curMin) - baseline) / baseline * 100
    end
    for i = 1, n - 1 do
        local lo = hist[i].lo or hist[i].med or 0
        if lo * 2 >= curMin then
            nearDays = nearDays + 1
            if i == n - 1 then prevNear = true end
        end
    end
    local heldUp = prevNear or nearDays >= 2 -- the price was seen at this level before, not just now
    -- An NPC vendor sells it (EZGG remembers vendor windows): AH prices above that mean nothing.
    local vendorP = EZGGMarketDB and EZGGMarketDB.vendor and EZGGMarketDB.vendor[itemID]
    if vendorP and vendorP <= 0 then vendorP = nil end

    local pctVsAvg = 0
    if baseline and baseline > 0 and n >= 2 then
        pctVsAvg = math.floor(((curMin - baseline) / baseline) * 100 + 0.5)
        if curMin > 0 then pctVsAvg = math.max(-99, pctVsAvg) end
    end

    -- Trend: compare recent 3-day average vs earlier window
    local trend = "FLAT"
    if n >= 3 then
        local rStart = math.max(1, n - 2)
        local rSum, rCnt = 0, 0
        for i = rStart, n do rSum = rSum + (hist[i].lo or curMin); rCnt = rCnt + 1 end
        local eSum, eCnt = 0, 0
        for i = 1, rStart - 1 do eSum = eSum + (hist[i].lo or curMin); eCnt = eCnt + 1 end
        if eCnt > 0 and rCnt > 0 then
            local eAvg, rAvg = eSum / eCnt, rSum / rCnt
            local chg = (eAvg > 0) and ((rAvg - eAvg) / eAvg) or 0
            if chg >= 0.08 then trend = "UP"
            elseif chg <= -0.08 then trend = "DOWN" end
        end
    end

    -- Signal classification (requires >= 2 days of history to avoid false alarms on scan #1)
    local signal = "FAIR"
    local advice
    if stale then
        signal = "STALE"
        advice = string.format("Last seen on the AH %d days ago — scan again for a current price.", ageDaysLast)
    elseif n < 2 then
        signal = "NEW"
        advice = "Baseline recorded! Scan the AH again on another day/session to unlock price trends and Buy/Sell alerts."
    elseif vendorP and curMin >= vendorP then
        signal = "VENDOR"
        advice = string.format("A vendor sells this for %s — cheaper than the AH (%s). AH price swings don't matter for it.",
            M.FormatGold(math.floor(vendorP + 0.5), true), M.FormatGold(curMin, true))
    elseif pctVsAvg <= -buyGate and avgVol >= 2 then
        signal = "BUY"
        advice = string.format("%d%% below its recent average (%s) with %d listed — notable price drop.",
            math.abs(pctVsAvg), M.FormatGold(math.floor(baseline + 0.5), true), volNow)
        if prevPct > -buyGate then
            advice = advice .. " New this scan: it may be just one cheap listing, so check how many are at this price."
        end
    elseif pctVsAvg >= SPIKE_PCT and n >= 2 and not heldUp then
        signal = "SPIKE"
        advice = string.format("Jumped to %.1fx its usual %s in one scan. This could be a price reset. Scan again another day before selling or farming for it.",
            curMin / math.max(1, baseline), M.FormatGold(math.floor(baseline + 0.5), true))
    elseif pctVsAvg >= sellGate and avgVol >= 2 then
        signal = "SELL"
        local usual = M.FormatGold(math.floor(baseline + 0.5), true)
        -- Modern browse returns one low per variant, with no count of sellers or sales.
        if (rec.cnt or 0) <= 2 then
            advice = string.format("%d%% above its recent average (%s). Limited price data. Check competing offers before selling. Avoid farming based on this price alone.",
                pctVsAvg, usual)
        elseif prevPct >= sellGate then
            advice = string.format("%d%% above its recent average (%s), and it was up the day before too: a good time to sell, and worth farming while it lasts.",
                pctVsAvg, usual)
        else
            advice = string.format("%d%% above its recent average (%s) in this scan: a good time to sell what you have. Scan again another day before farming for it.",
                pctVsAvg, usual)
        end
    elseif volNow > 0 and avgVol >= 4 and volNow <= avgVol * 0.45 then
        signal = "LOW_SUPPLY"
        advice = string.format("Supply is unusually tight (%d listed vs %d avg) — prices may climb soon.", volNow, avgVol)
    else
        advice = string.format("Trading near fair market value (%s%d%% vs avg, %d units listed).",
            pctVsAvg >= 0 and "+" or "", pctVsAvg, volNow)
    end

    -- Lazily fill in item name/icon/quality if item wasn't cached during a fast Modern AH scan
    local resolvedName = rec.name
    local resolvedIcon = rec.icon
    local resolvedQ = rec.q
    if not resolvedName or not resolvedIcon then
        local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
        if getInfo then
            local okI, iName, _, iQ, _, _, _, _, _, _, iTex = pcall(getInfo, itemID)
            if okI and iName and iName ~= "" then
                resolvedName = resolvedName or iName
                if resolvedQ == nil and iQ ~= nil then resolvedQ = iQ end
                resolvedIcon = resolvedIcon or iTex
                rec.name = resolvedName
                if rec.q == nil and iQ ~= nil then rec.q = iQ end
                if not rec.icon and iTex then rec.icon = iTex end
            end
        end
        if not resolvedName and C_Item and C_Item.GetItemNameByID then
            local okN, nStr = pcall(C_Item.GetItemNameByID, itemID)
            if okN and nStr and nStr ~= "" then
                resolvedName = nStr
                rec.name = nStr
            end
        end
        if not resolvedIcon and C_Item and C_Item.GetItemIconByID then
            local okT, tex = pcall(C_Item.GetItemIconByID, itemID)
            if okT and tex then
                resolvedIcon = tex
                rec.icon = tex
            end
        end
    end

    local a = {
        id        = itemID,
        name      = resolvedName or ("Item " .. itemID),
        icon      = resolvedIcon or 134400,
        quality   = resolvedQ or 1,
        last      = rec.last or 0,
        curMin    = curMin,
        curMed    = curMed,
        avg7      = avg7,
        med7      = med7,
        avg30     = avg30,
        baseline  = math.floor((baseline or curMin) + 0.5),
        allLow    = allLow,
        allHigh   = allHigh,
        volNow    = volNow,
        avgVol    = avgVol,
        cnt       = rec.cnt or 0,
        baselineDays = baseCnt > 0 and 14 or 30,
        swing     = math.floor(swing + 0.5), -- usual day-to-day move, %
        moveGate  = math.max(MOVER_PCT, swing), -- the Movers list needs a move at least this big
        vendor    = vendorP,
        pctVsAvg  = pctVsAvg,
        trend     = trend,
        signal    = signal,
        advice    = advice,
        stale     = stale,
        inBags    = 0,
        inBank    = 0,
        bagValue  = 0,
        days      = n,
        hist      = hist,
        hours     = rec.hr,
    }
    -- Don't cache an unresolved name/icon: the item info may arrive a moment later.
    if resolvedName and resolvedIcon then
        analyzeCache[itemID] = { rec = rec, day = today, a = a }
    end
    return a
end

-- Full analysis of one item, with how many you hold: inBags (bags only, live), inBank (EZGG's
-- snapshot from your last bank visit) and bagValue (all of them at the current price).
-- The returned table is shared with the cache: treat it as read-only apart from the
-- per-update fields (inBags, inBank, bagValue, watched, craftMat).
function M.Analyze(itemID)
    local a = analyzeCore(itemID)
    if not a then return nil end
    a.inBags = heldCounts(itemID)
    a.inBank = bankCount(itemID)
    a.bagValue = (a.inBags + a.inBank) * a.curMin
    return a
end

-- Prices, trend and supply for one item without counting your bags (cheap: cached per day).
-- Read-only; nil when the item has no price.
function M.Summary(itemID)
    return analyzeCore(itemID)
end

-- Build categorized Market Radar lists: drops (Price Drops), rises (Price Rises), deals, sellBags, watchlist, all
-- Filters affect the displayed lists only. Keep every price for charts and crafting.
function M.MatchesFilters(a, f)
    if not f then return true end
    local move = math.abs(a.pctVsAvg)
    return (not f.signal or f.signal == a.signal)
        and (not f.hideSpikes or a.signal ~= "SPIKE")
        and (not f.fresh or not a.stale)
        and (not f.units or a.volNow >= f.units)
        and (not f.days or a.days >= f.days)
        and (not f.minMove or (a.days >= 2 and move >= f.minMove))
        and (not f.maxMove or move <= f.maxMove)
end

-- Use all professions, including ones this character hasn't learned. Some
-- raw materials are also outputs (leather conversions, transmutes).
local raw = {}
for _, id in ipairs({
    2318,2319,4234,4304,8170, -- leather
    7076,7078,7080,7082,12803,12808, -- elemental essences
    10938,10939,10998,11082,11134,11135,11174,11175,16202,16203, -- uncombined/combined essences
}) do raw[id] = true end
local farmLibrary, farmIndex
local function farmMaterials()
    local lib = FP.Crafting and FP.Crafting.Lib and FP.Crafting.Lib()
    if not (lib and lib.GetRecipes and FP.Profit and FP.Profit.LOOKUP_PROFS) then return {} end
    if lib == farmLibrary then return farmIndex end
    local used, crafted = {}, {}
    for _, prof in ipairs(FP.Profit.LOOKUP_PROFS) do
        for spell, recipe in pairs(lib:GetRecipes(prof.id) or {}) do
            if not (lib.IsHiddenRecipe and lib:IsHiddenRecipe(spell)) then
                if recipe.craftedItemId then crafted[recipe.craftedItemId] = true end
                for id in pairs(recipe.reagents or {}) do used[id] = true end
            end
        end
    end
    for id in pairs(crafted) do if not raw[id] then used[id] = nil end end
    farmLibrary, farmIndex = lib, used
    return used
end

-- Compare the latest floor to earlier daily lows. A single scan or a
-- 30-day fallback that includes the current quote isn't a 14-day comparison.
function M.MaterialMove(a)
    if not a or a.stale or a.baselineDays ~= 14 then return nil end
    return a.pctVsAvg
end

-- Direction is independent of sort. Compare the same signed, rounded
-- percentage shown in the list, so a 0% or missing quote never moves.
function M.FarmList(items, direction, order)
    direction = direction or "up"
    local list, materials = {}, farmMaterials()
    for _, a in ipairs(items) do
        if materials[a.id] and not a.vendor then
            local move = M.MaterialMove(a)
            if direction == "all" or (move and ((direction == "up" and move > 0)
                or (direction == "down" and move < 0))) then
                list[#list+1] = a
            end
        end
    end

    -- Default ranking favors ordinary listings over thin supply and spikes.
    -- Explicit price, supply and name sorts respect the chosen column.
    local function rank(a)
        local move = M.MaterialMove(a)
        if not move then return -2 end
        if order ~= "change" and (a.signal == "SPIKE" or a.volNow < 5) then return -1 end
        return math.abs(move)
    end
    table.sort(list, function(a, b)
        if order == "value" and (not a.stale) ~= (not b.stale) then return not a.stale end
        if order == "name" then
            if a.name ~= b.name then return a.name < b.name end
        elseif order == "supply" or order == "scarce" then
            if a.volNow ~= b.volNow then
                if order == "scarce" then return a.volNow < b.volNow end
                return a.volNow > b.volNow
            end
        elseif order == "cheap" then
            if a.curMin ~= b.curMin then return a.curMin < b.curMin end
        elseif order ~= "price" and order ~= "value" then
            local x,y = rank(a),rank(b)
            if x ~= y then return x > y end
            if x == -1 and math.abs(a.pctVsAvg) ~= math.abs(b.pctVsAvg) then
                return math.abs(a.pctVsAvg) > math.abs(b.pctVsAvg)
            end
        end
        if a.curMin ~= b.curMin then return a.curMin > b.curMin end
        return a.id < b.id
    end)
    return list
end

-- Use a source the player has actually looted when possible. A spawn
-- recorded in several zones is not enough to attribute a drop to one zone.
function M.FarmSource(id)
    local db = _G.EZGGCollectedDB
    local best, count = nil, 0
    if db then
        local function check(records)
            for _, rec in pairs(records or {}) do
                local n = rec.drops and rec.drops[id]
                if rec.n and n and n > count then best, count = rec, n end
            end
        end
        check(db.npcs)
        check(db.objects)
    end
    if best then
        local map = best.s and next(best.s)
        local zone = map and not next(best.s, map) and db.maps and db.maps[map]
        return "Your loot history: " .. best.n .. (zone and zone.name and (" in " .. zone.name) or "")
    end
    if id == 8167 then return "Try the turtles in the Hinterlands." end
    local q = _G.LibQuestieDB
    if q and q.Item and q.Item.npcDrops and q.Npc and q.Npc.name and FP.Crafting.NpcLocation then
        local ok, npcs = pcall(q.Item.npcDrops, id)
        if ok and type(npcs) == "table" then
            for i = 1, math.min(#npcs, 10) do
                local found, name = pcall(q.Npc.name, npcs[i])
                if found and type(name) == "string" and name ~= "" then
                    local zone = FP.Crafting.NpcLocation(npcs[i])
                    if zone then return "Questie lists " .. name .. " in " .. zone .. "." end
                end
            end
        end
    end
end

function M.FarmValue(unitPrice)
    return math.floor(unitPrice * 20 * (1 - M.AHCut()) + 0.5)
end

function M.Radar(query, filters)
    local rdb, root = M.DB()
    local qLow = query and query ~= "" and query:lower() or nil
    local held, banked = inventoryCounts() -- one bag scan per update instead of a count per item
    local craftMats = craftingMatIDs()

    local drops, rises, deals, sellBags, watchlist, all = {}, {}, {}, {}, {}, {}

    for id in pairs(rdb.items) do
        local a = analyzeCore(id)
        if a then
            local matches = (not qLow) or a.name:lower():find(qLow, 1, true)
            if matches and M.MatchesFilters(a, filters) then
                a.watched = root.watch[id] and true or false
                a.craftMat = craftMats[id] and true or false
                a.inBags = held[id] or 0
                a.inBank = type(banked[id]) == "number" and banked[id] or 0
                a.bagValue = (a.inBags + a.inBank) * a.curMin
                all[#all + 1] = a
                if a.watched or a.craftMat then
                    watchlist[#watchlist + 1] = a
                end
                -- Movers: skip trivial <5s gray spam, old data, vendor items and moves within
                -- the item's normal day-to-day swing.
                if a.days >= 2 and a.curMin >= 500 and not a.stale and a.signal ~= "VENDOR" then
                    if a.pctVsAvg <= -a.moveGate then
                        drops[#drops + 1] = a
                    elseif a.pctVsAvg >= a.moveGate then
                        rises[#rises + 1] = a
                    end
                end
                if a.signal == "BUY" and a.curMin >= 500 then
                    deals[#deals + 1] = a
                end
                if (a.inBags + a.inBank) > 0 and (a.signal == "SELL" or (a.pctVsAvg >= 12 and not a.stale) or a.bagValue >= 5000) then
                    sellBags[#sellBags + 1] = a
                end
            end
        end
    end

    table.sort(drops, function(u, v)
        if u.pctVsAvg ~= v.pctVsAvg then return u.pctVsAvg < v.pctVsAvg end
        if u.volNow ~= v.volNow then return u.volNow > v.volNow end
        return u.curMin > v.curMin
    end)
    table.sort(rises, function(u, v)
        -- One-scan spikes (likely resets) go below the real rises.
        if (u.signal == "SPIKE") ~= (v.signal == "SPIKE") then return v.signal == "SPIKE" end
        if u.pctVsAvg ~= v.pctVsAvg then return u.pctVsAvg > v.pctVsAvg end
        if u.volNow ~= v.volNow then return u.volNow > v.volNow end
        return u.curMin > v.curMin
    end)
    table.sort(deals, function(u, v)
        if u.pctVsAvg ~= v.pctVsAvg then return u.pctVsAvg < v.pctVsAvg end
        return u.volNow > v.volNow
    end)
    table.sort(sellBags, function(u, v)
        if (u.signal == "SELL") ~= (v.signal == "SELL") then return u.signal == "SELL" end
        -- A one-scan spike's price may not hold: list it after the steady ones.
        if (u.signal == "SPIKE") ~= (v.signal == "SPIKE") then return v.signal == "SPIKE" end
        if u.pctVsAvg ~= v.pctVsAvg then return u.pctVsAvg > v.pctVsAvg end
        return u.bagValue > v.bagValue
    end)
    table.sort(watchlist, function(u, v)
        if u.watched ~= v.watched then return u.watched end
        return u.name < v.name
    end)
    table.sort(all, function(u, v)
        if u.volNow ~= v.volNow then return u.volNow > v.volNow end
        return u.curMin > v.curMin
    end)

    return { drops = drops, rises = rises, deals = deals, sellBags = sellBags, watchlist = watchlist, all = all }
end

---------------------------------------------------------------------------
-- Live Auction House Scanning (Classic Legacy AH: Fast GetAll + Passive Browse)
---------------------------------------------------------------------------
local procFrame

-- AH browse events can arrive many times a second: redraw the Market window at most every 0.3s.
local function scheduleUIUpdate()
    if not (FP.MarketUI and FP.MarketUI.Update) then return end
    if FP.Schedule then
        FP:Schedule("marketUIUpdate", 0.3, function()
            if FP.MarketUI and FP.MarketUI.Update then FP.MarketUI.Update() end
        end)
    else
        FP.MarketUI.Update()
    end
end

local function finishScan(isFull)
    local agg = scanState.agg
    local updated = 0
    local nowT = (time and time()) or 0
    if agg then
        for id, entry in pairs(agg) do
            if entry.prices and #entry.prices > 0 then
                M.RecordItemSnapshot(id, entry.name, entry.icon, entry.q, entry.prices, entry.vol, entry.cnt, nowT)
                updated = updated + 1
            end
        end
    end
    local rdb = M.DB()
    if isFull and updated > 0 then
        rdb.partialScan = nil
        rdb.lastFullScan = nowT
        rdb.scanCount = (rdb.scanCount or 0) + 1
        if scanState.cursor and scanState.cursor > 0 then
            rdb.lastScanTotal = scanState.cursor
        end
    end
    scanState.active       = false
    scanState.stage        = "idle"
    scanState.pendingStart = false
    scanState.pendingMore  = false
    scanState.maxPct       = 0
    scanState.agg          = nil
    scanState.seen         = nil
    if procFrame then procFrame:SetScript("OnUpdate", nil) end

    if isFull then
        local radar = M.Radar()
        local dealNote = #radar.deals > 0 and string.format(" · |cff33f29e%d Buy Low deals|r", #radar.deals) or ""
        local sellCount = 0
        for _, sb in ipairs(radar.sellBags) do if sb.signal == "SELL" then sellCount = sellCount + 1 end end
        local sellNote = sellCount > 0 and string.format(" · |cffffd240%d Sell High bag items|r", sellCount) or ""
        FP:Print(string.format("|cff33f29eEZGG Market scan complete:|r %d unique items updated%s%s.",
            updated, dealNote, sellNote))
    end
    if FP.MarketUI and FP.MarketUI.UpdateScanBar then FP.MarketUI.UpdateScanBar() end
    if FP.MarketUI and FP.MarketUI.UpdateShopping then FP.MarketUI.UpdateShopping() end
    if FP.MarketUI and FP.MarketUI.Update then FP.MarketUI.Update() end
    if FP.Goals and FP.Goals.Update then FP.Goals.Update() end
    if FP.CraftUI and FP.CraftUI.Update then FP.CraftUI.Update() end
    return updated
end

-- Keep prices we actually received without advancing the last full scan.
local function interruptedScan()
    M.DB().partialScan = true
    local updated = finishScan(false)
    FP:Print(string.format("|cffffb84dIncomplete AH scan.|r %d items updated. Press Scan AH again to refresh the rest.", updated))
end

local function processAuctionChunk()
    if not (scanState.active and scanState.stage == "processing" and GetAuctionItemInfo) then
        if procFrame then procFrame:SetScript("OnUpdate", nil) end
        return
    end
    local agg = scanState.agg
    local total = scanState.total
    local stopAt = math.min(total, scanState.cursor + PROCESS_BATCH_SIZE)
    for i = scanState.cursor + 1, stopAt do
        local name, texture, count, quality, _, _, _, _, _, buyoutPrice, _, _, _, _, _, _, itemId = GetAuctionItemInfo("list", i)
        if itemId and itemId > 0 and buyoutPrice and buyoutPrice > 0 then
            local qty = (count and count > 0) and count or 1
            local unitPrice = math.floor(buyoutPrice / qty + 0.5)
            if unitPrice > 0 then
                local e = agg[itemId]
                if not e then
                    e = { name = name, icon = texture, q = quality, prices = {}, vol = 0, cnt = 0 }
                    agg[itemId] = e
                end
                e.prices[#e.prices + 1] = unitPrice
                e.vol = e.vol + qty
                e.cnt = e.cnt + 1
            end
        end
    end
    scanState.cursor = stopAt
    if FP.MarketUI and FP.MarketUI.UpdateScanBar then FP.MarketUI.UpdateScanBar() end
    if scanState.cursor >= total then
        finishScan(scanState.mode == "full")
    end
end

-- Passive capture whenever the player browses ANY page of the Auction House
local function captureCurrentPage()
    if scanState.active or not (GetNumAuctionItems and GetAuctionItemInfo) then return end
    local okN, batch = pcall(GetNumAuctionItems, "list")
    if not (okN and type(batch) == "number" and batch > 0 and batch <= 200) then return end
    local agg = {}
    for i = 1, batch do
        local name, texture, count, quality, _, _, _, _, _, buyoutPrice, _, _, _, _, _, _, itemId = GetAuctionItemInfo("list", i)
        if itemId and itemId > 0 and buyoutPrice and buyoutPrice > 0 then
            local qty = (count and count > 0) and count or 1
            local unitPrice = math.floor(buyoutPrice / qty + 0.5)
            if unitPrice > 0 then
                local e = agg[itemId]
                if not e then
                    e = { name = name, icon = texture, q = quality, prices = {}, vol = 0, cnt = 0 }
                    agg[itemId] = e
                end
                e.prices[#e.prices + 1] = unitPrice
                e.vol = e.vol + qty
                e.cnt = e.cnt + 1
            end
        end
    end
    local nowT = (time and time()) or 0
    local changed = false
    for id, e in pairs(agg) do
        M.RecordItemSnapshot(id, e.name, e.icon, e.q, e.prices, e.vol, e.cnt, nowT)
        changed = true
    end
    if changed then scheduleUIUpdate() end
end

-- Modern AH (WoW: Forever 1.60.1 / C_AuctionHouse) Browse Summary helpers
local function resolveModernMeta(itemKey, itemID)
    local name, icon, quality
    if itemKey and C_AuctionHouse and C_AuctionHouse.GetItemKeyInfo then
        local okK, info = pcall(C_AuctionHouse.GetItemKeyInfo, itemKey)
        if okK and type(info) == "table" then
            name = info.itemName
            icon = info.iconFileID
            quality = info.quality
        end
    end
    if not name or not icon then
        local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
        if getInfo then
            local okI, iName, _, iQ, _, _, _, _, _, _, iTex = pcall(getInfo, itemID)
            if okI and iName and iName ~= "" then
                name = name or iName
                if quality == nil then quality = iQ end
                icon = icon or iTex
            end
        end
    end
    if not icon then
        local getInst = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
        if getInst then
            local okIn, _, _, _, _, iTex = pcall(getInst, itemID)
            if okIn and iTex then icon = iTex end
        end
    end
    if not name and C_Item and C_Item.RequestLoadItemDataByID then
        pcall(C_Item.RequestLoadItemDataByID, itemID)
    end
    return name, icon, quality
end

-- seen (optional): itemKeys already taken this scan. GetBrowseResults() returns every page so
-- far, and the client may report a page through both _UPDATED and _ADDED, so each itemKey is
-- counted once per scan. Returns rows added and how many itemKeys were new.
local function ingestModernResults(results, agg, seen)
    if type(results) ~= "table" then return 0, 0 end
    local added, fresh = 0, 0
    for _, r in ipairs(results) do
        local itemKey = r and r.itemKey
        local itemID = itemKey and itemKey.itemID
        local price = r and r.minPrice
        local qty = r and r.totalQuantity
        local isNew = true
        if seen and type(itemKey) == "table" then
            local k = tostring(itemID) .. ":" .. tostring(itemKey.itemLevel or 0) .. ":"
                .. tostring(itemKey.itemSuffix or 0) .. ":" .. tostring(itemKey.battlePetSpeciesID or 0)
            if seen[k] then isNew = false else seen[k] = true; fresh = fresh + 1 end
        end
        if isNew and itemID and itemID > 0 and price and price > 0 and qty and qty > 0 then
            local e = agg[itemID]
            if not e then
                local name, icon, q = resolveModernMeta(itemKey, itemID)
                e = { name = name, icon = icon, q = q, prices = {}, vol = 0, cnt = 0 }
                agg[itemID] = e
            end
            e.prices[#e.prices + 1] = price
            e.vol = e.vol + qty
            e.cnt = e.cnt + 1
            added = added + 1
        end
    end
    return added, fresh
end

local function modernReady()
    if C_AuctionHouse and C_AuctionHouse.IsThrottledMessageSystemReady then
        local ok, r = pcall(C_AuctionHouse.IsThrottledMessageSystemReady)
        if ok then return r and true or false end
    end
    return true
end

-- The player is on the AH Sell tab. Posting shares the AH request budget with the scan, so the
-- scan waits there: a scan request between two posts gets the next post "You're doing that too fast".
local function sellTabActive()
    local ahf = _G.AuctionHouseFrame
    if type(ahf) ~= "table" then return false end
    for _, key in ipairs({ "CommoditiesSellFrame", "ItemSellFrame" }) do
        local f = ahf[key]
        if type(f) == "table" and f.IsVisible and f:IsVisible() then return true end
    end
    return false
end

-- May the scan send its next request now? (AH not throttled, and the player isn't selling.)
local function scanMayRequest()
    if not modernReady() then return false end
    if sellTabActive() then
        if not scanState.pausedNote then
            scanState.pausedNote = true
            FP:Print("|cff33f29eEZGG Market:|r scan paused while you're on the Sell tab — it carries on when you leave it.")
        end
        return false
    end
    return true
end

local function scheduleModernNudge(fn)
    if scanState.nudgeScheduled or not (C_Timer and C_Timer.After) then return end
    scanState.nudgeScheduled = true
    C_Timer.After(0.75, function()
        scanState.nudgeScheduled = false
        if scanState.active and scanState.mode == "modern" then
            fn() -- re-checks scanMayRequest() and nudges again if it still has to wait
        end
    end)
end

local function sendModernBrowseStart()
    if not (scanState.active and scanState.mode == "modern" and C_AuctionHouse and C_AuctionHouse.SendBrowseQuery) then
        return
    end
    if not scanMayRequest() then
        scanState.pendingStart = true
        scheduleModernNudge(sendModernBrowseStart)
        return
    end
    scanState.pendingStart = false
    local ok = pcall(C_AuctionHouse.SendBrowseQuery, { searchString = "", sorts = {}, filters = {}, itemClassFilters = {} })
    if not ok then interruptedScan() end
end

local function requestNextModernBatch()
    if not (scanState.active and scanState.mode == "modern") then return end
    if C_AuctionHouse and C_AuctionHouse.HasFullBrowseResults then
        local okF, full = pcall(C_AuctionHouse.HasFullBrowseResults)
        if okF and full then
            -- A failed browse may leave "full" set on the now-closed result set.
            if scanState.failedPage then return interruptedScan() end
            finishScan(true)
            return
        end
    end
    if not (C_AuctionHouse and C_AuctionHouse.RequestMoreBrowseResults) then
        if C_AuctionHouse and C_AuctionHouse.HasFullBrowseResults then interruptedScan()
        else finishScan(true) end
        return
    end
    if not scanMayRequest() then
        scanState.pendingMore = true
        scheduleModernNudge(requestNextModernBatch)
        return
    end
    scanState.pendingMore = false
    if not pcall(C_AuctionHouse.RequestMoreBrowseResults) then
        interruptedScan()
    elseif scanState.failedPage and C_Timer and C_Timer.After then
        local agg = scanState.agg
        C_Timer.After(15, function()
            if scanState.active and scanState.agg == agg and scanState.failedPage then interruptedScan() end
        end)
    end
end

local function handleModernBrowseBatch(results)
    if type(results) ~= "table" then return end
    if scanState.active and scanState.mode == "modern" then
        scanState.seen = scanState.seen or {}
        local added, fresh = ingestModernResults(results, scanState.agg, scanState.seen)
        if fresh == 0 and (scanState.batches or 0) > 0 then
            -- Nothing new: a second notice for a page already taken (and already followed by a
            -- "request more"). Only finish if the server says that was everything.
            if C_AuctionHouse and C_AuctionHouse.HasFullBrowseResults then
                local okF, full = pcall(C_AuctionHouse.HasFullBrowseResults)
                if okF and full and not scanState.failedPage then finishScan(true) end
            end
            return
        end
        scanState.failedPage = false
        scanState.stage = "processing"
        scanState.batches = (scanState.batches or 0) + 1
        scanState.cursor = scanState.cursor + added
        if scanState.total and scanState.total > 0 then
            local rawPct = math.min(99, math.floor((scanState.cursor / scanState.total) * 100))
            scanState.maxPct = math.max(scanState.maxPct or 0, rawPct)
        end
        if FP.MarketUI and FP.MarketUI.UpdateScanBar then FP.MarketUI.UpdateScanBar() end
        requestNextModernBatch()
    else
        -- Passive browse capture while searching/browsing the AH normally!
        local agg = {}
        local added = ingestModernResults(results, agg)
        if added > 0 then
            local nowT = (time and time()) or 0
            for id, e in pairs(agg) do
                M.RecordItemSnapshot(id, e.name, e.icon, e.q, e.prices, e.vol, e.cnt, nowT)
            end
            scheduleUIUpdate()
        end
    end
end

function M.CanFullScan()
    if not M.IsAHOpen() then return false, "Open the Auction House first." end
    if isModernAH() then
        return true, nil
    end
    if not (CanSendAuctionQuery and QueryAuctionItems) then
        return false, "Auction House API unavailable."
    end
    local ok, canQuery, canGetAll = pcall(CanSendAuctionQuery)
    if not ok then return false, "Auction House API unavailable." end
    if canGetAll then return true, nil end
    if canQuery then return false, "Fast Full Scan is on Blizzard's 15-min cooldown (passive browse capture is active!)." end
    return false, "Auction House is busy — wait a moment."
end

function M.StartFullScan()
    if scanState.active then
        FP:Print("EZGG Market scan is already running...")
        return false
    end
    local can, reason = M.CanFullScan()
    if not can then
        FP:Print("|cffffd240Cannot start Full Scan:|r " .. (reason or "unavailable"))
        return false
    end
    scanState.active       = true
    scanState.stage        = "querying"
    scanState.cursor       = 0
    scanState.batches      = 0
    scanState.retried      = false
    scanState.failedPage   = false
    scanState.pendingStart = false
    scanState.pendingMore  = false
    scanState.agg          = {}
    scanState.seen         = {}
    scanState.pausedNote   = false
    scanState.startedAt    = (GetTime and GetTime()) or 0

    if isModernAH() then
        local rdb = M.DB()
        scanState.mode   = "modern"
        scanState.maxPct = 0
        -- On scan #1 we don't know total AH size yet (0 = show live item count instead of guessing %);
        -- on scan #2+ use the recorded server size with strictly monotonic percentage!
        scanState.total  = (rdb.lastScanTotal and rdb.lastScanTotal > 100) and rdb.lastScanTotal or 0
        FP:Print("|cff33f29eEZGG Market:|r Scanning Auction House...")
        if FP.MarketUI and FP.MarketUI.UpdateScanBar then FP.MarketUI.UpdateScanBar() end
        sendModernBrowseStart()
        return true
    end

    scanState.mode  = "full"
    scanState.total = 0
    FP:Print("|cff33f29eEZGG Market:|r Requesting full Auction House snapshot...")
    if FP.MarketUI and FP.MarketUI.UpdateScanBar then FP.MarketUI.UpdateScanBar() end
    pcall(QueryAuctionItems, "", nil, nil, 0, nil, nil, true, false, nil)
    return true
end

function M.CancelScan()
    if not scanState.active then return end
    scanState.active       = false
    scanState.stage        = "idle"
    scanState.pendingStart = false
    scanState.pendingMore  = false
    scanState.agg          = nil
    scanState.seen         = nil
    if procFrame then procFrame:SetScript("OnUpdate", nil) end
    if FP.MarketUI and FP.MarketUI.UpdateScanBar then FP.MarketUI.UpdateScanBar() end
end

-- Seed sample history only for offline simulator / demo if explicitly requested (never in live play!)
function M.CountItems()
    local rdb = M.DB()
    local n = 0
    for _ in pairs(rdb.items) do n = n + 1 end
    return n
end

---------------------------------------------------------------------------
-- Item Tooltip Integration (Live EZGG Market Price, % vs Avg & Volume!)
---------------------------------------------------------------------------
local function addAuctionPrice(tt, a, compact)
    local tag
    if a.signal == "BUY" then
        tag = string.format("|cff33f29e%d%% BUY|r", a.pctVsAvg)
    elseif a.signal == "SELL" then
        tag = string.format("|cffffd240+%d%% SELL|r", a.pctVsAvg)
    elseif a.signal == "SPIKE" then
        tag = string.format("|cffff9f43+%d%% spike?|r", a.pctVsAvg)
    elseif a.stale then
        tag = "|cffffb84dOld price|r"
    elseif compact then
        tag = "|cffadb8c8" .. M.FormatAge(a.last) .. "|r"
    elseif a.days >= 2 then
        tag = string.format("|cffd0d9e8%+d%% vs usual|r", a.pctVsAvg)
    else
        tag = "|cffd0d9e8" .. tostring(a.volNow) .. " listed|r"
    end
    tt:AddDoubleLine("|cff55daff" .. M.HouseName() .. "|r  " .. tag, M.FormatGold(a.curMin))
    if a.signal == "VENDOR" then
        tt:AddDoubleLine("|cffc4cedeBuy from vendor|r", M.FormatGold(math.floor(a.vendor + 0.5)))
    end
end

local function addMarketTooltip(tt, itemID, data, link)
    if not (tt and tt.AddDoubleLine and itemID and itemID > 0) then return end
    local _, root = M.DB()
    if root.tooltips == false then return end
    local a = M.Summary(itemID)
    local other = M.OtherHouse()
    local op, oseen = M.Price(itemID, other)
    -- Keep AH quotes available if gear metadata isn't readable in this tooltip.
    local ok, v, reason, personal
    if M.DisenchantValue then ok, v, reason, personal = pcall(M.DisenchantValue, itemID, link) end
    local hasDE = ok and (v or reason)
    if not (a or op or hasDE) then return end
    local expanded = hasDE and IsShiftKeyDown and IsShiftKeyDown()
    local hint = ""
    if hasDE and not expanded then
        hint = "|cffc4cedeShift for details|r"
    elseif a then
        hint = "|cffadb8c8" .. M.FormatAge(a.last) .. "|r"
    end
    if tt.AddLine then tt:AddLine(" ") end
    tt:AddDoubleLine("|cff41ffafEZGG Market|r", hint)
    if a then addAuctionPrice(tt, a, hasDE and not expanded) end
    if op then
        tt:AddDoubleLine("|cff8dbfff" .. M.HouseName(other) .. "|r  |cffadb8c8" .. M.FormatAge(oseen) .. "|r",
            M.FormatGold(op))
    end
    if hasDE then M.AddDisenchantTooltip(tt, itemID, data, v, reason, personal, expanded) end
end

FP:On("PLAYER_LOGIN", function()
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, data)
            if not (tt and data and data.id) then return end
            pcall(addMarketTooltip, tt, data.id, data, data.hyperlink)
        end)
    elseif GameTooltip and GameTooltip.HookScript then
        GameTooltip:HookScript("OnTooltipSetItem", function(tt)
            if not tt.GetItem then return end
            local _, link = tt:GetItem()
            local id = link and tonumber(link:match("item:(%d+)"))
            if id then pcall(addMarketTooltip, tt, id, nil, link) end
        end)
    end
end)

---------------------------------------------------------------------------
-- Auction House Events
---------------------------------------------------------------------------
-- WoW: Forever bug: C_AuctionHouse.CalculateCommodityDeposit / CalculateItemDeposit can return
-- nil, and Blizzard's Sell tab then errors on "GetMoney() >= deposit" every time the AH sends a
-- request, so the Create Auction button never updates and stays greyed out. Treat an unknown
-- deposit as 0 so the button check completes (the server still charges the real deposit).
local function guardSellFrameDeposit(frame)
    if type(frame) ~= "table" or frame.ezggDepositGuard then return end
    local orig = frame.GetDepositAmount
    if type(orig) ~= "function" then return end
    frame.ezggDepositGuard = true
    frame.GetDepositAmount = function(self, ...)
        local ok, deposit = pcall(orig, self, ...)
        if ok and type(deposit) == "number" then return deposit end
        return 0
    end
end

function M.GuardSellFrames()
    local ahf = _G.AuctionHouseFrame
    if type(ahf) ~= "table" then return end
    guardSellFrameDeposit(ahf.CommoditiesSellFrame)
    guardSellFrameDeposit(ahf.ItemSellFrame)
end

-- Blizzard opens/closes bags during the auction window transition. Let that
-- finish before touching sell frames or building the dock. Both event paths
-- share the same pending callback and only the final open state matters.
local function syncAuctionUI()
    local sample = FP.Blocked and FP.Blocked.SampleBags
    if sample then sample("before-auction-ui") end
    if ahOpen then
        pcall(M.GuardSellFrames)
        if FP.MarketUI and FP.MarketUI.OnAHShow then FP.MarketUI.OnAHShow() end
    elseif FP.MarketUI and FP.MarketUI.OnAHClosed then
        FP.MarketUI.OnAHClosed()
    end
    if sample then sample("after-auction-ui") end
end

local function onAHShow()
    ahOpen = true
    openHouse = M.DetectHouse()
    if openHouse == NEUTRAL and not M._neutralNoted then
        M._neutralNoted = true
        FP:Print("Neutral Auction House: EZGG keeps its prices separate from your faction's (15% cut here).")
    end
    invReady = true
    FP:Schedule("marketAuctionUI", 0, syncAuctionUI)
end

local function onAHClosed()
    ahOpen = false
    M.CancelScan()
    M.CancelQuickBuy()
    openHouse = nil
    FP:Schedule("marketAuctionUI", 0, syncAuctionUI)
end

-- Hook commodity purchases so EZGG auto-checks off bought crafting mats immediately (before mail pickup!)
local purchaseHooked = false
local function ensurePurchaseHook()
    if purchaseHooked or not (hooksecurefunc and C_AuctionHouse) then return end
    if C_AuctionHouse.ConfirmCommoditiesPurchase then
        pcall(hooksecurefunc, C_AuctionHouse, "ConfirmCommoditiesPurchase", function(itemID, quantity)
            if itemID and quantity and quantity > 0
                and not (pendingPurchase and pendingPurchase.id == itemID and pendingPurchase.qty == quantity) then
                pendingPurchase = { id = itemID, qty = quantity }
            end
        end)
        purchaseHooked = true
    end
end

-- Keep EZGGMarketDB bounded: drop daily candles older than the history window, and items
-- not seen on the AH for that long (watched items are kept), on every realm-faction.
function M.PruneHistory(nowT)
    if not EZGGMarketDB or not EZGGMarketDB.realms then return 0 end
    nowT = nowT or (time and time()) or 0
    if nowT <= 0 then return 0 end
    local cutoffDay = currentDay(nowT) - MAX_HISTORY_DAYS
    local cutoffT = nowT - MAX_HISTORY_DAYS * DAY_SEC
    local watch = EZGGMarketDB.watch or {}
    local removed = 0
    analyzeCache = {}
    for _, rdb in pairs(EZGGMarketDB.realms) do
        for id, rec in pairs(rdb.items or {}) do
            local hist = rec.hist
            if hist then
                local keep = {}
                for _, c in ipairs(hist) do
                    if (c.d or 0) >= cutoffDay then keep[#keep + 1] = c end
                end
                if #keep ~= #hist then rec.hist = keep end
            end
            if rec.hr then
                local keep = {}
                for _, h in ipairs(rec.hr) do
                    if (h.t or 0) >= nowT - HOURLY_KEEP_SEC then keep[#keep + 1] = h end
                end
                rec.hr = #keep > 0 and keep or nil
            end
            if not watch[id] and (rec.last or 0) < cutoffT then
                rdb.items[id] = nil
                removed = removed + 1
            end
        end
    end
    return removed
end

FP:On("PLAYER_LOGIN", function() pcall(M.PruneHistory) end)
FP:On("PLAYER_LOGIN", function() pcall(M.ReconcileMail) end) -- expire 30-day-old mail entries
FP:On("PLAYER_LOGIN", ensurePurchaseHook)

FP:On("COMMODITY_SEARCH_RESULTS_UPDATED", function(_, itemID)
    applyCommodityQuantityPrefill(itemID)
    if quickBuy.id and itemID == quickBuy.id and (quickBuy.stage == "searching" or quickBuy.stage == "ready"
        or quickBuy.stage == "noquote") and quickBuy.kind ~= "item" then
        local taken, avail, avgUnit, total = computeLiveCommodityQuote(itemID, quickBuy.wantQty)
        quickBuy.kind = "commodity"
        quickBuy.buyQty = taken
        quickBuy.avail = avail
        quickBuy.unitPrice = avgUnit
        quickBuy.totalPrice = total
        quickBuy.stage = "ready"
        if FP.MarketUI and FP.MarketUI.UpdateShopping then FP.MarketUI.UpdateShopping() end
    end
end)

FP:On("COMMODITY_PRICE_UPDATED", function(_, updatedUnitPrice, updatedTotalPrice)
    if quickBuy.stage == "locking" or quickBuy.stage == "confirm" then
        if updatedUnitPrice and updatedUnitPrice > 0 then quickBuy.unitPrice = updatedUnitPrice end
        if updatedTotalPrice and updatedTotalPrice > 0 then quickBuy.totalPrice = updatedTotalPrice end
        local quoted = quickBuy.quotedUnit or 0
        if quoted > 0 and (quickBuy.unitPrice or 0) > quoted * 1.10 then
            FP:Print(string.format("|cffff9f43EZGG Shop:|r Price went up from %s to %s each — check the total before you confirm.",
                M.FormatGold(quoted), M.FormatGold(quickBuy.unitPrice)))
        end
        quickBuy.confirmReadyAt = (GetTime and GetTime() or 0) + 0.6
        quickBuy.stage = "confirm"
        if FP.MarketUI and FP.MarketUI.UpdateShopping then FP.MarketUI.UpdateShopping() end
    end
end)

FP:On("COMMODITY_PRICE_UNAVAILABLE", function()
    if quickBuy.stage == "locking" or quickBuy.stage == "confirm" then
        FP:Print("|cffffd240EZGG Shop:|r That listing just sold — click the item again to refresh the price.")
        quickBuy.stage = "ready"
        if FP.MarketUI and FP.MarketUI.UpdateShopping then FP.MarketUI.UpdateShopping() end
    end
end)

FP:On("COMMODITY_PURCHASE_SUCCEEDED", function()
    if pendingPurchase and pendingPurchase.id then
        local qty = pendingPurchase.qty or 1
        addToLedger(pendingPurchase.id, qty)
        if pendingPurchase.name then
            local costTxt = (pendingPurchase.total and pendingPurchase.total > 0)
                and (" for " .. M.ExactGold(pendingPurchase.total)) or ""
            FP:Print(string.format("|cff33f29eBought %dx %s|r%s (check your mailbox!).", qty, pendingPurchase.name, costTxt))
        end
        pendingPurchase = nil
        quickBuy.stage = "idle"
        quickBuy.id, quickBuy.name = nil, nil
        if FP.MarketUI and FP.MarketUI.UpdateShopping then FP.MarketUI.UpdateShopping() end
    end
end)

-- Per-stack (item) listings: results for the item being bought -> offer its cheapest stack.
-- The item's AH info arrived: open it in the AH window, as the shopping list meant to.
FP:On("ITEM_KEY_ITEM_INFO_RECEIVED", function(_, itemID)
    local key = pendingSelect
    if not (key and key.itemID == itemID) then return end
    pendingSelect = nil
    local ahf = _G.AuctionHouseFrame
    if ahf and ahf.IsShown and ahf:IsShown() and ahf.SelectBrowseResult and quickBuy.id == itemID then
        pcall(ahf.SelectBrowseResult, ahf, { itemKey = key })
    end
end)

FP:On("ITEM_SEARCH_RESULTS_UPDATED", function(_, itemKey)
    local itemID = type(itemKey) == "table" and itemKey.itemID
    if not (quickBuy.id and itemID == quickBuy.id) then return end
    if quickBuy.kind == "commodity" then return end
    if quickBuy.stage == "searching" or quickBuy.stage == "ready" or quickBuy.stage == "noquote" then
        quoteItem(itemKey)
        refreshShopUI()
    end
end)

-- A stack bought: count it, then offer the next one until you have enough.
FP:On("AUCTION_HOUSE_PURCHASE_COMPLETED", function(_, auctionID)
    local pp = pendingPurchase
    if not (pp and pp.auctionID and (auctionID == nil or auctionID == pp.auctionID)) then return end
    pendingPurchase = nil
    addToLedger(pp.id, pp.qty)
    FP:Print(string.format("|cff33f29eBought %dx %s|r for %s (check your mailbox!).",
        pp.qty, pp.name or "item", M.ExactGold(pp.total or 0)))
    if quickBuy.kind == "item" and quickBuy.id == pp.id then
        quickBuy.wantQty = (quickBuy.wantQty or 0) - pp.qty
        if quickBuy.wantQty > 0 then
            researchItem()
        else
            quickBuy.stage = "idle"
            quickBuy.id, quickBuy.name, quickBuy.kind, quickBuy.auctionID = nil, nil, nil, nil
        end
    end
    refreshShopUI()
end)

-- The AH refused (the stack sold to someone else, not enough gold...): offer the next stack.
FP:On("AUCTION_HOUSE_SHOW_ERROR", function()
    if quickBuy.kind == "item" and quickBuy.stage == "pending" and pendingPurchase and pendingPurchase.auctionID then
        pendingPurchase = nil
        FP:Print("|cffffd240EZGG Shop:|r The AH refused that stack (sold already, or not enough gold). Picking the next cheapest.")
        researchItem()
        refreshShopUI()
    end
end)

FP:On("COMMODITY_PURCHASE_FAILED", function()
    pendingPurchase = nil
    if quickBuy.stage == "pending" or quickBuy.stage == "confirm" or quickBuy.stage == "locking" then
        quickBuy.stage = "ready"
        if FP.MarketUI and FP.MarketUI.UpdateShopping then FP.MarketUI.UpdateShopping() end
    end
end)

FP:On("BAG_UPDATE_DELAYED", function()
    invReady = true
    M.ReconcileMail()
    if M.IsAHOpen() and FP.MarketUI and FP.MarketUI.UpdateShopping then
        FP.MarketUI.UpdateShopping()
    end
    -- Posting, selling or banking an item: the Market window's bag counts must follow at once.
    scheduleUIUpdate()
end)

-- Inbox contents: purchases taken from the mail (even if used straight away) are delivered.
FP:On("MAIL_INBOX_UPDATE", function()
    invReady = true
    M.ReconcileMail(nil, mailboxContents())
end)

FP:On("AUCTION_HOUSE_SHOW", function()
    ensurePurchaseHook()
    onAHShow()
end)
FP:On("AUCTION_HOUSE_CLOSED", onAHClosed)
FP:On("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(_, kind)
    if Enum and Enum.PlayerInteractionType and kind == Enum.PlayerInteractionType.Auctioneer then
        onAHShow()
    end
end)
FP:On("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(_, kind)
    if Enum and Enum.PlayerInteractionType and kind == Enum.PlayerInteractionType.Auctioneer then
        onAHClosed()
    end
end)

-- Modern AH (C_AuctionHouse) events: full browse summary scan + passive browse capture
FP:On("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", function()
    if not (C_AuctionHouse and C_AuctionHouse.GetBrowseResults) then return end
    local okR, results = pcall(C_AuctionHouse.GetBrowseResults)
    if okR and type(results) == "table" then
        handleModernBrowseBatch(results)
    end
end)

FP:On("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", function(_, addedResults)
    if type(addedResults) == "table" then
        handleModernBrowseBatch(addedResults)
    elseif C_AuctionHouse and C_AuctionHouse.GetBrowseResults then
        local okR, results = pcall(C_AuctionHouse.GetBrowseResults)
        if okR and type(results) == "table" then
            handleModernBrowseBatch(results)
        end
    end
end)

FP:On("AUCTION_HOUSE_THROTTLED_SYSTEM_READY", function()
    if not (scanState.active and scanState.mode == "modern") then return end
    if scanState.pendingStart then
        sendModernBrowseStart()
    elseif scanState.pendingMore then
        requestNextModernBatch()
    end
end)

FP:On("AUCTION_HOUSE_BROWSE_FAILURE", function()
    if not (scanState.active and scanState.mode == "modern") then return end
    -- Retry a failed page once per scan, respecting the Sell tab and AH throttle.
    if scanState.cursor > 0 and not scanState.retried and C_Timer and C_Timer.After then
        scanState.retried, scanState.failedPage = true, true
        local agg, batches = scanState.agg, scanState.batches
        C_Timer.After(1, function()
            if scanState.active and scanState.agg == agg and scanState.batches == batches then
                requestNextModernBatch()
            end
        end)
    else
        interruptedScan()
    end
end)

FP:On("AUCTION_ITEM_LIST_UPDATE", function()
    if scanState.active and scanState.stage == "querying" then
        local okN, batch = pcall(GetNumAuctionItems, "list")
        batch = (okN and type(batch) == "number") and batch or 0
        if batch <= 0 then
            finishScan(scanState.mode == "full")
            return
        end
        scanState.stage  = "processing"
        scanState.total  = batch
        scanState.cursor = 0
        if not procFrame and CreateFrame then
            procFrame = CreateFrame("Frame")
        end
        if procFrame then
            procFrame:SetScript("OnUpdate", processAuctionChunk)
        else
            -- Headless test fallback: process synchronously
            while scanState.active and scanState.stage == "processing" do
                processAuctionChunk()
            end
        end
    else
        captureCurrentPage()
    end
end)
