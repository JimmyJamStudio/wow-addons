-- Forever Planner: shared flat dark-slate + emerald UI theme
-- Keeps every window, tab, button, checkbox, input, and HUD bar consistent
-- without relying on BackdropTemplate or Classic red beveled chrome.
local _, FP = ...
local T = {}
FP.Theme = T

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
    BTN_DISABLED   = { 0.10, 0.11, 0.15, 0.70 },
    TAB_BG         = { 0.10, 0.11, 0.16, 0.85 },
    TAB_ACTIVE     = { 0.13, 0.16, 0.22, 0.98 },
    ROW_EVEN       = { 1.00, 1.00, 1.00, 0.025 },
    ROW_HOVER      = { 0.20, 0.95, 0.62, 0.11 },
    CLOSE_HOVER    = { 0.85, 0.22, 0.22, 0.55 },
}

local function setColor(tex, c)
    tex:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
end

-- Flat background + 1px border on all 4 sides + optional 2px top accent bar.
function T.Backdrop(frame, bgColor, borderColor, accentColor)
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

    if accentColor then
        local accent = frame:CreateTexture(nil, "ARTWORK")
        accent:SetPoint("TOPLEFT", 1, -1)
        accent:SetPoint("TOPRIGHT", -1, -1)
        accent:SetHeight(2)
        setColor(accent, accentColor)
        frame._fpAccent = accent
    end
end

function T.SetBorderColor(frame, color)
    if not frame._fpBorder then return end
    for _, edge in ipairs(frame._fpBorder) do setColor(edge, color) end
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

-- Unified movable, ESC-closable dark-slate window with header bar and close button.
function T.Window(name, w, h, titleText, opts)
    opts = opts or {}
    local f = CreateFrame("Frame", name, UIParent)
    f:SetSize(w, h)
    f:SetPoint("CENTER")
    f:SetFrameStrata(opts.strata or "DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
    if name then tinsert(UISpecialFrames, name) end

    T.Backdrop(f, T.C.BG, T.C.BORDER_MED, T.C.ACCENT)

    local hdr = CreateFrame("Frame", nil, f)
    hdr:SetPoint("TOPLEFT", 1, -3)
    hdr:SetPoint("TOPRIGHT", -1, -3)
    hdr:SetHeight(34)
    local hbg = hdr:CreateTexture(nil, "BACKGROUND")
    hbg:SetAllPoints()
    setColor(hbg, T.C.HEADER_BG)
    local hdiv = T.Divider(hdr)
    hdiv:SetPoint("BOTTOMLEFT"); hdiv:SetPoint("BOTTOMRIGHT")
    f.header = hdr

    local title = hdr:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("LEFT", 14, 0)
    title:SetText(titleText or "")
    title:SetTextColor(0.95, 0.96, 0.98)
    f.title = title

    f.close = T.CloseButton(f)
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

    local fontObj = opts.small and "GameFontHighlightSmall" or "GameFontHighlight"
    local fs = b:CreateFontString(nil, "OVERLAY", fontObj)
    fs:SetPoint("LEFT", 5, 0)
    fs:SetPoint("RIGHT", -5, 0)
    fs:SetJustifyH(opts.align or "CENTER")
    fs:SetWordWrap(false)
    b:SetFontString(fs)
    if text then fs:SetText(text) end

    b._baseBg = baseBg
    b._baseBorder = baseBorder
    b._active = false
    b._disabled = false

    local function syncVisual()
        if b._disabled then
            setColor(b._fpBg, T.C.BTN_DISABLED)
            T.SetBorderColor(b, T.C.BORDER)
            fs:SetTextColor(0.48, 0.50, 0.56)
        elseif b._active then
            setColor(b._fpBg, T.C.BTN_ACTIVE)
            T.SetBorderColor(b, T.C.ACCENT_BORDER)
            fs:SetTextColor(0.25, 1.0, 0.66)
        else
            setColor(b._fpBg, b._baseBg)
            T.SetBorderColor(b, b._baseBorder)
            if opts.primary then
                fs:SetTextColor(0.88, 1.0, 0.94)
            else
                fs:SetTextColor(0.92, 0.93, 0.96)
            end
        end
    end

    function b:SetActive(v)
        self._active = v and true or false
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
    setColor(fill, T.C.ACCENT)
    fill:Hide()
    cb._fill = fill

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

-- Slim emerald progress bar (e.g., profession skill 207 / 300).
function T.ProgressBar(parent, w, h)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetSize(w or 200, h or 6)
    T.Backdrop(bar, { 0.04, 0.05, 0.08, 0.95 }, T.C.BORDER)
    local fill = bar:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMLEFT", 1, 1)
    fill:SetWidth(1)
    setColor(fill, T.C.ACCENT)
    bar._fill = fill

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

-- Gently tone down default UIPanelScrollFrameTemplate scrollbar alpha.
function T.StyleScrollBar(scroll)
    local sb = scroll and (scroll.ScrollBar or (scroll.GetName and scroll:GetName() and _G[scroll:GetName() .. "ScrollBar"]))
    if sb and sb.SetAlpha then sb:SetAlpha(0.75) end
end
