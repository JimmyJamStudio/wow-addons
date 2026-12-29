-- EZGG: shared flat dark-slate + emerald UI theme
-- Keeps every window, tab, button, checkbox, input, and HUD bar consistent
-- without relying on BackdropTemplate or Classic red beveled chrome.
local _, FP = ...
local T = {}
FP.Theme = T

local MEDIA = "Interface\\AddOns\\EZGG\\Media\\"
T.MEDIA = {
    MEDALLION    = MEDIA .. "medallion.tga",
    CORNER       = MEDIA .. "corner-forged.tga",
    FILIGREE_BAR = MEDIA .. "filigree-bar.tga",
    BORDER_H     = MEDIA .. "border-h.tga",
    BORDER_V     = MEDIA .. "border-v.tga",
    BTN_NORMAL   = MEDIA .. "btn-normal.tga",
    BTN_PRIMARY  = MEDIA .. "btn-primary.tga",
    BTN_WARN     = MEDIA .. "btn-warn.tga",
    BG_DUNGEONS  = MEDIA .. "bg-dungeons.tga",
    BG_AZEROTH   = MEDIA .. "bg-azeroth.tga",
    BG_SECRETS   = MEDIA .. "bg-secrets.tga",
    BG_CRAFTING  = MEDIA .. "bg-crafting.tga",
    HEADER_SHEEN = MEDIA .. "header-sheen.tga",
    GLOW_TOP     = MEDIA .. "glow-top.tga",
    TAB_GLOW     = MEDIA .. "tab-glow.tga",
    ROW_ACTIVE   = MEDIA .. "row-active.tga",
    BAR_FILL     = MEDIA .. "bar-fill.tga",
    ARROW        = MEDIA .. "arrow.tga",
    ARROW3D      = MEDIA .. "arrow3d.tga",
}
local forgedButtons = {}

T.WINDOW_SKINS = {
    { key = "forged",      label = "Emerald Forged",    desc = "Beveled dark forged-iron frame, emerald corner filigree, EZ GG crest medallion, and per-tab Warcraft backdrop art." },
    { key = "warcraft",    label = "Warcraft Classic",  desc = "Blends natively with Blizzard's Classic UI: warm dark-oak stone, burnished gold trim & titles, and classic crimson-red Warcraft buttons." },
    { key = "atmospheric", label = "Atmospheric Glass", desc = "Sleek frosted dark glass with subtle midnight Azeroth mist backdrop, emerald aura, and EZ GG crest medallion." },
    { key = "slate",       label = "Clean Slate",       desc = "Ultra-minimal flat dark-slate window style with zero decorative textures." },
}

function T.WindowSkin()
    return (FP.db and FP.db.windowSkin) or "forged"
end

function T.WindowSkinLabel(key)
    key = key or T.WindowSkin()
    for _, s in ipairs(T.WINDOW_SKINS) do
        if s.key == key then return s.label end
    end
    return "Emerald Forged"
end

local HUB_BACKDROP = {
    dungeons = T.MEDIA.BG_DUNGEONS,
    raids    = T.MEDIA.BG_DUNGEONS,
    secrets  = T.MEDIA.BG_SECRETS,
    attune   = T.MEDIA.BG_SECRETS,
    craft    = T.MEDIA.BG_CRAFTING,
    market   = T.MEDIA.BG_CRAFTING,
    macros   = T.MEDIA.BG_CRAFTING,
    tweaks   = T.MEDIA.BG_AZEROTH,
    options  = T.MEDIA.BG_AZEROTH,
}

T.C = {
    BG             = { 0.06, 0.07, 0.10, 0.96 },
    HUD_BG         = { 0.05, 0.06, 0.09, 0.82 },
    HEADER_BG      = { 0.09, 0.10, 0.14, 0.98 },
    POPUP_BG       = { 0.08, 0.09, 0.13, 0.98 },
    INPUT_BG       = { 0.04, 0.05, 0.08, 0.95 },
    BORDER         = { 1.00, 1.00, 1.00, 0.10 },
    BORDER_MED     = { 1.00, 1.00, 1.00, 0.18 },
    ACCENT         = { 0.20, 0.95, 0.62, 1.00 }, -- #33f29e
    ACCENT_SOFT    = { 0.20, 0.95, 0.62, 0.16 },
    ACCENT_BORDER  = { 0.20, 0.95, 0.62, 0.65 },
    GOLD           = { 1.00, 0.82, 0.20, 0.95 },
    BTN_BG         = { 0.13, 0.15, 0.21, 0.95 },
    BTN_PRIMARY    = { 0.10, 0.30, 0.23, 0.96 },
    BTN_ACTIVE     = { 0.12, 0.36, 0.26, 0.96 },
    BTN_WARN       = { 0.34, 0.20, 0.08, 0.96 },
    WARN_BORDER    = { 1.00, 0.62, 0.22, 0.85 },
    BTN_DISABLED   = { 0.10, 0.11, 0.15, 0.70 },
    TAB_BG         = { 0.10, 0.11, 0.16, 0.85 },
    TAB_ACTIVE     = { 0.13, 0.16, 0.22, 0.98 },
    ROW_EVEN       = { 1.00, 1.00, 1.00, 0.025 },
    ROW_HOVER      = { 0.20, 0.95, 0.62, 0.11 },
    CLOSE_HOVER    = { 0.85, 0.22, 0.22, 0.55 },
    -- Authentic Blizzard Warcraft Classic palette (used when Window Skin == "warcraft")
    WOW_BG         = { 0.09, 0.07, 0.05, 0.97 },
    WOW_HUD_BG     = { 0.09, 0.07, 0.05, 0.86 },
    WOW_HEADER_BG  = { 0.15, 0.10, 0.06, 0.99 },
    WOW_BORDER     = { 0.72, 0.56, 0.22, 0.85 },
    WOW_ACCENT     = { 0.96, 0.76, 0.18, 1.00 },
    WOW_BTN_BG     = { 0.40, 0.08, 0.07, 0.96 },
    WOW_BTN_PRI    = { 0.56, 0.12, 0.09, 0.98 },
    WOW_BTN_BORDER = { 0.82, 0.64, 0.22, 0.92 },
    WOW_BTN_HOVER  = { 1.00, 0.82, 0.24, 0.22 },
}

local function setColor(tex, c)
    tex:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
end

-- Flat background + 1px border on all 4 sides + subtle top sheen + optional 2px accent & soft drop shadow.
function T.Backdrop(frame, bgColor, borderColor, accentColor, opts)
    bgColor = bgColor or T.C.BG
    borderColor = borderColor or T.C.BORDER

    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    setColor(bg, bgColor)
    frame._fpBg = bg

    local top = frame:CreateTexture(nil, "BORDER")
    top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(1)
    setColor(top, borderColor)

    local bot = frame:CreateTexture(nil, "BORDER")
    bot:SetPoint("BOTTOMLEFT"); bot:SetPoint("BOTTOMRIGHT"); bot:SetHeight(1)
    setColor(bot, borderColor)

    local left = frame:CreateTexture(nil, "BORDER")
    left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT"); left:SetWidth(1)
    setColor(left, borderColor)

    local right = frame:CreateTexture(nil, "BORDER")
    right:SetPoint("TOPRIGHT"); right:SetPoint("BOTTOMRIGHT"); right:SetWidth(1)
    setColor(right, borderColor)

    frame._fpBorder = { top, bot, left, right }

    -- Subtle 1px inner top highlight gives dark-glass panels tactile depth.
    local sheen = frame:CreateTexture(nil, "ARTWORK")
    sheen:SetPoint("TOPLEFT", 1, accentColor and -3 or -1)
    sheen:SetPoint("TOPRIGHT", -1, accentColor and -3 or -1)
    sheen:SetHeight(1)
    sheen:SetColorTexture(1, 1, 1, 0.055)
    frame._fpSheen = sheen

    if accentColor then
        local accent = frame:CreateTexture(nil, "ARTWORK")
        accent:SetPoint("TOPLEFT", 1, -1)
        accent:SetPoint("TOPRIGHT", -1, -1)
        accent:SetHeight(2)
        setColor(accent, accentColor)
        frame._fpAccent = accent
    end

    -- Single clean subtle outer drop shadow on elevated windows, popups, and HUD cards.
    local wantShadow = (opts and opts.shadow) or (accentColor ~= nil and not (opts and opts.noShadow))
    if wantShadow then
        local sh = frame:CreateTexture(nil, "BACKGROUND", nil, -3)
        sh:SetPoint("TOPLEFT", -2, 1)
        sh:SetPoint("BOTTOMRIGHT", 3, -3)
        sh:SetColorTexture(0, 0, 0, 0.30)
        frame._fpShadow = { sh }
    end
end

-- Classic-safe native WoW iconography (zero external texture dependencies).
T.ICON = {
    LOGO       = "Interface\\AddOns\\EZGG\\Media\\logo",
    LOGO_SM    = "Interface\\AddOns\\EZGG\\Media\\logo-sm",
    QUEST_GET  = "Interface\\GossipFrame\\AvailableQuestIcon",
    QUEST_TURN = "Interface\\GossipFrame\\ActiveQuestIcon",
    QUEST_LOG  = "Interface\\GossipFrame\\IncompleteQuestIcon",
    READY      = "Interface\\RAIDFRAME\\ReadyCheck-Ready",
    ZONE       = "Interface\\Icons\\INV_Misc_Map_01",
    DUNGEON    = "Interface\\Icons\\INV_Misc_Key_03",
    ATTUNE     = "Interface\\Icons\\INV_Jewelry_Talisman_11",
    SECRETS    = "Interface\\Icons\\INV_Misc_Spyglass_02",
    SETS       = "Interface\\Icons\\INV_Chest_Chain_04",
    CRAFT      = "Interface\\Icons\\Trade_BlackSmithing",
    MARKET     = "Interface\\Icons\\INV_Misc_Coin_02",
    MACROS     = "Interface\\Icons\\INV_Misc_Note_01",
    TWEAKS     = "Interface\\Icons\\INV_Misc_Gear_01",
    SETTINGS   = "Interface\\Icons\\Trade_Engineering",
    MOUNT      = "Interface\\Icons\\Ability_Mount_RidingHorse",
    BAG        = "Interface\\Icons\\INV_Misc_Bag_08",
    ALERT      = "Interface\\Icons\\Spell_Shadow_DetectLesserInvisibility",
    CHEVRON    = "Interface\\ChatFrame\\ChatFrameExpandArrow",
}

-- Inline texture tag; automatically trims Blizzard's 8% dark frame off Interface\Icons\*.
function T.IconTag(path, size)
    if not path then return "" end
    local sz = size or 13
    if type(path) == "number" then -- a file ID (e.g. a currency's iconFileID): game icons, trim them too
        return string.format("|T%d:%d:%d:0:0:64:64:5:59:5:59|t", path, sz, sz)
    end
    if type(path) ~= "string" then return "" end
    if path:find("Interface\\Icons\\", 1, true) then
        return string.format("|T%s:%d:%d:0:0:64:64:5:59:5:59|t", path, sz, sz)
    end
    return string.format("|T%s:%d:%d:0:0|t", path, sz, sz)
end

---------------------------------------------------------------------------
-- Tooltip readability: one style for every EZGG tooltip.
--   * Notes / explanations: light blue-grey (never the old dim 0.55-0.65 grey).
--   * "How to use" lines ("Left-click: open  ·  Right-click: menu"): the key in gold, what it
--     does in near-white, so you can scan what each click does at a glance.
---------------------------------------------------------------------------
-- Small symbols as built-in game icons. The game's fonts have no ▸ ▾ ● ✓ ★ ≡ (they show as
-- empty boxes), so text never uses those characters (test-tooltips.lua checks).
T.ICON_EXPAND   = "|TInterface\\Buttons\\UI-PlusButton-Up:12:12:0:0|t"     -- collapsed section: click to open
T.ICON_COLLAPSE = "|TInterface\\Buttons\\UI-MinusButton-Up:12:12:0:0|t"    -- open section: click to close
T.ICON_CHECK    = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12:0:0|t"   -- done / affordable
T.ICON_DOT      = "|TInterface\\COMMON\\Indicator-Yellow:12:12:0:0|t"      -- active / to do
T.ICON_STAR     = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:12:12:0:0|t" -- pinned

T.TIP_NOTE = { 0.82, 0.86, 0.92 }
local TIP_KEY, TIP_ACT, TIP_SEP = "|cffffd24a", "|cffeef1f5", "  |cffaab3c1·|r  "

-- Dim greys used inside tooltip strings -> readable equivalents (same hue, brighter).
local TIP_GRAY_FIX = {
    ["9d9d9d"] = "c4c9d2", ["808080"] = "b8bec8", ["8a909e"] = "bcc3cf", ["6e7888"] = "aab3c1",
    ["7c8594"] = "b4bcc9", ["646c7a"] = "a8b0bd", ["9aa4b4"] = "c4ccd8", ["586070"] = "a0a9b6",
}

local function stripCodes(s)
    return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

function T.BrightenGrays(s)
    if type(s) ~= "string" then return s end
    return (s:gsub("|c([fF][fF])(%x%x%x%x%x%x)", function(a, hex)
        local fix = TIP_GRAY_FIX[hex:lower()]
        return "|c" .. a .. (fix or hex)
    end))
end

-- "Left-click: ...", "Shift+Drag: ...", "x: ...", or "Click to ..." lines.
function T.IsHintLine(line)
    if type(line) ~= "string" then return false end
    local plain = stripCodes(line)
    local key = plain:match("^%s*([^:]+):")
    if key and #key <= 30 then
        local k = key:lower()
        if k:find("click", 1, true) or k:find("drag", 1, true) or k:find("wheel", 1, true)
            or k == "x" or k == "*" or k == "+" then
            return true
        end
    end
    local first = plain:match("^%s*(%S+)")
    return first ~= nil and first:lower():find("click$") ~= nil and plain:find(" to ", 1, true) ~= nil
end

