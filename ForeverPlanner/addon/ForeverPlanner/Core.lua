-- Forever Planner: core (namespace, saved settings, events, timers, slash commands)
local ADDON, FP = ...
_G.ForeverPlanner = FP
FP.version = "0.1.0"

---------------------------------------------------------------------------
-- Output
---------------------------------------------------------------------------
local PREFIX = "|cff33ff99Forever Planner|r: "

function FP:Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. tostring(msg))
end

function FP.Money(copper)
    copper = math.floor(copper or 0)
    if GetCoinTextureString then return GetCoinTextureString(copper) end
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    if g > 0 then return string.format("%dg %ds %dc", g, s, c) end
    if s > 0 then return string.format("%ds %dc", s, c) end
    return string.format("%dc", c)
end

---------------------------------------------------------------------------
-- Events: several handlers per event, each one isolated with pcall so one
-- failure can't break the others. Events Forever doesn't know are skipped.
---------------------------------------------------------------------------
local frame = CreateFrame("Frame")
local handlers = {}

function FP:On(event, fn, unit)
    if not handlers[event] then
        local ok
        if unit then
            ok = pcall(frame.RegisterUnitEvent, frame, event, unit)
        else
            ok = pcall(frame.RegisterEvent, frame, event)
        end
        if not ok then return false end
        handlers[event] = {}
    end
    table.insert(handlers[event], fn)
    return true
end

frame:SetScript("OnEvent", function(_, event, ...)
    local list = handlers[event]
    if not list then return end
    for i = 1, #list do
        local ok, err = pcall(list[i], event, ...)
        if not ok then geterrorhandler()(err) end
    end
end)

-- Run fn once after `delay` seconds; repeated calls with the same key while
-- waiting are merged into that one run.
local pending = {}
function FP:Schedule(key, delay, fn)
    if pending[key] then return end
    pending[key] = true
    C_Timer.After(delay, function()
        pending[key] = nil
        local ok, err = pcall(fn)
        if not ok then geterrorhandler()(err) end
    end)
end

---------------------------------------------------------------------------
-- Saved settings (per character, since class and professions differ)
---------------------------------------------------------------------------
FP.CATEGORIES = {
    { key = "food",    label = "Food",            short = "Food" },
    { key = "drink",   label = "Drink",           short = "Drink" },
    { key = "petfood", label = "Pet food",        short = "Pet" },
    { key = "ammo",    label = "Ammo",            short = "Ammo" },
    { key = "bandage", label = "Bandages",        short = "Bandages" },
    { key = "healpot", label = "Healing potions", short = "HP pots" },
    { key = "manapot", label = "Mana potions",    short = "MP pots" },
    { key = "lure",    label = "Fishing lures",   short = "Lures" },
}

local DEFAULTS = {
    counter = { shown = true, locked = false },
    triggers = {
        city = true,      -- entering a city or inn (rested area)
        vendor = true,    -- restock panel at vendors
        bank = true,      -- banker holds what your bags are missing
        leaving = true,   -- leaving a rested area or hearthing while short
        low = true,       -- a category drops below its minimum
        pet = true,       -- pet is no longer happy
    },
    screenAlert = true,
    sound = true,
    topUp = 80,        -- vendors offer a top-up below this % of "restock to"
    minimap = { shown = false, angle = 200 },
    -- Items not to sell: quest turn-ins and writ orders (on), craft-goal materials,
    -- a mark in the bags, and a warning with buyback if one is sold anyway.
    keep = { on = true, goals = true, bags = true, warn = true },
    -- Unfinished quest-kill and drop mobs: raid icons (0 = cycle Skull, Cross, Star...),
    -- alerts, mark ding with cooldown, dungeon/boss loot reminders, and max nameplate range.
    questMarks = {
        on = true, raidIcon = true, alert = true, drops = true,
        markSound = true, markSoundCooldown = 15, lootReminder = true,
        maxRange = true, icon = 0,
    },
    craftView = "plan",   -- crafting planner: "plan" (skill-ups) or "known" (every known recipe)
    cats = {},
    tracked = {},         -- [itemID] = { enabled, min, target }
    bank = nil,           -- last bank visit: { at, counts = {}, items = {} }
    pet = nil,            -- last known pet: { name, family, level, foodTypes = {} }
}

