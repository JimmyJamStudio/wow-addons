-- EZGG: Undermine Reals (WoW: Forever)
--   * Tracker section: Reals earned today, total vs the carry cap, daily reset countdown, and
--     (inside a dungeon) which bosses here already paid you today.
--   * Level 60: the weekly "In Demand" quest from Pix Xizzix in Booty Bay.
--   * Pix Xizzix's reward list in its own window (icons, prices, what you can afford, item
--     tooltips, Shift-click to link).
-- Self-contained: game APIs plus the data below, no other addon needed.
--
-- How Reals work (community guides, Dec 2026): every eligible dungeon boss pays Reals once per
-- character per day from about level 55; there is no daily quest. The weekly "In Demand"
-- (level 60) sends you to a rotating set of dungeons for three items.
local _, FP = ...
local U = {}

-- A small built-in icon from the theme ("ICON_CHECK", "ICON_DOT"), or nothing without one.
local function themeIcon(name)
    local T = FP.Theme
    return (T and T[name]) or ""
end
FP.Undermine = U

local REALS_ITEM_ID   = 226404
local REALS_ICON      = "Interface\\Icons\\INV_Misc_Coin_02"
local REALS_MIN_LEVEL = 55   -- some guides say 52: anyone already earning Reals sees it earlier
local WEEKLY_LEVEL    = 60
local DEFAULT_CAP     = 250  -- in-game tooltip; older guides say 165. The live currency max wins.
local BOSS_WINDOW     = 120  -- seconds after a boss kill in which new Reals count as that boss's
local LOOT_WINDOW     = 30   -- ... or after looting a corpse, when the boss had no encounter event

U.PIX = { npc = "Pix Xizzix", title = "Pix Xizzix (Undermine Trader)", area = 33,
          x = 28.4, y = 75.8, zone = "Stranglethorn Vale", town = "Booty Bay" }

-- Pix Xizzix's stock: { itemID, cost in Reals, name (shown until the game has the item cached) }
U.REWARDS = {
    { key = "trinket", label = "Trinkets", items = {
        { 272437, 125, "Adaptive Combat Assistant" },
        { 272440, 125, "Defender's Grip Stabilizer" },
        { 272439, 125, "Serenity Field" },
        { 272438, 125, "Weakness Analyzer" },
    } },
    { key = "belt", label = "Belts", items = {
        { 272393, 100, "Magician's Cord" },
        { 272394, 100, "Penitent's Cinch" },
        { 272395, 100, "Assassin's Waistguard" },
        { 272398, 100, "Caretaker's Cord" },
        { 272401, 100, "Elunite Cord" },
        { 272396, 100, "Shifter's Belt" },
        { 272402, 100, "Prophet's Waistcord" },
        { 272397, 100, "Ranger's Belt" },
        { 272399, 100, "Stormseeker's Girdle" },
        { 272410, 100, "Windseeker's Belt" },
        { 272405, 100, "Redeemer's Waistcord" },
        { 272403, 100, "Valiant's Waistguard" },
        { 272404, 100, "Vindicator's Belt" },
    } },
    { key = "cloak", label = "Cloaks", items = {
        { 272411, 75, "Arcanoweave Cloak" },
        { 272413, 75, "Drape of Recovery" },
        { 272414, 75, "Howler's Furs" },
        { 272415, 75, "Stalwart Cloak" },
    } },
    { key = "ring", label = "Rings", items = {
        { 272407, 75, "Blessed Band of Light" },
        { 272406, 75, "Channeler's Ring" },
        { 272408, 75, "Cutthroat's Signet" },
        { 272409, 75, "Ring of Awareness" },
    } },
    { key = "relic", label = "Idols, Librams & Totems", items = {
        { 272428, 50, "Enraged Idol" },
        { 272427, 50, "Howling Idol" },
        { 272429, 50, "Idol of Synthesis" },
        { 272430, 50, "Swarming Idol" },
        { 272436, 50, "Libram of Economy" },
        { 272435, 50, "Libram of Law" },
        { 272434, 50, "Sentinel's Libram" },
        { 272433, 50, "Burning Totem" },
        { 272431, 50, "Tidal Totem" },
        { 228176, 50, "Totem of the Storm" },
        { 4164,   15, "Libram" },
    } },
}

