-- Talent trees as this client reports them, for EZGG's local raid log analyzer.
-- Raid logs list each player's talents only as ID numbers, and Forever's trees are its own,
-- so the names, ranks and tooltip text have to come from the game. Each class you log in
-- with is recorded once per login, account-wide, in EZGGAccountDB.talents.
-- Only plain values are kept: no character names, nothing secret, no protected UI.
local _, FP = ...
local TL = {}
FP.Talents = TL

local VERSION = 1

local function plain(v)
    if issecretvalue and issecretvalue(v) then return nil end
    local t = type(v)
    if t == "string" or t == "number" or t == "boolean" then return v end
    return nil
end

-- Every return value of fn(...), plain values only; nil when the call fails.
-- Keeps positions (and n) so the analyzer can learn which field is which.
local function packed(ok, ...)
    if not ok then return nil end
    local n = select("#", ...)
    local out = { n = n }
    for i = 1, n do out[i] = plain((select(i, ...))) end
    return out
end
local function raw(fn, ...)
    if type(fn) ~= "function" then return nil end
    return packed(pcall(fn, ...))
end

-- Classic Era: name, icon, tier, column, rank, maxRank, ...
-- Later clients: talentID, name, icon, selected, available, spellID, ...
local function parseTalent(r)
    if not r then return {} end
    if type(r[1]) == "string" then
        return { name = r[1], tier = r[3], column = r[4], rank = r[5], maxRank = r[6] }
    end
    if type(r[1]) == "number" and type(r[2]) == "string" then
        return { talentID = r[1], name = r[2], spellID = type(r[6]) == "number" and r[6] or nil }
    end
    return {}
end

local scanTip
local function tooltipText(tab, index)
    local C = C_TooltipInfo
    if C and C.GetTalent then
        local ok, data = pcall(C.GetTalent, tab, index)
        if ok and type(data) == "table" and type(data.lines) == "table" then
            local lines = {}
            for _, line in ipairs(data.lines) do
                local t = plain(line.leftText)
                if t and t ~= "" then lines[#lines + 1] = t end
            end
            if #lines > 0 then return lines, plain(data.id) end
        end
    end
    if not (CreateFrame and UIParent) then return nil end
    if not scanTip then
        scanTip = CreateFrame("GameTooltip", "EZGGTalentScanTip", nil, "GameTooltipTemplate")
    end
    if not scanTip.SetTalent then return nil end
    scanTip:SetOwner(UIParent, "ANCHOR_NONE")
    local ok = pcall(scanTip.SetTalent, scanTip, tab, index)
    local lines, spellID = {}, nil
    if ok then
        for i = 1, (scanTip:NumLines() or 0) do
            local fs = _G["EZGGTalentScanTipTextLeft" .. i]
            local t = fs and plain(fs:GetText())
            if t and t ~= "" then lines[#lines + 1] = t end
        end
        if scanTip.GetSpell then
            local okS, _, id = pcall(scanTip.GetSpell, scanTip)
            if okS then spellID = plain(id) end
        end
    end
    scanTip:Hide()
    return (#lines > 0) and lines or nil, spellID
end

local function store()
    if type(_G.EZGGAccountDB) ~= "table" then _G.EZGGAccountDB = {} end
    local db = _G.EZGGAccountDB
    if type(db.talents) ~= "table" or db.talents.version ~= VERSION then
        db.talents = { version = VERSION, classes = {} }
    end
    return db.talents
end

-- Read the whole tree of the class you're playing. Returns the number of talents found.
function TL.Read()
    local _, classFile = UnitClass("player")
    classFile = plain(classFile)
    if not classFile or not GetNumTalentTabs then return 0, nil end
    local okTabs, nTabs = pcall(GetNumTalentTabs)
    nTabs = okTabs and plain(nTabs) or 0
    local tabs, found = {}, 0
    for tab = 1, nTabs do
        local tabRaw = raw(GetTalentTabInfo, tab)
        local okN, count = pcall(GetNumTalents or function() return 0 end, tab)
        count = okN and plain(count) or 0
        local talents = {}
        for index = 1, count do
            local r = raw(GetTalentInfo, tab, index)
            local t = parseTalent(r)
            t.raw = r
            local okL, link = pcall(GetTalentLink or function() return nil end, tab, index)
            link = okL and plain(link) or nil
            if type(link) == "string" then
                t.link = link
                t.talentID = t.talentID or tonumber(link:match("|Htalent:(%d+)"))
            end
            t.lines, t.tipSpellID = tooltipText(tab, index)
            talents[index] = t
            found = found + 1
        end
        tabs[tab] = { raw = tabRaw, talents = talents }
    end
    return found, classFile, tabs
end

-- Save the tree. loud prints what was recorded (for /ezgg talents).
function TL.Record(loud)
    if InCombatLockdown and InCombatLockdown() then
        TL.pending = true
        return false
    end
    local found, classFile, tabs = TL.Read()
    if found == 0 or not classFile then
        if loud then FP:Print("No talents to record yet. Try again in a moment.") end
        return false
    end
    local build
    if GetBuildInfo then
        local ok, version, b = pcall(GetBuildInfo)
        if ok then build = (plain(version) or "?") .. "." .. tostring(plain(b) or "?") end
    end
    store().classes[classFile] = { at = time and time() or 0, client = build, tabs = tabs }
    if loud then
        FP:Print(string.format("Recorded %d %s talents in %d trees for the raid log analyzer.",
            found, classFile:lower(), #tabs))
    end
    return true
end

local function soon() FP:Schedule("talents", 5, function() TL.Record(false) end) end
FP:On("PLAYER_LOGIN", soon)
FP:On("CHARACTER_POINTS_CHANGED", soon)
FP:On("PLAYER_TALENT_UPDATE", soon)
FP:On("PLAYER_REGEN_ENABLED", function()
    if TL.pending then
        TL.pending = false
        soon()
    end
end)
