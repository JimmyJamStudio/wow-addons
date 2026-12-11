--Ooo awesome! and the Arrow looks good! Maybe the Text could bem ore of the actual target instead of the quest namew EZGG: HUD counter, popup menu, and options window
local _, FP = ...
local UI = {}
FP.UI = UI
local T = FP.Theme

local function colorFor(row)
    if row.out then return "|cffff4d4d" end
    if row.low then return "|cffffd240" end
    return "|cffffffff"
end

local function formatCount(n)
    if n >= 10000 then return string.format("%.1fk", n / 1000) end
    if n >= 1000 then return string.format("%d,%03d", math.floor(n / 1000), n % 1000) end
    return tostring(n)
end

---------------------------------------------------------------------------
-- Pick list: a compact flat popup of choices under a button or HUD bar.
-- entries = { { text, id, value, disabled, tip, keepOpen }
--           | { header = "LABEL" }
--           | { divider = true }, ... }
---------------------------------------------------------------------------
local pick
local PICK_MAX = 36
local pickOpenedAt = 0

function UI.HidePickList() if pick then pick:Hide() end end

local function maybeDismissPickList()
    if not (pick and pick:IsShown()) then return end
    if GetTime and (GetTime() - pickOpenedAt) < 0.08 then return end
    if pick.IsMouseOver and pick:IsMouseOver() then return end
    if pick.anchor and pick.anchor.IsMouseOver and pick.anchor:IsMouseOver() then return end
    pick:Hide()
end
FP:On("GLOBAL_MOUSE_DOWN", maybeDismissPickList)
FP:On("PLAYER_REGEN_DISABLED", UI.HidePickList)
if WorldFrame and WorldFrame.HookScript then
    WorldFrame:HookScript("OnMouseDown", maybeDismissPickList)
end

function UI.PickList(anchor, entries, onPick, opts)
    if not pick then
        pick = CreateFrame("Frame", "EZGGPickList", UIParent)
        pick:SetFrameStrata("FULLSCREEN_DIALOG")
        pick:SetClampedToScreen(true)
        pick:EnableMouse(true)
        T.Backdrop(pick, T.C.POPUP_BG, T.C.BORDER_MED, T.C.ACCENT)
        pick.buttons = {}
        pick.dividers = {}
        pick.headers = {}
        tinsert(UISpecialFrames, "EZGGPickList")
    end
    if not (opts and opts.forceOpen) and pick:IsShown() and pick.anchor == anchor then
        pick:Hide()
        return
    end
    pick.anchor = anchor

    for _, b in ipairs(pick.buttons) do b:Hide() end
    for _, d in ipairs(pick.dividers) do d:Hide() end
    for _, h in ipairs(pick.headers) do h:Hide() end

    local n = math.min(#entries, PICK_MAX)
    local y = -6
    local maxW = 192
    local bi, di, hi = 0, 0, 0

    for i = 1, n do
        local e = entries[i]
        if e.divider then
            di = di + 1
            local line = pick.dividers[di]
            if not line then
                line = T.Divider(pick)
                pick.dividers[di] = line
            end
            line:ClearAllPoints()
            line:SetPoint("TOPLEFT", 10, y - 3)
            line:SetPoint("TOPRIGHT", -10, y - 3)
            line:Show()
            y = y - 8
        elseif e.header then
            if i > 1 then y = y - 3 end
            hi = hi + 1
            local hdr = pick.headers[hi]
            if not hdr then
                hdr = pick:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                hdr:SetJustifyH("LEFT")
                hdr:SetWordWrap(false)
                if hdr.SetFont then
                    local fontPath = select(1, hdr:GetFont())
                    if fontPath then pcall(hdr.SetFont, hdr, fontPath, 9.5, "") end
                end
                pick.headers[hi] = hdr
            end
            hdr:SetWidth(0)
            hdr:SetText("|cff707c90" .. tostring(e.header):upper() .. "|r")
            local hw = hdr:GetStringWidth() + 26
            if hw > maxW then maxW = hw end
            hdr:ClearAllPoints()
            hdr:SetPoint("TOPLEFT", 12, y - 2)
            hdr:Show()
            y = y - 16
        else
            bi = bi + 1
            local b = pick.buttons[bi]
            if not b then
                b = CreateFrame("Button", nil, pick)
                b:SetHeight(21)
                b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
                b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                b.text:SetPoint("LEFT", 10, 0)
                b.text:SetJustifyH("LEFT")
                b.text:SetWordWrap(false)
                local hl = b:CreateTexture(nil, "HIGHLIGHT")
                hl:SetAllPoints()
                hl:SetColorTexture(T.C.ROW_HOVER[1], T.C.ROW_HOVER[2], T.C.ROW_HOVER[3], 0.16)
                b:SetScript("OnLeave", function() GameTooltip:Hide() end)
                pick.buttons[bi] = b
            end
            b.text:SetWidth(0)
            b.text:SetText(e.text or "")
            local tw = b.text:GetStringWidth() + 26
            if tw > maxW then maxW = tw end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", 4, y)
            b:SetScript("OnClick", function()
                if not e.keepOpen then pick:Hide() end
                if not e.disabled then onPick(e.value) end
            end)
            b:SetScript("OnEnter", function(self)
                if e.id then
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:SetItemByID(e.id)
                    GameTooltip:Show()
                elseif e.tip then
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:AddLine(e.tip, 1, 1, 1, true)
                    GameTooltip:Show()
                end
            end)
            b:Show()
            y = y - 21
        end
    end

    local width = math.min(math.max(maxW, 204), 310)
    for i = 1, bi do
        pick.buttons[i]:SetWidth(width - 8)
        pick.buttons[i].text:SetWidth(width - 24)
    end
    for i = 1, hi do
        pick.headers[i]:SetWidth(width - 24)
    end
    pick:SetSize(width, -y + 6)
    pick:ClearAllPoints()
    pick:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -3)
    pickOpenedAt = (GetTime and GetTime()) or 0
    pick:Show()
end

-- Text for an item: icon + name, greyed with its level when you're too low.
function UI.ItemText(id, name, level)
    local icon = FP.Items.Icon(id)
    local t = (icon and ("|T" .. icon .. ":14|t ") or "") .. (name or FP.Items.Name(id))
    if level and level > 0 then
        if level > UnitLevel("player") then
            t = "|cff808080" .. t .. " (level " .. level .. ")|r"
        else
            t = t .. " |cff8a909e" .. level .. "|r"
        end
    end
    return t
end

-- The "Buy" choice for a category: auto (best for your level) or one item.
function UI.BuyEntries(choices)
    local entries = { { text = "|cff33f29eBest for my level (auto)|r", value = false,
                        tip = "Buys the highest-level item the vendor sells that you can use." } }
    for _, ch in ipairs(choices) do
        entries[#entries + 1] = { text = UI.ItemText(ch.id, ch.name, ch.level), id = ch.id, value = ch.id }
    end
    if #choices == 0 then
        entries[#entries + 1] = { text = "|cff808080Visit a vendor to see more choices.|r", disabled = true }
    end
    return entries
end

function UI.SeenChoices(cat)
    local out = {}
    local wanted = FP.Items.WantedAmmo()
    for id, s in pairs((FP.db.seen or {})[cat] or {}) do
        local cats, c = FP.Items.CategoriesOf(id, wanted)
        if cats[cat] or not c then
            out[#out + 1] = { id = id, name = s.n, level = s.l or 0 }
        end
    end
    table.sort(out, function(a, b)
        if a.level ~= b.level then return a.level > b.level end
        return (a.name or "") < (b.name or "")
    end)
    return out
end

function UI.PreferText(cat, cfg)
    local id = cfg and cfg.prefer
    if not id then return "|cff33f29eBest for level|r" end
    local s = FP.db.seen and FP.db.seen[cat]
    return UI.ItemText(id, s and s[id] and s[id].n)
end

---------------------------------------------------------------------------
-- Menu: every window and HUD toggle, grouped cleanly
---------------------------------------------------------------------------
local function dot(on) return on and "|cff33f29e•|r " or "|cff586070•|r " end

function UI.ToggleHub()
    -- If any Hub window is already open, close it cleanly; otherwise open the last-used Hub tab (defaulting to Dungeons, the first tab).
    if FP.Theme and FP.Theme._hubWindows then
        local closedAny = false
        for _, w in pairs(FP.Theme._hubWindows) do
            if w and w.IsShown and w:IsShown() then
                w:Hide()
                closedAny = true
            end
        end
        if closedAny then return end
    end
    local key = (FP.db and FP.db.lastHubTab) or "dungeons"
    if FP.Theme and FP.Theme.OpenHub then
        FP.Theme.OpenHub(key)
    elseif FP.Dungeons and FP.Dungeons.Show then
        FP.Dungeons.Show()
    else
        UI.ToggleOptions()
    end
end

function UI.ShowMenu(anchor, opts)
    local db = FP.db
    local trackerShown = not (db.tracker and db.tracker.hidden)
    local reopen = function() UI.ShowMenu(anchor, { forceOpen = true }) end
    local ic = function(path) return T.IconTag and (T.IconTag(path, 12) .. " ") or "" end
    local logoIc = (T.ICON and T.ICON.LOGO) and ("|T" .. T.ICON.LOGO .. ":13:13:0:0|t ") or ""
    local entries = {
        { text = logoIc .. "|cff33f29eOpen EZGG Hub|r",
          tip = "Opens the unified EZGG Hub window (Dungeons · Attunements · Crafting · Gear & Macros · Tweaks · Settings).",
          value = function() UI.ToggleHub() end },
        { divider = true },
        { header = "Planner" },
        { text = ic(T.ICON.DUNGEON) .. "Dungeon quests",      value = function() if FP.Dungeons then FP.Dungeons.Toggle() end end },
        { text = ic(T.ICON.SETS)    .. "Dungeon sets",        value = function() if FP.Dungeons then FP.Dungeons.Show("sets") end end },
        { text = ic(T.ICON.ATTUNE)  .. "Attunements",         value = function() FP.Attune.Toggle() end },
        { text = ic(T.ICON.SECRETS) .. "Secrets & Hidden Pets", value = function() if FP.Secrets then FP.Secrets.Toggle() end end },
        { text = ic(T.ICON.CRAFT)   .. "Crafting planner",    value = function() FP.CraftUI.Toggle() end },
        { text = ic(T.ICON.CRAFT)   .. "Craft queue",         value = function() FP.CraftUI.ShowGoals() end },
        { text = ic(T.ICON.MACROS)  .. "Craftsman's Writs",   value = function() FP.CraftUI.ShowWrits() end },
        { text = ic(T.ICON.BAG)     .. "Merchant's Favor",    value = function() FP.CraftUI.ShowFavor() end },
        { divider = true },
        { header = "HUD & Widgets" },
        { text = dot(trackerShown) .. "Goal tracker", keepOpen = true,
          value = function() FP.Goals.ToggleTracker(); reopen() end },
        { text = dot(db.counter.shown) .. "Restock counter", keepOpen = true,
          value = function() db.counter.shown = not db.counter.shown; FP:Refresh(); reopen() end },
        { text = dot(db.mountBtn and db.mountBtn.shown ~= false) .. "Mount / Dismount button", keepOpen = true,
          value = function()
              db.mountBtn = db.mountBtn or { shown = true, onlyMounted = false, mode = "random" }
              db.mountBtn.shown = not (db.mountBtn.shown ~= false)
              UI.UpdateMountButton()
              FP:Refresh()
              reopen()
          end },
        { text = dot(db.potionBar and db.potionBar.shown ~= false) .. "Quick Potion Bar", keepOpen = true,
          value = function()
              db.potionBar = db.potionBar or { shown = true, count = 4, vertical = false }
              db.potionBar.shown = not (db.potionBar.shown ~= false)
              if UI.UpdatePotionBar then UI.UpdatePotionBar() end
              FP:Refresh()
              reopen()
          end },
        { text = ic("Interface\\Icons\\Trade_Fishing") .. (UI.IsFishingPoleEquipped and UI.IsFishingPoleEquipped() and "|cff33f29eExit Fishing Mode (Swap Weapons)|r" or "Fishing Mode (Equip Pole)"),
          value = function() if UI.ToggleFishingMode then UI.ToggleFishingMode() end end },
        { text = dot(db.minimap.shown) .. "Minimap button", keepOpen = true,
          value = function() UI.SetMinimapShown(not db.minimap.shown); reopen() end },
        { text = (FP.Layout and FP.Layout.active and "|cff33f29eDone moving HUD|r" or "Move HUD (Edit Mode)"),
          value = function() if FP.Layout then FP.Layout.ToggleMove() end end },
        { divider = true },
        { header = "Tools & Settings" },
        { text = ic(T.ICON.MACROS)   .. "Class macros & travel", value = function() FP.Macros.Toggle() end },
        { text = ic(T.ICON.MACROS)   .. (function()
            local n = FP.SpellRanks and FP.SpellRanks.Count and FP.SpellRanks.Count() or 0
            return n > 0 and string.format("Spell rank checker |cffffd240(%d)|r", n) or "Spell rank checker"
        end)(), value = function() if FP.Macros then FP.Macros.Show("ranks") end end },
        { text = ic(T.ICON.TWEAKS)   .. "Visual & QoL tweaks", value = function() if FP.Tweaks then FP.Tweaks.Toggle() end end },
        { text = ic(T.ICON.SETTINGS) .. "|cff33f29eSettings & Appearance...|r", value = function() UI.ToggleOptions() end },
    }
    UI.PickList(anchor, entries, function(fn) fn() end, opts)
end

-- Click opens the menu; a drag only moves the frame.
function UI.MenuOnClick(frame)
    frame:HookScript("OnDragStart", function(self) self.dragging = true end)
    frame:HookScript("OnMouseUp", function(self, button)
        if self.dragging then self.dragging = nil; return end
        if button == "LeftButton" or button == "RightButton" then UI.ShowMenu(self) end
    end)
end

-- Minimap button (enabled by default; draggable around the minimap ring).
local LOGO_TEX = "Interface\\AddOns\\EZGG\\Media\\logo"
local mini
local function placeMinimap()
    local a = math.rad(FP.db.minimap.angle or 200)
    local r = (Minimap:GetWidth() / 2) + 5
    mini:ClearAllPoints()
    mini:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

local function buildMinimap()
    mini = CreateFrame("Button", "EZGGMinimapButton", Minimap)
    mini:SetSize(31, 31)
    mini:SetFrameStrata("MEDIUM")
    mini:SetFrameLevel(8)
    mini:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    mini:RegisterForDrag("LeftButton")
    mini:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    -- Classic Blizzard circular minimap button backing + EZGG emblem + sculpted ring
    -- matching standard addon minimap buttons, forged in EZGG's emerald metallic tint!
    local bg = mini:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(25, 25)
    bg:SetPoint("CENTER", 1, -1)
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetVertexColor(0.03, 0.06, 0.07, 0.98)

    local icon = mini:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("CENTER", 1, -1)
    icon:SetTexture(LOGO_TEX)
    -- Crop past logo.tga's thin rim and size to 18x18 inside the circular well so every letter breathes cleanly
    icon:SetTexCoord(0.14, 0.86, 0.14, 0.86)

    local border = mini:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT", 0, 0)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    mini._border = border
    if UI.SyncMinimapSkin then UI.SyncMinimapSkin() end

    mini:SetScript("OnMouseDown", function() icon:SetPoint("CENTER", 2, -2) end)
    mini:SetScript("OnMouseUp",   function() icon:SetPoint("CENTER", 1, -1) end)
    mini:SetScript("OnClick", function(self, btn)
        if btn == "RightButton" then
            UI.ShowMenu(self)
        elseif IsShiftKeyDown and IsShiftKeyDown() and FP.Layout and FP.Layout.ToggleMove then
            FP.Layout.ToggleMove()
        else
            UI.ToggleHub()
        end
    end)
    mini:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local s = Minimap:GetEffectiveScale()
            FP.db.minimap.angle = math.deg(math.atan2(cy / s - my, cx / s - mx))
            placeMinimap()
        end)
    end)
    mini:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    mini:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        local logoTag = "|T" .. LOGO_TEX .. ":16:16:0:0:64:64:6:58:6:58|t "
        GameTooltip:AddDoubleLine(
            logoTag .. "|cff33f29eEZGG|r",
            "|cffffd240v" .. tostring(FP.version or "0.3.1") .. "|r"
        )
        GameTooltip:AddLine("All-in-One WoW: Forever Companion", 0.64, 0.70, 0.80)
        GameTooltip:AddLine(" ")

        -- Live Quick Status Snapshot (Details-style scannable aligned columns)
        if C_QuestLog and C_QuestLog.GetNumQuestLogEntries then
            local okQ, _, numQuests = pcall(C_QuestLog.GetNumQuestLogEntries)
            if okQ and type(numQuests) == "number" then
                local qCol = (numQuests >= 38 and "|cffff6b6b") or (numQuests >= 33 and "|cffffd240") or "|cff33f29e"
                GameTooltip:AddDoubleLine("|cffffa834Quest Log:|r", qCol .. numQuests .. "|r |cff8a909e/ 40|r")
            end
        end
        local trSlots = 0
        if FP.db and FP.db.travel and FP.db.travel.slots then
            for _, v in pairs(FP.db.travel.slots) do if v then trSlots = trSlots + 1 end end
        end
        if trSlots > 0 then
            local isTrav = FP.Travel and FP.Travel.IsActive and FP.Travel.IsActive()
            GameTooltip:AddDoubleLine("|cffffa834Travel Gear:|r",
                isTrav and "|cffffd240Active (Mounted)|r" or ("|cff33f29eReady|r |cff8a909e(" .. trSlots .. " slots)|r"))
        end
        if FP.Market and FP.Market.CountItems then
            local cnt = FP.Market.CountItems()
            if cnt and cnt > 0 then
                local rdb = FP.Market.DB and FP.Market.DB()
                local age = (rdb and rdb.lastFullScan and rdb.lastFullScan > 0) and FP.Market.FormatAge(rdb.lastFullScan) or "browse"
                GameTooltip:AddDoubleLine("|cffffa834Market DB:|r",
                    "|cffffffff" .. cnt .. "|r |cff8a909eitems (" .. age .. ")|r")
            end
        end
        if T and T.WindowSkinLabel then
            GameTooltip:AddDoubleLine("|cffffa834Skin:|r", "|cffffffff" .. T.WindowSkinLabel() .. "|r")
        end

        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine("|cffffd240Left-Click|r", "Open EZGG Hub", 1, 0.82, 0.25, 0.92, 0.95, 0.98)
        GameTooltip:AddDoubleLine("|cffffd240Right-Click|r", "Quick HUD & Widgets Menu", 1, 0.82, 0.25, 0.92, 0.95, 0.98)
        GameTooltip:AddDoubleLine("|cffffd240Shift + Click|r", "Move / Resize HUD", 1, 0.82, 0.25, 0.92, 0.95, 0.98)
        GameTooltip:AddDoubleLine("|cffffd240Drag|r", "Move Minimap Button", 1, 0.82, 0.25, 0.72, 0.78, 0.86)
        GameTooltip:Show()
    end)
    mini:SetScript("OnLeave", function() GameTooltip:Hide() end)
    placeMinimap()
end

function UI.SyncMinimapSkin()
    if not (mini and mini._border and mini._border.SetVertexColor) then return end
    if T.WindowSkin and T.WindowSkin() == "warcraft" then
        mini._border:SetVertexColor(1.00, 0.88, 0.48, 1)
    else
        mini._border:SetVertexColor(0.28, 0.96, 0.66, 1)
    end
end

function UI.SetMinimapShown(shown)
    FP.db.minimap.shown = shown
    if shown and not mini then buildMinimap() end
    if mini then mini:SetShown(shown) end
end

function EZGG_OnAddonCompartmentClick()
    UI.ShowMenu(_G.AddonCompartmentFrame or UIParent)
end

FP:On("PLAYER_LOGIN", function()
    if FP.db.minimap.shown then UI.SetMinimapShown(true) end
    local ldb = LibStub and LibStub("LibDataBroker-1.1", true)
    if ldb then
        ldb:NewDataObject("EZGG", {
            type = "launcher", label = "EZGG", icon = LOGO_TEX,
            OnClick = function(self) UI.ShowMenu(self) end,
            OnTooltipShow = function(tt) tt:AddLine("EZGG"); tt:AddLine("Click: menu.", 0.6, 0.6, 0.6) end,
        })
    end
end)

---------------------------------------------------------------------------
-- Counter: sleek HUD bar with muted labels and crisp counts
---------------------------------------------------------------------------
local counter

function UI.PlaceCounter()
    if not counter then return end
    if FP.Layout then
        FP.Layout.ApplyHUD("counter", counter)
        return
    end
    counter:ClearAllPoints()
    local p = FP.db.counter.point
    if p then
        counter:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    else
        counter:SetPoint("TOP", UIParent, "TOP", 0, -120)
    end
end

local REALS_ICON = "Interface\\Icons\\INV_Misc_Coin_02"
local REALS_ITEM_ID = 226404
local cachedRealsCurrencyID

local function getUndermineReals()
    if C_CurrencyInfo then
        if cachedRealsCurrencyID and C_CurrencyInfo.GetCurrencyInfo then
            local ok, info = pcall(C_CurrencyInfo.GetCurrencyInfo, cachedRealsCurrencyID)
            if ok and info and info.quantity ~= nil then
                return info.quantity or 0, info.iconFileID or REALS_ICON
            end
        end
        if C_CurrencyInfo.GetCurrencyListSize and C_CurrencyInfo.GetCurrencyListInfo then
            local okN, n = pcall(C_CurrencyInfo.GetCurrencyListSize)
            for i = 1, (okN and n or 0) do
                local okI, info = pcall(C_CurrencyInfo.GetCurrencyListInfo, i)
                if okI and info and not info.isHeader and type(info.name) == "string"
                    and info.name:lower():find("undermine real", 1, true) then
                    if info.currencyID then cachedRealsCurrencyID = info.currencyID end
                    return info.quantity or 0, info.iconFileID or REALS_ICON
                end
            end
        end
    end
    local getCount = (C_Item and C_Item.GetItemCount) or GetItemCount
    if getCount then
        local ok, n = pcall(getCount, REALS_ITEM_ID, true)
        if ok and type(n) == "number" and n > 0 then
            return n, REALS_ICON
        end
    end
    return 0, REALS_ICON
end

local function shouldShowReals()
    local c = FP.db and FP.db.counter
    if c and c.showReals == false then return false, 0, REALS_ICON end
    local qty, icon = getUndermineReals()
    if c and c.showReals == true then return true, qty, icon end
    -- Default (nil = auto): only show once you actually have Reals so leveling alts stay clutter-free!
    return qty > 0, qty, icon
end

local function counterTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("EZGG: status & restock", 0.2, 0.95, 0.62)
    local bankAt = FP.db.bank and FP.db.bank.at
    for _, row in ipairs(FP.Restock.Rows()) do
        local right = string.format("%d / %d", row.count, row.target)
        if row.bank > 0 then right = right .. string.format("  |cff8a909e+%d bank|r", row.bank) end
        local r, g, b = 1, 1, 1
        if row.out then r, g, b = 1, 0.3, 0.3 elseif row.low then r, g, b = 1, 0.82, 0.25 end
        GameTooltip:AddDoubleLine(row.label, right, 0.9, 0.92, 0.95, r, g, b)
    end
    local showReals, realsQty = shouldShowReals()
    if showReals then
        GameTooltip:AddDoubleLine("Tarnished Undermine Reals", tostring(realsQty), 1, 0.85, 0.35, 1, 0.92, 0.55)
        GameTooltip:AddLine("  Spend at Pix Xizzix — Booty Bay (28.4, 75.8)", 0.65, 0.72, 0.82)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Shows what you carry / restock target. Yellow = below \"keep at least\".", 0.6, 0.64, 0.7, true)
    for _, note in ipairs(FP.Restock.LevelNotes()) do
        GameTooltip:AddLine(note, 1, 0.82, 0.2, true)
    end
    local petfood = FP.db.cats.petfood
    if petfood and petfood.enabled and (FP.Restock.counts.petfood or 0) > 0 then
        GameTooltip:AddLine("Pet food includes anything your pet can eat, so it overlaps with your own food.", 0.6, 0.64, 0.7, true)
    end
    if bankAt then
        GameTooltip:AddLine("Bank as of " .. date("%b %d %H:%M", bankAt), 0.6, 0.64, 0.7)
    else
        GameTooltip:AddLine("Visit a banker once to include your bank.", 0.6, 0.64, 0.7)
    end
    GameTooltip:AddLine("Left-click: Open EZGG Hub  ·  Right-click: choose items & layout  ·  Drag: move.", 0.55, 0.6, 0.68)
    GameTooltip:Show()
end

local CAT_FALLBACK_ICON = {
    food    = "Interface\\Icons\\INV_Misc_Food_15",
    drink   = "Interface\\Icons\\INV_Drink_07",
    petfood = "Interface\\Icons\\Ability_Hunter_BeastTraining",
    ammo    = "Interface\\Icons\\INV_Ammo_Arrow_02",
    bandage = "Interface\\Icons\\INV_Misc_Bandage_12",
    healpot = "Interface\\Icons\\INV_Potion_54",
    manapot = "Interface\\Icons\\INV_Potion_76",
    lure    = "Interface\\Icons\\INV_Misc_Orb_03",
}

local function counterIconFor(row)
    local icon = row.icon
    if not icon then
        if row.key and row.key:find("^item:") then
            local id = tonumber(row.key:match("^item:(%d+)"))
            if id then icon = FP.Items.Icon(id) end
        elseif row.key == "ammo" then
            local wanted = FP.Items.WantedAmmo and FP.Items.WantedAmmo()
            icon = (wanted == 3) and "Interface\\Icons\\INV_Ammo_Bullet_02" or CAT_FALLBACK_ICON.ammo
        else
            icon = CAT_FALLBACK_ICON[row.key]
        end
    end
    if not icon then return "" end
    return "|T" .. tostring(icon) .. ":12:12:0:0:64:64:5:59:5:59|t "
end

local COUNTER_LAYOUTS = {
    { key = "bar",      label = "Horizontal bar" },
    { key = "vertical", label = "Vertical list" },
    { key = "grid2",    label = "2-column grid" },
    { key = "grid3",    label = "3-column grid" },
}

local function counterLayoutLabel(key)
    for _, l in ipairs(COUNTER_LAYOUTS) do
        if l.key == key then return l.label end
    end
    return "Horizontal bar"
end

