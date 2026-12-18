-- EZGG: gold per hour. A farming session adds up what you earn while you play:
--   * Coin: money looted and quest gold (from the gold ledger).
--   * Items: what you looted, at what it sells for: the AH price after the AH's cut, or the
--     vendor price when that's more or the item can't go on the AH. Few listings = a guess.
--   * Costs: repairs, plus the potions, food and ammo you used, at what they cost to replace.
-- Selling to a vendor or on the AH isn't counted again: it only turns looted items into gold.
-- Only active time counts: a gap of more than 5 minutes is a break. Sessions start by
-- themselves on your first kill or loot (or /ezgg session) and end after 30 idle minutes.
-- Raids don't start or feed one (the guild takes the loot, so it isn't farming); a session
-- you start yourself counts everywhere, raids included.
-- Kept per character in EZGGCharDB.session: the running one and the last 50.
local _, FP = ...
local S = {}
FP.Session = S

S.IDLE = 300          -- seconds without activity that count as a break
S.END_AFTER = 1800    -- a session idle this long is over
local KEEP = 50
local LOOT_GRACE = 3  -- seconds after the loot window closes that new items still count as loot
local THIN = 5        -- fewer AH listings than this and the price is a guess

local function plain(v) if issecretvalue and issecretvalue(v) then return nil end return v end
local function str(v) v = plain(v); return (type(v) == "string" and v ~= "") and v or nil end
local function now() return (time and time()) or 0 end
local function clock() return (GetTime and GetTime()) or 0 end

function S.Store()
    FP.db.session = FP.db.session or {}
    local s = FP.db.session
    if s.auto == nil then s.auto = true end
    s.hist = s.hist or {}
    return s
end

function S.Current() return FP.db and FP.db.session and FP.db.session.cur or nil end

local function inRaid()
    if not IsInInstance then return false end
    local ok, inside, itype = pcall(IsInInstance)
    if not ok or (issecretvalue and (issecretvalue(inside) or issecretvalue(itype))) then return false end
    return inside == true and itype == "raid"
end
S.InRaid = inRaid

-- An auto-started session ignores raids.
local function ignored(c) return c and c.auto and inRaid() end

---------------------------------------------------------------------------
-- Starting, stopping, active time
---------------------------------------------------------------------------
local ticker

local function refreshHUD()
    if FP.UI and FP.UI.UpdateCounter then pcall(FP.UI.UpdateCounter) end
end

local function startTicker()
    if ticker or not (C_Timer and C_Timer.NewTicker) then return end
    ticker = C_Timer.NewTicker(15, function()
        local c = S.Current()
        if c and now() - (c.last or 0) > S.END_AFTER then S.Stop(true) end
        refreshHUD()
        if not S.Current() and ticker then ticker:Cancel(); ticker = nil end
    end)
end

function S.Start(auto)
    local st = S.Store()
    if st.cur then S.Stop(true) end
    local t = now()
    st.cur = { start = t, last = t, active = 0, coin = 0, quest = 0, repair = 0,
               items = {}, used = {}, kills = 0, mobs = {}, maps = {}, auto = auto and true or nil }
    startTicker()
    refreshHUD()
    return st.cur
end

-- Something happened: the time since the last thing counts unless it was a break.
function S.Touch()
    local c = S.Current()
    if not c or ignored(c) then return end
    local t = now()
    if c.last and t - c.last > S.END_AFTER then
        S.Stop(true)
        return
    end
    local gap = t - (c.last or t)
    if gap > 0 and gap <= S.IDLE then c.active = c.active + gap end
    c.last = t
end

-- Seconds played in session c, counting the time since the last activity unless it's a break.
function S.Active(c)
    c = c or S.Current()
    if not c then return 0 end
    local gap = now() - (c.last or now())
    return (c.active or 0) + ((gap > 0 and gap <= S.IDLE) and gap or 0)
end

function S.IsPaused(c)
    c = c or S.Current()
    return c and (now() - (c.last or 0)) > S.IDLE or false
end

-- The running session, ending it first if it has been idle too long.
local function live()
    local c = S.Current()
    if c and now() - (c.last or 0) > S.END_AFTER then S.Stop(true); c = nil end
    if ignored(c) then return nil end
    return c
end

-- Auto-start: a kill or loot with no session running.
local function ensure()
    local c = live()
    if c then return c end
    if S.Current() or inRaid() or not S.Store().auto then return nil end
    return S.Start(true)
