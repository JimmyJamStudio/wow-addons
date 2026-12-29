-- EZGG: verified Lv 13-60 Classic leveling + WoW: Forever custom dungeon quests.
-- Generated from QuestieDB WoW: Forever 1.60.1 (tools/gen-dungeons.py).
-- Registers all 12 Classic leveling dungeons + 9 Forever custom dungeons into FP.Dungeons.
local _, FP = ...
local D = FP.Dungeons
if not D then return end

-- Zone metadata table (shared across all 21 generated dungeons)
local Z = {
    ALTERAC        = {    36, 1416, "Alterac Mountains", "|cff94a3b8", "|cff94a3b8" },
    ARATHI         = {    45, 1417, "Arathi Highlands", "|cffe5a95c", "|cffe5a95c" },
    ASHENVALE      = {   331, 1440, "Ashenvale", "|cff60a5fa", "|cff60a5fa" },
    AZSHARA        = {    16, 1447, "Azshara", "|cfff472b6", "|cfff472b6" },
    BADLANDS       = {     3, 1418, "Badlands", "|cffe5a95c", "|cffe5a95c" },
    BARRENS        = {    17, 1413, "The Barrens", "|cffe5a95c", "|cffe5a95c" },
    BLASTED        = {     4, 1419, "Blasted Lands", "|cfff97316", "|cfff97316" },
    BURNING        = {    46, 1428, "Burning Steppes", "|cfff97316", "|cfff97316" },
    DARKSHORE      = {   148, 1439, "Darkshore", "|cff60a5fa", "|cff60a5fa" },
    DARNASSUS      = {  1657, 1457, "Darnassus", "|cffc084fc", "|cffc084fc" },
    DEADWIND       = {    41, 1430, "Deadwind Pass", "|cff94a3b8", "|cff94a3b8" },
    DESOLACE       = {   405, 1443, "Desolace", "|cffe5a95c", "|cffe5a95c" },
    DUNMOROGH      = {     1, 1426, "Dun Morogh", "|cff67e8f9", "|cff67e8f9" },
    DUROTAR        = {    14, 1411, "Durotar", "|cfff97316", "|cfff97316" },
    DUSKWOOD       = {    10, 1431, "Duskwood", "|cff94a3b8", "|cff94a3b8" },
    DUSTWALLOW     = {    15, 1445, "Dustwallow Marsh", "|cff60a5fa", "|cff60a5fa" },
    ELWYNN         = {    12, 1429, "Elwynn Forest", "|cff4ade80", "|cff4ade80" },
    EPL            = {   139, 1423, "Eastern Plaguelands", "|cffe879f9", "|cffe879f9" },
    FELWOOD        = {   361, 1448, "Felwood", "|cffa3e635", "|cffa3e635" },
    FERALAS        = {   357, 1444, "Feralas", "|cff2dd4bf", "|cff2dd4bf" },
    HILLSBRAD      = {   267, 1424, "Hillsbrad Foothills", "|cff4ade80", "|cff4ade80" },
    HINTERLANDS    = {    47, 1425, "The Hinterlands", "|cff34d399", "|cff34d399" },
    HYJAL          = {   616, 2482, "Mount Hyjal", "|cff4ade80", "|cff4ade80" },
    IRONFORGE      = {  1537, 1455, "Ironforge", "|cff60a5fa", "|cff60a5fa" },
    LOCHMODAN      = {    38, 1432, "Loch Modan", "|cff60a5fa", "|cff60a5fa" },
    MOONGLADE      = {   493, 1450, "Moonglade", "|cff34d399", "|cff34d399" },
    MULGORE        = {   215, 1412, "Mulgore", "|cff4ade80", "|cff4ade80" },
    NEEDLES        = {   400, 1441, "Thousand Needles", "|cfffbbf24", "|cfffbbf24" },
    ORGRIMMAR      = {  1637, 1454, "Orgrimmar", "|cfff87171", "|cfff87171" },
    REDRIDGE       = {    44, 1433, "Redridge Mountains", "|cfffb923c", "|cfffb923c" },
    RIVERGLADES    = { 16591, 2548, "Riverglades", "|cff38bdf8", "|cff38bdf8" },
    SEARING        = {    51, 1427, "Searing Gorge", "|cfffb923c", "|cfffb923c" },
    SHENDRALAS     = { 16651, 2652, "Shen'dralas", "|cffc084fc", "|cffc084fc" },
    SILITHUS       = {  1377, 1451, "Silithus", "|cfffbbf24", "|cfffbbf24" },
    SILVERPINE     = {   130, 1421, "Silverpine Forest", "|cff94a3b8", "|cff94a3b8" },
    STONETALON     = {   406, 1442, "Stonetalon Mountains", "|cfff97316", "|cfff97316" },
    STORMWIND      = {  1519, 1453, "Stormwind City", "|cff60a5fa", "|cff60a5fa" },
    STV            = {    33, 1434, "Stranglethorn Vale", "|cff4ade80", "|cff4ade80" },
    SWAMP          = {     8, 1435, "Swamp of Sorrows", "|cff4ade80", "|cff4ade80" },
    TANARIS        = {   440, 1446, "Tanaris", "|cfffbbf24", "|cfffbbf24" },
    TELDRASSIL     = {   141, 1438, "Teldrassil", "|cffc084fc", "|cffc084fc" },
    THUNDERBLUFF   = {  1638, 1456, "Thunder Bluff", "|cfffb923c", "|cfffb923c" },
    TIRISFAL       = {    85, 1420, "Tirisfal Glades", "|cffc084fc", "|cffc084fc" },
    UNDERCITY      = {  1497, 1458, "Undercity", "|cffc084fc", "|cffc084fc" },
    UNGORO         = {   490, 1449, "Un'Goro Crater", "|cff22c55e", "|cff22c55e" },
    WESTFALL       = {    40, 1436, "Westfall", "|cfffbbf24", "|cfffbbf24" },
    WETLANDS       = {    11, 1437, "Wetlands", "|cff2dd4bf", "|cff2dd4bf" },
    WINTERSPRING   = {   618, 1452, "Winterspring", "|cff67e8f9", "|cff67e8f9" },
    WPL            = {    28, 1422, "Western Plaguelands", "|cffc084fc", "|cffc084fc" },
    ZEPHRAS        = { 16593, 2521, "Zephras Isle", "|cff38bdf8", "|cff38bdf8" },
    DG_RFC         = {  2437, nil, "Ragefire Chasm", "|cff38bdf8", "|cff38bdf8" },
    DG_THANES      = { 16919, nil, "The Hall of Thanes", "|cff33f29e", "|cff33f29e" },
    DG_DEADMINES   = {  1581, nil, "The Deadmines", "|cff38bdf8", "|cff38bdf8" },
    DG_WC          = {   718, nil, "Wailing Caverns", "|cff38bdf8", "|cff38bdf8" },
    DG_LORDAERON   = { 16611, nil, "Ruins of Lordaeron", "|cff33f29e", "|cff33f29e" },
    DG_SFK         = {   209, nil, "Shadowfang Keep", "|cff38bdf8", "|cff38bdf8" },
    DG_STOCKADE    = {   717, nil, "The Stockade", "|cff38bdf8", "|cff38bdf8" },
    DG_BFD         = {   719, nil, "Blackfathom Deeps", "|cff38bdf8", "|cff38bdf8" },
    DG_WETLANDS    = { 16732, nil, "Excavation Site: Wetlands", "|cff33f29e", "|cff33f29e" },
    DG_GNOMER      = {   133, nil, "Gnomeregan", "|cff38bdf8", "|cff38bdf8" },
    DG_RFK         = {   491, nil, "Razorfen Kraul", "|cff38bdf8", "|cff38bdf8" },
    DG_DALARAN     = { 16544, nil, "City of Dalaran", "|cff33f29e", "|cff33f29e" },
    DG_SM          = {   796, nil, "Scarlet Monastery", "|cff38bdf8", "|cff38bdf8" },
    DG_DROWNED     = { 16550, nil, "The Drowned City", "|cff33f29e", "|cff33f29e" },
    DG_RFD         = {   722, nil, "Razorfen Downs", "|cff38bdf8", "|cff38bdf8" },
    DG_ULDAMAN     = {  1337, nil, "Uldaman", "|cff38bdf8", "|cff38bdf8" },
    DG_KROLDOK     = { 16842, nil, "Krol'dok Stronghold", "|cff33f29e", "|cff33f29e" },
    DG_ZF          = {   978, nil, "Zul'Farrak", "|cff38bdf8", "|cff38bdf8" },
    DG_ALCAZ       = { 16620, nil, "Alcaz Prison", "|cff33f29e", "|cff33f29e" },
    DG_BLACKMAW    = { 16554, nil, "Blackmaw Hold", "|cff33f29e", "|cff33f29e" },
    DG_SHAPERS     = { 16667, nil, "The Shaper's Terrace", "|cff33f29e", "|cff33f29e" },
}

-- Ensure every dungeon zone exists in FP.ZONES for standalone waypoints without QuestieDB
FP.ZONES = FP.ZONES or {}
for _, z in pairs(Z) do
    if z[1] and z[2] and not FP.ZONES[z[1]] then FP.ZONES[z[1]] = { z[2], z[3] } end
end

