-- EZGG: crafting planner logic (skill-ups, craftable now, learn next)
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
    green = "|cff40c040", gray = "|cff808080", unknown = "|cffffffff",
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

-- EZGG never opens a profession window itself (C_TradeSkillUI.OpenTradeSkill / OpenRecipe).
-- Opened from add-on code, it goes through the game's window manager under EZGG's taint; the
-- next window the game opens (mailbox, bank, vendor) then opens your bags tainted, and every
-- bag right-click is blocked until /reload. So EZGG asks you to open it instead.
function C.ProfessionName(profID)
    for _, p in ipairs(C.Professions()) do
        if p.id == profID then return p.name end
    end
    return "your profession"
end

function C.AskToOpen(profID, thenWhat)
    FP:Print(string.format("Open %s from your spellbook%s.", C.ProfessionName(profID), thenWhat or ""))
end

-- The profession whose window is open now (nil for none, or a linked/guild one).
function C.OpenProfessionID()
    local T = C_TradeSkillUI
    if not (T and T.GetBaseProfessionInfo) then return nil end
    if T.IsTradeSkillLinked and T.IsTradeSkillLinked() then return nil end
    if T.IsTradeSkillGuild and T.IsTradeSkillGuild() then return nil end
    local ok, base = pcall(T.GetBaseProfessionInfo)
    return ok and base and base.professionID or nil
end

---------------------------------------------------------------------------
-- Opening a profession safely. A secure action button that casts the profession spell
-- opens it exactly like clicking it in the spellbook: the game allows that, and nothing
-- is tainted. One such button (the "opener") is laid over whichever Craft button the mouse
-- is on, while that profession isn't open: the first click opens it, the next one crafts.
-- It's placed by screen position, never anchored to EZGG's frames (a secure frame anchored
-- to them would lock them in combat), and it's never shown in combat.
---------------------------------------------------------------------------
local opener

local function inCombat() return InCombatLockdown and InCombatLockdown() end

local function hideOpener()
    if not opener or inCombat() then return end
    local target = opener.target
    opener.target, opener.then_ = nil, nil
    opener:Hide()
    opener:ClearAllPoints()
    if target and target.UnlockHighlight then target:UnlockHighlight() end
end

local function buildOpener()
    if opener then return opener end
    if inCombat() or not CreateFrame then return nil end
    opener = CreateFrame("Button", "EZGGProfessionOpener", UIParent, "SecureActionButtonTemplate")
    opener:SetFrameStrata("FULLSCREEN_DIALOG")
    opener:RegisterForClicks("LeftButtonUp")
    opener:SetAttribute("useOnKeyDown", false)
    opener:SetAttribute("type1", "spell")
    opener:Hide()
    -- The Craft button under it keeps its tooltip.
    opener:SetScript("OnEnter", function(self)
        local t = self.target
        local fn = t and t.GetScript and t:GetScript("OnEnter")
        if fn then self.reentering = true; pcall(fn, t); self.reentering = nil end
    end)
    opener:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
        hideOpener()
    end)
    opener:SetScript("PostClick", function(self)
        local name, then_ = self.profName, self.then_
        hideOpener()
        FP:Print(string.format("Opened %s. Click again%s.", name or "the profession", then_ or " to craft"))
    end)
    return opener
end

-- Call from a Craft button's OnEnter. While profID isn't the open profession (and not in
-- combat), covers the button with the opener. thenWhat finishes "Click again ...".
function C.CoverWithOpener(btn, profID, thenWhat)
    if opener and opener.reentering then return end
    if not (btn and profID) or inCombat() or C.OpenProfessionID() == profID then return end
    local o = buildOpener()
    if not o then return end
    local name = C.ProfessionName(profID)
    local left, bottom, w, h = btn:GetLeft(), btn:GetBottom(), btn:GetWidth(), btn:GetHeight()
    if not (left and bottom and w and h) then return end
    local scale = btn:GetEffectiveScale() / UIParent:GetEffectiveScale()
    o:ClearAllPoints()
    o:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * scale, bottom * scale)
    o:SetSize(w * scale, h * scale)
    o:SetAttribute("spell1", name)
    o.profName, o.then_, o.target = name, thenWhat, btn
    if btn.LockHighlight then btn:LockHighlight() end
    o:Show()
end

-- Leaving combat with the mouse still on a Craft button: nothing to do, the next OnEnter covers it.
-- Entering combat: PLAYER_REGEN_DISABLED still allows secure changes, so get out of the way now.
FP:On("PLAYER_REGEN_DISABLED", hideOpener)
-- The profession just opened (or closed): the opener's job is done, or the button's has changed.
-- The cooldown button's click switches between "open the profession" and "craft".
local function profWindowChanged()
    hideOpener()
    if FP.UI and FP.UI.UpdateProfCDButton then FP:Schedule("profcd_open", 0.2, FP.UI.UpdateProfCDButton) end
end
FP:On("TRADE_SKILL_SHOW", profWindowChanged)
FP:On("TRADE_SKILL_CLOSE", profWindowChanged)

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
    -- Learned before this profession was ever scanned (NEW_RECIPE_LEARNED): kept apart so
    -- HasScan stays false and the "open it once so EZGG can scan" prompt still shows.
    local early = FP.db.learnedUnscanned and FP.db.learnedUnscanned[profID]
    if early and early[recipeID] then return true end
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

---------------------------------------------------------------------------
-- Recipe fixes: where the game disagrees with LibProfessionDB, the game wins.
-- A fix is { reagents = {[item] = n}, item = crafted item, yield = items per
-- craft, req = learn requirement cap, name = (recipes the data lacks) }.
-- Two sources: RecipeFixes.lua (shipped, from a dev dump via
-- tools/verify-recipes.lua --write) and FP.db.recipeFixes (found at runtime
-- whenever a profession window opens). The library's tables are patched in place.
---------------------------------------------------------------------------
function C.ApplyFixes(profID, fixes)
    local lib = C.Lib()
    local recipes = lib and lib:GetRecipes(profID)
    if not recipes then return end
    for id, f in pairs(fixes) do
        local r = recipes[id]
        if not r and f.name then
            r = { name = f.name, teaches = id, added = true }
            recipes[id] = r
        end
        if r then
            if f.reagents then r.reagents = f.reagents end
            if f.item then r.craftedItemId = f.item end
            if f.yield then r.yield = f.yield end
            if f.req and (r.requiredSkill or 0) > f.req then r.requiredSkill = f.req end
        end
    end
end

local fixesApplied = false
function C.ApplyAllFixes()
    if fixesApplied or not C.Lib() then return end
    fixesApplied = true
    if FP.ApplySourceFixes then FP.ApplySourceFixes(C.Lib()) end
    for profID, fixes in pairs(FP.RECIPE_FIXES or {}) do C.ApplyFixes(profID, fixes) end
    for profID, fixes in pairs(FP.db.recipeFixes or {}) do C.ApplyFixes(profID, fixes) end
end
FP:On("PLAYER_LOGIN", function() C.ApplyAllFixes() end)

-- A recipe that makes something (an item, or an enchant: reagents but no item).
function C.Craftable(r)
    return r.name ~= nil and (r.craftedItemId ~= nil or next(r.reagents or {}) ~= nil)
end

-- Compare one profession's recipes with the game (once per session each).
local checked = {}
local function sameReagents(a, b)
    for id, n in pairs(a) do if b[id] ~= n then return false end end
    for id in pairs(b) do if not a[id] then return false end end
    return true
end

local function checkAgainstGame(profID, ids, baseSkill)
    local T = C_TradeSkillUI
    local recipes = C.Lib() and C.Lib():GetRecipes(profID)
    if checked[profID] or not (recipes and T.GetRecipeSchematic) then return end
    checked[profID] = true
    FP.db.recipeFixes = FP.db.recipeFixes or {}
    local saved = FP.db.recipeFixes[profID] or {}
    local found = 0
    for _, id in ipairs(ids) do
        local info = T.GetRecipeInfo(id)
        local ok, s = pcall(T.GetRecipeSchematic, id, false)
        if info and ok and s then
            local reagents = {}
            for _, slot in ipairs(s.reagentSlotSchematics or {}) do
                local rg = slot.reagents and slot.reagents[1]
                if rg and rg.itemID and slot.required ~= false then
                    reagents[rg.itemID] = (reagents[rg.itemID] or 0) + (slot.quantityRequired or 1)
                end
            end
            local r = recipes[id]
            local f = {}
            local item = s.outputItemID and s.outputItemID > 0 and s.outputItemID or nil
            if not r then
                if info.name and info.name ~= "" then
                    f = { name = info.name, reagents = reagents, item = item }
                end
            else
                if next(reagents) and not sameReagents(reagents, r.reagents or {}) then f.reagents = reagents end
                if item and r.craftedItemId and item ~= r.craftedItemId then f.item = item end
                if info.learned and (r.requiredSkill or 0) > baseSkill then f.req = baseSkill end
            end
            local yield = s.quantityMin or 1
            if yield > 1 and (not r or r.yield ~= yield) then f.yield = yield end
            if next(f) then
                saved[id] = saved[id] or {}
                for k, v in pairs(f) do saved[id][k] = v end
                found = found + 1
            end
        end
    end
    if next(saved) then FP.db.recipeFixes[profID] = saved end
    if found > 0 then C.ApplyFixes(profID, saved) end
end

local function scanOpenProfession()
    local T = C_TradeSkillUI
    if not (T and T.GetBaseProfessionInfo and T.GetAllRecipeIDs and T.GetRecipeInfo) then return end
    if T.IsTradeSkillLinked and T.IsTradeSkillLinked() then return end
    if T.IsTradeSkillGuild and T.IsTradeSkillGuild() then return end
    local base = T.GetBaseProfessionInfo()
    local profID = base and base.professionID
    if not profID or profID == 0 then return end
    local ids = T.GetAllRecipeIDs() or {}
    local set, any = {}, false
    for _, id in ipairs(ids) do
        local info = T.GetRecipeInfo(id)
        if info and info.learned then
            set[id] = (info.numSkillUps and info.numSkillUps > 0) and info.numSkillUps or true
            any = true
        end
    end
    if not any then return end
    if FP.Profit and FP.Profit.CaptureRecipes then
        local okP, errP = pcall(FP.Profit.CaptureRecipes, profID, base.professionName, ids)
        if not okP then geterrorhandler()(errP) end
    end
    FP.db.learned = FP.db.learned or {}
    FP.db.learned[profID] = set
    if FP.db.learnedUnscanned then FP.db.learnedUnscanned[profID] = nil end
    C.ApplyAllFixes()
    local ok, err = pcall(checkAgainstGame, profID, ids, base.skillLevel or 0)
    if not ok then geterrorhandler()(err) end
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
            if FP.db.learned and FP.db.learned[p.id] then
                FP.db.learned[p.id][recipeID] = true
            else
                -- Never scanned: don't create a one-recipe "scan" (HasScan would turn true).
                FP.db.learnedUnscanned = FP.db.learnedUnscanned or {}
                FP.db.learnedUnscanned[p.id] = FP.db.learnedUnscanned[p.id] or {}
                FP.db.learnedUnscanned[p.id][recipeID] = true
            end
        end
    end
    if FP.CraftUI then FP.CraftUI.Update() end
end)

---------------------------------------------------------------------------
-- Legacy Tree perks (Working Overtime, Master Chef, ...)
---------------------------------------------------------------------------
-- Found by spell ID when known, else by the perk's English name. Each found perk:
-- { rank, max, entryID, spellID }; a perk that isn't in the tree is false.
local legacyCache = {}

