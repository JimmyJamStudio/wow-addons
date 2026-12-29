-- EZGG: class macro library and the weapon swap builder
local _, FP = ...
local Macros = {}
FP.Macros = Macros

local GetInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local QUESTION_MARK = 134400
local MACRO_LIMIT = 255
local DUAL_WIELD = 674

---------------------------------------------------------------------------
-- Library. See docs/MACROS.md for where each one came from.
---------------------------------------------------------------------------
local LIBRARY = {
    HUNTER = {
        {
            name = "EZGG Aspects",
            title = "Aspect swap: Cheetah / Hawk",
            desc = "Each press switches between the two. Verified on Forever.",
            body = "#showtooltip\n/castsequence !Aspect of the Cheetah, !Aspect of the Hawk",
            spells = { "Aspect of the Cheetah", "Aspect of the Hawk" },
        },
        {
            name = "EZGG Aspects Mod",
            title = "Aspect swap: Hawk, Shift = Cheetah",
            desc = "Never gets out of step. Untested on Forever.",
            body = "#showtooltip\n/cast [mod:shift] !Aspect of the Cheetah; !Aspect of the Hawk",
            spells = { "Aspect of the Cheetah", "Aspect of the Hawk" },
        },
        {
            name = "EZGG Feign Pet",
            title = "Feign Death + call pet back",
            desc = "Stops shooting, sets your pet to passive and recalls it, then Feigns. Set your pet back to defensive afterwards. Untested on Forever.",
            body = "#showtooltip Feign Death\n/stopattack\n/stopcasting\n/petpassive\n/petfollow\n/cast [combat] Feign Death",
            spells = { "Feign Death" },
        },
        {
            name = "EZGG Pet Dash",
            title = "Send pet in with Dash",
            desc = "Pet attacks your target and uses Dash (cats, wolves, hyenas). Untested on Forever.",
            body = "#showtooltip\n/petattack\n/cast Dash",
        },
    },
}

local function knowsSpell(name)
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, name)
        if ok and info then return true end
    end
    if GetSpellInfo then return GetSpellInfo(name) ~= nil end
    return true
end

-- Create the macro (or update it if one with this name exists) and put it
-- on the cursor so the player can drop it on a bar.
function Macros.Install(name, body)
    if InCombatLockdown() then FP:Print("Macros can't be changed in combat."); return false end
    if #body > MACRO_LIMIT then FP:Print("That macro is too long (" .. #body .. " of 255 characters)."); return false end
    local index = GetMacroIndexByName(name)
    local ok, res
    if index and index > 0 then
        ok, res = pcall(EditMacro, index, name, QUESTION_MARK, body)
    else
        ok, res = pcall(CreateMacro, name, QUESTION_MARK, body, true)
    end
    if not ok or not res then
        FP:Print("Couldn't create the macro. Your character macro slots may be full. (" .. tostring(res) .. ")")
        return false
    end
    index = GetMacroIndexByName(name)
    if index and index > 0 then
        PickupMacro(index)
        FP:Print("Macro \"" .. name .. "\" is on your cursor. Drop it on an action bar. It's also under /macro, Character tab.")
    end
    return true
end

---------------------------------------------------------------------------
-- Weapon candidates from bags and equipped slots
---------------------------------------------------------------------------
local SLOT_KINDS = {
    twoH = { INVTYPE_2HWEAPON = true },
    mh   = { INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true },
    oh   = { INVTYPE_WEAPON = true, INVTYPE_WEAPONOFFHAND = true, INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true },
}

