-- EZGG: crafting planner window (profession tabs + craft queue)
local _, FP = ...
local UI = {}
FP.CraftUI = UI

local C = FP.Crafting
local T = FP.Theme
local ROW_H = 21
local WIDTH = (T and T.HUB_W) or 926
local GOALS_TAB = "goals"
local WRITS_TAB = "writs"
local FAVOR_TAB = "favor"
local LOOKUP_TAB = "lookup"

local win, scroll, content, search, planBtn, allBtn, raidBtn, profitBtn, specsBtn, groupSetBtn, showBtn, sortBtn, ahBtn, trackBtn, clearBtn, arrowsBtn, nearBtn, writAHBtn, skillBar
local tabs, rows = {}, {}
local lookupBtns = {}
local collapsedSections = {}

local SOURCE_LABEL = {
    trainer = "Trainer", vendor = "Vendor", drop = "Drop", quest = "Quest", container = "Container",
}
local SOURCE_PRIORITY = { "trainer", "vendor", "quest", "drop", "container" }
local REAGENT_TAG = {
    vendor = "|cff4db8ffBuy|r",
    drop   = "|cff52e088Farm|r",
    gather = "|cff8ce650Gather|r",
    craft  = "|cffffb84dCraft|r",
}

local function itemName(id)
    local name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or GetItemInfo(id)
    if not name and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    return name or ("item " .. id)
end

local function pct(x) return string.format("%d%%", math.floor(x * 100 + 0.5)) end

local function colored(e) return (C.COLORS[e.color] or "") .. e.name .. "|r" end

local function myFaction()
    return (UnitFactionGroup and UnitFactionGroup("player")) or "Horde"
end

