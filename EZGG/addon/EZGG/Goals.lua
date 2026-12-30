-- EZGG: craft goals, their shopping list and the on-screen tracker
-- A goal is "craft recipe X, N times". The shopping list adds up every
-- reagent, makes in-between items you can craft yourself (Cured Heavy Hide),
-- and subtracts what's in your bags and bank.
local _, FP = ...
local G = {}
FP.Goals = G

local C = FP.Crafting
local CALLER = "EZGG"
local COOKING = 185
local MAX_DEPTH = 4
local tracker
local layoutTracker
local syncItemButtons
local hideItemButtonsDuringDrag
local linkQuestInChat
local openQuestInLog
local pendingCombatTracker = false

-- Tooltip text in EZGG's shared readable style (Theme.AddTipBody), with a plain fallback.
local function addTipBody(tt, body, r, g, b)
    local T = FP.Theme
    if T and T.AddTipBody then
        T.AddTipBody(tt, body, r, g, b)
    elseif body then
        tt:AddLine(body, r or 0.86, g or 0.90, b or 0.96, true)
    end
end

-- "Title\nnote..." button tips: title in white, the rest through addTipBody.
local function showSplitTip(owner, text)
    GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
    text = text or ""
    local first, rest = text:match("^(.-)\n(.*)$")
    GameTooltip:SetText(first or text, 1, 1, 1, 1, true)
    if rest and rest ~= "" then addTipBody(GameTooltip, rest) end
    GameTooltip:Show()
end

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
    local addedOrUpdated = false
    if not qty or qty <= 0 then
        if i then table.remove(goals(), i) end
    elseif g then
        g.qty = qty
        addedOrUpdated = true
    else
        local r = G.Recipe(profID, recipeID)
        if not r then return end
        table.insert(goals(), { prof = profID, recipe = recipeID, qty = qty, name = r.name, item = r.craftedItemId,
                                seen = G.BagCount and G.BagCount(r.craftedItemId) or nil })
        addedOrUpdated = true
    end
    if addedOrUpdated then
        -- Make sure the tracker is visible, expanded, and scrolled to the top so the new goal pops right up!
        FP.db.tracker = FP.db.tracker or {}
        FP.db.tracker.hidden = false
        FP.db.tracker.collapsed = false
        if FP.db.tracker.collapsedSections then
            FP.db.tracker.collapsedSections.goals = nil
        end
        if tracker and tracker.scroll then tracker.scroll:SetVerticalScroll(0) end
    end
    G.Changed()
end

function G.Remove(recipeID) G.Set(nil, recipeID, 0) end

function G.Clear()
    FP.db.goals = {}
    G.Changed()
end

