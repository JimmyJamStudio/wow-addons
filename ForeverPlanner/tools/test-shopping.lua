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
assert(loadfile(arg[1]))("ForeverPlanner", FP)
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
print("OK")
