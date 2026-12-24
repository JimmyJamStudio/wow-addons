-- EZGG: True 1-Button Fishing (Cast & Reel on the same key/mouse button + Double Right-Click)
-- Zero floating button clutter, zero combat taint, Midnight 12.0 secret-safe.
--   * 1-Key / 1-Mouse-Button (MB4/MB5/Middle-Click/Mouse Wheel/Keyboard):
--       Idle     -> Casts Fishing (or auto-applies best Lure if missing)
--       Bobbing  -> Dynamically overrides that SAME button to INTERACTTARGET to reel in!
--       Done     -> Immediately clears override back to Cast for the next cast
--   * Double Right-Click anywhere on the water (optional, only when a Fishing Pole is equipped):
--       Single Right-Click + drag still turns your camera normally;
--       Double Right-Click casts when idle and reels in via INTERACTTARGET when bobbing!
--   * Safe combat clearance via SecureHandlerStateTemplate ([combat] -> self:ClearBindings()).
local _, FP = ...
local F = {}
FP.Fishing = F

local BIND_CMD = "CLICK EZGGFishCastBtn:LeftButton"
_G.BINDING_HEADER_EZGG = "EZGG"
_G["BINDING_NAME_" .. BIND_CMD] = "Cast & Reel Fishing (1-Button)"

local FISHING_SPELLS = {
    [7620] = true, [7731] = true, [7732] = true, [18248] = true, [33095] = true, [51294] = true,
}

-- Classic Fishing Poles sorted best-first (+ any custom Forever pole via classID=2, subClassID=20)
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

-- Classic Fishing Lures sorted highest bonus first
local FISHING_LURES = {
    { id = 6533, bonus = 100, name = "Aquadynamic Fish Attractor", req = 100 },
    { id = 7307, bonus = 75,  name = "Flesh Eating Worm",          req = 100 },
    { id = 6532, bonus = 75,  name = "Bright Baubles",             req = 100 },
    { id = 6530, bonus = 50,  name = "Nightcrawlers",              req = 50 },
    { id = 6811, bonus = 50,  name = "Aquadynamic Fish Lens",      req = 50 },
    { id = 6529, bonus = 25,  name = "Shiny Bauble",               req = 0 },
}

F.LURES = FISHING_LURES

-- Base Fishing skill (skill line 356), or nil when the client can't tell us.
local function fishingSkill()
    if not (GetProfessions and GetProfessionInfo) then return nil end
    local ok0, p1, p2, p3, p4, p5 = pcall(GetProfessions)
    if not ok0 then return nil end
    local idx = { p1, p2, p3, p4, p5 }
    for i = 1, 5 do
        if idx[i] then
            local ok, _, _, rank, _, _, _, skillLine = pcall(GetProfessionInfo, idx[i])
            if ok and skillLine == 356 and type(rank) == "number" then return rank end
        end
    end
    return nil
end
F.Skill = fishingSkill

local castBtn          -- hidden SecureActionButtonTemplate: EZGGFishCastBtn
local keyOwner         -- SecureHandlerStateTemplate: owns the fish key's priority override bindings
                       --   (key -> EZGGFishCastBtn while a pole is equipped, key -> INTERACTTARGET while bobbing)
local dblClickOwner    -- SecureHandlerStateTemplate: holds brief (0.38s) BUTTON2 double-right-click override
local isChanneling = false
local dblClickSeq = 0
local lastWorldRightDown = 0
local lastWorldRightDownX, lastWorldRightDownY = 0, 0
local lastWorldRightUp = 0
local dblConsumedAt = 0 -- when an armed BUTTON2 override fired (cast/reel): swallow that 2nd click's mouse-up
local DOUBLE_CLICK_WINDOW = 0.38
local CONSUMED_UP_WINDOW = 1.0
local MAX_TAP_HOLD = 0.25
local MAX_TAP_MOVE_PX = 14

local function isSecret(v)
    return issecretvalue and issecretvalue(v)
end

local function fishDB()
    FP.db = FP.db or {}
    FP.db.fishing = FP.db.fishing or {
        doubleClick = true,
        autoLure    = true,
    }
    return FP.db.fishing
end
F.DB = fishDB

local function getItemInfoInstant(id)
    local fn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not fn then return nil end
    local ok, _, _, _, _, _, classID, subClassID = pcall(fn, id)
    if ok then return classID, subClassID end
    return nil
end

function F.IsFishingPoleID(id)
    if not id then return false end
    if FISHING_POLE_SET[id] then return true end
    local classID, subClassID = getItemInfoInstant(id)
    return classID == 2 and subClassID == 20 -- Weapon -> Fishing Pole (catches custom Forever poles!)
end

function F.IsFishingPoleEquipped()
    if not GetInventoryItemID then return false end
    local ok, id = pcall(GetInventoryItemID, "player", 16)
    return ok and id and F.IsFishingPoleID(id) or false
end

local function findItemInBags(targetID)
    if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemID) then return nil, nil end
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        local slots = C_Container.GetContainerNumSlots(bag) or 0
        for slot = 1, slots do
            local id = C_Container.GetContainerItemID(bag, slot)
            if id == targetID then return bag, slot end
        end
    end
    return nil, nil
end

-- The plain EquipItemByName global is a deprecated alias that a client can leave out, so
-- ask C_Item first. True when the request was sent (the server equips it a moment later).
local function equipByName(ref, invSlot)
    local fn = (C_Item and C_Item.EquipItemByName) or EquipItemByName
    if not fn then return false end
    return (pcall(fn, ref, invSlot))
end

function F.FindBestPoleInBags()
    for _, pole in ipairs(FISHING_POLES) do
        local bag, slot = findItemInBags(pole.id)
        if bag then return pole.id, pole.name, bag, slot end
    end
    if C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemID then
        for bag = 0, (NUM_BAG_SLOTS or 4) do
            local slots = C_Container.GetContainerNumSlots(bag) or 0
            for slot = 1, slots do
                local id = C_Container.GetContainerItemID(bag, slot)
                if id and F.IsFishingPoleID(id) then
                    local nm = (FP.Items and FP.Items.Name and FP.Items.Name(id)) or ("Fishing Pole " .. id)
                    return id, nm, bag, slot
                end
            end
        end
    end
    return nil
end

