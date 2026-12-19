-- Offline test of ShotTimer.lua (hunter Auto Shot timer) with stubbed WoW APIs.
--   luajit tools/test-shottimer.lua addon/EZGG
local dir = (arg[1] or "addon/EZGG"):gsub("[/\\]+$", "") .. "/"
local handlers, printed = {}, {}
local FP = { db = {} }
function FP:On(ev, fn) handlers[ev] = handlers[ev] or {}; table.insert(handlers[ev], fn); return true end
function FP:Print(m) printed[#printed + 1] = m end
local function fire(ev, ...) for _, fn in ipairs(handlers[ev] or {}) do fn(ev, ...) end end
local function fails(c, m) if not c then print("FAIL: " .. m); os.exit(1) end end

local clock = 100
function GetTime() return clock end
local class = "HUNTER"
function UnitClass() return "Hunter", class end
local castMS = 1780
C_Spell = {
    GetSpellName = function(id) if id == 19434 then return "Aimed Shot" end end,
    GetSpellInfo = function(name) if name == "Aimed Shot" and castMS then return { castTime = castMS } end end,
}
local secretVal = {}
function issecretvalue(v) return v == secretVal end

assert(loadfile(dir .. "ShotTimer.lua"))("EZGG", FP)
local ST = FP.ShotTimer

fails(ST.Config().enabled == false, "off by default, hunters too")
FP.db = { shotTimer = { enabled = true } }
fails(ST.Config().enabled == false, "a hunter who had it on gets it switched off once")
ST.Toggle()
fails(ST.Config().enabled == true, "/ezgg shot turns it back on")
fails(ST.Config().enabled == true, "and it stays on")

-- The phase math: 2.9s swing, 1.78s cast -> safe for the first 1.12s.
local p, left, safe = ST.Phase(0.5, 2.9, 1.78)
fails(p == "aimed" and math.abs(safe - 1.12) < 0.001 and math.abs(left - 2.4) < 0.001, "early in the swing: Aimed Shot is safe")
p = ST.Phase(1.5, 2.9, 1.78)
fails(p == "instant", "late in the swing: instant shots only")
fails(ST.Phase(3.0, 2.9, 1.78) == nil, "after the swing: nothing running")
p = ST.Phase(0.1, 2.9, nil)
fails(p == "instant", "no cast time known: never says Aimed Shot is safe")

-- Cast time, live from the spell (haste included), else measured from your last cast.
fails(math.abs(ST.AimedCast() - 1.78) < 0.001, "cast time from the spell")
castMS = nil
function UnitCastingInfo() return "Aimed Shot", "", 0, 5000, 6370 end
fire("UNIT_SPELLCAST_START", "player")
fails(math.abs(ST.AimedCast() - 1.37) < 0.001, "cast time measured from your last Aimed Shot")

-- Swings: only the ranged slot, and never a secret value.
fire("PLAYER_SWING", 2.9, 0)
fails(ST.Current() == nil, "melee swings ignored")
fire("PLAYER_SWING", secretVal, 2)
fails(ST.Current() == nil, "a secret swing is skipped")
fire("PLAYER_SWING", 2.9, 2)
local s = ST.Current()
fails(s and s.dur == 2.9 and s.start == 100, "ranged swing starts the timer")

-- Off for other classes too, and the toggle.
FP.db = {}
class = "PRIEST"
fails(ST.Config().enabled == false, "off by default for other classes")
ST.Toggle()
fails(ST.Config().enabled == true and printed[#printed]:find("Auto Shot timer on"), "toggle on")

print("OK shottimer")
