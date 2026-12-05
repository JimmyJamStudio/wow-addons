-- Forever Planner: recommended visual & quality-of-life console commands (/fp tweaks)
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
        desc = "Lets Forever Planner spot and mark quest enemies from as far away as Forever allows.",
    },
    {
        cvar = "nameplateShowEnemies", value = "1", fallback = "0",
        title = "Always Show Enemy Nameplates",
        desc = "Keeps enemy nameplates visible (same as pressing V) so floating quest icons appear automatically.",
    },
    {
        cvar = "SoftTargetInteract", value = "3", fallback = "1",
        title = "Enable Soft-Interact (Ground Pickups)",
        desc = "Lets Forever Planner alert you near clickable quest objects (like ZF tablets) and enables the Interact Key (F).",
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
-- Window: /fp tweaks
---------------------------------------------------------------------------
local win, scroll, content
local rowFrames = {}

local function buildWindow()
    win = CreateFrame("Frame", "ForeverPlannerTweaks", UIParent)
    win:SetSize(640, 520)
    win:SetPoint("CENTER")
    win:SetFrameStrata("DIALOG")
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    win:SetClampedToScreen(true)
    tinsert(UISpecialFrames, "ForeverPlannerTweaks")

    local bg = win:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.05, 0.05, 0.08, 0.96)
    local edge = win:CreateTexture(nil, "BORDER")
    edge:SetPoint("TOPLEFT"); edge:SetPoint("TOPRIGHT"); edge:SetHeight(2)
    edge:SetColorTexture(0.2, 1, 0.6, 0.8)

    local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -12)
    title:SetText("Forever Planner: visual & QoL tweaks")

    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)

    local sub = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    sub:SetPoint("TOPLEFT", 16, -34)
    sub:SetWidth(604)
    sub:SetJustifyH("LEFT")
    sub:SetText("Recommended WoW console commands (/console ...) to sharpen visuals and help quest spotting. Nothing changes until you click Apply; Reset restores Blizzard's default.")

    scroll = CreateFrame("ScrollFrame", "ForeverPlannerTweaksScroll", win, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 14, -64)
    scroll:SetPoint("BOTTOMRIGHT", -32, 14)

    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(580, 100)
    scroll:SetScrollChild(content)

    local y = 0
    for i, item in ipairs(TW.LIST) do
        if item.header then
            if i > 1 then y = y - 10 end
            local h = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            h:SetPoint("TOPLEFT", 4, y)
            h:SetText("|cff33ff99" .. item.header .. "|r")
            y = y - 22
        else
            local row = CreateFrame("Frame", nil, content)
            row:SetSize(576, 46)
            row:SetPoint("TOPLEFT", 0, y)

            local rbg = row:CreateTexture(nil, "BACKGROUND")
            rbg:SetAllPoints()
            rbg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.03 or 0.05)

            row.item = item
            row.title = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            row.title:SetPoint("TOPLEFT", 8, -5)
            row.title:SetText(item.title)

            row.status = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.status:SetPoint("LEFT", row.title, "RIGHT", 10, 0)

            row.desc = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            row.desc:SetPoint("TOPLEFT", 8, -21)
            row.desc:SetWidth(432)
            row.desc:SetJustifyH("LEFT")
            row.desc:SetWordWrap(false)
            row.desc:SetText(item.desc)

            row.cmd = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            row.cmd:SetPoint("TOPLEFT", 8, -33)
            row.cmd:SetText("|cff70a8ff/console " .. item.cvar .. " " .. item.value .. "|r")

            row.reset = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
            row.reset:SetSize(58, 22)
            row.reset:SetPoint("RIGHT", -6, 0)
            row.reset:SetText("Reset")
            row.reset:SetScript("OnClick", function() TW.Reset(item) end)

            row.apply = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
            row.apply:SetSize(64, 22)
            row.apply:SetPoint("RIGHT", row.reset, "LEFT", -6, 0)
            row.apply:SetText("Apply")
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
                    GameTooltip:AddLine("Not available on this client.", 0.6, 0.6, 0.6)
                end
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave", function() GameTooltip:Hide() end)

            rowFrames[#rowFrames + 1] = row
            y = y - 50
        end
    end
    content:SetHeight(math.max(100, -y + 8))
end

function TW.Refresh()
    if not (win and win:IsShown()) then return end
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

function TW.Toggle()
    if not win then buildWindow() end
    if win:IsShown() then
        win:Hide()
    else
        win:Show()
        TW.Refresh()
    end
end