local function showCounterMenu(anchor, opts)
    local curLayout = (FP.db.counter and FP.db.counter.layout) or "bar"
    local curStyle = (FP.db and FP.db.hudStyle) or "glass"
    local dot = function(on) return on and "|cff33f29e•|r " or "|cff586070•|r " end
    local reopen = function() showCounterMenu(anchor, { forceOpen = true }) end
    local entries = {
        { text = ((T.ICON and T.ICON.LOGO) and ("|T" .. T.ICON.LOGO .. ":13:13:0:0|t ") or "") .. "|cff33f29eOpen EZGG Hub|r",
          value = function() UI.ToggleHub() end },
        { divider = true },
        { header = "SHOW ON STATUS BAR" },
    }
    for _, cat in ipairs(FP.CATEGORIES or {}) do
        local c = FP.db.cats and FP.db.cats[cat.key]
        if c then
            local key = cat.key
            local lbl = (key == "ammo" and FP.Items and FP.Items.AmmoLabel and FP.Items.AmmoLabel()) or cat.label or key
            entries[#entries + 1] = {
                text = dot(c.enabled) .. lbl,
                keepOpen = true,
                value = function()
                    c.enabled = not c.enabled
                    FP:Refresh()
                    reopen()
                end,
            }
        end
    end
    local realsShown, realsQty = shouldShowReals()
    local realsOn = (FP.db.counter and FP.db.counter.showReals ~= false) and (realsShown or (FP.db.counter and FP.db.counter.showReals == true))
    entries[#entries + 1] = {
        text = dot(realsOn) .. string.format("Undermine Reals |cff8a909e(%d)|r", realsQty),
        keepOpen = true,
        tip = "Shows your Tarnished Undermine Reals currency count on the status bar (auto-hides when 0 unless pinned on).",
        value = function()
            FP.db.counter = FP.db.counter or {}
            FP.db.counter.showReals = not realsOn
            FP:Refresh()
            reopen()
        end,
    }
    if realsQty > 0 or realsOn then
        entries[#entries + 1] = {
            text = "|cffffd240Waypoint:|r Pix Xizzix (Booty Bay)",
            tip = "Sets a TomTom / map pin to Pix Xizzix (Undermine Trader) in Booty Bay (28.4, 75.8).",
            value = function()
                if FP.Trade and FP.Trade.Waypoint then
                    FP.Trade.Waypoint("Pix Xizzix (Undermine Reals)", "Pix Xizzix", 33, 28.4, 75.8, "Stranglethorn Vale")
                else
                    FP:Print("Pix Xizzix (Undermine Trader): Booty Bay, Stranglethorn Vale (28.4, 75.8).")
                end
            end,
        }
    end
    entries[#entries + 1] = { divider = true }
    entries[#entries + 1] = { header = "LAYOUT & STYLE" }
    for _, l in ipairs(COUNTER_LAYOUTS) do
        local k = l.key
        entries[#entries + 1] = {
            text = dot(curLayout == k) .. "Layout: " .. l.label,
            keepOpen = true,
            value = function()
                FP.db.counter = FP.db.counter or {}
                FP.db.counter.layout = k
                FP:Refresh()
                reopen()
            end,
        }
    end
    for _, s in ipairs(T.HUD_STYLES or {}) do
        local k = s.key
        entries[#entries + 1] = {
            text = dot(curStyle == k) .. "Style: " .. s.label,
            keepOpen = true,
            value = function()
                FP.db.hudStyle = k
                if FP.ApplyHUDStyles then FP.ApplyHUDStyles() end
                FP:Refresh()
                reopen()
            end,
        }
    end
    entries[#entries + 1] = { divider = true }
    entries[#entries + 1] = {
        text = FP.db.counter.locked and "Unlock HUD position" or "Lock HUD position",
        value = function() FP.db.counter.locked = not FP.db.counter.locked; FP:Refresh() end,
    }
    entries[#entries + 1] = {
        text = "Move / scale HUD (Edit Mode)",
        value = function() if FP.Layout then FP.Layout.ToggleMove() end end,
    }
    entries[#entries + 1] = {
        text = "EZGG menu...",
        value = function() UI.ShowMenu(anchor) end,
    }
    UI.PickList(anchor, entries, function(fn) fn() end, opts)
end

local function ensureCounterCell(i)
    local c = counter.cells[i]
    if c then return c end
    local lbl = counter:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetJustifyH("LEFT")
    lbl:SetWordWrap(false)
    lbl:SetShadowOffset(1, -1)
    lbl:SetShadowColor(0, 0, 0, 0.95)
    local cnt = counter:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cnt:SetJustifyH("RIGHT")
    cnt:SetWordWrap(false)
    cnt:SetShadowOffset(1, -1)
    cnt:SetShadowColor(0, 0, 0, 0.95)
    c = { label = lbl, count = cnt }
    counter.cells[i] = c
    return c
end

local function buildCounter()
    counter = CreateFrame("Frame", "EZGGCounter", UIParent)
    counter:SetSize(120, 24)
    counter:SetFrameStrata("MEDIUM")
    counter:SetClampedToScreen(true)
    counter:SetMovable(true)
    counter:EnableMouse(true)
    counter:RegisterForDrag("LeftButton")
    -- Match the Tracker & windows: dark-slate glass with uniform 2px top teal accent bar.
    T.Backdrop(counter, T.C.HUD_BG, T.C.BORDER_MED, T.C.ACCENT)
    counter.text = counter:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    counter.text:SetPoint("CENTER", 0, -1)
    counter.text:SetShadowOffset(1, -1)
    counter.text:SetShadowColor(0, 0, 0, 0.95)
    counter.cells = {}
    counter:SetScript("OnDragStart", function(self)
        if not FP.db.counter.locked then
            self.dragging = true
            self:StartMoving()
        end
    end)
    counter:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        FP.db.counter.point = { p, rp, x, y }
        if FP.Layout then FP.Layout.SaveHUD("counter", self) end
    end)
    counter:SetScript("OnMouseUp", function(self, button)
        if self.dragging then self.dragging = nil; return end
        if button == "RightButton" then
            showCounterMenu(self)
        elseif button == "LeftButton" then
            UI.ToggleHub()
        end
    end)
    counter:SetScript("OnEnter", counterTooltip)
    counter:SetScript("OnLeave", function() GameTooltip:Hide() end)
    UI.PlaceCounter()
end

local function updateCounter()
    local baseRows = FP.Restock.Rows()
    local rows = {}
    for i, r in ipairs(baseRows) do rows[i] = r end
    local showReals, realsQty, realsIcon = shouldShowReals()
    if showReals then
        rows[#rows + 1] = {
            key = "reals", short = "Reals", label = "Undermine Reals",
            count = realsQty, icon = realsIcon, currency = true,
        }
    end
    if not FP.db.counter.shown or #rows == 0 then
        if counter then counter:Hide() end
        return
    end
    if not counter then buildCounter() end
    if T.ApplyHUDStyle then T.ApplyHUDStyle(counter, FP.db and FP.db.hudStyle) end
    if T.ApplyHUDFont then T.ApplyHUDFont(counter.text, "counter") end
    local layout = (FP.db.counter and FP.db.counter.layout) or "bar"
    local cols = (layout == "vertical" and 1) or (layout == "grid2" and 2) or (layout == "grid3" and 3) or 0

    if cols == 0 then
        for _, c in ipairs(counter.cells) do c.label:Hide(); c.count:Hide() end
        local parts = {}
        for _, row in ipairs(rows) do
            local labelColor = row.currency and "|cffffd240" or ((row.out or row.low) and colorFor(row) or "|cffb6bfce")
            local valColor = row.currency and "|cfffff0a8" or colorFor(row)
            parts[#parts + 1] = string.format("%s%s%s|r %s%s|r", counterIconFor(row), labelColor, row.short, valColor, formatCount(row.count))
        end
        counter.text:SetWidth(0)
        counter.text:SetText(table.concat(parts, "  |cff3a4252·|r  "))
        counter.text:Show()
        local rawW = (counter.text.GetUnboundedStringWidth and counter.text:GetUnboundedStringWidth())
            or counter.text:GetStringWidth() or 120
        local padW = math.max(28, 22 + #rows * 3)
        counter:SetSize(math.ceil(rawW + padW), math.max(24, math.floor(counter.text:GetStringHeight() + 12)))
    else
        counter.text:Hide()
        local numRows = math.ceil(#rows / cols)
        local maxLabelW, maxCountW, maxRowH = 46, 22, 14
        for i, row in ipairs(rows) do
            local cell = ensureCounterCell(i)
            if T.ApplyHUDFont then
                T.ApplyHUDFont(cell.label, "counter")
                T.ApplyHUDFont(cell.count, "counter")
            end
            local labelColor = row.currency and "|cffffd240" or ((row.out or row.low) and colorFor(row) or "|cffb6bfce")
            local valColor = row.currency and "|cfffff0a8" or colorFor(row)
            cell.label:SetWidth(0)
            cell.label:SetText(counterIconFor(row) .. labelColor .. row.short .. "|r")
            cell.count:SetWidth(0)
            cell.count:SetText(valColor .. formatCount(row.count) .. "|r")
            maxLabelW = math.max(maxLabelW, cell.label:GetStringWidth() or 46)
            maxCountW = math.max(maxCountW, cell.count:GetStringWidth() or 22)
            maxRowH = math.max(maxRowH, cell.label:GetStringHeight() or 14)
        end
        local colW = math.ceil(maxLabelW + maxCountW + 12)
        local colGap, rowH, padX, padTop, padBot = 14, math.max(17, math.ceil(maxRowH + 5)), 10, 8, 6
        local actualCols = math.min(cols, #rows)
        for i = 1, #rows do
            local cell = counter.cells[i]
            local col = (i - 1) % actualCols
            local rIdx = math.floor((i - 1) / actualCols)
            local x = padX + col * (colW + colGap)
            local y = -(padTop + rIdx * rowH)
            cell.label:ClearAllPoints()
            cell.label:SetPoint("TOPLEFT", counter, "TOPLEFT", x, y)
            cell.label:SetWidth(math.ceil(maxLabelW + 2))
            cell.label:Show()
            cell.count:ClearAllPoints()
            cell.count:SetPoint("TOPRIGHT", counter, "TOPLEFT", x + colW, y)
            cell.count:SetWidth(math.ceil(maxCountW + 2))
            cell.count:Show()
        end
        for i = #rows + 1, #counter.cells do
            counter.cells[i].label:Hide()
            counter.cells[i].count:Hide()
        end
        local totalW = padX * 2 + actualCols * colW + math.max(0, actualCols - 1) * colGap
        local totalH = padTop + padBot + numRows * rowH
        counter:SetSize(math.max(96, math.floor(totalW + 0.5)), math.max(24, math.floor(totalH + 0.5)))
    end
    counter:Show()
end

FP:On("CURRENCY_DISPLAY_UPDATE", function()
    if counter and counter:IsShown() then updateCounter() end
end)

function UI.ApplyStyle()
    updateCounter()
    if UI.UpdatePotionBar then UI.UpdatePotionBar() end
end

if FP.Layout then
    FP.Layout.RegisterHUD({
        key = "counter",
        label = "EZGG: Restock Counter",
        defaultPoint = { "TOP", "TOP", 0, -120 },
        legacyPoint = function() return FP.db and FP.db.counter and FP.db.counter.point end,
        getFrame = function()
            if not counter then buildCounter() end
            return counter
        end,
        onSave = function(pt)
            if FP.db and FP.db.counter and pt then FP.db.counter.point = pt end
        end,
        onReset = function()
            if FP.db and FP.db.counter then FP.db.counter.point = nil end
        end,
        preview = function()
            if not counter then buildCounter() end
            if not counter:IsShown() then
                counter.text:SetText(counterIconFor({ key = "food" }) .. "|cff9aa3b2Food|r 20  |cff3a4252·|r  "
                    .. counterIconFor({ key = "drink" }) .. "|cff9aa3b2Drink|r 20  |cff3a4252·|r  "
                    .. counterIconFor({ key = "ammo" }) .. "|cff9aa3b2Arrows|r 1,200")
                counter:SetSize(math.floor(counter.text:GetStringWidth() + 24), math.max(24, math.floor(counter.text:GetStringHeight() + 12)))
                counter:Show()
            end
        end,
        endPreview = function() updateCounter() end,
    })
end

---------------------------------------------------------------------------
-- Movable Mount / Dismount HUD Button (journal mounts + Classic bag mounts)
---------------------------------------------------------------------------
local mountBtn
local lastMountKey, lastMountIcon
local pendingMountVis = false
local DEFAULT_MOUNT_ICON = "Interface\\Icons\\Ability_Mount_RidingHorse"

local function mountDB()
    FP.db = FP.db or {}
    FP.db.mountBtn = FP.db.mountBtn or { shown = true, onlyMounted = false, preferEpic = true, mode = "random" }
    if FP.db.mountBtn.preferEpic == nil then FP.db.mountBtn.preferEpic = true end
    return FP.db.mountBtn
end

-- Classic Paladin level-40 summon spell (60%, not epic — avoid matching "Warhorse" below).
local NON_EPIC_SPELLS = { [13819] = true, [34769] = true, [5784] = true }

local function isEpicJournalMount(spellID, name)
    if spellID and NON_EPIC_SPELLS[spellID] then return false end
    -- 1. Check live spell description (catches Classic & custom Forever 100% mounts accurately).
    local desc
    if spellID then
        if C_Spell and C_Spell.GetSpellDescription then
            local ok, d = pcall(C_Spell.GetSpellDescription, spellID)
            if ok and type(d) == "string" and d ~= "" then desc = d end
        elseif GetSpellDescription then
            local ok, d = pcall(GetSpellDescription, spellID)
            if ok and type(d) == "string" and d ~= "" then desc = d end
        end
    end
    if desc then
        local low = desc:lower()
        if low:find("100%%") or low:find("very fast") then return true end
        if low:find("60%%") then return false end
    end
    -- 2. Fallback to well-known Classic/Forever epic mount naming patterns.
    if type(name) == "string" then
        if name:find("^Swift ") or name:find("^Great ") or name:find("War ")
            or name:find("Skeletal Warhorse") or name:find("Black Warhorse")
            or name:find("Deathcharger") or name:find("Dreadsteed") or name:find("Charger")
            or name:find("Frostwolf Howler") or name:find("Winterspring Frostsaber")
            or name:find("Battle Tank") or name:find("Zulian Tiger") or name:find("Razzashi Raptor")
            or name:find("Ivory Raptor") or name:find("Mottled Red Raptor")
            or name:find("Black Ram") or name:find("Frost Ram")
            or name:find("Arctic Wolf") or name:find("Red Wolf")
            or name:find("White Stallion") or name:find("Palomino")
            or name:find("Ancient Frostsaber") or name:find("Nightsaber")
            or name:find("Icy Blue Mechanostrider") or name:find("White Mechanostrider") then
            return true
        end
    end
    return false
end

local function collectMounts()
    local list, seen = {}, {}
    -- 1. Mount Journal (WoW: Forever / 12.0)
    if C_MountJournal and C_MountJournal.GetMountIDs and C_MountJournal.GetMountInfoByID then
        local ok, ids = pcall(C_MountJournal.GetMountIDs)
        for _, id in ipairs(ok and type(ids) == "table" and ids or {}) do
            local okI, name, spellID, icon, isActive, isUsable, _, isFavorite, _, _, shouldHide, isCollected = pcall(C_MountJournal.GetMountInfoByID, id)
            if okI and name and isCollected and not shouldHide then
                local k = "journal:" .. id
                seen[k] = true
                list[#list + 1] = {
                    key = k, kind = "journal", id = id, spellID = spellID,
                    name = name, icon = icon or DEFAULT_MOUNT_ICON,
                    active = isActive and true or false,
                    usable = isUsable ~= false,
                    favorite = isFavorite and true or false,
                    epic = isEpicJournalMount(spellID, name),
                }
            end
        end
    end
    -- 2. Classic bag-item mounts (Miscellaneous -> Mount: classID 15, subClassID 5)
    local getInst = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if getInst and FP.Items and FP.Items.BagIDs then
        local bagCounts = FP.Items.CountAll and FP.Items.CountAll(FP.Items.BagIDs()) or {}
        for itemID in pairs(bagCounts) do
            local _, _, _, _, icon, classID, subClassID = getInst(itemID)
            if classID == 15 and subClassID == 5 then
                local k = "item:" .. itemID
                if not seen[k] then
                    seen[k] = true
                    local name, _, quality, _, minLevel
                    if getInfo then name, _, quality, _, minLevel = getInfo(itemID) end
                    name = name or FP.Items.Name(itemID)
                    local lvl = (UnitLevel and UnitLevel("player")) or 60
                    local isEpic = (quality and quality >= 4) or (minLevel and minLevel >= 60) or isEpicJournalMount(nil, name)
                    local usable = (not minLevel) or (lvl >= minLevel)
                    list[#list + 1] = {
                        key = k, kind = "item", id = itemID,
                        name = name, icon = icon or DEFAULT_MOUNT_ICON,
                        active = false, usable = usable, favorite = false,
                        epic = isEpic and true or false,
                    }
                end
            end
        end
    end
    table.sort(list, function(a, b)
        if a.epic ~= b.epic then return a.epic end
        if a.favorite ~= b.favorite then return a.favorite end
        return (a.name or "") < (b.name or "")
    end)
    return list
end

local function chooseMount(all)
    local cfg = mountDB()
    all = all or collectMounts()
    if #all == 0 then return nil end

    if cfg.mode == "pick" and cfg.pick then
        for _, m in ipairs(all) do
            if m.kind == cfg.pick.kind and m.id == cfg.pick.id then
                return m
            end
        end
    end

    local pool = {}
    if cfg.mode == "favorite" then
        for _, m in ipairs(all) do if m.usable and m.favorite then pool[#pool + 1] = m end end
    end
    if #pool == 0 then
        for _, m in ipairs(all) do if m.usable then pool[#pool + 1] = m end end
    end
    if #pool == 0 then pool = all end

    -- When "Prefer epic (100%) mounts" is on and you own at least one usable epic mount,
    -- restrict random rolls to your 100% mounts so you never summon a slow 60% mount at 60!
    if cfg.preferEpic ~= false then
        local epicPool = {}
        for _, m in ipairs(pool) do if m.epic then epicPool[#epicPool + 1] = m end end
        if #epicPool > 0 then pool = epicPool end
    end

    if #pool > 1 and lastMountKey then
        local filtered = {}
        for _, m in ipairs(pool) do if m.key ~= lastMountKey then filtered[#filtered + 1] = m end end
        if #filtered > 0 then pool = filtered end
    end
    return pool[math.random(1, #pool)]
end

local function mountModeLabel()
    local cfg = mountDB()
    if cfg.mode == "pick" and cfg.pick and cfg.pick.name then
        local icon = cfg.pick.icon and ("|T" .. cfg.pick.icon .. ":13:13:0:0:64:64:5:59:5:59|t ") or ""
        return icon .. cfg.pick.name
    elseif cfg.mode == "favorite" then
        return "|cffffd240Random favorite|r"
    end
    return "|cff33f29eRandom mount|r"
end

local function mountPickEntries(includeOptions)
    local cfg = mountDB()
    local dot = function(on) return on and "|cff33f29e•|r " or "|cff586070•|r " end
    local entries = {
        { text = dot(cfg.mode ~= "favorite" and cfg.mode ~= "pick") .. "|cff33f29eRandom mount|r",
          tip = "Summons a random usable mount from your collection each time.",
          value = function() cfg.mode = "random"; cfg.pick = nil; UI.UpdateMountButton(); FP:Refresh() end },
        { text = dot(cfg.mode == "favorite") .. "|cffffd240Random favorite|r",
          tip = "Summons a random favorite mount (falls back to any usable mount if none favorited).",
          value = function() cfg.mode = "favorite"; cfg.pick = nil; UI.UpdateMountButton(); FP:Refresh() end },
    }
    local all = collectMounts()
    if #all > 0 then
        entries[#entries + 1] = { divider = true }
        for _, m in ipairs(all) do
            local picked = cfg.mode == "pick" and cfg.pick and cfg.pick.kind == m.kind and cfg.pick.id == m.id
            local iconTag = m.icon and ("|T" .. m.icon .. ":14:14:0:0:64:64:5:59:5:59|t ") or ""
            local epicTag = m.epic and " |cffa335ee[100%]|r" or ""
            local star = m.favorite and " |cffffd240*|r" or ""
            local mRef = m
            entries[#entries + 1] = {
                text = dot(picked) .. iconTag .. m.name .. epicTag .. star,
                id = (m.kind == "item") and m.id or nil,
                tip = (m.kind == "journal") and ("Always summon " .. m.name .. " when clicking the Mount button.") or nil,
                value = function()
                    cfg.mode = "pick"
                    cfg.pick = { kind = mRef.kind, id = mRef.id, name = mRef.name, icon = mRef.icon }
                    UI.UpdateMountButton()
                    FP:Refresh()
                end,
            }
        end
    else
        entries[#entries + 1] = { divider = true }
        entries[#entries + 1] = { text = "|cff8a909eNo mounts found yet|r", disabled = true }
    end
    if includeOptions then
        entries[#entries + 1] = { divider = true }
        entries[#entries + 1] = {
            text = dot(cfg.preferEpic ~= false) .. "Epic (100%) only when available",
            tip = "When on, Random mode only summons 100% epic mounts once you have riding skill & own one (uncheck for truly random including 60% mounts).",
            value = function() cfg.preferEpic = not (cfg.preferEpic ~= false); UI.UpdateMountButton(); FP:Refresh() end,
        }
        entries[#entries + 1] = {
            text = dot(cfg.onlyMounted) .. "Only show while mounted",
            value = function() cfg.onlyMounted = not cfg.onlyMounted; UI.UpdateMountButton(); FP:Refresh() end,
        }
        entries[#entries + 1] = {
            text = "|cff33f29eTravel Gear & Item Locks...|r",
            tip = "Auto-swap mount-speed gear (Carrot, Mithril Spurs, +5% gloves) on mount/dismount and protect items from selling or deleting.",
            value = function() if FP.Macros and FP.Macros.Show then FP.Macros.Show("travel") end end,
        }
        entries[#entries + 1] = {
            text = "Move / scale HUD (Edit Mode)",
            value = function() if FP.Layout then FP.Layout.ToggleMove() end end,
        }
        entries[#entries + 1] = {
            text = "Hide mount button  |cff8a909e(/ezgg mount)|r",
            value = function() cfg.shown = false; UI.UpdateMountButton(); FP:Refresh() end,
        }
    end
    return entries
end

local function hasUsableMount()
    for _, m in ipairs(collectMounts()) do
        if m.usable then return true end
    end
    return false
end

local function updateMountVisuals(previewing)
    if not mountBtn then return end
    local cfg = mountDB()
    local mounted = (IsMounted and IsMounted()) and true or false
    local inCombat = (InCombatLockdown and InCombatLockdown()) and true or false
    local usable = mounted or hasUsableMount()
    local wantShown = previewing or ((cfg.shown ~= false) and usable and (not cfg.onlyMounted or mounted))

    if not inCombat then
        mountBtn:SetShown(wantShown)
        pendingMountVis = false
    else
        pendingMountVis = true
    end
    if not wantShown and not previewing then return end

    -- Pick display icon: active mount when mounted, picked mount in pick mode, or last/default icon.
    local icon = DEFAULT_MOUNT_ICON
    local activeName
    if mounted and C_MountJournal and C_MountJournal.GetMountIDs and C_MountJournal.GetMountInfoByID then
        local ok, ids = pcall(C_MountJournal.GetMountIDs)
        for _, id in ipairs(ok and type(ids) == "table" and ids or {}) do
            local okI, name, _, ic, isActive = pcall(C_MountJournal.GetMountInfoByID, id)
            if okI and isActive then
                icon = ic or icon
                activeName = name
                lastMountIcon = icon
                break
            end
        end
    elseif cfg.mode == "pick" and cfg.pick and cfg.pick.icon then
        icon = cfg.pick.icon
    elseif lastMountIcon then
        icon = lastMountIcon
    else
        local all = collectMounts()
        if all[1] and all[1].icon then icon = all[1].icon end
    end
    mountBtn.icon:SetTexture(icon)
    mountBtn._activeMountName = activeName

    if mounted then
        if mountBtn._fpAccent then mountBtn._fpAccent:SetColorTexture(T.C.GOLD[1], T.C.GOLD[2], T.C.GOLD[3], 1) end
        T.SetBorderColor(mountBtn, T.C.GOLD)
        mountBtn.tag:SetText("|cffffd240DISMOUNT|r")
        mountBtn:SetAlpha(1)
    else
        if mountBtn._fpAccent then mountBtn._fpAccent:SetColorTexture(T.C.ACCENT[1], T.C.ACCENT[2], T.C.ACCENT[3], 1) end
        T.SetBorderColor(mountBtn, T.C.ACCENT_BORDER)
        mountBtn.tag:SetText("|cff33f29eMOUNT|r")
        mountBtn:SetAlpha(inCombat and 0.45 or 1)
    end
    if mountBtn._fitTag then mountBtn._fitTag() end
end

local function buildMountButton()
    if mountBtn then return mountBtn end
    if InCombatLockdown and InCombatLockdown() then pendingMountVis = true; return nil end
    local b = CreateFrame("Button", "EZGGMountButton", UIParent, "SecureActionButtonTemplate")
    b:SetSize(58, 58)
    b:SetFrameStrata("MEDIUM")
    b:SetClampedToScreen(true)
    b:SetMovable(true)
    b:EnableMouse(true)
    b:EnableMouseWheel(true)
    b:RegisterForDrag("LeftButton")
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetAttribute("useOnKeyDown", false)
    T.Backdrop(b, T.C.HUD_BG, T.C.ACCENT_BORDER, T.C.ACCENT)

    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 3, -5)
    b.icon:SetPoint("BOTTOMRIGHT", -3, 14)
    b.icon:SetTexCoord(0.09, 0.91, 0.09, 0.91)
    b.icon:SetTexture(DEFAULT_MOUNT_ICON)

    local tagBg = b:CreateTexture(nil, "OVERLAY")
    tagBg:SetPoint("BOTTOMLEFT", 1, 1)
    tagBg:SetPoint("BOTTOMRIGHT", -1, 1)
    tagBg:SetHeight(13)
    tagBg:SetColorTexture(0.04, 0.05, 0.08, 0.92)

    b.tag = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.tag:SetPoint("CENTER", tagBg, "CENTER", 0, 0)
    b.tag:SetWordWrap(false)
    local tagFont = "Fonts\\ARIALN.TTF"
    local function fitTag()
        local maxW = (b:GetWidth() or 58) - 6
        local sz = 9
        if not pcall(b.tag.SetFont, b.tag, tagFont, sz, "OUTLINE") then
            tagFont = select(1, b.tag:GetFont()) or "Fonts\\FRIZQT__.TTF"
            pcall(b.tag.SetFont, b.tag, tagFont, sz, "OUTLINE")
        end
        while sz > 6.5 and b.tag.GetStringWidth and b.tag:GetStringWidth() > maxW do
            sz = sz - 0.5
            pcall(b.tag.SetFont, b.tag, tagFont, sz, "OUTLINE")
        end
    end
    b._fitTag = fitTag
    b.tag:SetText("|cff33f29eMOUNT|r")
    fitTag()

    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 1, -3)
    hl:SetPoint("BOTTOMRIGHT", -1, 1)
    hl:SetColorTexture(1, 1, 1, 0.14)

    b:SetScript("OnDragStart", function(self)
        if InCombatLockdown and InCombatLockdown() then return end
        if (IsShiftKeyDown and IsShiftKeyDown()) and not (FP.db.counter and FP.db.counter.locked) then
            self._dragging = true
            self:StartMoving()
        end
    end)
    b:SetScript("OnDragStop", function(self)
        if not self._dragging then return end
        self._dragging = nil
        self._dragAt = GetTime and GetTime() or 0
        if InCombatLockdown and InCombatLockdown() then return end
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        if p then
            mountDB().point = { p, rp, math.floor(x + 0.5), math.floor(y + 0.5) }
            if FP.Layout then FP.Layout.SaveHUD("mountBtn", self) end
        end
    end)
    b:SetScript("OnMouseWheel", function(self, delta)
        if not (IsControlKeyDown and IsControlKeyDown()) then return end
        if InCombatLockdown and InCombatLockdown() then return end
        local cur = self:GetScale() or 1
        local nxt = math.floor((cur + delta * 0.05) * 100 + 0.5) / 100
        nxt = math.max(0.70, math.min(1.60, nxt))
        self:SetScale(nxt)
        if FP.Layout then FP.Layout.SaveHUD("mountBtn", self) end
    end)

    b:SetScript("PreClick", function(self, button)
        if button ~= "LeftButton" or self._dragging then
            if not (InCombatLockdown and InCombatLockdown()) then self:SetAttribute("type1", nil) end
            return
        end
        if self._dragAt and GetTime and (GetTime() - self._dragAt) < 0.2 then
            if not (InCombatLockdown and InCombatLockdown()) then self:SetAttribute("type1", nil) end
            return
        end
        local mounted = (IsMounted and IsMounted()) and true or false
        local inCombat = (InCombatLockdown and InCombatLockdown()) and true or false
        if mounted then
            if not inCombat then self:SetAttribute("type1", nil) end
            return
        end
        if inCombat then return end
        local m = chooseMount()
        if m and m.kind == "item" then
            lastMountKey = m.key
            lastMountIcon = m.icon
            self._pendingSummon = nil
            self:SetAttribute("type1", "macro")
            self:SetAttribute("macrotext1", "/use item:" .. m.id)
        else
            self._pendingSummon = m
            self:SetAttribute("type1", nil)
        end
    end)

    b:SetScript("PostClick", function(self, button)
        if self._dragAt and GetTime and (GetTime() - self._dragAt) < 0.2 then
            self._pendingSummon = nil
            return
        end
        if button == "RightButton" then
            UI.PickList(self, mountPickEntries(true), function(fn) fn() end)
            return
        end
        if button ~= "LeftButton" then return end
        if IsMounted and IsMounted() then
            self._pendingSummon = nil
            if Dismount then pcall(Dismount) end
            return
        end
        if InCombatLockdown and InCombatLockdown() then
            self._pendingSummon = nil
            return
        end
        local m = self._pendingSummon
        self._pendingSummon = nil
        if m and m.kind == "journal" and C_MountJournal and C_MountJournal.SummonByID then
            lastMountKey = m.key
            lastMountIcon = m.icon
            pcall(C_MountJournal.SummonByID, m.id)
        elseif not m and self:GetAttribute("type1") == nil then
            FP:Print("No usable mounts found in your Mount Journal or bags.")
        end
    end)

    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        local mounted = (IsMounted and IsMounted()) and true or false
        if mounted then
            GameTooltip:AddLine("Click to Dismount", 1, 0.82, 0.25)
            if self._activeMountName then
                GameTooltip:AddLine("Mounted on: " .. self._activeMountName, 0.85, 0.88, 0.94)
            end
        else
            GameTooltip:AddLine("Click to Mount Up", 0.20, 0.95, 0.62)
            local cfg = mountDB()
            local epicNote = (cfg.mode ~= "pick" and cfg.preferEpic ~= false) and " |cffa335ee(epic preferred)|r" or ""
            GameTooltip:AddLine("Mode: " .. mountModeLabel() .. epicNote, 0.90, 0.92, 0.96)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Right-click: pick mount or hide  ·  Shift+Drag: move  ·  Ctrl+Wheel: resize", 0.60, 0.65, 0.72, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)

    mountBtn = b
    if FP.Layout then
        FP.Layout.ApplyHUD("mountBtn", b)
    else
        b:SetPoint("CENTER", UIParent, "CENTER", 0, -200)
    end
    return b
end

function UI.UpdateMountButton()
    if not FP.db then return end
    local cfg = mountDB()
    if cfg.shown ~= false and not mountBtn then
        if not buildMountButton() then return end
    end
    updateMountVisuals(false)
end

if FP.Layout then
    FP.Layout.RegisterHUD({
        key = "mountBtn",
        label = "EZGG: Mount / Dismount",
        defaultPoint = { "CENTER", "CENTER", 0, -210 },
        legacyPoint = function() return FP.db and FP.db.mountBtn and FP.db.mountBtn.point end,
        getFrame = function() return buildMountButton() end,
        onSave = function(pt) if FP.db and pt then mountDB().point = pt end end,
        onReset = function() if FP.db then mountDB().point = nil end end,
        preview = function()
            if buildMountButton() then updateMountVisuals(true) end
        end,
        endPreview = function() updateMountVisuals(false) end,
    })
end

for _, ev in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_MOUNT_DISPLAY_CHANGED", "MOUNT_JOURNAL_USABILITY_CHANGED", "COMPANION_UPDATE", "PLAYER_REGEN_DISABLED" }) do
    FP:On(ev, function() FP:Schedule("mountbtn", 0.1, UI.UpdateMountButton) end)
end
FP:On("UNIT_AURA", function() FP:Schedule("mountbtn", 0.15, UI.UpdateMountButton) end, "player")
FP:On("PLAYER_REGEN_ENABLED", function()
    if pendingMountVis or mountBtn then UI.UpdateMountButton() end
end)

---------------------------------------------------------------------------
-- Profession Cooldown Pop-Up Bar (1-click Salt Shaker / Mooncloth / Transmute)
-- Appears automatically when all mats + tool are in bags and off cooldown,
-- supports multiple professions side-by-side, and disappears once crafted.
---------------------------------------------------------------------------
local profCDBar
local profCDButtons = {}
local dismissedProfCD = {}
local pendingProfCDVis = false
local PROF_CD_BTN = 56
local PROF_CD_GAP = 8
local PROF_CD_DEFAULT_ICON = "Interface\\Icons\\Trade_Engineering"

local function profCDDB()
    FP.db = FP.db or {}
    FP.db.profCDPopup = FP.db.profCDPopup or { shown = true }
    return FP.db.profCDPopup
end

local function profCDItemIcon(cd)
    local id = cd.outItem or cd.toolID
    if id then
        if C_Item and C_Item.GetItemIconByID then
            local ic = C_Item.GetItemIconByID(id)
            if ic then return ic end
        end
        if GetItemIcon then
            local ic = GetItemIcon(id)
            if ic then return ic end
        end
    end
    return PROF_CD_DEFAULT_ICON
end

local function buildProfCDBar()
    if profCDBar then return profCDBar end
    if InCombatLockdown and InCombatLockdown() then pendingProfCDVis = true; return nil end
    local bar = CreateFrame("Frame", "EZGGProfCDBar", UIParent)
    bar:SetSize(PROF_CD_BTN, PROF_CD_BTN)
    bar:SetFrameStrata("MEDIUM")
    bar:SetClampedToScreen(true)
    bar:SetMovable(true)
    bar:EnableMouse(false)

    for i = 1, 3 do
        local b = CreateFrame("Button", "EZGGProfCDButton" .. i, bar, "SecureActionButtonTemplate")
        b:SetSize(PROF_CD_BTN, PROF_CD_BTN)
        b:SetClampedToScreen(true)
        b:EnableMouse(true)
        b:RegisterForDrag("LeftButton")
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:SetAttribute("useOnKeyDown", false)
        T.Backdrop(b, T.C.HUD_BG, T.C.ACCENT_BORDER, T.C.ACCENT)

        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetPoint("TOPLEFT", 3, -5)
        b.icon:SetPoint("BOTTOMRIGHT", -3, 14)
        b.icon:SetTexCoord(0.09, 0.91, 0.09, 0.91)
        b.icon:SetTexture(PROF_CD_DEFAULT_ICON)

        local tagBg = b:CreateTexture(nil, "OVERLAY")
        tagBg:SetPoint("BOTTOMLEFT", 1, 1)
        tagBg:SetPoint("BOTTOMRIGHT", -1, 1)
        tagBg:SetHeight(13)
        tagBg:SetColorTexture(0.04, 0.05, 0.08, 0.92)

        b.tag = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.tag:SetPoint("CENTER", tagBg, "CENTER", 0, 0)
        b.tag:SetWordWrap(false)
        pcall(b.tag.SetFont, b.tag, "Fonts\\ARIALN.TTF", 9, "OUTLINE")
        b.tag:SetText("|cff33f29eCRAFT|r")

        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetPoint("TOPLEFT", 1, -3)
        hl:SetPoint("BOTTOMRIGHT", -1, 1)
        hl:SetColorTexture(1, 1, 1, 0.16)

        b:SetScript("OnDragStart", function(self)
            if InCombatLockdown and InCombatLockdown() then return end
            if (IsShiftKeyDown and IsShiftKeyDown()) and not (FP.db.counter and FP.db.counter.locked) then
                bar._dragging = true
                bar:StartMoving()
            end
        end)
        b:SetScript("OnDragStop", function()
            if not bar._dragging then return end
            bar._dragging = nil
            if InCombatLockdown and InCombatLockdown() then return end
            bar:StopMovingOrSizing()
            local p, _, rp, x, y = bar:GetPoint()
            if p then
                profCDDB().point = { p, rp, math.floor(x + 0.5), math.floor(y + 0.5) }
                if FP.Layout then FP.Layout.SaveHUD("profCD", bar) end
            end
        end)

        b:SetScript("PostClick", function(self, mouseBtn)
            local st = self._cdStatus
            if not st then return end
            if mouseBtn == "RightButton" then
                dismissedProfCD[st.cd.key] = true
                FP:Print(string.format("Hid %s pop-up for this session (still tracked in /ezgg craft).", st.cd.name))
                UI.UpdateProfCDButton()
                return
            end
            if not st.cd.useTool and FP.Crafting and FP.Crafting.CraftCooldown then
                FP.Crafting.CraftCooldown(st)
            end
            if C_Timer and C_Timer.After then
                C_Timer.After(0.6, function() UI.UpdateProfCDButton() end)
            end
        end)

        b:SetScript("OnEnter", function(self)
            local st = self._cdStatus
            if not (st and GameTooltip) then return end
            local cd = st.cd
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddDoubleLine(
                "|cff33f29eEZGG|r  |cffffffff" .. cd.name .. "|r",
                "|cff33f29e" .. (cd.cdLabel or "READY") .. "|r"
            )
            GameTooltip:AddLine(" ")
            GameTooltip:AddDoubleLine("|cff9aa4b4Profession|r", "|cffffffff" .. (cd.profName or "") .. "|r")
            for _, m in ipairs(st.mats or {}) do
                GameTooltip:AddDoubleLine("|cff9aa4b4" .. m.name .. "|r", string.format("|cff33f29e%d / %d in bags|r", m.bags or 0, m.need or 1))
            end
            if cd.needsMoonwell then
                GameTooltip:AddLine("|cffffd240Requires standing near a Moonwell.|r", 1, 0.85, 0.35, true)
            end
            GameTooltip:AddLine(" ")
            GameTooltip:AddDoubleLine("|cffffd240Left-Click|r", "|cffffffffCraft now|r")
            GameTooltip:AddDoubleLine("|cffffd240Right-Click|r", "|cffdce3eeDismiss for this session|r")
            GameTooltip:AddDoubleLine("|cffffd240Shift + Drag|r", "|cffdce3eeMove button|r")
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

        b:Hide()
        profCDButtons[i] = b
    end

    bar:Hide()
    profCDBar = bar
    if FP.Layout then
        FP.Layout.ApplyHUD("profCD", bar)
    else
        bar:SetPoint("CENTER", UIParent, "CENTER", 0, -142)
    end
    return bar
end

function UI.UpdateProfCDButton(previewMode)
    local cfg = profCDDB()
    local inCombat = (InCombatLockdown and InCombatLockdown()) and true or false
    local ready = {}
    if cfg.shown ~= false and not previewMode and FP.Crafting and FP.Crafting.ReadyCooldownActions then
        for _, st in ipairs(FP.Crafting.ReadyCooldownActions()) do
            if not dismissedProfCD[st.cd.key] then
                ready[#ready + 1] = st
            end
        end
    end

    local count = previewMode and 1 or math.min(#ready, #profCDButtons > 0 and #profCDButtons or 3)
    if count == 0 and not profCDBar then return end
    if inCombat then
        pendingProfCDVis = true
        return
    end
    if count > 0 and not profCDBar then
        if not buildProfCDBar() then return end
    end
    if not profCDBar then return end
    pendingProfCDVis = false

    if count == 0 then
        for _, b in ipairs(profCDButtons) do
            b._cdStatus = nil
            b:Hide()
        end
        profCDBar:Hide()
        return
    end

    local totalW = count * PROF_CD_BTN + (count - 1) * PROF_CD_GAP
    profCDBar:SetSize(totalW, PROF_CD_BTN)
    for i = 1, #profCDButtons do
        local b = profCDButtons[i]
        if i <= count then
            b:ClearAllPoints()
            b:SetPoint("LEFT", profCDBar, "LEFT", (i - 1) * (PROF_CD_BTN + PROF_CD_GAP), 0)
            if b._fpAccent then b._fpAccent:SetColorTexture(T.C.ACCENT[1], T.C.ACCENT[2], T.C.ACCENT[3], 1) end
            T.SetBorderColor(b, T.C.ACCENT_BORDER)
            if previewMode then
                b._cdStatus = nil
                b:SetAttribute("type1", nil)
                b:SetAttribute("item1", nil)
                b.icon:SetTexture(PROF_CD_DEFAULT_ICON)
                b.tag:SetText("|cff33f29eCRAFT|r")
            else
                local st = ready[i]
                local cd = st.cd
                b._cdStatus = st
                b.icon:SetTexture(profCDItemIcon(cd))
                b.tag:SetText("|cff33f29e" .. (cd.shortLabel or "CRAFT") .. "|r")
                if cd.useTool and (st.activeToolID or cd.toolID) then
                    b:SetAttribute("type1", "item")
                    b:SetAttribute("item1", "item:" .. (st.activeToolID or cd.toolID))
                else
                    b:SetAttribute("type1", nil)
                    b:SetAttribute("item1", nil)
                end
            end
            b:Show()
        else
            b._cdStatus = nil
            b:SetAttribute("type1", nil)
            b:SetAttribute("item1", nil)
            b:Hide()
        end
    end
    profCDBar:Show()
end

if FP.Layout then
    FP.Layout.RegisterHUD({
        key = "profCD",
        label = "EZGG: Profession CD Pop-Up",
        defaultPoint = { "CENTER", "CENTER", 0, -142 },
        legacyPoint = function() return FP.db and FP.db.profCDPopup and FP.db.profCDPopup.point end,
        getFrame = function() return buildProfCDBar() end,
        onSave = function(pt) if FP.db and pt then profCDDB().point = pt end end,
        onReset = function() if FP.db then profCDDB().point = nil end end,
        preview = function() UI.UpdateProfCDButton(true) end,
        endPreview = function() UI.UpdateProfCDButton(false) end,
    })
end

FP:On("PLAYER_REGEN_ENABLED", function()
    if pendingProfCDVis then UI.UpdateProfCDButton() end
end)

---------------------------------------------------------------------------
-- Fast Skinning Prompt (pops up when a skinnable corpse is in interact range)
-- Works IN COMBAT & out of combat using Blizzard's Soft-Interact + Interact Key.
---------------------------------------------------------------------------
local skinPrompt
local skinHasProf, skinProfDirty = false, true
local skinBindingMode = false
local skinCastingUntil = 0
local SKIN_ICON = "Interface\\Icons\\INV_Misc_Pelt_Wolf_01"
local SKINNING_KNIFE_IDS = { 7005, 12709, 19901 } -- Skinning Knife, Finkle's Skinner, Zulian Slicer

local function skinDB()
    FP.db = FP.db or {}
    FP.db.skinPrompt = FP.db.skinPrompt or { shown = true }
    return FP.db.skinPrompt
end

local SKINNING_SPELLS = { 8613, 8617, 8618, 10768 }

local function playerHasSkinningKnife()
    local getCount = (C_Item and C_Item.GetItemCount) or GetItemCount
    if getCount then
        for _, id in ipairs(SKINNING_KNIFE_IDS) do
            local ok, n = pcall(getCount, id, false)
            if ok and type(n) == "number" and n > 0 then return true end
        end
    end
    if IsEquippedItem then
        for _, id in ipairs(SKINNING_KNIFE_IDS) do
            local ok, eq = pcall(IsEquippedItem, id)
            if ok and eq then return true end
        end
    end
    if FP.Items and FP.Items.CountAll and FP.Items.BagIDs then
        local counts = FP.Items.CountAll(FP.Items.BagIDs())
        for _, id in ipairs(SKINNING_KNIFE_IDS) do
            if (counts[id] or 0) > 0 then return true end
        end
        -- Fallback for custom Forever skinning knives by name
        local getName = (C_Item and C_Item.GetItemNameByID) or GetItemInfo
        if getName then
            for id, cnt in pairs(counts) do
                if cnt > 0 then
                    local okN, nm = pcall(getName, id)
                    if okN and type(nm) == "string" and nm:lower():find("skinning knife", 1, true) then
                        return true
                    end
                end
            end
        end
    end
    return false
end

local function playerHasSkinning()
    if not skinProfDirty and skinHasProf then return true end
    -- Fast, always-ready check: Classic/Forever Skinning passive spell ranks
    if IsSpellKnown then
        for _, sid in ipairs(SKINNING_SPELLS) do
            local okS, known = pcall(IsSpellKnown, sid)
            if okS and known then
                skinHasProf = true
                skinProfDirty = false
                return true
            end
        end
    end
    if not skinProfDirty then return skinHasProf end
    local foundAnyProf = false
    skinHasProf = false
    if GetProfessions and GetProfessionInfo then
        local idx = { GetProfessions() }
        for i = 1, 6 do
            if idx[i] then
                foundAnyProf = true
                local ok, name, _, _, _, _, _, skillLine = pcall(GetProfessionInfo, idx[i])
                if ok and (skillLine == 393 or (type(name) == "string" and name:lower() == "skinning")) then
                    skinHasProf = true
                    skinProfDirty = false
                    return true
                end
            end
        end
    end
    if not skinHasProf and GetNumSkillLines and GetSkillLineInfo then
        local nSkills = GetNumSkillLines() or 0
        if nSkills > 0 then foundAnyProf = true end
        for i = 1, nSkills do
            local ok, name, isHeader = pcall(GetSkillLineInfo, i)
            if ok and not isHeader and type(name) == "string" and name:lower() == "skinning" then
                skinHasProf = true
                skinProfDirty = false
                return true
            end
        end
    end
    -- Only cache a negative result once professions/skill lines have actually loaded!
    if foundAnyProf then skinProfDirty = false end
    return skinHasProf
end

local function formatBindKey(k)
    if not k or k == "" then return nil end
    local short = k
        :gsub("MOUSEWHEELDOWN", "MWHEELDN")
        :gsub("MOUSEWHEELUP", "MWHEELUP")
        :gsub("BUTTON3", "MID-BTN")
        :gsub("BUTTON4", "MB4")
        :gsub("BUTTON5", "MB5")
        :gsub("SHIFT%-", "S-")
        :gsub("CTRL%-", "C-")
        :gsub("ALT%-", "A-")
    return short
end

local NON_SKINNABLE_CREATURE_TYPES = {
    ["humanoid"] = true, ["mechanical"] = true, ["elemental"] = true,
    ["undead"] = true, ["giant"] = true, ["totem"] = true,
}

local function isUnitSkinnable(unit)
    if not (unit and UnitExists and UnitExists(unit)) then return false, nil end
    if UnitIsPlayer and UnitIsPlayer(unit) then return false, nil end
    if UnitIsFriend then
        local okF, fr = pcall(UnitIsFriend, "player", unit)
        if okF and not (issecretvalue and issecretvalue(fr)) and fr then return false, nil end
    end
    if not (UnitIsDead and UnitIsDead(unit)) then return false, nil end
    -- Skip corpses that still have unlooted items (yours OR another party member's loot)!
    if CanLootUnit and UnitGUID then
        local okG, guid = pcall(UnitGUID, unit)
        if okG and type(guid) == "string" and not (issecretvalue and issecretvalue(guid)) then
            local okL, hasLoot = pcall(CanLootUnit, guid)
            if okL and not (issecretvalue and issecretvalue(hasLoot)) and hasLoot then
                return false, nil
            end
        end
    end
    -- Keep prompt tightly scoped to actual skinning reach (~9.9 yd) out of combat so
    -- distant soft-interact or targeted corpses don't pop the button prematurely.
    local inC = InCombatLockdown and InCombatLockdown()
    if unit ~= "softinteract" and inC then return false, nil end
    if not inC and CheckInteractDistance then
        local ok3, c3 = pcall(CheckInteractDistance, unit, 3)
        if ok3 and not c3 then return false, nil end
    end
    local tip = C_TooltipInfo and C_TooltipInfo.GetUnit and select(2, pcall(C_TooltipInfo.GetUnit, unit))
    local skinWord = (_G.UNIT_SKINNABLE_LEATHER and tostring(_G.UNIT_SKINNABLE_LEATHER):lower()) or "skinnable"
    local matched = false
    local readableLines = 0
    if type(tip) == "table" and type(tip.lines) == "table" then
        for _, line in ipairs(tip.lines) do
            local txt = line and line.leftText
            if txt and not (issecretvalue and issecretvalue(txt)) and type(txt) == "string" then
                readableLines = readableLines + 1
                local low = txt:lower()
                if low == "skinnable" or low == skinWord or low:find("skinnable", 1, true) then
                    -- Skip red "Skinnable" (skill too low to skin this mob)
                    local col = line.leftColor
                    if col and col.r and col.g and col.b and col.r > 0.8 and col.g < 0.25 and col.b < 0.25 then
                        return false, nil
                    end
                    matched = true
                    break
                end
            end
        end
    end
    -- Midnight 12.0 instance/softinteract fallback: inside dungeons & raids (e.g. UBRS),
    -- C_TooltipInfo.GetUnit("softinteract") returns nil or secret lines. Since WoW's own
    -- softinteract ONLY locks onto dead corpses that are currently interactable (loot/skin),
    -- allow it ONLY when it isn't tap-denied, has no unlooted items, and isn't a non-skinnable type!
    if not matched then
        if readableLines > 0 or unit ~= "softinteract" then
            return false, nil
        end
        if UnitIsTapDenied then
            local okT, tapDenied = pcall(UnitIsTapDenied, unit)
            if okT and not (issecretvalue and issecretvalue(tapDenied)) and tapDenied then
                return false, nil
            end
        end
        if UnitCreatureType then
            local okCT, ctype = pcall(UnitCreatureType, unit)
            if okCT and type(ctype) == "string" and not (issecretvalue and issecretvalue(ctype)) then
                if NON_SKINNABLE_CREATURE_TYPES[ctype:lower()] then
                    return false, nil
                end
            end
        end
    end
    local rawName = UnitName and select(2, pcall(UnitName, unit))
    if issecretvalue and issecretvalue(rawName) then rawName = nil end
    return true, (type(rawName) == "string" and rawName ~= "") and rawName or "Nearby Corpse"
end

local function detectSkinnableCorpse()
    local ok, name = isUnitSkinnable("softinteract")
    if ok then return name, "softinteract" end
    ok, name = isUnitSkinnable("target")
    if ok then return name, "target" end
    return nil, nil
end

local function buildSkinPrompt()
    if skinPrompt then return skinPrompt end
    local f = CreateFrame("Button", "EZGGSkinPrompt", UIParent)
    f:SetSize(196, 46)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:EnableMouseWheel(true)
    f:RegisterForDrag("LeftButton")
    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    T.Backdrop(f, T.C.HUD_BG, T.C.ACCENT_BORDER, T.C.ACCENT)

    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(30, 30)
    f.icon:SetPoint("LEFT", 8, -1)
    f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.icon:SetTexture(SKIN_ICON)

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.title:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 8, -1)
    f.title:SetPoint("RIGHT", -8, 0)
    f.title:SetJustifyH("LEFT")
    f.title:SetWordWrap(false)
    pcall(f.title.SetFont, f.title, "Fonts\\FRIZQT__.TTF", 12, "OUTLINE")

    f.sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.sub:SetPoint("BOTTOMLEFT", f.icon, "BOTTOMRIGHT", 8, 1)
    f.sub:SetPoint("RIGHT", -8, 0)
    f.sub:SetJustifyH("LEFT")
    f.sub:SetWordWrap(false)

    local hl = f:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 1, -3)
    hl:SetPoint("BOTTOMRIGHT", -1, 1)
    hl:SetColorTexture(1, 1, 1, 0.10)

    local function stopBinding()
        skinBindingMode = false
        f:SetScript("OnKeyDown", nil)
        if f.EnableKeyboard then f:EnableKeyboard(false) end
        UI.UpdateSkinPrompt()
    end

    local function captureKey(key)
        if not skinBindingMode then return end
        if key == "ESCAPE" then
            stopBinding()
            FP:Print("Cancelled skinning keybind.")
            return
        end
        if key == "LSHIFT" or key == "RSHIFT" or key == "LCTRL" or key == "RCTRL" or key == "LALT" or key == "RALT" then
            return
        end
        local mods = ""
        if IsShiftKeyDown and IsShiftKeyDown() then mods = mods .. "SHIFT-" end
        if IsControlKeyDown and IsControlKeyDown() then mods = mods .. "CTRL-" end
        if IsAltKeyDown and IsAltKeyDown() then mods = mods .. "ALT-" end
        local fullKey = mods .. key
        skinBindingMode = false
        f:SetScript("OnKeyDown", nil)
        if f.EnableKeyboard then f:EnableKeyboard(false) end
        if FP.Tweaks and FP.Tweaks.EnableFastSkinning then
            FP.Tweaks.EnableFastSkinning(fullKey)
        end
        UI.UpdateSkinPrompt()
    end

    -- IMPORTANT: NEVER set OnKeyDown at build time! In WoW, SetScript("OnKeyDown")
    -- implicitly calls EnableKeyboard(true) and swallows WASD/movement/keybinds!
    if f.EnableKeyboard then f:EnableKeyboard(false) end
    f:SetScript("OnHide", function()
        if skinBindingMode then
            skinBindingMode = false
            f:SetScript("OnKeyDown", nil)
            if f.EnableKeyboard then f:EnableKeyboard(false) end
        end
    end)
    f:SetScript("OnMouseWheel", function(_, delta)
        if skinBindingMode then
            captureKey(delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN")
        end
    end)
    f:SetScript("OnClick", function(_, mouseBtn)
        if skinBindingMode then
            if mouseBtn == "MiddleButton" then captureKey("BUTTON3") end
            return
        end
        if InCombatLockdown and InCombatLockdown() then
            local k = formatBindKey(GetBindingKey and GetBindingKey("INTERACTTARGET"))
            FP:Print(k and ("Tap |cffffd240[" .. k .. "]|r to skin immediately!") or "Bind an Interact Key right after combat (/ezgg skin F).")
            return
        end
        if mouseBtn == "RightButton" or not (GetBindingKey and GetBindingKey("INTERACTTARGET")) then
            skinBindingMode = true
            f:SetScript("OnKeyDown", function(_, key) captureKey(key) end)
            if f.EnableKeyboard then f:EnableKeyboard(true) end
            f.title:SetText("|cffffd240PRESS SKIN KEY...|r")
            f.sub:SetText("|cff9aa4b4Key, MB4/5, or Wheel (Esc cancels)|r")
            return
        end
        -- Left-click when already bound: ensure wide Soft-Interact + Fast Auto-Loot are enabled and remind key!
        if FP.Tweaks and FP.Tweaks.EnableFastSkinning then
            FP.Tweaks.EnableFastSkinning(nil)
        end
    end)

    f:SetScript("OnDragStart", function(self)
        if (IsShiftKeyDown and IsShiftKeyDown()) and not (FP.db.counter and FP.db.counter.locked) then
            self._dragging = true
            self:StartMoving()
        end
    end)
    f:SetScript("OnDragStop", function(self)
        if not self._dragging then return end
        self._dragging = nil
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        if p then
            skinDB().point = { p, rp, math.floor(x + 0.5), math.floor(y + 0.5) }
            if FP.Layout then FP.Layout.SaveHUD("skinPrompt", self) end
        end
    end)

    f:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        local k = formatBindKey(GetBindingKey and GetBindingKey("INTERACTTARGET"))
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddDoubleLine("|cff33f29eEZGG|r  |cffffffffFast Skinning|r", k and ("|cffffd240[" .. k .. "]|r") or "|cffffd240UNBOUND|r")
        GameTooltip:AddLine(" ")
        if k then
            GameTooltip:AddDoubleLine("|cffffd240Press [" .. k .. "]|r", "|cff33f29eSkin corpse instantly (works in combat!)|r")
            GameTooltip:AddDoubleLine("|cffffd240Right-Click|r", "|cffdce3eeChange key (F, Mouse Wheel, MB4/MB5)|r")
        else
            GameTooltip:AddDoubleLine("|cffffd240Click|r", "|cff33f29eBind a Fast-Skin key (F, Mouse Wheel, MB4/MB5)|r")
        end
        GameTooltip:AddDoubleLine("|cffffd240Shift + Drag|r", "|cffdce3eeMove prompt|r")
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    f:Hide()
    skinPrompt = f
    if FP.Layout then
        FP.Layout.ApplyHUD("skinPrompt", f)
    else
        f:SetPoint("CENTER", UIParent, "CENTER", 0, -96)
    end
    return f
end

function UI.DebugSkinPrompt()
    local cfg = skinDB()
    skinProfDirty = true
    local hasProf = playerHasSkinning()
    local hasKnife = playerHasSkinningKnife()
    local inC = (InCombatLockdown and InCombatLockdown()) and true or false
    local sti = (C_CVar and C_CVar.GetCVar and C_CVar.GetCVar("SoftTargetInteract")) or (GetCVar and GetCVar("SoftTargetInteract")) or "?"
    local key = (GetBindingKey and GetBindingKey("INTERACTTARGET")) or "none"
    FP:Print(string.format("Skin Debug: shown=%s | prof=%s | knife=%s | combat=%s | SoftTarget=%s | key=%s",
        tostring(cfg.shown ~= false), tostring(hasProf), tostring(hasKnife), tostring(inC), tostring(sti), tostring(key)))
    for _, u in ipairs({ "softinteract", "target" }) do
        local ex = UnitExists and UnitExists(u) and true or false
        local dead = ex and UnitIsDead and UnitIsDead(u) and true or false
        local d2, d3 = "n/a", "n/a"
        if ex and not inC and CheckInteractDistance then
            local ok2, v2 = pcall(CheckInteractDistance, u, 2)
            local ok3, v3 = pcall(CheckInteractDistance, u, 3)
            d2 = ok2 and tostring(v2) or "err"
            d3 = ok3 and tostring(v3) or "err"
        end
        local lines = {}
        if ex and C_TooltipInfo and C_TooltipInfo.GetUnit then
            local okT, tip = pcall(C_TooltipInfo.GetUnit, u)
            if okT and tip and tip.lines then
                for _, ln in ipairs(tip.lines) do
                    local t = ln and ln.leftText
                    if type(t) == "string" and not (issecretvalue and issecretvalue(t)) then
                        local c = ln.leftColor
                        local rgb = (c and c.r) and string.format("(%.1f,%.1f,%.1f)", c.r, c.g or 0, c.b or 0) or ""
                        lines[#lines + 1] = t .. rgb
                    end
                end
            end
        end
        local hasLootStr, tapStr, ctypeStr = "n/a", "n/a", "n/a"
        if ex and CanLootUnit and UnitGUID then
            local okG, guid = pcall(UnitGUID, u)
            if okG and type(guid) == "string" and not (issecretvalue and issecretvalue(guid)) then
                local okL, hl, cl = pcall(CanLootUnit, guid)
                if okL then hasLootStr = tostring(hl) .. "/" .. tostring(cl) end
            else
                hasLootStr = "secret-guid"
            end
        end
        if ex and UnitIsTapDenied then
            local okTD, td = pcall(UnitIsTapDenied, u)
            if okTD then tapStr = (issecretvalue and issecretvalue(td)) and "secret" or tostring(td) end
        end
        if ex and UnitCreatureType then
            local okCT, ct = pcall(UnitCreatureType, u)
            if okCT then ctypeStr = (issecretvalue and issecretvalue(ct)) and "secret" or tostring(ct) end
        end
        local okS, nm = isUnitSkinnable(u)
        FP:Print(string.format("  [%s] exists=%s dead=%s d3=%s loot=%s tap=%s type=%s skin=%s(%s) | tip: %s",
            u, tostring(ex), tostring(dead), d3, hasLootStr, tapStr, ctypeStr, tostring(okS), tostring(nm or "-"),
            #lines > 0 and table.concat(lines, " / ") or "none"))
    end
end

function UI.UpdateSkinPrompt(previewMode)
    local cfg = skinDB()
    if skinBindingMode and skinPrompt then
        skinPrompt:Show()
        return
    end
    local nowT = GetTime and GetTime() or 0
    local mobName
    if previewMode then
        mobName = "Timber Wolf"
    elseif cfg.shown ~= false and playerHasSkinning() and playerHasSkinningKnife() and nowT >= skinCastingUntil then
        mobName = detectSkinnableCorpse()
    end
    if not mobName then
        if skinPrompt then skinPrompt:Hide() end
        return
    end
    local f = buildSkinPrompt()
    local ar, ag, ab = 0.20, 0.95, 0.62
    if T.AccentRGB then ar, ag, ab = T.AccentRGB() end
    if f._fpAccent then f._fpAccent:SetColorTexture(ar, ag, ab, 1) end
    T.SetBorderColor(f, T.C.ACCENT_BORDER)
    local k = formatBindKey(GetBindingKey and GetBindingKey("INTERACTTARGET"))
    if k then
        f.title:SetText("|cffffd240PRESS [" .. k .. "]|r |cff33f29eSKIN!|r")
    else
        f.title:SetText("|cffffd240CLICK TO SET SKIN KEY|r")
    end
    f.sub:SetText("|cffffffff" .. mobName .. "|r")
    f:Show()
end
UI._IsUnitSkinnable = isUnitSkinnable
UI._HasSkinningKnife = playerHasSkinningKnife

-- Reusable 1-click keybind capture for INTERACTTARGET (used in Tweaks & Settings).
function UI.FormatBindKey(k) return formatBindKey(k) end
function UI.AttachInteractKeyCapture(btn, onChanged)
    if not btn then return end
    local capturing = false
    btn:EnableMouseWheel(true)
    local function finish(key)
        capturing = false
        btn:SetScript("OnKeyDown", nil)
        if btn.EnableKeyboard then btn:EnableKeyboard(false) end
        if key and key ~= "ESCAPE" and FP.Tweaks and FP.Tweaks.EnableFastSkinning then
            FP.Tweaks.EnableFastSkinning(key)
        elseif key == "ESCAPE" then
            FP:Print("Cancelled skinning keybind.")
        end
        if onChanged then onChanged() end
    end
    local function capture(key)
        if not capturing then return end
        if key == "ESCAPE" then finish("ESCAPE"); return end
        if key == "LSHIFT" or key == "RSHIFT" or key == "LCTRL" or key == "RCTRL" or key == "LALT" or key == "RALT" then return end
        local mods = ""
        if IsShiftKeyDown and IsShiftKeyDown() then mods = mods .. "SHIFT-" end
        if IsControlKeyDown and IsControlKeyDown() then mods = mods .. "CTRL-" end
        if IsAltKeyDown and IsAltKeyDown() then mods = mods .. "ALT-" end
        finish(mods .. key)
    end
    -- Only attach OnKeyDown while actively capturing so WASD/keys are never swallowed!
    if btn.EnableKeyboard then btn:EnableKeyboard(false) end
    btn:HookScript("OnHide", function()
        if capturing then
            capturing = false
            btn:SetScript("OnKeyDown", nil)
            if btn.EnableKeyboard then btn:EnableKeyboard(false) end
        end
    end)
    btn:SetScript("OnMouseWheel", function(_, delta)
        if capturing then capture(delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN") end
    end)
    btn:SetScript("OnClick", function(_, mouseBtn)
        if InCombatLockdown and InCombatLockdown() then
            FP:Print("Can't change keybinds during combat. Try right after combat!")
            return
        end
        if capturing then
            if mouseBtn == "MiddleButton" then capture("BUTTON3") else finish("ESCAPE") end
            return
        end
        capturing = true
        btn:SetScript("OnKeyDown", function(_, key) capture(key) end)
        if btn.EnableKeyboard then btn:EnableKeyboard(true) end
        btn:SetText("|cffffd240Press any key...|r")
    end)
end

if FP.Layout then
    FP.Layout.RegisterHUD({
        key = "skinPrompt",
        label = "EZGG: Fast Skinning Prompt",
        defaultPoint = { "CENTER", "CENTER", 0, -96 },
        legacyPoint = function() return FP.db and FP.db.skinPrompt and FP.db.skinPrompt.point end,
        getFrame = function() return buildSkinPrompt() end,
        onSave = function(pt) if FP.db and pt then skinDB().point = pt end end,
        onReset = function() if FP.db then skinDB().point = nil end end,
        preview = function() UI.UpdateSkinPrompt(true) end,
        endPreview = function() UI.UpdateSkinPrompt(false) end,
    })
end

local skinRangeTicker
local function hasDeadCandidate()
    for _, u in ipairs({ "softinteract", "target" }) do
        if UnitExists and UnitExists(u)
            and not (UnitIsPlayer and UnitIsPlayer(u))
            and UnitIsDead and UnitIsDead(u) then
            return true
        end
    end
    return false
end

local function ensureDeadTargetWatcher()
    if hasDeadCandidate() and skinDB().shown ~= false and playerHasSkinning() and playerHasSkinningKnife() then
        if not skinRangeTicker and C_Timer and C_Timer.NewTicker then
            skinRangeTicker = C_Timer.NewTicker(0.25, function()
                if not hasDeadCandidate() then
                    if skinRangeTicker then skinRangeTicker:Cancel(); skinRangeTicker = nil end
                    UI.UpdateSkinPrompt(false)
                    return
                end
                UI.UpdateSkinPrompt(false)
            end)
        end
    elseif skinRangeTicker then
        skinRangeTicker:Cancel()
        skinRangeTicker = nil
    end
end

for _, ev in ipairs({ "PLAYER_SOFT_INTERACT_CHANGED", "PLAYER_TARGET_CHANGED", "UPDATE_BINDINGS", "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_STOPPED_MOVING" }) do
    FP:On(ev, function()
        FP:Schedule("skinprompt", 0.05, function()
            UI.UpdateSkinPrompt(false)
            ensureDeadTargetWatcher()
        end)
    end)
end
-- Corpse loot->skinnable transition can lag slightly after LOOT_CLOSED; check on dynamic flags + 3 quick ticks.
FP:On("UNIT_DYNAMIC_FLAGS", function(_, unit)
    if unit == "target" or unit == "softinteract" then
        FP:Schedule("skinprompt", 0.05, function() UI.UpdateSkinPrompt(false) end)
    end
end)
FP:On("LOOT_CLOSED", function()
    FP:Schedule("skinprompt", 0.08, function() UI.UpdateSkinPrompt(false); ensureDeadTargetWatcher() end)
    if C_Timer and C_Timer.After then
        C_Timer.After(0.35, function() UI.UpdateSkinPrompt(false); ensureDeadTargetWatcher() end)
        C_Timer.After(0.85, function() UI.UpdateSkinPrompt(false); ensureDeadTargetWatcher() end)
    end
end)
FP:On("SKILL_LINES_CHANGED", function()
    skinProfDirty = true
    FP:Schedule("skinprompt", 0.2, function() UI.UpdateSkinPrompt(false) end)
end)
FP:On("UNIT_SPELLCAST_START", function(_, unit, _, spellID)
    if unit == "player" and (spellID == 8613 or spellID == 8617 or spellID == 8618 or spellID == 10768) then
        skinCastingUntil = (GetTime and GetTime() or 0) + 1.8
        if skinPrompt then skinPrompt:Hide() end
    end
end)
FP:On("PLAYER_REGEN_ENABLED", function()
    if skinPrompt then
        UI.UpdateSkinPrompt(false)
    end
end)
FP:On("PLAYER_LOGIN", function()
    skinProfDirty = true
    FP:Schedule("skinprompt", 1.5, function() UI.UpdateSkinPrompt(false) end)
end)

---------------------------------------------------------------------------
-- Quick Potion & Consumable Bar (2 or 4 compact combat-safe buttons)
---------------------------------------------------------------------------
local POT_BTN = 40
local POT_GAP = 4
local POT_PAD = 6
local POT_EMPTY_ICON = "Interface\\PaperDollInfoFrame\\Character-Plus"

local HEAL_POT_IDS = { 13446, 18839, 17348, 3928, 17349, 1710, 929, 858, 118 }
local MANA_POT_IDS = { 13444, 18841, 17351, 13443, 17352, 6149, 3827, 3385, 2455 }
local BANDAGE_IDS  = { 14530, 19307, 20066, 14529, 8545, 8544, 6451, 6450, 3531, 3530, 2581, 1251 }

local POT_AUTO_META = {
    heal    = { label = "Auto: Best Healing Potion", short = "HP",  icon = "Interface\\Icons\\INV_Potion_54" },
    mana    = { label = "Auto: Best Mana Potion",    short = "MP",  icon = "Interface\\Icons\\INV_Potion_76" },
    bandage = { label = "Auto: Best Bandage",        short = "BND", icon = "Interface\\Icons\\INV_Misc_Bandage_12" },
    food    = { label = "Auto: Best Food / Buff",    short = "FD",  icon = "Interface\\Icons\\INV_Misc_Food_15" },
}

local function playerUsesMana()
    local cls
    if UnitClass then _, cls = UnitClass("player") end
    return cls ~= "WARRIOR" and cls ~= "ROGUE"
end

local POT_MAX_SLOTS = 8
local POT_COUNTS = { 2, 4, 6, 8 }

local function potDB()
    FP.db.potionBar = FP.db.potionBar or {}
    local c = FP.db.potionBar
    if c.shown == nil then c.shown = true end
    if c.count ~= 2 and c.count ~= 4 and c.count ~= 6 and c.count ~= 8 then c.count = 8 end
    if c.collapseExtra == nil then c.collapseExtra = true end
    -- useClick: "right" (Right-click uses like bags, Left-click edits), "left" (action-bar style), "both" (either uses, Shift+Right edits)
    if c.useClick ~= "right" and c.useClick ~= "left" and c.useClick ~= "both" then c.useClick = "right" end
    -- layout: "row" (horizontal), "col" (vertical), "grid" (2 rows for 4/6/8 slots)
    if not c.layout then
        c.layout = c.vertical and "col" or "row"
    end
    c.vertical = (c.layout == "col")
    c.swapBack = c.swapBack or {}
    if type(c.slots) ~= "table" then
        if playerUsesMana() then
            c.slots = {
                [1] = { kind = "auto", auto = "heal" },
                [2] = { kind = "auto", auto = "mana" },
                [3] = { kind = "auto", auto = "bandage" },
                [4] = { kind = "auto", auto = "food" },
            }
        else
            c.slots = {
                [1] = { kind = "auto", auto = "heal" },
                [2] = { kind = "auto", auto = "bandage" },
                [3] = { kind = "auto", auto = "food" },
            }
        end
    end
    return c
end

local function itemHasUseEffect(id, link, invSlot, bag, slot)
    local getSpell = (C_Item and C_Item.GetItemSpell) or GetItemSpell
    if getSpell then
        local ok, sName, sID = pcall(getSpell, link or id)
        if ok and ((type(sName) == "string" and sName ~= "") or (type(sID) == "number" and sID > 0)) then
            return true
        end
        if link and id then
            local ok2, sName2, sID2 = pcall(getSpell, id)
            if ok2 and ((type(sName2) == "string" and sName2 ~= "") or (type(sID2) == "number" and sID2 > 0)) then
                return true
            end
        end
    end
    -- Fallback for WoW: Forever custom on-use gear whose spell isn't returned by GetItemSpell yet
    if C_TooltipInfo then
        local tip
        if invSlot and C_TooltipInfo.GetInventoryItem then
            local ok, t = pcall(C_TooltipInfo.GetInventoryItem, "player", invSlot)
            if ok then tip = t end
        elseif bag and slot and C_TooltipInfo.GetBagItem then
            local ok, t = pcall(C_TooltipInfo.GetBagItem, bag, slot)
            if ok then tip = t end
        end
        if tip and tip.lines then
            for _, line in ipairs(tip.lines) do
                local txt = line and line.leftText
                if txt and not (issecretvalue and issecretvalue(txt)) and type(txt) == "string" then
                    if txt:find("^Use:") or txt:find("^USE:") then return true end
                end
            end
        end
    end
    return false
end

local function bagConsumables()
    local byID, list = {}, {}
    local getInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local getSpell = (C_Item and C_Item.GetItemSpell) or GetItemSpell
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        local n = C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerNumSlots(bag) or 0
        for slot = 1, n do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local id = info and info.itemID
            if id then
                local existing = byID[id]
                if existing then
                    existing.count = existing.count + (info.stackCount or 1)
                else
                    local equipLoc, icon, classID, subClassID
                    if getInstant then
                        local _, _, _, el, ic, cid, scid = getInstant(id)
                        equipLoc, icon, classID, subClassID = el, ic, cid, scid
                    end
                    local link = info.hyperlink
                    local hasUse = itemHasUseEffect(id, link, nil, bag, slot)
                    -- Include Consumables (classID 0) and any item with a Use effect
                    if classID == 0 or hasUse then
                        local gName, gIlvl
                        if getInfo then
                            local nm, _, _, lv = getInfo(id)
                            gName, gIlvl = nm, lv
                        end
                        local name = (type(link) == "string" and link:match("%[(.-)%]"))
                            or gName
                            or (FP.Items and FP.Items.Name and FP.Items.Name(id))
                            or ("Item " .. id)
                        local isEquip = (type(equipLoc) == "string" and equipLoc ~= "" and equipLoc ~= "INVTYPE_BAG" and equipLoc ~= "INVTYPE_NON_EQUIP_IGNORE")
                        local entry = {
                            id = id, link = link, name = name, icon = icon or info.iconFileID,
                            count = info.stackCount or 1, classID = classID, subClassID = subClassID,
                            equipLoc = equipLoc, isEquip = isEquip, hasUse = hasUse,
                            ilvl = tonumber(gIlvl) or 0,
                        }
                        byID[id] = entry
                        list[#list + 1] = entry
                    end
                end
            end
        end
    end
    table.sort(list, function(a, b) return (a.name or "") < (b.name or "") end)
    return list, byID
end

-- All equipped AND bagged equipment items with an activatable Use effect (neck, trinket, ring, helm, weapon, etc.)
local function usableEquipment(bagList)
    local out, seen = {}, {}
    local getInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    -- 1. Currently equipped gear slots (1..19)
    if GetInventoryItemID then
        for invSlot = 1, 19 do
            local ok, id = pcall(GetInventoryItemID, "player", invSlot)
            if ok and id and not seen[id] then
                local link = GetInventoryItemLink and select(2, pcall(GetInventoryItemLink, "player", invSlot))
                if itemHasUseEffect(id, link, invSlot, nil, nil) then
                    seen[id] = true
                    local icon = (GetInventoryItemTexture and select(2, pcall(GetInventoryItemTexture, "player", invSlot)))
                        or (getInstant and select(5, getInstant(id)))
                    local gName = getInfo and getInfo(id)
                    local name = (type(link) == "string" and link:match("%[(.-)%]"))
                        or gName
                        or (FP.Items and FP.Items.Name and FP.Items.Name(id))
                        or ("Item " .. id)
                    out[#out + 1] = { id = id, link = link, name = name, icon = icon, equipped = true, invSlot = invSlot, count = 1 }
                end
            end
        end
    end
    -- 2. Bagged equipment with a Use effect
    for _, it in ipairs(bagList or {}) do
        if it.isEquip and it.hasUse and not seen[it.id] then
            seen[it.id] = true
            out[#out + 1] = { id = it.id, link = it.link, name = it.name, icon = it.icon, equipped = false, count = it.count or 1 }
        end
    end
    table.sort(out, function(a, b)
        if a.equipped ~= b.equipped then return a.equipped end
        return (a.name or "") < (b.name or "")
    end)
    return out, seen
end
UI._UsableEquipment = usableEquipment

-- Class-aware stat priority for Auto: Best Food / Buff!
local CLASS_FOOD_PRIMARY = {
    HUNTER  = { agi = 4.0, ap = 1.5, crit = 20, hit = 20 },
    ROGUE   = { agi = 4.0, ap = 1.5, str = 2.0, crit = 20, hit = 20 },
    WARRIOR = { str = 4.0, ap = 1.5, agi = 2.0, crit = 20, hit = 20, def = 3.0 },
    MAGE    = { sp = 4.0, int = 3.5, mp5 = 8.0, crit = 20, spi = 1.0 },
    WARLOCK = { sp = 4.0, int = 3.0, mp5 = 7.0, sta = 2.0, crit = 20 },
    PRIEST  = { mp5 = 8.5, heal = 4.0, sp = 3.5, int = 3.0, spi = 1.5 },
    DRUID   = { mp5 = 8.0, int = 3.0, heal = 3.5, sp = 3.5, agi = 3.0, str = 2.5, spi = 1.5 },
    PALADIN = { mp5 = 8.0, int = 3.5, heal = 3.5, str = 2.5, sp = 2.5 },
    SHAMAN  = { mp5 = 8.0, int = 3.5, sp = 3.5, str = 2.5, agi = 2.5 },
}

local function scoreBuffFoodForClass(sum, ilvl)
    local score = (ilvl or 0) + 200 -- any stat-buff food beats plain health food!
    if type(sum) ~= "string" then return score end
    local cls
    if UnitClass then _, cls = UnitClass("player") end
    local weights = (cls and CLASS_FOOD_PRIMARY[cls]) or {}
    local low = sum:lower()
    local hitPrimary = false
    for numStr, statRaw in low:gmatch("%+(%d+)%%?%s*([%a%d]+)") do
        local val = tonumber(numStr) or 0
        local key = statRaw
        if key == "stamina" then key = "sta"
        elseif key == "spirit" then key = "spi"
        elseif key == "agility" then key = "agi"
        elseif key == "strength" then key = "str"
        elseif key == "intellect" then key = "int" end
        local w = weights[key]
        if w then
            hitPrimary = true
            score = score + val * w
        elseif key == "sta" then
            score = score + 20 + val
        elseif key == "spi" then
            score = score + 5 + val * 0.5
        end
    end
    if hitPrimary then score = score + 150 end
    return score
end

local function resolveAutoPotion(autoKind, list, byID)
    local ids = (autoKind == "heal" and HEAL_POT_IDS)
        or (autoKind == "mana" and MANA_POT_IDS)
        or (autoKind == "bandage" and BANDAGE_IDS)
    if ids then
        for _, id in ipairs(ids) do
            if byID[id] and byID[id].count > 0 then return byID[id] end
        end
    end
    -- Fallback pattern scan for custom Forever / non-listed potions, healthstones, runes, or food!
    local best, bestScore = nil, -1
    for _, it in ipairs(list) do
        local low = (it.name or ""):lower()
        local match = false
        local score = it.ilvl or 0
        if autoKind == "heal" then
            match = low:find("healing potion", 1, true) or low:find("healing draught", 1, true)
                or low:find("healthstone", 1, true) or low:find("whipper root", 1, true)
        elseif autoKind == "mana" then
            match = low:find("mana potion", 1, true) or low:find("mana draught", 1, true)
                or low:find("rejuvenation potion", 1, true) or low:find("dark rune", 1, true)
                or low:find("demonic rune", 1, true)
        elseif autoKind == "bandage" then
            match = low:find("bandage", 1, true) ~= nil
        elseif autoKind == "food" then
            if it.classID == 0 and (it.subClassID == 5 or low:find("cooked", 1, true) or low:find("roast", 1, true)
                or low:find("stew", 1, true) or low:find("steak", 1, true) or low:find("soup", 1, true)
                or low:find("dumpling", 1, true) or low:find("bread", 1, true) or low:find("cheese", 1, true)
                or low:find("squid", 1, true) or low:find("tuber", 1, true) or low:find("salmon", 1, true)) then
                local sum = FP.Crafting and FP.Crafting.ItemSummary and FP.Crafting.ItemSummary(it.id)
                local isPureDrink = sum and sum:find("Mana", 1, true) and not sum:find("HP", 1, true) and not sum:find("+", 1, true)
                if not isPureDrink and not low:find("water", 1, true) and not low:find("juice", 1, true) and not low:find("dew", 1, true) then
                    match = true
                    if sum and sum:find("+", 1, true) then
                        score = scoreBuffFoodForClass(sum, it.ilvl)
                    end
                end
            end
        end
        if match and score > bestScore then
            best, bestScore = it, score
        end
    end
    return best
end

local EQUIP_LOC_SLOTS = {
    INVTYPE_HEAD      = { 1 },
    INVTYPE_NECK      = { 2 },
    INVTYPE_SHOULDER  = { 3 },
    INVTYPE_CHEST     = { 5 },
    INVTYPE_ROBE      = { 5 },
    INVTYPE_WAIST     = { 6 },
    INVTYPE_LEGS      = { 7 },
    INVTYPE_FEET      = { 8 },
    INVTYPE_WRIST     = { 9 },
    INVTYPE_HAND      = { 10 },
    INVTYPE_FINGER    = { 11, 12 },
    INVTYPE_TRINKET   = { 13, 14 },
    INVTYPE_CLOAK     = { 15 },
    INVTYPE_WEAPON    = { 16, 17 },
    INVTYPE_SHIELD    = { 17 },
    INVTYPE_HOLDABLE  = { 17 },
    INVTYPE_2HWEAPON  = { 16 },
    INVTYPE_WEAPONMAINHAND = { 16 },
    INVTYPE_WEAPONOFFHAND  = { 17 },
    INVTYPE_RANGED    = { 18 },
    INVTYPE_RANGEDRIGHT = { 18 },
}

local function itemEquipSlots(itemID)
    if not itemID then return nil end
    local getInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not getInstant then return nil end
    local _, _, _, equipLoc = getInstant(itemID)
    if type(equipLoc) == "string" and equipLoc ~= "" then
        return EQUIP_LOC_SLOTS[equipLoc]
    end
    return nil
end

local function equippedSlotForItem(itemID)
    if not (itemID and GetInventoryItemID) then return nil end
    local slots = itemEquipSlots(itemID)
    if not slots then return nil end
    for _, s in ipairs(slots) do
        local ok, cur = pcall(GetInventoryItemID, "player", s)
        if ok and cur == itemID then return s end
    end
    return nil
end

local function isSecret(v)
    return issecretvalue and issecretvalue(v)
end

local function itemCooldown(id, eqSlot)
    if not id then return 0, 0, 0 end
    if eqSlot and GetInventoryItemCooldown then
        local ok, s, d, en = pcall(GetInventoryItemCooldown, "player", eqSlot)
        if ok and s and d and not isSecret(s) and not isSecret(d) and not isSecret(en) then
            return s, d, en or 1
        end
    end
    local fn = (C_Container and C_Container.GetItemCooldown) or (C_Item and C_Item.GetItemCooldown) or GetItemCooldown
    if not fn then return 0, 0, 0 end
    local ok, s, d, en = pcall(fn, id)
    if ok and s and d and not isSecret(s) and not isSecret(d) and not isSecret(en) then
        return s, d, en or 1
    end
    return 0, 0, 0
end

-- Auto-swap-back state for equippable Use-trinkets/gadgets placed on the Quick Potion Bar
-- (e.g. Luffa, Nifty Stopwatch, Tidal Charm, Insignia).
-- Wearables you normally keep on (disguises, attunement necks, resist cloaks) default to manual swap-back.
local MANUAL_SWAP_ITEMS = {
    [16787] = true, -- Amulet of Draconic Subversion (Onyxia attunement disguise)
    [16309] = true, -- Drakefire Amulet
    [13544] = true, -- Spectral Essence
    [12846] = true, -- Argent Dawn Commission
    [13209] = true, -- Seal of the Dawn
    [19812] = true, -- Rune of the Dawn
    [15138] = true, -- Onyxia Scale Cloak
    [11122] = true, -- Carrot on a Stick
}
local pendingGadgetArm = {}     -- [gadgetID] = { prev = { [slot] = itemID }, at = GetTime(), autoSwap = bool }
local pendingGadgetRestore = {} -- [invSlot] = true (queued while in combat)

local function slotAutoSwapEnabled(spec, itemID)
    if spec and spec.autoSwapBack ~= nil then return spec.autoSwapBack and true or false end
    if itemID and MANUAL_SWAP_ITEMS[itemID] then return false end
    return true
end
UI._SlotAutoSwapEnabled = slotAutoSwapEnabled

local function findItemInBags(itemID)
    if not (itemID and C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo) then
        return nil, nil
    end
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        local n = C_Container.GetContainerNumSlots(bag) or 0
        for slot = 1, n do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID == itemID then return bag, slot end
        end
    end
    return nil, nil
end

local function equipBagItemToSlot(itemID, invSlot)
    if InCombatLockdown and InCombatLockdown() then return false end
    local bag, slot = findItemInBags(itemID)
    if not bag then return false end
    local info = C_Container and C_Container.GetContainerItemInfo and C_Container.GetContainerItemInfo(bag, slot)
    if info and info.isLocked then return false end
    local pickup = (C_Container and C_Container.PickupContainerItem) or PickupContainerItem
    if pickup and (EquipCursorItem or PickupInventoryItem) then
        if CursorHasItem and CursorHasItem() and ClearCursor then pcall(ClearCursor) end
        local okP = pcall(pickup, bag, slot)
        if okP and (not CursorHasItem or CursorHasItem()) then
            -- 1. EquipCursorItem equips directly into invSlot and puts the replaced item into bags (cursor ends empty).
            if EquipCursorItem then
                local okE = pcall(EquipCursorItem, invSlot)
                if okE and (not CursorHasItem or not CursorHasItem()) then
                    return true
                end
            end
            -- 2. Fallback: PickupInventoryItem swaps cursor <-> invSlot, leaving the old gadget on cursor.
            -- Drop that gadget cleanly back into (bag, slot) — never call EquipCursorItem again or it re-equips the gadget!
            if PickupInventoryItem then
                local okI = pcall(PickupInventoryItem, invSlot)
                if CursorHasItem and CursorHasItem() then
                    pcall(pickup, bag, slot)
                end
                if CursorHasItem and CursorHasItem() and ClearCursor then
                    pcall(ClearCursor)
                end
                if okI then return true end
            end
        elseif CursorHasItem and CursorHasItem() and ClearCursor then
            pcall(ClearCursor)
        end
    end
    local equipByName = (C_Item and C_Item.EquipItemByName) or EquipItemByName
    if equipByName then
        local ok = pcall(equipByName, itemID, invSlot)
        if ok then return true end
    end
    return false
end

local function restoreGadgetSlot(invSlot, reason, attempt)
    local cfg = potDB()
    local rec = cfg.swapBack and cfg.swapBack[invSlot]
    if not rec or not rec.restoreID then return false end
    -- Make sure the gadget is still actually in that slot
    local curID = GetInventoryItemID and select(2, pcall(GetInventoryItemID, "player", invSlot))
    if curID ~= rec.gadgetID then
        cfg.swapBack[invSlot] = nil
        pendingGadgetRestore[invSlot] = nil
        return false
    end
    if InCombatLockdown and InCombatLockdown() then
        pendingGadgetRestore[invSlot] = true
        return false
    end
    local ok = equipBagItemToSlot(rec.restoreID, invSlot)
    if ok then
        local gName = (FP.Items and FP.Items.Name and FP.Items.Name(rec.gadgetID)) or ("item " .. rec.gadgetID)
        local rName = (FP.Items and FP.Items.Name and FP.Items.Name(rec.restoreID)) or ("item " .. rec.restoreID)
        cfg.swapBack[invSlot] = nil
        pendingGadgetRestore[invSlot] = nil
        FP:Print(string.format("|cff33f29e%s|r %s — swapped |cffffffff%s|r back on!",
            gName, reason or "used", rName))
        FP:Schedule("potbar", 0.25, function() if UI.UpdatePotionBar then UI.UpdatePotionBar() end end)
        return true
    end
    -- Momentary bag/item lock right after casting: retry briefly up to 3 times.
    local tries = (attempt or 0) + 1
    if tries <= 3 then
        local slotCopy, reasonCopy = invSlot, reason
        FP:Schedule("pot_swapback_retry_" .. slotCopy, 0.8, function()
            restoreGadgetSlot(slotCopy, reasonCopy, tries)
        end)
    end
    return false
end

local function armGadgetBeforeClick(itemID, spec)
    if not itemID or (InCombatLockdown and InCombatLockdown()) then return end
    local slots = itemEquipSlots(itemID)
    if not slots then return end
    if equippedSlotForItem(itemID) then return end -- already equipped; clicking will use it
    local prev = {}
    for _, s in ipairs(slots) do
        local cur = GetInventoryItemID and select(2, pcall(GetInventoryItemID, "player", s))
        if cur and cur ~= itemID then prev[s] = cur end
    end
    if next(prev) then
        pendingGadgetArm[itemID] = {
            prev = prev,
            at = (GetTime and GetTime()) or 0,
            autoSwap = slotAutoSwapEnabled(spec, itemID),
        }
    end
end

local function onPotionEquipmentChanged(_, invSlot)
    if not invSlot then return end
    local cfg = potDB()
    local curID = GetInventoryItemID and select(2, pcall(GetInventoryItemID, "player", invSlot))
    local nowT = (GetTime and GetTime()) or 0

    -- Check if a newly equipped item matches a Potion Bar gadget click
    if curID and pendingGadgetArm[curID] then
        local arm = pendingGadgetArm[curID]
        pendingGadgetArm[curID] = nil
        if (nowT - (arm.at or 0)) <= 6 and arm.prev and arm.prev[invSlot] and arm.prev[invSlot] ~= curID then
            local autoSwap = (arm.autoSwap ~= false)
            cfg.swapBack[invSlot] = { gadgetID = curID, restoreID = arm.prev[invSlot], equippedAt = nowT, autoSwap = autoSwap }
            local gName = (FP.Items and FP.Items.Name and FP.Items.Name(curID)) or ("item " .. curID)
            local rName = (FP.Items and FP.Items.Name and FP.Items.Name(arm.prev[invSlot])) or ("item " .. arm.prev[invSlot])
            if autoSwap then
                FP:Print(string.format("|cffffd240Equipped %s|r — will auto-swap |cffffffff%s|r back after you use it (Alt+Click to swap back now).", gName, rName))
            else
                FP:Print(string.format("|cffffd240Equipped %s|r — click to use once ready, then click again to swap |cffffffff%s|r back on.", gName, rName))
            end
        end
    elseif cfg.swapBack and cfg.swapBack[invSlot] and curID ~= cfg.swapBack[invSlot].gadgetID then
        -- Player manually swapped something else into that slot: clear saved auto-restore.
        cfg.swapBack[invSlot] = nil
        pendingGadgetRestore[invSlot] = nil
    end

    FP:Schedule("potbar", 0.2, function() if UI.UpdatePotionBar then UI.UpdatePotionBar() end end)
end

local function markManualGadgetUsed(invSlot)
    local cfg = potDB()
    local rec = cfg.swapBack and cfg.swapBack[invSlot]
    if not rec or rec.autoSwap ~= false or rec.used then return false end
    rec.used = true
    local gName = (FP.Items and FP.Items.Name and FP.Items.Name(rec.gadgetID)) or ("item " .. rec.gadgetID)
    local rName = (FP.Items and FP.Items.Name and FP.Items.Name(rec.restoreID)) or ("item " .. rec.restoreID)
    FP:Print(string.format("|cff33f29e%s activated!|r Click the slot again whenever you're ready to swap |cffffffff%s|r back on.", gName, rName))
    FP:Schedule("potbar", 0.15, function() if UI.UpdatePotionBar then UI.UpdatePotionBar() end end)
    return true
end

local function onPotionSpellCast(_, unit, _, spellID)
    if isSecret(unit) or unit ~= "player" or not spellID or isSecret(spellID) then return end
    local cfg = potDB()
    if not (cfg.swapBack and next(cfg.swapBack)) then return end
    local getSpell = (C_Item and C_Item.GetItemSpell) or GetItemSpell
    if not getSpell then return end
    for invSlot, rec in pairs(cfg.swapBack) do
        local ok, _, itemSpellID = pcall(getSpell, rec.gadgetID)
        if ok and itemSpellID and not isSecret(itemSpellID) and itemSpellID == spellID then
            local slotCopy = invSlot
            if rec.autoSwap ~= false then
                FP:Schedule("pot_swapback_" .. slotCopy, 0.35, function()
                    restoreGadgetSlot(slotCopy, "used")
                end)
            else
                markManualGadgetUsed(slotCopy)
            end
        end
    end
end

local potionBar
local potBtns = {}
local potCDTimer
local pendingPotVis = false

local function showPotionSlotPicker(anchor, slotIdx)
    local cfg = potDB()
    local list = bagConsumables()
    local cur = cfg.slots[slotIdx]
    local entries = {}

    -- Put Clear / Empty right at the very top so removing any item is 1 click with zero scrolling!
    if cur then
        local removeExtra = (slotIdx > 4) and (cfg.collapseExtra ~= false)
        entries[#entries + 1] = {
            text = removeExtra
                and "|cffff8040None — Remove this slot from bar|r"
                or  "|cffff8040None — Clear this slot (empty)|r",
            tip = removeExtra
                and "Clears this item and collapses the extra slot off the bar."
                or  "Clears this slot back to empty (+).",
            value = function()
                cfg.slots[slotIdx] = nil
                UI.UpdatePotionBar()
            end,
        }
        entries[#entries + 1] = { divider = true }
    end

    -- If this slot holds equippable gear, offer 1-click swap back AND per-slot Auto-swap toggle!
    if cur and cur.kind == "item" and cur.id and itemEquipSlots(cur.id) then
        local eqSlot = equippedSlotForItem(cur.id)
        local sb = eqSlot and cfg.swapBack and cfg.swapBack[eqSlot]
        if sb and sb.restoreID then
            local rName = (FP.Items and FP.Items.Name and FP.Items.Name(sb.restoreID)) or ("item " .. sb.restoreID)
            local eqCopy = eqSlot
            entries[#entries + 1] = {
                text = "|cff33f29eSwap back now:|r |cffffffff" .. rName .. "|r  |cff8a909e(or Alt+Click)|r",
                tip = "Immediately swaps your real item back on and puts this piece back in your bag.",
                value = function() restoreGadgetSlot(eqCopy, "swapped out") end,
            }
        end
        local autoOn = slotAutoSwapEnabled(cur, cur.id)
        entries[#entries + 1] = {
            text = (autoOn and "|cff33f29e•|r " or "|cff586070•|r ") .. "Auto-swap back after use: "
                .. (autoOn and "|cff33f29eON|r" or "|cffffd240OFF (manual)|r"),
            tip = "ON: automatically swaps your real gear back right after using (great for Luffa / trinkets). OFF: stays equipped until you Alt+Click or click Swap back now (great for disguises like Amulet of Draconic Subversion).",
            value = function()
                cur.autoSwapBack = not autoOn
                if sb then sb.autoSwap = cur.autoSwapBack end
                UI.UpdatePotionBar()
            end,
        }
        entries[#entries + 1] = { divider = true }
    end

    entries[#entries + 1] = { header = "AUTO-PICK BEST FROM BAGS" }
    for _, key in ipairs({ "heal", "mana", "bandage", "food" }) do
        local meta = POT_AUTO_META[key]
        local active = cur and cur.kind == "auto" and cur.auto == key
        local mark = active and "|cff33f29e* |r" or "  "
        entries[#entries + 1] = {
            text = mark .. "|T" .. meta.icon .. ":14:14:0:0:64:64:5:59:5:59|t " .. meta.label,
            value = function()
                cfg.slots[slotIdx] = { kind = "auto", auto = key }
                UI.UpdatePotionBar()
            end,
        }
    end
    entries[#entries + 1] = { divider = true }
    local eqList, eqSeen = usableEquipment(list)
    if #eqList > 0 then
        entries[#entries + 1] = { header = "ON-USE EQUIPMENT (EQUIPPED & BAGS)" }
        for _, it in ipairs(eqList) do
            local active = cur and cur.kind == "item" and cur.id == it.id
            local mark = active and "|cff33f29e* |r" or "  "
            local ic = it.icon and ("|T" .. it.icon .. ":14:14:0:0:64:64:5:59:5:59|t ") or ""
            local tag = it.equipped and " |cffffd240[Equipped]|r" or " |cff8a909e[In Bags]|r"
            entries[#entries + 1] = {
                id = it.id,
                text = string.format("%s%s%s%s", mark, ic, it.name, tag),
                value = function()
                    cfg.slots[slotIdx] = { kind = "item", id = it.id, name = it.name, icon = it.icon }
                    UI.UpdatePotionBar()
                end,
            }
        end
        entries[#entries + 1] = { divider = true }
    end
    entries[#entries + 1] = { header = "CONSUMABLES IN BAGS" }
    local shown = 0
    for _, it in ipairs(list) do
        if not eqSeen[it.id] then
            shown = shown + 1
            if shown <= 22 then
                local active = cur and cur.kind == "item" and cur.id == it.id
                local mark = active and "|cff33f29e* |r" or "  "
                local ic = it.icon and ("|T" .. it.icon .. ":14:14:0:0:64:64:5:59:5:59|t ") or ""
                local buff = FP.Crafting and FP.Crafting.ItemSummary and FP.Crafting.ItemSummary(it.id)
                local buffTxt = buff and (" |cff4de6c8(" .. buff .. ")|r") or ""
                entries[#entries + 1] = {
                    id = it.id,
                    text = string.format("%s%s%s |cff8a909ex%d|r%s", mark, ic, it.name, it.count, buffTxt),
                    value = function()
                        cfg.slots[slotIdx] = { kind = "item", id = it.id, name = it.name, icon = it.icon }
                        UI.UpdatePotionBar()
                    end,
                }
            end
        end
    end
    if shown == 0 and #eqList == 0 then
        entries[#entries + 1] = { text = "|cff808080No usable potions, gadgets, or on-use gear found.|r", disabled = true }
    end
    entries[#entries + 1] = { divider = true }
    local nextCount = (cfg.count == 2 and 4) or (cfg.count == 4 and 6) or (cfg.count == 6 and 8) or 2
    entries[#entries + 1] = {
        text = string.format("Max slots: |cff33f29e%d|r  |cff707c90(click -> %d)|r", cfg.count, nextCount),
        tip = "Sets the maximum number of slots (2, 4, 6, or 8). Empty slots past 4 stay collapsed until you click +.",
        value = function()
            cfg.count = nextCount
            UI.UpdatePotionBar()
            if UI.Update then UI.Update() end
        end,
    }
    local colOn = cfg.collapseExtra ~= false
    entries[#entries + 1] = {
        text = (colOn and "|cff33f29e•|r " or "|cff586070•|r ") .. "Collapse empty slots past 4",
        tip = "Hides unused slots 5-8 until you add an item via the + button on the bar edge.",
        value = function()
            cfg.collapseExtra = not colOn
            UI.UpdatePotionBar()
            if UI.Update then UI.Update() end
        end,
    }
    local curLay = cfg.layout or (cfg.vertical and "col" or "row")
    local nextLay = (curLay == "row" and "grid") or (curLay == "grid" and "col") or "row"
    local layNames = { row = "Horizontal row", grid = "2-row grid", col = "Vertical column" }
    entries[#entries + 1] = {
        text = string.format("Layout: |cff33f29e%s|r  |cff707c90(-> %s)|r", layNames[curLay] or "Horizontal row", layNames[nextLay]),
        tip = "Cycles bar shape between Horizontal row, 2-row grid (great for 6 or 8 slots!), and Vertical column.",
        value = function()
            cfg.layout = nextLay
            cfg.vertical = (nextLay == "col")
            UI.UpdatePotionBar()
            if UI.Update then UI.Update() end
        end,
    }
    local curClick = cfg.useClick or "right"
    local nextClick = (curClick == "right" and "left") or (curClick == "left" and "both") or "right"
    local clickLabels = {
        right = "Right-click uses (bag style)",
        left  = "Left-click uses (bar style)",
        both  = "Either click uses (Shift+Right edits)",
    }
    entries[#entries + 1] = {
        text = string.format("Click mode: |cff33f29e%s|r", clickLabels[curClick]),
        tip = "Switch between Right-click to use (bag style), Left-click to use (action bar style), or Either click uses (Shift+Right-click to edit).",
        value = function()
            cfg.useClick = nextClick
            UI.UpdatePotionBar()
            if UI.Update then UI.Update() end
        end,
    }
    entries[#entries + 1] = {
        text = "|cff8a909eHide Quick Potion Bar|r",
        value = function()
            cfg.shown = false
            UI.UpdatePotionBar()
            if UI.Update then UI.Update() end
        end,
    }
    UI.PickList(anchor, entries, function(fn) if fn then fn() end end)
end

local function updatePotionCooldowns()
    if not potionBar then return end
    local nowT = (GetTime and GetTime()) or 0
    local nextExpiry = nil
    local cfg = potDB()

    for i = 1, POT_MAX_SLOTS do
        local b = potBtns[i]
        if b and b.cd then
            if b._itemID and ((b._count or 0) > 0 or b._eqSlot) then
                local s, d, en = itemCooldown(b._itemID, b._eqSlot)
                local rem = (s and d and d > 0) and ((s + d) - nowT) or 0
                if s and d and d > 0 and en ~= 0 and rem > 0.05 then
                    pcall(b.cd.SetCooldown, b.cd, s, d)
                    if not nextExpiry or rem < nextExpiry then nextExpiry = rem end
                    -- Fallback trigger for equipped gadgets whose use effect puts them on CD
                    if b._eqSlot and cfg.swapBack and cfg.swapBack[b._eqSlot]
                        and cfg.swapBack[b._eqSlot].gadgetID == b._itemID then
                        local rec = cfg.swapBack[b._eqSlot]
                        local freshUseCD = d > 31 or (rec.equippedAt and s > rec.equippedAt + 25 and d > 1.5)
                        if freshUseCD then
                            local eqCopy = b._eqSlot
                            if rec.autoSwap ~= false then
                                FP:Schedule("pot_swapback_" .. eqCopy, 0.35, function()
                                    restoreGadgetSlot(eqCopy, "used")
                                end)
                            elseif not rec.used then
                                markManualGadgetUsed(eqCopy)
                            end
                        end
                    end
                else
                    if b.cd.Clear then
                        pcall(b.cd.Clear, b.cd)
                    else
                        pcall(b.cd.SetCooldown, b.cd, 0, 0)
                    end
                    -- Equip CD finished on a tracked equipped gadget -> refresh badge from EQ to USE!
                    if b._eqSlot and cfg.swapBack and cfg.swapBack[b._eqSlot]
                        and not cfg.swapBack[b._eqSlot].used and b.badge then
                        b.badge:SetText("|cff33f29eUSE|r")
                    end
                end
            else
                if b.cd.Clear then
                    pcall(b.cd.Clear, b.cd)
                else
                    pcall(b.cd.SetCooldown, b.cd, 0, 0)
                end
            end
        end
    end

    -- Also check any tracked swapBack gadgets directly (catches gadgets used via
    -- cooldown even if button _eqSlot wasn't refreshed yet or the bar was hidden).
    if cfg.swapBack then
        for eqSlot, rec in pairs(cfg.swapBack) do
            if rec and rec.gadgetID and rec.restoreID then
                local s, d, en = itemCooldown(rec.gadgetID, eqSlot)
                local rem = (s and d and d > 0) and ((s + d) - nowT) or 0
                local freshUseCD = s and d and en ~= 0 and rem > 0.05 and (d > 31 or (rec.equippedAt and s > rec.equippedAt + 25 and d > 1.5))
                if freshUseCD then
                    local eqCopy = eqSlot
                    if rec.autoSwap ~= false then
                        FP:Schedule("pot_swapback_" .. eqCopy, 0.35, function()
                            restoreGadgetSlot(eqCopy, "used")
                        end)
                    elseif not rec.used then
                        markManualGadgetUsed(eqCopy)
                    end
                end
            end
        end
    end

    -- Schedule an automatic clear right when the soonest active cooldown finishes so
    -- the spiral never gets stuck after 5+ minute cooldowns expire!
    if potCDTimer and potCDTimer.Cancel then
        pcall(potCDTimer.Cancel, potCDTimer)
        potCDTimer = nil
    end
    if nextExpiry and nextExpiry > 0 and nextExpiry <= 3600 and C_Timer then
        if C_Timer.NewTimer then
            potCDTimer = C_Timer.NewTimer(nextExpiry + 0.2, function()
                potCDTimer = nil
                updatePotionCooldowns()
            end)
        elseif C_Timer.After then
            C_Timer.After(nextExpiry + 0.2, updatePotionCooldowns)
        end
    end
end

local function buildPotionBar()
    if potionBar then return potionBar end
    if InCombatLockdown and InCombatLockdown() then pendingPotVis = true; return nil end
    local bar = CreateFrame("Frame", "EZGGPotionBar", UIParent)
    bar:SetSize(POT_PAD * 2 + POT_BTN * 4 + POT_GAP * 3, POT_PAD * 2 + POT_BTN)
    bar:SetFrameStrata("MEDIUM")
    bar:SetClampedToScreen(true)
    bar:SetMovable(true)
    bar:EnableMouse(true)
    bar:EnableMouseWheel(true)
    bar:RegisterForDrag("LeftButton")
    T.Backdrop(bar, T.C.HUD_BG, T.C.BORDER_MED, T.C.ACCENT)

    bar:SetScript("OnDragStart", function(self)
        if InCombatLockdown and InCombatLockdown() then return end
        if not (FP.db.counter and FP.db.counter.locked) then
            self._dragging = true
            self:StartMoving()
        end
    end)
    bar:SetScript("OnDragStop", function(self)
        if not self._dragging then return end
        self._dragging = nil
        if InCombatLockdown and InCombatLockdown() then return end
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        if p then
            potDB().point = { p, rp, math.floor(x + 0.5), math.floor(y + 0.5) }
            if FP.Layout then FP.Layout.SaveHUD("potionBar", self) end
        end
    end)
    local function onWheel(self, delta)
        if not (IsControlKeyDown and IsControlKeyDown()) then return end
        if InCombatLockdown and InCombatLockdown() then return end
        local cur = bar:GetScale() or 1
        local nxt = math.floor((cur + delta * 0.05) * 100 + 0.5) / 100
        nxt = math.max(0.70, math.min(1.60, nxt))
        bar:SetScale(nxt)
        if FP.Layout then FP.Layout.SaveHUD("potionBar", bar) end
    end
    bar:SetScript("OnMouseWheel", onWheel)
    bar:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        local mode = potDB().useClick or "right"
        GameTooltip:AddDoubleLine("|cff33f29eEZGG|r |cffffffffQuick Potion Bar|r", "|cffffa834Combat-Safe|r")
        GameTooltip:AddLine(" ")
        if mode == "left" then
            GameTooltip:AddDoubleLine("|cffffd240Left-Click|r", "Drink / Use (works in combat!)", 1, 0.82, 0.25, 0.92, 0.95, 0.98)
            GameTooltip:AddDoubleLine("|cffffd240Right-Click|r", "Pick item, Auto-Best, slots or layout", 1, 0.82, 0.25, 0.85, 0.89, 0.94)
        elseif mode == "both" then
            GameTooltip:AddDoubleLine("|cffffd240Left / Right-Click|r", "Drink / Use (works in combat!)", 1, 0.82, 0.25, 0.92, 0.95, 0.98)
            GameTooltip:AddDoubleLine("|cffffd240Shift + Right-Click|r", "Customize slot, Auto-Best or layout", 1, 0.82, 0.25, 0.85, 0.89, 0.94)
        else
            GameTooltip:AddDoubleLine("|cffffd240Right-Click|r", "Drink / Use (bag style, works in combat!)", 1, 0.82, 0.25, 0.92, 0.95, 0.98)
            GameTooltip:AddDoubleLine("|cffffd240Left-Click|r", "Pick item, Auto-Best, slots or layout", 1, 0.82, 0.25, 0.85, 0.89, 0.94)
        end
        GameTooltip:AddDoubleLine("|cffffd240Shift + Drag|r", "Move bar", 1, 0.82, 0.25, 0.72, 0.78, 0.86)
        GameTooltip:AddDoubleLine("|cffffd240Ctrl + Wheel|r", "Resize bar", 1, 0.82, 0.25, 0.72, 0.78, 0.86)
        GameTooltip:Show()
    end)
    bar:SetScript("OnLeave", function() GameTooltip:Hide() end)

    for i = 1, POT_MAX_SLOTS do
        local b = CreateFrame("Button", "EZGGPotionBtn" .. i, bar, "SecureActionButtonTemplate")
        b:SetSize(POT_BTN, POT_BTN)
        b:EnableMouse(true)
        b:EnableMouseWheel(true)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:RegisterForDrag("LeftButton")
        b:SetAttribute("useOnKeyDown", false)
        T.Backdrop(b, { 0.04, 0.05, 0.08, 0.90 }, T.C.BORDER, nil, { noShadow = true })

        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetPoint("TOPLEFT", 2, -2)
        b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.icon:SetTexture(POT_EMPTY_ICON)

        b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
        b.cd:SetAllPoints(b.icon)

        b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        b.count:SetPoint("BOTTOMRIGHT", -2, 2)
        b.count:SetJustifyH("RIGHT")

        b.badge = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.badge:SetPoint("TOPLEFT", 2, -2)
        local bf = select(1, b.badge:GetFont()) or "Fonts\\ARIALN.TTF"
        pcall(b.badge.SetFont, b.badge, bf, 8, "OUTLINE")

        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetPoint("TOPLEFT", 1, -1)
        hl:SetPoint("BOTTOMRIGHT", -1, 1)
        hl:SetColorTexture(1, 1, 1, 0.16)

        local slotIdx = i
        b:SetScript("OnDragStart", function()
            if InCombatLockdown and InCombatLockdown() then return end
            if (IsShiftKeyDown and IsShiftKeyDown()) and not (FP.db.counter and FP.db.counter.locked) then
                bar._dragging = true
                bar:StartMoving()
            end
        end)
        b:SetScript("OnDragStop", function()
            if bar._dragging then
                bar._dragging = nil
                if InCombatLockdown and InCombatLockdown() then return end
                bar:StopMovingOrSizing()
                local p, _, rp, x, y = bar:GetPoint()
                if p then
                    potDB().point = { p, rp, math.floor(x + 0.5), math.floor(y + 0.5) }
                    if FP.Layout then FP.Layout.SaveHUD("potionBar", bar) end
                end
            end
        end)
        b:SetScript("OnMouseWheel", onWheel)
        b:SetScript("PreClick", function(self, btn)
            self._wasReadyToUse = false
            if not self._itemID then return end
            if IsAltKeyDown and IsAltKeyDown() then return end
            local cfg = potDB()
            local mode = cfg.useClick or "right"
            local isUse = (mode == "both")
                or (mode == "right" and btn == "RightButton")
                or (mode == "left" and btn == "LeftButton")
            if isUse then
                if self._eqSlot and not self._swapBackReady then
                    local s, d, en = itemCooldown(self._itemID, self._eqSlot)
                    local rem = (s and d and d > 0 and en ~= 0) and ((s + d) - ((GetTime and GetTime()) or 0)) or 0
                    if rem <= 0.05 then self._wasReadyToUse = true end
                end
                armGadgetBeforeClick(self._itemID, cfg.slots[slotIdx])
            end
        end)
        b:SetScript("PostClick", function(self, btn)
            local cfg = potDB()
            -- Alt+Click directly swaps back the remembered real gear piece at any time!
            if IsAltKeyDown and IsAltKeyDown() and self._eqSlot and cfg.swapBack and cfg.swapBack[self._eqSlot] then
                if InCombatLockdown and InCombatLockdown() then
                    FP:Print("Can't swap gear during combat — will swap back right after combat or Alt+Click again.")
                    return
                end
                restoreGadgetSlot(self._eqSlot, "swapped out")
                return
            end
            local mode = cfg.useClick or "right"
            local isUse = (mode == "both")
                or (mode == "right" and btn == "RightButton")
                or (mode == "left" and btn == "LeftButton")
            -- State 3 (Manual Swap-Back): 3rd click directly swaps your real gear back on!
            if isUse and self._swapBackReady and self._eqSlot then
                if InCombatLockdown and InCombatLockdown() then
                    FP:Print("Can't swap gear during combat — click again right after combat to swap back.")
                else
                    restoreGadgetSlot(self._eqSlot, "swapped out")
                end
                return
            end
            if isUse and self._eqSlot then
                local eqCopy = self._eqSlot
                local wasReady = self._wasReadyToUse
                -- Poll cooldown shortly after using an equipped gadget; also transition manual-mode
                -- gadgets with 0s/instant Use effects (like Amulet of Draconic Subversion) into State 3 (BACK).
                FP:Schedule("pot_cd_check", 0.45, function()
                    updatePotionCooldowns()
                    local sb = cfg.swapBack and cfg.swapBack[eqCopy]
                    if wasReady and sb and sb.autoSwap == false and not sb.used then
                        markManualGadgetUsed(eqCopy)
                    end
                end)
            end
            if InCombatLockdown and InCombatLockdown() then return end
            if mode == "right" then
                if btn == "LeftButton" or (btn == "RightButton" and not self._itemID) then
                    showPotionSlotPicker(self, slotIdx)
                end
            elseif mode == "left" then
                if btn == "RightButton" or (btn == "LeftButton" and not self._itemID) then
                    showPotionSlotPicker(self, slotIdx)
                end
            else -- "both"
                if (btn == "RightButton" and IsShiftKeyDown and IsShiftKeyDown()) or not self._itemID then
                    showPotionSlotPicker(self, slotIdx)
                end
            end
        end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            local cfg = potDB()
            local spec = cfg.slots[slotIdx]
            local mode = cfg.useClick or "right"
            local useHint = (mode == "left" and "Left-click: Use now (works in combat!)")
                or (mode == "both" and "Left or Right-click: Use now (works in combat!)")
                or "Right-click: Use now (works in combat — just like bags!)"
            local editHint = (mode == "left" and "Right-click: Change item, Auto-Best, slots, or click mode")
                or (mode == "both" and "Shift+Right-click: Change item, Auto-Best, slots, or click mode")
                or "Left-click: Change item, Auto-Best, slots, or click mode"
            if self._itemID then
                GameTooltip:SetItemByID(self._itemID)
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("EZGG Quick Potion Slot " .. slotIdx, 0.2, 0.95, 0.62)
                if spec and spec.kind == "auto" and POT_AUTO_META[spec.auto] then
                    GameTooltip:AddLine("Mode: " .. POT_AUTO_META[spec.auto].label, 0.85, 0.90, 0.96)
                end
                if self._eqSlot then
                    local sb = cfg.swapBack and cfg.swapBack[self._eqSlot]
                    if sb and sb.restoreID then
                        local rName = (FP.Items and FP.Items.Name and FP.Items.Name(sb.restoreID)) or ("item " .. sb.restoreID)
                        if sb.autoSwap == false and sb.used then
                            GameTooltip:AddLine("Used! Click again to swap " .. rName .. " back on.", 0.25, 0.95, 0.65, true)
                        elseif sb.autoSwap == false then
                            GameTooltip:AddLine("Equipped! Click to use when ready, then click again to swap " .. rName .. " back (or Alt+Click now).", 1, 0.82, 0.25, true)
                        else
                            GameTooltip:AddLine("Equipped! Auto-swaps back to " .. rName .. " after use (Alt+Click to swap now).", 1, 0.82, 0.25, true)
                        end
                    else
                        GameTooltip:AddLine("Currently equipped (click to activate).", 1, 0.82, 0.25)
                    end
                end
                GameTooltip:AddLine(useHint, 0.90, 0.93, 0.96)
                GameTooltip:AddLine(editHint, 0.72, 0.78, 0.86)
                GameTooltip:AddLine("Shift+Drag: Move bar  ·  Ctrl+Wheel: Resize", 0.58, 0.64, 0.72)
            elseif spec and spec.kind == "auto" and POT_AUTO_META[spec.auto] then
                GameTooltip:AddLine("EZGG Quick Potion Slot " .. slotIdx, 0.2, 0.95, 0.62)
                GameTooltip:AddLine(POT_AUTO_META[spec.auto].label, 1, 0.82, 0.25)
                GameTooltip:AddLine("None found in your bags right now — it will auto-fill as soon as you loot or buy one.", 0.85, 0.55, 0.45, true)
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine(editHint, 0.72, 0.78, 0.86)
                GameTooltip:AddLine("Shift+Drag: Move bar  ·  Ctrl+Wheel: Resize", 0.58, 0.64, 0.72)
            else
                GameTooltip:AddLine("EZGG Quick Potion Slot " .. slotIdx .. " (Empty)", 0.2, 0.95, 0.62)
                GameTooltip:AddLine("Click to pick any potion, elixir, bandage, or buff food from your bags (or set Auto-Best).", 0.85, 0.88, 0.94, true)
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine(useHint, 0.72, 0.78, 0.86)
                GameTooltip:AddLine("Shift+Drag: Move bar  ·  Ctrl+Wheel: Resize", 0.58, 0.64, 0.72)
            end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        potBtns[i] = b
    end

    local addBtn = CreateFrame("Button", "EZGGPotionAddBtn", bar)
    addBtn:SetSize(16, POT_BTN)
    addBtn:EnableMouse(true)
    addBtn:EnableMouseWheel(true)
    addBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    T.Backdrop(addBtn, { 0.05, 0.08, 0.11, 0.85 }, T.C.BORDER, nil, { noShadow = true })
    addBtn.txt = addBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    addBtn.txt:SetPoint("CENTER", 0, 0)
    addBtn.txt:SetText("|cff33f29e+|r")
    local addHl = addBtn:CreateTexture(nil, "HIGHLIGHT")
    addHl:SetAllPoints()
    addHl:SetColorTexture(0.20, 0.95, 0.62, 0.18)
    addBtn:SetScript("OnMouseWheel", onWheel)
    addBtn:SetScript("OnClick", function(self)
        if InCombatLockdown and InCombatLockdown() then
            FP:Print("Add Quick Potion slots right after combat.")
            return
        end
        local c = potDB()
        local cap = (c.count == 2 or c.count == 4 or c.count == 6 or c.count == 8) and c.count or 8
        for s = 5, cap do
            if not c.slots[s] then
                showPotionSlotPicker(self, s)
                return
            end
        end
    end)
    addBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Add Quick Potion Slot", 0.2, 0.95, 0.62)
        GameTooltip:AddLine("Click to assign another potion, elixir, food, or gadget (expands cleanly up to " .. tostring(potDB().count or 8) .. " slots; empty slots past 4 stay hidden).", 0.85, 0.88, 0.94, true)
        GameTooltip:Show()
    end)
    addBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    bar.addBtn = addBtn

    potionBar = bar
    if FP.Layout then
        FP.Layout.ApplyHUD("potionBar", bar)
    else
        bar:SetPoint("CENTER", UIParent, "CENTER", 0, -268)
    end
    return bar
end

local function updatePotionVisuals(previewing)
    local cfg = potDB()
    local inCombat = (InCombatLockdown and InCombatLockdown()) and true or false
    local wantShow = previewing or (cfg.shown ~= false)
    if not potionBar then
        if wantShow and not inCombat then
            if not buildPotionBar() then return end
        else
            if wantShow then pendingPotVis = true end
            return
        end
    end

    local list, byID = bagConsumables()
    local getInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local maxCap = (cfg.count == 2 or cfg.count == 4 or cfg.count == 6 or cfg.count == 8) and cfg.count or 8
    local collapseExtra = (cfg.collapseExtra ~= false)
    local visibleOrder = {}
    local firstHiddenEmpty = nil
    for i = 1, maxCap do
        local keep = (not collapseExtra) or (i <= 4) or (cfg.slots[i] ~= nil)
        if keep then
            visibleOrder[#visibleOrder + 1] = i
        elseif not firstHiddenEmpty then
            firstHiddenEmpty = i
        end
    end
    local nVis = #visibleOrder
    local showAdd = collapseExtra and (firstHiddenEmpty ~= nil) and (maxCap > 4)
    local POT_ADD_SIZE = 16

    local layout = cfg.layout or (cfg.vertical and "col" or "row")
    if cfg.vertical and cfg.layout == "row" then layout = "col" end
    local cols, rows
    if layout == "col" then
        cols, rows = 1, nVis
    elseif layout == "grid" and nVis >= 4 then
        cols = math.ceil(nVis / 2)
        rows = 2
    else
        cols, rows = nVis, 1
    end

    if not inCombat then
        pendingPotVis = false
        local barW = POT_PAD * 2 + POT_BTN * cols + POT_GAP * math.max(cols - 1, 0)
        local barH = POT_PAD * 2 + POT_BTN * rows + POT_GAP * math.max(rows - 1, 0)
        if showAdd then
            if layout == "col" then
                barH = barH + POT_GAP + POT_ADD_SIZE
            else
                barW = barW + POT_GAP + POT_ADD_SIZE
            end
        end
        potionBar:SetSize(barW, barH)
        potionBar:SetShown(wantShow)
        if T.ApplyHUDStyle then T.ApplyHUDStyle(potionBar) end
        if potionBar.addBtn then
            potionBar.addBtn:ClearAllPoints()
            if showAdd then
                if layout == "col" then
                    potionBar.addBtn:SetSize(POT_BTN, POT_ADD_SIZE)
                    potionBar.addBtn:SetPoint("BOTTOMLEFT", potionBar, "BOTTOMLEFT", POT_PAD, POT_PAD)
                else
                    potionBar.addBtn:SetSize(POT_ADD_SIZE, POT_BTN * rows + POT_GAP * math.max(rows - 1, 0))
                    potionBar.addBtn:SetPoint("TOPRIGHT", potionBar, "TOPRIGHT", -POT_PAD, -POT_PAD)
                end
                potionBar.addBtn:Show()
            else
                potionBar.addBtn:Hide()
            end
        end
    else
        pendingPotVis = true
    end

    local visIndex = {}
    for pos, slotIdx in ipairs(visibleOrder) do visIndex[slotIdx] = pos end

    for i = 1, POT_MAX_SLOTS do
        local b = potBtns[i]
        if b then
            local pos = visIndex[i]
            local activeSlot = (pos ~= nil)
            if not inCombat then
                b:ClearAllPoints()
                if activeSlot then
                    local col = (pos - 1) % cols
                    local row = math.floor((pos - 1) / cols)
                    b:SetPoint("TOPLEFT", potionBar, "TOPLEFT",
                        POT_PAD + col * (POT_BTN + POT_GAP),
                        -(POT_PAD + row * (POT_BTN + POT_GAP)))
                end
                b:SetShown(activeSlot)
            end
            if activeSlot then
                local spec = cfg.slots[i]
                local itemID, icon, count, badgeTxt
                if spec and spec.kind == "auto" then
                    local meta = POT_AUTO_META[spec.auto]
                    badgeTxt = meta and meta.short or ""
                    local pick = resolveAutoPotion(spec.auto, list, byID)
                    if pick then
                        itemID, icon, count = pick.id, pick.icon, pick.count
                    else
                        icon, count = meta and meta.icon or POT_EMPTY_ICON, 0
                    end
                elseif spec and spec.kind == "item" and spec.id then
                    itemID = spec.id
                    local found = byID[itemID]
                    local eqSlot = equippedSlotForItem(itemID)
                    count = (found and found.count or 0) + (eqSlot and 1 or 0)
                    icon = (found and found.icon) or spec.icon or (getInstant and select(5, getInstant(itemID))) or POT_EMPTY_ICON
                    badgeTxt = eqSlot and "EQ" or ""
                    b._eqSlot = eqSlot
                else
                    icon, count, badgeTxt = POT_EMPTY_ICON, 0, ""
                    b._eqSlot = nil
                end
                if spec and spec.kind == "auto" then b._eqSlot = nil end

                b._itemID = itemID
                b._count = count or 0
                local sbRec = b._eqSlot and cfg.swapBack and cfg.swapBack[b._eqSlot]
                b._swapBackReady = (sbRec and sbRec.autoSwap == false and sbRec.used and sbRec.restoreID) and true or false
                b.icon:SetTexture(icon or POT_EMPTY_ICON)
                local emptySlot = (not spec)
                if b.icon.SetDesaturated then
                    b.icon:SetDesaturated((not emptySlot) and (b._count == 0))
                end
                b.icon:SetAlpha(emptySlot and 0.45 or (b._count > 0 and 1 or 0.45))
                if b._swapBackReady then
                    T.SetBorderColor(b, T.C.ACCENT)
                elseif b._eqSlot then
                    T.SetBorderColor(b, T.C.GOLD)
                else
                    T.SetBorderColor(b, T.C.BORDER)
                end
                if emptySlot then
                    b.count:SetText("")
                    b.badge:SetText("")
                else
                    b.count:SetText(b._eqSlot and "" or (b._count > 0 and tostring(b._count) or "|cffff50500|r"))
                    if b._swapBackReady then
                        b.badge:SetText("|cff4de6ffBACK|r")
                    elseif b._eqSlot then
                        local s, d, en = itemCooldown(itemID, b._eqSlot)
                        local rem = (s and d and d > 0 and en ~= 0) and ((s + d) - ((GetTime and GetTime()) or 0)) or 0
                        if sbRec and rem <= 0.05 then
                            b.badge:SetText("|cff33f29eUSE|r")
                        else
                            b.badge:SetText("|cffffd240EQ|r")
                        end
                    else
                        b.badge:SetText(badgeTxt ~= "" and ("|cff33f29e" .. badgeTxt .. "|r") or "")
                    end
                end
                if not inCombat then
                    local mode = cfg.useClick or "right"
                    local itemAttr = (not b._swapBackReady) and (b._eqSlot and tostring(b._eqSlot) or (itemID and ("item:" .. itemID))) or nil
                    if itemAttr and (mode == "left" or mode == "both") then
                        b:SetAttribute("type1", "item")
                        b:SetAttribute("item1", itemAttr)
                    else
                        b:SetAttribute("type1", nil)
                        b:SetAttribute("item1", nil)
                    end
                    if itemAttr and (mode == "right" or mode == "both") then
                        b:SetAttribute("type2", "item")
                        b:SetAttribute("item2", itemAttr)
                    else
                        b:SetAttribute("type2", nil)
                        b:SetAttribute("item2", nil)
                    end
                    -- Override Alt+Click to no-op ("") so Alt+Click cleanly triggers manual swap-back in PostClick!
                    b:SetAttribute("alt-type1", "")
                    b:SetAttribute("alt-type2", "")
                    -- In "both" mode, Shift+Right-click edits instead of using!
                    if mode == "both" then
                        b:SetAttribute("shift-type2", nil)
                    end
                end
            end
        end
    end
    updatePotionCooldowns()
end

function UI.UpdatePotionBar()
    if not FP.db then return end
    local cfg = potDB()
    if cfg.shown ~= false and not potionBar then
        if not buildPotionBar() then return end
    end
    updatePotionVisuals(false)
end

-- Exposed for unit testing & scripting
UI._ResolveAutoPotion = resolveAutoPotion
UI._PotDB = potDB
UI._ArmGadgetBeforeClick = armGadgetBeforeClick
UI._OnPotionEquipmentChanged = onPotionEquipmentChanged
UI._OnPotionSpellCast = onPotionSpellCast
UI._RestoreGadgetSlot = restoreGadgetSlot
UI._UpdatePotionCooldowns = updatePotionCooldowns

if FP.Layout then
    FP.Layout.RegisterHUD({
        key = "potionBar",
        label = "EZGG: Quick Potion Bar",
        defaultPoint = { "CENTER", "CENTER", 0, -268 },
        legacyPoint = function() return FP.db and FP.db.potionBar and FP.db.potionBar.point end,
        getFrame = function() return buildPotionBar() end,
        onSave = function(pt) if FP.db and pt then potDB().point = pt end end,
        onReset = function() if FP.db then potDB().point = nil end end,
        preview = function()
            if buildPotionBar() then updatePotionVisuals(true) end
        end,
        endPreview = function() updatePotionVisuals(false) end,
    })
end

FP:On("PLAYER_ENTERING_WORLD", function() FP:Schedule("potbar", 0.2, UI.UpdatePotionBar) end)
FP:On("BAG_UPDATE_DELAYED", function() FP:Schedule("potbar", 0.25, UI.UpdatePotionBar) end)
FP:On("BAG_UPDATE_COOLDOWN", updatePotionCooldowns)
FP:On("SPELL_UPDATE_COOLDOWN", updatePotionCooldowns)
FP:On("ACTIONBAR_UPDATE_COOLDOWN", updatePotionCooldowns)
FP:On("PLAYER_EQUIPMENT_CHANGED", onPotionEquipmentChanged)
FP:On("UNIT_SPELLCAST_SUCCEEDED", onPotionSpellCast, "player")
FP:On("PLAYER_REGEN_ENABLED", function()
    if next(pendingGadgetRestore) then
        local slots = {}
        for s in pairs(pendingGadgetRestore) do slots[#slots + 1] = s end
        for _, s in ipairs(slots) do restoreGadgetSlot(s, "used in combat") end
    end
    if pendingPotVis or potionBar then UI.UpdatePotionBar() end
end)

---------------------------------------------------------------------------
-- One-Button Fishing Mode (Auto-shows with Fishing Pole, 1-Click Cast & Reel,
-- Shift+Click Lure, Right-Click Swap Weapons Back)
---------------------------------------------------------------------------
local fishBtn
local isFishingChannel = false
local pendingFishVis = false
local FISH_DEFAULT_ICON = "Interface\\Icons\\Trade_Fishing"

local FISHING_POLES = {
    { id = 19970, bonus = 35, name = "Arcanite Fishing Pole" },
    { id = 19022, bonus = 25, name = "Nat Pagle's Extreme Angler FC-5000" },
    { id = 6367,  bonus = 20, name = "Big Iron Fishing Pole" },
    { id = 6366,  bonus = 15, name = "Darkwood Fishing Pole" },
    { id = 6365,  bonus = 5,  name = "Strong Fishing Pole" },
    { id = 12225, bonus = 3,  name = "Blump Family Fishing Pole" },
    { id = 6256,  bonus = 0,  name = "Fishing Pole" },
}
local FISHING_POLE_SET = {}
for _, p in ipairs(FISHING_POLES) do FISHING_POLE_SET[p.id] = p end

local FISHING_LURES = {
    { id = 6533, bonus = 100, name = "Aquadynamic Fish Attractor" },
    { id = 7307, bonus = 75,  name = "Flesh Eating Worm" },
    { id = 6532, bonus = 75,  name = "Bright Baubles" },
    { id = 6530, bonus = 50,  name = "Nightcrawlers" },
    { id = 6529, bonus = 25,  name = "Shiny Bauble" },
}

local FISHING_SPELLS = {
    [7620] = true, [7731] = true, [7732] = true, [18248] = true, [33095] = true, [51294] = true,
}

local function fishDB()
    FP.db = FP.db or {}
    FP.db.fishBtn = FP.db.fishBtn or { shown = true }
    return FP.db.fishBtn
end

local function isFishingPoleID(id)
    if not id then return false end
    if FISHING_POLE_SET[id] then return true end
    local getInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if getInstant then
        local _, _, _, _, _, cid, scid = getInstant(id)
        if cid == 2 and scid == 20 then return true end -- Weapon -> Fishing Pole
    end
    return false
end

function UI.IsFishingPoleEquipped()
    if not GetInventoryItemID then return false end
    local ok, id = pcall(GetInventoryItemID, "player", 16)
    return ok and isFishingPoleID(id) or false
end

local function findBestPoleInBags()
    local bestID, bestBonus = nil, -1
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        local n = C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerNumSlots(bag) or 0
        for slot = 1, n do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local id = info and info.itemID
            if id and isFishingPoleID(id) then
                local bonus = (FISHING_POLE_SET[id] and FISHING_POLE_SET[id].bonus) or 1
                if bonus > bestBonus then bestID, bestBonus = id, bonus end
            end
        end
    end
    return bestID
end

local function findBestLureInBags()
    local getCount = (C_Item and C_Item.GetItemCount) or GetItemCount
    if getCount then
        for _, lure in ipairs(FISHING_LURES) do
            local ok, n = pcall(getCount, lure.id, false)
            if ok and type(n) == "number" and n > 0 then return lure, n end
        end
        return nil, 0
    end
    for _, lure in ipairs(FISHING_LURES) do
        local bag = findItemInBags(lure.id)
        if bag then return lure, 1 end
    end
    return nil, 0
end

local function fishSpellName()
    if C_Spell and C_Spell.GetSpellName then
        local ok, n = pcall(C_Spell.GetSpellName, 7620)
        if ok and type(n) == "string" and n ~= "" then return n end
    elseif GetSpellInfo then
        local ok, n = pcall(GetSpellInfo, 7620)
        if ok and type(n) == "string" and n ~= "" then return n end
    end
    return "Fishing"
end

local function ensureBobberSoftInteract()
    if InCombatLockdown and InCombatLockdown() then return end
    local setCVar = (C_CVar and C_CVar.SetCVar) or SetCVar
    local getCVar = (C_CVar and C_CVar.GetCVar) or GetCVar
    if not (setCVar and getCVar) then return end
    if tostring(getCVar("SoftTargetInteract")) ~= "3" then pcall(setCVar, "SoftTargetInteract", "3") end
    if tostring(getCVar("SoftTargetInteractArc")) ~= "2" then pcall(setCVar, "SoftTargetInteractArc", "2") end
    if tonumber(getCVar("SoftTargetInteractRange") or 0) < 45 then pcall(setCVar, "SoftTargetInteractRange", "60") end
    if tostring(getCVar("SoftTargetIconGameObject")) ~= "1" then pcall(setCVar, "SoftTargetIconGameObject", "1") end
end

local function buildFishButton()
    if fishBtn then return fishBtn end
    if InCombatLockdown and InCombatLockdown() then pendingFishVis = true; return nil end
    local b = CreateFrame("Button", "EZGGFishButton", UIParent, "SecureActionButtonTemplate")
    b:SetSize(58, 58)
    b:SetFrameStrata("MEDIUM")
    b:SetClampedToScreen(true)
    b:SetMovable(true)
    b:EnableMouse(true)
    b:RegisterForDrag("LeftButton")
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetAttribute("useOnKeyDown", false)
    b:SetAttribute("type1", "spell")
    b:SetAttribute("spell1", fishSpellName())
    T.Backdrop(b, T.C.HUD_BG, T.C.ACCENT_BORDER, T.C.ACCENT)

    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 3, -5)
    b.icon:SetPoint("BOTTOMRIGHT", -3, 14)
    b.icon:SetTexCoord(0.09, 0.91, 0.09, 0.91)
    b.icon:SetTexture(FISH_DEFAULT_ICON)

    b.lureTag = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.lureTag:SetPoint("TOPRIGHT", -3, -5)
    pcall(b.lureTag.SetFont, b.lureTag, "Fonts\\ARIALN.TTF", 8, "OUTLINE")
    b.lureTag:SetText("")

    local tagBg = b:CreateTexture(nil, "OVERLAY")
    tagBg:SetPoint("BOTTOMLEFT", 1, 1)
    tagBg:SetPoint("BOTTOMRIGHT", -1, 1)
    tagBg:SetHeight(13)
    tagBg:SetColorTexture(0.04, 0.05, 0.08, 0.92)

    b.tag = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.tag:SetPoint("CENTER", tagBg, "CENTER", 0, 0)
    b.tag:SetWordWrap(false)
    pcall(b.tag.SetFont, b.tag, "Fonts\\ARIALN.TTF", 9, "OUTLINE")
    b.tag:SetText("|cff33f29eCAST|r")

    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 1, -3)
    hl:SetPoint("BOTTOMRIGHT", -1, 1)
    hl:SetColorTexture(1, 1, 1, 0.14)

    b:SetScript("OnDragStart", function(self)
        if InCombatLockdown and InCombatLockdown() then return end
        if (IsAltKeyDown and IsAltKeyDown()) and not (FP.db.counter and FP.db.counter.locked) then
            self._dragging = true
            self:StartMoving()
        end
    end)
    b:SetScript("OnDragStop", function(self)
        if not self._dragging then return end
        self._dragging = nil
        if InCombatLockdown and InCombatLockdown() then return end
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        if p then
            fishDB().point = { p, rp, math.floor(x + 0.5), math.floor(y + 0.5) }
            if FP.Layout then FP.Layout.SaveHUD("fishBtn", self) end
        end
    end)
    b:SetScript("PostClick", function(_, mouseBtn)
        if mouseBtn == "RightButton" and not (InCombatLockdown and InCombatLockdown()) then
            UI.ToggleFishingMode()
        end
    end)
    b:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddDoubleLine("|cff33f29eEZGG|r  |cffffffffOne-Button Fishing|r",
            isFishingChannel and "|cffffd240BOBBER IN WATER|r" or "|cff33f29eREADY|r")
        GameTooltip:AddLine(" ")
        if isFishingChannel then
            local k = formatBindKey(GetBindingKey and GetBindingKey("INTERACTTARGET"))
            GameTooltip:AddDoubleLine(k and ("|cffffd240Press [" .. k .. "]|r") or "|cffffd240Click Bobber|r", "|cff33f29eReel in & auto-loot fish!|r")
        else
            GameTooltip:AddDoubleLine("|cffffd240Left-Click|r", "|cff33f29eCast Fishing|r")
        end
        local hasEnc, mhExp = GetWeaponEnchantInfo and GetWeaponEnchantInfo()
        local lure, lureCnt = findBestLureInBags()
        if hasEnc and mhExp and mhExp > 0 then
            GameTooltip:AddDoubleLine("|cff9aa4b4Active Lure|r", string.format("|cff33f29e%dm left|r", math.max(1, math.ceil(mhExp / 60000))))
        elseif lure then
            GameTooltip:AddDoubleLine("|cffffd240Shift + Click|r", string.format("|cff4de6c8Apply %s (+%d, x%d)|r", lure.name, lure.bonus, lureCnt))
        end
        GameTooltip:AddDoubleLine("|cffffd240Right-Click|r", "|cffdce3eeSwap weapons back & hide|r")
        GameTooltip:AddDoubleLine("|cffffd240Alt + Drag|r", "|cffdce3eeMove button|r")
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    b:Hide()
    fishBtn = b
    if FP.Layout then
        FP.Layout.ApplyHUD("fishBtn", b)
    else
        b:SetPoint("CENTER", UIParent, "CENTER", 78, -210)
    end
    return b
end

function UI.UpdateFishButton(previewMode)
    local cfg = fishDB()
    local inCombat = (InCombatLockdown and InCombatLockdown()) and true or false
    local poleOn = UI.IsFishingPoleEquipped()
    local wantShow = previewMode or (cfg.shown ~= false and poleOn)

    if not wantShow and not fishBtn then return end
    if inCombat then
        pendingFishVis = true
        return
    end
    if wantShow and not fishBtn then
        if not buildFishButton() then return end
    end
    if not fishBtn then return end
    pendingFishVis = false

    if not wantShow then
        isFishingChannel = false
        fishBtn:Hide()
        return
    end

    if poleOn and not previewMode then ensureBobberSoftInteract() end

    -- Update icon to current pole or fishing icon
    local poleIcon = (poleOn and GetInventoryItemTexture and select(2, pcall(GetInventoryItemTexture, "player", 16)))
        or FISH_DEFAULT_ICON
    fishBtn.icon:SetTexture(poleIcon)

    -- Update Shift+Click best lure macro & +LURE indicator
    local hasEnc = GetWeaponEnchantInfo and select(1, GetWeaponEnchantInfo())
    local lure = findBestLureInBags()
    if lure then
        fishBtn:SetAttribute("shift-type1", "macro")
        fishBtn:SetAttribute("shift-macrotext1", "/use item:" .. lure.id .. "\n/use 16")
        fishBtn.lureTag:SetText((not hasEnc) and "|cffffd240+LURE|r" or "")
    else
        fishBtn:SetAttribute("shift-type1", nil)
        fishBtn:SetAttribute("shift-macrotext1", nil)
        fishBtn.lureTag:SetText("")
    end

    local reeling = (not previewMode) and isFishingChannel
    if reeling then
        local k = formatBindKey(GetBindingKey and GetBindingKey("INTERACTTARGET"))
        if fishBtn._fpAccent then fishBtn._fpAccent:SetColorTexture(T.C.GOLD[1], T.C.GOLD[2], T.C.GOLD[3], 1) end
        T.SetBorderColor(fishBtn, T.C.GOLD)
        fishBtn.tag:SetText(k and ("|cffffd240[" .. k .. "] REEL|r") or "|cffffd240REEL!|r")
    else
        if fishBtn._fpAccent then fishBtn._fpAccent:SetColorTexture(T.C.ACCENT[1], T.C.ACCENT[2], T.C.ACCENT[3], 1) end
        T.SetBorderColor(fishBtn, T.C.ACCENT_BORDER)
        fishBtn.tag:SetText("|cff33f29eCAST|r")
    end

    fishBtn:Show()
end

function UI.ToggleFishingMode()
    if InCombatLockdown and InCombatLockdown() then
        FP:Print("Can't swap Fishing Pole during combat.")
        return false
    end
    local cfg = fishDB()
    if UI.IsFishingPoleEquipped() then
        -- Swap back remembered combat weapon(s)
        local rw = cfg.restoreWeapons
        if rw and (rw.mh or rw.oh) then
            local restored = false
            if rw.mh and equipBagItemToSlot(rw.mh, 16) then restored = true end
            if rw.oh and equipBagItemToSlot(rw.oh, 17) then restored = true end
            cfg.restoreWeapons = nil
            if restored then
                FP:Print("|cff33f29eFishing Mode off|r — swapped your combat weapons back on!")
            else
                FP:Print("Couldn't find your previous weapons in bags to restore.")
            end
        else
            FP:Print("Equip your combat weapon to exit Fishing Mode (no previous weapon was saved).")
        end
        isFishingChannel = false
        FP:Schedule("fishbtn", 0.2, function() UI.UpdateFishButton(false) end)
        return true
    end
    local poleID = findBestPoleInBags()
    if not poleID then
        FP:Print("No Fishing Pole found in your bags.")
        return false
    end
    local mh = GetInventoryItemID and select(2, pcall(GetInventoryItemID, "player", 16))
    local oh = GetInventoryItemID and select(2, pcall(GetInventoryItemID, "player", 17))
    if mh and not isFishingPoleID(mh) then
        cfg.restoreWeapons = { mh = mh, oh = oh }
    end
    if equipBagItemToSlot(poleID, 16) then
        cfg.shown = true
        ensureBobberSoftInteract()
        local pName = (FP.Items and FP.Items.Name and FP.Items.Name(poleID)) or (FISHING_POLE_SET[poleID] and FISHING_POLE_SET[poleID].name) or "Fishing Pole"
        FP:Print("|cff33f29eFishing Mode ON:|r equipped " .. pName .. " — click the button to Cast & Reel! (Right-click to swap weapons back.)")
        FP:Schedule("fishbtn", 0.2, function() UI.UpdateFishButton(false) end)
        return true
    end
    return false
end

UI._IsFishingPoleID = isFishingPoleID
UI._FindBestPoleInBags = findBestPoleInBags
UI._FindBestLureInBags = findBestLureInBags

if FP.Layout then
    FP.Layout.RegisterHUD({
        key = "fishBtn",
        label = "EZGG: One-Button Fishing",
        defaultPoint = { "CENTER", "CENTER", 78, -210 },
        legacyPoint = function() return FP.db and FP.db.fishBtn and FP.db.fishBtn.point end,
        getFrame = function() return buildFishButton() end,
        onSave = function(pt) if FP.db and pt then fishDB().point = pt end end,
        onReset = function() if FP.db then fishDB().point = nil end end,
        preview = function() UI.UpdateFishButton(true) end,
        endPreview = function() UI.UpdateFishButton(false) end,
    })
end

FP:On("UNIT_SPELLCAST_CHANNEL_START", function(_, unit, _, spellID)
    if unit ~= "player" or not UI.IsFishingPoleEquipped() then return end
    local sid = (not isSecret(spellID)) and spellID or nil
    if sid and not FISHING_SPELLS[sid] then
        local okC, cName
        if UnitChannelInfo then okC, cName = pcall(UnitChannelInfo, "player") end
        if not okC or isSecret(cName) or (type(cName) == "string" and cName ~= fishSpellName()) then return end
    end
    isFishingChannel = true
    UI.UpdateFishButton(false)
end)
FP:On("UNIT_SPELLCAST_CHANNEL_STOP", function(_, unit)
    if unit == "player" and isFishingChannel then
        isFishingChannel = false
        UI.UpdateFishButton(false)
    end
end)
for _, ev in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED" }) do
    FP:On(ev, function() FP:Schedule("fishbtn", 0.15, function() UI.UpdateFishButton(false) end) end)
end
FP:On("PLAYER_REGEN_ENABLED", function()
    if pendingFishVis then UI.UpdateFishButton(false) end
end)

---------------------------------------------------------------------------
-- Options window (/ezgg)
---------------------------------------------------------------------------
local options
local catRows = {}

local function numberBox(parent, width, onSet)
    local box = T.Input(parent, width, 20, { numeric = true, maxLetters = 5, align = "CENTER", small = true })
    local function commit(self)
        local n = tonumber(self:GetText())
        if n then onSet(n) end
        self:ClearFocus()
        FP:Refresh()
    end
    box:SetScript("OnEnterPressed", commit)
    box:SetScript("OnEditFocusLost", commit)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus(); FP:Refresh() end)
    return box
end

local function catRow(i)
    local r = catRows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, options.body)
    r:SetSize(616, 24)
    r:SetPoint("TOPLEFT", 16, -26 - (i - 1) * 26)
    if i % 2 == 0 then
        local bg = r:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(1, 1, 1, 0.025)
    end
    r.check = T.Checkbox(r, "", nil, nil)
    r.check:SetPoint("LEFT", 4, 0)
    r.label = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.label:SetPoint("LEFT", r.check, "RIGHT", 8, 0)
    r.label:SetWidth(174)
    r.label:SetJustifyH("LEFT")
    r.label:SetTextColor(0.92, 0.94, 0.97)
    r.min = numberBox(r, 54, function(n) r.cfg.min = n; if (r.cfg.target or 0) < n then r.cfg.target = n end end)
    r.min:SetPoint("LEFT", 214, 0)
    r.target = numberBox(r, 54, function(n)
        if r.autoTarget and n == r.shownTarget then return end
        r.cfg.target = math.max(n, r.cfg.min or 0)
        if r.key == "ammo" then r.cfg.fillQuiver = false end
    end)
    r.target:SetPoint("LEFT", 286, 0)
    r.have = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.have:SetPoint("LEFT", 356, 0)
    r.have:SetWidth(72)
    r.have:SetJustifyH("LEFT")
    r.buy = T.Button(r, 178, 20, "", { small = true, align = "LEFT" })
    r.buy:SetPoint("LEFT", 432, 0)
    r.buy:SetScript("OnClick", function(self)
        UI.PickList(self, UI.BuyEntries(UI.SeenChoices(r.key)), function(value)
            r.cfg.prefer = value or nil
            FP:Refresh()
        end)
    end)
    r.buy:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("What to buy at vendors")
        GameTooltip:AddLine("Best for level picks the highest-level item the vendor sells that you can use. Pick an item to always buy that one; if a vendor doesn't sell it, the best for your level is offered instead.", 1, 1, 1, true)
        if r.cfg.prefer then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Your pick: " .. FP.Items.Name(r.cfg.prefer), 0.2, 0.95, 0.62)
        end
        GameTooltip:Show()
    end)
    r.buy:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.check:SetScript("OnClick", function(self)
        r.cfg.enabled = self:GetChecked() and true or false
        self:SetChecked(r.cfg.enabled)
        FP:Refresh()
    end)
    catRows[i] = r
    return r
end

local function makeSectionHeader(parent, text)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(616, 20)
    local div = T.Divider(f)
    div:SetPoint("TOPLEFT"); div:SetPoint("TOPRIGHT")
    local pip = f:CreateTexture(nil, "ARTWORK")
    pip:SetSize(3, 11)
    pip:SetPoint("TOPLEFT", 1, -6)
    pip:SetColorTexture(1.00, 0.72, 0.22, 0.95)
    local fs = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("LEFT", pip, "RIGHT", 6, 0)
    if fs.SetShadowOffset and fs.SetShadowColor then
        fs:SetShadowOffset(1, -1)
        fs:SetShadowColor(0, 0, 0, 0.92)
    end
    fs:SetText("|cffffd240" .. text .. "|r")
    return f
end

StaticPopupDialogs["EZGG_COPY_URL"] = {
    text = "%s\n|cff9d9d9dPress Ctrl+C to copy this CurseForge link, then paste it into your browser.|r",
    button1 = CLOSE or "Close",
    hasEditBox = true,
    editBoxWidth = 320,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
    OnShow = function(self, data)
        local box = self.editBox or self.EditBox
        if box and data then
            box:SetText(data.url or "")
            box:HighlightText()
            box:SetFocus()
        end
    end,
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
    EditBoxOnEnterPressed = function(self) self:GetParent():Hide() end,
}

local function copyUrlPopup(name, url)
    StaticPopup_Show("EZGG_COPY_URL", name .. " (CurseForge)", nil, { url = url })
end

local collectorViewer
function UI.ShowCollectorViewer(mode)
    mode = (mode == "export") and "export" or "readable"
    if not collectorViewer then
        local f = T.Window("EZGGCollectorViewer", 660, 440, "Forever World Data (100% Local & Anonymous)")
        f:SetFrameStrata("DIALOG")
        f:SetPoint("CENTER", 0, 20)

        local tabRead = T.Tab(f, 148, 24, "Readable Preview")
        tabRead:SetPoint("TOPLEFT", 14, -42)
        local tabJson = T.Tab(f, 148, 24, "Copy JSON Export")
        tabJson:SetPoint("LEFT", tabRead, "RIGHT", 6, 0)

        local refreshBtn = T.Button(f, 76, 22, "Refresh", { small = true })
        refreshBtn:SetPoint("TOPRIGHT", -14, -43)
        local copyBtn = T.Button(f, 136, 22, "Select All (Ctrl+C)", { small = true, primary = true })
        copyBtn:SetPoint("RIGHT", refreshBtn, "LEFT", -6, 0)

        local info = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        info:SetPoint("TOPLEFT", 16, -74)
        info:SetPoint("TOPRIGHT", -16, -74)
        info:SetJustifyH("LEFT")
        info:SetWordWrap(true)

        local box = CreateFrame("Frame", nil, f)
        box:SetPoint("TOPLEFT", 14, -102)
        box:SetPoint("BOTTOMRIGHT", -14, 14)
        T.Backdrop(box, { 0.03, 0.04, 0.06, 0.94 }, { 1, 1, 1, 0.10 })

        local scroll = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 8, -8)
        scroll:SetPoint("BOTTOMRIGHT", -26, 8)
        if T.StyleScrollBar then T.StyleScrollBar(scroll) end

        local edit = CreateFrame("EditBox", nil, scroll)
        edit:SetMultiLine(true)
        edit:SetAutoFocus(false)
        if edit.SetMaxBytes then edit:SetMaxBytes(0) end
        edit:SetFontObject("ChatFontNormal")
        edit:SetTextColor(0.88, 0.92, 0.96)
        edit:SetWidth(596)
        edit:SetScript("OnEscapePressed", function(self)
            self:ClearFocus()
            f:Hide()
        end)
        scroll:SetScrollChild(edit)

        local function populate(m)
            f._mode = m
            tabRead:SetActive(m == "readable")
            tabJson:SetActive(m == "export")
            local accentHex = (T.AccentHex and T.AccentHex()) or "|cff33f29e"
            if not FP.Collector then
                info:SetText("|cffff7a7aCollector module not loaded.|r")
                edit:SetText("")
                return
            end
            if m == "export" then
                local raw = FP.Collector.FormatExport and FP.Collector.FormatExport() or "{}"
                local bytes = #raw
                local sizeTxt = bytes >= 1024 and string.format("%.1f KB", bytes / 1024) or string.format("%d B", bytes)
                if bytes > 220000 then
                    raw = raw:sub(1, 220000) .. "\n... (truncated in-game at 220 KB; full file is in WTF\\Account\\<acct>\\SavedVariables\\EZGG.lua -> EZGGCollectedDB)"
                end
                info:SetText(accentHex .. "Copy JSON (" .. sizeTxt .. "):|r |cffb8c4d4Press Ctrl+C to copy. Stays 100% on your PC unless you manually paste & share it (GitHub Issues or future opt-in upload).|r")
                edit:SetText(raw)
                edit:SetCursorPosition(0)
                if scroll.SetVerticalScroll then scroll:SetVerticalScroll(0) end
            else
                local txt = FP.Collector.FormatReadable and FP.Collector.FormatReadable(40) or ""
                info:SetText(accentHex .. "100% Local & Private:|r |cffb8c4d4Inspect everything EZGG recorded locally — anonymous game-world coords only, zero personal/character info.|r")
                edit:SetText(txt)
                edit:SetCursorPosition(0)
                if scroll.SetVerticalScroll then scroll:SetVerticalScroll(0) end
            end
        end

        tabRead:SetScript("OnClick", function() populate("readable") end)
        tabJson:SetScript("OnClick", function() populate("export") end)
        refreshBtn:SetScript("OnClick", function() populate(f._mode or "readable") end)
        copyBtn:SetScript("OnClick", function()
            edit:SetFocus()
            edit:HighlightText()
            local accentHex = (T.AccentHex and T.AccentHex()) or "|cff33f29e"
            info:SetText(accentHex .. "Highlighted!|r |cffffffffPress Ctrl+C to copy|r |cffb8c4d4(switch to Copy JSON Export for the machine-readable payload).|r")
        end)

        f.Populate = populate
        collectorViewer = f
    end

    collectorViewer:Show()
    collectorViewer:Raise()
    collectorViewer.Populate(mode)
end

local optionsTab = "hud"

local OPTIONS_TABS = {
    { key = "hud",     label = "HUD & Style",    icon = T.ICON.SETTINGS },
    { key = "restock", label = "Restock & Bags", icon = T.ICON.BAG },
    { key = "marks",   label = "Alerts & Marks", icon = T.ICON.ALERT },
    { key = "mount",   label = "Mount & UI",     icon = T.ICON.MOUNT },
    { key = "addons",  label = "Add-ons",        icon = T.ICON.ZONE },
}

local function buildOptions()
    options = T.Window("EZGGOptions", 812, 520, "Settings & Appearance")
    if T.AttachHub then T.AttachHub(options, "options") end
    options:SetScript("OnHide", UI.HidePickList)

    -- Sleek left navigation sidebar (150px)
    local side = CreateFrame("Frame", nil, options)
    side:SetPoint("TOPLEFT", 1, -38)
    side:SetPoint("BOTTOMLEFT", 1, 1)
    side:SetWidth(150)
    local sideBg = side:CreateTexture(nil, "BACKGROUND")
    sideBg:SetAllPoints()
    sideBg:SetColorTexture(0.045, 0.055, 0.08, 0.96)
    local sideDiv = side:CreateTexture(nil, "ARTWORK")
    sideDiv:SetPoint("TOPRIGHT"); sideDiv:SetPoint("BOTTOMRIGHT"); sideDiv:SetWidth(1)
    sideDiv:SetColorTexture(1, 1, 1, 0.08)

    options.sideBtns = {}
    for idx, def in ipairs(OPTIONS_TABS) do
        local b = CreateFrame("Button", nil, side)
        b:SetSize(142, 30)
        b:SetPoint("TOPLEFT", 4, -10 - (idx - 1) * 33)
        local bg = b:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.06)
        local bar = b:CreateTexture(nil, "OVERLAY")
        bar:SetPoint("TOPLEFT", 0, -4)
        bar:SetPoint("BOTTOMLEFT", 0, 4)
        bar:SetWidth(2)
        bar:SetColorTexture(T.C.ACCENT[1], T.C.ACCENT[2], T.C.ACCENT[3], 1)
        local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("LEFT", 10, 0)
        fs:SetPoint("RIGHT", -6, 0)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        fs:SetText(T.IconTag(def.icon, 13) .. "  " .. def.label)
        b._key = def.key
        b._bg = bg
        b._bar = bar
        b._fs = fs
        local k = def.key
        b:SetScript("OnClick", function()
            optionsTab = k
            UI.HidePickList()
            if options.scroll then options.scroll:SetVerticalScroll(0) end
            FP:Refresh()
        end)
        options.sideBtns[idx] = b
    end

    local ver = side:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ver:SetPoint("BOTTOMLEFT", 12, 10)
    ver:SetText("|cff687386v" .. tostring(FP.version or "0.1.0") .. "|r")

    local scroll = CreateFrame("ScrollFrame", nil, options, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 152, -40)
    scroll:SetPoint("BOTTOMRIGHT", -26, 10)
    if T.StyleScrollBar then T.StyleScrollBar(scroll) end
    local body = CreateFrame("Frame", nil, scroll)
    body:SetSize(634, 400)
    scroll:SetScrollChild(body)
    options.scroll = scroll
    options.body = body

    local moveBtn = T.Button(options.header, 86, 22, "Move HUD", { small = true, primary = true })
    moveBtn:SetPoint("RIGHT", options.close, "LEFT", -8, 0)
    moveBtn:SetScript("OnClick", function() if FP.Layout then FP.Layout.ToggleMove() end end)
    moveBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Move & scale EZGG HUD frames", 1, 1, 1)
        GameTooltip:AddLine("Also appears automatically when you open WoW's Edit Mode!", 0.75, 0.80, 0.88, true)
        GameTooltip:Show()
    end)
    moveBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local testBtn = T.Button(options.header, 76, 22, "Self-test", { small = true })
    testBtn:SetPoint("RIGHT", moveBtn, "LEFT", -6, 0)
    testBtn:SetScript("OnClick", function()
        if SlashCmdList and SlashCmdList.EZGG then
            SlashCmdList.EZGG("selftest")
        end
    end)
    testBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Run live diagnostics (/ezgg selftest)", 1, 1, 1)
        GameTooltip:AddLine("Checks every module, tracker, QuestieDB hook, and saved settings in chat.", 0.75, 0.80, 0.88, true)
        GameTooltip:Show()
    end)
    testBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local guideBtn = T.Button(options.header, 84, 22, "Quick-Start", { small = true })
    guideBtn:SetPoint("RIGHT", testBtn, "LEFT", -6, 0)
    guideBtn:SetScript("OnClick", function() UI.ShowWelcome() end)
    guideBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Open the EZGG Quick-Start Welcome card (/ezgg welcome)", 1, 1, 1)
        GameTooltip:Show()
    end)
    guideBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    options.colHeaders = {}
    local function colHeader(text, x)
        local h = body:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        h:SetPoint("TOPLEFT", x, -8)
        h:SetText(text)
        options.colHeaders[#options.colHeaders + 1] = h
    end
    colHeader("CATEGORY", 20)
    colHeader("KEEP MIN", 232)
    colHeader("RESTOCK TO", 298)
    colHeader("IN BAGS", 372)
    colHeader("BUY AT VENDORS", 448)

    local db = FP.db
    local function makeGroup(list)
        local out = {}
        for i, t in ipairs(list) do
            out[i] = T.Checkbox(body, t[1], t[2], t[3], { small = true })
        end
        return out
    end

    -- One-click HUD Theme Presets
    options.secPresets = makeSectionHeader(body, "QUICK HUD PRESETS (1-CLICK)")
    local presetRow = CreateFrame("Frame", nil, body)
    presetRow:SetSize(616, 44)
    presetRow.btns = {}
    for idx, p in ipairs(T.HUD_PRESETS or {}) do
        local pb = T.Button(presetRow, 148, 36, p.label, { small = true })
        pb:SetPoint("TOPLEFT", (idx - 1) * 155, -2)
        pb._preset = p
        local pk = p.key
        pb:SetScript("OnClick", function()
            if T.ApplyHUDPreset then T.ApplyHUDPreset(pk) end
        end)
        pb:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:AddLine(p.label, 0.2, 0.95, 0.62)
            GameTooltip:AddLine(p.desc or "", 0.86, 0.90, 0.96, true)
            GameTooltip:Show()
        end)
        pb:SetScript("OnLeave", function() GameTooltip:Hide() end)
        presetRow.btns[idx] = pb
    end
    options.presetRow = presetRow

    -- Window Skin Selector (Emerald Forged / Warcraft Classic / Atmospheric Glass / Clean Slate)
    options.secSkin = makeSectionHeader(body, "WINDOW SKIN (HUB, BUTTONS & HUD)")
    local skinRow = CreateFrame("Frame", nil, body)
    skinRow:SetSize(616, 36)
    skinRow.btns = {}
    local skins = T.WINDOW_SKINS or {}
    local nSkins = math.max(#skins, 1)
    local skGap = 7
    local skW = math.floor((616 - skGap * (nSkins - 1)) / nSkins)
    for idx, sk in ipairs(skins) do
        local sb = T.Button(skinRow, skW, 28, sk.label, { small = true })
        sb:SetPoint("TOPLEFT", (idx - 1) * (skW + skGap), -2)
        sb._skinKey = sk.key
        local skinKey = sk.key
        sb:SetScript("OnClick", function()
            db.windowSkin = skinKey
            if T.ApplyAllWindowSkins then T.ApplyAllWindowSkins() end
            FP:Refresh()
        end)
        sb:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:AddLine(sk.label, 0.2, 0.95, 0.62)
            GameTooltip:AddLine(sk.desc or "", 0.86, 0.90, 0.96, true)
            GameTooltip:Show()
        end)
        sb:SetScript("OnLeave", function() GameTooltip:Hide() end)
        skinRow.btns[idx] = sb
    end
    options.skinRow = skinRow

    -- Minimap & HUD visibility shortcuts (shown on Mount & UI tab)
    options.secUI = makeSectionHeader(body, "MINIMAP & WIDGETS")
    options.gUI = makeGroup({
        { "Show Minimap button",        function() return db.minimap and db.minimap.shown ~= false end,
          function(v) UI.SetMinimapShown(v) end },
        { "Show Goal / Quest tracker",  function() return not (db.tracker and db.tracker.hidden) end,
          function(v)
              db.tracker = db.tracker or {}
              db.tracker.hidden = not v
              if FP.Goals then FP.Goals.Update() end
          end },
        { "Show Restock counter",       function() return db.counter and db.counter.shown end,
          function(v) db.counter = db.counter or {}; db.counter.shown = v end },
        { "Lock HUD frame positions",   function() return db.counter and db.counter.locked end,
          function(v) db.counter = db.counter or {}; db.counter.locked = v end },
    })

    options.secRestock = makeSectionHeader(body, "RESTOCK & ALERTS")
    options.gRestock = makeGroup({
        { "Show the counter",                 function() return db.counter.shown end,    function(v) db.counter.shown = v end },
        { "Show Undermine Reals on counter",  function() return db.counter.showReals ~= false end, function(v) db.counter.showReals = v end },
        { "Lock the counter",                 function() return db.counter.locked end,   function(v) db.counter.locked = v end },
        { "Remind me in cities and inns",     function() return db.triggers.city end,    function(v) db.triggers.city = v end },
        { "Restock panel at vendors",         function() return db.triggers.vendor end,  function(v) db.triggers.vendor = v end },
        { "Point out stock in my bank",       function() return db.triggers.bank end,    function(v) db.triggers.bank = v end },
        { "Warn when leaving town short",     function() return db.triggers.leaving end, function(v) db.triggers.leaving = v end },
        { "Warn when running low",            function() return db.triggers.low end,     function(v) db.triggers.low = v end },
        { "Warn when my pet gets unhappy",    function() return db.triggers.pet end,     function(v) db.triggers.pet = v end },
        { "Big on-screen alerts",             function() return db.screenAlert end,      function(v) db.screenAlert = v end },
        { "Sound on warnings",                function() return db.sound end,            function(v) db.sound = v end },
    })

    options.secAutoBuy = makeSectionHeader(body, "AUTO-BUY AT VENDORS")
    local function abDB()
        db.autoBuy = db.autoBuy or { enabled = false, onlyBest = true, onlyLow = false, cats = {} }
        db.autoBuy.cats = db.autoBuy.cats or {}
        return db.autoBuy
    end
    local function addTip(cb, title, body)
        cb:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(title, 1, 1, 1)
            GameTooltip:AddLine(body, 0.80, 0.84, 0.90, true)
            GameTooltip:Show()
        end)
        cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    options.gAutoBuy = makeGroup({
        { "Auto-buy at vendors (hold Shift to skip)",   function() return abDB().enabled end,          function(v) abDB().enabled = v end },
        { "Only highest tier for my level (or my pick)", function() return abDB().onlyBest ~= false end, function(v) abDB().onlyBest = v end },
        { "Only auto-buy when below \"Keep min\"",      function() return abDB().onlyLow end,          function(v) abDB().onlyLow = v end },
    })
    addTip(options.gAutoBuy[1], "Auto-buy at vendors",
        "Automatically buys checked categories below when you talk to a vendor. Hold Shift when opening a vendor to skip auto-buy for that visit. Use the BUY AT VENDORS column above to pick a specific item.")
    addTip(options.gAutoBuy[2], "Only highest tier for my level (or my pick)",
        "Skips auto-buying if a vendor only sells lower-level food, drink, ammo, or pet food for your level (or doesn't sell your chosen pick). Skipped items stay on the vendor panel with a warning button.")
    addTip(options.gAutoBuy[3], "Only auto-buy when below \"Keep min\"",
        "When unchecked, auto-buy tops up whenever you're below your top-up % above. When checked, it waits until you drop below \"Keep min\".")

    local AUTO_CATS = {
        { "ammo",    "Ammo" },
        { "food",    "Food" },
        { "drink",   "Drink" },
        { "petfood", "Pet food" },
        { "lure",    "Lures" },
        { "healpot", "HP pots" },
        { "manapot", "MP pots" },
        { "bandage", "Bandages" },
        { "tracked", "Tracked" },
        { "goals",   "Craft goals" },
    }
    options.gAutoBuyCats = {}
    for i, c in ipairs(AUTO_CATS) do
        local key, label = c[1], c[2]
        local cb = T.Checkbox(body, label,
            function() return abDB().cats[key] and true or false end,
            function(v) abDB().cats[key] = v end,
            { small = true })
        cb._autoKey = key
        options.gAutoBuyCats[i] = cb
    end

    options.secHUD = makeSectionHeader(body, "HUD, TRACKER & STYLE")
    local hudRow = CreateFrame("Frame", nil, body)
    hudRow:SetSize(616, 122)
    local function trDB()
        db.tracker = db.tracker or {}
        return db.tracker
    end
    -- Line 1: HUD style, Alert style + Test button, Hub Size
    hudRow.styleLbl = hudRow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hudRow.styleLbl:SetPoint("TOPLEFT", 2, -6)
    hudRow.styleLbl:SetText("HUD style:")
    hudRow.styleBtn = T.Button(hudRow, 126, 20, "", { small = true, align = "LEFT" })
    hudRow.styleBtn:SetPoint("LEFT", hudRow.styleLbl, "RIGHT", 5, 0)
    hudRow.styleBtn:SetScript("OnClick", function(self)
        local entries = {}
        for _, s in ipairs(T.HUD_STYLES or {}) do
            local k = s.key
            entries[#entries + 1] = {
                text = s.label,
                value = function()
                    db.hudStyle = k
                    if FP.ApplyHUDStyles then FP.ApplyHUDStyles() end
                    FP:Refresh()
                end,
            }
        end
        UI.PickList(self, entries, function(fn) fn() end)
    end)

    hudRow.alertLbl = hudRow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hudRow.alertLbl:SetPoint("LEFT", hudRow.styleBtn, "RIGHT", 10, 0)
    hudRow.alertLbl:SetText("Alerts:")
    hudRow.alertBtn = T.Button(hudRow, 128, 20, "", { small = true, align = "LEFT" })
    hudRow.alertBtn:SetPoint("LEFT", hudRow.alertLbl, "RIGHT", 5, 0)
    hudRow.alertBtn:SetScript("OnClick", function(self)
        local entries = {}
        for _, s in ipairs(T.ALERT_STYLES or {}) do
            local k = s.key
            entries[#entries + 1] = {
                text = s.label,
                value = function()
                    db.alertStyle = k
                    if FP.ApplyHUDStyles then FP.ApplyHUDStyles() end
                    FP:Refresh()
                end,
            }
        end
        UI.PickList(self, entries, function(fn) fn() end)
    end)
    hudRow.testAlert = T.Button(hudRow, 42, 20, "Test", { small = true })
    hudRow.testAlert:SetPoint("LEFT", hudRow.alertBtn, "RIGHT", 4, 0)
    hudRow.testAlert:SetScript("OnClick", function()
        if db.alertStyle == "chat" then
            FP:Print("Alerts are set to Chat Only (no on-screen banner).")
        elseif FP.ScreenAlert then
            FP.ScreenAlert("|cff33f29eEZGG:|r Example alert (" .. T.AlertStyleLabel(db.alertStyle) .. ")")
        end
    end)

    hudRow.hubLbl = hudRow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hudRow.hubLbl:SetPoint("LEFT", hudRow.testAlert, "RIGHT", 10, 0)
    hudRow.hubLbl:SetText("Hub size:")
    hudRow.hubBtn = T.Button(hudRow, 120, 20, "", { small = true, align = "LEFT" })
    hudRow.hubBtn:SetPoint("LEFT", hudRow.hubLbl, "RIGHT", 5, 0)
    hudRow.hubBtn:SetScript("OnClick", function(self)
        local entries = {}
        for _, sc in ipairs(T.HUB_SCALES or {}) do
            local val = sc.key
            entries[#entries + 1] = {
                text = sc.label,
                value = function()
                    if T.ApplyHubScale then T.ApplyHubScale(val) end
                    FP:Refresh()
                end,
            }
        end
        UI.PickList(self, entries, function(fn) fn() end)
    end)
    hudRow.hubBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Hub Window & Text Scale", 0.2, 0.95, 0.62)
        GameTooltip:AddLine("Scales all EZGG Hub windows and their fonts cleanly together (you can also Ctrl + MouseWheel any window header).", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    hudRow.hubBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Line 2: HUD font, Text size, Counter layout
    hudRow.fontLbl = hudRow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hudRow.fontLbl:SetPoint("TOPLEFT", 2, -31)
    hudRow.fontLbl:SetText("HUD font:")
    hudRow.fontBtn = T.Button(hudRow, 178, 20, "", { small = true, align = "LEFT" })
    hudRow.fontBtn:SetPoint("LEFT", hudRow.fontLbl, "RIGHT", 6, 0)
    hudRow.fontBtn:SetScript("OnClick", function(self)
        local entries = {}
        for _, f in ipairs(T.HUD_FONTS or {}) do
            local k = f.key
            entries[#entries + 1] = {
                text = f.label,
                value = function()
                    db.hudFont = k
                    if FP.ApplyHUDStyles then FP.ApplyHUDStyles() end
                    FP:Refresh()
                end,
            }
        end
        UI.PickList(self, entries, function(fn) fn() end)
    end)

    hudRow.sizeLbl = hudRow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hudRow.sizeLbl:SetPoint("LEFT", hudRow.fontBtn, "RIGHT", 12, 0)
    hudRow.sizeLbl:SetText("Size:")
    hudRow.sizeBtn = T.Button(hudRow, 82, 20, "", { small = true, align = "LEFT" })
    hudRow.sizeBtn:SetPoint("LEFT", hudRow.sizeLbl, "RIGHT", 6, 0)
    hudRow.sizeBtn:SetScript("OnClick", function(self)
        local entries = {}
        for _, s in ipairs(T.HUD_FONT_SIZES or {}) do
            local k = s.key
            entries[#entries + 1] = {
                text = s.label,
                value = function()
                    db.hudFontSize = k
                    if FP.ApplyHUDStyles then FP.ApplyHUDStyles() end
                    FP:Refresh()
                end,
            }
        end
        UI.PickList(self, entries, function(fn) fn() end)
    end)

    hudRow.cntLbl = hudRow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hudRow.cntLbl:SetPoint("LEFT", hudRow.sizeBtn, "RIGHT", 12, 0)
    hudRow.cntLbl:SetText("Counter:")
    hudRow.cntBtn = T.Button(hudRow, 128, 20, "", { small = true, align = "LEFT" })
    hudRow.cntBtn:SetPoint("LEFT", hudRow.cntLbl, "RIGHT", 6, 0)
    hudRow.cntBtn:SetScript("OnClick", function(self)
        local entries = {}
        for _, l in ipairs(COUNTER_LAYOUTS) do
            local k = l.key
            entries[#entries + 1] = {
                text = l.label,
                value = function()
                    db.counter = db.counter or {}
                    db.counter.layout = k
                    FP:Refresh()
                end,
            }
        end
        UI.PickList(self, entries, function(fn) fn() end)
    end)

    -- Line 3: Zone Quests & Party Sync checkboxes
    hudRow.zoneCB = T.Checkbox(hudRow, "Active quests by zone",
        function() return trDB().zoneQuests ~= false end,
        function(v)
            trDB().zoneQuests = v
            if FP.Goals and FP.Goals.ApplyExternalTrackerHide then FP.Goals.ApplyExternalTrackerHide() end
            if FP.Goals then FP.Goals.Update() end
        end, { small = true })
    hudRow.zoneCB:SetPoint("TOPLEFT", 2, -54)
    addTip(hudRow.zoneCB, "Active quests by zone",
        "Displays all active Quest Log quests inside the EZGG Tracker, automatically floating your current zone to the top and de-duping tracked dungeon/attunement quests.")
    hudRow.autoColCB = T.Checkbox(hudRow, "Auto-collapse other zones",
        function() return trDB().autoCollapseZones ~= false end,
        function(v)
            trDB().autoCollapseZones = v
            if FP.Goals then FP.Goals.Update() end
        end, { small = true })
    hudRow.autoColCB:SetPoint("TOPLEFT", 188, -54)
    addTip(hudRow.autoColCB, "Auto-collapse other zones",
        "Keeps your current zone open while collapsing distant zones to 1-line headers so the tracker stays compact. Click any zone header to expand or collapse it manually.")
    hudRow.syncCB = T.Checkbox(hudRow, "Party quest sync",
        function() return db.partySync ~= false end,
        function(v)
            db.partySync = v
            if v and FP.PartySync and FP.PartySync.RequestSync then FP.PartySync.RequestSync(false) end
            if FP.Goals then FP.Goals.Update() end
        end, { small = true })
    hudRow.syncCB:SetPoint("TOPLEFT", 398, -54)
    addTip(hudRow.syncCB, "Party quest sync (/ezgg sync)",
        "Shares live quest progress with party members who also run EZGG. Shows class-colored party progress on your tracker, mob tooltips, and enables 1-click Share party in Dungeons.")

    -- Line 4: Group by destination zone + Hide Blizzard / Questie tracker toggle
    hudRow.destCB = T.Checkbox(hudRow, "Group quests by destination zone (shows where your current step / turn-in is)",
        function() return trDB().groupByDest ~= false end,
        function(v)
            trDB().groupByDest = v
            if FP.Goals then FP.Goals.Update() end
        end, { small = true })
    hudRow.destCB:SetPoint("TOPLEFT", 2, -76)
    addTip(hudRow.destCB, "Group quests by destination zone",
        "Files each quest under the zone of its current unfinished objective (or turn-in NPC once complete) — e.g. a quest picked up in Tanaris sending you to Winterspring shows under Winterspring with '(from Tanaris)'. Uncheck to group by Quest Log zone instead.")

    hudRow.hideExtCB = T.Checkbox(hudRow, "Hide Blizzard & Questie on-screen trackers (keeps Questie map pins)",
        function() return trDB().hideBlizzTracker and true or false end,
        function(v)
            trDB().hideBlizzTracker = v
            if FP.Goals and FP.Goals.ApplyExternalTrackerHide then FP.Goals.ApplyExternalTrackerHide() end
        end, { small = true })
    hudRow.hideExtCB:SetPoint("TOPLEFT", 2, -98)
    addTip(hudRow.hideExtCB, "Hide Blizzard & Questie trackers",
        "Suppresses Blizzard's default Objective Tracker and Questie's quest list so only EZGG's tracker appears on screen. All Questie map & minimap pins stay untouched.")
    options.hudRow = hudRow

    options.secMount = makeSectionHeader(body, "MOUNT / DISMOUNT BUTTON")
    local mountRow = CreateFrame("Frame", nil, body)
    mountRow:SetSize(616, 46)
    mountRow.show = T.Checkbox(mountRow, "Show Mount / Dismount button",
        function() return mountDB().shown ~= false end,
        function(v) mountDB().shown = v; UI.UpdateMountButton() end, { small = true })
    mountRow.show:SetPoint("TOPLEFT", 2, -2)
    mountRow.only = T.Checkbox(mountRow, "Only while mounted",
        function() return mountDB().onlyMounted and true or false end,
        function(v) mountDB().onlyMounted = v; UI.UpdateMountButton() end, { small = true })
    mountRow.only:SetPoint("TOPLEFT", 216, -2)
    mountRow.epic = T.Checkbox(mountRow, "Random: epic (100%) only when available",
        function() return mountDB().preferEpic ~= false end,
        function(v) mountDB().preferEpic = v; UI.UpdateMountButton() end, { small = true })
    mountRow.epic:SetPoint("TOPLEFT", 2, -24)
    mountRow.epic:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Prefer epic (100%) mounts", 1, 1, 1)
        GameTooltip:AddLine("Once you have riding skill and at least one usable 100% epic mount, Random mode only rolls your epic mounts (automatically uses 60% mounts until then). Uncheck for truly random across all speeds.", 0.80, 0.84, 0.90, true)
        GameTooltip:Show()
    end)
    mountRow.epic:SetScript("OnLeave", function() GameTooltip:Hide() end)
    mountRow.label = mountRow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    mountRow.label:SetPoint("TOPLEFT", 362, -6)
    mountRow.label:SetText("Mount:")
    mountRow.btn = T.Button(mountRow, 206, 20, "", { small = true, align = "LEFT" })
    mountRow.btn:SetPoint("LEFT", mountRow.label, "RIGHT", 6, 0)
    mountRow.btn:SetScript("OnClick", function(self)
        UI.PickList(self, mountPickEntries(false), function(fn) fn() end)
    end)
    mountRow.btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Mount to summon", 1, 1, 1)
        GameTooltip:AddLine("Choose Random mount, Random favorite, or a specific mount from your collection or bags. You can also right-click the Mount button directly on screen.", 0.80, 0.84, 0.90, true)
        GameTooltip:Show()
    end)
    mountRow.btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    options.mountRow = mountRow

    options.secPot = makeSectionHeader(body, "QUICK POTION / CONSUMABLE BAR")
    local potRow = CreateFrame("Frame", nil, body)
    potRow:SetSize(616, 52)
    potRow.show = T.Checkbox(potRow, "Show Quick Potion Bar (works in combat)",
        function() return potDB().shown ~= false end,
        function(v) potDB().shown = v; UI.UpdatePotionBar() end, { small = true })
    potRow.show:SetPoint("TOPLEFT", 2, -2)

    potRow.layLbl = potRow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    potRow.layLbl:SetPoint("TOPLEFT", 292, -6)
    potRow.layLbl:SetText("Shape:")
    potRow.layBtns = {}
    local layDefs = { { "row", "Row" }, { "grid", "2-Row Grid" }, { "col", "Vertical" } }
    local prevLay = potRow.layLbl
    for idx, ld in ipairs(layDefs) do
        local lk, ll = ld[1], ld[2]
        local lb = T.Button(potRow, idx == 2 and 78 or 60, 20, ll, { small = true })
        lb:SetPoint("LEFT", prevLay, "RIGHT", idx == 1 and 6 or 4, 0)
        lb:SetScript("OnClick", function()
            potDB().layout = lk
            potDB().vertical = (lk == "col")
            UI.UpdatePotionBar()
            UI.Update()
        end)
        potRow.layBtns[lk] = lb
        prevLay = lb
    end

    potRow.slotsLbl = potRow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    potRow.slotsLbl:SetPoint("TOPLEFT", 2, -28)
    potRow.slotsLbl:SetText("Buttons:")
    potRow.slotBtns = {}
    local prevS = potRow.slotsLbl
    for idx, n in ipairs(POT_COUNTS) do
        local cnt = n
        local sb = T.Button(potRow, 46, 20, tostring(cnt), { small = true })
        sb:SetPoint("LEFT", prevS, "RIGHT", idx == 1 and 8 or 4, 0)
        sb:SetScript("OnClick", function()
            potDB().count = cnt
            UI.UpdatePotionBar()
            UI.Update()
        end)
        potRow.slotBtns[cnt] = sb
        prevS = sb
    end
    potRow.tip = potRow:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    potRow.tip:SetPoint("LEFT", prevS, "RIGHT", 10, 0)
    potRow.tip:SetText("Empty slots past 4 auto-collapse until you click +.")
    potRow.collapse = T.Checkbox(potRow, "Auto-collapse empty slots past 4",
        function() return potDB().collapseExtra ~= false end,
        function(v) potDB().collapseExtra = v; UI.UpdatePotionBar() end, { small = true })
    potRow.collapse:SetPoint("TOPLEFT", 2, -52)
    potRow.clickLbl = potRow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    potRow.clickLbl:SetPoint("TOPLEFT", 292, -56)
    potRow.clickLbl:SetText("Use:")
    potRow.clickBtns = {}
    local clickDefs = { { "right", "Right-click" }, { "left", "Left-click" }, { "both", "Either" } }
    local prevClk = potRow.clickLbl
    for idx, cd in ipairs(clickDefs) do
        local ck, cl = cd[1], cd[2]
        local cb = T.Button(potRow, idx == 3 and 56 or 76, 20, cl, { small = true })
        cb:SetPoint("LEFT", prevClk, "RIGHT", idx == 1 and 6 or 4, 0)
        cb:SetScript("OnClick", function()
            potDB().useClick = ck
            UI.UpdatePotionBar()
            UI.Update()
        end)
        potRow.clickBtns[ck] = cb
        prevClk = cb
    end
    potRow:SetSize(616, 78)
    options.potRow = potRow

    options.secKeep = makeSectionHeader(body, "DON'T-SELL GUARD")
    options.gKeep = makeGroup({
        { "Protect quest & writ items",          function() return db.keep.on end,     function(v) db.keep.on = v; FP.Keep.Changed() end },
        { "Protect craft-goal materials",        function() return db.keep.goals end,  function(v) db.keep.goals = v; FP.Keep.Changed() end },
        { "Show keep badges on bag slots",       function() return db.keep.bags end,   function(v) db.keep.bags = v; FP.Keep.Changed() end },
        { "Warn & offer buyback if sold",        function() return db.keep.warn end,   function(v) db.keep.warn = v end },
    })

    options.secMarks = makeSectionHeader(body, "QUEST MOB MARKS & LOOT REMINDERS")
    options.gMarks = makeGroup({
        { "Enable quest mob spotting",           function() return db.questMarks.on end,       function(v) db.questMarks.on = v; FP.QuestMarks.Changed() end },
        { "Show raid icons on quest mobs",       function() return db.questMarks.raidIcon end, function(v) db.questMarks.raidIcon = v; FP.QuestMarks.Changed() end },
        { "On-screen quest mob alerts",          function() return db.questMarks.alert end,    function(v) db.questMarks.alert = v end },
        { "Alert on quest drops & pickups",      function() return db.questMarks.drops end,    function(v) db.questMarks.drops = v; FP.QuestMarks.Changed() end },
        { "Boss & dungeon loot reminders",       function() return db.questMarks.lootReminder ~= false end, function(v) db.questMarks.lootReminder = v; if not v then FP.QuestMarks.ClearLootReminders() end; FP.QuestMarks.Changed() end },
        { "BRD Lyceum Flame Keeper TORCH! beacon", function() return db.questMarks.dungeonHelpers ~= false end, function(v) db.questMarks.dungeonHelpers = v; FP.QuestMarks.Changed() end },
        { "Ding when marking a new mob",         function() return db.questMarks.markSound ~= false end, function(v) db.questMarks.markSound = v end },
        { "Un'Goro Devilsaur routes on World Map", function() return db.devilsaurRoutes ~= false end, function(v) if FP.QuestMarks and FP.QuestMarks.ToggleDevilsaurRoutes then FP.QuestMarks.ToggleDevilsaurRoutes(v) else db.devilsaurRoutes = v end end },
        { "Rexxar patrol route (Desolace/Feralas)", function() return db.rexxarRoute ~= false end, function(v) if FP.QuestMarks and FP.QuestMarks.ToggleRexxarRoute then FP.QuestMarks.ToggleRexxarRoute(v) else db.rexxarRoute = v end end },
    })

    -- "Top up at vendors below [80]% of Restock to"
    local topUp = CreateFrame("Frame", nil, body)
    topUp:SetSize(616, 22)
    topUp.before = topUp:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    topUp.before:SetPoint("LEFT", 2, 0)
    topUp.before:SetText("At vendors, offer a top-up below")
    topUp.box = numberBox(topUp, 38, function(n) db.topUp = math.max(1, math.min(n, 100)) end)
    topUp.box:SetMaxLetters(3)
    topUp.box:SetPoint("LEFT", topUp.before, "RIGHT", 8, 0)
    topUp.after = topUp:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    topUp.after:SetPoint("LEFT", topUp.box, "RIGHT", 6, 0)
    topUp.after:SetText("% of \"Restock to\"  |cff8a909e(warnings still wait for \"Keep min\")|r")
    options.topUp = topUp

    -- "Quest icon: [Cycle]  [x] Max range  Ding CD: [15]s"
    local qIcon = CreateFrame("Frame", nil, body)
    qIcon:SetSize(616, 24)
    qIcon.label = qIcon:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    qIcon.label:SetPoint("LEFT", 2, 0)
    qIcon.label:SetText("Quest icon:")
    qIcon.btn = T.Button(qIcon, 174, 22, "", { small = true, align = "LEFT" })
    qIcon.btn:SetPoint("LEFT", qIcon.label, "RIGHT", 8, 0)
    qIcon.btn:SetScript("OnClick", function(self)
        UI.PickList(self, FP.QuestMarks.IconChoices(), function(value)
            db.questMarks.icon = value
            FP:Refresh()
        end)
    end)
    qIcon.btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Quest mob raid icon")
        GameTooltip:AddLine("Cycle marks several quest mobs at once (Skull, Cross, Star...) closest-first without stealing icons. Turn on enemy nameplates (V) to spot mobs automatically.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    qIcon.btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    qIcon.maxRange = T.Checkbox(qIcon, "Max nameplate range",
        function() return db.questMarks.maxRange ~= false end,
        function(v)
            db.questMarks.maxRange = v
            if v and FP.QuestMarks then FP.QuestMarks.ApplyMaxRange(true) end
        end, { small = true })
    qIcon.maxRange:SetPoint("LEFT", qIcon.btn, "RIGHT", 14, 0)
    qIcon.maxRange:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Max nameplate range")
        GameTooltip:AddLine("Raises WoW's nameplateMaxDistance CVar (out of combat) so quest mobs get marked from as far away as Forever allows. See Tweaks for more console commands.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    qIcon.maxRange:SetScript("OnLeave", function() GameTooltip:Hide() end)
    qIcon.cdLabel = qIcon:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    qIcon.cdLabel:SetPoint("LEFT", qIcon.maxRange.label, "RIGHT", 18, 0)
    qIcon.cdLabel:SetText("Ding CD:")
    qIcon.cdBox = numberBox(qIcon, 38, function(n)
        db.questMarks.markSoundCooldown = math.max(0, math.min(n, 300))
    end)
    qIcon.cdBox:SetMaxLetters(3)
    qIcon.cdBox:SetPoint("LEFT", qIcon.cdLabel, "RIGHT", 6, 0)
    qIcon.cdUnit = qIcon:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    qIcon.cdUnit:SetPoint("LEFT", qIcon.cdBox, "RIGHT", 4, 0)
    qIcon.cdUnit:SetText("s")
    options.questIcon = qIcon

    options.hint = body:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    options.hint:SetJustifyH("LEFT")
    options.hint:SetWidth(616)
    options.hint:SetText("Track any other item: /ezgg track [shift-click item] 10 20   ·   Untrack: /ezgg untrack [item]")

    options.secAddons = makeSectionHeader(body, "RECOMMENDED COMPANION ADD-ONS (OPTIONAL)")
    options.addonRows = {}
    for _, o in ipairs(FP.OPTIONAL or {}) do
        if o.url then
            local row = CreateFrame("Frame", nil, body)
            row:SetSize(616, 22)
            row.opt = o
            row.status = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.status:SetPoint("LEFT", 2, 0)
            row.status:SetWidth(134)
            row.status:SetJustifyH("LEFT")
            row.desc = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            row.desc:SetPoint("LEFT", 140, 0)
            row.desc:SetWidth(404)
            row.desc:SetJustifyH("LEFT")
            row.desc:SetWordWrap(false)
            row.desc:SetText(o.short or o.with or "")
            row.btn = T.Button(row, 68, 19, "Get link", { small = true })
            row.btn:SetPoint("RIGHT", -2, 0)
            row.btn:SetScript("OnClick", function() copyUrlPopup(o.name, o.url) end)
            row.btn:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(o.name, 1, 1, 1)
                GameTooltip:AddLine(o.url, 0.2, 0.95, 0.62)
                GameTooltip:AddLine("Click to copy the CurseForge download link.", 0.75, 0.80, 0.88)
                GameTooltip:Show()
            end)
            row.btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
            options.addonRows[#options.addonRows + 1] = row
        end
    end

    -- Local Forever World Data Collector (100% local & anonymous; saves to EZGGCollectedDB)
    options.secCollector = makeSectionHeader(body, "FOREVER WORLD DATA COLLECTOR  (100% LOCAL · NO PERSONAL INFO)")
    local colBox = CreateFrame("Frame", nil, body)
    colBox:SetSize(616, 108)
    colBox.cb = T.Checkbox(colBox, "Collect local Forever world coords (NPCs, gather nodes, quests, vendors & drops)",
        function() return not FP.Collector or FP.Collector.IsEnabled() end,
        function(v)
            if FP.Collector then FP.Collector.SetEnabled(v) end
            if UI.Update then UI.Update() end
        end, { small = true })
    colBox.cb:SetPoint("TOPLEFT", 2, -2)
    colBox.cb:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Forever World Data Collector (100% Local & Anonymous)", 0.2, 0.95, 0.62)
        GameTooltip:AddLine("Stays 100% on your PC in WoW SavedVariables (EZGGCollectedDB). WoW addons cannot connect to the internet, and EZGG never sends or uploads anything automatically.", 1, 1, 1, true)
        GameTooltip:AddLine("Zero personal info: NEVER records character names, realm, account info, chat, gold, or bags — only anonymous game-world coordinates (NPCs, nodes, quest givers/turn-ins, vendors, and drops).", 0.80, 0.92, 0.86, true)
        GameTooltip:AddLine("Completely optional: uncheck anytime to pause, or click Clear Data to wipe. Your data stays strictly local unless you manually choose to share it via a future opt-in export.", 0.72, 0.78, 0.86, true)
        GameTooltip:Show()
    end)
    colBox.cb:SetScript("OnLeave", function() GameTooltip:Hide() end)

    colBox.privacy = colBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    colBox.privacy:SetPoint("TOPLEFT", 24, -24)
    colBox.privacy:SetWidth(586)
    colBox.privacy:SetJustifyH("LEFT")
    colBox.privacy:SetWordWrap(true)

    colBox.stats = colBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    colBox.stats:SetPoint("TOPLEFT", 24, -56)
    colBox.stats:SetWidth(586)
    colBox.stats:SetJustifyH("LEFT")

    colBox.viewBtn = T.Button(colBox, 104, 22, "View / Export", { small = true, primary = true })
    colBox.viewBtn:SetPoint("TOPLEFT", 24, -76)
    colBox.viewBtn:SetScript("OnClick", function()
        UI.ShowCollectorViewer("readable")
    end)
    colBox.viewBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Inspect & Export Local World Data", 0.2, 0.95, 0.62)
        GameTooltip:AddLine("Opens a readable preview of every NPC, object, quest, vendor, and pin stored locally — proving zero personal info is recorded — plus a 1-click Copy JSON tab if you ever want to share it.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    colBox.viewBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    colBox.driftBtn = T.Button(colBox, 112, 22, "Check Pin Drift", { small = true })
    colBox.driftBtn:SetPoint("LEFT", colBox.viewBtn, "RIGHT", 6, 0)
    colBox.driftBtn:SetScript("OnClick", function()
        if FP.Collector then FP.Collector.ReportDrift() end
    end)
    colBox.driftBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Check Pin Drift vs QuestieDB", 0.2, 0.95, 0.62)
        GameTooltip:AddLine("Compares your exact collected Forever NPC coordinates against QuestieDB and prints average (dx, dy) shift per zone plus top outliers in chat.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    colBox.driftBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    colBox.stampBtn = T.Button(colBox, 104, 22, "Stamp My Spot", { small = true })
    colBox.stampBtn:SetPoint("LEFT", colBox.driftBtn, "RIGHT", 6, 0)
    colBox.stampBtn:SetScript("OnClick", function()
        if FP.Collector then FP.Collector.Stamp("manual") end
        if UI.Update then UI.Update() end
    end)
    colBox.stampBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Stamp Exact Spot", 1, 1, 1)
        GameTooltip:AddLine("Records your exact map coordinates (and current target NPC, if any) locally. Also works via /ezgg pin [note].", 0.85, 0.88, 0.94, true)
        GameTooltip:Show()
    end)
    colBox.stampBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    colBox.clearBtn = T.Button(colBox, 82, 22, "Clear Data", { small = true })
    colBox.clearBtn:SetPoint("LEFT", colBox.stampBtn, "RIGHT", 6, 0)
    colBox.clearBtn:SetScript("OnClick", function(self)
        local now = GetTime and GetTime() or 0
        if self._armUntil and now <= self._armUntil then
            self._armUntil = nil
            self:SetText("Clear Data")
            if FP.Collector then
                FP.Collector.Reset()
                FP:Print("|cffffd240Cleared|r local Forever world data (EZGGCollectedDB).")
            end
            if UI.Update then UI.Update() end
        else
            self._armUntil = now + 4
            self:SetText("|cffff7a7aConfirm?|r")
            if C_Timer and C_Timer.After then
                C_Timer.After(4.1, function()
                    if self._armUntil and (GetTime and GetTime() or 0) > self._armUntil then
                        self._armUntil = nil
                        self:SetText("Clear Data")
                    end
                end)
            end
        end
    end)
    colBox.clearBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Clear Local World Data", 1, 0.82, 0.25)
        GameTooltip:AddLine("Click twice to wipe your local EZGGCollectedDB SavedVariables.", 0.85, 0.88, 0.94, true)
        GameTooltip:Show()
    end)
    colBox.clearBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    colBox.note = colBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    colBox.note:SetPoint("LEFT", colBox.clearBtn, "RIGHT", 8, 0)
    colBox.note:SetText("/ezgg collect · /ezgg pin")
    options.collectorBox = colBox

    options.secCredits = makeSectionHeader(body, "CREDITS & COMMUNITY INSPIRATIONS")
    options.creditsText = body:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    options.creditsText:SetJustifyH("LEFT")
    options.creditsText:SetWidth(616)
    options.creditsText:SetWordWrap(true)
    options.creditsText:SetText(
        "|cffc8d2deLibraries:|r LibProfessionDB-1.0 (Pimptasty, MIT) & LibStub (Public Domain).\n" ..
        "|cffc8d2deInspired by the WoW addon community:|r Questie / QuestieDB (quest data & compact alerts), " ..
        "TomTom & HereBeDragons (3D waypoint arrow & /way), Auctionator & TSM (AH scanning & market analytics), " ..
        "GearQuest Forever (painted atmospheric RPG frame art), AtlasQuest, Attune, ItemRack, RankSentinel, and DBM."
    )
end

local function placeGrid(cbs, y, cols, colW)
    cols = cols or 2
    colW = colW or 310
    for i, cb in ipairs(cbs) do
        local col, line = (i - 1) % cols, math.floor((i - 1) / cols)
        cb:ClearAllPoints()
        cb:SetPoint("TOPLEFT", 18 + col * colW, y - line * 22)
        cb:Show()
        cb.refresh()
    end
    return y - math.ceil(#cbs / cols) * 22
end

local function hideList(list)
    if not list then return end
    for _, item in ipairs(list) do if item and item.Hide then item:Hide() end end
end

local function updateOptions()
    if not (options and options:IsShown()) then return end

    -- Sync left sidebar active state
    for _, b in ipairs(options.sideBtns or {}) do
        local active = (b._key == optionsTab)
        if active then
            b._bg:SetColorTexture(0.12, 0.17, 0.23, 0.95)
            b._bar:Show()
            b._fs:SetTextColor(1, 1, 1)
        else
            b._bg:SetColorTexture(0, 0, 0, 0)
            b._bar:Hide()
            b._fs:SetTextColor(0.68, 0.74, 0.82)
        end
    end

    -- Hide all category widgets first, then lay out only the active sidebar category cleanly.
    hideList(options.colHeaders)
    hideList(catRows)
    hideList(options.gRestock)
    hideList(options.gAutoBuy)
    hideList(options.gAutoBuyCats)
    hideList(options.gKeep)
    hideList(options.gMarks)
    hideList(options.gUI)
    hideList(options.addonRows)
    for _, w in ipairs({
        options.hint, options.secRestock, options.topUp, options.secAutoBuy,
        options.secPresets, options.presetRow, options.secSkin, options.skinRow, options.secHUD, options.hudRow,
        options.secMount, options.mountRow, options.secPot, options.potRow, options.secUI,
        options.secKeep, options.secMarks, options.questIcon, options.secAddons,
        options.secCollector, options.collectorBox, options.secCredits, options.creditsText,
    }) do
        if w then w:Hide() end
    end

    local y = -10

    if optionsTab == "hud" then
        options.secPresets:ClearAllPoints()
        options.secPresets:SetPoint("TOPLEFT", 16, y)
        options.secPresets:Show()
        y = y - 24
        options.presetRow:ClearAllPoints()
        options.presetRow:SetPoint("TOPLEFT", 16, y)
        options.presetRow:Show()
        for _, pb in ipairs(options.presetRow.btns or {}) do
            local p = pb._preset
            local match = (FP.db.hudStyle or "glass") == p.hudStyle
                and (FP.db.hudFont or "classic_outline") == p.hudFont
                and (FP.db.hudFontSize or "normal") == p.hudFontSize
                and (FP.db.alertStyle or "banner") == p.alertStyle
            pb:SetActive(match)
        end
        y = y - 52

        options.secSkin:ClearAllPoints()
        options.secSkin:SetPoint("TOPLEFT", 16, y)
        options.secSkin:Show()
        y = y - 24
        options.skinRow:ClearAllPoints()
        options.skinRow:SetPoint("TOPLEFT", 16, y)
        options.skinRow:Show()
        local curSkin = (FP.db and FP.db.windowSkin) or "forged"
        for _, sb in ipairs(options.skinRow.btns or {}) do
            sb:SetActive(sb._skinKey == curSkin)
        end
        y = y - 42

        options.secHUD:ClearAllPoints()
        options.secHUD:SetPoint("TOPLEFT", 16, y)
        options.secHUD:Show()
        y = y - 24
        options.hudRow:ClearAllPoints()
        options.hudRow:SetPoint("TOPLEFT", 16, y)
        options.hudRow:Show()
        options.hudRow.styleBtn:SetText(T.HUDStyleLabel(FP.db.hudStyle))
        options.hudRow.alertBtn:SetText(T.AlertStyleLabel(FP.db.alertStyle))
        if options.hudRow.hubBtn and T.HubScaleLabel then
            options.hudRow.hubBtn:SetText(T.HubScaleLabel(FP.db.hubScale))
        end
        options.hudRow.fontBtn:SetText(T.HUDFontLabel(FP.db.hudFont))
        options.hudRow.sizeBtn:SetText(T.HUDFontSizeLabel(FP.db.hudFontSize))
        options.hudRow.cntBtn:SetText(counterLayoutLabel(FP.db.counter and FP.db.counter.layout))
        options.hudRow.zoneCB.refresh()
        options.hudRow.autoColCB.refresh()
        if options.hudRow.destCB then options.hudRow.destCB.refresh() end
        if options.hudRow.syncCB then options.hudRow.syncCB.refresh() end
        options.hudRow.hideExtCB.refresh()
        y = y - 130

    elseif optionsTab == "restock" then
        for _, h in ipairs(options.colHeaders or {}) do h:Show() end
        local rows = FP.Restock.Rows(true)
        for i, row in ipairs(rows) do
            local r = catRow(i)
            r.cfg, r.key, r.autoTarget, r.shownTarget = row.cfg, row.key, row.autoTarget, row.target
            r.check:SetChecked(row.cfg.enabled)
            r.label:SetText(row.label)
            if not r.min:HasFocus() then r.min:SetText(tostring(row.min)) end
            if not r.target:HasFocus() then r.target:SetText(tostring(row.target)) end
            local bank = row.bank > 0 and string.format(" |cff8a909e+%d|r", row.bank) or ""
            r.have:SetText(colorFor(row) .. formatCount(row.count) .. "|r" .. bank)
            if FP.Items.PICKABLE[row.key] then
                r.buy:SetText(UI.PreferText(row.key, row.cfg))
                r.buy:Show()
            else
                r.buy:Hide()
            end
            r:Show()
        end
        y = -26 - #rows * 26 - 6
        options.hint:ClearAllPoints()
        options.hint:SetPoint("TOPLEFT", 16, y)
        options.hint:Show()
        y = y - 22

        options.secRestock:ClearAllPoints()
        options.secRestock:SetPoint("TOPLEFT", 16, y)
        options.secRestock:Show()
        y = y - 24
        options.topUp:ClearAllPoints()
        options.topUp:SetPoint("TOPLEFT", 16, y)
        options.topUp:Show()
        if not options.topUp.box:HasFocus() then options.topUp.box:SetText(tostring(FP.db.topUp or 80)) end
        y = y - 26
        y = placeGrid(options.gRestock, y) - 10

        options.secAutoBuy:ClearAllPoints()
        options.secAutoBuy:SetPoint("TOPLEFT", 16, y)
        options.secAutoBuy:Show()
        y = y - 24
        y = placeGrid(options.gAutoBuy, y, 2, 310) - 2
        if options.gAutoBuyCats[1] and options.gAutoBuyCats[1]._autoKey == "ammo" and options.gAutoBuyCats[1].label then
            options.gAutoBuyCats[1].label:SetText(FP.Items.AmmoLabel())
        end
        y = placeGrid(options.gAutoBuyCats, y, 5, 122) - 8

    elseif optionsTab == "marks" then
        options.secMarks:ClearAllPoints()
        options.secMarks:SetPoint("TOPLEFT", 16, y)
        options.secMarks:Show()
        y = y - 24
        y = placeGrid(options.gMarks, y) - 6

        options.questIcon:ClearAllPoints()
        options.questIcon:SetPoint("TOPLEFT", 16, y)
        options.questIcon:Show()
        if FP.QuestMarks then
            options.questIcon.btn:SetText(FP.QuestMarks.IconLabel(FP.db.questMarks.icon))
        end
        if options.questIcon.maxRange then options.questIcon.maxRange.refresh() end
        if options.questIcon.cdBox and not options.questIcon.cdBox:HasFocus() then
            options.questIcon.cdBox:SetText(tostring(FP.db.questMarks.markSoundCooldown or 15))
        end
        y = y - 36

        options.secKeep:ClearAllPoints()
        options.secKeep:SetPoint("TOPLEFT", 16, y)
        options.secKeep:Show()
        y = y - 24
        y = placeGrid(options.gKeep, y) - 8

    elseif optionsTab == "mount" then
        options.secMount:ClearAllPoints()
        options.secMount:SetPoint("TOPLEFT", 16, y)
        options.secMount:Show()
        y = y - 24
        options.mountRow:ClearAllPoints()
        options.mountRow:SetPoint("TOPLEFT", 16, y)
        options.mountRow:Show()
        options.mountRow.show.refresh()
        options.mountRow.only.refresh()
        options.mountRow.epic.refresh()
        options.mountRow.btn:SetText(mountModeLabel())
        y = y - 58

        options.secPot:ClearAllPoints()
        options.secPot:SetPoint("TOPLEFT", 16, y)
        options.secPot:Show()
        y = y - 24
        options.potRow:ClearAllPoints()
        options.potRow:SetPoint("TOPLEFT", 16, y)
        options.potRow:Show()
        options.potRow.show.refresh()
        if options.potRow.collapse then options.potRow.collapse.refresh() end
        local pCfg = potDB()
        local curLay = pCfg.layout or (pCfg.vertical and "col" or "row")
        for lk, lb in pairs(options.potRow.layBtns or {}) do lb:SetActive(curLay == lk) end
        for cnt, sb in pairs(options.potRow.slotBtns or {}) do sb:SetActive(pCfg.count == cnt) end
        local curClk = pCfg.useClick or "right"
        for ck, cb in pairs(options.potRow.clickBtns or {}) do cb:SetActive(curClk == ck) end
        y = y - 86

        options.secUI:ClearAllPoints()
        options.secUI:SetPoint("TOPLEFT", 16, y)
        options.secUI:Show()
        y = y - 24
        y = placeGrid(options.gUI, y) - 8

    elseif optionsTab == "addons" then
        options.secAddons:ClearAllPoints()
        options.secAddons:SetPoint("TOPLEFT", 16, y)
        options.secAddons:Show()
        y = y - 24
        for _, row in ipairs(options.addonRows or {}) do
            local have = row.opt.check and row.opt.check()
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 16, y)
            row.status:SetText((have and "|cff33f29e[OK]|r " or "|cffffd240[--]|r ") .. "|cffffffff" .. row.opt.name .. "|r")
            row.btn:SetText(have and "Link" or "Get link")
            row:Show()
            y = y - 24
        end
        y = y - 10
        if options.secCollector and options.collectorBox then
            options.secCollector:ClearAllPoints()
            options.secCollector:SetPoint("TOPLEFT", 16, y)
            options.secCollector:Show()
            y = y - 24
            options.collectorBox:ClearAllPoints()
            options.collectorBox:SetPoint("TOPLEFT", 16, y)
            options.collectorBox:Show()
            options.collectorBox.cb.refresh()
            if options.collectorBox.privacy then
                local accentHex = T.AccentHex and T.AccentHex() or "|cff33f29e"
                options.collectorBox.privacy:SetText(
                    accentHex .. "100% Local & Private:|r |cffb8c4d4Zero personal info (never records character, realm, account, chat, or bag data). " ..
                    "Stays only on your PC — never sent anywhere unless you manually choose to share it in a future opt-in export.|r"
                )
            end
            if FP.Collector then
                local s = FP.Collector.Stats()
                options.collectorBox.stats:SetText(string.format(
                    "|cff9aa4b4Saved locally on your PC:|r |cffffffff%d|r NPCs (%d exact) · |cffffffff%d|r objects · |cffffffff%d|r quests · |cffffffff%d|r vendors · |cffffffff%d|r drops · |cffffffff%d|r pins",
                    s.npcs, s.exactSpawns, s.objects, s.quests, s.vendors, s.drops, s.pins))
            end
            y = y - 114
        end
        if options.secCredits and options.creditsText then
            options.secCredits:ClearAllPoints()
            options.secCredits:SetPoint("TOPLEFT", 16, y)
            options.secCredits:Show()
            y = y - 24
            options.creditsText:ClearAllPoints()
            options.creditsText:SetPoint("TOPLEFT", 16, y)
            options.creditsText:Show()
            y = y - 56
        end
    end

    options.body:SetHeight(math.max(-y + 16, 440))
    options:SetHeight(520)
end

function UI.ShowOptions(tab)
    if tab then optionsTab = tab end
    if not options then buildOptions() end
    options:Show()
    FP:Refresh()
end

function UI.ToggleOptions(tab)
    if tab then optionsTab = tab end
    if not options then buildOptions() end
    if options:IsShown() then
        options:Hide()
    else
        options:Show()
        FP:Refresh()
    end
end

function UI.Update()
    updateCounter()
    UI.UpdateMountButton()
    updateOptions()
end

---------------------------------------------------------------------------
-- WoW Options -> AddOns -> EZGG panel
---------------------------------------------------------------------------
local blizzPanel
local function registerBlizzOptions()
    if blizzPanel then return end
    if not (CreateFrame and UIParent) then return end

    local p = CreateFrame("Frame", "EZGGBlizzOptions", UIParent)
    p.name = "EZGG"

    local title = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("|cff33f29eEZGG|r  |cff8a909ev" .. tostring(FP.version or "0.1.0") .. "|r")

    local sub = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    sub:SetWidth(580)
    sub:SetJustifyH("LEFT")
    sub:SetText("|cffb6bfceQuest & Dungeon Tracker, Restock Counter & Auto-Buy, Crafting Planner, Specializations, Mount Button, and QoL tools.|r")

    local function secHeader(text, y)
        local hdr = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hdr:SetPoint("TOPLEFT", 16, y)
        hdr:SetText("|cff33f29e" .. text .. "|r")
        local div = p:CreateTexture(nil, "ARTWORK")
        div:SetPoint("TOPLEFT", 16, y - 14)
        div:SetSize(560, 1)
        div:SetColorTexture(1, 1, 1, 0.12)
        return y - 22
    end

    local function openAndCloseBlizz(fn)
        if SettingsPanel and SettingsPanel:IsShown() and HideUIPanel then
            pcall(HideUIPanel, SettingsPanel)
        end
        if fn then fn() end
    end

    local y = secHeader("WINDOWS & TOOLS", -64)
    local winButtons = {
        { "Full Options (/ezgg)",  true,  function() openAndCloseBlizz(function() UI.ToggleOptions() end) end },
        { "Crafting Planner",    false, function() openAndCloseBlizz(function() if FP.CraftUI then FP.CraftUI.Toggle() end end) end },
        { "Dungeon Quests",      false, function() openAndCloseBlizz(function() if FP.Dungeons then FP.Dungeons.Toggle() end end) end },
        { "Dungeon Sets",        false, function() openAndCloseBlizz(function() if FP.Dungeons then FP.Dungeons.Show("sets") end end) end },
        { "Attunements",         false, function() openAndCloseBlizz(function() if FP.Attune then FP.Attune.Toggle() end end) end },
        { "Secrets & Hidden Pets", false, function() openAndCloseBlizz(function() if FP.Secrets then FP.Secrets.Toggle() end end) end },
        { "Visual & QoL Tweaks", false, function() openAndCloseBlizz(function() if FP.Tweaks then FP.Tweaks.Toggle() end end) end },
        { "Class Macros",        false, function() openAndCloseBlizz(function() if FP.Macros then FP.Macros.Toggle() end end) end },
        { "Move / Scale HUD",    false, function() openAndCloseBlizz(function() if FP.Layout then FP.Layout.ToggleMove() end end) end },
    }
    for i, b in ipairs(winButtons) do
        local col = (i - 1) % 4
        local row = math.floor((i - 1) / 4)
        local btn = T.Button(p, 134, 24, b[1], { small = true, primary = b[2] })
        btn:SetPoint("TOPLEFT", 16 + col * 142, y - row * 30)
        btn:SetScript("OnClick", b[3])
    end
    y = y - 72

    y = secHeader("TRACKER & HUD QUICK TOGGLES", y)
    local function trDB() FP.db.tracker = FP.db.tracker or {}; return FP.db.tracker end
    local function mbDB() FP.db.mountBtn = FP.db.mountBtn or { shown = true }; return FP.db.mountBtn end
    local cbs = {}
    local cbDefs = {
        { "Show EZGG Tracker",
          function() return not trDB().hidden end,
          function(v) trDB().hidden = not v; if FP.Goals then FP.Goals.Update() end end },
        { "Active quests by zone",
          function() return trDB().zoneQuests ~= false end,
          function(v) trDB().zoneQuests = v; if FP.Goals then if FP.Goals.ApplyExternalTrackerHide then FP.Goals.ApplyExternalTrackerHide() end; FP.Goals.Update() end end },
        { "Auto-collapse other zones",
          function() return trDB().autoCollapseZones ~= false end,
          function(v) trDB().autoCollapseZones = v; if FP.Goals then FP.Goals.Update() end end },
        { "Hide Blizzard & Questie trackers",
          function() return trDB().hideBlizzTracker and true or false end,
          function(v) trDB().hideBlizzTracker = v; if FP.Goals and FP.Goals.ApplyExternalTrackerHide then FP.Goals.ApplyExternalTrackerHide() end end },
        { "Show Restock Counter",
          function() return FP.db.counter and FP.db.counter.shown end,
          function(v) FP.db.counter.shown = v; FP:Refresh() end },
        { "Show Mount / Dismount button",
          function() return mbDB().shown ~= false end,
          function(v) mbDB().shown = v; UI.UpdateMountButton() end },
        { "Show Profession CD pop-up",
          function() return profCDDB().shown ~= false end,
          function(v) profCDDB().shown = v; UI.UpdateProfCDButton() end },
        { "Show Fast Skinning prompt",
          function() return skinDB().shown ~= false end,
          function(v) skinDB().shown = v; UI.UpdateSkinPrompt(false) end },
        { "Show One-Button Fishing (when pole equipped)",
          function() return fishDB().shown ~= false end,
          function(v) fishDB().shown = v; UI.UpdateFishButton(false) end },
        { "Instant Fast Auto-Loot",
          function() return FP.db.fastLoot ~= false end,
          function(v) FP.db.fastLoot = v end },
        { "Show Minimap button",
          function() return FP.db.minimap and FP.db.minimap.shown end,
          function(v) UI.SetMinimapShown(v) end },
        { "Lock HUD positions",
          function() return FP.db.counter and FP.db.counter.locked end,
          function(v) FP.db.counter.locked = v; FP:Refresh(); if FP.Goals then FP.Goals.Update() end end },
    }
    for i, def in ipairs(cbDefs) do
        local col = (i - 1) % 2
        local row = math.floor((i - 1) / 2)
        local cb = T.Checkbox(p, def[1], def[2], def[3], { small = true })
        cb:SetPoint("TOPLEFT", 18 + col * 285, y - row * 24)
        cbs[i] = cb
    end
    y = y - math.ceil(#cbDefs / 2) * 24 - 14

    y = secHeader("STYLE & LAYOUT", y)
    local styleLbl = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    styleLbl:SetPoint("TOPLEFT", 18, y - 4)
    styleLbl:SetText("HUD style:")
    local styleBtn = T.Button(p, 160, 22, "", { small = true, align = "LEFT" })
    styleBtn:SetPoint("LEFT", styleLbl, "RIGHT", 8, 0)
    styleBtn:SetScript("OnClick", function(self)
        local entries = {}
        for _, s in ipairs(T.HUD_STYLES or {}) do
            local k = s.key
            entries[#entries + 1] = {
                text = s.label,
                value = function()
                    FP.db.hudStyle = k
                    if FP.ApplyHUDStyles then FP.ApplyHUDStyles() end
                    self:SetText(T.HUDStyleLabel(k))
                end,
            }
        end
        UI.PickList(self, entries, function(fn) fn() end)
    end)

    local cntLbl = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cntLbl:SetPoint("LEFT", styleBtn, "RIGHT", 22, 0)
    cntLbl:SetText("Counter:")
    local cntBtn = T.Button(p, 150, 22, "", { small = true, align = "LEFT" })
    cntBtn:SetPoint("LEFT", cntLbl, "RIGHT", 8, 0)
    cntBtn:SetScript("OnClick", function(self)
        local entries = {}
        for _, l in ipairs(COUNTER_LAYOUTS) do
            local k = l.key
            entries[#entries + 1] = {
                text = l.label,
                value = function()
                    FP.db.counter = FP.db.counter or {}
                    FP.db.counter.layout = k
                    FP:Refresh()
                    self:SetText(counterLayoutLabel(k))
                end,
            }
        end
        UI.PickList(self, entries, function(fn) fn() end)
    end)

    y = y - 30
    local fontLbl = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fontLbl:SetPoint("TOPLEFT", 18, y - 4)
    fontLbl:SetText("HUD font:")
    local fontBtn = T.Button(p, 196, 22, "", { small = true, align = "LEFT" })
    fontBtn:SetPoint("LEFT", fontLbl, "RIGHT", 8, 0)
    fontBtn:SetScript("OnClick", function(self)
        local entries = {}
        for _, f in ipairs(T.HUD_FONTS or {}) do
            local k = f.key
            entries[#entries + 1] = {
                text = f.label,
                value = function()
                    FP.db.hudFont = k
                    if FP.ApplyHUDStyles then FP.ApplyHUDStyles() end
                    self:SetText(T.HUDFontLabel(k))
                end,
            }
        end
        UI.PickList(self, entries, function(fn) fn() end)
    end)

    local sizeLbl = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sizeLbl:SetPoint("LEFT", fontBtn, "RIGHT", 22, 0)
    sizeLbl:SetText("Text size:")
    local sizeBtn = T.Button(p, 100, 22, "", { small = true, align = "LEFT" })
    sizeBtn:SetPoint("LEFT", sizeLbl, "RIGHT", 8, 0)
    sizeBtn:SetScript("OnClick", function(self)
        local entries = {}
        for _, s in ipairs(T.HUD_FONT_SIZES or {}) do
            local k = s.key
            entries[#entries + 1] = {
                text = s.label,
                value = function()
                    FP.db.hudFontSize = k
                    if FP.ApplyHUDStyles then FP.ApplyHUDStyles() end
                    self:SetText(T.HUDFontSizeLabel(k))
                end,
            }
        end
        UI.PickList(self, entries, function(fn) fn() end)
    end)

    y = y - 30
    local alertLbl = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    alertLbl:SetPoint("TOPLEFT", 18, y - 4)
    alertLbl:SetText("Alert style:")
    local alertBtn = T.Button(p, 180, 22, "", { small = true, align = "LEFT" })
    alertBtn:SetPoint("LEFT", alertLbl, "RIGHT", 8, 0)
    alertBtn:SetScript("OnClick", function(self)
        local entries = {}
        for _, s in ipairs(T.ALERT_STYLES or {}) do
            local k = s.key
            entries[#entries + 1] = {
                text = s.label,
                value = function()
                    FP.db.alertStyle = k
                    if FP.ApplyHUDStyles then FP.ApplyHUDStyles() end
                    self:SetText(T.AlertStyleLabel(k))
                end,
            }
        end
        UI.PickList(self, entries, function(fn) fn() end)
    end)
    local testBtn = T.Button(p, 78, 22, "Test alert", { small = true })
    testBtn:SetPoint("LEFT", alertBtn, "RIGHT", 8, 0)
    testBtn:SetScript("OnClick", function()
        if FP.db.alertStyle == "chat" then
            FP:Print("Alerts are set to Chat Only (no on-screen banner).")
        elseif FP.ScreenAlert then
            FP.ScreenAlert("|cff33f29eEZGG:|r Example alert (" .. T.AlertStyleLabel(FP.db.alertStyle) .. ")")
        end
    end)

    y = y - 40
    local cmds = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    cmds:SetPoint("TOPLEFT", 16, y)
    cmds:SetWidth(560)
    cmds:SetJustifyH("LEFT")
    cmds:SetText("Slash commands:  |cffb6bfce/ezgg  ·  /ezgg craft  ·  /ezgg goals  ·  /ezgg dungeons  ·  /ezgg sets  ·  /ezgg attune  ·  /ezgg tracker  ·  /ezgg mount  ·  /ezgg move  ·  /ezgg tweaks|r")

    p:SetScript("OnShow", function()
        if not FP.db then return end
        for _, cb in ipairs(cbs) do cb.refresh() end
        styleBtn:SetText(T.HUDStyleLabel(FP.db.hudStyle))
        cntBtn:SetText(counterLayoutLabel(FP.db.counter and FP.db.counter.layout))
        fontBtn:SetText(T.HUDFontLabel(FP.db.hudFont))
        sizeBtn:SetText(T.HUDFontSizeLabel(FP.db.hudFontSize))
        alertBtn:SetText(T.AlertStyleLabel(FP.db.alertStyle))
    end)

    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        local cat = Settings.RegisterCanvasLayoutCategory(p, "EZGG")
        Settings.RegisterAddOnCategory(cat)
        UI.blizzCategory = cat
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(p)
    end
    blizzPanel = p
end

---------------------------------------------------------------------------
-- First-Time Welcome & Quick-Start Card (/ezgg welcome)
-- Shows once on brand-new characters so first-time users can pick a HUD
-- preset, hide Blizzard's default tracker if desired, auto-detect Travel
-- Gear, and jump right into the Hub without guessing slash commands.
---------------------------------------------------------------------------
local welcomeWin

function UI.ShowWelcome()
    if not welcomeWin then
        local w = T.Window("EZGGWelcome", 564, 438, "Welcome to EZGG")
        w:SetFrameStrata("DIALOG")
        w:SetScript("OnHide", function()
            if FP.db then FP.db.welcomed = true end
        end)

        -- Brand hero header
        local logo = w:CreateTexture(nil, "OVERLAY")
        logo:SetSize(44, 44)
        logo:SetPoint("TOPLEFT", 18, -50)
        logo:SetTexture(LOGO_TEX)
        logo:SetTexCoord(0, 1, 0, 1)

        local hTitle = w:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        hTitle:SetPoint("TOPLEFT", logo, "TOPRIGHT", 12, -2)

        local hSub = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        hSub:SetPoint("TOPLEFT", hTitle, "BOTTOMLEFT", 0, -4)
        hSub:SetWidth(468)
        hSub:SetJustifyH("LEFT")
        hSub:SetWordWrap(true)

        local d1 = T.Divider(w, 528)
        d1:SetPoint("TOPLEFT", 18, -106)

        -- Step 1: 1-Click Theme / Window Skin
        local s1 = w:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        s1:SetPoint("TOPLEFT", 18, -116)

        w.skinBtns = {}
        local skins = T.WINDOW_SKINS or {}
        local nSkins = math.max(#skins, 1)
        local skGap = 6
        local skW = math.floor((528 - skGap * (nSkins - 1)) / nSkins)
        for idx, sk in ipairs(skins) do
            local sb = T.Button(w, skW, 28, sk.label, { small = true })
            sb:SetPoint("TOPLEFT", 18 + (idx - 1) * (skW + skGap), -136)
            sb._skinKey = sk.key
            local skinKey = sk.key
            sb:SetScript("OnClick", function()
                if FP.db then FP.db.windowSkin = skinKey end
                if T.ApplyAllWindowSkins then T.ApplyAllWindowSkins() end
                FP:Refresh()
                if w._sync then w._sync() end
            end)
            sb:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
                GameTooltip:AddLine(sk.label, 0.2, 0.95, 0.62)
                GameTooltip:AddLine(sk.desc or "", 0.86, 0.90, 0.96, true)
                GameTooltip:Show()
            end)
            sb:SetScript("OnLeave", function() GameTooltip:Hide() end)
            w.skinBtns[idx] = sb
        end

        -- Step 2: 1-Click HUD Presets
        local s2 = w:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        s2:SetPoint("TOPLEFT", 18, -176)

        w.presetBtns = {}
        local presets = T.HUD_PRESETS or {}
        local nPre = math.max(#presets, 1)
        local preGap = 6
        local preW = math.floor((528 - preGap * (nPre - 1)) / nPre)
        for idx, p in ipairs(presets) do
            local pb = T.Button(w, preW, 28, p.label, { small = true })
            pb:SetPoint("TOPLEFT", 18 + (idx - 1) * (preW + preGap), -196)
            pb._preset = p
            local pk = p.key
            pb:SetScript("OnClick", function()
                if T.ApplyHUDPreset then T.ApplyHUDPreset(pk) end
                if w._sync then w._sync() end
            end)
            pb:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
                GameTooltip:AddLine(p.label, 0.2, 0.95, 0.62)
                GameTooltip:AddLine(p.desc or "", 0.86, 0.90, 0.96, true)
                GameTooltip:Show()
            end)
            pb:SetScript("OnLeave", function() GameTooltip:Hide() end)
            w.presetBtns[idx] = pb
        end

        -- Step 3: Universal Quick Setup (3 essentials, zero clutter)
        local s3 = w:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        s3:SetPoint("TOPLEFT", 18, -236)

        local function trDB() FP.db.tracker = FP.db.tracker or {}; return FP.db.tracker end
        w.cbHideExt = T.Checkbox(w, "Use EZGG Tracker instead of Blizzard / Questie on-screen tracker",
            function() return trDB().hideBlizzTracker and true or false end,
            function(v)
                trDB().hideBlizzTracker = v
                if FP.Goals and FP.Goals.ApplyExternalTrackerHide then FP.Goals.ApplyExternalTrackerHide() end
            end, { small = true })
        w.cbHideExt:SetPoint("TOPLEFT", 20, -256)

        w.cbKeep = T.Checkbox(w, "Don't-Sell Guard — auto-lock quest items, craft mats & profession tools",
            function() return FP.db.keep and FP.db.keep.on ~= false end,
            function(v)
                FP.db.keep = FP.db.keep or {}
                FP.db.keep.on = v
                if FP.Keep and FP.Keep.Changed then FP.Keep.Changed() end
            end, { small = true })
        w.cbKeep:SetPoint("TOPLEFT", 20, -280)

        w.cbTravel = T.Checkbox(w, "Auto-swap mount-speed Travel Gear when mounting",
            function() FP.db.travel = FP.db.travel or { autoSwap = true, slots = {}, savedNormal = {} }; return FP.db.travel.autoSwap ~= false end,
            function(v) FP.db.travel = FP.db.travel or { slots = {}, savedNormal = {} }; FP.db.travel.autoSwap = v end,
            { small = true })
        w.cbTravel:SetPoint("TOPLEFT", 20, -304)

        local detectBtn = T.Button(w, 126, 20, "Auto-detect gear", { small = true })
        detectBtn:SetPoint("TOPRIGHT", -18, -303)
        detectBtn:SetScript("OnClick", function()
            if FP.Travel and FP.Travel.AutoDetect then FP.Travel.AutoDetect(true) end
        end)
        detectBtn:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine("Auto-Detect Mount Gear", 1, 1, 1)
            GameTooltip:AddLine("Scans your bags & gear for Carrot on a Stick, Mithril Spurs, and Riding Skill Gloves.", 0.85, 0.88, 0.94, true)
            GameTooltip:Show()
        end)
        detectBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

        local privNote = w:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        privNote:SetPoint("TOPLEFT", 20, -334)
        privNote:SetWidth(524)
        privNote:SetJustifyH("LEFT")
        privNote:SetText("|cff8a909e100% local & private — EZGG never collects personal info or sends data over the internet.|r")

        local d2 = T.Divider(w, 528)
        d2:SetPoint("TOPLEFT", 18, -356)

        -- Bottom Action Row
        local openHub = T.Button(w, 138, 28, "Open EZGG Hub", { primary = true })
        openHub:SetPoint("BOTTOMLEFT", 18, 18)
        openHub:SetScript("OnClick", function()
            FP.db.welcomed = true
            w:Hide()
            if FP.Dungeons and FP.Dungeons.Show then
                FP.Dungeons.Show()
            else
                UI.ShowOptions("hud")
            end
        end)

        local moveHud = T.Button(w, 134, 28, "Move / Scale HUD")
        moveHud:SetPoint("LEFT", openHub, "RIGHT", 6, 0)
        moveHud:SetScript("OnClick", function()
            FP.db.welcomed = true
            w:Hide()
            if FP.Layout then FP.Layout.ToggleMove() end
        end)

        local settingsBtn = T.Button(w, 98, 28, "All Settings")
        settingsBtn:SetPoint("LEFT", moveHud, "RIGHT", 6, 0)
        settingsBtn:SetScript("OnClick", function()
            FP.db.welcomed = true
            w:Hide()
            UI.ShowOptions("hud")
        end)

        local doneBtn = T.Button(w, 114, 28, "Start Playing")
        doneBtn:SetPoint("BOTTOMRIGHT", -18, 18)
        doneBtn:SetScript("OnClick", function()
            FP.db.welcomed = true
            w:Hide()
        end)

        w._sync = function()
            local ac = (T.AccentHex and T.AccentHex()) or "|cff33f29e"
            hTitle:SetText(ac .. "EZGG|r  |cffffffff— All-in-One Forever HUD & Companion|r")
            hSub:SetText("|cff9aa4b4Quest & Dungeon Tracker · Waypoint Arrow · Crafting & Market · Travel Gear Swap · Auto-Lock Tools · 1-Click Skinning & Fishing. Click your minimap icon or type " .. ac .. "/ezgg|r anytime.|r")
            s1:SetText(ac .. "1. PICK YOUR THEME|r  |cff8a909e(updates live right behind this window!)|r")
            s2:SetText(ac .. "2. PICK YOUR HUD LAYOUT|r  |cff8a909e(bars, fonts & alerts)|r")
            s3:SetText(ac .. "3. RECOMMENDED BASICS|r  |cff8a909e(change anytime in Settings)|r")
            local curSkin = T.WindowSkin and T.WindowSkin() or "forged"
            for _, sb in ipairs(w.skinBtns) do
                sb:SetActive(sb._skinKey == curSkin)
            end
            for _, pb in ipairs(w.presetBtns) do
                local p = pb._preset
                local match = (FP.db.hudStyle or "glass") == p.hudStyle
                    and (FP.db.hudFont or "classic_outline") == p.hudFont
                    and (FP.db.hudFontSize or "normal") == p.hudFontSize
                    and (FP.db.alertStyle or "banner") == p.alertStyle
                pb:SetActive(match)
            end
            w.cbHideExt.refresh()
            w.cbKeep.refresh()
            w.cbTravel.refresh()
        end
        welcomeWin = w
    end
    welcomeWin._sync()
    welcomeWin:Show()
end

FP:On("PLAYER_LOGIN", function()
    pcall(registerBlizzOptions)
    if FP.db and not FP.db.welcomed then
        FP:Schedule("welcome", 2.5, function()
            if FP.db and not FP.db.welcomed and not (InCombatLockdown and InCombatLockdown()) then
                UI.ShowWelcome()
            end
        end)
    end
end)
