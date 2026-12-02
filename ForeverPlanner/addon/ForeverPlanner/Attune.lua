-- Forever Planner: attunement tracker (/fp attune)
-- Steps are quest IDs, so progress comes from the game itself
-- (C_QuestLog.IsQuestFlaggedCompleted), not from guesses.
--
-- Source for every quest ID, NPC, coordinate, level and objective: QuestieDB's
-- WoW Forever data (QuestieDB v1.1.9, decoded 2026-12-02; no Forever-specific
-- corrections exist for these quests). Cross-checked with guides that say
-- Blizzard kept the attunement unchanged from Classic and not account-wide:
--   https://bald.gg/wow-forever/blog/wow-forever-onyxia-attunement-guide
--   https://www.warcrafttavern.com/forever/news/onyxias-lair-raid-will-still-require-attunement-in-wow-forever/
-- If QuestieDB is installed, the add-on also checks each quest's name and level
-- against it at runtime and flags any mismatch.
local _, FP = ...
local A = {}
FP.Attune = A

-- Zones: QuestieDB area IDs (for TomTom) and names.
local Z = {
    BADLANDS = { 3, "Badlands" }, ORGRIMMAR = { 1637, "Orgrimmar" }, DESOLACE = { 405, "Desolace" },
    WPL = { 28, "Western Plaguelands" }, DUSTWALLOW = { 15, "Dustwallow Marsh" }, WINTERSPRING = { 618, "Winterspring" },
    SWAMP = { 8, "Swamp of Sorrows" }, TANARIS = { 440, "Tanaris" }, WETLANDS = { 11, "Wetlands" },
    BURNING = { 46, "Burning Steppes" }, REDRIDGE = { 44, "Redridge Mountains" }, STORMWIND = { 1519, "Stormwind City" },
}