local EXTRA_DUNGEONS = {
    {
        key = "rfc",
        name = "Ragefire Chasm",
        levels = "13-18",
        minLevel = 13, maxLevel = 18,
        where = { Z.ORGRIMMAR, 52.6, 49.0, "Ragefire Chasm portal (Cleft of Shadow)", "Cleft of Shadow" },
        quests = {
            {
                id = 5723, title = "Testing an Enemy's Strength", level = 9, qLevel = 15, faction = "Horde",
                where = { Z.THUNDERBLUFF, 70.1, 29.5, "Rahauro" },
                todo = "Search Orgrimmar for Ragefire Chasm, then kill 8 Ragefire Troggs and 8 Ragefire Shaman before returning to Rahauro in Thunder Bluff.",
            },
            {
                id = 5722, title = "Searching for the Lost Satchel", level = 9, qLevel = 16, faction = "Horde",
                where = { Z.THUNDERBLUFF, 70.1, 29.5, "Rahauro" },
                turnin = { Z.DG_RFC, nil, nil, "Maur Grimtotem", "Inside dungeon" },
                todo = "Search Ragefire Chasm for Maur Grimtotem's corpse and search it for any items of interest.",
            },
            {
                id = 5724, title = "Returning the Lost Satchel", level = 9, qLevel = 16, faction = "Horde", inside = true, pre = { 5722 },
                where = { Z.DG_RFC, nil, nil, "Maur Grimtotem", "Inside dungeon" },
                turnin = { Z.THUNDERBLUFF, 70.1, 29.5, "Rahauro" },
                todo = "Take the Grimtotem Satchel to Rahauro in Thunder Bluff.",
            },
            {
                id = 5725, title = "The Power to Destroy...", level = 9, qLevel = 16, faction = "Horde",
                where = { Z.UNDERCITY, 56.2, 92.2, "Varimathras" },
                todo = "Bring the books Spells of Shadow and Incantations from the Nether to Varimathras in Undercity.",
            },
            {
                id = 5728, title = "Hidden Enemies", level = 9, qLevel = 16, faction = "Horde", pre = { 5727 },
                where = { Z.ORGRIMMAR, 31.7, 37.8, "Thrall" },
                preSteps = {
                    {
                        id = 5726, title = "Hidden Enemies", level = 9,
                        where = { Z.ORGRIMMAR, 31.7, 37.8, "Thrall" },
                        todo = "Bring a Lieutenant's Insignia to Thrall in Orgrimmar.",
                    },
                    {
                        id = 5727, title = "Hidden Enemies", level = 9,
                        where = { Z.ORGRIMMAR, 31.7, 37.8, "Thrall" },
                        todo = "Take the Lieutenant's Insignia to Neeru Fireblade and speak to him. Gauge if he believes you are a member of the Burning Blade and then return to Thrall in Orgrimmar.",
                    },
                },
                todo = "Kill Bazzalan and Jergosh the Invoker before returning to Thrall in Orgrimmar.",
            },
            {
                id = 5761, title = "Slaying the Beast", level = 9, qLevel = 16, faction = "Horde",
                where = { Z.ORGRIMMAR, 49.5, 50.6, "Neeru Fireblade" },
                todo = "Enter Ragefire Chasm and slay Taragaman the Hungerer, then bring his heart back to Neeru Fireblade in Orgrimmar.",
            },
        },
    },
    {
        key = "thanes",
        name = "The Hall of Thanes",
        levels = "13-18",
        minLevel = 13, maxLevel = 18,
        forever = true,
        where = { Z.IRONFORGE, 27.6, 47.8, "Old Ironforge entrance (beneath Throne Room)", "Old Ironforge" },
        quests = {
            {
                id = 96394, title = "The Restless Dead", level = 10, qLevel = 15, faction = "Alliance",
                where = { Z.IRONFORGE, 33.0, 48.2, "Afadra Dunwall" },
                todo = "Kill 15 Enraged Apparitions, 10 Tormented Souls and put the spirit of Anvilmar to rest.",
            },
            {
                id = 96395, title = "An Ancient Grudge", level = 10, qLevel = 15, faction = "Alliance", inside = true,
                where = { Z.DG_THANES, nil, nil, "Ghostly Attendant", "Inside dungeon" },
                todo = "Put the spirit of Faldrim Anvilmar to rest and then return to the Ghostly Attendant in the Hall of Thanes.",
            },
            {
                id = 96403, title = "Important Heirlooms", level = 10, qLevel = 15, faction = "Alliance",
                where = { Z.IRONFORGE, 32.2, 44.5, "Thom Filch" },
                todo = "Collect 8 Dwarven Heirlooms from the Hall of Thanes.",
            },
            {
                id = 96393, title = "Old Ironforge Incursion", level = 9, qLevel = 16, faction = "Alliance", inside = true, pre = { 96391 },
                where = { Z.DG_THANES, nil, nil, "Inside The Hall of Thanes", "Inside dungeon" },
                turnin = { Z.IRONFORGE, 39.1, 56.2, "King Magni Bronzebeard" },
                preSteps = {
                    {
                        id = 96391, title = "Underground Map", level = 9, inside = true,
                        where = { Z.DG_THANES, nil, nil, "Drop: Dark Iron Map", "Inside dungeon" },
                        todo = "Deliver the Dark Iron Map to Earthseer Farsen in Dun Morogh.",
                    },
                },
                todo = "Enter the Hall of Thanes beneath Old Ironforge and claim the Head of Durgen Dirgehammer.",
            },
        },
    },
    {
        key = "deadmines",
        name = "The Deadmines",
        levels = "17-24",
        minLevel = 17, maxLevel = 24,
        where = { Z.WESTFALL, 42.5, 71.7, "Deadmines mine entrance (Moonbrook)", "Moonbrook" },
        quests = {
            {
                id = 214, title = "Red Silk Bandanas", level = 14, qLevel = 17, faction = "Alliance", pre = { 155 },
                where = { Z.WESTFALL, 56.7, 47.4, "Scout Riell" },
                preSteps = {
                    {
                        id = 65, title = "The Defias Brotherhood", level = 14,
                        where = { Z.WESTFALL, 56.3, 47.5, "Gryan Stoutmantle" },
                        turnin = { Z.REDRIDGE, 21.4, 45.4, "Wiley the Black" },
                        todo = "Gryan Stoutmantle wants you to talk to Wiley in Lakeshire.",
                    },
                    {
                        id = 132, title = "The Defias Brotherhood", level = 14,
                        where = { Z.REDRIDGE, 21.4, 45.4, "Wiley the Black" },
                        turnin = { Z.WESTFALL, 56.3, 47.5, "Gryan Stoutmantle" },
                        todo = "Take Wiley's Note to Gryan Stoutmantle in Westfall.",
                    },
                    {
                        id = 135, title = "The Defias Brotherhood", level = 14,
                        where = { Z.WESTFALL, 56.3, 47.5, "Gryan Stoutmantle" },
                        turnin = { Z.STORMWIND, 78.3, 70.7, "Master Mathias Shaw" },
                        todo = "Take Wiley's Note to Mathias Shaw in Stormwind.",
                    },
                    {
                        id = 141, title = "The Defias Brotherhood", level = 14,
                        where = { Z.STORMWIND, 78.3, 70.7, "Master Mathias Shaw" },
                        turnin = { Z.WESTFALL, 56.3, 47.5, "Gryan Stoutmantle" },
                        todo = "Take Shaw's report to Gryan Stoutmantle in Westfall.",
                    },
                    {
                        id = 142, title = "The Defias Brotherhood", level = 14,
                        where = { Z.WESTFALL, 56.3, 47.5, "Gryan Stoutmantle" },
                        todo = "Track down the Defias Messenger in Westfall and bring his message to Stoutmantle.",
                    },
                    {
                        id = 155, title = "The Defias Brotherhood", level = 14,
                        where = { Z.WESTFALL, 55.7, 47.5, "The Defias Traitor" },
                        turnin = { Z.WESTFALL, 56.3, 47.5, "Gryan Stoutmantle" },
                        todo = "Escort the Defias Traitor to the secret hideout of the Defias Brotherhood. Once the Defias Traitor shows you where VanCleef and his men are hiding out, return to Gryan Stoutmantle with the information.",
                    },
                },
                todo = "Scout Riell at the Sentinel Hill Tower wants you to bring her 10 Red Silk Bandanas.",
            },
            {
                id = 168, title = "Collecting Memories", level = 14, qLevel = 18, faction = "Alliance",
                where = { Z.STORMWIND, 70.3, 40.8, "Wilder Thistlenettle" },
                todo = "Retrieve 4 Miners' Union Cards and return them to Wilder Thistlenettle in Stormwind.",
            },
            {
                id = 92753, title = "Destruction in Deadmines", level = 9, qLevel = 18, faction = "Alliance", pre = { 92752 },
                where = { Z.WESTFALL, 52.5, 53.0, "Alba Fairmoon" },
                turnin = { Z.WESTFALL, 38.7, 83.7, "Alba Fairmoon" },
                preSteps = {
                    {
                        id = 92742, title = "Testing the Wells", level = 9,
                        where = { Z.WESTFALL, 52.5, 53.0, "Alba Fairmoon" },
                        todo = "Use the Well Water Sample Kit to collect samples from the wells at the Jansen Stead and the Molsen Farm.",
                    },
                    {
                        id = 92744, title = "Murloc Gills", level = 9,
                        where = { Z.WESTFALL, 52.5, 53.0, "Alba Fairmoon" },
                        todo = "Alba Fairmoon wants you to collect 7 Longshore Murloc Gills along the shoreline of Westfall.",
                    },
                    {
                        id = 92745, title = "The State of the Mines", level = 9,
                        where = { Z.WESTFALL, 52.5, 53.0, "Alba Fairmoon" },
                        todo = "Slay 4 Kobold Diggers in the Jangolode Mine and 6 Riverpaw Miners in the Gold Coast Quarry.",
                    },
                    {
                        id = 92747, title = "Moonbrook Espionage", level = 9,
                        where = { Z.WESTFALL, 52.5, 53.0, "Alba Fairmoon" },
                        todo = "Collect 8 Suspicious Industrial Supplies from Moonbrook.",
                    },
                    {
                        id = 92748, title = "Explosive Consultation", level = 9,
                        where = { Z.WESTFALL, 52.5, 53.0, "Alba Fairmoon" },
                        turnin = { Z.STORMWIND, 61.9, 30.6, "Sprite Jumpsprocket" },
                        todo = "Travel to the Dwarven District in Stormwind and find an engineer who can help.",
                    },
                    {
                        id = 92749, title = "A Dynamite Plan", level = 9,
                        where = { Z.STORMWIND, 61.9, 30.6, "Sprite Jumpsprocket" },
                        todo = "Obtain 10 Rough Dynamite from crafting, trading, or the auction house, then return to Sprite Jumpsprocket in the Dwarven District of Stormwind.",
                    },
                    {
                        id = 92750, title = "Detonation at a Distance", level = 9,
                        where = { Z.STORMWIND, 61.9, 30.6, "Sprite Jumpsprocket" },
                        turnin = { Z.STORMWIND, 80.3, 70.1, "Jasper Fel" },
                        todo = "Talk to someone in Stormwind Intelligence about acquiring a remote detonator.",
                    },
                    {
                        id = 92751, title = "Detonation at a Distance", level = 9,
                        where = { Z.STORMWIND, 80.3, 70.1, "Jasper Fel" },
                        turnin = { Z.STORMWIND, 61.9, 30.6, "Sprite Jumpsprocket" },
                        todo = "Bring the Remote Detonator Kit to Sprite Jumpsprocket in the Dwarven District of Stormwind.",
                    },
                    {
                        id = 92752, title = "Explosive Consultation", level = 9,
                        where = { Z.STORMWIND, 61.9, 30.6, "Sprite Jumpsprocket" },
                        turnin = { Z.WESTFALL, 52.5, 53.0, "Alba Fairmoon" },
                        todo = "Return to Alba Fairmoon in Westfall.",
                    },
                },
                todo = "Find the forge hidden in the Deadmines, and plant the Extra-Destructive Explosives nearby. Then, meet up with Alba Fairmoon at the Deadmines exit.",
            },
            {
                id = 167, title = "Oh Brother...", level = 15, qLevel = 20, faction = "Alliance",
                where = { Z.STORMWIND, 70.3, 40.8, "Wilder Thistlenettle" },
                todo = "Bring Foreman Thistlenettle's Explorers' League Badge to Wilder Thistlenettle in Stormwind.",
            },
            {
                id = 2040, title = "Underground Assault", level = 15, qLevel = 20, faction = "Alliance",
                where = { Z.STORMWIND, 62.6, 34.1, "Shoni the Shilent" },
                todo = "Retrieve the Gnoam Sprecklesprocket from the Deadmines and return it to Shoni the Shilent in Stormwind.",
            },
            {
                id = 166, title = "The Defias Brotherhood", level = 14, qLevel = 22, faction = "Alliance", pre = { 155 },
                where = { Z.WESTFALL, 56.3, 47.5, "Gryan Stoutmantle" },
                preSteps = {
                    {
                        id = 65, title = "The Defias Brotherhood", level = 14,
                        where = { Z.WESTFALL, 56.3, 47.5, "Gryan Stoutmantle" },
                        turnin = { Z.REDRIDGE, 21.4, 45.4, "Wiley the Black" },
                        todo = "Gryan Stoutmantle wants you to talk to Wiley in Lakeshire.",
                    },
                    {
                        id = 132, title = "The Defias Brotherhood", level = 14,
                        where = { Z.REDRIDGE, 21.4, 45.4, "Wiley the Black" },
                        turnin = { Z.WESTFALL, 56.3, 47.5, "Gryan Stoutmantle" },
                        todo = "Take Wiley's Note to Gryan Stoutmantle in Westfall.",
                    },
                    {
                        id = 135, title = "The Defias Brotherhood", level = 14,
                        where = { Z.WESTFALL, 56.3, 47.5, "Gryan Stoutmantle" },
                        turnin = { Z.STORMWIND, 78.3, 70.7, "Master Mathias Shaw" },
                        todo = "Take Wiley's Note to Mathias Shaw in Stormwind.",
                    },
                    {
                        id = 141, title = "The Defias Brotherhood", level = 14,
                        where = { Z.STORMWIND, 78.3, 70.7, "Master Mathias Shaw" },
                        turnin = { Z.WESTFALL, 56.3, 47.5, "Gryan Stoutmantle" },
                        todo = "Take Shaw's report to Gryan Stoutmantle in Westfall.",
                    },
                    {
                        id = 142, title = "The Defias Brotherhood", level = 14,
                        where = { Z.WESTFALL, 56.3, 47.5, "Gryan Stoutmantle" },
                        todo = "Track down the Defias Messenger in Westfall and bring his message to Stoutmantle.",
                    },
                    {
                        id = 155, title = "The Defias Brotherhood", level = 14,
                        where = { Z.WESTFALL, 55.7, 47.5, "The Defias Traitor" },
                        turnin = { Z.WESTFALL, 56.3, 47.5, "Gryan Stoutmantle" },
                        todo = "Escort the Defias Traitor to the secret hideout of the Defias Brotherhood. Once the Defias Traitor shows you where VanCleef and his men are hiding out, return to Gryan Stoutmantle with the information.",
                    },
                },
                todo = "Kill Edwin VanCleef and bring his head to Gryan Stoutmantle.",
            },
        },
    },
    {
        key = "wc",
        name = "Wailing Caverns",
        levels = "17-24",
        minLevel = 17, maxLevel = 24,
        where = { Z.BARRENS, 46.0, 36.5, "Wailing Caverns skull cave entrance", "Lushwater Oasis" },
        quests = {
            {
                id = 1489, title = "Hamuul Runetotem", level = 12, qLevel = 16, faction = "Horde", pre = { 880 },
                where = { Z.BARRENS, 52.3, 31.9, "Tonga Runetotem" },
                turnin = { Z.THUNDERBLUFF, 78.6, 28.6, "Arch Druid Hamuul Runetotem" },
                preSteps = {
                    {
                        id = 870, title = "The Forgotten Pools", level = 10,
                        where = { Z.BARRENS, 52.3, 31.9, "Tonga Runetotem" },
                        todo = "Report back to Tonga Runetotem with your findings.",
                    },
                    {
                        id = 877, title = "The Stagnant Oasis", level = 10,
                        where = { Z.BARRENS, 52.3, 31.9, "Tonga Runetotem" },
                        todo = "Return to Tonga at The Crossroads, after investigating the Stagnant Oasis.",
                    },
                    {
                        id = 880, title = "Altered Beings", level = 10,
                        where = { Z.BARRENS, 52.3, 31.9, "Tonga Runetotem" },
                        todo = "Bring 8 Altered Snapjaw Shells to Tonga Runetotem at the Crossroads.",
                    },
                },
                todo = "Speak with Hamuul Runetotem",
            },
            {
                id = 1490, title = "Nara Wildmane", level = 12, qLevel = 16, faction = "Horde", pre = { 1489 },
                where = { Z.THUNDERBLUFF, 78.6, 28.6, "Arch Druid Hamuul Runetotem" },
                turnin = { Z.THUNDERBLUFF, 75.7, 31.6, "Nara Wildmane" },
                todo = "Speak with Nara Wildmane.",
            },
            {
                id = 1486, title = "Deviate Hides", level = 13, qLevel = 17, faction = "Shared",
                where = { Z.BARRENS, 46.0, 35.7, "Nalpak" },
                todo = "Nalpak in the Wailing Caverns wants 20 Deviate Hides.",
            },
            {
                id = 959, title = "Trouble at the Docks", level = 14, qLevel = 18, faction = "Shared",
                where = { Z.BARRENS, 63.1, 37.6, "Crane Operator Bigglefuzz" },
                todo = "Crane Operator Bigglefuzz in Ratchet wants you to retrieve the bottle of 99-Year-Old Port from Mad Magglish who is hiding in the Wailing Caverns.",
            },
            {
                id = 962, title = "Serpentbloom", level = 14, qLevel = 18, faction = "Horde",
                where = { Z.THUNDERBLUFF, 22.8, 20.9, "Apothecary Zamah" },
                todo = "Apothecary Zamah in Thunder Bluff wants you to collect 10 Serpentbloom.",
            },
            {
                id = 1491, title = "Smart Drinks", level = 13, qLevel = 18, faction = "Shared", pre = { 865 },
                where = { Z.BARRENS, 62.4, 37.6, "Mebok Mizzyrix" },
                preSteps = {
                    {
                        id = 865, title = "Raptor Horns", level = 13,
                        where = { Z.BARRENS, 62.4, 37.6, "Mebok Mizzyrix" },
                        todo = "Gather 5 Intact Raptor Horns from Sunscale Scytheclaws, and bring them to Mebok Mizzyrix in Ratchet.",
                    },
                },
                todo = "Bring 6 portions of Wailing Essence to Mebok Mizzyrix in Ratchet.",
            },
            {
                id = 1487, title = "Deviate Eradication", level = 15, qLevel = 21, faction = "Shared",
                where = { Z.BARRENS, 46.0, 35.7, "Ebru" },
                todo = "Ebru in the Wailing Caverns wants you to kill 7 Deviate Ravagers, 7 Deviate Vipers, 7 Deviate Shamblers and 7 Deviate Dreadfangs.",
            },
            {
                id = 914, title = "Leaders of the Fang", level = 11, qLevel = 22, faction = "Horde", pre = { 1490 },
                where = { Z.THUNDERBLUFF, 75.7, 31.6, "Nara Wildmane" },
                todo = "Bring the Gems of Cobrahn, Anacondra, Pythas and Serpentis to Nara Wildmane in Thunder Bluff.",
            },
            {
                id = 6981, title = "The Glowing Shard", level = 15, qLevel = 26, faction = "Shared", inside = true, dropStarter = true,
                where = { Z.DG_WC, nil, nil, "Drop: Glowing Shard (Mutanus the Devourer)", "Inside dungeon" },
                turnin = { Z.BARRENS, 48.2, 32.8, "Falla Sagewind" },
                todo = "Travel to Ratchet to find someone that can tell you more about the glowing shard. Then, deliver the shard as you are directed.",
            },
        },
    },
    {
        key = "lordaeron",
        name = "Ruins of Lordaeron",
        levels = "18-24",
        minLevel = 18, maxLevel = 24,
        forever = true,
        where = { Z.UNDERCITY, 72.4, 11.4, "Ruins of Lordaeron dungeon entrance", "Courtyard" },
        quests = {
            {
                id = 95250, title = "Abominable Creatures", level = 15, qLevel = 21, faction = "Alliance", inside = true,
                where = { Z.DG_LORDAERON, nil, nil, "Inside Ruins of Lordaeron", "Inside dungeon" },
                todo = "Collect the Head of the Baron in the Ruins of Lordaeron and bring it back to Captain Truman.",
            },
            {
                id = 97288, title = "Unending Torment", level = 15, qLevel = 21, faction = "Horde", inside = true, dropStarter = true,
                where = { Z.DG_LORDAERON, nil, nil, "Drop: Abominable Head (The Baron)", "Inside dungeon" },
                turnin = { Z.UNDERCITY, 48.8, 69.3, "Master Apothecary Faranell" },
                todo = "Deliver the Abominable Head to Master Apothecary Faranell within the Undercity.",
            },
            {
                id = 97289, title = "Unending Torment", level = 15, qLevel = 21, faction = "Horde", pre = { 97288 },
                where = { Z.UNDERCITY, 48.8, 69.3, "Master Apothecary Faranell" },
                turnin = { Z.UNDERCITY, 45.9, 61.7, "Unfinished Abomination" },
                todo = "Bring the Head of the Baron to the body of Othmar in the Undercity.",
            },
            {
                id = 97291, title = "Unending Torment", level = 15, qLevel = 21, faction = "Horde", pre = { 97290 },
                where = { Z.UNDERCITY, 48.8, 69.3, "Master Apothecary Faranell" },
                preSteps = {
                    {
                        id = 97290, title = "Unending Torment", level = 15, pre = { 97289 },
                        where = { Z.UNDERCITY, 45.9, 61.7, "Unfinished Abomination" },
                        turnin = { Z.UNDERCITY, 48.8, 69.3, "Master Apothecary Faranell" },
                        todo = "Report your findings to Master Apothecary Faranell in Undercity.",
                    },
                },
                todo = "Collect a Toxic Skullcap from Tawny Grisette in the Trade Quarter, Blisterweed near the Herbalism Trainer, and Essence of Agony from the poison vendor in the Rogues' Quarter for Master Apothecary Faranell in Undercity.",
            },
            {
                id = 97292, title = "Unending Torment", level = 15, qLevel = 21, faction = "Horde", pre = { 97291 },
                where = { Z.UNDERCITY, 48.8, 69.3, "Master Apothecary Faranell" },
                todo = "Inject the Hissing Serum into the system above Othmar's body for Master Apothecary Faranell.",
            },
            {
                id = 92401, title = "A Frightened Request", level = 15, qLevel = 22, faction = "Horde",
                where = { Z.SILVERPINE, 44.5, 43.0, "Tabitha Heartweaver" },
                todo = "Investigate the disappearance of Edward Heartweaver in the Ruins of Lordaeron.",
            },
            {
                id = 92415, title = "Remember That I Love You", level = 15, qLevel = 22, faction = "Alliance", inside = true, dropStarter = true,
                where = { Z.DG_LORDAERON, nil, nil, "Drop: Blood-Stained Parchment", "Inside dungeon" },
                turnin = { Z.STORMWIND, 56.3, 54.0, "Orphan Matron Nightingale" },
                todo = "Bring the Blood-Stained Letter to Orphan Matron Nightingale in Stormwind City.",
            },
            {
                id = 92421, title = "Light's Justice", level = 15, qLevel = 22, faction = "Horde",
                where = { Z.UNDERCITY, 58.1, 89.5, "Morbin Lightbane" },
                todo = "Collect 25 Intact Limbs within The Ruins of Lordaeron for Morbin Lightbane in the Undercity.",
            },
            {
                id = 92422, title = "The Wrath of Rath'mael", level = 15, qLevel = 22, faction = "Horde", pre = { 99156 },
                where = { Z.TIRISFAL, 65.2, 60.2, "Deathguard Kristof" },
                preSteps = {
                    {
                        id = 356, title = "Rear Guard Patrol", level = 6,
                        where = { Z.TIRISFAL, 65.5, 60.2, "Deathguard Linnea" },
                        todo = "Kill 8 Bleeding Horrors and 8 Wandering Spirits, then report back to Linnea at her camp.",
                    },
                    {
                        id = 99156, title = "Rear Guard Patrol", level = 6,
                        where = { Z.TIRISFAL, 65.5, 60.2, "Deathguard Linnea" },
                        todo = "Bring Riptear's Heart to Deathguard Linnea.",
                    },
                },
                todo = "Kill Rath'mael in the Ruins of Lordaeron for Deathguard Kristof in Brill.",
            },
            {
                id = 95189, title = "Crest of Lordaeron", level = 15, qLevel = 22, faction = "Alliance", inside = true, dropStarter = true,
                where = { Z.DG_LORDAERON, nil, nil, "Find: Crest of Lordaeron", "Inside dungeon" },
                turnin = { Z.STORMWIND, 68.0, 28.9, "Lady Dena Kennedy" },
                todo = "Return the Crest of Lordaeron to Lady Dena Kennedy in Stormwind City.",
            },
            {
                id = 95195, title = "Bloodied Insignia", level = 15, qLevel = 22, faction = "Alliance", inside = true, dropStarter = true,
                where = { Z.DG_LORDAERON, nil, nil, "Drop: Bloodied Insignia", "Inside dungeon" },
                turnin = { Z.STORMWIND, 69.2, 82.7, "General Marcus Jonathan" },
                todo = "Collect 10 Bloodied Insignias and take them to General Marcus Jonathan in Stormwind City.",
            },
            {
                id = 95204, title = "Crest of Lordaeron", level = 15, qLevel = 22, faction = "Horde", inside = true, dropStarter = true,
                where = { Z.DG_LORDAERON, nil, nil, "Find: Crest of Lordaeron", "Inside dungeon" },
                turnin = { Z.UNDERCITY, 73.1, 32.9, "Oran Snakewrithe" },
                todo = "Bring the Crest of Lordaeron to Oran Snakewrithe in Undercity.",
            },
            {
                id = 95216, title = "The New Plague", level = 15, qLevel = 22, faction = "Horde", pre = { 451 },
                where = { Z.UNDERCITY, 46.3, 71.9, "Theodore Griffs" },
                preSteps = {
                    {
                        id = 447, title = "A Recipe For Death", level = 9,
                        where = { Z.SILVERPINE, 42.8, 40.9, "Apothecary Renferrel" },
                        turnin = { Z.UNDERCITY, 48.8, 69.3, "Master Apothecary Faranell" },
                        todo = "Collect 6 Grizzled Bear Hearts and 6 samples of Skittering Blood and deliver them to Master Apothecary Faranell in the Undercity.",
                    },
                    {
                        id = 450, title = "A Recipe For Death", level = 9,
                        where = { Z.UNDERCITY, 48.8, 69.3, "Master Apothecary Faranell" },
                        turnin = { Z.SILVERPINE, 42.8, 40.9, "Apothecary Renferrel" },
                        todo = "Retrieve Apothecary Berard's journal from Pyrewood Village and take it to Apothecary Renferrel at the Sepulcher.",
                    },
                    {
                        id = 451, title = "A Recipe For Death", level = 9,
                        where = { Z.SILVERPINE, 42.8, 40.9, "Apothecary Renferrel" },
                        turnin = { Z.UNDERCITY, 48.8, 69.3, "Master Apothecary Faranell" },
                        todo = "Bring 6 samples of Lake Creeper Moss, 6 samples of Lake Skulker Moss and a Hardened Tumor to Master Apothecary Faranell in the Undercity.",
                    },
                },
                todo = "Collect the Highly Toxic Strain from Witherfang in Ruins of Lordaeron for Theodore Griffs in Undercity.",
            },
        },
    },
    {
        key = "sfk",
        name = "Shadowfang Keep",
        levels = "22-28",
        minLevel = 22, maxLevel = 28,
        where = { Z.SILVERPINE, 44.8, 67.8, "Shadowfang Keep gate (Pyrewood Village)", "Pyrewood Village" },
        quests = {
            {
                id = 1098, title = "Deathstalkers in Shadowfang", level = 18, qLevel = 25, faction = "Horde",
                where = { Z.SILVERPINE, 43.4, 40.9, "High Executor Hadrec" },
                turnin = { Z.DG_SFK, nil, nil, "Deathstalker Vincent", "Inside dungeon" },
                todo = "Find the Deathstalker Adamant and Deathstalker Vincent.",
            },
            {
                id = 1013, title = "The Book of Ur", level = 16, qLevel = 26, faction = "Horde",
                where = { Z.UNDERCITY, 53.7, 54.5, "Keeper Bel'dugur" },
                todo = "Bring the Book of Ur to Keeper Bel'dugur at the Apothecarium in the Undercity.",
            },
            {
                id = 1014, title = "Arugal Must Die", level = 18, qLevel = 27, faction = "Horde",
                where = { Z.SILVERPINE, 44.2, 39.8, "Dalar Dawnweaver" },
                todo = "Kill Arugal and bring his head to Dalar Dawnweaver at the Sepulcher.",
            },
        },
    },
    {
        key = "stockade",
        name = "The Stockade",
        levels = "22-30",
        minLevel = 22, maxLevel = 30,
        where = { Z.STORMWIND, 52.4, 70.0, "The Stockade entrance (Mage Quarter canal)", "The Canals" },
        quests = {
            {
                id = 386, title = "What Comes Around...", level = 22, qLevel = 25, faction = "Alliance",
                where = { Z.REDRIDGE, 21.2, 46.6, "Guard Berton" },
                todo = "Bring the head of Targorr the Dread to Guard Berton in Lakeshire.",
            },
            {
                id = 377, title = "Crime and Punishment", level = 22, qLevel = 26, faction = "Alliance",
                where = { Z.DUSKWOOD, 71.9, 47.8, "Councilman Millstipe" },
                todo = "Councilman Millstipe of Darkshire wants you to bring him the hand of Dextren Ward.",
            },
            {
                id = 387, title = "Quell the Uprising", level = 22, qLevel = 26, faction = "Alliance",
                where = { Z.STORMWIND, 51.5, 69.4, "Warden Thelwater" },
                todo = "Warden Thelwater of Stormwind wants you to kill 10 Defias Prisoners, 8 Defias Convicts, and 8 Defias Insurgents in The Stockade.",
            },
            {
                id = 388, title = "The Color of Blood", level = 22, qLevel = 26, faction = "Alliance",
                where = { Z.STORMWIND, 76.4, 63.7, "Nikova Raskol" },
                todo = "Nikova Raskol of Stormwind wants you to collect 10 Red Wool Bandanas.",
            },
            {
                id = 378, title = "The Fury Runs Deep", level = 22, qLevel = 27, faction = "Alliance", pre = { 303 },
                where = { Z.WETLANDS, 49.7, 18.2, "Motley Garmason" },
                preSteps = {
                    {
                        id = 303, title = "The Dark Iron War", level = 22,
                        where = { Z.WETLANDS, 49.7, 18.2, "Motley Garmason" },
                        todo = "Motley Garmason at Dun Modr wants you to kill 15 Dark Iron Dwarves, 5 Dark Iron Tunnelers, 5 Dark Iron Saboteurs and 5 Dark Iron Demolitionists.",
                    },
                },
                todo = "Motley Garmason wants Kam Deepfury's head brought to him at Dun Modr.",
            },
            {
                id = 391, title = "The Stockade Riots", level = 16, qLevel = 29, faction = "Alliance", pre = { 389 },
                where = { Z.STORMWIND, 51.5, 69.4, "Warden Thelwater" },
                preSteps = {
                    {
                        id = 373, title = "The Unsent Letter", level = 16, inside = true,
                        where = { Z.DG_DEADMINES, nil, nil, "Drop: An Unsent Letter (Edwin VanCleef)", "Inside The Deadmines" },
                        turnin = { Z.STORMWIND, 57.7, 47.9, "Baros Alexston" },
                        todo = "Deliver the Letter to the City Architect to Baros Alexston in Stormwind.",
                    },
                    {
                        id = 389, title = "Bazil Thredd", level = 16,
                        where = { Z.STORMWIND, 57.7, 47.9, "Baros Alexston" },
                        turnin = { Z.STORMWIND, 51.5, 69.4, "Warden Thelwater" },
                        todo = "Speak with Warden Thelwater in the Stockade.",
                    },
                },
                todo = "Kill Bazil Thredd and bring his head back to Warden Thelwater at the Stockade.",
            },
        },
    },
    {
        key = "bfd",
        name = "Blackfathom Deeps",
        levels = "23-32",
        minLevel = 23, maxLevel = 32,
        where = { Z.ASHENVALE, 14.5, 14.2, "Blackfathom Deeps ruins entrance (Zoram Strand)", "Zoram Strand" },
        quests = {
            {
                id = 6562, title = "Trouble in the Deeps", level = 17, qLevel = 22, faction = "Horde",
                where = { Z.STONETALON, 47.4, 64.2, "Tsunaman" },
                turnin = { Z.ASHENVALE, 11.6, 34.3, "Je'neu Sancrea" },
                todo = "Speak to Je'neu Sancrea in Ashenvale.",
            },
            {
                id = 6563, title = "The Essence of Aku'Mai", level = 17, qLevel = 22, faction = "Horde",
                where = { Z.ASHENVALE, 11.6, 34.3, "Je'neu Sancrea" },
                todo = "Bring 20 Sapphires of Aku'Mai to Je'neu Sancrea in Ashenvale.",
            },
            {
                id = 6564, title = "Allegiance to the Old Gods", level = 17, qLevel = 22, faction = "Horde", dropStarter = true,
                where = { Z.ASHENVALE, 13.6, 12.1, "Drop: Damp Note (Blackfathom Tide Priestess)" },
                turnin = { Z.ASHENVALE, 11.6, 34.3, "Je'neu Sancrea" },
                todo = "Bring the Damp Note to Je'neu Sancrea in Ashenvale.",
            },
            {
                id = 971, title = "Knowledge in the Deeps", level = 18, qLevel = 23, faction = "Alliance",
                where = { Z.IRONFORGE, 50.8, 5.6, "Gerrig Bonegrip" },
                todo = "Bring the Lorgalis Manuscript to Gerrig Bonegrip in the Forlorn Cavern in Ironforge.",
            },
            {
                id = 1198, title = "In Search of Thaelrid", level = 18, qLevel = 24, faction = "Alliance",
                where = { Z.DARNASSUS, 55.4, 25.0, "Dawnwatcher Shaedlass" },
                turnin = { Z.DG_BFD, nil, nil, "Argent Guard Thaelrid", "Inside dungeon" },
                todo = "Seek out Argent Guard Thaelrid in Blackfathom Deeps.",
            },
            {
                id = 1275, title = "Researching the Corruption", level = 18, qLevel = 24, faction = "Alliance",
                where = { Z.DARKSHORE, 38.3, 43.0, "Gershala Nightwhisper" },
                todo = "Gershala Nightwhisper in Auberdine wants 8 Corrupt Brain stems.",
            },
            {
                id = 1199, title = "Twilight Falls", level = 20, qLevel = 25, faction = "Alliance",
                where = { Z.DARNASSUS, 55.2, 24.0, "Argent Guard Manados" },
                todo = "Bring 10 Twilight Pendants to Argent Guard Manados in Darnassus.",
            },
            {
                id = 6565, title = "Allegiance to the Old Gods", level = 17, qLevel = 26, faction = "Horde", pre = { 6564 },
                where = { Z.ASHENVALE, 11.6, 34.3, "Je'neu Sancrea" },
                todo = "Kill Lorgus Jett in Blackfathom Deeps and then return to Je'neu Sancrea in Ashenvale.",
            },
            {
                id = 1200, title = "Blackfathom Villainy", level = 18, qLevel = 27, faction = "Alliance", inside = true,
                where = { Z.DG_BFD, nil, nil, "Argent Guard Thaelrid", "Inside dungeon" },
                turnin = { Z.DARNASSUS, 56.2, 24.4, "Dawnwatcher Selgorm" },
                todo = "Bring the head of Twilight Lord Kelris to Dawnwatcher Selgorm in Darnassus.",
            },
            {
                id = 6561, title = "Blackfathom Villainy", level = 18, qLevel = 27, faction = "Horde", inside = true,
                where = { Z.DG_BFD, nil, nil, "Argent Guard Thaelrid", "Inside dungeon" },
                turnin = { Z.THUNDERBLUFF, 71.1, 34.2, "Bashana Runetotem" },
                todo = "Bring the head of Twilight Lord Kelris to Bashana Runetotem in Thunder Bluff.",
            },
            {
                id = 6921, title = "Amongst the Ruins", level = 21, qLevel = 27, faction = "Horde",
                where = { Z.ASHENVALE, 11.6, 34.3, "Je'neu Sancrea" },
                todo = "Bring the Fathom Core to Je'neu Sancrea at Zoram'gar Outpost, Ashenvale.",
            },
            {
                id = 6922, title = "Baron Aquanis", level = 21, qLevel = 30, faction = "Horde", inside = true, dropStarter = true,
                where = { Z.DG_BFD, nil, nil, "Drop: Strange Water Globe (Baron Aquanis)", "Inside dungeon" },
                turnin = { Z.ASHENVALE, 11.6, 34.3, "Je'neu Sancrea" },
                todo = "Bring the Strange Water Globe to Je'neu Sancrea at Zoram'gar Outpost, Ashenvale.",
            },
        },
    },
    {
        key = "wetlands",
        name = "Excavation Site: Wetlands",
        levels = "24-32",
        minLevel = 24, maxLevel = 32,
        forever = true,
        where = { Z.WETLANDS, 47.8, 56.2, "Wetlands Excavation Site dungeon entrance", "Whelgar's Excavation" },
        quests = {
            {
                id = 98815, title = "Highland Hides", level = 24, qLevel = 28, faction = "Alliance", pre = { 484 },
                where = { Z.WETLANDS, 8.6, 55.7, "James Halloran" },
                preSteps = {
                    {
                        id = 484, title = "Young Crocolisk Skins", level = 18,
                        where = { Z.WETLANDS, 8.6, 55.7, "James Halloran" },
                        todo = "Obtain 6 Young Crocolisk Skins for James Halloran in Menethil Harbor.",
                    },
                },
                todo = "Return 4 Thicket Raptor Hides to James Halloran, the tanner, in Menethil Harbor.",
            },
            {
                id = 95646, title = "Horrors in the Highland", level = 24, qLevel = 31, faction = "Alliance", pre = { 275 },
                where = { Z.WETLANDS, 56.4, 40.4, "Rethiel the Greenwarden" },
                preSteps = {
                    {
                        id = 276, title = "Tramping Paws", level = 20,
                        where = { Z.WETLANDS, 56.4, 40.4, "Rethiel the Greenwarden" },
                        todo = "Kill 15 Mosshide Gnolls and 10 Mosshide Mongrels, then return to Rethiel the Greenwarden in the Wetlands.",
                    },
                    {
                        id = 277, title = "Fire Taboo", level = 20,
                        where = { Z.WETLANDS, 56.4, 40.4, "Rethiel the Greenwarden" },
                        todo = "Bring Rethiel the Greenwarden 9 Crude Flints.",
                    },
                    {
                        id = 275, title = "Blisters on the Land", level = 20,
                        where = { Z.WETLANDS, 56.4, 40.4, "Rethiel the Greenwarden" },
                        todo = "Kill 12 Fen Creepers, then return to Rethiel the Greenwarden in the Wetlands.",
                    },
                },
                todo = "Kill a Highland Horror within Excavation Sites and bring its root core to Rethiel the Greenwarden in the Wetlands.",
            },
            {
                id = 95647, title = "Lost in the Thicket Things", level = 24, qLevel = 31, faction = "Alliance",
                where = { Z.WETLANDS, 11.9, 58.8, "Caitlin Grassman" },
                turnin = { Z.DG_WETLANDS, nil, nil, "Ardin Grassman", "Inside dungeon" },
                todo = "Find Ardin Grassman in the Excavation Sites.",
            },
            {
                id = 95663, title = "Dragonmaw Rumors", level = 24, qLevel = 31, faction = "Horde",
                where = { Z.ARATHI, 74.5, 35.6, "Zaruk" },
                turnin = { Z.WETLANDS, 51.5, 59.3, "Deathstalker Agent" },
                todo = "Travel to the Wetlands and meet the Deathstalker Agent in the hills above the Dragonmaw camp.",
            },
            {
                id = 95664, title = "Elder Knowledge", level = 24, qLevel = 31, faction = "Horde", inside = true, dropStarter = true,
                where = { Z.DG_WETLANDS, nil, nil, "Drop: Titan Relic (Relic Guardian)", "Inside dungeon" },
                turnin = { Z.THUNDERBLUFF, 71.1, 34.2, "Bashana Runetotem" },
                todo = "Take the Titan Relic to the Elder Rise in Thunder Bluff and look for someone who can tell you more about it.",
            },
            {
                id = 95682, title = "Open the Maw", level = 24, qLevel = 31, faction = "Horde", pre = { 95663 },
                where = { Z.WETLANDS, 51.5, 59.3, "Deathstalker Agent" },
                todo = "Slay the Dragonmaw forces within the Excavation Site and return to the Deathstalker Agent outside with anything you recover.",
            },
            {
                id = 95697, title = "Changing Tastes", level = 24, qLevel = 31, faction = "Horde",
                where = { Z.ORGRIMMAR, 57.2, 53.3, "Borstan" },
                todo = "Enter the Excavation Sites in the Wetlands and bring back Thicket Raptor Meat.",
            },
            {
                id = 95737, title = "Seeking Caitlin", level = 24, qLevel = 31, faction = "Alliance",
                where = { Z.ASHENVALE, 35.0, 48.5, "Llana" },
                turnin = { Z.WETLANDS, 11.9, 58.8, "Caitlin Grassman" },
                todo = "Speak with Caitlin Grassman in Menethil Harbor.",
            },
            {
                id = 95772, title = "Songblade Search", level = 24, qLevel = 31, faction = "Alliance",
                where = { Z.REDRIDGE, 25.8, 46.4, "Dorin Songblade" },
                turnin = { Z.DG_WETLANDS, nil, nil, "Daewyn Songblade", "Inside dungeon" },
                todo = "Look for Dorin Songblade's brother, Daewyn, in Whelgar's Excavation Site.",
            },
            {
                id = 95795, title = "Fallen in the Fen", level = 24, qLevel = 31, faction = "Alliance", inside = true, pre = { 95772 },
                where = { Z.DG_WETLANDS, nil, nil, "Daewyn Songblade", "Inside dungeon" },
                turnin = { Z.REDRIDGE, 25.8, 46.4, "Dorin Songblade" },
                todo = "Return to Dorin Songblade.",
            },
            {
                id = 95809, title = "Heartwoven", level = 24, qLevel = 31, faction = "Alliance", inside = true, pre = { 95647 },
                where = { Z.DG_WETLANDS, nil, nil, "Ardin Grassman", "Inside dungeon" },
                turnin = { Z.WETLANDS, 11.9, 58.8, "Caitlin Grassman" },
                todo = "Return to Caitlin Grassman in Menethil Harbor.",
            },
            {
                id = 95810, title = "Lost Relic Carry", level = 24, qLevel = 31, faction = "Alliance", inside = true, dropStarter = true,
                where = { Z.DG_WETLANDS, nil, nil, "Drop: Titan Relic (Relic Guardian)", "Inside dungeon" },
                turnin = { Z.WETLANDS, 38.8, 52.4, "Prospector Whelgar" },
                todo = "Bring the Titan Relic to Prospector Whelgar in the Wetlands excavation site.",
            },
            {
                id = 98823, title = "Earthen Echo", level = 24, qLevel = 31, faction = "Horde", pre = { 95664 },
                where = { Z.THUNDERBLUFF, 71.1, 34.2, "Bashana Runetotem" },
                turnin = { Z.MULGORE, 33.4, 22.6, "Muln Earthfury" },
                todo = "Bring the Titan Relic to Muln Earthfury at the Skywatcher Plateau in northwest Mulgore.",
            },
            {
                id = 98824, title = "Prehistoric Prism", level = 24, qLevel = 31, faction = "Alliance", pre = { 95810 },
                where = { Z.WETLANDS, 38.8, 52.4, "Prospector Whelgar" },
                turnin = { Z.IRONFORGE, 69.9, 18.6, "High Explorer Magellas" },
                todo = "Bring the Titan Relic to High Explorer Magellas in Ironforge's Hall of Explorers.",
            },
        },
    },
    {
        key = "gnomer",
        name = "Gnomeregan",
        levels = "28-36",
        minLevel = 28, maxLevel = 36,
        where = { Z.DUNMOROGH, 24.3, 39.8, "Gnomeregan front gate (west Dun Morogh)", "New Tinkertown" },
        quests = {
            {
                id = 2922, title = "Save Techbot's Brain!", level = 20, qLevel = 26, faction = "Alliance",
                where = { Z.IRONFORGE, 69.5, 50.3, "Tinkmaster Overspark" },
                todo = "Bring Techbot's Memory Core to Tinkmaster Overspark in Ironforge.",
            },
            {
                id = 2923, title = "Tinkmaster Overspark", level = 20, qLevel = 26, faction = "Alliance",
                where = { Z.STORMWIND, 51.0, 48.4, "Brother Sarno" },
                turnin = { Z.IRONFORGE, 69.5, 50.3, "Tinkmaster Overspark" },
                todo = "Speak with Tinkmaster Overspark in Ironforge.",
            },
            {
                id = 2926, title = "Gnogaine", level = 20, qLevel = 27, faction = "Alliance",
                where = { Z.DUNMOROGH, 45.9, 49.4, "Ozzie Togglevolt", "Kharanos" },
                todo = "Use the Empty Leaden Collection Phial on Irradiated Invaders or Irradiated Pillagers to collect radioactive fallout. Once it is full, take it back to Ozzie Togglevolt in Kharanos.",
            },
            {
                id = 2927, title = "The Day After", level = 20, qLevel = 27, faction = "Alliance",
                where = { Z.IRONFORGE, 69.2, 50.5, "Gnoarn" },
                todo = "Speak with Ozzie Togglevolt in Kharanos.",
            },
            {
                id = 2931, title = "Castpipe's Task", level = 25, qLevel = 28, faction = "Alliance",
                where = { Z.STONETALON, 59.5, 67.2, "Gaxim Rustfizzle" },
                turnin = { Z.IRONFORGE, 69.8, 48.1, "Master Mechanic Castpipe" },
                todo = "Speak with Master Mechanic Castpipe in Ironforge.",
            },
            {
                id = 2904, title = "A Fine Mess", level = 24, qLevel = 30, faction = "Shared", inside = true,
                where = { Z.DG_GNOMER, nil, nil, "Kernobee", "Inside dungeon" },
                turnin = { Z.STV, 27.6, 77.5, "Scooty" },
                todo = "Escort Kernobee to the Clockwerk Run exit and then report to Scooty in Booty Bay.",
            },
            {
                id = 2924, title = "Essential Artificials", level = 24, qLevel = 30, faction = "Alliance",
                where = { Z.IRONFORGE, 67.9, 46.1, "Klockmort Spannerspan" },
                todo = "Bring 12 Essential Artificials to Klockmort Spannerspan in Ironforge.",
            },
            {
                id = 2925, title = "Klockmort's Essentials", level = 24, qLevel = 30, faction = "Alliance",
                where = { Z.DARNASSUS, 59.5, 45.4, "Mathiel" },
                turnin = { Z.IRONFORGE, 67.9, 46.1, "Klockmort Spannerspan" },
                todo = "Speak with Klockmort Spannerspan in Ironforge.",
            },
            {
                id = 2928, title = "Gyrodrillmatic Excavationators", level = 20, qLevel = 30, faction = "Alliance",
                where = { Z.STORMWIND, 62.6, 34.1, "Shoni the Shilent" },
                todo = "Bring twenty-four Robo-mechanical Guts to Shoni in Stormwind.",
            },
            {
                id = 2930, title = "Data Rescue", level = 25, qLevel = 30, faction = "Alliance",
                where = { Z.IRONFORGE, 69.8, 48.1, "Master Mechanic Castpipe" },
                todo = "Bring a Prismatic Punch Card to Master Mechanic Castpipe in Ironforge.",
            },
            {
                id = 2962, title = "The Only Cure is More Green Glow", level = 20, qLevel = 30, faction = "Alliance", pre = { 2926 },
                where = { Z.DUNMOROGH, 45.9, 49.4, "Ozzie Togglevolt", "Kharanos" },
                todo = "Travel to Gnomeregan and bring back High Potency Radioactive Fallout. Be warned, the fallout is unstable and will collapse rather quickly. Ozzie will also require your Heavy Leaden Collection Phial when the task is co...",
            },
            {
                id = 4601, title = "The Sparklematic 5200!", level = 25, qLevel = 30, faction = "Shared", inside = true,
                where = { Z.DG_GNOMER, nil, nil, "The Sparklematic 5200", "Inside dungeon" },
                todo = "Insert a Grime-Encrusted Item into the Sparklematic 5200, and be sure to have three silver coins to start the machine.",
            },
            {
                id = 4602, title = "The Sparklematic 5200!", level = 25, qLevel = 30, faction = "Shared", inside = true,
                where = { Z.DG_GNOMER, nil, nil, "The Sparklematic 5200", "Inside dungeon" },
                todo = "Insert a Grime-Encrusted Item into the Sparklematic 5200, and be sure to have three silver coins to start the machine.",
            },
            {
                id = 4603, title = "More Sparklematic Action", level = 25, qLevel = 30, faction = "Shared", inside = true,
                where = { Z.DG_GNOMER, nil, nil, "The Sparklematic 5200", "Inside dungeon" },
                todo = "Complete More Sparklematic Action in Gnomeregan.",
            },
            {
                id = 4604, title = "More Sparklematic Action", level = 25, qLevel = 30, faction = "Shared", inside = true,
                where = { Z.DG_GNOMER, nil, nil, "The Sparklematic 5200", "Inside dungeon" },
                todo = "Complete More Sparklematic Action in Gnomeregan.",
            },
            {
                id = 4605, title = "The Sparklematic 5200!", level = 25, qLevel = 30, faction = "Shared", inside = true,
                where = { Z.DG_GNOMER, nil, nil, "The Sparklematic 5200", "Inside dungeon" },
                todo = "Complete The Sparklematic 5200! in Gnomeregan.",
            },
            {
                id = 4606, title = "The Sparklematic 5200!", level = 25, qLevel = 30, faction = "Shared", inside = true,
                where = { Z.DG_GNOMER, nil, nil, "The Sparklematic 5200", "Inside dungeon" },
                todo = "Complete The Sparklematic 5200! in Gnomeregan.",
            },
            {
                id = 2945, title = "Grime-Encrusted Ring", level = 28, qLevel = 34, faction = "Shared", inside = true, dropStarter = true,
                where = { Z.DG_GNOMER, nil, nil, "Drop: Grime-Encrusted Ring (Dark Iron Agent)", "Inside dungeon" },
                turnin = { Z.DG_GNOMER, nil, nil, "The Sparklematic 5200", "Inside dungeon" },
                todo = "Figure out a way to remove the grime from the Grime-Encrusted Ring.",
            },
            {
                id = 2947, title = "Return of the Ring", level = 28, qLevel = 34, faction = "Alliance", inside = true, pre = { 2945 },
                where = { Z.DG_GNOMER, nil, nil, "The Sparklematic 5200", "Inside dungeon" },
                turnin = { Z.IRONFORGE, 36.4, 3.6, "Talvash del Kissel" },
                todo = "You may either keep the ring, or you may find the person responsible for the imprint and engravings on the inside of the band.",
            },
            {
                id = 2949, title = "Return of the Ring", level = 28, qLevel = 34, faction = "Horde", inside = true, pre = { 2945 },
                where = { Z.DG_GNOMER, nil, nil, "The Sparklematic 5200", "Inside dungeon" },
                turnin = { Z.ORGRIMMAR, 76.0, 25.4, "Nogg" },
                todo = "You may either keep the ring, or you may find the person responsible for the imprint and engravings on the inside of the band.",
            },
            {
                id = 2841, title = "Rig Wars", level = 25, qLevel = 35, faction = "Horde",
                where = { Z.ORGRIMMAR, 76.0, 25.4, "Nogg" },
                todo = "Retrieve the Rig Blueprints and Thermaplugg's Safe Combination from Gnomeregan and bring them to Nogg in Orgrimmar.",
            },
            {
                id = 2842, title = "Chief Engineer Scooty", level = 20, qLevel = 35, faction = "Horde",
                where = { Z.ORGRIMMAR, 75.5, 25.4, "Sovik" },
                turnin = { Z.STV, 27.6, 77.5, "Scooty" },
                todo = "Speak with Scooty in Booty Bay.",
            },
            {
                id = 2843, title = "Gnomer-gooooone!", level = 20, qLevel = 35, faction = "Horde", pre = { 2842 },
                where = { Z.STV, 27.6, 77.5, "Scooty" },
                todo = "Wait for Scooty to calibrate the Goblin Transponder.",
            },
            {
                id = 2929, title = "The Grand Betrayal", level = 25, qLevel = 35, faction = "Alliance",
                where = { Z.IRONFORGE, 68.8, 49.0, "High Tinker Mekkatorque" },
                todo = "Venture to Gnomeregan and kill Mekgineer Thermaplugg. Return to High Tinker Mekkatorque when the task is complete.",
            },
            {
                id = 80324, title = "The Mad King", level = 40, qLevel = 40, faction = "Alliance", inside = true,
                where = { Z.DG_GNOMER, nil, nil, "Inside Gnomeregan", "Inside dungeon" },
                turnin = { Z.IRONFORGE, 68.8, 49.0, "High Tinker Mekkatorque" },
                todo = "Bring Thermaplugg's Engineering Notes to High Tinker Mekkatorque at Tinker Town in Ironforge.",
            },
            {
                id = 80325, title = "The Mad King", level = 40, qLevel = 40, faction = "Horde", inside = true,
                where = { Z.DG_GNOMER, nil, nil, "Inside Gnomeregan", "Inside dungeon" },
                turnin = { Z.ORGRIMMAR, 76.0, 25.4, "Nogg" },
                todo = "Bring Thermaplugg's Engineering Notes to Nogg at the Valley of Honor in Orgrimmar.",
            },
        },
    },
    {
        key = "rfk",
        name = "Razorfen Kraul",
        levels = "29-38",
        minLevel = 29, maxLevel = 38,
        where = { Z.BARRENS, 42.9, 90.2, "Razorfen Kraul briar gate (south Barrens)", "Southern Barrens" },
        quests = {
            {
                id = 1221, title = "Blueleaf Tubers", level = 20, qLevel = 26, faction = "Shared",
                where = { Z.BARRENS, 62.4, 37.6, "Mebok Mizzyrix" },
                todo = "Grab a Crate with Holes. Grab a Snufflenose Command Stick. Grab and read the Snufflenose Owner's Manual. In Razorfen Kraul, use the Crate with Holes to summon a Snufflenose Gopher, and use the Command Stick on the gop...",
            },
            {
                id = 1142, title = "Mortality Wanes", level = 25, qLevel = 30, faction = "Alliance", inside = true,
                where = { Z.DG_RFK, nil, nil, "Heralath Fallowbrook", "Inside dungeon" },
                turnin = { Z.DARNASSUS, 69.5, 67.8, "Treshala Fallowbrook" },
                todo = "Find and return Treshala's Pendant to Treshala Fallowbrook in Darnassus.",
            },
            {
                id = 1144, title = "Willix the Importer", level = 23, qLevel = 30, faction = "Shared", inside = true,
                where = { Z.DG_RFK, nil, nil, "Willix the Importer", "Inside dungeon" },
                todo = "Escort Willix the Importer out of Razorfen Kraul.",
            },
            {
                id = 1109, title = "Going, Going, Guano!", level = 30, qLevel = 33, faction = "Horde",
                where = { Z.UNDERCITY, 48.8, 69.3, "Master Apothecary Faranell" },
                todo = "Bring 1 pile of Kraul Guano to Master Apothecary Faranell in the Undercity.",
            },
            {
                id = 1101, title = "The Crone of the Kraul", level = 29, qLevel = 34, faction = "Alliance", pre = { 1100 },
                where = { Z.FERALAS, 89.6, 46.6, "Falfindel Waywarder" },
                preSteps = {
                    {
                        id = 1100, title = "Lonebrow's Journal", level = 29,
                        where = { Z.NEEDLES, 31.3, 28.1, "Find: Henrig Lonebrow's Journal" },
                        turnin = { Z.FERALAS, 89.6, 46.6, "Falfindel Waywarder" },
                        todo = "Read Henrig Lonebrow's Journal.",
                    },
                },
                todo = "Bring Razorflank's Medallion to Falfindel Waywarder in Thalanaar.",
            },
            {
                id = 1102, title = "A Vengeful Fate", level = 29, qLevel = 34, faction = "Horde",
                where = { Z.THUNDERBLUFF, 36.0, 59.9, "Auld Stonespire" },
                todo = "Bring Razorflank's Heart to Auld Stonespire in Thunder Bluff.",
            },
        },
    },
    {
        key = "dalaran",
        name = "City of Dalaran",
        levels = "28-35",
        minLevel = 28, maxLevel = 35,
        forever = true,
        where = { Z.ALTERAC, 8.5, 59.2, "City of Dalaran dungeon entrance", "Dalaran Crater" },
        quests = {
            {
                id = 92456, title = "A Green Sample", level = 24, qLevel = 33, faction = "Alliance",
                where = { Z.STORMWIND, 31.5, 62.6, "Shylamiir" },
                todo = "Collect a Fel Infused Blossom from the City of Dalaran for Shylamiir in Stormwind City.",
            },
            {
                id = 92457, title = "Starving Arcane", level = 24, qLevel = 33, faction = "Alliance", pre = { 92432 },
                where = { Z.SILVERPINE, 68.6, 45.1, "Image of Archmage Modera" },
                preSteps = {
                    {
                        id = 92432, title = "An Alarming Request", level = 30,
                        where = { Z.HILLSBRAD, 48.3, 60.0, "Emissary Jacques" },
                        turnin = { Z.SILVERPINE, 68.6, 45.1, "Image of Archmage Modera" },
                        todo = "Report to the Image of Archmage Modera near the City of Dalaran.",
                    },
                },
                todo = "Defeat 8 Seeking Remnants, 8 Saturated Remnants, and 8 Mana Echoes inside the City of Dalaran for Archmage Modera outside of Dalaran.",
            },
            {
                id = 92458, title = "Heart of Disruption", level = 24, qLevel = 33, faction = "Alliance", pre = { 92432 },
                where = { Z.SILVERPINE, 68.6, 45.1, "Image of Archmage Modera" },
                preSteps = {
                    {
                        id = 92432, title = "An Alarming Request", level = 30,
                        where = { Z.HILLSBRAD, 48.3, 60.0, "Emissary Jacques" },
                        turnin = { Z.SILVERPINE, 68.6, 45.1, "Image of Archmage Modera" },
                        todo = "Report to the Image of Archmage Modera near the City of Dalaran.",
                    },
                },
                todo = "Collect the Arcane Mote for the Image of Archmage Modera near the City of Dalaran.",
            },
            {
                id = 92489, title = "Power Overwhelming", level = 24, qLevel = 33, faction = "Alliance",
                where = { Z.STORMWIND, 48.7, 87.6, "High Sorcerer Andromath" },
                todo = "Slay the Mana Elemental in the City of Dalaran for High Sorcerer Andromath in Stormwind City.",
            },
            {
                id = 96984, title = "Heart of Disruption", level = 24, qLevel = 33, faction = "Horde", pre = { 92434 },
                where = { Z.SILVERPINE, 68.6, 45.1, "Image of Archmage Modera" },
                turnin = { Z.HILLSBRAD, 61.6, 20.9, "Magus Wordeen Voidglare" },
                preSteps = {
                    {
                        id = 544, title = "Prison Break In", level = 30,
                        where = { Z.HILLSBRAD, 61.6, 20.9, "Magus Wordeen Voidglare" },
                        todo = "Find the traitors and recover their artifacts, then return to me, <name>.",
                    },
                    {
                        id = 93680, title = "Key to the City", level = 30,
                        where = { Z.HILLSBRAD, 61.6, 20.9, "Magus Wordeen Voidglare" },
                        todo = "Acquire the Dalaran Sewer Key for Magus Wordeen Voidglare in Tarren Mill.",
                    },
                    {
                        id = 545, title = "Dalaran Patrols", level = 30,
                        where = { Z.HILLSBRAD, 61.6, 20.9, "Magus Wordeen Voidglare" },
                        todo = "Kill 6 Dalaran Summoners and 8 Elemental Slaves, then return to Magus Voidglare in Tarren Mill.",
                    },
                    {
                        id = 92434, title = "Blood in the Streets", level = 30,
                        where = { Z.HILLSBRAD, 61.6, 20.9, "Magus Wordeen Voidglare" },
                        turnin = { Z.SILVERPINE, 68.6, 45.1, "Image of Archmage Modera" },
                        todo = "Find a way into Dalaran along the Lordamere Lake.",
                    },
                },
                todo = "Collect the Arcane Mote in the City of Dalaran for Magus Wordeen Voidglare in Tarren Mill.",
            },
            {
                id = 96986, title = "The Grave Knight", level = 24, qLevel = 33, faction = "Horde",
                where = { Z.HILLSBRAD, 62.6, 20.6, "Melisara" },
                todo = "Defeat Atrexis the Grave Knight in the City of Dalaran for Melisara in Tarren Mill.",
            },
            {
                id = 96987, title = "Opportunistic Education", level = 24, qLevel = 33, faction = "Horde", inside = true,
                where = { Z.DG_DALARAN, nil, nil, "Rexxie Copperclutch", "Inside dungeon" },
                todo = "Collect the Founding of Dalaran from the City of Dalaran for Rexxie Copperclutch near the sewer entrance.",
            },
            {
                id = 96988, title = "Source of Power", level = 24, qLevel = 33, faction = "Horde",
                where = { Z.UNDERCITY, 46.6, 74.1, "Doctor Martin Felben" },
                todo = "Collect 6 Cracked Sentry Cores in the City of Dalaran for Doctor Martin Felben in Undercity.",
            },
            {
                id = 96609, title = "A Taste of Home", level = 44, qLevel = 52, faction = "Alliance",
                where = { Z.ALTERAC, 18.5, 65.7, "Arille Azuregaze" },
                todo = "Bring 10 bottles of Silvermoon Shimmerwine to Arille Azuregaze in Dalaran city.",
            },
            {
                id = 96812, title = "Thicker Than Water", level = 45, qLevel = 54, faction = "Alliance", pre = { 96799 },
                where = { Z.BLASTED, 65.2, 15.3, "Sergeant Danneth" },
                turnin = { Z.ALTERAC, 21.6, 73.2, "Orphan Matron Aria" },
                preSteps = {
                    {
                        id = 96797, title = "The Orphan", level = 45,
                        where = { Z.ALTERAC, 21.6, 73.2, "Orphan Matron Aria" },
                        turnin = { Z.BLASTED, 66.1, 19.4, "Lieutenant Connar" },
                        todo = "Travel to Nethergarde Keep in the Blasted Lands and locate Sergeant Danneth.",
                    },
                    {
                        id = 96798, title = "Into the Darkness", level = 45,
                        where = { Z.BLASTED, 66.1, 19.4, "Lieutenant Connar" },
                        turnin = { Z.BLASTED, 66.7, 31.7, "Sergeant Danneth" },
                        todo = "Find Sergeant Danneth somewhere in the Serpent's Coil caverns southeast of Nethergarde Keep.",
                    },
                    {
                        id = 96811, title = "Escaping the Shadows", level = 45,
                        where = { Z.BLASTED, 66.7, 31.7, "Sergeant Danneth" },
                        turnin = { Z.BLASTED, 66.1, 19.4, "Lieutenant Connar" },
                        todo = "Escort Sergeant Danneth out of the Serpent's Coil caves and back to Nethergarde Keep.",
                    },
                    {
                        id = 96799, title = "A Heavy Responsibility", level = 45,
                        where = { Z.BLASTED, 66.1, 19.4, "Lieutenant Connar" },
                        turnin = { Z.BLASTED, 65.2, 15.3, "Sergeant Danneth" },
                        todo = "Speak with Sergeant Danneth at Nethergarde Keep.",
                    },
                },
                todo = "Return to Orphan Matron Aria in Dalaran and inform her of Sergeant Danneth's intentions to take in Randal.",
            },
            {
                id = 96603, title = "Unstable Magic", level = 48, qLevel = 60, faction = "Alliance",
                where = { Z.ALTERAC, 14.2, 60.0, "Archmage Celindra" },
                todo = "Bring 10 Motes of Unstable Magic to Archmage Celindra in Dalaran.",
            },
        },
    },
    {
        key = "sm",
        name = "Scarlet Monastery",
        levels = "30-42",
        minLevel = 30, maxLevel = 42,
        where = { Z.TIRISFAL, 82.6, 33.8, "Scarlet Monastery courtyard (NE Tirisfal)", "Scarlet Monastery" },
        quests = {
            {
                id = 1051, title = "Vorrel's Revenge", level = 25, qLevel = 33, faction = "Horde", inside = true,
                where = { Z.DG_SM, nil, nil, "Vorrel Sengutz", "Inside dungeon" },
                turnin = { Z.HILLSBRAD, 62.7, 18.9, "Monika Sengutz" },
                todo = "Return Vorrel Sengutz's wedding ring to Monika Sengutz in Tarren Mill.",
            },
            {
                id = 1113, title = "Hearts of Zeal", level = 30, qLevel = 33, faction = "Horde", pre = { 1109 },
                where = { Z.UNDERCITY, 48.8, 69.3, "Master Apothecary Faranell" },
                preSteps = {
                    {
                        id = 1109, title = "Going, Going, Guano!", level = 30,
                        where = { Z.UNDERCITY, 48.8, 69.3, "Master Apothecary Faranell" },
                        todo = "Bring 1 pile of Kraul Guano to Master Apothecary Faranell in the Undercity.",
                    },
                },
                todo = "Master Apothecary Faranell in the Undercity wants 20 Hearts of Zeal.",
            },
            {
                id = 1160, title = "Test of Lore", level = 25, qLevel = 36, faction = "Horde", pre = { 1159 },
                where = { Z.UNDERCITY, 57.8, 65.4, "Parqual Fintallas" },
                preSteps = {
                    {
                        id = 1149, title = "Test of Faith", level = 25,
                        where = { Z.NEEDLES, 54.0, 41.5, "Dorn Plainstalker" },
                        todo = "If you have faith, leap from the planks overlooking Thousand Needles.",
                    },
                    {
                        id = 1150, title = "Test of Endurance", level = 25,
                        where = { Z.NEEDLES, 54.0, 41.5, "Dorn Plainstalker" },
                        todo = "Bring Grenka's Claw to Dorn Plainstalker in Thousand Needles.",
                    },
                    {
                        id = 1151, title = "Test of Strength", level = 25,
                        where = { Z.NEEDLES, 54.0, 41.5, "Dorn Plainstalker" },
                        todo = "Bring Fragments of Rok'Alim to Dorn Plainstalker in Thousand Needles.",
                    },
                    {
                        id = 1152, title = "Test of Lore", level = 25,
                        where = { Z.NEEDLES, 54.0, 41.5, "Dorn Plainstalker" },
                        turnin = { Z.STONETALON, 78.8, 45.7, "Braug Dimspirit" },
                        todo = "Find Braug Dimspirit near the entrance to Talondeep Path in Stonetalon Mountains.",
                    },
                    {
                        id = 1154, title = "Test of Lore", level = 25,
                        where = { Z.STONETALON, 78.8, 45.7, "Braug Dimspirit" },
                        todo = "Find the Legacy of the Aspects and return it to Braug Dimspirit near the entrance to Talondeep Path in Stonetalon Mountains.",
                    },
                    {
                        id = 6627, title = "Test of Lore", level = 25,
                        where = { Z.STONETALON, 78.8, 45.7, "Braug Dimspirit" },
                        todo = "Answer Braug Dimspirit's question successfully and then speak to him again. He will remain in Stonetalon Mountains when you are ready.",
                    },
                    {
                        id = 1159, title = "Test of Lore", level = 25,
                        where = { Z.STONETALON, 78.8, 45.7, "Braug Dimspirit" },
                        turnin = { Z.UNDERCITY, 57.8, 65.4, "Parqual Fintallas" },
                        todo = "Find Parqual Fintallas in Undercity.",
                    },
                },
                todo = "Find The Beginnings of the Undead Threat, and return it to Parqual Fintallas in Undercity.",
            },
            {
                id = 1049, title = "Compendium of the Fallen", level = 28, qLevel = 38, faction = "Horde",
                where = { Z.THUNDERBLUFF, 34.4, 46.9, "Sage Truthseeker" },
                todo = "Retrieve the Compendium of the Fallen from the Monastery in Tirisfal Glades and return to Sage Truthseeker in Thunder Bluff.",
            },
            {
                id = 1050, title = "Mythology of the Titans", level = 28, qLevel = 38, faction = "Alliance",
                where = { Z.IRONFORGE, 75.0, 12.5, "Librarian Mae Paledust" },
                todo = "Retrieve Mythology of the Titans from the Monastery and bring it to Librarian Mae Paledust in Ironforge.",
            },
            {
                id = 96800, title = "Past Due", level = 30, qLevel = 38, faction = "Alliance",
                where = { Z.ALTERAC, 9.5, 62.2, "Magus Olvek" },
                todo = "Retrieve the book The Lost Magic of the Runemasters from the Scarlet Monastery.",
            },
            {
                id = 1053, title = "In the Name of the Light", level = 34, qLevel = 40, faction = "Alliance", pre = { 1052 },
                where = { Z.HILLSBRAD, 51.5, 58.4, "Raleigh the Devout" },
                preSteps = {
                    {
                        id = 261, title = "Down the Scarlet Path", level = 34,
                        where = { Z.DESOLACE, 66.5, 7.9, "Brother Anton" },
                        todo = "Destroy 30 Undead Ravagers, then return to Brother Anton at Nijel's Point.",
                    },
                    {
                        id = 1052, title = "Down the Scarlet Path", level = 34,
                        where = { Z.DESOLACE, 66.5, 7.9, "Brother Anton" },
                        turnin = { Z.HILLSBRAD, 51.5, 58.4, "Raleigh the Devout" },
                        todo = "Take Brother Anton's Letter of Commendation to Raleigh the Devout in Southshore.",
                    },
                },
                todo = "Kill High Inquisitor Whitemane, Scarlet Commander Mograine, Herod, the Scarlet Champion and Houndmaster Loksey and then report back to Raleigh the Devout in Southshore.",
            },
            {
                id = 1048, title = "Into The Scarlet Monastery", level = 33, qLevel = 42, faction = "Horde",
                where = { Z.UNDERCITY, 56.2, 92.2, "Varimathras" },
                todo = "Kill High Inquisitor Whitemane, Scarlet Commander Mograine, Herod, the Scarlet Champion and Houndmaster Loksey and then report back to Varimathras in the Undercity.",
            },
        },
    },
    {
        key = "drowned",
        name = "The Drowned City",
        levels = "34-42",
        minLevel = 34, maxLevel = 42,
        forever = true,
        where = { Z.STV, 21.2, 27.8, "The Drowned City entrance (NW STV coast)", "Vile Reef Coast" },
        quests = {
            {
                id = 95776, title = "The Only Good Brinescale...", level = 30, qLevel = 38, faction = "Horde", pre = { 95770, 95773 },
                where = { Z.STV, 32.2, 28.9, "Commander Aggro'gosh" },
                preSteps = {
                    {
                        id = 629, title = "The Vile Reef", level = 30,
                        where = { Z.STV, 32.3, 27.7, "Kin'weelay" },
                        todo = "Bring a Tablet Shard to Kin'weelay at the Grom'gol Base Camp.",
                    },
                    {
                        id = 95748, title = "The Gurubashi Legends of Old", level = 30,
                        where = { Z.STV, 32.3, 27.7, "Kin'weelay" },
                        todo = "Use the hide and charcoal to create a rubbing of the Third Troll Legend tablet.",
                    },
                    {
                        id = 95770, title = "Locating the Lost City", level = 30,
                        where = { Z.STV, 32.3, 27.7, "Kin'weelay" },
                        todo = "Explore the Vile Reef and find the cavern entrance.",
                    },
                    {
                        id = 95773, title = "Enemies in the Water", level = 30,
                        where = { Z.STV, 32.2, 28.9, "Commander Aggro'gosh" },
                        todo = "Gather 10 Brinescale Tridents from Brinescale Skirmishers.",
                    },
                },
                todo = "Slay Var'Taka in the Drowned City.",
            },
            {
                id = 95775, title = "The Drowned City", level = 30, qLevel = 40, faction = "Horde", pre = { 95770 },
                where = { Z.STV, 32.3, 27.7, "Kin'weelay" },
                preSteps = {
                    {
                        id = 629, title = "The Vile Reef", level = 30,
                        where = { Z.STV, 32.3, 27.7, "Kin'weelay" },
                        todo = "Bring a Tablet Shard to Kin'weelay at the Grom'gol Base Camp.",
                    },
                    {
                        id = 95748, title = "The Gurubashi Legends of Old", level = 30,
                        where = { Z.STV, 32.3, 27.7, "Kin'weelay" },
                        todo = "Use the hide and charcoal to create a rubbing of the Third Troll Legend tablet.",
                    },
                    {
                        id = 95770, title = "Locating the Lost City", level = 30,
                        where = { Z.STV, 32.3, 27.7, "Kin'weelay" },
                        todo = "Explore the Vile Reef and find the cavern entrance.",
                    },
                },
                todo = "Use the hide and charcoal to create rubbings of the tablets found in the Drowned City.",
            },
            {
                id = 95787, title = "Take Two With Water", level = 30, qLevel = 40, faction = "Alliance", pre = { 95786 },
                where = { Z.HILLSBRAD, 50.6, 57.1, "Loremaster Dibbs" },
                preSteps = {
                    {
                        id = 204, title = "Bad Medicine", level = 30,
                        where = { Z.STV, 38.0, 3.3, "Sergeant Yohwa" },
                        todo = "Bring 7 Jungle Remedies and 1 Venom Fern Extract to Sergeant Yohwa at the Rebel Camp.",
                    },
                    {
                        id = 203, title = "The Second Rebellion", level = 30,
                        where = { Z.STV, 38.0, 3.3, "Sergeant Yohwa" },
                        todo = "Kill 15 Kurzen Jungle Fighters. Return to Sergeant Yohwa at the Rebel Camp.",
                    },
                    {
                        id = 207, title = "Kurzen's Mystery", level = 30,
                        where = { Z.STV, 37.8, 3.6, "Brother Nimetz" },
                        todo = "Find the 4 tablets and bring their legends back to Brother Nimetz.",
                    },
                    {
                        id = 205, title = "Troll Witchery", level = 30,
                        where = { Z.STV, 37.8, 3.6, "Brother Nimetz" },
                        todo = "Bring 4 Skullsplitter Fetishes to Brother Nimetz at the Rebel Camp.",
                    },
                    {
                        id = 95786, title = "An Acquaintance in Southshore", level = 30,
                        where = { Z.STV, 37.8, 3.6, "Brother Nimetz" },
                        turnin = { Z.HILLSBRAD, 50.6, 57.1, "Loremaster Dibbs" },
                        todo = "Find Loremaster Dibbs in Southshore and bring him the Savage Coast Report Bundle.",
                    },
                },
                todo = "Use the hide and charcoal to create rubbings of the tablets found in the Drowned City.",
            },
            {
                id = 95788, title = "Magics of the Drowned City", level = 30, qLevel = 40, faction = "Alliance", pre = { 95786 },
                where = { Z.HILLSBRAD, 50.6, 57.1, "Loremaster Dibbs" },
                preSteps = {
                    {
                        id = 204, title = "Bad Medicine", level = 30,
                        where = { Z.STV, 38.0, 3.3, "Sergeant Yohwa" },
                        todo = "Bring 7 Jungle Remedies and 1 Venom Fern Extract to Sergeant Yohwa at the Rebel Camp.",
                    },
                    {
                        id = 203, title = "The Second Rebellion", level = 30,
                        where = { Z.STV, 38.0, 3.3, "Sergeant Yohwa" },
                        todo = "Kill 15 Kurzen Jungle Fighters. Return to Sergeant Yohwa at the Rebel Camp.",
                    },
                    {
                        id = 207, title = "Kurzen's Mystery", level = 30,
                        where = { Z.STV, 37.8, 3.6, "Brother Nimetz" },
                        todo = "Find the 4 tablets and bring their legends back to Brother Nimetz.",
                    },
                    {
                        id = 205, title = "Troll Witchery", level = 30,
                        where = { Z.STV, 37.8, 3.6, "Brother Nimetz" },
                        todo = "Bring 4 Skullsplitter Fetishes to Brother Nimetz at the Rebel Camp.",
                    },
                    {
                        id = 95786, title = "An Acquaintance in Southshore", level = 30,
                        where = { Z.STV, 37.8, 3.6, "Brother Nimetz" },
                        turnin = { Z.HILLSBRAD, 50.6, 57.1, "Loremaster Dibbs" },
                        todo = "Find Loremaster Dibbs in Southshore and bring him the Savage Coast Report Bundle.",
                    },
                },
                todo = "Collect 5 I'lalai Fetishes from trolls in the Drowned City.",
            },
            {
                id = 95789, title = "Shady Saltseers", level = 34, qLevel = 40, faction = "Shared",
                where = { Z.STV, 26.9, 77.2, "Krazek" },
                todo = "Collect 10 Voodoo Infused Artifacts from Saltseer pirates in the Drowned City.",
            },
            {
                id = 95791, title = "The Saltseer Captain", level = 34, qLevel = 40, faction = "Shared",
                where = { Z.STV, 26.9, 77.2, "Krazek" },
                todo = "Slay 3 Saltseer Coroners and Captain Dreadrise in the Drowned City.",
            },
            {
                id = 96774, title = "Ancient Gurubashi Idol", level = 30, qLevel = 40, faction = "Horde",
                where = { Z.MULGORE, 32.5, 20.7, "Mazu'kon" },
                todo = "Recover an Ancient Gurubashi Idol from the Drowned City.",
            },
            {
                id = 97130, title = "Ancient Gurubashi Secrets", level = 34, qLevel = 40, faction = "Alliance",
                where = { Z.ALTERAC, 15.4, 74.1, "Archmage Timear" },
                todo = "Recover an Ancient Gurubashi Idol from the Drowned City.",
            },
        },
    },
    {
        key = "rfd",
        name = "Razorfen Downs",
        levels = "36-46",
        minLevel = 36, maxLevel = 46,
        where = { Z.BARRENS, 49.0, 93.9, "Razorfen Downs entrance (south Barrens)", "Southern Barrens" },
        quests = {
            {
                id = 6626, title = "A Host of Evil", level = 28, qLevel = 35, faction = "Shared",
                where = { Z.BARRENS, 49.0, 94.9, "Myriam Moonsinger" },
                todo = "Kill 8 Razorfen Battleguard, 8 Razorfen Thornweavers, and 8 Death's Head Cultists and return to Myriam Moonsinger near the entrance to Razorfen Downs.",
            },
            {
                id = 6521, title = "An Unholy Alliance", level = 28, qLevel = 36, faction = "Horde", pre = { 6522 },
                where = { Z.UNDERCITY, 56.2, 92.2, "Varimathras" },
                todo = "Bring Ambassador Malcin's Head to Varimathras in the Undercity.",
            },
            {
                id = 6522, title = "An Unholy Alliance", level = 28, qLevel = 36, faction = "Horde", inside = true, dropStarter = true,
                where = { Z.DG_RFK, nil, nil, "Drop: Small Scroll (Charlga Razorflank)", "Inside Razorfen Kraul" },
                turnin = { Z.UNDERCITY, 56.2, 92.2, "Varimathras" },
                todo = "Take the Small Scroll to Varimathras in the Undercity.",
            },
            {
                id = 3523, title = "Scourge of the Downs", level = 32, qLevel = 37, faction = "Shared", inside = true,
                where = { Z.DG_RFD, nil, nil, "Belnistrasz", "Inside dungeon" },
                todo = "If you agree to aid Belnistrasz, speak with him again and hand the Oathstone he gave you back to him.",
            },
            {
                id = 3525, title = "Extinguishing the Idol", level = 32, qLevel = 37, faction = "Shared", inside = true, pre = { 3523 },
                where = { Z.DG_RFD, nil, nil, "Belnistrasz", "Inside dungeon" },
                turnin = { Z.DG_RFD, nil, nil, "Belnistrasz's Brazier", "Inside dungeon" },
                todo = "Escort Belnistrasz to the Quilboar's idol in Razorfen Downs. Protect Belnistrasz while he performs the ritual to shut down the idol.",
            },
            {
                id = 96773, title = "The Coldbringer's Eye", level = 34, qLevel = 41, faction = "Alliance",
                where = { Z.ALTERAC, 15.3, 73.9, "Archmage Lan'dalock" },
                todo = "Recover The Coldbringer's Eye from Razorfen Downs.",
            },
            {
                id = 97196, title = "The Coldbringer's Eye", level = 34, qLevel = 41, faction = "Horde",
                where = { Z.MULGORE, 34.6, 23.0, "Sutara Plainstalker" },
                todo = "Recover The Coldbringer's Eye from Razorfen Downs.",
            },
            {
                id = 3341, title = "Bring the End", level = 37, qLevel = 42, faction = "Horde",
                where = { Z.UNDERCITY, 74.0, 33.3, "Andrew Brownell" },
                todo = "Andrew Brownell wants you to kill Amnennar the Coldbringer and return his skull.",
            },
            {
                id = 3636, title = "Bring the Light", level = 39, qLevel = 42, faction = "Alliance",
                where = { Z.STORMWIND, 50.3, 45.5, "Archbishop Benedictus" },
                todo = "Archbishop Bendictus wants you to slay Amnennar the Coldbringer in Razorfen Downs.",
            },
            {
                id = 93604, title = "Agamaggan's Blood", level = 35, qLevel = 45, faction = "Shared", pre = { 93601 },
                where = { Z.SHENDRALAS, 72.7, 31.2, "Kog'thug the Brave" },
                preSteps = {
                    {
                        id = 92914, title = "Strange Pylons", level = 35,
                        where = { Z.SHENDRALAS, 43.7, 34.7, "Shen'dralar Pylon" },
                        turnin = { Z.SHENDRALAS, 35.2, 46.6, "Mordent Evenshade" },
                        todo = "Explore Shen'dralas in an effort to find other pylons like the one you found.",
                    },
                    {
                        id = 96010, title = "Fragments of the Pylons", level = 35,
                        where = { Z.SHENDRALAS, 35.2, 46.6, "Mordent Evenshade" },
                        todo = "Recover shards and fragments of the pylons, found guarded at the Magram and Gelkis villages. Return them to Mordent Evenshade.",
                    },
                    {
                        id = 96018, title = "Powering the Pylons", level = 35,
                        where = { Z.SHENDRALAS, 35.2, 46.6, "Mordent Evenshade" },
                        todo = "Acquire the Mana Sieve from within the temple in Shen'dralas and use it to collect Ancient Mana Crystals. Once you have acquired enough mana, empower the pylons and return to Mordent Evenshade.",
                    },
                    {
                        id = 93016, title = "A Brief History Lesson", level = 35,
                        where = { Z.SHENDRALAS, 35.2, 46.6, "Mordent Evenshade" },
                        todo = "Speak with Mordent Evenshade in Shen'dralas for information about the crystals you repaired.",
                    },
                    {
                        id = 93394, title = "Meeting the Magister", level = 35,
                        where = { Z.SHENDRALAS, 35.2, 46.6, "Mordent Evenshade" },
                        turnin = { Z.SHENDRALAS, 47.4, 76.5, "Magister Kirandis" },
                        todo = "Locate Magister Kirandis inside the temple of Shen'dralas.",
                    },
                    {
                        id = 93341, title = "Forlorn Gardens", level = 35,
                        where = { Z.SHENDRALAS, 53.3, 76.0, "Mithera" },
                        todo = "Investigate the Forlorn Gardens near Shen'dralas and then return to Mithera at the nearby temple.",
                    },
                    {
                        id = 93594, title = "Word of the Woods", level = 35,
                        where = { Z.SHENDRALAS, 53.3, 76.0, "Mithera" },
                        turnin = { Z.SHENDRALAS, 69.7, 71.8, "Woodwyrd" },
                        todo = "Find Woodwyrd in the Forlorn Gardens at Shen'dralas in the Desolace.",
                    },
                    {
                        id = 93404, title = "Rot and Regret", level = 35,
                        where = { Z.SHENDRALAS, 69.7, 71.8, "Woodwyrd" },
                        todo = "Venture to Maraudon and recover a Vial of Earth Song Water and return it to Woodwyrd at the Forlorn Gardens in Desolace.",
                    },
                    {
                        id = 93601, title = "Passing the Blame", level = 35,
                        where = { Z.SHENDRALAS, 69.7, 71.8, "Woodwyrd" },
                        turnin = { Z.SHENDRALAS, 72.7, 31.2, "Kog'thug the Brave" },
                        todo = "Seek out a quilboar of significance at the Bristleback Retreat.",
                    },
                },
                todo = "Venture to Razorfen Downs and acquire Virulent Blood of Agamaggan, then return it to Kog'thug the Brave at Bristleback Retreat in the Desolace. Kog'thug felt it worth reminding that the Blood of Agamaggan inside Razor...",
            },
        },
    },
    {
        key = "uldaman",
        name = "Uldaman",
        levels = "38-48",
        minLevel = 38, maxLevel = 48,
        where = { Z.BADLANDS, 44.6, 12.1, "Uldaman main entrance (north Badlands)", "Badlands" },
        quests = {
            {
                id = 721, title = "A Sign of Hope", level = 35, qLevel = 35, faction = "Alliance", pre = { 720 },
                where = { Z.BADLANDS, 53.4, 43.4, "Prospector Ryedol" },
                turnin = { Z.BADLANDS, 37.9, 10.6, "Hammertoe Grez" },
                preSteps = {
                    {
                        id = 720, title = "A Sign of Hope", level = 35,
                        where = { Z.BADLANDS, 53.0, 33.9, "Crumpled Map" },
                        turnin = { Z.BADLANDS, 53.4, 43.4, "Prospector Ryedol" },
                        todo = "Find Prospector Ryedol and let him know Hammertoe Grez is alive.",
                    },
                },
                todo = "Find Hammertoe Grez in Uldaman.",
            },
            {
                id = 2418, title = "Power Stones", level = 30, qLevel = 36, faction = "Shared",
                where = { Z.BADLANDS, 42.4, 52.9, "Rigglefuzz" },
                todo = "Bring 8 Dentrium Power Stones and 8 An'Alleum Power Stones to Rigglefuzz in the Badlands.",
            },
            {
                id = 704, title = "Agmond's Fate", level = 30, qLevel = 38, faction = "Alliance", pre = { 739 },
                where = { Z.LOCHMODAN, 65.9, 65.6, "Prospector Ironband" },
                preSteps = {
                    {
                        id = 738, title = "Find Agmond", level = 30,
                        where = { Z.LOCHMODAN, 65.9, 65.6, "Prospector Ironband" },
                        turnin = { Z.BADLANDS, 50.9, 62.4, "Battered Dwarven Skeleton" },
                        todo = "Find Agmond.",
                    },
                    {
                        id = 739, title = "Murdaloc", level = 30,
                        where = { Z.BADLANDS, 50.9, 62.4, "Battered Dwarven Skeleton" },
                        turnin = { Z.LOCHMODAN, 65.9, 65.6, "Prospector Ironband" },
                        todo = "Slay Agmond's killer, Murdaloc. Slay 12 Stonevault Bonesnappers. Report to Prospector Ironband in Loch Modan.",
                    },
                },
                todo = "Bring 4 Carved Stone Urns to Prospector Ironband in Loch Modan.",
            },
            {
                id = 709, title = "Solution to Doom", level = 30, qLevel = 40, faction = "Shared",
                where = { Z.BADLANDS, 51.2, 76.8, "Theldurin the Lost" },
                todo = "Bring the Tablet of Ryun'eh to Theldurin the Lost.",
            },
            {
                id = 722, title = "Amulet of Secrets", level = 35, qLevel = 40, faction = "Alliance", pre = { 721 },
                where = { Z.BADLANDS, 37.9, 10.6, "Hammertoe Grez" },
                todo = "Find Hammertoe's Amulet and return it to him in Uldaman.",
            },
            {
                id = 2240, title = "The Hidden Chamber", level = 35, qLevel = 40, faction = "Alliance", inside = true,
                where = { Z.DG_ULDAMAN, nil, nil, "Baelog", "Inside dungeon" },
                turnin = { Z.IRONFORGE, 74.6, 11.7, "Prospector Stormpike" },
                todo = "Read Baelog's Journal, explore the hidden chamber, then report to Prospector Stormpike.",
            },
            {
                id = 2398, title = "The Lost Dwarves", level = 35, qLevel = 40, faction = "Alliance",
                where = { Z.IRONFORGE, 74.6, 11.7, "Prospector Stormpike" },
                turnin = { Z.DG_ULDAMAN, nil, nil, "Baelog", "Inside dungeon" },
                todo = "Find Baelog in Uldaman.",
            },
            {
                id = 2198, title = "The Shattered Necklace", level = 37, qLevel = 41, faction = "Alliance", inside = true, dropStarter = true,
                where = { Z.DG_ULDAMAN, nil, nil, "Drop: Shattered Necklace", "Inside dungeon" },
                turnin = { Z.IRONFORGE, 36.4, 3.6, "Talvash del Kissel" },
                todo = "Search for the original creator of the shattered necklace to learn of its potential value.",
            },
            {
                id = 2199, title = "Lore for a Price", level = 37, qLevel = 41, faction = "Alliance", pre = { 2198 },
                where = { Z.IRONFORGE, 36.4, 3.6, "Talvash del Kissel" },
                todo = "Bring five silver bars to Talvash del Kissel in Ironforge.",
            },
            {
                id = 2283, title = "Necklace Recovery", level = 37, qLevel = 41, faction = "Horde",
                where = { Z.ORGRIMMAR, 59.5, 36.6, "Dran Droffers" },
                todo = "Look for a valuable necklace within the Uldaman dig site and bring it back to Dran Droffers in Orgrimmar. The necklace may be damaged.",
            },
            {
                id = 2284, title = "Necklace Recovery, Take 2", level = 37, qLevel = 41, faction = "Horde", pre = { 2283 },
                where = { Z.ORGRIMMAR, 59.5, 36.6, "Dran Droffers" },
                turnin = { Z.DG_ULDAMAN, nil, nil, "Remains of a Paladin", "Inside dungeon" },
                todo = "Find a clue as to the gems' whereabouts in the depths of Uldaman.",
            },
            {
                id = 17, title = "Uldaman Reagent Run", level = 38, qLevel = 42, faction = "Alliance", pre = { 2500 },
                where = { Z.LOCHMODAN, 37.1, 49.4, "Ghak Healtouch" },
                preSteps = {
                    {
                        id = 2500, title = "Badlands Reagent Run", level = 36,
                        where = { Z.LOCHMODAN, 37.1, 49.4, "Ghak Healtouch" },
                        todo = "Acquire the reagents Ghak Healtouch needs from the Badlands, then return to him in Thelsamar.",
                    },
                },
                todo = "Bring 12 Magenta Fungus Caps to Ghak Healtouch in Thelsamar.",
            },
            {
                id = 2200, title = "Back to Uldaman", level = 37, qLevel = 42, faction = "Alliance", pre = { 2199 },
                where = { Z.IRONFORGE, 36.4, 3.6, "Talvash del Kissel" },
                turnin = { Z.DG_ULDAMAN, nil, nil, "Remains of a Paladin", "Inside dungeon" },
                todo = "Search for clues as to the current disposition of Talvash's necklace within Uldaman. The slain paladin he mentioned was the person who has it last.",
            },
            {
                id = 2202, title = "Uldaman Reagent Run", level = 36, qLevel = 42, faction = "Horde", pre = { 2258 },
                where = { Z.BADLANDS, 2.4, 46.1, "Jarkal Mossmeld" },
                preSteps = {
                    {
                        id = 2258, title = "Badlands Reagent Run", level = 36,
                        where = { Z.BADLANDS, 2.4, 46.1, "Jarkal Mossmeld" },
                        todo = "Bring 5 Buzzard Gizzards, 10 Crag Coyote Fangs, and 5 Rock Elemental Shards to Jarkal Mossmeld in Kargath, Badlands.",
                    },
                },
                todo = "Bring 12 Magenta Fungus Caps to Jarkal Mossmeld in Kargath.",
            },
            {
                id = 2318, title = "Translating the Journal", level = 37, qLevel = 42, faction = "Horde", inside = true, pre = { 2284 },
                where = { Z.DG_ULDAMAN, nil, nil, "Remains of a Paladin", "Inside dungeon" },
                turnin = { Z.BADLANDS, 2.4, 46.1, "Jarkal Mossmeld" },
                todo = "Find someone who can translate the paladin's journal. The closest location that might have someone is Kargath, in the Badlands.",
            },
            {
                id = 2338, title = "Translating the Journal", level = 37, qLevel = 42, faction = "Horde", pre = { 2318 },
                where = { Z.BADLANDS, 2.4, 46.1, "Jarkal Mossmeld" },
                todo = "Let Jarkal borrow the necklace. In exchange, he will translate the journal for you.",
            },
            {
                id = 1360, title = "Reclaimed Treasures", level = 33, qLevel = 43, faction = "Alliance",
                where = { Z.IRONFORGE, 74.2, 9.4, "Krom Stoutarm" },
                todo = "Get Krom Stoutarm's treasured possession from his chest in the North Common Hall of Uldaman, and bring it to him in Ironforge.",
            },
            {
                id = 2201, title = "Find the Gems", level = 37, qLevel = 43, faction = "Alliance", inside = true, pre = { 2200 },
                where = { Z.DG_ULDAMAN, nil, nil, "Remains of a Paladin", "Inside dungeon" },
                turnin = { Z.DG_ULDAMAN, nil, nil, "Talvash's Scrying Bowl", "Inside dungeon" },
                todo = "Find the ruby, sapphire, and topaz that are scattered throughout Uldaman. Once acquired, contact Talvash del Kissel remotely by using the Phial of Scrying he previously gave you. From the journal, you know... * The r...",
            },
            {
                id = 2342, title = "Reclaimed Treasures", level = 33, qLevel = 43, faction = "Horde",
                where = { Z.UNDERCITY, 62.3, 48.6, "Patrick Garrett" },
                todo = "Get Patrick Garrett's family treasure from their family chest in the South Common Hall of Uldaman, and bring it to him in the Undercity.",
            },
            {
                id = 2204, title = "Restoring the Necklace", level = 37, qLevel = 44, faction = "Alliance", inside = true, pre = { 2201 },
                where = { Z.DG_ULDAMAN, nil, nil, "Talvash's Scrying Bowl", "Inside dungeon" },
                turnin = { Z.IRONFORGE, 36.4, 3.6, "Talvash del Kissel" },
                todo = "Obtain a power source from the most powerful construct you can find in Uldaman, and deliver it to Talvash del Kissel in Ironforge.",
            },
            {
                id = 2339, title = "Find the Gems and Power Source", level = 37, qLevel = 44, faction = "Horde", pre = { 2338 },
                where = { Z.BADLANDS, 2.4, 46.1, "Jarkal Mossmeld" },
                todo = "Recover all three gems and a power source for the necklace from Uldaman, and then bring them to Jarkal Mossmeld in Kargath. Jarkal believes a power source might be found on the strongest construct present in Uldaman....",
            },
            {
                id = 2340, title = "Deliver the Gems", level = 37, qLevel = 44, faction = "Horde", pre = { 2339 },
                where = { Z.BADLANDS, 2.4, 46.1, "Jarkal Mossmeld" },
                turnin = { Z.ORGRIMMAR, 59.5, 36.6, "Dran Droffers" },
                todo = "Deliver the Necklace and Gem Salvage to Dran Droffers in Orgrimmar.",
            },
            {
                id = 2341, title = "Necklace Recovery, Take 3", level = 40, qLevel = 44, faction = "Horde", pre = { 2340 },
                where = { Z.ORGRIMMAR, 59.5, 36.6, "Dran Droffers" },
                turnin = { Z.BADLANDS, 2.4, 46.1, "Jarkal Mossmeld" },
                todo = "Visit Jarkal Mossmeld in Kargath to see if he was successful.",
            },
            {
                id = 2361, title = "Restoring the Necklace", level = 37, qLevel = 44, faction = "Alliance", pre = { 2204 },
                where = { Z.IRONFORGE, 36.4, 3.6, "Talvash del Kissel" },
                todo = "Complete Restoring the Necklace in Uldaman.",
            },
            {
                id = 1139, title = "The Lost Tablets of Will", level = 35, qLevel = 45, faction = "Alliance", pre = { 762 },
                where = { Z.IRONFORGE, 77.3, 9.7, "Advisor Belgrum" },
                preSteps = {
                    {
                        id = 723, title = "Prospect of Faith", level = 35, pre = { 722 },
                        where = { Z.BADLANDS, 37.9, 10.6, "Hammertoe Grez" },
                        turnin = { Z.BADLANDS, 53.4, 43.4, "Prospector Ryedol" },
                        todo = "Take Hammertoe's Amulet to Prospector Ryedol in the Badlands.",
                    },
                    {
                        id = 724, title = "Prospect of Faith", level = 35,
                        where = { Z.BADLANDS, 53.4, 43.4, "Prospector Ryedol" },
                        turnin = { Z.IRONFORGE, 77.5, 11.8, "Historian Karnik" },
                        todo = "Take Hammertoe's Amulet to Historian Karnik in Ironforge.",
                    },
                    {
                        id = 725, title = "Passing Word of a Threat", level = 35,
                        where = { Z.IRONFORGE, 77.5, 11.8, "Historian Karnik" },
                        turnin = { Z.IRONFORGE, 77.3, 9.7, "Advisor Belgrum" },
                        todo = "Find Advisor Belgrum and give him his note.",
                    },
                    {
                        id = 726, title = "Passing Word of a Threat", level = 35,
                        where = { Z.IRONFORGE, 77.3, 9.7, "Advisor Belgrum" },
                        turnin = { Z.IRONFORGE, 77.5, 11.8, "Historian Karnik" },
                        todo = "Speak to Historian Karnik.",
                    },
                    {
                        id = 762, title = "An Ambassador of Evil", level = 35,
                        where = { Z.IRONFORGE, 77.5, 11.8, "Historian Karnik" },
                        turnin = { Z.IRONFORGE, 77.3, 9.7, "Advisor Belgrum" },
                        todo = "Kill Ambassador Infernus in Angor Fortress and bring proof of his death to Advisor Belgrum in Ironforge.",
                    },
                },
                todo = "Find the Tablet of Will, and return them to Advisor Belgrum in Ironforge.",
            },
            {
                id = 2278, title = "The Platinum Discs", level = 40, qLevel = 47, faction = "Shared", inside = true,
                where = { Z.DG_ULDAMAN, nil, nil, "The Discs of Norgannon", "Inside dungeon" },
                todo = "Speak with stone watcher and learn what ancient lore it keeps. Once you have learned what lore it has to offer, activate the Discs of Norgannon.",
            },
            {
                id = 2279, title = "The Platinum Discs", level = 40, qLevel = 47, faction = "Alliance", inside = true, pre = { 2278 },
                where = { Z.DG_ULDAMAN, nil, nil, "The Discs of Norgannon", "Inside dungeon" },
                turnin = { Z.IRONFORGE, 69.9, 18.6, "High Explorer Magellas" },
                todo = "Take the miniature version of the Discs of Norgannon to the Explorers' League in Ironforge.",
            },
            {
                id = 2280, title = "The Platinum Discs", level = 40, qLevel = 47, faction = "Horde", inside = true, pre = { 2278 },
                where = { Z.DG_ULDAMAN, nil, nil, "The Discs of Norgannon", "Inside dungeon" },
                turnin = { Z.THUNDERBLUFF, 34.4, 46.9, "Sage Truthseeker" },
                todo = "Take the miniature version of the Discs of Norgannon to the one of the sages in Thunder Bluff.",
            },
        },
    },
    {
        key = "kroldok",
        name = "Krol'dok Stronghold",
        levels = "40-46",
        minLevel = 40, maxLevel = 46,
        forever = true,
        where = { Z.RIVERGLADES, 37.5, 37.3, "Krol'dok Stronghold entrance (Riverglades)", "Riverglades" },
        quests = {
            {
                id = 94973, title = "Krol'dok Moulding", level = 38, qLevel = 41, faction = "Horde", inside = true, dropStarter = true,
                where = { Z.DG_KROLDOK, nil, nil, "Drop: Krol'dok Moulding (Tunk)", "Inside dungeon" },
                turnin = { Z.RIVERGLADES, 59.9, 46.0, "Kreza Darkthorn" },
                todo = "Find someone in Rog'mar who may know about the mould.",
            },
            {
                id = 94974, title = "Key Ingredients", level = 38, qLevel = 41, faction = "Horde", pre = { 94973 },
                where = { Z.RIVERGLADES, 59.9, 46.0, "Kreza Darkthorn" },
                todo = "Bring 4 Thick Leather and 12 Iron Bar to Kreza Darkthorn.",
            },
            {
                id = 94980, title = "Krol'dok Moulding", level = 38, qLevel = 41, faction = "Alliance", inside = true, dropStarter = true,
                where = { Z.DG_KROLDOK, nil, nil, "Drop: Krol'dok Moulding (Tunk)", "Inside dungeon" },
                turnin = { Z.RIVERGLADES, 64.5, 82.0, "Alphonse Dumas" },
                todo = "Find someone in Farholde Keep who may know about the mould.",
            },
            {
                id = 94981, title = "Key Ingredients", level = 38, qLevel = 41, faction = "Alliance", pre = { 94980 },
                where = { Z.RIVERGLADES, 64.5, 82.0, "Alphonse Dumas" },
                todo = "Bring 4 Thick Leather and 12 Iron Bars to Alphonse Dumas.",
            },
            {
                id = 94969, title = "Krol'dok No More!", level = 40, qLevel = 42, faction = "Alliance", inside = true,
                where = { Z.DG_KROLDOK, nil, nil, "Inside Krol'dok Stronghold", "Inside dungeon" },
                todo = "Escort Marcus Tilwell to safety.",
            },
            {
                id = 94975, title = "A Token of Vengeance", level = 38, qLevel = 42, faction = "Horde", pre = { 94768 },
                where = { Z.RIVERGLADES, 33.5, 37.9, "Da'grosh" },
                preSteps = {
                    {
                        id = 93786, title = "A Message in Blood", level = 35,
                        where = { Z.RIVERGLADES, 59.4, 45.6, "Krom'rosh" },
                        todo = "Slay 12 Meadowsbrook Farmhands, then return to Krom'rosh with news of your success.",
                    },
                    {
                        id = 93787, title = "Food for the Taking", level = 36,
                        where = { Z.RIVERGLADES, 59.4, 45.6, "Krom'rosh" },
                        todo = "Steal 6 Feed Satchels from the Alliance farm in Meadowsbrook then return to Krom'rosh.",
                    },
                    {
                        id = 94483, title = "Show Them How It's Done", level = 36,
                        where = { Z.RIVERGLADES, 59.4, 45.6, "Krom'rosh" },
                        todo = "Slay 8 Farholde Priests and 12 Farholde Scouts south of the river.",
                    },
                    {
                        id = 94672, title = "Encroaching Twilight", level = 36,
                        where = { Z.RIVERGLADES, 59.5, 44.0, "Tran'gul" },
                        todo = "Defeat 8 Twilight Raiders and 8 Twilight Neophytes within Sunnyglade for Tran'gul in Rog'mar.",
                    },
                    {
                        id = 94680, title = "Twilight Missives", level = 36,
                        where = { Z.RIVERGLADES, 59.5, 44.0, "Tran'gul" },
                        todo = "Retrieve 3 Twilight Missives from Twilight Shadowmancers in Sunnyglade for Tran'gul in Rog'mar.",
                    },
                    {
                        id = 94727, title = "Digging for Answers", level = 36,
                        where = { Z.RIVERGLADES, 59.5, 44.0, "Tran'gul" },
                        turnin = { Z.RIVERGLADES, 50.0, 47.0, "Clubtoe" },
                        todo = "Convince a Twilight's Hammer miner in Sunnyglade to divulge their secrets.",
                    },
                    {
                        id = 95417, title = "The Purple Ones", level = 36,
                        where = { Z.RIVERGLADES, 50.0, 47.0, "Clubtoe" },
                        turnin = { Z.RIVERGLADES, 48.0, 48.0, "Twilight Brute" },
                        todo = "Find missing ogres in the caves beneath Sunnyglade for Clubtoe.",
                    },
                    {
                        id = 95601, title = "The Purple Ones", level = 36,
                        where = { Z.RIVERGLADES, 48.0, 48.0, "Twilight Brute" },
                        turnin = { Z.RIVERGLADES, 50.0, 47.0, "Clubtoe" },
                        todo = "Kill 5 Empowered Brutes and 10 Twilight Ritualists then return to Clubtoe in Sunnyglade.",
                    },
                    {
                        id = 95602, title = "Sickening Lights", level = 36,
                        where = { Z.RIVERGLADES, 50.0, 47.0, "Clubtoe" },
                        todo = "Destroy 5 Twilight Ritual Circles found throughout the caves underneath Sunnyglade.",
                    },
                    {
                        id = 95427, title = "Twilight No More!", level = 36,
                        where = { Z.RIVERGLADES, 50.0, 47.0, "Clubtoe" },
                        todo = "Kill Chogg'Zac in the Sunnyglade cave and collect their heads for Clubtoe.",
                    },
                    {
                        id = 95418, title = "Spread the Word", level = 36,
                        where = { Z.RIVERGLADES, 50.0, 47.0, "Clubtoe" },
                        turnin = { Z.RIVERGLADES, 59.5, 44.0, "Tran'gul" },
                        todo = "Deliver the head of Chogg to Tran'gul in Rog'mar.",
                    },
                    {
                        id = 95420, title = "Land of Giants", level = 36,
                        where = { Z.RIVERGLADES, 59.5, 44.0, "Tran'gul" },
                        turnin = { Z.RIVERGLADES, 64.5, 14.7, "Clugfist" },
                        todo = "Deliver Chogg's head to the ogre city to the north.",
                    },
                    {
                        id = 95424, title = "Might Makes Right", level = 36,
                        where = { Z.RIVERGLADES, 64.5, 14.7, "Clugfist" },
                        todo = "Kill 7 Twilight Maulers and 7 Twilight Firecallers for Clugfist in Bolder'ok.",
                    },
                    {
                        id = 95425, title = "Unworthy Champion", level = 36,
                        where = { Z.RIVERGLADES, 64.5, 14.7, "Clugfist" },
                        todo = "Collect Skullthumper from Klunk for Clugfist in Bolder'ok.",
                    },
                    {
                        id = 95428, title = "Clugfist's Decree", level = 36,
                        where = { Z.RIVERGLADES, 64.5, 14.7, "Clugfist" },
                        turnin = { Z.RIVERGLADES, 59.4, 45.6, "Krom'rosh" },
                        todo = "Report to Krom'rosh in Rog'mar.",
                    },
                    {
                        id = 94744, title = "The Wayward Warrior", level = 38,
                        where = { Z.RIVERGLADES, 59.4, 45.6, "Krom'rosh" },
                        turnin = { Z.RIVERGLADES, 33.5, 37.9, "Da'grosh" },
                        todo = "Find Da'grosh in the hills west of Rog'mar.",
                    },
                    {
                        id = 94745, title = "Carving a Path", level = 38,
                        where = { Z.RIVERGLADES, 33.5, 37.9, "Da'grosh" },
                        todo = "Defeat 8 Twilight Fanatics, 8 Twilight Corrupters, and 8 Twilight Champions within the Twilight's Shroud for Da'grosh.",
                    },
                    {
                        id = 94748, title = "Break Their Chains", level = 38,
                        where = { Z.RIVERGLADES, 33.5, 37.9, "Da'grosh" },
                        todo = "Rescue 5 Rog'mar Scouts within the Twilight's Shroud for Da'grosh.",
                    },
                    {
                        id = 94768, title = "Bring Me His Head", level = 38,
                        where = { Z.RIVERGLADES, 33.5, 37.9, "Da'grosh" },
                        todo = "Defeat Overlord Kilgar within the Twilight's Shroud and bring his head to Da'grosh.",
                    },
                },
                todo = "Collect 15 Cultist Ears from the Twilight's Hammer in Krol'dok Stronghold.",
            },
            {
                id = 94983, title = "Twilight Mementos", level = 38, qLevel = 42, faction = "Alliance", pre = { 94890 },
                where = { Z.RIVERGLADES, 30.7, 49.1, "Sergeant Riftan" },
                preSteps = {
                    {
                        id = 94879, title = "Scraps of Knowledge", level = 36,
                        where = { Z.RIVERGLADES, 66.8, 81.1, "Ashe Amberhall" },
                        todo = "Collect 5 Twilight Pages from within Sunnyglade for Ashe Amberall in Farholde Keep.",
                    },
                    {
                        id = 94886, title = "The Western Front", level = 38,
                        where = { Z.RIVERGLADES, 66.7, 81.0, "Demar Brant" },
                        turnin = { Z.RIVERGLADES, 30.7, 49.1, "Sergeant Riftan" },
                        todo = "Find Sergeant Riftan near the Twilight's Shroud to the west.",
                    },
                    {
                        id = 94888, title = "No Soldier Left Behind", level = 38,
                        where = { Z.RIVERGLADES, 30.7, 49.1, "Sergeant Riftan" },
                        todo = "Rescue 5 Farholde Scouts within the Twilight's Shroud for Sergeant Riftan.",
                    },
                    {
                        id = 94889, title = "Carving a Path", level = 38,
                        where = { Z.RIVERGLADES, 30.7, 49.1, "Sergeant Riftan" },
                        todo = "Defeat 8 Twilight Fanatics, 8 Twilight Corrupters, and 8 Twilight Champions within the Twilight's Shroud for Sergeant Riftan.",
                    },
                    {
                        id = 94890, title = "Bring Me His Head", level = 38,
                        where = { Z.RIVERGLADES, 30.7, 49.1, "Sergeant Riftan" },
                        todo = "Defeat Overlord Kilgar within the Twilight's Shroud and bring his head to Sergeant Riftan.",
                    },
                },
                todo = "Collect 8 Cultist Bangles from the Twilight's Hammer in Krol'dok Stronghold.",
            },
            {
                id = 94997, title = "Lingering Essence", level = 38, qLevel = 42, faction = "Alliance", pre = { 94983 },
                where = { Z.RIVERGLADES, 30.7, 49.1, "Sergeant Riftan" },
                turnin = { Z.RIVERGLADES, 66.8, 81.1, "Ashe Amberhall" },
                todo = "Bring the Satchel of Cursed Mementos to Ashe Amberhall in Farholde Keep.",
            },
            {
                id = 94998, title = "Curios of Curiosity", level = 38, qLevel = 42, faction = "Alliance", pre = { 94997 },
                where = { Z.RIVERGLADES, 66.8, 81.1, "Ashe Amberhall" },
                turnin = { Z.RIVERGLADES, 66.2, 83.4, "Melanie Sable" },
                todo = "Bring the Satchel of Mementos to Melanie Sable.",
            },
            {
                id = 95056, title = "Krol'dok No More!", level = 40, qLevel = 42, faction = "Horde", inside = true,
                where = { Z.DG_KROLDOK, nil, nil, "Inside Krol'dok Stronghold", "Inside dungeon" },
                todo = "Escort NAME to safety.",
            },
            {
                id = 94972, title = "Tome of Twilight", level = 39, qLevel = 44, faction = "Horde", pre = { 95278 },
                where = { Z.RIVERGLADES, 59.5, 44.0, "Tran'gul" },
                preSteps = {
                    {
                        id = 93786, title = "A Message in Blood", level = 35,
                        where = { Z.RIVERGLADES, 59.4, 45.6, "Krom'rosh" },
                        todo = "Slay 12 Meadowsbrook Farmhands, then return to Krom'rosh with news of your success.",
                    },
                    {
                        id = 93787, title = "Food for the Taking", level = 36,
                        where = { Z.RIVERGLADES, 59.4, 45.6, "Krom'rosh" },
                        todo = "Steal 6 Feed Satchels from the Alliance farm in Meadowsbrook then return to Krom'rosh.",
                    },
                    {
                        id = 94483, title = "Show Them How It's Done", level = 36,
                        where = { Z.RIVERGLADES, 59.4, 45.6, "Krom'rosh" },
                        todo = "Slay 8 Farholde Priests and 12 Farholde Scouts south of the river.",
                    },
                    {
                        id = 94672, title = "Encroaching Twilight", level = 36,
                        where = { Z.RIVERGLADES, 59.5, 44.0, "Tran'gul" },
                        todo = "Defeat 8 Twilight Raiders and 8 Twilight Neophytes within Sunnyglade for Tran'gul in Rog'mar.",
                    },
                    {
                        id = 94680, title = "Twilight Missives", level = 36,
                        where = { Z.RIVERGLADES, 59.5, 44.0, "Tran'gul" },
                        todo = "Retrieve 3 Twilight Missives from Twilight Shadowmancers in Sunnyglade for Tran'gul in Rog'mar.",
                    },
                    {
                        id = 94727, title = "Digging for Answers", level = 36,
                        where = { Z.RIVERGLADES, 59.5, 44.0, "Tran'gul" },
                        turnin = { Z.RIVERGLADES, 50.0, 47.0, "Clubtoe" },
                        todo = "Convince a Twilight's Hammer miner in Sunnyglade to divulge their secrets.",
                    },
                    {
                        id = 95417, title = "The Purple Ones", level = 36,
                        where = { Z.RIVERGLADES, 50.0, 47.0, "Clubtoe" },
                        turnin = { Z.RIVERGLADES, 48.0, 48.0, "Twilight Brute" },
                        todo = "Find missing ogres in the caves beneath Sunnyglade for Clubtoe.",
                    },
                    {
                        id = 95601, title = "The Purple Ones", level = 36,
                        where = { Z.RIVERGLADES, 48.0, 48.0, "Twilight Brute" },
                        turnin = { Z.RIVERGLADES, 50.0, 47.0, "Clubtoe" },
                        todo = "Kill 5 Empowered Brutes and 10 Twilight Ritualists then return to Clubtoe in Sunnyglade.",
                    },
                    {
                        id = 95602, title = "Sickening Lights", level = 36,
                        where = { Z.RIVERGLADES, 50.0, 47.0, "Clubtoe" },
                        todo = "Destroy 5 Twilight Ritual Circles found throughout the caves underneath Sunnyglade.",
                    },
                    {
                        id = 95427, title = "Twilight No More!", level = 36,
                        where = { Z.RIVERGLADES, 50.0, 47.0, "Clubtoe" },
                        todo = "Kill Chogg'Zac in the Sunnyglade cave and collect their heads for Clubtoe.",
                    },
                    {
                        id = 95418, title = "Spread the Word", level = 36,
                        where = { Z.RIVERGLADES, 50.0, 47.0, "Clubtoe" },
                        turnin = { Z.RIVERGLADES, 59.5, 44.0, "Tran'gul" },
                        todo = "Deliver the head of Chogg to Tran'gul in Rog'mar.",
                    },
                    {
                        id = 95420, title = "Land of Giants", level = 36,
                        where = { Z.RIVERGLADES, 59.5, 44.0, "Tran'gul" },
                        turnin = { Z.RIVERGLADES, 64.5, 14.7, "Clugfist" },
                        todo = "Deliver Chogg's head to the ogre city to the north.",
                    },
                    {
                        id = 95424, title = "Might Makes Right", level = 36,
                        where = { Z.RIVERGLADES, 64.5, 14.7, "Clugfist" },
                        todo = "Kill 7 Twilight Maulers and 7 Twilight Firecallers for Clugfist in Bolder'ok.",
                    },
                    {
                        id = 95425, title = "Unworthy Champion", level = 36,
                        where = { Z.RIVERGLADES, 64.5, 14.7, "Clugfist" },
                        todo = "Collect Skullthumper from Klunk for Clugfist in Bolder'ok.",
                    },
                    {
                        id = 95428, title = "Clugfist's Decree", level = 36,
                        where = { Z.RIVERGLADES, 64.5, 14.7, "Clugfist" },
                        turnin = { Z.RIVERGLADES, 59.4, 45.6, "Krom'rosh" },
                        todo = "Report to Krom'rosh in Rog'mar.",
                    },
                    {
                        id = 94744, title = "The Wayward Warrior", level = 38,
                        where = { Z.RIVERGLADES, 59.4, 45.6, "Krom'rosh" },
                        turnin = { Z.RIVERGLADES, 33.5, 37.9, "Da'grosh" },
                        todo = "Find Da'grosh in the hills west of Rog'mar.",
                    },
                    {
                        id = 94745, title = "Carving a Path", level = 38,
                        where = { Z.RIVERGLADES, 33.5, 37.9, "Da'grosh" },
                        todo = "Defeat 8 Twilight Fanatics, 8 Twilight Corrupters, and 8 Twilight Champions within the Twilight's Shroud for Da'grosh.",
                    },
                    {
                        id = 94748, title = "Break Their Chains", level = 38,
                        where = { Z.RIVERGLADES, 33.5, 37.9, "Da'grosh" },
                        todo = "Rescue 5 Rog'mar Scouts within the Twilight's Shroud for Da'grosh.",
                    },
                    {
                        id = 94768, title = "Bring Me His Head", level = 38,
                        where = { Z.RIVERGLADES, 33.5, 37.9, "Da'grosh" },
                        todo = "Defeat Overlord Kilgar within the Twilight's Shroud and bring his head to Da'grosh.",
                    },
                    {
                        id = 95278, title = "It Is Time, Brother...", level = 38,
                        where = { Z.RIVERGLADES, 33.5, 37.9, "Da'grosh" },
                        turnin = { Z.RIVERGLADES, 59.4, 45.6, "Krom'rosh" },
                        todo = "Deliver the missive to Krom'rosh at Rog'mar.",
                    },
                },
                todo = "Recover the Tome of Twilight from Krol'dok Stronghold.",
            },
            {
                id = 94984, title = "Tome of Twilight", level = 39, qLevel = 44, faction = "Alliance", pre = { 94907 },
                where = { Z.RIVERGLADES, 66.8, 81.1, "Ashe Amberhall" },
                preSteps = {
                    {
                        id = 94881, title = "Curious Trinkets", level = 36,
                        where = { Z.RIVERGLADES, 66.8, 81.1, "Ashe Amberhall" },
                        todo = "Retrieve 25 Twilight Charms from Twilight Shadowmancers and Twilight Neophytes in Sunnyglade for Ashe Amberhall in Farholde Keep.",
                    },
                    {
                        id = 94907, title = "A Small Favor", level = 36,
                        where = { Z.RIVERGLADES, 66.8, 81.1, "Ashe Amberhall" },
                        todo = "Summon a Twilight's Thrall from a conduit within the Twilight Shroud and capture it with Amberhall's Soulstone.",
                    },
                },
                todo = "Kill Nar'gurk within Krol'dok Stronghold and recover any valuable information.",
            },
            {
                id = 94968, title = "Eye of Mugg", level = 40, qLevel = 45, faction = "Horde", pre = { 95278 },
                where = { Z.RIVERGLADES, 59.4, 45.6, "Krom'rosh" },
                preSteps = {
                    {
                        id = 93786, title = "A Message in Blood", level = 35,
                        where = { Z.RIVERGLADES, 59.4, 45.6, "Krom'rosh" },
                        todo = "Slay 12 Meadowsbrook Farmhands, then return to Krom'rosh with news of your success.",
                    },
                    {
                        id = 93787, title = "Food for the Taking", level = 36,
                        where = { Z.RIVERGLADES, 59.4, 45.6, "Krom'rosh" },
                        todo = "Steal 6 Feed Satchels from the Alliance farm in Meadowsbrook then return to Krom'rosh.",
                    },
                    {
                        id = 94483, title = "Show Them How It's Done", level = 36,
                        where = { Z.RIVERGLADES, 59.4, 45.6, "Krom'rosh" },
                        todo = "Slay 8 Farholde Priests and 12 Farholde Scouts south of the river.",
                    },
                    {
                        id = 94672, title = "Encroaching Twilight", level = 36,
                        where = { Z.RIVERGLADES, 59.5, 44.0, "Tran'gul" },
                        todo = "Defeat 8 Twilight Raiders and 8 Twilight Neophytes within Sunnyglade for Tran'gul in Rog'mar.",
                    },
                    {
                        id = 94680, title = "Twilight Missives", level = 36,
                        where = { Z.RIVERGLADES, 59.5, 44.0, "Tran'gul" },
                        todo = "Retrieve 3 Twilight Missives from Twilight Shadowmancers in Sunnyglade for Tran'gul in Rog'mar.",
                    },
                    {
                        id = 94727, title = "Digging for Answers", level = 36,
                        where = { Z.RIVERGLADES, 59.5, 44.0, "Tran'gul" },
                        turnin = { Z.RIVERGLADES, 50.0, 47.0, "Clubtoe" },
                        todo = "Convince a Twilight's Hammer miner in Sunnyglade to divulge their secrets.",
                    },
                    {
                        id = 95417, title = "The Purple Ones", level = 36,
                        where = { Z.RIVERGLADES, 50.0, 47.0, "Clubtoe" },
                        turnin = { Z.RIVERGLADES, 48.0, 48.0, "Twilight Brute" },
                        todo = "Find missing ogres in the caves beneath Sunnyglade for Clubtoe.",
                    },
                    {
                        id = 95601, title = "The Purple Ones", level = 36,
                        where = { Z.RIVERGLADES, 48.0, 48.0, "Twilight Brute" },
                        turnin = { Z.RIVERGLADES, 50.0, 47.0, "Clubtoe" },
                        todo = "Kill 5 Empowered Brutes and 10 Twilight Ritualists then return to Clubtoe in Sunnyglade.",
                    },
                    {
                        id = 95602, title = "Sickening Lights", level = 36,
                        where = { Z.RIVERGLADES, 50.0, 47.0, "Clubtoe" },
                        todo = "Destroy 5 Twilight Ritual Circles found throughout the caves underneath Sunnyglade.",
                    },
                    {
                        id = 95427, title = "Twilight No More!", level = 36,
                        where = { Z.RIVERGLADES, 50.0, 47.0, "Clubtoe" },
                        todo = "Kill Chogg'Zac in the Sunnyglade cave and collect their heads for Clubtoe.",
                    },
                    {
                        id = 95418, title = "Spread the Word", level = 36,
                        where = { Z.RIVERGLADES, 50.0, 47.0, "Clubtoe" },
                        turnin = { Z.RIVERGLADES, 59.5, 44.0, "Tran'gul" },
                        todo = "Deliver the head of Chogg to Tran'gul in Rog'mar.",
                    },
                    {
                        id = 95420, title = "Land of Giants", level = 36,
                        where = { Z.RIVERGLADES, 59.5, 44.0, "Tran'gul" },
                        turnin = { Z.RIVERGLADES, 64.5, 14.7, "Clugfist" },
                        todo = "Deliver Chogg's head to the ogre city to the north.",
                    },
                    {
                        id = 95424, title = "Might Makes Right", level = 36,
                        where = { Z.RIVERGLADES, 64.5, 14.7, "Clugfist" },
                        todo = "Kill 7 Twilight Maulers and 7 Twilight Firecallers for Clugfist in Bolder'ok.",
                    },
                    {
                        id = 95425, title = "Unworthy Champion", level = 36,
                        where = { Z.RIVERGLADES, 64.5, 14.7, "Clugfist" },
                        todo = "Collect Skullthumper from Klunk for Clugfist in Bolder'ok.",
                    },
                    {
                        id = 95428, title = "Clugfist's Decree", level = 36,
                        where = { Z.RIVERGLADES, 64.5, 14.7, "Clugfist" },
                        turnin = { Z.RIVERGLADES, 59.4, 45.6, "Krom'rosh" },
                        todo = "Report to Krom'rosh in Rog'mar.",
                    },
                    {
                        id = 94744, title = "The Wayward Warrior", level = 38,
                        where = { Z.RIVERGLADES, 59.4, 45.6, "Krom'rosh" },
                        turnin = { Z.RIVERGLADES, 33.5, 37.9, "Da'grosh" },
                        todo = "Find Da'grosh in the hills west of Rog'mar.",
                    },
                    {
                        id = 94745, title = "Carving a Path", level = 38,
                        where = { Z.RIVERGLADES, 33.5, 37.9, "Da'grosh" },
                        todo = "Defeat 8 Twilight Fanatics, 8 Twilight Corrupters, and 8 Twilight Champions within the Twilight's Shroud for Da'grosh.",
                    },
                    {
                        id = 94748, title = "Break Their Chains", level = 38,
                        where = { Z.RIVERGLADES, 33.5, 37.9, "Da'grosh" },
                        todo = "Rescue 5 Rog'mar Scouts within the Twilight's Shroud for Da'grosh.",
                    },
                    {
                        id = 94768, title = "Bring Me His Head", level = 38,
                        where = { Z.RIVERGLADES, 33.5, 37.9, "Da'grosh" },
                        todo = "Defeat Overlord Kilgar within the Twilight's Shroud and bring his head to Da'grosh.",
                    },
                    {
                        id = 95278, title = "It Is Time, Brother...", level = 38,
                        where = { Z.RIVERGLADES, 33.5, 37.9, "Da'grosh" },
                        turnin = { Z.RIVERGLADES, 59.4, 45.6, "Krom'rosh" },
                        todo = "Deliver the missive to Krom'rosh at Rog'mar.",
                    },
                },
                todo = "Infiltrate Krol'dok Stronghold and return to Krom'rosh with proof of their leader's demise.",
            },
            {
                id = 94982, title = "Eye of Mugg", level = 40, qLevel = 45, faction = "Alliance", pre = { 94890 },
                where = { Z.RIVERGLADES, 66.7, 81.0, "Demar Brant" },
                preSteps = {
                    {
                        id = 94879, title = "Scraps of Knowledge", level = 36,
                        where = { Z.RIVERGLADES, 66.8, 81.1, "Ashe Amberhall" },
                        todo = "Collect 5 Twilight Pages from within Sunnyglade for Ashe Amberall in Farholde Keep.",
                    },
                    {
                        id = 94886, title = "The Western Front", level = 38,
                        where = { Z.RIVERGLADES, 66.7, 81.0, "Demar Brant" },
                        turnin = { Z.RIVERGLADES, 30.7, 49.1, "Sergeant Riftan" },
                        todo = "Find Sergeant Riftan near the Twilight's Shroud to the west.",
                    },
                    {
                        id = 94888, title = "No Soldier Left Behind", level = 38,
                        where = { Z.RIVERGLADES, 30.7, 49.1, "Sergeant Riftan" },
                        todo = "Rescue 5 Farholde Scouts within the Twilight's Shroud for Sergeant Riftan.",
                    },
                    {
                        id = 94889, title = "Carving a Path", level = 38,
                        where = { Z.RIVERGLADES, 30.7, 49.1, "Sergeant Riftan" },
                        todo = "Defeat 8 Twilight Fanatics, 8 Twilight Corrupters, and 8 Twilight Champions within the Twilight's Shroud for Sergeant Riftan.",
                    },
                    {
                        id = 94890, title = "Bring Me His Head", level = 38,
                        where = { Z.RIVERGLADES, 30.7, 49.1, "Sergeant Riftan" },
                        todo = "Defeat Overlord Kilgar within the Twilight's Shroud and bring his head to Sergeant Riftan.",
                    },
                },
                todo = "Infiltrate Krol'dok Stronghold and return to Commander Brant with proof of their leader's demise.",
            },
            {
                id = 96771, title = "Vengeance of the Highborne", level = 37, qLevel = 45, faction = "Alliance",
                where = { Z.ALTERAC, 17.8, 66.0, "Ranath Nightstride" },
                todo = "Travel to Krol'dok Stronghold and slay Zalfan Moonshadow.",
            },
        },
    },
    {
        key = "zf",
        name = "Zul'Farrak",
        levels = "42-50",
        minLevel = 42, maxLevel = 50,
        where = { Z.TANARIS, 38.7, 20.1, "Zul'Farrak gate (NW Tanaris)", "Sandsorrow Watch" },
        quests = {
            {
                id = 2864, title = "Tran'rek", level = 40, qLevel = 45, faction = "Shared",
                where = { Z.STV, 26.9, 77.2, "Krazek" },
                turnin = { Z.TANARIS, 51.6, 26.8, "Tran'rek" },
                todo = "Speak with Tran'rek in Gadgetzan.",
            },
            {
                id = 2865, title = "Scarab Shells", level = 40, qLevel = 45, faction = "Shared",
                where = { Z.TANARIS, 51.6, 26.8, "Tran'rek" },
                todo = "Bring 5 Uncracked Scarab Shells to Tran'rek in Gadgetzan.",
            },
            {
                id = 2936, title = "The Spider God", level = 40, qLevel = 45, faction = "Horde", pre = { 2935 },
                where = { Z.DUROTAR, 56.0, 74.7, "Master Gadrin" },
                preSteps = {
                    {
                        id = 2933, title = "Venom Bottles", level = 40,
                        where = { Z.HINTERLANDS, 23.5, 58.8, "Venom Bottle" },
                        turnin = { Z.HILLSBRAD, 61.4, 19.1, "Apothecary Lydon" },
                        todo = "Bring a Venom Bottle to an apothecary in Tarren Mill.",
                    },
                    {
                        id = 2934, title = "Undamaged Venom Sac", level = 40,
                        where = { Z.HILLSBRAD, 61.4, 19.1, "Apothecary Lydon" },
                        todo = "Bring an Undamaged Venom Sac to Apothecary Lydon in Tarren Mill.",
                    },
                    {
                        id = 2935, title = "Consult Master Gadrin", level = 40,
                        where = { Z.HILLSBRAD, 61.4, 19.1, "Apothecary Lydon" },
                        turnin = { Z.DUROTAR, 56.0, 74.7, "Master Gadrin" },
                        todo = "Speak with Master Gadrin in Sen'jin Village.",
                    },
                },
                todo = "Read from the Tablet of Theka to learn the name of the Witherbark spider god, then return to Master Gadrin.",
            },
            {
                id = 3042, title = "Troll Temper", level = 40, qLevel = 45, faction = "Shared",
                where = { Z.TANARIS, 51.4, 28.8, "Trenton Lighthammer" },
                todo = "Bring 20 Vials of Troll Temper to Trenton Lighthammer in Gadgetzan.",
            },
            {
                id = 2846, title = "Tiara of the Deep", level = 40, qLevel = 46, faction = "Shared",
                where = { Z.DUSTWALLOW, 46.1, 57.1, "Tabetha" },
                todo = "Bring the Tiara of the Deep to Tabetha in Dustwallow Marsh.",
            },
            {
                id = 2861, title = "Tabetha's Task", level = 40, qLevel = 46, faction = "Horde",
                where = { Z.UNDERCITY, 85.1, 10.0, "Anastasia Hartwell" },
                turnin = { Z.DUSTWALLOW, 46.1, 57.1, "Tabetha" },
                todo = "Speak with Tabetha in Dustwallow Marsh.",
            },
            {
                id = 96770, title = "The Witch Doctor's Head", level = 39, qLevel = 46, faction = "Alliance",
                where = { Z.ALTERAC, 15.3, 73.9, "Archmage Lan'dalock" },
                todo = "Slay Witch Doctor Zum'rah and bring Zum'rah's Head to Archmage Lan'dalock in Dalaran.",
            },
            {
                id = 96775, title = "Zum'rah's Head", level = 42, qLevel = 46, faction = "Horde",
                where = { Z.MULGORE, 32.5, 20.7, "Mazu'kon" },
                todo = "Slay Witch Doctor Zum'rah and bring Zum'rah's Head to Mazu'kon in Mulgore.",
            },
            {
                id = 2768, title = "Divino-matic Rod", level = 40, qLevel = 47, faction = "Shared",
                where = { Z.TANARIS, 52.5, 28.5, "Chief Engineer Bilgewhizzle" },
                todo = "Bring the Divino-matic Rod to Chief Engineer Bilgewhizzle in Gadgetzan.",
            },
            {
                id = 2991, title = "Nekrum's Medallion", level = 40, qLevel = 47, faction = "Alliance", pre = { 2990 },
                where = { Z.BLASTED, 66.9, 19.5, "Thadius Grimshade" },
                preSteps = {
                    {
                        id = 2988, title = "Witherbark Cages", level = 40,
                        where = { Z.HINTERLANDS, 9.8, 44.5, "Gryphon Master Talonaxe" },
                        todo = "Check the cages at the two Witherbark villages, then return to Gryphon Master Talonaxe.",
                    },
                    {
                        id = 2989, title = "The Altar of Zul", level = 40,
                        where = { Z.HINTERLANDS, 9.8, 44.5, "Gryphon Master Talonaxe" },
                        todo = "Check the top of the Altar of Zul, then return to Gryphon Master Talonaxe.",
                    },
                    {
                        id = 2990, title = "Thadius Grimshade", level = 40,
                        where = { Z.HINTERLANDS, 9.8, 44.5, "Gryphon Master Talonaxe" },
                        turnin = { Z.BLASTED, 66.9, 19.5, "Thadius Grimshade" },
                        todo = "Bring Sharpbeak's Feather to Thadius Grimshade in the Blasted Lands.",
                    },
                },
                todo = "Bring Nekrum's Medallion to Thadius Grimshade in the Blasted Lands.",
            },
            {
                id = 3527, title = "The Prophecy of Mosh'aru", level = 40, qLevel = 47, faction = "Shared", pre = { 3520 },
                where = { Z.TANARIS, 67.0, 22.4, "Yeh'kinya" },
                preSteps = {
                    {
                        id = 3520, title = "Screecher Spirits", level = 40,
                        where = { Z.TANARIS, 67.0, 22.4, "Yeh'kinya" },
                        todo = "Capture the spirits of 3 screechers in Feralas, then return to Yeh'kinya in Steamwheedle Port.",
                    },
                },
                todo = "Bring the First and Second Mosh'aru Tablets to Yeh'kinya in Tanaris.",
            },
            {
                id = 2770, title = "Gahz'rilla", level = 40, qLevel = 50, faction = "Shared",
                where = { Z.NEEDLES, 78.1, 77.1, "Wizzle Brassbolts" },
                todo = "Bring Gahz'rilla's Electrified Scale to Wizzle Brassbolts in the Shimmering Flats.",
            },
        },
    },
    {
        key = "alcaz",
        name = "Alcaz Prison",
        levels = "48-55",
        minLevel = 48, maxLevel = 55,
        forever = true,
        where = { Z.DUSTWALLOW, 75.3, 14.1, "Alcaz Prison entrance (Alcaz Island)", "Alcaz Island" },
        quests = {
            {
                id = 95262, title = "The Secret Prison", level = 48, qLevel = 53, faction = "Alliance", pre = { 95198 },
                where = { Z.DUSTWALLOW, 63.5, 42.3, "Sully McCleary" },
                turnin = { Z.DG_ALCAZ, nil, nil, "Perfumed Note", "Inside dungeon" },
                preSteps = {
                    {
                        id = 95194, title = "Our Man in Theramore", level = 48,
                        where = { Z.STORMWIND, 78.3, 70.7, "Master Mathias Shaw" },
                        turnin = { Z.DUSTWALLOW, 66.2, 45.1, "Sully McCleary" },
                        todo = "Seek out the SI:7 agent stationed on Theramore Isle.",
                    },
                    {
                        id = 95196, title = "Watch Yer Back", level = 48,
                        where = { Z.DUSTWALLOW, 66.2, 45.1, "Sully McCleary" },
                        turnin = { Z.DUSTWALLOW, 63.5, 42.3, "Sully McCleary" },
                        todo = "Meet Sully McCleary in Dustwallow Marsh and learn more about your mission.",
                    },
                    {
                        id = 95198, title = "The Return of the King?", level = 48,
                        where = { Z.DUSTWALLOW, 63.5, 42.3, "Sully McCleary" },
                        todo = "Use the SI:7 Disguise Kit to eavesdrop on Jaina and her inner circle at the Theramore Mage Tower.",
                    },
                },
                todo = "Enter Alcaz Prison and learn what became of the King of Stormwind.",
            },
            {
                id = 95263, title = "Somber News", level = 48, qLevel = 53, faction = "Alliance", inside = true, pre = { 95262 },
                where = { Z.DG_ALCAZ, nil, nil, "Perfumed Note", "Inside dungeon" },
                turnin = { Z.DUSTWALLOW, 63.5, 42.3, "Sully McCleary" },
                todo = "Return to Sully McCleary in Dustwallow Marsh.",
            },
            {
                id = 95309, title = "No Orc Left Behind", level = 48, qLevel = 53, faction = "Horde", pre = { 95285 },
                where = { Z.DUSTWALLOW, 70.3, 18.9, "Sergeant Ulka" },
                turnin = { Z.DG_ALCAZ, nil, nil, "Commander Folkar", "Inside dungeon" },
                preSteps = {
                    {
                        id = 95284, title = "The Elite of the Elite", level = 48,
                        where = { Z.DUSTWALLOW, 35.2, 30.7, "Nazeer Bloodpike" },
                        turnin = { Z.DUSTWALLOW, 70.3, 18.9, "Sergeant Ulka" },
                        todo = "Find the missing Kor'kron Elites.",
                    },
                    {
                        id = 95285, title = "Right Place, Wrong Time", level = 48,
                        where = { Z.DUSTWALLOW, 70.3, 18.9, "Sergeant Ulka" },
                        todo = "Speak with Sergeant Ulka to learn more about the situation on Alcaz Isle.",
                    },
                },
                todo = "Enter the Alcaz Prison and find Commander Folkar.",
            },
            {
                id = 95454, title = "The Honor of the Kor'kron", level = 48, qLevel = 53, faction = "Horde", inside = true, pre = { 95309 },
                where = { Z.DG_ALCAZ, nil, nil, "Commander Folkar", "Inside dungeon" },
                turnin = { Z.DG_ALCAZ, nil, nil, "Perfumed Note", "Inside dungeon" },
                todo = "Look for King Varian Wrynn in Alcaz Prison.",
            },
            {
                id = 95483, title = "Thrall Needs to Know", level = 48, qLevel = 53, faction = "Horde", inside = true, pre = { 96369 },
                where = { Z.DG_ALCAZ, nil, nil, "Commander Folkar", "Inside dungeon" },
                turnin = { Z.ORGRIMMAR, 31.7, 37.8, "Thrall" },
                todo = "Bring word of Varian Wrynn's fate to Thrall in Orgrimmar.",
            },
            {
                id = 96332, title = "A Little Payback", level = 48, qLevel = 53, faction = "Horde", pre = { 95285 },
                where = { Z.DUSTWALLOW, 70.3, 18.9, "Sergeant Ulka" },
                preSteps = {
                    {
                        id = 95284, title = "The Elite of the Elite", level = 48,
                        where = { Z.DUSTWALLOW, 35.2, 30.7, "Nazeer Bloodpike" },
                        turnin = { Z.DUSTWALLOW, 70.3, 18.9, "Sergeant Ulka" },
                        todo = "Find the missing Kor'kron Elites.",
                    },
                    {
                        id = 95285, title = "Right Place, Wrong Time", level = 48,
                        where = { Z.DUSTWALLOW, 70.3, 18.9, "Sergeant Ulka" },
                        todo = "Speak with Sergeant Ulka to learn more about the situation on Alcaz Isle.",
                    },
                },
                todo = "Enter the Alcaz Prison and slay 15 Strashasz Soldiers, 8 Strashaz Enchantresses, and bring the head of Tidemistress Ca'zass to Sergeant Ulka.",
            },
            {
                id = 96334, title = "Blood Red Bandanas", level = 48, qLevel = 53, faction = "Horde", pre = { 95285 },
                where = { Z.DUSTWALLOW, 70.3, 18.9, "Sergeant Ulka" },
                turnin = { Z.ORGRIMMAR, 34.3, 39.4, "Eitrigg" },
                preSteps = {
                    {
                        id = 95284, title = "The Elite of the Elite", level = 48,
                        where = { Z.DUSTWALLOW, 35.2, 30.7, "Nazeer Bloodpike" },
                        turnin = { Z.DUSTWALLOW, 70.3, 18.9, "Sergeant Ulka" },
                        todo = "Find the missing Kor'kron Elites.",
                    },
                    {
                        id = 95285, title = "Right Place, Wrong Time", level = 48,
                        where = { Z.DUSTWALLOW, 70.3, 18.9, "Sergeant Ulka" },
                        todo = "Speak with Sergeant Ulka to learn more about the situation on Alcaz Isle.",
                    },
                },
                todo = "Enter Alcaz Prison and collect 8 Blood Red Bandanas from the human guards there.",
            },
            {
                id = 96335, title = "The Man in the Iron Chains", level = 48, qLevel = 53, faction = "Shared", inside = true,
                where = { Z.DG_ALCAZ, nil, nil, "Mason Connery", "Inside dungeon" },
                todo = "Recover the Alcaz Shackle Key from The Questioner in Alcaz Prison.",
            },
            {
                id = 96337, title = "More Valuable Than Gold", level = 48, qLevel = 53, faction = "Shared", inside = true, pre = { 96335 },
                where = { Z.DG_ALCAZ, nil, nil, "Mason Connery", "Inside dungeon" },
                turnin = { Z.WESTFALL, 43.4, 67.9, "Connery's Trunk" },
                todo = "Use the note provided by Mason Connery to find his hidden treasure.",
            },
            {
                id = 96369, title = "Bad News for Folkar", level = 48, qLevel = 53, faction = "Horde", inside = true, pre = { 95454 },
                where = { Z.DG_ALCAZ, nil, nil, "Perfumed Note", "Inside dungeon" },
                turnin = { Z.DG_ALCAZ, nil, nil, "Commander Folkar", "Inside dungeon" },
                todo = "Report back to Commander Folkar.",
            },
            {
                id = 96376, title = "State Secrets", level = 48, qLevel = 53, faction = "Horde", pre = { 96337 },
                where = { Z.ORGRIMMAR, 32.3, 35.8, "Nazgrel" },
                todo = "Complete State Secrets in Alcaz Prison.",
            },
            {
                id = 96377, title = "State Secrets", level = 48, qLevel = 53, faction = "Alliance", pre = { 96337 },
                where = { Z.STORMWIND, 78.3, 71.1, "Renzik \"The Shiv\"" },
                todo = "Complete State Secrets in Alcaz Prison.",
            },
            {
                id = 96379, title = "State Secrets", level = 48, qLevel = 53, faction = "Shared", pre = { 96337 },
                where = { Z.STV, 28.5, 75.8, "Rix Xizzix" },
                todo = "Complete State Secrets in Alcaz Prison.",
            },
            {
                id = 96381, title = "A Bit of Wet Work", level = 48, qLevel = 53, faction = "Alliance", pre = { 95198 },
                where = { Z.DUSTWALLOW, 63.5, 42.3, "Sully McCleary" },
                preSteps = {
                    {
                        id = 95194, title = "Our Man in Theramore", level = 48,
                        where = { Z.STORMWIND, 78.3, 70.7, "Master Mathias Shaw" },
                        turnin = { Z.DUSTWALLOW, 66.2, 45.1, "Sully McCleary" },
                        todo = "Seek out the SI:7 agent stationed on Theramore Isle.",
                    },
                    {
                        id = 95196, title = "Watch Yer Back", level = 48,
                        where = { Z.DUSTWALLOW, 66.2, 45.1, "Sully McCleary" },
                        turnin = { Z.DUSTWALLOW, 63.5, 42.3, "Sully McCleary" },
                        todo = "Meet Sully McCleary in Dustwallow Marsh and learn more about your mission.",
                    },
                    {
                        id = 95198, title = "The Return of the King?", level = 48,
                        where = { Z.DUSTWALLOW, 63.5, 42.3, "Sully McCleary" },
                        todo = "Use the SI:7 Disguise Kit to eavesdrop on Jaina and her inner circle at the Theramore Mage Tower.",
                    },
                },
                todo = "Enter the Alcaz Prison and slay 15 Strashasz Soldiers, 8 Strashaz Enchantresses, and bring the head of Tidemistress Ca'zass to Sully McCleary.",
            },
            {
                id = 96772, title = "The Dragon's Journal", level = 46, qLevel = 53, faction = "Alliance",
                where = { Z.ALTERAC, 15.3, 73.9, "Archmage Lan'dalock" },
                todo = "Recover Zarla's Journal from the depths of Alcaz Prison.",
            },
        },
    },
    {
        key = "blackmaw",
        name = "Blackmaw Hold",
        levels = "52-60",
        minLevel = 52, maxLevel = 60,
        forever = true,
        where = { Z.AZSHARA, 38.6, 33.2, "Blackmaw Hold gate (north Azshara)", "Timbermaw Hold" },
        quests = {
            {
                id = 92066, title = "The Twin Bears", level = 47, qLevel = 55, faction = "Shared",
                where = { Z.AZSHARA, 41.3, 20.1, "Lorekeeper Nok" },
                todo = "Find the Totem of Ursoc and the Totem of Ursol inside Blackmaw Hold. Then, return them to Lorekeeper Nok at Ursolan.",
            },
            {
                id = 92067, title = "Feeding Time!", level = 45, qLevel = 55, faction = "Shared", inside = true,
                where = { Z.DG_BLACKMAW, nil, nil, "Flesh-Eating Lasher", "Inside dungeon" },
                todo = "Complete Feeding Time! in Blackmaw Hold.",
            },
            {
                id = 92070, title = "A Lost Memento", level = 47, qLevel = 55, faction = "Shared", inside = true, dropStarter = true,
                where = { Z.DG_BLACKMAW, nil, nil, "Drop: Feathered Charm Necklace", "Inside dungeon" },
                turnin = { Z.AZSHARA, 43.2, 18.1, "Unele" },
                todo = "Find the owner of the Feathered Charm Necklace.",
            },
            {
                id = 92343, title = "Get to the Roots of It", level = 45, qLevel = 55, faction = "Horde",
                where = { Z.THUNDERBLUFF, 75.7, 31.6, "Nara Wildmane" },
                todo = "Gather 10 Nordrassil Root Caps inside Blackmaw Hold for Nara Wildmane in Thunder Bluff.",
            },
            {
                id = 92344, title = "Get to the Roots of It", level = 45, qLevel = 55, faction = "Alliance",
                where = { Z.DARNASSUS, 35.4, 8.4, "Mathrengyl Bearwalker" },
                todo = "Gather 10 Nordrassil Root Caps inside Blackmaw Hold for Mathrengyl Bearwalker in Darnassus.",
            },
            {
                id = 92069, title = "Claws That Rend, Tusks that Gore", level = 45, qLevel = 58, faction = "Shared",
                where = { Z.AZSHARA, 42.4, 42.6, "Ogtinc" },
                todo = "Bring the Claws of the Great Bear and the Tusks of the Unbroken to Ogtinc, in Azshara.",
            },
            {
                id = 97173, title = "Blackmaw Magic", level = 52, qLevel = 59, faction = "Alliance",
                where = { Z.ALTERAC, 15.4, 74.1, "Archmage Timear" },
                todo = "Recover a Blackmaw Ritual Totem from Blackmaw Hold.",
            },
            {
                id = 97198, title = "Blackmaw Magic", level = 52, qLevel = 59, faction = "Horde",
                where = { Z.MULGORE, 33.4, 22.6, "Muln Earthfury" },
                todo = "Recover a Blackmaw Ritual Totem from Blackmaw Hold.",
            },
            {
                id = 92065, title = "Blackmaw Reclamation", level = 47, qLevel = 60, faction = "Shared", pre = { 86814 },
                where = { Z.AZSHARA, 42.3, 20.1, "Gatekeeper Rageroar" },
                preSteps = {
                    {
                        id = 86746, title = "The Legashi Threat", level = 47,
                        where = { Z.AZSHARA, 42.0, 38.9, "Ekkal" },
                        todo = "Kill 5 Legashi Satyr, 5 Legashi Rogues, and 5 Legashi Hellcallers for Ekkal at the Ruins of Eldarth.",
                    },
                    {
                        id = 86752, title = "Report to Rageroar", level = 47,
                        where = { Z.AZSHARA, 42.0, 38.9, "Ekkal" },
                        turnin = { Z.AZSHARA, 42.3, 20.1, "Gatekeeper Rageroar" },
                        todo = "Speak with Gatekeeper Rageroar at Ursolan.",
                    },
                    {
                        id = 86791, title = "Missing Blackmaw Scouts", level = 47,
                        where = { Z.AZSHARA, 42.3, 20.1, "Gatekeeper Rageroar" },
                        turnin = { Z.AZSHARA, 63.0, 21.4, "Korsa" },
                        todo = "Find the Blackmaw scouting party near the Legashi camps east of Ursolan.",
                    },
                    {
                        id = 86777, title = "Master Feardred", level = 47,
                        where = { Z.AZSHARA, 63.0, 21.4, "Korsa" },
                        todo = "Kill Master Feardred, and bring his amulet to Korsa.",
                    },
                    {
                        id = 86792, title = "Thinning Their Forces", level = 47,
                        where = { Z.AZSHARA, 63.0, 21.4, "Korsa" },
                        todo = "Kill 6 Legashi Hellraisers, 4 Legashi Soulstealers, and 2 Legashi Blackguards for Korsa outside Legashi Stronghold.",
                    },
                    {
                        id = 86797, title = "Return to Rageroar", level = 47,
                        where = { Z.AZSHARA, 63.0, 21.4, "Korsa" },
                        turnin = { Z.AZSHARA, 42.3, 20.1, "Gatekeeper Rageroar" },
                        todo = "Return to Gatekeeper Rageroar at Ursolan.",
                    },
                    {
                        id = 86798, title = "Timbermaw Reinforcements", level = 47,
                        where = { Z.AZSHARA, 42.3, 20.1, "Gatekeeper Rageroar" },
                        turnin = { Z.FELWOOD, 65.2, 2.7, "Gorn One Eye" },
                        todo = "Speak to Gorn One Eye in Timbermaw Hold and ask him to provide reinforcements.",
                    },
                    {
                        id = 87346, title = "Chieftain Bloodmaw", level = 47,
                        where = { Z.FELWOOD, 65.2, 2.7, "Gorn One Eye" },
                        todo = "Kill Chieftain Bloodmaw and bring his mace to Gorn One Eye in Timbermaw Hold.",
                    },
                    {
                        id = 86814, title = "Blackmaw Counter-Offensive", level = 47,
                        where = { Z.FELWOOD, 65.2, 2.7, "Gorn One Eye" },
                        turnin = { Z.AZSHARA, 42.3, 20.1, "Gatekeeper Rageroar" },
                        todo = "Plant the Timbermaw War Banner at the Legashi Stronghold in Azshara. Kill Prince Halanox, report your victory to Gatekeeper Rageroar at Ursolan.",
                    },
                },
                todo = "Bring Varrox Bleakhoof's Head to Gatekeeper Rageroar at Ursolan.",
            },
            {
                id = 96246, title = "Blackmaw Pouches", level = 55, qLevel = 60, faction = "Shared", pre = { 97327 },
                where = { Z.AZSHARA, 42.0, 38.9, "Ekkal" },
                todo = "Complete Blackmaw Pouches in Blackmaw Hold.",
            },
            {
                id = 97327, title = "Blackmaw Pouches", level = 55, qLevel = 60, faction = "Shared",
                where = { Z.AZSHARA, 42.0, 38.9, "Ekkal" },
                todo = "Enter Blackmaw Hold and recover 5 Blackmaw Pouches for Ekkal at the Ruins of Eldarath in Azshara.",
            },
        },
    },
    {
        key = "shapers",
        name = "The Shaper's Terrace",
        levels = "58-60",
        minLevel = 58, maxLevel = 60,
        forever = true,
        where = { Z.UNGORO, 48.0, 6.0, "The Shaper's Terrace entrance (north Un'Goro)", "North Un'Goro" },
        quests = {
            {
                id = 95790, title = "Digestible Research", level = 55, qLevel = 60, faction = "Alliance", inside = true,
                where = { Z.DG_SHAPERS, nil, nil, "Inside The Shaper's Terrace", "Inside dungeon" },
                turnin = { Z.IRONFORGE, 71.5, 15.7, "Curator Thorius" },
                todo = "Collect 15 Partially Digested Journal Pages from the Shaper's Terrace.",
            },
            {
                id = 95924, title = "Panic at the Digsite", level = 55, qLevel = 60, faction = "Alliance",
                where = { Z.IRONFORGE, 71.5, 15.7, "Curator Thorius" },
                todo = "Slay 6 Ravasaur Matriarchs, 9 Ironhide Ravasaurs and Venomridge in Shaper's Terrace.",
            },
            {
                id = 95925, title = "Mapping the Way Forward", level = 55, qLevel = 60, faction = "Alliance",
                where = { Z.IRONFORGE, 71.5, 15.7, "Curator Thorius" },
                todo = "Find Interesting Landmarks in Shaper's Terrace and fill out the explorer's map at each.",
            },
            {
                id = 95926, title = "The Dark Crystal", level = 55, qLevel = 60, faction = "Horde",
                where = { Z.UNDERCITY, 48.8, 69.3, "Master Apothecary Faranell" },
                todo = "Gather a colorless Drained Crystal Fragment near the Achromatic Crystal in the Shaper's Terrace.",
            },
            {
                id = 95928, title = "Crystalline Elements", level = 55, qLevel = 60, faction = "Horde",
                where = { Z.MULGORE, 35.0, 22.1, "Mayena Earthseeker" },
                todo = "Bring Mayena Earthseeker a Moist Crystal, a Charged Crystal, a Noxious Crystal and a Fiery Crystal from Shaper's Terrace.",
            },
            {
                id = 97049, title = "Essence of Seeping Slimes", level = 55, qLevel = 60, faction = "Horde",
                where = { Z.UNDERCITY, 47.5, 73.3, "Chemist Fuely" },
                todo = "Gather 8 Seeping Slime Essence in the Shaper's Terrace.",
            },
        },
    },
}

-- Merge into FP.Dungeons.LIST in clean level order (Lv 13 -> Lv 60),
-- preserving all 7 hand-crafted endgame dungeons from Dungeons.lua!
local byKey = {}
for _, dg in ipairs(D.LIST) do byKey[dg.key] = dg end
for _, dg in ipairs(EXTRA_DUNGEONS) do
    if not byKey[dg.key] then
        D.LIST[#D.LIST + 1] = dg
        byKey[dg.key] = dg
    end
end

local function parseMinLvl(dg)
    if dg.minLevel then return dg.minLevel end
    local a = tostring(dg.levels or "50"):match("(%d+)")
    return tonumber(a) or 50
end
table.sort(D.LIST, function(a, b)
    local la, lb = parseMinLvl(a), parseMinLvl(b)
    if la ~= lb then return la < lb end
    return (a.name or '') < (b.name or '')
end)
