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
-- Crafted Raid Tier 1: every listed spell is a real recipe, grouped by class and spec, own class first.
do
    local C = FP.Crafting
    local lib = C.Lib()
    local savedClass = _G.UnitClass
    _G.UnitClass = function() return "Shaman", "SHAMAN" end
    local tierTotal, vendorTotal = 0, 0
    local want = { [165] = 9, [164] = 5, [197] = 4 }
    for prof, sets in pairs(want) do
        fails(C.HasTierRecipes(prof), "Profession " .. prof .. " has tier recipes")
        local list = {}
        for id, r in pairs(lib:GetRecipes(prof)) do
            if r.name and r.reagents and not lib:IsHiddenRecipe(id) then
                list[#list + 1] = { id = id, name = r.name, req = r.requiredSkill or 0, reagents = r.reagents }
            end
        end
        local groups, n = C.GroupRecipesBySet(prof, list), 0
        for i, g in ipairs(groups) do
            local isTier = g.name:find("Raid Tier 1", 1, true) == 1
            if isTier then
                n = n + 1
                fails(i == n, "Tier sets come before every other group: " .. g.name)
                fails(#g.items == 4, g.name .. " has 4 pieces, got " .. #g.items)
                fails(C.TierInfo(g.items[1].id).slot == "Legs" and C.TierInfo(g.items[4].id).slot == "Feet", g.name .. " is in slot order")
            end
            for _, e in ipairs(g.items) do
                -- The materials prove a piece is in the right place: 3 or 5 essence is tier, 1 to 4 is other gear.
                if C.TierInfo(e.id) then
                    tierTotal = tierTotal + 1
                    local legs = C.TierInfo(e.id).slot == "Legs"
                    fails(isTier and e.reagents[C.TIER_ESSENCE] == (legs and 5 or 3), e.name .. " takes the right essence")
                    local src = FP.RecipeSources(lib, e.id)
                    local v = src and src.vendor and src.vendor[1]
                    if v and v.id == C.TIER_VENDOR and v.name == "Aisarra Nightmeadow" then vendorTotal = vendorTotal + 1 end
                elseif e.reagents[C.TIER_ESSENCE] then
                    fails(g.name:find("Raid Crafts", 1, true) == 1, e.name .. " is a raid craft, got " .. g.name)
                end
            end
        end
        fails(n == sets, "Profession " .. prof .. " has " .. sets .. " tier sets, got " .. n)
        if prof == 165 then
            fails(groups[1].name:find("Shaman", 1, true) and groups[3].name:find("Shaman", 1, true) and groups[4].name:find("Druid", 1, true),
                "Your own class comes first, got " .. groups[1].name)
        end
    end
    fails(tierTotal == 72 and vendorTotal == 72, "72 tier recipes, all with their vendor: " .. tierTotal .. ", " .. vendorTotal)
    fails(not C.HasTierRecipes(185), "Cooking has no tier recipes")
    local zone, area, x, y = C.NpcLocation(C.TIER_VENDOR)
    fails(zone == "Mount Hyjal" and area == 616 and x > 70 and y > 51, "The pattern vendor has a spot without QuestieDB")
    local function count(...) local _, n = P.Lookup({ ... }) return n end
    fails(count("tier", "1") == 72, "Searching tier 1 finds all 72, got " .. count("tier", "1"))
    fails(count("tier", "1", "druid", "legs") == 4, "tier 1 druid legs finds one per spec, got " .. count("tier", "1", "druid", "legs"))
    fails(count("raid") >= 72 + 15, "Searching raid also finds the other raid crafts, got " .. count("raid"))
    _G.UnitClass = savedClass

    -- Which slots a crafter may learn: legs, then one more pick with each quest.
    local savedQL, savedLearned = _G.C_QuestLog, C.IsLearned
    local done, learned = {}, {}
    _G.C_QuestLog = { IsQuestFlaggedCompleted = function(id) return done[id] or false end }
    C.IsLearned = function(prof, id) return learned[id] == prof end
    local function states()
        local s = C.TierUnlocks().slots
        return s.Legs.state .. " " .. s.Hands.state .. " " .. s.Shoulders.state .. " " .. s.Feet.state,
            (s.Feet.step or {}).repName
    end
    local function expect(want, wantRep, what)
        local got, rep = states()
        fails(got == want and rep == wantRep, what .. ": " .. got .. " / " .. tostring(rep))
    end
    expect("locked locked locked locked", "Honored", "New crafter")
    done[96344] = true
    expect("open locked locked locked", "Honored", "After Friendly Advice only legs are open")
    done[96366] = true
    expect("open pick pick pick", "likely Revered", "Picked, but no pattern shows which slot")
    learned[1292921] = 165   -- Grovekeeper Grips (hands)
    expect("open open locked locked", "likely Revered", "Picking hands locks the other two")
    done[96367] = true; learned[1292923] = 165
    expect("open open open locked", "likely Exalted", "The second pick leaves one locked")
    done[96368] = true
    expect("open open open open", nil, "The last quest opens everything")
    done = {}
    expect("open open open locked", "likely Exalted", "Known patterns count without the quest flags")
    _G.C_QuestLog, C.IsLearned = savedQL, savedLearned
end
print("OK test-lookup (" .. total .. " recipes)")
