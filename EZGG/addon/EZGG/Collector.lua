-- EZGG: passive local Forever 1.60.1 world data collector & pin-drift analyzer.
-- Records verified creature, world object, vendor, quest giver/turn-in, and loot
-- drop coordinates into the account-wide SavedVariable `EZGGCollectedDB`, plus what
-- items disenchant into.
--
-- Design goals:
--   * 100% local & anonymous (never transmits data anywhere, never records
--     character names, realm names, account info, chat, gold, or bag contents)
--     & Midnight 12.0 secret-safe.
--   * Zero combat taint and negligible CPU cost (GUID + spatial deduplication).
--   * Strict proximity gating: only records coordinates when you are actually
--     interacting/looting/close (<= 10 yd = exact, <= 28 yd = near). Distant
--     targets record metadata only so map coordinates stay clean and accurate.
--   * Built-in QuestieDB drift analyzer (/ezgg collect drift) to measure exact
--     (dx, dy) pin shift per zone from your own live gameplay.
local _, FP = ...
local C = {}
FP.Collector = C

local SCHEMA_VERSION = 1
local MAX_SPAWNS_PER_ZONE = 30
local MERGE_DIST_EXACT  = 0.75  -- map % (0..100): exact interacted or <=10 yd idle spawn
local MERGE_DIST_NEAR   = 1.40  -- map % (0..100): <=28 yd idle spawn
local MERGE_DIST_CORPSE = 2.50  -- map % (0..100): loot/corpse fallback (may be kited)

-- Gathering & world-object interaction spell IDs (Classic / Forever)
local GATHER_SPELLS = {
    [2366]  = "herb",    -- Herb Gathering
    [2368]  = "herb",
    [3570]  = "herb",
    [11993] = "herb",
    [2575]  = "mine",    -- Mining
    [2576]  = "mine",
    [3564]  = "mine",
    [10248] = "mine",
    [3365]  = "open",    -- Opening
    [6477]  = "open",    -- Opening - No Text
    [6478]  = "open",    -- Opening
    [1804]  = "lock",    -- Pick Lock
}

-- Session-only dedup caches (never saved to disk)
local seenGUID = {}     -- [guid] = best accuracy recorded this session (1 or 2)
local lootedGUID = {}   -- [guid] = true (prevents double-counting reopened corpses)
local seenMapMeta = {}  -- [mapID] = true
local pendingGather = nil -- { target = name, kind = "herb"|"mine"|"open", at = time }
local PICK_POCKET_SPELL = 921 -- Rogue: Pick Pocket
local PICK_POCKET_WINDOW = 3  -- seconds from the cast to its loot window
local pickPocket = nil -- { guid = target GUID or nil, at = GetTime() } of the last Pick Pocket cast
local SKIN_SPELLS = { [8613] = true, [8617] = true, [8618] = true, [10768] = true } -- Skinning, ranks 1-4
local SKIN_WINDOW = 3         -- seconds from the finished cast to its loot window
local skinnedAt = nil         -- GetTime() of the last Skinning cast, until its loot window closes
local DISENCHANT_SPELL = 13262
local DISENCHANT_WINDOW = 10  -- seconds from the start of the cast to its loot window
local disenchant = nil        -- the Disenchant cast in progress (noteDisenchant)
local disenchantOpen = false  -- its loot window is still open
local openKills = {}          -- [guid] = { id = npcID, at = GetTime() } solo kills whose loot isn't known yet
local CORPSE_CHECK = 1.5      -- seconds between looks at a fresh corpse: loot appears a moment after death
local CORPSE_KEEP = 600       -- forget a corpse you left unlooted after this long

---------------------------------------------------------------------------
-- Midnight 12.0 secret-safe helpers
---------------------------------------------------------------------------
local function safeString(v)
    if type(v) ~= "string" then return nil end
    if issecretvalue and issecretvalue(v) then return nil end
    if v == "" then return nil end
    return v
end

local function safeNumber(v)
    if type(v) ~= "number" then return nil end
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end

local function safeBool(v)
    if v == nil then return false end
    if issecretvalue and issecretvalue(v) then return false end
    return v and true or false
end

local function round2(v)
    return math.floor(v * 100 + 0.5) / 100
end

local function currentActivity()
    local instType = "world"
    if IsInInstance then
        local ok, inside, itype = pcall(IsInInstance)
        if ok and safeBool(inside) then
            instType = safeString(itype) or "instance"
        end
    end
    if instType == "world" or instType == "none" then
        return "world", nil, nil
    end
    local instID, instName, maxPlayers
    if GetInstanceInfo then
        local ok, name, itype, _, _, maxP, _, _, id = pcall(GetInstanceInfo)
        if ok then
            instName   = safeString(name)
            instType   = safeString(itype) or instType
            maxPlayers = safeNumber(maxP)
            instID     = safeNumber(id)
        end
    end
    if instID and instID > 0 then
        local db = C.DB()
        local entry = db.instances[instID] or {}
        entry.name = instName or entry.name
        entry.type = instType or entry.type -- "party" (dungeon), "raid", "pvp" (BG), "arena", "scenario"
        if maxPlayers and maxPlayers > 0 then entry.max = maxPlayers end
        db.instances[instID] = entry
    end
    return instType, instID, instName
end

local function inInstance()
    local act = currentActivity()
    return act ~= "world"
end

local function parseGUID(guid)
    guid = safeString(guid)
    if not guid then return nil, nil end
    local kind, idStr = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
    if not kind or not idStr then return nil, nil end
    local id = tonumber(idStr)
    if not id or id <= 0 then return nil, nil end
    return kind, id
end

local function itemIDFromLink(link)
    link = safeString(link)
    if not link then return nil end
    return tonumber(link:match("item:(%d+)"))
end

---------------------------------------------------------------------------
-- SavedVariables management (account-wide EZGGCollectedDB)
---------------------------------------------------------------------------
local function initStore(db)
    db.schema    = SCHEMA_VERSION
    db.meta      = db.meta or {}
    db.chars     = nil -- strictly anonymous: never store character or realm names
    db.maps      = db.maps or {}
    db.instances = db.instances or {}
    db.npcs      = db.npcs or {}
    db.objects   = db.objects or {}
    db.quests    = db.quests or {}
    db.disenchants = db.disenchants or {} -- [itemID] = { n = times, q = quality, l = item level, c = class, m = materials }
    db.phantom   = db.phantom or {} -- QuestieDB quests an NPC did NOT actually offer (unreleased/gated/missing prereq)
    db.pins      = db.pins or {}

    if GetBuildInfo then
        local ok, ver, build, _, toc = pcall(GetBuildInfo)
        if ok then
            db.meta.build    = safeString(ver) or db.meta.build
            db.meta.buildNum = safeString(build) or db.meta.buildNum
            db.meta.toc      = safeNumber(toc) or db.meta.toc
        end
    end
    if GetLocale then
        local ok, loc = pcall(GetLocale)
        if ok and safeString(loc) then db.meta.locale = loc end
    end
    return db
end

function C.DB()
    if type(_G.EZGGCollectedDB) ~= "table" then
        _G.EZGGCollectedDB = {}
    end
    return initStore(_G.EZGGCollectedDB)
end

function C.IsEnabled()
    if not FP.db then return true end
    if not FP.db.collector then return true end
    return FP.db.collector.enabled ~= false
end

function C.SetEnabled(v)
    if not FP.db then return end
    FP.db.collector = FP.db.collector or { enabled = true }
    FP.db.collector.enabled = v and true or false
end

function C.Reset()
    _G.EZGGCollectedDB = initStore({})
    seenGUID = {}
    lootedGUID = {}
    seenMapMeta = {}
    pendingGather = nil
    pickPocket = nil
    skinnedAt = nil
    disenchant, disenchantOpen = nil, false
    openKills = {}
end

---------------------------------------------------------------------------
-- Player position & map metadata
---------------------------------------------------------------------------
local function recordMapMeta(mapID)
    if not mapID or seenMapMeta[mapID] then return end
    seenMapMeta[mapID] = true
    local db = C.DB()
    local entry = db.maps[mapID] or {}
    if C_Map and C_Map.GetMapInfo then
        local ok, info = pcall(C_Map.GetMapInfo, mapID)
        if ok and type(info) == "table" then
            entry.name   = safeString(info.name) or entry.name
            entry.parent = safeNumber(info.parentMapID) or entry.parent
        end
    end
    if C_Map and C_Map.GetMapWorldSize then
        local ok, w, h = pcall(C_Map.GetMapWorldSize, mapID)
        if ok and safeNumber(w) and safeNumber(h) and w > 0 and h > 0 then
            entry.w = round2(w)
            entry.h = round2(h)
        end
    end
    db.maps[mapID] = entry
end

local function playerPosition()
    if inInstance() then return nil, nil, nil end
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then
        return nil, nil, nil
    end
    local okM, mapID = pcall(C_Map.GetBestMapForUnit, "player")
    mapID = okM and safeNumber(mapID) or nil
    if not mapID or mapID <= 0 then return nil, nil, nil end
    local okP, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
    if not (okP and pos and pos.GetXY) then return nil, nil, nil end
    local okXY, x, y = pcall(pos.GetXY, pos)
    x = okXY and safeNumber(x) or nil
    y = okXY and safeNumber(y) or nil
    if not (x and y) or (x == 0 and y == 0) then return nil, nil, nil end
    recordMapMeta(mapID)
    return mapID, round2(x * 100), round2(y * 100)
end

