-- Entry points for players who don't know the names of EZGG's modules yet.
local _, FP = ...
local UI, T = FP.UI, FP.Theme
local function label(parent, x, y, width, text, font)
    local f = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    f:SetPoint("TOPLEFT", x, -y)
    f:SetWidth(width)
    f:SetJustifyH("LEFT")
    f:SetWordWrap(true)
    f:SetText(text)
    return f
end

local function button(parent, x, y, width, text, action, primary)
    local b = T.Button(parent, width, 28, text, {primary = primary})
    b:SetPoint("TOPLEFT", x, -y)
    b:SetScript("OnClick", function() action() end)
    return b
end

local function trackerChoice(parent, x, y)
    local cb = T.Checkbox(parent, "Hide Blizzard and Questie quest lists", function()
        return FP.db.tracker.hideBlizzTracker
    end, function(v)
        FP.db.tracker.hideBlizzTracker = v
        FP.Goals.ApplyExternalTrackerHide()
    end)
    cb:SetPoint("TOPLEFT", x, -y)
    return cb
end

local welcome
function UI.ShowWelcome()
    if not welcome then
        local w = T.Window("EZGGWelcome", 484, 342, "Welcome to EZGG")
        welcome = w
        w:SetFrameStrata("DIALOG")
        w:SetScript("OnHide", function() FP.db.welcomed = true end)
        local logo = w:CreateTexture(nil, "OVERLAY")
        logo:SetSize(52, 52)
        logo:SetPoint("TOPLEFT", 22, -56)
        logo:SetTexture("Interface\\AddOns\\EZGG\\Media\\logo")
        label(w, 90, 58, 370, "Ready to play", "GameFontNormalLarge")
        label(w, 90, 84, 362, "Track quests, plan dungeon runs and see which materials you still need to craft.")
        w.choice = trackerChoice(w, 26, 140)
        label(w, 49, 164, 408, "Leave this checked to use EZGG’s tracker on its own. Questie map pins stay visible.", "GameFontHighlightSmall")
        label(w, 26, 213, 432, "Click the minimap icon or type |cffffd240/ezgg|r to open the Hub. Visit Home for shortcuts and Settings to change these choices.")
        button(w, 24, 286, 148, "Start playing", function() w:Hide() end, true)
        button(w, 182, 286, 126, "Quick tour", function() w:Hide(); UI.StartTour() end)
        button(w, 318, 286, 142, "Customize", function() w:Hide(); UI.ShowOptions("simple") end)
    end
    welcome.choice.refresh()
    welcome:Show()
end

local function welcomeWhenReady()
    if FP.db and not FP.db.welcomed and not (InCombatLockdown and InCombatLockdown()) then
        UI.ShowWelcome()
    end
end

FP:On("PLAYER_LOGIN", function()
    if FP.db and not FP.db.welcomed then FP:Schedule("welcome", 2.5, welcomeWhenReady) end
end)
FP:On("PLAYER_REGEN_ENABLED", function()
    if FP.db and not FP.db.welcomed then FP:Schedule("welcome", 2.5, welcomeWhenReady) end
end)

local function moveHUD()
    if InCombatLockdown and InCombatLockdown() then
        FP:Print("Move the HUD after combat.")
        return
    end
    for _, w in pairs(T._hubWindows) do if w:IsShown() then w:Hide() end end
    FP.Layout.ToggleMove()
end