-- A step: quests (any one completes it), title, where (zone, x, y, label),
-- todo (what to do), level, dungeon, note, parallel (steps sharing a tag can
-- be done in any order), optional.
A.LIST = {
    {
        key = "onyxia",
        name = "Onyxia's Lair",
        reward = "Drakefire Amulet (keep it in your bags; it doesn't need to be worn)",
        Horde = {
            { quests = { 4903 }, title = "Warlord's Command", level = 55, dungeon = "Lower Blackrock Spire",
              where = { Z.BADLANDS, 5.8, 47.5, "Warlord Goretooth, Kargath" },
              todo = "Kill Highlord Omokk, War Master Voone and Overlord Wyrmthalak in Lower Blackrock Spire, and loot the Important Blackrock Documents (a small pile of documents in LBRS). Return to Goretooth.",
              note = "The quest can also start from the item Warlord Goretooth's Command." },
            { quests = { 4941 }, title = "Eitrigg's Wisdom", level = 55,
              where = { Z.ORGRIMMAR, 34.3, 39.4, "Eitrigg, then Thrall, in Thrall's chamber" },
              todo = "Talk to Eitrigg in Thrall's chamber, then turn in to Thrall." },
            { quests = { 4974 }, title = "For The Horde!", level = 55, dungeon = "Upper Blackrock Spire",
              where = { Z.ORGRIMMAR, 31.7, 37.8, "Thrall" },
              todo = "Kill Warchief Rend Blackhand in Upper Blackrock Spire and bring his head to Thrall." },
            { quests = { 6566 }, title = "What the Wind Carries", level = 55,
              where = { Z.ORGRIMMAR, 31.7, 37.8, "Thrall" },
              todo = "Listen to Thrall." },
            { quests = { 6567 }, title = "The Champion of the Horde", level = 55,
              where = { Z.DESOLACE, 54.0, 2.0, "Rexxar (walks the main road)" },
              todo = "Find Rexxar. He walks the road through Desolace between Stonetalon and Feralas; ride it end to end." },
            { quests = { 6568 }, title = "The Testament of Rexxar", level = 55,
              where = { Z.WPL, 50.8, 77.8, "Myranda the Hag, Sorrow Hill" },
              todo = "Take Rexxar's Letter to Myranda the Hag." },
            { quests = { 6569 }, title = "Oculus Illusions", level = 55, dungeon = "Blackrock Spire",
              where = { Z.WPL, 50.8, 77.8, "Myranda the Hag" },
              todo = "Collect 20 Black Dragonspawn Eyes from the Rage Talon dragonspawn in Blackrock Spire, then return to Myranda." },
            { quests = { 6570 }, title = "Emberstrife", level = 55,
              where = { Z.DUSTWALLOW, 56.7, 87.7, "Emberstrife's Den, the Wyrmbog" },
              todo = "Put on the Amulet of Draconic Subversion from Myranda and speak with Emberstrife." },
            { quests = { 6582 }, title = "The Test of Skulls, Scryer", level = 55, parallel = "skulls",
              where = { Z.WINTERSPRING, 52.7, 55.9, "Scryer (elite)" },
              todo = "Kill Scryer, a blue drake champion, and bring his skull to Emberstrife. Bring a group." },
            { quests = { 6583 }, title = "The Test of Skulls, Somnus", level = 55, parallel = "skulls",
              where = { Z.SWAMP, 76.0, 66.6, "Somnus (elite)" },
              todo = "Kill Somnus, the green drake champion, and bring his skull to Emberstrife. Bring a group." },
            { quests = { 6584 }, title = "The Test of Skulls, Chronalis", level = 55, parallel = "skulls",
              where = { Z.TANARIS, 64.2, 48.5, "Chronalis, outside the Caverns of Time (elite)" },
              todo = "Kill Chronalis and bring his skull to Emberstrife. Bring a group." },
            { quests = { 6585 }, title = "The Test of Skulls, Axtroz", level = 55,
              where = { Z.WETLANDS, 81.8, 48.2, "Axtroz, on the way to Grim Batol (elite)" },
              todo = "After the other three skulls: kill Axtroz, the red drake champion, and bring his skull to Emberstrife." },
            { quests = { 6601 }, title = "Ascension...", level = 55,
              where = { Z.DESOLACE, 54.0, 2.0, "Rexxar (walks the main road)" },
              todo = "Emberstrife sees through the charade. Take the Dull Drakefire Amulet to Rexxar." },
            { quests = { 6602 }, title = "Blood of the Black Dragon Champion", level = 55, dungeon = "Upper Blackrock Spire",
              where = { Z.DESOLACE, 54.0, 2.0, "Rexxar" },
              todo = "Kill General Drakkisath in Upper Blackrock Spire, loot his blood and bring it to Rexxar for the Drakefire Amulet." },
        },
        Alliance = {
            { quests = { 4182 }, title = "Dragonkin Menace", level = 48,
              where = { Z.BURNING, 85.8, 69.0, "Helendis Riverhorn, Morgan's Vigil" },
              todo = "Kill 15 Black Broodlings, 10 Black Dragonspawn, 4 Black Wyrmkin and 1 Black Drake in the Burning Steppes." },
            { quests = { 4183 }, title = "The True Masters (1)", level = 48,
              where = { Z.REDRIDGE, 24.9, 44.5, "Magistrate Solomon, Lakeshire" },
              todo = "Take Helendis Riverhorn's Letter to Magistrate Solomon." },
            { quests = { 4184 }, title = "The True Masters (2)", level = 48,
              where = { Z.STORMWIND, 80.2, 38.4, "Highlord Bolvar Fordragon, Stormwind Keep" },
              todo = "Take Solomon's Plea to Bolvar." },
            { quests = { 4185 }, title = "The True Masters (3)", level = 48,
              where = { Z.STORMWIND, 80.1, 38.2, "Lady Katrana Prestor, then Bolvar" },
              todo = "Speak with Lady Katrana Prestor, then with Bolvar." },
            { quests = { 4186 }, title = "The True Masters (4)", level = 48,
              where = { Z.REDRIDGE, 24.9, 44.5, "Magistrate Solomon, Lakeshire" },
              todo = "Take Bolvar's Decree to Magistrate Solomon." },
            { quests = { 4223 }, title = "The True Masters (5)", level = 48,
              where = { Z.BURNING, 84.7, 69.0, "Marshal Maxwell, Morgan's Vigil" },
              todo = "Speak with Marshal Maxwell." },
            { quests = { 4224 }, title = "The True Masters (6)", level = 48,
              where = { Z.BURNING, 65.0, 23.8, "Ragged John, in a cave to the north" },
              todo = "Hear Ragged John's story of Marshal Windsor, then return to Marshal Maxwell." },
            { quests = { 4241 }, title = "Marshal Windsor", level = 48, dungeon = "Blackrock Depths",
              where = { Z.BURNING, 84.7, 69.0, "Marshal Maxwell sends you" },
              todo = "Find Marshal Windsor in the prison of Blackrock Depths." },
            { quests = { 4242 }, title = "Abandoned Hope", level = 48,
              where = { Z.BURNING, 84.7, 69.0, "Marshal Maxwell, Morgan's Vigil" },
              todo = "Give Marshal Maxwell the bad news." },
            { quests = { 4264 }, title = "A Crumpled Up Note", level = 50, dungeon = "Blackrock Depths",
              where = nil,
              todo = "A random drop from the Dark Iron mobs in Blackrock Depths (loot everything). Bring it to Marshal Windsor in his cell." },
            { quests = { 4282 }, title = "A Shred of Hope", level = 50, dungeon = "Blackrock Depths",
              todo = "Kill General Angerforge and Golem Lord Argelmach in Blackrock Depths for Windsor's Lost Information, then return to Windsor." },
            { quests = { 4322 }, title = "Jail Break!", level = 50, dungeon = "Blackrock Depths",
              todo = "Escort Marshal Windsor out of Blackrock Depths while he frees his friends and gets his gear back. If he dies, the quest fails. Turn in to Marshal Maxwell.",
              note = "Windsor's cell must be opened: the Prison Cell Key drops from High Interrogator Gerstahn, or a rogue can pick the lock." },
            { quests = { 6402 }, title = "Stormwind Rendezvous", level = 50,
              where = { Z.STORMWIND, 74.2, 90.3, "Squire Rowe, at the city gates" },
              todo = "Speak with Squire Rowe so he can signal Marshal Windsor." },
            { quests = { 6403, 99435 }, title = "The Great Masquerade", level = 50,
              where = { Z.STORMWIND, 73.6, 91.0, "Reginald Windsor, at the city gates" },
              todo = "Follow and protect Reginald Windsor to Stormwind Keep, where Lady Prestor is unmasked. Turn in to Bolvar.",
              note = "If it fails, Squire Rowe offers it again (quest 99435)." },
            { quests = { 6501 }, title = "The Dragon's Eye", level = 50,
              where = { Z.WINTERSPRING, 54.5, 51.2, "Haleh, at the top of Mazthoril" },
              todo = "Find someone who can restore the Fragment of the Dragon's Eye: Haleh, at the top of the Mazthoril caves." },
            { quests = { 6502 }, title = "Drakefire Amulet", level = 50, dungeon = "Upper Blackrock Spire",
              where = { Z.WINTERSPRING, 54.5, 51.2, "Haleh" },
              todo = "Kill General Drakkisath in Upper Blackrock Spire, loot the Blood of the Black Dragon Champion and bring it to Haleh." },
        },
        -- Both factions: Upper Blackrock Spire's door needs a Seal of Ascension.
        -- One per group is enough.
        extra = {
            { quests = { 4742 }, title = "Seal of Ascension (UBRS key, part 1)", level = 57, optional = true, dungeon = "Lower Blackrock Spire",
              todo = "From Vaelan (a Scarshield Infiltrator) inside Lower Blackrock Spire: bring the Gemstones of Spirestone (Highlord Omokk), Smolderthorn (War Master Voone) and Bloodaxe (Overlord Wyrmthalak) plus an Unadorned Seal of Ascension (drops in LBRS).",
              note = "Upper Blackrock Spire's door needs it (still true on Forever, per players). Only one player in the group needs the key; get it if nobody in your group has one." },
            { quests = { 4743 }, title = "Seal of Ascension (UBRS key, part 2)", level = 57, optional = true,
              where = { Z.DUSTWALLOW, 56.7, 87.7, "Emberstrife, the Wyrmbog" },
              todo = "Beat Emberstrife down, place the Unforged Seal of Ascension, then use the Orb of Draconic Energy on him to forge the seal. Return to Vaelan for the Seal of Ascension." },
        },
    },
}

