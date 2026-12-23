-- Offline test of Fishing.lua (1-button Cast & Reel, auto-lure, Double Right-Click,
-- camera drag guard, combat-safe override cleanup, and pole swap) with stubbed WoW APIs.
--   luajit tools/test-fishing.lua addon/EZGG
local dir = (arg[1] or "addon/EZGG") .. "/"
local FP, handlers
local printed = {}
local function newFP(db)
    FP = { db = db or {} }
    handlers = {}
    function FP:On(ev, fn) handlers[ev] = handlers[ev] or {}; table.insert(handlers[ev], fn); return true end
    function FP:Print(m) printed[#printed + 1] = m end
    function FP:Schedule(_, _, fn) fn() end
end
newFP()
local function fire(ev, ...) for _, fn in ipairs(handlers[ev] or {}) do fn(ev, ...) end end
local function fails(c, m) if not c then print("FAIL: " .. m); os.exit(1) end end

local nowTime = 100.0
function GetTime() return nowTime end

local cursorX, cursorY = 500, 500
function GetCursorPosition() return cursorX, cursorY end

local inCombat = false
function InCombatLockdown() return inCombat end

local mouselooking = false
function IsMouselooking() return mouselooking end

local mounted = false
function IsMounted() return mounted end

local dead = false
function UnitIsDeadOrGhost() return dead end

local cursorHasItem = false
function CursorHasItem() return cursorHasItem end

local cvars = {
    SoftTargetInteract = "0",
    SoftTargetInteractArc = "0",
    SoftTargetInteractRange = "15",
    SoftTargetIconGameObject = "0",
}
C_CVar = {
    GetCVar = function(k) return cvars[k] end,
    SetCVar = function(k, v) cvars[k] = tostring(v) end,
}

local equipped = { [16] = 19019, [17] = 17182 } -- combat MH & OH
function GetInventoryItemID(_, slot) return equipped[slot] end

local weaponEnchant = false
function GetWeaponEnchantInfo() return weaponEnchant, weaponEnchant and 600000 or 0 end

-- Bags: bag 0 has Nat Pagle's Pole (19022), Shiny Bauble (6529), Aquadynamic Fish Attractor (6533)
local bags = {
    [0] = { 19022, 6529, 6533, 6256 },
    [1] = {},
}
NUM_BAG_SLOTS = 1
C_Container = {
    GetContainerNumSlots = function(b) return #(bags[b] or {}) end,
    GetContainerItemID = function(b, s) return bags[b] and bags[b][s] end,
}

local itemCounts = { [6529] = 5, [6533] = 2 }
local customItemClass = {
    [99901] = { 2, 20 },  -- Custom Forever Fishing Pole
    [19019] = { 2, 7 },   -- One-handed Sword
    [11815] = { 4, 0 },   -- Trinket
}
C_Item = {
    GetItemCount = function(id) return itemCounts[id] or 0 end,
    GetItemInfoInstant = function(id)
        local c = customItemClass[id]
        if c then return id, nil, nil, nil, nil, c[1], c[2] end
        return id, nil, nil, nil, nil, 0, 0
    end,
}

C_Spell = {
    GetSpellName = function(id) if id == 7620 then return "Fishing" end end,
}

function EquipItemByName(id, slot)
    -- Swap item out of bag into slot and put old slot item into that bag slot
    local old = equipped[slot]
    for b = 0, NUM_BAG_SLOTS do
        for s = 1, #(bags[b] or {}) do
            if bags[b][s] == id then
                equipped[slot] = id
                bags[b][s] = old
                -- Fishing poles are two-handed: the off hand goes to the bags
                if slot == 16 and (id == 19022 or id == 6256) and equipped[17] then
                    table.insert(bags[1], equipped[17])
                    equipped[17] = nil
                end
                return
            end
        end
    end
end

-- Keybindings & Override bindings stubs
local bindings = {}        -- key -> command
local overrides = {}       -- ownerName -> { [key] = { cmd=..., clickBtn=..., clickMouse=... } }
local savedBindingsCount = 0
function GetBindingKey(cmd)
    local out = {}
    for k, c in pairs(bindings) do
        if c == cmd then out[#out + 1] = k end
    end
    table.sort(out)
    return out[1], out[2]
end
function SetBinding(key, cmd)
    bindings[key] = cmd
    return true
end
function GetCurrentBindingSet() return 1 end
function SaveBindings() savedBindingsCount = savedBindingsCount + 1 end
function SetOverrideBinding(owner, _, key, cmd)
    overrides[owner.name] = overrides[owner.name] or {}
    overrides[owner.name][key] = { cmd = cmd }
end
function SetOverrideBindingClick(owner, _, key, btnName, mouseBtn)
    overrides[owner.name] = overrides[owner.name] or {}
    overrides[owner.name][key] = { clickBtn = btnName, clickMouse = mouseBtn }
end
function ClearOverrideBindings(owner)
    overrides[owner.name] = {}
end

local pendingTimers = {}
C_Timer = {
    After = function(delay, fn)
        pendingTimers[#pendingTimers + 1] = { at = nowTime + delay, fn = fn }
    end,
}
local function flushTimers()
    local list = pendingTimers
    pendingTimers = {}
    for _, t in ipairs(list) do t.fn() end
end

local namedFrames = {}
local stateDrivers = {}
function RegisterStateDriver(frame, attr, cond)
    stateDrivers[frame.name] = { attr = attr, cond = cond }
end

local function makeFrame(ftype, name, parent, template)
    local f = { ftype = ftype, name = name, parent = parent, template = template, attrs = {}, scripts = {} }
    function f:SetSize(w, h) self.w, self.h = w, h end
    function f:SetPoint(...) self.point = { ... } end
    function f:RegisterForClicks(...) self.clicks = { ... } end
    function f:EnableMouseWheel(v) self.wheel = v end
    function f:EnableKeyboard(v) self.kbd = v end
    function f:SetAttribute(k, v) self.attrs[k] = v end
    function f:GetAttribute(k) return self.attrs[k] end
    function f:SetScript(ev, fn) self.scripts[ev] = fn end
    function f:HookScript(ev, fn)
        local prev = self.scripts[ev]
        self.scripts[ev] = function(...)
            if prev then prev(...) end
            fn(...)
        end
    end
    function f:SetText(t) self.text = t end
    if name then namedFrames[name] = f end
    return f
end
CreateFrame = makeFrame
UIParent = makeFrame("Frame", "UIParent")
WorldFrame = makeFrame("Frame", "WorldFrame")

assert(loadfile(dir .. "Fishing.lua"))("EZGG", FP)
local F = FP.Fishing
fails(F ~= nil, "FP.Fishing loaded")

-- 1. Pole detection (Classic + custom Forever classID=2, subClassID=20)
fails(F.IsFishingPoleID(19022), "Nat Pagle pole recognized")
fails(F.IsFishingPoleID(6256), "Basic Fishing Pole recognized")
fails(F.IsFishingPoleID(99901), "Custom Forever Fishing Pole recognized via classID=2/subClassID=20")
fails(not F.IsFishingPoleID(19019), "Combat sword rejected")
fails(not F.IsFishingPoleID(11815), "Trinket rejected")

-- 2. Best pole & best lure lookup
local bestPole = F.FindBestPoleInBags()
fails(bestPole == 19022, "picks Nat Pagle (bonus 25) over basic pole (bonus 0), got " .. tostring(bestPole))
local bestLure, bestLureCnt = F.FindBestLureInBags()
fails(bestLure and bestLure.id == 6533 and bestLureCnt == 2, "picks Aquadynamic Fish Attractor (+100) over Shiny Bauble (+25)")

-- 3. Login initializes frames, combat-safe state drivers, and WorldFrame hooks
fire("PLAYER_LOGIN")
local castBtn = namedFrames["EZGGFishCastBtn"]
fails(castBtn ~= nil, "EZGGFishCastBtn created")
fails(castBtn:GetAttribute("useOnKeyDown") == true, "castBtn uses key-down so Bindings.xml & SetOverrideBindingClick fire")
fails(stateDrivers["EZGGFishKeyOwner"] and stateDrivers["EZGGFishKeyOwner"].cond == "[combat] 1; 0", "keyOwner has combat-safe state driver")
fails(stateDrivers["EZGGFishDblClickOwner"] and stateDrivers["EZGGFishDblClickOwner"].cond == "[combat] 1; 0", "dblClickOwner has combat-safe state driver")

-- 4. TogglePole equips best pole, remembers combat weapons, enables bobber Soft-Interact
fails(not F.IsFishingPoleEquipped(), "pole not equipped initially")
fails(F.TogglePole(), "TogglePole ON succeeds")
fails(F.IsFishingPoleEquipped() and equipped[16] == 19022, "equipped Nat Pagle pole")
fails(FP.db.fishing.savedMH == 19019 and FP.db.fishing.savedOH == 17182, "remembered combat MH & OH")
fails(cvars.SoftTargetInteract == "3" and cvars.SoftTargetIconGameObject == "1", "enabled bobber Soft-Interact CVars")
local sv = FP.db.fishing.savedCVars
fails(sv and sv.SoftTargetInteract == "0" and sv.SoftTargetInteractArc == "0" and sv.SoftTargetInteractRange == "15"
    and sv.SoftTargetIconGameObject == "0", "remembered the player's original Soft-Interact CVars in FP.db")
F.EnsureBobberSoftInteract()
fails(FP.db.fishing.savedCVars.SoftTargetInteract == "0", "a 2nd Ensure doesn't overwrite the remembered originals")

-- 5. SyncCastButton auto-lure macro vs Fishing spell
F.SyncCastButton()
fails(castBtn:GetAttribute("type") == "macro" and castBtn:GetAttribute("macrotext") == "/use item:6533\n/use 16",
    "idle with pole & missing lure sets auto-lure macro")
weaponEnchant = true
F.SyncCastButton()
fails(castBtn:GetAttribute("type") == "spell" and castBtn:GetAttribute("spell") == "Fishing",
    "active weapon enchant switches cast button to Fishing spell")
weaponEnchant = false
FP.db.fishing.autoLure = false
F.SyncCastButton()
fails(castBtn:GetAttribute("type") == "spell" and castBtn:GetAttribute("spell") == "Fishing",
    "autoLure=false casts Fishing directly even without enchant")
FP.db.fishing.autoLure = true
weaponEnchant = true
F.SyncCastButton()

-- 6. True 1-Button Cast & Reel lifecycle on MB4 (EZGG's key = override binding, never a permanent bind)
local KO = "EZGGFishKeyOwner"
local function isCastOverride(key)
    local o = overrides[KO] and overrides[KO][key]
    return o and o.clickBtn == "EZGGFishCastBtn" and o.clickMouse == "LeftButton"
end
local function isReelOverride(key)
    local o = overrides[KO] and overrides[KO][key]
    return o and o.cmd == "INTERACTTARGET"
end
bindings.BUTTON4 = "CAMERAZOOMIN" -- whatever the key normally does must survive
fails(F.SetKeybind("BUTTON4"), "bound Fishing to BUTTON4")
fails(F.GetBoundKeys() == "BUTTON4" and F.GetFishKey() == "BUTTON4" and FP.db.fishing.fishKey == "BUTTON4",
    "fish key stored per character in FP.db")
fails(savedBindingsCount == 0 and bindings.BUTTON4 == "CAMERAZOOMIN", "no permanent SetBinding/SaveBindings: BUTTON4's normal binding untouched")
fails(isCastOverride("BUTTON4"), "pole equipped: BUTTON4 priority-overridden to click EZGGFishCastBtn")
fire("UNIT_SPELLCAST_CHANNEL_START", "player", nil, 7620)
fails(F.IsChanneling(), "channeling flag active")
fails(isReelOverride("BUTTON4"), "BUTTON4 dynamically overridden to INTERACTTARGET while bobbing")
fire("UNIT_SPELLCAST_CHANNEL_STOP", "player")
fails(not F.IsChanneling(), "channeling flag cleared on stop")
fails(isCastOverride("BUTTON4"), "BUTTON4 override back to Cast on stop")

-- 6b. Combat: the [combat] state driver clears the overrides; leaving combat re-applies them
inCombat = true
overrides[KO] = {} -- what the secure _onstate-combat ClearBindings() does
fire("UNIT_SPELLCAST_CHANNEL_START", "player", nil, 7620)
fails(overrides[KO].BUTTON4 == nil, "no protected override calls while in combat")
inCombat = false
fire("PLAYER_REGEN_ENABLED")
fails(isReelOverride("BUTTON4"), "still bobbing after combat: reel override re-applied")
fire("UNIT_SPELLCAST_CHANNEL_STOP", "player")
inCombat = true
overrides[KO] = {}
inCombat = false
fire("PLAYER_REGEN_ENABLED")
fails(isCastOverride("BUTTON4"), "idle after combat: cast override re-applied")

-- 6c. A Blizzard Key Bindings (Bindings.xml) key stays a normal binding and still reels in
bindings.BUTTON5 = "CLICK EZGGFishCastBtn:LeftButton"
fire("UNIT_SPELLCAST_CHANNEL_START", "player", nil, 7620)
fails(isReelOverride("BUTTON4") and isReelOverride("BUTTON5"), "both EZGG's key and the user's Bindings.xml key reel while bobbing")
fire("UNIT_SPELLCAST_CHANNEL_STOP", "player")
fails(bindings.BUTTON5 == "CLICK EZGGFishCastBtn:LeftButton" and overrides[KO].BUTTON5 == nil,
    "user's Bindings.xml key is left as a permanent binding (no cast override needed)")
local cleared = F.SetKeybind(nil)
fails(cleared and F.GetFishKey() == nil and overrides[KO].BUTTON4 == nil, "clearing EZGG's key drops its override")
fails(bindings.BUTTON5 == "CLICK EZGGFishCastBtn:LeftButton" and F.GetBoundKeys() == "BUTTON5",
    "clearing EZGG's key never touches the user's own binding")
bindings.BUTTON5 = nil
F.SetKeybind("BUTTON4")

-- 7. Double Right-Click anywhere on water + camera drag guard
-- 7a. Held camera drag (>0.25s) must NOT arm BUTTON2
nowTime = 200.0
WorldFrame.scripts.OnMouseDown(WorldFrame, "RightButton")
nowTime = 200.50
fails(not F.HandleWorldMouseUp("RightButton"), "held right-click camera turn does not arm fishing")
fails(not (overrides["EZGGFishDblClickOwner"] and overrides["EZGGFishDblClickOwner"]["BUTTON2"]), "no BUTTON2 override after drag")

-- 7b. Fast mouse-move drag (>14px) must NOT arm BUTTON2
nowTime = 202.0
cursorX, cursorY = 500, 500
WorldFrame.scripts.OnMouseDown(WorldFrame, "RightButton")
nowTime = 202.08
cursorX, cursorY = 560, 500
fails(not F.HandleWorldMouseUp("RightButton"), "quick camera flick (>14px) does not arm fishing")

-- 7c. Quick right-click tap while idle arms BUTTON2 -> EZGGFishCastBtn
nowTime = 205.0
cursorX, cursorY = 500, 500
WorldFrame.scripts.OnMouseDown(WorldFrame, "RightButton")
nowTime = 205.06
cursorX, cursorY = 502, 501
fails(F.HandleWorldMouseUp("RightButton"), "quick right-click tap arms double-click window")
fails(overrides["EZGGFishDblClickOwner"]["BUTTON2"]
    and overrides["EZGGFishDblClickOwner"]["BUTTON2"].clickBtn == "EZGGFishCastBtn",
    "idle double-right-click arms BUTTON2 -> EZGGFishCastBtn")
-- PostClick (2nd click firing castBtn) clears override immediately
nowTime = 205.20
castBtn.scripts.PostClick(castBtn)
fails(overrides["EZGGFishDblClickOwner"]["BUTTON2"] == nil, "PostClick clears BUTTON2 override immediately")
-- ...and the 2nd click's own mouse-up must NOT re-arm another window (a 3rd press would recast)
nowTime = 205.27
fails(F.HandleWorldMouseUp("RightButton"), "2nd click's mouse-up is swallowed")
fails(overrides["EZGGFishDblClickOwner"]["BUTTON2"] == nil, "2nd click's mouse-up does not re-arm BUTTON2")
local seqTimers = #pendingTimers
flushTimers()
fails(seqTimers <= 1, "no fresh double-click window was started by the 2nd mouse-up")

-- 7d. Quick right-click tap while bobbing arms BUTTON2 -> INTERACTTARGET, and expires after 0.38s
fire("UNIT_SPELLCAST_CHANNEL_START", "player", nil, 7620)
nowTime = 210.0
WorldFrame.scripts.OnMouseDown(WorldFrame, "RightButton")
nowTime = 210.05
fails(F.HandleWorldMouseUp("RightButton"), "quick tap while bobbing arms reel")
fails(overrides["EZGGFishDblClickOwner"]["BUTTON2"]
    and overrides["EZGGFishDblClickOwner"]["BUTTON2"].cmd == "INTERACTTARGET",
    "bobbing double-right-click arms BUTTON2 -> INTERACTTARGET")
flushTimers()
fails(overrides["EZGGFishDblClickOwner"]["BUTTON2"] == nil, "timer expires BUTTON2 override cleanly")
fire("UNIT_SPELLCAST_CHANNEL_STOP", "player")

-- 7e. Double right-click blocked when in combat, mounted, or mouselooking
inCombat = true
nowTime = 215.0
fails(not F.HandleWorldMouseUp("RightButton"), "blocked in combat")
inCombat = false
mounted = true
fails(not F.HandleWorldMouseUp("RightButton"), "blocked while mounted")
mounted = false
mouselooking = true
fails(not F.HandleWorldMouseUp("RightButton"), "blocked while mouselooking")
mouselooking = false

-- 8. TogglePole OFF restores combat weapons and disables double-click when pole unequipped
cvars.SoftTargetIconGameObject = "1" -- (already ours)
fails(F.TogglePole(), "TogglePole OFF succeeds")
fails(equipped[16] == 19019, "restored combat MH weapon")
fails(not F.IsFishingPoleEquipped(), "pole no longer equipped")
fails(FP.db.fishing.savedMH == nil and FP.db.fishing.savedOH == nil, "re-equipped weapons are forgotten")
nowTime = 220.0
fails(not F.HandleWorldMouseUp("RightButton"), "double-right-click inactive without Fishing Pole equipped")
fails(overrides[KO].BUTTON4 == nil, "pole unequipped: EZGG's fish key override is gone (key does its normal thing)")
fails(F.GetFishKey() == "BUTTON4", "fish key remembered for the next time a pole is equipped")
fails(cvars.SoftTargetInteract == "0" and cvars.SoftTargetInteractArc == "0" and cvars.SoftTargetInteractRange == "15"
    and cvars.SoftTargetIconGameObject == "0", "pole off: original Soft-Interact CVars restored")
fails(FP.db.fishing.savedCVars == nil, "restored CVars are no longer remembered")

-- 8b. Fast Interact (Tweaks) set SoftTargetInteract/Arc while fishing: its values win
assert(loadfile(dir .. "Tweaks.lua"))("EZGG", FP)
fails(F.TogglePole(), "TogglePole ON again")
fails(isCastOverride("BUTTON4"), "pole re-equipped: fish key override back")
FP.Tweaks.EnableFastSkinning()
fails(FP.db.fishing.savedCVars.SoftTargetInteract == nil and FP.db.fishing.savedCVars.SoftTargetInteractArc == nil,
    "Fast Interact makes Fishing forget its saved Interact/Arc originals")
F.TogglePole()
fails(cvars.SoftTargetInteract == "3" and cvars.SoftTargetInteractArc == "2", "Fast Interact values are NOT restored over")
fails(cvars.SoftTargetInteractRange == "15" and cvars.SoftTargetIconGameObject == "0", "other fishing CVars still restored")

-- 8c. A CVar the player changed by hand while fishing isn't clobbered on restore
cvars.SoftTargetInteract, cvars.SoftTargetInteractArc = "0", "0"
F.TogglePole()
cvars.SoftTargetIconGameObject = "1"; cvars.SoftTargetInteractRange = "50" -- player tweaked range by hand
F.TogglePole()
fails(cvars.SoftTargetInteractRange == "50", "hand-changed range kept")
fails(cvars.SoftTargetInteract == "0", "untouched-since CVars restored")

-- 8d. Reload mid-fishing keeps the originals (they live in FP.db), restored when the pole comes off later
F.TogglePole()
fails(FP.db.fishing.savedCVars and FP.db.fishing.savedCVars.SoftTargetInteract == "0", "originals persisted in FP.db")
local persisted = FP.db
newFP(persisted)
assert(loadfile(dir .. "Fishing.lua"))("EZGG", FP)
F = FP.Fishing
fire("PLAYER_LOGIN")
fails(cvars.SoftTargetInteract == "3", "after reload with pole on, bobber CVars stay on")
equipped[16] = 19019 -- pole swapped off by hand
fire("PLAYER_EQUIPMENT_CHANGED")
fails(cvars.SoftTargetInteract == "0" and FP.db.fishing.savedCVars == nil, "after reload, unequipping the pole restores the originals")
castBtn = namedFrames["EZGGFishCastBtn"]

-- 8e. Swap-back: a weapon that isn't in the bags (banked) stays remembered
for b = 0, NUM_BAG_SLOTS do for s2 = 1, #bags[b] do if bags[b][s2] == 19022 then bags[b][s2] = 0 end end end
bags[0][1] = 19022 -- pole in bag 0 slot 1
equipped[16], equipped[17] = 19019, 17182
F.TogglePole() -- ON: saved MH 19019, OH 17182
fails(FP.db.fishing.savedMH == 19019 and FP.db.fishing.savedOH == 17182, "pole ON saves current weapons")
for b = 0, NUM_BAG_SLOTS do for s2 = 1, #bags[b] do if bags[b][s2] == 19019 then bags[b][s2] = 0 end end end -- MH banked
F.TogglePole() -- OFF: MH missing, OH back
fails(FP.db.fishing.savedMH == 19019, "missing main hand stays remembered (not lost)")
fails(FP.db.fishing.savedOH == nil and equipped[17] == 17182, "found off hand re-equipped and forgotten")
fails(printed[#printed]:find("Not in bags", 1, true), "tells the player which weapon wasn't in the bags")
-- Equipping the pole with an empty main hand overwrites the stale saved weapon with "nothing"
equipped[16], equipped[17] = nil, nil
bags[1] = { 6256 }
FP.db.fishing.savedOH = 17182 -- stale off hand from an older session too
F.TogglePole()
fails(equipped[16] == 19022 or equipped[16] == 6256, "pole equipped")
fails(FP.db.fishing.savedMH == nil and FP.db.fishing.savedOH == nil, "stale saved weapons overwritten by current (empty) slots")

-- 9. Key capture button never leaves OnKeyDown/EnableKeyboard/mouse wheel active at rest
local capBtn = makeFrame("Button", "TestFishKeyCap")
F.AttachKeyCapture(capBtn)
fails(capBtn.kbd == false and capBtn.scripts.OnKeyDown == nil, "OnKeyDown NOT set at build time (WASD safe)")
fails(capBtn.wheel == false, "mouse wheel NOT grabbed at rest (Tweaks list still scrolls)")
capBtn.scripts.OnClick(capBtn, "LeftButton")
fails(capBtn.kbd == true and capBtn.scripts.OnKeyDown ~= nil and capBtn.wheel == true, "keyboard & wheel enabled during capture")
capBtn.scripts.OnClick(capBtn, "Button5")
fails(capBtn.kbd == false and capBtn.scripts.OnKeyDown == nil and capBtn.wheel == false, "keyboard & wheel released after MB5 capture")
fails(F.GetBoundKeys() == "BUTTON5", "captured MB5 as BUTTON5")
capBtn.scripts.OnClick(capBtn, "LeftButton")
capBtn.scripts.OnMouseWheel(capBtn, 1)
fails(F.GetFishKey() == "MOUSEWHEELUP" and capBtn.wheel == false, "wheel capture works, then wheel released")
capBtn.scripts.OnClick(capBtn, "LeftButton")
capBtn.scripts.OnHide(capBtn)
fails(capBtn.wheel == false and capBtn.kbd == false, "hiding mid-capture releases wheel & keyboard")

-- 10. Migration of a 0.3.8 permanent binding (SetBinding + SaveBindings, never recorded in FP.db)
local function migrateWith(db, binds, keepAccount)
    if not keepAccount then EZGGAccountDB = nil end
    for k in pairs(bindings) do bindings[k] = nil end
    for k, v in pairs(binds) do bindings[k] = v end
    savedBindingsCount = 0
    newFP(db)
    assert(loadfile(dir .. "Fishing.lua"))("EZGG", FP)
    F = FP.Fishing
    fire("PLAYER_LOGIN")
    return F
end
local CMD = "CLICK EZGGFishCastBtn:LeftButton"
equipped[16] = 19022
migrateWith({ fishing = { doubleClick = true, autoLure = true } }, { MOUSEWHEELUP = CMD, W = "MOVEFORWARD" })
fails(bindings.MOUSEWHEELUP == nil and savedBindingsCount == 1, "0.3.8 permanent MOUSEWHEELUP fish bind removed & saved")
fails(bindings.W == "MOVEFORWARD", "nothing else touched")
fails(FP.db.fishing.fishKey == "MOUSEWHEELUP" and FP.db.fishing.bindMigrated, "moved into the per-character override key")
fails(isCastOverride("MOUSEWHEELUP"), "migrated key works as an override while the pole is equipped")
-- runs only once: a binding the player later makes in Key Bindings stays a normal binding
bindings.BUTTON5 = CMD
fire("PLAYER_LOGIN")
fails(bindings.BUTTON5 == CMD and savedBindingsCount == 1, "migration never runs twice")
-- two permanent keys = at least one hand-made: leave both alone
migrateWith({ fishing = {} }, { BUTTON4 = CMD, BUTTON5 = CMD })
fails(bindings.BUTTON4 == CMD and bindings.BUTTON5 == CMD and savedBindingsCount == 0 and F.GetFishKey() == nil,
    "two permanent keys are left as normal bindings")
-- a character that never ran 0.3.8 (no fishing table yet) never migrates
migrateWith({}, { BUTTON4 = CMD })
fails(bindings.BUTTON4 == CMD and savedBindingsCount == 0 and F.GetFishKey() == nil, "fresh character: Bindings.xml key untouched")
-- login in combat: deferred until combat ends
inCombat = true
migrateWith({ fishing = {} }, { BUTTON3 = CMD })
fails(bindings.BUTTON3 == CMD, "no SetBinding in combat")
inCombat = false
fire("PLAYER_REGEN_ENABLED")
fails(bindings.BUTTON3 == nil and F.GetFishKey() == "BUTTON3", "migration completes after combat")

-- 11. The fish key is account-wide: set on one character, an alt fishes with it too
inCombat = false
migrateWith({ fishing = { bindMigrated = true } }, {})
F.SetKeybind("F")
fails(EZGGAccountDB and EZGGAccountDB.fishKey == "F", "setting the key stores it account-wide")
migrateWith({}, { F = "INTERACTTARGET" }, true) -- a fresh alt, same account
fails(F.GetFishKey() == "F", "an alt with no key of its own uses the account key")
fails(isCastOverride("F"), "the alt's F casts while a pole is equipped")
equipped[16] = nil
fire("UNIT_INVENTORY_CHANGED", "player"); fire("PLAYER_EQUIPMENT_CHANGED", 16); flushTimers()
fails(not isCastOverride("F"), "without a pole, F keeps its normal binding (Interact)")
equipped[16] = 19022
-- a key set before it went account-wide is shared at the next login
migrateWith({ fishing = { bindMigrated = true, fishKey = "BUTTON4" } }, {})
fails(EZGGAccountDB.fishKey == "BUTTON4", "a character's older key becomes the account key")
migrateWith({}, {}, true)
fails(F.GetFishKey() == "BUTTON4", "and other characters pick it up")
-- clearing it clears it everywhere
F.SetKeybind("")
migrateWith({ fishing = { bindMigrated = true } }, {}, true)
fails(F.GetFishKey() == nil, "clearing the key clears it for every character")
migrateWith({ fishing = { bindMigrated = true, fishKey = "BUTTON4" } }, {}, true)
fails(F.GetFishKey() == nil and EZGGAccountDB.fishKey == false, "a character's old key doesn't come back after clearing")

-- 12. Fishing gear: pole + every fishing item in the bags, and back again
fails(F.FishingBonusFromText("Equip: Increased Fishing +5.") == 5, "parses 'Increased Fishing +5'")
fails(F.FishingBonusFromText("|cff00ff00+2 Fishing|r") == 2, "parses '+2 Fishing'")
fails(F.FishingBonusFromText("Equip: Increases fishing by 10.") == 10, "parses 'Increases fishing by 10'")
fails(F.FishingBonusFromText("Shiny Fishing Lure") == nil, "no number, no bonus")

local LOC = { [19972] = "INVTYPE_HEAD", [1001] = "INVTYPE_HEAD", [2001] = "INVTYPE_HAND", [1002] = "INVTYPE_HAND",
              [2002] = "INVTYPE_FEET", [3001] = "INVTYPE_HAND" }
local TIP = { [2001] = "Equip: Increased Fishing +3.", [2002] = "+2 Fishing", [3001] = "+1 Fishing" }
local baseInstant = C_Item.GetItemInfoInstant
C_Item.GetItemInfoInstant = function(id)
    if LOC[id] then return id, nil, nil, LOC[id], nil, 4, 0 end
    return baseInstant(id)
end
local function tipFor(id) return id and { lines = { { leftText = "Item" }, { leftText = TIP[id] or "Durability" } } } or nil end
C_TooltipInfo = {
    GetBagItem = function(b, sl) return tipFor(bags[b] and bags[b][sl]) end,
    GetInventoryItem = function(_, slot) return tipFor(equipped[slot]) end,
}
C_Container.GetContainerItemInfo = function(b, sl)
    local id = bags[b] and bags[b][sl]
    return id and { itemID = id } or nil
end
C_Container.GetContainerNumFreeSlots = function() return 5, 0 end
local cursor
function PickupInventoryItem(slot) cursor = equipped[slot]; equipped[slot] = nil end
function PutItemInBackpack() table.insert(bags[0], cursor); cursor = nil end
function CursorHasItem() return cursor ~= nil end
function ClearCursor() cursor = nil end

local function resetGear()
    for k in pairs(equipped) do equipped[k] = nil end
    equipped[16], equipped[17], equipped[1], equipped[10] = 19019, 17182, 1001, 1002
    bags[0] = { 19022, 19972, 2001, 2002, 3001 }
    bags[1] = {}
    migrateWith({ fishing = { bindMigrated = true } }, {})
end
local function bagHas(id)
    for b = 0, NUM_BAG_SLOTS do for _, v in ipairs(bags[b]) do if v == id then return true end end end
    return false
end

resetGear()
fails(not F.GearOn(), "starts in normal gear")
local plan = F.PlanGear()
fails(plan[1] and plan[1].id == 19972 and plan[10] and plan[10].id == 2001 and plan[8] and plan[8].id == 2002,
    "plan: Lucky Fishing Hat, the best fishing gloves, and boots for the empty feet slot")
fails(F.PutOnGear(true), "puts the fishing gear on")
fails(equipped[16] == 19022 and equipped[1] == 19972 and equipped[10] == 2001 and equipped[8] == 2002, "pole, hat, gloves & boots on")
fails(F.GearOn(), "gear counts as on")
local locks = F.LockedItems()
fails(locks[1001] and locks[1002] and locks[19019] and locks[17182], "your own helm, gloves and weapons are locked")
fails(F.TakeOffGear(true), "takes the fishing gear off")
fails(equipped[16] == 19019 and equipped[17] == 17182 and equipped[1] == 1001 and equipped[10] == 1002, "your gear is back")
fails(equipped[8] == nil and bagHas(2002), "the feet slot was empty, so the boots go back in the bags")
fails(not F.GearOn() and next(F.LockedItems()) == nil, "nothing left remembered or locked")

-- Mounting with Travel Gear: Travel takes the gloves slot and is handed your real gloves
resetGear()
F.PutOnGear(true)
F.TakeOffGear(true, function(slot) return slot == 10 or slot == 8 end)
fails(equipped[1] == 1001 and equipped[16] == 19019, "other slots go straight back on when mounting")
fails(equipped[10] == 2001, "the slot Travel Gear is about to fill is left for it")
local handed = F.ClaimHandoff(10)
fails(handed and handed.id == 1002, "Travel is told your real gloves, not the fishing gloves")
fails(F.ClaimHandoff(10) == nil, "the handoff is claimed once")
fails(F.ClaimHandoff(8) == false, "an empty-before slot hands over 'empty'")

-- A slot you changed yourself while fishing is left alone
resetGear()
F.PutOnGear(true)
equipped[1] = 5555
F.TakeOffGear(true)
fails(equipped[1] == 5555 and equipped[10] == 1002, "your own change is kept; the rest comes back")
fails(not F.GearOn(), "and nothing is left to swap back")

-- No swaps in combat
resetGear()
inCombat = true
fails(not F.PutOnGear(true) and equipped[1] == 1001, "no gear swap in combat")
inCombat = false

-- Clients without the deprecated EquipItemByName global: the pole swaps through C_Item
resetGear()
local globalEquip = EquipItemByName
EquipItemByName = nil
C_Item.EquipItemByName = globalEquip
fails(F.PutOnGear(true) and equipped[16] == 19022, "pole goes on through C_Item.EquipItemByName")
fails(F.TakeOffGear(true) and equipped[16] == 19019 and equipped[17] == 17182, "weapons come back through C_Item too")
-- No way to equip at all: say so and remember nothing
resetGear()
C_Item.EquipItemByName = nil
fails(not F.TogglePole(true) and equipped[16] == 19019, "no equip function: the swap reports failure")
fails(FP.db.fishing.savedMH == nil, "and no weapon is remembered")
fails(printed[#printed]:find("Couldn't equip", 1, true), "and the player is told")
EquipItemByName = globalEquip

print("PASS: Fishing.lua (1-button cast & reel, override keys + migration, CVar restore, auto-lure, double right-click, drag guard, pole swap)")
