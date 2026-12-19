-- EZGG: Auto Shot timer for hunters. A bar that runs from one Auto Shot to the next:
--   * green while an Aimed Shot started now still finishes before the next Auto Shot is due,
--   * amber after that: an Aimed Shot now would hold up your Auto Shot, so use instant shots.
-- The timing comes from the game (PLAYER_SWING, the same event ForeverAuras' swing timer uses),
-- not from the combat log, so it works in raids. A swing the game marks secret is skipped.
-- The Aimed Shot cast time is read live (haste from Quick Shots and Rapid Fire counts), or
-- measured from your last cast. Off by default; /ezgg shot turns it on; move it in Edit Mode.
local _, FP = ...
local ST = {}
FP.ShotTimer = ST

local RANGED = 2            -- PLAYER_SWING swingType for the ranged slot (0 main hand, 1 off hand)
local W, H = 200, 16
local LINGER = 0.6          -- seconds the bar stays after a swing ends, out of combat
local AIMED_ID = 19434      -- Aimed Shot (rank 1): its name, in your language
local GREEN = { 0.20, 0.85, 0.45 }
local AMBER = { 0.95, 0.65, 0.15 }

local function plain(v) if issecretvalue and issecretvalue(v) then return nil end return v end
local function num(v) v = plain(v); return type(v) == "number" and v or nil end
local function now() return (GetTime and GetTime()) or 0 end

function ST.Config()
    FP.db.shotTimer = FP.db.shotTimer or {}
    local c = FP.db.shotTimer
    -- Off for everyone until it's confirmed that casts delay Auto Shot on Forever (guides say
    -- they no longer do). Hunters who had it on get it switched off once; /ezgg shot turns it on.
    if not c.offUntilChecked then
        c.enabled = false
        c.offUntilChecked = true
    end
    return c
end

local swing          -- { start, dur }
local measured       -- seconds, the last Aimed Shot cast you made
local preview

---------------------------------------------------------------------------
-- Timing
---------------------------------------------------------------------------
local aimedName
local function aimedShotName()
    if aimedName then return aimedName end
    if C_Spell and C_Spell.GetSpellName then
        local ok, n = pcall(C_Spell.GetSpellName, AIMED_ID)
        n = ok and plain(n) or nil
        if type(n) == "string" and n ~= "" then aimedName = n; return n end
    end
    return "Aimed Shot"
end

-- Aimed Shot's cast time right now, in seconds: the spell's own (hasted) cast time, else the
-- last one you cast. nil when neither is known.
function ST.AimedCast()
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, aimedShotName())
        local ms = ok and type(info) == "table" and num(info.castTime) or nil
        if ms and ms > 0 then return ms / 1000 end
    end
    return measured
end