function T.FormatHint(text)
    if type(text) ~= "string" then return text end
    local plain = stripCodes(text)
    plain = plain:gsub("%s+·%s+", "\001"):gsub("%.%s%s+", ".\001")
    local parts = {}
    for part in (plain .. "\001"):gmatch("(.-)\001") do
        part = part:match("^%s*(.-)%s*$")
        if part ~= "" then
            local key, rest = part:match("^([^:]+):%s*(.*)$")
            if key and #key <= 30 and not key:find("/", 1, true) then
                parts[#parts + 1] = TIP_KEY .. key .. ":|r " .. TIP_ACT .. rest .. "|r"
            else
                parts[#parts + 1] = TIP_ACT .. part .. "|r"
            end
        end
    end
    return table.concat(parts, TIP_SEP)
end

-- Add a (multi-line) tooltip body: hint lines get the hint style, everything else is a
-- readable note in r, g, b (default T.TIP_NOTE), with dim inline greys brightened.
function T.AddTipBody(tt, body, r, g, b)
    if not (tt and tt.AddLine) or type(body) ~= "string" or body == "" then return end
    r, g, b = r or T.TIP_NOTE[1], g or T.TIP_NOTE[2], b or T.TIP_NOTE[3]
    for line in (body .. "\n"):gmatch("(.-)\n") do
        if line == "" then
            tt:AddLine(" ")
        elseif T.IsHintLine(line) then
            tt:AddLine(T.FormatHint(line), 1, 1, 1, true)
        else
            tt:AddLine(T.BrightenGrays(line), r, g, b, true)
        end
    end
end

-- Show "Title\nmore lines..." as a tooltip: the first line as a white title, the rest via AddTipBody.
function T.ShowTip(owner, anchor, text)
    if not (GameTooltip and owner) or type(text) ~= "string" then return end
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
    local first, rest = text:match("^(.-)\n(.*)$")
    GameTooltip:SetText(first or text, 1, 1, 1, 1, true)
    if rest and rest ~= "" then T.AddTipBody(GameTooltip, rest) end
    GameTooltip:Show()
end

-- Skin-aware primary accent color (burnished Warcraft gold in Warcraft Classic, EZGG emerald otherwise).
function T.AccentHex()
    return (T.WindowSkin and T.WindowSkin() == "warcraft") and "|cffffd240" or "|cff33f29e"
end

function T.AccentRGB()
    return (T.WindowSkin and T.WindowSkin() == "warcraft") and T.C.WOW_ACCENT or T.C.ACCENT
end

-- Crisp collapsible chevron texture (rotated Blizzard expand arrow).
function T.Chevron(parent, size)
    local sz = size or 12
    local tex = parent:CreateTexture(nil, "OVERLAY")
    tex:SetSize(sz, sz)
    tex:SetTexture(T.ICON.CHEVRON)
    function tex:SetExpanded(expanded)
        if self.SetRotation then
            self:SetRotation(expanded and (-math.pi / 2) or 0)
        end
        if self.SetVertexColor then
            if expanded then
                local ac = T.AccentRGB()
                self:SetVertexColor(ac[1], ac[2], ac[3], 0.95)
            elseif self.bright then
                self:SetVertexColor(1, 0.91, 0.67, 1)
            else
                self:SetVertexColor(0.58, 0.64, 0.74, 0.85)
            end
        end
    end
    tex:SetExpanded(true)
    return tex
end

function T.SetBorderColor(frame, color)
    if not frame._fpBorder then return end
    for _, edge in ipairs(frame._fpBorder) do setColor(edge, color) end
end

-- Fine brass corner caps leave the existing state-colored borders visible.
-- The inner gleam belongs to the button, so it never intercepts clicks.
function T.UtilityTrim(frame, slot)
    local length = slot and 5 or 8
    for _, corner in ipairs({"TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT"}) do
        local top = corner:find("TOP") ~= nil
        local x = corner:find("LEFT") and 1 or -1
        local y = top and -1 or 1
        for i = 1, 2 do
            local edge = frame:CreateTexture(nil, "OVERLAY")
            edge:SetPoint(corner, frame, corner, x, y)
            edge:SetSize(i == 1 and length or 1, i == 1 and 1 or length)
            if top then edge:SetColorTexture(1, 0.83, 0.48, 0.94)
            else edge:SetColorTexture(0.80, 0.54, 0.24, 0.90) end
        end
    end
    if frame.icon then
        local gleam = frame:CreateTexture(nil, "HIGHLIGHT")
        gleam:SetAllPoints(frame.icon)
        gleam:SetTexture(T.MEDIA.ROW_ACTIVE)
        gleam:SetAlpha(0.48)
    end
end

T.HUD_STYLES = {
    { key = "glass",   label = "Dark Glass" },
    { key = "minimal", label = "Minimal (Transparent)" },
    { key = "solid",   label = "Solid Dark" },
}

T.HUD_FONTS = {
    { key = "classic_outline", label = "Classic Bold (Friz + Outline)", path = "Fonts\\FRIZQT__.TTF", flags = "OUTLINE", bump = 0 },
    { key = "classic",         label = "Classic WoW (Friz Quadrata)",   path = "Fonts\\FRIZQT__.TTF", flags = "",        bump = 0 },
    { key = "sans_outline",    label = "Clean Sans + Outline",          path = "Fonts\\ARIALN.TTF",   flags = "OUTLINE", bump = 1 },
    { key = "sans",            label = "Clean Sans (Thin)",             path = "Fonts\\ARIALN.TTF",   flags = "",        bump = 1 },
}

T.HUD_FONT_SIZES = {
    { key = "small",  label = "Small",       sizes = { header = 13, section = 13, row = 11, sub = 11, counter = 11, alert = 13, alertCompact = 11 } },
    { key = "normal", label = "Normal",      sizes = { header = 15, section = 15, row = 13, sub = 12, counter = 13, alert = 15, alertCompact = 12 } },
    { key = "large",  label = "Large",       sizes = { header = 17, section = 17, row = 15, sub = 14, counter = 15, alert = 17, alertCompact = 14 } },
    { key = "xlarge", label = "Extra Large", sizes = { header = 19, section = 19, row = 17, sub = 16, counter = 17, alert = 19, alertCompact = 16 } },
}

T.ALERT_STYLES = {
    { key = "banner",  label = "Dark Banner" },
    { key = "minimal", label = "Floating Text (Transparent)" },
    { key = "compact", label = "Compact Pill" },
    { key = "chat",    label = "Chat Only (No banner)" },
}

T.HUD_PRESETS = {
    { key = "flagship", label = "Flagship Glass",    hudStyle = "glass",   hudFont = "classic_outline", hudFontSize = "normal", alertStyle = "banner",
      desc = "Dark translucent slate, crisp emerald accents, outlined Classic font." },
    { key = "minimal",  label = "Clean Minimal",     hudStyle = "minimal", hudFont = "sans_outline",    hudFontSize = "normal", alertStyle = "minimal",
      desc = "Borderless transparent HUD with floating text alerts." },
    { key = "classic",  label = "Classic Crisp",     hudStyle = "solid",   hudFont = "classic",         hudFontSize = "normal", alertStyle = "banner",
      desc = "Solid dark panels with classic Friz Quadrata text." },
    { key = "compact",  label = "Compact Pro",       hudStyle = "glass",   hudFont = "sans",            hudFontSize = "small",  alertStyle = "compact",
      desc = "High-density sleek sans typography with compact pill alerts." },
}

function T.ApplyHUDPreset(key)
    if not FP.db then return end
    for _, p in ipairs(T.HUD_PRESETS) do
        if p.key == key then
            FP.db.hudStyle = p.hudStyle
            FP.db.hudFont = p.hudFont
            FP.db.hudFontSize = p.hudFontSize
            FP.db.alertStyle = p.alertStyle
            if FP.ApplyHUDStyles then FP.ApplyHUDStyles() end
            if FP.Refresh then FP:Refresh() end
            return p
        end
    end
end

function T.HUDStyleLabel(key)
    for _, s in ipairs(T.HUD_STYLES) do
        if s.key == key then return s.label end
    end
    return "Dark Glass"
end

function T.HUDFontLabel(key)
    for _, f in ipairs(T.HUD_FONTS) do
        if f.key == key then return f.label end
    end
    return "Classic Bold (Friz + Outline)"
end

function T.HUDFontSizeLabel(key)
    for _, s in ipairs(T.HUD_FONT_SIZES) do
        if s.key == key then return s.label end
    end
    return "Normal"
end

-- Apply the player's chosen HUD font family & size preset to a FontString.
-- role: "header" | "section" | "row" | "sub" | "counter" | "alert" | "alertCompact"
function T.ApplyHUDFont(fs, role)
    if not (fs and fs.SetFont) then return end
    local fKey = (FP.db and FP.db.hudFont) or "classic_outline"
    local sKey = (FP.db and FP.db.hudFontSize) or "normal"
    local hudStyle = (FP.db and FP.db.hudStyle) or "glass"
    local fDef = T.HUD_FONTS[1]
    for _, f in ipairs(T.HUD_FONTS) do if f.key == fKey then fDef = f; break end end
    local sDef = T.HUD_FONT_SIZES[2]
    for _, s in ipairs(T.HUD_FONT_SIZES) do if s.key == sKey then sDef = s; break end end

    local baseSize = sDef.sizes[role or "row"] or 11
    local size = baseSize + (fDef.bump or 0)
    local flags = fDef.flags or ""
    if flags == "" and hudStyle == "minimal" and (role == "header" or role == "section" or role == "counter") then
        flags = "OUTLINE"
    end
    local ok = pcall(fs.SetFont, fs, fDef.path, size, flags)
    if not ok then
        pcall(fs.SetFont, fs, "Fonts\\FRIZQT__.TTF", baseSize, flags)
    end
    if fs.SetShadowOffset and fs.SetShadowColor then
        fs:SetShadowOffset(1, -1)
        fs:SetShadowColor(0, 0, 0, hudStyle == "minimal" and 0.98 or 0.92)
    end
end

function T.AlertStyleLabel(key)
    for _, s in ipairs(T.ALERT_STYLES) do
        if s.key == key then return s.label end
    end
    return "Dark Banner"
end

-- Compact XP badge for tracker rows ("9.9k" / "550") so quest titles stay on one line.
function FP.ShortXP(xp)
    if not (xp and xp > 0) then return nil end
    if xp >= 1000 then
        local tenths = math.floor(xp / 100 + 0.5)
        if tenths >= 100 or (tenths % 10 == 0) then
            return string.format("%dk", math.floor(tenths / 10 + 0.5))
        end
        return string.format("%.1fk", tenths / 10)
    end
    return tostring(math.floor(xp + 0.5))
end

-- The XP a quest gives, as a badge after its name: " 6.4k XP" in the soft purple used for XP
-- in tooltips. "" when there's no XP.
FP.XP_COLOR = "|cffb48eff"
function FP.XPBadge(xp)
    local short = FP.ShortXP(xp)
    if not short then return "" end
    return " " .. FP.XP_COLOR .. short .. " XP|r"
end

-- Format a single quest objective line with crisp white current count + colored target count:
--   0/15   -> white 0 / warm gold 15 + crisp light label
--   4/15   -> white 4 / bright teal 15 + crisp white label (in progress!)
--   15/15  -> emerald 15/15 + muted sage label (done!)
function FP.FormatObjective(o)
    if type(o) ~= "table" or type(o.text) ~= "string" or o.text == "" then return nil end
    local txt = o.text
    local cur, req, label = txt:match("^%s*(%d+)%s*/%s*(%d+)%s+(.+)$")
    if not cur then
        label, cur, req = txt:match("^%s*(.-)%s*:%s*(%d+)%s*/%s*(%d+)%s*$")
    end
    if cur and req and label then
        local cNum, rNum = tonumber(cur) or 0, tonumber(req) or 0
        local done = o.finished or (rNum > 0 and cNum >= rNum)
        if done then
            return string.format("|cff33f29e%s/%s|r |cff6f8f80%s|r", cur, req, label)
        elseif cNum > 0 then
            return string.format("|cffffffff%s|r|cff7c8594/|r|cff4de6c8%s|r |cfff2f6fc%s|r", cur, req, label)
        else
            return string.format("|cffffffff%s|r|cff7c8594/|r|cffffd240%s|r |cffdce3ee%s|r", cur, req, label)
        end
    end
    if o.finished then
        return "|cff33f29e+ " .. txt .. "|r"
    end
    return "|cffdce3ee" .. txt .. "|r"
end

-- Apply a shared HUD visual preset ("glass" | "minimal" | "solid") to any frame created with T.Backdrop.
function T.ApplyHUDStyle(frame, style)
    if not frame then return end
    style = style or (FP.db and FP.db.hudStyle) or "glass"
    local isWow = (T.WindowSkin() == "warcraft")
    if style == "minimal" then
        if frame._fpBg then frame._fpBg:SetColorTexture(0, 0, 0, 0) end
        if frame._fpBorder then
            for _, edge in ipairs(frame._fpBorder) do edge:Hide() end
        end
        if frame._fpAccent then frame._fpAccent:Hide() end
        if frame._fpSheen then frame._fpSheen:Hide() end
        if frame._fpShadow then
            for _, sh in ipairs(frame._fpShadow) do sh:Hide() end
        end
    elseif style == "solid" then
        if frame._fpBg then setColor(frame._fpBg, isWow and T.C.WOW_BG or T.C.BG) end
        if frame._fpBorder then
            for _, edge in ipairs(frame._fpBorder) do
                edge:Show()
                setColor(edge, isWow and T.C.WOW_BORDER or T.C.BORDER_MED)
            end
        end
        if frame._fpAccent then
            frame._fpAccent:Show()
            setColor(frame._fpAccent, isWow and T.C.WOW_ACCENT or T.C.ACCENT)
        end
        if frame._fpSheen then frame._fpSheen:Show() end
        if frame._fpShadow then
            for _, sh in ipairs(frame._fpShadow) do sh:Show() end
        end
    else
        if frame._fpBg then setColor(frame._fpBg, isWow and T.C.WOW_HUD_BG or T.C.HUD_BG) end
        if frame._fpBorder then
            for _, edge in ipairs(frame._fpBorder) do
                edge:Show()
                setColor(edge, isWow and T.C.WOW_BORDER or T.C.BORDER_MED)
            end
        end
        if frame._fpAccent then
            frame._fpAccent:Show()
            setColor(frame._fpAccent, isWow and T.C.WOW_ACCENT or T.C.ACCENT)
        end
        if frame._fpSheen then frame._fpSheen:Show() end
        if frame._fpShadow then
            for _, sh in ipairs(frame._fpShadow) do sh:Show() end
        end
    end
end

function T.Divider(parent, width)
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    if width then line:SetWidth(width) end
    line:SetColorTexture(1, 1, 1, 0.08)
    return line
end

function T.CloseButton(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(24, 24)
    b:SetPoint("TOPRIGHT", -6, -6)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    setColor(hl, T.C.CLOSE_HOVER)
    local label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("CENTER", 0, 1)
    label:SetText("|cffb0b6c4x|r")
    b:SetScript("OnEnter", function() label:SetText("|cffffffffx|r") end)
    b:SetScript("OnLeave", function() label:SetText("|cffb0b6c4x|r") end)
    b:SetScript("OnClick", function() parent:Hide() end)
    return b
end

-- Unified movable, ESC-closable dark-slate window with header bar, close button,
-- saved position/scale, and Ctrl+wheel header scaling.
local function layoutDB()
    FP.db = FP.db or {}
    FP.db.layout = FP.db.layout or {}
    FP.db.layout.windows = FP.db.layout.windows or {}
    FP.db.layout.hud = FP.db.layout.hud or {}
    return FP.db.layout
end

T.HUB_SCALES = {
    { key = 0.95, label = "Compact (95%)" },
    { key = 1.00, label = "Standard (100%)" },
    { key = 1.08, label = "Comfortable (108%)" },
    { key = 1.15, label = "Large (115%)" },
    { key = 1.25, label = "XL (125%)" },
}

function T.HubScale()
    local s = FP.db and FP.db.hubScale
    if type(s) == "number" and s >= 0.70 and s <= 1.40 then return s end
    return 1.08
end

function T.HubScaleLabel(val)
    val = val or T.HubScale()
    for _, o in ipairs(T.HUB_SCALES) do
        if math.abs(o.key - val) < 0.01 then return o.label end
    end
    return string.format("%d%%", math.floor(val * 100 + 0.5))
end

local L = { huds = {}, order = {}, movers = {}, windows = {}, active = false }
FP.Layout = L

function T.ApplyHubScale(val)
    val = math.max(0.70, math.min(1.40, tonumber(val) or 1.08))
    if FP.db then FP.db.hubScale = val end
    if FP.db and FP.db.layout and FP.db.layout.windows then
        for _, wdb in pairs(FP.db.layout.windows) do
            if type(wdb) == "table" then wdb.scale = nil end
        end
    end
    for _, w in pairs(L.windows) do
        if w and w.SetScale then w:SetScale(val) end
    end
end

local function applyWinLayout(f, name)
    local baseScale = T.HubScale()
    local saved = (name and FP.db and FP.db.layout and FP.db.layout.windows)
        and FP.db.layout.windows[name] or nil
    if f.SetScale then f:SetScale((saved and saved.scale) or baseScale) end
    if saved and saved.point then
        f:ClearAllPoints()
        f:SetPoint(saved.point[1], UIParent, saved.point[2], saved.point[3], saved.point[4])
    end
end

function T.Window(name, w, h, titleText, opts)
    opts = opts or {}
    local f = CreateFrame("Frame", name, UIParent)
    f:SetSize(w, h)
    f:SetPoint("CENTER")
    f:SetFrameStrata(opts.strata or "HIGH")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if name then
            local p, _, rp, x, y = self:GetPoint()
            if p then
                local wdb = layoutDB().windows
                wdb[name] = wdb[name] or {}
                wdb[name].point = { p, rp, math.floor(x + 0.5), math.floor(y + 0.5) }
            end
        end
    end)
    f:SetClampedToScreen(true)
    if name then
        tinsert(UISpecialFrames, name)
        L.windows[name] = f
    end

    T.Backdrop(f, T.C.BG, T.C.BORDER_MED, T.C.ACCENT)

    -- Atmospheric painted backdrop artwork (sits directly above base BG, behind all child widgets)
    local artBg = f:CreateTexture(nil, "BACKGROUND", nil, 2)
    artBg:SetPoint("TOPLEFT", 2, -37)
    artBg:SetPoint("TOPRIGHT", -2, -37)
    artBg:SetHeight(math.min(math.max(h - 42, 160), 340))
    artBg:SetTexture(T.MEDIA.BG_AZEROTH)
    artBg:SetTexCoord(0, 1, 0, 1)
    f._fpArtBg = artBg

    local hdr = CreateFrame("Frame", nil, f)
    hdr:SetPoint("TOPLEFT", 1, -3)
    hdr:SetPoint("TOPRIGHT", -1, -3)
    hdr:SetHeight(34)
    hdr:EnableMouseWheel(true)
    hdr:SetScript("OnMouseWheel", function(_, delta)
        if not (IsControlKeyDown and IsControlKeyDown()) then return end
        local cur = f:GetScale() or 1
        local nxt = math.floor((cur + delta * 0.05) * 100 + 0.5) / 100
        nxt = math.max(0.70, math.min(1.40, nxt))
        if f._fpHubKey then
            if FP.db then FP.db.hubScale = nxt end
            for _,panel in pairs(T._hubWindows) do panel:SetScale(nxt) end
            return
        end
        f:SetScale(nxt)
        if name then
            local wdb = layoutDB().windows
            wdb[name] = wdb[name] or {}
            wdb[name].scale = nxt
        end
    end)
    local hbg = hdr:CreateTexture(nil, "BACKGROUND")
    hbg:SetAllPoints()
    setColor(hbg, T.C.HEADER_BG)
    f._fpHdrBg = hbg
    local hsheen = hdr:CreateTexture(nil, "BACKGROUND", nil, 2)
    hsheen:SetAllPoints()
    hsheen:SetTexture(T.MEDIA.HEADER_SHEEN)
    f._fpHdrSheen = hsheen
    local hdiv = T.Divider(hdr)
    hdiv:SetPoint("BOTTOMLEFT"); hdiv:SetPoint("BOTTOMRIGHT")
    f.header = hdr

    local title = hdr:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("LEFT", 14, 0)
    if title.SetFont then
        pcall(title.SetFont, title, "Fonts\\FRIZQT__.TTF", 16, "OUTLINE")
    end
    if title.SetShadowOffset and title.SetShadowColor then
        title:SetShadowOffset(1, -2)
        title:SetShadowColor(0, 0, 0, 0.92)
    end
    title:SetText(titleText or "")
    title:SetTextColor(0.98, 0.96, 0.90)
    f.title = title

    f.close = T.CloseButton(f)

    -- Forged metallic frame overlay: chunky 10px 3D-beveled forged iron strips + 74x74 emerald corner ornaments
    local fg = CreateFrame("Frame", nil, f)
    fg:SetAllPoints(f)
    fg:SetFrameLevel((f:GetFrameLevel() or 1) + 12)
    fg:EnableMouse(false)

    -- 10px beveled forged iron border strips overhanging 4px outside the frame so inner content stays spacious
    local eTop = fg:CreateTexture(nil, "BORDER")
    eTop:SetPoint("TOPLEFT",  fg, "TOPLEFT",  -4, 5)
    eTop:SetPoint("TOPRIGHT", fg, "TOPRIGHT",  4, 5)
    eTop:SetHeight(14)
    eTop:SetTexture(T.MEDIA.BORDER_H)
    eTop:SetTexCoord(0, 1, 0, 1)

    local eBot = fg:CreateTexture(nil, "BORDER")
    eBot:SetPoint("BOTTOMLEFT",  fg, "BOTTOMLEFT",  -4, -5)
    eBot:SetPoint("BOTTOMRIGHT", fg, "BOTTOMRIGHT",  4, -5)
    eBot:SetHeight(14)
    eBot:SetTexture(T.MEDIA.BORDER_H)
    eBot:SetTexCoord(0, 1, 1, 0)

    local eLeft = fg:CreateTexture(nil, "BORDER")
    eLeft:SetPoint("TOPLEFT",    fg, "TOPLEFT",    -5,  4)
    eLeft:SetPoint("BOTTOMLEFT", fg, "BOTTOMLEFT", -5, -4)
    eLeft:SetWidth(14)
    eLeft:SetTexture(T.MEDIA.BORDER_V)
    eLeft:SetTexCoord(0, 1, 0, 1)

    local eRight = fg:CreateTexture(nil, "BORDER")
    eRight:SetPoint("TOPRIGHT",    fg, "TOPRIGHT",    5,  4)
    eRight:SetPoint("BOTTOMRIGHT", fg, "BOTTOMRIGHT", 5, -4)
    eRight:SetWidth(14)
    eRight:SetTexture(T.MEDIA.BORDER_V)
    eRight:SetTexCoord(1, 0, 0, 1)

    fg._edges = { eTop, eBot, eLeft, eRight }
    fg._innerEdges = {}

    local function makeCorner(pt, ox, oy, x1, x2, y1, y2)
        local c = fg:CreateTexture(nil, "OVERLAY")
        c:SetSize(68, 68)
        c:SetPoint(pt, fg, pt, ox, oy)
        c:SetTexture(T.MEDIA.CORNER)
        c:SetTexCoord(x1, x2, y1, y2)
        return c
    end
    fg._cTL = makeCorner("TOPLEFT",     -5,  5, 0, 1, 0, 1)
    fg._cTR = makeCorner("TOPRIGHT",     5,  5, 1, 0, 0, 1)
    fg._cBL = makeCorner("BOTTOMLEFT",  -5, -5, 0, 1, 1, 0)
    fg._cBR = makeCorner("BOTTOMRIGHT",  5, -5, 1, 0, 1, 0)

    local glowTop = fg:CreateTexture(nil, "ARTWORK")
    glowTop:SetSize(math.min(math.floor(w * 0.68), 520), 24)
    glowTop:SetPoint("TOP", fg, "TOP", 0, -2)
    glowTop:SetTexture(T.MEDIA.GLOW_TOP)
    fg._glowTop = glowTop

    f._fpForged = fg
    if T.ApplyWindowSkin then T.ApplyWindowSkin(f) end
    applyWinLayout(f, name)
    f:Hide()
    return f
end

-- Flat dark-slate button (replaces Blizzard red UIPanelButtonTemplate).
-- Uses HIGHLIGHT texture for hover so custom OnEnter/OnLeave tooltips never break styling.
function T.Button(parent, w, h, text, opts)
    opts = opts or {}
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w or 80, h or 22)

    local baseBg = opts.primary and T.C.BTN_PRIMARY or T.C.BTN_BG
    local baseBorder = opts.primary and T.C.ACCENT_BORDER or T.C.BORDER_MED
    T.Backdrop(b, baseBg, baseBorder)

    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 1, -1)
    hl:SetPoint("BOTTOMRIGHT", -1, 1)
    setColor(hl, opts.primary and { 0.25, 1, 0.68, 0.22 } or T.C.ACCENT_SOFT)
    b._fpHl = hl

    local fontObj = opts.small and "GameFontHighlightSmall" or "GameFontHighlight"
    local fs = b:CreateFontString(nil, "OVERLAY", fontObj)
    fs:SetPoint("LEFT", 5, 0)
    fs:SetPoint("RIGHT", -5, 0)
    fs:SetJustifyH(opts.align or "CENTER")
    fs:SetWordWrap(false)
    if fs.SetShadowOffset and fs.SetShadowColor then
        fs:SetShadowOffset(1, -1)
        fs:SetShadowColor(0, 0, 0, 0.90)
    end
    b:SetFontString(fs)
    if text then fs:SetText(text) end

    b._baseBg = baseBg
    b._baseBorder = baseBorder
    b._primary = opts.primary and true or false
    b._active = false
    b._warning = false
    b._disabled = false

    -- 3D-beveled forged metallic overlay texture (active in Emerald Forged skin)
    local fTex = b:CreateTexture(nil, "BACKGROUND", nil, 2)
    fTex:SetAllPoints()
    b._fpForgedTex = fTex

    local function syncVisual()
        local skin = T.WindowSkin()
        local isForged = (skin == "forged")
        local isWow    = (skin == "warcraft")
        if b._fpHl then
            setColor(b._fpHl, isWow and T.C.WOW_BTN_HOVER or (b._primary and { 0.25, 1, 0.68, 0.22 } or T.C.ACCENT_SOFT))
        end
        if b._disabled then
            fTex:Hide()
            setColor(b._fpBg, isWow and { 0.16, 0.11, 0.08, 0.78 } or T.C.BTN_DISABLED)
            T.SetBorderColor(b, isWow and { 0.42, 0.34, 0.18, 0.55 } or T.C.BORDER)
            fs:SetTextColor(0.48, 0.50, 0.56)
        elseif b._warning then
            if isForged then
                fTex:SetTexture(T.MEDIA.BTN_WARN)
                fTex:SetTexCoord(0, 1, 0, 1)
                fTex:Show()
            else
                fTex:Hide()
                setColor(b._fpBg, T.C.BTN_WARN)
            end
            T.SetBorderColor(b, T.C.WARN_BORDER)
            fs:SetTextColor(1.00, 0.84, 0.48)
        elseif b._active or b._primary then
            if isForged then
                fTex:SetTexture(T.MEDIA.BTN_PRIMARY)
                fTex:SetTexCoord(0, 1, 0, 1)
                fTex:Show()
            elseif isWow then
                fTex:Hide()
                setColor(b._fpBg, T.C.WOW_BTN_PRI)
            else
                fTex:Hide()
                setColor(b._fpBg, b._active and T.C.BTN_ACTIVE or b._baseBg)
            end
            T.SetBorderColor(b, isWow and T.C.WOW_ACCENT or T.C.ACCENT_BORDER)
            if isWow then
                fs:SetTextColor(1.00, 0.94, 0.68)
            else
                fs:SetTextColor(b._active and 0.30 or 0.90, 1.0, b._active and 0.72 or 0.95)
            end
        else
            if isForged then
                fTex:SetTexture(T.MEDIA.BTN_NORMAL)
                fTex:SetTexCoord(0, 1, 0, 1)
                fTex:Show()
            elseif isWow then
                fTex:Hide()
                setColor(b._fpBg, T.C.WOW_BTN_BG)
            else
                fTex:Hide()
                setColor(b._fpBg, b._baseBg)
            end
            T.SetBorderColor(b, isWow and T.C.WOW_BTN_BORDER or b._baseBorder)
            if isWow then
                fs:SetTextColor(1.00, 0.84, 0.16)
            else
                fs:SetTextColor(0.92, 0.94, 0.97)
            end
        end
    end
    b._fpSyncVisual = syncVisual
    forgedButtons[#forgedButtons + 1] = b

    function b:SetActive(v)
        self._active = v and true or false
        syncVisual()
    end

    function b:SetWarning(v)
        self._warning = v and true or false
        syncVisual()
    end

    local origEnable, origDisable, origSetEnabled = b.Enable, b.Disable, b.SetEnabled
    function b:Enable()
        self._disabled = false
        if origEnable then origEnable(self) end
        syncVisual()
    end
    function b:Disable()
        self._disabled = true
        if origDisable then origDisable(self) end
        syncVisual()
    end
    function b:SetEnabled(v)
        self._disabled = not v
        if origSetEnabled then origSetEnabled(self, v) end
        syncVisual()
    end

    syncVisual()
    return b
end

-- Flat tab with crisp 2px emerald bottom underline when active.
function T.Tab(parent, w, h, text)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w or 90, h or 24)
    T.Backdrop(b, T.C.TAB_BG, T.C.BORDER)

    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 1, -1)
    hl:SetPoint("BOTTOMRIGHT", -1, 1)
    setColor(hl, { 1, 1, 1, 0.06 })

    local bar = b:CreateTexture(nil, "OVERLAY")
    bar:SetPoint("BOTTOMLEFT", 1, 1)
    bar:SetPoint("BOTTOMRIGHT", -1, 1)
    bar:SetHeight(2)
    setColor(bar, T.C.ACCENT)
    bar:Hide()
    b._bar = bar

    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("LEFT", 6, 0)
    fs:SetPoint("RIGHT", -6, 0)
    fs:SetJustifyH("CENTER")
    fs:SetWordWrap(false)
    b:SetFontString(fs)
    if text then fs:SetText(text) end

    function b:SetActive(active)
        if active then
            setColor(self._fpBg, T.C.TAB_ACTIVE)
            T.SetBorderColor(self, T.C.BORDER_MED)
            self._bar:Show()
            fs:SetTextColor(1, 1, 1)
        else
            setColor(self._fpBg, T.C.TAB_BG)
            T.SetBorderColor(self, T.C.BORDER)
            self._bar:Hide()
            fs:SetTextColor(0.68, 0.72, 0.78)
        end
    end
    b:SetActive(false)
    return b
