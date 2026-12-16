-- Combat logging: start WoW's combat log on demand (/ezgg log) or automatically inside raids
-- (and optionally dungeons), with Advanced Combat Logging on so Warcraft Logs can read it.
-- WoW writes Logs\WoWCombatLog-<date>.txt. It never logs by itself, and logging stops at logout.
local _, FP = ...
local CL = {}
FP.CombatLog = CL

local function cfg()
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

local function set(on)
    if not LoggingCombat then return false end
    pcall(LoggingCombat, on)
    if FP.Raid and FP.Raid.Update then pcall(FP.Raid.Update) end
    return CL.IsLogging() == on
end

-- Start logging. `why` is shown in chat ("for Hyjal Summit").
function CL.Start(why, auto)
    if CL.IsLogging() then
        if not auto then FP:Print("Combat log is already on.") end
        return true
    end
    ensureAdvanced()
    if not set(true) then
        FP:Print("Couldn't start the combat log. Type |cffffd240/combatlog|r to start it yourself.")
        return false
    end
    cfg().autoFor = nil
    FP:Print("|cff33f29eCombat log on|r" .. (why and (" " .. why) or "")
        .. ". It's saved to |cffffd240Logs\\WoWCombatLog|r in your WoW folder.")
    return true
end

function CL.Stop(why)
    if not CL.IsLogging() then
        cfg().autoFor = nil
        return true
    end
    if not set(false) then
        FP:Print("Couldn't stop the combat log. Type |cffffd240/combatlog|r to stop it yourself.")
        return false
    end
    cfg().autoFor = nil
    FP:Print("|cffffd240Combat log off|r" .. (why and (" " .. why) or "") .. ".")
    return true
end

function CL.Toggle()
    if CL.IsLogging() then CL.Stop() else CL.Start() end
end

-- Raid (or, when chosen, dungeon) you're in now, or nil.
local function loggedInstance()
    if not IsInInstance then return nil end
    local inside, kind = IsInInstance()
    if not inside then return nil end
    local c = cfg()
    if kind == "raid" or (kind == "party" and c.dungeons) then
        local name = GetInstanceInfo and GetInstanceInfo()
        return (type(name) == "string" and name ~= "") and name or (kind == "raid" and "this raid" or "this dungeon")
    end
end

-- Auto mode: on entering a raid start the log; on leaving, stop it if EZGG started it.
function CL.Check()
    local c = cfg()
    if not CL.IsLogging() then c.autoFor = nil end
    if not c.auto then return end
    local inst = loggedInstance()
    if inst then
        if not CL.IsLogging() and CL.Start("for " .. inst, true) then c.autoFor = inst end
    elseif c.autoFor then
        CL.Stop("(left " .. c.autoFor .. ")")
    end
end

function CL.Status()
    local c = cfg()
    FP:Print(string.format("Combat log: %s. Auto-log raids: %s%s. Advanced Combat Logging: %s.",
        CL.IsLogging() and "|cff33f29eon|r" or "|cff9aa4b4off|r",
        c.auto and "on" or "off",
        c.auto and (", dungeons: " .. (c.dungeons and "on" or "off")) or "",
        getCVar("advancedCombatLogging") == "1" and "on" or "off"))
    FP:Print("|cff9aa4b4/ezgg log on|off · /ezgg log auto (raids) · /ezgg log dungeons|r")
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