local function spellName(id)
    if C_Spell and C_Spell.GetSpellName then
        local ok, n = pcall(C_Spell.GetSpellName, id)
        if ok and n then return n end
    end
    if GetSpellInfo then
        local ok, n = pcall(GetSpellInfo, id)
        if ok and n then return n end
    end
end

local function legacyPerk(key)
    if legacyCache[key] ~= nil then return legacyCache[key] or nil end
    local found = false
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
                    local sid = def and (def.spellID or def.overriddenSpellID)
                    if sid and (def.spellID == key or def.overriddenSpellID == key
                            or (type(key) == "string" and spellName(sid) == key)) then
                        found = { rank = node.currentRank or 0, max = node.maxRanks or 1, entryID = entryID, spellID = sid }
                        return
                    end
                end
            end
        end)
    end
    legacyCache[key] = found
    return found or nil
end
FP:On("TRAIT_CONFIG_UPDATED", function() legacyCache = {} end)

-- The first percentage in the perk's own tooltip at a rank (the talent tree's text), as a
-- fraction. nil when the game won't say.
local function tooltipPercent(perk, rank)
    local TI = C_TooltipInfo
    if TI and TI.GetTraitEntry and perk.entryID then
        local ok, data = pcall(TI.GetTraitEntry, perk.entryID, rank)
        for _, line in ipairs(ok and type(data) == "table" and data.lines or {}) do
            local pct = tonumber(((line.leftText or ""):match("(%d+%.?%d*)%%")))
            if pct then return pct / 100, true end
        end
    end
    return nil
end

-- What a perk gives at your rank (or at `atRank`), as a fraction, read from its tooltip.
-- Falls back to perRank * rank when the tooltip can't be read (marked as a guess).
-- Returns value, rank, maxRank, fromTooltip.
function C.LegacyValue(key, perRank, atRank)
    local perk = legacyPerk(key)
    if not perk then return 0, 0, 0, false end
    local rank = atRank or perk.rank
    if rank <= 0 then return 0, 0, perk.max, false end
    local v = tooltipPercent(perk, rank)
    if v then return math.min(1, v), rank, perk.max, true end
    return math.min(1, (perRank or 0) * rank), rank, perk.max, false
end

-- Working Overtime: +10% skill-up chance (the tooltip at 1/5 says 10%; per-rank guess).
function C.OvertimeBonus()
    local v, rank = C.LegacyValue(WORKING_OVERTIME, 0.10)
    return v, rank
end

-- Master Chef: a chance for a cooking recipe to make an extra result. Returns
-- the chance at your rank, your rank, the max rank, and the chance at max rank.
function C.MasterChef()
    local v, rank, max = C.LegacyValue("Master Chef", 0.06)
    local best = max > 0 and C.LegacyValue("Master Chef", 0.06, max) or 0
    return v, rank, max, best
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
-- (gray - skill) / (gray - yellow). noBonus leaves out Working Overtime.
function C.Chance(diff, skill, req, learned, noBonus)
    local color = C.Color(diff, skill, req, learned)
    if color == "orange" then return 1 end
    if color ~= "yellow" and color ~= "green" then return 0 end
    local span = diff[4] - diff[2]
    local base = span > 0 and (diff[4] - skill) / span or 0
    return math.min(1, math.max(0, base + (noBonus and 0 or C.OvertimeBonus())))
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
        local function count(field)
            if not Q[field] then return 0 end
            local ok, v = pcall(Q[field], itemID)
            return (ok and type(v) == "table") and #v or 0
        end
        local nVend = count("vendors")
        local nObj  = count("objectDrops")
        local nNpc  = count("npcDrops")
        -- Only tag as "vendor" when it's a real vendor supply (no gather/drop source,
        -- or widely stocked at 5+ vendors — never misclassify Rugged Leather/bars/cloth
        -- just because 1-2 obscure limited-stock NPCs sell a single unit!).
        if nVend > 0 and ((nObj == 0 and nNpc == 0) or nVend >= 5) then
            kind = "vendor"
        elseif nObj > 0 then
            kind = "gather"
        elseif nNpc > 0 then
            kind = "drop"
        elseif nVend > 0 then
            kind = "vendor"
        end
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
    C.ApplyAllFixes()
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
        -- Skip unnamed entries (unused spells). Rank-up books such as Expert
        -- First Aid make nothing: they can be learned but never crafted.
        local craftable = C.Craftable(r)
        if diff and not hidden and r.name then
            local req = math.max(r.requiredSkill or 0, diff[1] or 0)
            if not r.requiredSkill and (diff[1] or 0) <= 1 and (diff[2] or 0) > 1 then
                req = diff[2]   -- placeholder orange and no requirement: yellow is the closest estimate
            end
            local learned = C.IsLearned(prof.id, id)
            local color = C.Color(diff, skill, req, learned)
            local e = { id = id, name = r.name or ("Recipe " .. id), color = color, diff = diff, req = req,
                        reagents = r.reagents, craftedItemId = r.craftedItemId, learned = learned,
                        chance = C.Chance(diff, skill, req, learned), skillUps = skillUps(prof.id, id), skill = skill }
            if learned and craftable and color ~= "gray" and color ~= "red" then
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
                e.sources = FP.RecipeSources(lib, id)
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

---------------------------------------------------------------------------
-- Profession Cooldowns (Salt Shaker, Mooncloth, Alchemy Transmutes)
-- Tracks unlock skill, prep checklist (tool, recipe, mats in bags + bank),
-- live cooldown timers (persisted across reloads), and HUD tracker rows.
---------------------------------------------------------------------------
C.COOLDOWNS = {
    {
        key = "lw_salt",
        profID = 165,
        profName = "Leatherworking",
        name = "Refined Deeprock Salt",
        shortLabel = "SALT",
        cdLabel = "3d CD",
        cdSec = 72 * 3600,
        req = 250,
        toolID = 15846,
        useTool = true,
        toolName = "Salt Shaker",
        toolWhere = "Crafted by Engineers (250) — buy on AH or from an Engineer; stays in your bags forever",
        outItem = 15409,
        mats = {
            { id = 8150, need = 1, name = "Deeprock Salt", where = "Rock elementals (Badlands / Searing Gorge / Burning Steppes) or AH" },
        },
        how = "Right-click Salt Shaker in your bags with 1 Deeprock Salt (used for Cured Rugged Hide & endgame LW crafts).",
    },
    {
        key = "tailor_mooncloth",
        profID = 197,
        profName = "Tailoring",
        name = "Mooncloth",
        shortLabel = "CLOTH",
        cdLabel = "4d CD",
        cdSec = 96 * 3600,
        req = 250,
        spellID = 18560,
        needsMoonwell = true,
        recipeItem = 14526,
        recipeName = "Pattern: Mooncloth",
        recipeWhere = "Sold by Qia in Everlook, Winterspring (61.2, 37.2)",
        outItem = 14342,
        mats = {
            { id = 14256, need = 2, name = "Felcloth", where = "Satyrs (Felwood / Azshara) or AH" },
        },
        how = "Stand at any Moonwell (Darnassus, Auberdine, Ashenvale, Felwood, Moonglade, Feralas) with 2 Felcloth.",
    },
    {
        key = "alch_transmute",
        profID = 171,
        profName = "Alchemy",
        name = "Transmute: Arcanite / Essences",
        shortLabel = "XMUTE",
        cdLabel = "2d / 24h CD",
        cdSec = 48 * 3600,
        req = 275,
        spellID = 17187,
        sharedSpells = { 17187, 17559, 17560, 17561, 17562, 17563, 17564, 17565, 17566, 25146, 1317279 },
        toolID = 9149,
        altToolIDs = { 13503 }, -- Alchemist's Stone also counts as a Philosopher's Stone
        toolName = "Philosopher's Stone",
        toolWhere = "Crafted by Alchemy (225) — keep it in your bags forever",
        recipeItem = 12958,
        recipeName = "Recipe: Transmute Arcanite",
        recipeWhere = "Sold by Alchemist Pestlezugg in Gadgetzan, Tanaris (50.9, 27.0)",
        outItem = 12360,
        mats = {
            { id = 12359, need = 1, name = "Thorium Bar", where = "Mining / AH" },
            { id = 12363, need = 1, name = "Arcane Crystal", where = "Rich Thorium Veins / AH" },
        },
        how = "All Alchemy transmutes share one cooldown (48h for Arcanite Bar, 24h for Elemental Essences).",
    },
}

function C.FormatCD(sec)
    sec = math.floor(sec or 0)
    if sec <= 0 then return "READY" end
    local d = math.floor(sec / 86400)
    local h = math.floor((sec % 86400) / 3600)
    local m = math.floor((sec % 3600) / 60)
    if d > 0 then return string.format("%dd %dh", d, h) end
    if h > 0 then return string.format("%dh %dm", h, m) end
    return string.format("%dm", math.max(m, 1))
end

local TICK_WRAP_SEC = 4294967.296 -- 2^32 / 1000 (WoW 32-bit GetTime() ms wrap-around ~49.71d)

-- WoW encodes multi-day cooldowns started before OS/client boot as unsigned 32-bit
-- negative offsets near 2^32 ms (~49.71 days ahead of GetTime()). Unwrap them!
-- Use on any GetItemCooldown / GetSpellCooldown start before showing it (SetCooldown)
-- or doing remaining-time math. Secret or non-number starts are returned untouched.
function C.UnwrapCooldownStart(start)
    if issecretvalue and issecretvalue(start) then return start end
    if type(start) ~= "number" or not GetTime then return start end
    if start > GetTime() + 60 then return start - TICK_WRAP_SEC end
    return start
end

local function unwrapCooldownRemaining(start, dur, maxCap)
    if not (start and dur) then return 0 end
    if issecretvalue and (issecretvalue(start) or issecretvalue(dur)) then return 0 end
    if dur <= 60 then return 0 end
    local now = (GetTime and GetTime()) or 0
    start = C.UnwrapCooldownStart(start)
    local rem = (start + dur) - now
    if rem <= 0 then return 0 end
    -- Once start is unwrapped, rem can't exceed dur, so a value past the known cooldown
    -- length means the API reported an odd duration: never show more than the real CD.
    if maxCap and rem > (maxCap + 3600) then rem = maxCap end
    return rem
end

local function liveItemCooldown(itemID, maxCap)
    if not itemID then return 0 end
    local fn = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
    if not fn then return 0 end
    local ok, start, dur, enable = pcall(fn, itemID)
    if ok and enable ~= 0 then
        return unwrapCooldownRemaining(start, dur, maxCap)
    end
    return 0
end

local function liveSpellCooldown(spellID, maxCap)
    if not spellID then return 0 end
    if C_Spell and C_Spell.GetSpellCooldown then
        local ok, info = pcall(C_Spell.GetSpellCooldown, spellID)
        if ok and type(info) == "table" then
            return unwrapCooldownRemaining(info.startTime, info.duration, maxCap)
        end
    elseif GetSpellCooldown then
        local ok, start, dur, enable = pcall(GetSpellCooldown, spellID)
        if ok and enable ~= 0 then
            return unwrapCooldownRemaining(start, dur, maxCap)
        end
    end
    return 0
end