local function fill(dst, src)
    for k, v in pairs(src) do
        if dst[k] == nil then
            if type(v) == "table" then
                dst[k] = {}
                fill(dst[k], v)
            else
                dst[k] = v
            end
        elseif type(v) == "table" and type(dst[k]) == "table" then
            fill(dst[k], v)
        end
    end
end

-- Category defaults depend on class and professions, so they're set at login.
local function categoryDefaults()
    local _, class = UnitClass("player")
    local hunter = class == "HUNTER"
    local usesMana = UnitPowerType("player") == 0 or class == "DRUID"
    local fishing, firstAid
    if GetProfessions then
        local _, _, _, f, _, fa = GetProfessions()
        fishing, firstAid = f, fa
    end
    return {
        food    = { enabled = true,              min = 10,   target = 20 },
        drink   = { enabled = usesMana,          min = 10,   target = 20 },
        petfood = { enabled = hunter,            min = 10,   target = 20 },
        ammo    = { enabled = hunter,            min = 1000, target = 2000 },
        bandage = { enabled = firstAid ~= nil,   min = 10,   target = 20 },
        healpot = { enabled = false,             min = 5,    target = 10 },
        manapot = { enabled = false,             min = 5,    target = 10 },
        lure    = { enabled = fishing ~= nil,    min = 3,    target = 10 },
    }
end

FP:On("ADDON_LOADED", function(_, name)
    if name ~= ADDON then return end
    ForeverPlannerCharDB = ForeverPlannerCharDB or {}
    FP.db = ForeverPlannerCharDB
    fill(FP.db, DEFAULTS)
end)

FP:On("PLAYER_LOGIN", function()
    fill(FP.db.cats, categoryDefaults())
    if FP.OnLogin then FP:OnLogin() end
end)

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
local function itemIDFrom(text)
    if not text then return nil end
    return tonumber(text:match("item:(%d+)")) or tonumber(text:match("^%s*(%d+)"))
end

-- Optional add-ons: each one adds something; nothing needs them.
FP.OPTIONAL = {
    { name = "Auctionator", check = function() return Auctionator and Auctionator.API and true end,
      with = "auction house prices on shopping lists, one-click AH searches for goal materials and writs",
      without = "items to buy are listed by name" },
    { name = "TomTom", check = function() return TomTom and TomTom.AddWaypoint and true end,
      with = "on-screen arrows to writ customers, trade vendors and attunement NPCs",
      without = "the game's own map pin, or coordinates in chat" },
    { name = "QuestieDB", check = function() return _G.LibQuestieDB and true end,
      with = "where items come from (vendor, drop, craft), the full pet food list, inn detection outside cities, attunement checks, exact quest-kill & quest-drop NPC IDs",
      without = "items marked farm, pet food checked while your pet is out, capitals only, quest kills matched by name (no drop-mob lookup)" },
    { name = "a data broker display (Titan Panel, ChocolateBar...)", check = function() return LibStub and LibStub("LibDataBroker-1.1", true) and true end,
      with = "a Forever Planner launcher on your display bar",
      without = "use the minimap button, counter or tracker" },
}