end

-- Crisp 16x16 custom dark checkbox with emerald check fill.
local themedCheckboxes = {}

function T.Checkbox(parent, label, get, set, opts)
    opts = opts or {}
    local cb = CreateFrame("CheckButton", nil, parent)
    cb:SetSize(16, 16)
    T.Backdrop(cb, T.C.INPUT_BG, T.C.BORDER_MED)

    local hl = cb:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 1, -1)
    hl:SetPoint("BOTTOMRIGHT", -1, 1)
    setColor(hl, T.C.ACCENT_SOFT)

    local fill = cb:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", 3, -3)
    fill:SetPoint("BOTTOMRIGHT", -3, 3)
    setColor(fill, T.AccentRGB())
    fill:Hide()
    cb._fill = fill
    themedCheckboxes[#themedCheckboxes + 1] = cb

    local fontObj = opts.small and "GameFontHighlightSmall" or "GameFontHighlight"
    cb.label = cb:CreateFontString(nil, "OVERLAY", fontObj)
    cb.label:SetPoint("LEFT", cb, "RIGHT", 7, 0)
    cb.label:SetText(label or "")
    cb.label:SetTextColor(0.88, 0.90, 0.94)

    -- Make the label text clickable too!
    local textW = cb.label.GetStringWidth and cb.label:GetStringWidth() or 140
    if cb.SetHitRectInsets then cb:SetHitRectInsets(0, -math.max(textW + 10, 40), -3, -3) end

    local origSetChecked = cb.SetChecked
    local function syncCheck(checked)
        cb._checked = checked and true or false
        fill:SetShown(cb._checked)
        T.SetBorderColor(cb, cb._checked and T.C.ACCENT_BORDER or T.C.BORDER_MED)
    end
    function cb:SetChecked(v)
        if origSetChecked then origSetChecked(self, v) end
        syncCheck(v)
    end

    if get or set then
        cb:SetScript("OnClick", function(self)
            local v = self:GetChecked() and true or false
            syncCheck(v)
            if set then set(v) end
            if not opts.noRefresh and FP.Refresh then FP:Refresh() end
        end)
        cb.refresh = function() cb:SetChecked(get and get() or false) end
    else
        cb:HookScript("OnClick", function(self) syncCheck(self:GetChecked()) end)
    end
    return cb
end

-- Flat dark text/number EditBox with emerald focus highlight and optional placeholder.
function T.Input(parent, w, h, opts)
    opts = opts or {}
    local box = CreateFrame("EditBox", nil, parent)
    box:SetSize(w or 120, h or 22)
    box:SetAutoFocus(false)
    box:SetFontObject(opts.small and "GameFontHighlightSmall" or "GameFontHighlight")
    box:SetTextInsets(6, 6, 0, 0)
    if opts.numeric then box:SetNumeric(true) end
    if opts.maxLetters then box:SetMaxLetters(opts.maxLetters) end
    if opts.align then box:SetJustifyH(opts.align) end
    T.Backdrop(box, T.C.INPUT_BG, T.C.BORDER_MED)

    if opts.placeholder then
        local ph = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        ph:SetPoint("LEFT", 7, 0)
        ph:SetText(opts.placeholder)
        box._ph = ph
        box:HookScript("OnTextChanged", function(self)
            ph:SetShown((self:GetText() or "") == "")
        end)
    end

    box:HookScript("OnEditFocusGained", function(self) T.SetBorderColor(self, T.C.ACCENT_BORDER) end)
    box:HookScript("OnEditFocusLost", function(self) T.SetBorderColor(self, T.C.BORDER_MED) end)
    return box
end

-- Chunky emerald-forged progress bar with subtle metallic rim & segment ticks.
function T.ProgressBar(parent, w, h)
    local bar = CreateFrame("Frame", nil, parent)
    local barH = (T.WindowSkin() == "forged") and math.max(h or 9, 10) or (h or 7)
    bar:SetSize(w or 200, barH)
    T.Backdrop(bar, { 0.04, 0.05, 0.08, 0.96 }, { 0.34, 0.42, 0.48, 0.75 })
    local fill = bar:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMLEFT", 1, 1)
    fill:SetWidth(1)
    if T.WindowSkin() == "slate" then
        setColor(fill, T.C.ACCENT)
    else
        fill:SetTexture(T.MEDIA.BAR_FILL)
        fill:SetTexCoord(0, 1, 0, 1)
    end
    bar._fill = fill

    -- Crisp forged metallic segment ticks at 25%, 50%, 75%
    local bw = w or 200
    if bw >= 120 and T.WindowSkin() ~= "slate" then
        for _, frac in ipairs({ 0.25, 0.50, 0.75 }) do
            local tk = bar:CreateTexture(nil, "OVERLAY")
            tk:SetWidth(2)
            tk:SetPoint("TOPLEFT", math.floor(bw * frac), -1)
            tk:SetPoint("BOTTOMLEFT", math.floor(bw * frac), 1)
            tk:SetColorTexture(0.32, 0.40, 0.46, 0.85)
        end
    end

    function bar:SetProgress(cur, maxVal)
        maxVal = math.max(maxVal or 1, 1)
        local frac = math.max(0, math.min(1, (cur or 0) / maxVal))
        local inner = math.max(1, (self:GetWidth() or w or 200) - 2)
        if frac <= 0 then
            fill:Hide()
        else
            fill:SetWidth(math.max(2, inner * frac))
            fill:Show()
        end
    end
    return bar
end

-- Subtle alternating row strip + hover highlight helper.
function T.RowHighlight(row, index)
    if index and index % 2 == 0 then
        local bg = row:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        setColor(bg, T.C.ROW_EVEN)
        row._fpRowBg = bg
    end
    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    setColor(hl, T.C.ROW_HOVER)
    row._fpRowHl = hl
end

-- Clean dark forged scrollbar styling (hides dated tan Blizzard arrow buttons & bright knobs).
function T.StyleScrollBar(scroll)
    if not scroll then return end
    local name = scroll.GetName and scroll:GetName()
    local sb = scroll.ScrollBar or (name and _G[name .. "ScrollBar"])
    if not sb then return end
    if sb.SetAlpha then sb:SetAlpha(0.70) end
    local up = sb.ScrollUpButton or (name and _G[name .. "ScrollBarScrollUpButton"])
    local dn = sb.ScrollDownButton or (name and _G[name .. "ScrollBarScrollDownButton"])
    if up and up.SetAlpha then up:SetAlpha(0.30) end
    if dn and dn.SetAlpha then dn:SetAlpha(0.30) end
    local thumb = sb.ThumbTexture or (sb.GetThumbTexture and sb:GetThumbTexture())
    if thumb and thumb.SetVertexColor then
        pcall(thumb.SetVertexColor, thumb, 0.45, 0.65, 0.60, 0.90)
    end
end

---------------------------------------------------------------------------
-- Layout & WoW Edit Mode Integration (FP.Layout)
-- Registers HUD elements so players can drag, scale (mouse wheel), and reset
-- every EZGG HUD frame inside WoW's Edit Mode or via /ezgg move.
---------------------------------------------------------------------------
function L.RegisterHUD(spec)
    if not (spec and spec.key) then return end
    if not L.huds[spec.key] then L.order[#L.order + 1] = spec.key end
    L.huds[spec.key] = spec
end

function L.GetHUD(key)
    local db = FP.db and FP.db.layout and FP.db.layout.hud
    return db and db[key] or nil
end

local pendingHUDApply = {}
local function isCombatBlocked(frame)
    if not (InCombatLockdown and InCombatLockdown()) then return false end
    return frame and frame.IsProtected and frame:IsProtected() and true or false
end

-- Pop-ups that share the top-center column (the quest alert banner) sit under whatever is
-- already showing there (the Waypoint Arrow) instead of drawing over it. A spec lists the
-- HUDs it stacks under, nearest first, in stackBelow and names its frame in frameName. Only HUDs still at their default spot take part: once the
-- player drags one somewhere, it stays exactly where they put it.
local STACK_GAP = 4

local function peekHUDFrame(key)
    local spec = L.huds[key]
    return spec and spec.frameName and _G[spec.frameName] or nil
end

local function isDefaultPlaced(key)
    local saved = L.GetHUD(key)
    if saved and saved.point then return false end
    local spec = L.huds[key]
    return not (spec and spec.legacyPoint and spec.legacyPoint())
end

local function stackAnchor(key)
    local spec = L.huds[key]
    if not (spec and spec.stackBelow) then return nil end
    for _, above in ipairs(spec.stackBelow) do
        local af = peekHUDFrame(above)
        if af and af.IsShown and af:IsShown() and isDefaultPlaced(above) then return af end
    end
    return nil
end

function L.ApplyHUD(key, frame)
    if not frame then return end
    if isCombatBlocked(frame) then
        pendingHUDApply[key] = frame
        return
    end
    pendingHUDApply[key] = nil
    if frame._dockX then frame._dockX = nil end
    local spec = L.huds[key]
    local saved = L.GetHUD(key)
    local scale = (saved and saved.scale) or 1
    if frame.SetScale then
        local cur = (frame.GetScale and frame:GetScale()) or 1
        if math.abs(cur - scale) > 0.001 then
            frame:SetScale(scale)
        end
    end
    local p = (saved and saved.point) or (spec and spec.legacyPoint and spec.legacyPoint())
    local above = not p and stackAnchor(key)
    if above then
        frame:ClearAllPoints()
        frame:SetPoint("TOP", above, "BOTTOM", 0, -STACK_GAP)
        return
    end
    p = p or (spec and spec.defaultPoint)
    if p then
        frame:ClearAllPoints()
        frame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    end
end

-- The bar owns the dock position. The action buttons stay parented to
-- UIParent, retaining their own scale, visibility and saved free positions.
local utilityKeys = { "dawnBtn", "mountBtn", "fishBtn" }
local isUtility = { dawnBtn = true, mountBtn = true, fishBtn = true }
local function utilityDB()
    local db = layoutDB()
    db.utility = db.utility or {}
    return db.utility
end

function L.DockEnabled()
    return utilityDB().enabled ~= false
end

local function dockWidth(key)
    local f = peekHUDFrame(key)
    if not f or not f:IsShown() then return 0 end
    return f:GetWidth() * f:GetScale() + 4
end

local function dockSide(bar)
    local db = utilityDB()
    local needed = 0
    for _, key in ipairs(utilityKeys) do
        if not db[key] then needed = needed + dockWidth(key) end
    end
    local left = bar.GetLeft and bar:GetLeft()
    return left and left * bar:GetScale() < needed and 1 or -1
end

-- Manual links are separate from the automatic Mount/Dawn row. Coordinates
-- are compared in UIParent units, even when two buttons use different scales.
local function floating(key)
    return isUtility[key] or (L.huds[key] and L.huds[key].floating)
end

local SNAP_GAP = 4
local SNAP_RADIUS = 24       -- magnetic pull distance in UIParent pixels
local ALIGN_SNAP = 14        -- pull to flush-left / center / flush-right along a wide/tall bar

local edges = {
    {"LEFT","RIGHT",1,0}, {"RIGHT","LEFT",-1,0},
    {"BOTTOM","TOP",0,1}, {"TOP","BOTTOM",0,-1},
}
local function bounds(f)
    local x,y=f:GetLeft(),f:GetBottom()
    if not x or not y then return end
    local s=f:GetScale()
    local w,h=f:GetWidth()*s,f:GetHeight()*s
    return x*s+w/2,y*s+h/2,w,h
end

local function clampSlide(offset, targetSpan, btnSpan)
    local halfSpan = math.max(0, (targetSpan - btnSpan) / 2)
    return math.max(-halfSpan, math.min(halfSpan, offset or 0))
end

local function snapGeometry(edgeIdx, align, offset, scale)
    local e = edges[edgeIdx]
    if not e then return nil end
    local p, rp, gx, gy = e[1], e[2], e[3], e[4]
    local horizontal = (gy ~= 0)
    if horizontal and (align == "LEFT" or align == "RIGHT") then
        p, rp = p .. align, rp .. align
    elseif not horizontal and (align == "TOP" or align == "BOTTOM") then
        p, rp = align .. p, align .. rp
    end
    local s = (scale and scale > 0) and scale or 1
    local gap = SNAP_GAP / s
    local slide = (offset or 0) / s
    local ox = horizontal and slide or (gx * gap)
    local oy = horizontal and (gy * gap) or slide
    return p, rp, ox, oy
end

local function snapCenter(tx, ty, tw, th, w, h, edgeIdx, align, offset)
    local e = edges[edgeIdx]
    if not e then return nil end
    local gx, gy = e[3], e[4]
    if gy ~= 0 then
        local cy = ty + gy * ((h + th) / 2 + SNAP_GAP)
        local cx = tx + (offset or 0)
        if align == "LEFT" then cx = tx - (tw - w) / 2
        elseif align == "RIGHT" then cx = tx + (tw - w) / 2 end
        return cx, cy
    else
        local cx = tx + gx * ((w + tw) / 2 + SNAP_GAP)
        local cy = ty + (offset or 0)
        if align == "TOP" then cy = ty + (th - h) / 2
        elseif align == "BOTTOM" then cy = ty - (th - h) / 2 end
        return cx, cy
    end
end

local function link(key)
    local saved=L.GetHUD(key)
    return saved and saved.snap
end

local function dependsOn(key,ancestor)
    local seen={}
    while key do
        if key==ancestor or seen[key] then return true end
        seen[key]=true
        local snap=link(key)
        key=snap and snap.to
    end
    return false
end

local function overlapsButton(key, cx, cy, w, h)
    for _, other in ipairs(L.order) do
        if other ~= key and floating(other) and not dependsOn(other, key) then
            local f = peekHUDFrame(other)
            if f and f:IsShown() then
                local ox, oy, ow, oh = bounds(f)
                if ox and math.abs(cx - ox) < (w + ow) / 2 - 2 and math.abs(cy - oy) < (h + oh) / 2 - 2 then
                    return true
                end
            end
        end
    end
    return false
end

-- If a socket already has a follower, extend that row or column instead
-- of anchoring a second button on top of the first one.
local function openEdge(key,other,edge)
    local seen={}
    while other and not seen[other] do
        if dependsOn(other,key) then return end
        seen[other]=true
        local nextKey
        for _,candidate in ipairs(L.order) do
            local snap=link(candidate)
            if snap and snap.to==other and snap.edge==edge then
                nextKey=candidate
                break
            end
        end
        if not nextKey then return other end
        other=nextKey
    end
end

local function nearest(key,f)
    if IsAltKeyDown and IsAltKeyDown() then return end
    local x,y,w,h=bounds(f)
    if not x then return end
    local best,dist=nil,SNAP_RADIUS*SNAP_RADIUS+1
    for _,other in ipairs(L.order) do
        if (floating(other) or other=="potionBar") and not dependsOn(other,key) then
            local target=peekHUDFrame(other)
            if target and target:IsShown() then
                local tx,ty,tw,th=bounds(target)
                if tx then
                    if other == "potionBar" then
                        -- Magnetic full-edge attach along any side of the potion bar
                        -- (top/bottom across its full width, left/right across its full height),
                        -- with flush-corner & center magnets.
                        for i,e in ipairs(edges) do
                            local horizontal = (e[4] ~= 0)
                            local perp = horizontal
                                and (y - (ty + e[4] * ((h + th) / 2 + SNAP_GAP)))
                                or  (x - (tx + e[3] * ((w + tw) / 2 + SNAP_GAP)))
                            if math.abs(perp) <= SNAP_RADIUS then
                                local span = horizontal and tw or th
                                local bspan = horizontal and w or h
                                local halfSpan = math.max(0, (span - bspan) / 2)
                                local delta = horizontal and (x - tx) or (y - ty)
                                if math.abs(delta) <= halfSpan + SNAP_RADIUS then
                                    local clamped = math.max(-halfSpan, math.min(halfSpan, delta))
                                    local align, off, penalty = nil, nil, 0
                                    if halfSpan > 4 then
                                        if math.abs(clamped) <= ALIGN_SNAP then
                                            align, off = nil, nil
                                        elseif math.abs(clamped + halfSpan) <= ALIGN_SNAP then
                                            align = horizontal and "LEFT" or "BOTTOM"
                                        elseif math.abs(clamped - halfSpan) <= ALIGN_SNAP then
                                            align = horizontal and "RIGHT" or "TOP"
                                        else
                                            off = math.floor(clamped + 0.5)
                                            -- Slight preference for snapping cleanly beside an existing button
                                            -- or to a flush corner/center magnet when both are within reach.
                                            penalty = 36
                                        end
                                    end
                                    local cx, cy = snapCenter(tx, ty, tw, th, w, h, i, align, off)
                                    if cx and not overlapsButton(key, cx, cy, w, h) then
                                        local along = delta - clamped
                                        local d = perp * perp + along * along + penalty
                                        if d < dist then
                                            best, dist = { to = other, edge = i, align = align, offset = off }, d
                                        end
                                    end
                                end
                            end
                        end
                    else
                        for i,e in ipairs(edges) do
                            local dx=x-tx-e[3]*((w+tw)/2+SNAP_GAP)
                            local dy=y-ty-e[4]*((h+th)/2+SNAP_GAP)
                            local d=dx*dx+dy*dy
                            if d<dist then
                                local anchor=openEdge(key,other,i)
                                if anchor then best,dist={to=anchor,edge=i},d end
                            end
                        end
                    end
                end
            end
        end
    end
    return best
end

local function refreshLinks()
    local visited
    local function place(key)
        visited=visited or {}
        if visited[key] then return end
        visited[key]=true
        local snap=link(key)
        if not snap then return end
        local f,target=peekHUDFrame(key),peekHUDFrame(snap.to)
        local mv=L.movers[key]
        if not f or not target or f._dragging or (mv and mv._dragging) then return end
        local edge=edges[snap.edge]
        if not edge or dependsOn(snap.to,key) then return end
        place(snap.to)
        local effOff = snap.offset
        if effOff and effOff ~= 0 then
            local _, _, tw, th = bounds(target)
            local _, _, fw, fh = bounds(f)
            if tw and fw then
                local horizontal = (edge[4] ~= 0)
                effOff = clampSlide(effOff, horizontal and tw or th, horizontal and fw or fh)
            end
        end
        local p, rp, ox, oy = snapGeometry(snap.edge, snap.align, effOff, f:GetScale())
        local cp, rel, crp, cx, cy = f:GetPoint()
        if cp~=p or rel~=target or crp~=rp or not cx or math.abs(cx-ox)>0.01 or not cy or math.abs(cy-oy)>0.01 then
            f:ClearAllPoints()
            f:SetPoint(p, target, rp, ox, oy)
        end
    end
    for _,key in ipairs(L.order) do
        if floating(key) and link(key) then place(key) end
    end
end

-- Preserve the screen position of each branch when its parent is removed.
function L.RemoveFloating(key)
    local hud=layoutDB().hud
    for _,other in ipairs(L.order) do
        local snap=link(other)
        if snap and snap.to==key then
            local f=peekHUDFrame(other)
            hud[other].snap=nil
            if f then
                local x,y=f:GetLeft(),f:GetBottom()
                if x and y then hud[other].point={"BOTTOMLEFT","BOTTOMLEFT",x,y} end
                L.ApplyHUD(other,f)
            end
        end
    end
    hud[key]=nil
    L.RefreshUtilityDock()
end

function L.RefreshUtilityDock()
    if not FP.db or (InCombatLockdown and InCombatLockdown()) then return end
    local db, bar = utilityDB(), peekHUDFrame("potionBar")
    local enabled = db.enabled ~= false and bar and bar:IsShown()
    local side = enabled and dockSide(bar)
    local offset = 4
    for _, key in ipairs(utilityKeys) do
        local f = peekHUDFrame(key)
        local mover = L.movers[key]
        if f and not f._dragging and not (mover and mover._dragging) then
            if enabled and not db[key] and f:IsShown() then
                local x = side * offset / f:GetScale()
                if f._dockX ~= x then
                    f:ClearAllPoints()
                    if side < 0 then
                        f:SetPoint("BOTTOMRIGHT", bar, "BOTTOMLEFT", x, 0)
                    else
                        f:SetPoint("BOTTOMLEFT", bar, "BOTTOMRIGHT", x, 0)
                    end
                    f._dockX = x
                end
                offset = offset + dockWidth(key)
            elseif f._dockX then
                f._dockX = nil
                L.ApplyHUD(key, f)
            end
        end
    end
    refreshLinks()
end

function L.SetUtilityDock(on)
    local db = utilityDB()
    db.enabled = on
    if on then
        for _, key in ipairs(utilityKeys) do db[key] = nil end
        for _,key in ipairs(utilityKeys) do
            local saved=L.GetHUD(key)
            if saved and saved.snap then
                saved.snap=nil
                L.ApplyHUD(key,peekHUDFrame(key))
            end
        end
    end
    L.RefreshUtilityDock()
    if InCombatLockdown and InCombatLockdown() then
        FP:Print("Utility dock changes will apply after combat.")
    else
        FP:Print(on and "Utility dock enabled. Drag a button away to detach it." or "Utility buttons restored to their individual positions.")
    end
end

-- Read-only check: would dropping `frame` dock it into the automatic utility row?
-- Returns near, side, extraWidth (of earlier docked buttons) or false.
local function utilityDockHit(key, frame)
    if not isUtility[key] then return false end
    local db, bar = utilityDB(), peekHUDFrame("potionBar")
    if db.enabled == false or not bar or not bar:IsShown() or (IsAltKeyDown and IsAltKeyDown()) then
        return false
    end
    local left, bottom = frame:GetLeft(), frame:GetBottom()
    local bx, by = bar:GetLeft(), bar:GetBottom()
    if not (left and bottom and bx and by) then return false end
    local scale, bs = frame:GetScale(), bar:GetScale()
    local side = dockSide(bar)
    local edge = side < 0 and bx * bs or (bx + bar:GetWidth()) * bs
    local x = (left + (side < 0 and frame:GetWidth() or 0)) * scale
    local gap = (x - edge) * side
    -- Anywhere along the row: right at the bar, or after the other docked buttons.
    local extra, before = 0, 0
    local seenSelf = false
    for _, other in ipairs(utilityKeys) do
        if other == key then
            seenSelf = true
        elseif not db[other] then
            local dw = dockWidth(other)
            extra = extra + dw
            if not seenSelf then before = before + dw end
        end
    end
    local near = math.abs(bottom * scale - by * bs) <= 16 and gap >= -12 and gap <= extra + 20
    return near, side, before
end

-- Live magnetic snap preview ghost shown while Shift-dragging or Move Mode dragging.
local snapPreview, snapDriver, snapDragKey, snapDragFrame
local function ensureSnapPreview()
    if snapPreview then return snapPreview end
    if not (CreateFrame and UIParent) then return nil end
    local p = CreateFrame("Frame", "EZGGSnapPreview", UIParent)
    p:SetFrameStrata("TOOLTIP")
    p:EnableMouse(false)
    T.Backdrop(p, { 0.14, 0.88, 0.56, 0.20 }, { 0.20, 0.95, 0.62, 0.95 })
    p.label = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.label:SetPoint("CENTER")
    p.label:SetTextColor(0.20, 0.95, 0.62)
    p:Hide()
    snapPreview = p
    return p
end

local function hideSnapPreview()
    snapDragKey, snapDragFrame = nil, nil
    if snapDriver then
        snapDriver:SetScript("OnUpdate", nil)
        snapDriver:Hide()
    end
    if snapPreview then snapPreview:Hide() end
end

local function updateSnapPreview(key, frame)
    if not (key and frame and floating(key)) then
        if snapPreview then snapPreview:Hide() end
        return
    end
    local p = ensureSnapPreview()
    if not p then return end
    if IsAltKeyDown and IsAltKeyDown() then p:Hide(); return end
    local scale = (frame.GetScale and frame:GetScale()) or 1
    local w = (frame.GetWidth and frame:GetWidth() or 52) * scale
    local h = (frame.GetHeight and frame:GetHeight() or 52) * scale
    local near, side, before = utilityDockHit(key, frame)
    if near then
        local bar = peekHUDFrame("potionBar")
        local bx, by = bar and bar:GetLeft(), bar and bar:GetBottom()
        if bx and by then
            local bs = bar:GetScale()
            local bw = bar:GetWidth() * bs
            local cx = side < 0 and (bx * bs - (SNAP_GAP + before) - w / 2)
                or (bx * bs + bw + (SNAP_GAP + before) + w / 2)
            local cy = by * bs + h / 2
            p:SetSize(w, h)
            p:ClearAllPoints()
            p:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx, cy)
            p.label:SetText("DOCK")
            p:Show()
            return
        end
    end
    local cand = nearest(key, frame)
    if cand then
        local target = peekHUDFrame(cand.to)
        local tx, ty, tw, th
        if target then tx, ty, tw, th = bounds(target) end
        if tx then
            local cx, cy = snapCenter(tx, ty, tw, th, w, h, cand.edge, cand.align, cand.offset)
            if cx then
                p:SetSize(w, h)
                p:ClearAllPoints()
                p:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx, cy)
                p.label:SetText("SNAP")
                p:Show()
                return
            end
        end
    end
    p:Hide()
