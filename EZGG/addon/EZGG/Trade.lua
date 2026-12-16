-- EZGG: trade companies (Merchant's Favor) and Craftsman's Writs
-- Data comes from TradeData.lua (FP.TRADE). This file adds:
--   * writ tooltips: who to deliver to, where, what it needs, delivered today?
--   * the writs in your bags, with TomTom arrows to their customers
--   * your trade-company standing and Merchant's Favor
--   * the trade-company recipe catalog (price, skill, Honored)
local _, FP = ...
local T = {}
FP.Trade = T

local C = FP.Crafting
local HONORED = 6
T.STANDING = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }
T.TIER_NAME = { [0] = "Apprentice", "Journeyman", "Expert", "Artisan" }
T.TIER_REP = { [1] = 75, [2] = 125, [3] = 200 }
T.TIER_COLOR = { [0] = "|cffffffff", "|cff1eff00", "|cff0070dd", "|cffa335ee" }
T.PROF_NAME = { [171] = "Alchemy", [164] = "Blacksmithing", [185] = "Cooking", [333] = "Enchanting",
                [202] = "Engineering", [165] = "Leatherworking", [197] = "Tailoring" }

local function data() return FP.TRADE or {} end

function T.Faction()
    local f = UnitFactionGroup("player")
    return (f == "Alliance" or f == "Horde") and f or nil
end

---------------------------------------------------------------------------
-- Currency and standing
---------------------------------------------------------------------------
function T.Favor()
    local id = data().favor
    if not (id and C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo) then return nil end
    local ok, info = pcall(C_CurrencyInfo.GetCurrencyInfo, id)
    return ok and info and info.quantity or nil
end

-- Returns { reaction 1-8, name, value, min, max } for your trade company, or nil.
function T.Standing()
    local fac = T.Faction()
    local id = fac and data().factions and data().factions[fac]
    if not id then return nil end
    local R = C_Reputation
    if R and R.GetFactionDataByID then
        local ok, f = pcall(R.GetFactionDataByID, id)
        if ok and f and f.reaction then
            return { reaction = f.reaction, name = f.name, value = f.currentStanding,
                     min = f.currentReactionThreshold, max = f.nextReactionThreshold }
        end
    end
    return nil
end

function T.StandingText()
    local s = T.Standing()
    local fac = T.Faction()
    local name = (s and s.name) or (fac and data().factionNames[fac]) or "Trade company"
    if not s then return name .. ": not met yet" end
    local text = string.format("%s: %s", name, T.STANDING[s.reaction] or "?")
    if s.value and s.min and s.max and s.max > s.min then
        text = text .. string.format(" %d/%d", s.value - s.min, s.max - s.min)
    end
    return text
end

function T.IsHonored()
    local s = T.Standing()
    return s and s.reaction >= HONORED
end

---------------------------------------------------------------------------
-- Map arrows
---------------------------------------------------------------------------
local function zoneName(area)
    local map = FP.Merchant.MapForArea and FP.Merchant.MapForArea(area)
    local info = map and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
    local z = FP.ZONES and FP.ZONES[area]
    return info and info.name or (z and z[2]) or ("zone " .. tostring(area)), map
end
T.ZoneName = function(area) return (zoneName(area)) end

