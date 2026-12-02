-- Forever Planner: crafting planner window
local _, FP = ...
local UI = {}
FP.CraftUI = UI

local C = FP.Crafting
local ROW_H = 18
local SECTION_LIMIT = 25
local WIDTH = 580

local win, scroll, content
local tabs, rows = {}, {}

local SOURCE_LABEL = {
    trainer = "Trainer", vendor = "Vendor", drop = "Drop", quest = "Quest", container = "Container",
}
local REAGENT_LABEL = { vendor = "buy", drop = "farm", gather = "gather", craft = "craft" }

local function itemName(id)
    local name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or GetItemInfo(id)
    if not name and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    return name or ("item " .. id)
end

local function pct(x) return string.format("%d%%", math.floor(x * 100 + 0.5)) end

local function colored(e) return (C.COLORS[e.color] or "") .. e.name .. "|r" end

local function sourceText(e)
    if e.autoTaught then return "Learned with profession" end
    if not e.sources then return "|cff808080Source unknown|r" end
    local kinds = {}
    for kind, list in pairs(e.sources) do
        kinds[#kinds + 1] = SOURCE_LABEL[kind] or kind
    end
    table.sort(kinds)
    return table.concat(kinds, ", ") .. (e.borrowed and " |cff808080(unconfirmed)|r" or "")
end

---------------------------------------------------------------------------
-- Tooltip for a recipe row
---------------------------------------------------------------------------
local function recipeTooltip(row)
    local e = row.entry
    if not e then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    if e.craftedItemId then
        GameTooltip:SetItemByID(e.craftedItemId)
    else
        GameTooltip:SetSpellByID(e.id)
    end
    GameTooltip:AddLine(" ")
    local d = e.diff
    GameTooltip:AddLine(string.format("%s  learn at %d, yellow %d, green %d, gray %d",
        colored(e), e.req, d[2], d[3], d[4]), 1, 1, 1)
    if e.chance > 0 then
        local bonus, rank = C.OvertimeBonus()
        local extra = rank > 0 and string.format(" (includes Working Overtime %d)", rank) or ""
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
        for kind, list in pairs(e.sources) do
            local names = {}
            for i = 1, math.min(#list, 4) do
                local s = list[i]
                local label = s.name or ""
                if s.faction then label = label .. " (" .. s.faction .. ")" end
                if label ~= "" then names[#names + 1] = label end
            end
            local more = (list.total or #list) - #names
            local text = table.concat(names, ", ")
            if more > 0 then text = text .. (text ~= "" and ", " or "") .. "and " .. more .. " more" end
            GameTooltip:AddLine("  " .. (SOURCE_LABEL[kind] or kind) .. ": " .. text, 1, 1, 1, true)
        end
        if e.borrowed then
            GameTooltip:AddLine("Source data comes from Classic and may differ on Forever.", 0.6, 0.6, 0.6, true)
        end
    elseif e.autoTaught then
        GameTooltip:AddLine("You get this automatically with the profession.", 0.6, 0.6, 0.6)
    end
    if row.kind == "ready" then
        GameTooltip:AddLine("Click: open the profession.  Shift-click: link the item.", 0.6, 0.6, 0.6)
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
    r:SetSize(WIDTH - 50, ROW_H)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    r.left = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.left:SetPoint("LEFT", 4, 0)
    r.left:SetWidth(210)
    r.left:SetJustifyH("LEFT")
    r.left:SetWordWrap(false)
    r.mid = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.mid:SetPoint("LEFT", 218, 0)
    r.mid:SetWidth(250)
    r.mid:SetJustifyH("LEFT")
    r.mid:SetWordWrap(false)
    r.right = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.right:SetPoint("RIGHT", -4, 0)
    r.right:SetWidth(56)
    r.right:SetJustifyH("RIGHT")
    r.hl = r:CreateTexture(nil, "HIGHLIGHT")
    r.hl:SetAllPoints()
    r.hl:SetColorTexture(0.2, 1, 0.6, 0.12)
    r:SetScript("OnEnter", function(self) if self.entry then recipeTooltip(self) end end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:SetScript("OnClick", function(self)
        local e = self.entry
        if not e then return end
        if IsShiftKeyDown() and e.craftedItemId then
            local link = select(2, GetItemInfo(e.craftedItemId))
            if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
        elseif self.kind == "ready" and C_TradeSkillUI and C_TradeSkillUI.OpenTradeSkill then
            pcall(C_TradeSkillUI.OpenTradeSkill, UI.selected)
        end
    end)
    rows[i] = r
    return r
end

local lines
local function addLine(kind, left, mid, right, entry)
    lines[#lines + 1] = { kind = kind, left = left or "", mid = mid or "", right = right or "", entry = entry }
end

local function addSection(title, list, render, empty)
    addLine("header", string.format("|cffffd200%s|r |cff808080(%d)|r", title, #list))
    if #list == 0 then addLine("note", "|cff808080" .. empty .. "|r") end
    for i = 1, math.min(#list, SECTION_LIMIT) do render(list[i]) end
    if #list > SECTION_LIMIT then addLine("note", string.format("|cff808080...and %d more|r", #list - SECTION_LIMIT)) end
    addLine("gap")
end

local function buildLines(plan)
    lines = {}
    local prof = plan.prof
    if not C.Lib() then
        addLine("note", "|cffff4040LibProfessionDB isn't loaded. Install or enable ProfessionDB to use the planner.|r")
        return
    end
    if not plan.scanned then
        addLine("note", string.format("|cffffd200Open your %s window once so I can see which recipes you know.|r", prof.name))
    end
    local bankNote = (FP.db.bank and FP.db.bank.all) and "" or "  |cff808080(visit a banker to count your bank too)|r"
    addLine("note", string.format("Skill %d / %d.  About |cff33ff99%d|r skill points from what you have.%s",
        prof.skill, prof.maxSkill, math.floor(plan.points + 0.5), bankNote))
    addLine("gap")

    addSection("Ready to craft", plan.ready, function(e)
        local bank = e.crafts > e.fromBags and string.format(" |cff9d9d9d(%d need bank mats)|r", e.crafts - e.fromBags) or ""
        addLine("ready", colored(e), string.format("can make %d%s", e.crafts, bank), pct(e.chance), e)
    end, "Nothing that gives skill-ups can be made from your bags and bank.")

    addSection("Skill-ups missing materials", plan.missing, function(e)
        local parts = {}
        for _, m in ipairs(e.missing) do
            local tag = m.source and (" |cff9d9d9d" .. (REAGENT_LABEL[m.source] or m.source) .. "|r") or ""
            parts[#parts + 1] = string.format("%d %s%s", m.need - m.have, itemName(m.id), tag)
        end
        addLine("missing", colored(e), "need " .. table.concat(parts, ", "), pct(e.chance), e)
    end, "No orange or yellow recipes are waiting on materials.")

    addSection("Learn next", plan.learn, function(e)
        local right = e.soon and ("at " .. e.req) or pct(e.chance)
        addLine("learn", colored(e), sourceText(e), right, e)
    end, "No unlearned recipes give skill-ups at your level.")
end

local function render()
    for i, line in ipairs(lines) do
        local r = getRow(i)
        r.kind, r.entry = line.kind, line.entry
        if line.kind == "header" or line.kind == "note" then
            r.left:SetWidth(WIDTH - 60)
            r.left:SetWordWrap(false)
        else
            r.left:SetWidth(210)
        end
        r.left:SetText(line.left)
        r.mid:SetText(line.mid)
        r.right:SetText(line.right)
        r:EnableMouse(line.entry ~= nil)
        r:Show()
    end
    for i = #lines + 1, #rows do rows[i]:Hide(); rows[i].entry = nil end
    content:SetHeight(math.max(#lines * ROW_H, 1))
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local function build()
    win = CreateFrame("Frame", "ForeverPlannerCrafting", UIParent)
    win:SetSize(WIDTH, 500)
    win:SetPoint("CENTER")
    win:SetFrameStrata("DIALOG")
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    win:SetClampedToScreen(true)
    tinsert(UISpecialFrames, "ForeverPlannerCrafting")

    local bg = win:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.05, 0.05, 0.08, 0.95)
    local edge = win:CreateTexture(nil, "BORDER")
    edge:SetPoint("TOPLEFT"); edge:SetPoint("TOPRIGHT"); edge:SetHeight(2)
    edge:SetColorTexture(0.2, 1, 0.6, 0.8)
    local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -12)
    title:SetText("Forever Planner: crafting")
    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)

    scroll = CreateFrame("ScrollFrame", "ForeverPlannerCraftingScroll", win, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 12, -72)
    scroll:SetPoint("BOTTOMRIGHT", -32, 12)
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(WIDTH - 50, 1)
    scroll:SetScrollChild(content)
end

local function updateTabs(profs)
    for i, p in ipairs(profs) do
        local t = tabs[i]
        if not t then
            t = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
            t:SetSize(130, 22)
            t:SetPoint("TOPLEFT", 16 + (i - 1) * 134, -40)
            tabs[i] = t
        end
        t:SetText(string.format("%s %d", p.name, p.skill))
        t.profID = p.id
        t:SetScript("OnClick", function()
            UI.selected = p.id
            FP.db.craftTab = p.id
            UI.Update()
            scroll:SetVerticalScroll(0)
        end)
        if p.id == UI.selected then t:LockHighlight() else t:UnlockHighlight() end
        t:Show()
    end
    for i = #profs + 1, #tabs do tabs[i]:Hide() end
end

function UI.Update()
    if not (win and win:IsShown()) then return end
    local profs = C.Professions()
    if #profs == 0 then
        updateTabs(profs)
        lines = {}
        addLine("note", "|cff808080You have no crafting professions.|r")
        render()
        return
    end
    local current
    for _, p in ipairs(profs) do if p.id == UI.selected then current = p end end
    if not current then current = profs[1]; UI.selected = current.id end
    updateTabs(profs)
    buildLines(C.Plan(current))
    render()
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

local function soon() if win and win:IsShown() then FP:Schedule("craftui", 0.5, UI.Update) end end
FP:On("BAG_UPDATE_DELAYED", soon)
FP:On("SKILL_LINES_CHANGED", soon)
FP:On("GET_ITEM_INFO_RECEIVED", soon)
FP:On("TRAIT_CONFIG_UPDATED", soon)