-- Pick the best friendly source entry (preferring Trainer -> Vendor -> Quest -> Drop)
-- and resolve its NPC zone/coords via QuestieDB when available.
local function bestSource(e)
    if not e.sources then return nil end
    local mine = myFaction()
    for _, kind in ipairs(SOURCE_PRIORITY) do
        local list = e.sources[kind]
        if list and #list > 0 then
            local pick
            for _, s in ipairs(list) do
                if not s.faction or s.faction == mine then pick = s; break end
            end
            pick = pick or list[1]
            local zname, areaID, x, y
            local npc = FP.SourceNpc(kind, pick)
            if npc then zname, areaID, x, y = C.NpcLocation(npc) end
            zname = zname or pick.zone
            return kind, pick, zname, areaID, x, y, (list.total or #list)
        end
    end
end

local function sourceText(e, includeNPC)
    if e.autoTaught then return "|cff8a909eLearned with profession|r" end
    if not e.sources then return "|cff808080Source unknown|r" end
    if includeNPC then
        local kind, pick, zname, _, _, _, total = bestSource(e)
        if kind and pick then
            local lbl = SOURCE_LABEL[kind] or kind
            local who = pick.name or ""
            local extra = total > 1 and string.format(" +%d", total - 1) or ""
            local loc = zname and (" |cff6bb0ff(" .. zname .. ")|r") or ""
            if who ~= "" then
                return string.format("|cff8a909e%s:|r %s%s%s", lbl, who, extra, loc)
            end
            return lbl .. loc
        end
    end
    local kinds = {}
    for kind in pairs(e.sources) do
        kinds[#kinds + 1] = SOURCE_LABEL[kind] or kind
    end
    table.sort(kinds)
    return table.concat(kinds, ", ") .. (e.borrowed and " |cff808080(unconfirmed)|r" or "")
end

-- A recipe as a planner entry (for search results, all recipes, specs, and goals).
local function entryFor(prof, id, r)
    local lib = C.Lib()
    local diff = r.difficulty
    local learned = C.IsLearned(prof.id, id)
    if not diff then
        -- A recipe only the game told us about (newer than the data): no colours.
        if not r.added then return nil end
        return { id = id, prof = prof.id, name = r.name, req = 0, color = "unknown", chance = 0, skillUps = 1,
                 reagents = r.reagents, craftedItemId = r.craftedItemId, yield = r.yield, learned = learned,
                 spec = r.requiredSpec }
    end
    local req = math.max(r.requiredSkill or 0, diff[1] or 0)
    if not r.requiredSkill and (diff[1] or 0) <= 1 and (diff[2] or 0) > 1 then req = diff[2] end
    local e = { id = id, prof = prof.id, name = r.name or ("Recipe " .. id), diff = diff, req = req,
                color = C.Color(diff, prof.skill, req, learned), reagents = r.reagents, craftedItemId = r.craftedItemId,
                yield = r.yield, chance = C.Chance(diff, prof.skill, req, learned), skillUps = 1, learned = learned,
                spec = r.requiredSpec, skill = prof.skill }
    if lib then
        e.autoTaught = lib.IsAutoTaughtRecipe and lib:IsAutoTaughtRecipe(id)
        e.sources = FP.RecipeSources(lib, id)
        e.borrowed = lib.IsBorrowed and lib:IsBorrowed(id, "sources")
    end
    return e
end

---------------------------------------------------------------------------
-- Tooltips
---------------------------------------------------------------------------
local function recipeTooltip(row)
    local e = row.entry
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    if e.craftedItemId then
        GameTooltip:SetItemByID(e.craftedItemId)
    else
        GameTooltip:SetSpellByID(e.id)
    end
    GameTooltip:AddLine(" ")
    local d = e.diff
    local learnAt = e.learned and "known" or ("learn at " .. e.req)
    if d then
        GameTooltip:AddLine(string.format("%s  %s, yellow %d, green %d, gray %d",
            colored(e), learnAt, d[2], d[3], d[4]), 1, 1, 1)
    else
        GameTooltip:AddLine(colored(e) .. "  |cffc4c9d2new on Forever: skill colours unknown|r", 1, 1, 1)
    end
    local tier = C.TierInfo(e.id)
    if tier and not e.learned then
        local s = C.TierUnlocks().slots[tier.slot]
        if s.state == "open" then
            GameTooltip:AddLine(tier.slot .. ": you can learn this slot's patterns.", 0.2, 1, 0.6, true)
        elseif s.state == "pick" then
            GameTooltip:AddLine(tier.slot .. ": you can learn this only if it's the slot you picked. If not, the next pick comes with "
                .. s.step.name .. " (" .. s.step.repName .. ").", 1, 0.82, 0, true)
        else
            GameTooltip:AddLine(string.format("%s: locked until the quest %s (%s with Guardians of Hyjal).",
                tier.slot, s.step.name, s.step.repName), 1, 0.5, 0.25, true)
        end
        GameTooltip:AddLine("The finished pieces bind when equipped, so another crafter can make the slots you can't.", 0.82, 0.86, 0.92, true)
    end
    if e.spec then
        local sp = C.SpecInfo and C.SpecInfo(e.spec)
        if sp then
            local has = C.HasSpec and C.HasSpec(e.spec)
            GameTooltip:AddLine("Requires specialization: " .. sp.name .. (has and " (learned)" or ""),
                has and 0.2 or 0.78, has and 0.95 or 0.58, has and 0.62 or 1.0)
        end
    end
    if e.yield and e.yield > 1 then
        GameTooltip:AddLine(string.format("Makes %d per craft.", e.yield), 1, 1, 1)
    end
    if e.chance > 0 then
        -- Show the Classic base and the Working Overtime part separately: how the
        -- talent adds up per rank is not confirmed yet.
        local bonus, rank = C.OvertimeBonus()
        local extra = ""
        if rank > 0 and e.color ~= "orange" and e.diff and e.skill then
            local base = C.Chance(e.diff, e.skill, e.req, e.learned, true)
            extra = string.format(" (%s base + %s Working Overtime rank %d)", pct(base), pct(bonus), rank)
        end
        local ups = e.skillUps > 1 and string.format(", %d points each", e.skillUps) or ""
        GameTooltip:AddLine("Skill-up chance: " .. pct(e.chance) .. extra .. ups, 0.2, 1, 0.6)
    end

    if e.reagents then
        local bags, bank = C.Inventory()
        GameTooltip:AddLine("Reagents (bags + bank):", 1, 0.82, 0)
        for id, need in pairs(e.reagents) do
            local b, k = bags[id] or 0, bank[id] or 0
            local r, g, bl = 1, 1, 1
            if b + k < need then r, g, bl = 1, 0.3, 0.3 end
            local where = k > 0 and string.format(" (%d in bank)", k) or ""
            GameTooltip:AddDoubleLine("  " .. itemName(id), string.format("%d / %d%s", b + k, need, where), 1, 1, 1, r, g, bl)
        end
    end

    if e.sources then
        GameTooltip:AddLine("Where to learn it:", 1, 0.82, 0)
        local mine = myFaction()
        for _, kind in ipairs(SOURCE_PRIORITY) do
            local list = e.sources[kind]
            if list and #list > 0 then
                local names = {}
                for i = 1, math.min(#list, 4) do
                    local s = list[i]
                    local label = s.name or ""
                    if s.faction and s.faction ~= mine then label = label .. " (" .. s.faction .. ")" end
                    local npc = FP.SourceNpc(kind, s)
                    local zn, x, y, _
                    if npc then zn, _, x, y = C.NpcLocation(npc) end
                    if zn then label = label .. string.format(" [%s %.0f, %.0f]", zn, x, y)
                    elseif s.zone then label = label .. " [" .. s.zone .. "]" end
                    if label ~= "" then names[#names + 1] = label end
                end
                local more = (list.total or #list) - #names
                local text = table.concat(names, ", ")
                if more > 0 then text = text .. (text ~= "" and ", " or "") .. "and " .. more .. " more" end
                GameTooltip:AddLine("  " .. (SOURCE_LABEL[kind] or kind) .. ": " .. text, 1, 1, 1, true)
                if list.oneMob then
                    GameTooltip:AddLine("  Only one monster is on record for this, so others may drop it too.", 0.82, 0.86, 0.92, true)
                end
            end
        end
        if e.borrowed then
            GameTooltip:AddLine("Source data comes from Classic and may differ on Forever.", 0.82, 0.86, 0.92, true)
        end
    elseif e.autoTaught then
        GameTooltip:AddLine("You get this automatically with the profession.", 0.82, 0.86, 0.92)
    end
    if row.kind == "goal" then
        GameTooltip:AddLine(FP.Theme.FormatHint("Click: change how many.  x: remove the goal."), 1, 1, 1, true)
    else
        local g = FP.Goals.Find(e.id)
        if g then GameTooltip:AddLine(string.format("Goal: craft %d", g.qty), 0.2, 1, 0.6) end
        local canOpen = row.kind == "ready" or (row.kind == "known" and e.crafts and e.crafts > 0)
        local _, _, _, areaID = bestSource(e)
        local clickTip = (not e.learned and areaID) and "  Click: set map arrow."
            or (canOpen and "  Click: open the profession." or "")
        GameTooltip:AddLine("+: set a craft goal.  Shift-click: link the item." .. clickTip, 0.82, 0.86, 0.92, true)
    end
    GameTooltip:Show()
end

local function matTooltip(row)
    local l = row.mat
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(l.id)
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine("Goals need", tostring(l.need), 1, 0.82, 0, 1, 1, 1)
    GameTooltip:AddDoubleLine("In bags / bank", string.format("%d / %d", l.bags, l.bank), 1, 0.82, 0, 1, 1, 1)
    if l.craft > 0 then
        GameTooltip:AddLine(string.format("You'll make %d yourself; their materials are listed too.", l.craft), 0.2, 1, 0.6, true)
    elseif l.short > 0 then
        GameTooltip:AddDoubleLine("Still to get", tostring(l.short), 1, 0.82, 0, 1, 0.3, 0.3)
        local price = FP.Goals.AHPrice(l.id)
        if price then
            GameTooltip:AddDoubleLine("Auction house (EZGG Market)", FP.Money(price) .. " each", 1, 0.82, 0, 1, 1, 1)
        end
        if l.source == "vendor" then
            GameTooltip:AddLine("Sold by vendors: the vendor panel offers a Buy button when you talk to one.", 0.82, 0.86, 0.92, true)
        end
    end
    GameTooltip:Show()
end

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------
local function getRow(i)
    local r = rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, content)
    r:SetSize(WIDTH - 52, ROW_H)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.zebra = r:CreateTexture(nil, "BACKGROUND")
    r.zebra:SetAllPoints()
    r.zebra:SetColorTexture(1, 1, 1, 0.025)
    r.zebra:Hide()
    r.div = T.Divider(r)
    r.div:SetPoint("BOTTOMLEFT", 2, 1)
    r.div:SetPoint("BOTTOMRIGHT", -2, 1)
    r.div:Hide()
    r.left = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.left:SetPoint("LEFT", 6, 0)
    r.left:SetWidth(216)
    r.left:SetJustifyH("LEFT")
    r.left:SetWordWrap(false)
    r.mid = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.mid:SetPoint("LEFT", 226, 0)
    r.mid:SetWidth(WIDTH - 380)
    r.mid:SetJustifyH("LEFT")
    r.mid:SetWordWrap(false)
    r.right = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.right:SetPoint("RIGHT", -32, 0)
    r.right:SetWidth(60)
    r.right:SetJustifyH("RIGHT")
    r.hl = r:CreateTexture(nil, "HIGHLIGHT")
    r.hl:SetAllPoints()
    r.hl:SetColorTexture(T.C.ROW_HOVER[1], T.C.ROW_HOVER[2], T.C.ROW_HOVER[3], T.C.ROW_HOVER[4])
    r.action = T.Button(r, 22, ROW_H - 3, "+", { small = true })
    r.action:SetPoint("RIGHT", -4, 0)
    r.action:SetScript("OnClick", function(self) if self.fn then self.fn() end end)
    -- Second button (Craft on goal rows), left of the first.
    r.craft = T.Button(r, 64, ROW_H - 3, "Craft", { small = true, primary = true })
    r.craft:SetPoint("RIGHT", r.action, "LEFT", -4, 0)
    r.craft:SetScript("OnClick", function(self) if self.fn then self.fn() end end)
    r.craft:SetScript("OnEnter", function(self)
        if self.tip then T.ShowTip(self, "ANCHOR_RIGHT", self.tip) end
        -- Profession not open: the first click opens it safely (see C.CoverWithOpener).
        if self.prof then C.CoverWithOpener(self, self.prof, " to make " .. (self.craftName or "it")) end
    end)
    r.craft:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.craft:SetMotionScriptsWhileDisabled(true)
    r:SetScript("OnEnter", function(self)
        local tip = self.tip
        if type(tip) == "function" then tip = tip() end   -- long lists build theirs on hover
        if self.entry then recipeTooltip(self) elseif self.mat then matTooltip(self)
        elseif self.itemTip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if GameTooltip.SetItemByID then GameTooltip:SetItemByID(self.itemTip) else GameTooltip:SetHyperlink("item:" .. self.itemTip) end
            if tip then T.AddTipBody(GameTooltip, tip) end
            GameTooltip:Show()
        elseif self.spellTip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetSpellByID(self.spellTip)
            if tip then T.AddTipBody(GameTooltip, tip) end
            GameTooltip:Show()
        elseif tip then
            T.ShowTip(self, "ANCHOR_RIGHT", tip)
        end
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:SetScript("OnClick", function(self)
        if self.click then self.click(); return end
        local e = self.entry
        if self.mat then
            if IsShiftKeyDown() then
                local link = select(2, GetItemInfo(self.mat.id))
                if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
            end
            return
        end
        if not e then return end
        if IsShiftKeyDown() and e.craftedItemId then
            local link = select(2, GetItemInfo(e.craftedItemId))
            if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
        elseif self.kind == "goal" then
            FP.Goals.Prompt(e.prof, e.id, e.name)
        elseif not e.learned then
            local _, pick, zn, areaID, x, y = bestSource(e)
            if areaID and x and y then
                C.WaypointTo(e.name, pick and pick.name, areaID, x, y, zn)
            end
        elseif self.kind == "ready" or (self.kind == "known" and e.crafts and e.crafts > 0) then
            C.AskToOpen(UI.selected, " to craft " .. (e.name or "it"))
        end
    end)
    rows[i] = r
    return r
end

local lines
local function addLine(kind, left, mid, right, entry, action)
    lines[#lines + 1] = { kind = kind, left = left or "", mid = mid or "", right = right or "", entry = entry, action = action }
end

-- "+" on a recipe row: set a craft goal.
local function plus(e)
    local has = FP.Goals.Find(e.id) ~= nil
    return { text = has and "*" or "+", active = has, fn = function() FP.Goals.Prompt(e.prof, e.id, e.name) end }
end

local function isSecCollapsed(secKey, defaultCollapsed)
    if not secKey then return false end
    local v = collapsedSections[secKey]
    if v == nil then return defaultCollapsed and true or false end
    return v and true or false
end

local function addSection(title, list, render, empty, secKey, defaultCollapsed)
    local collapsed = isSecCollapsed(secKey, defaultCollapsed)
    local arrow = secKey and ((collapsed and T.ICON_EXPAND or T.ICON_COLLAPSE) .. " ") or ""
    local hint = (secKey and collapsed and #list > 0) and "  |cff707c90· click to expand|r" or ""
    local hdrIdx = #lines + 1
    lines[hdrIdx] = {
        kind = "header",
        left = string.format("%s|cff33f29e%s|r  |cff8a909e(%d)|r%s", arrow, title, #list, hint),
        mid = "",
        right = "",
        click = secKey and function()
            collapsedSections[secKey] = not collapsed
            UI.Update()
        end or nil,
        tip = secKey and ("Click to " .. (collapsed and "expand" or "collapse") .. " " .. title .. ".") or nil,
    }
    if not collapsed then
        if #list == 0 then addLine("note", "|cff8a909e" .. empty .. "|r") end
        for i = 1, #list do render(list[i]) end
    end
    addLine("gap")
end

---------------------------------------------------------------------------
-- Profession tab
---------------------------------------------------------------------------
local function withStat(e, mid)
    local sum = e and e.craftedItemId and C.ItemSummary and C.ItemSummary(e.craftedItemId)
    if not sum or sum == "" then return mid or "" end
    local tag = "|cff4de6c8" .. sum .. "|r"
    if mid and mid ~= "" then
        return tag .. " |cff646c7a·|r " .. mid
    end
    return tag
end

-- Every word of the search must appear somewhere (name, stats, source, zone, spec),
-- in any order: "tooled bracers" finds Tooled Leather Bracers.
local function searchWords(text)
    local words = {}
    for w in ((text or ""):lower()):gmatch("%S+") do words[#words + 1] = w end
    return words
end

local function matchesWords(hay, words)
    for _, w in ipairs(words) do
        if not hay:find(w, 1, true) then return false end
    end
    return true
end

-- All Recipes view options: which recipes to show and how to order them.
local SHOW_MODES = { "all", "unlearned", "known" }
local SHOW_LABEL = { all = "Show: All", unlearned = "Show: Not learned", known = "Show: Known" }
local SORT_MODES = { "skill", "name" }
local SORT_LABEL = { skill = "Sort: Skill", name = "Sort: Name" }

local function nextMode(list, cur)
    for i, m in ipairs(list) do
        if m == cur then return list[i % #list + 1] end
    end
    return list[1]
end

local function allShow() return FP.db.craftAllShow or "all" end
local function allSort() return FP.db.craftAllSort or "skill" end

-- Skill order, with recipes whose skill level is unknown (0) at the end.
local function bySkill(a, b)
    local ra, rb = (a.req or 0) > 0 and a.req or math.huge, (b.req or 0) > 0 and b.req or math.huge
    if ra ~= rb then return ra < rb end
    return a.name < b.name
end

-- "[165] " in front of a recipe: the skill it needs ("[?]" when the data has none).
local function levelTag(e)
    return string.format("|cff8a909e[%s]|r ", (e.req or 0) > 0 and tostring(e.req) or "?")
end

local function searchResults(prof, text)
    local lib = C.Lib()
    local out = {}
    local words = searchWords(text)
    for id, r in pairs(lib and lib:GetRecipes(prof.id) or {}) do
        local hidden = lib.IsHiddenRecipe and lib:IsHiddenRecipe(id)
        if not hidden and C.Craftable(r) and r.name then
            local sum = r.craftedItemId and C.ItemSummary and C.ItemSummary(r.craftedItemId) or ""
            local raid = C.RaidWords({ id = id, reagents = r.reagents })
            if matchesWords((r.name .. " " .. sum .. " " .. raid):lower(), words) then
                local e = entryFor(prof, id, r)
                if e then out[#out + 1] = e end
            end
        end
    end
    table.sort(out, bySkill)
    return out
end

local COLOR_RANK = { orange = 1, yellow = 2, green = 3, unknown = 4, gray = 5, red = 6 }

-- Every recipe you know, gray ones included, optionally filtered by name.
local function buildKnown(prof, text)
    local lib = C.Lib()
    local bags, bank = C.Inventory()
    local list = {}
    local words = searchWords(text)
    for id, r in pairs(lib:GetRecipes(prof.id) or {}) do
        local hidden = lib.IsHiddenRecipe and lib:IsHiddenRecipe(id)
        if not hidden and C.Craftable(r) and C.IsLearned(prof.id, id)
                and (#words == 0 or (r.name and matchesWords(r.name:lower(), words))) then
            local e = entryFor(prof, id, r)
            if e then
                e.crafts = C.MaxCrafts(r.reagents, bags, bank)
                list[#list + 1] = e
            end
        end
    end
    table.sort(list, function(a, b)
        if COLOR_RANK[a.color] ~= COLOR_RANK[b.color] then return COLOR_RANK[a.color] < COLOR_RANK[b.color] end
        return a.name < b.name
    end)
    if not C.HasScan(prof.id) then
        addLine("note", string.format("|cffffd200Open your %s window once so I can list every recipe you know.|r", prof.name))
    end
    local title = text ~= "" and ("Known recipes matching \"" .. text .. "\"") or "Known recipes"
    addSection(title, list, function(e)
        local mid
        if e.crafts > 0 then
            mid = string.format("Can make %d", e.crafts)
        else
            local parts = {}
            for rid, need in pairs(e.reagents or {}) do
                local have = (bags[rid] or 0) + (bank[rid] or 0)
                if have < need then parts[#parts + 1] = string.format("%d %s", need - have, itemName(rid)) end
            end
            mid = "|cff9d9d9dNeed " .. table.concat(parts, ", ") .. "|r"
        end
        addLine("known", colored(e), mid, e.chance > 0 and pct(e.chance) or "", e, plus(e))
    end, "No known recipes found.")
end

-- Complete recipe catalog for a profession: every recipe & where to get it.
local function buildAllRecipes(prof, text)
    local lib = C.Lib()
    local list = {}
    local needle = (text or ""):lower()
    local words = searchWords(needle)
    local show = allShow()
    local knownN, totalN = 0, 0
    for id, r in pairs(lib and lib:GetRecipes(prof.id) or {}) do
        local hidden = lib.IsHiddenRecipe and lib:IsHiddenRecipe(id)
        if not hidden and r.name then
            local e = C.Craftable(r) and entryFor(prof, id, r) or nil
            if not e then
                -- A Forever recipe the data knows only by name (no level, reagents or item):
                -- still listed so a search finds it, shown as "[?]" with no craft goal button.
                e = { id = id, prof = prof.id, name = r.name, req = 0, color = "unknown", chance = 0,
                      skillUps = 1, learned = C.IsLearned(prof.id, id), nameOnly = true }
                e.sources = FP.RecipeSources(lib, id)
            end
            if e then
                totalN = totalN + 1
                if e.learned then knownN = knownN + 1 end
                local srcStr = sourceText(e, true)
                local spTag = e.spec and C.SpecName(e.spec)
                local sum = e.craftedItemId and C.ItemSummary and C.ItemSummary(e.craftedItemId) or ""
                local hay = (e.name .. " " .. srcStr .. " " .. (spTag or "") .. " " .. sum .. " " .. C.RaidWords(e)):lower()
                local wanted = show == "all" or (show == "known") == (e.learned and true or false)
                if wanted and matchesWords(hay, words) then
                    e._srcStr = withStat(e, srcStr)
                    e._spTag = spTag
                    list[#list + 1] = e
                end
            end
        end
    end
    if allSort() == "name" then
        table.sort(list, function(a, b) return a.name < b.name end)
    else
        table.sort(list, bySkill)
    end
    addLine("note", string.format("%s catalog: |cff33f29e%d|r known / |cffffffff%d|r total.  |cff808080[n] is the skill a recipe needs. Search any words: name, stat, source or zone.|r",
        prof.name, knownN, totalN))
    addLine("gap")
    local bySet = (FP.db.craftGroupBySet ~= false)
    if bySet and C.GroupRecipesBySet and #list > 0 then
        local groups = C.GroupRecipesBySet(prof.id, list)
        for _, g in ipairs(groups) do
            local secTitle = string.format("%s  |cff8a909e(%d/%d known)|r", g.name, g.known, #g.items)
            addSection(secTitle, g.items, function(e)
                local sp = e._spTag and (" |cffb894ff[" .. e._spTag .. "]|r") or ""
                local right = e.learned and "|cff33f29eKnown|r" or ""
                addLine("all", levelTag(e) .. colored(e) .. sp, e._srcStr, right, e, not e.nameOnly and plus(e) or nil)
            end, "", "allset:" .. prof.id .. ":" .. g.name, false)
        end
    else
        local title = needle ~= "" and ("Recipes matching \"" .. text .. "\"")
            or (show == "unlearned" and (prof.name .. " recipes you don't know"))
            or (show == "known" and (prof.name .. " recipes you know"))
            or ("All " .. prof.name .. " recipes")
        addSection(title, list, function(e)
            local sp = e._spTag and (" |cffb894ff[" .. e._spTag .. "]|r") or ""
            local right = e.learned and "|cff33f29eKnown|r" or ""
            addLine("all", levelTag(e) .. colored(e) .. sp, e._srcStr, right, e, not e.nameOnly and plus(e) or nil)
        end, "No recipes match your filter.")
    end
end

-- Dedicated Specializations view (Leatherworking, Blacksmithing, Engineering):
-- shows each specialization's unlock requirements, trainer location, live item counts,
-- and every specialization-exclusive recipe + where to get it.
local function buildSpecs(prof, text)
    local specs = C.Specializations and C.Specializations(prof) or {}
    if #specs == 0 then
        addLine("note", prof.name .. " does not have Classic specializations.")
        return
    end
    local lib = C.Lib()
    local needle = (text or ""):lower()

    local activeNames = {}
    for _, st in ipairs(specs) do
        if st.known then activeNames[#activeNames + 1] = st.spec.name end
    end
    if #activeNames > 0 then
        addLine("note", "Your specialization: |cff33f29e" .. table.concat(activeNames, ", ") .. "|r  |cff808080Click any trainer/vendor row for a TomTom arrow; + sets a craft goal.|r")
    else
        addLine("note", "No specialization learned yet.  |cff808080Click any specialization trainer row for a TomTom arrow; + sets a craft goal.|r")
    end
    addLine("gap")

    -- Group LibProfessionDB recipes by requiredSpec (plus Gnomish/Goblin named Engineering recipes).
    local bySpec = {}
    for id, r in pairs(lib and lib:GetRecipes(prof.id) or {}) do
        local hidden = lib.IsHiddenRecipe and lib:IsHiddenRecipe(id)
        if not hidden and C.Craftable(r) and r.name then
            local sid = r.requiredSpec
            if not sid and prof.id == 202 then
                if r.name:find("^Gnomish ") then sid = 20219
                elseif r.name:find("^Goblin ") then sid = 20222 end
            end
            if sid then
                local e = entryFor(prof, id, r)
                if e then
                    local srcStr = sourceText(e, true)
                    local sum = e.craftedItemId and C.ItemSummary and C.ItemSummary(e.craftedItemId) or ""
                    local hay = (e.name .. " " .. srcStr .. " " .. (C.SpecName(sid) or "") .. " " .. sum):lower()
                    if matchesWords(hay, searchWords(needle)) then
                        e._srcStr = withStat(e, srcStr)
                        bySpec[sid] = bySpec[sid] or {}
                        bySpec[sid][#bySpec[sid] + 1] = e
                    end
                end
            end
        end
    end

    for _, st in ipairs(specs) do
        local sp = st.spec
        local list = bySpec[sp.spellID] or {}
        table.sort(list, function(a, b)
            if a.req ~= b.req then return a.req < b.req end
            return a.name < b.name
        end)
        local badge = st.known and " |cff33f29e[YOUR SPEC]|r" or string.format(" |cff8a909e(Skill %d · Lvl %d)|r", sp.reqSkill, sp.reqLevel)
        addLine("header", string.format("|cff33f29e%s|r%s  |cff8a909e(%d recipes)|r", sp.name, badge, #list))

        -- Unlock quest & requirements row (clickable for TomTom arrow to the specialization master!)
        local loc = st.loc
        local reqParts = {}
        for _, it in ipairs(st.items) do
            local col = it.ok and "|cff33f29e" or "|cffffd240"
            reqParts[#reqParts + 1] = string.format("%s%s %d/%d|r", col, it.name, it.have, it.need)
        end
        local reqLine = st.known and "|cff33f29eSpecialization learned!|r |cff8a909e" .. sp.summary .. "|r"
            or ("|cff8a909eNeeds:|r " .. table.concat(reqParts, ", "))
        local who = loc and (loc.npc .. " |cff6bb0ff(" .. loc.zone .. ")|r") or ""
        local tipLines = {
            "|cffffffff" .. sp.name .. "|r" .. (st.known and " |cff33f29e(Learned)|r" or ""),
            string.format("Requires: %s %d (%s), Character level %d (%s)",
                prof.name, sp.reqSkill, st.skillOk and "|cff33f29eOK|r" or "|cffff6b6bneed more|r",
                sp.reqLevel, st.levelOk and "|cff33f29eOK|r" or "|cffff6b6bneed more|r"),
        }
        if sp.parentSpec then
            local psp = C.SpecInfo(sp.parentSpec)
            tipLines[#tipLines + 1] = "Prerequisite spec: " .. (psp and psp.name or "Weaponsmith") .. (st.parentOk and " |cff33f29e(OK)|r" or " |cffff6b6b(needed first)|r")
        end
        if loc then
            tipLines[#tipLines + 1] = string.format("Trainer / Quest: |cffffffff%s|r — %s (%.1f, %.1f) · Quest %d",
                loc.npc, loc.zone, loc.x or 0, loc.y or 0, loc.quest or 0)
        end
        if #st.items > 0 then
            tipLines[#tipLines + 1] = " "
            tipLines[#tipLines + 1] = "|cffffd240Quest items needed (bags + bank):|r"
            for _, it in ipairs(st.items) do
                tipLines[#tipLines + 1] = string.format("  %s %s (%d/%d)", it.ok and "|cff33f29e[OK]|r" or "|cffff6b6b[Need]|r", it.name, it.have, it.need)
            end
        end
        tipLines[#tipLines + 1] = " "
        tipLines[#tipLines + 1] = "|cff33f29eHighlights:|r " .. sp.summary
        if sp.note then tipLines[#tipLines + 1] = "|cffffd240Note:|r " .. sp.note end
        if loc and loc.area and loc.x and loc.y then
            tipLines[#tipLines + 1] = "|cff8a909eClick row: set TomTom arrow to " .. loc.npc .. ".|r"
        end
        local locRef = loc
        local spName = sp.name
        lines[#lines + 1] = {
            kind = "spec_req",
            left = who ~= "" and ("|cffffd240Trainer:|r " .. who) or "|cffffd240Unlock requirements|r",
            mid = reqLine,
            right = st.known and "|cff33f29eACTIVE|r" or (st.skillOk and st.levelOk and st.parentOk and "|cff33f29eREADY|r" or ("|cff8a909e" .. sp.reqSkill .. "|r")),
            tip = table.concat(tipLines, "\n"),
            click = (locRef and locRef.area and locRef.x and locRef.y) and function()
                C.WaypointTo(spName, locRef.npc, locRef.area, locRef.x, locRef.y, locRef.zone)
            end or nil,
        }

        if #list == 0 then
            addLine("note", "|cff8a909e  No specialization recipes match your filter.|r")
        else
            for _, e in ipairs(list) do
                local right = e.learned and "|cff33f29eKnown|r" or ""
                addLine("spec", "  " .. levelTag(e) .. colored(e), e._srcStr, right, e, plus(e))
            end
        end
        addLine("gap")
    end
end

-- Profit view: every recipe you know, priced from your last AH scan (FP.Profit).
local function qualityName(itemID, fallback)
    local nameStr, _, q = GetItemInfo(itemID)
    nameStr = nameStr or fallback or ("item " .. itemID)
    local qc = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if qc and qc.hex then return qc.hex .. nameStr .. "|r" end
    return nameStr
end

local expandedRecipe
local function materialRows(e)
    if #e.reagents == 0 then return end
    local parent = lines[#lines]
    local open = expandedRecipe == e.id
    parent.materialButton = true
    parent.craft = {
        text = open and "Hide" or "Mats",
        tip = "Material prices\nCompare each ingredient with earlier daily lows from the past 14 days. Click an ingredient for its Market chart.",
        fn = function()
            if open then expandedRecipe = nil else expandedRecipe = e.id end
            GameTooltip:Hide()
            UI.Update()
        end,
    }
    if not open then return end

    local P = FP.Profit
    local rows, delta = P.MaterialPrices(e)
    local summary = "Need more price history to compare the total."
    if delta == 0 then
        summary = "The total cost is unchanged."
    elseif delta then
        summary = "One craft costs " .. P.Gold(math.abs(delta)) .. (delta > 0 and " more" or " less") .. " than usual."
    end
    addLine("note", "|cff8fd8ff    " .. summary .. "|r  Unit prices vs earlier 14-day lows. Totals on the right use the cheaper source.")
    for _, mat in ipairs(rows) do
        local id = mat.id
        lines[#lines+1] = {
            kind = "material", left = "    " .. mat.need .. "x " .. mat.name,
            mid = mat.detail, right = mat.cost, itemTip = id,
            tip = mat.history and "Click for the Market chart. Change is measured against the median of earlier daily lows in the last 14 days."
                or "Scan the Auction House to record prices for this material.",
            click = mat.history and function() FP.MarketUI.Show(id) end or nil,
        }
    end
    addLine("gap")
end

local function buildProfit(prof, text)
    local P = FP.Profit
    local list, any = P.ForProfession(prof.id)
    if not any then
        addLine("note", "|cffffd200Open your " .. prof.name .. " window once so EZGG can read your recipes.|r")
        addLine("note", "|cffc4c9d2EZGG saves them every time the window opens; no other addon is needed.|r")
        return
    end
    if not P.HasPrices() then
        addLine("note", "|cffffd200No Auction House prices yet: open the AH and press Scan AH in the Market window.|r")
    end
    addLine("note", string.format("|cffffd200Prices from the %s|r |cffc4c9d2(switch in the Market window). Profit = sale price after the %d%% cut,|r",
        P.HouseName(), math.floor(P.Cut() * 100 + 0.5)))
    addLine("note", "|cffc4c9d2minus materials at the cheaper of the AH or a vendor.|r")
    addLine("note", "|cffc4c9d2Click Mats to compare ingredient prices. Hover a recipe to compare crafting with selling the materials.|r")
    addLine("gap")

    local needle = (text or ""):lower()
    local groups = { profit = {}, loss = {}, unpriced = {} }
    for _, e in ipairs(list) do
        local hay = (e.name or P.ItemName(e.itemID)):lower()
        if needle == "" or hay:find(needle, 1, true) then
            table.insert(groups[P.Group(e)], e)
        end
    end

    local function row(e)
        local left = qualityName(e.itemID, e.name)
        if e.yield > 1 then left = left .. string.format(" |cffc4c9d2x%s|r", (e.yield % 1 == 0) and tostring(e.yield) or string.format("%.1f", e.yield)) end
        lines[#lines + 1] = {
            kind = "profit", left = left, mid = P.RowText(e),
            right = e.profit and P.FormatSigned(e.profit) or "|cffc4c9d2?|r",
            itemTip = e.itemID, tip = P.TipBody(e),
            -- "+" queues it right here, so there's no hunting for it in My Recipes.
            action = plus({ id = e.id, prof = prof.id, name = e.name or P.ItemName(e.itemID) }),
            click = function()
                if IsShiftKeyDown() then
                    local link = select(2, GetItemInfo(e.itemID))
                    if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
                elseif FP.MarketUI and FP.MarketUI.Show then
                    FP.MarketUI.Show(e.itemID)
                end
            end,
        }
        materialRows(e)
    end
    local key = "profit:" .. prof.id .. ":"
    addSection("Money makers", groups.profit, row,
        needle ~= "" and "No profitable recipes match." or "Nothing you know makes a profit at the prices EZGG has seen.",
        key .. "win", false)

    -- Recipes you don't know yet that would make money: where to learn them and the payback.
    -- Split by whether your skill is high enough yet; each list is ranked by profit.
    local learnable, later, oldPrices = {}, {}, 0
    for _, e in ipairs(P.Learnable(prof)) do
        local hay = (e.name or P.ItemName(e.itemID)):lower()
        if needle == "" or hay:find(needle, 1, true) then
            if e.stale then oldPrices = oldPrices + 1 end
            local into = e.needsSkill and later or learnable
            into[#into + 1] = e
        end
    end
    local function learnRow(e)
        local left = qualityName(e.itemID, e.name)
        if e.yield > 1 then left = left .. string.format(" |cffc4c9d2x%s|r", (e.yield % 1 == 0) and tostring(e.yield) or string.format("%.1f", e.yield)) end
        lines[#lines + 1] = {
            kind = "profit", left = left, mid = P.LearnText(e) .. " |cff646c7a·|r " .. P.RowText(e),
            right = P.FormatSigned(e.profit),
            itemTip = e.itemID, tip = P.LearnTip(e) .. P.TipBody(e)
                .. "\nCtrl-click: arrow to where you learn it (when EZGG knows the spot)",
            click = function()
                local L = e.learn
                if IsShiftKeyDown() then
                    local link = select(2, GetItemInfo(L.itemID or e.itemID))
                    if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
                elseif IsControlKeyDown() then
                    local who, zn, areaID, x, y = P.LearnSpot(L)
                    if areaID then
                        C.WaypointTo(e.name, who, areaID, x, y, zn)
                    elseif who and zn then
                        FP:Print(who .. " is in " .. zn .. ". There's no exact spot on record.")
                    else
                        FP:Print("EZGG doesn't know where " .. (who or "this recipe's source") .. " is yet.")
                    end
                elseif FP.MarketUI and FP.MarketUI.Show then
                    -- The recipe item's prices when it's bought, else the crafted item's.
                    FP.MarketUI.Show((L.how == "ah" and L.itemID) or e.itemID)
                end
            end,
        }
        materialRows(e)
    end
    if oldPrices > 0 then
        addLine("note", "|cffffb84dOld prices|r  Over a week old. A new scan only updates listed items. Hover to see price ages.")
    end
    addSection("Recipes you could learn now", learnable, learnRow,
        needle ~= "" and "No learnable money makers match." or
        (#later > 0 and "Nothing you can learn at your skill makes a profit yet. See the next list."
            or "No qualifying estimates. Check Recipe Costs for missing prices or use Scan AH at the auction house."),
        key .. "learn", false)
    if #later > 0 then
        addSection("Recipes you could learn with a little more skill",
            later, learnRow, "", key .. "later", false)
    end
    addSection("Break even or a loss", groups.loss, row, "None.", key .. "loss", true)
    addSection("Missing prices", groups.unpriced, row,
        "Every recipe has prices.", key .. "unpriced", true)
    if #groups.unpriced > 0 then
        addLine("note", "|cffc4c9d2Missing prices fill in as you scan the AH and visit vendors that sell the materials.|r")
    end
end

local function buildProfession(plan)
    lines = {}
    local prof = plan.prof
    if (FP.db.craftView == "profit") and FP.Profit then
        local text = search and search:GetText() or ""
        buildProfit(prof, text:len() >= 2 and text or "")
        return
    end
    if not C.Lib() then
        addLine("note", "|cffff4040The recipe database isn't available.|r")
        addLine("note", "|cffffd200" .. C.LibProblem() .. "|r")
        return
    end
    for _, e in ipairs(plan.ready) do e.prof = prof.id end
    for _, e in ipairs(plan.missing) do e.prof = prof.id end
    for _, e in ipairs(plan.learn) do e.prof = prof.id end

    local text = search and search:GetText() or ""
    local view = FP.db.craftView or "plan"
    if view == "known" then view = "plan" end
    if view == "specs" and C.SPECS and C.SPECS[prof.id] then
        buildSpecs(prof, text:len() >= 2 and text or "")
        return
    elseif view == "raid" and C.HasTierRecipes(prof.id) then
        UI.BuildRaid(prof, text:len() >= 2 and text or "")
        return
    elseif view == "all" then
        buildAllRecipes(prof, text:len() >= 2 and text or "")
        return
    end
    if text:len() >= 2 then
        local found = searchResults(prof, text)
        addSection("Recipes matching \"" .. text .. "\"", found, function(e)
            local sp = e.spec and C.SpecName(e.spec)
            local spTag = sp and (" |cffb894ff[" .. sp .. "]|r") or ""
            local status = e.learned and "|cff33f29eKnown|r" or sourceText(e, true)
            addLine("search", colored(e) .. spTag, withStat(e, status), e.chance > 0 and pct(e.chance) or ("|cff8a909e" .. e.req .. "|r"), e, plus(e))
        end, "No recipe with that name or stat.")
        return
    end

    if not plan.scanned then
        local pid = prof.id
        lines[#lines + 1] = {
            kind = "note",
            left = string.format("|cffffd200Open %s once from your spellbook so EZGG can read every recipe you know.|r", prof.name),
            mid = "",
            right = "",
            tip = "EZGG reads your recipes each time the " .. prof.name .. " window opens.",
            click = function() C.AskToOpen(pid, " once so EZGG can read your recipes") end,
        }
    end
    local bankNote = (FP.db.bank and FP.db.bank.all) and "" or "  |cff808080(visit a banker to count your bank too)|r"
    addLine("note", string.format("Skill %d / %d.  About |cff33ff99%d|r skill points from what you have.%s",
        prof.skill, prof.maxSkill, math.floor(plan.points + 0.5), bankNote))
    addLine("note", "|cff808080Click any section header to collapse/expand · + sets a craft goal · Search finds any recipe.|r")
    addLine("gap")

    -- Profession Cooldowns (e.g. Salt Shaker at LW 250, Mooncloth at Tailoring 250, Transmutes at Alchemy 275)
    local cds = C.ProfessionCooldowns and C.ProfessionCooldowns(prof) or {}
    if #cds > 0 then
        addSection("Profession cooldowns", cds, function(st)
            local cd = st.cd
            local icon = (C_Item and C_Item.GetItemIconByID and cd.outItem and C_Item.GetItemIconByID(cd.outItem))
                or (GetItemIcon and cd.outItem and GetItemIcon(cd.outItem))
            local iconTag = icon and ("|T" .. icon .. ":14:14:0:0:64:64:5:59:5:59|t ") or ""
            local left = iconTag .. "|cffffffff" .. cd.name .. "|r"
            local mid, right
            if not st.unlocked then
                local prep = #st.prepMissing > 0
                    and (" · |cff9aa4b4Prep: " .. table.concat(st.prepMissing, ", ") .. "|r")
                    or " · |cff33f29ePrep ready!|r"
                mid = string.format("|cffffd240Unlocks at %d (%d pts)|r%s", cd.req, st.pointsLeft, prep)
                right = "|cff8a909e" .. cd.cdLabel .. "|r"
            elseif st.remaining > 0 then
                local prep = #st.prepMissing > 0
                    and (" · |cff9aa4b4Need: " .. table.concat(st.prepMissing, ", ") .. "|r")
                    or " · |cff7c8594mats ready|r"
                mid = "|cff8a909eOn cooldown|r" .. prep
                right = "|cffffd240" .. C.FormatCD(st.remaining) .. "|r"
            elseif st.canCraftNow then
                mid = "|cff33f29eREADY NOW!|r |cff9aa4b4" .. (cd.toolID and ("Use " .. cd.toolName .. " in bags") or "Click to open profession") .. "|r"
                right = "|cff33f29eREADY|r"
            else
                mid = "|cffffd240READY — need:|r " .. table.concat(st.prepMissing, ", ")
                right = "|cffffd240PREP|r"
            end
            local pinned = C.IsTrackedCooldown(cd.key)
            local cdKey = cd.key
            local stRef = st
            lines[#lines + 1] = {
                kind = "cooldown",
                left = left,
                mid = mid,
                right = right,
                itemTip = cd.outItem,
                tip = "\n" .. C.CooldownTipBody(st) .. "\n\n|cffbcc3cf*: pin/unpin on HUD tracker|r",
                click = function() C.AskToOpen(stRef.cd.profID, " to craft " .. (stRef.cd.name or "it")) end,
                action = {
                    text = pinned and "*" or "P",
                    active = pinned,
                    fn = function() C.SetTrackedCooldown(cdKey, not C.IsTrackedCooldown(cdKey)) end,
                },
            }
        end, "")
    end

    addSection("Ready to craft", plan.ready, function(e)
        local bank = e.crafts > e.fromBags and string.format(" |cff9d9d9d(%d need bank mats)|r", e.crafts - e.fromBags) or ""
        addLine("ready", colored(e), withStat(e, string.format("Can make %d%s", e.crafts, bank)), pct(e.chance), e, plus(e))
    end, "Nothing that gives skill-ups can be made from your bags and bank.", "ready:" .. prof.id)

    addSection("Skill-ups missing materials", plan.missing, function(e)
        local parts = {}
        for _, m in ipairs(e.missing) do
            local tag = m.source and (" " .. (REAGENT_TAG[m.source] or ("|cff8a909e" .. m.source .. "|r"))) or ""
            parts[#parts + 1] = string.format("%d %s%s", m.need - m.have, itemName(m.id), tag)
        end
        addLine("missing", colored(e), withStat(e, "|cff8a909eNeed|r " .. table.concat(parts, ", ")), pct(e.chance), e, plus(e))
    end, "No orange or yellow recipes are waiting on materials.", "missing:" .. prof.id)

    -- All other known recipes (green/gray or already known outside the skill-up lists above).
    -- Expanded by default so Cooking & utility recipes are immediately visible & skimmable!
    local shownKnown = {}
    for _, e in ipairs(plan.ready) do shownKnown[e.id] = true end
    for _, e in ipairs(plan.missing) do shownKnown[e.id] = true end
    local bags, bank = C.Inventory()
    local otherKnown = {}
    local lib = C.Lib()
    for id, r in pairs(lib and lib:GetRecipes(prof.id) or {}) do
        local hidden = lib.IsHiddenRecipe and lib:IsHiddenRecipe(id)
        if not hidden and not shownKnown[id] and C.Craftable(r) and C.IsLearned(prof.id, id) then
            local e = entryFor(prof, id, r)
            if e then
                e.crafts = C.MaxCrafts(r.reagents, bags, bank)
                otherKnown[#otherKnown + 1] = e
            end
        end
    end
    table.sort(otherKnown, function(a, b)
        if (a.crafts > 0) ~= (b.crafts > 0) then return a.crafts > 0 end
        if COLOR_RANK[a.color] ~= COLOR_RANK[b.color] then return COLOR_RANK[a.color] < COLOR_RANK[b.color] end
        return a.name < b.name
    end)
    if #otherKnown > 0 then
        local function renderKnownRow(e)
            local mid
            if e.crafts > 0 then
                mid = string.format("|cff33f29ecan make %d|r", e.crafts)
            else
                local parts = {}
                for rid, need in pairs(e.reagents or {}) do
                    local have = (bags[rid] or 0) + (bank[rid] or 0)
                    if have < need then parts[#parts + 1] = string.format("%d %s", need - have, itemName(rid)) end
                end
                mid = "|cff8a909eNeed|r " .. table.concat(parts, ", ")
            end
            addLine("known", colored(e), withStat(e, mid), e.chance > 0 and pct(e.chance) or "", e, plus(e))
        end
        if FP.db.craftGroupBySet ~= false and C.GroupRecipesBySet then
            local groups = C.GroupRecipesBySet(prof.id, otherKnown)
            for _, g in ipairs(groups) do
                addSection(g.name .. " |cff8a909e(known)|r", g.items, renderKnownRow, "",
                    "knownset:" .. prof.id .. ":" .. g.name, false)
            end
        else
            addSection("Known recipes (green & gray)", otherKnown, renderKnownRow, "", "otherKnown:" .. prof.id, false)
        end
    end

    addSection("Learn next", plan.learn, function(e)
        local right = e.soon and ("At " .. e.req) or pct(e.chance)
        addLine("learn", colored(e), withStat(e, sourceText(e, true)), right, e, plus(e))
    end, "No unlearned recipes give skill-ups at your level.", "learn:" .. prof.id)
end

---------------------------------------------------------------------------
-- Raid Tier 1 view: the crafted tier pieces by class and spec, then other raid crafts
---------------------------------------------------------------------------
local TIER_STATE = { open = "|cff6bb0ffCan learn|r", pick = "|cffffd240If picked|r", locked = "|cffff8040Locked|r" }

-- "Slots you can learn" and what opens the next one.
local function addTierSlots(unlocks)
    local open, pick, locked, step = {}, {}, {}, nil
    for _, slot in ipairs({ "Legs", "Hands", "Shoulders", "Feet" }) do
        local s = unlocks.slots[slot]
        local list = s.state == "open" and open or s.state == "pick" and pick or locked
        list[#list + 1] = slot
        step = step or s.step
    end
    local text = "|cff8a909eSlots you can learn:|r " .. (#open > 0 and "|cff33f29e" .. table.concat(open, ", ") .. "|r" or "none yet")
    if #pick > 0 then text = text .. " |cff8a909eand the one you picked of|r |cffffd240" .. table.concat(pick, ", ") .. "|r" end
    if #locked > 0 then text = text .. "   |cff8a909eLocked:|r |cffff8040" .. table.concat(locked, ", ") .. "|r" end
    local tip = "Legs come first. After that, each quest from Aisarra Nightmeadow opens one more slot of your choice, and the slots you skip stay locked until the next quest:"
    for i, st in ipairs(C.TIER_STEPS) do
        tip = tip .. string.format("\n%s (%s): %s", st.name, st.repName,
            i == 1 and "legs" or i == 2 and "pick hands, shoulders or feet" or i == 3 and "pick one of the two left" or "the last slot")
    end
    lines[#lines + 1] = { kind = "note", left = text, mid = "", right = "", tip = tip }
    if step then
        local names = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }
        local have = unlocks.standing and names[unlocks.standing]
        lines[#lines + 1] = { kind = "note", mid = "", right = "", tip = tip,
            left = string.format("|cff8a909eNext slot:|r %s |cff8a909e(%s with Guardians of Hyjal%s)|r",
                step.name, step.repName, have and ", you're " .. have or "") }
    end
end

function UI.BuildRaid(prof, text)
    local lib = C.Lib()
    local words = searchWords(text)
    local list, known, total = {}, 0, 0
    for id, r in pairs(lib:GetRecipes(prof.id) or {}) do
        local hidden = lib.IsHiddenRecipe and lib:IsHiddenRecipe(id)
        local tier = C.TierInfo(id)
        if not hidden and r.name and C.Craftable(r) and (tier or C.IsRaidCraft({ id = id, reagents = r.reagents })) then
            local e = entryFor(prof, id, r)
            if e then
                if tier then
                    total = total + 1
                    if e.learned then known = known + 1 end
                end
                local src = sourceText(e, true)
                local sum = e.craftedItemId and C.ItemSummary and C.ItemSummary(e.craftedItemId) or ""
                if matchesWords((e.name .. " " .. src .. " " .. sum .. " " .. C.RaidWords(e)):lower(), words) then
                    e._mid = (tier and ("|cffffd240" .. tier.slot .. "|r |cff646c7a·|r ") or "") .. withStat(e, src)
                    list[#list + 1] = e
                end
            end
        end
    end
    local bags, bank = C.Inventory()
    local have = (bags[C.TIER_ESSENCE] or 0) + (bank[C.TIER_ESSENCE] or 0)
    addLine("note", string.format("Crafted Raid Tier 1 for %s: |cff33f29e%d|r known / |cffffffff%d|r total.  You have |cffffffff%d|r %s.",
        prof.name, known, total, have, (itemName(C.TIER_ESSENCE):gsub("^item %d+$", "Malleable Essence of Nature"))))
    local zone, areaID, x, y = C.NpcLocation(C.TIER_VENDOR)
    lines[#lines + 1] = {
        kind = "note", mid = "", right = "",
        left = "|cff8a909ePatterns:|r Aisarra Nightmeadow |cff6bb0ff(" .. zone .. ")|r|cff8a909e, 8 essence for legs and 6 for the rest. Click for a map arrow.|r",
        tip = "Click to set a map arrow to Aisarra Nightmeadow in " .. zone .. ".",
        click = function() C.WaypointTo("Raid Tier 1 patterns", "Aisarra Nightmeadow", areaID, x, y, zone) end,
    }
    local unlocks = C.TierUnlocks()
    addTierSlots(unlocks)
    addLine("gap")
    if #list == 0 then
        addLine("note", "|cff8a909eNo raid recipes match your filter.|r")
        return
    end
    for _, g in ipairs(C.GroupRecipesBySet(prof.id, list)) do
        addSection(string.format("%s  |cff8a909e(%d/%d known)|r", g.name, g.known, #g.items), g.items, function(e)
            local tier = C.TierInfo(e.id)
            local right = e.learned and "|cff33f29eKnown|r" or (tier and TIER_STATE[unlocks.slots[tier.slot].state]) or ""
            addLine("all", levelTag(e) .. colored(e), e._mid, right, e, plus(e))
        end, "", "raid:" .. prof.id .. ":" .. g.name, false)
    end
end

---------------------------------------------------------------------------
-- Goals tab
---------------------------------------------------------------------------
local function profByID()
    local out = {}
    for _, p in ipairs(C.Professions()) do out[p.id] = p end
    return out
end

-- The Craft button for a recipe that needs `crafts` more casts.
local function craftButton(profID, recipeID, crafts, name)
    local G = FP.Goals
    if not C.IsLearned(profID, recipeID) or crafts <= 0 then return nil end
    local can, _, inBank = G.CraftCount(profID, recipeID, crafts)
    local tip
    if can > 0 then
        tip = string.format("Craft %d %s (%s).\n|cffc4c9d2If the profession isn't open, the first click opens it.|r",
            can, name, can < crafts and string.format("all your bags allow, %d needed", crafts) or "all that's needed")
    else
        tip = "Not enough materials in your bags." .. (inBank and "\n|cffc4c9d2Some are in your bank.|r" or "")
    end
    return { text = can > 0 and ("Craft " .. can) or "Craft", enabled = can > 0, tip = tip, can = can, want = crafts,
             prof = can > 0 and profID or nil, name = name,
             fn = function() G.CraftNow(profID, recipeID, crafts, name) end }
end

local function buildGoals()
    lines = {}
    local G = FP.Goals
    local list = G.List()
    if #list == 0 then
        addLine("note", "|cffffd200Craft queue is empty.|r")
        addLine("note", "Pick a profession tab and press |cffffffff+|r on any recipe to add it to your craft queue.")
        addLine("note", "|cff808080You'll get a combined shopping list, an on-screen tracker, vendor Buy buttons, and a|r")
        addLine("note", "|cff8080801-click Auction House Shopping List drawer built right into EZGG.|r")
        return
    end
    local profs = profByID()
    addLine("header", string.format("|cffffd200Craft queue|r |cff808080(%d)|r", #list))
    for _, g in ipairs(list) do
        local prof = profs[g.prof] or { id = g.prof, skill = 0, name = FP.Profit.LookupName(g.prof) or "?" }
        local r = G.Recipe(g.prof, g.recipe)
        local e = r and entryFor(prof, g.recipe, r)
        if e then
            local status = prof.name .. (e.learned and "" or "  |cffff8040Not learned yet|r")
            if e.yield and e.yield > 1 then
                status = status .. string.format("  |cff9d9d9d%d crafts (makes %d)|r", math.ceil(g.qty / e.yield), e.yield)
            end
            addLine("goal", colored(e) .. " |cffffffffx" .. g.qty .. "|r", status, "", e,
                { text = "x", fn = function() G.Remove(g.recipe) end })
            local craft = craftButton(g.prof, g.recipe, G.GoalCrafts(g), e.name)
            lines[#lines].craft = craft
            if craft and craft.can > 0 and craft.can < craft.want then
                lines[#lines].mid = status .. string.format("  |cffff8040Bags: %d of %d|r", craft.can, craft.want)
            end
        end
    end
    addLine("gap")

    local mats = G.Shopping()
    local total, short = G.Summary(mats)
    addLine("header", string.format("|cffffd200Shopping list|r |cff808080(%d of %d materials still needed, bags + bank)|r", short, total))
    for _, l in ipairs(mats) do
        local icon = FP.Items.Icon(l.id)
        local name = (icon and ("|T" .. icon .. ":14|t ") or "") .. itemName(l.id)
        local mid, right, craft
        if l.craft > 0 then
            mid = string.format("|cff9d9d9dHave %d, make %d yourself|r", l.have, l.craft)
            right = ""
            local m = l.maker
            craft = m and craftButton(m.prof, m.recipe, math.ceil(l.craft / (m.yield or 1)), itemName(l.id))
            if not craft then right = "|cff9d9d9dCraft|r" end
            if craft and craft.can > 0 and craft.can < craft.want then
                mid = mid .. string.format("  |cffff8040Bags: %d of %d|r", craft.can, craft.want)
            end
        elseif l.short == 0 then
            mid = string.format("|cff33ff99Have %d / %d|r", l.need, l.need)
            right = "|cff33ff99Done|r"
        else
            local src = REAGENT_TAG[l.source] or REAGENT_TAG.drop
            local price = G.AHPrice(l.id)
            local ah = price and ("  |cff8a909eAH " .. FP.Money(price) .. "|r") or ""
            mid = string.format("Have %d / %d  %s%s", l.have, l.need, src, ah)
            right = "|cffff8040Need " .. l.short .. "|r"
        end
        if l.craft == 0 and l.fromBank > 0 then
            mid = string.format("|cff66bbff%d in bank|r  ", l.fromBank) .. mid
        end
        lines[#lines + 1] = { kind = "mat", left = name, mid = mid, right = right, mat = l, craft = craft }
        -- Leather you could make from the leather below it (never planned on its own).
        local c = l.convert
        if c then
            local from = itemName(c.from)
            local text, sub
            if c.canMake > 0 then
                text = string.format("|cff33ff99or make %d from your %s|r", math.min(c.canMake, l.short), from)
                sub = craftButton(c.prof, c.recipe, math.min(c.canMake, l.short), itemName(l.id))
            end
            if c.cheaper then
                local price = string.format("%s each vs %s on the AH", FP.Money(math.floor(c.convert)), FP.Money(c.buy))
                text = (text and (text .. "  ") or "") ..
                    string.format("|cffffd100cheaper from %d %s: %s|r", c.ratio, from, price)
            end
            lines[#lines + 1] = { kind = "conv", left = "      " .. text, mid = "", right = "", craft = sub }
        end
    end
    addLine("gap")
    addLine("note", "|cff808080Vendor items get Buy buttons on the vendor panel. Farm the rest or use the AH button.|r")
end

---------------------------------------------------------------------------
-- Writs tab: your Craftsman's Writs, then every order (searchable)
---------------------------------------------------------------------------
local PROF_SHORT = { [171] = "Alch", [164] = "BS", [185] = "Cook", [333] = "Ench", [202] = "Eng",
                     [165] = "LW", [197] = "Tail" }

local function tradeHeader()
    local T = FP.Trade
    local favor = T.Favor()
    addLine("header", "|cffffd200" .. T.StandingText() .. "|r" ..
        (favor and string.format("    |cff9d9d9dMerchant's Favor:|r |cffffffff%d|r", favor) or ""))
end

-- "Kzixx, Duskwood 82, 20", plus the distance when sorting by nearest.
local function customerText(w, here)
    local c = w.customers[1]
    if not c then return "|cff808080Customer not known yet|r" end
    local text = string.format("%s, %s %.0f, %.0f", c[1], FP.Trade.ZoneName(c[2]), c[3], c[4])
    if here then text = text .. "  |cff9d9d9d" .. FP.Trade.DistanceText(FP.Trade.Distance(here, c[2], c[3], c[4])) .. "|r" end
    return text
end

-- Yards to a writ's customer (nil: unknown or another continent), for sorting.
local function writDistance(w, here)
    local c = w.customers[1]
    return c and here and FP.Trade.Distance(here, c[2], c[3], c[4]) or nil
end

local function byDistance(da, db, a, b)
    if da and db then return da < db end
    if da or db then return da ~= nil end
    return a < b
end

-- The first orders on the Writs tab (nearest first when sorted that way) that you
-- don't hold and haven't delivered today: what "Search AH" looks for.
local shownOrders = {}

local function buildWrits(text)
    lines = {}
    shownOrders = {}
    local T = FP.Trade
    tradeHeader()
    local near = FP.db.writSort == "near"
    local here = near and T.Here() or nil
    if near and not here then
        addLine("note", "|cff808080Your position isn't available here (instances hide it), so orders are sorted by zone.|r")
    end
    addLine("gap")
    local named, sealed = T.HeldWrits()
    local held = {}
    for _, h in ipairs(named) do held[h.item] = true end
    if here then
        table.sort(named, function(a, b)
            return byDistance(writDistance(a.writ, here), writDistance(b.writ, here), a.writ.name, b.writ.name)
        end)
    end
    addLine("header", string.format("|cffffd200Your writs|r |cff808080(%d, click for a map arrow)|r", #named))
    if #named == 0 and #sealed == 0 then
        addLine("note", "|cff808080No Craftsman's Writs in your bags. Sealed writs drop in the world and sell on the AH;|r")
        addLine("note", "|cff808080hover one anywhere (AH, chat link) to see what it is.|r")
    end
    for _, h in ipairs(named) do
        local w = h.writ
        local s = T.NeedStatus(w)
        local right, craft = "", nil
        if T.DoneToday(w) then
            right = "|cffff6060Done today|r"
        elseif s.have >= s.n then
            right = "|cff33ff99Ready|r"
        elseif s.learned then
            craft = craftButton(w.prof, w.recipe, s.n - s.have, w.needName)
            if not craft then right = "|cffffd100Craft|r" end
        elseif s.bank >= s.n - s.have then
            right = "|cff66bbffIn bank|r"
        else
            right = "|cffff8040Buy|r"
        end
        lines[#lines + 1] = { kind = "writ",
            left = T.TIER_COLOR[w.tier] .. w.name .. "|r" .. (h.count > 1 and (" x" .. h.count) or ""),
            mid = customerText(w, here), right = right, craft = craft, itemTip = h.item,
            click = function() T.WaypointWrit(h.item) end }
    end
    for _, sw in ipairs(sealed) do
        addLine("note", string.format("%s x%d  |cff808080open it for a random %s order|r",
            FP.Items.Name(sw.item), sw.count, T.TIER_NAME[sw.tier] or "?"))
    end
    addLine("gap")

    -- Every order, for lookups (writs you could buy). Search filters by order, item,
    -- customer, zone or profession.
    text = text and text:lower() or ""
    for tier = 1, 3 do
        local list = {}
        for id, w in pairs(FP.TRADE.writs or {}) do
            if w.tier == tier then
                local c = w.customers[1]
                local zone = c and T.ZoneName(c[2]) or ""
                local hay = table.concat({ w.name, w.needName or "", c and c[1] or "", zone,
                                           T.PROF_NAME[w.prof] or "", T.TIER_NAME[w.tier] }, "|"):lower()
                if text == "" or hay:find(text, 1, true) then
                    list[#list + 1] = { id = id, w = w, zone = zone, dist = writDistance(w, here) }
                end
            end
        end
        table.sort(list, function(a, b)
            if here then return byDistance(a.dist, b.dist, a.zone .. a.w.name, b.zone .. b.w.name) end
            if a.zone ~= b.zone then return a.zone < b.zone end
            return a.w.name < b.w.name
        end)
        local title = string.format("%s orders, %d reputation", T.TIER_NAME[tier], T.TIER_REP[tier])
        addSection(title, list, function(x)
            local w = x.w
            local known = w.prof and w.recipe and C.IsLearned(w.prof, w.recipe)
            local done = T.DoneToday(w)
            lines[#lines + 1] = { kind = "order",
                left = T.TIER_COLOR[w.tier] .. w.name .. "|r" .. (w.n > 1 and (" |cffffffffx" .. w.n .. "|r") or ""),
                mid = customerText(w, here),
                right = done and "|cffff6060Done|r" or
                    ((known and "|cff33ff99" or "|cff9d9d9d") .. (PROF_SHORT[w.prof] or "") .. "|r"),
                itemTip = x.id,
                tip = (known and "You know this recipe. " or "") .. "Click: map arrow.  Shift-click: search the AH for it.",
                click = function()
                    if IsShiftKeyDown() then T.SearchAH({ x.id }) else T.WaypointWrit(x.id) end
                end }
            if not done and not held[x.id] then shownOrders[#shownOrders + 1] = { id = x.id, dist = x.dist, n = #shownOrders } end
        end, "No orders match.")
    end
    -- "Search AH" takes the 10 nearest (or first, by zone) of what's listed.
    if here then
        table.sort(shownOrders, function(a, b) return byDistance(a.dist, b.dist, a.n, b.n) end)
    end
    for i = #shownOrders, 11, -1 do shownOrders[i] = nil end
    addLine("note", "|cff808080Each order can be delivered once a day. Customers and places from QuestieDB's Forever data.|r")
    addLine("note", "|cff808080Click an order for a map arrow; shift-click to search the auction house for it.|r")
end

---------------------------------------------------------------------------
-- Favor tab: trade-company recipes (price, skill, Honored) for your professions
---------------------------------------------------------------------------
local function buildFavor(text)
    lines = {}
    local T = FP.Trade
    tradeHeader()
    local camp = T.Camp()
    if camp then
        lines[#lines + 1] = { kind = "camp",
            left = "|cff9d9d9dTrade camp:|r " .. camp.name,
            mid = string.format("%s %.1f, %.1f", T.ZoneName(camp.area), camp.x, camp.y),
            tip = "Click for a map arrow to the trade camp (crates, writ tools and the recipe vendors).",
            click = function() T.Waypoint("Trade camp", camp.name, camp.area, camp.x, camp.y) end }
    end
    addLine("gap")

    local mine = {}
    for _, p in ipairs(C.Professions()) do mine[p.id] = p.skill end
    local searching = text and text:len() >= 2
    local filter = (not searching and next(mine)) and mine or nil
    local favor = T.Favor() or 0
    local honored = T.IsHonored()
    local byProf, order = {}, {}
    for _, r in ipairs(T.Recipes(filter, searching and text or nil)) do
        if not byProf[r.prof] then byProf[r.prof] = {}; order[#order + 1] = r.prof end
        table.insert(byProf[r.prof], r)
    end
    for _, prof in ipairs(order) do
        local v = T.Vendor(prof)
        local skill = mine[prof]
        local title = (T.PROF_NAME[prof] or "?") .. (v and ("  |cff9d9d9d" .. v.name .. "|r") or "")
        addSection(title, byProf[prof], function(r)
            local color, why
            if r.known then
                color, why = "|cff808080", "Known"
            elseif skill and r.skill and skill < r.skill then
                color, why = "|cffff6060", string.format("Needs skill %d", r.skill)
            elseif r.honored and not honored then
                color, why = "|cffff8040", "Needs Honored"
            elseif skill then
                color, why = "|cff33ff99", "you can learn it"
            else
                color, why = "|cffffffff", nil
            end
            local mid = string.format("Skill %s%s", r.skill or "?", r.honored and "  |cffffd100Honored|r" or "")
            if why and why ~= "you can learn it" then mid = mid .. "  |cff9d9d9d" .. why .. "|r" end
            local price = (r.known and "|cff808080" or (favor >= r.cost and "|cffffd100" or "|cffff6060")) .. r.cost .. "|r"
            lines[#lines + 1] = { kind = "favor", left = color .. r.name .. "|r", mid = mid, right = price,
                itemTip = r.item,
                tip = v and string.format("Sold by %s (%s %.1f, %.1f) for %d Merchant's Favor. Click for a map arrow.",
                    v.name, T.ZoneName(v.area), v.x, v.y, r.cost) or nil,
                click = v and function() T.Waypoint(T.PROF_NAME[prof] .. " recipes", v.name, v.area, v.x, v.y) end }
        end, searching and "No recipes match." or "No trade-company recipes.")
    end
    if #order == 0 then
        addLine("note", searching and "|cff808080No recipes match.|r" or "|cff808080Search to look up any profession's recipes.|r")
    end

    addLine("header", "|cffffd200Other rewards|r")
    for _, o in ipairs(T.OTHER) do
        addLine("other", string.format("%s  |cffffffff%d|r", o[1], o[2]), "", o[3] and ("|cffffd100" .. o[3] .. "|r") or "")
    end
    addLine("gap")
    addLine("note", "|cff808080Your professions only; search to look up any profession. Prices in Merchant's Favor (from|r")
    addLine("note", "|cff808080LibProfessionDB vendor scans); Honored gates from the wow.gg catalog.|r")
end

---------------------------------------------------------------------------
-- Recipe Costs tab: any recipe or enchant of any profession, priced from your AH scans
---------------------------------------------------------------------------
local function buildLookup(text)
    lines = {}
    local P = FP.Profit
    if not C.Lib() then
        addLine("note", "|cffff4040The recipe database isn't available.|r")
        addLine("note", "|cffffd200" .. C.LibProblem() .. "|r")
        return
    end
    if not P.HasPrices() then
        addLine("note", "|cffffd200No Auction House prices yet: open the AH and press Scan AH in the Market window.|r")
    end
    local prof = UI.lookupProf
    text = text or ""
    local searching = text:len() >= 2
    if not searching and not prof then
        addLine("note", "|cffffd200Look up any recipe or enchant, even for professions you don't have.|r")
        addLine("note", "Type a name or effect in the search box (|cffffffffcrusader|r, |cffffffffboots agility|r, |cffffffffmana oil|r), or pick a profession above.")
        addLine("note", "|cffc4c9d2The number on the right is what the materials cost. Hover for each material's price.|r")
        return
    end
    addLine("note", string.format("|cffffd200Material cost at the %s|r |cffc4c9d2(switch in the Market window) or a vendor, whichever is cheaper. Crafter's fee not included.|r",
        P.HouseName()))
    addLine("note", "|cffc4c9d2Click Mats for price changes. Materials in |r|cffffb84damber|r|cffc4c9d2 have no price yet. A + means the cost is incomplete.|r")
    addLine("gap")

    local function row(e)
        local left = e.itemID and qualityName(e.itemID, e.name) or ("|cffffffff" .. e.name .. "|r")
        if e.yield > 1 then left = left .. " |cffc4c9d2x" .. e.yield .. "|r" end
        lines[#lines + 1] = {
            kind = "lookup", left = left, mid = P.LookupText(e), right = P.LookupCost(e),
            itemTip = e.itemID, spellTip = not e.itemID and e.id or nil,
            tip = function() return P.LookupTip(e) end,
            action = plus({ id = e.id, prof = e.prof, name = e.name }),
            click = e.itemID and function()
                if IsShiftKeyDown() then
                    local link = select(2, GetItemInfo(e.itemID))
                    if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
                elseif FP.MarketUI and FP.MarketUI.Show then
                    FP.MarketUI.Show(e.itemID)
                end
            end or nil,
        }
        materialRows(e)
    end
    local groups, total = P.Lookup(searching and searchWords(text) or {}, prof)
    if total == 0 then
        addLine("note", "|cff8a909eNo recipe or enchant matches \"" .. text .. "\""
            .. (prof and (" in " .. P.LookupName(prof) .. ". Pick All to search every profession.") or ".") .. "|r")
        return
    end
    for _, g in ipairs(groups) do
        if searching then
            addSection(g.name, g.list, row, "", "lookup:" .. g.id, false)
        else
            -- Browsing one profession: enchants by slot, gear by set, potions by type.
            for _, s in ipairs(C.GroupRecipesBySet(g.id, g.list)) do
                addSection(s.name, s.items, row, "", "lookup:" .. g.id .. ":" .. s.name, false)
            end
        end
    end
end

local function render()
    local dataIdx = 0
    local rowY=0
    for i, line in ipairs(lines) do
        local r = getRow(i)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT",0,-rowY)
        local height = line.kind=="gap" and 8 or ROW_H
        r:SetHeight(height)
        rowY = rowY + height
        r.kind, r.entry, r.mat = line.kind, line.entry, line.mat
        r.click, r.tip, r.itemTip, r.spellTip = line.click, line.tip, line.itemTip, line.spellTip
        local isHeader = line.kind == "header"
        local isData = not isHeader and line.kind ~= "note" and line.kind ~= "gap"
        if isData then dataIdx = dataIdx + 1 else dataIdx = 0 end
        r.zebra:SetShown(isData and (dataIdx % 2 == 0))
        r.div:SetShown(isHeader)
        if isHeader or line.kind == "note" then
            r.left:SetWidth(WIDTH - 64)
        elseif line.kind == "conv" or line.kind == "other" then
            r.left:SetWidth(WIDTH - 134)
        else
            r.left:SetWidth(216)
        end
        r.left:SetText(line.left)
        r.mid:SetWidth(line.materialButton and WIDTH - 448 or WIDTH - 380)
        r.mid:SetText(line.mid)
        r.right:SetText(line.right)
        if line.action then
            r.action:SetText(line.action.text)
            r.action:SetActive(line.action.active)
            r.action.fn = line.action.fn
            r.action:Show()
        else
            r.action.fn = nil
            r.action:Hide()
        end
        local c = line.craft
        if c then
            r.craft:SetText(c.text)
            r.craft.fn, r.craft.tip, r.craft.prof, r.craft.craftName = c.fn, c.tip, c.prof, c.name
            r.craft:SetEnabled(c.enabled ~= false)
            r.craft:ClearAllPoints()
            if line.materialButton then
                r.craft:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
            elseif line.action then
                r.craft:SetPoint("RIGHT", r.action, "LEFT", -4, 0)
            else
                r.craft:SetPoint("RIGHT", -4, 0)
            end
            r.craft:Show()
        else
            r.craft.fn, r.craft.tip, r.craft.prof = nil, nil, nil
            r.craft:Hide()
        end
        r:EnableMouse(line.entry ~= nil or line.mat ~= nil or line.click ~= nil or line.tip ~= nil or line.itemTip ~= nil)
        r:Show()
    end
    for i = #lines + 1, #rows do
        local r = rows[i]
        r:Hide(); r.entry, r.mat, r.click, r.tip, r.itemTip, r.spellTip = nil, nil, nil, nil, nil, nil
    end
    content:SetHeight(math.max(rowY, 1))
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local function smallButton(text, width, onClick, tip, opts)
    local o = opts or {}
    o.small = true
    local b = T.Button(win.header, width, 22, text, o)
    b:SetScript("OnClick", onClick)
    if tip then
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            T.AddTipBody(GameTooltip, tip, 1, 1, 1)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    return b
end

local function build()
    win = T.Window("EZGGCrafting", WIDTH, 560, "Crafting & Professions")
    if T.AttachHub then T.AttachHub(win, "craft") end

    -- Recipe search (profession & trade tabs)
    search = T.Input(win.header, 190, 22, { placeholder = "Search recipes", small = true })
    search:SetPoint("RIGHT", win.close, "LEFT", -10, 0)
    search.hint = search._ph
    search:HookScript("OnTextChanged", function()
        FP:Schedule("craftsearch", 0.3, function() UI.Update(); scroll:SetVerticalScroll(0) end)
    end)
    search:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

    -- Dedicated profession sub-view bar right below the profession tabs:
    -- Skill-Up Plan | Known Recipes (N) | All Recipes | Specializations
    local function setView(v)
        FP.db.craftView = v
        UI.Update()
        scroll:SetVerticalScroll(0)
    end
    local function viewTab(label, width, v, tip)
        local b = T.Tab(win, width, 22, label)
        b:SetScript("OnClick", function() setView(v) end)
        if tip then
            b:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
                T.AddTipBody(GameTooltip, tip, 1, 1, 1)
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        return b
    end
    planBtn = viewTab("My Recipes & Plan", 142, "plan",
        "Your known recipes (Ready to craft, Missing materials, Other known) + Learn next + Cooldowns.")
    planBtn:SetPoint("TOPLEFT", 14, -74)

    allBtn = viewTab("All Recipes", 104, "all",
        "Complete recipe catalog for this profession with exact NPC sources, locations, and specialization tags.")
    allBtn:SetPoint("LEFT", planBtn, "RIGHT", 4, 0)

    raidBtn = viewTab("Raid Tier 1", 92, "raid",
        "The crafted Raid Tier 1 pieces this profession can make, by class and spec with your own class first, and where to buy the patterns.")

    profitBtn = viewTab("Profit", 70, "profit",
        "What each recipe you know earns at current Auction House prices: sale price after the AH cut, minus the materials. Uses your last AH scan.")
    -- Placed in UI.Update: after Raid Tier 1 when the profession has it, else after All Recipes.

    specsBtn = viewTab("Specializations", 118, "specs",
        "Specializations guide: unlock quests, trainers, required items, and every specialization-exclusive recipe.")
    specsBtn:SetPoint("LEFT", profitBtn, "RIGHT", 4, 0)

    -- Recipe Costs tab: which profession to search.
    local x = 14
    local function lookupTab(id, label, width)
        local b = T.Tab(win, width, 22, label)
        b:SetPoint("TOPLEFT", x, -74)
        x = x + width + 4
        b.prof = id
        b:SetScript("OnClick", function()
            UI.lookupProf = id
            UI.Update()
            scroll:SetVerticalScroll(0)
        end)
        lookupBtns[#lookupBtns + 1] = b
    end
    lookupTab(nil, "All", 44)
    for _, p in ipairs(FP.Profit.LOOKUP_PROFS) do lookupTab(p.id, p.name, #p.name > 11 and 102 or 86) end

    groupSetBtn = T.Button(win, 102, 22, "Group by Set", { small = true })
    groupSetBtn:SetPoint("TOPRIGHT", -14, -74)
    groupSetBtn:SetScript("OnClick", function()
        FP.db.craftGroupBySet = (FP.db.craftGroupBySet == false)
        UI.Update()
        scroll:SetVerticalScroll(0)
    end)
    groupSetBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Group Recipes by Set / Family", 0.2, 0.95, 0.62)
        GameTooltip:AddLine("Groups gear sets together (Devilsaur, Stormshroud, Black Dragonscale, Imperial Plate, Shadoweave, custom Forever sets), Cooking by stat role, Alchemy by potion type, and Enchanting by slot.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    groupSetBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- All Recipes: which recipes to show, and in what order.
    local function cycleButton(width, onClick, title, body)
        local b = T.Button(win, width, 22, "", { small = true })
        b:SetScript("OnClick", function()
            onClick()
            UI.Update()
            scroll:SetVerticalScroll(0)
        end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:AddLine(title, 0.2, 0.95, 0.62)
            GameTooltip:AddLine(body, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        return b
    end
    sortBtn = cycleButton(86, function() FP.db.craftAllSort = nextMode(SORT_MODES, allSort()) end,
        "Sort recipes", "Click to switch between skill level (lowest first, unknown levels last) and name (A to Z).")
    sortBtn:SetPoint("TOPRIGHT", -14, -110)
    showBtn = cycleButton(118, function() FP.db.craftAllShow = nextMode(SHOW_MODES, allShow()) end,
        "Show recipes", "Click to switch between every recipe, only recipes you haven't learned, and only recipes you know.")
    showBtn:SetPoint("RIGHT", sortBtn, "LEFT", -6, 0)

    -- Goals tab buttons
    ahBtn = smallButton("Search AH", 88, function() FP.Goals.SearchAH() end,
        "Opens EZGG's built-in 1-click Auction House Shopping List for every missing non-vendor crafting material.", { primary = true })
    ahBtn:SetPoint("RIGHT", win.close, "LEFT", -10, 0)
    trackBtn = smallButton("Tracker", 68, function() FP.Goals.ToggleTracker(); UI.Update() end,
        "Show or hide the on-screen goal tracker.")
    trackBtn:SetPoint("RIGHT", ahBtn, "LEFT", -6, 0)
    clearBtn = smallButton("Clear all", 72, function() FP.Goals.Clear() end, "Remove every craft goal.")
    clearBtn:SetPoint("RIGHT", trackBtn, "LEFT", -6, 0)

    -- Writs tab buttons
    arrowsBtn = smallButton("Arrows", 62, function() FP.Trade.WaypointAll() end,
        "Map arrows to the customers of every writ in your bags (not delivered today).")
    arrowsBtn:SetPoint("RIGHT", search, "LEFT", -8, 0)
    nearBtn = smallButton("Nearest", 68, function()
        FP.db.writSort = FP.db.writSort == "near" and "zone" or "near"
        UI.Update()
        scroll:SetVerticalScroll(0)
    end, "Sort orders by distance from you (same continent first), or back to by zone. Type a zone, profession or tier in the search box to narrow it down.")
    nearBtn:SetPoint("RIGHT", arrowsBtn, "LEFT", -6, 0)
    writAHBtn = smallButton("Search AH", 84, function()
        local ids = {}
        for _, o in ipairs(shownOrders) do ids[#ids + 1] = o.id end
        FP.Trade.SearchAH(ids)
    end, "Search the Auction House for the first 10 orders listed (the nearest, when sorted by distance) that you don't hold and haven't delivered today.", { primary = true })
    writAHBtn:SetPoint("RIGHT", nearBtn, "LEFT", -6, 0)

    local tabDiv = T.Divider(win)
    tabDiv:SetPoint("TOPLEFT", 14, -69)
    tabDiv:SetPoint("TOPRIGHT", -14, -69)

    -- Slim skill progress bar for profession tabs (sits cleanly below the view sub-tab bar)
    skillBar = T.ProgressBar(win, WIDTH - 28, 6)
    skillBar:SetPoint("TOPLEFT", 14, -101)
    skillBar:Hide()

    scroll = CreateFrame("ScrollFrame", "EZGGCraftingScroll", win, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 14, -76)
    scroll:SetPoint("BOTTOMRIGHT", -30, 14)
    T.StyleScrollBar(scroll)
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(WIDTH - 52, 1)
    scroll:SetScrollChild(content)
end

local function updateTabs(profs)
    local list = {}
    for _, p in ipairs(profs) do list[#list + 1] = { id = p.id, text = string.format("%s %d", p.name, p.skill) } end
    list[#list + 1] = { id = LOOKUP_TAB, text = "Recipe Costs", w = 96 }
    list[#list + 1] = { id = GOALS_TAB, text = string.format("Queue (%d)", #FP.Goals.List()), w = 86 }
    list[#list + 1] = { id = WRITS_TAB, text = "Writs", w = 62 }
    list[#list + 1] = { id = FAVOR_TAB, text = "Favor", w = 62 }
    local fixed, nProf = 0, 0
    for _, t in ipairs(list) do
        if t.w then fixed = fixed + t.w + 4 else nProf = nProf + 1 end
    end
    local pw = nProf > 0 and math.min(142, math.floor((WIDTH - 28 - fixed) / nProf) - 4) or 0
    local x = 14
    for i, t in ipairs(list) do
        local b = tabs[i]
        if not b then
            b = T.Tab(win, 90, 24, "")
            tabs[i] = b
        end
        local w = t.w or pw
        b:SetSize(w, 24)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", x, -43)
        x = x + w + 4
        b:SetText(t.text)
        b:SetScript("OnClick", function()
            UI.selected = t.id
            FP.db.craftTab = t.id
            UI.Update()
            scroll:SetVerticalScroll(0)
        end)
        b:SetActive(t.id == UI.selected)
        b:Show()
    end
    for i = #list + 1, #tabs do tabs[i]:Hide() end
end

function UI.Update()
    if not (win and win:IsShown()) then return end
    local profs = C.Professions()
    local sel = UI.selected
    local onGoals = sel == GOALS_TAB
    local onTrade = (sel == WRITS_TAB or sel == FAVOR_TAB) and FP.Trade ~= nil
    local onLookup = sel == LOOKUP_TAB
    local current
    if not onGoals and not onTrade and not onLookup then
        for _, p in ipairs(profs) do if p.id == UI.selected then current = p end end
        if not current then
            current = profs[1]
            UI.selected = current and current.id or GOALS_TAB
            onGoals = not current
        end
    end
    updateTabs(profs)
    search:SetShown(not onGoals)
    local onProf = not onGoals and not onTrade and not onLookup
    for _, b in ipairs(lookupBtns) do
        b:SetShown(onLookup)
        b:SetActive(b.prof == UI.lookupProf)
    end
    local hasSpecs = onProf and current and C.SPECS and C.SPECS[current.id] ~= nil
    if onProf and FP.db.craftView == "specs" and not hasSpecs then
        FP.db.craftView = "plan"
    end
    local hasTier = onProf and current and C.HasTierRecipes(current.id) or false
    if onProf and FP.db.craftView == "raid" and not hasTier then
        FP.db.craftView = "plan"
    end
    local view = FP.db.craftView or "plan"
    if view == "known" then view = "plan" end
    planBtn:SetShown(onProf)
    allBtn:SetShown(onProf)
    raidBtn:SetShown(hasTier)
    raidBtn:ClearAllPoints()
    raidBtn:SetPoint("LEFT", allBtn, "RIGHT", 4, 0)
    profitBtn:ClearAllPoints()
    profitBtn:SetPoint("LEFT", hasTier and raidBtn or allBtn, "RIGHT", 4, 0)
    profitBtn:SetShown(onProf)
    specsBtn:SetShown(hasSpecs)
    if groupSetBtn then
        local showGrp = onProf and (view == "plan" or view == "all")
        groupSetBtn:SetShown(showGrp)
        if showGrp then
            local on = (FP.db.craftGroupBySet ~= false)
            groupSetBtn:SetActive(on)
            groupSetBtn:SetText(on and "By Set: ON" or "By Set: OFF")
        end
    end
    local onAll = onProf and view == "all"
    showBtn:SetShown(onAll)
    sortBtn:SetShown(onAll)
    if onAll then
        showBtn:SetText(SHOW_LABEL[allShow()] or SHOW_LABEL.all)
        showBtn:SetActive(allShow() ~= "all")
        sortBtn:SetText(SORT_LABEL[allSort()] or SORT_LABEL.skill)
        sortBtn:SetActive(allSort() ~= "skill")
    end
    if onProf then
        planBtn:SetActive(view == "plan")
        allBtn:SetActive(view == "all")
        raidBtn:SetActive(view == "raid")
        profitBtn:SetActive(view == "profit")
        specsBtn:SetActive(view == "specs")
    end
    if UI.selected == WRITS_TAB then
        search.hint:SetText("Find an order")
    elseif UI.selected == FAVOR_TAB then
        search.hint:SetText("Any profession")
    elseif onLookup then
        search.hint:SetText("Any recipe or enchant")
    elseif view == "all" then
        search.hint:SetText("Search name, stat, zone")
    elseif view == "raid" then
        search.hint:SetText("Class, spec, slot, stat")
    elseif view == "specs" then
        search.hint:SetText("Filter spec recipes")
    elseif view == "profit" then
        search.hint:SetText("Filter profits")
    else
        search.hint:SetText("Search recipes")
    end
    ahBtn:SetShown(onGoals)
    trackBtn:SetShown(onGoals)
    trackBtn:SetActive(not (FP.db.tracker and FP.db.tracker.hidden))
    clearBtn:SetShown(onGoals and #FP.Goals.List() > 0)
    arrowsBtn:SetShown(UI.selected == WRITS_TAB)
    nearBtn:SetShown(UI.selected == WRITS_TAB)
    nearBtn:SetText(FP.db.writSort == "near" and "By zone" or "Nearest")
    nearBtn:SetActive(FP.db.writSort == "near")
    writAHBtn:SetShown(UI.selected == WRITS_TAB)

    if current and onProf then
        skillBar:SetProgress(current.skill or 0, current.maxSkill or 300)
        skillBar:Show()
        scroll:ClearAllPoints()
        -- All Recipes has its own Show / Sort row above the list.
        scroll:SetPoint("TOPLEFT", 14, onAll and -136 or -112)
        scroll:SetPoint("BOTTOMRIGHT", -30, 14)
    else
        skillBar:Hide()
        scroll:ClearAllPoints()
        scroll:SetPoint("TOPLEFT", 14, onLookup and -104 or -76)
        scroll:SetPoint("BOTTOMRIGHT", -30, 14)
    end

    if onGoals then
        buildGoals()
    elseif onLookup then
        buildLookup(search:GetText())
    elseif UI.selected == WRITS_TAB then
        buildWrits(search:GetText())
    elseif UI.selected == FAVOR_TAB then
        buildFavor(search:GetText())
    else
        buildProfession(C.Plan(current))
    end
    render()
end

function UI.Show()
    if not win then build() end
    UI.selected = UI.selected or FP.db.craftTab
    win:Show()
    UI.Update()
end

function UI.Toggle()
    if not win then build() end
    if win:IsShown() then
        win:Hide()
    else
        UI.selected = UI.selected or FP.db.craftTab
        win:Show()
        UI.Update()
    end
end

function UI.ShowTab(tab)
    if not win then build() end
    UI.selected = tab
    FP.db.craftTab = tab
    win:Show()
    UI.Update()
end

-- The Profit list for the last profession you looked at (or your first one).
function UI.ShowProfit()
    if not win then build() end
    local profs = C.Professions()
    if not profs or #profs == 0 then
        FP:Print("No learned crafting professions found — showing Recipe Costs across all professions instead.")
        UI.ShowTab(LOOKUP_TAB)
        scroll:SetVerticalScroll(0)
        return
    end
    FP.db.craftView = "profit"
    local sel = UI.selected or FP.db.craftTab
    if type(sel) ~= "number" then sel = nil end
    UI.selected = sel
    win:Show()
    UI.Update()
    scroll:SetVerticalScroll(0)
end

-- The Recipe Costs tab, optionally with a search already typed (/ezgg cost crusader).
function UI.ShowLookup(text)
    if not win then build() end
    if text and text ~= "" then
        UI.lookupProf = nil
        search:SetText(text)
    end
    UI.ShowTab(LOOKUP_TAB)
    scroll:SetVerticalScroll(0)
end

-- Crafted Raid Tier 1: the profession you had open if it makes tier pieces, else your first
-- that does. Without one, Recipe Costs lists every profession's.
function UI.ShowRaid()
    if not win then build() end
    local pick
    for _, p in ipairs(C.Professions()) do
        if C.HasTierRecipes(p.id) and (not pick or p.id == UI.selected) then pick = p.id end
    end
    if not pick then UI.ShowLookup("raid tier 1") return end
    FP.db.craftView = "raid"
    UI.ShowTab(pick)
    scroll:SetVerticalScroll(0)
end

function UI.ShowGoals() UI.ShowTab(GOALS_TAB) end
function UI.ShowWrits() UI.ShowTab(WRITS_TAB) end
function UI.ShowFavor() UI.ShowTab(FAVOR_TAB) end

local function soon() if win and win:IsShown() then FP:Schedule("craftui", 0.5, UI.Update) end end
FP:On("BAG_UPDATE_DELAYED", soon)
FP:On("SKILL_LINES_CHANGED", soon)
FP:On("GET_ITEM_INFO_RECEIVED", soon)
FP:On("TRAIT_CONFIG_UPDATED", soon)
FP:On("QUEST_TURNED_IN", soon)
