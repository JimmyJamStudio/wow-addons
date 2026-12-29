-- EZGG: WoW: Forever Secrets guide & step-by-step tracker (/ezgg secrets).
-- Curated Forever-exclusive & Classic hidden pets, toys, and secret hunter tames
-- with verified QuestieDB Forever 1.60.1 quest IDs, item IDs, NPC/object coords,
-- 1-click waypoint arrows, 1-click emotes (/dance, /sing), and on-screen Tracker pinning.
local _, FP = ...
local S = {}
FP.Secrets = S

local ICON_SLIME   = "Interface\\Icons\\Spell_Nature_Acid_01"
local ICON_FROG    = "Interface\\Icons\\INV_Misc_Fish_33"
local ICON_CAT     = "Interface\\Icons\\Ability_Mount_JungleTiger"
local ICON_BAG     = "Interface\\Icons\\INV_Misc_Bag_10_Blue"
local ICON_BUG     = "Interface\\Icons\\INV_Misc_MonsterSpiderCarapace_01"
local ICON_WORG    = "Interface\\Icons\\Ability_Mount_BlackDireWolf"
local ICON_SPIDER  = "Interface\\Icons\\INV_Misc_Web_01"
local ICON_CHICKEN = "Interface\\Icons\\INV_Misc_Birdbeck_01"
local ICON_HEARTH  = "Interface\\Icons\\INV_Misc_Rune_01"
local ICON_KATANA  = "Interface\\Icons\\INV_Sword_35"
local ICON_TORCH   = "Interface\\Icons\\INV_Torch_Lit"
local ICON_BANDANA = "Interface\\Icons\\INV_Misc_Bandana_03"
local ICON_SIGN    = "Interface\\Icons\\INV_Misc_Note_01"
local ICON_REDBAG  = "Interface\\Icons\\INV_Misc_Bag_10_Red"
local ICON_DAWN    = "Interface\\Icons\\INV_Sword_39"
local ICON_SECRET  = "Interface\\Icons\\INV_Misc_Map_01"

-- Zones: { areaID, name, color }
local Z = {
    UNDERCITY    = { 1497,  "Undercity",           "|cffc084fc" },
    ZEPHRAS      = { 16593, "Zephras Isle",        "|cff38bdf8" },
    HYJAL        = { 616,   "Mount Hyjal",         "|cff4ade80" },
    BARRENS      = { 17,    "The Barrens",         "|cffe5a95c" },
    WESTFALL     = { 40,    "Westfall",            "|cfffbbf24" },
    STONETALON   = { 406,   "Stonetalon Mountains","|cfff97316" },
    LOCHMODAN    = { 38,    "Loch Modan",          "|cff60a5fa" },
    HILLSBRAD    = { 267,   "Hillsbrad Foothills", "|cff4ade80" },
    ARATHI       = { 45,    "Arathi Highlands",    "|cffe5a95c" },
    SWAMP        = { 8,     "Swamp of Sorrows",    "|cff4ade80" },
    STV          = { 33,    "Stranglethorn Vale",  "|cff4ade80" },
    DESOLACE     = { 405,   "Desolace",            "|cffe5a95c" },
    BURNING      = { 46,    "Burning Steppes",     "|cfff97316" },
    BRS          = { 1583,  "Lower Blackrock Spire","|cff38bdf8" },
    TANARIS      = { 440,   "Tanaris",             "|cfffbbf24" },
    FERALAS      = { 357,   "Feralas",             "|cff4ade80" },
    HINTERLANDS  = { 47,    "The Hinterlands",     "|cff4ade80" },
    EPL          = { 139,   "Eastern Plaguelands", "|cffc084fc" },
    SHENDRALAS   = { 16651, "Shen'dralas",         "|cffc084fc" },
    DUSKWOOD     = { 10,    "Duskwood",            "|cff60a5fa" },
    DUSTWALLOW   = { 15,    "Dustwallow Marsh",    "|cff60a5fa" },
    ALCAZ        = { 16620, "Alcaz Prison",        "|cff33f29e" },
    ORGRIMMAR    = { 1637,  "Orgrimmar",           "|cfff97316" },
    STORMWIND    = { 1519,  "Stormwind City",      "|cff60a5fa" },
    BRD          = { 1584,  "Blackrock Depths",    "|cfff97316" },
    WINTERSPRING = { 618,   "Winterspring",        "|cff38bdf8" },
    ASHENVALE    = { 331,   "Ashenvale",           "|cff4ade80" },
    DARKSHORE    = { 148,   "Darkshore",           "|cff60a5fa" },
    AZSHARA      = { 16,    "Azshara",             "|cfff97316" },
    DIREMAUL     = { 2557,  "Dire Maul",           "|cff4ade80" },
}

local function playerFaction()
    if UnitFactionGroup then
        local ok, f = pcall(UnitFactionGroup, "player")
        if ok and f then return f end
    end
    return "Horde"
end

local function playerClass()
    if UnitClass then
        local ok, _, c = pcall(UnitClass, "player")
        if ok and c then return c end
    end
    return nil
end

local function isQuestDone(qid)
    if not qid then return false end
    if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
        local ok, v = pcall(C_QuestLog.IsQuestFlaggedCompleted, qid)
        if ok and v then return true end
    elseif IsQuestFlaggedCompleted then
        local ok, v = pcall(IsQuestFlaggedCompleted, qid)
        if ok and v then return true end
    end
    return false
end

local function isQuestInLog(qid)
    if not qid then return false end
    if C_QuestLog and C_QuestLog.IsOnQuest then
        local ok, v = pcall(C_QuestLog.IsOnQuest, qid)
        if ok and v then return true end
    elseif GetQuestLogIndexByID then
        local ok, idx = pcall(GetQuestLogIndexByID, qid)
        if ok and idx and idx > 0 then return true end
    end
    return false
end

local function itemCount(itemID)
    if not itemID then return 0 end
    local fn = (C_Item and C_Item.GetItemCount) or GetItemCount
    if not fn then return 0 end
    local ok, n = pcall(fn, itemID, true)
    return (ok and type(n) == "number") and n or 0
end

local function hasToy(itemID)
    if not (itemID and PlayerHasToy) then return false end
    local ok, v = pcall(PlayerHasToy, itemID)
    return ok and v == true
end

local function secDB()
    FP.db = FP.db or {}
    FP.db.secrets = FP.db.secrets or { tracked = {}, steps = {}, done = {} }
    FP.db.secrets.tracked = FP.db.secrets.tracked or {}
    FP.db.secrets.steps   = FP.db.secrets.steps   or {}
    FP.db.secrets.done    = FP.db.secrets.done    or {}
    return FP.db.secrets
end