function F.FindBestLureInBags()
    -- Skip lures the player's Fishing skill can't use yet: a failed /use would leave
    -- the button stuck in lure mode and never cast.
    local skill = fishingSkill()
    local getCount = (C_Item and C_Item.GetItemCount) or GetItemCount
    if getCount then
        for _, lure in ipairs(FISHING_LURES) do
            if not skill or skill >= (lure.req or 0) then
                local ok, n = pcall(getCount, lure.id, false)
                if ok and type(n) == "number" and n > 0 then return lure, n end
            end
        end
        return nil, 0
    end
    for _, lure in ipairs(FISHING_LURES) do
        if not skill or skill >= (lure.req or 0) then
            local bag = findItemInBags(lure.id)
            if bag then return lure, 1 end
        end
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

-- Account-wide Soft-Interact CVars that make the bobber interactable. EZGG records each
-- original value (in FP.db, so a /reload mid-fishing keeps it) the first time it changes one,
-- and puts it back when the pole comes off.
local BOBBER_CVARS = {
    { name = "SoftTargetInteract",       value = "3",
      ok = function(v) return tostring(v) == "3" end },
    { name = "SoftTargetInteractArc",    value = "2",
      ok = function(v) return tostring(v) == "2" end },
    { name = "SoftTargetInteractRange",  value = "60",
      ok = function(v) return (tonumber(v) or 0) >= 45 end,
      ours = function(v) return tonumber(v) == 60 end },
    { name = "SoftTargetIconGameObject", value = "1",
      ok = function(v) return tostring(v) == "1" end },
}

local function cvarFns()
    local setCVar = (C_CVar and C_CVar.SetCVar) or SetCVar
    local getCVar = (C_CVar and C_CVar.GetCVar) or GetCVar
    return setCVar, getCVar
end

local function readCVar(getCVar, name)
    local ok, v = pcall(getCVar, name)
    if ok and v ~= nil then return tostring(v) end
    return nil
end

function F.EnsureBobberSoftInteract()
    if InCombatLockdown and InCombatLockdown() then return end
    local setCVar, getCVar = cvarFns()
    if not (setCVar and getCVar) then return end
    local cfg = fishDB()
    for _, cv in ipairs(BOBBER_CVARS) do
        local cur = readCVar(getCVar, cv.name)
        if not cv.ok(cur) then
            if cur ~= nil then
                cfg.savedCVars = cfg.savedCVars or {}
                if cfg.savedCVars[cv.name] == nil then cfg.savedCVars[cv.name] = cur end
            end
            pcall(setCVar, cv.name, cv.value)
        end
    end
end

-- Put back the player's own Soft-Interact values once the pole is off. A value that
-- something else changed since (the player, or Tweaks' Fast Interact) is left alone.
function F.RestoreSoftInteract()
    if InCombatLockdown and InCombatLockdown() then return end
    local cfg = fishDB()
    local saved = cfg.savedCVars
    if not saved then return end
    local setCVar, getCVar = cvarFns()
    if not (setCVar and getCVar) then return end
    for _, cv in ipairs(BOBBER_CVARS) do
        local orig = saved[cv.name]
        if orig ~= nil then
            local cur = readCVar(getCVar, cv.name)
            local stillOurs
            if cv.ours then stillOurs = cv.ours(cur) else stillOurs = (cur == cv.value) end
            if stillOurs then pcall(setCVar, cv.name, orig) end
        end
    end
    cfg.savedCVars = nil
end

-- Called by Tweaks when the player sets one of these CVars on purpose (Fast Interact,
-- Apply/Reset): their choice wins, so fishing must not "restore" over it later.
function F.ForgetSavedCVar(name)
    local cfg = FP.db and FP.db.fishing
    if not (cfg and cfg.savedCVars and name) then return end
    cfg.savedCVars[name] = nil
    if next(cfg.savedCVars) == nil then cfg.savedCVars = nil end
end

local function createCombatSafeOwner(name)
    local ok, f = pcall(CreateFrame, "Frame", name, UIParent, "SecureHandlerStateTemplate")
    if not (ok and f) then
        f = CreateFrame("Frame", name, UIParent)
    else
        f:SetAttribute("_onstate-combat", [[
            if newstate == "1" then
                self:ClearBindings()
            end
        ]])
        if RegisterStateDriver then
            pcall(RegisterStateDriver, f, "combat", "[combat] 1; 0")
        end
    end
    return f
end

-- consumed = the armed BUTTON2 override just did its job (cast fired / channel began or ended):
-- the 2nd click's own mouse-up is still on its way and must not re-arm another window.
local function clearDoubleClickOverride(consumed)
    dblClickSeq = dblClickSeq + 1
    if consumed and lastWorldRightUp > 0 then
        dblConsumedAt = (GetTime and GetTime()) or 0
    end
    lastWorldRightUp = 0
    if dblClickOwner and ClearOverrideBindings and not (InCombatLockdown and InCombatLockdown()) then
        pcall(ClearOverrideBindings, dblClickOwner)
    end
end

local function ensureFrames()
    if not castBtn then
        if InCombatLockdown and InCombatLockdown() then return false end
        local b = CreateFrame("Button", "EZGGFishCastBtn", UIParent, "SecureActionButtonTemplate")
        b:SetSize(1, 1)
        b:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -20, 20)
        -- Bindings.xml CLICK commands and SetOverrideBindingClick fire on key-down!
        b:RegisterForClicks("AnyDown")
        b:SetAttribute("useOnKeyDown", true)
        b:SetAttribute("type", "spell")
        b:SetAttribute("spell", fishSpellName())
        b:SetScript("PostClick", function()
            clearDoubleClickOverride(true)
        end)
        castBtn = b
    end
    if not keyOwner then
        if InCombatLockdown and InCombatLockdown() then return false end
        keyOwner = createCombatSafeOwner("EZGGFishKeyOwner")
    end
    if not dblClickOwner then
        if InCombatLockdown and InCombatLockdown() then return false end
        dblClickOwner = createCombatSafeOwner("EZGGFishDblClickOwner")
    end
    return true
end

function F.SyncCastButton()
    if InCombatLockdown and InCombatLockdown() then return end
    if not ensureFrames() then return end
    local cfg = fishDB()
    local poleOn = F.IsFishingPoleEquipped()
    local hasEnc = GetWeaponEnchantInfo and select(1, GetWeaponEnchantInfo())
    local lure = (cfg.autoLure ~= false and poleOn and not hasEnc) and F.FindBestLureInBags() or nil
    if lure then
        castBtn:SetAttribute("type", "macro")
        castBtn:SetAttribute("spell", nil)
        castBtn:SetAttribute("macrotext", "/use item:" .. lure.id .. "\n/use 16")
    else
        castBtn:SetAttribute("type", "spell")
        castBtn:SetAttribute("macrotext", nil)
        castBtn:SetAttribute("spell", fishSpellName())
    end