-- Match words independently, including common player terms.
local routes = {
    {"Quest tracker and map pins", "questie blizzard hide objectives minimap arrow waypoint destination zones party quest sync auto-collapse tracked attunement", "hud", "secHUD"},
    {"Themes and HUD presets", "appearance skins glass classic compact minimal colors fonts style", "hud", "secPresets"},
    {"Text, alerts and Hub size", "font banner scale sound notifications layout counter", "hud", "secHUD"},
    {"Move or resize the HUD", "drag position scale unlock arrow bars edit", moveHUD},
    {"Mount button", "riding random epic dismount click", "mount", "secMount"},
    {"Potion bar", "quick items slots buttons collapse", "mount", "secPot"},
    {"Minimap, tracker and counter", "hide show icon lock hud", "mount", "secUI"},
    {"Restock and bag warnings", "ammo food drink inventory sound alerts", "restock", "secRestock"},
    {"Automatic vendor purchases", "buy auto-buy autobuy merchant supplies", "restock", "secAutoBuy"},
    {"Quest enemies and loot alerts", "marks mobs drops raid icons rexxar devilsaur routes", "marks", "secMarks"},
    {"Gathering alerts", "herbs mining ore skinning nearby", "marks", "secGather"},
    {"Protect items from selling", "guard lock buyback quest materials bags", "marks", "secKeep"},
    {"Add-ons and local data", "collector compatibility versions", "addons", "secAddons"},
    {"Fishing, fast skinning and interaction", "cast reel loot key tweaks", "tweaks"},
    {"Travel gear and item locks", "auto swap mount speed riding carrot spurs gloves", function() FP.Macros.Show("travel") end},
    {"Floating buttons", "action bar spell item macro shortcuts", function() FP.Macros.Show("buttons") end},
    {"Gear and macros", "equipment spell ranks upgrade", "macros"},
    {"Dungeon checklists", "quests sets entrance prerequisites", "dungeons"},
    {"Raid preparation", "buffs consumables readiness", "raids"},
    {"Attunements", "keys unlock chains", "attune"},
    {"Secrets", "hidden rewards steps", "secrets"},
    {"Crafting and cooldowns", "profession recipes materials goals shopping", "craft"},
    {"Raid Tier 1 crafted sets", "tier t1 recipes patterns plans crafting class set essence hyjal", function() FP.CraftUI.ShowRaid() end},
    {"Farm materials and price trends", "farm farming auction cloth leather ore herbs wool linen turtle scale", function() FP.MarketUI.ShowFarm() end},
    {"Market and auction prices", "ah shopping profit gold auctions", "market"},
    {"Everyday settings", "simple tips chat hints notifications tracker hide minimap icon swap travel protection", "simple", "simple"},
    {"Quick tour", "welcome help guide tutorial", function() UI.StartTour() end},
}

local function openRoute(r, jump)
    if type(r[3]) == "function" then r[3]()
    elseif r[4] then jump(r[3], r[4])
    else T.OpenHub(r[3]) end
end

