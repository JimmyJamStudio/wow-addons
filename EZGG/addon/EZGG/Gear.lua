-- EZGG: your equipped gear, recorded. Each item's name, item level and tooltip text, plus your
-- hit, crit and attack power as the game reports them, so a gear plan (hit cap, upgrades) and
-- the local raid log analyzer work from real numbers. Raid logs list gear only as item IDs.
--   * EZGGCharDB.gear: what this character wears, and its stats.
--   * EZGGAccountDB.items[itemID]: name and tooltip lines of items you've worn (no names of
--     people), so the analyzer can name the item IDs it sees in a log.
--   * EZGGCharDB.ownedGear: gear in your bags and (when last opened) bank, with enchants, your
--     worn item links and your talents. Saved at logout and /reload; never uploaded.
-- Read at login and after you change gear, out of combat. /ezgg gear shows the hit summary.
local _, FP = ...
local G = {}
FP.Gear = G

local SLOTS = {
    { 1, "Head" }, { 2, "Neck" }, { 3, "Shoulder" }, { 15, "Back" }, { 5, "Chest" }, { 9, "Wrist" },
    { 10, "Hands" }, { 6, "Waist" }, { 7, "Legs" }, { 8, "Feet" }, { 11, "Ring" }, { 12, "Ring" },
    { 13, "Trinket" }, { 14, "Trinket" }, { 16, "Main hand" }, { 17, "Off hand" }, { 18, "Ranged" },
}
G.SLOTS = SLOTS

local function plain(v) if issecretvalue and issecretvalue(v) then return nil end return v end
local function num(v) v = plain(v); return type(v) == "number" and v or nil end
local function str(v) v = plain(v); return (type(v) == "string" and v ~= "") and v or nil end
local function pass(ok, ...) if ok then return ... end return nil end
local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    return pass(pcall(fn, ...))
end

---------------------------------------------------------------------------
-- Reading an item
---------------------------------------------------------------------------
local function isGray(c)
    return type(c) == "table" and c.r and math.abs(c.r - c.g) < 0.05 and math.abs(c.g - c.b) < 0.05 and c.r < 0.6
end

-- "<Made by Someone>" and the like: player names, which are never saved.
local function hasPlayerName(text)
    return text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]*:", ""):gsub("|r", ""):find("^%s*<.*>%s*$") ~= nil
end