---------------------------------------------------------------------------
-- Catalog: WoW: Forever 1.60.1 Secrets (verified against QuestieDB Forever)
---------------------------------------------------------------------------
local function buildCatalog(faction)
    local isHorde = (faction ~= "Alliance")
    return {
        {
            key        = "excitable_slime",
            title      = "Excitable Slime",
            category   = "Pet",
            forever    = true,
            faction    = "Horde",
            minLevel   = 1,
            icon       = ICON_SLIME,
            rewardName = "Excitable Slime (Dancing Companion Pet)",
            rewardItem = 275682,
            doneQuest  = 97583,
            summary    = "A hidden dancing slime pet in the Undercity Apothecarium canals. Feed it Nutritious Slime Sludge after catching its attention with /dance — once learned, target your pet and /dance to make it groove with you!",
            steps = {
                {
                    title = "Buy Nutritious Slime Sludge",
                    item  = 278265,
                    where = { Z.UNDERCITY, 55.5, 64.1, "Boyle (Apothecarium)" },
                    todo  = "Visit Boyle in the Undercity Apothecarium and buy 1x Nutritious Slime Sludge (keep it in your bags).",
                },
                {
                    title  = "Dance for an Excitable Slime",
                    manual = true,
                    emote  = "DANCE",
                    emoteLabel = "/dance",
                    where  = { Z.UNDERCITY, 57.2, 64.7, "Excitable Slime (Apothecarium canal)" },
                    todo   = "Stand on the stone steps/edge by the green slime canal (don't swim in the sludge!), target a patrolling Excitable Slime, and spam /dance until it notices you.",
                    tip    = "It can take 5-15 dances to get its attention — click the /dance button here or macro /dance!",
                },
                {
                    title  = "Complete secret quest: WRIGGLE.",
                    quests = { 97583 },
                    where  = { Z.UNDERCITY, 57.2, 64.7, "Excitable Slime" },
                    todo   = "Talk to the befriended Excitable Slime, accept WRIGGLE., and feed it your Nutritious Slime Sludge to receive the Excitable Slime companion pet!",
                },
            },
        },
        {
            key        = "musical_gustjumper",
            title      = "Musical Gustjumper",
            category   = "Pet",
            forever    = true,
            faction    = "Both",
            minLevel   = 1,
            icon       = ICON_FROG,
            rewardName = "Musical Gustjumper (Singing Frog Pet)",
            rewardItem = 268109,
            summary    = "An Ocarina-of-Time-inspired secret frog choir on Zephras Isle. Serenade the frogs with /sing to spawn a clickable frog on a nearby log. Tradeable until learned!",
            steps = {
                {
                    title  = "Travel to Gustberry Lowlands waterfall",
                    manual = true,
                    where  = { Z.ZEPHRAS, 51.5, 72.2, "Frog Choir (Zephras Isle)" },
                    todo   = "Head to Zephras Isle (via Skywatcher Plateau in Mulgore or boat/portal) and find the choir of 5 frogs perched on a rock near the waterfall in Gustberry Lowlands.",
                },
                {
                    title  = "Sing to the Frog Choir",
                    manual = true,
                    emote  = "SING",
                    emoteLabel = "/sing",
                    where  = { Z.ZEPHRAS, 51.5, 72.2, "Musical Gustjumper" },
                    todo   = "Stand right by the frogs, target one of the Musical Gustjumpers, and use /sing.",
                    tip    = "They'll sing back, vanish, and spawn a single clickable frog on the nearby log.",
                },
                {
                    title  = "Click the spawned frog on the log",
                    item   = 268109,
                    manual = true,
                    where  = { Z.ZEPHRAS, 51.5, 72.2, "Frog on the log" },
                    todo   = "Right-click the frog on the log to pick up [Musical Gustjumper] and learn your companion pet!",
                },
            },
        },
        {
            key        = "tashkal",
            title      = "Ta'shkal (1.0 Speed Cat)",
            category   = "Hunter Pet",
            forever    = true,
            faction    = "Both",
            class      = "HUNTER",
            minLevel   = 58,
            icon       = ICON_CAT,
            rewardName = "Ta'shkal (Lv 57-58 Rare Cat · 1.00 Attack Speed)",
            summary    = "Hidden Mount Hyjal Hunter secret! Summons a unique green-furred, orange-striped cat with Broken Tooth's 1.00 attack speed. EZGG automatically alerts you on nearby Figurines, the Lonely Lantern, and when Ta'shkal spawns!",
            watchObjects = {
                { id = 660432, name = "Corrupted Cat Figurine", label = "Corrupted Cat Figurine", title = "Ta'shkal Hunter Secret" },
                { id = 660408, name = "Lonely Lantern",         label = "Lonely Lantern",         title = "Ta'shkal Hunter Secret" },
            },
            watchMobs = {
                { id = 268231, name = "Ta'shkal", label = "Ta'shkal (Tame Beast!)", title = "Ta'shkal Spawned!", badge = "TAME!", icon = ICON_CAT },
            },
            steps = {
                {
                    title = "Find a Corrupted Cat Figurine",
                    item  = 276909,
                    where = { Z.HYJAL, 47.5, 74.5, "Felblood Scar green slime pools" },
                    allPointsLabel = "Plot 8 Spots",
                    allPoints = {
                        { Z.HYJAL, 43.2, 75.0, "Figurine Spot 1 (NW pool)" },
                        { Z.HYJAL, 44.4, 75.8, "Figurine Spot 2 (N pool)" },
                        { Z.HYJAL, 47.5, 74.5, "Figurine Spot 3 (NE pool)" },
                        { Z.HYJAL, 47.5, 77.3, "Figurine Spot 4 (E pool)" },
                        { Z.HYJAL, 48.3, 78.1, "Figurine Spot 5 (SE pool)" },
                        { Z.HYJAL, 48.3, 82.7, "Figurine Spot 6 (S pool)" },
                        { Z.HYJAL, 44.0, 82.0, "Figurine Spot 7 (SW pool)" },
                        { Z.HYJAL, 44.0, 83.2, "Figurine Spot 8 (far SW pool)" },
                    },
                    todo  = "Search around the green fel pools in Felblood Scar (8 known spawn points) for a tiny clickable Corrupted Cat Figurine.",
                    tip   = "Click 'Plot 8 Spots' to drop all 8 spawn waypoints! EZGG also alerts & dings when you walk near or hover over the figurine.",
                },
                {
                    title  = "Prep & click the Lonely Lantern",
                    manual = true,
                    checkNoPet = true,
                    where  = { Z.HYJAL, 26.5, 64.9, "Lonely Lantern (above Mourning's Rest)" },
                    todo   = "Dismiss your current pet, make sure you have an open pet slot, drop a Freezing Trap right by the Lonely Lantern on the hillside above Mourning's Rest, then click the lantern to summon Ta'shkal.",
                    tip    = "Have Aspect of the Monkey + Tame Beast ready BEFORE clicking the lantern!",
                },
                {
                    title  = "Tame Ta'shkal!",
                    manual = true,
                    checkNoPet = true,
                    where  = { Z.HYJAL, 26.5, 65.1, "Ta'shkal (Escaped Experiment)" },
                    todo   = "Let Ta'shkal hit your Freezing Trap (or kite briefly if needed) and channel Tame Beast on Ta'shkal (Lv 57-58, 1.00 attack speed)!",
                },
            },
        },
        {
            key        = "cozy_sleeping_bag",
            title      = "Cozy Sleeping Bag",
            category   = "Toy",
            forever    = true,
            faction    = "Both",
            minLevel   = 14,
            icon       = ICON_BAG,
            rewardName = "Cozy Sleeping Bag (+3% XP Buff & Portable Rested Area)",
            rewardItem = 211527,
            doneQuest  = 79976,
            summary    = "A hidden cross-continent object trail with no yellow exclamation marks! Unroll the bag anywhere for a stacking +3% XP buff and instant rested logout. Also awards bonus Student Fodder.",
            steps = {
                {
                    title  = "...and that note you found",
                    quests = { isHorde and 79008 or 79007 },
                    where  = isHorde
                        and { Z.BARRENS, 46.4, 73.9, "Burned-Out Remains (S of Camp Taurajo)" }
                        or  { Z.WESTFALL, 37.4, 50.7, "Burned-Out Remains (Alexston Farmstead)" },
                    todo   = isHorde
                        and "Click the Burned-Out Remains at the ruined tower south of Camp Taurajo in The Barrens, then head to Alexston Farmstead in Westfall (37.4, 50.7)."
                        or  "Click the Burned-Out Remains at Alexston Farmstead in Westfall, then head to the ruined tower south of Camp Taurajo in The Barrens (46.4, 73.9).",
                },
                {
                    title  = "Stepping Stones",
                    quests = { 79192 },
                    where  = isHorde
                        and { Z.WESTFALL, 37.4, 50.8, "Nailed Plank (Alexston Farmstead)" }
                        or  { Z.BARRENS, 46.4, 73.8, "Nailed Plank (S of Camp Taurajo)" },
                    todo   = "Click the Nailed Plank to turn in and start Stepping Stones, then travel to the abandoned goblin camp in Stonetalon Mountains.",
                },
                {
                    title  = "Scramble",
                    quests = { 79980 },
                    where  = { Z.STONETALON, 40.8, 52.6, "Pocket Litter (Goblin Camp)" },
                    todo   = "Inspect the Pocket Litter on the ground inside the abandoned camp in Stonetalon Mountains.",
                },
                {
                    title  = "Wet Job",
                    quests = { 79974 },
                    where  = { Z.STONETALON, 39.6, 49.8, "Mound of Dirt (hidden ledge N of camp)" },
                    todo   = "Run just north of the camp, drop down onto the hidden dirt ledge, and click the Mound of Dirt.",
                },
                {
                    title  = "Eagle's Fist",
                    quests = { 79975 },
                    where  = { Z.LOCHMODAN, 49.4, 12.9, "Carved Figurine (Stonewrought Dam ledge)" },
                    todo   = "Head to Stonewrought Dam in Loch Modan and drop onto the lower outer ledge to click the Carved Figurine.",
                },
                {
                    title  = "This Must Be The Place (Jumping Puzzle!)",
                    quests = { 79976 },
                    where  = { Z.ARATHI, 22.5, 24.1, "Messenger Bag & Satchel (top of Thoradin's Wall)" },
                    todo   = "Approach Thoradin's Wall from Hillsbrad (87.3, 49.6), jump up the broken cart onto the wall, click the hanging Messenger Bag, then click the Hastily Rolled-Up Satchel right beside it for your Cozy Sleeping Bag!",
                },
            },
        },
        {
            -- Player reports from November 2026. The drop chance and respawn time aren't known,
            -- and guides put Abbendis at 78, 74 or 80, 74.
            key        = "scarlet_hearthstone",
            title      = "Scarlet Hearthstone",
            category   = "Toy",
            forever    = true,
            faction    = "Both",
            minLevel   = 58,
            icon       = ICON_HEARTH,
            rewardName = "Scarlet Hearthstone",
            toy        = 284164,
            summary    = "A Scarlet Crusade hearthstone that players found on High General Abbendis, a rare elite in Tyr's Hand. It isn't a sure drop, and nobody knows the chance yet.",
            watchMobs = {
                { id = 10828, name = "High General Abbendis", label = "High General Abbendis", title = "Scarlet Hearthstone", badge = "RARE!", icon = ICON_HEARTH },
            },
            steps = {
                {
                    title  = "Go to Tyr's Hand with a group",
                    manual = true,
                    where  = { Z.EPL, 78.0, 74.1, "Tyr's Hand" },
                    todo   = "Travel to Tyr's Hand in the southeast of Eastern Plaguelands. It's full of Scarlet elites, so bring a group.",
                },
                {
                    title  = "Defeat High General Abbendis",
                    manual = true,
                    item   = 284164,
                    where  = { Z.EPL, 78.0, 74.1, "High General Abbendis (search nearby)" },
                    todo   = "Find and defeat High General Abbendis, a rare elite around level 60. Loot the Scarlet Hearthstone if it drops.",
                    tip    = "Abbendis isn't always there. Pin this secret and EZGG marks Abbendis when you target or hover over the rare.",
                },
                {
                    title  = "Learn the toy and use it",
                    manual = true,
                    item   = 284163,
                    where  = { Z.EPL, 78.0, 74.1, "Tyr's Hand" },
                    todo   = "Right-click the toy to learn it. Using it puts a Scarlet Hearthstone in your bags, and that one takes you home.",
                    tip    = "Not in your Toy Box? One player had that too, and a macro still worked: /use item:284164",
                },
            },
        },
        {
            -- The die-with-the-sword step comes from player guides; Wowhead's quest text only hints at it.
            key        = "ghost_katana",
            title      = "Ghost Katana",
            category   = "Weapon",
            forever    = true,
            faction    = "Both",
            minLevel   = 42,
            icon       = ICON_KATANA,
            rewardName = "Spectral Magister's Commission",
            doneQuest  = 96060,
            keep       = { 258734, 271992 }, -- Unfinished Masterwork Sword, the second Phantasmal Blade
            summary    = "A ghostly one-hand sword that players call the katana. To earn it, you have to die while carrying a blacksmith's unfinished blade. Guides say the first quest opens at level 35 and the rest at 42.",
            steps = {
                {
                    title  = "Pick up: Phantasmal Problems",
                    quests = { 93450, 93451 },
                    where  = { Z.SHENDRALAS, 42.0, 79.0, "Vindael (blacksmith)" },
                    todo   = "Find Vindael, a blacksmith in Shen'dralas, and accept Phantasmal Problems. Then take the Unfinished Masterwork Sword from the anvil.",
                },
                {
                    title  = "Die with the sword in your bags",
                    manual = true,
                    sticky = true,
                    item   = 258735,
                    where  = { Z.SHENDRALAS, 42.0, 79.0, "Near Vindael" },
                    todo   = "With the Unfinished Masterwork Sword in your bags, die and release your spirit. The sword turns into the Phantasmal Blade.",
                    tip    = "Check that the sword is in your bags before you die.",
                },
                {
                    title  = "Bring the Phantasmal Blade to Vindael",
                    quests = { 93450, 93451 },
                    where  = { Z.SHENDRALAS, 42.0, 79.0, "Vindael (blacksmith)" },
                    todo   = "Come back to life and turn in Phantasmal Problems.",
                },
                {
                    title  = "Spectral Iron Ore",
                    quests = { 93546 },
                    where  = { Z.SHENDRALAS, 42.0, 79.0, "Vindael (blacksmith)" },
                    todo   = "Do Vindael's second quest, Spectral Iron Ore. Your quest log says what to gather.",
                },
                {
                    title  = "Tempered Expectations",
                    quests = { 96060 },
                    where  = { Z.SHENDRALAS, 42.0, 79.0, "Vindael (blacksmith)" },
                    todo   = "Use the new Phantasmal Blade to finish off 8 badly wounded animals in Shen'dralas, then return to Vindael. Pick Spectral Magister's Commission for the katana.",
                    tip    = "You only get one reward. The other two are a dagger and a two-hand sword.",
                },
            },
        },
        {
            key        = "night_watch_torch",
            title      = "Night Watchman's Torch",
            category   = "Item",
            forever    = true,
            faction    = "Both",
            minLevel   = 1,
            icon       = ICON_TORCH,
            rewardName = "Night Watchman's Torch",
            rewardItem = 280612,
            summary    = "A torch you can carry through the dark for 5 minutes at a time. You also need it for the Dawn Waker secret.",
            steps = {
                {
                    title  = "Go to Duskwood at night",
                    manual = true,
                    where  = { Z.DUSKWOOD, 17.2, 54.4, "West of Raven Hill" },
                    todo   = "Players report that the body only appears at night, with the best odds from 20:00 game time. Any level can do this, but Duskwood is dangerous for low levels.",
                },
                {
                    title  = "Find the slain Night Watch Guard",
                    manual = true,
                    where  = { Z.DUSKWOOD, 17.2, 54.4, "Slain Night Watch Guard" },
                    allPointsLabel = "Plot 6 Spots",
                    allPoints = {
                        { Z.DUSKWOOD, 17.2, 54.4, "Spot 1 (west of Raven Hill, most common)" },
                        { Z.DUSKWOOD, 23.6, 33.2, "Spot 2 (north of the graveyard)" },
                        { Z.DUSKWOOD, 47.6, 59.6, "Spot 3 (south of Twilight Grove)" },
                        { Z.DUSKWOOD, 45.6, 79.0, "Spot 4 (road to Stranglethorn)" },
                        { Z.DUSKWOOD, 68.8, 69.6, "Spot 5 (west of Tranquil Gardens)" },
                        { Z.DUSKWOOD, 66.0, 33.8, "Spot 6 (northwest of Darkshire)" },
                    },
                    todo   = "Look for a guard's body with a yellow exclamation mark above it. It can be in any of 6 places.",
                },
                {
                    title  = "Complete An Unfortunate End",
                    quests = { 98372, 99267 },
                    item   = 280612,
                    where  = { Z.DUSKWOOD, 17.2, 54.4, "Slain Night Watch Guard" },
                    todo   = "Accept An Unfortunate End from the body and turn it in right there to get the torch.",
                },
            },
        },
        {
            key        = "alcaz_insignia",
            title      = "Alcaz Operative Insignia",
            category   = "Toy",
            forever    = true,
            faction    = "Both",
            minLevel   = 48,
            icon       = ICON_BANDANA,
            rewardName = "Alcaz Operative Insignia",
            toy        = 279471,
            keepNames  = { "Document Box", "Mason's Note" },
            summary    = "A toy that disguises you as a Defias operative for 10 minutes. It takes 6 Fractured Insignia, and each character earns only one, so plan to buy or trade for the rest.",
            steps = {
                {
                    title  = "Find Mason Connery in Alcaz Prison",
                    quests = { 96335 },
                    where  = { Z.DUSTWALLOW, 75.3, 14.1, "Alcaz Prison entrance" },
                    todo   = "Skip the first boss, The Questioner. Find Mason Connery chained up near the end of the dungeon and accept The Man in the Iron Chains.",
                    tip    = "Leave The Questioner alive until everyone in the group has the quest.",
                },
                {
                    title  = "Free Mason Connery",
                    quests = { 96335 },
                    where  = { Z.ALCAZ, nil, nil, "The Questioner, then Mason Connery" },
                    todo   = "Go back and defeat The Questioner, loot the shackle key and bring it to Mason. Then accept More Valuable Than Gold.",
                },
                {
                    title  = "Search the Moonbrook inn",
                    quests = { 96337 },
                    where  = { Z.WESTFALL, 43.4, 67.8, "Upper floor of the Moonbrook inn" },
                    todo   = "Look for the loose floorboard and Connery's Trunk in the Moonbrook inn to get the Document Box.",
                    tip    = "Don't sell the Document Box to a vendor. You need it for the next step.",
                },
                {
                    title  = "Turn in the box: State Secrets",
                    quests = { 96376, 96377, 96379 },
                    where  = isHorde
                        and { Z.ORGRIMMAR, 32.3, 35.8, "Nazgrel (Valley of Wisdom)" }
                        or  { Z.STORMWIND, 75.8, 60.2, "Renzik \"The Shiv\" (SI:7, Old Town)" },
                    todo   = isHorde
                        and "Bring the Document Box to Nazgrel in Orgrimmar for one Fractured Insignia. Rix Xizzix in Booty Bay (28.5, 75.8) takes it too."
                        or  "Bring the Document Box to Renzik \"The Shiv\" in Stormwind for one Fractured Insignia. Rix Xizzix in Booty Bay (28.5, 75.8) takes it too.",
                },
                {
                    title     = "Collect 6 Fractured Insignia",
                    manual    = true,
                    item      = 279450,
                    itemCount = 6,
                    where     = { Z.STV, 28.5, 75.8, "Booty Bay" },
                    todo      = "Buy or trade for the ones you're missing. Guides say they can be sold on the auction house.",
                },
                {
                    title  = "Combine them and learn the toy",
                    manual = true,
                    item   = 279471,
                    todo   = "Out of combat, use the Fractured Insignia to combine all 6. Then right-click the Alcaz Operative Insignia to learn it.",
                },
            },
        },
        {
            key        = "travelers_symbols",
            title      = "Traveler's Symbols",
            category   = "Toy",
            forever    = true,
            faction    = "Both",
            minLevel   = 48,
            icon       = ICON_SIGN,
            rewardName = "Traveler's Symbols",
            toy        = 221315,
            summary    = "A toy that puts up a signpost with a message other players can read. It comes from a dwarf on a hidden ledge in Blackrock Depths.",
            steps = {
                {
                    title  = "Go to the bridge east of the Ring of Law",
                    manual = true,
                    where  = { Z.BRD, nil, nil, "Bridge east of the Ring of Law" },
                    todo   = "In Blackrock Depths, go to the bridge over the lava just east of the Ring of Law and clear the enemies on it.",
                    tip    = "Be quick. One guide says the dwarf leaves about 5 minutes after the first player enters. If the ledge is empty, reset the dungeon and try again.",
                },
                {
                    title  = "Drop to the hidden ledge",
                    manual = true,
                    where  = { Z.BRD, nil, nil, "Hidden ledge below the bridge" },
                    todo   = "On the left side of the bridge, get on the railing by the small brazier and hop to the platform against the rock wall. Follow the wall to its end, then keep your left shoulder against it and run until you drop to the ledge.",
                    tip    = "Hug the wall. If you miss, you fall into the lava.",
                },
                {
                    title  = "Complete Ever After",
                    quests = { 82062 },
                    where  = { Z.BRD, nil, nil, "Rugged Traveler" },
                    todo   = "Talk to the Rugged Traveler and complete Ever After.",
                    tip    = "Finish this before you touch the door on the ledge. It sends you above Lord Incendius, and there's no way back.",
                },
                {
                    title  = "Learn the toy",
                    manual = true,
                    item   = 221315,
                    todo   = "Right-click Traveler's Symbols in your bags to learn it.",
                },
            },
        },
        {
            key        = "red_bag",
            title      = "Red Bag & Ingenious Toy",
            category   = "Bag",
            forever    = true,
            faction    = "Both",
            minLevel   = 55,
            icon       = ICON_REDBAG,
            rewardName = "Red Bag (16 slots)",
            doneQuest  = 84213,
            keep       = { 226856 }, -- Guided Buoyancy Accelerant (swim potion, needed twice)
            summary    = "A questline that starts at a buried robot on a Tanaris beach. You get a free 16-slot bag partway through. The last fight gives the Sun Shades and the Ingenious Toy, which has no known use yet.",
            steps = {
                {
                    title  = "Beach Bot",
                    quests = { 84135 },
                    where  = { Z.TANARIS, 59.2, 91.5, "Half-Buried Mech (south coast)" },
                    todo   = "Click the Half-Buried Mech twice: once to accept Beach Bot and once to complete it. You get a swim speed potion.",
                },
                {
                    title  = "Mechanical Romance",
                    quests = { 84137 },
                    where  = { Z.TANARIS, 59.2, 91.5, "Swim south from the Half-Buried Mech" },
                    todo   = "Accept Mechanical Romance from the mech, drink the potion and swim south toward the lighthouse. Turn it in to Sebastian Jurgens there, then accept Frosty Favors.",
                    tip    = "The potion has 3 charges. Save some, because you come back here later.",
                },
                {
                    title  = "Frosty Favors",
                    manual = true,
                    where  = { Z.WINTERSPRING, 61.2, 37.0, "Nami (Everlook)" },
                    todo   = "Turn in Frosty Favors to Nami in Everlook and accept Red Bag Blues.",
                },
                {
                    title  = "Red Bag Blues",
                    manual = true,
                    sticky = true,
                    item   = 226697,
                    where  = { Z.BURNING, 53.0, 24.8, "Red Bag (mountain camp)" },
                    todo   = "In the Burning Steppes, climb the mountain at 59.0, 29.0 and head north to the camp. Turn in at the red bag there to get it, then accept Poacher's Den.",
                    tip    = "Rogues and Druids: wearing this bag lowers your stealth by 2 levels.",
                },
                {
                    title  = "Poacher's Den",
                    manual = true,
                    where  = { Z.BURNING, 53.0, 24.8, "Blackrock Bootleggers and Sulfuron Smugglers" },
                    todo   = "Get both machine parts from the enemies at the camp or off the ground. Return to Nami in Everlook (61.2, 37.0), then accept Bookin' it Back. Guides say this part needs level 58.",
                },
                {
                    title  = "Bookin' it Back",
                    manual = true,
                    where  = { Z.TANARIS, 59.2, 91.5, "Swim south to Sebastian Jurgens" },
                    todo   = "Swim back to Sebastian Jurgens south of Tanaris and turn in the book.",
                },
                {
                    title  = "Rift Away",
                    quests = { 84213 },
                    where  = { Z.TANARIS, 59.2, 91.5, "Swim south to Sebastian Jurgens" },
                    todo   = "Bring a healer and a damage dealer or two. Sebastian sends you to Westfall or Tirisfal Glades, where you summon Harvest Golem V000-A. Interrupt its casts, kite it while its armor is up, then finish it.",
                    tip    = "Loot the golem and the Mech Arm on the ground before you leave.",
                },
            },
        },
        {
            -- Players finished this chain on 10 December 2026. Guides agree on the order; Blizzard hasn't
            -- confirmed anything, and 40 players is a recommendation, not a known minimum.
            key        = "dawn_waker",
            title      = "Dawn Waker",
            category   = "Weapon",
            forever    = true,
            faction    = "Both",
            minLevel   = 55,
            icon       = ICON_DAWN,
            rewardName = "Eluvi'tor + Shen'dorei Wisp",
            rewardItem = 284042,
            keepNames  = {
                "Ancient Hilt", "Ancient Skyborne Blade", "Strange Water Globe", "Clouded Water Globe",
                "Narassin's Tome", "Star of Elune", "Abyssal Mote", "Tear of Anguish", "Tears of Anguish",
                "Scrawled Note",
            },
            summary    = "A long chain across the world that players first finished in December 2026. It ends with a raid group forging the epic sword Eluvi'tor in a dragon's breath, and a wisp pet drops too. You can start the early steps well before 55.",
            steps = {
                {
                    title  = "Get the Night Watchman's Torch",
                    quests = { 98372, 99267 },
                    item   = 280612,
                    where  = { Z.DUSKWOOD, 17.2, 54.4, "Slain Night Watch Guard" },
                    todo   = "Get the torch in Duskwood at night. The Night Watchman's Torch secret in this list has all 6 spots.",
                },
                {
                    title  = "Get the Ancient Heirloom ring",
                    manual = true,
                    sticky = true,
                    item   = 264908,
                    where  = { Z.ZEPHRAS, 41.7, 23.4, "Upper floor (Thendal Village)" },
                    todo   = "Take the ring from the upper floor of the building in Thendal Village. Skyborne get it from the quest Coming of Age instead.",
                    tip    = "Keep this ring for the whole chain. Some objects only appear while you wear it.",
                },
                {
                    title  = "Reveal the Ancient Hilt",
                    quests = { 93161 },
                    pickup = true,
                    where  = { Z.ZEPHRAS, 58.1, 24.0, "Ruins of Ban'aethal" },
                    todo   = "Use the torch at the Ruins of Ban'aethal and accept The Ancient Hilt.",
                    tip    = "The dragon Altairus sleeps nearby. Don't fight Altairus yet.",
                },
                {
                    title  = "Earn Eluvi'ana",
                    manual = true,
                    sticky = true,
                    item   = 276188,
                    where  = { Z.ZEPHRAS, 65.9, 74.4, "Ealaane Nimbuswalker" },
                    allPointsLabel = "Plot 5 Spots",
                    allPoints = {
                        { Z.ZEPHRAS, 48.9, 72.7, "Ancient Skyborne Blade spot 1" },
                        { Z.ZEPHRAS, 50.4, 44.3, "Ancient Skyborne Blade spot 2" },
                        { Z.ZEPHRAS, 66.3, 43.2, "Ancient Skyborne Blade spot 3" },
                        { Z.ZEPHRAS, 59.9, 82.2, "Ancient Skyborne Blade spot 4" },
                        { Z.ZEPHRAS, 47.6, 71.9, "Ancient Skyborne Blade spot 5" },
                    },
                    todo   = "Bring the hilt to Ealaane Nimbuswalker, find the Ancient Skyborne Blade in one of 5 spots, and return it for Eluvi'ana.",
                    tip    = "Keep both Eluvi'ana and the hilt. You need them later.",
                },
                {
                    title  = "Get the Befouled Water Globe",
                    manual = true,
                    sticky = true,
                    item   = 282337,
                    where  = isHorde
                        and { Z.ASHENVALE, 11.6, 34.2, "Je'neu Sancrea (Zoram'gar Outpost)" }
                        or  { Z.DARKSHORE, 58.9, 22.6, "Ruins of Mathystra" },
                    todo   = isHorde
                        and "Defeat Baron Aquanis in Blackfathom Deeps and bring the water globe to Je'neu Sancrea. Then talk to Je'neu again to get the globe back."
                        or  "Collect 20 amulet fragments from the naga at the Ruins of Mathystra, combine them and use the amulet at the water stone. Defeat Baron Marinous and bring the globe to Onu (43.6, 76.4). Then talk to Onu again to get it back.",
                    tip    = isHorde and "One guide says a group member needs the quest Amongst the Ruins to summon Baron Aquanis." or nil,
                },
                {
                    title  = "Get Narassin's Tome",
                    manual = true,
                    where  = { Z.ASHENVALE, 15.7, 19.3, "Highborne Spirit (Zoram Strand)" },
                    todo   = "Wear the ring and talk to the Highborne Spirit. Defeat Athrikus Narassin at the top of the Tower of Althalaxx in Darkshore (56.4, 26.5), loot the key and open the lockbox behind. Then return to the spirit.",
                },
                {
                    title  = "Talk to Mordent Evenshade",
                    manual = true,
                    where  = { Z.SHENDRALAS, 35.0, 46.5, "Mordent Evenshade" },
                    todo   = "Bring the hilt, Eluvi'ana, the tome and the Befouled Water Globe to Mordent. Mordent asks for 3 things, which are the next 3 steps. Do those in any order.",
                },
                {
                    title    = "Star of Elune",
                    manual   = true,
                    anyOrder = true,
                    where    = { Z.FERALAS, 58.5, 71.6, "Vault (Ruins of Isildien)" },
                    allPointsLabel = "4 Switches",
                    allPoints = {
                        { Z.FERALAS, 58.5, 71.0, "Switch 1 (upstairs)" },
                        { Z.FERALAS, 57.3, 71.8, "Switch 2" },
                        { Z.FERALAS, 59.7, 72.0, "Switch 3" },
                        { Z.FERALAS, 61.0, 73.7, "Switch 4" },
                    },
                    todo     = "Bring at least 4 players, all wearing the Ancient Heirloom ring. Flip the 4 switches at the same moment, then loot the Star of Elune from the vault.",
                },
                {
                    title    = "Abyssal Mote",
                    manual   = true,
                    anyOrder = true,
                    where    = { Z.AZSHARA, 66.0, 54.1, "Underwater chest (Bay of Storms)" },
                    todo     = isHorde
                        and "First finish the quests from Fall From Grace (Fallen Hero of the Horde, Swamp of Sorrows 34.3, 66.1) through The Name of the Beast (Lord Arkkoroc, Azshara 77.0, 43.0). Then open the underwater chest."
                        or  "First finish the quests from Petty Squabbles (Ambassador Ardalan, Blasted Lands 67.0, 19.0) through The Name of the Beast (Lord Arkkoroc, Azshara 77.0, 43.0). Then open the underwater chest.",
                    tip      = "Bring water breathing. The chest takes a while to open.",
                },
                {
                    title    = "20 Tears of Anguish",
                    manual   = true,
                    anyOrder = true,
                    where    = { Z.WINTERSPRING, 53.6, 43.2, "Lake Kel'Theril" },
                    todo     = "Collect 20 Tears of Anguish from the Anguished and Suffering Highborne at Lake Kel'Theril. They only drop after you've talked to Mordent.",
                },
                {
                    title  = "Cleanse the water globe",
                    manual = true,
                    sticky = true,
                    item   = 282699,
                    where  = { Z.HYJAL, 72.7, 37.2, "Shrine of Coalescence" },
                    todo   = "Use the Befouled Water Globe from your bags at the Shrine of Coalescence, then return to Mordent.",
                },
                {
                    title  = "Get the Arcanum of Binding",
                    manual = true,
                    sticky = true,
                    item   = 282707,
                    where  = { Z.DIREMAUL, nil, nil, "Lorekeeper Lydros (library)" },
                    todo   = "Bring Lorekeeper Lydros a Libram of Binding, 1 Pristine Black Diamond, 2 Large Brilliant Shards and 1 Arcane Crystal. The library is in Dire Maul.",
                    tip    = isHorde
                        and "You need the Crescent Key from Pusillin in Dire Maul East, and the quest Elven Legends from Sage Korolusk at Camp Mojache."
                        or  "You need the Crescent Key from Pusillin in Dire Maul East, and the quest Elven Legends from Scholar Runethorn at Feathermoon Stronghold.",
                },
                {
                    title  = "Bind the hilt",
                    manual = true,
                    where  = { Z.DIREMAUL, nil, nil, "Prince Tortheldrin (Dire Maul West)" },
                    todo   = "Use the Arcanum of Binding on the Ancient Hilt, then talk to Prince Tortheldrin for the Scrawled Note.",
                    tip    = "Guides disagree on whether you need your class's Royal Seal of Eldre'Thalas for this talk. Bring it if you have it.",
                },
                {
                    title  = "Forge Eluvi'tor at Altairus",
                    manual = true,
                    item   = 284042,
                    where  = { Z.ZEPHRAS, 58.1, 24.0, "Altairus (Ruins of Ban'aethal)" },
                    todo   = "Bring a raid; guides recommend 40 players. Put the bound hilt on the ground in front of Altairus before the pull. After the dragon breathes on it, one player with Eluvi'ana and one with a finished Quel'Serrar use the hilt together for about 10 seconds.",
                    tip    = "Everyone who wants the sword needs their own bound hilt. Guides say a Warrior or Paladin has to bring Quel'Serrar.",
                },
            },
        },
        {
            key        = "weevil_neevil",
            title      = "Weevil K. Neevil",
            category   = "Pet",
            forever    = true,
            faction    = "Both",
            minLevel   = 25,
            icon       = ICON_BUG,
            rewardName = "Weevil K. Neevil (Companion Pet)",
            rewardItem = 280456,
            doneQuest  = 93176,
            summary    = "Help entomologist Amaryllis Webb in Swamp of Sorrows catch 3 rare critters across Azeroth using her Entomology Starter Kit.",
            steps = {
                {
                    title  = "Pick up: My Little Friends",
                    quests = { 93176 },
                    item   = 213565,
                    where  = { Z.SWAMP, 25.2, 54.0, "Amaryllis Webb (Swamp of Sorrows)" },
                    todo   = "Talk to Amaryllis Webb in western Swamp of Sorrows to accept My Little Friends and receive the Entomology Starter Kit.",
                },
                {
                    title = "Catch an Arbor Tarantula",
                    item  = 213566,
                    where = { Z.STV, 44.3, 22.2, "Arbor Tarantula (N. Stranglethorn Vale)" },
                    todo  = "Head to northern Stranglethorn Vale (~44.3, 22.2) and use your kit on an Arbor Tarantula to collect the Arbor Tarantula Specimen.",
                },
                {
                    title = "Catch a Hay Weevil",
                    item  = 213568,
                    where = { Z.ARATHI, 59.6, 57.2, "Hay Weevil (Arathi Highlands)" },
                    todo  = "Search farms in Arathi Highlands (~59.6, 57.2 or ~30.9, 26.2) and catch a Hay Weevil Specimen.",
                },
                {
                    title = "Catch a Flesh Picker",
                    item  = 213567,
                    where = { Z.DESOLACE, 52.7, 56.6, "Flesh Picker (Desolace)" },
                    todo  = "Head to central Desolace (~52.7, 56.6) and catch a Flesh Picker Specimen.",
                },
                {
                    title  = "Return all 3 specimens to Amaryllis Webb",
                    quests = { 93176 },
                    where  = { Z.SWAMP, 25.2, 54.0, "Amaryllis Webb (Swamp of Sorrows)" },
                    todo   = "Turn in My Little Friends to claim your [Weevil K. Neevil] companion pet!",
                },
            },
        },
        {
            key        = "worg_pup",
            title      = "Worg Pup (LBRS)",
            category   = "Pet",
            forever    = false,
            faction    = "Both",
            minLevel   = 55,
            icon       = ICON_WORG,
            rewardName = "Worg Carrier (Companion Pet)",
            rewardItem = 12264,
            doneQuest  = 4729,
            summary    = "Capture a ferocious Bloodaxe Worg Pup inside Lower Blackrock Spire for Kibler at Flame Crest. Great to grab during your Onyxia LBRS run!",
            steps = {
                {
                    title  = "Pick up: Kibler's Exotic Pets",
                    quests = { 4729 },
                    item   = 12262,
                    where  = { Z.BURNING, 65.9, 21.9, "Kibler (Flame Crest)" },
                    todo   = "Talk to Kibler in the cave at Flame Crest, Burning Steppes to get the Empty Worg Pup Cage.",
                },
                {
                    title = "Cage a Bloodaxe Worg Pup in LBRS",
                    item  = 12263,
                    where = { Z.BRS, nil, nil, "Bloodaxe Worg Pup (near Halycon / Zigris)" },
                    todo  = "Inside Lower Blackrock Spire, target a Bloodaxe Worg Pup (near Halycon's den) and use the Empty Worg Pup Cage before it dies!",
                },
                {
                    title  = "Return to Kibler for Worg Carrier",
                    quests = { 4729 },
                    where  = { Z.BURNING, 65.9, 21.9, "Kibler (Flame Crest)" },
                    todo   = "Turn in the Caged Worg Pup to Kibler to earn your [Worg Carrier] companion pet.",
                },
            },
        },
        {
            key        = "smolderweb",
            title      = "Smolderweb Hatchling (LBRS)",
            category   = "Pet",
            forever    = false,
            faction    = "Both",
            minLevel   = 55,
            icon       = ICON_SPIDER,
            rewardName = "Smolderweb Carrier (Companion Pet)",
            rewardItem = 12529,
            doneQuest  = 4862,
            summary    = "Gather 15 Spire Spider Eggs from Mother Smolderweb's cavern in Lower Blackrock Spire for Kibler — easy to knock out alongside Onyxia attunement!",
            steps = {
                {
                    title  = "Pick up: En-Ay-Es-Tee-Why",
                    quests = { 4862 },
                    where  = { Z.BURNING, 65.9, 21.9, "Kibler (Flame Crest)" },
                    todo   = "Grab En-Ay-Es-Tee-Why from Kibler at Flame Crest, Burning Steppes.",
                },
                {
                    title     = "Collect 15 Spire Spider Eggs in LBRS",
                    item      = 12530,
                    itemCount = 15,
                    where     = { Z.BRS, nil, nil, "Mother Smolderweb's Cavern (LBRS)" },
                    todo      = "Click Spire Spider Eggs on the cavern floor around the spiders in Lower Blackrock Spire until you have 15.",
                },
                {
                    title  = "Return to Kibler for Smolderweb Carrier",
                    quests = { 4862 },
                    where  = { Z.BURNING, 65.9, 21.9, "Kibler (Flame Crest)" },
                    todo   = "Turn in the eggs to Kibler to earn your [Smolderweb Carrier] spider pet!",
                },
            },
        },
        {
            key        = "mech_chicken",
            title      = "Mechanical Chicken (OOX Trilogy)",
            category   = "Pet",
            forever    = false,
            faction    = "Both",
            minLevel   = 40,
            icon       = ICON_CHICKEN,
            rewardName = "Mechanical Chicken (Companion Pet)",
            rewardItem = 10398,
            doneQuest  = 3721,
            summary    = "Rescue all three malfunctioning homing robot chickens across Tanaris, Feralas, and The Hinterlands to unlock your own Mechanical Chicken in Booty Bay!",
            steps = {
                {
                    title  = "Rescue OOX-17/TN (Tanaris)",
                    quests = { 648 },
                    where  = { Z.TANARIS, 60.2, 64.7, "Homing Robot OOX-17/TN" },
                    todo   = "Loot the Tanaris Distress Beacon (drops from mobs in Tanaris), find OOX-17/TN at 60.2, 64.7, and escort it safely to Steamwheedle Port.",
                },
                {
                    title  = "Rescue OOX-22/FE (Feralas)",
                    quests = { 2767 },
                    where  = { Z.FERALAS, 53.4, 55.7, "Homing Robot OOX-22/FE" },
                    todo   = "Loot the Feralas Distress Beacon, find OOX-22/FE near the yeti cave (53.4, 55.7), and escort it to the coast.",
                },
                {
                    title  = "Rescue OOX-09/HL (The Hinterlands)",
                    quests = { 836 },
                    where  = { Z.HINTERLANDS, 49.4, 37.6, "Homing Robot OOX-09/HL" },
                    todo   = "Loot the Hinterlands Distress Beacon, find OOX-09/HL at 49.4, 37.6, and escort it to the eastern shore.",
                },
                {
                    title  = "Claim: An OOX of Your Own",
                    quests = { 3721 },
                    where  = { Z.STV, 28.4, 76.3, "Oglethorpe Obnoticus (Booty Bay)" },
                    todo   = "Visit Oglethorpe Obnoticus in Booty Bay after rescuing all 3 robots to receive your [Mechanical Chicken]!",
                },
            },
        },
    }
