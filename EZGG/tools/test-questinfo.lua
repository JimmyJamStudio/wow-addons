-- Offline tests for EZGG QuestInfo.lua (quest details window opened from the tracker).
--   luajit tools/test-questinfo.lua addon/EZGG
local dir = arg[1] or "addon/EZGG"
local function fails(c, m) if not c then print("FAIL: " .. m); os.exit(1) end end

local handlers = {}
local FP = { db = {} }
function FP:Print() end
function FP:On(ev, fn) handlers[ev] = handlers[ev] or {}; handlers[ev][#handlers[ev] + 1] = fn end
function FP:Schedule(_, _, fn) fn() end
local function fire(ev, ...) for _, fn in ipairs(handlers[ev] or {}) do fn(ev, ...) end end

-- Frames: every method exists; the ones the code reads return something sensible.
local created = {}
local function frame(kind, name, parent, template)
    local f = { kind = kind, name = name, parent = parent, template = template, shown = kind ~= "Window",
                attrs = {}, scripts = {}, hooks = {}, left = 100, right = 540, bottom = 200, escale = 1 }
    local m = {
        Show = function(s) s.shown = true end, Hide = function(s)
            local was = s.shown
            s.shown = false
            if was and s.hooks.OnHide then s.hooks.OnHide(s) end
        end,
        IsShown = function(s) return s.shown end,
        SetAttribute = function(s, k, v) s.attrs[k] = v end,
        RegisterForClicks = function(s, ...) s.clicks = { ... } end,
        SetScript = function(s, k, fn) s.scripts[k] = fn end,
        HookScript = function(s, k, fn) s.hooks[k] = fn end,
        SetPoint = function(s, ...) s.point = { ... } end,
        GetLeft = function(s) return s.left end, GetRight = function(s) return s.right end,
        GetBottom = function(s) return s.bottom end,
        GetEffectiveScale = function(s) return s.escale end,
        GetWidth = function() return 384 end,
        GetStringHeight = function() return 12 end,
        SetText = function(s, t) s.text = t end, GetText = function(s) return s.text end,
        SetEnabled = function(s, v) s.enabled = v and true or false end,
        CreateFontString = function(s) return frame("FontString", nil, s) end,
        CreateTexture = function(s) return frame("Texture", nil, s) end,
    }
    setmetatable(f, { __index = function(_, k) return m[k] or function() end end })
    created[#created + 1] = f
    return f
end
_G.CreateFrame = function(kind, name, parent, template)
    local f = frame(kind, name, parent, template)
    if name then _G[name] = f end
    return f
end
_G.UIParent = frame("Frame", "UIParent")
_G.GameTooltip = frame("GameTooltip")
_G.QuestLogMicroButton = frame("Button", "QuestLogMicroButton")
local combat = false
_G.InCombatLockdown = function() return combat end
_G.GetBindingKey = function() return "L" end
_G.GetBindingText = function(k) return k end
_G.IsInGroup = function() return true end
_G.unpack = _G.unpack or table.unpack

FP.Theme = {
    C = {},
    Window = function(name) local w = frame("Window", name, UIParent); _G[name] = w; return w end,
    Button = function(parent, _, _, text) local b = frame("Button", nil, parent); b.text = text; return b end,
    Backdrop = function() end, StyleScrollBar = function() end,
}
FP.Market = { FormatGold = function(c) return c .. "c" end }

-- A quest log: a Felwood header, then the quest.
local log = {
    { isHeader = true, title = "Felwood" },
    { title = "Cleansing Felwood", level = 54, questID = 4101, isComplete = nil },
}
local selected
local blizzardWindows = 0
_G.C_QuestLog = {
    GetLogIndexForQuestID = function(id) for i, e in ipairs(log) do if e.questID == id then return i end end end,
    GetInfo = function(i) return log[i] end,
    IsComplete = function() return false end,
    SetSelectedQuest = function(id) selected = id end,
    GetTitleForQuestID = function() return nil end,
    IsPushableQuest = function() return true end,
    GetQuestObjectives = function() return {
        { text = "Corrupted Soul Shard: 3/6", finished = false },
        { text = "Felpaw Wolf slain: 8/8", finished = true },
    } end,
}
_G.GetQuestLogQuestText = function() return "The forest is dying, <name>.", "Bring me 6 Corrupted Soul Shards." end
_G.GetQuestLogRewardMoney = function() return 12500 end
_G.GetQuestLogRewardXP = function() return 6200 end
_G.GetNumQuestLogRewards = function() return 1 end
_G.GetQuestLogRewardInfo = function() return "Elixir of Fortitude", 134800, 2, 1, true, 3825 end
_G.GetNumQuestLogChoices = function() return 2 end
_G.GetQuestLogChoiceInfo = function(i) return i == 1 and "Felwood Boots" or "Felwood Gloves", 1, 1, 2, true, 5000 + i end
-- Opening any Blizzard window from addon code is what tainted bag clicks: never allowed here.
for _, fn in ipairs({ "ShowUIPanel", "ToggleQuestLog", "ToggleWorldMap", "QuestMapFrame_OpenToQuestDetails" }) do
    _G[fn] = function() blizzardWindows = blizzardWindows + 1 end
end
_G.C_Map = { OpenWorldMap = function() blizzardWindows = blizzardWindows + 1 end }

assert(loadfile(dir .. "/QuestInfo.lua"))("EZGG", FP)
local QI = FP.QuestInfo

-- 1. Everything about the quest, read without opening anything
local q = QI.Collect(4101)
fails(q.title == "Cleansing Felwood" and q.level == 54 and q.zone == "Felwood", "title, level and log zone")
fails(selected == 4101, "the quest is picked (that's what the text and reward calls read)")
fails(#q.objectives == 2 and q.objectives[2].done and not q.objectives[1].done, "objectives with progress")
fails(q.description:find("forest is dying", 1, true) and q.objectiveText:find("6 Corrupted", 1, true), "quest text")
fails(q.money == 12500 and q.xp == 6200, "money and XP rewards")
fails(#q.rewards == 1 and q.rewards[1].itemID == 3825 and q.rewards[1].count == 2, "item reward")
fails(#q.choices == 2 and q.choices[2].name == "Felwood Gloves", "reward choices")

-- 2. The window, and the secure Quest Log button beside it (not inside it)
local linked = false
QI.Show(4101, { nav = { kind = "Target", label = "Shards", zoneName = "Felwood", x = 40, y = 50, areaID = 361 },
                link = function() linked = true end })
local win = _G.EZGGQuestInfo
fails(win and win.shown, "the details window opens")
fails(blizzardWindows == 0, "no Blizzard window is opened from addon code")
local sb = _G.EZGGQuestLogButton
fails(sb and sb.template == "SecureActionButtonTemplate" and sb.parent == UIParent, "secure button parented to UIParent, not the window")
fails(sb.attrs.type == "click" and sb.attrs.clickbutton == QuestLogMicroButton, "it makes the game click the Quest Log micro button")
fails(sb.clicks[1] == "LeftButtonUp" and sb.attrs.useOnKeyDown == false, "one click per press (no open-then-close)")
fails(sb.shown and sb.point[2] == UIParent and sb.point[4] == 540 - 16 and sb.point[5] == 212, "placed over its slot")
fails(win.linkBtn.enabled and win.arrowBtn.enabled and win.shareBtn.enabled, "arrow, link and share available")
win.linkBtn.scripts.OnClick()
fails(linked, "Link puts the quest in chat")

-- Dragging the window: the button follows (out of combat)
win.right, win.bottom = 700, 300
win.hooks.OnUpdate(win, 1)
fails(sb.point[4] == 684 and sb.point[5] == 312, "the button follows the window")

-- 3. Combat: secure frames can't be shown, hidden or moved. Hidden as combat starts...
fire("PLAYER_REGEN_DISABLED")
combat = true
fails(not sb.shown and win.logHint.shown and win.logHint.text:find("L", 1, true), "in combat: button hidden, 'press L' shown")
-- ...the window still works in combat, and never touches the secure button there.
local moved = sb.point
QI.Show(4101, {})
win.right = 900
win.hooks.OnUpdate(win, 1)
fails(win.shown and not sb.shown and sb.point == moved, "window opens and moves in combat; secure button left alone")
win:Hide()
fails(not sb.shown, "closing in combat keeps it hidden")
QI.Show(4101, {})
combat = false
fire("PLAYER_REGEN_ENABLED")
fails(sb.shown and sb.point[4] == 900 - 16, "after combat the button comes back at the window's new spot")

-- Closing the window hides it
win:Hide()
fails(not sb.shown, "closing the window hides the button")

-- Field of Honor has only currency rewards. Test the actual visible lines.
do
    local function visible()
        local lines = {}
        for _, line in ipairs(win.lines) do
            if line.shown then lines[#lines+1] = line.text end
        end
        return table.concat(lines, " ")
    end
    log[3] = { title = "Field of Honor: Week 2", level = 60, questID = 96913 }
    local money, xp, items, choices = GetQuestLogRewardMoney, GetQuestLogRewardXP, GetNumQuestLogRewards, GetNumQuestLogChoices
    local function zero() return 0 end
    GetQuestLogRewardMoney, GetQuestLogRewardXP, GetNumQuestLogRewards, GetNumQuestLogChoices = zero, zero, zero, zero
    local currencies = {}
    C_QuestInfoSystem = { GetQuestRewardCurrencies = function(id) if id == 96913 then return currencies end end }
    QI.Show(96913)
    fails(not visible():find("Rewards") and not win.items[1].shown, "no stale items while waiting for rewards")
    currencies = {
        { name = "Honor Points", totalRewardAmount = 300, texture = 101 },
        { name = "Rank Points", baseRewardAmount = 400, totalRewardAmount = 500, texture = 102 },
    }
    GetQuestLogRewardHonor = function() return 300 end
    fire("QUEST_LOG_UPDATE")
    local shown = visible()
    fails(shown:find("Rewards") and shown:find("|T101:18:18|t") and shown:find("300|r Honor Points")
        and shown:find("500|r Rank Points") and select(2, shown:gsub("Honor Points", "")) == 1, "weekly shows both currencies once")
    C_QuestInfoSystem = nil
    C_QuestLog.GetQuestRewardCurrencies = function() return { currencies[2] } end
    fails(#QI.Collect(96913).bonuses == 2, "separate honor reward alongside rank currency")
    GetQuestLogRewardHonor, C_QuestLog.GetQuestRewardCurrencies = nil, nil
    GetNumQuestLogRewardCurrencies = function() return 1 end
    GetQuestLogRewardCurrencyInfo = function() return "Tokens", 103, 7, 123 end
    fails(QI.Collect(96913).bonuses[1].amount == 7, "legacy currency reward")
    GetNumQuestLogRewardCurrencies, GetQuestLogRewardCurrencyInfo = nil, nil
    GetQuestLogRewardMoney, GetQuestLogRewardXP, GetNumQuestLogRewards, GetNumQuestLogChoices = money, xp, items, choices
    GetQuestLogChoiceInfoLootType = function(i) return i == 2 and 1 or 0 end
    C_QuestLog.GetQuestRewardCurrencyInfo = function(id, i, choice)
        if id == 4101 and i == 2 and choice then return currencies[2] end
    end
    local mixed = QI.Show(4101)
    fails(#mixed.choices == 2 and mixed.choices[2].amount == 500 and visible():find("Choose one:.*Rank Points"),
        "optional currency stays with item choices")
    GetQuestLogChoiceInfoLootType, C_QuestLog.GetQuestRewardCurrencyInfo = nil, nil
    log[3] = nil
    C_QuestInfoSystem = {
        GetQuestRewardSpells = function() return { 123 } end,
        GetQuestRewardSpellInfo = function() return { name = "Healing Touch", texture = 104 } end,
    }
    C_QuestLog.GetQuestLogMajorFactionReputationRewards = function() return { { factionID = 2747, rewardAmount = 150 } } end
    C_Reputation = { GetFactionDataByID = function() return { name = "Barkskin Burrow" } end }
    GetQuestLogRewardTitle = function() return "Explorer" end
    GetQuestLogRewardSkillPoints = function() return "Leatherworking", 105, 5 end
    QI.Show(4101)
    shown = visible()
    fails(shown:find("Healing Touch") and shown:find("150|r Barkskin Burrow reputation")
        and shown:find("Title: Explorer") and shown:find("5|r Leatherworking"), "extra rewards alongside money, XP and items")
    C_QuestInfoSystem, C_QuestLog.GetQuestLogMajorFactionReputationRewards, C_Reputation = nil, nil, nil
    GetQuestLogRewardTitle, GetQuestLogRewardSkillPoints = nil, nil
    fails(not visible():find("Rank Points") and win.items[3].shown, "switching quests restores normal items")
end

-- 4. The quest finishes (turned in): an open window closes on the next log update
QI.Show(4101, {})
table.remove(log, 2)
fire("QUEST_LOG_UPDATE")
fails(not win.shown, "window closes when the quest leaves the log")

print("OK quest info")
