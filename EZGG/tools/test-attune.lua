-- Offline test of Attune.lua step logic with stubbed WoW APIs.
-- Usage (from EZGG/): luajit tools/test-attune.lua addon/EZGG/Attune.lua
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
chunk("EZGG", FP)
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
local tLines, tKeys, tMeta = A.TrackerLines()
fails(tKeys[1] == "onyxia" and tMeta[1] and tMeta[1].section and tMeta[1].progCur == 14 and tMeta[1].progMax == 16,
    "tracker header returns section band & progress bar metadata (14/16)")
fails(tLines[2] and tLines[2]:find("The Dragon's Eye") and tLines[2]:find("6.6k"),
    "tracker step includes compact inline XP")
fails(tMeta[2] and tMeta[2].rail == "ready" and type(tMeta[2].click) == "function",
    "tracker step includes status rail and click waypoint handler")

-- Horde parallel skulls all show on tracker at once!
faction, level, done, log = "Horde", 56, {}, {}
for _, q in ipairs({ 4903, 4941, 4974, 6566, 6567, 6568, 6569, 6570 }) do done[q] = true end
local skullLines, _, skullMeta = A.TrackerLines()
fails(#skullLines == 4, "Horde Test of Skulls shows header + all 3 parallel drakes on tracker, got " .. #skullLines)
fails(skullMeta[1] and skullMeta[1].sub and skullMeta[1].sub:find("8/14 steps"),
    "Onyxia tracker header has clean 2-line sub summary")
fails(skullMeta[2] and skullMeta[2].questID == 6582,
    "tracker step sets real questID for Shift/Ctrl-click (" .. tostring(skullMeta[2] and skullMeta[2].questID) .. ")")

-- Dungeon Set 2 (Tier 0.5), Molten Core (7848), and Blackwing Lair (7761) chains
fails(#A.LIST == 4, "A.LIST includes Onyxia, Tier 0.5, Molten Core, and Blackwing Lair, got " .. #A.LIST)
local t05, mc, bwl = A.LIST[2], A.LIST[3], A.LIST[4]
fails(t05.key == "t05" and mc.key == "mc" and bwl.key == "bwl", "Tier 0.5, MC, and BWL keys present")

faction, level, done, log = "Horde", 60, {}, {}
local t05Done, t05Total, t05Next = A.Summary(t05)
fails(t05Done == 0 and t05Total == 29 and t05Next and t05Next.title:find("An Earnest Proposition", 1, true) and t05Next.state == "ready",
    "Tier 0.5 chain has 29 steps and starts ready at level 60 (got total=" .. tostring(t05Total) .. ")")
done[8914] = true -- Horde Hunter An Earnest Proposition
local t05Done2, _, t05Next2 = A.Summary(t05)
fails(t05Done2 == 1 and t05Next2 and t05Next2.quests[1] == 8923,
    "Completing Horde Hunter An Earnest Proposition (8914) advances Tier 0.5 to A Supernatural Device (8923)")

faction, level, done, log = "Horde", 55, {}, {}
local mcDone, mcTotal, mcNext = A.Summary(mc)
fails(mcDone == 0 and mcTotal == 1 and mcNext and mcNext.quests[1] == 7848 and mcNext.state == "ready",
    "MC attunement (7848) ready at level 55")
local bwlDone, bwlTotal, bwlNext = A.Summary(bwl)
fails(bwlDone == 0 and bwlTotal == 1 and bwlNext and bwlNext.quests[1] == 7761 and bwlNext.state == "ready",
    "BWL attunement (7761) ready at level 55")

-- Multi-chain tracking + TrackedQuestRoles de-dup
FP.db.attune = { onyxia = true, t05 = true, mc = true, bwl = true }
log[7848] = true
local allLines, allKeys, allMeta = A.TrackerLines()
local foundT05, foundMC, foundBWL = false, false, false
for _, k in pairs(allKeys) do
    if k == "t05" then foundT05 = true end
    if k == "mc" then foundMC = true end
    if k == "bwl" then foundBWL = true end
end
fails(foundT05 and foundMC and foundBWL, "TrackerLines includes Tier 0.5, MC, and BWL when tracked")
local roles = A.TrackedQuestRoles()
fails(roles[4903] == "Onyxia's Lair" and roles[8914] == "Dungeon Set 2 (Tier 0.5)" and roles[7848] == "Molten Core" and roles[7761] == "Blackwing Lair",
    "TrackedQuestRoles maps Onyxia, Tier 0.5, MC, and BWL quest IDs for Zone Quest de-dup")

-- Upcoming raids (MC / BWL) hidden from VisibleList by default until player opts in (Onyxia + Tier 0.5 always visible!)
fails(#A.VisibleList() == 2 and A.VisibleList()[1].key == "onyxia" and A.VisibleList()[2].key == "t05",
    "VisibleList shows Onyxia & Tier 0.5 and hides unreleased MC & BWL by default")
FP.db.attuneShowUpcoming = true
fails(#A.VisibleList() == 4, "VisibleList shows all 4 chains when attuneShowUpcoming is enabled")
FP.db.attuneShowUpcoming = nil

-- Tier 0.5 live step (feeds the Dungeons set tracker): "ready" means not picked up yet.
FP.db.attune = {}
faction, level, done, log = "Horde", 60, {}, {}
local objDone = false
C_QuestLog.GetQuestObjectives = function() return { { text = "Venom Sample", finished = objDone } } end
local st = A.ActiveT05Step()
fails(st and st.phase == "pickup" and st.dest == st.step.where and st.questID == nil,
    "unaccepted Tier 0.5 step is a pickup at its giver, no guessed class-variant quest ID")
fails(not A.T05QuestInLog(), "no Tier 0.5 quest in the log")
log[8916] = true
st = A.ActiveT05Step()
fails(st.phase == "objectives" and st.questID == 8916 and st.progress and st.progress:find("Venom Sample", 1, true)
    and st.dest == st.step.farm, "accepted step: objectives phase, real quest ID, progress, farm zone")
fails(A.T05QuestInLog(), "Tier 0.5 quest in the log (quest-ID fallback)")
objDone = true
st = A.ActiveT05Step()
fails(st.phase == "turnin" and st.dest == st.step.where, "complete step: turn in at Mokvar")
-- Quest-log scan path (C_QuestLog.GetInfo)
C_QuestLog.GetNumQuestLogEntries = function() return 2 end
C_QuestLog.GetInfo = function(i) return i == 1 and { isHeader = true } or { questID = 8916 } end
fails(A.T05QuestInLog(), "Tier 0.5 quest found by the quest-log scan")
C_QuestLog.GetInfo = function(i) return i == 1 and { isHeader = true } or { questID = 4903 } end
fails(not A.T05QuestInLog(), "non-Tier 0.5 quest isn't counted")
C_QuestLog.GetNumQuestLogEntries, C_QuestLog.GetInfo = nil, nil

for _, l in ipairs(tLines) do print("TRACKER", l) end
print("OK")
