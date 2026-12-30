-- EZGG: items not to sell. Quest turn-ins (items your quests still need),
-- the item each Craftsman's Writ you carry asks for, and craft-goal materials.
-- Marks them on tooltips and in the default bags, and if one is sold anyway,
-- warns and offers to buy it back.
local _, FP = ...
local K = {}
FP.Keep = K

local function cfg() return FP.db and FP.db.keep or {} end

local function lockedDB()
    FP.db = FP.db or {}
    FP.db.keep = FP.db.keep or {}
    FP.db.keep.locked = FP.db.keep.locked or {}
    return FP.db.keep.locked
end

local function unlockedAutoDB()
    FP.db = FP.db or {}
    FP.db.keep = FP.db.keep or {}
    FP.db.keep.unlockedAuto = FP.db.keep.unlockedAuto or {}
    return FP.db.keep.unlockedAuto
end

-- Essential profession tools & cooldown catalysts auto-locked for your known professions.
-- Players can override any individual tool via /ezgg unlock [item] or Gear & Macros -> Locked Items.
local PROFESSION_TOOLS = {
    -- Leatherworking (165)
    [15846]  = { prof = 165, name = "Leatherworking", why = "Leatherworking Tool: Salt Shaker — 3-day cooldown for Refined Deeprock Salt" },
    -- Skinning (393)
    [7005]   = { prof = 393, name = "Skinning",       why = "Skinning Tool: Required to skin beasts" },
    [12709]  = { prof = 393, name = "Skinning",       why = "Skinning Tool: Finkle's Skinner (+10 Skinning)" },
    [19901]  = { prof = 393, name = "Skinning",       why = "Skinning Tool: Zulian Slicer (+10 Skinning)" },
    -- Alchemy (171)
    [9149]   = { prof = 171, name = "Alchemy",        why = "Alchemy Tool: Philosopher's Stone — required for all Transmutes" },
    [13503]  = { prof = 171, name = "Alchemy",        why = "Alchemy Tool: Alchemist's Stone — counts as Philosopher's Stone for Transmutes" },
    -- Engineering (202)
    [6219]   = { prof = 202, name = "Engineering",    why = "Engineering Tool: Arclight Spanner — required for Engineering crafts" },
    [10498]  = { prof = 202, name = "Engineering",    why = "Engineering Tool: Gyromatic Micro-Adjustor — required for high-level Engineering" },
    -- Blacksmithing (164)
    [5956]   = { prof = 164, name = "Blacksmithing",  why = "Blacksmithing Tool: Required for Blacksmithing crafts" },
    [285279] = { prof = 164, name = "Blacksmithing",  why = "Blacksmithing Tool: Cracked Blacksmith Hammer" },
    [285280] = { prof = 164, name = "Blacksmithing",  why = "Blacksmithing Tool: Mithril Blacksmith Hammer" },
    [285281] = { prof = 164, name = "Blacksmithing",  why = "Blacksmithing Tool: Arcanite Blacksmith Hammer" },
    -- Mining (186)
    [2901]   = { prof = 186, name = "Mining",         why = "Mining Tool: Required to mine ore veins" },
    -- Enchanting (333)
    [6218]   = { prof = 333, name = "Enchanting",     why = "Enchanting Tool: Runed Copper Rod" },
    [6339]   = { prof = 333, name = "Enchanting",     why = "Enchanting Tool: Runed Silver Rod" },
    [11130]  = { prof = 333, name = "Enchanting",     why = "Enchanting Tool: Runed Golden Rod" },
    [11145]  = { prof = 333, name = "Enchanting",     why = "Enchanting Tool: Runed Truesilver Rod" },
    [16207]  = { prof = 333, name = "Enchanting",     why = "Enchanting Tool: Runed Arcanite Rod — required for endgame enchants" },
    -- Cooking (185)
    [4470]   = { prof = 185, name = "Cooking",        why = "Cooking Tool: Flint and Tinder — needed for Basic Campfire" },
    -- Fishing (356)
    [6256]   = { prof = 356, name = "Fishing",        why = "Fishing Tool: Fishing Pole" },
    [6365]   = { prof = 356, name = "Fishing",        why = "Fishing Tool: Strong Fishing Pole (+5 Fishing)" },
    [6366]   = { prof = 356, name = "Fishing",        why = "Fishing Tool: Darkwood Fishing Pole (+15 Fishing)" },
    [6367]   = { prof = 356, name = "Fishing",        why = "Fishing Tool: Big Iron Fishing Pole (+20 Fishing)" },
    [12225]  = { prof = 356, name = "Fishing",        why = "Fishing Tool: Blump Family Fishing Pole (+3 Fishing)" },
    [19022]  = { prof = 356, name = "Fishing",        why = "Fishing Tool: Nat Pagle's Extreme Angler FC-5000 (+25 Fishing)" },
    [19970]  = { prof = 356, name = "Fishing",        why = "Fishing Tool: Arcanite Fishing Pole (+35 Fishing)" },
}
K.PROFESSION_TOOLS = PROFESSION_TOOLS

local profCache, profApiAvail, profDirty = nil, false, true
local function knownProfessions()
    if not profDirty then return profCache, profApiAvail end
    profDirty = false
    if GetProfessions and GetProfessionInfo then
        local set = {}
        local idx = { GetProfessions() }
        for i = 1, 6 do
            if idx[i] then
                local ok, name, _, _, _, _, _, skillLine = pcall(GetProfessionInfo, idx[i])
                if ok then
                    if type(skillLine) == "number" and skillLine > 0 then set[skillLine] = true end
                    if type(name) == "string" and name ~= "" then set[name:lower()] = true end
                end
            end
        end
        profCache, profApiAvail = set, true
        return profCache, profApiAvail
    elseif GetNumSkillLines and GetSkillLineInfo then
        local set = {}
        local n = GetNumSkillLines() or 0
        for i = 1, n do
            local ok, name, isHeader = pcall(GetSkillLineInfo, i)
            if ok and not isHeader and type(name) == "string" and name ~= "" then
                set[name:lower()] = true
            end
        end
        profCache, profApiAvail = set, true
        return profCache, profApiAvail
    end
    profCache, profApiAvail = nil, false
    return nil, false
end

local function profToolLockReason(id)
    local tool = PROFESSION_TOOLS[id]
    if not tool then return nil end
    local udb = FP.db and FP.db.keep and FP.db.keep.unlockedAuto
    if udb and udb[id] then return nil end
    local profs, apiAvail = knownProfessions()
    if apiAvail then
        if not (profs and (profs[tool.prof] or (tool.name and profs[tool.name:lower()]))) then
            return nil
        end
    end
    return tool.why
end