end

---------------------------------------------------------------------------
-- Prices
---------------------------------------------------------------------------
local function itemInfo(id)
    local fn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not fn then return nil end
    local ok, name, _, quality, _, _, _, _, _, _, _, sell, classID, _, bind = pcall(fn, id)
    if not ok then return nil end
    return str(name), plain(quality), plain(sell), plain(classID), plain(bind)
end

local function instantClass(id)
    local fn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not fn then return nil end
    local ok, _, _, _, _, _, classID = pcall(fn, id)
    return ok and plain(classID) or nil
end

local function ahCut()
    local M = FP.Market
    return (M and M.AHCut and M.AHCut()) or 0.05
end

-- What one of an item is worth to you when you loot it: copper, where from, and whether
-- it's a guess (few listings or an old price).
function S.ItemValue(id)
    local _, _, sell, classID, bind = itemInfo(id)
    local vendor = (type(sell) == "number" and sell > 0) and sell or 0
    if bind == 1 or classID == 12 then return vendor, "vendor", false end  -- soulbound, quest item
    local M = FP.Market
    local a = M and M.Summary and M.Summary(id)
    if a and (a.curMin or 0) > 0 then
        local price = math.min(a.curMin, (a.baseline and a.baseline > 0) and a.baseline or a.curMin)
        local net = math.floor(price * (1 - ahCut()) + 0.5)
        if vendor >= net then return vendor, "vendor", false end
        return net, "ah", (a.volNow or 0) < THIN or a.stale == true
    end
    return vendor, "vendor", false
end

-- What one of an item costs to replace: the vendor's price, else the AH's, else a guess
-- from what a vendor pays for it.
function S.ItemCost(id)
    local M = FP.Market
    local a = M and M.Summary and M.Summary(id)
    if a and a.vendor and a.vendor > 0 then return a.vendor, false end
    if a and (a.curMin or 0) > 0 then return a.curMin, (a.volNow or 0) < THIN end
    local _, _, sell = itemInfo(id)
    if type(sell) == "number" and sell > 0 then return sell * 4, true end
    return 0, true
end

---------------------------------------------------------------------------
-- Bags: what came in from loot, what consumables were used up
---------------------------------------------------------------------------
local bags           -- [itemID] = count, the last time we looked
local open = {}      -- windows that move items for other reasons
local lootOpen, lootClosedAt = false, -100

local USED_CLASSES = { [0] = true, [6] = true }   -- consumables, ammo

local function countBags()
    local out = {}
    local Cn = C_Container
    if not (Cn and Cn.GetContainerNumSlots and Cn.GetContainerItemInfo) then return nil end
    local ids = (FP.Items and FP.Items.BagIDs and FP.Items.BagIDs()) or { 0, 1, 2, 3, 4 }
    for _, bag in ipairs(ids) do
        local okN, n = pcall(Cn.GetContainerNumSlots, bag)
        n = okN and plain(n) or 0
        for slot = 1, (type(n) == "number" and n or 0) do
            local ok, info = pcall(Cn.GetContainerItemInfo, bag, slot)
            if ok and type(info) == "table" then
                local id, cnt = plain(info.itemID), plain(info.stackCount)
                if type(id) == "number" then out[id] = (out[id] or 0) + (type(cnt) == "number" and cnt or 1) end
            end
        end
    end
    return out
end

local function looting()
    return lootOpen or (clock() - lootClosedAt) <= LOOT_GRACE
end

local function busyElsewhere()
    for _, on in pairs(open) do if on then return true end end
    return false
end

function S.ResetBags() bags = countBags() end

function S.OnBags()
    local st = FP.db and S.Store()
    if not st then return end
    if not (st.cur or st.auto) then bags = nil; return end
    local cur = countBags()
    if not cur then return end
    if not bags then bags = cur; return end
    local gained, usedUp = {}, {}
    for id, n in pairs(cur) do
        local d = n - (bags[id] or 0)
        if d > 0 then gained[id] = d end
    end
    for id, n in pairs(bags) do
        local d = n - (cur[id] or 0)
        if d > 0 then usedUp[id] = d end
    end
    bags = cur
    if looting() and next(gained) then
        local c = ensure()
        if c then
            for id, d in pairs(gained) do c.items[id] = (c.items[id] or 0) + d end
            S.Touch()
        end
    end
    local c = live()
    if c and not busyElsewhere() and not looting() then
        local any = false
        for id, d in pairs(usedUp) do
            if USED_CLASSES[instantClass(id) or -1] then c.used[id] = (c.used[id] or 0) + d; any = true end
        end
        if any then S.Touch() end  -- shooting, drinking: you're playing
    end
    refreshHUD()
