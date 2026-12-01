-- Forever Planner: class macro library and the weapon swap builder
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
            name = "FP Aspects",
            title = "Aspect swap: Cheetah / Hawk",
            desc = "Each press switches between the two. Verified on Forever.",
            body = "#showtooltip\n/castsequence !Aspect of the Cheetah, !Aspect of the Hawk",
            spells = { "Aspect of the Cheetah", "Aspect of the Hawk" },
        },
        {
            name = "FP Aspects Mod",
            title = "Aspect swap: Hawk, Shift = Cheetah",
            desc = "Never gets out of step. Untested on Forever.",
            body = "#showtooltip\n/cast [mod:shift] !Aspect of the Cheetah; !Aspect of the Hawk",
            spells = { "Aspect of the Cheetah", "Aspect of the Hawk" },
        },
        {
            name = "FP Feign Pet",
            title = "Feign Death + call pet back",
            desc = "Stops shooting, sets your pet to passive and recalls it, then Feigns. Set your pet back to defensive afterwards. Untested on Forever.",
            body = "#showtooltip Feign Death\n/stopattack\n/stopcasting\n/petpassive\n/petfollow\n/cast [combat] Feign Death",
            spells = { "Feign Death" },
        },
        {
            name = "FP Pet Dash",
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
local SWAP_NAME = "FP Weapon Swap"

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
-- Window
---------------------------------------------------------------------------
local win, popup
local pickers = {}
local libRows = {}

local function iconText(w)
    if not w then return "|cff808080(none)|r" end
    local icon = w.icon and ("|T" .. w.icon .. ":16|t ") or ""
    return icon .. w.name
end

local function hidePopup() if popup then popup:Hide() end end

local function showPopup(anchor, kind)
    if not popup then
        popup = CreateFrame("Frame", nil, win)
        popup:SetFrameStrata("FULLSCREEN_DIALOG")
        local bg = popup:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.1, 0.1, 0.12, 0.98)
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

local function build()
    win = CreateFrame("Frame", "ForeverPlannerMacros", UIParent)
    win:SetSize(440, 420)
    win:SetPoint("CENTER")
    win:SetFrameStrata("DIALOG")
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    win:SetClampedToScreen(true)
    win:SetScript("OnHide", hidePopup)
    tinsert(UISpecialFrames, "ForeverPlannerMacros")

    local bg = win:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.05, 0.05, 0.08, 0.95)
    local edge = win:CreateTexture(nil, "BORDER")
    edge:SetPoint("TOPLEFT"); edge:SetPoint("TOPRIGHT"); edge:SetHeight(2)
    edge:SetColorTexture(0.2, 1, 0.6, 0.8)
    local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -12)
    title:SetText("Forever Planner: macros")
    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)

    -- Class macros
    local y = -44
    local h1 = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    h1:SetPoint("TOPLEFT", 16, y)
    h1:SetText("Class macros")
    y = y - 22
    local _, class = UnitClass("player")
    local entries = LIBRARY[class] or {}
    if #entries == 0 then
        local none = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        none:SetPoint("TOPLEFT", 16, y)
        none:SetText("None for your class yet.")
        y = y - 20
    end
    for _, e in ipairs(entries) do
        local row = CreateFrame("Frame", nil, win)
        row:SetSize(408, 34)
        row:SetPoint("TOPLEFT", 16, y)
        row.title = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.title:SetPoint("TOPLEFT")
        row.title:SetText(e.title)
        row.desc = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        row.desc:SetPoint("TOPLEFT", 0, -15)
        row.desc:SetWidth(310)
        row.desc:SetJustifyH("LEFT")
        local btn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        btn:SetSize(80, 22)
        btn:SetPoint("RIGHT")
        btn:SetText("Install")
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
        y = y - 38
    end

    -- Weapon swap
    y = y - 6
    local h2 = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    h2:SetPoint("TOPLEFT", 16, y)
    h2:SetText("Weapon swap: two-hander <-> main hand + off hand")
    y = y - 24
    for _, def in ipairs({ { "twoH", "Two-hander" }, { "mh", "Main hand" }, { "oh", "Off hand" } }) do
        local kind, label = def[1], def[2]
        local l = win:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        l:SetPoint("TOPLEFT", 16, y - 4)
        l:SetText(label)
        local b = CreateFrame("Button", nil, win)
        b:SetSize(270, 22)
        b:SetPoint("TOPLEFT", 110, y)
        local bbg = b:CreateTexture(nil, "BACKGROUND")
        bbg:SetAllPoints()
        bbg:SetColorTexture(1, 1, 1, 0.08)
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(0.2, 1, 0.6, 0.15)
        b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.text:SetPoint("LEFT", 6, 0)
        b.text:SetWidth(240)
        b.text:SetJustifyH("LEFT")
        local arrow = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        arrow:SetPoint("RIGHT", -6, 0)
        arrow:SetText("v")
        b:SetScript("OnClick", function(self) showPopup(self, kind) end)
        local clear = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
        clear:SetSize(24, 22)
        clear:SetPoint("LEFT", b, "RIGHT", 4, 0)
        clear:SetText("x")
        clear:SetScript("OnClick", function() swapPicks()[kind] = nil; hidePopup(); Macros.Update() end)
        pickers[kind] = b
        y = y - 28
    end

    win.status = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    win.status:SetPoint("TOPLEFT", 16, y - 4)
    win.status:SetWidth(408)
    win.status:SetJustifyH("LEFT")
    win.preview = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    win.preview:SetWidth(408)
    win.preview:SetJustifyH("LEFT")
    win.create = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    win.create:SetSize(170, 24)
    win.create:SetText("Create swap macro")
    win.create:SetScript("OnClick", function()
        local body = Macros.SwapStatus()
        if body then Macros.Install(SWAP_NAME, body) end
    end)
    win.baseY = y
end

function Macros.Update()
    if not (win and win:IsShown()) then return end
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
    win:SetHeight(-(y - 4) + 36)
end

function Macros.Toggle()
    if not win then build() end
    if win:IsShown() then win:Hide() else win:Show(); Macros.Update() end
end

FP:On("BAG_UPDATE_DELAYED", function() FP:Schedule("macros", 0.5, Macros.Update) end)
FP:On("PLAYER_EQUIPMENT_CHANGED", function() FP:Schedule("macros", 0.5, Macros.Update) end)
