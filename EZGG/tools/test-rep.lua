-- Offline test of Rep.lua (reputation recorded automatically) with stubbed WoW APIs.
--   luajit tools/test-rep.lua addon/EZGG
local dir = (arg[1] or "addon/EZGG"):gsub("[/\\]+$", "") .. "/"
local handlers, printed = {}, {}
local FP = { db = {} }
function FP:On(ev, fn) handlers[ev] = handlers[ev] or {}; table.insert(handlers[ev], fn) end
function FP:Print(m) printed[#printed + 1] = m end
function FP:Schedule(_, _, fn) fn() end
local function fire(ev, ...) for _, fn in ipairs(handlers[ev] or {}) do fn(ev, ...) end end
local function fails(c, m) if not c then print("FAIL: " .. m); os.exit(1) end end

local clock, wall = 100, 1797600000
function GetTime() return clock end
function time() return wall end
local combat = false
function InCombatLockdown() return combat end
local target
function UnitGUID(u) if u == "target" then return target end end

local cdb = { npcs = {}, quests = {} }
FP.Collector = { DB = function() return cdb end, IsEnabled = function() return true end }

-- Classic reputation list. "Other" starts collapsed and hides Mistpaw.
-- standing 5 = Friendly (3000-9000), 6 = Honored (9000-21000).
local factions = {
    { name = "Kalimdor", header = true, collapsed = false, id = 1 },
    { name = "Timbermaw Hold", standing = 5, lo = 3000, hi = 9000, value = 4000, id = 576 },
    { name = "Other", header = true, collapsed = true, id = 2 },
    { name = "Mistpaw", standing = 4, lo = 0, hi = 3000, value = 1200, id = 2700, parent = "Other" },
}
local function visible()
    local out, hidden = {}, nil
    for _, f in ipairs(factions) do
        if f.header then hidden = f.collapsed and f.name or nil; out[#out + 1] = f
        elseif not (f.parent and f.parent == hidden) then out[#out + 1] = f end
    end
    return out
end
local headerCalls = 0
function GetNumFactions() return #visible() end
local function info(f)
    return f.name, "", f.standing, f.lo, f.hi, f.value, false, false, f.header == true, f.collapsed == true, false, false, false, f.id
end
function GetFactionInfo(i) local f = visible()[i]; if f then return info(f) end end
function GetFactionInfoByID(id) for _, f in ipairs(factions) do if f.id == id then return info(f) end end end
function ExpandFactionHeader(i) visible()[i].collapsed = false; headerCalls = headerCalls + 1 end
function CollapseFactionHeader(i) visible()[i].collapsed = true; headerCalls = headerCalls + 1 end
local function byName(n) for _, f in ipairs(factions) do if f.name == n then return f end end end

assert(loadfile(dir .. "Rep.lua"))("EZGG", FP)
local R = FP.Rep

-- Login: every faction is read, even the one in a collapsed group, and the group is closed again.
fire("PLAYER_LOGIN")
local f = FP.db.reputation.f
fails(f[576] and f[576].v == 4000 and f[576].s == 5, "Timbermaw read at login")
fails(f[2700] and f[2700].v == 1200, "Mistpaw read from inside a collapsed group")
fails(byName("Other").collapsed == true and headerCalls == 2, "the collapsed group is closed again")
fails(not f[1] and not f[2], "plain headers aren't saved as factions")

-- A Winterfall kill, then the rep change: credited to that mob.
local WINTERFALL = "Creature-0-1-1-1-7440-0000AAAA"
clock = clock + 5
target = WINTERFALL
fire("UNIT_DIED", WINTERFALL)
byName("Timbermaw Hold").value = 4020
clock = clock + 0.3
fire("UPDATE_FACTION")
fails(f[576].v == 4020, "new value saved")
local rep = cdb.npcs[7440] and cdb.npcs[7440].rep and cdb.npcs[7440].rep[576]
fails(rep and rep.n == 1 and rep.sum == 20, "+20 Timbermaw credited to Winterfall (npc 7440)")
fails(cdb.factions[576] == "Timbermaw Hold", "faction name kept for the planner")

-- A second kill through PARTY_KILL.
clock = clock + 10
fire("PARTY_KILL", "Player-1", WINTERFALL)
byName("Timbermaw Hold").value = 4040
fire("UPDATE_FACTION")
fails(cdb.npcs[7440].rep[576].n == 2 and cdb.npcs[7440].rep[576].sum == 40, "second kill counted")

-- Someone else's kill nearby (not your target) isn't yours.
clock = clock + 10
target = nil
fire("UNIT_DIED", "Creature-0-1-1-1-9999-0000BBBB")
byName("Timbermaw Hold").value = 4045
fire("UPDATE_FACTION")
fails(not cdb.npcs[9999], "a death you didn't cause gets no credit")
fails(cdb.npcs[7440].rep[576].n == 2, "and the old kill is too long ago to count")

-- A quest turn-in takes the credit for the rep right after it.
clock = clock + 10
fire("QUEST_TURNED_IN", 93826)
byName("Mistpaw").value = 1450
fire("UPDATE_FACTION")
fails(cdb.quests[93826] and cdb.quests[93826].rep[2700] == 250, "+250 Mistpaw credited to the quest")

-- /ezgg rep: what came in this hour, with rep per kill and standing.
printed = {}
R.Command("")
local all = table.concat(printed, "\n")
fails(all:find("Timbermaw Hold|r +45", 1, true), "Timbermaw total this hour: " .. all)
fails(all:find("about 20 per kill (2 kills)", 1, true), "rep per kill shown")
fails(all:find("Friendly 1045/6000", 1, true), "standing shown")
fails(all:find("Mistpaw|r +250", 1, true), "Mistpaw gain shown")

-- Rep earned while EZGG wasn't running is caught up at the next login, not credited.
local before = cdb.npcs[7440].rep[576].sum
clock = clock + 2
fire("UNIT_DIED", WINTERFALL)
target = WINTERFALL
fire("UNIT_DIED", WINTERFALL)
byName("Timbermaw Hold").value = 5000
R.FullScan()
fails(f[576].v == 5000 and cdb.npcs[7440].rep[576].sum == before, "login catch-up isn't credited to a kill")

-- In combat the full scan waits for the fight to end.
combat = true
fails(R.FullScan() == false and R.pending, "full scan waits in combat")
combat = false
fire("PLAYER_REGEN_ENABLED")
fails(not R.pending, "and runs afterwards")

-- Later clients: C_Reputation tables.
FP.db = {}
GetNumFactions, GetFactionInfo, GetFactionInfoByID = nil, nil, nil
C_Reputation = {
    GetNumFactions = function() return 1 end,
    GetFactionDataByIndex = function() return { factionID = 576, name = "Timbermaw Hold", reaction = 6,
        currentStanding = 9500, currentReactionThreshold = 9000, nextReactionThreshold = 21000 } end,
    GetFactionDataByID = function() return nil end,
}
R.FullScan()
fails(FP.db.reputation.f[576].s == 6 and FP.db.reputation.f[576].v == 9500, "reads C_Reputation tables")

-- No reputation API at all: nothing breaks.
C_Reputation = nil
FP.db = {}
fails(R.Check() == true and next(FP.db.reputation.f) == nil, "no API: nothing recorded, no error")

print("OK rep")
