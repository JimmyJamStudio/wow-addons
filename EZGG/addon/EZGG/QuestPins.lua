-- EZGG quest pins: a yellow "!" where you can pick up a quest and "?" where you can hand one in,
-- on the world map and the minimap, from EZGG's own Forever quest data (QuestDB). Works with no
-- other addon. With Questie loaded, "auto" only pins quests Questie doesn't know (Forever-only
-- quests), so nothing doubles up; "all" pins every quest EZGG knows.
local _, FP = ...
local QP = {}
FP.QuestPins = QP

local ICON_AVAILABLE = "Interface\\GossipFrame\\AvailableQuestIcon"
local ICON_TURNIN = "Interface\\GossipFrame\\ActiveQuestIcon"
local MAP_SIZE, SMALL_SIZE, MINIMAP_SIZE = 18, 12, 13
local REACH_DOWN = 4      -- a quest shows from this many levels below its own level
local GREY_FALLBACK = 8   -- levels above a quest before it's grey, when the client can't say
local CONTINENT = (Enum and Enum.UIMapType and Enum.UIMapType.Continent) or 2
-- Minimap diameter in yards by zoom level, when the client has no C_Minimap.GetViewRadius
local MINIMAP_YARDS = {
    indoor  = { [0] = 300, 240, 180, 120, 80, 50 },
    outdoor = { [0] = 466 + 2 / 3, 400, 333 + 1 / 3, 266 + 2 / 3, 200, 133 + 1 / 3 },
}
local DEFAULTS = { on = true, map = true, minimap = true, mode = "auto", low = false }

function QP.Config()
    local db = FP.db
    if not db then return DEFAULTS end
    db.questPins = db.questPins or {}
    local c = db.questPins
    for k, v in pairs(DEFAULTS) do
        if c[k] == nil then c[k] = v end
    end
    return c
end

local function pass(ok, ...)
    if ok then return ... end
end
local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    return pass(pcall(fn, ...))
end
local function isSecret(v)
    return issecretvalue and issecretvalue(v) or false
end

---------------------------------------------------------------------------
-- Questie
---------------------------------------------------------------------------
function QP.QuestieLoaded()
    local f = (C_AddOns and C_AddOns.IsAddOnLoaded) or _G.IsAddOnLoaded
    return call(f, "Questie") and true or false
end

local questieDB
local known = {}
-- Does Questie have this quest (so Questie already pins it)? Forever-only quests are numbered
-- from 90000, which is the guess while Questie's database is still loading.
function QP.QuestieKnows(qid)
    if known[qid] ~= nil then return known[qid] end
    local loader = _G.QuestieLoader
    if not questieDB and loader and loader.ImportModule then
        questieDB = call(loader.ImportModule, loader, "QuestieDB")
    end
    if type(questieDB) == "table" and type(questieDB.QueryQuestSingle) == "function" then
        local ok, name = pcall(questieDB.QueryQuestSingle, qid, "name")
        if ok then
            known[qid] = name ~= nil
            return known[qid]
        end
    end
    return qid < 90000
end

---------------------------------------------------------------------------
-- Which quests get a pin
---------------------------------------------------------------------------
-- [questID] = true when complete, false when still in progress
local function scanLog()
    local out = {}
    local QL = C_QuestLog
    if QL and QL.GetNumQuestLogEntries and QL.GetInfo then
        local n = call(QL.GetNumQuestLogEntries) or 0
        for i = 1, n do
            local info = call(QL.GetInfo, i)
            local qid = type(info) == "table" and not info.isHeader and info.questID
            if type(qid) == "number" and qid > 0 then
                local done = call(QL.IsComplete, qid)
                if done == nil then done = info.isComplete == true or info.isComplete == 1 end
                out[qid] = done and true or false
            end
        end
    elseif _G.GetNumQuestLogEntries and _G.GetQuestLogTitle then
        local n = call(_G.GetNumQuestLogEntries) or 0
        for i = 1, n do
            local _, _, _, isHeader, _, isComplete, _, qid = call(_G.GetQuestLogTitle, i)
            if not isHeader and type(qid) == "number" and qid > 0 then
                out[qid] = (isComplete == 1 or isComplete == true)
            end
        end
    end
    return out
