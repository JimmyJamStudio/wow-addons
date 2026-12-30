-- Average disenchant proceeds for one piece of gear, using EZGG's own AH history.
local _, FP = ...
local M = FP.Market

-- Only flag exact IDs marked "Cannot be disenchanted" in the Forever item
-- database (https://www.wowhead.com/forever/item=ID). Neither BoP nor a
-- profession requirement is sufficient evidence for the rest of a category.
local blocked = {}
for _, id in ipairs({
    4396, 4397, 7148, 10576, 10587, 10645, 10716, 10720, 10725, 10727, 18587,
}) do blocked[id] = "Engineering item" end
for _, id in ipairs({
    18834, 18845, 18849, 18851, 18853, 18854, 18856, 18857, 18858, 18862, 18863, 18864,
    209611, 209612, 209614, 209616, 209617, 209619, 209620, 209621, 209625, 274444, 274445,
}) do blocked[id] = "PvP insignia" end
blocked[260806] = "Emergency Field Cloak"

-- Personal rules live outside the collector so an override never becomes a
-- recorded drop. Resetting one also restores any built-in exclusion.
local function itemRule(id)
    local rules = EZGGMarketDB and EZGGMarketDB.disenchantRules
    local rule = rules and rules[id]
    if rule then return rule, rule.block and "Your rule" or nil end
    return nil, blocked[id]
end

local function itemLabel(id)
    local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
    return name and (name .. " (" .. id .. ")") or ("Item " .. id)
end

local function ruleText(id)
    local rule, reason = itemRule(id)
    if reason then return "Cannot disenchant (" .. reason .. ")" end
    if rule and rule.mat then return string.format("Always gives %d x %s (your rule)", rule.qty, itemLabel(rule.mat)) end
    return rule and "Standard estimate (your rule)" or "No special rule"
end

local function ruleHelp()
    FP:Print("Use /ezgg de <item> to check a rule. Shift-click an item link or type its ID.")
    FP:Print("/ezgg de block <item> marks it as unable to disenchant. Use normal to try the standard estimate.")
    FP:Print("/ezgg de gives <item> <material> <count> sets a guaranteed result.")
    FP:Print("/ezgg de list shows your rules. /ezgg de reset <item> restores the default.")
end

function M.DisenchantCommand(text)
    -- Collapse chat links (including localized names with spaces) before parsing.
    text = (text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[%w_]+:", "")
        :gsub("|Hitem:(%d+)[^|]*|h.-|h", "%1"):gsub("|r", ""):lower()
    local _, root = M.DB()
    local rules = root.disenchantRules or {}
    if text == "list" then
        local ids = {}
        for id in pairs(rules) do ids[#ids+1] = id end
        table.sort(ids)
        if #ids == 0 then FP:Print("No personal disenchant rules yet. Type /ezgg de for help.") end
        for _, id in ipairs(ids) do FP:Print(itemLabel(id) .. " - " .. ruleText(id)) end
        return
    end
    local action, rest = text:match("^(%a+)%s+(.+)$")
    local id, mat, qty
    if action == "gives" then
        id, mat, qty = rest:match("^(%d+)%s+(%d+)%s+(%d+)$")
        mat, qty = tonumber(mat), tonumber(qty)
        if not mat or mat <= 0 or mat > 2147483647 or qty <= 0 or qty > 2147483647 or mat == tonumber(id) then
            return ruleHelp()
        end
    else
        id = (rest or text):match("^(%d+)$")
    end
    id = tonumber(id)
    if not id or id <= 0 or id > 2147483647 then return ruleHelp() end
    if action then
        if action == "block" then rules[id] = { block = true }
        elseif action == "normal" then rules[id] = { normal = true }
        elseif action == "gives" then rules[id] = { mat = mat, qty = qty }
        elseif action == "reset" then rules[id] = nil
        else return ruleHelp() end
        root.disenchantRules = next(rules) and rules or nil
    end
    FP:Print(itemLabel(id) .. " - " .. ruleText(id))
end

-- Type-based estimates cannot detect every item-specific restriction.
-- Forever uses item level and the weapon/armor class. The initial chances and
-- stack ranges are Classic estimates, refined below by actual Forever results.
-- https://legacyofwarcraft.com/db/forever/professions/disenchanting.html
-- https://www.wow-professions.com/forever/disenchanting-guide
-- Upper item level, dust, mean dust quantity, essence, shard.
local bands = {
    {15, 10940, 1.5, 10938},
    {20, 10940, 2.5, 10939, 10978},
    {25, 10940, 5,   10998, 10978},
    {30, 11083, 1.5, 11082, 11084},
    {35, 11083, 3.5, 11134, 11138},
    {40, 11137, 1.5, 11135, 11139},
    {45, 11137, 3.5, 11174, 11177},
    {50, 11176, 1.5, 11175, 11178},
    {55, 11176, 3.5, 16202, 14343},
    {60, 16204, 1.5, 16203, 14344},
    {math.huge, 16204, 3.5, 16203, 14344},
}

local excludedSlots = {
    [""] = true, INVTYPE_BODY = true, INVTYPE_TABARD = true, INVTYPE_BAG = true,
    INVTYPE_QUIVER = true, INVTYPE_AMMO = true, INVTYPE_NON_EQUIP = true,
    INVTYPE_NON_EQUIP_IGNORE = true, INVTYPE_PROFESSION_TOOL = true,
    INVTYPE_PROFESSION_GEAR = true,
}

-- chance = probability of this material, qty = average units per cast (including misses).
local function drop(chance, amount)
    return { chance = chance, qty = chance * amount }
end

local function estimate(quality, level, weapon)
    if not level or level < 5 then return end
    if quality == 4 then
        if level < 40 then return end
        if level >= 56 then return { [20725] = drop(1, level > 60 and 1.5 or 1) } end
        local shard = level <= 45 and 11177 or level <= 50 and 11178 or 14343
        return { [shard] = drop(1, 3) }
    end
    for _, band in ipairs(bands) do
        if level <= band[1] then
            local shard = band[5]
            if quality == 3 then
                if shard then return { [shard] = drop(1, 1) } end
                return
            end
            local main = shard and 0.75 or 0.80
            local shardChance = level >= 21 and level <= 25 and 0.10
                or weapon and level >= 51 and 0.03 or shard and 0.05 or 0
            local secondary = 1 - main - shardChance
            local mats = {
                [band[2]] = drop(weapon and secondary or main, band[3]),
                [band[4]] = drop(weapon and main or secondary, level > 60 and 2 or 1.5),
            }
            if shard then mats[shard] = drop(shardChance, 1) end
            return mats
        end
    end
end

-- Give the starting rates the weight of 12 casts. The first roll helps without
-- erasing rare outcomes, and 12 real casts put the two sources on equal footing.
local PRIOR = 12
local function withHistory(mats, rec)
    if not rec or (rec.n or 0) <= 0 then return mats end
    local rolls = 0
    for _, counts in pairs(rec.m or {}) do
        local hits, total = counts[1], counts[2]
        if not hits or not total or hits <= 0 or hits > rec.n or total < hits then return mats end
        rolls = rolls + hits
    end
    if rolls < rec.n then return mats end -- incomplete loot records
    local weight = mats and PRIOR or 0
    local n = weight + rec.n
    mats = mats or {}
    for _, m in pairs(mats) do
        m.chance, m.qty = m.chance * weight / n, m.qty * weight / n
    end
    for mat, counts in pairs(rec.m) do
        local m = mats[mat] or drop(0, 0)
        m.chance = m.chance + counts[1] / n
        m.qty = m.qty + counts[2] / n
        mats[mat] = m
    end
    return mats, rec.n
end

function M.DisenchantValue(id, link)
    local rule, reason = itemRule(id)
    if reason then return nil, reason, rule ~= nil end
    local db = _G.EZGGCollectedDB
    local rec = db and db.disenchants and db.disenchants[id]
    -- Skip non-gear without requesting an item load when hovering over materials.
    local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local quality, level, slot, vendor, class, sub, bind
    if instant then
        local _, _, _, equip, _, c, s = instant(id)
        if c and c ~= 2 and c ~= 4 then return end
        slot, class, sub = equip, c, s
    end
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if getInfo then
        local _, _, q, l, _, _, _, _, equip, _, sell, c, s, binding = getInfo(link or id)
        quality, level, vendor, bind = q, l, sell, binding
        slot, class, sub = equip or slot, c or class, s or sub
    end
    if rec then
        quality, level, class = quality or rec.q, level or rec.l, class or rec.c
    end
    if class ~= 2 and class ~= 4 then return end
    local mats, samples, modeled
    if rule and rule.mat then
        mats = { [rule.mat] = drop(1, rule.qty) }
    else
        if not quality or quality < 2 or quality > 4 then return end
        -- Fishing poles are weapons in the item API. Quest items can occupy gear slots.
        if excludedSlots[slot] or (class == 2 and sub == 20) or bind == 4 then return end
        if link and C_Item and C_Item.GetDetailedItemLevelInfo then
            level = C_Item.GetDetailedItemLevelInfo(link) or level
        end
        if rec and (rec.q ~= quality or rec.c ~= class or (rec.l and rec.l ~= level)) then rec = nil end
        if not slot and not rec then return end -- wait for the client to cache the gear
        local base = estimate(quality, level, class == 2)
        modeled = base ~= nil
        mats, samples = withHistory(base, rec)
    end
    if not mats then return end

    local result = { mats = {}, samples = samples, vendor = vendor, custom = rule ~= nil,
        modeled = modeled, fixed = rule and rule.mat ~= nil }
    local gross, keep = 0, 1 - M.AHCut()
    for mat, m in pairs(mats) do
        local a = M.Summary(mat)
        m.id, m.name = mat, a and a.name
        m.price = a and not a.stale and a.med7 or nil
        if not m.price then result.missing = true end
        result.mats[#result.mats+1] = m
        gross = gross + m.qty * (m.price or 0)
    end
    table.sort(result.mats, function(a, b)
        if a.qty == b.qty then return a.id < b.id end
        return a.qty > b.qty
    end)
    -- Never label an incomplete set of material quotes as the total.
    if not result.missing then result.net = math.floor(gross * keep + 0.5) end
    if bind ~= 1 then
        local price, _, stale = M.Price(id)
        if price and not stale then result.ah = math.floor(price * keep + 0.5) end
    end
    return result
end

local function bound(data)
    if not data then return false end
    if data.isBound then return true end
    if _G.ITEM_SOULBOUND then
        for _, line in ipairs(data.lines or {}) do
            if line.leftText == _G.ITEM_SOULBOUND then return true end
        end
    end
    return false
end

function M.AddDisenchantTooltip(tt, id, data, v, reason, personal, expanded)
    if reason then
        tt:AddDoubleLine("|cffffb84dCannot disenchant|r", "|cffd0d9e8" .. reason .. "|r")
        if expanded then
            local action = personal and "reset " or "normal "
            tt:AddDoubleLine("|cff9aa4b4Item " .. id .. "|r", "|cff9aa4b4/ezgg de " .. action .. id .. "|r")
        end
        return
    end
    if not v then return end
    local label = "|TInterface\\Icons\\INV_Enchant_Disenchant:14:14|t |cffe0baffDisenchant|r |cffadb8c8(net)|r"
    local value = v.net and ("|cffc4cede~ |r" .. M.FormatGold(v.net)) or "|cffffb84dScan AH|r"
    tt:AddDoubleLine(label, value)
    if not expanded then return end

    local source = v.fixed and "|cffffdd70Your rule|r" or "|cffdec3ffItem quality and level|r"
    if v.samples then
        local rolls = v.samples .. (v.samples == 1 and " roll" or " rolls")
        source = (v.modeled and "|cffdec3ffBase + |r|cff63ffbayour " or "|cff63ffbaYour ") .. rolls .. "|r"
    end
    tt:AddDoubleLine("|cffc4cedeEstimate source|r", source)
    if v.custom then
        tt:AddDoubleLine("|cff9aa4b4" .. (v.fixed and "Fixed materials" or "Standard estimate") .. "|r",
            "|cff9aa4b4/ezgg de reset " .. id .. "|r")
    end
    if v.vendor and v.vendor > 0 then tt:AddDoubleLine("|cffc4cedeVendor|r", M.ExactGold(v.vendor)) end
    if v.ah and not bound(data) then tt:AddDoubleLine("|cffc4cedeAH if tradable (net)|r", M.ExactGold(v.ah)) end
    tt:AddDoubleLine("|cffe0baffChance and avg. drop|r", "|cff55daff7-day median|r")
    for _, m in ipairs(v.mats) do
        local name = m.name or (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(m.id))
        local pct = m.chance < 0.001 and "<0.1" or string.format("%.1f", m.chance * 100):gsub("%.0$", "")
        local stack = string.format("%.2f", m.qty / m.chance):gsub("0+$", ""):gsub("%.$", "")
        tt:AddDoubleLine(string.format("|cffffdd70%s%%|r  |cffffffff%s x %s|r", pct, stack, name or ("Item " .. m.id)),
            m.price and M.FormatGold(m.price) or "|cffffb84dNo recent price|r")
    end
    tt:AddDoubleLine("|cff55daff" .. M.HouseName() .. "|r  |cffd0d9e8per unit|r",
        string.format("|cffd0d9e8Net after %d%% cut|r", M.AHCut()*100))
end