---------------------------------------------------------------------------
-- Distance: straight-line yards from you, same continent only
---------------------------------------------------------------------------
local function worldPos(map, x, y)
    if not (map and C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
    local ok, cont, pos = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
    if ok and cont and pos then return cont, pos.x, pos.y end
    return nil
end

-- { continent, x, y } for the player, or nil (instances hide your position).
function T.Here()
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return nil end
    local map = C_Map.GetBestMapForUnit("player")
    local ok, p = pcall(C_Map.GetPlayerMapPosition, map, "player")
    if not (ok and p) then return nil end
    local cont, x, y = worldPos(map, p.x, p.y)
    return cont and { cont, x, y } or nil
end

-- Yards from `here` to a spot (area, x, y in 0-100), or nil when on another continent.
local posCache = {}
function T.Distance(here, area, x, y)
    if not (here and area and x and y) then return nil end
    local key = area .. ":" .. x .. ":" .. y
    local p = posCache[key]
    if p == nil then
        local _, map = zoneName(area)
        local cont, wx, wy = worldPos(map, x / 100, y / 100)
        p = cont and { cont, wx, wy } or false
        posCache[key] = p
    end
    if not p or p[1] ~= here[1] then return nil end
    local dx, dy = p[2] - here[2], p[3] - here[3]
    return math.sqrt(dx * dx + dy * dy)
end

function T.DistanceText(yards)
    if not yards then return "|cff808080Other continent|r" end
    if yards < 1000 then return string.format("%d yd", math.floor(yards / 10 + 0.5) * 10) end
    return string.format("%.1fk yd", yards / 1000)
end

-- The game's own map pin (and its tracked arrow, where the client has one).
local function gamePin(map, x, y)
    if not (map and C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates) then return false end
    if C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(map) then return false end
    local ok = pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(map, x, y))
    if ok and C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
        pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
    end
    return ok
end

-- Arrow to a spot: EZGG built-in Emerald Waypoint Arrow (or TomTom if opted in), else map pin / chat coords.
-- area is an AreaID, x and y are 0-100.
-- `uiMap` (optional) is used when there's no AreaID, e.g. zones new to Forever.
function T.Waypoint(title, who, area, x, y, zone, uiMap)
    if not ((area or uiMap) and x and y) then
        FP:Print(title .. ": no known location.")
        return
    end
    local name, map
    if area then name, map = zoneName(area) end
    map = uiMap or map
    zone = zone or name
    if map and FP.Waypoint and FP.Waypoint.Add then
        if FP.Waypoint.Add(map, x, y, { title = title .. ": " .. who }) then return end
    end
    if TomTom and TomTom.AddWaypoint and map then
        TomTom:AddWaypoint(map, x / 100, y / 100, { title = title .. ": " .. who, from = "EZGG" })
        FP:Print(string.format("TomTom arrow set: %s, %s %.1f, %.1f.", who, zone, x, y))
    elseif gamePin(map, x / 100, y / 100) then
        FP:Print(string.format("Map pin set: %s, %s %.1f, %.1f.", who, zone, x, y))
    else
        FP:Print(string.format("%s: %s, %s %.1f, %.1f.", title, who, zone, x, y))
    end
end

---------------------------------------------------------------------------
-- Writs
---------------------------------------------------------------------------
function T.Writ(itemID) return itemID and data().writs and data().writs[itemID] end
function T.SealedTier(itemID) return itemID and data().sealed and data().sealed[itemID] end

function T.WritName(itemID)
    local w = T.Writ(itemID)
    return w and w.name or (FP.Items.Name(itemID):gsub("^Craftsman's Writ: ", ""))
end

-- Each order can be delivered once a day.
function T.DoneToday(w)
    return w and w.quest and C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted
        and C_QuestLog.IsQuestFlaggedCompleted(w.quest) or false
end

-- What the order needs: have (bags), bank, can (crafts from bags), learned.
function T.NeedStatus(w)
    local bags, bank = C.Inventory()
    local s = { have = bags[w.need] or 0, bank = bank[w.need] or 0, n = w.n or 1 }
    s.learned = w.prof and w.recipe and C.IsLearned(w.prof, w.recipe) or false
    if s.learned then
        local r = FP.Goals.Recipe(w.prof, w.recipe)
        if r and r.reagents then s.can = select(2, C.MaxCrafts(r.reagents, bags, bank)) end
    end
    return s
end

