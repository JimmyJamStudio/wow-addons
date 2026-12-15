local _, FP = ...

---------------------------------------------------------------------------
-- Gathering alerts: a pop-up when an herb, an ore vein or a skinnable corpse
-- is right next to you, only for the gathering professions you have and only
-- when your skill is high enough to gather it.
--
-- The game tells addons about a node only when it becomes your soft-interact
-- target (the thing your Interact key would use, roughly 10 yards). The
-- game's own minimap tracking (Find Herbs / Find Minerals) reaches further but
-- isn't readable by addons, so this is a close-range nudge, not a radar.
---------------------------------------------------------------------------
local G = {}
FP.Gather = G

local HERBALISM, MINING, SKINNING = 182, 186, 393
G.HERBALISM, G.MINING, G.SKINNING = HERBALISM, MINING, SKINNING

local PROF = {
    [HERBALISM] = { name = "Herbalism", key = "herbs", word = "Herb",
                    icon = "Interface\\Icons\\INV_Misc_Flower_02" },
    [MINING]    = { name = "Mining",    key = "ore",   word = "Ore",
                    icon = "Interface\\Icons\\Trade_Mining" },
    [SKINNING]  = { name = "Skinning",  key = "skin",  word = "Skin",
                    icon = "Interface\\Icons\\INV_Misc_Pelt_Wolf_01" },
}
G.PROF = PROF

-- Node name -> { profession, skill needed }.
local NODES = {}
local function add(prof, list)
    for name, skill in pairs(list) do NODES[name] = { prof = prof, skill = skill } end
end
add(HERBALISM, {
    ["Peacebloom"] = 1, ["Silverleaf"] = 1, ["Earthroot"] = 15, ["Mageroyal"] = 50,
    ["Briarthorn"] = 70, ["Stranglekelp"] = 85, ["Bruiseweed"] = 100, ["Wild Steelbloom"] = 115,
    ["Grave Moss"] = 120, ["Kingsblood"] = 125, ["Liferoot"] = 150, ["Fadeleaf"] = 160,
    ["Goldthorn"] = 170, ["Khadgar's Whisker"] = 185, ["Wintersbite"] = 195, ["Firebloom"] = 205,
    ["Purple Lotus"] = 210, ["Arthas' Tears"] = 220, ["Sungrass"] = 230, ["Blindweed"] = 235,
    ["Ghost Mushroom"] = 245, ["Gromsblood"] = 250, ["Golden Sansam"] = 260, ["Dreamfoil"] = 270,
    ["Mountain Silversage"] = 280, ["Plaguebloom"] = 285, ["Icecap"] = 290, ["Black Lotus"] = 300,
})
add(MINING, {
    ["Copper Vein"] = 1, ["Tin Vein"] = 65, ["Incendicite Mineral Vein"] = 65,
    ["Silver Vein"] = 75, ["Ooze Covered Silver Vein"] = 75, ["Lesser Bloodstone Deposit"] = 75,
    ["Iron Deposit"] = 125, ["Indurium Mineral Vein"] = 150,
    ["Gold Vein"] = 155, ["Ooze Covered Gold Vein"] = 155,
    ["Mithril Deposit"] = 175, ["Ooze Covered Mithril Deposit"] = 175,
    ["Truesilver Deposit"] = 230, ["Ooze Covered Truesilver Deposit"] = 230, ["Dark Iron Deposit"] = 230,
    ["Small Thorium Vein"] = 245, ["Ooze Covered Thorium Vein"] = 245,
    ["Rich Thorium Vein"] = 275, ["Ooze Covered Rich Thorium Vein"] = 275, ["Hakkari Thorium Vein"] = 275,
    ["Small Obsidian Chunk"] = 305, ["Large Obsidian Chunk"] = 305,
})
G.NODES = NODES

-- What a node is: its entry, or a guess for veins this list doesn't know (Forever's own).
function G.NodeInfo(name)
    if type(name) ~= "string" or name == "" then return nil end
    local n = NODES[name]
    if n then return n end
    if name:find(" Vein$") or name:find(" Deposit$") then return { prof = MINING, skill = nil } end
    return nil
end