-- Items you have to carry for something else to drop, and may not get back once deleted:
-- locked like profession tools (/ezgg unlock [item] overrides).
local GUARDED_ITEMS = {
    [12384] = "Winterspring: carry the Cache of Mau'ari or no E'ko will drop. You may not get another",
}
K.GUARDED_ITEMS = GUARDED_ITEMS

local function guardReason(id)
    local why = GUARDED_ITEMS[id]
    if not why then return nil end
    local udb = FP.db and FP.db.keep and FP.db.keep.unlockedAuto
    if udb and udb[id] then return nil end
    return why
end

-- Returns lock reason string if itemID is manually locked, Travel Gear, OR a tool for your profession, else nil.
function K.IsLocked(id)
    if not id then return nil end
    local ldb = FP.db and FP.db.keep and FP.db.keep.locked
    if ldb and ldb[id] then
        return type(ldb[id]) == "string" and ldb[id] or "Locked by you"
    end
    if FP.Travel and FP.Travel.LockedReason then
        local tr = FP.Travel.LockedReason(id)
        if tr then return tr end
    end
    local pr = profToolLockReason(id)
    if pr then return pr end
    return guardReason(id)
end

function K.Lock(id, reason)
    if not id then return false end
    local udb = FP.db and FP.db.keep and FP.db.keep.unlockedAuto
    if udb then udb[id] = nil end
    lockedDB()[id] = (type(reason) == "string" and reason ~= "") and reason or "Locked by you"
    K.Changed()
    if FP.Refresh then FP:Refresh() end
    return true
end

function K.Unlock(id)
    if not id then return false end
    local ldb = lockedDB()
    local changed = false
    if ldb[id] then
        ldb[id] = nil
        changed = true
    end
    if profToolLockReason(id) or guardReason(id) then
        unlockedAutoDB()[id] = true
        changed = true
    end
    if changed then
        K.Changed()
        if FP.Refresh then FP:Refresh() end
        return true
    end
    return false
end

function K.LockedList()
    local seen, out = {}, {}
    local ldb = FP.db and FP.db.keep and FP.db.keep.locked or {}
    for id, why in pairs(ldb) do
        if type(id) == "number" then
            seen[id] = true
            out[#out + 1] = {
                id = id,
                name = (FP.Items and FP.Items.Name and FP.Items.Name(id)) or ("Item " .. id),
                reason = type(why) == "string" and why or "Locked by you",
                manual = true,
            }
        end
    end
    if FP.Travel and FP.Travel.LockedItems then
        for id, why in pairs(FP.Travel.LockedItems()) do
            if type(id) == "number" and not seen[id] then
                seen[id] = true
                out[#out + 1] = {
                    id = id,
                    name = (FP.Items and FP.Items.Name and FP.Items.Name(id)) or ("Item " .. id),
                    reason = why or "Travel Gear",
                    auto = true,
                }
            end
        end
    end
    -- Include carried/banked profession tools and guarded items that are currently auto-locked.
    local bags, bank = {}, {}
    if FP.Crafting and FP.Crafting.Inventory then
        local ok, b, bk = pcall(FP.Crafting.Inventory)
        if ok then bags, bank = b or {}, bk or {} end
    end
    local function addAuto(id, why)
        if why and not seen[id] and ((bags[id] or 0) > 0 or (bank[id] or 0) > 0) then
            seen[id] = true
            out[#out + 1] = {
                id = id,
                name = (FP.Items and FP.Items.Name and FP.Items.Name(id)) or ("Item " .. id),
                reason = why,
                auto = true,
                unlockable = true,
            }
        end
    end
    for id in pairs(PROFESSION_TOOLS) do addAuto(id, profToolLockReason(id)) end
    for id in pairs(GUARDED_ITEMS) do addAuto(id, guardReason(id)) end
    table.sort(out, function(a, b) return (a.name or "") < (b.name or "") end)
    return out
end

---------------------------------------------------------------------------
-- What to keep: [itemID] = { { kind, text }, ... }
---------------------------------------------------------------------------
local cache, dirty = nil, true

-- "5/20 Black Dragonspawn Eye" or "Black Dragonspawn Eye: 5/20" -> "black dragonspawn eye"
local function objectiveName(text)
    text = (text or ""):gsub("^%s*%d+%s*/%s*%d+%s*", ""):gsub("%s*:?%s*%d+%s*/%s*%d+%s*$", "")
    text = text:gsub("%s*%(.-%)%s*$", "")
    return text:lower()
end