-- Tooltip lines of the item in an equipment slot: { "text", ... } and, per line, whether it's
-- an inactive set bonus (shown gray). nil when the tooltip isn't ready yet.
local function slotLines(slot)
    if not (C_TooltipInfo and C_TooltipInfo.GetInventoryItem) then return nil end
    local ok, info = pcall(C_TooltipInfo.GetInventoryItem, "player", slot)
    if not (ok and type(info) == "table" and type(info.lines) == "table") then return nil end
    local lines, inactive = {}, {}
    for _, l in ipairs(info.lines) do
        local left, right = str(l.leftText), str(l.rightText)
        local text = left and right and (left .. "  " .. right) or left or right
        if text and not hasPlayerName(text) then
            lines[#lines + 1] = text
            if text:find("Set%s*:") and isGray(l.leftColor) then inactive[#lines] = true end
        end
    end
    if #lines == 0 then return nil end
    return lines, inactive
end

-- Hit from one item's tooltip: percent ("Improves your chance to hit by 1%") and rating
-- ("+10 Hit Rating"). Inactive set bonuses don't count. Set bonuses are returned apart, because
-- every piece of a set shows the same bonus.
function G.HitFromLines(lines, inactive)
    local pct, rating, set = 0, 0, {}
    for i, t in ipairs(lines or {}) do
        local low = t:lower()
        local p = not low:find("spell") and not low:find("melee attacks") and
            tonumber(low:match("chance to hit[^%d]*(%d+%.?%d*)%%"))
        local r = tonumber(low:match("%+(%d+) hit rating") or low:match("hit rating by (%d+)"))
        if low:find("set%s*:") then
            if not (inactive and inactive[i]) and (p or r) then set[t] = { pct = p or 0, rating = r or 0 } end
        else
            pct = pct + (p or 0)
            rating = rating + (r or 0)
        end
    end
    return pct, rating, set
end

---------------------------------------------------------------------------
-- Recording
---------------------------------------------------------------------------
local function stats()
    local s = {}
    s.hit = num(call(GetHitModifier))
    if GetCombatRatingBonus and CR_HIT_RANGED then s.hitRating = num(call(GetCombatRatingBonus, CR_HIT_RANGED)) end
    s.crit = num(call(GetCritChance))
    s.rangedCrit = num(call(GetRangedCritChance))
    if UnitRangedAttackPower then
        local base, pos, neg = call(UnitRangedAttackPower, "player")
        base, pos, neg = num(base), num(pos), num(neg)
        if base then s.rap = base + (pos or 0) + (neg or 0) end
    end
    if UnitStat then
        local _, agi = call(UnitStat, "player", 2)
        s.agi = num(agi)
    end
    return s
end

local function itemStore()
    EZGGAccountDB = EZGGAccountDB or {}
    EZGGAccountDB.items = EZGGAccountDB.items or {}
    return EZGGAccountDB.items
end

-- Reads every slot. Returns the record and whether every tooltip was ready.
function G.Record()
    if not FP.db then return nil, false end
    local rec = { at = (time and time()) or 0, slots = {}, stats = stats() }
    local complete = true
    local items = itemStore()
    for _, s in ipairs(SLOTS) do
        local slot = s[1]
        local id = num(call(GetInventoryItemID, "player", slot))
        if id then
            local name, _, quality, ilvl = call((C_Item and C_Item.GetItemInfo) or GetItemInfo, id)
            local lines, inactive = slotLines(slot)
            if not lines then complete = false end
            local pct, rating, set = G.HitFromLines(lines, inactive)
            rec.slots[slot] = { id = id, name = str(name), q = num(quality), ilvl = num(ilvl),
                                hit = pct, hitRating = rating, set = set }
            if lines then items[id] = { n = str(name), l = lines } end
        end
    end
    FP.db.gear = rec
    return rec, complete
end

-- Hit from gear: { total, items = { {slot, name, pct} }, sets = { {text, pct} } }.
function G.HitSummary(rec)
    rec = rec or (FP.db and FP.db.gear)
    if not rec then return nil end
    local out = { total = 0, rating = 0, items = {}, sets = {} }
    local seenSet = {}
    local names = {}
    for _, s in ipairs(SLOTS) do names[s[1]] = s[2] end
    for _, s in ipairs(SLOTS) do
        local it = rec.slots[s[1]]
        if it then
            if (it.hit or 0) > 0 or (it.hitRating or 0) > 0 then
                out.items[#out.items + 1] = { slot = names[s[1]], name = it.name or ("item " .. it.id), pct = it.hit or 0, rating = it.hitRating or 0 }
                out.total = out.total + (it.hit or 0)
                out.rating = out.rating + (it.hitRating or 0)
            end
            for text, b in pairs(it.set or {}) do
                if not seenSet[text] then
                    seenSet[text] = true
                    out.sets[#out.sets + 1] = { text = text, pct = b.pct }
                    out.total = out.total + b.pct
                    out.rating = out.rating + b.rating
                end
            end
        end
    end
    return out
end

local tries = 0
local function attempt()
    if InCombatLockdown and InCombatLockdown() then G.pending = true; return end
    local _, complete = G.Record()
    if not complete and tries < 3 then
        tries = tries + 1
        FP:Schedule("gear-retry", 5, attempt)
    end
end

-- An item by link ("|Hitem:252483:...|h"), ID, or name from your AH scans.
local function findItem(arg)
    local id = tonumber(arg:match("item:(%d+)") or arg:match("^%s*(%d+)%s*$"))
    if id then return id end
    local want = arg:lower():gsub("^%s+", ""):gsub("%s+$", "")
    local M = FP.Market
    local db = M and M.DB and M.DB()
    for itemID, rec in pairs(db and db.items or {}) do
        if type(rec) == "table" and rec.name and rec.name:lower() == want then return itemID end
    end
    return nil
end

local STAT_WORDS = { "hit", "critical", "attack power", "agility", "set:" }

-- What an item gives that matters for a hunter's damage, from its tooltip.
function G.Check(arg)
    local id = findItem(arg or "")
    if not id then
        FP:Print("Shift-click an item into |cffffffff/ezgg gear|r, or give its item ID or exact name.")
        return
    end
    local lines
    if C_TooltipInfo and C_TooltipInfo.GetItemByID then
        local ok, info = pcall(C_TooltipInfo.GetItemByID, id)
        if ok and type(info) == "table" and type(info.lines) == "table" then
            lines = {}
            for _, l in ipairs(info.lines) do
                local t = str(l.leftText)
                if t then lines[#lines + 1] = t end
            end
        end
    end
    if not lines or #lines == 0 then
        FP:Print("That item isn't loaded yet. Try again in a moment (hovering it once helps).")
        return
    end
    itemStore()[id] = { n = lines[1], l = lines }
    local pct = G.HitFromLines(lines)
    FP:Print(string.format("|cffffffff%s|r: hit |cff33f29e%g%%|r from the item itself.", lines[1], pct))
    for i = 2, #lines do
        local low = lines[i]:lower()
        for _, w in ipairs(STAT_WORDS) do
            if low:find(w, 1, true) then FP:Print("  " .. lines[i]); break end
        end
    end
end

-- Opt-in measurements for validating gear models. Never use the account-wide
-- talent cache here: two characters can belong to the same class.
local function sample()
    if InCombatLockdown and InCombatLockdown() then
        FP:Print("Take gear samples out of combat.")
        return
    end
    local count, class, trees = FP.Talents.Read()
    local level = num(call(UnitLevel, "player"))
    if not class or not level or level < 1 or count == 0 then
        FP:Print("Waiting for your level and talents. Try /ezgg gear sample again in a moment.")
        return
    end
    local rec, complete = G.Record()
    if not complete or not next(rec.slots) then
        FP:Print("Waiting for equipped item data. Your previous samples are unchanged.")
        return
    end
    local build = {}
    for _, tree in ipairs(trees) do
        for _, node in ipairs(tree.talents) do
            if (node.rank or 0) > 0 then
                build[#build+1] = tostring(node.talentID or node.spellID or node.name) .. "=" .. node.rank
            end
        end
    end
    table.sort(build)
    rec.build = table.concat(build, ",")
    rec.class, rec.level = class, level
    for slot, item in pairs(rec.slots) do
        local link = str(call(GetInventoryItemLink, "player", slot))
        if not link then
            FP:Print("Waiting for item links. Your previous samples are unchanged.")
            return
        end
        item.variant = link:match("|H(item:[^|]+)|h")
    end
    local s = rec.stats
    for i, key in ipairs({"str", "agi", "sta", "int", "spi"}) do
        local _, effective = call(UnitStat, "player", i)
        s[key] = num(effective)
    end
    local base, pos, neg = call(_G.UnitAttackPower, "player")
    if num(base) then s.meleeAP = base + (num(pos) or 0) + (num(neg) or 0) end
    s.spellHit = num(call(_G.GetSpellHitModifier))
    s.healing = num(call(_G.GetSpellBonusHealing))
    for school = 2, 7 do
        local name = ({"Physical","Holy","Fire","Nature","Frost","Shadow","Arcane"})[school]
        s[name.."Power"] = num(call(_G.GetSpellBonusDamage, school))
        s[name.."Crit"] = num(call(_G.GetSpellCritChance, school))
    end
    local prev = FP.db.gearSamples and FP.db.gearSamples.latest
    FP.db.gearSamples = {previous=prev, latest=rec}
    FP:Print(string.format("Saved a local level %d %s gear sample.", level, class))
    if not prev or prev.class ~= class or prev.level ~= level or prev.build ~= rec.build then
        FP:Print("New baseline. Swap one item, keep buffs the same, then run /ezgg gear sample again.")
        return
    end
    local changes = {}
    for key, value in pairs(s) do
        local old = prev.stats[key]
        if old and math.abs(value - old) >= 0.005 then
            changes[#changes+1] = string.format("%s %+.2f", key, value-old)
        end
    end
    table.sort(changes)
    FP:Print(#changes == 0 and "No measured stat changes." or "Since last sample (including buffs) · " .. table.concat(changes, ", "))
end

function G.Command(rest)
    if rest and rest:lower():match("^plan%s+base%s*$") and G.Plan then return G.Plan(false, true) end
    if rest and rest:lower():match("^sample%s*$") then return sample() end
    if rest and rest:lower():match("^plan%s*$") and G.Plan then return G.Plan() end
    if rest and rest:lower():match("^ranks%s*$") and G.Plan then return G.Plan(true) end
    if rest and rest:find("%S") then return G.Check(rest) end
    local rec = G.Record()
    if not rec then FP:Print("Gear isn't readable yet. Try again in a moment."); return end
    local h = G.HitSummary(rec)
    local st = rec.stats or {}
    FP:Print(string.format("Gear hit |cffffffff%g%%|r%s. Hit modifier %s, ranged rating bonus %s.",
        h.total, h.rating > 0 and string.format(" and %d hit rating", h.rating) or "",
        st.hit and string.format("%.1f%%", st.hit) or "?", st.hitRating and string.format("%.1f%%", st.hitRating) or "?"))
    for _, it in ipairs(h.items) do
        FP:Print(string.format("  %s: %s |cff33f29e+%g%%|r%s", it.slot, it.name, it.pct,
            it.rating > 0 and string.format(" +%d rating", it.rating) or ""))
    end
    for _, s in ipairs(h.sets) do FP:Print("  " .. s.text) end
    if G.Ranks then
        local rank = G.Ranks()
        if rank then
            FP:Print(string.format("Gear + Surefooted (%d/3) = %.1f%% hit before other bonuses. /ezgg gear plan compares swaps.", rank, h.total + rank))
        end
    end
    local extra = {}
    if st.rangedCrit then extra[#extra + 1] = string.format("ranged crit %.1f%%", st.rangedCrit) end
    if st.rap then extra[#extra + 1] = string.format("ranged attack power %d", st.rap) end
    if st.agi then extra[#extra + 1] = string.format("agility %d", st.agi) end
    if #extra > 0 then FP:Print("  Also: " .. table.concat(extra, ", ") .. ".") end
end

---------------------------------------------------------------------------
-- Everything you could wear, for comparing sets outside the game
---------------------------------------------------------------------------
local NOT_GEAR = { INVTYPE_BAG = true, INVTYPE_QUIVER = true, INVTYPE_AMMO = true, INVTYPE_NON_EQUIP = true,
    INVTYPE_NON_EQUIP_IGNORE = true, INVTYPE_BODY = true, INVTYPE_TABARD = true }

local function ownedItem(link, source)
    link = str(link)
    local id = link and tonumber(link:match("item:(%d+)"))
    if not id then return nil end
    local _, _, _, loc = call(C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant, link)
    loc = str(loc)
    if not loc or not loc:find("^INVTYPE_") or NOT_GEAR[loc] then return nil end
    local lines = {}
    local tip = call(C_TooltipInfo and C_TooltipInfo.GetHyperlink, link)
    for _, l in ipairs(type(tip) == "table" and type(tip.lines) == "table" and tip.lines or {}) do
        local left, right = str(l.leftText), str(l.rightText)
        local text = left and right and (left .. "  " .. right) or left or right
        if text and not hasPlayerName(text) then lines[#lines + 1] = text end
    end
    return { id = id, link = link, loc = loc, from = source, lines = #lines > 0 and lines or nil }
end

function G.SaveOwned()
    if not FP.db then return end
    local own = { at = (time and time()) or 0, worn = {}, items = {} }
    for _, s in ipairs(SLOTS) do own.worn[s[1]] = str(call(GetInventoryItemLink, "player", s[1])) end
    local function add(link, source)
        local it = ownedItem(link, source)
        if it then own.items[#own.items + 1] = it end
    end
    if FP.Items and FP.Items.BagIDs and C_Container then
        for _, bag in ipairs(FP.Items.BagIDs()) do
            for slot = 1, num(call(C_Container.GetContainerNumSlots, bag)) or 0 do
                add(call(C_Container.GetContainerItemLink, bag, slot), "bags")
            end
        end
    end
    local bank = FP.db.bank
    own.bankAt = bank and bank.at
    for _, link in ipairs(bank and bank.links or {}) do add(link, "bank") end
    -- This character's talents: EZGGAccountDB.talents holds one build per class.
    local found, class, tabs = 0, nil, nil
    if FP.Talents and FP.Talents.Read then found, class, tabs = FP.Talents.Read() end
    if (found or 0) > 0 then
        own.class, own.talents = class, {}
        for tree, t in ipairs(tabs) do
            for _, n in ipairs(t.talents) do
                if (n.rank or 0) > 0 then
                    own.talents[#own.talents + 1] = { tree = tree, name = n.name, rank = n.rank, max = n.maxRank }
                end
            end
        end
    elseif FP.db.ownedGear then
        own.class, own.talents = FP.db.ownedGear.class, FP.db.ownedGear.talents
    end
    -- Nothing readable (the game was already closing down): keep the last good save.
    if next(own.worn) or #own.items > 0 then FP.db.ownedGear = own end
end

FP:On("PLAYER_LOGOUT", function() pcall(G.SaveOwned) end) -- also on /reload
FP:On("PLAYER_LOGIN", function() FP:Schedule("gear", 8, attempt) end)
FP:On("PLAYER_EQUIPMENT_CHANGED", function() tries = 0; FP:Schedule("gear", 3, attempt) end)
FP:On("PLAYER_REGEN_ENABLED", function()
    if G.pending then G.pending = false; FP:Schedule("gear", 2, attempt) end
end)