---------------------------------------------------------------------------
-- Settings and safe reads (Midnight-era clients can hand back hidden values)
---------------------------------------------------------------------------
local function cfg()
    FP.db.gather = FP.db.gather or {}
    local c = FP.db.gather
    if c.herbs == nil then c.herbs = true end
    if c.ore == nil then c.ore = true end
    if c.skin == nil then c.skin = true end
    if c.chat == nil then c.chat = false end
    return c
end
G.Config = cfg

local function safeString(v)
    if type(v) ~= "string" then return nil end
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end

local function now() return (GetTime and GetTime()) or os.clock() end

local function call(fn, ...)
    if not fn then return nil end
    local ok, a, b = pcall(fn, ...)
    if ok then return a, b end
    return nil
end

---------------------------------------------------------------------------
-- Your gathering skills: { [skillLine] = skill } (bonus from gear included)
---------------------------------------------------------------------------
function G.Skills()
    local out = {}
    if GetProfessions and GetProfessionInfo then
        local res = { pcall(GetProfessions) }
        for i = 2, 7 do
            if res[1] and res[i] then
                local ok, _, _, skill, _, _, _, skillLine, modifier = pcall(GetProfessionInfo, res[i])
                if ok and PROF[skillLine] then out[skillLine] = (skill or 0) + (modifier or 0) end
            end
        end
        if next(out) then return out end
    end
    if GetNumSkillLines and GetSkillLineInfo then
        local byName = {}
        for id, p in pairs(PROF) do byName[p.name:lower()] = id end
        for i = 1, (call(GetNumSkillLines) or 0) do
            local ok, name, isHeader, _, rank, _, mod = pcall(GetSkillLineInfo, i)
            local id = ok and not isHeader and type(name) == "string" and byName[name:lower()]
            if id then out[id] = (rank or 0) + (mod or 0) end
        end
    end
    return out
end

-- Gathering colours: orange until +25, yellow until +50, green until +100, then grey.
function G.Color(skill, need)
    if not (skill and need) then return "|cffffffff" end
    local over = skill - need
    if over < 25 then return "|cffff8040" end
    if over < 50 then return "|cffffff00" end
    if over < 100 then return "|cff40c040" end
    return "|cff9d9d9d"
end

-- Skinning a corpse needs about level x 5 skill (x 10 below level 20).
function G.SkinSkill(level)
    level = tonumber(level)
    if not level or level < 1 then return nil end
    if level <= 10 then return 1 end
    if level <= 20 then return (level - 10) * 10 end
    return level * 5
end

---------------------------------------------------------------------------
-- What sits on the soft-interact slot right now
---------------------------------------------------------------------------
local function guidKind(guid)
    guid = safeString(guid)
    return guid and guid:match("^([^%-]+)%-") or nil
end