end

local catalogCache, catalogFaction
function S.Catalog()
    local fac = playerFaction()
    if not catalogCache or catalogFaction ~= fac then
        catalogCache = buildCatalog(fac)
        catalogFaction = fac
    end
    return catalogCache
end

function S.ByKey(key)
    for _, sec in ipairs(S.Catalog()) do
        if sec.key == key then return sec end
    end
    return nil
end

---------------------------------------------------------------------------
-- Live Progress Calculation (Quest flags + Bag counts + Manual checks)
---------------------------------------------------------------------------
function S.IsTracked(key)
    return secDB().tracked[key] == true
end

function S.SetTracked(key, on)
    local db = secDB()
    db.tracked[key] = on and true or nil
    if FP.Goals and FP.Goals.Update then FP.Goals.Update() end
    S.Update()
end

function S.ToggleStepManual(key, idx)
    local db = secDB()
    db.steps[key] = db.steps[key] or {}
    db.steps[key][idx] = not db.steps[key][idx]
    if FP.Keep and FP.Keep.Changed then FP.Keep.Changed() end
    if FP.Goals and FP.Goals.Update then FP.Goals.Update() end
    S.Update()
end

function S.SetSecretDone(key, on)
    local db = secDB()
    db.done[key] = on and true or nil
    if not on then db.steps[key] = nil end
    if FP.Keep and FP.Keep.Changed then FP.Keep.Changed() end
    if FP.Goals and FP.Goals.Update then FP.Goals.Update() end
    S.Update()
