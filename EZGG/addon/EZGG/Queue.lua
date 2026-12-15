local _, FP = ...

---------------------------------------------------------------------------
-- Queue pop timers: when a battleground or arena queue pops (or a Dungeon
-- Finder group is ready), a bar counts down the time left to accept, one bar
-- per invite. Click a bar to press the game's own Enter button for it.
--
-- Accepting is a protected action: only Blizzard's code may do it. So the
-- click goes through a secure button that presses the Enter button on the
-- game's popup. Secure buttons can't be shown, hidden or moved during combat,
-- so a pop that arrives mid-fight shows its timer but takes clicks only once
-- the fight is over (the game's popup works the whole time).
---------------------------------------------------------------------------
local Q = {}
FP.Queue = Q

local MAX_ROWS = 4
local ROW_W, ROW_H, ROW_GAP = 250, 24, 3
local DEFAULT_BG_SECS = 80     -- used only if the game won't say how long is left
local LFG_SECS = 40
local WARN_AT = 15             -- a warning sound with this many seconds left

local function cfg()
    FP.db.queuePop = FP.db.queuePop or {}
    local c = FP.db.queuePop
    if c.shown == nil then c.shown = true end
    if c.sound == nil then c.sound = true end
    return c
end
Q.Config = cfg

local function secret(v) return issecretvalue and issecretvalue(v) end
local function now() return GetTime and GetTime() or 0 end
local function inCombat() return InCombatLockdown and InCombatLockdown() end

-- Kinds of invite: colour and icon for each.
local KINDS = {
    av    = { color = { 0.45, 0.65, 1.00 }, icon = "Interface\\Icons\\INV_Jewelry_Necklace_21" },
    wsg   = { color = { 0.30, 0.85, 0.40 }, icon = "Interface\\Icons\\INV_Misc_Rune_07" },
    ab    = { color = { 1.00, 0.80, 0.25 }, icon = "Interface\\Icons\\INV_Jewelry_Amulet_07" },
    arena = { color = { 0.95, 0.35, 0.30 }, icon = "Interface\\Icons\\INV_Sword_48" },
    lfg   = { color = { 0.65, 0.55, 1.00 }, icon = "Interface\\Icons\\INV_Misc_GroupNeedMore" },
    bg    = { color = { 0.20, 0.95, 0.62 } },
}
Q.KINDS = KINDS

local function kindOf(name)
    local n = (name or ""):lower()
    if n:find("alterac") then return "av" end
    if n:find("warsong") then return "wsg" end
    if n:find("arathi") then return "ab" end
    if n:find("arena") or n:find("ring of") or n:find("nagrand") or n:find("blade") or n:find("ruins of") then return "arena" end
    return "bg"
end
Q.KindOf = kindOf

local function factionIcon()
    local f = UnitFactionGroup and UnitFactionGroup("player")
    return f == "Alliance" and "Interface\\Icons\\INV_BannerPVP_02" or "Interface\\Icons\\INV_BannerPVP_01"
end

local function fmt(secs)
    secs = math.max(0, math.floor(secs + 0.5))
    return string.format("%d:%02d", math.floor(secs / 60), secs % 60)
end
Q.Format = fmt

---------------------------------------------------------------------------
-- What's popped
---------------------------------------------------------------------------
-- pops[key] = { key, index (queue number) or "lfg", name, kind, endAt, total, warned }
local pops = {}
Q.pops = pops
local previewing = false

local function maxQueues()
    local n = GetMaxBattlefieldID and GetMaxBattlefieldID()
    if type(n) ~= "number" or secret(n) or n < 1 then
        n = type(MAX_BATTLEFIELD_QUEUES) == "number" and MAX_BATTLEFIELD_QUEUES or 3
    end
    return math.min(n, 6)
end

local function portSecondsLeft(i)
    if not GetBattlefieldPortExpiration then return nil end
    local ok, v = pcall(GetBattlefieldPortExpiration, i)
    if not ok or type(v) ~= "number" or secret(v) or v <= 0 then return nil end
    if v > 600 then v = v / 1000 end   -- some clients give milliseconds
    return v
end

function Q.Scan()
    if not GetBattlefieldStatus then return end
    local seen = {}
    for i = 1, maxQueues() do
        local ok, status, name = pcall(GetBattlefieldStatus, i)
        if ok and not secret(status) and status == "confirm" then
            if secret(name) then name = nil end
            local key = "bg" .. i
            seen[key] = true
            local p = pops[key]
            local left = portSecondsLeft(i)
            if not p then
                left = left or DEFAULT_BG_SECS
                p = { key = key, index = i, name = name or "Battleground", kind = kindOf(name),
                      endAt = now() + left, total = math.max(left, 1) }
                pops[key] = p
                Q.Popped(p)
            else
                if name then p.name = name; p.kind = kindOf(name) end
                if left then p.endAt = now() + left end
            end
        end
    end
    for key, p in pairs(pops) do
        if type(p.index) == "number" and not seen[key] then pops[key] = nil end
    end
    Q.Refresh()
end

function Q.LFGShow()
    local name
    if GetLFGProposal then
        local ok, exists, _, _, _, nm = pcall(GetLFGProposal)
        if ok and exists and not secret(nm) then name = nm end
    end
    local p = { key = "lfg", index = "lfg", name = name or "Dungeon Finder", kind = "lfg",
                endAt = now() + LFG_SECS, total = LFG_SECS }
    local isNew = not pops.lfg
    pops.lfg = p
    if isNew then Q.Popped(p) end
    Q.Refresh()
end

function Q.LFGDone()
    pops.lfg = nil
    Q.Refresh()
end

function Q.Popped(p)
    if not cfg().shown then return end
    if FlashClientIcon then pcall(FlashClientIcon) end
end

function Q.Sorted()
    local list = {}
    for _, p in pairs(pops) do list[#list + 1] = p end
    table.sort(list, function(a, b)
        local ai = type(a.index) == "number" and a.index or 99
        local bi = type(b.index) == "number" and b.index or 99
        return ai < bi
    end)
    return list
end

---------------------------------------------------------------------------
-- Finding the game's Enter button for an invite
---------------------------------------------------------------------------
local function shown(f) return f and f.IsShown and f:IsShown() end

-- The Enter button on the game's popup for this invite, or nil when it isn't
-- clear which popup belongs to it (then the bar says to use the popup).
function Q.EnterButtonFor(p, howMany)
    if p.index == "lfg" then
        local d = LFGDungeonReadyDialog
        return (d and d.enterButton) or _G.LFGDungeonReadyDialogEnterButton
    end
    local i = p.index
    -- Popup-style invite ("Enter Battle"), one per queue: its data is the queue number.
    for n = 1, (STATICPOPUP_NUMDIALOGS or 4) do
        local sp = _G["StaticPopup" .. n]
        if shown(sp) and sp.which == "CONFIRM_BATTLEFIELD_ENTRY" and (sp.data == i or (sp.data == nil and howMany == 1)) then
            return sp.button1 or _G["StaticPopup" .. n .. "Button1"]
        end
    end
    -- The PvP ready dialog shows one invite at a time and remembers which.
    local d = PVPReadyDialog
    if d then
        local eb = d.enterButton or _G.PVPReadyDialogEnterButton
        local ai = d.activeIndex
        if eb and (ai == i or (ai == nil and howMany == 1)) then return eb end
    end
    return nil
end

---------------------------------------------------------------------------
-- The bars
---------------------------------------------------------------------------
local holder
local rows = {}
local T

local function sizeHolder()
    if holder then holder:SetSize(ROW_W, MAX_ROWS * ROW_H + (MAX_ROWS - 1) * ROW_GAP) end
end

local function buildHolder()
    if holder then return holder end
    T = FP.Theme
    local f = CreateFrame("Frame", "EZGGQueueBars", UIParent)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    holder = f
    sizeHolder()
    f:SetScript("OnUpdate", function(self, elapsed)
        self._t = (self._t or 0) + (elapsed or 0)
        if self._t < 0.1 then return end
        self._t = 0
        Q.Tick()
    end)
    if FP.Layout then FP.Layout.ApplyHUD("queueBars", f) else f:SetPoint("TOP", UIParent, "TOP", 0, -320) end
    return f
end

-- The secure button that does the clicking. It isn't anchored to the bar (a
-- secure frame anchored to ours would lock ours in combat): it's placed over
-- the bar by screen position whenever we're out of combat.
local function buildClicker(row, n)
    local c = CreateFrame("Button", "EZGGQueueEnter" .. n, UIParent, "SecureActionButtonTemplate")
    c:SetFrameStrata("DIALOG")
    c:RegisterForClicks("LeftButtonUp")
    c:SetAttribute("useOnKeyDown", false)
    c:SetAttribute("type", "click")
    c:Hide()
    local hl = c:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.12)
    c:SetScript("OnEnter", function(self) Q.ShowTooltip(self, row) end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return c
end

local function buildRow(n)
    if rows[n] then return rows[n] end
    local h = buildHolder()
    local r = CreateFrame("Button", nil, h)
    r:SetSize(ROW_W, ROW_H)
    r:SetPoint("TOP", h, "TOP", 0, -(n - 1) * (ROW_H + ROW_GAP))
    T.Backdrop(r, T.C.HUD_BG, T.C.ACCENT_BORDER, T.C.ACCENT)
    r:RegisterForClicks("LeftButtonUp")

    r.fill = r:CreateTexture(nil, "BORDER")
    r.fill:SetPoint("TOPLEFT", 1, -1)
    r.fill:SetPoint("BOTTOMLEFT", 1, 1)
    r.fill:SetTexture(T.MEDIA and T.MEDIA.BAR_FILL or "Interface\\TargetingFrame\\UI-StatusBar")

    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(ROW_H - 4, ROW_H - 4)
    r.icon:SetPoint("LEFT", 2, 0)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    r.time = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.time:SetPoint("RIGHT", -6, 0)
    r.time:SetJustifyH("RIGHT")

    r.label = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.label:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
    r.label:SetPoint("RIGHT", r.time, "LEFT", -6, 0)
    r.label:SetJustifyH("LEFT")
    r.label:SetWordWrap(false)

    -- Clicked when the secure button isn't over it (in combat, or no popup found).
    r:SetScript("OnClick", function(self)
        local p = self.pop
        if not p or p.preview then return end
        if inCombat() then
            FP:Print("Use the game's popup to enter " .. p.name .. " during a fight. The EZGG bar takes clicks again after it.")
        else
            FP:Print("Use the Enter button on the game's popup for " .. p.name .. ".")
        end
    end)
    r:SetScript("OnEnter", function(self) Q.ShowTooltip(self, self) end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)

    r.clicker = buildClicker(r, n)
    rows[n] = r
    return r
end
Q.rows = rows

-- Put the secure button over its bar and point it at the right Enter button.
-- Only out of combat; in combat it's left as it was.
local function syncClicker(r, howMany)
    local c = r.clicker
    if not c or inCombat() then return end
    local p = r:IsShown() and r.pop
    local target = p and not p.preview and Q.EnterButtonFor(p, howMany)
    if not target then
        c:SetAttribute("clickbutton", nil)
        c:Hide()
        r.clickable = false
        return
    end
    c:SetAttribute("clickbutton", target)
    local rs = r:GetEffectiveScale() or 1
    local us = UIParent:GetEffectiveScale() or 1
    local left, top = r:GetLeft(), r:GetTop()
    if not (left and top) then c:Hide(); r.clickable = false; return end
    local k = rs / us
    c:ClearAllPoints()
    c:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left * k, top * k)
    c:SetSize(r:GetWidth() * k, r:GetHeight() * k)
    c:Show()
    r.clickable = true
