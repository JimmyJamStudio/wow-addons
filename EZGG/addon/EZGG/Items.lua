-- EZGG: item classification and bag/bank counting
local _, FP = ...
local Items = {}
FP.Items = Items

local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetItemSpell = (C_Item and C_Item.GetItemSpell) or GetItemSpell
local RequestLoad = C_Item and C_Item.RequestLoadItemDataByID

local CLASS_CONSUMABLE, CLASS_WEAPON, CLASS_PROJECTILE = 0, 2, 6
local SUB_FOOD_DRINK = 5
local SUB_BANDAGE = 7
local AMMO_ARROW, AMMO_BULLET = 2, 3
local WEAPON_BOW, WEAPON_GUN, WEAPON_CROSSBOW = 2, 3, 18
local RANGED_SLOT = INVSLOT_RANGED or 18

-- Fishing lures by item ID (Classic). Forever may add more; /ezgg track covers those.
local LURES = { [6529] = true, [6530] = true, [6532] = true, [6533] = true, [6811] = true, [7307] = true }

-- Item spell names are English for now. Localising them is a release task.
-- Includes Classic & Forever buff-food spell names (Tender Wolf Steak, Grilled Squid, etc.)
local FOOD_SPELLS = {
    ["Food"] = true, ["Refreshment"] = true, ["Food & Drink"] = true,
    ["Well Fed"] = true, ["Blessed Sunfruit"] = true,
    ["Increased Stamina"] = true, ["Increased Agility"] = true,
    ["Increased Intellect"] = true, ["Increased Spirit"] = true,
    ["Increased Strength"] = true,
}
local DRINK_SPELLS = { ["Drink"] = true, ["Refreshment"] = true, ["Food & Drink"] = true }

-- Inspect tooltip safely (Midnight 12.0 secret-safe) for Food & Drink subclass items
-- whose use-spell is a custom buff name (e.g. Tender Wolf Steak, Smoked Desert Dumplings, Forever food).
local function tooltipFoodDrink(id)
    if not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then return false, false end
    local ok, info = pcall(C_TooltipInfo.GetItemByID, id)
    if not (ok and type(info) == "table" and type(info.lines) == "table") then return false, false end
    local isFood, isDrink = false, false
    for _, line in ipairs(info.lines) do
        local txt = line and line.leftText
        if type(txt) == "string" and not (issecretvalue and issecretvalue(txt)) then
            local low = txt:lower()
            if low:find("remain seated while eating", 1, true)
                or low:find("well fed", 1, true)
                or low:find("restores .- health") then
                isFood = true
            end
            if low:find("remain seated while drinking", 1, true)
                or low:find("restores .- mana") then
                isDrink = true
            end
        end
    end
    return isFood, isDrink
end

local FOOD_NAME_HINTS = {
    "steak", "roast", "stew", "soup", "dumpling", "omelet", "bread", "cheese",
    "pie", "cake", "chops", "squid", "salmon", "snapper", "quail", "jerky",
    "sausage", "ribs", "haunch", "shank", "tuber", "mushroom", "chili",
    "kabob", "bisque", "chowder", "filet", "fillet", "kebab", "bacon", "ham",
    "mutton", "venison", "pork", "feast",
}

function Items.Name(id)
    local name = GetItemInfo(id)
    return name or ("item " .. id)
end

---------------------------------------------------------------------------
-- Classification. Returns nil while the item's data isn't loaded yet; the
-- caller retries after GET_ITEM_INFO_RECEIVED.
---------------------------------------------------------------------------
local cache = {}
Items.missing = false