end

-- A quest done once stays done: remember those so a rebuild doesn't ask the game again.
local doneCache = {}
local function doneBefore(qid)
    if doneCache[qid] then return true end
    local QL = C_QuestLog
    local done = (QL and call(QL.IsQuestFlaggedCompleted, qid)) or call(_G.IsQuestFlaggedCompleted, qid) or false
    if done then doneCache[qid] = true end
    return done
end

local function greyRange()
    local r = call(_G.UnitQuestTrivialLevelRange, "player") or call(_G.GetQuestGreenRange, "player")
    return type(r) == "number" and r or GREY_FALLBACK
end

-- Can someone this level pick the quest up? Returns ok, grey.
-- From REACH_DOWN levels below the quest's level, or from the lowest level EZGG saw it offered.
function QP.LevelOK(qlvl, seenAt, level, showLow, grey)
    if type(level) ~= "number" or level <= 0 then return true, false end
    local need = seenAt
    if qlvl then
        local reach = math.max(1, qlvl - REACH_DOWN)
        if not need or reach < need then need = reach end
    end
    if need and level < need then return false, false end
    local isGrey = qlvl and (level - qlvl) > (grey or GREY_FALLBACK) or false
    if isGrey and not showLow then return false, true end
    return true, isGrey
end

local mapPins, minimapPins = {}, {}
local spots = {}   -- { map, x, y, who, whoKind, zone, avail = { quest }, turnin = { quest }, cont, cx, cy }
local spotsGen = 0 -- bumped on every rebuild, so the minimap knows its pins changed
local frameFor, playerSpot -- defined below

