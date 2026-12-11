-- EZGG: mark enemies for unfinished kill/drop quests with raid icons and an alert.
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

local GUID_COOLDOWN = 300       -- seconds before re-alerting for the exact same living mob
local OBJECTIVE_COOLDOWN = 300  -- alert once per mob kill objective per area visit (no camp spam)
local PICKUP_COOLDOWN = 3.5        -- short anti-flutter debounce for ground pickups when GUID is hidden
local PICKUP_POST_LOOT_GRACE = 1.8 -- quiet window after looting so a despawning bush doesn't re-alert
local PICKUP_GUID_COOLDOWN = 25    -- seconds before re-alerting for the exact same unlooted ground object
local PICKUP_CHAT_COOLDOWN = 45 -- keep chat clean while screen alert + ding fire on every new pickup
local DEAD_TTL = 180            -- seconds to remember a dead GUID from the combat log
local LOOT_REMINDER_TTL = 90   -- seconds before an un-dismissed boss loot reminder auto-hides
local LOOT_DING_COOLDOWN = 5   -- seconds between loot-reminder dings (avoids AoE pull spam)
local PLATE_ICON_SIZE = 28
local LOOT_ICON = "Interface\\Icons\\INV_Misc_Bag_08"
local KILL_ICON = "Interface\\Icons\\INV_Sword_04"
local TORCH_ICON = "Interface\\Icons\\INV_Torch_Lit"
local MIDNIGHT_PROTECTED = (_G.C_Secrets ~= nil) or (_G.C_CombatLogSecure ~= nil) or (type(GetBuildInfo) == "function" and select(4, GetBuildInfo()) == 16001)

