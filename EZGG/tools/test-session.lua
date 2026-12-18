-- Offline test of Session.lua (gold per hour) with stubbed WoW APIs.
--   luajit tools/test-session.lua addon/EZGG
local dir = (arg[1] or "addon/EZGG"):gsub("[/\\]+$", "") .. "/"
local handlers, printed = {}, {}
local FP = { db = {} }
function FP:On(ev, fn) handlers[ev] = handlers[ev] or {}; table.insert(handlers[ev], fn) end
function FP:Print(m) printed[#printed + 1] = m end
function FP:Schedule(_, _, fn) fn() end
FP.Money = function(c) return tostring(c) .. "c" end
local function fire(ev, ...) for _, fn in ipairs(handlers[ev] or {}) do fn(ev, ...) end end
local function fails(c, m) if not c then print("FAIL: " .. m); os.exit(1) end end

local clock, wall = 100, 1797600000
function GetTime() return clock end
function time() return wall end
local function wait(sec) clock = clock + sec; wall = wall + sec end
local target
local instance = "none"
function IsInInstance() return instance ~= "none", instance end
function UnitGUID(u) if u == "target" then return target end end

-- Bags: one bag, slot per item.
local bag = {}
C_Container = {
    GetContainerNumSlots = function(b) return b == 0 and 20 or 0 end,
    GetContainerItemInfo = function(b, slot)
        if b ~= 0 then return nil end
        local i = 0
        for id, n in pairs(bag) do
            i = i + 1
            if i == slot and n > 0 then return { itemID = id, stackCount = n } end
        end
    end,
}
local function bagsChanged() fire("BAG_UPDATE_DELAYED") end

-- Items: name, sell price, classID, bind type.
local LEATHER, POTION, ARROW, SOULBOUND, THIN, GRAY = 8170, 13444, 11285, 9999, 7777, 4444
local items = {
    [LEATHER]   = { "Rugged Leather", 150, 7, 0 },
    [POTION]    = { "Major Mana Potion", 1000, 0, 0 },
    [ARROW]     = { "Jagged Arrow", 1, 6, 0 },
    [SOULBOUND] = { "Bound Thing", 500, 4, 1 },
    [THIN]      = { "Rare Pattern", 100, 9, 0 },
    [GRAY]      = { "Broken Fang", 300, 15, 0 },
}
function GetItemInfo(id)
    local it = items[id]
    if not it then return nil end
    return it[1], "link", 1, 1, 1, "t", "s", 20, "", 1, it[2], it[3], 0, it[4]
end
function GetItemInfoInstant(id)
    local it = items[id]
    if it then return id, "t", "s", "", 1, it[3], 0 end
end

-- Market: AH prices for some items.
local prices = {
    [LEATHER] = { curMin = 2000, baseline = 2400, volNow = 80 },
    [POTION]  = { curMin = 13100, baseline = 13100, volNow = 40 },
    [SOULBOUND] = { curMin = 99999, baseline = 99999, volNow = 10 },
    [THIN]    = { curMin = 50000, baseline = 50000, volNow = 2 },
}
FP.Market = {
    Summary = function(id) return prices[id] end,
    AHCut = function() return 0.05 end,
    FormatGold = function(c) return tostring(c) .. "c" end,
}
FP.Items = { BagIDs = function() return { 0 } end }

assert(loadfile(dir .. "Session.lua"))("EZGG", FP)
local S = FP.Session

-- Prices.
local v, src, guess = S.ItemValue(LEATHER)
fails(v == 1900 and src == "ah" and not guess, "leather: lower of now/usual (2000) less 5% = 1900, got " .. tostring(v))
v, src = S.ItemValue(SOULBOUND)
fails(v == 500 and src == "vendor", "soulbound: vendor price only")
v, src, guess = S.ItemValue(THIN)
fails(v == 47500 and guess == true, "2 listings: priced, but marked as a guess")
v, src = S.ItemValue(GRAY)
fails(v == 300 and src == "vendor", "no AH price: vendor price")
fails(S.ItemCost(POTION) == 13100, "a used potion costs what it costs to buy")

-- Login: the bags are read; nothing is running.
bag[POTION], bag[ARROW] = 5, 1000
fire("PLAYER_ENTERING_WORLD")
fails(S.Current() == nil, "no session at login")

-- Looting starts a session by itself.
wait(10)
fire("LOOT_OPENED")
bag[LEATHER] = 3
bagsChanged()
fire("LOOT_CLOSED")
local c = S.Current()
fails(c and c.items[LEATHER] == 3, "looted leather counted and session auto-started")

-- Coin from the ledger.
S.OnLedger("loot", 5000)
fails(c.coin == 5000, "looted coin counted")
S.OnLedger("vendor", 9000)
fails(c.coin == 5000, "vendor sales aren't counted again")

-- A kill seen twice (PARTY_KILL and UNIT_DIED) counts once.
local MOB = "Creature-0-1-1-1-7440-0000AAAA"
wait(60)
target = MOB
fire("PARTY_KILL", "Player-1", MOB)
fire("UNIT_DIED", MOB)
fails(c.kills == 1 and c.mobs[7440] == 1, "one kill, not two")
fails(c.active == 60, "60 active seconds, got " .. tostring(c.active))

-- Arrows shot and a potion drunk, outside any window: costs.
wait(30)
bag[ARROW], bag[POTION] = 800, 4
bagsChanged()
fails(c.used[ARROW] == 200 and c.used[POTION] == 1, "200 arrows and 1 potion used")

-- Selling to a vendor isn't "used".
fire("MERCHANT_SHOW")
bag[LEATHER] = 0
bagsChanged()
fire("MERCHANT_CLOSED")
fails(not c.used[LEATHER], "sold leather isn't counted as used")

-- A 10-minute break doesn't count.
wait(600)
fire("PLAYER_REGEN_DISABLED")
fails(c.active == 90, "break not counted, got " .. tostring(c.active))
wait(30)
S.OnLedger("repair", -1200)
fails(c.repair == 1200, "repair counted as a cost")

local res = S.Summary()
-- items 3*1900 = 5700, coin 5000, costs: repair 1200 + arrows 200*4 + potion 13100
fails(res.items == 5700 and res.coin == 5000, "summary earnings")
fails(res.used == 800 + 13100, "used: arrows at 4x vendor sell + potion, got " .. tostring(res.used))
fails(res.net == 5700 + 5000 - 1200 - 13900, "net")
fails(math.abs(res.perHour - res.net / (120 / 3600)) < 1, "per hour over 120 active seconds")
fails(S.HUDText():find("/h"), "HUD text shows a rate")

-- Reputation earned in the session comes from the rep log.
FP.db.reputation = { f = { [576] = { n = "Timbermaw Hold" } },
                     log = { { at = c.start - 100, f = 576, d = 20 }, { at = c.start + 70, f = 576, d = 20 } } }
res = S.Summary()
fails(#res.rep == 1 and res.rep[1].n == 20 and res.rep[1].name == "Timbermaw Hold", "only rep from this session")

-- 31 idle minutes later a kill ends the old session and starts a new one.
wait(31 * 60)
fire("PARTY_KILL", "Player-1", "Creature-0-1-1-1-7440-0000BBBB")
local hist = S.Store().hist
fails(#hist == 1 and hist[1].kills == 1 and hist[1].mob == 7440, "old session saved to history")
fails(S.Current() ~= c and S.Current().kills == 1, "the kill went to a new session")

-- Manual stop prints a summary and keeps it.
wait(200)
fire("PLAYER_REGEN_DISABLED")
S.OnLedger("loot", 300)
printed = {}
S.Command("stop")
fails(S.Current() == nil and #S.Store().hist == 2, "stopped and saved")
fails(printed[1] and printed[1]:find("Session ended"), "summary printed")

-- Auto-start off: loot doesn't start a session.
S.Command("auto")
fire("LOOT_OPENED")
bag[LEATHER] = 2
bagsChanged()
fire("LOOT_CLOSED")
fails(S.Current() == nil, "auto off: no session from loot")
S.Command("")
fails(S.Current() ~= nil, "/ezgg session starts one")

-- A session that earned nothing isn't kept.
S.Command("stop")
fails(#S.Store().hist == 2, "empty session not kept")

-- Raids: nothing starts a session by itself; the guild takes the loot.
S.Command("auto")
fails(S.Store().auto == true, "auto back on")
instance = "raid"
fire("PLAYER_ENTERING_WORLD")
wait(60)
fire("PARTY_KILL", "Player-1", "Creature-0-1-1-1-9000-0000CCCC")
S.OnLedger("loot", 100)
fails(S.Current() == nil, "raid kills and loot don't start a session")

-- A farming session that's running when you zone into a raid ends there and is kept.
instance = "none"
fire("PLAYER_ENTERING_WORLD")
fire("PARTY_KILL", "Player-1", "Creature-0-1-1-1-7440-0000DDDD")
S.OnLedger("loot", 700)
fails(S.Current() and S.Current().auto, "auto session outside")
instance = "raid"
fire("PLAYER_ENTERING_WORLD")
fails(S.Current() == nil and #S.Store().hist == 3, "auto session ended on entering the raid and saved")

-- A session you start yourself counts in raids too (what a raid costs you).
S.Command("start")
wait(30)
fire("PARTY_KILL", "Player-1", "Creature-0-1-1-1-9000-0000EEEE")
fails(S.Current().kills == 1, "manual session counts raid kills")
fire("PLAYER_ENTERING_WORLD")
fails(S.Current() ~= nil, "manual session survives the raid")

print("OK session")