---------------------------------------------------------------------------
-- Spatial deduplication (keeps SavedVariables compact & accurate)
---------------------------------------------------------------------------
local function addSpawn(record, mapID, x, y, acc)
    if not (record and mapID and x and y) then return false end
    acc = acc or 2
    record.s = record.s or {}
    local list = record.s[mapID]
    if not list then
        record.s[mapID] = { { x, y, acc } }
        return true
    end

    local mergeDist = (acc == 1) and MERGE_DIST_EXACT
        or (acc == 2 and MERGE_DIST_NEAR or MERGE_DIST_CORPSE)
    local mergeSq = mergeDist * mergeDist
    local nearIdx, nearDistSq

    for i = 1, #list do
        local pt = list[i]
        local dx = pt[1] - x
        local dy = pt[2] - y
        local d2 = dx * dx + dy * dy
        -- Use the wider radius when comparing against a weaker point so an alive
        -- spawn near a kited corpse replaces the corpse spot cleanly.
        local ptAcc = pt[3] or 2
        local rad = mergeDist
        if ptAcc > acc then
            rad = (ptAcc >= 3) and MERGE_DIST_CORPSE or MERGE_DIST_NEAR
        end
        if d2 <= rad * rad and (not nearDistSq or d2 < nearDistSq) then
            nearIdx = i
            nearDistSq = d2
        end
    end

    if nearIdx then
        local existing = list[nearIdx]
        -- Upgrade weaker points (corpse=3 -> near=2 -> exact=1) when we get a cleaner reading.
        if acc < (existing[3] or 2) then
            existing[1], existing[2], existing[3] = x, y, acc
            return true
        end
        return false
    end

    if #list >= MAX_SPAWNS_PER_ZONE then
        -- If full, allow a cleaner spawn (1 or 2) to evict a weaker spot (e.g. corpse=3).
        local worstIdx, worstAcc = nil, acc
        for i = 1, #list do
            local pa = list[i][3] or 2
            if pa > worstAcc then
                worstAcc = pa
                worstIdx = i
            end
        end
        if worstIdx then
            list[worstIdx] = { x, y, acc }
            return true
        end
        return false
    end

    list[#list + 1] = { x, y, acc }
    return true
end

---------------------------------------------------------------------------
-- Unit proximity & NPC capture
---------------------------------------------------------------------------
local function unitAccuracy(unit, forcedExact)
    if forcedExact then return 1 end
    -- Never call CheckInteractDistance in combat lockdown (protected in Midnight 12.0)
    -- and never record coordinates for dead or in-combat creatures.
    if InCombatLockdown and InCombatLockdown() then return nil end
    if UnitIsDeadOrGhost and safeBool(select(2, pcall(UnitIsDeadOrGhost, unit))) then return nil end
    if UnitIsDead and safeBool(select(2, pcall(UnitIsDead, unit))) then return nil end
    if UnitAffectingCombat and safeBool(select(2, pcall(UnitAffectingCombat, unit))) then return nil end

    if CheckInteractDistance then
        local ok3, close3 = pcall(CheckInteractDistance, unit, 3) -- ~9.9 yd (Duel)
        if ok3 and safeBool(close3) then return 1 end
        local ok2, close2 = pcall(CheckInteractDistance, unit, 2) -- ~11.1 yd (Trade)
        if ok2 and safeBool(close2) then return 1 end
    end
    if IsItemInRange then
        local okI, closeI = pcall(IsItemInRange, 8149, unit) -- Voodoo Charm ~8 yd
        if okI and safeBool(closeI) then return 1 end
    end
    if CheckInteractDistance then
        local ok4, close4 = pcall(CheckInteractDistance, unit, 4) -- ~28 yd (Follow)
        if ok4 and safeBool(close4) then return 2 end
    end
    return nil -- too far away to trust player position as NPC position
end

local function touchUpdated(db)
    if time then
        db.meta.updatedAt = time()
    end
end

local function ensureNPC(npcID)
    local db = C.DB()
    local rec = db.npcs[npcID]
    if not rec then
        rec = {}
        db.npcs[npcID] = rec
    end
    return rec, db
end

local function recordUnit(unit, forcedExact, flag)
    if not C.IsEnabled() then return nil end
    if not (UnitExists and safeBool(select(2, pcall(UnitExists, unit)))) then return nil end
    if UnitIsPlayer and safeBool(select(2, pcall(UnitIsPlayer, unit))) then return nil end
    if UnitPlayerControlled and safeBool(select(2, pcall(UnitPlayerControlled, unit))) then return nil end

    local okG, guid = pcall(UnitGUID, unit)
    if not okG then return nil end
    local kind, id = parseGUID(guid)
    if not (id and (kind == "Creature" or kind == "Vehicle")) then return nil end

    local acc = unitAccuracy(unit, forcedExact)
    local prevAcc = seenGUID[guid]
    local needMeta = (prevAcc == nil)
    local needCoord = (acc ~= nil) and (prevAcc == nil or acc < prevAcc)

    if not needMeta and not needCoord and not flag then
        return id
    end

    local rec, db = ensureNPC(id)

    if needMeta or not rec.n then
        if UnitName then
            local ok, name = pcall(UnitName, unit)
            name = ok and safeString(name) or nil
            if name and name ~= "Unknown" then rec.n = name end
        end
        if UnitLevel then
            local ok, lvl = pcall(UnitLevel, unit)
            lvl = ok and safeNumber(lvl) or nil
            if lvl and lvl > 0 then
                if not rec.l or lvl < rec.l then rec.l = lvl end
                if not rec.lh or lvl > rec.lh then rec.lh = lvl end
            elseif lvl == -1 then
                rec.boss = true
            end
        end
        if UnitClassification then
            local ok, cls = pcall(UnitClassification, unit)
            cls = ok and safeString(cls) or nil
            if cls and cls ~= "normal" then rec.c = cls end
        end
        if UnitCreatureType then
            local ok, ct = pcall(UnitCreatureType, unit)
            ct = ok and safeString(ct) or nil
            if ct then rec.t = ct end
        end
        if UnitReaction then
            local ok, react = pcall(UnitReaction, unit, "player")
            react = ok and safeNumber(react) or nil
            if react then
                local fac
                if UnitFactionGroup then
                    local okF, f = pcall(UnitFactionGroup, "player")
                    fac = okF and safeString(f) or nil
                end
                if fac == "Horde" then
                    rec.rh = react
                elseif fac == "Alliance" then
                    rec.ra = react
                else
                    rec.r = react
                end
            end
        end
        -- The NPC's own side (Horde / Alliance / Neutral), so quest pins can hide the other
        -- faction's quest givers. It's a fact about the NPC, not about who saw it.
        if UnitFactionGroup then
            local ok, f = pcall(UnitFactionGroup, unit)
            f = ok and safeString(f) or nil
            rec.fg = (f == "Horde" or f == "Alliance") and f or "Neutral"
        end
    end

    if flag then rec[flag] = true end

    local act, instID = currentActivity()
    if act ~= "world" and instID then
        rec.inst = rec.inst or {}
        rec.inst[instID] = true
    elseif needCoord then
        local mapID, x, y = playerPosition()
        if mapID and x and y then
            addSpawn(rec, mapID, x, y, acc)
        end
    end

    seenGUID[guid] = (acc and (not prevAcc or acc < prevAcc)) and acc or (prevAcc or 9)
    touchUpdated(db)
    return id
end

---------------------------------------------------------------------------
-- World objects, vendors, quests & loot capture
---------------------------------------------------------------------------
local function ensureObject(key, objID, name, kind)
    local db = C.DB()
    local rec = db.objects[key]
    if not rec then
        rec = {}
        db.objects[key] = rec
    end
    if objID and not rec.id then rec.id = objID end
    if name and name ~= "" and not rec.n then rec.n = name end
    if kind and not rec.k then rec.k = kind end
    return rec, db
end

local function playerIdentity()
    -- Strictly anonymous gameplay context only (class/race/faction/level for
    -- quest & class-trainer tagging). Never reads or stores player/realm names.
    local cls, race, fac, lvl
    if UnitClass then
        local ok, _, c = pcall(UnitClass, "player")
        if ok then cls = safeString(c) end
    end
    if UnitRace then
        local ok, _, r = pcall(UnitRace, "player")
        if ok then race = safeString(r) end
    end
    if UnitFactionGroup then
        local ok, f = pcall(UnitFactionGroup, "player")
        if ok then fac = safeString(f) end
    end
    if UnitLevel then
        local ok, l = pcall(UnitLevel, "player")
        if ok then lvl = safeNumber(l) end
    end
    return cls, race, fac, lvl
end

local function recordQuestEndpoint(field)
    if not C.IsEnabled() then return end
    local qid
    if GetQuestID then
        local ok, id = pcall(GetQuestID)
        qid = ok and safeNumber(id) or nil
    end
    if not qid or qid <= 0 then return end

    local title
    if GetTitleText then
        local ok, t = pcall(GetTitleText)
        title = ok and safeString(t) or nil
    end

    local okG, guid = pcall(UnitGUID, "npc")
    local kind, id
    if okG then kind, id = parseGUID(guid) end

    local act, instID = currentActivity()
    local mapID, x, y = playerPosition()
    local db = C.DB()
    local q = db.quests[qid]
    if not q then q = {}; db.quests[qid] = q end
    if title then q.t = title end

    if GetQuestTagInfo then
        local okTag, _, tagName = pcall(GetQuestTagInfo, qid)
        if okTag and safeString(tagName) then q.tag = tagName end
    end
    if act ~= "world" then
        q.act = act -- "party" (dungeon), "raid", "pvp" (BG), "arena"
        if instID then q.inst = instID end
    end

    -- Track which classes, races, and factions have encountered this quest
    -- so class-only / race-only / faction-only quests stay cleanly distinguished.
    local cls, race, fac, pLvl = playerIdentity()
    if cls then
        q.cls = q.cls or {}
        q.cls[cls] = true
    end
    if race then
        q.races = q.races or {}
        q.races[race] = true
    end
    if fac then
        q.fac = q.fac or {}
        q.fac[fac] = true
    end
    if field == "s" then
        q.offered = true
        if pLvl and pLvl > 0 and (not q.minLvlSeen or pLvl < q.minLvlSeen) then
            q.minLvlSeen = pLvl
        end
        if db.phantom and db.phantom[qid] then
            q.unlockedAtLvl = pLvl
            db.phantom[qid] = nil
        end
    end

    local epKind
    if kind == "Creature" or kind == "Vehicle" then
        epKind = "npc"
        recordUnit("npc", true, "q")
    elseif kind == "GameObject" then
        epKind = "obj"
        local objName
        if UnitName then
            local okN, n = pcall(UnitName, "npc")
            objName = okN and safeString(n) or nil
        end
        local rec = ensureObject(id, id, objName, "quest")
        if act ~= "world" and instID then
            rec.inst = rec.inst or {}
            rec.inst[instID] = true
        elseif mapID and x and y then
            addSpawn(rec, mapID, x, y, 1)
        end
    end

    if epKind or (mapID and x and y) or instID then
        local ep = q[field] or {}
        if epKind then ep.kind = epKind end
        if id then ep.id = id end
        if act ~= "world" and instID then
            ep.act  = act
            ep.inst = instID
        elseif mapID and x and y then
            ep.map = mapID
            ep.x = x
            ep.y = y
        end
        q[field] = ep
        touchUpdated(db)
    end
end

local function recordQuestAccepted(_, arg1, arg2)
    if not C.IsEnabled() then return end
    -- Classic fires QUEST_ACCEPTED(questLogIndex, questID); Retail/12.0 fires QUEST_ACCEPTED(questID)
    local qid = safeNumber(arg2) or safeNumber(arg1)
    if not qid or qid <= 0 then return end
    local db = C.DB()
    local q = db.quests[qid]
    if not q then q = {}; db.quests[qid] = q end

    if GetQuestTagInfo then
        local okTag, _, tagName = pcall(GetQuestTagInfo, qid)
        if okTag and safeString(tagName) then q.tag = tagName end
    end
    local act, instID = currentActivity()
    if act ~= "world" then
        q.act = act
        if instID then q.inst = instID end
    end

    local cls, race, fac = playerIdentity()
    if cls  then q.cls   = q.cls   or {}; q.cls[cls]    = true end
    if race then q.races = q.races or {}; q.races[race] = true end
    if fac  then q.fac   = q.fac   or {}; q.fac[fac]    = true end

    -- Grab quest level & log header (e.g. "Hunter", "Blackrock Depths") when available
    if GetQuestLogIndexByID and GetQuestLogTitle then
        local okI, idx = pcall(GetQuestLogIndexByID, qid)
        idx = okI and safeNumber(idx) or nil
        if idx and idx > 0 then
            local okT, title, level = pcall(GetQuestLogTitle, idx)
            if okT then
                if safeString(title) then q.t = title end
                if safeNumber(level) and level > 0 then q.lvl = level end
            end
            for h = idx - 1, 1, -1 do
                local okH, hTitle, _, _, isHeader = pcall(GetQuestLogTitle, h)
                if okH and safeBool(isHeader) and safeString(hTitle) then
                    q.cat = hTitle
                    break
                end
            end
        end
    end
    touchUpdated(db)
end

local function isQuestCompleted(qid)
    if not qid then return false end
    if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
        local ok, v = pcall(C_QuestLog.IsQuestFlaggedCompleted, qid)
        if ok and safeBool(v) then return true end
    elseif IsQuestFlaggedCompleted then
        local ok, v = pcall(IsQuestFlaggedCompleted, qid)
        if ok and safeBool(v) then return true end
    end
    return false
end

local function isQuestActive(qid)
    if not qid then return false end
    if C_QuestLog and C_QuestLog.IsOnQuest then
        local ok, v = pcall(C_QuestLog.IsOnQuest, qid)
        if ok and safeBool(v) then return true end
    elseif GetQuestLogIndexByID then
        local ok, idx = pcall(GetQuestLogIndexByID, qid)
        if ok and safeNumber(idx) and idx > 0 then return true end
    end
    return false
end

-- Server-verified quest availability capture on GOSSIP_SHOW:
-- Records every quest the NPC ACTUALLY offers at your current level/class/race/faction,
-- and flags any QuestieDB quest claimed on this NPC that was NOT offered (and isn't
-- already completed or in your log) into `db.phantom[questID]` so future map pins never
-- draw misleading `!` markers for unreleased or hidden-prereq quests!
local function recordGossipAvailability()
    if not C.IsEnabled() then return end
    local npcID = recordUnit("npc", true)
    if not npcID then return end

    local avail
    if C_GossipInfo and C_GossipInfo.GetAvailableQuests then
        local ok, list = pcall(C_GossipInfo.GetAvailableQuests)
        if ok and type(list) == "table" then avail = list end
    end
    if not avail then return end

    local db = C.DB()
    local rec = ensureNPC(npcID)
    local cls, race, fac, pLvl = playerIdentity()
    local act, instID = currentActivity()
    local mapID, x, y = playerPosition()
    local offeredSet = {}
    local touched = false

    for _, info in ipairs(avail) do
        local qid = type(info) == "table" and safeNumber(info.questID) or nil
        if qid and qid > 0 then
            offeredSet[qid] = true
            rec.q = true
            rec.offers = rec.offers or {}
            rec.offers[qid] = true

            local q = db.quests[qid]
            if not q then q = {}; db.quests[qid] = q end
            q.offered = true
            local title = safeString(info.title)
            if title then q.t = title end
            local qLvl = safeNumber(info.questLevel)
            if qLvl and qLvl > 0 then q.lvl = qLvl end
            if pLvl and pLvl > 0 and (not q.minLvlSeen or pLvl < q.minLvlSeen) then
                q.minLvlSeen = pLvl
            end
            if safeBool(info.repeatable) or (safeNumber(info.frequency) and info.frequency > 0) then
                q.rep = true
            end
            if cls  then q.cls   = q.cls   or {}; q.cls[cls]    = true end
            if race then q.races = q.races or {}; q.races[race] = true end
            if fac  then q.fac   = q.fac   or {}; q.fac[fac]    = true end

            local ep = q.s or {}
            ep.kind = "npc"
            ep.id = npcID
            if act ~= "world" and instID then
                ep.act  = act
                ep.inst = instID
            elseif mapID and x and y then
                ep.map, ep.x, ep.y = mapID, x, y
            end
            q.s = ep

            -- If this quest was previously flagged as gated/phantom, clear it now that it's offered!
            if db.phantom[qid] then
                q.unlockedAtLvl = pLvl
                db.phantom[qid] = nil
            end
            touched = true
        end
    end

    -- Compare against optional QuestieDB to catch misleading/unavailable `!` quests on this NPC
    local Q = _G.LibQuestieDB
    local NPC = Q and Q.Npc
    if NPC and NPC.questStarts then
        local okS, expected = pcall(NPC.questStarts, npcID)
        if okS and type(expected) == "table" then
            for _, qid in ipairs(expected) do
                if type(qid) == "number" and qid > 0
                    and not offeredSet[qid]
                    and not (db.quests[qid] and db.quests[qid].offered)
                    and not isQuestCompleted(qid)
                    and not isQuestActive(qid) then
                    local ph = db.phantom[qid] or { npc = npcID, seen = 0 }
                    ph.npc = npcID
                    if mapID then ph.map = mapID end
                    if pLvl and pLvl > 0 and (not ph.maxLvl or pLvl > ph.maxLvl) then
                        ph.maxLvl = pLvl
                    end
                    if cls then ph.cls = cls end
                    if fac then ph.fac = fac end
                    ph.seen = (ph.seen or 0) + 1
                    db.phantom[qid] = ph
                    touched = true
                end
            end
        end
    end

    if touched then touchUpdated(db) end
end

local function recordTrainer()
    if not C.IsEnabled() then return end
    local npcID = recordUnit("npc", true, "tr")
    if not npcID then return end
    local rec, db = ensureNPC(npcID)
    local isTrade = false
    if IsTradeskillTrainer then
        local ok, v = pcall(IsTradeskillTrainer)
        isTrade = ok and safeBool(v)
    end
    if isTrade then
        rec.trTrade = true
    else
        local cls = select(1, playerIdentity())
        if cls then
            rec.trCls = rec.trCls or {}
            rec.trCls[cls] = true
        end
    end
    touchUpdated(db)
end

-- One vendor slot as saved in npcs[id].sells[itemID]:
--   p   = price in copper (the highest seen: reputation discounts only lower it)
--   q   = items per purchase, when more than 1
--   lim = limited stock: the most seen in stock at once (absent = unlimited)
--   c   = other costs: { { item = itemID, n = count } | { cur = currencyID, n = count } | { name = "Honor", n = count } }
-- Older saves hold `true` (sold, no details); the next visit fills it in.
local function merchantInfo(i)
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local ok, info = pcall(C_MerchantFrame.GetItemInfo, i)
        if ok and type(info) == "table" then
            return safeNumber(info.price), safeNumber(info.stackCount), safeNumber(info.numAvailable), info.hasExtendedCost
        end
    end
    if GetMerchantItemInfo then
        local ok, _, _, price, stack, avail, _, _, ext = pcall(GetMerchantItemInfo, i)
        if ok then return safeNumber(price), safeNumber(stack), safeNumber(avail), ext end
    end
end

local function merchantCosts(i)
    if not (GetMerchantItemCostInfo and GetMerchantItemCostItem) then return nil end
    local ok, count = pcall(GetMerchantItemCostInfo, i)
    count = ok and safeNumber(count) or 0
    if count <= 0 then return nil end
    local costs = {}
    for j = 1, count do
        local okC, _, value, link, currencyName = pcall(GetMerchantItemCostItem, i, j)
        value = okC and safeNumber(value) or nil
        if value and value > 0 then
            link = safeString(link)
            local itemID = link and tonumber(link:match("item:(%d+)"))
            local currencyID = link and tonumber(link:match("currency:(%d+)"))
            if itemID then
                costs[#costs + 1] = { item = itemID, n = value }
            elseif currencyID then
                costs[#costs + 1] = { cur = currencyID, n = value }
            else
                local name = safeString(currencyName)
                if name then costs[#costs + 1] = { name = name, n = value } end
            end
        end
    end
    return #costs > 0 and costs or nil
end

function C.ReadMerchantSlot(i, old)
    local price, stack, avail, ext = merchantInfo(i)
    local slot = {}
    if price and price > 0 then
        slot.p = math.max(price, old and old.p or 0)
    elseif old and old.p then
        slot.p = old.p
    end
    if stack and stack > 1 then slot.q = stack end
    if avail and avail >= 0 then
        slot.lim = math.max(avail, old and old.lim or 0)
    elseif old and old.lim then
        slot.lim = old.lim
    end
    if ext or not slot.p then slot.c = merchantCosts(i) end
    if not slot.c and old and old.c then slot.c = old.c end
    if next(slot) == nil then return old or true end
    return slot
end

local function offerKey(o)
    if type(o) ~= "table" then return tostring(o) end
    local parts = { tostring(o.p), tostring(o.q), tostring(o.lim) }
    for _, c in ipairs(o.c or {}) do
        parts[#parts + 1] = tostring(c.item or c.cur or c.name) .. "x" .. tostring(c.n)
    end
    return table.concat(parts, "|")
end

function C.SameOffer(a, b) return offerKey(a) == offerKey(b) end

local function recordVendor()
    if not C.IsEnabled() then return end
    local npcID = recordUnit("npc", true, "v")
    if not npcID then return end
    if not (GetMerchantNumItems and GetMerchantItemLink) then return end

    local okN, n = pcall(GetMerchantNumItems)
    n = okN and safeNumber(n) or 0
    if n <= 0 then return end

    local rec, db = ensureNPC(npcID)
    rec.sells = rec.sells or {}
    local changed = false
    for i = 1, n do
        local okL, link = pcall(GetMerchantItemLink, i)
        local itemID = okL and itemIDFromLink(link) or nil
        if itemID then
            local old = rec.sells[itemID]
            local new = C.ReadMerchantSlot(i, type(old) == "table" and old or nil)
            if not C.SameOffer(old, new) then
                rec.sells[itemID] = new
                changed = true
            end
        end
    end
    if changed then touchUpdated(db) end
end

-- Everything a loot slot came from: { { guid, count }, ... }, or nil when the game doesn't say.
local function lootSources(slot)
    if not GetLootSourceInfo then return nil end
    local got = { pcall(GetLootSourceInfo, slot) }
    if not (got[1] and got[2]) then return nil end
    local out = {}
    for i = 2, #got, 2 do out[#out + 1] = { got[i], got[i + 1] } end
    return out
end

---------------------------------------------------------------------------
-- Disenchanting: what each item turns into
---------------------------------------------------------------------------
-- Green or better weapons and armor in your bags, as they were when the cast began: by the time
-- the loot window opens, the item may already be gone.
local function disenchantableItems()
    local out = {}
    local CC = C_Container
    if not (CC and CC.GetContainerNumSlots and CC.GetContainerItemInfo and C_Item) then return out end
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, CC.GetContainerNumSlots(bag) or 0 do
            local info = CC.GetContainerItemInfo(bag, slot)
            local id, quality = info and safeNumber(info.itemID), info and safeNumber(info.quality)
            if id and quality and quality >= 2 then
                local class = C_Item.GetItemInfoInstant and select(6, C_Item.GetItemInfoInstant(id))
                if class == 2 or class == 4 then
                    local link = safeString(info.hyperlink)
                    local item = { id = id, q = quality, c = class, bag = bag, slot = slot,
                        name = link and link:match("%[(.-)%]") }
                    if link and C_Item.GetDetailedItemLevelInfo then
                        local okL, lvl = pcall(C_Item.GetDetailedItemLevelInfo, link)
                        item.l = okL and safeNumber(lvl) or nil
                    end
                    if C_Item.GetItemGUID and ItemLocation and ItemLocation.CreateFromBagAndSlot then
                        local okG, guid = pcall(function()
                            return C_Item.GetItemGUID(ItemLocation:CreateFromBagAndSlot(bag, slot))
                        end)
                        item.guid = okG and safeString(guid) or nil
                    end
                    out[#out + 1] = item
                end
            end
        end
    end
    return out
end

local function noteDisenchant(target, castGUID)
    local ok, items = pcall(disenchantableItems)
    disenchant = { at = (GetTime and GetTime()) or 0, name = safeString(target), cast = safeString(castGUID),
        items = ok and items or {} }
end

-- All matches must be the same item: with two different candidates it isn't clear which one went.
local function onlyItem(items, test)
    local found
    for _, item in ipairs(items) do
        if test(item) then
            if found and found.id ~= item.id then return nil end
            found = item
        end
    end
    return found
end

-- Which item was disenchanted: the loot's own source if the game gives it, else the name the
-- cast was aimed at, else the one item that is now locked or gone.
local function disenchantedItem(d, numSlots)
    for slot = 1, numSlots do
        for _, src in ipairs(lootSources(slot) or {}) do
            local guid = safeString(src[1])
            local item = guid and onlyItem(d.items, function(it) return it.guid == guid end)
            if item then return item end
        end
    end
    local item = d.name and onlyItem(d.items, function(it) return it.name == d.name end)
    if item then return item end
    return onlyItem(d.items, function(it)
        local ok, info = pcall(C_Container.GetContainerItemInfo, it.bag, it.slot)
        return ok and (not info or info.itemID ~= it.id or info.isLocked == true)
    end)
end

-- Records the open loot window as a disenchant result. Returns true when the window is one,
-- so it isn't also taken for a creature's loot.
local function recordDisenchant(numSlots)
    local d = disenchant
    if not (d or disenchantOpen) then return false end
    for slot = 1, numSlots do
        for _, src in ipairs(lootSources(slot) or {}) do
            local kind = parseGUID(src[1])
            if kind == "Creature" or kind == "Vehicle" or kind == "GameObject" then return false end
        end
    end
    if not d then return true end -- the same window, announced a second time
    if ((GetTime and GetTime()) or 0) - d.at > DISENCHANT_WINDOW then
        disenchant = nil
        return false
    end
    disenchant, disenchantOpen = nil, true

    local db = C.DB()
    local item = disenchantedItem(d, numSlots)
    if not item then
        db.meta.disenchantsUnknown = (db.meta.disenchantsUnknown or 0) + 1
        return true
    end
    local rec = db.disenchants[item.id] or { n = 0, m = {} }
    rec.t, rec.q, rec.l, rec.c = item.name or rec.t, item.q, item.l or rec.l, item.c
    rec.n = rec.n + 1
    for slot = 1, numSlots do
        local okL, link = pcall(GetLootSlotLink, slot)
        local mat = okL and itemIDFromLink(link) or nil
        if mat then
            local okI, _, _, qty = pcall(GetLootSlotInfo, slot)
            local m = rec.m[mat] or { 0, 0 } -- { times it came up, total received }
            m[1], m[2] = m[1] + 1, m[2] + (okI and safeNumber(qty) or 1)
            rec.m[mat] = m
        end
    end
    db.disenchants[item.id] = rec
    touchUpdated(db)
    return true
end

---------------------------------------------------------------------------
-- Drop chances: solo kills where the outcome is known, including empty corpses
---------------------------------------------------------------------------
-- `kills` and `drops` only cover corpses that had something, so chances worked out from them
-- come out too high. `rate` counts your own kills instead: n = kills, none = of those with
-- nothing on them, drops = [itemID] = kills that had it. Only solo, because in a group you
-- don't see what the others got.
local function rateOf(npcID)
    local rec, db = ensureNPC(npcID)
    rec.rate = rec.rate or { n = 0, none = 0, drops = {} }
    return rec.rate, db
end

local KILL_UNITS = { "target", "softenemy", "mouseover", "focus", "pettarget" }
local function unitForGUID(guid)
    if not UnitGUID then return nil end
    local function is(unit)
        local ok, g = pcall(UnitGUID, unit)
        return ok and safeString(g) == guid
    end
    for _, unit in ipairs(KILL_UNITS) do if is(unit) then return unit end end
    for i = 1, 40 do if is("nameplate" .. i) then return "nameplate" .. i end end
    return nil
end

local function checkCorpses()
    local t = (GetTime and GetTime()) or 0
    local again = false
    for guid, k in pairs(openKills) do
        if t - k.at > CORPSE_KEEP then
            openKills[guid] = nil
        elseif not k.hasLoot then
            local ok, hasLoot = pcall(CanLootUnit, guid)
            if not ok or type(hasLoot) ~= "boolean" or (issecretvalue and issecretvalue(hasLoot)) then
                openKills[guid] = nil -- the game won't say
            elseif hasLoot then
                k.hasLoot = true      -- counted once you loot it
            elseif t - k.at < CORPSE_CHECK * 2 then
                again = true          -- look twice before calling it empty
            else
                local rate, db = rateOf(k.id)
                rate.n, rate.none = rate.n + 1, rate.none + 1
                openKills[guid] = nil
                lootedGUID[guid] = true -- skinning it later isn't loot
                touchUpdated(db)
            end
        end
    end
    if again and FP.Schedule then FP:Schedule("collector_corpses", CORPSE_CHECK, checkCorpses) end
end

local function onPartyKill(_, _, targetGUID)
    if not (C.IsEnabled() and CanLootUnit and FP.Schedule) then return end
    if IsInGroup and safeBool(IsInGroup()) then return end
    local guid = safeString(targetGUID)
    local kind, id = parseGUID(guid)
    if not (id and (kind == "Creature" or kind == "Vehicle")) then return end
    if openKills[guid] or lootedGUID[guid] then return end
    -- Someone else's mob looks empty to you, so it has to be one whose tap can be read.
    local unit = unitForGUID(guid)
    if not unit then return end
    if UnitIsTapDenied then
        local ok, denied = pcall(UnitIsTapDenied, unit)
        if not ok or denied == nil or (issecretvalue and issecretvalue(denied)) or denied then return end
    end
    openKills[guid] = { id = id, at = (GetTime and GetTime()) or 0 }
    FP:Schedule("collector_corpses", CORPSE_CHECK, checkCorpses)
end

local function recordLoot()
    if not C.IsEnabled() then return end
    if not (GetNumLootItems and GetLootSlotLink) then return end

    local okN, numSlots = pcall(GetNumLootItems)
    numSlots = okN and safeNumber(numSlots) or 0
    if numSlots <= 0 then return end
    if recordDisenchant(numSlots) then return end
    -- A corpse can only be skinned once its loot is gone, so this window holds no drops.
    if skinnedAt and ((GetTime and GetTime()) or 0) - skinnedAt <= SKIN_WINDOW then return end

    local act, instID = currentActivity()
    local mapID, x, y = playerPosition()
    local db = C.DB()
    local touched = false
    local countedThisOpen = {}
    local rateSeen = {} -- [guid .. itemID]: two stacks of one item on a corpse are one drop

    -- Pick-pocketing a living mob opens a loot window with that mob's GUID: it's not a kill
    -- and its items aren't drops, and the corpse must still count when it's looted later.
    -- Recognised by a Pick Pocket cast just now, or by the source being your target while it's
    -- still alive (a non-secret "not dead" answer; corpses are always dead).
    local nowT = (GetTime and GetTime()) or 0
    local pp = pickPocket and (nowT - (pickPocket.at or 0)) <= PICK_POCKET_WINDOW and pickPocket or nil
    local targetGUID
    if UnitGUID then
        local okT, g = pcall(UnitGUID, "target")
        targetGUID = okT and safeString(g) or nil
    end
    local targetAlive, targetDead = false, false
    if targetGUID and UnitIsDead then
        local okD, dead = pcall(UnitIsDead, "target")
        if okD and type(dead) == "boolean" and not (issecretvalue and issecretvalue(dead)) then
            targetAlive, targetDead = (dead == false), (dead == true)
        end
    end
    local function isPickPocket(guid)
        if guid == targetGUID then
            if targetDead then return false end -- a corpse, even right after a Pick Pocket try
            if targetAlive then return true end
        end
        return pp and (not pp.guid or pp.guid == guid) and true or false
    end

    -- Also ensure target corpse is captured if GetLootSourceInfo is unavailable
    local fallbackKind, fallbackID, fallbackGUID
    if UnitExists and UnitIsDead and safeBool(select(2, pcall(UnitExists, "target")))
        and safeBool(select(2, pcall(UnitIsDead, "target"))) then
        local okG, g = pcall(UnitGUID, "target")
        if okG then
            local k, id = parseGUID(g)
            if k == "Creature" or k == "Vehicle" then
                fallbackKind, fallbackID, fallbackGUID = k, id, g
            end
        end
    end

    for slot = 1, numSlots do
        local okL, link = pcall(GetLootSlotLink, slot)
        local itemID = okL and itemIDFromLink(link) or nil

        local sources = lootSources(slot)
        if not sources and fallbackGUID then
            sources = { { fallbackGUID, 1 } }
        end

        if sources then
            for _, src in ipairs(sources) do
                local guid = safeString(src[1])
                local kind, id = parseGUID(guid)
                if guid and (kind == "Creature" or kind == "Vehicle") and isPickPocket(guid) then
                    -- Kept apart from kills/drops; the GUID is not marked looted.
                    local rec = ensureNPC(id)
                    if not countedThisOpen[guid] then
                        rec.picks = (rec.picks or 0) + 1
                        countedThisOpen[guid] = "pick"
                    end
                    if itemID then
                        rec.pickDrops = rec.pickDrops or {}
                        rec.pickDrops[itemID] = (rec.pickDrops[itemID] or 0) + 1
                    end
                    touched = true
                elseif guid and not lootedGUID[guid] then
                    if kind == "Creature" or kind == "Vehicle" then
                        local rec = ensureNPC(id)
                        if not countedThisOpen[guid] then
                            rec.kills = (rec.kills or 0) + 1
                            countedThisOpen[guid] = true
                            if openKills[guid] then
                                local rate = rateOf(id)
                                rate.n = rate.n + 1
                            end
                            if act ~= "world" and instID then
                                rec.inst = rec.inst or {}
                                rec.inst[instID] = true
                            else
                                -- Only record corpse coords as tier 3 (loot fallback) if we didn't
                                -- already capture this mob alive & idle before pulling/kiting it.
                                local prevAcc = seenGUID[guid]
                                if mapID and x and y and (not prevAcc or prevAcc > 2) then
                                    addSpawn(rec, mapID, x, y, 3)
                                end
                            end
                        end
                        if itemID then
                            rec.drops = rec.drops or {}
                            rec.drops[itemID] = (rec.drops[itemID] or 0) + 1
                            local once = guid .. ":" .. itemID
                            if openKills[guid] and not rateSeen[once] then
                                rateSeen[once] = true
                                local rate = rateOf(id)
                                rate.drops[itemID] = (rate.drops[itemID] or 0) + 1
                            end
                        end
                        touched = true
                    elseif kind == "GameObject" then
                        local objName = pendingGather and pendingGather.target or nil
                        local objKind = pendingGather and pendingGather.kind or "object"
                        local rec = ensureObject(id, id, objName, objKind)
                        if not countedThisOpen[guid] then
                            rec.opens = (rec.opens or 0) + 1
                            countedThisOpen[guid] = true
                            if act ~= "world" and instID then
                                rec.inst = rec.inst or {}
                                rec.inst[instID] = true
                            elseif mapID and x and y then
                                addSpawn(rec, mapID, x, y, 1)
                            end
                        end
                        if itemID then
                            rec.drops = rec.drops or {}
                            rec.drops[itemID] = (rec.drops[itemID] or 0) + 1
                        end
                        touched = true
                    end
                end
            end
        end
    end

    for guid, how in pairs(countedThisOpen) do
        if how ~= "pick" then
            lootedGUID[guid] = true
            openKills[guid] = nil
        end
    end
    if touched then touchUpdated(db) end
end

local function notePickPocket(spellID)
    if spellID ~= PICK_POCKET_SPELL then return end
    local guid
    if UnitGUID then
        local okG, g = pcall(UnitGUID, "target")
        guid = okG and safeString(g) or nil
    end
    pickPocket = { guid = guid, at = (GetTime and GetTime()) or 0 }
end

local function onSpellSent(_, unit, target, castGUID, spellID)
    if not C.IsEnabled() then return end
    if unit ~= "player" then return end
    spellID = safeNumber(spellID)
    notePickPocket(spellID)
    if spellID == DISENCHANT_SPELL then noteDisenchant(target, castGUID) end
    local kind = spellID and GATHER_SPELLS[spellID]
    if not kind then return end
    target = safeString(target)
    if not target then return end
    local t = (GetTime and GetTime()) or 0
    pendingGather = { target = target, kind = kind, at = t }
end

local function onSpellSucceeded(_, unit, _, spellID)
    if not C.IsEnabled() then return end
    if unit ~= "player" then return end
    spellID = safeNumber(spellID)
    notePickPocket(spellID)
    if spellID and SKIN_SPELLS[spellID] then skinnedAt = (GetTime and GetTime()) or 0 end
    local kind = spellID and GATHER_SPELLS[spellID]
    if not kind then return end
    local nowT = (GetTime and GetTime()) or 0
    if not pendingGather or (nowT - (pendingGather.at or 0)) > 10 then return end
    local name = pendingGather.target
    local mapID, x, y = playerPosition()
    if not (name and mapID and x and y) then return end
    local key = "name:" .. name:lower()
    local rec, db = ensureObject(key, nil, name, kind)
    if addSpawn(rec, mapID, x, y, 1) then
        touchUpdated(db)
    end
end

-- A cancelled Disenchant leaves no loot. Pressing it again during the cast also "fails", with
-- a different cast ID, and must not drop the one that is still going.
local function onSpellStopped(_, unit, castGUID, spellID)
    if unit ~= "player" or not disenchant or safeNumber(spellID) ~= DISENCHANT_SPELL then return end
    if not disenchant.cast or safeString(castGUID) == disenchant.cast then disenchant = nil end
end

local function onLootClosed()
    skinnedAt, disenchantOpen = nil, false
end

---------------------------------------------------------------------------
-- Manual pin stamping (/ezgg collect pin [note])
---------------------------------------------------------------------------
function C.Stamp(note)
    local mapID, x, y = playerPosition()
    if not (mapID and x and y) then
        FP:Print("Can't stamp coordinates here (instances don't expose map positions).")
        return false
    end

    local db = C.DB()
    local stamp = {
        at   = time and time() or 0,
        map  = mapID,
        x    = x,
        y    = y,
        note = (type(note) == "string" and note ~= "") and note or nil,
    }
    if GetSubZoneText then
        local ok, sz = pcall(GetSubZoneText)
        sz = ok and safeString(sz) or nil
        if sz then stamp.subzone = sz end
    end

    -- Attach target NPC if you have one targeted
    if UnitExists and safeBool(select(2, pcall(UnitExists, "target")))
        and not (UnitIsPlayer and safeBool(select(2, pcall(UnitIsPlayer, "target")))) then
        local okG, guid = pcall(UnitGUID, "target")
        if okG then
            local kind, id = parseGUID(guid)
            if id and (kind == "Creature" or kind == "Vehicle") then
                stamp.npc = id
                recordUnit("target", true)
            end
        end
        if UnitName then
            local okN, n = pcall(UnitName, "target")
            stamp.name = okN and safeString(n) or nil
        end
    end

    db.pins[#db.pins + 1] = stamp
    touchUpdated(db)

    local zname = (db.maps[mapID] and db.maps[mapID].name) or ("Map " .. tostring(mapID))
    local who = stamp.name and string.format(" · %s (NPC %s)", stamp.name, tostring(stamp.npc or "?")) or ""
    local ntxt = stamp.note and (" — \"" .. stamp.note .. "\"") or ""
    FP:Print(string.format("|cff33f29eStamped:|r %s (%.2f, %.2f)%s%s", zname, x, y, who, ntxt))
    return true
end

---------------------------------------------------------------------------
-- Statistics & QuestieDB pin-drift analyzer
---------------------------------------------------------------------------
function C.Stats()
    local db = C.DB()
    local npcCount, spawnCount, exactCount, nearCount, corpseCount = 0, 0, 0, 0, 0
    local vendorCount, questGiverCount, dropCount = 0, 0, 0
    local soloKills, emptyKills = 0, 0
    local byMap = {}

    for _, rec in pairs(db.npcs) do
        npcCount = npcCount + 1
        if rec.v then vendorCount = vendorCount + 1 end
        if rec.q then questGiverCount = questGiverCount + 1 end
        if rec.drops then
            for _ in pairs(rec.drops) do dropCount = dropCount + 1 end
        end
        if rec.rate then
            soloKills, emptyKills = soloKills + (rec.rate.n or 0), emptyKills + (rec.rate.none or 0)
        end
        if rec.s then
            for mapID, list in pairs(rec.s) do
                byMap[mapID] = (byMap[mapID] or 0) + #list
                for i = 1, #list do
                    spawnCount = spawnCount + 1
                    local a = list[i][3] or 2
                    if a == 1 then exactCount = exactCount + 1
                    elseif a == 2 then nearCount = nearCount + 1
                    else corpseCount = corpseCount + 1 end
                end
            end
        end
    end

    local objCount, objSpawns = 0, 0
    for _, rec in pairs(db.objects) do
        objCount = objCount + 1
        if rec.s then
            for _, list in pairs(rec.s) do objSpawns = objSpawns + #list end
        end
    end

    local questCount = 0
    for _ in pairs(db.quests) do questCount = questCount + 1 end
    local phantomCount = 0
    for _ in pairs(db.phantom or {}) do phantomCount = phantomCount + 1 end
    local disenchantCount = 0
    for _, rec in pairs(db.disenchants) do disenchantCount = disenchantCount + (rec.n or 0) end

    return {
        npcs         = npcCount,
        spawns       = spawnCount,
        exactSpawns  = exactCount,
        nearSpawns   = nearCount,
        corpseSpawns = corpseCount,
        vendors      = vendorCount,
        questGivers  = questGiverCount,
        drops        = dropCount,
        soloKills    = soloKills,
        emptyKills   = emptyKills,
        disenchants  = disenchantCount,
        disenchantsUnknown = db.meta.disenchantsUnknown or 0,
        objects      = objCount,
        objSpawns    = objSpawns,
        quests       = questCount,
        phantom      = phantomCount,
        pins         = #(db.pins or {}),
        byMap        = byMap,
    }
end

function C.PrintStats()
    local s = C.Stats()
    local db = C.DB()
    local state = C.IsEnabled() and "|cff33f29eON|r" or "|cff8a909eOFF|r"
    FP:Print(string.format(
        "Data Collector [%s]: |cffffffff%d|r NPCs (%d exact, %d near, %d loot) · |cffffffff%d|r objects · |cffffffff%d|r quests (%d gated/phantom) · |cffffffff%d|r vendors · |cffffffff%d|r drops · |cffffffff%d|r pins.",
        state, s.npcs, s.exactSpawns, s.nearSpawns, s.corpseSpawns, s.objects, s.quests, s.phantom, s.vendors, s.drops, s.pins))
    FP:Print(string.format("  For drop chances: |cffffffff%d|r solo kills, %d of them empty. |cffffffff%d|r disenchants%s.",
        s.soloKills, s.emptyKills, s.disenchants,
        s.disenchantsUnknown > 0 and string.format(" (and %d where the item wasn't clear)", s.disenchantsUnknown) or ""))

    local zones = {}
    for mapID, cnt in pairs(s.byMap) do
        local name = (db.maps[mapID] and db.maps[mapID].name) or ("Map " .. tostring(mapID))
        zones[#zones + 1] = { mapID = mapID, name = name, cnt = cnt }
    end
    table.sort(zones, function(a, b) return a.cnt > b.cnt end)
    if #zones > 0 then
        local top = {}
        for i = 1, math.min(#zones, 6) do
            top[#top + 1] = string.format("%s (%d)", zones[i].name, zones[i].cnt)
        end
        FP:Print("  Top zones: " .. table.concat(top, ", "))
    end
    FP:Print("  |cff8a909e100% local on your PC (zero personal/character info, never sent anywhere): WTF\\Account\\<acct>\\SavedVariables\\EZGG.lua (EZGGCollectedDB).|r")
end

-- Compare collected exact (acc == 1) NPC coordinates against optional QuestieDB
-- to measure real per-zone (dx, dy) pin drift on WoW: Forever 1.60.1.
function C.AnalyzeDrift(minDist)
    local Q = _G.LibQuestieDB
    local NPC = Q and Q.Npc
    if not (NPC and NPC.spawns) then return nil, "QuestieDB isn't loaded." end

    local db = C.DB()
    local mapForArea = FP.Merchant and FP.Merchant.MapForArea
    local zones = {}    -- [mapID] = { mapID, name, n, sumDX, sumDY, sumDist, maxDist }
    local outliers = {} -- { npcID, name, mapID, zone, fx, fy, qx, qy, dx, dy, dist }
    local totalMatched = 0
    minDist = minDist or 2.0

    for npcID, rec in pairs(db.npcs) do
        if rec.s then
            local ok, qSpawns = pcall(NPC.spawns, npcID)
            if ok and type(qSpawns) == "table" then
                -- Index QuestieDB spawns by uiMapID so we only compare within the same zone
                local qByMap = {}
                for areaID, pts in pairs(qSpawns) do
                    if type(pts) == "table" then
                        local uMap = mapForArea and mapForArea(areaID)
                        if not uMap and FP.ZONES and FP.ZONES[areaID] then
                            uMap = FP.ZONES[areaID][1]
                        end
                        if uMap then
                            qByMap[uMap] = qByMap[uMap] or {}
                            for _, pt in ipairs(pts) do
                                if type(pt) == "table" and type(pt[1]) == "number" and type(pt[2]) == "number" and pt[1] > 0 then
                                    qByMap[uMap][#qByMap[uMap] + 1] = pt
                                end
                            end
                        end
                    end
                end

                for mapID, fPts in pairs(rec.s) do
                    local qPts = qByMap[mapID]
                    if qPts and #qPts > 0 then
                        for _, fp in ipairs(fPts) do
                            if fp[3] == 1 then -- compare exact spots only
                                local bestDX, bestDY, bestD2, bestQX, bestQY
                                for _, qp in ipairs(qPts) do
                                    local dx = fp[1] - qp[1]
                                    local dy = fp[2] - qp[2]
                                    local d2 = dx * dx + dy * dy
                                    if not bestD2 or d2 < bestD2 then
                                        bestD2 = d2
                                        bestDX, bestDY = dx, dy
                                        bestQX, bestQY = qp[1], qp[2]
                                    end
                                end
                                if bestD2 then
                                    local dist = math.sqrt(bestD2)
                                    totalMatched = totalMatched + 1
                                    local z = zones[mapID]
                                    if not z then
                                        local zname = (db.maps[mapID] and db.maps[mapID].name) or ("Map " .. tostring(mapID))
                                        z = { mapID = mapID, name = zname, n = 0, sumDX = 0, sumDY = 0, sumDist = 0, maxDist = 0 }
                                        zones[mapID] = z
                                    end
                                    z.n = z.n + 1
                                    z.sumDX = z.sumDX + bestDX
                                    z.sumDY = z.sumDY + bestDY
                                    z.sumDist = z.sumDist + dist
                                    if dist > z.maxDist then z.maxDist = dist end

                                    if dist >= minDist then
                                        outliers[#outliers + 1] = {
                                            npcID = npcID,
                                            name  = rec.n or ("NPC " .. tostring(npcID)),
                                            mapID = mapID,
                                            zone  = z.name,
                                            fx = fp[1], fy = fp[2],
                                            qx = bestQX, qy = bestQY,
                                            dx = bestDX, dy = bestDY,
                                            dist = dist,
                                        }
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    local zoneList = {}
    for _, z in pairs(zones) do
        z.avgDX   = z.sumDX / z.n
        z.avgDY   = z.sumDY / z.n
        z.avgDist = z.sumDist / z.n
        local vecLen = math.sqrt(z.avgDX * z.avgDX + z.avgDY * z.avgDY)
        z.coherence = (z.avgDist > 0.01) and (vecLen / z.avgDist) or 0
        z.consistent = (z.n >= 3 and z.avgDist >= 1.5 and z.coherence >= 0.70)
        zoneList[#zoneList + 1] = z
    end
    table.sort(zoneList, function(a, b) return a.avgDist > b.avgDist end)
    table.sort(outliers, function(a, b) return a.dist > b.dist end)

    return {
        matched  = totalMatched,
        zones    = zoneList,
        outliers = outliers,
    }
end

function C.ReportDrift()
    local res, err = C.AnalyzeDrift(2.0)
    if not res then
        FP:Print("Drift check unavailable: " .. tostring(err))
        return
    end
    if res.matched == 0 then
        FP:Print("No exact NPC spots matched QuestieDB yet — talk to a few vendors/quest givers or loot mobs, then run |cff33f29e/ezgg collect drift|r again.")
        return
    end

    FP:Print(string.format("Pin Drift vs QuestieDB (%d exact Forever spots across %d zones):", res.matched, #res.zones))
    for i = 1, math.min(#res.zones, 8) do
        local z = res.zones[i]
        local tag = z.consistent and " |cffff6b6b[CONSISTENT SHIFT!]|r"
            or (z.avgDist >= 2.0 and " |cffffd240[mixed shift]|r" or " |cff33f29e[aligned]|r")
        FP:Print(string.format("  %s (%d pts): avg |cffffffffdx=%+.2f, dy=%+.2f|r (mean err %.2f, max %.2f)%s",
            z.name, z.n, z.avgDX, z.avgDY, z.avgDist, z.maxDist, tag))
    end
    if #res.outliers > 0 then
        FP:Print("  Biggest individual shifts (Forever vs QuestieDB):")
        for i = 1, math.min(#res.outliers, 5) do
            local o = res.outliers[i]
            FP:Print(string.format("    %s (%s): you (%.1f, %.1f) vs QDB (%.1f, %.1f) -> %+.1f, %+.1f",
                o.name, o.zone, o.fx, o.fy, o.qx, o.qy, o.dx, o.dy))
        end
    end
end

function C.ReportPhantoms()
    local db = C.DB()
    local list = {}
    local Q = _G.LibQuestieDB and _G.LibQuestieDB.Quest
    for qid, ph in pairs(db.phantom or {}) do
        local qName = (Q and Q.name and select(2, pcall(Q.name, qid))) or ("Quest " .. tostring(qid))
        local npcName = (db.npcs[ph.npc] and db.npcs[ph.npc].n) or ("NPC " .. tostring(ph.npc or "?"))
        local zName = (ph.map and db.maps[ph.map] and db.maps[ph.map].name) or ""
        list[#list + 1] = { qid = qid, qName = qName, npcName = npcName, zName = zName, maxLvl = ph.maxLvl or 0, seen = ph.seen or 1 }
    end
    table.sort(list, function(a, b) return a.maxLvl > b.maxLvl end)
    if #list == 0 then
        FP:Print("No unavailable/phantom QuestieDB quests recorded yet — talk to NPCs showing fake '!' markers and EZGG will automatically log them.")
        return
    end
    FP:Print(string.format("Unavailable / Gated QuestieDB Quests Logged (%d):", #list))
    for i = 1, math.min(#list, 12) do
        local p = list[i]
        local z = p.zName ~= "" and (" · " .. p.zName) or ""
        FP:Print(string.format("  |cffffd240[%d]|r %s — |cff9aa4b4%s%s (not offered at Lv %d)|r",
            p.qid, p.qName, p.npcName, z, p.maxLvl))
    end
end

---------------------------------------------------------------------------
-- Human-readable preview & clean JSON export (100% local & anonymous)
---------------------------------------------------------------------------
local function mapName(db, mapID)
    if not mapID then return "Unknown Zone" end
    local m = db.maps and db.maps[mapID]
    return (m and m.name) or ("Map " .. tostring(mapID))
end

local function countMapKeys(tbl)
    local n = 0
    if type(tbl) == "table" then
        for _ in pairs(tbl) do n = n + 1 end
    end
    return n
end

function C.FormatReadable(maxPerSection)
    local db = C.DB()
    local s = C.Stats()
    local cap = maxPerSection or 40
    local out = {}
    local function add(line) out[#out + 1] = line end

    local ver = (db.meta and db.meta.build) or "Forever"
    local loc = (db.meta and db.meta.locale) or ""
    add("EZGG FOREVER WORLD DATA  (100% LOCAL & ANONYMOUS)")
    add("================================================================")
    add("Privacy: ZERO personal info — no character/realm/account/chat/bag data.")
    add("Storage: Saved only on YOUR PC (EZGGCollectedDB). Never sent automatically.")
    add(string.format("Client:  %s%s   |   Status: %s",
        ver, loc ~= "" and (" (" .. loc .. ")") or "",
        C.IsEnabled() and "ON (collecting locally)" or "OFF (paused)"))
    add(string.format("Totals:  %d NPCs (%d exact, %d near, %d loot) | %d objects | %d quests | %d vendors | %d drops | %d pins",
        s.npcs, s.exactSpawns, s.nearSpawns, s.corpseSpawns, s.objects, s.quests, s.vendors, s.drops, s.pins))
    add(string.format("Loot:    %d solo kills for drop chances (%d empty) | %d disenchants",
        s.soloKills, s.emptyKills, s.disenchants))

    -- Zones summary
    local zones = {}
    for mapID, cnt in pairs(s.byMap) do
        zones[#zones + 1] = { name = mapName(db, mapID), cnt = cnt }
    end
    table.sort(zones, function(a, b)
        if a.cnt ~= b.cnt then return a.cnt > b.cnt end
        return a.name < b.name
    end)
    if #zones > 0 then
        add("")
        add(string.format("-- ZONES RECORDED (%d) --", #zones))
        local parts = {}
        for i = 1, math.min(#zones, 20) do
            parts[#parts + 1] = string.format("%s (%d)", zones[i].name, zones[i].cnt)
        end
        add("  " .. table.concat(parts, ", "))
        if #zones > 20 then
            add(string.format("  ... and %d more zones", #zones - 20))
        end
    end

    -- Manual pins
    local pins = db.pins or {}
    if #pins > 0 then
        add("")
        add(string.format("-- MANUAL STAMPED PINS (%d) --", #pins))
        for i = 1, math.min(#pins, cap) do
            local p = pins[i]
            local who = p.name and string.format(" · %s (NPC %s)", p.name, tostring(p.npc or "?")) or ""
            local note = p.note and (" — \"" .. p.note .. "\"") or ""
            add(string.format("  [%s %.1f, %.1f]%s%s",
                mapName(db, p.map), p.x or 0, p.y or 0, who, note))
        end
        if #pins > cap then
            add(string.format("  ... and %d more pins (use Copy JSON Export for full data)", #pins - cap))
        end
    end

    -- Quests
    local qList = {}
    for qid, q in pairs(db.quests or {}) do
        qList[#qList + 1] = { id = qid, q = q }
    end
    table.sort(qList, function(a, b) return a.id < b.id end)
    if #qList > 0 then
        add("")
        add(string.format("-- QUESTS (%d) --", #qList))
        for i = 1, math.min(#qList, cap) do
            local id, q = qList[i].id, qList[i].q
            local bits = {}
            if q.s then
                local nm = (q.s.kind == "npc" and db.npcs[q.s.id] and db.npcs[q.s.id].n) or (tostring(q.s.kind or "?") .. " " .. tostring(q.s.id))
                local pt = q.s.map and string.format(" @ %s (%.1f, %.1f)", mapName(db, q.s.map), q.s.x or 0, q.s.y or 0) or ""
                bits[#bits + 1] = "Start: " .. nm .. pt
            end
            if q.e then
                local nm = (q.e.kind == "npc" and db.npcs[q.e.id] and db.npcs[q.e.id].n) or (tostring(q.e.kind or "?") .. " " .. tostring(q.e.id))
                local pt = q.e.map and string.format(" @ %s (%.1f, %.1f)", mapName(db, q.e.map), q.e.x or 0, q.e.y or 0) or ""
                bits[#bits + 1] = "End: " .. nm .. pt
            end
            add(string.format("  [%d] %s%s", id, q.t or "(untitled)", #bits > 0 and (" — " .. table.concat(bits, " | ")) or ""))
        end
        if #qList > cap then
            add(string.format("  ... and %d more quests (use Copy JSON Export for full data)", #qList - cap))
        end
    end

    -- NPCs (prioritize exact-coord / vendor / quest-giver NPCs)
    local nList = {}
    for npcID, rec in pairs(db.npcs or {}) do
        local bestMap, bestX, bestY, bestAcc = nil, nil, nil, 99
        local spawnCount = 0
        if rec.s then
            for mID, pts in pairs(rec.s) do
                for _, pt in ipairs(pts) do
                    spawnCount = spawnCount + 1
                    local acc = pt[3] or 2
                    if acc < bestAcc then
                        bestAcc, bestMap, bestX, bestY = acc, mID, pt[1], pt[2]
                    end
                end
            end
        end
        nList[#nList + 1] = {
            id = npcID, rec = rec, acc = bestAcc,
            map = bestMap, x = bestX, y = bestY, spawns = spawnCount,
            score = (bestAcc == 1 and 100 or 0) + (rec.v and 30 or 0) + (rec.q and 20 or 0) + (rec.tr and 15 or 0) + (rec.drops and 10 or 0),
        }
    end
    table.sort(nList, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.id < b.id
    end)
    if #nList > 0 then
        add("")
        add(string.format("-- NPCS & VENDORS (%d) --", #nList))
        for i = 1, math.min(#nList, cap) do
            local it = nList[i]
            local r = it.rec
            local tags = {}
            if r.l then
                tags[#tags + 1] = (r.lh and r.lh ~= r.l) and string.format("Lv %d-%d", r.l, r.lh) or string.format("Lv %d", r.l)
            end
            if r.v then tags[#tags + 1] = string.format("Vendor (%d items)", countMapKeys(r.sells)) end
            if r.q then tags[#tags + 1] = "Quest" end
            if r.tr then tags[#tags + 1] = "Trainer" end
            if r.fm then tags[#tags + 1] = "Flight" end
            local dropN = countMapKeys(r.drops)
            if dropN > 0 then tags[#tags + 1] = string.format("%d drops", dropN) end
            local locTxt = it.map and string.format(" — %s (%.1f, %.1f)%s",
                mapName(db, it.map), it.x or 0, it.y or 0,
                it.spawns > 1 and string.format(" +%d spots", it.spawns - 1) or "") or ""
            add(string.format("  [%d] %s%s%s",
                it.id, r.n or ("NPC " .. tostring(it.id)),
                #tags > 0 and (" (" .. table.concat(tags, ", ") .. ")") or "",
                locTxt))
        end
        if #nList > cap then
            add(string.format("  ... and %d more NPCs (use Copy JSON Export for full data)", #nList - cap))
        end
    end

    -- World objects & gather nodes
    local oList = {}
    for key, rec in pairs(db.objects or {}) do
        local firstMap, firstX, firstY, cnt = nil, nil, nil, 0
        if rec.s then
            for mID, pts in pairs(rec.s) do
                for _, pt in ipairs(pts) do
                    cnt = cnt + 1
                    if not firstMap then firstMap, firstX, firstY = mID, pt[1], pt[2] end
                end
            end
        end
        oList[#oList + 1] = { key = tostring(key), rec = rec, map = firstMap, x = firstX, y = firstY, cnt = cnt }
    end
    table.sort(oList, function(a, b)
        if a.cnt ~= b.cnt then return a.cnt > b.cnt end
        return a.key < b.key
    end)
    if #oList > 0 then
        add("")
        add(string.format("-- WORLD OBJECTS & NODES (%d) --", #oList))
        for i = 1, math.min(#oList, cap) do
            local it = oList[i]
            local r = it.rec
            local kind = r.k and (" (" .. r.k .. ")") or ""
            local locTxt = it.map and string.format(" — %s (%.1f, %.1f)%s",
                mapName(db, it.map), it.x or 0, it.y or 0,
                it.cnt > 1 and string.format(" +%d spots", it.cnt - 1) or "") or ""
            add(string.format("  [%s] %s%s%s", it.key, r.n or "Object", kind, locTxt))
        end
        if #oList > cap then
            add(string.format("  ... and %d more objects (use Copy JSON Export for full data)", #oList - cap))
        end
    end

    -- Gated / unavailable QuestieDB quests
    local phList = {}
    for qid, ph in pairs(db.phantom or {}) do
        phList[#phList + 1] = { id = qid, ph = ph }
    end
    table.sort(phList, function(a, b) return a.id < b.id end)
    if #phList > 0 then
        add("")
        add(string.format("-- UNAVAILABLE / GATED QUESTIEDB QUESTS (%d) --", #phList))
        for i = 1, math.min(#phList, cap) do
            local id, ph = phList[i].id, phList[i].ph
            local npcName = (ph.npc and db.npcs[ph.npc] and db.npcs[ph.npc].n) or ("NPC " .. tostring(ph.npc or "?"))
            add(string.format("  [%d] not offered by %s in %s (at Lv %d)",
                id, npcName, mapName(db, ph.map), ph.maxLvl or 0))
        end
    end

    if s.npcs == 0 and s.objects == 0 and s.quests == 0 and s.pins == 0 then
        add("")
        add("No world data recorded yet! Talk to an NPC, loot a mob, gather a node, or click 'Stamp My Spot'.")
    end

    return table.concat(out, "\n")
end

local function jsonEscape(str)
    return '"' .. str:gsub('[%z\1-\31\\"]', function(ch)
        if ch == '\\' then return '\\\\'
        elseif ch == '"' then return '\\"'
        elseif ch == '\n' then return '\\n'
        elseif ch == '\r' then return '\\r'
        elseif ch == '\t' then return '\\t'
        else return string.format("\\u%04x", string.byte(ch))
        end
    end) .. '"'
end

local function isJsonArray(t)
    local n = #t
    if n == 0 then return false end
    local count = 0
    for k in pairs(t) do
        if type(k) ~= "number" or k < 1 or k > n or math.floor(k) ~= k then
            return false
        end
        count = count + 1
    end
    return count == n
end

local function encodeJson(v, depth)
    depth = depth or 0
    if depth > 12 then return "null" end
    local tv = type(v)
    if v == nil then
        return "null"
    elseif tv == "boolean" then
        return v and "true" or "false"
    elseif tv == "number" then
        if v ~= v or v == math.huge or v == -math.huge then return "null" end
        return tostring(v)
    elseif tv == "string" then
        return jsonEscape(v)
    elseif tv == "table" then
        if isJsonArray(v) then
            local parts = {}
            for i = 1, #v do
                parts[i] = encodeJson(v[i], depth + 1)
            end
            return "[" .. table.concat(parts, ",") .. "]"
        else
            local keys = {}
            for k in pairs(v) do
                if type(k) == "string" or type(k) == "number" then
                    keys[#keys + 1] = k
                end
            end
            table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
            local parts = {}
            for i = 1, #keys do
                local k = keys[i]
                parts[#parts + 1] = jsonEscape(tostring(k)) .. ":" .. encodeJson(v[k], depth + 1)
            end
            return "{" .. table.concat(parts, ",") .. "}"
        end
    end
    return "null"
end

-- Strictly whitelisted anonymous world-data JSON payload (never includes personal/char data)
function C.FormatExport()
    local db = C.DB()
    local payload = {
        format    = "ezgg-forever-world-v1",
        schema    = db.schema or SCHEMA_VERSION,
        meta      = db.meta or {},
        maps      = db.maps or {},
        instances = db.instances or {},
        npcs      = db.npcs or {},
        objects   = db.objects or {},
        quests    = db.quests or {},
        phantom   = db.phantom or {},
        disenchants = db.disenchants or {},
        pins      = db.pins or {},
    }
    return encodeJson(payload, 0)
end

---------------------------------------------------------------------------
-- Slash command: /ezgg collect [on|off|stats|view|export|drift|phantom|pin <note>|clear confirm]
---------------------------------------------------------------------------
function C.Command(rest)
    rest = (rest or ""):match("^%s*(.-)%s*$")
    local sub, arg = rest:match("^(%S+)%s*(.-)$")
    sub = sub and sub:lower() or ""

    if sub == "" or sub == "stats" or sub == "status" then
        C.PrintStats()
    elseif sub == "view" or sub == "show" or sub == "preview" then
        if FP.UI and FP.UI.ShowCollectorViewer then
            FP.UI.ShowCollectorViewer("readable")
        else
            C.PrintStats()
        end
    elseif sub == "export" or sub == "json" then
        if FP.UI and FP.UI.ShowCollectorViewer then
            FP.UI.ShowCollectorViewer("export")
        else
            C.PrintStats()
        end
    elseif sub == "on" or sub == "enable" then
        C.SetEnabled(true)
        FP:Print("Forever Data Collector |cff33f29eON|r — locally recording anonymous game-world coords only (zero personal/character info; stays on your PC).")
        if FP.UI and FP.UI.Update then FP.UI.Update() end
    elseif sub == "off" or sub == "disable" then
        C.SetEnabled(false)
        FP:Print("Forever Data Collector |cff8a909eOFF|r (your local data in EZGGCollectedDB is kept; use |cff33f29e/ezgg collect clear confirm|r to wipe it).")
        if FP.UI and FP.UI.Update then FP.UI.Update() end
    elseif sub == "drift" or sub == "diff" or sub == "compare" then
        C.ReportDrift()
    elseif sub == "phantom" or sub == "phantoms" or sub == "ghost" or sub == "ghosts" or sub == "gated" then
        C.ReportPhantoms()
    elseif sub == "pin" or sub == "stamp" or sub == "mark" then
        C.Stamp(arg)
    elseif sub == "clear" or sub == "reset" then
        if arg:lower() == "confirm" then
            C.Reset()
            FP:Print("|cffffd240Cleared|r EZGGCollectedDB.")
            if FP.UI and FP.UI.Update then FP.UI.Update() end
        else
            FP:Print("Type |cff33f29e/ezgg collect clear confirm|r to wipe all collected world data.")
        end
    else
        FP:Print("Data Collector (100% local on your PC · zero personal/character info · never sent anywhere):")
        FP:Print("  |cff33f29e/ezgg collect|r — show collected NPC/object/quest/vendor/drop counts")
        FP:Print("  |cff33f29e/ezgg collect on|r / |cff33f29eoff|r — toggle passive collection")
        FP:Print("  |cff33f29e/ezgg collect view|r / |cff33f29eexport|r — inspect readable preview or copy JSON")
        FP:Print("  |cff33f29e/ezgg collect drift|r — compare your exact coords against QuestieDB per zone")
        FP:Print("  |cff33f29e/ezgg collect phantom|r — list QuestieDB '!' quests NPCs didn't actually offer")
        FP:Print("  |cff33f29e/ezgg collect pin [note]|r — stamp your exact spot (+ targeted NPC)")
        FP:Print("  |cff33f29e/ezgg collect clear confirm|r — wipe saved data")
    end
end

---------------------------------------------------------------------------
-- Events (all safe & passive)
---------------------------------------------------------------------------
FP:On("PLAYER_LOGIN", function()
    C.DB()
    local mapID = select(1, playerPosition())
    if mapID then recordMapMeta(mapID) end
end)

FP:On("ZONE_CHANGED_NEW_AREA", function()
    if not C.IsEnabled() then return end
    local mapID = select(1, playerPosition())
    if mapID then recordMapMeta(mapID) end
end)

FP:On("PLAYER_TARGET_CHANGED", function() recordUnit("target", false) end)
FP:On("UPDATE_MOUSEOVER_UNIT", function() recordUnit("mouseover", false) end)

FP:On("GOSSIP_SHOW",          recordGossipAvailability)
FP:On("QUEST_DETAIL",         function() recordQuestEndpoint("s") end)
FP:On("QUEST_PROGRESS",       function() recordUnit("npc", true, "q") end)
FP:On("QUEST_COMPLETE",       function() recordQuestEndpoint("e") end)
FP:On("QUEST_ACCEPTED",       recordQuestAccepted)
FP:On("MERCHANT_SHOW",        recordVendor)
-- Slots can still be loading when the window opens, and stock changes as you buy: look again.
FP:On("MERCHANT_UPDATE", function() if FP.Schedule then FP:Schedule("collector_vendor", 1, recordVendor) end end)
FP:On("TRAINER_SHOW",         recordTrainer)
FP:On("TAXIMAP_OPENED",       function() recordUnit("npc", true, "fm") end)
FP:On("BANKFRAME_OPENED",     function() recordUnit("npc", true) end)
FP:On("AUCTION_HOUSE_SHOW",   function() recordUnit("npc", true) end)

if not FP:On("LOOT_READY", recordLoot) then
    FP:On("LOOT_OPENED", recordLoot)
end

FP:On("UNIT_SPELLCAST_SENT",      onSpellSent, "player")
FP:On("UNIT_SPELLCAST_SUCCEEDED", onSpellSucceeded, "player")
FP:On("UNIT_SPELLCAST_INTERRUPTED", onSpellStopped, "player")
FP:On("UNIT_SPELLCAST_FAILED",    onSpellStopped, "player")
FP:On("LOOT_CLOSED",              onLootClosed)
FP:On("PARTY_KILL",               onPartyKill)
