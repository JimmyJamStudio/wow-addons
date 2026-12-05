-- Forever Planner: HUD counter, popup menu, and options window
local _, FP = ...
local UI = {}
FP.UI = UI
local T = FP.Theme

local function colorFor(row)
    if row.out then return "|cffff4d4d" end
    if row.low then return "|cffffd240" end
    return "|cffffffff"
end

local function formatCount(n)
    if n >= 10000 then return string.format("%.1fk", n / 1000) end
    if n >= 1000 then return string.format("%d,%03d", math.floor(n / 1000), n % 1000) end
    return tostring(n)
end

---------------------------------------------------------------------------
-- Pick list: a compact flat popup of choices under a button or HUD bar.
-- entries = { { text, id, value, disabled, tip } or { divider = true }, ... }
---------------------------------------------------------------------------
local pick
local PICK_MAX = 24

function UI.HidePickList() if pick then pick:Hide() end end

function UI.PickList(anchor, entries, onPick)
    if not pick then
        pick = CreateFrame("Frame", "ForeverPlannerPickList", UIParent)
        pick:SetFrameStrata("FULLSCREEN_DIALOG")
        pick:SetClampedToScreen(true)
        T.Backdrop(pick, T.C.POPUP_BG, T.C.BORDER_MED, T.C.ACCENT)
        pick.buttons = {}
        pick.dividers = {}
        tinsert(UISpecialFrames, "ForeverPlannerPickList")
    end
    if pick:IsShown() and pick.anchor == anchor then pick:Hide(); return end
    pick.anchor = anchor

    for _, b in ipairs(pick.buttons) do b:Hide() end
    for _, d in ipairs(pick.dividers) do d:Hide() end

    local n = math.min(#entries, PICK_MAX)
    local y = -6
    local maxW = 186
    local bi, di = 0, 0

    for i = 1, n do
        local e = entries[i]
        if e.divider then
            di = di + 1
            local line = pick.dividers[di]
            if not line then
                line = T.Divider(pick)
                pick.dividers[di] = line
            end
            line:ClearAllPoints()
            line:SetPoint("TOPLEFT", 10, y - 3)
            line:SetPoint("TOPRIGHT", -10, y - 3)
            line:Show()
            y = y - 8
        else
            bi = bi + 1
            local b = pick.buttons[bi]
            if not b then
                b = CreateFrame("Button", nil, pick)
                b:SetHeight(22)
                b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                b.text:SetPoint("LEFT", 10, 0)
                b.text:SetJustifyH("LEFT")
                b.text:SetWordWrap(false)
                local hl = b:CreateTexture(nil, "HIGHLIGHT")
                hl:SetAllPoints()
                hl:SetColorTexture(T.C.ROW_HOVER[1], T.C.ROW_HOVER[2], T.C.ROW_HOVER[3], 0.16)
                b:SetScript("OnLeave", function() GameTooltip:Hide() end)
                pick.buttons[bi] = b
            end
            b.text:SetWidth(0)
            b.text:SetText(e.text or "")
            local tw = b.text:GetStringWidth() + 26
            if tw > maxW then maxW = tw end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", 4, y)
            b:SetScript("OnClick", function()
                pick:Hide()
                if not e.disabled then onPick(e.value) end
            end)
            b:SetScript("OnEnter", function(self)
                if e.id then
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:SetItemByID(e.id)
                    GameTooltip:Show()
                elseif e.tip then
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:AddLine(e.tip, 1, 1, 1, true)
                    GameTooltip:Show()
                end
            end)
            b:Show()
            y = y - 22
        end
    end

    local width = math.min(math.max(maxW, 196), 310)
    for i = 1, bi do
        pick.buttons[i]:SetWidth(width - 8)
        pick.buttons[i].text:SetWidth(width - 24)
    end
    pick:SetSize(width, -y + 6)
    pick:ClearAllPoints()
    pick:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -3)
    pick:Show()
end

-- Text for an item: icon + name, greyed with its level when you're too low.
function UI.ItemText(id, name, level)
    local icon = FP.Items.Icon(id)
    local t = (icon and ("|T" .. icon .. ":14|t ") or "") .. (name or FP.Items.Name(id))
    if level and level > 0 then
        if level > UnitLevel("player") then
            t = "|cff808080" .. t .. " (level " .. level .. ")|r"
        else
            t = t .. " |cff8a909e" .. level .. "|r"
        end
    end
    return t
