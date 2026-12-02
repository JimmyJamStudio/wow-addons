-- Forever Planner Dump
-- Snapshots the current character into ForeverPlannerDumpDB (written to
-- WTF\Account\<acct>\SavedVariables\ForeverPlannerDump.lua on /reload or logout).
-- Forever (interface 16001) mixes classic and retail APIs, so every scanner
-- tries the modern API first and falls back to the classic one. A diagnostics
-- block records which APIs, events and bag IDs actually exist on the client.

local DB_VERSION = 2

local function pack(...)
    return { n = select("#", ...), ... }
end

local function safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d, e, f, g, h, i, j, k, l, m = pcall(fn, ...)
    if ok then return a, b, c, d, e, f, g, h, i, j, k, l, m end
    return nil
end

-- Copy plain data out of API tables (no functions/userdata, depth-limited)
local function copy(v, depth)
    local t = type(v)
    if t ~= "table" then
        if t == "function" or t == "userdata" or t == "thread" then return nil end
        return v
    end
    if (depth or 0) > 4 then return nil end
    local out = {}
    for k, val in pairs(v) do
        if type(k) == "string" or type(k) == "number" then out[k] = copy(val, (depth or 0) + 1) end
    end
    return out
end

local function itemIdFromLink(link)
    return link and tonumber(link:match("item:(%d+)")) or nil
end

local function realmName()
    local r = safe(GetNormalizedRealmName)
    if not r or r == "" then r = safe(GetRealmName) end
    return r or ""
end

local function charKey()
    local name = UnitName("player") or "Unknown"
    local realm = realmName()
    return realm ~= "" and (realm .. "-" .. name) or name
end

local function charDB()
    ForeverPlannerDumpDB = ForeverPlannerDumpDB or {}
    local db = ForeverPlannerDumpDB
    db.version = DB_VERSION
    db.chars = db.chars or {}
    local name = UnitName("player") or "Unknown"
    db.chars["-" .. name] = nil -- v1 wrote a blank-realm key
    local key = charKey()
    db.chars[key] = db.chars[key] or {}
    return db.chars[key]
end

------------------------------------------------------------------------
-- Container helpers
------------------------------------------------------------------------

local function numSlots(bag)
    if C_Container and C_Container.GetContainerNumSlots then
        return safe(C_Container.GetContainerNumSlots, bag) or 0
    end
    return safe(GetContainerNumSlots, bag) or 0
end