end

local function paintRow(r, p, t)
    local kind = KINDS[p.kind] or KINDS.bg
    local col = kind.color
    local left = math.max(0, p.endAt - t)
    local frac = math.max(0, math.min(1, left / math.max(p.total or 1, 1)))
    local inner = math.max(1, (r:GetWidth() or ROW_W) - 2)
    if frac <= 0 then r.fill:Hide() else
        r.fill:SetWidth(math.max(2, inner * frac))
        r.fill:SetVertexColor(col[1], col[2], col[3], 0.55)
        r.fill:Show()
    end
    r.icon:SetTexture(kind.icon or factionIcon())
    r.label:SetText(p.name)
    local warn = left <= WARN_AT
    r.time:SetText(warn and ("|cffff5a4a" .. fmt(left) .. "|r") or fmt(left))
    if T and T.SetBorderColor then
        T.SetBorderColor(r, warn and { 1, 0.35, 0.29, 1 } or { col[1], col[2], col[3], 1 })
    end
end

-- Temporarily clear the ready dialog without anchoring to a Blizzard
-- frame or overwriting the player's HUD placement. Dialog geometry can
-- arrive a frame after LFG_PROPOSAL_SHOW.
local displaced
local function avoidReadyDialog(count)
    local d = LFGDungeonReadyDialog
    if count == 0 or not pops.lfg or not d or not d:IsShown() or (FP.Layout and FP.Layout.active) then
        if displaced then
            displaced = nil
            if FP.Layout then FP.Layout.ApplyHUD("queueBars",holder)
            else holder:ClearAllPoints(); holder:SetPoint("TOP",UIParent,"TOP",0,-320) end
        end
        return
    end
    local x,y = d:GetLeft(),d:GetTop()
    local l,t = holder:GetLeft(),holder:GetTop()
    if not (x and y and l and t) then return end
    local parent = UIParent:GetEffectiveScale()
    local ds,hs = d:GetEffectiveScale()/parent, holder:GetEffectiveScale()/parent
    x,y,l,t = x*ds,y*ds,l*hs,t*hs
    local w,h = d:GetWidth()*ds,d:GetHeight()*ds
    local width,height = ROW_W*hs,holder:GetHeight()*hs
    local gap = 16
    if not displaced and (l+width <= x-gap or l >= x+w+gap or t <= y-h-gap
        or t-(math.min(count,MAX_ROWS)*(ROW_H+ROW_GAP)-ROW_GAP)*hs >= y+gap) then return end
    local cx,top = x+w/2,y-h-gap
    if top < height then
        top = y+gap+height
        if top > UIParent:GetHeight() then
            cx = x+w+gap+width/2
            if cx+width/2 > UIParent:GetWidth() then cx=x-gap-width/2 end
            top = y
        end
    end
    if displaced and displaced.x==cx and displaced.y==top and displaced.scale==hs then return end
    displaced = {x=cx,y=top,scale=hs}
    holder:ClearAllPoints()
    holder:SetPoint("TOP",UIParent,"BOTTOMLEFT",cx/hs,top/hs)