-- Ask for a quantity, then set the goal.
StaticPopupDialogs["EZGG_GOAL_QTY"] = {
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
    StaticPopup_Show("EZGG_GOAL_QTY", name or "", nil,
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

-- The "count the casts" fallback waits 3s after the LAST craft of a batch, so a later
-- cast's item still in flight isn't counted as a cast and then absorbed.
local lastGoalCast = 0
local function settleWhenIdle()
    local idle = (GetTime and GetTime() or 0) - lastGoalCast
    if idle < 3 then
        FP:Schedule("goalsettle", math.max(0.5, 3 - idle), settleWhenIdle)
        return
    end
    settle(true)
end

-- A craft in flight at /reload or logout left pending/seen saved: settle it once bags load.
FP:On("PLAYER_LOGIN", function()
    if not FP.db then return end
    for _, g in ipairs(goals()) do
        if g.pending and g.pending > 0 then
            FP:Schedule("goalsettle", 5, function() settle(true) end)
            return
        end
    end
end)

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
    lastGoalCast = GetTime and GetTime() or 0
    FP:Schedule("goalsettle", 3, settleWhenIdle)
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
    -- No goals, no lines: skip the bag count and the makers() pass over every recipe.
    if #goals() == 0 then return {} end
    local bags, bank = C.Inventory()
    local pool, lines, byID = {}, {}, {}
    for id, n in pairs(bags) do pool[id] = n end
    for id, n in pairs(bank) do pool[id] = (pool[id] or 0) + n end
    local mk, conv = makers()
    local craftedBy = {}
    for id, m in pairs(mk) do craftedBy[id] = m.recipe end
    -- Cooldown recipes (transmutes, Mooncloth) can't be planned as "make N today", and
    -- transmutes loop (Earth <-> Life, Water <-> Undeath): plan those items as buys.
    local onCooldown = {}
    for _, cd in ipairs(C.COOLDOWNS or {}) do
        if cd.spellID then onCooldown[cd.spellID] = true end
        for _, sid in ipairs(cd.sharedSpells or {}) do onCooldown[sid] = true end
    end
    local expanding = {}
    -- A recipe that eats an item we're already making further up the chain is a loop.
    local function loopsBack(id, m)
        if expanding[id] then return true end
        for rid in pairs(m.reagents) do
            if expanding[rid] or rid == id then return true end
        end
        return false
    end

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
        if m and depth < MAX_DEPTH and not onCooldown[m.recipe] and not loopsBack(id, m) then
            -- n items from recipes that make several per craft (Cured Rugged Hide makes 2)
            local crafts = math.ceil(n / m.yield)
            l.craft = l.craft + n
            l.maker = m
            expanding[id] = true
            for rid, q in pairs(m.reagents) do want(rid, q * crafts, depth + 1) end
            expanding[id] = nil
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
        -- Not opened for you: that would block bag right-clicks until /reload (see C.AskToOpen).
        C.AskToOpen(profID, ", then click Craft again to make " .. name)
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

-- Auction house price per item: EZGG built-in Market DB first, then Auctionator if installed.
function G.AHPrice(id)
    if FP.Market and FP.Market.Price then
        local okM, p = pcall(FP.Market.Price, id)
        if okM and p and p > 0 then return p end
    end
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

-- Writes an Auctionator shopping list "EZGG" with everything you're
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
    if ahOpen() and FP.MarketUI and FP.MarketUI.OpenShoppingDrawer then
        FP.MarketUI.OpenShoppingDrawer(true)
        FP:Print(string.format("|cff33f29eEZGG Shopping List:|r Opened %d crafting materials on the Auction House — click any row (or Next Item) to buy!", #list))
        return
    end
    if not G.HasAuctionator() then
        local names = {}
        for _, it in ipairs(list) do names[#names + 1] = it.qty .. " " .. it.name end
        FP:Print("Queued on EZGG's AH Shopping List (opens automatically at the Auction House): " .. table.concat(names, ", ") .. ".")
        return
    end
    local A = Auctionator.API.v1
    local strings, names = {}, {}
    for _, it in ipairs(list) do
        local ok, s = pcall(A.ConvertToSearchString, CALLER, { searchString = it.name, isExact = true, quantity = it.qty })
        strings[#strings + 1] = ok and s or it.name
        names[#names + 1] = it.name
    end
    local ok, err = pcall(A.CreateShoppingList, CALLER, "EZGG", strings)
    if not ok then FP:Print("Auctionator refused the list: " .. tostring(err)); return end
    if ahOpen() and A.MultiSearchExact then
        pcall(A.MultiSearchExact, CALLER, names)
        FP:Print(string.format("Searching the auction house for %d goal materials.", #names))
    else
        FP:Print(string.format("Saved %d items to Auctionator's \"EZGG\" shopping list. Open it at the auction house.", #names))
    end
end

-- A button on the auction house window (superseded by EZGG Market's unified AH dock bar when loaded).
local ahButton
local function showAHButton()
    if FP.MarketUI and FP.MarketUI.OpenShoppingDrawer then
        if ahButton then ahButton:Hide() end
        return
    end
    local parent = AuctionHouseFrame or AuctionFrame
    if not parent or #goals() == 0 then
        if ahButton then ahButton:Hide() end
        return
    end
    if not ahButton then
        local T = FP.Theme
        ahButton = T and T.Button(parent, 178, 22, "EZGG: goal mats", { small = true, primary = true })
            or CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        if not T then
            ahButton:SetSize(170, 22)
            ahButton:SetText("EZGG: goal mats")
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
local enough = {}      -- itemID -> true once its need was met (for "enough" alerts)
local allReady = false

local TRACKER_MIN_W, TRACKER_MIN_H = 190, 70
local TRACKER_MAX_W, TRACKER_MAX_H = 560, 620
local TRACKER_AUTO_MAX_W, TRACKER_AUTO_MAX_H = 340, 310
local TRACKER_HEADER_H = 23
local TRACKER_COLLAPSED_H = 27
local TRACKER_HEADER_H = 25
local TRACKER_COLLAPSED_H = 29

-- Always pin the tracker by its TOPLEFT corner so collapsing, expanding, or
-- resizing grows/shrinks cleanly downward without the title bar ever jumping!
local function saveTrackerTopLeft()
    if not tracker then return end
    local left, top = tracker:GetLeft(), tracker:GetTop()
    if left and top then
        local s = tracker:GetScale() or 1
        local uTop = (UIParent and UIParent:GetTop() or 0) / s
        local x = math.floor(left + 0.5)
        local y = math.floor((top - uTop) + 0.5)
        tracker:ClearAllPoints()
        tracker:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x, y)
        local pt = { "TOPLEFT", "TOPLEFT", x, y }
        FP.db.tracker = FP.db.tracker or {}
        FP.db.tracker.point = pt
        if FP.Layout then FP.Layout.SaveHUD("tracker", tracker) end
        if syncItemButtons then syncItemButtons() end
        return
    end
    local p, _, rp, x, y = tracker:GetPoint()
    if p then
        FP.db.tracker = FP.db.tracker or {}
        FP.db.tracker.point = { p, rp, x, y }
        if FP.Layout then FP.Layout.SaveHUD("tracker", tracker) end
    end
end

local function placeTracker()
    if FP.Layout then
        FP.Layout.ApplyHUD("tracker", tracker)
        return
    end
    tracker:ClearAllPoints()
    local p = FP.db.tracker and FP.db.tracker.point
    if p then
        tracker:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    else
        tracker:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -220, -220)
    end
end

local function updateScrollbar()
    if not (tracker and tracker.scroll and tracker.sbTrack) then return end
    if FP.db.tracker and FP.db.tracker.collapsed then
        tracker.sbTrack:Hide()
        return
    end
    local frameH = tracker:GetHeight() or 0
    local viewH = math.max(frameH - (TRACKER_HEADER_H + 13), 1)
    local contentH = tracker._contentH or 0
    local maxS = math.max(0, contentH - viewH)
    local cur = math.min(maxS, math.max(0, tracker.scroll:GetVerticalScroll() or 0))
    if math.abs(cur - (tracker.scroll:GetVerticalScroll() or 0)) > 0.5 then
        tracker.scroll:SetVerticalScroll(cur)
    end
    if maxS <= 1 or viewH <= 1 then
        tracker.sbTrack:Hide()
        return
    end
    tracker.sbTrack:Show()
    local trackH = math.max(frameH - (TRACKER_HEADER_H + 21), 1)
    local thumbH = math.max(18, math.floor(trackH * (viewH / contentH) + 0.5))
    thumbH = math.min(thumbH, trackH)
    local travel = math.max(0, trackH - thumbH)
    local offset = maxS > 0 and (cur / maxS) * travel or 0
    tracker.sbThumb:SetHeight(thumbH)
    tracker.sbThumb:ClearAllPoints()
    tracker.sbThumb:SetPoint("TOPLEFT", tracker.sbTrack, "TOPLEFT", 0, -offset)
    tracker.sbThumb:SetPoint("TOPRIGHT", tracker.sbTrack, "TOPRIGHT", 0, -offset)
end

local function scrollTrackerBy(delta)
    if not (tracker and tracker.scroll) then return end
    if FP.db.tracker and FP.db.tracker.collapsed then return end
    local viewH = math.max((tracker:GetHeight() or 0) - (TRACKER_HEADER_H + 13), 1)
    local maxS = math.max(0, (tracker._contentH or 0) - viewH)
    if maxS <= 0 then return end
    local cur = tracker.scroll:GetVerticalScroll() or 0
    local nextS = math.min(maxS, math.max(0, cur - delta * 22))
    tracker.scroll:SetVerticalScroll(nextS)
    updateScrollbar()
    if syncItemButtons then syncItemButtons(true) end
end

local function toggleTrackerCollapsed()
    FP.db.tracker = FP.db.tracker or {}
    FP.db.tracker.collapsed = not FP.db.tracker.collapsed
    if layoutTracker then layoutTracker() end
end

local function zoneQuestsEnabled()
    return not (FP.db and FP.db.tracker and FP.db.tracker.zoneQuests == false)
end

local function autoCollapseZonesEnabled()
    return not (FP.db and FP.db.tracker and FP.db.tracker.autoCollapseZones == false)
end

local function groupByDestEnabled()
    return not (FP.db and FP.db.tracker and FP.db.tracker.groupByDest == false)
end

-- On (default): holiday quests (Winter Veil, Hallow's End...) share one section
-- instead of scattering across the zones they send you to.
local function holidayGroupEnabled()
    return not (FP.db and FP.db.tracker and FP.db.tracker.holidayGroup == false)
end

-- On (default): quests from tracked dungeons / attunement chains ALSO show in the zone
-- list, tagged with their dungeon or chain, so no quest seems to vanish from its zone.
-- Off: they show only in their dungeon / attunement section (shorter tracker).
local function showTrackedInZonesEnabled()
    return not (FP.db and FP.db.tracker and FP.db.tracker.showTrackedInZones == false)
end

local zoneManual = {}       -- session overrides when autoCollapseZones is on: secKey -> true (collapsed) | false (expanded)
local lastPlayerZone = nil

-- Temporary layout state never writes to the player's normal collapse map.
local focus, worldScroll
local focusLabels = {
    pvp = "Battleground", arena = "Arena", party = "Dungeon", raid = "Raid",
    scenario = "Scenario", world = "Questing", rest = "Resting",
}
local function trackerOption(key, default)
    local settings = FP.db.tracker or {}
    if settings[key] == nil then return default end
    return settings[key]
end

local function isSectionCollapsed(secKey, isZone, isCurZone)
    if not secKey then return false end
    if focus then
        if focus.manual[secKey] ~= nil then return focus.manual[secKey] end
        if focus.primary[secKey] then return false end
    end
    if isZone and autoCollapseZonesEnabled() then
        if zoneManual[secKey] ~= nil then return zoneManual[secKey] == true end
        return not isCurZone
    end
    return FP.db and FP.db.tracker and FP.db.tracker.collapsedSections
        and FP.db.tracker.collapsedSections[secKey] and true or false
end

local function toggleSectionCollapsed(secKey, isZone, isCurZone)
    if not secKey then return end
    if focus then
        focus.manual[secKey] = not isSectionCollapsed(secKey, isZone, isCurZone)
    elseif isZone and autoCollapseZonesEnabled() then
        zoneManual[secKey] = not isSectionCollapsed(secKey, true, isCurZone)
    else
        FP.db.tracker = FP.db.tracker or {}
        FP.db.tracker.collapsedSections = FP.db.tracker.collapsedSections or {}
        if FP.db.tracker.collapsedSections[secKey] then
            FP.db.tracker.collapsedSections[secKey] = nil
        else
            FP.db.tracker.collapsedSections[secKey] = true
        end
    end
    if InCombatLockdown and InCombatLockdown() and syncItemButtons then syncItemButtons(true) end
    G.Update()
end

local function setAllSectionsCollapsed(collapse)
    FP.db.tracker = FP.db.tracker or {}
    FP.db.tracker.collapsedSections = FP.db.tracker.collapsedSections or {}
    if focus then
        focus.expandAll, focus.open = not collapse, {}
        for _, info in ipairs(tracker._collapsibleInfo or {}) do
            focus.manual[info.key] = collapse
        end
    elseif collapse then
        for _, info in ipairs((tracker and tracker._collapsibleInfo) or {}) do
            if info.isZone and autoCollapseZonesEnabled() then
                zoneManual[info.key] = true
            else
                FP.db.tracker.collapsedSections[info.key] = true
            end
        end
    else
        FP.db.tracker.collapsedSections = {}
        for _, info in ipairs((tracker and tracker._collapsibleInfo) or {}) do
            if info.isZone and autoCollapseZonesEnabled() then
                zoneManual[info.key] = false
            end
        end
    end
    if InCombatLockdown and InCombatLockdown() and syncItemButtons then syncItemButtons(true) end
    G.Update()
end

-- Opt-in helper to hide Blizzard's default quest tracker & Questie's on-screen tracker
-- while leaving Questie's world map / minimap pins untouched.
local extTrackerHooked = {}
local questieHiddenByUs = false -- only reopen Questie's tracker if EZGG is what closed it
local EXT_TRACKER_NAMES = { "QuestWatchFrame", "WatchFrame", "ObjectiveTrackerFrame", "Questie_BaseFrame" }

local function shouldHideExternalTracker()
    return FP.db and FP.db.tracker and FP.db.tracker.hideBlizzTracker
        and not FP.db.tracker.hidden and zoneQuestsEnabled() and true or false
end

-- Blizzard's own trackers are only made invisible, never hidden. Hide() or Show() from add-on code
-- runs Blizzard's layout code tainted (the tracker sits in the same managed layout as the bags and
-- bank), and then right-clicking a bag item or buying a bank tab is blocked "because of EZGG".
-- Questie's tracker is an add-on frame and can be hidden safely.
local BLIZZ_TRACKERS = { QuestWatchFrame = true, WatchFrame = true, ObjectiveTrackerFrame = true }

local function applyExternalTrackerHide()
    local hide = shouldHideExternalTracker()
    local inCombat = InCombatLockdown and InCombatLockdown()
    for _, name in ipairs(EXT_TRACKER_NAMES) do
        local f = _G[name]
        if f and type(f) == "table" and BLIZZ_TRACKERS[name] and f.SetAlpha then
            if not extTrackerHooked[name] and f.HookScript then
                extTrackerHooked[name] = true
                pcall(f.HookScript, f, "OnShow", function(self)
                    if shouldHideExternalTracker() then pcall(self.SetAlpha, self, 0) end
                end)
            end
            pcall(f.SetAlpha, f, hide and 0 or 1)
        elseif f and type(f) == "table" and f.Hide and f.Show then
            if not extTrackerHooked[name] then
                extTrackerHooked[name] = true
                if f.HookScript then
                    pcall(f.HookScript, f, "OnShow", function(self)
                        if shouldHideExternalTracker() then
                            questieHiddenByUs = true
                            if self.SetAlpha then pcall(self.SetAlpha, self, 0) end
                            if InCombatLockdown and InCombatLockdown() then
                                pendingCombatTracker = true
                            else
                                pcall(self.Hide, self)
                            end
                        end
                    end)
                end
            end
            if hide then
                -- Only touch it while it's showing; the OnShow hook covers it opening later.
                if f.IsShown and f:IsShown() then
                    questieHiddenByUs = true
                    if f.SetAlpha then pcall(f.SetAlpha, f, 0) end
                end
                if inCombat then
                    pendingCombatTracker = true
                elseif f.IsShown and f:IsShown() then
                    pcall(f.Hide, f)
                end
            else
                if inCombat then
                    pendingCombatTracker = true
                else
                    if questieHiddenByUs then
                        questieHiddenByUs = false
                        if f.SetAlpha then pcall(f.SetAlpha, f, 1) end
                        if not (f.IsShown and f:IsShown()) then pcall(f.Show, f) end
                    end
                end
            end
        end
    end
end
G.ApplyExternalTrackerHide = applyExternalTrackerHide

-- Questie builds its tracker some seconds after login or /reload, often after EZGG's last
-- refresh. Look for it until it exists, so it's hooked (and hidden) without waiting for one.
local questieTries = 0
local function watchForQuestie()
    if extTrackerHooked.Questie_BaseFrame then return end
    if _G.Questie_BaseFrame then applyExternalTrackerHide(); return end
    questieTries = questieTries + 1
    if questieTries < 240 then FP:Schedule("questietracker", 0.5, watchForQuestie) end
end
FP:On("PLAYER_ENTERING_WORLD", function()
    if not _G.QuestieLoader then return end -- Questie isn't loaded
    questieTries = 0
    FP:Schedule("questietracker", 0.5, watchForQuestie)
end)

local function countHiddenQuests()
    local h = FP.db and FP.db.tracker and FP.db.tracker.hiddenQuests
    if not h then return 0 end
    local n = 0
    for _ in pairs(h) do n = n + 1 end
    return n
end

local function showTrackerOptions(anchor, opts)
    if not (FP.UI and FP.UI.PickList) then return end
    local target = anchor or tracker
    local reopen = function() showTrackerOptions(target, { forceOpen = true }) end
    local collapsed = FP.db.tracker and FP.db.tracker.collapsed
    local locked = FP.db.counter and FP.db.counter.locked
    local autoSized = not (FP.db.tracker and FP.db.tracker.size)
    local showQItems = not (FP.db.tracker and FP.db.tracker.hideQuestItems)
    local showZones = zoneQuestsEnabled()
    local groupByDest = groupByDestEnabled()
    local alsoInZones = showTrackedInZonesEnabled()
    local autoCol = autoCollapseZonesEnabled()
    local hideExt = FP.db.tracker and FP.db.tracker.hideBlizzTracker and true or false
    local hudStyle = (FP.db and FP.db.hudStyle) or "glass"
    local dot = function(on) return on and "|cff33f29e•|r " or "|cff586070•|r " end
    local logoPath = FP.Theme and FP.Theme.ICON and (FP.Theme.ICON.LOGO_SM or FP.Theme.ICON.LOGO)
    local logoIc = logoPath and ("|T" .. logoPath .. ":14:14:0:0|t ") or ""
    local entries = {
        { text = logoIc .. "|cff33f29eOpen EZGG Hub|r  |cff707c90(9-Tab Companion)|r",
          tip = "Opens the unified EZGG Hub window (Dungeons · Raids · Attunements · Secrets · Crafting · Market · Gear & Macros · Tweaks · Settings).",
          value = function()
              if FP.UI and FP.UI.ToggleHub then FP.UI.ToggleHub()
              elseif FP.UI and FP.UI.ToggleOptions then FP.UI.ToggleOptions() end
          end },
        { divider = true },
        { header = "View" },
        { text = collapsed and "|cff33f29eExpand tracker|r" or "Collapse to 1 row",
          value = toggleTrackerCollapsed },
    }
    local function viewToggle(key, label, tip, default)
        local enabled = trackerOption(key, default)
        entries[#entries + 1] = {
            text = dot(enabled) .. label, tip = tip, keepOpen = true,
            value = function()
                FP.db.tracker = FP.db.tracker or {}
                FP.db.tracker[key] = not enabled
                G.Update()
                reopen()
            end,
        }
    end
    viewToggle("forgedTracker", "Obsidian tracker", "Ivory headings, gold details and quieter section dividers. Minimal mode stays transparent.", true)
    viewToggle("instanceFocus", "Focus in instances", "Show local quests first in battlegrounds, arenas, dungeons and raids. Click a group to reveal other goals.", true)
    viewToggle("worldFocus", "Focus while questing", "Put current zone quests first and fold distant goals outdoors.", false)
    viewToggle("restFocus", "Focus while resting", "Prioritize professions in cities and inns.", false)
    local secInfo = tracker and tracker._collapsibleInfo
    if secInfo and (#secInfo > 0 or (focus and focus.hasGroups)) then
        local anyCollapsed = false
        if focus and focus.hasClosedGroup then anyCollapsed = true end
        for _, info in ipairs(secInfo) do
            if isSectionCollapsed(info.key, info.isZone, info.isCurZone) then anyCollapsed = true; break end
        end
        entries[#entries + 1] = {
            text = anyCollapsed and "|cff33f29eExpand all sections|r" or "Collapse all sections",
            keepOpen = true,
            value = function() setAllSectionsCollapsed(not anyCollapsed); reopen() end,
        }
    end
    entries[#entries + 1] = { divider = true }
    entries[#entries + 1] = { header = "Quests" }
    local honorOn = trackerOption("fieldOfHonor", true)
    entries[#entries + 1] = { text = dot(honorOn) .. "Field of Honor (weekly PvP)", keepOpen = true,
          tip = "Group active weeks together and show where to pick up the series at level 60. Turn off to keep these quests in the zone list.",
          value = function()
              FP.db.tracker = FP.db.tracker or {}
              FP.db.tracker.fieldOfHonor = not honorOn
              G.Update()
              reopen()
          end }
    local tierOn = trackerOption("raidTier1", true)
    entries[#entries + 1] = { text = dot(tierOn) .. "Raid Tier 1 (armor quests)", keepOpen = true,
          tip = "Group active Tier 1 token quests by armor slot. Turn off to list them by zone.",
          value = function()
              FP.db.tracker = FP.db.tracker or {}
              FP.db.tracker.raidTier1 = not tierOn
              G.Update()
              reopen()
          end }
    local partyOn = trackerOption("partyQuests", true)
    entries[#entries + 1] = { text = dot(partyOn) .. "Teammates' quests", keepOpen = true,
          tip = "With party quest sync on: lists quests your teammates running EZGG are on that you don't have (even ones you've already done), with their progress.",
          value = function()
              FP.db.tracker = FP.db.tracker or {}
              FP.db.tracker.partyQuests = not partyOn
              G.Update()
              reopen()
          end }
    entries[#entries + 1] = { text = dot(showZones) .. "Active quests by zone", keepOpen = true,
          tip = "Shows your active Quest Log quests inside the EZGG Tracker, grouped by zone.",
          value = function()
              FP.db.tracker = FP.db.tracker or {}
              FP.db.tracker.zoneQuests = not showZones
              applyExternalTrackerHide()
              G.Update()
              reopen()
          end }
    if showZones then
        entries[#entries + 1] = { text = dot(groupByDest) .. "Group by destination zone", keepOpen = true,
              tip = "Groups quests under where your current objective (or turn-in NPC) actually is — e.g. a Tanaris quest sending you to Winterspring shows under Winterspring with '(from Tanaris)'. Turn off to group by Quest Log zone instead.",
              value = function()
                  FP.db.tracker = FP.db.tracker or {}
                  FP.db.tracker.groupByDest = not groupByDest
                  zoneManual = {}
                  G.Update()
                  reopen()
              end }
        entries[#entries + 1] = { text = dot(alsoInZones) .. "Dungeon quests in zone list too", keepOpen = true,
              tip = "On: quests from dungeons and attunements you track also show under their zone, tagged like [Scholomance], so every quest is easy to find. Off: they only show in their dungeon / attunement section (shorter tracker).",
              value = function()
                  FP.db.tracker = FP.db.tracker or {}
                  FP.db.tracker.showTrackedInZones = not alsoInZones
                  G.Update()
                  reopen()
              end }
        local holidayOn = holidayGroupEnabled()
        entries[#entries + 1] = { text = dot(holidayOn) .. "Holiday quests together", keepOpen = true,
              tip = "On: holiday quests (Feast of Winter Veil, Hallow's End...) share their own section, with each quest showing where to go. Off: they're filed under their zones like any other quest.",
              value = function()
                  FP.db.tracker = FP.db.tracker or {}
                  FP.db.tracker.holidayGroup = not holidayOn
                  G.Update()
                  reopen()
              end }
        entries[#entries + 1] = { text = dot(autoCol) .. "Auto-collapse other zones", keepOpen = true,
              tip = "Keeps your current zone expanded and collapses other zones automatically so the tracker stays compact. Click any collapsed zone header to peek inside.",
              value = function()
                  FP.db.tracker = FP.db.tracker or {}
                  FP.db.tracker.autoCollapseZones = not autoCol
                  zoneManual = {}
                  G.Update()
                  reopen()
              end }
        entries[#entries + 1] = { text = dot(hideExt) .. "Hide Blizzard / Questie tracker", keepOpen = true,
              tip = "Hides Blizzard's default & Questie's on-screen quest tracker so only EZGG's tracker shows (keeps all Questie world map & minimap pins intact!).",
              value = function()
                  FP.db.tracker = FP.db.tracker or {}
                  FP.db.tracker.hideBlizzTracker = not hideExt
                  applyExternalTrackerHide()
                  reopen()
              end }
        local hidN = countHiddenQuests()
        if hidN > 0 then
            entries[#entries + 1] = { text = string.format("|cff33f29eUnhide %d hidden quest%s|r", hidN, hidN == 1 and "" or "s"),
                  keepOpen = true,
                  tip = "Restores quests you previously hid via right-click -> Hide from tracker.",
                  value = function()
                      FP.db.tracker.hiddenQuests = {}
                      G.Update()
                      reopen()
                  end }
        end
    end
    entries[#entries + 1] = { text = dot(showQItems) .. "Usable quest items", keepOpen = true,
          tip = "Shows clickable quest-item icons (like vials, flares, or totems) right beside active quests.",
          value = function()
              FP.db.tracker = FP.db.tracker or {}
              FP.db.tracker.hideQuestItems = showQItems and true or nil
              G.Update()
              reopen()
          end }

    entries[#entries + 1] = { divider = true }
    entries[#entries + 1] = { header = "Appearance  (click to cycle)" }
    local styleLabel = hudStyle == "minimal" and "Minimal" or (hudStyle == "solid" and "Solid Dark" or "Dark Glass")
    entries[#entries + 1] = { text = "Style: |cff33f29e" .. styleLabel .. "|r  |cff707c90›|r", keepOpen = true,
          tip = "Cycles HUD background between Dark Glass, Minimal (transparent), and Solid Dark.",
          value = function()
              local nextStyle = hudStyle == "glass" and "minimal" or (hudStyle == "minimal" and "solid" or "glass")
              FP.db.hudStyle = nextStyle
              if FP.ApplyHUDStyles then FP.ApplyHUDStyles() else G.ApplyStyle() end
              reopen()
          end }
    local curFont = (FP.db and FP.db.hudFont) or "classic_outline"
    local fontLbl = (FP.Theme and FP.Theme.HUDFontLabel and FP.Theme.HUDFontLabel(curFont)) or "Classic Bold"
    entries[#entries + 1] = { text = "Font: |cff33f29e" .. fontLbl .. "|r  |cff707c90›|r", keepOpen = true,
          tip = "Cycles tracker typography between Classic Bold, Classic WoW, Clean Sans + Outline, and Clean Sans.",
          value = function()
              local order = { "classic_outline", "classic", "sans_outline", "sans" }
              local nextFont = order[1]
              for idx, k in ipairs(order) do
                  if k == curFont then nextFont = order[(idx % #order) + 1]; break end
              end
              FP.db.hudFont = nextFont
              if FP.ApplyHUDStyles then FP.ApplyHUDStyles() else G.ApplyStyle() end
              reopen()
          end }
    local curSize = (FP.db and FP.db.hudFontSize) or "normal"
    local sizeLbl = (FP.Theme and FP.Theme.HUDFontSizeLabel and FP.Theme.HUDFontSizeLabel(curSize)) or "Normal"
    entries[#entries + 1] = { text = "Text size: |cff33f29e" .. sizeLbl .. "|r  |cff707c90›|r", keepOpen = true,
          tip = "Cycles tracker text size between Small, Normal, Large, and Extra Large.",
          value = function()
              local order = { "small", "normal", "large", "xlarge" }
              local nextSize = order[2]
              for idx, k in ipairs(order) do
                  if k == curSize then nextSize = order[(idx % #order) + 1]; break end
              end
              FP.db.hudFontSize = nextSize
              if FP.ApplyHUDStyles then FP.ApplyHUDStyles() else G.ApplyStyle() end
              reopen()
          end }

    entries[#entries + 1] = { divider = true }
    entries[#entries + 1] = { header = "Layout" }
    entries[#entries + 1] = { text = dot(autoSized) .. "Auto-size tracker", keepOpen = true,
          tip = "Automatically sizes the tracker to fit your quests. Drag the bottom-right corner to set a custom size.",
          value = function()
              FP.db.tracker = FP.db.tracker or {}
              FP.db.tracker.size = nil
              if layoutTracker then layoutTracker() end
              reopen()
          end }
    entries[#entries + 1] = { text = dot(locked) .. "Lock HUD position", keepOpen = true,
          tip = "Prevents accidental dragging or resizing of the tracker and restock counter.",
          value = function()
              FP.db.counter = FP.db.counter or {}
              FP.db.counter.locked = not locked
              if layoutTracker then layoutTracker() end
              reopen()
          end }
    entries[#entries + 1] = { text = "Move / scale HUD (Edit Mode)",
          value = function() if FP.Layout then FP.Layout.ToggleMove() end end }
    entries[#entries + 1] = { text = "Hide tracker  |cff707c90(/ezgg tracker)|r",
          value = function() G.ToggleTracker() end }

    entries[#entries + 1] = { divider = true }
    entries[#entries + 1] = { text = "|cff33f29eAll settings & HUD options|r",
          value = function() if FP.UI and FP.UI.ToggleOptions then FP.UI.ToggleOptions() end end }
    entries[#entries + 1] = { text = "EZGG main menu",
          value = function() if FP.UI and FP.UI.ShowMenu then FP.UI.ShowMenu(tracker) end end }
    FP.UI.PickList(target, entries, function(fn) fn() end, opts)
end

local function questLogCount()
    local cur, maxQ = 0, 40
    local QL = C_QuestLog
    if QL and QL.GetNumQuestLogEntries then
        local ok, nEntries, nQuests = pcall(QL.GetNumQuestLogEntries)
        if ok then
            if type(nQuests) == "number" then
                cur = nQuests
            elseif type(nEntries) == "number" and QL.GetInfo then
                for i = 1, nEntries do
                    local okI, info = pcall(QL.GetInfo, i)
                    if okI and info and not info.isHeader and not info.isHidden and info.questID and info.questID > 0 then
                        cur = cur + 1
                    end
                end
            end
        end
    elseif GetNumQuestLogEntries then
        local ok, _, nQuests = pcall(GetNumQuestLogEntries)
        if ok and type(nQuests) == "number" then cur = nQuests end
    end
    if QL and QL.GetMaxNumQuestsCanAccept then
        local okM, m = pcall(QL.GetMaxNumQuestsCanAccept)
        if okM and type(m) == "number" and m > 0 then maxQ = m end
    end
    return cur, maxQ
end

G.QuestLogCount = questLogCount

local function questCountTag()
    local cur, maxQ = questLogCount()
    local col = "|cff9aa4b4"
    if cur >= maxQ then col = "|cffff5050"
    elseif cur >= maxQ - 3 then col = "|cffffd240" end
    return string.format("%s%d/%d|r", col, cur, maxQ), cur, maxQ
end

local function buildTracker()
    local T = FP.Theme
    tracker = CreateFrame("Frame", "EZGGGoalTracker", UIParent)
    tracker:SetSize(240, 60)
    tracker:SetFrameStrata("MEDIUM")
    tracker:SetClampedToScreen(true)
    tracker:SetMovable(true)
    tracker:SetResizable(true)
    if tracker.SetResizeBounds then
        tracker:SetResizeBounds(TRACKER_MIN_W, TRACKER_MIN_H, TRACKER_MAX_W, TRACKER_MAX_H)
    elseif tracker.SetMinResize then
        tracker:SetMinResize(TRACKER_MIN_W, TRACKER_MIN_H)
        tracker:SetMaxResize(TRACKER_MAX_W, TRACKER_MAX_H)
    end
    tracker:EnableMouse(true)
    tracker:EnableMouseWheel(true)
    tracker:RegisterForDrag("LeftButton")
    if T then
        T.Backdrop(tracker, T.C.HUD_BG, T.C.BORDER_MED, T.C.ACCENT)
    else
        local bg = tracker:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0, 0, 0, 0.55)
    end

    -- Slim header bar with vector collapse (-/+) and options (3-bar) icon buttons.
    local hdr = CreateFrame("Button", nil, tracker)
    hdr:SetPoint("TOPLEFT", 1, -3)
    hdr:SetPoint("TOPRIGHT", -1, -3)
    hdr:SetHeight(TRACKER_HEADER_H)
    hdr:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    hdr:RegisterForDrag("LeftButton")
    local hbg = hdr:CreateTexture(nil, "BACKGROUND")
    hbg:SetAllPoints()
    hbg:SetColorTexture(0.08, 0.10, 0.14, 0.72)
    tracker.hdrBg = hbg
    local hdiv = T and T.Divider(hdr) or hdr:CreateTexture(nil, "ARTWORK")
    if not T then hdiv:SetHeight(1); hdiv:SetColorTexture(1, 1, 1, 0.08) end
    hdiv:SetPoint("BOTTOMLEFT"); hdiv:SetPoint("BOTTOMRIGHT")
    tracker.hdrDiv = hdiv

    -- Clickable 1-click EZGG Hub logo button on the top-left of the tracker header!
    local hubBtn = CreateFrame("Button", nil, hdr)
    hubBtn:SetSize(21, 21)
    hubBtn:SetPoint("LEFT", 4, 0)
    hubBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local hLogo = hubBtn:CreateTexture(nil, "ARTWORK")
    hLogo:SetAllPoints()
    local logoTex = T and T.ICON and (T.ICON.LOGO_SM or T.ICON.LOGO)
    if logoTex then
        hLogo:SetTexture(logoTex)
        hLogo:SetTexCoord(0, 1, 0, 1)
    else
        hLogo:SetColorTexture(0.20, 0.95, 0.62, 0.90)
    end
    local hGlow = hubBtn:CreateTexture(nil, "HIGHLIGHT")
    hGlow:SetAllPoints()
    if logoTex then
        hGlow:SetTexture(logoTex)
        if hGlow.SetBlendMode then hGlow:SetBlendMode("ADD") end
        if hGlow.SetAlpha then hGlow:SetAlpha(0.35) end
    else
        hGlow:SetColorTexture(0.20, 0.95, 0.62, 0.25)
    end
    hubBtn:SetScript("OnClick", function(self, btn)
        if btn == "RightButton" and FP.UI and FP.UI.ShowMenu then
            FP.UI.ShowMenu(self)
        elseif FP.UI and FP.UI.ToggleHub then
            FP.UI.ToggleHub()
        elseif FP.UI and FP.UI.ToggleOptions then
            FP.UI.ToggleOptions()
        end
    end)
    hubBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Open EZGG Hub", 0.2, 0.95, 0.62)
        GameTooltip:AddLine("Left-click: Open EZGG Hub (Dungeons · Raids · Attunements · Secrets · Crafting · Market · Gear · Tweaks · Settings)", 0.88, 0.91, 0.96, true)
        GameTooltip:AddLine(FP.Theme.FormatHint("Right-click: Quick jump menu"), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    hubBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    tracker.hubBtn = hubBtn

    local hTitle = hdr:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    hTitle:SetPoint("LEFT", hubBtn, "RIGHT", 5, 0)
    hTitle:SetPoint("RIGHT", -46, 0)
    hTitle:SetJustifyH("LEFT")
    hTitle:SetWordWrap(false)
    tracker.hdrTitle = hTitle

    hdr:SetScript("OnDragStart", function()
        if not (FP.db.counter and FP.db.counter.locked) then
            tracker._hdrDragging = true
            hideItemButtonsDuringDrag()
            tracker:StartMoving()
        end
    end)
    hdr:SetScript("OnDragStop", function()
        if not tracker._hdrDragging then return end
        tracker._hdrDragging = nil
        tracker._dragAt = GetTime and GetTime() or 0
        tracker:StopMovingOrSizing()
        saveTrackerTopLeft()
    end)
    hdr:SetScript("OnClick", function(self, btn)
        if tracker._dragAt and GetTime and (GetTime() - tracker._dragAt) < 0.2 then return end
        if btn == "RightButton" then
            showTrackerOptions(self)
        else
            toggleTrackerCollapsed()
        end
    end)
    hdr:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        local _, curQ, maxQ = questCountTag()
        GameTooltip:AddLine(string.format("EZGG: tracker  (%d/%d quests)", curQ, maxQ), 0.2, 0.95, 0.62)
        if FP.db.tracker and FP.db.tracker.collapsed then
            GameTooltip:AddLine("Left-click: expand  ·  Right-click: options  ·  Drag: move.", 0.85, 0.88, 0.94, true)
        else
            GameTooltip:AddLine("Left-click: shrink to 1 row  ·  Right-click: options  ·  Drag: move.", 0.85, 0.88, 0.94, true)
        end
        GameTooltip:Show()
    end)
    hdr:SetScript("OnLeave", function() GameTooltip:Hide() end)
    tracker.hdr = hdr

    -- Vector 3-bar options button (compact 14x14 top-right).
    local menuBtn = CreateFrame("Button", nil, hdr)
    menuBtn:SetSize(14, 14)
    menuBtn:SetPoint("RIGHT", -4, 0)
    menuBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local mBars = {}
    for idx, oy in ipairs({ 3, 0, -3 }) do
        local bar = menuBtn:CreateTexture(nil, "ARTWORK")
        bar:SetSize(8, 1)
        bar:SetPoint("CENTER", 0, oy)
        bar:SetColorTexture(0.66, 0.72, 0.82, 0.85)
        mBars[idx] = bar
    end
    menuBtn:SetScript("OnEnter", function(self)
        for _, b in ipairs(mBars) do b:SetColorTexture(0.20, 0.95, 0.62, 1) end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Tracker options & menu", 1, 1, 1)
        GameTooltip:AddLine("Left-click: tracker options (collapse, auto-size, lock, hide).\nRight-click: main EZGG menu.", 0.75, 0.80, 0.88, true)
        GameTooltip:Show()
    end)
    menuBtn:SetScript("OnLeave", function()
        for _, b in ipairs(mBars) do b:SetColorTexture(0.66, 0.72, 0.82, 0.85) end
        GameTooltip:Hide()
    end)
    menuBtn:SetScript("OnClick", function(self, btn)
        if btn == "RightButton" and FP.UI and FP.UI.ShowMenu then
            FP.UI.ShowMenu(tracker)
        else
            showTrackerOptions(self)
        end
    end)
    tracker.menuBtn = menuBtn

    -- Vector collapse/expand (- / +) button (compact 14x14 right next to menu).
    local minBtn = CreateFrame("Button", nil, hdr)
    minBtn:SetSize(14, 14)
    minBtn:SetPoint("RIGHT", menuBtn, "LEFT", -2, 0)
    minBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local minH = minBtn:CreateTexture(nil, "ARTWORK")
    minH:SetSize(7, 2)
    minH:SetPoint("CENTER", 0, 0)
    minH:SetColorTexture(0.66, 0.72, 0.82, 0.90)
    local minV = minBtn:CreateTexture(nil, "ARTWORK")
    minV:SetSize(2, 7)
    minV:SetPoint("CENTER", 0, 0)
    minV:SetColorTexture(0.66, 0.72, 0.82, 0.90)
    minV:Hide()
    tracker.minH, tracker.minV = minH, minV
    minBtn:SetScript("OnEnter", function(self)
        minH:SetColorTexture(0.20, 0.95, 0.62, 1)
        minV:SetColorTexture(0.20, 0.95, 0.62, 1)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        local col = FP.db.tracker and FP.db.tracker.collapsed
        GameTooltip:AddLine(col and "Expand tracker" or "Shrink tracker to 1 row", 1, 1, 1)
        GameTooltip:AddLine("Left-click: toggle compact bar (keeps everything pinned).\nRight-click: tracker options.", 0.75, 0.80, 0.88, true)
        GameTooltip:Show()
    end)
    minBtn:SetScript("OnLeave", function()
        minH:SetColorTexture(0.66, 0.72, 0.82, 0.90)
        minV:SetColorTexture(0.66, 0.72, 0.82, 0.90)
        GameTooltip:Hide()
    end)
    minBtn:SetScript("OnClick", function(self, btn)
        if btn == "RightButton" then showTrackerOptions(self) else toggleTrackerCollapsed() end
    end)
    tracker.minBtn = minBtn

    -- Scroll viewport + content container (mouse-wheel + slim right-edge thumb).
    local scroll = CreateFrame("ScrollFrame", nil, tracker)
    scroll:SetPoint("TOPLEFT", 4, -(TRACKER_HEADER_H + 5))
    scroll:SetPoint("BOTTOMRIGHT", -12, 8)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(220, 1)
    scroll:SetScrollChild(content)
    tracker.scroll = scroll
    tracker.content = content
    tracker.rows = {}

    -- Slim scrollbar track & draggable thumb (hidden unless content overflows).
    local sbTrack = CreateFrame("Frame", nil, tracker)
    sbTrack:SetPoint("TOPRIGHT", -4, -(TRACKER_HEADER_H + 6))
    sbTrack:SetPoint("BOTTOMRIGHT", -4, 15)
    sbTrack:SetWidth(5)
    local trackBg = sbTrack:CreateTexture(nil, "BACKGROUND")
    trackBg:SetAllPoints()
    trackBg:SetColorTexture(1, 1, 1, 0.06)
    sbTrack:Hide()
    tracker.sbTrack = sbTrack

    local sbThumb = CreateFrame("Button", nil, sbTrack)
    sbThumb:SetWidth(5)
    sbThumb:SetHeight(24)
    local thumbTex = sbThumb:CreateTexture(nil, "ARTWORK")
    thumbTex:SetAllPoints()
    thumbTex:SetColorTexture(0.62, 0.68, 0.78, 0.55)
    sbThumb:SetScript("OnEnter", function() thumbTex:SetColorTexture(0.20, 0.95, 0.62, 0.85) end)
    sbThumb:SetScript("OnLeave", function()
        if not sbThumb._dragging then thumbTex:SetColorTexture(0.62, 0.68, 0.78, 0.55) end
    end)
    sbThumb:SetScript("OnMouseDown", function(self, btn)
        if btn ~= "LeftButton" then return end
        self._dragging = true
        self._startY = select(2, GetCursorPosition()) / (self:GetEffectiveScale() or 1)
        self._startScroll = scroll:GetVerticalScroll() or 0
        thumbTex:SetColorTexture(0.20, 0.95, 0.62, 1.0)
        self:SetScript("OnUpdate", function(s)
            if not s._dragging then return end
            local viewH = scroll:GetHeight() or 1
            local maxS = math.max(0, (tracker._contentH or 0) - viewH)
            local trackH = math.max(sbTrack:GetHeight() or viewH, 1)
            local travel = math.max(1, trackH - s:GetHeight())
            local curY = select(2, GetCursorPosition()) / (s:GetEffectiveScale() or 1)
            local dy = s._startY - curY
            local target = math.min(maxS, math.max(0, s._startScroll + (dy / travel) * maxS))
            scroll:SetVerticalScroll(target)
            updateScrollbar()
            if syncItemButtons then syncItemButtons() end
        end)
    end)
    sbThumb:SetScript("OnMouseUp", function(self)
        self._dragging = false
        self:SetScript("OnUpdate", nil)
        thumbTex:SetColorTexture(0.62, 0.68, 0.78, 0.55)
    end)
    tracker.sbThumb = sbThumb

    -- Bottom-right resize grip (drag to resize, right-click to reset to auto-size).
    local grip = CreateFrame("Button", nil, tracker)
    grip:SetSize(14, 14)
    grip:SetPoint("BOTTOMRIGHT", -1, 1)
    grip:SetFrameLevel(tracker:GetFrameLevel() + 5)
    grip:RegisterForClicks("RightButtonUp")
    local gripBars = {}
    for idx, spec in ipairs({ { -3, 3, 2, 2 }, { -6, 3, 2, 2 }, { -3, 6, 2, 2 }, { -9, 3, 2, 2 }, { -6, 6, 2, 2 }, { -3, 9, 2, 2 } }) do
        local dot = grip:CreateTexture(nil, "OVERLAY")
        dot:SetSize(spec[3], spec[4])
        dot:SetPoint("BOTTOMRIGHT", spec[1], spec[2])
        dot:SetColorTexture(0.62, 0.68, 0.78, 0.45)
        gripBars[idx] = dot
    end
    local function setGripColor(r, g, b, a)
        for _, dot in ipairs(gripBars) do dot:SetColorTexture(r, g, b, a) end
    end
    grip:SetScript("OnEnter", function(self)
        setGripColor(0.20, 0.95, 0.62, 0.95)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Resize tracker", 1, 1, 1)
        GameTooltip:AddLine("Drag to resize. Right-click to snap back to auto-size.", 0.75, 0.80, 0.88, true)
        GameTooltip:Show()
    end)
    grip:SetScript("OnLeave", function()
        if not tracker._resizing then setGripColor(0.62, 0.68, 0.78, 0.45) end
        GameTooltip:Hide()
    end)
    grip:SetScript("OnMouseDown", function(_, btn)
        if btn ~= "LeftButton" then return end
        if FP.db.counter and FP.db.counter.locked then return end
        tracker._resizing = true
        tracker:StartSizing("BOTTOMRIGHT")
    end)
    grip:SetScript("OnMouseUp", function(_, btn)
        if btn == "LeftButton" and tracker._resizing then
            tracker._resizing = false
            tracker:StopMovingOrSizing()
            setGripColor(0.62, 0.68, 0.78, 0.45)
            FP.db.tracker = FP.db.tracker or {}
            FP.db.tracker.size = {
                math.floor(tracker:GetWidth() + 0.5),
                math.floor(tracker:GetHeight() + 0.5),
            }
            saveTrackerTopLeft()
            if layoutTracker then layoutTracker() end
        elseif btn == "RightButton" then
            FP.db.tracker = FP.db.tracker or {}
            FP.db.tracker.size = nil
            if layoutTracker then layoutTracker() end
        end
    end)
    tracker.grip = grip

    tracker:SetScript("OnMouseWheel", function(_, delta) scrollTrackerBy(delta) end)
    tracker:SetScript("OnSizeChanged", function()
        if not tracker._layingOut and tracker._out and layoutTracker then layoutTracker() end
    end)
    tracker:SetScript("OnDragStart", function(self)
        if not (FP.db.counter and FP.db.counter.locked) then
            self._dragging = true
            hideItemButtonsDuringDrag()
            self:StartMoving()
        end
    end)
    tracker:SetScript("OnDragStop", function(self)
        if not self._dragging then return end
        self._dragging = nil
        self._dragAt = GetTime and GetTime() or 0
        self:StopMovingOrSizing()
        saveTrackerTopLeft()
    end)
    tracker:SetScript("OnHide", function()
        if syncItemButtons then syncItemButtons() end
    end)
    placeTracker()
end

local RAIL_COLORS = {
    done   = { 0.20, 0.95, 0.62, 0.92 }, -- emerald: turn in / ready / upgrade ready
    active = { 1.00, 0.82, 0.20, 0.88 }, -- gold: in log / need base piece
    inside = { 0.42, 0.69, 1.00, 0.88 }, -- blue: inside dungeon
    prereq = { 0.72, 0.58, 1.00, 0.88 }, -- lavender: prerequisite step
    ready  = { 0.78, 0.84, 0.92, 0.62 }, -- slate-white: get now / need
    failed = { 0.96, 0.30, 0.30, 0.95 }, -- crimson: failed quest
}

-- Quest-item buttons are parented & anchored to UIParent (never to tracker or tracker.content)
-- so WoW's combat protection never propagates onto the tracker — moving, resizing, scrolling,
-- collapsing/expanding sections, and live kill-count updates all work freely during combat!
local function ensureRowItemButton(r)
    if r.item or (InCombatLockdown and InCombatLockdown()) then return r.item end
    local T = FP.Theme
    local ib = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
    ib:SetSize(22, 22)
    ib:SetFrameStrata("MEDIUM")
    ib:RegisterForClicks("AnyUp", "AnyDown")
    if T then T.Backdrop(ib, T.C.INPUT_BG, T.C.ACCENT_BORDER) end
    ib.icon = ib:CreateTexture(nil, "ARTWORK")
    ib.icon:SetPoint("TOPLEFT", 2, -2)
    ib.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    ib.icon:SetTexCoord(0.09, 0.91, 0.09, 0.91)
    ib.hl = ib:CreateTexture(nil, "HIGHLIGHT")
    ib.hl:SetPoint("TOPLEFT", 1, -1)
    ib.hl:SetPoint("BOTTOMRIGHT", -1, 1)
    ib.hl:SetColorTexture(0.20, 0.95, 0.62, 0.22)
    ib.cd = CreateFrame("Cooldown", nil, ib, "CooldownFrameTemplate")
    ib.cd:SetAllPoints(ib.icon)
    ib.count = ib:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    ib.count:SetPoint("BOTTOMRIGHT", -1, 1)
    ib:EnableMouseWheel(true)
    ib:SetScript("OnMouseWheel", function(_, delta) scrollTrackerBy(delta) end)
    ib:SetScript("OnEnter", function(self)
        if T and T.SetBorderColor then T.SetBorderColor(self, T.C.ACCENT) end
        if not self.itemID then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        if GameTooltip.SetItemByID then GameTooltip:SetItemByID(self.itemID) end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Click to use quest item.", 0.2, 0.95, 0.62)
        GameTooltip:Show()
    end)
    ib:SetScript("OnLeave", function(self)
        if T and T.SetBorderColor then T.SetBorderColor(self, T.C.ACCENT_BORDER) end
        GameTooltip:Hide()
    end)
    ib:Hide()
    r.item = ib
    return ib
end

-- One text line per row, with an optional click target, Craft button, item button, and X button.
local function trackerRow(i)
    local r = tracker.rows[i]
    if r then
        ensureRowItemButton(r)
        return r
    end
    local T = FP.Theme
    local parent = tracker.content
    r = {}
    r.hit = CreateFrame("Button", nil, parent)
    r.hit:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.hit:RegisterForDrag("LeftButton")
    r.hit:EnableMouseWheel(true)
    r.hit:SetScript("OnMouseWheel", function(_, delta) scrollTrackerBy(delta) end)
    r.hit:SetScript("OnDragStart", function()
        if not (FP.db.counter and FP.db.counter.locked) then
            tracker._rowDragging = true
            hideItemButtonsDuringDrag()
            tracker:StartMoving()
        end
    end)
    r.hit:SetScript("OnDragStop", function()
        if not tracker._rowDragging then return end
        tracker._rowDragging = nil
        tracker._dragAt = GetTime and GetTime() or 0
        tracker:StopMovingOrSizing()
        saveTrackerTopLeft()
    end)
    -- Tinted section header band + left emerald accent + thin progress bar.
    r.secBg = r.hit:CreateTexture(nil, "BACKGROUND")
    r.secBg:SetAllPoints()
    r.secBg:SetColorTexture(0.11, 0.16, 0.22, 0.80)
    r.secBg:Hide()

    r.secTop = r.hit:CreateTexture(nil, "ARTWORK")
    r.secTop:SetPoint("TOPLEFT"); r.secTop:SetPoint("TOPRIGHT"); r.secTop:SetHeight(1)
    r.secTop:SetColorTexture(1, 1, 1, 0.08)
    r.secTop:Hide()

    r.secAccent = r.hit:CreateTexture(nil, "ARTWORK")
    r.secAccent:SetPoint("TOPLEFT", 0, 0)
    r.secAccent:SetPoint("BOTTOMLEFT", 0, 0)
    r.secAccent:SetWidth(2)
    r.secAccent:SetColorTexture(0.20, 0.95, 0.62, 0.90)
    r.secAccent:Hide()

    -- Fade the current zone and turn-ins into the background. Reuse the
    -- same band when scrolling a row between sections.
    if T and T.MEDIA and T.MEDIA.ROW_ACTIVE then
        r.focusBand = r.hit:CreateTexture(nil, "BORDER")
        r.focusBand:SetAllPoints()
        r.focusBand:SetTexture(T.MEDIA.ROW_ACTIVE)
        r.focusBand:Hide()
    end

    -- Crisp native WoW chevron collapse indicator on collapsible section headers.
    if T and T.Chevron then
        r.secChevron = T.Chevron(r.hit, 12)
        r.secChevron.bright = true
        r.secChevron:SetPoint("LEFT", 4, 0)
        r.secChevron:Hide()
    end

    r.progBg = r.hit:CreateTexture(nil, "ARTWORK")
    r.progBg:SetPoint("BOTTOMLEFT", 2, 0)
    r.progBg:SetPoint("BOTTOMRIGHT", 0, 0)
    r.progBg:SetHeight(2)
    r.progBg:SetColorTexture(1, 1, 1, 0.08)
    r.progBg:Hide()

    r.progFill = r.hit:CreateTexture(nil, "OVERLAY")
    r.progFill:SetPoint("BOTTOMLEFT", 2, 0)
    r.progFill:SetHeight(2)
    r.progFill:SetColorTexture(0.20, 0.95, 0.62, 0.88)
    r.progFill:Hide()

    -- Thin 2px colored left status rail for quest / set / material rows.
    r.rail = r.hit:CreateTexture(nil, "ARTWORK")
    r.rail:SetPoint("TOPLEFT", 4, -2)
    r.rail:SetPoint("BOTTOMLEFT", 4, 2)
    r.rail:SetWidth(2)
    r.rail:Hide()

    r.hl = r.hit:CreateTexture(nil, "HIGHLIGHT")
    r.hl:SetAllPoints()
    r.hl:SetColorTexture(0.20, 0.95, 0.62, 0.12)
    r.hit:SetScript("OnClick", function(self, btn)
        if tracker._dragAt and GetTime and (GetTime() - tracker._dragAt) < 0.2 then return end
        if btn == "RightButton" then
            if self.onRightClick then self.onRightClick(self) end
        else
            if self.questID and IsShiftKeyDown and IsShiftKeyDown() and linkQuestInChat then
                linkQuestInChat(self.questID, self.tip)
                return
            elseif self.questID and IsControlKeyDown and IsControlKeyDown() and openQuestInLog then
                local logIdx
                if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then
                    local ok, idx = pcall(C_QuestLog.GetLogIndexForQuestID, self.questID)
                    if ok then logIdx = idx end
                elseif GetQuestLogIndexByID then
                    logIdx = GetQuestLogIndexByID(self.questID)
                end
                openQuestInLog(logIdx, self.questID, self.questNav, self.questTitle)
                return
            end
            if self.onClick then self.onClick() end
        end
    end)
    r.hit:SetScript("OnEnter", function(self)
        if r.x and r.x:IsShown() then r.x:SetAlpha(0.92) end
        if r.secChevron and r.secChevron:IsShown() and r.secChevron.SetVertexColor then
            r.secChevron:SetVertexColor(0.20, 0.95, 0.62, 1)
        end
        if self.itemID and GameTooltip.SetItemByID then
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetItemByID(self.itemID)
            if self.tipBody then
                GameTooltip:AddLine(" ")
                addTipBody(GameTooltip, self.tipBody, 0.86, 0.90, 0.96)
            end
            GameTooltip:Show()
        elseif self.tip then
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:AddLine(self.tip, 1, 1, 1)
            if self.tipBody then addTipBody(GameTooltip, self.tipBody, 0.86, 0.90, 0.96) end
            GameTooltip:Show()
        end
    end)
    r.hit:SetScript("OnLeave", function(self)
        if r.x and r.x:IsShown() and not r.x._hover then r.x:SetAlpha(0.28) end
        if r.secChevron and r.secChevron:IsShown() then
            r.secChevron:SetExpanded(not self.secCollapsed)
        end
        GameTooltip:Hide()
    end)

    r.text = r.hit:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.text:SetJustifyH("LEFT")
    r.text:SetWordWrap(true)
    r.text:SetShadowOffset(1, -1)
    r.text:SetShadowColor(0, 0, 0, 0.92)
    r.sub = r.hit:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    r.sub:SetJustifyH("LEFT")
    r.sub:SetWordWrap(true)
    r.sub:SetShadowOffset(1, -1)
    r.sub:SetShadowColor(0, 0, 0, 0.90)
    r.sub:Hide()
    if T then
        r.btn = T.Button(parent, 58, 16, "", { small = true, primary = true })
    else
        r.btn = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        r.btn:SetSize(58, 16)
        r.btn:SetNormalFontObject("GameFontNormalSmall")
        r.btn:SetHighlightFontObject("GameFontHighlightSmall")
    end
    r.btn:EnableMouseWheel(true)
    r.btn:SetScript("OnMouseWheel", function(_, delta) scrollTrackerBy(delta) end)
    r.btn:SetScript("OnClick", function(self) if self.fn then self.fn() end end)
    r.btn:SetScript("OnEnter", function(self)
        showSplitTip(self, self.tip)
        -- Profession not open: the first click opens it safely (see C.CoverWithOpener).
        if self.prof then C.CoverWithOpener(self, self.prof, " to make " .. (self.craftName or "it")) end
    end)
    r.btn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Sleek frameless hover-revealed 16x16 "x" button (quiet until hovered).
    r.x = CreateFrame("Button", nil, parent)
    r.x:SetSize(16, 16)
    r.x:SetFrameLevel(r.hit:GetFrameLevel() + 3)
    local xhl = r.x:CreateTexture(nil, "HIGHLIGHT")
    xhl:SetAllPoints()
    xhl:SetColorTexture(0.95, 0.25, 0.25, 0.35)
    local xfs = r.x:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    xfs:SetPoint("CENTER", 0, 1)
    xfs:SetText("|cffb0b6c4x|r")
    r.x._label = xfs
    r.x:EnableMouseWheel(true)
    r.x:SetScript("OnMouseWheel", function(_, delta) scrollTrackerBy(delta) end)
    r.x:SetScript("OnClick", function(self) if self.fn then self.fn() end end)
    r.x:SetScript("OnEnter", function(self)
        self._hover = true
        self:SetAlpha(1)
        self._label:SetText("|cffffffffx|r")
        showSplitTip(self, self.tip)
    end)
    r.x:SetScript("OnLeave", function(self)
        self._hover = false
        self._label:SetText("|cffb0b6c4x|r")
        self:SetAlpha(0.28)
        GameTooltip:Hide()
    end)

    ensureRowItemButton(r)

    tracker.rows[i] = r
    return r
end

local function updateItemCooldown(ib)
    if not (ib and ib.itemID and ib.cd) then return end
    local getCD = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
    if not getCD then return end
    local ok, start, dur, enable = pcall(getCD, ib.itemID)
    if ok and start and dur and dur > 0 and enable ~= 0 then
        -- Multi-day cooldowns started before the PC booted come back ~49.7 days ahead
        -- (32-bit wrap): without this the swipe reads "51 days" (Refined Deeprock Salt).
        local unwrap = FP.Crafting and FP.Crafting.UnwrapCooldownStart
        if unwrap then start = unwrap(start) end
        ib.cd:SetCooldown(start, dur)
    elseif ib.cd.Clear then
        ib.cd:Clear()
    end
end

local function refreshTrackerCooldowns()
    if not (tracker and tracker.rows and tracker:IsShown()) then return end
    for _, r in ipairs(tracker.rows) do
        if r.item and r.item:IsShown() and r.item.itemID then
            updateItemCooldown(r.item)
        end
    end
end

hideItemButtonsDuringDrag = function()
    if not (tracker and tracker.rows) then return end
    local inCombat = InCombatLockdown and InCombatLockdown()
    for _, r in ipairs(tracker.rows) do
        if r.item then
            if inCombat then
                r.item:SetAlpha(0)
                pendingCombatTracker = true
            else
                r.item:Hide()
            end
        end
    end
end

-- Where a row's quest-item button belongs: itemID, right x and top y (UIParent BOTTOMLEFT
-- space). nil when the row has no item; nil, true when it has one but is scrolled out of view.
local function itemButtonSpot(r, visible, sTop, sBot, cRight)
    local itemID = visible and r.hit and r.hit:IsShown() and r._useItemID
    local rTop = itemID and r.hit:GetTop()
    local rH = itemID and (r.hit:GetHeight() or 22) or 0
    if not (itemID and cRight and rTop and sTop and sBot) then return nil end
    local yTop = r._useIsSec and (rTop - math.floor((rH - 22) / 2)) or rTop
    local yBot = yTop - 22
    if yTop <= sTop + 3 and yBot >= sBot - 3 then
        return itemID, cRight + (r._useXOff or -2), yTop
    end
    return nil, true
end

local function trackerViewport()
    local collapsed = FP.db.tracker and FP.db.tracker.collapsed and true or false
    local visible = tracker:IsShown() and not collapsed and tracker.scroll and tracker.scroll:IsShown()
    local sTop = visible and tracker.scroll:GetTop()
    local sBot = visible and tracker.scroll:GetBottom()
    local cRight = visible and tracker.content and tracker.content:GetRight()
    return visible, sTop, sBot, cRight
end

syncItemButtons = function(fadeInCombat)
    if not (tracker and tracker.rows) then return end
    if InCombatLockdown and InCombatLockdown() then
        -- Secure buttons can't be moved, shown or hidden in combat; alpha is allowed.
        -- fadeInCombat (scrolling/collapsing mid-fight): fade every one. Otherwise (layout,
        -- tracker hidden) fade each button that is no longer exactly where its row wants it,
        -- and un-fade one whose row lines up with it again. The rest waits for combat to end.
        pendingCombatTracker = true
        local visible, sTop, sBot, cRight = trackerViewport()
        for _, r in ipairs(tracker.rows) do
            local ib = r.item
            if ib and ib:IsShown() then
                local keep = false
                if not fadeInCombat then
                    local itemID, x, y = itemButtonSpot(r, visible, sTop, sBot, cRight)
                    keep = itemID ~= nil and itemID == ib.itemID and x == ib._spotX and y == ib._spotY
                end
                ib:SetAlpha(keep and 1 or 0)
            end
        end
        return
    end
    local visible, sTop, sBot, cRight = trackerViewport()
    if visible and (not sTop or not cRight) then
        if C_Timer and C_Timer.After then C_Timer.After(0, syncItemButtons) end
        return
    end
    local tScale = tracker:GetScale() or 1
    local tLevel = (tracker:GetFrameLevel() or 1) + 12

    for _, r in ipairs(tracker.rows) do
        local ib = r.item
        if ib then
            local itemID, xRight, yTop = itemButtonSpot(r, visible, sTop, sBot, cRight)
            local offscreen = (itemID == nil) and xRight
            if itemID then
                ib:SetScale(tScale)
                ib:SetFrameLevel(tLevel)
                ib:SetAlpha(1)
                ib.itemID = itemID
                ib:SetAttribute("type", "item")
                ib:SetAttribute("item", "item:" .. itemID)
                local iconTex = (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(itemID))
                    or (GetItemIcon and GetItemIcon(itemID))
                    or "Interface\\Icons\\INV_Misc_QuestionMark"
                ib.icon:SetTexture(iconTex)
                local cnt = (C_Item and C_Item.GetItemCount and tonumber((select(2, pcall(C_Item.GetItemCount, itemID, false, false, false)))))
                    or (GetItemCount and GetItemCount(itemID, false)) or 0
                ib.count:SetText(cnt > 1 and tostring(cnt) or "")
                ib:ClearAllPoints()
                ib:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", xRight, yTop)
                ib._spotX, ib._spotY = xRight, yTop
                ib:Show()
                updateItemCooldown(ib)
            else
                if not offscreen then ib.itemID = nil end
                ib._spotX, ib._spotY = nil, nil
                ib:Hide()
            end
        end
    end
end

local function accentHex()
    return (FP.Theme and FP.Theme.AccentHex and FP.Theme.AccentHex()) or "|cff33f29e"
end

local function accentRGB()
    return (FP.Theme and FP.Theme.AccentRGB and FP.Theme.AccentRGB()) or { 0.20, 0.95, 0.62, 1 }
end

local function isWarcraftSkin()
    return FP.Theme and FP.Theme.WindowSkin and FP.Theme.WindowSkin() == "warcraft"
end

layoutTracker = function()
    if not (tracker and tracker._out) then return end
    local out = tracker._out
    tracker._layingOut = true

    local customSize = FP.db.tracker and FP.db.tracker.size
    local collapsed = FP.db.tracker and FP.db.tracker.collapsed and true or false
    local locked = FP.db.counter and FP.db.counter.locked

    -- Update header title + minus/plus icon + HUD style.
    local hudStyle = (FP.db and FP.db.hudStyle) or "glass"
    local isMinimal = hudStyle == "minimal"
    local isSolid = hudStyle == "solid"
    local obsidian = not isMinimal and trackerOption("forgedTracker", true)
    if FP.Theme and FP.Theme.ApplyHUDStyle then
        FP.Theme.ApplyHUDStyle(tracker, hudStyle)
    end
    if obsidian and tracker._fpBg then
        tracker._fpBg:SetColorTexture(0.035, 0.045, 0.061, isSolid and 0.97 or 0.78)
    end
    if tracker.hdrBg then
        local isWow = isWarcraftSkin()
        if obsidian then
            tracker.hdrBg:SetColorTexture(0.065, 0.092, 0.108, 0.94)
        elseif isMinimal then
            tracker.hdrBg:SetColorTexture(0.04, 0.05, 0.08, collapsed and 0.45 or 0.0)
        elseif isSolid then
            if isWow then tracker.hdrBg:SetColorTexture(0.14, 0.11, 0.07, 0.96)
            else tracker.hdrBg:SetColorTexture(0.08, 0.10, 0.14, 0.96) end
        else
            if isWow then tracker.hdrBg:SetColorTexture(0.13, 0.10, 0.07, 0.80)
            else tracker.hdrBg:SetColorTexture(0.08, 0.10, 0.14, 0.72) end
        end
    end
    if tracker.minV then tracker.minV:SetShown(collapsed) end
    if tracker.hdrDiv then
        if obsidian then tracker.hdrDiv:SetColorTexture(0.97, 0.77, 0.39, 0.42)
        else tracker.hdrDiv:SetColorTexture(1, 1, 1, 0.08) end
        tracker.hdrDiv:SetShown(not collapsed and not isMinimal)
    end
    if tracker.hdrTitle then
        if FP.Theme and FP.Theme.ApplyHUDFont then
            FP.Theme.ApplyHUDFont(tracker.hdrTitle, "header")
        else
            tracker.hdrTitle:SetShadowOffset(1, -1)
            tracker.hdrTitle:SetShadowColor(0, 0, 0, 0.95)
        end
        local qTag = questCountTag()
        local acHex = accentHex()
        if collapsed then
            local summary = (out[1] and out[1].text) or (acHex .. "EZGG|r |cff8a909eTracker|r")
            tracker.hdrTitle:SetText(summary .. "  " .. qTag)
        else
            local title = obsidian and "|cfff3e5c8Tracker|r" or "|cff8a909eTracker|r"
            if focus then
                title = "|cfff3e5c8" .. focusLabels[focus.mode] .. "|r"
            end
            tracker.hdrTitle:SetText(acHex .. "EZGG|r " .. title .. "  " .. qTag)
        end
    end

    if collapsed then
        tracker.scroll:Hide()
        if tracker.sbTrack then tracker.sbTrack:Hide() end
        if tracker.grip then tracker.grip:Hide() end
        tracker:SetResizable(false)
        local frameW
        if customSize and customSize[1] then
            frameW = math.min(math.max(customSize[1], TRACKER_MIN_W), TRACKER_MAX_W)
        else
            local tw = tracker.hdrTitle and (tracker.hdrTitle:GetStringWidth() or 120) or 120
            frameW = math.min(math.max(tw + 76, TRACKER_MIN_W), TRACKER_AUTO_MAX_W)
        end
        tracker:SetSize(frameW, TRACKER_COLLAPSED_H)
        tracker._layingOut = false
        syncItemButtons(true)
        return
    end

    tracker.scroll:Show()
    tracker:SetResizable(true)
    if tracker.grip then tracker.grip:SetShown(not locked) end

    -- Decide frame width: while dragging use live width; if saved use saved; otherwise auto-fit up to TRACKER_AUTO_MAX_W.
    local anyButton, anyX, anyItem = false, false, false
    for _, line in ipairs(out) do
        if line.craft then anyButton = true end
        if line.remove then anyX = true end
        if line.useItem then anyItem = true end
    end
    local frameW
    if tracker._resizing then
        frameW = math.max(tracker:GetWidth(), TRACKER_MIN_W)
    elseif customSize and customSize[1] then
        frameW = math.min(math.max(customSize[1], TRACKER_MIN_W), TRACKER_MAX_W)
    else
        local naturalW = 0
        for i, line in ipairs(out) do
            local r = trackerRow(i)
            local indent = line.indent or 0
            local txt = line.text or ""
            if indent == 0 and txt:sub(1, 2) == "  " then
                indent = 10
                txt = txt:sub(3)
            end
            if FP.Theme and FP.Theme.ApplyHUDFont then
                FP.Theme.ApplyHUDFont(r.text, line.section and "section" or "row")
                FP.Theme.ApplyHUDFont(r.sub, "sub")
            else
                r.text:SetFontObject(line.section and "GameFontHighlight" or "GameFontHighlightSmall")
            end
            r.text:SetWidth(0)
            r.text:SetText(txt)
            local secExtra = (line.section and line.secCollapsible) and 8 or 0
            naturalW = math.max(naturalW, indent + secExtra + (r.text:GetStringWidth() or 0))
            if line.sub and line.sub ~= "" then
                r.sub:SetWidth(0)
                r.sub:SetText(line.sub)
                naturalW = math.max(naturalW, indent + 8 + (r.sub:GetStringWidth() or 0))
            end
        end
        local pad = 28 + (anyButton and 82 or anyX and 24 or 0)
        frameW = math.min(math.max(naturalW + pad, TRACKER_MIN_W), TRACKER_AUTO_MAX_W)
    end

    if focus and frameW < 275 and tracker.hdrTitle then
        tracker.hdrTitle:SetText(accentHex() .. "EZGG|r  " .. questCountTag())
    end
    local contentW = math.max(frameW - 18, 120)
    tracker.content:SetWidth(contentW)
    -- Keep a uniform right edge across every row so wrapped lines align cleanly.
    local baseRightPad = (anyItem and 28) or (anyX and 22) or 4

    local y = -5
    for i, line in ipairs(out) do
        local r = trackerRow(i)
        local isSec = line.section and true or false
        if isSec and i > 1 then y = y - (obsidian and 2 or 4) end

        local indent = line.indent or 0
        local txt = line.text or ""
        if indent == 0 and txt:sub(1, 2) == "  " then
            indent = 10
            txt = txt:sub(3)
        end
        local leftX = isSec and (line.secCollapsible and 16 or 8) or (line.rail and 11 or (4 + indent))
        if line.inWing then leftX = leftX + 8 end
        local rightPad = isSec and (20 + (line.craft and 62 or 0) + (line.useItem and 26 or 0)) or (baseRightPad + (line.craft and 62 or 0))
        local textW = math.max(contentW - leftX - rightPad, 80)
        local topPad = isSec and 4 or 1
        if line.focusCount then
            textW = math.max(80, contentW - leftX - 54)
            if not r.count then
                r.count = r.hit:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                r.count:SetPoint("RIGHT", r.hit, "RIGHT", -9, 0)
                r.count:SetJustifyH("RIGHT")
            end
            if FP.Theme and FP.Theme.ApplyHUDFont then FP.Theme.ApplyHUDFont(r.count, "sub") end
            r.count:SetText("|cffdcb879" .. line.focusCount .. "|r")
            r.count:Show()
        elseif r.count then
            r.count:Hide()
        end
        local primary = isSec and (line.focusPrimary or line.secIsCurZone)
        if obsidian and isSec and not primary then
            -- Desaturate headings only. Keep counts and objective states intact.
            txt = txt:gsub(accentHex(), "|cffece5d6", 1)
        end

        if FP.Theme and FP.Theme.ApplyHUDFont then
            FP.Theme.ApplyHUDFont(r.text, isSec and "section" or "row")
            FP.Theme.ApplyHUDFont(r.sub, "sub")
        else
            r.text:SetFontObject(isSec and "GameFontHighlight" or "GameFontHighlightSmall")
        end
        r.text:ClearAllPoints()
        r.text:SetPoint("TOPLEFT", r.hit, "TOPLEFT", leftX, -topPad)
        if line.compactTitle then
            -- Drop the optional hub and "here" tag before wrapping a long zone.
            r.text:SetWidth(0)
            r.text:SetText(txt)
            if r.text:GetStringWidth() > textW then
                txt = line.compactTitle
                if obsidian and not primary then txt = txt:gsub(accentHex(), "|cffece5d6", 1) end
            end
        end
        r.text:SetWidth(textW)
        r.text:SetText(txt)
        r.text:Show()

        local h = math.max(r.text:GetStringHeight() or (isSec and 14 or 12), isSec and 14 or 12)
        if line.sub and line.sub ~= "" then
            local subLeft = isSec and leftX or (line.rail and (leftX + 2) or (leftX + 8))
            local subW = math.max(contentW - subLeft - rightPad, 72)
            r.sub:ClearAllPoints()
            r.sub:SetPoint("TOPLEFT", r.hit, "TOPLEFT", subLeft, -(topPad + h + 2))
            r.sub:SetWidth(subW)
            r.sub:SetText(line.sub)
            r.sub:Show()
            h = h + 2 + math.max(r.sub:GetStringHeight() or 11, 11)
        else
            r.sub:Hide()
        end
        if isSec then
            local hasProg = line.progMax and line.progMax > 0
            h = math.max(h + topPad + (hasProg and 6 or 4), hasProg and 25 or 23)
        elseif line.useItem then
            h = math.max(h + 2, 24)
        elseif line.remove or line.craft then
            h = math.max(h + 2, 18)
        else
            h = h + 2
        end

        local hitW = isSec and contentW or math.max(contentW - rightPad, 84)
        r.hit:ClearAllPoints()
        r.hit:SetPoint("TOPLEFT", tracker.content, "TOPLEFT", 0, y)
        r.hit:SetSize(hitW, h)
        r.hit.onClick = line.onClick
        r.hit.onRightClick = line.onRightClick
        r.hit.secCollapsed = line.secCollapsed
        r.hit.questID = line.questID
        r.hit.questNav = line.questNav
        r.hit.questTitle = line.tip
        r.hit.tip = line.tip
        r.hit.tipBody = line.tipBody
        r.hit.itemID = line.itemID
        r.hit:EnableMouse((line.onClick or line.onRightClick or isSec) and true or false)
        r.hit:Show()

        -- Section header band, collapse indicator & progress bar
        if r.secBg then
            if isSec then
                if obsidian then
                    if primary then r.secBg:SetColorTexture(0.04, 0.19, 0.16, 0.72)
                    else r.secBg:SetColorTexture(0.18, 0.22, 0.27, line.focusGroup and 0.16 or 0.28) end
                elseif isMinimal then
                    r.secBg:SetColorTexture(0.04, 0.06, 0.09, 0.24)
                elseif isSolid then
                    r.secBg:SetColorTexture(0.11, 0.16, 0.22, 0.94)
                else
                    r.secBg:SetColorTexture(0.11, 0.16, 0.22, 0.80)
                end
                r.secBg:Show()
            else
                r.secBg:Hide()
            end
        end
        if r.focusBand then
            local turnIn = not isSec and line.questID and line.rail == "done"
            r.focusBand:SetAlpha(primary and 0.64 or 0.32)
            r.focusBand:SetShown(not isMinimal and (primary or turnIn) or false)
        end
        if r.secTop then
            if primary then
                r.secTop:SetColorTexture(1, 0.82, 0.42, 0.65)
            else
                r.secTop:SetColorTexture(1, 1, 1, 0.08)
            end
            r.secTop:SetShown(isSec and not isMinimal)
        end
        local ac = accentRGB()
        if r.secAccent then
            r.secAccent:SetColorTexture(ac[1], ac[2], ac[3], 0.92)
            r.secAccent:SetShown(isSec and (not obsidian or primary) or false)
        end
        if r.secChevron then
            if isSec and line.secCollapsible then
                r.secChevron:SetExpanded(not line.secCollapsed)
                r.secChevron:Show()
            else
                r.secChevron:Hide()
            end
        end
        if r.progBg and r.progFill then
            local thickness = obsidian and not primary and 1 or 2
            r.progBg:SetHeight(thickness)
            r.progFill:SetHeight(thickness)
            if isSec and line.progMax and line.progMax > 0 then
                local frac = math.max(0, math.min(1, (line.progCur or 0) / line.progMax))
                local barW = math.max(contentW - 2, 1)
                r.progBg:Show()
                if frac > 0 then
                    if frac == 1 and not isMinimal then
                        r.progFill:SetColorTexture(1, 0.82, 0.42, 0.95)
                    else
                        r.progFill:SetColorTexture(ac[1], ac[2], ac[3], 0.90)
                    end
                    r.progFill:SetWidth(math.max(2, math.floor(barW * frac + 0.5)))
                    r.progFill:Show()
                else
                    r.progFill:Hide()
                end
            else
                r.progBg:Hide()
                r.progFill:Hide()
            end
        end

        -- Colored 2px left status rail
        if r.rail then
            local rc = (not isSec) and line.rail and RAIL_COLORS[line.rail]
            if rc then
                r.rail:SetColorTexture(rc[1], rc[2], rc[3], rc[4])
                r.rail:Show()
            else
                r.rail:Hide()
            end
        end

        if line.remove then
            r.x:ClearAllPoints()
            local xOff = isSec and -3 or (anyItem and -5 or -2)
            local yOff = isSec and (y - math.floor((h - 16) / 2)) or y
            r.x:SetPoint("TOPRIGHT", tracker.content, "TOPRIGHT", xOff, yOff)
            r.x.fn, r.x.tip = line.remove, line.removeTip
            r.x:SetAlpha(r.x._hover and 1 or 0.28)
            r.x:Show()
        else
            r.x.fn = nil
            r.x:Hide()
        end
        if line.craft then
            r.btn:ClearAllPoints()
            r.btn:SetFrameLevel(r.hit:GetFrameLevel() + 3)
            r.btn:SetPoint("TOPRIGHT", tracker.content, "TOPRIGHT", line.remove and -22 or -2, isSec and (y - math.floor((h - 16) / 2)) or y)
            r.btn:SetText(line.craft.text)
            r.btn.fn, r.btn.tip, r.btn.prof, r.btn.craftName = line.craft.fn, line.craft.tip, line.craft.prof, line.craft.name
            r.btn:Show()
        else
            r.btn.fn, r.btn.prof = nil, nil
            r.btn:Hide()
        end
        r._useItemID = line.useItem or nil
        r._useIsSec = isSec
        r._useXOff = (isSec and line.remove) and -22 or -2
        y = y - h - (isSec and 5 or 4)
    end
    for i = #out + 1, #tracker.rows do
        tracker.rows[i].hit:Hide()
        tracker.rows[i].text:Hide()
        tracker.rows[i].sub:Hide()
        tracker.rows[i].btn:Hide()
        tracker.rows[i].x:Hide()
        tracker.rows[i]._useItemID = nil
        if tracker.rows[i].secBg then tracker.rows[i].secBg:Hide() end
        if tracker.rows[i].secTop then tracker.rows[i].secTop:Hide() end
        if tracker.rows[i].secAccent then tracker.rows[i].secAccent:Hide() end
        if tracker.rows[i].secMinus then tracker.rows[i].secMinus:Hide() end
        if tracker.rows[i].secPlus then tracker.rows[i].secPlus:Hide() end
        if tracker.rows[i].progBg then tracker.rows[i].progBg:Hide() end
        if tracker.rows[i].progFill then tracker.rows[i].progFill:Hide() end
        if tracker.rows[i].rail then tracker.rows[i].rail:Hide() end
    end

    local contentH = math.max(-y + 4, 1)
    tracker._contentH = contentH
    tracker.content:SetHeight(contentH)

    if not tracker._resizing then
        local frameH
        if customSize and customSize[2] then
            frameH = math.min(math.max(customSize[2], TRACKER_MIN_H), TRACKER_MAX_H)
        else
            frameH = math.min(math.max(contentH + TRACKER_HEADER_H + 16, TRACKER_MIN_H), TRACKER_AUTO_MAX_H)
        end
        if focus then
            -- Keep the saved height as a ceiling, without leaving an empty panel.
            frameH = math.min(frameH, math.max(TRACKER_MIN_H, contentH + TRACKER_HEADER_H + 16))
        end
        tracker:SetSize(frameW, frameH)
    end

    if tracker._restoreScroll then
        tracker.scroll:SetVerticalScroll(tracker._restoreScroll)
        tracker._restoreScroll = nil
    end
    tracker._layingOut = false
    updateScrollbar()
    syncItemButtons()
end

-- A Craft button for the tracker, only when your bags allow at least one craft.
local function trackerCraft(profID, recipeID, crafts, name)
    if crafts <= 0 or not C.IsLearned(profID, recipeID) then return nil end
    local can = G.CraftCount(profID, recipeID, crafts)
    if can <= 0 then return nil end
    return { text = "Craft " .. can,
             tip = string.format("Craft %d %s.\n|cffc4c9d2If the profession isn't open, the first click opens it.|r", can, name),
             prof = profID, name = name,
             fn = function() G.CraftNow(profID, recipeID, crafts, name) end }
end

---------------------------------------------------------------------------
-- Zone Quest Tracker (Questie-tracker parity + smart cross-zone promotion)
---------------------------------------------------------------------------
local function formatNum(n)
    local s = tostring(math.floor((n or 0) + 0.5))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end

local function normZone(z)
    if type(z) ~= "string" then return nil end
    z = z:match("^%s*(.-)%s*$")
    return z ~= "" and z:lower() or nil
end

-- Holiday quests: found by their Quest Log header or title, never by quest ID
-- (WoW Forever gives holiday quests new IDs, e.g. Metzen the Reindeer).
local GIFT_ICON = "Interface\\Icons\\INV_Misc_Gift_02"
local HOLIDAYS = {
    { name = "Feast of Winter Veil", icon = "Interface\\Icons\\INV_Holiday_Christmas_Present_01",
      headers = { "feast of winter veil", "winter veil" },
      words = { "winter veil", "greatfather winter", "great-father winter", "smokywood", "metzen", "greench", "reason for the season" } },
    { name = "Hallow's End", headers = { "hallow's end" },
      words = { "hallow's end", "headless horseman", "wickerman", "candy bucket", "masked orphan" } },
    { name = "Lunar Festival", headers = { "lunar festival" }, words = { "lunar festival", "lunar fireworks" } },
    { name = "Midsummer Fire Festival", headers = { "midsummer", "midsummer fire festival" },
      words = { "midsummer", "honor the flame", "desecrate this fire", "torch tossing", "torch catching" } },
    { name = "Love is in the Air", headers = { "love is in the air" }, words = { "love is in the air" } },
    { name = "Noblegarden", headers = { "noblegarden" }, words = { "noblegarden" } },
    { name = "Children's Week", headers = { "children's week" }, words = { "children's week" } },
    { name = "Harvest Festival", headers = { "harvest festival" }, words = { "harvest festival" } },
    { name = "Brewfest", headers = { "brewfest" }, words = { "brewfest" } },
    { name = "Pilgrim's Bounty", headers = { "pilgrim's bounty" }, words = { "pilgrim's bounty" } },
    { name = "Day of the Dead", headers = { "day of the dead" }, words = { "day of the dead" } },
}
local SEASONAL_HEADERS = { ["seasonal"] = true, ["holiday"] = true, ["holidays"] = true,
    ["holiday events"] = true, ["world event"] = true, ["world events"] = true }

local function plainLower(s)
    s = normZone(s)
    return s and (s:gsub("\226\128\153", "'")) or nil -- curly apostrophe
end

-- Returns the holiday's name and icon, or nil for an ordinary quest.
function G.HolidayFor(header, title)
    local h, t = plainLower(header), plainLower(title)
    for _, hol in ipairs(HOLIDAYS) do
        for _, hh in ipairs(hol.headers) do
            if h == hh then return hol.name, hol.icon or GIFT_ICON end
        end
    end
    if t then
        for _, hol in ipairs(HOLIDAYS) do
            for _, w in ipairs(hol.words) do
                if t:find(w, 1, true) then return hol.name, hol.icon or GIFT_ICON end
            end
        end
    end
    if h and SEASONAL_HEADERS[h] then return "Holiday Event", GIFT_ICON end
end

local function currentZoneName()
    local z = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or ""
    if z == "" and GetSubZoneText then z = GetSubZoneText() or "" end
    return z ~= "" and z or nil
end

local function currentAreaAndPos()
    local areaID = FP.Merchant and FP.Merchant.CurrentArea and FP.Merchant.CurrentArea() or nil
    local px, py
    if C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition then
        local okM, uiMap = pcall(C_Map.GetBestMapForUnit, "player")
        if okM and uiMap then
            local okP, pos = pcall(C_Map.GetPlayerMapPosition, uiMap, "player")
            if okP and pos and pos.GetXY then
                local x, y = pos:GetXY()
                local sec = issecretvalue and (issecretvalue(x) or issecretvalue(y))
                if not sec and x and y and (x > 0 or y > 0) then px, py = x * 100, y * 100 end
            end
        end
    end
    return areaID, px, py
end

local function safeCall(fn, ...)
    if not fn then return nil end
    local ok, res = pcall(fn, ...)
    return ok and res or nil
end

local areaNameCache = {}
local function zoneNameForArea(areaID)
    if not areaID then return nil end
    local cached = areaNameCache[areaID]
    if cached ~= nil then return cached ~= false and cached or nil end
    local name
    if FP.ZONES and FP.ZONES[areaID] and FP.ZONES[areaID][2] then
        name = FP.ZONES[areaID][2]
    elseif FP.Merchant and FP.Merchant.MapForArea and C_Map and C_Map.GetMapInfo then
        local uiMap = FP.Merchant.MapForArea(areaID)
        local info = uiMap and safeCall(C_Map.GetMapInfo, uiMap)
        if info and info.name then name = info.name end
    end
    areaNameCache[areaID] = name or false
    return name
end

-- Major Classic & WoW: Forever quest hub towns by (areaID, x, y) so the tracker surfaces
-- recognizable hubs like Booty Bay, Gadgetzan, Everlook, Light's Hope & Cenarion Hold right
-- on zone headers and turn-in lines without fragmenting zones into tiny sections.
local HUB_SUBZONES = {
    [33]   = { { "Booty Bay", 23, 34, 69, 82 }, { "Grom'gol", 29, 35, 25, 33 } },
    [440]  = { { "Gadgetzan", 48, 56, 23, 32 }, { "Steamwheedle", 64, 70, 20, 27 } },
    [618]  = { { "Everlook", 57, 65, 33, 42 } },
    [139]  = { { "Light's Hope", 78, 85, 53, 63 } },
    [28]   = { { "Chillwind", 40, 46, 81, 88 }, { "Bulwark", 25, 30, 55, 62 }, { "Caer Darrow", 66, 75, 70, 81 } },
    [1377] = { { "Cenarion Hold", 46, 56, 31, 42 } },
    [17]   = { { "Ratchet", 60, 66, 34, 42 }, { "Crossroads", 48, 55, 26, 34 } },
    [46]   = { { "Morgan's Vigil", 81, 89, 64, 73 }, { "Flame Crest", 61, 69, 20, 29 } },
    [51]   = { { "Thorium Point", 33, 41, 23, 33 } },
    [3]    = { { "Kargath", 1, 10, 40, 52 } },
    [15]   = { { "Theramore", 61, 72, 43, 56 }, { "Brackenwall", 32, 40, 25, 35 } },
    [357]  = { { "Camp Mojache", 71, 79, 39, 48 }, { "Feathermoon", 27, 35, 40, 50 } },
    [267]  = { { "Tarren Mill", 59, 66, 16, 25 }, { "Southshore", 46, 55, 53, 63 } },
    [405]  = { { "Shadowprey", 21, 29, 66, 76 }, { "Nijel's Point", 62, 70, 6, 15 } },
    [490]  = { { "Marshal's Refuge", 40, 49, 4, 13 } },
    [361]  = { { "Bloodvenom", 31, 38, 49, 58 }, { "Emerald Sanctuary", 48, 55, 78, 86 } },
    [11]   = { { "Menethil", 4, 14, 52, 65 } },
    [10]   = { { "Darkshire", 71, 80, 41, 51 } },
}

local function hubSubZoneForPoint(areaID, x, y)
    local list = areaID and HUB_SUBZONES[areaID]
    if not (list and x and y) then return nil end
    for _, h in ipairs(list) do
        if x >= h[2] and x <= h[3] and y >= h[4] and y <= h[5] then
            return h[1]
        end
    end
    return nil
end

local function pickSpawnPoint(spawns, curAreaID, curZoneNorm, logZoneNorm, px, py)
    if type(spawns) ~= "table" then return nil end
    local best, bestScore, bestDist = nil, -1, math.huge
    for areaID, pts in pairs(spawns) do
        if type(pts) == "table" and #pts > 0 then
            local zName = zoneNameForArea(areaID)
            local zNorm = normZone(zName)
            local inCur = (curAreaID and areaID == curAreaID) or (curZoneNorm and zNorm == curZoneNorm)
            local inLog = (logZoneNorm and zNorm == logZoneNorm)
            local score = inCur and 3 or (inLog and 2 or 1)
            for _, pt in ipairs(pts) do
                if type(pt) == "table" and pt[1] and pt[2] and pt[1] > 0 and pt[2] > 0 then
                    local dist = 0
                    if inCur and px and py then
                        local dx, dy = pt[1] - px, pt[2] - py
                        dist = dx * dx + dy * dy
                    end
                    if score > bestScore or (score == bestScore and dist < bestDist) then
                        bestScore, bestDist = score, dist
                        best = {
                            areaID = areaID, x = pt[1], y = pt[2],
                            zoneName = zName, subZone = hubSubZoneForPoint(areaID, pt[1], pt[2]),
                            inCurZone = inCur and true or false,
                            inLogZone = inLog and true or false,
                            score = score,
                        }
                    end
                    if not (inCur and px and py) then break end
                end
            end
        end
    end
    return best
end

-- Resolve a quest's turn-in NPC or active objective spawns via optional QuestieDB.
-- Cached per (qid, isComplete, unfinishedKey) during the session to keep tracker updates instant.
local questStaticCache = {}
local function getQuestStaticDB(qid)
    local cached = questStaticCache[qid]
    if cached ~= nil then return cached ~= false and cached or nil end
    local LDB = _G.LibQuestieDB
    local Q = LDB and LDB.Quest
    if not Q then questStaticCache[qid] = false; return nil end
    local data = {}
    if Q.finishedBy then
        local ok, fb = pcall(Q.finishedBy, qid)
        if ok and type(fb) == "table" then data.finishedBy = fb end
    end
    if Q.objectives then
        local ok, objs = pcall(Q.objectives, qid)
        if ok and type(objs) == "table" then data.objectives = objs end
    end
    if Q.objectivesText then
        local ok, txt = pcall(Q.objectivesText, qid)
        if ok and type(txt) == "table" and txt[1] then data.objectivesText = txt[1]
        elseif ok and type(txt) == "string" and txt ~= "" then data.objectivesText = txt end
    end
    questStaticCache[qid] = data
    return data
end

-- uiMapID -> AreaID for the zones EZGG knows (FP.ZONES), so EZGG's own quest data (which
-- stores uiMapIDs) gets hub tags like Booty Bay. Zones new to Forever just have no AreaID.
local areaForUiMap
local function areaIDForMap(map)
    if not areaForUiMap then
        areaForUiMap = {}
        for area, z in pairs(FP.ZONES or {}) do
            if type(z) == "table" and z[1] and not areaForUiMap[z[1]] then areaForUiMap[z[1]] = area end
        end
    end
    return map and areaForUiMap[map] or nil
end

-- Turn-in from EZGG's own collected Forever data (QuestDB) or verified dungeon quest data.
-- It's where the quest was actually handed in on Forever, so it wins over QuestieDB, and it
-- covers Forever-only & dungeon quests even without QuestieDB.
local function ezggTurnIn(qid, curAreaID, curZoneNorm, logZoneNorm)
    local t = FP.QuestDB and FP.QuestDB.TurnIn and FP.QuestDB.TurnIn(qid)
    if not t and FP.Dungeons and FP.Dungeons.QuestTurnIn then
        t = FP.Dungeons.QuestTurnIn(qid)
    end
    if not t then return nil end
    local areaID = areaIDForMap(t.map)
    local zName = t.zone or (areaID and zoneNameForArea(areaID)) or nil
    local zNorm = normZone(zName)
    local playerMap = C_Map and C_Map.GetBestMapForUnit and safeCall(C_Map.GetBestMapForUnit, "player")
    local inCur = (playerMap and playerMap == t.map) or (curAreaID and areaID and curAreaID == areaID)
        or (curZoneNorm and zNorm == curZoneNorm) or false
    local inLog = (logZoneNorm and zNorm == logZoneNorm) or false
    return {
        areaID = areaID, uiMap = t.map, x = t.x, y = t.y,
        zoneName = zName, subZone = hubSubZoneForPoint(areaID, t.x, t.y),
        inCurZone = inCur and true or false, inLogZone = inLog and true or false,
        score = inCur and 3 or (inLog and 2 or 1),
        label = t.name or (t.kind == "object" and "Turn-in object" or "Turn-in NPC"),
        kind = "Turn in", source = "ezgg",
    }
end

local function questNavInfo(qid, isComplete, liveObjs, curAreaID, curZoneNorm, logZoneNorm, px, py)
    if isComplete then
        local own = ezggTurnIn(qid, curAreaID, curZoneNorm, logZoneNorm)
        if own then return own end
    end
    local data = getQuestStaticDB(qid)
    if not data then return nil end
    local LDB = _G.LibQuestieDB
    local NPC = LDB and LDB.Npc
    local OBJ = LDB and LDB.Object
    local ITEM = LDB and LDB.Item

    local best = nil
    local function consider(spawns, label, kind, genericDrop)
        local p = pickSpawnPoint(spawns, curAreaID, curZoneNorm, logZoneNorm, px, py)
        if not p then return end
        if genericDrop then
            -- Never send the player to a random far-away zone (like Tanaris) for a crafted/world-drop item!
            if not p.inCurZone and not p.inLogZone then return end
            p.genericDrop = true
        end
        local bestScore = best and (best.score or (best.inCurZone and 3 or (best.inLogZone and 2 or 1))) or 0
        local pScore = p.score or (p.inCurZone and 3 or (p.inLogZone and 2 or 1))
        if not best or pScore > bestScore then
            p.label = label
            p.kind = kind
            best = p
        end
    end

    if isComplete then
        local fb = data.finishedBy
        if fb then
            if type(fb[1]) == "table" and NPC and NPC.spawns then
                for _, npcID in ipairs(fb[1]) do
                    local sp = safeCall(NPC.spawns, npcID)
                    if sp then
                        local nm = safeCall(NPC.name, npcID)
                        consider(sp, nm or "Turn-in NPC", "Turn in")
                        if best and best.inCurZone then return best end
                    end
                end
            end
            if type(fb[2]) == "table" and OBJ and OBJ.spawns then
                for _, objID in ipairs(fb[2]) do
                    local sp = safeCall(OBJ.spawns, objID)
                    if sp then
                        local nm = safeCall(OBJ.name, objID)
                        consider(sp, nm or "Turn-in object", "Turn in")
                        if best and best.inCurZone then return best end
                    end
                end
            end
        end
        return best
    end

    -- Build a lowercase lookup of finished objective texts so we skip completed objectives.
    local finishedText = {}
    for _, o in ipairs(liveObjs or {}) do
        if o.finished and type(o.text) == "string" then
            local base = o.text:gsub(":%s*%d+/%d+.*$", ""):gsub("%s+slain$", ""):lower()
            finishedText[base] = true
        end
    end
    local function isDoneLabel(lbl)
        if type(lbl) ~= "string" then return false end
        local k = lbl:gsub(":%s*%d+/%d+.*$", ""):gsub("%s+slain$", ""):lower()
        return finishedText[k] == true
    end

    local qobjs = data.objectives
    if not qobjs then return nil end

    -- Creature objectives
    if type(qobjs[1]) == "table" and NPC and NPC.spawns then
        for _, entry in ipairs(qobjs[1]) do
            local npcID = type(entry) == "table" and entry[1]
            local lbl = type(entry) == "table" and entry[2]
            if npcID and not isDoneLabel(lbl) then
                local sp = safeCall(NPC.spawns, npcID)
                if sp then
                    local nm = safeCall(NPC.name, npcID)
                    consider(sp, lbl or nm or "Objective", "Objective")
                    if best and best.inCurZone then return best end
                end
            end
        end
    end
    -- Object objectives
    if type(qobjs[2]) == "table" and OBJ and OBJ.spawns then
        for _, entry in ipairs(qobjs[2]) do
            local objID = type(entry) == "table" and entry[1]
            local lbl = type(entry) == "table" and entry[2]
            if objID and not isDoneLabel(lbl) then
                local sp = safeCall(OBJ.spawns, objID)
                if sp then
                    local nm = safeCall(OBJ.name, objID)
                    consider(sp, lbl or nm or "Object", "Objective")
                    if best and best.inCurZone then return best end
                end
            end
        end
    end
    -- Item drop objectives
    if type(qobjs[3]) == "table" and ITEM then
        for _, entry in ipairs(qobjs[3]) do
            local itemID = type(entry) == "table" and entry[1]
            local lbl = type(entry) == "table" and entry[2]
            if itemID and not isDoneLabel(lbl) then
                local getInst = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
                local itemClassID
                if getInst then
                    local okI, _, _, _, _, _, cid = pcall(getInst, itemID)
                    if okI then itemClassID = cid end
                end
                local droppers = safeCall(ITEM.npcDrops, itemID)
                -- Non-quest items (Consumables like Rugged Armor Kit classID=0, Trade Goods like
                -- Rugged Leather/Cured Rugged Hide classID=7, Gear, etc.) or items dropped by >12
                -- mobs worldwide are crafted/AH/world-drop items — NEVER relocate a quest out of
                -- its Quest Log zone into some random 0.01% dropper's zone like Tanaris!
                local isNonQuestItem = (itemClassID ~= nil and itemClassID ~= 12)
                local isGeneric = isNonQuestItem or (type(droppers) == "table" and #droppers > 12)
                if type(droppers) == "table" and NPC and NPC.spawns then
                    local cap = isGeneric and math.min(#droppers, 60) or math.min(#droppers, 15)
                    for idx = 1, cap do
                        local npcID = droppers[idx]
                        local sp = safeCall(NPC.spawns, npcID)
                        if sp then
                            local nm = safeCall(NPC.name, npcID)
                            consider(sp, lbl or nm or "Drop", "Objective", isGeneric)
                            if best and best.inCurZone then return best end
                        end
                    end
                end
                local objs = safeCall(ITEM.objectDrops, itemID)
                if type(objs) == "table" and OBJ and OBJ.spawns then
                    for idx = 1, math.min(#objs, 6) do
                        local objID = objs[idx]
                        local sp = safeCall(OBJ.spawns, objID)
                        if sp then
                            local nm = safeCall(OBJ.name, objID)
                            consider(sp, lbl or nm or "Object", "Objective", isGeneric)
                            if best and best.inCurZone then return best end
                        end
                    end
                end
            end
        end
    end
    -- Kill-credit groups
    if type(qobjs[5]) == "table" and NPC and NPC.spawns then
        for _, entry in ipairs(qobjs[5]) do
            local list = type(entry) == "table" and entry[1]
            local lbl = type(entry) == "table" and entry[3]
            if type(list) == "table" and not isDoneLabel(lbl) then
                for idx = 1, math.min(#list, 8) do
                    local npcID = list[idx]
                    local sp = safeCall(NPC.spawns, npcID)
                    if sp then
                        local nm = safeCall(NPC.name, npcID)
                        consider(sp, lbl or nm or "Objective", "Objective")
                        if best and best.inCurZone then return best end
                    end
                end
            end
        end
    end
    return best
end

local function questColorHex(level)
    if level and level > 0 and GetQuestDifficultyColor then
        local ok, c = pcall(GetQuestDifficultyColor, level)
        if ok and c and c.r then
            return string.format("|cff%02x%02x%02x",
                math.floor(c.r * 255 + 0.5),
                math.floor(c.g * 255 + 0.5),
                math.floor(c.b * 255 + 0.5))
        end
    end
    return "|cffffd200"
end

local function questTagSuffix(qid, suggestedGroup)
    local tagID, tagName
    -- Midnight 12.0 / Forever 1.60.1: C_QuestLog.GetQuestTagInfo returns a table { tagID, tagName, ... }.
    if C_QuestLog and C_QuestLog.GetQuestTagInfo then
        local ok, info = pcall(C_QuestLog.GetQuestTagInfo, qid)
        if ok and type(info) == "table" then
            tagID, tagName = info.tagID, info.tagName
        end
    end
    if not tagID and not tagName and GetQuestTagInfo then
        local ok, id, nm = pcall(GetQuestTagInfo, qid)
        if ok then tagID, tagName = id, nm end
    end
    if tagID == 81 or tagName == "Dungeon" or tagName == "Heroic" then return "D" end
    if tagID == 62 or tagName == "Raid" or tagName == "Raid (10)" or tagName == "Raid (25)" then return "R" end
    if tagID == 41 or tagName == "PvP" then return "P" end
    if tagID == 1 or tagName == "Group" or tagName == "Elite" then return "+" end
    -- Fallback via QuestieDB questType (81 = Dungeon, 62 = Raid, 1 = Elite/Group, 41 = PvP).
    local Q = _G.LibQuestieDB and _G.LibQuestieDB.Quest
    if Q and Q.questType then
        local ok, qt = pcall(Q.questType, qid)
        if ok and type(qt) == "number" then
            if qt == 81 then return "D" end
            if qt == 62 then return "R" end
            if qt == 41 then return "P" end
            if qt == 1 then return "+" end
        end
    end
    if suggestedGroup and suggestedGroup > 0 then return "+" end
    return ""
end

-- The key that opens the Quest Log, as the game shows it ("L"), or nil when nothing is bound.
local function questLogKey()
    if not GetBindingKey then return nil end
    local ok, key = pcall(GetBindingKey, "TOGGLEQUESTLOG")
    if not (ok and key) then return nil end
    if GetBindingText then
        local okT, txt = pcall(GetBindingText, key)
        if okT and txt and txt ~= "" then return txt end
    end
    return key
end

-- EZGG never opens the world map or the Quest Log itself. Every way of doing it from addon code
-- (ShowUIPanel, ToggleQuestLog, QuestMapFrame_OpenToQuestDetails, and C_Map.OpenWorldMap too,
-- whose WORLD_MAP_OPEN event is synchronous and runs Blizzard's map code inside our call) shows
-- the map through the game's window manager under EZGG's taint. The next window that manager
-- opens (bank, vendor, mailbox) then opens your bags tainted, and right-clicking any bag item
-- is blocked ("UseContainerItem") until /reload. So the quest opens in EZGG's own details window
-- (QuestInfo.lua), whose Quest Log button is a secure click the game makes itself.
openQuestInLog = function(logIdx, qid, nav, title)
    if qid and FP.QuestInfo and FP.QuestInfo.Show then
        FP.QuestInfo.Show(qid, { nav = nav, link = function() linkQuestInChat(qid, title) end })
        return
    end
    if qid and C_QuestLog and C_QuestLog.SetSelectedQuest then
        pcall(C_QuestLog.SetSelectedQuest, qid)
    elseif logIdx and SelectQuestLogEntry then
        pcall(SelectQuestLogEntry, logIdx)
    end
    local key = questLogKey()
    FP:Print(key and ("Press |cffffd240" .. key .. "|r to open your Quest Log (the quest is picked for you).")
        or "Open your Quest Log from the menu bar (the quest is picked for you).")
end

StaticPopupDialogs["EZGG_ABANDON_QUEST"] = {
    text = "Abandon \"%s\"?\n|cff9d9d9dAny progress on this quest will be lost.|r",
    button1 = YES or "Yes",
    button2 = NO or "No",
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
    OnAccept = function(_, data)
        if not data then return end
        if C_QuestLog and C_QuestLog.SetSelectedQuest and C_QuestLog.SetAbandonQuest and C_QuestLog.AbandonQuest then
            pcall(C_QuestLog.SetSelectedQuest, data.id)
            pcall(C_QuestLog.SetAbandonQuest)
            pcall(C_QuestLog.AbandonQuest)
        elseif SelectQuestLogEntry and SetAbandonQuest and AbandonQuest and data.logIdx then
            pcall(SelectQuestLogEntry, data.logIdx)
            pcall(SetAbandonQuest)
            pcall(AbandonQuest)
        end
        FP:Schedule("goals", 0.3, G.Update)
    end,
}

linkQuestInChat = function(qid, title)
    local link = GetQuestLink and select(2, pcall(GetQuestLink, qid))
    if not link then link = "[" .. (title or ("Quest " .. tostring(qid))) .. "]" end
    if ChatEdit_InsertLink then
        if not ChatEdit_InsertLink(link) and ChatFrame_OpenChat then
            ChatFrame_OpenChat(link)
        end
    end
end

local function specialItemForLogIdx(logIdx)
    if not (logIdx and logIdx > 0 and GetQuestLogSpecialItemInfo) then return nil end
    local ok, link = pcall(GetQuestLogSpecialItemInfo, logIdx)
    if ok and type(link) == "string" then
        local itemID = tonumber(link:match("item:(%d+)"))
        if itemID then
            local cnt = (C_Item and C_Item.GetItemCount and tonumber((select(2, pcall(C_Item.GetItemCount, itemID, false, false, false)))))
                or (GetItemCount and GetItemCount(itemID, false)) or 0
            if cnt > 0 then return itemID end
        end
    end
    return nil
end

-- Resolve on click. The log may have changed since a tracked row or menu was drawn.
local function trackerQuestIndex(id)
    local QL = C_QuestLog
    local lookup = (QL and QL.GetLogIndexForQuestID) or GetQuestLogIndexByID
    local index = safeCall(lookup, id)
    if index and index > 0 then
        local info = QL and safeCall(QL.GetInfo, index)
        if not info or info.questID == id then return index end
    end
    if QL and QL.GetInfo then
        for i = 1, safeCall(QL.GetNumQuestLogEntries) or 0 do
            local info = safeCall(QL.GetInfo, i)
            if info and not info.isHeader and info.questID == id then return i end
        end
    end
end

local function shareUnavailable(id)
    if not (safeCall(IsInGroup) or safeCall(IsInRaid)) then return "Join a party or raid to share quests." end
    if safeCall(InCombatLockdown) then return "You can share quests after combat." end
    if not QuestLogPushQuest or not ((C_QuestLog and C_QuestLog.SetSelectedQuest) or SelectQuestLogEntry) then
        return "Quest sharing is unavailable on this client."
    end
    if C_QuestLog and C_QuestLog.IsPushableQuest and not safeCall(C_QuestLog.IsPushableQuest, id) then
        return "This quest cannot be shared. Use Link in chat to show it to your group."
    end
end

local function shareTrackerQuest(id)
    local idx = trackerQuestIndex(id)
    if not idx then FP:Print("That quest is no longer in your Quest Log."); return end
    local reason = shareUnavailable(id)
    if reason then FP:Print(reason); return end

    -- QuestLogPushQuest acts on the selected quest. Never push an unrelated selection.
    local byID = C_QuestLog and C_QuestLog.SetSelectedQuest
    local selectQuest = byID or SelectQuestLogEntry
    local getSelected = byID and C_QuestLog.GetSelectedQuest or nil
    if not byID then getSelected = _G.GetQuestLogSelection end
    local target = byID and id or idx
    local previous = safeCall(getSelected)
    local ok, result = pcall(selectQuest, target)
    if not ok or result == false or (getSelected and safeCall(getSelected) ~= target) then
        FP:Print("Could not select that quest to share it.")
        return
    end
    if not (C_QuestLog and C_QuestLog.IsPushableQuest) and GetQuestLogPushable and not safeCall(GetQuestLogPushable) then
        FP:Print("This quest cannot be shared. Use Link in chat to show it to your group.")
    else
        ok, result = pcall(QuestLogPushQuest)
        if not ok or result == false then FP:Print("Could not share that quest.") end
    end
    if previous and previous > 0 and previous ~= target then pcall(selectQuest, previous) end
end

local function showQuestContextMenu(q, nav, anchor)
    if not (FP.UI and FP.UI.PickList) then return end
    local reason = shareUnavailable(q.id)
    local entries = {{
        text = reason and "|cff8a909eShare quest with party|r" or "Share quest with party",
        tip = reason or "Offer this quest to eligible group members.",
        disabled = reason ~= nil,
        value = function() shareTrackerQuest(q.id) end,
    }}
    if nav and (nav.areaID or nav.uiMap) and nav.x and nav.y then
        entries[#entries + 1] = {
            text = string.format("|cff33f29eSet arrow:|r %s (%s)", nav.label or nav.kind or "Target", nav.zoneName or ""),
            value = function()
                if FP.Trade and FP.Trade.Waypoint then
                    FP.Trade.Waypoint(q.title, nav.label or nav.kind or "", nav.areaID, nav.x, nav.y, nav.zoneName, nav.uiMap)
                else
                    FP:Print(string.format("%s — %s (%s %.1f, %.1f)", q.title, nav.label or "", nav.zoneName or "", nav.x, nav.y))
                end
            end,
        }
    end
    entries[#entries + 1] = {
        text = "Quest details",
        value = function() openQuestInLog(q.logIdx, q.id, nav, q.title) end,
    }
    entries[#entries + 1] = {
        text = "Link in chat",
        value = function() linkQuestInChat(q.id, q.title) end,
    }
    if q.special then
        if q.guide then entries[#entries + 1] = { text = q.guideLabel, value = q.guide } end
        FP.UI.PickList(anchor, entries, function(fn) fn() end)
        return
    end
    entries[#entries + 1] = { divider = true }
    entries[#entries + 1] = {
        text = "Hide from tracker",
        value = function()
            FP.db.tracker = FP.db.tracker or {}
            FP.db.tracker.hiddenQuests = FP.db.tracker.hiddenQuests or {}
            FP.db.tracker.hiddenQuests[q.id] = true
            G.Update()
        end,
    }
    entries[#entries + 1] = {
        text = "|cffff6b6bAbandon quest...|r",
        value = function()
            if StaticPopup_Show then
                StaticPopup_Show("EZGG_ABANDON_QUEST", q.title or "", nil, { id = q.id, logIdx = q.logIdx })
            end
        end,
    }
    FP.UI.PickList(anchor or tracker, entries, function(fn) fn() end)
end

-- Guide rows also describe future steps. Preserve their original shortcut until
-- the player accepts the quest, then include that shortcut in the quest menu.
local function trackerQuestMenu(m, guideLabel)
    if not m.questID or m.questID <= 0 then return m.rightClick end
    return function(anchor)
        local idx = trackerQuestIndex(m.questID)
        if not idx or not (FP.UI and FP.UI.PickList) then
            if m.rightClick then m.rightClick(anchor) end
            return
        end
        local info = C_QuestLog and safeCall(C_QuestLog.GetInfo, idx)
        showQuestContextMenu({
            id = m.questID, title = info and info.title or m.tip, logIdx = idx,
            special = true, guide = m.rightClick, guideLabel = guideLabel,
        }, nil, anchor)
    end
end

-- For Great Honor (first and repeatable) is filed under Orgrimmar.
-- Forever includes Darkspear Islands even when older objective data omits it.
local honorMarks = {
    ["alterac valley"] = 20560, ["arathi basin"] = 20559,
    ["warsong gulch"] = 20558, ["darkspear islands"] = 274895,
}

local function neededHonorMark(zone, objectives)
    local itemID = honorMarks[zone]
    if not itemID then return nil end
    for _, obj in ipairs(objectives) do
        local text = obj.text or ""
        if obj.objectID == itemID or text:lower():find(zone, 1, true) then
            if obj.finished then return nil end
            local cur, req = text:match("(%d+)%s*/%s*(%d+)")
            local have = tonumber(obj.numFulfilled) or tonumber(cur)
            local need = tonumber(obj.numRequired) or tonumber(req) or 3
            if have and need > 0 and have >= need then return nil end
            if text ~= "" then return obj end
            if have then return { text = focus.place .. " Mark of Honor: " .. have .. "/" .. need } end
            break
        end
    end
    -- Only infer progress if the client can actually count this mark in bags.
    local have = safeCall((C_Item and C_Item.GetItemCount) or GetItemCount, itemID, false)
    if type(have) == "number" and have < 3 then
        return { text = focus.place .. " Mark of Honor: " .. have .. "/3" }
    end
end

-- These season quests remain available for catch-up. Never infer completion
-- from a reset date. Only the first eight IDs are verified.
-- https://www.wowhead.com/forever/guide/pvp-overview-ranking-rewards
local honorTasks = {
    "Win 10 duels", "Finish 3 Warsong Gulch battles", "Kill 25 enemies in Warsong Gulch",
    "Finish 3 Arathi Basin battles", "Kill 25 enemies in Arathi Basin",
    "Finish 3 Darkspear Islands battles", "Kill 25 enemies in Darkspear Islands",
    "Kill 25 players in the Gurubashi Arena Battle Ring",
}
local honorNPC = { label = "Wizzik Dustfizz", kind = "Turn in", areaID = 440, uiMap = 1446,
    zoneName = "Tanaris", subZone = "Gadgetzan", x = 51.83, y = 27.23 }

local function honorWaypoint()
    local n = honorNPC
    if FP.Trade and FP.Trade.Waypoint then
        FP.Trade.Waypoint("Field of Honor", n.label, n.areaID, n.x, n.y, n.zoneName, n.uiMap)
    else
        FP:Print("Wizzik Dustfizz in Gadgetzan, Tanaris (51.8, 27.2)")
    end
end

local function fieldOfHonorRows()
    local rows, ids = {}, {}
    local QL = C_QuestLog
    if not trackerOption("fieldOfHonor", true) or not (QL and QL.GetInfo) then return rows, ids end
    local hidden = FP.db.tracker and FP.db.tracker.hiddenQuests or {}
    local ready = 0
    for i = 1, safeCall(QL.GetNumQuestLogEntries) or 0 do
        local info = safeCall(QL.GetInfo, i)
        local id = info and not info.isHeader and not info.isHidden and info.questID
        local week = id and (honorTasks[id - 96911] and id - 96911
            or tonumber((info.title or ""):lower():match("^field of hono[u]?r:%s*week%s+(%d+)")))
        if week and not ids[id] then
            ids[id] = true
            if not hidden[id] then
                local done = safeCall(QL.IsComplete, id) or info.isComplete == true or info.isComplete == 1
                local q = { id = id, logIdx = i, title = info.title or ("Field of Honor: Week " .. week) }
                local parts = {}
                if done then
                    ready = ready + 1
                    parts[1] = "|cff33f29eTurn in to Wizzik Dustfizz in Gadgetzan|r"
                else
                    for _, obj in ipairs(safeCall(QL.GetQuestObjectives, id) or {}) do
                        local line = FP.FormatObjective and FP.FormatObjective(obj) or obj.text
                        if line and line ~= "" then parts[#parts+1] = line end
                    end
                    if #parts == 0 then parts[1] = honorTasks[week] or "Click to view objectives" end
                end
                local nav = done and honorNPC or nil
                rows[#rows+1] = {
                    text = (done and "|cff33f29e" or "|cffffd200") .. "Week " .. week .. "|r",
                    week = week, indent = 8, rail = done and "done" or "active",
                    sub = table.concat(parts, "\n"), questID = id, questNav = nav, tip = q.title,
                    tipBody = (done and "Click for a waypoint to Wizzik." or "Click for quest details.")
                        .. " Right-click to share or link the quest.",
                    onClick = done and honorWaypoint or function() openQuestInLog(i, id, nil, q.title) end,
                    onRightClick = function(anchor) showQuestContextMenu(q, nav, anchor) end,
                }
            end
        end
    end
    local count = #rows
    if count == 0 then
        if next(ids) or (safeCall(UnitLevel, "player") or 0) < 60 then return rows, ids end
        local week
        for n = 1, #honorTasks do
            if not safeCall(QL.IsQuestFlaggedCompleted, 96911 + n) then week = n; break end
        end
        if not week then return rows, ids end
        rows[1] = { text = "Check for Week " .. week .. " in Gadgetzan", indent = 8,
            sub = "Wizzik Dustfizz  ·  Tanaris 51.8, 27.2", rail = "ready",
            tip = honorTasks[week], tipBody = "Click for a waypoint. Earlier weeks can be completed later.",
            onClick = honorWaypoint }
    else
        table.sort(rows, function(a,b) return a.week < b.week end)
    end
    table.insert(rows, 1, {
        section = true, secKey = "fieldOfHonor", zoneCount = count,
        text = accentHex() .. "Field of Honor|r  |cff9aa4b4Weekly PvP|r",
        tip = "Field of Honor", tipBody = "Catch up on earlier weeks at level 60. Right-click for Wizzik Dustfizz in Gadgetzan.",
        progCur = ready, progMax = count > 0 and count or nil,
        onClick = honorWaypoint,
        removeTip = "Hide Field of Honor. Enable it again in the tracker menu under Quests.",
        remove = function()
            FP.db.tracker = FP.db.tracker or {}
            FP.db.tracker.fieldOfHonor = false
            G.Update()
        end,
    })
    return rows, ids
end

-- Forever has a separate quest ID for each class. Match IDs so localized
-- titles work and unrelated quests called Blood Pact stay in their zones.
do
    local slots = {}
    local function slot(name, dungeon, title, ids)
        local info = { name = name, dungeon = dungeon, title = title }
        for _, id in ipairs(ids) do slots[id] = info end
    end
    slot("Helm", "Blackrock Spire", "The Eyes of the Spire", {93799,98968,98969,98970,98971,98972,98974,98975,98976})
    slot("Shoulders", "Stratholme", "The Weight of the World", {98978,98979,98980,98981,98982,98985,99004,99005,99006})
    slot("Chest", "Shaper's Terrace", "Heart of Flesh, Heart of Stone", {99016,99018,99019,99020,99021,99022,99023,99024,99025})
    slot("Gloves", "Dire Maul West", "Blood Pact", {99007,99008,99009,99010,99011,99012,99013,99014,99015})
    slot("Legs", "Dire Maul Tribute", "A Kingly Tribute", {99017,99026,99027,99028,99029,99030,99031,99032,99033})
    slot("Boots", "Scholomance", "The Path of Frost", {99034,99035,99036,99037,99038,99039,99040,99041,99042})
    local npc = { label = "Loren Ravenlock", kind = "Turn in", areaID = 616, uiMap = 2482,
        zoneName = "Mount Hyjal", x = 68.6, y = 47.8 }
    local function waypoint()
        if FP.Trade and FP.Trade.Waypoint then
            FP.Trade.Waypoint("Raid Tier 1", npc.label, npc.areaID, npc.x, npc.y, npc.zoneName, npc.uiMap)
        else
            FP:Print("Loren Ravenlock in Mount Hyjal (68.6, 47.8)")
        end
    end

    function G.AppendRaidTierRows(rows, grouped)
        local QL = C_QuestLog
        if not trackerOption("raidTier1", true) or not (QL and QL.GetInfo) then return end
        local hidden = FP.db.tracker and FP.db.tracker.hiddenQuests or {}
        local start, ready = #rows + 1, 0
        for i = 1, safeCall(QL.GetNumQuestLogEntries) or 0 do
            local info = safeCall(QL.GetInfo, i)
            local id = info and not info.isHeader and not info.isHidden and info.questID
            local piece = slots[id]
            if piece and not grouped[id] and not hidden[id] then
                grouped[id] = true
                local q = { id = id, logIdx = i, title = info.title or piece.title }
                local done = safeCall(QL.IsComplete, id) or info.isComplete == true or info.isComplete == 1
                local nav = done and npc or nil
                local parts = {}
                if done then
                    ready = ready + 1
                    parts[1] = piece.name .. "  |cff33f29eTurn in to Loren Ravenlock in Mount Hyjal|r"
                else
                    parts[1] = piece.name .. "  |cff91cfff" .. piece.dungeon .. "|r"
                    for _, obj in ipairs(safeCall(QL.GetQuestObjectives, id) or {}) do
                        local line = FP.FormatObjective and FP.FormatObjective(obj) or obj.text
                        if line and line ~= "" then parts[#parts+1] = line end
                    end
                end
                rows[#rows+1] = {
                    text = (done and "|cff33f29e" or "|cffffd200") .. q.title .. "|r",
                    sub = table.concat(parts, "\n"), indent = 8, rail = done and "done" or "active",
                    questID = id, questNav = nav, tip = q.title,
                    tipBody = piece.name .. " - " .. piece.dungeon .. "\n"
                        .. (done and "Click for a turn-in waypoint." or "Click for quest details and rewards.")
                        .. " Right-click to share or link.",
                    onClick = done and waypoint or function() openQuestInLog(q.logIdx, id, nil, q.title) end,
                    onRightClick = function(anchor) showQuestContextMenu(q, nav, anchor) end,
                }
                if focus and (focus.mode == "world" or focus.mode == "raid"
                    or (focus.mode == "party" and focus.place ~= "" and piece.dungeon:find(focus.place, 1, true))) then
                    focus.primary.raidTier1 = true
                end
            end
        end
        local count = #rows - start + 1
        if count == 0 then return end
        table.insert(rows, start, {
            section = true, secKey = "raidTier1", zoneCount = count, progCur = ready, progMax = count,
            text = accentHex() .. "Raid Tier 1|r  |cff9aa4b4Armor quests|r",
            tip = "Raid Tier 1", tipBody = "Complete the dungeon objectives, then return to Loren Ravenlock in Mount Hyjal. Right-click for a waypoint.",
            onClick = waypoint, removeTip = "Return Tier 1 quests to the zone list. Re-enable under Quests.",
            remove = function()
                FP.db.tracker = FP.db.tracker or {}
                FP.db.tracker.raidTier1 = false
                G.Update()
            end,
        })
    end
end

-- The guide lists wings in parentheses, but the quest log and instance
-- typically use the short zone name. Keep one key through grouping and focus.
local function dungeonName(name)
    return (name:gsub(" %(.+%)$", ""))
end

-- Only assign a wing when the objective has a specific destination. Shared
-- and uncatalogued quests stay directly beneath the dungeon header.
local wings = {
    dm = {
        {"East", 7441,7488,7489,5526},
        {"West", 7461,7462,7481,7482},
        {"North", 7703},
        {"Library", 7498,7499,7500,7501,7502,7503,7504,7505,7506},
    },
    brs = {
        {"Lower", 4862,4729,4866,4724,4701,4768,4764,4788,4903,5081,4742,4867,4982,5001},
        {"Upper", 4974,5102,5160,5124,5127,6602,6502},
    },
    strat = {
        {"Living", 5282,5251,5262,5214,5242},
        {"Undead", 5263,5213,5225},
    },
    maraudon = {
        {"Orange", 7029,7041}, {"Purple", 7068,7070}, {"Inner", 7064,7065},
    },
}
for _, list in pairs(wings) do
    list.byID = {}
    for _, wing in ipairs(list) do
        for i = 2, #wing do list.byID[wing[i]] = wing[1] end
    end
end

-- Pinned guide rows precede zone rows. Fold any extra live quests into that
-- same section without changing the guide's completion totals or callbacks.
local function groupDungeonWings(rows)
    local groups, out, group = {}, nil, nil
    for i, row in ipairs(rows) do
        if row.section then
            local key = row.dungeonKey
            group = key and wings[key] and groups[key]
            if key and wings[key] and not group then
                if not out then
                    out = {}
                    for j = 1, i - 1 do out[j] = rows[j] end
                end
                group = { header = row, seen = {}, shared = {}, parts = {}, list = wings[key] }
                groups[key] = group
            end
        end
        if not group then
            if out then out[#out+1] = row end
        elseif row.section then
            if row == group.header then out[#out+1] = row end
        else
            local id = row.questID
            if not id or not group.seen[id] then
                if id then group.seen[id] = true end
                local wing = group.list.byID[id]
                local dest = group.shared
                if wing then
                    dest = group.parts[wing] or {}
                    group.parts[wing] = dest
                    row.inWing = true
                    row.text = row.text:gsub("%[LBRS%] ", ""):gsub("%[UBRS%] ", "")
                end
                dest[#dest+1] = row
            end
        end
    end
    if not out then return rows end
    local result = {}
    for _, row in ipairs(out) do
        result[#result+1] = row
        local g = groups[row.dungeonKey]
        if g then
            for _, q in ipairs(g.shared) do result[#result+1] = q end
            for _, wing in ipairs(g.list) do
                local part = g.parts[wing[1]]
                if part then
                    result[#result+1] = { text = "|cff91cfff" .. wing[1] .. "|r", indent = 6, wingLabel = true }
                    for _, q in ipairs(part) do result[#result+1] = q end
                end
            end
        end
    end
    return result
end

local function buildZoneQuestRows(showQItems, localDungeonQuests, groupedIDs)
    local rows = {}
    if not zoneQuestsEnabled() then return rows end
    local QL = C_QuestLog
    if not (QL and QL.GetNumQuestLogEntries and QL.GetInfo) then return rows end

    local okN, numEntries, numQuests = pcall(QL.GetNumQuestLogEntries)
    if not okN or not numEntries or numEntries <= 0 then return rows end

    -- Quests of tracked Dungeon / Attunement sections: by default also listed in their zone
    -- with a "[Dungeon]" / "[Chain]" tag; with showTrackedInZones off they're de-duped (only
    -- in their section). Open-world Dungeon prereqs always stay here with a "[Dungeon pre]" badge.
    local dgMain, dgPre = {}, {}
    if FP.Dungeons and FP.Dungeons.TrackedQuestRoles then dgMain, dgPre = FP.Dungeons.TrackedQuestRoles() end
    local allDgMain, allDgPre = {}, {}
    if FP.Dungeons and FP.Dungeons.AllQuestRoles then allDgMain, allDgPre = FP.Dungeons.AllQuestRoles() end
    local pinnedDg = (FP.db and FP.db.dungeons) or {}
    local pinnedDgNames, dgByNorm = {}, {}
    for _, dg in ipairs(FP.Dungeons and FP.Dungeons.LIST or {}) do
        local dn = normZone(dungeonName(dg.name))
        if dn then
            dgByNorm[dn] = dg
            dgByNorm[normZone(dg.name)] = dg
            if pinnedDg[dg.key] then pinnedDgNames[dn] = true end
        end
    end
    for _, dName in pairs(dgMain) do
        local dn = normZone(dungeonName(dName))
        if dn then pinnedDgNames[dn] = true end
    end
    local attMain = {}
    if FP.Attune and FP.Attune.TrackedQuestRoles then attMain = FP.Attune.TrackedQuestRoles() end
    local hiddenQ = FP.db and FP.db.tracker and FP.db.tracker.hiddenQuests or {}
    local alsoInZones = showTrackedInZonesEnabled()
    local unpinnedDgEntries = {} -- [dgKey] = { name = ..., hasMain = bool, quests = { { entry, isPre, questData }, ... } }

    local curZone = currentZoneName()
    local curZoneNorm = normZone(curZone)
    local curSubNorm = normZone(GetSubZoneText and GetSubZoneText() or nil)
    local curAreaID, px, py = currentAreaAndPos()

    local groups, groupOrder = {}, {}
    local holidayOn = holidayGroupEnabled()
    local function ensureGroup(zName, isCur, holidayIcon)
        local dg = not holidayIcon and dgByNorm[normZone(zName)]
        if dg then zName = dungeonName(dg.name) end
        local key = holidayIcon and "holiday" or (normZone(zName) or "other")
        local g = groups[key]
        if not g then
            g = { name = zName or "Other Quests", key = key, isCur = isCur and true or false, order = #groupOrder + 1, quests = {}, ready = 0, xpTotal = 0,
                  holidayIcon = holidayIcon, holidayNames = holidayIcon and {} or nil, byID = {} }
            groups[key] = g
            groupOrder[#groupOrder + 1] = g
        elseif isCur then
            g.isCur = true
        end
        if dg then g.dungeonKey, g.isDungeon = dg.key, true end
        return g
    end

    local headerZone = "Quests"
    local collapsedHeaders = {}
    local pendingCollapsedHdr = nil
    local seenQuests = 0
    local function flushPendingCollapsed()
        if pendingCollapsedHdr then
            collapsedHeaders[#collapsedHeaders + 1] = pendingCollapsedHdr
            pendingCollapsedHdr = nil
        end
    end
    for i = 1, numEntries do
        local okI, info = pcall(QL.GetInfo, i)
        if okI and info then
            if info.isHeader then
                flushPendingCollapsed()
                if info.title and info.title ~= "" then headerZone = info.title end
                if info.isCollapsed and info.title and info.title ~= "" then
                    pendingCollapsedHdr = info.title
                end
            elseif info.questID and info.questID > 0 then
                if not info.isHidden then
                    -- A visible quest appeared under this header, so this header is NOT hiding quests!
                    pendingCollapsedHdr = nil
                    seenQuests = seenQuests + 1
                    local qid = info.questID
                    local inSection = dgMain[qid] or attMain[qid]
                    if (alsoInZones or not inSection) and not hiddenQ[qid] and not groupedIDs[qid] and not (localDungeonQuests and localDungeonQuests[qid]) then
                    local isComplete = safeCall(QL.IsComplete, qid) and true or false
                    local isFailed = (info.isFailed or safeCall(QL.IsFailed, qid)) and true or false
                    local objs = safeCall(QL.GetQuestObjectives, qid)
                    objs = type(objs) == "table" and objs or {}
                    local xp = 0
                    if GetQuestLogRewardXP then
                        local okX, val = pcall(GetQuestLogRewardXP, qid)
                        if okX and type(val) == "number" and val > 0 then xp = val end
                    end
                    if xp == 0 and FP.Dungeons and FP.Dungeons.QuestXP then
                        xp = FP.Dungeons.QuestXP(qid) or 0
                    end

                    local logZone = headerZone
                    local logZoneNorm = normZone(logZone)
                    local nav = questNavInfo(qid, isComplete, objs, curAreaID, curZoneNorm, logZoneNorm, px, py)

                    -- Smart destination grouping:
                    -- When Group by Destination Zone is ON (default), file every quest under the zone
                    -- of its current objective (or turn-in NPC once complete), so a Tanaris quest
                    -- sending you to Winterspring shows right under Winterspring before you even fly!
                    local inCurByLog = (curZoneNorm ~= nil and logZoneNorm == curZoneNorm)
                        or (curSubNorm ~= nil and logZoneNorm == curSubNorm)
                    local inCurByNav = nav and nav.inCurZone and true or false
                    local inCurByText = false
                    if not inCurByLog and not inCurByNav and curZoneNorm and #curZoneNorm >= 4 then
                        for _, o in ipairs(objs) do
                            if not o.finished and type(o.text) == "string" and o.text:lower():find(curZoneNorm, 1, true) then
                                inCurByText = true
                                break
                            end
                        end
                    end
                    local byDest = groupByDestEnabled()
                    local groupName, promoted, isCurGroup
                    local honorQuest = focus and focus.mode == "pvp" and (qid == 8367 or qid == 8388)
                    local localMark = honorQuest and not isComplete and not isFailed
                        and neededHonorMark(curZoneNorm, objs)
                    if localMark then
                        groupName, promoted, isCurGroup = curZone, logZoneNorm ~= curZoneNorm, true
                        -- Keep the focused row compact and avoid pointing at a distant warbringer.
                        objs, nav = { localMark }, nil
                    elseif byDest and nav and nav.zoneName and nav.zoneName ~= "" and not nav.genericDrop then
                        local destNorm = normZone(nav.zoneName)
                        groupName = nav.zoneName
                        promoted = (destNorm ~= logZoneNorm)
                        isCurGroup = (curZoneNorm ~= nil and destNorm == curZoneNorm)
                            or (curSubNorm ~= nil and destNorm == curSubNorm)
                    else
                        promoted = (not inCurByLog) and ((inCurByNav and not (nav and nav.genericDrop)) or (inCurByText and not honorQuest)) and (curZone ~= nil)
                        groupName = promoted and curZone or logZone
                        isCurGroup = inCurByLog or promoted
                    end

                    local holidayName, holidayIcon
                    if holidayOn and not localMark then
                        holidayName, holidayIcon = G.HolidayFor(logZone, info.title)
                    end
                    if holidayName then
                        groupName, promoted, isCurGroup = holidayName, false, false
                    end
                    -- If this dungeon is already pinned as its own Dungeon section at the top of
                    -- the tracker, don't spawn a second duplicate zone header with the same dungeon
                    -- name below it (quests whose next step/turn-in is in an outside zone still
                    -- appear under that outside zone tagged with [Dungeon]).
                    local destDg = dgByNorm[normZone(groupName)]
                    if destDg then groupName = dungeonName(destDg.name) end
                    local dupPinnedDg = (not holidayName) and (dgMain[qid] ~= nil)
                        and pinnedDgNames[normZone(groupName)]
                    local qEntry = {
                        id = qid,
                        logIdx = i,
                        title = info.title or ("Quest " .. qid),
                        level = info.level or 0,
                        suggestedGroup = info.suggestedGroup or 0,
                        isComplete = isComplete,
                        isFailed = isFailed,
                        objs = objs,
                        xp = xp,
                        logZone = logZone,
                        promoted = promoted,
                        prereqOf = dgPre[qid],
                        dungeonOf = dgMain[qid],
                        attuneOf = (not dgMain[qid]) and attMain[qid] or nil,
                        nav = nav,
                        useItem = showQItems and specialItemForLogIdx(i) or nil,
                    }
                    if not dupPinnedDg then
                        local g = ensureGroup(groupName, isCurGroup, holidayIcon)
                        if holidayName and holidayName ~= "Holiday Event" and not g.holidayNames[holidayName] then
                            g.holidayNames[holidayName] = holidayIcon
                            g.holidayNames[#g.holidayNames + 1] = holidayName
                        end
                        if not g.byID[qid] then
                            g.byID[qid] = qEntry
                            if isComplete then g.ready = g.ready + 1 end
                            g.xpTotal = g.xpTotal + xp
                            g.quests[#g.quests + 1] = qEntry
                        end
                    end
                    -- Keep copies of related quests & prerequisites under their unpinned dungeon group
                    -- so dungeon quests never vanish from the dungeon section when ready to turn in
                    -- (or when logged under another city/zone, like Serpentbloom in Thunder Bluff).
                    local function collectUnpinned(roles, isPre)
                        if not roles then return end
                        for _, role in ipairs(roles) do
                            if not pinnedDg[role.key] then
                                local bucket = unpinnedDgEntries[role.key]
                                if not bucket then
                                    bucket = { key = role.key, name = dungeonName(role.name), hasMain = false, quests = {}, seen = {} }
                                    unpinnedDgEntries[role.key] = bucket
                                end
                                if not isPre then bucket.hasMain = true end
                                if not bucket.seen[qid] then
                                    bucket.seen[qid] = true
                                    bucket.quests[#bucket.quests + 1] = { entry = qEntry, isPre = isPre, quest = role.quest }
                                end
                            end
                        end
                    end
                    collectUnpinned(allDgMain[qid], false)
                    collectUnpinned(allDgPre[qid], true)
                    -- Fallback for uncatalogued/new Forever dungeon quests logged under a dungeon header.
                    local logDg = logZoneNorm and dgByNorm[logZoneNorm]
                    if logDg and not pinnedDg[logDg.key] then
                        collectUnpinned({ { key = logDg.key, name = logDg.name } }, false)
                    end
                    end
                end
            end
        end
    end
    flushPendingCollapsed()
    -- Copy related quests & prerequisites into each active unpinned dungeon group so none disappear
    -- when ready to turn in outside or when their Quest Log header is a capital city.
    for _, bucket in pairs(unpinnedDgEntries) do
        local dgNorm = normZone(bucket.name)
        local inDgNow = (curZoneNorm ~= nil and dgNorm == curZoneNorm)
        if bucket.hasMain or (dgNorm and groups[dgNorm]) or inDgNow then
            local dgGroup = ensureGroup(bucket.name, inDgNow, nil)
            dgGroup.isDungeon, dgGroup.dungeonKey = true, bucket.key
            for _, item in ipairs(bucket.quests) do
                local src = item.entry
                local qData = item.quest
                local tiInfo
                if not src.nav and FP.Dungeons and FP.Dungeons.QuestTurnIn then
                    local ti = FP.Dungeons.QuestTurnIn(src.id)
                    if ti then
                        local areaID = areaIDForMap(ti.map)
                        local zNorm = normZone(ti.zone)
                        local inCur = (curZoneNorm and zNorm == curZoneNorm) or false
                        tiInfo = {
                            areaID = areaID, uiMap = ti.map, x = ti.x, y = ti.y,
                            zoneName = ti.zone, subZone = hubSubZoneForPoint(areaID, ti.x, ti.y),
                            inCurZone = inCur, label = ti.name or "Turn-in NPC", kind = "Turn in",
                        }
                    end
                end
                local existing = dgGroup.byID[src.id]
                if not existing then
                    local copy = {}
                    for k, v in pairs(src) do copy[k] = v end
                    copy.promoted = false
                    copy.inDungeonCopy = true
                    copy.isDungeonPre = item.isPre or nil
                    if item.isPre and not copy.prereqOf then copy.prereqOf = bucket.name end
                    if tiInfo and not copy.nav then copy.nav = tiInfo end
                    if qData then copy.dgQuest = qData end
                    dgGroup.byID[src.id] = copy
                    dgGroup.quests[#dgGroup.quests + 1] = copy
                    if copy.isComplete then dgGroup.ready = dgGroup.ready + 1 end
                    dgGroup.xpTotal = dgGroup.xpTotal + (copy.xp or 0)
                else
                    if qData then existing.dgQuest = qData end
                    if tiInfo and not existing.nav then existing.nav = tiInfo end
                    if item.isPre then existing.isDungeonPre = true end
                end
            end
        end
    end
    -- If C_QuestLog already returned every quest in the log (e.g. Forever 1.60.1 / Midnight 12.0
    -- exposes quests even under collapsed Blizzard Quest Log headers), nothing is hidden!
    if numQuests and numQuests > 0 and seenQuests >= numQuests then
        collapsedHeaders = {}
    end

    if #groupOrder == 0 and #collapsedHeaders == 0 then return rows end

    -- Float the player's current zone to the very top; sort remaining destination zones alphabetically when grouping by destination.
    local byDestSort = groupByDestEnabled()
    table.sort(groupOrder, function(a, b)
        local ah, bh = a.holidayIcon ~= nil, b.holidayIcon ~= nil
        if ah ~= bh then return ah end
        if a.isCur ~= b.isCur then return a.isCur end
        if byDestSort then return (a.name or "") < (b.name or "") end
        return a.order < b.order
    end)

    local maxXP = (UnitXPMax and UnitXPMax("player")) or 0
    for _, g in ipairs(groupOrder) do
        -- Sort quests inside each zone: ready to turn in first, then level ascending.
        table.sort(g.quests, function(a, b)
            if a.isComplete ~= b.isComplete then return a.isComplete end
            if a.level ~= b.level then return a.level < b.level end
            return a.title < b.title
        end)

        local total = #g.quests
        local acHex = accentHex()
        local countStr = g.ready > 0
            and string.format("%s%d|r/%d ready", acHex, g.ready, total)
            or string.format("%d active", total)
        local hereTag = g.isCur and not focus and "  |cff6e7888· here|r" or ""
        local isHoliday = g.holidayIcon ~= nil
        if isHoliday then
            local names = g.holidayNames
            g.name = (#names == 1 and names[1]) or (#names == 0 and "Holiday Event") or "Holiday Events"
            if #names == 1 then g.holidayIcon = names[names[1]] end
        end
        local secKey = isHoliday and "holiday" or ("zone:" .. g.name)
        local tipLines = {
            string.format("%d active quest%s (%d ready to turn in).", total, total == 1 and "" or "s", g.ready),
        }
        if isHoliday then
            tipLines[#tipLines + 1] = "|cff4de6c8Holiday quests stay together here|r; each one shows where to go. Turn it off in the tracker menu (the three-line button: Holiday quests together)."
        elseif byDestSort then
            tipLines[#tipLines + 1] = "|cff4de6c8Grouped by destination zone:|r shows quests whose current step or turn-in is in " .. g.name .. " (toggle it in the tracker menu, the three-line button: Quests)."
        else
            tipLines[#tipLines + 1] = "|cff9aa4b4Grouped by Quest Log zone.|r Turn on 'Group by destination zone' in the tracker menu (the three-line button: Quests) to group by where your next step is."
        end
        if g.xpTotal > 0 then
            local pct = maxXP > 0 and string.format(" (%.0f%% of lvl)", (g.xpTotal / maxXP) * 100) or ""
            tipLines[#tipLines + 1] = (isHoliday and "Quest XP: |cffb48eff" or "Zone quest XP: |cffb48eff") .. formatNum(g.xpTotal) .. " XP" .. pct .. "|r"
        end
        tipLines[#tipLines + 1] = "|cff8a909eLeft-click: expand/collapse.|r"

        -- Surface the primary hub town (Booty Bay, Gadgetzan, Everlook, Light's Hope, etc.)
        -- on the zone header — capped at 1 hub and <=32 chars combined so headers stay a crisp single line.
        local primaryHub = nil
        for _, q in ipairs(g.quests) do
            local sz = q.nav and q.nav.subZone
            if sz and normZone(sz) ~= normZone(g.name) then
                primaryHub = sz
                break
            end
        end
        local hubTag = (primaryHub and (#(g.name or "") + #primaryHub) <= 32)
            and (" |cffe5a95c· " .. primaryHub .. "|r") or ""
        local zIcon = (FP.Theme and FP.Theme.IconTag and FP.Theme.ICON)
            and (FP.Theme.IconTag(g.holidayIcon or (g.isDungeon and FP.Theme.ICON.DUNGEON) or FP.Theme.ICON.ZONE, 12) .. " ") or ""
        if isHoliday or wings[g.dungeonKey] then hubTag = "" end
        rows[#rows + 1] = {
            text = string.format("%s%s%s|r%s  |cff9aa4b4%s|r%s", zIcon, acHex, g.name, hubTag, countStr, hereTag),
            section = true,
            secKey = secKey,
            secIsZone = not isHoliday or nil,
            dungeonKey = g.dungeonKey,
            secIsHoliday = isHoliday or nil,
            zoneCount = total,
            compactTitle = string.format("%s%s%s|r  |cffb4c0cf%s|r", zIcon, acHex, g.name, countStr),
            secIsCurZone = g.isCur,
            progCur = g.ready,
            progMax = total,
            tip = g.name .. " quests",
            tipBody = table.concat(tipLines, "\n"),
        }

        for _, q in ipairs(g.quests) do
            local tag = questTagSuffix(q.id, q.suggestedGroup)
            local lvlBadge = q.level > 0 and string.format("%s[%d%s]|r ", questColorHex(q.level), q.level, tag) or ""
            local failBadge = q.isFailed and "|cffff4d4d[FAILED]|r " or ""
            local donePip = (q.isComplete and not q.isFailed and FP.Theme and FP.Theme.IconTag and FP.Theme.ICON)
                and (FP.Theme.IconTag(FP.Theme.ICON.QUEST_TURN, 12) .. " ") or ""
            local titleStr = q.isFailed and ("|cffff6b6b" .. q.title .. "|r")
                or (q.isComplete and ("|cff33f29e" .. q.title .. "|r") or ("|cffffd200" .. q.title .. "|r"))
            local preBadge = (g.isDungeon and q.isDungeonPre and " |cff9d85d6[Prereq]|r")
                or (q.prereqOf and (" |cff9d85d6[" .. q.prereqOf .. " pre]|r"))
                or (q.dungeonOf and (" |cff6bb0ff[" .. q.dungeonOf .. "]|r"))
                or (q.attuneOf and (" |cffb18ce0[" .. q.attuneOf .. "]|r"))
                or ""
            local xpBadge = FP.XPBadge and FP.XPBadge(q.xp) or ""

            local subParts = {}
            if q.isFailed then
                subParts[#subParts + 1] = "|cffff6b6bQuest failed — abandon & retake|r"
            elseif q.isComplete then
                if q.nav and q.nav.label then
                    local whereWord = (q.nav.inCurZone and not g.isDungeon) and "Turn in here" or "Turn in"
                    local place = q.nav.subZone or q.nav.zoneName
                    local zBit = place and (g.isDungeon or not q.nav.inCurZone or q.nav.subZone)
                        and (" · |cffe5a95c" .. place .. "|r") or ""
                    subParts[#subParts + 1] = string.format("|cff33f29e%s:|r |cffdce3ee%s|r%s", whereWord, q.nav.label, zBit)
                else
                    subParts[#subParts + 1] = "|cff33f29eQuest Complete!|r"
                end
            else
                for _, o in ipairs(q.objs) do
                    local line = FP.FormatObjective and FP.FormatObjective(o)
                    if line then subParts[#subParts + 1] = line end
                end
                if #subParts == 0 then
                    local dbQ = getQuestStaticDB(q.id)
                    if dbQ and dbQ.objectivesText and dbQ.objectivesText ~= "" then
                        subParts[#subParts + 1] = "|cffdce3ee" .. dbQ.objectivesText .. "|r"
                    end
                end
                if g.isDungeon and q.dgQuest then
                    local tiDest = q.dgQuest.turnin or q.dgQuest.where
                    if tiDest and tiDest[4] and tiDest[2] then
                        local zName = tiDest[1] and (tiDest[1][3] or "") or ""
                        subParts[#subParts + 1] = "|cff7c8594Turn in:|r |cffc8d0dc" .. tiDest[4] .. "|r"
                            .. (zName ~= "" and (" · |cffe5a95c" .. zName .. "|r") or "")
                    end
                end
                if q.nav and q.nav.zoneName and not q.nav.inCurZone and normZone(q.nav.zoneName) ~= normZone(g.name) then
                    subParts[#subParts + 1] = "|cffe5a95c-> " .. (isHoliday and q.nav.subZone or q.nav.zoneName) .. "|r"
                        .. ((isHoliday and q.nav.subZone and normZone(q.nav.subZone) ~= normZone(q.nav.zoneName))
                            and (" |cff9aa4b4(" .. q.nav.zoneName .. ")|r") or "")
                elseif isHoliday and q.nav and q.nav.inCurZone then
                    subParts[#subParts + 1] = "|cff33f29e-> here|r"
                end
            end
            if q.promoted then
                subParts[#subParts + 1] = "|cff6bb0ff(from " .. q.logZone .. ")|r"
            end

            local tipBodyParts = {}
            if isHoliday then
                tipBodyParts[#tipBodyParts + 1] = "|cff4de6c8" .. g.name .. " quest|r (Quest Log: " .. (q.logZone or "?") .. ")."
            end
            if q.prereqOf then
                tipBodyParts[#tipBodyParts + 1] = "|cffb894ffPrerequisite for " .. q.prereqOf .. " dungeon quests.|r"
            end
            if q.dungeonOf then
                tipBodyParts[#tipBodyParts + 1] = "|cff6bb0ffA " .. q.dungeonOf .. " dungeon quest|r: also listed in the tracker's "
                    .. q.dungeonOf .. " section."
            elseif q.attuneOf then
                tipBodyParts[#tipBodyParts + 1] = "|cffb18ce0Part of the " .. q.attuneOf .. " attunement|r: also listed in the tracker's attunement section."
            end
            if q.promoted then
                local whyHere = q.isComplete and "your turn-in NPC is in " or "your current objective is in "
                tipBodyParts[#tipBodyParts + 1] = "|cff6bb0ffOrigin:|r " .. q.logZone .. " (Quest Log)"
                tipBodyParts[#tipBodyParts + 1] = "|cff33f29eShown under " .. g.name .. "|r because " .. whyHere .. g.name .. " (toggle it in the tracker menu, the three-line button: Group by destination zone)."
            end
            if q.xp > 0 then
                tipBodyParts[#tipBodyParts + 1] = "Reward XP: |cffb48eff" .. formatNum(q.xp) .. " XP|r"
            end
            if q.nav and (q.nav.areaID or q.nav.uiMap) and q.nav.x and q.nav.y then
                local locStr = q.nav.subZone and (q.nav.subZone .. ", " .. (q.nav.zoneName or "")) or (q.nav.zoneName or "")
                tipBodyParts[#tipBodyParts + 1] = string.format("%s: |cffffffff%s|r (|cffe5a95c%s|r %.1f, %.1f)",
                    q.nav.kind or "Target", q.nav.label or "", locStr, q.nav.x, q.nav.y)
                tipBodyParts[#tipBodyParts + 1] = "|cffbcc3cfLeft-click: set map arrow  ·  Ctrl-click: quest details  ·  Shift-click: link  ·  Right-click: share and more.|r"
            else
                tipBodyParts[#tipBodyParts + 1] = "|cffbcc3cfLeft-click: quest details  ·  Shift-click: link  ·  Right-click: share and more.|r"
            end

            local qRef, navRef = q, q.nav
            rows[#rows + 1] = {
                text = failBadge .. donePip .. lvlBadge .. titleStr .. preBadge .. xpBadge,
                sub = #subParts > 0 and table.concat(subParts, "\n") or nil,
                indent = 8,
                questID = q.id,
                questNav = navRef,
                rail = q.isFailed and "failed" or (q.isComplete and "done" or (q.prereqOf and "prereq" or "active")),
                useItem = q.useItem,
                tip = q.title,
                tipBody = table.concat(tipBodyParts, "\n"),
                onClick = function()
                    if IsShiftKeyDown and IsShiftKeyDown() then
                        linkQuestInChat(qRef.id, qRef.title)
                    elseif IsControlKeyDown and IsControlKeyDown() then
                        openQuestInLog(qRef.logIdx, qRef.id, navRef, qRef.title)
                    elseif navRef and (navRef.areaID or navRef.uiMap) and navRef.x and navRef.y and FP.Trade and FP.Trade.Waypoint then
                        FP.Trade.Waypoint(qRef.title, navRef.label or navRef.kind or "", navRef.areaID, navRef.x, navRef.y, navRef.zoneName, navRef.uiMap)
                    else
                        openQuestInLog(qRef.logIdx, qRef.id, navRef, qRef.title)
                    end
                end,
                onRightClick = function(anchor) showQuestContextMenu(qRef, navRef, anchor) end,
            }
        end
    end
    if #collapsedHeaders > 0 then
        local hdrList = table.concat(collapsedHeaders, ", ")
        rows[#rows + 1] = {
            section = true,
            secKey = "_collapsedLog",
            text = string.format("|cffffd240+ %d collapsed Quest Log header%s|r |cff9aa4b4(click to expand)|r",
                #collapsedHeaders, #collapsedHeaders == 1 and "" or "s"),
            sub = "|cff8a909eHidden in Quest Log (L): " .. hdrList .. "|r",
            rail = "active",
            tip = "Collapsed Quest Log headers",
            tipBody = "Blizzard's Quest Log hides quests inside collapsed zone headers (" .. hdrList .. ").\nClick to expand all headers so EZGG can track them.",
            onClick = function()
                if ExpandQuestHeader then
                    pcall(ExpandQuestHeader, 0)
                elseif C_QuestLog and C_QuestLog.ExpandQuestHeader then
                    pcall(C_QuestLog.ExpandQuestHeader, 0)
                end
                FP:Schedule("goals", 0.15, G.Update)
            end,
        }
    end
    return rows
end

function G.DebugQuest(query)
    local QL = C_QuestLog
    if not (QL and QL.GetNumQuestLogEntries and QL.GetInfo) then
        FP:Print("Tracker Debug: C_QuestLog unavailable.")
        return
    end
    local qLow = (query and query ~= "") and query:lower() or nil
    local okN, nE, nQ = pcall(QL.GetNumQuestLogEntries)
    local dgMain = (FP.Dungeons and FP.Dungeons.TrackedQuestRoles and select(1, FP.Dungeons.TrackedQuestRoles())) or {}
    local attMain = (FP.Attune and FP.Attune.TrackedQuestRoles and FP.Attune.TrackedQuestRoles()) or {}
    if showTrackedInZonesEnabled() then dgMain, attMain = {}, {} end -- nothing is de-duped
    local hiddenQ = (FP.db and FP.db.tracker and FP.db.tracker.hiddenQuests) or {}
    local shownInTracker = {}
    local rawInTracker = {}
    if tracker and tracker._raw then
        local curSec = "?"
        for _, r in ipairs(tracker._raw) do
            if r.section then curSec = (r.secKey or r.text or "?") end
            if r.questID then rawInTracker[r.questID] = curSec end
        end
    end
    if tracker and tracker._out then
        local curSec = "?"
        for _, r in ipairs(tracker._out) do
            if r.section then curSec = (r.secKey or r.text or "?") end
            if r.questID then shownInTracker[r.questID] = curSec end
        end
    end
    FP:Print(string.format("Tracker Debug: entries=%s numQuests=%s curZone=%s (filter=%s)",
        tostring(nE), tostring(nQ), tostring(currentZoneName() or "?"), tostring(qLow or "all")))
    local hdr, hdrCol, hits = "?", false, 0
    for i = 1, (okN and nE or 0) do
        local okI, info = pcall(QL.GetInfo, i)
        if okI and info then
            if info.isHeader then
                hdr = info.title or "?"
                hdrCol = info.isCollapsed and true or false
            elseif info.questID and info.questID > 0 then
                local title = info.title or ("Quest " .. info.questID)
                if (not qLow) or title:lower():find(qLow, 1, true) or tostring(info.questID) == qLow or hdr:lower():find(qLow, 1, true) then
                    hits = hits + 1
                    if hits <= 15 then
                        local qid = info.questID
                        local where = (shownInTracker[qid] and (shownInTracker[qid] .. " [EXPANDED]"))
                            or (rawInTracker[qid] and (rawInTracker[qid] .. " [COLLAPSED — click header to expand]"))
                            or (dgMain[qid] and ("dedup:dg:" .. tostring(dgMain[qid])))
                            or (attMain[qid] and ("dedup:att:" .. tostring(attMain[qid])))
                            or (hiddenQ[qid] and "hiddenByUser")
                            or (info.isHidden and "isHidden=true")
                            or "NOT_IN_TRACKER"
                        FP:Print(string.format("  [%d] %s | logHdr=%s(col=%s) hidden=%s -> %s",
                            qid, title, hdr, tostring(hdrCol), tostring(info.isHidden), tostring(where)))
                    end
                end
            end
        end
    end
    if hits == 0 then
        FP:Print("  No matching quests found in C_QuestLog (check if it's in your Quest Log L or inside a collapsed header).")
    end
end

function G.ApplyStyle()
    if tracker and FP.db then
        G.Update()
    elseif tracker and tracker._out and layoutTracker then
        layoutTracker()
    end
end

---------------------------------------------------------------------------
-- Party Quest Sync (FP.PartySync)
-- Syncs active quest progress across party/raid members using EZGG
-- over WoW's lightweight addon channel ("EZGGQSync"). Surfaces on the HUD tracker,
-- mob tooltips, and /ezgg dungeons (with 1-click Share missing quests).
---------------------------------------------------------------------------
local PS = {}
FP.PartySync = PS

local SYNC_PREFIX = "EZGGQSync"
local peers = {}        -- [name-realm] = { quests = { [qid] = { complete = bool, objs = { {cur,req}, ... } } }, seenAt = t }
local lastSent = {}     -- [qid] = encoded string last broadcast
local lastFullAt = 0
local lastReqAt = 0
local lastRosterSize = 0

-- Quest names and objective text travel on their own prefix, only when a teammate
-- asks for a quest they don't have (N:), so the progress channel stays small.
local INFO_PREFIX = "EZGGQInfo"
local INFO_GAP = 0.5    -- seconds between I: replies: stays under the addon message throttle
local questInfo = {}    -- [qid] = { title = "...", objs = { { t = "m", label = "Kobold Vermin" }, ... } }
local infoQueued, infoSentAt, infoNextAt = {}, {}, 0
local wanted, wantedAt = {}, {}

local function syncEnabled()
    return not (FP.db and FP.db.partySync == false)
end

-- Group messages normally include a normalized realm. Supply our own
-- realm when the client omits it for local characters.
local function peerKey(name, realm)
    if type(name) ~= "string" or name == "" then return nil end
    if name:find("-", 1, true) then return name end
    if not realm or realm == "" then realm = GetNormalizedRealmName and GetNormalizedRealmName() end
    if realm and realm ~= "" then return name .. "-" .. realm:gsub("%s+", "") end
    return name
end

local function unitKey(unit)
    local getName = UnitFullName or UnitName
    if getName then return peerKey(getName(unit)) end
end

local function syncChannel()
    if IsInGroup and LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then
        return "INSTANCE_CHAT"
    elseif IsInRaid and IsInRaid() then
        return "RAID"
    elseif IsInGroup and IsInGroup() then
        return "PARTY"
    end
    return nil
end

local function sendSync(msg)
    if not (syncEnabled() and msg and C_ChatInfo and C_ChatInfo.SendAddonMessage) then return false end
    local ch = syncChannel()
    if not ch then return false end
    pcall(C_ChatInfo.SendAddonMessage, SYNC_PREFIX, msg, ch)
    return true
end

local function rosterSet()
    local set, count = {}, 0
    local inRaid = IsInRaid and IsInRaid()
    local prefix = inRaid and "raid" or "party"
    local limit = inRaid and 40 or 4
    if UnitExists and UnitName then
        for i = 1, limit do
            local u = prefix .. i
            if UnitExists(u) then
                local nm = unitKey(u)
                if nm then
                    set[nm] = u
                    count = count + 1
                end
            end
        end
    end
    return set, count
end

local function peerColorHex(name)
    local set = rosterSet()
    local u = set[name]
    if u and UnitClass and RAID_CLASS_COLORS then
        local _, cls = UnitClass(u)
        local c = cls and RAID_CLASS_COLORS[cls]
        if c and c.r then
            return string.format("|cff%02x%02x%02x",
                math.floor(c.r * 255 + 0.5),
                math.floor(c.g * 255 + 0.5),
                math.floor(c.b * 255 + 0.5))
        end
    end
    return "|cffa8d4ff"
end

local function encodeQuest(qid, st)
    local parts = {}
    for _, o in ipairs(st.objs or {}) do
        parts[#parts + 1] = string.format("%d/%d", o[1] or 0, o[2] or 0)
    end
    return string.format("%d=%d:%s", qid, st.complete and 1 or 0, table.concat(parts, ","))
end

local function decodeQuest(token)
    local qidStr, doneStr, objStr = token:match("^(%d+)=(%d):(.*)$")
    local qid = tonumber(qidStr)
    if not qid then return nil end
    local objs = {}
    if objStr and objStr ~= "" then
        for c, r in objStr:gmatch("(%d+)/(%d+)") do
            objs[#objs + 1] = { tonumber(c) or 0, tonumber(r) or 0 }
        end
    end
    return qid, { complete = (doneStr == "1"), objs = objs }
end

local function scanMyQuests()
    local out = {}
    local QL = C_QuestLog
    if not (QL and QL.GetNumQuestLogEntries and QL.GetInfo) then return out end
    local n = safeCall(QL.GetNumQuestLogEntries) or 0
    for i = 1, n do
        local info = safeCall(QL.GetInfo, i)
        local qid = info and not info.isHeader and not info.isHidden and info.questID
        if qid and qid > 0 then
            local comp = safeCall(QL.IsComplete, qid) and true or false
            local rawObjs = safeCall(QL.GetQuestObjectives, qid)
            local objs, labels = {}, {}
            for _, o in ipairs(type(rawObjs) == "table" and rawObjs or {}) do
                local req = o.numRequired or 0
                local cur = o.numFulfilled or (o.finished and math.max(req, 1) or 0)
                if req > 0 or o.finished then
                    objs[#objs + 1] = { cur, req > 0 and req or 1 }
                    labels[#labels + 1] = { t = o.type, text = o.text }
                end
            end
            out[qid] = { complete = comp, objs = objs, title = info.title, labels = labels }
        end
    end
    return out
end

local function cutUtf8(str, max)
    if #str <= max then return str end
    str = str:sub(1, max)
    local i = #str
    while i > 0 and str:byte(i) >= 0x80 and str:byte(i) < 0xC0 do i = i - 1 end
    if i > 0 then
        local b = str:byte(i)
        local need = (b >= 0xF0 and 4) or (b >= 0xE0 and 3) or (b >= 0xC0 and 2) or 1
        if #str - i + 1 < need then str = str:sub(1, i - 1) end
    end
    return str
end

local function cleanText(v, max)
    if type(v) ~= "string" or (issecretvalue and issecretvalue(v)) then return "" end
    return cutUtf8((v:gsub("[~\r\n|]", " ")), max)
end

local OBJ_TYPE = { monster = "m", object = "o", item = "i" }

local function objectiveLabel(text)
    if type(text) ~= "string" or (issecretvalue and issecretvalue(text)) then return nil end
    local QM = FP.QuestMarks
    if QM and QM.ObjectiveName then return QM.ObjectiveName(text) end
    return (text:gsub("%s*:?%s*%d+%s*/%s*%d+%s*$", ""):gsub("%s+slain$", ""))
end

-- "I:<qid>~<title>~<type><label>~..." with one label per synced objective, in order.
function PS.EncodeInfo(qid, st)
    local msg = "I:" .. qid .. "~" .. cleanText(st.title, 60)
    for _, l in ipairs(st.labels or {}) do
        local piece = "~" .. (OBJ_TYPE[l.t] or "x")
        local room = 250 - #msg - #piece
        if room < 0 then break end
        msg = msg .. piece .. cleanText(objectiveLabel(l.text), math.min(48, room))
    end
    return msg
end

local function sendInfoMsg(msg)
    local ch = syncChannel()
    if not (ch and msg and C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
    pcall(C_ChatInfo.SendAddonMessage, INFO_PREFIX, msg, ch)
end

-- Reply with one quest's name and objectives, spaced out so a long list never trips the throttle.
local function queueInfo(qid)
    local now = GetTime and GetTime() or 0
    if infoQueued[qid] or (infoSentAt[qid] and now - infoSentAt[qid] < 20) then return end
    infoQueued[qid] = true
    local delay = math.max(0, infoNextAt - now)
    infoNextAt = now + delay + INFO_GAP
    local function send()
        infoQueued[qid] = nil
        infoSentAt[qid] = GetTime and GetTime() or 0
        local st = scanMyQuests()[qid]
        if st and syncEnabled() then sendInfoMsg(PS.EncodeInfo(qid, st)) end
    end
    if delay > 0 and C_Timer and C_Timer.After then C_Timer.After(delay, send) else send() end
end

-- Ask for the names of teammates' quests that aren't in our own log.
local function sendWants()
    if not (syncEnabled() and syncChannel()) then wanted = {} return end
    local mine = scanMyQuests()
    local now = GetTime and GetTime() or 0
    local list = {}
    for qid in pairs(wanted) do
        if not mine[qid] and not questInfo[qid] then
            wantedAt[qid] = now
            list[#list + 1] = tostring(qid)
        end
    end
    wanted = {}
    table.sort(list)
    local cur = ""
    for _, q in ipairs(list) do
        if #cur + #q + 1 > 220 then
            sendInfoMsg("N:" .. cur)
            cur = q
        else
            cur = (cur == "") and q or (cur .. "," .. q)
        end
    end
    if cur ~= "" then sendInfoMsg("N:" .. cur) end
end

local function wantInfo(qid)
    if questInfo[qid] then return end
    local now = GetTime and GetTime() or 0
    if wantedAt[qid] and now - wantedAt[qid] < 30 then return end
    wanted[qid] = true
    FP:Schedule("ps_want", 1.5, sendWants)
end

function PS.DecodeInfo(msg)
    local qid, rest = msg:match("^I:(%d+)~(.*)$")
    qid = tonumber(qid)
    if not qid then return nil end
    local parts = {}
    for piece in (rest .. "~"):gmatch("(.-)~") do parts[#parts + 1] = piece end
    local info = { title = parts[1] ~= "" and parts[1] or nil, objs = {} }
    for i = 2, #parts do
        local label = parts[i]:sub(2)
        info.objs[i - 1] = { t = parts[i]:sub(1, 1), label = label ~= "" and label or nil }
    end
    return qid, info
end

function PS.OnInfoMessage(msg, sender)
    if not syncEnabled() or type(msg) ~= "string" then return end
    local who = peerKey(sender)
    if not who or who == unitKey("player") or not rosterSet()[who] then return end
    if msg:sub(1, 2) == "N:" then
        local mine = scanMyQuests()
        for q in msg:sub(3):gmatch("%d+") do
            local qid = tonumber(q)
            if qid and mine[qid] then queueInfo(qid) end
        end
    elseif msg:sub(1, 2) == "I:" then
        local qid, info = PS.DecodeInfo(msg)
        if qid then
            questInfo[qid] = info
            FP:Schedule("ps_ui", 0.25, function()
                G.Update()
                if FP.Dungeons and FP.Dungeons.Update then FP.Dungeons.Update() end
            end)
        end
    end
end

function PS.QuestInfo(qid) return questInfo[qid] end

function PS.BroadcastFull(force)
    if not syncEnabled() or not syncChannel() then return end
    local now = GetTime and GetTime() or 0
    if not force and (now - lastFullAt) < 8 then return end
    lastFullAt = now
    local mine = scanMyQuests()
    local tokens = {}
    lastSent = {}
    for qid, st in pairs(mine) do
        local enc = encodeQuest(qid, st)
        lastSent[qid] = enc
        tokens[#tokens + 1] = enc
    end
    table.sort(tokens)
    -- Pack into <= 220-byte chunks to stay comfortably inside WoW's 255-byte addon message cap.
    local chunks, cur = {}, ""
    for _, tok in ipairs(tokens) do
        local sep = (cur == "") and "" or ";"
        if #cur + #sep + #tok > 215 then
            chunks[#chunks + 1] = cur
            cur = tok
        else
            cur = cur .. sep .. tok
        end
    end
    if cur ~= "" or #chunks == 0 then chunks[#chunks + 1] = cur end
    local tot = #chunks
    for idx, body in ipairs(chunks) do
        sendSync(string.format("B:%d/%d:%s", idx, tot, body))
    end
end

function PS.BroadcastDiff()
    if not syncEnabled() or not syncChannel() then return end
    local mine = scanMyQuests()
    for qid, st in pairs(mine) do
        local enc = encodeQuest(qid, st)
        if lastSent[qid] ~= enc then
            lastSent[qid] = enc
            sendSync("Q:" .. enc)
        end
    end
    for qid in pairs(lastSent) do
        if not mine[qid] then
            lastSent[qid] = nil
            sendSync("R:" .. tostring(qid))
        end
    end
end

function PS.RequestSync(verbose)
    if not syncEnabled() then
        if verbose then FP:Print("Party quest sync is off (turn it on in /ezgg options).") end
        return
    end
    if not syncChannel() then
        if verbose then FP:Print("Party quest sync: join a party or raid to sync quest progress with teammates running EZGG.") end
        return
    end
    local now = GetTime and GetTime() or 0
    if verbose or (now - lastReqAt) >= 8 then
        lastReqAt = now
        sendSync("REQ")
        PS.BroadcastFull(true)
    end
    if verbose then
        local n = PS.PeerCount()
        FP:Print(string.format("Synced quests with party (%d teammate%s running EZGG seen so far).", n, n == 1 and "" or "s"))
    end
end

-- Handle incoming EZGGQSync addon messages (also callable directly by offline unit tests).
function PS.OnMessage(msg, sender)
    if not syncEnabled() or type(msg) ~= "string" then return end
    local who = peerKey(sender)
    if not who or who == unitKey("player") or not rosterSet()[who] then return end
    if msg == "REQ" then
        FP:Schedule("ps_reply", 0.6, function() PS.BroadcastFull(false) end)
        return
    end
    local now = GetTime and GetTime() or 0
    local changed = false
    if msg:sub(1, 2) == "B:" then
        local idxStr, _, body = msg:match("^B:(%d+)/(%d+):(.*)$")
        local idx = tonumber(idxStr)
        if idx then
            local p = peers[who]
            if not p or idx == 1 then
                p = { quests = {}, seenAt = now }
                peers[who] = p
            else
                p.seenAt = now
            end
            if body and body ~= "" then
                for tok in body:gmatch("[^;]+") do
                    local qid, st = decodeQuest(tok)
                    if qid and st then
                        p.quests[qid] = st
                        wantInfo(qid)
                    end
                end
            end
            changed = true
        end
    elseif msg:sub(1, 2) == "Q:" then
        local qid, st = decodeQuest(msg:sub(3))
        if qid and st then
            peers[who] = peers[who] or { quests = {}, seenAt = now }
            peers[who].quests[qid] = st
            peers[who].seenAt = now
            wantInfo(qid)
            changed = true
        end
    elseif msg:sub(1, 2) == "R:" then
        local qid = tonumber(msg:sub(3))
        if qid and peers[who] and peers[who].quests then
            peers[who].quests[qid] = nil
            peers[who].seenAt = now
            changed = true
        end
    end
    if changed then
        FP:Schedule("ps_ui", 0.25, function()
            G.Update()
            if FP.Dungeons and FP.Dungeons.Update then FP.Dungeons.Update() end
        end)
    end
end

function PS.Peers() return peers end

function PS.PeerCount()
    local n = 0
    for _ in pairs(peers) do n = n + 1 end
    return n
end

local function summarizePeerQuest(st)
    if st.complete then return "|cff33f29eDone|r", true end
    local objs = st.objs or {}
    if #objs == 0 then return "|cffffd200In log|r", false end
    local unfinished, totalDone = {}, 0
    for _, o in ipairs(objs) do
        local cur, req = o[1] or 0, o[2] or 1
        if cur >= req then
            totalDone = totalDone + 1
        else
            unfinished[#unfinished + 1] = string.format("%d/%d", cur, req)
        end
    end
    if #unfinished == 0 then return "|cff33f29eDone|r", true end
    if #unfinished == 1 then return "|cffffffff" .. unfinished[1] .. "|r", false end
    return string.format("|cffffffff%d/%d obj|r", totalDone, #objs), false
end

-- Returns sorted array of synced party members who have quest `qid` in their log.
function PS.ForQuest(qid)
    if not (syncEnabled() and qid) then return nil end
    local out = {}
    for who, p in pairs(peers) do
        local st = p.quests and p.quests[qid]
        if st then
            local sum, isDone = summarizePeerQuest(st)
            out[#out + 1] = {
                name = who,
                color = peerColorHex(who),
                complete = isDone,
                objs = st.objs,
                summary = sum,
            }
        end
    end
    if #out == 0 then return nil end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- Compact single-line party summary for Tracker rows & mob tooltips.
function PS.FormatPartyLine(qid)
    local list = PS.ForQuest(qid)
    if not list then return nil end
    local parts, allDone = {}, true
    for _, m in ipairs(list) do
        if not m.complete then allDone = false end
        parts[#parts + 1] = string.format("%s%s|r %s", m.color, m.name, m.summary)
    end
    local hdr = allDone and "|cff33f29eParty:|r " or "|cff6bb0ffParty:|r "
    return hdr .. table.concat(parts, " |cff586070·|r ")
end

-- For a dungeon quest ID: returns { have = { "Bob", ... }, missing = { "Alice", ... } } among synced peers.
function PS.QuestPresence(qid)
    if not (syncEnabled() and qid) or PS.PeerCount() == 0 then return nil end
    local have, missing = {}, {}
    for who, p in pairs(peers) do
        if p.quests and p.quests[qid] then
            have[#have + 1] = peerColorHex(who) .. who .. "|r"
        else
            missing[#missing + 1] = peerColorHex(who) .. who .. "|r"
        end
    end
    table.sort(have); table.sort(missing)
    return { have = have, missing = missing }
end

local function shortName(who)
    return (type(who) == "string" and who:match("^([^%-]+)")) or who
end

function PS.QuestTitle(qid)
    local info = questInfo[qid]
    if info and info.title then return info.title end
    local QL = C_QuestLog
    local t = QL and QL.GetTitleForQuestID and safeCall(QL.GetTitleForQuestID, qid)
    if type(t) == "string" and t ~= "" and not (issecretvalue and issecretvalue(t)) then return t end
    return nil
end

-- One teammate's progress on a quest, objective names included once we have them.
function PS.PeerProgress(qid, st)
    local objs = st.objs or {}
    if st.complete then return "|cff33f29eReady to turn in|r", true end
    if #objs == 0 then return "|cffffd200In log|r", false end
    local info = questInfo[qid]
    local parts = {}
    for i, o in ipairs(objs) do
        local cur, req = o[1] or 0, o[2] or 1
        if cur < req then
            local io = info and info.objs[i]
            local lab = io and io.label
            parts[#parts + 1] = (lab and ("|cffdce3ee" .. lab .. "|r ") or "") .. string.format("|cffffffff%d/%d|r", cur, req)
        end
    end
    if #parts == 0 then return "|cff33f29eReady to turn in|r", true end
    return table.concat(parts, " |cff586070·|r "), false
end

-- Quests teammates have that aren't in our log: { { id, title, peers = { { name, color, text, done } } } }
function PS.TheirQuests()
    if not syncEnabled() or not next(peers) then return {} end
    local mine = scanMyQuests()
    local byQ, list = {}, {}
    for who, p in pairs(peers) do
        for qid, st in pairs(p.quests or {}) do
            if not mine[qid] then
                local e = byQ[qid]
                if not e then
                    e = { id = qid, title = PS.QuestTitle(qid), peers = {} }
                    byQ[qid] = e
                    list[#list + 1] = e
                end
                local text, done = PS.PeerProgress(qid, st)
                e.peers[#e.peers + 1] = { name = shortName(who), color = peerColorHex(who), text = text, done = done }
            end
        end
    end
    for _, e in ipairs(list) do
        table.sort(e.peers, function(a, b) return a.name < b.name end)
        e.done = true
        for _, pr in ipairs(e.peers) do if not pr.done then e.done = false end end
    end
    table.sort(list, function(a, b)
        if (a.title ~= nil) ~= (b.title ~= nil) then return a.title ~= nil end
        if a.title and b.title and a.title ~= b.title then return a.title < b.title end
        return a.id < b.id
    end)
    return list
end

local function labelMatches(label, mob)
    if label == mob or label == mob .. "s" or label == mob .. "es" then return true end
    if mob:sub(-1) == "f" and label == mob:sub(1, -2) .. "ves" then return true end
    if mob:sub(-2) == "fe" and label == mob:sub(1, -3) .. "ves" then return true end
    return false
end

-- Teammates who still need to kill this mob, by quest. `skip` holds quest IDs already
-- shown from our own log (they carry their own Party line).
function PS.MobNeeds(mobName, skip)
    if not syncEnabled() or not next(peers) then return nil end
    if type(mobName) ~= "string" or mobName == "" or (issecretvalue and issecretvalue(mobName)) then return nil end
    local mob = mobName:lower()
    local byQ, list = {}, {}
    for who, p in pairs(peers) do
        for qid, st in pairs(p.quests or {}) do
            local info = questInfo[qid]
            if info and not st.complete and not (skip and skip[qid]) then
                for i, o in ipairs(st.objs or {}) do
                    local io = info.objs[i]
                    local cur, req = o[1] or 0, o[2] or 1
                    if io and io.t == "m" and io.label and cur < req and labelMatches(io.label:lower(), mob) then
                        local e = byQ[qid]
                        if not e then
                            e = { id = qid, title = info.title or ("Quest " .. qid), lines = {} }
                            byQ[qid] = e
                            list[#list + 1] = e
                        end
                        e.lines[#e.lines + 1] = { name = shortName(who),
                            text = string.format("%s%s|r |cffffffff%d/%d|r", peerColorHex(who), shortName(who), cur, req) }
                    end
                end
            end
        end
    end
    if #list == 0 then return nil end
    table.sort(list, function(a, b) return a.title < b.title end)
    for _, e in ipairs(list) do
        table.sort(e.lines, function(a, b) return a.name < b.name end)
        for i, l in ipairs(e.lines) do e.lines[i] = l.text end
    end
    return list
end

-- Share all shareable quests from dungeon `dg` that you have in your log and at least one synced peer lacks
-- (or all shareable quests from `dg` if no peers are running EZGG sync).
function PS.ShareMissing(dg)
    if not syncChannel() then
        FP:Print("Join a party or raid first to share dungeon quests.")
        return 0
    end
    if not (dg and dg.quests and C_QuestLog and QuestLogPushQuest) then return 0 end
    local peerN = PS.PeerCount()
    local mine = scanMyQuests()
    local toShare, seen = {}, {}
    local function consider(qid, title)
        if not qid or seen[qid] or not mine[qid] then return end
        seen[qid] = true
        local pushable = safeCall(C_QuestLog.IsPushableQuest, qid)
        if not pushable then return end
        if peerN > 0 then
            local anyMissing = false
            for _, p in pairs(peers) do
                if not (p.quests and p.quests[qid]) then anyMissing = true; break end
            end
            if not anyMissing then return end
        end
        toShare[#toShare + 1] = { id = qid, title = title or ("Quest " .. qid) }
    end
    for _, q in ipairs(dg.quests) do
        consider(q.id, q.title)
        if q.prereqs then
            for _, st in ipairs(q.prereqs) do consider(st.id, st.title) end
        end
    end
    if #toShare == 0 then
        FP:Print(peerN > 0
            and ("Everyone synced in your party already has your shareable " .. dg.name .. " quests!")
            or ("No shareable " .. dg.name .. " quests in your quest log right now."))
        return 0
    end
    local names = {}
    for idx, q in ipairs(toShare) do
        names[#names + 1] = q.title
        local qid = q.id
        local doShare = function()
            if C_QuestLog.SetSelectedQuest then pcall(C_QuestLog.SetSelectedQuest, qid) end
            pcall(QuestLogPushQuest)
        end
        if idx == 1 or not (C_Timer and C_Timer.After) then
            doShare()
        else
            C_Timer.After((idx - 1) * 0.35, doShare)
        end
    end
    FP:Print(string.format("Sharing %d %s quest%s with party: %s.",
        #toShare, dg.name, #toShare == 1 and "" or "s", table.concat(names, ", ")))
    return #toShare
end

local function onRosterUpdate()
    if not syncChannel() then
        local had = next(peers) ~= nil
        peers, lastSent, lastRosterSize = {}, {}, 0
        wanted, wantedAt = {}, {}
        if had then
            G.Update()
            if FP.Dungeons and FP.Dungeons.Update then FP.Dungeons.Update() end
        end
        return
    end
    local active, count = rosterSet()
    local pruned = false
    for who in pairs(peers) do
        if not active[who] then peers[who] = nil; pruned = true end
    end
    if count > lastRosterSize then
        FP:Schedule("ps_join", 2.0, function() PS.RequestSync(false) end)
    end
    lastRosterSize = count
    if pruned then
        G.Update()
        if FP.Dungeons and FP.Dungeons.Update then FP.Dungeons.Update() end
    end
end

FP:On("CHAT_MSG_ADDON", function(_, prefix, msg, channel, sender)
    if not (channel and channel == syncChannel()) then return end
    if prefix == SYNC_PREFIX then
        PS.OnMessage(msg, sender)
    elseif prefix == INFO_PREFIX then
        PS.OnInfoMessage(msg, sender)
    end
end)
FP:On("GROUP_ROSTER_UPDATE", onRosterUpdate)
FP:On("QUEST_LOG_UPDATE", function()
    if syncChannel() and syncEnabled() then
        FP:Schedule("ps_diff", 0.6, PS.BroadcastDiff)
    end
end)
FP:On("PLAYER_LOGIN", function()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        pcall(C_ChatInfo.RegisterAddonMessagePrefix, SYNC_PREFIX)
        pcall(C_ChatInfo.RegisterAddonMessagePrefix, INFO_PREFIX)
    end
    FP:Schedule("ps_login", 6, onRosterUpdate)
end)

-- Scan bags for unaccepted quest-starting items (letters, notes, journals, dropped items).
-- Uses WoW's live C_Container.GetContainerItemQuestInfo plus optional QuestieDB Item.startQuest.
local seenBagStarters, bagStarterReady = {}, false
local function scanBagQuestStarters()
    local list, byQuest, seenItem = {}, {}, {}
    local C = C_Container
    if not (C and C.GetContainerNumSlots) then return list, byQuest end
    local QL = C_QuestLog
    local LDB = _G.LibQuestieDB
    local ITEM, QDB = LDB and LDB.Item, LDB and LDB.Quest

    for bag = 0, (NUM_BAG_SLOTS or 4) do
        local slots = safeCall(C.GetContainerNumSlots, bag) or 0
        for slot = 1, slots do
            local itemID = C.GetContainerItemID and safeCall(C.GetContainerItemID, bag, slot)
            if itemID and not seenItem[itemID] then
                local qid, isActive = nil, false
                if C.GetContainerItemQuestInfo then
                    local qinfo = safeCall(C.GetContainerItemQuestInfo, bag, slot)
                    if type(qinfo) == "table" and qinfo.questID and qinfo.questID > 0 then
                        qid = qinfo.questID
                        isActive = qinfo.isActive and true or false
                    end
                end
                if not qid and ITEM and ITEM.startQuest then
                    local sq = safeCall(ITEM.startQuest, itemID)
                    if type(sq) == "number" and sq > 0 then qid = sq end
                end
                if qid and qid > 0 and not isActive then
                    local done = (QL and QL.IsQuestFlaggedCompleted and safeCall(QL.IsQuestFlaggedCompleted, qid))
                        or (IsQuestFlaggedCompleted and safeCall(IsQuestFlaggedCompleted, qid))
                    local inLog = (QL and QL.GetLogIndexForQuestID and (safeCall(QL.GetLogIndexForQuestID, qid) or 0) > 0)
                        or (GetQuestLogIndexByID and (GetQuestLogIndexByID(qid) or 0) > 0)
                    if not done and not inLog then
                        seenItem[itemID] = true
                        local itemName = (FP.Items and FP.Items.Name and FP.Items.Name(itemID))
                            or (C_Item and C_Item.GetItemNameByID and safeCall(C_Item.GetItemNameByID, itemID))
                            or (GetItemInfo and select(1, GetItemInfo(itemID)))
                            or ("Item " .. itemID)
                        local qTitle = (QDB and QDB.name and safeCall(QDB.name, qid)) or nil
                        local entry = { itemID = itemID, name = itemName, qid = qid, qTitle = qTitle }
                        list[#list + 1] = entry
                        if not byQuest[qid] then byQuest[qid] = entry end
                        if bagStarterReady and not seenBagStarters[itemID] then
                            seenBagStarters[itemID] = true
                            local qBit = qTitle and (" to start |cffffd200" .. qTitle .. "|r") or " to accept the quest"
                            FP:Print(string.format("|cff33f29eQuest item in bags:|r |cffffd240%s|r — right-click in bags%s!", itemName, qBit))
                            if FP.ScreenAlert then
                                FP.ScreenAlert("|cff33f29eOpen in bags:|r " .. itemName .. (qTitle and (" (" .. qTitle .. ")") or ""), nil, "progress")
                            end
                        end
                    end
                end
            end
        end
    end
    for _, st in ipairs(list) do seenBagStarters[st.itemID] = true end
    bagStarterReady = true
    return list, byQuest
end

local function updateFocus()
    local kind = IsInInstance and select(2, IsInInstance())
    local place = currentZoneName() or ""
    local mode
    if kind == "pvp" or kind == "arena" or kind == "party" or kind == "raid" or kind == "scenario" then
        if trackerOption("instanceFocus", true) then mode = kind end
    elseif IsResting and IsResting() then
        if trackerOption("restFocus", false) then mode = "rest" end
    elseif trackerOption("worldFocus", false) then
        mode = "world"
    end
    -- A temporary trip into an instance must not reset outdoor overrides.
    if not mode and place ~= "" and lastPlayerZone ~= place then
        lastPlayerZone, zoneManual = place, {}
    end
    if mode and (not focus or focus.mode ~= mode or focus.place ~= place) then
        if not focus then worldScroll = tracker and tracker.scroll:GetVerticalScroll() or 0 end
        focus = { mode = mode, place = place, manual = {}, open = {}, primary = {} }
        if tracker then tracker.scroll:SetVerticalScroll(0) end
    elseif not mode and focus then
        focus = nil
        if tracker then tracker._restoreScroll = worldScroll end
        worldScroll = nil
    end
end

-- Move complete sections, keeping their original actions and item-button data.
-- Fold only after the normal section logic so every child remains accessible.
local function focusRows(rows)
    if not focus then return rows end
    local groups = {
        { label = "Other quests", icon = "QUEST_LOG" }, { label = "Dungeons & sets", icon = "DUNGEON" },
        { label = "Professions", icon = "CRAFT" }, { label = "Other goals", icon = "SECRETS" },
    }
    local out, dest = {}, nil
    focus.hasGroups, focus.hasClosedGroup = false, false
    for _, row in ipairs(rows) do
        if row.section then
            local key = row.secKey or ""
            if focus.primary[key] then dest = out
            elseif row.secIsZone or row.secIsHoliday or key == "_collapsedLog" or key == "party" then dest = groups[1]
            elseif key:match("^dg:") or key:match("^set:") or key == "raidTier1" then dest = groups[2]
            elseif key == "goals" or key:match("^cd:") then dest = groups[3]
            else dest = groups[4] end
            if dest ~= out then dest.count = (dest.count or 0) + (row.zoneCount or 1) end
        end
        dest = dest or out
        dest[#dest + 1] = row
    end
    for i, group in ipairs(groups) do
        if #group > 0 then
            local open = focus.open[i]
            if open == nil then open = focus.expandAll or false end
            focus.hasGroups = true
            if not open then focus.hasClosedGroup = true end
            local T = FP.Theme
            local icon = T and T.IconTag and T.ICON and (T.IconTag(T.ICON[group.icon], 13) .. " ") or ""
            out[#out + 1] = {
                text = icon .. "|cffd2d8e0" .. group.label .. "|r", focusCount = group.count,
                section = true, secCollapsible = true, secCollapsed = not open, focusGroup = true,
                onClick = function()
                    focus.open[i] = not open
                    G.Update()
                end,
            }
            if open then
                for _, row in ipairs(group) do out[#out + 1] = row end
            end
        end
    end
    return out
end

-- "Party quests": quests teammates running EZGG are on that aren't in our log.
local function partyQuestRows()
    local rows = {}
    if not trackerOption("partyQuests", true) then return rows end
    local list = PS.TheirQuests()
    if #list == 0 then return rows end
    local doneN = 0
    for _, e in ipairs(list) do if e.done then doneN = doneN + 1 end end
    local T = FP.Theme
    local icon = (T and T.IconTag and T.ICON) and (T.IconTag(T.ICON.QUEST_LOG, 12) .. " ") or ""
    rows[1] = {
        text = string.format("%s|cff6bb0ffParty quests|r  |cff9aa4b4%d|r", icon, #list),
        section = true,
        secKey = "party",
        progCur = doneN,
        progMax = #list,
        tip = "Party quests",
        tipBody = "Quests your teammates running EZGG are on that aren't in your Quest Log, with their progress."
            .. "\nMob tooltips also show who still needs a kill."
            .. "\n|cffbcc3cfTurn this off in the tracker menu (the three-line button: Teammates' quests).|r",
    }
    for _, e in ipairs(list) do
        local subs = {}
        for _, pr in ipairs(e.peers) do
            subs[#subs + 1] = string.format("%s%s|r %s", pr.color, pr.name, pr.text)
        end
        local title = e.title or ("Quest " .. e.id)
        local qid = e.id
        rows[#rows + 1] = {
            text = (e.done and "|cff33f29e" or "|cffffd200") .. title .. "|r",
            sub = table.concat(subs, "\n"),
            indent = 8,
            rail = e.done and "done" or "active",
            tip = title,
            tipBody = (e.title and "" or "|cff9aa4b4Waiting for the quest name from your teammate.|r\n")
                .. "Not in your Quest Log.\n|cffbcc3cfShift-click: link in chat.|r",
            onClick = function()
                if IsShiftKeyDown and IsShiftKeyDown() and linkQuestInChat then linkQuestInChat(qid, title) end
            end,
        }
    end
    return rows
end

local function updateTracker(lines)
    local shown = not (FP.db.tracker and FP.db.tracker.hidden)
    if not shown then
        -- Hidden by the player: skip building every section.
        if tracker then tracker:Hide() end
        applyExternalTrackerHide()
        return
    end
    local cdLines, cdKeys, cdMeta = {}, {}, {}
    if FP.Crafting and FP.Crafting.TrackerCooldownLines then cdLines, cdKeys, cdMeta = FP.Crafting.TrackerCooldownLines() end
    local attune, attuneKeys, attuneMeta = {}, {}, {}
    if FP.Attune then attune, attuneKeys, attuneMeta = FP.Attune.TrackerLines() end
    local secLines, secKeys, secMeta = {}, {}, {}
    if FP.Secrets and FP.Secrets.TrackerLines then secLines, secKeys, secMeta = FP.Secrets.TrackerLines() end
    local umLines, umKeys, umMeta = {}, {}, {}
    if FP.Undermine and FP.Undermine.TrackerLines then umLines, umKeys, umMeta = FP.Undermine.TrackerLines() end
    local dgLines, dgKeys, dgMeta = {}, {}, {}
    if FP.Dungeons then dgLines, dgKeys, dgMeta = FP.Dungeons.TrackerLines() end
    local setLines, setKeys, setMeta = {}, {}, {}
    if FP.Dungeons and FP.Dungeons.SetTrackerLines then setLines, setKeys, setMeta = FP.Dungeons.SetTrackerLines() end
    local showQItems = not (FP.db.tracker and FP.db.tracker.hideQuestItems)
    updateFocus()
    -- Only suppress a duplicate if this specific quest has a visible source
    -- in the matching dungeon section. Keep open-world prerequisites.
    local localDungeonQuests
    if focus then
        focus.primary = {}
        if focus.mode == "party" or focus.mode == "raid" then
            for _, dungeon in ipairs(FP.Dungeons and FP.Dungeons.LIST or {}) do
                if dungeonName(dungeon.name) == focus.place then
                    focus.primary["dg:" .. dungeon.key] = true
                end
            end
            localDungeonQuests = {}
            local localSection
            for i = 1, #dgLines do
                if dgKeys[i] then localSection = focus.primary["dg:" .. dgKeys[i]] end
                local m = dgMeta and dgMeta[i]
                if localSection and m and m.questID then localDungeonQuests[m.questID] = true end
            end
        end
    end
    local priorityRows, groupedIDs = fieldOfHonorRows()
    G.AppendRaidTierRows(priorityRows, groupedIDs)
    local zoneRows = buildZoneQuestRows(showQItems, localDungeonQuests, groupedIDs)
    if focus and (focus.mode == "world" or focus.mode == "pvp" or focus.mode == "arena") then
        focus.primary.fieldOfHonor = true
    end
    local partyRows = partyQuestRows()
    local bagStarters, bagByQuest = scanBagQuestStarters()

    if (#priorityRows == 0 and #bagStarters == 0 and #partyRows == 0 and #goals() == 0 and #cdLines == 0 and #attune == 0 and #secLines == 0 and #umLines == 0 and #dgLines == 0 and #setLines == 0 and #zoneRows == 0) or not shown then
        if tracker then tracker:Hide() end
        applyExternalTrackerHide()
        return
    end
    applyExternalTrackerHide()
    if not tracker then buildTracker() end
    -- Keep the weekly above pinned professions. Quest starters in bags still take priority.
    local raw = priorityRows
    -- Pinned Profession Cooldowns (Salt Shaker, Mooncloth, Transmutes) alongside Craft Goals.
    for i, l in ipairs(cdLines) do
        local row = { text = l }
        local key = cdKeys and cdKeys[i]
        if key then
            row.section = true
            row.secKey = "cd:" .. tostring(key)
            row.remove = function() FP.Crafting.SetTrackedCooldown(key, false) end
            row.removeTip = "Stop tracking this profession cooldown.\n|cffc4c9d2Pin it again in Crafting (/ezgg craft).|r"
        end
        local m = cdMeta and cdMeta[i]
        if m then
            row.onClick = m.click
            row.onRightClick = m.rightClick
            row.tip = m.tip
            row.tipBody = m.tipBody
            row.sub = m.sub
            row.indent = m.indent
            row.section = row.section or m.section
            row.rail = m.rail
            if showQItems and m.useItem then row.useItem = m.useItem end
        end
        raw[#raw + 1] = row
    end
    -- Put active Craft Goals first at the top of the Tracker so setting a goal
    -- always pops up immediately in view (never buried below long dungeon quest lists).
    for _, g in ipairs(goals()) do
        local name, recipe = g.name or "?", g.recipe
        raw[#raw + 1] = { text = string.format("|cffffd200%s|r x%d", name, g.qty),
                          section = true,
                          secKey = "goals",
                          onClick = function() if FP.CraftUI and FP.CraftUI.ShowGoals then FP.CraftUI.ShowGoals() end end,
                          tip = name,
                          tipBody = "Click to open Craft Goals (/ezgg goals).",
                          craft = trackerCraft(g.prof, g.recipe, G.GoalCrafts(g), name),
                          remove = function()
                              G.Remove(recipe)
                              FP:Print(string.format("Removed the goal: %s. Add it again with + in the planner (/ezgg craft).", name))
                          end,
                          removeTip = "Remove this craft goal." }
    end
    for _, l in ipairs(lines) do
        local name = G.ItemName(l.id)
        local row = { rail = (l.short == 0 and "done") or (l.craft > 0 and "prereq") or "ready" }
        if l.craft > 0 then
            row.text = string.format("  |cff9d9d9dmake %d %s|r", l.craft, name)
            local m = l.maker
            if m then row.craft = trackerCraft(m.prof, m.recipe, math.ceil(l.craft / (m.yield or 1)), name) end
        elseif l.short == 0 then
            row.text = string.format("  |cff33ff99%s %d/%d|r", name, l.need, l.need)
        else
            local tag = l.source == "vendor" and " |cff9d9d9dvendor|r" or ""
            row.text = string.format("  %s |cffffffff%d|r/%d |cffff9e3d(need %d)|r%s", name, l.have, l.need, l.short, tag)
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
        raw[#raw + 1] = row
    end
    for i, l in ipairs(attune) do
        local row = { text = l }
        local key = attuneKeys and attuneKeys[i]
        if key then
            row.section = true
            row.secKey = "attune:" .. tostring(key)
            row.remove = function() FP.Attune.SetTracked(key, false) end
            row.removeTip = "Stop tracking this attunement.\n|cffc4c9d2Turn it back on in Attunements (/ezgg attune).|r"
        end
        local m = attuneMeta and attuneMeta[i]
        if m then
            row.onClick = m.click
            row.onRightClick = trackerQuestMenu(m, "Open Attunements")
            row.tip = m.tip
            row.tipBody = m.tipBody
            row.sub = m.sub
            row.indent = m.indent
            row.section = row.section or m.section
            row.progCur = m.progCur
            row.progMax = m.progMax
            row.rail = m.rail
            row.questID = m.questID
        elseif key then
            row.onClick = function() if FP.Attune and FP.Attune.Show then FP.Attune.Show() elseif FP.Attune and FP.Attune.Toggle then FP.Attune.Toggle() end end
            row.tip = "Open attunements"
            row.tipBody = "Click to open the attunement checklist."
        else
            row.rail = "ready"
        end
        raw[#raw + 1] = row
    end
    for i, l in ipairs(secLines) do
        local row = { text = l }
        local key = secKeys and secKeys[i]
        if key then
            row.section = true
            row.secKey = "secret:" .. tostring(key)
            row.remove = function() if FP.Secrets then FP.Secrets.SetTracked(key, false) end end
            row.removeTip = "Unpin this secret from the tracker.\n|cffc4c9d2Pin it again anytime in Secrets (/ezgg secrets).|r"
        end
        local m = secMeta and secMeta[i]
        if m then
            row.onClick = m.click
            row.onRightClick = trackerQuestMenu(m, "Open Secrets guide")
            row.tip = m.tip
            row.tipBody = m.tipBody
            row.sub = m.sub
            row.indent = m.indent
            row.section = row.section or m.section
            row.progCur = m.progCur
            row.progMax = m.progMax
            row.rail = m.rail
            row.questID = m.questID
        elseif key then
            row.onClick = function() if FP.Secrets then FP.Secrets.Show(key) end end
            row.tip = "Open Secrets guide"
            row.tipBody = "Click to open step-by-step secret instructions."
        end
        raw[#raw + 1] = row
    end
    -- Undermine Reals (daily boss Reals + level-60 weekly In Demand from Pix Xizzix)
    for i, l in ipairs(umLines) do
        local row = { text = l }
        local key = umKeys and umKeys[i]
        if key then
            row.section = true
            row.secKey = "undermine:" .. tostring(key)
            row.remove = function() if FP.Undermine then FP.Undermine.SetTracked(false) end end
            row.removeTip = "Hide Undermine Reals from the tracker.\n|cffc4c9d2Turn it back on in Pix's rewards (/ezgg reals).|r"
        end
        local m = umMeta and umMeta[i]
        if m then
            row.onClick = m.click
            row.onRightClick = trackerQuestMenu(m)
            row.tip = m.tip
            row.tipBody = m.tipBody
            row.sub = m.sub
            row.indent = m.indent
            row.progCur = m.progCur
            row.progMax = m.progMax
            row.rail = m.rail
            row.questID = m.questID
        end
        raw[#raw + 1] = row
    end
    for i, l in ipairs(dgLines) do
        local row = { text = l }
        local key = dgKeys and dgKeys[i]
        if key then
            row.section = true
            row.secKey = "dg:" .. tostring(key)
            row.dungeonKey = key
            row.remove = function() FP.Dungeons.SetTracked(key, false) end
            row.removeTip = "Stop tracking this dungeon.\n|cffc4c9d2Turn it back on in Dungeon quests (/ezgg dungeons).|r"
        end
        local m = dgMeta and dgMeta[i]
        if m then
            row.onClick = m.click
            row.onRightClick = trackerQuestMenu(m, "Open dungeon quests")
            row.tip = m.tip
            row.tipBody = m.tipBody
            row.sub = m.sub
            row.indent = m.indent
            row.section = row.section or m.section
            row.progCur = m.progCur
            row.progMax = m.progMax
            row.rail = m.rail
            row.questID = m.questID
            if showQItems and m.useItem then row.useItem = m.useItem end
        end
        raw[#raw + 1] = row
    end
    for i, l in ipairs(setLines) do
        local row = { text = l }
        local key = setKeys and setKeys[i]
        if key then
            row.section = true
            row.secKey = "set:" .. tostring(key)
            row.remove = function() FP.Dungeons.SetTrackedSet(key, false) end
            row.removeTip = "Stop tracking this dungeon set.\n|cffc4c9d2Turn it back on in Dungeon Sets (/ezgg sets).|r"
        end
        local m = setMeta and setMeta[i]
        if m then
            row.onClick = m.click
            row.onRightClick = trackerQuestMenu(m, "Open Tier 0.5 chain")
            row.tip = m.tip
            row.tipBody = m.tipBody
            row.sub = m.sub
            row.indent = m.indent
            row.itemID = m.itemID
            row.section = row.section or m.section
            row.progCur = m.progCur
            row.progMax = m.progMax
            row.rail = m.rail
            row.questID = m.questID
        end
        raw[#raw + 1] = row
    end

    for _, zrow in ipairs(zoneRows) do
        raw[#raw + 1] = zrow
    end
    raw = groupDungeonWings(raw)
    for _, prow in ipairs(partyRows) do
        raw[#raw + 1] = prow
    end

    -- Highlight unaccepted quest-starting items in bags!
    -- 1) If an item matches a tracked Attunement or Dungeon row, enrich that row directly + attach clickable item icon.
    for _, row in ipairs(raw) do
        if not row.section and row.questID and bagByQuest[row.questID] then
            local st = bagByQuest[row.questID]
            st.matched = true
            local bagNote = "|cff33f29eOpen in bags:|r |cffffd240" .. st.name .. "|r"
            row.sub = (row.sub and row.sub ~= "") and (bagNote .. "\n" .. row.sub) or bagNote
            row.rail = "done"
            if showQItems then row.useItem = st.itemID end
            local tipNote = "|cff33f29eQuest item in your bags:|r " .. st.name .. " — click the item button (or right-click in bags) to proceed!"
            row.tipBody = (row.tipBody and row.tipBody ~= "") and (tipNote .. "\n" .. row.tipBody) or tipNote
        end
    end
    -- 2) Any other unaccepted quest-starting item in bags gets a compact 'Quest Items in Bags' strip at the top of the tracker.
    local unmatchedStarters = {}
    for _, st in ipairs(bagStarters) do
        if not st.matched then unmatchedStarters[#unmatchedStarters + 1] = st end
    end
    if #unmatchedStarters > 0 then
        local bagIcon = (FP.Theme and FP.Theme.IconTag and FP.Theme.ICON)
            and (FP.Theme.IconTag(FP.Theme.ICON.BAG, 12) .. " ") or ""
        local pipGet = (FP.Theme and FP.Theme.IconTag and FP.Theme.ICON)
            and (FP.Theme.IconTag(FP.Theme.ICON.QUEST_GET, 12) .. " ") or ""
        local insertRows = {
            {
                text = string.format("%s|cff33f29eQuest Items in Bags|r  |cffffd240%d to open|r", bagIcon, #unmatchedStarters),
                section = true,
                secKey = "bagstarters",
                tip = "Quest-starting items in your bags",
                tipBody = "These items in your inventory start quests you haven't accepted yet. Click the item icon (or right-click in bags) to open them.",
            },
        }
        for _, st in ipairs(unmatchedStarters) do
            insertRows[#insertRows + 1] = {
                text = pipGet .. "|cff33f29eOpen in bags:|r |cffffd240" .. st.name .. "|r",
                sub = st.qTitle and ("|cffdce3eeStarts: " .. st.qTitle .. "|r") or "|cff9aa4b4Right-click in bags to accept quest|r",
                indent = 8,
                rail = "done",
                itemID = st.itemID,
                useItem = showQItems and st.itemID or nil,
                tip = st.name,
                tipBody = (st.qTitle and ("Starts quest: |cffffd200" .. st.qTitle .. "|r\n") or "")
                    .. "|cff33f29eClick the item icon on the right (or right-click in your bags) to open & accept.|r",
            }
        end
        for idx = #insertRows, 1, -1 do
            table.insert(raw, 1, insertRows[idx])
        end
    end

    -- Append live party quest progress on any quest row (Zone, Dungeon, or Attunement) when teammates share the quest.
    for _, row in ipairs(raw) do
        if not row.section and row.questID then
            local pLine = PS.FormatPartyLine(row.questID)
            if pLine then
                row.sub = (row.sub and row.sub ~= "") and (row.sub .. "\n" .. pLine) or pLine
                if row.tipBody and row.tipBody ~= "" then
                    row.tipBody = pLine .. "\n" .. row.tipBody
                else
                    row.tipBody = pLine
                end
            end
        end
    end

    if focus then
        for _, row in ipairs(raw) do
            local key = row.section and row.secKey
            if key then
                local primary = row.secIsCurZone or focus.primary[key]
                if focus.mode == "rest" then
                    primary = key == "goals" or key:match("^cd:")
                end
                if primary then
                    focus.primary[key] = true
                    row.focusPrimary = true
                end
            end
        end
    end

    -- Apply per-section left-click collapse/expand (with auto-collapse for non-current zones).
    local childCounts, collapsibleInfo, seenKey = {}, {}, {}
    local curSec = nil
    for _, row in ipairs(raw) do
        if row.section and row.secKey then
            curSec = row.secKey
        elseif curSec then
            row._parentSec = curSec
            if not row.wingLabel then childCounts[curSec] = (childCounts[curSec] or 0) + 1 end
        end
    end
    local secFlags = {}
    for _, row in ipairs(raw) do
        if row.section and row.secKey then
            secFlags[row.secKey] = { isZone = row.secIsZone, isCurZone = row.secIsCurZone }
        end
    end
    local out = {}
    for _, row in ipairs(raw) do
        if row.section and row.secKey then
            local secKey = row.secKey
            local isZone, isCurZone = row.secIsZone, row.secIsCurZone
            local count = childCounts[secKey] or 0
            if count > 0 then
                local secCollapsed = isSectionCollapsed(secKey, isZone, isCurZone)
                local openFn = row.onClick
                row.secCollapsible = true
                row.secCollapsed = secCollapsed
                -- Match the top tracker bar: Left-click collapses/expands, Right-click opens its window.
                row.onClick = function() toggleSectionCollapsed(secKey, isZone, isCurZone) end
                if openFn then row.onRightClick = openFn end
                if not seenKey[secKey] then
                    seenKey[secKey] = true
                    collapsibleInfo[#collapsibleInfo + 1] = { key = secKey, isZone = isZone, isCurZone = isCurZone }
                end
                local hint = secCollapsed
                    and string.format("|cff33f29eLeft-click: expand (%d hidden)|r", count)
                    or "|cff8a909eLeft-click: collapse section|r"
                if row.tipBody and row.tipBody ~= "" then
                    row.tipBody = row.tipBody:gsub("Click to open ", "Right-click to open ") .. "\n" .. hint
                else
                    row.tip = row.tip or (row.text and row.text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) or "Section"
                    row.tipBody = hint
                end
            end
            out[#out + 1] = row
        elseif row._parentSec then
            local sf = secFlags[row._parentSec]
            if not isSectionCollapsed(row._parentSec, sf and sf.isZone, sf and sf.isCurZone) then
                out[#out + 1] = row
            end
        else
            out[#out + 1] = row
        end
    end

    tracker._collapsibleInfo = collapsibleInfo
    tracker._raw = raw
    tracker._out = focusRows(out)
    tracker:Show()
    layoutTracker()
end

if FP.Layout then
    FP.Layout.RegisterHUD({
        key = "tracker",
        label = "EZGG: Goal & Dungeon Tracker",
        defaultPoint = { "TOPRIGHT", "TOPRIGHT", -100, -370 },
        legacyPoint = function() return FP.db and FP.db.tracker and FP.db.tracker.point end,
        getFrame = function()
            if not tracker then buildTracker() end
            return tracker
        end,
        onSave = function(pt)
            if FP.db and pt then
                FP.db.tracker = FP.db.tracker or {}
                FP.db.tracker.point = pt
            end
        end,
        onReset = function()
            if FP.db and FP.db.tracker then
                FP.db.tracker.point = nil
                FP.db.tracker.size = nil
            end
            if tracker and tracker._out and layoutTracker then layoutTracker() end
        end,
        preview = function()
            if not tracker then buildTracker() end
            if not tracker:IsShown() then
                tracker._out = {
                    { text = "|cff33f29eGoal & Dungeon Tracker|r" },
                    { text = "Get: Sample Dungeon Quest", indent = 8, sub = "|cffe5a95cDesolace|r" },
                    { text = "|cffffd200Craft Goal|r x5", indent = 8, sub = "Heavy Leather 12/20" },
                }
                tracker:Show()
                layoutTracker()
            end
        end,
        endPreview = function() G.Update() end,
    })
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
    if FP.MarketUI and FP.MarketUI.UpdateShopping then FP.MarketUI.UpdateShopping() end
end

-- Goal list changed: forget old alert state so new needs start fresh.
function G.Changed()
    enough, allReady = {}, false
    local lines = G.Shopping()
    for _, l in ipairs(lines) do enough[l.id] = l.short == 0 and l.craft == 0 end
    allReady = select(2, G.Summary(lines)) == 0
    updateTracker(lines)
    if FP.CraftUI then FP.CraftUI.Update() end
    if FP.MarketUI and FP.MarketUI.UpdateShopping then FP.MarketUI.UpdateShopping() end
    if FP.Merchant then FP.Merchant.Update() end
end

function G.ToggleTracker()
    FP.db.tracker = FP.db.tracker or {}
    FP.db.tracker.hidden = not FP.db.tracker.hidden
    G.Update()
end

local function soon() FP:Schedule("goals", 0.5, G.Update) end
FP:On("BAG_UPDATE_DELAYED", soon)
FP:On("QUEST_LOG_UPDATE", soon)
FP:On("QUEST_ACCEPTED", soon)
FP:On("QUEST_REMOVED", soon)
FP:On("QUEST_TURNED_IN", soon)
FP:On("ZONE_CHANGED_NEW_AREA", soon)
FP:On("ZONE_CHANGED", soon)
FP:On("ZONE_CHANGED_INDOORS", soon)
FP:On("PLAYER_UPDATE_RESTING", soon)
FP:On("PLAYER_ENTERING_WORLD", soon)
FP:On("BAG_UPDATE_COOLDOWN", refreshTrackerCooldowns)
FP:On("SPELL_UPDATE_COOLDOWN", refreshTrackerCooldowns)
FP:On("PLAYER_REGEN_ENABLED", function()
    if pendingCombatTracker then
        pendingCombatTracker = false
        G.Update()
    end
end)
FP:On("GET_ITEM_INFO_RECEIVED", function() if tracker and tracker:IsShown() then soon() end end)
FP:On("PLAYER_LOGIN", function() C_Timer.After(4, G.Changed) end)