local function slotItem(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local info = safe(C_Container.GetContainerItemInfo, bag, slot)
        if info then
            return info.itemID or itemIdFromLink(info.hyperlink), info.stackCount or 1, info.hyperlink
        end
        return nil
    end
    local _, count, _, _, _, _, link = safe(GetContainerItemInfo, bag, slot)
    if link then return itemIdFromLink(link), count or 1, link end
    return nil
end

local function scanContainer(bag)
    local n = numSlots(bag)
    if n <= 0 then return nil end
    local items = {}
    for slot = 1, n do
        local id, count, link = slotItem(bag, slot)
        if id then
            items[#items + 1] = { slot = slot, id = id, count = count, link = link }
        end
    end
    return { numSlots = n, items = items }
end

------------------------------------------------------------------------
-- Scanners
------------------------------------------------------------------------

local Scan = {}

function Scan.meta()
    local c = charDB()
    local _, classFile = UnitClass("player")
    local _, raceFile = UnitRace("player")
    local version, build, _, interface = GetBuildInfo()
    c.meta = {
        name = UnitName("player"),
        realm = realmName(),
        class = (UnitClass("player")),
        classFile = classFile,
        race = (UnitRace("player")),
        raceFile = raceFile,
        faction = (UnitFactionGroup("player")),
        sex = UnitSex("player"),
        level = UnitLevel("player"),
        xp = UnitXP("player"),
        xpMax = UnitXPMax("player"),
        money = GetMoney(),
        zone = GetRealZoneText(),
        subzone = GetSubZoneText(),
        mapID = C_Map and safe(C_Map.GetBestMapForUnit, "player") or nil,
        gameVersion = version,
        build = build,
        interface = interface,
        scannedAt = time(),
    }
end

function Scan.skills()
    local c = charDB()
    if GetProfessions then
        local profs = {}
        local p = pack(safe(GetProfessions))
        for k = 1, p.n do
            if p[k] then
                local info = pack(safe(GetProfessionInfo, p[k]))
                profs[#profs + 1] = { index = p[k], name = info[1], rank = info[3], maxRank = info[4], skillLine = info[7], raw = info }
            end
        end
        c.professions = profs
    end
    -- Classic skill list (weapon skills etc.), if present
    local n = safe(GetNumSkillLines) or 0
    if n > 0 then
        local list = {}
        for i = 1, n do
            local r = pack(safe(GetSkillLineInfo, i))
            list[#list + 1] = { name = r[1], isHeader = r[2] and true or false, rank = r[4], maxRank = r[7], raw = r }
        end
        c.skills = list
    else
        c.skills = nil
    end
    c.skillsScannedAt = time()
end

function Scan.equipped()
    local c = charDB()
    local eq = {}
    for slot = 0, 19 do
        local link = GetInventoryItemLink("player", slot)
        if link then
            eq[#eq + 1] = { slot = slot, id = itemIdFromLink(link), count = GetInventoryItemCount("player", slot), link = link }
        end
    end
    c.equipped = eq
end

local function bagIndex(name) return Enum and Enum.BagIndex and Enum.BagIndex[name] end

function Scan.bags()
    local c = charDB()
    local bags = {}
    local maxBag = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
    for bag = 0, maxBag do
        local data = scanContainer(bag)
        if data then bags[#bags + 1] = { bag = bag, data = data } end
    end
    local key = bagIndex("Keyring") or KEYRING_CONTAINER or -2
    local keyData = scanContainer(key)
    if keyData then c.keyring = { bag = key, data = keyData } end
    c.bags = bags
    c.bagsScannedAt = time()
end

local function bankBagIDs()
    local ids, seen = {}, {}
    local keyring = bagIndex("Keyring") or KEYRING_CONTAINER
    local function add(id)
        if type(id) == "number" and id ~= keyring and not seen[id] then seen[id] = true; ids[#ids + 1] = id end
    end
    add(bagIndex("Bank")); add(BANK_CONTAINER)
    add(bagIndex("Reagentbank")); add(REAGENTBANK_CONTAINER)
    if Enum and Enum.BagIndex then
        for name, id in pairs(Enum.BagIndex) do
            if type(name) == "string" and name:find("Bank") and not name:find("Account") then add(id) end
        end
    end
    -- Classic bank bag slots follow the equipped bags
    local first = (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) + 1
    for b = first, first + (NUM_BANKBAGSLOTS or 7) - 1 do add(b) end
    if not seen[-1] and keyring ~= -1 then add(-1) end
    return ids
end

local bankOpen = false

local function bankLooksOpen()
    if bankOpen then return true end
    local banker = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.Banker
    if banker and C_PlayerInteractionManager and C_PlayerInteractionManager.IsInteractingWithNpcOfType then
        return safe(C_PlayerInteractionManager.IsInteractingWithNpcOfType, banker) and true or false
    end
    return false
end

function Scan.bank()
    if not bankLooksOpen() then return end
    local c = charDB()
    local bank, found = {}, {}
    for _, bag in ipairs(bankBagIDs()) do
        local data = scanContainer(bag)
        if data then
            bank[#bank + 1] = { bag = bag, data = data }
            found[#found + 1] = bag
        end
    end
    if #found == 0 then return end -- never overwrite a good snapshot with an empty one
    c.bank = bank
    c.bankBagIDsFound = found
    c.bankScannedAt = time()
end

function Scan.reputation()
    local c = charDB()
    local reps = {}
    if C_Reputation and C_Reputation.GetNumFactions then
        safe(C_Reputation.ExpandAllFactionHeaders)
        for i = (safe(C_Reputation.GetNumFactions) or 0), 1, -1 do
            local d = safe(C_Reputation.GetFactionDataByIndex, i)
            if d and d.isHeader and d.isCollapsed then safe(C_Reputation.ExpandFactionHeader, i) end
        end
        for i = 1, (safe(C_Reputation.GetNumFactions) or 0) do
            local d = safe(C_Reputation.GetFactionDataByIndex, i)
            if d then
                reps[#reps + 1] = {
                    name = d.name, factionID = d.factionID, standingId = d.reaction,
                    barMin = d.currentReactionThreshold, barMax = d.nextReactionThreshold,
                    barValue = d.currentStanding, isHeader = d.isHeader and true or false,
                    isChild = d.isChild and true or false,
                }
            end
        end
    elseif GetNumFactions then
        for i = (GetNumFactions() or 0), 1, -1 do
            local _, _, _, _, _, _, _, _, isHeader, isCollapsed = GetFactionInfo(i)
            if isHeader and isCollapsed then safe(ExpandFactionHeader, i) end
        end
        for i = 1, (safe(GetNumFactions) or 0) do
            local r = pack(GetFactionInfo(i))
            reps[#reps + 1] = {
                name = r[1], standingId = r[3], barMin = r[4], barMax = r[5], barValue = r[6],
                isHeader = r[9] and true or false, factionID = r[14],
            }
        end
    end
    c.reputation = reps
    c.reputationScannedAt = time()
end

local function spellName(id)
    if not id then return nil end
    if C_Spell and C_Spell.GetSpellName then return safe(C_Spell.GetSpellName, id) end
    return (safe(GetSpellInfo, id))
end

local function spellDesc(id)
    if not id then return nil end
    if C_Spell and C_Spell.GetSpellDescription then return safe(C_Spell.GetSpellDescription, id) end
    return safe(GetSpellDescription, id)
end

-- Walk a C_Traits config. allNodes=true records every node (with description)
-- so the planner learns the full tree; otherwise only picked nodes.
local function scanTraitConfig(configID, allNodes)
    local T = C_Traits
    local info = safe(T.GetConfigInfo, configID)
    if not info or not info.treeIDs then return nil end
    local trees = {}
    for _, treeID in ipairs(info.treeIDs) do
        local nodes = {}
        for _, nodeID in ipairs(safe(T.GetTreeNodes, treeID) or {}) do
            local node = safe(T.GetNodeInfo, configID, nodeID)
            if node and (allNodes or (node.currentRank or 0) > 0) then
                local entryID = node.activeEntry and node.activeEntry.entryID or (node.entryIDs and node.entryIDs[1])
                local entry = entryID and safe(T.GetEntryInfo, configID, entryID)
                local def = entry and entry.definitionID and safe(T.GetDefinitionInfo, entry.definitionID)
                local spellID = def and (def.spellID or def.overriddenSpellID)
                nodes[#nodes + 1] = {
                    nodeID = nodeID, rank = node.currentRank, maxRank = node.maxRanks,
                    posX = node.posX, posY = node.posY, spellID = spellID, name = spellName(spellID),
                    desc = allNodes and spellDesc(spellID) or nil,
                    isAvailable = node.isAvailable, meetsEdgeRequirements = node.meetsEdgeRequirements,
                    groupIDs = allNodes and copy(node.groupIDs) or nil,
                }
            end
        end
        trees[#trees + 1] = {
            treeID = treeID, nodes = nodes,
            currency = copy(safe(T.GetTreeCurrencyInfo, configID, treeID, false)),
        }
    end
    return { configID = configID, configType = info.type, configName = info.name, trees = trees }
end

function Scan.talents()
    local c = charDB()
    local out = {}
    if C_Traits and C_Traits.GetConfigInfo then
        -- Legacy Tree (system 45, per Questie): record every node
        local legacyID = safe(C_Traits.GetConfigIDBySystemID, 45)
        if legacyID then out.legacy = scanTraitConfig(legacyID, true) end
        -- Class talents
        local classID = C_ClassTalents and safe(C_ClassTalents.GetActiveConfigID)
        if classID and classID ~= legacyID then out.class = scanTraitConfig(classID, true) end
    end
    if C_SpecializationInfo and C_SpecializationInfo.GetSpecialization then
        local spec = safe(C_SpecializationInfo.GetSpecialization)
        out.specIndex = spec
        if spec then out.specInfo = pack(safe(C_SpecializationInfo.GetSpecializationInfo, spec)) end
    end
    if GetNumTalentTabs then
        local tabs = {}
        for t = 1, (safe(GetNumTalentTabs) or 0) do
            local r = pack(safe(GetTalentTabInfo, t))
            local talents = {}
            for i = 1, (safe(GetNumTalents, t) or 0) do
                local name, _, tier, column, rank, maxRank = safe(GetTalentInfo, t, i)
                if name and rank and rank > 0 then
                    talents[#talents + 1] = { name = name, tier = tier, column = column, rank = rank, maxRank = maxRank }
                end
            end
            tabs[#tabs + 1] = { raw = r, talents = talents }
        end
        out.tabs = tabs
    end
    if GetSpecialization then
        local spec = safe(GetSpecialization)
        out.specIndex = spec
        if spec then out.specInfo = pack(safe(GetSpecializationInfo, spec)) end
    end
    c.talents = next(out) and out or nil
end

function Scan.pet()
    local c = charDB()
    local P, S = C_PetInfo, C_StableInfo
    local pet = c.pet or {}
    if UnitExists("pet") then
        local _, isHunterPet = safe(HasPetUI)
        pet.name = UnitName("pet")
        pet.family = (UnitCreatureFamily("pet"))
        pet.level = UnitLevel("pet")
        pet.isHunterPet = isHunterPet and true or false
        -- Happiness: try every known shape; diagnostics show which one answers
        pet.happiness = {
            legacy = GetPetHappiness and pack(safe(GetPetHappiness)) or nil,
            petInfo = P and P.GetPetHappiness and copy(pack(safe(P.GetPetHappiness))) or nil,
            powerType = Enum and Enum.PowerType and Enum.PowerType.Happiness or nil,
            power = safe(UnitPower, "pet", Enum and Enum.PowerType and Enum.PowerType.Happiness or 4),
            powerMax = safe(UnitPowerMax, "pet", Enum and Enum.PowerType and Enum.PowerType.Happiness or 4),
        }
        pet.foodTypes = P and P.GetPetFoodTypes and copy(safe(P.GetPetFoodTypes))
            or (GetPetFoodTypes and copy(pack(safe(GetPetFoodTypes)))) or nil
    end
    -- The stable knows the current pet even while it is dismissed (slot 1 on Forever, per Questie)
    if S and S.GetStablePetInfo then
        local info = safe(S.GetStablePetInfo, 1)
        if info then
            pet.stable = copy(info)
            pet.stableFoodTypes = copy(safe(S.GetStablePetFoodTypes, 1))
        end
    end
    if next(pet) then
        pet.scannedAt = time()
        c.pet = pet
    end
end

-- Modern profession window (C_TradeSkillUI). Captures learned AND unlearned
-- recipes the client knows about, with difficulty and reagent schematics.
local function scanModernTradeskill(c)
    local T = C_TradeSkillUI
    if not (T and T.GetAllRecipeIDs and T.GetRecipeInfo) then return false end
    local base = copy(safe(T.GetBaseProfessionInfo)) or {}
    local child = copy(safe(T.GetChildProfessionInfo)) or {}
    local profName = base.professionName or child.professionName or child.parentProfessionName
    if not profName or profName == "" then
        profName = (safe(GetTradeSkillLine))
    end
    local ids = safe(T.GetAllRecipeIDs)
    if not profName or not ids or #ids == 0 then return false end
    local recipes = {}
    for _, id in ipairs(ids) do
        local info = safe(T.GetRecipeInfo, id)
        if info then
            local s = safe(T.GetRecipeSchematic, id, false)
            local reagents = {}
            if s and s.reagentSlotSchematics then
                for _, slot in ipairs(s.reagentSlotSchematics) do
                    local r = slot.reagents and slot.reagents[1]
                    if r and r.itemID then
                        reagents[#reagents + 1] = {
                            id = r.itemID, need = slot.quantityRequired,
                            have = C_Item and safe(C_Item.GetItemCount, r.itemID, false) or safe(GetItemCount, r.itemID),
                            reagentType = slot.reagentType, required = slot.required,
                        }
                    end
                end
            end
            recipes[#recipes + 1] = {
                recipeID = id, name = info.name, learned = info.learned,
                craftable = info.craftable, disabled = info.disabled,
                numAvailable = info.numAvailable, relativeDifficulty = info.relativeDifficulty,
                numSkillUps = info.numSkillUps, categoryID = info.categoryID,
                hyperlink = info.hyperlink, alternateVerb = info.alternateVerb,
                outputItemID = s and s.outputItemID, quantityMin = s and s.quantityMin, quantityMax = s and s.quantityMax,
                itemLink = safe(T.GetRecipeItemLink, id),
                -- Retail exposes where an unlearned recipe comes from ("Vendor: X", "Drop: Y", reputation)
                sourceText = (not info.learned) and safe(T.GetRecipeSourceText, id) or nil,
                reagents = reagents,
            }
        end
    end
    c.tradeskills = c.tradeskills or {}
    c.tradeskills[profName] = {
        source = "C_TradeSkillUI",
        rank = base.skillLevel or child.skillLevel, maxRank = base.maxSkillLevel or child.maxSkillLevel,
        baseInfo = base, childInfo = child,
        recipes = recipes, scannedAt = time(),
    }
    return true
end

local function scanClassicTradeskill(c)
    if not GetNumTradeSkills then return false end
    local line = pack(safe(GetTradeSkillLine))
    local profName = line[1]
    if not profName or profName == "UNKNOWN" then return false end
    safe(ExpandTradeSkillSubClass, 0)
    local recipes = {}
    for i = 1, (safe(GetNumTradeSkills) or 0) do
        local r = pack(safe(GetTradeSkillInfo, i))
        if r[1] and r[2] ~= "header" and r[2] ~= "subheader" then
            local reagents = {}
            for k = 1, (safe(GetTradeSkillNumReagents, i) or 0) do
                local rname, _, need, have = safe(GetTradeSkillReagentInfo, i, k)
                local rlink = safe(GetTradeSkillReagentItemLink, i, k)
                reagents[#reagents + 1] = { name = rname, need = need, have = have, id = itemIdFromLink(rlink), link = rlink }
            end
            local itemLink = safe(GetTradeSkillItemLink, i)
            recipes[#recipes + 1] = {
                name = r[1], difficulty = r[2], numAvailable = r[3], learned = true,
                itemLink = itemLink, outputItemID = itemIdFromLink(itemLink),
                recipeLink = safe(GetTradeSkillRecipeLink, i),
                reagents = reagents, raw = r,
            }
        end
    end
    if #recipes == 0 then return false end
    c.tradeskills = c.tradeskills or {}
    c.tradeskills[profName] = { source = "classic", rank = line[2], maxRank = line[3], recipes = recipes, scannedAt = time() }
    return true
end

function Scan.tradeskill()
    local c = charDB()
    local ok = scanModernTradeskill(c) or scanClassicTradeskill(c)
    c.lastTradeskillScan = { ok = ok and true or false, at = time() }
end

-- Classic craft window (Enchanting / Beast Training)
function Scan.craft()
    if not GetNumCrafts then return end
    local c = charDB()
    local line = pack(safe(GetCraftDisplaySkillLine))
    local profName = line[1] or safe(GetCraftName)
    if not profName then return end
    local recipes = {}
    for i = 1, (safe(GetNumCrafts) or 0) do
        local r = pack(safe(GetCraftInfo, i))
        if r[1] and r[3] ~= "header" then
            local reagents = {}
            for k = 1, (safe(GetCraftNumReagents, i) or 0) do
                local rname, _, need, have = safe(GetCraftReagentInfo, i, k)
                local rlink = safe(GetCraftReagentItemLink, i, k)
                reagents[#reagents + 1] = { name = rname, need = need, have = have, id = itemIdFromLink(rlink), link = rlink }
            end
            local itemLink = safe(GetCraftItemLink, i)
            recipes[#recipes + 1] = { name = r[1], subName = r[2], difficulty = r[3], numAvailable = r[4], itemLink = itemLink, reagents = reagents, raw = r }
        end
    end
    c.crafts = c.crafts or {}
    c.crafts[profName] = { rank = line[2], maxRank = line[3], recipes = recipes, scannedAt = time() }
end

------------------------------------------------------------------------
-- Diagnostics: what does Forever actually expose?
------------------------------------------------------------------------

local PROBE = {
    "GetProfessions", "GetProfessionInfo", "GetNumSkillLines", "GetSkillLineInfo",
    "GetNumTradeSkills", "GetTradeSkillInfo", "GetTradeSkillLine", "GetNumCrafts",
    "GetNumFactions", "GetFactionInfo", "GetNumTalentTabs", "GetTalentInfo",
    "GetSpecialization", "GetPetHappiness", "GetPetFoodTypes", "GetNormalizedRealmName",
    "C_TradeSkillUI.GetAllRecipeIDs", "C_TradeSkillUI.GetRecipeInfo", "C_TradeSkillUI.GetRecipeSchematic",
    "C_TradeSkillUI.GetBaseProfessionInfo", "C_TradeSkillUI.GetChildProfessionInfo", "C_TradeSkillUI.OpenTradeSkill",
    "C_TradeSkillUI.CraftRecipe", "C_TradeSkillUI.OpenRecipe", "DoTradeSkill",
    "C_Reputation.GetNumFactions", "C_Reputation.GetFactionDataByIndex", "C_Reputation.ExpandAllFactionHeaders",
    "C_ClassTalents.GetActiveConfigID", "C_Traits.GetConfigInfo", "C_SpecializationInfo.GetTalentInfo",
    "C_Bank.FetchPurchasedBankTabData", "C_Container.GetContainerNumSlots", "C_Item.GetItemCount",
}

local registered, failed = {}, {}

function Scan.diagnostics()
    local d = {}
    local apis = {}
    for _, path in ipairs(PROBE) do
        local v = _G
        for part in path:gmatch("[^%.]+") do v = type(v) == "table" and v[part] or nil end
        apis[path] = type(v) == "function"
    end
    d.apis = apis
    d.bagIndex = Enum and Enum.BagIndex and copy(Enum.BagIndex) or nil
    d.constants = {
        BANK_CONTAINER = BANK_CONTAINER, KEYRING_CONTAINER = KEYRING_CONTAINER,
        REAGENTBANK_CONTAINER = REAGENTBANK_CONTAINER, NUM_BAG_SLOTS = NUM_BAG_SLOTS,
        NUM_TOTAL_EQUIPPED_BAG_SLOTS = NUM_TOTAL_EQUIPPED_BAG_SLOTS, NUM_BANKBAGSLOTS = NUM_BANKBAGSLOTS,
    }
    d.bankerInteraction = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.Banker or nil
    -- List what pet/talent namespaces offer, and any global mentioning happiness
    local function fnNames(ns)
        if type(ns) ~= "table" then return nil end
        local names = {}
        for k, v in pairs(ns) do if type(v) == "function" then names[#names + 1] = k end end
        table.sort(names)
        return names
    end
    d.namespaces = {
        C_PetInfo = fnNames(C_PetInfo), C_StableInfo = fnNames(C_StableInfo),
        C_Traits = fnNames(C_Traits), C_ClassTalents = fnNames(C_ClassTalents),
        C_SpecializationInfo = fnNames(C_SpecializationInfo),
    }
    local happy = {}
    for k in pairs(_G) do
        if type(k) == "string" and k:lower():find("happi") then happy[#happy + 1] = k end
    end
    table.sort(happy)
    d.happinessGlobals = happy
    d.powerTypes = Enum and Enum.PowerType and copy(Enum.PowerType) or nil
    d.eventsRegistered = registered
    d.eventsFailed = failed
    d.at = time()
    ForeverPlannerDumpDB = ForeverPlannerDumpDB or {}
    ForeverPlannerDumpDB.diagnostics = d
end

function Scan.all()
    for _, name in ipairs({ "meta", "skills", "equipped", "bags", "reputation", "talents", "pet", "bank", "diagnostics" }) do
        pcall(Scan[name])
    end
end

------------------------------------------------------------------------
-- Events (debounced so bursts of BAG_UPDATE etc. scan once)
------------------------------------------------------------------------

local pending = {}
local function schedule(name, delay)
    if pending[name] then return end
    pending[name] = true
    C_Timer.After(delay or 0.5, function()
        pending[name] = nil
        local ok, err = pcall(Scan[name])
        if not ok then
            local c = charDB()
            c.errors = c.errors or {}
            c.errors[#c.errors + 1] = { scan = name, err = tostring(err), at = time() }
            while #c.errors > 20 do table.remove(c.errors, 1) end
        end
    end)
end

local function isBanker(kind)
    local banker = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.Banker
    return banker and kind == banker
end

local handlers = {
    PLAYER_LOGIN = function()
        for _, s in ipairs({ "meta", "skills", "equipped", "bags", "reputation", "talents", "pet", "diagnostics" }) do schedule(s, 2) end
    end,
    PLAYER_ENTERING_WORLD = function() schedule("meta") end,
    ZONE_CHANGED_NEW_AREA = function() schedule("meta") end,
    PLAYER_LEVEL_UP = function() schedule("meta"); schedule("talents") end,
    PLAYER_MONEY = function() schedule("meta") end,
    SKILL_LINES_CHANGED = function() schedule("skills") end,
    PLAYER_EQUIPMENT_CHANGED = function() schedule("equipped") end,
    BAG_UPDATE_DELAYED = function() schedule("bags"); schedule("bank") end,
    BANKFRAME_OPENED = function() bankOpen = true; schedule("bank") end,
    BANKFRAME_CLOSED = function() bankOpen = false end,
    PLAYER_INTERACTION_MANAGER_FRAME_SHOW = function(kind) if isBanker(kind) then bankOpen = true; schedule("bank") end end,
    PLAYER_INTERACTION_MANAGER_FRAME_HIDE = function(kind) if isBanker(kind) then bankOpen = false end end,
    PLAYERBANKSLOTS_CHANGED = function() schedule("bank") end,
    PLAYERBANKBAGSLOTS_CHANGED = function() schedule("bank") end,
    BANK_TABS_CHANGED = function() schedule("bank") end,
    UPDATE_FACTION = function() schedule("reputation") end,
    CHARACTER_POINTS_CHANGED = function() schedule("talents") end,
    PLAYER_TALENT_UPDATE = function() schedule("talents") end,
    UNIT_PET = function(unit) if unit == "player" then schedule("pet") end end,
    UNIT_HAPPINESS = function(unit) if unit == "pet" then schedule("pet") end end,
    UNIT_POWER_UPDATE = function(unit) if unit == "pet" then schedule("pet", 2) end end,
    PET_UI_UPDATE = function() schedule("pet") end,
    PET_STABLE_UPDATE = function() schedule("pet") end,
    TRAIT_CONFIG_UPDATED = function() schedule("talents") end,
    TRADE_SKILL_SHOW = function() schedule("tradeskill", 1) end,
    TRADE_SKILL_UPDATE = function() schedule("tradeskill", 1) end,
    TRADE_SKILL_LIST_UPDATE = function() schedule("tradeskill", 1) end,
    TRADE_SKILL_DATA_SOURCE_CHANGED = function() schedule("tradeskill", 1) end,
    CRAFT_SHOW = function() schedule("craft") end,
    CRAFT_UPDATE = function() schedule("craft") end,
}

local frame = CreateFrame("Frame")
for event in pairs(handlers) do
    if pcall(frame.RegisterEvent, frame, event) then registered[#registered + 1] = event
    else failed[#failed + 1] = event end
end
frame:SetScript("OnEvent", function(_, event, ...) handlers[event](...) end)

------------------------------------------------------------------------
-- /fpd : rescan and print what has been captured
------------------------------------------------------------------------

local function ago(ts)
    if not ts then return "|cffff6060never|r" end
    local s = time() - ts
    if s < 120 then return s .. "s ago" end
    if s < 7200 then return math.floor(s / 60) .. "m ago" end
    return math.floor(s / 3600) .. "h ago"
end

SLASH_FOREVERPLANNERDUMP1 = "/fpd"
SlashCmdList.FOREVERPLANNERDUMP = function(msg)
    if msg == "reset" then
        ForeverPlannerDumpDB = nil
        print("|cff66ccffForever Planner Dump|r: data cleared.")
        return
    end
    Scan.all()
    pcall(Scan.tradeskill) -- in case a profession window is open right now
    local c = charDB()
    local function count(sections)
        local n = 0
        for _, b in ipairs(sections or {}) do if b.data then n = n + #b.data.items end end
        return n
    end
    local reps = 0
    for _, r in ipairs(c.reputation or {}) do if not r.isHeader then reps = reps + 1 end end
    print("|cff66ccffForever Planner Dump|r — " .. charKey())
    print(("  Bags: %d stacks  |  Bank: %d stacks (%s)  |  Factions: %d"):format(count(c.bags), count(c.bank), ago(c.bankScannedAt), reps))
    for _, p in ipairs(c.professions or {}) do
        print(("  %s %d/%d"):format(p.name or "?", p.rank or 0, p.maxRank or 0))
    end
    local captured = {}
    for name, t in pairs(c.tradeskills or {}) do
        local learned = 0
        for _, r in ipairs(t.recipes) do if r.learned then learned = learned + 1 end end
        captured[#captured + 1] = ("%s (%d known / %d listed)"):format(name, learned, #t.recipes)
    end
    for name, t in pairs(c.crafts or {}) do captured[#captured + 1] = ("%s (%d recipes)"):format(name, #t.recipes) end
    print("  Recipes captured: " .. (#captured > 0 and table.concat(captured, ", ") or "|cffff6060none — open each profession window once|r"))
    if not c.bankScannedAt then print("  |cffffcc00Bank not captured yet: talk to a banker, then type /fpd while the bank is open.|r") end
    if c.errors and #c.errors > 0 then print(("  |cffff6060%d scan errors logged (see SavedVariables).|r"):format(#c.errors)) end
    print("  Type |cffffffff/reload|r to write the file to disk.")
end

-- For DevWindow.lua
local _, ns = ...
ns.Scan, ns.charDB = Scan, charDB
