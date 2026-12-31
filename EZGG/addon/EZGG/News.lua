-- EZGG: "What's new" after an update. One short card per version with the changes
-- that alter how something works, written to be understood at a glance. Shown once
-- per account after updating (never on a fresh install); /ezgg news shows it again.
local _, FP = ...
local N = {}
FP.News = N

-- Newest first. Only what a player would trip over: one headline and one plain line
-- each, three or four per version. The full list stays in CHANGELOG.md.
N.ENTRIES = {
    {
        version = "0.3.54",
        items = {
            { "Find crafted Tier 1 recipes",
              "Open Crafting > Raid Tier 1 on a leatherworker, blacksmith or tailor. Pieces are grouped by class and spec, with your class first." },
            { "See which armor slots you can learn",
              "Patterns are marked Can learn or Locked, with the quest that opens the next slot. Click the vendor line for a map arrow." },
            { "More mounts count as epic",
              "The random mount button now includes Cerulean Prideclaw and seven other 100% mounts it was leaving out." },
        },
    },
    {
        version = "0.3.53",
        items = {
            { "Plan your Tier 1 run",
              "Raid Tier 1 shows your active armor quests, dungeon objectives and turn-ins. Expand Dire Maul or Blackrock Spire to see quests by wing." },
            { "Check quest rewards",
              "Open quest details from the tracker to see currency rewards, including Honor Points and Rank Points for Field of Honor." },
            { "Spot reputation items",
              "Look for a green bag marker and a Rep turn-in tooltip on items like Deadwood Tribal Beads." },
            { "Compare auction and disenchant prices",
              "Look for the EZGG Market section on gear. Hold Shift to see how the estimate was calculated and what each material is worth." },
        },
    },
    {
        version = "0.3.52",
        items = {
            { "Find materials worth farming",
              "Open Market > Farm to filter rises and drops. Try /ezgg farm wool or click Mats in Crafting to compare ingredient prices." },
            { "Compare disenchanting with selling",
              "Hold Shift over gear for material chances and estimated proceeds after the AH cut. Type /ezgg de to check item exceptions." },
            { "Track weekly PvP quests",
              "Field of Honor groups your active weeks near the top of the tracker. Right-click its header for a waypoint to Wizzik." },
            { "Share quests from the tracker",
              "Right-click an active quest, including In Demand, to offer it to your party. Hover over a disabled Share option to see why." },
        },
    },
    {
        version = "0.3.51",
        items = {
            { "Explore the new Home tab",
              "Type /ezgg home for shortcuts and crafting progress, or /ezgg tour for a quick walkthrough." },
            { "Find a feature by name",
              "Open Settings and pick Simple & Search. Try fishing, mount or arrow. You can turn off one-time tips here too." },
            { "Older crafting estimates stay visible",
              "Profit flags old prices instead of hiding recipes. Hover for price ages. If Market reports an incomplete scan, press Scan AH again." },
        },
    },
    {
        version = "0.3.50",
        items = {
            { "Prices for each ruleset and faction",
              "PvE, PvP, Horde and Alliance no longer share auction prices. If you've scanned on more than one ruleset, scan again on each." },
            { "Log in once on each character",
              "The gold view now adds up characters of the same ruleset and faction. Logging in sorts each one into its group." },
            { "Your characters share a shopping list",
              "It shows what another character already bought, so you don't buy it twice. Each ruleset and faction has its own list." },
        },
    },
    {
        version = "0.3.48",
        items = {
            { "Mount-speed gear swaps by itself",
              "Keep your Carrot on a Stick, spurs or riding gloves in your bags. EZGG puts them on when you mount and swaps back after. Change it with /ezgg gear." },
            { "See where new recipes come from",
              "Hundreds of Forever recipes now show their vendor, quest or monster. Keep Questie on to see them all." },
            { "Farm a recipe or buy it",
              "In Crafting profits, recipes on the AH also show what drops or sells them. Hover for zones, Ctrl-click for an arrow." },
        },
    },
    {
        version = "0.3.47",
        items = {
            { "See what any recipe or enchant costs",
              "Open Crafting and pick Recipe Costs, or type /ezgg cost crusader. It works for professions you don't have, using your AH scans." },
            { "Buy the materials for an enchant",
              "Press + on a recipe to put its materials on your shopping list. Remove it from the Queue tab when someone else has made it for you." },
            { "Compare your stats before and after a gear swap",
              "Run /ezgg gear sample, swap one item, then run it again to see what changed." },
        },
    },
    {
        version = "0.3.46",
        items = {
            { "Find better buys and sells",
              "In Market, pick Buy or Sell. Open Filters and choose Steady prices to hide spikes and items with little price history." },
            { "Inspect gear without leaving Market",
              "Hover over an item in the results or shopping list to see its stats, requirements and effects." },
            { "See what unlocks a dungeon quest",
              "The tracker now shows locked quests and the next step when known. Inside pickups count as available once unlocked." },
            { "Hunters can plan gear swaps",
              "Open your bank once, then run /ezgg gear plan to compare gear for 8% ranged hit with your current talents." },
        },
    },
    {
        version = "0.3.45",
        items = {
            { "Drag moves a button, Shift-drag moves the group",
              "Shift-drag a button docked on the potion bar to move the bar with everything on it." },
            { "Pick which click uses a button",
              "Left-click still uses the mount, fishing, Argent Dawn and floating buttons. Prefer right-click? Pick \"Click mode\" in a button's menu." },
            { "Questie's quest list is hidden",
              "EZGG's tracker replaces it, so the two don't overlap. Questie's map pins stay. Turn it back on in the tracker's menu." },
        },
    },
}