-- Check live cooldown & sync persisted readyAt timestamp in FP.db.profCDs.
local function resolveCooldownRemaining(cd)
    local maxCap = cd.cdSec
    local rem = 0
    if cd.toolID then
        rem = math.max(rem, liveItemCooldown(cd.toolID, maxCap))
    end
    if cd.sharedSpells then
        for _, sid in ipairs(cd.sharedSpells) do
            rem = math.max(rem, liveSpellCooldown(sid, maxCap))
        end
    elseif cd.spellID then
        rem = math.max(rem, liveSpellCooldown(cd.spellID, maxCap))
    end
    FP.db = FP.db or {}
    FP.db.profCDs = FP.db.profCDs or {}
    local nowUnix = time and time() or 0
    if rem > 60 then
        FP.db.profCDs[cd.key] = nowUnix + math.floor(rem + 0.5)
        return rem, FP.db.profCDs[cd.key]
    end
    local saved = FP.db.profCDs[cd.key]
    if saved and saved > nowUnix then
        local savedRem = saved - nowUnix
        -- Auto-heal any previously persisted 49.7-day 32-bit wrapped cooldown timestamp!
        if maxCap and savedRem > (maxCap + 3600) then
            local unwrapped = savedRem - TICK_WRAP_SEC
            if unwrapped > 0 and unwrapped <= (maxCap + 3600) then
                saved = nowUnix + math.floor(unwrapped + 0.5)
                FP.db.profCDs[cd.key] = saved
                return unwrapped, saved
            end
            FP.db.profCDs[cd.key] = nil
            return 0, nil
        end
        return savedRem, saved
    end
    if saved and saved <= nowUnix then FP.db.profCDs[cd.key] = nil end
    return 0, nil
end