local HELP = {
    "/fp - open the restock options",
    "/fp status - list every category and what you carry",
    "/fp craft - crafting planner: skill-ups ready now, missing mats, recipes to learn",
    "/fp goals - craft goals: shopping list, vendor and auction house buying",
    "/fp tracker - show or hide the on-screen goal tracker",
    "/fp writs - your Craftsman's Writs (where to deliver) and every order",
    "/fp favor - Merchant's Favor recipes: price, skill, Honored; your standing",
    "/fp attune - attunement steps for your faction (Onyxia), with progress and tracking",
    "/fp keep - items in your bags you shouldn't sell (quest turn-ins, writ orders, goal materials)",
    "/fp marks - unfinished quest-kill enemies being marked with raid icons and alerts",
    "/fp tweaks - recommended visual & quality-of-life console commands",
    "/fp minimap - show or hide the minimap button (click the counter or tracker for the same menu)",
    "/fp macros - class macros and the weapon swap builder",
    "/fp version - add-on and recipe data versions",
    "/fp addons - optional add-ons Forever Planner works with, and which you have",
    "/fp counter - show or hide the on-screen counter",
    "/fp lock - lock or unlock the counter",
    "/fp track [item] [min] [target] - restock a specific item (shift-click it into chat)",
    "/fp untrack [item] - stop tracking it",
    "/fp resetpos - move the counter back to the middle of the screen",
}