-- need: how many this reason uses (nil when unknown). The same quest can arrive twice
-- (from the objective text, with counts, and from QuestieDB, without): keep one.
local function add(out, id, kind, text, need)
    if not id then return end
    local list = out[id]
    if not list then list = {}; out[id] = list end
    for _, r in ipairs(list) do
        local short, long = r.text, text
        if #short > #long then short, long = long, short end
        if r.kind == kind and long:sub(1, #short) == short then
            if need and not r.need then r.text, r.need = text, need end
            return
        end
    end
    list[#list + 1] = { kind = kind, text = text, need = need }
end

-- Items your quests still need. Matched by name against what you carry (works with
-- no other add-ons); QuestieDB, if installed, adds the item IDs of objectives you
-- haven't picked up yet, so AH tooltips show them too.
local function questItems(out)
    local QL = C_QuestLog
    if not (QL and QL.GetNumQuestLogEntries and QL.GetInfo) then return end
    local Q = _G.LibQuestieDB and _G.LibQuestieDB.Quest
    local byName
    local function carried()
        if byName then return byName end
        byName = {}
        local bags, bank = FP.Crafting.Inventory()
        for _, t in ipairs({ bags, bank }) do
            for id in pairs(t) do
                local n = FP.Items.Name(id)
                if n then byName[n:lower()] = id end
            end
        end
        return byName
    end
    local n = QL.GetNumQuestLogEntries()
    for i = 1, n or 0 do
        local info = QL.GetInfo(i)
        local qid = info and not info.isHeader and info.questID
        if qid and qid > 0 then
            local rawTitle = info.title or ("quest " .. qid)
            local lvl = info.level and info.level > 0 and string.format("[%d] ", info.level) or ""
            local title = lvl .. rawTitle
            local objs = QL.GetQuestObjectives and QL.GetQuestObjectives(qid) or {}
            local objCountByName = {}
            for _, o in ipairs(objs) do
                if o.type == "item" then
                    local oname = objectiveName(o.text)
                    local id = carried()[oname]
                    local count = o.numRequired and o.numRequired > 0
                        and string.format(" (%d/%d)", o.numFulfilled or 0, o.numRequired) or ""
                    objCountByName[oname] = { count = count, need = o.numRequired }
                    if id then add(out, id, "quest", "Quest: " .. title .. count, o.numRequired) end
                end
            end
            -- Usable special quest item (e.g. Draco-Incarcinatrix 900, Filled Cerulean Vial)
            if GetQuestLogSpecialItemInfo then
                local okS, link = pcall(GetQuestLogSpecialItemInfo, i)
                local sid = okS and type(link) == "string" and tonumber(link:match("item:(%d+)"))
                if sid then add(out, sid, "quest", "Quest: " .. title .. " (quest item)", 1) end
            end
            if Q then
                local ok, o = pcall(Q.objectives, qid)
                for _, it in ipairs(ok and o and o[3] or {}) do
                    local id = type(it) == "table" and it[1] or it
                    if type(id) == "number" then
                        local iname = FP.Items and FP.Items.Name and FP.Items.Name(id)
                        local oc = iname and objCountByName[iname:lower()]
                        add(out, id, "quest", "Quest: " .. title .. (oc and oc.count or ""), oc and oc.need or nil)
                    end
                end
                local ok2, req = pcall(Q.requiredSourceItems, qid)
                for _, id in ipairs(ok2 and req or {}) do
                    if type(id) == "number" then add(out, id, "quest", "Quest: " .. title) end
                end
                if Q.sourceItemId then
                    local ok3, srcID = pcall(Q.sourceItemId, qid)
                    if ok3 and type(srcID) == "number" and srcID > 0 then
                        add(out, srcID, "quest", "Quest: " .. title .. " (quest item)", 1)
                    end
                end
            end
        end
    end
end

-- The item each writ in your bags asks for (until it's delivered today).
local function writItems(out)
    local T = FP.Trade
    if not (T and T.HeldWrits) then return end
    for _, h in ipairs((T.HeldWrits())) do
        local w = h.writ
        if not T.DoneToday(w) then
            add(out, w.need, "writ", string.format("Craftsman's Writ: %s (%d)", w.name, w.n or 1), w.n or 1)
        end
    end
end

-- Materials your craft goals use.
local function goalItems(out)
    local G = FP.Goals
    if not (G and G.Shopping) then return end
    local ok, lines = pcall(G.Shopping)
    for _, l in ipairs(ok and lines or {}) do
        if l.need > 0 then add(out, l.id, "goal", string.format("Craft goals use %d", l.need), l.need) end
    end
end

local function lockedItems(out)
    local ldb = FP.db and FP.db.keep and FP.db.keep.locked
    if ldb then
        for id, why in pairs(ldb) do
            if type(id) == "number" then
                add(out, id, "lock", type(why) == "string" and why or "Locked by you")
            end
        end
    end
    if FP.Travel and FP.Travel.LockedItems then
        for id, why in pairs(FP.Travel.LockedItems()) do
            if type(id) == "number" then
                add(out, id, "lock", why or "Travel Gear (auto-locked)")
            end
        end
    end
    for id in pairs(PROFESSION_TOOLS) do
        local why = profToolLockReason(id)
        if why then
            add(out, id, "lock", why)
        end
    end
    for id in pairs(GUARDED_ITEMS) do
        local why = guardReason(id)
        if why then add(out, id, "lock", why) end
    end
end

-- Key items & multi-step chain items players commonly sell or destroy by mistake before
-- reaching the later quest/dungeon step that requires them.
-- Optional doneBy = { qid, ... }: auto-clears once any listed downstream quest is completed.
local FUTURE_KEEP_ITEMS = {
    -- Tier 0.5 (Dungeon Set 2) chain items (verified against WoW Forever 1.60.1 QuestieDB)
    [21946] = { why = "Tier 0.5: Ectoplasmic Distiller — needed for Hunting for Ectoplasm (Silithus, Winterspring & EPL)", doneBy = { 8924 } },
    [22115] = { why = "Tier 0.5: Extra-Dimensional Ghost Revealer — keeps Anthion Harmon & Bodley ghosts visible across the chain" },
    [21983] = { why = "Tier 0.5: Incomplete Banner of Provocation — upgrade with Falrin before BRD Arena (The Challenge)", doneBy = { 9015 } },
    [21986] = { why = "Tier 0.5: Banner of Provocation — plant in BRD Arena (Ring of Law) to summon Theldren", doneBy = { 9015 } },
    [22014] = { why = "Tier 0.5: Hallowed Brazier — turn in to Bodley for Three Kings of Flame", doneBy = { 8961 } },
    [22047] = { why = "Tier 0.5: Top Piece of Lord Valthalak's Amulet — combine with Left & Right pieces to summon Lord Valthalak (UBRS)", doneBy = { 8995 } },
    [21984] = { why = "Tier 0.5: Left Piece of Lord Valthalak's Amulet — combine with Top & Right pieces to summon Lord Valthalak (UBRS)", doneBy = { 8995 } },
    [22046] = { why = "Tier 0.5: Right Piece of Lord Valthalak's Amulet — combine with Top & Left pieces to summon Lord Valthalak (UBRS)", doneBy = { 8995 } },
    [22048] = { why = "Tier 0.5: Lord Valthalak's Amulet — use on Lord Valthalak's corpse in UBRS (Mea Culpa, Lord Valthalak)", doneBy = { 8995 } },
    [22049] = { why = "Tier 0.5: Brazier of Beckoning — summons Tier 0.5 dungeon boss for Lord Valthalak's Amulet", doneBy = { 8996 } },
    [22050] = { why = "Tier 0.5: Brazier of Beckoning — summons Tier 0.5 dungeon boss for Lord Valthalak's Amulet", doneBy = { 8996 } },
    [22051] = { why = "Tier 0.5: Brazier of Beckoning — summons Tier 0.5 dungeon boss for Lord Valthalak's Amulet", doneBy = { 8996 } },
    [22052] = { why = "Tier 0.5: Brazier of Beckoning — summons Tier 0.5 dungeon boss for Lord Valthalak's Amulet", doneBy = { 8996 } },
    [22056] = { why = "Tier 0.5: Brazier of Beckoning — summons Lord Valthalak in Upper Blackrock Spire", doneBy = { 8996 } },
    [22057] = { why = "Tier 0.5 Reward: Reusable Brazier of Invocation — re-summons all Tier 0.5 bosses (Scholo, LBRS, DM, Strat, UBRS)" },

    -- Raid attunements, dungeon keys & essential endgame items
    [16787] = { why = "Onyxia Attunement (Horde): Wear to speak with Emberstrife in Dustwallow Marsh", doneBy = { 6602 } },
    [16309] = { why = "Onyxia's Lair Key: Keep in your bags to enter Onyxia's Lair" },
    [12219] = { why = "UBRS Key Quest: Turn in to Vaelan inside LBRS for Seal of Ascension", doneBy = { 4743 } },
    [12335] = { why = "UBRS Key Quest: Gemstone of Smolderthorn — needed for Seal of Ascension (LBRS)", doneBy = { 4743 } },
    [12336] = { why = "UBRS Key Quest: Gemstone of Spirestone — needed for Seal of Ascension (LBRS)", doneBy = { 4743 } },
    [12337] = { why = "UBRS Key Quest: Gemstone of Bloodaxe — needed for Seal of Ascension (LBRS)", doneBy = { 4743 } },
    [12344] = { why = "UBRS Key: Opens the door to Upper Blackrock Spire" },
    [11000] = { why = "BRD Key: Unlocks doors & shortcuts inside Blackrock Depths" },
    [11140] = { why = "BRD Prison Cell Key: Opens Marshal Windsor's cell & BRD prison doors" },
    [11078] = { why = "BRD Relic Coffer Key: Opens the 12 Relic Coffers in the BRD Vault" },
    [13704] = { why = "Scholomance Key: Opens the entrance gate to Scholomance" },
    [12382] = { why = "Stratholme Key: Opens the Stratholme service entrance & inner gates" },
    [18249] = { why = "Dire Maul Key: Opens Dire Maul North & West" },
    [17191] = { why = "Maraudon Key: Opens the portal straight to Maraudon Inner (Princess)" },
    [9240]  = { why = "Zul'Farrak Key: Rings the gong to summon Gahz'rilla" },
    [13544] = { why = "Scholomance / Caer Darrow: Lets you see ghost questgivers & vendors" },
    [12846] = { why = "Argent Dawn: Needed to loot Scourgestones in Plaguelands, Scholo & Strat" },
    [13209] = { why = "Argent Dawn: Needed to loot Scourgestones in Plaguelands, Scholo & Strat" },
    [19812] = { why = "Argent Dawn: Needed to loot Scourgestones in Plaguelands, Scholo & Strat" },
    [17333] = { why = "Molten Core: Douses Firelord runes to summon Majordomo Executus" },
    [22754] = { why = "Molten Core: Reusable rune douser for Majordomo Executus" },
    [15138] = { why = "Blackwing Lair: Required to survive Shadow Flame on Nefarian" },
}
K.FUTURE_ITEMS = FUTURE_KEEP_ITEMS

-- Reputation turn-ins, and items another drop or summon depends on.
-- rep = factionID: the mark clears once you're Exalted with that faction.
local TURN_IN_ITEMS = {
    -- Winterspring: E'ko for Witch Doctor Mau'ari
    [12430] = { why = "Winterspring: trade Frostsaber E'ko to Witch Doctor Mau'ari in Everlook for a juju" },
    [12431] = { why = "Winterspring: trade Winterfall E'ko to Witch Doctor Mau'ari in Everlook for a juju" },
    [12432] = { why = "Winterspring: trade Shardtooth E'ko to Witch Doctor Mau'ari in Everlook for a juju" },
    [12433] = { why = "Winterspring: trade Wildkin E'ko to Witch Doctor Mau'ari in Everlook for a juju" },
    [12434] = { why = "Winterspring: trade Chillwind E'ko to Witch Doctor Mau'ari in Everlook for a juju" },
    [12435] = { why = "Winterspring: trade Ice Thistle E'ko to Witch Doctor Mau'ari in Everlook for a juju" },
    [12436] = { why = "Winterspring: trade Frostmaul E'ko to Witch Doctor Mau'ari in Everlook for a juju" },
    -- Felwood
    [11511] = { why = "Felwood: carry the Cenarion Beacon to loot Corrupted Soul Shards" },
    [11515] = { why = "Felwood: trade Corrupted Soul Shards for Cenarion Plant Salve" },
    [263439] = { why = "Barkskin Burrow rep: give 8 beads to Brerufa in Felwood for 150 reputation", rep = 2747 },
    [21377] = { why = "Timbermaw Hold rep: turn in Deadwood Headdress Feathers in Felwood", rep = 576 },
    [21383] = { why = "Timbermaw Hold rep: turn in Winterfall Spirit Beads in Winterspring", rep = 576 },
    -- Argent Dawn
    [12840] = { why = "Argent Dawn rep: turn in Minion's Scourgestones for a Valor Token", rep = 529 },
    [12841] = { why = "Argent Dawn rep: turn in Invader's Scourgestones for a Valor Token", rep = 529 },
    [12843] = { why = "Argent Dawn rep: turn in Corruptor's Scourgestones for a Valor Token", rep = 529 },
    [12844] = { why = "Argent Dawn rep: turn in Argent Dawn Valor Tokens", rep = 529 },
    -- Thorium Brotherhood
    [18944] = { why = "Thorium Brotherhood rep: turn in Incendosaur Scales", rep = 59 },
    [18945] = { why = "Thorium Brotherhood rep: turn in Dark Iron Residue", rep = 59 },
    -- Ravenholdt
    [17124] = { why = "Ravenholdt rep: turn in Syndicate Emblems", rep = 349 },
    [16885] = { why = "Ravenholdt rep: turn in Heavy Junkboxes", rep = 349 },
    -- Cenarion Circle (Silithus)
    [20404] = { why = "Cenarion Circle rep: turn in Encrypted Twilight Texts", rep = 609 },
    [20406] = { why = "Silithus: part of the Twilight disguise for using the wind stones" },
    [20407] = { why = "Silithus: part of the Twilight disguise for using the wind stones" },
    [20408] = { why = "Silithus: part of the Twilight disguise for using the wind stones" },
    [20513] = { why = "Silithus: turn in Abyssal Crests from wind stone bosses" },
    [20514] = { why = "Silithus: turn in Abyssal Signets from wind stone bosses" },
    [20515] = { why = "Silithus: turn in Abyssal Scepters from wind stone bosses" },
}
K.TURN_IN_ITEMS = TURN_IN_ITEMS

local EXALTED = 8
local function isExalted(factionID)
    local standing
    if C_Reputation and C_Reputation.GetFactionDataByID then
        local ok, d = pcall(C_Reputation.GetFactionDataByID, factionID)
        standing = ok and type(d) == "table" and d.reaction
    elseif GetFactionInfoByID then
        local ok, _, _, s = pcall(GetFactionInfoByID, factionID)
        standing = ok and s
    end
    if issecretvalue and issecretvalue(standing) then return false end
    return type(standing) == "number" and standing >= EXALTED
end

local function turnInItems(out)
    local exalted = {}
    for id, info in pairs(TURN_IN_ITEMS) do
        local f = info.rep
        if f and exalted[f] == nil then exalted[f] = isExalted(f) end
        if not (f and exalted[f]) then add(out, id, f and "rep" or "future", info.why) end
    end
end

-- Items the secrets you haven't finished still use (/ezgg secrets).
local function secretItems(out)
    if FP.Secrets and FP.Secrets.KeepItems then
        local ids, names = FP.Secrets.KeepItems()
        for id, list in pairs(ids) do
            for _, k in ipairs(list) do add(out, id, "future", k.why, k.need) end
        end
        if next(names) then
            local bags, bank = FP.Crafting.Inventory()
            for _, t in ipairs({ bags, bank }) do
                for id in pairs(t) do
                    local n = FP.Items.Name(id)
                    local why = n and names[n:lower()]
                    if why then add(out, id, "future", why) end
                end
            end
        end
    end
end

local function futureQuestDone(qid)
    if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
        local ok, yes = pcall(C_QuestLog.IsQuestFlaggedCompleted, qid)
        if ok and yes then return true end
    elseif IsQuestFlaggedCompleted then
        local ok, yes = pcall(IsQuestFlaggedCompleted, qid)
        if ok and yes then return true end
    end
    return false
end

local function futureQuestItems(out)
    for id, info in pairs(FUTURE_KEEP_ITEMS) do
        local finished = false
        if info.doneBy then
            for _, qid in ipairs(info.doneBy) do
                if futureQuestDone(qid) then finished = true; break end
            end
        end
        if not finished then
            add(out, id, "future", info.why, 1)
        end
    end
    if FP.Dungeons and FP.Dungeons.Tier0UpgradeKeepItems then
        local ok, map = pcall(FP.Dungeons.Tier0UpgradeKeepItems)
        if ok and type(map) == "table" then
            for id, why in pairs(map) do
                add(out, id, "future", why, 1)
            end
        end
    end
end

local function build()
    local out = {}
    local c = cfg()
    -- User-locked items & Travel Gear are ALWAYS protected even if general quest-keep is off.
    pcall(lockedItems, out)
    if c.on then
        pcall(questItems, out)
        pcall(futureQuestItems, out)
        pcall(turnInItems, out)
        pcall(secretItems, out)
        pcall(writItems, out)
        if c.goals then pcall(goalItems, out) end
    end
    return out
end

function K.All()
    if dirty or not cache then cache, dirty = build(), false end
    return cache
end

-- Reasons to keep this item, or nil.
function K.Reasons(id) return id and K.All()[id] end

---------------------------------------------------------------------------
-- Tooltip (Item quest info + Don't-sell reasons + Mob quest objectives)
---------------------------------------------------------------------------
local HORDE_RACE_MASK = 2 + 16 + 32 + 128 + 512      -- Orc, Undead, Tauren, Troll, Blood Elf
local ALLIANCE_RACE_MASK = 1 + 4 + 8 + 64 + 1024     -- Human, Dwarf, Night Elf, Gnome, Draenei

local function questMatchesFaction(Q, qid)
    if not (Q and Q.requiredRaces) then return true end
    local ok, races = pcall(Q.requiredRaces, qid)
    if not ok or type(races) ~= "number" or races == 0 then return true end
    local fac = UnitFactionGroup and UnitFactionGroup("player")
    local mask = (fac == "Alliance") and ALLIANCE_RACE_MASK or HORDE_RACE_MASK
    if bit and bit.band then return bit.band(races, mask) ~= 0 end
    return true
end

local function isQuestDone(qid)
    if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
        local ok, yes = pcall(C_QuestLog.IsQuestFlaggedCompleted, qid)
        if ok and yes then return true end
    elseif IsQuestFlaggedCompleted then
        local ok, yes = pcall(IsQuestFlaggedCompleted, qid)
        if ok and yes then return true end
    end
    return false
end

local function isQuestInLog(qid)
    if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then
        local ok, idx = pcall(C_QuestLog.GetLogIndexForQuestID, qid)
        if ok and idx and idx > 0 then return true end
    elseif GetQuestLogIndexByID then
        local idx = GetQuestLogIndexByID(qid)
        if idx and idx > 0 then return true end
    end
    return false
end

local function questLabelDB(Q, qid)
    if not (Q and Q.name) then return nil end
    local okN, nm = pcall(Q.name, qid)
    if not (okN and type(nm) == "string" and nm ~= "") then return nil end
    local lvl = 0
    if Q.questLevel then
        local okL, l = pcall(Q.questLevel, qid)
        if okL and type(l) == "number" and l > 0 then lvl = l end
    end
    return (lvl > 0 and string.format("[%d] %s", lvl, nm) or nm), nm
end

-- QuestieDB item quest references: quest-starting items & related quests not yet in your log.
local function dbItemQuestLines(id, existingReasons)
    local LDB = _G.LibQuestieDB
    local ITEM, Q = LDB and LDB.Item, LDB and LDB.Quest
    if not (ITEM and Q) then return nil end
    local lines, seen = {}, {}
    -- Avoid duplicating quest titles already listed in K.Reasons(id)
    local existingText = {}
    for _, x in ipairs(existingReasons or {}) do
        if x.text then existingText[#existingText + 1] = x.text:lower() end
    end
    local function alreadyShown(rawName)
        local low = rawName:lower()
        for _, t in ipairs(existingText) do
            if t:find(low, 1, true) then return true end
        end
        return false
    end

    if ITEM.startQuest then
        local ok, sq = pcall(ITEM.startQuest, id)
        if ok and type(sq) == "number" and sq > 0 and questMatchesFaction(Q, sq) then
            local lbl, raw = questLabelDB(Q, sq)
            if lbl and not seen[sq] then
                seen[sq] = true
                local state = isQuestDone(sq) and " |cff8a909e(completed)|r"
                    or (isQuestInLog(sq) and " |cff33f29e(in log)|r" or " |cffffd200(right-click to accept)|r")
                lines[#lines + 1] = { text = "Starts quest: " .. lbl .. state, r = 0.25, g = 0.92, b = 0.65 }
                if raw then existingText[#existingText + 1] = raw:lower() end
            end
        end
    end

    if ITEM.relatedQuests then
        local ok, rq = pcall(ITEM.relatedQuests, id)
        if ok and type(rq) == "table" then
            local added = 0
            for _, qid in ipairs(rq) do
                if type(qid) == "number" and not seen[qid] and questMatchesFaction(Q, qid) and not isQuestDone(qid) then
                    local lbl, raw = questLabelDB(Q, qid)
                    if lbl and raw and not alreadyShown(raw) then
                        seen[qid] = true
                        local state = isQuestInLog(qid) and " |cff33f29e(in log)|r" or ""
                        lines[#lines + 1] = { text = "Quest: " .. lbl .. state, r = 1.0, g = 0.85, b = 0.45 }
                        added = added + 1
                        if added >= 4 then break end
                    end
                end
            end
        end
    end
    return #lines > 0 and lines or nil
end
K.ItemQuestLines = dbItemQuestLines

local function hasReason(reasons, kind)
    for _, reason in ipairs(reasons) do
        if reason.kind == kind then return true end
    end
    return false
end

local function addLines(tt, id, doShow)
    local r = K.Reasons(id)
    local dbLines = dbItemQuestLines(id, r)
    if not r and not dbLines then return end
    if r then
        local isLocked = K.IsLocked(id) ~= nil
        if isLocked then
            tt:AddLine("|cff33f29eEZGG|r |cffffd240— LOCKED (don't sell or delete)|r", 1, 0.85, 0.35)
        elseif hasReason(r, "rep") then
            tt:AddLine("|cff33f29eEZGG|r |cff85ff74Rep turn-in|r |cffff8026— DO NOT SELL|r")
        elseif hasReason(r, "future") then
            tt:AddLine("|cff33f29eEZGG|r |cffff8026— DO NOT SELL (you'll need this later)|r", 1, 0.72, 0.28)
        else
            tt:AddLine("|cff33f29eEZGG|r |cffff8026— don't sell (needed)|r", 1, 0.82, 0.5)
        end
        for _, x in ipairs(r) do
            if x.kind == "lock" then
                tt:AddLine("  " .. x.text, 0.25, 0.95, 0.65)
            elseif x.kind == "rep" then
                tt:AddLine("  " .. x.text, 0.75, 1, 0.72, true)
            elseif x.kind == "future" then
                tt:AddLine("  " .. x.text, 1, 0.82, 0.32, true)
            else
                tt:AddLine("  " .. x.text, 1, 0.85, 0.50)
            end
        end
    else
        tt:AddLine("|cff33f29eEZGG|r |cffbcc3cf— related quest|r", 0.7, 0.85, 0.9)
    end
    if dbLines then
        for _, l in ipairs(dbLines) do tt:AddLine("  " .. l.text, l.r, l.g, l.b) end
    end
    if doShow then tt:Show() end
end

-- Mob / NPC quest tooltip lines (uses FP.QuestMarks.MatchMob when active).
local function addUnitLines(tt, data, doShow)
    if not (FP.QuestMarks and FP.QuestMarks.MatchMob) then return end
    local unit = (tt.GetUnit and select(2, tt:GetUnit())) or "mouseover"
    if not (unit and UnitExists and UnitExists(unit)) then return end
    if UnitIsPlayer and UnitIsPlayer(unit) then return end
    local guid = data and data.guid or (UnitGUID and UnitGUID(unit))
    local npcID
    if guid and not (issecretvalue and issecretvalue(guid)) and type(guid) == "string" then
        npcID = tonumber(guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
            or tonumber(guid:match("^Vehicle%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
    end
    local name = UnitName and UnitName(unit)
    if issecretvalue and issecretvalue(name) then name = nil end
    local hits = FP.QuestMarks.MatchMob(npcID, name) or {}
    local shownQ = {}
    if #hits > 0 then tt:AddLine("|cff33f29eEZGG — Quest Target|r") end
    for _, h in ipairs(hits) do
        local qKey = h.questID or h.title or "?"
        if not shownQ[qKey] then
            shownQ[qKey] = true
            tt:AddLine("  |cffffd200" .. (h.title or "Quest") .. "|r")
            if h.questID and FP.PartySync and FP.PartySync.FormatPartyLine then
                local pLine = FP.PartySync.FormatPartyLine(h.questID)
                if pLine then tt:AddLine("    " .. pLine) end
            end
        end
        local prog = h.progress and ("|cff4de6c8" .. h.progress .. "|r ") or ""
        local kind = h.drop and "|cff9aa4b4(drop)|r " or ""
        tt:AddLine("    " .. prog .. kind .. "|cffdce3ee" .. (h.label or h.name or "") .. "|r")
    end
    -- Teammates' kills for quests we don't have (or have already finished this part of).
    local needs = FP.PartySync and FP.PartySync.MobNeeds and FP.PartySync.MobNeeds(name, shownQ)
    if needs then
        if #hits == 0 then tt:AddLine("|cff6bb0ffEZGG — Party needs this|r") end
        for _, e in ipairs(needs) do
            tt:AddLine("  |cffffd200" .. e.title .. "|r")
            tt:AddLine("    |cff6bb0ffParty:|r " .. table.concat(e.lines, " |cff586070·|r "))
        end
    end
    if doShow and (#hits > 0 or needs) then tt:Show() end
end

local function itemIDFromLink(link) return link and tonumber(link:match("item:(%d+)")) end

FP:On("PLAYER_LOGIN", function()
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, d)
            if not (tt and tt.AddLine) then return end
            local id = d and d.id
            if not id and tt.GetItem then id = itemIDFromLink(select(2, tt:GetItem())) end
            if id then pcall(addLines, tt, id, false) end
        end)
        if Enum.TooltipDataType.Unit then
            TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tt, d)
                if tt and tt.AddLine then pcall(addUnitLines, tt, d, false) end
            end)
        end
    elseif GameTooltip and GameTooltip.HookScript then
        GameTooltip:HookScript("OnTooltipSetItem", function(tt)
            pcall(addLines, tt, itemIDFromLink(select(2, tt:GetItem())), true)
        end)
        GameTooltip:HookScript("OnTooltipSetUnit", function(tt)
            pcall(addUnitLines, tt, nil, true)
        end)
    end
end)

---------------------------------------------------------------------------
-- Marks in the default bags (other bag add-ons still get the tooltip line)
---------------------------------------------------------------------------
local ICON = "Interface\\GossipFrame\\AvailableQuestIcon"
local LOCK_ICON = "Interface\\PetBattles\\PetBattle-LockIcon"

local function containerFrames()
    local frames = {}
    for i = 1, (NUM_CONTAINER_FRAMES or 13) do
        local f = _G["ContainerFrame" .. i]
        if f then frames[#frames + 1] = f end
    end
    if ContainerFrameCombinedBags then frames[#frames + 1] = ContainerFrameCombinedBags end
    return frames
end

-- Every item button of a bag frame with its bag and slot.
local function buttons(f, fn)
    if f.EnumerateValidItems then
        for _, b in f:EnumerateValidItems() do
            local bag = b.GetBagID and b:GetBagID() or (b:GetParent() and b:GetParent():GetID())
            fn(b, bag, b:GetID())
        end
    elseif f.GetName and f:GetName() then
        for i = 1, (f.size or 36) do
            local b = _G[f:GetName() .. "Item" .. i]
            if b then fn(b, f:GetID(), b:GetID()) end
        end
    end
end

local function slotItem(bag, slot)
    if C_Container and C_Container.GetContainerItemID then return C_Container.GetContainerItemID(bag, slot) end
    if GetContainerItemID then return GetContainerItemID(bag, slot) end
end

-- Store bag overlays in an external weak table on an EZGG-owned overlay host frame
-- so we NEVER write fields or child regions onto Blizzard's secure ContainerFrameItemButton
-- (writing onto secure bag buttons can taint UseContainerItem and block eating/using items).
local bagOverlays = setmetatable({}, { __mode = "k" })
local containerHosts = setmetatable({}, { __mode = "k" })
local drawn = {}      -- [button] = { bag, slot, item }: what each visible button held when last marked
local drawnCount = 0

local function getOverlayHost(container)
    if not (container and CreateFrame) then return nil end
    local host = containerHosts[container]
    if not host then
        if InCombatLockdown and InCombatLockdown() then return nil end
        host = CreateFrame("Frame", nil, container)
        host:SetAllPoints(container)
        host:EnableMouse(false)
        if container.GetFrameLevel and host.SetFrameLevel then
            host:SetFrameLevel((container:GetFrameLevel() or 1) + 15)
        end
        containerHosts[container] = host
    end
    return host
end

function K.OverlayFor(b)
    return b and bagOverlays[b] or nil
end

local function markButton(b, bag, slot, container)
    local id = bag and slot and slotItem(bag, slot)
    local isLocked = id and K.IsLocked(id) ~= nil
    local reasons = id and K.Reasons(id)
    local show = isLocked or (cfg().on and cfg().bags and reasons)
    local tex = bagOverlays[b]
    if show and not tex then
        local host = getOverlayHost(container)
        if host and host.CreateTexture then
            tex = host:CreateTexture(nil, "OVERLAY", nil, 7)
            tex:SetSize(15, 15)
            tex:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
            tex.host = host
            bagOverlays[b] = tex
        elseif not CreateFrame and b.CreateTexture then
            -- Offline test harness fallback (no CreateFrame global)
            tex = b:CreateTexture(nil, "OVERLAY", nil, 7)
            tex:SetSize(15, 15)
            tex:SetPoint("TOPLEFT", 1, -1)
            bagOverlays[b] = tex
        end
    end
    if tex then
        if show then
            local host = tex.host and getOverlayHost(container)
            if host and host ~= tex.host then tex:SetParent(host); tex.host = host end
            if isLocked then
                tex:SetTexture(LOCK_ICON)
                if tex.SetTexCoord then tex:SetTexCoord(0.07, 0.95, 0.05, 0.95) end
                if tex.SetVertexColor then tex:SetVertexColor(1, 0.88, 0.30, 1) end
                tex:SetSize(15, 15)
            else
                tex:SetTexture(ICON)
                if tex.SetTexCoord then tex:SetTexCoord(0, 1, 0, 1) end
                if tex.SetVertexColor then
                    tex:SetVertexColor(hasReason(reasons, "rep") and 0.22 or 1, 1, 1, 1)
                end
                tex:SetSize(14, 14)
            end
        end
        tex:SetShown(show and true or false)
    end
end

function K.MarkBags()
    drawn, drawnCount = {}, 0
    for _, f in ipairs(containerFrames()) do
        if f:IsShown() then
            pcall(buttons, f, function(b, bag, slot)
                drawn[b] = { bag, slot, bag and slot and slotItem(bag, slot) or false }
                drawnCount = drawnCount + 1
                markButton(b, bag, slot, f)
            end)
        end
    end
    -- A button no bag is using any more must not keep its old mark.
    for b, tex in pairs(bagOverlays) do
        if not drawn[b] then tex:SetShown(false) end
    end
end

-- Blizzard hands out bag buttons from a pool, so opening or re-laying out a bag can put a
-- button on another slot with no event at all. True when a mark could be on the wrong slot.
function K.MarksStale()
    local n, stale = 0, false
    for _, f in ipairs(containerFrames()) do
        if f:IsShown() then
            pcall(buttons, f, function(b, bag, slot)
                n = n + 1
                local d = drawn[b]
                if not d or d[1] ~= bag or d[2] ~= slot or d[3] ~= (bag and slot and slotItem(bag, slot) or false) then
                    stale = true
                end
            end)
        end
    end
    return stale or n ~= drawnCount
end

-- Checked from EZGG's own timer, never from a hook on Blizzard's bag code (that taints it).
if CreateFrame then
    local watcher, since = CreateFrame("Frame"), 0
    watcher:SetScript("OnUpdate", function(_, elapsed)
        since = since + (elapsed or 0)
        if since < 0.1 then return end
        since = 0
        if FP.db and K.MarksStale() then K.MarkBags() end
    end)
    K.watcher = watcher
end

---------------------------------------------------------------------------
-- Sold anyway: warn and offer the buyback
---------------------------------------------------------------------------
local atMerchant, before = false, {}

local function bagCounts()
    return FP.Items.CountAll(FP.Items.BagIDs())
end

local function buybackIndex(id)
    if not (GetNumBuybackItems and GetBuybackItemLink) then return nil end
    for i = GetNumBuybackItems(), 1, -1 do
        if itemIDFromLink(GetBuybackItemLink(i)) == id then return i end
    end
end

-- How many of an item its reasons use together, or nil when one of them is unknown.
local function needed(reasons)
    local total = 0
    for _, r in ipairs(reasons) do
        if not r.need then return nil end
        total = total + r.need
    end
    return total
end

-- Kept items in your bags when the vendor opened, with their reasons (an item you
-- sell out of drops off the keep list, so the reasons are remembered here).
local function snapshot()
    before = {}
    local counts = bagCounts()
    for id, r in pairs(K.All()) do before[id] = { n = counts[id] or 0, reasons = r } end
end

-- data: one itemID, or a list of them when several kept items went in one sale.
local function buyBack(data)
    local ids = type(data) == "table" and data or { data }
    local slots, missing = {}, false
    for _, id in ipairs(ids) do
        local i = id and buybackIndex(id)
        if i then slots[#slots + 1] = i else missing = true end
    end
    -- Highest slot first, so buying one back doesn't shift the slots still to buy.
    table.sort(slots, function(a, b) return a > b end)
    for _, i in ipairs(slots) do
        if BuybackItem then BuybackItem(i) end
    end
    if missing or not BuybackItem then
        FP:Print(#ids > 1 and "Some of them are no longer on the buyback tab." or "It's no longer on the buyback tab.")
    end
end

if StaticPopupDialogs then
    StaticPopupDialogs.EZGG_SOLD_KEPT = {
        text = "You sold %s.\n\n%s\n\nBuy it back?",
        button1 = "Buy back",
        button2 = "No",
        OnAccept = function(_, data) buyBack(data) end,
        timeout = 0, whileDead = true, hideOnEscape = true, showAlert = true, preferredIndex = 3,
    }
    StaticPopupDialogs.EZGG_SOLD_KEPT_MANY = {
        text = "You sold %s.\n\n%s\n\nBuy them back?",
        button1 = "Buy back",
        button2 = "No",
        OnAccept = function(_, data) buyBack(data) end,
        timeout = 0, whileDead = true, hideOnEscape = true, showAlert = true, preferredIndex = 3,
    }
end

local function checkSold()
    if not atMerchant or not cfg().warn then return end
    local counts = bagCounts()
    local _, bank = FP.Crafting.Inventory()
    -- Every kept item sold since the last check (several can go within one debounce).
    local sold = {}
    for id, was in pairs(before) do
        local isLocked = K.IsLocked(id) ~= nil
        if isLocked or cfg().on then
            local now = counts[id] or 0
            -- Selling spares is fine: warn only when bags + bank drop below what's needed (locked items always warn).
            local need = (not isLocked) and needed(was.reasons) or nil
            local short = not need or now + (bank[id] or 0) < need
            if now < was.n and short and buybackIndex(id) then
                local name = FP.Items.Name(id) or ("item " .. id)
                local why = {}
                for _, r in ipairs(was.reasons) do why[#why + 1] = r.text end
                sold[#sold + 1] = { id = id, name = name, why = why }
                FP:Print(string.format("|cffff6020You sold %s, %s|r (%s). It's on the vendor's buyback tab.",
                    name, isLocked and "which is locked" or "which you still need", table.concat(why, "; ")))
            end
        end
    end
    if #sold > 0 then
        if FP.db.sound and PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then PlaySound(SOUNDKIT.RAID_WARNING) end
        if StaticPopup_Show then
            local dlg
            if #sold == 1 then
                dlg = StaticPopup_Show("EZGG_SOLD_KEPT", sold[1].name, table.concat(sold[1].why, "\n"))
                if dlg then dlg.data = sold[1].id end
            else
                table.sort(sold, function(a, b) return tostring(a.name) < tostring(b.name) end)
                local names, lines, ids = {}, {}, {}
                for _, s in ipairs(sold) do
                    names[#names + 1] = s.name
                    lines[#lines + 1] = s.name .. ": " .. table.concat(s.why, "; ")
                    ids[#ids + 1] = s.id
                end
                dlg = StaticPopup_Show("EZGG_SOLD_KEPT_MANY", table.concat(names, ", "), table.concat(lines, "\n"))
                if dlg then dlg.data = ids end
            end
        end
    end
    snapshot()
end

---------------------------------------------------------------------------
-- Delete protection: block deleting Locked / Travel Gear items, warn on kept items
---------------------------------------------------------------------------
local DELETE_POPUPS = {
    DELETE_ITEM = true,
    DELETE_GOOD_ITEM = true,
    DELETE_QUEST_ITEM = true,
    DELETE_GOOD_QUEST_ITEM = true,
}

function K.CheckDelete(which, itemID, itemLink)
    if not itemID and GetCursorInfo then
        local kind, id, link = GetCursorInfo()
        if kind == "item" then itemID, itemLink = id, link end
    end
    if not itemID then return false end
    local lockReason = K.IsLocked(itemID)
    local name = itemLink or (FP.Items and FP.Items.Name and FP.Items.Name(itemID)) or ("item " .. itemID)
    if lockReason then
        if ClearCursor then pcall(ClearCursor) end
        if which and StaticPopup_Hide then pcall(StaticPopup_Hide, which) end
        FP:Print(string.format("|cffff4d4dDELETE BLOCKED:|r %s is locked (%s). Unlock via /ezgg unlock or Gear & Travel first.", name, lockReason))
        if FP.ScreenAlert then
            FP.ScreenAlert("|cffff4d4dDELETE BLOCKED:|r " .. name .. " (" .. lockReason .. ")", nil, "warning")
        end
        if FP.db and FP.db.sound and PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then
            PlaySound(SOUNDKIT.RAID_WARNING)
        end
        return true
    end
    local reasons = cfg().on and K.Reasons(itemID)
    if reasons then
        local why = {}
        for _, r in ipairs(reasons) do why[#why + 1] = r.text end
        FP:Print(string.format("|cffff9f43Careful!|r You're about to delete %s (%s).", name, table.concat(why, "; ")))
        if FP.ScreenAlert then
            FP.ScreenAlert("|cffff9f43Careful deleting:|r " .. name, nil, "warning")
        end
    end
    return false
end

local deleteHooked = false
local function hookDeleteProtection()
    if deleteHooked then return end
    deleteHooked = true
    if hooksecurefunc and StaticPopup_Show then
        hooksecurefunc("StaticPopup_Show", function(which)
            if DELETE_POPUPS[which] then
                K.CheckDelete(which)
            end
        end)
    end
end

---------------------------------------------------------------------------
-- Updates
---------------------------------------------------------------------------
function K.Changed()
    dirty = true
    profDirty = true
    FP:Schedule("keep", 0.3, function()
        K.MarkBags()
        if atMerchant then checkSold() end
    end)
end

-- Kept items in your bags, for /ezgg keep.
function K.PrintList()
    if not cfg().on then FP:Print("Marking items not to sell is off (/ezgg options).") return end
    local counts, n = bagCounts(), 0
    for id, r in pairs(K.All()) do
        if (counts[id] or 0) > 0 then
            n = n + 1
            local why = {}
            for _, x in ipairs(r) do why[#why + 1] = x.text end
            FP:Print(string.format("%s x%d: %s", FP.Items.Name(id) or id, counts[id], table.concat(why, "; ")))
        end
    end
    if n == 0 then FP:Print("Nothing in your bags is needed for quests, writs or goals.") end
end

FP:On("PLAYER_LOGIN", function()
    hookDeleteProtection()
    K.Changed()
end)
FP:On("MERCHANT_SHOW", function()
    atMerchant = true
    dirty = true
    snapshot()
end)
FP:On("MERCHANT_CLOSED", function() atMerchant = false end)
-- Bags change on a sale; quests change on accept, progress and turn-in; skills change when training professions.
for _, ev in ipairs({ "BAG_UPDATE_DELAYED", "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED", "SKILL_LINES_CHANGED", "UPDATE_FACTION" }) do
    FP:On(ev, K.Changed)
end
-- BankFrame opens bags before selecting its bank type. Never run overlay
-- work inside Blizzard's UpdateItems. K.Changed coalesces and defers draws.
for _, ev in ipairs({ "BAG_OPEN", "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "BAG_CONTAINER_UPDATE" }) do
    FP:On(ev, K.Changed)
end
