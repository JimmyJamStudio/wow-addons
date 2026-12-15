-- EZGG: built-in Emerald-Forged Waypoint Arrow (/way, /ezgg way)
-- Eliminates the TomTom dependency with a sleek dark-glass + emerald rotating
-- HUD arrow, live yard distance & ETA, multi-waypoint auto-closest queue,
-- arrival chime, native Blizzard map pin, and optional TomTom handoff.
local _, FP = ...
local W = {}
FP.Waypoint = W

local PI  = math.pi
local TWO_PI = PI * 2

-- Active waypoint queue: { { id, mapID, x (0..1), y (0..1), title, subtitle, arrival, quiet }, ... }
local queue = {}
local nextUid = 0
local activeIdx = 1

-- HUD frame & smoothed speed/ETA state
local hud
local hudPreviewing = false
local lastDist, lastDistTime, smoothSpeed = nil, nil, nil
local lastPinKey = nil
local elapsed = 0

local function cfg()
    FP.db = FP.db or {}
    FP.db.waypoint = FP.db.waypoint or {
        enabled   = true,
        useTomTom = false, -- when true & TomTom is installed, forward to TomTom instead
        sound     = true,
        arrival   = 12,    -- yards to auto-clear & advance to next queued waypoint
        nativePin = true,  -- also place Blizzard's built-in User Waypoint pin on the World Map
    }
    return FP.db.waypoint
end

-- Normalize a coordinate PAIR: accepts either 0..100 (e.g. 47.5, 74.5) or 0..1 (e.g. 0.475, 0.745).
-- The scale is decided once for both values: if either is > 1 the pair is 0..100, so
-- `/way 0.8 45.0` means (0.8%, 45%) rather than (80%, 45%).
local function clamp01(v)
    if v < 0 then return 0 elseif v > 1 then return 1 end
    return v
end
local function normCoords(x, y)
    x, y = tonumber(x), tonumber(y)
    if not (x and y) then return nil, nil end
    if x > 1.0001 or y > 1.0001 then
        x, y = x / 100.0, y / 100.0
    end
    return clamp01(x), clamp01(y)
end
W.NormCoords = normCoords

-- Normalize angle to [-PI, PI]
local function wrapAngle(a)
    a = a % TWO_PI
    if a > PI then a = a - TWO_PI end
    return a
end

-- Resolve a WoW uiMapID name cleanly
local function mapName(mapID)
    if not mapID then return "" end
    if C_Map and C_Map.GetMapInfo then
        local ok, info = pcall(C_Map.GetMapInfo, mapID)
        if ok and type(info) == "table" and info.name then return info.name end
    end
    if FP.ZONES then
        for _, z in pairs(FP.ZONES) do
            if z[1] == mapID and z[2] then return z[2] end
        end
    end
    return "Map " .. tostring(mapID)
end

local function safeNum(v)
    if type(v) ~= "number" then return nil end
    if issecretvalue and issecretvalue(v) then return nil end
    if v ~= v or v == math.huge or v == -math.huge then return nil end
    return v
end

-- One reusable input vector for GetWorldPosFromMapPos (read synchronously by the API), so the
-- 30Hz arrow tick doesn't allocate a fresh Vector2D per call.
local scratchVec
local function mapVec(x, y)
    if not scratchVec then
        scratchVec = CreateVector2D and CreateVector2D(x, y) or { GetXY = function(s) return s.x, s.y end }
    end
    scratchVec.x, scratchVec.y = x, y
    return scratchVec
end

-- Convert (mapID, x[0..1], y[0..1]) into WoW world yards (instanceID, worldX_north, worldY_west).
local function toWorldPos(mapID, x, y)
    if not (mapID and x and y and C_Map and C_Map.GetWorldPosFromMapPos) then return nil end
    local ok, instID, pos = pcall(C_Map.GetWorldPosFromMapPos, mapID, mapVec(x, y))
    if not ok or (issecretvalue and issecretvalue(pos)) or not pos then return nil end
    instID = safeNum(instID)
    if not instID then return nil end
    local wx, wy
    if type(pos) == "table" or type(pos) == "userdata" then
        if pos.GetXY then
            local okXY, a, b = pcall(pos.GetXY, pos)
            if okXY then wx, wy = a, b end
        else
            wx, wy = pos.x, pos.y
        end
    end
    wx, wy = safeNum(wx), safeNum(wy)
    if wx and wy then
        return instID, wx, wy
    end
    return nil
end

-- Get player's current mapID & normalized (x, y)
local function playerMapPos()
    if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
    local okM, mapID = pcall(C_Map.GetBestMapForUnit, "player")
    mapID = okM and safeNum(mapID) or nil
    if not mapID then return nil end
    if not C_Map.GetPlayerMapPosition then return mapID end
    local okP, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
    if not okP or (issecretvalue and issecretvalue(pos)) or not pos then return mapID end
    local px, py
    if pos.GetXY then
        local okXY, a, b = pcall(pos.GetXY, pos)
        if okXY then px, py = a, b end
    else
        px, py = pos.x, pos.y
    end
    px, py = safeNum(px), safeNum(py)
    if px and py and (px > 0 or py > 0) then
        return mapID, px, py
    end
    return mapID, nil, nil
end

-- A waypoint's map position never changes, so its world position is looked up once and cached.
local function targetWorldPos(wp)
    if wp._wInst == nil then
        local inst, wx, wy = toWorldPos(wp.mapID, wp.x, wp.y)
        if not inst then return nil end
        wp._wInst, wp._wx, wp._wy = inst, wx, wy
    end
    return wp._wInst, wp._wx, wp._wy
end

