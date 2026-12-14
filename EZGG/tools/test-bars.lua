-- Offline test of Bars.lua (hiding the empty XP / rep bar) with stubbed WoW APIs.
--   luajit tools/test-bars.lua addon/EZGG
local dir = (arg[1] or "addon/EZGG") .. "/"
local handlers = {}
local FP = { db = {} }
function FP:On(ev, fn) handlers[ev] = handlers[ev] or {}; table.insert(handlers[ev], fn) end
function FP:Schedule(_, _, fn) fn() end
local function fire(ev) for _, fn in ipairs(handlers[ev] or {}) do fn(ev) end end
local function fails(c, m) if not c then print("FAIL: " .. m); os.exit(1) end end

local function bar()
    local f = { alpha = 1, hooks = {} }
    function f:SetAlpha(a) self.alpha = a end
    function f:HookScript(ev, fn) self.hooks[ev] = fn end
    return f
end
MainStatusTrackingBarContainer = bar()
SecondaryStatusTrackingBarContainer = bar()
local main, second = MainStatusTrackingBarContainer, SecondaryStatusTrackingBarContainer

local level, watched = 59, nil
function UnitLevel() return level end
function GetMaxPlayerLevel() return 60 end
FP.Queue = { Watched = function() return watched, watched and "Thorium Brotherhood" or nil end }

assert(loadfile(dir .. "Bars.lua"))("EZGG", FP)
local B = FP.XPBar

-- 1. Levelling: the XP bar stays
fire("PLAYER_ENTERING_WORLD")
fails(main.alpha == 1, "XP bar shown while levelling")
-- 2. Hit 60, nothing watched: the empty strip goes
level = 60; fire("PLAYER_LEVEL_UP")
fails(main.alpha == 0 and second.alpha == 0, "empty bar hidden at the level cap")
-- 3. Watch a faction: it comes back
watched = 59; fire("UPDATE_FACTION")
fails(main.alpha == 1, "rep bar back when watching a faction")
-- 4. The game re-shows it: stays hidden when empty
watched = nil; fire("UPDATE_FACTION")
main.alpha = 1; main.hooks.OnShow(main)
fails(main.alpha == 0, "kept hidden when the game shows it again")
-- 5. Modes: always / never / empty
fails(B.CycleMode() == "always", "cycles to always")
watched = 59; B.Apply()
fails(main.alpha == 0, "always hidden, even with a faction watched")
fails(B.CycleMode() == "never", "cycles to game default")
fails(main.alpha == 1, "game default shows it")
watched = nil; B.Apply()
fails(main.alpha == 1, "game default: EZGG leaves it alone")
fails(B.CycleMode() == "empty", "back to hide-when-empty")
fails(main.alpha == 0, "hidden again")

print("test-bars: OK")