function UI.BuildSimpleOptions(options, jump)
    local panel = CreateFrame("Frame", nil, options.body)
    panel:SetPoint("TOPLEFT", 16, -12)
    panel:SetSize(704, 446)
    -- Index the actual controls after the advanced pages have been built.
    local groups = {
        secRestock={"gRestock"}, secAutoBuy={"gAutoBuy","gAutoBuyCats"},
        secMarks={"gMarks"}, secGather={"gGather"}, secKeep={"gKeep"}, secUI={"gUI"},
    }
    local function indexControls()
        for _, r in ipairs(routes) do
            local terms = {r[1], r[2]}
            for _, key in ipairs(groups[r[4]] or {}) do
                for _, cb in ipairs(options[key] or {}) do
                    if cb.label then terms[#terms+1] = cb.label:GetText() end
                end
            end
            r.search = table.concat(terms, " "):lower()
        end
    end
    local input = T.Input(panel, 480, 28, {placeholder="Find a setting or feature, e.g. fishing, arrow, mount", maxLetters=64})
    input:SetPoint("TOPLEFT")
    button(panel, 490, 0, 80, "Clear", function() input:SetText(""); input:ClearFocus() end)
    local basics = CreateFrame("Frame", nil, panel)
    basics:SetPoint("TOPLEFT", 0, -54)
    basics:SetSize(698, 390)
    label(basics, 0, 0, 690, "Everyday settings", "GameFontNormalLarge")
    local db = FP.db
    db.travel = db.travel or {autoSwap=true, slots={}, savedNormal={}}
    local checks = {trackerChoice(basics, 2, 68)}
    local warning = label(basics, 2, 128, 684, "|cffffd240All quest lists are hidden. Turn on the EZGG tracker or uncheck Hide above.|r", "GameFontHighlightSmall")
    local function check(x, y, title, get, set)
        local cb = T.Checkbox(basics, title, get, set)
        cb:SetPoint("TOPLEFT", x, -y)
        checks[#checks+1] = cb
    end
    check(2, 36, "Show EZGG quest tracker", function() return not db.tracker.hidden end,
        function(v) db.tracker.hidden = not v; FP.Goals.Update() end)
    check(2, 100, "Show minimap icon", function() return db.minimap.shown ~= false end, UI.SetMinimapShown)
    check(354, 36, "Protect quest items from sale", function() return db.keep.on end,
        function(v) db.keep.on = v; FP.Keep.Changed() end)
    check(354, 68, "Show one-time tips in chat", function() return not db.hideTips end,
        function(v) db.hideTips = not v end)
    check(354, 100, "Swap travel gear when mounting", function() return db.travel.autoSwap ~= false end,
        function(v) db.travel.autoSwap = v end)
    label(basics, 0, 152, 690, "Make it yours", "GameFontNormalLarge")
    button(basics, 0, 184, 188, "Themes and fonts", function() jump("hud", "secPresets") end)
    button(basics, 200, 184, 164, "Move or resize", moveHUD)
    button(basics, 376, 184, 162, "Set up travel gear", function() FP.Macros.Show("travel") end)
    button(basics, 550, 184, 140, "Alerts", function() jump("marks", "secMarks") end)
    label(basics, 0, 246, 680, "Changes save immediately. Use the Advanced sections on the left for individual controls, or search above to jump to a feature.")
    local status = label(panel, 0, 48, 690, "", "GameFontNormal")
    local results, matches = {}, {}
    local function selectResult(i)
        local route = matches[i]
        if route then
            input:ClearFocus()
            input:SetText("")
            openRoute(route, jump)
        end
    end
    function panel.refresh()
        for _, cb in ipairs(checks) do cb.refresh() end
        warning:SetShown(db.tracker.hidden and db.tracker.hideBlizzTracker or false)
        local query = (input:GetText() or ""):lower()
        local searching = query:find("%S") ~= nil
        basics:SetShown(not searching)
        status:SetShown(searching)
        matches = {}
        if searching then
            if not routes[1].search then indexControls() end
            for _, r in ipairs(routes) do
                local haystack = r.search
                local match = true
                for word in query:gmatch("%S+") do
                    if not haystack:find(word, 1, true) then match = false; break end
                end
                if match then
                    local i = #matches + 1
                    matches[i] = r
                    results[i] = results[i] or button(panel, 0, 74 + (i-1)*34, 500, "", function() selectResult(i) end)
                    results[i]:SetText(r[1])
                end
            end
            status:SetText(#matches == 0 and "No matches. Try quest, gear or loot, or clear the search." or "Choose a destination")
        end
        for i, b in ipairs(results) do b:SetShown(i <= #matches) end
        panel:SetHeight(math.max(446, 80 + #matches * 34))
    end
    input:HookScript("OnTextChanged", function()
        options.scroll:SetVerticalScroll(0)
        panel.refresh()
        options.body:SetHeight(panel:GetHeight() + 16)
    end)
    input:SetScript("OnEnterPressed", function() selectResult(1) end)
    input:SetScript("OnEscapePressed", function() input:SetText(""); input:ClearFocus() end)
    panel:HookScript("OnHide", function()
        input:ClearFocus()
        if (input:GetText() or "") ~= "" then input:SetText("") end
    end)
    return panel
end

local lessons = {
    {"Follow a quest", "Hover a quest in the tracker to see its controls. If a location is available, click to point the arrow there. Right-click for more actions.", "Tracker settings", function() UI.ShowOptions("hud") end},
    {"Get ready for a dungeon", "Choose a dungeon to see its quests and prerequisites. Check Attunements for longer unlock chains and Raids for a preparation checklist.", "Dungeons", "dungeons"},
    {"Plan a craft", "Choose a recipe and set a goal. The tracker shows missing materials. Open Market to check auction prices before you buy.", "Crafting", "craft"},
    {"Keep actions close", "Add a floating button, then drag a spell, macro or bag item onto it. Drag to move it, Ctrl-scroll to resize it and right-click to change it.", "Floating buttons", function() FP.Macros.Show("buttons") end},
    {"Make gathering easier", "Open Tweaks to set up fishing, fast skinning and the interact key. Search Simple settings for gathering alerts, loot or item protection.", "Tweaks", "tweaks"},
}
local home, step
local function lesson(n)
    step = n
    local l = lessons[n or 1]
    home.heading:SetText(n and ("Quick tour   "..n.." / "..#lessons.."     "..l[1]) or "Explore EZGG")
    home.detail:SetText(n and l[2] or "Try the quick tour to learn quest navigation, dungeon prep, crafting, floating buttons and gathering. You can leave at any time.")
    home.prev:SetShown(n ~= nil and n > 1)
    home.skip:SetShown(n ~= nil)
    home.try:SetShown(n ~= nil)
    home.try:SetText(l[3])
    for _, b in ipairs(home.shortcuts) do b:SetShown(not n) end
    home.nextBtn:SetText(not n and "Quick tour" or n == #lessons and "Finish" or "Next")
end

local function buildHome()
    local w = T.Window("EZGGHome", T.HUB_W, T.HUB_H, "Home")
    home = w
    T.AttachHub(w, "home")
    w.player = label(w, 26, 60, 540, "", "GameFontNormalLarge")
    button(w, 582, 54, 145, "Move HUD", moveHUD)
    button(w, 737, 54, 164, "Find a setting", function() UI.ShowOptions("simple") end, true)
    local function row(y, name, action)
        local bg = w:CreateTexture(nil, "BACKGROUND", nil, 6)
        bg:SetPoint("TOPLEFT", 24, -y)
        bg:SetSize(878, 64)
        bg:SetColorTexture(0.04, 0.07, 0.10, 0.78)
        button(w, 38, y+18, 174, name, action)
        return label(w, 234, y+20, 644, "")
    end
    w.quests = row(103, "Tracker settings", function() UI.ShowOptions("simple") end)
    w.dungeon = row(174, "Dungeon quests", function() FP.Dungeons.Show(w.dungeonKey) end)
    w.craft = row(245, "Crafting goals", function()
        if #FP.Goals.List() > 0 then FP.CraftUI.ShowGoals() else T.OpenHub("craft") end
    end)
    w.cooldowns = row(316, "Professions", function()
        if w.profID then
            FP.db.craftView = "plan"
            FP.CraftUI.ShowTab(w.profID)
        else
            T.OpenHub("craft")
        end
    end)
    w.heading = label(w, 28, 410, 850, "", "GameFontNormalLarge")
    w.detail = label(w, 28, 442, 852, "")
    w.shortcuts = {
        button(w, 28, 515, 164, "Fishing and loot", function() T.OpenHub("tweaks") end),
        button(w, 204, 515, 164, "Floating buttons", function() FP.Macros.Show("buttons") end),
        button(w, 380, 515, 164, "Travel gear", function() FP.Macros.Show("travel") end),
        button(w, 556, 515, 164, "Auction prices", function() T.OpenHub("market") end),
    }
    w.skip = button(w, 28, 515, 114, "End tour", function() lesson(nil) end)
    w.try = button(w, 164, 515, 194, "", function()
        local action = lessons[step][4]
        if type(action) == "function" then action() else T.OpenHub(action) end
    end)
    w.prev = button(w, 630, 515, 116, "Back", function() lesson(step-1) end)
    w.nextBtn = button(w, 758, 515, 140, "", function()
        if step == #lessons then lesson(nil) else lesson((step or 0)+1) end
    end, true)
    lesson(nil)
end

local function refreshHome()
    local level = UnitLevel("player")
    home.player:SetText(UnitName("player").."   |cffb5c5d5Level "..level.."|r")
    local g, c, d = FP.Goals, FP.Crafting, FP.Dungeons
    local count, cap = g.QuestLogCount()
    local hint = FP.db.tracker.hidden and "Your tracker is hidden. Open settings to show it."
        or count == 0 and "Accept a quest to get started."
        or "Hover a quest for controls. Right-click for more actions."
    home.quests:SetText(count.." / "..cap.." quests    "..hint)
    home.dungeonKey = d.DefaultDungeonKey()
    home.dungeon:SetText("Browse dungeon quests and prerequisites.")
    for _, dg in ipairs(d.LIST) do
        if dg.key == home.dungeonKey then
            local low = tonumber(tostring(dg.levels):match("%d+"))
            home.dungeon:SetText((low and level < low and "Coming up   " or "Suggested   ")..dg.name.."  ("..dg.levels..")")
            break
        end
    end
    local goals = #g.List()
    local total, missing = g.Summary(g.Shopping())
    home.craft:SetText(goals == 0 and "Choose a recipe to track the materials you need."
        or goals.." tracked   ·   "..(total-missing).." / "..total.." material types covered")
    local cooldowns = c.ProfessionCooldowns()
    home.profID = cooldowns[1] and cooldowns[1].cd and cooldowns[1].cd.profID
    local ready = 0
    for _, st in ipairs(cooldowns) do if st.readyInBags then ready = ready+1 end end
    home.cooldowns:SetText(#cooldowns == 0 and "No cooldowns found. Open your professions to update known recipes."
        or ready.." / "..#cooldowns.." cooldown crafts ready with materials in your bags")
end

function UI.ShowHome()
    if not home then buildHome() end
    refreshHome()
    home:Show()
end

function UI.StartTour()
    T.OpenHub("home")
    lesson(1)
end

local tips = {
    QUEST_ACCEPTED = "Hover a quest in the tracker to see its controls. Right-click for more options.",
    TRADE_SKILL_SHOW = "Open Crafting in /ezgg to track missing materials for a recipe.",
    AUCTION_HOUSE_SHOW = "Open Market in /ezgg to review prices and plan purchases.",
    PLAYER_MOUNT_DISPLAY_CHANGED = "Open Home in /ezgg and choose Travel gear to set up mount-speed equipment.",
    PLAYER_LEVEL_UP = "Check Home in /ezgg for a dungeon suggestion and its quest checklist.",
}
local function changed(event)
    if home and home:IsShown() then
        FP:Schedule("homeUpdate", 1, function() if home:IsShown() then refreshHome() end end)
    end
    local db = FP.db
    if not tips[event] or not db or not db.welcomed or db.hideTips then return end
    if InCombatLockdown and InCombatLockdown() then return end
    if event == "PLAYER_MOUNT_DISPLAY_CHANGED" and (not IsMounted or not IsMounted()) then return end
    if event == "PLAYER_LEVEL_UP" and UnitLevel("player") < 13 then return end
    if event == "QUEST_ACCEPTED" and db.tracker.hidden then return end
    db.seenTips = db.seenTips or {}
    if db.seenTips[event] then return end
    db.seenTips[event] = true
    FP:Print(tips[event].." |cffb5c5d5(Tips: Settings > Simple & Search)|r")
end
for _, event in ipairs({"QUEST_ACCEPTED", "TRADE_SKILL_SHOW", "AUCTION_HOUSE_SHOW", "PLAYER_LEVEL_UP",
    "PLAYER_MOUNT_DISPLAY_CHANGED", "QUEST_REMOVED", "BAG_UPDATE_DELAYED", "TRADE_SKILL_LIST_UPDATE"}) do
    FP:On(event, changed)
end