end

-- A "pick up" step: its quest is turned in by a later step of the same secret (or the
-- step says pickup = true). Having that quest in the log means the pickup is done.
local function isPickupStep(sec, i)
    local st = sec.steps[i]
    if st.pickup then return true end
    if not st.quests then return false end
    for j = i + 1, #sec.steps do
        for _, later in ipairs(sec.steps[j].quests or {}) do
            for _, qid in ipairs(st.quests) do
                if qid == later then return true end
            end
        end
    end
    return false
end

function S.State(sec)
    local db = secDB()
    local manualSteps = db.steps[sec.key] or {}
    local overallDone = (db.done[sec.key] == true)
        or (sec.doneQuest and isQuestDone(sec.doneQuest))
        or hasToy(sec.toy)
    if not overallDone and sec.rewardItem and itemCount(sec.rewardItem) > 0 then
        overallDone = true
        -- Without a completion quest, the reward item is the only sign it's done, and learning
        -- a pet consumes it (Musical Gustjumper): remember it. "Mark not done" clears this.
        if not sec.doneQuest then db.done[sec.key] = true end
    end
    overallDone = overallDone and true or false

    local stepStates = {}
    local n = #sec.steps
    for i = 1, n do
        local st = sec.steps[i]
        local done, inBag = false, false
        local activeQuest
        local bagHave = st.item and itemCount(st.item) or 0
        local bagNeed = st.itemCount or 1

        if overallDone then
            done = true
        else
            if st.quests then
                local pickup = isPickupStep(sec, i)
                for _, qid in ipairs(st.quests) do
                    if isQuestDone(qid) then done = true; break end
                    if isQuestInLog(qid) then
                        if pickup then done = true; break end
                        activeQuest = activeQuest or qid
                    end
                end
            end
            if not done and st.item and bagHave >= bagNeed then
                -- If step also has a quest (e.g., "Pick up quest + receive kit"), having the item
                -- or quest in log counts as done for a pickup step; for pure item steps it's done.
                done = true
                inBag = true
                -- sticky: a later step uses this item up, so remember that you had it.
                if st.sticky and not manualSteps[i] then
                    manualSteps[i] = true
                    db.steps[sec.key] = manualSteps
                end
            elseif not done and st.item and bagHave > 0 then
                inBag = true
            end
            if not done and manualSteps[i] then
                done = true
            end
        end

        stepStates[i] = {
            done    = done,
            active  = activeQuest ~= nil,
            activeQuest = activeQuest,
            inBag   = inBag,
            bagHave = bagHave,
            bagNeed = bagNeed,
        }
    end

    -- If a later step is already done (e.g. quest turned in), earlier prereq steps are implicitly done too.
    -- anyOrder steps don't imply each other: only a done step after the whole group does.
    local seenLaterDone, seenPastGroup = false, false
    for i = n, 1, -1 do
        local anyOrder = sec.steps[i].anyOrder
        if stepStates[i].done then
            seenLaterDone = true
            if not anyOrder then seenPastGroup = true end
        elseif (anyOrder and seenPastGroup or not anyOrder and seenLaterDone) and (sec.steps[i].manual or isPickupStep(sec, i)) then
            stepStates[i].done = true
        end
    end

    local doneCount = 0
    local nextIdx = nil
    for i = 1, n do
        if stepStates[i].done then
            doneCount = doneCount + 1
        elseif not nextIdx then
            nextIdx = i
        end
    end

    if doneCount == n then overallDone = true end

    return {
        done       = overallDone,
        doneCount  = doneCount,
        total      = n,
        nextIdx    = nextIdx,
        steps      = stepStates,
    }
