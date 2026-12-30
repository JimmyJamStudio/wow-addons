-- EZGG quest details: everything about one quest in EZGG's own window (objectives with
-- progress, the quest text, rewards, where to go), opened from the quest tracker.
--
-- Why not just open Blizzard's Quest Log? Opening it (or the world map) from addon code runs
-- Blizzard's window code under EZGG's taint, and the next bank, vendor or mailbox then opens
-- your bags tainted: bag right-clicks are blocked until /reload. So the details live here, and
-- the "Quest Log" button is a secure button: the game itself clicks the Quest Log micro button,
-- exactly like a /click macro, so no EZGG code runs Blizzard's window code. Secure buttons
-- can't be shown, hidden or moved in combat, so it sits on its own (parented to UIParent,
-- never to this window, which stays free to move) and only shows out of combat.
local _, FP = ...
local QI = {}
FP.QuestInfo = QI

local W, H = 440, 470
local PAD = 16

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local res = { pcall(fn, ...) }
    if not res[1] then return nil end
    return unpack(res, 2)
end

local function logIndexFor(qid)
    if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then
        return call(C_QuestLog.GetLogIndexForQuestID, qid)
    end
    return call(_G.GetQuestLogIndexByID, qid)
end

---------------------------------------------------------------------------
-- What we know about a quest (no frames: tested offline)
---------------------------------------------------------------------------
-- Currency rewards are separate from item rewards, including the PvP weeklies.
local function currency(out, info)
    if type(info) ~= "table" or not info.name or info.name == "" then return end
    local amount = info.totalRewardAmount or info.baseRewardAmount
    if not amount or amount <= 0 then return end
    out[#out + 1] = { name = info.name, icon = info.texture, amount = amount, currencyID = info.currencyID }
end

local function extraRewards(q)
    local id, out = q.id, q.bonuses
    local system, log = C_QuestInfoSystem or {}, C_QuestLog or {}
    local currencies = call(system.GetQuestRewardCurrencies, id)
    if not currencies or #currencies == 0 then currencies = call(log.GetQuestRewardCurrencies, id) end
    for _, info in ipairs(currencies or {}) do currency(out, info) end
    if #out == 0 then
        for i = 1, call(_G.GetNumQuestLogRewardCurrencies, id) or 0 do
            local info = call(log.GetQuestRewardCurrencyInfo, id, i, false)
            if not info then
                local name, texture, amount, currencyID = call(_G.GetQuestLogRewardCurrencyInfo, i, id)
                info = { name = name, texture = texture, totalRewardAmount = amount, currencyID = currencyID }
            end
            currency(out, info)
        end
    end
    local honor = call(_G.GetQuestLogRewardHonor, id)
    if type(honor) == "number" and honor > 0 then
        local label = _G.HONOR_POINTS or "Honor Points"
        local found = false
        for _, c in ipairs(out) do
            if c.name == label or c.name == "Honor Points" or c.name == _G.HONOR then found = true end
        end
        if not found then out[#out + 1] = { name = label, amount = honor } end
    end
    for _, rep in ipairs(call(log.GetQuestLogMajorFactionReputationRewards, id) or {}) do
        local faction = C_Reputation and call(C_Reputation.GetFactionDataByID, rep.factionID)
        local name = faction and faction.name or call(_G.GetFactionInfoByID, rep.factionID)
        if name and rep.rewardAmount then
            out[#out + 1] = { name = name .. " reputation", amount = rep.rewardAmount }
        end
    end
    for _, spellID in ipairs(call(system.GetQuestRewardSpells, id) or {}) do
        local spell = call(system.GetQuestRewardSpellInfo, id, spellID)
        if spell and spell.name and spell.name ~= "" then
            out[#out + 1] = { name = spell.name, icon = spell.texture }
        end
    end
    local skill, icon, points = call(_G.GetQuestLogRewardSkillPoints, id)
    if skill and type(points) == "number" and points > 0 then
        out[#out + 1] = { name = skill, icon = icon, amount = points }
    end
    local title = call(_G.GetQuestLogRewardTitle, id)
    if type(title) == "string" and title ~= "" then out[#out + 1] = { name = "Title: " .. title } end
end

-- { id, title, level, zone, complete, failed, description, objectiveText,
--   objectives = { { text, done } }, money, xp,
--   rewards = { { itemID, name, icon, count } }, choices = { ... } }
function QI.Collect(qid)
    local q = { id = qid, objectives = {}, rewards = {}, choices = {}, bonuses = {} }
    local QL = C_QuestLog
    local logIdx = logIndexFor(qid)
    q.logIdx = logIdx
    -- Picking the quest is what the older text and reward calls read; it opens nothing.
    if QL and QL.SetSelectedQuest then call(QL.SetSelectedQuest, qid)
    elseif logIdx then call(_G.SelectQuestLogEntry, logIdx) end

    local info = logIdx and QL and QL.GetInfo and call(QL.GetInfo, logIdx)
    if type(info) == "table" then
        q.title, q.level = info.title, info.level
        q.complete = info.isComplete == true or info.isComplete == 1
        q.failed = info.isComplete == -1
    end
    q.title = q.title or (QL and call(QL.GetTitleForQuestID, qid)) or ("Quest " .. qid)
    if QL and QL.IsComplete then
        local done = call(QL.IsComplete, qid)
        if done ~= nil then q.complete = done and true or false end
    end
    -- The zone header the quest sits under in the log
    if logIdx and QL and QL.GetInfo then
        for i = logIdx - 1, 1, -1 do
            local h = call(QL.GetInfo, i)
            if type(h) == "table" and h.isHeader then q.zone = h.title break end
        end
    end

    local desc, objText = call(_G.GetQuestLogQuestText, logIdx)
    q.description = (type(desc) == "string" and desc ~= "") and desc or nil
    q.objectiveText = (type(objText) == "string" and objText ~= "") and objText or nil

    local objs = QL and call(QL.GetQuestObjectives, qid)
    if type(objs) == "table" then
        for _, o in ipairs(objs) do
            if type(o) == "table" and o.text and o.text ~= "" then
                q.objectives[#q.objectives + 1] = { text = o.text, done = o.finished and true or false }
            end
        end
    end

    local money = call(_G.GetQuestLogRewardMoney, qid)
    q.money = (type(money) == "number" and money > 0) and money or nil
    local xp = call(_G.GetQuestLogRewardXP, qid)
    q.xp = (type(xp) == "number" and xp > 0) and xp or nil

    local function items(countFn, infoFn, out)
        local n = call(countFn, qid) or 0
        for i = 1, (type(n) == "number" and n or 0) do
            local loot = out == q.choices and call(_G.GetQuestLogChoiceInfoLootType, i, qid)
            if loot == 1 then -- LOOT_LIST_CURRENCY
                currency(out, QL and call(QL.GetQuestRewardCurrencyInfo, qid, i, true))
            else
                local name, icon, count, _, _, itemID = call(infoFn, i, qid)
                if name or itemID then
                    out[#out + 1] = { name = name, icon = icon, count = count or 1, itemID = itemID }
                end
            end
        end
    end
    items(_G.GetNumQuestLogRewards, _G.GetQuestLogRewardInfo, q.rewards)
    items(_G.GetNumQuestLogChoices, _G.GetQuestLogChoiceInfo, q.choices)
    extraRewards(q)
    return q
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local win, secureBtn
local current        -- { id, nav, link, share } for the quest shown

local function gold(c)
    local M = FP.Market
    if M and M.ExactGold then return M.ExactGold(c) end
    if M and M.FormatGold then return M.FormatGold(c) end
    return string.format("%dg %ds %dc", math.floor(c / 10000), math.floor(c / 100) % 100, c % 100)
end

local function questLogKey()
    local key = call(_G.GetBindingKey, "TOGGLEQUESTLOG")
    if not key then return nil end
    return call(_G.GetBindingText, key) or key
end

-- The button the game clicks for us. Nil when the client has no Quest Log micro button.
local function ensureSecure()
    if secureBtn or (InCombatLockdown and InCombatLockdown()) then return secureBtn end
    local micro = _G.QuestLogMicroButton
    if not micro then return nil end
    local T = FP.Theme
    local b = CreateFrame("Button", "EZGGQuestLogButton", UIParent, "SecureActionButtonTemplate")
    b:SetSize(120, 24)
    b:SetFrameStrata("DIALOG")
    b:RegisterForClicks("LeftButtonUp")
    b:SetAttribute("useOnKeyDown", false)
    b:SetAttribute("type", "click")
    b:SetAttribute("clickbutton", micro)
    if T and T.Backdrop then T.Backdrop(b, T.C.INPUT_BG, T.C.ACCENT_BORDER) end
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.text:SetPoint("CENTER")
    b.text:SetText("Open Quest Log")
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 1, -1)
    hl:SetPoint("BOTTOMRIGHT", -1, 1)
    hl:SetColorTexture(0.20, 0.95, 0.62, 0.18)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Open the Quest Log", 1, 1, 1)
        GameTooltip:AddLine("This quest is picked in it for you.", 0.8, 0.85, 0.9, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:Hide()
    secureBtn = b
    return b
end

-- Put the secure button over its slot in the window (out of combat only).
local function placeSecure()
    if not (win and win:IsShown()) or (InCombatLockdown and InCombatLockdown()) then return end
    local b = ensureSecure()
    if not b then
        win.logHint:Show()
        return
    end
    local l, r, bottom = win:GetLeft(), win:GetRight(), win:GetBottom()
    if not (l and r and bottom) then return end
    local rel = win:GetEffectiveScale() / UIParent:GetEffectiveScale()
    b:SetScale(rel)
    b:ClearAllPoints()
    b:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMLEFT", r - PAD, bottom + 12)
    b:Show()
    win.logHint:Hide()
    win._placed = string.format("%.1f:%.1f:%.3f", r, bottom, rel)
end
QI.PlaceSecure = placeSecure

local function hideSecure()
    if secureBtn and not (InCombatLockdown and InCombatLockdown()) then secureBtn:Hide() end
end

local function makeButton(parent, w, text, fn)
    local T = FP.Theme
    local b = (T and T.Button) and T.Button(parent, w, 24, text, { small = true })
        or CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    if not (T and T.Button) then b:SetSize(w, 24); b:SetText(text) end
    b:SetScript("OnClick", fn)
    return b
end

local function build()
    local T = FP.Theme
    win = T.Window("EZGGQuestInfo", W, H, "Quest")
    win:SetFrameStrata("HIGH")

    win.qTitle = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    win.qTitle:SetPoint("TOPLEFT", PAD, -46)
    win.qTitle:SetPoint("TOPRIGHT", -PAD, -46)
    win.qTitle:SetJustifyH("LEFT")
    win.qTitle:SetWordWrap(true)

    win.qSub = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    win.qSub:SetPoint("TOPLEFT", win.qTitle, "BOTTOMLEFT", 0, -4)
    win.qSub:SetPoint("TOPRIGHT", win.qTitle, "BOTTOMRIGHT", 0, -4)
    win.qSub:SetJustifyH("LEFT")

    local scroll = CreateFrame("ScrollFrame", "EZGGQuestInfoScroll", win, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", PAD, -96)
    scroll:SetPoint("BOTTOMRIGHT", -PAD - 20, 48)
    if T.StyleScrollBar then T.StyleScrollBar(scroll) end
    local body = CreateFrame("Frame", nil, scroll)
    body:SetSize(W - 2 * PAD - 24, 400)
    scroll:SetScrollChild(body)
    win.scroll, win.body = scroll, body
    win.lines, win.items = {}, {}

    -- Bottom row: arrow, link, share; the secure Quest Log button floats over the right slot.
    win.arrowBtn = makeButton(win, 70, "Arrow", function()
        local n = current and current.nav
        if n and FP.Trade and FP.Trade.Waypoint then
            FP.Trade.Waypoint(win.qTitle:GetText() or "Quest", n.label or n.kind or "", n.areaID, n.x, n.y, n.zoneName, n.uiMap)
        end
    end)
    win.arrowBtn:SetPoint("BOTTOMLEFT", PAD, 12)
    win.linkBtn = makeButton(win, 70, "Link", function()
        if current and current.link then current.link() end
    end)
    win.linkBtn:SetPoint("LEFT", win.arrowBtn, "RIGHT", 6, 0)
    win.shareBtn = makeButton(win, 70, "Share", function()
        if not current then return end
        if C_QuestLog and C_QuestLog.SetSelectedQuest then call(C_QuestLog.SetSelectedQuest, current.id) end
        call(_G.QuestLogPushQuest)
    end)
    win.shareBtn:SetPoint("LEFT", win.linkBtn, "RIGHT", 6, 0)
    win.logHint = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    win.logHint:SetPoint("BOTTOMRIGHT", -PAD, 18)
    win.logHint:SetJustifyH("RIGHT")

    -- Keep the floating secure button on its slot as the window moves or scales.
    local wait = 0
    win:HookScript("OnUpdate", function(self, elapsed)
        wait = wait - elapsed
        if wait > 0 then return end
        wait = 0.1
        if InCombatLockdown and InCombatLockdown() then return end
        local l, r, bottom = self:GetLeft(), self:GetRight(), self:GetBottom()
        if not (l and r and bottom) then return end
        local rel = self:GetEffectiveScale() / UIParent:GetEffectiveScale()
        if string.format("%.1f:%.1f:%.3f", r, bottom, rel) ~= self._placed then placeSecure() end
    end)
    win:HookScript("OnHide", function() hideSecure(); win._placed = nil end)
end

local function line(i)
    local fs = win.lines[i]
    if not fs then
        fs = win.body:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(true)
        fs:SetWidth(win.body:GetWidth())
        win.lines[i] = fs
    end
    return fs
end

local function itemRow(i)
    local r = win.items[i]
    if not r then
        r = CreateFrame("Button", nil, win.body)
        r:SetSize(win.body:GetWidth(), 24)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(20, 20)
        r.icon:SetPoint("LEFT", 2, 0)
        r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.text:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
        r.text:SetPoint("RIGHT", -2, 0)
        r.text:SetJustifyH("LEFT")
        r:SetScript("OnEnter", function(self)
            if self.itemID and GameTooltip.SetItemByID then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetItemByID(self.itemID)
                GameTooltip:Show()
            end
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r:SetScript("OnClick", function(self)
            if self.itemID and IsShiftKeyDown and IsShiftKeyDown() and ChatEdit_InsertLink then
                local link = select(2, GetItemInfo(self.itemID))
                if link then ChatEdit_InsertLink(link) end
            end
        end)
        win.items[i] = r
    end
    return r
end

local function render(q)
    local nl, ni, y = 0, 0, 0
    local function text(s, r, g, b, gap)
        nl = nl + 1
        local fs = line(nl)
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", 0, -y)
        fs:SetText(s)
        fs:SetTextColor(r or 1, g or 1, b or 1)
        fs:Show()
        y = y + (fs:GetStringHeight() or 14) + (gap or 4)
    end
    local function heading(s) if y > 0 then y = y + 8 end; text(s, 0.20, 0.95, 0.62, 4) end
    local function bonus(it)
        local icon = it.icon and ("|T" .. it.icon .. ":18:18|t ") or ""
        local amount = it.amount and ("|cffffd240" .. it.amount .. "|r ") or ""
        text(icon .. amount .. it.name, 1, 1, 1, 6)
    end
    local function item(it)
        if it.amount then return bonus(it) end
        ni = ni + 1
        local r = itemRow(ni)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 0, -y)
        r.itemID = it.itemID
        r.icon:SetTexture(it.icon or 134400)
        r.text:SetText((it.name or ("item " .. tostring(it.itemID))) .. ((it.count or 1) > 1 and (" x" .. it.count) or ""))
        r:Show()
        y = y + 26
    end

    heading(q.complete and "Ready to turn in" or "Objectives")
    if #q.objectives > 0 then
        for _, o in ipairs(q.objectives) do
            if o.done then text("|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12|t " .. o.text, 0.55, 0.62, 0.70)
            else text("•  " .. o.text, 1, 1, 1) end
        end
    elseif q.objectiveText then
        text(q.objectiveText, 1, 1, 1)
    end
    if q.complete and q.objectiveText and #q.objectives > 0 then text(q.objectiveText, 0.75, 0.78, 0.84) end
    local n = current and current.nav
    if n and n.x and n.y then
        text(string.format("|cff6bb0ff%s:|r %s (%s %.1f, %.1f)", n.kind or "Go to", n.label or "",
            n.zoneName or "", n.x, n.y), 0.9, 0.9, 0.9)
    end
    if q.description then
        heading("Description")
        text(q.description, 0.86, 0.84, 0.78)
    end
    if q.money or q.xp or #q.rewards > 0 or #q.choices > 0 or #q.bonuses > 0 then
        heading("Rewards")
        local parts = {}
        if q.money then parts[#parts + 1] = gold(q.money) end
        if q.xp then parts[#parts + 1] = string.format("|cffb48eff%d XP|r", q.xp) end
        if #parts > 0 then text(table.concat(parts, "   "), 1, 1, 1) end
        for _, it in ipairs(q.bonuses) do bonus(it) end
        for _, it in ipairs(q.rewards) do item(it) end
        if #q.choices > 0 then
            text("Choose one:", 0.75, 0.78, 0.84)
            for _, it in ipairs(q.choices) do item(it) end
        end
    end
    for i = nl + 1, #win.lines do win.lines[i]:Hide() end
    for i = ni + 1, #win.items do win.items[i]:Hide() end
    win.body:SetHeight(math.max(y + 8, 10))
    win.scroll:SetVerticalScroll(0)
end

-- Show a quest. opts: { nav = tracker target {kind,label,zoneName,x,y,areaID,uiMap},
-- link = function() (put it in chat) }.
function QI.Show(qid, opts)
    if not qid then return end
    if not win then build() end
    opts = opts or {}
    current = { id = qid, nav = opts.nav, link = opts.link }
    local q = QI.Collect(qid)
    win.qTitle:SetText(q.title)
    local sub = {}
    if q.level and q.level > 0 then sub[#sub + 1] = "Level " .. q.level end
    if q.zone then sub[#sub + 1] = q.zone end
    if q.failed then sub[#sub + 1] = "|cffff6060Failed|r"
    elseif q.complete then sub[#sub + 1] = "|cff33f29eComplete: turn it in|r" end
    win.qSub:SetText(table.concat(sub, "  ·  "))
    win.arrowBtn:SetEnabled(opts.nav and opts.nav.x and opts.nav.y and true or false)
    win.linkBtn:SetEnabled(opts.link and true or false)
    local pushable = C_QuestLog and call(C_QuestLog.IsPushableQuest, qid)
    local grouped = (IsInGroup and IsInGroup()) or (IsInRaid and IsInRaid())
    win.shareBtn:SetEnabled(pushable and grouped and true or false)
    local key = questLogKey()
    win.logHint:SetText(key and ("Quest Log: press |cffffd240" .. key .. "|r") or "Quest Log: menu bar")
    win.logHint:Show()
    render(q)
    win:Show()
    placeSecure()
    return q
end

function QI.Hide() if win then win:Hide() end end
function QI.IsShown() return win and win:IsShown() or false end
function QI.Current() return current and current.id end

-- Re-read the open quest as it progresses.
local function refresh()
    if win and win:IsShown() and current then
        local q = QI.Collect(current.id)
        if not q.logIdx then win:Hide() return end   -- turned in or abandoned
        render(q)
    end
end

FP:On("QUEST_LOG_UPDATE", function()
    if win and win:IsShown() then FP:Schedule("questinfo", 0.3, refresh) end
end)
-- Secure frames can't be touched in combat: hide the button as combat starts (still allowed
-- here) and bring it back after.
FP:On("PLAYER_REGEN_DISABLED", function()
    if secureBtn then secureBtn:Hide() end
    if win and win:IsShown() then win.logHint:Show() end
end)
FP:On("PLAYER_REGEN_ENABLED", function() placeSecure() end)
