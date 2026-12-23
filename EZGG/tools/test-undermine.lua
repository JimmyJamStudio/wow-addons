-- Offline unit tests for EZGG Undermine.lua (Undermine Reals tracker, weekly In Demand, Pix's rewards).
--   luajit tools/test-undermine.lua addon/EZGG
local dir = arg[1] or "addon/EZGG"

local function fails(c, m) if not c then print("FAIL: " .. m); os.exit(1) end end

local handlers = {}
local waypoints, goalsUpdates = {}, 0
local FP = {
    db = {},
    Theme = { IconTag = function() return "" end },
    Goals = { Update = function() goalsUpdates = goalsUpdates + 1 end },
    Trade = { Waypoint = function(title, npc, area, x, y) waypoints[#waypoints + 1] = { npc = npc, area = area, x = x, y = y } end },
}
function FP:Print() end
function FP:On(ev, fn) handlers[ev] = handlers[ev] or {}; handlers[ev][#handlers[ev] + 1] = fn end
function FP:Schedule(_, _, fn) if fn then fn() end end
local function fire(ev, ...)
    for _, fn in ipairs(handlers[ev] or {}) do fn(ev, ...) end
end

-- World state
local nowT = 1797000000 -- a Thursday-ish timestamp; resets are driven by the mocked APIs below
_G.time = function() return nowT end
local level = 54
_G.UnitLevel = function() return level end
local reals, realsMax = 0, 250
local currencyLoaded = true
_G.C_CurrencyInfo = {
    GetCurrencyListSize = function() return 2 end,
    GetCurrencyListInfo = function(i)
        if i == 1 then return { name = "Dungeon and Raid", isHeader = true } end
        if not currencyLoaded then return nil end
        return { name = "Tarnished Undermine Real", currencyID = 3469, quantity = reals, maxQuantity = realsMax, iconFileID = 1 }
    end,
    GetCurrencyInfo = function(id)
        if id == 3469 and currencyLoaded then return { quantity = reals, maxQuantity = realsMax, iconFileID = 1 } end
    end,
}
local dailyLeft = 6 * 3600
_G.GetQuestResetTime = function() return dailyLeft end
local weeklyLeft = 3 * 86400
_G.C_DateAndTime = { GetSecondsUntilWeeklyReset = function() return weeklyLeft end }
local inInst, instName = false, nil
_G.IsInInstance = function() return inInst, inInst and "party" or "none" end
_G.GetInstanceInfo = function() return instName end
local target = nil
_G.UnitExists = function(u) return u == "target" and target ~= nil end
_G.UnitIsDead = function() return target and target.dead end
_G.UnitName = function() return target and target.name end
local log, flagged = {}, {}
_G.C_QuestLog = {
    GetNumQuestLogEntries = function() return #log end,
    GetInfo = function(i) return log[i] end,
    IsComplete = function(id) for _, q in ipairs(log) do if q.questID == id then return q.done end end return false end,
    IsQuestFlaggedCompleted = function(id) return flagged[id] == true end,
}

assert(loadfile(dir .. "/Undermine.lua"))("EZGG", FP)
local U = FP.Undermine
fails(U, "FP.Undermine loaded")

-- 1. Reward catalog: unique items with sane prices, cheapest relic 15, trinkets 125
do
    local seen, n = {}, 0
    for _, cat in ipairs(U.REWARDS) do
        for _, it in ipairs(cat.items) do
            fails(not seen[it[1]], "item listed once: " .. it[1])
            seen[it[1]] = true
            fails(type(it[2]) == "number" and it[2] > 0 and type(it[3]) == "string", "item has a price and a name")
            n = n + 1
        end
    end
    fails(n == 36, "Pix sells 36 items, got " .. n)
end

local function lineText()
    local lines = U.TrackerLines()
    return table.concat(lines, "\n"), lines
end

-- 2. Visibility: hidden below level 55 with no Reals; shown at 55
fire("PLAYER_ENTERING_WORLD")
local txt, lines = lineText()
fails(#lines == 0, "level 54 without Reals: no tracker section")
level = 55
txt, lines = lineText()
fails(#lines > 0 and txt:find("Undermine Reals", 1, true), "level 55: Reals section shows")
fails(txt:find("0 today", 1, true) and txt:find("0/250", 1, true), "starts at 0 today, 0/250")
fails(txt:find("Daily reset in 6h 0m", 1, true), "daily reset countdown from GetQuestResetTime")
fails(not txt:find("Weekly", 1, true), "no weekly before level 60")

-- 3. Login filling in the count is NOT counted as earned today
currencyLoaded = false
FP.db = {}
fire("PLAYER_ENTERING_WORLD")
currencyLoaded = true
reals = 87
fire("CURRENCY_DISPLAY_UPDATE")
fails(FP.db.reals.today == 0, "count arriving after login is not 'earned today', got " .. tostring(FP.db.reals.today))

-- 4. Boss kill in a dungeon: new Reals credited to that boss and dungeon
nowT = nowT + 60
inInst, instName = true, "Scholomance"
fire("ENCOUNTER_END", 1, "Rattlegore", 1, 5, 1)
reals = 88
fire("CURRENCY_DISPLAY_UPDATE")
fails(FP.db.reals.today == 1, "boss Real counted")
fire("ENCOUNTER_END", 2, "Ras Frostwhisper", 1, 5, 1)
reals = 91
fire("CURRENCY_DISPLAY_UPDATE")
fails(FP.db.reals.today == 4, "last-boss Reals counted (3)")
txt = lineText()
fails(txt:find("4 today", 1, true) and txt:find("91/250", 1, true), "header shows 4 today, 91/250")
fails(txt:find("Scholomance today:", 1, true) and txt:find("Rattlegore", 1, true) and txt:find("Ras Frostwhisper", 1, true),
    "inside the dungeon: lists bosses that already paid today")

-- 5. Boss without an encounter event: credited to the looted corpse
nowT = nowT + 300
target = { name = "Jandice Barov", dead = true }
fire("LOOT_OPENED")
reals = 92
fire("CURRENCY_DISPLAY_UPDATE")
txt = lineText()
fails(txt:find("Jandice Barov", 1, true), "Reals from a looted corpse credit that boss")

-- 6. Spending Reals doesn't reduce 'today'; outside the dungeon the summary lists dungeons
reals = 17
fire("CURRENCY_DISPLAY_UPDATE")
fails(FP.db.reals.today == 5, "spending doesn't change today's earnings")
inInst, instName = false, nil
txt = lineText()
fails(txt:find("Today:", 1, true) and txt:find("Scholomance |cff33f29e+5", 1, true), "outside: per-dungeon summary, got " .. txt)

-- 7. Daily reset clears today's list
nowT = nowT + 7 * 3600
dailyLeft = 17 * 3600
txt = lineText()
fails(FP.db.reals.today == 0 and not txt:find("Today:", 1, true), "daily reset clears today's Reals")

-- 8. Cap warning
reals = 250
fire("CURRENCY_DISPLAY_UPDATE")
txt = lineText()
fails(txt:find("At the cap", 1, true), "at the cap: warns to spend")
reals = 40
fire("CURRENCY_DISPLAY_UPDATE")

-- 9. Weekly In Demand at level 60: available -> in log -> ready -> turned in -> done until reset
level = 60
txt = lineText()
fails(txt:find("Weekly:", 1, true) and txt:find("In Demand", 1, true) and txt:find("from Pix Xizzix", 1, true), "level 60: weekly pickup reminder")
log = { { isHeader = true, title = "Stranglethorn Vale" },
        { questID = 96090, title = "In Demand - Blackrock Legal Records", done = false } }
txt = lineText()
fails(txt:find("In Demand - Blackrock Legal Records", 1, true) and txt:find("in your quest log", 1, true), "weekly in progress")
fails(txt:find("weekly reset in 3d 0h", 1, true), "the weekly shows its own reset, not the daily one")
log[2].done = true
txt = lineText()
fails(txt:find("ready to turn in", 1, true), "weekly ready to turn in")
fire("QUEST_LOG_UPDATE")
log = {}
fire("QUEST_TURNED_IN", 96090)
txt = lineText()
fails(txt:find("Weekly In Demand done", 1, true) and txt:find("next in 3d 0h", 1, true), "weekly done until the weekly reset")
fails(FP.db.reals.weeklyIDs[96090], "the turned-in In Demand ID is remembered for next week's check")
nowT = nowT + 3 * 86400 + 60
weeklyLeft = 7 * 86400 - 60
txt = lineText()
fails(txt:find("from Pix Xizzix", 1, true), "after the weekly reset: reminder is back")
flagged[96088] = true -- done on another session: server flag still says completed
FP.db.reals.weeklyDoneUntil = nil
txt = lineText()
fails(txt:find("Weekly In Demand done", 1, true), "server completion flag counts as done this week")
flagged[96088] = nil
FP.db.reals.weeklyDoneUntil = nil

-- 10. Hiding from the tracker, map arrow
U.SetTracked(false)
fails(#U.TrackerLines() == 0, "hidden: no section")
U.SetTracked(true)
local _, _, meta = U.TrackerLines()
meta[1].rightClick()
fails(waypoints[#waypoints] and waypoints[#waypoints].npc == "Pix Xizzix" and waypoints[#waypoints].area == 33, "right-click: arrow to Pix")

-- 11. Fallback weekly reset (no C_DateAndTime): next Tuesday 15:00 UTC, in the future
do
    _G.C_DateAndTime = nil
    log = {}
    fire("QUEST_TURNED_IN", 96088)
    local untilT = FP.db.reals.weeklyDoneUntil
    fails(untilT and untilT > nowT and untilT - nowT <= 7 * 86400, "fallback weekly reset is within a week")
    fails(math.floor(untilT / 86400) % 7 == 5 and untilT % 86400 == 15 * 3600, "fallback reset is Tuesday 15:00 UTC")
end

-- 12. Rewards window builds against the real Theme, shows affordability, Shift-click links
do
    local function makeObj(name)
        local o = { _shown = true, _w = 200, _h = 20, _text = "", _scripts = {} }
        setmetatable(o, { __index = function(_, k)
            if type(k) ~= "string" or not k:match("^%u") then return nil end -- fields stay nil, methods exist
            if k == "ScrollBar" or k == "ThumbTexture" or k:match("Button$") then return nil end -- child widgets
            return function(self, ...)
                if k == "SetText" then self._text = tostring((...) or "")
                elseif k == "GetText" then return self._text
                elseif k == "Show" then self._shown = true
                elseif k == "Hide" then self._shown = false
                elseif k == "IsShown" or k == "IsVisible" then return self._shown
                elseif k == "SetShown" then self._shown = (...) and true or false
                elseif k == "SetScript" or k == "HookScript" then local ev, fn = ...; self._scripts[ev] = fn
                elseif k == "GetScript" then return self._scripts[(...)]
                elseif k == "CreateTexture" or k == "CreateFontString" then return makeObj()
                elseif k == "GetWidth" then return self._w
                elseif k == "GetHeight" then return self._h
                elseif k == "SetChecked" then self._checked = (...) and true or false
                elseif k == "GetChecked" then return self._checked
                elseif k == "GetFrameLevel" then return 1
                elseif k == "GetStringWidth" then return #self._text * 6
                elseif k == "GetName" then return name
                end
            end
        end })
        if name then _G[name] = o end
        return o
    end
    _G.UIParent = makeObj("UIParent")
    _G.CreateFrame = function(_, name) return makeObj(name) end
    _G.UISpecialFrames, _G.tinsert = {}, table.insert
    local linked
    _G.ChatEdit_InsertLink = function(l) linked = l end
    _G.IsShiftKeyDown = function() return true end
    _G.GetItemInfo = function(id)
        if id == 272437 then return "Adaptive Combat Assistant", "|Hitem:272437|h[Adaptive Combat Assistant]|h", 3 end
    end
    _G.GameTooltip = makeObj("GameTooltip")
    assert(loadfile(dir .. "/Theme.lua"))("EZGG", FP)
    reals = 80
    U.ShowRewards()
    fails(_G.EZGGRealsFrame and _G.EZGGRealsFrame:IsShown(), "rewards window opens")
    local trinket, cloak
    for _, r in ipairs(U._WindowRows()) do
        if r.itemID == 272437 then trinket = r end
        if r.itemID == 272411 then cloak = r end
    end
    fails(trinket and trinket.name:GetText():find("Adaptive Combat Assistant", 1, true), "item name from the game")
    fails(trinket.cost:GetText():find("45 more", 1, true), "125-Real trinket with 80 Reals: 45 more, got " .. trinket.cost:GetText())
    fails(cloak and cloak.name:GetText():find("Arcanoweave Cloak", 1, true), "uncached item shows its built-in name")
    fails(cloak.cost:GetText():find("ReadyCheck-Ready", 1, true) and cloak.cost:GetText():find("75", 1, true), "75-Real cloak is affordable with 80 (tick icon)")
    trinket._scripts.OnClick(trinket)
    fails(linked and linked:find("272437", 1, true), "Shift-click links the item in chat")
    fails(#U._WindowRows() == 36, "one row per item")
end
print("OK undermine")
