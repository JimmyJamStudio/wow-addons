-- EZGG: notice when the game blocks one of its own actions and blames EZGG.
--
-- An add-on can "taint" Blizzard's code: after that, an ordinary click (using a bag item,
-- buying a bank tab) is refused with ADDON_ACTION_FORBIDDEN or ADDON_ACTION_BLOCKED, and the
-- game names the add-on it blames. Nothing works again until the UI reloads. Players only
-- find out if they run an error add-on, so EZGG says so itself, once per session, with a
-- Reload button. Each case is kept (no names) in EZGGAccountDB.blocked so it can be fixed.
local ADDON, FP = ...
local B = {}
FP.Blocked = B

local KEEP = 20
local told = false
local notice

-- What the player was doing, in their words.
local WHAT = {
    UseContainerItem = "using items from your bags",
    PickupContainerItem = "moving items in your bags",
    PurchaseBankTab = "buying a bank tab",
    UseAction = "using an action bar button",
    CastSpellByName = "casting a spell",
    PickupInventoryItem = "changing gear",
}

function B.Describe(fn)
    fn = tostring(fn or "")
    local short = fn:match("([%w_]+)%(%)$") or fn:match("([%w_]+)$") or fn
    return WHAT[short] or ("a game action (" .. fn .. ")")
end

-- EZGG's own frames refused in combat (an EZGG bug, not taint): a reload changes nothing.
function B.IsOwnFrame(fn)
    return tostring(fn or ""):match("^EZGG") ~= nil
end

-- The last game events EZGG saw (names, and the first argument only when it's a number,
-- such as which kind of window opened), kept so a log entry shows what led up to it.
local RECENT = 15
local recent = {}
-- Sample the inputs to BankFrame:SetTab separately from the value it writes.
-- Keep these checkpoints even if mouseover events fill the recent-event list.
local bankChecks = {}
local bankVisit, pendingBank = 0, nil
local function fieldState(t, key)
    if type(t) ~= "table" or not issecurevariable then return "?" end
    local ok, secure, by = pcall(issecurevariable, t, key)
    if not ok then return "?" end
    if secure then return "clean" end
    return by == ADDON and "EZGG" or "other"
end

local function bankCheck(stage)
    local frame = _G.BankFrame
    local tabs = frame and frame.TabIDToBankType
    bankChecks[#bankChecks + 1] = string.format("#%d %s(map=%s tab1=%s bankType=%s) page=%s", bankVisit, stage,
        fieldState(frame, "TabIDToBankType"), fieldState(tabs, 1), fieldState(_G.BankPanel, "bankType"),
        fieldState(_G.BankPanel, "currentPage"))
    if #bankChecks > 12 then table.remove(bankChecks, 1) end
end