-- Player (mapID, x, y, instanceID, worldX, worldY), computed once per tick / per closest-search.
local function playerWorld()
    local pMap, px, py = playerMapPos()
    if not (px and py) then
        -- Some clients expose world yards without a map pin. Never combine
        -- these with a different instance or treat a zero placeholder as real.
        if UnitPosition then
            local ok, x, y, _, inst = pcall(UnitPosition, "player")
            if ok then
                x, y, inst = safeNum(x), safeNum(y), safeNum(inst)
                if x and y and inst and inst >= 0 and (x ~= 0 or y ~= 0) then
                    return pMap, nil, nil, inst, x, y
                end
            end
        end
        return pMap
    end
    local pInst, pwx, pwy = toWorldPos(pMap, px, py)
    return pMap, px, py, pInst, pwx, pwy
end

-- Some places exist under more than one map ID (battlegrounds above all: a quest's
-- Alterac Valley can be a different map ID from the one the game puts you on). Two
-- map IDs with the same name and type are treated as one map. Answers are cached.
local sameMapCache = {}
local function sameNamedMap(a, b)
    if not (a and b) or a == b then return a == b end
    local key = a < b and (a .. ":" .. b) or (b .. ":" .. a)
    local hit = sameMapCache[key]
    if hit == nil then
        hit = false
        if C_Map and C_Map.GetMapInfo then
            local okA, ia = pcall(C_Map.GetMapInfo, a)
            local okB, ib = pcall(C_Map.GetMapInfo, b)
            if okA and okB and type(ia) == "table" and type(ib) == "table"
                and type(ia.name) == "string" and ia.name ~= "" and ia.name == ib.name
                and ia.mapType == ib.mapType then
                hit = true
            end
        end
        sameMapCache[key] = hit
    end
    return hit
end

-- Yards between two points on one map, from the map's size (or a 1500 x 1000 guess).
local function planarVector(mapID, px, py, tx, ty)
    local mw, mh = 1500, 1000
    if C_Map and C_Map.GetMapWorldSize then
        local okS, wS, hS = pcall(C_Map.GetMapWorldSize, mapID)
        if okS and safeNum(wS) and wS > 0 and safeNum(hS) and hS > 0 then
            mw, mh = wS, hS
        end
    end
    local dxNorth = -(ty - py) * mh
    local dyWest  = -(tx - px) * mw
    local dist = math.sqrt(dxNorth * dxNorth + dyWest * dyWest)
    local bearing = math.atan2(dyWest, dxNorth)
    return dist, bearing, true
end

local function vectorTo(wp, pMap, px, py, pInst, pwx, pwy)
    if not pInst and not (pMap and px and py) then return nil, nil, false, "position" end

    -- 1. Preferred: cross-zone world yard coordinates via C_Map.GetWorldPosFromMapPos
    local tInst, twx, twy = targetWorldPos(wp)
    if pInst and tInst and pInst == tInst then
        local dx = twx - pwx -- +North
        local dy = twy - pwy -- +West
        local dist = math.sqrt(dx * dx + dy * dy)
        local bearing = math.atan2(dy, dx)
        return dist, bearing, true
    end

    -- 2. Fallback: same map (or the same place under another map ID), planar yards
    if px and py and (pMap == wp.mapID or sameNamedMap(pMap, wp.mapID)) then
        return planarVector(pMap, px, py, wp.x, wp.y)
    end

    if pInst and tInst then
        return nil, nil, false, "map" -- different continent / instance
    end
    if not (px and py) then return nil, nil, false, "position" end
    return nil, nil, false, "map"
end

-- Compute (distYards, bearingRadCCWFromNorth, sameContinent) from player to waypoint `wp`.
function W.ComputeVector(wp)
    if not wp then return nil, nil, false end
    return vectorTo(wp, playerWorld())
end

-- Sync Blizzard's native World Map / Minimap User Waypoint pin to the active waypoint
local function syncNativePin(wp)
    local c = cfg()
    if not c.nativePin then return end
    if not (C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates) then return end
    if not wp then
        if lastPinKey and C_Map.ClearUserWaypoint then
            pcall(C_Map.ClearUserWaypoint)
        end
        lastPinKey = nil
        return
    end
    local key = string.format("%d:%.4f:%.4f", wp.mapID, wp.x, wp.y)
    if key == lastPinKey then return end
    local canSet = true
    if C_Map.CanSetUserWaypointOnMap then
        local okC, can = pcall(C_Map.CanSetUserWaypointOnMap, wp.mapID)
        canSet = (not okC) or can -- an API error still tries, as before
    end
    if canSet then
        local okPt, pt = pcall(UiMapPoint.CreateFromCoordinates, wp.mapID, wp.x, wp.y)
        if okPt and pt then
            pcall(C_Map.SetUserWaypoint, pt)
            if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
                pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
            end
            lastPinKey = key
            return
        end
    end
    -- The new target can't carry a native pin: don't leave our old pin / super-track pointing
    -- at the previous waypoint while the arrow points somewhere else.
    if lastPinKey then
        if C_Map.ClearUserWaypoint then pcall(C_Map.ClearUserWaypoint) end
        if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
            pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, false)
        end
        lastPinKey = nil
    end
end

local function playArrivalSound()
    if FP.AlertSoundAllowed and not FP.AlertSoundAllowed("arrival") then return end
    if not (cfg().sound and FP.db and FP.db.sound ~= false and PlaySound and SOUNDKIT) then return end
    local snd = SOUNDKIT.MAP_PING or SOUNDKIT.IG_QUEST_LOG_OPEN or SOUNDKIT.READY_CHECK
    if snd then pcall(PlaySound, snd, "Master") end
end