end

-- Items not to throw away while a secret is unfinished, for Keep.lua.
-- Returns { [itemID] = { { why, need }, ... } } and { [lowercase item name] = why } (for items
-- whose ID isn't known: sec.keepNames).
function S.KeepItems()
    local ids, names = {}, {}
    local fac, cls = playerFaction(), playerClass()
    for _, sec in ipairs(S.Catalog()) do
        local mine = (not sec.class or sec.class == cls)
            and (not sec.faction or sec.faction == "Both" or sec.faction == fac)
        if mine and not S.State(sec).done then
            local why = "Secret: " .. sec.title .. " (/ezgg secrets)"
            local seen = {}
            local function keep(id, need)
                if id and not seen[id] then
                    seen[id] = true
                    ids[id] = ids[id] or {}
                    table.insert(ids[id], { why = why, need = need })
                end
            end
            for _, step in ipairs(sec.steps) do keep(step.item, step.itemCount or 1) end
            for _, id in ipairs(sec.keep or {}) do keep(id, 1) end
            for _, n in ipairs(sec.keepNames or {}) do names[n:lower()] = names[n:lower()] or why end
        end
    end
    return ids, names
end

local pointCycleIdx = {}
local function plotAllStepPoints(sec, step)
    if not (step and step.allPoints and #step.allPoints > 0) then return false end
    local pts = step.allPoints
    if FP.Waypoint and FP.Waypoint.Add then
        if not (FP.Waypoint.ShouldUseTomTom and FP.Waypoint.ShouldUseTomTom()) then
            FP.Waypoint.ClearAll(true)
        end
        local added = 0
        for _, pt in ipairs(pts) do
            local z, x, y, label = pt[1], pt[2], pt[3], pt[4]
            local uiMap = (FP.Merchant and FP.Merchant.MapForArea and FP.Merchant.MapForArea(z[1]))
                or (FP.ZONES and FP.ZONES[z[1]] and FP.ZONES[z[1]][1])
            if uiMap and x and y then
                if FP.Waypoint.Add(uiMap, x, y, {
                    title = (sec.title or "Secret") .. ": " .. (label or ""),
                    multi = true, quiet = true,
                }) then
                    added = added + 1
                end
            end
        end
        if FP.Waypoint.SelectClosest then FP.Waypoint.SelectClosest(); FP.Waypoint.RefreshHUD() end
        FP:Print(string.format("|cff33f29ePlotted %d waypoints|r for %s (EZGG arrow pointed to nearest spot — auto-advances on arrival!).", added, sec.title))
        return true
    end
    if TomTom and TomTom.AddWaypoint then
        local added = 0
        for _, pt in ipairs(pts) do
            local z, x, y, label = pt[1], pt[2], pt[3], pt[4]
            local uiMap = (FP.Merchant and FP.Merchant.MapForArea and FP.Merchant.MapForArea(z[1]))
                or (FP.ZONES and FP.ZONES[z[1]] and FP.ZONES[z[1]][1])
            if uiMap and x and y then
                local ok = pcall(TomTom.AddWaypoint, TomTom, uiMap, x / 100, y / 100, {
                    title = (sec.title or "Secret") .. ": " .. (label or ""),
                    persistent = false, minimap = true, world = true,
                })
                if ok then added = added + 1 end
            end
        end
        if TomTom.SetClosestWaypoint then pcall(TomTom.SetClosestWaypoint, TomTom) end
        FP:Print(string.format("|cff33f29ePlotted %d waypoints|r for %s in TomTom (arrow pointed to nearest spot!).", added, sec.title))
        return true
    end
    -- Fallback without TomTom: cycle through each spawn point on Blizzard's native map pin
    local key = sec.key .. ":" .. step.title
    local idx = ((pointCycleIdx[key] or 0) % #pts) + 1
    pointCycleIdx[key] = idx
    local pt = pts[idx]
    local z, x, y, label = pt[1], pt[2], pt[3], pt[4]
    if FP.Trade and FP.Trade.Waypoint then
        FP.Trade.Waypoint(sec.title, string.format("%s (%d/%d)", label or step.title, idx, #pts), z[1], x, y, z[2])
    end
    FP:Print(string.format("Map pin %d/%d: |cffffffff%s|r (%.1f, %.1f) — click again for next spot.", idx, #pts, label or "", x, y))
    return true
end

-- Live radar hooks for QuestMarks.lua (alerts on Corrupted Cat Figurine, Lonely Lantern, Ta'shkal, etc.)
local function shouldWatchSecret(sec)
    local st = S.State(sec)
    if st.done then return false end
    if S.IsTracked(sec.key) then return true end
    if sec.class then
        if playerClass() ~= sec.class then return false end
        -- Auto-watch class secrets (e.g. Ta'shkal for Hunters) while in Mount Hyjal or carrying the Figurine
        if sec.key == "tashkal" then
            if itemCount(276909) > 0 then return true end
            local mapID = C_Map and C_Map.GetBestMapForUnit and select(2, pcall(C_Map.GetBestMapForUnit, "player"))
            if mapID == 2482 then return true end -- Mount Hyjal
        end
    end
    return false
end

function S.MatchSecretObject(objectID, name)
    local low = (type(name) == "string" and name ~= "") and name:lower() or nil
    for _, sec in ipairs(S.Catalog()) do
        if sec.watchObjects and shouldWatchSecret(sec) then
            for _, w in ipairs(sec.watchObjects) do
                if (objectID and w.id == objectID) or (low and w.name and low == w.name:lower()) then
                    return { {
                        questID = 0,
                        title   = w.title or sec.title,
                        name    = w.name,
                        label   = w.label or w.name,
                        object  = true,
                        secret  = sec.key,
                    } }
                end
            end
        end
    end
    return nil
end

function S.MatchSecretMob(npcID, name)
    local low = (type(name) == "string" and name ~= "") and name:lower() or nil
    for _, sec in ipairs(S.Catalog()) do
        if sec.watchMobs and shouldWatchSecret(sec) then
            for _, w in ipairs(sec.watchMobs) do
                if (npcID and w.id == npcID) or (low and w.name and low == w.name:lower()) then
                    return { {
                        questID  = 0,
                        title    = w.title or sec.title,
                        name     = w.name,
                        label    = w.label or w.name,
                        badge    = w.badge,
                        icon     = w.icon or sec.icon,
                        mechanic = true,
                        key      = "secret_" .. sec.key,
                        secret   = sec.key,
                    } }
                end
            end
        end
    end
    return nil
end

local function setStepWaypoint(sec, step)
    if not (step and step.where and step.where[1]) then return false end
    local z, x, y, npc = step.where[1], step.where[2], step.where[3], step.where[4]
    if not (x and y) then
        FP:Print(string.format("%s — %s (%s)", sec.title, npc or step.title, z[2] or "Instance"))
        return false
    end
    if FP.Trade and FP.Trade.Waypoint then
        FP.Trade.Waypoint(sec.title, npc or step.title, z[1], x, y, z[2])
        return true
    end
    return false
end

local function doStepEmote(step)
    if not (step and step.emote) then return end
    if DoEmote then
        pcall(DoEmote, step.emote)
    else
        FP:Print("Type /" .. step.emote:lower() .. " in chat!")
    end
end

---------------------------------------------------------------------------
-- On-Screen EZGG Tracker Integration (Goals.lua)
---------------------------------------------------------------------------
function S.TrackerLines()
    local lines, keys, meta = {}, {}, {}
    local T = FP.Theme
    for _, sec in ipairs(S.Catalog()) do
        if S.IsTracked(sec.key) then
            local st = S.State(sec)
            local ic = (T and T.IconTag and T.IconTag(sec.icon or ICON_SECRET, 12)) or ""
            local idx = #lines + 1
            local statusStr = st.done and "|cff33f29eDone!|r" or string.format("|cffc8d0dc%d/%d|r", st.doneCount, st.total)
            lines[idx] = string.format("%s |cffe0b3ff%s|r  %s", ic, sec.title, statusStr)
            keys[idx]  = sec.key
            meta[idx]  = {
                rail    = st.done and "ready" or "active",
                progCur = st.doneCount,
                progMax = st.total,
                tip     = sec.title,
                tipBody = (sec.rewardName or "") .. "\nClick to open Secrets guide.",
                click   = function() S.Show(sec.key) end,
            }

            if st.done then
                local r = #lines + 1
                lines[r] = "  " .. T.ICON_CHECK .. " |cff33f29eComplete|r — " .. (sec.rewardName or sec.title)
                meta[r]  = {
                    rail  = "ready",
                    click = function() S.Show(sec.key) end,
                    tip   = sec.title,
                    tipBody = "Click to open Secrets guide.",
                }
            elseif st.nextIdx then
                local step = sec.steps[st.nextIdx]
                local ss   = st.steps[st.nextIdx]
                local r = #lines + 1
                local prefix = ss.active and (T.ICON_DOT .. " ") or "|cffc084fc»|r "
                local countTxt = (step.itemCount and step.itemCount > 1)
                    and string.format(" (%d/%d)", ss.bagHave or 0, step.itemCount) or ""
                lines[r] = string.format("  %s%d. %s%s", prefix, st.nextIdx, step.title, countTxt)

                local subParts = {}
                if step.where and step.where[1] then
                    local z, x, y, npc = step.where[1], step.where[2], step.where[3], step.where[4]
                    local coord = (x and y) and string.format(" (%.1f, %.1f)", x, y) or ""
                    local who = npc and (npc .. " · ") or ""
                    subParts[#subParts + 1] = string.format("%s%s%s|r%s", who, z[3] or "|cff9aa4b4", z[2] or "", coord)
                end
                if step.emoteLabel then
                    subParts[#subParts + 1] = "|cff33f29eUse " .. step.emoteLabel .. "|r"
                end

                local sRef, stRef = sec, step
                local hasCoords = step.where and step.where[2] and step.where[3]
                meta[r] = {
                    rail    = ss.active and "active" or "info",
                    sub     = #subParts > 0 and table.concat(subParts, " · ") or nil,
                    questID = ss.activeQuest or (step.quests and step.quests[1]),
                    click   = function()
                        if hasCoords then
                            setStepWaypoint(sRef, stRef)
                        else
                            S.Show(sRef.key)
                        end
                    end,
                    rightClick = function() S.Show(sRef.key) end,
                    tip     = string.format("%s — Step %d/%d", sec.title, st.nextIdx, st.total),
                    tipBody = (step.todo or "")
                        .. (hasCoords and "\n|cff33f29eLeft-click:|r Set waypoint arrow" or "")
                        .. (ss.active and "\n|cff8a909eRight-click:|r Share quest or open Secrets guide"
                            or "\n|cff8a909eRight-click:|r Open Secrets guide"),
                }
            end
        end
    end
    return lines, keys, meta
end

---------------------------------------------------------------------------
-- Secrets Hub Window (/ezgg secrets)
---------------------------------------------------------------------------
local win
local selectedKey = "excitable_slime"
local activeFilter = "all" -- "all" | "forever" | "pet" | "toy"
local sideRows, stepCards = {}, {}

local function matchesFilter(sec)
    if activeFilter == "all" then return true end
    if activeFilter == "forever" then return sec.forever == true end
    if activeFilter == "pet" then return sec.category == "Pet" or sec.category == "Hunter Pet" end
    if activeFilter == "toy" then return sec.category == "Toy" end
    return true
end

local function makeScrollList(parent, name, childW, childH)
    local T = FP.Theme
    local sf = CreateFrame("ScrollFrame", name, parent, "UIPanelScrollFrameTemplate")
    if T and T.StyleScrollBar then T.StyleScrollBar(sf) end
    local body = CreateFrame("Frame", nil, sf)
    body:SetSize(childW, childH or 1)
    sf:SetScrollChild(body)
    return sf, body
end

local function buildWindow()
    if win then return win end
    local T = FP.Theme
    win = T.Window("EZGGSecretsFrame", 740, 520, "Secrets & Hidden Collectibles", {
        subtitle = "Step-by-step WoW: Forever secrets, hidden pets & toys — pin any secret to your on-screen Tracker.",
    })
    if T.AttachHub then T.AttachHub(win, "secrets") end

    -- Filter pills above left sidebar
    local filters = {
        { key = "all",     label = "All" },
        { key = "forever", label = "Forever" },
        { key = "pet",     label = "Pets" },
        { key = "toy",     label = "Toys" },
    }
    win.filterBtns = {}
    local fx = 12
    for _, f in ipairs(filters) do
        local b = T.Button(win, f.key == "forever" and 62 or 48, 22, f.label, { small = true })
        b:SetPoint("TOPLEFT", fx, -48)
        b._fkey = f.key
        local fk = f.key
        b:SetScript("OnClick", function()
            activeFilter = fk
            S.Update()
        end)
        win.filterBtns[#win.filterBtns + 1] = b
        fx = fx + b:GetWidth() + 4
    end

    -- Left sidebar scroll list
    local sideBox = CreateFrame("Frame", nil, win)
    sideBox:SetPoint("TOPLEFT", 12, -76)
    sideBox:SetPoint("BOTTOMLEFT", 12, 12)
    sideBox:SetWidth(226)
    T.Backdrop(sideBox, { 0.05, 0.06, 0.09, 0.85 }, T.C.BORDER, nil, { noShadow = true })
    win.sideScroll, win.sideBody = makeScrollList(sideBox, "EZGGSecretsSideScroll", 204, 424)
    win.sideScroll:SetPoint("TOPLEFT", 4, -4)
    win.sideScroll:SetPoint("BOTTOMRIGHT", -20, 4)

    -- Right detail container (translucent glass so atmospheric Hyjal glade art shines through!)
    local right = CreateFrame("Frame", nil, win)
    right:SetPoint("TOPLEFT", sideBox, "TOPRIGHT", 10, 28)
    right:SetPoint("BOTTOMRIGHT", -12, 12)
    T.Backdrop(right, { 0.05, 0.06, 0.09, 0.56 }, T.C.BORDER, nil, { noShadow = true })
    win.right = right

    -- Header card on right
    local hdr = CreateFrame("Frame", nil, right)
    hdr:SetPoint("TOPLEFT", 10, -10)
    hdr:SetPoint("TOPRIGHT", -10, -10)
    hdr:SetHeight(114)
    T.Backdrop(hdr, { 0.07, 0.09, 0.13, 0.78 }, T.C.BORDER_MED, T.C.ACCENT, { noShadow = true })

    hdr.icon = hdr:CreateTexture(nil, "ARTWORK")
    hdr.icon:SetSize(36, 36)
    hdr.icon:SetPoint("TOPLEFT", 10, -10)
    hdr.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    hdr.title = hdr:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    hdr.title:SetPoint("TOPLEFT", hdr.icon, "TOPRIGHT", 10, 1)
    hdr.title:SetWidth(476)
    hdr.title:SetJustifyH("LEFT")

    hdr.meta = hdr:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hdr.meta:SetPoint("TOPLEFT", hdr.title, "BOTTOMLEFT", 0, -2)
    hdr.meta:SetWidth(476)
    hdr.meta:SetJustifyH("LEFT")

    hdr.pinBtn = T.Button(hdr, 112, 24, "Pin to Tracker", { small = true, primary = true })
    hdr.pinBtn:SetPoint("TOPRIGHT", -10, -10)
    hdr.pinBtn:SetScript("OnClick", function()
        if selectedKey then S.SetTracked(selectedKey, not S.IsTracked(selectedKey)) end
    end)

    hdr.summary = hdr:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hdr.summary:SetPoint("TOPLEFT", 10, -52)
    hdr.summary:SetWidth(620)
    hdr.summary:SetJustifyH("LEFT")
    hdr.summary:SetTextColor(0.84, 0.88, 0.94)

    hdr.nextBtn = T.Button(hdr, 134, 21, "Next Step Arrow", { small = true })
    hdr.nextBtn:SetPoint("BOTTOMLEFT", 10, 8)
    hdr.nextBtn:SetScript("OnClick", function()
        local sec = S.ByKey(selectedKey)
        if not sec then return end
        local st = S.State(sec)
        local step = sec.steps[st.nextIdx or 1]
        if step then setStepWaypoint(sec, step) end
    end)

    hdr.doneBtn = T.Button(hdr, 118, 21, "Mark Done", { small = true })
    hdr.doneBtn:SetPoint("LEFT", hdr.nextBtn, "RIGHT", 6, 0)
    hdr.doneBtn:SetScript("OnClick", function()
        local sec = S.ByKey(selectedKey)
        if not sec then return end
        local st = S.State(sec)
        S.SetSecretDone(sec.key, not st.done)
    end)

    hdr.reward = hdr:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hdr.reward:SetPoint("BOTTOMRIGHT", -10, 12)
    hdr.reward:SetWidth(340)
    hdr.reward:SetJustifyH("RIGHT")
    hdr.reward:SetWordWrap(false)
    win.hdr = hdr

    -- Steps scroll list below header
    win.stepScroll, win.stepBody = makeScrollList(right, "EZGGSecretsStepScroll", 634, 316)
    win.stepScroll:SetPoint("TOPLEFT", 10, -132)
    win.stepScroll:SetPoint("BOTTOMRIGHT", -24, 10)

    return win
end

local function ensureSideRow(i)
    if sideRows[i] then return sideRows[i] end
    local b = CreateFrame("Button", nil, win.sideBody)
    b:SetSize(202, 42)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.hl = b:CreateTexture(nil, "HIGHLIGHT")
    b.hl:SetAllPoints()
    b.hl:SetColorTexture(1, 1, 1, 0.06)
    b.bar = b:CreateTexture(nil, "OVERLAY")
    b.bar:SetPoint("TOPLEFT", 0, -2)
    b.bar:SetPoint("BOTTOMLEFT", 0, 2)
    b.bar:SetWidth(2)
    b.bar:SetColorTexture(0.20, 0.95, 0.62, 1)

    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(24, 24)
    b.icon:SetPoint("LEFT", 8, 0)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    b.title = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.title:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 7, -1)
    b.title:SetPoint("RIGHT", -40, 0)
    b.title:SetJustifyH("LEFT")
    b.title:SetWordWrap(false)

    b.sub = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    b.sub:SetPoint("TOPLEFT", b.title, "BOTTOMLEFT", 0, -2)
    b.sub:SetPoint("RIGHT", -8, 0)
    b.sub:SetJustifyH("LEFT")
    b.sub:SetWordWrap(false)

    b.badge = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.badge:SetPoint("TOPRIGHT", -6, -7)
    b.badge:SetJustifyH("RIGHT")

    sideRows[i] = b
    return b
end

local function ensureStepCard(i)
    if stepCards[i] then return stepCards[i] end
    local T = FP.Theme
    local c = CreateFrame("Frame", nil, win.stepBody)
    c:SetWidth(630)
    T.Backdrop(c, { 0.07, 0.09, 0.13, 0.76 }, T.C.BORDER, nil, { noShadow = true })

    c.chk = CreateFrame("Button", nil, c)
    c.chk:SetSize(22, 22)
    c.chk:SetPoint("TOPLEFT", 8, -8)
    c.chkBg = c.chk:CreateTexture(nil, "BACKGROUND")
    c.chkBg:SetAllPoints()
    c.chkBg:SetColorTexture(0.14, 0.17, 0.23, 0.95)
    c.chkFs = c.chk:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.chkFs:SetPoint("CENTER", 0, 0)

    c.title = c:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    c.title:SetPoint("TOPLEFT", 38, -8)
    c.title:SetPoint("RIGHT", -124, 0)
    c.title:SetJustifyH("LEFT")

    c.loc = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.loc:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -2)
    c.loc:SetPoint("RIGHT", -154, 0)
    c.loc:SetJustifyH("LEFT")

    c.todo = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.todo:SetPoint("TOPLEFT", c.loc, "BOTTOMLEFT", 0, -5)
    c.todo:SetPoint("RIGHT", -10, 0)
    c.todo:SetJustifyH("LEFT")
    c.todo:SetTextColor(0.82, 0.86, 0.92)

    c.arrowBtn = T.Button(c, 58, 20, "Arrow", { small = true })
    c.arrowBtn:SetPoint("TOPRIGHT", -8, -8)

    c.emoteBtn = T.Button(c, 56, 20, "/dance", { small = true, primary = true })
    c.emoteBtn:SetPoint("RIGHT", c.arrowBtn, "LEFT", -4, 0)

    stepCards[i] = c
    return c
end

function S.Update()
    if not (win and win:IsShown()) then return end
    local T = FP.Theme

    for _, fb in ipairs(win.filterBtns or {}) do
        fb:SetActive(fb._fkey == activeFilter)
    end

    local fac = playerFaction()
    local cls = playerClass()
    local visible = {}
    for _, sec in ipairs(S.Catalog()) do
        if matchesFilter(sec) then
            visible[#visible + 1] = sec
        end
    end

    local foundSelected = false
    for _, sec in ipairs(visible) do
        if sec.key == selectedKey then foundSelected = true; break end
    end
    if not foundSelected and visible[1] then
        selectedKey = visible[1].key
    end

    -- Render sidebar
    local sy = -2
    for i, sec in ipairs(visible) do
        local row = ensureSideRow(i)
        local st = S.State(sec)
        local isSel = (sec.key == selectedKey)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 2, sy)
        row.icon:SetTexture(sec.icon or ICON_SECRET)
        local pinMark = S.IsTracked(sec.key) and (T.ICON_STAR .. " ") or ""
        row.title:SetText(pinMark .. sec.title)

        local tags = {}
        if sec.forever then tags[#tags + 1] = "|cffc084fcForever|r" end
        tags[#tags + 1] = sec.category
        if sec.faction and sec.faction ~= "Both" then
            local fc = (sec.faction == fac) and "|cff9aa4b4" or "|cffff6b6b"
            tags[#tags + 1] = fc .. sec.faction .. "|r"
        end
        if sec.class then
            local cc = (sec.class == cls) and "|cff33f29e" or "|cffffd240"
            tags[#tags + 1] = cc .. sec.class:sub(1, 1) .. sec.class:sub(2):lower() .. "|r"
        end
        row.sub:SetText(table.concat(tags, " · "))

        if st.done then
            row.badge:SetText("|cff33f29eDONE|r")
        else
            row.badge:SetText(string.format("|cffffd240%d/%d|r", st.doneCount, st.total))
        end

        if isSel then
            local T = FP.Theme
            if T and T.MEDIA and T.WindowSkin and T.WindowSkin() ~= "slate" then
                row.bg:SetTexture(T.MEDIA.ROW_ACTIVE)
                row.bg:SetTexCoord(0, 1, 0, 1)
            else
                row.bg:SetColorTexture(0.13, 0.19, 0.26, 0.96)
            end
            row.bar:Show()
            row.title:SetTextColor(1, 1, 1)
        else
            row.bg:SetColorTexture(0, 0, 0, 0)
            row.bar:Hide()
            row.title:SetTextColor(0.84, 0.88, 0.94)
        end

        local sk = sec.key
        row:SetScript("OnClick", function()
            selectedKey = sk
            S.Update()
        end)
        row:Show()
        sy = sy - 44
    end
    for i = #visible + 1, #sideRows do sideRows[i]:Hide() end
    win.sideBody:SetHeight(math.max(-sy + 8, 420))

    -- Render selected secret detail
    local sec = S.ByKey(selectedKey)
    if not sec then return end
    local st = S.State(sec)
    local hdr = win.hdr
    hdr.icon:SetTexture(sec.icon or ICON_SECRET)
    hdr.title:SetText(sec.title)

    local metaParts = {}
    if sec.forever then metaParts[#metaParts + 1] = "|cffc084fcWoW: Forever Secret|r" end
    metaParts[#metaParts + 1] = "|cffffffff" .. sec.category .. "|r"
    if sec.minLevel and sec.minLevel > 1 then metaParts[#metaParts + 1] = "Lv " .. sec.minLevel .. "+" end
    if sec.faction and sec.faction ~= "Both" then
        metaParts[#metaParts + 1] = (sec.faction == "Horde" and "|cfff87171Horde|r" or "|cff60a5faAlliance|r")
    else
        metaParts[#metaParts + 1] = "Both Factions"
    end
    if sec.class then metaParts[#metaParts + 1] = "|cff33f29e" .. sec.class:sub(1, 1) .. sec.class:sub(2):lower() .. " Only|r" end
    metaParts[#metaParts + 1] = st.done and "|cff33f29eComplete|r" or string.format("|cffffd240%d/%d steps|r", st.doneCount, st.total)
    hdr.meta:SetText(table.concat(metaParts, "  ·  "))

    hdr.summary:SetText(sec.summary or "")
    hdr.reward:SetText(sec.rewardName and ("Reward: |cffffd240" .. sec.rewardName .. "|r") or "")

    -- Dynamically size the header card so wrapped meta/summary lines never overlap the bottom buttons!
    local titleH = (hdr.title.GetStringHeight and hdr.title:GetStringHeight()) or 18
    local metaH  = (hdr.meta.GetStringHeight and hdr.meta:GetStringHeight()) or 14
    local topBlockH = math.max(52, 10 + titleH + 4 + metaH + 8)
    hdr.summary:ClearAllPoints()
    hdr.summary:SetPoint("TOPLEFT", 10, -topBlockH)
    hdr.summary:SetWidth(620)
    local sumH = (hdr.summary.GetStringHeight and hdr.summary:GetStringHeight()) or 28
    local hdrH = math.max(118, math.ceil(topBlockH + sumH + 38))
    hdr:SetHeight(hdrH)
    win.stepScroll:ClearAllPoints()
    win.stepScroll:SetPoint("TOPLEFT", 10, -(hdrH + 18))
    win.stepScroll:SetPoint("BOTTOMRIGHT", -24, 10)

    local tracked = S.IsTracked(sec.key)
    hdr.pinBtn:SetText(tracked and ("Pinned " .. T.ICON_STAR) or "Pin to Tracker")
    hdr.pinBtn:SetActive(tracked)
    hdr.doneBtn:SetText(st.done and "Reset Checks" or "Mark Done")

    local nextStep = sec.steps[st.nextIdx or 1]
    local hasNextCoords = nextStep and nextStep.where and nextStep.where[2] and nextStep.where[3]
    hdr.nextBtn:SetEnabled(hasNextCoords and true or false)

    -- Render step cards
    local y = -2
    for i, step in ipairs(sec.steps) do
        local card = ensureStepCard(i)
        local ss = st.steps[i]
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", 2, y)

        if ss.done then
            card.chkBg:SetColorTexture(0.11, 0.34, 0.24, 0.95)
            card.chkFs:SetText(T.ICON_CHECK)
            card.title:SetText(string.format("|cff6f7c8e%d. %s|r", i, step.title))
        elseif ss.active then
            card.chkBg:SetColorTexture(0.34, 0.26, 0.08, 0.95)
            card.chkFs:SetText(T.ICON_DOT)
            card.title:SetText(string.format("|cffffd240%d. %s|r  |cff9aa4b4(in log)|r", i, step.title))
        else
            card.chkBg:SetColorTexture(0.14, 0.17, 0.23, 0.95)
            card.chkFs:SetText(tostring(i))
            card.title:SetText(string.format("|cffffffff%d. %s|r", i, step.title))
        end

        local sk, idx = sec.key, i
        card.chk:SetScript("OnClick", function() S.ToggleStepManual(sk, idx) end)
        card.chk:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine("Click to check / uncheck step", 0.2, 0.95, 0.62)
            GameTooltip:AddLine("Quest & item steps also auto-complete from your game state.", 0.82, 0.86, 0.92, true)
            GameTooltip:Show()
        end)
        card.chk:SetScript("OnLeave", function() GameTooltip:Hide() end)

        -- Location line
        if step.where and step.where[1] then
            local z, x, yC, npc = step.where[1], step.where[2], step.where[3], step.where[4]
            local cTxt = (x and yC) and string.format(" |cff7c8594(%.1f, %.1f)|r", x, yC) or ""
            local who = npc and ("|cffc8d0dc" .. npc .. "|r · ") or ""
            card.loc:SetText(who .. (z[3] or "|cff9aa4b4") .. (z[2] or "") .. "|r" .. cTxt)
        else
            card.loc:SetText("")
        end

        local todoTxt = step.todo or ""
        if step.itemCount and step.itemCount > 1 and not ss.done then
            todoTxt = todoTxt .. string.format("  |cffffd240(%d/%d in bags)|r", ss.bagHave or 0, step.itemCount)
        end
        if step.checkNoPet and not ss.done and UnitExists and select(2, pcall(UnitExists, "pet")) then
            todoTxt = todoTxt .. "\n|cffff6b6bHeads up:|r You currently have an active pet summoned — |cffffffffDismiss Pet|r before clicking the lantern!"
        end
        if step.tip then
            todoTxt = todoTxt .. "\n|cff33f29eTip:|r |cff9aa4b4" .. step.tip .. "|r"
        end
        card.todo:SetText(todoTxt)

        -- Arrow & Emote / Multi-point Plot buttons
        local sRef, stRef = sec, step
        local hasCoords = step.where and step.where[2] and step.where[3]
        if hasCoords then
            card.arrowBtn:Show()
            card.arrowBtn:SetScript("OnClick", function() setStepWaypoint(sRef, stRef) end)
        else
            card.arrowBtn:Hide()
        end

        if step.allPoints and #step.allPoints > 0 then
            card.emoteBtn:SetText(step.allPointsLabel or "Plot All")
            card.emoteBtn:SetWidth(80)
            card.emoteBtn:ClearAllPoints()
            if hasCoords then
                card.emoteBtn:SetPoint("RIGHT", card.arrowBtn, "LEFT", -4, 0)
            else
                card.emoteBtn:SetPoint("TOPRIGHT", -8, -8)
            end
            card.emoteBtn:Show()
            card.emoteBtn:SetScript("OnClick", function() plotAllStepPoints(sRef, stRef) end)
        elseif step.emote then
            card.emoteBtn:SetText(step.emoteLabel or ("/" .. step.emote:lower()))
            card.emoteBtn:SetWidth(56)
            card.emoteBtn:ClearAllPoints()
            if hasCoords then
                card.emoteBtn:SetPoint("RIGHT", card.arrowBtn, "LEFT", -4, 0)
            else
                card.emoteBtn:SetPoint("TOPRIGHT", -8, -8)
            end
            card.emoteBtn:Show()
            card.emoteBtn:SetScript("OnClick", function() doStepEmote(stRef) end)
        else
            card.emoteBtn:Hide()
        end

        local titleH = math.max((card.title.GetStringHeight and card.title:GetStringHeight() or 16), 14)
        local locH   = math.max((card.loc.GetStringHeight and card.loc:GetStringHeight() or 14), 12)
        local todoH  = math.max((card.todo.GetStringHeight and card.todo:GetStringHeight() or 28), 20)
        local cardH  = math.ceil(8 + titleH + 2 + locH + 5 + todoH + 10)
        card:SetHeight(cardH)
        card:Show()
        y = y - cardH - 6
    end
    for i = #sec.steps + 1, #stepCards do stepCards[i]:Hide() end
    win.stepBody:SetHeight(math.max(-y + 8, 300))
end

function S.Show(key)
    if key and S.ByKey(key) then selectedKey = key end
    if not win then buildWindow() end
    win:Show()
    S.Update()
end

function S.Toggle(key)
    if key and S.ByKey(key) then selectedKey = key end
    if not win then buildWindow() end
    if win:IsShown() then
        win:Hide()
    else
        win:Show()
        S.Update()
    end
end

-- Auto-refresh the open window when quests or bags change. The tracker isn't refreshed
-- here: Goals.lua already rebuilds it on these same events (shared "goals" debounce).
local function refreshSoon()
    if not (win and win:IsShown()) then return end
    FP:Schedule("secrets_refresh", 0.3, S.Update)
end

FP:On("QUEST_LOG_UPDATE",  refreshSoon)
FP:On("QUEST_TURNED_IN",   refreshSoon)
FP:On("BAG_UPDATE_DELAYED", refreshSoon)
