-- Offline test of Attune.lua step logic with stubbed WoW APIs.
-- Usage (from ForeverPlanner/): luajit tools/test-attune.lua addon/ForeverPlanner/Attune.lua
local path = arg[1]
local FP = { db = {} }
function FP:On() end
function FP:Print(m) print("PRINT", m) end
local done, log, level, faction = {}, {}, 47, "Horde"
C_QuestLog = {
    IsQuestFlaggedCompleted = function(id) return done[id] or false end,
    GetLogIndexForQuestID = function(id) return log[id] and 1 or nil end,
    GetQuestObjectives = function(id) return { { text = "5/20 Black Dragonspawn Eye", finished = false } } end,
}
function UnitLevel() return level end
function UnitFactionGroup() return faction end
local chunk = assert(loadfile(path))
chunk("ForeverPlanner", FP)
local A = FP.Attune
local att = A.LIST[1]

local function show(label)
    local d, t, nxt, steps = A.Summary(att)
    local states = {}
    for _, e in ipairs(steps) do states[#states + 1] = e.quests[1] .. "=" .. e.state end
    print(string.format("%-34s %d/%d next=%s  %s", label, d, t, nxt and nxt.title or "-", table.concat(states, " ")))
    return steps
end
local function fails(cond, msg) if not cond then print("FAIL: " .. msg); os.exit(1) end end
local function stateOf(steps, q) for _, e in ipairs(steps) do if e.quests[1] == q then return e.state end end end

local s = show("Horde lvl 47, nothing done")
fails(stateOf(s, 4903) == "level", "first step should wait for level 55")
fails(stateOf(s, 4941) == "later", "second step should be later")

level = 55
s = show("Horde lvl 55")
fails(stateOf(s, 4903) == "ready", "first step ready at 55")

for _, q in ipairs({ 4903, 4941, 4974, 6566, 6567, 6568, 6569 }) do done[q] = true end
log[6570] = true
s = show("Horde mid-chain, Emberstrife in log")
fails(stateOf(s, 6570) == "active", "6570 active")
fails(stateOf(s, 6582) == "later", "skulls wait for Emberstrife")

done[6570] = true; log[6570] = nil
s = show("Horde skulls open")
fails(stateOf(s, 6582) == "ready" and stateOf(s, 6583) == "ready" and stateOf(s, 6584) == "ready", "all three skulls ready together")
fails(stateOf(s, 6585) == "later", "Axtroz waits")

done[6583] = true; done[6584] = true
s = show("Horde two skulls done")
fails(stateOf(s, 6582) == "ready", "Scryer still ready")
fails(stateOf(s, 6585) == "later", "Axtroz waits for Scryer")

done[6582] = true
s = show("Horde three skulls done")
fails(stateOf(s, 6585) == "ready", "Axtroz ready")

for _, q in ipairs({ 6585, 6601, 6602 }) do done[q] = true end
s = show("Horde finished")
local d, t = A.Summary(att)
fails(d == t, "all done")

faction, level, done, log = "Alliance", 50, {}, {}
for _, q in ipairs({ 4182, 4183, 4184, 4185, 4186, 4223, 4224, 4241, 4242, 4264, 4282, 4322, 6402 }) do done[q] = true end
done[99435] = true   -- the retry version of The Great Masquerade
s = show("Alliance, masquerade via retry")
fails(stateOf(s, 6403) == "done", "either masquerade quest completes the step")
fails(stateOf(s, 6501) == "ready", "Dragon's Eye next")

FP.db.attune = { onyxia = true }
for _, l in ipairs(A.TrackerLines()) do print("TRACKER", l) end
print("OK")
