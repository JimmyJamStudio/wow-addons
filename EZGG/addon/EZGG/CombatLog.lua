-- Combat logging: start WoW's combat log on demand (/ezgg log) or automatically inside raids
-- (and optionally dungeons), with Advanced Combat Logging on so Warcraft Logs can read it.
-- WoW writes Logs\WoWCombatLog-<date>.txt. It never logs by itself, and logging stops at logout.
-- When a boss fight ends, a chat line says kill or wipe, how long, and whether it was logged.
local _, FP = ...
local CL = {}
FP.CombatLog = CL

local function isSecret(v)
    return issecretvalue and issecretvalue(v) or false
end

local function plain(s)
    if type(s) ~= "string" or s == "" or isSecret(s) then return nil end
    return s
end

local function cfg()
    if not FP.db then return { auto = false, dungeons = false } end
    FP.db.combatLog = FP.db.combatLog or {}
    local c = FP.db.combatLog
    if c.auto == nil then c.auto = false end
    if c.dungeons == nil then c.dungeons = false end
    -- c.autoFor: the instance auto mode started the current log for (kept across /reload),
    -- so leaving it stops the log. A log you start yourself is never stopped for you.
    return c
end
CL.Config = cfg

function CL.IsLogging()
    if not LoggingCombat then return false end
    local ok, on = pcall(LoggingCombat)
    return ok and on and true or false
end

local function getCVar(name)
    local fn = (C_CVar and C_CVar.GetCVar) or GetCVar
    if not fn then return nil end
    local ok, v = pcall(fn, name)
    return ok and v or nil
end

-- Warcraft Logs needs Advanced Combat Logging. Turn it on if it's off (not in combat).
local function ensureAdvanced()
    if getCVar("advancedCombatLogging") == "1" then return true end
    if InCombatLockdown and InCombatLockdown() then return false end
    local fn = (C_CVar and C_CVar.SetCVar) or SetCVar
    if fn and pcall(fn, "advancedCombatLogging", "1") and getCVar("advancedCombatLogging") == "1" then
        FP:Print("Turned on Advanced Combat Logging (Warcraft Logs needs it).")
        return true
    end
    return false
end

local function after(sec, fn)
    if C_Timer and C_Timer.After then C_Timer.After(sec, fn) else fn() end
end

local function refreshRaid()
    if FP.Raid and FP.Raid.Update then pcall(FP.Raid.Update) end
end

-- The client can report the old state for a moment after switching. Forever 1.60.1 did this
-- coming out of a loading screen: the log had started but still read "off". So look again a
-- couple of times before deciding it failed. Telling someone to type /combatlog while the log
-- is really on makes them switch it off, because /combatlog is an on/off switch.
local CONFIRM_DELAYS = { 1, 2 }
local function confirm(on, done, step)
    step = step or 0
    if CL.IsLogging() == on then return done(true) end
    local d = CONFIRM_DELAYS[step + 1]
    if not d then return done(false) end
    after(d, function() confirm(on, done, step + 1) end)
end

local switching   -- true while a start or stop is waiting to be confirmed

-- Switch the log; done(ok) runs once the client agrees (or gives up).
local function set(on, done)
    if not LoggingCombat then return done(false) end
    switching = true
    local ok, now = pcall(LoggingCombat, on)
    local function finish(result)
        switching = nil
        refreshRaid()
        done(result)
    end
    if ok and now == on then return finish(true) end
    confirm(on, finish)
end

local SEE_STATUS = "Check |cffffd240/ezgg log status|r before typing /combatlog: /combatlog switches the log on and off."

-- Start logging. `why` is shown in chat ("for Hyjal Summit"). `owner` is the instance auto
-- mode started it for (so leaving stops it); nil for a log you started yourself.
function CL.Start(why, owner)
    if switching then return end
    if CL.IsLogging() then
        if not owner then FP:Print("Combat log is already on.") end
        return
    end
    ensureAdvanced()
    set(true, function(started)
        if not started then
            FP:Print("|cffff6060Couldn't confirm the combat log started.|r " .. SEE_STATUS)
            return
        end
        cfg().autoFor = owner
        FP:Print("|cff33f29eCombat log on|r" .. (why and (" " .. why) or "")
            .. ". It's saved to |cffffd240Logs\\WoWCombatLog|r in your WoW folder.")
    end)
end

function CL.Stop(why)
    if switching then return end
    if not CL.IsLogging() then
        cfg().autoFor = nil
        return
    end
    set(false, function(stopped)
        if not stopped then
            FP:Print("|cffff6060Couldn't confirm the combat log stopped.|r " .. SEE_STATUS)
            return
        end
        cfg().autoFor = nil
        FP:Print("|cffffd240Combat log off|r" .. (why and (" " .. why) or "") .. ".")
    end)
end

function CL.Toggle()
    if CL.IsLogging() then CL.Stop() else CL.Start() end
end

-- Raid (or, when chosen, dungeon) you're in now, or nil.
local function loggedInstance()
    if not IsInInstance then return nil end
    local ok, inside, kind = pcall(IsInInstance)
    if not ok or isSecret(inside) or isSecret(kind) or not inside then return nil end
    local c = cfg()
    if kind == "raid" or (kind == "party" and c.dungeons) then
        local okN, raw = pcall(GetInstanceInfo or function() return nil end)
        local name = okN and plain(raw) or nil
        return name or (kind == "raid" and "this raid" or "this dungeon")
    end
end