local function tooltipLines(unit)
    local out = {}
    if C_TooltipInfo and C_TooltipInfo.GetUnit then
        local data = call(C_TooltipInfo.GetUnit, unit)
        for _, l in ipairs(data and data.lines or {}) do
            local t = safeString(l.leftText)
            if t then out[#out + 1] = t end
        end
        if #out > 0 then return out end
    end
    if not CreateFrame then return out end
    G.scanTip = G.scanTip or CreateFrame("GameTooltip", "EZGGGatherScanTip", nil, "GameTooltipTemplate")
    local tip = G.scanTip
    tip:SetOwner(WorldFrame or UIParent, "ANCHOR_NONE")
    if not pcall(tip.SetUnit, tip, unit) then return out end
    for i = 1, tip:NumLines() or 0 do
        local fs = _G["EZGGGatherScanTipTextLeft" .. i]
        local t = fs and safeString(fs:GetText())
        if t then out[#out + 1] = t end
    end
    tip:Hide()
    return out
end

-- Which profession a corpse is for: Skinnable, or "Requires Herbalism/Mining".
local function corpseProfession(unit)
    local skin = _G.UNIT_SKINNABLE_LEATHER or "Skinnable"
    local herb = _G.UNIT_SKINNABLE_HERB or "Requires Herbalism"
    local rock = _G.UNIT_SKINNABLE_ROCK or "Requires Mining"
    for _, t in ipairs(tooltipLines(unit)) do
        if t == skin then return SKINNING end
        if t == herb then return HERBALISM end
        if t == rock then return MINING end
    end
    return nil
end

-- The name EZGG's collector saved for a world object you've gathered or opened before,
-- for when the game doesn't name the soft-interact object.
local function collectedName(guid)
    local id = guid and tonumber(guid:match("^[^%-]+%-[^%-]+%-[^%-]+%-[^%-]+%-[^%-]+%-(%d+)%-") or "")
    local C = FP.Collector
    if not (id and C and C.DB) then return nil end
    local ok, db = pcall(C.DB)
    local rec = ok and type(db) == "table" and db.objects and db.objects[id]
    return rec and safeString(rec.n) or nil
end

-- { prof, need, name, guid, corpse } for the soft-interact target, or nil.
-- Herbs and veins are world objects, not units: UnitExists can say no for them while
-- UnitGUID and UnitName still describe them, so an empty slot is one with neither.
-- eventGUID is the GUID PLAYER_SOFT_INTERACT_CHANGED passed, used when UnitGUID gives none.
function G.Inspect(unit, eventGUID)
    unit = unit or "softinteract"
    local guid = safeString(UnitGUID and call(UnitGUID, unit)) or safeString(eventGUID)
    local name = safeString(UnitName and call(UnitName, unit))
    if name == _G.UNKNOWNOBJECT then name = nil end
    if not guid and not name then return nil end
    local kind = guidKind(guid)
    if kind == "Creature" or kind == "Vehicle" then
        if not (UnitIsDead and call(UnitIsDead, unit)) then return nil end
        local prof = corpseProfession(unit)
        if not prof then return nil end
        local need = prof == SKINNING and G.SkinSkill(UnitLevel and call(UnitLevel, unit)) or nil
        return { prof = prof, need = need, name = name or "Corpse", guid = guid, corpse = true }
    end
    if kind and kind ~= "GameObject" and kind ~= "Object" then return nil end
    name = name or collectedName(guid)
    local node = G.NodeInfo(name)
    if not node then return nil end
    return { prof = node.prof, need = node.skill, name = name, guid = guid }
end

---------------------------------------------------------------------------
-- The alert
---------------------------------------------------------------------------
local seenGUID, seenName = {}, {}
local GUID_COOLDOWN, NAME_COOLDOWN = 120, 20

local function prune(t, age, at)
    for k, v in pairs(t) do if at - v > age then t[k] = nil end end
end

-- The pop-up text for a find, or nil when it shouldn't alert.
function G.AlertText(found, skills)
    if not found then return nil end
    local p = PROF[found.prof]
    if not p or not cfg()[p.key] then return nil end
    local skill = (skills or G.Skills())[found.prof]
    if not skill then return nil end                         -- profession not learned
    if found.need and skill < found.need then return nil end -- can't gather it yet
    local color = G.Color(skill, found.need)
    local word = found.corpse and (found.prof == SKINNING and "Skinnable" or p.word) or p.word
    return string.format("|T%s:0|t %s: %s%s|r", p.icon, word, color, found.name or p.name)
end

local function questObjectAlready(found)
    -- A node that's also a quest pickup already gets the quest alert.
    local QM = FP.QuestMarks
    if found.corpse or not (QM and QM.MatchObject) then return false end
    local id = found.guid and tonumber(found.guid:match("%-(%d+)%-%x+$") or "")
    local ok, hits = pcall(QM.MatchObject, id, found.name)
    return ok and hits ~= nil
end

-- /ezgg gather debug: print what the game reports for each soft-interact change, and why
-- it did or didn't alert. Session only.
G.debug = false

local function debugLine(unit, eventGUID, found, why)
    local guid = UnitGUID and call(UnitGUID, unit)
    local name = UnitName and call(UnitName, unit)
    FP:Print(string.format("|cff8a909eGather debug:|r guid=%s event=%s name=%s -> %s%s",
        tostring(safeString(guid) or guid), tostring(safeString(eventGUID) or eventGUID),
        tostring(safeString(name) or name),
        found and ((found.name or "?") .. " skill " .. tostring(found.need or "?")) or "not a node",
        why and (" (" .. why .. ")") or ""))
end

function G.Check(unit, eventGUID)
    if not FP.db then return nil end
    unit = unit or "softinteract"
    local found = G.Inspect(unit, eventGUID)
    local text = found and G.AlertText(found)
    local quest = text and questObjectAlready(found)
    if G.debug and (found or safeString(eventGUID) or (UnitGUID and call(UnitGUID, unit))) then
        debugLine(unit, eventGUID, found,
            found and (not text and "off, not learned or skill too low" or quest and "quest pickup alert instead") or nil)
    end
    if not text or quest then return nil end
    local t = now()
    if found.guid then
        if seenGUID[found.guid] and t - seenGUID[found.guid] < GUID_COOLDOWN then return nil end
        seenGUID[found.guid] = t
        prune(seenGUID, GUID_COOLDOWN, t)
    else
        local key = tostring(found.prof) .. ":" .. tostring(found.name)
        if seenName[key] and t - seenName[key] < NAME_COOLDOWN then return nil end
        seenName[key] = t
        prune(seenName, NAME_COOLDOWN, t)
    end
    if FP.db.screenAlert ~= false and FP.ScreenAlert then FP.ScreenAlert(text, 2.5, "discovery") end
    if cfg().chat then FP:Print(text) end
    if FP.db.sound and PlaySound and SOUNDKIT and (not FP.AlertSoundAllowed or FP.AlertSoundAllowed("discovery")) then
        local snd = SOUNDKIT.MAP_PING or SOUNDKIT.READY_CHECK
        if snd then pcall(PlaySound, snd, "Master") end
    end
    return text
end

FP:On("PLAYER_SOFT_INTERACT_CHANGED", function(_, _, newGUID) G.Check("softinteract", newGUID) end)

---------------------------------------------------------------------------
-- Soft-Interact: needed for any of this to work
---------------------------------------------------------------------------
local function getCVar(name)
    if C_CVar and C_CVar.GetCVar then return call(C_CVar.GetCVar, name) end
    return GetCVar and call(GetCVar, name)
end
local function setCVar(name, value)
    if C_CVar and C_CVar.SetCVar then return call(C_CVar.SetCVar, name, value) end
    return SetCVar and call(SetCVar, name, value)
end

-- On for mouse and keyboard play (2) or always (3).
function G.SoftInteractOn()
    return (tonumber(getCVar("SoftTargetInteract")) or 0) >= 2
end

-- Turns Soft-Interact on, all round you, with the game's icon floating over nodes.
function G.Setup()
    if InCombatLockdown and InCombatLockdown() then
        FP:Print("Can't change game settings in combat. Try again after the fight.")
        return false
    end
    setCVar("SoftTargetInteract", "3")
    setCVar("SoftTargetInteractArc", "2")
    setCVar("SoftTargetIconGameObject", "1")
    setCVar("SoftTargetIconInteract", "1")
    if FP.Tweaks and FP.Tweaks.Refresh then pcall(FP.Tweaks.Refresh) end
    FP:Print("Gathering alerts are ready: Soft-Interact is on, all round you, with an icon over nearby nodes.")
    return true
end

function G.SoftInteractOff()
    if InCombatLockdown and InCombatLockdown() then return false end
    setCVar("SoftTargetInteract", "0")
    if FP.Tweaks and FP.Tweaks.Refresh then pcall(FP.Tweaks.Refresh) end
    return true
end

function G.Status()
    local skills = G.Skills()
    local c = cfg()
    local parts = {}
    for _, id in ipairs({ HERBALISM, MINING, SKINNING }) do
        local p = PROF[id]
        if skills[id] then
            parts[#parts + 1] = string.format("%s %d (%s)", p.name, skills[id], c[p.key] and "|cff33f29eon|r" or "|cff808080off|r")
        end
    end
    if #parts == 0 then
        FP:Print("Gathering alerts: you have no gathering profession (Herbalism, Mining or Skinning).")
        return
    end
    FP:Print("Gathering alerts: " .. table.concat(parts, ", ") .. ".")
    if not G.SoftInteractOn() then
        FP:Print("|cffffd200Soft-Interact is off, so the game can't tell EZGG about nodes. Type /ezgg gather setup to turn it on.|r")
    end
end

-- Once per character: the tip, if a gatherer has Soft-Interact off.
FP:On("PLAYER_LOGIN", function()
    local c = cfg()
    if c.tipShown or G.SoftInteractOn() then return end
    if not next(G.Skills()) then return end
    c.tipShown = true
    FP:Print("Want a pop-up when an herb, ore vein or skinnable corpse is right next to you? "
        .. "Type |cffffd240/ezgg gather setup|r to turn on the game's Soft-Interact.")
end)
