-- Forever Planner: on-screen counter and the options window
local _, FP = ...
local UI = {}
FP.UI = UI

local function colorFor(row)
    if row.out then return "|cffff4040" end
    if row.low then return "|cffffd200" end
    return "|cffffffff"
end

local function formatCount(n)
    if n >= 10000 then return string.format("%.1fk", n / 1000) end
    if n >= 1000 then return string.format("%d,%03d", math.floor(n / 1000), n % 1000) end
    return tostring(n)
end

---------------------------------------------------------------------------
-- Counter: "Food 12 · Drink 4 · Pet 18 · Arrows 1,767"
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
    GameTooltip:AddLine("Forever Planner: restock")
    local bankAt = FP.db.bank and FP.db.bank.at
    for _, row in ipairs(FP.Restock.Rows()) do
        local right = string.format("%d / %d", row.count, row.target)
        if row.bank > 0 then right = right .. string.format("  |cff9d9d9d+%d bank|r", row.bank) end
        local r, g, b = 1, 1, 1
        if row.out then r, g, b = 1, 0.25, 0.25 elseif row.low then r, g, b = 1, 0.82, 0 end
        GameTooltip:AddDoubleLine(row.label, right, 1, 1, 1, r, g, b)
    end
    GameTooltip:AddLine("Shows what you carry / your restock target. Yellow means below \"keep at least\".", 0.6, 0.6, 0.6, true)
    for _, note in ipairs(FP.Restock.LevelNotes()) do
        GameTooltip:AddLine(note, 1, 0.82, 0, true)
    end
    local petfood = FP.db.cats.petfood
    if petfood and petfood.enabled and (FP.Restock.counts.petfood or 0) > 0 then
        GameTooltip:AddLine("Pet food includes anything your pet can eat, so it overlaps with your own food.", 0.6, 0.6, 0.6, true)
    end
    if bankAt then
        GameTooltip:AddLine("Bank as of " .. date("%b %d %H:%M", bankAt), 0.6, 0.6, 0.6)
    else
        GameTooltip:AddLine("Visit a banker once to include your bank.", 0.6, 0.6, 0.6)
    end
    GameTooltip:AddLine("Right-click: options.  Drag: move (/fp lock).", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

local function buildCounter()
    counter = CreateFrame("Frame", "ForeverPlannerCounter", UIParent)
    counter:SetSize(120, 20)
    counter:SetFrameStrata("MEDIUM")
    counter:SetClampedToScreen(true)
    counter:SetMovable(true)
    counter:EnableMouse(true)
    counter:RegisterForDrag("LeftButton")
    local bg = counter:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.55)
    counter.text = counter:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    counter.text:SetPoint("CENTER")
    counter:SetScript("OnDragStart", function(self)
        if not FP.db.counter.locked then self:StartMoving() end
    end)
    counter:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        FP.db.counter.point = { p, rp, x, y }
    end)
    counter:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then UI.ToggleOptions() end
    end)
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
        parts[#parts + 1] = string.format("%s%s %s|r", colorFor(row), row.short, formatCount(row.count))
    end
    counter.text:SetText(table.concat(parts, "  ·  "))
    counter:SetSize(counter.text:GetStringWidth() + 16, counter.text:GetStringHeight() + 10)
    counter:Show()
end

---------------------------------------------------------------------------
-- Options window
---------------------------------------------------------------------------
local options
local catRows = {}

local function numberBox(parent, width, onSet)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(width, 20)
    box:SetAutoFocus(false)
    box:SetNumeric(true)
    box:SetMaxLetters(5)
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

local function checkbox(parent, label, get, set)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb.label = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    cb.label:SetPoint("LEFT", cb, "RIGHT", 2, 0)
    cb.label:SetText(label)
    cb:SetScript("OnClick", function(self)
        set(self:GetChecked() and true or false)
        FP:Refresh()
    end)
    cb.refresh = function() cb:SetChecked(get()) end
    return cb
end

-- Rows are keyed by category; tracked items get rows created on demand.
local function catRow(i)
    local r = catRows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, options)
    r:SetSize(420, 24)
    r:SetPoint("TOPLEFT", 16, -62 - (i - 1) * 26)
    r.check = CreateFrame("CheckButton", nil, r, "UICheckButtonTemplate")
    r.check:SetSize(24, 24)
    r.check:SetPoint("LEFT")
    r.label = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.label:SetPoint("LEFT", r.check, "RIGHT", 2, 0)
    r.label:SetWidth(170)
    r.label:SetJustifyH("LEFT")
    r.min = numberBox(r, 50, function(n) r.cfg.min = n; if (r.cfg.target or 0) < n then r.cfg.target = n end end)
    r.min:SetPoint("LEFT", 210, 0)
    r.target = numberBox(r, 50, function(n)
        if r.autoTarget and n == r.shownTarget then return end   -- unchanged: keep filling the quiver
        r.cfg.target = math.max(n, r.cfg.min or 0)
        if r.key == "ammo" then r.cfg.fillQuiver = false end
    end)
    r.target:SetPoint("LEFT", 280, 0)
    r.have = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.have:SetPoint("LEFT", 345, 0)
    r.have:SetWidth(70)
    r.have:SetJustifyH("LEFT")
    r.check:SetScript("OnClick", function(self)
        r.cfg.enabled = self:GetChecked() and true or false
        FP:Refresh()
    end)
    catRows[i] = r
    return r
