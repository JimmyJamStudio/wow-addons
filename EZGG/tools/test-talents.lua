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
fails(printed[#printed] and printed[#printed]:find("Recorded 3 hunter talents in 2 trees", 1, true), "loud record reports: " .. tostring(printed[#printed]))

-- Later clients: talentID, name, icon, selected, available, spellID.
function GetTalentInfo(tab, i)
    local t = trees[tab].talents[i]
    return t.id, t[1], t[2], true, true, 129600 + i
end
GetTalentLink = nil
TL.Record(false)
aim = EZGGAccountDB.talents.classes.HUNTER.tabs[2].talents[1]
fails(aim.talentID == 105007 and aim.name == "Careful Aim" and aim.spellID == 129601, "reads the later-client layout")

-- No talent API at all: nothing recorded, no error.
GetNumTalentTabs = nil
fails(TL.Record(true) == false and printed[#printed]:find("No talents", 1, true), "no talent API: says so")

print("OK talents")
