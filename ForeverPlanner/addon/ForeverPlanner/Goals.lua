-- Forever Planner: craft goals, their shopping list and the on-screen tracker
-- A goal is "craft recipe X, N times". The shopping list adds up every
-- reagent, makes in-between items you can craft yourself (Cured Heavy Hide),
-- and subtracts what's in your bags and bank.
local _, FP = ...
local G = {}
FP.Goals = G

local C = FP.Crafting
local CALLER = "ForeverPlanner"
local COOKING = 185
local MAX_DEPTH = 4

local function goals()
    FP.db.goals = FP.db.goals or {}
    return FP.db.goals
end
G.List = goals

local function itemName(id)
    local name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or GetItemInfo(id)
    if not name and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    return name
end
G.ItemName = function(id) return itemName(id) or ("item " .. id) end

---------------------------------------------------------------------------
-- Recipes
---------------------------------------------------------------------------
-- Find a recipe in any profession LibProfessionDB knows.
function G.Recipe(profID, recipeID)
    local lib = C.Lib()
    local recipes = lib and lib:GetRecipes(profID)
    return recipes and recipes[recipeID]
end

-- Items the shopping list never plans to make, even when you know the recipe:
-- the leather upgrades (4 Light -> 1 Medium ... 6 Thick -> 1 Rugged, and Light
-- Leather from scraps). Chaining those turns "30 Thick Leather" into thousands
-- of scraps. You skin or buy these; a goal for one still works.
local NOT_PLANNED = {
    [2318] = true,   -- Light Leather (from Ruined Leather Scraps)
    [2319] = true,   -- Medium Leather
    [4234] = true,   -- Heavy Leather
    [4304] = true,   -- Thick Leather
    [8170] = true,   -- Rugged Leather
}

-- Learned recipes (any of your professions) that make an item.
-- makers[itemID] = { prof, recipe, reagents, name }
-- The second result holds the NOT_PLANNED recipes you know, so the planner can
-- still say when converting is worth it.
local function makers()
    local out, conv = {}, {}
    local lib = C.Lib()
    if not lib then return out, conv end
    for _, p in ipairs(C.Professions()) do
        for id, r in pairs(lib:GetRecipes(p.id) or {}) do
            local item = r.craftedItemId
            if item and r.reagents and not out[item] and not conv[item] and C.IsLearned(p.id, id) then
                local m = { prof = p.id, recipe = id, reagents = r.reagents, name = r.name, yield = r.yield or 1 }
                if NOT_PLANNED[item] then conv[item] = m else out[item] = m end
            end
        end
    end
    return out, conv
end

-- For a leather you're short of: can you make it from the leather below it,
-- and is that cheaper than buying it (Auctionator prices)?
-- Returns { from, ratio, prof, recipe, have, canMake, cheaper, buy, convert } or nil.
local function conversion(id, conv, pool)
    local m = conv[id]
    if not m then return nil end
    local from, ratio = next(m.reagents)
    if not from or next(m.reagents, from) then return nil end   -- single-material recipes only
    local have = math.max(0, pool[from] or 0)   -- bags + bank not used by other goals
    local c = { from = from, ratio = ratio, prof = m.prof, recipe = m.recipe, have = have,
                canMake = math.floor(have / ratio) * (m.yield or 1) }
    local buy, part = G.AHPrice(id), G.AHPrice(from)
    if buy and part then
        c.buy, c.convert = buy, part * ratio / (m.yield or 1)
        c.cheaper = c.convert < buy
    end
    if c.canMake == 0 and not c.cheaper then return nil end
    return c
end

---------------------------------------------------------------------------
-- Goals
---------------------------------------------------------------------------
function G.Find(recipeID)
    for i, g in ipairs(goals()) do
        if g.recipe == recipeID then return g, i end
    end
end

function G.Set(profID, recipeID, qty)
    local g, i = G.Find(recipeID)
    if not qty or qty <= 0 then
        if i then table.remove(goals(), i) end
    elseif g then
        g.qty = qty
    else
        local r = G.Recipe(profID, recipeID)
        if not r then return end
        table.insert(goals(), { prof = profID, recipe = recipeID, qty = qty, name = r.name, item = r.craftedItemId,
                                seen = G.BagCount and G.BagCount(r.craftedItemId) or nil })
    end
    G.Changed()