local function parts(v)
    local a, b, c = tostring(v or ""):match("^(%d+)%.?(%d*)%.?(%d*)")
    return tonumber(a) or 0, tonumber(b) or 0, tonumber(c) or 0
end

-- True when version a is newer than version b.
function N.Newer(a, b)
    local a1, a2, a3 = parts(a)
    local b1, b2, b3 = parts(b)
    if a1 ~= b1 then return a1 > b1 end
    if a2 ~= b2 then return a2 > b2 end
    return a3 > b3
end

-- Entries newer than `seen`, up to the running version.
function N.Pending(seen, current)
    local out = {}
    for _, e in ipairs(N.ENTRIES) do
        if N.Newer(e.version, seen) and not N.Newer(e.version, current) then out[#out + 1] = e end
    end
    return out
end

local function account()
    if type(EZGGAccountDB) ~= "table" then EZGGAccountDB = {} end
    return EZGGAccountDB
end

-- Read before anything else saves data, so a fresh install can be told apart from an update.
local upgradedFrom, hadData
FP:On("ADDON_LOADED", function(_, name)
    if name ~= "EZGG" then return end
    upgradedFrom = FP.db and FP.db.lastVersion
    hadData = (type(EZGGMarketDB) == "table" and next(EZGGMarketDB) ~= nil)
        or (type(EZGGLedgerDB) == "table" and next(EZGGLedgerDB) ~= nil)
end)

-- Which version's news has this account already seen? nil means nothing to show.
function N.StartingPoint(seen, prevChar, existing, current)
    if seen then return seen end
    if prevChar then return prevChar end
    if existing then return "0.0.0" end -- older EZGG on another character: show the latest card
    return nil                          -- fresh install
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local win

local function build(list)
    local T = FP.Theme
    if not win then
        win = T.Window("EZGGNewsWindow", 460, 300, "What's new in EZGG")
        win.body = CreateFrame("Frame", nil, win)
        win.body:SetPoint("TOPLEFT", 20, -50)
        win.body:SetPoint("TOPRIGHT", -20, -50)
        win.ok = T.Button(win, 120, 26, "Got it", { primary = true })
        win.ok:SetPoint("BOTTOMRIGHT", -16, 14)
        win.ok:SetScript("OnClick", function() win:Hide() end)
        win.foot = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        win.foot:SetPoint("BOTTOMLEFT", 20, 20)
        win.foot:SetText("/ezgg news shows this again")
        win.lines = {}
    end
    for _, fs in ipairs(win.lines) do fs:Hide() end
    local used, y = 0, 0
    local function line(font, text, color, gap)
        used = used + 1
        local fs = win.lines[used]
        if not fs then
            fs = win.body:CreateFontString(nil, "OVERLAY", font)
            fs:SetJustifyH("LEFT")
            fs:SetWordWrap(true)
            win.lines[used] = fs
        end
        fs:SetFontObject(font)
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", 0, -y)
        fs:SetWidth(420)
        fs:SetText(text)
        fs:SetTextColor(color[1], color[2], color[3])
        fs:Show()
        y = y + (fs:GetStringHeight() or 12) + (gap or 4)
    end
    for i, entry in ipairs(list) do
        if i > 2 then break end -- someone who skipped many updates sees the two newest
        line("GameFontDisableSmall", "Version " .. entry.version, { 0.62, 0.66, 0.72 }, 6)
        for _, item in ipairs(entry.items) do
            line("GameFontNormal", "•  " .. item[1], { 0.20, 0.95, 0.62 }, 2)
            line("GameFontHighlightSmall", item[2], { 0.88, 0.90, 0.94 }, 10)
        end
        y = y + 4
    end
    win.body:SetHeight(math.max(y, 1))
    win:SetHeight(50 + y + 50)
    win:Show()
end

-- Shows the cards for what changed since `seen` (or the newest card when asked for).
function N.Show(force)
    local current = FP.VERSION
    local list
    if force then
        list = { N.ENTRIES[1] }
    else
        local db = account()
        local from = N.StartingPoint(db.newsSeen, upgradedFrom, hadData, current)
        if current then db.newsSeen = current end
        if not from then return end
        list = N.Pending(from, current)
        if #list == 0 then return end
    end
    if InCombatLockdown and InCombatLockdown() then
        N.waiting = list
        return
    end
    build(list)
end

FP:On("PLAYER_LOGIN", function()
    if C_Timer and C_Timer.After then C_Timer.After(4, function() N.Show() end) else N.Show() end
end)
FP:On("PLAYER_REGEN_ENABLED", function()
    if N.waiting then
        local list = N.waiting
        N.waiting = nil
        build(list)
    end
end)
