-- EZGG: craft profits. What each recipe you know earns at current Auction House prices.
-- Recipes come from your own profession window (saved every time it opens), so this
-- works without any other addon. ProfessionDB, when it's installed, fills in professions
-- you haven't opened since updating. Vendor prices are remembered from vendor windows.
local _, FP = ...
local P = {}
FP.Profit = P

P.AH_CUT = 0.05      -- fallback; the Market knows the real cut (5% faction AH, 15% neutral)
P.FEW_LISTED = 3     -- at or below this many on the AH, warn that it may sell slowly

---------------------------------------------------------------------------
-- Your recipe book, read from the profession window
-- FP.db.recipeBook[profID] = { name, t, r = { [recipeID] = { n, i, y, g = { [itemID] = n } } } }
---------------------------------------------------------------------------
local fullRead = {}   -- profID -> true once every known recipe was read this session

local function readSchematic(T, id)
    local ok, s = pcall(T.GetRecipeSchematic, id, false)
    if not (ok and type(s) == "table") then return nil end
    local reagents, any = {}, false
    for _, slot in ipairs(s.reagentSlotSchematics or {}) do
        local rg = slot.reagents and slot.reagents[1]
        if rg and rg.itemID and slot.required ~= false then
            reagents[rg.itemID] = (reagents[rg.itemID] or 0) + (slot.quantityRequired or 1)
            any = true
        end
    end
    local lo = math.max(1, s.quantityMin or 1)
    local hi = math.max(lo, s.quantityMax or lo)
    return { i = (s.outputItemID and s.outputItemID > 0) and s.outputItemID or nil,
             y = (lo + hi) / 2, g = any and reagents or nil }
end

-- Called when a profession window opens (Crafting.lua). The first time each session it
-- re-reads every known recipe (so unlearned or changed ones drop out); after that only
-- new ones. Returns how many recipes were read.
function P.CaptureRecipes(profID, profName, ids)
    local T = C_TradeSkillUI
    if not (profID and ids and T and T.GetRecipeInfo and T.GetRecipeSchematic) then return 0 end
    FP.db.recipeBook = FP.db.recipeBook or {}
    local old = FP.db.recipeBook[profID]
    local full = not fullRead[profID]
    local book = { name = profName or (old and old.name), r = (not full and old and old.r) or {} }
    local n = 0
    for _, id in ipairs(ids) do
        local info = T.GetRecipeInfo(id)
        if info and info.learned and (full or not book.r[id]) then
            local s = readSchematic(T, id)
            if s and s.g then
                s.n = info.name
                book.r[id] = s
                n = n + 1
            end
        end
    end
    if full and n == 0 and old then return 0 end   -- the window wasn't ready: keep what we had
    fullRead[profID] = true
    book.t = (time and time()) or 0
    FP.db.recipeBook[profID] = book
    return n
end

function P.HasBook(profID)
    local b = FP.db.recipeBook and FP.db.recipeBook[profID]
    return b ~= nil and next(b.r or {}) ~= nil
end

-- Every known recipe that makes an item: { [recipeID] = { name, item, yield, reagents } }.
-- Second return: whether any recipe data was found at all.
function P.Recipes(profID)
    local out, any = {}, false
    local book = FP.db.recipeBook and FP.db.recipeBook[profID]
    for id, r in pairs(book and book.r or {}) do
        any = true
        if r.i and r.g then
            out[id] = { name = r.n, item = r.i, yield = r.y or 1, reagents = r.g }
        end
    end
    -- Optional: ProfessionDB, only for recipes the profession window hasn't shown us.
    local C = FP.Crafting
    local lib = C and C.Lib and C.Lib()
    if lib and lib.GetRecipes then
        for id, r in pairs(lib:GetRecipes(profID) or {}) do
            if not out[id] and r.craftedItemId and r.reagents and next(r.reagents)
                    and not (lib.IsHiddenRecipe and lib:IsHiddenRecipe(id)) and C.IsLearned(profID, id) then
                any = true
                out[id] = { name = r.name, item = r.craftedItemId, yield = r.yield or 1, reagents = r.reagents }
            end
        end
    end
    return out, any
end

---------------------------------------------------------------------------
-- Vendor prices, remembered from every vendor window (account-wide)
---------------------------------------------------------------------------
local function vendorDB()
    EZGGMarketDB = EZGGMarketDB or {}
    EZGGMarketDB.vendor = EZGGMarketDB.vendor or {}
    return EZGGMarketDB.vendor
end