-- Where you are in a swing: "aimed" (an Aimed Shot started now finishes in time), "instant"
-- (it wouldn't), or nil when no swing is running. Also returns the seconds left and the safe
-- window (seconds after the Auto Shot during which Aimed Shot is safe).
function ST.Phase(elapsed, dur, cast)
    if not (elapsed and dur and dur > 0) or elapsed > dur then return nil end
    local safe = cast and math.max(0, dur - cast) or nil
    local phase = (safe and elapsed < safe) and "aimed" or "instant"
    return phase, dur - elapsed, safe
end

function ST.OnSwing(duration, swingType)
    duration, swingType = num(duration), num(swingType)
    if swingType ~= RANGED or not duration or duration <= 0 or duration > 10 then return end
    swing = { start = now(), dur = duration }
    ST.Show()
end

function ST.OnCastStart()
    if not UnitCastingInfo then return end
    local ok, name, _, _, startMS, endMS = pcall(UnitCastingInfo, "player")
    if not ok then return end
    name, startMS, endMS = plain(name), num(startMS), num(endMS)
    if name == aimedShotName() and startMS and endMS and endMS > startMS then
        measured = (endMS - startMS) / 1000
    end
end

function ST.Current()
    if preview then return preview end
    return swing
end

---------------------------------------------------------------------------
-- The bar
---------------------------------------------------------------------------
local bar

local function build()
    if bar or not CreateFrame then return bar end
    local T = FP.Theme
    local f = CreateFrame("Frame", "EZGGShotTimer", UIParent)
    f:SetSize(W, H)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    if T and T.Backdrop then T.Backdrop(f, T.C.HUD_BG, T.C.BORDER_MED) end
    local tex = (T and T.MEDIA and T.MEDIA.BAR_FILL) or "Interface\\TargetingFrame\\UI-StatusBar"

    f.zone = f:CreateTexture(nil, "BACKGROUND", nil, 1)     -- the safe window, faint green
    f.zone:SetPoint("TOPLEFT", 1, -1)
    f.zone:SetPoint("BOTTOMLEFT", 1, 1)
    f.zone:SetColorTexture(GREEN[1], GREEN[2], GREEN[3], 0.18)

    f.fill = f:CreateTexture(nil, "BORDER")
    f.fill:SetPoint("TOPLEFT", 1, -1)
    f.fill:SetPoint("BOTTOMLEFT", 1, 1)
    f.fill:SetTexture(tex)

    f.mark = f:CreateTexture(nil, "ARTWORK")                -- where the safe window ends
    f.mark:SetSize(2, H)
    f.mark:SetColorTexture(1, 1, 1, 0.75)

    f.label = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.label:SetPoint("LEFT", 6, 0)
    f.time = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.time:SetPoint("RIGHT", -6, 0)

    f:SetScript("OnUpdate", function(self, el)
        self._t = (self._t or 0) + (el or 0)
        if self._t < 0.02 then return end
        self._t = 0
        ST.Update()
    end)
    f:Hide()
    bar = f
    if FP.Layout and FP.Layout.ApplyHUD then FP.Layout.ApplyHUD("shotTimer", f) else f:SetPoint("CENTER", UIParent, "CENTER", 0, -180) end
    return f
end

local function inCombat() return (InCombatLockdown and InCombatLockdown()) or (UnitAffectingCombat and plain(UnitAffectingCombat("player"))) or false end

function ST.Show()
    if not (FP.db and ST.Config().enabled) and not preview then return end
    local f = build()
    if f then f:Show(); ST.Update() end
end

function ST.Update()
    if not bar then return end
    local s = ST.Current()
    local t = now()
    if not s then bar:Hide(); return end
    local elapsed = t - s.start
    local cast = s.cast or ST.AimedCast()
    local phase, left, safe = ST.Phase(elapsed, s.dur, cast)
    local inner = W - 2
    if not phase then
        -- Between swings: keep the bar a moment, longer in combat (the next shot is coming).
        if preview then s.start = t; return end
        if elapsed > s.dur + (inCombat() and 3 or LINGER) then bar:Hide(); swing = nil; return end
        bar.fill:SetWidth(inner)
        bar.fill:SetVertexColor(0.35, 0.38, 0.45, 0.8)
        bar.label:SetText("|cff8a909eAuto Shot|r")
        bar.time:SetText("")
        return
    end
    local frac = math.min(1, elapsed / s.dur)
    bar.fill:SetWidth(math.max(1, inner * frac))
    local c = (phase == "aimed") and GREEN or AMBER
    bar.fill:SetVertexColor(c[1], c[2], c[3], 0.9)
    if safe and safe > 0 then
        local x = inner * math.min(1, safe / s.dur)
        bar.zone:SetWidth(math.max(1, x))
        bar.zone:Show()
        bar.mark:ClearAllPoints()
        bar.mark:SetPoint("LEFT", bar, "LEFT", 1 + x - 1, 0)
        bar.mark:Show()
    else
        bar.zone:Hide()
        bar.mark:Hide()
    end
    if phase == "aimed" then
        bar.label:SetText("|cff33f29e" .. aimedShotName() .. " now|r")
    else
        bar.label:SetText("|cffffc040Instant shots|r")
    end
    bar.time:SetText(string.format("%.1f", left))
end

function ST.Toggle()
    local c = ST.Config()
    c.enabled = not c.enabled
    if not c.enabled and bar then bar:Hide() end
    FP:Print(c.enabled
        and "Auto Shot timer on. Green: start Aimed Shot now and it won't delay your Auto Shot. Amber: use instant shots. Move it with |cffffffff/ezgg move|r."
        or "Auto Shot timer off. |cffffffff/ezgg shot|r turns it back on.")
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
FP:On("PLAYER_SWING", function(_, duration, swingType) ST.OnSwing(duration, swingType) end)
FP:On("UNIT_SPELLCAST_START", function() ST.OnCastStart() end, "player")
FP:On("PLAYER_ENTERING_WORLD", function() swing = nil; if bar then bar:Hide() end end)

if FP.Layout and FP.Layout.RegisterHUD then
    FP.Layout.RegisterHUD({
        key = "shotTimer",
        label = "EZGG: Auto Shot timer",
        defaultPoint = { "CENTER", "CENTER", 0, -180 },
        frameName = "EZGGShotTimer",
        getFrame = function() return build() end,
        preview = function()
            preview = { start = now(), dur = 2.9, cast = 1.8 }
            ST.Show()
        end,
        endPreview = function()
            preview = nil
            if bar and not swing then bar:Hide() end
        end,
    })
end