local function addSpot(byKey, place, kind, q)
    local key = string.format("%d:%.1f:%.1f", place.map, place.x, place.y)
    local s = byKey[key]
    if not s then
        s = { map = place.map, x = place.x, y = place.y, who = place.name, whoKind = place.kind,
              zone = place.zone, avail = {}, turnin = {} }
        byKey[key] = s
        spots[#spots + 1] = s
    end
    table.insert(s[kind], q)
end

local function byTitle(a, b) return (a.title or "") < (b.title or "") end

function QP.Rebuild()
    local c = QP.Config()
    spots = {}
    local QD = FP.QuestDB
    if c.on and QD and QD.Each then
        local level = call(_G.UnitLevel, "player")
        local mySide = call(_G.UnitFactionGroup, "player")
        local grey = greyRange()
        local skipQuestie = c.mode ~= "all" and QP.QuestieLoaded()
        local log = scanLog()
        local byKey = {}
        for qid in QD.Each() do
            if not (skipQuestie and QP.QuestieKnows(qid)) then
                local state = log[qid]
                if state == true then
                    local q = QD.Quest(qid)
                    if q and q.turnIn then addSpot(byKey, q.turnIn, "turnin", q) end
                elseif state == nil and not doneBefore(qid) then
                    local q = QD.Quest(qid)
                    local st = q and q.start
                    if st then
                        local ok, isGrey = QP.LevelOK(q.level, q.seenAt, level, c.low, grey)
                        local side = st.kind == "npc" and QD.Side and QD.Side(st.id) or nil
                        if ok and not (side and mySide and side ~= mySide) then
                            q.grey = isGrey
                            addSpot(byKey, st, "avail", q)
                        end
                    end
                end
            end
        end
        for _, s in ipairs(spots) do
            table.sort(s.avail, byTitle)
            table.sort(s.turnin, byTitle)
            s.cont, s.cx, s.cy = frameFor(s.map, s.x / 100, s.y / 100)
        end
    end
    spotsGen = spotsGen + 1
    QP.UpdateMap()
    QP.UpdateMinimap()
    -- The minimap only needs its 10-a-second check while a pin is on the continent you're on:
    -- none in dungeons, raids, battlegrounds or zones without quests. Zone changes rebuild.
    if QP.minimapDriver then
        local need = false
        if c.on and c.minimap and #spots > 0 then
            local cont = playerSpot()
            for _, s in ipairs(spots) do
                if s.cont == cont then need = true break end
            end
        end
        QP.minimapDriver:SetShown(need)
    end
end

function QP.Spots() return spots end
function QP.Pins() return mapPins, minimapPins end   -- (tests)

---------------------------------------------------------------------------
-- Map geometry
---------------------------------------------------------------------------
local infoCache = {}
local function mapInfo(map)
    local i = infoCache[map]
    if i == nil then
        i = C_Map and call(C_Map.GetMapInfo, map)
        i = type(i) == "table" and i or false
        infoCache[map] = i
    end
    return i or nil
end

-- Where `map` sits on `on` (a map or one of its parents): left, right, top, bottom (0-1), or nil
local rectCache = {}
local function rectOn(map, on)
    if map == on then return 0, 1, 0, 1 end
    local key = map .. ":" .. on
    local r = rectCache[key]
    if r == nil then
        r = false
        local m, guard = map, 0
        while m and guard < 8 do
            local info = mapInfo(m)
            m = info and info.parentMapID
            if m == on then
                local l, rt, t, b = call(C_Map and C_Map.GetMapRectOnMap, map, on)
                if type(l) == "number" and type(rt) == "number" and type(t) == "number" and type(b) == "number"
                    and rt > l and b > t then
                    r = { l, rt, t, b }
                end
                break
            end
            guard = guard + 1
        end
        rectCache[key] = r
    end
    if r then return r[1], r[2], r[3], r[4] end
    return nil
end
QP.RectOn = rectOn

-- The continent a map belongs to (or the map itself when it has none) and a 0-1 point on it
local contCache = {}
frameFor = function(map, fx, fy)
    local ref = contCache[map]
    if ref == nil then
        ref = map
        local m, guard = map, 0
        while m and guard < 8 do
            local info = mapInfo(m)
            if not info then break end
            if info.mapType == CONTINENT then
                if rectOn(map, m) then ref = m end
                break
            end
            m = info.parentMapID
            guard = guard + 1
        end
        contCache[map] = ref
    end
    local l, r, t, b = rectOn(map, ref)
    if not l then return map, fx, fy end
    return ref, l + fx * (r - l), t + fy * (b - t)
end
QP.FrameFor = frameFor

-- A map's width and height in yards
local yardCache = {}
local function mapYards(map)
    local y = yardCache[map]
    if y == nil then
        y = false
        if C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D then
            local _, a = call(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(0, 0))
            local _, bx = call(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(1, 0))
            local _, by = call(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(0, 1))
            if a and bx and by and not (isSecret(a) or isSecret(bx) or isSecret(by)
                or isSecret(a.x) or isSecret(a.y) or isSecret(bx.x) or isSecret(bx.y)
                or isSecret(by.x) or isSecret(by.y)) then
                local w = math.sqrt((bx.x - a.x) ^ 2 + (bx.y - a.y) ^ 2)
                local h = math.sqrt((by.x - a.x) ^ 2 + (by.y - a.y) ^ 2)
                if w > 0 and h > 0 then y = { w, h } end
            end
        end
        yardCache[map] = y
    end
    if y then return y[1], y[2] end
    return nil
end

---------------------------------------------------------------------------
-- Pins
---------------------------------------------------------------------------
local function showTip(self)
    local s = self.spot
    if not (s and GameTooltip) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(s.who or (s.whoKind == "object" and "Quest object" or "Quest giver"), 1, 0.82, 0)
    local function line(mark, q, note, r, g, b)
        local lvl = q.level and ("[" .. q.level .. "] ") or ""
        GameTooltip:AddLine("|cffffd100" .. mark .. "|r " .. lvl .. (q.title or "?") .. (note or ""), r, g, b)
    end
    for _, q in ipairs(s.turnin) do line("?", q, "  |cff33f29eready to turn in|r", 1, 1, 1) end
    for _, q in ipairs(s.avail) do
        if q.grey then line("!", q, nil, 0.6, 0.6, 0.6) else line("!", q, nil, 1, 1, 1) end
    end
    if s.zone then GameTooltip:AddLine(string.format("%s %.1f, %.1f", s.zone, s.x, s.y), 0.6, 0.65, 0.72) end
    GameTooltip:AddLine("Click: set the arrow here", 0.2, 0.95, 0.62)
    GameTooltip:Show()
end

local function hideTip()
    if GameTooltip then GameTooltip:Hide() end
end

local function clickPin(self)
    local s = self.spot
    if not s then return end
    local q = s.turnin[1] or s.avail[1]
    local who = s.who or (s.whoKind == "object" and "quest object" or "quest giver")
    if FP.Trade and FP.Trade.Waypoint then
        FP.Trade.Waypoint(q and q.title or "Quest", who, nil, s.x, s.y, s.zone, s.map)
    end
end

local function makePin(parent, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnEnter", showTip)
    b:SetScript("OnLeave", hideTip)
    b:SetScript("OnClick", clickPin)
    return b
end

local function setSpot(pin, s)
    if pin.spot == s then return end   -- already showing this spot
    pin.spot = s
    local turnin = #s.turnin > 0
    pin.icon:SetTexture(turnin and ICON_TURNIN or ICON_AVAILABLE)
    local allGrey = not turnin
    for _, q in ipairs(s.avail) do
        if not q.grey then allGrey = false break end
    end
    if pin.icon.SetDesaturated then pin.icon:SetDesaturated(allGrey) end
    pin:SetAlpha(allGrey and 0.7 or 1)
end

-- World map: pins sit on the map canvas and keep the same size on screen at every zoom
function QP.UpdateMap()
    local c = QP.Config()
    local W = _G.WorldMapFrame
    local n = 0
    if c.on and c.map and W and W.IsShown and W:IsShown() and W.GetMapID and W.GetCanvas then
        local canvas = W:GetCanvas()
        local shownMap = W:GetMapID()
        if canvas and shownMap then
            local cw, ch = canvas:GetWidth(), canvas:GetHeight()
            local sc = W.ScrollContainer
            local zoom = sc and sc.GetCanvasScale and sc:GetCanvasScale() or 1
            if not zoom or zoom <= 0 then zoom = 1 end
            for _, s in ipairs(spots) do
                local l, r, t, b = rectOn(s.map, shownMap)
                if l then
                    local fx, fy = l + s.x / 100 * (r - l), t + s.y / 100 * (b - t)
                    n = n + 1
                    local pin = mapPins[n]
                    if not pin then
                        pin = makePin(canvas, MAP_SIZE)
                        mapPins[n] = pin
                    end
                    if pin:GetParent() ~= canvas then pin:SetParent(canvas) end
                    pin:SetFrameLevel(canvas:GetFrameLevel() + 500)
                    local scale = ((s.map == shownMap) and 1 or (SMALL_SIZE / MAP_SIZE)) / zoom
                    pin:SetScale(scale)
                    pin:ClearAllPoints()
                    pin:SetPoint("CENTER", canvas, "TOPLEFT", fx * cw / scale, -fy * ch / scale)
                    setSpot(pin, s)
                    pin:Show()
                end
            end
        end
    end
    for i = n + 1, #mapPins do mapPins[i]:Hide() end
    return n
end

-- Minimap: pins around the player, turned with the minimap when it rotates
local function minimapRadiusYards()
    if C_Minimap and C_Minimap.GetViewRadius then
        local r = call(C_Minimap.GetViewRadius)
        if type(r) == "number" and r > 0 then return r end
    end
    local zoom = call(Minimap.GetZoom, Minimap) or 0
    local t = call(_G.IsIndoors) and MINIMAP_YARDS.indoor or MINIMAP_YARDS.outdoor
    return (t[zoom] or t[0]) / 2
end

playerSpot = function()
    if not C_Map then return nil end
    local map = call(C_Map.GetBestMapForUnit, "player")
    if not map or isSecret(map) then return nil end
    local pos = call(C_Map.GetPlayerMapPosition, map, "player")
    if not pos or isSecret(pos) then return nil end
    local x, y = pos.x, pos.y
    if isSecret(x) or isSecret(y) or type(x) ~= "number" or type(y) ~= "number" or (x == 0 and y == 0) then
        return nil
    end
    return frameFor(map, x, y)
end

-- What the minimap pins were last drawn for: standing still redraws nothing.
local mmLast = {}
local function mmSame(gen, cont, px, py, half, radius, facing, square)
    local L = mmLast
    if L.gen == gen and L.cont == cont and L.px == px and L.py == py and L.half == half
        and L.radius == radius and L.facing == facing and L.square == square then
        return true
    end
    L.gen, L.cont, L.px, L.py, L.half, L.radius, L.facing, L.square = gen, cont, px, py, half, radius, facing, square
    return false
end

function QP.UpdateMinimap()
    local c = QP.Config()
    local n, drew = 0, false
    local MM = _G.Minimap
    if c.on and c.minimap and MM and #spots > 0 then
        local cont, px, py = playerSpot()
        local W, H
        if cont then W, H = mapYards(cont) end
        if W and H then
            local half = MM:GetWidth() / 2
            local radius = minimapRadiusYards()
            local perYard = half / radius
            local facing = _G.GetCVar and _G.GetCVar("rotateMinimap") == "1" and call(_G.GetPlayerFacing) or nil
            if isSecret(facing) then facing = nil end
            local square = (call(_G.GetMinimapShape) or "ROUND") == "SQUARE"
            if mmSame(spotsGen, cont, px, py, half, radius, facing, square) then return mmLast.n end
            drew = true
            local cosF, sinF = 1, 0
            if type(facing) == "number" then cosF, sinF = math.cos(facing), math.sin(facing) end
            local edge = half - 5
            for _, s in ipairs(spots) do
                if s.cont == cont then
                    local ex, ny = (s.cx - px) * W, -(s.cy - py) * H   -- yards east and north
                    ex, ny = ex * cosF + ny * sinF, -ex * sinF + ny * cosF
                    local ox, oy = ex * perYard, ny * perYard
                    local inside
                    if square then inside = math.abs(ox) <= edge and math.abs(oy) <= edge
                    else inside = ox * ox + oy * oy <= edge * edge end
                    if inside then
                        n = n + 1
                        local pin = minimapPins[n]
                        if not pin then
                            pin = makePin(MM, MINIMAP_SIZE)
                            pin:SetFrameLevel(MM:GetFrameLevel() + 5)
                            minimapPins[n] = pin
                        end
                        pin:ClearAllPoints()
                        pin:SetPoint("CENTER", MM, "CENTER", ox, oy)
                        setSpot(pin, s)
                        pin:Show()
                    end
                end
            end
        end
    end
    for i = n + 1, #minimapPins do minimapPins[i]:Hide() end
    if not drew then mmLast.gen = nil end   -- pins hidden without a draw: draw again next time
    mmLast.n = n
    return n
end

---------------------------------------------------------------------------
-- Drivers: the world map redraws when its map or zoom changes, the minimap as you move
---------------------------------------------------------------------------
local function hookWorldMap()
    local W = _G.WorldMapFrame
    if QP.mapDriver or not W then return end
    local d = CreateFrame("Frame", nil, W)
    local lastMap, lastZoom, lastW, lastGen, wait = nil, nil, nil, nil, 0
    d:SetScript("OnShow", function() lastMap = nil end)
    d:SetScript("OnUpdate", function(_, elapsed)
        wait = wait - elapsed
        if wait > 0 then return end
        wait = 0.15
        local map = W.GetMapID and W:GetMapID()
        local sc = W.ScrollContainer
        local zoom = sc and sc.GetCanvasScale and sc:GetCanvasScale()
        local canvas = W.GetCanvas and W:GetCanvas()
        local w = canvas and canvas:GetWidth()
        if map ~= lastMap or zoom ~= lastZoom or w ~= lastW or spotsGen ~= lastGen then
            lastMap, lastZoom, lastW, lastGen = map, zoom, w, spotsGen
            QP.UpdateMap()
        end
    end)
    QP.mapDriver = d
end

local function makeMinimapDriver()
    if QP.minimapDriver or not _G.Minimap then return end
    local d = CreateFrame("Frame", nil, _G.Minimap)
    local wait = 0
    d:SetScript("OnUpdate", function(_, elapsed)
        wait = wait - elapsed
        if wait > 0 then return end
        wait = 0.1
        local ok, err = pcall(QP.UpdateMinimap)
        if not ok then
            d:Hide()   -- don't spam errors every tenth of a second
            if geterrorhandler then geterrorhandler()(err) end
        end
    end)
    d:Hide()
    QP.minimapDriver = d
end

local function soon()
    if FP.Schedule and C_Timer then FP:Schedule("questpins", 0.5, QP.Rebuild) else QP.Rebuild() end
end
QP.Soon = soon

FP:On("PLAYER_LOGIN", function()
    hookWorldMap()
    makeMinimapDriver()
    soon()
    -- Questie builds its database a few seconds after login: drop any early misses and look again
    if C_Timer then C_Timer.After(12, function() known = {}; soon() end) end
end)
FP:On("ADDON_LOADED", function(_, name)
    if name == "Blizzard_WorldMap" then hookWorldMap() end
end)
for _, ev in ipairs({ "PLAYER_ENTERING_WORLD", "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_TURNED_IN",
    "PLAYER_LEVEL_UP", "ZONE_CHANGED_NEW_AREA" }) do
    FP:On(ev, soon)
end

---------------------------------------------------------------------------
-- /ezgg pins
---------------------------------------------------------------------------
function QP.StatusText()
    local c = QP.Config()
    local avail, turnin = 0, 0
    for _, s in ipairs(spots) do
        avail, turnin = avail + #s.avail, turnin + #s.turnin
    end
    local function onoff(v) return v and "|cff33f29eon|r" or "|cffff6060off|r" end
    local questie = QP.QuestieLoaded()
    local scope = (c.mode == "all" and "every quest EZGG knows")
        or (questie and "only quests Questie doesn't have" or "every quest EZGG knows (Questie isn't on)")
    return string.format("Quest pins %s: world map %s, minimap %s, low-level %s. %d to pick up, %d to turn in. Pins %s.",
        onoff(c.on), onoff(c.map), onoff(c.minimap), onoff(c.low), avail, turnin, scope)
end

function QP.Command(rest)
    local c = QP.Config()
    rest = (rest or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if rest == "on" or rest == "off" then
        c.on = rest == "on"
    elseif rest == "map" then
        c.map = not c.map
    elseif rest == "minimap" or rest == "mini" then
        c.minimap = not c.minimap
    elseif rest == "low" or rest == "grey" or rest == "gray" then
        c.low = not c.low
    elseif rest == "all" or rest == "auto" then
        c.mode = rest
    elseif rest ~= "" and rest ~= "status" then
        FP:Print("/ezgg pins [on | off | map | minimap | low | all | auto]")
        return
    end
    QP.Rebuild()
    FP:Print(QP.StatusText())
end