end

---------------------------------------------------------------------------
-- Gold (from the ledger), kills
---------------------------------------------------------------------------
function S.OnLedger(cat, amount)
    if cat == "loot" and amount > 0 then
        local c = ensure()
        if c then c.coin = c.coin + amount; S.Touch() end
    elseif cat == "quest" and amount > 0 then
        local c = live()
        if c then c.quest = c.quest + amount; S.Touch() end
    elseif cat == "repair" and amount < 0 then
        local c = live()
        if c then c.repair = c.repair - amount end
    end
    refreshHUD()
end

local recentKills = {}

local function mapID()
    if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
    local ok, m = pcall(C_Map.GetBestMapForUnit, "player")
    m = ok and plain(m) or nil
    return type(m) == "number" and m or nil
end

function S.NoteKill(guid)
    guid = str(guid)
    if not guid then return end
    local kind, id = guid:match("^([^%-]+)%-[^%-]+%-[^%-]+%-[^%-]+%-[^%-]+%-(%d+)%-")
    if kind ~= "Creature" and kind ~= "Vehicle" then return end
    local t = clock()
    for g, at in pairs(recentKills) do if t - at > 10 then recentKills[g] = nil end end
    if recentKills[guid] then return end
    recentKills[guid] = t
    local c = ensure()
    if not c then return end
    c.kills = c.kills + 1
    id = tonumber(id)
    if id then c.mobs[id] = (c.mobs[id] or 0) + 1 end
    local m = mapID()
    if m then c.maps[m] = (c.maps[m] or 0) + 1 end
    S.Touch()
    refreshHUD()
end

---------------------------------------------------------------------------
-- Totals
---------------------------------------------------------------------------
local function repSince(t0, t1)
    local r = FP.db and FP.db.reputation
    local out = {}
    if not (r and r.log) then return out end
    for _, e in ipairs(r.log) do
        local at = e.at or 0
        if at >= t0 and (not t1 or at <= t1) and (e.d or 0) > 0 and e.f then
            out[e.f] = (out[e.f] or 0) + e.d
        end
    end
    return out
end

local function factionName(id)
    local f = FP.db and FP.db.reputation and FP.db.reputation.f
    return (f and f[id] and f[id].n) or ("faction " .. tostring(id))
end

local function itemName(id)
    local name = itemInfo(id)
    if name then return name end
    if C_Item and C_Item.GetItemNameByID then
        local ok, n = pcall(C_Item.GetItemNameByID, id)
        if ok and str(n) then return n end
    end
    return "item " .. tostring(id)
end

local function topKey(t)
    local best, bn
    for k, n in pairs(t or {}) do if not bn or n > bn then best, bn = k, n end end
    return best
end