function Items.Classify(id)
    local c = cache[id]
    if c then return c end
    local _, _, _, _, _, classID, subClassID = GetItemInfoInstant(id)
    if not classID then return nil end
    local name, _, _, itemLevel, minLevel = GetItemInfo(id)
    if not name then
        if RequestLoad then pcall(RequestLoad, id) end
        Items.missing = true
        return nil
    end
    local spell = GetItemSpell(id)
    if classID == CLASS_CONSUMABLE and not spell then
        -- Every consumable has a use spell; nil means it hasn't loaded yet.
        Items.missing = true
        return nil
    end

    c = { name = name, classID = classID, subClassID = subClassID,
          itemLevel = itemLevel or 0, minLevel = minLevel or 0, cats = {} }
    if classID == CLASS_CONSUMABLE then
        if FOOD_SPELLS[spell] then c.cats.food = true end
        if DRINK_SPELLS[spell] then c.cats.drink = true end
        if subClassID == SUB_FOOD_DRINK and not (c.cats.food and c.cats.drink) then
            local tFood, tDrink = tooltipFoodDrink(id)
            if tFood then c.cats.food = true end
            if tDrink then c.cats.drink = true end
            if not c.cats.food and not c.cats.drink then
                local sLow = type(spell) == "string" and spell:lower() or ""
                if sLow:find("food", 1, true) or sLow:find("well fed", 1, true) or sLow:find("feast", 1, true) then
                    c.cats.food = true
                elseif sLow:find("drink", 1, true) then
                    c.cats.drink = true
                else
                    local nLow = name:lower()
                    for _, kw in ipairs(FOOD_NAME_HINTS) do
                        if nLow:find(kw, 1, true) then
                            c.cats.food = true
                            break
                        end
                    end
                end
            end
        end
        if spell == "First Aid" or subClassID == SUB_BANDAGE then c.cats.bandage = true end
        if spell == "Healing Potion" or name:find("Healing Potion", 1, true) then c.cats.healpot = true end
        if spell == "Restore Mana" or name:find("Mana Potion", 1, true) then c.cats.manapot = true end
    elseif classID == CLASS_PROJECTILE then
        c.cats.ammo = true
        c.ammoType = subClassID
    end
    if LURES[id] then c.cats.lure, c.id = true, id end
    cache[id] = c
    return c
end

---------------------------------------------------------------------------
-- Ammo: which projectile the equipped ranged weapon fires.
-- Returns AMMO_ARROW, AMMO_BULLET, false (no ammo needed) or nil (unknown).
---------------------------------------------------------------------------
function Items.WantedAmmo()
    local id = GetInventoryItemID("player", RANGED_SLOT)
    if not id then return nil end
    local _, _, _, _, _, classID, sub = GetItemInfoInstant(id)
    if classID ~= CLASS_WEAPON then return nil end
    if sub == WEAPON_BOW or sub == WEAPON_CROSSBOW then return AMMO_ARROW end
    if sub == WEAPON_GUN then return AMMO_BULLET end
    return false
end

-- How much ammo the equipped quivers or ammo pouches hold (slots x stack size).
-- Returns nil when there's no quiver.
local CLASS_QUIVER = 11
function Items.AmmoCapacity(ammoItems)
    if not (C_Container and C_Container.ContainerIDToInventoryID) then return nil end
    local slots = 0
    for bag = 1, (NUM_BAG_SLOTS or 4) do
        local ok, invID = pcall(C_Container.ContainerIDToInventoryID, bag)
        local id = ok and invID and GetInventoryItemID("player", invID)
        if id then
            local _, _, _, _, _, classID = GetItemInfoInstant(id)
            if classID == CLASS_QUIVER then slots = slots + (C_Container.GetContainerNumSlots(bag) or 0) end
        end
    end
    if slots == 0 then return nil end
    local stack = 200
    for id in pairs(ammoItems or {}) do
        local s = select(8, GetItemInfo(id))
        if s and s > 0 then stack = s; break end
    end
    return slots * stack
end

function Items.AmmoLabel()
    local wanted = Items.WantedAmmo()
    if wanted == AMMO_ARROW then return "Arrows" end
    if wanted == AMMO_BULLET then return "Bullets" end
    return "Ammo"
end