end

function G.Remove(recipeID) G.Set(nil, recipeID, 0) end

function G.Clear()
    FP.db.goals = {}
    G.Changed()
end

-- Ask for a quantity, then set the goal.
StaticPopupDialogs["FOREVERPLANNER_GOAL_QTY"] = {
    text = "How many %s do you want to make?\n|cff9d9d9dBonus results (Master Chef) count toward it.|r",
    button1 = OKAY or "OK",
    button2 = CANCEL or "Cancel",
    hasEditBox = true,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
    OnShow = function(self, data)
        local box = self.editBox or self.EditBox
        if box then
            box:SetNumeric(true)
            box:SetText(tostring(data.qty or 1))
            box:HighlightText()
            box:SetFocus()
        end
    end,
    OnAccept = function(self, data)
        local box = self.editBox or self.EditBox
        local n = box and tonumber(box:GetText())
        if n then G.Set(data.prof, data.recipe, n) end
    end,
    EditBoxOnEnterPressed = function(self)
        local parent = self:GetParent()
        local data = parent.data
        local n = tonumber(self:GetText())
        if n and data then G.Set(data.prof, data.recipe, n) end
        parent:Hide()
    end,
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
}

function G.Prompt(profID, recipeID, name)
    local g = G.Find(recipeID)
    StaticPopup_Show("FOREVERPLANNER_GOAL_QTY", name or "", nil,
        { prof = profID, recipe = recipeID, qty = g and g.qty or 1 })
end

-- Crafting counts a goal down by the items you actually got, so bonus results
-- (Master Chef's extra cooking result, recipes that make several) count too.
-- Recipes that make no item (enchants) count one per cast.
local function bagCount(itemID)
    if not itemID then return 0 end
    local n = 0
    for _, bag in ipairs(FP.Items.BagIDs()) do
        local slots = (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerNumSlots(bag)) or 0
        for slot = 1, slots do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID == itemID then n = n + (info.stackCount or 1) end
        end
    end
    return n
end

G.BagCount = bagCount

local function finish(g)
    if g.qty > 0 then return end
    local _, i = G.Find(g.recipe)
    if i then table.remove(goals(), i) end
    FP:Print(string.format("Goal done: %s.", g.name or "craft"))
end

-- Settle crafts waiting for their items to land in the bags.
local function settle(force)
    local changed = false
    for _, g in ipairs({ unpack(goals()) }) do
        if g.pending and g.pending > 0 then
            local now = bagCount(g.item)
            local got = now - (g.seen or now)
            if got > 0 then
                g.qty = g.qty - got
                -- Cooking procs (Master Chef). Other professions just count quietly,
                -- since some recipes always make more than one.
                if got > g.pending and g.prof == COOKING then
                    FP:Print(string.format("Bonus! %d extra %s. Goal now %d to go.", got - g.pending, g.name or "", math.max(g.qty, 0)))
                end
                g.pending, g.seen, changed = 0, now, true
            elseif force then
                g.qty = g.qty - g.pending   -- item went somewhere we can't see: count the casts
                g.pending, g.seen, changed = 0, now, true
            end
            finish(g)
        end
    end
    if changed then G.Changed() end
end

FP:On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
    if unit ~= "player" then return end
    local g = G.Find(spellID)
    if not g then return end
    if not g.item then
        g.qty = g.qty - 1
        finish(g)
        G.Changed()
        return
    end
    if not g.pending or g.pending == 0 then g.seen = g.seen or bagCount(g.item) end
    g.pending = (g.pending or 0) + 1
    FP:Schedule("goalsettle", 3, function() settle(true) end)
end, "player")

-- Keep the "before" count current while you aren't crafting (eating food,
-- banking), and settle crafts as their items arrive.
FP:On("BAG_UPDATE_DELAYED", function()
    if not FP.db then return end
    local waiting = false
    for _, g in ipairs(goals()) do
        if g.pending and g.pending > 0 then waiting = true
        elseif g.item then g.seen = bagCount(g.item) end
    end
    if waiting then settle(false) end
end)