-- Everything about a session, priced now.
function S.Summary(c)
    c = c or S.Current()
    if not c then return nil end
    local res = { active = S.Active(c), coin = c.coin or 0, quest = c.quest or 0, repair = c.repair or 0,
                  items = 0, used = 0, guesses = 0, loot = {}, kills = c.kills or 0,
                  paused = S.IsPaused(c), start = c.start }
    for id, n in pairs(c.items or {}) do
        local v, _, guess = S.ItemValue(id)
        res.items = res.items + v * n
        if guess and v > 0 then res.guesses = res.guesses + 1 end
        res.loot[#res.loot + 1] = { id = id, n = n, v = v * n, guess = guess }
    end
    table.sort(res.loot, function(a, b) return a.v > b.v end)
    for id, n in pairs(c.used or {}) do
        local cost = S.ItemCost(id)
        res.used = res.used + cost * n
    end
    res.earned = res.coin + res.quest + res.items
    res.costs = res.repair + res.used
    res.net = res.earned - res.costs
    local hours = res.active / 3600
    res.perHour = hours > 0 and res.net / hours or 0
    res.killsPerHour = hours > 0 and res.kills / hours or 0
    res.rep = {}
    for id, n in pairs(repSince(c.start or 0, c.stop)) do
        res.rep[#res.rep + 1] = { id = id, name = factionName(id), n = n, perHour = hours > 0 and n / hours or 0 }
    end
    table.sort(res.rep, function(a, b) return a.n > b.n end)
    res.map, res.mob = topKey(c.maps), topKey(c.mobs)
    return res
end

-- Compact gold for the HUD: "42g", "8.5g", "75s".
function S.Short(copper)
    copper = math.floor(copper or 0)
    local neg = copper < 0
    copper = math.abs(copper)
    local s
    if copper >= 100000 then s = string.format("%dg", math.floor(copper / 10000 + 0.5))
    elseif copper >= 10000 then s = string.format("%.1fg", copper / 10000)
    else s = string.format("%ds", math.floor(copper / 100)) end
    return (neg and "-" or "") .. s
end

local function minutes(sec)
    local m = math.floor(sec / 60)
    if m >= 60 then return string.format("%dh %02dm", math.floor(m / 60), m % 60) end
    return string.format("%d min", m)
end
S.Minutes = minutes

-- The status bar's text, or nil when there's no session to show.
function S.HUDText()
    local c = S.Current()
    if not c then return nil end
    local res = S.Summary(c)
    if res.active < 60 then return "…" end
    local txt = S.Short(res.perHour) .. "/h"
    if res.paused then txt = txt .. " |cff8a909e(paused)|r" end
    return txt
end

local function mapName(m)
    if not (m and C_Map and C_Map.GetMapInfo) then return nil end
    local ok, info = pcall(C_Map.GetMapInfo, m)
    return ok and type(info) == "table" and str(info.name) or nil
end

-- Lines for tooltips and chat: { left, right } pairs.
function S.Lines(res)
    local M = FP.Market
    local money = (M and M.FormatGold) or FP.Money
    local L = {}
    L[#L + 1] = { "Per hour", S.Short(res.perHour) .. "/h  over " .. minutes(res.active) .. (res.paused and " (paused)" or "") }
    L[#L + 1] = { "Coin looted", money(res.coin) }
    if res.quest > 0 then L[#L + 1] = { "Quest gold", money(res.quest) } end
    local guess = res.guesses > 0 and string.format("  |cffffd240(%d from few listings)|r", res.guesses) or ""
    L[#L + 1] = { "Items looted", money(res.items) .. guess }
    if res.costs > 0 then
        L[#L + 1] = { "Costs", "-" .. S.Short(res.costs) .. string.format("  (repairs %s, used %s)", S.Short(res.repair), S.Short(res.used)) }
    end
    if res.kills > 0 then L[#L + 1] = { "Kills", string.format("%d  (%d/h)", res.kills, math.floor(res.killsPerHour + 0.5)) } end
    for i = 1, math.min(3, #res.rep) do
        local r = res.rep[i]
        L[#L + 1] = { r.name, string.format("+%d  (%d/h)", r.n, math.floor(r.perHour + 0.5)) }
    end
    for i = 1, math.min(3, #res.loot) do
        local it = res.loot[i]
        if it.v > 0 then
            L[#L + 1] = { "  " .. itemName(it.id) .. " x" .. it.n, money(it.v) .. (it.guess and " |cffffd240?|r" or "") }
        end
    end
    return L
end

---------------------------------------------------------------------------
-- Ending a session, history
---------------------------------------------------------------------------
function S.Stop(quiet)
    local st = S.Store()
    local c = st.cur
    if not c then return nil end
    c.stop = c.last or now()
    local res = S.Summary(c)
    st.cur = nil
    if res.earned > 0 then
        local rep = {}
        for _, r in ipairs(res.rep) do rep[r.id] = r.n end
        local top = {}
        for i = 1, math.min(5, #res.loot) do top[i] = { res.loot[i].id, res.loot[i].n, res.loot[i].v } end
        table.insert(st.hist, 1, {
            start = c.start, stop = c.stop, active = res.active, coin = res.coin, quest = res.quest,
            items = res.items, repair = res.repair, used = res.used, net = res.net, kills = res.kills,
            map = res.map, zone = mapName(res.map), mob = res.mob, rep = rep, top = top,
        })
        while #st.hist > KEEP do table.remove(st.hist) end
    end
    if not quiet then
        FP:Print(string.format("Session ended: |cffffffff%s/h|r over %s (%s net).",
            S.Short(res.perHour), minutes(res.active), S.Short(res.net)))
    end
    refreshHUD()
    return res
end

---------------------------------------------------------------------------
-- /ezgg session
---------------------------------------------------------------------------
local function printSummary(res, title)
    FP:Print(title)
    for _, l in ipairs(S.Lines(res)) do FP:Print("  |cffb6bfce" .. l[1] .. ":|r " .. l[2]) end
end

local function printHistory()
    local hist = S.Store().hist
    if #hist == 0 then FP:Print("No finished sessions yet."); return end
    FP:Print("Recent sessions (gold per hour, items at today's prices when they ended):")
    for i = 1, math.min(10, #hist) do
        local h = hist[i]
        local hours = (h.active or 0) / 3600
        local ph = hours > 0 and (h.net or 0) / hours or 0
        local where = h.zone or "?"
        FP:Print(string.format("  %s  |cffffffff%s/h|r  %s in %s · %d kills",
            date("%b %d %H:%M", h.start or 0), S.Short(ph), minutes(h.active or 0), where, h.kills or 0))
    end
end

function S.Command(rest)
    rest = (rest or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    local st = S.Store()
    if rest == "stop" or rest == "end" then
        if not st.cur then FP:Print("No session running."); return end
        local res = S.Stop(true)
        printSummary(res, "Session ended:")
    elseif rest == "start" or rest == "new" or rest == "reset" then
        S.Start(false)
        S.ResetBags()
        FP:Print("New session started. |cffffffff/ezgg session|r shows how it's going, |cffffffff/ezgg session stop|r ends it.")
    elseif rest == "history" or rest == "log" then
        printHistory()
    elseif rest == "auto" then
        st.auto = not st.auto
        FP:Print(st.auto and "Sessions now start by themselves on your first kill or loot."
            or "Sessions now start only with |cffffffff/ezgg session start|r.")
    elseif st.cur then
        printSummary(S.Summary(), "This session:")
    else
        S.Start(false)
        S.ResetBags()
        FP:Print("Session started. Kill, loot and gather as usual; |cffffffff/ezgg session|r shows your gold per hour.")
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local WINDOWS = {
    MERCHANT_SHOW = { "merchant", true }, MERCHANT_CLOSED = { "merchant", false },
    MAIL_SHOW = { "mail", true }, MAIL_CLOSED = { "mail", false },
    TRADE_SHOW = { "trade", true }, TRADE_CLOSED = { "trade", false },
    BANKFRAME_OPENED = { "bank", true }, BANKFRAME_CLOSED = { "bank", false },
    AUCTION_HOUSE_SHOW = { "ah", true }, AUCTION_HOUSE_CLOSED = { "ah", false },
    TRADE_SKILL_SHOW = { "craft", true }, TRADE_SKILL_CLOSE = { "craft", false },
    CRAFT_SHOW = { "craft2", true }, CRAFT_CLOSE = { "craft2", false },
}
for ev, v in pairs(WINDOWS) do
    FP:On(ev, function()
        if v[2] then
            open[v[1]] = true
        else
            -- Items still move for a moment after the window closes.
            open[v[1]] = "closing"
            FP:Schedule("session-close-" .. v[1], 2, function()
                if open[v[1]] == "closing" then open[v[1]] = nil end
            end)
        end
    end)
end
FP:On("LOOT_OPENED", function() lootOpen = true end)
FP:On("LOOT_READY", function() lootOpen = true end)
FP:On("LOOT_CLOSED", function() lootOpen = false; lootClosedAt = clock() end)
FP:On("BAG_UPDATE_DELAYED", function() FP:Schedule("session-bags", 0.2, S.OnBags) end)
FP:On("PARTY_KILL", function(_, _, targetGUID) S.NoteKill(targetGUID) end)
FP:On("UNIT_DIED", function(_, guid)
    local tg = UnitGUID and str(UnitGUID("target"))
    if tg and str(guid) == tg then S.NoteKill(guid) end
end)
FP:On("PLAYER_REGEN_DISABLED", function() S.Touch() end)
FP:On("PLAYER_ENTERING_WORLD", function()
    local c = S.Current()
    if c then
        -- Into a raid: a farming session that started by itself ends here.
        if now() - (c.last or 0) > S.END_AFTER or ignored(c) then S.Stop(true) else startTicker() end
    end
    FP:Schedule("session-bags-init", 3, S.ResetBags)
end)
