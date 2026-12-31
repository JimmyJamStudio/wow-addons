-- EZGG Offline Visual UI Simulator (LuaJIT)
-- Executes REAL EZGG UI Lua files (Theme.lua, Dungeons.lua, DungeonData.lua, Secrets.lua,
-- Attune.lua, Tweaks.lua, etc.) with a WoW Frame/Anchor layout solver and exports resolved
-- pixel bounding boxes + styles + text + layout warnings to JSON for PNG/HTML rendering.
--
-- Usage:
--   luajit EZGG/tools/ui-sim.lua <addonDir> <outJson> [windowKey]
--   windowKey: "dungeons" | "dungeons_sets" | "dungeons_attune" | "secrets" | "tracker" | "alerts" | "all"

local dir     = arg[1] or "EZGG/addon/EZGG"
local outPath = arg[2] or "EZGG/dist/previews/ui-dump.json"
local target  = arg[3] or "all"

---------------------------------------------------------------------------
-- 1. Minimal JSON serializer
---------------------------------------------------------------------------
local function jsonEsc(s)
    s = tostring(s or "")
    s = s:gsub("\\", "\\\\"):gsub('"', '\\"'):gsub("\n", "\\n"):gsub("\r", "\\r"):gsub("\t", "\\t")
    return '"' .. s .. '"'
end