---------------------------------------------------------------------------
-- Shopping list
---------------------------------------------------------------------------
-- Returns lines in first-needed order:
-- { id, need, have, short, craft, source, bags, bank }
--   need  = how many the goals use in total
--   have  = how many of those your bags + bank cover
--   craft = how many you'll make yourself (its reagents are listed too)
--   short = how many you still have to get
function G.Shopping()
    local bags, bank = C.Inventory()
    local pool, lines, byID = {}, {}, {}
    for id, n in pairs(bags) do pool[id] = n end
    for id, n in pairs(bank) do pool[id] = (pool[id] or 0) + n end
    local mk, conv = makers()
    local craftedBy = {}
    for id, m in pairs(mk) do craftedBy[id] = m.recipe end

    local function line(id)
        local l = byID[id]
        if not l then
            l = { id = id, need = 0, have = 0, short = 0, craft = 0, bags = bags[id] or 0, bank = bank[id] or 0 }
            byID[id] = l
            lines[#lines + 1] = l
        end
        return l
    end

    local function want(id, n, depth)
        local l = line(id)
        l.need = l.need + n
        local use = math.min(pool[id] or 0, n)
        pool[id] = (pool[id] or 0) - use
        l.have = l.have + use
        n = n - use
        if n <= 0 then return end
        local m = mk[id]
        if m and depth < MAX_DEPTH then
            -- n items from recipes that make several per craft (Cured Rugged Hide makes 2)
            local crafts = math.ceil(n / m.yield)
            l.craft = l.craft + n
            l.maker = m
            for rid, q in pairs(m.reagents) do want(rid, q * crafts, depth + 1) end
            local spare = crafts * m.yield - n
            if spare > 0 then pool[id] = (pool[id] or 0) + spare end
        else
            l.short = l.short + n
        end
    end

    -- A goal counts items, so recipes that make several need fewer crafts.
    for _, g in ipairs(goals()) do
        local r = G.Recipe(g.prof, g.recipe)
        local crafts = math.ceil(g.qty / ((r and r.yield) or 1))
        for rid, q in pairs(r and r.reagents or {}) do want(rid, q * crafts, 0) end
    end
    for _, l in ipairs(lines) do
        l.source = l.craft > 0 and "craft" or C.ReagentSource(l.id, craftedBy)
        -- Of what you have, how much is in the bank (crafting only uses bags).
        l.fromBank = math.max(0, l.have - l.bags)
        if l.short > 0 then l.convert = conversion(l.id, conv, pool) end
    end
    return lines
end

---------------------------------------------------------------------------
-- Craft buttons
-- The game only crafts while that profession's window is open, and each
-- craft must come from a click. So a click opens the profession at the recipe
-- if it isn't open yet; the next click crafts (as many as the goal needs and
-- your bags allow, in one go).
---------------------------------------------------------------------------
local function openProfession()
    local T = C_TradeSkillUI
    if not (T and T.GetBaseProfessionInfo) then return nil end
    if T.IsTradeSkillLinked and T.IsTradeSkillLinked() then return nil end
    if T.IsTradeSkillGuild and T.IsTradeSkillGuild() then return nil end
    local ok, base = pcall(T.GetBaseProfessionInfo)
    return ok and base and base.professionID or nil
end

-- How many crafts: { can = from bags now, want = still needed, bank = more in the bank }
function G.CraftCount(profID, recipeID, wantCrafts)
    local r = G.Recipe(profID, recipeID)
    if not (r and C.Craftable(r) and r.reagents and next(r.reagents)) then return 0, wantCrafts or 0, false end
    local bags, bank = C.Inventory()
    local total, fromBags = C.MaxCrafts(r.reagents, bags, bank)
    return math.min(wantCrafts, fromBags), wantCrafts, total > fromBags
end

-- Crafts still needed for a goal.
function G.GoalCrafts(g)
    local r = G.Recipe(g.prof, g.recipe)
    return math.max(0, math.ceil(g.qty / ((r and r.yield) or 1)))
end

