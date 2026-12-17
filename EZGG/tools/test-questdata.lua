-- Offline test of EZGG's own quest database: tools/build-questdata.lua, the shipped
-- QuestData.lua, and the QuestDB.lua lookups.
--   luajit tools/test-questdata.lua addon/EZGG
local dir = (arg[1] or "addon/EZGG") .. "/"
local root = (arg[0] or ""):match("^(.-)tools[/\\][^/\\]+$") or ""   -- repo root, from this script's path
local function fails(c, m) if not c then print("FAIL: " .. m); os.exit(1) end end
local tmp = os.getenv("TEMP") or os.getenv("TMPDIR") or "."

-- 1. Build from a fake SavedVariables file
local sv = tmp .. "/ezgg-test-sv.lua"
local out = tmp .. "/ezgg-test-questdata.lua"
local f = assert(io.open(sv, "wb"))
f:write([[
EZGGCollectedDB = {
    meta = { build = "1.60.1", buildNum = "71427" },
    maps = { [2482] = { name = "Mount Hyjal" }, [1427] = { name = "Searing Gorge" } },
    npcs = {
        [244425] = { n = "Huntmaster \"Ash\" Vell", fg = "Horde" },
        [256978] = { n = "Ranger Taluun", fg = "Alliance" },
        [3]      = { n = "Neutral Giver", fg = "Neutral" },
    },
    objects = { [153454] = { n = "Wanted Poster" } },
    quests = {
        [91696] = { t = "Open Season", minLvlSeen = 59, cls = { HUNTER = true }, races = { Orc = true }, fac = { Horde = true },
                    s = { kind = "npc", id = 244425, map = 2482, x = 31.6, y = 58.7234 },
                    e = { kind = "npc", id = 256978, map = 2482, x = 20.62, y = 71.59 } },
        [5002]  = { t = "Caught!", lvl = 50, s = { kind = "obj", id = 153454, map = 1427, x = 40, y = 41 } },
        [5003]  = { t = "Instance Only", s = { act = "raid", inst = 2981 } },
        [5004]  = { t = "Bad Spot", s = { kind = "npc", id = 1, map = 1427, x = 0, y = 0 } },
        [5005]  = { s = { kind = "npc", id = 2, map = 1427, x = 10, y = 10 } },
        [5006]  = { t = "Neutral Errand", fac = { Horde = true }, s = { kind = "npc", id = 3, map = 1427, x = 20, y = 20 } },
    },
}
]])
f:close()
arg = { sv, out }
dofile(root .. "tools/build-questdata.lua")

local text = assert(io.open(out, "rb")):read("*a")
fails(not text:find("HUNTER") and not text:find("Orc") and not text:find("Horde"), "no class, race or faction data shipped")
fails(text:find('sides = {', 1, true), "giver sides table shipped")
local FP = {}
assert(loadfile(out))("EZGG", FP)
local D = FP.QuestData
fails(D and D.quests[91696] and D.quests[5002], "quests with a giver or turn-in are built")
fails(not D.quests[5003] and not D.quests[5004] and not D.quests[5005], "instance-only, bad spots and untitled quests skipped")
fails(D.quests[91696][4][5] == 58.72, "coordinates rounded to 2 decimals")
fails(D.npcs[244425] == 'Huntmaster "Ash" Vell', "names with quotes survive")
fails(D.quests[5002][4][1] == "o" and D.objects[153454] == "Wanted Poster", "object starters keep their kind and name")
fails(D.sides[244425] == "H", "a Horde giver (the NPC's own side) is marked H")
fails(D.sides[256978] == nil, "turn-in NPCs don't need a side")
fails(D.sides[3] == nil, "neutral givers have no side, even when only Horde characters saw the quest")

-- 2. Lookups
_G.C_Map = nil
assert(loadfile(dir .. "QuestDB.lua"))("EZGG", FP)
local Q = FP.QuestDB
local q = Q.Quest(91696)
fails(q.title == "Open Season" and q.level == nil and q.seenAt == 59, "quest fields")
fails(q.start.name == 'Huntmaster "Ash" Vell' and q.turnIn.name == "Ranger Taluun" and q.turnIn.zone == "Mount Hyjal",
    "start and turn-in with names and zone (map name from the data when the client has none)")
fails(Q.TurnIn(5002) == nil and Q.Start(5002).kind == "object" and Q.Quest(1) == nil and Q.Count() == 3, "missing parts are nil")
fails(Q.Side(244425) == "Horde" and Q.Side(3) == nil and Q.Side(nil) == nil, "Side lookup")
local seen = 0
for _ in Q.Each() do seen = seen + 1 end
fails(seen == 3, "Each walks every quest")
os.remove(sv); os.remove(out)

-- 3. The shipped file: every entry well formed, names for every place
local FP2 = {}
assert(loadfile(dir .. "QuestData.lua"))("EZGG", FP2)
local S = FP2.QuestData
local n = 0
for qid, e in pairs(S.quests) do
    n = n + 1
    fails(type(qid) == "number" and type(e[1]) == "string" and e[1] ~= "", "quest " .. tostring(qid) .. " has a title")
    fails(e[4] or e[5], "quest " .. qid .. " has a giver or a turn-in")
    for i = 4, 5 do
        local p = e[i]
        if p then
            fails((p[1] == "n" or p[1] == "o") and type(p[2]) == "number" and type(p[3]) == "number", "quest " .. qid .. " place shape")
            fails(p[4] > 0 and p[4] <= 100 and p[5] > 0 and p[5] <= 100, "quest " .. qid .. " coordinates in range")
            fails((p[1] == "o" and S.objects or S.npcs)[p[2]], "quest " .. qid .. " place has a name")
            fails(S.maps[p[3]], "quest " .. qid .. " map has a name")
        end
    end
end
fails(n >= 200, "shipped data has the collected quests, got " .. n)
for id, side in pairs(S.sides or {}) do
    fails(S.npcs[id] and (side == "H" or side == "A"), "giver side " .. id .. " is H or A for a known NPC")
end

print("OK questdata (" .. n .. " shipped quests)")