-- Pick the closest reachable waypoint in the queue (falls back to activeIdx or 1)
function W.SelectClosest()
    if #queue == 0 then
        activeIdx = 1
        return nil
    end
    local bestIdx, bestDist = nil, math.huge
    local pMap, px, py, pInst, pwx, pwy = playerWorld()
    for i, wp in ipairs(queue) do
        local dist, _, same = vectorTo(wp, pMap, px, py, pInst, pwx, pwy)
        if same and dist and dist < bestDist then
            bestDist = dist
            bestIdx = i
        end
    end
    if bestIdx then
        activeIdx = bestIdx
    elseif activeIdx < 1 or activeIdx > #queue then
        activeIdx = 1
    end
    return queue[activeIdx]
end

function W.Active()
    if #queue == 0 then return nil end
    if activeIdx < 1 or activeIdx > #queue then activeIdx = 1 end
    return queue[activeIdx]
end

function W.Count()
    return #queue
end

function W.List()
    return queue
end

function W.ShouldUseTomTom()
    return cfg().useTomTom and TomTom and TomTom.AddWaypoint and true or false
end

local function formatDistance(dist)
    if not dist then return "" end
    if dist >= 1000 then
        return string.format("%.1fk yd", dist / 1000)
    end
    return string.format("%d yd", math.floor(dist + 0.5))
end

local function formatETA(dist, speed)
    if not (dist and speed and speed > 0.8) then return nil end
    local sec = math.floor(dist / speed + 0.5)
    if sec < 1 or sec > 3600 then return nil end
    if sec >= 60 then
        return string.format("%dm %02ds", math.floor(sec / 60), sec % 60)
    end
    return string.format("%ds", sec)
end

-- The two halves of arrow3d.tga share a 16-column, 128-heading layout.
-- Each heading advances counterclockwise from straight ahead.
local function setArrowAngle(tex, relRad)
    local idx = math.floor(relRad / TWO_PI * 128 + 0.5) % 128
    if tex._frameIdx == idx then return end
    local u, v = (idx % 16) / 16, math.floor(idx / 16) / 16
    tex.rim:SetTexCoord(u, u + 1/16, v, v + 1/16)
    tex:SetTexCoord(u, u + 1/16, v + 0.5, v + 0.5 + 1/16)
    tex._frameIdx = idx
end

-- Keep the metal untinted while the crystal shifts from emerald to gold
-- to coral. Fade both layers when the bearing is unavailable.
local function updateArrow(tex, rel)
    local effects = cfg().effects ~= false
    if tex._bearing == rel and tex._effects == effects then return end
    tex._bearing, tex._effects = rel, effects
    local alignment = rel and clamp01(1 - math.abs(rel) / 0.26) or 0
    tex.glow:SetAlpha(effects and alignment * 0.58 or 0)
    if not rel then
        setArrowAngle(tex, 0)
        tex.rim:SetVertexColor(0.65, 0.72, 0.84, 0.7)
        tex:SetVertexColor(0.65, 0.72, 0.84, 0.7)
        return
    end
    setArrowAngle(tex, rel)
    tex.rim:SetVertexColor(1, 1, 1, 1)
    local angle = math.abs(rel)
    local gold = clamp01((angle - 0.26) / 1.39)
    local coral = clamp01((angle - 1.65) / 0.61)
    tex:SetVertexColor(0.20 + 0.80 * gold, 0.95 - 0.13 * gold - 0.38 * coral,
        0.62 - 0.37 * gold + 0.03 * coral, 1)
end

