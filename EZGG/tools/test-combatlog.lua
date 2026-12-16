-- Offline test of CombatLog.lua (auto combat logging in raids) with stubbed WoW APIs.
--   luajit tools/test-combatlog.lua addon/EZGG
local dir = (arg[1] or "addon/EZGG") .. "/"
local handlers, printed = {}, {}
local FP = { db = {} }
function FP:On(ev, fn) handlers[ev] = handlers[ev] or {}; table.insert(handlers[ev], fn) end
function FP:Print(m) printed[#printed + 1] = m end
function FP:Schedule(_, _, fn) fn() end
local function fire(ev) for _, fn in ipairs(handlers[ev] or {}) do fn(ev) end end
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
assert(loadfile(dir .. "CombatLog.lua"))("EZGG", FP)   -- reload: module state resets, db stays
CL = FP.CombatLog
inside, kind = false, "none"
fire("PLAYER_ENTERING_WORLD")
fails(not logging, "stops after a reload too")

-- If the client refuses, say how to do it by hand
function LoggingCombat() return false end
CL.Start()
fails(last():find("/combatlog", 1, true), "explains /combatlog when it can't start")

print("OK combatlog")
