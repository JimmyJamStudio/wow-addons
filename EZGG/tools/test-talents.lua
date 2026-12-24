-- Offline test of Talents.lua (talent trees recorded for the raid log analyzer) with stubbed WoW APIs.
--   luajit tools/test-talents.lua addon/EZGG
local dir = (arg[1] or "addon/EZGG"):gsub("[/\\]+$", "") .. "/"
local handlers, printed = {}, {}
local FP = { db = {} }
function FP:On(ev, fn) handlers[ev] = handlers[ev] or {}; table.insert(handlers[ev], fn) end
function FP:Print(m) printed[#printed + 1] = m end
function FP:Schedule(_, _, fn) fn() end
local function fire(ev, ...) for _, fn in ipairs(handlers[ev] or {}) do fn(ev, ...) end end
local function fails(c, m) if not c then print("FAIL: " .. m); os.exit(1) end end

local SECRET = setmetatable({}, { __tostring = function() return "secret" end })
function issecretvalue(v) return v == SECRET end
function time() return 1797500000 end
function GetBuildInfo() return "1.60.1", "12345" end
local combat = false
function InCombatLockdown() return combat end
function UnitClass() return "Hunter", "HUNTER" end

-- Classic Era layout: two trees, the second has a talent the tooltip names.
local trees = {
    { name = "Beast Mastery", talents = {
        { "Improved Aspect of the Hawk", 136076, 1, 2, 5, 5, id = 104960 },
        { "Endurance Training", 136112, 1, 3, 0, 5, id = 104961 },
    } },
    { name = "Marksmanship", talents = {
        { "Careful Aim", 132204, 2, 1, 3, 3, id = 105007 },
    } },
}
function GetNumTalentTabs() return #trees end
function GetTalentTabInfo(tab) return trees[tab].name, 236179, 20 end
function GetNumTalents(tab) return #trees[tab].talents end
function GetTalentInfo(tab, i) return unpack(trees[tab].talents[i]) end
function GetTalentLink(tab, i)
    local t = trees[tab].talents[i]
    return "|cff4e96f7|Htalent:" .. t.id .. ":" .. (t[5] - 1) .. "|h[" .. t[1] .. "]|h|r"
end

UIParent = {}
local tip = { lines = {} }
function CreateFrame(kind, name)
    fails(kind == "GameTooltip", "scans with a hidden tooltip")
    local f = { n = 0 }
    function f:SetOwner() end
    function f:Hide() end
    function f:NumLines() return self.n end
    function f:SetTalent(tab, i)
        local t = trees[tab].talents[i]
        local text = { t[1], "Rank " .. t[5] .. "/" .. t[6], "Increases your ranged attack power by " .. (t[5] * 33) .. "% of your Intellect." }
        if t.id == 104961 then text[3] = SECRET end
        self.n = #text
        for k, v in ipairs(text) do _G[name .. "TextLeft" .. k] = { GetText = function() return v end } end
    end
    function f:GetSpell() return "x", 129671 end
    tip = f
    return f
end

assert(loadfile(dir .. "Talents.lua"))("EZGG", FP)
local TL = FP.Talents

-- Login records the class tree, account-wide, with names, ranks, IDs and tooltip text.
fire("PLAYER_LOGIN")
local db = EZGGAccountDB and EZGGAccountDB.talents
local hunter = db and db.classes and db.classes.HUNTER
fails(hunter and #hunter.tabs == 2, "login records both hunter trees")
fails(hunter.client == "1.60.1.12345" and hunter.at == 1797500000, "notes the client build and time")
fails(hunter.tabs[1].raw[1] == "Beast Mastery", "keeps the tree's raw info")
local aim = hunter.tabs[2].talents[1]
fails(aim.name == "Careful Aim" and aim.rank == 3 and aim.maxRank == 3, "reads name and rank (Classic layout)")
fails(aim.talentID == 105007, "talent ID from the link matches the log's ID, got " .. tostring(aim.talentID))
fails(aim.tipSpellID == 129671, "spell ID from the tooltip")
fails(aim.lines and aim.lines[3]:find("Intellect", 1, true), "tooltip text kept")
fails(aim.raw and aim.raw.n == 6 and aim.raw[2] == 132204, "raw GetTalentInfo values kept by position")
local et = hunter.tabs[1].talents[2]
fails(#et.lines == 2, "a secret tooltip line is skipped, not stored")
fails(#printed == 0, "recording at login is silent")

-- Nothing personal: no character or realm names anywhere in the record.
local function walk(t)
    for k, v in pairs(t) do
        if type(v) == "table" then walk(v)
        elseif type(v) == "string" then fails(not v:find("Zugzug", 1, true), "no character names stored") end
    end
end
walk(EZGGAccountDB)

-- In combat it waits, then records once combat ends.
EZGGAccountDB.talents = nil
combat = true
fire("CHARACTER_POINTS_CHANGED")
fails(EZGGAccountDB.talents == nil, "no recording in combat")
combat = false
fire("PLAYER_REGEN_ENABLED")
fails(EZGGAccountDB.talents and EZGGAccountDB.talents.classes.HUNTER, "records after combat")

-- /ezgg talents says what it recorded.
TL.Record(true)
fails(table.concat(printed, "\n"):find("Recorded 3 hunter talents in 2 trees", 1, true), "loud record reports: " .. tostring(printed[#printed]))

-- Later clients: talentID, name, icon, selected, available, spellID.
function GetTalentInfo(tab, i)
    local t = trees[tab].talents[i]
    return t.id, t[1], t[2], true, true, 129600 + i
end
GetTalentLink = nil
TL.Record(false)
aim = EZGGAccountDB.talents.classes.HUNTER.tabs[2].talents[1]
fails(aim.talentID == 105007 and aim.name == "Careful Aim" and aim.spellID == 129601, "reads the later-client layout")

-- A client without the count functions, or one that answers 0, is read by probing the trees,
-- the way Raid readiness reads them.
local realTabInfo = GetTalentTabInfo
GetNumTalentTabs = function() return 0 end
GetNumTalents = nil
EZGGAccountDB.talents = nil
fails(TL.Record(false) == true, "no tree count: probes the trees instead")
local h = EZGGAccountDB.talents.classes.HUNTER
fails(#h.tabs == 2 and #h.tabs[1].talents == 2 and #h.tabs[2].talents == 1, "probing finds 2 trees and 3 talents")

-- Login before the talents have loaded: tried again until they're there.
local loaded = false
GetTalentTabInfo = function(tab) if loaded then return realTabInfo(tab) end return nil end
local reads = 0
local realRecord = TL.Record
TL.Record = function(loud)
    reads = reads + 1
    if reads == 2 then loaded = true end
    return realRecord(loud)
end
EZGGAccountDB.talents = nil
fire("PLAYER_LOGIN")
fails(EZGGAccountDB.talents and EZGGAccountDB.talents.classes.HUNTER, "recorded on a retry after login")
fails(reads == 2, "stopped retrying once recorded, got " .. reads .. " reads")
TL.Record = realRecord

-- Forever: no talent tabs at all. Class talents are one trait tree with the three classic
-- trees side by side (x around 1000-2800, 5000-6800, 9000-10900); node IDs are the talent IDs.
GetNumTalentTabs, GetTalentTabInfo, GetNumTalents, GetTalentInfo = nil, nil, nil, nil
local NODES = {
    [104960] = { x = 1620, y = 2130, rank = 5, max = 5, spell = 19552 }, -- Deadly Aspects (BM)
    [104961] = { x = 1620, y = 5730, rank = 0, max = 1, spell = 19574 }, -- Bestial Wrath (BM)
    [105007] = { x = 5620, y = 1530, rank = 5, max = 5, spell = 19407 }, -- MM
    [105008] = { x = 6220, y = 1530, rank = 30, max = 30, spell = 19408 }, -- MM (lumped for the test)
    [105050] = { x = 9680, y = 1530, rank = 6, max = 6, spell = 19498 }, -- SV
}
local SPELLS = { [19552] = "Deadly Aspects", [19574] = "Bestial Wrath", [19407] = "Improved Concussive Shot",
                 [19408] = "Lethal Shots", [19498] = "Deflection" }
C_ClassTalents = { GetActiveConfigID = function() return 77 end }
C_Traits = {
    GetConfigIDBySystemID = function(sys) return sys == 45 and 88 or nil end,
    GetConfigInfo = function(id) return id == 77 and { treeIDs = { 1091 } } or nil end,
    GetTreeNodes = function() local out = {} for id in pairs(NODES) do out[#out + 1] = id end return out end,
    GetNodeInfo = function(_, id) local n = NODES[id]
        return { posX = n.x, posY = n.y, currentRank = n.rank, maxRanks = n.max, entryIDs = { id * 10 } } end,
    GetEntryInfo = function(_, entryID) return { definitionID = entryID + 1 } end,
    GetDefinitionInfo = function(defID) return { spellID = NODES[(defID - 1) / 10].spell } end,
}
C_Spell = { GetSpellName = function(id) return SPELLS[id] end,
            GetSpellDescription = function(id) return "Does things (" .. id .. ")." end }
EZGGAccountDB.talents = nil
printed = {}
fails(TL.Record(true) == true, "records from the trait tree")
local tr = EZGGAccountDB.talents.classes.HUNTER.tabs
fails(#tr == 3, "split into 3 trees by position, got " .. #tr)
fails(tr[1].points == 5 and tr[2].points == 35 and tr[3].points == 6, "points per tree 5/35/6")
fails(tr[1].talents[1].talentID == 104960 and tr[1].talents[1].name == "Deadly Aspects"
    and tr[1].talents[1].rank == 5 and tr[1].talents[1].maxRank == 5, "node ID, name and rank kept")
fails(tr[1].talents[1].lines and tr[1].talents[1].lines[1]:find("19552", 1, true), "spell description kept")
local said = table.concat(printed, "\n")
fails(said:find("Recorded 5 hunter talents in 3 trees", 1, true), "loud: " .. said)
fails(said:find("Tree 1: Deadly Aspects 5/5", 1, true) and not said:find("Bestial Wrath", 1, true), "lists what you picked: " .. said)
-- A respec on Forever only fires TRAIT_CONFIG_UPDATED.
NODES[104960].rank, NODES[104961].rank = 4, 1
fire("TRAIT_CONFIG_UPDATED")
fails(EZGGAccountDB.talents.classes.HUNTER.tabs[1].talents[1].rank == 4, "respec recorded")
NODES[104960].rank, NODES[104961].rank = 5, 0
fire("TRAIT_CONFIG_UPDATED")
local pts = TL.PointsByTree()
fails(pts and pts[2] == 35, "points by tree for Raid readiness")
-- The Legacy Tree (profession perks) is never read as class talents.
C_ClassTalents.GetActiveConfigID = function() return 88 end
fails(TL.ReadTraits() == nil, "Legacy Tree ignored")
C_ClassTalents, C_Traits, C_Spell = nil, nil, nil

-- No talent API at all: nothing recorded, no error, and /ezgg talents says why.
GetNumTalentTabs, GetTalentTabInfo = nil, nil
fails(TL.Record(true) == false and printed[#printed]:find("no talent functions", 1, true),
    "no talent API: says so, got " .. tostring(printed[#printed]))

print("OK talents")