end

-- The "Buy" choice for a category: auto (best for your level) or one item.
function UI.BuyEntries(choices)
    local entries = { { text = "|cff33f29eBest for my level (auto)|r", value = false,
                        tip = "Buys the highest-level item the vendor sells that you can use." } }
    for _, ch in ipairs(choices) do
        entries[#entries + 1] = { text = UI.ItemText(ch.id, ch.name, ch.level), id = ch.id, value = ch.id }
    end
    if #choices == 0 then
        entries[#entries + 1] = { text = "|cff808080Visit a vendor to see more choices.|r", disabled = true }
    end
    return entries
end

function UI.SeenChoices(cat)
    local out = {}
    local wanted = FP.Items.WantedAmmo()
    for id, s in pairs((FP.db.seen or {})[cat] or {}) do
        local cats, c = FP.Items.CategoriesOf(id, wanted)
        if cats[cat] or not c then
            out[#out + 1] = { id = id, name = s.n, level = s.l or 0 }
        end
    end
    table.sort(out, function(a, b)
        if a.level ~= b.level then return a.level > b.level end
        return (a.name or "") < (b.name or "")
    end)
    return out
end

function UI.PreferText(cat, cfg)
    local id = cfg and cfg.prefer
    if not id then return "|cff33f29eBest for level|r" end
    local s = FP.db.seen and FP.db.seen[cat]
    return UI.ItemText(id, s and s[id] and s[id].n)
end

---------------------------------------------------------------------------
-- Menu: every window and HUD toggle, grouped cleanly
---------------------------------------------------------------------------
local function dot(on) return on and "|cff33f29e•|r " or "|cff586070•|r " end

function UI.ShowMenu(anchor)
    local db = FP.db
    local trackerShown = not (db.tracker and db.tracker.hidden)
    local entries = {
        { text = "Crafting planner",    value = function() FP.CraftUI.Toggle() end },
        { text = "Craft goals",         value = function() FP.CraftUI.ShowGoals() end },
        { text = "Craftsman's Writs",   value = function() FP.CraftUI.ShowWrits() end },
        { text = "Merchant's Favor",    value = function() FP.CraftUI.ShowFavor() end },
        { text = "Attunements",         value = function() FP.Attune.Toggle() end },
        { text = "Class macros",        value = function() FP.Macros.Toggle() end },
        { text = "Visual & QoL tweaks", value = function() if FP.Tweaks then FP.Tweaks.Toggle() end end },
        { text = "Options",             value = function() UI.ToggleOptions() end },
        { divider = true },
        { text = dot(trackerShown) .. "Goal tracker",
          value = function() FP.Goals.ToggleTracker() end },
        { text = dot(db.counter.shown) .. "Restock counter",
          value = function() db.counter.shown = not db.counter.shown; FP:Refresh() end },
        { text = dot(db.minimap.shown) .. "Minimap button",
          value = function() UI.SetMinimapShown(not db.minimap.shown) end },
    }
    UI.PickList(anchor, entries, function(fn) fn() end)
end

-- Click opens the menu; a drag only moves the frame.
function UI.MenuOnClick(frame)
    frame:HookScript("OnDragStart", function(self) self.dragging = true end)
    frame:HookScript("OnMouseUp", function(self, button)
        if self.dragging then self.dragging = nil; return end
        if button == "LeftButton" or button == "RightButton" then UI.ShowMenu(self) end
    end)
end

-- Optional minimap button (off by default).
local mini
local function placeMinimap()
    local a = math.rad(FP.db.minimap.angle or 200)
    local r = (Minimap:GetWidth() / 2) + 5
    mini:ClearAllPoints()
    mini:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

local function buildMinimap()
    mini = CreateFrame("Button", "ForeverPlannerMinimapButton", Minimap)
    mini:SetSize(31, 31)
    mini:SetFrameStrata("MEDIUM")
    mini:SetFrameLevel(8)
    mini:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    mini:RegisterForDrag("LeftButton")
    mini:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local icon = mini:CreateTexture(nil, "BACKGROUND")
    icon:SetSize(20, 20)
    icon:SetPoint("TOPLEFT", 7, -5)
    icon:SetTexture("Interface\\Icons\\INV_Misc_Note_01")
    local border = mini:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    mini:SetScript("OnClick", function(self) UI.ShowMenu(self) end)
    mini:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local s = Minimap:GetEffectiveScale()
            FP.db.minimap.angle = math.deg(math.atan2(cy / s - my, cx / s - mx))
            placeMinimap()
        end)
    end)
    mini:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    mini:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Forever Planner")
        GameTooltip:AddLine("Click: menu.  Drag: move.", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    mini:SetScript("OnLeave", function() GameTooltip:Hide() end)
    placeMinimap()
end

function UI.SetMinimapShown(shown)
    FP.db.minimap.shown = shown
    if shown and not mini then buildMinimap() end
    if mini then mini:SetShown(shown) end
end

function ForeverPlanner_OnAddonCompartmentClick()
    UI.ShowMenu(_G.AddonCompartmentFrame or UIParent)
end

FP:On("PLAYER_LOGIN", function()
    if FP.db.minimap.shown then UI.SetMinimapShown(true) end
    local ldb = LibStub and LibStub("LibDataBroker-1.1", true)
    if ldb then
        ldb:NewDataObject("ForeverPlanner", {
            type = "launcher", label = "Forever Planner", icon = "Interface\\Icons\\INV_Misc_Note_01",
            OnClick = function(self) UI.ShowMenu(self) end,
            OnTooltipShow = function(tt) tt:AddLine("Forever Planner"); tt:AddLine("Click: menu.", 0.6, 0.6, 0.6) end,
        })
    end
end)

---------------------------------------------------------------------------
-- Counter: sleek HUD bar with muted labels and crisp counts
---------------------------------------------------------------------------
local counter

function UI.PlaceCounter()
    if not counter then return end
    counter:ClearAllPoints()
    local p = FP.db.counter.point
    if p then
        counter:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    else
        counter:SetPoint("TOP", UIParent, "TOP", 0, -120)
    end
end

local function counterTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("Forever Planner: restock", 0.2, 0.95, 0.62)
    local bankAt = FP.db.bank and FP.db.bank.at
    for _, row in ipairs(FP.Restock.Rows()) do
        local right = string.format("%d / %d", row.count, row.target)
        if row.bank > 0 then right = right .. string.format("  |cff8a909e+%d bank|r", row.bank) end
        local r, g, b = 1, 1, 1
        if row.out then r, g, b = 1, 0.3, 0.3 elseif row.low then r, g, b = 1, 0.82, 0.25 end
        GameTooltip:AddDoubleLine(row.label, right, 0.9, 0.92, 0.95, r, g, b)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Shows what you carry / restock target. Yellow = below \"keep at least\".", 0.6, 0.64, 0.7, true)
    for _, note in ipairs(FP.Restock.LevelNotes()) do
        GameTooltip:AddLine(note, 1, 0.82, 0.2, true)
    end
    local petfood = FP.db.cats.petfood
    if petfood and petfood.enabled and (FP.Restock.counts.petfood or 0) > 0 then
        GameTooltip:AddLine("Pet food includes anything your pet can eat, so it overlaps with your own food.", 0.6, 0.64, 0.7, true)
    end
    if bankAt then
        GameTooltip:AddLine("Bank as of " .. date("%b %d %H:%M", bankAt), 0.6, 0.64, 0.7)
    else
        GameTooltip:AddLine("Visit a banker once to include your bank.", 0.6, 0.64, 0.7)
    end
    GameTooltip:AddLine("Click: menu.  Drag: move (/fp lock).", 0.55, 0.6, 0.68)
    GameTooltip:Show()
end

local function buildCounter()
    counter = CreateFrame("Frame", "ForeverPlannerCounter", UIParent)
    counter:SetSize(120, 22)
    counter:SetFrameStrata("MEDIUM")
    counter:SetClampedToScreen(true)
    counter:SetMovable(true)
    counter:EnableMouse(true)
    counter:RegisterForDrag("LeftButton")
    T.Backdrop(counter, T.C.HUD_BG, T.C.BORDER_MED)
    local accent = counter:CreateTexture(nil, "ARTWORK")
    accent:SetPoint("TOPLEFT", 1, -1)
    accent:SetPoint("BOTTOMLEFT", 1, 1)
    accent:SetWidth(2)
    accent:SetColorTexture(T.C.ACCENT[1], T.C.ACCENT[2], T.C.ACCENT[3], 0.85)
    counter.text = counter:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    counter.text:SetPoint("CENTER", 2, 0)
    counter:SetScript("OnDragStart", function(self)
        if not FP.db.counter.locked then self:StartMoving() end
    end)
    counter:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        FP.db.counter.point = { p, rp, x, y }
    end)
    UI.MenuOnClick(counter)
    counter:SetScript("OnEnter", counterTooltip)
    counter:SetScript("OnLeave", function() GameTooltip:Hide() end)
    UI.PlaceCounter()