end

-- Two kinds of fish keys:
--   * EZGG's own key (EZGGAccountDB.fishKey, every character): a priority OVERRIDE binding that only
--     exists while a Fishing Pole is equipped and you're out of combat, so the key's normal
--     action (camera zoom, action button...) is untouched the rest of the time.
--   * A normal binding the player made in Blizzard's Key Bindings UI (Bindings.xml entry):
--     left alone as a permanent binding; EZGG only adds the reel override on top while bobbing.
local function permanentKeys()
    if not GetBindingKey then return nil, nil end
    local ok, k1, k2 = pcall(GetBindingKey, BIND_CMD)
    if not ok then return nil, nil end
    k1 = (type(k1) == "string" and k1 ~= "") and k1 or nil
    k2 = (type(k2) == "string" and k2 ~= "") and k2 or nil
    if not k1 then k1, k2 = k2, nil end
    return k1, k2
end

-- The fish key is account-wide (EZGGAccountDB.fishKey): set it once and every character fishes
-- with it. A character's own older key (FP.db.fishing.fishKey) is used until one is set.
local function validKey(k) return (type(k) == "string" and k ~= "") and k or nil end
local function accountDB()
    if type(EZGGAccountDB) ~= "table" then EZGGAccountDB = {} end
    return EZGGAccountDB
end
local function ezKey()
    local acct
    if type(EZGGAccountDB) == "table" then acct = EZGGAccountDB.fishKey end
    if acct == false then return nil end -- cleared for every character
    local cfg = FP.db and FP.db.fishing
    return validKey(acct) or validKey(cfg and cfg.fishKey)
end

