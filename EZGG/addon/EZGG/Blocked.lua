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
    -- Repeated gossip visits used to push the previous bank visit out of the log.
    if stage == "GOSSIP_SHOW" and bankChecks[#bankChecks] == bankChecks[#bankChecks-1] then
        table.remove(bankChecks)
    end
    if #bankChecks > 12 then table.remove(bankChecks, 1) end
end

-- Observe only the first affected sample per field per session. No hooks on
-- protected bag code. Keep the surrounding events even if the bank opens later.
local bagProbes = {
    {"ContainerFrameSettingsManager", "bagsShown"}, {"BagItemSearchBox", "anchorBag"},
    {"BackpackTokenFrame", "Tokens"}, {"ContainerFrame6", "size"}, {"ContainerFrame6", "Items"},
    {"ContainerFrameCombinedBags", "size"}, {"ContainerFrameCombinedBags", "Items"},
    {"ContainerFrameCombinedBags", "shownSlots"},
}
local bagTrace = {}
local function checkBagFields(stage)
    local sample
    for i = #bagProbes, 1, -1 do
        local p = bagProbes[i]
        if fieldState(_G[p[1]], p[2]) == "EZGG" then
            if not sample then
                sample = { t = time and time() or 0, visit = bankVisit, stage = stage,
                    before = table.concat(recent, " "), fields = {} }
                bagTrace[#bagTrace+1] = sample
            end
            sample.fields[#sample.fields+1] = p[1] .. "." .. p[2]
            table.remove(bagProbes, i)
        end
    end
end

function B.SampleBags(stage)
    if #bagProbes > 0 then pcall(checkBagFields, stage) end
end

-- What Blizzard's code reads on its way to setting BankPanel.bankType (traced in its source,
-- docs/BANK-TAINT.md). If one of these already carries EZGG's taint when the bank opens, that's
-- the value that spreads it. The names are asked for one by one because a value EZGG's code
-- set to nil can stay tainted, and pairs() skips it. Only looks.
local BANK_READS = {
    { "ContainerFrameSettingsManager", names = { "bagSetupDirty", "bagsShown", "checkReopenBags", "isUsingCombinedBags",
        "TokenTracker", "TokenTrackerOwner", "MoneyFrameOwner" } },
    { "ContainerFrameCombinedBags", names = { "size", "shownSlots", "Items", "refresh", "helpTipSystem" } },
    { "EventRegistry", "executingEvents", names = { "ContainerFrame.OpenBag", "ContainerFrame.OpenAllBags",
        "ContainerFrame.OnShowTokenWatcher", "ItemButton.UpdateItemContextMatching", "TokenFrame.OnTokenWatchChanged",
        "UIParentPanelManager.ForcePanelHide", "UIParentPanelManager.ShowUIPanel", "UIParentPanelManager.HideUIPanel",
        "EditModeManager.UpdateBottomActionBarPositions" } },
    { "EventRegistry", "deferredCallbacks", names = { "ContainerFrame.OpenBag", "ContainerFrame.OpenAllBags",
        "ContainerFrame.OnShowTokenWatcher", "ItemButton.UpdateItemContextMatching", "TokenFrame.OnTokenWatchChanged",
        "UIParentPanelManager.ForcePanelHide" } },
    { "MultiBarLeft", names = { "systemInfo" } }, { "MultiBarLeft", "systemInfo", names = { "isInDefaultPosition" } },
    { "MultiBarRight", names = { "systemInfo" } }, { "MultiBarRight", "systemInfo", names = { "isInDefaultPosition" } },
    { "EditModeManagerFrame", names = { "layoutInfo" } },
    { "BankFrame", names = { "uiPanelContextKey", "editModeManuallyShown", "executingEvents" } }, { "BankPanel" },
    { "BackpackTokenFrame" }, { "HelpTip" }, { "GossipFrame" }, { "BagItemSearchBox", names = { "anchorBag" } },
    { "ItemEventListener", names = { "callbacks", "api" } },
}
for i = 1, 7 do BANK_READS[#BANK_READS + 1] = { "ContainerFrame" .. i, names = { "size", "Items", "refresh" } } end
local BANK_GLOBALS = { "NUM_BAG_FRAMES", "NUM_TOTAL_BAG_FRAMES", "NUM_CONTAINER_FRAMES", "STARTING_BAG_INDEX", "ENDING_BAG_INDEX",
    "KEYRING_CONTAINER", "CONTAINER_OFFSET_X", "CONTAINER_OFFSET_Y", "BankFrame_Open", "ShowUIPanel", "OpenAllBags", "OpenBackpack",
    "OpenBag", "CloseAllBags", "UpdateContainerFrameAnchors", "ContainerFrame_GenerateFrame", "ManageFramePositions" }
local MAX_READS = 25
local bankReads

function B.BankReads()
    if not issecurevariable then return "?" end
    local out, seen = {}, {}
    local function note(label, ...)
        local ok, secure, by = pcall(issecurevariable, ...)
        if ok and not secure and by == ADDON and not seen[label] then
            seen[label] = true
            out[#out + 1] = label
        end
    end
    for _, g in ipairs(BANK_GLOBALS) do note(g, g) end
    for _, r in ipairs(BANK_READS) do
        local t, label = _G[r[1]], r[1]
        if r[2] and type(t) == "table" then t, label = t[r[2]], label .. "." .. r[2] end
        if type(t) == "table" then
            for _, k in ipairs(r.names or {}) do note(label .. "." .. k, t, k) end
            for k in pairs(t) do
                if type(k) == "string" then note(label .. "." .. k, t, k) end
            end
        end
    end
    if #out == 0 then return "none" end
    table.sort(out)
    return table.concat(out, ",", 1, math.min(#out, MAX_READS)) .. (#out > MAX_READS and (" +" .. (#out - MAX_READS)) or "")
end

function B.NoteEvent(event, arg1)
    if event == "BANKFRAME_OPENED" then
        bankVisit = bankVisit + 1
        pendingBank = "after-open"
        local ok, reads = pcall(B.BankReads) -- before Blizzard's own bank code runs
        bankReads = "#" .. bankVisit .. " " .. (ok and reads or "?")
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
    if event == "BAG_OPEN" or event == "BANKFRAME_OPENED" or event == "BAG_UPDATE_DELAYED" then
        B.SampleBags(event)
    elseif event == "AUCTION_HOUSE_SHOW" or event == "AUCTION_HOUSE_CLOSED"
        or event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" or event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" then
        B.SampleBags(entry)
    end
end
FP.NoteEvent = B.NoteEvent

local function log(event, fn, bars)
    if type(EZGGAccountDB) ~= "table" then EZGGAccountDB = {} end
    local list = EZGGAccountDB.blocked or {}
    EZGGAccountDB.blocked = list
    local version = FP.VERSION or FP.version or (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version"))
    list[#list + 1] = { t = time and time() or 0, e = event, fn = tostring(fn or "?"), v = version,
        before = table.concat(recent, " "), bars = bars, reads = event == "TAINTED" and bankReads or nil,
        bagTrace = event == "TAINTED" and { unpack(bagTrace) } or nil,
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
    B.SampleBags("poll")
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

---------------------------------------------------------------------------
-- Action bars that jump to the top of the screen (open bug, docs/BANK-TAINT.md). Only looks:
-- when a bottom bar turns up in the top part of the screen outside Edit Mode, log what it was
-- anchored to, which of its values an add-on tainted, and the events just before.
---------------------------------------------------------------------------
local BARS = { "MainActionBar", "MainMenuBar", "MultiBarBottomLeft", "MultiBarBottomRight" }
local barWasLow = {}

local function taintedKeys(t)
    local out = {}
    if type(t) ~= "table" or not issecurevariable then return "?" end
    for k in pairs(t) do
        if type(k) == "string" then
            local ok, secure, by = pcall(issecurevariable, t, k)
            if ok and not secure then out[#out + 1] = k .. "=" .. tostring(by) end
        end
    end
    table.sort(out)
    return #out > 0 and table.concat(out, ",", 1, math.min(#out, 8)) or "none"
end

local function barDetail(name, bar)
    local p, rel, rp, x, y = bar:GetPoint(1)
    local relName = type(rel) == "table" and rel.GetName and rel:GetName() or tostring(rel)
    return string.format("%s %s>%s.%s %.0f,%.0f top=%.0f combat=%s taint[bar:%s edit:%s]", name, tostring(p), relName,
        tostring(rp), x or 0, y or 0, bar:GetTop() or 0, tostring(InCombatLockdown and InCombatLockdown() or false),
        taintedKeys(bar), taintedKeys(_G.EditModeManagerFrame))
end

function B.CheckBars()
    local edit = _G.EditModeManagerFrame
    local editing = edit and edit.IsShown and edit:IsShown()
    local screen = UIParent and UIParent.GetHeight and UIParent:GetHeight()
    if not screen or screen <= 0 then return end
    local jumped = {}
    for _, name in ipairs(BARS) do
        local bar = _G[name]
        local bottom = type(bar) == "table" and bar.GetBottom and bar:IsShown() and bar:GetBottom()
        if bottom then
            local at = bottom * bar:GetEffectiveScale() / UIParent:GetEffectiveScale() / screen
            if at < 0.5 then
                barWasLow[name] = true
            elseif at > 0.6 and barWasLow[name] then
                barWasLow[name] = nil
                if not editing then jumped[#jumped + 1] = barDetail(name, bar) end
            end
        end
    end
    if #jumped == 0 then return end
    -- Bars snapped to the XP / rep bar follow it, so record that one too.
    local xp = _G.MainStatusTrackingBarContainer
    if type(xp) == "table" and xp.GetPoint then
        local ok, d = pcall(barDetail, "MainStatusTrackingBarContainer", xp)
        jumped[#jumped + 1] = ok and string.format("%s shown=%s alpha=%.0f h=%.0f points=%d", d, tostring(xp:IsShown()),
            xp:GetAlpha() or -1, xp:GetHeight() or -1, xp:GetNumPoints() or -1) or ("XP bar: " .. tostring(d))
    end
    log("BARJUMP", "action bars", table.concat(jumped, " | "))
    FP:Print("Your action bars just moved to the top of the screen. Opening Edit Mode and leaving without saving, or /reload, puts them back. EZGG saved what happened: /ezgg blocked")
end

local watcher = CreateFrame("Frame")
local since = 0
watcher:SetScript("OnUpdate", function(_, elapsed)
    since = since + (elapsed or 0)
    if since < 0.25 then return end
    since = 0
    B.CheckTaint()
    pcall(B.CheckBars)
end)
B.watcher = watcher

-- /ezgg blocked: what was refused or picked up taint, newest first.
function B.PrintLog()
    local list = type(EZGGAccountDB) == "table" and EZGGAccountDB.blocked or {}
    if #list == 0 then FP:Print("Nothing has been blocked.") return end
    for i = #list, math.max(1, #list - 4), -1 do
        local e = list[i]
        FP:Print(string.format("%s %s %s (v%s). Before: %s", date and date("%b %d %H:%M", e.t) or e.t,
            e.e, e.fn, tostring(e.v), (e.before or "?") .. (e.bank and (" " .. e.bank) or "")
            .. (e.reads and (" Tainted before the bank opened: " .. e.reads) or "") .. (e.bars and (" Bars: " .. e.bars) or "")))
    end
end
