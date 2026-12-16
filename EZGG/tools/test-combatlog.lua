-- Offline test of CombatLog.lua (auto combat logging in raids) with stubbed WoW APIs.
--   luajit tools/test-combatlog.lua addon/EZGG
local dir = (arg[1] or "addon/EZGG") .. "/"
local handlers, printed = {}, {}
local FP = { db = {} }
function FP:On(ev, fn) handlers[ev] = handlers[ev] or {}; table.insert(handlers[ev], fn) end
function FP:Print(m) printed[#printed + 1] = m end
function FP:Schedule(_, _, fn) fn() end
local function fire(ev, ...) for _, fn in ipairs(handlers[ev] or {}) do fn(ev, ...) end end
local function fails(c, m) if not c then print("FAIL: " .. m); os.exit(1) end end
local function last() return printed[#printed] or "" end

local logging, inside, kind, instName = false, false, "none", ""
function LoggingCombat(on) if on ~= nil then logging = on end return logging end
function IsInInstance() return inside, kind end
function GetInstanceInfo() return instName end
local cvars = { advancedCombatLogging = "0" }
C_CVar = { GetCVar = function(k) return cvars[k] end, SetCVar = function(k, v) cvars[k] = v return true end }
local combat = false
function InCombatLockdown() return combat end

assert(loadfile(dir .. "CombatLog.lua"))("EZGG", FP)
local CL = FP.CombatLog

-- Manual: /ezgg log toggles, and turns on Advanced Combat Logging
CL.Command("")
fails(logging and cvars.advancedCombatLogging == "1", "manual start, advanced logging on")
fails(last():find("Combat log on", 1, true), "announces start: " .. last())
CL.Command("")
fails(not logging and last():find("Combat log off", 1, true), "manual stop")

-- Auto is off by default: entering a raid does nothing
inside, kind, instName = true, "raid", "Hyjal Summit"
fire("PLAYER_ENTERING_WORLD")
fails(not logging, "auto off by default")

-- Auto on: entering a raid starts, leaving stops
CL.Command("auto")
fails(CL.Config().auto and logging and CL.Config().autoFor == "Hyjal Summit", "turning auto on inside a raid starts logging")
fails(printed[#printed - 1]:find("Hyjal Summit", 1, true) or last():find("Hyjal Summit", 1, true), "names the raid")
inside, kind = false, "none"
fire("ZONE_CHANGED_NEW_AREA")
fails(not logging and last():find("left Hyjal Summit", 1, true), "leaving the raid stops it: " .. last())

-- Dungeons only when chosen
inside, kind, instName = true, "party", "Scholomance"
fire("PLAYER_ENTERING_WORLD")
fails(not logging, "dungeons not logged unless chosen")
CL.Command("dungeons")
fails(logging and CL.Config().dungeons, "dungeons option logs dungeons")
inside, kind = false, "none"
fire("PLAYER_ENTERING_WORLD")
fails(not logging, "leaving the dungeon stops it")

-- A log you start yourself is never stopped for you
CL.Command("on")
fire("ZONE_CHANGED_NEW_AREA")
fails(logging, "manual log survives zoning")
CL.Command("off")

-- Already logging (e.g. /combatlog) when entering a raid: left alone, not stopped on leaving
logging = true
inside, kind, instName = true, "raid", "Barrow Deeps"
fire("PLAYER_ENTERING_WORLD")
inside, kind = false, "none"
fire("PLAYER_ENTERING_WORLD")
fails(logging, "a log EZGG didn't start isn't stopped")
logging = false

-- After a /reload inside a raid the log is still on and EZGG still owns it
inside, kind, instName = true, "raid", "Onyxia's Lair"
fire("PLAYER_ENTERING_WORLD")
fails(logging and CL.Config().autoFor == "Onyxia's Lair", "auto start")
for k in pairs(handlers) do handlers[k] = nil end      -- reload: old code is gone,
assert(loadfile(dir .. "CombatLog.lua"))("EZGG", FP)   -- module state resets, db stays
CL = FP.CombatLog
inside, kind = false, "none"
fire("PLAYER_ENTERING_WORLD")
fails(not logging, "stops after a reload too")

-- Tonight's bug: after a loading screen the log really started but read "off" for a moment.
-- EZGG must wait and look again, not tell you to type /combatlog (which would switch it off).
local timers = {}
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
local function flush() while #timers > 0 do table.remove(timers, 1)() end end
local lag, staleReads, switches = 2, 0, 0
function LoggingCombat(on)
    if on ~= nil then logging = on; switches = switches + 1; staleReads = lag; return nil end
    if staleReads > 0 then staleReads = staleReads - 1; return not logging end
    return logging
end
logging = false
inside, kind, instName = false, "none", ""
fire("PLAYER_ENTERING_WORLD")
local before = #printed
inside, kind, instName = true, "raid", "Hyjal Summit"
fire("PLAYER_ENTERING_WORLD")
fails(switches == 1 and #timers == 1, "waits to confirm instead of giving up")
fire("ZONE_CHANGED_NEW_AREA")       -- a second zone event while it's still confirming
fails(switches == 1, "doesn't switch the log again while confirming")
flush()
fails(logging and CL.Config().autoFor == "Hyjal Summit", "owns the log once confirmed")
local said = table.concat(printed, "\n", before + 1)
fails(said:find("Combat log on", 1, true) and said:find("for Hyjal Summit", 1, true), "announces once confirmed: " .. said)
fails(not said:find("/combatlog", 1, true) and not said:find("Couldn't", 1, true), "no false alarm: " .. said)
lag = 0

-- Boss fights: a line when each one ends, with the time and whether it was logged
local now = 100
function GetTime() return now end
fire("ENCOUNTER_START", 3337, "Bandalar, Summit Guardian", 242, 20)
now = 100 + 154.6
fire("ENCOUNTER_END", 3337, "Bandalar, Summit Guardian", 242, 20, 0)
fails(last():find("Wipe on Bandalar, Summit Guardian", 1, true) and last():find("after 2:35", 1, true)
    and last():find("(1 wipe tonight)", 1, true) and last():find("In your combat log", 1, true), "wipe line: " .. last())
fire("ENCOUNTER_START", 3337, "Bandalar, Summit Guardian", 242, 20)
now = now + 188
fire("ENCOUNTER_END", 3337, "Bandalar, Summit Guardian", 242, 20, 1)
fails(last():find("Bandalar, Summit Guardian killed", 1, true) and last():find("after 3:08 on pull 2", 1, true), "kill line: " .. last())

-- Auto on but the log got switched off mid-raid: the pull turns it back on
logging = false
fire("ENCOUNTER_START", 3344, "Ancient of Decay", 242, 20)
fails(logging, "a pull restarts the log when auto is on")
logging = false                     -- switched off again during the fight
fire("ENCOUNTER_END", 3344, "Ancient of Decay", 242, 20, 0)
fails(last():find("Not logged", 1, true), "says when a pull wasn't logged: " .. last())

-- A secret boss name falls back to plain words; nothing breaks
function issecretvalue(v) return v == "SECRET" end
logging = true
fire("ENCOUNTER_START", 1, "SECRET", 242, 20)
fire("ENCOUNTER_END", 1, "SECRET", 242, 20, 1)
fails(last():find("the boss killed", 1, true) and not last():find("SECRET", 1, true), "secret name hidden: " .. last())
issecretvalue = nil

-- Messages can be turned off; and someone not using logs at all gets none
CL.Command("messages")
local n = #printed
fire("ENCOUNTER_START", 3339, "Time-Lost Battalion", 242, 20)
fire("ENCOUNTER_END", 3339, "Time-Lost Battalion", 242, 20, 0)
fails(#printed == n, "messages off: quiet")
CL.Command("messages")
CL.Config().auto, CL.Config().autoFor, logging = false, nil, false
n = #printed
fire("ENCOUNTER_START", 3339, "Time-Lost Battalion", 242, 20)
fire("ENCOUNTER_END", 3339, "Time-Lost Battalion", 242, 20, 0)
fails(#printed == n, "not logging and no auto: quiet")
C_Timer = nil

-- If the client really refuses, point to the status check, not a blind /combatlog
function LoggingCombat() return false end
CL.Start()
fails(last():find("Couldn't confirm", 1, true) and last():find("/ezgg log status", 1, true), "explains when it can't start: " .. last())

print("OK combatlog")
