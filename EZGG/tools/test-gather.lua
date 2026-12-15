-- Offline test of Gather.lua (gathering alerts) with stubbed WoW APIs.
--   luajit tools/test-gather.lua addon/EZGG
local dir = (arg[1] or "addon/EZGG") .. "/"
local handlers, printed, alerts, sounds = {}, {}, {}, 0
local FP = { db = { screenAlert = true, sound = true } }
function FP:On(ev, fn) handlers[ev] = handlers[ev] or {}; table.insert(handlers[ev], fn) end
function FP:Print(m) printed[#printed + 1] = m end
function FP.ScreenAlert(m) alerts[#alerts + 1] = m end
local function fire(ev) for _, fn in ipairs(handlers[ev] or {}) do fn(ev) end end
local function fails(c, m) if not c then print("FAIL: " .. m); os.exit(1) end end

local clock = 100
function GetTime() return clock end
SOUNDKIT = { MAP_PING = 1 }
function PlaySound() sounds = sounds + 1 end

-- Professions: Herbalism 120 and Skinning 200 (Mining not learned)
local profs = { { 182, 120 }, { 393, 200 } }
function GetProfessions() return 1, 2, nil, nil, nil, nil end
function GetProfessionInfo(i)
    local p = profs[i]
    if not p then return nil end
    return "Prof" .. p[1], nil, p[2], 300, nil, nil, p[1], 0
end

-- Soft-interact slot
local soft
function UnitExists(u) return u == "softinteract" and soft ~= nil end
function UnitGUID() return soft and soft.guid end
function UnitName() return soft and soft.name end
function UnitIsDead() return soft and soft.dead or false end
function UnitLevel() return soft and soft.level end
C_TooltipInfo = { GetUnit = function()
    local lines = { { leftText = soft and soft.name } }
    if soft and soft.tip then lines[#lines + 1] = { leftText = soft.tip } end
    return { lines = lines }
end }
local cvars = { SoftTargetInteract = "0" }
C_CVar = { GetCVar = function(k) return cvars[k] end, SetCVar = function(k, v) cvars[k] = v; return true end }
function InCombatLockdown() return false end

assert(loadfile(dir .. "Gather.lua"))("EZGG", FP)
local G = FP.Gather

local function obj(name, id, spawn) return { guid = string.format("GameObject-0-1-0-1-%d-%s", id, spawn or "0000ABCD"), name = name } end
local function corpse(name, level, tip, spawn)
    return { guid = "Creature-0-1-0-1-3254-" .. (spawn or "0000AAAA"), name = name, dead = true, level = level, tip = tip }
end
local function step(s) soft = s; clock = clock + 1; fire("PLAYER_SOFT_INTERACT_CHANGED") end

-- 1. Node table and guesses
fails(G.NodeInfo("Peacebloom").prof == 182 and G.NodeInfo("Liferoot").skill == 150, "herb entries")
fails(G.NodeInfo("Mithril Deposit").prof == 186 and G.NodeInfo("Mithril Deposit").skill == 175, "ore entries")
fails(G.NodeInfo("Strange Forever Vein").prof == 186 and G.NodeInfo("Strange Forever Vein").skill == nil, "unknown veins guessed as Mining")
fails(G.NodeInfo("Wanted Poster") == nil, "other objects aren't nodes")
local sk = G.Skills()
fails(sk[182] == 120 and sk[393] == 200 and sk[186] == nil, "reads gathering skills")
fails(G.SkinSkill(5) == 1 and G.SkinSkill(15) == 50 and G.SkinSkill(20) == 100 and G.SkinSkill(60) == 300, "skinning skill by level")
fails(G.Color(120, 115) == "|cffff8040" and G.Color(120, 85) == "|cffffff00" and G.Color(120, 50) == "|cff40c040" and G.Color(120, 1) == "|cff9d9d9d", "difficulty colours")

-- 2. An herb you can pick: pop-up, sound, once per node
step(obj("Wild Steelbloom", 1623))
fails(#alerts == 1 and alerts[1]:find("Herb: ", 1, true) and alerts[1]:find("|cffff8040Wild Steelbloom", 1, true),
    "Wild Steelbloom (115) alert in orange at 120, got " .. tostring(alerts[1]))
fails(sounds == 1, "dings once")
step(nil); step(obj("Wild Steelbloom", 1623))
fails(#alerts == 1, "same node doesn't alert twice")
fails(#printed == 0, "no chat line by default")

-- 3. Skill rules
alerts, sounds = {}, 0
G.Config().chat = true
local function reset() alerts = {}; printed = {}; clock = clock + 500 end
reset(); step(obj("Kingsblood", 1624, "0000BEEF"))
fails(#alerts == 0, "Kingsblood needs 125: no alert at 120")
reset(); step(obj("Stranglekelp", 2045, "0000BEE1"))
fails(#alerts == 1 and alerts[1]:find("|cffffff00Stranglekelp", 1, true), "Stranglekelp (85) is yellow at 120: " .. tostring(alerts[1]))
fails(#printed == 1, "chat line when asked for")
G.Config().chat = false
reset(); step(obj("Copper Vein", 1731, "0000C001"))
fails(#alerts == 0, "no Mining, no ore alert")
reset(); step(obj("Wanted Poster", 1000, "0000C002"))
fails(#alerts == 0, "other objects stay quiet")

-- 4. Turned off
G.Config().herbs = false
reset(); step(obj("Silverleaf", 1617, "0000D001"))
fails(#alerts == 0, "herb alerts off")
G.Config().herbs = true
reset(); step(obj("Silverleaf", 1617, "0000D002"))
fails(#alerts == 1 and alerts[1]:find("Silverleaf", 1, true), "herb alerts back on")

-- 5. Skinnable corpses
reset(); step(corpse("Plainstrider", 8, "Skinnable", "0000E001"))
fails(#alerts == 1 and alerts[1]:find("Skinnable: ", 1, true) and alerts[1]:find("Plainstrider", 1, true), "skinnable corpse alert: " .. tostring(alerts[1]))
reset(); step(corpse("Devilsaur", 52, "Skinnable", "0000E002"))
fails(#alerts == 0, "level 52 needs 260 skinning: no alert at 200")
reset(); step(corpse("Wolf", 12, nil, "0000E003"))
fails(#alerts == 0, "corpse without Skinnable stays quiet")
reset(); step({ guid = "Creature-0-1-0-1-3254-0000E004", name = "Live Boar", dead = false, level = 5, tip = "Skinnable" })
fails(#alerts == 0, "living mobs never alert")
reset(); step(corpse("Bloodpetal", 30, "Requires Herbalism", "0000E005"))
fails(#alerts == 1 and alerts[1]:find("Herb: ", 1, true), "herb corpse uses Herbalism: " .. tostring(alerts[1]))
G.Config().skin = false
reset(); step(corpse("Plainstrider", 8, "Skinnable", "0000E006"))
fails(#alerts == 0, "skinning alerts off")
G.Config().skin = true

-- 6. Hidden GUID (Midnight): name-based cooldown
reset(); step({ name = "Mageroyal" })
fails(#alerts == 1, "hidden-GUID node alerts")
clock = clock + 5; step(nil); step({ name = "Mageroyal" })
fails(#alerts == 1, "hidden-GUID node debounced")

-- 6b. World objects aren't units: UnitExists says no for a herb the game still names
local realExists = UnitExists
UnitExists = function() return false end
reset(); step(obj("Earthroot", 1619, "0000A101"))
fails(#alerts == 1 and alerts[1]:find("Earthroot", 1, true), "herb alerts even when UnitExists is false for objects")
UnitExists = realExists

-- 6c. No name from the game: the collector's saved name for that object ID, GUID from the event
FP.Collector = { DB = function() return { objects = { [576179] = { n = "Peacebloom", k = "herb" } } } end }
local realGUID = UnitGUID
UnitGUID = function() return nil end
reset(); soft = { name = nil }; clock = clock + 1
for _, fn in ipairs(handlers.PLAYER_SOFT_INTERACT_CHANGED) do fn("PLAYER_SOFT_INTERACT_CHANGED", nil, "GameObject-0-1-0-1-576179-0000A102") end
fails(#alerts == 1 and alerts[1]:find("Peacebloom", 1, true), "unnamed node named from collected data via the event GUID: " .. tostring(alerts[1]))
UnitGUID = realGUID
FP.Collector = nil

-- 7. A quest pickup gets the quest alert instead
FP.QuestMarks = { MatchObject = function(id, name) return id == 1618 and { {} } or nil end }
reset(); step(obj("Peacebloom", 1618, "0000F001"))
fails(#alerts == 0, "quest pickup node left to the quest alert")
FP.QuestMarks = nil

-- 8. No gathering profession: nothing
profs = { { 164, 200 } }
reset(); step(obj("Silverleaf", 1617, "0000F002"))
fails(#alerts == 0, "no Herbalism, no herb alert")
profs = { { 182, 120 }, { 393, 200 } }

-- 9. Soft-Interact setup and the login tip
printed = {}
fire("PLAYER_LOGIN")
fails(#printed == 1 and printed[1]:find("/ezgg gather setup", 1, true), "login tip for a gatherer with Soft-Interact off")
printed = {}
fire("PLAYER_LOGIN")
fails(#printed == 0, "tip shows once")
fails(not G.SoftInteractOn(), "Soft-Interact starts off")
G.Setup()
fails(G.SoftInteractOn() and cvars.SoftTargetInteractArc == "2" and cvars.SoftTargetIconGameObject == "1", "setup turns it on")
G.SoftInteractOff()
fails(not G.SoftInteractOn(), "and off again")
printed = {}
G.Status()
fails(printed[1]:find("Herbalism 120", 1, true) and printed[1]:find("Skinning 200", 1, true), "status lists your gathering skills: " .. tostring(printed[1]))

print("OK test-gather")
