-- Offline tests for the Recipe Costs tab: any recipe or enchant of any profession, priced from
-- AH scans. Runs the real Crafting.lua and Profit.lua on the embedded recipe data.
--   luajit tools/test-lookup.lua addon/EZGG
local dir = arg[1] or "addon/EZGG"
local function fails(c, m) if not c then print("FAIL: " .. m); os.exit(1) end end

_G.GetLocale = function() return "enUS" end
_G.GetBuildInfo = function() return "1.60.1", "1", "", 16001 end
_G.strmatch = string.match
_G.time = function() return 1797000000 end
local names = { [14344] = "Large Brilliant Shard", [12811] = "Righteous Orb", [8831] = "Purple Lotus" }
_G.C_Item = { GetItemNameByID = function(id) return names[id] end }
-- The game errors when GetItemInfo gets no item, so an enchant must never reach it.
_G.GetItemInfo = function(id) assert(id, "GetItemInfo called with nil"); return names[id] end
_G.UnitFactionGroup = function() return "Horde" end

local libs = dir .. "/libs/"
assert(loadfile(libs .. "LibStub/LibStub.lua"))()
for l in io.lines(libs .. "LibProfessionDB/LibProfessionDB.xml") do
    local f = l:match('file="([^"]+)"')
    if f and (f:find("_core", 1, true) or f:find("enUS", 1, true) or not f:find("Data", 1, true)) then
        assert(loadfile(libs .. "LibProfessionDB/" .. f:gsub("\\", "/")))("EZGG", {})
    end
end

local bags, ah = {}, {}
local FP = { db = {} }
function FP:Print() end
function FP:On() end
function FP:Schedule() end
FP.Items = { BagIDs = function() return {} end, CountAll = function() return bags end }
FP.Market = {
    Price = function(id) assert(id, "Market.Price called with nil"); local r = ah[id]; if r then return r.p, 1796990000, r.stale end end,
    Summary = function() return { volNow = 5, trend = "FLAT", days = 3 } end,
    DB = function() return { items = ah } end,
    FormatGold = function(c) return tostring(math.floor(c)) .. "c" end,
}
assert(loadfile(dir .. "/Crafting.lua"))("EZGG", FP)
assert(loadfile(dir .. "/Profit.lua"))("EZGG", FP)
local P = FP.Profit

local function find(words, prof, id)
    for _, g in ipairs((P.Lookup(words, prof))) do
        for _, e in ipairs(g.list) do if e.id == id then return e end end
    end
end

-- Crusader: 4 Large Brilliant Shard + 2 Righteous Orb. The player has no professions.
local CRUSADER = 20034
local e = find({ "crusader" }, nil, CRUSADER)
fails(e and e.prof == 333 and not e.itemID and not e.learned, "Crusader is found without knowing Enchanting")
fails(not e.priced and e.cost == 0 and P.LookupCost(e):find("?", 1, true), "No scan yet: the cost is ?")
fails(P.LookupText(e):find("|cffffb84d2 Righteous Orb|r", 1, true), "Unpriced materials are amber: " .. P.LookupText(e))

ah[14344] = { p = 50000 }
e = find({ "crusader" }, nil, CRUSADER)
fails(e.cost == 200000 and not e.priced and P.LookupCost(e):find("+", 1, true), "Half priced: 200000c and a +")
fails(P.LookupText(e) == "|cffffb84d2 Righteous Orb|r, 4 Large Brilliant Shard", "Only the unpriced material is amber: " .. P.LookupText(e))

ah[12811] = { p = 150000 }
e = find({ "crusader" }, nil, CRUSADER)
fails(e.priced and e.cost == 500000 and P.LookupCost(e) == "500000c", "Crusader costs 4 x 50000 + 2 x 150000, got " .. e.cost)
local tip = P.LookupTip(e)
fails(tip:find("Enchanting 300", 1, true), "Tip names the profession and skill:\n" .. tip)
fails(tip:find("4x Large Brilliant Shard: 50000c each, AH", 1, true), "Tip lists each material's price")
fails(tip:find("Materials cost: 500000c", 1, true) and not tip:find("With what you have", 1, true), "Tip has the total")
fails(not tip:find("price history", 1, true) and tip:find("+: add the materials", 1, true), "An enchant has no item to click")

-- Materials you already own lower what's left to buy.
bags[12811], bags[14344] = 2, 1
tip = P.LookupTip(find({ "crusader" }, nil, CRUSADER))
fails(tip:find("the rest costs: 150000c", 1, true), "Three shards left to buy:\n" .. tip)
bags[14344] = 4
tip = P.LookupTip(find({ "crusader" }, nil, CRUSADER))
fails(tip:find("You have all the materials", 1, true), "Nothing left to buy")
bags = {}