---------------------------------------------------------------------------
-- Progress, from the game's quest flags
---------------------------------------------------------------------------
local function completed(id)
    if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
        local ok, yes = pcall(C_QuestLog.IsQuestFlaggedCompleted, id)
        if ok then return yes and true or false end
    end
    if IsQuestFlaggedCompleted then return IsQuestFlaggedCompleted(id) and true or false end
    return false
end

local function inLog(id)
    if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then
        local ok, i = pcall(C_QuestLog.GetLogIndexForQuestID, id)
        return ok and i and i > 0
    end
    return GetQuestLogIndexByID and (GetQuestLogIndexByID(id) or 0) > 0
end

-- "5/20 Black Dragonspawn Eye" style progress for a quest in the log.
local function objectives(id)
    if not (C_QuestLog and C_QuestLog.GetQuestObjectives) then return nil end
    local ok, list = pcall(C_QuestLog.GetQuestObjectives, id)
    if not ok or type(list) ~= "table" then return nil end
    local parts = {}
    for _, o in ipairs(list) do
        if o.text and o.text ~= "" then parts[#parts + 1] = (o.finished and "|cff33ff99" or "") .. o.text .. (o.finished and "|r" or "") end
    end
    return #parts > 0 and table.concat(parts, ", ") or nil
end

-- Steps for the player's faction, each with .state:
-- "done", "active" (in the quest log), "ready" (can pick up now),
-- "level" (needs more levels), "later" (earlier steps first).
function A.Steps(att)
    local faction = UnitFactionGroup("player")
    local base = att[faction] or {}
    local level = UnitLevel("player")
    local out, blocked = {}, false
    local parallelDone = {}
    for _, s in ipairs(base) do
        local e = setmetatable({}, { __index = s })
        for _, q in ipairs(s.quests) do
            if completed(q) then e.state = "done" elseif inLog(q) then e.state, e.active = "active", q end
        end
        if not e.state then
            if blocked then e.state = "later"
            elseif level < s.level then e.state = "level"
            else e.state = "ready" end
        end
        if e.active then e.progress = objectives(e.active) end
        out[#out + 1] = e
        -- Anything not done blocks later steps, except steps in the same
        -- parallel group (the three Test of Skulls quests).
        if e.state ~= "done" then
            if s.parallel then parallelDone[s.parallel] = false else blocked = true end
        end
        local nextStep = base[#out + 1]
        if s.parallel and not (nextStep and nextStep.parallel == s.parallel) and parallelDone[s.parallel] == false then
            blocked = true
        end
    end
    local extraBlocked = false
    for _, s in ipairs(att.extra or {}) do
        local e = setmetatable({}, { __index = s })
        for _, q in ipairs(s.quests) do
            if completed(q) then e.state = "done" elseif inLog(q) then e.state, e.active = "active", q end
        end
        e.state = e.state or (extraBlocked and "later") or (level < s.level and "level" or "ready")
        if e.state ~= "done" then extraBlocked = true end
        if e.active then e.progress = objectives(e.active) end
        out[#out + 1] = e
    end
    return out
end

-- Done count and the next step that matters (active first, then ready).
function A.Summary(att)
    local steps = A.Steps(att)
    local done, total, nextStep = 0, 0, nil
    for _, e in ipairs(steps) do
        if not e.optional then
            total = total + 1
            if e.state == "done" then done = done + 1 end
            if not nextStep and e.state ~= "done" then nextStep = e end
        end
    end
    for _, e in ipairs(steps) do
        if not e.optional and e.state == "active" then nextStep = e; break end
    end
    return done, total, nextStep, steps
end

-- Lines for the on-screen tracker.
-- Returns the lines, and keys[i] = attunement key for each attunement's first line
-- (the tracker puts a "stop tracking" button there).
function A.TrackerLines()
    local out, keys = {}, {}
    FP.db.attune = FP.db.attune or {}
    for _, att in ipairs(A.LIST) do
        if FP.db.attune[att.key] then
            local done, total, nxt = A.Summary(att)
            keys[#out + 1] = att.key
            if done == total then
                out[#out + 1] = string.format("|cff33ff99%s attunement: done|r", att.name)
            else
                out[#out + 1] = string.format("|cffffd200%s|r %d/%d", att.name, done, total)
                if nxt then
                    local where = nxt.where and nxt.where[1] and (" |cff9d9d9d" .. nxt.where[1][2] .. "|r") or
                        (nxt.dungeon and (" |cff9d9d9d" .. nxt.dungeon .. "|r") or "")
                    local lvl = nxt.state == "level" and string.format(" |cffff8040(level %d)|r", nxt.level) or ""
                    out[#out + 1] = "  " .. nxt.title .. lvl .. where
                    if nxt.progress then out[#out + 1] = "    " .. nxt.progress end
                end
            end
        end
    end
    return out, keys
end

function A.SetTracked(key, on)
    FP.db.attune = FP.db.attune or {}
    FP.db.attune[key] = on or nil
    if FP.Goals then FP.Goals.Update() end
    if A.Update then A.Update() end
end

-- TomTom arrow to a step's NPC, if TomTom is installed.
function A.Waypoint(e)
    local w = e.where
    if not (w and w[1]) then
        FP:Print(e.title .. (e.dungeon and (": inside " .. e.dungeon .. ".") or ": no fixed location."))
        return
    end
    local area, zoneName = w[1][1], w[1][2]
    local map = FP.Merchant.MapForArea and FP.Merchant.MapForArea(area)
    if TomTom and TomTom.AddWaypoint and map then
        TomTom:AddWaypoint(map, w[2] / 100, w[3] / 100, { title = e.title .. ": " .. w[4], from = "Forever Planner" })
        FP:Print(string.format("TomTom arrow set: %s, %s %.1f, %.1f.", w[4], zoneName, w[2], w[3]))
    else
        FP:Print(string.format("%s: %s, %s %.1f, %.1f.", e.title, w[4], zoneName, w[2], w[3]))
    end
end

-- Runtime check against QuestieDB: same names and levels as when this was written?
function A.Verify()
    local Q = _G.LibQuestieDB and _G.LibQuestieDB.Quest
    if not (Q and Q.name) then return nil end
    local problems = {}
    for _, att in ipairs(A.LIST) do
        for _, faction in ipairs({ "Horde", "Alliance", "extra" }) do
            for _, s in ipairs(att[faction] or {}) do
                for _, q in ipairs(s.quests) do
                    local ok, name = pcall(Q.name, q)
                    local lok, lvl = pcall(Q.requiredLevel or function() end, q)
                    if not ok or not name then
                        problems[#problems + 1] = string.format("quest %d (%s) isn't in QuestieDB", q, s.title)
                    elseif lok and lvl and lvl ~= s.level then
                        problems[#problems + 1] = string.format("%s: level %d here, %d in QuestieDB", s.title, s.level, lvl)
                    end
                end
            end
        end
    end
    return problems
end

FP:On("QUEST_TURNED_IN", function() FP:Schedule("attune", 1, function() if FP.Goals then FP.Goals.Update() end; if A.Update then A.Update() end end) end)
FP:On("QUEST_ACCEPTED", function() FP:Schedule("attune", 1, function() if FP.Goals then FP.Goals.Update() end; if A.Update then A.Update() end end) end)
FP:On("QUEST_LOG_UPDATE", function() FP:Schedule("attune", 2, function() if FP.Goals then FP.Goals.Update() end; if A.Update then A.Update() end end) end)
FP:On("PLAYER_LEVEL_UP", function() FP:Schedule("attune", 2, function() if FP.Goals then FP.Goals.Update() end; if A.Update then A.Update() end end) end)

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local WIDTH, ROW_H = 640, 34
local win, scroll, content, trackBox, header
local rows = {}

local STATE = {
    done   = { "|cff33ff99done|r",     0.55 },
    active = { "|cffffd200on it|r",    1 },
    ready  = { "|cffffffffnext|r",     1 },
    level  = { "|cffff8040level %d|r", 0.8 },
    later  = { "|cff808080later|r",    0.6 },
}

local function stepTooltip(row)
    local e = row.step
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:AddLine(e.title)
    GameTooltip:AddLine(e.todo, 1, 1, 1, true)
    if e.progress then GameTooltip:AddLine(e.progress, 0.2, 1, 0.6, true) end
    if e.note then GameTooltip:AddLine(e.note, 1, 0.82, 0, true) end
    if e.where then
        GameTooltip:AddLine(string.format("%s, %s %.1f, %.1f", e.where[4], e.where[1][2], e.where[2], e.where[3]), 0.6, 0.8, 1, true)
    end
    if e.dungeon then GameTooltip:AddLine("Dungeon: " .. e.dungeon, 0.6, 0.8, 1) end
    GameTooltip:AddLine(string.format("Needs level %d.  Quest %s.", e.level, table.concat(e.quests, " or ")), 0.6, 0.6, 0.6)
    GameTooltip:AddLine(e.where and (TomTom and "Click: TomTom arrow." or "Click: print the location.") or "", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

local function getRow(i)
    local r = rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, content)
    r:SetSize(WIDTH - 50, ROW_H)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    r.state = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.state:SetPoint("TOPLEFT", 4, -3)
    r.state:SetWidth(60)
    r.state:SetJustifyH("LEFT")
    r.title = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    r.title:SetPoint("TOPLEFT", 68, -2)
    r.title:SetWidth(270)
    r.title:SetJustifyH("LEFT")
    r.title:SetWordWrap(false)
    r.where = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.where:SetPoint("TOPRIGHT", -4, -3)
    r.where:SetWidth(240)
    r.where:SetJustifyH("RIGHT")
    r.where:SetWordWrap(false)
    r.todo = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    r.todo:SetPoint("TOPLEFT", 68, -18)
    r.todo:SetWidth(WIDTH - 130)
    r.todo:SetJustifyH("LEFT")
    r.todo:SetWordWrap(false)
    r.hl = r:CreateTexture(nil, "HIGHLIGHT")
    r.hl:SetAllPoints()
    r.hl:SetColorTexture(0.2, 1, 0.6, 0.1)
    r:SetScript("OnEnter", function(self) if self.step then stepTooltip(self) end end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:SetScript("OnClick", function(self) if self.step then A.Waypoint(self.step) end end)
    rows[i] = r
    return r
end

local function build()
    win = CreateFrame("Frame", "ForeverPlannerAttune", UIParent)
    win:SetSize(WIDTH, 560)
    win:SetPoint("CENTER")
    win:SetFrameStrata("DIALOG")
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    win:SetClampedToScreen(true)
    tinsert(UISpecialFrames, "ForeverPlannerAttune")
    local bg = win:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.05, 0.05, 0.08, 0.95)
    local edge = win:CreateTexture(nil, "BORDER")
    edge:SetPoint("TOPLEFT"); edge:SetPoint("TOPRIGHT"); edge:SetHeight(2)
    edge:SetColorTexture(0.2, 1, 0.6, 0.8)
    local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -12)
    title:SetText("Forever Planner: attunements")
    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)

    header = win:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    header:SetPoint("TOPLEFT", 16, -42)
    header:SetJustifyH("LEFT")

    trackBox = CreateFrame("CheckButton", nil, win, "UICheckButtonTemplate")
    trackBox:SetSize(24, 24)
    trackBox:SetPoint("TOPRIGHT", -150, -38)
    trackBox.label = trackBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    trackBox.label:SetPoint("LEFT", trackBox, "RIGHT", 2, 0)
    trackBox.label:SetText("Show on the tracker")
    trackBox:SetScript("OnClick", function(self) A.SetTracked(A.LIST[1].key, self:GetChecked()) end)

    scroll = CreateFrame("ScrollFrame", "ForeverPlannerAttuneScroll", win, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 12, -70)
    scroll:SetPoint("BOTTOMRIGHT", -32, 12)
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(WIDTH - 50, 1)
    scroll:SetScrollChild(content)
end

function A.Update()
    if not (win and win:IsShown()) then return end
    local att = A.LIST[1]
    local done, total, _, steps = A.Summary(att)
    local faction = UnitFactionGroup("player") or "?"
    header:SetText(string.format("|cffffd200%s|r  (%s)   %d of %d steps done.   Reward: %s",
        att.name, faction, done, total, att.reward))
    header:SetWidth(WIDTH - 220)
    trackBox:SetChecked(FP.db.attune and FP.db.attune[att.key] and true or false)
    local i = 0
    for _, e in ipairs(steps) do
        i = i + 1
        local r = getRow(i)
        local st = STATE[e.state] or STATE.later
        r.step = e
        r.state:SetText(st[1]:format(e.level))
        r.title:SetText((e.optional and "|cffffd100(one per group)|r " or "") .. e.title)
        r.where:SetText(e.where and (e.where[4] .. ", " .. e.where[1][2]) or (e.dungeon or ""))
        r.todo:SetText(e.progress and ("|cff33ff99" .. e.progress .. "|r") or e.todo)
        r:SetAlpha(st[2])
        r:Show()
    end
    for j = i + 1, #rows do rows[j]:Hide(); rows[j].step = nil end
    content:SetHeight(math.max(i * ROW_H, 1))
end

function A.Toggle()
    if not win then build() end
    win:SetShown(not win:IsShown())
    A.Update()
    if win:IsShown() then
        local problems = A.Verify()
        if problems and #problems > 0 then
            FP:Print("|cffff4040Attunement data differs from QuestieDB:|r " .. table.concat(problems, "; ") ..
                ". Please report this; the steps may need updating.")
        end
    end
end
