-- Offline unit tests for Core.lua:
--   1. FP:On event dispatch (unknown events return false) and FP:Schedule debounce.
--   2. FP.UnwrapCooldownStart: 32-bit wrapped cooldown starts (the "51 days" Salt Shaker bug).
--   3. Peer version check: one EZGGVer system, "V:x.y.z" wire format, one notice per
--      session, newest peer version remembered, secret prefix/payload ignored.
-- Usage: luajit tools/test-core.lua addon/EZGG

local dir = arg[1] or "addon/EZGG"
local function fails(cond, msg)
    if not cond then
        io.stderr:write("FAIL: " .. tostring(msg) .. "\n")
        os.exit(1)
    end
end

-- Event frame stub: records registrations and lets the test fire events.
local eventFrame
local registered = {}
local KNOWN_EVENTS = {
    ADDON_LOADED = true, PLAYER_LOGIN = true, GROUP_ROSTER_UPDATE = true, CHAT_MSG_ADDON = true,
    TEST_EVENT = true,
}
function CreateFrame()
    local f = { scripts = {} }
    function f:RegisterEvent(ev)
        if not KNOWN_EVENTS[ev] then error("unknown event " .. ev) end
        registered[ev] = (registered[ev] or 0) + 1
    end
    function f:RegisterUnitEvent(ev) return self:RegisterEvent(ev) end
    function f:UnregisterEvent() end
    function f:SetScript(k, fn) self.scripts[k] = fn end
    eventFrame = eventFrame or f
    return f
end
local function fire(ev, ...)
    eventFrame.scripts.OnEvent(eventFrame, ev, ...)
end