-- EZGG's key first, then any Blizzard Key Bindings key(s) for the cast command, deduped.
local function allKeys()
    local out = {}
    local function add(k)
        if not k then return end
        for _, v in ipairs(out) do if v == k then return end end
        out[#out + 1] = k
    end
    add(ezKey())
    local p1, p2 = permanentKeys()
    add(p1)
    add(p2)
    return out
end

function F.GetFishKey() return ezKey() end

function F.GetBoundKeys()
    local keys = allKeys()
    return keys[1], keys[2]
end

-- (Re)build the fish-key overrides for the current state. Protected: never runs in combat
-- (the [combat] state driver has already cleared them; PLAYER_REGEN_ENABLED re-applies).
local function applyKeyOverrides()
    if InCombatLockdown and InCombatLockdown() then return end
    if not ensureFrames() then return end
    if ClearOverrideBindings then pcall(ClearOverrideBindings, keyOwner) end
    if isChanneling then
        -- Bobbing: the same key(s) reel in via Soft-Interact
        if SetOverrideBinding then
            for _, k in ipairs(allKeys()) do
                pcall(SetOverrideBinding, keyOwner, true, k, "INTERACTTARGET")
            end
        end
    else
        local k = ezKey()
        if k and SetOverrideBindingClick and F.IsFishingPoleEquipped() then
            pcall(SetOverrideBindingClick, keyOwner, true, k, "EZGGFishCastBtn", "LeftButton")
        end
    end
end

-- Everything that depends on "is a pole equipped / are we bobbing": cast button, key
-- overrides, and the bobber Soft-Interact CVars (applied with a pole, restored without).
local function syncState()
    if InCombatLockdown and InCombatLockdown() then return end
    if not isChanneling then F.SyncCastButton() end
    applyKeyOverrides()
    if F.IsFishingPoleEquipped() then
        F.EnsureBobberSoftInteract()
    else
        F.RestoreSoftInteract()
    end
end

function F.SetKeybind(key)
    if InCombatLockdown and InCombatLockdown() then
        FP:Print("Can't change Fishing keybind during combat. Try right after combat!")
        return false
    end
    if not ensureFrames() then return false end
    if key == "" then key = nil end
    local cfg = fishDB()
    cfg.fishKey = key
    accountDB().fishKey = key or false
    syncState()

    local short = key and ((FP.UI and FP.UI.FormatBindKey and FP.UI.FormatBindKey(key)) or key)
    if key then
        FP:Print(string.format("|cff33f29eOne-Button Fishing bound to [%s] on all your characters!|r Press |cffffd240[%s]|r to cast (auto-lure) and press |cffffd240[%s]|r again on splash to reel in! |cff9aa4b4(Only while a Fishing Pole is equipped and out of combat — otherwise [%s] keeps its normal action.)|r",
            short, short, short, short))
    else
        local p1 = permanentKeys()
        if p1 then
            local pShort = (FP.UI and FP.UI.FormatBindKey and FP.UI.FormatBindKey(p1)) or p1
            FP:Print(string.format("Cleared EZGG's Fishing key. |cffffd240[%s]|r is still bound in Blizzard's Key Bindings (AddOns > EZGG).", pShort))
        else
            FP:Print("Cleared One-Button Fishing keybind.")
        end
    end
    if FP.Tweaks and FP.Tweaks.Refresh then FP.Tweaks.Refresh() end
    return true
end

-- 0.3.8 wrote the fish key as a permanent SetBinding + SaveBindings (wiping whatever the key did)
-- and never recorded it. Once per character, move such a binding into the override system and
-- drop the permanent one (nothing else is restored). 0.3.8's SetKeybind only ever left ONE key, so
-- two keys mean at least one was made by hand in Key Bindings: those are left untouched.
local hadFishingDB -- FP.db.fishing existed at login = this character ran 0.3.8+
local function migrateLegacyBinding()
    local cfg = fishDB()
    if cfg.bindMigrated then return end
    if InCombatLockdown and InCombatLockdown() then return end -- retried on PLAYER_REGEN_ENABLED
    cfg.bindMigrated = true
    if not hadFishingDB then return end
    local k1, k2 = permanentKeys()
    if not k1 or k2 or not SetBinding then return end
    if not pcall(SetBinding, k1) then return end -- unbind the permanent key
    if SaveBindings and GetCurrentBindingSet then
        pcall(SaveBindings, GetCurrentBindingSet())
    end
    if not cfg.fishKey then cfg.fishKey = k1 end
    local short = (FP.UI and FP.UI.FormatBindKey and FP.UI.FormatBindKey(k1)) or k1
    FP:Print(string.format("|cff33f29eOne-Button Fishing:|r |cffffd240[%s]|r is now a fishing-only key (active while a Fishing Pole is equipped). It no longer has a permanent binding — re-bind it in Key Bindings if it used to do something else.", short))
end

local function isFishingChannelSpell(spellID)
    local sid = (not isSecret(spellID)) and spellID or nil
    if sid and FISHING_SPELLS[sid] then return true end
    if UnitChannelInfo then
        local okC, cName = pcall(UnitChannelInfo, "player")
        if okC and type(cName) == "string" and not isSecret(cName) and cName == fishSpellName() then
            return true
        end
    end
    return false
end

function F.OnChannelStart(spellID)
    if not isFishingChannelSpell(spellID) then return end
    isChanneling = true
    clearDoubleClickOverride(true)
    F.EnsureBobberSoftInteract()
    applyKeyOverrides()
end

function F.OnChannelStop()
    if not isChanneling then return end
    isChanneling = false
    clearDoubleClickOverride(true)
    F.SyncCastButton()
    applyKeyOverrides()
end

function F.IsChanneling() return isChanneling end

function F.HandleWorldMouseDown(button)
    if button ~= "RightButton" then return end
    lastWorldRightDown = (GetTime and GetTime()) or 0
    if GetCursorPosition then
        local x, y = GetCursorPosition()
        lastWorldRightDownX, lastWorldRightDownY = x or 0, y or 0
    end
end

-- Double Right-Click anywhere on the 3D world when a Fishing Pole is equipped:
--   Click 1 (quick tap) arms BUTTON2 for 0.38s -> Cast (when idle) or INTERACTTARGET (when bobbing).
--   Single Right-Click + drag (held > 0.25s or moved > 14px) turns your camera normally and NEVER arms!
function F.HandleWorldMouseUp(button)
    if button ~= "RightButton" then return false end
    -- The 2nd click of a double-click already fired the cast/reel (its key-down hit the BUTTON2
    -- override): its mouse-up must not re-arm a fresh window, or a 3rd press would recast/reel.
    if dblConsumedAt > 0 then
        local since = ((GetTime and GetTime()) or 0) - dblConsumedAt
        dblConsumedAt = 0
        if since >= 0 and since <= CONSUMED_UP_WINDOW then
            lastWorldRightDown = 0
            return true
        end
    end
    local cfg = fishDB()
    if cfg.doubleClick == false then return false end
    if InCombatLockdown and InCombatLockdown() then return false end
    if not F.IsFishingPoleEquipped() then return false end
    if IsMouselooking and IsMouselooking() then return false end
    if IsMounted and IsMounted() then return false end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return false end
    if CursorHasItem and CursorHasItem() then return false end
    if not ensureFrames() then return false end

    local now = (GetTime and GetTime()) or 0
    -- Ignore held camera drags when OnMouseDown was observed
    if lastWorldRightDown > 0 then
        local held = now - lastWorldRightDown
        lastWorldRightDown = 0
        if held > MAX_TAP_HOLD then return false end
        if GetCursorPosition then
            local cx, cy = GetCursorPosition()
            local dx = (cx or 0) - lastWorldRightDownX
            local dy = (cy or 0) - lastWorldRightDownY
            if (dx * dx + dy * dy) > (MAX_TAP_MOVE_PX * MAX_TAP_MOVE_PX) then
                return false
            end
        end
    end

    -- If this Right-Click was already the 2nd click (within window), clear immediately so normal clicks resume.
    if lastWorldRightUp > 0 and (now - lastWorldRightUp) <= DOUBLE_CLICK_WINDOW then
        clearDoubleClickOverride()
        return true
    end

    lastWorldRightUp = now
    F.SyncCastButton()
    F.EnsureBobberSoftInteract()
    if ClearOverrideBindings then pcall(ClearOverrideBindings, dblClickOwner) end
    if isChanneling then
        if SetOverrideBinding then
            pcall(SetOverrideBinding, dblClickOwner, true, "BUTTON2", "INTERACTTARGET")
        end
    else
        if SetOverrideBindingClick then
            pcall(SetOverrideBindingClick, dblClickOwner, true, "BUTTON2", "EZGGFishCastBtn", "LeftButton")
        end
    end
    dblClickSeq = dblClickSeq + 1
    local mySeq = dblClickSeq
    if C_Timer and C_Timer.After then
        C_Timer.After(DOUBLE_CLICK_WINDOW, function()
            if dblClickSeq == mySeq then
                lastWorldRightUp = 0
                if dblClickOwner and ClearOverrideBindings and not (InCombatLockdown and InCombatLockdown()) then
                    pcall(ClearOverrideBindings, dblClickOwner)
                end
            end
        end)
    end
    return true
end

local poleAttempt = 0 -- bumped on every swap, so an old check never reports on a newer one

function F.TogglePole(quiet)
    if InCombatLockdown and InCombatLockdown() then
        if not quiet then FP:Print("Can't swap Fishing Pole during combat.") end
        return false
    end
    local cfg = fishDB()
    poleAttempt = poleAttempt + 1
    if F.IsFishingPoleEquipped() then
        -- Only forget a saved weapon once it's actually re-equipped: one that's banked/mailed
        -- stays remembered for the next swap-back.
        local restored, missing = 0, {}
        local function swapBack(field, slot)
            local id = cfg[field]
            if not id then return end
            if findItemInBags(id) and equipByName(id, slot) then
                restored = restored + 1
                cfg[field] = nil
            else
                missing[#missing + 1] = (FP.Items and FP.Items.Name and FP.Items.Name(id)) or ("item " .. tostring(id))
            end
        end
        swapBack("savedMH", 16)
        swapBack("savedOH", 17)
        F.OnChannelStop()
        FP:Schedule("fishsync", 0.25, syncState)
        local msg = restored > 0 and "|cff33f29eFishing Mode OFF|r — swapped your combat weapon(s) back on."
            or "|cff33f29eFishing Mode OFF.|r"
        if #missing > 0 then
            msg = msg .. " |cffffd240Not in bags:|r " .. table.concat(missing, ", ") .. " (EZGG still remembers it for next time)."
        end
        if not quiet then FP:Print(msg) end
        if FP.Tweaks and FP.Tweaks.Refresh then FP.Tweaks.Refresh() end
        return true
    else
        local poleID, poleName = F.FindBestPoleInBags()
        if not poleID then
            if not quiet then FP:Print("No Fishing Pole found in your bags!") end
            return false
        end
        local function invID(slot)
            if not GetInventoryItemID then return nil end
            local ok, id = pcall(GetInventoryItemID, "player", slot)
            return (ok and type(id) == "number") and id or nil
        end
        -- Snapshot what's worn right now (including "nothing") so a stale weapon from an
        -- older session is never swapped back in.
        local curMH, curOH = invID(16), invID(17)
        if not equipByName(poleID, 16) then
            FP:Print("|cffff5a5aCouldn't equip your " .. (poleName or "Fishing Pole") .. ".|r Put it on from your bags; the fishing key works as usual once it's on.")
            return false
        end
        cfg.savedMH = (curMH and not F.IsFishingPoleID(curMH)) and curMH or nil
        cfg.savedOH = curOH
        -- The game can still refuse (full bags with an off hand on, a locked item): say so.
        local attempt = poleAttempt
        FP:Schedule("fishpolecheck", 2, function()
            if attempt ~= poleAttempt or F.IsFishingPoleEquipped() or not findItemInBags(poleID) then return end
            FP:Print("|cffff5a5aYour " .. (poleName or "Fishing Pole") .. " didn't go on.|r A pole needs both hands, so your off hand needs a free bag slot. If you have space, put the pole on from your bags.")
        end)
        F.EnsureBobberSoftInteract()
        FP:Schedule("fishsync", 0.25, syncState)
        local k1 = F.GetBoundKeys()
        local kHint = k1 and ("Press |cffffd240[" .. ((FP.UI and FP.UI.FormatBindKey and FP.UI.FormatBindKey(k1)) or k1) .. "]|r")
            or "Double Right-Click the water"
        if not quiet then
            FP:Print(string.format("|cff33f29eFishing Mode ON|r — equipped |cffffffff%s|r! %s to cast & reel (run |cff33f29e/ezgg fish|r to swap weapons back).",
                poleName or "Fishing Pole", kHint))
        end
        if FP.Tweaks and FP.Tweaks.Refresh then FP.Tweaks.Refresh() end
        return true
    end
end

-- 1-click keybind capture for Fishing (supports Keyboard, MB4/MB5, Middle-Click, and Mouse Wheel).
-- NEVER sets OnKeyDown at build time so WASD/keys are never swallowed!
function F.AttachKeyCapture(btn, onChanged)
    if not btn then return end
    local capturing = false
    btn:RegisterForClicks("AnyUp")
    -- Mouse wheel is only grabbed while capturing, so it never swallows scrolling of the Tweaks list.
    btn:EnableMouseWheel(false)
    if btn.EnableKeyboard then btn:EnableKeyboard(false) end

    local function finish(key)
        capturing = false
        btn:SetScript("OnKeyDown", nil)
        if btn.EnableKeyboard then btn:EnableKeyboard(false) end
        btn:EnableMouseWheel(false)
        if key and key ~= "ESCAPE" then
            F.SetKeybind(key)
        elseif key == "ESCAPE" then
            FP:Print("Cancelled Fishing keybind.")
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
    btn:HookScript("OnHide", function()
        if capturing then
            capturing = false
            btn:SetScript("OnKeyDown", nil)
            if btn.EnableKeyboard then btn:EnableKeyboard(false) end
            btn:EnableMouseWheel(false)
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
            if mouseBtn == "MiddleButton" then capture("BUTTON3")
            elseif mouseBtn == "Button4" then capture("BUTTON4")
            elseif mouseBtn == "Button5" then capture("BUTTON5")
            else finish("ESCAPE") end
            return
        end
        if mouseBtn == "RightButton" then
            F.SetKeybind(nil)
            if onChanged then onChanged() end
            return
        end
        capturing = true
        btn:SetScript("OnKeyDown", function(_, key) capture(key) end)
        if btn.EnableKeyboard then btn:EnableKeyboard(true) end
        btn:EnableMouseWheel(true)
        btn:SetText("|cffffd240Press key/MB4...|r")
    end)
end

-- Hook WorldFrame right-click release once for Double Right-Click Fishing
local worldHooked = false
local function hookWorldFrame()
    if worldHooked then return end
    if WorldFrame and WorldFrame.HookScript then
        worldHooked = true
        WorldFrame:HookScript("OnMouseDown", function(_, btn)
            F.HandleWorldMouseDown(btn)
        end)
        WorldFrame:HookScript("OnMouseUp", function(_, btn)
            F.HandleWorldMouseUp(btn)
        end)
    end
end

FP:On("PLAYER_LOGIN", function()
    hadFishingDB = (FP.db and FP.db.fishing) ~= nil
    -- Share a key set before it was account-wide with every character.
    local own = validKey(FP.db and FP.db.fishing and FP.db.fishing.fishKey)
    if own and accountDB().fishKey == nil then accountDB().fishKey = own end
    ensureFrames()
    hookWorldFrame()
    migrateLegacyBinding()
    syncState()
end)

FP:On("UNIT_SPELLCAST_CHANNEL_START", function(_, unit, _, spellID)
    if unit == "player" then F.OnChannelStart(spellID) end
end)

FP:On("UNIT_SPELLCAST_CHANNEL_STOP", function(_, unit)
    if unit == "player" then F.OnChannelStop() end
end)

FP:On("PLAYER_REGEN_ENABLED", function()
    migrateLegacyBinding() -- no-op unless login happened in combat
    if not isChanneling then clearDoubleClickOverride() end
    -- Combat cleared the key overrides: put back the reel (still bobbing) or the pole-only cast key,
    -- and apply/restore the bobber CVars for whatever got (un)equipped during the fight.
    syncState()
end)

for _, ev in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED", "UNIT_INVENTORY_CHANGED", "UNIT_SPELLCAST_SUCCEEDED" }) do
    FP:On(ev, function(_, unit)
        if (ev == "UNIT_INVENTORY_CHANGED" or ev == "UNIT_SPELLCAST_SUCCEEDED") and unit ~= "player" then return end
        FP:Schedule("fishsync", 0.2, syncState)
    end)
end

---------------------------------------------------------------------------
-- Fishing Gear: one click puts on your best pole and every item in your bags that raises
-- Fishing (hat, gloves, boots, ...), remembering and locking what it took off. Click again,
-- or mount up, to put that back. When you mount, slots your Travel Gear is about to fill are
-- handed to Travel instead (Macros.lua), so Travel remembers your real gear, not the fishing hat.
---------------------------------------------------------------------------
local INV_FOR_LOC = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 },
    INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 },
    INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 },
    INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
}
local KNOWN_FISHING_GEAR = { [19972] = 5 } -- Lucky Fishing Hat