end

function L.BeginUtilityDrag(key, frame)
    if not (key and frame and floating(key)) then return end
    snapDragKey, snapDragFrame = key, frame
    if not ensureSnapPreview() then return end
    if not snapDriver then
        snapDriver = CreateFrame("Frame", nil, UIParent)
        snapDriver:SetSize(1, 1)
    end
    updateSnapPreview(key, frame)
    snapDriver:Show()
    snapDriver:SetScript("OnUpdate", function()
        if not snapDragFrame or not snapDragFrame._dragging then
            hideSnapPreview()
            return
        end
        updateSnapPreview(snapDragKey, snapDragFrame)
    end)
end

-- Shift-drag or Edit Mode: snap near the bar or the adjacent docked button.
-- A free drop is saved against UIParent in the usual way.
local function saveUtilityDrop(key, frame)
    if not isUtility[key] then return false end
    frame._dockX = nil
    local near = utilityDockHit(key, frame)
    utilityDB()[key] = not near -- true means this button was pulled out of the dock
    return near
end

function L.SaveHUD(key, frame)
    if not (key and frame) then return end
    hideSnapPreview()
    local saved=L.GetHUD(key)
    if saved then saved.snap=nil end
    if saveUtilityDrop(key, frame) then
        L.RefreshUtilityDock()
        return
    end
    local p, _, rp, x, y = frame:GetPoint()
    if not p then return end
    local pt = { p, rp, math.floor(x + 0.5), math.floor(y + 0.5) }
    local hdb = layoutDB().hud
    hdb[key] = hdb[key] or {}
    hdb[key].point = pt
    if floating(key) then hdb[key].snap=nearest(key,frame) end
    local spec = L.huds[key]
    if spec and spec.onSave then spec.onSave(pt, hdb[key].scale) end
    if floating(key) or key == "potionBar" then L.RefreshUtilityDock() end
