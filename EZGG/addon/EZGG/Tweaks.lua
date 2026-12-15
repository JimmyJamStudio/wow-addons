-- EZGG: recommended visual & quality-of-life console commands (/ezgg tweaks)
-- Every tweak is manual opt-in (Apply / Reset) and only changes CVars out of combat.
local _, FP = ...
local TW = {}
FP.Tweaks = TW

local function getCVar(name)
    local fn = (C_CVar and C_CVar.GetCVar) or GetCVar
    if not fn then return nil end
    local ok, val = pcall(fn, name)
    return ok and val or nil
end

local function getCVarDefault(name)
    local fn = (C_CVar and C_CVar.GetCVarDefault) or GetCVarDefault
    if not fn then return nil end
    local ok, val = pcall(fn, name)
    return ok and val or nil
end

local function setCVar(name, value)
    if InCombatLockdown and InCombatLockdown() then
        FP:Print("Console commands can't be changed during combat. Try again once combat ends.")
        return false
    end
    local fn = (C_CVar and C_CVar.SetCVar) or SetCVar
    if not fn then return false end
    local ok = pcall(fn, name, tostring(value))
    -- The player chose this value on purpose (Fast Interact / Apply / Reset): Fishing must not
    -- "restore" its remembered pre-fishing value over it when the pole comes off.
    if ok and FP.Fishing and FP.Fishing.ForgetSavedCVar then FP.Fishing.ForgetSavedCVar(name) end
    return ok and true or false
end

-- Curated safe CVars for WoW Forever: Visuals & Camera, plus Gameplay & Questing.
TW.LIST = {
    { header = "Visuals & Camera" },
    {
        cvar = "cameraDistanceMaxZoomFactor", value = "2.6", fallback = "1.9",
        title = "Max Camera Zoom",
        desc = "Lets you zoom the camera all the way out for better dungeon & open-world awareness.",
    },
    {
        cvar = "farclip", value = "10000", fallback = "5000",
        title = "Farther View Distance",
        desc = "Pushes horizon fog farther back so zones feel bigger and landmarks pop earlier.",
    },
    {
        cvar = "groundEffectDensity", value = "256", fallback = "64",
        title = "Lush Ground Clutter Density",
        desc = "Raises grass, flowers, and ground foliage density to ultra.",
    },
    {
        cvar = "groundEffectDist", value = "260", fallback = "140",
        title = "Farther Ground Clutter Distance",
        desc = "Keeps grass and foliage rendered farther out instead of popping in near your feet.",
    },
    {
        cvar = "weatherDensity", value = "3", fallback = "2",
        title = "Full Weather Effects",
        desc = "Maxes out rain, snow, and sandstorm intensity.",
    },
    {
        cvar = "rippleDetail", value = "2", fallback = "1",
        title = "Water Ripples & Reflections",
        desc = "Richer water ripples when swimming, walking in streams, or fishing.",
    },
    {
        cvar = "particleDensity", value = "100", fallback = "80",
        title = "Ultra Spell Particle Density",
        desc = "Sharper, fuller spell effects and environmental glows.",
    },
    {
        cvar = "ffxDeath", value = "0", fallback = "1",
        title = "Clear Ghost / Death Screen",
        desc = "Removes the washed-out grey blur while running back to your corpse.",
    },
    {
        cvar = "ffxGlow", value = "0", fallback = "1",
        title = "Sharper Image (No Fullscreen Glow)",
        desc = "Turns off the hazy bloom filter for a crisper look (Reset restores classic warm glow).",
    },

    { header = "Gameplay & Questing" },
    {
        cvar = "nameplateMaxDistance", value = "60", altValue = "41", fallback = "20",
        title = "Max Nameplate Distance",
        desc = "Lets EZGG spot and mark quest enemies from as far away as Forever allows.",
    },
    {
        cvar = "nameplateShowEnemies", value = "1", fallback = "0",
        title = "Always Show Enemy Nameplates",
        desc = "Keeps enemy nameplates visible (same as pressing V) so floating quest icons appear automatically.",
    },
    {
        cvar = "SoftTargetInteract", value = "3", fallback = "1",
        title = "Enable Soft-Interact (Fast Skin & Pickups)",
        desc = "Auto-locks nearby skinnable corpses and quest objects so pressing your Interact Key (F) skins or loots instantly without clicking.",
    },
    {
        cvar = "SoftTargetInteractArc", value = "2", fallback = "0",
        title = "Wide Soft-Interact Cone (Fast Skinning)",
        desc = "Widens Soft-Interact to a full cone around your character so you can tap your Interact Key to skin corpses at your feet without aiming.",
    },
    {
        cvar = "SoftTargetIconInteract", value = "1", fallback = "0",
        title = "Floating Icon Over Skinnable Corpses",
        desc = "Shows Blizzard's native interact / skinning icon directly above skinnable corpses and interactive NPCs.",
    },
    {
        cvar = "SoftTargetIconGameObject", value = "1", fallback = "0",
        title = "Floating Icon Over Clickable Objects",
        desc = "Shows Blizzard's native interact icon directly above nearby quest tablets, crates, and chests.",
    },
    {
        cvar = "instantQuestText", value = "1", fallback = "0",
        title = "Instant Quest Text",
        desc = "Displays full quest text right away instead of slowly scrolling it in.",
    },
    {
        cvar = "autoLootDefault", value = "1", fallback = "0",
        title = "Auto Loot",
        desc = "Loots everything in one right-click (hold Shift to open the loot window normally).",
    },
}

