-- EZGG: reputation, recorded automatically.
--   * Your standings, per character (EZGGCharDB.reputation): read at login and kept current.
--   * Every rep gain, with the kill or quest turn-in that earned it. Those go into the
--     account-wide collected data (EZGGCollectedDB.npcs[id].rep, .quests[id].rep), anonymous
--     like the rest of it, so the activity planner can say "Winterfall furbolg: +20 Timbermaw".
-- Gains are found by comparing values, not by reading chat, so it works in every language.
-- Only plain values are kept; nothing secret, no protected calls.
local _, FP = ...
local R = {}
FP.Rep = R

local WINDOW = 4      -- seconds after a kill or turn-in that a rep change is credited to it
local LOG_KEEP = 300  -- recent gains kept per character, for session rates

local scanning = false
local ignoreUntil = 0
local lastKill, lastQuest  -- { id, t }

local function plain(v) if issecretvalue and issecretvalue(v) then return nil end return v end
local function num(v) v = plain(v); return type(v) == "number" and v or nil end
local function str(v) v = plain(v); return (type(v) == "string" and v ~= "") and v or nil end
local function now() return (GetTime and GetTime()) or 0 end
local function stamp() return (time and time()) or 0 end

function R.Store()
    FP.db.reputation = FP.db.reputation or {}
    local r = FP.db.reputation
    r.f = r.f or {}
    r.log = r.log or {}
    return r
end

---------------------------------------------------------------------------
-- Reading factions (Classic and later clients)
---------------------------------------------------------------------------
local function fromData(d)
    if type(d) ~= "table" then return nil end
    local name = str(d.name)
    if not name then return nil end
    return { id = num(d.factionID), name = name, standing = num(d.reaction),
             value = num(d.currentStanding), lo = num(d.currentReactionThreshold),
             hi = num(d.nextReactionThreshold), header = d.isHeader == true,
             collapsed = d.isCollapsed == true, hasRep = d.isHeaderWithRep == true }
end

local function fromInfo(ok, name, _, standing, lo, hi, value, _, _, isHeader, isCollapsed, hasRep, _, _, id)
    if not ok then return nil end
    name = str(name)
    if not name then return nil end
    return { id = num(id), name = name, standing = num(standing), value = num(value),
             lo = num(lo), hi = num(hi), header = isHeader == true,
             collapsed = isCollapsed == true, hasRep = hasRep == true }
end

local function numRows()
    local f = (C_Reputation and C_Reputation.GetNumFactions) or GetNumFactions
    if not f then return 0 end
    local ok, n = pcall(f)
    return ok and num(n) or 0
end

local function rowAt(i)
    if C_Reputation and C_Reputation.GetFactionDataByIndex then
        local ok, d = pcall(C_Reputation.GetFactionDataByIndex, i)
        return ok and fromData(d) or nil
    end
    if GetFactionInfo then return fromInfo(pcall(GetFactionInfo, i)) end
    return nil
end
R.RowAt = rowAt

local function byID(id)
    if C_Reputation and C_Reputation.GetFactionDataByID then
        local ok, d = pcall(C_Reputation.GetFactionDataByID, id)
        return ok and fromData(d) or nil
    end
    if GetFactionInfoByID then
        local row = fromInfo(pcall(GetFactionInfoByID, id))
        if row then row.id = row.id or id end
        return row
    end
    return nil
end

local function setHeader(i, open)
    local f
    if open then
        f = (C_Reputation and C_Reputation.ExpandFactionHeader) or ExpandFactionHeader
    else
        f = (C_Reputation and C_Reputation.CollapseFactionHeader) or CollapseFactionHeader
    end
    if f then pcall(f, i) end
end

local function hasValue(row)
    return row and row.id and row.value and (not row.header or row.hasRep)
end

