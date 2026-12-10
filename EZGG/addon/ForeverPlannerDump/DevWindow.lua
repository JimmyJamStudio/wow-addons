-- Forever Planner dev window (/fpdev). Local dev tool: never shipped.
-- "Capture all" opens each crafting profession in turn, snapshots it, closes
-- it, then reloads so the SavedVariables file is written. After the reload the
-- window reopens with a summary. On the PC, tools/dev-sync.ps1 (or -Watch)
-- turns the new dump into RecipeFixes.lua.
local _, ns = ...

local GATHERING = { [182] = true, [393] = true, [356] = true }   -- Herbalism, Skinning, Fishing
local POLL, TIMEOUT = 0.5, 12

local win, rows, captureBtn, reloadCheck, footer = nil, {}, nil, nil, nil
local running = false

local function dev()
    ForeverPlannerDumpDB = ForeverPlannerDumpDB or {}
    ForeverPlannerDumpDB.dev = ForeverPlannerDumpDB.dev or { reload = true }
    return ForeverPlannerDumpDB.dev
end

local function ago(ts)
    if not ts then return "|cffff6060not captured|r" end
    local s = time() - ts
    if s < 120 then return "|cff33ff99" .. s .. "s ago|r" end
    if s < 7200 then return math.floor(s / 60) .. "m ago" end
    if s < 172800 then return math.floor(s / 3600) .. "h ago" end
    return "|cffffd200" .. math.floor(s / 86400) .. " days ago|r"
end

