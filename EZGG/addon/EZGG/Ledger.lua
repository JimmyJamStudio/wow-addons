-- EZGG: gold ledger. Every change to your gold is filed under where it came from (AH sales,
-- vendor, loot, quests, repairs, flights...) by what was open at the time, per day and per
-- character. AH sales come from the sale mail itself: item, price and the AH's cut.
-- Shown as the Gold view of the Market window (/ezgg gold). No other addon needed.
local _, FP = ...
local L = {}
FP.Ledger = L

local KEEP_DAYS = 62      -- daily detail; months are kept for two years
local KEEP_MONTHS = 24
local RECENT = 3          -- seconds a closed window still claims a gold change (money lands late)

L.INCOME = {
    { "ahsale", "AH sales" }, { "ahrefund", "AH refunds (outbid, cancelled)" }, { "vendor", "Sold to vendors" },
    { "loot", "Looted" }, { "quest", "Quests" }, { "trade", "Trades" }, { "mail", "Mail" }, { "other", "Other" },
}
L.SPENDING = {
    { "ahbuy", "AH purchases" }, { "ahdeposit", "AH deposits" }, { "vendor", "Bought from vendors" },
    { "repair", "Repairs" }, { "training", "Training" }, { "flight", "Flights" }, { "trade", "Trades" },
    { "mail", "Mail, postage & COD" }, { "quest", "Quests" }, { "bank", "Bank slots" }, { "other", "Other" },
}

---------------------------------------------------------------------------
-- Saved data (account-wide so every character adds up)
-- EZGGLedgerDB.chars["First Last"] (or "Name-Realm") = { gold, class, seen, realm, faction,
--   days = { ["2026-12-13"] = { i = {cat=copper}, o = {cat=copper}, s = {gross, cut, dep}, items = { [name] = {q, g} } } },
--   months = { ["2026-12"] = { i = {}, o = {} } } }
---------------------------------------------------------------------------
local function charKey()
    local r = GetRealmName and GetRealmName()
    if r == "" and FP.CharacterName then return FP.CharacterName() end   -- WoW: Forever
    return ((UnitName and UnitName("player")) or "?") .. "-" .. (r or "?")
end

-- Up to 0.3.49, Forever characters were saved by first name only ("Zugzug-").
local function adoptOldName(db, key)
    local first = UnitName and UnitName("player")
    if not first or key:sub(-1) == "-" then return end
    local old = db.chars[first .. "-"]
    if not old or db.chars[key] then return end
    local class = UnitClass and select(2, UnitClass("player"))
    if old.class and class and old.class ~= class then return end   -- someone else with that first name
    db.chars[key], db.chars[first .. "-"] = old, nil
end

function L.DB()
    EZGGLedgerDB = EZGGLedgerDB or {}
    EZGGLedgerDB.version = 1
    EZGGLedgerDB.chars = EZGGLedgerDB.chars or {}
    return EZGGLedgerDB
end

function L.Char(key)
    local db = L.DB()
    if not key then
        key = charKey()
        adoptOldName(db, key)
    end
    local c = db.chars[key]
    if not c then
        c = { days = {}, months = {} }
        db.chars[key] = c
    end
    c.days, c.months = c.days or {}, c.months or {}
    return c, key
end

local function now() return (time and time()) or 0 end
local function clock() return (GetTime and GetTime()) or 0 end

-- Local-time day key; noon-based so a daylight-saving hour never skips a day.
local function dayKey(t) return date("%Y-%m-%d", t or now()) end
local function monthKey(t) return date("%Y-%m", t or now()) end
local function noonToday()
    local d = date("*t", now())
    d.hour, d.min, d.sec = 12, 0, 0
    return time(d)
end
L.DayKey = dayKey

local function bucket(c, t)
    local dk, mk = dayKey(t), monthKey(t)
    local d = c.days[dk]
    if not d then d = { i = {}, o = {}, s = {}, items = {} }; c.days[dk] = d end
    local m = c.months[mk]
    if not m then m = { i = {}, o = {} }; c.months[mk] = m end
    return d, m
end