local function toJSON(v)
    local t = type(v)
    if t == "nil" then return "null"
    elseif t == "boolean" then return v and "true" or "false"
    elseif t == "number" then
        if v ~= v or v == math.huge or v == -math.huge then return "0" end
        return string.format("%.4g", v)
    elseif t == "string" then return jsonEsc(v)
    elseif t == "table" then
        local isArr, n = true, #v
        for k in pairs(v) do
            if type(k) ~= "number" or k < 1 or k > n or math.floor(k) ~= k then
                isArr = false; break
            end
        end
        if isArr and (n > 0 or next(v) == nil) then
            local parts = {}
            for i = 1, n do parts[i] = toJSON(v[i]) end
            return "[" .. table.concat(parts, ",") .. "]"
        else
            local parts = {}
            for k, val in pairs(v) do
                parts[#parts + 1] = jsonEsc(k) .. ":" .. toJSON(val)
            end
            return "{" .. table.concat(parts, ",") .. "}"
        end
    end
    return "null"
end

---------------------------------------------------------------------------
-- 2. WoW Font & Text Measurement Helpers
---------------------------------------------------------------------------
local FONT_SIZES = {
    GameFontNormalLarge    = 15,
    GameFontHighlightLarge = 15,
    GameFontNormal         = 12,
    GameFontHighlight      = 12,
    GameFontNormalSmall    = 11,
    GameFontHighlightSmall = 11,
    GameFontDisableSmall   = 10.5,
    GameFontDisable        = 11.5,
    ChatFontNormal         = 12,
}

local function stripWoWFormatting(s)
    if not s then return "" end
    s = tostring(s)
    s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    s = s:gsub("|T.-|t", "WW") -- approximate icon width (~2 chars)
    return s
end

local function estimateTextDims(text, fontSize, wrapWidth, wordWrap)
    local plain = stripWoWFormatting(text)
    if plain == "" then return 0, fontSize + 2 end
    local charW = fontSize * 0.56
    local lineH = math.ceil(fontSize * 1.32)
    local totalLines = 0
    local maxLineW = 0
    for line in (plain .. "\n"):gmatch("(.-)\n") do
        local rawW = #line * charW
        if wordWrap and wrapWidth and wrapWidth > 10 and rawW > wrapWidth then
            local charsPerLine = math.max(1, math.floor(wrapWidth / charW))
            local wrapped = math.max(1, math.ceil(#line / charsPerLine))
            totalLines = totalLines + wrapped
            maxLineW = math.max(maxLineW, wrapWidth)
        else
            totalLines = totalLines + 1
            maxLineW = math.max(maxLineW, rawW)
        end
    end
    return math.ceil(maxLineW), math.max(lineH, totalLines * lineH)
end

---------------------------------------------------------------------------
-- 3. WoW Frame / Region / Anchor Simulator
---------------------------------------------------------------------------
local nextId = 0
local allFrames = {}

local function makeWidget(kind, name, parent, template)
    nextId = nextId + 1
    local w = {
        _id       = nextId,
        _kind     = kind,
        _name     = name,
        _template = template,
        _parent   = parent,
        _children = {},
        _regions  = {},
        _points   = {},
        _scripts  = {},
        _shown    = true,
        _alpha    = 1,
        _w        = nil,
        _h        = nil,
        _level    = (parent and (parent._level or 1) + 1) or 1,
        _strata   = (parent and parent._strata) or "MEDIUM",
        _layer    = "ARTWORK",
        _text     = "",
        _fontSize = 12,
        _fontObj  = "GameFontHighlight",
        _color    = nil, -- {r,g,b,a} for texture or text
        _tex      = nil,
        _justifyH = "LEFT",
        _justifyV = "MIDDLE",
        _wordWrap = true,
        _checked  = false,
        _enabled  = true,
    }
    if parent then
        if kind == "Texture" or kind == "FontString" then
            parent._regions[#parent._regions + 1] = w
        else
            parent._children[#parent._children + 1] = w
        end
    end
    allFrames[#allFrames + 1] = w
    if name and name ~= "" then _G[name] = w end

    function w:GetName() return self._name end
    function w:GetObjectType() return self._kind end
    function w:GetParent() return self._parent end
    function w:SetParent(p) self._parent = p end
    function w:SetSize(width, height) self._w, self._h = width, height end
    function w:SetWidth(width) self._w = width end
    function w:SetHeight(height) self._h = height end
    -- Absolute edges are unresolved until collectTree computes anchors.
    function w:GetTop() end
    function w:GetBottom() end
    function w:GetRight() end
    function w:GetWidth() return self._w or 0 end
    function w:GetHeight() return self._h or 0 end
    function w:ClearAllPoints() self._points = {} end
    function w:SetAllPoints(rel)
        rel = rel or self._parent
        self._points = {
            { pt = "TOPLEFT",     rel = rel, rpt = "TOPLEFT",     ox = 0, oy = 0 },
            { pt = "BOTTOMRIGHT", rel = rel, rpt = "BOTTOMRIGHT", ox = 0, oy = 0 },
        }
    end
    function w:SetPoint(pt, a, b, c, d)
        local rel, rpt, ox, oy
        if type(a) == "table" then
            rel = a
            if type(b) == "string" then
                rpt, ox, oy = b, c or 0, d or 0
            else
                rpt, ox, oy = pt, b or 0, c or 0
            end
        elseif type(a) == "string" then
            rel = _G[a] or self._parent
            if type(b) == "string" then
                rpt, ox, oy = b, c or 0, d or 0
            else
                rpt, ox, oy = pt, b or 0, c or 0
            end
        else
            rel, rpt, ox, oy = self._parent, pt, a or 0, b or 0
        end
        self._points[#self._points + 1] = { pt = pt, rel = rel, rpt = rpt, ox = ox, oy = oy }
    end
    function w:GetPoint(idx)
        local p = self._points[idx or 1]
        if not p then return nil end
        return p.pt, p.rel, p.rpt, p.ox, p.oy
    end
    function w:Show() self._shown = true end
    function w:Hide() self._shown = false end
    function w:SetShown(v) self._shown = v and true or false end
    function w:IsShown() return self._shown end
    function w:IsVisible()
        local cur = self
        while cur do
            if not cur._shown then return false end
            cur = cur._parent
        end
        return true
    end
    function w:SetAlpha(a) self._alpha = a or 1 end
    function w:GetAlpha() return self._alpha end
    function w:SetFrameStrata(s) self._strata = s end
    function w:GetFrameStrata() return self._strata end
    function w:SetFrameLevel(l) self._level = l end
    function w:GetFrameLevel() return self._level end
    function w:SetClampedToScreen() end
    function w:SetMovable() end
    function w:SetResizable() end
    function w:SetUserPlaced() end
    function w:EnableMouse() end
    function w:EnableMouseWheel() end
    function w:SetMotionScriptsWhileDisabled() end
    function w:EnableKeyboard() end
    function w:RegisterForDrag() end
    function w:RegisterForClicks() end
    function w:SetHitRectInsets() end
    function w:SetScript(ev, fn) self._scripts[ev] = fn end
    function w:HookScript(ev, fn)
        local prev = self._scripts[ev]
        self._scripts[ev] = function(...)
            if prev then prev(...) end
            if fn then fn(...) end
        end
    end
    function w:GetScript(ev) return self._scripts[ev] end
    function w:Click()
        if self._scripts.OnClick then self._scripts.OnClick(self, "LeftButton") end
    end
    function w:SetEnabled(v) self._enabled = v and true or false end
    function w:Enable() self._enabled = true end
    function w:Disable() self._enabled = false end
    function w:IsEnabled() return self._enabled end
    function w:SetChecked(v) self._checked = v and true or false end
    function w:GetChecked() return self._checked end
    function w:SetFontString(fs) self._fs = fs end
    function w:GetFontString() return self._fs end
    function w:SetFontObject() end
    function w:SetNormalFontObject() end
    function w:SetHighlightFontObject() end
    function w:SetDisabledFontObject() end
    function w:SetText(t)
        self._text = tostring(t or "")
        if self._fs then self._fs._text = self._text end
    end
    function w:GetText() return self._text end
    function w:SetTextColor(r, g, b, a)
        self._color = { r or 1, g or 1, b or 1, a or 1 }
    end
    function w:GetFont() return nil end
    function w:SetFont(_, size, flags)
        if size then self._fontSize = size end
        self._fontFlags = flags
    end
    function w:SetShadowOffset() end
    function w:SetShadowColor() end
    function w:SetJustifyH(j) self._justifyH = j or "LEFT" end
    function w:SetJustifyV(j) self._justifyV = j or "MIDDLE" end
    function w:SetWordWrap(v) self._wordWrap = v and true or false end
    function w:SetNonSpaceWrap() end
    function w:SetMaxLines(n) self._maxLines = n end
    function w:GetStringWidth()
        local tw = estimateTextDims(self._text, self._fontSize, nil, false)
        return tw
    end
    function w:GetStringHeight()
        local wrapW = self._w
        if not wrapW and self._parent and self._parent._w then
            local lx, rx
            for _, p in ipairs(self._points) do
                if p.pt == "TOPLEFT" or p.pt == "LEFT" or p.pt == "BOTTOMLEFT" then
                    lx = (p.ox or 0)
                    if p.rel and p.rel ~= self._parent and p.rel._w then
                        lx = lx + p.rel._w + 10
                    end
                elseif p.pt == "RIGHT" or p.pt == "TOPRIGHT" or p.pt == "BOTTOMRIGHT" then
                    rx = self._parent._w + (p.ox or 0)
                end
            end
            if lx and rx and rx > lx + 20 then wrapW = rx - lx end
        end
        local _, th = estimateTextDims(self._text, self._fontSize, wrapW, self._wordWrap)
        return th
    end
    function w:SetColorTexture(r, g, b, a)
        self._color = { r or 0, g or 0, b or 0, a == nil and 1 or a }
        self._tex = nil
    end
    function w:GetTexture() return self._tex end
    function w:SetAttribute(key,value) self[key]=value end
    function w:SetDesaturated() end
    function w:SetTexture(tex)
        self._tex = tostring(tex or "")
        self._color = nil
    end
    function w:SetTexCoord(x1, x2, y1, y2)
        self._tc = { x1 or 0, x2 or 1, y1 or 0, y2 or 1 }
    end
    function w:SetVertexColor(r, g, b, a)
        self._vertexColor = { r or 1, g or 1, b or 1, a or 1 }
    end
    function w:SetRotation(rad) self._rot = rad or 0 end
    function w:SetBlendMode() end
    function w:ClearFocus() end
    function w:SetAutoFocus() end
    function w:SetTextInsets() end
    function w:SetNumeric() end
    function w:SetMaxLetters() end
    function w:SetMinMaxValues() end
    function w:SetValueStep() end
    function w:SetObeyStepOnDrag() end
    function w:SetValue(v) self._val = v end
    function w:GetValue() return self._val or 0 end
    function w:SetScrollChild(child)
        self._scrollChild = child
        if child then
            child._parent = self
            child._isScrollChild = true
        end
    end
    function w:SetVerticalScroll(v) self._vScroll = v or 0 end
    function w:GetVerticalScroll() return self._vScroll or 0 end
    function w:GetVerticalScrollRange() return 400 end
    function w:CreateTexture(tname, layer, _, sublevel)
        local t = makeWidget("Texture", tname, self)
        t._layer = layer or "ARTWORK"
        t._sublevel = sublevel or 0
        return t
    end
    function w:CreateFontString(fname, layer, fontObj)
        local fs = makeWidget("FontString", fname, self)
        fs._layer = layer or "OVERLAY"
        fs._fontObj = fontObj or "GameFontHighlight"
        fs._fontSize = FONT_SIZES[fs._fontObj] or 12
        if fs._fontObj == "GameFontDisableSmall" or fs._fontObj == "GameFontDisable" then
            fs._color = { 0.62, 0.66, 0.72, 1 }
        elseif fs._fontObj == "GameFontNormal" or fs._fontObj == "GameFontNormalLarge" or fs._fontObj == "GameFontNormalSmall" then
            fs._color = { 1.0, 0.82, 0.0, 1 }
        else
            fs._color = { 0.94, 0.95, 0.98, 1 }
        end
        return fs
    end

    -- If ScrollFrame with UIPanelScrollFrameTemplate, create a lightweight ScrollBar child
    if kind == "ScrollFrame" and name and template == "UIPanelScrollFrameTemplate" then
        local sb = makeWidget("Slider", name .. "ScrollBar", w)
        sb:SetPoint("TOPRIGHT", w, "TOPRIGHT", 16, -2)
        sb:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", 16, 2)
        sb:SetWidth(12)
        w.ScrollBar = sb
        local thumb = sb:CreateTexture(nil, "OVERLAY")
        thumb:SetSize(8, 36)
        thumb:SetColorTexture(0.25, 0.32, 0.42, 0.85)
        sb.ThumbTexture = thumb
        function sb:GetThumbTexture() return thumb end
        makeWidget("Button", name .. "ScrollBarScrollUpButton", sb):Hide()
        makeWidget("Button", name .. "ScrollBarScrollDownButton", sb):Hide()
    end

    return w
end

_G.tinsert = table.insert
_G.UISpecialFrames = {}
_G.UIParent = makeWidget("Frame", "UIParent", nil)
_G.UIParent:SetSize(1440, 900)
_G.UIParent._rect = { x = 0, y = 0, w = 1440, h = 900 }
_G.CreateFrame = function(kind, name, parent, template)
    return makeWidget(kind, name, parent or _G.UIParent, template)
end
_G.GameTooltip = makeWidget("GameTooltip", "GameTooltip", _G.UIParent)
_G.GameTooltip:Hide()
function _G.GameTooltip:SetOwner() end
function _G.GameTooltip:AddLine() end
function _G.GameTooltip:SetItemByID() end

---------------------------------------------------------------------------
-- 4. Anchor Layout Solver (WoW Y-up -> Screen Y-down pixels!)
---------------------------------------------------------------------------
local function anchorCoord(rect, pt)
    local cx, cy = rect.x + rect.w * 0.5, rect.y + rect.h * 0.5
    if pt == "TOPLEFT"     then return rect.x, rect.y end
    if pt == "TOP"         then return cx, rect.y end
    if pt == "TOPRIGHT"    then return rect.x + rect.w, rect.y end
    if pt == "LEFT"        then return rect.x, cy end
    if pt == "CENTER"      then return cx, cy end
    if pt == "RIGHT"       then return rect.x + rect.w, cy end
    if pt == "BOTTOMLEFT"  then return rect.x, rect.y + rect.h end
    if pt == "BOTTOM"      then return cx, rect.y + rect.h end
    if pt == "BOTTOMRIGHT" then return rect.x + rect.w, rect.y + rect.h end
    return rect.x, rect.y
end

local function solveRect(w, rects)
    if rects[w] then return rects[w] end
    if w == _G.UIParent then
        rects[w] = { x = 0, y = 0, w = 1440, h = 900 }
        return rects[w]
    end
    local pRect = (w._parent and solveRect(w._parent, rects)) or { x = 0, y = 0, w = 1440, h = 900 }

    -- ScrollChild anchors to TOPLEFT of its ScrollFrame
    if w._isScrollChild then
        local r = {
            x = pRect.x,
            y = pRect.y - (w._parent._vScroll or 0),
            w = w._w or pRect.w,
            h = w._h or pRect.h,
        }
        rects[w] = r
        return r
    end

    local left, right, top, bottom, cx, cy
    for _, a in ipairs(w._points) do
        local rRect = (a.rel and a.rel ~= w and solveRect(a.rel, rects)) or pRect
        local ax, ay = anchorCoord(rRect, a.rpt or a.pt)
        -- WoW: +ox is right, +oy is UP (so screen Y = ay - oy!)
        local px, py = ax + (a.ox or 0), ay - (a.oy or 0)
        local pt = a.pt
        if pt == "TOPLEFT" then left, top = px, py
        elseif pt == "TOPRIGHT" then right, top = px, py
        elseif pt == "BOTTOMLEFT" then left, bottom = px, py
        elseif pt == "BOTTOMRIGHT" then right, bottom = px, py
        elseif pt == "LEFT" then left, cy = px, py
        elseif pt == "RIGHT" then right, cy = px, py
        elseif pt == "TOP" then cx, top = px, py
        elseif pt == "BOTTOM" then cx, bottom = px, py
        elseif pt == "CENTER" then cx, cy = px, py
        end
    end

    local width = w._w
    if not width and left and right then width = right - left end
    if not width and w._kind == "FontString" then
        width = estimateTextDims(w._text, w._fontSize, nil, false)
    end
    width = width or 0

    local height = w._h
    if not height and top and bottom then height = bottom - top end
    if not height and w._kind == "FontString" then
        local _, th = estimateTextDims(w._text, w._fontSize, width > 0 and width or nil, w._wordWrap)
        height = th
    end
    height = height or 0

    -- If both left & right anchored, prefer spanned width
    if left and right and (right - left) > 0 then width = right - left end
    if top and bottom and (bottom - top) > 0 then height = bottom - top end

    local x = left or (right and (right - width)) or (cx and (cx - width * 0.5)) or pRect.x
    local y = top  or (bottom and (bottom - height)) or (cy and (cy - height * 0.5)) or pRect.y

    local r = { x = x, y = y, w = math.max(0, width), h = math.max(0, height) }
    rects[w] = r
    return r
end

---------------------------------------------------------------------------
-- 5. Export Frame Tree + Automated Layout Audit (clipping & overlaps!)
---------------------------------------------------------------------------
local function collectTree(root)
    local rects = {}
    local nodes = {}
    local warnings = {}

    local rootRect = solveRect(root, rects)
    local ox, oy = rootRect.x, rootRect.y

    -- Track z-order cleanly: background -> border -> artwork -> overlay -> children
    local LAYER_Z = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4, HIGHLIGHT = 99 }

    local function walk(w, effAlpha, clipBox)
        if not w._shown then return end
        local a = effAlpha * (w._alpha or 1)
        if a <= 0.01 then return end
        local r = solveRect(w, rects)
        local rx, ry = r.x - ox, r.y - oy

        -- Skip highlight textures (hover-only in WoW)
        if w._kind == "Texture" and w._layer == "HIGHLIGHT" then return end

        local myClip = clipBox
        if w._kind == "ScrollFrame" then
            myClip = { x = rx, y = ry, w = r.w, h = r.h, z = (w._level or 3) * 100 + 50 }
        end

        if w._kind == "Texture" then
            if w._color or w._tex then
                nodes[#nodes + 1] = {
                    kind   = "rect",
                    x      = rx, y = ry, w = r.w, h = r.h,
                    color  = w._color,
                    tex    = w._tex,
                    tc     = w._tc,
                    vc     = w._vertexColor,
                    rot    = w._rot,
                    alpha  = a,
                    z      = (w._parent and w._parent._level or 1) * 100 + (LAYER_Z[w._layer] or 3) * 10 + (w._sublevel or 0),
                    clip   = clipBox,
                }
            end
        elseif w._kind == "FontString" then
            if w._text and w._text ~= "" then
                local fsNode = {
                    kind     = "text",
                    x        = rx, y = ry, w = r.w, h = r.h,
                    text     = w._text,
                    fontSize = w._fontSize,
                    color    = w._color,
                    justifyH = w._justifyH,
                    wordWrap = w._wordWrap,
                    alpha    = a,
                    z        = (w._parent and w._parent._level or 1) * 100 + (LAYER_Z[w._layer] or 4) * 10 + (w._sublevel or 0),
                    clip     = clipBox,
                    parentId = w._parent and w._parent._id or 0,
                }
                nodes[#nodes + 1] = fsNode
                -- Audit: check if text overflows right edge of root window!
                if not clipBox and (rx + r.w > rootRect.w + 4 or rx < -4) then
                    warnings[#warnings + 1] = string.format("OVERFLOW: text '%s' at x=%.0f..%.0f exceeds window width %.0f",
                        stripWoWFormatting(w._text):sub(1, 36), rx, rx + r.w, rootRect.w)
                end
            end
        else
            -- Frame/Button: check if a child button overflows the root window horizontally
            if w ~= root and not clipBox and w._kind == "Button" and r.w > 0 then
                if rx + r.w > rootRect.w + 4 or rx < -4 then
                    warnings[#warnings + 1] = string.format("BUTTON_OVERFLOW: '%s' at x=%.0f..%.0f exceeds window width %.0f",
                        stripWoWFormatting(w._text ~= "" and w._text or (w._name or "btn")):sub(1, 30), rx, rx + r.w, rootRect.w)
                end
            end
            -- Walk regions first (sorted by layer + sublevel), then children
            local regs = {}
            for _, reg in ipairs(w._regions) do regs[#regs + 1] = reg end
            table.sort(regs, function(u, v)
                local lu, lv = (LAYER_Z[u._layer] or 3), (LAYER_Z[v._layer] or 3)
                if lu ~= lv then return lu < lv end
                return (u._sublevel or 0) < (v._sublevel or 0)
            end)
            for _, reg in ipairs(regs) do walk(reg, a, myClip) end

            if w._scrollChild then walk(w._scrollChild, a, myClip) end
            for _, ch in ipairs(w._children) do
                if ch ~= w._scrollChild then walk(ch, a, myClip) end
            end
        end
    end

    walk(root, 1, nil)

    -- Audit: check sibling FontStrings inside the same row/button for horizontal overlap!
    local byParent = {}
    for _, n in ipairs(nodes) do
        if n.kind == "text" and n.parentId then
            byParent[n.parentId] = byParent[n.parentId] or {}
            byParent[n.parentId][#byParent[n.parentId] + 1] = n
        end
    end
    for _, list in pairs(byParent) do
        for i = 1, #list do
            for j = i + 1, #list do
                local a, b = list[i], list[j]
                -- Use actual single-line visual width capped at box width
                local aw = math.min(a.w, estimateTextDims(a.text, a.fontSize, nil, false))
                local bw = math.min(b.w, estimateTextDims(b.text, b.fontSize, nil, false))
                local ax1 = (a.justifyH == "RIGHT") and (a.x + a.w - aw) or a.x
                local ax2 = ax1 + aw
                local bx1 = (b.justifyH == "RIGHT") and (b.x + b.w - bw) or b.x
                local bx2 = bx1 + bw
                local xOver = math.min(ax2, bx2) - math.max(ax1, bx1)
                local yOver = math.min(a.y + a.h, b.y + b.h) - math.max(a.y, b.y)
                if xOver > 4 and yOver > 4 then
                    warnings[#warnings + 1] = string.format("TEXT_OVERLAP (%.0fpx): '%s' <-> '%s'",
                        xOver, stripWoWFormatting(a.text):sub(1, 28), stripWoWFormatting(b.text):sub(1, 28))
                end
            end
        end
    end

    return {
        name     = root._name or "Window",
        width    = rootRect.w,
        height   = rootRect.h,
        nodes    = nodes,
        warnings = warnings,
    }
end

---------------------------------------------------------------------------
-- 6. Mock WoW Game State (Realistic Lv 56 Horde Hunter in WoW: Forever!)
---------------------------------------------------------------------------
local FP = {
    VERSION = "0.2.1",
    db = {
        dungeons    = { brd = true, kroldok = true },
        dungeonSets = { d1_hunter = true },
        attune      = { onyxia = true },
        secrets     = { pinned = { tashkal = true } },
    },
}
function FP:On() end
function FP:Print() end
function FP:Schedule(_, _, fn) if fn then fn() end end
function FP:Refresh() end

_G.UnitFactionGroup = function() return "Horde", "Horde" end
_G.UnitLevel        = function() return 56 end
_G.UnitClass        = function() return "Hunter", "HUNTER" end
_G.UnitName         = function() return "Jimmy" end
_G.IsInGroup        = function() return true end
_G.IsInRaid         = function() return false end
_G.UnitExists       = function() return false end

local doneQ = { [3906] = true, [4061] = true, [4062] = true, [94973] = true, [7044] = true }
local logQ  = { [4063] = true, [4134] = true, [94974] = true, [94975] = true, [4903] = true }
local qObjs = {
    [4063] = { { text = "Intact Elemental Core: 6/10", finished = false } },
    [4134] = { { text = "Lost Thunderbrew Recipe: 1/1", finished = true } },
    [94975] = { { text = "Cultist Ear: 9/15", finished = false } },
    [4903] = { { text = "Important Blackrock Documents: 1/1", finished = true } },
}
_G.C_QuestLog = {
    IsQuestFlaggedCompleted = function(id) return doneQ[id] == true end,
    GetLogIndexForQuestID   = function(id) return logQ[id] and 1 or nil end,
    IsOnQuest               = function(id) return logQ[id] == true end,
    GetQuestObjectives      = function(id) return qObjs[id] or {} end,
    IsComplete              = function(id) return id == 4134 or id == 4903 end,
}
local bagItems = { [16677] = 1, [16681] = 1, [16674] = 1, [278265] = 1 }
_G.C_Item = {
    GetItemCount = function(id) return bagItems[id] or 0 end,
    GetItemIconByID = function() return 134400 end,
}
_G.GetItemCount = function(id) return bagItems[id] or 0 end
_G.TomTom = { AddWaypoint = function() end }

---------------------------------------------------------------------------
-- 7. Load Real EZGG Modules & Capture Snapshots
---------------------------------------------------------------------------
assert(loadfile(dir .. "/Theme.lua"))("EZGG", FP)
assert(loadfile(dir .. "/Waypoint.lua"))("EZGG", FP)
assert(loadfile(dir .. "/Market.lua"))("EZGG", FP)
assert(loadfile(dir .. "/MarketUI.lua"))("EZGG", FP)
assert(loadfile(dir .. "/Attune.lua"))("EZGG", FP)
assert(loadfile(dir .. "/Dungeons.lua"))("EZGG", FP)
assert(loadfile(dir .. "/DungeonData.lua"))("EZGG", FP)
assert(loadfile(dir .. "/Secrets.lua"))("EZGG", FP)
assert(loadfile(dir .. "/Tweaks.lua"))("EZGG", FP)

local snapshots = {}

local function snap(key, label, frame)
    if not frame then return end
    local data = collectTree(frame)
    data.key = key
    data.label = label
    snapshots[#snapshots + 1] = data
end

if target == "all" or target == "buttons" then
    assert(loadfile(dir .. "/Macros.lua"))("EZGG",FP)
    assert(loadfile(dir .. "/Buttons.lua"))("EZGG",FP)
    FP.db.windowSkin="forged"
    FP.Buttons.Add()
    FP.Macros.Show("buttons")
    snap("buttons","Floating button manager",_G.EZGGMacros)
    _G.EZGGMacros:Hide()
end

if target == "all" or target == "raid" then
    local oldItems,oldInfo=FP.Items,C_Item.GetItemInfoInstant
    C_Item.GetItemInfoInstant=function(id) return id,nil,nil,nil,nil,6,3 end
    FP.Items={CountAll=function() return {[13446]=7,[13452]=2,[2516]=900} end,
        BagIDs=function() return {} end, WantedAmmo=function() return 3 end, AmmoLabel=function() return "Bullets" end}
    _G.GetInventoryItemID=function(_,slot) if slot~=17 then return slot end end
    local ench={[18]=664,[1]=2543,[2]=904,[15]=7667,[5]=1891,[9]=1887,[10]=8206,[8]=904,[16]=1892}
    _G.GetInventoryItemLink=function(_,slot) return "item:1:"..(ench[slot] or "")..":" end
    _G.GetInventoryItemDurability=function() return 72,100 end
    local oldPrice=FP.Market and FP.Market.Price
    if FP.Market then FP.Market.Price=function(id) return ({[13446]=48000,[13444]=61000,[250072]=9500,[13452]=85000,[250943]=31000,[2516]=3})[id],0,id==2516 end end
    assert(loadfile(dir .. "/RaidData.lua"))("EZGG",FP)
    assert(loadfile(dir .. "/Raid.lua"))("EZGG",FP)
    _G.LoggingCombat=function() return true end
    assert(loadfile(dir .. "/CombatLog.lua"))("EZGG",FP)
    FP.db.combatLog={auto=true}
    FP.db.windowSkin="forged"
    FP.Raid.Toggle()
    FP.Raid.Update()
    snap("raid_min","Raid minimum",_G.EZGGRaidPrep)
    FP.db.raidPrep.full=true
    FP.Raid.Update()
    snap("raid","Raid readiness",_G.EZGGRaidPrep)
    FP.Raid.Toggle()
    FP.Items,C_Item.GetItemInfoInstant=oldItems,oldInfo
    if FP.Market then FP.Market.Price=oldPrice end
    _G.GetInventoryItemID,_G.GetInventoryItemLink,_G.GetInventoryItemDurability=nil,nil,nil
    _G.LoggingCombat=nil
end

if target == "all" or target == "dungeons" then
    FP.db.windowSkin = "forged"
    FP.Dungeons.Show("brd")
    if FP.Theme.ApplyAllWindowSkins then FP.Theme.ApplyAllWindowSkins() end
    FP.Dungeons.Update()
    snap("dungeons_brd_forged", "Dungeons — Emerald Forged", _G.EZGGDungeons)

    FP.db.windowSkin = "atmospheric"
    if FP.Theme.ApplyAllWindowSkins then FP.Theme.ApplyAllWindowSkins() end
    FP.Dungeons.Update()
    snap("dungeons_brd_atmo", "Dungeons — Atmospheric Glass", _G.EZGGDungeons)

    FP.db.windowSkin = "forged"
    if FP.Theme.ApplyAllWindowSkins then FP.Theme.ApplyAllWindowSkins() end
end
if target == "all" or target == "secrets" then
    FP.db.windowSkin = "forged"
    FP.Secrets.Show("tashkal")
    if FP.Theme.ApplyAllWindowSkins then FP.Theme.ApplyAllWindowSkins() end
    FP.Secrets.Update()
    snap("secrets_tashkal_forged", "Secrets — Emerald Forged", _G.EZGGSecretsFrame)
end
if target == "all" or target == "waypoint" then
    _G.GetPlayerFacing = function() return 0 end
    _G.CreateVector2D = function(x, y) return { x = x, y = y, GetXY = function(s) return s.x, s.y end } end
    _G.C_Map = {
        GetBestMapForUnit = function() return 2482 end,
        GetPlayerMapPosition = function() return CreateVector2D(0.49, 0.78) end,
        GetWorldPosFromMapPos = function(_, v) return 1, CreateVector2D((0.5 - v.y) * 1000, (0.5 - v.x) * 1000) end,
        GetMapInfo = function() return { name = "Mount Hyjal" } end,
    }
    FP.Waypoint.Add(2482, 47.5, 74.5, { title = "Corrupted Cat Figurine", multi = true, quiet = true })
    FP.Waypoint.Add(2482, 48.2, 72.1, { title = "Figurine Spot #2", multi = true, quiet = true })
    FP.Waypoint.Tick()
    snap("waypoint_arrow", "EZGG Built-In Emerald Waypoint Arrow", _G.EZGGWaypointArrow)
end
if target == "all" or target == "market" then
    local nowTS = 1796800000
    local DAY = 86400
    _G.time = function() return nowTS end
    _G.GetRealmName = function() return "Forever" end
    local seriesPlague = { 16200, 15800, 16500, 15100, 14800, 15900, 14500, 13800, 14200, 12900, 11800, 10900, 10200, 9600 }
    local volsPlague   = { 42, 48, 38, 52, 55, 44, 60, 68, 58, 72, 81, 88, 92, 104 }
    local seriesLotus  = { 440000, 455000, 448000, 460000, 472000, 465000, 490000, 510000, 535000, 560000, 590000, 630000 }
    local volsLotus    = { 14, 12, 15, 11, 10, 12, 9, 8, 7, 6, 5, 4 }
    for i, p in ipairs(seriesPlague) do
        FP.Market.RecordItemSnapshot(13466, "Plaguebloom", 134218, 1, { p, p + 800 }, volsPlague[i], 14, nowTS - (#seriesPlague - i) * DAY)
    end
    for i, p in ipairs(seriesLotus) do
        FP.Market.RecordItemSnapshot(13468, "Black Lotus", 134206, 2, { p, p + 12000 }, volsLotus[i], 4, nowTS - (#seriesLotus - i) * DAY)
    end
    FP.Market.RecordItemSnapshot(13464, "Golden Sansam", 134221, 1, { 6800, 7400 }, 92, 18, nowTS - DAY)
    FP.Market.RecordItemSnapshot(13464, "Golden Sansam", 134221, 1, { 4400, 5100 }, 118, 22, nowTS)
    FP.Market.RecordItemSnapshot(12359, "Thorium Bar", 133218, 1, { 8900, 9200 }, 160, 24, nowTS - DAY)
    FP.Market.RecordItemSnapshot(12359, "Thorium Bar", 133218, 1, { 8500, 9000 }, 175, 26, nowTS)
    FP.Market.SetWatched(13466, true)
    FP.Market.SetWatched(13468, true)
    FP.db.windowSkin = "forged"
    FP.MarketUI.Show(13466)
    if FP.Theme.ApplyAllWindowSkins then FP.Theme.ApplyAllWindowSkins() end
    FP.MarketUI.Update()
    snap("market_chart", "EZGG Market — Price & Volume Stock Chart", _G.EZGGMarketFrame)

    -- Several scans a day: the 48H view plots one point per scanned hour.
    local intraday = { 10400, 10100, 9900, 10600, 11200, 10800, 9700, 9500, 9800 }
    for i, p in ipairs(intraday) do
        FP.Market.RecordItemSnapshot(13466, "Plaguebloom", 134218, 1, { p, p + 600 }, 90 + i * 2, 14, nowTS - (#intraday - i) * 5 * 3600)
    end
    local function pickRange(days)
        for _, f in ipairs(allFrames) do
            if f._days == days then f:Click() end
        end
    end
    pickRange(0)
    snap("market_48h", "EZGG Market — 48 hour view (several scans a day)", _G.EZGGMarketFrame)
    pickRange(14)

    -- A full scan's worth of items: the All list must scroll to the last one.
    for i = 1, 300 do
        FP.Market.RecordItemSnapshot(50000 + i, string.format("Scan Item %03d", i), 134400, 1, { 1000 + i, 1100 + i }, 10, 2, nowTS)
    end
    for _, tb in ipairs(allFrames) do
        if tb._tkey == "all" then tb:Click() end
    end
    local sc = _G.EZGGMarketSideScroll
    sc:SetVerticalScroll(304 * 39)
    sc._scripts.OnVerticalScroll(sc, 304 * 39)
    local all = FP.Market.Radar().all
    local lastName = all[#all].name
    local lastShown = false
    for _, r in ipairs(allFrames) do
        if r.title and r.price and r:IsShown() and (r.title:GetText() or ""):find(lastName, 1, true) then lastShown = true end
    end
    if not lastShown then print("WARNING: market All list did not reach its last item (" .. lastName .. ")") end
    snap("market_all_end", "EZGG Market — All list scrolled to the end", _G.EZGGMarketFrame)
end
-- Only on request: it loads the whole recipe database.
if target == "lookup" then
    _G.GetLocale = function() return "enUS" end
    _G.GetBuildInfo = function() return "1.60.1", "1", "", 16001 end
    _G.time = function() return 1796800000 end
    _G.GetRealmName = function() return "Forever" end
    _G.StaticPopupDialogs = _G.StaticPopupDialogs or {}
    local libs = dir .. "/libs/"
    assert(loadfile(libs .. "LibStub/LibStub.lua"))()
    for l in io.lines(libs .. "LibProfessionDB/LibProfessionDB.xml") do
        local f = l:match('file="([^"]+)"')
        if f and (f:find("_core", 1, true) or f:find("enUS", 1, true) or not f:find("Data", 1, true)) then
            assert(loadfile(libs .. "LibProfessionDB/" .. f:gsub("\\", "/")))("EZGG", {})
        end
    end
    local names = { [14344] = "Large Brilliant Shard", [12811] = "Righteous Orb", [16204] = "Illusion Dust",
        [16203] = "Greater Eternal Essence", [11176] = "Dream Dust", [11178] = "Large Radiant Shard",
        [8831] = "Purple Lotus", [18256] = "Imbued Vial", [20748] = "Brilliant Mana Oil" }
    _G.C_Item.GetItemNameByID = function(id) return names[id] end
    _G.GetItemInfo = function(id) return names[id], nil, 1 end
    local price = { [14344] = 52000, [12811] = 148000, [16204] = 9500, [16203] = 61000, [11176] = 4200, [20748] = 99000 }
    for id, p in pairs(price) do
        FP.Market.RecordItemSnapshot(id, names[id], 134400, 1, { id == 12811 and 125000 or math.floor(p*1.1) }, 42, 8, 1796799000-86400)
        FP.Market.RecordItemSnapshot(id, names[id], 134400, 1, { p, p + 500 }, 40, 8, 1796799000)
    end
    _G.GetProfessions = function() return 1, 2, nil, nil, 3 end
    _G.GetProfessionInfo = function(i)
        local t = ({ { "Leatherworking", 165 }, { "Skinning", 393 }, { "Cooking", 185 } })[i]
        return t[1], 134400, 300, 300, 0, 0, t[2], 0
    end
    FP.db.windowSkin = "forged"
    FP.db.bank = { all = {} }
    FP.Items = { BagIDs = function() return {} end, CountAll = function() return {} end, Icon = function() end }
    FP.Money = FP.Market.FormatGold
    for _, f in ipairs({ "Crafting", "SourceFixes", "Goals", "Profit", "CraftUI" }) do
        assert(loadfile(dir .. "/" .. f .. ".lua"))("EZGG", FP)
    end
    FP.Crafting.ItemSummary = function() return "" end   -- reads a hidden game tooltip
    FP.CraftUI.ShowLookup("")
    snap("lookup_start", "Recipe Costs: nothing typed yet", _G.EZGGCrafting)
    FP.CraftUI.ShowLookup("crusader")
    snap("lookup_search", "Recipe Costs: search every profession", _G.EZGGCrafting)
    local function findRow(kind)
        for _, r in ipairs(allFrames) do
            if r.kind == kind and r:IsShown() then return r end
        end
    end
    FP.CraftUI.ShowLookup("enchant weapon crusader")
    local recipe = assert(findRow("lookup"))
    recipe.craft:Click()
    local mat = assert(findRow("material"))
    snap("lookup_mats", "Material prices for a recipe", EZGGCrafting)
    mat:Click()
    assert(EZGGMarketFrame.hdr.marketItem == mat.itemTip)
    EZGGMarketFrame:Hide()
    recipe.craft:Click()
    FP.CraftUI.ShowLookup("stats")
    snap("lookup_effect", "Recipe Costs: search by effect", _G.EZGGCrafting)
    FP.CraftUI.lookupProf = 333
    for _, f in ipairs(allFrames) do
        if f._ph and f.hint then f:SetText("") end
    end
    FP.CraftUI.Update()
    snap("lookup_browse", "Recipe Costs: browse Enchanting by slot", _G.EZGGCrafting)
    FP.Goals.Set(333, 20034, 1)
    -- Raid Tier 1: from the shortcut, then the same sets on top of All Recipes.
    local realClass = _G.UnitClass
    _G.UnitClass = function() return "Shaman", "SHAMAN" end
    -- A leatherworker at Honored who picked hands.
    local realUnlocks = FP.Crafting.TierUnlocks
    local nextStep = FP.Crafting.TIER_STEPS[3]
    FP.Crafting.TierUnlocks = function()
        return { standing = 6, slots = { Legs = { state = "open" }, Hands = { state = "open" },
            Shoulders = { state = "locked", step = nextStep }, Feet = { state = "locked", step = nextStep } } }
    end
    FP.CraftUI.ShowRaid()
    snap("raid_tier", "Crafting: Raid Tier 1", _G.EZGGCrafting)
    FP.Crafting.TierUnlocks = realUnlocks
    FP.db.craftView = "all"
    FP.CraftUI.Update()
    snap("raid_tier_all", "Crafting: All Recipes, tier sets on top", _G.EZGGCrafting)
    _G.UnitClass = realClass
    FP.db.craftView = "plan"
    FP.CraftUI.ShowGoals()
    snap("lookup_queue", "Queue: an enchant's materials", _G.EZGGCrafting)
    for _, data in ipairs({
        {8167,"Turtle Scale",390,285,2483}, {2589,"Linen Cloth",20,15,25557},
        {2592,"Wool Cloth",179,158,13286}, {14256,"Felcloth",7697,17400,284},
        {4306,"Silk Cloth",500,690,3600}, {2319,"Medium Leather",300,305,170},
    }) do
        for day=0,7 do
            local p = day == 7 and data[4] or (data[3] + (day%3 - 1)*math.floor(data[3]/10))
            FP.Market.RecordItemSnapshot(data[1],data[2],134400,1,{p},data[5],4,time()-(7-day)*86400)
        end
    end
    -- Check the profit view independently of the Recipe Costs list.
    FP.db.learned = {[165]={[10511]=true}}
    FP.Market.RecordItemSnapshot(4304,"Thick Leather",134400,1,{950},500,3,time()-86400)
    FP.Market.RecordItemSnapshot(4304,"Thick Leather",134400,1,{1000},500,3,time())
    names[8343] = "Heavy Silken Thread"
    EZGGMarketDB.vendor = {[8343]=2000}
    FP.Market.RecordItemSnapshot(8189,"Turtle Scale Breastplate",134400,2,{17500},8,3,time())
    FP.db.craftView = "profit"
    FP.CraftUI.ShowTab(165)
    local profit = assert(findRow("profit"))
    profit.craft:Click()
    assert(findRow("material").itemTip == 4304)
    snap("profit_mats", "Profit with the Turtle Scale comparison expanded", EZGGCrafting)
    assert(loadfile(dir .. "/UI.lua"))("EZGG", FP)
    FP.MarketUI.ShowFarm()
    local market = EZGGMarketFrame
    snap("farm_rises", "Farming materials", market)
    local function choose(key, value)
        market.filters[key]:Click()
        local menu = assert(EZGGPickList)
        assert(menu:IsShown())
        local n = 0
        for _, entry in ipairs(menu.entries) do
            if not entry.header and not entry.divider then n = n + 1 end
            if entry.value == value then menu.buttons[n]:Click(); return end
        end
        error("Missing menu option " .. value)
    end
    assert(FP.Market.MaterialMove(FP.Market.Summary(market.hdr.marketItem)) > 0)
    choose("direction", "down")
    assert(market.hdr.marketItem == 8167, "a sub-5s material can lead the drops")
    assert(market.insight.body:GetText():find("Hinterlands") and market.insight.body:GetText():find("Previous scan day"))
    snap("farm_drops", "Farm price drops", market)
    assert(market.kpiAvg.lbl:GetText()=="USUAL (14D)")
    assert(market.kpiAvg.val:GetText()==FP.Market.FormatGold(390))
    assert(market.canvas.avgLbl:GetText():find(FP.Market.FormatGold(390),1,true))
    for _, order in ipairs({"change","price","cheap","supply","scarce","name","value"}) do
        choose("order", order)
        assert(FP.Market.MaterialMove(FP.Market.Summary(market.hdr.marketItem)) < 0)
        for _, row in ipairs(allFrames) do
            if row.badge and row.price and row.marketItem and row:IsShown() then
                local item = FP.Market.Summary(row.marketItem)
                assert(FP.Market.MaterialMove(item) < 0)
                local price = order == "value" and FP.Market.FarmValue(item.curMin) or item.curMin
                assert(row.price:GetText() == FP.Market.FormatGold(price))
            end
        end
    end
    choose("direction", "all")
    assert(market.hdr.marketItem == 12811)
    FP.MarketUI.ShowFarm("turtle")
    choose("direction", "up")
    assert(not market.hdr.marketItem and market.sideEmpty:GetText():find("All mats"))
    for _, word in ipairs({"linen", "wool", "turtle", "medium leather"}) do
        FP.MarketUI.ShowFarm(word)
        assert(market.hdr.title:GetText():lower():find(word,1,true), word)
    end
end

if target == "all" or target == "tweaks" then
    if FP.Tweaks and FP.Tweaks.Show then
        FP.db.windowSkin = "forged"
        FP.Tweaks.Show()
        if FP.Theme.ApplyAllWindowSkins then FP.Theme.ApplyAllWindowSkins() end
        snap("tweaks_forged", "Tweaks — Emerald Forged", _G.EZGGTweaks)
    end
end

if target == "all" or target == "tracker" then
    FP.Crafting = {
        Inventory = function() return {}, {} end,
        TrackerCooldownLines = function()
            return { "Refined Deeprock Salt" }, { "salt" }, { { section = true } }
        end,
    }
    FP.db.tracker = { size = { 410, 600 }, groupByDest = false }
    StaticPopupDialogs = {}
    FP.db.goals = {}
    FP.db.windowSkin = "forged"
    local log = {
        { title = "Alterac Valley", isHeader = true },
        { title = "Proving Grounds", questID = 9001, level = 60 },
        { title = "The Battle for Alterac", questID = 9002, level = 60 },
        { title = "Arathi Basin", isHeader = true },
        { title = "The Battle for Arathi Basin", questID = 9003, level = 60 },
    }
    qObjs[9001] = { { text = "Frostwolf Banner: 0/1", finished = false } }
    qObjs[9002] = { { text = "Defeat Vanndar Stormpike.", finished = false } }
    C_QuestLog.GetNumQuestLogEntries = function() return #log, 3 end
    C_QuestLog.GetInfo = function(i) return log[i] end
    GetRealZoneText = function() return "Alterac Valley" end
    IsInInstance = function() return true, "pvp" end
    assert(loadfile(dir .. "/Goals.lua"))("EZGG", FP)
    FP.Goals.Update()
    snap("tracker_pvp", "Obsidian tracker — battleground focus", _G.EZGGGoalTracker)
end

if target == "all" or target == "alerts" then
    local before = GetTime
    local tick = 100
    GetTime = function() return tick end
    FP.db.alertStyle = "banner"
    FP.Theme.TestAlert()
    tick = tick + 0.25
    local banner = EZGGAlertBanner
    banner:GetScript("OnUpdate")(banner)
    snap("alert_quest", "Quest turn-in", banner)
    FP.ScreenAlert("Mooncloth is ready to craft", nil, "craft")
    FP.ScreenAlert("Loot the supply chest", 10, "loot")
    snap("alert_stack", "Priority and grouping", banner)
    GetTime = before
end

if target == "all" or target == "news" then
    assert(loadfile(dir .. "/News.lua"))("EZGG", FP)
    FP.News.Show(true)
    snap("news", "What's new card after an update", _G.EZGGNewsWindow)
end

-- Run first-use interactions separately from the full advanced settings layout.
if target == "all" or target == "welcome" or target == "settings" then
    _G.StaticPopupDialogs = _G.StaticPopupDialogs or {}
    _G.UISpecialFrames = _G.UISpecialFrames or {}
    _G.tinsert = _G.tinsert or table.insert
    assert(loadfile(dir .. "/UI.lua"))("EZGG", FP)
    FP.db.tracker = {hideBlizzTracker=true}
    FP.db.keep = {on=true}
    FP.db.minimap = {shown=true}
    local events = {}
    function FP:On(event, cb) events[event] = cb end
    assert(loadfile(dir .. "/Discovery.lua"))("EZGG", FP)
    FP.db.windowSkin = "forged"
    if target ~= "settings" then
        FP.UI.ShowWelcome()
        snap("welcome_hunter", "Welcome screen for a new hunter", _G.EZGGWelcome)
        _G.EZGGWelcome:Hide()
        _G.EZGGWelcome:GetScript("OnHide")()
        assert(FP.db.welcomed)
        FP.Goals = {
            QuestLogCount=function() return 12,40 end, List=function() return {{}} end,
            Shopping=function() return {} end, Summary=function() return 5,2 end,
        }
        FP.Crafting = {ProfessionCooldowns=function() return {{readyInBags=true},{}} end}
        for _, w in pairs(FP.Theme._hubWindows) do w:Hide() end
        FP.db.lastHubTab = nil
        FP.UI.ToggleHub()
        local home = assert(EZGGHome)
        assert(home:IsShown() and FP.db.lastHubTab == "home")
        snap("home", "Home for a level 56 hunter", home)
        FP.UI.StartTour()
        home.nextBtn:Click()
        assert(home.heading:GetText():find("2 / 5"))
        snap("tour", "Quick tour", home)
        home.prev:Click()
        home.skip:Click()
        assert(not home.prev:IsShown())
        home:Hide()
        local printed = 0
        function FP:Print() printed = printed+1 end
        events.QUEST_ACCEPTED("QUEST_ACCEPTED")
        events.QUEST_ACCEPTED("QUEST_ACCEPTED")
        assert(printed == 1)
        FP.db.hideTips = true
        events.TRADE_SKILL_SHOW("TRADE_SKILL_SHOW")
        assert(printed == 1)
        local p = CreateFrame("Frame", nil, UIParent)
        p:SetSize(740, 500)
        local options = {body=p, scroll=CreateFrame("ScrollFrame", nil, p)}
        local dest
        local simple = FP.UI.BuildSimpleOptions(options, function(_, section) dest=section end)
        simple.refresh()
        snap("simple", "Simple settings", p)
        local input = simple._children[1]
        input:SetText("arrow")
        input:GetScript("OnTextChanged")(input)
        snap("search", "Search results", p)
        input:GetScript("OnEnterPressed")(input)
        assert(dest == "secHUD")
    end
    if target == "settings" then
        function FP:Refresh() self.UI.UpdateOptions() end
        FP.UI.ShowOptions("simple")
        snap("settings_simple", "Simple settings in the Hub", EZGGOptions)
        local input = EZGGOptions.simple._children[1]
        local function searchFor(query)
            input:SetText(query)
            input:GetScript("OnTextChanged")(input)
        end
        for _, query in ipairs({"party sync", "fishing", "mount", "loot", "buyback", "arrow", "travel gear"}) do
            searchFor(query)
            assert(EZGGOptions.simple._children[4]:IsShown(), query)
        end
        searchFor("no-match[%")
        assert(not EZGGOptions.simple._children[4]:IsShown())
        searchFor("mount button")
        input:GetScript("OnEnterPressed")(input)
        assert(EZGGOptions.mountRow:IsShown() and not EZGGOptions.simple:IsShown())
        snap("settings_mount", "Settings: Mount & UI tab on a hunter", _G.EZGGOptions)
    end
end

local f = assert(io.open(outPath, "w"))
f:write(toJSON({ snapshots = snapshots }))
f:close()

print(string.format("Exported %d UI snapshots to %s", #snapshots, outPath))
for _, s in ipairs(snapshots) do
    print(string.format("  %-20s %dx%d  (%d draw nodes, %d warnings)", s.key, s.width, s.height, #s.nodes, #s.warnings))
    for _, w in ipairs(s.warnings) do
        print("    WARN: " .. w)
    end
end