ah[14344].stale = true
e = find({ "crusader" }, nil, CRUSADER)
fails(P.LookupText(e):find("old prices", 1, true) and P.LookupTip(e):find("Some prices are old", 1, true), "Old prices are flagged")
ah[14344].stale = nil

-- Words match the name, the effect and the profession, in any order.
e = find({ "stats", "all" }, nil, 20025)
fails(e and P.LookupText(e):find("All Stats +4", 1, true), "Greater Stats is found by its effect, and the row shows it")
fails(find({ "enchanting", "crusader" }, nil, CRUSADER), "The profession name counts as a search word")
fails(not find({ "crusader", "zzz" }, nil, CRUSADER), "Every word must match")
fails(not find({ "crusader" }, 171, CRUSADER), "A picked profession leaves the others out")

-- A recipe that makes an item also shows that item's own price.
ah[20748] = { p = 90000 }
e = find({ "brilliant", "mana", "oil" }, 333, 25130)
fails(e and e.itemID == 20748 and P.LookupText(e):find("AH 90000c", 1, true), "Brilliant Mana Oil shows its AH price")
fails(P.LookupTip(e):find("Already made, on the AH: 90000c", 1, true), "Tip compares with buying it made")

-- Browsing: every profession has recipes, sorted by name, and none is broken.
local groups, total = P.Lookup({}, nil)
fails(#groups == #P.LOOKUP_PROFS, "Every profession is listed, got " .. #groups)
fails(total > 2000, "The whole catalog is there, got " .. total)
for _, g in ipairs(groups) do
    for i, x in ipairs(g.list) do
        fails(P.LookupTip(x) ~= "" and P.LookupText(x) ~= "" and P.LookupCost(x) ~= "", "Row text for " .. x.name)
        fails(i == 1 or g.list[i - 1].name <= x.name, "Sorted by name: " .. x.name)
    end
end
local slots = {}
for _, s in ipairs(FP.Crafting.GroupRecipesBySet(333, (P.Lookup({}, 333))[1].list)) do slots[s.name] = #s.items end
fails((slots["Weapon Enchants"] or 0) > 5 and (slots["Boots Enchants"] or 0) > 3, "Enchants are grouped by slot")
-- Exercise the real profession catalog, including Dawn Armor (the AH may
-- be the only known source of its pattern). A recent scan of unrelated
-- items must not hide profit estimates for recipes with older prices.
do
    assert(loadfile(dir .. "/SourceFixes.lua"))("EZGG", FP)
    local lib = FP.Crafting.Lib()
    FP.ApplySourceFixes(lib)
    for _, prof in ipairs(P.LOOKUP_PROFS) do
        local id, recipe
        for spell, r in pairs(lib:GetRecipes(prof.id)) do
            if r.craftedItemId and r.reagents and next(r.reagents) and not r.requiredSpec
                and (not id or spell < id) and (r.requiredSkill or 0) <= 300
                and not lib:IsHiddenRecipe(spell) and not lib:IsAutoTaughtRecipe(spell)
                and (prof.id ~= 165 or spell == 1255015)
                and (lib:GetRecipeItem(spell) or P.LearnCost(lib, spell, "Horde")) then
                id, recipe = spell, r
            end
        end
        fails(recipe, "Expected an item recipe for " .. prof.name)
        local pattern = lib:GetRecipeItem(id)
        ah = {}
        for mat in pairs(recipe.reagents) do ah[mat] = {p=10} end
        if pattern then ah[pattern] = {p=5000} end
        ah[recipe.craftedItemId] = {p=1000000}
        local function estimate()
            for _, row in ipairs(P.Learnable({id=prof.id, skill=300})) do
                if row.id == id then return row end
            end
            fails(false, "Missing " .. prof.name .. " recipe " .. id)
        end
        fails(not estimate().stale, prof.name .. " fresh estimate")
        local mat = next(recipe.reagents)
        ah[mat].stale = true
        local old = estimate()
        fails(old.stale and P.LearnText(old):find("Old prices") and not P.LearnTip(old):find("today's prices"),
            prof.name .. " old material warning")
        ah[mat].stale = false
        ah[recipe.craftedItemId].stale = true
        if pattern then ah[pattern].stale = true end
        old = estimate()
        fails(old.stale and old.profit > 0, prof.name .. " keeps older estimates")
        if prof.id == 165 then
            fails(old.name == "Dawn Armor" and old.itemID == 252483 and old.req == 300
                and not old.needsSkill and old.learn.itemID == 252892, "Dawn Armor is learnable at 300")
        end
    end
end
print("OK test-lookup (" .. total .. " recipes)")
