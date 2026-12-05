-- Forever Planner: mark enemies for unfinished kill/drop quests with raid icons and an alert.
-- Picks up mobs as soon as possible via nameplates, mouseover, target, soft-target,
-- pet/party targets, combat log, and minimap vignettes.
--
-- Places a floating raid icon directly above each matching mob's nameplate (works solo,
-- in combat, and on WoW Forever 1.60.1 without Midnight restrictions) and also requests a
-- native server raid icon via SetRaidTarget when allowed (hiding the overlay automatically
-- if the native icon takes effect so icons never double up). Closest mobs are prioritized
-- first when assigning icons.
local _, FP = ...
local QM = {}
FP.QuestMarks = QM

local ICON_ORDER = { 8, 7, 1, 2, 3, 4, 6, 5 } -- Skull, Cross, Star, Circle, Diamond, Triangle, Square, Moon
local ICON_NAMES = {
    [1] = "Star", [2] = "Circle", [3] = "Diamond", [4] = "Triangle",
    [5] = "Moon", [6] = "Square", [7] = "Cross",   [8] = "Skull",
}
local ICON_BY_NAME = { cycle = 0, auto = 0, ["0"] = 0 }
for i, name in ipairs(ICON_NAMES) do
    ICON_BY_NAME[name:lower()] = i
    ICON_BY_NAME[tostring(i)] = i
end

-- Hostile-verified item range bands on WoW Era & Forever (from DBM calibration).
local RANGE_ITEMS = {
    { 8,   8149 },   -- Voodoo Charm
    { 13,  17626 },  -- Frostwolf Muzzle
    { 23,  17757 },  -- Amulet of Spirits
    { 28,  13289 },  -- Egan's Blaster
    { 33,  17202 },  -- Snowball
    { 38,  18904 },  -- Zorbin's Ultra-Shrinker
    { 48,  221316 }, -- Premo's Poise-Demanding Uniform
    { 103, 5418 },   -- Weapon of Mass Destruction
}

local GUID_COOLDOWN = 300      -- seconds before re-alerting for the exact same living mob
local OBJECTIVE_COOLDOWN = 300 -- alert once per quest objective per area visit (no camp spam)
local DEAD_TTL = 180           -- seconds to remember a dead GUID from the combat log
local LOOT_REMINDER_TTL = 90   -- seconds before an un-dismissed boss loot reminder auto-hides
local LOOT_DING_COOLDOWN = 5   -- seconds between loot-reminder dings (avoids AoE pull spam)
local PLATE_ICON_SIZE = 28
local LOOT_ICON = "Interface\\Icons\\INV_Misc_Bag_08"
local KILL_ICON = "Interface\\Icons\\INV_Sword_04"

local function cfg() return FP.db and FP.db.questMarks or {} end
local function now() return (GetTime and GetTime()) or os.clock() end

local function inInstance()
    if not IsInInstance then return false end
    local ok, inside = pcall(IsInInstance)
    return ok and inside and true or false
end

local function safeString(v)
    if type(v) ~= "string" then return nil end
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end

local function safeNumber(v)
    if type(v) ~= "number" then return nil end
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end

local function safeBool(v)
    if issecretvalue and issecretvalue(v) then return nil end
    return v and true or false
end

local function npcIDFromGUID(guid)
    guid = safeString(guid)
    if not guid then return nil end
    local kind, id = guid:match("^([^%-]+)%-[^%-]+%-[^%-]+%-[^%-]+%-[^%-]+%-(%d+)%-")
    if kind ~= "Creature" and kind ~= "Vehicle" then return nil end
    return tonumber(id)
end

local function objectIDFromGUID(guid)
    guid = safeString(guid)
    if not guid then return nil end
    local kind, id = guid:match("^([^%-]+)%-[^%-]+%-[^%-]+%-[^%-]+%-[^%-]+%-(%d+)%-")
    if kind ~= "GameObject" and kind ~= "Object" then return nil end
    return tonumber(id)
end

local function iconTexture(icon)
    if not icon or icon < 1 or icon > 8 then return nil end
    return "Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. icon
end

function QM.IconTag(icon)
    local tex = iconTexture(icon)
    if not tex then return "" end
    return "|T" .. tex .. ":0|t "
end

function QM.IconLabel(icon)
    icon = tonumber(icon) or 0
    if icon == 0 then return "Cycle (Skull, Cross, ...)" end
    return QM.IconTag(icon) .. (ICON_NAMES[icon] or ("Icon " .. icon))
end