local function gearDB()
    local cfg = fishDB()
    cfg.gear = cfg.gear or {}
    cfg.gear.saved = cfg.gear.saved or {} -- [invSlot] = { id, link, name } or { empty = true }
    cfg.gear.put = cfg.gear.put or {}     -- [invSlot] = item ID EZGG put there
    return cfg.gear
end

local function itemName(id)
    return (FP.Items and FP.Items.Name and FP.Items.Name(id)) or ("item " .. tostring(id))
end

local function equipLoc(id)
    local fn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not (fn and id) then return nil end
    local ok, _, _, _, loc = pcall(fn, id)
    return ok and loc or nil
end

-- "+5 Fishing", "Fishing +5", "Increased Fishing +5", "Increases fishing by 5" -> 5
function F.FishingBonusFromText(txt)
    if type(txt) ~= "string" then return nil end
    local low = txt:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):lower()
    if not low:find("fishing", 1, true) then return nil end
    local n = low:match("fishing%s*%+%s*(%d+)") or low:match("%+%s*(%d+)%s*fishing")
        or low:match("fishing by (%d+)") or low:match("fishing skill by (%d+)")
    return tonumber(n)
end

local bonusCache = {}
local function tooltipLines(bag, slot, invSlot)
    if not C_TooltipInfo then return nil end
    local ok, info
    if bag and C_TooltipInfo.GetBagItem then ok, info = pcall(C_TooltipInfo.GetBagItem, bag, slot)
    elseif invSlot and C_TooltipInfo.GetInventoryItem then ok, info = pcall(C_TooltipInfo.GetInventoryItem, "player", invSlot) end
    return ok and type(info) == "table" and info.lines or nil
