-- Offline unit tests for Theme.lua (HUD styles/fonts/FormatObjective/ShortXP)
-- and Goals.lua (Zone Quest Tracker, cross-zone promotion, de-dup, prereq tags,
-- per-section collapse, combat safety, and Blizzard ObjectiveTrackerFrame hiding).

local dir = arg[1] or "addon/EZGG"
local function fails(cond, msg)
    if not cond then
        io.stderr:write("FAIL: " .. tostring(msg) .. "\n")
        os.exit(1)
    end
end

-- Minimal WoW Frame / FontString / Texture stub with parent/show/alpha/script tracking.
local createdFrames = {}
local function makeRegion(kind)
    local r = { _kind = kind, _shown = true, _alpha = 1, _text = "", _w = 100, _h = 14, _font = nil, _fontSize = 11, _fontFlags = "" }
    function r:SetAllPoints() end
    function r:ClearAllPoints() end
    function r:SetPoint() end
    function r:SetSize(w, h) self._w, self._h = w or 0, h or 0 end
    function r:SetWidth(w) self._w = w or 0 end
    function r:SetHeight(h) self._h = h or 0 end
    function r:GetWidth() return self._w end
    function r:GetHeight() return self._h end
    function r:GetStringWidth() return #tostring(self._text or "") * 5 end
    function r:GetStringHeight() return 12 end
    function r:SetColorTexture(cr, cg, cb, ca) self._color = { cr, cg, cb, ca } end
    function r:SetTexture(t) self._tex = t end
    function r:SetTexCoord() end
    function r:SetText(t) self._text = t or "" end
    function r:GetText() return self._text end
    function r:SetTextColor() end
    function r:SetJustifyH() end
    function r:SetWordWrap() end
    function r:SetFontObject(f) self._fontObj = f end
    function r:SetFont(p, s, fl) self._font, self._fontSize, self._fontFlags = p, s, fl or "" end
    function r:SetShadowOffset() end
    function r:SetShadowColor() end
    function r:Show() self._shown = true end
    function r:Hide() self._shown = false end
    function r:SetShown(v) self._shown = v and true or false end
    function r:IsShown() return self._shown end
    function r:SetAlpha(a) self._alpha = a end
    function r:GetAlpha() return self._alpha end
    return r
end