local KNOWN_WEEKLY_IDS = { [96088] = true } -- In Demand - Titan Relics; others are learned in play

---------------------------------------------------------------------------
-- Small helpers
---------------------------------------------------------------------------
local function now() return (time and time()) or 0 end

local function playerLevel()
    local ok, lv = pcall(UnitLevel, "player")
    return (ok and type(lv) == "number") and lv or 0
end

local function state()
    FP.db.reals = FP.db.reals or {}
    local s = FP.db.reals
    s.bosses = s.bosses or {}
    s.weeklyIDs = s.weeklyIDs or {}
    return s
end

local function instanceName()
    if not (IsInInstance and GetInstanceInfo) then return nil end
    local okI, inInst, kind = pcall(IsInInstance)
    if not (okI and inInst) or (kind ~= "party" and kind ~= "raid") then return nil end
    local okN, name = pcall(GetInstanceInfo)
    return (okN and type(name) == "string" and name ~= "") and name or nil
end

function U.FormatDuration(sec)
    sec = math.max(0, math.floor(sec or 0))
    local d = math.floor(sec / 86400)
    local h = math.floor((sec % 86400) / 3600)
    local m = math.floor((sec % 3600) / 60)
    if d > 0 then return string.format("%dd %dh", d, h) end
    if h > 0 then return string.format("%dh %dm", h, m) end
    return string.format("%dm", math.max(1, m))
end

local function isInDemand(title)
    return type(title) == "string" and title:find("^In Demand") ~= nil
end

---------------------------------------------------------------------------
-- Resets
---------------------------------------------------------------------------
local function nextDailyReset()
    if GetQuestResetTime then
        local ok, sec = pcall(GetQuestResetTime)
        if ok and type(sec) == "number" and sec > 0 and sec <= 2 * 86400 then return now() + sec end
    end
    return (math.floor(now() / 86400) + 1) * 86400 -- fallback: next UTC midnight
end

local function nextWeeklyReset()
    local DT = C_DateAndTime
    if DT and DT.GetSecondsUntilWeeklyReset then
        local ok, sec = pcall(DT.GetSecondsUntilWeeklyReset)
        if ok and type(sec) == "number" and sec > 0 and sec <= 8 * 86400 then return now() + sec end
    end
    -- Fallback: next Tuesday 15:00 UTC. Day 0 (1970-01-01) was a Thursday, so Tuesday is day % 7 == 5.
    local t = now()
    local day = math.floor(t / 86400)
    local reset = (day + (5 - day % 7) % 7) * 86400 + 15 * 3600
    if reset <= t then reset = reset + 7 * 86400 end
    return reset
end

local function rollDaily(s)
    if not s.resetAt or now() >= s.resetAt then
        s.today = 0
        s.bosses = {}
        s.resetAt = nextDailyReset()
    end
end

---------------------------------------------------------------------------
-- Reals count & cap
---------------------------------------------------------------------------
local cachedCurrencyID

-- qty, icon, cap
function U.Count()
    local CI = C_CurrencyInfo
    if CI then
        if cachedCurrencyID and CI.GetCurrencyInfo then
            local ok, info = pcall(CI.GetCurrencyInfo, cachedCurrencyID)
            if ok and type(info) == "table" and info.quantity ~= nil then
                local cap = (type(info.maxQuantity) == "number" and info.maxQuantity > 0) and info.maxQuantity or DEFAULT_CAP
                return info.quantity or 0, info.iconFileID or REALS_ICON, cap
            end
        end
        if CI.GetCurrencyListSize and CI.GetCurrencyListInfo then
            local okN, n = pcall(CI.GetCurrencyListSize)
            for i = 1, (okN and type(n) == "number" and n or 0) do
                local okI, info = pcall(CI.GetCurrencyListInfo, i)
                if okI and type(info) == "table" and not info.isHeader and type(info.name) == "string"
                    and info.name:lower():find("undermine real", 1, true) then
                    if info.currencyID then cachedCurrencyID = info.currencyID end
                    return info.quantity or 0, info.iconFileID or REALS_ICON,
                        (type(info.maxQuantity) == "number" and info.maxQuantity > 0) and info.maxQuantity or DEFAULT_CAP
                end
            end
        end
    end
    local getCount = (C_Item and C_Item.GetItemCount) or GetItemCount
    if getCount then
        local ok, n = pcall(getCount, REALS_ITEM_ID, true)
        if ok and type(n) == "number" then return n, REALS_ICON, DEFAULT_CAP end
    end
    return 0, REALS_ICON, DEFAULT_CAP