end

local function updateCounter()
    local rows = FP.Restock.Rows()
    if not FP.db.counter.shown or #rows == 0 then
        if counter then counter:Hide() end
        return
    end
    if not counter then buildCounter() end
    local parts = {}
    for _, row in ipairs(rows) do
        local labelColor = (row.out or row.low) and colorFor(row) or "|cff9aa3b2"
        parts[#parts + 1] = string.format("%s%s|r %s%s|r", labelColor, row.short, colorFor(row), formatCount(row.count))
    end
    counter.text:SetText(table.concat(parts, "  |cff4a5262·|r  "))
    counter:SetSize(counter.text:GetStringWidth() + 22, counter.text:GetStringHeight() + 10)
    counter:Show()
end

---------------------------------------------------------------------------
-- Options window (/fp)
---------------------------------------------------------------------------
local options
local catRows = {}

local function numberBox(parent, width, onSet)
    local box = T.Input(parent, width, 20, { numeric = true, maxLetters = 5, align = "CENTER", small = true })
    local function commit(self)
        local n = tonumber(self:GetText())
        if n then onSet(n) end
        self:ClearFocus()
        FP:Refresh()
    end
    box:SetScript("OnEnterPressed", commit)
    box:SetScript("OnEditFocusLost", commit)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus(); FP:Refresh() end)
    return box