local function makeFrame(ftype, name, parent, template)
    local f = makeRegion(ftype or "Frame")
    f._name, f._parent, f._template = name, parent, template
    f._scripts, f._attrs, f._scale, f._level = {}, {}, 1, 1
    f._left, f._right, f._top, f._bottom = 100, 340, 600, 300
    function f:SetFrameStrata(s) self._strata = s end
    function f:SetFrameLevel(l) self._level = l end
    function f:GetFrameLevel() return self._level end
    function f:SetScale(s) self._scale = s end
    function f:GetScale() return self._scale end
    function f:GetEffectiveScale() return self._scale end
    function f:SetClampedToScreen() end
    function f:SetMovable() end
    function f:SetResizable() end
    function f:SetResizeBounds() end
    function f:EnableMouse() end
    function f:EnableMouseWheel() end
    function f:RegisterForDrag() end
    function f:RegisterForClicks() end
    function f:SetScrollChild(c) self._scrollChild = c end
    function f:SetVerticalScroll(v) self._vscroll = v end
    function f:GetVerticalScroll() return self._vscroll or 0 end
    function f:GetLeft() return self._left end
    function f:GetRight() return self._right end
    function f:GetTop() return self._top end
    function f:GetBottom() return self._bottom end
    function f:GetPoint() return "TOPLEFT", UIParent, "TOPLEFT", 100, -100 end
    function f:StartMoving() end
    function f:StartSizing() end
    function f:StopMovingOrSizing() end
    function f:SetAttribute(k, v)
        if InCombatLockdown() and self._template == "SecureActionButtonTemplate" then
            error("ADDON_ACTION_BLOCKED: SetAttribute in combat")
        end
        self._attrs[k] = v
    end
    function f:Show()
        if InCombatLockdown() and self._template == "SecureActionButtonTemplate" then
            error("ADDON_ACTION_BLOCKED: Show SecureActionButton in combat")
        end
        self._shown = true
        if self._scripts.OnShow then self._scripts.OnShow(self) end
    end
    function f:Hide()
        if InCombatLockdown() and self._template == "SecureActionButtonTemplate" then
            error("ADDON_ACTION_BLOCKED: Hide SecureActionButton in combat")
        end
        self._shown = false
        if self._scripts.OnHide then self._scripts.OnHide(self) end
    end
    function f:SetScript(ev, fn) self._scripts[ev] = fn end
    function f:HookScript(ev, fn)
        local prev = self._scripts[ev]
        self._scripts[ev] = function(...)
            if prev then prev(...) end
            fn(...)
        end
    end
    function f:CreateTexture() return makeRegion("Texture") end
    function f:CreateFontString() return makeRegion("FontString") end
    function f:SetFontString(fs) self._fs = fs end
    function f:GetFontString() return self._fs end
    function f:SetNormalFontObject() end
    function f:SetHighlightFontObject() end
    function f:SetDisabledFontObject() end
    function f:SetEnabled(v) self._enabled = v end
    function f:IsEnabled() return self._enabled ~= false end
    function f:SetCooldown() end
    function f:Clear() end
    if name then _G[name] = f end
    createdFrames[#createdFrames + 1] = f
    return f
end

function CreateFrame(ftype, name, parent, template) return makeFrame(ftype, name, parent, template) end
UIParent = makeFrame("Frame", "UIParent")
UISpecialFrames = {}
StaticPopupDialogs = {}
GameTooltip = makeFrame("GameTooltip", "GameTooltip")
function GameTooltip:SetOwner() end
function GameTooltip:AddLine() end
function GameTooltip:SetText() end
function tinsert(t, v) t[#t + 1] = v end
local nowTime = 100
function GetTime() return nowTime end
local inCombat = false
function InCombatLockdown() return inCombat end
function hooksecurefunc(tbl, name, fn)
    local orig = tbl[name]
    tbl[name] = function(...) local r = orig and orig(...); fn(...); return r end
end
C_Timer = { After = function(_, fn) if fn then fn() end end }

-- Stub ObjectiveTrackerFrame (WoW Forever's protected default tracker)
ObjectiveTrackerFrame = makeFrame("Frame", "ObjectiveTrackerFrame")
ObjectiveTrackerFrame._shown = true

-- Stub FP namespace & events
local events = {}
local FP = {
    db = {
        goals = {},
        bank = { all = {} },
        tracker = { zoneQuests = true, showTrackedInZones = false, autoCollapseZones = true, hideBlizzTracker = true },
        hudStyle = "glass",
        hudFont = "sans",
        hudFontSize = "normal",
        alertStyle = "banner",
        counter = { locked = false },
    },
    ZONES = {
        [51]   = { 1427, "Searing Gorge" },
        [33]   = { 1434, "Stranglethorn Vale" },
        [1637] = { 1454, "Orgrimmar" },
        [46]   = { 1428, "Burning Steppes" },
        [440]  = { 1446, "Tanaris" },
    },
}
function FP:On(ev, fn) events[ev] = events[ev] or {}; events[ev][#events[ev] + 1] = fn end
function FP:Fire(ev, ...) for _, fn in ipairs(events[ev] or {}) do fn(ev, ...) end end
function FP:Print() end
function FP:Schedule(_, _, fn) if fn then fn() end end

FP.Crafting = {
    Lib = function() return { GetRecipes = function() return {} end } end,
    Professions = function() return {} end,
    IsLearned = function() return false end,
    Inventory = function() return {}, {} end,
    ReagentSource = function() return nil end,
    Craftable = function() return false end,
    MaxCrafts = function() return 0, 0 end,
}
FP.Merchant = {
    CurrentArea = function() return currentAreaID end,
    MapForArea = function(a) return FP.ZONES[a] and FP.ZONES[a][1] end,
}
FP.Dungeons = {
    TrackerLines = function() return {}, {}, {} end,
    SetTrackerLines = function() return {}, {}, {} end,
    TrackedQuestRoles = function()
        -- Quest 4024 is a main tracked BRD quest (should be de-duped); 3906 is a BRD prereq (kept with [Blackrock Depths pre]!)
        return { [4024] = "Blackrock Depths" }, { [3906] = "Blackrock Depths" }
    end,
    QuestXP = function(id) return ({ [5001] = 6350, [5002] = 10000, [3906] = 5100 })[id] or 0 end,
}
FP.Attune = {
    TrackerLines = function() return {}, {}, {} end,
    TrackedQuestRoles = function() return { [6566] = "Onyxia's Lair" } end,
}

-- Quest Log & QuestieDB stubs
local currentZone = "Searing Gorge"
currentAreaID = 51
function GetRealZoneText() return currentZone end
function GetZoneText() return currentZone end
function UnitXPMax() return 100000 end
function GetQuestDifficultyColor(lvl) return { r = 1, g = 0.82, b = 0 } end

local questLogEntries = {
    { isHeader = true, title = "Orgrimmar" },
    -- Cross-zone quest: filed under Orgrimmar, but its unfinished objective NPC spawns in Searing Gorge (area 51)!
    { isHeader = false, questID = 5001, title = "Cross-Zone Golems", level = 52, suggestedGroup = 0 },
    { isHeader = true, title = "Burning Steppes" },
    -- Dungeon prereq quest: kept in Burning Steppes with [Blackrock Depths pre] badge
    { isHeader = false, questID = 3906, title = "Disharmony of Flame", level = 52, suggestedGroup = 0 },
    -- Tracked dungeon main quest: should be de-duped out of Zone Quests!
    { isHeader = false, questID = 4024, title = "A Taste of Flame", level = 58, suggestedGroup = 0 },
    -- Tracked attunement quest: should be de-duped out of Zone Quests!
    { isHeader = false, questID = 6566, title = "What the Wind Carries", level = 56, suggestedGroup = 0 },
    { isHeader = true, title = "Searing Gorge" },
    -- Native Searing Gorge completed quest (ready to turn in!)
    { isHeader = false, questID = 5002, title = "Caught!", level = 50, suggestedGroup = 0 },
}
local questComplete = { [5002] = true }
local questObjs = {
    [5001] = { { text = "4/10 Heavy War Golem slain", finished = false } },
    [3906] = { { text = "0/1 Overmaster Pyron slain", finished = false } },
    [5002] = { { text = "1/1 Outhouse Key", finished = true } },
}
local questTags = {
    [3906] = { tagID = 81, tagName = "Dungeon" },
    [5001] = { tagID = 1, tagName = "Elite" },
}
C_QuestLog = {
    GetNumQuestLogEntries = function() return #questLogEntries end,
    GetInfo = function(i) return questLogEntries[i] end,
    IsComplete = function(id) return questComplete[id] == true end,
    GetQuestObjectives = function(id) return questObjs[id] or {} end,
    GetQuestTagInfo = function(id) return questTags[id] end,
}
_G.LibQuestieDB = {
    Quest = {
        objectives = function(id)
            if id == 5001 then return { { { 5854, "Heavy War Golem" } } } end
            return {}
        end,
        finishedBy = function(id)
            if id == 5002 then return { { 8479 } } end
            if id == 5001 then return { { 4949 } } end
            return {}
        end,
    },
    Npc = {
        name = function(id) return ({ [5854] = "Heavy War Golem", [8479] = "Kalaran Windblade", [4949] = "Thrall" })[id] end,
        spawns = function(id)
            if id == 5854 then return { [51] = { { 45.2, 55.1 } } } end   -- Searing Gorge
            if id == 8479 then return { [51] = { { 39.1, 39.0 } } } end   -- Searing Gorge
            if id == 4949 then return { [1637] = { { 31.6, 37.8 } } } end -- Orgrimmar
        end,
    },
}

assert(loadfile(dir .. "/Theme.lua"))("EZGG", FP)
assert(loadfile(dir .. "/Goals.lua"))("EZGG", FP)
local T = FP.Theme
local G = FP.Goals

-- 1. Theme formatting tests: FP.ShortXP & FP.FormatObjective
fails(FP.ShortXP(6350) == "6.4k", "ShortXP rounds 6350 half-up to 6.4k, got " .. tostring(FP.ShortXP(6350)))
fails(FP.ShortXP(10000) == "10k", "ShortXP formats 10000 as 10k, got " .. tostring(FP.ShortXP(10000)))
fails(FP.ShortXP(510) == "510", "ShortXP formats 510 as 510")
fails(FP.XPBadge(6350) == " |cffb48eff6.4k XP|r", "XP badge says XP: " .. tostring(FP.XPBadge(6350)))
fails(FP.XPBadge(0) == "" and FP.XPBadge(nil) == "", "No XP, no badge")
local f0 = FP.FormatObjective({ text = "0/15 Anvilrage Guardsman slain", finished = false })
local f4 = FP.FormatObjective({ text = "Anvilrage Guardsman slain: 4/15", finished = false })
local f15 = FP.FormatObjective({ text = "15/15 Anvilrage Guardsman slain", finished = true })
fails(f0:find("|cffffffff0|r|cff7c8594/|r|cffffd24015|r", 1, true), "FormatObjective shows white 0 / warm gold 15: " .. tostring(f0))
fails(f4:find("|cffffffff4|r|cff7c8594/|r|cff4de6c815|r", 1, true), "FormatObjective shows white 4 / bright teal 15: " .. tostring(f4))
fails(f15:find("|cff33f29e15/15|r", 1, true), "FormatObjective highlights done 15/15 in emerald: " .. tostring(f15))

-- 2. HUD Style & Font presets
local testFrame = makeFrame("Frame")
T.Backdrop(testFrame, T.C.HUD_BG, T.C.BORDER_MED, T.C.ACCENT)
T.ApplyHUDStyle(testFrame, "minimal")
fails(testFrame._fpBg._color[4] == 0 and not testFrame._fpAccent:IsShown(), "Minimal HUD style makes background transparent and hides accent bar")
T.ApplyHUDStyle(testFrame, "solid")
fails(testFrame._fpBg._color[4] >= 0.95 and testFrame._fpAccent:IsShown(), "Solid HUD style restores opaque background and accent bar")

local testFS = testFrame:CreateFontString()
FP.db.hudFont, FP.db.hudFontSize, FP.db.hudStyle = "sans", "large", "glass"
T.ApplyHUDFont(testFS, "section")
fails(testFS._font == "Fonts\\ARIALN.TTF" and testFS._fontSize == 18, "Arial Narrow Large section font is 18px, got " .. tostring(testFS._fontSize))
FP.db.hudFont, FP.db.hudFontSize = "classic_outline", "normal"
T.ApplyHUDFont(testFS, "row")
fails(testFS._font == "Fonts\\FRIZQT__.TTF" and testFS._fontSize == 13 and testFS._fontFlags == "OUTLINE",
    "Classic Bold Normal row font is 13px OUTLINE")

-- 3. Alert banner "chat" mode skips on-screen alert frame
FP.db.alertStyle = "chat"
FP.ScreenAlert("Should not show")
fails(not _G.EZGGAlertBanner or not _G.EZGGAlertBanner:IsShown(), "alertStyle='chat' suppresses on-screen alert banner")
FP.db.alertStyle = "minimal"
FP.ScreenAlert("Floating alert test")
fails(_G.EZGGAlertBanner and _G.EZGGAlertBanner:IsShown() and _G.EZGGAlertBanner.card._fpBg._color[4] == 0,
    "alertStyle='minimal' shows transparent floating alert banner")

-- 3b. Alert banner fade: per frame only alpha changes; text/size rebuild only when the set of alerts changes.
do
    local banner = _G.EZGGAlertBanner
    local onUpdate = banner._scripts.OnUpdate
    fails(onUpdate, "Alert banner runs an OnUpdate while an alert is showing")
    local textSets, sizeSets = 0, 0
    local origSetText, origSetSize = banner.text.SetText, banner.SetSize
    banner.text.SetText = function(self, t) textSets = textSets + 1; return origSetText(self, t) end
    banner.SetSize = function(self, w, h) sizeSets = sizeSets + 1; return origSetSize(self, w, h) end
    local start = nowTime
    for i = 1, 30 do nowTime = start + i * 0.05; onUpdate(banner, 0.05) end
    fails(textSets == 0 and sizeSets == 0, "Steady alert frames don't rebuild text/size (text " .. textSets .. ", size " .. sizeSets .. ")")
    FP.ScreenAlert("Second alert")
    fails(textSets == 1 and banner.text._text:find("Second alert", 1, true) and banner.text._text:find("Floating alert test", 1, true),
        "A new alert rebuilds the text once with both alerts")
    nowTime = start + 4.4 -- first alert fading
    onUpdate(banner, 0.05)
    fails(textSets == 1 and banner._alpha == 1, "Fading the older alert only changes alpha while a newer one holds")
    nowTime = start + 4.85 -- first alert gone
    onUpdate(banner, 0.05)
    fails(textSets == 2 and not banner.text._text:find("Floating alert test", 1, true),
        "An expired alert drops out of the text")
    nowTime = start + 1.5 + 4.4 -- second alert fading
    onUpdate(banner, 0.05)
    fails(textSets == 2 and banner._alpha > 0 and banner._alpha < 1, "Fade lowers alpha without rebuilding text")
    nowTime = start + 10
    onUpdate(banner, 0.05)
    fails(not banner:IsShown() and banner._scripts.OnUpdate == nil, "Banner hides and stops its OnUpdate when every alert expired")
    banner.text.SetText, banner.SetSize = origSetText, origSetSize
    -- A longer hold (the post-kill LOOT banner uses 10 s) outlasts a normal 4 s alert
    nowTime = start + 20
    FP.ScreenAlert("LOOT Boss!", 10)
    FP.ScreenAlert("Quest kill 1/10")
    nowTime = start + 20 + 6
    banner._scripts.OnUpdate(banner, 0.05)
    fails(banner:IsShown() and banner._alpha == 1 and banner.text._text:find("LOOT Boss!", 1, true)
        and not banner.text._text:find("Quest kill", 1, true), "10 s alert still fully shown after the 4 s one expired")
    nowTime = start + 20 + 11
    banner._scripts.OnUpdate(banner, 0.05)
    fails(not banner:IsShown(), "10 s alert gone after its hold and fade")
    nowTime = start
end

-- 3c. Category styling, timing, duplicate suppression and quiet combat.
do
    local f = EZGGAlertBanner
    local start, wasCombat, oldPlay, oldKit = nowTime, InCombatLockdown, PlaySound, SOUNDKIT
    local oldTitle, chimes = C_QuestLog.GetTitleForQuestID, 0
    C_QuestLog.GetTitleForQuestID = function() return "Proving Grounds" end
    FP.db.alertStyle, FP.db.alertDuration = "banner", 2
    FP.db.sound, FP.db.alertChime = true, true
    SOUNDKIT = { MAP_PING = 1 }
    PlaySound = function() chimes = chimes + 1 end
    FP:Fire("QUEST_TURNED_IN", 5001, 620, 72)
    local update = f._scripts.OnUpdate
    fails(f.card.heading._text == "QUEST COMPLETE" and f.text._text:find("Proving Grounds")
        and f.text._text:find("620 XP"), "Quest title and actual XP")
    fails(f.card.offset == 10 and f._alpha == 0, "Entrance starts offset from saved anchor")
    nowTime = start + 0.2
    update()
    fails(f.card.offset == 0 and f._alpha == 1, "Settles into saved position")
    FP:Fire("QUEST_TURNED_IN", 5001, 620, 72)
    fails(chimes == 1 and not f.text._text:find("Grounds.*Grounds"), "No duplicate row or chime")
    nowTime = start + 2.9
    update()
    fails(not f:IsShown(), "Two-second duration respected")
    FP:Fire("QUEST_TURNED_IN", 5002, 0)
    fails(not f.text._text:find("XP"), "No XP text when none awarded")
    FP.ScreenAlert("Time-sensitive loot", 10, "loot")
    FP.ScreenAlert("Mooncloth", nil, "craft")
    FP.ScreenAlert("Nearby node", nil, "discovery")
    fails(f.card.heading._text == "LOOT REMINDER" and not f.text._text:find("Nearby node"), "Priority protects timed messages")
    FP.db.alertQuietCombat = true
    InCombatLockdown = function() return true end
    update()
    fails(f.text._text == "Time-sensitive loot", "Quiet mode drops routine alerts only")
    FP.ScreenAlert("Restock", nil, "restock")
    FP.ScreenAlert("Delete blocked", nil, "warning")
    fails(f.card.heading._text == "ITEM PROTECTION" and not f.text._text:find("Restock"), "Protection remains visible in combat")
    nowTime = start + 15
    update()
    fails(not f:IsShown() and not f._scripts.OnUpdate, "No idle updates")
    FP.db.alertQuietCombat, FP.db.alertDuration, FP.db.alertChime, FP.db.sound = nil, nil, nil, nil
    InCombatLockdown, PlaySound, SOUNDKIT = wasCombat, oldPlay, oldKit
    FP.db.alertQuests = false
    FP:Fire("QUEST_TURNED_IN", 5001, 620)
    fails(not f:IsShown(), "Turn-ins can be disabled")
    FP.db.alertQuests = nil
    FP.db.alertStyle = "compact"
    FP:Fire("QUEST_TURNED_IN", 5001, 620)
    fails(not f.card.icon:IsShown() and not f.card.heading:IsShown() and f.text._text:find("620 XP"),
        "Compact keeps the reward inline")
    FP.db.alertStyle = "chat"
    update()
    fails(not f:IsShown() and not f._scripts.OnUpdate, "Changing to chat clears active alerts")
    FP.db.alertStyle = "banner"
    C_QuestLog.GetTitleForQuestID, nowTime = oldTitle, start
end

-- 4. Zone Quest Tracker: cross-zone promotion, de-dup, prereq tags, [52D] tag, auto-collapse other zones!
FP.db.hudStyle, FP.db.hudFont, FP.db.hudFontSize = "glass", "sans", "normal"
G.Update()
local tracker = _G.EZGGGoalTracker
fails(tracker and tracker:IsShown(), "Tracker frame builds and shows active zone quests")
local out = tracker._out
fails(out and #out >= 4, "Tracker populated rows, got " .. tostring(out and #out))

-- Searing Gorge must be the FIRST section (floated to top as current zone, expanded!)
fails(out[1].section and out[1].text:find("Searing Gorge") and out[1].text:find("here"),
    "Current zone Searing Gorge floats to top with 'here' tag: " .. tostring(out[1].text))

-- Both Caught! (5002) AND promoted Cross-Zone Golems (5001 from Orgrimmar!) must appear under Searing Gorge!
local sawCaught, sawPromoted, sawDupMain, sawDupAttune, sawBurningHdr, sawPreHidden = false, false, false, false, false, true
for _, row in ipairs(out) do
    if row.text:find("Caught!") and row.sub and row.sub:find("Turn in here") then sawCaught = true end
    if row.text:find("Cross%-Zone Golems") and row.text:find("%[52%+%]") and row.sub and row.sub:find("from Orgrimmar") then sawPromoted = true end
    if row.text:find("A Taste of Flame") then sawDupMain = true end
    if row.text:find("What the Wind Carries") then sawDupAttune = true end
    if row.section and row.text:find("Burning Steppes") and row.secCollapsed then sawBurningHdr = true end
    if row.text:find("Disharmony of Flame") then sawPreHidden = false end
end
local function focusVisible(id)
    for _, r in ipairs(tracker.rows) do
        if r.hit:IsShown() and r.hit.questID == id and r.focusBand:IsShown() then return true end
    end
end
fails(focusVisible(5002), "Turn-in has a highlight")
FP.db.hudStyle = "minimal"
G.Update()
fails(not focusVisible(5002), "Minimal mode clears reused highlight")
FP.db.hudStyle = "glass"
G.Update()
fails(sawCaught, "Completed native Searing Gorge quest shows 'Turn in here'")
fails(sawPromoted, "Cross-zone quest from Orgrimmar with Searing Gorge objective promotes into Searing Gorge with [52+] & '(from Orgrimmar)'")
fails(not sawDupMain, "Tracked dungeon main quest A Taste of Flame is de-duped from Zone Quests")
fails(not sawDupAttune, "Tracked attunement quest What the Wind Carries is de-duped from Zone Quests")
fails(sawBurningHdr and sawPreHidden, "Non-current zone Burning Steppes auto-collapses by default")

-- Instance views use temporary collapse state and preserve the normal HUD.
do
    local kind, resting = "pvp", false
    function IsInInstance() return kind ~= "none", kind end
    function IsResting() return resting end
    local config, oldLines = FP.db.tracker, FP.Dungeons.TrackerLines
    local size, collapsed = config.size, config.collapsedSections
    config.size, config.collapsedSections = {410, 600}, {["dg:sample"]=true}
    FP.Crafting.TrackerCooldownLines = function()
        return {"Salt"}, {"salt"}, {{section=true}}
    end
    FP.Dungeons.LIST = {{key="sample", name=currentZone}}
    FP.Dungeons.TrackerLines = function()
        return {"Dungeon", "Caught!"}, {"sample"}, {{section=true}, {questID=5002}}
    end
    local function findRow(key)
        for _, row in ipairs(tracker._out) do
            if row.secKey == key or row.text:find(key, 1, true) then return row end
        end
    end
    FP:Fire("PLAYER_ENTERING_WORLD")
    fails(tracker._out[1].secIsCurZone and findRow("Caught!"), "PvP floats current objectives")
    fails(not tracker._out[1].text:find("here"), "Focused header omits redundant location tag")
    fails(not findRow("cd:salt") and not findRow("dg:sample"), "Unrelated sections folded")
    fails(tracker:GetHeight() < 600 and config.size[2] == 600, "Focus shrinks without overwriting height")
    config.size[1] = 190
    G.Update()
    fails(tracker.hdrTitle:GetText():find("/40") and not tracker.hdrTitle:GetText():find("Battleground"),
        "Narrow header preserves log count")
    config.size[1] = 410
    findRow("Professions").onClick()
    fails(findRow("cd:salt") and not findRow("dg:sample"), "Only clicked group opens")
    tracker._out[1].onClick()
    fails(not findRow("Caught!"), "Focused zone can still collapse")
    for _, instance in ipairs({"party", "raid"}) do
        kind = instance
        G.Update()
        fails(tracker._out[1].secKey == "dg:sample" and not tracker._out[1].secCollapsed, "Local dungeon expanded")
        local copies = 0
        for _, row in ipairs(tracker._out) do if row.questID == 5002 then copies = copies+1 end end
        fails(copies == 1, "No duplicate local dungeon quest")
    end
    kind = "none"
    FP:Fire("PLAYER_ENTERING_WORLD")
    fails(tracker._out[1].secKey == "cd:salt" and findRow("dg:sample").secCollapsed and findRow("Caught!"),
        "Normal ordering and collapse state restored")
    fails(tracker:GetHeight() == 600, "Saved height restored")
    config.worldFocus = true
    G.Update()
    fails(tracker._out[1].secIsCurZone, "Optional open-world focus")
    resting, config.restFocus = true, true
    FP:Fire("PLAYER_UPDATE_RESTING")
    fails(tracker._out[1].secKey == "cd:salt" and findRow("Other quests"), "Resting prioritizes professions")
    kind, config.instanceFocus = "pvp", false
    G.Update()
    fails(not findRow("Other quests") and findRow("cd:salt"), "Instance focus can be disabled")
    config.worldFocus, config.restFocus, config.instanceFocus = nil, nil, nil
    config.size, config.collapsedSections = size, collapsed
    FP.Crafting.TrackerCooldownLines, FP.Dungeons.LIST, FP.Dungeons.TrackerLines = nil, nil, oldLines
    IsInInstance, IsResting = nil, nil
    G.Update()
end

-- For Great Honor follows only the unfinished mark for this battleground.
do
    local oldZone, oldCount = currentZone, GetItemCount
    local kind = "pvp"
    function IsInInstance() return kind == "pvp", kind end
    local q = {questID = 8367, title = "For Great Honor", level = 60}
    table.insert(questLogEntries, 2, q) -- Orgrimmar
    local function location()
        G.Update()
        local section, found, detail
        for _, row in ipairs(tracker._raw) do
            if row.section then section = row.secKey end
            if row.questID == q.questID then
                fails(not found, "Only one honor quest row")
                found, detail = section, row.sub
            end
        end
        return found, detail
    end
    for _, id in ipairs({8367, 8388}) do
        q.questID = id
        for _, zone in ipairs({"Alterac Valley", "Arathi Basin", "Warsong Gulch", "Darkspear Islands"}) do
            currentZone = zone
            local mark = {text = zone .. " Mark of Honor: 1/3", finished = false}
            questObjs[id] = {{text = "Other mark: 0/3"}, mark}
            local where, detail = location()
            fails(where == "zone:" .. zone and detail:find(zone) and not detail:find("Other mark"), "Focus " .. zone)
            mark.finished = true
            fails(location() == "zone:Orgrimmar", "Local marks finished")
            mark.finished, mark.numFulfilled, mark.numRequired = false, 3, 3
            fails(location() == "zone:Orgrimmar", "Completed counts override stale flags")
        end
        questObjs[id] = nil
    end
    function GetItemCount(id) if id == 274895 then return 2 end end
    fails(location() == "zone:Darkspear Islands", "Missing objective uses Darkspear bag count")
    questComplete[q.questID] = true
    fails(location() == "zone:Orgrimmar", "Ready to turn in stays with warbringer")
    questComplete[q.questID] = nil
    kind = "none"
    currentZone = oldZone
    fails(location() == "zone:Orgrimmar", "Leaving restores log placement")
    table.remove(questLogEntries, 2)
    IsInInstance, GetItemCount = nil, oldCount
    G.Update()
end

-- Left-click Burning Steppes header to expand it -> Disharmony of Flame shows with [52D] and [Blackrock Depths pre]!
for _, row in ipairs(out) do
    if row.section and row.text:find("Burning Steppes") and row.onClick then
        row.onClick()
        break
    end
end
local sawExpandedPre = false
for _, row in ipairs(tracker._out) do
    if row.text:find("Disharmony of Flame") and row.text:find("%[52D%]") and row.text:find("%[Blackrock Depths pre%]") then
        sawExpandedPre = true
    end
end
fails(sawExpandedPre, "Left-clicking Burning Steppes expands it and shows Disharmony of Flame with [52D] and [Blackrock Depths pre]")

-- With "Dungeon quests in zone list too" OFF, tracked dungeon / attunement quests stay out of
-- the (now expanded) Burning Steppes section...
local function findRow(pat)
    for _, row in ipairs(tracker._out) do
        if not row.section and row.text:find(pat) then return row end
    end
end
fails(not findRow("A Taste of Flame") and not findRow("What the Wind Carries"),
    "showTrackedInZones=false de-dups tracked dungeon & attunement quests even in an expanded zone")
-- ...and with it ON (the default for new players) they're listed under their zone too, tagged.
FP.db.tracker.showTrackedInZones = nil
G.Update()
local dgRow, attRow = findRow("A Taste of Flame"), findRow("What the Wind Carries")
fails(dgRow and dgRow.text:find("%[Blackrock Depths%]") and dgRow.tipBody:find("Blackrock Depths section", 1, true),
    "Default: tracked dungeon quest also shows under its zone with a [Blackrock Depths] tag")
fails(attRow and attRow.text:find("%[Onyxia's Lair%]"),
    "Default: tracked attunement quest also shows under its zone with an [Onyxia's Lair] tag")
local preRow = findRow("Disharmony of Flame")
fails(preRow and preRow.text:find("%[Blackrock Depths pre%]") and not preRow.text:find("%[Blackrock Depths%]"),
    "Dungeon prereq keeps its [Blackrock Depths pre] tag only")
FP.db.tracker.showTrackedInZones = false
G.Update()

-- 5. Cross-zone destination grouping: standing in Tanaris (440), a quest logged under Orgrimmar whose objective
--    is in Searing Gorge (51) groups directly under "Searing Gorge" (even before traveling there!) when groupByDest is ON.
currentZone, currentAreaID = "Tanaris", 440
questComplete[5001] = false
FP.db.tracker.groupByDest = true
FP.db.tracker.autoCollapseZones = false
FP:Fire("ZONE_CHANGED_NEW_AREA")
G.Update()
local curSec, foundUnderDest = nil, false
for _, row in ipairs(tracker._out) do
    if row.section then curSec = row.text end
    if row.text:find("Cross%-Zone Golems") and curSec and curSec:find("Searing Gorge") and row.sub and row.sub:find("from Orgrimmar") then
        foundUnderDest = true
    end
end
fails(foundUnderDest, "Group by destination zone places Orgrimmar quest under Searing Gorge while standing in Tanaris")

-- Turning groupByDest OFF puts it back under Orgrimmar (its Quest Log zone) while standing in Tanaris.
FP.db.tracker.groupByDest = false
G.Update()
local curSecOff, foundUnderLog = nil, false
for _, row in ipairs(tracker._out) do
    if row.section then curSecOff = row.text end
    if row.text:find("Cross%-Zone Golems") and curSecOff and curSecOff:find("Orgrimmar") then
        foundUnderLog = true
    end
end
fails(foundUnderLog, "Disabling groupByDest returns quest to its Quest Log zone (Orgrimmar)")
FP.db.tracker.groupByDest = true
FP.db.tracker.autoCollapseZones = true

-- Cross-zone travel: move to Orgrimmar after completing Cross-Zone Golems -> pops up under Orgrimmar as 'Turn in here: Thrall'!
questComplete[5001] = true
currentZone, currentAreaID = "Orgrimmar", 1637
FP:Fire("ZONE_CHANGED_NEW_AREA")
fails(tracker._out[1].text:find("Orgrimmar") and tracker._out[1].text:find("here"), "Traveling to Orgrimmar floats Orgrimmar to top")
local sawTurnInOrg = false
for _, row in ipairs(tracker._out) do
    if row.text:find("Cross%-Zone Golems") and row.sub and row.sub:find("Turn in here") and row.sub:find("Thrall") then
        sawTurnInOrg = true
    end
end
fails(sawTurnInOrg, "Completed quest pops up in Orgrimmar with 'Turn in here: Thrall'")

-- 6. Combat safety: collapsing/updating tracker in combat MUST succeed with ZERO SecureActionButton errors!
inCombat = true
local okCombat, errCombat = pcall(function()
    tracker._out[1].onClick()
    G.Update()
end)
fails(okCombat, "Tracker collapse & live updates succeed in combat without ADDON_ACTION_BLOCKED: " .. tostring(errCombat))
inCombat = false
FP:Fire("PLAYER_REGEN_ENABLED")

-- 7. Blizzard's ObjectiveTrackerFrame is made invisible, never hidden: Hide()/Show() from add-on
--    code taints Blizzard's layout, and then bag items can't be right-clicked ("blocked by EZGG").
FP.db.tracker.hideBlizzTracker = true
G.ApplyExternalTrackerHide()
fails(ObjectiveTrackerFrame:IsShown() and ObjectiveTrackerFrame:GetAlpha() == 0, "hideBlizzTracker makes ObjectiveTrackerFrame invisible without hiding it")
ObjectiveTrackerFrame:SetAlpha(1)
ObjectiveTrackerFrame:Hide()
ObjectiveTrackerFrame:Show()
fails(ObjectiveTrackerFrame:IsShown() and ObjectiveTrackerFrame:GetAlpha() == 0, "OnShow hook keeps it invisible when Blizzard shows it again")
FP.db.tracker.hideBlizzTracker = false
G.ApplyExternalTrackerHide()
fails(ObjectiveTrackerFrame:IsShown() and ObjectiveTrackerFrame:GetAlpha() == 1, "Unchecking hideBlizzTracker makes it visible again")

-- 7b. Questie builds its tracker late: EZGG finds it without needing a tracker refresh
FP.db.tracker.hideBlizzTracker = true
QuestieLoader = {}
local realSchedule, waits = FP.Schedule, 0
function FP:Schedule(key, delay, fn)
    if key ~= "questietracker" then return realSchedule(self, key, delay, fn) end
    waits = waits + 1
    if waits == 3 then
        Questie_BaseFrame = makeFrame("Frame", "Questie_BaseFrame")
        Questie_BaseFrame:Show()
    end
    fn()
end
local realUpdate = G.Update
G.Update = function() end
FP:Fire("PLAYER_ENTERING_WORLD")
G.Update = realUpdate
FP.Schedule = realSchedule
fails(waits == 3 and not Questie_BaseFrame:IsShown(), "Questie's late tracker is hidden as soon as it exists")
Questie_BaseFrame:Show()
fails(not Questie_BaseFrame:IsShown(), "and stays hidden when Questie shows it again")
FP.db.tracker.hideBlizzTracker = false
G.ApplyExternalTrackerHide()
fails(Questie_BaseFrame:IsShown() and Questie_BaseFrame:GetAlpha() == 1, "turning the option off brings it back")
Questie_BaseFrame:Hide() -- closed by Questie itself
G.ApplyExternalTrackerHide()
fails(not Questie_BaseFrame:IsShown(), "a tracker Questie closed itself is not forced open")

-- 8. Failed quest renders red [FAILED] badge and failed rail
questLogEntries[#questLogEntries + 1] = { isHeader = false, questID = 5099, title = "Escort Gone Wrong", level = 51, isFailed = true }
currentZone, currentAreaID = "Searing Gorge", 51
FP:Fire("ZONE_CHANGED_NEW_AREA")
G.Update()
local sawFailed = false
for _, row in ipairs(tracker._out) do
    if row.text:find("%[FAILED%]") and row.text:find("Escort Gone Wrong") and row.rail == "failed" then
        sawFailed = true
    end
end
fails(sawFailed, "Failed quest shows red [FAILED] badge and failed rail")

-- 9. Party Quest Sync (FP.PartySync): batch receive, delta Q:, removal R:, tracker Party: line, ShareMissing & roster prune
local sentAddon = {}
local pushedQuests = {}
local inParty = true
function GetNormalizedRealmName() return "Cannons" end
function IsInGroup() return inParty end
function IsInRaid() return false end
function UnitName(u)
    if u == "player" then return "Zugzug" end
    if u == "party1" then return "Bob" end
    if u == "party2" then return "Alice" end
end
function UnitExists(u) return inParty and (u == "party1" or u == "party2") end
function UnitClass(u) if u == "party1" then return "Hunter", "HUNTER" elseif u == "party2" then return "Mage", "MAGE" end end
RAID_CLASS_COLORS = { HUNTER = { r = 0.67, g = 0.83, b = 0.45 }, MAGE = { r = 0.25, g = 0.78, b = 0.92 } }
C_ChatInfo = {
    RegisterAddonMessagePrefix = function() end,
    SendAddonMessage = function(p, m, ch) sentAddon[#sentAddon + 1] = { prefix = p, msg = m, ch = ch } end,
}
C_QuestLog.IsPushableQuest = function(id) return id == 5002 or id == 5001 end
local selectedQuest
C_QuestLog.SetSelectedQuest = function(id) selectedQuest = id end
function QuestLogPushQuest() pushedQuests[#pushedQuests + 1] = selectedQuest end

local PS = FP.PartySync
fails(PS ~= nil, "FP.PartySync module loaded")
FP:Fire("CHAT_MSG_ADDON", "EZGGQSync", "Q:5002=1:", "WHISPER", "Bob-Cannons")
FP:Fire("CHAT_MSG_ADDON", "EZGGQSync", "Q:5002=1:", "PARTY", "Bob-Elsewhere")
fails(PS.PeerCount() == 0, "Ignore wrong channel and non-members")
FP:Fire("CHAT_MSG_ADDON", "EZGGQSync", "B:1/1:5002=0:0/1;5001=1:", "PARTY", "Bob")
PS.OnMessage("B:1/1:5002=1:1/1", "Alice-Cannons")
fails(PS.PeerCount() == 2, "PartySync tracks 2 synced teammates (Bob & Alice)")

local pLine = PS.FormatPartyLine(5002)
fails(pLine and pLine:find("Alice") and pLine:find("Done") and pLine:find("Bob") and pLine:find("0/1"),
    "FormatPartyLine shows both teammates' progress: " .. tostring(pLine))

-- Delta update: Bob advances to 1/1 & completes 5002
PS.OnMessage("Q:5002=1:1/1", "Bob-Cannons")
local pLine2 = PS.FormatPartyLine(5002)
fails(pLine2 and pLine2:find("Bob") and pLine2:find("Done") and pLine2:find("|cff33f29eParty:|r", 1, true),
    "When all synced teammates finish, Party label turns emerald: " .. tostring(pLine2))

-- Tracker renders the Party: line right under Caught! (5002)
G.Update()
local sawPartyOnTracker = false
for _, row in ipairs(tracker._out) do
    if row.text:find("Caught!") and row.sub and row.sub:find("Party:") and row.sub:find("Bob") then
        sawPartyOnTracker = true
    end
end
fails(sawPartyOnTracker, "HUD Tracker displays synced Party: progress line on shared quest")

-- Dungeon presence & ShareMissing: Alice lacks 5001, so ShareMissing shares 5001 (not 5002 which both have!)
local pres = PS.QuestPresence(5001)
fails(pres and #pres.have == 1 and #pres.missing == 1, "QuestPresence detects 1 have (Bob) and 1 missing (Alice) for 5001")
local sharedN = PS.ShareMissing({ name = "Test Dungeon", quests = { { id = 5001, title = "Cross-Zone Golems" }, { id = 5002, title = "Caught!" } } })
fails(sharedN == 1 and pushedQuests[1] == 5001, "ShareMissing shares only the missing pushable quest (5001), shared=" .. tostring(sharedN))

-- Removal packet R:5001 clears Bob's quest; leaving group prunes all peers
PS.OnMessage("R:5001", "Bob-Cannons")
fails(PS.FormatPartyLine(5001) == nil, "Removal packet R:5001 clears Bob's quest")
local originalName = UnitName
function UnitFullName(u)
    if u == "party2" then return "Bob", "Elsewhere" end
    return originalName(u)
end
FP:Fire("GROUP_ROSTER_UPDATE")
PS.OnMessage("Q:5002=1:", "Bob-Elsewhere")
fails(PS.Peers()["Bob-Cannons"] and PS.Peers()["Bob-Elsewhere"], "Same name on two realms")
UnitFullName = nil

-- 9b. Teammates' quests we don't have: ask for names (N:), get them (I:), show them
sentAddon = {}
FP:Fire("CHAT_MSG_ADDON", "EZGGQSync", "Q:7777=0:3/10,0/5", "PARTY", "Bob-Cannons")
local asked
for _, m in ipairs(sentAddon) do
    if m.prefix == "EZGGQInfo" and m.msg == "N:7777" then asked = true end
end
fails(asked, "A teammate's unknown quest is requested once on the info prefix")
local beforeN = #sentAddon
FP:Fire("CHAT_MSG_ADDON", "EZGGQSync", "Q:7777=0:4/10,0/5", "PARTY", "Bob-Cannons")
fails(#sentAddon == beforeN, "The same quest isn't requested again right away")
local early = PS.TheirQuests()
fails(#early == 1 and early[1].id == 7777 and early[1].title == nil and early[1].peers[1].text:find("4/10", 1, true),
    "Before its name arrives the quest still lists with progress")

FP:Fire("CHAT_MSG_ADDON", "EZGGQInfo", "I:7777~Kobold Trouble~mKobold Vermin~iWax Candle", "PARTY", "Bob-Cannons")
local theirs = PS.TheirQuests()
fails(#theirs == 1 and theirs[1].title == "Kobold Trouble", "Quest name arrives: " .. tostring(theirs[1] and theirs[1].title))
local ptext = theirs[1].peers[1].text
fails(theirs[1].peers[1].name == "Bob" and ptext:find("Kobold Vermin", 1, true) and ptext:find("4/10", 1, true)
    and ptext:find("Wax Candle", 1, true) and ptext:find("0/5", 1, true), "Objectives are named: " .. ptext)
fails(PS.TheirQuests()[2] == nil, "Quests in our own log aren't listed as teammates' quests")

G.Update()
local sawHdr, sawRow = false, false
for _, row in ipairs(tracker._out) do
    if row.section and row.text:find("Party quests", 1, true) then sawHdr = true end
    if row.text:find("Kobold Trouble", 1, true) and row.sub and row.sub:find("Bob", 1, true) and row.sub:find("Kobold Vermin", 1, true) then
        sawRow = true
        fails(row.questID == nil, "Party quest rows carry no questID (no duplicate Party line)")
    end
end
fails(sawHdr and sawRow, "Tracker shows a Party quests section with Bob's quest")
FP.db.tracker = FP.db.tracker or {}
FP.db.tracker.partyQuests = false
G.Update()
for _, row in ipairs(tracker._out) do
    fails(not row.text:find("Party quests", 1, true), "Teammates' quests toggle hides the section")
end
FP.db.tracker.partyQuests = nil

local needs = PS.MobNeeds("Kobold Vermin")
fails(needs and needs[1].title == "Kobold Trouble" and needs[1].lines[1]:find("Bob", 1, true) and needs[1].lines[1]:find("4/10", 1, true),
    "Mob tooltip: Bob still needs Kobold Vermin")
fails(PS.MobNeeds("kobold vermin") ~= nil, "Mob match ignores case")
fails(PS.MobNeeds("Wax Candle") == nil, "Item objectives don't match mobs")
fails(PS.MobNeeds("Kobold Vermin", { [7777] = true }) == nil, "Quests already shown from our own log are skipped")
FP:Fire("CHAT_MSG_ADDON", "EZGGQSync", "Q:7777=1:10/10,5/5", "PARTY", "Bob-Cannons")
fails(PS.MobNeeds("Kobold Vermin") == nil, "Finished objectives don't show on tooltips")
fails(PS.TheirQuests()[1].peers[1].text:find("Ready to turn in", 1, true), "Finished teammate quest reads Ready to turn in")

-- We answer requests for quests in our log, and only those
sentAddon = {}
PS.OnInfoMessage("N:5002,9999", "Bob-Cannons")
fails(#sentAddon == 1 and sentAddon[1].prefix == "EZGGQInfo" and sentAddon[1].msg:find("^I:5002~Caught!"),
    "N: request answered with our quest's name: " .. tostring(sentAddon[1] and sentAddon[1].msg))
PS.OnInfoMessage("N:5002", "Bob-Cannons")
fails(#sentAddon == 1, "A repeat request soon after isn't answered twice")
PS.OnInfoMessage("N:5001", "Stranger-Cannons")
fails(#sentAddon == 1, "Requests from outside the group are ignored")

-- Encoding: long names are cut on a whole character, labels stay aligned
local enc = PS.EncodeInfo(1, { title = string.rep("\195\169", 40), labels = { { t = "monster", text = "Gnoll slain: 0/5" }, { t = "event", text = "Explore the~cave" } } })
fails(#enc <= 250, "Info message fits one addon message")
local dq, di = PS.DecodeInfo(enc)
fails(dq == 1 and #di.title == 60 and di.objs[1].t == "m" and di.objs[1].label == "Gnoll"
    and di.objs[2].t == "x" and di.objs[2].label == "Explore the cave", "Info round trip: " .. enc)

inParty = false
FP:Fire("GROUP_ROSTER_UPDATE")
fails(PS.PeerCount() == 0, "Leaving group prunes all synced party peers")

-- 10. Unaccepted quest-starting items in bags (e.g. quest letters/notes!)
--     Case A: Item matches a tracked Attunement row -> enriches row with "Open in bags:" + clickable useItem!
--     Case B: Unmatched quest-starting item in bags -> pops up a crisp "Quest Items in Bags" alert strip!
FP.Attune.TrackerLines = function()
    return { "Onyxia's Lair", "Get: The Testament of Rexxar" },
           { [1] = "onyxia" },
           { [1] = { section = true }, [2] = { questID = 6568, sub = "Myranda the Hag", rail = "ready" } }
end
local bagItems = {
    [1] = { id = 16870, qid = 6568, name = "Rexxar's Letter" },        -- matches tracked attune quest 6568!
    [2] = { id = 11116, qid = 3884, name = "A Mangled Journal" },      -- standalone bag quest starter!
}
C_Container = {
    GetContainerNumSlots = function(b) return b == 0 and 2 or 0 end,
    GetContainerItemID = function(b, s) return b == 0 and bagItems[s] and bagItems[s].id or nil end,
    GetContainerItemQuestInfo = function(b, s)
        local it = b == 0 and bagItems[s]
        return it and { isQuestItem = true, questID = it.qid, isActive = false } or { isQuestItem = false }
    end,
}
FP.Items = { Name = function(id) for _, it in pairs(bagItems) do if it.id == id then return it.name end end end }
NUM_BAG_SLOTS = 0
G.Update()
local sawStandaloneBag, sawAttuneEnriched = false, false
for _, row in ipairs(tracker._out) do
    if row.text:find("A Mangled Journal") and row.useItem == 11116 then sawStandaloneBag = true end
    if row.questID == 6568 and row.sub and row.sub:find("Open in bags:") and row.sub:find("Rexxar's Letter") and row.useItem == 16870 then
        sawAttuneEnriched = true
    end
end
fails(sawStandaloneBag, "Unmatched quest-starting item in bags appears with clickable useItem")
fails(sawAttuneEnriched, "Attunement row with matching starter item in bags shows 'Open in bags: Rexxar's Letter' + clickable useItem")

-- 11. Quest-Completeness Invariant: EVERY non-hidden, non-deduped quest in C_QuestLog MUST appear
--     in the tracker under either its default Quest Log zone or its destination/target zone
--     (including custom WoW: Forever quests missing from QuestieDB like 'Show Me the Money!' in Booty Bay,
--      subzone headers matching GetSubZoneText(), and collapsed Blizzard Quest Log header detection).
local currentSubZone = ""
function GetSubZoneText() return currentSubZone end
questLogEntries[#questLogEntries + 1] = { isHeader = true, title = "Booty Bay" }
questLogEntries[#questLogEntries + 1] = { isHeader = false, questID = 83929, title = "Show Me the Money!", level = 60, suggestedGroup = 0 }
questObjs[83929] = { { text = "0/1 Tarnished Undermine Real", finished = false } }
-- Also add a collapsed Blizzard Quest Log header with a hidden quest (numQuests > visible)
-- AND a Midnight-style collapsed header whose quests ARE still visible (must NOT trigger a false warning!).
questLogEntries[#questLogEntries + 1] = { isHeader = true, title = "Duskwood", isCollapsed = true }
questLogEntries[#questLogEntries + 1] = { isHeader = false, questID = 83931, title = "Visible Under Collapsed", level = 60, suggestedGroup = 0 }
questObjs[83931] = { { text = "0/1 Test Item", finished = false } }
questLogEntries[#questLogEntries + 1] = { isHeader = true, title = "Winterspring", isCollapsed = true }
local origGetNum = C_QuestLog.GetNumQuestLogEntries
C_QuestLog.GetNumQuestLogEntries = function()
    local vis = 0
    for _, e in ipairs(questLogEntries) do if not e.isHeader then vis = vis + 1 end end
    return #questLogEntries, vis + 1 -- +1 genuinely hidden quest inside Winterspring!
end

local expandedArg = nil
function ExpandQuestHeader(idx) expandedArg = idx end

-- Verify subzone match: standing in Stranglethorn Vale (subzone: Booty Bay) floats 'Booty Bay' to top as 'here'!
currentZone, currentSubZone, currentAreaID = "Stranglethorn Vale", "Booty Bay", 33
FP.db.tracker.autoCollapseZones = true
FP.db.tracker.groupByDest = true
FP:Fire("ZONE_CHANGED_NEW_AREA")
G.Update()
local sawBootyHere, sawShowMeMoney, sawCollapsedWarn = false, false, false
for _, row in ipairs(tracker._out) do
    if row.section and row.text:find("Booty Bay") and row.text:find("here") then sawBootyHere = true end
    if row.questID == 83929 and row.text:find("Show Me the Money!", 1, true) then sawShowMeMoney = true end
    if row.text:find("collapsed Quest Log header") and row.sub and row.sub:find("Winterspring") and not row.sub:find("Duskwood") then
        sawCollapsedWarn = true
        if row.onClick then row.onClick() end
    end
end
fails(sawBootyHere, "Subzone 'Booty Bay' matches GetSubZoneText() and floats to top as 'here'")
fails(sawShowMeMoney, "Custom Forever quest 'Show Me the Money!' (not in QuestieDB) appears under Booty Bay")
fails(sawCollapsedWarn and expandedArg == 0, "Collapsed Blizzard Quest Log header with hidden quest surfaces 1-click expand row (and ignores headers whose quests are already visible)")

-- When numQuests == visibleQuests (all quests already exposed by Midnight 12.0), collapsed banner MUST NOT show!
C_QuestLog.GetNumQuestLogEntries = function()
    local vis = 0
    for _, e in ipairs(questLogEntries) do if not e.isHeader then vis = vis + 1 end end
    return #questLogEntries, vis
end
G.Update()
local sawFalseCollapsed = false
for _, row in ipairs(tracker._out) do
    if row.text:find("collapsed Quest Log header") then sawFalseCollapsed = true end
end
fails(not sawFalseCollapsed, "No false collapsed-header banner when C_QuestLog already returns all quests")
C_QuestLog.GetNumQuestLogEntries = origGetNum

-- Full inventory invariant: with autoCollapseZones=false, EVERY active non-deduped quest in questLogEntries
-- must appear in tracker._out under BOTH groupByDest=true (target zone) AND groupByDest=false (default log zone)!
local deduped = { [4024] = true, [6566] = true }
FP.db.tracker.autoCollapseZones = false
for _, byDest in ipairs({ true, false }) do
    FP.db.tracker.groupByDest = byDest
    G.Update()
    local seenQ = {}
    for _, row in ipairs(tracker._out) do
        if row.questID then seenQ[row.questID] = true end
    end
    for _, e in ipairs(questLogEntries) do
        if not e.isHeader and not e.isHidden and e.questID and e.questID > 0 and not deduped[e.questID] then
            fails(seenQ[e.questID], string.format("Quest %d (%s) missing from tracker when groupByDest=%s",
                e.questID, tostring(e.title), tostring(byDest)))
        end
    end
end

-- 12. Hub Subzone Tagging: a quest turning in to Pix Xizzix at (28.4, 75.8) in Stranglethorn Vale (33)
--     surfaces '· Booty Bay' right on the Stranglethorn Vale zone header AND on the turn-in line!
local origFinishedBy, origNpcName, origNpcSpawns = _G.LibQuestieDB.Quest.finishedBy, _G.LibQuestieDB.Npc.name, _G.LibQuestieDB.Npc.spawns
_G.LibQuestieDB.Quest.finishedBy = function(id)
    if id == 83930 then return { { 227802 } } end
    return origFinishedBy(id)
end
_G.LibQuestieDB.Npc.name = function(id)
    if id == 227802 then return "Pix Xizzix" end
    return origNpcName(id)
end
_G.LibQuestieDB.Npc.spawns = function(id)
    if id == 227802 then return { [33] = { { 28.4, 75.8 } } } end
    return origNpcSpawns(id)
end
questLogEntries[#questLogEntries + 1] = { isHeader = true, title = "Stranglethorn Vale" }
questLogEntries[#questLogEntries + 1] = { isHeader = false, questID = 83930, title = "Show Me the Money! (Turn-In)", level = 60, suggestedGroup = 0 }
questComplete[83930] = true
currentZone, currentSubZone, currentAreaID = "Orgrimmar", "", 1637
FP.db.tracker.groupByDest = true
FP.db.tracker.autoCollapseZones = false
FP:Fire("ZONE_CHANGED_NEW_AREA")
G.Update()
local sawSTVBootyHdr, sawPixBootySub = false, false
for _, row in ipairs(tracker._out) do
    if row.section and row.text:find("Stranglethorn Vale", 1, true) and row.text:find("Booty Bay", 1, true) then
        sawSTVBootyHdr = true
    end
    if row.questID == 83930 and row.sub and row.sub:find("Pix Xizzix", 1, true) and row.sub:find("Booty Bay", 1, true) then
        sawPixBootySub = true
    end
end
fails(sawSTVBootyHdr, "Stranglethorn Vale zone header surfaces '· Booty Bay' hub tag")
fails(sawPixBootySub, "Completed Booty Bay quest sub-line shows 'Turn in: Pix Xizzix · Booty Bay'")

-- 13. Non-quest crafted/consumable/trade-good objectives (e.g. Rugged Armor Kit classID=0 with only 3 random
--     world-drop mobs in Tanaris, for 'Leather for Inclement Weather' [90854] in Mount Hyjal):
--     MUST stay cleanly under Mount Hyjal and NEVER get hijacked into Tanaris!
local origQObjs = _G.LibQuestieDB.Quest.objectives
local origItemDrops = _G.LibQuestieDB.Item and _G.LibQuestieDB.Item.npcDrops
local origGetInst = _G.GetItemInfoInstant
_G.GetItemInfoInstant = function(id)
    if id == 15564 then return 15564, "Consumable", "Item Enhancement", "", 133611, 0, 8 end -- Rugged Armor Kit (classID=0!)
    return origGetInst and origGetInst(id) or nil
end
_G.LibQuestieDB.Quest.objectives = function(id)
    if id == 90854 then return { nil, nil, { { 15564, "Rugged Armor Kit" }, { 15407, "Cured Rugged Hide" } } } end
    return origQObjs(id)
end
_G.LibQuestieDB.Item = _G.LibQuestieDB.Item or {}
_G.LibQuestieDB.Item.npcDrops = function(itemID)
    if itemID == 15564 then return { 5427, 6520, 9118 } end -- exact 3 Tanaris mobs from QuestieDB!
    return origItemDrops and origItemDrops(itemID) or {}
end
local origNpcSpawns2 = _G.LibQuestieDB.Npc.spawns
_G.LibQuestieDB.Npc.spawns = function(npcID)
    if npcID == 5427 or npcID == 6520 or npcID == 9118 then return { [440] = { { 50, 50 } } } end -- Tanaris!
    return origNpcSpawns2(npcID)
end
questLogEntries[#questLogEntries + 1] = { isHeader = true, title = "Mount Hyjal" }
questLogEntries[#questLogEntries + 1] = { isHeader = false, questID = 90854, title = "Leather for Inclement Weather", level = 57, suggestedGroup = 0 }
questObjs[90854] = { { text = "0/2 Rugged Armor Kit", finished = false }, { text = "0/1 Cured Rugged Hide", finished = false } }
currentZone, currentSubZone, currentAreaID = "Winterspring", "", 618
FP.db.tracker.groupByDest = true
FP.db.tracker.autoCollapseZones = false
FP:Fire("ZONE_CHANGED_NEW_AREA")
G.Update()
local leatherSec, leatherSub = nil, ""
local curSecName = nil
for _, row in ipairs(tracker._out) do
    if row.section then curSecName = row.secKey end
    if row.questID == 90854 then leatherSec, leatherSub = curSecName, row.sub or "" end
end
fails(leatherSec == "zone:Mount Hyjal", "Crafted consumable quest 'Leather for Inclement Weather' (Rugged Armor Kit) stays in Mount Hyjal (not hijacked to Tanaris), got " .. tostring(leatherSec))
fails(not leatherSub:find("Tanaris", 1, true), "Generic crafted quest must NOT display misleading '-> Tanaris' sub-line")
_G.GetItemInfoInstant = origGetInst
_G.LibQuestieDB.Quest.objectives = origQObjs
_G.LibQuestieDB.Item.npcDrops = origItemDrops
_G.LibQuestieDB.Npc.spawns = origNpcSpawns2

-- 14. Quest-item button cooldown swipe: a multi-day cooldown started before the PC booted
--     comes back from GetItemCooldown ~49.7 days ahead (32-bit wrap). The tracker must unwrap it
--     (via the real Crafting.UnwrapCooldownStart) instead of showing "51 days".
do
    local FPc = { db = {} }
    function FPc:On() end
    function FPc:Print() end
    function FPc:Schedule() end
    assert(loadfile(dir .. "/Crafting.lua"))("EZGG", FPc)
    FP.Crafting.UnwrapCooldownStart = FPc.Crafting.UnwrapCooldownStart
    local WRAP = 4294967.296
    nowTime = 5000
    local realStart = nowTime - 86400          -- started 1 day ago
    C_Container.GetItemCooldown = function() return realStart + WRAP, 3 * 86400, 1 end
    local swipes = {}
    for _, r in ipairs(tracker.rows) do
        if r.item and r.item.cd then
            r.item.cd.SetCooldown = function(_, start, dur) swipes[#swipes + 1] = { start, dur } end
        end
    end
    G.Update()
    fails(#swipes > 0, "tracker quest-item buttons set a cooldown swipe")
    for _, sw in ipairs(swipes) do
        fails(math.abs(sw[1] - realStart) < 0.01, "wrapped item cooldown start unwrapped for the swipe, got " .. tostring(sw[1]))
    end
    -- A normal (unwrapped) start is passed through untouched.
    swipes = {}
    C_Container.GetItemCooldown = function() return nowTime - 30, 60, 1 end
    G.Update()
    fails(#swipes > 0 and swipes[1][1] == nowTime - 30, "normal item cooldown start passes through unchanged")
    C_Container.GetItemCooldown = nil
end

-- 14b. Holiday quests: one section at the top, whatever zone they send you to.
do
    local HF = G.HolidayFor
    fails(HF("Seasonal", "Metzen the Reindeer") == "Feast of Winter Veil", "Seasonal + Metzen = Winter Veil")
    fails(HF("Seasonal", "Treats for Great-father Winter") == "Feast of Winter Veil", "hyphenated Great-father")
    fails(HF("Seasonal", "Some Odd Quest") == "Holiday Event", "unknown seasonal quest still a holiday")
    fails(HF("Orgrimmar", "Stolen Winter Veil Treats") == "Feast of Winter Veil", "title alone finds Winter Veil")
    fails(HF("Hallow\226\128\153s End", "x") == "Hallow's End", "curly apostrophe header")
    fails(HF("Orgrimmar", "Cross-Zone Golems") == nil, "ordinary quest is not a holiday")

    local n = #questLogEntries
    questLogEntries[n + 1] = { isHeader = true, title = "Seasonal" }
    questLogEntries[n + 2] = { isHeader = false, questID = 79495, title = "Metzen the Reindeer", level = 60, suggestedGroup = 0 }
    questLogEntries[n + 3] = { isHeader = false, questID = 79496, title = "Treats for Great-father Winter", level = 60, suggestedGroup = 0 }
    questObjs[79495] = { { text = "0/1 Find Metzen the Reindeer and rescue him", finished = false } }
    local oldObjectives = LibQuestieDB.Quest.objectives
    LibQuestieDB.Quest.objectives = function(id)
        if id == 79495 then return { { { 5854, "Heavy War Golem" } } } end -- spawns in Searing Gorge
        return oldObjectives(id)
    end
    local function where(pat)
        local sec
        for i, row in ipairs(tracker._out) do
            if row.section then sec = row end
            if not row.section and row.text:find(pat) then return sec, row, i end
        end
    end
    FP.db.tracker.autoCollapseZones = false
    G.Update()
    local firstQuestSec
    for _, r in ipairs(tracker._out) do
        if r.section and (r.secIsZone or r.secIsHoliday) then firstQuestSec = r; break end
    end
    fails(firstQuestSec and firstQuestSec.secKey == "holiday" and firstQuestSec.text:find("Feast of Winter Veil"),
        "holiday section above every zone: " .. tostring(firstQuestSec and firstQuestSec.text))
    local sec, row = where("Metzen")
    fails(sec and sec.secKey == "holiday", "Metzen in the holiday section, not its destination zone")
    fails(row and row.sub and row.sub:find("Searing Gorge"), "holiday quest still says where to go: " .. tostring(row and row.sub))
    sec = where("Great%-father")
    fails(sec and sec.secKey == "holiday", "Treats in the same holiday section")
    fails(not sec.secCollapsed, "holiday section starts open")

    FP.db.tracker.holidayGroup = false
    G.Update()
    sec = where("Metzen")
    fails(sec and sec.secKey == "zone:Searing Gorge", "toggle off: Metzen back under its destination, got " .. tostring(sec and sec.secKey))
    FP.db.tracker.holidayGroup = nil

    for i = n + 3, n + 1, -1 do questLogEntries[i] = nil end
    LibQuestieDB.Quest.objectives = oldObjectives
    FP.db.tracker.autoCollapseZones = true
    G.Update()
end

-- 15. Combat: quest-item buttons are secure, so a tracker layout or hide in combat can't move
--     or hide them. They must fade out (alpha only) when out of place, and come back after combat.
do
    local function shownItemButtons()
        local list = {}
        for _, r in ipairs(tracker.rows) do
            if r.item and r.item:IsShown() then list[#list + 1] = r.item end
        end
        return list
    end
    G.Update()
    local btns = shownItemButtons()
    fails(#btns > 0, "quest-item buttons shown before combat")
    inCombat = true
    -- Same layout in combat: buttons are still exactly where their rows are, so they stay visible.
    G.Update()
    for _, ib in ipairs(btns) do fails(ib:GetAlpha() == 1, "in-place quest-item button stays visible in combat") end
    -- Hiding the tracker in combat (OnHide -> syncItemButtons()) must fade them, not leave them clickable on screen.
    local okHide, errHide = pcall(function() tracker:Hide() end)
    fails(okHide, "hiding the tracker in combat makes no protected calls: " .. tostring(errHide))
    for _, ib in ipairs(btns) do fails(ib:GetAlpha() == 0, "quest-item button fades out when the tracker hides in combat") end
    inCombat = false
    tracker:Show()
    FP:Fire("PLAYER_REGEN_ENABLED")
    local after = shownItemButtons()
    fails(#after > 0, "quest-item buttons come back after combat")
    for _, ib in ipairs(after) do fails(ib:GetAlpha() == 1, "quest-item button visible again after combat") end
end

-- 16. EZGG's own quest data (QuestDB): a Forever-only quest QuestieDB has never heard of gets its
--     turn-in from what EZGG collected, with an arrow on the new zone's map (no AreaID needed),
--     and EZGG's turn-in wins over QuestieDB's for a classic quest.
do
    FP.QuestData = {
        maps = { [2482] = "Mount Hyjal", [1427] = "Searing Gorge" },
        npcs = { [256978] = "Ranger Taluun", [9999] = "Forever Kalaran" },
        objects = {},
        quests = {
            [91696] = { "Open Season", false, 59, { "n", 244425, 2482, 31.6, 58.72 }, { "n", 256978, 2482, 20.62, 71.59 } },
            [5002] = { "Caught!", 50, false, false, { "n", 9999, 1427, 40.5, 41.0 } },
        },
    }
    assert(loadfile(dir .. "/QuestDB.lua"))("EZGG", FP)
    fails(FP.QuestDB.Count() == 2 and FP.QuestDB.TurnIn(91696).name == "Ranger Taluun"
        and FP.QuestDB.Start(91696).map == 2482 and FP.QuestDB.Quest(91696).seenAt == 59, "QuestDB lookups")
    local hadMap = C_Map
    C_Map = { GetBestMapForUnit = function() return 2482 end,
              GetMapInfo = function(m) return ({ [2482] = { name = "Mount Hyjal" }, [1427] = { name = "Searing Gorge" } })[m] end }
    questLogEntries[#questLogEntries + 1] = { isHeader = true, title = "Mount Hyjal" }
    questLogEntries[#questLogEntries + 1] = { isHeader = false, questID = 91696, title = "Open Season", level = 59, suggestedGroup = 0 }
    questComplete[91696] = true
    currentZone, currentSubZone, currentAreaID = "Mount Hyjal", "", nil
    FP:Fire("ZONE_CHANGED_NEW_AREA")
    G.Update()
    local function rowFor(id)
        for _, row in ipairs(tracker._out) do if row.questID == id then return row end end
    end
    local openRow = rowFor(91696)
    fails(openRow and openRow.sub and openRow.sub:find("Turn in here", 1, true) and openRow.sub:find("Ranger Taluun", 1, true),
        "Forever-only quest shows 'Turn in here: Ranger Taluun': " .. tostring(openRow and openRow.sub))
    -- Over in Searing Gorge (its section expands there), the classic quest uses EZGG's turn-in
    C_Map.GetBestMapForUnit = function() return 1427 end
    currentZone, currentAreaID = "Searing Gorge", 51
    FP:Fire("ZONE_CHANGED_NEW_AREA")
    G.Update()
    local caughtRow = rowFor(5002)
    fails(caughtRow and caughtRow.sub and caughtRow.sub:find("Forever Kalaran", 1, true) and not caughtRow.sub:find("Kalaran Windblade", 1, true),
        "EZGG's own turn-in wins over QuestieDB: " .. tostring(caughtRow and caughtRow.sub))
    local arrow
    local hadTrade = FP.Trade
    FP.Trade = { Waypoint = function(...) arrow = { ... } end }
    openRow.onClick()
    fails(arrow and arrow[3] == nil and arrow[4] == 20.62 and arrow[5] == 71.59 and arrow[7] == 2482 and arrow[2] == "Ranger Taluun",
        "clicking sets the arrow on Mount Hyjal's map without an AreaID")
    FP.Trade, C_Map, FP.QuestData, FP.QuestDB = hadTrade, hadMap, nil, nil
end

-- Unpinned dungeon quests stay copied under their dungeon section even when ready to turn in
-- outside (e.g. Deviate Eradication & The Glowing Shard turning in in The Barrens) or logged
-- under another city (e.g. Serpentbloom in Thunder Bluff), alongside active prerequisites.
do
    local savedEntries = questLogEntries
    local savedAllRoles = FP.Dungeons.AllQuestRoles
    local savedQuestTurnIn = FP.Dungeons.QuestTurnIn
    local savedZone, savedArea = currentZone, currentAreaID
    local savedAutoCollapse = FP.db.tracker.autoCollapseZones

    FP.ZONES[17] = { 1413, "The Barrens" }
    FP.ZONES[1638] = { 1456, "Thunder Bluff" }
    local wcMain = {
        [962]  = { { key = "wc", name = "Wailing Caverns", quest = { id = 962, where = { { 1638, 1456, "Thunder Bluff" }, 22.8, 20.9, "Apothecary Zamah" } } } },
        [1487] = { { key = "wc", name = "Wailing Caverns", quest = { id = 1487, where = { { 17, 1413, "The Barrens" }, 46.0, 35.7, "Ebru" } } } },
        [6981] = { { key = "wc", name = "Wailing Caverns", quest = { id = 6981, turnin = { { 17, 1413, "The Barrens" }, 48.2, 32.8, "Falla Sagewind" } } } },
    }
    local wcPre = {
        [865]  = { { key = "wc", name = "Wailing Caverns", quest = { id = 865, where = { { 17, 1413, "The Barrens" }, 62.4, 37.6, "Mebok Mizzyrix" } } } },
    }
    FP.Dungeons.AllQuestRoles = function() return wcMain, wcPre end
    FP.Dungeons.QuestTurnIn = function(qid)
        if qid == 1487 then return { map = 1413, x = 46.0, y = 35.7, name = "Ebru", zone = "The Barrens" } end
        if qid == 6981 then return { map = 1413, x = 48.2, y = 32.8, name = "Falla Sagewind", zone = "The Barrens" } end
        if qid == 962 then return { map = 1456, x = 22.8, y = 20.9, name = "Apothecary Zamah", zone = "Thunder Bluff" } end
        if qid == 865 then return { map = 1413, x = 62.4, y = 37.6, name = "Mebok Mizzyrix", zone = "The Barrens" } end
    end

    questLogEntries = {
        { isHeader = true, title = "Wailing Caverns" },
        { isHeader = false, questID = 1487, title = "Deviate Eradication", level = 21, suggestedGroup = 0 },
        { isHeader = false, questID = 6981, title = "The Glowing Shard", level = 26, suggestedGroup = 0 },
        { isHeader = true, title = "Thunder Bluff" },
        { isHeader = false, questID = 962, title = "Serpentbloom", level = 18, suggestedGroup = 0 },
        { isHeader = true, title = "The Barrens" },
        { isHeader = false, questID = 865, title = "Raptor Horns", level = 18, suggestedGroup = 0 },
    }
    questComplete[1487] = true
    questComplete[6981] = true
    questComplete[962] = false
    questComplete[865] = false
    questObjs[962] = { { text = "Serpentbloom: 4/10", finished = false } }
    questObjs[865] = { { text = "Intact Raptor Horn: 2/5", finished = false } }
    currentZone, currentAreaID = "The Barrens", 17
    FP.db.tracker.autoCollapseZones = false
    FP:Fire("ZONE_CHANGED_NEW_AREA")
    G.Update()

    local inBarrens, inWC = {}, {}
    local curSec
    for _, row in ipairs(tracker._out) do
        if row.section then
            curSec = row.secKey
        elseif row.questID then
            if curSec == "zone:The Barrens" then inBarrens[row.questID] = row end
            if curSec == "zone:Wailing Caverns" then inWC[row.questID] = row end
        end
    end
    fails(inBarrens[1487] and inBarrens[6981], "Completed WC quests still appear under The Barrens for turn-in")
    fails(inWC[1487] and inWC[1487].sub and inWC[1487].sub:find("Ebru", 1, true) and inWC[1487].sub:find("The Barrens", 1, true),
        "Deviate Eradication stays copied in Wailing Caverns with turn-in NPC & zone")
    fails(inWC[6981] and inWC[6981].sub and inWC[6981].sub:find("Falla Sagewind", 1, true) and inWC[6981].sub:find("The Barrens", 1, true),
        "The Glowing Shard stays copied in Wailing Caverns with turn-in NPC & zone")
    fails(inWC[962] and inWC[962].sub and inWC[962].sub:find("Apothecary Zamah", 1, true) and inWC[962].sub:find("Thunder Bluff", 1, true),
        "Serpentbloom appears in Wailing Caverns with its Thunder Bluff turn-in")
    fails(inWC[865] and inWC[865].text:find("%[Prereq%]") and inWC[865].sub and inWC[865].sub:find("Mebok Mizzyrix", 1, true),
        "Raptor Horns prereq is copied into Wailing Caverns with [Prereq] tag and turn-in")

    -- Pinned dungeon: never spawns a second duplicate "zone:Wailing Caverns" header under Zone Quests,
    -- while outside turn-ins still appear in The Barrens tagged [Wailing Caverns].
    local savedShowInZones = FP.db.tracker.showTrackedInZones
    local savedTrackedRoles = FP.Dungeons.TrackedQuestRoles
    local savedList = FP.Dungeons.LIST
    FP.db.tracker.showTrackedInZones = true
    FP.db.dungeons = { wc = true }
    FP.Dungeons.LIST = { { key = "wc", name = "Wailing Caverns" } }
    FP.Dungeons.TrackedQuestRoles = function()
        return { [1486] = "Wailing Caverns", [1487] = "Wailing Caverns" }, {}
    end
    questLogEntries = {
        { isHeader = true, title = "Wailing Caverns" },
        { isHeader = false, questID = 1486, title = "Deviate Hides", level = 17, suggestedGroup = 0 },
        { isHeader = false, questID = 1487, title = "Deviate Eradication", level = 21, suggestedGroup = 0 },
    }
    questComplete[1486] = false
    questComplete[1487] = true
    G.Update()
    local sawDupWCZone, sawTaggedInBarrens = false, false
    local pSec
    for _, row in ipairs(tracker._out) do
        if row.section then
            pSec = row.secKey
            if pSec == "zone:Wailing Caverns" then sawDupWCZone = true end
        elseif pSec == "zone:The Barrens" and row.questID == 1487 and row.text:find("%[Wailing Caverns%]") then
            sawTaggedInBarrens = true
        end
    end
    fails(not sawDupWCZone, "Pinned Wailing Caverns does not spawn a duplicate zone:Wailing Caverns header")
    fails(sawTaggedInBarrens, "Pinned WC quest ready to turn in in The Barrens still shows tagged under The Barrens")
    -- The quest log names the instance, while the guide also lists its wings.
    local oldLines = FP.Dungeons.TrackerLines
    local dm = { key = "dm", name = "Dire Maul (East, West & North)" }
    local brs = { key = "brs", name = "Blackrock Spire (LBRS & UBRS)" }
    local strat = { key = "strat", name = "Stratholme" }
    FP.db.dungeons = {}
    FP.Dungeons.LIST = { dm, brs, strat }
    FP.Dungeons.TrackedQuestRoles = function() return {}, {} end
    FP.Dungeons.AllQuestRoles = function()
        return { [7441]={dm}, [7461]={dm}, [4903]={brs}, [4974]={brs}, [5251]={strat}, [5263]={strat} }, {}
    end
    FP.Dungeons.TrackerLines = function() return {}, {}, {} end
    questLogEntries = {
        {isHeader=true,title="Dire Maul"},
        {questID=7461,title="The Madness Within"}, {questID=7441,title="Pusillin"},
        {isHeader=true,title=dm.name}, {questID=7461,title="The Madness Within"},
        {isHeader=true,title="Blackrock Spire"},
        {questID=4974,title="For the Horde!"}, {questID=4903,title="Warlord's Command"},
        {isHeader=true,title="Stratholme"},
        {questID=5263,title="Above and Beyond"}, {questID=5251,title="The Archivist"},
    }
    questComplete[7461] = true
    G.Update()
    local function checkWings(key, expected)
        local found, seq, inside = nil, {}, false
        for _, row in ipairs(tracker._out) do
            if row.section then
                inside = row.dungeonKey == key
                if inside then
                    fails(not found, "single dungeon header for " .. key)
                    found = row
                end
            elseif inside then
                seq[#seq+1] = row.wingLabel and row.text:gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r","") or row.questID
            end
        end
        fails(found and table.concat(seq,",") == expected, key .. " wings and unique IDs: " .. table.concat(seq,","))
        return found
    end
    local dmHeader = checkWings("dm", "East,7441,West,7461")
    fails(dmHeader.secKey == "zone:Dire Maul" and dmHeader.progCur == 1 and dmHeader.progMax == 2,
        "short name and one ready of two across aliases")
    checkWings("brs", "Lower,4903,Upper,4974")
    checkWings("strat", "Living,5251,Undead,5263")
    dmHeader.onClick()
    G.Update()
    checkWings("dm", "")
    dmHeader.onClick()
    FP.db.dungeons = { dm=true }
    FP.Dungeons.TrackerLines = function()
        return {"Dire Maul","Pusillin","The Madness Within"}, {"dm"}, {{section=true},{questID=7441},{questID=7461}}
    end
    FP.Dungeons.TrackedQuestRoles = function() return { [7441]=dm.name, [7461]=dm.name }, {} end
    table.insert(questLogEntries, 2, {questID=999001,title="New quest"})
    G.Update()
    fails(checkWings("dm", "999001,East,7441,West,7461").secKey == "dg:dm", "pinned dungeon keeps uncatalogued quests")
    FP.Dungeons.TrackerLines = oldLines
    questComplete[7461] = nil
    FP.db.dungeons = nil
    FP.db.tracker.showTrackedInZones = savedShowInZones
    FP.Dungeons.TrackedQuestRoles = savedTrackedRoles
    FP.Dungeons.LIST = savedList

    questLogEntries = savedEntries
    FP.Dungeons.AllQuestRoles = savedAllRoles
    FP.Dungeons.QuestTurnIn = savedQuestTurnIn
    currentZone, currentAreaID = savedZone, savedArea
    FP.db.tracker.autoCollapseZones = savedAutoCollapse
    questComplete[1487], questComplete[6981], questComplete[962], questComplete[865] = nil, nil, nil, nil
    questObjs[962], questObjs[865] = nil, nil
end

-- Exercise the actual hit target on Pix's weekly, independently of its zone duplicate.
do
    inParty, inCombat = true, false
    UnitLevel = function() return 60 end
    assert(loadfile(dir .. "/Undermine.lua"))("EZGG", FP)
    local weekly = {questID=96090, title="In Demand - Blackrock Legal Records"}
    questLogEntries = {{isHeader=true, title="Booty Bay"}, weekly, {questID=5002, title="Caught!"}}
    FP.db.tracker.autoCollapseZones = false
    FP.db.tracker.zoneQuests = true
    local menu, arrow, guide
    FP.UI = {PickList=function(anchor, entries) menu=entries end}
    FP.Undermine.Waypoint = function() arrow=true end
    C_QuestLog.GetLogIndexForQuestID = function(id)
        for i, quest in ipairs(questLogEntries) do if quest.questID == id then return i end end
    end
    C_QuestLog.GetSelectedQuest = function() return selectedQuest end
    C_QuestLog.IsPushableQuest = function(id) return id == 96090 or id == 5002 end
    selectedQuest = 5002
    local function rowButton(label)
        for i, r in ipairs(tracker._out) do
            if not r.section and r.text:find(label,1,true) then return tracker.rows[i].hit end
        end
        error("Missing row " .. label)
    end
    local function rightClick(hit)
        menu = nil
        hit._scripts.OnClick(hit, "RightButton")
        return menu and menu[1]
    end
    G.Update()
    local button = rowButton("Weekly:")
    button._scripts.OnClick(button, "LeftButton")
    fails(arrow and button.questID == 96090, "weekly keeps its waypoint")
    local share = rightClick(button)
    fails(share and share.text == "Share quest with party" and not share.disabled, "active weekly can be shared")
    local count = #pushedQuests
    share.value()
    fails(#pushedQuests == count+1 and pushedQuests[count+1] == 96090 and selectedQuest == 5002,
        "shares the weekly and restores the selected quest")
    count = #pushedQuests
    inParty = false
    share.value()
    local solo = rightClick(button)
    fails(solo.disabled and solo.tip:find("party") and #pushedQuests == count, "group checked at click and menu open")
    inParty, inCombat = true, true
    fails(rightClick(button).disabled, "cannot share in combat")
    inCombat = false
    C_QuestLog.IsPushableQuest = function() return false end
    fails(rightClick(button).disabled and menu[3].text == "Link in chat", "non-shareable weekly still has a link action")
    C_QuestLog.IsPushableQuest = function() return true end
    local set = C_QuestLog.SetSelectedQuest
    C_QuestLog.SetSelectedQuest = function() end
    share.value()
    fails(#pushedQuests == count, "failed selection cannot share the previously selected quest")
    C_QuestLog.SetSelectedQuest = set
    C_QuestLog.GetLogIndexForQuestID = nil
    C_QuestLog.SetSelectedQuest, C_QuestLog.IsPushableQuest = nil, nil
    local selectedIndex = 3
    SelectQuestLogEntry = function(idx) selectedIndex = idx; selectedQuest = questLogEntries[idx].questID end
    GetQuestLogSelection = function() return selectedIndex end
    GetQuestLogPushable = function() return selectedIndex == 2 end
    share.value()
    fails(#pushedQuests == count+1 and pushedQuests[count+1] == 96090 and selectedIndex == 3,
        "legacy selection uses the current log index and restores the previous entry")
    count = #pushedQuests
    C_QuestLog.SetSelectedQuest = set
    C_QuestLog.IsPushableQuest = function() return true end
    table.remove(questLogEntries, 2)
    share.value()
    fails(#pushedQuests == count, "turned-in quest cannot share the next log entry")
    FP.Dungeons.TrackerLines = function()
        return {"Dungeon", "Guide quest", "Pickup step"}, {[1]="sample"}, {
            [2]={questID=5002, tip="Caught!", rightClick=function() guide="active" end},
            [3]={questID=96090, rightClick=function() guide="pickup" end},
        }
    end
    G.Update()
    fails(not rowButton("Weekly:").questID, "weekly pickup reminder has no quest to share")
    fails(rightClick(rowButton("Caught!")).text == "Share quest with party", "zone quest shares through the same menu")
    local action = rightClick(rowButton("Guide quest"))
    fails(action.text == "Share quest with party" and menu[4].text == "Open dungeon quests", "guide action remains available")
    menu[4].value()
    fails(guide == "active", "opens original guide")
    fails(not rightClick(rowButton("Pickup step")) and guide == "pickup", "unaccepted step still opens guide directly")

    -- Field of Honor catch-up weeks share one section even with zone tracking on.
    local destination
    FP.Trade = {Waypoint=function(...) destination = {...} end}
    C_QuestLog.IsQuestFlaggedCompleted = function(id) return id == 96912 end
    FP.Crafting.TrackerCooldownLines = function() return {"Cooldown"}, {"salt"}, {} end
    questLogEntries = {}
    G.Update()
    local function firstAfterBagStarters()
        for _,r in ipairs(tracker._out) do
            if r.section and r.secKey ~= "bagstarters" then return r end
        end
    end
    fails(firstAfterBagStarters().secKey == "fieldOfHonor", "weekly pickup above pinned cooldowns")
    local pickup = rowButton("Check for Week 2")
    pickup._scripts.OnClick(pickup, "LeftButton")
    fails(destination[2]=="Wizzik Dustfizz" and destination[7]==1446 and not pickup.questID, "weekly pickup waypoint")
    questLogEntries = {{isHeader=true,title="Tanaris"},
        {questID=96915,title="Field of Honor: Week 4"}, {questID=96913,title="Field of Honor: Week 2"},
        {questID=99999,title="Field of Honor: Week 10"}}
    questComplete[96915] = true
    questObjs[96913] = {{text="2/3 Warsong Gulch matches", finished=false}}
    G.Update()
    local weeks, section = {}, nil
    for _, row in ipairs(tracker._out) do
        if row.secKey == "fieldOfHonor" then section = row end
        if row.questID == 96913 or row.questID == 96915 or row.questID == 99999 then
            weeks[#weeks+1] = row.questID
        end
    end
    fails(section and section.progCur==1 and section.progMax==3 and table.concat(weeks,",")=="96913,96915,99999",
        "numeric week order, no zone duplicates, future titles recognized")
    fails(findRow("Week 2").sub:find("Warsong Gulch") and findRow("Week 4").sub:find("Wizzik"), "progress and turn-in")
    fails(firstAfterBagStarters() == section, "active weeks stay above pinned cooldowns")
    local oldInstance = IsInInstance
    IsInInstance = function() return true, "pvp" end
    G.Update()
    fails(tracker._out[1].secKey == "fieldOfHonor" and findRow("Week 2"), "weekly stays visible in battlegrounds")
    IsInInstance = oldInstance
    G.Update()
    local offer = rightClick(rowButton("Week 2"))
    offer.value()
    fails(pushedQuests[#pushedQuests]==96913, "weekly sharing selects the clicked week")
    section.remove()
    fails(findRow("Field of Honor: Week 2"), "turning off PvP section restores zone rows")
    FP.db.tracker.fieldOfHonor = true
    questLogEntries = {}
    C_QuestLog.IsQuestFlaggedCompleted = function() return true end
    G.Update()
    fails(not findRow("Check for Week"), "no reminder after all known weeks")
    questLogEntries = {{isHeader=true,title="Mount Hyjal"},
        {questID=99036,title="The Path of Frost"}, {questID=99030,title="A Kingly Tribute"},
        {questID=96913,title="Field of Honor: Week 2"}}
    questObjs[99036] = {{text="Everfrost Sample: 0/1", finished=false}}
    questComplete[99030] = true
    C_QuestLog.IsPushableQuest = function(id) return id == 99036 end
    G.Update()
    local tier, copies = nil, 0
    for _,r in ipairs(tracker._out) do
        if r.secKey == "raidTier1" then tier = r end
        if r.questID == 99036 then copies = copies + 1 end
    end
    fails(firstAfterBagStarters().secKey == "fieldOfHonor" and tier and tier.progCur == 1 and tier.progMax == 2
        and copies == 1, "active Tier 1 quests grouped below PvP without zone duplicates")
    local boots = findRow("The Path of Frost")
    fails(boots and boots.sub:find("Boots") and boots.sub:find("Scholomance") and boots.sub:find("Everfrost Sample"),
        "boots show dungeon and live objectives")
    rightClick(rowButton("The Path of Frost")).value()
    fails(pushedQuests[#pushedQuests] == 99036, "share the selected Tier 1 quest")
    findRow("A Kingly Tribute").onClick()
    fails(destination[2] == "Loren Ravenlock" and destination[7] == 2482, "completed quest routes to Mount Hyjal")
    local priorZone = currentZone
    currentZone, IsInInstance = "Scholomance", function() return true, "party" end
    G.Update()
    fails(findRow("The Path of Frost"), "boots stay visible in Scholomance")
    currentZone, IsInInstance = priorZone, oldInstance
    tier.remove()
    fails(findRow("The Path of Frost") and not (findRow("The Path of Frost").sub or ""):find("Boots"), "zone fallback")
    FP.db.tracker.raidTier1 = true
    questLogEntries = {}
    for _,id in ipairs({93799,98985,99016,99007,99017,99042}) do
        questLogEntries[#questLogEntries+1] = {questID=id,title="Localized title"}
    end
    local rows, grouped = {}, {}
    G.AppendRaidTierRows(rows, grouped)
    fails(#rows == 7 and rows[1].progMax == 6 and grouped[99042], "all slots match by ID")
    questLogEntries = {{questID=100,title="Blood Pact"}}
    rows = {}
    G.AppendRaidTierRows(rows, {})
    fails(#rows == 0, "no empty section or title-only matches")
    questLogEntries = {}
    UnitLevel = function() return 59 end
    C_QuestLog.IsQuestFlaggedCompleted = function() return false end
    G.Update()
    fails(not findRow("Check for Week"), "no reminder below 60")
end

print("OK tracker")
