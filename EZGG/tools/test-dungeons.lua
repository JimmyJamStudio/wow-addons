-- Offline test of Dungeons.lua + DungeonData.lua (all 28 Classic + Forever dungeons).
--   luajit tools/test-dungeons.lua addon/EZGG
local argPath = arg[1] or "addon/EZGG"
local dir = argPath:match("%.lua$") and argPath:match("^(.*)[/\\][^/\\]+$") or argPath
local path = argPath:match("%.lua$") and argPath or (dir .. "/Dungeons.lua")
local FP = { db = {} }
function FP:On() return true end
local printed = {}
function FP:Print(m) printed[#printed + 1] = m end
function FP:Schedule(_, _, fn) fn() end
local function fails(c, m) if not c then print("FAIL: " .. m); os.exit(1) end end

local faction, level, pClass = "Horde", 46, "HUNTER"
local done, inlog, objs = {}, {}, {}
function UnitFactionGroup() return faction end
function UnitLevel() return level end
function UnitClass() return pClass, pClass end
C_QuestLog = {
    IsQuestFlaggedCompleted = function(id) return done[id] or false end,
    GetLogIndexForQuestID = function(id) return inlog[id] and 1 or nil end,
    GetQuestObjectives = function(id) return objs[id] or {} end,
}

local waypoints = {}
TomTom = {
    AddWaypoint = function(_, map, x, y, opts)
        waypoints[#waypoints + 1] = { map = map, x = x, y = y, title = opts and opts.title }
    end,
}

assert(loadfile(path))("EZGG", FP)
local dataChunk = loadfile(dir .. "/DungeonData.lua")
assert(dataChunk, "DungeonData.lua must load cleanly")
dataChunk("EZGG", FP)
local D = FP.Dungeons
local function findDungeon(key)
    for _, dg in ipairs(D.LIST) do if dg.key == key then return dg end end
end
local mara = findDungeon("maraudon")
fails(mara and mara.key == "maraudon", "Maraudon is registered")

-- 1. Level 46 Horde, nothing done: 10 quests (6 Shared + 4 Horde), Alliance quests excluded.
local s = D.Summary(mara)
fails(s.total == 10, "Horde sees 10 Maraudon quests (6 shared + 4 Horde), got " .. s.total)
-- Outside pickups ready right now: 7067, 7028, 7044, 7068, 7029, 96776, 7064 = 7 (93404 needs prereq 93594, 7046 needs 7044, 7066 is inside)
fails(s.ready == 7, "7 outside Horde pickups ready at lvl 46, got " .. s.ready)
fails(s.prereq == 2, "2 quests gated by prerequisites (Scepter + Rot and Regret), got " .. s.prereq)
fails(s.inside == 1, "1 inside pickup ready (Seed of Life), got " .. s.inside)
-- 7 ready outside quests + 1 ready prereq step (Strange Pylons; Legends 7044 deduplicated) = 8 arrows
fails(s.readyArrows == 8, "readyArrows includes ready prereq step Strange Pylons without duplicating Legends (8), got " .. tostring(s.readyArrows))
local n0 = D.WaypointAllReady(mara)
fails(n0 == 8 and #waypoints == 8, "WaypointAllReady sets 8 arrows including Strange Pylons prereq, got " .. n0)
local hasPylons, hasCaveEntrance = false, false
for _, wp in ipairs(waypoints) do
    if wp.title and wp.title:find("Strange Pylons") then hasPylons = true end
    if wp.title and wp.title:find("Legends of Maraudon") and math.abs(wp.x - 0.291) < 0.001 and math.abs(wp.y - 0.626) < 0.001 then
        hasCaveEntrance = true
    end
end
fails(hasPylons, "WaypointAllReady includes Strange Pylons prereq arrow")
fails(hasCaveEntrance, "Legends of Maraudon points to Maraudon stone cave gate (29.1, 62.6)")
waypoints = {}

-- 2. DisplayRows attaches prerequisite step chains under gated quests, auto-hiding completed steps.
local rows0 = D.DisplayRows(mara, false, false)
-- 10 parents + 1 prereq under Scepter (7044) + 7 prereqs under Rot and Regret (92914..93594) = 18 rows
fails(#rows0 == 18, "DisplayRows attaches 8 prereq steps (1 Scepter + 7 Rot and Regret), got " .. #rows0)
local rotIdx
for i, r in ipairs(rows0) do
    if r.id == 93404 and not r.isPrereqStep then rotIdx = i end
end
fails(rotIdx and rows0[rotIdx + 1].isPrereqStep and rows0[rotIdx + 1].id == 92914 and rows0[rotIdx + 1].state == "ready",
    "Rot and Regret step 1 (Strange Pylons) attached immediately below as ready")
fails(rows0[rotIdx + 2].isPrereqStep and rows0[rotIdx + 2].id == 96010 and rows0[rotIdx + 2].state == "later",
    "Rot and Regret step 2 (Fragments of the Pylons) shown as 'later'")

-- Completing step 1 auto-hides step 1 and promotes step 2 to ready.
done[92914] = true
local rows1 = D.DisplayRows(mara, false, false)
fails(#rows1 == 17, "completing Strange Pylons auto-hides step 1 (17 rows left), got " .. #rows1)
local rotIdx1
for i, r in ipairs(rows1) do
    if r.id == 93404 and not r.isPrereqStep then rotIdx1 = i end
end
fails(rotIdx1 and rows1[rotIdx1 + 1].id == 96010 and rows1[rotIdx1 + 1].state == "ready",
    "step 2 (Fragments of the Pylons) promoted to ready after step 1 completes")
done[92914] = nil

-- 3. Show all factions includes the 3 Alliance-specific quests marked 'other'.
local allFactions = D.Quests(mara, true)
fails(#allFactions == 13, "all factions list has 13 total Maraudon quests")
local otherCount = 0
for _, q in ipairs(allFactions) do if q.state == "other" then otherCount = otherCount + 1 end end
fails(otherCount == 3, "3 Alliance quests marked 'other' for Horde player")

-- 4. Complete prereq Word of the Woods (93594), grab Shadowshard Fragments (7068), finish Legends (7044):
done[93594] = true
done[7044] = true
inlog[7068] = true
objs[7068] = { { text = "Shadowshard Fragment: 4/10", finished = false } }
local s2 = D.Summary(mara)
fails(s2.done == 1, "1 done (Legends of Maraudon)")
fails(s2.active == 1, "1 active (Shadowshard Fragments)")
fails(s2.inside == 2, "2 inside quests now unlocked (Scepter + Seed of Life)")
fails(s2.ready == 6, "6 outside pickups left (Rot and Regret unlocked, Legends done, Shadowshard in log)")

-- All prereq rows disappear once prereqs are met; hideDone hides completed main quests.
local rowsUnlocked = D.DisplayRows(mara, false, false)
fails(#rowsUnlocked == 10, "all prereq sub-rows hidden once prereqs complete (10 rows), got " .. #rowsUnlocked)
local rowsHideDone = D.DisplayRows(mara, false, true)
fails(#rowsHideDone == 9, "hideDone hides completed main quests (9 rows), got " .. #rowsHideDone)

-- 5. WaypointAllReady drops TomTom arrows for all 6 remaining outside pickups.
local n = D.WaypointAllReady(mara)
fails(n == 6 and #waypoints == 6, "WaypointAllReady sets 6 TomTom arrows")

local itemCounts = {}
function GetItemCount(id) return itemCounts[id] or 0 end

-- 6. HUD Tracker lines show remaining pickups + clickable metadata + usable quest item buttons when pinned.
inlog[7029] = true
itemCounts[17696] = 1 -- Filled Cerulean Vial in bags
D.SetTracked("maraudon", true)
local tlines, tkeys, tmeta = D.TrackerLines()
fails(#tlines >= 4 and tkeys[1] == "maraudon" and tlines[1]:find("Maraudon"), "tracker lines include Maraudon header & pickups")
fails(tmeta[1] and type(tmeta[1].click) == "function", "tracker dungeon header is clickable to open dungeon list")
fails(tmeta[2] and type(tmeta[2].click) == "function" and type(tmeta[2].rightClick) == "function",
    "tracker quest line has click (waypoint) and right-click (open dungeon list)")
local foundVial, foundTurnIn = false, false
for i, m in pairs(tmeta) do
    if m.questID == 7029 and m.useItem == 17696 then
        foundVial = true
        if m.tipBody and m.tipBody:find("Return to") and m.tipBody:find("Vark Battlescar") then foundTurnIn = true end
    end
end
fails(foundVial, "active Vyletongue Corruption attaches clickable Filled Cerulean Vial (17696)")
fails(foundTurnIn, "active Vyletongue Corruption tooltip shows 'Return to Vark Battlescar'")
-- Completing all objectives flips tracker line to emerald 'done' rail + 'Turn in: Keeper Remulos' and clicks navigate to Moonglade (1450).
inlog[7066] = true
objs[7066] = { { text = "Seed of Life: 1/1", finished = true } }
local tlTurn, _, tmTurn = D.TrackerLines()
local seedTurnIn = false
for i, line in ipairs(tlTurn) do
    if line:find("Seed of Life") and tmTurn[i] and tmTurn[i].rail == "done" and tmTurn[i].sub and tmTurn[i].sub:find("Turn in:") and tmTurn[i].sub:find("Keeper Remulos") then
        seedTurnIn = true
        local wb = #waypoints
        tmTurn[i].click()
        fails(#waypoints == wb + 1 and waypoints[#waypoints].map == 1450, "clicking Seed of Life turn-in navigates to Moonglade (1450)")
    end
end
fails(seedTurnIn, "completed Seed of Life flips to emerald done rail + 'Turn in: Keeper Remulos'")
inlog[7066] = nil
objs[7066] = nil
inlog[7029] = nil
itemCounts[17696] = nil
local wpBefore = #waypoints
tmeta[2].click()
fails(#waypoints == wpBefore + 1, "clicking a tracker quest pickup line sets a TomTom arrow")

-- Verify Legends of Maraudon (7044) is never duplicated as a 'Pre:' row when already in the main tracker list.
done[7044] = nil
inlog[7044] = true
local tlDup = D.TrackerLines()
local legendsCount = 0
for _, line in ipairs(tlDup) do if line:find("Legends of Maraudon") then legendsCount = legendsCount + 1 end end
fails(legendsCount == 1, "Legends of Maraudon shown once on tracker (not duplicated under Scepter prereq), got " .. legendsCount)
inlog[7044] = nil
done[7044] = true

-- 7. Alliance at level 42: sees 9 quests (6 Shared + 3 Alliance); lvl 45 quests gated by level.
faction, level = "Alliance", 42
done, inlog = {}, {}
local sA = D.Summary(mara)
fails(sA.total == 9, "Alliance sees 9 Maraudon quests (6 shared + 3 Alliance)")
local lvlGated = 0
for _, q in ipairs(sA.list) do if q.state == "level" then lvlGated = lvlGated + 1 end end
fails(lvlGated == 2, "2 level-45 quests gated at level 42 (Corruption + Seed of Life)")

-- 8. Sunken Temple: Horde lvl 50 Hunter sees 5 Shared + 1 Horde + 1 Hunter class quest = 7 quests.
local st = findDungeon("sunkentemple")
fails(st and st.key == "sunkentemple", "Sunken Temple is registered")
faction, level, pClass = "Horde", 50, "HUNTER"
done, inlog = {}, {}
local sST = D.Summary(st)
fails(sST.total == 7, "Horde Hunter sees 7 Sunken Temple quests (5 shared + 1 Horde + Hunter class), got " .. sST.total)
local hasGreenDrake, hasVoodoo = false, false
for _, q in ipairs(sST.list) do
    if q.id == 8232 then hasGreenDrake = true end
    if q.id == 8425 then hasVoodoo = true end
end
fails(hasGreenDrake and not hasVoodoo, "Hunter sees The Green Drake (8232) and NOT Warrior's Voodoo Feathers (8425)")

-- Skipping optional breadcrumb (8151 The Hunter's Charm) when already on Courser Antlers (8153) auto-hides step 1!
inlog[8153] = true
local stRows = D.DisplayRows(st, false, false)
local sawCharm, sawAntlers = false, false
for _, r in ipairs(stRows) do
    if r.id == 8151 then sawCharm = true end
    if r.id == 8153 and r.state == "active" then sawAntlers = true end
end
fails(not sawCharm and sawAntlers, "breadcrumb The Hunter's Charm auto-skips once Courser Antlers is in log")

-- Shared prerequisite (The Stone Circle 3444, required by both Into the Depths & Secret of the Circle) appears only ONCE on tracker!
inlog[3444] = true
D.SetTracked("sunkentemple", true)
local _, _, stTrack = D.TrackerLines()
local stoneCount = 0
for _, row in pairs(stTrack) do if row.questID == 3444 then stoneCount = stoneCount + 1 end end
fails(stoneCount == 1, "shared prereq The Stone Circle appears once on tracker (not twice), got " .. stoneCount)
D.SetTracked("sunkentemple", false)
inlog[3444] = nil

-- 8b. Quest XP lookup, level scaling, and tracker display
faction, level, pClass = "Horde", 50, "HUNTER"
fails(D.QuestXP(3528, 50) == 7900, "The God Hakkar gives full 7900 XP at level 50")
fails(D.QuestXP(8232, 50) == 6350, "The Green Drake gives full 6350 XP at level 50")
fails(D.QuestXP(7068, 50) == 1380, "Shadowshard Fragments (qLvl 42) scales to 40% (1380 XP) at level 50")
fails(D.QuestXP(3528, 60) == 0, "max level 60 reports 0 XP")
done, inlog = {}, { [8232] = true }
local sXP = D.Summary(st)
fails(sXP.xpActive == 6350 and sXP.xpLeft > 30000, "Sunken Temple summary computes active & remaining XP")
D.SetTracked("sunkentemple", true)
local xpTrack = D.TrackerLines()
local sawXPOnTrack = false
for _, line in ipairs(xpTrack) do
    if line:find("The Green Drake") and line:find("6.4k XP", 1, true) then sawXPOnTrack = true end
end
fails(sawXPOnTrack, "HUD tracker shows inline XP on quest rows")
D.SetTracked("sunkentemple", false)
inlog = {}

-- Alliance lvl 50 Paladin sees 5 Shared + 1 Alliance + 1 Paladin class quest = 7 quests.
faction, level, pClass = "Alliance", 50, "PALADIN"
done, inlog = {}, {}
local sPal = D.Summary(st)
fails(sPal.total == 7, "Alliance Paladin sees 7 Sunken Temple quests (5 shared + 1 Alliance + Paladin class), got " .. sPal.total)
local hasMightstone = false
for _, q in ipairs(sPal.list) do if q.id == 8418 then hasMightstone = true end end
fails(hasMightstone, "Paladin sees Forging the Mightstone (8418)")

-- 8c. Blackrock Depths (BRD): Horde vs Alliance quest counts, Forever exclusive, preAny, and shared prereq dedupe
local brd = findDungeon("brd")
fails(brd and brd.key == "brd", "Blackrock Depths is registered")
faction, level, pClass = "Horde", 55, "HUNTER"
done, inlog = {}, {}
local sBRDH = D.Summary(brd)
fails(sBRDH.total == 15, "Horde sees 15 BRD quests (5 shared + 10 Horde including Forever exclusive), got " .. sBRDH.total)
fails(sBRDH.xpLeft > 80000, "Horde BRD remaining XP totals > 80k XP, got " .. sBRDH.xpLeft)

-- Shared prereq Disharmony of Flame (3906, required by both 3907 & 7201) appears only ONCE on tracker!
inlog[3906] = true
D.SetTracked("brd", true)
local _, _, brdTrack = D.TrackerLines()
local pyronCount = 0
for _, row in pairs(brdTrack) do if row.questID == 3906 then pyronCount = pyronCount + 1 end end
fails(pyronCount == 1, "shared prereq Disharmony of Flame appears once on tracker, got " .. pyronCount)
D.SetTracked("brd", false)
inlog = {}

-- preAny on A Taste of Flame (4024): completing 4023 unlocks 4024 even if 4022 isn't done!
done[4023] = true
local sTaste = D.Summary(brd)
local tasteState
for _, q in ipairs(sTaste.list) do if q.id == 4024 then tasteState = q.state end end
fails(tasteState == "ready", "preAny={4022,4023} unlocks A Taste of Flame when 4023 is completed")
done = {}

faction, level, pClass = "Alliance", 55, "PALADIN"
local sBRDA = D.Summary(brd)
fails(sBRDA.total == 11, "Alliance sees 11 BRD quests (5 shared + 6 Alliance), got " .. sBRDA.total)

-- 9. Level 52-60 Dungeon Sets (Tier 0, Tier 0.5 upgrade quests, BRD/Scholo) & HUD Tracker pinning.
faction, level, pClass = "Horde", 60, "HUNTER"
local hunterSets = D.VisibleSets(false)
fails(#hunterSets == 5, "Horde Hunter sees 5 Lv 52-60 sets (Beaststalker, Beastmaster, Gladiator, Bloodmail, Cadaverous), got " .. #hunterSets)
local allSets = D.VisibleSets(true)
fails(#allSets == 23, "all classes view shows all 23 endgame dungeon sets (9 D1 + 9 D2 + 5 BRD/Scholo), got " .. #allSets)

-- Own 2 Beaststalker pieces (Cap 16677 + Bindings 16681) -> Beaststalker 2/8, Beastmaster shows Bindings & Cap ready to upgrade!
itemCounts[16677] = 1
itemCounts[16681] = 1
local d1H, d2H = hunterSets[1], hunterSets[2]
local own1, tot1 = D.SetProgress(d1H)
fails(own1 == 2 and tot1 == 8, "Beaststalker Armor reports 2/8 owned")
local own2, tot2, d2Pieces = D.SetProgress(d2H)
fails(own2 == 0 and tot2 == 8, "Beastmaster Armor reports 0/8 owned")
local readyCount = 0
for _, p in ipairs(d2Pieces) do if p.haveBase and p.state == "ready" then readyCount = readyCount + 1 end end
fails(readyCount == 2, "Beastmaster Armor marks 2 pieces ready to upgrade from owned Beaststalker T0, got " .. readyCount)

-- Pin Beaststalker Armor to HUD tracker -> shows header + 6 missing pieces with dungeon & boss!
D.SetTrackedSet("d1_hunter", true)
local slines, skeys, smeta = D.SetTrackerLines()
fails(#slines == 7 and skeys[1] == "d1_hunter" and slines[1]:find("Beaststalker Armor") and slines[1]:find("2/8"),
    "pinned Beaststalker Armor shows header + 6 missing pieces, got " .. #slines)
local wb = #waypoints
smeta[2].click()
fails(#waypoints == wb + 1, "clicking a missing Dungeon Set piece on the tracker sets a TomTom arrow")
D.SetTrackedSet("d1_hunter", false)

-- 10. Full 28-dungeon catalog (19 Classic Lv 13-60 + 9 WoW: Forever custom dungeons)
fails(#D.LIST == 28, "D.LIST includes all 28 dungeons (19 Classic + 9 Forever), got " .. #D.LIST)
local byKey, foreverCount, classicCount = {}, 0, 0
for _, dg in ipairs(D.LIST) do
    byKey[dg.key] = dg
    if dg.forever then foreverCount = foreverCount + 1 else classicCount = classicCount + 1 end
end
fails(classicCount == 19 and foreverCount == 9,
    string.format("expected 19 Classic + 9 Forever dungeons, got %d + %d", classicCount, foreverCount))
fails(D.LIST[1].key == "rfc" or D.LIST[1].key == "thanes", "lowest-level dungeon sorted first, got " .. tostring(D.LIST[1].key))
for _, reqKey in ipairs({
    "rfc", "deadmines", "wc", "sfk", "stockade", "bfd", "gnomer", "rfk", "sm", "rfd", "uldaman", "zf",
    "maraudon", "sunkentemple", "brd", "brs", "scholo", "strat", "dm",
    "thanes", "lordaeron", "wetlands", "dalaran", "drowned", "kroldok", "alcaz", "blackmaw", "shapers",
}) do
    fails(byKey[reqKey] and #(byKey[reqKey].quests or {}) > 0, "dungeon present with quests: " .. reqKey)
end

-- Faction filtering across Classic + Forever dungeons:
faction, level, pClass = "Horde", 16, "HUNTER"
done, inlog = {}, {}
do
    local saved = FP.db.dungeons
    FP.db.dungeons = { rfc = true }
    local lines, _, rows = D.TrackerLines()
    fails(#lines == 7 and rows[1].sub:find("0/6 done") and rows[1].sub:find("4 to get")
        and rows[1].sub:find("2 locked") and not rows[1].sub:find("inside"), "RFC counts match six visible quests")
    local seen = {}
    for i = 2, #lines do
        for _, q in ipairs(byKey.rfc.quests) do
            if lines[i]:find(q.title, 1, true) then seen[q.id] = rows[i] end
        end
    end
    for _, q in ipairs(byKey.rfc.quests) do fails(seen[q.id], "missing RFC row " .. q.title) end
    fails(seen[5724].sub:find("After Searching for the Lost Satchel"), "satchel follow-up explains unlock")
    fails(seen[5728].questID == 5726 and seen[5728].sub:find("Chain 1/2"), "Hidden Enemies starts at Thrall")
    done[5722], done[5726] = true, true
    lines, _, rows = D.TrackerLines()
    fails(#lines == 6 and rows[1].sub:find("1/6 done") and rows[1].sub:find("1 inside")
        and rows[1].sub:find("1 locked"), "satchel pickup becomes available inside")
    local nextStep = false
    for _, row in pairs(rows) do if row.questID == 5727 then nextStep = row.sub:find("Chain 2/2") end end
    fails(nextStep, "Hidden Enemies advances to second prerequisite")
    done[5727] = true
    lines, _, rows = D.TrackerLines()
    fails(rows[1].sub:find("4 to get") and not rows[1].sub:find("locked"), "Hidden Enemies unlocks")
    done, FP.db.dungeons = {}, saved
end
-- Unending Torment: a five-part chain that starts from a boss drop inside the dungeon. The giver of
-- parts 2-5 has nothing for you until then, so the list has to say what comes first.
do
    level, done, inlog = 20, { [356] = true, [99156] = true }, { [92421] = true }
    local function rowsOf()
        local rows, at = D.DisplayRows(byKey.lordaeron, false, false), {}
        for i, e in ipairs(rows) do at[e.id] = i end
        return rows, at
    end
    local rows, at = rowsOf()
    local first = rows[at[97288]]
    fails(first.state == "inside" and first.where[4] == "Drop: Abominable Head (The Baron)" and first.part == "1/5",
        "part 1 names the item and who drops it: " .. tostring(first.where[4]) .. " " .. tostring(first.part))
    fails(at[97288] < at[97289] and at[97289] < at[97291] and at[97291] < at[97292], "chain is listed in the order you do it")
    for _, id in ipairs({ 97289, 97291, 97292 }) do
        fails(rows[at[id]].state == "prereq" and rows[at[id]].blocker.id == 97288, "part " .. id .. " points back to the drop")
    end
    fails(rows[at[97290]].state == "later", "part 3 isn't offered before part 2 is done")
    fails(rows[at[95216]].blocker.id == 447 and rows[at[447]].state == "ready", "The New Plague shows the chain that unlocks it")

    local saved = FP.db.dungeons
    FP.db.dungeons = { lordaeron = true }
    local lines, _, meta = D.TrackerLines()
    local hints = 0
    for i = 2, #lines do
        if meta[i].sub and meta[i].sub:find("After Unending Torment (1/5)", 1, true) then hints = hints + 1 end
    end
    fails(hints == 3, "tracker says the later parts wait on part 1, got " .. hints)
    FP.db.dungeons = saved

    done[97288], done[97289] = true, true
    rows, at = rowsOf()
    fails(rows[at[97290]].state == "ready" and rows[at[97292]].blocker.id == 97290, "after part 2, part 3 is the one to get")
end
-- Very long chains show only their next steps.
do
    level, done, inlog = 45, {}, {}
    local steps = 0
    for _, e in ipairs(D.DisplayRows(byKey.kroldok, false, false)) do
        if e.isPrereqStep and e.parentTitle == "Eye of Mugg" then steps = steps + 1 end
    end
    fails(steps == 3, "a 20-quest chain shows its next 3 steps, got " .. steps)
    level, done, inlog = 16, {}, {}
end
-- Every locked quest in every dungeon can say what comes first, whatever your level or faction.
for _, f in ipairs({ "Horde", "Alliance" }) do
    faction, level = f, 60
    for _, dg in ipairs(D.LIST) do
        for _, e in ipairs(D.Quests(dg, false)) do
            fails(e.state ~= "prereq" or e.blocker or e.blockerID, dg.name .. ": locked quest without a reason: " .. e.title)
        end
    end
end
faction, level = "Horde", 16
fails(D.Summary(byKey.stockade).total == 0, "Horde sees 0 Alliance-only Stockade quests")
fails(D.Summary(byKey.thanes).total == 0, "Horde sees 0 Alliance-only Hall of Thanes quests")
fails(D.DefaultDungeonKey() == "rfc", "Lv 16 Horde defaults to Ragefire Chasm, got " .. tostring(D.DefaultDungeonKey()))

faction, level, pClass = "Alliance", 16, "PALADIN"
fails(D.Summary(byKey.rfc).total == 0, "Alliance sees 0 Horde-only RFC quests")
fails(D.Summary(byKey.deadmines).total >= 4, "Alliance sees Deadmines quests")
fails(D.Summary(byKey.stockade).total >= 4, "Alliance sees Stockade quests")
fails(D.Summary(byKey.thanes).total >= 4, "Alliance sees Forever Hall of Thanes quests")
fails(D.DefaultDungeonKey() == "thanes" or D.DefaultDungeonKey() == "deadmines",
    "Lv 16 Alliance defaults to Alliance-eligible starter dungeon, got " .. tostring(D.DefaultDungeonKey()))

faction, level, pClass = "Horde", 60, "HUNTER"
local sBRS = D.Summary(byKey.brs)
fails(sBRS.total >= 10, "Horde sees LBRS/UBRS quests (" .. sBRS.total .. ")")
local sDM = D.Summary(byKey.dm)
local foundHunterBook = false
for _, q in ipairs(sDM.list) do if q.id == 7501 then foundHunterBook = true end end
fails(foundHunterBook, "Hunter sees The Greatest Race of Hunters (7501) in Dire Maul")
fails(D.Summary(byKey.kroldok).total >= 5, "Horde sees Forever Krol'dok Stronghold quests")
fails(D.Summary(byKey.shapers).total >= 2, "Horde sees Forever Shaper's Terrace quests")

-- 10b. Auto Tier 0.5 tracker row (Attune.lua's live step): pick up -> objectives -> turn in, with the
--      class variant that is actually in the log, and no Tier 0.5 work at all while nothing shows it.
do
    faction, level, pClass = "Horde", 60, "HUNTER"
    done, inlog, objs = {}, {}, {}
    FP.db.attune, FP.db.dungeonSets, FP.db.dungeons = {}, {}, {}
    local tradeWps = {}
    FP.Trade = { Waypoint = function(title, who, area, x, y) tradeWps[#tradeWps + 1] = { title = title, who = who, area = area, x = x, y = y } end }
    assert(loadfile(dir .. "/Attune.lua"))("EZGG", FP)
    local A = FP.Attune
    local stepCalls = 0
    local origActive = A.ActiveT05Step
    A.ActiveT05Step = function(...) stepCalls = stepCalls + 1; return origActive(...) end
    local function autoRow()
        local lines, keys, meta = D.SetTrackerLines()
        for i = 1, #lines do
            if keys[i] == "_autoT05" then return lines[i + 1], meta[i + 1], lines end
        end
        return nil, nil, lines
    end

    -- Nothing tracked and no Tier 0.5 quest in the log: no section, and the chain isn't even computed.
    local row, _, lines = autoRow()
    fails(row == nil and #lines == 0, "no auto Tier 0.5 section without a Tier 0.5 quest in the log")
    fails(stepCalls == 0, "Tier 0.5 chain not computed when nothing shows it, got " .. stepCalls .. " calls")

    -- Hunter's An Earnest Proposition (8914, not the first class variant 8913) in the log, objectives left.
    inlog[8914] = true
    objs[8914] = { { text = "3/15 Silithus Venom Sample", finished = false } }
    local rowM
    row, rowM = autoRow()
    fails(row and row:find("T0.5 Quest:", 1, true) and not row:find("Turn in", 1, true), "in-progress step isn't labelled Turn in: " .. tostring(row))
    fails(rowM.questID == 8914, "row uses the quest actually in the log (8914), got " .. tostring(rowM.questID))
    fails(rowM.sub and rowM.sub:find("Silithus Venom Sample", 1, true) and rowM.sub:find("Go to:", 1, true) and rowM.sub:find("Silithus", 1, true),
        "in-progress row shows objective progress and the farm zone: " .. tostring(rowM.sub))
    fails(rowM.rail == "active", "in-progress rail is active")

    -- Objectives done: now it's a turn-in at Mokvar (Orgrimmar), not the farm zone.
    objs[8914] = { { text = "15/15 Silithus Venom Sample", finished = true } }
    row, rowM = autoRow()
    fails(row and row:find("Turn in:", 1, true), "complete step is labelled Turn in: " .. tostring(row))
    fails(rowM.sub and rowM.sub:find("Turn in:", 1, true) and rowM.sub:find("Mokvar", 1, true) and not rowM.sub:find("Venom", 1, true),
        "complete row points at the turn-in NPC: " .. tostring(rowM.sub))
    fails(rowM.rail == "done", "complete rail is done")

    -- Turned in; next step (A Supernatural Device) not picked up yet: tracking the Tier 0 set shows a Pick up row
    -- at its giver, without a wrong-variant quest ID.
    inlog[8914], done[8914] = nil, true
    FP.db.dungeonSets.d1_hunter = true
    local sl, _, sm = D.SetTrackerLines()
    local pick, pickM
    for i, l in ipairs(sl) do if l:find("A Supernatural Device", 1, true) then pick, pickM = l, sm[i] end end
    fails(pick and pick:find("Pick up:", 1, true) and not pick:find("Turn in", 1, true), "not-yet-accepted step is a Pick up row: " .. tostring(pick))
    fails(pickM.sub and pickM.sub:find("Pick up from:", 1, true) and pickM.sub:find("Mokvar", 1, true), "pickup row points at the quest giver: " .. tostring(pickM.sub))
    pickM.click()
    fails(#tradeWps == 1 and tradeWps[1].area == 1637, "pickup row click sets an arrow to Mokvar in Orgrimmar")
    FP.db.dungeonSets.d1_hunter = nil

    -- Bodley's waypoints resolve (Burning Steppes map, same spot as Dungeons' LOC.BODLEY).
    local bodleyStep
    for _, e in ipairs(A.Steps(A.LIST[2])) do if e.quests[1] == 8961 then bodleyStep = e end end
    fails(bodleyStep and bodleyStep.where[1][1] == 46 and FP.ZONES[46] ~= nil, "Bodley steps point at a zone with a map (Burning Steppes)")
    A.Waypoint(bodleyStep)
    fails(tradeWps[#tradeWps].area == 46 and tradeWps[#tradeWps].x == 29.4 and tradeWps[#tradeWps].y == 38.3, "Bodley arrow uses LOC.BODLEY's coordinates")

    FP.Attune, FP.Trade = nil, nil
    FP.db.attune, FP.db.dungeonSets, FP.db.dungeons = nil, nil, nil
    done, inlog, objs = {}, {}, {}
end

-- 11. Full UI build & render smoke test against REAL Theme.lua (sidebar, filters, dungeons, sets, attunements)
local function makeMockObj(kind, name)
    local o = { _shown = true, _w = 200, _h = 20, _scripts = {}, _text = "", _checked = false }
    function o:SetSize(w, h) self._w, self._h = w, h end
    function o:SetWidth(w) self._w = w end
    function o:SetHeight(h) self._h = h end
    function o:GetWidth() return self._w end
    function o:GetHeight() return self._h end
    function o:GetStringWidth() return #self._text * 6 end
    function o:GetStringHeight() return 14 end
    function o:SetPoint() end
    function o:SetAllPoints() end
    function o:ClearAllPoints() end
    function o:SetFrameStrata() end
    function o:SetFrameLevel() end
    function o:GetFrameLevel() return 1 end
    function o:SetClampedToScreen() end
    function o:SetMovable() end
    function o:EnableMouse() end
    function o:EnableMouseWheel() end
    function o:RegisterForDrag() end
    function o:RegisterForClicks() end
    function o:SetScript(ev, fn) self._scripts[ev] = fn end
    function o:HookScript(ev, fn) self._scripts[ev] = fn end
    function o:Show() self._shown = true end
    function o:Hide() self._shown = false end
    function o:SetShown(v) self._shown = v and true or false end
    function o:IsShown() return self._shown end
    function o:SetEnabled(v) self._enabled = v end
    function o:Enable() self._enabled = true end
    function o:Disable() self._enabled = false end
    function o:IsEnabled() return self._enabled ~= false end
    function o:SetChecked(v) self._checked = v and true or false end
    function o:GetChecked() return self._checked end
    function o:SetHitRectInsets() end
    function o:SetFontString(fs) self._fs = fs end
    function o:GetFontString() return self._fs end
    function o:SetNormalFontObject() end
    function o:SetHighlightFontObject() end
    function o:SetDisabledFontObject() end
    function o:SetAlpha() end
    function o:SetColorTexture() end
    function o:SetTexture() end
    function o:SetTexCoord() end
    function o:SetVertexColor() end
    function o:SetText(t) self._text = tostring(t or "") end
    function o:SetTextColor() end
    function o:SetJustifyH() end
    function o:SetWordWrap() end
    function o:SetVerticalScroll() end
    function o:SetScrollChild(c) self._child = c end
    function o:CreateTexture() return makeMockObj("Texture") end
    function o:CreateFontString() return makeMockObj("FontString") end
    if name then _G[name] = o end
    return o
end
_G.tinsert = table.insert
_G.UIParent = makeMockObj("Frame", "UIParent")
_G.UISpecialFrames = {}
_G.CreateFrame = function(kind, name) return makeMockObj(kind, name) end
assert(loadfile(dir .. "/Theme.lua"))("EZGG", FP)
D.Show("rfc")
do
    faction, level, done, inlog = "Horde", 20, {}, {}
    local texts = {}
    local origMock = makeMockObj
    makeMockObj = function(kind, name)
        local o = origMock(kind, name)
        if kind == "FontString" then texts[#texts + 1] = o end
        return o
    end
    D.Show("lordaeron")
    makeMockObj = origMock
    local all = {}
    for _, o in ipairs(texts) do all[#all + 1] = o._text end
    all = table.concat(all, "\n")
    fails(all:find("Locked until you finish Unending Torment (1/5) · inside the dungeon · Drop: Abominable Head (The Baron)", 1, true),
        "window says what unlocks the next part")
    fails(all:find("Unending Torment (2/5)", 1, true), "window numbers the parts")
end
D.Show("kroldok")
D.Show("sets")
D.Show("attune")
fails(_G.EZGGDungeons and _G.EZGGDungeons:IsShown(), "Dungeons window with 28-dungeon sidebar builds & renders cleanly")

-- Wailing Caverns: start/turn-in locations on tracker lines & AllQuestRoles / QuestTurnIn helpers
do
    faction, level, pClass = "Horde", 20, "HUNTER"
    done, inlog, objs = {}, { [1487] = true, [6981] = true }, {
        [1487] = { { text = "7/7 Deviate Ravagers slain", finished = true } },
        [6981] = { { text = "Speak with Sputtervalve", finished = true } },
    }
    D.SetTracked("wc", true)
    local wlines, _, wmeta = D.TrackerLines()
    local sawSerpentStart, sawEradTurn, sawShardTurn, sawPreStart = false, false, false, false
    for i, line in ipairs(wlines) do
        local m = wmeta[i]
        if line:find("Serpentbloom", 1, true) and m and m.sub and m.sub:find("Start:", 1, true) and m.sub:find("Apothecary Zamah", 1, true) then
            sawSerpentStart = true
        end
        if line:find("Deviate Eradication", 1, true) and m and m.rail == "done" and m.sub and m.sub:find("Ebru", 1, true) and m.sub:find("The Barrens", 1, true) then
            sawEradTurn = true
        end
        if line:find("The Glowing Shard", 1, true) and m and m.rail == "done" and m.sub and m.sub:find("Falla Sagewind", 1, true) and m.sub:find("The Barrens", 1, true) then
            sawShardTurn = true
        end
        if m and m.questID == 865 and m.sub and m.sub:find("Start:", 1, true) and m.sub:find("Mebok Mizzyrix", 1, true) then
            sawPreStart = true
        end
    end
    fails(sawSerpentStart, "WC tracker shows Serpentbloom start NPC & zone")
    fails(sawEradTurn, "WC tracker keeps completed Deviate Eradication with Ebru turn-in")
    fails(sawShardTurn, "WC tracker keeps completed The Glowing Shard with Falla Sagewind turn-in")
    fails(sawPreStart, "WC tracker shows Raptor Horns prereq start NPC & zone")
    local allMain, allPre = D.AllQuestRoles()
    fails(allMain[962] and allMain[1487] and allMain[6981] and allPre[865], "AllQuestRoles indexes WC main & prereq quests")
    local shardTi = D.QuestTurnIn(6981)
    fails(shardTi and shardTi.name == "Falla Sagewind" and shardTi.zone == "The Barrens", "QuestTurnIn resolves The Glowing Shard turn-in")
    D.SetTracked("wc", false)
end

print("OK dungeons")