end

-- Combat can start between mouse-down and mouse-up. Restore the last
-- legal anchor after combat instead of saving a moving cursor position.
local interruptedMoves = {}
function L.FinishUtilityDrag(key, frame)
    if not frame._dragging then return end
    frame._dragging = nil
    frame._dragAt = GetTime and GetTime() or 0
    hideSnapPreview()
    if InCombatLockdown and InCombatLockdown() then
        interruptedMoves[key] = frame
        return
    end
    frame:StopMovingOrSizing()
    L.SaveHUD(key, frame)
end

-- Click mode of the mount, fishing, Argent Dawn and floating buttons: "left" (Left-click
-- uses like an action bar, Right-click opens the menu; the default), "right", or "both"
-- (either click uses, Shift+Right-click opens the menu). The potion bar holds bag items,
-- so it has its own setting (potionBar.useClick) that defaults to right-click.
function L.ClickMode()
    local m = FP.db and FP.db.buttonClick
    if m == "right" or m == "both" then return m end
    return "left"
end

function L.IsUseClick(button)
    local m = L.ClickMode()
    if m == "both" then
        return not (button == "RightButton" and IsShiftKeyDown and IsShiftKeyDown())
    end
    return button == (m == "left" and "LeftButton" or "RightButton")
end

-- Secure attribute suffixes ("1" left, "2" right) that should use the button.
function L.UseSuffixes()
    local m = L.ClickMode()
    if m == "left" then return { "1" } end
    if m == "right" then return { "2" } end
    return { "1", "2" }
end

-- Tooltip wording: which click uses, which opens the menu.
function L.ClickWords()
    local m = L.ClickMode()
    if m == "left" then return "Left-click", "Right-click" end
    if m == "both" then return "Click", "Shift+Right-click" end
    return "Right-click", "Left-click"
end

local CLICK_LABEL = {
    left  = "Left-click uses (action bar style)",
    right = "Right-click uses (bag style)",
    both  = "Either click uses (Shift+Right edits)",
}

function L.SetClickMode(mode)
    FP.db.buttonClick = mode
    if FP.Buttons and FP.Buttons.ApplyClickMode then FP.Buttons.ApplyClickMode() end
    if FP.UI and FP.UI.Update then FP.UI.Update() end
end

-- A menu line in each button's own menu that cycles the click mode, so the setting is
-- where people click.
function L.ClickModeEntry()
    local cur = L.ClickMode()
    local nxt = (cur == "left" and "right") or (cur == "right" and "both") or "left"
    return {
        text = string.format("Click mode: |cff33f29e%s|r", CLICK_LABEL[cur]),
        tip = "Click to switch to: " .. CLICK_LABEL[nxt] .. ".\nThe mount, fishing, Argent Dawn and floating buttons follow this. The potion bar has its own click mode in its menu. Also in /ezgg Settings > Mount & UI.",
        value = function()
            L.SetClickMode(nxt)
            FP:Print("Button click mode: " .. CLICK_LABEL[nxt] .. ". Change it in any button's menu, or in /ezgg Settings > Mount & UI.")
        end,
    }
end

L.MOVE_HINT = "Drag: move  ·  Shift+Drag: move with the bar or group (Alt: free)  ·  Ctrl+Wheel: resize"

-- The frame a Shift-drag moves: the potion bar for a docked button, otherwise
-- the first button of the snapped chain.
local function groupRoot(key)
    local seen = {}
    while key and not seen[key] do
        seen[key] = true
        local f = peekHUDFrame(key)
        if isUtility[key] and f and f._dockX then return "potionBar" end
        local snap = link(key)
        if not snap then return key end
        key = snap.to
    end
    return key
end

-- Drag moves one button; Shift-drag moves the bar or group it belongs to.
function L.StartButtonDrag(key, frame)
    if (InCombatLockdown and InCombatLockdown()) or (FP.db.counter and FP.db.counter.locked) then return end
    local rootKey = (IsShiftKeyDown and IsShiftKeyDown()) and groupRoot(key) or key
    local root = (rootKey == key) and frame or peekHUDFrame(rootKey)
    if not (root and root.StartMoving) then return end
    frame._groupRoot = (root ~= frame) and rootKey or nil
    frame._dragging = true -- also set when the group moves, so the release isn't taken as a click
    root._dragging = true
    root:StartMoving()
    L.BeginUtilityDrag(rootKey, root)