-- Timer queue: nothing runs until the test flushes it.
local timers = {}
local now = 1000
function GetTime() return now end
C_Timer = { After = function(d, fn) timers[#timers + 1] = { at = now + d, fn = fn } end }
local function advance(dt)
    now = now + dt
    local due, keep = {}, {}
    for _, t in ipairs(timers) do
        if t.at <= now then due[#due + 1] = t else keep[#keep + 1] = t end
    end
    timers = keep
    for _, t in ipairs(due) do t.fn() end
end

function geterrorhandler() return function(e) error(e, 0) end end
DEFAULT_CHAT_FRAME = { lines = {} }
function DEFAULT_CHAT_FRAME:AddMessage(m) self.lines[#self.lines + 1] = m end
SlashCmdList = {}
local combat = false
function InCombatLockdown() return combat end
function IsInGuild() return true end
function IsInGroup() return false end
function IsInRaid() return false end
local sent, prefixes = {}, {}
C_ChatInfo = {
    SendAddonMessage = function(prefix, msg, channel) sent[#sent + 1] = { prefix = prefix, msg = msg, channel = channel } end,
    RegisterAddonMessagePrefix = function(p) prefixes[p] = (prefixes[p] or 0) + 1 end,
}
C_AddOns = { GetAddOnMetadata = function(_, key) if key == "Version" then return "0.3.44" end end }
function UnitClass() return "Mage", "MAGE" end
function UnitPowerType() return 0 end
local secrets = {}
function issecretvalue(v) return secrets[v] == true end

local FP = {}
assert(loadfile(dir .. "/Core.lua"))("EZGG", FP)

-- 1. FP:On / FP:Schedule
fails(FP:On("NOT_A_REAL_EVENT", function() end) == false, "FP:On returns false for an event the client doesn't know")
local seen = 0
fails(FP:On("TEST_EVENT", function() seen = seen + 1 end) == true, "FP:On returns true for a known event")
fire("TEST_EVENT")
fails(seen == 1, "FP:On handler runs on its event")

local runs = 0
for _ = 1, 5 do FP:Schedule("burst", 0.15, function() runs = runs + 1 end) end
fails(runs == 0, "FP:Schedule doesn't run before its delay")
advance(0.2)
fails(runs == 1, "FP:Schedule merges a burst of calls into one run, got " .. runs)
FP:Schedule("burst", 0.15, function() runs = runs + 1 end)
advance(0.2)
fails(runs == 2, "FP:Schedule runs again once the previous run has fired")

-- 2. FP.UnwrapCooldownStart
local unwrap = FP.UnwrapCooldownStart
fails(type(unwrap) == "function", "FP.UnwrapCooldownStart exists")
fails(unwrap(990) == 990, "Normal cooldown start is unchanged")
fails(unwrap(now + 30) == now + 30, "Start slightly ahead of GetTime (within 60s) is unchanged")
fails(unwrap(0) == 0, "Zero start (no cooldown) is unchanged")
local wrapped = (now - 3600) + 4294967.296 -- started an hour ago, before the PC booted
local fixed = unwrap(wrapped)
fails(math.abs(fixed - (now - 3600)) < 1e-3, "Wrapped start is moved back by 2^32 ms, got " .. tostring(fixed))
local remaining = (fixed + 3 * 86400) - now
fails(remaining > 2.9 * 86400 and remaining < 3 * 86400, "3-day cooldown shows under 3 days left, not ~51 days")
fails(unwrap(nil) == nil, "nil passes through")

-- 3. Version check
fire("ADDON_LOADED", "EZGG")
fails(prefixes.EZGGVer == 1, "EZGGVer prefix registered exactly once, got " .. tostring(prefixes.EZGGVer))
fire("PLAYER_LOGIN")
fire("GROUP_ROSTER_UPDATE")
advance(10)
local verMsgs = {}
for _, m in ipairs(sent) do if m.prefix == "EZGGVer" then verMsgs[#verMsgs + 1] = m end end
fails(#verMsgs == 1 and verMsgs[1].msg == "V:0.3.44" and verMsgs[1].channel == "GUILD",
    "Login + roster update send one 'V:0.3.44' guild ping, got " .. #verMsgs)

-- In combat the ping waits instead of being dropped.
sent = {}
now = now + 120
combat = true
fire("GROUP_ROSTER_UPDATE")
advance(5)
fails(#sent == 0, "No version ping is sent in combat")
combat = false
advance(11)
fails(#sent == 1 and sent[1].msg == "V:0.3.44", "Version ping is sent after combat ends")

local function notices()
    local n = 0
    for _, l in ipairs(DEFAULT_CHAT_FRAME.lines) do
        if l:find("newer version", 1, true) or l:find("out of sync", 1, true) then n = n + 1 end
    end
    return n
end
fire("CHAT_MSG_ADDON", "EZGGVer", "V:0.3.8", "GUILD", "Old")
fails(notices() == 0 and FP.newestPeerVersion == nil, "Older peer version prints nothing")
fire("CHAT_MSG_ADDON", "EZGGVer", "V:0.4.0", "GUILD", "Newer")
fails(notices() == 1, "Newer peer version prints exactly one notice (one system), got " .. notices())
fails(DEFAULT_CHAT_FRAME.lines[#DEFAULT_CHAT_FRAME.lines]:find("0.4.0", 1, true)
    and DEFAULT_CHAT_FRAME.lines[#DEFAULT_CHAT_FRAME.lines]:find("0.3.44", 1, true),
    "Notice names the new and the installed version")
fire("CHAT_MSG_ADDON", "EZGGVer", "V:0.5.1", "GUILD", "Newest")
fails(notices() == 1, "Second newer peer doesn't print again this session")
fails(FP.newestPeerVersion == "0.5.1", "Newest peer version is remembered for /ezgg version, got " .. tostring(FP.newestPeerVersion))
secrets["V:9.9.9"] = true
fire("CHAT_MSG_ADDON", "EZGGVer", "V:9.9.9", "GUILD", "Secret")
fails(FP.newestPeerVersion == "0.5.1", "Secret payload is ignored")

-- 4. Hiding Blizzard's and Questie's trackers is on by default, switched on once for older characters
EZGGCharDB = nil
fire("ADDON_LOADED", "EZGG")
fails(FP.db.tracker.hideBlizzTracker == true, "New character hides other trackers")
EZGGCharDB = { tracker = { hideBlizzTracker = false } }
fire("ADDON_LOADED", "EZGG")
fails(FP.db.tracker.hideBlizzTracker == true, "Older character saved with it off is switched on once")
FP.db.tracker.hideBlizzTracker = false
fire("ADDON_LOADED", "EZGG")
fails(FP.db.tracker.hideBlizzTracker == false, "Unticking it afterwards is kept")

-- 5. Who you share an Auction House with: the ruleset on Forever (empty realm name), else the realm
do
    local on = {}
    IsLoggedIn = nil
    GetRealmName = function() return "" end
    fails(FP.Realm() == "", "no realm and no game rules: unknown")
    Enum = Enum or {}
    Enum.GameRule = { PvPRuleset = 1, RPRuleset = 2, HardcoreRuleset = 3 }
    C_GameRules = { IsGameRuleActive = function(id) return on[id] == true end }
    fails(FP.Realm() == "PvE", "no rule active is the normal ruleset")
    on = { [1] = true }; fails(FP.Realm() == "PvP", "PvP")
    on = { [2] = true }; fails(FP.Realm() == "RP", "RP")
    on = { [1] = true, [2] = true }; fails(FP.Realm() == "RP-PvP", "RP-PvP")
    on = { [1] = true, [3] = true }; fails(FP.Realm() == "Hardcore", "Hardcore")
    GetRealmName = function() return "Whitemane" end
    fails(FP.Realm() == "Whitemane", "a named realm wins")
    UnitFactionGroup = function() return "Neutral" end
    fails(FP.Faction() == nil, "no faction picked yet")
    UnitNameUnmodified = function() return "Zug", "Cannons" end
    fails(FP.CharacterName() == "Zug Cannons", "full name on Forever")
    UnitNameUnmodified = function() return "Zug" end
    fails(FP.CharacterName() == "Zug", "just the name elsewhere")
end

do
    local received
    FP.Market = {DisenchantCommand=function(text) received=text end}
    SlashCmdList.EZGG("de block |Hitem:4314|h[Test Gear]|h")
    fails(received == "block |Hitem:4314|h[Test Gear]|h", "disenchant command preserves item links")
    SlashCmdList.EZGG("disenchant reset 4314")
    fails(received == "reset 4314", "disenchant alias")
end
print("OK core")
