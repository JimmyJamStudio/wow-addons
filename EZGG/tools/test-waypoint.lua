-- Offline unit tests for EZGG Waypoint.lua (built-in Emerald Waypoint Arrow).
--   luajit tools/test-waypoint.lua addon/EZGG
local dir = arg[1] or "addon/EZGG"

local FP = { db = { sound = true }, ZONES = { [616] = { 2482, "Mount Hyjal" }, [405] = { 1443, "Desolace" } } }
local printed = {}
function FP:Print(m) printed[#printed + 1] = m end
function FP:On() end
function FP:Schedule(_, _, fn) if fn then fn() end end
local function fails(c, m) if not c then print("FAIL: " .. m); os.exit(1) end end

-- Mock WoW world coordinates: map 2482 (Mount Hyjal) on Kalimdor (instance 1)
-- Player starts at (50, 50) -> world (1000, 1000); +X = North, +Y = West
local playerMap, px, py = 2482, 0.50, 0.50
local facing = 0 -- facing due North
local nowT = 100
local soundCount = 0
local userPins = {}

_G.GetTime = function() return nowT end
_G.GetPlayerFacing = function() return facing end
_G.SOUNDKIT = { MAP_PING = 1 }
_G.PlaySound = function() soundCount = soundCount + 1 end
_G.CreateVector2D = function(x, y) return { x = x, y = y, GetXY = function(s) return s.x, s.y end } end
_G.UiMapPoint = { CreateFromCoordinates = function(m, x, y) return { map = m, x = x, y = y } end }
_G.C_SuperTrack = { SetSuperTrackedUserWaypoint = function() end }
_G.C_Map = {
    GetBestMapForUnit = function() return playerMap end,
    GetPlayerMapPosition = function() return CreateVector2D(px, py) end,
    GetWorldPosFromMapPos = function(m, v)
        -- 1000x1000 yard zone centered at (1000, 1000): x=0.5->1000, y=0.5->1000
        -- Map X increases East (-worldY); Map Y increases South (-worldX)
        if m == 2482 then
            return 1, CreateVector2D(1000 + (0.5 - v.y) * 1000, 1000 + (0.5 - v.x) * 1000)
        elseif m == 1443 then
            return 1, CreateVector2D(-500 + (0.5 - v.y) * 1000, 1000 + (0.5 - v.x) * 1000)
        elseif m == 1428 then
            return 0, CreateVector2D(500, 500) -- Eastern Kingdoms (different continent!)
        end
        return nil
    end,
    GetMapInfo = function(m)
        local names = { [2482] = "Mount Hyjal", [1443] = "Desolace", [1428] = "Burning Steppes",
            [91] = "Alterac Valley", [1459] = "Alterac Valley" }
        return { name = names[m] or ("Map " .. tostring(m)) }
    end,
    CanSetUserWaypointOnMap = function() return true end,
    SetUserWaypoint = function(pt) userPins[#userPins + 1] = pt end,
    ClearUserWaypoint = function() userPins[#userPins + 1] = "CLEAR" end,
}

-- Minimal UI frame mock to test HUD arrow creation, rotation, color, and arrival!
local function makeObj(kind, name)
    local o = { _shown = true, _rot = 0, _vc = { 1, 1, 1, 1 }, _text = "", _scripts = {} }
    function o:SetSize(w, h) self._w, self._h = w, h end
    function o:SetWidth(w) self._w = w end
    function o:SetHeight(h) self._h = h end
    function o:GetWidth() return self._w or 160 end
    function o:GetHeight() return self._h or 90 end
    function o:SetPoint() end
    function o:SetAllPoints() end
    function o:ClearAllPoints() end
    function o:SetFrameStrata() end
    function o:SetFrameLevel() end
    function o:GetFrameLevel() return 1 end
    function o:SetClampedToScreen() end
    function o:SetMovable() end
    function o:EnableMouse() end
    function o:EnableMouseWheel() end
    function o:RegisterForDrag() end
    function o:RegisterForClicks() end
    function o:SetScript(ev, fn) self._scripts[ev] = fn end
    function o:HookScript(ev, fn) self._scripts[ev] = fn end
    function o:Show() self._shown = true end
    function o:Hide() self._shown = false end
    function o:SetShown(v) self._shown = v and true or false end
    function o:IsShown() return self._shown end
    function o:SetAlpha(a) self.alpha = a end
    function o:SetColorTexture() end
    function o:SetTexture() end
    function o:SetTexCoord(...) self.uv = { ... } end
    function o:SetVertexColor(r, g, b, a) self._vc = { r, g, b, a or 1 } end
    function o:SetRotation(rad) self._rot = rad end
    function o:SetText(t) self._text = tostring(t or "") end
    function o:GetText() return self._text end
    function o:SetTextColor() end
    function o:SetJustifyH() end
    function o:SetWordWrap() end
    function o:CreateTexture() return makeObj("Texture") end
    function o:CreateFontString() return makeObj("FontString") end
    if name then _G[name] = o end
    return o
end
_G.tinsert = table.insert
_G.UISpecialFrames = {}
_G.UIParent = makeObj("Frame", "UIParent")
_G.CreateFrame = function(kind, name) return makeObj(kind, name) end

assert(loadfile(dir .. "/Theme.lua"))("EZGG", FP)
assert(loadfile(dir .. "/Waypoint.lua"))("EZGG", FP)
local W = FP.Waypoint
fails(W ~= nil, "FP.Waypoint initialized")

-- 1. Vector math verification: Target due North (50, 40) -> 100 yd, bearing 0, 3D frame 0 (straight up), emerald tint!
W.Add(2482, 50, 40, { title = "North Spot" })
local dist, bear, same = W.ComputeVector(W.Active())
fails(same and math.abs(dist - 100) < 0.1, "North target distance is 100 yd, got " .. tostring(dist))
fails(math.abs(bear) < 0.01, "North target bearing is 0 rad, got " .. tostring(bear))
local hud = _G.EZGGWaypointArrow
fails(hud and hud:IsShown(), "Waypoint HUD arrow shown")
fails(hud.arrow._frameIdx == 0, "Facing North -> North arrow selects 3D frame 0 (straight ahead), got " .. tostring(hud.arrow._frameIdx))
fails(hud.arrow._vc[2] > 0.90, "Dead-on heading tints arrow bright emerald")
fails(hud.arrow.glow.alpha > 0, "Glow when aligned")
fails(#userPins == 1 and userPins[1].map == 2482, "Syncs native Blizzard World Map user waypoint pin")

-- Verify both layers through the wraparound, including negative bearings.
for i = 0, 127 do
    facing = (128 - i) * math.pi / 64
    W.Tick()
    local rim, gem = hud.arrow.rim.uv, hud.arrow.uv
    local u, v = i % 16 / 16, math.floor(i / 16) / 16
    fails(hud.arrow._frameIdx == i and rim[1] == u and rim[2] == u + 1/16
        and rim[3] == v and rim[4] == v + 1/16 and gem[1] == u and gem[2] == rim[2]
        and gem[3] == v + 0.5 and gem[4] == rim[4] + 0.5, "Atlas heading " .. i)
end
facing = 1.649
W.Tick()
local green = hud.arrow._vc[2]
facing = 1.651
W.Tick()
fails(math.abs(green - hud.arrow._vc[2]) < 0.01, "Smooth gold to coral transition")
facing = nil
W.Tick()
fails(hud.arrow._frameIdx == 0 and hud.arrow.rim._vc[4] < 1, "No stale bearing without facing")
facing = 0
W.Tick()
fails(hud.arrow.rim._vc[4] == 1, "Metal restored when facing returns")

-- 2. Target due West (40, 50): player faces North (0) -> target is to LEFT (+PI/2 -> 3D frame 32!)
W.Add(2482, 40, 50, { title = "West Spot" })
W.Tick()
fails(hud.arrow.glow.alpha == 0, "No glow on a side bearing")
fails(hud.arrow._frameIdx == 32, "West target from North selects 3D frame 32 (left), got " .. tostring(hud.arrow._frameIdx))

-- Turn player to face West (+PI/2) -> arrow snaps straight ahead (3D frame 0)!
facing = math.pi / 2
W.Tick()
fails(hud.arrow._frameIdx == 0, "Facing West toward West target selects 3D frame 0 (straight ahead)")

-- 3. Multi-waypoint queue auto-selects closest & auto-advances on arrival!
facing = 0
W.ClearAll(true)
W.Add(2482, 50, 20, { title = "Far North (300yd)", multi = true, quiet = true })
W.Add(2482, 50, 45, { title = "Close North (50yd)", multi = true, quiet = true })
fails(W.Count() == 2, "2 waypoints queued")
fails(W.Active().title == "Close North (50yd)", "Auto-selects closest waypoint first")

-- Walk right onto Close North (50, 45.5 -> 5 yd away <= 12 yd arrival!)
py = 0.455
W.Tick()
fails(W.Count() == 1, "Arriving within 12 yd auto-clears closest waypoint")
fails(W.Active().title == "Far North (300yd)", "Automatically advances to next queued waypoint!")
fails(hud.pulse:IsShown(), "Arrival starts a pulse")
hud.pulse._scripts.OnUpdate(hud.pulse, 0.2)
fails(hud.pulse._w > 42 and hud.pulse.alpha < 1, "Ring expands and fades")
hud.pulse._scripts.OnUpdate(hud.pulse, 0.3)
fails(not hud.pulse:IsShown(), "Pulse stops updating")
fails(soundCount == 1, "Plays crisp arrival chime")

py = 0.20
local originalAlert, arrivalText = FP.ScreenAlert
FP.db.alertArrivals = true
FP.ScreenAlert = function(text, hold, kind) if kind == "arrival" then arrivalText = text end end
W.Tick()
fails(arrivalText == "Far North (300yd)", "Opt-in arrival alert uses the cleared waypoint")
FP.db.alertArrivals, FP.ScreenAlert = nil, originalAlert
fails(not hud:IsShown() and hud.pulse:IsShown(), "Final pulse survives the hidden HUD")
hud.pulse._scripts.OnUpdate(hud.pulse, 0.5)
FP.db.waypoint.effects = false
py = 0.50
W.Add(2482, 50, 40)
fails(hud.arrow.glow.alpha == 0, "Effects off suppresses glow")
py = 0.40
W.Tick()
fails(not hud.pulse:IsShown(), "Effects off suppresses pulse")
FP.db.waypoint.effects = true
py = 0.50

-- 4. Different continent (Burning Steppes on Eastern Kingdoms) shows zone name cleanly without error
W.Add(1428, 65.1, 23.9, { title = "Kibler" })
W.Tick()
fails(hud.dist._text:find("Burning Steppes"), "Cross-continent waypoint displays target zone name cleanly")

-- 5. Slash command `/way` parsing (current zone, named zone, clear)
W.ClearAll(true)
W.Command("47.5 74.5 Corrupted Cat Figurine")
fails(W.Count() == 1 and W.Active().title == "Corrupted Cat Figurine", "/way <x> <y> <label> adds waypoint on current map")
W.Command("Desolace 29.1 62.6 Maraudon")
fails(W.Count() == 2, "/way <zone> <x> <y> <label> resolves zone name and adds waypoint")
W.Command("clear")
fails(W.Count() == 0 and not hud:IsShown(), "/way clear hides arrow and clears queue")

-- Battleground-style missing map coordinates. Only trust matching world yards.
local originalPos = C_Map.GetPlayerMapPosition
C_Map.GetPlayerMapPosition = function() return nil end
UnitPosition = function() return 1000, 1000, 0, 1 end
W.Command("50 40")
fails(hud.dist._text:find("100 yd") and hud.arrow._frameIdx == 0, "World position fallback")
fails(not printed[#printed]:find("Mount Hyjal.*Mount Hyjal"), "No duplicate chat location")
UnitPosition = function() return 1100, 1000, 0, 2 end
W.Tick()
fails(W.Count() == 1 and hud.dist._text:find("other map"), "No arrival across instances")
UnitPosition = function() return 0, 0, 0, 1 end
W.Tick()
fails(hud.dist._text:find("position hidden") and not hud.dist._text:find("Hyjal"), "One coordinate line")
UnitPosition = function() error("restricted") end
W.Tick()
fails(W.Count() == 1, "Restricted position keeps waypoint")
UnitPosition, C_Map.GetPlayerMapPosition = nil, originalPos
W.ClearAll(true)

-- 5b. The same battleground under two map IDs: a quest's Alterac Valley (91) while
-- the game puts the player on 1459. Neither has world yards; the names match.
playerMap, px, py, facing = 1459, 0.50, 0.50, 0
W.Add(91, 50, 40, { title = "Proving Grounds: Frostwolf Banner" })
W.Tick()
fails(not hud.dist._text:find("other map") and hud.arrow._frameIdx == 0 and hud.arrow.rim._vc[4] == 1,
    "Same-named map still points, got " .. hud.dist._text)
local dAV, _, sameAV = W.ComputeVector(W.Active())
fails(sameAV and dAV and dAV > 0, "Same-named map gives a distance")
playerMap = 1443 -- Desolace: really a different map
W.Tick()
fails(hud.dist._text:find("other map") and hud.dist._text:find("Alterac Valley"), "Different map says so")
local before = #printed
W.Command("debug")
fails(#printed == before + 4 and printed[#printed]:find("different maps"), "/way debug explains")
-- 5c. Battleground with every position source hidden: the arrow steps aside, keeps
-- the waypoint, notes it once, and comes back after leaving.
local originalPos2 = C_Map.GetPlayerMapPosition
C_Map.GetPlayerMapPosition = function() return nil end
_G.IsInInstance = function() return true, "pvp" end
playerMap = 91
local notes = #printed
W.Tick()
fails(not hud:IsShown() and W.Count() == 1, "Arrow hides in a battleground without a position")
fails(#printed == notes + 1 and printed[#printed]:find("paused"), "One pause note")
W.RefreshHUD()
fails(not hud:IsShown() and #printed == notes + 1, "Still hidden, no repeat note")
C_Map.GetPlayerMapPosition = originalPos2
_G.IsInInstance = function() return false end
playerMap = 1443
W.RefreshHUD()
fails(hud:IsShown(), "Arrow returns after leaving")
_G.IsInInstance = nil
playerMap = 2482
W.ClearAll(true)

-- 6. Coordinate scale is decided once per PAIR (if either value > 1 both are 0..100)
local nx, ny = W.NormCoords(0.8, 45.0)
fails(math.abs(nx - 0.008) < 1e-9 and math.abs(ny - 0.45) < 1e-9, "/way 0.8 45.0 -> (0.8%, 45%), got " .. tostring(nx) .. ", " .. tostring(ny))
nx, ny = W.NormCoords(45.0, 0.8)
fails(math.abs(nx - 0.45) < 1e-9 and math.abs(ny - 0.008) < 1e-9, "/way 45.0 0.8 -> (45%, 0.8%)")
nx, ny = W.NormCoords(0.475, 0.745)
fails(nx == 0.475 and ny == 0.745, "0..1 pair stays 0..1")
nx, ny = W.NormCoords(47.5, 74.5)
fails(math.abs(nx - 0.475) < 1e-9 and math.abs(ny - 0.745) < 1e-9, "0..100 pair scaled")
W.ClearAll(true)
W.Command("0.8 45.0 Tiny X")
fails(math.abs(W.Active().x - 0.008) < 1e-9 and math.abs(W.Active().y - 0.45) < 1e-9, "/way 0.8 45.0 adds (0.8%, 45%)")

-- 7. New waypoint on a map that can't carry a native pin clears our old pin & super-track
local superTrack
C_SuperTrack.SetSuperTrackedUserWaypoint = function(v) superTrack = v end
C_Map.CanSetUserWaypointOnMap = function(m) return m ~= 1428 end
W.ClearAll(true)
W.Add(2482, 50, 40, { title = "Pinnable", quiet = true })
fails(type(userPins[#userPins]) == "table" and userPins[#userPins].map == 2482 and superTrack == true, "pin + super-track on pinnable map")
W.Add(1428, 65.1, 23.9, { title = "Unpinnable", quiet = true })
fails(userPins[#userPins] == "CLEAR" and superTrack == false, "old native pin and super-track cleared when the new map can't take a pin")
W.Add(2482, 50, 40, { title = "Pinnable again", quiet = true })
fails(type(userPins[#userPins]) == "table" and userPins[#userPins].map == 2482 and superTrack == true, "pin re-placed for the next pinnable waypoint")
C_Map.CanSetUserWaypointOnMap = function() return true end

-- 8. Arrow tick: target world position cached, no text/anchor churn when nothing changed
W.ClearAll(true)
px, py = 0.50, 0.50
facing = 0
W.Add(2482, 50, 40, { title = "Quest Giver Name: Some NPC", quiet = true })
W.Tick()
local realWP, wpCalls = C_Map.GetWorldPosFromMapPos, 0
C_Map.GetWorldPosFromMapPos = function(...) wpCalls = wpCalls + 1; return realWP(...) end
local titleSets, distAnchors = 0, 0
local realSetText, realClear = hud.title.SetText, hud.dist.ClearAllPoints
hud.title.SetText = function(self, t) titleSets = titleSets + 1; return realSetText(self, t) end
hud.dist.ClearAllPoints = function(self) distAnchors = distAnchors + 1; return realClear(self) end
for _ = 1, 10 do W.Tick() end
fails(wpCalls == 10, "only the player's world position is looked up per tick (target cached), got " .. wpCalls .. " calls for 10 ticks")
fails(titleSets == 0, "unchanged title is not re-set every tick, got " .. titleSets)
fails(distAnchors == 0, "distance line not re-anchored every tick, got " .. distAnchors)
fails(hud.sub:IsShown() and hud.sub._text:find("Quest Giver Name", 1, true) and hud.title._text:find("Some NPC", 1, true),
    "split label still shown (NPC on line 1, quest on line 2)")
W.Add(2482, 50, 30, { title = "Plain Spot", quiet = true })
fails(titleSets == 1 and distAnchors == 1 and not hud.sub:IsShown(), "new title set once and re-anchored once when the subtitle disappears")
C_Map.GetWorldPosFromMapPos = realWP
hud.title.SetText, hud.dist.ClearAllPoints = realSetText, realClear

-- 9. Quest alerts stack under the arrow instead of popping up over it (and a second pop-up under them)
local L = FP.Layout
local function recordPoints(f)
    function f:SetPoint(p, rel, rp, x, y) self._pt = { p, rel, rp, x, y } end
    function f:ClearAllPoints() self._pt = nil end
    return f
end
-- The real banner no longer stacks (the arrow's default is low on the screen now), so a
-- test banner with the old setup exercises the stacking.
fails(L.huds.alerts == nil or L.huds.alerts.stackBelow == nil, "the real alert banner doesn't stack under the arrow")
L.RegisterHUD({ key = "alerts", label = "Alert Banner", defaultPoint = { "TOP", "TOP", 0, -145 },
    frameName = "EZGGAlertBanner", stackBelow = { "waypoint" } })
local banner = recordPoints(CreateFrame("Frame", "EZGGAlertBanner"))
L.RegisterHUD({ key = "lootReminder", label = "Loot", defaultPoint = { "TOP", "TOP", 0, -205 },
    frameName = "EZGGTestLoot", stackBelow = { "alerts", "waypoint" } })
local loot = recordPoints(CreateFrame("Button", "EZGGTestLoot"))
hud:Show(); banner:Hide(); loot:Show()
L.Restack()
fails(banner._pt and banner._pt[2] == hud and banner._pt[1] == "TOP" and banner._pt[3] == "BOTTOM",
    "alert banner sits under the shown Waypoint Arrow")
fails(loot._pt and loot._pt[2] == hud, "loot reminder sits under the arrow while no alert is up")
banner:Show(); L.Restack()
fails(loot._pt and loot._pt[2] == banner, "loot reminder moves under the alert banner when both pop up")
hud:Hide(); banner:Hide(); L.Restack()
fails(banner._pt and banner._pt[2] == UIParent and banner._pt[5] == -145, "alert banner back at its own spot once the arrow hides")
fails(loot._pt and loot._pt[2] == UIParent and loot._pt[5] == -205, "loot reminder back at its own spot")
-- A HUD the player dragged somewhere is never stacked under, and never moved by stacking
hud:Show(); banner:Show()
FP.db.layout = FP.db.layout or { hud = {}, windows = {} }
FP.db.layout.hud = FP.db.layout.hud or {}
FP.db.layout.hud.waypoint = { point = { "CENTER", "CENTER", 0, 0 } }
L.Restack()
fails(banner._pt[2] == UIParent and banner._pt[5] == -145, "a moved arrow doesn't pull the alert banner with it")
FP.db.layout.hud.waypoint = nil
FP.db.layout.hud.alerts = { point = { "TOPLEFT", "TOPLEFT", 40, -40 } }
banner._pt = "kept"
L.Restack()
fails(banner._pt == "kept", "a banner the player placed is left where they put it")
fails(loot._pt[2] == hud, "loot reminder skips a moved banner and stacks under the arrow")
FP.db.layout.hud.alerts = nil
hud:Hide(); banner:Hide(); loot:Hide()

-- 10. Edit Mode: where movers overlap, the smaller one is on top so both can be grabbed
local function fakeMover(w, h)
    local t = { GetWidth = function() return w end, GetHeight = function() return h end, GetScale = function() return 1 end }
    return { _target = t, _level = 0, IsShown = function() return true end,
        SetFrameLevel = function(self, l) self._level = l end }
end
local savedMovers = L.movers
L.movers = { waypoint = fakeMover(288, 114), alerts = fakeMover(240, 46), lootReminder = fakeMover(300, 52) }
L.LayerMovers()
fails(L.movers.alerts._level > L.movers.waypoint._level and L.movers.lootReminder._level > L.movers.waypoint._level,
    "alert & loot movers layer above the larger arrow mover")
fails(L.movers.alerts._level > L.movers.lootReminder._level, "smallest mover is on top")
L.movers = savedMovers

print("OK waypoint")
