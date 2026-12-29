-- Offline unit tests for EZGG Collector.lua (LuaJIT 2.1 / Lua 5.1).
-- Usage: luajit tools/test-collector.lua addon/EZGG
local dir = arg[1] or "addon/EZGG"

local printed = {}
local handlers = {}

local FP = {
    db = { collector = { enabled = true } },
    ZONES = {
        [139] = { 1423, "Eastern Plaguelands" },
        [361] = { 1448, "Felwood" },
    },
    Merchant = {
        MapForArea = function(area)
            if area == 139 then return 1423 end
            if area == 361 then return 1448 end
            return nil
        end,
    },
    UI = { Update = function() end },
}
function FP:Print(msg) printed[#printed + 1] = tostring(msg) end
function FP:On(ev, fn, unit)
    handlers[ev] = handlers[ev] or {}
    handlers[ev][#handlers[ev] + 1] = { fn = fn, unit = unit }
    return true
end

local function fire(ev, ...)
    for _, h in ipairs(handlers[ev] or {}) do
        h.fn(ev, ...)
    end
end

-- Mock WoW Forever 1.60.1 globals
local curMap, curX, curY = 1448, 0.3452, 0.5318
local curInstance, curInstType, curInstID, curInstName, curInstMax = false, "none", 0, "", 0
local curQuestTag = nil
local curUnits = {}
local curDist = {} -- [unit] = { [2]=bool, [3]=bool, [4]=bool }
local curMerchant = {}
local curQuestID, curQuestTitle = nil, nil
local curLoot = {}
local secretSet = {}
local fakeTime = 1796800000
local fakeGetTime = 100.0

_G.issecretvalue = function(v) return secretSet[v] == true end
_G.GetBuildInfo = function() return "1.60.1", "69893", "Dec 2026", 16001 end
_G.GetLocale = function() return "enUS" end
_G.time = function() return fakeTime end
_G.GetTime = function() return fakeGetTime end
_G.IsInInstance = function() return curInstance, curInstType end
_G.GetInstanceInfo = function() return curInstName, curInstType, 1, "Normal", curInstMax, false, false, curInstID end
_G.GetQuestTagInfo = function()
    if curQuestTag then return 81, curQuestTag end
    return nil
end
_G.GetSubZoneText = function() return "Bloodvenom Post" end

_G.C_Map = {
    GetBestMapForUnit = function() return curMap end,
    GetPlayerMapPosition = function(m)
        if not curMap or m ~= curMap then return nil end
        return { GetXY = function() return curX, curY end }
    end,
    GetMapInfo = function(m)
        local names = { [1448] = "Felwood", [1423] = "Eastern Plaguelands" }
        return { name = names[m] or ("Map " .. m), parentMapID = 1414 }
    end,
    GetMapWorldSize = function() return 5749.9, 3833.3 end,
}

local curFaction = "Horde"
local curClass, curRace, curPlayerName = "HUNTER", "Orc", "Zugzug"
local curIsTradeTrainer = false

_G.UnitExists           = function(u) return curUnits[u] ~= nil end
_G.UnitIsPlayer         = function(u) return curUnits[u] and curUnits[u].player or false end
_G.UnitPlayerControlled = function(u) return curUnits[u] and curUnits[u].pet or false end
_G.UnitIsDead           = function(u) return curUnits[u] and curUnits[u].dead or false end
_G.UnitIsDeadOrGhost    = function(u) return curUnits[u] and curUnits[u].dead or false end
_G.UnitAffectingCombat  = function(u) return curUnits[u] and curUnits[u].combat or false end
_G.UnitGUID             = function(u) return curUnits[u] and curUnits[u].guid or nil end
_G.UnitName             = function(u)
    if u == "player" then return curPlayerName end
    return curUnits[u] and curUnits[u].name or nil
end
_G.UnitLevel            = function(u)
    if u == "player" then return 56 end
    return curUnits[u] and curUnits[u].level or nil
end
_G.UnitClassification   = function(u) return curUnits[u] and curUnits[u].cls or "normal" end
_G.UnitCreatureType     = function(u) return curUnits[u] and curUnits[u].ctype or "Humanoid" end
_G.UnitFactionGroup     = function() return curFaction end
_G.UnitClass            = function() return curClass, curClass end
_G.UnitRace             = function() return curRace, curRace end
_G.GetRealmName         = function() return "Cannons" end
_G.IsTradeskillTrainer  = function() return curIsTradeTrainer end
_G.UnitFactionGroup     = function() return curFaction end
_G.UnitClass            = function() return curClass, curClass end
_G.UnitRace             = function() return curRace, curRace end
_G.GetRealmName         = function() return "Cannons" end
_G.IsTradeskillTrainer  = function() return curIsTradeTrainer end
_G.UnitReaction         = function(u) return curUnits[u] and curUnits[u].react or 4 end
_G.CheckInteractDistance = function(u, idx) return curDist[u] and curDist[u][idx] or false end
_G.IsItemInRange        = function() return false end

_G.GetMerchantNumItems = function() return #curMerchant end
_G.GetMerchantItemLink = function(i) return curMerchant[i] end
-- Slot details: curShop[i] = { price, stack, avail (-1 = unlimited), costs = { {value, link, name}, ... } }
local curShop = {}
_G.GetMerchantItemInfo = function(i)
    local s = curShop[i]; if not s then return nil end
    return "Item " .. i, nil, s[1], s[2], s[3], true, true, s.costs ~= nil
end
_G.GetMerchantItemCostInfo = function(i) return curShop[i] and curShop[i].costs and #curShop[i].costs or 0 end
_G.GetMerchantItemCostItem = function(i, j)
    local c = curShop[i].costs[j]; return nil, c[1], c[2], c[3]
end

_G.GetQuestID    = function() return curQuestID end
_G.GetTitleText  = function() return curQuestTitle end

_G.GetNumLootItems = function() return #curLoot end
_G.GetLootSlotLink = function(i) return curLoot[i] and curLoot[i].link or nil end
_G.GetLootSourceInfo = function(i)
    local s = curLoot[i] and curLoot[i].src
    if s then return s, 1 end
    return nil
end

local chunk, err = loadfile(dir .. "/Collector.lua")
assert(chunk, err)
chunk("EZGG", FP)
local C = FP.Collector
assert(C, "FP.Collector missing")

fire("PLAYER_LOGIN")

-- 1. Distant target (>28 yd) records metadata ONLY, no coordinates
curUnits.target = { guid = "Creature-0-1-1-1-11554-000001", name = "Bale", level = 55, cls = "elite", ctype = "Humanoid", react = 5 }
curDist.target = { [2] = false, [3] = false, [4] = false }
fire("PLAYER_TARGET_CHANGED")

local db = C.DB()
assert(db.npcs[11554], "distant NPC should still record metadata")
assert(db.npcs[11554].n == "Bale")
assert(db.npcs[11554].c == "elite")
assert(db.npcs[11554].rh == 5, "Horde reaction stored in rh")
assert(db.npcs[11554].s == nil, "distant NPC must NOT record player coordinates")

-- 1b. Switching to an Alliance alt preserves Horde reaction & records Alliance reaction separately
curFaction = "Alliance"
curUnits.target = { guid = "Creature-0-1-1-1-11554-000099", name = "Bale", level = 55, cls = "elite", ctype = "Humanoid", react = 2 }
fire("PLAYER_TARGET_CHANGED")
assert(db.npcs[11554].rh == 5 and db.npcs[11554].ra == 2, "both Horde & Alliance reactions preserved across alts")
curFaction = "Horde"
curUnits.target = { guid = "Creature-0-1-1-1-11554-000001", name = "Bale", level = 55, cls = "elite", ctype = "Humanoid", react = 5 }

-- 2. Move within ~28 yd -> records near (acc = 2)
curDist.target = { [2] = false, [3] = false, [4] = true }
fire("PLAYER_TARGET_CHANGED")
assert(db.npcs[11554].s and db.npcs[11554].s[1448] and #db.npcs[11554].s[1448] == 1)
assert(db.npcs[11554].s[1448][1][3] == 2, "expected acc=2 (near)")

-- 3. Walk up close (<=10 yd) and move slightly -> upgrades existing nearby point to acc = 1!
curX, curY = 0.3470, 0.5325
curDist.target = { [2] = true, [3] = true, [4] = true }
fire("PLAYER_TARGET_CHANGED")
assert(#db.npcs[11554].s[1448] == 1, "close upgrade should merge with near point")
assert(db.npcs[11554].s[1448][1][3] == 1, "expected upgraded acc=1 (exact)")
assert(db.npcs[11554].s[1448][1][1] == 34.7, "expected updated exact x")

-- 4. Second distinct spawn far away creates a second entry
curX, curY = 0.4200, 0.6100
curUnits.target = { guid = "Creature-0-1-1-1-11554-000002", name = "Bale", level = 56 }
fire("PLAYER_TARGET_CHANGED")
assert(#db.npcs[11554].s[1448] == 2, "distinct spawn should append")
assert(db.npcs[11554].l == 55 and db.npcs[11554].lh == 56, "level range should expand")

-- 5. Vendor recording
curX, curY = 0.3480, 0.5310
curUnits.npc = { guid = "Creature-0-1-1-1-11557-000001", name = "Meilosh", level = 55 }
curMerchant = { "|cff1eff00|Hitem:15759::::::::60:::::::|h[Pattern: Warbear Woolies]|h|r", "|cffffffff|Hitem:4599::::::::60:::::::|h[Cured Ham Steak]|h|r" }
fire("MERCHANT_SHOW")
assert(db.npcs[11557] and db.npcs[11557].v == true)
assert(db.npcs[11557].sells[15759] == true and db.npcs[11557].sells[4599] == true, "no slot details: just 'sold here'")

-- 5b. Vendor prices, stack size, limited stock and token/currency costs
curShop = { { 12000, 1, 1 }, { 400, 5, -1 } }
fire("MERCHANT_SHOW")
local woolies, ham = db.npcs[11557].sells[15759], db.npcs[11557].sells[4599]
assert(type(woolies) == "table" and woolies.p == 12000 and woolies.lim == 1 and not woolies.q, "old 'true' entry upgraded with price and limited stock")
assert(ham.p == 400 and ham.q == 5 and ham.lim == nil, "stack of 5, unlimited")
-- Bought the pattern (stock 0) at a reputation discount: keeps the full price and the stock seen
curShop = { { 10800, 1, 0 }, { 400, 5, -1 } }
fire("MERCHANT_SHOW")
woolies = db.npcs[11557].sells[15759]
assert(woolies.p == 12000 and woolies.lim == 1, "discount and sold-out stock don't overwrite what was seen")
-- Token vendor (Reals are an item) and a currency cost alongside gold
curUnits.npc = { guid = "Creature-0-1-1-1-262626-000001", name = "Pix Xizzix", level = 60 }
curMerchant = { "|cffa335ee|Hitem:226500::::::::60:::::::|h[Something Shiny]|h|r", "|cffffffff|Hitem:13444::::::::60:::::::|h[Major Mana Potion]|h|r" }
curShop = {
    { 0, 1, -1, costs = { { 25, "|cffffffff|Hitem:226404::::::::60:::::::|h[Undermine Real]|h|r", nil } } },
    { 5000, 1, -1, costs = { { 75, "|cff00ccff|Hcurrency:1901|h[Honor]|h|r", "Honor" } } },
}
fire("MERCHANT_SHOW")
local shiny, mana = db.npcs[262626].sells[226500], db.npcs[262626].sells[13444]
assert(shiny.p == nil and shiny.c[1].item == 226404 and shiny.c[1].n == 25, "Reals cost recorded as an item")
assert(mana.p == 5000 and mana.c[1].cur == 1901 and mana.c[1].n == 75, "gold plus a currency cost")
assert(C.SameOffer(mana, C.ReadMerchantSlot(2, mana)), "an unchanged slot compares equal (no needless rewrite)")
curShop = {}

-- 6. Quest giver & GameObject quest starter + class/race/faction tracking & trainer tagging
curQuestID, curQuestTitle = 4903, "Warlord's Command"
curUnits.npc = { guid = "Creature-0-1-1-1-9077-000001", name = "Warlord Goretooth", level = 60 }
fire("QUEST_DETAIL")
assert(db.quests[4903] and db.quests[4903].t == "Warlord's Command")
assert(db.quests[4903].s.kind == "npc" and db.quests[4903].s.id == 9077)
assert(db.quests[4903].cls.HUNTER == true and db.quests[4903].races.Orc == true and db.quests[4903].fac.Horde == true)
assert(db.npcs[9077].q == true)
assert(db.chars == nil, "collector must NOT store character or realm names (strictly anonymous)")

-- Switch to a Mage alt -> same quest adds MAGE without losing HUNTER; class trainer tags MAGE!
curClass, curRace, curPlayerName = "MAGE", "Scourge", "Frosty"
fire("PLAYER_LOGIN")
fire("QUEST_DETAIL")
assert(db.quests[4903].cls.HUNTER == true and db.quests[4903].cls.MAGE == true)
assert(db.chars == nil, "collector must remain strictly anonymous across alts")
curIsTradeTrainer = false
curUnits.npc = { guid = "Creature-0-1-1-1-5885-000001", name = "Deino", level = 60 }
fire("TRAINER_SHOW")
assert(db.npcs[5885].tr == true and db.npcs[5885].trCls.MAGE == true)
curClass, curRace, curPlayerName = "HUNTER", "Orc", "Zugzug"

curQuestID, curQuestTitle = 5000, "Wanted Poster"
curUnits.npc = { guid = "GameObject-0-1-1-1-175001-000001", name = "Wanted Poster" }
fire("QUEST_DETAIL")
assert(db.quests[5000].s.kind == "obj" and db.quests[5000].s.id == 175001)
assert(db.objects[175001] and db.objects[175001].k == "quest")

-- 7. Loot recording + corpse GUID dedup + GameObject loot + anti-kite spawn hygiene
curLoot = {
    { link = "|cffffffff|Hitem:11511::::::::60:::::::|h[Cenarion Beacon]|h|r", src = "Creature-0-1-1-1-7100-000099" },
    { link = "|cff1eff00|Hitem:13465::::::::60:::::::|h[Mountain Silversage]|h|r", src = "GameObject-0-1-1-1-176587-000077" },
}
fire("LOOT_READY")
fire("LOOT_READY") -- re-opening same corpse must NOT double-count!
assert(db.npcs[7100].kills == 1, "reopened corpse must not double-count kills")
assert(db.npcs[7100].drops[11511] == 1, "reopened corpse must not double-count drops")
assert(db.npcs[7100].s[1448][1][3] == 3, "corpse-only loot must be tagged tier 3 (loot fallback)")
assert(db.objects[176587] and db.objects[176587].drops[13465] == 1)
assert(db.objects[176587].s[1448][1][3] == 1, "GameObject loot stays tier 1 (exact)")

-- 7b. In-combat / kited mob must NOT record coordinates; looting a mob already seen alive must NOT add kited death spot!
curX, curY = 0.6000, 0.7000
curUnits.target = { guid = "Creature-0-1-1-1-7200-000001", name = "Hyjal Elite", level = 60, cls = "elite", combat = true }
curDist.target = { [2] = true, [3] = true, [4] = true }
fire("PLAYER_TARGET_CHANGED")
assert(db.npcs[7200] and db.npcs[7200].n == "Hyjal Elite", "in-combat mob still records metadata")
assert(db.npcs[7200].s == nil, "in-combat kited mob must NOT record coordinates")

-- Now spot a second Hyjal Elite alive & out-of-combat at its real camp (50, 50), then kite & loot it at (75, 75)
curX, curY = 0.5000, 0.5000
curUnits.target = { guid = "Creature-0-1-1-1-7200-000002", name = "Hyjal Elite", level = 60, cls = "elite", combat = false }
fire("PLAYER_TARGET_CHANGED")
assert(db.npcs[7200].s and #db.npcs[7200].s[1448] == 1 and db.npcs[7200].s[1448][1][3] == 1)
curX, curY = 0.7500, 0.7500
curLoot = { { link = "|cffffffff|Hitem:11511::::::::60:::::::|h[Cenarion Beacon]|h|r", src = "Creature-0-1-1-1-7200-000002" } }
curUnits.target.dead = true -- killed, then looted
fire("LOOT_READY")
assert(#db.npcs[7200].s[1448] == 1, "looting a mob already captured alive must NOT smear its kited corpse spot")
assert(db.npcs[7200].kills == 1 and db.npcs[7200].drops[11511] == 1)

-- 7c. Spotting an idle alive mob near an old tier-3 corpse spot upgrades & replaces the corpse spot!
curX, curY = 0.3550, 0.5350 -- within 2.5% of 7100's tier-3 corpse at (34.8, 53.1)
curUnits.target = { guid = "Creature-0-1-1-1-7100-000100", name = "Deadwood Mob", level = 55, combat = false }
fire("PLAYER_TARGET_CHANGED")
assert(#db.npcs[7100].s[1448] == 1 and db.npcs[7100].s[1448][1][3] == 1, "alive idle spawn must upgrade & replace nearby tier-3 corpse spot")

-- 7d. Pick Pocket: loot from a living mob is not a kill/drop, and its corpse still counts later.
curUnits.target = { guid = "Creature-0-1-1-1-7300-000001", name = "Shadowforge Ambusher", level = 52, combat = false }
fire("PLAYER_TARGET_CHANGED")
fire("UNIT_SPELLCAST_SENT", "player", "Shadowforge Ambusher", nil, 921)
fire("UNIT_SPELLCAST_SUCCEEDED", "player", nil, 921)
curLoot = { { link = "|cffffffff|Hitem:5432::::::::60:::::::|h[Hickory Shortbow]|h|r", src = "Creature-0-1-1-1-7300-000001" } }
fire("LOOT_READY")
assert(db.npcs[7300].kills == nil, "pick-pocketing must not count a kill")
assert(db.npcs[7300].drops == nil, "pick-pocketed items must not be recorded as drops")
assert(db.npcs[7300].picks == 1 and db.npcs[7300].pickDrops[5432] == 1, "pick-pocket loot kept in its own fields")
fakeGetTime = fakeGetTime + 30
curUnits.target.dead = true
curLoot = { { link = "|cffffffff|Hitem:11511::::::::60:::::::|h[Cenarion Beacon]|h|r", src = "Creature-0-1-1-1-7300-000001" } }
fire("LOOT_READY")
assert(db.npcs[7300].kills == 1 and db.npcs[7300].drops[11511] == 1,
    "the corpse of a pick-pocketed mob is still counted when looted")
fire("LOOT_READY")
assert(db.npcs[7300].kills == 1, "reopened corpse after a pick-pocket still not double-counted")

-- 7e. No cast event seen: loot whose source is your living target is still treated as a pick-pocket.
curUnits.target = { guid = "Creature-0-1-1-1-7300-000002", name = "Shadowforge Ambusher", level = 52 }
curLoot = { { link = "|cffffffff|Hitem:5432::::::::60:::::::|h[Hickory Shortbow]|h|r", src = "Creature-0-1-1-1-7300-000002" } }
fire("LOOT_READY")
assert(db.npcs[7300].kills == 1 and db.npcs[7300].picks == 2 and db.npcs[7300].pickDrops[5432] == 2,
    "loot from a living target is a pick-pocket")

-- 8. Gather spellcast capture
fire("UNIT_SPELLCAST_SENT", "player", "Dreamfoil", nil, 2366)
fire("UNIT_SPELLCAST_SUCCEEDED", "player", nil, 2366)
assert(db.objects["name:dreamfoil"] and db.objects["name:dreamfoil"].k == "herb")

-- 9. Midnight 12.0 secret values are safely ignored
local secretGUID = "Creature-0-1-1-1-99999-000001"
secretSet[secretGUID] = true
curUnits.target = { guid = secretGUID, name = "Secret Mob", level = 60 }
fire("PLAYER_TARGET_CHANGED")
assert(db.npcs[99999] == nil, "secret GUID must be ignored")

-- 10. Manual stamp
curUnits.target = { guid = "Creature-0-1-1-1-11557-000001", name = "Meilosh", level = 55 }
assert(C.Stamp("looks shifted east") == true)
assert(#db.pins == 1 and db.pins[1].note == "looks shifted east" and db.pins[1].npc == 11557)

-- 11. Drift analyzer vs mock QuestieDB (consistent shift in EPL, aligned in Felwood)
C.Reset()
curMap = 1423 -- Eastern Plaguelands (shifted consistently by dx=-2.0, dy=-4.0)
local eplNPCs = {
    { id = 1001, fx = 50.0, fy = 50.0, qx = 52.0, qy = 54.0 },
    { id = 1002, fx = 30.0, fy = 40.0, qx = 32.1, qy = 43.9 },
    { id = 1003, fx = 70.0, fy = 60.0, qx = 71.9, qy = 64.1 },
}
for _, e in ipairs(eplNPCs) do
    curX, curY = e.fx / 100, e.fy / 100
    curUnits.npc = { guid = "Creature-0-1-0-139-" .. e.id .. "-000001", name = "EPL NPC " .. e.id, level = 60 }
    fire("GOSSIP_SHOW")
end
curMap = 1448 -- Felwood (aligned)
curX, curY = 0.350, 0.530
curUnits.npc = { guid = "Creature-0-1-1-361-2001-000001", name = "Felwood NPC", level = 55 }
fire("GOSSIP_SHOW")

_G.LibQuestieDB = {
    Npc = {
        spawns = function(id)
            for _, e in ipairs(eplNPCs) do
                if e.id == id then return { [139] = { { e.qx, e.qy } } } end
            end
            if id == 2001 then return { [361] = { { 35.1, 52.9 } } } end
            return nil
        end,
    },
}

local drift = C.AnalyzeDrift(2.0)
assert(drift and drift.matched == 4, "expected 4 matched exact spots")
assert(#drift.zones == 2)
assert(drift.zones[1].mapID == 1423, "EPL should sort first by highest avgDist")
assert(drift.zones[1].consistent == true, "EPL must be flagged as CONSISTENT SHIFT")
assert(math.abs(drift.zones[1].avgDX - (-2.0)) < 0.05)
assert(math.abs(drift.zones[1].avgDY - (-4.0)) < 0.05)
assert(drift.zones[2].mapID == 1448 and drift.zones[2].consistent == false)
assert(#drift.outliers == 3)

-- 12. Dungeon & PvP Battleground activity tagging (records instance ID/type + quest tag, skips map coords)
curInstance, curInstType, curInstID, curInstName, curInstMax = true, "party", 230, "Blackrock Depths", 5
curUnits.target = { guid = "Creature-0-1-230-0-9956-000001", name = "Shadowforge Flame Keeper", level = 55, cls = "elite", combat = false }
curDist.target = { [2] = true, [3] = true, [4] = true }
fire("PLAYER_TARGET_CHANGED")
local brdDB = C.DB()
assert(brdDB.instances[230] and brdDB.instances[230].type == "party" and brdDB.instances[230].name == "Blackrock Depths")
assert(brdDB.npcs[9956] and brdDB.npcs[9956].inst and brdDB.npcs[9956].inst[230] == true)
assert(brdDB.npcs[9956].s == nil, "dungeon mobs must not record open-world map coords")

curInstance, curInstType, curInstID, curInstName, curInstMax = true, "pvp", 30, "Alterac Valley", 40
curQuestID, curQuestTitle, curQuestTag = 7161, "Proving Grounds", "PvP"
curUnits.npc = { guid = "Creature-0-1-30-0-13257-000001", name = "Warmaster Laggrond", level = 60 }
fire("QUEST_DETAIL")
assert(brdDB.instances[30] and brdDB.instances[30].type == "pvp" and brdDB.instances[30].max == 40)
assert(brdDB.quests[7161].act == "pvp" and brdDB.quests[7161].inst == 30 and brdDB.quests[7161].tag == "PvP")
assert(brdDB.quests[7161].s.act == "pvp" and brdDB.quests[7161].s.inst == 30)
curInstance, curInstType, curInstID, curInstName, curInstMax, curQuestTag = false, "none", 0, "", 0, nil

-- 13. Server-verified GOSSIP_SHOW quest availability & phantom QuestieDB marker detection!
local mockAvail = {
    { questID = 8001, title = "Real Available Quest", questLevel = 55, repeatable = false, frequency = 0 },
}
local mockDone = { [8002] = true }
local mockOnQuest = { [8003] = true }
_G.C_GossipInfo = { GetAvailableQuests = function() return mockAvail end }
_G.C_QuestLog = {
    IsQuestFlaggedCompleted = function(id) return mockDone[id] == true end,
    IsOnQuest = function(id) return mockOnQuest[id] == true end,
}
_G.LibQuestieDB.Npc.questStarts = function(id)
    if id == 4001 then return { 8001, 8002, 8003, 8004 } end -- 8004 is NOT offered, NOT done, NOT in log -> phantom!
    return nil
end
curMap, curX, curY = 1448, 0.35, 0.53
curUnits.npc = { guid = "Creature-0-1-1-361-4001-000001", name = "Quest Giver Bob", level = 60 }
fire("GOSSIP_SHOW")
local pdb = C.DB()
assert(pdb.quests[8001] and pdb.quests[8001].offered == true and pdb.quests[8001].minLvlSeen == 56,
    "Server-offered quest records offered=true & minLvlSeen")
assert(pdb.npcs[4001].offers and pdb.npcs[4001].offers[8001] == true, "NPC records offered quest ID")
assert(pdb.phantom[8002] == nil and pdb.phantom[8003] == nil, "Completed & in-log quests must NOT be flagged phantom")
assert(pdb.phantom[8004] and pdb.phantom[8004].npc == 4001 and pdb.phantom[8004].maxLvl == 56,
    "Un-offered QuestieDB quest gets logged in db.phantom")

-- Later when 8004 becomes offered (e.g. after prereq/level up), it clears from db.phantom cleanly!
mockAvail[#mockAvail + 1] = { questID = 8004, title = "Now Unlocked Quest", questLevel = 58 }
fire("GOSSIP_SHOW")
assert(pdb.phantom[8004] == nil and pdb.quests[8004].offered == true and pdb.quests[8004].unlockedAtLvl == 56,
    "Once server offers a previously gated quest, it clears from db.phantom")

-- 14. Readable preview & JSON export formatting (strictly anonymous!)
local readable = C.FormatReadable(40)
assert(type(readable) == "string" and readable:find("ZERO personal info", 1, true), "readable preview must include privacy header")
assert(readable:find("Quest Giver Bob", 1, true), "readable preview must list recorded NPCs")
assert(not readable:find("Zugzug", 1, true) and not readable:find("Frosty", 1, true) and not readable:find("Cannons", 1, true),
    "readable preview must NEVER contain character or realm names")

local exported = C.FormatExport()
assert(type(exported) == "string" and exported:sub(1, 1) == "{" and exported:sub(-1) == "}", "JSON export must be a valid JSON object")
assert(exported:find('"format":"ezgg-forever-world-v1"', 1, true), "JSON export must include format version")
assert(exported:find('"Quest Giver Bob"', 1, true), "JSON export must contain recorded NPCs")
assert(not exported:find("Zugzug", 1, true) and not exported:find("Frosty", 1, true) and not exported:find("Cannons", 1, true),
    "JSON export must NEVER leak character or realm names")

-- 14b. Disenchanting: which item, how often, and what came out
do
    local timers = {}
    function FP:Schedule(key, _, fn) timers[key] = fn end
    local function runTimers() local t = timers; timers = {}; for _, fn in pairs(t) do fn() end end

    -- bags[slot] = item in bag 0
    local bags = {}
    local function gear(id, name, q, class, guid)
        return { itemID = id, quality = q, hyperlink = "|cff1eff00|Hitem:" .. id .. "::::|h[" .. name .. "]|h|r", class = class, guid = guid }
    end
    _G.C_Container = {
        GetContainerNumSlots = function(bag) return bag == 0 and 8 or 0 end,
        GetContainerItemInfo = function(bag, slot) return bag == 0 and bags[slot] or nil end,
    }
    _G.ItemLocation = { CreateFromBagAndSlot = function(_, bag, slot) return { bag = bag, slot = slot } end }
    _G.C_Item = {
        GetItemInfoInstant = function(id)
            for _, it in pairs(bags) do if it.itemID == id then return id, "", "", "", 0, it.class, 0 end end
        end,
        GetDetailedItemLevelInfo = function() return 45 end,
        GetItemGUID = function(loc) return bags[loc.slot] and bags[loc.slot].guid end,
    }
    _G.GetLootSlotInfo = function(i) return "icon", "name", curLoot[i] and curLoot[i].qty or 1 end
    local function mat(id, qty, src) return { link = "|cffffffff|Hitem:" .. id .. "::::|h[Mat]|h|r", qty = qty, src = src } end
    local function cast(target, castID) fire("UNIT_SPELLCAST_SENT", "player", target, castID or "Cast-1", 13262) end
    curUnits, curLoot = {}, {}
    local d = C.DB()

    -- The loot names its own source item.
    bags = { gear(9001, "Green Robe", 2, 4, "Item-1-0-AA"), gear(9002, "Blue Axe", 3, 2, "Item-1-0-BB"), gear(8000, "Grey Cloth", 0, 7, "Item-1-0-CC") }
    cast("")
    curLoot = { mat(11176, 3, "Item-1-0-AA"), mat(14343, 1, "Item-1-0-AA") }
    fire("LOOT_READY"); fire("LOOT_READY") -- the same window twice is one disenchant
    fire("LOOT_CLOSED")
    local r = d.disenchants[9001]
    assert(r and r.n == 1 and r.q == 2 and r.l == 45 and r.c == 4 and r.t == "Green Robe", "disenchanted item is recorded with its quality, level and class")
    assert(r.m[11176][1] == 1 and r.m[11176][2] == 3 and r.m[14343][2] == 1, "materials are recorded with their amounts")

    -- No source from the game: the cast's target name settles it.
    cast("Green Robe")
    curLoot = { mat(11176, 2) }
    fire("LOOT_READY"); fire("LOOT_CLOSED")
    assert(r.n == 2 and r.m[11176][1] == 2 and r.m[11176][2] == 5, "second disenchant of the same item adds up")

    -- Neither: the one item that is now gone or locked.
    cast(nil)
    bags[2] = nil
    curLoot = { mat(14344, 1) }
    fire("LOOT_READY"); fire("LOOT_CLOSED")
    assert(d.disenchants[9002] and d.disenchants[9002].n == 1, "item that left the bags is the one disenchanted")

    -- Nothing to tell them apart: counted as unclear, not guessed.
    bags = { gear(9003, "A", 2, 4, "Item-1-0-DD"), gear(9004, "B", 2, 4, "Item-1-0-EE") }
    cast(nil)
    fire("LOOT_READY"); fire("LOOT_CLOSED")
    assert(not d.disenchants[9003] and not d.disenchants[9004] and d.meta.disenchantsUnknown == 1, "an unclear disenchant isn't pinned on an item")

    -- Pressing it again mid-cast "fails" with another cast ID and must not lose the real one; a real cancel does.
    cast("A", "Cast-7")
    fire("UNIT_SPELLCAST_FAILED", "player", "Cast-8", 13262)
    fire("LOOT_READY"); fire("LOOT_CLOSED")
    assert(d.disenchants[9003] and d.disenchants[9003].n == 1, "a repeated key press doesn't cancel the disenchant")
    cast("B", "Cast-9")
    fire("UNIT_SPELLCAST_INTERRUPTED", "player", "Cast-9", 13262)
    curLoot = { { link = "|cffffffff|Hitem:14047::::|h[Runecloth]|h|r", src = "Creature-0-1-1-1-7400-000001" } }
    fire("LOOT_READY"); fire("LOOT_CLOSED")
    assert(not d.disenchants[9004] and d.npcs[7400].kills == 1, "a cancelled disenchant leaves the next corpse alone")

    -- A creature looted while a disenchant is pending is still a creature.
    cast("B", "Cast-10")
    curLoot[1].src = "Creature-0-1-1-1-7400-000002"
    fire("LOOT_READY"); fire("LOOT_CLOSED")
    assert(d.npcs[7400].kills == 2 and not d.disenchants[9004], "creature loot is never taken for a disenchant")
    fire("UNIT_SPELLCAST_INTERRUPTED", "player", "Cast-10", 13262)

    -- 14c. Drop chances: solo kills only, empty corpses included
    local lootable, grouped, tapped = {}, false, false
    _G.CanLootUnit = function(guid) return lootable[guid] == true, lootable[guid] == true end
    _G.IsInGroup = function() return grouped end
    _G.UnitIsTapDenied = function() return tapped end
    local function kill(n, hasLoot, unseen)
        local guid = "Creature-0-1-1-1-7500-" .. string.format("%06d", n)
        curUnits.target = not unseen and { guid = guid, name = "Satyr", level = 50, dead = true } or nil
        lootable[guid] = hasLoot
        fire("PARTY_KILL", "Player-1-1", guid)
        fakeGetTime = fakeGetTime + 1.6; runTimers()
        fakeGetTime = fakeGetTime + 1.6; runTimers()
        return guid
    end
    local function loot(guid, ...)
        curLoot = {}
        for i, id in ipairs({ ... }) do curLoot[i] = { link = "|cffffffff|Hitem:" .. id .. "::::|h[x]|h|r", src = guid } end
        fire("LOOT_READY"); fire("LOOT_CLOSED")
    end
    local g1 = kill(1, true)
    assert(not (d.npcs[7500] and d.npcs[7500].rate), "a corpse with loot isn't counted until you loot it")
    loot(g1, 14047, 14047, 8952)
    local rate = d.npcs[7500].rate
    assert(rate.n == 1 and rate.none == 0 and rate.drops[14047] == 1 and rate.drops[8952] == 1, "two stacks on one corpse are one drop")
    local g2 = kill(2, false)
    assert(rate.n == 2 and rate.none == 1 and d.npcs[7500].kills == 1, "an empty corpse counts for chances, not as a looted corpse")

    -- Skinning that empty corpse: leather isn't a drop. Nor on a corpse EZGG hadn't seen die.
    loot(g2, 8170)
    assert(rate.n == 2 and not rate.drops[8170] and not d.npcs[7500].drops[8170], "leather from an empty corpse isn't a drop")
    fire("UNIT_SPELLCAST_SUCCEEDED", "player", nil, 10768)
    loot("Creature-0-1-1-1-7500-000099", 8170)
    assert(d.npcs[7500].kills == 1 and not d.npcs[7500].drops[8170], "a skinning window is never loot")
    loot("Creature-0-1-1-1-7500-000098", 8952)
    assert(d.npcs[7500].kills == 2 and rate.n == 2, "the next corpse counts again, but only solo kills EZGG saw go into the chances")

    -- Kills that can't be judged fairly stay out.
    grouped = true;  kill(3, false); grouped = false
    tapped = true;   kill(4, false); tapped = false
    kill(5, false, true)
    assert(rate.n == 2 and rate.none == 1, "group kills, other players' mobs and unseen kills are left out")

    local st = C.Stats()
    assert(st.soloKills == 2 and st.emptyKills == 1 and st.disenchants == 4 and st.disenchantsUnknown == 1, "stats count solo kills and disenchants")
    assert(C.FormatExport():find('"disenchants":{', 1, true) and C.FormatReadable(5):find("4 disenchants", 1, true), "export and preview include disenchants")
end

-- 15. Disabled collector ignores events
C.SetEnabled(false)
curUnits.npc = { guid = "Creature-0-1-1-361-3001-000001", name = "Ignored NPC", level = 55 }
fire("GOSSIP_SHOW")
assert(C.DB().npcs[3001] == nil, "disabled collector must not record")

print("OK: all Collector unit tests passed!")