function G.CraftNow(profID, recipeID, wantCrafts, name)
    name = name or "it"
    if InCombatLockdown() then FP:Print("You can't craft in combat."); return end
    if not C.IsLearned(profID, recipeID) then FP:Print("You haven't learned " .. name .. " yet."); return end
    local can, _, inBank = G.CraftCount(profID, recipeID, wantCrafts)
    if can <= 0 then
        FP:Print(string.format("Not enough materials in your bags for %s.%s", name,
            inBank and " Some are in your bank: take them out first." or ""))
        return
    end
    local T = C_TradeSkillUI
    if openProfession() ~= profID then
        local opened = false
        if T and T.OpenRecipe then opened = pcall(T.OpenRecipe, recipeID) end
        if not opened and T and T.OpenTradeSkill then opened = pcall(T.OpenTradeSkill, profID) end
        if opened then
            FP:Print(string.format("Opened the profession. Click Craft again to make %s.", name))
        else
            FP:Print("Couldn't open the profession. Open it yourself, then click Craft.")
        end
        return
    end
    if not (T and T.CraftRecipe) then
        FP:Print("This version of the game has no crafting call for add-ons. Craft from the profession window.")
        return
    end
    local ok, err = pcall(T.CraftRecipe, recipeID, can)
    if not ok then FP:Print("Couldn't craft: " .. tostring(err)) end
end

-- Totals for the tracker headline.
function G.Summary(lines)
    local total, short = 0, 0
    for _, l in ipairs(lines) do
        if l.craft == 0 then
            total = total + 1
            if l.short > 0 then short = short + 1 end
        end
    end
    return total, short
end

-- Auction house price per item from Auctionator, or nil.
function G.AHPrice(id)
    local A = Auctionator and Auctionator.API and Auctionator.API.v1
    if not (A and A.GetAuctionPriceByItemID) then return nil end
    local ok, price = pcall(A.GetAuctionPriceByItemID, CALLER, id)
    return ok and price or nil
end

---------------------------------------------------------------------------
-- Auction house: hand the list to Auctionator
---------------------------------------------------------------------------
function G.HasAuctionator()
    local A = Auctionator and Auctionator.API and Auctionator.API.v1
    return A and A.CreateShoppingList and A.ConvertToSearchString and true or false
end

local function ahOpen()
    return (AuctionHouseFrame and AuctionHouseFrame:IsShown()) or (AuctionFrame and AuctionFrame:IsShown())
end

