-- Forever Planner: crafting planner logic (skill-ups, craftable now, learn next)
-- Recipe data and colour thresholds come from LibProfessionDB. On 2026-12-01
-- its thresholds matched the game's own colours for 754 of 755 recipes.
local _, FP = ...
local C = {}
FP.Crafting = C

local LEGACY_SYSTEM = 45
local WORKING_OVERTIME = 1225451
local SOON = 15                 -- "learn next" also shows recipes this many points ahead
local GATHERING = { [182] = true, [393] = true, [356] = true }   -- Herbalism, Skinning, Fishing

C.COLORS = {
    red = "|cffff2020", orange = "|cffff8040", yellow = "|cffffff00",
    green = "|cff40c040", gray = "|cff808080",
}
local COLOR_RANK = { orange = 1, yellow = 2, green = 3, gray = 4, red = 5 }

local libDB
function C.Lib()
    if not libDB then
        libDB = LibStub and LibStub("LibProfessionDB-1.0", true)   -- retried until it's there
    end
    return libDB
end

-- Why the recipe database isn't available, in words for the player.
function C.LibProblem()
    local A = C_AddOns or {}
    local getInfo = A.GetAddOnInfo or GetAddOnInfo
    local isLoaded = A.IsAddOnLoaded or IsAddOnLoaded
    local ok, name, _, _, loadable, reason = pcall(getInfo, "ProfessionDB")
    if not ok or not name then
        return "ProfessionDB isn't installed. Install \"Lib: ProfessionDB\" to use the planner."
    end
    if isLoaded and isLoaded("ProfessionDB") then
        return "ProfessionDB is loaded, but its LibProfessionDB-1.0 library didn't register."
    end
    if reason == "DEP_MISSING" or reason == "MISSING" then
        local missing = {}
        for _, dep in ipairs({ "Ace3", "VersionCheck-1.0" }) do
            local dok, dname = pcall(getInfo, dep)
            if not dok or not dname then missing[#missing + 1] = dep end
        end
        return "ProfessionDB is installed but didn't load because a library it needs is missing" ..
            (#missing > 0 and (": " .. table.concat(missing, ", ")) or "") .. ". Install Ace3, then restart the game."
    end
    if reason == "DISABLED" then
        return "ProfessionDB is disabled. Enable it in the AddOns list and restart the game."
    end
    return "ProfessionDB didn't load (" .. tostring(reason or "unknown reason") .. "). Check the AddOns list."
end

---------------------------------------------------------------------------
-- Professions the player has
---------------------------------------------------------------------------
function C.Professions()
    local out = {}
    if not (GetProfessions and GetProfessionInfo) then return out end
    local idx = { GetProfessions() }
    local lib = C.Lib()
    for i = 1, 6 do
        if idx[i] then
            local name, icon, skill, maxSkill, _, _, skillLine, modifier = GetProfessionInfo(idx[i])
            if skillLine and not GATHERING[skillLine] and (not lib or lib:HasProfession(skillLine)) then
                out[#out + 1] = { id = skillLine, name = name, icon = icon,
                                  skill = (skill or 0) + (modifier or 0), maxSkill = maxSkill or 0 }
            end
        end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

---------------------------------------------------------------------------
-- Which recipes the player knows. The profession window is the reliable
-- source, so every time one opens we save its learned list. IsPlayerSpell is
-- a fallback for recipes learned since.
---------------------------------------------------------------------------
function C.HasScan(profID)
    return FP.db.learned and FP.db.learned[profID] ~= nil
end

function C.IsLearned(profID, recipeID)
    local cache = FP.db.learned and FP.db.learned[profID]
    if cache and cache[recipeID] then return true end
    if IsPlayerSpell then
        local ok, yes = pcall(IsPlayerSpell, recipeID)
        if ok and yes then return true end
    end
    return false
end

-- Skill points per craft; Forever gives some recipes more than one.
local function skillUps(profID, recipeID)
    local cache = FP.db.learned and FP.db.learned[profID]
    local n = cache and cache[recipeID]
    return type(n) == "number" and n > 0 and n or 1
end

local function scanOpenProfession()
    local T = C_TradeSkillUI
    if not (T and T.GetBaseProfessionInfo and T.GetAllRecipeIDs and T.GetRecipeInfo) then return end
    if T.IsTradeSkillLinked and T.IsTradeSkillLinked() then return end
    if T.IsTradeSkillGuild and T.IsTradeSkillGuild() then return end
    local base = T.GetBaseProfessionInfo()
    local profID = base and base.professionID
    if not profID or profID == 0 then return end
    local set, any = {}, false
    for _, id in ipairs(T.GetAllRecipeIDs() or {}) do
        local info = T.GetRecipeInfo(id)
        if info and info.learned then
            set[id] = (info.numSkillUps and info.numSkillUps > 0) and info.numSkillUps or true
            any = true
        end
    end
    if not any then return end
    FP.db.learned = FP.db.learned or {}
    FP.db.learned[profID] = set
    if FP.CraftUI then FP.CraftUI.Update() end
end

for _, ev in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED" }) do
    FP:On(ev, function() FP:Schedule("tradescan", 1, scanOpenProfession) end)
end

FP:On("NEW_RECIPE_LEARNED", function(_, recipeID)
    local lib = C.Lib()
    if not (lib and recipeID) then return end
    for _, p in ipairs(C.Professions()) do
        if lib:HasRecipe(p.id, recipeID) then
            FP.db.learned = FP.db.learned or {}
            FP.db.learned[p.id] = FP.db.learned[p.id] or {}
            FP.db.learned[p.id][recipeID] = true
        end
    end
    if FP.CraftUI then FP.CraftUI.Update() end
end)

---------------------------------------------------------------------------
-- Legacy Tree: Working Overtime raises skill-up chance
---------------------------------------------------------------------------
local legacyCache = {}

local function legacyRank(spellID)
    if legacyCache[spellID] ~= nil then return legacyCache[spellID] end
    local rank = 0
    local T = C_Traits
    if T and T.GetConfigIDBySystemID then
        pcall(function()
            local cfg = T.GetConfigIDBySystemID(LEGACY_SYSTEM)
            local info = cfg and T.GetConfigInfo(cfg)
            for _, treeID in ipairs(info and info.treeIDs or {}) do
                for _, nodeID in ipairs(T.GetTreeNodes(treeID) or {}) do
                    local node = T.GetNodeInfo(cfg, nodeID)
                    local entryID = node and (node.activeEntry and node.activeEntry.entryID or (node.entryIDs and node.entryIDs[1]))
                    local entry = entryID and T.GetEntryInfo(cfg, entryID)
                    local def = entry and entry.definitionID and T.GetDefinitionInfo(entry.definitionID)
                    if def and (def.spellID == spellID or def.overriddenSpellID == spellID) then
                        rank = node.currentRank or 0
                        return
                    end
                end
            end
        end)
    end
    legacyCache[spellID] = rank
    return rank
end
FP:On("TRAIT_CONFIG_UPDATED", function() legacyCache = {} end)

-- Working Overtime: +10% skill-up chance per rank. The in-game text says
-- 10% at rank 1; we assume it's added per rank (unverified).
function C.OvertimeBonus()
    return legacyRank(WORKING_OVERTIME) * 0.10, legacyRank(WORKING_OVERTIME)
end

---------------------------------------------------------------------------
-- Colour and skill-up chance
---------------------------------------------------------------------------
-- req = the skill needed to learn it. Prefer requiredSkill: some entries carry
-- a placeholder 1 as their orange threshold (Heavy Mageweave Bandage is {1, 240, ...}).
-- A recipe you already know is never red: Forever lowered some learn
-- requirements, and the data can still carry the Classic one (Guardian Gloves
-- says 190 but is learnable earlier).
function C.Color(diff, skill, req, learned)
    if not diff then return nil end
    if not learned and skill < (req or diff[1]) then return "red" end
    if skill < diff[2] then return "orange" end
    if skill < diff[3] then return "yellow" end
    if skill < diff[4] then return "green" end
    return "gray"
end

-- Classic formula: orange always, gray never, otherwise
-- (gray - skill) / (gray - yellow).
function C.Chance(diff, skill, req, learned)
    local color = C.Color(diff, skill, req, learned)
    if color == "orange" then return 1 end
    if color ~= "yellow" and color ~= "green" then return 0 end
    local span = diff[4] - diff[2]
    local base = span > 0 and (diff[4] - skill) / span or 0
    return math.min(1, math.max(0, base + C.OvertimeBonus()))
end

---------------------------------------------------------------------------
-- Inventory: bags live, bank from the last bank visit
---------------------------------------------------------------------------
function C.Inventory()
    local bags = FP.Items.CountAll(FP.Items.BagIDs())
    local bank = (FP.db.bank and FP.db.bank.all) or {}
    return bags, bank
end

-- How many times the recipe can be made, and how many from bags alone.
local function maxCrafts(reagents, bags, bank)
    bags, bank = bags or {}, bank or {}
    local total, fromBags, any = math.huge, math.huge, false
    for id, need in pairs(reagents or {}) do
        any = true
        local b, k = bags[id] or 0, bank[id] or 0
        total = math.min(total, math.floor((b + k) / need))
        fromBags = math.min(fromBags, math.floor(b / need))
    end
    if not any then return 0, 0 end
    return total, fromBags
end
C.MaxCrafts = maxCrafts

-- Where a reagent comes from: "craft" (one of your own recipes makes it),
-- "vendor", "drop", "gather" or nil.
local sourceCache = {}
function C.ReagentSource(itemID, craftedBy)
    if craftedBy and craftedBy[itemID] then return "craft" end
    if sourceCache[itemID] ~= nil then return sourceCache[itemID] or nil end
    local kind = false
    local Q = _G.LibQuestieDB and _G.LibQuestieDB.Item
    if Q then
        local function has(field)
            local ok, v = pcall(Q[field], itemID)
            return ok and type(v) == "table" and #v > 0
        end
        if Q.vendors and has("vendors") then kind = "vendor"
        elseif Q.objectDrops and has("objectDrops") then kind = "gather"
        elseif Q.npcDrops and has("npcDrops") then kind = "drop" end
    end
    sourceCache[itemID] = kind
    return kind or nil
end

---------------------------------------------------------------------------
-- The plan for one profession
---------------------------------------------------------------------------
-- Returns { prof, ready = {}, missing = {}, learn = {}, points, scanned }
-- Each entry: { id, name, color, chance, crafts, fromBags, reagents, craftedItemId,
--               missing = { {id, need, have} }, sources, skillUps }
function C.Plan(prof)
    local lib = C.Lib()
    local plan = { prof = prof, ready = {}, missing = {}, learn = {}, points = 0, scanned = C.HasScan(prof.id) }
    if not lib then return plan end
    local recipes = lib:GetRecipes(prof.id) or {}
    local bags, bank = C.Inventory()
    local skill = prof.skill

    -- Items your own known recipes produce, to label reagents "craft".
    local craftedBy = {}
    for id, r in pairs(recipes) do
        if r.craftedItemId and C.IsLearned(prof.id, id) then craftedBy[r.craftedItemId] = id end
    end

    for id, r in pairs(recipes) do
        local diff = r.difficulty
        local hidden = lib.IsHiddenRecipe and lib:IsHiddenRecipe(id)
        if diff and not hidden then
            local req = math.max(r.requiredSkill or 0, diff[1] or 0)
            if not r.requiredSkill and (diff[1] or 0) <= 1 and (diff[2] or 0) > 1 then
                req = diff[2]   -- placeholder orange and no requirement: yellow is the closest estimate
            end
            local learned = C.IsLearned(prof.id, id)
            local color = C.Color(diff, skill, req, learned)
            local e = { id = id, name = r.name or ("Recipe " .. id), color = color, diff = diff, req = req,
                        reagents = r.reagents, craftedItemId = r.craftedItemId, learned = learned,
                        chance = C.Chance(diff, skill, req, learned), skillUps = skillUps(prof.id, id) }
            if learned and color ~= "gray" and color ~= "red" then
                e.crafts, e.fromBags = maxCrafts(r.reagents, bags, bank)
                if e.crafts > 0 then
                    plan.ready[#plan.ready + 1] = e
                    plan.points = plan.points + e.crafts * e.chance * e.skillUps
                elseif color == "orange" or color == "yellow" then
                    e.missing = {}
                    for rid, need in pairs(r.reagents or {}) do
                        local have = (bags[rid] or 0) + (bank[rid] or 0)
                        if have < need then
                            e.missing[#e.missing + 1] = { id = rid, need = need, have = have,
                                                          source = C.ReagentSource(rid, craftedBy) }
                        end
                    end
                    plan.missing[#plan.missing + 1] = e
                end
            elseif not learned and (color == "orange" or color == "yellow"
                    or (color == "red" and req <= skill + SOON)) then
                e.soon = color == "red"
                e.autoTaught = lib.IsAutoTaughtRecipe and lib:IsAutoTaughtRecipe(id)
                e.sources = lib.GetRecipeSources and lib:GetRecipeSources(id)
                e.borrowed = lib.IsBorrowed and lib:IsBorrowed(id, "sources")
                plan.learn[#plan.learn + 1] = e
            end
        end
    end

    local function byValue(a, b)
        if COLOR_RANK[a.color] ~= COLOR_RANK[b.color] then return COLOR_RANK[a.color] < COLOR_RANK[b.color] end
        if a.chance ~= b.chance then return a.chance > b.chance end
        return a.name < b.name
    end
    table.sort(plan.ready, byValue)
    table.sort(plan.missing, function(a, b)
        if #a.missing ~= #b.missing then return #a.missing < #b.missing end
        return byValue(a, b)
    end)
    table.sort(plan.learn, function(a, b)
        if a.soon ~= b.soon then return not a.soon end
        if a.soon then return a.req < b.req end
        return byValue(a, b)
    end)
    return plan
end
