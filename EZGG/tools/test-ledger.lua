-- Offline unit tests for EZGG Ledger.lua (gold ledger: money in/out by source, AH sales from mail).
--   luajit tools/test-ledger.lua addon/EZGG
local dir = arg[1] or "addon/EZGG"

local function fails(c, m) if not c then print("FAIL: " .. m); os.exit(1) end end

local handlers = {}
local FP = { db = {} }
function FP:Print() end
function FP:On(ev, fn) handlers[ev] = handlers[ev] or {}; handlers[ev][#handlers[ev] + 1] = fn end
function FP:Schedule(_, _, fn) if fn then fn() end end
local function fire(ev, ...) for _, fn in ipairs(handlers[ev] or {}) do fn(ev, ...) end end

-- Clocks: wall time (days) and GetTime (seconds since start)
local nowT = os.time({ year = 2026, month = 12, day = 13, hour = 15, min = 0, sec = 0 })
local clockT = 1000
_G.time = function(t) if t then return os.time(t) end return nowT end
_G.date = os.date
_G.GetTime = function() return clockT end
local function wait(s) clockT = clockT + s end

local playerName = "Main"
_G.UnitName = function() return playerName end
_G.GetRealmName = function() return "Forever" end
_G.UnitClass = function() return "Warrior", "WARRIOR" end

local gold = 100000
_G.GetMoney = function() return gold end
local function earn(n) gold = gold + n; fire("PLAYER_MONEY") end

-- hooksecurefunc: wrap the global (or table) function so our hooks run after it
_G.hooksecurefunc = function(a, b, c)
    local tbl, name, fn = _G, a, b
    if type(a) == "table" then tbl, name, fn = a, b, c end
    local orig = tbl[name]
    tbl[name] = function(...) local r = { orig(...) }; fn(...); return unpack(r) end
end

-- Mailbox: 1 = AH sale, 2 = outbid refund, 3 = a friend's gold
local inbox = {
    { sender = "Auction House", subject = "Auction successful: Heavy Armor Kit", money = 9700,
      invoice = { "seller", "Heavy Armor Kit", "Buyer", 10000, 10000, 200, 500, 0, 0, 0, 5 } },
    { sender = "Auction House", subject = "Outbid on Iron Ore", money = 3000 },
    { sender = "Friend", subject = "Here you go", money = 1000 },
}
_G.GetInboxHeaderInfo = function(i)
    local m = inbox[i]
    if m then return nil, nil, m.sender, m.subject, m.money end
end
_G.GetInboxInvoiceInfo = function(i)
    local m = inbox[i]
    if m and m.invoice then return unpack(m.invoice) end
end
_G.TakeInboxMoney = function() end
_G.AutoLootMailItem = function() end
_G.RepairAllItems = function() end
_G.C_AuctionHouse = { PostCommodity = function() end, PostItem = function() end }

assert(loadfile(dir .. "/Ledger.lua"))("EZGG", FP)
local L = FP.Ledger
fails(L, "Ledger.lua sets FP.Ledger")

fire("PLAYER_ENTERING_WORLD")
local function today() return L.Summary("today") end
fails(today().totalIn == 0 and today().totalOut == 0, "Logging in records nothing")
fails(L.Char().gold == 100000, "Gold on hand saved at login")

-- 1. Vendors and repairs
fire("MERCHANT_SHOW")
earn(500)
earn(-300)
RepairAllItems()
earn(-1200)
fire("MERCHANT_CLOSED")
local s = today()
fails(s.inc.vendor == 500, "Selling to a vendor: +500, got " .. tostring(s.inc.vendor))
fails(s.out.vendor == 300, "Buying from a vendor: -300, got " .. tostring(s.out.vendor))
fails(s.out.repair == 1200, "Repair All: -1200 as repairs, got " .. tostring(s.out.repair))
wait(10)

-- 2. Loot and quests
fire("LOOT_OPENED"); earn(120); fire("LOOT_CLOSED")
wait(10)
fire("CHAT_MSG_MONEY"); earn(30)   -- party share, no loot window
wait(10)
fire("QUEST_TURNED_IN", 123, 500, 5000); earn(5000)
wait(10)
s = today()
fails(s.inc.loot == 150, "Looted 120 + 30 shared, got " .. tostring(s.inc.loot))
fails(s.inc.quest == 5000, "Quest reward 5000, got " .. tostring(s.inc.quest))

-- 3. Mail: AH sale (from the invoice), outbid refund, a friend's gold. Money can land out of order.
fire("MAIL_SHOW")
TakeInboxMoney(1)
AutoLootMailItem(2)
earn(3000)      -- the refund lands first
earn(9700)      -- then the sale
TakeInboxMoney(3)
earn(1000)
earn(-30)       -- postage
fire("MAIL_CLOSED")
s = today()
fails(s.inc.ahsale == 9700, "AH sale money 9700 (sold for 10000, -500 cut, +200 deposit back), got " .. tostring(s.inc.ahsale))
fails(s.inc.ahrefund == 3000, "Outbid refund 3000, got " .. tostring(s.inc.ahrefund))
fails(s.inc.mail == 1000, "Friend's gold 1000, got " .. tostring(s.inc.mail))
fails(s.out.mail == 30, "Postage 30, got " .. tostring(s.out.mail))
fails(s.gross == 10000 and s.cut == 500 and s.dep == 200 and s.sold == 1, "Sale details from the invoice")
fails(s.items[1] and s.items[1].name == "Heavy Armor Kit" and s.items[1].q == 5 and s.items[1].g == 10000, "Best seller: 5 Heavy Armor Kits for 10000")
wait(10)

-- Without the invoice API, the mail subject still names the sale
local savedInvoice = _G.GetInboxInvoiceInfo
_G.GetInboxInvoiceInfo = nil
fire("MAIL_SHOW")
TakeInboxMoney(1)
earn(9700)
fire("MAIL_CLOSED")
_G.GetInboxInvoiceInfo = savedInvoice
s = today()
fails(s.inc.ahsale == 19400 and s.items[1].name == "Heavy Armor Kit" and s.items[1].q == 6, "Subject fallback records the sale")
wait(10)

-- 4. Auction House: deposits and purchases
fire("AUCTION_HOUSE_SHOW")
C_AuctionHouse.PostCommodity()
earn(-200)
wait(10)
earn(-5000)
fire("AUCTION_HOUSE_CLOSED")
s = today()
fails(s.out.ahdeposit == 200, "Posting: -200 deposit, got " .. tostring(s.out.ahdeposit))
fails(s.out.ahbuy == 5000, "Buying: -5000 AH purchase, got " .. tostring(s.out.ahbuy))
-- AH net = sales 19400 + refunds 3000 - bought 5000 - deposits 200
fails(s.ahNet == 17200, "AH net 17200, got " .. tostring(s.ahNet))
fails(s.depLost == 0, "The deposit paid came back with sales, none lost")
wait(10)

-- 5. Flights, training, other
fire("TAXIMAP_OPENED"); fire("TAXIMAP_CLOSED"); wait(1); earn(-100)
wait(10)
fire("TRAINER_SHOW"); earn(-1000); fire("TRAINER_CLOSED")
wait(10)
earn(-50)
s = today()
fails(s.out.flight == 100, "Flight -100 (charged just after the map closes), got " .. tostring(s.out.flight))
fails(s.out.training == 1000, "Training -1000, got " .. tostring(s.out.training))
fails(s.out.other == 50, "Nothing open -> other, got " .. tostring(s.out.other))
fails(s.net == s.totalIn - s.totalOut, "Net is in minus out")
local totalBefore = s.net

-- 6. A closed window only claims gold for a few seconds
fire("MERCHANT_SHOW"); fire("MERCHANT_CLOSED"); wait(10)
earn(-20)
fails(today().out.other == 70, "Long after closing a vendor, a change is 'other'")

-- 7. Days: yesterday, 7 days
nowT = nowT + 86400
earn(1000)   -- nothing open
s = L.Summary("today")
fails(s.totalIn == 1000 and s.totalOut == 0, "New day starts fresh")
local y = L.Summary("yesterday")
fails(y.net == totalBefore - 20, "Yesterday keeps its totals")
local w = L.Summary("week")
fails(w.net == totalBefore - 20 + 1000, "7 days adds both days")

-- 8. All characters
playerName = "Alt"
gold = 5000
fire("PLAYER_ENTERING_WORLD")
earn(250)
fails(L.Summary("today").totalIn == 250, "Alt's own day")
fails(L.Summary("today", true).totalIn == 1250, "All characters: 1000 + 250")
local chars, total = L.Characters()
fails(#chars == 2 and total == gold + chars[1].gold and chars[2].me, "Gold on hand per character, richest first")

-- 8b. WoW: Forever: characters by full name, gold per ruleset and faction
do
    local keep, last, realm, faction = EZGGLedgerDB, "Cannons", "PvE", "Horde"
    local class = "WARRIOR"
    _G.GetRealmName = function() return "" end
    _G.UnitClass = function() return class, class end
    FP.Realm = function() return realm end
    FP.Faction = function() return faction end
    FP.CharacterName = function() return playerName .. " " .. last end
    local today8 = L.DayKey()
    EZGGLedgerDB = { chars = {
        ["Zug-"] = { gold = 900, class = "WARRIOR", days = { [today8] = { i = { loot = 40 }, o = {}, s = {}, items = {} } }, months = {} },
        ["Old-"] = { gold = 77, days = {}, months = {} },
    } }
    local function login(n, l, r, f, g) playerName, last, realm, faction, gold = n, l, r, f, g; fire("PLAYER_ENTERING_WORLD") end
    login("Zug", "Cannons", "PvE", "Horde", 1000)
    fails(EZGGLedgerDB.chars["Zug Cannons"] and not EZGGLedgerDB.chars["Zug-"], "saved under the full name")
    fails(L.Summary("today").totalIn == 40, "with its history")
    login("Zug", "Other", "PvE", "Horde", 200)
    fails(L.Char().gold == 200 and L.Summary("today").totalIn == 0, "same first name, different character")
    login("Ally", "One", "PvE", "Alliance", 5000); earn(10)
    login("Pvp", "One", "PvP", "Horde", 7000); earn(20)
    login("Zug", "Cannons", "PvE", "Horde", 1000)
    local list, sum, others = L.Characters()
    fails(#list == 2 and sum == 1200, "PvE Horde gold only: got " .. sum)
    fails(#others == 3 and others[1].label == "PvP Horde" and others[1].gold == 7020
        and others[2].label == "PvE Alliance" and others[2].gold == 5010 and others[3].gold == 77, "other groups listed apart")
    fails(L.Summary("today", true).totalIn == 40 and L.GroupName() == "PvE Horde", "totals leave the other groups out")
    class = "MAGE"
    EZGGLedgerDB.chars["Mia-"] = { gold = 5, class = "PRIEST", days = {}, months = {} }
    login("Mia", "Two", "PvE", "Horde", 1)
    fails(EZGGLedgerDB.chars["Mia-"], "someone else's old record isn't taken over")
    EZGGLedgerDB = keep
    FP.Realm, FP.Faction, FP.CharacterName = nil, nil, nil
    _G.GetRealmName = function() return "Forever" end
end

-- 9. Old days are trimmed, months stay
nowT = nowT + 70 * 86400
L.Prune()
local c = L.Char("Main-Forever")
fails(next(c.days) == nil, "Days older than 62 are trimmed")
fails(c.months["2026-12"] and c.months["2026-12"].i.vendor == 500, "Month totals stay")

-- 10. Gold view builds and fills
do
    local function makeObj(name)
        local o = { _shown = true, _text = "", _scripts = {} }
        setmetatable(o, { __index = function(_, k)
            if type(k) ~= "string" or not k:match("^%u") then return nil end
            if k == "ScrollBar" or k == "ThumbTexture" or k:match("Button$") then return nil end
            return function(self, ...)
                if k == "SetText" then self._text = tostring((...) or "")
                elseif k == "GetText" then return self._text
                elseif k == "Show" then self._shown = true
                elseif k == "Hide" then self._shown = false
                elseif k == "IsShown" or k == "IsVisible" then return self._shown
                elseif k == "SetShown" then self._shown = (...) and true or false
                elseif k == "SetScript" or k == "HookScript" then local ev, fn = ...; self._scripts[ev] = fn
                elseif k == "CreateTexture" or k == "CreateFontString" then return makeObj()
                elseif k == "GetWidth" then return 926
                elseif k == "GetHeight" then return 586
                elseif k == "GetFrameLevel" then return 1
                elseif k == "GetStringWidth" then return #self._text * 6
                end
            end
        end })
        if name then _G[name] = o end
        return o
    end
    _G.UIParent = makeObj("UIParent")
    _G.CreateFrame = function(_, name) return makeObj(name) end
    _G.UISpecialFrames, _G.tinsert = {}, table.insert
    _G.GameTooltip = makeObj("GameTooltip")
    assert(loadfile(dir .. "/Theme.lua"))("EZGG", FP)
    FP.Market = { FormatGold = function(cp) return cp .. "c" end }
    playerName = "Main"
    nowT = os.time({ year = 2026, month = 12, day = 13, hour = 15 })
    local win = makeObj("EZGGMarketFrame")
    L.ShowPanel(win)
    fails(L.IsPanelShown(), "Gold view opens")
    local function find(col, text)
        for _, r in ipairs(col.rows) do
            if r.l._text:find(text, 1, true) or r.r._text:find(text, 1, true) then return r end
        end
    end
    -- Day 13 was trimmed above; record fresh numbers and refresh.
    fire("MERCHANT_SHOW"); earn(700); fire("MERCHANT_CLOSED")
    L.UpdatePanel()
    local p = select(1, L.BuildPanel(win))
    fails(find(p.left, "Sold to vendors") and find(p.left, "700c"), "Money in lists vendor sales")
    fails(find(p.right, "Auction House") and find(p.right, "Gold on hand"), "AH and gold-on-hand sections")
    fails(find(p.right, "No AH sales collected yet"), "Empty best sellers say so")
    L.HidePanel()
    fails(not L.IsPanelShown(), "Back to prices hides the gold view")
end

print("OK test-ledger")