---------------------------------------------------------------------------
-- HUD Arrow Frame (EZGGWaypointArrow)
---------------------------------------------------------------------------
local function showMenu(anchor)
    if not (FP.UI and FP.UI.PickList) then return end
    local entries = {}
    if #queue > 1 then
        entries[#entries + 1] = {
            text = string.format("Next waypoint (%d/%d)", (activeIdx % #queue) + 1, #queue),
            value = function() W.Next() end,
        }
        entries[#entries + 1] = {
            text = "Point to closest waypoint",
            value = function() W.SelectClosest(); W.RefreshHUD() end,
        }
    end
    if #queue > 0 then
        entries[#entries + 1] = {
            text = "Clear current waypoint",
            value = function() W.Remove(activeIdx) end,
        }
    end
    if #queue > 1 then
        entries[#entries + 1] = {
            text = string.format("Clear all (%d waypoints)", #queue),
            value = function() W.ClearAll() end,
        }
    end
    entries[#entries + 1] = {
        text = (cfg().nativePin ~= false) and "|cff33f29e[x]|r Sync World Map pin" or "[ ] Sync World Map pin",
        value = function()
            cfg().nativePin = not (cfg().nativePin ~= false)
            if not cfg().nativePin then syncNativePin(nil) else syncNativePin(W.Active()) end
        end,
    }
    entries[#entries + 1] = {
        text = (cfg().boxed and "|cff33f29e* |r" or "  ") .. "Show dark box behind arrow",
        tip = "Off by default for a clean floating TomTom-style arrow.",
        value = function()
            cfg().boxed = not cfg().boxed
            W.ApplyStyle()
        end,
    }
    entries[#entries + 1] = {
        text = (cfg().effects ~= false and "|cff33f29e[x]|r " or "[ ] ") .. "Alignment glow and arrival pulse",
        value = function()
            cfg().effects = cfg().effects == false
            if not cfg().effects then hud.pulse:Hide() end
            W.Tick()
        end,
    }
    entries[#entries + 1] = {
        text = "Reset arrow position (top-center)",
        value = function()
            if FP.db and FP.db.layout and FP.db.layout.hud then
                FP.db.layout.hud.waypoint = nil
            end
            if hud then
                hud:ClearAllPoints()
                hud:SetPoint("TOP", UIParent, "TOP", 0, -155)
            end
        end,
    }
    if TomTom and TomTom.AddWaypoint then
        entries[#entries + 1] = {
            text = cfg().useTomTom and "|cff33f29e[x]|r Forward to TomTom instead" or "[ ] Forward to TomTom instead",
            value = function()
                cfg().useTomTom = not cfg().useTomTom
                FP:Print(cfg().useTomTom and "EZGG waypoints will now forward to TomTom." or "EZGG built-in Emerald Waypoint Arrow is now active.")
            end,
        }
    end
    FP.UI.PickList(anchor, entries, function(fn) if fn then fn() end end)
end

local function applyWaypointChrome(f, hovered)
    if not f then return end
    local T = FP.Theme
    local showBox = cfg().boxed and true or false
    if showBox and T and T.ApplyHUDStyle then
        T.ApplyHUDStyle(f)
    else
        -- Clean floating TomTom-style open arrow: zero box clutter unless hovered!
        if f._fpBg then
            if hovered then
                f._fpBg:SetColorTexture(0.04, 0.06, 0.09, 0.34)
            else
                f._fpBg:SetColorTexture(0, 0, 0, 0)
            end
        end
        if f._fpBorder then
            for _, edge in ipairs(f._fpBorder) do edge:Hide() end
        end
        if f._fpAccent then f._fpAccent:Hide() end
        if f._fpSheen then f._fpSheen:Hide() end
        if f._fpShadow then
            for _, sh in ipairs(f._fpShadow) do sh:Hide() end
        end
    end
    if f.clrBtn then
        f.clrBtn:SetAlpha((showBox or hovered) and 1 or 0)
    end
end

local function styleFloatingFont(fs, role)
    if not (fs and fs.SetFont) then return end
    local T = FP.Theme
    if T and T.ApplyHUDFont then T.ApplyHUDFont(fs, role) end
    -- Ensure crisp outline & strong shadow so floating text pops over bright terrain without a box!
    if fs.GetFont then
        local path, size, flags = fs:GetFont()
        if path and size and (not flags or not flags:find("OUTLINE", 1, true)) then
            pcall(fs.SetFont, fs, path, size, "OUTLINE")
        end
    end
    if fs.SetShadowOffset and fs.SetShadowColor then
        fs:SetShadowOffset(1, -1)
        fs:SetShadowColor(0, 0, 0, 0.98)
    end
end

local function ensureHUD()
    if hud then return hud end
    if not (CreateFrame and UIParent) then return nil end
    local T = FP.Theme

    local f = CreateFrame("Button", "EZGGWaypointArrow", UIParent)
    f:SetSize(288, 114)
    f:SetPoint("TOP", UIParent, "TOP", 0, -155)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    if T and T.Backdrop then
        T.Backdrop(f, T.C.HUD_BG, T.C.BORDER_MED, T.C.ACCENT)
    end

    local rim = f:CreateTexture(nil, "ARTWORK")
    local arrow = f:CreateTexture(nil, "OVERLAY")
    arrow:SetSize(64, 64)
    arrow:SetPoint("TOP", 0, 2)
    local texPath = (T and T.MEDIA and T.MEDIA.ARROW3D) or "Interface\\AddOns\\EZGG\\Media\\arrow3d.tga"
    arrow:SetTexture(texPath)
    rim:SetTexture(texPath)
    rim:SetAllPoints(arrow)
    arrow.rim = rim
    local masks = "Interface\\AddOns\\EZGG\\Media\\waypoint-fx.tga"
    local glow = f:CreateTexture(nil, "BORDER")
    glow:SetTexture(masks)
    glow:SetTexCoord(0, 0.5, 0, 1)
    glow:SetVertexColor(0.10, 1, 0.62)
    glow:SetSize(92, 84)
    glow:SetPoint("CENTER", arrow, "CENTER")
    arrow.glow = glow

    -- A sibling can finish its short fade after the last waypoint hides the HUD.
    local pulse = CreateFrame("Frame", nil, UIParent)
    pulse:SetPoint("CENTER", arrow, "CENTER")
    pulse:EnableMouse(false)
    local ring = pulse:CreateTexture(nil, "ARTWORK")
    ring:SetAllPoints()
    ring:SetTexture(masks)
    ring:SetTexCoord(0.5, 1, 0, 1)
    ring:SetVertexColor(1, 0.80, 0.32)
    pulse:SetScript("OnUpdate", function(self, dt)
        self.age = self.age + dt
        local t = math.min(1, self.age / 0.45)
        local size = 42 + 46 * (1 - (1 - t)^2)
        self:SetSize(size, size)
        self:SetAlpha((1 - t)^2)
        if t == 1 then self:Hide() end
    end)
    pulse:Hide()
    f.pulse = pulse
    updateArrow(arrow, 0)
    f.arrow = arrow

    -- Queue counter badge tucked beside arrow (shown when >= 2 waypoints queued)
    local qBadge = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    qBadge:SetPoint("TOPLEFT", arrow, "TOPRIGHT", 2, -6)
    qBadge:SetJustifyH("LEFT")
    styleFloatingFont(qBadge, "sub")
    f.qBadge = qBadge

    -- Close button (fades in cleanly on hover so open floating mode stays clutter-free!)
    local clrBtn = CreateFrame("Button", nil, f)
    clrBtn:SetSize(16, 16)
    clrBtn:SetPoint("TOPRIGHT", arrow, "TOPLEFT", -2, -4)
    local clrFs = clrBtn:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    clrFs:SetPoint("CENTER", 0, 0)
    clrFs:SetText("|cff9aa4b4x|r")
    clrBtn:SetScript("OnEnter", function()
        applyWaypointChrome(f, true)
        clrFs:SetText("|cffff6b6bx|r")
    end)
    clrBtn:SetScript("OnLeave", function()
        clrFs:SetText("|cff9aa4b4x|r")
        applyWaypointChrome(f, false)
    end)
    clrBtn:SetScript("OnClick", function() W.Remove(activeIdx) end)
    f.clrBtn = clrBtn

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    title:SetPoint("TOP", arrow, "BOTTOM", 0, 2)
    title:SetWidth(280)
    title:SetJustifyH("CENTER")
    title:SetWordWrap(false)
    styleFloatingFont(title, "row")
    f.title = title

    local sub = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    sub:SetPoint("TOP", title, "BOTTOM", 0, -1)
    sub:SetWidth(280)
    sub:SetJustifyH("CENTER")
    sub:SetWordWrap(false)
    styleFloatingFont(sub, "sub")
    sub:Hide()
    f.sub = sub

    local dist = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    dist:SetPoint("TOP", title, "BOTTOM", 0, -2)
    dist:SetWidth(240)
    dist:SetJustifyH("CENTER")
    dist:SetWordWrap(false)
    styleFloatingFont(dist, "sub")
    f.dist = dist

    applyWaypointChrome(f, false)

    f:SetScript("OnDragStart", function(self)
        if (InCombatLockdown and InCombatLockdown()) or (FP.db and FP.db.counter and FP.db.counter.locked) then return end
        self:StartMoving()
    end)
    f:SetScript("OnDragStop", function(self)
        if InCombatLockdown and InCombatLockdown() then return end
        self:StopMovingOrSizing()
        if FP.Layout and FP.Layout.SaveHUD then FP.Layout.SaveHUD("waypoint", self) end
    end)
    f:SetScript("OnClick", function(self, btn)
        if btn == "RightButton" then
            showMenu(self)
        elseif #queue > 1 then
            W.Next()
        end
    end)
    f:SetScript("OnEnter", function(self)
        applyWaypointChrome(self, true)
        if not GameTooltip then return end
        local wp = W.Active()
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        if wp then
            GameTooltip:AddLine(wp.title or "Waypoint", 0.2, 0.95, 0.62)
            GameTooltip:AddLine(string.format("%s  (%.1f, %.1f)", mapName(wp.mapID), wp.x * 100, wp.y * 100), 0.85, 0.88, 0.94)
            if #queue > 1 then
                GameTooltip:AddLine(string.format("Queue: %d/%d waypoints  (Left-click: next)", activeIdx, #queue), 0.82, 0.86, 0.92)
            end
        else
            GameTooltip:AddLine("EZGG Waypoint Arrow", 0.2, 0.95, 0.62)
        end
        GameTooltip:AddLine(FP.Theme.FormatHint("Drag to move  ·  Right-click for options / clear"), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function(self)
        applyWaypointChrome(self, false)
        if GameTooltip then GameTooltip:Hide() end
    end)

    f:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + (dt or 0.03)
        if elapsed < 0.033 then return end -- ~30 Hz silky updates, zero CPU bloat
        elapsed = 0
        W.Tick()
    end)

    hud = f
    if FP.Layout and FP.Layout.ApplyHUD then FP.Layout.ApplyHUD("waypoint", f) end
    f:Hide()
    -- Quest alerts stack under the arrow while it's up, so they never pop up on top of it;
    -- let them move back when it appears or goes away.
    if f.HookScript and FP.Layout and FP.Layout.Restack then
        f:HookScript("OnShow", function() FP.Layout.Restack() end)
        f:HookScript("OnHide", function() FP.Layout.Restack() end)
    end
    return f
end

function W.ApplyStyle()
    if not hud then return end
    applyWaypointChrome(hud, false)
    styleFloatingFont(hud.title, "row")
    if hud.sub then styleFloatingFont(hud.sub, "sub") end
    styleFloatingFont(hud.dist, "sub")
    styleFloatingFont(hud.qBadge, "sub")
end

-- Split "Quest Name: NPC Name" (or "Quest — NPC") so the NPC/destination pops on
-- Line 1 in bright gold/white and the quest title sits neatly on Line 2 without cutoff!
local function formatWaypointLabels(raw)
    if type(raw) ~= "string" or raw == "" then return "Waypoint", nil end
    local left, right = raw:match("^(.-)%s*—%s*(.+)$")
    if not left then
        left, right = raw:match("^(.-):%s+(.+)$")
    end
    if left and right and left ~= "" and right ~= "" then
        -- Avoid flipping prefixes like "Step 4: ..." or "Note: ..." where left is short metadata
        if not left:match("^[Ss]tep%s*%d") and not left:match("^[Bb]oss") and #left >= 5 then
            return "|cffffe066" .. right .. "|r", "|cffb8c4d8" .. left .. "|r"
        end
    end
    return "|cffffffff" .. raw .. "|r", nil
end

-- Labels are parsed once per waypoint title (the 30Hz tick reuses them).
local function waypointLabels(wp)
    local raw = wp.title or mapName(wp.mapID)
    if wp._lblRaw ~= raw then
        wp._lblRaw = raw
        wp._lblMain, wp._lblSub = formatWaypointLabels(raw)
    end
    return wp._lblMain, wp._lblSub
end

local function wpMapName(wp)
    if not wp._mapName then wp._mapName = mapName(wp.mapID) end
    return wp._mapName
end

-- Only touch a FontString when its text actually changes.
local function setTextIfChanged(fs, text)
    text = text or ""
    if fs._ezText ~= text then
        fs._ezText = text
        fs:SetText(text)
    end
end

local function setWaypointText(primary, secondary)
    setTextIfChanged(hud.title, primary)
    if hud.sub then
        local hasSub = (secondary and secondary ~= "") and true or false
        setTextIfChanged(hud.sub, hasSub and secondary or "")
        -- Re-anchor the distance line only when the subtitle appears / disappears.
        if hud._subShown ~= hasSub then
            hud._subShown = hasSub
            if hasSub then hud.sub:Show() else hud.sub:Hide() end
            hud.dist:ClearAllPoints()
            hud.dist:SetPoint("TOP", hasSub and hud.sub or hud.title, "BOTTOM", 0, -2)
        end
    end
end

-- Inside battlegrounds and dungeons the game gives addons no position and no facing,
-- so the arrow steps aside there (waypoints are kept) and returns when you leave.
local pausedNoted = false
local function inInstance()
    if not IsInInstance then return false end
    local ok, inside = pcall(IsInInstance)
    return ok and inside and true or false
end

function W.Tick()
    if not hud then return end
    if hudPreviewing and #queue == 0 then
        setWaypointText("|cffffe066Myranda the Hag|r", "|cffb8c4d8The Testament of Rexxar|r")
        setTextIfChanged(hud.dist, "|cffffffff142 yd|r |cff8a909e· 14s|r")
        setTextIfChanged(hud.qBadge, "|cff8a909e1/3|r")
        updateArrow(hud.arrow, 0.22)
        hud:Show()
        return
    end
    local wp = W.Active()
    if not wp then
        hud:Hide()
        return
    end

    local mainLbl, subLbl = waypointLabels(wp)
    setWaypointText(mainLbl, subLbl)
    setTextIfChanged(hud.qBadge, #queue > 1 and string.format("|cff33f29e%d|r|cff7c8594/%d|r", activeIdx, #queue) or "")

    local dist, bearing, same, reason = W.ComputeVector(wp)
    local nowT = (GetTime and GetTime()) or 0

    if reason == "position" and inInstance() then
        if not pausedNoted then
            pausedNoted = true
            FP:Print("Waypoint arrow paused: the game hides your position in battlegrounds and dungeons. "
                .. "Your waypoints are kept and the arrow comes back when you leave.")
        end
        hud:Hide()
        return
    end

    -- Check arrival auto-clear!
    local arrival = wp.arrival or cfg().arrival or 12
    if same and dist and dist <= arrival and not wp.persistent then
        local arrivedTitle = wp.title or "waypoint"
        playArrivalSound()
        if FP.db.alertArrivals and FP.ScreenAlert then
            FP.ScreenAlert(arrivedTitle, nil, "arrival")
        end
        if cfg().effects ~= false then
            hud.pulse.age = 0
            hud.pulse:SetSize(42, 42)
            hud.pulse:SetAlpha(1)
            hud.pulse:Show()
        end
        table.remove(queue, activeIdx)
        lastDist, lastDistTime, smoothSpeed = nil, nil, nil
        if #queue > 0 then
            local nxt = W.SelectClosest()
            syncNativePin(nxt)
            FP:Print(string.format("|cff33f29eArrived:|r %s — next: |cffffffff%s|r (%d left).",
                arrivedTitle, (nxt and nxt.title) or "waypoint", #queue))
        else
            syncNativePin(nil)
            hud:Hide()
            FP:Print(string.format("|cff33f29eArrived:|r %s.", arrivedTitle))
        end
        return
    end

    if same and dist and bearing then
        -- Smooth closing speed & ETA
        if lastDist and lastDistTime and (nowT - lastDistTime) >= 0.35 then
            local dt = nowT - lastDistTime
            local spd = (lastDist - dist) / dt
            if spd > 0.3 and spd < 80 then
                smoothSpeed = smoothSpeed and (smoothSpeed * 0.65 + spd * 0.35) or spd
            else
                smoothSpeed = nil
            end
            lastDist, lastDistTime = dist, nowT
        elseif not lastDist then
            lastDist, lastDistTime = dist, nowT
        end

        local okF, facing = pcall(GetPlayerFacing or function() return nil end)
        facing = okF and safeNum(facing) or nil
        if facing then
            local rel = wrapAngle(bearing - facing)
            updateArrow(hud.arrow, rel)
            local eta = formatETA(dist, smoothSpeed)
            local dStr = formatDistance(dist)
            local detail = eta or (not wp.autoTitle and wpMapName(wp))
            setTextIfChanged(hud.dist, "|cffffffff" .. dStr .. "|r" .. (detail and " |cff8a909e· " .. detail .. "|r" or ""))
        else
            -- Inside an instance where WoW hides GetPlayerFacing()
            updateArrow(hud.arrow, nil)
            setTextIfChanged(hud.dist, string.format("|cffffffff%s|r |cff8a909e· Facing unavailable|r", formatDistance(dist)))
        end
    else
        -- No direction: grey the arrow and say why, so it never looks frozen.
        updateArrow(hud.arrow, nil)
        lastDist, lastDistTime, smoothSpeed = nil, nil, nil
        if not wp._offLabel then
            wp._offLabel = string.format("|cffffd240%s|r |cff8a909e(%.0f, %.0f)|r", wpMapName(wp), wp.x * 100, wp.y * 100)
        end
        local status = reason == "position" and "position hidden" or "other map"
        setTextIfChanged(hud.dist, wp.autoTitle and ("|cffb8c4d8" .. status .. "|r")
            or (wp._offLabel .. " |cff8a909e· " .. status .. "|r"))
    end
    hud:Show()
end

function W.RefreshHUD()
    local f = ensureHUD()
    if not f then return end
    if #queue == 0 and not hudPreviewing then
        f:Hide()
        return
    end
    f:Show()
    W.Tick()
end

---------------------------------------------------------------------------
-- Public API: Add / Set / Next / Remove / ClearAll
---------------------------------------------------------------------------
-- opts: { title, multi (keep existing queue instead of replacing), arrival, quiet, persistent }
function W.Add(mapID, x, y, opts)
    opts = opts or {}
    local nx, ny = normCoords(x, y)
    if not (mapID and nx and ny) then return nil end
    local label = opts.title or string.format("%s (%.1f, %.1f)", mapName(mapID), nx * 100, ny * 100)

    -- Optional handoff to TomTom ONLY if user explicitly opted into "Forward to TomTom"
    if W.ShouldUseTomTom() then
        local ok = pcall(TomTom.AddWaypoint, TomTom, mapID, nx, ny, {
            title = label, persistent = false, minimap = true, world = true, from = "EZGG",
        })
        if ok then
            if not opts.quiet then
                FP:Print(string.format("TomTom arrow set: %s (%s %.1f, %.1f).", label, mapName(mapID), nx * 100, ny * 100))
            end
            return true
        end
    end

    if not opts.multi then
        queue = {}
        activeIdx = 1
    end

    -- Deduplicate near-identical coordinates on the same map when queuing multiple waypoints
    for i, ex in ipairs(queue) do
        if ex.mapID == mapID and math.abs(ex.x - nx) < 0.002 and math.abs(ex.y - ny) < 0.002 then
            ex.title, ex.autoTitle = label, not opts.title
            activeIdx = i
            syncNativePin(ex)
            W.RefreshHUD()
            return ex
        end
    end

    nextUid = nextUid + 1
    local wp = {
        id         = nextUid,
        mapID      = mapID,
        x          = nx,
        y          = ny,
        title      = label,
        autoTitle  = not opts.title,
        arrival    = opts.arrival,
        persistent = opts.persistent and true or false,
    }
    queue[#queue + 1] = wp
    lastDist, lastDistTime, smoothSpeed = nil, nil, nil
    if opts.multi then
        W.SelectClosest()
    else
        activeIdx = #queue
    end
    syncNativePin(W.Active())
    W.RefreshHUD()

    if not opts.quiet and wp.autoTitle then
        FP:Print("|cff33f29eArrow set:|r " .. label)
    elseif not opts.quiet then
        FP:Print(string.format("|cff33f29eArrow set:|r %s |cff8a909e(%s %.1f, %.1f)|r",
            label, mapName(mapID), nx * 100, ny * 100))
    end
    return wp
end

function W.Next()
    if #queue == 0 then return nil end
    activeIdx = (activeIdx % #queue) + 1
    lastDist, lastDistTime, smoothSpeed = nil, nil, nil
    local wp = W.Active()
    syncNativePin(wp)
    W.RefreshHUD()
    return wp
end

function W.Remove(idx)
    if #queue == 0 then return end
    idx = idx or activeIdx
    if idx >= 1 and idx <= #queue then
        table.remove(queue, idx)
    end
    lastDist, lastDistTime, smoothSpeed = nil, nil, nil
    if #queue > 0 then
        W.SelectClosest()
        syncNativePin(W.Active())
    else
        syncNativePin(nil)
    end
    W.RefreshHUD()
end

function W.ClearAll(quiet)
    local n = #queue
    queue = {}
    activeIdx = 1
    lastDist, lastDistTime, smoothSpeed = nil, nil, nil
    syncNativePin(nil)
    if hud then hud:Hide() end
    if not quiet and n > 0 then
        FP:Print(string.format("Cleared %d waypoint%s.", n, n == 1 and "" or "s"))
    end
end

-- Lookup uiMapID by partial/case-insensitive zone name (for `/way Desolace 29.1 62.6 Maraudon`)
local function findMapByName(query)
    if not (query and query ~= "") then return nil end
    local low = query:lower():gsub("^%s+", ""):gsub("%s+$", "")
    if FP.ZONES then
        for _, z in pairs(FP.ZONES) do
            if z[1] and z[2] and z[2]:lower() == low then return z[1] end
        end
        for _, z in pairs(FP.ZONES) do
            if z[1] and z[2] and z[2]:lower():find(low, 1, true) then return z[1] end
        end
    end
    if C_Map and C_Map.GetMapInfo then
        for id = 1411, 1460 do
            local ok, info = pcall(C_Map.GetMapInfo, id)
            if ok and info and info.name and info.name:lower():find(low, 1, true) then
                return id
            end
        end
        for _, id in ipairs({ 2482, 2521, 2548, 2652 }) do -- Forever custom maps: Hyjal, Zephras, Riverglades, Shen'dralas
            local ok, info = pcall(C_Map.GetMapInfo, id)
            if ok and info and info.name and info.name:lower():find(low, 1, true) then
                return id
            end
        end
    end
    return nil
end

-- Parse `/way` or `/ezgg way` command:
--   /way 47.5 74.5 Corrupted Cat Figurine
--   /way Mount Hyjal 47.5 74.5 Ta'shkal
--   /way clear | next | closest
-- `/way debug`: what the game reports about you and the active waypoint, for
-- working out why the arrow can't point.
function W.Debug()
    local wp = W.Active()
    local pMap, px, py, pInst, pwx, pwy = playerWorld()
    FP:Print(string.format("You: map %s (%s), position %s, world %s.",
        tostring(pMap), pMap and mapName(pMap) or "?",
        (px and py) and string.format("%.1f, %.1f", px * 100, py * 100) or "hidden",
        pInst and string.format("instance %d (%.0f, %.0f)", pInst, pwx or 0, pwy or 0) or "hidden"))
    if not wp then
        FP:Print("No active waypoint.")
        return
    end
    local tInst = targetWorldPos(wp)
    local dist, _, same, reason = vectorTo(wp, pMap, px, py, pInst, pwx, pwy)
    FP:Print(string.format("Waypoint: %s, map %d (%s) at %.1f, %.1f, world %s.",
        wp.title or "waypoint", wp.mapID, mapName(wp.mapID), wp.x * 100, wp.y * 100,
        tInst and ("instance " .. tInst) or "unknown"))
    -- What each position source gives back: a number, nothing, a hidden (secret) value or an error.
    local function probe(fn, ...)
        if not fn then return "missing" end
        local ok, a, b = pcall(fn, ...)
        if not ok then return "error" end
        if a == nil then return "nil" end
        if issecretvalue and issecretvalue(a) then return "hidden" end
        if type(a) == "table" or type(a) == "userdata" then
            local okXY, x, y = pcall(function() return a:GetXY() end)
            if not okXY then return "table" end
            if issecretvalue and (issecretvalue(x) or issecretvalue(y)) then return "hidden xy" end
            return string.format("%s, %s", tostring(x), tostring(y))
        end
        if issecretvalue and issecretvalue(b) then return "hidden" end
        return tostring(a) .. (b ~= nil and (", " .. tostring(b)) or "")
    end
    local iType
    if IsInInstance then
        local ok, _, t = pcall(IsInInstance)
        if ok then iType = t end
    end
    FP:Print(string.format("Sources: map pos [%s], UnitPosition [%s], facing [%s], instance type [%s].",
        probe(C_Map and C_Map.GetPlayerMapPosition, pMap or 0, "player"),
        probe(UnitPosition, "player"), probe(GetPlayerFacing), tostring(iType)))
    if same and dist then
        FP:Print(string.format("Arrow OK: %s away.", formatDistance(dist)))
    else
        FP:Print("Arrow can't point: " .. (reason == "position" and "the game hides your position here."
            or "you and the waypoint are on different maps."))
    end
end

function W.Command(msg)
    msg = (msg or ""):match("^%s*(.-)%s*$")
    local low = msg:lower()
    if low == "" or low == "help" then
        FP:Print("Waypoint arrow: |cffffffff/way <x> <y> [label]|r, |cffffffff/way <zone> <x> <y> [label]|r, |cffffffff/way next|r, |cffffffff/way clear|r, |cffffffff/way debug|r.")
        return
    elseif low == "clear" or low == "reset" or low == "off" then
        W.ClearAll()
        return
    elseif low == "next" then
        local wp = W.Next()
        if wp then FP:Print("Waypoint: " .. (wp.title or "next")) else FP:Print("No active waypoints.") end
        return
    elseif low == "debug" or low == "why" then
        W.Debug()
        return
    elseif low == "closest" then
        local wp = W.SelectClosest()
        W.RefreshHUD()
        if wp then FP:Print("Closest waypoint: " .. (wp.title or "")) end
        return
    end

    -- Try `<x> <y> [title]` on current map first
    local xStr, yStr, rest = msg:match("^([%d%.]+)[,%s]+([%d%.]+)%s*(.*)$")
    local mapID
    if xStr and yStr then
        mapID = select(1, playerMapPos())
    else
        -- Try `<zone words> <x> <y> [title]`
        local zPart, x2, y2, r2 = msg:match("^(.-)%s+([%d%.]+)[,%s]+([%d%.]+)%s*(.*)$")
        if zPart and x2 and y2 then
            mapID = findMapByName(zPart)
            xStr, yStr, rest = x2, y2, r2
        end
    end
    local x, y = tonumber(xStr), tonumber(yStr)
    if not (mapID and x and y) then
        FP:Print("Could not parse waypoint. Example: |cffffffff/way 47.5 74.5 Figurine|r or |cffffffff/way Desolace 29.1 62.6 Maraudon|r")
        return
    end
    local label = (rest and rest ~= "") and rest or nil
    W.Add(mapID, x, y, { title = label, multi = (#queue > 0) })
end

-- Register with WoW Edit Mode & /ezgg move
if FP.Layout and FP.Layout.RegisterHUD then
    FP.Layout.RegisterHUD({
        key = "waypoint",
        label = "EZGG Waypoint Arrow",
        defaultPoint = { "BOTTOM", "BOTTOM", 0, 200 },
        frameName = "EZGGWaypointArrow",
        getFrame = function() return ensureHUD() end,
        preview = function()
            hudPreviewing = true
            W.RefreshHUD()
        end,
        endPreview = function()
            hudPreviewing = false
            W.RefreshHUD()
        end,
    })
end

-- Zoning in or out re-checks whether the arrow can show (it hides itself while paused).
local function recheckZone()
    if not inInstance() then pausedNoted = false end
    if #queue > 0 and FP.Schedule then
        FP:Schedule("waypointzone", 1, function() W.RefreshHUD() end)
    end
end
FP:On("PLAYER_ENTERING_WORLD", recheckZone)
FP:On("ZONE_CHANGED_NEW_AREA", recheckZone)

-- Claim `/way` cleanly only if TomTom is not installed; `/ezgg way` always works!
FP:On("PLAYER_LOGIN", function()
    if not TomTom and not _G.SLASH_TOMTOM_WAY1 and not _G.SLASH_EZGGWAY1 then
        _G.SLASH_EZGGWAY1 = "/way"
        if _G.SlashCmdList then
            _G.SlashCmdList.EZGGWAY = function(msg) W.Command(msg) end
        end
    end
end)
