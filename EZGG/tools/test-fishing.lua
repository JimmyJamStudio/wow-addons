-- Offline test of Fishing.lua (1-button Cast & Reel, auto-lure, Double Right-Click,
-- camera drag guard, combat-safe override cleanup, and pole swap) with stubbed WoW APIs.
--   luajit tools/test-fishing.lua addon/EZGG
local dir = (arg[1] or "addon/EZGG") .. "/"
local FP = { db = {} }
local handlers = {}
function FP:On(ev, fn) handlers[ev] = handlers[ev] or {}; table.insert(handlers[ev], fn); return true end
local printed = {}
function FP:Print(m) printed[#printed + 1] = m end
function FP:Schedule(_, _, fn) fn() end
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
fails(stateDrivers["EZGGFishKeyReelOwner"] and stateDrivers["EZGGFishKeyReelOwner"].cond == "[combat] 1; 0", "keyReelOwner has combat-safe state driver")
fails(stateDrivers["EZGGFishDblClickOwner"] and stateDrivers["EZGGFishDblClickOwner"].cond == "[combat] 1; 0", "dblClickOwner has combat-safe state driver")

-- 4. TogglePole equips best pole, remembers combat weapons, enables bobber Soft-Interact
fails(not F.IsFishingPoleEquipped(), "pole not equipped initially")
fails(F.TogglePole(), "TogglePole ON succeeds")
fails(F.IsFishingPoleEquipped() and equipped[16] == 19022, "equipped Nat Pagle pole")
fails(FP.db.fishing.savedMH == 19019 and FP.db.fishing.savedOH == 17182, "remembered combat MH & OH")
fails(cvars.SoftTargetInteract == "3" and cvars.SoftTargetIconGameObject == "1", "enabled bobber Soft-Interact CVars")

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

-- 6. True 1-Button Cast & Reel lifecycle on MB4
fails(F.SetKeybind("BUTTON4"), "bound Fishing to BUTTON4")
fails(F.GetBoundKeys() == "BUTTON4" and savedBindingsCount == 1, "saved BUTTON4 binding")
fire("UNIT_SPELLCAST_CHANNEL_START", "player", nil, 7620)
fails(F.IsChanneling(), "channeling flag active")
fails(overrides["EZGGFishKeyReelOwner"] and overrides["EZGGFishKeyReelOwner"]["BUTTON4"]
    and overrides["EZGGFishKeyReelOwner"]["BUTTON4"].cmd == "INTERACTTARGET",
    "BUTTON4 dynamically overridden to INTERACTTARGET while bobbing")
fire("UNIT_SPELLCAST_CHANNEL_STOP", "player")
fails(not F.IsChanneling(), "channeling flag cleared on stop")
fails(overrides["EZGGFishKeyReelOwner"]["BUTTON4"] == nil, "BUTTON4 override cleared back to Cast on stop")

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
castBtn.scripts.PostClick(castBtn)
fails(overrides["EZGGFishDblClickOwner"]["BUTTON2"] == nil, "PostClick clears BUTTON2 override immediately")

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
fails(F.TogglePole(), "TogglePole OFF succeeds")
fails(equipped[16] == 19019, "restored combat MH weapon")
fails(not F.IsFishingPoleEquipped(), "pole no longer equipped")
nowTime = 220.0
fails(not F.HandleWorldMouseUp("RightButton"), "double-right-click inactive without Fishing Pole equipped")

-- 9. Key capture button never leaves OnKeyDown/EnableKeyboard active at rest
local capBtn = makeFrame("Button", "TestFishKeyCap")
F.AttachKeyCapture(capBtn)
fails(capBtn.kbd == false and capBtn.scripts.OnKeyDown == nil, "OnKeyDown NOT set at build time (WASD safe)")
capBtn.scripts.OnClick(capBtn, "LeftButton")
fails(capBtn.kbd == true and capBtn.scripts.OnKeyDown ~= nil, "OnKeyDown enabled during capture")
capBtn.scripts.OnClick(capBtn, "Button5")
fails(capBtn.kbd == false and capBtn.scripts.OnKeyDown == nil, "OnKeyDown cleared after MB5 capture")
fails(F.GetBoundKeys() == "BUTTON5", "captured MB5 as BUTTON5")

print("PASS: Fishing.lua (1-button cast & reel, auto-lure, double right-click, drag guard, pole swap)")
