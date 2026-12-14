local _, FP = ...

---------------------------------------------------------------------------
-- The experience / reputation bar above the action bars. At the level cap
-- with no faction watched it has nothing to show, but the game still draws
-- it as an empty strip. EZGG hides it then (or always, if you ask).
--
-- It's made see-through rather than hidden: the action bars are laid out
-- around it by Blizzard's protected code, and Hide() from an addon could make
-- the game block actions. Alpha changes don't touch that layout.
---------------------------------------------------------------------------
local B = {}
FP.XPBar = B

local MODES = { "empty", "always", "never" }
B.MODES = MODES
local MODE_LABEL = {
    empty  = "Hide the XP / rep bar when empty",
    always = "Always hide the XP / rep bar",
    never  = "XP / rep bar: game default",
}
B.MODE_LABEL = MODE_LABEL

local FRAME_NAMES = {
    "MainStatusTrackingBarContainer", "SecondaryStatusTrackingBarContainer",
    "StatusTrackingBarManager", "MainMenuExpBar", "ReputationWatchBar",
}

local function cfg()
    FP.db.xpBar = FP.db.xpBar or {}
    if FP.db.xpBar.mode == nil then FP.db.xpBar.mode = "empty" end
    return FP.db.xpBar
end
B.Config = cfg

local function secret(v) return issecretvalue and issecretvalue(v) end

local function atLevelCap()
    if IsXPUserDisabled then
        local ok, off = pcall(IsXPUserDisabled)
        if ok and off == true then return true end
    end
    local lvl = UnitLevel and UnitLevel("player")
    local cap = (GetMaxPlayerLevel and GetMaxPlayerLevel()) or MAX_PLAYER_LEVEL or 60
    if type(lvl) ~= "number" or secret(lvl) or type(cap) ~= "number" or secret(cap) then return false end
    return lvl >= cap
end

local function watchingFaction()
    if FP.Queue and FP.Queue.Watched then
        local id, name = FP.Queue.Watched()
        return (id or name) and true or false
    end
    return true   -- can't tell: assume it has something to show
end

-- True when the bar should be see-through.
function B.ShouldHide()
    local mode = cfg().mode
    if mode == "always" then return true end
    if mode == "never" then return false end
    return atLevelCap() and not watchingFaction()
end

local hooked = {}
local touched = {}

function B.Apply()
    if not FP.db then return end
    local hide = B.ShouldHide()
    for _, name in ipairs(FRAME_NAMES) do
        local f = _G[name]
        if f and f.SetAlpha then
            if hide then
                f:SetAlpha(0)
                touched[name] = true
            elseif touched[name] then
                f:SetAlpha(1)      -- only undo what EZGG did
                touched[name] = nil
            end
            -- The game re-shows it on level and faction changes; keep up.
            if not hooked[name] and f.HookScript then
                hooked[name] = true
                f:HookScript("OnShow", function(self)
                    if B.ShouldHide() then self:SetAlpha(0); touched[name] = true end
                end)
            end
        end
    end
end

function B.CycleMode()
    local c = cfg()
    local nxt = MODES[1]
    for i, m in ipairs(MODES) do
        if m == c.mode then nxt = MODES[i % #MODES + 1] end
    end
    c.mode = nxt
    B.Apply()
    return nxt
end

for _, ev in ipairs({ "PLAYER_ENTERING_WORLD", "UPDATE_FACTION", "PLAYER_LEVEL_UP", "PLAYER_XP_UPDATE",
                      "ENABLE_XP_GAIN", "DISABLE_XP_GAIN", "ZONE_CHANGED_NEW_AREA" }) do
    FP:On(ev, function() FP:Schedule("xpbar", 0.5, B.Apply) end)
end
