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

-- How many of something the client reports: countFn() when it gives a positive number,
-- otherwise probe infoFn(1), infoFn(2)... until it returns nothing (at most cap). Raid
-- readiness reads trees 1-3 straight from GetTalentTabInfo, so a client without the count
-- functions, or one that answers 0, still has talents to read.
local function count(countFn, infoFn, cap, ...)
    if type(countFn) == "function" then
        local ok, n = pcall(countFn, ...)
        n = ok and plain(n) or nil
        if type(n) == "number" and n > 0 then return n end
    end
    if type(infoFn) ~= "function" then return 0 end
    local n = 0
    for i = 1, cap do
        local args = { ... }
        args[#args + 1] = i
        local ok, first = pcall(infoFn, unpack(args))
        if not ok or first == nil then break end
        n = i
    end
    return n
end

---------------------------------------------------------------------------
-- Forever: class talents are one trait tree (C_ClassTalents / C_Traits) with the three
-- classic trees side by side, so nodes are split into trees by their x position. A node's
-- ID is the talent ID raid logs use (Deadly Aspects = 104960).
---------------------------------------------------------------------------
local TREE_GAP = 1500   -- trees are ~2200 apart; talents within one are 600 apart
local LEGACY_SYSTEM = 45 -- the Legacy Tree (profession perks) is a trait tree too: never class talents

local function str(v) v = plain(v); return (type(v) == "string" and v ~= "") and v or nil end

local function spellText(id)
    if not id then return nil, nil end
    local name, desc
    if C_Spell and C_Spell.GetSpellName then
        local ok, n = pcall(C_Spell.GetSpellName, id)
        if ok then name = str(n) end
    end
    if not name and GetSpellInfo then
        local ok, n = pcall(GetSpellInfo, id)
        if ok then name = str(n) end
    end
    if C_Spell and C_Spell.GetSpellDescription then
        local ok, d = pcall(C_Spell.GetSpellDescription, id)
        if ok then desc = str(d) end
    end
    return name, desc
end

local function classConfigID()
    if not (C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits and C_Traits.GetConfigInfo) then return nil end
    local ok, id = pcall(C_ClassTalents.GetActiveConfigID)
    id = ok and plain(id) or nil
    if type(id) ~= "number" then return nil end
    if C_Traits.GetConfigIDBySystemID then
        local okL, legacy = pcall(C_Traits.GetConfigIDBySystemID, LEGACY_SYSTEM)
        if okL and plain(legacy) == id then return nil end
    end
    return id
end

local function nodeSpell(T, configID, node)
    local entryID = (type(node.activeEntry) == "table" and node.activeEntry.entryID)
        or (type(node.entryIDs) == "table" and node.entryIDs[1])
    if not (entryID and T.GetEntryInfo and T.GetDefinitionInfo) then return nil end
    local okE, entry = pcall(T.GetEntryInfo, configID, entryID)
    local defID = okE and type(entry) == "table" and plain(entry.definitionID)
    if not defID then return nil end
    local okD, def = pcall(T.GetDefinitionInfo, defID)
    if not (okD and type(def) == "table") then return nil end
    return plain(def.spellID) or plain(def.overriddenSpellID)
end

-- The class trait tree as classic-style trees, left to right:
-- { { source = "traits", points = n, talents = { { talentID, name, rank, maxRank, spellID, lines } } } }
function TL.ReadTraits()
    local configID = classConfigID()
    if not configID then return nil end
    local T = C_Traits
    local okI, info = pcall(T.GetConfigInfo, configID)
    if not (okI and type(info) == "table" and type(info.treeIDs) == "table") then return nil end
    local nodes = {}
    for _, treeID in ipairs(info.treeIDs) do
        local okN, ids = pcall(T.GetTreeNodes, treeID)
        for _, nodeID in ipairs((okN and type(ids) == "table") and ids or {}) do
            local okD, node = pcall(T.GetNodeInfo, configID, nodeID)
            local x = okD and type(node) == "table" and plain(node.posX)
            if type(x) == "number" then
                nodes[#nodes + 1] = { talentID = plain(nodeID), rank = plain(node.currentRank) or 0,
                    maxRank = plain(node.maxRanks), posX = x, posY = plain(node.posY) or 0,
                    spellID = nodeSpell(T, configID, node) }
            end
        end
    end
    if #nodes == 0 then return nil end
    table.sort(nodes, function(a, b) return a.posX < b.posX end)
    local tabs, cur, lastX = {}, nil, nil
    for _, n in ipairs(nodes) do
        if not cur or (n.posX - lastX) > TREE_GAP then
            cur = { source = "traits", points = 0, talents = {} }
            tabs[#tabs + 1] = cur
        end
        lastX = n.posX
        local name, desc = spellText(n.spellID)
        n.name, n.lines = name, desc and { desc } or nil
        cur.talents[#cur.talents + 1] = n
        cur.points = cur.points + (type(n.rank) == "number" and n.rank or 0)
    end
    -- Top to bottom, then left to right, like the talent window.
    for _, t in ipairs(tabs) do
        table.sort(t.talents, function(a, b)
            if a.posY ~= b.posY then return a.posY < b.posY end
            return a.posX < b.posX
        end)
    end
    return tabs
end

-- Points in each tree, left to right ({ 5, 35, 6 }), from the trait tree. Raid readiness
-- uses this where the client has no GetTalentTabInfo (Forever).
function TL.PointsByTree()
    local tabs = TL.ReadTraits()
    if not tabs then return nil end
    local out = {}
    for i, t in ipairs(tabs) do out[i] = t.points end
    return out
end

-- Read the whole tree of the class you're playing. Returns the number of talents found,
-- the class, the trees, and why nothing was found (for /ezgg talents).
function TL.Read()
    local _, classFile = UnitClass("player")
    classFile = plain(classFile)
    if not classFile then return 0, nil, nil, "your class isn't known yet" end
    local nTabs = count(GetNumTalentTabs, GetTalentTabInfo, 5)
    if nTabs == 0 then
        -- Forever: one trait tree instead of talent tabs.
        local traitTabs = TL.ReadTraits()
        if traitTabs then
            local found = 0
            for _, t in ipairs(traitTabs) do found = found + #t.talents end
            return found, classFile, traitTabs, found == 0 and "the talent tree has no talents" or nil
        end
        return 0, nil, nil, (GetTalentTabInfo or GetNumTalentTabs or C_ClassTalents) and "the game reported no talent trees"
            or "this client has no talent functions EZGG knows"
    end
    local tabs, found = {}, 0
    for tab = 1, nTabs do
        local tabRaw = raw(GetTalentTabInfo, tab)
        local nTalents = count(GetNumTalents, GetTalentInfo, 60, tab)
        local talents = {}
        for index = 1, nTalents do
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
    return found, classFile, tabs, found == 0 and string.format("%d trees, but no talents in them", nTabs) or nil
end

-- Save the tree. loud prints what was recorded (for /ezgg talents).
function TL.Record(loud)
    if InCombatLockdown and InCombatLockdown() then
        TL.pending = true
        return false
    end
    local found, classFile, tabs, why = TL.Read()
    if found == 0 or not classFile then
        if loud then
            FP:Print("No talents to record yet (" .. (why or "nothing found") .. "). Try again in a moment.")
        end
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
        for i, t in ipairs(tabs) do
            local picked = {}
            for _, n in ipairs(t.talents) do
                if type(n.rank) == "number" and n.rank > 0 then
                    picked[#picked + 1] = string.format("%s %d/%s", n.name or "?", n.rank, tostring(n.maxRank or "?"))
                end
            end
            if #picked > 0 then FP:Print(string.format("  Tree %d: %s", i, table.concat(picked, ", "))) end
        end
    end
    return true
end

-- Talents can still be loading a few seconds after login: try again a few times, 20 seconds
-- apart. A fight in between waits for its end (TL.pending) instead.
local tries = 0
local function attempt()
    if TL.Record(false) then tries = 0; return end
    if TL.pending then return end
    tries = tries + 1
    if tries < 4 then FP:Schedule("talents-retry", 20, attempt) end
end
local function soon() tries = 0; FP:Schedule("talents", 5, attempt) end
FP:On("PLAYER_LOGIN", soon)
FP:On("CHARACTER_POINTS_CHANGED", soon)
FP:On("PLAYER_TALENT_UPDATE", soon)
FP:On("TRAIT_CONFIG_UPDATED", soon) -- Forever: talents are a trait tree, so a respec fires this
FP:On("PLAYER_REGEN_ENABLED", function()
    if TL.pending then
        TL.pending = false
        soon()
    end
end)