end

local function catRow(i)
    local r = catRows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, options)
    r:SetSize(616, 24)
    r:SetPoint("TOPLEFT", 16, -66 - (i - 1) * 26)
    if i % 2 == 0 then
        local bg = r:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(1, 1, 1, 0.025)
    end
    r.check = T.Checkbox(r, "", nil, nil)
    r.check:SetPoint("LEFT", 4, 0)
    r.label = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.label:SetPoint("LEFT", r.check, "RIGHT", 8, 0)
    r.label:SetWidth(174)
    r.label:SetJustifyH("LEFT")
    r.label:SetTextColor(0.92, 0.94, 0.97)
    r.min = numberBox(r, 54, function(n) r.cfg.min = n; if (r.cfg.target or 0) < n then r.cfg.target = n end end)
    r.min:SetPoint("LEFT", 214, 0)
    r.target = numberBox(r, 54, function(n)
        if r.autoTarget and n == r.shownTarget then return end
        r.cfg.target = math.max(n, r.cfg.min or 0)
        if r.key == "ammo" then r.cfg.fillQuiver = false end
    end)
    r.target:SetPoint("LEFT", 286, 0)
    r.have = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.have:SetPoint("LEFT", 356, 0)
    r.have:SetWidth(72)
    r.have:SetJustifyH("LEFT")
    r.buy = T.Button(r, 178, 20, "", { small = true, align = "LEFT" })
    r.buy:SetPoint("LEFT", 432, 0)
    r.buy:SetScript("OnClick", function(self)
        UI.PickList(self, UI.BuyEntries(UI.SeenChoices(r.key)), function(value)
            r.cfg.prefer = value or nil
            FP:Refresh()
        end)
    end)
    r.buy:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("What to buy at vendors")
        GameTooltip:AddLine("Best for level picks the highest-level item the vendor sells that you can use. Pick an item to always buy that one; if a vendor doesn't sell it, the best for your level is offered instead.", 1, 1, 1, true)
        if r.cfg.prefer then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Your pick: " .. FP.Items.Name(r.cfg.prefer), 0.2, 0.95, 0.62)
        end
        GameTooltip:Show()
    end)
    r.buy:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.check:SetScript("OnClick", function(self)
        r.cfg.enabled = self:GetChecked() and true or false
        self:SetChecked(r.cfg.enabled)
        FP:Refresh()
    end)
    catRows[i] = r
    return r