end

---------------------------------------------------------------------------
-- Earning: watch the count, credit new Reals to the boss just killed / looted
---------------------------------------------------------------------------
local lastBoss, lastLoot
local settledAt -- after login/zoning, count changes in a dungeon even without a boss or loot event

local function creditTo()
    local t = now()
    if lastBoss and t - lastBoss.at <= BOSS_WINDOW then return lastBoss.name end
    if lastLoot and t - lastLoot.at <= LOOT_WINDOW then return lastLoot.name end
    return nil
end

local function refreshTracker()
    if FP.Goals and FP.Goals.Update then FP:Schedule("undermine_tracker", 0.2, FP.Goals.Update) end
    if U.UpdateWindow then U.UpdateWindow() end
end

function U.OnCountChanged()
    if not FP.db then return end
    local s = state()
    rollDaily(s)
    local qty = U.Count()
    if s.lastQty == nil then s.lastQty = qty; return end
    local delta = qty - s.lastQty
    s.lastQty = qty
    -- Reals only come from bosses: a rise with no boss kill / corpse loot nearby (and outside a
    -- dungeon) is the client filling in the count after login, not Reals earned now.
    local boss = creditTo()
    local inst = instanceName()
    local settled = settledAt and now() >= settledAt
    if delta > 0 and (boss or (inst and settled)) then
        s.today = (s.today or 0) + delta
        boss = boss or "Boss"
        inst = inst or (lastBoss and lastBoss.inst) or ""
        local hit
        for _, b in ipairs(s.bosses) do
            if b.boss == boss and b.inst == inst then hit = b; break end
        end
        if hit then hit.n = hit.n + delta else s.bosses[#s.bosses + 1] = { boss = boss, inst = inst, n = delta } end
    end
    if delta ~= 0 then refreshTracker() end
end

function U.NoteBossKill(name)
    if type(name) == "string" and name ~= "" then
        lastBoss = { name = name, inst = instanceName(), at = now() }
    end
end

local function noteLootTarget()
    if not (UnitExists and UnitExists("target")) then return end
    local okD, dead = pcall(UnitIsDead, "target")
    if not (okD and dead) then return end
    local okN, name = pcall(UnitName, "target")
    if okN and type(name) == "string" and not (issecretvalue and issecretvalue(name)) then
        lastLoot = { name = name, at = now() }
    end
end

---------------------------------------------------------------------------
-- Weekly "In Demand"
---------------------------------------------------------------------------
-- { status = "locked"|"available"|"active"|"done", title, questID, resetIn }
function U.WeeklyState()
    if playerLevel() < WEEKLY_LEVEL then return { status = "locked" } end
    local s = state()
    local QL = C_QuestLog
    -- In the quest log right now?
    if QL and QL.GetNumQuestLogEntries and QL.GetInfo then
        local okN, n = pcall(QL.GetNumQuestLogEntries)
        for i = 1, (okN and type(n) == "number" and n or 0) do
            local okI, info = pcall(QL.GetInfo, i)
            if okI and type(info) == "table" and not info.isHeader and info.questID and isInDemand(info.title) then
                s.weeklyIDs[info.questID] = true
                local done = QL.IsComplete and select(2, pcall(QL.IsComplete, info.questID)) == true
                return { status = "active", title = info.title, questID = info.questID, ready = done }
            end
        end
    end
    -- Turned in this week?
    if s.weeklyDoneUntil and now() < s.weeklyDoneUntil then
        return { status = "done", resetIn = s.weeklyDoneUntil - now() }
    end
    if QL and QL.IsQuestFlaggedCompleted then
        for id in pairs(KNOWN_WEEKLY_IDS) do s.weeklyIDs[id] = true end
        for id in pairs(s.weeklyIDs) do
            local ok, done = pcall(QL.IsQuestFlaggedCompleted, id)
            if ok and done == true then
                s.weeklyDoneUntil = nextWeeklyReset()
                return { status = "done", resetIn = s.weeklyDoneUntil - now() }
            end
        end
    end
    return { status = "available" }
end

local logTitles = {}
local function rememberLogTitles()
    local QL = C_QuestLog
    if not (QL and QL.GetNumQuestLogEntries and QL.GetInfo) then return end
    local okN, n = pcall(QL.GetNumQuestLogEntries)
    for i = 1, (okN and type(n) == "number" and n or 0) do
        local okI, info = pcall(QL.GetInfo, i)
        if okI and type(info) == "table" and not info.isHeader and info.questID then
            logTitles[info.questID] = info.title
        end
    end
end

function U.OnQuestTurnedIn(questID)
    if not (FP.db and questID) then return end
    local title = logTitles[questID]
    if not title and C_QuestLog and C_QuestLog.GetTitleForQuestID then
        local ok, t = pcall(C_QuestLog.GetTitleForQuestID, questID)
        if ok then title = t end
    end
    if isInDemand(title) or KNOWN_WEEKLY_IDS[questID] then
        local s = state()
        s.weeklyIDs[questID] = true
        s.weeklyDoneUntil = nextWeeklyReset()
        refreshTracker()
    end
end

---------------------------------------------------------------------------
-- Visibility & tracker lines (rendered by Goals.lua like the other sections)
---------------------------------------------------------------------------
function U.IsTracked()
    return not (FP.db and FP.db.reals and FP.db.reals.hidden)
end

function U.SetTracked(on)
    state().hidden = (not on) or nil
    refreshTracker()
end

-- Eligible: level 55+, or already holding / earning Reals.
function U.IsEligible()
    if playerLevel() >= REALS_MIN_LEVEL then return true end
    local qty = U.Count()
    if qty > 0 then return true end
    local s = FP.db and FP.db.reals
    return s and (s.today or 0) > 0 or false
end

function U.Waypoint()
    local P = U.PIX
    if FP.Trade and FP.Trade.Waypoint then
        FP.Trade.Waypoint(P.title, P.npc, P.area, P.x, P.y, P.zone)
    else
        FP:Print(string.format("%s: %s, %s (%.1f, %.1f).", P.title, P.town, P.zone, P.x, P.y))
    end
end

-- Today's Reals grouped per dungeon: { { inst, n, bosses = { {boss, n} } } }
function U.TodayByInstance()
    local s = state()
    rollDaily(s)
    local list, byInst = {}, {}
    for _, b in ipairs(s.bosses) do
        local key = b.inst ~= "" and b.inst or "Elsewhere"
        local g = byInst[key]
        if not g then
            g = { inst = key, n = 0, bosses = {} }
            byInst[key] = g
            list[#list + 1] = g
        end
        g.n = g.n + b.n
        g.bosses[#g.bosses + 1] = { boss = b.boss, n = b.n }
    end
    return list
end

function U.TrackerLines()
    local lines, keys, meta = {}, {}, {}
    if not (FP.db and U.IsTracked() and U.IsEligible()) then return lines, keys, meta end
    local s = state()
    rollDaily(s)
    local qty, icon, cap = U.Count()
    local T = FP.Theme
    local ic = (T and T.IconTag and T.IconTag(icon, 12)) or ""
    local atCap = qty >= cap
    local capCol = atCap and "|cffff9e3d" or "|cffc8d0dc"
    local resetIn = (s.resetAt or now()) - now()
    local P = U.PIX

    lines[1] = string.format("%s |cffffd240Undermine Reals|r  |cff33f29e%d today|r |cff6e7888·|r %s%d/%d|r",
        ic, s.today or 0, capCol, qty, cap)
    keys[1] = "reals"
    meta[1] = {
        rail = atCap and "prereq" or "active",
        progCur = qty, progMax = cap,
        tip = "Tarnished Undermine Reals",
        tipBody = string.format("Every dungeon boss pays Reals once per day (from level %d). Spend them at %s in %s.\n"
            .. "|cff33f29eLeft-click:|r Pix's rewards  ·  |cff33f29eRight-click:|r map arrow to Pix", REALS_MIN_LEVEL, P.npc, P.town),
        click = function() U.ShowRewards() end,
        rightClick = function() U.Waypoint() end,
    }

    local function add(text, m)
        lines[#lines + 1] = text
        meta[#lines] = m
    end
    local openPix = function() U.ShowRewards() end

    if atCap then
        add("  |cffff9e3dAt the cap: spend some before your next run|r", { rail = "prereq", click = openPix,
            tip = "Reals cap", tipBody = "New Reals are lost while you're at the cap. Click to see Pix's rewards." })
    end

    local inst = instanceName()
    local today = U.TodayByInstance()
    if inst then
        local here
        for _, g in ipairs(today) do if g.inst == inst then here = g end end
        if here then
            local parts = {}
            for _, b in ipairs(here.bosses) do parts[#parts + 1] = themeIcon("ICON_CHECK") .. " " .. b.boss end
            add(string.format("  |cffc8d0dc%s today:|r %s", inst, table.concat(parts, "  ")), { rail = "ready",
                tip = inst, tipBody = "Bosses here that already paid you Reals today. Any other boss here still pays." })
        else
            add(string.format("  |cffc8d0dc%s:|r no Reals here yet today", inst), { rail = "info",
                tip = inst, tipBody = "Every boss in this dungeon still pays Reals today." })
        end
    elseif #today > 0 then
        local parts = {}
        for _, g in ipairs(today) do parts[#parts + 1] = string.format("%s |cff33f29e+%d|r", g.inst, g.n) end
        add("  |cffc8d0dcToday:|r " .. table.concat(parts, " |cff6e7888·|r "), { rail = "ready",
            tip = "Reals today", tipBody = "Dungeons that paid you Reals since the daily reset." })
    end

    add(string.format("  |cff8a909eDaily reset in %s · spend at %s, %s|r", U.FormatDuration(resetIn), P.npc, P.town),
        { rail = "info", click = function() U.Waypoint() end, tip = P.title,
          tipBody = string.format("%s, %s (%.1f, %.1f). Click for a map arrow.", P.town, P.zone, P.x, P.y) })

    local wk = U.WeeklyState()
    local weekLeft = U.FormatDuration(nextWeeklyReset() - now())
    if wk.status == "available" then
        add("  " .. themeIcon("ICON_DOT") .. " Weekly: |cffffffffIn Demand|r from Pix Xizzix", { rail = "active",
            sub = string.format("%s (%.1f, %.1f) · level 60 · 3 dungeon items for an Undermine Satchel", P.town, P.x, P.y),
            click = function() U.Waypoint() end, tip = "Weekly: In Demand",
            tipBody = "Pix Xizzix gives one In Demand quest a week (it changes which dungeons each week). "
                .. "Unfinished quest items are lost at the weekly reset, in " .. weekLeft .. ".\nClick for a map arrow to Pix." })
    elseif wk.status == "active" then
        add(string.format("  %s Weekly: |cffffffff%s|r %s", themeIcon("ICON_DOT"), wk.title,
            (wk.ready and "|cff33f29e(ready to turn in)|r" or "|cff8a909e(in your quest log)|r")
                .. " |cff8a909e· weekly reset in " .. weekLeft .. "|r"),
            { rail = wk.ready and "ready" or "active", questID = wk.questID,
              click = function() U.Waypoint() end, tip = wk.title,
              tipBody = "Turn it in to Pix Xizzix in Booty Bay before the weekly reset.\n|cffbcc3cfLeft-click for a map arrow. Right-click to share or link the quest.|r" })
    elseif wk.status == "done" then
        add(string.format("  %s |cffc4c9d2Weekly In Demand done · next in %s|r", themeIcon("ICON_CHECK"), U.FormatDuration(wk.resetIn)),
            { rail = "done", tip = "Weekly: In Demand", tipBody = "Done for this week." })
    end
    return lines, keys, meta
end

---------------------------------------------------------------------------
-- Pix Xizzix's rewards window
---------------------------------------------------------------------------
local win, scroll, content, header, rows, catRows = nil, nil, nil, nil, {}, {}
local WIDTH, HEIGHT, ROW_H = 420, 520, 24

local function itemInfo(id, fallback)
    local name, link, quality, icon
    if GetItemInfo then
        local ok, n, l, q, _, _, _, _, _, _, tex = pcall(GetItemInfo, id)
        if ok then name, link, quality, icon = n, l, q, tex end
    end
    if not icon then
        local getIcon = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
        if getIcon then
            local ok, tex = pcall(getIcon, id)
            if ok then icon = tex end
        end
    end
    if not name and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    return name or fallback, link, quality, icon or 134400
end

local function qualityHex(q)
    local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c and c.hex then return c.hex end
    return "|cffffffff"
end

local function makeRow(i)
    local r = CreateFrame("Button", nil, content)
    r:SetSize(WIDTH - 52, ROW_H)
    if FP.Theme and FP.Theme.RowHighlight then FP.Theme.RowHighlight(r, i) end
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(20, 20)
    r.icon:SetPoint("LEFT", 4, 0)
    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.name:SetPoint("LEFT", 30, 0)
    r.name:SetPoint("RIGHT", -86, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.cost = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.cost:SetPoint("RIGHT", -6, 0)
    r.cost:SetJustifyH("RIGHT")
    r:RegisterForClicks("LeftButtonUp")
    r:SetScript("OnEnter", function(self)
        if not self.itemID then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if GameTooltip.SetItemByID then GameTooltip:SetItemByID(self.itemID) else GameTooltip:AddLine(self.itemName or "") end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(string.format("Costs %d Tarnished Undermine Reals at Pix Xizzix (Booty Bay).", self.price or 0), 1, 0.85, 0.35, true)
        GameTooltip:AddLine(FP.Theme.FormatHint("Shift-click: link in chat  ·  Ctrl-click: try it on"), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:SetScript("OnClick", function(self)
        local link = self.itemLink or (self.itemID and select(2, itemInfo(self.itemID)))
        if not link then return end
        if IsShiftKeyDown and IsShiftKeyDown() and ChatEdit_InsertLink then
            ChatEdit_InsertLink(link)
        elseif IsControlKeyDown and IsControlKeyDown() and DressUpItemLink then
            DressUpItemLink(link)
        end
    end)
    return r
end

local function makeCatRow()
    local fs = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetJustifyH("LEFT")
    return fs
end

local function buildWindow()
    local T = FP.Theme
    win = T.Window("EZGGRealsFrame", WIDTH, HEIGHT, "Pix Xizzix · Undermine Trader")
    header = win:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    header:SetPoint("TOPLEFT", 16, -48)
    header:SetPoint("RIGHT", -16, 0)
    header:SetJustifyH("LEFT")

    win.info = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    win.info:SetPoint("TOPLEFT", 16, -70)
    win.info:SetPoint("RIGHT", -16, 0)
    win.info:SetJustifyH("LEFT")
    win.info:SetText(string.format("|cff9aa4b4Earn Reals from dungeon bosses: each boss pays once per day per character "
        .. "(level %d+). At level %d, Pix also has a weekly |cffffffffIn Demand|r|cff9aa4b4 quest.|r", REALS_MIN_LEVEL, WEEKLY_LEVEL))

    win.arrowBtn = T.Button(win, 110, 22, "Map arrow to Pix", { small = true })
    win.arrowBtn:SetPoint("TOPLEFT", 16, -100)
    win.arrowBtn:SetScript("OnClick", function() U.Waypoint() end)

    win.trackBox = T.Checkbox(win, "Show in tracker", nil, nil, { small = true })
    win.trackBox:SetPoint("LEFT", win.arrowBtn, "RIGHT", 14, 0)
    win.trackBox:SetScript("OnClick", function(self)
        local v = self:GetChecked() and true or false
        U.SetTracked(v)
    end)

    scroll = CreateFrame("ScrollFrame", "EZGGRealsScroll", win, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 14, -132)
    scroll:SetPoint("BOTTOMRIGHT", -30, 30)
    if T.StyleScrollBar then T.StyleScrollBar(scroll) end
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(WIDTH - 52, 1)
    scroll:SetScrollChild(content)

    win.foot = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    win.foot:SetPoint("BOTTOMLEFT", 16, 12)
    win.foot:SetPoint("RIGHT", -16, 0)
    win.foot:SetJustifyH("LEFT")
    win.foot:SetText("Prices from community data; Pix's own window has the final say.")

    win:SetScript("OnShow", function() U.UpdateWindow() end)
end

function U.UpdateWindow()
    if not (win and win:IsShown()) then return end
    local qty, icon, cap = U.Count()
    local T = FP.Theme
    local ic = (T and T.IconTag and T.IconTag(icon, 14)) or ""
    local s = state()
    rollDaily(s)
    header:SetText(string.format("%s You have |cffffd240%d|r / %d Reals  |cff6e7888·|r  |cff33f29e+%d today|r",
        ic, qty, cap, s.today or 0))
    if win.trackBox and win.trackBox.SetChecked then win.trackBox:SetChecked(U.IsTracked()) end

    local y, ri, ci = -2, 0, 0
    for _, cat in ipairs(U.REWARDS) do
        ci = ci + 1
        local c = catRows[ci] or makeCatRow()
        catRows[ci] = c
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", 4, y - 6)
        c:SetText(cat.label)
        c:Show()
        y = y - 24
        for _, it in ipairs(cat.items) do
            ri = ri + 1
            local r = rows[ri] or makeRow(ri)
            rows[ri] = r
            local id, price, fallback = it[1], it[2], it[3]
            local name, link, quality, tex = itemInfo(id, fallback)
            r.itemID, r.itemLink, r.itemName, r.price = id, link, name, price
            r.icon:SetTexture(tex)
            r.name:SetText(qualityHex(quality) .. name .. "|r")
            if qty >= price then
                r.cost:SetText(string.format("%s |cff33f29e%d|r", themeIcon("ICON_CHECK"), price))
            else
                r.cost:SetText(string.format("|cffc8d0dc%d|r |cff6e7888(%d more)|r", price, price - qty))
            end
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, y)
            r:Show()
            y = y - ROW_H
        end
    end
    for i = ri + 1, #rows do rows[i]:Hide() end
    for i = ci + 1, #catRows do catRows[i]:Hide() end
    content:SetHeight(math.max(1, -y + 4))
end

function U._WindowRows() return rows end -- offline tests

function U.ShowRewards()
    if not win then buildWindow() end
    win:Show()
    U.UpdateWindow()
end

function U.ToggleRewards()
    if win and win:IsShown() then win:Hide() else U.ShowRewards() end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
FP:On("PLAYER_ENTERING_WORLD", function()
    settledAt = now() + 10
    rememberLogTitles()
    U.OnCountChanged()
end)
FP:On("CURRENCY_DISPLAY_UPDATE", function() U.OnCountChanged() end)
FP:On("BAG_UPDATE_DELAYED", function() U.OnCountChanged() end)
FP:On("ENCOUNTER_END", function(_, _, encounterName, _, _, success)
    if success == 1 or success == true then U.NoteBossKill(encounterName) end
end)
FP:On("BOSS_KILL", function(_, _, encounterName) U.NoteBossKill(encounterName) end)
FP:On("LOOT_OPENED", noteLootTarget)
FP:On("LOOT_READY", noteLootTarget)
FP:On("QUEST_ACCEPTED", rememberLogTitles)
FP:On("QUEST_LOG_UPDATE", function() FP:Schedule("undermine_titles", 0.5, rememberLogTitles) end)
FP:On("QUEST_TURNED_IN", function(_, questID) U.OnQuestTurnedIn(questID) end)
FP:On("PLAYER_LEVEL_UP", refreshTracker)
FP:On("GET_ITEM_INFO_RECEIVED", function()
    if win and win:IsShown() then FP:Schedule("undermine_items", 0.2, U.UpdateWindow) end
end)