end

function L.StopButtonDrag(key, frame)
    local rootKey = frame._groupRoot
    if not rootKey then return L.FinishUtilityDrag(key, frame) end
    frame._groupRoot = nil
    frame._dragging = nil
    frame._dragAt = GetTime and GetTime() or 0
    local root = peekHUDFrame(rootKey)
    if root then L.FinishUtilityDrag(rootKey, root) end
end

-- True right after a drag ends, when the mouse release must not count as a click.
function L.JustDragged(frame)
    return frame._dragging or (frame._dragAt and GetTime and (GetTime() - frame._dragAt) < 0.2) or false
end

-- Re-place the stacking pop-ups after something in their column shows or hides.
function L.Restack()
    for _, key in ipairs(L.order) do
        local spec = L.huds[key]
        if spec and spec.stackBelow and isDefaultPlaced(key) then
            local f = peekHUDFrame(key)
            local mv = L.movers[key]
            if f and not (mv and mv._dragging) then L.ApplyHUD(key, f) end
        end
    end
end

function L.SetHUDScale(key, frame, scale)
    scale = math.floor(math.max(0.65, math.min(1.60, scale or 1)) * 100 + 0.5) / 100
    if frame and frame.SetScale and not isCombatBlocked(frame) then
        local cur = (frame.GetScale and frame:GetScale()) or 1
        if math.abs(cur - scale) > 0.001 then frame:SetScale(scale) end
    end
    local hdb = layoutDB().hud
    hdb[key] = hdb[key] or {}
    hdb[key].scale = scale
    local spec = L.huds[key]
    if spec and spec.onSave then spec.onSave(hdb[key].point, scale) end
    if floating(key) or key == "potionBar" then L.RefreshUtilityDock() end
    return scale
end

function L.ResetHUD(key)
    local spec = L.huds[key]
    if not spec then return end
    local hdb = layoutDB().hud
    hdb[key] = nil
    if isUtility[key] then utilityDB()[key] = nil end
    if spec.onReset then spec.onReset() end
    local f = spec.getFrame and spec.getFrame()
    if f then L.ApplyHUD(key, f) end
    L.RefreshUtilityDock()
    local mv = L.movers[key]
    if mv and f then mv:ClearAllPoints(); mv:SetAllPoints(f) end
    if mv and mv._updateLabel then mv._updateLabel() end
end

function L.ResetAll()
    local ldb = layoutDB()
    ldb.hud = {}
    ldb.windows = {}
    if FP.db.counter then FP.db.counter.point = nil end
    if FP.db.tracker then FP.db.tracker.point = nil; FP.db.tracker.size = nil end
    for _, key in ipairs(L.order) do
        L.ResetHUD(key)
    end
    for _, w in pairs(L.windows) do
        if w.SetScale then w:SetScale(T.HubScale()) end
        w:ClearAllPoints()
        w:SetPoint("CENTER")
    end
    FP:Print("Reset all EZGG HUD & window positions and scales to defaults.")
end

local moveBar
local function ensureMoveBar()
    if moveBar then return moveBar end
    local bar = CreateFrame("Frame", "EZGGMoveBar", UIParent)
    bar:SetSize(490, 36)
    bar:SetPoint("TOP", UIParent, "TOP", 0, -24)
    bar:SetFrameStrata("FULLSCREEN_DIALOG")
    bar:SetMovable(true)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", bar.StartMoving)
    bar:SetScript("OnDragStop", bar.StopMovingOrSizing)
    T.Backdrop(bar, T.C.BG, T.C.ACCENT_BORDER, T.C.ACCENT)

    local lbl = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("LEFT", 12, 0)
    lbl:SetText("|cff33f29eMove HUD:|r Drag to move  ·  Wheel to scale  ·  Right-click to reset")

    local doneBtn = T.Button(bar, 58, 22, "Done", { small = true, primary = true })
    doneBtn:SetPoint("RIGHT", -8, 0)
    doneBtn:SetScript("OnClick", function() L.SetEditMode(false, false) end)

    local resetBtn = T.Button(bar, 72, 22, "Reset all", { small = true })
    resetBtn:SetPoint("RIGHT", doneBtn, "LEFT", -6, 0)
    resetBtn:SetScript("OnClick", function() L.ResetAll() end)

    bar:Hide()
    moveBar = bar
    return bar
end

local function ensureMover(key, spec, target)
    local mv = L.movers[key]
    if not mv then
        mv = CreateFrame("Button", nil, UIParent)
        mv:SetFrameStrata("FULLSCREEN")
        mv:SetFrameLevel(90)
        mv:SetMovable(true)
        mv:SetClampedToScreen(true)
        mv:EnableMouse(true)
        mv:EnableMouseWheel(true)
        mv:RegisterForDrag("LeftButton")
        mv:RegisterForClicks("RightButtonUp")
        T.Backdrop(mv, { 0.08, 0.28, 0.20, 0.22 }, T.C.ACCENT)

        local pill = mv:CreateTexture(nil, "ARTWORK")
        pill:SetPoint("CENTER")
        pill:SetColorTexture(0.06, 0.08, 0.11, 0.90)
        mv._pill = pill

        local fs = mv:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("CENTER")
        mv._fs = fs

        mv._updateLabel = function()
            local curScale = (mv._target and mv._target.GetScale and mv._target:GetScale()) or 1
            local pct = math.floor(curScale * 100 + 0.5)
            local txt = pct == 100
                and ("|cff33f29e" .. (spec.label or key) .. "|r")
                or string.format("|cff33f29e%s|r |cffffffff(%d%%)|r", spec.label or key, pct)
            fs:SetText(txt)
            local pw = math.max((fs:GetStringWidth() or 80) + 14, 60)
            local ph = math.max((fs:GetStringHeight() or 12) + 6, 18)
            pill:SetSize(pw, ph)
        end

        mv:SetScript("OnDragStart", function(self)
            local t = self._target
            if not t or isCombatBlocked(t) then return end
            self._dragging = true
            local l, b = self:GetLeft(), self:GetBottom()
            local w, h = self:GetWidth(), self:GetHeight()
            self:ClearAllPoints()
            self:SetSize(math.max(w or 80, 40), math.max(h or 24, 20))
            if l and b then
                self:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l, b)
            end
            self:StartMoving()
            self:SetScript("OnUpdate", function(s)
                if not s._dragging then return end
                if isCombatBlocked(t) then
                    s._dragging = false
                    s:StopMovingOrSizing()
                    s:SetScript("OnUpdate", nil)
                    return
                end
                local curL, curB = s:GetLeft(), s:GetBottom()
                if curL and curB and t then
                    local sc = (t.GetScale and t:GetScale()) or 1
                    t:ClearAllPoints()
                    t:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", curL / sc, curB / sc)
                    if floating(key) then updateSnapPreview(key, t) end
                end
            end)
        end)
        mv:SetScript("OnDragStop", function(self)
            if not self._dragging then return end
            self._dragging = false
            self:StopMovingOrSizing()
            self:SetScript("OnUpdate", nil)
            hideSnapPreview()
            local t = self._target
            if t and not isCombatBlocked(t) then
                local curL, curT = self:GetLeft(), self:GetTop()
                local sc = (t.GetScale and t:GetScale()) or 1
                local uTop = (UIParent and UIParent:GetTop() or 0)
                if curL and curT then
                    t:ClearAllPoints()
                    t:SetPoint("TOPLEFT", UIParent, "TOPLEFT", curL / sc, (curT - uTop) / sc)
                end
                L.SaveHUD(key, t)
                self:ClearAllPoints()
                self:SetAllPoints(t)
            end
        end)
        mv:SetScript("OnClick", function(self, btn)
            if btn == "RightButton" then
                if isCombatBlocked(self._target) then return end
                L.ResetHUD(key)
                if self._target then
                    self:ClearAllPoints()
                    self:SetAllPoints(self._target)
                end
                FP:Print("Reset " .. (spec.label or key) .. " to default position and scale.")
            end
        end)
        mv:SetScript("OnMouseWheel", function(self, delta)
            local t = self._target
            if not t or isCombatBlocked(t) then return end
            local cur = (t.GetScale and t:GetScale()) or 1
            L.SetHUDScale(key, t, cur + delta * 0.05)
            self:ClearAllPoints()
            self:SetAllPoints(t)
            self._updateLabel()
            L.LayerMovers()
        end)
        mv:SetScript("OnEnter", function(self)
            T.SetBorderColor(self, { 1, 1, 1, 0.95 })
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(spec.label or key, 0.2, 0.95, 0.62)
            GameTooltip:AddLine("Left-drag: move anywhere on screen.", 1, 1, 1)
            GameTooltip:AddLine("Mouse wheel: scale size (65% - 160%).", 1, 1, 1)
            GameTooltip:AddLine("Right-click: reset to default position & 100%.", 0.75, 0.80, 0.88)
            GameTooltip:Show()
        end)
        mv:SetScript("OnLeave", function(self)
            T.SetBorderColor(self, T.C.ACCENT)
            GameTooltip:Hide()
        end)
        L.movers[key] = mv
    end
    mv._target = target
    mv:ClearAllPoints()
    mv:SetAllPoints(target)
    mv._updateLabel()
    return mv
end

