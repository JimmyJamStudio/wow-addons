-- Offline test of Queue.lua (queue pop timer bars) with stubbed WoW APIs.
--   luajit tools/test-queue.lua addon/EZGG
local dir = (arg[1] or "addon/EZGG") .. "/"
local handlers, printed = {}, {}
local FP = { db = {} }
function FP:On(ev, fn) handlers[ev] = handlers[ev] or {}; table.insert(handlers[ev], fn) end
function FP:Print(m) printed[#printed + 1] = m end
function FP:Schedule(_, _, fn) fn() end
local function fire(ev, ...) for _, fn in ipairs(handlers[ev] or {}) do fn(ev, ...) end end
local function fails(c, m) if not c then print("FAIL: " .. m); os.exit(1) end end
local function lastPrint() return printed[#printed] or "" end

local created = {}
local function mock(name)
    local f = { shown = true, text = "", attrs = {}, scripts = {}, name = name }
    return setmetatable(f, { __index = function(t, k)
        if k == "Show" then return function(s) s.shown = true end end
        if k == "Hide" then return function(s) s.shown = false end end
        if k == "IsShown" then return function(s) return s.shown end end
        if k == "SetText" then return function(s, x) s.text = x end end
        if k == "SetAttribute" then return function(s, a, v) s.attrs[a] = v end end
        if k == "GetAttribute" then return function(s, a) return s.attrs[a] end end
        if k == "GetWidth" then return function() return 250 end end
        if k == "GetHeight" then return function() return 24 end end
        if k == "GetLeft" then return function() return 100 end end
        if k == "GetTop" then return function() return 800 end end
        if k == "GetEffectiveScale" then return function() return 1 end end
        if k == "CreateTexture" or k == "CreateFontString" then return function() return mock() end end
        if k == "SetScript" then return function(s, ev, fn) s.scripts[ev] = fn end end
        return function() end
    end })
end
function CreateFrame(_, name, _, template)
    local f = mock(name)
    f.template = template
    created[#created + 1] = f
    if name then _G[name] = f end
    return f
end
UIParent = mock()
GameTooltip = mock()
local borders = {}
FP.Theme = {
    C = { HUD_BG = {}, ACCENT_BORDER = "accentBorder", ACCENT = "accent", GOLD = "gold" },
    MEDIA = { BAR_FILL = "fill" },
    Backdrop = function() end,
    SetBorderColor = function(f, c) borders[f] = c end,
}
local hud
FP.Layout = { RegisterHUD = function(spec) hud = spec end, ApplyHUD = function() end }

local t = 1000
function GetTime() return t end
local combat = false
function InCombatLockdown() return combat end
local flashed = 0
function FlashClientIcon() flashed = flashed + 1 end
SOUNDKIT = { RAID_WARNING = 8959 }
local sounds = 0
function PlaySound() sounds = sounds + 1 end
function UnitFactionGroup() return "Horde" end

-- Queues: [i] = { status, name, secondsLeft }
local Q_ = {}
function GetMaxBattlefieldID() return 3 end
function GetBattlefieldStatus(i) local q = Q_[i]; if q then return q[1], q[2] end return "none" end
function GetBattlefieldPortExpiration(i) local q = Q_[i]; return q and q[3] or 0 end

-- The game's PvP ready dialog
PVPReadyDialog = mock("PVPReadyDialog")
PVPReadyDialog.enterButton = mock("enter")
PVPReadyDialog.shown = false
PVPReadyDialog.HookScript = function() end

assert(loadfile(dir .. "Queue.lua"))("EZGG", FP)
local Q = FP.Queue
fails(hud and hud.key == "queueBars", "registers its HUD spot")

-- 1. Nothing queued: no bars
fire("PLAYER_ENTERING_WORLD")
fails(next(Q.pops) == nil, "nothing popped")

-- 2. Warsong Gulch pops with 80s: one bar, with the name and time
Q_[1] = { "confirm", "Warsong Gulch", 80 }
PVPReadyDialog.shown = true; PVPReadyDialog.activeIndex = 1
fire("UPDATE_BATTLEFIELD_STATUS", 1)
fails(Q.pops.bg1 and Q.pops.bg1.kind == "wsg", "WSG pop recorded")
fails(flashed == 1, "taskbar icon flashed")
local r1 = Q.rows[1]
fails(r1 and r1.shown and r1.label.text == "Warsong Gulch", "bar shows the name")
fails(r1.time.text == "1:20", "bar shows 1:20, got " .. tostring(r1.time.text))
fails(r1.clicker.template == "SecureActionButtonTemplate", "click goes through a secure button")
fails(r1.clicker.attrs.type == "click" and r1.clicker.attrs.clickbutton == PVPReadyDialog.enterButton, "clicks the game's Enter button")
fails(r1.clicker.shown and r1.clickable, "secure button sits over the bar")

-- 3. Time passes: the countdown follows the game's clock
t = t + 30; Q_[1][3] = 50
Q.Tick()
fails(r1.time.text == "0:50", "counts down: " .. tostring(r1.time.text))
fails(sounds == 0, "no warning yet")
t = t + 40
Q.Tick()
fails(r1.time.text:find("0:10", 1, true) and r1.time.text:find("|cff", 1, true), "red under 15s: " .. r1.time.text)
fails(sounds == 1, "one warning sound at 15s")
Q.Tick()
fails(sounds == 1, "only one warning")

-- 4. Alterac Valley pops too: two bars; the dialog shows WSG, so only WSG's bar clicks
Q_[2] = { "confirm", "Alterac Valley", 80 }
fire("UPDATE_BATTLEFIELD_STATUS", 2)
local r2 = Q.rows[2]
fails(r2 and r2.shown and r2.label.text == "Alterac Valley" and Q.pops.bg2.kind == "av", "AV bar under WSG")
fails(r1.clickable and not r2.clickable and not r2.clicker.shown, "AV can't click while the dialog shows WSG")
-- The dialog moves on to AV
PVPReadyDialog.activeIndex = 2
Q.Tick()
fails(r2.clickable and not r1.clickable, "AV's bar takes the click now")

-- 5. WSG accepted (status goes active): its bar goes, AV moves up
Q_[1] = { "active", "Warsong Gulch", 0 }
fire("UPDATE_BATTLEFIELD_STATUS", 1)
fails(Q.pops.bg1 == nil, "WSG gone")
fails(Q.rows[1].label.text == "Alterac Valley" and not Q.rows[2].shown, "AV moved up, second bar hidden")
fails(not Q.rows[2].clicker.shown, "second secure button hidden")

-- 6. A pop in combat: the timer shows; the secure button can't be moved until after
Q_[2] = nil
fire("UPDATE_BATTLEFIELD_STATUS", 2)
fails(next(Q.pops) == nil and not _G.EZGGQueueBars.shown, "all clear, holder hidden")
combat = true
Q_[3] = { "confirm", "Arathi Basin", 80 }
PVPReadyDialog.activeIndex = 3
fire("UPDATE_BATTLEFIELD_STATUS", 3)
local r = Q.rows[1]
fails(r.shown and r.label.text == "Arathi Basin" and Q.pops.bg3.kind == "ab", "AB timer shows in combat")
fails(not r.clicker.shown, "secure button untouched in combat")
r.scripts.OnClick(r)
fails(lastPrint():find("during a fight", 1, true), "clicking says to use the popup: " .. lastPrint())
combat = false
fire("PLAYER_REGEN_ENABLED")
fails(r.clicker.shown and r.clickable, "after the fight the bar takes clicks")

-- 7. Expiry without the game telling us: the bar drops 2s after 0
Q_[3][3] = 0   -- game gives no time
t = t + 79
Q.Tick()
fails(Q.pops.bg3, "still there at 0:01")
t = t + 3
Q.Tick()
fails(Q.pops.bg3 == nil, "dropped after running out")
Q_[3] = nil

-- 8. Popup-style invite (StaticPopup) is found by its queue number
PVPReadyDialog.shown = false; PVPReadyDialog.activeIndex = nil
StaticPopup1 = mock("StaticPopup1"); StaticPopup1.which = "CONFIRM_BATTLEFIELD_ENTRY"; StaticPopup1.data = 2
StaticPopup1.button1 = mock("sp1b1")
Q_[2] = { "confirm", "Alterac Valley", 120000 }   -- milliseconds on some clients
fire("UPDATE_BATTLEFIELD_STATUS", 2)
fails(Q.pops.bg2.total == 120, "milliseconds read as seconds: " .. Q.pops.bg2.total)
fails(Q.rows[1].clicker.attrs.clickbutton == StaticPopup1.button1, "clicks the popup's Enter Battle button")
Q_[2] = nil; StaticPopup1 = nil
fire("UPDATE_BATTLEFIELD_STATUS", 2)

-- 9. Dungeon Finder
LFGDungeonReadyDialog = mock("LFGDungeonReadyDialog"); LFGDungeonReadyDialog.enterButton = mock("lfgEnter")
function GetLFGProposal() return true, 1, 1, 1, "Ragefire Chasm" end
local restored, at = 0
FP.Layout.ApplyHUD=function() restored=restored+1 end
function EZGGQueueBars:SetPoint(...) at={...} end
fire("LFG_PROPOSAL_SHOW")
fails(at and at[1]=="TOP" and at[5]==760, "Timer clears the invite by 16 units")
function LFGDungeonReadyDialog:GetEffectiveScale() return 1.25 end
function EZGGQueueBars:GetEffectiveScale() return 0.8 end
Q.Tick()
fails(at[5]==(776*1.25-16)/0.8,"Dialog and timer scales are independent")
LFGDungeonReadyDialog.GetEffectiveScale=nil
EZGGQueueBars.GetEffectiveScale=nil
function LFGDungeonReadyDialog:GetTop() return 30 end
function UIParent:GetHeight() return 900 end
Q.Tick()
fails(at[5]==70,"Timer flips above a low invite")
fails(Q.pops.lfg and Q.rows[1].label.text == "Ragefire Chasm" and Q.rows[1].time.text == "0:40", "Dungeon Finder bar, 40s")
fails(Q.rows[1].clicker.attrs.clickbutton == LFGDungeonReadyDialog.enterButton, "clicks the dungeon's Enter button")
fire("LFG_PROPOSAL_SUCCEEDED")
fails(restored==1,"Restore saved timer placement after invite")
at=nil
function LFGDungeonReadyDialog:GetLeft() return 700 end
fire("LFG_PROPOSAL_SHOW")
fails(not at,"Leave a clear timer alone")
fire("LFG_PROPOSAL_FAILED")
fails(Q.pops.lfg == nil, "gone when the group forms")

-- 10. Turned off: pops are tracked but no bars
Q.Config().shown = false
Q_[1] = { "confirm", "Warsong Gulch", 80 }
fire("UPDATE_BATTLEFIELD_STATUS", 1)
fails(Q.pops.bg1 and not _G.EZGGQueueBars.shown, "no bars while off")
Q.Config().shown = true
Q.Refresh()
fails(Q.rows[1].shown and Q.rows[1].label.text == "Warsong Gulch", "bars back when on")
Q_[1] = nil; fire("UPDATE_BATTLEFIELD_STATUS", 1)

-- 11. Preview (move mode / /ezgg queue test): a sample bar, never clickable
hud.preview()
fails(Q.rows[1].shown and Q.rows[1].label.text:find("example", 1, true), "preview bar")
fails(not Q.rows[1].clicker.shown, "preview isn't clickable")
t = t + 200; Q.Tick()
fails(Q.pops.preview, "preview doesn't expire on its own")
hud.endPreview()
fails(next(Q.pops) == nil and not _G.EZGGQueueBars.shown, "preview gone")

-- 12. Names and kinds; status line
fails(Q.KindOf("Nagrand Arena") == "arena" and Q.KindOf("Arathi Basin") == "ab" and Q.KindOf("Mystery") == "bg", "kinds")
fails(Q.Format(65) == "1:05" and Q.Format(0) == "0:00", "time format")
Q.Status()
fails(lastPrint():find("Queue pop timers are on", 1, true), "status: " .. lastPrint())

-- 13. Battleground rep bar
local watched = 70          -- Thorium Brotherhood
local inBG = false
FP.UI = { InPvPMatch = function() return inBG end }
local NAMES = { [70] = "Thorium Brotherhood", [729] = "Frostwolf Clan", [889] = "Warsong Outriders" }
C_Reputation = {
    GetWatchedFactionData = function() if watched then return { factionID = watched, name = NAMES[watched] } end end,
    SetWatchedFactionByID = function(id) watched = id end,
    SetWatchedFactionByIndex = function(i) if i == 0 then watched = nil end end,
}
fire("PLAYER_ENTERING_WORLD")
fails(FP.db.pvp.lastWatched == 70, "remembers the faction watched outside")
inBG = true; watched = 729      -- the game switches to Frostwolf in Alterac Valley
fire("UPDATE_FACTION")
fails(watched == 70, "Thorium Brotherhood back on the rep bar in the battleground")
watched = 729; fire("UPDATE_FACTION")
fails(watched == 70, "and again if the game switches it back")
inBG = false; fire("ZONE_CHANGED_NEW_AREA")
fails(watched == 70 and FP.db.pvp.lastWatched == 70, "outside again, still Thorium")
-- Nothing watched before: the bar stays empty
watched = nil; fire("UPDATE_FACTION")
fails(FP.db.pvp.lastWatched == false, "remembers nothing watched")
inBG = true; watched = 889; fire("UPDATE_FACTION")
fails(watched == nil, "no rep bar in the battleground")
inBG = false; fire("ZONE_CHANGED_NEW_AREA")
-- Watching a battleground faction on purpose before going in: left alone
watched = 729; fire("UPDATE_FACTION")
inBG = true; fire("UPDATE_FACTION")
fails(watched == 729, "chosen battleground faction left alone")
inBG = false; fire("ZONE_CHANGED_NEW_AREA")
-- Turned off
watched = 70; fire("UPDATE_FACTION")
Q.PvPConfig().hideRep = false
inBG = true; watched = 729; fire("UPDATE_FACTION")
fails(watched == 729, "setting off: the game's switch stays")
inBG = false

print("test-queue: OK")
