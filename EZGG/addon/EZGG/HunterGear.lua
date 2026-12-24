-- Ranged Hunter hit planning. Keep weapons fixed, compare armor and jewelry
-- as worn (including enchants). Never equip anything or change talents.
local _, FP = ...
local G = FP.Gear
local slots = {
    INVTYPE_HEAD=1, INVTYPE_NECK=2, INVTYPE_SHOULDER=3, INVTYPE_CLOAK=15,
    INVTYPE_CHEST=5, INVTYPE_ROBE=5, INVTYPE_WRIST=9, INVTYPE_HAND=10,
    INVTYPE_WAIST=6, INVTYPE_LEGS=7, INVTYPE_FEET=8, INVTYPE_FINGER=11, INVTYPE_TRINKET=13,
}

function G.Ranks()
    if not FP.Talents then return end
    local _, class, tabs = FP.Talents.Read()
    if class ~= "HUNTER" then return end
    local sure, aim
    for _, tree in ipairs(tabs or {}) do
        for _, node in ipairs(tree.talents) do
            if node.name == "Surefooted" or node.talentID == 104987 then sure = node.rank end
            if node.name == "Careful Aim" then aim = node.rank end
        end
    end
    return sure, aim
end

local function readItem(link, aim, source, base)
    -- Clear only the enchant field. Keep suffixes and the original link for chat.
    local query = base and link:gsub("(item:%d+:)%d+", "%1", 1) or link
    local info = C_TooltipInfo.GetHyperlink(query)
    if not (info and info.lines and info.lines[2]) then return end
    local lines = {}
    local it = { name = info.lines[1].leftText, link = link, source = source,
        id = link:match("item:(%d+)"), beast = 0, agi = 0, int = 0, ap = 0, crit = 0 }
    for _, line in ipairs(info.lines) do
        local s = (line.leftText or ""):gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r",""):lower()
        if s:find("^beaststalker armor %(") then it.beast = 1 end
        it.uniqueGroup = it.uniqueGroup or s:match("^unique%-equipped:%s*(.-)%s*%(1%)")
        if s:find("^classes:") and not s:find("hunter") then it.invalid = true end
        if s:find("set%s*:") then
            it.set = true
        elseif not (base and s:find("^%s*enchanted:")) and not s:find("spell") and not s:find("against") and not s:find("^use:") and not s:find("chance on hit")
            and not s:find("for %d+ sec") then
            lines[#lines + 1] = s
            it.agi = it.agi + (tonumber(s:match("%+(%d+) agility") or s:match("agility %+(%d+)")) or 0)
            it.int = it.int + (tonumber(s:match("%+(%d+) intellect") or s:match("intellect %+(%d+)")) or 0)
            it.ap = it.ap + (tonumber(s:match("%+(%d+) ranged attack power") or s:match("%+(%d+) attack power")
                or s:match("attack power %+(%d+)") or s:match("attack power by (%d+)")) or 0)
            if s:find("critical strike") then it.crit = it.crit + (tonumber(s:match("by (%d+%.?%d*)%%")) or 0) end
        end
    end
    it.hit, it.rating = G.HitFromLines(lines)
    it.rap = it.ap + 2 * it.agi + aim * it.int / 5
    -- Tie gear to a simple ranged stat score, not simulated DPS.
    it.score = it.rap + 30 * it.crit + 0.55 * it.agi
    return it
end

-- Fold one slot group at a time. For a given hit total and Beaststalker
-- piece count only the strongest partial outfit can win. Pair rings and
-- trinkets before folding so a single item can't occupy both slots.
local function optimize(groups, baseHit, wornBeast, currentRank)
    local states = { {hit=baseHit, beast=wornBeast, score=0, rap=0, crit=0, agi=0, swaps="", n=0} }
    local function better(a, b)
        return not b or a.score > b.score or (a.score == b.score and a.n < b.n)
    end
    local function pairable(a, b)
        return a.id ~= b.id and (not a.uniqueGroup or a.uniqueGroup ~= b.uniqueGroup)
    end
    for _, group in ipairs(groups) do
        local nextStates = {}
        local function add(s, a, b)
            local hit, beast, score, rap, crit, agi, n, swaps = s.hit, s.beast, s.score, s.rap, s.crit, s.agi, s.n, s.swaps
            for i, item in ipairs({a,b}) do
                local old = group[i]
                if item ~= old then
                    hit, beast = hit + item.hit - old.hit, beast + item.beast - old.beast
                    score, rap = score + item.score - old.score, rap + item.rap - old.rap
                    crit, agi = crit + item.crit - old.crit, agi + item.agi - old.agi
                    n = n + 1
                    swaps = swaps .. "\n  " .. old.name .. " -> " .. item.link .. " (" .. item.source .. ")"
                end
            end
            local key = math.floor(hit*100+0.5)*10 + beast
            local v = {hit=hit, beast=beast, score=score, rap=rap, crit=crit, agi=agi, n=n, swaps=swaps}
            if better(v, nextStates[key]) then nextStates[key] = v end
        end
        for _, s in pairs(states) do
            add(s, group[1], group[2])
            for i, a in ipairs(group.options) do
                if not group[2] then add(s, a)
                else
                    if pairable(a, group[2]) then add(s, a, group[2]) end
                    if pairable(a, group[1]) then add(s, group[1], a) end
                    for j = 1, i-1 do
                        local b = group.options[j]
                        if pairable(a, b) then add(s, a, b) end
                    end
                end
            end
        end
        states = nextStates
    end
    local best, highest = {}, nil
    for _, v in pairs(states) do
        local bonus = (v.beast >= 3 and 30 or 0) - (wornBeast >= 3 and 30 or 0)
        v.rap, v.score = v.rap + bonus, v.score + bonus
        if not highest or v.hit > highest.hit or (v.hit == highest.hit and better(v, highest)) then highest = v end
        for rank = 0, 3 do
            if v.hit + rank >= 7.9999 and better(v, best[rank]) then best[rank] = v end
        end
    end
    -- Compare exact hit totals, including fractional changes, with talents fixed.
    local capped, future = best[currentRank], nil
    if capped then
        for _, v in pairs(states) do
            if v.score > capped.score and (not future or v.hit > future.hit
                or (v.hit == future.hit and better(v, future))) then future = v end
        end
    end
    return best, highest, future
end

function G.Plan(compareRanks, base)
    if InCombatLockdown and InCombatLockdown() then FP:Print("Run the gear plan out of combat."); return end
    local _, class = FP.Talents.Read()
    if class and class ~= "HUNTER" then
        FP:Print("The gear plan only knows ranged Hunters so far. /ezgg gear shows hit, crit and set bonuses for every class."); return
    end
    local rank, aim = G.Ranks()
    if not rank or not aim or not (C_TooltipInfo and C_TooltipInfo.GetHyperlink) then
        FP:Print("Ranged Hunter plan needs readable Surefooted, Careful Aim and item tooltips."); return
    end
    local rec, complete = G.Record()
    if not complete then FP:Print("Waiting for gear tooltips. Retry /ezgg gear plan."); return end
    local summary = G.HitSummary(rec)
    local groups, wornBeast, missing = {}, 0, 0
    for _, slot in ipairs(G.SLOTS) do
        local k = slot[1]
        local it
        if (base or k < 16) and rec.slots[k] then
            local link = GetInventoryItemLink("player", k)
            it = link and readItem(link, aim, "worn", base)
            if not it then FP:Print("Missing equipped item data. Retry /ezgg gear plan."); return end
            if base then
                summary.total = summary.total - rec.slots[k].hit + it.hit
                summary.rating = summary.rating - rec.slots[k].hitRating + it.rating
            end
        end
        if it and k < 16 then
            wornBeast = wornBeast + it.beast
            local key = (k == 12 or k == 14) and k-1 or k
            local group = groups[key] or {options={}}
            group[#group+1] = it
            if it.set and it.beast == 0 then group.locked = true end
            groups[key] = group
        end
    end
    if summary.rating > 0 then FP:Print("Raw hit rating needs a conversion. Cannot safely compare these outfits."); return end
    if base then FP:Print("Comparing all gear without enchants.") end
    local function consider(link, source)
        local _, _, _, loc = C_Item.GetItemInfoInstant(link)
        local group = groups[slots[loc]]
        if not group or group.locked then return end
        local name, _, _, _, level, _, _, _, _, _, _, class, sub = C_Item.GetItemInfo(link)
        if not name then missing = missing + 1; return end
        if (level or 0) > UnitLevel("player") or (class == 4 and sub == 4) then return end
        local it = readItem(link, aim, source, base)
        if not it then missing = missing + 1; return end
        if not it.invalid and it.rating == 0 then group.options[#group.options+1] = it end
    end
    for _, bag in ipairs(FP.Items.BagIDs()) do
        for slot=1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.hyperlink then consider(info.hyperlink, "bags") end
        end
    end
    local bank = FP.db.bank
    if bank and bank.links then
        for _, link in ipairs(bank.links) do consider(link, "bank") end
        FP:Print("Bank snapshot " .. date("%b %d %H:%M", bank.at) .. ". Reopen the bank to refresh.")
    else FP:Print("Bags only. Open the bank once to include bank gear.") end
    local list = {}
    for key = 1, 15 do
        local group = groups[key]
        if group and #group.options > 0 then list[#list+1] = group end
    end
    local best, highest, future = optimize(list, summary.total, wornBeast, rank)
    FP:Print(string.format("Hunter · %.1f%% hit now · 8%% target · %.1f%% needed from gear.", summary.total + rank, 8 - rank))
    for r = compareRanks and 3 or rank, compareRanks and 0 or rank, -1 do
        local v = best[r]
        local label = compareRanks and string.format("Surefooted %d/3 · ", r) or "Current talents · "
        FP:Print(label .. (v and
            string.format("%.1f%% hit · %+.0f ranged AP · %+.0f Agi · %+.1f%% direct crit%s",
                v.hit+r, v.rap, v.agi, v.crit, v.n > 0 and v.swaps or " · Keep gear") or "No capped set found"))
    end
    if not compareRanks then
        if not best[rank] then
            FP:Print(string.format("Highest hit available %.1f%% · still need %.1f%% more.%s",
                highest.hit + rank, 8 - rank - highest.hit, highest.swaps))
        elseif future then
            FP:Print(string.format("Future option · needs +%.1f%% net hit elsewhere. Changes from what you wear now%s",
                8 - rank - future.hit, future.n > 0 and future.swaps or " · none"))
        end
    end
    if missing > 0 then FP:Print(missing .. " items loading. Retry /ezgg gear plan.") end
    FP:Print("Static estimates vs worn gear. Weapons fixed. Includes Careful Aim and Beaststalker 3pc. Excludes procs and other set bonuses.")
end