-- Movers share one strata, so where two overlap the later one took every drag and the
-- one underneath could not be grabbed. Put smaller movers above larger ones: a small
-- mover can't cover a larger one completely, so each keeps an edge to grab.
local MOVER_BASE_LEVEL = 60
function L.LayerMovers()
    local shown = {}
    for key, mv in pairs(L.movers) do
        if mv:IsShown() then
            local t = mv._target
            local sc = (t and t.GetScale and t:GetScale()) or 1
            local w = (t and t.GetWidth and t:GetWidth()) or 0
            local h = (t and t.GetHeight and t:GetHeight()) or 0
            shown[#shown + 1] = { mv = mv, key = key, area = w * h * sc * sc }
        end
    end
    table.sort(shown, function(a, b)
        if a.area ~= b.area then return a.area > b.area end
        return a.key < b.key
    end)
    for i, e in ipairs(shown) do e.mv:SetFrameLevel(MOVER_BASE_LEVEL + i) end
end

function L.SetEditMode(on, fromBlizzard)
    on = on and true or false
    if on and InCombatLockdown and InCombatLockdown() then
        if not fromBlizzard then
            FP:Print("Can't enter HUD Move Mode during combat. Try right after combat!")
        end
        return
    end
    if L.active == on then return end
    L.active = on
    if on then
        for _, key in ipairs(L.order) do
            local spec = L.huds[key]
            if spec then
                if spec.preview then pcall(spec.preview) end
                local target = spec.getFrame and spec.getFrame()
                if target and not isCombatBlocked(target) then
                    -- Secure buttons are already laid out; re-applying scale/points here is what
                    -- Blizzard blocks when Edit Mode opens, so leave them alone.
                    if not (target.IsProtected and target:IsProtected()) then L.ApplyHUD(key, target) end
                    local mv = ensureMover(key, spec, target)
                    mv:Show()
                end
            end
        end
        -- Previews only just appeared, so stack the pop-ups under them now.
        L.Restack()
        L.RefreshUtilityDock()
        L.LayerMovers()
        if not fromBlizzard then
            ensureMoveBar():Show()
        end
    else
        for _, mv in pairs(L.movers) do mv:Hide() end
        if moveBar then moveBar:Hide() end
        if not (InCombatLockdown and InCombatLockdown()) then
            for _, key in ipairs(L.order) do
                local spec = L.huds[key]
                if spec and spec.endPreview then pcall(spec.endPreview) end
            end
        end
    end
end

function L.ToggleMove()
    L.SetEditMode(not L.active, false)
end

-- Defer Edit Mode callbacks out of Blizzard's secure ShowUIPanel / EnterEditMode
-- execution stack so secure HUD frames (Mount/Potion buttons) are never touched
-- inside Blizzard's secure callback and EditModeManagerFrame is never tainted!
local function deferredEditMode(on)
    if C_Timer and C_Timer.After then
        C_Timer.After(0, function() L.SetEditMode(on, true) end)
    else
        L.SetEditMode(on, true)
    end
end

local editModeHooked = false
local function hookBlizzardEditMode()
    if editModeHooked then return end
    editModeHooked = true
    -- Hook OnShow/OnHide on EditModeManagerFrame (isolated C++ post-hook + C_Timer.After(0))
    -- instead of inserting into Blizzard's EventRegistry table, so EditModeManagerFrame
    -- and layout saving can NEVER be tainted!
    if EditModeManagerFrame and EditModeManagerFrame.HookScript then
        pcall(EditModeManagerFrame.HookScript, EditModeManagerFrame, "OnShow", function() deferredEditMode(true) end)
        pcall(EditModeManagerFrame.HookScript, EditModeManagerFrame, "OnHide", function() deferredEditMode(false) end)
    end
end
FP:On("PLAYER_LOGIN", hookBlizzardEditMode)
FP:On("PLAYER_REGEN_DISABLED", function()
    hideSnapPreview()
    if L.active then L.SetEditMode(false, true) end
end)
FP:On("PLAYER_REGEN_ENABLED", function()
    for key, frame in pairs(interruptedMoves) do
        frame:StopMovingOrSizing()
        pendingHUDApply[key] = frame
        interruptedMoves[key] = nil
    end
    if next(pendingHUDApply) then
        local todo = pendingHUDApply
        pendingHUDApply = {}
        for key, frame in pairs(todo) do
            L.ApplyHUD(key, frame)
        end
    end
    L.RefreshUtilityDock()
end)

---------------------------------------------------------------------------
-- Dedicated Movable Alert Banner (FP.ScreenAlert)
-- Independent of Blizzard's RaidWarningFrame so players can position & scale
-- EZGG alerts anywhere via WoW Edit Mode or /ezgg move.
---------------------------------------------------------------------------
local alertFrame, enteredAt, lastChime
local alertItems = {}
local alertPreviewing, alertLayoutDirty = false, true
local ALERT_HOLD, ALERT_FADE, ALERT_IN = 4, 0.8, 0.18
local categories = {
    quest = { "Quest complete", T.ICON.QUEST_TURN, T.C.ACCENT, 2 },
    arrival = { "Arrived", T.ICON.ZONE, T.C.GOLD, 1 },
    progress = { "Quest update", T.ICON.QUEST_LOG, T.C.GOLD, 1 },
    craft = { "Profession", T.ICON.CRAFT, { 0.42, 0.80, 1 }, 2 },
    discovery = { "Discovery", T.ICON.SECRETS, { 0.79, 0.63, 1 }, 1 },
    restock = { "Supplies", T.ICON.BAG, T.C.GOLD, 1 },
    loot = { "Loot reminder", T.ICON.BAG, T.C.GOLD, 3 },
    warning = { "Item protection", T.ICON.ALERT, { 1, 0.40, 0.28 }, 4 },
    general = { "EZGG", T.ICON.LOGO_SM, T.C.ACCENT, 1 },
}
local example = { kind = "quest", text = "Proving Grounds  |cffc8aaff+6,350 XP|r" }

local function quietInCombat(kind)
    return FP.db and FP.db.alertQuietCombat and kind ~= "loot" and kind ~= "warning"
        and InCombatLockdown and InCombatLockdown()
end

function FP.AlertSoundAllowed(kind)
    return FP.db and FP.db.sound ~= false and not quietInCombat(kind)
end

local function applyAlertStyle()
    if not alertFrame then return end
    alertLayoutDirty = true
    local style = (FP.db and FP.db.alertStyle) or "banner"
    local hud = (FP.db and FP.db.hudStyle) or "glass"
    local card = alertFrame.card
    T.ApplyHUDStyle(card, style == "minimal" and "minimal" or (hud == "minimal" and "glass" or hud))
    T.ApplyHUDFont(alertFrame.text, style == "compact" and "alertCompact" or "alert")
    T.ApplyHUDFont(card.heading, "sub")
    if style == "minimal" then
        alertFrame.text:SetShadowOffset(2, -2)
        alertFrame.text:SetShadowColor(0, 0, 0, 0.98)
    end
end
T.ApplyAlertStyle = applyAlertStyle

local applyingStyles = false

function FP.ApplyHUDStyles()
    if applyingStyles then return end
    applyingStyles = true
    -- pcall so one failing step can't leave the guard set and freeze every later style change
    local ok, err = pcall(function()
        applyAlertStyle()
        if T.ApplyAllWindowSkins then T.ApplyAllWindowSkins(true) end
        if FP.Waypoint and FP.Waypoint.ApplyStyle then FP.Waypoint.ApplyStyle() end
        if FP.Goals and FP.Goals.ApplyStyle then FP.Goals.ApplyStyle() end
        if FP.UI and FP.UI.ApplyStyle then FP.UI.ApplyStyle() end
    end)
    applyingStyles = false
    if not ok then geterrorhandler()(err) end
end

-- Keep the saved anchor stationary. Only the non-interactive card moves.
local function positionCard(y)
    local card = alertFrame.card
    if card.offset == y then return end
    card.offset = y
    card:ClearAllPoints()
    card:SetPoint("CENTER", alertFrame, "CENTER", 0, y)
end

local function layoutAlerts()
    local f, card = alertFrame, alertFrame.card
    local style = (FP.db and FP.db.alertStyle) or "banner"
    local full, compact = style == "banner", style == "compact"
    local first = alertPreviewing and example or alertItems[1]
    local cat = categories[first.kind]
    local tint = cat[3]
    card.heading:SetShown(full)
    card.icon:SetShown(full)
    card.rim:SetShown(full)
    card.inset:SetShown(full)
    card.sheen:SetShown(full)
    card.rule:SetShown(full)
    if full then
        card.heading:SetText(cat[1]:upper())
        card.heading:SetTextColor(tint[1], tint[2], tint[3])
        card.icon:SetTexture(cat[2])
        card._fpBg:SetColorTexture(0.035, 0.045, 0.064, FP.db.hudStyle == "solid" and 1 or 0.94)
    end
    card._fpAccent:SetColorTexture(tint[1], tint[2], tint[3], 0.95)
    local lines = {}
    for i = 1, alertPreviewing and 1 or #alertItems do
        local item = alertPreviewing and example or alertItems[i]
        local prefix = ""
        if not (full and i == 1) and not item.text:find("|T", 1, true) then
            local meta = categories[item.kind]
            prefix = T.IconTag(meta[2], compact and 13 or 15) .. " "
            if item.kind == "arrival" or (item.kind == "quest" and not full) then
                prefix = prefix .. meta[1] .. " · "
            end
        end
        lines[i] = prefix .. item.text
    end
    local text = f.text
    text:ClearAllPoints()
    text:SetJustifyH(full and "LEFT" or "CENTER")
    text:SetWidth(compact and 276 or 310)
    text:SetText(table.concat(lines, "\n"))
    local w, h
    if full then
        local headingH = math.max(12, card.heading:GetStringHeight())
        text:SetPoint("TOPLEFT", card, "TOPLEFT", 60, -13 - headingH)
        w = 384
        h = math.max(60, headingH + text:GetStringHeight() + 24)
    else
        text:SetPoint("CENTER", card, "CENTER")
        local width = math.min(compact and 276 or 310, math.max(136, text:GetStringWidth()))
        text:SetWidth(width)
        w, h = width + 16, math.max(24, text:GetStringHeight() + 10)
    end
    f:SetSize(w, h)
    card:SetSize(w, h)
    alertLayoutDirty = false
end

local function updateAlertBanner()
    local f = alertFrame
    if not f then return end
    if alertPreviewing then
        if alertLayoutDirty then layoutAlerts() end
        positionCard(0)
        f:SetAlpha(1)
        f:Show()
        return
    end
    local now, alpha = GetTime(), 0
    for i = #alertItems, 1, -1 do
        local item = alertItems[i]
        local fade = (now - item.at - item.hold) / ALERT_FADE
        if fade >= 1 or quietInCombat(item.kind) or FP.db.alertStyle == "chat" or FP.db.screenAlert == false then
            table.remove(alertItems, i)
            alertLayoutDirty = true
        else
            alpha = math.max(alpha, math.min(1, 1 - fade))
        end
    end
    if #alertItems == 0 then
        f:SetScript("OnUpdate", nil)
        f:Hide()
        enteredAt = nil
        return
    end
    if alertLayoutDirty then layoutAlerts() end
    if enteredAt then
        local t = math.min(1, math.max(0, (now - enteredAt) / ALERT_IN))
        positionCard(10 * (1 - t)^3)
        alpha = alpha * (1 - (1 - t)^2)
        if t == 1 then enteredAt = nil end
    end
    f:SetAlpha(alpha)
    if not f:IsShown() then f:Show() end
end

local function ensureAlertBanner()
    if alertFrame then return alertFrame end
    if not (CreateFrame and UIParent) then return nil end
    local f = CreateFrame("Frame", "EZGGAlertBanner", UIParent)
    f:SetSize(384, 60)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(false)
    local card = CreateFrame("Frame", nil, f)
    f.card = card
    card:EnableMouse(false)
    T.Backdrop(card, T.C.HUD_BG, T.C.BORDER_MED, T.C.ACCENT)
    card.sheen = card:CreateTexture(nil, "BORDER")
    card.sheen:SetAllPoints()
    card.sheen:SetTexture(T.MEDIA.HEADER_SHEEN)
    card.sheen:SetAlpha(0.55)
    card.rim = card:CreateTexture(nil, "ARTWORK")
    card.rim:SetSize(34, 34)
    card.rim:SetPoint("TOPLEFT", 12, -13)
    card.rim:SetColorTexture(0.86, 0.66, 0.32, 0.95)
    card.inset = card:CreateTexture(nil, "ARTWORK", nil, 1)
    card.inset:SetSize(32, 32)
    card.inset:SetPoint("CENTER", card.rim, "CENTER")
    card.inset:SetColorTexture(0.06, 0.075, 0.10, 1)
    card.icon = card:CreateTexture(nil, "OVERLAY")
    card.icon:SetSize(32, 32)
    card.icon:SetPoint("CENTER", card.rim, "CENTER")
    card.rule = card:CreateTexture(nil, "ARTWORK")
    card.rule:SetPoint("TOPLEFT", 52, -10)
    card.rule:SetPoint("BOTTOMLEFT", 52, 10)
    card.rule:SetWidth(1)
    card.rule:SetColorTexture(1, 0.86, 0.57, 0.22)
    card.heading = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    card.heading:SetPoint("TOPLEFT", 60, -9)
    card.heading:SetWidth(310)
    card.heading:SetJustifyH("LEFT")
    card.heading:SetWordWrap(false)
    f.text = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.text:SetWordWrap(true)
    f.text:SetTextColor(0.98, 0.95, 0.87)
    L.ApplyHUD("alerts", f)
    f:Hide()
    alertFrame = f
    applyAlertStyle()
    return f
end

L.RegisterHUD({
    key = "alerts",
    label = "EZGG: Alert Banner",
    -- Upper middle; the Waypoint Arrow sits low on the screen, so the two never meet.
    defaultPoint = { "TOP", "TOP", 0, -209 },
    frameName = "EZGGAlertBanner",
    getFrame = function() return ensureAlertBanner() end,
    preview = function()
        ensureAlertBanner()
        applyAlertStyle()
        alertPreviewing = true
        updateAlertBanner()
    end,
    endPreview = function()
        alertPreviewing, alertLayoutDirty = false, true
        updateAlertBanner()
    end,
})

-- Highest priority first, newest first on ties. A repeated event never
-- restarts the entrance animation or extends the original hold.
function FP.ScreenAlert(msg, hold, kind)
    if not msg or msg == "" or not FP.db then return end
    if FP.db.alertStyle == "chat" or FP.db.screenAlert == false or quietInCombat(kind) then return end
    kind = categories[kind] and kind or "general"
    local f = ensureAlertBanner()
    if not f then
        if RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo then
            RaidNotice_AddMessage(RaidWarningFrame, msg, ChatTypeInfo["RAID_WARNING"])
        end
        return
    end
    local now = GetTime()
    for i = #alertItems, 1, -1 do
        local item = alertItems[i]
        if now - item.at >= item.hold + ALERT_FADE then
            table.remove(alertItems, i)
            alertLayoutDirty = true
        elseif item.text == msg and item.kind == kind then
            return
        end
    end
    local index = 1
    while alertItems[index] and categories[alertItems[index].kind][4] > categories[kind][4] do
        index = index + 1
    end
    if index > 3 then return end
    if #alertItems == 0 then
        enteredAt = now
        applyAlertStyle()
    end
    table.insert(alertItems, index, { text = msg, at = now, kind = kind,
        hold = tonumber(hold) or tonumber(FP.db.alertDuration) or ALERT_HOLD })
    alertItems[4] = nil
    alertLayoutDirty = true
    f:SetScript("OnUpdate", updateAlertBanner)
    updateAlertBanner()
    if (kind == "quest" or kind == "craft") and FP.db.alertChime and FP.AlertSoundAllowed(kind)
        and (not lastChime or now - lastChime >= 1) and PlaySound and SOUNDKIT and SOUNDKIT.MAP_PING then
        lastChime = now
        pcall(PlaySound, SOUNDKIT.MAP_PING, "Master")
    end
    return true
end

function T.TestAlert()
    if FP.db.alertStyle == "chat" or FP.db.screenAlert == false then
        FP:Print("On-screen alerts are disabled.")
    elseif quietInCombat("quest") then
        FP:Print("Routine alerts are muted during combat.")
    else
        FP.ScreenAlert(example.text, nil, example.kind)
    end
end

FP:On("QUEST_TURNED_IN", function(_, id, xp)
    if not FP.db or FP.db.alertQuests == false or type(id) ~= "number" then return end
    if issecretvalue and issecretvalue(id) then return end
    local title
    if C_QuestLog and C_QuestLog.GetTitleForQuestID then
        local ok, name = pcall(C_QuestLog.GetTitleForQuestID, id)
        if ok and type(name) == "string" and not (issecretvalue and issecretvalue(name)) and name ~= "" then title = name end
    end
    local quests = _G.LibQuestieDB and _G.LibQuestieDB.Quest
    if not title and quests and quests.name then
        local ok, name = pcall(quests.name, id)
        if ok and type(name) == "string" and name ~= "" then title = name end
    end
    local msg = title or ("Quest #" .. id)
    if type(xp) == "number" and not (issecretvalue and issecretvalue(xp)) and xp > 0 then
        msg = msg .. "  |cffc8aaff+" .. (BreakUpLargeNumbers and BreakUpLargeNumbers(xp) or xp) .. " XP|r"
    end
    if FP.db.alertStyle == "chat" then FP:Print("Quest complete: " .. msg)
    else FP.ScreenAlert(msg, nil, "quest") end
end)

---------------------------------------------------------------------------
-- Unified Hub Navigation Bar (seamlessly links all main EZGG
-- windows into one cohesive tabbed workspace at a shared screen position).
---------------------------------------------------------------------------
local hubWindows = {}
T._hubWindows = hubWindows
local hubSwitching = false

T.HUB_W, T.HUB_H = 926, 586
local HUB_TABS = {
    { key = "home", label = "Home", icon = T.ICON.ZONE, tip = "Your progress, shortcuts and quick tour.", open = function() FP.UI.ShowHome() end },
    { key = "dungeons", label = "Dungeons",      icon = T.ICON.DUNGEON,  tip = "All 28 Classic + Forever Lv 13-60 dungeon quest checklists, prereq chains, and 23 Dungeon Sets.", open = function() if FP.Dungeons and FP.Dungeons.Show then FP.Dungeons.Show() end end },
    { key = "raids", label = "Raids", icon = T.ICON.READY, tip = "Raid readiness, equipment and supplies for your class.", open = function() FP.Raid.Show() end },
    { key = "attune",   label = "Attunements",   icon = T.ICON.ATTUNE,   tip = "Step-by-step Onyxia's Lair, Tier 0.5, MC & BWL attunement chains.", open = function() if FP.Attune and FP.Attune.Show then FP.Attune.Show() end end },
    { key = "secrets",  label = "Secrets",       icon = T.ICON.SECRETS,  tip = "Step-by-step WoW: Forever secrets, hidden pets (Excitable Slime, Gustjumper, Ta'shkal), and toys — pinnable to your Tracker.", open = function() if FP.Secrets and FP.Secrets.Show then FP.Secrets.Show() end end },
    { key = "craft",    label = "Crafting",      icon = T.ICON.CRAFT,    tip = "Skill-up planner, known recipes with live stat/buff tags, craft queue, Writs, and Favor.", open = function() if FP.CraftUI and FP.CraftUI.Show then FP.CraftUI.Show() end end },
    { key = "market",   label = "Market",        icon = T.ICON.MARKET,   tip = "Built-in Auction House scanner, 45-day price & volume stock charts, Top Price Drops & Rises (Movers), and bag alerts.", open = function() if FP.MarketUI and FP.MarketUI.Show then FP.MarketUI.Show() end end },
    { key = "macros",   label = "Gear & Macros", icon = T.ICON.MACROS,   tip = "Auto Travel Mode mount-speed gear swap, Item Locking, Spell Rank Checker, and class macros.", open = function() if FP.Macros and FP.Macros.Show then FP.Macros.Show() end end },
    { key = "tweaks",   label = "Tweaks",        icon = T.ICON.TWEAKS,   tip = "Curated safe WoW visual & questing console commands (/console) with 1-click Apply/Reset.", open = function() if FP.Tweaks and FP.Tweaks.Show then FP.Tweaks.Show() end end },
    { key = "options",  label = "Settings",      icon = T.ICON.SETTINGS, tip = "1-click HUD Presets, Tracker & Alert styles, Restock & Auto-Buy, Quest Marks, and Mount button.", open = function() if FP.UI and FP.UI.ShowOptions then FP.UI.ShowOptions() end end },
}

local function saveHubPosition(win)
    if not (win and win.GetLeft and win.GetTop) then return end
    local l, t = win:GetLeft(), win:GetTop()
    if not (l and t) then return end
    local db = layoutDB()
    db.hubPos = { math.floor(l + 0.5), math.floor(t + 0.5) }
end

local function applyHubPosition(win)
    local pos = FP.db and FP.db.layout and FP.db.layout.hubPos
    if not (pos and pos[1] and pos[2] and win and UIParent) then return end
    win:ClearAllPoints()
    win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos[1], pos[2])
