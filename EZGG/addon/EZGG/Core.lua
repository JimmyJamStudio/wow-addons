-- EZGG: core (namespace, saved settings, events, timers, slash commands)
local ADDON, FP = ...
_G.EZGG = FP
FP.version = "0.3.53"

---------------------------------------------------------------------------
-- Output
---------------------------------------------------------------------------
local PREFIX = "|cff33ff99EZGG|r: "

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

-- `unit` filters per handler: when handlers of one event want different units,
-- the frame listens to every unit and each handler still sees only its own.
function FP:On(event, fn, unit)
    local list = handlers[event]
    if not list then
        local ok
        if unit then
            ok = pcall(frame.RegisterUnitEvent, frame, event, unit)
        else
            ok = pcall(frame.RegisterEvent, frame, event)
        end
        if not ok then return false end
        list = { unit = unit or false }
        handlers[event] = list
    elseif list.unit and list.unit ~= unit then
        frame:UnregisterEvent(event)
        frame:RegisterEvent(event)
        list.unit = false
    end
    list[#list + 1] = { fn = fn, unit = unit }
    return true
end

frame:SetScript("OnEvent", function(_, event, arg1, ...)
    local list = handlers[event]
    if not list then return end
    if FP.NoteEvent then FP.NoteEvent(event, arg1) end
    for i = 1, #list do
        local h = list[i]
        if not h.unit or (not (issecretvalue and issecretvalue(arg1)) and h.unit == arg1) then
            local ok, err = pcall(h.fn, event, arg1, ...)
            if not ok then geterrorhandler()(err) end
        end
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

-- Cooldowns started before the PC booted come back with `start` wrapped as an unsigned
-- 32-bit millisecond count: 2^32 / 1000 s ahead of GetTime() (a 1-day CD shows "51 days").
local COOLDOWN_WRAP = 4294967.296
function FP.UnwrapCooldownStart(start)
    if type(start) ~= "number" or (issecretvalue and issecretvalue(start)) then return start end
    local now = (GetTime and GetTime()) or 0
    if start > now + 60 then start = start - COOLDOWN_WRAP end
    return start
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
    counter = { shown = true, locked = false, layout = "bar" },
    windowSkin = "forged",          -- "forged" | "atmospheric" | "slate"
    hudStyle = "glass",             -- "glass" | "minimal" (transparent) | "solid"
    hudFont = "classic_outline",    -- "classic_outline" | "classic" | "sans_outline" | "sans"
    hudFontSize = "normal",         -- "small" | "normal" | "large"
    alertStyle = "banner",    -- "banner" | "minimal" (floating text) | "compact" | "chat"
    partySync = true,         -- share & display party quest progress over addon comms
    devilsaurRoutes = true,   -- draw Un'Goro Crater Devilsaur patrol routes on the World Map
    tracker = {
        zoneQuests = true,
        showTrackedInZones = true, -- tracked dungeon/attunement quests also listed under their zone
        autoCollapseZones = true,
        hideBlizzTracker = true,  -- EZGG's tracker replaces Blizzard's and Questie's on-screen lists
    },
    mountBtn = { shown = true, onlyMounted = false, preferEpic = true, mode = "random", pick = nil },
    triggers = {
        city = true,      -- entering a city or inn (rested area)
        vendor = true,    -- restock panel at vendors
        bank = true,      -- banker holds what your bags are missing
        leaving = true,   -- leaving a rested area or hearthing while short
        low = true,       -- a category drops below its minimum
        pet = true,       -- pet is no longer happy
    },
    screenAlert = true,
    alertDuration = 4,
    alertQuietCombat = false,
    alertQuests = true,
    alertArrivals = false,
    alertChime = false,
    sound = true,
    topUp = 80,        -- vendors offer a top-up below this % of "restock to"
    -- Opt-in automatic buying when opening a vendor (off by default; hold Shift to bypass).
    autoBuy = {
        enabled = false,
        onlyBest = true,   -- only buy if highest vendor tier for your level (or your explicit pick)
        onlyLow = false,   -- false = top up using topUp %; true = only buy when below "Keep min"
        cats = {
            ammo = true,
            food = true,
            drink = true,
            petfood = false,
            bandage = false,
            healpot = false,
            manapot = false,
            lure = false,
            tracked = false,
            goals = false,
        },
    },
    minimap = { shown = true, angle = 200 },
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
    -- Pop-ups when an herb, ore vein or skinnable corpse is next to you (gathering professions only).
    gather = { herbs = true, ore = true, skin = true, chat = false },
    -- "!" and "?" quest pins on the world map and minimap from EZGG's own quest data.
    -- mode "auto": with Questie on, only quests Questie doesn't have; "all": every quest.
    questPins = { on = true, map = true, minimap = true, mode = "auto", low = false },
    craftView = "plan",   -- crafting planner: "plan" (skill-ups) or "known" (every known recipe)
    collector = { enabled = true }, -- passive account-wide Forever world data collector (EZGGCollectedDB)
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

local function getAddonVersion()
    local meta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    return (meta and meta(ADDON, "Version")) or "0.3.5"
end

local function compareVer(a, b)
    local function parts(v)
        local x, y, z = tostring(v or ""):match("(%d+)%.(%d+)%.?(%d*)")
        return tonumber(x) or 0, tonumber(y) or 0, tonumber(z) or 0
    end
    local a1, a2, a3 = parts(a)
    local b1, b2, b3 = parts(b)
    if a1 ~= b1 then return a1 - b1 end
    if a2 ~= b2 then return a2 - b2 end
    return a3 - b3
end

-- Who you share an Auction House with. WoW: Forever has one server per ruleset and gives
-- addons an empty realm name, so there it's the ruleset: "PvE", "PvP", "RP", "RP-PvP" or
-- "Hardcore". Elsewhere the realm's name. "" when the game says neither.
local realmName
function FP.Realm()
    if realmName then return realmName end
    local r = GetRealmName and GetRealmName()
    if type(r) ~= "string" then r = "" end
    if r == "" and C_GameRules and C_GameRules.IsGameRuleActive and Enum and Enum.GameRule then
        local known = false
        local function active(rule)
            local id = Enum.GameRule[rule]
            if id == nil then return false end
            local ok, on = pcall(C_GameRules.IsGameRuleActive, id)
            known = known or ok
            return ok and on == true
        end
        local pvp, rp, hc = active("PvPRuleset"), active("RPRuleset"), active("HardcoreRuleset")
        if hc then r = "Hardcore"
        elseif pvp and rp then r = "RP-PvP"
        elseif pvp then r = "PvP"
        elseif rp then r = "RP"
        elseif known then r = "PvE" end
    end
    if r ~= "" and IsLoggedIn and IsLoggedIn() then realmName = r end   -- settled once logged in
    return r
end

-- "Horde" or "Alliance", or nil when the game doesn't say (yet).
function FP.Faction()
    local f = UnitFactionGroup and UnitFactionGroup("player")
    return (f == "Horde" or f == "Alliance") and f or nil
end

-- This character's full name. First names aren't unique on WoW: Forever; first + last is.
function FP.CharacterName()
    local name, last
    if UnitNameUnmodified then name, last = UnitNameUnmodified("player") end
    if not name and UnitName then name, last = UnitName("player") end
    name = name or "?"
    if type(last) == "string" and last ~= "" then return name .. " " .. last end
    return name
end

-- Peer version check prefix (the check itself is at the end of this file).
local VER_PREFIX = "EZGGVer"

FP:On("ADDON_LOADED", function(_, name)
    if name ~= ADDON then return end
    EZGGCharDB = EZGGCharDB or {}
    FP.db = EZGGCharDB
    if FP.db.minimap and FP.db.minimap.v2DefaultShown == nil then
        FP.db.minimap.shown = true
        FP.db.minimap.v2DefaultShown = true
    end
    fill(FP.db, DEFAULTS)
    -- Hiding other trackers used to be off by default; switch it on once, then respect unticking it.
    if FP.db.tracker.hideExtDefaultOn == nil then
        FP.db.tracker.hideBlizzTracker = true
        FP.db.tracker.hideExtDefaultOn = true
    end
    FP.VERSION = getAddonVersion()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        pcall(C_ChatInfo.RegisterAddonMessagePrefix, VER_PREFIX)
        pcall(C_ChatInfo.RegisterAddonMessagePrefix, "EZGGQSync")
    end
end)

FP:On("PLAYER_LOGIN", function()
    fill(FP.db.cats, categoryDefaults())
    if FP.VERSION then
        local prev = FP.db.lastVersion
        if prev and compareVer(prev, FP.VERSION) > 0 then
            FP:Print(string.format("|cffffd240Version mismatch:|r loaded EZGG v%s over settings from v%s. Check your CurseForge / AddOns folder for an older copy.",
                FP.VERSION, prev))
        else
            FP.db.lastVersion = FP.VERSION
        end
    end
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
    { name = "TomTom", check = function() return TomTom and TomTom.AddWaypoint and true end,
      short = "Optional (EZGG includes its own built-in Emerald Waypoint Arrow!)",
      with = "optional TomTom arrow handoff (toggleable by right-clicking the EZGG Waypoint Arrow)",
      without = "uses EZGG's built-in rotating Emerald Waypoint Arrow + /way + native map pin",
      url = "https://www.curseforge.com/wow/addons/tomtom" },
    { name = "QuestieDB", check = function() return _G.LibQuestieDB and true end,
      short = "Quest-drop mob marks, item/vendor sources, pet food & inns (bundled with Questie)",
      with = "where items come from (vendor, drop, craft), the full pet food list, inn detection outside cities, attunement checks, exact quest-kill & quest-drop NPC IDs",
      without = "items marked farm, pet food checked while your pet is out, capitals only, quest kills matched by name (no drop-mob lookup)",
      url = "https://www.curseforge.com/wow/addons/questiedb" },
    { name = "Auctionator", check = function() return Auctionator and Auctionator.API and true end,
      short = "Optional (EZGG includes its own built-in AH Market Scanner & Stock Charts!)",
      with = "1-click Auctionator shopping list searches in addition to EZGG Market prices",
      without = "uses EZGG's built-in Market scanner (/ezgg market) for live AH prices, trends & tooltips",
      url = "https://www.curseforge.com/wow/addons/auctionator" },
    { name = "a data broker display (Titan Panel, ChocolateBar...)", check = function() return LibStub and LibStub("LibDataBroker-1.1", true) and true end,
      with = "a EZGG launcher on your display bar",
      without = "use the minimap button, counter or tracker" },
}

local HELP = {
    "/ezgg - open the unified EZGG Hub",
    "/ezgg status - list every category and what you carry",
    "/ezgg craft - crafting planner: skill-ups ready now, missing mats, recipes to learn",
    "/ezgg profit - what each recipe you know earns at current Auction House prices",
    "/ezgg cost [name] - material cost of any recipe or enchant, any profession (/ezgg cost crusader)",
    "/ezgg market - AH market analytics, 45-day price charts, Movers & watchlist (/ezgg market scan)",
    "/ezgg gold - gold ledger: money in and out by source (AH sales, vendors, loot, repairs...)",
    "/ezgg goals - craft queue: shopping list, vendor and auction house buying (/ezgg craftqueue)",
    "/ezgg tracker - show or hide the on-screen goal tracker",
    "/ezgg writs - your Craftsman's Writs (where to deliver) and every order",
    "/ezgg favor - Merchant's Favor recipes: price, skill, Honored; your standing",
    "/ezgg raid - raid readiness, enchants and supplies (/ezgg prep)",
    "/ezgg talents - record your class's talent tree for the raid log analyzer",
    "/ezgg rep - reputation gained in the last hour, with rep per kill (recorded automatically)",
    "/ezgg gear - your hit chance and which items give it (your gear is recorded for the raid log analyzer)",
    "/ezgg gear plan - Hunter gear swaps for 8% hit with current talents (/ezgg gear ranks compares Surefooted ranks)",
    "/ezgg gear plan base - Compare Hunter gear without enchants",
    "/ezgg gear sample - save a local gear test before and after a swap (keeps two per character)",
    "/ezgg travel - swap mount-speed Travel Gear on/off (/ezgg travel ui to configure slots & item locks)",
    "/ezgg farm [material] - compare material prices and what 20 would sell for after the AH cut",
    "/ezgg de [item link or ID] - check or change disenchant rules for one item",
    "/ezgg session - gold per hour this session (starts by itself when you farm); stop, start, history, auto",
    "/ezgg attune - attunement steps for your faction (Onyxia, Tier 0.5), with progress and tracking",
    "/ezgg secrets - WoW: Forever secrets, hidden pets & toys with tracker pinning",
    "/ezgg dungeons - all 28 Classic + Forever dungeon quests (Lv 13-60) by faction & class (/ezgg wc, /ezgg mara, /ezgg brd)",
    "/ezgg sets - Lv 52-60 Dungeon Sets (Tier 0, Tier 0.5 upgrade quests, BRD/Scholo) with tracker pinning",
    "/ezgg keep - items in your bags you shouldn't sell (quest turn-ins, writ orders, goal materials)",
    "/ezgg pins - quest pins on the world map and minimap: ! to pick up, ? to turn in (/ezgg pins all also pins quests Questie has, /ezgg pins low shows grey quests)",
    "/ezgg marks - unfinished quest-kill enemies being marked with raid icons and alerts",
    "/ezgg dawn - Argent Dawn On/Off button: swaps your Commission in for your weakest trinket and back (/ezgg dawn toggle)",
    "/ezgg xpbar - the XP / rep bar above your action bars: hide when empty, always hide, or game default",
    "/ezgg queue - timer bars for battleground, arena and Dungeon Finder invites; click one to enter (/ezgg queue test)",
    "/ezgg log - start or stop the combat log (/ezgg log auto logs every raid, /ezgg log dungeons adds dungeons, /ezgg log messages turns boss kill/wipe lines on or off)",
    "/ezgg gather - pop-ups for herbs, ore and skinnable corpses next to you (/ezgg gather setup turns on Soft-Interact, /ezgg gather debug shows what it sees)",
    "/ezgg tweaks - recommended visual & quality-of-life console commands",
    "/ezgg reals - Undermine Reals: today's boss Reals, the weekly In Demand & Pix Xizzix's rewards",
    "/ezgg minimap - show or hide the minimap button (click the counter or tracker for the same menu)",
    "/ezgg macros - class macros and the weapon swap builder",
    "/ezgg blocked - game actions that were blocked and blamed on EZGG, with what happened just before",
    "/ezgg news - what changed in the latest update",
    "/ezgg version - add-on and recipe data versions",
    "/ezgg addons - optional add-ons EZGG works with, and which you have",
    "/ezgg counter - show or hide the on-screen counter",
    "/ezgg lock - lock or unlock the counter",
    "/ezgg button - create a floating button (up to 12 per character)",
    "/ezgg dock [on|off] - group Mount and Dawn with the Quick Potion Bar or restore individual positions",
    "/ezgg move - move & scale all HUD elements (also works in WoW Edit Mode)",
    "/ezgg track [item] [min] [target] - restock a specific item (shift-click it into chat)",
    "/ezgg untrack [item] - stop tracking it",
    "/ezgg resetpos - reset all HUD & window positions and scales",
}

SLASH_EZGG1 = "/ezgg"
SLASH_EZGG2 = "/ez"
SLASH_EZGG3 = "/fp"
SlashCmdList.EZGG = function(msg)
    msg = msg or ""
    local cmd, rest = msg:match("^%s*(%S*)%s*(.-)%s*$")
    cmd = (cmd or ""):lower()

    if cmd == "" then
        if FP.UI and FP.UI.ToggleHub then FP.UI.ToggleHub() else FP.UI.ToggleOptions() end
    elseif cmd == "home" then
        FP.Theme.OpenHub("home")
    elseif cmd == "tour" then
        FP.UI.StartTour()
    elseif cmd == "options" or cmd == "config" or cmd == "settings" then
        FP.UI.ToggleOptions()
    elseif cmd == "craft" or cmd == "crafting" or cmd == "plan" then
        FP.CraftUI.Toggle()
    elseif cmd == "gold" or cmd == "ledger" or cmd == "money" then
        FP.MarketUI.ShowGold()
    elseif cmd == "profit" or cmd == "profits" then
        FP.CraftUI.ShowProfit()
    elseif cmd == "cost" or cmd == "costs" or cmd == "lookup" or cmd == "recipe" or cmd == "recipes" then
        FP.CraftUI.ShowLookup(rest)
    elseif cmd == "dawn" or cmd == "ad" or cmd == "argent" then
        FP.Dawn.Config().shown = true
        if (rest or ""):lower():match("^%s*toggle") then FP.Dawn.Toggle() end
        FP.Dawn.Update()
        local on, bag = FP.Dawn.Equipped(), FP.Dawn.InBags()
        if on then FP:Print("Argent Dawn is on. Click the Dawn button (or /ezgg dawn toggle) to swap your trinket back.")
        elseif bag then FP:Print("Argent Dawn is off. Click the Dawn button (or /ezgg dawn toggle) to put it on.")
        else FP:Print("No Argent Dawn Commission in your bags. The Dawn button shows up once you carry one.") end
    elseif cmd == "gear" then
        if FP.Gear then FP.Gear.Command(rest) end
    elseif cmd == "session" or cmd == "gph" or cmd == "goldhour" then
        if FP.Session then FP.Session.Command(rest) end
    elseif cmd == "rep" or cmd == "reputation" then
        if FP.Rep then FP.Rep.Command(rest) end
    elseif cmd == "xpbar" or cmd == "repbar" or cmd == "xp" then
        local m = FP.XPBar.CycleMode()
        FP:Print(FP.XPBar.MODE_LABEL[m] .. ". (/ezgg xpbar again to change)")
    elseif cmd == "queue" or cmd == "pop" or cmd == "pvp" or cmd == "bg" then
        local sub = (rest or ""):lower():match("^%s*(%S*)")
        local c = FP.Queue.Config()
        if sub == "test" then
            c.shown = true
            FP.Queue.Preview(true, 30)
            FP:Print("Example queue pop bar for 30 seconds. Move it with /ezgg move.")
            FP:Schedule("queuetest", 30, function() FP.Queue.Preview(false) end)
        elseif sub == "on" or sub == "off" then
            c.shown = (sub == "on")
            FP.Queue.Refresh()
            FP.Queue.Status()
        elseif sub == "sound" then
            c.sound = not c.sound
            FP:Print("Queue pop warning sound (15 seconds left): " .. (c.sound and "on" or "off") .. ".")
        else
            FP.Queue.Status()
        end
    elseif cmd == "gather" or cmd == "gathering" or cmd == "nodes" then
        local sub = (rest or ""):lower():match("^%s*(%S*)")
        if sub == "setup" or sub == "on" then
            FP.Gather.Setup()
        elseif sub == "debug" then
            FP.Gather.debug = not FP.Gather.debug
            FP:Print("Gathering alert debug " .. (FP.Gather.debug and "on: walk up to a node." or "off."))
        else
            FP.Gather.Status()
        end
    elseif cmd == "goals" or cmd == "goal" or cmd == "craftqueue" or cmd == "shop" then
        FP.CraftUI.ShowGoals()
    elseif cmd == "tracker" then
        local sub, q = (rest or ""):match("^(%S+)%s*(.-)$")
        if sub and (sub:lower() == "debug" or sub:lower() == "find") then
            if FP.Goals and FP.Goals.DebugQuest then FP.Goals.DebugQuest(q) end
        else
            FP.Goals.ToggleTracker()
        end
    elseif cmd == "writs" or cmd == "writ" then
        FP.CraftUI.ShowWrits()
    elseif cmd == "favor" or cmd == "favour" or cmd == "trade" then
        FP.CraftUI.ShowFavor()
    elseif cmd == "raid" or cmd == "prep" then
        FP.Raid.Toggle()
    elseif cmd == "attune" or cmd == "attunement" or cmd == "attunements" or cmd == "ony" then
        FP.Attune.Toggle()
    elseif cmd == "secrets" or cmd == "secret" or cmd == "slime" or cmd == "gustjumper" or cmd == "tashkal" then
        if FP.Secrets then
            local pick = (cmd == "slime" and "excitable_slime")
                or (cmd == "gustjumper" and "musical_gustjumper")
                or (cmd == "tashkal" and "tashkal")
                or (rest ~= "" and rest or nil)
            if pick then FP.Secrets.Show(pick) else FP.Secrets.Toggle() end
        end
    elseif cmd == "t05" or cmd == "tier05" or cmd == "d2" then
        FP.Attune.Show("t05")
    elseif cmd == "dungeons" or cmd == "dungeon" or cmd == "dq" then
        if FP.Dungeons then FP.Dungeons.Toggle() end
    elseif cmd == "rfc" or cmd == "ragefire" then
        if FP.Dungeons then FP.Dungeons.Show("rfc") end
    elseif cmd == "thanes" or cmd == "hallofthanes" then
        if FP.Dungeons then FP.Dungeons.Show("thanes") end
    elseif cmd == "vc" or cmd == "deadmines" then
        if FP.Dungeons then FP.Dungeons.Show("deadmines") end
    elseif cmd == "wc" or cmd == "wailing" then
        if FP.Dungeons then FP.Dungeons.Show("wc") end
    elseif cmd == "lordaeron" then
        if FP.Dungeons then FP.Dungeons.Show("lordaeron") end
    elseif cmd == "sfk" or cmd == "shadowfang" then
        if FP.Dungeons then FP.Dungeons.Show("sfk") end
    elseif cmd == "stock" or cmd == "stockade" or cmd == "stockades" then
        if FP.Dungeons then FP.Dungeons.Show("stockade") end
    elseif cmd == "bfd" or cmd == "blackfathom" then
        if FP.Dungeons then FP.Dungeons.Show("bfd") end
    elseif cmd == "wetlands" or cmd == "excavation" then
        if FP.Dungeons then FP.Dungeons.Show("wetlands") end
    elseif cmd == "gnomer" or cmd == "gnomeregan" then
        if FP.Dungeons then FP.Dungeons.Show("gnomer") end
    elseif cmd == "rfk" then
        if FP.Dungeons then FP.Dungeons.Show("rfk") end
    elseif cmd == "dalaran" then
        if FP.Dungeons then FP.Dungeons.Show("dalaran") end
    elseif cmd == "sm" or cmd == "scarlet" then
        if FP.Dungeons then FP.Dungeons.Show("sm") end
    elseif cmd == "drowned" or cmd == "drownedcity" then
        if FP.Dungeons then FP.Dungeons.Show("drowned") end
    elseif cmd == "rfd" then
        if FP.Dungeons then FP.Dungeons.Show("rfd") end
    elseif cmd == "ulda" or cmd == "uldaman" then
        if FP.Dungeons then FP.Dungeons.Show("uldaman") end
    elseif cmd == "kroldok" then
        if FP.Dungeons then FP.Dungeons.Show("kroldok") end
    elseif cmd == "zf" or cmd == "zulfarrak" then
        if FP.Dungeons then FP.Dungeons.Show("zf") end
    elseif cmd == "alcaz" then
        if FP.Dungeons then FP.Dungeons.Show("alcaz") end
    elseif cmd == "blackmaw" then
        if FP.Dungeons then FP.Dungeons.Show("blackmaw") end
    elseif cmd == "shapers" or cmd == "shapersterrace" then
        if FP.Dungeons then FP.Dungeons.Show("shapers") end
    elseif cmd == "mara" or cmd == "maraudon" then
        if FP.Dungeons then FP.Dungeons.Show("maraudon") end
    elseif cmd == "st" or cmd == "sunken" or cmd == "sunkentemple" then
        if FP.Dungeons then FP.Dungeons.Show("sunkentemple") end
    elseif cmd == "brd" or cmd == "blackrockdepths" then
        if FP.Dungeons then FP.Dungeons.Show("brd") end
    elseif cmd == "brs" or cmd == "lbrs" or cmd == "ubrs" then
        if FP.Dungeons then FP.Dungeons.Show("brs") end
    elseif cmd == "scholo" or cmd == "scholomance" then
        if FP.Dungeons then FP.Dungeons.Show("scholo") end
    elseif cmd == "strat" or cmd == "stratholme" then
        if FP.Dungeons then FP.Dungeons.Show("strat") end
    elseif cmd == "dm" or cmd == "diremaul" then
        if FP.Dungeons then FP.Dungeons.Show("dm") end
    elseif cmd == "sets" or cmd == "set" or cmd == "dsets" or cmd == "tier0" then
        if FP.Dungeons then FP.Dungeons.Show("sets") end
    elseif cmd == "blocked" or cmd == "taint" then
        FP.Blocked.PrintLog()
    elseif cmd == "keep" or cmd == "dontsell" or cmd == "questitems" then
        FP.Keep.PrintList()
    elseif cmd == "pins" or cmd == "questpins" or cmd == "qp" then
        if FP.QuestPins then FP.QuestPins.Command(rest) end
    elseif cmd == "marks" or cmd == "mark" or cmd == "hunt" or cmd == "questmarks" then
        FP.QuestMarks.Command(rest)
    elseif cmd == "reals" or cmd == "undermine" or cmd == "pix" then
        if FP.Undermine then FP.Undermine.ToggleRewards() end
    elseif cmd == "tweaks" or cmd == "tweak" or cmd == "cvars" or cmd == "console" then
        if FP.Tweaks then FP.Tweaks.Toggle() end
    elseif cmd == "farm" then
        FP.MarketUI.ShowFarm(rest)
    elseif cmd == "de" or cmd == "disenchant" then
        FP.Market.DisenchantCommand(rest)
    elseif cmd == "market" or cmd == "ah" or cmd == "prices" or cmd == "stocks" then
        if rest == "scan" then
            if FP.Market and FP.Market.StartFullScan then FP.Market.StartFullScan() end
        elseif FP.MarketUI and FP.MarketUI.Toggle then
            FP.MarketUI.Toggle()
        end
    elseif cmd == "way" or cmd == "waypoint" or cmd == "arrow" then
        if FP.Waypoint and FP.Waypoint.Command then FP.Waypoint.Command(rest) end
    elseif cmd == "welcome" or cmd == "start" or cmd == "quickstart" or cmd == "guide" then
        if FP.UI and FP.UI.ShowWelcome then FP.UI.ShowWelcome() end
    elseif cmd == "menu" then
        FP.UI.ShowMenu(UIParent)
    elseif cmd == "minimap" then
        FP.UI.SetMinimapShown(not FP.db.minimap.shown)
        FP:Print("Minimap button " .. (FP.db.minimap.shown and "shown." or "hidden."))
    elseif cmd == "potions" or cmd == "pots" or cmd == "potbar" then
        FP.db.potionBar = FP.db.potionBar or { shown = true, count = 4, vertical = false }
        FP.db.potionBar.shown = not (FP.db.potionBar.shown ~= false)
        if FP.UI and FP.UI.UpdatePotionBar then FP.UI.UpdatePotionBar() end
        FP:Print("Quick Potion Bar " .. (FP.db.potionBar.shown and "shown." or "hidden."))
    elseif cmd == "macros" or cmd == "macro" or cmd == "swap" then
        FP.Macros.Toggle("macros")
    elseif cmd == "ranks" or cmd == "rank" or cmd == "spells" or cmd == "spellranks" then
        if FP.Macros and FP.Macros.Show then FP.Macros.Show("ranks") end
    elseif cmd == "travel" then
        if rest == "ui" or rest == "open" then
            if FP.Macros and FP.Macros.Show then FP.Macros.Show("travel") end
        elseif rest == "scan" or rest == "detect" then
            if FP.Travel and FP.Travel.AutoDetect then FP.Travel.AutoDetect(true) end
        elseif FP.Travel and FP.Travel.Toggle then
            FP.Travel.Toggle()
        end
    elseif cmd == "lockitem" or cmd == "protect" or (cmd == "lock" and rest ~= "") then
        local id = tonumber(rest:match("item:(%d+)")) or tonumber(rest)
        if id and FP.Keep and FP.Keep.Lock then
            local name = (FP.Items and FP.Items.Name and FP.Items.Name(id)) or ("item " .. id)
            FP.Keep.Lock(id, "Locked by you")
            FP:Print("|cff33f29eLocked:|r " .. name .. " (protected from selling & deleting).")
        elseif FP.Macros and FP.Macros.Show then
            FP.Macros.Show("travel")
        end
    elseif cmd == "unlock" or cmd == "unlockitem" or cmd == "unprotect" then
        local id = tonumber(rest:match("item:(%d+)")) or tonumber(rest)
        if id and FP.Keep and FP.Keep.Unlock then
            local name = (FP.Items and FP.Items.Name and FP.Items.Name(id)) or ("item " .. id)
            if FP.Keep.Unlock(id) then
                FP:Print("|cffffd240Unlocked:|r " .. name .. ".")
            else
                FP:Print(name .. " wasn't manually locked (note: Travel Gear items auto-unlock when removed from your Travel set).")
            end
        elseif FP.Macros and FP.Macros.Show then
            FP.Macros.Show("travel")
        end
    elseif cmd == "status" then
        FP.Restock.PrintStatus()
    elseif cmd == "counter" then
        FP.db.counter.shown = not FP.db.counter.shown
        FP:Refresh()
        FP:Print("Counter " .. (FP.db.counter.shown and "shown." or "hidden."))
    elseif cmd == "mount" or cmd == "dismount" then
        FP.db.mountBtn = FP.db.mountBtn or { shown = true, onlyMounted = false, mode = "random" }
        FP.db.mountBtn.shown = not FP.db.mountBtn.shown
        if FP.UI and FP.UI.UpdateMountButton then FP.UI.UpdateMountButton() end
        FP:Refresh()
        FP:Print("Mount/Dismount button " .. (FP.db.mountBtn.shown and "shown." or "hidden."))
    elseif cmd == "skin" or cmd == "fastskin" or cmd == "interact" then
        local key = rest and rest:match("^%s*(%S+)")
        if key then key = key:upper() end
        if FP.Tweaks and FP.Tweaks.EnableFastSkinning then
            FP.Tweaks.EnableFastSkinning(key)
        end
    elseif cmd == "fish" or cmd == "fishing" then
        local arg = rest and rest:match("^%s*(%S+)")
        if arg and arg ~= "" then
            local low = arg:lower()
            if low == "clear" or low == "unbind" then
                if FP.Fishing and FP.Fishing.SetKeybind then FP.Fishing.SetKeybind(nil) end
            elseif low == "button" or low == "btn" then
                if FP.Fishing and FP.Fishing.ShowButtonAgain then FP.Fishing.ShowButtonAgain() end
            else
                if FP.Fishing and FP.Fishing.SetKeybind then FP.Fishing.SetKeybind(arg:upper()) end
            end
        else
            if FP.Fishing and FP.Fishing.ToggleGear then FP.Fishing.ToggleGear() end
        end
    elseif cmd == "lock" then
        FP.db.counter.locked = not FP.db.counter.locked
        FP:Print("Counter " .. (FP.db.counter.locked and "locked." or "unlocked; drag it to move it."))
    elseif cmd == "button" or cmd == "buttons" then
        FP.Buttons.Add()
    elseif cmd == "dock" then
        local mode = rest:lower()
        if mode == "" then FP.Layout.SetUtilityDock(not FP.Layout.DockEnabled())
        elseif mode == "on" or mode == "off" then FP.Layout.SetUtilityDock(mode == "on")
        else FP:Print("Use /ezgg dock on or /ezgg dock off.") end
    elseif cmd == "move" or cmd == "layout" or cmd == "editmode" then
        if FP.Layout then FP.Layout.ToggleMove() end
    elseif cmd == "resetpos" then
        if FP.Layout then
            FP.Layout.ResetAll()
        else
            FP.db.counter.point = nil
            FP.UI.PlaceCounter()
        end
    elseif cmd == "track" then
        local id = itemIDFrom(rest)
        if not id then FP:Print("Usage: /ezgg track [item link or ID] [min] [target]"); return end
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
        FP:Print("Works on its own. These optional add-ons add to it (click 'Get link' in /ezgg options to copy URLs):")
        for _, o in ipairs(FP.OPTIONAL) do
            local have = o.check()
            local link = (not have and o.url) and (" — " .. o.url) or ""
            FP:Print(string.format("  %s%s|r: %s%s%s", have and "|cff40ff40" or "|cffffd240", o.name,
                o.with, have and "" or (" |cff808080(without it: " .. o.without .. ")|r"), link))
        end
    elseif cmd == "news" or cmd == "whatsnew" or cmd == "new" then
        if FP.News then FP.News.Show(true) end
    elseif cmd == "version" then
        local meta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
        local mine = meta and meta(ADDON, "Version") or "?"
        local embedded = FP.EmbeddedProfessionDB or "?"
        local ok, installed = pcall(meta, "ProfessionDB", "Version")
        installed = ok and installed and installed:gsub("^ProfessionDB%-v", "") or nil
        local lib = LibStub and LibStub("LibProfessionDB-1.0", true)
        local _, minor = LibStub and LibStub:GetLibrary("LibProfessionDB-1.0", true)
        FP:Print(string.format("EZGG %s%s. Recipe data: embedded ProfessionDB %s%s; library %s (minor %s).",
            mine,
            FP.newestPeerVersion and (" |cffffd240(v" .. FP.newestPeerVersion .. " seen in group/guild — update via CurseForge!)|r") or "",
            embedded,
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
    elseif cmd == "debug" and rest == "party" then
        if FP.PartyWatch then FP.PartyWatch.Toggle() end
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
    elseif cmd == "devilsaur" or cmd == "devilsaurs" then
        if FP.QuestMarks and FP.QuestMarks.ToggleDevilsaurRoutes then
            local on = FP.QuestMarks.ToggleDevilsaurRoutes()
            FP:Print("Un'Goro Devilsaur patrol routes on World Map: " .. (on and "|cff33f29eON|r" or "|cff8a909eOFF|r") .. ".")
        end
    elseif cmd == "log" or cmd == "combatlog" or cmd == "logging" then
        if FP.CombatLog then FP.CombatLog.Command(rest) end
    elseif cmd == "talents" or cmd == "talent" then
        if FP.Talents then FP.Talents.Record(true) end
    elseif cmd == "sync" or cmd == "partysync" then
        if FP.PartySync and FP.PartySync.RequestSync then
            FP.PartySync.RequestSync(true)
        else
            FP:Print("Party quest sync isn't loaded.")
        end
    elseif cmd == "collect" or cmd == "collector" or cmd == "data" then
        if FP.Collector and FP.Collector.Command then
            FP.Collector.Command(rest)
        else
            FP:Print("Data Collector isn't loaded.")
        end
    elseif cmd == "stamp" or cmd == "pin" then
        if FP.Collector and FP.Collector.Stamp then
            FP.Collector.Stamp(rest)
        end
    elseif cmd == "selftest" or cmd == "test" then
        local checks = {
            { "Restock.Rows",       function() return FP.Restock and FP.Restock.Rows(true) end },
            { "Items.BagIDs",       function() return FP.Items and FP.Items.BagIDs() end },
            { "Goals.Update",       function() if FP.Goals then FP.Goals.Update() end; return true end },
            { "HUD Styles",         function() if FP.ApplyHUDStyles then FP.ApplyHUDStyles() end; return true end },
            { "Crafting.Cooldowns", function() return FP.Crafting and FP.Crafting.ProfessionCooldowns() end },
            { "Crafting.Specs",     function()
                if not FP.Crafting then return false end
                for _, p in ipairs(FP.Crafting.Professions() or {}) do FP.Crafting.Specializations(p) end
                return true
            end },
            { "Dungeons.Tracker",   function() return FP.Dungeons and FP.Dungeons.TrackerLines() end },
            { "Dungeon Sets",       function() return FP.Dungeons and FP.Dungeons.SetTrackerLines() end },
            { "Attune.Tracker",     function() return FP.Attune and FP.Attune.TrackerLines() end },
            { "Secrets.Tracker",    function() return FP.Secrets and FP.Secrets.TrackerLines() end },
            { "Mount Button",       function() if FP.UI and FP.UI.UpdateMountButton then FP.UI.UpdateMountButton() end; return true end },
            { "Keep.Scan",          function() if FP.Keep and FP.Keep.Changed then FP.Keep.Changed() end; return true end },
            { "QuestMarks",         function() return FP.QuestMarks ~= nil end },
            { "Trade",              function() return FP.Trade ~= nil end },
            { "Merchant",           function() return FP.Merchant ~= nil end },
            { "Collector",          function() return FP.Collector and FP.Collector.Stats() ~= nil end },
        }
        local passed, failed = 0, 0
        for _, c in ipairs(checks) do
            local ok, res = pcall(c[2])
            if ok and res ~= false then
                passed = passed + 1
            else
                failed = failed + 1
                FP:Print(string.format("|cffff5555FAIL|r %s: %s", c[1], tostring(res)))
            end
        end
        if failed == 0 then
            FP:Print(string.format("|cff33f29eSelf-test passed (%d/%d checks OK).|r", passed, #checks))
        else
            FP:Print(string.format("|cffff5555Self-test finished: %d passed, %d failed.|r", passed, failed))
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

---------------------------------------------------------------------------
-- Peer-to-peer Version Check (notifies once per session if a guildmate or
-- party/raid member is running a newer release of EZGG, just like DBM!)
---------------------------------------------------------------------------
-- Wire format "V:x.y.z" on prefix EZGGVer (registered in ADDON_LOADED) is what every
-- EZGG release sends, so older clients still read it.
local verNotified = false
local verLastSent = {}

local function myVersion()
    return tostring(FP.VERSION or FP.version or "0.3.5")
end

local function parseSemver(v)
    if type(v) ~= "string" then return nil end
    local a, b, c = v:match("^(%d+)%.(%d+)%.(%d+)$")
    if not a then return nil end
    a, b, c = tonumber(a), tonumber(b), tonumber(c)
    if not (a and b and c) or a > 99 or b > 999 or c > 999 then return nil end
    return a, b, c
end

local function isNewerVersion(remote, localVer)
    local ra, rb, rc = parseSemver(remote)
    local la, lb, lc = parseSemver(localVer)
    if not (ra and la) then return false end
    if ra ~= la then return ra > la end
    if rb ~= lb then return rb > lb end
    return rc > lc
end
FP._IsNewerVersion = isNewerVersion

local function sendVersionPing(channel)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
    local nowT = (GetTime and GetTime()) or 0
    if verLastSent[channel] and (nowT - verLastSent[channel]) < 60 then return end
    verLastSent[channel] = nowT
    pcall(C_ChatInfo.SendAddonMessage, VER_PREFIX, "V:" .. myVersion(), channel)
end

local function broadcastVersion()
    -- Addon messages can be blocked in combat: try again shortly instead of dropping the ping.
    if InCombatLockdown and InCombatLockdown() then
        FP:Schedule("ver_ping", 10, broadcastVersion)
        return
    end
    if IsInGuild and IsInGuild() then sendVersionPing("GUILD") end
    if IsInGroup then
        local inInst = IsInGroup(LE_PARTY_CATEGORY_INSTANCE or 2)
        if inInst then
            sendVersionPing("INSTANCE_CHAT")
        elseif IsInRaid and IsInRaid() then
            sendVersionPing("RAID")
        elseif IsInGroup() then
            sendVersionPing("PARTY")
        end
    end
end

FP:On("PLAYER_LOGIN", function()
    FP:Schedule("ver_ping", 6, broadcastVersion)
end)

FP:On("GROUP_ROSTER_UPDATE", function()
    FP:Schedule("ver_ping", 4, broadcastVersion)
end)

FP:On("CHAT_MSG_ADDON", function(_, prefix, msg)
    if issecretvalue and (issecretvalue(prefix) or issecretvalue(msg)) then return end
    if prefix ~= VER_PREFIX or type(msg) ~= "string" then return end
    local remoteVer = msg:match("^V:([%d%.]+)$")
    if not remoteVer then return end
    local myVer = myVersion()
    if not isNewerVersion(remoteVer, myVer) then return end
    -- /ezgg version shows the newest one seen.
    if not FP.newestPeerVersion or isNewerVersion(remoteVer, FP.newestPeerVersion) then
        FP.newestPeerVersion = remoteVer
    end
    if verNotified then return end
    verNotified = true
    FP:Print(string.format(
        "|cff33f29eA newer version of EZGG (v%s) is available!|r You have v%s. Update via |cffffd240CurseForge|r or |cff6bb0ffjimmyjamstudio.com/ezgg|r",
        remoteVer, myVer))
end)
