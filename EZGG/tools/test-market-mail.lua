-- Offline tests for EZGG Market.lua's "in the mail" ledger: AH purchases waiting in the
-- mailbox survive a reload, count against the shopping list until delivered, never count
-- twice once they reach the bags, expire after 30 days, and shrink custom shopping entries.
--   luajit tools/test-market-mail.lua addon/EZGG
local dir = arg[1] or "addon/EZGG"
local function fails(c, m) if not c then print("FAIL: " .. m); os.exit(1) end end

local DAY = 86400
local nowT = 1796800000
_G.time = function() return nowT end
_G.GetTime = function() return 100 end
_G.GetRealmName = function() return "Forever" end
_G.UnitFactionGroup = function() return "Horde" end

local THORIUM, CRYSTAL = 12359, 12363
local bags, bank = { [THORIUM] = 2 }, {}
_G.C_Item = {
    GetItemCount = function(id, includeBank)
        return (bags[id] or 0) + (includeBank and (bank[id] or 0) or 0)
    end,
}
-- Crafting queue: 10 Thorium Bars, counted from bags + bank like Goals.Shopping does.
local goalNeed = { [THORIUM] = 10 }
local function goalsShopping()
    local out = {}
    for id, need in pairs(goalNeed) do
        local have = math.min(need, (bags[id] or 0) + (bank[id] or 0))
        out[#out + 1] = { id = id, name = "Item " .. id, need = need, have = have, short = need - have, source = "ah" }
    end
    return out
end

_G.hooksecurefunc = function(tbl, fnName, cb)
    local orig = tbl[fnName]
    tbl[fnName] = function(...)
        if orig then orig(...) end
        cb(...)
    end
end

local charDB = {} -- EZGGCharDB, kept across "reloads"
local FP, M, handlers
local function loadMarket()
    handlers = {}
    FP = { db = charDB, Goals = { Shopping = goalsShopping } }
    function FP:Print() end
    function FP:On(ev, fn) handlers[ev] = handlers[ev] or {}; handlers[ev][#handlers[ev] + 1] = fn; return true end
    function FP:Schedule(_, _, fn) if fn then fn() end end
    _G.C_AuctionHouse = { ConfirmCommoditiesPurchase = function() end }
    assert(loadfile(dir .. "/Market.lua"))("EZGG", FP)
    M = FP.Market
end
local function fire(ev, ...)
    for _, fn in ipairs(handlers[ev] or {}) do fn(ev, ...) end
end
local function buy(id, qty)
    C_AuctionHouse.ConfirmCommoditiesPurchase(id, qty)
    fire("COMMODITY_PURCHASE_SUCCEEDED")
end
local function row(id)
    local rows, remainCount = M.ShoppingItems()
    for _, r in ipairs(rows) do
        if r.id == id then return r, remainCount end
    end
    return nil, remainCount
end
local function pending(id)
    local n = 0
    for _, e in ipairs(M.InTheMail()) do
        if e.id == id then n = n + e.qty end
    end
    return n
end

loadMarket()
fire("PLAYER_LOGIN")
fire("AUCTION_HOUSE_SHOW")

-- 1. Buy 4 of the 8 short: the row asks for 4 more, and remembers the bags+bank count.
fails(row(THORIUM).remain == 8, "8 Thorium short before buying")
buy(THORIUM, 4)
local r = row(THORIUM)
fails(r.need == 8 and r.bought == 4 and r.remain == 4 and not r.done, "purchase in the mail counts against the list")
local e = charDB.ahMail and charDB.ahMail[1]
fails(e and e.id == THORIUM and e.qty == 4 and e.t == nowT and e.base == 2, "ledger records item, qty, time, bags+bank count")

-- 2. Reload / relog: the purchase is still in the mail, so the drawer doesn't ask for it again.
loadMarket()
fire("PLAYER_LOGIN")
fails(row(THORIUM).remain == 4 and pending(THORIUM) == 4, "pending purchase survives a reload")

-- 3. Take one mail (1 bar), then the rest: never double counted.
bags[THORIUM] = 3
fire("BAG_UPDATE_DELAYED")
r = row(THORIUM)
fails(pending(THORIUM) == 3 and r.need == 7 and r.remain == 4, "partial pickup: 3 still in the mail, still 4 to buy")
bags[THORIUM] = 6
fire("BAG_UPDATE_DELAYED")
r = row(THORIUM)
fails(pending(THORIUM) == 0 and r.need == 4 and r.bought == 0 and r.remain == 4 and not r.done,
    "delivered items count once (in bags), no stale 'Bought' while still short")

-- 4. Taking bars out of the bank is not a delivery (bags rise, bags+bank don't).
bank[THORIUM] = 3
buy(THORIUM, 2)
bags[THORIUM], bank[THORIUM] = 7, 2
fire("BAG_UPDATE_DELAYED")
fails(pending(THORIUM) == 2, "bank withdrawal doesn't count as mail pickup")

-- 5. Bars used up before the mail is taken: the count drops, then the pickup still registers.
bags[THORIUM] = 1
fire("BAG_UPDATE_DELAYED")
fails(pending(THORIUM) == 2, "using bars from the bags isn't a delivery")
bags[THORIUM] = 3
fire("BAG_UPDATE_DELAYED")
fails(pending(THORIUM) == 0, "pickup after crafting still detected")

-- 6. Mailbox: purchases no longer in any mail were taken (even if used before a bag check);
--    brand-new purchases get a grace period to arrive.
local inbox = {}
_G.GetInboxNumItems = function() return #inbox, #inbox end
_G.GetInboxItem = function(i, a)
    local m = inbox[i]
    if m and a == 1 then return "Thorium Bar", m.id, 133221, m.count, 1, true end
end
buy(THORIUM, 3)
nowT = nowT + 600
inbox = { { id = THORIUM, count = 1 } }
fire("MAIL_INBOX_UPDATE")
fails(pending(THORIUM) == 1, "2 of 3 no longer in the inbox -> delivered, got " .. pending(THORIUM))
buy(THORIUM, 2)
inbox = {}
fire("MAIL_INBOX_UPDATE")
fails(pending(THORIUM) == 2, "older purchase gone from the inbox is delivered; a new one waits for its mail, got " .. pending(THORIUM))
_G.GetInboxNumItems = function() return 50, 80 end -- more mail on the server than shown: no guessing
nowT = nowT + 600
fire("MAIL_INBOX_UPDATE")
fails(pending(THORIUM) == 2, "an incomplete inbox view is ignored")
_G.GetInboxNumItems, _G.GetInboxItem = nil, nil

-- 7. Nothing is stuck forever: entries expire after the 30-day AH mail retention.
nowT = nowT + 31 * DAY
fire("PLAYER_LOGIN")
fails(#M.InTheMail() == 0, "30-day-old purchases expire")

-- 8. Custom entries: purchases fill the crafting shortfall first; the custom qty shrinks when
--    its part is delivered, and the entry completes (is removed) at 0.
M.AddShopItem("Arcane Crystal", 5, CRYSTAL)
buy(CRYSTAL, 3)
r = row(CRYSTAL)
fails(r.need == 5 and r.bought == 3 and r.remain == 2, "custom entry: 3 of 5 in the mail")
loadMarket()
fire("PLAYER_LOGIN")
fails(row(CRYSTAL).remain == 2, "custom purchase survives a reload too")
fire("AUCTION_HOUSE_SHOW")
bags[CRYSTAL] = 3
fire("BAG_UPDATE_DELAYED")
r = row(CRYSTAL)
fails(r.need == 2 and r.bought == 0 and r.remain == 2, "delivered custom purchase reduces the custom qty to 2")
fails(M.Shop()[1] and M.Shop()[1].qty == 2, "custom entry qty persisted as 2")
buy(CRYSTAL, 2)
bags[CRYSTAL] = 5
fire("BAG_UPDATE_DELAYED")
fails(row(CRYSTAL) == nil and #M.Shop() == 0, "custom entry completes once everything is delivered")

-- Mixed: Thorium short 5 for crafting (3 in bags + 2 in bank) + custom 3. Buying 6 covers
-- crafting and 1 of the custom 3.
fails(row(THORIUM).remain == 5, "5 Thorium short for crafting")
M.AddShopItem("Thorium Bar", 3, THORIUM)
r = row(THORIUM)
fails(r.need == 8 and r.remain == 8 and r.hasCustom, "crafting + custom merge into one row")
buy(THORIUM, 6)
fails(charDB.ahMail[#charDB.ahMail].custom == 1, "purchase fills crafting first: 1 for the custom entry")
fails(row(THORIUM).remain == 2, "2 left to buy while 6 are in the mail")
bags[THORIUM] = bags[THORIUM] + 6
fire("BAG_UPDATE_DELAYED")
r = row(THORIUM)
fails(pending(THORIUM) == 0 and r.need == 2 and r.remain == 2 and M.Shop()[1].qty == 2,
    "after delivery: crafting covered by bags, custom 3 -> 2, still 2 to buy")
M.RemoveShopItem("id:" .. THORIUM)

-- 9. Manual ticks persist like purchases; un-ticking and Reset clear them.
goalNeed[THORIUM] = 20
local before = row(THORIUM).remain
M.MarkShopBought("id:" .. THORIUM, before)
fails(row(THORIUM).done and charDB.ahMail[#charDB.ahMail].manual, "manual tick is remembered in the ledger")
M.MarkShopBought("id:" .. THORIUM, -before)
fails(row(THORIUM).remain == before and pending(THORIUM) == 0, "un-tick removes it")
buy(THORIUM, 1)
M.ResetShopBought()
fails(#M.InTheMail() == 0 and row(THORIUM).remain == before, "Reset clears every bought mark")

-- 10. Rulesets and factions: prices and lists stay apart; characters of one group share a list
do
    local realm, faction, who = "PvE", "Horde", "Zug Cannons"
    _G.UnitFactionGroup = function() return faction end
    goalNeed, bags, bank = {}, {}, {}
    local dbs = {}
    local function play(r, f, w)
        realm, faction, who = r, f, w
        dbs[w] = dbs[w] or {}
        charDB = dbs[w]
        loadMarket()
        FP.Realm = function() return realm end
        FP.CharacterName = function() return who end
        fire("PLAYER_LOGIN"); fire("PLAYER_ENTERING_WORLD"); fire("BAG_UPDATE_DELAYED")
    end
    local function scan(price) M.RecordItemSnapshot(THORIUM, "Thorium Bar", nil, 1, { price }, 5, 1) end

    -- Data from before the ruleset was saved goes to the first ruleset you play
    EZGGMarketDB = { realms = { ["-Horde"] = { items = { [THORIUM] = { min = 700, last = nowT, hist = {} } } },
                                ["-Alliance"] = { items = { [THORIUM] = { min = 800, last = nowT, hist = {} } } } },
                     shop = { { id = CRYSTAL, name = "Crystal", qty = 5 } } }
    play("PvE", "Horde", "Zug Cannons")
    fails(M.Price(THORIUM) == 700, "old prices kept")
    fails(#M.Shop() == 1 and EZGGMarketDB.shop == nil, "old shopping list kept")
    fails(EZGGMarketDB.realms["-Horde"] == nil and EZGGMarketDB.realms["PvE-Horde"], "under the ruleset now")

    play("PvE", "Alliance", "Ally One")
    fails(M.Price(THORIUM) == 800 and #M.Shop() == 0, "Alliance on the same ruleset: its own prices and list")
    play("PvP", "Horde", "Pvp One")
    fails(M.Price(THORIUM) == nil and #M.Shop() == 0, "another ruleset starts empty")
    scan(300)
    play("PvE", "Horde", "Zug Cannons")
    fails(M.Price(THORIUM) == 700, "and doesn't change PvE prices")

    -- One character buys: an alt of the group sees it, other groups don't
    buy(CRYSTAL, 3)
    play("PvE", "Horde", "Alt Two")
    local r = row(CRYSTAL)
    fails(r.need == 5 and r.remain == 2 and r.others == 3 and r.bought == 0, "the alt only needs the other 2")
    buy(CRYSTAL, 2)
    fails(row(CRYSTAL).done, "bought between them")
    bags[CRYSTAL] = 2; fire("BAG_UPDATE_DELAYED")
    r = row(CRYSTAL)
    fails(M.Shop()[1].qty == 3 and r.done and r.others == 3, "the alt's 2 arrive, the other 3 are still on their way")
    bags = {}
    play("PvE", "Horde", "Zug Cannons")
    bags[CRYSTAL] = 3; fire("BAG_UPDATE_DELAYED")
    fails(#M.Shop() == 0, "everything collected: off the list")
    M.AddShopItem("Crystal", 4, CRYSTAL) -- before anything redraws this character's list
    bags = {}
    play("PvE", "Horde", "Alt Two")
    r = row(CRYSTAL)
    fails(#M.Shop() == 1 and r.need == 4 and r.remain == 4 and r.others == 0,
        "collected mail is off the list and no longer counted for the alt")
end

print("OK market mail")