-- Writes an Auctionator shopping list "Forever Planner" with everything you're
-- still short on (vendor items left out), and searches it if the AH is open.
function G.SearchAH()
    local list = {}
    for _, l in ipairs(G.Shopping()) do
        if l.short > 0 and l.source ~= "vendor" then
            local name = itemName(l.id)
            if name then list[#list + 1] = { name = name, qty = l.short } end
        end
    end
    if #list == 0 then
        FP:Print("Nothing to buy at the auction house for your goals.")
        return
    end
    if not G.HasAuctionator() then
        local names = {}
        for _, it in ipairs(list) do names[#names + 1] = it.qty .. " " .. it.name end
        FP:Print("Auctionator isn't installed, so here's the list to search by hand: " .. table.concat(names, ", ") .. ".")
        return
    end
    local A = Auctionator.API.v1
    local strings, names = {}, {}
    for _, it in ipairs(list) do
        local ok, s = pcall(A.ConvertToSearchString, CALLER, { searchString = it.name, isExact = true, quantity = it.qty })
        strings[#strings + 1] = ok and s or it.name
        names[#names + 1] = it.name
    end
    local ok, err = pcall(A.CreateShoppingList, CALLER, "Forever Planner", strings)
    if not ok then FP:Print("Auctionator refused the list: " .. tostring(err)); return end
    if ahOpen() and A.MultiSearchExact then
        pcall(A.MultiSearchExact, CALLER, names)
        FP:Print(string.format("Searching the auction house for %d goal materials.", #names))
    else
        FP:Print(string.format("Saved %d items to Auctionator's \"Forever Planner\" shopping list. Open it at the auction house.", #names))
    end
end

-- A button on the auction house window.
local ahButton
local function showAHButton()
    local parent = AuctionHouseFrame or AuctionFrame
    if not parent or #goals() == 0 then
        if ahButton then ahButton:Hide() end
        return
    end
    if not ahButton then
        local T = FP.Theme
        ahButton = T and T.Button(parent, 178, 22, "Forever Planner: goal mats", { small = true, primary = true })
            or CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        if not T then
            ahButton:SetSize(170, 22)
            ahButton:SetText("Forever Planner: goal mats")
        end
        ahButton:SetScript("OnClick", G.SearchAH)
        ahButton:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("Search for your goal materials")
            GameTooltip:AddLine("Searches everything your craft goals still need, except vendor items.", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        ahButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    ahButton:SetParent(parent)
    ahButton:ClearAllPoints()
    ahButton:SetPoint("BOTTOMRIGHT", parent, "TOPRIGHT", -4, 2)
    ahButton:Show()
end
FP:On("AUCTION_HOUSE_SHOW", function() C_Timer.After(0.5, showAHButton) end)

---------------------------------------------------------------------------
-- Tracker: "Guardian Gloves 0/2 · Heavy Leather 12/40"
---------------------------------------------------------------------------
local tracker
local enough = {}      -- itemID -> true once its need was met (for "enough" alerts)
local allReady = false

local function placeTracker()
    tracker:ClearAllPoints()
    local p = FP.db.tracker and FP.db.tracker.point
    if p then
        tracker:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    else
        tracker:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -220, -220)
    end
end

local function buildTracker()
    local T = FP.Theme
    tracker = CreateFrame("Frame", "ForeverPlannerGoalTracker", UIParent)
    tracker:SetSize(220, 40)
    tracker:SetFrameStrata("MEDIUM")
    tracker:SetClampedToScreen(true)
    tracker:SetMovable(true)
    tracker:EnableMouse(true)
    tracker:RegisterForDrag("LeftButton")
    if T then
        T.Backdrop(tracker, T.C.HUD_BG, T.C.BORDER_MED, T.C.ACCENT)
    else
        local bg = tracker:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0, 0, 0, 0.55)
    end
    tracker.rows = {}
    tracker:SetScript("OnDragStart", function(self)
        if not (FP.db.counter and FP.db.counter.locked) then self:StartMoving() end
    end)
    tracker:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        FP.db.tracker = FP.db.tracker or {}
        FP.db.tracker.point = { p, rp, x, y }
    end)
    FP.UI.MenuOnClick(tracker)
    tracker:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Forever Planner: craft goals")
        GameTooltip:AddLine("Counts bags + bank. Crafting a goal counts it down.", 1, 1, 1, true)
        GameTooltip:AddLine("Craft buttons appear when your bags hold enough to craft.", 1, 1, 1, true)
        GameTooltip:AddLine("Click: menu (planner, goals, options).  Drag: move.", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    tracker:SetScript("OnLeave", function() GameTooltip:Hide() end)
    placeTracker()
end

-- One text line per row, with a Craft button on rows you can craft right now.
local function trackerRow(i)
    local r = tracker.rows[i]
    if r then return r end
    local T = FP.Theme
    r = {}
    r.text = tracker:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.text:SetJustifyH("LEFT")
    if T then
        r.btn = T.Button(tracker, 58, 16, "", { small = true, primary = true })
    else
        r.btn = CreateFrame("Button", nil, tracker, "UIPanelButtonTemplate")
        r.btn:SetSize(58, 16)
        r.btn:SetNormalFontObject("GameFontNormalSmall")
        r.btn:SetHighlightFontObject("GameFontHighlightSmall")
    end
    r.btn:SetScript("OnClick", function(self) if self.fn then self.fn() end end)
    r.btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(self.tip or "", 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    r.btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    if T then
        r.x = T.Button(tracker, 16, 16, "x", { small = true })
    else
        r.x = CreateFrame("Button", nil, tracker, "UIPanelButtonTemplate")
        r.x:SetSize(16, 16)
        r.x:SetNormalFontObject("GameFontNormalSmall")
        r.x:SetHighlightFontObject("GameFontHighlightSmall")
        r.x:SetText("x")
    end
    r.x:SetScript("OnClick", function(self) if self.fn then self.fn() end end)
    r.x:SetScript("OnEnter", r.btn:GetScript("OnEnter"))
    r.x:SetScript("OnLeave", function() GameTooltip:Hide() end)
    tracker.rows[i] = r
    return r
end

-- A Craft button for the tracker, only when your bags allow at least one craft.
local function trackerCraft(profID, recipeID, crafts, name)
    if crafts <= 0 or not C.IsLearned(profID, recipeID) then return nil end
    local can = G.CraftCount(profID, recipeID, crafts)
    if can <= 0 then return nil end
    return { text = "Craft " .. can,
             tip = string.format("Craft %d %s.\n|cff9d9d9dOpens the profession first if it isn't open; then click again.|r", can, name),
             fn = function() G.CraftNow(profID, recipeID, crafts, name) end }
end

local function updateTracker(lines)
    local shown = not (FP.db.tracker and FP.db.tracker.hidden)
    local attune, attuneKeys = {}, {}
    if FP.Attune then attune, attuneKeys = FP.Attune.TrackerLines() end
    if (#goals() == 0 and #attune == 0) or not shown then
        if tracker then tracker:Hide() end
        return
    end
    if not tracker then buildTracker() end
    local out = {}
    for i, l in ipairs(attune) do
        local row = { text = l }
        local key = attuneKeys and attuneKeys[i]
        if key then
            row.remove = function() FP.Attune.SetTracked(key, false) end
            row.removeTip = "Stop tracking this attunement.\n|cff9d9d9dTurn it back on in Attunements (/fp attune).|r"
        end
        out[#out + 1] = row
    end
    for _, g in ipairs(goals()) do
        local name, recipe = g.name or "?", g.recipe
        out[#out + 1] = { text = string.format("|cffffd200%s|r x%d", name, g.qty),
                          craft = trackerCraft(g.prof, g.recipe, G.GoalCrafts(g), name),
                          remove = function()
                              G.Remove(recipe)
                              FP:Print(string.format("Removed the goal: %s. Add it again with + in the planner (/fp craft).", name))
                          end,
                          removeTip = "Remove this craft goal." }
    end
    for _, l in ipairs(lines) do
        local name = G.ItemName(l.id)
        local row = {}
        if l.craft > 0 then
            row.text = string.format("  |cff9d9d9dmake %d %s|r", l.craft, name)
            local m = l.maker
            if m then row.craft = trackerCraft(m.prof, m.recipe, math.ceil(l.craft / (m.yield or 1)), name) end
        elseif l.short == 0 then
            row.text = string.format("  |cff33ff99%s %d/%d|r", name, l.need, l.need)
        else
            local tag = l.source == "vendor" and " |cff9d9d9dvendor|r" or ""
            row.text = string.format("  %s |cffffffff%d|r/%d%s", name, l.have, l.need, tag)
            local c = l.convert
            if c and c.canMake > 0 then
                local n = math.min(c.canMake, l.short)
                row.text = row.text .. string.format(" |cff33ff99(make %d from %s)|r", n, G.ItemName(c.from))
                row.craft = trackerCraft(c.prof, c.recipe, n, name)
            elseif c and c.cheaper then
                row.text = row.text .. string.format(" |cffffd100(cheaper from %s)|r", G.ItemName(c.from))
            end
        end
        if l.craft == 0 and l.fromBank > 0 then
            row.text = row.text .. string.format(" |cff66bbff(%d in bank)|r", l.fromBank)
        end
        out[#out + 1] = row
    end

    local y, width, anyButton, anyX = -6, 0, false, false
    for i, line in ipairs(out) do
        local r = trackerRow(i)
        r.text:ClearAllPoints()
        r.text:SetPoint("TOPLEFT", 8, y)
        r.text:SetText(line.text)
        r.text:Show()
        width = math.max(width, r.text:GetStringWidth())
        local h = math.max(r.text:GetStringHeight(), 10)
        if line.remove then
            anyX = true
            r.x:ClearAllPoints()
            r.x:SetPoint("TOPRIGHT", tracker, "TOPRIGHT", -4, y + 3)
            r.x.fn, r.x.tip = line.remove, line.removeTip
            r.x:Show()
            h = math.max(h, 14)
        else
            r.x.fn = nil
            r.x:Hide()
        end
        if line.craft then
            anyButton = true
            r.btn:ClearAllPoints()
            r.btn:SetPoint("TOPRIGHT", tracker, "TOPRIGHT", -22, y + 3)
            r.btn:SetText(line.craft.text)
            r.btn.fn, r.btn.tip = line.craft.fn, line.craft.tip
            r.btn:Show()
            h = math.max(h, 14)
        else
            r.btn.fn = nil
            r.btn:Hide()
        end
        y = y - h - 3
    end
    for i = #out + 1, #tracker.rows do
        tracker.rows[i].text:Hide()
        tracker.rows[i].btn:Hide()
        tracker.rows[i].x:Hide()
    end
    tracker:SetSize(math.max(width + 16 + (anyButton and 84 or anyX and 24 or 0), 120), -y + 4)
    tracker:Show()
end

-- "Thick Leather x30, Salt x6": goal materials sitting in the bank.
local function inBank(lines)
    local parts = {}
    for _, l in ipairs(lines) do
        if l.craft == 0 and l.fromBank > 0 then
            parts[#parts + 1] = string.format("%s x%d", G.ItemName(l.id), l.fromBank)
        end
    end
    return #parts > 0 and table.concat(parts, ", ") or nil
end

-- At the banker: say what to take out for your goals.
local function bankReminder()
    if not FP.db or #goals() == 0 or not FP.Restock then return end
    local list = inBank(G.Shopping())
    if list then
        FP.Restock.Alert("goal:bank", "Take out for your craft goals: " .. list .. ".", "Goal materials in your bank", false)
    end
end
local BANKER = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.Banker or 8
FP:On("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(_, kind)
    if kind == BANKER then FP:Schedule("goalbank", 1.5, bankReminder) end
end)
FP:On("BANKFRAME_OPENED", function() FP:Schedule("goalbank", 1.5, bankReminder) end)

-- "You have enough Heavy Hide" and "Ready to craft" alerts.
local function checkEnough(lines)
    local total, short = G.Summary(lines)
    for _, l in ipairs(lines) do
        local ok = l.short == 0 and l.craft == 0
        if ok and enough[l.id] == false and FP.Restock then
            FP.Restock.Alert("goal:" .. l.id, string.format("You have enough %s for your goals (%d%s).", G.ItemName(l.id), l.need,
                l.fromBank > 0 and string.format(", %d of them in the bank", l.fromBank) or ""),
                "Enough " .. G.ItemName(l.id), false)
        end
        enough[l.id] = ok
    end
    local ready = total > 0 and short == 0
    if ready and not allReady and FP.Restock and #goals() > 0 then
        local bank = inBank(lines)
        FP.Restock.Alert("goal:ready", "You have every material for your craft goals. " ..
            (bank and ("Take these out of the bank first: " .. bank .. ".") or "Time to craft!"),
            bank and "Goal materials complete (some in bank)" or "Goal materials complete", false)
    end
    allReady = ready
end

function G.Update()
    if not FP.db then return end
    local lines = G.Shopping()
    updateTracker(lines)
    checkEnough(lines)
    if FP.CraftUI then FP.CraftUI.Update() end
end

-- Goal list changed: forget old alert state so new needs start fresh.
function G.Changed()
    enough, allReady = {}, false
    local lines = G.Shopping()
    for _, l in ipairs(lines) do enough[l.id] = l.short == 0 and l.craft == 0 end
    allReady = select(2, G.Summary(lines)) == 0
    updateTracker(lines)
    if FP.CraftUI then FP.CraftUI.Update() end
    if FP.Merchant then FP.Merchant.Update() end
end

function G.ToggleTracker()
    FP.db.tracker = FP.db.tracker or {}
    FP.db.tracker.hidden = not FP.db.tracker.hidden
    G.Update()
end

local function soon() FP:Schedule("goals", 0.5, G.Update) end
FP:On("BAG_UPDATE_DELAYED", soon)
FP:On("GET_ITEM_INFO_RECEIVED", function() if tracker and tracker:IsShown() then soon() end end)
FP:On("PLAYER_LOGIN", function() C_Timer.After(4, G.Changed) end)