function C.CooldownStatus(cd, prof, bags, bank)
    if not bags then bags, bank = C.Inventory() end
    bank = bank or {}
    local skill = (prof and prof.skill) or 0
    local unlocked = skill >= cd.req
    local pointsLeft = math.max(0, cd.req - skill)

    local toolBags = cd.toolID and (bags[cd.toolID] or 0) or 0
    local toolBank = cd.toolID and (bank[cd.toolID] or 0) or 0
    local activeToolID = (toolBags > 0) and cd.toolID or nil
    for _, altID in ipairs(cd.altToolIDs or {}) do
        local ab, ak = bags[altID] or 0, bank[altID] or 0
        toolBags = toolBags + ab
        toolBank = toolBank + ak
        if not activeToolID and ab > 0 then activeToolID = altID end
    end
    local hasTool = (not cd.toolID) or (toolBags + toolBank > 0)
    local toolInBags = (not cd.toolID) or (toolBags > 0)

    local hasRecipe = true
    local recipeInInv = false
    local activeSpellID = cd.spellID
    if cd.spellID then
        hasRecipe = C.IsLearned(cd.profID, cd.spellID)
        if not hasRecipe and cd.sharedSpells then
            for _, sid in ipairs(cd.sharedSpells) do
                if C.IsLearned(cd.profID, sid) then
                    hasRecipe = true
                    activeSpellID = sid
                    break
                end
            end
        end
        if not hasRecipe and cd.recipeItem then
            recipeInInv = ((bags[cd.recipeItem] or 0) + (bank[cd.recipeItem] or 0)) > 0
        end
    end

    local mats, missingMats, inBank = {}, {}, {}
    local allMatsInBags = true
    if cd.toolID and toolBags == 0 and toolBank > 0 then
        inBank[#inBank + 1] = cd.toolName or "tool"
    end
    for _, m in ipairs(cd.mats or {}) do
        local bCnt, kCnt = bags[m.id] or 0, bank[m.id] or 0
        local have = bCnt + kCnt
        local entry = {
            id = m.id, name = m.name, need = m.need, have = have,
            bags = bCnt, bank = kCnt, where = m.where, ok = have >= m.need,
            inBagsOk = bCnt >= m.need,
        }
        mats[#mats + 1] = entry
        if have < m.need then missingMats[#missingMats + 1] = entry end
        if bCnt < m.need then
            allMatsInBags = false
            if kCnt > 0 then
                local pull = math.min(m.need - bCnt, kCnt)
                inBank[#inBank + 1] = string.format("%d %s", pull, m.name)
            end
        end
    end

    local prepMissing = {}
    if cd.toolID and not hasTool then prepMissing[#prepMissing + 1] = cd.toolName end
    if cd.spellID and not hasRecipe then
        prepMissing[#prepMissing + 1] = recipeInInv and (cd.recipeName .. " (learn it!)") or (cd.recipeName or "recipe")
    end
    for _, m in ipairs(missingMats) do
        prepMissing[#prepMissing + 1] = string.format("%d %s", m.need - m.have, m.name)
    end

    local rem, readyAt = resolveCooldownRemaining(cd)
    local ready = unlocked and rem <= 0
    local canCraftNow = ready and hasTool and hasRecipe and #missingMats == 0
    local readyInBags = canCraftNow and toolInBags and allMatsInBags

    return {
        cd = cd, prof = prof, skill = skill, unlocked = unlocked, pointsLeft = pointsLeft,
        hasTool = hasTool, toolBags = toolBags, toolBank = toolBank, toolInBags = toolInBags,
        activeToolID = activeToolID, activeSpellID = activeSpellID,
        hasRecipe = hasRecipe, recipeInInv = recipeInInv,
        mats = mats, missingMats = missingMats, prepMissing = prepMissing, inBank = inBank,
        remaining = rem, readyAt = readyAt, ready = ready,
        canCraftNow = canCraftNow, readyInBags = readyInBags,
    }
end

-- All unlocked profession cooldowns that are off CD AND have every required item in bags right now.
function C.ReadyCooldownActions()
    local out = {}
    for _, st in ipairs(C.ProfessionCooldowns()) do
        if st.readyInBags then out[#out + 1] = st end
    end
    return out
end

-- Trigger a spell-based cooldown craft (Mooncloth, Alchemy Transmute) out of combat.
function C.CraftCooldown(st)
    if not (st and st.cd) then return false end
    if InCombatLockdown and InCombatLockdown() then
        FP:Print("Can't craft while in combat.")
        return false
    end
    local cd = st.cd
    local spellID = st.activeSpellID or cd.spellID
    if not spellID then return false end
    local T = C_TradeSkillUI
    if not T then
        FP:Print("Open " .. (cd.profName or "your profession") .. " to craft " .. (cd.name or "this item") .. ".")
        return false
    end
    local curInfo = T.GetBaseProfessionInfo and T.GetBaseProfessionInfo()
    local curProf = curInfo and curInfo.professionID
    if curProf ~= cd.profID then
        -- Not opened for you: that would block bag right-clicks until /reload (see C.AskToOpen).
        C.AskToOpen(cd.profID, ", then click the button again to craft " .. (cd.name or "it"))
        return false
    end
    if T.CraftRecipe then
        local ok, err = pcall(T.CraftRecipe, spellID, 1)
        if not ok then
            FP:Print("Couldn't craft " .. (cd.name or "item") .. ": " .. tostring(err))
            return false
        end
        return true
    end
    return false
end

function C.ProfessionCooldowns(prof)
    local out = {}
    local bags, bank = C.Inventory()
    local profList = prof and { prof } or C.Professions()
    for _, p in ipairs(profList) do
        for _, cd in ipairs(C.COOLDOWNS) do
            if cd.profID == p.id then
                out[#out + 1] = C.CooldownStatus(cd, p, bags, bank)
            end
        end
    end
    return out
end

function C.SetTrackedCooldown(key, on)
    FP.db = FP.db or {}
    FP.db.trackedCDs = FP.db.trackedCDs or {}
    FP.db.trackedCDs[key] = on and true or nil
    if FP.Goals then FP.Goals.Update() end
    if FP.CraftUI then FP.CraftUI.Update() end
end

function C.IsTrackedCooldown(key)
    return FP.db and FP.db.trackedCDs and FP.db.trackedCDs[key] and true or false
end

function C.CooldownTipBody(st)
    local cd = st.cd
    local lines = {}
    if st.unlocked then
        if st.remaining > 0 then
            local when = st.readyAt and date and ("  (ready " .. date("%a %H:%M", st.readyAt) .. ")") or ""
            lines[#lines + 1] = "|cffffd240On cooldown:|r " .. C.FormatCD(st.remaining) .. " left" .. when
        elseif st.canCraftNow then
            lines[#lines + 1] = "|cff33f29eREADY TO CRAFT NOW!|r (" .. cd.cdLabel .. ")"
        else
            lines[#lines + 1] = "|cffffd240Unlocked & off cooldown — missing prep items below.|r"
        end
    else
        lines[#lines + 1] = string.format("|cffffd240Unlocks at %s %d|r (you're %d — %d pts away) · %s",
            cd.profName, cd.req, st.skill, st.pointsLeft, cd.cdLabel)
    end
    lines[#lines + 1] = " "
    lines[#lines + 1] = "|cff33f29eWhat you need:|r"
    if cd.toolID then
        local mark = st.hasTool and "|cff33f29e[OK]|r " or "|cffff6b6b[Need]|r "
        local loc = (st.toolBags == 0 and st.toolBank > 0) and " |cff6bb0ff(in bank)|r" or ""
        lines[#lines + 1] = mark .. "|cffffffff" .. cd.toolName .. "|r" .. loc .. " — " .. (cd.toolWhere or "")
    end
    if cd.spellID then
        local mark = st.hasRecipe and "|cff33f29e[OK]|r " or "|cffff6b6b[Need]|r "
        local rnote = st.recipeInInv and " |cff33f29e(in your bags/bank — learn it!)|r" or (" — " .. (cd.recipeWhere or ""))
        lines[#lines + 1] = mark .. "|cffffffff" .. (cd.recipeName or cd.name) .. "|r" .. rnote
    end
    for _, m in ipairs(st.mats) do
        local mark = m.ok and "|cff33f29e[OK]|r " or "|cffff6b6b[Need]|r "
        local bankNote = (m.bags < m.need and m.bank > 0) and string.format(" |cff6bb0ff(%d in bank)|r", m.bank) or ""
        lines[#lines + 1] = string.format("%s|cffffffff%s|r (%d/%d)%s — %s", mark, m.name, m.have, m.need, bankNote, m.where or "")
    end
    if cd.how then
        lines[#lines + 1] = " "
        lines[#lines + 1] = "|cffc8d0dc" .. cd.how .. "|r"
    end
    return table.concat(lines, "\n")
end

-- HUD Tracker rows for pinned profession cooldowns.
function C.TrackerCooldownLines()
    local out, keys, meta = {}, {}, {}
    if not (FP.db and FP.db.trackedCDs and next(FP.db.trackedCDs)) then return out, keys, meta end
    local list = C.ProfessionCooldowns()
    for _, st in ipairs(list) do
        if FP.db.trackedCDs[st.cd.key] then
            local cd = st.cd
            local idx = #out + 1
            keys[idx] = cd.key
            local statusTag, subText, rail, useItem
            if not st.unlocked then
                statusTag = string.format("|cffffd240at %d (%d pts)|r", cd.req, st.pointsLeft)
                subText = #st.prepMissing > 0
                    and ("|cff9aa4b4Prep: " .. table.concat(st.prepMissing, ", ") .. "|r")
                    or "|cff33f29eAll prep items ready!|r"
                rail = "active"
            elseif st.remaining > 0 then
                statusTag = "|cff8a909e" .. C.FormatCD(st.remaining) .. " left|r"
                subText = #st.prepMissing > 0
                    and ("|cff9aa4b4Prep for next: " .. table.concat(st.prepMissing, ", ") .. "|r")
                    or ("|cff7c8594" .. cd.cdLabel .. " · mats ready|r")
                rail = "ready"
            elseif st.readyInBags then
                statusTag = "|cff33f29eREADY!|r"
                subText = cd.useTool and st.toolBags > 0
                    and "|cff33f29eClick Salt Shaker button to craft!|r"
                    or "|cff33f29eAll mats in bags — ready to craft!|r"
                rail = "done"
                if cd.useTool and st.toolBags > 0 then useItem = cd.toolID end
            elseif st.canCraftNow and #st.inBank > 0 then
                statusTag = "|cff6bb0ffREADY (in bank)|r"
                subText = "|cff6bb0ffGrab from bank: " .. table.concat(st.inBank, ", ") .. "|r"
                rail = "active"
                if cd.useTool and st.toolBags > 0 then useItem = cd.toolID end
            else
                statusTag = "|cffffd240READY (prep)|r"
                local bankNote = #st.inBank > 0 and (" · |cff6bb0ffIn bank: " .. table.concat(st.inBank, ", ") .. "|r") or ""
                subText = "|cffffa94dNeed: " .. table.concat(st.prepMissing, ", ") .. "|r" .. bankNote
                rail = "active"
            end
            out[idx] = string.format("|cff33f29e%s|r  %s", cd.name, statusTag)
            local stRef = st
            meta[idx] = {
                section = true,
                rail = rail,
                sub = subText,
                useItem = useItem,
                click = function()
                    if FP.CraftUI and FP.CraftUI.ShowTab then FP.CraftUI.ShowTab(stRef.cd.profID) end
                end,
                tip = cd.name .. " (" .. cd.profName .. " " .. cd.cdLabel .. ")",
                tipBody = C.CooldownTipBody(st) .. "\n|cffbcc3cfClick: open " .. cd.profName .. " planner.|r",
            }
        end
    end
    return out, keys, meta
end

-- Once-per-session login / skill-up reminder when an unlocked cooldown is ready.
local announcedCD = {}
local function checkReadyCooldowns(snapshot)
    if not FP.db then return end
    for _, st in ipairs(snapshot or C.ProfessionCooldowns()) do
        if st.unlocked and st.ready and not announcedCD[st.cd.key] then
            announcedCD[st.cd.key] = true
            if st.readyInBags then
                FP:Print(string.format("|cff33f29e%s CD READY:|r %s (%s) — click the EZGG pop-up button to craft!",
                    st.cd.profName, st.cd.name, st.cd.cdLabel))
                if FP.ScreenAlert then
                    FP.ScreenAlert("|cff33f29eCD Ready:|r " .. st.cd.name, nil, "craft")
                end
            elseif st.canCraftNow and #st.inBank > 0 then
                local bankList = table.concat(st.inBank, ", ")
                FP:Print(string.format("|cff6bb0ff%s CD READY:|r %s — grab from your bank: %s!",
                    st.cd.profName, st.cd.name, bankList))
                if FP.ScreenAlert then
                    FP.ScreenAlert("|cff6bb0ffCD Ready (in bank):|r " .. st.cd.name .. " — " .. bankList, nil, "craft")
                end
            elseif #st.prepMissing > 0 then
                local bankNote = #st.inBank > 0 and (" (in bank: " .. table.concat(st.inBank, ", ") .. ")") or ""
                FP:Print(string.format("|cffffd240%s CD READY:|r %s — missing: %s%s. Check /ezgg craft!",
                    st.cd.profName, st.cd.name, table.concat(st.prepMissing, ", "), bankNote))
                if FP.ScreenAlert then
                    FP.ScreenAlert("|cffffd240CD Ready:|r " .. st.cd.name .. " (need " .. table.concat(st.prepMissing, ", ") .. ")", nil, "craft")
                end
            end
        elseif not st.ready then
            announcedCD[st.cd.key] = nil
        end
    end
end
C.CheckReadyCooldowns = checkReadyCooldowns

-- When opening the bank, remind the player if a ready cooldown is waiting on items in their bank.
local function checkBankCooldownReminder()
    if not FP.db then return end
    local reminders = {}
    for _, st in ipairs(C.ProfessionCooldowns()) do
        if st.unlocked and st.ready and not st.readyInBags and #st.inBank > 0 then
            reminders[#reminders + 1] = st.cd.name .. " (" .. table.concat(st.inBank, ", ") .. ")"
        end
    end
    if #reminders > 0 then
        local msg = table.concat(reminders, "; ")
        FP:Print("|cff6bb0ffBank reminder for ready profession CD:|r grab " .. msg)
        if FP.ScreenAlert then
            FP.ScreenAlert("|cff6bb0ffGrab from bank:|r " .. msg, nil, "craft")
        end
    end
end
C.CheckBankCooldownReminder = checkBankCooldownReminder

-- SPELL_UPDATE_COOLDOWN fires on every GCD: only rebuild the tracker & craft window when a
-- profession cooldown's visible state changed (remaining time counts in whole minutes).
local lastCDSig
local function refreshCooldowns()
    local parts = {}
    local snapshot = C.ProfessionCooldowns() -- also syncs persisted readyAt timestamps
    for _, st in ipairs(snapshot) do
        parts[#parts + 1] = table.concat({
            st.cd.key, tostring(st.unlocked), tostring(st.ready), tostring(st.canCraftNow),
            tostring(st.readyInBags), tostring(st.hasTool), tostring(st.hasRecipe), #st.missingMats,
            math.ceil((st.remaining or 0) / 60),
        }, ":")
    end
    checkReadyCooldowns(snapshot)
    local sig = table.concat(parts, "|")
    if sig == lastCDSig then return end
    lastCDSig = sig
    if FP.Goals then FP:Schedule("goals", 0.3, FP.Goals.Update) end
    if FP.CraftUI then FP.CraftUI.Update() end
    if FP.UI and FP.UI.UpdateProfCDButton then FP.UI.UpdateProfCDButton() end
end

for _, ev in ipairs({ "BAG_UPDATE_COOLDOWN", "SPELL_UPDATE_COOLDOWN", "SKILL_LINES_CHANGED", "BAG_UPDATE_DELAYED" }) do
    FP:On(ev, function()
        FP:Schedule("profcd", 0.4, refreshCooldowns)
    end)
end
FP:On("BANKFRAME_OPENED", function()
    FP:Schedule("profcd_bank", 0.35, function()
        checkBankCooldownReminder()
        if FP.UI and FP.UI.UpdateProfCDButton then FP.UI.UpdateProfCDButton() end
    end)
end)
FP:On("PLAYER_LOGIN", function()
    if C_Timer and C_Timer.After then
        C_Timer.After(6, function()
            checkReadyCooldowns()
            if FP.UI and FP.UI.UpdateProfCDButton then FP.UI.UpdateProfCDButton() end
        end)
    end
end)

---------------------------------------------------------------------------
-- Profession Specializations & Recipe NPC Location Helpers
-- Verified against QuestieDB Forever 1.60.1 & LibProfessionDB requiredSpec.
---------------------------------------------------------------------------
C.SPECS = {
    -- Leatherworking (165)
    [165] = {
        {
            spellID = 10656, name = "Dragonscale Leatherworking", short = "Dragonscale",
            reqSkill = 225, reqLevel = 40,
            summary = "Mail & spell/resist gear: Black Dragonscale, Blue/Green/Red Dragonscale, Dreamscale, Chromatic Cloak.",
            Horde    = { quest = 5145, npc = "Thorkaf Dragoneye",   area = 3,   zone = "Badlands",          x = 62.7, y = 57.4 },
            Alliance = { quest = 5141, npc = "Peter Galen",         area = 16,  zone = "Azshara",           x = 37.6, y = 65.4 },
            items = {
                { id = 8203, need = 2, name = "Tough Scorpid Breastplate" },
                { id = 8204, need = 2, name = "Tough Scorpid Gloves" },
                { id = 8165, need = 10, name = "Worn Dragonscale" },
            },
            note = "Patterns for Tough Scorpid gear drop from Wastewander mobs in Tanaris (or buy on AH).",
        },
        {
            spellID = 10658, name = "Elemental Leatherworking", short = "Elemental",
            reqSkill = 225, reqLevel = 40,
            summary = "Agility, caster & resist leather: Stormshroud, Living set, Shifting Cloak, Helm of Fire, Gauntlets of the Sea.",
            Horde    = { quest = 5146, npc = "Brumn Winterhoof",    area = 45,  zone = "Arathi Highlands",  x = 28.3, y = 45.1 },
            Alliance = { quest = 5144, npc = "Sarah Tanner",        area = 51,  zone = "Searing Gorge",     x = 63.6, y = 76.0 },
            items = {
                { id = 7077, need = 2, name = "Heart of Fire" },
                { id = 7079, need = 2, name = "Globe of Water" },
                { id = 7075, need = 2, name = "Core of Earth" },
                { id = 7081, need = 2, name = "Breath of Wind" },
            },
            note = "Simplest unlock quest — just turn in 2 of each elemental reagent (farm elementals or buy on AH).",
        },
        {
            spellID = 10660, name = "Tribal Leatherworking", short = "Tribal",
            reqSkill = 225, reqLevel = 40,
            summary = "Pre-BiS physical & healing leather: Devilsaur set, Hide of the Wild, Wolfshead Helm, Warbear, Corehound Boots.",
            Horde    = { quest = 5148, npc = "Se'Jib",              area = 33,  zone = "Stranglethorn Vale", x = 36.5, y = 34.1 },
            Alliance = { quest = 5143, npc = "Caryssia Moonhunter", area = 357, zone = "Feralas",            x = 89.4, y = 46.5 },
            items = {
                { id = 8211, need = 1, name = "Wild Leather Vest" },
                { id = 8214, need = 1, name = "Wild Leather Helmet" },
            },
            note = "Requires completing the Wild Leather quest chain in Feralas (Jangdor Swiftstrider / Pratt McGrubben) first to unlock Se'Jib / Caryssia.",
        },
    },
    -- Blacksmithing (164)
    [164] = {
        {
            spellID = 9788, name = "Armorsmith", short = "Armorsmith",
            reqSkill = 200, reqLevel = 40,
            summary = "BiS plate & tank gear: Lionheart Helm, Titanic Leggings, Stronghold Gauntlets, Dark Iron Plate, Imperial Plate.",
            Horde    = { quest = 5301, npc = "Okothos Ironrager",   area = 1637, zone = "Orgrimmar",  x = 79.8, y = 24.1 },
            Alliance = { quest = 5283, npc = "Grumnus Steelshaper", area = 1537, zone = "Ironforge",  x = 50.0, y = 42.8 },
            items = {
                { id = 7937, need = 4, name = "Ornate Mithril Helm" },
                { id = 7936, need = 2, name = "Ornate Mithril Boots" },
                { id = 7935, need = 1, name = "Ornate Mithril Breastplate" },
            },
            note = "Requires the Mithril Order quest chain in Booty Bay / Stranglethorn Vale & Gadgetzan first to learn Ornate Mithril plans.",
        },
        {
            spellID = 9787, name = "Weaponsmith", short = "Weaponsmith",
            reqSkill = 200, reqLevel = 40,
            summary = "Epic crafted weapons & unlocks Master Axesmith, Hammersmith, or Swordsmith at 250.",
            Horde    = { quest = 5302, npc = "Borgosh Corebender",  area = 1637, zone = "Orgrimmar",  x = 79.4, y = 23.7 },
            Alliance = { quest = 5284, npc = "Ironus Coldsteel",    area = 1537, zone = "Ironforge",  x = 50.3, y = 43.6 },
            items = {
                { id = 3853, need = 4, name = "Moonsteel Broadsword" },
                { id = 3855, need = 4, name = "Massive Iron Axe" },
                { id = 7941, need = 2, name = "Heavy Mithril Axe" },
                { id = 7945, need = 2, name = "Big Black Mace" },
            },
            note = "Moonsteel Broadsword & Massive Iron Axe plans are sold by vendors in Stranglethorn Vale / Badlands (or AH).",
        },
        {
            spellID = 17041, name = "Master Axesmith", short = "Axesmith",
            reqSkill = 250, reqLevel = 50, parentSpec = 9787,
            summary = "Arcanite Reaper, Nightfall, Annihilator, Dawn's Edge, Dark Iron Destroyer.",
            Shared = { quest = 5306, npc = "Kilram", area = 618, zone = "Winterspring (Everlook)", x = 61.3, y = 37.1 },
            items = { { id = 13352, need = 1, name = "Vosh'gajin's Snakestone" } },
            note = "Requires Weaponsmith first. Kill Shadow Hunter Vosh'gajin in Lower Blackrock Spire for the Snakestone.",
        },
        {
            spellID = 17040, name = "Master Hammersmith", short = "Hammersmith",
            reqSkill = 250, reqLevel = 50, parentSpec = 9787,
            summary = "Persuader, Masterwork Stormhammer, Ebon Hand, Enchanted Thorium Hammer, Hammer of the Titans.",
            Shared = { quest = 5305, npc = "Lilith the Lithe", area = 618, zone = "Winterspring (Everlook)", x = 61.3, y = 37.1 },
            items = { { id = 13351, need = 1, name = "Crimson Hammersmith's Apron" } },
            note = "Requires Weaponsmith first. Summon and kill the Crimson Hammersmith in Stratholme Live.",
        },
        {
            spellID = 17039, name = "Master Swordsmith", short = "Swordsmith",
            reqSkill = 250, reqLevel = 50, parentSpec = 9787,
            summary = "Sageblade, Blackguard, Arcanite Champion, Frostguard, Corruption, Blazing Rapier.",
            Shared = { quest = 5307, npc = "Seril Scourgebane", area = 618, zone = "Winterspring (Everlook)", x = 61.3, y = 37.2 },
            items = { { id = 13350, need = 1, name = "Insignia of the Black Guard" } },
            note = "Requires Weaponsmith first. Summon and kill the Black Guard Swordsmith in Stratholme Undead.",
        },
    },
    -- Engineering (202)
    [202] = {
        {
            spellID = 20219, name = "Gnomish Engineering", short = "Gnomish",
            reqSkill = 200, reqLevel = 30,
            summary = "Utility & PvP trinkets: Gnomish Death Ray, Battle Chicken, Net-o-Matic, Shrink Ray, Mind Control Cap, World Enlarger.",
            Horde    = { quest = 3643, npc = "Oglethorpe Obnoticus", area = 33,   zone = "Stranglethorn Vale (Booty Bay)", x = 28.4, y = 76.3 },
            Alliance = { quest = 3641, npc = "Tinkmaster Overspark", area = 1537, zone = "Ironforge",                      x = 69.5, y = 50.3 },
            items = {
                { id = 10559, need = 6, name = "Mithril Tube" },
                { id = 4407,  need = 1, name = "Accurate Scope" },
                { id = 4392,  need = 2, name = "Advanced Target Dummy" },
            },
            note = "Pick up the breadcrumb from Tinkerwiz (Ratchet) or your city Engineering trainer, then turn in Show Your Work.",
        },
        {
            spellID = 20222, name = "Goblin Engineering", short = "Goblin",
            reqSkill = 200, reqLevel = 30,
            summary = "Explosives & speed: Goblin Sapper Charge, Rocket Helmet, Rocket Boots, Dragon Gun, Jumper Cables XL, Dimensional Ripper.",
            Shared = { quest = 3639, npc = "Nixx Sprocketspring", area = 440, zone = "Tanaris (Gadgetzan)", x = 52.5, y = 27.3 },
            items = {
                { id = 4394,  need = 20, name = "Big Iron Bomb" },
                { id = 10507, need = 20, name = "Solid Dynamite" },
                { id = 4384,  need = 5,  name = "Explosive Sheep" },
            },
            note = "Pick up the breadcrumb from Tinkerwiz (Ratchet) or your city Engineering trainer, then turn in Show Your Work in Gadgetzan.",
        },
    },
}

local SPEC_BY_SPELL = {}
for _, list in pairs(C.SPECS) do
    for _, sp in ipairs(list) do SPEC_BY_SPELL[sp.spellID] = sp end
end

function C.SpecInfo(spellID) return spellID and SPEC_BY_SPELL[spellID] or nil end
function C.SpecName(spellID) local s = spellID and SPEC_BY_SPELL[spellID]; return s and s.short or nil end

function C.HasSpec(spellID)
    if not spellID then return false end
    if IsPlayerSpell then
        local ok, yes = pcall(IsPlayerSpell, spellID)
        if ok and yes then return true end
    end
    if IsSpellKnown then
        local ok, yes = pcall(IsSpellKnown, spellID)
        if ok and yes then return true end
    end
    return false
end

function C.Specializations(prof)
    local list = prof and C.SPECS[prof.id]
    if not list then return {} end
    local faction = (UnitFactionGroup and UnitFactionGroup("player")) or "Horde"
    local pLevel = (UnitLevel and UnitLevel("player")) or 60
    local bags, bank = C.Inventory()
    local out = {}
    for _, sp in ipairs(list) do
        local loc = sp[faction] or sp.Shared or sp.Horde or sp.Alliance
        local known = C.HasSpec(sp.spellID)
        local items, missing = {}, {}
        for _, it in ipairs(sp.items or {}) do
            local have = (bags[it.id] or 0) + (bank[it.id] or 0)
            local row = { id = it.id, name = it.name, need = it.need, have = have, ok = have >= it.need }
            items[#items + 1] = row
            if have < it.need then missing[#missing + 1] = row end
        end
        out[#out + 1] = {
            spec = sp, loc = loc, known = known,
            skillOk = (prof.skill or 0) >= sp.reqSkill,
            levelOk = pLevel >= sp.reqLevel,
            parentOk = (not sp.parentSpec) or C.HasSpec(sp.parentSpec),
            items = items, missing = missing,
        }
    end
    return out
end

-- Look up an NPC's zone & coords from optional QuestieDB (or FP.ZONES).
-- Returns (zoneName, areaID, x, y) or nil.
local npcLocCache = {}
-- Spots EZGG's own collector recorded, so they work without QuestieDB: { zone, areaID, x, y }.
local NPC_SPOTS = {
    [264797] = { "Mount Hyjal", 616, 70.9, 51.4 }, -- Aisarra Nightmeadow (Raid Tier 1 patterns)
}
function C.NpcLocation(npcID)
    if not npcID then return nil end
    local spot = NPC_SPOTS[npcID]
    if spot then return spot[1], spot[2], spot[3], spot[4] end
    local cached = npcLocCache[npcID]
    if cached ~= nil then
        if cached == false then return nil end
        return cached[1], cached[2], cached[3], cached[4]
    end
    local Q = _G.LibQuestieDB
    local NPC = Q and Q.Npc
    if not (NPC and NPC.spawns) then
        npcLocCache[npcID] = false
        return nil
    end
    local ok, spawns = pcall(NPC.spawns, npcID)
    if not (ok and type(spawns) == "table") then
        npcLocCache[npcID] = false
        return nil
    end
    local bestArea, bestX, bestY
    for areaID, pts in pairs(spawns) do
        if type(pts) == "table" and pts[1] and type(pts[1]) == "table" and pts[1][1] and pts[1][2] and pts[1][1] > 0 then
            bestArea, bestX, bestY = areaID, pts[1][1], pts[1][2]
            break
        end
    end
    if not bestArea then
        npcLocCache[npcID] = false
        return nil
    end
    local zname
    if FP.ZONES and FP.ZONES[bestArea] then
        zname = FP.ZONES[bestArea][2]
    elseif FP.Merchant and FP.Merchant.MapForArea and C_Map and C_Map.GetMapInfo then
        local uiMap = FP.Merchant.MapForArea(bestArea)
        local info = uiMap and C_Map.GetMapInfo(uiMap)
        if info and info.name then zname = info.name end
    end
    zname = zname or ("Zone " .. tostring(bestArea))
    npcLocCache[npcID] = { zname, bestArea, bestX, bestY }
    return zname, bestArea, bestX, bestY
end

function C.WaypointTo(title, npcName, areaID, x, y, zoneName)
    if not (areaID and x and y) then return false end
    if FP.Trade and FP.Trade.Waypoint then
        FP.Trade.Waypoint(title or "Recipe", npcName or zoneName or "", areaID, x, y, zoneName)
        return true
    end
    FP:Print(string.format("%s: %s (%s %.1f, %.1f)", title or "Recipe", npcName or "", zoneName or "", x, y))
    return true
end

---------------------------------------------------------------------------
-- Live concise item stat & buff summarizer (Cooking foods, elixirs, gear)
-- Parses WoW's live item tooltip (C_TooltipInfo / hidden GameTooltip) and
-- caches per itemID so custom Forever buffs & stats appear automatically!
---------------------------------------------------------------------------
local summaryCache = {}
local sumScanTip

local STAT_ABBR = {
    strength = "Str",
    agility = "Agi",
    stamina = "Sta",
    intellect = "Int",
    spirit = "Spi",
    ["attack power"] = "AP",
    ["melee attack power"] = "AP",
    ["ranged attack power"] = "RAP",
    ["spell power"] = "SP",
    ["spell damage"] = "SP",
    ["spell damage and healing"] = "SP",
    ["damage and healing"] = "SP",
    ["magic damage"] = "SP",
    ["magical damage"] = "SP",
    ["spell healing"] = "Heal",
    ["healing power"] = "Heal",
    ["healing done"] = "Heal",
    ["healing"] = "Heal",
    ["fire spell damage"] = "Fire SP",
    ["fire damage"] = "Fire SP",
    ["frost spell damage"] = "Frost SP",
    ["frost damage"] = "Frost SP",
    ["shadow spell damage"] = "Shadow SP",
    ["shadow damage"] = "Shadow SP",
    ["arcane spell damage"] = "Arcane SP",
    ["arcane damage"] = "Arcane SP",
    ["nature spell damage"] = "Nature SP",
    ["nature damage"] = "Nature SP",
    ["holy spell damage"] = "Holy SP",
    ["holy damage"] = "Holy SP",
    ["fire resistance"] = "FR",
    ["frost resistance"] = "FrR",
    ["nature resistance"] = "NR",
    ["shadow resistance"] = "SR",
    ["arcane resistance"] = "AR",
    ["all resistances"] = "All Res",
    armor = "Armor",
    defense = "Def",
    dodge = "Dodge",
    parry = "Parry",
    ["block value"] = "Blk",
    haste = "Haste",
    ["critical strike"] = "Crit",
    ["spell critical strike"] = "SpCrit",
    hit = "Hit",
    ["spell hit"] = "SpHit",
}

local function addUniqueToken(list, seen, tok)
    if not tok or tok == "" or seen[tok] then return end
    seen[tok] = true
    list[#list + 1] = tok
end

local function resolveStatAbbr(raw)
    if type(raw) ~= "string" then return nil end
    local s = raw:gsub("^%s+", ""):gsub("%s+$", "")
    s = s:gsub("^your%s+", ""):gsub("^all%s+", ""):gsub("^the%s+", "")
    s = s:gsub("[%.,;:]+$", ""):gsub("%s+$", "")
    if s == "" then return nil end
    if STAT_ABBR[s] then return STAT_ABBR[s] end
    if s:find("damage and healing", 1, true) then return "SP" end
    if s:find("ranged attack power", 1, true) then return "RAP" end
    if s:find("attack power", 1, true) then return "AP" end
    if s:find("spell power", 1, true) or s:find("spell damage", 1, true) then return "SP" end
    if s:find("healing done", 1, true) or s:find("healing power", 1, true) then return "Heal" end
    if s:find("armor", 1, true) then return "Armor" end
    if s:find("maximum health", 1, true) or s == "health" then return "HP" end
    if s:find("maximum mana", 1, true) or s == "mana" then return "Mana" end
    return nil
end

-- Pure-Lua parser (also unit-tested offline) turning tooltip lines into a
-- crisp <=3-token stat/buff summary like "+12 Sta, +12 Spi", "+22 SP, +5% XP", "+8 MP5".
function C.ParseItemSummaryLines(lines)
    if type(lines) ~= "table" then return nil end
    local buffs, fallback = {}, nil
    local seen = {}

    for _, raw in ipairs(lines) do
        local txt = type(raw) == "table" and (raw.leftText or raw.text) or (type(raw) == "string" and raw)
        if type(txt) == "string" and txt ~= "" then
            local clean = txt:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            local low = clean:lower()

            -- 1. Base green/white stat lines & "Equip: +28 Attack Power."
            local stripped = low:gsub("^%s*equip:%s*", ""):gsub("%.%s*$", "")
            local val, stat = stripped:match("^%s*%+(%d+)%s+([%a ]+)%s*$")
            if val and stat then
                local abbr = resolveStatAbbr(stat)
                if abbr then addUniqueToken(buffs, seen, "+" .. val .. " " .. abbr) end
            end

            -- 2. Well Fed "gain ..." phrasing (handles Classic & Forever foods):
            --    "gain 22 Spell Damage for 15 min", "gain 12 Stamina and Spirit",
            --    "gain 14 Spell Damage and 10 Spirit for 15 min", "gain up to 22 Spell Damage"
            local gainClause = low:match("gain%s+([^%.]+)")
            if gainClause then
                gainClause = gainClause:gsub("%s+for%s+%d+%s*%a+.*$", "")
                gainClause = gainClause:gsub("%s+for%s+.*$", "")
                local gVal, gs1, gs2 = gainClause:match("^u?p?%s?t?o?%s*%+?(%d+)%s+(%a+)%s+and%s+(%a+)%s*$")
                if gVal and gs1 and gs2 and STAT_ABBR[gs1] and STAT_ABBR[gs2] then
                    addUniqueToken(buffs, seen, "+" .. gVal .. " " .. STAT_ABBR[gs1])
                    addUniqueToken(buffs, seen, "+" .. gVal .. " " .. STAT_ABBR[gs2])
                else
                    local matchedGain = false
                    for num, stRaw in gainClause:gmatch("%+?(%d+)%s+([%a ]+)") do
                        -- Trim trailing "and" when two "N Stat" pairs are joined ("14 spell damage and 10 spirit")
                        stRaw = stRaw:gsub("%s+and%s*$", ""):gsub("^up%s+to%s+", "")
                        local abbr = resolveStatAbbr(stRaw)
                        if abbr then
                            addUniqueToken(buffs, seen, "+" .. num .. " " .. abbr)
                            matchedGain = true
                        end
                    end
                    if not matchedGain then
                        local gv2, gsSingle = gainClause:match("(%d+)%s+([%a ]+)")
                        local abbr = gv2 and resolveStatAbbr(gsSingle)
                        if abbr then addUniqueToken(buffs, seen, "+" .. gv2 .. " " .. abbr) end
                    end
                end
            end

            -- 3. Well Fed / Food / Elixir "increases ..." buffs (supports multiple clauses & "up to"):
            local s1, s2, bothVal = low:match("increas[%a]*%s+y?o?u?r?%s*(%a+)%s+and%s+(%a+)%s+by%s+u?p?%s?t?o?%s*(%d+)")
            if s1 and s2 and bothVal and STAT_ABBR[s1] and STAT_ABBR[s2] then
                addUniqueToken(buffs, seen, "+" .. bothVal .. " " .. STAT_ABBR[s1])
                addUniqueToken(buffs, seen, "+" .. bothVal .. " " .. STAT_ABBR[s2])
            else
                for singleStat, singleVal in low:gmatch("increas[%a]*%s+([%a ]-)%s+by%s+u?p?%s?t?o?%s*(%d+)") do
                    local abbr = resolveStatAbbr(singleStat)
                    if abbr then
                        addUniqueToken(buffs, seen, "+" .. singleVal .. " " .. abbr)
                    end
                end
            end

            -- 4. Spell power / healing "by up to N" & split Heal + Damage phrasing
            local splitHeal, splitDmg = low:match("healing done.-by up to (%d+).-damage done.-by up to (%d+)")
            if splitHeal and splitDmg then
                addUniqueToken(buffs, seen, "+" .. splitHeal .. " Heal")
                addUniqueToken(buffs, seen, "+" .. splitDmg .. " SP")
            else
                local spVal = low:match("damage and healing done by magical spells.-by up to (%d+)")
                    or low:match("spell damage.-by up to (%d+)")
                    or low:match("spell power.-by up to (%d+)")
                if spVal then addUniqueToken(buffs, seen, "+" .. spVal .. " SP") end
                if not spVal then
                    local healVal = low:match("healing done by spells.-by up to (%d+)")
                    if healVal then addUniqueToken(buffs, seen, "+" .. healVal .. " Heal") end
                end
            end

            -- 5. Bonus XP (Forever Well Fed foods like Spotted Yellowtail: "+5% XP")
            local xpPct = low:match("experience gained.-by (%d+)%%")
                or low:match("increases? experience.-by (%d+)%%")
                or low:match("%+(%d+)%%%s*experience")
            if xpPct then addUniqueToken(buffs, seen, "+" .. xpPct .. "% XP") end

            -- 6. MP5 / HP5 regen buffs (Nightfin Soup, Sagefish Delight, Mageblood, Troll's Blood)
            local mp5 = low:match("restores? (%d+) mana per 5") or low:match("restores? (%d+) mana every 5")
                or low:match("(%d+) mana per 5 sec")
            if mp5 then addUniqueToken(buffs, seen, "+" .. mp5 .. " MP5") end
            local hp5 = low:match("restores? (%d+) health per 5") or low:match("restores? (%d+) health every 5")
                or low:match("(%d+) health per 5 sec")
            if hp5 then addUniqueToken(buffs, seen, "+" .. hp5 .. " HP5") end

            -- 7. Crit / Hit / Dodge / Haste / Mount Speed / Defense percentages & ratings
            local crit = low:match("critical strike.-by (%d+)%%")
            if crit then addUniqueToken(buffs, seen, "+" .. crit .. "% Crit") end
            local hit = low:match("chance to hit.-by (%d+)%%")
            if hit then addUniqueToken(buffs, seen, "+" .. hit .. "% Hit") end
            local dodge = low:match("chance to dodge.-by (%d+)%%")
            if dodge then addUniqueToken(buffs, seen, "+" .. dodge .. "% Dodge") end
            local haste = low:match("attack speed by (%d+)%%") or low:match("haste by (%d+)%%")
            if haste then addUniqueToken(buffs, seen, "+" .. haste .. "% Haste") end
            local mspd = low:match("mount[%a]* speed by (%d+)%%")
            if mspd then addUniqueToken(buffs, seen, "+" .. mspd .. "% Mount Spd") end
            local def = low:match("increased defense %+(%d+)")
            if def then addUniqueToken(buffs, seen, "+" .. def .. " Def") end

            -- 8. Protection potions ("absorbs X to Y Fire damage")
            local school = low:match("absorbs %d+ to %d+ (%a+) damage")
            if school then
                addUniqueToken(buffs, seen, school:sub(1, 1):upper() .. school:sub(2) .. " absorb")
            end

            -- 9. Plain restore fallback (used ONLY when no stat/buff line exists!)
            if not fallback then
                local hpMin, hpMax = low:match("restores (%d+) to (%d+) health")
                if hpMin and hpMax then
                    fallback = hpMin .. "-" .. hpMax .. " HP"
                else
                    local hp = low:match("restores (%d+) health")
                    local mn = low:match("restores (%d+) mana")
                    if hp and mn then
                        fallback = hp .. " HP / " .. mn .. " Mana"
                    elseif hp then
                        fallback = hp .. " HP"
                    elseif mn then
                        fallback = mn .. " Mana"
                    end
                end
            end
        end
    end

    if #buffs > 0 then
        local out = {}
        for i = 1, math.min(#buffs, 3) do out[i] = buffs[i] end
        return table.concat(out, ", ")
    end
    return fallback
end

function C.ItemSummary(itemID)
    if not itemID or itemID <= 0 then return nil end
    local cached = summaryCache[itemID]
    if cached ~= nil then
        return cached ~= false and cached or nil
    end
    local lines
    if C_TooltipInfo and C_TooltipInfo.GetItemByID then
        local ok, info = pcall(C_TooltipInfo.GetItemByID, itemID)
        if ok and info and info.lines and #info.lines > 0 then
            lines = info.lines
        end
    elseif CreateFrame and UIParent then
        if not sumScanTip then
            sumScanTip = CreateFrame("GameTooltip", "EZGGStatScanTip", UIParent, "GameTooltipTemplate")
            sumScanTip:SetOwner(UIParent, "ANCHOR_NONE")
        end
        sumScanTip:ClearLines()
        local ok = pcall(sumScanTip.SetItemByID, sumScanTip, itemID)
        if ok and (sumScanTip:NumLines() or 0) > 1 then
            lines = {}
            for i = 1, sumScanTip:NumLines() do
                local fs = _G["EZGGStatScanTipTextLeft" .. i]
                local txt = fs and fs.GetText and fs:GetText()
                if txt then lines[#lines + 1] = txt end
            end
        end
    end
    if not lines or #lines <= 1 then
        if C_Item and C_Item.RequestLoadItemDataByID then
            pcall(C_Item.RequestLoadItemDataByID, itemID)
        end
        return nil
    end
    local res = C.ParseItemSummaryLines(lines)
    summaryCache[itemID] = res or false
    return res
end

---------------------------------------------------------------------------
-- Smart Recipe Set / Family Grouping (Leatherworking, Blacksmithing,
-- Tailoring, Alchemy, Engineering, Enchanting, Cooking + auto Forever sets)
---------------------------------------------------------------------------
local SET_PREFIXES = {
    -- Leatherworking (165)
    [165] = {
        { "Black Dragonscale",  "Black Dragonscale" },
        { "Blue Dragonscale",   "Blue Dragonscale" },
        { "Green Dragonscale",  "Green Dragonscale" },
        { "Red Dragonscale",    "Red Dragonscale" },
        { "Dreamscale",         "Dreamscale" },
        { "Devilsaur",          "Devilsaur" },
        { "Stormshroud",        "Stormshroud" },
        { "Volcanic",           "Volcanic" },
        { "Blood Tiger",        "Blood Tiger" },
        { "Primal Batskin",     "Primal Batskin" },
        { "Corehound",          "Corehound" },
        { "Ironfeather",        "Ironfeather" },
        { "Living ",            "Living" },
        { "Warbear",            "Warbear" },
        { "Frostsaber",         "Frostsaber" },
        { "Chimeric",           "Chimeric" },
        { "Runic Leather",      "Runic Leather" },
        { "Wicked Leather",     "Wicked Leather" },
        { "Heavy Scorpid",      "Heavy Scorpid" },
        { "Tough Scorpid",      "Tough Scorpid" },
        { "Wild Leather",       "Wild Leather" },
        { "Nightscape",         "Nightscape" },
        { "Turtle Scale",       "Turtle Scale" },
        { "Dusky",              "Dusky" },
        { "Shadowskin",         "Shadowskin" },
        { "Barbaric",           "Barbaric" },
        { "Hillman's",          "Hillman's" },
        { "Murloc Scale",       "Murloc Scale" },
        { "Deviate Scale",      "Deviate Scale" },
        { "Black Whelp",        "Black Whelp" },
        { "Green Whelp",        "Green Whelp" },
        { "Red Whelp",          "Red Whelp" },
        { "Guardian",           "Guardian" },
        { "Embossed Leather",   "Embossed Leather" },
        { "Fine Leather",       "Fine Leather" },
        { "Dark Leather",       "Dark Leather" },
        { "Toughened Leather",  "Toughened Leather" },
        { "Handstitched Leather","Handstitched Leather" },
        { "Raptor Hide",        "Raptor Hide" },
        { "Kodo Hide",          "Kodo Hide" },
        { "Polar ",             "Polar" },
        { "Bramblewood",        "Bramblewood" },
        { "Sandstalker",        "Sandstalker" },
        { "Spitfire",           "Spitfire" },
        { "Dreamhide",          "Dreamhide" },
        { "Chromatic",          "Chromatic" },
        { "Onyxia Scale",       "Onyxia Scale" },
    },
    -- Blacksmithing (164)
    [164] = {
        { "Imperial Plate",     "Imperial Plate" },
        { "Enchanted Thorium",  "Enchanted Thorium" },
        { "Dark Iron",          "Dark Iron" },
        { "Thorium",            "Thorium" },
        { "Radiant",            "Radiant" },
        { "Truesilver",         "Truesilver" },
        { "Ornate Mithril",     "Ornate Mithril" },
        { "Heavy Mithril",      "Heavy Mithril" },
        { "Mithril",            "Mithril" },
        { "Green Iron",         "Green Iron" },
        { "Golden Scale",       "Golden Scale" },
        { "Polished Steel",     "Polished Steel" },
        { "Steel ",             "Steel" },
        { "Silvered Bronze",    "Silvered Bronze" },
        { "Rough Bronze",       "Rough Bronze" },
        { "Runed Copper",       "Runed Copper" },
        { "Rough Copper",       "Rough Copper" },
        { "Bloodsoul",          "Bloodsoul" },
        { "Darksoul",           "Darksoul" },
        { "Icebane",            "Icebane" },
        { "Fiery Plate",        "Fiery Plate" },
        { "Veteran's",          "Veteran's (Favor)" },
        { "Guard's",            "Guard's (Favor)" },
        { "Protector's",        "Protector's (Favor)" },
        { "Acolyte's",          "Acolyte's (Favor)" },
        { "Crusader's",         "Crusader's (Favor)" },
        { "Officer's",          "Officer's (Favor)" },
        { "Sentinel's",         "Sentinel's (Favor)" },
        { "Warder's",           "Warder's (Favor)" },
        { "Prefect's",          "Prefect's (Favor)" },
        { "Justicar's",         "Justicar's (Favor)" },
    },
    -- Tailoring (197)
    [197] = {
        { "Bloodvine",          "Bloodvine" },
        { "Flarecore",          "Flarecore" },
        { "Felcloth",           "Felcloth" },
        { "Mooncloth",          "Mooncloth" },
        { "Dreamweave",         "Dreamweave" },
        { "Shadoweave",         "Shadoweave" },
        { "Ghostweave",         "Ghostweave" },
        { "Frostweave",         "Frostweave" },
        { "Cindercloth",        "Cindercloth" },
        { "Wizardweave",        "Wizardweave" },
        { "Black Mageweave",    "Black Mageweave" },
        { "Red Mageweave",      "Red Mageweave" },
        { "White Bandit",       "White Bandit" },
        { "Crimson Silk",       "Crimson Silk" },
        { "Azure Silk",         "Azure Silk" },
        { "Earthen Silk",       "Earthen Silk" },
        { "Runecloth",          "Runecloth" },
        { "Mageweave",          "Mageweave" },
        { "Admiral's",          "Admiral's" },
        { "Glacial",            "Glacial" },
        { "Sylvan",             "Sylvan" },
        { "Gaea's",             "Gaea's" },
        { "Cenarion",           "Cenarion" },
        { "Tuxedo",             "Tuxedo & Formal" },
    },
}

local SLOT_SUFFIXES = {
    "breastplate", "chestpiece", "chestguard", "leggings", "legplates", "legguards",
    "gauntlets", "shoulders", "spaulders", "pauldrons", "waistguard", "wristguards",
    "headband", "headpiece", "headgear", "bracers", "bindings", "hauberk", "harness",
    "sabatons", "greaves", "trousers", "sandals", "slippers", "mantle", "gloves",
    "girdle", "tunic", "armor", "boots", "pants", "shoes", "cloak", "helm", "hood",
    "cowl", "crown", "mask", "vest", "robe", "robes", "belt", "sash", "cape", "woolies",
    "jerkin", "cuirass", "kilt", "shorts", "gloves", "hat", "cap", "wraps",
}

local function extractDynamicSetPrefix(name)
    if type(name) ~= "string" then return nil end
    local low = name:lower()
    for _, suf in ipairs(SLOT_SUFFIXES) do
        local pat = "^(.+)%s+" .. suf .. "$"
        local prefix = low:match(pat)
        if prefix and #prefix >= 4 and not prefix:find(" of ", 1, true) then
            -- Recover original capitalization from `name`
            return name:sub(1, #prefix):gsub("%s+$", "")
        end
    end
    return nil
end

local function classifyUtilityOrCategory(profID, name, summary)
    local low = (name or ""):lower()
    local sum = (summary or ""):lower()

    if profID == 185 then -- Cooking: group by buff role!
        local padded = " " .. sum .. " "
        local function hasTok(w) return padded:match("[^%a]" .. w .. "[^%a]") ~= nil end
        if hasTok("sp") or hasTok("heal") or hasTok("mp5") or hasTok("int") then
            return "Spell Power & Caster Food", 1
        elseif hasTok("agi") or hasTok("str") or hasTok("ap") or hasTok("rap") or hasTok("crit") or hasTok("haste") then
            return "Melee & Hunter Stat Food", 2
        elseif hasTok("sta") or hasTok("spi") then
            return "Stamina & Spirit Food", 3
        elseif hasTok("xp") or hasTok("fr") or hasTok("nr") or low:find("deviate", 1, true) or low:find("thistle tea", 1, true) or low:find("dragonbreath", 1, true) then
            return "Special & Utility Food", 4
        else
            return "Standard Food & Drinks", 5
        end
    elseif profID == 171 then -- Alchemy
        if low:find("^flask of ") then return "Flasks", 1 end
        if low:find("^transmute:") then return "Transmutes", 2 end
        if low:find("protection potion", 1, true) then return "Protection Potions", 3 end
        if low:find("elixir", 1, true) then return "Elixirs", 4 end
        if low:find("healing potion", 1, true) or low:find("mana potion", 1, true) or low:find("rejuvenation potion", 1, true) then
            return "Healing & Mana Potions", 5
        end
        if low:find("oil", 1, true) then return "Oils", 6 end
        if low:find("potion", 1, true) then return "Combat & Utility Potions", 7 end
        return "Other Alchemy", 9
    elseif profID == 333 then -- Enchanting
        if low:find("2h weapon", 1, true) then return "2H Weapon Enchants", 1 end
        if low:find("weapon", 1, true) then return "Weapon Enchants", 2 end
        if low:find("chest", 1, true) then return "Chest Enchants", 3 end
        if low:find("bracer", 1, true) then return "Bracer Enchants", 4 end
        if low:find("gloves", 1, true) then return "Gloves Enchants", 5 end
        if low:find("boots", 1, true) then return "Boots Enchants", 6 end
        if low:find("cloak", 1, true) then return "Cloak Enchants", 7 end
        if low:find("shield", 1, true) then return "Shield Enchants", 8 end
        if low:find("rod", 1, true) or low:find("oil", 1, true) or low:find("wand", 1, true) then
            return "Rods, Oils & Wands", 9
        end
        return "Other Enchants", 10
    elseif profID == 202 then -- Engineering
        if low:find("goggles", 1, true) or low:find("lens", 1, true) or low:find("helm", 1, true) or low:find("reflector", 1, true) then
            return "Goggles, Helms & Reflectors", 1
        end
        if low:find("rifle", 1, true) or low:find("blunderbuss", 1, true) or low:find("boomstick", 1, true) or low:find("scope", 1, true) or low:find("shot", 1, true) or low:find("shells", 1, true) or low:find("bullets", 1, true) then
            return "Guns, Scopes & Ammo", 2
        end
        if low:find("bomb", 1, true) or low:find("dynamite", 1, true) or low:find("sapper", 1, true) or low:find("grenade", 1, true) or low:find("mortar", 1, true) or low:find("mine", 1, true) then
            return "Bombs & Explosives", 3
        end
        if low:find("blasting powder", 1, true) or low:find("tube", 1, true) or low:find("trigger", 1, true) or low:find("casing", 1, true) or low:find("bolts", 1, true) or low:find("core", 1, true) or low:find("widget", 1, true) or low:find("gyro", 1, true) or low:find("framework", 1, true) or low:find("modulator", 1, true) then
            return "Parts & Blasting Powder", 5
        end
        return "Gadgets, Trinkets & Gear", 4
    elseif profID == 165 then -- Leatherworking utilities
        if low:find("armor kit", 1, true) then return "Armor Kits", 20 end
        if low:find("quiver", 1, true) or low:find("ammo pouch", 1, true) or low:find("bandolier", 1, true) then
            return "Quivers & Ammo Pouches", 21
        end
        if low:find("cured ", 1, true) or low:find("refined ", 1, true) or low:match("leather$") or low:match("hide$") or low:find("salt shaker", 1, true) then
            return "Cured Hides & Materials", 22
        end
        if low:find("bag", 1, true) or low:find("pouch", 1, true) or low:find("pack", 1, true) then
            return "Bags & Pouches", 23
        end
    elseif profID == 164 then -- Blacksmithing utilities
        if low:find("sharpening stone", 1, true) or low:find("weightstone", 1, true) then
            return "Sharpening & Weightstones", 20
        end
        if low:find("spike", 1, true) or low:find("weapon chain", 1, true) or low:find("spurs", 1, true) or low:find("buckle", 1, true) then
            return "Spikes, Chains & Spurs", 21
        end
        if low:find("skeleton key", 1, true) or low:find(" rod", 1, true) or low:find("inlaid", 1, true) then
            return "Keys & Rods", 22
        end
    elseif profID == 197 then -- Tailoring utilities
        if low:find("^bolt of ") or low == "mooncloth" then return "Bolts & Cloth", 20 end
        if low:find("bag", 1, true) or low:find("pouch", 1, true) or low:find("satchel", 1, true) or low:find("pack", 1, true) then
            return "Bags & Pouches", 21
        end
        if low:find("shirt", 1, true) or low:find("dress", 1, true) or low:find("festive", 1, true) then
            return "Shirts & Outfits", 22
        end
    end
    return nil, nil
end

---------------------------------------------------------------------------
-- Crafted Raid Tier 1 (each item is "Unique-Equipped: Artisan's Tier")
---------------------------------------------------------------------------
C.TIER_ESSENCE = 274030   -- Malleable Essence of Nature: pays for the patterns and goes into every piece
C.TIER_VENDOR = 264797    -- Aisarra Nightmeadow, Mount Hyjal
local TIER_SLOTS = { "Legs", "Hands", "Shoulders", "Feet" }
-- { class, spec or nil, set name, profession, recipe spell of each slot in TIER_SLOTS order }.
-- Sets and classes are from the items themselves; the spec is read off the set bonuses.
local TIER_SETS = {
    { "DRUID",   "Balance",      "Grovekeeper Eclipse",      165, 1292920, 1292921, 1292923, 1292924 },
    { "DRUID",   "Feral",        "Grovekeeper Ferocity",     165, 1292925, 1292926, 1292927, 1292928 },
    { "DRUID",   "Feral Tank",   "Grovekeeper Rage",         165, 1292933, 1292934, 1292935, 1292936 },
    { "DRUID",   "Restoration",  "Grovekeeper Raiment",      165, 1292929, 1292930, 1292931, 1292932 },
    { "HUNTER",  nil,            "Wildstalker Armor",        165, 1292937, 1292938, 1292939, 1292940 },
    { "MAGE",    nil,            "Manaflare Regalia",        197, 1292941, 1292942, 1292943, 1292944 },
    { "PALADIN", "Holy",         "Justice Armor",            164, 1292949, 1292950, 1292951, 1292952 },
    { "PALADIN", "Protection",   "Justice Battleplate",      164, 1292953, 1292954, 1292955, 1292956 },
    { "PALADIN", "Retribution",  "Justice Battlegear",       164, 1292945, 1292946, 1292947, 1292948 },
    { "PRIEST",  "Healing",      "Vestments of Conviction",  197, 1292961, 1292962, 1292963, 1292964 },
    { "PRIEST",  "Shadow",       "Raiments of Conviction",   197, 1292957, 1292958, 1292959, 1292960 },
    { "ROGUE",   nil,            "Grimstitch Armor",         165, 1292965, 1292966, 1292967, 1292968 },
    { "SHAMAN",  "Elemental",    "The Spiritcaller's Storm", 165, 1299914, 1299915, 1299916, 1299917 },
    { "SHAMAN",  "Enhancement",  "The Spiritcaller's Rage",  165, 1292969, 1292970, 1292971, 1292972 },
    { "SHAMAN",  "Restoration",  "The Spiritcaller",         165, 1292973, 1292974, 1292975, 1292976 },
    { "WARLOCK", nil,            "Demonheart Raiment",       197, 1292977, 1292978, 1292979, 1292980 },
    { "WARRIOR", "Arms & Fury",  "Battlegear of Glory",      164, 1292981, 1292982, 1292983, 1292984 },
    { "WARRIOR", "Protection",   "Battleplate of Glory",     164, 1292985, 1292986, 1292987, 1292988 },
}
local tierBySpell, tierProfs = {}, {}
for rank, s in ipairs(TIER_SETS) do
    local class = s[1]:sub(1, 1) .. s[1]:sub(2):lower()
    local title = "Raid Tier 1 · " .. class .. (s[2] and (" · " .. s[2]) or "")
    tierProfs[s[4]] = true
    for i, slot in ipairs(TIER_SLOTS) do
        tierBySpell[s[4 + i]] = {
            class = s[1], prof = s[4], set = s[3], slot = slot, slotIndex = i, rank = rank, title = title,
            words = ("raid tier 1 tier1 t1 crafted tier set " .. class .. " " .. (s[2] or "") .. " " .. s[3] .. " " .. slot):lower(),
        }
    end
end

-- The tier piece a recipe makes: { class, prof, set, slot, slotIndex, rank, title, words }, or nil.
function C.TierInfo(spellID) return spellID and tierBySpell[spellID] or nil end
function C.HasTierRecipes(profID) return tierProfs[profID] == true end

-- Who may learn what: legs first, then one more slot of your choice with each later quest
-- from the pattern vendor. The quest texts say the slots you pass over come later.
-- "likely": the standing is from one guide or the quest's name, not confirmed in game.
C.TIER_FACTION = 2765   -- Guardians of Hyjal
C.TIER_STEPS = {
    { quest = 96344, name = "Friendly Advice",        repName = "Friendly" },   -- legs
    { quest = 96366, name = "Honorable Mentions",     repName = "Honored" },    -- pick one of three
    { quest = 96367, name = "A Crafter's Reverence",  repName = "likely Revered" },    -- pick one of the two left
    { quest = 96368, name = "Exalted At Last",        repName = "likely Exalted" },    -- the last one
}

local function questDone(id)
    local fn = (C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted) or IsQuestFlaggedCompleted
    if not fn then return false end
    local ok, yes = pcall(fn, id)
    if not ok or (issecretvalue and issecretvalue(yes)) then return false end
    return yes and true or false
end

local function factionStanding(id)
    local standing
    if C_Reputation and C_Reputation.GetFactionDataByID then
        local ok, d = pcall(C_Reputation.GetFactionDataByID, id)
        standing = ok and type(d) == "table" and d.reaction
    elseif GetFactionInfoByID then
        local ok, _, _, s = pcall(GetFactionInfoByID, id)
        standing = ok and s
    end
    if issecretvalue and issecretvalue(standing) then return nil end
    return type(standing) == "number" and standing or nil
end

-- What this character may learn: { standing, slots = { [slot] = { state, step } } }.
-- state is "open", "locked" (step = what opens it next) or "pick" (a slot was picked, but no
-- pattern learned yet shows which one; the game doesn't tell addons).
function C.TierUnlocks()
    local steps = C.TIER_STEPS
    local knows, opened, picks = {}, 0, 0
    for spellID, t in pairs(tierBySpell) do
        if not knows[t.slot] and C.IsLearned(t.prof, spellID) then
            knows[t.slot] = true
            if t.slot ~= "Legs" then opened = opened + 1 end
        end
    end
    for i = 2, #steps do
        if questDone(steps[i].quest) then picks = picks + 1 end
    end
    if picks < opened then picks = opened end
    local out = { standing = factionStanding(C.TIER_FACTION), slots = {} }
    for _, slot in ipairs(TIER_SLOTS) do
        local s = { state = "open" }
        if slot == "Legs" then
            if not knows.Legs and picks == 0 and not questDone(steps[1].quest) then s.state, s.step = "locked", steps[1] end
        elseif not knows[slot] and picks < 3 then
            s.state, s.step = picks > opened and "pick" or "locked", steps[picks + 2]
        end
        out.slots[slot] = s
    end
    return out
end

-- Other gear made with the raid essence. Reagents are { [itemID] = n }, or a list of { id = } from Profit.
function C.IsRaidCraft(e)
    if not e or tierBySpell[e.id] or not e.reagents then return false end
    if e.reagents[C.TIER_ESSENCE] then return true end
    for _, rg in ipairs(e.reagents) do
        if type(rg) == "table" and rg.id == C.TIER_ESSENCE then return true end
    end
    return false
end

-- Extra search words for a recipe ("tier 1 druid legs"), "" when it has none.
function C.RaidWords(e)
    local t = e and tierBySpell[e.id]
    if t then return t.words end
    return C.IsRaidCraft(e) and "raid craft" or ""
end

-- Group a list of recipe entries into ordered `{ name, items, maxReq, order }` sets.
function C.GroupRecipesBySet(profID, list)
    local prefixes = SET_PREFIXES[profID]
    local firstPass = {} -- [idx] = { setName, order }
    local dynCounts = {} -- [prefix] = count (for automatic detection of Forever custom sets)
    local dynName = {}

    local _, myClass
    if UnitClass then _, myClass = UnitClass("player") end

    for i, e in ipairs(list) do
        local name = e.name or ""
        local matched, ord
        -- 0. Raid Tier 1 first, your own class at the very top, then the other raid crafts
        local tier = C.TierInfo(e.id)
        if tier then
            matched, ord = tier.title, (tier.class == myClass and -2 or -1) + tier.rank / 100
        elseif C.IsRaidCraft(e) then
            matched, ord = "Raid Crafts (Malleable Essence of Nature)", 0
        end
        -- 1. Check explicit iconic sets (longest-prefix ordered)
        if not matched and prefixes then
            local low = name:lower()
            for _, p in ipairs(prefixes) do
                if low:find(p[1]:lower(), 1, true) == 1 then
                    matched, ord = p[2], 1
                    break
                end
            end
        end
        -- 2. Check utility / profession-role categories
        if not matched then
            local sum = e._statSummary or (e.craftedItemId and C.ItemSummary and C.ItemSummary(e.craftedItemId)) or ""
            matched, ord = classifyUtilityOrCategory(profID, name, sum)
        end
        -- 3. Dynamic prefix candidate for armor sets (auto-catches brand-new Forever sets!)
        if not matched and (profID == 165 or profID == 164 or profID == 197) then
            local dyn = extractDynamicSetPrefix(name)
            if dyn then
                local k = dyn:lower()
                dynCounts[k] = (dynCounts[k] or 0) + 1
                dynName[k] = dynName[k] or dyn
                firstPass[i] = { dynKey = k }
            end
        elseif matched then
            firstPass[i] = { name = matched, order = ord or 1 }
        end
    end

    local groupsMap = {}
    local groups = {}
    local function addToGroup(gName, ord, e)
        local g = groupsMap[gName]
        if not g then
            g = { name = gName, items = {}, maxReq = 0, order = ord or 1, known = 0 }
            groupsMap[gName] = g
            groups[#groups + 1] = g
        end
        g.items[#g.items + 1] = e
        if (e.req or 0) > g.maxReq then g.maxReq = e.req or 0 end
        if e.learned then g.known = g.known + 1 end
    end

    for i, e in ipairs(list) do
        local fp = firstPass[i]
        if fp and fp.name then
            addToGroup(fp.name, fp.order, e)
        elseif fp and fp.dynKey and (dynCounts[fp.dynKey] or 0) >= 2 then
            addToGroup(dynName[fp.dynKey], 1, e)
        else
            addToGroup("Other Recipes", 99, e)
        end
    end

    table.sort(groups, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        if a.maxReq ~= b.maxReq then return a.maxReq > b.maxReq end
        return a.name < b.name
    end)
    for _, g in ipairs(groups) do
        table.sort(g.items, function(a, b)
            if (a.req or 0) ~= (b.req or 0) then return (a.req or 0) < (b.req or 0) end
            local ta, tb = C.TierInfo(a.id), C.TierInfo(b.id)
            if ta and tb and ta.slotIndex ~= tb.slotIndex then return ta.slotIndex < tb.slotIndex end
            return (a.name or "") < (b.name or "")
        end)
    end
    return groups
end