---------------------------------------------------------------------------
-- Pet food: the pet's food types (from the game) mapped to item IDs
-- (QuestieDB's PetFood table, generated from the Forever client).
---------------------------------------------------------------------------
local petSet, petSetKey

local function foodTypesFrom(fn, ...)
    if not fn then return nil end
    local r = { pcall(fn, ...) }
    if not r[1] then return nil end
    local types = type(r[2]) == "table" and r[2] or { select(2, unpack(r)) }
    local out = {}
    for _, t in ipairs(types) do
        if type(t) == "string" and t ~= "" then out[#out + 1] = t end
    end
    return #out > 0 and out or nil
end

-- Records what the pet eats. Uses the live pet when it's out, otherwise the
-- stable's slot 1 (the active pet on Forever). Returns true if it changed.
function Items.UpdatePet()
    local P, S = C_PetInfo, C_StableInfo
    local pet
    if UnitExists("pet") then
        local types = foodTypesFrom(P and P.GetPetFoodTypes)
        if types then
            pet = { name = UnitName("pet"), family = UnitCreatureFamily and UnitCreatureFamily("pet"),
                    level = UnitLevel("pet"), foodTypes = types }
        end
    end
    if not pet and not FP.db.pet and S and S.GetStablePetInfo then
        local ok, info = pcall(S.GetStablePetInfo, 1)
        local types = foodTypesFrom(S.GetStablePetFoodTypes, 1)
        if ok and type(info) == "table" and types then
            pet = { name = info.name, family = info.familyName, level = info.level, foodTypes = types }
        end
    end
    if not pet then return false end
    local old = FP.db.pet
    local changed = not old or old.name ~= pet.name or table.concat(old.foodTypes or {}, ",") ~= table.concat(pet.foodTypes, ",")
    FP.db.pet = pet
    return changed
end

local function questiePetFood()
    local L = _G.LibQuestieDB
    if not (L and L.Support and L.Support.Get) then return nil end
    local ok, pf = pcall(L.Support.Get, "PetFood")
    if ok and type(pf) == "table" and pf.itemIdsByFoodType and pf.foodTypesByName then return pf end
    return nil
end

-- Returns a set of item IDs the pet eats, or nil when we can't tell.
function Items.PetFoodSet()
    local pet = FP.db.pet
    if not (pet and pet.foodTypes) then return nil end
    local key = table.concat(pet.foodTypes, ",")
    if petSet and petSetKey == key then return petSet end
    local pf = questiePetFood()
    if not pf then return nil end
    local set = {}
    for _, typeName in ipairs(pet.foodTypes) do
        local typeID = pf.foodTypesByName[typeName]
        for _, itemID in ipairs((typeID and pf.itemIdsByFoodType[typeID]) or {}) do
            set[itemID] = true
        end
    end
    petSet, petSetKey = set, key
    return set
end

-- Without QuestieDB, ask the game directly (only works while the pet is out).
local function petCanEat(id)
    local set = Items.PetFoodSet()
    if set then return set[id] == true end
    if UnitExists("pet") and C_PetInfo and C_PetInfo.CanPetEatItem then
        local ok, yes = pcall(C_PetInfo.CanPetEatItem, id)
        return ok and yes == true
    end
    return false
end
Items.PetCanEat = petCanEat

---------------------------------------------------------------------------
-- Which categories an item counts toward (including tracked items).
---------------------------------------------------------------------------
function Items.CategoriesOf(id, wantedAmmo)
    local out = {}
    local c = Items.Classify(id)
    if c then
        for cat in pairs(c.cats) do
            if cat ~= "ammo" or not wantedAmmo or c.ammoType == wantedAmmo then
                out[cat] = true
            end
        end
    end
    if FP.db.pet and petCanEat(id) then out.petfood = true end
    if FP.db.tracked[id] then out["item:" .. id] = true end
    return out, c
end

---------------------------------------------------------------------------
-- Bags
---------------------------------------------------------------------------
function Items.BagIDs()
    local ids = {}
    local last = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
    for bag = 0, last do ids[#ids + 1] = bag end
    -- The reagent bag holds crafting materials and some consumables (Demonic Rune).
    local reagent = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
    if type(reagent) == "number" and reagent > last then ids[#ids + 1] = reagent end
    return ids
end

function Items.BankBagIDs()
    local ids = {}
    if Enum and Enum.BagIndex then
        for name, id in pairs(Enum.BagIndex) do
            if name:find("^CharacterBankTab_%d") then ids[#ids + 1] = id end
        end
    end
    table.sort(ids)
    return ids
end

local function slotInfo(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local info = C_Container.GetContainerItemInfo(bag, slot)
        if info then return info.itemID, info.stackCount, info.hyperlink end
        return nil
    end
    local _, count, _, _, _, _, link = GetContainerItemInfo(bag, slot)
    local id = link and tonumber(link:match("item:(%d+)"))
    return id, count, link
end

local function numSlots(bag)
    if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(bag) or 0 end
    return GetContainerNumSlots(bag) or 0
end

-- Count every category across the given bags.
-- Returns counts[cat] = n and items[cat][itemID] = n.
function Items.Count(bagIDs)
    local counts, items = {}, {}
    local wanted = Items.WantedAmmo()
    Items.missing = false
    for _, bag in ipairs(bagIDs) do
        for slot = 1, numSlots(bag) do
            local id, n = slotInfo(bag, slot)
            if id then
                n = n or 1
                local cats, c = Items.CategoriesOf(id, wanted)
                for cat in pairs(cats) do
                    Items.Remember(cat, id, c)
                    counts[cat] = (counts[cat] or 0) + n
                    items[cat] = items[cat] or {}
                    items[cat][id] = (items[cat][id] or 0) + n
                end
            end
        end
    end
    return counts, items
end

-- Every item in the given bags: { [itemID] = count }.
function Items.CountAll(bagIDs, links)
    local out = {}
    for _, bag in ipairs(bagIDs) do
        for slot = 1, numSlots(bag) do
            local id, n, link = slotInfo(bag, slot)
            if links and link then links[#links + 1] = link end
            if id then out[id] = (out[id] or 0) + (n or 1) end
        end
    end
    return out
end

-- A lure's data from Fishing.lua: { id, bonus, name, req } (req = Fishing skill), or nil.
function Items.Lure(id)
    for _, l in ipairs(FP.Fishing and FP.Fishing.LURES or {}) do
        if l.id == id then return l end
    end
end

-- Can you use it yet? Lures need Fishing skill, everything else a character level.
function Items.CanUse(id, level)
    local lure = Items.Lure(id)
    if lure then
        local skill = FP.Fishing.Skill and FP.Fishing.Skill()
        return not skill or skill >= (lure.req or 0)
    end
    return (level or 0) <= UnitLevel("player")
end

-- How "good" an item is within a category: required level, item level for pet food
-- (most pet food has no level requirement), or the Fishing bonus for lures.
function Items.Rank(cat, c)
    if not c then return 0 end
    if cat == "lure" then
        local lure = Items.Lure(c.id)
        return lure and lure.bonus or 0
    end
    return (cat == "petfood" and c.itemLevel or c.minLevel) or 0
end

-- Standard Classic / WoW: Forever gold-vendor tier thresholds.
-- food/drink/ammo use required level (minLevel); petfood uses itemLevel
-- (pets get full happiness from food with itemLevel >= petLevel - 10).
local VENDOR_TIERS = {
    food    = { 0, 5, 15, 25, 35, 45 },
    drink   = { 0, 5, 15, 25, 35, 45 },
    ammo    = { 0, 10, 25, 40 },
    petfood = { 5, 15, 25, 35, 45, 55 },
}

-- Highest vendor rank normally available from unlimited gold vendors for the
-- player's current level. Adapts upward automatically if you visit a vendor
-- selling a higher-level unlimited item on Forever (ignores conjured/crafted
-- items only seen in bags).
function Items.ExpectedVendorRank(cat, playerLevel)
    local tiers = VENDOR_TIERS[cat]
    if not tiers then return nil end
    local lvl = playerLevel or (UnitLevel and UnitLevel("player")) or 1
    local cap = lvl
    if cat == "petfood" then
        local pl = FP.db and FP.db.pet and FP.db.pet.level
        if pl and pl > 0 then cap = math.min(pl, lvl) end
    end
    local best = tiers[1]
    for _, t in ipairs(tiers) do
        if t <= cap then best = t end
    end
    local seen = FP.db and FP.db.seen and FP.db.seen[cat]
    if seen then
        for _, s in pairs(seen) do
            if s.v and (s.l or 0) <= cap and s.l > best then
                best = s.l
            end
        end
    end
    return best
end

-- Human-readable rank label ("lvl 45", or "ilvl 45" for pet food).
function Items.RankLabel(cat, rank)
    rank = rank or 0
    if cat == "petfood" then return "ilvl " .. rank end
    return "lvl " .. math.max(rank, 1)
end

-- Categories where you can choose which item to buy.
Items.PICKABLE = { food = true, drink = true, petfood = true, ammo = true, bandage = true, healpot = true, manapot = true, lure = true }

-- Remember items seen at vendors or carried, per category, so the "Buy" picker
-- can offer them later: FP.db.seen[cat][itemID] = { n = name, l = rank, v = fromUnlimitedVendor }.
function Items.Remember(cat, id, c, fromVendor)
    if not Items.PICKABLE[cat] then return end
    FP.db.seen = FP.db.seen or {}
    local s = FP.db.seen[cat]
    if not s then s = {}; FP.db.seen[cat] = s end
    if s[id] then
        if fromVendor then s[id].v = true end
        return
    end
    c = c or Items.Classify(id)
    if c then s[id] = { n = c.name, l = Items.Rank(cat, c), v = fromVendor and true or nil } end
end

function Items.Icon(id)
    if C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(id) end
    return GetItemIcon and GetItemIcon(id)
end

-- Highest required level among the items of a category (for "your food is
-- from 15 levels ago" warnings).
function Items.BestMinLevel(itemSet)
    local best
    for id in pairs(itemSet or {}) do
        local c = Items.Classify(id)
        if c and (not best or c.minLevel > best) then best = c.minLevel end
    end
    return best
end