-- Crafting professions this character has: { name, skillLine, skill }
local function professions()
    local out = {}
    if not (GetProfessions and GetProfessionInfo) then return out end
    for _, idx in ipairs({ GetProfessions() }) do
        if idx then
            local name, _, skill, _, _, _, skillLine = GetProfessionInfo(idx)
            if skillLine and not GATHERING[skillLine] then
                out[#out + 1] = { name = name, skillLine = skillLine, skill = skill }
            end
        end
    end
    return out
end

local function capturedAt(name)
    local c = ns.charDB()
    local t = c.tradeskills and c.tradeskills[name]
    return t and t.scannedAt, t and #t.recipes or 0
end

local status = {}
local function refresh()
    if not (win and win:IsShown()) then return end
    local list = professions()
    for i, p in ipairs(list) do
        local r = rows[i]
        if not r then
            r = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            r:SetJustifyH("LEFT")
            r:SetWidth(330)
            rows[i] = r
        end
        r:SetPoint("TOPLEFT", 16, -44 - (i - 1) * 18)
        local at, n = capturedAt(p.name)
        r:SetText(string.format("%s %d   %s%s%s", p.name, p.skill or 0, ago(at),
            n > 0 and ("  |cff9d9d9d" .. n .. " recipes|r") or "",
            status[p.skillLine] and ("  " .. status[p.skillLine]) or ""))
        r:Show()
    end
    for i = #list + 1, #rows do rows[i]:Hide() end
    local y = -44 - #list * 18 - 10
    captureBtn:ClearAllPoints()
    captureBtn:SetPoint("TOPLEFT", 14, y)
    captureBtn:SetEnabled(not running and #list > 0)
    reloadCheck:ClearAllPoints()
    reloadCheck:SetPoint("LEFT", captureBtn, "RIGHT", 10, 0)
    reloadCheck:SetChecked(dev().reload)
    footer:ClearAllPoints()
    footer:SetPoint("TOPLEFT", 16, y - 34)
    local last = dev().lastCapture
    footer:SetText((last and ("Last capture saved " .. ago(last) .. ". ") or "") ..
        "On the PC: |cffffffffpwsh ForeverPlanner/tools/dev-sync.ps1|r\n(add -Watch to update automatically after every reload).")
    win:SetHeight(-(y - 34) + 46)
end

---------------------------------------------------------------------------
-- Capture: open, wait for the recipe list, snapshot, close, next.
---------------------------------------------------------------------------
local function closeProfession()
    local T = C_TradeSkillUI
    if T and T.CloseTradeSkill then pcall(T.CloseTradeSkill) end
    for _, f in ipairs({ "ProfessionsFrame", "TradeSkillFrame" }) do
        if _G[f] and _G[f]:IsShown() then pcall(HideUIPanel, _G[f]) end
    end
end

local function openedID()
    local T = C_TradeSkillUI
    local ok, base = pcall(T.GetBaseProfessionInfo)
    return ok and base and base.professionID
end

local queue = {}
local function finish()
    running = false
    closeProfession()
    local d = dev()
    d.lastCapture = time()
    d.reopen = true
    refresh()
    if d.reload then
        print("|cff66ccffForever Planner dev|r: captured. Reloading to save...")
        C_Timer.After(1, ReloadUI)
    else
        print("|cff66ccffForever Planner dev|r: captured. /reload to save it to disk.")
    end
end

local step
step = function()
    local p = table.remove(queue, 1)
    if not p then return finish() end
    local T = C_TradeSkillUI
    status[p.skillLine] = "|cffffd200opening...|r"
    refresh()
    closeProfession()
    local ok = T and T.OpenTradeSkill and pcall(T.OpenTradeSkill, p.skillLine)
    if not ok then
        status[p.skillLine] = "|cffffd200open it by hand now|r"
        refresh()
    end
    local waited = 0
    local function poll()
        if not running then return end
        local ids = T and T.GetAllRecipeIDs and T.GetAllRecipeIDs()
        if openedID() == p.skillLine and ids and #ids > 0 then
            C_Timer.After(1, function()   -- let the list settle
                pcall(ns.Scan.tradeskill)
                local at = capturedAt(p.name)
                status[p.skillLine] = (at and time() - at < 10) and "|cff33ff99done|r" or "|cffff6060scan failed|r"
                step()
            end)
            return
        end
        waited = waited + POLL
        if waited >= TIMEOUT then
            status[p.skillLine] = "|cffff6060didn't open: open it by hand, then capture again|r"
            step()
            return
        end
        C_Timer.After(POLL, poll)
    end
    C_Timer.After(POLL, poll)
end

local function captureAll()
    if running then return end
    if InCombatLockdown() then print("|cff66ccffForever Planner dev|r: leave combat first."); return end
    running = true
    wipe(status)
    queue = professions()
    step()
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local function build()
    win = CreateFrame("Frame", "ForeverPlannerDevWindow", UIParent)
    win:SetSize(360, 200)
    win:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 40, -160)
    win:SetFrameStrata("DIALOG")
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    win:SetClampedToScreen(true)
    tinsert(UISpecialFrames, "ForeverPlannerDevWindow")
    local bg = win:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.06, 0.05, 0.1, 0.95)
    local edge = win:CreateTexture(nil, "BORDER")
    edge:SetPoint("TOPLEFT"); edge:SetPoint("TOPRIGHT"); edge:SetHeight(2)
    edge:SetColorTexture(0.4, 0.8, 1, 0.8)
    local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 16, -12)
    title:SetText("Forever Planner: dev  |cff9d9d9d(local only)|r")
    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)

    captureBtn = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    captureBtn:SetSize(120, 24)
    captureBtn:SetText("Capture all")
    captureBtn:SetScript("OnClick", captureAll)

    reloadCheck = CreateFrame("CheckButton", nil, win, "UICheckButtonTemplate")
    reloadCheck:SetSize(24, 24)
    local label = reloadCheck:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", reloadCheck, "RIGHT", 2, 0)
    label:SetText("Reload when done (saves the file)")
    reloadCheck:SetScript("OnClick", function(self) dev().reload = self:GetChecked() and true or false end)

    footer = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    footer:SetWidth(330)
    footer:SetJustifyH("LEFT")

    local off = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    off:SetSize(130, 20)
    off:SetPoint("BOTTOMRIGHT", -12, 10)
    off:SetText("Turn dev tools off")
    off:SetScript("OnClick", function()
        local disable = (C_AddOns and C_AddOns.DisableAddOn) or DisableAddOn
        disable("ForeverPlannerDump", UnitName("player"))
        ReloadUI()
    end)
end

local function toggle()
    if not win then build() end
    win:SetShown(not win:IsShown())
    refresh()
end

SLASH_FOREVERPLANNERDEV1 = "/fpdev"
SlashCmdList.FOREVERPLANNERDEV = toggle

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function()
    local d = dev()
    if d.reopen then
        d.reopen = nil
        C_Timer.After(3, function()
            if not win then build() end
            win:Show()
            refresh()
            print("|cff66ccffForever Planner dev|r: capture saved to disk. Run tools/dev-sync.ps1 on the PC (or leave it running with -Watch).")
        end)
    end
end)