-- Auto mode: on entering a raid start the log; on leaving, stop it if EZGG started it.
function CL.Check()
    if switching then return end
    local c = cfg()
    if not CL.IsLogging() then c.autoFor = nil end
    if not c.auto then return end
    local inst = loggedInstance()
    if inst then
        if not CL.IsLogging() then CL.Start("for " .. inst, inst) end
    elseif c.autoFor then
        CL.Stop("(left " .. c.autoFor .. ")")
    end
end

-- Boss pulls: a DBM-style line when each fight ends, saying how it went and whether
-- it's in your combat log. Counts are for this session only.
local fight          -- { key, name, start } for the boss fight in progress
local tally = {}     -- [encounterID:difficulty] = { pulls, wipes }

local function encounterKey(id, difficulty)
    local sid = (not isSecret(id) and id ~= nil) and tostring(id) or "?"
    local sdiff = (not isSecret(difficulty) and difficulty ~= nil) and tostring(difficulty) or "?"
    return sid .. ":" .. sdiff
end

local function clock(sec)
    sec = math.floor(sec + 0.5)
    return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end

function CL.OnEncounterStart(id, name, difficulty)
    local key = encounterKey(id, difficulty)
    local t = tally[key] or { pulls = 0, wipes = 0 }
    tally[key] = t
    t.pulls = t.pulls + 1
    fight = { key = key, name = plain(name) or "the boss", start = GetTime and GetTime() }
    -- Safety net: auto mode should already be logging, but make sure the pull is captured.
    local c = cfg()
    if c.auto and not CL.IsLogging() then
        local inst = loggedInstance()
        if inst then CL.Start("for " .. fight.name, inst) end
    end
end

function CL.OnEncounterEnd(id, name, difficulty, _, success)
    local key = encounterKey(id, difficulty)
    local f = (fight and fight.key == key) and fight or nil
    fight = nil
    local c = cfg()
    if c.messages == false then return end
    local logging = CL.IsLogging()
    if not logging and not c.auto then return end   -- not using logs: stay quiet
    local t = tally[key] or { pulls = 1, wipes = 0 }
    tally[key] = t
    local boss = plain(name) or (f and f.name) or "the boss"
    local took = (f and f.start and GetTime) and (" after " .. clock(GetTime() - f.start)) or ""
    local head
    local won = (not isSecret(success)) and (success == 1 or success == true)
    if won then
        head = string.format("|cff33f29e%s killed|r%s on pull %d.", boss, took, t.pulls)
    else
        t.wipes = t.wipes + 1
        head = string.format("|cffff8040Wipe on %s|r%s (%d %s tonight).", boss, took, t.wipes,
            t.wipes == 1 and "wipe" or "wipes")
    end
    FP:Print(head .. (logging and " |cff9aa4b4In your combat log.|r"
        or " |cffff6060Not logged: the combat log was off.|r"))
end

function CL.Status()
    local c = cfg()
    FP:Print(string.format("Combat log: %s. Auto-log raids: %s%s. Advanced Combat Logging: %s. Boss messages: %s.",
        CL.IsLogging() and "|cff33f29eon|r" or "|cff9aa4b4off|r",
        c.auto and "on" or "off",
        c.auto and (", dungeons: " .. (c.dungeons and "on" or "off")) or "",
        getCVar("advancedCombatLogging") == "1" and "on" or "off",
        c.messages == false and "off" or "on"))
    FP:Print("|cff9aa4b4/ezgg log on|off · /ezgg log auto (raids) · /ezgg log dungeons · /ezgg log messages|r")
end

-- /ezgg log [on|off|auto|dungeons|status]
function CL.Command(rest)
    local sub = (rest or ""):lower():match("^%s*(%S*)")
    local c = cfg()
    if sub == "" then
        CL.Toggle()
    elseif sub == "on" or sub == "start" then
        CL.Start()
    elseif sub == "off" or sub == "stop" then
        CL.Stop()
    elseif sub == "auto" or sub == "raid" or sub == "raids" then
        c.auto = not c.auto
        FP:Print("Auto combat log in raids: " .. (c.auto and "|cff33f29eon|r" or "off") .. ".")
        if c.auto then CL.Check() end
        if FP.Raid and FP.Raid.Update then FP.Raid.Update() end
    elseif sub == "dungeons" or sub == "dungeon" or sub == "party" then
        c.dungeons = not c.dungeons
        if c.dungeons then c.auto = true end
        FP:Print("Auto combat log in dungeons: " .. (c.dungeons and "|cff33f29eon|r (raids too)" or "off") .. ".")
        CL.Check()
        if FP.Raid and FP.Raid.Update then FP.Raid.Update() end
    elseif sub == "messages" or sub == "message" or sub == "boss" or sub == "bosses" then
        c.messages = (c.messages == false)
        FP:Print("Boss kill/wipe messages: " .. (c.messages and "|cff33f29eon|r" or "off") .. ".")
    else
        CL.Status()
    end
end

-- Instance info can lag the loading screen: check again shortly after.
local function later()
    if FP.Schedule then FP:Schedule("combatlog", 2, CL.Check) else CL.Check() end
end
FP:On("PLAYER_ENTERING_WORLD", later)
FP:On("ZONE_CHANGED_NEW_AREA", later)
FP:On("ENCOUNTER_START", function(_, ...) CL.OnEncounterStart(...) end)
FP:On("ENCOUNTER_END", function(_, ...) CL.OnEncounterEnd(...) end)
