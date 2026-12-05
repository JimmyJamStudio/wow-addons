-- Offline test of QuestMarks.lua (quest-kill/drop mob marking, nameplate overlays,
-- distance priority, and ding alerts) with stubbed WoW APIs.
--   luajit tools/test-questmarks.lua addon/ForeverPlanner
local dir = (arg[1] or "addon/ForeverPlanner") .. "/"
local FP = {
    db = {
        questMarks = {
            on = true, raidIcon = true, alert = true, drops = true,
            markSound = true, markSoundCooldown = 15, lootReminder = true,
            maxRange = true, icon = 0,
        },
        screenAlert = true,
        sound = true,
    },
}
local handlers = {}
function FP:On(ev, fn) handlers[ev] = handlers[ev] or {}; table.insert(handlers[ev], fn); return true end
local printed = {}
function FP:Print(m) printed[#printed + 1] = m end
function FP:Schedule(_, _, fn) fn() end
local function fire(ev, ...) for _, fn in ipairs(handlers[ev] or {}) do fn(ev, ...) end end
local function fails(c, m) if not c then print("FAIL: " .. m); os.exit(1) end end

local nowTime = 1000
function GetTime() return nowTime end

local alerts, sounds = {}, {}
RaidWarningFrame = {}
ChatTypeInfo = { RAID_WARNING = {} }
function RaidNotice_AddMessage(_, msg) alerts[#alerts + 1] = msg end
SOUNDKIT = { MAP_PING = 3175, ALARM_CLOCK_WARNING_3 = 12867, READY_CHECK = 8960, RAID_WARNING = 8959 }
function PlaySound(id, channel) sounds[#sounds + 1] = { id = id, channel = channel } end
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) printed[#printed + 1] = m end }
QUEST_MONSTERS_KILLED = "%s slain: %d/%d"

-- World state stubs
local inRaid = false
local insideInstance, instanceName, instanceType = false, "", "none"
local nativeRaidTargetWorks = true -- toggled to test solo/blocked SetRaidTarget fallback!
local cvars = { nameplateMaxDistance = "20" }
function GetCVar(k) return cvars[k] end
function SetCVar(k, v)
    -- Simulate Classic-capped client rejecting 60 and accepting 41.
    if k == "nameplateMaxDistance" and tonumber(v) > 41 then return end
    cvars[k] = tostring(v)
end
function IsInRaid() return inRaid end
function IsInInstance() return insideInstance, instanceType end
function GetInstanceInfo() return instanceName, instanceType end

-- Stub Frame / NamePlate / UIParent / TargetFrame system for overlay & badge tests
local createdFrames = {}
local namedFrames = {}
local function makeFrame(name, parent)
    local f = { name = name, parent = parent, shown = false }
    function f:SetSize(w, h) self.w, self.h = w, h end
    function f:SetFrameStrata() end
    function f:SetFrameLevel() end
    function f:EnableMouse() end
    function f:SetClampedToScreen() end
    function f:SetMovable() end
    function f:RegisterForDrag() end
    function f:RegisterForClicks() end
    function f:SetScript(ev, fn) self.scripts = self.scripts or {}; self.scripts[ev] = fn end
    function f:SetParent(p) self.parent = p end
    function f:GetParent() return self.parent end
    function f:ClearAllPoints() end
    function f:SetPoint(...) self.point = { ... } end
    function f:Show() self.shown = true end
    function f:Hide() self.shown = false end
    function f:IsShown() return self.shown end
    function f:CreateTexture()
        local t = {}
        function t:SetAllPoints() end
        function t:SetPoint() end
        function t:SetHeight() end
        function t:SetColorTexture() end
        function t:SetTexture(path) self.path = path end
        return t
    end
    function f:CreateFontString()
        local fs = { text = "" }
        function fs:SetPoint() end
        function fs:SetText(s) self.text = s end
        function fs:GetStringWidth() return #self.text * 6 end
        function fs:GetStringHeight() return 20 end
        return fs
    end
    createdFrames[#createdFrames + 1] = f
    if name then namedFrames[name] = f end
    return f
end
function CreateFrame(_, name, parent) return makeFrame(name, parent) end
UIParent = makeFrame("UIParent", nil)
TargetFrame = makeFrame("TargetFrame", UIParent)

-- Units table: [unitToken] = { guid, name, dead, hostile, player, petControlled, raidIcon, dist }
local units = {}
local plateFrames = {} -- [unitToken] = plateFrame
local function ensurePlate(token)
    if not plateFrames[token] then
        plateFrames[token] = { namePlateUnitToken = token, IsForbidden = function() return false end }
    end
    return plateFrames[token]
end
local function overlayFor(token)
    local p = plateFrames[token]
    if not p then return nil end
    for _, f in ipairs(createdFrames) do
        if f.parent == p then return f end
    end
end

function UnitExists(u) return units[u] ~= nil end
function UnitGUID(u) return units[u] and units[u].guid end
function UnitName(u) return units[u] and units[u].name end
function UnitIsDeadOrGhost(u) return units[u] and units[u].dead or false end
function UnitCanAttack(_, u) return units[u] and units[u].hostile ~= false end
function UnitIsPlayer(u) return units[u] and units[u].player or false end
function UnitPlayerControlled(u) return units[u] and units[u].petControlled or false end
function UnitIsTapDenied(u) return units[u] and units[u].tapDenied or false end
function UnitAffectingCombat(u) return units[u] and units[u].inCombat or false end
function UnitThreatSituation(_, u) return units[u] and units[u].threat or nil end
function UnitInParty(u) return units[u] and units[u].inParty or false end
function UnitInRaid(u) return units[u] and units[u].inRaid or false end
function UnitIsUnit(a, b) return units[a] and units[b] and units[a].guid == units[b].guid end
function CanBeRaidTarget(u) return units[u] ~= nil end
function GetRaidTargetIndex(u) return units[u] and units[u].raidIcon or 0 end
function SetRaidTarget(u, icon)
    if not nativeRaidTargetWorks then return end -- simulate solo / blocked SetRaidTarget
    local target = units[u]
    if not target then return end
    if icon and icon >= 1 and icon <= 8 then
        for _, other in pairs(units) do
            if other.raidIcon == icon then other.raidIcon = 0 end
        end
    end
    for _, other in pairs(units) do
        if other.guid == target.guid then other.raidIcon = icon end
    end
end
function UnitDistanceSquared(u)
    local d = units[u] and units[u].dist
    if d then return d * d, true end
    return nil, false
end

local plates = {}
C_NamePlate = {
    GetNamePlates = function() return plates end,
    GetNamePlateForUnit = function(u) return plateFrames[u] end,
}

local cleuArgs
function CombatLogGetCurrentEventInfo() return unpack(cleuArgs or {}) end

local vignettes = {}
C_VignetteInfo = {
    GetVignettes = function()
        local ids = {}
        for k in pairs(vignettes) do ids[#ids + 1] = k end
        return ids
    end,
    GetVignetteInfo = function(id) return vignettes[id] end,
}

-- Quest log state
local quests = {
    { isHeader = true, title = "Elwynn Forest" },
    { questID = 176, title = 'Wanted: "Hogger"', complete = false, objectives = {
        { type = "monster", text = "Hogger slain: 0/1", numFulfilled = 0, numRequired = 1, finished = false },
    } },
    { questID = 7, title = "Kobold Camp Cleanup", complete = false, objectives = {
        { type = "monster", text = "3/10 Kobold Vermin slain", numFulfilled = 3, numRequired = 10, finished = false },
        { type = "monster", text = "Kobold Worker slain: 8/8", numFulfilled = 8, numRequired = 8, finished = true },
    } },
    { questID = 4182, title = "Dragonkin Menace", complete = false, objectives = {
        { type = "monster", text = "Black Broodlings slain: 0/15", numFulfilled = 0, numRequired = 15, finished = false },
    } },
    { questID = 999, title = "Done Quest", complete = true, objectives = {
        { type = "monster", text = "Murloc Coastrunner slain: 5/5", numFulfilled = 5, numRequired = 5, finished = true },
    } },
    { questID = 88, title = "Princess Must Die!", complete = false, objectives = {
        { type = "item", text = "Brass Collar: 0/1", numFulfilled = 0, numRequired = 1, finished = false },
    } },
    { isHeader = true, title = "Zul'Farrak" },
    { questID = 2846, title = "Tiara of the Deep", complete = false, objectives = {
        { type = "item", text = "Tiara of the Deep: 0/1", numFulfilled = 0, numRequired = 1, finished = false },
    } },
    { questID = 2991, title = "The Prophecy of Mosh'aru", complete = false, objectives = {
        { type = "item", text = "First Mosh'aru Tablet: 0/1", numFulfilled = 0, numRequired = 1, finished = false },
    } },
}

C_QuestLog = {
    GetNumQuestLogEntries = function() return #quests end,
    GetInfo = function(i) return quests[i] end,
    IsComplete = function(qid)
        for _, q in ipairs(quests) do if q.questID == qid then return q.complete end end
        return false
    end,
    GetQuestObjectives = function(qid)
        for _, q in ipairs(quests) do if q.questID == qid then return q.objectives end end
        return {}
    end,
}

assert(loadfile(dir .. "QuestMarks.lua"))("ForeverPlanner", FP)
local QM = FP.QuestMarks
fire("PLAYER_LOGIN")
fails(cvars.nameplateMaxDistance == "41", "ApplyMaxRange raises nameplateMaxDistance to 41 fallback when 60 rejected")

-- 1. Name matching (no QuestieDB): unfinished kill mobs match, finished/completed don't, plurals match.
fails(QM.MatchMob(448, "Hogger") ~= nil, "matches Hogger")
fails(QM.MatchMob(6, "Kobold Vermin") ~= nil, "matches Kobold Vermin (leading count format)")
fails(QM.MatchMob(257, "Kobold Worker") == nil, "skips finished sub-objective Kobold Worker")
fails(QM.MatchMob(7047, "Black Broodling") ~= nil, "matches singular mob against plural objective")
fails(QM.MatchMob(126, "Murloc Coastrunner") == nil, "skips completed quest")
fails(QM.MatchMob(330, "Princess") == nil, "without QuestieDB, drop mob not matched by item name alone")

-- 2. SOLO / BLOCKED SetRaidTarget: floating nameplate raid icon appears immediately + ding on Master!
nativeRaidTargetWorks = false
units.nameplate1 = { guid = "Creature-0-1-0-0-448-0001", name = "Hogger", hostile = true, raidIcon = 0, dist = 12 }
plates = { ensurePlate("nameplate1") }
fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
local ov1 = overlayFor("nameplate1")
fails(ov1 and ov1.shown and ov1.icon == 8 and ov1.tex.path:find("_8"), "solo fallback shows floating Skull on nameplate")
fails(#alerts == 1 and alerts[1]:find("Hogger") and alerts[1]:find("0/1"), "alert shown for Hogger")
fails(#sounds == 1 and sounds[1].id == SOUNDKIT.MAP_PING and sounds[1].channel == "Master", "ding plays on Master channel")

-- 3. Distance priority: closest mobs get Skull/Cross/Star first!
-- Add two Kobolds: nameplate2 is FAR (35 yds), nameplate3 is CLOSE (6 yds).
-- Clear Hogger first so we test pure distance sorting across 3 fresh mobs.
units.nameplate1 = nil
fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
fails(not ov1.shown, "overlay hidden on NAME_PLATE_UNIT_REMOVED")

units.nameplate2 = { guid = "Creature-0-1-0-0-6-0002", name = "Kobold Vermin", hostile = true, raidIcon = 0, dist = 35 }
units.nameplate3 = { guid = "Creature-0-1-0-0-6-0003", name = "Kobold Vermin", hostile = true, raidIcon = 0, dist = 6 }
units.nameplate4 = { guid = "Creature-0-1-0-0-6-0004", name = "Kobold Vermin", hostile = true, raidIcon = 0, dist = 18 }
plates = { ensurePlate("nameplate2"), ensurePlate("nameplate3"), ensurePlate("nameplate4") }
QM.RefreshVisible()
local ovFar, ovClose, ovMid = overlayFor("nameplate2"), overlayFor("nameplate3"), overlayFor("nameplate4")
fails(ovClose and ovClose.shown and ovClose.icon == 8, "closest mob (6 yds) gets Skull (8)")
fails(ovMid and ovMid.shown and ovMid.icon == 7, "middle mob (18 yds) gets Cross (7)")
fails(ovFar and ovFar.shown and ovFar.icon == 1, "farthest mob (35 yds) gets Star (1)")
fails(#alerts == 2, "only one alert for all three Kobold Vermin (anti-spam)")
fails(#sounds == 2, "no double-ding when spotted alert already dinged")

-- 3b. Mark ding cooldown: a new mob marked within cooldown stays silent; after cooldown it dings (no banner spam!).
nowTime = nowTime + 5
local soundsBeforeCooldown = #sounds
local alertsBeforeCooldown = #alerts
units.nameplate2b = { guid = "Creature-0-1-0-0-6-0091", name = "Kobold Vermin", hostile = true, raidIcon = 0, dist = 25 }
plates[#plates + 1] = ensurePlate("nameplate2b")
fire("NAME_PLATE_UNIT_ADDED", "nameplate2b")
fails(#sounds == soundsBeforeCooldown, "new mob within 15s markSoundCooldown stays silent")
fails(#alerts == alertsBeforeCooldown, "no repeat spotted banner for same objective")

nowTime = nowTime + 20
units.nameplate2c = { guid = "Creature-0-1-0-0-6-0092", name = "Kobold Vermin", hostile = true, raidIcon = 0, dist = 26 }
plates[#plates + 1] = ensurePlate("nameplate2c")
fire("NAME_PLATE_UNIT_ADDED", "nameplate2c")
fails(#sounds == soundsBeforeCooldown + 1, "new mob marked after cooldown plays a crisp ding")
fails(#alerts == alertsBeforeCooldown, "still no repeat spotted banner when only mark ding fires")

-- Remove extra test plates so step 4 stays focused on plates 2/3/4
units.nameplate2b, units.nameplate2c = nil, nil
plates = { ensurePlate("nameplate2"), ensurePlate("nameplate3"), ensurePlate("nameplate4") }
QM.RefreshVisible()

-- 4. Fixed icon mode picks the CLOSEST mob only!
FP.db.questMarks.icon = 4 -- Triangle
QM.RefreshVisible()
fails(ovClose.shown and ovClose.icon == 4, "fixed icon marks closest mob with Triangle")
fails(not ovMid.shown and not ovFar.shown, "fixed icon does not mark farther mobs")
-- Now move nameplate2 closest (4 yds) and refresh: Triangle moves to nameplate2!
units.nameplate2.dist = 4
QM.RefreshVisible()
fails(ovFar.shown and ovFar.icon == 4, "Triangle shifts to new closest mob")
fails(not ovClose.shown, "previous mob unmarked when no longer closest")
FP.db.questMarks.icon = 0

-- 4b. Stranger tags or aggros Skull -> Skull immediately moves to the next closest free mob!
--     Your own pet or party member pulling a mob does NOT take away its icon.
units.player = { guid = "Player-1-0001", name = "Zugzug", player = true }
units.pet = { guid = "Pet-0-0001", name = "Cat", petControlled = true }
units.nameplate2.dist = 6   -- closest -> Skull
units.nameplate4.dist = 15  -- 2nd -> Cross
units.nameplate3.dist = 28  -- 3rd -> Star
QM.RefreshVisible()
fails(ovFar.shown and ovFar.icon == 8, "closest mob starts with Skull")
fails(ovMid.shown and ovMid.icon == 7, "second mob starts with Cross")

-- Stranger tags nameplate2 (UnitIsTapDenied = true): Skull moves to nameplate4!
units.nameplate2.tapDenied = true
fire("UNIT_FLAGS", "nameplate2")
fails(not ovFar.shown, "tagged mob loses Skull immediately")
fails(ovMid.shown and ovMid.icon == 8, "Skull moves to next closest available mob (nameplate4)")

-- Stranger aggros nameplate4 (in combat, targeting a stranger player): Skull moves to nameplate3!
units.nameplate4.inCombat = true
units.nameplate4target = { guid = "Player-1-9999", name = "Stranger", player = true }
fire("UNIT_TARGET", "nameplate4")
fails(not ovMid.shown, "stranger-aggroed mob loses Skull immediately")
fails(ovClose.shown and ovClose.icon == 8, "Skull moves to next free mob (nameplate3)")

-- Your OWN pet pulls nameplate3: Skull STAYS on nameplate3!
units.nameplate3.inCombat = true
units.nameplate3target = units.pet
fire("UNIT_TARGET", "nameplate3")
fails(ovClose.shown and ovClose.icon == 8, "own pet aggro keeps Skull on nameplate3")

-- Cleanup helper units
units.nameplate2.tapDenied = false
units.nameplate4.inCombat, units.nameplate4target = false, nil
units.nameplate3.inCombat, units.nameplate3target = false, nil
units.player, units.pet = nil, nil

-- 5. Party mode (native SetRaidTarget works): sets native raid icon AND hides overlay (no double icons).
nativeRaidTargetWorks = true
units.nameplate2, units.nameplate3, units.nameplate4 = nil, nil, nil
plates = {}
QM.ClearMarks()

units.nameplate1 = { guid = "Creature-0-1-0-0-448-0001", name = "Hogger", hostile = true, raidIcon = 0, dist = 10 }
plates = { ensurePlate("nameplate1") }
fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
fails(units.nameplate1.raidIcon == 8, "native SetRaidTarget sets Skull when allowed")
fails(not overlayFor("nameplate1").shown, "overlay hidden when native raid icon is active (no double icon)")

-- 6. Never overwrite an existing foreign raid icon (e.g. tank put Square = 6 on a mob).
units.mouseover = { guid = "Creature-0-1-0-0-6-0005", name = "Kobold Vermin", hostile = true, raidIcon = 6, dist = 15 }
fire("UPDATE_MOUSEOVER_UNIT")
fails(units.mouseover.raidIcon == 6, "existing foreign raid icon preserved")

-- 7. Friendly NPCs, dead mobs, and players are ignored.
units.target = { guid = "Creature-0-1-0-0-448-0006", name = "Hogger", hostile = false, raidIcon = 0 }
fire("PLAYER_TARGET_CHANGED")
fails(units.target.raidIcon == 0, "friendly mob ignored")
units.target = { guid = "Creature-0-1-0-0-448-0007", name = "Hogger", hostile = true, dead = true, raidIcon = 0 }
fire("PLAYER_TARGET_CHANGED")
fails(units.target.raidIcon == 0, "dead mob ignored")
units.target = { guid = "Player-0-0001", name = "Hogger", hostile = true, player = true, raidIcon = 0 }
fire("PLAYER_TARGET_CHANGED")
fails(units.target.raidIcon == 0, "player ignored")
units.target = nil

-- 8. Early combat log alert (before nameplate range) + no double alert when nameplate appears.
--    First verify seeing another Kobold 60s later does NOT re-spam an alert for the same objective;
--    after changing zones, a fresh arrival alerts once again!
nowTime = nowTime + 60
local beforeSuppressed = #alerts
cleuArgs = { nowTime, "SWING_DAMAGE", false, "Creature-0-1-0-0-6-0098", "Kobold Vermin", 0, 0, "Player-1-0001", "Zugzug" }
fire("COMBAT_LOG_EVENT_UNFILTERED")
fails(#alerts == beforeSuppressed, "no repeat spotted alert for same quest objective within 5 min")

fire("ZONE_CHANGED_NEW_AREA")
local beforeCleu = #alerts
cleuArgs = { nowTime, "SWING_DAMAGE", false, "Creature-0-1-0-0-6-0099", "Kobold Vermin", 0, 0, "Player-1-0001", "Zugzug" }
fire("COMBAT_LOG_EVENT_UNFILTERED")
fails(#alerts == beforeCleu + 1 and alerts[#alerts]:find("nearby"), "CLEU fires early nearby alert after entering zone")
units.nameplate5 = { guid = "Creature-0-1-0-0-6-0099", name = "Kobold Vermin", hostile = true, raidIcon = 0, dist = 20 }
plates[#plates + 1] = ensurePlate("nameplate5")
fire("NAME_PLATE_UNIT_ADDED", "nameplate5")
fails(units.nameplate5.raidIcon == 7, "CLEU mob gets marked when nameplate enters range")
fails(#alerts == beforeCleu + 1, "no double alert when CLEU mob enters nameplate range")

-- 9. Vignette early detection (fresh zone visit).
local beforeVig = #alerts
vignettes["Vignette-1"] = { objectGUID = "Creature-0-1-0-0-448-0100", name = "Hogger" }
fire("VIGNETTE_MINIMAP_UPDATED")
fails(#alerts == beforeVig + 1 and alerts[#alerts]:find("Hogger"), "vignette fires early alert")
vignettes = {}

-- 10. Progress update on kill/drop: silent on-screen update (NO sound!), plus cleanup when done.
local alertsBeforeProg, soundsBeforeProg = #alerts, #sounds
quests[3].objectives[1].numFulfilled = 4
quests[3].objectives[1].text = "4/10 Kobold Vermin slain"
fire("QUEST_LOG_UPDATE")
fails(#alerts == alertsBeforeProg + 1 and alerts[#alerts]:find("4/10"), "silent banner update on kill progress")
fails(#sounds == soundsBeforeProg, "no sound played on kill progress update")

local alertsBeforeDone, soundsBeforeDone = #alerts, #sounds
quests[2].objectives[1].numFulfilled = 1
quests[2].objectives[1].text = "Hogger slain: 1/1"
quests[2].objectives[1].finished = true
quests[2].complete = true
fire("QUEST_LOG_UPDATE")
fails(#alerts == alertsBeforeDone + 1 and alerts[#alerts]:find("Done!"), "silent Done! update when objective finishes")
fails(#sounds == soundsBeforeDone, "no sound played on completion update")
fails(units.nameplate1.raidIcon == 0, "Hogger icon cleared when quest completed")
fails(units.nameplate5.raidIcon == 7, "active Kobold stays marked")

-- 11. Raid group safety: don't slap native raid icons in a raid, still alert.
inRaid = true
nowTime = nowTime + 60
local beforeRaid = #alerts
units.softenemy = { guid = "Creature-0-1-0-0-7047-0200", name = "Black Broodling", hostile = true, raidIcon = 0, dist = 12 }
fire("PLAYER_SOFT_ENEMY_CHANGED")
fails(units.softenemy.raidIcon == 0, "no native raid icon placed inside a raid")
fails(#alerts == beforeRaid + 1 and alerts[#alerts]:find("Black Broodling"), "alert still works in a raid")
inRaid = false
units.softenemy = nil

-- 12. QuestieDB integration: kill-credit NPC IDs + quest-item drop mobs (on by default).
_G.LibQuestieDB = {
    Quest = {
        objectives = function(qid)
            if qid == 7 then
                return {
                    { { 257, "Kobold Worker" } },
                    nil, nil, nil,
                    { { { 6, 555 }, 6, "Kobold Vermin" } },
                }
            elseif qid == 88 then
                return { nil, nil, { { 1006, "Brass Collar" } } }
            elseif qid == 2846 then
                return { nil, nil, { { 9242, "Tiara of the Deep" } } }
            elseif qid == 2991 then
                return { nil, nil, { { 12410, "First Mosh'aru Tablet" } } }
            end
        end,
    },
    Npc = {
        name = function(id)
            local n = { [6] = "Kobold Vermin", [257] = "Kobold Worker", [555] = "Tunnel Rat", [330] = "Princess", [7795] = "Hydromancer Velratha" }
            return n[id]
        end,
        rank = function(id) return id == 7795 and 3 or 0 end,
    },
    Object = {
        name = function(id) return id == 142071 and "Tablet of Theka" or nil end,
    },
    Item = {
        name = function(id)
            if id == 1006 then return "Brass Collar" end
            if id == 9242 then return "Tiara of the Deep" end
            if id == 12410 then return "First Mosh'aru Tablet" end
        end,
        npcDrops = function(id)
            if id == 1006 then return { 330 } end
            if id == 9242 then return { 7795 } end
        end,
        objectDrops = function(id)
            if id == 12410 then return { 142071 } end
        end,
    },
}
QM.Changed()
fails(QM.MatchMob(555, "Tunnel Rat") ~= nil, "QuestieDB kill-credit NPC ID matched even with different name")
fails(QM.MatchMob(257, "Kobold Worker") == nil, "QuestieDB skips finished sub-objective")
fails(QM.MatchMob(330, "Princess") ~= nil, "drop mobs matched by default when QuestieDB present")
FP.db.questMarks.drops = false
QM.Changed()
fails(QM.MatchMob(330, "Princess") == nil, "drop mobs skipped when drops=false")
FP.db.questMarks.drops = true
QM.Changed()

-- 12b. Dungeon mode (Zul'Farrak):
--      * Raid icons OFF (tank marks untouched!)
--      * Dungeon-entry checklist prints Zul'Farrak quest targets
--      * Personal Target Frame badge shows loot bag on Hydromancer Velratha (alive & corpse)
--      * Boss death triggers "LOOT Hydromancer Velratha!" reminder + pill + ding
--      * Looting the Tiara auto-clears the reminder pill and hides the target badge!
insideInstance, instanceName, instanceType = true, "Zul'Farrak", "party"
local printedBeforeInst = #printed
fire("PLAYER_ENTERING_WORLD")
local foundInstChecklist = false
for i = printedBeforeInst + 1, #printed do
    if printed[i]:find("Zul'Farrak quest targets") then foundInstChecklist = true end
end
fails(foundInstChecklist, "dungeon-entry checklist printed for Zul'Farrak")

units.nameplate7 = { guid = "Creature-0-1-0-0-7795-0700", name = "Hydromancer Velratha", hostile = true, raidIcon = 0, dist = 15 }
units.target = units.nameplate7
plates = { ensurePlate("nameplate7") }
fire("NAME_PLATE_UNIT_ADDED", "nameplate7")
fire("PLAYER_TARGET_CHANGED")
fails(units.nameplate7.raidIcon == 0, "no native raid icon set inside a dungeon")
fails(not (overlayFor("nameplate7") and overlayFor("nameplate7").shown), "no raid icon nameplate overlay inside a dungeon")
local badge = namedFrames["ForeverPlannerTargetQuestBadge"]
fails(badge and badge.shown and badge.tex.path:find("INV_Misc_Bag_08"), "personal loot badge shown on TargetFrame in dungeon")

-- Boss dies -> standalone UNIT_DIED(guid) triggers LOOT reminder + ding + pill!
nowTime = nowTime + 10
local alertsBeforeBoss, soundsBeforeBoss = #alerts, #sounds
units.nameplate7.dead = true
fire("UNIT_DIED", "Creature-0-1-0-0-7795-0700")
local lootPill = namedFrames["ForeverPlannerLootReminder"]
fails(lootPill and lootPill.shown and lootPill.text.text:find("LOOT Hydromancer Velratha"), "post-kill loot reminder pill shown")
fails(#alerts == alertsBeforeBoss + 1 and alerts[#alerts]:find("LOOT Hydromancer Velratha"), "post-kill loot banner shown")
fails(#sounds == soundsBeforeBoss + 1, "post-kill loot ding played")
fails(badge.shown, "target badge stays visible on dead boss corpse until looted")

-- Player loots Tiara of the Deep -> quest log updates 0/1 -> 1/1 -> reminder pill auto-clears!
quests[8].objectives[1].numFulfilled = 1
quests[8].objectives[1].text = "Tiara of the Deep: 1/1"
quests[8].objectives[1].finished = true
quests[8].complete = true
fire("QUEST_LOG_UPDATE")
fails(not lootPill.shown, "loot reminder pill auto-clears once quest item is looted")
fails(not badge.shown, "target badge hides once quest item is looted")

-- 12c. Ground pickup object (Zul'Farrak Tablet of Theka) via PLAYER_SOFT_INTERACT_CHANGED!
local foundPickupInChecklist = false
for i = printedBeforeInst + 1, #printed do
    if printed[i]:find("first mosh'aru tablet") and printed[i]:find("%[pickup%]") then foundPickupInChecklist = true end
end
fails(foundPickupInChecklist, "dungeon-entry checklist includes ground pickup tablet")

local alertsBeforeObj, soundsBeforeObj = #alerts, #sounds
units.softinteract = { guid = "GameObject-0-1-0-0-142071-0001", name = "Tablet of Theka" }
fire("PLAYER_SOFT_INTERACT_CHANGED")
fails(#alerts == alertsBeforeObj + 1 and alerts[#alerts]:find("Tablet of Theka"), "soft-interact alerts on quest ground pickup")
fails(#sounds == soundsBeforeObj + 1, "soft-interact plays ding for quest ground pickup")
units.softinteract = nil

insideInstance, instanceName, instanceType = false, "", "none"
units.target = nil
units.nameplate7 = nil
plates = { ensurePlate("nameplate5") }
fire("PLAYER_ENTERING_WORLD")
fire("NAME_PLATE_UNIT_ADDED", "nameplate5")

-- 13. Turning off clears all our marks/overlays and leaves foreign marks untouched.
FP.db.questMarks.on = false
QM.Changed()
fails(units.nameplate5.raidIcon == 0, "our native mark cleared when turned off")
fails(units.mouseover.raidIcon == 6, "foreign mark never cleared when turned off")

print("OK questmarks")