end

function Q.Tick()
    local t = now()
    local list = Q.Sorted()
    for _, p in ipairs(list) do
        local left = p.endAt - t
        if left <= -2 and not p.preview then
            pops[p.key] = nil          -- ran out; the game drops it from the queue
        elseif left <= WARN_AT and not p.warned and not p.preview then
            p.warned = true
            if cfg().sound and PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then
                pcall(PlaySound, SOUNDKIT.RAID_WARNING)
            end
        end
    end
    list = Q.Sorted()
    local visible = cfg().shown and list or {}
    -- Show the holder first: the click buttons need the bars' screen positions.
    if holder then
        if #visible > 0 then holder:Show() else holder:Hide() end
        avoidReadyDialog(#visible)
    end
    for n = 1, MAX_ROWS do
        local p = visible[n]
        local r = rows[n]
        if p then
            r = buildRow(n)
            r.pop = p
            paintRow(r, p, t)
            r:Show()
        elseif r then
            r.pop = nil
            r:Hide()
        end
        if r then syncClicker(r, #visible) end
    end
end

function Q.Refresh()
    if not FP.db then return end
    if next(pops) and cfg().shown then buildHolder() end
    if holder then Q.Tick() end
end

function Q.ShowTooltip(owner, r)
    local p = r.pop
    if not p then return end
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    GameTooltip:AddLine(p.name, 1, 0.82, 0.25)
    if p.preview then
        GameTooltip:AddLine("Example invite: real ones appear here when a queue pops.", 0.85, 0.88, 0.94, true)
    else
        GameTooltip:AddLine(fmt(math.max(0, p.endAt - now())) .. " left to accept.", 0.85, 0.88, 0.94)
        if r.clickable then
            GameTooltip:AddLine("Click: enter", 1, 1, 1)
        elseif inCombat() then
            GameTooltip:AddLine("In combat: use the game's popup to enter. This bar takes clicks again after the fight.", 1, 0.82, 0.25, true)
        else
            GameTooltip:AddLine("Use the Enter button on the game's popup.", 1, 0.82, 0.25, true)
        end
    end
    GameTooltip:Show()
end

-- A sample bar to see and place it: /ezgg queue test, and the HUD mover.
function Q.Preview(on, secs)
    previewing = on and true or false
    if on then
        pops.preview = { key = "preview", index = 98, name = "Warsong Gulch (example)", kind = "wsg",
                         endAt = now() + (secs or 60), total = secs or 60, preview = true }
    else
        pops.preview = nil
    end
    Q.Refresh()
end

function Q.Status()
    local list = Q.Sorted()
    local real = 0
    for _, p in ipairs(list) do if not p.preview then real = real + 1 end end
    if not cfg().shown then
        FP:Print("Queue pop timers are off. Turn them on under HUD & Widgets in the EZGG menu.")
    elseif real == 0 then
        FP:Print("Queue pop timers are on. A bar counts down each battleground, arena or Dungeon Finder invite; click it to enter. /ezgg queue test shows an example.")
    else
        for _, p in ipairs(list) do
            if not p.preview then FP:Print(p.name .. ": " .. fmt(math.max(0, p.endAt - now())) .. " left to accept.") end
        end
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
FP:On("UPDATE_BATTLEFIELD_STATUS", function() Q.Scan() end)
FP:On("PLAYER_ENTERING_WORLD", function() FP:Schedule("queuepop", 0.5, Q.Scan) end)
FP:On("LFG_PROPOSAL_SHOW", function() Q.LFGShow() end)
FP:On("LFG_PROPOSAL_FAILED", function() Q.LFGDone() end)
FP:On("LFG_PROPOSAL_SUCCEEDED", function() Q.LFGDone() end)
-- After a fight: put the click buttons back over their bars.
FP:On("PLAYER_REGEN_ENABLED", function() if holder then Q.Tick() end end)

-- The PvP dialog can switch which invite it shows; follow it.
local hooked = false
local function hookDialogs()
    if hooked then return end
    if PVPReadyDialog and PVPReadyDialog.HookScript then
        hooked = true
        PVPReadyDialog:HookScript("OnShow", function() if holder then Q.Tick() end end)
    end
end
FP:On("PLAYER_ENTERING_WORLD", hookDialogs)

if FP.Layout then
    FP.Layout.RegisterHUD({
        key = "queueBars",
        label = "EZGG: Queue pop timers",
        -- Below the alert banner (TOP -209), clear of the middle of the screen.
        defaultPoint = { "TOP", "TOP", 0, -320 },
        frameName = "EZGGQueueBars",
        getFrame = function() return buildHolder() end,
        preview = function() Q.Preview(true, 80) end,
        endPreview = function() Q.Preview(false) end,
    })
end

---------------------------------------------------------------------------
-- Battleground rep bar: entering a battleground switches the reputation bar
-- to that battleground's faction. While you're inside (and after you leave),
-- EZGG puts back the faction you were watching before, or none. If you were
-- already watching a battleground faction when you went in, it's left alone.
---------------------------------------------------------------------------
local BG_FACTIONS = {
    [729] = true, [730] = true,   -- Frostwolf Clan, Stormpike Guard
    [889] = true, [890] = true,   -- Warsong Outriders, Silverwing Sentinels
    [509] = true, [510] = true,   -- The League of Arathor, The Defilers
}
local BG_FACTION_NAMES = {
    ["Frostwolf Clan"] = true, ["Stormpike Guard"] = true,
    ["Warsong Outriders"] = true, ["Silverwing Sentinels"] = true,
    ["The League of Arathor"] = true, ["League of Arathor"] = true, ["The Defilers"] = true,
}
Q.BG_FACTIONS = BG_FACTIONS

local function pvpCfg()
    FP.db.pvp = FP.db.pvp or {}
    if FP.db.pvp.hideRep == nil then FP.db.pvp.hideRep = true end
    return FP.db.pvp
end
Q.PvPConfig = pvpCfg

-- The watched faction: id, name (either may be nil); nothing watched gives nil, nil.
function Q.Watched()
    if C_Reputation and C_Reputation.GetWatchedFactionData then
        local ok, d = pcall(C_Reputation.GetWatchedFactionData)
        if ok then
            if type(d) == "table" and d.factionID and d.factionID ~= 0 and not secret(d.factionID) then
                return d.factionID, d.name
            end
            return nil, nil
        end
    end
    if GetWatchedFactionInfo then
        local ok, name, _, _, _, _, id = pcall(GetWatchedFactionInfo)
        if ok and name and not secret(name) then return (id ~= 0) and id or nil, name end
    end
    return nil, nil
end

local function isBGFaction(id, name)
    return (id and BG_FACTIONS[id]) or (name and BG_FACTION_NAMES[name]) or false
end
Q.IsBGFaction = isBGFaction

local function watchID(id)
    if C_Reputation and C_Reputation.SetWatchedFactionByID then
        if pcall(C_Reputation.SetWatchedFactionByID, id) then return true end
    end
    -- Older clients: find its row in the reputation list.
    local num = (C_Reputation and C_Reputation.GetNumFactions and C_Reputation.GetNumFactions()) or (GetNumFactions and GetNumFactions()) or 0
    for i = 1, num do
        local fid
        if C_Reputation and C_Reputation.GetFactionDataByIndex then
            local d = C_Reputation.GetFactionDataByIndex(i)
            fid = d and d.factionID
        elseif GetFactionInfo then
            fid = select(14, GetFactionInfo(i))
        end
        if fid == id then
            local set = (C_Reputation and C_Reputation.SetWatchedFactionByIndex) or SetWatchedFactionIndex
            return set and pcall(set, i) or false
        end
    end
    return false
end

local function unwatch()
    if C_Reputation and C_Reputation.SetWatchedFactionByIndex and pcall(C_Reputation.SetWatchedFactionByIndex, 0) then return true end
    if SetWatchedFactionIndex and pcall(SetWatchedFactionIndex, 0) then return true end
    return false
end

local wasInBG = false
local fixingRep = false

local function inBG() return FP.UI and FP.UI.InPvPMatch and FP.UI.InPvPMatch() or false end

-- Put the rep bar back on the faction watched outside battlegrounds (or none).
local function restoreRep(c)
    fixingRep = true
    if c.lastWatched then watchID(c.lastWatched) else unwatch() end
    fixingRep = false
end

function Q.FixRepBar()
    if not FP.db or fixingRep then return end
    local c = pvpCfg()
    local id, name = Q.Watched()
    -- Watching a battleground faction before you went in: you picked it, leave it.
    local chosen = c.lastWatched and isBGFaction(c.lastWatched, nil)
    if inBG() then
        wasInBG = true
        if c.hideRep and not chosen and isBGFaction(id, name) then restoreRep(c) end
        return
    end
    if wasInBG then
        wasInBG = false
        if c.hideRep and not chosen and isBGFaction(id, name) then
            restoreRep(c)
            id = Q.Watched()
        end
    end
    -- Outside: remember what you watch, for next time.
    c.lastWatched = id or false
end

FP:On("UPDATE_FACTION", function() FP:Schedule("bgrep", 0.3, Q.FixRepBar) end)
for _, ev in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" }) do
    FP:On(ev, function() FP:Schedule("bgrepzone", 1, Q.FixRepBar) end)
end
