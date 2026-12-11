-- Offline test of Goals.lua's shopping list with leather conversions.
local FP = { db = { goals = {}, bank = { all = {} } } }
function FP:On() end
function FP:Print(m) print("PRINT", m) end
function FP:Schedule() end
StaticPopupDialogs = {}
local bags = {}
local recipes = {
    [165] = {
        [100] = { name = "Nightscape Headband", craftedItemId = 900, reagents = { [4304] = 5, [14341] = 2 } },
        [20650] = { name = "Thick Leather", craftedItemId = 4304, reagents = { [4234] = 6 } },
        [20649] = { name = "Heavy Leather", craftedItemId = 4234, reagents = { [2319] = 5 } },
        [3818] = { name = "Cured Heavy Hide", craftedItemId = 4236, reagents = { [4235] = 1, [4289] = 3 } },
    },
}
FP.Crafting = {
    Lib = function() return { GetRecipes = function(_, p) return recipes[p] end } end,
    Professions = function() return { { id = 165, name = "Leatherworking", skill = 185 } } end,
    IsLearned = function() return true end,
    Inventory = function() return bags, FP.db.bank.all end,
    ReagentSource = function() return nil end,
    Craftable = function(r) return r.name and r.reagents end,
    MaxCrafts = function(reagents, b, k)
        local total, fromBags = math.huge, math.huge
        for id, need in pairs(reagents) do
            total = math.min(total, math.floor(((b[id] or 0) + (k[id] or 0)) / need))
            fromBags = math.min(fromBags, math.floor((b[id] or 0) / need))
        end
        return total, fromBags
    end,
}
local prices = {}
Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function(_, id) return prices[id] end } } }
assert(loadfile(arg[1]))("EZGG", FP)
local G = FP.Goals
local function fails(c, m) if not c then print("FAIL: " .. m); os.exit(1) end end
local function find(lines, id) for _, l in ipairs(lines) do if l.id == id then return l end end end

table.insert(FP.db.goals, { prof = 165, recipe = 100, qty = 13 })
bags = { [4304] = 35 }
local lines = G.Shopping()
for _, l in ipairs(lines) do print(l.id, "need", l.need, "have", l.have, "short", l.short, "craft", l.craft) end
fails(find(lines, 4304).short == 30, "short 30 Thick Leather")
fails(find(lines, 4304).craft == 0, "Thick Leather is not planned as a craft")
fails(not find(lines, 4234) and not find(lines, 2319), "no Heavy/Medium Leather lines")
fails(find(lines, 4304).convert == nil, "no hint without lower leather or prices")

bags = { [4304] = 35, [4234] = 40 }
local c = find(G.Shopping(), 4304).convert
fails(c and c.canMake == 6 and c.from == 4234, "can make 6 Thick from 40 Heavy")

bags = { [4304] = 35 }
prices = { [4304] = 5000, [4234] = 500 }
c = find(G.Shopping(), 4304).convert
fails(c and c.cheaper and c.convert == 3000, "converting 6 x 5s = 30s beats 50s")
prices = { [4304] = 2000, [4234] = 500 }
fails(find(G.Shopping(), 4304).convert == nil, "buying is cheaper: no hint")
prices = {}
bags, FP.db.bank.all = { [4304] = 35 }, { [4304] = 30 }
local thick = find(G.Shopping(), 4304)
fails(thick.short == 0 and thick.fromBank == 30, "30 of the 65 are in the bank")

-- Recipe loops (transmute-style A <-> B) must not plan "make B from A" under "make A from B".
-- Uses recipe IDs that aren't cooldowns, so only the loop guard is exercised.
FP.db.goals, bags, FP.db.bank.all = {}, {}, {}
FP.Crafting.Professions = function() return { { id = 165, name = "Leatherworking", skill = 300 } } end
recipes[165] = {
    [500] = { name = "Widget", craftedItemId = 950, reagents = { [700] = 2 } },
    [501] = { name = "Make A", craftedItemId = 700, reagents = { [701] = 1 } },
    [502] = { name = "Make B", craftedItemId = 701, reagents = { [700] = 1 } },
}
table.insert(FP.db.goals, { prof = 165, recipe = 500, qty = 3 })
lines = G.Shopping()
local a, b = find(lines, 700), find(lines, 701)
fails(a and a.craft == 6, "A (6) is planned as a craft from B")
fails(b and b.craft == 0 and b.short == 6, "B is a buy, not a craft from A (loop broken)")

-- Cooldown recipes (e.g. Transmute: Arcanite 17187) are planned as buys, not "make N today".
FP.Crafting.COOLDOWNS = { { spellID = 17187, sharedSpells = { 17187, 17566 } } }
recipes[165] = {
    [500] = { name = "Widget", craftedItemId = 950, reagents = { [12360] = 1 } },
    [17187] = { name = "Transmute: Arcanite", craftedItemId = 12360, reagents = { [12359] = 1, [12363] = 1 } },
}
FP.db.goals = { { prof = 165, recipe = 500, qty = 2 } }
lines = G.Shopping()
local arc = find(lines, 12360)
fails(arc and arc.craft == 0 and arc.short == 2, "cooldown recipe output is a buy")
fails(not find(lines, 12359), "no Thorium line from a cooldown craft")

-- No goals: empty list without counting bags or walking every recipe.
FP.db.goals = {}
local origInv, origLib = FP.Crafting.Inventory, FP.Crafting.Lib
local touched = false
FP.Crafting.Inventory = function() touched = true; return {}, {} end
FP.Crafting.Lib = function() touched = true; return origLib() end
lines = G.Shopping()
fails(#lines == 0 and not touched, "no goals: empty shopping list, no inventory/recipe scan")
FP.Crafting.Inventory, FP.Crafting.Lib = origInv, origLib
print("OK")