local function merchantRow(i)
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local ok, info = pcall(C_MerchantFrame.GetItemInfo, i)
        if ok and type(info) == "table" then
            return info.price, info.stackCount, info.numAvailable, info.hasExtendedCost
        end
    end
    if GetMerchantItemInfo then
        local _, _, price, stack, avail, _, _, ext = GetMerchantItemInfo(i)
        return price, stack, avail, ext
    end
end

local function merchantItemID(i)
    if GetMerchantItemID then
        local id = GetMerchantItemID(i)
        if id then return id end
    end
    local link = GetMerchantItemLink and GetMerchantItemLink(i)
    return link and tonumber(link:match("item:(%d+)"))
end

-- Only unlimited stock bought for gold counts: a vendor with 1 Rugged Leather in limited
-- supply doesn't make leather a vendor item.
function P.RecordMerchant()
    local n = GetMerchantNumItems and GetMerchantNumItems() or 0
    if n <= 0 then return 0 end
    local db, saved = vendorDB(), 0
    for i = 1, n do
        local price, stack, avail, ext = merchantRow(i)
        local id = merchantItemID(i)
        if id and price and price > 0 and not ext and (avail == nil or avail < 0) then
            local unit = price / math.max(1, stack or 1)
            if not db[id] or unit < db[id] then db[id] = unit end
            saved = saved + 1
        end
    end
    return saved
end

function P.VendorPrice(itemID) return vendorDB()[itemID] end