---------------------------------------------------------------------------
-- Crediting a change to the kill or quest that caused it
---------------------------------------------------------------------------
local function credit(id, name, delta)
    local t = now()
    local q = lastQuest and (t - lastQuest.t) <= WINDOW and lastQuest.id or nil
    local npc = (not q) and lastKill and (t - lastKill.t) <= WINDOW and lastKill.id or nil
    local mapID
    if C_Map and C_Map.GetBestMapForUnit then
        local ok, m = pcall(C_Map.GetBestMapForUnit, "player")
        mapID = ok and num(m) or nil
    end
    local r = R.Store()
    r.log[#r.log + 1] = { at = stamp(), f = id, d = delta, npc = npc, q = q, map = mapID }
    while #r.log > LOG_KEEP do table.remove(r.log, 1) end

    -- Only gains go into the shared data: what a kill or quest is worth to the planner.
    if delta <= 0 or not (npc or q) then return end
    local C = FP.Collector
    if not (C and C.DB and (not C.IsEnabled or C.IsEnabled())) then return end
    local db = C.DB()
    db.factions = db.factions or {}
    db.factions[id] = name or db.factions[id]
    if npc then
        local rec = db.npcs[npc] or {}
        db.npcs[npc] = rec
        rec.rep = rec.rep or {}
        local e = rec.rep[id] or { n = 0, sum = 0 }
        e.n, e.sum = e.n + 1, e.sum + delta
        rec.rep[id] = e
    else
        local rec = db.quests[q] or {}
        db.quests[q] = rec
        rec.rep = rec.rep or {}
        rec.rep[id] = delta
    end
end

-- Save one faction's row; a known value that changed is a gain or loss to credit.
local function update(row)
    if not hasValue(row) then return end
    local f = R.Store().f
    local old = f[row.id]
    -- The login scan only catches up (rep earned while EZGG wasn't running): nothing to credit.
    if old and old.v and row.value ~= old.v and not scanning then credit(row.id, row.name, row.value - old.v) end
    f[row.id] = { n = row.name, s = row.standing, v = row.value, lo = row.lo, hi = row.hi }
end

---------------------------------------------------------------------------
-- Scans
---------------------------------------------------------------------------
-- Full scan (at login): opens collapsed groups so every faction is seen, reads them, then
-- closes exactly the groups it opened. Not while the reputation window is open.
function R.FullScan()
    if InCombatLockdown and InCombatLockdown() then R.pending = true; return false end
    if ReputationFrame and ReputationFrame.IsShown and ReputationFrame:IsShown() then return R.Check() end
    scanning = true
    local opened = {}
    local i = 1
    while i <= numRows() and i <= 400 do
        local row = rowAt(i)
        if row and row.header and row.collapsed then
            setHeader(i, true)
            opened[row.name] = true
        end
        update(row)
        i = i + 1
    end
    for j = numRows(), 1, -1 do
        local row = rowAt(j)
        if row and row.header and opened[row.name] then setHeader(j, false) end
    end
    scanning = false
    ignoreUntil = now() + 1
    R.Store().at = stamp()
    return true
end

-- Quick check (after a rep change): every faction already known, by ID, plus the rows on
-- show. Never opens or closes groups, so it can't set off another change event.
function R.Check()
    if scanning then return false end
    local f = R.Store().f
    local done = {}
    for id in pairs(f) do
        local row = byID(id)
        if row then update(row); done[id] = true end
    end
    for i = 1, math.min(numRows(), 400) do
        local row = rowAt(i)
        if row and row.id and not done[row.id] then update(row) end
    end
    R.Store().at = stamp()
    return true
end

---------------------------------------------------------------------------
-- Summary for /ezgg rep
---------------------------------------------------------------------------
-- Gains in the last `seconds`: { [factionID] = { name, total, kills, perKill } }, sorted list.
function R.Recent(seconds)
    local r = R.Store()
    local since = stamp() - (seconds or 3600)
    local by = {}
    for _, e in ipairs(r.log) do
        if (e.at or 0) >= since and (e.d or 0) > 0 then
            local s = by[e.f] or { id = e.f, name = (r.f[e.f] and r.f[e.f].n) or ("faction " .. tostring(e.f)),
                                   total = 0, kills = 0, killRep = 0 }
            s.total = s.total + e.d
            if e.npc then s.kills, s.killRep = s.kills + 1, s.killRep + e.d end
            by[e.f] = s
        end
    end
    local list = {}
    for _, s in pairs(by) do
        s.perKill = s.kills > 0 and (s.killRep / s.kills) or nil
        list[#list + 1] = s
    end
    table.sort(list, function(a, b) return a.total > b.total end)
    return list
end

local STANDING = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }

function R.Command(rest)
    rest = (rest or ""):lower()
    R.Check()
    local list = R.Recent(3600)
    if #list == 0 then
        FP:Print("No reputation gained in the last hour. EZGG records every gain from now on, with the kill or quest that earned it.")
        return
    end
    FP:Print("Reputation gained in the last hour:")
    local f = R.Store().f
    for _, s in ipairs(list) do
        local cur = f[s.id]
        local where = ""
        if cur and cur.s and cur.v and cur.hi and cur.lo then
            where = string.format(" · %s %d/%d", STANDING[cur.s] or "?", cur.v - cur.lo, cur.hi - cur.lo)
        end
        local per = s.perKill and string.format(" · about %.0f per kill (%d kills)", s.perKill, s.kills) or ""
        FP:Print(string.format("  |cffffffff%s|r +%d%s%s", s.name, s.total, per, where))
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local function npcFromGUID(guid)
    guid = str(guid)
    if not guid then return nil end
    local kind, id = guid:match("^([^%-]+)%-[^%-]+%-[^%-]+%-[^%-]+%-[^%-]+%-(%d+)%-")
    if kind ~= "Creature" and kind ~= "Vehicle" then return nil end
    return tonumber(id)
end

function R.NoteKill(guid)
    local id = npcFromGUID(guid)
    if id then lastKill = { id = id, t = now() } end
end

function R.NoteQuest(qid)
    qid = num(qid)
    if qid then lastQuest = { id = qid, t = now() } end
end

local function soonCheck()
    if scanning or now() < ignoreUntil then return end
    FP:Schedule("rep-check", 0.5, R.Check)
end

FP:On("PLAYER_LOGIN", function() FP:Schedule("rep-full", 6, R.FullScan) end)
FP:On("UPDATE_FACTION", soonCheck)
FP:On("CHAT_MSG_COMBAT_FACTION_CHANGE", soonCheck)
FP:On("PARTY_KILL", function(_, _, targetGUID) R.NoteKill(targetGUID) end)
FP:On("UNIT_DIED", function(_, guid)
    -- Any death nearby fires this; count it only for the mob you were fighting.
    local tg = UnitGUID and str(UnitGUID("target"))
    if tg and str(guid) == tg then R.NoteKill(guid) end
end)
FP:On("QUEST_TURNED_IN", function(_, qid) R.NoteQuest(qid) end)
FP:On("PLAYER_REGEN_ENABLED", function()
    if R.pending then
        R.pending = false
        FP:Schedule("rep-full", 2, R.FullScan)
    end
end)