end

local function makeSectionHeader(parent, text)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(616, 18)
    local div = T.Divider(f)
    div:SetPoint("TOPLEFT"); div:SetPoint("TOPRIGHT")
    local fs = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("TOPLEFT", 2, -5)
    fs:SetText("|cff33f29e" .. text .. "|r")
    return f
end

local function buildOptions()
    options = T.Window("ForeverPlannerOptions", 648, 200, "Forever Planner: options")
    options:SetScript("OnHide", UI.HidePickList)

    local macros = T.Button(options.header, 72, 22, "Macros", { small = true })
    macros:SetPoint("RIGHT", options.close, "LEFT", -8, 0)
    macros:SetScript("OnClick", function() FP.Macros.Toggle() end)

    local tweaks = T.Button(options.header, 72, 22, "Tweaks", { small = true })
    tweaks:SetPoint("RIGHT", macros, "LEFT", -6, 0)
    tweaks:SetScript("OnClick", function() if FP.Tweaks then FP.Tweaks.Toggle() end end)

    local crafting = T.Button(options.header, 76, 22, "Crafting", { small = true, primary = true })
    crafting:SetPoint("RIGHT", tweaks, "LEFT", -6, 0)
    crafting:SetScript("OnClick", function() FP.CraftUI.Toggle() end)

    local function colHeader(text, x)
        local h = options:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        h:SetPoint("TOPLEFT", x, -48)
        h:SetText(text)
    end
    colHeader("CATEGORY", 20)
    colHeader("KEEP MIN", 232)
    colHeader("RESTOCK TO", 298)
    colHeader("IN BAGS", 372)
    colHeader("BUY AT VENDORS", 448)

    local db = FP.db
    local function makeGroup(list)
        local out = {}
        for i, t in ipairs(list) do
            out[i] = T.Checkbox(options, t[1], t[2], t[3], { small = true })
        end
        return out
    end

    options.secRestock = makeSectionHeader(options, "RESTOCK & ALERTS")
    options.gRestock = makeGroup({
        { "Show the counter",                 function() return db.counter.shown end,    function(v) db.counter.shown = v end },
        { "Lock the counter",                 function() return db.counter.locked end,   function(v) db.counter.locked = v end },
        { "Remind me in cities and inns",     function() return db.triggers.city end,    function(v) db.triggers.city = v end },
        { "Restock panel at vendors",         function() return db.triggers.vendor end,  function(v) db.triggers.vendor = v end },
        { "Point out stock in my bank",       function() return db.triggers.bank end,    function(v) db.triggers.bank = v end },
        { "Warn when leaving town short",     function() return db.triggers.leaving end, function(v) db.triggers.leaving = v end },
        { "Warn when running low",            function() return db.triggers.low end,     function(v) db.triggers.low = v end },
        { "Warn when my pet gets unhappy",    function() return db.triggers.pet end,     function(v) db.triggers.pet = v end },
        { "Big on-screen alerts",             function() return db.screenAlert end,      function(v) db.screenAlert = v end },
        { "Sound on warnings",                function() return db.sound end,            function(v) db.sound = v end },
    })

    options.secKeep = makeSectionHeader(options, "DON'T-SELL GUARD")
    options.gKeep = makeGroup({
        { "Mark quest & writ items: don't sell", function() return db.keep.on end,     function(v) db.keep.on = v; FP.Keep.Changed() end },
        { "...and craft-goal materials",         function() return db.keep.goals end,  function(v) db.keep.goals = v; FP.Keep.Changed() end },
        { "...with a mark in my bags",           function() return db.keep.bags end,   function(v) db.keep.bags = v; FP.Keep.Changed() end },
        { "Warn & offer buyback if sold",        function() return db.keep.warn end,   function(v) db.keep.warn = v end },
    })

    options.secMarks = makeSectionHeader(options, "QUEST MOB MARKS & LOOT REMINDERS")
    options.gMarks = makeGroup({
        { "Mark quest-kill enemies",             function() return db.questMarks.on end,       function(v) db.questMarks.on = v; FP.QuestMarks.Changed() end },
        { "...with raid icons (open world)",     function() return db.questMarks.raidIcon end, function(v) db.questMarks.raidIcon = v; FP.QuestMarks.Changed() end },
        { "...and on-screen alerts",             function() return db.questMarks.alert end,    function(v) db.questMarks.alert = v end },
        { "...also quest-item drops & pickups",  function() return db.questMarks.drops end,    function(v) db.questMarks.drops = v; FP.QuestMarks.Changed() end },
        { "Boss & dungeon loot reminders",       function() return db.questMarks.lootReminder ~= false end, function(v) db.questMarks.lootReminder = v; if not v then FP.QuestMarks.ClearLootReminders() end; FP.QuestMarks.Changed() end },
        { "Ding when marking a new mob",         function() return db.questMarks.markSound ~= false end, function(v) db.questMarks.markSound = v end },
    })

    -- "Top up at vendors below [80]% of Restock to"
    local topUp = CreateFrame("Frame", nil, options)
    topUp:SetSize(616, 22)
    topUp.before = topUp:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    topUp.before:SetPoint("LEFT", 2, 0)
    topUp.before:SetText("At vendors, offer a top-up below")
    topUp.box = numberBox(topUp, 38, function(n) db.topUp = math.max(1, math.min(n, 100)) end)
    topUp.box:SetMaxLetters(3)
    topUp.box:SetPoint("LEFT", topUp.before, "RIGHT", 8, 0)
    topUp.after = topUp:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    topUp.after:SetPoint("LEFT", topUp.box, "RIGHT", 6, 0)
    topUp.after:SetText("% of \"Restock to\"  |cff8a909e(warnings still wait for \"Keep min\")|r")
    options.topUp = topUp

    -- "Quest icon: [Cycle]  [x] Max range  Ding CD: [15]s"
    local qIcon = CreateFrame("Frame", nil, options)
    qIcon:SetSize(616, 24)
    qIcon.label = qIcon:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    qIcon.label:SetPoint("LEFT", 2, 0)
    qIcon.label:SetText("Quest icon:")
    qIcon.btn = T.Button(qIcon, 174, 22, "", { small = true, align = "LEFT" })
    qIcon.btn:SetPoint("LEFT", qIcon.label, "RIGHT", 8, 0)
    qIcon.btn:SetScript("OnClick", function(self)
        UI.PickList(self, FP.QuestMarks.IconChoices(), function(value)
            db.questMarks.icon = value
            FP:Refresh()
        end)
    end)
    qIcon.btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Quest mob raid icon")
        GameTooltip:AddLine("Cycle marks several quest mobs at once (Skull, Cross, Star...) closest-first without stealing icons. Turn on enemy nameplates (V) to spot mobs automatically.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    qIcon.btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    qIcon.maxRange = T.Checkbox(qIcon, "Max nameplate range",
        function() return db.questMarks.maxRange ~= false end,
        function(v)
            db.questMarks.maxRange = v
            if v and FP.QuestMarks then FP.QuestMarks.ApplyMaxRange(true) end
        end, { small = true })
    qIcon.maxRange:SetPoint("LEFT", qIcon.btn, "RIGHT", 14, 0)
    qIcon.maxRange:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Max nameplate range")
        GameTooltip:AddLine("Raises WoW's nameplateMaxDistance CVar (out of combat) so quest mobs get marked from as far away as Forever allows. See Tweaks for more console commands.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    qIcon.maxRange:SetScript("OnLeave", function() GameTooltip:Hide() end)
    qIcon.cdLabel = qIcon:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    qIcon.cdLabel:SetPoint("LEFT", qIcon.maxRange.label, "RIGHT", 18, 0)
    qIcon.cdLabel:SetText("Ding CD:")
    qIcon.cdBox = numberBox(qIcon, 38, function(n)
        db.questMarks.markSoundCooldown = math.max(0, math.min(n, 300))
    end)
    qIcon.cdBox:SetMaxLetters(3)
    qIcon.cdBox:SetPoint("LEFT", qIcon.cdLabel, "RIGHT", 6, 0)
    qIcon.cdUnit = qIcon:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    qIcon.cdUnit:SetPoint("LEFT", qIcon.cdBox, "RIGHT", 4, 0)
    qIcon.cdUnit:SetText("s")
    options.questIcon = qIcon

    options.hint = options:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    options.hint:SetJustifyH("LEFT")
    options.hint:SetWidth(616)
    options.hint:SetText("Track any other item: /fp track [shift-click item] 10 20   ·   Untrack: /fp untrack [item]")
end

local function placeGrid(cbs, y)
    for i, cb in ipairs(cbs) do
        local col, line = (i - 1) % 2, math.floor((i - 1) / 2)
        cb:ClearAllPoints()
        cb:SetPoint("TOPLEFT", 18 + col * 310, y - line * 22)
        cb.refresh()
    end
    return y - math.ceil(#cbs / 2) * 22
end

local function updateOptions()
    if not (options and options:IsShown()) then return end
    local rows = FP.Restock.Rows(true)
    for i, row in ipairs(rows) do
        local r = catRow(i)
        r.cfg, r.key, r.autoTarget, r.shownTarget = row.cfg, row.key, row.autoTarget, row.target
        r.check:SetChecked(row.cfg.enabled)
        r.label:SetText(row.label)
        if not r.min:HasFocus() then r.min:SetText(tostring(row.min)) end
        if not r.target:HasFocus() then r.target:SetText(tostring(row.target)) end
        local bank = row.bank > 0 and string.format(" |cff8a909e+%d|r", row.bank) or ""
        r.have:SetText(colorFor(row) .. formatCount(row.count) .. "|r" .. bank)
        if FP.Items.PICKABLE[row.key] then
            r.buy:SetText(UI.PreferText(row.key, row.cfg))
            r.buy:Show()
        else
            r.buy:Hide()
        end
        r:Show()
    end
    for i = #rows + 1, #catRows do catRows[i]:Hide() end

    local y = -66 - #rows * 26 - 6
    options.hint:ClearAllPoints()
    options.hint:SetPoint("TOPLEFT", 16, y)
    y = y - 22

    options.secRestock:ClearAllPoints()
    options.secRestock:SetPoint("TOPLEFT", 16, y)
    y = y - 24
    options.topUp:ClearAllPoints()
    options.topUp:SetPoint("TOPLEFT", 16, y)
    if not options.topUp.box:HasFocus() then options.topUp.box:SetText(tostring(FP.db.topUp or 80)) end
    y = y - 26
    y = placeGrid(options.gRestock, y) - 8

    options.secKeep:ClearAllPoints()
    options.secKeep:SetPoint("TOPLEFT", 16, y)
    y = y - 24
    y = placeGrid(options.gKeep, y) - 8

    options.secMarks:ClearAllPoints()
    options.secMarks:SetPoint("TOPLEFT", 16, y)
    y = y - 24
    y = placeGrid(options.gMarks, y) - 4

    options.questIcon:ClearAllPoints()
    options.questIcon:SetPoint("TOPLEFT", 16, y)
    if FP.QuestMarks then
        options.questIcon.btn:SetText(FP.QuestMarks.IconLabel(FP.db.questMarks.icon))
    end
    if options.questIcon.maxRange then options.questIcon.maxRange.refresh() end
    if options.questIcon.cdBox and not options.questIcon.cdBox:HasFocus() then
        options.questIcon.cdBox:SetText(tostring(FP.db.questMarks.markSoundCooldown or 15))
    end

    options:SetHeight(-(y - 26) + 14)
end

function UI.ToggleOptions()
    if not options then buildOptions() end
    if options:IsShown() then
        options:Hide()
    else
        options:Show()
        FP:Refresh()
    end
end

function UI.Update()
    updateCounter()
    updateOptions()
end
