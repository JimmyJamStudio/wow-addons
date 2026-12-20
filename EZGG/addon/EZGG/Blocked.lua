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

local function log(event, fn)
    if type(EZGGAccountDB) ~= "table" then EZGGAccountDB = {} end
    local list = EZGGAccountDB.blocked or {}
    EZGGAccountDB.blocked = list
    local version = FP.VERSION or (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version"))
    list[#list + 1] = { t = time and time() or 0, e = event, fn = tostring(fn or "?"), v = version }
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

function B.Show(fn)
    notice = notice or buildNotice()
    B.notice = notice
    notice.body:SetText("The game blocked " .. B.Describe(fn) .. " and blamed EZGG. It stays blocked until you reload. "
        .. "A reload (or typing /reload) fixes it; nothing is lost.")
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