-- One-click Fast Skinning setup: enables wide Soft-Interact + Instant Fast Auto-Loot
-- and optionally binds INTERACTTARGET if no key is bound yet.
function TW.EnableFastSkinning(bindKey)
    if InCombatLockdown and InCombatLockdown() then
        FP:Print("Can't change Fast Skinning keybinds/CVars during combat. Try right after combat!")
        return false
    end
    setCVar("SoftTargetInteract", "3")
    setCVar("SoftTargetInteractArc", "2")
    setCVar("SoftTargetIconInteract", "1")
    setCVar("autoLootDefault", "1")
    FP.db = FP.db or {}
    FP.db.fastLoot = true
    local curKey = GetBindingKey and GetBindingKey("INTERACTTARGET")
    if bindKey and bindKey ~= "" and SetBinding then
        local ok, bound = pcall(SetBinding, bindKey, "INTERACTTARGET")
        if ok and bound ~= false then
            if SaveBindings and GetCurrentBindingSet then
                pcall(SaveBindings, GetCurrentBindingSet())
            end
            curKey = bindKey
        end
    end
    FP:Print(string.format("|cff33f29eFast Interact enabled!|r Wide Soft-Interact + Instant Fast-Loot ON%s.",
        curKey and (" — tap |cffffd240[" .. curKey .. "]|r to skin corpses, reel fishing bobbers, or grab quest objects (even in combat!)")
            or " — set your Interact Key in Tweaks (or run /ezgg skin F)"))
    TW.Refresh()
    return true
end