end

function T.OpenHub(key)
    for _, tab in ipairs(HUB_TABS) do
        if tab.key == key then
            if FP.db then FP.db.lastHubTab = key end
            -- Capture current visible hub window's position before switching.
            for k, w in pairs(hubWindows) do
                if w and w:IsShown() then
                    saveHubPosition(w)
                    if k ~= key then w:Hide() end
                end
            end
            hubSwitching = true
            tab.open()
            hubSwitching = false
            local target = hubWindows[key]
            if target then applyHubPosition(target) end
            return
        end
    end
end

function T.AttachHub(win, activeKey)
    if not (win and activeKey) then return end
    hubWindows[activeKey] = win
    win:SetSize(T.HUB_W,T.HUB_H)
    if win.SetScale then win:SetScale(T.HubScale()) end
    if win._fpHubBar then return win._fpHubBar end

    -- Dock a sleek 28px navigation bar seamlessly along the top edge of the window.
    local bar = CreateFrame("Frame", nil, win)
    bar:SetPoint("BOTTOMLEFT", win, "TOPLEFT", 0, -1)
    bar:SetPoint("BOTTOMRIGHT", win, "TOPRIGHT", 0, -1)
    bar:SetHeight(30)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function() win:StartMoving() end)
    bar:SetScript("OnDragStop", function()
        win:StopMovingOrSizing()
        saveHubPosition(win)
    end)
    T.Backdrop(bar, { 0.05, 0.06, 0.09, 0.98 }, T.C.BORDER_MED, T.C.ACCENT, { noShadow = true })
    -- Shift the primary emerald top accent to the Hub bar so the pair reads as one frame.
    if win._fpAccent then win._fpAccent:Hide() end

    -- Brand mark on the left (compact inline badge for Clean Slate; circular EZ GG Crest Medallion for Forged & Atmospheric)
    local logoTex = bar:CreateTexture(nil, "OVERLAY")
    logoTex:SetSize(20, 20)
    logoTex:SetPoint("LEFT", 8, -1)
    logoTex:SetTexture(T.ICON.LOGO_SM or T.ICON.LOGO)
    logoTex:SetTexCoord(0, 1, 0, 1)
    bar._fpLogoTex = logoTex

    local brand = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    brand:SetPoint("LEFT", logoTex, "RIGHT", 5, 0)
    brand:SetText("|cff33f29eEZGG|r")
    bar._fpBrand = brand

    local sep = bar:CreateTexture(nil, "ARTWORK")
    sep:SetPoint("LEFT", brand, "RIGHT", 8, 0)
    sep:SetSize(1, 14)
    sep:SetColorTexture(1, 1, 1, 0.12)
    bar._fpSep = sep

    -- Proud Circular Forged EZ GG Crest Medallion overlapping top-left corner (70x70 like Concept 2!)
    local medFrame = CreateFrame("Frame", nil, bar)
    medFrame:SetSize(70, 70)
    medFrame:SetPoint("TOPLEFT", bar, "TOPLEFT", -14, 18)
    medFrame:SetFrameLevel((bar:GetFrameLevel() or 2) + 22)
    medFrame:EnableMouse(false)
    local medTex = medFrame:CreateTexture(nil, "OVERLAY")
    medTex:SetAllPoints()
    medTex:SetTexture(T.MEDIA.MEDALLION)
    medTex:SetTexCoord(0, 1, 0, 1)
    bar._fpMedallion = medFrame
    bar._fpMedTex = medTex

    local barSheen = bar:CreateTexture(nil, "BACKGROUND", nil, 2)
    barSheen:SetAllPoints()
    barSheen:SetTexture(T.MEDIA.HEADER_SHEEN)
    bar._fpSheen = barSheen

    -- Concept-2 swirling emerald filigree tucked into the right end of the Hub bar + warm bronze divider
    local barFil = bar:CreateTexture(nil, "ARTWORK", nil, 1)
    barFil:SetSize(184, 28)
    barFil:SetPoint("RIGHT", bar, "RIGHT", -16, 0)
    barFil:SetTexture(T.MEDIA.FILIGREE_BAR)
    barFil:SetTexCoord(0, 1, 0, 1)
    bar._fpFiligree = barFil

    local barBronze = bar:CreateTexture(nil, "ARTWORK", nil, 2)
    barBronze:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 2, 0)
    barBronze:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -2, 0)
    barBronze:SetHeight(2)
    barBronze:SetColorTexture(0.49, 0.45, 0.36, 0.85)
    bar._fpBronzeLine = barBronze

    local tabBtns = {}
    local totalTextW = 0
    for _, def in ipairs(HUB_TABS) do
        local isCur = (def.key == activeKey)
        local btn = CreateFrame("Button", nil, bar)
        btn:SetHeight(24)
        local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("CENTER", 0, 0)
        fs:SetWordWrap(false)
        if fs.SetShadowOffset and fs.SetShadowColor then
            fs:SetShadowOffset(1, -1)
            fs:SetShadowColor(0, 0, 0, 0.92)
        end
        local ic = T.IconTag(def.icon, 12)
        fs:SetText(def.key == "home" and def.label or (ic .. " " .. def.label))
        local textW = math.ceil((fs.GetStringWidth and fs:GetStringWidth() or 54))
        totalTextW = totalTextW + textW

        local bg = btn:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        local hl = btn:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.08)

        if isCur then
            bg:SetColorTexture(0.11, 0.16, 0.22, 0.88)
            local tGlow = btn:CreateTexture(nil, "ARTWORK")
            tGlow:SetAllPoints()
            tGlow:SetTexture(T.MEDIA.TAB_GLOW)
            tGlow:SetTexCoord(0, 1, 0, 1)
            fs:SetTextColor(0.35, 1.00, 0.74)
            local ul = btn:CreateTexture(nil, "OVERLAY")
            ul:SetPoint("BOTTOMLEFT", 2, 0)
            ul:SetPoint("BOTTOMRIGHT", -2, 0)
            ul:SetHeight(2)
            setColor(ul, T.C.ACCENT)
            bar._fpActiveBg = bg
            bar._fpActiveGlow = tGlow
            bar._fpActiveUL = ul
            bar._fpActiveFs = fs
        else
            bg:SetColorTexture(0, 0, 0, 0)
            fs:SetTextColor(0.78, 0.83, 0.90)
            local k = def.key
            btn:SetScript("OnClick", function() T.OpenHub(k) end)
        end
        local tabDef = def
        btn:SetScript("OnEnter", function(self)
            if not tabDef.tip then return end
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:AddLine("|cff33f29e" .. tabDef.label .. "|r", 1, 1, 1)
            T.AddTipBody(GameTooltip, tabDef.tip, 0.84, 0.88, 0.94)
            GameTooltip:Show()
        end)
        btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
        tabBtns[#tabBtns + 1] = { btn = btn, textW = textW, fs = fs, label = def.label }
    end

    -- Auto-fit tab padding & gaps to the window width so the rightmost tab never clips.
    local winW = (win.GetWidth and win:GetWidth()) or 680
    local avail = math.max(winW - 92, 320)
    local nTabs = #tabBtns
    local gap = 2
    local pad = 12
    if totalTextW + nTabs * pad + (nTabs - 1) * gap > avail then
        gap = 1
        pad = math.max(4, math.floor((avail - totalTextW - (nTabs - 1) * gap) / nTabs))
    end
    local totalW = totalTextW + nTabs * pad + (nTabs - 1) * gap
    local scale = (totalW > avail and totalW > 0) and (avail / totalW) or 1
    local prev = sep
    for idx, tb in ipairs(tabBtns) do
        local w = math.floor((tb.textW + pad) * scale)
        if scale < 1 then tb.fs:SetText(tb.label) end
        tb.btn:SetWidth(math.max(w, 40))
        tb.fs:SetWidth(math.max(w, 40) - 2)
        tb.btn:SetPoint("LEFT", prev, "RIGHT", idx == 1 and 6 or gap, 0)
        prev = tb.btn
    end

    -- Sync position on drag & hide other Hub windows automatically when this one opens.
    win:HookScript("OnDragStop", function(self) saveHubPosition(self) end)
    win:HookScript("OnShow", function(self)
        if FP.db then FP.db.lastHubTab = activeKey end
        if not hubSwitching then
            for k, w in pairs(hubWindows) do
                if k ~= activeKey and w and w:IsShown() then
                    saveHubPosition(w)
                    w:Hide()
                end
            end
        end
        applyHubPosition(self)
    end)

    win._fpHubBar = bar
    win._fpHubKey = activeKey
    -- Extend forged overlay frame to wrap both the Hub bar and main window cleanly as one unified artifact!
    if win._fpForged then
        win._fpForged:ClearAllPoints()
        win._fpForged:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0)
        win._fpForged:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", 0, 0)
    end
    if T.ApplyWindowSkin then T.ApplyWindowSkin(win) end
    return bar
end

function T.ApplyWindowSkin(win)
    if not win then return end
    local skin = T.WindowSkin()
    local isForged = (skin == "forged")
    local isWow    = (skin == "warcraft")
    local isAtmo   = (skin == "atmospheric")
    local isRich   = isForged or isAtmo or isWow
    local hasTrim  = isForged or isWow

    -- Base window chrome colors (Warcraft Classic uses warm dark-oak stone + burnished gold trim)
    if win._fpBg then setColor(win._fpBg, isWow and T.C.WOW_BG or T.C.BG) end
    if win._fpHdrBg then setColor(win._fpHdrBg, isWow and T.C.WOW_HEADER_BG or T.C.HEADER_BG) end
    if win._fpAccent then setColor(win._fpAccent, isWow and T.C.WOW_ACCENT or T.C.ACCENT) end
    if win._fpBorder then
        T.SetBorderColor(win, isWow and T.C.WOW_BORDER or T.C.BORDER_MED)
    end
    if win.title and win.title.SetTextColor then
        if isWow then
            win.title:SetTextColor(1.00, 0.82, 0.00)
        else
            win.title:SetTextColor(0.98, 0.96, 0.90)
        end
    end

    if win._fpArtBg then
        if isRich then
            local tex = (isForged or isWow) and (HUB_BACKDROP[win._fpHubKey] or T.MEDIA.BG_AZEROTH) or T.MEDIA.BG_AZEROTH
            win._fpArtBg:SetTexture(tex)
            win._fpArtBg:SetAlpha(isWow and 0.45 or (isForged and 0.92 or 0.78))
            if win._fpArtBg.SetVertexColor then
                if isWow then
                    win._fpArtBg:SetVertexColor(0.92, 0.78, 0.56, 1)
                else
                    win._fpArtBg:SetVertexColor(1, 1, 1, 1)
                end
            end
            win._fpArtBg:Show()
        else
            win._fpArtBg:Hide()
        end
    end
    if win._fpHdrSheen then
        win._fpHdrSheen:SetShown(isRich and not isWow)
    end

    local fg = win._fpForged
    if fg then
        fg:SetShown(isRich)
        if fg._glowTop then
            fg._glowTop:SetShown(isRich and not isWow)
            fg._glowTop:SetAlpha(isAtmo and 0.85 or 0.65)
        end
        for _, e in ipairs(fg._edges or {}) do
            e:SetShown(hasTrim)
            if e.SetVertexColor then
                if isWow then e:SetVertexColor(1.00, 0.84, 0.42, 1) else e:SetVertexColor(1, 1, 1, 1) end
            end
        end
        for _, e in ipairs(fg._innerEdges or {}) do e:SetShown(hasTrim) end
        for _, c in ipairs({ fg._cTL, fg._cTR, fg._cBL, fg._cBR }) do
            if c then
                local showC = hasTrim and not (c == fg._cTL and win._fpHubBar)
                c:SetShown(showC)
                if c.SetVertexColor then
                    if isWow then c:SetVertexColor(1.00, 0.80, 0.34, 1) else c:SetVertexColor(1, 1, 1, 1) end
                end
            end
        end
    end

    local bar = win._fpHubBar
    if bar then
        if bar._fpBg then setColor(bar._fpBg, isWow and T.C.WOW_HEADER_BG or T.C.HEADER_BG) end
        if bar._fpAccent then setColor(bar._fpAccent, isWow and T.C.WOW_ACCENT or T.C.ACCENT) end
        if bar._fpBorder then T.SetBorderColor(bar, isWow and T.C.WOW_BORDER or T.C.BORDER_MED) end
        if bar._fpMedallion then bar._fpMedallion:SetShown(isRich) end
        if bar._fpMedTex and bar._fpMedTex.SetVertexColor then
            if isWow then bar._fpMedTex:SetVertexColor(1.00, 0.90, 0.64, 1) else bar._fpMedTex:SetVertexColor(1, 1, 1, 1) end
        end
        if bar._fpLogoTex then bar._fpLogoTex:SetShown(not isRich) end
        if bar._fpBrand then bar._fpBrand:SetShown(not isRich) end
        if bar._fpSep then bar._fpSep:SetShown(not isRich) end
        if bar._fpSheen then bar._fpSheen:SetShown(isRich and not isWow) end
        if bar._fpFiligree then bar._fpFiligree:SetShown(isForged) end
        if bar._fpBronzeLine then
            bar._fpBronzeLine:SetShown(hasTrim)
            if isWow then
                bar._fpBronzeLine:SetColorTexture(0.84, 0.66, 0.24, 0.92)
            else
                bar._fpBronzeLine:SetColorTexture(0.49, 0.45, 0.36, 0.85)
            end
        end
        if bar._fpActiveBg then
            if isWow then
                bar._fpActiveBg:SetColorTexture(0.32, 0.12, 0.08, 0.88)
            else
                bar._fpActiveBg:SetColorTexture(0.11, 0.16, 0.22, 0.88)
            end
        end
        if bar._fpActiveGlow then bar._fpActiveGlow:SetShown(not isWow) end
        if bar._fpActiveUL then setColor(bar._fpActiveUL, isWow and T.C.WOW_ACCENT or T.C.ACCENT) end
        if bar._fpActiveFs and bar._fpActiveFs.SetTextColor then
            if isWow then bar._fpActiveFs:SetTextColor(1.00, 0.85, 0.20) else bar._fpActiveFs:SetTextColor(0.35, 1.00, 0.74) end
        end
        if win.title then
            win.title:ClearAllPoints()
            win.title:SetPoint("LEFT", isRich and 58 or 14, 0)
        end
    end
end

function T.ApplyAllWindowSkins(fromHUD)
    for _, w in pairs(L.windows or {}) do
        T.ApplyWindowSkin(w)
    end
    for _, w in pairs(hubWindows or {}) do
        T.ApplyWindowSkin(w)
    end
    for _, b in ipairs(forgedButtons) do
        if b and b._fpSyncVisual then b._fpSyncVisual() end
    end
    local acc = T.AccentRGB()
    for _, cb in ipairs(themedCheckboxes) do
        if cb and cb._fill then setColor(cb._fill, acc) end
    end
    if FP.UI and FP.UI.SyncMinimapSkin then FP.UI.SyncMinimapSkin() end
    if not fromHUD and FP.ApplyHUDStyles then FP.ApplyHUDStyles() end
end