-- Critical dungeon-mechanic mobs that receive a personal glowing nameplate beacon,
-- screen alert + ding, target badge, and post-kill loot reminder inside instances
-- (never calls SetRaidTarget so tank/leader marks stay 100% untouched).
local DUNGEON_MECHANIC_MOBS = {
    {
        key          = "brd_flame_keeper",
        npcIDs       = { [9956] = true },
        names        = {
            ["shadowforge flame keeper"] = true,
            ["flame keeper"]             = true,
            ["shadowforge torchkeeper"]  = true,
            ["torchkeeper"]              = true,
            ["torch keeper"]             = true,
        },
        instance     = "blackrock depths",
        badge        = "TORCH!",
        icon         = TORCH_ICON,
        title        = "BRD Lyceum: Light 2 Braziers",
        label        = "Shadowforge Torch",
        drop         = true,
        req          = 1,
        dropperCount = 1,
        mechanic     = true,
    },
}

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
            -- pcall's 2nd return is the error message on failure: only a real true counts.
            local done = false
            if QL.IsComplete then
                local okC, isDone = pcall(QL.IsComplete, qid)
                done = okC and isDone == true
            end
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

                for idx, o in ipairs(objs) do
                    if o.type == "monster" then
                        local name = parseMobName(o.text)
                        if isIncomplete(o) then
                            local entry = {
                                questID = qid, objIndex = idx, title = title, name = name, zone = currentZone,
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
                                questID = qid, objIndex = idx, title = title, name = name, zone = currentZone,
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
                                questID = qid, objIndex = idx, title = title, name = name, zone = currentZone,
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
                                    if entry then
                                        addTarget(out.byObjectID, objId, entry)
                                        if type(objName) == "string" and objName ~= "" then
                                            addTarget(out.byObjectName, objName:lower(), entry)
                                        end
                                    end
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
                                                entry.dropperCount = (entry.dropperCount or 0) + #drops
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
                                                    questID = entry.questID, objIndex = entry.objIndex, title = entry.title, name = entry.name,
                                                    zone = entry.zone, label = entry.label, progress = entry.progress,
                                                    req = entry.req, object = true,
                                                }
                                                if not addedToList then out.list[#out.list + 1] = objEntry end
                                                for _, objId in ipairs(odrops) do
                                                    if type(objId) == "number" then
                                                        addTarget(out.byObjectID, objId, objEntry)
                                                        if OBJ and OBJ.name then
                                                            local okON, oName = pcall(OBJ.name, objId)
                                                            oName = okON and safeString(oName) or nil
                                                            if oName then addTarget(out.byObjectName, oName:lower(), objEntry) end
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
        end
    end
    return out
end

function QM.Targets()
    if dirty or not cache then cache, dirty = buildTargets(), false end
    return cache
end

local function currentInstanceLower()
    if GetInstanceInfo then
        local ok, n = pcall(GetInstanceInfo)
        n = ok and safeString(n)
        if n and n ~= "" then return n:lower() end
    end
    if GetRealZoneText then
        local ok, z = pcall(GetRealZoneText)
        z = ok and safeString(z)
        if z and z ~= "" then return z:lower() end
    end
    return ""
end

function QM.MatchMechanic(npcID, name)
    local c = cfg()
    if c.on == false or c.dungeonHelpers == false then return nil end
    local low = safeString(name)
    low = low and low:lower() or nil
    local inst
    for _, m in ipairs(DUNGEON_MECHANIC_MOBS) do
        local idHit = npcID and m.npcIDs and m.npcIDs[npcID]
        local nameHit = false
        if not idHit and low and m.names and m.names[low] then
            if m.instance then
                if inst == nil then inst = currentInstanceLower() end
                if inst:find(m.instance, 1, true) then nameHit = true end
            else
                nameHit = true
            end
        end
        if idHit or nameHit then
            return { m }
        end
    end
    return nil
end

function QM.MatchMob(npcID, name)
    local mech = QM.MatchMechanic(npcID, name)
    if not mech and FP.Secrets and FP.Secrets.MatchSecretMob then
        mech = FP.Secrets.MatchSecretMob(npcID, name)
    end
    local t = QM.Targets()
    local qHits
    if npcID and t.byNpcID[npcID] then
        qHits = t.byNpcID[npcID]
    else
        local s = safeString(name)
        if s and s ~= "" then
            qHits = lookupWithPlural(t.byName, s:lower())
        end
    end
    if mech and qHits then
        local merged = { mech[1] }
        for _, h in ipairs(qHits) do merged[#merged + 1] = h end
        return merged
    end
    return mech or qHits
end

function QM.MatchObject(objectID, name)
    local t = QM.Targets()
    if objectID and t.byObjectID[objectID] then return t.byObjectID[objectID] end
    name = safeString(name)
    if name and name ~= "" then
        local hit = lookupWithPlural(t.byObjectName, name:lower())
        if hit then return hit end
    end
    if FP.Secrets and FP.Secrets.MatchSecretObject then
        return FP.Secrets.MatchSecretObject(objectID, name)
    end
    return nil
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
    -- IsItemInRange on non-friendly units is restricted in combat (like CheckInteractDistance).
    local restricted = false
    if InCombatLockdown and InCombatLockdown() then
        local okF, friend = pcall(UnitIsFriend, "player", unit)
        restricted = not (okF and safeBool(friend) == true)
    end
    if itemRangeFn and not restricted then
        for _, pair in ipairs(RANGE_ITEMS) do
            local ok, inRange = pcall(itemRangeFn, pair[2], unit)
            if ok and safeBool(inRange) == true then
                return pair[1]
            end
        end
    end
    -- Never call CheckInteractDistance in combat lockdown (protected in Midnight 12.0).
    if CheckInteractDistance and not (InCombatLockdown and InCombatLockdown()) then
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
        ov.mechKey = nil
        if ov.mechRing then ov.mechRing:Hide() end
        if ov.mechTag then ov.mechTag:Hide() end
        ov:Hide()
    end
end

local function hideTokenOverlay(unit)
    local plate = tokenToPlate[unit] or getNamePlate(unit)
    if plate then hidePlateOverlay(plate) end
    tokenToPlate[unit] = nil
end

local function ensurePlateOverlay(plate)
    local ov = plateOverlays[plate]
    if not ov then
        if not CreateFrame then return nil end
        ov = CreateFrame("Frame", nil, plate)
        ov:SetSize(PLATE_ICON_SIZE, PLATE_ICON_SIZE)
        ov:SetFrameStrata("HIGH")
        ov:SetFrameLevel(12)
        if ov.EnableMouse then ov:EnableMouse(false) end
        ov:SetPoint("BOTTOM", plate, "TOP", 0, 2)
        ov.tex = ov:CreateTexture(nil, "OVERLAY")
        ov.tex:SetAllPoints(ov)
        plateOverlays[plate] = ov
    else
        if ov:GetParent() ~= plate then ov:SetParent(plate) end
        ov:ClearAllPoints()
        ov:SetPoint("BOTTOM", plate, "TOP", 0, 2)
    end
    return ov
end

local function showPlateOverlay(unit, icon)
    local plate = getNamePlate(unit)
    if not plate then return false, nil end
    local tex = iconTexture(icon)
    if not tex then hidePlateOverlay(plate); return false, nil end
    local ov = ensurePlateOverlay(plate)
    if not ov then return false, nil end
    ov:SetSize(PLATE_ICON_SIZE, PLATE_ICON_SIZE)
    if ov.mechRing then ov.mechRing:Hide() end
    if ov.mechTag then ov.mechTag:Hide() end
    ov.mechKey = nil
    if ov.tex.SetTexCoord then ov.tex:SetTexCoord(0, 1, 0, 1) end
    if ov.icon ~= icon then
        ov.tex:SetTexture(tex)
        ov.icon = icon
    end
    ov:Show()
    tokenToPlate[unit] = plate
    return true, plate
end

-- High-visibility glowing beacon + pill label above critical dungeon-mechanic mobs (e.g. BRD Flame Keeper).
local function showMechanicOverlay(unit, mech)
    local plate = getNamePlate(unit)
    if not (plate and mech) then return false, nil end
    local ov = ensurePlateOverlay(plate)
    if not ov then return false, nil end
    ov:SetSize(34, 34)
    ov.icon = nil
    if not ov.mechRing then
        local ring = CreateFrame("Frame", nil, ov)
        ring:SetPoint("TOPLEFT", ov, "TOPLEFT", -2, 2)
        ring:SetPoint("BOTTOMRIGHT", ov, "BOTTOMRIGHT", 2, -2)
        if ring.SetFrameLevel then ring:SetFrameLevel(11) end
        if ring.EnableMouse then ring:EnableMouse(false) end
        local bg = ring:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        if bg.SetColorTexture then bg:SetColorTexture(1.0, 0.58, 0.08, 0.95) end
        ov.mechRing = ring
    end
    if not ov.mechTag then
        local tag = CreateFrame("Frame", nil, ov)
        tag:SetSize(64, 16)
        tag:SetPoint("BOTTOM", ov, "TOP", 0, 3)
        if tag.SetFrameLevel then tag:SetFrameLevel(13) end
        if tag.EnableMouse then tag:EnableMouse(false) end
        local tbg = tag:CreateTexture(nil, "BACKGROUND")
        tbg:SetAllPoints()
        if tbg.SetColorTexture then tbg:SetColorTexture(0.10, 0.05, 0.02, 0.92) end
        local top = tag:CreateTexture(nil, "BORDER")
        top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(1)
        if top.SetColorTexture then top:SetColorTexture(1.0, 0.65, 0.12, 0.95) end
        local bot = tag:CreateTexture(nil, "BORDER")
        bot:SetPoint("BOTTOMLEFT"); bot:SetPoint("BOTTOMRIGHT"); bot:SetHeight(1)
        if bot.SetColorTexture then bot:SetColorTexture(1.0, 0.65, 0.12, 0.95) end
        tag.fs = tag:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        tag.fs:SetPoint("CENTER", 0, 0)
        ov.mechTag = tag
    end
    if ov.mechKey ~= mech.key then
        ov.tex:SetTexture(mech.icon or TORCH_ICON)
        if ov.tex.SetTexCoord then ov.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
        local label = mech.badge or "TARGET!"
        ov.mechTag.fs:SetText("|cffffb830" .. label .. "|r")
        local w = ov.mechTag.fs.GetStringWidth and (ov.mechTag.fs:GetStringWidth() + 14) or 64
        ov.mechTag:SetSize(math.max(54, w), 16)
        ov.mechKey = mech.key
    end
    ov.mechRing:Show()
    ov.mechTag:Show()
    ov:Show()
    tokenToPlate[unit] = plate
    return true, plate
end

local function hideAllOverlays()
    for _, ov in pairs(plateOverlays) do
        ov.icon = nil
        ov.mechKey = nil
        if ov.mechRing then ov.mechRing:Hide() end
        if ov.mechTag then ov.mechTag:Hide() end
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
local alertedPickup = {}     -- [objKey] = time (short cooldown for ground pickups; cleared on loot!)
local alertedPickupChat = {} -- [objKey] = time (rate-limits chat print without hiding banner/ding)
local deadGUIDs = {}         -- [guid] = time
local lootedGUIDs = {}       -- [guid] = time (corpses & ground pickups already looted by player)
local activeLootGUIDs = {}   -- GUIDs seen in the currently open loot window
local activeLootMob = nil    -- dead target name seen when loot window opened
local lastLootClosedAt = 0   -- timestamp of most recent loot/pickup advance (anti-re-alert grace)
local lootReminders = {}     -- [questID:label] = { guid, mob, title, label, progress, questID, at, ttl }
local lootRemindedGUID = {}  -- [guid] = time
local lastLootDing = 0
local lastMarkDing = 0
local lastAnnouncedInstance = nil
local progressSeen = nil     -- [questID:idx] = numFulfilled (nil until seeded at login)
local appliedMaxRange = false
local remindedNameplatesOff = false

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

-- Never touch raid icons inside dungeons/raids (leave tank/leader marks strictly alone)
-- or on Midnight 12.0 / Forever 1.60.1 where SetRaidTarget is protected (ADDON_ACTION_FORBIDDEN).
local function canSetNativeRaidTarget()
    if MIDNIGHT_PROTECTED then return false end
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

-- Query live C_QuestLog progress for an entry so banners & tooltips never show
-- a stale cached count (e.g. 10/30 right after looting to 12/30).
local function liveObjectiveState(h)
    if not h then return nil, false end
    local QL = C_QuestLog
    if h.questID and h.objIndex and QL and QL.GetQuestObjectives then
        local ok, objs = pcall(QL.GetQuestObjectives, h.questID)
        local o = ok and type(objs) == "table" and objs[h.objIndex]
        if o then
            local done = not isIncomplete(o)
            local prog = progressText(o)
            if prog then h.progress = prog end
            return prog, done
        end
    end
    return h.progress, false
end

local function formatQuestSummary(hits)
    local h = hits[1]
    local liveProg = liveObjectiveState(h)
    local prog = liveProg and (" (" .. liveProg .. ")") or ""
    local extra = #hits > 1 and string.format(" (+%d more)", #hits - 1) or ""
    return h.title .. prog .. extra, prog
end

local function playDing()
    if not (FP.db and FP.db.sound and PlaySound and SOUNDKIT) then return end
    local snd = SOUNDKIT.MAP_PING or SOUNDKIT.ALARM_CLOCK_WARNING_3 or SOUNDKIT.READY_CHECK or SOUNDKIT.RAID_WARNING
    if snd then pcall(PlaySound, snd, "Master") end
end

local function playerInCombat()
    if InCombatLockdown and InCombatLockdown() then return true end
    if UnitAffectingCombat and safeBool(select(2, pcall(UnitAffectingCombat, "player"))) == true then return true end
    return false
end

local function maybeMarkDing()
    local c = cfg()
    if not (c.on and c.markSound ~= false) then return end
    -- Keep fights quiet: icons still mark nearby quest mobs silently while you're in combat.
    if playerInCombat() then return end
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
    -- On a corpse, only keep the badge up if it still drops an unfinished quest item
    -- and hasn't already been looted by you.
    if dead and (not hasDrop or (guid and lootedGUIDs[guid])) then
        if targetBadge then targetBadge:Hide() end
        return
    end
    if not dead and guid then rememberMob(guid, npcID, name, hits, "target") end

    if not targetBadge then
        if not CreateFrame then return end
        targetBadge = CreateFrame("Frame", "EZGGTargetQuestBadge", parent)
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
                GameTooltip:AddLine(self.dead and "Don't forget to loot!" or "EZGG: quest target", 1, 0.82, 0.2)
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
    local mechIcon = hits[1] and hits[1].mechanic and hits[1].icon
    targetBadge.tex:SetTexture(mechIcon or (hasDrop and LOOT_ICON or KILL_ICON))
    targetBadge:Show()
end

---------------------------------------------------------------------------
-- Post-kill "Don't forget to loot!" reminder pill (bosses & dungeon drops)
---------------------------------------------------------------------------
local lootFrame

local function showScreenAlert(msg)
    if not (msg and FP.db and FP.db.screenAlert) then return end
    if FP.ScreenAlert then
        FP.ScreenAlert(msg)
    elseif RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo then
        RaidNotice_AddMessage(RaidWarningFrame, msg, ChatTypeInfo["RAID_WARNING"])
    end
end

local lootPreviewing = false
local function ensureLootFrame()
    if lootFrame then return lootFrame end
    if not (CreateFrame and UIParent) then return nil end
    lootFrame = CreateFrame("Button", "EZGGLootReminder", UIParent)
    lootFrame:SetFrameStrata("DIALOG")
    lootFrame:SetPoint("TOP", UIParent, "TOP", 0, -205)
    lootFrame:SetSize(360, 38)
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
        lootFrame:SetScript("OnDragStop", function(self)
            if self.StopMovingOrSizing then self:StopMovingOrSizing() end
            if FP.Layout then FP.Layout.SaveHUD("lootReminder", self) end
        end)
        lootFrame:SetScript("OnClick", function(self)
            if self.dragging then self.dragging = nil; return end
            lootReminders = {}
            self:Hide()
        end)
    end
    if FP.Layout then FP.Layout.ApplyHUD("lootReminder", lootFrame) end
    lootFrame:Hide()
    return lootFrame
end

local function updateLootReminderUI()
    if lootPreviewing then
        local f = ensureLootFrame()
        if f then
            f.text:SetText(string.format("|T%s:14|t |cffffd200LOOT Princess Theradras|r — Quest Item (0/1)\n|cff9d9d9dClick to dismiss  ·  clears automatically when looted|r", LOOT_ICON))
            local w = f.text.GetStringWidth and (f.text:GetStringWidth() + 28) or 360
            local h = f.text.GetStringHeight and (f.text:GetStringHeight() + 14) or 40
            f:SetSize(math.max(260, w), math.max(36, h))
            f:Show()
        end
        return
    end
    local t = now()
    local active = {}
    for k, r in pairs(lootReminders) do
        if t - r.at > (r.ttl or LOOT_REMINDER_TTL) then
            lootReminders[k] = nil
        else
            active[#active + 1] = r
        end
    end
    if #active == 0 or not cfg().on then
        if lootFrame then lootFrame:Hide() end
        return
    end
    table.sort(active, function(a, b) return a.at > b.at end)

    if not ensureLootFrame() then return end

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

if FP.Layout then
    FP.Layout.RegisterHUD({
        key = "lootReminder",
        label = "EZGG: Boss Loot Reminder",
        defaultPoint = { "TOP", "TOP", 0, -205 },
        getFrame = function() return ensureLootFrame() end,
        preview = function() lootPreviewing = true; updateLootReminderUI() end,
        endPreview = function() lootPreviewing = false; updateLootReminderUI() end,
    })
end

function QM.ClearLootReminders()
    lootReminders = {}
    if lootFrame then lootFrame:Hide() end
end

local engagedGUIDs = {}      -- [guid] = time when player/pet/group fought this mob (for loot reminders)

local function isOurSource(srcGUID, srcFlags)
    if type(srcFlags) == "number" and bit and bit.band then
        -- COMBATLOG_OBJECT_AFFILIATION_MINE(1) | PARTY(2) | RAID(4) == 7
        if bit.band(srcFlags, 7) ~= 0 then return true end
    end
    local s = safeString(srcGUID)
    if not s then return false end
    local pGUID = UnitGUID and safeString(UnitGUID("player"))
    if pGUID and s == pGUID then return true end
    local petGUID = UnitGUID and safeString(UnitGUID("pet"))
    if petGUID and s == petGUID then return true end
    return false
end

local function onMobDied(guid, name, fromOurs, fromBoss)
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
    if guid and lootedGUIDs[guid] then return end
    if guid and lootRemindedGUID[guid] and t - lootRemindedGUID[guid] < GUID_COOLDOWN then return end

    -- Outside dungeons, only remind for kills YOU / your pet / your group actually fought
    -- (never pop up loot reminders for strangers killing elites underground or nearby!).
    local inside = inInstance()
    local engaged = guid and engagedGUIDs[guid] and (t - engagedGUIDs[guid] < 120)
    local ourKill = inside or fromOurs or fromBoss or engaged
    if not ourKill then return end
    if guid then engagedGUIDs[guid] = nil end

    -- Only show post-kill "LOOT!" reminders for bosses or specific named-mob single drops
    -- (<= 3 droppers for a 1-of-1 quest item). Never spam on regular trash / multi-mob
    -- random drops where a corpse frequently won't contain the quest item at all!
    local bossHits = {}
    for _, h in ipairs(dropHits) do
        local uniqueDrop = (h.req == 1) and ((not h.dropperCount) or h.dropperCount <= 3)
        if fromBoss or uniqueDrop then
            bossHits[#bossHits + 1] = h
        end
    end
    if #bossHits == 0 then return end

    if guid then lootRemindedGUID[guid] = t; pruneOld(lootRemindedGUID, GUID_COOLDOWN) end
    local displayMob = mobName or bossHits[1].label or "Boss"
    for _, h in ipairs(bossHits) do
        local rkey = tostring(h.questID or 0) .. ":" .. tostring(h.label or "")
        lootReminders[rkey] = {
            guid = guid, mob = displayMob, title = h.title, label = h.label,
            progress = h.progress, questID = h.questID,
            at = t, ttl = (h.req == 1) and LOOT_REMINDER_TTL or 45,
        }
    end
    updateLootReminderUI()
    updateTargetBadge()

    if cfg().alert then
        local first = bossHits[1]
        local prog = first.progress and (" (" .. first.progress .. ")") or ""
        FP:Print(string.format("|cffffd200Don't forget to loot|r |T%s:0|t |cffffd200%s|r — %s%s",
            LOOT_ICON, displayMob, first.label, prog))
        showScreenAlert(string.format("|T%s:0|t LOOT %s! — %s%s", LOOT_ICON, displayMob, first.label, prog))
        if t - lastLootDing >= LOOT_DING_COOLDOWN then
            lastLootDing = t
            playDing()
        end
    end
end

-- Record which corpse(s) the player is looting so loot reminders clear right away
-- when a corpse is looted (even if the quest item didn't drop on that kill).
local function recordActiveLootSources()
    if GetNumLootItems and GetLootSourceInfo then
        local n = GetNumLootItems() or 0
        for slot = 1, n do
            local ok, sources = pcall(function() return { GetLootSourceInfo(slot) } end)
            if ok and type(sources) == "table" then
                for i = 1, #sources, 2 do
                    local g = safeString(sources[i])
                    if g then activeLootGUIDs[g] = true end
                end
            end
        end
    end
    if UnitExists and UnitExists("target") and UnitIsDeadOrGhost and safeBool(UnitIsDeadOrGhost("target")) then
        local tg = safeString(UnitGUID and UnitGUID("target"))
        local tn = safeString(UnitName and UnitName("target"))
        if tg then activeLootGUIDs[tg] = true end
        if tn then activeLootMob = tn:lower() end
    end
    -- Also capture soft-interact ground object GUID while looting a bush/crate/herb
    -- so closing loot never re-alerts on the fading object you just picked up.
    local sg = UnitGUID and safeString(UnitGUID("softinteract"))
    if sg and objectIDFromGUID(sg) then activeLootGUIDs[sg] = true end
end

local function onLootClosed()
    local t = now()
    lastLootClosedAt = t
    dirty = true
    local changed = false
    for g in pairs(activeLootGUIDs) do
        lootedGUIDs[g] = t
        alertedGUID[g] = t
        pruneOld(lootedGUIDs, GUID_COOLDOWN)
    end
    for rkey, r in pairs(lootReminders) do
        local matchedGuid = r.guid and activeLootGUIDs[r.guid]
        local matchedName = activeLootMob and r.mob and r.mob:lower() == activeLootMob
        if matchedGuid or matchedName then
            lootReminders[rkey] = nil
            changed = true
        end
    end
    activeLootGUIDs = {}
    activeLootMob = nil
    if changed then updateLootReminderUI() end
    updateTargetBadge()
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

local function alertObjectPickup(guid, objID, name, hits)
    if not (cfg().on and cfg().alert and hits and hits[1]) then return false end
    local t = now()
    local h = hits[1]
    -- Refresh live quest objective count & skip immediately if already finished!
    local _, done = liveObjectiveState(h)
    if done then
        dirty = true
        return false
    end
    local objKey = "obj:" .. tostring(h.questID or 0) .. ":" .. tostring(h.label or name or objID or "")
    if guid then
        -- Never re-alert on a ground object you already looted (as it despawns) or recently spotted.
        if lootedGUIDs[guid] and t - lootedGUIDs[guid] < GUID_COOLDOWN then return true end
        if alertedGUID[guid] and t - alertedGUID[guid] < PICKUP_GUID_COOLDOWN then return true end
        alertedGUID[guid] = t; pruneOld(alertedGUID, GUID_COOLDOWN)
    else
        -- Hidden GUID (Midnight soft-interact or plain tooltip hover):
        -- 1) Suppress during the brief post-loot grace window so a despawning bush you just looted
        --    doesn't re-fire a second popup right on top of the progress update.
        -- 2) Debounce hover flutter for 3.5s.
        if lastLootClosedAt > 0 and t - lastLootClosedAt < PICKUP_POST_LOOT_GRACE then return true end
        if alertedPickup[objKey] and t - alertedPickup[objKey] < PICKUP_COOLDOWN then return true end
    end
    alertedPickup[objKey] = t; pruneOld(alertedPickup, 60)

    local summary, prog = formatQuestSummary(hits)
    local display = name or h.label or "Quest pickup"
    if not alertedPickupChat[objKey] or t - alertedPickupChat[objKey] >= PICKUP_CHAT_COOLDOWN then
        alertedPickupChat[objKey] = t; pruneOld(alertedPickupChat, PICKUP_CHAT_COOLDOWN)
        FP:Print(string.format("Quest pickup nearby: |T%s:0|t |cffffd200%s|r — %s", LOOT_ICON, display, summary))
    end
    showScreenAlert(string.format("|T%s:0|t Pickup: %s%s", LOOT_ICON, display, prog))
    playDing()
    return true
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

    alertObjectPickup(guid, objID, name, hits)
    return true
end

-- Also catch world objects on mouseover tooltip (works even if Soft-Interact is off or
-- Midnight 12.0 hides softinteract GUIDs inside dungeons).
-- Strictly ignores UI tooltips (World Map pins, Quest Tracker, Quest Log, bags, buttons)
-- so hovering "Bijou's Belongings" on the map or tracker never fires a false "nearby" alert!
local function isOverWorldNotUI(tt, hasObjGUID)
    local owner = tt.GetOwner and select(2, pcall(tt.GetOwner, tt))
    if owner and owner ~= UIParent and owner ~= WorldFrame then
        return false
    end
    if hasObjGUID then return true end
    if UnitOnTaxi and select(2, pcall(UnitOnTaxi, "player")) then
        return false
    end
    if WorldMapFrame and WorldMapFrame.IsShown and WorldMapFrame:IsShown() then
        if not MouseIsOver or MouseIsOver(WorldMapFrame) then
            return false
        end
    end
    if GetMouseFoci then
        local okF, foci = pcall(GetMouseFoci)
        if okF and type(foci) == "table" then
            for _, f in ipairs(foci) do
                if f and f ~= WorldFrame then
                    return false
                end
            end
        end
    elseif GetMouseFocus then
        local okF, f = pcall(GetMouseFocus)
        if okF and f and f ~= WorldFrame then
            return false
        end
    end
    return true
end

local function inspectObjectTooltip(tt, guid)
    if not (cfg().on and tt and tt == GameTooltip) then return end
    if tt.GetUnit and select(2, pcall(tt.GetUnit, tt)) then return end
    if tt.GetItem and select(2, pcall(tt.GetItem, tt)) then return end
    local objID = objectIDFromGUID(guid)
    if not isOverWorldNotUI(tt, objID ~= nil) then return end
    local line1 = _G["GameTooltipTextLeft1"]
    local name = line1 and line1.GetText and safeString(select(2, pcall(line1.GetText, line1)))
    if not objID and not name then return end
    local hits = QM.MatchObject(objID, name)
    if not hits then return end
    if tt.AddLine then
        local summary = formatQuestSummary(hits)
        tt:AddLine("EZGG: Quest pickup — " .. summary, 0.2, 0.95, 0.62, true)
    end
    alertObjectPickup(guid, objID, name, hits)
end
QM._InspectObjectTooltip = inspectObjectTooltip

-- Alert once (with a crisp ding) when a quest objective's mob is first spotted in the area.
local function maybeAlert(guid, npcID, name, hits, icon, early)
    if not (cfg().on and cfg().alert) then return end
    local t = now()
    if guid and alertedGUID[guid] and t - alertedGUID[guid] < GUID_COOLDOWN then return end
    -- Never fire a "spotted" banner for a mob you are already actively fighting in combat!
    local tgtGUID = (UnitExists and UnitExists("target")) and safeString(UnitGUID and UnitGUID("target")) or nil
    if guid and ((engagedGUIDs[guid] and t - engagedGUIDs[guid] < 180) or (playerInCombat() and tgtGUID == guid)) then
        alertedGUID[guid] = t; pruneOld(alertedGUID, GUID_COOLDOWN)
        return
    end
    local h = hits[1]
    local objKey = h and (tostring(h.questID or 0) .. ":" .. tostring(h.label or name or npcID or ""))
    if objKey and alertedObj[objKey] and t - alertedObj[objKey] < OBJECTIVE_COOLDOWN then return end

    if guid then alertedGUID[guid] = t; pruneOld(alertedGUID, GUID_COOLDOWN) end
    if objKey then alertedObj[objKey] = t; pruneOld(alertedObj, OBJECTIVE_COOLDOWN) end

    local summary, prog = formatQuestSummary(hits)
    local tag = QM.IconTag(icon)
    local mob = name or (h and h.label) or "Quest enemy"
    local hasKill, dropHit = false, nil
    for _, hit in ipairs(hits) do
        if hit.drop then
            if not dropHit then dropHit = hit end
        else
            hasKill = true
        end
    end
    local dropItem = dropHit and dropHit.label
    if dropHit and not hasKill and dropItem and dropItem ~= "" then
        local dProg = dropHit.progress and (" (" .. dropHit.progress .. ")") or prog
        local verb = early and "Quest drop nearby: " or "Quest drop spotted: "
        FP:Print(string.format("%s%s|cffffd200%s|r — loot |cff33f29e%s|r%s (%s)",
            verb, tag, mob, dropItem, dProg, dropHit.title or summary))
        local lead = early and "Quest drop nearby: " or "Quest drop: "
        showScreenAlert(string.format("%s%s%s — loot %s%s", tag, lead, mob, dropItem, dProg))
    elseif dropHit and hasKill and dropItem and dropItem ~= "" then
        local verb = early and "Quest mob nearby: " or "Quest mob spotted: "
        FP:Print(string.format("%s%s|cffffd200%s|r — kill & loot |cff33f29e%s|r — %s", verb, tag, mob, dropItem, summary))
        local lead = early and "Quest kill & drop nearby: " or "Quest kill & drop: "
        showScreenAlert(string.format("%s%s%s — loot %s%s", tag, lead, mob, dropItem, prog))
    else
        local verb = early and "Quest kill nearby: " or "Quest kill spotted: "
        FP:Print(string.format("%s%s|cffffd200%s|r — %s", verb, tag, mob, summary))
        local lead = early and "Quest kill nearby: " or "Quest kill: "
        showScreenAlert(tag .. lead .. mob .. prog)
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
        and FP.db and FP.db.screenAlert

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
                            dirty = true
                            local tAdv = now()
                            lastLootClosedAt = tAdv
                            -- Give the despawning bush you just looted a short grace window (~1.8s)
                            -- so it never re-fires a duplicate popup, then allow the next pickup promptly!
                            local qPrefix = "obj:" .. tostring(qid) .. ":"
                            for pk in pairs(alertedPickup) do
                                if pk:sub(1, #qPrefix) == qPrefix then
                                    alertedPickup[pk] = tAdv - (PICKUP_COOLDOWN - PICKUP_POST_LOOT_GRACE)
                                end
                            end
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
                            showScreenAlert(msg)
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
    local shownPlate
    if setNative then
        hideTokenOverlay(unit)
    else
        -- Show floating raid icon right above the mob's nameplate (works solo & immediately).
        local okShow, pl = showPlateOverlay(unit, icon)
        if okShow then shownPlate = pl end
    end

    if guid then
        markedByUs[guid] = { icon = icon, at = now(), native = setNative }
        pruneOld(markedByUs, GUID_COOLDOWN)
    end
    return icon, newlyMarked, shownPlate
end

-- Alert freshly per distinct living mechanic mob GUID (e.g. both BRD Lyceum Flame Keepers!).
local function maybeAlertMechanic(guid, name, mech)
    if not (cfg().on and cfg().alert ~= false and mech) then return end
    local t = now()
    if guid and alertedGUID[guid] and t - alertedGUID[guid] < 25 then return end
    if guid then alertedGUID[guid] = t; pruneOld(alertedGUID, GUID_COOLDOWN) end
    local mob = name or "Shadowforge Flame Keeper"
    local ic = mech.icon and ("|T" .. mech.icon .. ":0|t ") or ""
    local badge = mech.badge or "TARGET"
    FP:Print(string.format("%s|cffffb020%s SPOTTED:|r |cffffffff%s|r — kill & loot |cff33f29e%s|r!",
        ic, badge, mob, mech.label or "item"))
    showScreenAlert(string.format("%s%s SPOTTED: %s — Loot %s!", ic, badge, mob, mech.label or "item"))
    playDing()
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

    -- Inside dungeons/raids: leave regular quest raid icons OFF so tank/leader marks stay clean,
    -- while highlighting critical dungeon-mechanic mobs (e.g. BRD Lyceum Shadowforge Flame Keepers)
    -- with a personal glowing TORCH! nameplate beacon and remembering quest bosses for LOOT reminders.
    if inInstance() then
        local keptPlates = {}
        local sawMech = false
        for _, u in ipairs(visibleUnits()) do
            local isPlate = u:match("^nameplate%d+$") ~= nil
            if isValidMobUnit(u) then
                local guid = safeString(UnitGUID and UnitGUID(u))
                local name = safeString(UnitName and UnitName(u))
                local npcID = npcIDFromGUID(guid)
                local hits = QM.MatchMob(npcID, name)
                if hits and guid then
                    rememberMob(guid, npcID, name, hits, u)
                    local mech = hits[1] and hits[1].mechanic and hits[1] or nil
                    if mech then
                        sawMech = true
                        local okShow, pl = showMechanicOverlay(u, mech)
                        if okShow and pl then keptPlates[pl] = true end
                        maybeAlertMechanic(guid, name, mech)
                    elseif isPlate then
                        hideTokenOverlay(u)
                    end
                elseif isPlate then
                    hideTokenOverlay(u)
                end
            elseif isPlate then
                hideTokenOverlay(u)
            end
        end
        for plate in pairs(plateOverlays) do
            if not keptPlates[plate] then hidePlateOverlay(plate) end
        end
        for u, plate in pairs(tokenToPlate) do
            if not keptPlates[plate] then tokenToPlate[u] = nil end
        end
        if sawMech and not remindedNameplatesOff then
            local getCVar = (C_CVar and C_CVar.GetCVar) or GetCVar
            local okNP, val
            if getCVar then okNP, val = pcall(getCVar, "nameplateShowEnemies") end
            if okNP and val ~= nil and tostring(val) ~= "1" then
                remindedNameplatesOff = true
                FP:Print("|cffffd200Tip:|r Press |cffffffffV|r to turn on enemy nameplates so the |cffffb020TORCH!|r beacon shows above Flame Keepers!")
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

    -- Track which plates actually receive an overlay this pass; hide all others afterward
    -- (so overlays placed via "target"/"mouseover" never get stripped by token-name checks).
    local keptPlates = {}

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

    if #mobs > 0 and not remindedNameplatesOff and not canSetNativeRaidTarget() then
        local getCVar = (C_CVar and C_CVar.GetCVar) or GetCVar
        local okNP, val
        if getCVar then okNP, val = pcall(getCVar, "nameplateShowEnemies") end
        if okNP and val ~= nil and tostring(val) ~= "1" then
            remindedNameplatesOff = true
            FP:Print("|cffffd200Tip:|r Press |cffffffffV|r to turn on enemy nameplates so quest raid icons appear above enemy heads!")
        end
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
        local chosen, newlyMarked, shownPlate
        local isOurNative = markedByUs[m.guid] and markedByUs[m.guid].native and m.native == markedByUs[m.guid].icon
        if m.native >= 1 and m.native <= 8 and not (idx == 1 and isOurNative and pref == 0 and m.native ~= ICON_ORDER[1] and not usedCycle[ICON_ORDER[1]]) then
            chosen = m.native
            hideTokenOverlay(targetUnit)
        elseif pref >= 1 and pref <= 8 then
            if idx == 1 and not usedNative[pref] then
                chosen, newlyMarked, shownPlate = applyIconToUnit(targetUnit, m.guid, pref)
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
                chosen, newlyMarked, shownPlate = applyIconToUnit(targetUnit, m.guid, icon, isOurNative)
            elseif m.plateUnit then
                local wrapIcon = ICON_ORDER[((idx - 1) % #ICON_ORDER) + 1]
                newlyMarked = not markedByUs[m.guid]
                local okShow, pl = showPlateOverlay(m.plateUnit, wrapIcon)
                if okShow then shownPlate = pl end
                markedByUs[m.guid] = { icon = wrapIcon, at = now(), native = false }
                chosen = wrapIcon
            end
        end
        if shownPlate then keptPlates[shownPlate] = true end
        maybeAlert(m.guid, m.npcID, m.name, m.hits, chosen, false)
        if newlyMarked then maybeMarkDing() end
    end

    -- Hide any stale overlays on plates that are no longer displaying an icon.
    for plate in pairs(plateOverlays) do
        if not keptPlates[plate] then hidePlateOverlay(plate) end
    end
    for u, plate in pairs(tokenToPlate) do
        if not keptPlates[plate] then tokenToPlate[u] = nil end
    end

    -- Keep distance priority fresh while multiple quest mobs are on screen.
    if #mobs > 1 and C_Timer and C_Timer.After then
        FP:Schedule("questmarks_dist", 1.0, function()
            if cfg().on and next(activePlates) ~= nil then QM.RefreshVisible() end
        end)
    end
end

-- batch: queue the full re-sort (QM.RefreshVisible) instead of running it now, so a burst
-- of NAME_PLATE_UNIT_ADDED doesn't re-probe every visible unit once per new plate.
function QM.InspectUnit(unit, batch)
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
    local refresh = batch and function() FP:Schedule("questmarks_rescan", 0.05, QM.RefreshVisible) end
        or QM.RefreshVisible
    if inInstance() then
        if hits[1] and hits[1].mechanic then
            refresh()
        end
        return true
    end
    -- Re-evaluate visible mobs sorted by distance so closest mobs always get top icons immediately.
    refresh()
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
    if inInstance() then
        if hits[1] and hits[1].mechanic then
            maybeAlertMechanic(guid, name, hits[1])
        end
        return true
    end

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

-- Cheap fingerprint of what buildTargets reads: each visible quest, whether it's complete,
-- and each objective's type, progress and finished flag. nil = can't tell (rebuild).
local function buildTargetSignature()
    local QL = C_QuestLog
    if not (QL and QL.GetNumQuestLogEntries and QL.GetInfo) then return nil end
    local okN, n = pcall(QL.GetNumQuestLogEntries)
    if not okN or type(n) ~= "number" then return nil end
    local parts = {}
    for i = 1, n do
        local okI, info = pcall(QL.GetInfo, i)
        local qid = okI and type(info) == "table" and not info.isHeader and not info.isHidden and info.questID
        if qid then
            local okC, isDone = false, nil
            if QL.IsComplete then okC, isDone = pcall(QL.IsComplete, qid) end
            parts[#parts + 1] = qid .. ((okC and isDone == true) and "c" or "")
            if QL.GetQuestObjectives then
                local okO, objs = pcall(QL.GetQuestObjectives, qid)
                if okO and type(objs) == "table" then
                    for _, o in ipairs(objs) do
                        parts[#parts + 1] = string.format("%s%s:%s/%s%s", tostring(o.type), tostring(o.text),
                            tostring(o.numFulfilled), tostring(o.numRequired), o.finished and "f" or "")
                    end
                end
            end
        end
    end
    return table.concat(parts, "|")
end

local function questTargetSignature()
    local ok, sig = pcall(buildTargetSignature)
    return ok and sig or nil
end

-- Quest-log / bag events: rebuild the target cache only when its quests or objectives
-- changed. QUEST_LOG_UPDATE fires in bursts and for unrelated reasons (and bags change
-- constantly while looting), so most of these are no-ops now.
local lastTargetSig
local function targetsChanged()
    local sig = questTargetSignature()
    if sig == nil or sig ~= lastTargetSig then
        lastTargetSig = sig
        dirty = true
        return true
    end
    return false
end

local function onQuestLogEvent(silentSeed)
    FP:Schedule("questmarks", 0.2, function()
        -- Progress only advances when the signature changes, so an unchanged log needs no
        -- checkProgress pass either (unless it was never seeded).
        if targetsChanged() or progressSeen == nil then checkProgress(silentSeed) end
        if dirty then
            cleanupMarks(false)
            QM.RefreshVisible()
        end
    end)
end

---------------------------------------------------------------------------
-- Unit tooltip: show which unfinished quest needs this mob
---------------------------------------------------------------------------
local function addUnitLines(tt, unit, guid, doShow)
    if not cfg().on then return end
    if unit and not isValidMobUnit(unit) then return end
    guid = safeString(guid or (unit and UnitGUID and UnitGUID(unit)))
    local name = safeString(unit and UnitName and UnitName(unit))
    local npcID = npcIDFromGUID(guid)
    if not npcID and not name then return end
    local hits = QM.MatchMob(npcID, name)
    if not hits then return end
    if hits[1] and hits[1].mechanic then
        tt:AddLine("EZGG: " .. (hits[1].title or "Dungeon Mechanic"), 1, 0.70, 0.18)
        tt:AddLine("  Kill & loot " .. (hits[1].label or "key item") .. "!", 0.2, 1, 0.6)
        if doShow then tt:Show() end
        return
    end
    tt:AddLine("EZGG: quest kill", 0.2, 1, 0.6)
    for _, h in ipairs(hits) do
        local prog = h.progress and (" (" .. h.progress .. ")") or ""
        local kind = h.drop and " [drop]" or ""
        tt:AddLine("  " .. h.title .. prog .. kind, 1, 0.82, 0.5)
    end
    if doShow then tt:Show() end
end

---------------------------------------------------------------------------
-- Slash command: /ezgg marks [on|off|drops|clear|test|icon <name>]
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
        FP:Print("Cleared EZGG's raid icons and loot reminders.")
        return
    elseif sub == "drops" then
        FP.db.questMarks.drops = not FP.db.questMarks.drops
        QM.Changed()
        FP:Print("Marking quest-item drop mobs is " .. (FP.db.questMarks.drops and "on." or "off."))
        if FP.UI then FP.UI.Update() end
        return
    elseif sub == "debug" then
        local u = (UnitExists and UnitExists("target")) and "target" or nil
        if not u then FP:Print("Target a mob first, then run /ezgg marks debug."); return end
        local guid = safeString(UnitGUID(u))
        local name = safeString(UnitName(u))
        local npcID = npcIDFromGUID(guid)
        local hits = QM.MatchMob(npcID, name)
        local plate = getNamePlate(u)
        local ov = plate and plateOverlays[plate]
        local getCVar = (C_CVar and C_CVar.GetCVar) or GetCVar
        local npOn = getCVar and select(2, pcall(getCVar, "nameplateShowEnemies"))
        FP:Print(string.format("Target: %s (npcID=%s, dist=%.1f, nativeIcon=%d, enemyPlates=%s, plate=%s, overlay=%s, matched=%s)",
            tostring(name), tostring(npcID), QM.UnitDistance(u), nativeRaidIcon(u),
            tostring(npOn), plate and "yes" or "no",
            (ov and ov:IsShown()) and ("icon " .. tostring(ov.icon)) or "no",
            hits and hits[1].title or "no"))
        return
    elseif sub == "test" then
        playDing()
        showScreenAlert(QM.IconTag(8) .. "Quest kill: Test Mob (1/10)")
        FP:Print("Test alert played (sound: " .. (FP.db.sound and "on" or "off") .. ").")
        return
    elseif sub == "icon" then
        local pick = ICON_BY_NAME[(arg or ""):lower()]
        if pick == nil then
            FP:Print("Usage: /ezgg marks icon <cycle|skull|cross|star|circle|diamond|triangle|square|moon>")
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
        FP:Print("Turn it on with /ezgg marks on or in /ezgg options.")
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
    FP:Print("|cff9d9d9dCommands: /ezgg marks on|off|drops|clear|test, /ezgg marks icon <cycle|skull|cross|star|...>|r")
end

---------------------------------------------------------------------------
-- Events: pick up quest mobs as soon as possible
---------------------------------------------------------------------------
FP:On("PLAYER_LOGIN", function()
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tt, d)
            if not (tt and tt.AddLine) then return end
            local unit = tt.GetUnit and select(2, tt:GetUnit())
            pcall(addUnitLines, tt, unit, d and d.guid, false)
        end)
        if Enum.TooltipDataType.Object then
            TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Object, function(tt, d)
                pcall(inspectObjectTooltip, tt, d and d.guid)
            end)
        end
    elseif GameTooltip and GameTooltip.HookScript then
        GameTooltip:HookScript("OnTooltipSetUnit", function(tt)
            local unit = tt.GetUnit and select(2, tt:GetUnit())
            if unit then pcall(addUnitLines, tt, unit, nil, true) end
        end)
    end
    if GameTooltip and GameTooltip.HookScript then
        GameTooltip:HookScript("OnShow", function(tt)
            pcall(inspectObjectTooltip, tt, nil)
        end)
    end
    QM.ApplyMaxRange(false)
    QM.Changed(true)
end)

-- engagedGUIDs only matters for ~3 minutes after a fight, and on this client the combat-log
-- prune never runs (MIDNIGHT_PROTECTED): drop stale entries whenever combat ends.
local function pruneEngaged()
    local cutoff = now() - 180
    for g, t in pairs(engagedGUIDs) do
        if type(t) ~= "number" or t < cutoff then engagedGUIDs[g] = nil end
    end
end

FP:On("PLAYER_REGEN_ENABLED", function()
    if not appliedMaxRange then QM.ApplyMaxRange(false) end
    pruneEngaged()
end)

FP:On("PLAYER_ENTERING_WORLD", function()
    activePlates = {}
    alertedObj = {}
    alertedPickup = {}
    alertedPickupChat = {}
    hideAllOverlays()
    QM.ClearLootReminders()
    pruneOld(alertedGUID, GUID_COOLDOWN)
    pruneOld(markedByUs, GUID_COOLDOWN)
    pruneOld(seenMobs, GUID_COOLDOWN)
    pruneOld(deadGUIDs, DEAD_TTL)
    pruneOld(lootedGUIDs, GUID_COOLDOWN)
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
    alertedPickup = {}
    alertedPickupChat = {}
end)

-- Immediate triggers (zero delay)
FP:On("NAME_PLATE_UNIT_ADDED", function(_, unit)
    if unit then
        activePlates[unit] = true
        -- Inspect only the new plate; a pack pulling in shares one batched full refresh.
        QM.InspectUnit(unit, true)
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
    if UnitExists and UnitExists(unit) then
        local guid = safeString(UnitGUID and UnitGUID(unit))
        local notTapDenied = not (UnitIsTapDenied and safeBool(UnitIsTapDenied(unit)) == true)
        local inCombat = UnitAffectingCombat and safeBool(UnitAffectingCombat("player")) == true
        if guid and notTapDenied and inCombat then
            engagedGUIDs[guid] = now()
        end
        if UnitIsDeadOrGhost and safeBool(UnitIsDeadOrGhost(unit)) then
            local name = safeString(UnitName and UnitName(unit))
            if guid or name then onMobDied(guid, name, notTapDenied and inCombat) end
        end
    end
    if unit == "target" then updateTargetBadge() end
end)

FP:On("UNIT_DIED", function(_, guid) onMobDied(guid, nil, false) end)
FP:On("PARTY_KILL", function(_, _, targetGUID) onMobDied(targetGUID, nil, true) end)
FP:On("BOSS_KILL", function(_, _, encounterName)
    if not cfg().on then return end
    local name = safeString(encounterName)
    if name then onMobDied(nil, name, true, true) end
end)

FP:On("LOOT_OPENED", recordActiveLootSources)
FP:On("LOOT_READY", recordActiveLootSources)
FP:On("LOOT_CLOSED", onLootClosed)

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

-- Early range detection via combat log (skipped on Midnight/12.0+ clients where CLEU is protected).
local DEATH_EVENTS = { UNIT_DIED = true, UNIT_DESTROYED = true, PARTY_KILL = true, SPELL_INSTAKILL = true }
if not MIDNIGHT_PROTECTED then
FP:On("COMBAT_LOG_EVENT_UNFILTERED", function()
    if not (cfg().on and CombatLogGetCurrentEventInfo) then return end
    local ok, _, subEvent, _, srcGUID, srcName, srcFlags, _, dstGUID, dstName = pcall(CombatLogGetCurrentEventInfo)
    if not ok then return end
    local sGUID = safeString(srcGUID)
    local dGUID = safeString(dstGUID)
    if DEATH_EVENTS[subEvent] then
        local fromOurs = (subEvent == "PARTY_KILL") and isOurSource(srcGUID, srcFlags)
        onMobDied(dstGUID, dstName, fromOurs)
        return
    end
    if dGUID and isOurSource(srcGUID, srcFlags) then
        engagedGUIDs[dGUID] = now()
        pruneOld(engagedGUIDs, 180)
    end
    if (sGUID and markedByUs[sGUID]) or (dGUID and markedByUs[dGUID]) then
        FP:Schedule("questmarks_rescan", 0.08, QM.RefreshVisible)
    end
    if sGUID then QM.InspectEarly(sGUID, srcName) end
    if dGUID then QM.InspectEarly(dGUID, dstName) end
end)
end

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
    FP:On(ev, function() onQuestLogEvent(false) end)
end
-- Bags: only peek (don't consume the signature, or the matching QUEST_LOG_UPDATE would skip
-- its progress alert); a real change runs the normal quest-log path.
FP:On("BAG_UPDATE_DELAYED", function()
    FP:Schedule("questmarks_bags", 0.3, function()
        local sig = questTargetSignature()
        if sig == nil or sig ~= lastTargetSig then onQuestLogEvent(false) end
    end)
end)
FP:On("QUEST_ACCEPTED", function() onQuestLogEvent(true) end)
FP:On("UNIT_QUEST_LOG_CHANGED", function() onQuestLogEvent(false) end, "player")

---------------------------------------------------------------------------
-- World Map Overlays: Patrol Routes (Un'Goro Devilsaurs + Rexxar)
-- Draws patrol paths directly on WorldMapFrame:GetCanvas() using live
-- QuestieDB NPC waypoints (with verified Classic fallback coordinates).
---------------------------------------------------------------------------
local UNGORO_MAP_ID     = 1449
local UNGORO_AREA_ID    = 490
local DESOLACE_MAP_ID   = 1443
local DESOLACE_AREA_ID  = 405
local FERALAS_MAP_ID    = 1444
local FERALAS_AREA_ID   = 357
local STONETALON_MAP_ID = 1442
local STONETALON_AREA_ID = 406

local DEVILSAUR_DEFS = {
    { id = 6498, name = "Devilsaur (54-55 Elite)",          color = { 1.00, 0.36, 0.22, 0.78 }, loop = true },
    { id = 6499, name = "Ironhide Devilsaur (55-56 Elite)", color = { 1.00, 0.62, 0.18, 0.78 }, loop = true },
    { id = 6500, name = "Tyrant Devilsaur (55-56 Elite)",   color = { 0.96, 0.18, 0.36, 0.82 }, loop = true },
    { id = 6584, name = "King Mosh (60 Rare Elite)",        color = { 0.78, 0.38, 1.00, 0.86 }, loop = true },
}

local REXXAR_DEFS = {
    { id = 10182, name = "Rexxar (Champion of the Horde)",  color = { 1.00, 0.76, 0.18, 0.90 }, loop = false },
}

-- Fallback Un'Goro patrol loops if QuestieDB isn't installed.
local FALLBACK_DEVILSAUR_PATHS = {
    {
        color = { 1.00, 0.36, 0.22, 0.72 },
        pts = { { 31.2, 24.5 }, { 37.5, 29.8 }, { 43.2, 37.5 }, { 38.0, 48.0 }, { 30.5, 45.2 }, { 27.8, 34.5 }, { 31.2, 24.5 } },
    },
    {
        color = { 1.00, 0.62, 0.18, 0.72 },
        pts = { { 46.8, 22.4 }, { 56.5, 21.8 }, { 64.0, 29.5 }, { 66.8, 41.2 }, { 59.5, 44.0 }, { 51.2, 34.0 }, { 46.8, 22.4 } },
    },
    {
        color = { 0.96, 0.18, 0.36, 0.76 },
        pts = { { 63.5, 53.0 }, { 71.2, 62.5 }, { 69.0, 74.8 }, { 58.2, 77.5 }, { 55.4, 65.2 }, { 63.5, 53.0 } },
    },
    {
        color = { 0.78, 0.38, 1.00, 0.82 },
        pts = { { 35.8, 56.2 }, { 43.5, 65.0 }, { 37.2, 74.0 }, { 29.4, 67.5 }, { 32.0, 58.0 }, { 35.8, 56.2 } },
    },
}

-- Fallback Rexxar patrol roads (Stonetalon -> Desolace -> Feralas) if QuestieDB isn't installed.
local FALLBACK_REXXAR_PATHS = {
    [DESOLACE_AREA_ID] = {
        {
            color = { 1.00, 0.76, 0.18, 0.90 },
            pts = {
                { 57.0,  9.5 }, { 55.2, 21.5 }, { 52.8, 34.0 }, { 50.2, 46.5 },
                { 50.6, 58.0 }, { 55.4, 67.5 }, { 60.4, 74.5 }, { 61.2, 83.5 },
                { 54.5, 91.5 }, { 49.0, 96.5 },
            },
        },
    },
    [FERALAS_AREA_ID] = {
        {
            color = { 1.00, 0.76, 0.18, 0.90 },
            pts = {
                { 47.0,  5.5 }, { 45.6, 14.5 }, { 47.8, 23.0 }, { 50.8, 30.5 },
                { 53.2, 37.0 }, { 56.5, 42.5 }, { 61.5, 45.8 }, { 65.0, 46.5 },
            },
        },
    },
    [STONETALON_AREA_ID] = {
        {
            color = { 1.00, 0.76, 0.18, 0.90 },
            pts = {
                { 30.5, 76.0 }, { 29.6, 83.5 }, { 29.2, 91.5 },
            },
        },
    },
}

local PATROL_MAPS = {
    [UNGORO_MAP_ID] = {
        kind     = "devilsaur",
        areaID   = UNGORO_AREA_ID,
        defs     = DEVILSAUR_DEFS,
        fallback = FALLBACK_DEVILSAUR_PATHS,
        btnLabel = "Devilsaur routes",
        tipTitle = "EZGG: Devilsaur Patrol Routes",
        tipLines = {
            "|cffff5c38—|r Devilsaur (54-55 Elite)",
            "|cffff9e2e—|r Ironhide Devilsaur (55-56 Elite)",
            "|cfff52e5c—|r Tyrant Devilsaur (55-56 Elite)",
            "|cffc761ff—|r King Mosh (60 Rare Elite)",
        },
        tipFooter = "Click to toggle patrol routes on Un'Goro Crater's map.",
    },
    [DESOLACE_MAP_ID] = {
        kind     = "rexxar",
        areaID   = DESOLACE_AREA_ID,
        defs     = REXXAR_DEFS,
        fallback = FALLBACK_REXXAR_PATHS[DESOLACE_AREA_ID],
        btnLabel = "Rexxar route",
        tipTitle = "EZGG: Rexxar Patrol Route",
        tipLines = {
            "|cffffc22e—|r Rexxar (Champion of the Horde)",
            "Patrols the main road from Southern Stonetalon through Desolace into Northern Feralas.",
            "Tip: Macro /tar Rexxar while riding along his road!",
        },
        tipFooter = "Click to toggle Rexxar's patrol route on the World Map.",
    },
    [FERALAS_MAP_ID] = {
        kind     = "rexxar",
        areaID   = FERALAS_AREA_ID,
        defs     = REXXAR_DEFS,
        fallback = FALLBACK_REXXAR_PATHS[FERALAS_AREA_ID],
        btnLabel = "Rexxar route",
        tipTitle = "EZGG: Rexxar Patrol Route",
        tipLines = {
            "|cffffc22e—|r Rexxar (Champion of the Horde)",
            "Southern stretch of his patrol from the Desolace border past Twin Colossals.",
            "Tip: Macro /tar Rexxar while riding along his road!",
        },
        tipFooter = "Click to toggle Rexxar's patrol route on the World Map.",
    },
    [STONETALON_MAP_ID] = {
        kind     = "rexxar",
        areaID   = STONETALON_AREA_ID,
        defs     = REXXAR_DEFS,
        fallback = FALLBACK_REXXAR_PATHS[STONETALON_AREA_ID],
        btnLabel = "Rexxar route",
        tipTitle = "EZGG: Rexxar Patrol Route",
        tipLines = {
            "|cffffc22e—|r Rexxar (Champion of the Horde)",
            "Northern turnaround near Charred Vale / Desolace Pass.",
        },
        tipFooter = "Click to toggle Rexxar's patrol route on the World Map.",
    },
}

local function devilsaurRoutesEnabled()
    return not (FP.db and FP.db.devilsaurRoutes == false)
end

local function rexxarRouteEnabled()
    return not (FP.db and FP.db.rexxarRoute == false)
end

local function patrolKindEnabled(kind)
    if kind == "rexxar" then return rexxarRouteEnabled() end
    return devilsaurRoutesEnabled()
end

local function collectPatrolPaths(spec)
    if not spec then return {} end
    local out = {}
    local NPC = _G.LibQuestieDB and _G.LibQuestieDB.Npc
    if NPC and NPC.waypoints then
        for _, def in ipairs(spec.defs) do
            local ok, wp = pcall(NPC.waypoints, def.id)
            local zonePaths = ok and type(wp) == "table" and wp[spec.areaID]
            if type(zonePaths) == "table" and #zonePaths > 0 then
                -- QuestieDB stores either a list of paths { { {x,y}, ... }, ... } or a single path { {x,y}, ... }
                local first = zonePaths[1]
                local pathList = (type(first) == "table" and type(first[1]) == "table") and zonePaths or { zonePaths }
                for _, rawPts in ipairs(pathList) do
                    if type(rawPts) == "table" and #rawPts >= 2 then
                        local pts = {}
                        for _, p in ipairs(rawPts) do
                            if type(p) == "table" and type(p[1]) == "number" and type(p[2]) == "number"
                                and p[1] > 0 and p[2] > 0 then
                                pts[#pts + 1] = { p[1], p[2] }
                            end
                        end
                        if #pts >= 2 then
                            -- Close patrol loop only for circular patrols (Devilsaurs), not out-and-back roads (Rexxar).
                            if def.loop then
                                local dx = pts[1][1] - pts[#pts][1]
                                local dy = pts[1][2] - pts[#pts][2]
                                if (dx * dx + dy * dy) <= 196 and (dx ~= 0 or dy ~= 0) then
                                    pts[#pts + 1] = { pts[1][1], pts[1][2] }
                                end
                            end
                            out[#out + 1] = { color = def.color, pts = pts, name = def.name }
                        end
                    end
                end
            end
        end
    end
    if #out == 0 then return spec.fallback or {} end
    return out
end

local dsOverlay, dsToggleBtn, dsLines = nil, nil, {}
local dsCachedByMap, dsLastMap, dsLastW, dsLastH, dsLastScale, dsDirty = {}, nil, 0, 0, 1, true

local function hideDevilsaurLines()
    for _, line in ipairs(dsLines) do line:Hide() end
end

local function refreshDevilsaurMap()
    if not (dsOverlay and WorldMapFrame and WorldMapFrame.GetMapID and WorldMapFrame.GetCanvas) then return end
    local mapID = WorldMapFrame:GetMapID()
    local spec = PATROL_MAPS[mapID]
    if dsToggleBtn then
        dsToggleBtn:SetShown(spec ~= nil)
        if spec then
            local on = patrolKindEnabled(spec.kind)
            dsToggleBtn._spec = spec
            dsToggleBtn:SetText((on and "|cff33f29e•|r " or "|cff7a8290•|r ") .. spec.btnLabel)
        end
    end
    if not spec or not patrolKindEnabled(spec.kind) then
        hideDevilsaurLines()
        dsLastMap = mapID
        return
    end
    local canvas = WorldMapFrame:GetCanvas()
    local w, h = canvas and canvas:GetWidth() or 0, canvas and canvas:GetHeight() or 0
    local scale = (WorldMapFrame.ScrollContainer and WorldMapFrame.ScrollContainer.GetCanvasScale
        and WorldMapFrame.ScrollContainer:GetCanvasScale()) or 1
    if w <= 0 or h <= 0 then return end
    if not dsDirty and mapID == dsLastMap and w == dsLastW and h == dsLastH and math.abs(scale - dsLastScale) < 0.05 then
        return
    end
    dsDirty, dsLastMap, dsLastW, dsLastH, dsLastScale = false, mapID, w, h, scale

    if not dsCachedByMap[mapID] then
        dsCachedByMap[mapID] = collectPatrolPaths(spec)
    end
    local routes = dsCachedByMap[mapID]
    local thick = math.max(1.8, 3.0 / math.max(scale, 0.5))
    local used = 0
    for _, route in ipairs(routes) do
        local c = route.color
        local pts = route.pts
        for i = 1, #pts - 1 do
            local p1, p2 = pts[i], pts[i + 1]
            used = used + 1
            local line = dsLines[used]
            if not line then
                line = dsOverlay:CreateLine(nil, "ARTWORK")
                dsLines[used] = line
            end
            line:SetThickness(thick)
            line:SetColorTexture(c[1], c[2], c[3], c[4] or 0.78)
            line:SetStartPoint("TOPLEFT", dsOverlay, (p1[1] / 100) * w, -(p1[2] / 100) * h)
            line:SetEndPoint("TOPLEFT", dsOverlay, (p2[1] / 100) * w, -(p2[2] / 100) * h)
            line:Show()
        end
    end
    for i = used + 1, #dsLines do dsLines[i]:Hide() end
end

local function ensureDevilsaurOverlay()
    if dsOverlay then return end
    if not (WorldMapFrame and WorldMapFrame.GetCanvas and CreateFrame) then return end
    local canvas = WorldMapFrame:GetCanvas()
    if not (canvas and canvas.CreateLine) then return end

    local ov = CreateFrame("Frame", "EZGGDevilsaurOverlay", canvas)
    ov:SetAllPoints(canvas)
    ov:SetFrameLevel(2014)
    ov:EnableMouse(false)
    ov:SetScript("OnUpdate", refreshDevilsaurMap)
    ov:SetScript("OnHide", hideDevilsaurLines)
    dsOverlay = ov

    local T = FP.Theme
    local btnParent = WorldMapFrame.ScrollContainer or WorldMapFrame
    local btn = T and T.Button(btnParent, 134, 22, "Patrol routes", { small = true })
        or CreateFrame("Button", nil, btnParent, "UIPanelButtonTemplate")
    if not T then btn:SetSize(134, 22) end
    btn:SetPoint("BOTTOMRIGHT", btnParent, "BOTTOMRIGHT", -12, 12)
    btn:SetFrameStrata("HIGH")
    btn:SetFrameLevel(2100)
    btn:SetScript("OnClick", function(self)
        local spec = self._spec
        if spec and spec.kind == "rexxar" then
            FP.db.rexxarRoute = not rexxarRouteEnabled()
        else
            FP.db.devilsaurRoutes = not devilsaurRoutesEnabled()
        end
        dsDirty = true
        refreshDevilsaurMap()
    end)
    btn:SetScript("OnEnter", function(self)
        local spec = self._spec
        if not spec then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(spec.tipTitle, 0.2, 0.95, 0.62)
        for _, line in ipairs(spec.tipLines or {}) do
            GameTooltip:AddLine(line, 0.92, 0.94, 0.98, true)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(spec.tipFooter, 0.72, 0.78, 0.86, true)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    btn:Hide()
    dsToggleBtn = btn
end

function QM.ToggleDevilsaurRoutes(on)
    if on == nil then
        FP.db.devilsaurRoutes = not devilsaurRoutesEnabled()
    else
        FP.db.devilsaurRoutes = on and true or false
    end
    dsCachedByMap[UNGORO_MAP_ID] = nil
    dsDirty = true
    ensureDevilsaurOverlay()
    refreshDevilsaurMap()
    return devilsaurRoutesEnabled()
end

function QM.ToggleRexxarRoute(on)
    if on == nil then
        FP.db.rexxarRoute = not rexxarRouteEnabled()
    else
        FP.db.rexxarRoute = on and true or false
    end
    dsCachedByMap[DESOLACE_MAP_ID] = nil
    dsCachedByMap[FERALAS_MAP_ID] = nil
    dsCachedByMap[STONETALON_MAP_ID] = nil
    dsDirty = true
    ensureDevilsaurOverlay()
    refreshDevilsaurMap()
    return rexxarRouteEnabled()
end

QM._CollectPatrolPaths = function(mapID)
    return collectPatrolPaths(PATROL_MAPS[mapID])
end

FP:On("PLAYER_LOGIN", function()
    if C_Timer and C_Timer.After then
        C_Timer.After(2, ensureDevilsaurOverlay)
    else
        ensureDevilsaurOverlay()
    end
end)