-- File a gold change. amount > 0 is money in, < 0 money out. sale = { item, count, gross, cut, deposit }.
function L.Record(cat, amount, sale, t)
    if not amount or amount == 0 then return end
    local c = L.Char()
    local d, m = bucket(c, t)
    local side = amount > 0 and "i" or "o"
    local v = math.abs(amount)
    d[side][cat] = (d[side][cat] or 0) + v
    m[side][cat] = (m[side][cat] or 0) + v
    if sale then
        d.s.gross = (d.s.gross or 0) + (sale.gross or 0)
        d.s.cut = (d.s.cut or 0) + (sale.cut or 0)
        d.s.dep = (d.s.dep or 0) + (sale.deposit or 0)
        d.s.sold = (d.s.sold or 0) + 1
        if sale.item and sale.item ~= "" then
            local it = d.items[sale.item] or { q = 0, g = 0 }
            it.q = it.q + math.max(1, sale.count or 1)
            it.g = it.g + (sale.gross or 0)
            d.items[sale.item] = it
        end
    end
    if L.OnChange then pcall(L.OnChange) end
    if FP.Session and FP.Session.OnLedger then pcall(FP.Session.OnLedger, cat, amount) end
end

function L.Prune(t)
    t = t or now()
    local cutoffDay = dayKey(t - KEEP_DAYS * 86400)
    local cutoffMonth = date("%Y-%m", t - KEEP_MONTHS * 31 * 86400)
    for _, c in pairs(L.DB().chars) do
        for k in pairs(c.days or {}) do if k < cutoffDay then c.days[k] = nil end end
        for k in pairs(c.months or {}) do if k < cutoffMonth then c.months[k] = nil end end
    end
end

---------------------------------------------------------------------------
-- Where a gold change came from: by what's open (or just closed)
---------------------------------------------------------------------------
local open, closedAt = {}, {}
local stamps = {}          -- one-shot moments: repair, post, quest, lootmsg -> GetTime()
local pendingMail = {}     -- money mails being taken: { t, money, cat, sale }
local lastMoney

local function isOpen(name)
    return open[name] or (closedAt[name] and clock() - closedAt[name] <= RECENT)
end
local function recently(name, sec)
    return stamps[name] and clock() - stamps[name] <= (sec or RECENT)
end

function L.SetOpen(name, on)
    open[name] = on and true or nil
    if not on then closedAt[name] = clock() end
end
function L.Stamp(name) stamps[name] = clock() end

local function ahOpen()
    return isOpen("ah") or (FP.Market and FP.Market.IsAHOpen and FP.Market.IsAHOpen())
end

-- The mail with this much money that was just taken, if any (oldest first).
local function takePendingMail(amount)
    local t = clock()
    for i = #pendingMail, 1, -1 do
        if t - pendingMail[i].t > 10 then table.remove(pendingMail, i) end
    end
    for i, p in ipairs(pendingMail) do
        if p.money == amount then return table.remove(pendingMail, i) end
    end
    return nil
end

-- Returns category, sale (for AH sales).
function L.Classify(delta)
    if delta > 0 then
        local p = takePendingMail(delta)
        if p then return p.cat, p.sale end
    end
    if recently("quest") then return "quest" end
    if delta > 0 and (isOpen("loot") or recently("lootmsg", 2)) then return "loot" end
    if isOpen("trade") then return "trade" end
    if isOpen("merchant") then
        if delta < 0 and (recently("repair") or (InRepairMode and InRepairMode())) then return "repair" end
        return "vendor"
    end
    if ahOpen() then
        if delta < 0 then return recently("post", 5) and "ahdeposit" or "ahbuy" end
        return "ahrefund"
    end
    if isOpen("mail") then return "mail" end
    if delta < 0 and isOpen("trainer") then return "training" end
    if delta < 0 and (isOpen("taxi") or recently("taxi", 6)) then return "flight" end
    if delta < 0 and isOpen("bank") then return "bank" end
    return "other"
end

function L.OnMoney()
    local m = GetMoney and GetMoney()
    if not m then return end
    local c = L.Char()
    c.gold, c.seen = m, now()
    if lastMoney == nil then lastMoney = m; return end
    local delta = m - lastMoney
    lastMoney = m
    if delta == 0 then return end
    local cat, sale = L.Classify(delta)
    L.Record(cat, delta, sale)