function B.NoteEvent(event, arg1)
    if event == "BANKFRAME_OPENED" then
        bankVisit = bankVisit + 1
        pendingBank = "after-open"
    elseif event == "BANKFRAME_CLOSED" then
        pendingBank = "after-close"
    end
    if event == "GOSSIP_SHOW" or event == "BANKFRAME_OPENED" or event == "BANKFRAME_CLOSED" then
        pcall(bankCheck, event)
    end
    local entry = event
    if type(arg1) == "number" and not (issecretvalue and issecretvalue(arg1)) then entry = event .. "(" .. arg1 .. ")" end
    recent[#recent + 1] = entry
    if #recent > RECENT then table.remove(recent, 1) end
end
FP.NoteEvent = B.NoteEvent

local function log(event, fn)
    if type(EZGGAccountDB) ~= "table" then EZGGAccountDB = {} end
    local list = EZGGAccountDB.blocked or {}
    EZGGAccountDB.blocked = list
    local version = FP.VERSION or FP.version or (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version"))
    list[#list + 1] = { t = time and time() or 0, e = event, fn = tostring(fn or "?"), v = version,
        before = table.concat(recent, " "),
        bank = (#bankChecks > 0 and (event == "TAINTED" or fn == "UseContainerItem()" or fn == "PurchaseBankTab()"))
            and table.concat(bankChecks, " ") or nil }
    while #list > KEEP do table.remove(list, 1) end
end

local function buildNotice()
    local T = FP.Theme
    local f = CreateFrame("Frame", "EZGGBlockedNotice", UIParent)
    f:SetSize(420, 112)
    f:SetPoint("TOP", 0, -140)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    if T and T.Backdrop then T.Backdrop(f, T.C.POPUP_BG, T.C.ACCENT_BORDER) end
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.title:SetPoint("TOPLEFT", 14, -12)
    f.title:SetText("EZGG got in the way of the game")
    f.body = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.body:SetPoint("TOPLEFT", 14, -32)
    f.body:SetPoint("RIGHT", -14, 0)
    f.body:SetJustifyH("LEFT")
    local function button(text, primary)
        if T and T.Button then return T.Button(f, 110, 24, text, { primary = primary }) end
        local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        b:SetSize(110, 24)
        b:SetText(text)
        return b
    end
    f.reload = button("Reload now", true)
    f.reload:SetPoint("BOTTOMRIGHT", -14, 12)
    f.reload:SetScript("OnClick", function() if ReloadUI then ReloadUI() end end)
    f.later = button("Later")
    f.later:SetPoint("RIGHT", f.reload, "LEFT", -8, 0)
    f.later:SetScript("OnClick", function() f:Hide() end)
    f:Hide()
    return f
end

function B.Show(fn, body)
    notice = notice or buildNotice()
    B.notice = notice
    notice.title:SetText(body and "Bag right-clicks may fail" or "WoW blocked an action")
    notice.body:SetText(body or ("WoW blocked " .. B.Describe(fn) .. " and named EZGG. Reload the UI and try again."))
    notice:Show()
end

function B.OnBlocked(event, addon, fn)
    if addon ~= ADDON then return end
    log(event, fn)
    if B.IsOwnFrame(fn) or told then return end
    told = true
    FP:Print("The game blocked " .. B.Describe(fn) .. " and blamed EZGG. Type /reload to fix it. Sorry about that!")
    B.Show(fn)
end

FP:On("ADDON_ACTION_FORBIDDEN", B.OnBlocked)
FP:On("ADDON_ACTION_BLOCKED", B.OnBlocked)

---------------------------------------------------------------------------
-- Watch: catch the moment a Blizzard value picks up EZGG's taint, before anything is blocked.
-- Every right-click on a bag item asks the bank window which bank it shows (BankPanel.bankType,
-- set each time the bank opens). When the bank opens while EZGG's taint is on the game's
-- window code, that value carries it, and from then on every bag item use is refused. So
-- check it a few times a second: say so while the player is still at the bank, and keep the
-- events that came just before so the cause can be found.
---------------------------------------------------------------------------
local WATCH = {
    { label = "BankPanel.bankType", get = function() return _G.BankPanel end, key = "bankType",
      what = "WoW flagged the bank window as affected by EZGG. Right-clicking items in your bags may fail." },
}
local flagged = {}

function B.CheckTaint()
    if not issecurevariable then return end
    -- BANKFRAME_OPENED can run before Blizzard finishes selecting the tab.
    -- Keep the settled state too, including clean visits before a failure.
    if pendingBank then
        pcall(bankCheck, pendingBank)
        pendingBank = nil
    end
    for i, w in ipairs(WATCH) do
        local t = w.get()
        if type(t) == "table" then
            local ok, secure, by = pcall(issecurevariable, t, w.key)
            if ok and secure then
                flagged[i] = nil
            elseif ok and not flagged[i] and not secure and by == ADDON then
                flagged[i] = true
                pcall(bankCheck, "detected")
                log("TAINTED", w.label)
                FP:Print(w.what .. " Type /reload when you're done here. Sorry about that!")
                B.Show(nil, w.what .. " Reload the UI to clear the warning.")
            end
        end
    end
end

local watcher = CreateFrame("Frame")
local since = 0
watcher:SetScript("OnUpdate", function(_, elapsed)
    since = since + (elapsed or 0)
    if since < 0.25 then return end
    since = 0
    B.CheckTaint()
end)
B.watcher = watcher

-- /ezgg blocked: what was refused or picked up taint, newest first.
function B.PrintLog()
    local list = type(EZGGAccountDB) == "table" and EZGGAccountDB.blocked or {}
    if #list == 0 then FP:Print("Nothing has been blocked.") return end
    for i = #list, math.max(1, #list - 4), -1 do
        local e = list[i]
        FP:Print(string.format("%s %s %s (v%s). Before: %s", date and date("%b %d %H:%M", e.t) or e.t,
            e.e, e.fn, tostring(e.v), (e.before or "?") .. (e.bank and (" " .. e.bank) or "")))
    end
end
