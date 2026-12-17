-- Offline test of EZGG's quest pins (QuestPins.lua): which quests get a "!" or "?", the world
-- map and minimap placement, Questie handling and /ezgg pins.
--   luajit tools/test-questpins.lua addon/EZGG
local dir = (arg[1] or "addon/EZGG") .. "/"
local function fails(c, m) if not c then print("FAIL: " .. m); os.exit(1) end end
local function near(a, b) return type(a) == "number" and math.abs(a - b) < 0.01 end

local FP = { db = {} }
local handlers = {}
function FP:On(ev, fn) handlers[ev] = handlers[ev] or {}; table.insert(handlers[ev], fn); return true end
function FP:Schedule(_, _, fn) fn() end
local printed = {}
function FP:Print(m) printed[#printed + 1] = m end
local function fire(ev, ...) for _, fn in ipairs(handlers[ev] or {}) do fn(ev, ...) end end

-- Frames
local function newFrame(parent)
    local f = { shown = true, parent = parent, scale = 1, level = 1, w = 0, h = 0, scripts = {}, points = {} }
    function f:SetSize(w, h) self.w, self.h = w, h end
    function f:GetWidth() return self.w end
    function f:GetHeight() return self.h end
    function f:CreateTexture()
        local t = {}
        function t:SetAllPoints() end
        function t:SetTexture(p) self.path = p end
        function t:SetDesaturated(v) self.desat = v end
        return t
    end
    function f:RegisterForClicks() end
    function f:SetScript(k, fn) self.scripts[k] = fn end
    function f:ClearAllPoints() self.points = {} end
    function f:SetPoint(...) self.points = { ... } end
    function f:Show() self.shown = true end
    function f:Hide() self.shown = false end
    function f:SetShown(v) self.shown = v and true or false end
    function f:IsShown() return self.shown end
    function f:SetScale(s) self.scale = s end
    function f:GetScale() return self.scale end
    function f:SetFrameLevel(l) self.level = l end
    function f:GetFrameLevel() return self.level end
    function f:GetParent() return self.parent end
    function f:SetParent(p) self.parent = p end
    function f:SetAlpha(a) self.alpha = a end
    return f
end
function CreateFrame(_, _, parent) return newFrame(parent) end

Minimap = newFrame(); Minimap:SetSize(140, 140)
function Minimap:GetZoom() return 0 end
local cvars = { rotateMinimap = "0" }
function GetCVar(k) return cvars[k] end
local facing = 0
function GetPlayerFacing() return facing end
function IsIndoors() return false end

local shownMap, zoom = 1445, 2
local canvas = newFrame(); canvas:SetSize(1000, 667)
WorldMapFrame = newFrame()
function WorldMapFrame:GetMapID() return shownMap end
function WorldMapFrame:GetCanvas() return canvas end
WorldMapFrame.ScrollContainer = { GetCanvasScale = function() return zoom end }

local tip = {}
GameTooltip = {
    SetOwner = function() tip = {} end,
    AddLine = function(_, t) tip[#tip + 1] = t end,
    Show = function() end, Hide = function() end,
}

-- Maps: Kalimdor (continent 1414) holds Dustwallow Marsh (1445) and Durotar (1411), which holds
-- Orgrimmar (1454). Mount Hyjal (2482) has no parent here.
local INFO = {
    [1414] = { mapType = 2, parentMapID = 947 },
    [1445] = { mapType = 3, parentMapID = 1414 },
    [1411] = { mapType = 3, parentMapID = 1414 },
    [1454] = { mapType = 3, parentMapID = 1411 },
    [2482] = { mapType = 3 },
}
local RECT = {
    ["1445:1414"] = { 0.5, 0.7, 0.6, 0.8 },
    ["1411:1414"] = { 0.6, 0.7, 0.3, 0.45 },
    ["1454:1411"] = { 0.3, 0.5, 0.1, 0.3 },
}
local YARDS = { [1414] = { 10000, 12000 }, [2482] = { 3000, 3000 } }
local playerMap, playerX, playerY = 1445, 0.50, 0.52
C_Map = {
    GetMapInfo = function(m) return INFO[m] end,
    GetMapRectOnMap = function(m, on)
        local r = RECT[m .. ":" .. on]
        if r then return r[1], r[2], r[3], r[4] end
    end,
    GetWorldPosFromMapPos = function(m, v)
        local y = YARDS[m]
        if not y then return nil end
        -- WoW's world axes point north and west; only the distances matter
        return 1, { x = -v.y * y[2], y = -v.x * y[1] }
    end,
    GetBestMapForUnit = function() return playerMap end,
    GetPlayerMapPosition = function() return { x = playerX, y = playerY } end,
}
function CreateVector2D(x, y) return { x = x, y = y } end

-- Quest log and the player
local log, doneIDs = { { questID = 90007 }, { questID = 90008 } }, { [90006] = true }
local complete = { [90007] = true }
C_QuestLog = {
    GetNumQuestLogEntries = function() return #log end,
    GetInfo = function(i) return log[i] end,
    IsComplete = function(q) return complete[q] or false end,
    IsQuestFlaggedCompleted = function(q) return doneIDs[q] or false end,
}
local level, side = 58, "Horde"
function UnitLevel() return level end
function UnitFactionGroup() return side end
function GetQuestGreenRange() return 8 end
local questieOn = false
C_AddOns = { IsAddOnLoaded = function(n) return n == "Questie" and questieOn end }

local arrow
FP.Trade = { Waypoint = function(...) arrow = { ... } end }

FP.QuestData = {
    maps = { [1445] = "Dustwallow Marsh", [2482] = "Mount Hyjal" },
    npcs = { [500] = "Ranger Kel", [506] = "Captain Vorn", [508] = "Hyjal Warden", [507] = "Old Giver" },
    sides = { [502] = "A" },
    objects = {},
    quests = {
        [90001] = { "Forever Hunt", 58, 58, { "n", 500, 1445, 50, 50 }, { "n", 501, 1445, 52, 50 } },
        [90002] = { "Same Giver", 57, false, { "n", 500, 1445, 50, 50 }, false },
        [90003] = { "Alliance Only", 58, false, { "n", 502, 1445, 40, 40 }, false },
        [90004] = { "Too High", 64, 62, { "n", 503, 1445, 30, 30 }, false },
        [90005] = { "Grey Errand", 40, false, { "n", 504, 1445, 60, 60 }, false },
        [90006] = { "Done Already", 50, false, { "n", 509, 1445, 65, 65 }, false },
        [90007] = { "Ready To Hand In", 55, false, { "n", 505, 1445, 10, 10 }, { "n", 506, 1445, 70, 70 } },
        [90008] = { "Still Working", 55, false, { "n", 505, 1445, 20, 20 }, { "n", 506, 1445, 80, 80 } },
        [90009] = { "Hyjal Call", 56, false, { "n", 508, 2482, 50, 50 }, false },
        [5001]  = { "Classic Quest", 55, false, { "n", 507, 1445, 45, 45 }, false },
    },
}
assert(loadfile(dir .. "QuestDB.lua"))("EZGG", FP)
assert(loadfile(dir .. "QuestPins.lua"))("EZGG", FP)
local QP = FP.QuestPins
fire("PLAYER_LOGIN")

local function spotFor(title)
    for _, s in ipairs(QP.Spots()) do
        for _, list in ipairs({ s.avail, s.turnin }) do
            for _, q in ipairs(list) do if q.title == title then return s, list == s.turnin end end
        end
    end
end

-- 1. Which quests get a pin
local s1 = spotFor("Forever Hunt")
fails(s1 and #s1.avail == 2 and s1.who == "Ranger Kel", "two quests from one giver share one pin")
fails(not spotFor("Alliance Only"), "the other faction's giver is hidden")
fails(not spotFor("Too High"), "quests too high for you are hidden")
fails(not spotFor("Grey Errand"), "grey quests are hidden by default")
fails(not spotFor("Done Already"), "quests you've done are hidden")
local s7, isTurnin = spotFor("Ready To Hand In")
fails(s7 and isTurnin and s7.x == 70 and s7.who == "Captain Vorn", "a complete quest in your log gets a ? at its turn-in")
fails(not spotFor("Still Working"), "a quest still in progress gets no pin")
fails(spotFor("Hyjal Call") and spotFor("Classic Quest"), "without Questie, every quest EZGG knows is pinned")
fails(#QP.Spots() == 4, "4 pins in all, got " .. #QP.Spots())

-- 2. Levels
fails(QP.LevelOK(58, false, 54, false, 8) == true, "4 levels below a quest's level is enough")
fails(QP.LevelOK(58, false, 53, false, 8) == false, "5 below isn't")
fails(QP.LevelOK(20, 12, 12, false, 8) == true, "or from the lowest level it was seen offered")
local ok, grey = QP.LevelOK(40, false, 58, true, 8)
fails(ok and grey, "grey quests show when asked, marked grey")
fails(QP.LevelOK(nil, nil, 30) == true, "no level known: shown")

-- 3. Questie: auto only pins what Questie doesn't have
questieOn = true
QuestieLoader = { ImportModule = function(_, name)
    if name == "QuestieDB" then
        return { QueryQuestSingle = function(qid, key) return key == "name" and qid == 5001 and "Classic Quest" or nil end }
    end
end }
QP.Rebuild()
fails(not spotFor("Classic Quest") and spotFor("Forever Hunt") and spotFor("Hyjal Call"),
    "with Questie on, quests Questie has are left to Questie")
QP.Command("all")
fails(spotFor("Classic Quest"), "/ezgg pins all pins them too")
fails(printed[#printed]:find("every quest EZGG knows", 1, true), "status says so")
QP.Command("auto")
fails(not spotFor("Classic Quest") and printed[#printed]:find("Questie doesn't have", 1, true), "/ezgg pins auto goes back")
questieOn = false
QP.Command("low")
local sg = spotFor("Grey Errand")
fails(sg and FP.db.questPins.low == true, "/ezgg pins low shows grey quests")
QP.Command("low")

-- 4. World map: zone view, constant size at any zoom
fails(QP.UpdateMap() == 3, "3 pins on Dustwallow Marsh (Hyjal's isn't)")
local mapPins, minimapPins = QP.Pins()
local hunt
for _, p in ipairs(mapPins) do if p.shown and p.spot and p.spot.who == "Ranger Kel" then hunt = p end end
fails(hunt and hunt.parent == canvas, "map pins live on the map canvas")
fails(near(hunt.scale, 0.5), "zoomed in 2x: pin scaled to keep its size on screen")
fails(hunt.points[1] == "CENTER" and near(hunt.points[4], 0.5 * 1000 / 0.5) and near(hunt.points[5], -0.5 * 667 / 0.5),
    "pin placed at 50, 50 on the canvas")
fails(hunt.icon.path:find("AvailableQuestIcon", 1, true), "! icon for quests to pick up")
local vorn
for _, p in ipairs(mapPins) do if p.shown and p.spot and p.spot.who == "Captain Vorn" then vorn = p end end
fails(vorn and vorn.icon.path:find("ActiveQuestIcon", 1, true), "? icon for turn-ins")

-- Continent view: Dustwallow pins land inside Dustwallow's rectangle on Kalimdor, smaller
shownMap, zoom = 1414, 1
fails(QP.UpdateMap() == 3, "Dustwallow's pins show on Kalimdor, Hyjal (no parent) doesn't")
fails(near(hunt.points[4], (0.5 + 0.5 * 0.2) * 1000 / hunt.scale) and near(hunt.scale, 12 / 18),
    "continent pin placed through the zone's rectangle, smaller")
shownMap = 1411
fails(QP.UpdateMap() == 0, "no Dustwallow pins on Durotar")

-- Tooltip and click
hunt.scripts.OnEnter(hunt)
local tipText = table.concat(tip, "\n")
fails(tipText:find("Ranger Kel", 1, true) and tipText:find("Forever Hunt", 1, true) and tipText:find("Same Giver", 1, true),
    "tooltip names the giver and both quests")
hunt.scripts.OnClick(hunt)
fails(arrow and arrow[1] == "Forever Hunt" and arrow[2] == "Ranger Kel" and arrow[3] == nil and arrow[4] == 50
    and arrow[7] == 1445 and arrow[6] == "Dustwallow Marsh", "click sets the arrow on the giver")

-- 5. Minimap: 48 yards north of the player, 0.3 px a yard (233 yd radius on a 140 px minimap)
fails(QP.UpdateMinimap() == 2, "givers within 233 yards are on the minimap (the turn-in 400 yards away isn't)")
local mp
for _, p in ipairs(minimapPins) do if p.shown and p.spot.who == "Ranger Kel" then mp = p end end
fails(mp and mp.parent == Minimap and mp.points[2] == Minimap and near(mp.points[4], 0) and near(mp.points[5], 48 * 0.3),
    "pin 48 yards north sits 14.4 px above the middle")
cvars.rotateMinimap, facing = "1", math.pi / 2   -- rotating minimap, facing west: north is to your right
QP.UpdateMinimap()
fails(near(mp.points[4], 14.4) and near(mp.points[5], 0), "rotating minimap turns the pin with you")
cvars.rotateMinimap, facing = "0", 0
playerMap, playerX, playerY = 2482, 0.5, 0.45
fails(QP.UpdateMinimap() == 1 and minimapPins[1].spot.who == "Hyjal Warden" and near(minimapPins[1].points[5], -0.05 * 3000 * 0.3),
    "a zone with no continent works on its own (Hyjal giver 150 yards south)")
-- Standing still redraws nothing (the minimap check runs 10 times a second); moving does.
minimapPins[1].points = "untouched"
fails(QP.UpdateMinimap() == 1 and minimapPins[1].points == "untouched", "standing still doesn't redraw minimap pins")
playerY = 0.46
fails(QP.UpdateMinimap() == 1 and type(minimapPins[1].points) == "table", "moving redraws them")
local realPos = C_Map.GetPlayerMapPosition
C_Map.GetPlayerMapPosition = function() return nil end
fails(QP.UpdateMinimap() == 0, "no position (instances): no minimap pins")
C_Map.GetPlayerMapPosition = realPos
fails(QP.UpdateMinimap() == 1 and minimapPins[1].shown, "pins come back at the same spot once the position is back")
-- The 10-a-second check only runs while a pin is on your continent: none in instances.
if QP.minimapDriver then
    QP.Rebuild()
    fails(QP.minimapDriver.shown == true, "minimap check runs with a pin on your continent")
    C_Map.GetPlayerMapPosition = function() return nil end
    QP.Rebuild()
    fails(QP.minimapDriver.shown == false, "minimap check stops where you have no map position (instances)")
    C_Map.GetPlayerMapPosition = realPos
else
    fails(false, "minimap driver exists after login")
end

-- 6. Turning pins off
QP.Command("off")
fails(#QP.Spots() == 0 and QP.UpdateMap() == 0, "/ezgg pins off clears them")
QP.Command("on")
fails(#QP.Spots() > 0, "/ezgg pins on brings them back")

print("OK quest pins")