end

function L.ResetMoney() lastMoney = GetMoney and GetMoney() or nil end

-- A mail's money is about to arrive: work out what it is from the mail itself.
function L.NoteMailMoney(index)
    if not (index and GetInboxHeaderInfo) then return end
    local _, _, sender, subject, money = GetInboxHeaderInfo(index)
    if not money or money <= 0 then return end
    local cat, sale = "mail", nil
    local invType, item, _, bid, _, deposit, cut, _, _, _, count
    if GetInboxInvoiceInfo then
        invType, item, _, bid, _, deposit, cut, _, _, _, count = GetInboxInvoiceInfo(index)
    end
    if invType == "seller" then
        cat = "ahsale"
        sale = { item = item, count = count, gross = bid or money, cut = cut or 0, deposit = deposit or 0 }
    elseif subject and subject:find("^Auction successful") then
        cat = "ahsale"
        sale = { item = subject:match("^Auction successful:%s*(.+)$"), gross = money }
    elseif invType or (sender and sender:find("Auction House", 1, true)) then
        cat = "ahrefund"
    end
    pendingMail[#pendingMail + 1] = { t = clock(), money = money, cat = cat, sale = sale }
end

---------------------------------------------------------------------------
-- Totals for the Gold view
---------------------------------------------------------------------------
L.RANGES = {
    { "today", "Today", 1, 0 }, { "yesterday", "Yesterday", 1, 1 },
    { "week", "7 days", 7, 0 }, { "month", "30 days", 30, 0 },
}

local function rangeDays(range)
    for _, r in ipairs(L.RANGES) do
        if r[1] == range then
            local out, noon = {}, noonToday()
            for i = r[4], r[4] + r[3] - 1 do out[#out + 1] = dayKey(noon - i * 86400) end
            return out
        end
    end
    return { dayKey() }
end

local function add(dst, src)
    for k, v in pairs(src or {}) do dst[k] = (dst[k] or 0) + v end
end

-- Gold only adds up between characters of the same ruleset and faction: the others can't mail
-- each other or use the same Auction House.
local function myGroup()
    return FP.Realm and FP.Realm() or "", FP.Faction and FP.Faction() or nil
end
local function groupLabel(realm, faction)
    if not realm then return nil end
    return ((realm .. " " .. (faction or "")):gsub("^%s+", ""):gsub("%s+$", ""))
end
local function stampGroup(c)
    local realm, faction = myGroup()
    c.realm, c.faction = realm, faction or c.faction
end
local function sameGroup(c, me)
    return c == me or (c.realm ~= nil and c.realm == me.realm and c.faction == me.faction)
end
function L.GroupName()
    local label = groupLabel(myGroup())
    return label ~= "" and label or "your"
end

-- { inc = {cat=copper}, out = {...}, totalIn, totalOut, net, gross, cut, dep, sold,
--   ahNet, items = { {name, q, g} best first } }
function L.Summary(range, allChars)
    local res = { inc = {}, out = {}, totalIn = 0, totalOut = 0, gross = 0, cut = 0, dep = 0, sold = 0 }
    local items = {}
    local keys = rangeDays(range)
    local chars = {}
    if allChars then
        local me = L.Char()
        stampGroup(me)
        for _, c in pairs(L.DB().chars) do if sameGroup(c, me) then chars[#chars + 1] = c end end
    else
        chars[1] = L.Char()
    end
    for _, c in ipairs(chars) do
        for _, k in ipairs(keys) do
            local d = c.days[k]
            if d then
                add(res.inc, d.i); add(res.out, d.o)
                res.gross = res.gross + (d.s.gross or 0)
                res.cut = res.cut + (d.s.cut or 0)
                res.dep = res.dep + (d.s.dep or 0)
                res.sold = res.sold + (d.s.sold or 0)
                for name, it in pairs(d.items or {}) do
                    local x = items[name] or { name = name, q = 0, g = 0 }
                    x.q, x.g = x.q + it.q, x.g + it.g
                    items[name] = x
                end
            end
        end
    end
    for _, v in pairs(res.inc) do res.totalIn = res.totalIn + v end
    for _, v in pairs(res.out) do res.totalOut = res.totalOut + v end
    res.net = res.totalIn - res.totalOut
    res.ahNet = (res.inc.ahsale or 0) + (res.inc.ahrefund or 0) - (res.out.ahbuy or 0) - (res.out.ahdeposit or 0)
    -- Deposits paid in the range that didn't come back with a sale (expired or cancelled).
    res.depLost = math.max(0, (res.out.ahdeposit or 0) - res.dep)
    local list = {}
    for _, x in pairs(items) do list[#list + 1] = x end
    table.sort(list, function(a, b) if a.g ~= b.g then return a.g > b.g end return a.name < b.name end)
    res.items = list
    return res
end

-- Gold on hand of this ruleset and faction: { {key, gold, seen, me} } richest first, the
-- total, and the totals of your other groups: { {label, gold} } richest first.
function L.Characters()
    local mine, me = L.Char()
    stampGroup(mine)
    local list, total, sums = {}, 0, {}
    for key, c in pairs(L.DB().chars) do
        if c.gold and not sameGroup(c, mine) then
            local label = groupLabel(c.realm, c.faction) or "Not sorted yet (log in once)"
            sums[label] = (sums[label] or 0) + c.gold
        elseif c.gold then
            list[#list + 1] = { key = key, gold = c.gold, seen = c.seen, me = key == me }
            total = total + c.gold
        end
    end
    local others = {}
    for label, gold in pairs(sums) do others[#others + 1] = { label = label, gold = gold } end
    table.sort(others, function(a, b) return a.gold > b.gold end)
    table.sort(list, function(a, b) return a.gold > b.gold end)
    return list, total, others
end

---------------------------------------------------------------------------
-- The Gold view (a panel over the Market window)
---------------------------------------------------------------------------
local panel
local view = { range = "today", all = false }

local function money(c)
    local M = FP.Market
    return (M and M.FormatGold) and M.FormatGold(c) or tostring(c)
end
local function signed(c)
    if c == 0 then return "|cffc4c9d20|r" end
    return (c > 0 and "|cff40e080+|r" or "|cffff6060-|r") .. money(math.abs(c))
end

local function makeColumn(parent, x, w)
    local col = { rows = {}, used = 0, x = x, w = w, parent = parent }
    function col:Reset()
        for _, r in ipairs(self.rows) do r.l:SetText(""); r.r:SetText(""); r.bg:Hide() end
        self.used = 0
    end
    function col:Add(left, right, header)
        self.used = self.used + 1
        local r = self.rows[self.used]
        if not r then
            r = {}
            r.bg = parent:CreateTexture(nil, "BACKGROUND")
            r.bg:SetColorTexture(0.09, 0.11, 0.15, 0.92)
            r.l = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            r.l:SetJustifyH("LEFT"); r.l:SetWordWrap(false)
            r.r = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            r.r:SetJustifyH("RIGHT"); r.r:SetWordWrap(false)
            local y = -44 - (self.used - 1) * 19
            r.bg:SetPoint("TOPLEFT", self.x - 4, y + 2); r.bg:SetSize(self.w + 8, 18)
            r.l:SetPoint("TOPLEFT", self.x, y); r.l:SetWidth(self.w - 110)
            r.r:SetPoint("TOPRIGHT", parent, "TOPLEFT", self.x + self.w, y); r.r:SetWidth(120)
            self.rows[self.used] = r
        end
        r.l:SetText(left or ""); r.r:SetText(right or "")
        r.bg:SetShown(header and true or false)
        return r
    end
    function col:Gap() self:Add("", "") end
    function col:Room() return 23 - self.used end
    return col
end

function L.BuildPanel(win)
    if panel then return panel end
    local T = FP.Theme
    panel = CreateFrame("Frame", nil, win)
    panel:SetPoint("TOPLEFT", 12, -40)
    panel:SetPoint("BOTTOMRIGHT", -12, 12)
    panel:SetFrameLevel((win:GetFrameLevel() or 1) + 30)
    panel:EnableMouse(true)
    if T and T.Backdrop then T.Backdrop(panel, { 0.05, 0.06, 0.09, 0.98 }, T.C.BORDER, nil, { noShadow = true }) end

    panel.rangeBtns = {}
    local x = 10
    for _, r in ipairs(L.RANGES) do
        local key = r[1]
        local b = T.Button(panel, 82, 22, r[2], { small = true })
        b:SetPoint("TOPLEFT", x, -10)
        b:SetScript("OnClick", function() view.range = key; L.UpdatePanel() end)
        b._key = key
        panel.rangeBtns[#panel.rangeBtns + 1] = b
        x = x + 86
    end
    panel.whoBtn = T.Button(panel, 150, 22, "This character", { small = true })
    panel.whoBtn:SetPoint("TOPLEFT", x + 10, -10)
    panel.whoBtn:SetScript("OnClick", function() view.all = not view.all; L.UpdatePanel() end)
    panel.whoBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Whose gold", 1, 1, 1)
        T.AddTipBody(GameTooltip, "Each character's gold is counted while you play it.\nClick: switch between this character and all your " .. L.GroupName() .. " characters.\nOther rulesets and factions are kept apart, because gold can't move between them")
        GameTooltip:Show()
    end)
    panel.whoBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    panel.backBtn = T.Button(panel, 110, 22, "Back to prices", { small = true })
    panel.backBtn:SetPoint("TOPRIGHT", -10, -10)
    panel.backBtn:SetScript("OnClick", function() L.HidePanel() end)

    local w = math.floor(((win:GetWidth() or 926) - 24 - 50) / 2)
    panel.left = makeColumn(panel, 14, w)
    panel.right = makeColumn(panel, 14 + w + 30, w)
    panel:Hide()
    return panel
end

function L.IsPanelShown() return panel ~= nil and panel:IsShown() end
function L.ShowPanel(win)
    L.BuildPanel(win)
    panel:Show()
    L.UpdatePanel()
end
function L.HidePanel()
    if panel then panel:Hide() end
    if FP.MarketUI and FP.MarketUI.Update then FP.MarketUI.Update() end
end

local function rangeLabel()
    for _, r in ipairs(L.RANGES) do if r[1] == view.range then return r[2] end end
    return ""
end

function L.UpdatePanel()
    if not (panel and panel:IsShown()) then return end
    for _, b in ipairs(panel.rangeBtns) do b:SetActive(b._key == view.range) end
    panel.whoBtn:SetText(view.all and ("All " .. L.GroupName()) or "This character")
    panel.whoBtn:SetActive(view.all)

    local s = L.Summary(view.range, view.all)
    local left, right = panel.left, panel.right
    left:Reset(); right:Reset()

    left:Add("|cffffd200" .. rangeLabel() .. (view.all and (" · all " .. L.GroupName()) or "") .. "|r",
        "|cffffd200Net " .. signed(s.net) .. "|r", true)
    left:Gap()
    left:Add("|cff40e080Money in|r", money(s.totalIn), true)
    local anyIn = false
    for _, c in ipairs(L.INCOME) do
        local v = s.inc[c[1]]
        if v and v > 0 then left:Add("   " .. c[2], money(v)); anyIn = true end
    end
    if not anyIn then left:Add("   |cffc4c9d2Nothing yet|r", "") end
    left:Gap()
    left:Add("|cffff8a5cMoney out|r", money(s.totalOut), true)
    local anyOut = false
    for _, c in ipairs(L.SPENDING) do
        local v = s.out[c[1]]
        if v and v > 0 then left:Add("   " .. c[2], money(v)); anyOut = true end
    end
    if not anyOut then left:Add("   |cffc4c9d2Nothing yet|r", "") end

    right:Add("|cff8fd8ffAuction House|r", "|cffffd200Net " .. signed(s.ahNet) .. "|r", true)
    right:Add("   Sold " .. s.sold .. (s.sold == 1 and " auction" or " auctions") .. " for", money(s.gross))
    right:Add("   AH cut", money(s.cut))
    right:Add("   Bought", money(s.out.ahbuy or 0))
    right:Add("   Deposits paid", money(s.out.ahdeposit or 0))
    if s.depLost > 0 then right:Add("   |cffffb84dDeposits lost (didn't sell)|r", money(s.depLost)) end
    right:Gap()
    right:Add("|cff8fd8ffBest sellers|r", "", true)
    if #s.items == 0 then
        right:Add("   |cffc4c9d2No AH sales collected yet|r", "")
    else
        for i = 1, math.min(#s.items, 6) do
            local it = s.items[i]
            right:Add(string.format("   %s |cffc4c9d2x%d|r", it.name, it.q), money(it.g))
        end
    end
    right:Gap()
    local chars, total, others = L.Characters()
    right:Add("|cff8fd8ffGold on hand|r |cffc4c9d2" .. L.GroupName() .. "|r", money(total), true)
    for i = 1, math.min(#chars, math.max(1, right:Room() - 1 - #others)) do
        local ch = chars[i]
        right:Add("   " .. (ch.me and "|cffffffff" or "|cffc4c9d2") .. ch.key .. "|r", money(ch.gold))
    end
    for _, o in ipairs(others) do
        if right:Room() <= 0 then break end
        right:Add("|cffc4c9d2" .. o.label .. "|r", money(o.gold))
    end
end

L.OnChange = function() if L.IsPanelShown() then FP:Schedule("ledgerui", 0.2, L.UpdatePanel) end end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local WINDOWS = {
    MERCHANT_SHOW = { "merchant", true }, MERCHANT_CLOSED = { "merchant", false },
    MAIL_SHOW = { "mail", true }, MAIL_CLOSED = { "mail", false },
    TRAINER_SHOW = { "trainer", true }, TRAINER_CLOSED = { "trainer", false },
    TAXIMAP_OPENED = { "taxi", true }, TAXIMAP_CLOSED = { "taxi", false },
    TRADE_SHOW = { "trade", true }, TRADE_CLOSED = { "trade", false },
    BANKFRAME_OPENED = { "bank", true }, BANKFRAME_CLOSED = { "bank", false },
    LOOT_OPENED = { "loot", true }, LOOT_CLOSED = { "loot", false },
    AUCTION_HOUSE_SHOW = { "ah", true }, AUCTION_HOUSE_CLOSED = { "ah", false },
}
for ev, v in pairs(WINDOWS) do
    FP:On(ev, function() L.SetOpen(v[1], v[2]) end)
end
FP:On("TAXIMAP_CLOSED", function() L.Stamp("taxi") end)
FP:On("QUEST_TURNED_IN", function() L.Stamp("quest") end)
FP:On("CHAT_MSG_MONEY", function() L.Stamp("lootmsg") end)
FP:On("PLAYER_MONEY", function() L.OnMoney() end)

local hooked = false
local function hookOnce()
    if hooked or not hooksecurefunc then return end
    hooked = true
    -- Hooks run after the call, but the mail is still readable until the server answers.
    for _, fn in ipairs({ "TakeInboxMoney", "AutoLootMailItem" }) do
        if _G[fn] then pcall(hooksecurefunc, fn, function(index) pcall(L.NoteMailMoney, index) end) end
    end
    if _G.RepairAllItems then
        pcall(hooksecurefunc, "RepairAllItems", function(guild) if not guild then L.Stamp("repair") end end)
    end
    for _, fn in ipairs({ "PostAuction", "StartAuction" }) do
        if _G[fn] then pcall(hooksecurefunc, fn, function() L.Stamp("post") end) end
    end
    local A = C_AuctionHouse
    if A then
        for _, fn in ipairs({ "PostItem", "PostCommodity" }) do
            if A[fn] then pcall(hooksecurefunc, A, fn, function() L.Stamp("post") end) end
        end
    end
end

FP:On("PLAYER_ENTERING_WORLD", function()
    hookOnce()
    L.ResetMoney()
    local c = L.Char()
    c.gold, c.seen = GetMoney and GetMoney() or c.gold, now()
    c.class = UnitClass and select(2, UnitClass("player")) or c.class
    stampGroup(c)
    pcall(L.Prune)
end)