end

-- How much Fishing an item adds (0 when none). Read from its tooltip, cached per item link.
local function fishingBonus(id, link, bag, slot, invSlot)
    if not id then return 0 end
    if KNOWN_FISHING_GEAR[id] then return KNOWN_FISHING_GEAR[id] end
    local key = link or id
    if bonusCache[key] then return bonusCache[key] end
    local lines = tooltipLines(bag, slot, invSlot)
    if not lines or #lines == 0 then return 0 end -- not loaded yet: ask again next time
    local best = 0
    for _, l in ipairs(lines) do
        for _, t in ipairs({ l.leftText, l.rightText }) do
            local n = F.FishingBonusFromText(t)
            if n and n > best then best = n end
        end
    end
    bonusCache[key] = best
    return best
end

local function wornID(invSlot)
    if not GetInventoryItemID then return nil end
    local ok, id = pcall(GetInventoryItemID, "player", invSlot)
    return ok and type(id) == "number" and id or nil
end
local function wornLink(invSlot)
    if not GetInventoryItemLink then return nil end
    local ok, link = pcall(GetInventoryItemLink, "player", invSlot)
    return ok and type(link) == "string" and link or nil
end

-- The fishing items in your bags that beat what you're wearing: [invSlot] = { bag, slot, id, link, bonus }.
function F.PlanGear()
    local plan, cands = {}, {}
    if not (C_Container and C_Container.GetContainerNumSlots) then return plan end
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
            local id, link
            if C_Container.GetContainerItemInfo then
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if info then id, link = info.itemID, info.hyperlink end
            elseif C_Container.GetContainerItemID then
                id = C_Container.GetContainerItemID(bag, slot)
            end
            local loc = id and equipLoc(id)
            if loc and INV_FOR_LOC[loc] then
                local bonus = fishingBonus(id, link, bag, slot)
                if bonus > 0 then
                    cands[loc] = cands[loc] or {}
                    table.insert(cands[loc], { bag = bag, slot = slot, id = id, link = link, bonus = bonus })
                end
            end
        end
    end
    for loc, list in pairs(cands) do
        table.sort(list, function(a, b) return a.bonus > b.bonus end)
        local targets = {}
        for _, s in ipairs(INV_FOR_LOC[loc]) do
            targets[#targets + 1] = { slot = s, worn = fishingBonus(wornID(s), wornLink(s), nil, nil, s) }
        end
        table.sort(targets, function(a, b) return a.worn < b.worn end)
        local i = 1
        for _, t in ipairs(targets) do
            local c = list[i]
            if c and c.bonus > t.worn then plan[t.slot] = c; i = i + 1 end
        end
    end
    return plan
end

-- Fishing gear is on: the pole, or armour EZGG swapped in.
function F.GearOn()
    return F.IsFishingPoleEquipped() or next(gearDB().saved) ~= nil
end

function F.LockedItems()
    local out = {}
    for _, e in pairs(gearDB().saved) do
        if e.id then out[e.id] = "Your gear (back on after fishing)" end
    end
    local cfg = fishDB()
    if cfg.savedMH then out[cfg.savedMH] = out[cfg.savedMH] or "Your weapon (back on after fishing)" end
    if cfg.savedOH then out[cfg.savedOH] = out[cfg.savedOH] or "Your off hand (back on after fishing)" end
    return out
end

local function equipFromBag(bag, slot, invSlot, entry)
    local T = FP.Travel
    if T and T._EquipFromBag and bag then return T._EquipFromBag(bag, slot, invSlot, entry) and true or false end
    return equipByName(entry.link or entry.id, invSlot)
end

local function findEntryInBags(entry)
    local T = FP.Travel
    if T and T._FindInBags then
        local bag, slot = T._FindInBags(entry)
        if bag then return bag, slot end
    end
    return findItemInBags(entry.id)
end

local function unequipToBags(invSlot)
    if not (PickupInventoryItem and C_Container and C_Container.GetContainerNumFreeSlots) then return false end
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        local free, family = C_Container.GetContainerNumFreeSlots(bag)
        if (free or 0) > 0 and (family or 0) == 0 then
            if ClearCursor then ClearCursor() end
            pcall(PickupInventoryItem, invSlot)
            if bag == 0 then
                if PutItemInBackpack then pcall(PutItemInBackpack) end
            else
                local toInv = (C_Container.ContainerIDToInventoryID or ContainerIDToInventoryID)
                if toInv and PutItemInBag then pcall(PutItemInBag, toInv(bag)) end
            end
            if CursorHasItem and CursorHasItem() then
                if ClearCursor then ClearCursor() end -- drops it back where it was
                return false
            end
            return true
        end
    end
    return false
end

local handoff = {} -- [invSlot] = saved entry (or false: the slot was empty) for Travel to claim

-- Travel (Macros.lua) asks while mounting: what did you wear here before fishing?
function F.ClaimHandoff(invSlot)
    local e = handoff[invSlot]
    handoff[invSlot] = nil
    if e == nil then return nil end
    if e.empty then return false end
    return e
end

local function refreshAfterSwap()
    FP:Schedule("fishsync", 0.25, syncState)
    if FP.Keep and FP.Keep.Changed then FP.Keep.Changed() end
    if FP.Tweaks and FP.Tweaks.Refresh then FP.Tweaks.Refresh() end
    FP:Schedule("fishbtn", 0.3, function() if F.UpdateButton then F.UpdateButton() end end)
end

function F.PutOnGear(quiet)
    if InCombatLockdown and InCombatLockdown() then
        if not quiet then FP:Print("Can't change gear during combat.") end
        return false
    end
    local g = gearDB()
    local names = {}
    local poleOn = F.IsFishingPoleEquipped()
    local poleID = not poleOn and F.FindBestPoleInBags()
    local poleFailed = false -- TogglePole already said why
    if poleID then
        poleOn = F.TogglePole(true)
        if not poleOn then poleID, poleFailed = nil, true end
    end
    if poleOn and poleID then names[#names + 1] = itemName(poleID) end -- slot 16 still shows the old weapon here
    for invSlot, c in pairs(F.PlanGear()) do
        local had = g.saved[invSlot]
        if had == nil then
            local link = wornLink(invSlot)
            local id = wornID(invSlot)
            g.saved[invSlot] = id and { id = id, link = link, name = link and link:match("%[(.-)%]") or itemName(id) } or { empty = true }
        end
        if equipFromBag(c.bag, c.slot, invSlot, c) then
            g.put[invSlot] = c.id
            names[#names + 1] = itemName(c.id)
        elseif had == nil then
            g.saved[invSlot] = nil
        end
    end
    refreshAfterSwap()
    if #names == 0 then
        if not quiet and not poleFailed then
            FP:Print(F.GearOn() and "|cff33f29eAlready in your fishing gear.|r" or "No Fishing Pole or fishing gear in your bags.")
        end
        return F.GearOn()
    end
    if not quiet then
        local k1 = F.GetBoundKeys()
        local kHint = k1 and ("Press |cffffd240[" .. ((FP.UI and FP.UI.FormatBindKey and FP.UI.FormatBindKey(k1)) or k1) .. "]|r to cast & reel.")
            or "Double right-click the water to cast & reel."
        FP:Print("|cff33f29eFishing gear on:|r " .. table.concat(names, ", ") .. ". " .. kHint
            .. " |cff9aa4b4Click the button again, or mount up, to put your gear back.|r")
    end
    return true
end

-- travelTakes(invSlot): Travel Gear is about to fill this slot (mounting), so hand it over.
function F.TakeOffGear(quiet, travelTakes)
    if InCombatLockdown and InCombatLockdown() then
        if not quiet then FP:Print("Can't change gear during combat. Click again when the fight ends.") end
        return false
    end
    local g = gearDB()
    local slots = {}
    for s in pairs(g.saved) do slots[#slots + 1] = s end
    table.sort(slots)
    local restored, missing = 0, {}
    for _, s in ipairs(slots) do
        local e, put, cur = g.saved[s], g.put[s], wornID(s)
        local ours = (put and cur == put) or (not put and not cur)
        if not ours then
            g.saved[s], g.put[s] = nil, nil -- you changed this slot yourself: leave it
        elseif travelTakes and travelTakes(s) then
            handoff[s] = e
            g.saved[s], g.put[s] = nil, nil
        elseif e.empty then
            if not cur or unequipToBags(s) then
                g.saved[s], g.put[s] = nil, nil
                if cur then restored = restored + 1 end
            else
                missing[#missing + 1] = "no bag space for " .. itemName(cur)
            end
        else
            local bag, slot = findEntryInBags(e)
            if bag and equipFromBag(bag, slot, s, e) then
                g.saved[s], g.put[s] = nil, nil
                restored = restored + 1
            else
                missing[#missing + 1] = e.name or itemName(e.id)
            end
        end
    end
    if F.IsFishingPoleEquipped() then
        if F.TogglePole(true) then restored = restored + 1 end
    end
    F.OnChannelStop()
    refreshAfterSwap()
    if not quiet or #missing > 0 then
        local msg = "|cff33f29eFishing gear off|r" .. (restored > 0 and " — your gear is back on." or ".")
        if #missing > 0 then
            msg = msg .. " |cffffd240Couldn't put back:|r " .. table.concat(missing, ", ") .. " (EZGG still remembers it and keeps it locked)."
        end
        FP:Print(msg)
    end
    return true
end

function F.ToggleGear()
    if F.GearOn() then return F.TakeOffGear(false) end
    return F.PutOnGear(false)
end

-- Put something back on by hand? Then EZGG stops tracking that slot.
FP:On("PLAYER_EQUIPMENT_CHANGED", function(_, invSlot)
    if not FP.db then return end
    local g = gearDB()
    local e = invSlot and g.saved[invSlot]
    if e and e.id and wornID(invSlot) == e.id then g.saved[invSlot], g.put[invSlot] = nil, nil end
end)

---------------------------------------------------------------------------
-- The Fishing button: shows while you carry a Fishing Pole (or wear your fishing gear),
-- in the button dock beside the Mount and Argent Dawn buttons.
---------------------------------------------------------------------------
local fishBtn
local fishPreview = false

local function buildButton()
    if fishBtn then return fishBtn end
    local T = FP.Theme
    if not (CreateFrame and UIParent and T) then return nil end
    local b = CreateFrame("Button", "EZGGFishButton", UIParent)
    b:SetSize(52, 52)
    b:SetFrameStrata("MEDIUM")
    b:SetClampedToScreen(true)
    b:SetMovable(true)
    b:EnableMouse(true)
    b:EnableMouseWheel(true)
    b:RegisterForDrag("LeftButton")
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    T.Backdrop(b, T.C.HUD_BG, T.C.ACCENT_BORDER, T.C.ACCENT)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 6, -5)
    b.icon:SetPoint("BOTTOMRIGHT", -6, 7)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    if T.UtilityTrim then T.UtilityTrim(b) end
    local tagBg = b:CreateTexture(nil, "OVERLAY")
    tagBg:SetPoint("BOTTOMLEFT", 2, 2)
    tagBg:SetPoint("BOTTOMRIGHT", -2, 2)
    tagBg:SetHeight(12)
    tagBg:SetColorTexture(0.025, 0.037, 0.05, 0.91)
    b.tag = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.tag:SetPoint("CENTER", tagBg, "CENTER", 0, 0)
    pcall(b.tag.SetFont, b.tag, "Fonts\\ARIALN.TTF", 9, "OUTLINE")
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 1, -3)
    hl:SetPoint("BOTTOMRIGHT", -1, 1)
    hl:SetColorTexture(1, 0.86, 0.62, 0.10)

    b:SetScript("OnDragStart", function(self) FP.Layout.StartButtonDrag("fishBtn", self) end)
    b:SetScript("OnDragStop", function(self) FP.Layout.StopButtonDrag("fishBtn", self) end)
    b:SetScript("OnMouseWheel", function(self, delta)
        if (InCombatLockdown and InCombatLockdown()) or not (IsControlKeyDown and IsControlKeyDown()) then return end
        local nxt = math.floor(((self:GetScale() or 1) + delta * 0.05) * 100 + 0.5) / 100
        if FP.Layout and FP.Layout.SetHUDScale then FP.Layout.SetHUDScale("fishBtn", self, nxt) end
    end)
    b:SetScript("OnClick", function(self, button)
        if FP.Layout.JustDragged(self) then return end
        if not FP.Layout.IsUseClick(button) then
            FP.UI.PickList(self, {
                { header = "Fishing" },
                { text = "Fishing options (key, double-click, lures)", value = function() if FP.Tweaks and FP.Tweaks.Show then FP.Tweaks.Show() end end },
                { divider = true },
                FP.Layout.ClickModeEntry(),
                { text = "Hide this button", value = function()
                    gearDB().shown = false
                    F.UpdateButton()
                    FP:Print("Fishing button hidden. Bring it back with /ezgg fish button.")
                end },
            }, function(fn) fn() end)
            return
        end
        F.ToggleGear()
    end)
    b:SetScript("OnEnter", function(self) F.ShowTooltip(self) end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    fishBtn = b
    if FP.Layout then FP.Layout.ApplyHUD("fishBtn", b) else b:SetPoint("CENTER", UIParent, "CENTER", 439, -116) end
    return b
end

function F.ShowTooltip(self)
    local use, edit = FP.Layout.ClickWords()
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    if F.GearOn() then
        GameTooltip:AddLine("Fishing gear: ON", 0.20, 0.95, 0.62)
        GameTooltip:AddLine(use .. ": put your gear back on", 1, 1, 1, true)
        for _, e in pairs(gearDB().saved) do
            if e.id then GameTooltip:AddLine("   " .. (e.name or itemName(e.id)), 0.75, 0.78, 0.84) end
        end
        local cfg = fishDB()
        if cfg.savedMH then GameTooltip:AddLine("   " .. itemName(cfg.savedMH), 0.75, 0.78, 0.84) end
        if cfg.savedOH then GameTooltip:AddLine("   " .. itemName(cfg.savedOH), 0.75, 0.78, 0.84) end
        GameTooltip:AddLine("Mounting up puts it back too.", 0.85, 0.88, 0.94, true)
    else
        GameTooltip:AddLine("Fishing gear: OFF", 0.75, 0.78, 0.84)
        GameTooltip:AddLine(use .. ": put on", 1, 1, 1, true)
        local pole = F.FindBestPoleInBags()
        if pole then GameTooltip:AddLine("   " .. itemName(pole), 0.75, 0.78, 0.84) end
        for _, c in pairs(F.PlanGear()) do
            GameTooltip:AddLine(string.format("   %s (+%d Fishing)", itemName(c.id), c.bonus), 0.75, 0.78, 0.84)
        end
        GameTooltip:AddLine("Your own gear is remembered and locked until it's back on.", 0.85, 0.88, 0.94, true)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(FP.Theme.FormatHint(edit .. ": options / hide"), 1, 1, 1, true)
    GameTooltip:AddLine(FP.Theme.FormatHint(FP.Layout.MOVE_HINT), 1, 1, 1, true)
    GameTooltip:Show()
end

function F.ButtonState()
    if not FP.db or gearDB().shown == false then return nil end
    if F.GearOn() then return "on" end
    if F.FindBestPoleInBags() then return "off" end
    return nil
end

function F.UpdateButton()
    if not FP.db then return end
    if InCombatLockdown and InCombatLockdown() then return end -- the dock can't move during a fight
    local state = F.ButtonState()
    if fishPreview and not state then state = "off" end
    if not state then
        if fishBtn and fishBtn:IsShown() then
            fishBtn:Hide()
            if FP.Layout then FP.Layout.RefreshUtilityDock() end
        end
        return
    end
    local b = buildButton()
    if not b then return end
    local T = FP.Theme
    local id = wornID(16)
    if not (id and F.IsFishingPoleID(id)) then id = F.FindBestPoleInBags() end
    local icon = id and ((C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or (GetItemIcon and GetItemIcon(id)))
    b.icon:SetTexture(icon or "Interface\\Icons\\Trade_Fishing")
    if state == "on" then
        T.SetBorderColor(b, T.C.ACCENT)
        b.tag:SetText("|cff33f29eFISHING|r")
        b.icon:SetDesaturated(false)
    else
        T.SetBorderColor(b, T.C.ACCENT_BORDER)
        b.tag:SetText("|cff9aa4b4FISH|r")
        b.icon:SetDesaturated(true)
    end
    local wasShown = b:IsShown()
    b:Show()
    if not wasShown and FP.Layout then FP.Layout.RefreshUtilityDock() end
    if GameTooltip:IsOwned(b) then F.ShowTooltip(b) end
end

function F.ShowButtonAgain()
    gearDB().shown = true
    F.UpdateButton()
    FP:Print(F.ButtonState() and "Fishing button shown." or "Fishing button turned on: it appears while you carry a Fishing Pole.")
end

for _, ev in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_REGEN_ENABLED", "GET_ITEM_INFO_RECEIVED" }) do
    FP:On(ev, function() FP:Schedule("fishbtn", 0.3, F.UpdateButton) end)
end

if FP.Layout and FP.Layout.RegisterHUD then
    FP.Layout.RegisterHUD({
        key = "fishBtn", frameName = "EZGGFishButton",
        label = "EZGG: Fishing gear",
        defaultPoint = { "CENTER", "CENTER", 439, -116 },
        getFrame = function() return buildButton() end,
        preview = function() fishPreview = true; F.UpdateButton() end,
        endPreview = function() fishPreview = false; F.UpdateButton() end,
    })
end
