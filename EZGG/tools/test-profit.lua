-- Offline unit tests for EZGG Profit.lua (craft profits from your own recipes and AH prices).
--   luajit tools/test-profit.lua addon/EZGG
local dir = arg[1] or "addon/EZGG"

local function fails(c, m) if not c then print("FAIL: " .. m); os.exit(1) end end

local handlers = {}
local FP = { db = {} }
function FP:Print() end
function FP:On(ev, fn) handlers[ev] = handlers[ev] or {}; handlers[ev][#handlers[ev] + 1] = fn end
function FP:Schedule(_, _, fn) if fn then fn() end end
local function fire(ev, ...) for _, fn in ipairs(handlers[ev] or {}) do fn(ev, ...) end end

_G.time = function() return 1797000000 end

-- Items
local LEATHER, SALT, THREAD, KIT, BOOTS, DYE, ENCHANT_DUST = 4234, 4289, 2321, 4265, 5966, 2324, 10940
local names = { [LEATHER] = "Heavy Leather", [SALT] = "Salt", [THREAD] = "Fine Thread", [KIT] = "Heavy Armor Kit",
                [BOOTS] = "Guardian Gloves", [DYE] = "Bleach", [ENCHANT_DUST] = "Strange Dust" }
local vendorSell = { [KIT] = 250, [BOOTS] = 1200 }
_G.C_Item = { GetItemNameByID = function(id) return names[id] end }
_G.GetItemInfo = function(id)
    if not names[id] then return nil end
    return names[id], "|Hitem:" .. id .. "|h", 2, nil, nil, nil, nil, nil, nil, nil, vendorSell[id]
end

-- Market (prices from the last AH scan)
local ah = {}       -- id -> { price, stale, listed, trend }
FP.Market = {
    Price = function(id) local r = ah[id]; if r then return r.price, 1796990000, r.stale end end,
    Summary = function(id) local r = ah[id]; if r then return { volNow = r.listed or 10, trend = r.trend or "FLAT", days = 3, signal = r.signal } end end,
    DB = function() return { items = next(ah) and { [1] = true } or {} } end,
    FormatGold = function(c) return tostring(math.floor(c)) .. "c" end,
    FormatAge = function() return "1h ago" end,
}

-- Crafting (bags and bank, recipe library)
local bags, bank = {}, {}
local lib = nil
FP.Crafting = {
    Inventory = function() return bags, bank end,
    MaxCrafts = function(reagents, b, k)
        local total, fromBags = math.huge, math.huge
        for id, need in pairs(reagents) do
            total = math.min(total, math.floor(((b[id] or 0) + (k[id] or 0)) / need))
            fromBags = math.min(fromBags, math.floor((b[id] or 0) / need))
        end
        return total, fromBags
    end,
    Lib = function() return lib end,
    IsLearned = function(_, id) return id == 3000 end,
}

-- Profession window
local recipes = {
    [1001] = { learned = true, name = "Heavy Armor Kit", out = KIT, qmin = 1, qmax = 1, slots = { { LEATHER, 5 }, { THREAD, 1 } } },
    [1002] = { learned = true, name = "Guardian Gloves", out = BOOTS, qmin = 1, qmax = 1, slots = { { LEATHER, 4 }, { SALT, 2 } } },
    [1003] = { learned = false, name = "Unknown Thing", out = 9999, slots = { { LEATHER, 1 } } },
    [1004] = { learned = true, name = "Enchant Bracer", out = nil, slots = { { ENCHANT_DUST, 1 } } },
    [1005] = { learned = true, name = "Bleach x2", out = DYE, qmin = 1, qmax = 3, slots = { { SALT, 1 } } },
}
_G.C_TradeSkillUI = {
    GetRecipeInfo = function(id) local r = recipes[id]; return r and { learned = r.learned, name = r.name } end,
    GetRecipeSchematic = function(id)
        local r = recipes[id]
        local slots = {}
        for _, s in ipairs(r.slots) do slots[#slots + 1] = { reagents = { { itemID = s[1] } }, quantityRequired = s[2] } end
        return { outputItemID = r.out, quantityMin = r.qmin, quantityMax = r.qmax, reagentSlotSchematics = slots }
    end,
}

assert(loadfile(dir .. "/SourceFixes.lua"))("EZGG", FP)
assert(loadfile(dir .. "/Profit.lua"))("EZGG", FP)
local P = FP.Profit
fails(P, "Profit.lua sets FP.Profit")

-- 1. Reading recipes from the profession window
fails(not P.HasBook(165), "No recipe book before the window opens")
local _, anyBefore = P.Recipes(165)
fails(not anyBefore, "No recipe data before the window opens")
local n = P.CaptureRecipes(165, "Leatherworking", { 1001, 1002, 1003, 1004, 1005 })
fails(n == 4, "Reads the 4 known recipes (skips the unlearned one), got " .. n)
local book = FP.db.recipeBook[165]
fails(book.name == "Leatherworking" and book.r[1001].i == KIT and book.r[1001].g[LEATHER] == 5, "Saves product and reagents")
fails(book.r[1005].y == 2, "Average yield of a 1-3 craft is 2")
fails(book.r[1003] == nil, "Unlearned recipe is not saved")
local list, any = P.Recipes(165)
fails(any and list[1001] and list[1002] and list[1005] and not list[1004], "Enchants (no item) are left out of profits")

-- Later in the session only new recipes are read; the old ones stay.
recipes[1003].learned = true
n = P.CaptureRecipes(165, "Leatherworking", { 1001, 1002, 1003, 1004, 1005 })
fails(n == 1 and FP.db.recipeBook[165].r[1003] and FP.db.recipeBook[165].r[1001], "Second open reads only the new recipe")

-- A window that isn't ready (nothing learned yet) never wipes a saved book.
local saved = FP.db.recipeBook[165]
P.CaptureRecipes(999, "Other", {})
fails(FP.db.recipeBook[165] == saved, "Empty read leaves other books alone")

-- 2. Vendor prices
local merchant = {
    { id = THREAD, price = 500, stack = 5, avail = -1 },          -- 100 each, unlimited
    { id = LEATHER, price = 50, stack = 1, avail = 1 },           -- limited stock: ignored
    { id = SALT, price = 50, stack = 1, avail = -1, ext = true }, -- costs tokens: ignored
}
_G.GetMerchantNumItems = function() return #merchant end
_G.GetMerchantItemInfo = function(i) local m = merchant[i]; return "x", nil, m.price, m.stack, m.avail, true, true, m.ext end
_G.GetMerchantItemID = function(i) return merchant[i].id end
fire("MERCHANT_SHOW")
fails(P.VendorPrice(THREAD) == 100, "Vendor price is per unit (500 for 5 = 100), got " .. tostring(P.VendorPrice(THREAD)))
fails(P.VendorPrice(LEATHER) == nil, "Limited-stock vendor items are not vendor prices")
fails(P.VendorPrice(SALT) == nil, "Items bought with tokens are not vendor prices")
merchant[1].price = 1000
fire("MERCHANT_SHOW")
fails(P.VendorPrice(THREAD) == 100, "The cheapest vendor price seen is kept")

-- 3. Unit cost: the cheaper of vendor and AH
ah[THREAD] = { price = 80 }
local c, src = P.UnitCost(THREAD)
fails(c == 80 and src == "ah", "AH cheaper than vendor -> AH")
ah[THREAD] = { price = 300 }
c, src = P.UnitCost(THREAD)
fails(c == 100 and src == "vendor", "Vendor cheaper than AH -> vendor")
fails(P.UnitCost(SALT) == nil, "No price anywhere -> nil")

-- 4. Profit math
ah[LEATHER] = { price = 200 }
ah[KIT] = { price = 2000, listed = 12, trend = "UP" }
bags[LEATHER], bags[THREAD] = 12, 3
bank[LEATHER] = 5
local e = P.Evaluate(1001, P.Recipes(165)[1001], bags, bank)
-- mats 5*200 + 1*100 = 1100; revenue 2000 * 0.95 = 1900; profit 800
fails(e.cost == 1100, "Material cost 1100, got " .. e.cost)
fails(e.revenue == 1900, "Revenue after the 5% cut 1900, got " .. tostring(e.revenue))
fails(e.profit == 800 and P.Group(e) == "profit", "Profit 800, got " .. tostring(e.profit))
-- Farmed leather sells for 5*200*0.95 = 950; the thread is bought from a vendor anyway (100) -> 1900 - 950 - 100
fails(e.vsRaw == 850, "Crafting beats selling the mats by 850, got " .. tostring(e.vsRaw))
fails(e.crafts == 3 and e.fromBags == 2, "Can make 3 (17 leather), 2 from bags alone; got " .. tostring(e.crafts) .. "/" .. tostring(e.fromBags))
fails(e.listed == 12 and e.trend == "UP", "Supply and trend come from the Market summary")
local row = P.RowText(e)
fails(row:find("Sells 2000c", 1, true) and row:find("Mats 1100c", 1, true) and row:find("12 listed", 1, true)
    and row:find("Rising", 1, true) and row:find("Make 3", 1, true), "Row text: " .. row)
local tip = P.TipBody(e)
fails(tip:find("5x Heavy Leather: 200c each, AH", 1, true) and tip:find("1x Fine Thread: 100c each, vendor", 1, true),
    "Tip lists each material with its price source:\n" .. tip)
fails(tip:find("Profit per craft:", 1, true) and tip:find("crafting earns 850c more", 1, true), "Tip has profit and farm comparison")
fails(tip:find("You can make 3 now (2 from your bags", 1, true), "Tip says how many you can make")
fails(tip:find("Click:", 1, true) and tip:find("Shift-click:", 1, true), "Tip ends with the click hints")

-- A loss, with few listed
ah[BOOTS] = { price = 600, listed = 2 }
ah[SALT] = { price = 50 }
e = P.Evaluate(1002, P.Recipes(165)[1002], bags, bank)
-- mats 4*200 + 2*50 = 900; revenue 570; profit -330
fails(e.profit == -330 and P.Group(e) == "loss", "Loss of 330, got " .. tostring(e.profit))
fails(P.RowText(e):find("|cffffb84d2 listed", 1, true), "Few listed is flagged in amber")
fails(P.TipBody(e):find("Only 2 listed", 1, true), "Tip warns it may sell slowly")
fails(P.TipBody(e):find("selling them as they are earns", 1, true), "Tip says when selling the mats is better")

-- Yield: 2 Bleach per craft from 1 Salt
ah[DYE] = { price = 100 }
e = P.Evaluate(1005, P.Recipes(165)[1005], bags, bank)
fails(e.revenue == 190 and e.profit == 140, "Yield 2: revenue 190, profit 140; got " .. tostring(e.revenue) .. "/" .. tostring(e.profit))

-- Unpriced: product never seen on the AH
ah[KIT] = nil
e = P.Evaluate(1001, P.Recipes(165)[1001], bags, bank)
fails(e.profit == nil and P.Group(e) == "unpriced", "No sale price -> unpriced")
fails(P.RowText(e):find("Vendor pays", 1, true) and P.RowText(e):find("250c", 1, true), "Unpriced row shows what a vendor pays")
-- Unpriced: a material has no price
ah[KIT] = { price = 2000 }
ah[LEATHER] = nil
e = P.Evaluate(1001, P.Recipes(165)[1001], bags, bank)
fails(e.profit == nil and P.RowText(e):find("No price: Heavy Leather", 1, true), "Missing material price is named")
ah[LEATHER] = { price = 200 }

-- Old prices are flagged
ah[KIT] = { price = 2000, stale = true }
e = P.Evaluate(1001, P.Recipes(165)[1001], bags, bank)
fails(e.stale and P.TipBody(e):find("Some prices are old", 1, true), "Old prices are flagged")
ah[KIT] = { price = 2000, listed = 12 }

-- 5. Whole profession: best earners first, unpriced last
local all, anyData = P.ForProfession(165)
fails(anyData and #all == 4, "Four item recipes listed (1001, 1002, 1003, 1005), got " .. #all)
fails(all[1].id == 1001 and all[2].id == 1005 and all[3].id == 1002, "Sorted by profit: kit, bleach, gloves")
fails(all[4].profit == nil, "Unpriced recipe last")

-- ProfessionDB, when installed, only adds recipes the window hasn't shown
lib = {
    GetRecipes = function() return {
        [1001] = { name = "Kit (lib)", craftedItemId = KIT, reagents = { [LEATHER] = 99 } },
        [3000] = { name = "Lib-only", craftedItemId = BOOTS, reagents = { [LEATHER] = 1 } },
        [3001] = { name = "Not learned", craftedItemId = BOOTS, reagents = { [LEATHER] = 1 } },
    } end,
}
local withLib = P.Recipes(165)
fails(withLib[1001].reagents[LEATHER] == 5, "The profession window wins over ProfessionDB")
fails(withLib[3000] and not withLib[3001], "ProfessionDB adds learned recipes the window hasn't shown")
local fromLibOnly, anyLib = P.Recipes(171)
fails(anyLib and fromLibOnly[3000], "Works from ProfessionDB alone for a profession not opened yet")
lib = nil

-- Prices from the neutral AH: its 15% cut
FP.Market.AHCut = function() return 0.15 end
FP.Market.HouseName = function() return "Neutral AH" end
e = P.Evaluate(1001, P.Recipes(165)[1001], bags, bank)
fails(e.revenue == 1700 and e.profit == 600, "Neutral 15% cut: revenue 1700, profit 600; got " .. tostring(e.revenue))
fails(P.TipBody(e):find("at the Neutral AH", 1, true) and P.TipBody(e):find("15% cut", 1, true), "Tip names the neutral house and its cut")
FP.Market.AHCut, FP.Market.HouseName = nil, nil

-- 5b. Recipes you could learn: unknown recipes that would make money, where to get them,
--     and how many crafts pay back learning them.
do
    local PATTERN, SPIKY = 7001, 8001
    names[PATTERN], names[SPIKY] = "Pattern: Heavy Armor Kit", "Spiky Thing"
    ah[PATTERN] = { price = 3000 }
    ah[SPIKY + 1] = { price = 2000 }
    ah[SPIKY] = { price = 5000, signal = "SPIKE" }
    _G.UnitFactionGroup = function() return "Horde" end
    FP.Crafting.HasSpec = function() return false end
    local src = {
        [4001] = { drop = { { id = 900, name = "Ogre", zone = "Dire Maul" }, { id = 901 }, { id = 902, name = "Mage" }, total = 40 },
                   vendor = { { id = 502, name = "Alliance Guy", faction = "Alliance" } } },
        [4002] = { vendor = { { id = 501, name = "Kelt", cost = { { copper = 1000 } } } } },
        [4005] = { vendor = { { id = 502, name = "Alliance Guy", faction = "Alliance", cost = { { copper = 10 } } } } },
        [4009] = { trainer = { { id = 503, name = "Trainer Bob" } } },
    }
    lib = {
        GetRecipes = function() return {
            [4001] = { name = "Kit (AH pattern)", craftedItemId = KIT, reagents = { [LEATHER] = 2 }, requiredSkill = 100 },
            [4002] = { name = "Gloves (vendor)", craftedItemId = BOOTS, reagents = { [SALT] = 1 }, requiredSkill = 120 },
            [4003] = { name = "A loss", craftedItemId = BOOTS, reagents = { [LEATHER] = 5 }, requiredSkill = 50 },
            [4004] = { name = "Too high", craftedItemId = KIT, reagents = { [SALT] = 1 }, requiredSkill = 200 },
            [4005] = { name = "Other faction", craftedItemId = KIT, reagents = { [SALT] = 1 }, requiredSkill = 50 },
            [4006] = { name = "Never in game", craftedItemId = KIT, reagents = { [SALT] = 1 }, requiredSkill = 50 },
            [4007] = { name = "Other spec", craftedItemId = KIT, reagents = { [SALT] = 1 }, requiredSkill = 50, requiredSpec = 999 },
            [4008] = { name = "Spiked price", craftedItemId = SPIKY, reagents = { [SALT] = 1 }, requiredSkill = 50 },
            [4009] = { name = "Bleach (trainer)", craftedItemId = DYE, reagents = { [SALT] = 1 }, requiredSkill = 75 },
            [4010] = { name = "Slow payback", craftedItemId = DYE, reagents = { [SALT] = 1 }, requiredSkill = 50 },
            [3000] = { name = "Already known", craftedItemId = KIT, reagents = { [SALT] = 1 }, requiredSkill = 1 },
        } end,
        IsHiddenRecipe = function(_, id) return id == 4006 end,
        IsAutoTaughtRecipe = function() return false end,
        GetRecipeItem = function(_, id)
            if id == 4001 then return PATTERN, false end
            if id == 4010 then return SPIKY + 1, false end   -- 45c profit, 2000c recipe: 45 crafts
        end,
        GetRecipeSources = function(_, id) return src[id] end,
    }
    local L = P.Learnable({ id = 165, skill = 100 })
    local ids = {}
    for i, x in ipairs(L) do ids[i] = x.id end
    fails(#L == 3 and ids[1] == 4001 and ids[2] == 4009 and ids[3] == 4002,
        "learnable money makers, ones you can learn now first: got " .. table.concat(ids, ","))
    local kit, bleach, gloves = L[1], L[2], L[3]
    -- Kit: 2000*0.95 - 2*200 = 1500 profit; the pattern costs 3000 on the AH -> pays back in 2
    fails(kit.profit == 1500 and kit.learn.how == "ah" and kit.learn.copper == 3000 and kit.payback == 2,
        "AH pattern priced, payback 2; got " .. tostring(kit.payback))
    fails(P.LearnText(kit):find("Learn: AH 3000c", 1, true) and P.LearnText(kit):find("pays back in 2 crafts", 1, true),
        "row says where and the payback: " .. P.LearnText(kit))
    fails(P.LearnTip(kit):find("Pattern: Heavy Armor Kit on the AH", 1, true), "tip names the pattern to buy")
    fails(P.LearnText(kit):find("AH 3000c or drop: Ogre +39", 1, true), "an AH recipe's row also names what drops it: " .. P.LearnText(kit))
    FP.Crafting.NpcLocation = function(id) if id == 902 then return "Feralas", 357, 40, 50 end end
    local tip = P.LearnTip(kit)
    fails(tip:find("Drops from:|r Ogre |cff6bb0ff(Dire Maul)|r, Mage |cff6bb0ff(Feralas)|r and 38 more", 1, true), "tip lists the drops and where: " .. tip)
    fails(not tip:find("Alliance Guy", 1, true), "and leaves out the other faction's vendor")
    local who, zn, areaID = P.LearnSpot(kit.learn)
    fails(who == "Mage" and zn == "Feralas" and areaID == 357, "the arrow goes to the first source with a spot on the map")
    FP.Crafting.NpcLocation = function() end
    who, zn, areaID = P.LearnSpot(kit.learn)
    fails(who == "Ogre" and zn == "Dire Maul" and not areaID, "a dungeon monster still says its zone")
    fails(bleach.learn.how == "trainer" and not bleach.payback and P.LearnText(bleach):find("Trainer Bob", 1, true),
        "trainer recipe names the trainer: " .. P.LearnText(bleach))
    fails(gloves.needsSkill and gloves.req == 120 and gloves.learn.how == "vendor" and gloves.learn.copper == 1000
        and gloves.payback == 2 and P.LearnText(gloves):find("needs 120", 1, true),
        "vendor recipe 20 skill above yours: " .. P.LearnText(gloves))
    ah[KIT].stale = true
    local mixed = P.Learnable({id=165, skill=100})
    fails(#mixed == 3 and mixed[1].id == 4009 and mixed[2].id == 4001 and mixed[2].stale,
        "fresh estimates come before older ones even when older margins are higher")
    ah[KIT].stale = nil
    ah[PATTERN].stale = true
    fails(P.LearnCost(lib, 4001, "Horde").how == "drop", "prefer a known drop to an old pattern price")
    src[4001] = nil
    local oldPattern = P.Learnable({id=165, skill=100})[2]
    fails(oldPattern.id == 4001 and oldPattern.learn.stale and P.LearnText(oldPattern):find("Old prices")
        and not P.LearnTip(oldPattern):find("Buy Pattern"), "a stale pattern alone marks the estimate")
    ah[PATTERN] = nil
    fails(#P.Learnable({id=165, skill=100}) == 2, "absent pattern and no source still excluded")
    lib = nil
    ah[PATTERN], ah[SPIKY], ah[SPIKY + 1] = nil, nil, nil
end

-- 6. Words
fails(P.FormatSigned(800) == "|cff40e080+|r800c", "Signed profit: " .. P.FormatSigned(800))
fails(P.FormatSigned(-330) == "|cffff6060-|r330c", "Signed loss: " .. P.FormatSigned(-330))
fails(P.FormatSigned(0):find("0", 1, true), "Zero profit")
fails(P.HasPrices(), "HasPrices with AH data")

-- Master Chef (Legacy talent) on cooking: expected extra results raise revenue; both numbers shown.
do
    FP.Crafting.MasterChef = function() return 0.30, 2, 5, 0.60 end
    local r = P.Recipes(165)[1001]
    local plain = P.Evaluate(1001, r, bags, bank, 165)
    fails(not plain.chef, "Master Chef only counts for cooking")
    local cook = P.Evaluate(1001, r, bags, bank, 185)
    -- sell 2000 * 1.3 * 0.95 = 2470 - 1100 = 1370; without 800; at 5/5 2000 * 1.6 * 0.95 = 3040 - 1100 = 1940
    fails(cook.profit == 1370, "Master Chef 30% adds expected results, got " .. tostring(cook.profit))
    fails(cook.chef.base == 800 and cook.chef.atMax == 1940, "without and max-rank profits")
    local t = P.TipBody(cook)
    fails(t:find("Includes Master Chef 2/5: 30%", 1, true) and t:find("Without it:", 1, true)
        and t:find("With Master Chef 5/5", 1, true), "tip shows with, without and max rank: " .. t)
    FP.Crafting.MasterChef = function() return 0, 0, 5, 0.30 end
    t = P.TipBody(P.Evaluate(1001, r, bags, bank, 185))
    fails(not t:find("Includes Master Chef", 1, true) and t:find("With Master Chef 5/5 (Legacy talent, 30% chance)", 1, true),
        "no rank: only the potential line: " .. t)
    FP.Crafting.MasterChef = nil
end

-- Each craft needs 5 leather and 1 thread. The thread's auction price
-- doubled, but a cheaper vendor caps both sides of the comparison.
do
    local market = FP.Market
    market.MaterialMove = function(a) return a and a.pctVsAvg end
    market.Summary = function(id)
        if id == LEATHER then return {baseline=250, pctVsAvg=-20} end
        if id == THREAD then return {baseline=200, pctVsAvg=100} end
    end
    ah[LEATHER], ah[THREAD] = {price=200}, {price=400}
    EZGGMarketDB.vendor[THREAD] = 100
    local function prices() return P.MaterialPrices(P.Evaluate(1001, P.Recipes(165)[1001], bags, bank, 165)) end
    local rows, delta = prices()
    fails(#rows==2 and delta==-250, "quantity-weighted change uses vendor cap")
    fails(rows[1].move==100 and rows[1].detail:find("Vendor") and rows[2].move==-20, "AH moves independent of vendor")
    ah[LEATHER].stale=true
    rows,delta=prices()
    fails(not delta and not rows[2].move and rows[2].detail:find("Old price"), "no stale comparisons")
    ah[LEATHER]=nil
    rows,delta=prices()
    fails(not delta and rows[2].cost=="?", "no incomplete total change")
end
print("OK test-profit")