-- Writs (and sealed writs) in your bags: { item, count, writ | tier }
function T.HeldWrits()
    local counts = FP.Items.CountAll(FP.Items.BagIDs())
    local named, sealed = {}, {}
    for id, n in pairs(counts) do
        local w = T.Writ(id)
        if w then
            named[#named + 1] = { item = id, count = n, writ = w }
        elseif T.SealedTier(id) then
            sealed[#sealed + 1] = { item = id, count = n, tier = T.SealedTier(id) }
        end
    end
    table.sort(named, function(a, b)
        if a.writ.tier ~= b.writ.tier then return a.writ.tier < b.writ.tier end
        return T.WritName(a.item) < T.WritName(b.item)
    end)
    return named, sealed
end

function T.WaypointWrit(itemID)
    local w = T.Writ(itemID)
    local c = w and w.customers[1]
    if not c then
        FP:Print(T.WritName(itemID) .. ": the customer isn't in QuestieDB yet. Open the writ's quest: it's marked on your map.")
        return
    end
    T.Waypoint(T.WritName(itemID), c[1], c[2], c[3], c[4])
end

function T.WaypointAll()
    local named = T.HeldWrits()
    if #named == 0 then FP:Print("No Craftsman's Writs in your bags.") return end
    for _, h in ipairs(named) do
        if not T.DoneToday(h.writ) then T.WaypointWrit(h.item) end
    end
end

-- Search the auction house for these writs (item IDs). With Auctionator and the AH
-- open it searches right away; otherwise it saves the Auctionator shopping list
-- "EZGG: writs" (or prints the names).
function T.SearchAH(ids)
    local names = {}
    for _, id in ipairs(ids) do
        local w = T.Writ(id)
        if w then names[#names + 1] = "Craftsman's Writ: " .. w.name end
    end
    if #names == 0 then FP:Print("No writs to search for.") return end
    local A = Auctionator and Auctionator.API and Auctionator.API.v1
    if not (A and A.MultiSearchExact) then
        FP:Print("Search the auction house for: " .. table.concat(names, ", ") .. ".")
        return
    end
    local open = (AuctionHouseFrame and AuctionHouseFrame:IsShown()) or (AuctionFrame and AuctionFrame:IsShown())
    if open then
        pcall(A.MultiSearchExact, "EZGG", names)
        FP:Print(string.format("Searching the auction house for %d writ%s.", #names, #names == 1 and "" or "s"))
    elseif A.CreateShoppingList and A.ConvertToSearchString then
        local strings = {}
        for _, n in ipairs(names) do
            local ok, s = pcall(A.ConvertToSearchString, "EZGG", { searchString = n, isExact = true })
            strings[#strings + 1] = ok and s or n
        end
        pcall(A.CreateShoppingList, "EZGG", "EZGG: writs", strings)
        FP:Print(string.format("Saved %d writ%s to Auctionator's \"EZGG: writs\" list. Open the AH and click Search AH again to search now.",
            #names, #names == 1 and "" or "s"))
    end
end

---------------------------------------------------------------------------
-- Tooltips on writs
---------------------------------------------------------------------------
local function addWritLines(tt, itemID, doShow)
    local w = T.Writ(itemID)
    if w then
        tt:AddLine(" ")
        local c = w.customers[1]
        if c then
            tt:AddLine(string.format("EZGG: deliver to %s", c[1]), 0.2, 1, 0.6)
            tt:AddLine(string.format("  %s %.1f, %.1f", T.ZoneName(c[2]), c[3], c[4]), 1, 1, 1)
        else
            tt:AddLine("EZGG: customer not known yet (marked on the map once started)", 0.2, 1, 0.6)
        end
        local s = T.NeedStatus(w)
        local needName = w.needName or FP.Items.Name(w.need)
        local line = string.format("  Needs %d %s: you have %d", s.n, needName, s.have)
        if s.bank > 0 then line = line .. string.format(" (+%d in bank)", s.bank) end
        tt:AddLine(line, 1, 1, 1)
        if s.have < s.n then
            if s.learned then
                tt:AddLine(s.can and s.can > 0 and "  You can craft it now." or "  You know the recipe.", 0.6, 1, 0.6)
            elseif w.prof then
                tt:AddLine("  Made with " .. (T.PROF_NAME[w.prof] or "a profession") .. ", or buy it.", 0.82, 0.86, 0.92)
            end
        end
        local rep = T.TIER_REP[w.tier]
        tt:AddLine(string.format("  %s order: %d reputation%s", T.TIER_NAME[w.tier], rep or 0,
            T.DoneToday(w) and ", |cffff6060already delivered today|r" or ""), 0.7, 0.7, 0.7)
        if doShow then tt:Show() end
        return
    end
    local tier = T.SealedTier(itemID)
    if tier then
        tt:AddLine(" ")
        if tier > 0 then
            tt:AddLine(string.format("EZGG: opens into a random %s order (%d reputation).",
                T.TIER_NAME[tier], T.TIER_REP[tier]), 0.2, 1, 0.6, true)
        else
            tt:AddLine("EZGG: opens into a random Apprentice order.", 0.2, 1, 0.6, true)
        end
        if doShow then tt:Show() end
    end
end

local function itemIDFromLink(link)
    return link and tonumber(link:match("item:(%d+)"))
end

local hooked = false
local function hookTooltips()
    if hooked then return end
    hooked = true
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, d)
            if not (tt and tt.AddLine) then return end
            local id = d and d.id
            if not id and tt.GetItem then id = itemIDFromLink(select(2, tt:GetItem())) end
            if id then pcall(addWritLines, tt, id, false) end
        end)
    elseif GameTooltip and GameTooltip.HookScript then
        local function onSet(tt) pcall(addWritLines, tt, itemIDFromLink(select(2, tt:GetItem())), true) end
        GameTooltip:HookScript("OnTooltipSetItem", onSet)
        if ItemRefTooltip then ItemRefTooltip:HookScript("OnTooltipSetItem", onSet) end
    end
end
FP:On("PLAYER_LOGIN", hookTooltips)

---------------------------------------------------------------------------
-- Merchant's Favor recipe catalog
---------------------------------------------------------------------------
-- Entries: { spell, prof, name, cost, skill, honored, known }
function T.Recipes(profFilter, text)
    local out = {}
    text = text and text ~= "" and text:lower() or nil
    for spell, r in pairs(data().recipes or {}) do
        if not profFilter or profFilter[r.prof] then
            local rec = FP.Goals.Recipe(r.prof, spell)
            local name = rec and rec.name or ("recipe " .. spell)
            if not text or name:lower():find(text, 1, true) then
                out[#out + 1] = { spell = spell, prof = r.prof, name = name, cost = r.cost, skill = r.skill,
                                  honored = r.honored, known = C.IsLearned(r.prof, spell), item = rec and rec.craftedItemId }
            end
        end
    end
    table.sort(out, function(a, b)
        if a.prof ~= b.prof then return (T.PROF_NAME[a.prof] or "") < (T.PROF_NAME[b.prof] or "") end
        if a.known ~= b.known then return not a.known end
        if (a.skill or 0) ~= (b.skill or 0) then return (a.skill or 0) < (b.skill or 0) end
        return a.name < b.name
    end)
    return out
end

-- Your faction's vendor for a profession.
function T.Vendor(prof)
    local fac = T.Faction()
    local v = fac and data().vendors and data().vendors[fac]
    return v and v[prof]
end

function T.Camp()
    local fac = T.Faction()
    local v = fac and data().vendors and data().vendors[fac]
    return v and v.clerk
end

-- Other things the trade company sells (wow.gg and ConquestCapped guides, 2026-12-04).
T.OTHER = {
    { "Forger's Quill (reroll a writ in its tier)", 15, "Honored" },
    { "Forged Delivery Receipt (empty Waylaid Crate -> 50 rep)", 15, "Friendly" },
    { "Profession certificate (title; needs 300 skill)", 1000, nil },
    { "Trade company tabard (+5 gold)", 200, "Exalted" },
    { "Advertising License Application (profession sign toy)", 1200, "Honored" },
    { "Packmule Treat (Minimule pet)", 1500, "Revered" },
    { "Reins of the Pack Kodo (mount; level 60, Journeyman Riding)", 6000, "Exalted" },
}

FP:On("CURRENCY_DISPLAY_UPDATE", function() if FP.CraftUI then FP:Schedule("craftui-trade", 0.5, FP.CraftUI.Update) end end)
FP:On("UPDATE_FACTION", function() if FP.CraftUI then FP:Schedule("craftui-trade", 0.5, FP.CraftUI.Update) end end)
FP:On("QUEST_TURNED_IN", function() if FP.CraftUI then FP:Schedule("craftui-trade", 1, FP.CraftUI.Update) end end)