-- Instant Fast Auto-Loot: empties every loot slot in 1 frame on LOOT_READY
-- (cuts ~0.4s off Blizzard's staggered auto-loot so beasts become skinnable immediately).
local lastFastLootAt = 0
local function onLootReady()
    if not (FP.db and FP.db.fastLoot ~= false) then return end
    if not (GetNumLootItems and LootSlot) then return end
    local autoOn = GetCVarBool and GetCVarBool("autoLootDefault")
    local modHeld = IsModifiedClick and IsModifiedClick("AUTOLOOTTOGGLE")
    -- XOR: auto-loot fires when autoLootDefault is ON and Shift isn't held (or vice versa)
    if (autoOn and not modHeld) or ((not autoOn) and modHeld) then
        local t = GetTime and GetTime() or 0
        if t - lastFastLootAt < 0.05 then return end
        lastFastLootAt = t
        local n = GetNumLootItems() or 0
        for i = n, 1, -1 do
            pcall(LootSlot, i)
        end
    end
end
FP:On("LOOT_READY", onLootReady)

local function valuesMatch(cur, want, alt)
    if cur == nil then return false end
    local cn, wn = tonumber(cur), tonumber(want)
    if cn and wn and math.abs(cn - wn) < 0.01 then return true end
    if alt then
        local an = tonumber(alt)
        if cn and an and math.abs(cn - an) < 0.01 then return true end
    end
    return tostring(cur) == tostring(want)
end

function TW.Apply(item)
    if not item or not item.cvar then return false end
    local cur = getCVar(item.cvar)
    if cur == nil then
        FP:Print(item.cvar .. " isn't available on this WoW client.")
        return false
    end
    if not setCVar(item.cvar, item.value) then return false end
    local after = getCVar(item.cvar)
    -- If the client rejected a higher value (e.g. nameplateMaxDistance 60 -> fallback 41), try altValue.
    if item.altValue and after == cur and not valuesMatch(after, item.value) then
        setCVar(item.cvar, item.altValue)
        after = getCVar(item.cvar)
    end
    FP:Print(string.format("Set |cffffd200%s|r = |cff40ff40%s|r  (/console %s %s)",
        item.title, tostring(after or item.value), item.cvar, tostring(after or item.value)))
    TW.Refresh()
    return true
end

function TW.Reset(item)
    if not item or not item.cvar then return false end
    local def = getCVarDefault(item.cvar) or item.fallback
    if def == nil then
        FP:Print("No default value known for " .. item.cvar .. ".")
        return false
    end
    if not setCVar(item.cvar, def) then return false end
    local after = getCVar(item.cvar)
    FP:Print(string.format("Reset |cffffd200%s|r to default (|cff9d9d9d%s|r).", item.title, tostring(after or def)))
    TW.Refresh()
    return true
end

---------------------------------------------------------------------------
-- Window: /ezgg tweaks
---------------------------------------------------------------------------
local win, scroll, content
local rowFrames = {}
local skinCard, fishCard

local function refreshSkinCard()
    if not skinCard then return end
    local raw = GetBindingKey and GetBindingKey("INTERACTTARGET")
    local short = (FP.UI and FP.UI.FormatBindKey and FP.UI.FormatBindKey(raw)) or raw
    local softOk = valuesMatch(getCVar("SoftTargetInteract"), "3") and valuesMatch(getCVar("SoftTargetInteractArc"), "2")
    if short then
        skinCard.status:SetText(softOk
            and ("|cff33f29eReady · Key: [" .. short .. "]|r")
            or ("|cffffd240Key: [" .. short .. "] (click to enable wide cone)|r"))
        skinCard.bindBtn:SetText("Key: " .. short)
    else
        skinCard.status:SetText("|cffff8040No Interact Key bound yet|r")
        skinCard.bindBtn:SetText("Set Interact Key")
    end
end

local function refreshFishCard()
    if not (fishCard and FP.Fishing) then return end
    local k1 = FP.Fishing.GetBoundKeys and FP.Fishing.GetBoundKeys()
    local short = (FP.UI and FP.UI.FormatBindKey and FP.UI.FormatBindKey(k1)) or k1
    local cfg = FP.Fishing.DB and FP.Fishing.DB() or {}
    local poleOn = FP.Fishing.IsFishingPoleEquipped and FP.Fishing.IsFishingPoleEquipped()
    local dblTxt = (cfg.doubleClick ~= false) and "Double Right-Click ON" or "Double Right-Click OFF"
    if short then
        fishCard.status:SetText("|cff33f29eReady · Key: [" .. short .. "] · " .. dblTxt .. "|r")
        fishCard.bindBtn:SetText("Key: " .. short)
    else
        fishCard.status:SetText("|cff9aa4b4" .. dblTxt .. " (optional key)|r")
        fishCard.bindBtn:SetText("Set Fish Key")
    end
    if fishCard.poleBtn then
        local on = FP.Fishing.GearOn and FP.Fishing.GearOn() or poleOn
        fishCard.poleBtn:SetText(on and "Gear Back On" or "Fishing Gear")
    end
    if fishCard.dblCB and fishCard.dblCB.refresh then fishCard.dblCB.refresh() end
    if fishCard.lureCB and fishCard.lureCB.refresh then fishCard.lureCB.refresh() end
end

local function buildWindow()
    local T = FP.Theme
    win = T.Window("EZGGTweaks", 680, 530, "Visual & QoL Tweaks")
    if T.AttachHub then T.AttachHub(win, "tweaks") end

    local sub = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    sub:SetPoint("TOPLEFT", 16, -44)
    sub:SetWidth(870)
    sub:SetJustifyH("LEFT")
    sub:SetText("Recommended WoW console commands (/console ...) to sharpen visuals and help quest spotting. Nothing changes until you click Apply; Reset restores Blizzard's default.")

    scroll = CreateFrame("ScrollFrame", "EZGGTweaksScroll", win, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 14, -74)
    scroll:SetPoint("BOTTOMRIGHT", -30, 14)
    T.StyleScrollBar(scroll)

    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(862, 100)
    scroll:SetScrollChild(content)

    -- Featured 1-Click Fast Skinning & Interact Key card at top of Tweaks
    local y = 0
    local sc = CreateFrame("Frame", nil, content)
    sc:SetSize(856, 54)
    sc:SetPoint("TOPLEFT", 0, y)
    T.Backdrop(sc, { 0.06, 0.14, 0.11, 0.90 }, T.C.ACCENT_BORDER, T.C.ACCENT)
    sc.title = sc:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    sc.title:SetPoint("TOPLEFT", 10, -8)
    sc.title:SetText("|cff33f29eFast Skinning, Fishing & Interact Key|r")
    sc.status = sc:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sc.status:SetPoint("LEFT", sc.title, "RIGHT", 10, 0)
    sc.desc = sc:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    sc.desc:SetPoint("TOPLEFT", 10, -25)
    sc.desc:SetWidth(710)
    sc.desc:SetJustifyH("LEFT")
    sc.desc:SetWordWrap(false)
    sc.desc:SetText("Bind any key, Mouse Wheel, or MB4/MB5 — skins corpses, reels bobbers & loots fast with Soft-Interact.")
    sc.bindBtn = T.Button(sc, 118, 24, "Set Interact Key", { small = true, primary = true })
    sc.bindBtn:SetPoint("RIGHT", -10, 0)
    if FP.UI and FP.UI.AttachInteractKeyCapture then
        FP.UI.AttachInteractKeyCapture(sc.bindBtn, refreshSkinCard)
    else
        sc.bindBtn:SetScript("OnClick", function() TW.EnableFastSkinning("F"); refreshSkinCard() end)
    end
    skinCard = sc
    y = y - 62

    -- Featured One-Button Fishing (True Cast & Reel on 1 Key/Mouse Button + Double Right-Click)
    local fc = CreateFrame("Frame", nil, content)
    fc:SetSize(856, 72)
    fc:SetPoint("TOPLEFT", 0, y)
    T.Backdrop(fc, { 0.05, 0.11, 0.15, 0.90 }, T.C.ACCENT_BORDER, T.C.ACCENT)
    fc.title = fc:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fc.title:SetPoint("TOPLEFT", 10, -8)
    fc.title:SetText("|cff33f29eOne-Button Fishing (Cast & Reel)|r")
    fc.status = fc:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fc.status:SetPoint("LEFT", fc.title, "RIGHT", 10, 0)
    fc.desc = fc:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    fc.desc:SetPoint("TOPLEFT", 10, -25)
    fc.desc:SetWidth(710)
    fc.desc:SetJustifyH("LEFT")
    fc.desc:SetWordWrap(false)
    fc.desc:SetText("Same button casts Fishing (auto-lure) & reels bobbers via Soft-Interact. Right-click button to clear.")
    fc.dblCB = T.Checkbox(fc, "Double Right-Click water (with pole)",
        function() return not FP.Fishing or (FP.Fishing.DB().doubleClick ~= false) end,
        function(v)
            if FP.Fishing then FP.Fishing.DB().doubleClick = v end
            refreshFishCard()
        end, { small = true })
    fc.dblCB:SetPoint("TOPLEFT", 10, -45)
    fc.lureCB = T.Checkbox(fc, "Auto-apply best Lure",
        function() return not FP.Fishing or (FP.Fishing.DB().autoLure ~= false) end,
        function(v)
            if FP.Fishing then
                FP.Fishing.DB().autoLure = v
                FP.Fishing.SyncCastButton()
            end
            refreshFishCard()
        end, { small = true })
    fc.lureCB:SetPoint("LEFT", fc.dblCB.label, "RIGHT", 18, 0)

    fc.bindBtn = T.Button(fc, 118, 22, "Set Fish Key", { small = true, primary = true })
    fc.bindBtn:SetPoint("TOPRIGHT", -10, -10)
    if FP.Fishing and FP.Fishing.AttachKeyCapture then
        FP.Fishing.AttachKeyCapture(fc.bindBtn, refreshFishCard)
    end
    fc.poleBtn = T.Button(fc, 118, 20, "Fishing Gear", { small = true })
    fc.poleBtn:SetPoint("TOPRIGHT", -10, -42)
    fc.poleBtn:SetScript("OnClick", function()
        if FP.Fishing and FP.Fishing.ToggleGear then FP.Fishing.ToggleGear() end
        refreshFishCard()
    end)
    fishCard = fc
    y = y - 82

    for i, item in ipairs(TW.LIST) do
        if item.header then
            if i > 1 then y = y - 10 end
            local h = content:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            h:SetPoint("TOPLEFT", 4, y)
            h:SetText("|cff33f29e" .. item.header:upper() .. "|r")
            local div = T.Divider(content, 854)
            div:SetPoint("TOPLEFT", 4, y - 15)
            y = y - 22
        else
            local row = CreateFrame("Frame", nil, content)
            row:SetSize(856, 48)
            row:SetPoint("TOPLEFT", 0, y)

            local rbg = row:CreateTexture(nil, "BACKGROUND")
            rbg:SetAllPoints()
            rbg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.025 or 0.045)

            row.item = item
            row.title = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            row.title:SetPoint("TOPLEFT", 8, -5)
            row.title:SetText(item.title)

            row.status = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.status:SetPoint("LEFT", row.title, "RIGHT", 10, 0)

            row.desc = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            row.desc:SetPoint("TOPLEFT", 8, -21)
            row.desc:SetWidth(704)
            row.desc:SetJustifyH("LEFT")
            row.desc:SetWordWrap(false)
            row.desc:SetText(item.desc)

            row.cmd = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            row.cmd:SetPoint("TOPLEFT", 8, -34)
            row.cmd:SetText("|cff6bb0ff/console " .. item.cvar .. " " .. item.value .. "|r")

            row.reset = T.Button(row, 58, 22, "Reset", { small = true })
            row.reset:SetPoint("RIGHT", -6, 0)
            row.reset:SetScript("OnClick", function() TW.Reset(item) end)

            row.apply = T.Button(row, 64, 22, "Apply", { small = true, primary = true })
            row.apply:SetPoint("RIGHT", row.reset, "LEFT", -6, 0)
            row.apply:SetScript("OnClick", function() TW.Apply(item) end)

            row:EnableMouse(true)
            row:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(item.title)
                GameTooltip:AddLine(item.desc, 1, 1, 1, true)
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("Command: /console " .. item.cvar .. " " .. item.value, 0.45, 0.7, 1)
                local cur = getCVar(item.cvar)
                local def = getCVarDefault(item.cvar) or item.fallback
                if cur ~= nil then
                    GameTooltip:AddLine(string.format("Current: %s   (Default: %s)", tostring(cur), tostring(def or "?")), 0.8, 0.8, 0.8)
                else
                    GameTooltip:AddLine("Not available on this client.", 0.82, 0.86, 0.92)
                end
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave", function() GameTooltip:Hide() end)

            rowFrames[#rowFrames + 1] = row
            y = y - 52
        end
    end
    content:SetHeight(math.max(100, -y + 8))
end

function TW.Refresh()
    if not (win and win:IsShown()) then return end
    refreshSkinCard()
    refreshFishCard()
    for _, row in ipairs(rowFrames) do
        local item = row.item
        local cur = getCVar(item.cvar)
        if cur == nil then
            row.status:SetText("|cff808080Not on this client|r")
            row.apply:Disable()
            row.reset:Disable()
        elseif valuesMatch(cur, item.value, item.altValue) then
            row.status:SetText("|cff40ff40Applied (" .. tostring(cur) .. ")|r")
            row.apply:Enable()
            row.reset:Enable()
        else
            row.status:SetText("|cff9d9d9dCurrent: " .. tostring(cur) .. "|r")
            row.apply:Enable()
            row.reset:Enable()
        end
    end
end

function TW.Show()
    if not win then buildWindow() end
    win:Show()
    TW.Refresh()
end

function TW.Toggle()
    if not win then buildWindow() end
    if win:IsShown() then
        win:Hide()
    else
        win:Show()
        TW.Refresh()
    end
end
