-- Offline test of Trade.lua with TradeData.lua and stubbed WoW APIs.
--   luajit tools/test-trade.lua addon/ForeverPlanner
local dir = (arg[1] or "addon/ForeverPlanner") .. "/"
local FP = { db = {} }
function FP:On(ev, fn) if ev == "PLAYER_LOGIN" then FP.login = fn end end
function FP:Print(m) print("PRINT", m) end
function FP:Schedule() end
local bags, done, learned = {}, {}, {}
FP.Items = {
    Name = function(id) return "item " .. id end,
    CountAll = function() return bags end,
    BagIDs = function() return {} end,
}
FP.Crafting = {
    Inventory = function() return bags, {} end,
    IsLearned = function(prof, id) return learned[id] or false end,
    MaxCrafts = function() return 0, 0 end,
    Professions = function() return { { id = 165, name = "Leatherworking", skill = 185 } } end,
}
FP.Goals = { Recipe = function(prof, id) return { name = "recipe " .. id, reagents = {} } end }
FP.Merchant = { MapForArea = function(area) return area + 1000 end }
C_Map = { GetMapInfo = function(map) return { name = "Zone" .. map } end }
C_QuestLog = { IsQuestFlaggedCompleted = function(q) return done[q] or false end }
C_CurrencyInfo = { GetCurrencyInfo = function(id) return id == 3402 and { quantity = 120 } or nil end }
C_Reputation = { GetFactionDataByID = function(id)
    return id == 2587 and { reaction = 5, name = "Durotar Supply and Logistics", currentStanding = 4000,
                            currentReactionThreshold = 3000, nextReactionThreshold = 9000 } or nil end }
function UnitFactionGroup() return "Horde" end
local waypoints = {}
TomTom = { AddWaypoint = function(_, map, x, y, o) waypoints[#waypoints + 1] = { map, x, y, o.title } end }

assert(loadfile(dir .. "TradeData.lua"))("ForeverPlanner", FP)
assert(loadfile(dir .. "Trade.lua"))("ForeverPlanner", FP)
local T = FP.Trade
local function fails(c, m) if not c then print("FAIL: " .. m); os.exit(1) end end

local n = 0
for _ in pairs(FP.TRADE.writs) do n = n + 1 end
fails(n == 150, "150 writs, got " .. n)
local r = 0
for _ in pairs(FP.TRADE.recipes) do r = r + 1 end
fails(r >= 300, "trade recipes loaded")

-- Writ in bags: Dark Leather Tunic for Kzixx (Duskwood)
local tunic
for id, w in pairs(FP.TRADE.writs) do if w.name == "Dark Leather Tunic" then tunic = id end end
fails(tunic, "Dark Leather Tunic writ exists")
bags = { [tunic] = 1, [262888] = 2 }
local named, sealed = T.HeldWrits()
fails(#named == 1 and named[1].item == tunic, "held writ found")
fails(#sealed == 1 and sealed[1].tier == 1, "sealed Journeyman found")
T.WaypointWrit(tunic)
fails(#waypoints == 1 and waypoints[1][4]:find("Kzixx"), "arrow to Kzixx")
local w = T.Writ(tunic)
fails(not T.DoneToday(w), "not done yet")
done[w.quest] = true
fails(T.DoneToday(w), "done today after turn-in")

-- Tooltip lines
local tt = { lines = {} }
function tt:AddLine(s) self.lines[#self.lines + 1] = s end
function tt:Show() end
FP.login()  -- hooks (no tooltip API here: must not error)
-- call the tooltip builder through the TooltipDataProcessor path
TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) FP.tipfn = fn end }
Enum = { TooltipDataType = { Item = 0 } }
assert(loadfile(dir .. "Trade.lua"))("ForeverPlanner", FP)
FP.login()
FP.tipfn(tt, { id = tunic })
local all = table.concat(tt.lines, "\n")
fails(all:find("deliver to Kzixx") and all:find("already delivered today"), "writ tooltip:\n" .. all)
tt.lines = {}
FP.tipfn(tt, { id = 262889 })
fails(table.concat(tt.lines):find("Expert order %(125"), "sealed tooltip")

-- Standing and favor
fails(T.Favor() == 120, "favor 120")
fails(T.StandingText():find("Friendly 1000/6000"), "standing text: " .. T.StandingText())
fails(not T.IsHonored(), "not honored at Friendly")

-- Recipes: Leatherworking only, Honored flag present
local list = T.Recipes({ [165] = true })
local hon = 0
for _, x in ipairs(list) do
    fails(x.prof == 165, "filter by profession")
    if x.honored then hon = hon + 1 end
end
fails(#list > 50 and hon == 28, "LW recipes " .. #list .. ", honored " .. hon)
fails(T.Vendor(165).name == "Pawani" and T.Camp().name == "Dokimi", "Horde vendors")
-- Distance: one map unit = 1000 yards; continent = map id // 1000 in this stub
function CreateVector2D(x, y) return { x = x, y = y } end
C_Map.GetWorldPosFromMapPos = function(map, v) return math.floor(map / 1000), { x = v.x * 1000 + map % 1000 * 1000, y = v.y * 1000 } end
C_Map.GetBestMapForUnit = function() return 1010 end   -- Duskwood (area 10) in this stub
C_Map.GetPlayerMapPosition = function() return { x = 0.80, y = 0.20 } end
local here = T.Here()
fails(here and here[1] == 1, "player position")
local c = T.Writ(tunic).customers[1]
local d = T.Distance(here, c[2], c[3], c[4])
fails(d and d < 50, "Kzixx is next to us: " .. tostring(d))
fails(T.DistanceText(d):find("yd"), "distance text")
FP.Merchant.MapForArea = function(area) return area == 10 and 1010 or 2000 + area end
fails(T.Distance(here, 15, 50, 50) == nil, "other continent gives nil")
fails(T.DistanceText(nil):find("other continent"), "other continent text")

-- No other add-ons: no TomTom, no QuestieDB. Zones come from FP.ZONES, arrows from the game's pin.
TomTom = nil
fails(FP.ZONES[10][1] == 1431 and FP.ZONES[17][2] == "The Barrens", "shipped zones")
local M = {}
local mfile = assert(loadfile(dir .. "Merchant.lua"))
FP.Merchant = nil
pcall(mfile, "ForeverPlanner", FP)   -- may stop at frame code; MapForArea is defined first
if FP.Merchant and FP.Merchant.MapForArea then
    M = FP.Merchant
    fails(M.MapForArea(10) == 1431, "MapForArea without QuestieDB: " .. tostring(M.MapForArea(10)))
else
    FP.Merchant = { MapForArea = function(a) return FP.ZONES[a] and FP.ZONES[a][1] end }
end
C_Map.GetMapInfo = function() return nil end
fails(T.ZoneName(10) == "Duskwood", "zone name without QuestieDB: " .. T.ZoneName(10))
local printed = {}
FP.Print = function(_, m) printed[#printed + 1] = m end
T.WaypointWrit(tunic)
fails(printed[#printed]:find("Kzixx") and printed[#printed]:find("Duskwood"), "chat fallback: " .. printed[#printed])
local pin
UiMapPoint = { CreateFromCoordinates = function(map, x, y) return { map, x, y } end }
C_Map.SetUserWaypoint = function(p) pin = p end
T.WaypointWrit(tunic)
fails(pin and pin[1] == 1431 and printed[#printed]:find("Map pin set"), "game map pin: " .. printed[#printed])
print("OK", n, "writs", r, "recipes", #list, "LW")