---------------------------------------------------------------------------
-- Prices (from the Auction House the Market window shows: your faction's or the neutral one)
---------------------------------------------------------------------------
function P.Cut()
    local M = FP.Market
    return (M and M.AHCut) and M.AHCut() or P.AH_CUT
end

function P.HouseName()
    local M = FP.Market
    return (M and M.HouseName) and M.HouseName() or "AH"
end

local function ahPrice(itemID)
    local M = FP.Market
    if not (M and M.Price) then return nil end
    return M.Price(itemID)   -- price, seen, stale
end

-- What one unit costs you: the cheaper of a vendor and the AH.
-- Returns cost, "vendor" or "ah", stale, and when the AH price was seen.
function P.UnitCost(itemID)
    local vend = vendorDB()[itemID]
    local ah, seen, stale = ahPrice(itemID)
    if vend and (not ah or vend <= ah) then return vend, "vendor", false end
    if ah then return ah, "ah", stale, seen end
    return nil
end

function P.HasPrices()
    local M = FP.Market
    if not (M and M.DB) then return false end
    local rdb = M.DB()
    return next(rdb.items or {}) ~= nil
end

local function vendorSellPrice(itemID)
    if not GetItemInfo then return nil end
    local sell = select(11, GetItemInfo(itemID))
    return (type(sell) == "number" and sell > 0) and sell or nil
end

---------------------------------------------------------------------------
-- One recipe's numbers
---------------------------------------------------------------------------
-- e = { id, name, itemID, yield, reagents = { {id, need, unit, src, stale, have} },
--       cost, priced, sell, revenue, profit, vsRaw, listed, trend, stale, seen,
--       vendorValue, crafts, fromBags,
--       chef = { chance, rank, max, best, base, atMax } when Master Chef applies (cooking) }
local COOKING = 185
function P.Evaluate(id, r, bags, bank, profID)
    bags, bank = bags or {}, bank or {}
    local cut = 1 - P.Cut()
    local e = { id = id, name = r.name, itemID = r.item, yield = r.yield or 1, reagents = {},
                cost = 0, priced = true, matsSale = 0, matsSaleKnown = true }
    for rid, need in pairs(r.reagents or {}) do
        local unit, src, stale, seen = P.UnitCost(rid)
        local have = (bags[rid] or 0) + (type(bank[rid]) == "number" and bank[rid] or 0)
        e.reagents[#e.reagents + 1] = { id = rid, need = need, unit = unit, src = src, stale = stale, seen = seen, have = have }
        if unit then e.cost = e.cost + unit * need else e.priced = false end
        if stale then e.stale = true end
        -- "Farmed the materials" compares with selling them; what you'd buy from a vendor
        -- anyway (thread, vials) counts at its cost instead.
        local ah = ahPrice(rid)
        if src == "vendor" then e.matsSale = e.matsSale + unit * need
        elseif ah then e.matsSale = e.matsSale + ah * need * cut
        else e.matsSaleKnown = false end
    end
    table.sort(e.reagents, function(a, b) return a.id < b.id end)
    e.cost = math.floor(e.cost + 0.5)

    -- Enchants make no item, so there is nothing to sell.
    local sell, seen, stale
    if r.item then sell, seen, stale = ahPrice(r.item) end
    if sell then
        e.sell, e.seen = sell, seen
        e.revenue = math.floor(sell * e.yield * cut + 0.5)
        -- Master Chef (Legacy talent): a chance of one more craft's worth of food.
        local C = FP.Crafting
        if profID == COOKING and C and C.MasterChef then
            local chance, rank, max, best = C.MasterChef()
            if max > 0 then
                local base = e.revenue
                e.revenue = math.floor(sell * e.yield * (1 + chance) * cut + 0.5)
                e.chef = { chance = chance, rank = rank, max = max, best = best, baseRevenue = base,
                           maxRevenue = math.floor(sell * e.yield * (1 + best) * cut + 0.5) }
            end
        end
        if stale then e.stale = true end
        local M = FP.Market
        local a = M and M.Summary and M.Summary(r.item)
        if a then
            e.listed, e.trend, e.days = a.volNow, a.trend, a.days
        end
    end
    local vs = r.item and vendorSellPrice(r.item)
    if vs then e.vendorValue = math.floor(vs * e.yield) end
    if e.revenue and e.priced then
        e.profit = e.revenue - e.cost
        if e.chef then
            e.chef.base = e.chef.baseRevenue - e.cost
            e.chef.atMax = e.chef.maxRevenue - e.cost
        end
    end
    if e.revenue and e.matsSaleKnown then e.vsRaw = e.revenue - math.floor(e.matsSale + 0.5) end

    local C = FP.Crafting
    if C and C.MaxCrafts then e.crafts, e.fromBags = C.MaxCrafts(r.reagents, bags, bank) end
    return e
end

-- "profit", "loss" or "unpriced"
function P.Group(e)
    if not e.profit then return "unpriced" end
    return e.profit > 0 and "profit" or "loss"
end

-- Every known recipe of one profession, best earners first.
-- Returns list, hasRecipeData.
function P.ForProfession(profID)
    local recipes, any = P.Recipes(profID)
    local bags, bank = {}, {}
    local C = FP.Crafting
    if C and C.Inventory then bags, bank = C.Inventory() end
    local list = {}
    for id, r in pairs(recipes) do list[#list + 1] = P.Evaluate(id, r, bags, bank, profID) end
    table.sort(list, function(a, b)
        local pa, pb = a.profit, b.profit
        if (pa ~= nil) ~= (pb ~= nil) then return pa ~= nil end
        if pa and pb and pa ~= pb then return pa > pb end
        return (a.name or "") < (b.name or "")
    end)
    return list, any
end

---------------------------------------------------------------------------
-- Recipes you don't know yet that would make money
---------------------------------------------------------------------------
P.LEARN_AHEAD = 25   -- also list recipes up to this many skill points above yours
P.MAX_PAYBACK = 20   -- leave out recipes that take more crafts than this to pay for themselves

-- The skill a recipe needs (as the planner works it out from LibProfessionDB).
local function requiredSkill(r)
    local diff = r.difficulty
    local req = math.max(r.requiredSkill or 0, diff and diff[1] or 0)
    if not r.requiredSkill and diff and (diff[1] or 0) <= 1 and (diff[2] or 0) > 1 then req = diff[2] end
    return req
end

-- Where and for how much you can learn a recipe. Returns nil when your faction can't get it.
-- { copper = cheapest known gold price or nil, how = "ah"|"vendor"|"trainer"|"quest"|"drop"|"container",
--   who = npc name, npcID, itemID = the recipe item (pattern, plans...), more = other sources,
--   from = { { kind, total, oneMob, sources your faction can use... } }, also when the AH has it }
function P.LearnCost(lib, spellID, mine)
    local L = { more = 0 }
    local oldPatternPrice, oldPatternSeen
    local itemID = lib.GetRecipeItem and lib:GetRecipeItem(spellID) or nil
    L.itemID = itemID
    -- The recipe item from the AH, or from a vendor EZGG saw selling it.
    if itemID then
        local unit, src, stale, seen = P.UnitCost(itemID)
        if stale then oldPatternPrice, oldPatternSeen = unit, seen
        elseif unit then L.copper, L.how = unit, src end
    end
    local sources = FP.RecipeSources(lib, spellID)
    local usable = false
    L.from = {}
    for _, kind in ipairs({ "trainer", "vendor", "quest", "drop", "container" }) do
        local list = sources and sources[kind] or {}
        local mineOnly = { kind = kind, total = list.total or #list, oneMob = list.oneMob }
        for _, s in ipairs(list) do
            if s.faction and s.faction ~= mine then
                mineOnly.total = mineOnly.total - 1
            else
                usable = true
                mineOnly[#mineOnly + 1] = s
                if #mineOnly == 1 then L.from[#L.from + 1] = mineOnly end
                local gold
                for _, part in ipairs(s.cost or {}) do
                    if part.copper then gold = (gold or 0) + part.copper
                    else gold = nil break end   -- costs items or currency: not a plain gold price
                end
                if kind == "vendor" and gold and (not L.copper or gold < L.copper) then
                    L.copper, L.how, L.who, L.npcID = gold, "vendor", s.name, FP.SourceNpc(kind, s)
                elseif not L.how then
                    L.how, L.who, L.npcID = kind, s.name, FP.SourceNpc(kind, s)
                    L.more = math.max(0, (sources[kind].total or #sources[kind]) - 1)
                elseif L.how == kind and not L.who then
                    L.who, L.npcID = s.name, FP.SourceNpc(kind, s)
                end
            end
        end
    end
    -- A past listing can be the only evidence for a tradeable pattern. Prefer
    -- a usable trainer, drop or vendor over an old auction listing.
    if not usable and not L.copper and oldPatternPrice then
        L.copper, L.how, L.stale, L.seen = oldPatternPrice, "ah", true, oldPatternSeen
    end
    if not (usable or L.copper) then return nil end
    return L
end

-- Unlearned recipes with positive estimated profit. Keep dated estimates after fresh ones,
-- up to LEARN_AHEAD skill points above yours (e.req says what each needs).
-- Leaves out never-implemented recipes, other specializations', the other faction's, and
-- items whose price just spiked in one scan (usually a reset, not a real price).
function P.Learnable(prof, bags, bank)
    local C = FP.Crafting
    local lib = C and C.Lib and C.Lib()
    local out = {}
    if not (lib and lib.GetRecipes and prof and prof.id) then return out end
    if not (bags and bank) and C.Inventory then bags, bank = C.Inventory() end
    local mine = UnitFactionGroup and UnitFactionGroup("player") or nil
    local skill = prof.skill or 0
    local M = FP.Market
    for id, r in pairs(lib:GetRecipes(prof.id) or {}) do
        if r.craftedItemId and r.reagents and next(r.reagents)
            and not (lib.IsHiddenRecipe and lib:IsHiddenRecipe(id))
            and not (lib.IsAutoTaughtRecipe and lib:IsAutoTaughtRecipe(id))
            and not (r.requiredSpec and not (C.HasSpec and C.HasSpec(r.requiredSpec)))
            and not C.IsLearned(prof.id, id) then
            local req = requiredSkill(r)
            if req <= skill + P.LEARN_AHEAD then
                local e = P.Evaluate(id, { name = r.name, item = r.craftedItemId, yield = r.yield or 1,
                                           reagents = r.reagents }, bags, bank, prof.id)
                local a = M and M.Summary and M.Summary(r.craftedItemId)
                if e.profit and e.profit > 0 and not (a and a.signal == "SPIKE") then
                    e.learn = P.LearnCost(lib, id, mine)
                    if e.learn then
                        e.stale = e.stale or e.learn.stale
                        e.req, e.needsSkill = req, req > skill
                        if e.learn.copper and e.learn.copper > 0 then
                            e.payback = math.ceil(e.learn.copper / e.profit)
                        end
                        if not (e.payback and e.payback > P.MAX_PAYBACK) then out[#out + 1] = e end
                    end
                end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.needsSkill ~= b.needsSkill then return not a.needsSkill end
        if a.stale ~= b.stale then return not a.stale end
        if a.profit ~= b.profit then return a.profit > b.profit end
        return (a.name or "") < (b.name or "")
    end)
    return out
end

local LEARN_WORD = { ah = "AH", vendor = "Vendor", trainer = "Trainer", quest = "Quest", drop = "Drop", container = "Container" }

-- One short source for a row: "drop: Sneed +18".
local function shortSource(L)
    local list = L.from and L.from[1]
    if not list then return nil end
    for _, s in ipairs(list) do
        if s.name then
            return LEARN_WORD[list.kind]:lower() .. ": " .. s.name
                .. (list.total > 1 and (" +" .. (list.total - 1)) or "")
        end
    end
    return LEARN_WORD[list.kind]:lower()
end

local FROM_WORD = { trainer = "Trainers", vendor = "Vendors", quest = "Quests", drop = "Drops from", container = "Found in" }
local MAX_NAMES = 4

-- Tooltip lines with every way to get the recipe besides the AH, and where.
local function sourceLines(L, T)
    local C = FP.Crafting
    for _, list in ipairs(L.from or {}) do
        local names = {}
        for _, s in ipairs(list) do
            if s.name and #names < MAX_NAMES then
                local npc = FP.SourceNpc(list.kind, s)
                local zone = npc and C and C.NpcLocation and C.NpcLocation(npc) or s.zone
                names[#names + 1] = s.name .. (zone and (" |cff6bb0ff(" .. zone .. ")|r") or "")
            end
        end
        if #names > 0 then
            local more = list.total - #names
            T[#T + 1] = "|cffffd200" .. FROM_WORD[list.kind] .. ":|r " .. table.concat(names, ", ")
                .. (more > 0 and (" and " .. more .. " more") or "")
            if list.oneMob then T[#T + 1] = "|cffc4c9d2Only one monster is on record, so others may drop it too.|r" end
        end
    end
end

-- Where to walk for a recipe: who, zone, areaID, x, y. Dungeon monsters only have a zone.
function P.LearnSpot(L)
    local C = FP.Crafting
    local who, where
    if L.npcID then
        local zn, areaID, x, y = C.NpcLocation(L.npcID)
        if areaID and x and y then return L.who, zn, areaID, x, y end
        who = L.who
    end
    for _, list in ipairs(L.from or {}) do
        for _, s in ipairs(list) do
            local npc = FP.SourceNpc(list.kind, s)
            if npc then
                local zn, areaID, x, y = C.NpcLocation(npc)
                if areaID and x and y then return s.name, zn, areaID, x, y end
            end
            if s.name and s.zone and not where then who, where = s.name, s.zone end
            who = who or s.name
        end
    end
    return who, where
end

-- "Learn: AH 1g 20s or drop: Sneed +18 · pays back in 3" for a row.
function P.LearnText(e)
    local L = e.learn
    if not L then return "" end
    local parts = {}
    local where = LEARN_WORD[L.how] or "?"
    if L.copper then
        local other = L.how == "ah" and shortSource(L)
        parts[1] = "|cff8fd8ffLearn: " .. where .. " " .. P.Gold(L.copper) .. (other and (" or " .. other) or "") .. "|r"
    else
        parts[1] = "|cff8fd8ffLearn: " .. where .. (L.who and (" " .. L.who) or "") .. "|r"
    end
    if e.stale then
        table.insert(parts, 1, "|cffffb84dOld prices|r")
    elseif e.payback then
        parts[#parts + 1] = e.payback <= 1 and "pays back in 1 craft" or ("pays back in " .. e.payback .. " crafts")
    end
    if e.needsSkill then parts[#parts + 1] = "|cffffb84dneeds " .. e.req .. "|r" end
    return table.concat(parts, " · ")
end

local function priceAge(seen)
    return seen and FP.Market and FP.Market.FormatAge and FP.Market.FormatAge(seen) or nil
end

-- The extra tooltip lines on how to learn it.
function P.LearnTip(e)
    local L = e.learn
    if not L then return "" end
    local T = {}
    local where
    if L.stale then
        local age = priceAge(L.seen)
        where = P.ItemName(L.itemID) .. " was listed for " .. P.Gold(L.copper) .. (age and (" " .. age) or "")
    elseif L.how == "ah" then where = "Buy " .. P.ItemName(L.itemID) .. " on the AH for " .. P.Gold(L.copper)
    elseif L.how == "vendor" then
        where = "Buy it from a vendor" .. (L.who and (" (" .. L.who .. ")") or "")
            .. (L.copper and (" for " .. P.Gold(L.copper)) or "")
            .. ". Some vendors only sell recipes once you have enough reputation with them"
    elseif L.how == "trainer" then where = "Learn it from a trainer" .. (L.who and (" (" .. L.who .. ")") or "")
    elseif L.how == "quest" then where = "A quest reward" .. (L.who and (" (from " .. L.who .. ")") or "")
    elseif L.how == "drop" then
        where = "It's a drop"
            .. (L.itemID and ". Farm it, or look for " .. P.ItemName(L.itemID) .. " on the AH" or "")
    else where = "From " .. (L.who or "a container") end
    T[#T + 1] = "|cff8fd8ffYou don't know this recipe yet.|r " .. where .. "."
    sourceLines(L, T)
    if e.needsSkill then T[#T + 1] = "|cffffb84dNeeds " .. e.req .. " skill.|r" end
    if e.stale then
        T[#T + 1] = "|cffffb84dEstimated from older prices. Check the recipe, materials and finished item before buying.|r"
    elseif e.payback then
        T[#T + 1] = string.format("Learning it pays for itself after %d craft%s at today's prices.", e.payback, e.payback == 1 and "" or "s")
    end
    T[#T + 1] = " "
    return table.concat(T, "\n") .. "\n"
end

---------------------------------------------------------------------------
-- Words
---------------------------------------------------------------------------
function P.FormatSigned(copper)
    copper = math.floor((copper or 0) + 0.5)
    if copper == 0 then return "|cffc4c9d20|r" end
    local M = FP.Market
    local g = (M and M.FormatGold) and M.FormatGold(math.abs(copper)) or tostring(math.abs(copper))
    return (copper > 0 and "|cff40e080+|r" or "|cffff6060-|r") .. g
end

local function gold(c)
    local M = FP.Market
    return (M and M.FormatGold) and M.FormatGold(math.floor((c or 0) + 0.5)) or tostring(c)
end
P.Gold = gold

local function name(id)
    local n = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or (GetItemInfo and GetItemInfo(id))
    if not n and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    return n or ("item " .. id)
end
P.ItemName = name

local TREND_WORD = { UP = "|cff40e080Rising|r", DOWN = "|cffff8a5cFalling|r" }
function P.TrendWord(t) return TREND_WORD[t] end

-- Compare a whole craft at the current vendor/AH minimum with that same
-- basket at the usual AH prices. Never treat an unobserved price as zero.
function P.MaterialPrices(e)
    local M = FP.Market
    local rows, usual, complete, comparisons = {}, 0, true, 0
    for _, rg in ipairs(e.reagents) do
        local a = M.Summary(rg.id)
        local ah, _, old = M.Price(rg.id)
        local vendor = P.VendorPrice(rg.id)
        local move
        if ah and not old then move = M.MaterialMove(a) end
        local parts = {}
        if ah then
            parts[1] = "AH " .. gold(ah)
            if move then
                local amount = move > 0 and ("+" .. move .. "%") or (move .. "%")
                local color = move > 0 and "|cffffb84d" or move < 0 and "|cff33f29e" or "|cff9aa4b4"
                parts[#parts+1] = color .. amount .. "|r vs " .. gold(a.baseline)
                if a.signal == "SPIKE" then parts[#parts+1] = "|cffffb84dPossible spike|r" end
            else
                parts[#parts+1] = old and "|cffffb84dOld price|r" or "No recent comparison"
            end
        else
            parts[1] = "No recent AH price"
        end
        if vendor then parts[#parts+1] = "Vendor " .. gold(vendor) end
        if move then
            usual = usual + math.min(a.baseline, vendor or a.baseline) * rg.need
            comparisons = comparisons + 1
        elseif vendor and not ah then
            usual = usual + vendor * rg.need
        else
            complete = false
        end
        rows[#rows+1] = {
            id = rg.id, need = rg.need, move = move, history = a ~= nil,
            name = a and a.name or name(rg.id), detail = table.concat(parts, "  ·  "),
            cost = rg.unit and gold(rg.unit * rg.need) or "?",
        }
    end
    local delta
    if complete and comparisons > 0 and e.priced then delta = e.cost - math.floor(usual + 0.5) end
    return rows, delta
end

-- The short summary on a row.
function P.RowText(e)
    if not e.sell then
        if e.vendorValue then
            return "|cffc4c9d2Not on the AH · Vendor pays|r " .. gold(e.vendorValue)
        end
        return "|cffc4c9d2Not seen on the AH yet|r"
    end
    local parts = { (e.stale and "Last seen " or "Sells ") .. gold(e.sell * e.yield) }
    if e.stale and not e.learn then table.insert(parts, 1, "|cffffb84dOld prices|r") end
    if e.priced then
        parts[#parts + 1] = "Mats " .. gold(e.cost)
    else
        local missing = {}
        for _, rg in ipairs(e.reagents) do
            if not rg.unit then missing[#missing + 1] = name(rg.id) end
        end
        parts[#parts + 1] = "|cffffb84dNo price: " .. table.concat(missing, ", ") .. "|r"
    end
    if e.listed then
        local few = e.listed <= P.FEW_LISTED
        parts[#parts + 1] = (few and "|cffffb84d" or "|cffc4c9d2") .. e.listed .. " listed|r"
    end
    local tw = TREND_WORD[e.trend]
    if tw then parts[#parts + 1] = tw end
    if (e.crafts or 0) > 0 then parts[#parts + 1] = "|cff8fd8ffMake " .. e.crafts .. "|r" end
    return table.concat(parts, " · ")
end

-- One line per material: how many, the price of one and where that price is from.
local function addMaterials(L, e)
    L[#L + 1] = e.yield > 1 and string.format("Materials (one craft makes %s):", (e.yield % 1 == 0) and tostring(e.yield) or string.format("%.1f", e.yield))
        or "Materials (one craft):"
    for _, rg in ipairs(e.reagents) do
        local where = rg.src == "vendor" and "vendor" or (rg.src == "ah" and "AH" or nil)
        local old = rg.stale and (", " .. (priceAge(rg.seen) or "old price")) or ""
        local price = rg.unit and (gold(rg.unit) .. " each, " .. where .. old) or "|cffffb84dno price yet|r"
        local have = rg.have > 0 and string.format(" · you have %d", rg.have) or ""
        L[#L + 1] = string.format("   %dx %s: %s%s", rg.need, name(rg.id), price, have)
    end
end

-- The tooltip body under the item tooltip.
function P.TipBody(e)
    local L = {}
    local cutPct = math.floor(P.Cut() * 100 + 0.5)
    addMaterials(L, e)
    L[#L + 1] = " "
    if e.sell then
        local age = priceAge(e.seen)
        local listed = e.listed and string.format("%d listed", e.listed) or nil
        local extra = {}
        if listed then extra[#extra + 1] = listed end
        if age then extra[#extra + 1] = "seen " .. age end
        L[#L + 1] = string.format("Sells for %s each at the %s%s; you get %s after the %d%% cut.",
            gold(e.sell), P.HouseName(), #extra > 0 and (" (" .. table.concat(extra, ", ") .. ")") or "", gold(e.revenue), cutPct)
        if e.profit then
            L[#L + 1] = "Profit per craft: " .. P.FormatSigned(e.profit)
            local ch = e.chef
            if ch and ch.base then
                local pct = function(x) return math.floor(x * 100 + 0.5) .. "%" end
                if ch.rank > 0 then
                    L[#L + 1] = string.format("   Includes Master Chef %d/%d: %s chance of an extra result. Without it: %s",
                        ch.rank, ch.max, pct(ch.chance), P.FormatSigned(ch.base))
                end
                if ch.rank < ch.max and ch.atMax ~= e.profit then
                    L[#L + 1] = string.format("   With Master Chef %d/%d (Legacy talent, %s chance): %s",
                        ch.max, ch.max, pct(ch.best), P.FormatSigned(ch.atMax))
                end
            end
        else
            L[#L + 1] = "|cffffb84dSome materials have no price yet: scan the AH or visit a vendor that sells them.|r"
        end
        if e.vsRaw then
            if e.vsRaw > 0 then
                L[#L + 1] = "If you farmed the materials: crafting earns " .. gold(e.vsRaw) .. " more than selling them as they are."
            else
                L[#L + 1] = "If you farmed the materials: selling them as they are earns " .. gold(-e.vsRaw) .. " more than crafting."
            end
        end
        if e.listed and e.listed <= P.FEW_LISTED then
            L[#L + 1] = "|cffffb84dOnly " .. e.listed .. " listed: it may sell slowly, or nobody else makes it.|r"
        end
        if TREND_WORD[e.trend] then L[#L + 1] = "Price is " .. TREND_WORD[e.trend] .. " compared with recent days." end
        if e.stale then L[#L + 1] = "|cffffb84dSome prices are old: scan the AH again for current numbers.|r" end
    else
        L[#L + 1] = "Not seen on the AH yet, so there's no sale price."
        if e.vendorValue then L[#L + 1] = "A vendor pays " .. gold(e.vendorValue) .. " for it." end
    end
    if (e.crafts or 0) > 0 then
        L[#L + 1] = string.format("You can make %d now%s.", e.crafts,
            (e.fromBags or 0) < e.crafts and string.format(" (%d from your bags, the rest needs your bank)", e.fromBags or 0) or "")
    end
    L[#L + 1] = " "
    L[#L + 1] = "Click: price history for this item · Shift-click: link it"
    return table.concat(L, "\n")
end

---------------------------------------------------------------------------
-- Recipe Costs tab: any recipe or enchant of any profession, and what its materials cost
---------------------------------------------------------------------------
-- Gathering skills are left out: they hold a few odd recipes nobody looks up.
P.LOOKUP_PROFS = {
    { id = 171, name = "Alchemy" }, { id = 164, name = "Blacksmithing" }, { id = 185, name = "Cooking" },
    { id = 333, name = "Enchanting" }, { id = 202, name = "Engineering" }, { id = 129, name = "First Aid" },
    { id = 165, name = "Leatherworking" }, { id = 186, name = "Smelting" }, { id = 197, name = "Tailoring" },
}

function P.LookupName(profID)
    for _, p in ipairs(P.LOOKUP_PROFS) do if p.id == profID then return p.name end end
end

-- Recipes whose name, effect or profession holds every word, whether you know them or not.
-- words: lowercase search words ({} for all); profID: one profession, or nil for all.
-- Returns { { id, name, list = { e, ... } }, ... }, total. e is a P.Evaluate entry plus
-- prof, req, effect and learned.
function P.Lookup(words, profID)
    local C = FP.Crafting
    local lib = C and C.Lib and C.Lib()
    local out, total = {}, 0
    if not (lib and lib.GetRecipes) then return out, total end
    if C.ApplyAllFixes then C.ApplyAllFixes() end
    local bags, bank = C.Inventory()
    for _, p in ipairs(P.LOOKUP_PROFS) do
        if not profID or profID == p.id then
            local list = {}
            for id, r in pairs(lib:GetRecipes(p.id) or {}) do
                if r.name and r.reagents and next(r.reagents)
                        and not (lib.IsHiddenRecipe and lib:IsHiddenRecipe(id)) then
                    local raid = C.RaidWords and C.RaidWords({ id = id, reagents = r.reagents }) or ""
                    local hay = (r.name .. " " .. (r.effect or "") .. " " .. p.name .. " " .. raid):lower()
                    local hit = true
                    for _, w in ipairs(words or {}) do
                        if not hay:find(w, 1, true) then hit = false break end
                    end
                    if hit then
                        local e = P.Evaluate(id, { name = r.name, item = r.craftedItemId, yield = r.yield or 1,
                                                   reagents = r.reagents }, bags, bank, p.id)
                        e.prof, e.craftedItemId = p.id, r.craftedItemId
                        e.req, e.effect, e.learned = requiredSkill(r), r.effect, C.IsLearned(p.id, id)
                        list[#list + 1] = e
                    end
                end
            end
            if #list > 0 then
                table.sort(list, function(a, b)
                    if a.name ~= b.name then return a.name < b.name end
                    return a.id < b.id
                end)
                out[#out + 1] = { id = p.id, name = p.name, list = list }
                total = total + #list
            end
        end
    end
    return out, total
end

-- The material cost for a row, "?" when nothing has a price and "+" when something is missing.
function P.LookupCost(e)
    if e.priced then return gold(e.cost) end
    return e.cost > 0 and (gold(e.cost) .. "|cffffb84d+|r") or "|cffc4c9d2?|r"
end

-- What an enchant does or what the item sells for, then the materials (amber: no price yet).
function P.LookupText(e)
    local mats = {}
    for _, rg in ipairs(e.reagents) do
        local m = rg.need .. " " .. name(rg.id)
        mats[#mats + 1] = rg.unit and m or ("|cffffb84d" .. m .. "|r")
    end
    local parts = {}
    if e.sell then parts[1] = "AH " .. gold(e.sell * e.yield) end
    if e.effect and not e.itemID and not e.name:find(e.effect, 1, true) then
        parts[#parts + 1] = "|cff4de6c8" .. e.effect .. "|r"
    end
    if e.stale then parts[#parts + 1] = "|cffffb84dold prices|r" end
    parts[#parts + 1] = table.concat(mats, ", ")
    return table.concat(parts, " · ")
end

function P.LookupTip(e)
    local L = {}
    local skill = (e.req or 0) > 0 and (" " .. e.req) or ""
    L[#L + 1] = (P.LookupName(e.prof) or "") .. skill .. (e.learned and " · you know this" or "")
    if e.effect then L[#L + 1] = "|cff4de6c8" .. e.effect .. "|r" end
    L[#L + 1] = " "
    addMaterials(L, e)
    L[#L + 1] = " "
    if e.priced then
        L[#L + 1] = "Materials cost: " .. gold(e.cost)
    elseif e.cost > 0 then
        L[#L + 1] = "Materials cost: " .. gold(e.cost) .. " |cffffb84dplus the ones with no price yet|r"
    end
    local rest, owned, known = 0, false, true
    for _, rg in ipairs(e.reagents) do
        local short = math.max(0, rg.need - rg.have)
        if short < rg.need then owned = true end
        if short > 0 then
            if rg.unit then rest = rest + rg.unit * short else known = false end
        end
    end
    if owned and known then
        L[#L + 1] = rest > 0 and ("With what you have, the rest costs: " .. gold(rest)) or "You have all the materials."
    end
    if e.sell then
        L[#L + 1] = "Already made, on the AH: " .. gold(e.sell) .. (e.yield > 1 and " each" or "")
    end
    if not e.priced then
        L[#L + 1] = "|cffffb84dPrices fill in when you scan the AH or visit a vendor that sells the material.|r"
    end
    if e.stale then L[#L + 1] = "|cffffb84dSome prices are old: scan the AH again for current numbers.|r" end
    L[#L + 1] = "|cffc4c9d2Crafter's fee or tip not included.|r"
    L[#L + 1] = " "
    L[#L + 1] = (e.itemID and "Click: price history for this item · Shift-click: link it · " or "")
        .. "+: add the materials to your shopping list"
    return table.concat(L, "\n")
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
FP:On("MERCHANT_SHOW", function() pcall(P.RecordMerchant) end)
FP:On("MERCHANT_UPDATE", function() FP:Schedule("profitvendor", 0.5, function() pcall(P.RecordMerchant) end) end)