function QM.IconChoices()
    local out = { { text = "|cff33ff99Cycle (Skull, Cross, Star...)|r", value = 0,
                    tip = "Cycles across raid icons (closest mobs first) so several quest mobs stay marked at once." } }
    for _, i in ipairs(ICON_ORDER) do
        out[#out + 1] = { text = QM.IconTag(i) .. ICON_NAMES[i], value = i }
    end
    return out
end

---------------------------------------------------------------------------
-- Objective parsing: unfinished quest kill (and optional drop) targets
---------------------------------------------------------------------------
local localizedKillSuffix
if type(_G.QUEST_MONSTERS_KILLED) == "string" then
    local after = _G.QUEST_MONSTERS_KILLED:match("%%s(.-):") or _G.QUEST_MONSTERS_KILLED:match("%%s(.-)%%d")
    if after then
        after = after:gsub("%s+$", ""):lower()
        if after ~= "" then localizedKillSuffix = after end
    end
end

-- "Kobold Vermin slain: 3/10" or "0/1 Hogger slain" -> "kobold vermin" / "hogger"
local function parseMobName(text)
    text = safeString(text)
    if not text or text == "" then return nil end
    local s = text
    s = s:gsub("%s*%(.-%)%s*$", "")
    s = s:gsub("^%s*%d+%s*/%s*%d+%s*", "")
    s = s:gsub("%s*:?%s*%d+%s*/%s*%d+%s*$", "")
    s = s:gsub("%s*%(.-%)%s*$", "")
    s = s:gsub("%s*:%s*$", "")
    local low = s:lower()
    low = low:gsub("%s+slain$", ""):gsub("%s+killed$", ""):gsub("%s+defeated$", ""):gsub("%s+destroyed$", "")
    if localizedKillSuffix and #low > #localizedKillSuffix and low:sub(-#localizedKillSuffix) == localizedKillSuffix then
        low = low:sub(1, -#localizedKillSuffix - 1)
    end
    low = low:gsub("^%s+", ""):gsub("%s+$", "")
    return low ~= "" and low or nil
end

local function isIncomplete(o)
    if not o then return false end
    if o.finished then return false end
    if o.numRequired and o.numRequired > 0 and (o.numFulfilled or 0) >= o.numRequired then
        return false
    end
    return true
end

local function progressText(o)
    if o and o.numRequired and o.numRequired > 0 then
        return string.format("%d/%d", o.numFulfilled or 0, o.numRequired)
    end
    return nil
end

local function lookupWithPlural(map, name)
    if not name or not map then return nil end
    local hit = map[name]
    if hit then return hit end
    hit = map[name .. "s"] or map[name .. "es"]
    if hit then return hit end
    if name:sub(-1) == "f" then
        hit = map[name:sub(1, -2) .. "ves"]
        if hit then return hit end
    elseif name:sub(-2) == "fe" then
        hit = map[name:sub(1, -3) .. "ves"]
        if hit then return hit end
    end
    return nil
end

local function addTarget(bucket, key, entry)
    if not key then return end
    local list = bucket[key]
    if not list then list = {}; bucket[key] = list end
    for _, e in ipairs(list) do
        if e.questID == entry.questID and e.label == entry.label then return end
    end
    list[#list + 1] = entry
end

local cache, dirty = nil, true

local function buildTargets()
    local out = { byNpcID = {}, byName = {}, byObjectID = {}, byObjectName = {}, list = {} }
    local c = cfg()
    if not c.on then return out end
    local QL = C_QuestLog
    if not (QL and QL.GetNumQuestLogEntries and QL.GetInfo) then return out end
    local LDB = _G.LibQuestieDB
    local Q = LDB and LDB.Quest
    local NPC = LDB and LDB.Npc
    local OBJ = LDB and LDB.Object
    local ITEM = LDB and LDB.Item

    local n = QL.GetNumQuestLogEntries()
    local currentZone = nil
    for i = 1, n or 0 do
        local info = QL.GetInfo(i)
        if info and info.isHeader then
            currentZone = safeString(info.title)
        end
        local qid = info and not info.isHeader and not info.isHidden and info.questID
        if qid and qid > 0 then
            local done = QL.IsComplete and select(2, pcall(QL.IsComplete, qid))
            if not done then
                local title = info.title or ("Quest " .. qid)
                local okObjs, objs = pcall(QL.GetQuestObjectives or function() return {} end, qid)
                objs = okObjs and type(objs) == "table" and objs or {}

                local unfinishedM, finishedM = {}, {}
                local unfinishedMByName = {}
                local finishedMCount = 0
                local unfinishedO, finishedO = {}, {}
                local unfinishedOByName = {}
                local finishedOCount = 0
                local unfinishedI, finishedI = {}, {}
                local unfinishedIByName = {}
                local finishedICount = 0

                for _, o in ipairs(objs) do
                    if o.type == "monster" then
                        local name = parseMobName(o.text)
                        if isIncomplete(o) then
                            local entry = {
                                questID = qid, title = title, name = name, zone = currentZone,
                                label = name or o.text or title,
                                progress = progressText(o),
                                req = o.numRequired or 0,
                            }
                            unfinishedM[#unfinishedM + 1] = entry
                            out.list[#out.list + 1] = entry
                            if name then
                                unfinishedMByName[name] = entry
                                addTarget(out.byName, name, entry)
                            end
                        elseif name then
                            finishedM[name] = true
                            finishedMCount = finishedMCount + 1
                        end
                    elseif o.type == "object" then
                        local name = parseMobName(o.text)
                        if isIncomplete(o) then
                            local entry = {
                                questID = qid, title = title, name = name, zone = currentZone,
                                label = name or o.text or title,
                                progress = progressText(o),
                                req = o.numRequired or 0,
                                object = true,
                            }
                            unfinishedO[#unfinishedO + 1] = entry
                            out.list[#out.list + 1] = entry
                            if name then
                                unfinishedOByName[name] = entry
                                addTarget(out.byObjectName, name, entry)
                            end
                        elseif name then
                            finishedO[name] = true
                            finishedOCount = finishedOCount + 1
                        end
                    elseif c.drops and o.type == "item" then
                        local name = parseMobName(o.text)
                        if isIncomplete(o) then
                            local entry = {
                                questID = qid, title = title, name = name, zone = currentZone,
                                label = name or o.text or title,
                                progress = progressText(o),
                                req = o.numRequired or 0,
                                drop = true,
                            }
                            unfinishedI[#unfinishedI + 1] = entry
                            if name then unfinishedIByName[name] = entry end
                        elseif name then
                            finishedI[name] = true
                            finishedICount = finishedICount + 1
                        end
                    end
                end

                -- QuestieDB: exact NPC IDs for creature kills, kill-credit groups, item drops, and ground objects.
                if Q and Q.objectives and (#unfinishedM > 0 or #unfinishedO > 0 or (c.drops and #unfinishedI > 0)) then
                    local okQ, qobjs = pcall(Q.objectives, qid)
                    if okQ and type(qobjs) == "table" then
                        local function resolveMonster(label, npcId)
                            local candidates = {}
                            local pLabel = parseMobName(label)
                            if pLabel then candidates[#candidates + 1] = pLabel end
                            if npcId and NPC and NPC.name then
                                local okN, npcName = pcall(NPC.name, npcId)
                                local pNpc = okN and parseMobName(npcName)
                                if pNpc and pNpc ~= pLabel then candidates[#candidates + 1] = pNpc end
                            end
                            for _, cand in ipairs(candidates) do
                                local hit = lookupWithPlural(unfinishedMByName, cand)
                                if hit then return hit end
                            end
                            for _, cand in ipairs(candidates) do
                                if lookupWithPlural(finishedM, cand) then return nil end
                            end
                            if finishedMCount == 0 and #unfinishedM > 0 then
                                return unfinishedM[1]
                            end
                            return nil
                        end

                        if #unfinishedM > 0 then
                            for _, cr in ipairs(qobjs[1] or {}) do
                                local npcId = type(cr) == "table" and cr[1] or cr
                                local label = type(cr) == "table" and cr[2] or nil
                                if type(npcId) == "number" then
                                    local entry = resolveMonster(label, npcId)
                                    if entry then addTarget(out.byNpcID, npcId, entry) end
                                end
                            end
                            for _, kc in ipairs(qobjs[5] or {}) do
                                if type(kc) == "table" then
                                    local ids, rootId, label = kc[1], kc[2], kc[3]
                                    local entry = resolveMonster(label, type(rootId) == "number" and rootId or nil)
                                    if entry then
                                        if type(ids) == "table" then
                                            for _, npcId in ipairs(ids) do
                                                if type(npcId) == "number" then addTarget(out.byNpcID, npcId, entry) end
                                            end
                                        end
                                        if type(rootId) == "number" then addTarget(out.byNpcID, rootId, entry) end
                                    end
                                end
                            end
                        end

                        if #unfinishedO > 0 then
                            for _, obj in ipairs(qobjs[2] or {}) do
                                local objId = type(obj) == "table" and obj[1] or obj
                                local label = type(obj) == "table" and obj[2] or nil
                                if type(objId) == "number" then
                                    local objName = OBJ and OBJ.name and select(2, pcall(OBJ.name, objId))
                                    local pLabel = parseMobName(label)
                                    local pObj = parseMobName(objName)
                                    local entry = (pLabel and lookupWithPlural(unfinishedOByName, pLabel))
                                        or (pObj and lookupWithPlural(unfinishedOByName, pObj))
                                    local isDone = not entry and (
                                        (pLabel and lookupWithPlural(finishedO, pLabel))
                                        or (pObj and lookupWithPlural(finishedO, pObj))
                                    )
                                    if not entry and not isDone and finishedOCount == 0 then
                                        entry = unfinishedO[1]
                                    end
                                    if entry then addTarget(out.byObjectID, objId, entry) end
                                end
                            end
                        end

                        if c.drops and #unfinishedI > 0 and ITEM then
                            for _, it in ipairs(qobjs[3] or {}) do
                                local itemID = type(it) == "table" and it[1] or it
                                local label = type(it) == "table" and it[2] or nil
                                if type(itemID) == "number" then
                                    local itemName = ITEM.name and select(2, pcall(ITEM.name, itemID))
                                    local pLabel = parseMobName(label)
                                    local pItem = parseMobName(itemName)
                                    local entry = (pLabel and lookupWithPlural(unfinishedIByName, pLabel))
                                        or (pItem and lookupWithPlural(unfinishedIByName, pItem))
                                    local isDone = not entry and (
                                        (pLabel and lookupWithPlural(finishedI, pLabel))
                                        or (pItem and lookupWithPlural(finishedI, pItem))
                                    )
                                    if not entry and not isDone and finishedICount == 0 then
                                        entry = unfinishedI[1]
                                    end
                                    if entry then
                                        local addedToList = false
                                        if ITEM.npcDrops then
                                            local okD, drops = pcall(ITEM.npcDrops, itemID)
                                            if okD and type(drops) == "table" and #drops > 0 then
                                                out.list[#out.list + 1] = entry
                                                addedToList = true
                                                for _, npcId in ipairs(drops) do
                                                    if type(npcId) == "number" then addTarget(out.byNpcID, npcId, entry) end
                                                end
                                            end
                                        end
                                        if ITEM.objectDrops then
                                            local okO, odrops = pcall(ITEM.objectDrops, itemID)
                                            if okO and type(odrops) == "table" and #odrops > 0 then
                                                local objEntry = {
                                                    questID = entry.questID, title = entry.title, name = entry.name,
                                                    zone = entry.zone, label = entry.label, progress = entry.progress,
                                                    req = entry.req, object = true,
                                                }
                                                if not addedToList then out.list[#out.list + 1] = objEntry end
                                                for _, objId in ipairs(odrops) do
                                                    if type(objId) == "number" then addTarget(out.byObjectID, objId, objEntry) end
                                                end
                                            end
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return out
end

function QM.Targets()
    if dirty or not cache then cache, dirty = buildTargets(), false end
    return cache
end

function QM.MatchMob(npcID, name)
    local t = QM.Targets()
    if npcID and t.byNpcID[npcID] then return t.byNpcID[npcID] end
    name = safeString(name)
    if not name or name == "" then return nil end
    return lookupWithPlural(t.byName, name:lower())
end

function QM.MatchObject(objectID, name)
    local t = QM.Targets()
    if objectID and t.byObjectID[objectID] then return t.byObjectID[objectID] end
    name = safeString(name)
    if not name or name == "" then return nil end
    return lookupWithPlural(t.byObjectName, name:lower())
end

---------------------------------------------------------------------------
-- Distance estimation (closest mobs prioritized first)
---------------------------------------------------------------------------
function QM.UnitDistance(unit)
    if not (unit and UnitExists and UnitExists(unit)) then return 9999 end
    if UnitDistanceSquared then
        local ok, d2, checked = pcall(UnitDistanceSquared, unit)
        d2 = ok and safeNumber(d2)
        if d2 and (checked == nil or safeBool(checked)) then
            return math.sqrt(math.max(0, d2))
        end
    end
    local itemRangeFn = (C_Item and C_Item.IsItemInRange) or IsItemInRange
    if itemRangeFn then
        for _, pair in ipairs(RANGE_ITEMS) do
            local ok, inRange = pcall(itemRangeFn, pair[2], unit)
            if ok and safeBool(inRange) == true then
                return pair[1]
            end
        end
    end
    if CheckInteractDistance then
        local ok3, near10 = pcall(CheckInteractDistance, unit, 3)
        if ok3 and safeBool(near10) == true then return 10 end
        local ok4, near28 = pcall(CheckInteractDistance, unit, 4)
        if ok4 and safeBool(near28) == true then return 28 end
    end
    return 150
end

---------------------------------------------------------------------------
-- Nameplate raid-icon overlays (works 100% solo & never blocked by 12.0)
---------------------------------------------------------------------------
local plateOverlays = {}  -- [plateFrame] = overlayFrame
local tokenToPlate = {}   -- [unitToken] = plateFrame

local function getNamePlate(unit)
    if not (unit and C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return nil end
    local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
    if not (ok and plate) then return nil end
    if plate.IsForbidden and plate:IsForbidden() then return nil end
    return plate
end

local function hidePlateOverlay(plate)
    local ov = plate and plateOverlays[plate]
    if ov then
        ov.icon = nil
        ov:Hide()
    end
end

local function hideTokenOverlay(unit)
    local plate = tokenToPlate[unit] or getNamePlate(unit)
    if plate then hidePlateOverlay(plate) end
    tokenToPlate[unit] = nil
end

local function plateAnchor(plate)
    local uf = plate and plate.UnitFrame
    if uf then
        if uf.name and uf.name.IsShown and uf.name:IsShown() then return uf.name end
        if uf.healthBar and uf.healthBar.IsShown and uf.healthBar:IsShown() then return uf.healthBar end
        if uf.HealthBarsContainer and uf.HealthBarsContainer.IsShown and uf.HealthBarsContainer:IsShown() then
            return uf.HealthBarsContainer
        end
    end
    return plate
end

local function showPlateOverlay(unit, icon)
    local plate = getNamePlate(unit)
    if not plate then return false end
    local tex = iconTexture(icon)
    if not tex then hidePlateOverlay(plate); return false end
    local anchor = plateAnchor(plate)
    local ov = plateOverlays[plate]
    if not ov then
        if not CreateFrame then return false end
        ov = CreateFrame("Frame", nil, plate)
        ov:SetSize(PLATE_ICON_SIZE, PLATE_ICON_SIZE)
        ov:SetFrameStrata("HIGH")
        ov:SetFrameLevel(12)
        if ov.EnableMouse then ov:EnableMouse(false) end
        ov:SetPoint("BOTTOM", anchor, "TOP", 0, 2)
        ov.tex = ov:CreateTexture(nil, "OVERLAY")
        ov.tex:SetAllPoints(ov)
        plateOverlays[plate] = ov
    else
        if ov:GetParent() ~= plate then ov:SetParent(plate) end
        ov:ClearAllPoints()
        ov:SetPoint("BOTTOM", anchor, "TOP", 0, 2)
    end
    if ov.icon ~= icon then
        ov.tex:SetTexture(tex)
        ov.icon = icon
    end
    ov:Show()
    tokenToPlate[unit] = plate
    return true
end

local function hideAllOverlays()
    for _, ov in pairs(plateOverlays) do
        ov.icon = nil
        ov:Hide()
    end
    tokenToPlate = {}
end

---------------------------------------------------------------------------
-- Unit tracking, raid icons, and alerts
---------------------------------------------------------------------------
local activePlates = {}      -- [unitToken] = true
local markedByUs = {}        -- [guid] = { icon = 1..8, at = time, native = bool }
local seenMobs = {}          -- [guid] = { npcID, name, hits, elite, at }
local alertedGUID = {}       -- [guid] = time
local alertedObj = {}        -- [questID:label] = time
local deadGUIDs = {}         -- [guid] = time
local lootReminders = {}     -- [questID:label] = { mob, title, label, progress, questID, at, ttl }
local lootRemindedGUID = {}  -- [guid] = time
local lastLootDing = 0
local lastMarkDing = 0
local lastAnnouncedInstance = nil
local progressSeen = nil     -- [questID:idx] = numFulfilled (nil until seeded at login)
local appliedMaxRange = false

-- Raise WoW's nameplate distance out of combat (tries 60, falls back to 41 if capped).
function QM.ApplyMaxRange(force)
    if not (cfg().on and cfg().maxRange) then return end
    if InCombatLockdown and InCombatLockdown() then return end
    local setCVar = (C_CVar and C_CVar.SetCVar) or SetCVar
    local getCVar = (C_CVar and C_CVar.GetCVar) or GetCVar
    if not (setCVar and getCVar) then return end
    if appliedMaxRange and not force then return end
    local okGet, raw = pcall(getCVar, "nameplateMaxDistance")
    local cur = okGet and tonumber(raw)
    if not cur or cur >= 60 then appliedMaxRange = true; return end
    pcall(setCVar, "nameplateMaxDistance", "60")
    local okAfter, rawAfter = pcall(getCVar, "nameplateMaxDistance")
    local after = okAfter and tonumber(rawAfter) or cur
    if after <= cur and cur < 41 then
        pcall(setCVar, "nameplateMaxDistance", "41")
    end
    appliedMaxRange = true
end

local function pruneOld(tbl, ttl)
    local count = 0
    for _ in pairs(tbl) do count = count + 1 end
    if count < 150 then return end
    local cutoff = now() - ttl
    for k, v in pairs(tbl) do
        local ts = type(v) == "table" and v.at or v
        if type(ts) == "number" and ts < cutoff then tbl[k] = nil end
    end
end

-- Never touch raid icons inside dungeons/raids (leave tank/leader marks strictly alone).
local function canSetNativeRaidTarget()
    if not SetRaidTarget then return false end
    if IsInRaid and IsInRaid() then return false end
    if inInstance() then return false end
    return true
end

-- True when another player outside your group has tagged or aggroed this mob.
local function isTakenByOther(unit)
    if not (unit and UnitExists and UnitExists(unit)) then return false end
    if UnitIsTapDenied and safeBool(UnitIsTapDenied(unit)) == true then return true end
    if UnitAffectingCombat and safeBool(UnitAffectingCombat(unit)) == true then
        local hasThreat = UnitThreatSituation and safeNumber(UnitThreatSituation("player", unit))
        if not hasThreat then
            local tgt = unit .. "target"
            if UnitExists(tgt) then
                local isPlayerOrPet = (UnitIsPlayer and safeBool(UnitIsPlayer(tgt)) == true)
                    or (UnitPlayerControlled and safeBool(UnitPlayerControlled(tgt)) == true)
                if isPlayerOrPet then
                    local mine = (UnitIsUnit and (safeBool(UnitIsUnit(tgt, "player")) or safeBool(UnitIsUnit(tgt, "pet"))))
                        or (UnitInParty and safeBool(UnitInParty(tgt)))
                        or (UnitInRaid and safeBool(UnitInRaid(tgt)))
                    if not mine then return true end
                end
            end
        end
    end
    return false
end

local function isValidMobUnit(unit)
    if not (unit and UnitExists and UnitExists(unit)) then return false end
    if UnitIsPlayer and safeBool(UnitIsPlayer(unit)) then return false end
    if UnitPlayerControlled and safeBool(UnitPlayerControlled(unit)) then return false end
    if UnitIsDeadOrGhost and safeBool(UnitIsDeadOrGhost(unit)) then return false end
    if UnitCanAttack and safeBool(UnitCanAttack("player", unit)) == false then return false end
    if isTakenByOther(unit) then return false end
    return true
end

local function nativeRaidIcon(unit)
    if not (GetRaidTargetIndex and unit and UnitExists and UnitExists(unit)) then return 0 end
    local ok, ri = pcall(GetRaidTargetIndex, unit)
    ri = ok and safeNumber(ri) or 0
    if ri >= 1 and ri <= 8 then return ri end
    return 0
end

local STATIC_UNITS = { "target", "mouseover", "focus", "softenemy", "pettarget", "targettarget",
                       "boss1", "boss2", "boss3", "boss4", "boss5" }

local function visibleUnits()
    local seen, list = {}, {}
    local function add(u)
        if u and not seen[u] then
            seen[u] = true
            list[#list + 1] = u
        end
    end
    for u in pairs(activePlates) do add(u) end
    if C_NamePlate and C_NamePlate.GetNamePlates then
        local ok, plates = pcall(C_NamePlate.GetNamePlates)
        if ok and type(plates) == "table" then
            for _, p in ipairs(plates) do
                local u = p.namePlateUnitToken or (p.UnitFrame and p.UnitFrame.unit)
                if u then
                    activePlates[u] = true
                    add(u)
                end
            end
        end
    end
    for _, u in ipairs(STATIC_UNITS) do add(u) end
    return list
end

local function formatQuestSummary(hits)
    local h = hits[1]
    local prog = h.progress and (" (" .. h.progress .. ")") or ""
    local extra = #hits > 1 and string.format(" (+%d more)", #hits - 1) or ""
    return h.title .. prog .. extra, prog
end

local function playDing()
    if not (FP.db and FP.db.sound and PlaySound and SOUNDKIT) then return end
    local snd = SOUNDKIT.MAP_PING or SOUNDKIT.ALARM_CLOCK_WARNING_3 or SOUNDKIT.READY_CHECK or SOUNDKIT.RAID_WARNING
    if snd then pcall(PlaySound, snd, "Master") end
end

local function maybeMarkDing()
    local c = cfg()
    if not (c.on and c.markSound ~= false) then return end
    local cd = tonumber(c.markSoundCooldown)
    if cd == nil then cd = 15 end
    local t = now()
    if t - lastMarkDing < cd then return end
    lastMarkDing = t
    playDing()
end

local function isEliteOrBoss(unit, npcID)
    if unit and UnitClassification then
        local ok, cls = pcall(UnitClassification, unit)
        cls = ok and safeString(cls)
        if cls == "worldboss" or cls == "rareelite" or cls == "elite" or cls == "rare" then return true end
    end
    local NPC = _G.LibQuestieDB and _G.LibQuestieDB.Npc
    if npcID and NPC and NPC.rank then
        local ok, rank = pcall(NPC.rank, npcID)
        if ok and type(rank) == "number" and rank >= 1 then return true end
    end
    return false
end

local function rememberMob(guid, npcID, name, hits, unit)
    if not guid or not hits then return end
    local prev = seenMobs[guid]
    seenMobs[guid] = {
        npcID = npcID or (prev and prev.npcID),
        name = name or (prev and prev.name),
        hits = hits,
        elite = (prev and prev.elite) or isEliteOrBoss(unit, npcID),
        at = now(),
    }
    pruneOld(seenMobs, GUID_COOLDOWN)
end

---------------------------------------------------------------------------
-- Personal Target Frame badge (works in dungeons without touching raid marks)
---------------------------------------------------------------------------
local targetBadge

local function targetFrameAnchor()
    return _G.ElvUF_Target or _G.SUFUnittarget or _G.TargetFrame
end

local function updateTargetBadge()
    local parent = targetFrameAnchor()
    if not (cfg().on and cfg().lootReminder ~= false and parent and UnitExists and UnitExists("target")) then
        if targetBadge then targetBadge:Hide() end
        return
    end
    if (UnitIsPlayer and safeBool(UnitIsPlayer("target")))
        or (UnitPlayerControlled and safeBool(UnitPlayerControlled("target")))
        or (UnitCanAttack and safeBool(UnitCanAttack("player", "target")) == false) then
        if targetBadge then targetBadge:Hide() end
        return
    end
    local dead = UnitIsDeadOrGhost and safeBool(UnitIsDeadOrGhost("target"))
    if not dead and isTakenByOther("target") then
        if targetBadge then targetBadge:Hide() end
        return
    end
    local guid = safeString(UnitGUID and UnitGUID("target"))
    local name = safeString(UnitName and UnitName("target"))
    local npcID = npcIDFromGUID(guid)
    local hits = QM.MatchMob(npcID, name)
    if not hits then
        if targetBadge then targetBadge:Hide() end
        return
    end

    local hasDrop = false
    for _, h in ipairs(hits) do
        if h.drop then hasDrop = true; break end
    end
    -- On a corpse, only keep the badge up if it still drops an unfinished quest item.
    if dead and not hasDrop then
        if targetBadge then targetBadge:Hide() end
        return
    end
    if not dead and guid then rememberMob(guid, npcID, name, hits, "target") end

    if not targetBadge then
        if not CreateFrame then return end
        targetBadge = CreateFrame("Frame", "ForeverPlannerTargetQuestBadge", parent)
        targetBadge:SetSize(22, 22)
        targetBadge:SetFrameStrata("HIGH")
        targetBadge:SetFrameLevel(15)
        targetBadge:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -6, -6)
        targetBadge.tex = targetBadge:CreateTexture(nil, "OVERLAY")
        targetBadge.tex:SetAllPoints(targetBadge)
        if targetBadge.EnableMouse then targetBadge:EnableMouse(true) end
        if targetBadge.SetScript then
            targetBadge:SetScript("OnEnter", function(self)
                if not (GameTooltip and self.hits) then return end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(self.dead and "Don't forget to loot!" or "Forever Planner: quest target", 1, 0.82, 0.2)
                for _, h in ipairs(self.hits) do
                    local prog = h.progress and (" (" .. h.progress .. ")") or ""
                    local kind = h.drop and " [drop]" or " [kill]"
                    GameTooltip:AddLine("  " .. h.title .. prog .. kind, 1, 1, 1)
                end
                GameTooltip:Show()
            end)
            targetBadge:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        end
    end
    targetBadge.hits = hits
    targetBadge.dead = dead
    targetBadge.tex:SetTexture(hasDrop and LOOT_ICON or KILL_ICON)
    targetBadge:Show()
end

---------------------------------------------------------------------------
-- Post-kill "Don't forget to loot!" reminder pill (bosses & dungeon drops)
---------------------------------------------------------------------------
local lootFrame

local function updateLootReminderUI()
    local t = now()
    local active = {}
    for key, r in pairs(lootReminders) do
        if t - r.at > (r.ttl or LOOT_REMINDER_TTL) then
            lootReminders[key] = nil
        else
            active[#active + 1] = r
        end
    end
    if #active == 0 or not cfg().on then
        if lootFrame then lootFrame:Hide() end
        return
    end
    table.sort(active, function(a, b) return a.at > b.at end)

    if not lootFrame then
        if not (CreateFrame and UIParent) then return end
        lootFrame = CreateFrame("Button", "ForeverPlannerLootReminder", UIParent)
        lootFrame:SetFrameStrata("DIALOG")
        lootFrame:SetPoint("TOP", UIParent, "TOP", 0, -185)
        lootFrame:SetSize(360, 32)
        if lootFrame.SetClampedToScreen then lootFrame:SetClampedToScreen(true) end
        if lootFrame.SetMovable then lootFrame:SetMovable(true) end
        if lootFrame.EnableMouse then lootFrame:EnableMouse(true) end
        if lootFrame.RegisterForDrag then lootFrame:RegisterForDrag("LeftButton") end
        if lootFrame.RegisterForClicks then lootFrame:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
        if FP.Theme then
            FP.Theme.Backdrop(lootFrame, FP.Theme.C.BG, FP.Theme.C.BORDER_MED, FP.Theme.C.GOLD)
        else
            local bg = lootFrame:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints()
            if bg.SetColorTexture then bg:SetColorTexture(0.06, 0.06, 0.09, 0.92) end
            local edge = lootFrame:CreateTexture(nil, "BORDER")
            edge:SetPoint("TOPLEFT"); edge:SetPoint("TOPRIGHT"); edge:SetHeight(2)
            if edge.SetColorTexture then edge:SetColorTexture(1, 0.82, 0.2, 0.9) end
        end
        lootFrame.text = lootFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        lootFrame.text:SetPoint("CENTER", 0, 0)
        if lootFrame.SetScript then
            lootFrame:SetScript("OnDragStart", function(self) self.dragging = true; if self.StartMoving then self:StartMoving() end end)
            lootFrame:SetScript("OnDragStop", function(self) if self.StopMovingOrSizing then self:StopMovingOrSizing() end end)
            lootFrame:SetScript("OnClick", function(self)
                if self.dragging then self.dragging = nil; return end
                lootReminders = {}
                self:Hide()
            end)
        end
    end

    local lines = {}
    local limit = math.min(#active, 3)
    for i = 1, limit do
        local r = active[i]
        local prog = r.progress and (" (" .. r.progress .. ")") or ""
        lines[#lines + 1] = string.format("|T%s:14|t |cffffd200LOOT %s|r — %s%s", LOOT_ICON, r.mob, r.label, prog)
    end
    lines[#lines + 1] = "|cff9d9d9dClick to dismiss  ·  clears automatically when looted|r"
    lootFrame.text:SetText(table.concat(lines, "\n"))
    local w = lootFrame.text.GetStringWidth and (lootFrame.text:GetStringWidth() + 28) or 360
    local h = lootFrame.text.GetStringHeight and (lootFrame.text:GetStringHeight() + 14) or (20 + limit * 18)
    lootFrame:SetSize(math.max(260, w), math.max(36, h))
    lootFrame:Show()

    if C_Timer and C_Timer.After then
        FP:Schedule("questmarks_loot_ttl", 10, updateLootReminderUI)
    end
end

function QM.ClearLootReminders()
    lootReminders = {}
    if lootFrame then lootFrame:Hide() end
end

local function onMobDied(guid, name)
    if not cfg().on then return end
    guid = safeString(guid)
    name = safeString(name)
    if not guid and not name then return end

    local t = now()
    if guid then
        deadGUIDs[guid] = t
        pruneOld(deadGUIDs, DEAD_TTL)
        if markedByUs[guid] then
            markedByUs[guid] = nil
            FP:Schedule("questmarks_rescan", 0.05, QM.RefreshVisible)
        end
    end

    local info = guid and seenMobs[guid]
    local npcID = (info and info.npcID) or npcIDFromGUID(guid)
    local mobName = name or (info and info.name)
    local hits = QM.MatchMob(npcID, mobName) or (info and info.hits)
    if not hits then return end
    if cfg().lootReminder == false then return end

    -- Collect unfinished quest-drop objectives for this dead mob.
    local dropHits = {}
    for _, h in ipairs(hits) do
        if h.drop then dropHits[#dropHits + 1] = h end
    end
    if #dropHits == 0 then return end
    if guid and lootRemindedGUID[guid] and t - lootRemindedGUID[guid] < GUID_COOLDOWN then return end

    -- Always remind inside dungeons, on single-item/boss drops (req == 1), or on elites/bosses.
    local inside = inInstance()
    local important = inside or (info and info.elite) or isEliteOrBoss(nil, npcID)
    if not important then
        for _, h in ipairs(dropHits) do
            if h.req == 1 then important = true; break end
        end
    end
    if not important then return end

    if guid then lootRemindedGUID[guid] = t; pruneOld(lootRemindedGUID, GUID_COOLDOWN) end
    local displayMob = mobName or dropHits[1].label or "Boss"
    for _, h in ipairs(dropHits) do
        local rkey = tostring(h.questID or 0) .. ":" .. tostring(h.label or "")
        lootReminders[rkey] = {
            mob = displayMob, title = h.title, label = h.label,
            progress = h.progress, questID = h.questID,
            at = t, ttl = (h.req == 1) and LOOT_REMINDER_TTL or 45,
        }
    end
    updateLootReminderUI()
    updateTargetBadge()

    if cfg().alert then
        local first = dropHits[1]
        local prog = first.progress and (" (" .. first.progress .. ")") or ""
        FP:Print(string.format("|cffffd200Don't forget to loot|r |T%s:0|t |cffffd200%s|r — %s%s",
            LOOT_ICON, displayMob, first.label, prog))
        if FP.db and FP.db.screenAlert and RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo then
            RaidNotice_AddMessage(RaidWarningFrame,
                string.format("|T%s:0|t LOOT %s! — %s%s", LOOT_ICON, displayMob, first.label, prog),
                ChatTypeInfo["RAID_WARNING"])
        end
        if t - lastLootDing >= LOOT_DING_COOLDOWN then
            lastLootDing = t
            playDing()
        end
    end
end

-- Dungeon-entry checklist: list any active quest targets belonging to this instance.
local function announceInstanceQuests()
    if not (cfg().on and inInstance()) then return end
    local instName, instType
    if GetInstanceInfo then
        local ok, n, ty = pcall(GetInstanceInfo)
        if ok then instName, instType = safeString(n), safeString(ty) end
    end
    if instType and instType ~= "party" and instType ~= "raid" then return end
    instName = instName or (GetRealZoneText and safeString(GetRealZoneText()))
    if not instName or instName == "" or instName == lastAnnouncedInstance then return end
    lastAnnouncedInstance = instName

    local lowInst = instName:lower()
    local matches = {}
    for _, e in ipairs(QM.Targets().list) do
        local z = e.zone and e.zone:lower()
        if z and (z == lowInst or z:find(lowInst, 1, true) or lowInst:find(z, 1, true)) then
            matches[#matches + 1] = e
        end
    end
    if #matches == 0 then return end
    FP:Print(string.format("%s quest targets (raid icons off in dungeons — target badge & boss loot reminders active):", instName))
    for _, e in ipairs(matches) do
        local prog = e.progress and (" (" .. e.progress .. ")") or ""
        local kind = e.object and " |cff9d9d9d[pickup]|r" or (e.drop and " |cff9d9d9d[drop]|r" or "")
        DEFAULT_CHAT_FRAME:AddMessage(string.format("  |cffffd200%s|r — %s%s%s", e.label, e.title, prog, kind))
    end
end

-- Ground pickup detection via Blizzard's Soft-Interact (works in open world AND dungeons!).
function QM.InspectSoftInteract()
    if not cfg().on then return false end
    local guid = safeString(UnitGUID and UnitGUID("softinteract"))
    local objID = objectIDFromGUID(guid)
    local name = safeString(UnitName and UnitName("softinteract"))
    if name == _G.UNKNOWNOBJECT then name = nil end
    if not objID and not name then return false end
    if not name and objID then
        local OBJ = _G.LibQuestieDB and _G.LibQuestieDB.Object
        if OBJ and OBJ.name then
            local okN, n = pcall(OBJ.name, objID)
            if okN then name = safeString(n) end
        end
    end
    local hits = QM.MatchObject(objID, name)
    if not hits then return false end

    if cfg().alert then
        local t = now()
        local h = hits[1]
        local objKey = "obj:" .. tostring(h.questID or 0) .. ":" .. tostring(h.label or name or objID or "")
        if (guid and alertedGUID[guid] and t - alertedGUID[guid] < GUID_COOLDOWN)
            or (alertedObj[objKey] and t - alertedObj[objKey] < OBJECTIVE_COOLDOWN) then
            return true
        end
        if guid then alertedGUID[guid] = t; pruneOld(alertedGUID, GUID_COOLDOWN) end
        alertedObj[objKey] = t; pruneOld(alertedObj, OBJECTIVE_COOLDOWN)

        local summary, prog = formatQuestSummary(hits)
        local display = name or h.label or "Quest pickup"
        FP:Print(string.format("Quest pickup nearby: |T%s:0|t |cffffd200%s|r — %s", LOOT_ICON, display, summary))
        if FP.db and FP.db.screenAlert and RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo then
            RaidNotice_AddMessage(RaidWarningFrame,
                string.format("|T%s:0|t Quest pickup right here: %s%s", LOOT_ICON, display, prog),
                ChatTypeInfo["RAID_WARNING"])
        end
        playDing()
    end
    return true
end

-- Alert once (with a crisp ding) when a quest objective's mob is first spotted in the area.
local function maybeAlert(guid, npcID, name, hits, icon, early)
    if not (cfg().on and cfg().alert) then return end
    local t = now()
    if guid and alertedGUID[guid] and t - alertedGUID[guid] < GUID_COOLDOWN then return end
    local h = hits[1]
    local objKey = h and (tostring(h.questID or 0) .. ":" .. tostring(h.label or name or npcID or ""))
    if objKey and alertedObj[objKey] and t - alertedObj[objKey] < OBJECTIVE_COOLDOWN then return end

    if guid then alertedGUID[guid] = t; pruneOld(alertedGUID, GUID_COOLDOWN) end
    if objKey then alertedObj[objKey] = t; pruneOld(alertedObj, OBJECTIVE_COOLDOWN) end

    local summary, prog = formatQuestSummary(hits)
    local tag = QM.IconTag(icon)
    local mob = name or (h and h.label) or "Quest enemy"
    local verb = early and "Quest mob nearby: " or "Quest mob spotted: "
    FP:Print(string.format("%s%s|cffffd200%s|r — %s", verb, tag, mob, summary))

    if FP.db and FP.db.screenAlert and RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo then
        local lead = early and "Quest mob nearby: " or "Quest mob: "
        RaidNotice_AddMessage(RaidWarningFrame, tag .. lead .. mob .. prog, ChatTypeInfo["RAID_WARNING"])
    end
    lastMarkDing = t
    playDing()
end

-- Silent on-screen update when a tracked kill or drop objective advances (no sound spam).
local function checkProgress(silentSeed)
    local QL = C_QuestLog
    if not (QL and QL.GetNumQuestLogEntries and QL.GetInfo and QL.GetQuestObjectives) then return end
    local c = cfg()
    local nextSeen = {}
    local canNotify = not silentSeed and progressSeen ~= nil and c.on and c.alert
        and FP.db and FP.db.screenAlert and RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo

    local n = QL.GetNumQuestLogEntries()
    for i = 1, n or 0 do
        local info = QL.GetInfo(i)
        local qid = info and not info.isHeader and not info.isHidden and info.questID
        if qid and qid > 0 then
            local okObjs, objs = pcall(QL.GetQuestObjectives, qid)
            if okObjs and type(objs) == "table" then
                for idx, o in ipairs(objs) do
                    if o.type == "monster" or o.type == "object" or (c.drops and o.type == "item") then
                        local key = qid .. ":" .. idx
                        local cur = o.numFulfilled or 0
                        local req = o.numRequired or 0
                        local prev = progressSeen and progressSeen[key]
                        nextSeen[key] = cur
                        local advanced = prev ~= nil and cur > prev
                        if advanced then
                            -- Auto-clear any matching post-kill loot reminder once looted!
                            local pName = parseMobName(o.text)
                            local rkey = tostring(qid) .. ":" .. tostring(pName or o.text or info.title or "")
                            if lootReminders[rkey] then
                                lootReminders[rkey] = nil
                                updateLootReminderUI()
                            else
                                for lk, lr in pairs(lootReminders) do
                                    if lr.questID == qid then
                                        lootReminders[lk] = nil
                                        updateLootReminderUI()
                                    end
                                end
                            end
                        end
                        if canNotify and advanced and req > 0 then
                            local text = safeString(o.text)
                            local done = o.finished or cur >= req
                            local msg = text or string.format("%s: %d/%d", info.title or "Quest", cur, req)
                            if done then
                                msg = "|cff33ff99" .. msg .. " (Done!)|r"
                            end
                            RaidNotice_AddMessage(RaidWarningFrame, msg, ChatTypeInfo["RAID_WARNING"])
                        end
                    end
                end
            end
        end
    end
    progressSeen = nextSeen
end

-- Apply a chosen icon to a unit: native raid marker when in a party, plus a floating
-- nameplate raid icon whenever the unit has a nameplate and no native raid icon.
local function applyIconToUnit(unit, guid, icon, allowReplace)
    if not (cfg().raidIcon and icon and icon >= 1 and icon <= 8) then return nil end
    local existing = nativeRaidIcon(unit)
    if existing >= 1 and existing <= 8 and not (allowReplace and existing ~= icon) then
        -- Native raid icon already visible on this mob; don't overwrite foreign marks or double-draw.
        hideTokenOverlay(unit)
        return existing
    end

    local setNative = false
    if canSetNativeRaidTarget() then
        local can = true
        if CanBeRaidTarget then
            local okCan, res = pcall(CanBeRaidTarget, unit)
            if okCan and safeBool(res) == false then can = false end
        end
        if can then
            pcall(SetRaidTarget, unit, icon)
            if nativeRaidIcon(unit) == icon then
                setNative = true
            end
        end
    end

    local newlyMarked = guid and not markedByUs[guid]
    if setNative then
        hideTokenOverlay(unit)
    else
        -- Show floating raid icon right above the mob's nameplate (works solo & immediately).
        showPlateOverlay(unit, icon)
    end

    if guid then
        markedByUs[guid] = { icon = icon, at = now(), native = setNative }
        pruneOld(markedByUs, GUID_COOLDOWN)
    end
    return icon, newlyMarked
end

-- Gather all currently visible living quest mobs, deduplicated by GUID and sorted
-- closest-first, then assign raid icons in distance priority.
function QM.RefreshVisible()
    if not cfg().on then
        hideAllOverlays()
        if targetBadge then targetBadge:Hide() end
        return
    end

    updateTargetBadge()

    -- Inside dungeons/raids: leave raid icons completely off so tank/leader marks stay clean.
    -- Still remember visible quest mobs/bosses so post-kill "LOOT!" reminders fire cleanly.
    if inInstance() then
        hideAllOverlays()
        for _, u in ipairs(visibleUnits()) do
            if isValidMobUnit(u) then
                local guid = safeString(UnitGUID and UnitGUID(u))
                local name = safeString(UnitName and UnitName(u))
                local npcID = npcIDFromGUID(guid)
                local hits = QM.MatchMob(npcID, name)
                if hits and guid then rememberMob(guid, npcID, name, hits, u) end
            end
        end
        return
    end

    local byGuid = {}
    local mobs = {}
    local activePlateSeen = {}
    local foreignNative = {}

    for _, u in ipairs(visibleUnits()) do
        local isPlate = u:match("^nameplate%d+$") ~= nil
        if isPlate then activePlateSeen[u] = true end
        if isValidMobUnit(u) then
            local guid = safeString(UnitGUID and UnitGUID(u))
            local name = safeString(UnitName and UnitName(u))
            local npcID = npcIDFromGUID(guid)
            local nat = nativeRaidIcon(u)
            local hits = QM.MatchMob(npcID, name)
            if hits and guid then
                rememberMob(guid, npcID, name, hits, u)
                local entry = byGuid[guid]
                if not entry then
                    local dist = QM.UnitDistance(u)
                    local isTarget = UnitIsUnit and safeBool(UnitIsUnit(u, "target"))
                    entry = {
                        guid = guid, npcID = npcID, name = name, hits = hits,
                        unit = u, plateUnit = isPlate and u or nil,
                        dist = dist, isTarget = isTarget and true or false,
                        native = nat,
                    }
                    byGuid[guid] = entry
                    mobs[#mobs + 1] = entry
                else
                    if isPlate and not entry.plateUnit then entry.plateUnit = u end
                    if entry.native == 0 then entry.native = nat end
                end
            else
                if nat >= 1 and nat <= 8 then foreignNative[nat] = true end
                if isPlate then hideTokenOverlay(u) end
            end
        elseif isPlate then
            hideTokenOverlay(u)
            local guid = safeString(UnitGUID and UnitGUID(u))
            if guid and markedByUs[guid] then
                if markedByUs[guid].native and canSetNativeRaidTarget() and nativeRaidIcon(u) == markedByUs[guid].icon then
                    pcall(SetRaidTarget, u, 0)
                end
                markedByUs[guid] = nil
            end
        end
    end

    -- Hide overlays on any nameplate tokens no longer active.
    for u in pairs(tokenToPlate) do
        if not activePlateSeen[u] then hideTokenOverlay(u) end
    end

    -- Sort closest to the player first (tie-break: current target, then existing icon, then GUID).
    table.sort(mobs, function(a, b)
        if a.dist ~= b.dist then return a.dist < b.dist end
        if a.isTarget ~= b.isTarget then return a.isTarget end
        local am, bm = markedByUs[a.guid], markedByUs[b.guid]
        if (am ~= nil) ~= (bm ~= nil) then return am ~= nil end
        return a.guid < b.guid
    end)

    if not cfg().raidIcon then
        hideAllOverlays()
        for _, m in ipairs(mobs) do
            maybeAlert(m.guid, m.npcID, m.name, m.hits, nil, false)
        end
        return
    end

    local pref = tonumber(cfg().icon) or 0
    local usedNative = {}
    for k in pairs(foreignNative) do usedNative[k] = true end
    for _, m in ipairs(mobs) do
        if m.native >= 1 and m.native <= 8 then usedNative[m.native] = true end
    end

    -- Assign icons closest-first!
    -- * Fixed icon mode (pref 1..8): mark the closest mob (preserving any foreign/player mark).
    -- * Cycle mode (pref == 0): closest 8 get Skull, Cross, Star, Circle, Diamond, Triangle, Square, Moon;
    --   any additional mobs #9+ on nameplates wrap cleanly in overlay mode so every nearby mob is visible.
    local usedCycle = {}
    for k in pairs(usedNative) do usedCycle[k] = true end

    for idx, m in ipairs(mobs) do
        local targetUnit = m.plateUnit or m.unit
        local chosen, newlyMarked
        local isOurNative = markedByUs[m.guid] and markedByUs[m.guid].native and m.native == markedByUs[m.guid].icon
        if m.native >= 1 and m.native <= 8 and not (idx == 1 and isOurNative and pref == 0 and m.native ~= ICON_ORDER[1] and not usedCycle[ICON_ORDER[1]]) then
            chosen = m.native
            hideTokenOverlay(targetUnit)
        elseif pref >= 1 and pref <= 8 then
            if idx == 1 and not usedNative[pref] then
                chosen, newlyMarked = applyIconToUnit(targetUnit, m.guid, pref)
            else
                if m.plateUnit then hideTokenOverlay(m.plateUnit) end
            end
        else
            local prev = markedByUs[m.guid] and markedByUs[m.guid].icon
            local icon
            -- Keep the closest free mob on Skull (ICON_ORDER[1]) when available;
            -- otherwise preserve existing icons on farther mobs so they don't shuffle.
            if idx == 1 and not usedCycle[ICON_ORDER[1]] then
                icon = ICON_ORDER[1]
            elseif prev and not usedCycle[prev] then
                icon = prev
            else
                for _, cand in ipairs(ICON_ORDER) do
                    if not usedCycle[cand] then icon = cand; break end
                end
            end
            if icon then
                usedCycle[icon] = true
                chosen, newlyMarked = applyIconToUnit(targetUnit, m.guid, icon, isOurNative)
            elseif m.plateUnit then
                local wrapIcon = ICON_ORDER[((idx - 1) % #ICON_ORDER) + 1]
                newlyMarked = not markedByUs[m.guid]
                showPlateOverlay(m.plateUnit, wrapIcon)
                markedByUs[m.guid] = { icon = wrapIcon, at = now(), native = false }
                chosen = wrapIcon
            end
        end
        maybeAlert(m.guid, m.npcID, m.name, m.hits, chosen, false)
        if newlyMarked then maybeMarkDing() end
    end

    -- Keep distance priority fresh while multiple quest mobs are on screen.
    if #mobs > 1 and C_Timer and C_Timer.After then
        FP:Schedule("questmarks_dist", 1.0, function()
            if cfg().on and next(activePlates) ~= nil then QM.RefreshVisible() end
        end)
    end
end

function QM.InspectUnit(unit)
    if not cfg().on then return false end
    if unit == "target" then updateTargetBadge() end
    if not isValidMobUnit(unit) then
        if unit and unit:match("^nameplate%d+$") then hideTokenOverlay(unit) end
        return false
    end
    local guid = safeString(UnitGUID and UnitGUID(unit))
    local name = safeString(UnitName and UnitName(unit))
    local npcID = npcIDFromGUID(guid)
    local hits = QM.MatchMob(npcID, name)
    if not hits then
        if unit:match("^nameplate%d+$") then hideTokenOverlay(unit) end
        return false
    end
    rememberMob(guid, npcID, name, hits, unit)
    if inInstance() then return true end
    -- Re-evaluate visible mobs sorted by distance so closest mobs always get top icons immediately.
    QM.RefreshVisible()
    return true
end

-- Early detection from combat log or minimap vignettes (no unit token yet).
function QM.InspectEarly(guid, name)
    if not cfg().on then return false end
    guid = safeString(guid)
    name = safeString(name)
    local npcID = npcIDFromGUID(guid)
    if not npcID then return false end
    if deadGUIDs[guid] and now() - deadGUIDs[guid] < DEAD_TTL then return false end
    local hits = QM.MatchMob(npcID, name)
    if not hits then return false end
    rememberMob(guid, npcID, name, hits, nil)
    if inInstance() then return true end

    -- If the mob is already visible as a unit token, mark it right away instead of alert-only.
    if UnitGUID then
        for _, u in ipairs(visibleUnits()) do
            if UnitExists and UnitExists(u) and safeString(UnitGUID(u)) == guid then
                return QM.InspectUnit(u)
            end
        end
    end
    maybeAlert(guid, npcID, name, hits, nil, true)
    return true
end

function QM.ScanVisible()
    QM.RefreshVisible()
end

-- Remove raid icons that we placed on mobs whose quest objective is now done (or when turned off).
local function cleanupMarks(forceAll)
    if forceAll then hideAllOverlays() end
    if not (SetRaidTarget and GetRaidTargetIndex and UnitGUID) then
        if forceAll then markedByUs = {} end
        return
    end
    if not canSetNativeRaidTarget() then
        if forceAll then markedByUs = {} end
        return
    end
    for _, u in ipairs(visibleUnits()) do
        if UnitExists and UnitExists(u) then
            local guid = safeString(UnitGUID(u))
            local mine = guid and markedByUs[guid]
            if mine and mine.native then
                local stillNeeded = false
                if not forceAll and cfg().on and cfg().raidIcon and isValidMobUnit(u) then
                    local name = safeString(UnitName and UnitName(u))
                    stillNeeded = QM.MatchMob(npcIDFromGUID(guid), name) ~= nil
                end
                if not stillNeeded then
                    if nativeRaidIcon(u) == mine.icon then
                        pcall(SetRaidTarget, u, 0)
                    end
                    markedByUs[guid] = nil
                end
            end
        end
    end
    if forceAll then markedByUs = {} end
end

function QM.ClearMarks()
    cleanupMarks(true)
end

function QM.Changed(silentSeed)
    dirty = true
    FP:Schedule("questmarks", 0.1, function()
        checkProgress(silentSeed)
        cleanupMarks(false)
        QM.RefreshVisible()
    end)
end

---------------------------------------------------------------------------
-- Unit tooltip: show which unfinished quest needs this mob
---------------------------------------------------------------------------
local function addUnitLines(tt, unit, guid)
    if not cfg().on then return end
    if unit and not isValidMobUnit(unit) then return end
    guid = safeString(guid or (unit and UnitGUID and UnitGUID(unit)))
    local name = safeString(unit and UnitName and UnitName(unit))
    local npcID = npcIDFromGUID(guid)
    if not npcID and not name then return end
    local hits = QM.MatchMob(npcID, name)
    if not hits then return end
    tt:AddLine("Forever Planner: quest kill", 0.2, 1, 0.6)
    for _, h in ipairs(hits) do
        local prog = h.progress and (" (" .. h.progress .. ")") or ""
        local kind = h.drop and " [drop]" or ""
        tt:AddLine("  " .. h.title .. prog .. kind, 1, 0.82, 0.5)
    end
    tt:Show()
end

---------------------------------------------------------------------------
-- Slash command: /fp marks [on|off|drops|clear|test|icon <name>]
---------------------------------------------------------------------------
function QM.Command(rest)
    rest = (rest or ""):match("^%s*(.-)%s*$")
    local sub, arg = rest:match("^(%S*)%s*(.-)%s*$")
    sub = (sub or ""):lower()

    if sub == "on" then
        FP.db.questMarks.on = true
        QM.Changed()
        FP:Print("Quest mob marking is on.")
        return
    elseif sub == "off" then
        FP.db.questMarks.on = false
        cleanupMarks(true)
        QM.ClearLootReminders()
        if targetBadge then targetBadge:Hide() end
        FP:Print("Quest mob marking is off.")
        return
    elseif sub == "clear" then
        QM.ClearMarks()
        QM.ClearLootReminders()
        FP:Print("Cleared Forever Planner's raid icons and loot reminders.")
        return
    elseif sub == "drops" then
        FP.db.questMarks.drops = not FP.db.questMarks.drops
        QM.Changed()
        FP:Print("Marking quest-item drop mobs is " .. (FP.db.questMarks.drops and "on." or "off."))
        if FP.UI then FP.UI.Update() end
        return
    elseif sub == "debug" then
        local u = (UnitExists and UnitExists("target")) and "target" or nil
        if not u then FP:Print("Target a mob first, then run /fp marks debug."); return end
        local guid = safeString(UnitGUID(u))
        local name = safeString(UnitName(u))
        local npcID = npcIDFromGUID(guid)
        local hits = QM.MatchMob(npcID, name)
        local plate = getNamePlate(u)
        FP:Print(string.format("Target: %s (npcID=%s, dist=%.1f, nativeIcon=%d, plate=%s, matched=%s)",
            tostring(name), tostring(npcID), QM.UnitDistance(u), nativeRaidIcon(u),
            plate and "yes" or "no", hits and hits[1].title or "no"))
        return
    elseif sub == "test" then
        playDing()
        if FP.db and FP.db.screenAlert and RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo then
            RaidNotice_AddMessage(RaidWarningFrame, QM.IconTag(8) .. "Quest kill: Test Mob (1/10)", ChatTypeInfo["RAID_WARNING"])
        end
        FP:Print("Test alert played (sound: " .. (FP.db.sound and "on" or "off") .. ").")
        return
    elseif sub == "icon" then
        local pick = ICON_BY_NAME[(arg or ""):lower()]
        if pick == nil then
            FP:Print("Usage: /fp marks icon <cycle|skull|cross|star|circle|diamond|triangle|square|moon>")
            return
        end
        FP.db.questMarks.icon = pick
        QM.RefreshVisible()
        FP:Print("Quest mob icon set to: " .. QM.IconLabel(pick))
        if FP.UI then FP.UI.Update() end
        return
    end

    local c = cfg()
    local t = QM.Targets()
    local npcCount = 0
    for _ in pairs(t.byNpcID) do npcCount = npcCount + 1 end
    local getCVar = (C_CVar and C_CVar.GetCVar) or GetCVar
    local npDist = getCVar and tonumber(select(2, pcall(getCVar, "nameplateMaxDistance")))
    FP:Print(string.format("Quest kill marks: %s  (icon: %s, alerts: %s, drops: %s%s%s).",
        c.on and "|cff40ff40on|r" or "|cff808080off|r",
        QM.IconLabel(c.icon),
        c.alert and "on" or "off",
        c.drops and "on" or "off",
        npDist and (", range: " .. math.floor(npDist) .. " yd") or "",
        npcCount > 0 and (", " .. npcCount .. " QuestieDB NPC IDs") or ""))

    if not c.on then
        FP:Print("Turn it on with /fp marks on or in /fp options.")
        return
    end
    if #t.list == 0 then
        FP:Print("No unfinished enemy kill quests in your quest log right now.")
    else
        for _, e in ipairs(t.list) do
            local prog = e.progress and (" (" .. e.progress .. ")") or ""
            local kind = e.object and " |cff9d9d9d[pickup]|r" or (e.drop and " |cff9d9d9d[drop]|r" or "")
            DEFAULT_CHAT_FRAME:AddMessage(string.format("  |cffffd200%s|r — %s%s%s", e.label, e.title, prog, kind))
        end
    end
    if GetCVar and GetCVar("nameplateShowEnemies") ~= "1" then
        FP:Print("|cffffd200Note:|r enemy nameplates are off — press |cffffffffV|r to turn them on so raid icons appear above quest mobs automatically.")
    end
    FP:Print("|cff9d9d9dCommands: /fp marks on|off|drops|clear|test, /fp marks icon <cycle|skull|cross|star|...>|r")
end

---------------------------------------------------------------------------
-- Events: pick up quest mobs as soon as possible
---------------------------------------------------------------------------
FP:On("PLAYER_LOGIN", function()
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tt, d)
            if not (tt and tt.AddLine) then return end
            local unit = tt.GetUnit and select(2, tt:GetUnit())
            pcall(addUnitLines, tt, unit, d and d.guid)
        end)
    elseif GameTooltip and GameTooltip.HookScript then
        GameTooltip:HookScript("OnTooltipSetUnit", function(tt)
            local unit = tt.GetUnit and select(2, tt:GetUnit())
            if unit then pcall(addUnitLines, tt, unit) end
        end)
    end
    QM.ApplyMaxRange(false)
    QM.Changed(true)
end)

FP:On("PLAYER_REGEN_ENABLED", function()
    if not appliedMaxRange then QM.ApplyMaxRange(false) end
end)

FP:On("PLAYER_ENTERING_WORLD", function()
    activePlates = {}
    alertedObj = {}
    hideAllOverlays()
    QM.ClearLootReminders()
    pruneOld(alertedGUID, GUID_COOLDOWN)
    pruneOld(markedByUs, GUID_COOLDOWN)
    pruneOld(seenMobs, GUID_COOLDOWN)
    pruneOld(deadGUIDs, DEAD_TTL)
    pruneOld(lootRemindedGUID, GUID_COOLDOWN)
    QM.Changed(true)
    if inInstance() then
        FP:Schedule("questmarks_inst", 1.5, announceInstanceQuests)
    else
        lastAnnouncedInstance = nil
    end
end)

FP:On("ZONE_CHANGED_NEW_AREA", function()
    alertedObj = {}
end)

-- Immediate triggers (zero delay)
FP:On("NAME_PLATE_UNIT_ADDED", function(_, unit)
    if unit then
        activePlates[unit] = true
        QM.InspectUnit(unit)
    end
end)

FP:On("NAME_PLATE_UNIT_REMOVED", function(_, unit)
    if unit then
        activePlates[unit] = nil
        hideTokenOverlay(unit)
        FP:Schedule("questmarks_rescan", 0.05, QM.RefreshVisible)
    end
end)

FP:On("UPDATE_MOUSEOVER_UNIT", function() QM.InspectUnit("mouseover") end)
FP:On("PLAYER_TARGET_CHANGED", function() QM.InspectUnit("target") end)
FP:On("PLAYER_SOFT_ENEMY_CHANGED", function() QM.InspectUnit("softenemy") end)
FP:On("PLAYER_SOFT_INTERACT_CHANGED", function() QM.InspectSoftInteract() end)
FP:On("PLAYER_FOCUS_CHANGED", function() QM.InspectUnit("focus") end)
FP:On("INSTANCE_ENCOUNTER_ENGAGE_UNIT", function()
    if not cfg().on then return end
    for i = 1, 5 do QM.InspectUnit("boss" .. i) end
end)
FP:On("RAID_TARGET_UPDATE", function()
    if cfg().on then FP:Schedule("questmarks_rescan", 0.05, QM.RefreshVisible) end
end)

local WATCHED_HEALTH = { target = true, focus = true, boss1 = true, boss2 = true, boss3 = true, boss4 = true, boss5 = true }
FP:On("UNIT_HEALTH", function(_, unit)
    if not (cfg().on and unit and WATCHED_HEALTH[unit]) then return end
    if UnitExists and UnitExists(unit) and UnitIsDeadOrGhost and safeBool(UnitIsDeadOrGhost(unit)) then
        local guid = safeString(UnitGUID and UnitGUID(unit))
        local name = safeString(UnitName and UnitName(unit))
        if guid or name then onMobDied(guid, name) end
    end
    if unit == "target" then updateTargetBadge() end
end)

FP:On("UNIT_DIED", function(_, guid) onMobDied(guid, nil) end)
FP:On("PARTY_KILL", function(_, _, targetGUID) onMobDied(targetGUID, nil) end)
FP:On("BOSS_KILL", function(_, _, encounterName)
    if not cfg().on then return end
    local name = safeString(encounterName)
    if name then onMobDied(nil, name) end
end)

local WATCHED_TARGETERS = { pet = true, target = true, party1 = true, party2 = true, party3 = true, party4 = true }
FP:On("UNIT_TARGET", function(_, unit)
    if not (cfg().on and unit) then return end
    if WATCHED_TARGETERS[unit] then
        QM.InspectUnit(unit .. "target")
    elseif activePlates[unit] then
        -- A visible mob switched target (e.g. aggroed by another player): move icons right away.
        FP:Schedule("questmarks_rescan", 0.08, QM.RefreshVisible)
    end
end)

for _, ev in ipairs({ "UNIT_FLAGS", "UNIT_THREAT_LIST_UPDATE" }) do
    FP:On(ev, function(_, unit)
        if cfg().on and unit and activePlates[unit] then
            FP:Schedule("questmarks_rescan", 0.08, QM.RefreshVisible)
        end
    end)
end

-- Early range detection via combat log, plus freeing icons as soon as a marked mob dies.
local DEATH_EVENTS = { UNIT_DIED = true, UNIT_DESTROYED = true, PARTY_KILL = true, SPELL_INSTAKILL = true }
FP:On("COMBAT_LOG_EVENT_UNFILTERED", function()
    if not (cfg().on and CombatLogGetCurrentEventInfo) then return end
    local ok, _, subEvent, _, srcGUID, srcName, _, _, dstGUID, dstName = pcall(CombatLogGetCurrentEventInfo)
    if not ok then return end
    if DEATH_EVENTS[subEvent] then
        onMobDied(dstGUID, dstName)
        return
    end
    local sGUID = safeString(srcGUID)
    local dGUID = safeString(dstGUID)
    if (sGUID and markedByUs[sGUID]) or (dGUID and markedByUs[dGUID]) then
        FP:Schedule("questmarks_rescan", 0.08, QM.RefreshVisible)
    end
    if sGUID then QM.InspectEarly(sGUID, srcName) end
    if dGUID then QM.InspectEarly(dGUID, dstName) end
end)

-- Very early detection when a named/rare quest mob appears on the minimap vignette list.
local function scanVignettes()
    if not (cfg().on and C_VignetteInfo and C_VignetteInfo.GetVignettes and C_VignetteInfo.GetVignetteInfo) then return end
    local ok, list = pcall(C_VignetteInfo.GetVignettes)
    if not (ok and type(list) == "table") then return end
    for _, vguid in ipairs(list) do
        local okI, info = pcall(C_VignetteInfo.GetVignetteInfo, vguid)
        if okI and type(info) == "table" and info.objectGUID then
            QM.InspectEarly(info.objectGUID, info.name)
        end
    end
end
FP:On("VIGNETTE_MINIMAP_UPDATED", scanVignettes)
FP:On("VIGNETTES_UPDATED", scanVignettes)

for _, ev in ipairs({ "QUEST_LOG_UPDATE", "QUEST_TURNED_IN", "QUEST_REMOVED", "QUEST_WATCH_UPDATE" }) do
    FP:On(ev, function() QM.Changed(false) end)
end
FP:On("QUEST_ACCEPTED", function() QM.Changed(true) end)
FP:On("UNIT_QUEST_LOG_CHANGED", function() QM.Changed(false) end, "player")