SLASH_FOREVERPLANNER1 = "/fp"
SLASH_FOREVERPLANNER2 = "/foreverplanner"
SlashCmdList.FOREVERPLANNER = function(msg)
    msg = msg or ""
    local cmd, rest = msg:match("^%s*(%S*)%s*(.-)%s*$")
    cmd = (cmd or ""):lower()

    if cmd == "" or cmd == "options" or cmd == "config" then
        FP.UI.ToggleOptions()
    elseif cmd == "craft" or cmd == "crafting" or cmd == "plan" then
        FP.CraftUI.Toggle()
    elseif cmd == "goals" or cmd == "goal" then
        FP.CraftUI.ShowGoals()
    elseif cmd == "tracker" then
        FP.Goals.ToggleTracker()
    elseif cmd == "writs" or cmd == "writ" then
        FP.CraftUI.ShowWrits()
    elseif cmd == "favor" or cmd == "favour" or cmd == "trade" then
        FP.CraftUI.ShowFavor()
    elseif cmd == "attune" or cmd == "attunement" or cmd == "attunements" or cmd == "ony" then
        FP.Attune.Toggle()
    elseif cmd == "keep" or cmd == "dontsell" or cmd == "questitems" then
        FP.Keep.PrintList()
    elseif cmd == "marks" or cmd == "mark" or cmd == "hunt" or cmd == "questmarks" then
        FP.QuestMarks.Command(rest)
    elseif cmd == "tweaks" or cmd == "tweak" or cmd == "cvars" or cmd == "console" then
        if FP.Tweaks then FP.Tweaks.Toggle() end
    elseif cmd == "menu" then
        FP.UI.ShowMenu(UIParent)
    elseif cmd == "minimap" then
        FP.UI.SetMinimapShown(not FP.db.minimap.shown)
        FP:Print("Minimap button " .. (FP.db.minimap.shown and "shown." or "hidden."))
    elseif cmd == "macros" or cmd == "macro" or cmd == "swap" then
        FP.Macros.Toggle()
    elseif cmd == "status" then
        FP.Restock.PrintStatus()
    elseif cmd == "counter" then
        FP.db.counter.shown = not FP.db.counter.shown
        FP:Refresh()
        FP:Print("Counter " .. (FP.db.counter.shown and "shown." or "hidden."))
    elseif cmd == "lock" then
        FP.db.counter.locked = not FP.db.counter.locked
        FP:Print("Counter " .. (FP.db.counter.locked and "locked." or "unlocked; drag it to move it."))
    elseif cmd == "resetpos" then
        FP.db.counter.point = nil
        FP.UI.PlaceCounter()
    elseif cmd == "track" then
        local id = itemIDFrom(rest)
        if not id then FP:Print("Usage: /fp track [item link or ID] [min] [target]"); return end
        local after
        if rest:find("|H") then
            after = rest:gsub("|c.-|r", "")      -- drop the item link
        else
            after = rest:gsub("^%s*%d+", "")     -- drop the leading item ID
        end
        local min, target = after:match("(%d+)%s*(%d*)")
        min = tonumber(min) or 5
        target = tonumber(target) or min * 2
        FP.db.tracked[id] = { enabled = true, min = min, target = math.max(target, min) }
        FP:Refresh()
        FP:Print(string.format("Tracking %s: keep at least %d, restock to %d.", FP.Items.Name(id), min, math.max(target, min)))
    elseif cmd == "addons" or cmd == "addon" or cmd == "optional" then
        FP:Print("Works on its own. These optional add-ons add to it:")
        for _, o in ipairs(FP.OPTIONAL) do
            local have = o.check()
            FP:Print(string.format("  %s%s|r: %s%s", have and "|cff40ff40" or "|cff808080", o.name,
                o.with, have and "" or (" |cff808080(without it: " .. o.without .. ")|r")))
        end
    elseif cmd == "version" then
        local meta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
        local mine = meta and meta(ADDON, "Version") or "?"
        local embedded = FP.EmbeddedProfessionDB or "?"
        local ok, installed = pcall(meta, "ProfessionDB", "Version")
        installed = ok and installed and installed:gsub("^ProfessionDB%-v", "") or nil
        local lib = LibStub and LibStub("LibProfessionDB-1.0", true)
        local _, minor = LibStub and LibStub:GetLibrary("LibProfessionDB-1.0", true)
        FP:Print(string.format("Forever Planner %s. Recipe data: embedded ProfessionDB %s%s; library %s (minor %s).",
            mine, embedded,
            installed and (", installed ProfessionDB " .. installed) or "",
            lib and "loaded" or "|cffff4040missing|r", tostring(minor or "?")))
        local function parts(v)
            local a, b, c = tostring(v):match("(%d+)%.(%d+)%.?(%d*)")
            return tonumber(a) or 0, tonumber(b) or 0, tonumber(c) or 0
        end
        if installed then
            local a1, b1, c1 = parts(installed)
            local a2, b2, c2 = parts(embedded)
            if a1 > a2 or (a1 == a2 and (b1 > b2 or (b1 == b2 and c1 > c2))) then
                FP:Print("Your installed ProfessionDB is newer, so its data is used too. (Dev: run tools/update-libs.ps1 to refresh the embedded copy.)")
            end
        end
    elseif cmd == "debug" and rest == "town" then
        local t = FP.Merchant.InTown()
        FP:Print(string.format("Resting: %s.  Town check: %s (map %s).", tostring(IsResting()),
            t == nil and "can't tell yet" or (t and "town" or "not a town, e.g. a campfire"), tostring(FP.Merchant.PlayerMap())))
    elseif cmd == "debug" and rest == "quiver" then
        local GetInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
        for bag = 1, (NUM_BAG_SLOTS or 4) do
            local invID = C_Container and C_Container.ContainerIDToInventoryID
                and select(2, pcall(C_Container.ContainerIDToInventoryID, bag))
            local id = type(invID) == "number" and GetInventoryItemID("player", invID)
            local name = (C_Container and C_Container.GetBagName and C_Container.GetBagName(bag)) or "?"
            local classID, subID
            if id then classID, subID = select(6, GetInstant(id)) end
            FP:Print(string.format("bag %d: inv %s, item %s (%s), class %s/%s, %d slots",
                bag, tostring(invID), tostring(id), name, tostring(classID), tostring(subID),
                (C_Container and C_Container.GetContainerNumSlots(bag)) or 0))
        end
    elseif cmd == "untrack" then
        local id = itemIDFrom(rest)
        if id and FP.db.tracked[id] then
            FP.db.tracked[id] = nil
            FP:Refresh()
            FP:Print("Stopped tracking " .. FP.Items.Name(id) .. ".")
        else
            FP:Print("That item isn't tracked.")
        end
    else
        for _, line in ipairs(HELP) do FP:Print(line) end
    end
end