local function collect()
    local byName, list = {}, {}
    local function add(link, equippedSlot)
        if not link then return end
        local id = tonumber(link:match("item:(%d+)"))
        local name = link:match("%[(.-)%]")
        if not (id and name) then return end
        local _, _, subType, equipLoc, icon = GetInstant(id)
        if not equipLoc then return end
        local w = byName[name]
        if w then
            w.copies = w.copies + 1
            if equippedSlot then w.equipped = equippedSlot end
            return
        end
        w = { id = id, name = name, link = link, subType = subType, equipLoc = equipLoc, icon = icon,
              copies = 1, equipped = equippedSlot }
        byName[name] = w
        list[#list + 1] = w
    end
    add(GetInventoryItemLink("player", 16), 16)
    add(GetInventoryItemLink("player", 17), 17)
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.hyperlink then add(info.hyperlink) end
        end
    end
    return list, byName
end

local function candidates(kind)
    local out = {}
    for _, w in ipairs((collect())) do
        if SLOT_KINDS[kind][w.equipLoc] then out[#out + 1] = w end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

local function freeBagSlots()
    local free = 0
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        local n, family = C_Container.GetContainerNumFreeSlots(bag)
        if n and (not family or family == 0) then free = free + n end
    end
    return free
end

---------------------------------------------------------------------------
-- The swap macro
---------------------------------------------------------------------------
local SWAP_NAME = "EZGG Weapon Swap"

-- One button: with the two-hander equipped it equips the pair, otherwise the
-- two-hander. The check uses the two-hander's weapon type (e.g. "Staves").
function Macros.SwapBody(p, useIDs)
    local function ref(w) return useIDs and ("item:" .. w.id) or w.name end
    local lines = {
        "#showtooltip",
        string.format("/equip [noequipped:%s] %s", p.twoH.subType, ref(p.twoH)),
        string.format("/equipslot [equipped:%s] 16 %s", p.twoH.subType, ref(p.mh)),
    }
    if p.oh then
        lines[#lines + 1] = string.format("/equipslot [equipped:%s] 17 %s", p.twoH.subType, ref(p.oh))
    end
    return table.concat(lines, "\n")
end

local function swapPicks()
    FP.db.swap = FP.db.swap or {}
    return FP.db.swap
end

-- Returns body (or nil) and a list of warnings for the current picks.
function Macros.SwapStatus()
    local p = swapPicks()
    local warnings = {}
    if not p.twoH or not p.mh then
        return nil, { "Pick a two-hander and a main hand (off hand is optional)." }
    end
    local _, byName = collect()
    for _, key in ipairs({ "twoH", "mh", "oh" }) do
        local w = p[key]
        if w and not byName[w.name] then
            warnings[#warnings + 1] = "|cffff4040" .. w.name .. " isn't in your bags or equipped.|r"
        end
    end
    if p.oh and p.oh.name == p.mh.name and (byName[p.mh.name] and byName[p.mh.name].copies or 0) < 2 then
        warnings[#warnings + 1] = "|cffff4040Main hand and off hand are the same item, and you only have one.|r"
    end
    if p.oh and (p.oh.equipLoc == "INVTYPE_WEAPON" or p.oh.equipLoc == "INVTYPE_WEAPONOFFHAND")
        and IsPlayerSpell and not IsPlayerSpell(DUAL_WIELD) then
        warnings[#warnings + 1] = "|cffffd200You don't know Dual Wield yet, so the off-hand weapon won't equip. Check your class trainer.|r"
    end
    if p.oh and freeBagSlots() < 1 then
        warnings[#warnings + 1] = "|cffffd200Swapping back to the two-hander needs 1 free bag slot, and your bags are full.|r"
    end
    local body = Macros.SwapBody(p, false)
    if #body > MACRO_LIMIT then
        body = Macros.SwapBody(p, true)
        warnings[#warnings + 1] = "Item names were too long for one macro, so it uses item IDs instead."
    end
    return body, warnings
end

---------------------------------------------------------------------------
-- Travel Mode Gear Swap (FP.Travel)
-- Auto-swaps mount-speed & travel gear when mounting/dismounting (or via
-- manual /ezgg travel toggle), auto-restores normal gear after combat if you
-- dismount in combat, and auto-locks every travel & saved combat item in Keep.
---------------------------------------------------------------------------
local Travel = {}
FP.Travel = Travel

local TRAVEL_SLOTS = {
    { slot = 10, name = "Hands",     locs = { INVTYPE_HAND = true },    hint = "e.g. +5% mount speed gloves or Riding Skill enchant" },
    { slot = 8,  name = "Feet",      locs = { INVTYPE_FEET = true },    hint = "e.g. boots with Mithril Spurs (+4% mount speed)" },
    { slot = 13, name = "Trinket 1", locs = { INVTYPE_TRINKET = true }, hint = "Top trinket slot on your character sheet. Replaces whatever is in Trinket 1." },
    { slot = 14, name = "Trinket 2", locs = { INVTYPE_TRINKET = true }, hint = "Bottom trinket slot (Auto-detect default for Carrot on a Stick, leaving Trinket 1 alone)." },
    { slot = 6,  name = "Waist",     locs = { INVTYPE_WAIST = true },   hint = "Optional (e.g. Azure Silk Belt swim speed)" },
    { slot = 1,  name = "Head",      locs = { INVTYPE_HEAD = true },    hint = "Optional (e.g. Deepdive / Goblin Rocket Helmet)" },
    { slot = 15, name = "Back",      locs = { INVTYPE_CLOAK = true },   hint = "Optional (e.g. Parachute Cloak)" },
}

local SLOT_NAME = {}
for _, def in ipairs(TRAVEL_SLOTS) do SLOT_NAME[def.slot] = def.name end

local KNOWN_MOUNT_ITEMS = {
    [11122] = "Carrot on a Stick (+3% mount speed)",
    [25653] = "Riding Crop (+10% mount speed)",
    [32863] = "Skybreaker Whip (+10% mount speed)",
}

local KNOWN_MOUNT_ENCHANTS = {
    [930] = "Riding Skill (+2% mount speed)",
    [464] = "Mithril Spurs (+4% mount speed)",
}

local function travelDB()
    FP.db = FP.db or {}
    FP.db.travel = FP.db.travel or { autoSwap = true, slots = {}, savedNormal = {}, normalSlots = {}, wearing = false }
    FP.db.travel.slots = FP.db.travel.slots or {}
    FP.db.travel.savedNormal = FP.db.travel.savedNormal or {}
    FP.db.travel.normalSlots = FP.db.travel.normalSlots or {}
    -- emptied: slots the player cleared with "x", which EZGG never fills by itself. Setups from
    -- before this start without any, so their empty slots get filled too. (0.3.48 wrongly
    -- counted every empty slot of an older setup as cleared, in "cleared".)
    FP.db.travel.cleared = nil
    FP.db.travel.emptied = FP.db.travel.emptied or {}
    return FP.db.travel
end

local function itemIDFromLink(link)
    return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
end

local function enchantIDFromLink(link)
    return type(link) == "string" and tonumber(link:match("item:%d+:(%d+)")) or nil
end

local function itemNameFromLink(link)
    return type(link) == "string" and link:match("%[(.-)%]") or nil
end

local function makeItemEntry(link)
    local id = itemIDFromLink(link)
    if not id then return nil end
    local name = itemNameFromLink(link) or (FP.Items and FP.Items.Name and FP.Items.Name(id)) or ("Item " .. id)
    local icon = GetInstant and select(5, GetInstant(id))
    return { id = id, link = link, name = name, icon = icon }
end

local function stripColors(s)
    if type(s) ~= "string" then return "" end
    return s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
end

local function textHasMountSpeed(txt)
    if type(txt) ~= "string" or txt == "" then return nil end
    local clean = stripColors(txt)
    local low = clean:lower()
    -- "Cannot be used while mounted" isn't a bonus.
    if low:find("cannot", 1, true) or low:find("can't", 1, true) or low:find("not usable", 1, true) then return nil end
    if low:find("mount speed", 1, true)
        or low:find("mounted speed", 1, true)
        or low:find("mounted movement speed", 1, true)
        or low:find("riding speed", 1, true)
        or low:find("mithril spurs", 1, true)
        or low:find("riding skill", 1, true)
        or low:find("while mounted", 1, true)
        or (low:find("mount", 1, true) and low:find("speed", 1, true))
        or (low:find("riding", 1, true) and low:find("speed", 1, true)) then
        return clean
    end
    return nil
end

local function tooltipLinesHasMountSpeed(lines)
    if type(lines) ~= "table" then return nil end
    for _, l in ipairs(lines) do
        if type(l) == "table" then
            local hit = textHasMountSpeed(l.leftText or l.text) or textHasMountSpeed(l.rightText)
            if hit then return hit end
        elseif type(l) == "string" then
            local hit = textHasMountSpeed(l)
            if hit then return hit end
        end
    end
    return nil
end

local scanTip
local function scanTooltipForMountSpeed(bag, slot, invSlot, link)
    -- 1. Known Classic item IDs & enchant IDs (instant, zero API calls)
    local id = itemIDFromLink(link)
    if id and KNOWN_MOUNT_ITEMS[id] then return KNOWN_MOUNT_ITEMS[id] end
    local ench = enchantIDFromLink(link)
    if ench and KNOWN_MOUNT_ENCHANTS[ench] then return KNOWN_MOUNT_ENCHANTS[ench] end
    -- 2. Modern Midnight / Forever 1.60.1 C_TooltipInfo API (catches custom Forever mount-speed gear & enchants!)
    local hadLines = false
    if C_TooltipInfo then
        local info
        if bag ~= nil and slot ~= nil and C_TooltipInfo.GetBagItem then
            local ok, res = pcall(C_TooltipInfo.GetBagItem, bag, slot)
            if ok then info = res end
        elseif invSlot and C_TooltipInfo.GetInventoryItem then
            local ok, res = pcall(C_TooltipInfo.GetInventoryItem, "player", invSlot)
            if ok then info = res end
        end
        if info and info.lines and #info.lines > 0 then
            hadLines = true
            local hit = tooltipLinesHasMountSpeed(info.lines)
            if hit then return hit end
        end
        if not hadLines and link and C_TooltipInfo.GetHyperlink then
            local ok, res = pcall(C_TooltipInfo.GetHyperlink, link)
            if ok and res and res.lines and #res.lines > 0 then
                hadLines = true
                local hit = tooltipLinesHasMountSpeed(res.lines)
                if hit then return hit end
            end
        end
    end
    -- 3. Classic hidden scanning tooltip fallback (also catches enchants if C_TooltipInfo returned no lines)
    if not hadLines and CreateFrame and UIParent then
        if not scanTip then
            scanTip = CreateFrame("GameTooltip", "EZGGTravelScanTip", UIParent, "GameTooltipTemplate")
            scanTip:SetOwner(UIParent, "ANCHOR_NONE")
        end
        scanTip:ClearLines()
        local ok = false
        if bag ~= nil and slot ~= nil and scanTip.SetBagItem then
            ok = pcall(scanTip.SetBagItem, scanTip, bag, slot)
        elseif invSlot and scanTip.SetInventoryItem then
            ok = pcall(scanTip.SetInventoryItem, scanTip, "player", invSlot)
        elseif link and scanTip.SetHyperlink then
            ok = pcall(scanTip.SetHyperlink, scanTip, link)
        end
        if ok then
            local lines = {}
            for i = 1, (scanTip:NumLines() or 0) do
                local fsL = _G["EZGGTravelScanTipTextLeft" .. i]
                local txtL = fsL and fsL.GetText and fsL:GetText()
                if txtL then lines[#lines + 1] = txtL end
                local fsR = _G["EZGGTravelScanTipTextRight" .. i]
                local txtR = fsR and fsR.GetText and fsR:GetText()
                if txtR then lines[#lines + 1] = txtR end
            end
            return tooltipLinesHasMountSpeed(lines)
        end
    end
    return nil
end

-- Collect all equippable items for a specific inventory slot (from equipped + bags).
function Travel.Candidates(invSlot)
    local slotDef
    for _, d in ipairs(TRAVEL_SLOTS) do if d.slot == invSlot then slotDef = d; break end end
    if not slotDef then return {} end
    local out, seen = {}, {}
    local function consider(link, bag, slot, eqSlot, bound)
        if not link then return end
        local id = itemIDFromLink(link)
        local name = itemNameFromLink(link)
        if not (id and name) then return end
        local _, _, _, equipLoc, icon = GetInstant(id)
        if not (equipLoc and slotDef.locs[equipLoc]) then return end
        local key = link
        if seen[key] then return end
        seen[key] = true
        local bonus = scanTooltipForMountSpeed(bag, slot, eqSlot, link)
        out[#out + 1] = {
            id = id, link = link, name = name, icon = icon,
            equipped = eqSlot ~= nil,
            equippedSlot = eqSlot,
            bound = bound,
            mountBonus = bonus,
        }
    end
    -- Check equipped slots that fit this loc (both trinkets for trinket slots!)
    local eqSlots = (invSlot == 13 or invSlot == 14) and { 13, 14 } or { invSlot }
    for _, es in ipairs(eqSlots) do
        if GetInventoryItemLink then consider(GetInventoryItemLink("player", es), nil, nil, es) end
    end
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        local n = C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerNumSlots(bag) or 0
        for slot = 1, n do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.hyperlink then consider(info.hyperlink, bag, slot, nil, info.isBound) end
        end
    end
    table.sort(out, function(a, b)
        if (a.mountBonus ~= nil) ~= (b.mountBonus ~= nil) then return a.mountBonus ~= nil end
        return a.name < b.name
    end)
    return out
end

local function isSameEntry(curLink, entry)
    if not (curLink and entry) then return false end
    if entry.link and curLink == entry.link then return true end
    local cid = itemIDFromLink(curLink)
    if cid ~= entry.id then return false end
    -- If either has a distinct enchant (e.g. Mithril Spurs vs normal boots), compare enchant IDs too!
    local ce, ee = enchantIDFromLink(curLink), enchantIDFromLink(entry.link)
    return ce == ee
end

local function findInBags(entry)
    if not (entry and entry.id) then return nil, nil end
    local fallbackBag, fallbackSlot
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        local n = C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerNumSlots(bag) or 0
        for slot = 1, n do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.hyperlink then
                if entry.link and info.hyperlink == entry.link then
                    return bag, slot
                elseif not fallbackBag and itemIDFromLink(info.hyperlink) == entry.id then
                    local ce, ee = enchantIDFromLink(info.hyperlink), enchantIDFromLink(entry.link)
                    if ce == ee then
                        return bag, slot
                    end
                    fallbackBag, fallbackSlot = bag, slot
                end
            end
        end
    end
    return fallbackBag, fallbackSlot
end

local function rememberNormalIfWorn(db, invSlot, travelItem)
    local curLink = GetInventoryItemLink and GetInventoryItemLink("player", invSlot)
    if curLink and not isSameEntry(curLink, travelItem) then
        db.normalSlots[invSlot] = makeItemEntry(curLink)
    end
end

local function travelSlotState(invSlot, travelItem)
    if not travelItem then return "empty" end
    local curLink = GetInventoryItemLink and GetInventoryItemLink("player", invSlot)
    if isSameEntry(curLink, travelItem) then return "worn" end
    if invSlot == 13 or invSlot == 14 then
        local other = (invSlot == 13) and 14 or 13
        local otherLink = GetInventoryItemLink and GetInventoryItemLink("player", other)
        if isSameEntry(otherLink, travelItem) then return "worn_other" end
    end
    local bag, slot = findInBags(travelItem)
    if bag and slot then return "bag", bag, slot end
    return "missing"
end

-- Fishing gear (Fishing.lua) reuses the exact-item bag lookup and equip.
Travel._FindInBags = findInBags

-- Auto-detect mount-speed gear in bags & equipped slots (Carrot, Mithril Spurs, Riding Skill, +Forever custom items!).
-- fillOnly (by itself when you mount): only empty slots you didn't clear, and only gear
-- that's safe to put on without asking.
local BIND_ON_EQUIP = 2
local function safeToWear(c)
    if c.equippedSlot then return true end
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not getInfo then return true end
    local ok, _, _, _, _, minLevel, _, _, _, _, _, _, _, _, bindType = pcall(getInfo, c.link)
    if not ok then return true end
    if minLevel and UnitLevel and minLevel > (UnitLevel("player") or 0) then return false end
    return not (bindType == BIND_ON_EQUIP and not c.bound)   -- wearing it would bind it
end

function Travel.AutoDetect(announce, fillOnly)
    local db = travelDB()
    local function open(slot) return not fillOnly or not (db.slots[slot] or db.emptied[slot]) end
    local function fits(c) return c.mountBonus and (not fillOnly or safeToWear(c)) end
    local found, alreadyWorn = {}, {}
    local usedTrinketLinks = {}

    local function assign(targetSlot, c)
        local entry = { id = c.id, link = c.link, name = c.name, icon = c.icon }
        db.slots[targetSlot] = entry
        db.emptied[targetSlot] = nil
        rememberNormalIfWorn(db, targetSlot, entry)
        local st = travelSlotState(targetSlot, entry)
        found[#found + 1] = string.format("%s: %s", SLOT_NAME[targetSlot], c.name)
        if (st == "worn" or st == "worn_other") and not (db.savedNormal[targetSlot] or db.normalSlots[targetSlot]) then
            alreadyWorn[#alreadyWorn + 1] = SLOT_NAME[targetSlot]
        end
    end

    -- Non-trinket slots first, then trinkets (respecting whichever trinket slot a worn mount trinket is already in,
    -- and defaulting bag trinkets like Carrot on a Stick to Trinket 2 / Bottom so Trinket 1 stays untouched!).
    for _, checkSlot in ipairs({ 10, 8, 15, 1, 6 }) do
        for _, c in ipairs(open(checkSlot) and Travel.Candidates(checkSlot) or {}) do
            if fits(c) then
                assign(checkSlot, c)
                break
            end
        end
    end
    local trinketCands = (open(13) or open(14)) and Travel.Candidates(14) or {}
    if fillOnly then
        for _, s in ipairs({ 13, 14 }) do
            if db.slots[s] and db.slots[s].link then usedTrinketLinks[db.slots[s].link] = true end
        end
    end
    local assignedSlot = {}
    -- Pass 1: if a mount-speed trinket is already worn in Trinket 1 or Trinket 2, keep it in that exact slot.
    for _, c in ipairs(trinketCands) do
        if fits(c) and (c.equippedSlot == 13 or c.equippedSlot == 14) and not assignedSlot[c.equippedSlot]
            and open(c.equippedSlot) and not usedTrinketLinks[c.link] then
            assign(c.equippedSlot, c)
            assignedSlot[c.equippedSlot] = true
            usedTrinketLinks[c.link] = true
        end
    end
    -- Pass 2: place remaining bag mount-speed trinkets into Trinket 2 (Bottom) first, then Trinket 1 (Top).
    for _, targetSlot in ipairs({ 14, 13 }) do
        if not assignedSlot[targetSlot] and open(targetSlot) then
            for _, c in ipairs(trinketCands) do
                if fits(c) and not usedTrinketLinks[c.link] then
                    assign(targetSlot, c)
                    assignedSlot[targetSlot] = true
                    usedTrinketLinks[c.link] = true
                    break
                end
            end
        end
    end

    if fillOnly then
        if #found == 0 then return 0 end
        FP:Print("|cff33f29eFound mount-speed gear:|r " .. table.concat(found, "  ·  ")
            .. ". It goes on when you mount and comes off when you dismount. Change it with /ezgg gear.")
    end
    if FP.Keep and FP.Keep.Changed then FP.Keep.Changed() end
    if announce then
        if #found > 0 then
            FP:Print("|cff33f29eAuto-detected mount-speed gear:|r " .. table.concat(found, "  ·  "))
            if #alreadyWorn > 0 then
                FP:Print("|cffffd240Tip:|r You're already wearing your Travel " .. table.concat(alreadyWorn, "/")
                    .. " — put your normal combat gear on once so EZGG knows what to swap back to when you dismount.")
            end
        else
            FP:Print("No mount-speed items detected automatically — pick any travel items manually in Gear & Macros.")
        end
    end
    if Macros.Update then Macros.Update() end
    return #found
end

local function equipBagSlotToInv(bag, slot, invSlot, entry)
    if not (bag and slot and invSlot) then return false end
    local info = C_Container and C_Container.GetContainerItemInfo and C_Container.GetContainerItemInfo(bag, slot)
    if info and info.isLocked then return false end

    -- 1. Exact bag+slot cursor swap (preserves exact item when two copies have different enchants)
    local pickup = (C_Container and C_Container.PickupContainerItem) or PickupContainerItem
    if pickup and (EquipCursorItem or PickupInventoryItem) then
        if CursorHasItem and CursorHasItem() and ClearCursor then pcall(ClearCursor) end
        local okP = pcall(pickup, bag, slot)
        if okP and (not CursorHasItem or CursorHasItem()) then
            local okE = false
            if EquipCursorItem then
                okE = pcall(EquipCursorItem, invSlot)
            end
            if (not okE or (CursorHasItem and CursorHasItem())) and PickupInventoryItem then
                okE = pcall(PickupInventoryItem, invSlot)
            end
            if CursorHasItem and CursorHasItem() then
                -- Never leave an item stranded on the cursor: return it cleanly to its bag slot.
                pcall(pickup, bag, slot)
                if ClearCursor then pcall(ClearCursor) end
            elseif okE then
                return true
            end
        elseif CursorHasItem and CursorHasItem() and ClearCursor then
            pcall(ClearCursor)
        end
    end

    -- 2. Direct API fallback (C_Item.EquipItemByName / EquipItemByName)
    local equipByName = (C_Item and C_Item.EquipItemByName) or EquipItemByName
    if equipByName and entry then
        local ref = entry.link or entry.id or entry.name
        if ref then
            local ok = pcall(equipByName, ref, invSlot)
            if ok then return true end
        end
    end
    return false
end
Travel._EquipFromBag = function(bag, slot, invSlot, entry) return equipBagSlotToInv(bag, slot, invSlot, entry) end

function Travel.HasSlots()
    local db = travelDB()
    return next(db.slots) ~= nil
end

local function isMountedNow()
    return (IsMounted and IsMounted()) and true or false
end

-- Casting or channelling right now. A Hearthstone (or any cast) started on a mount dismounts
-- you at the start of the cast: swapping gear then fights the cast and the teleport after it.
local function castingWith(fn)
    if not fn then return false end
    local ok, name = pcall(fn, "player")
    return ok and name ~= nil
end
local function castingNow()
    if castingWith(UnitCastingInfo) or castingWith(UnitChannelInfo) then return true end
    return false
end

-- Is this one of your Travel Gear pieces (in any slot)?
local function isTravelPiece(db, link)
    for _, item in pairs(db.slots) do
        if isSameEntry(link, item) then return true end
    end
    return false
end

-- Travel Gear that's in your bags instead of on you.
local function travelWaiting(db)
    for invSlot, item in pairs(db.slots) do
        if travelSlotState(invSlot, item) == "bag" then return true end
    end
    return false
end

local lastAutoMounted = isMountedNow()
local pendingEquip, pendingRestore = false, false
local CONFIRM_DELAY, CONFIRM_RETRIES = 1.5, 2
local confirmTries = 0
-- castWait: an automatic swap back is waiting for your cast to end.
-- loading: between leaving the world and entering it again (the zone-in check swaps back).
local castWait, loading = false, false
-- deadWait: a swap back was due while you were dead or a ghost. The game refuses gear changes
-- then, so EZGG waits and swaps back once you're alive again.
local deadWait = false
local function isDeadNow()
    if not UnitIsDeadOrGhost then return false end
    local ok, dead = pcall(UnitIsDeadOrGhost, "player")
    if not ok or (issecretvalue and issecretvalue(dead)) then return false end
    return dead == true
end
-- Last "Normal gear not found in bags" set reported by an automatic retry: banked/mailed gear is
-- retried quietly after every fight (db.wearing & savedNormal are kept so nothing is lost), but
-- the same missing set is only announced once.
local lastMissingReport = nil

function Travel.EquipTravel(quiet)
    local db = travelDB()
    if not Travel.HasSlots() then
        if not quiet then FP:Print("No Travel Gear configured yet. Open /ezgg gear to pick mount-speed items.") end
        return false
    end
    if InCombatLockdown and InCombatLockdown() then
        pendingEquip = true
        pendingRestore = false
        if not quiet then FP:Print("In combat — Travel Gear will equip once combat ends.") end
        return false
    end
    pendingEquip = false
    pendingRestore = false
    lastAutoMounted = isMountedNow()

    local swapped, alreadyOn = 0, 0
    local missing, failed = {}, {}
    for invSlot, travelItem in pairs(db.slots) do
        local st, bag, slot = travelSlotState(invSlot, travelItem)
        if st == "worn" or st == "worn_other" then
            alreadyOn = alreadyOn + 1
        elseif st == "bag" and bag and slot then
            local curLink = GetInventoryItemLink and GetInventoryItemLink("player", invSlot)
            -- Mounting in fishing gear: Fishing hands over what you wore before it, so your
            -- real gear (not the fishing hat) comes back when you dismount.
            local handed = FP.Fishing and FP.Fishing.ClaimHandoff and FP.Fishing.ClaimHandoff(invSlot)
            local norm
            if handed then
                norm = { id = handed.id, link = handed.link, name = handed.name }
            elseif handed == nil and curLink and not isTravelPiece(db, curLink) then
                norm = makeItemEntry(curLink)
            end
            -- What you wear now is your normal gear, also when an older piece is still
            -- remembered for this slot (banked or sold since).
            if norm then
                db.savedNormal[invSlot] = norm
                db.normalSlots[invSlot] = norm
            end
            if equipBagSlotToInv(bag, slot, invSlot, travelItem) then
                swapped = swapped + 1
            else
                failed[#failed + 1] = travelItem.name or (SLOT_NAME[invSlot] or "item")
            end
        else
            missing[#missing + 1] = travelItem.name or (SLOT_NAME[invSlot] or "item")
        end
    end

    if swapped > 0 then
        db.wearing = true
        if not quiet then
            local msg = string.format("|cff33f29eTravel Gear equipped|r (%d %s swapped).", swapped, swapped == 1 and "slot" or "slots")
            if #missing > 0 then msg = msg .. " |cffffd240Not in bags:|r " .. table.concat(missing, ", ") end
            FP:Print(msg)
        end
    elseif alreadyOn > 0 and #missing == 0 and #failed == 0 then
        local hasNormal = (next(db.savedNormal) ~= nil) or (next(db.normalSlots) ~= nil)
        db.wearing = hasNormal
        if not quiet then
            if hasNormal then
                FP:Print("|cff33f29eAlready wearing your Travel Gear.|r Click Restore Normal Gear (or dismount) to swap back.")
            else
                FP:Print("|cffffd240You're already wearing your Travel Gear!|r Equip your normal combat gear manually once so EZGG knows what to swap back to.")
            end
        end
    elseif #missing > 0 then
        if not quiet then
            FP:Print("|cffffd240Travel Gear not found in bags:|r " .. table.concat(missing, ", ") .. " (check your bank).")
        end
    elseif #failed > 0 then
        if not quiet then
            FP:Print("|cffff6060Couldn't equip Travel Gear:|r " .. table.concat(failed, ", ") .. " (item locked or unavailable).")
        end
    end

    if FP.Keep and FP.Keep.Changed then FP.Keep.Changed() end
    if Macros.Update then Macros.Update() end
    return swapped > 0
end

-- auto = automatic retry (combat ended): repeat "not found in bags" warnings are suppressed.
function Travel.RestoreNormal(quiet, auto)
    local db = travelDB()
    if InCombatLockdown and InCombatLockdown() then
        pendingRestore = true
        pendingEquip = false
        if not quiet then FP:Print("|cffffd240In combat|r — normal gear will auto-restore the moment combat ends!") end
        return false
    end
    if isDeadNow() then
        deadWait = true
        if not quiet and not auto then
            FP:Print("|cffffd240You can't change gear while dead.|r Your normal gear goes back on when you're alive.")
        end
        return false
    end
    -- Automatic swaps wait for a cast (Hearthstone off a mount) or a loading screen to finish.
    if auto and loading then return false end
    if auto and castingNow() then
        castWait = true
        return false
    end
    pendingRestore = false
    pendingEquip = false
    lastAutoMounted = isMountedNow()

    -- Restore explicitly saved combat gear first, falling back to remembered normalSlots for worn travel slots.
    local targets = {}
    for invSlot, normalItem in pairs(db.savedNormal) do
        targets[invSlot] = normalItem
    end
    for invSlot, travelItem in pairs(db.slots) do
        if not targets[invSlot] and db.normalSlots[invSlot] then
            local curLink = GetInventoryItemLink and GetInventoryItemLink("player", invSlot)
            if isSameEntry(curLink, travelItem) then
                targets[invSlot] = db.normalSlots[invSlot]
            end
        end
    end

    if next(targets) == nil then
        db.wearing = false
        if not quiet then
            FP:Print("|cffffd240No saved combat gear yet|r — equip your normal gear manually once, then EZGG will save & restore it automatically!")
        end
        if Macros.Update then Macros.Update() end
        return false
    end

    local restored, alreadyNormal, unconfirmed = 0, 0, 0
    local missing, failed = {}, {}
    for invSlot, normalItem in pairs(targets) do
        local curLink = GetInventoryItemLink and GetInventoryItemLink("player", invSlot)
        if isSameEntry(curLink, normalItem) then
            alreadyNormal = alreadyNormal + 1
            db.savedNormal[invSlot] = nil
        else
            local bag, slot = findInBags(normalItem)
            if bag and slot then
                if equipBagSlotToInv(bag, slot, invSlot, normalItem) then
                    restored = restored + 1
                    -- The game can quietly refuse a swap (loading screen, casting, item busy).
                    -- Keep remembering the normal item until it's really on.
                    local nowLink = GetInventoryItemLink and GetInventoryItemLink("player", invSlot)
                    if isSameEntry(nowLink, normalItem) then
                        db.savedNormal[invSlot] = nil
                    else
                        db.savedNormal[invSlot] = normalItem
                        unconfirmed = unconfirmed + 1
                    end
                else
                    failed[#failed + 1] = normalItem.name or (SLOT_NAME[invSlot] or "item")
                end
            elseif curLink and not isTravelPiece(db, curLink) then
                -- The old piece is gone (banked, sold) and you've put on something else: that
                -- slot is out of Travel Gear. Waiting for the old piece would stop every later swap.
                alreadyNormal = alreadyNormal + 1
                db.savedNormal[invSlot] = nil
            else
                missing[#missing + 1] = normalItem.name or (SLOT_NAME[invSlot] or "item")
            end
        end
    end

    -- Keep the remaining slots eligible for the next automatic retry.
    db.wearing = #missing > 0 or #failed > 0 or unconfirmed > 0
    if unconfirmed > 0 then
        FP:Schedule("travelconfirm", CONFIRM_DELAY, Travel.ConfirmRestore)
    elseif #missing == 0 and #failed == 0 then
        confirmTries = 0
    end
    local missingKey
    if #missing > 0 then
        local sorted = {}
        for i, n in ipairs(missing) do sorted[i] = tostring(n) end
        table.sort(sorted)
        missingKey = table.concat(sorted, "\031")
    end
    local repeatMissing = auto and restored == 0 and missingKey ~= nil and missingKey == lastMissingReport
    if #missing == 0 then lastMissingReport = nil end
    if FP.Keep and FP.Keep.Changed then FP.Keep.Changed() end
    if not quiet and not repeatMissing then
        if missingKey and restored == 0 then lastMissingReport = missingKey end
        if restored > 0 then
            local msg = string.format("|cff4de6c8Normal gear restored|r (%d %s swapped back).", restored, restored == 1 and "slot" or "slots")
            if #missing > 0 then msg = msg .. " |cffffd240Not in bags:|r " .. table.concat(missing, ", ") end
            if #failed > 0 then msg = msg .. " |cffff6060Failed:|r " .. table.concat(failed, ", ") end
            FP:Print(msg)
        elseif #missing > 0 then
            FP:Print("|cffffd240Normal gear not found in bags:|r " .. table.concat(missing, ", "))
        elseif #failed > 0 then
            FP:Print("|cffff6060Couldn't restore normal gear:|r " .. table.concat(failed, ", "))
        elseif alreadyNormal > 0 and not auto then
            -- Only when you clicked Restore yourself: the automatic checks (after a fight,
            -- after a loading screen) find this all the time and needn't say so.
            FP:Print("|cff4de6c8Already wearing your normal combat gear.|r")
        end
    end
    if Macros.Update then Macros.Update() end
    return restored > 0
end

-- A little after swapping back: is the normal gear really on? Slots that are get forgotten;
-- the rest are tried again (twice), then you're told which slots are still in Travel Gear.
function Travel.ConfirmRestore()
    local db = travelDB()
    if (InCombatLockdown and InCombatLockdown()) or isMountedNow() then return end -- after the fight / at dismount
    if loading then return end -- the zone-in check takes over
    if isDeadNow() then deadWait = true; return end -- tried again when you're alive
    if castingNow() then castWait = true; return end -- tried again when the cast ends
    local left = {}
    for invSlot, item in pairs(db.savedNormal) do
        local cur = GetInventoryItemLink and GetInventoryItemLink("player", invSlot)
        if isSameEntry(cur, item) then
            db.savedNormal[invSlot] = nil
        else
            left[#left + 1] = SLOT_NAME[invSlot] or "item"
        end
    end
    if #left == 0 then
        confirmTries = 0
        db.wearing = false
        if FP.Keep and FP.Keep.Changed then FP.Keep.Changed() end
        if Macros.Update then Macros.Update() end
        return
    end
    db.wearing = true
    confirmTries = confirmTries + 1
    if confirmTries <= CONFIRM_RETRIES then
        Travel.RestoreNormal(true, true)
    else
        confirmTries = 0
        table.sort(left)
        FP:Print("|cffffd240Still in Travel Gear:|r " .. table.concat(left, ", ")
            .. ". Type |cffffffff/ezgg travel|r to swap back.")
    end
end

function Travel.Toggle()
    local db = travelDB()
    if db.wearing then
        Travel.RestoreNormal(false)
    else
        Travel.EquipTravel(false)
    end
end

-- Auto-lock map consumed by Keep.lua so Travel Gear & swapped combat gear can NEVER be sold or deleted.
function Travel.LockedItems()
    local out = {}
    local db = FP.db and FP.db.travel
    if not db then return out end
    for invSlot, item in pairs(db.slots or {}) do
        if item and item.id then
            out[item.id] = "Travel Gear (" .. (SLOT_NAME[invSlot] or "Slot") .. ")"
        end
    end
    for invSlot, item in pairs(db.savedNormal or {}) do
        if item and item.id and not out[item.id] then
            out[item.id] = "Saved Combat Gear (" .. (SLOT_NAME[invSlot] or "Slot") .. ")"
        end
    end
    if FP.Fishing and FP.Fishing.LockedItems then
        for id, why in pairs(FP.Fishing.LockedItems()) do
            if not out[id] then out[id] = why end
        end
    end
    return out
end

function Travel.LockedReason(id)
    if not id then return nil end
    local db = FP.db and FP.db.travel
    if not db then return nil end
    for invSlot, item in pairs(db.slots or {}) do
        if item and item.id == id then
            return "Travel Gear (" .. (SLOT_NAME[invSlot] or "Slot") .. ")"
        end
    end
    for invSlot, item in pairs(db.savedNormal or {}) do
        if item and item.id == id then
            return "Saved Combat Gear (" .. (SLOT_NAME[invSlot] or "Slot") .. ")"
        end
    end
    if FP.Fishing and FP.Fishing.LockedItems then return FP.Fishing.LockedItems()[id] end
    return nil
end

-- Battlegrounds and arenas: no auto-swap onto Travel Gear unless asked for. You get
-- knocked off your mount straight into fights there (gear can't swap back until the
-- fight ends), and a trinket you equip starts a 30-second cooldown, which would keep
-- your PvP trinket unusable after every ride. Taking Travel Gear off still happens.
function Travel.BlockedHere()
    local db = travelDB()
    if db.pvpSwap == true then return false end
    return FP.UI and FP.UI.InPvPMatch and FP.UI.InPvPMatch() or false
end

-- A little after mounting (or zoning in mounted): is the Travel Gear really on? The game can
-- quietly refuse a swap, so pieces still in your bags are tried again, twice.
local equipTries = 0
function Travel.ConfirmEquip()
    local db = travelDB()
    if db.autoSwap == false or loading or not isMountedNow() or isDeadNow() or Travel.BlockedHere()
        or (InCombatLockdown and InCombatLockdown()) or not travelWaiting(db) then return end
    if equipTries >= CONFIRM_RETRIES then return end
    equipTries = equipTries + 1
    Travel.EquipTravel(true)
    FP:Schedule("travelequip", CONFIRM_DELAY, Travel.ConfirmEquip)
end

local fishMountSeen = false
function Travel.SyncMounted()
    local db = travelDB()
    local mounted = isMountedNow()
    -- Just mounted: pick up mount-speed gear you own that has no slot yet, so this works
    -- without setting anything up.
    if mounted and not lastAutoMounted and db.autoSwap ~= false and not db.wearing and not Travel.BlockedHere()
        and not (InCombatLockdown and InCombatLockdown()) then
        Travel.AutoDetect(false, true)
    end
    -- Mounting up in fishing gear takes it off. Slots Travel Gear is about to fill are handed
    -- to Travel (it puts your real gear back at dismount); the rest go straight back on.
    if mounted and not fishMountSeen and FP.Fishing and FP.Fishing.GearOn and FP.Fishing.GearOn()
        and not (InCombatLockdown and InCombatLockdown()) then
        local travelWill = db.autoSwap ~= false and Travel.HasSlots() and not db.wearing and not Travel.BlockedHere()
        FP.Fishing.TakeOffGear(true, travelWill and function(invSlot)
            local item = db.slots[invSlot]
            return item ~= nil and travelSlotState(invSlot, item) == "bag"
        end or nil)
    end
    fishMountSeen = mounted
    if db.autoSwap == false or not Travel.HasSlots() then lastAutoMounted = mounted; return end
    if mounted == lastAutoMounted and not pendingEquip and not pendingRestore then return end
    lastAutoMounted = mounted
    if mounted then
        if Travel.BlockedHere() then pendingEquip = false; return end
        -- "wearing" can still be set from an earlier ride whose normal gear went missing, so
        -- look at what's really on.
        if not db.wearing or travelWaiting(db) then Travel.EquipTravel(true) end
        equipTries = 0
        FP:Schedule("travelequip", CONFIRM_DELAY, Travel.ConfirmEquip)
    else
        if db.wearing then Travel.RestoreNormal(true, true) end
    end
end

-- The cast that dismounted you is over (or was cancelled): swap back now. A Hearthstone that
-- went through leaves the world first, and the zone-in check swaps back on arrival instead.
function Travel.CastEnded()
    if not castWait then return end
    FP:Schedule("travelcast", 0.5, function()
        if not castWait or castingNow() then return end
        castWait = false
        local db = travelDB()
        if db.wearing and db.autoSwap ~= false and not loading and not isMountedNow()
            and not (InCombatLockdown and InCombatLockdown()) then
            Travel.RestoreNormal(true, true)
        end
    end)
end

local function scheduleTravelSync()
    FP:Schedule("travelsync", 0.12, Travel.SyncMounted)
end
FP:On("PLAYER_LEAVING_WORLD", function() loading = true end)
local startupScanned = false
FP:On("PLAYER_ENTERING_WORLD", function()
    loading = false
    -- Once per login or reload, when the bags have loaded: find mount-speed gear without a
    -- slot, so it's set up (and can't be sold) before the first ride. In combat, the next
    -- mount does it instead.
    if not startupScanned then
        startupScanned = true
        FP:Schedule("traveldetect", 5, function()
            local db = travelDB()
            if db.autoSwap ~= false and not db.wearing and not (InCombatLockdown and InCombatLockdown()) then
                Travel.AutoDetect(false, true)
            end
        end)
    end
    castWait = false
    confirmTries = 0
    lastAutoMounted = isMountedNow()
    -- Through a loading screen in Travel Gear and on foot now (summoned, ported by a queue,
    -- zoned into a dungeon or battleground): the dismount happened during the load, so no
    -- dismount event swaps you back. Put your normal gear on before the first pull.
    FP:Schedule("travelpvp", 1, function()
        local db = travelDB()
        if db.wearing and db.autoSwap ~= false and not isMountedNow()
            and not (InCombatLockdown and InCombatLockdown()) then
            lastAutoMounted = false
            Travel.RestoreNormal(false, true)
        end
    end)
    -- Still mounted after the loading screen: no mount event comes, so check the gear here.
    equipTries = 0
    FP:Schedule("travelequip", CONFIRM_DELAY, Travel.ConfirmEquip)
end)
-- Alive again (resurrected, or back at your corpse): finish the swap back that waited.
-- PLAYER_ALIVE also fires on releasing your spirit, while still a ghost; that one is skipped.
local function backAlive()
    if not deadWait or isDeadNow() then return end
    deadWait = false
    FP:Schedule("travelalive", 1, function()
        local db = travelDB()
        if db.wearing and not isMountedNow() and not isDeadNow()
            and not (InCombatLockdown and InCombatLockdown()) then
            confirmTries = 0
            lastAutoMounted = false
            Travel.RestoreNormal(false, true)
        end
    end)
end
FP:On("PLAYER_ALIVE", backAlive)
FP:On("PLAYER_UNGHOST", backAlive)
for _, ev in ipairs({ "PLAYER_MOUNT_DISPLAY_CHANGED", "UPDATE_SHAPESHIFT_FORM" }) do
    FP:On(ev, scheduleTravelSync)
end
FP:On("UNIT_AURA", scheduleTravelSync, "player")
for _, ev in ipairs({ "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED" }) do
    FP:On(ev, Travel.CastEnded, "player")
end
FP:On("PLAYER_REGEN_ENABLED", function()
    local db = travelDB()
    if pendingRestore or (db.wearing and db.autoSwap ~= false and not isMountedNow()) then
        Travel.RestoreNormal(false, true)
    elseif pendingEquip and isMountedNow() and not Travel.BlockedHere() then
        Travel.EquipTravel(true)
    end
end)

---------------------------------------------------------------------------
-- Action Bar Spell Rank Checker & 1-Click Upgrader (FP.SpellRanks)
-- Scans your Spellbook (C_SpellBook on Forever 1.60.1 / Midnight 12.0 +
-- Classic fallback) against all 144 Action Bar slots & ranked macros,
-- alerts after training new ranks, and lets you upgrade in 1 click or ignore
-- intentional downranks (e.g. Frostbolt Rank 1, Flash Heal Rank 1).
---------------------------------------------------------------------------
local SpellRanks = {}
FP.SpellRanks = SpellRanks

local function rankDB()
    FP.db = FP.db or {}
    FP.db.spellRanks = FP.db.spellRanks or { autoNotify = true, ignored = {} }
    FP.db.spellRanks.ignored = FP.db.spellRanks.ignored or {}
    return FP.db.spellRanks
end

local function parseRankNum(subName)
    if type(subName) ~= "string" or subName == "" then return nil end
    local n = tonumber(subName:match("(%d+)"))
    return (n and n > 0) and n or nil
end

local function spellInfoByID(spellID)
    if not spellID then return nil, nil, nil end
    local name, icon, sub
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, spellID)
        if ok and type(info) == "table" then
            name, icon = info.name, info.iconID
        end
    end
    if not name and GetSpellInfo then
        local ok, n, _, ic = pcall(GetSpellInfo, spellID)
        if ok then name, icon = n, ic end
    end
    if C_Spell and C_Spell.GetSpellSubtext then
        local ok, s = pcall(C_Spell.GetSpellSubtext, spellID)
        if ok then sub = s end
    elseif GetSpellSubtext then
        local ok, s = pcall(GetSpellSubtext, spellID)
        if ok then sub = s end
    end
    return name, sub, icon
end

local function scanSpellbook()
    local bestByName, bySpellID = {}, {}
    local function record(name, subName, spellID, bookSlot, icon)
        if not (name and spellID) then return end
        local rank = parseRankNum(subName)
        if not rank then return end
        local entry = {
            name = name, rank = rank, subName = subName,
            spellID = spellID, bookSlot = bookSlot, icon = icon,
        }
        bySpellID[spellID] = entry
        local cur = bestByName[name]
        if not cur or rank > cur.rank then
            bestByName[name] = entry
        end
    end

    -- 1. Modern Forever 1.60.1 / Midnight 12.0 C_SpellBook API
    if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetSpellBookSkillLineInfo then
        local bank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0
        local spellType = (Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Spell) or 1
        local okLines, nLines = pcall(C_SpellBook.GetNumSpellBookSkillLines)
        for line = 1, (okLines and nLines or 0) do
            local okInfo, lineInfo = pcall(C_SpellBook.GetSpellBookSkillLineInfo, line)
            if okInfo and lineInfo and not lineInfo.isGuild and not lineInfo.offSpecID then
                local offset = lineInfo.itemIndexOffset or 0
                local num = lineInfo.numSpellBookItems or 0
                for idx = offset + 1, offset + num do
                    local okIt, itemInfo = pcall(C_SpellBook.GetSpellBookItemInfo, idx, bank)
                    if okIt and itemInfo and not itemInfo.isPassive then
                        local itType = itemInfo.itemType
                        if itType == spellType or itType == "SPELL" or itType == nil then
                            local sid = itemInfo.spellID or itemInfo.actionID
                            local okN, name, subName = pcall(C_SpellBook.GetSpellBookItemName, idx, bank)
                            if okN and name and sid then
                                local _, _, ic = spellInfoByID(sid)
                                record(name, subName, sid, idx, itemInfo.iconID or ic)
                            end
                        end
                    end
                end
            end
        end
    end

    -- 2. Classic GetNumSpellTabs fallback (if C_SpellBook returned nothing)
    if next(bestByName) == nil and GetNumSpellTabs and GetSpellTabInfo and GetSpellBookItemInfo and GetSpellBookItemName then
        local book = BOOKTYPE_SPELL or "spell"
        local okTabs, nTabs = pcall(GetNumSpellTabs)
        for tab = 1, (okTabs and nTabs or 0) do
            local _, _, offset, num, isGuild, offSpecID = GetSpellTabInfo(tab)
            if offset and num and not isGuild and (not offSpecID or offSpecID == 0) then
                for idx = offset + 1, offset + num do
                    local kind, sid = GetSpellBookItemInfo(idx, book)
                    if kind == "SPELL" and sid then
                        local name, subName = GetSpellBookItemName(idx, book)
                        local _, _, ic = spellInfoByID(sid)
                        record(name, subName, sid, idx, ic)
                    end
                end
            end
        end
    end

    return bestByName, bySpellID
end

local function ignoreKey(name, rank)
    return tostring(name or "") .. ":" .. tostring(rank or 0)
end

function SpellRanks.Scan(includeIgnored)
    local bestByName, bySpellID = scanSpellbook()
    local db = rankDB()
    local out = {}
    if not GetActionInfo then return out end

    local seenMacro = {}
    for slot = 1, 144 do
        local okA, kind, id = pcall(GetActionInfo, slot)
        if okA and kind == "spell" and id then
            local rec = bySpellID[id]
            local name, sub, icon
            if rec then
                name, sub, icon = rec.name, rec.subName, rec.icon
            else
                name, sub, icon = spellInfoByID(id)
            end
            local curRank = rec and rec.rank or parseRankNum(sub)
            local best = name and bestByName[name]
            if best and curRank and curRank < best.rank then
                local ik = ignoreKey(name, curRank)
                local ignored = db.ignored[ik] and true or false
                if includeIgnored or not ignored then
                    out[#out + 1] = {
                        kind = "spell",
                        slot = slot,
                        bar = math.floor((slot - 1) / 12) + 1,
                        pos = ((slot - 1) % 12) + 1,
                        name = name,
                        curRank = curRank,
                        curID = id,
                        maxRank = best.rank,
                        maxID = best.spellID,
                        bookSlot = best.bookSlot,
                        icon = best.icon or icon,
                        ignoreKey = ik,
                        ignored = ignored,
                    }
                end
            end
        elseif okA and kind == "macro" and id and GetMacroInfo and not seenMacro[id] then
            local okM, mName, mIcon, body = pcall(GetMacroInfo, id)
            if okM and type(body) == "string" and body:find("Rank", 1, true) then
                seenMacro[id] = true
                for line in body:gmatch("[^\r\n]+") do
                    if not line:match("^%s*#") then
                        local rest = line:gsub("^%s*/[%a]+%s*", "")
                        for clause in rest:gmatch("[^;,]+") do
                            local clean = clause:gsub("%b[]", ""):gsub("^%s*!?", "")
                            local rawSpell, rawRank = clean:match("^%s*([%a][^%(]-)%s*%(Rank%s*(%d+)%)")
                            if rawSpell and rawRank then
                                local sName = rawSpell:gsub("^%s+", ""):gsub("%s+$", "")
                                local curRank = tonumber(rawRank)
                                local best = sName ~= "" and bestByName[sName]
                                if best and curRank and curRank < best.rank then
                                    local ik = ignoreKey(sName, curRank)
                                    local ignored = db.ignored[ik] and true or false
                                    if includeIgnored or not ignored then
                                        out[#out + 1] = {
                                            kind = "macro",
                                            slot = slot,
                                            bar = math.floor((slot - 1) / 12) + 1,
                                            pos = ((slot - 1) % 12) + 1,
                                            macroID = id,
                                            macroName = mName or ("Macro " .. id),
                                            name = sName,
                                            curRank = curRank,
                                            maxRank = best.rank,
                                            maxID = best.spellID,
                                            icon = best.icon or mIcon,
                                            ignoreKey = ik,
                                            ignored = ignored,
                                        }
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.ignored ~= b.ignored then return not a.ignored end
        if a.slot ~= b.slot then return a.slot < b.slot end
        return (a.name or "") < (b.name or "")
    end)
    return out
end

function SpellRanks.Count()
    local list = SpellRanks.Scan(false)
    return #list
end

local function pickupMaxSpell(entry)
    if C_SpellBook and C_SpellBook.PickupSpellBookItem and entry.bookSlot then
        local bank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0
        if pcall(C_SpellBook.PickupSpellBookItem, entry.bookSlot, bank) then return true end
    end
    local pickupByID = (C_Spell and C_Spell.PickupSpell) or PickupSpell
    if pickupByID and entry.maxID then
        if pcall(pickupByID, entry.maxID) then return true end
    end
    if PickupSpellBookItem and entry.bookSlot then
        if pcall(PickupSpellBookItem, entry.bookSlot, BOOKTYPE_SPELL or "spell") then return true end
    end
    return false
end

-- True while UpgradeAll runs: each UpgradeOne skips its own Macros.Update() (a full spellbook +
-- 144-slot rescan); UpgradeAll refreshes once at the end.
local batchUpgrading = false

function SpellRanks.UpgradeOne(entry, quiet)
    if not entry then return false end
    if InCombatLockdown and InCombatLockdown() then
        if not quiet then FP:Print("Can't upgrade action bar spells in combat — try right after combat.") end
        return false
    end
    if entry.kind == "spell" then
        if not PlaceAction then return false end
        if CursorHasItem and CursorHasItem() and ClearCursor then pcall(ClearCursor) end
        if not pickupMaxSpell(entry) then return false end
        local ok = pcall(PlaceAction, entry.slot)
        if ClearCursor then pcall(ClearCursor) end
        if ok and not quiet then
            FP:Print(string.format("|cff33f29eUpgraded:|r %s (Rank %d -> Rank %d) on Bar %d, Slot %d.",
                entry.name, entry.curRank, entry.maxRank, entry.bar, entry.pos))
        end
        if Macros.Update and not batchUpgrading then Macros.Update() end
        return ok
    elseif entry.kind == "macro" and entry.macroID and GetMacroInfo and EditMacro then
        local okM, mName, mIcon, body = pcall(GetMacroInfo, entry.macroID)
        if not (okM and type(body) == "string") then return false end
        local esc = entry.name:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
        local newBody, nRep = body:gsub(esc .. "%s*%(Rank%s*" .. entry.curRank .. "%)", entry.name .. "(Rank " .. entry.maxRank .. ")")
        if nRep > 0 and #newBody <= MACRO_LIMIT then
            local okE = pcall(EditMacro, entry.macroID, mName, mIcon, newBody)
            if okE and not quiet then
                FP:Print(string.format("|cff33f29eUpgraded macro \"%s\":|r %s (Rank %d -> Rank %d).",
                    mName or "?", entry.name, entry.curRank, entry.maxRank))
            end
            if Macros.Update and not batchUpgrading then Macros.Update() end
            return okE
        end
    end
    return false
end

function SpellRanks.UpgradeAll()
    if InCombatLockdown and InCombatLockdown() then
        FP:Print("Can't upgrade action bar spells in combat — try right after combat.")
        return 0
    end
    local list = SpellRanks.Scan(false)
    local count = 0
    batchUpgrading = true
    local okLoop, err = pcall(function()
        for _, e in ipairs(list) do
            if SpellRanks.UpgradeOne(e, true) then
                count = count + 1
            end
        end
    end)
    batchUpgrading = false
    if not okLoop then error(err, 0) end
    if count > 0 then
        FP:Print(string.format("|cff33f29eUpgraded %d outdated spell %s|r to max rank!",
            count, count == 1 and "slot" or "slots"))
    else
        FP:Print("All action bar spells are already at max rank!")
    end
    if Macros.Update then Macros.Update() end
    return count
end

function SpellRanks.SetIgnored(ik, on)
    if not ik then return end
    rankDB().ignored[ik] = on and true or nil
    if Macros.Update then Macros.Update() end
end

function SpellRanks.ClearIgnored()
    rankDB().ignored = {}
    if Macros.Update then Macros.Update() end
end

local lastNotifiedSig = nil
local rankPrompt, pendingPromptList

local function buildRankPrompt()
    if rankPrompt then return rankPrompt end
    if not (CreateFrame and UIParent and FP.Theme) then return nil end
    local T = FP.Theme
    local p = CreateFrame("Frame", "EZGGSpellUpgradePrompt", UIParent)
    p:SetSize(380, 170)
    p:SetPoint("TOP", UIParent, "TOP", 0, -135)
    p:SetFrameStrata("DIALOG")
    p:SetClampedToScreen(true)
    p:SetMovable(true)
    p:EnableMouse(true)
    p:RegisterForDrag("LeftButton")
    p:SetScript("OnDragStart", function(self) self:StartMoving() end)
    p:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    T.Backdrop(p, T.C.BG, T.C.ACCENT_BORDER, T.C.ACCENT)

    p.title = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    p.title:SetPoint("TOPLEFT", 14, -12)
    p.title:SetPoint("RIGHT", -34, 0)
    p.title:SetJustifyH("LEFT")

    local close = CreateFrame("Button", nil, p)
    close:SetSize(20, 20)
    close:SetPoint("TOPRIGHT", -8, -8)
    close.fs = close:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    close.fs:SetPoint("CENTER", 0, 0)
    close.fs:SetText("|cff8a909ex|r")
    close:SetScript("OnClick", function() p:Hide() end)

    p.body = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.body:SetPoint("TOPLEFT", 14, -34)
    p.body:SetWidth(352)
    p.body:SetJustifyH("LEFT")
    p.body:SetSpacing(3)

    p.upBtn = T.Button(p, 134, 24, "Upgrade All", { small = true, primary = true })
    p.upBtn:SetPoint("BOTTOMLEFT", 14, 12)
    p.upBtn:SetScript("OnClick", function()
        SpellRanks.UpgradeAll()
        p:Hide()
    end)

    p.revBtn = T.Button(p, 96, 24, "Review", { small = true })
    p.revBtn:SetPoint("LEFT", p.upBtn, "RIGHT", 8, 0)
    p.revBtn:SetScript("OnClick", function()
        p:Hide()
        if Macros.Show then Macros.Show("ranks") end
    end)

    p.laterBtn = T.Button(p, 74, 24, "Later", { small = true })
    p.laterBtn:SetPoint("BOTTOMRIGHT", -14, 12)
    p.laterBtn:SetScript("OnClick", function() p:Hide() end)

    p:Hide()
    rankPrompt = p
    return p
end

function SpellRanks.ShowUpgradePrompt(list)
    list = list or SpellRanks.Scan(false)
    if not list or #list == 0 then
        if rankPrompt then rankPrompt:Hide() end
        return false
    end
    if InCombatLockdown and InCombatLockdown() then
        pendingPromptList = list
        return false
    end
    local p = buildRankPrompt()
    if not p then return false end
    p.title:SetText(string.format("|cff33f29eEZGG:|r %d New Spell %s to Upgrade!",
        #list, #list == 1 and "Rank" or "Ranks"))
    local lines = {}
    local limit = math.min(#list, 6)
    for i = 1, limit do
        local e = list[i]
        local ic = e.icon and ("|T" .. e.icon .. ":13:13:0:0:64:64:5:59:5:59|t ") or ""
        local loc = (e.kind == "macro")
            and string.format("|cff9aa4b4[%s]|r", e.macroName or "Macro")
            or  string.format("|cff8a909e(Bar %d #%d)|r", e.bar, e.pos)
        lines[#lines + 1] = string.format("%s|cffffffff%s|r  |cffff8040R%d|r -> |cff33f29eR%d|r  %s",
            ic, e.name, e.curRank, e.maxRank, loc)
    end
    if #list > limit then
        lines[#lines + 1] = string.format("|cff8a909e... and %d more (click Review to inspect all)|r", #list - limit)
    end
    p.body:SetText(table.concat(lines, "\n"))
    p.upBtn:SetText(string.format("Upgrade All (%d)", #list))
    local bodyH = math.max((p.body.GetStringHeight and p.body:GetStringHeight() or (#lines * 16)), #lines * 15)
    p:SetHeight(math.ceil(38 + bodyH + 48))
    p:Show()
    return true
end

local function checkRanksNotify()
    local db = rankDB()
    if db.autoNotify == false then return end
    local list = SpellRanks.Scan(false)
    if #list == 0 then
        lastNotifiedSig = nil
        if rankPrompt then rankPrompt:Hide() end
        return
    end
    local parts = {}
    for _, e in ipairs(list) do parts[#parts + 1] = e.slot .. ":" .. e.name .. e.curRank .. ">" .. e.maxRank end
    local sig = table.concat(parts, ",")
    if sig == lastNotifiedSig then return end
    lastNotifiedSig = sig
    FP:Print(string.format("|cffffd240%d outdated spell %s on your action bars!|r Open |cff33f29e/ezgg ranks|r to upgrade in 1 click.",
        #list, #list == 1 and "rank" or "ranks"))
    SpellRanks.ShowUpgradePrompt(list)
    if Macros.Update then Macros.Update() end
end

for _, ev in ipairs({ "LEARNED_SPELL_IN_TAB", "SPELLS_CHANGED", "TRAINER_CLOSED" }) do
    FP:On(ev, function() FP:Schedule("spellranks", 1.2, checkRanksNotify) end)
end
FP:On("PLAYER_ENTERING_WORLD", function() FP:Schedule("spellranks_login", 4.0, checkRanksNotify) end)
FP:On("PLAYER_REGEN_DISABLED", function()
    if rankPrompt and rankPrompt:IsShown() then rankPrompt:Hide() end
end)
FP:On("PLAYER_REGEN_ENABLED", function()
    if pendingPromptList then
        local list = pendingPromptList
        pendingPromptList = nil
        SpellRanks.ShowUpgradePrompt(list)
    end
end)

---------------------------------------------------------------------------
-- Window: Gear & Macros (3 tabs: Travel Gear & Locks | Class Macros & Swap | Spell Ranks)
---------------------------------------------------------------------------
local win, popup
local activeTab = "travel"
local tabTravelBtn, tabMacrosBtn, tabRanksBtn, tabButtonsBtn, buttonsPane
local travelPane, macrosPane, ranksPane
local pickers = {}
local libRows = {}
local travelSlotBtns = {}
local travelStatusText, autoSwapCB, pvpSwapCB, toggleTravelBtn
local lockRows = {}
local lockScroll, lockContent
local rankRows = {}
local rankScroll, rankContent, rankStatusText, rankUpgradeAllBtn, rankNotifyCB, rankResetIgnBtn

local function iconText(w)
    if not w then return "|cff808080(none)|r" end
    local icon = w.icon and ("|T" .. w.icon .. ":14:14:0:0:64:64:5:59:5:59|t ") or ""
    return icon .. (w.name or "")
end

local function hidePopup() if popup then popup:Hide() end end
FP:On("GLOBAL_MOUSE_DOWN", function()
    if not (popup and popup:IsShown()) then return end
    if popup.IsMouseOver and popup:IsMouseOver() then return end
    hidePopup()
end)
FP:On("PLAYER_REGEN_DISABLED", hidePopup)

local function showPopup(anchor, kind)
    if not popup then
        popup = CreateFrame("Frame", nil, win)
        popup:SetFrameStrata("FULLSCREEN_DIALOG")
        FP.Theme.Backdrop(popup, FP.Theme.C.POPUP_BG, FP.Theme.C.BORDER_MED, FP.Theme.C.ACCENT)
        popup.buttons = {}
    end
    if popup:IsShown() and popup.kind == kind then hidePopup(); return end
    popup.kind = kind
    local list = candidates(kind)
    for i = 1, math.max(#list, 1) do
        local b = popup.buttons[i]
        if not b then
            b = CreateFrame("Button", nil, popup)
            b:SetSize(300, 20)
            b:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 20)
            b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            b.text:SetPoint("LEFT", 4, 0)
            b.text:SetWidth(292)
            b.text:SetJustifyH("LEFT")
            local hl = b:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetColorTexture(0.2, 1, 0.6, 0.15)
            popup.buttons[i] = b
        end
        local w = list[i]
        if w then
            local where = w.equipped and " |cff9d9d9d(equipped)|r" or ""
            b.text:SetText(iconText(w) .. where)
            b:SetScript("OnClick", function()
                swapPicks()[kind] = { id = w.id, name = w.name, subType = w.subType, equipLoc = w.equipLoc, icon = w.icon }
                hidePopup()
                Macros.Update()
            end)
            b:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetHyperlink(w.link); GameTooltip:Show()
            end)
        else
            b.text:SetText("|cff808080Nothing in your bags fits this slot.|r")
            b:SetScript("OnClick", hidePopup)
            b:SetScript("OnEnter", nil)
        end
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:Show()
    end
    for i = math.max(#list, 1) + 1, #popup.buttons do popup.buttons[i]:Hide() end
    popup:SetSize(308, 8 + math.max(#list, 1) * 20)
    popup:ClearAllPoints()
    popup:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    popup:Show()
end

local function showTravelSlotPicker(anchor, invSlot)
    if not (FP.UI and FP.UI.PickList) then return end
    local cands = Travel.Candidates(invSlot)
    local entries = {}
    for _, c in ipairs(cands) do
        local bonus = c.mountBonus and " |cff33f29e[Mount speed]|r" or ""
        local eq = c.equipped and " |cff8a909e(worn)|r" or ""
        entries[#entries + 1] = {
            id = c.id,
            text = iconText(c) .. bonus .. eq,
            value = function()
                local db = travelDB()
                local entry = { id = c.id, link = c.link, name = c.name, icon = c.icon }
                db.slots[invSlot] = entry
                db.emptied[invSlot] = nil
                rememberNormalIfWorn(db, invSlot, entry)
                if FP.Keep and FP.Keep.Changed then FP.Keep.Changed() end
                Macros.Update()
            end,
        }
    end
    if #entries == 0 then
        entries[1] = { text = "|cff808080No items in bags or equipped fit this slot.|r", disabled = true }
    end
    FP.UI.PickList(anchor, entries, function(fn) if fn then fn() end end)
end

local function showLockBagPicker(anchor)
    if not (FP.UI and FP.UI.PickList) then return end
    local seen, items = {}, {}
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        local n = C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerNumSlots(bag) or 0
        for slot = 1, n do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local id = info and info.itemID
            if id and not seen[id] and not (FP.Keep and FP.Keep.IsLocked(id)) then
                seen[id] = true
                local name = itemNameFromLink(info.hyperlink) or (FP.Items and FP.Items.Name and FP.Items.Name(id)) or ("Item " .. id)
                local icon = GetInstant and select(5, GetInstant(id))
                items[#items + 1] = { id = id, name = name, icon = icon }
            end
        end
    end
    table.sort(items, function(a, b) return a.name < b.name end)
    local entries = {}
    for i = 1, #items do
        local it = items[i]
        entries[#entries + 1] = {
            id = it.id,
            text = iconText(it),
            value = function()
                if FP.Keep and FP.Keep.Lock then
                    FP.Keep.Lock(it.id, "Locked by you")
                    FP:Print("|cff33f29eLocked:|r " .. it.name .. " (protected from selling & deleting).")
                end
                Macros.Update()
            end,
        }
    end
    if #entries == 0 then
        entries[1] = { text = "|cff808080All bag items are already locked (or bags empty).|r", disabled = true }
    end
    FP.UI.PickList(anchor, entries, function(fn) if fn then fn() end end)
end

local function build()
    local T = FP.Theme
    win = T.Window("EZGGMacros", 680, 540, "Gear, Travel & Macros")
    if T.AttachHub then T.AttachHub(win, "macros") end
    win:SetScript("OnHide", function()
        hidePopup()
        if FP.UI and FP.UI.HidePickList then FP.UI.HidePickList() end
    end)

    -- Sub-tab bar: Travel Gear & Locks | Class Macros & Swap | Spell Ranks
    tabTravelBtn = T.Tab(win, 150, 24, "Travel Gear & Locks")
    tabTravelBtn:SetPoint("TOPLEFT", 14, -43)
    tabTravelBtn:SetScript("OnClick", function() activeTab = "travel"; Macros.Update() end)

    tabMacrosBtn = T.Tab(win, 150, 24, "Class Macros & Swap")
    tabMacrosBtn:SetPoint("LEFT", tabTravelBtn, "RIGHT", 4, 0)
    tabMacrosBtn:SetScript("OnClick", function() activeTab = "macros"; Macros.Update() end)

    tabRanksBtn = T.Tab(win, 140, 24, "Spell Ranks")
    tabRanksBtn:SetPoint("LEFT", tabMacrosBtn, "RIGHT", 4, 0)
    tabRanksBtn:SetScript("OnClick", function() activeTab = "ranks"; Macros.Update() end)
    tabRanksBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Action Bar Spell Rank Checker", 0.2, 0.95, 0.62)
        GameTooltip:AddLine("Finds spells and ranked macros on your action bars that aren't using your highest trained rank, and upgrades them in 1 click.", 0.85, 0.88, 0.94, true)
        GameTooltip:Show()
    end)
    tabRanksBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    tabButtonsBtn = T.Tab(win, 166, 24, "Floating Buttons")
    tabButtonsBtn:SetPoint("LEFT", tabRanksBtn, "RIGHT", 4, 0)
    tabButtonsBtn:SetScript("OnClick", function() activeTab="buttons"; Macros.Update() end)

    local tabDiv = T.Divider(win)
    tabDiv:SetPoint("TOPLEFT", 14, -69)
    tabDiv:SetPoint("TOPRIGHT", -14, -69)

    -----------------------------------------------------------------------
    -- Pane 1: Travel Mode Gear Swap + Item Lock Manager
    -----------------------------------------------------------------------
    travelPane = CreateFrame("Frame", nil, win)
    travelPane:SetPoint("TOPLEFT", 0, -72)
    travelPane:SetPoint("BOTTOMRIGHT", 0, 0)

    local tSub = travelPane:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    tSub:SetPoint("TOPLEFT", 16, -6)
    tSub:SetWidth(884)
    tSub:SetJustifyH("LEFT")
    tSub:SetText("Auto-equip mount-speed gear when you mount and swap your normal gear back when you dismount (or right after combat). Every Travel item is auto-locked against selling & deleting.")

    autoSwapCB = T.Checkbox(travelPane, "Auto-swap on mount / dismount",
        function() return travelDB().autoSwap ~= false end,
        function(v) travelDB().autoSwap = v end, { small = true })
    autoSwapCB:SetPoint("TOPLEFT", 16, -34)
    autoSwapCB:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Auto-swap on mount / dismount", 0.2, 0.95, 0.62)
        GameTooltip:AddLine("When you mount up, EZGG remembers what you were wearing in each configured slot and equips your Travel Gear from your bags.", 0.85, 0.88, 0.94, true)
        GameTooltip:AddLine("When you dismount (or right after combat ends if you dismount in combat), EZGG swaps your normal combat gear back on.", 0.82, 0.86, 0.92, true)
        GameTooltip:Show()
    end)
    autoSwapCB:SetScript("OnLeave", function() GameTooltip:Hide() end)

    pvpSwapCB = T.Checkbox(travelPane, "Also in battlegrounds & arenas",
        function() return travelDB().pvpSwap == true end,
        function(v) travelDB().pvpSwap = v end, { small = true })
    pvpSwapCB:SetPoint("TOPLEFT", 16, -54)
    pvpSwapCB:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Auto-swap in battlegrounds & arenas", 0.2, 0.95, 0.62)
        GameTooltip:AddLine("Off by default. In PvP you're often knocked off your mount into a fight, and gear can't swap back until it ends, so you'd fight in Travel Gear.", 0.85, 0.88, 0.94, true)
        GameTooltip:AddLine("A trinket you equip also starts a 30-second cooldown, so swapping trinkets on every ride keeps your PvP trinket unusable.", 0.85, 0.88, 0.94, true)
        GameTooltip:AddLine("Travel Gear still comes off when you dismount, and when you enter a battleground wearing it.", 0.82, 0.86, 0.92, true)
        GameTooltip:Show()
    end)
    pvpSwapCB:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local detectBtn = T.Button(travelPane, 152, 22, "Auto-detect mount gear", { small = true, primary = true })
    detectBtn:SetPoint("TOPLEFT", 248, -31)
    detectBtn:SetScript("OnClick", function() Travel.AutoDetect(true) end)
    detectBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Auto-detect mount gear", 0.2, 0.95, 0.62)
        GameTooltip:AddLine("Scans your bags & equipped slots for Carrot on a Stick, Mithril Spurs boots, Riding Skill gloves, and custom Forever +mount speed items.", 0.85, 0.88, 0.94, true)
        GameTooltip:AddLine("Bag trinkets default to Trinket 2 (Bottom) so your main Trinket 1 stays untouched.", 0.82, 0.86, 0.92, true)
        GameTooltip:Show()
    end)
    detectBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    toggleTravelBtn = T.Button(travelPane, 134, 22, "Equip Travel Gear", { small = true })
    toggleTravelBtn:SetPoint("LEFT", detectBtn, "RIGHT", 6, 0)
    toggleTravelBtn:SetScript("OnClick", function() Travel.Toggle() end)
    toggleTravelBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Manual Travel Gear Toggle (/ezgg travel)", 0.2, 0.95, 0.62)
        GameTooltip:AddLine("Manually swaps between your normal combat gear and your configured Travel Gear slots below (out of combat).", 0.85, 0.88, 0.94, true)
        GameTooltip:Show()
    end)
    toggleTravelBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    travelStatusText = travelPane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    travelStatusText:SetPoint("TOPLEFT", 240, -58)
    travelStatusText:SetWidth(364)
    travelStatusText:SetWordWrap(false)
    travelStatusText:SetJustifyH("LEFT")

    local th1 = travelPane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    th1:SetPoint("TOPLEFT", 16, -78)
    th1:SetText("|cff33f29eTRAVEL GEAR SLOTS|r  |cff8a909e(click any slot to pick from bags or equipped)|r")
    local td1 = T.Divider(travelPane, 884)
    td1:SetPoint("TOPLEFT", 16, -92)

    local ty = -98
    for idx, def in ipairs(TRAVEL_SLOTS) do
        local col = (idx <= 4) and 0 or 1
        local rowIdx = (idx <= 4) and (idx - 1) or (idx - 5)
        local x = 16 + col * 451
        local y = ty - rowIdx * 26
        local lbl = travelPane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        lbl:SetPoint("TOPLEFT", x, y - 5)
        lbl:SetWidth(64)
        lbl:SetJustifyH("LEFT")
        lbl:SetText(def.name)

        local b = T.Button(travelPane, 338, 21, "", { small = true, align = "LEFT" })
        b:SetPoint("TOPLEFT", x + 66, y)
        b.text = b:GetFontString()
        local sNum = def.slot
        b:SetScript("OnClick", function(self) showTravelSlotPicker(self, sNum) end)
        b:SetScript("OnEnter", function(self)
            local db = travelDB()
            local cur = db.slots[sNum]
            local wornLink = GetInventoryItemLink and GetInventoryItemLink("player", sNum)
            local wornName = wornLink and itemNameFromLink(wornLink)
            local norm = db.savedNormal[sNum] or db.normalSlots[sNum]
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if cur and cur.link then
                GameTooltip:SetHyperlink(cur.link)
                GameTooltip:AddLine(" ")
                local st = travelSlotState(sNum, cur)
                if st == "worn" then
                    GameTooltip:AddLine("Status: Currently equipped in " .. def.name, 0.2, 0.95, 0.62)
                elseif st == "worn_other" then
                    GameTooltip:AddLine("Status: Currently equipped in the other Trinket slot", 0.2, 0.95, 0.62)
                elseif st == "bag" then
                    GameTooltip:AddLine("Status: Ready in bags (will equip into " .. def.name .. ")", 0.2, 0.95, 0.62)
                else
                    GameTooltip:AddLine("Status: Not found in bags (check bank!)", 1, 0.38, 0.38)
                end
                if norm and norm.name then
                    GameTooltip:AddLine("Swaps back to: " .. norm.name, 0.65, 0.85, 1)
                elseif wornName and not isSameEntry(wornLink, cur) then
                    GameTooltip:AddLine("Will replace & remember: " .. wornName, 0.65, 0.85, 1)
                else
                    GameTooltip:AddLine("Combat item: Equip your normal gear once so EZGG remembers it.", 1, 0.82, 0.25, true)
                end
                GameTooltip:AddLine("Auto-locked against selling & deleting.", 0.82, 0.86, 0.92)
            else
                GameTooltip:AddLine(def.name .. " (Travel slot)", 1, 1, 1)
                GameTooltip:AddLine(def.hint or "", 0.80, 0.84, 0.90, true)
                if wornName then
                    GameTooltip:AddLine("Currently worn here: " .. wornName, 0.65, 0.85, 1)
                end
            end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)

        local clr = T.Button(travelPane, 22, 21, "x", { small = true })
        clr:SetPoint("LEFT", b, "RIGHT", 4, 0)
        clr:SetScript("OnClick", function()
            travelDB().slots[sNum] = nil
            travelDB().emptied[sNum] = true
            if FP.Keep and FP.Keep.Changed then FP.Keep.Changed() end
            Macros.Update()
        end)
        travelSlotBtns[sNum] = b
    end

    -- Locked Items section (blocks selling & deleting!)
    local ly = -212
    local th2 = travelPane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    th2:SetPoint("TOPLEFT", 16, ly)
    th2:SetText("|cff33f29eLOCKED ITEMS  (BLOCKED FROM SELLING & DELETING)|r")

    local lockAddBtn = T.Button(travelPane, 146, 20, "+ Lock item from bags", { small = true, primary = true })
    lockAddBtn:SetPoint("TOPRIGHT", -16, ly + 3)
    lockAddBtn:SetScript("OnClick", function(self) showLockBagPicker(self) end)

    local td2 = T.Divider(travelPane, 884)
    td2:SetPoint("TOPLEFT", 16, ly - 16)

    lockScroll = CreateFrame("ScrollFrame", "EZGGLocksScroll", travelPane, "UIPanelScrollFrameTemplate")
    lockScroll:SetPoint("TOPLEFT", 14, ly - 22)
    lockScroll:SetPoint("BOTTOMRIGHT", -30, 12)
    if T.StyleScrollBar then T.StyleScrollBar(lockScroll) end
    lockContent = CreateFrame("Frame", nil, lockScroll)
    lockContent:SetSize(872, 160)
    lockScroll:SetScrollChild(lockContent)

    -----------------------------------------------------------------------
    -- Pane 2: Class Macros & 2H/MH+OH Weapon Swap (original Macros UI)
    -----------------------------------------------------------------------
    macrosPane = CreateFrame("Frame", nil, win)
    macrosPane:SetPoint("TOPLEFT", 0, -72)
    macrosPane:SetPoint("BOTTOMRIGHT", 0, 0)

    local y = -8
    local h1 = macrosPane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    h1:SetPoint("TOPLEFT", 16, y)
    h1:SetText("|cff33f29eCLASS MACROS|r")
    local d1 = T.Divider(macrosPane, 884)
    d1:SetPoint("TOPLEFT", 16, y - 14)
    y = y - 22
    local _, class = UnitClass("player")
    local entries = LIBRARY[class] or {}
    if #entries == 0 then
        local none = macrosPane:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        none:SetPoint("TOPLEFT", 16, y)
        none:SetText("None for your class yet.")
        y = y - 20
    end
    for idx, e in ipairs(entries) do
        local row = CreateFrame("Frame", nil, macrosPane)
        row:SetSize(884, 36)
        row:SetPoint("TOPLEFT", 16, y)
        if idx % 2 == 0 then
            local rbg = row:CreateTexture(nil, "BACKGROUND")
            rbg:SetAllPoints()
            rbg:SetColorTexture(1, 1, 1, 0.025)
        end
        row.title = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.title:SetPoint("TOPLEFT", 4, -2)
        row.title:SetText(e.title)
        row.desc = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        row.desc:SetPoint("TOPLEFT", 4, -17)
        row.desc:SetWidth(772)
        row.desc:SetJustifyH("LEFT")
        local btn = T.Button(row, 78, 22, "Install", { small = true, primary = true })
        btn:SetPoint("RIGHT", -4, 0)
        btn:SetScript("OnClick", function() Macros.Install(e.name, e.body) end)
        btn:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(e.name)
            for line in e.body:gmatch("[^\n]+") do GameTooltip:AddLine(line, 1, 1, 1) end
            GameTooltip:Show()
        end)
        btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row.entry = e
        libRows[#libRows + 1] = row
        y = y - 40
    end

    -- Weapon swap
    y = y - 8
    local h2 = macrosPane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    h2:SetPoint("TOPLEFT", 16, y)
    h2:SetText("|cff33f29eWEAPON SWAP (2H <-> MH + OH)|r")
    local d2 = T.Divider(macrosPane, 884)
    d2:SetPoint("TOPLEFT", 16, y - 14)
    y = y - 24
    for _, def in ipairs({ { "twoH", "Two-hander" }, { "mh", "Main hand" }, { "oh", "Off hand" } }) do
        local kind, label = def[1], def[2]
        local l = macrosPane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        l:SetPoint("TOPLEFT", 16, y - 5)
        l:SetText(label)
        local b = T.Button(macrosPane, 446, 22, "", { small = true, align = "LEFT" })
        b:SetPoint("TOPLEFT", 112, y)
        b.text = b:GetFontString()
        b:SetScript("OnClick", function(self) showPopup(self, kind) end)
        local clear = T.Button(macrosPane, 24, 22, "x", { small = true })
        clear:SetPoint("LEFT", b, "RIGHT", 4, 0)
        clear:SetScript("OnClick", function() swapPicks()[kind] = nil; hidePopup(); Macros.Update() end)
        pickers[kind] = b
        y = y - 28
    end

    win.status = macrosPane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    win.status:SetPoint("TOPLEFT", 16, y - 4)
    win.status:SetWidth(884)
    win.status:SetJustifyH("LEFT")
    win.preview = macrosPane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    win.preview:SetWidth(884)
    win.preview:SetJustifyH("LEFT")
    win.create = T.Button(macrosPane, 174, 24, "Create swap macro", { primary = true })
    win.create:SetScript("OnClick", function()
        local body = Macros.SwapStatus()
        if body then Macros.Install(SWAP_NAME, body) end
    end)
    win.baseY = y

    -----------------------------------------------------------------------
    -- Pane 3: Action Bar Spell Rank Checker & 1-Click Upgrader
    -----------------------------------------------------------------------
    ranksPane = CreateFrame("Frame", nil, win)
    ranksPane:SetPoint("TOPLEFT", 0, -72)
    ranksPane:SetPoint("BOTTOMRIGHT", 0, 0)

    local rSub = ranksPane:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    rSub:SetPoint("TOPLEFT", 16, -6)
    rSub:SetWidth(884)
    rSub:SetJustifyH("LEFT")
    rSub:SetText("Scans your action bars & ranked macros for spells below your highest trained rank. Click Upgrade to swap in max rank out of combat, or Ignore for intentional downranks (e.g. Rank 1 Frostbolt / Flash Heal).")

    rankUpgradeAllBtn = T.Button(ranksPane, 150, 22, "Upgrade All", { small = true, primary = true })
    rankUpgradeAllBtn:SetPoint("TOPLEFT", 16, -34)
    rankUpgradeAllBtn:SetScript("OnClick", function() SpellRanks.UpgradeAll() end)

    local scanBtn = T.Button(ranksPane, 94, 22, "Scan Bars", { small = true })
    scanBtn:SetPoint("LEFT", rankUpgradeAllBtn, "RIGHT", 6, 0)
    scanBtn:SetScript("OnClick", function() Macros.Update() end)
    ranksPane.scanBtn = scanBtn

    rankResetIgnBtn = T.Button(ranksPane, 108, 22, "Reset Ignored", { small = true })
    rankResetIgnBtn:SetPoint("LEFT", scanBtn, "RIGHT", 6, 0)
    rankResetIgnBtn:SetScript("OnClick", function() SpellRanks.ClearIgnored() end)

    rankNotifyCB = T.Checkbox(ranksPane, "Auto-popup after training",
        function() return rankDB().autoNotify ~= false end,
        function(v) rankDB().autoNotify = v end, { small = true })
    rankNotifyCB:SetPoint("LEFT", scanBtn, "RIGHT", 12, 0)

    rankStatusText = ranksPane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    rankStatusText:SetPoint("TOPLEFT", 16, -62)
    rankStatusText:SetWidth(884)
    rankStatusText:SetJustifyH("LEFT")

    local rd1 = T.Divider(ranksPane, 884)
    rd1:SetPoint("TOPLEFT", 16, -78)

    rankScroll = CreateFrame("ScrollFrame", "EZGGRanksScroll", ranksPane, "UIPanelScrollFrameTemplate")
    rankScroll:SetPoint("TOPLEFT", 14, -84)
    rankScroll:SetPoint("BOTTOMRIGHT", -30, 12)
    if T.StyleScrollBar then T.StyleScrollBar(rankScroll) end
    rankContent = CreateFrame("Frame", nil, rankScroll)
    rankContent:SetSize(872, 340)
    rankScroll:SetScrollChild(rankContent)
end

local function updateRanksPane()
    if not rankContent then return end
    local T = FP.Theme
    local list = SpellRanks.Scan(true)
    local activeCount, ignoredCount = 0, 0
    for _, e in ipairs(list) do
        if e.ignored then ignoredCount = ignoredCount + 1 else activeCount = activeCount + 1 end
    end
    if rankNotifyCB then rankNotifyCB.refresh() end
    if rankUpgradeAllBtn then
        rankUpgradeAllBtn:SetText(activeCount > 0 and string.format("Upgrade All (%d)", activeCount) or "All Max Rank")
        rankUpgradeAllBtn:SetEnabled(activeCount > 0)
    end
    if rankResetIgnBtn then
        rankResetIgnBtn:SetShown(ignoredCount > 0)
    end
    if rankNotifyCB and ranksPane and ranksPane.scanBtn then
        rankNotifyCB:ClearAllPoints()
        local anchor = (ignoredCount > 0 and rankResetIgnBtn) or ranksPane.scanBtn
        rankNotifyCB:SetPoint("LEFT", anchor, "RIGHT", 12, 0)
    end
    if rankStatusText then
        if activeCount > 0 then
            rankStatusText:SetText(string.format("|cffffd240Found %d outdated spell %s on your action bars.|r  |cff8a909e(Click Upgrade to swap to max rank)|r",
                activeCount, activeCount == 1 and "rank" or "ranks"))
        elseif ignoredCount > 0 then
            rankStatusText:SetText(string.format("|cff33f29eAll active action bar spells are at max rank!|r  |cff8a909e(%d intentional downrank%s ignored below)|r",
                ignoredCount, ignoredCount == 1 and "" or "s"))
        else
            rankStatusText:SetText("|cff33f29eAll action bar spells & macros are at max rank!|r  |cff8a909e(Nice — nothing outdated found.)|r")
        end
    end

    if #list == 0 then
        local r = rankRows[1]
        if not r then
            r = CreateFrame("Frame", nil, rankContent)
            r:SetSize(866, 28)
            r.text = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            r.text:SetPoint("LEFT", 6, 0)
            r.text:SetWidth(840)
            r.text:SetJustifyH("LEFT")
            r.upBtn = T.Button(r, 74, 20, "Upgrade", { small = true, primary = true })
            r.upBtn:SetPoint("RIGHT", -76, 0)
            r.ignBtn = T.Button(r, 68, 20, "Ignore", { small = true })
            r.ignBtn:SetPoint("RIGHT", -4, 0)
            rankRows[1] = r
        end
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 0, -6)
        r.text:SetText("Every ranked spell on your action bars is already at the highest rank in your spellbook.")
        r.upBtn:Hide()
        r.ignBtn:Hide()
        r:Show()
        for i = 2, #rankRows do rankRows[i]:Hide() end
        rankContent:SetHeight(40)
        return
    end

    local y = 0
    for i, e in ipairs(list) do
        local r = rankRows[i]
        if not r then
            r = CreateFrame("Frame", nil, rankContent)
            r:SetSize(866, 28)
            if i % 2 == 0 then
                local bg = r:CreateTexture(nil, "BACKGROUND")
                bg:SetAllPoints()
                bg:SetColorTexture(1, 1, 1, 0.025)
            end
            r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            r.text:SetPoint("LEFT", 6, 0)
            r.text:SetWidth(692)
            r.text:SetJustifyH("LEFT")
            r.upBtn = T.Button(r, 74, 20, "Upgrade", { small = true, primary = true })
            r.upBtn:SetPoint("RIGHT", -76, 0)
            r.ignBtn = T.Button(r, 68, 20, "Ignore", { small = true })
            r.ignBtn:SetPoint("RIGHT", -4, 0)
            rankRows[i] = r
        end
        local ic = e.icon and ("|T" .. e.icon .. ":14:14:0:0:64:64:5:59:5:59|t ") or ""
        local where = (e.kind == "macro")
            and string.format("|cff9aa4b4[Macro: %s]|r", e.macroName or "?")
            or  string.format("|cff8a909e(Bar %d, Slot %d)|r", e.bar, e.pos)
        local rankTxt = e.ignored
            and string.format("|cff8a909eRank %d -> %d [ignored]|r", e.curRank, e.maxRank)
            or  string.format("|cffff8040Rank %d|r -> |cff33f29eRank %d|r", e.curRank, e.maxRank)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 0, y)
        r.text:SetText(string.format("%s|cffffffff%s|r  %s  %s", ic, e.name, rankTxt, where))
        local entryRef = e
        r.upBtn:SetScript("OnClick", function() SpellRanks.UpgradeOne(entryRef, false) end)
        r.upBtn:SetShown(not e.ignored)
        r.ignBtn:SetText(e.ignored and "Restore" or "Ignore")
        r.ignBtn:SetScript("OnClick", function() SpellRanks.SetIgnored(entryRef.ignoreKey, not entryRef.ignored) end)
        r.ignBtn:Show()
        r:Show()
        y = y - 29
    end
    for i = #list + 1, #rankRows do rankRows[i]:Hide() end
    rankContent:SetHeight(math.max(-y + 8, 40))
end

local function updateLocksList()
    if not lockContent then return end
    local T = FP.Theme
    local list = (FP.Keep and FP.Keep.LockedList and FP.Keep.LockedList()) or {}
    if #list == 0 then
        local r = lockRows[1]
        if not r then
            r = CreateFrame("Frame", nil, lockContent)
            r:SetSize(866, 24)
            r.text = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            r.text:SetPoint("LEFT", 4, 0)
            r.text:SetWidth(764)
            r.text:SetJustifyH("LEFT")
            r.btn = T.Button(r, 70, 19, "Unlock", { small = true })
            r.btn:SetPoint("RIGHT", -4, 0)
            lockRows[1] = r
        end
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 0, -4)
        r.text:SetText("No locked items yet. Click '+ Lock item from bags' or add Travel Gear above (or use /ezgg lock [item]).")
        r.btn:Hide()
        r:Show()
        for i = 2, #lockRows do lockRows[i]:Hide() end
        lockContent:SetHeight(32)
        return
    end
    local y = 0
    for i, it in ipairs(list) do
        local r = lockRows[i]
        if not r then
            r = CreateFrame("Frame", nil, lockContent)
            r:SetSize(866, 24)
            if i % 2 == 0 then
                local bg = r:CreateTexture(nil, "BACKGROUND")
                bg:SetAllPoints()
                bg:SetColorTexture(1, 1, 1, 0.025)
            end
            r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            r.text:SetPoint("LEFT", 6, 0)
            r.text:SetWidth(764)
            r.text:SetJustifyH("LEFT")
            r.btn = T.Button(r, 70, 19, "Unlock", { small = true })
            r.btn:SetPoint("RIGHT", -4, 0)
            lockRows[i] = r
        end
        local icon = GetInstant and select(5, GetInstant(it.id))
        local ic = icon and ("|T" .. icon .. ":14:14:0:0:64:64:5:59:5:59|t ") or ""
        local tag = it.auto and (" |cff33f29e[" .. it.reason .. "]|r") or (" |cff8a909e(" .. it.reason .. ")|r")
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 0, y)
        r.text:SetText(ic .. "|cffffffff" .. it.name .. "|r" .. tag)
        if it.manual or it.unlockable then
            local lockID = it.id
            r.btn:SetText("Unlock")
            r.btn:SetScript("OnClick", function()
                if FP.Keep and FP.Keep.Unlock then FP.Keep.Unlock(lockID) end
                Macros.Update()
            end)
            r.btn:Show()
        else
            r.btn:Hide()
        end
        r:Show()
        y = y - 25
    end
    for i = #list + 1, #lockRows do lockRows[i]:Hide() end
    lockContent:SetHeight(math.max(-y + 8, 40))
end

function Macros.Update()
    if not (win and win:IsShown()) then return end
    local outdatedN = SpellRanks.Count()
    if tabRanksBtn then
        tabRanksBtn:SetText(outdatedN > 0 and string.format("Spell Ranks |cffffd240(%d)|r", outdatedN) or "Spell Ranks")
    end
    tabTravelBtn:SetActive(activeTab == "travel")
    tabMacrosBtn:SetActive(activeTab == "macros")
    if tabRanksBtn then tabRanksBtn:SetActive(activeTab == "ranks") end
    tabButtonsBtn:SetActive(activeTab == "buttons")
    if activeTab == "buttons" and not buttonsPane then buttonsPane = FP.Buttons.Manager(win) end
    if buttonsPane then buttonsPane:SetShown(activeTab == "buttons") end
    travelPane:SetShown(activeTab == "travel")
    macrosPane:SetShown(activeTab == "macros")
    if ranksPane then ranksPane:SetShown(activeTab == "ranks") end

    if activeTab == "buttons" then return end
    if activeTab == "ranks" then
        updateRanksPane()
        return
    end

    if activeTab == "travel" then
        local db = travelDB()
        if autoSwapCB then autoSwapCB.refresh() end
        if pvpSwapCB then pvpSwapCB.refresh() end
        if toggleTravelBtn then
            toggleTravelBtn:SetText(db.wearing and "Restore Normal Gear" or "Equip Travel Gear")
            toggleTravelBtn:SetActive(db.wearing and true or false)
        end
        local count, wornCount, missingCount = 0, 0, 0
        for _, def in ipairs(TRAVEL_SLOTS) do
            local b = travelSlotBtns[def.slot]
            local item = db.slots[def.slot]
            local suffix = ""
            if item then
                count = count + 1
                local st = travelSlotState(def.slot, item)
                if st == "worn" or st == "worn_other" then
                    wornCount = wornCount + 1
                    suffix = " |cff33f29e[on]|r"
                elseif st == "missing" then
                    missingCount = missingCount + 1
                    suffix = " |cffff6060[!]|r"
                end
            end
            if b then b.text:SetText(iconText(item) .. suffix) end
        end
        if travelStatusText then
            if db.wearing then
                travelStatusText:SetText("|cff33f29eWearing Travel Gear|r  |cff8a909e(normal gear saved & locked)|r")
            elseif count > 0 and wornCount == count and next(db.savedNormal) == nil and next(db.normalSlots) == nil then
                travelStatusText:SetText("|cffffd240Equip your normal gear once so EZGG learns it.|r")
            elseif count > 0 and missingCount == count then
                travelStatusText:SetText("|cffff6060Travel Gear not in your bags (bank?)|r")
            elseif count > 0 then
                travelStatusText:SetText(string.format("|cffc8d0dcNormal gear|r  |cff8a909e(%d travel %s ready)|r",
                    count, count == 1 and "slot" or "slots"))
            else
                travelStatusText:SetText("|cffffd240Tip:|r click |cff33f29eAuto-detect mount gear|r")
            end
        end
        updateLocksList()
        return
    end

    local p = swapPicks()
    for kind, b in pairs(pickers) do b.text:SetText(iconText(p[kind])) end
    for _, row in ipairs(libRows) do
        local missing = {}
        for _, s in ipairs(row.entry.spells or {}) do
            if not knowsSpell(s) then missing[#missing + 1] = s end
        end
        row.desc:SetText(row.entry.desc .. (#missing > 0 and (" |cffffd200Needs: " .. table.concat(missing, ", ") .. "|r") or ""))
    end

    local body, warnings = Macros.SwapStatus()
    win.status:SetText(table.concat(warnings, "\n"))
    local y = win.baseY - 8 - win.status:GetStringHeight()
    win.preview:ClearAllPoints()
    win.preview:SetPoint("TOPLEFT", 16, y - 6)
    if body then
        win.preview:SetText("|cff9d9d9dMacro:|r\n" .. body)
        win.create:Enable()
    else
        win.preview:SetText("")
        win.create:Disable()
    end
    y = y - 10 - win.preview:GetStringHeight()
    win.create:ClearAllPoints()
    win.create:SetPoint("TOPLEFT", 16, y - 4)
end

function Macros.Show(tab)
    if tab then activeTab = tab end
    if not win then build() end
    win:Show()
    Macros.Update()
end

function Macros.Toggle(tab)
    if tab then activeTab = tab end
    if not win then build() end
    if win:IsShown() then win:Hide() else win:Show(); Macros.Update() end
end

FP:On("BAG_UPDATE_DELAYED", function() FP:Schedule("macros", 0.5, Macros.Update) end)
FP:On("PLAYER_EQUIPMENT_CHANGED", function() FP:Schedule("macros", 0.5, Macros.Update) end)
FP:On("ACTIONBAR_SLOT_CHANGED", function()
    if win and win:IsShown() and activeTab == "ranks" then
        FP:Schedule("macros", 0.3, Macros.Update)
    end
end)