end

local function buildOptions()
    options = CreateFrame("Frame", "ForeverPlannerOptions", UIParent)
    options:SetSize(452, 200)
    options:SetPoint("CENTER")
    options:SetFrameStrata("DIALOG")
    options:SetMovable(true)
    options:EnableMouse(true)
    options:RegisterForDrag("LeftButton")
    options:SetScript("OnDragStart", options.StartMoving)
    options:SetScript("OnDragStop", options.StopMovingOrSizing)
    options:SetClampedToScreen(true)
    tinsert(UISpecialFrames, "ForeverPlannerOptions")

    local bg = options:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.05, 0.05, 0.08, 0.95)
    local edge = options:CreateTexture(nil, "BORDER")
    edge:SetPoint("TOPLEFT"); edge:SetPoint("TOPRIGHT"); edge:SetHeight(2)
    edge:SetColorTexture(0.2, 1, 0.6, 0.8)

    local title = options:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -12)
    title:SetText("Forever Planner: restock")

    local close = CreateFrame("Button", nil, options, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)

    local macros = CreateFrame("Button", nil, options, "UIPanelButtonTemplate")
    macros:SetSize(80, 22)
    macros:SetPoint("RIGHT", close, "LEFT", -4, 0)
    macros:SetText("Macros")
    macros:SetScript("OnClick", function() FP.Macros.Toggle() end)

    local function header(text, x)
        local h = options:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        h:SetPoint("TOPLEFT", x, -42)
        h:SetText(text)
    end
    header("Track", 16)
    header("Keep at least", 220)
    header("Restock to", 292)
    header("In bags", 361)

    options.toggles = {}
    local db = FP.db
    local list = {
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
    }
    for i, t in ipairs(list) do
        local cb = checkbox(options, t[1], t[2], t[3])
        options.toggles[i] = cb
    end

    options.hint = options:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    options.hint:SetJustifyH("LEFT")
    options.hint:SetWidth(420)
    options.hint:SetText("Track any other item (class reagents, a favourite food): /fp track [shift-click item] 10 20.  Untrack: /fp untrack [item].")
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
        local bank = row.bank > 0 and string.format(" |cff9d9d9d+%d|r", row.bank) or ""
        r.have:SetText(colorFor(row) .. formatCount(row.count) .. "|r" .. bank)
        r:Show()
    end
    for i = #rows + 1, #catRows do catRows[i]:Hide() end

    local y = -62 - #rows * 26 - 10
    options.hint:ClearAllPoints()
    options.hint:SetPoint("TOPLEFT", 16, y)
    y = y - 34
    for i, cb in ipairs(options.toggles) do
        local col, line = (i - 1) % 2, math.floor((i - 1) / 2)
        cb:ClearAllPoints()
        cb:SetPoint("TOPLEFT", 16 + col * 215, y - line * 26)
        cb.refresh()
    end
    local lines = math.ceil(#options.toggles / 2)
    options:SetHeight(-(y - lines * 26) + 14)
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
