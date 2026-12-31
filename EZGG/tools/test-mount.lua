-- Offline unit tests for UI.lua:
--   1. Mount / Dismount HUD button:
--      - Auto-hides cleanly when a character has 0 mounts (level 1-39)
--      - preferEpic=true automatically falls back to 60% mounts when no 100% epic mount is owned
--      - preferEpic=true restricts Random mode to ONLY 100% epic mounts once an epic mount is usable
--      - preferEpic=false rolls across both 60% and 100% mounts
--      - Classic bag-item mounts (classID 15, subClassID 5) work alongside C_MountJournal
--      - onlyMounted hides button while unmounted and shows while mounted
--   2. Restock Counter layout modes (bar / vertical / grid2 / grid3) & live HUD style switching.

local dir = arg[1] or "addon/EZGG"
local function fails(cond, msg)
    if not cond then
        io.stderr:write("FAIL: " .. tostring(msg) .. "\n")
        os.exit(1)
    end
end

local function makeRegion(kind)
    local r = { _kind = kind, _shown = true, _alpha = 1, _text = "", _w = 60, _h = 14 }
    function r:SetAllPoints() end
    function r:ClearAllPoints() end
    function r:SetPoint() end
    function r:SetSize(w, h) self._w, self._h = w or 0, h or 0 end
    function r:SetWidth(w) self._w = w or 0 end
    function r:SetHeight(h) self._h = h or 0 end
    function r:GetWidth() return self._w end
    function r:GetHeight() return self._h end
    function r:GetStringWidth() return #tostring(self._text or "") * 5 end
    function r:GetStringHeight() return 12 end
    function r:SetColorTexture(cr, cg, cb, ca) self._color = { cr, cg, cb, ca } end
    function r:SetTexture(t) self._tex = t end
    function r:GetTexture() return self._tex end
    function r:SetTexCoord() end
    function r:SetVertexColor() end
    function r:SetDesaturated(v) self._grey = v end
    function r:SetText(t) self._text = t or "" end
    function r:GetText() return self._text end
    function r:SetTextColor() end
    function r:SetJustifyH() end
    function r:SetWordWrap() end
    function r:SetFontObject() end
    function r:SetFont(p, s, fl) self._font, self._fontSize, self._fontFlags = p, s, fl or "" end
    function r:GetFont() return self._font or "Fonts\\ARIALN.TTF", self._fontSize or 11, self._fontFlags or "" end
    function r:SetShadowOffset() end
    function r:SetShadowColor() end
    function r:Show() self._shown = true end
    function r:Hide() self._shown = false end
    function r:SetShown(v) self._shown = v and true or false end
    function r:IsShown() return self._shown end
    function r:SetAlpha(a) self._alpha = a end
    return r
end

local function makeFrame(ftype, name, parent, template)
    local f = makeRegion(ftype or "Frame")
    f._name, f._parent, f._template = name, parent, template
    f._scripts, f._attrs, f._scale, f._level = {}, {}, 1, 1
    function f:SetFrameStrata() end
    function f:SetFrameLevel(l) self._level = l end
    function f:GetFrameLevel() return self._level end
    function f:SetScale(s) self._scale = s end
    function f:GetScale() return self._scale end
    function f:SetClampedToScreen() end
    function f:SetMovable() end
    function f:EnableMouse() end
    function f:EnableMouseWheel() end
    function f:RegisterForDrag() end
    function f:RegisterForClicks() end
    function f:SetHighlightTexture() end
    function f:SetAttribute(k, v) self._attrs[k] = v end
    function f:GetAttribute(k) return self._attrs[k] end
    function f:SetScript(ev, fn) self._scripts[ev] = fn end
    function f:HookScript(ev, fn)
        local prev = self._scripts[ev]
        self._scripts[ev] = function(...) if prev then prev(...) end; fn(...) end
    end
    function f:CreateTexture() return makeRegion("Texture") end
    function f:CreateFontString() return makeRegion("FontString") end
    function f:SetFontString(fs) self._fs = fs end
    function f:GetFontString() return self._fs end
    function f:SetNormalFontObject() end
    function f:SetHighlightFontObject() end
    function f:SetDisabledFontObject() end
    function f:SetEnabled() end
    function f:GetPoint() return "TOP", UIParent, "TOP", 0, -120 end
    if name then _G[name] = f end
    return f
end

function CreateFrame(ftype, name, parent, template) return makeFrame(ftype, name, parent, template) end
UIParent = makeFrame("Frame", "UIParent")
UISpecialFrames = {}
StaticPopupDialogs = {}
GameTooltip = makeFrame("GameTooltip", "GameTooltip")
function GameTooltip:SetOwner() end
function GameTooltip:AddLine() end
function GameTooltip:AddDoubleLine() end
function tinsert(t, v) t[#t + 1] = v end
function InCombatLockdown() return false end
function GetTime() return 100 end
local isMounted = false
function IsMounted() return isMounted end
local playerLevel = 40
function UnitLevel() return playerLevel end

-- Mount Journal + Bag mount stubs
local journalMounts = {}
local spellDesc = {
    [6654]  = "Summons and dismisses a rideable Brown Wolf. Increases speed by 60%.",
    [23250] = "Summons and dismisses a rideable Swift Brown Wolf. This is a very fast mount (100%).",
}
function GetSpellDescription(id) return spellDesc[id] end
local summonedIDs, dismountedCount = {}, 0
function Dismount() dismountedCount = dismountedCount + 1 end
C_MountJournal = {
    GetMountIDs = function()
        local ids = {}
        for id in pairs(journalMounts) do ids[#ids + 1] = id end
        table.sort(ids)
        return ids
    end,
    GetMountInfoByID = function(id)
        local m = journalMounts[id]
        if not m then return nil end
        return m.name, m.spellID, m.icon, false, m.isUsable, 0, m.isFav, false, nil, false, m.isCollected, id
    end,
    SummonByID = function(id) summonedIDs[#summonedIDs + 1] = id end,
}

local bagSlots = {}
local itemMeta = {
    -- Horn of the Brown Wolf (60%, quality 3, req 40, Misc/Mount 15/5)
    [5668]  = { name = "Horn of the Brown Wolf", quality = 3, minLvl = 40, icon = 132266, classID = 15, subClassID = 5 },
    -- Horn of the Swift Brown Wolf (100% epic, quality 4, req 60, Misc/Mount 15/5)
    [18796] = { name = "Horn of the Swift Brown Wolf", quality = 4, minLvl = 60, icon = 132266, classID = 15, subClassID = 5 },
}
C_Container = {
    GetContainerNumSlots = function(b) return b == 0 and #bagSlots or 0 end,
    GetContainerItemInfo = function(b, s) return b == 0 and bagSlots[s] or nil end,
}
function GetItemInfoInstant(id)
    local m = itemMeta[id]
    if not m then return nil end
    return id, nil, nil, nil, m.icon, m.classID, m.subClassID
end
function GetItemInfo(id)
    local m = itemMeta[id]
    if not m then return nil end
    return m.name, nil, m.quality, m.minLvl, m.minLvl, nil, nil, nil, nil, m.icon, nil, m.classID, m.subClassID
end
function GetItemSpell(id)
    if id == 5668 then return "Brown Wolf", 6654 end
    if id == 18796 then return "Swift Brown Wolf", 23250 end
end

local restockRows = {
    { key = "food",    short = "Food",    label = "Food",    count = 20, target = 20, min = 5, bank = 0 },
    { key = "drink",   short = "Drink",   label = "Drink",   count = 15, target = 20, min = 5, bank = 0 },
    { key = "ammo",    short = "Arrows",  label = "Arrows",  count = 1200, target = 1600, min = 400, bank = 0 },
    { key = "bandage", short = "Bandages", label = "Bandages", count = 10, target = 20, min = 5, bank = 0 },
}

local FP = {
    version = "0.1.0",
    db = {
        counter = { shown = true, locked = false, layout = "bar" },
        mountBtn = { shown = true, onlyMounted = false, preferEpic = true, mode = "random", pick = nil },
        minimap = { shown = false, angle = 200 },
        hudStyle = "glass",
        hudFont = "sans",
        hudFontSize = "normal",
        alertStyle = "banner",
        cats = {},
        triggers = {},
        keep = {},
        questMarks = {},
        tracker = {},
    },
    Items = {
        BagIDs = function() return { 0 } end,
        CountAll = function()
            local c = {}
            for _, slot in ipairs(bagSlots) do
                c[slot.itemID] = (c[slot.itemID] or 0) + (slot.stackCount or 1)
            end
            return c
        end,
        Name = function(id) return itemMeta[id] and itemMeta[id].name or ("item " .. id) end,
        Icon = function() return 134400 end,
        WantedAmmo = function() return 2 end,
        PICKABLE = {},
    },
    Restock = {
        Rows = function() return restockRows end,
        LevelNotes = function() return {} end,
    },
    CATEGORIES = {},
}
local eventHandlers = {}
function FP:On(ev, fn)
    eventHandlers[ev] = eventHandlers[ev] or {}
    eventHandlers[ev][#eventHandlers[ev] + 1] = fn
end
local function fire(ev, ...)
    for _, fn in ipairs(eventHandlers[ev] or {}) do fn(ev, ...) end
end
function FP:Print() end
function FP:Refresh() if FP.UI then FP.UI.Update() end end
function FP:Schedule(_, _, fn) if fn then fn() end end

assert(loadfile(dir .. "/Theme.lua"))("EZGG", FP)
assert(loadfile(dir .. "/UI.lua"))("EZGG", FP)
local UI = FP.UI

-- 1. Zero mounts (lvl 1-39): Mount button MUST auto-hide cleanly without breaking!
UI.UpdateMountButton()
local mb = _G.EZGGMountButton
fails(not mb or not mb:IsShown(), "Character with 0 mounts keeps Mount button hidden cleanly")

local function clickMount(mb)
    if mb._scripts.PreClick then mb._scripts.PreClick(mb, "LeftButton") end
    if mb._scripts.PostClick then mb._scripts.PostClick(mb, "LeftButton") end
end

-- 2. Level 40 with a 60% bag mount (Horn of the Brown Wolf): preferEpic=true falls back to 60%!
bagSlots = { { itemID = 5668, stackCount = 1 } }
fire("BAG_UPDATE_DELAYED") -- the mount list is cached until bags (or the journal) change
UI.UpdateMountButton()
mb = _G.EZGGMountButton
fails(mb and mb:IsShown(), "Character with 60% bag mount shows Mount button")
clickMount(mb)
fails(mb:GetAttribute("macrotext1") and mb:GetAttribute("macrotext1"):find("item:5668"),
    "preferEpic=true falls back to 60% bag mount when no epic mount is usable: " .. tostring(mb:GetAttribute("macrotext1")))

-- 3. Level 60 with BOTH 60% + 100% epic mount -> preferEpic=true ONLY summons the 100% epic mount (ID 2)!
playerLevel = 60
journalMounts = {
    [1] = { name = "Brown Wolf", spellID = 6654, icon = 132266, isUsable = true, isCollected = true, isFav = false },
    [2] = { name = "Swift Brown Wolf", spellID = 23250, icon = 132266, isUsable = true, isCollected = true, isFav = false },
}
bagSlots = {}
summonedIDs = {}
for _ = 1, 20 do
    clickMount(mb)
    fails(summonedIDs[#summonedIDs] == 2,
        "preferEpic=true strictly filters Random mode to 100% epic mount (ID 2), got " .. tostring(summonedIDs[#summonedIDs]))
end

-- Some level-60 mounts give no speed in their spell text; they're 100% mounts and must be rolled too.
for spellID, name in pairs({
    [1309109] = "Cerulean Prideclaw", [1309381] = "Mossmane Groverunner", [1302661] = "Spectral Bear",
    [1321233] = "Spectral Wolf Pack", [1321221] = "Crimson Rooster", [1321200] = "Verdant Sea Turtle",
    [1301636] = "Pack Kodo", [64659] = "Venomhide Ravasaur",
}) do
    spellDesc[spellID] = "Summons and dismisses this mount."
    journalMounts[4] = { name = name, spellID = spellID, icon = 132266, isUsable = true, isCollected = true, isFav = false }
    local saw = false
    for _ = 1, 20 do
        clickMount(mb)
        local last = summonedIDs[#summonedIDs]
        fails(last ~= 1, "preferEpic=true still skips the 60% mount with " .. name .. " owned")
        if last == 4 then saw = true end
    end
    fails(saw, "preferEpic=true rolls " .. name .. " as a 100% mount")
end
-- Striped Nightsaber is a 60% mount, unlike the level-60 Nightsaber.
spellDesc[10793] = "Summons and dismisses a rideable Sabre Cat."
journalMounts[4] = { name = "Striped Nightsaber", spellID = 10793, icon = 132266, isUsable = true, isCollected = true, isFav = false }
for _ = 1, 20 do
    clickMount(mb)
    fails(summonedIDs[#summonedIDs] == 2, "preferEpic=true skips Striped Nightsaber (60%)")
end
journalMounts[4] = nil

-- Unchecking preferEpic allows both 60% (ID 1) and 100% (ID 2) mounts to be rolled!
FP.db.mountBtn.preferEpic = false
local sawRegular, sawEpic = false, false
for _ = 1, 60 do
    clickMount(mb)
    local last = summonedIDs[#summonedIDs]
    if last == 2 then sawEpic = true elseif last == 1 then sawRegular = true end
end
fails(sawRegular and sawEpic, "preferEpic=false rolls across both 60% and 100% mounts")

-- 4. onlyMounted=true hides while unmounted and shows DISMOUNT while mounted (and clicking calls Dismount)!
FP.db.mountBtn.onlyMounted = true
isMounted = false
UI.UpdateMountButton()
fails(not mb:IsShown(), "onlyMounted=true hides button while unmounted")
isMounted = true
UI.UpdateMountButton()
fails(mb:IsShown(), "onlyMounted=true shows DISMOUNT button while mounted")
local beforeDismount = dismountedCount
clickMount(mb)
fails(dismountedCount == beforeDismount + 1, "Clicking Mount button while mounted calls Dismount()")
FP.db.mountBtn.onlyMounted = false
isMounted = false

-- 4b. Mount list cache: aura/refresh updates reuse the list; only list-changing events rescan.
local infoCalls = 0
local origMountInfo = C_MountJournal.GetMountInfoByID
C_MountJournal.GetMountInfoByID = function(id) infoCalls = infoCalls + 1; return origMountInfo(id) end
UI.UpdateMountButton()
infoCalls = 0
for _ = 1, 10 do
    fire("UNIT_AURA", "player")
    UI.UpdateMountButton()
end
fire("COMPANION_UPDATE", nil) -- another player's pet
fire("PLAYER_REGEN_DISABLED")
fails(infoCalls == 0, "Aura changes and HUD refreshes reuse the cached mount list (journal calls: " .. infoCalls .. ")")
journalMounts[3] = { name = "Black Wolf", spellID = 6653, icon = 132267, isUsable = true, isCollected = true, isFav = false }
fire("NEW_MOUNT_ADDED")
fails(infoCalls == 3, "NEW_MOUNT_ADDED rescans the journal once, got " .. infoCalls .. " journal calls")
local cached = UI._CollectMounts()
local hasBlack = false
for _, m in ipairs(cached) do if m.id == 3 then hasBlack = true end end
fails(hasBlack, "Newly learned mount appears in the cached list")
infoCalls = 0
fire("BAG_UPDATE_DELAYED")
UI.UpdateMountButton()
fails(infoCalls == 0, "Bag updates rescan only bag mounts, not the journal")
fire("COMPANION_UPDATE", "MOUNT")
UI.UpdateMountButton()
fails(infoCalls == 3, "The player's own COMPANION_UPDATE (MOUNT) rescans the journal")
-- Mounted: the active mount is looked up once per mount-up, not on every aura change.
journalMounts[3].active = true
local origInfo2 = C_MountJournal.GetMountInfoByID
C_MountJournal.GetMountInfoByID = function(id)
    infoCalls = infoCalls + 1
    local m = journalMounts[id]
    if not m then return nil end
    return m.name, m.spellID, m.icon, m.active or false, m.isUsable, 0, m.isFav, false, nil, false, m.isCollected, id
end
isMounted = true
fire("PLAYER_MOUNT_DISPLAY_CHANGED")
infoCalls = 0
for _ = 1, 5 do fire("UNIT_AURA", "player") end
fails(infoCalls == 0 and mb._activeMountName == "Black Wolf" and mb.icon._tex == 132267,
    "Active mount is cached while mounted (calls " .. infoCalls .. ", name " .. tostring(mb._activeMountName) .. ")")
isMounted = false
fire("PLAYER_MOUNT_DISPLAY_CHANGED")
C_MountJournal.GetMountInfoByID = origMountInfo
journalMounts[3] = nil
fire("NEW_MOUNT_ADDED")

-- 5. Restock Counter layout modes: bar, vertical, grid2, grid3 + HUD styles
FP.db.counter.layout = "bar"
UI.Update()
local cnt = _G.EZGGCounter
fails(cnt and cnt:IsShown() and cnt.text:IsShown(), "Counter 'bar' layout renders single horizontal bar")
local barW, barH = cnt:GetWidth(), cnt:GetHeight()

FP.db.counter.layout = "vertical"
UI.Update()
fails(not cnt.text:IsShown() and cnt:GetHeight() > barH, "Counter 'vertical' layout stacks 4 rows taller than bar")

FP.db.counter.layout = "grid2"
UI.Update()
local grid2W, grid2H = cnt:GetWidth(), cnt:GetHeight()
fails(grid2H < 60 and grid2W > 150, "Counter 'grid2' renders 2x2 grid")

FP.db.hudStyle = "minimal"
UI.ApplyStyle()
fails(cnt._fpBg._color[4] == 0, "Counter inherits Minimal (Transparent) HUD style")

-- 6. Quick Potion / Consumable Bar (2 or 4 combat-safe buttons + Auto-Best potion selection!)
itemMeta[13446] = { name = "Major Healing Potion", classID = 0, subClassID = 1, icon = 134834 }
itemMeta[3928]  = { name = "Superior Healing Potion", classID = 0, subClassID = 1, icon = 134833 }
itemMeta[13444] = { name = "Major Mana Potion", classID = 0, subClassID = 1, icon = 134856 }
itemMeta[14530] = { name = "Heavy Runecloth Bandage", classID = 0, subClassID = 7, icon = 133685 }
itemMeta[13445] = { name = "Elixir of Superior Defense", classID = 0, subClassID = 2, icon = 134846 }
C_Item = C_Item or {}
local origInstant = C_Item.GetItemInfoInstant or GetItemInfoInstant
C_Item.GetItemInfoInstant = function(id)
    local m = itemMeta[id]
    if m and m.classID ~= nil then
        return id, "Consumable", "Potion", m.equipLoc or "", m.icon, m.classID, m.subClassID or 0
    end
    return origInstant and origInstant(id)
end
bagSlots = {
    { itemID = 3928,  stackCount = 4, hyperlink = "|Hitem:3928:|h[Superior Healing Potion]|h" },
    { itemID = 13446, stackCount = 5, hyperlink = "|Hitem:13446:|h[Major Healing Potion]|h" },
    { itemID = 13444, stackCount = 3, hyperlink = "|Hitem:13444:|h[Major Mana Potion]|h" },
    { itemID = 14530, stackCount = 12, hyperlink = "|Hitem:14530:|h[Heavy Runecloth Bandage]|h" },
    { itemID = 13445, stackCount = 2, hyperlink = "|Hitem:13445:|h[Elixir of Superior Defense]|h" },
}
FP.db.hudStyle = "glass"
UI.UpdatePotionBar()
local pb = _G.EZGGPotionBar
local pb1, pb2, pb3, pb4 = _G.EZGGPotionBtn1, _G.EZGGPotionBtn2, _G.EZGGPotionBtn3, _G.EZGGPotionBtn4
fails(pb and pb:IsShown(), "Quick Potion Bar shown by default")
fails(pb1 and pb1:GetAttribute("type2") == "item" and pb1:GetAttribute("item2") == "item:13446" and pb1:GetAttribute("type1") == nil,
    "Slot 1 defaults to Right-click (bag style) and picks Major Healing Potion (13446) over Superior (3928), got " .. tostring(pb1 and pb1:GetAttribute("item2")))
fails(pb2 and pb2:GetAttribute("item2") == "item:13444", "Slot 2 Auto-Best Mana picks Major Mana Potion (13444)")
fails(pb3 and pb3:GetAttribute("item2") == "item:14530", "Slot 3 Auto-Best Bandage picks Heavy Runecloth Bandage (14530)")
fails(pb4 and pb4:IsShown() and pb4:GetAttribute("type2") == nil, "Slot 4 starts with Auto-Food (empty when no food in bags)")

-- Click mode switching: Left-click mode & Either-click mode
FP.db.potionBar.useClick = "left"
UI.UpdatePotionBar()
fails(pb1:GetAttribute("type1") == "item" and pb1:GetAttribute("item1") == "item:13446" and pb1:GetAttribute("type2") == nil,
    "Left-click mode binds item to type1/item1")
FP.db.potionBar.useClick = "both"
UI.UpdatePotionBar()
fails(pb1:GetAttribute("type1") == "item" and pb1:GetAttribute("type2") == "item",
    "Either-click mode binds item to both type1 and type2")
FP.db.potionBar.useClick = "right"
UI.UpdatePotionBar()

-- Default max cap is 8: slot 5 is the water slot (mana users), empty 6-8 collapse behind '+'.
local pb5, pb6, pb8, addBtn = _G.EZGGPotionBtn5, _G.EZGGPotionBtn6, _G.EZGGPotionBtn8, _G.EZGGPotionAddBtn
fails(FP.db.potionBar.slots[5] and FP.db.potionBar.slots[5].auto == "water", "New bars for mana users get a water slot")
fails(pb5:IsShown() and not pb6:IsShown() and not pb8:IsShown() and addBtn and addBtn:IsShown(),
    "Empty slots 6-8 auto-collapse by default and show the slim + expand button")

-- Assigning an item to Slot 6 automatically expands the bar to show Slot 6 (keeping 7-8 collapsed)!
FP.db.potionBar.slots[6] = { kind = "item", id = 13445 }
UI.UpdatePotionBar()
fails(pb6:IsShown() and not pb8:IsShown() and addBtn:IsShown(),
    "Adding an item to Slot 6 expands Slot 6 automatically while keeping 7-8 collapsed")
FP.db.potionBar.slots[6] = nil
UI.UpdatePotionBar()
fails(not pb6:IsShown(), "Clearing Slot 6 collapses it cleanly")

-- An item kept in the reagent bag (bag 5), like a Demonic Rune, still counts and can be used.
do
    local realC, realBagIDs = C_Container, FP.Items.BagIDs
    local reagentBag = { { itemID = 12662, stackCount = 4, hyperlink = "|Hitem:12662:|h[Demonic Rune]|h" } }
    C_Container = {
        GetContainerNumSlots = function(b) return (b == 0 and #bagSlots) or (b == 5 and #reagentBag) or 0 end,
        GetContainerItemInfo = function(b, s) return (b == 0 and bagSlots[s]) or (b == 5 and reagentBag[s]) or nil end,
    }
    FP.Items.BagIDs = function() return { 0, 5 } end
    itemMeta[12662] = { name = "Demonic Rune", classID = 0, subClassID = 0, icon = 134417 }
    FP.db.potionBar.slots[6] = { kind = "item", id = 12662 }
    UI.UpdatePotionBar()
    fails(pb6:IsShown() and pb6.count:GetText() == "4" and pb6:GetAttribute("item2") == "item:12662",
        "A Demonic Rune in the reagent bag shows its count (4) on the bar, got " .. tostring(pb6.count:GetText()))
    FP.db.potionBar.slots[6] = nil
    C_Container, FP.Items.BagIDs, itemMeta[12662] = realC, realBagIDs, nil
    UI.UpdatePotionBar()
end

-- A bar full at Max slots (8) keeps its + and grows when you fill the next slot.
for s = 6, 8 do FP.db.potionBar.slots[s] = { kind = "item", id = 13445 } end
UI.UpdatePotionBar()
fails(pb8:IsShown() and addBtn:IsShown(), "A full 8-slot bar still shows + (room up to 12)")
do
    local realPick, picked = UI.PickList, nil
    UI.PickList = function(_, entries) picked = entries end
    addBtn._scripts.OnClick(addBtn)
    UI.PickList = realPick
    fails(picked ~= nil, "+ on a full bar opens the slot picker")
    fails(FP.db.potionBar.count == 8, "Opening the picker alone leaves Max slots at 8")
    local pickAuto
    for _, e in ipairs(picked or {}) do
        if e.text and e.text:find("Best Bandage", 1, true) then pickAuto = e.value end
    end
    if pickAuto then pickAuto() end
    fails(FP.db.potionBar.count == 10 and FP.db.potionBar.slots[9] and _G.EZGGPotionBtn9:IsShown()
        and not _G.EZGGPotionBtn10:IsShown() and addBtn:IsShown(),
        "Picking for slot 9 raises Max slots to 10, shows slot 9 and keeps 10 collapsed, got count " .. tostring(FP.db.potionBar.count))
end
for s = 6, 9 do FP.db.potionBar.slots[s] = nil end
FP.db.potionBar.count = 8
UI.UpdatePotionBar()

-- Unchecking collapseExtra shows all 8 slots in 2-Row Grid (4x2 block)!
FP.db.potionBar.collapseExtra = false
FP.db.potionBar.count = 8
FP.db.potionBar.layout = "grid"
FP.db.potionBar.vertical = false
UI.UpdatePotionBar()
fails(pb8 and pb8:IsShown() and not addBtn:IsShown() and pb:GetHeight() > 80,
    "8-slot 2-Row Grid with collapseExtra=false shows all 8 slots and hides + button")

-- Switching to 2 slots shrinks bar and hides slots 3-8!
FP.db.potionBar.count = 2
FP.db.potionBar.layout = "row"
UI.UpdatePotionBar()
fails(pb1:IsShown() and pb2:IsShown() and not pb3:IsShown() and not pb4:IsShown() and not addBtn:IsShown(),
    "2-slot mode shows only slots 1 & 2 and hides + button")

-- Vertical layout swaps dimensions cleanly
FP.db.potionBar.count = 4
FP.db.potionBar.layout = "col"
FP.db.potionBar.vertical = true
UI.UpdatePotionBar()
fails(pb:GetHeight() > pb:GetWidth(), "Vertical layout makes bar taller than wide")

-- 10 slots: a 2-row grid of 5 x 2.
FP.db.potionBar.count = 10
FP.db.potionBar.collapseExtra = false
FP.db.potionBar.layout = "grid"
FP.db.potionBar.vertical = false
UI.UpdatePotionBar()
local pb10 = _G.EZGGPotionBtn10
fails(pb10 and pb10:IsShown() and FP.db.potionBar.count == 10, "10-slot bar shows slot 10")
fails(math.abs(pb:GetWidth() - (6 * 2 + 40 * 5 + 4 * 4)) < 1, "10 slots make a 5-wide grid, got " .. tostring(pb:GetWidth()))
FP.db.potionBar.count = 12
UI.UpdatePotionBar()
fails(_G.EZGGPotionBtn12 and _G.EZGGPotionBtn12:IsShown() and FP.db.potionBar.count == 12, "12-slot bar shows slot 12")
fails(math.abs(pb:GetWidth() - (6 * 2 + 40 * 6 + 4 * 5)) < 1, "12 slots make a 6-wide grid, got " .. tostring(pb:GetWidth()))
FP.db.potionBar.count = 14
UI.UpdatePotionBar()
fails(FP.db.potionBar.count == 8, "An invalid count falls back to 8")

-- A bar saved before the water slot existed gets water once, in its first empty slot.
local savedBar = FP.db.potionBar
FP.db.potionBar = { slots = {
    [1] = { kind = "auto", auto = "heal" }, [2] = { kind = "auto", auto = "mana" },
    [3] = { kind = "item", id = 13445 },
} }
UI.UpdatePotionBar()
fails(FP.db.potionBar.slots[4] and FP.db.potionBar.slots[4].auto == "water", "Existing bar gains water in its first empty slot")
FP.db.potionBar.slots[4] = nil
UI.UpdatePotionBar()
fails(FP.db.potionBar.slots[4] == nil, "Removing the water slot sticks")
FP.db.potionBar = savedBar
UI.UpdatePotionBar()

-- Auto-Best Food is class-aware AND beats higher-ilvl plain food (Alterac Swiss) & ignores pure drinks!
FP.Crafting = {
    ItemSummary = function(id)
        if id == 13928 then return "+10 Agi" end
        if id == 20452 then return "+20 Str" end
        if id == 13931 then return "+8 MP5" end
        if id == 18045 then return "+12 Sta, +12 Spi" end
        if id == 8932  then return "2148 HP" end
        if id == 8079  then return "4200 Mana" end
    end,
}
local foodList = {
    { id = 8932,  name = "Alterac Swiss",          classID = 0, subClassID = 5, ilvl = 55, count = 10 },
    { id = 18045, name = "Tender Wolf Steak",      classID = 0, subClassID = 5, ilvl = 50, count = 5  },
    { id = 8079,  name = "Conjured Crystal Water", classID = 0, subClassID = 5, ilvl = 65, count = 20 },
}
local pickedFood = UI._ResolveAutoPotion("food", foodList, {})
fails(pickedFood and pickedFood.id == 18045,
    "Auto-Best Food picks Tender Wolf Steak (+12 Sta, +12 Spi) over Alterac Swiss (2148 HP) and Crystal Water, got " .. tostring(pickedFood and pickedFood.name))

-- Class-aware food choice across Grilled Squid (+10 Agi), Smoked Desert Dumplings (+20 Str), Nightfin Soup (+8 MP5)
local richFood = {
    { id = 18045, name = "Tender Wolf Steak",      classID = 0, subClassID = 5, ilvl = 50, count = 5 },
    { id = 13928, name = "Grilled Squid",          classID = 0, subClassID = 5, ilvl = 55, count = 5 },
    { id = 20452, name = "Smoked Desert Dumplings",classID = 0, subClassID = 5, ilvl = 60, count = 5 },
    { id = 13931, name = "Nightfin Soup",          classID = 0, subClassID = 5, ilvl = 55, count = 5 },
}
local origUnitClass = UnitClass
UnitClass = function() return "Hunter", "HUNTER" end
fails(UI._ResolveAutoPotion("food", richFood, {}).id == 13928, "Hunter picks Grilled Squid (+10 Agi)")
UnitClass = function() return "Warrior", "WARRIOR" end
fails(UI._ResolveAutoPotion("food", richFood, {}).id == 20452, "Warrior picks Smoked Desert Dumplings (+20 Str)")
UnitClass = function() return "Priest", "PRIEST" end
fails(UI._ResolveAutoPotion("food", richFood, {}).id == 13931, "Priest picks Nightfin Soup (+8 MP5)")
UnitClass = origUnitClass

-- Auto water: the best drink your level can use, never a mana potion or plain food.
itemMeta[8079] = { name = "Conjured Crystal Water", classID = 0, subClassID = 5, minLvl = 55 }
itemMeta[1645] = { name = "Moonberry Juice", classID = 0, subClassID = 5, minLvl = 35 }
itemMeta[159]  = { name = "Refreshing Spring Water", classID = 0, subClassID = 5, minLvl = 1 }
local drinks = {
    { id = 8079, name = "Conjured Crystal Water", classID = 0, subClassID = 5, ilvl = 65, count = 20 },
    { id = 1645, name = "Moonberry Juice", classID = 0, subClassID = 5, ilvl = 45, count = 10 },
    { id = 159,  name = "Refreshing Spring Water", classID = 0, subClassID = 5, ilvl = 5, count = 5 },
    { id = 13444, name = "Major Mana Potion", classID = 0, subClassID = 1, ilvl = 59, count = 3 },
}
local drinkByID = {}
for _, d in ipairs(drinks) do drinkByID[d.id] = d end
playerLevel = 60
fails(UI._ResolveAutoPotion("water", drinks, drinkByID).id == 8079, "Level 60 drinks Conjured Crystal Water")
playerLevel = 40
fails(UI._ResolveAutoPotion("water", drinks, drinkByID).id == 1645, "Level 40 skips level-55 water for Moonberry Juice")
playerLevel = 9
fails(UI._ResolveAutoPotion("water", drinks, drinkByID).id == 159, "Level 9 drinks Refreshing Spring Water")
fails(UI._ResolveAutoPotion("water", { drinks[4] }, { [13444] = drinks[4] }) == nil, "A mana potion is not water")
local forever = { { id = 990001, name = "Fizzy Faire Drink", classID = 0, subClassID = 5, ilvl = 30, count = 4 } }
FP.Crafting.ItemSummary = function(id) if id == 990001 then return "1344 Mana" end end
fails(UI._ResolveAutoPotion("water", forever, {}).id == 990001, "A drink outside the list is found by its mana restore")
playerLevel = 40

-- 7. Status Bar Undermine Reals integration (auto-shows when > 0, hides cleanly when unchecked!)
C_CurrencyInfo = {
    GetCurrencyListSize = function() return 1 end,
    GetCurrencyListInfo = function(i)
        if i == 1 then return { name = "Tarnished Undermine Real", quantity = 14, iconFileID = 133784, currencyID = 3001 } end
    end,
    GetCurrencyInfo = function(id)
        if id == 3001 then return { name = "Tarnished Undermine Real", quantity = 14, iconFileID = 133784 } end
    end,
}
FP.db.counter.layout = "bar"
FP.db.counter.showReals = nil
UI.Update()
fails(cnt.text._text and cnt.text._text:find("Reals", 1, true) and cnt.text._text:find("14", 1, true),
    "Status bar shows Undermine Reals (14) automatically when > 0")
FP.db.counter.showReals = false
UI.Update()
fails(cnt.text._text and not cnt.text._text:find("Reals", 1, true),
    "Unchecking showReals hides Undermine Reals from status bar")

-- 8. Equippable Use-Trinket (Luffa) on Quick Potion Bar: auto-swaps real trinket back after use + cooldown clearing!
itemMeta[19141] = { name = "Luffa", classID = 4, subClassID = 0, equipLoc = "INVTYPE_TRINKET", icon = 134077 }
itemMeta[11815] = { name = "Hand of Justice", classID = 4, subClassID = 0, equipLoc = "INVTYPE_TRINKET", icon = 133442 }
local invWorn = { [13] = 11815, [14] = 11122 }
local cursorItem = nil
local cursorFromBagSlot = nil
_G.GetInventoryItemID = function(_, s) return invWorn[s] end
_G.CursorHasItem = function() return cursorItem ~= nil end
_G.ClearCursor = function()
    if cursorItem and cursorFromBagSlot and not bagSlots[cursorFromBagSlot] then
        bagSlots[cursorFromBagSlot] = cursorItem
    end
    cursorItem, cursorFromBagSlot = nil, nil
end
C_Container.PickupContainerItem = function(bag, slot)
    if bag ~= 0 then return end
    if cursorItem == nil then
        cursorItem = bagSlots[slot]
        bagSlots[slot] = nil
        cursorFromBagSlot = slot
    else
        local old = bagSlots[slot]
        bagSlots[slot] = cursorItem
        cursorItem = old
        cursorFromBagSlot = old and slot or nil
    end
end
_G.PickupInventoryItem = function(invSlot)
    -- Real WoW behavior: swaps cursor item into invSlot and puts the previously-worn item onto the cursor!
    local prevWorn = invWorn[invSlot]
    invWorn[invSlot] = cursorItem and cursorItem.itemID or nil
    cursorItem = prevWorn and { itemID = prevWorn, stackCount = 1, hyperlink = "|Hitem:" .. prevWorn .. ":|h[item]|h" } or nil
end
_G.EquipCursorItem = function(invSlot)
    -- Real WoW behavior: equips cursor item into invSlot and moves the replaced item into the bag slot, leaving cursor empty.
    if not cursorItem then return end
    local prevWorn = invWorn[invSlot]
    invWorn[invSlot] = cursorItem.itemID
    if prevWorn and cursorFromBagSlot then
        bagSlots[cursorFromBagSlot] = { itemID = prevWorn, stackCount = 1, hyperlink = "|Hitem:" .. prevWorn .. ":|h[item]|h" }
    end
    cursorItem, cursorFromBagSlot = nil, nil
end
C_Item.GetItemSpell = function(id) if id == 19141 then return "Cleanse Bleed", 23451 end end
C_Item.EquipItemByName = function(id, slot)
    if slot then invWorn[slot] = id end
end

-- Put Luffa in slot 5 & arm before click while Hand of Justice is worn in slot 13
FP.db.potionBar.count = 8
FP.db.potionBar.slots[5] = { kind = "item", id = 19141, name = "Luffa", icon = 134077 }
bagSlots = {
    { itemID = 19141, stackCount = 1, hyperlink = "|Hitem:19141:|h[Luffa]|h" },
}
UI._ArmGadgetBeforeClick(19141)
-- Simulate WoW equipping Luffa into slot 13 (moving Hand of Justice into bags)
invWorn[13] = 19141
bagSlots = {
    { itemID = 11815, stackCount = 1, hyperlink = "|Hitem:11815:|h[Hand of Justice]|h" },
}
UI._OnPotionEquipmentChanged("PLAYER_EQUIPMENT_CHANGED", 13)
fails(FP.db.potionBar.swapBack[13] and FP.db.potionBar.swapBack[13].restoreID == 11815,
    "Equipping Luffa from Potion Bar remembers Hand of Justice (11815) for slot 13")

UI.UpdatePotionBar()
local pb5 = _G.EZGGPotionBtn5
fails(pb5 and pb5._eqSlot == 13 and pb5._count == 1,
    "Equipped Luffa shows count=1 & EQ slot instead of fading to red 0")

-- 8a. Simulate Luffa's Use spell firing via EquipCursorItem -> Hand of Justice back on, Luffa in bag, cursor empty!
UI._OnPotionSpellCast("UNIT_SPELLCAST_SUCCEEDED", "player", "cast1", 23451)
fails(invWorn[13] == 11815 and bagSlots[1] and bagSlots[1].itemID == 19141 and not _G.CursorHasItem()
    and FP.db.potionBar.swapBack[13] == nil,
    "Using Luffa swaps Hand of Justice back into slot 13, puts Luffa in bag, and leaves cursor empty!")

-- 8b. Regression test for PickupInventoryItem fallback (no EquipCursorItem): must NOT double-swap Luffa right back on!
local savedEquipCursor = _G.EquipCursorItem
_G.EquipCursorItem = nil
UI._ArmGadgetBeforeClick(19141)
invWorn[13] = 19141
bagSlots = { { itemID = 11815, stackCount = 1, hyperlink = "|Hitem:11815:|h[Hand of Justice]|h" } }
UI._OnPotionEquipmentChanged("PLAYER_EQUIPMENT_CHANGED", 13)
UI._OnPotionSpellCast("UNIT_SPELLCAST_SUCCEEDED", "player", "cast2", 23451)
fails(invWorn[13] == 11815 and bagSlots[1] and bagSlots[1].itemID == 19141 and not _G.CursorHasItem(),
    "PickupInventoryItem fallback drops Luffa cleanly in bag instead of re-equipping it!")
_G.EquipCursorItem = savedEquipCursor

-- 8c. Combat use -> queues pending restore, then PLAYER_REGEN_ENABLED swaps Hand of Justice back on!
local origCombat = _G.InCombatLockdown
UI._ArmGadgetBeforeClick(19141)
invWorn[13] = 19141
bagSlots = { { itemID = 11815, stackCount = 1, hyperlink = "|Hitem:11815:|h[Hand of Justice]|h" } }
UI._OnPotionEquipmentChanged("PLAYER_EQUIPMENT_CHANGED", 13)
_G.InCombatLockdown = function() return true end
UI._OnPotionSpellCast("UNIT_SPELLCAST_SUCCEEDED", "player", "cast3", 23451)
fails(invWorn[13] == 19141, "In-combat Luffa use waits until combat ends to swap back")
_G.InCombatLockdown = function() return false end
fire("PLAYER_REGEN_ENABLED")
fails(invWorn[13] == 11815 and bagSlots[1] and bagSlots[1].itemID == 19141 and not _G.CursorHasItem(),
    "Leaving combat automatically swaps Hand of Justice back on after in-combat Luffa use!")
_G.InCombatLockdown = origCombat

-- Verify expired cooldown explicitly clears instead of staying stuck!
local fakeNow = 1000
local origGetTime = _G.GetTime
_G.GetTime = function() return fakeNow end
local clearedCount = 0
local setCDArgs = nil
pb5.cd.Clear = function() clearedCount = clearedCount + 1 end
pb5.cd.SetCooldown = function(_, s, d) setCDArgs = { s, d } end
pb5._itemID, pb5._count, pb5._eqSlot = 19141, 1, nil
C_Container.GetItemCooldown = function() return 900, 300, 1 end -- active: 200s left
UI._UpdatePotionCooldowns()
fails(setCDArgs and setCDArgs[1] == 900 and setCDArgs[2] == 300, "Active cooldown sets spiral")
fakeNow = 1205 -- 5+ min elapsed -> expired!
UI._UpdatePotionCooldowns()
fails(clearedCount >= 1, "Expired cooldown explicitly clears instead of staying stuck on bar")
_G.GetTime = origGetTime

-- 9. Window Skins (all 4 skins incl. Warcraft Classic): live switching must update HUD + minimap without stack overflow!
_G.Minimap = makeFrame("Frame", "Minimap")
_G.Minimap._w = 140
_G.Minimap.GetCenter = function() return 500, 500 end
_G.Minimap.GetEffectiveScale = function() return 1 end
UI.SetMinimapShown(true)
local borderColor = nil
_G.EZGGMinimapButton._border.SetVertexColor = function(_, r, g, b, a) borderColor = { r, g, b, a } end

for _, sk in ipairs({ "forged", "warcraft", "atmospheric", "slate", "forged" }) do
    FP.db.windowSkin = sk
    FP.Theme.ApplyAllWindowSkins()
    FP.ApplyHUDStyles()
    fails(FP.Theme.WindowSkin() == sk, "WindowSkin switches cleanly to " .. sk .. " without recursion")
end
FP.db.windowSkin = "warcraft"
FP.Theme.ApplyAllWindowSkins()
fails(borderColor and borderColor[1] > 0.9 and borderColor[2] > 0.8,
    "Warcraft Classic skin tints minimap button ring to Blizzard burnished gold")
FP.db.windowSkin = "forged"
FP.Theme.ApplyAllWindowSkins()
fails(borderColor and borderColor[2] > 0.9 and borderColor[1] < 0.4,
    "Emerald Forged skin restores minimap button ring to EZGG emerald")

-- 10. Interact Key formatting helper (used by Tweaks 1-click keybind setup)
fails(UI.FormatBindKey("MOUSEWHEELDOWN") == "MWHEELDN", "Formats MOUSEWHEELDOWN cleanly")
fails(UI.FormatBindKey("BUTTON4") == "MB4", "Formats BUTTON4 cleanly")
fails(UI.FormatBindKey("SHIFT-F") == "S-F", "Formats SHIFT-F cleanly")

-- 11. Quick Potion & Gadget Bar: detects equipped on-use neck (even via tooltip 'Use:' fallback!) + bagged on-use gear!
_G.C_TooltipInfo = _G.C_TooltipInfo or {}
local origGetInvID, origGetInvLink, origGetSpell = _G.GetInventoryItemID, _G.GetInventoryItemLink, _G.GetItemSpell
_G.GetInventoryItemID = function(_, slot)
    if slot == 2 then return 285501 end -- Equipped activatable Neck piece (Forever custom!)
    if slot == 13 then return 19141 end -- Equipped activatable Trinket (Luffa)
    return nil
end
_G.GetInventoryItemLink = function(_, slot)
    if slot == 2 then return "|Hitem:285501:|h[Talisman of the Wild]|h" end
    if slot == 13 then return "|Hitem:19141:|h[Luffa]|h" end
    return nil
end
_G.GetItemSpell = function(item)
    if item == 19141 or (type(item) == "string" and item:find("19141")) then return "Remove Bleed", 23688 end
    return nil
end
_G.C_TooltipInfo.GetInventoryItem = function(_, slot)
    if slot == 2 then
        return { lines = { { leftText = "Talisman of the Wild" }, { leftText = "Use: Restores 500 health and mana." } } }
    end
    return nil
end
local eqFound, eqMap = UI._UsableEquipment({
    { id = 20001, name = "On-Use Staff", isEquip = true, hasUse = true, count = 1 },
    { id = 13446, name = "Major Healing Potion", isEquip = false, hasUse = true, count = 5 },
})
fails(eqMap[285501] and eqMap[19141] and eqMap[20001] and not eqMap[13446],
    "UsableEquipment lists equipped on-use Neck (via tooltip fallback), equipped Trinket, and bagged on-use Weapon")
fails(eqFound[1].equipped and eqFound[2].equipped and not eqFound[3].equipped,
    "Equipped on-use gear sorts cleanly ahead of bagged on-use gear")
_G.GetInventoryItemID, _G.GetInventoryItemLink, _G.GetItemSpell = origGetInvID, origGetInvLink, origGetSpell

-- 12. Manual vs Auto swap-back defaults: Amulet of Draconic Subversion (16787) stays equipped; Luffa (19141) auto-swaps!
fails(UI._SlotAutoSwapEnabled({}, 16787) == false, "Amulet of Draconic Subversion (16787) defaults to manual swap-back (stays equipped)")
fails(UI._SlotAutoSwapEnabled({}, 19141) == true, "Luffa (19141) defaults to auto swap-back after use")
fails(UI._SlotAutoSwapEnabled({ autoSwapBack = false }, 19141) == false, "Per-slot toggle can switch Luffa to manual swap-back")
fails(UI._SlotAutoSwapEnabled({ autoSwapBack = true }, 16787) == true, "Per-slot toggle can switch any gear to auto swap-back")

-- 13. Use-effect cache: each bag item is tooltip-scanned at most once per session.
local tipScans = {}
_G.C_TooltipInfo.GetBagItem = function(bag, slot)
    local it = bag == 0 and bagSlots[slot]
    if not it then return nil end
    tipScans[it.itemID] = (tipScans[it.itemID] or 0) + 1
    if it.itemID == 20003 then return { lines = { { leftText = "Gadget" }, { leftText = "Use: Does a thing." } } } end
    if it.itemID == 20004 then return { lines = {} } end -- item data not loaded yet
    return { lines = { { leftText = "Plain Helm" }, { leftText = "Armor 50" } } }
end
itemMeta[20002] = { name = "Plain Helm", classID = 4, subClassID = 1, equipLoc = "INVTYPE_HEAD", icon = 133071 }
itemMeta[20003] = { name = "Custom Gadget", classID = 4, subClassID = 0, equipLoc = "INVTYPE_TRINKET", icon = 133072 }
bagSlots = {
    { itemID = 20002, stackCount = 1, hyperlink = "|Hitem:20002:|h[Plain Helm]|h" },
    { itemID = 20003, stackCount = 1, hyperlink = "|Hitem:20003:|h[Custom Gadget]|h" },
    { itemID = 20004, stackCount = 1, hyperlink = "|Hitem:20004:|h[Unloaded Thing]|h" },
    { itemID = 13446, stackCount = 5, hyperlink = "|Hitem:13446:|h[Major Healing Potion]|h" },
}
for _ = 1, 3 do fire("BAG_UPDATE_DELAYED") end
UI.UpdatePotionBar()
fails(tipScans[20002] == 1, "Item without a Use effect is tooltip-scanned once, got " .. tostring(tipScans[20002]))
fails(tipScans[20003] == 1, "Item with a tooltip Use effect is tooltip-scanned once, got " .. tostring(tipScans[20003]))
fails((tipScans[20004] or 0) >= 4, "Item whose data hasn't loaded is checked again later, got " .. tostring(tipScans[20004]))
local gadgetInList = false
for _, it in ipairs(UI._UsableEquipment({ { id = 20003, isEquip = true, hasUse = true, count = 1 } })) do
    if it.id == 20003 then gadgetInList = true end
end
fails(gadgetInList, "Cached Use-effect item still lists as usable equipment")

-- 14. Cooldown events are debounced into one update; the expiry timer isn't recreated each time.
local origSchedule = FP.Schedule
local queued = {}
FP.Schedule = function(_, key, _, fn) if not queued[key] then queued[key] = fn end end
local pb1b = _G.EZGGPotionBtn1
local cdReads = 0
local cdStart, cdDur = 1000 - 10, 300
fakeNow = 1000
_G.GetTime = function() return fakeNow end
C_Container.GetItemCooldown = function() cdReads = cdReads + 1; return cdStart, cdDur, 1 end
local setArgs
pb1b.cd.SetCooldown = function(_, st, du) setArgs = { st, du } end
for i = 1, 8 do
    local b = _G["EZGGPotionBtn" .. i]
    if b then b._itemID, b._count, b._eqSlot = nil, 0, nil end
end
pb1b._itemID, pb1b._count, pb1b._eqSlot = 13446, 5, nil
for _ = 1, 5 do
    fire("SPELL_UPDATE_COOLDOWN")
    fire("ACTIONBAR_UPDATE_COOLDOWN")
    fire("BAG_UPDATE_COOLDOWN")
end
fails(cdReads == 0 and queued.potcd, "A burst of cooldown events queues one debounced update")
local run = queued.potcd
queued.potcd = nil
run()
fails(cdReads == 1 and setArgs and setArgs[1] == 990, "The debounced update reads cooldowns once, got " .. cdReads)
FP.Schedule = origSchedule

local timersMade, timersCancelled = 0, 0
local savedTimer = _G.C_Timer
_G.C_Timer = { NewTimer = function()
    timersMade = timersMade + 1
    return { Cancel = function() timersCancelled = timersCancelled + 1 end }
end, After = function() end }
for _ = 1, 5 do UI._UpdatePotionCooldowns() end
fails(timersMade == 1 and timersCancelled == 0, "Expiry timer is created once, not per update (made " .. timersMade .. ")")
cdStart, cdDur = 1000, 30 -- a sooner expiry needs an earlier timer
UI._UpdatePotionCooldowns()
fails(timersMade == 2 and timersCancelled == 1, "A sooner expiry replaces the timer")

-- 15. Wrapped multi-day cooldown start (cooldown begun before the PC booted) is unwrapped.
local coreNS = {}
local savedSlash, savedEZGG = _G.SlashCmdList, _G.EZGG
_G.SlashCmdList = _G.SlashCmdList or {}
assert(loadfile(dir .. "/Core.lua"))("EZGG", coreNS)
_G.SlashCmdList, _G.EZGG = savedSlash, savedEZGG
FP.UnwrapCooldownStart = coreNS.UnwrapCooldownStart
fails(type(FP.UnwrapCooldownStart) == "function", "Core.lua provides FP.UnwrapCooldownStart")
cdStart, cdDur = (fakeNow - 3600) + 4294967.296, 3 * 86400
setArgs = nil
UI._UpdatePotionCooldowns()
fails(setArgs and math.abs(setArgs[1] - (fakeNow - 3600)) < 0.01,
    "Potion bar unwraps a 32-bit-wrapped cooldown start, got " .. tostring(setArgs and setArgs[1]))
_G.C_Timer = savedTimer
_G.GetTime = origGetTime

-- 13. Slot picker lists every consumable (potions first), even with a full bag of food.
--     Bug: only the first 22 consumables A-Z were listed, so "Superior Healing Potion" was cut.
itemMeta[3928] = { name = "Superior Healing Potion", classID = 0, subClassID = 0, icon = 134833 }
itemMeta[9999] = { name = "Recipe: Ancient Snack", classID = 9, subClassID = 0, icon = 134939 }
bagSlots = { { itemID = 3928, stackCount = 3, hyperlink = "|Hitem:3928:|h[Superior Healing Potion]|h" },
             { itemID = 9999, stackCount = 1, hyperlink = "|Hitem:9999:|h[Recipe: Ancient Snack]|h" } }
for i = 1, 30 do
    local id = 30000 + i
    itemMeta[id] = { name = string.format("Apple Pie %02d", i), classID = 0, subClassID = 5, icon = 133950 }
    bagSlots[#bagSlots + 1] = { itemID = id, stackCount = 5, hyperlink = "|Hitem:" .. id .. ":|h[" .. itemMeta[id].name .. "]|h" }
end
local origGetSpell = GetItemSpell
GetItemSpell = function(id)
    if id == 9999 then return "Learn Recipe", 483 end -- recipes have "Use: Teaches you..."
    return origGetSpell(id)
end
local captured
local realPickList = UI.PickList
UI.PickList = function(_, entries) captured = entries end
UI._ShowPotionSlotPicker(_G.EZGGPotionBtn1, 1)
UI.PickList = realPickList
local potAt, firstFoodAt, lastFoodAt, recipeAt
for i, e in ipairs(captured or {}) do
    local t = e.text or ""
    if t:find("Superior Healing Potion", 1, true) then potAt = i end
    if t:find("Apple Pie", 1, true) then firstFoodAt = firstFoodAt or i; lastFoodAt = i end
    if t:find("Recipe:", 1, true) then recipeAt = i end
end
fails(potAt and firstFoodAt and potAt < firstFoodAt, "Picker lists Superior Healing Potion ahead of 30 foods")
fails(captured[lastFoodAt].text:find("Apple Pie 30", 1, true), "Picker lists all 30 foods (no 22-item cut-off)")
fails(not recipeAt, "Recipes (Use: Teaches you...) stay out of the potion picker")
GetItemSpell = origGetSpell

-- 14. Long pick lists scroll instead of dropping rows past the 36th.
local long = {}
for i = 1, 60 do long[i] = { text = "Row " .. i, value = i } end
UI.HidePickList()
UI.PickList(_G.EZGGPotionBtn1, long, function() end)
local pickFrame = _G.EZGGPickList
local function visibleRows()
    local out = {}
    for _, b in ipairs(pickFrame.buttons) do
        if b._shown then out[#out + 1] = b.text._text end
    end
    return out
end
local function hasRow(rows, txt)
    for _, t in ipairs(rows) do if t == txt then return true end end
    return false
end
local rows = visibleRows()
fails(hasRow(rows, "Row 1") and not hasRow(rows, "Row 60"), "Long pick list starts at the top")
fails(rows[#rows]:find("more", 1, true), "Long pick list shows a 'more below' row")
for _ = 1, 20 do pickFrame._scripts.OnMouseWheel(pickFrame, -1) end
rows = visibleRows()
fails(hasRow(rows, "Row 60") and not hasRow(rows, "Row 1"), "Mouse wheel scrolls to the end of a long pick list")
UI.HidePickList()

-- 15. Drag & drop onto a Potion Bar slot: usable items go on the bar, others are refused.
local cursor
GetCursorInfo = function()
    if cursor then return "item", cursor.id, cursor.link end
end
ClearCursor = function() cursor = nil end
itemMeta[2589] = { name = "Linen Cloth", classID = 7, subClassID = 5, icon = 132889 }
bagSlots[#bagSlots + 1] = { itemID = 2589, stackCount = 20, hyperlink = "|Hitem:2589:|h[Linen Cloth]|h" }
local dropTime = 200
_G.GetTime = function() return dropTime end
FP.db.potionBar.useClick = "right"
FP.db.potionBar.slots[2] = { kind = "auto", auto = "mana" }
UI.UpdatePotionBar()
local slot2 = _G.EZGGPotionBtn2
cursor = { id = 3928, link = "|Hitem:3928:|h[Superior Healing Potion]|h" }
slot2._scripts.OnReceiveDrag(slot2)
fails(FP.db.potionBar.slots[2].kind == "item" and FP.db.potionBar.slots[2].id == 3928,
    "Dropping Superior Healing Potion on slot 2 puts it there")
fails(cursor == nil, "Dropped item goes back to the bag (cursor cleared)")
fails(slot2:GetAttribute("item2") == "item:3928", "Dropped potion is usable from the slot right away")

dropTime = 210
cursor = { id = 2589, link = "|Hitem:2589:|h[Linen Cloth]|h" }
slot2._scripts.OnReceiveDrag(slot2)
fails(FP.db.potionBar.slots[2].id == 3928 and cursor == nil, "Linen Cloth (no Use effect) is refused and returned")
dropTime = 220
cursor = { id = 9999, link = "|Hitem:9999:|h[Recipe: Ancient Snack]|h" }
slot2._scripts.OnReceiveDrag(slot2)
fails(FP.db.potionBar.slots[2].id == 3928, "Recipes are refused on the Potion Bar")

-- Click-to-place: clicking a slot while holding an item places it and does NOT use the slot's item.
dropTime = 230
cursor = { id = 13446, link = "|Hitem:13446:|h[Major Healing Potion]|h" }
itemMeta[13446] = itemMeta[13446] or { name = "Major Healing Potion", classID = 0, subClassID = 1, icon = 134834 }
slot2._scripts.PreClick(slot2, "RightButton")
fails(slot2:GetAttribute("type2") == "", "Click with an item on the cursor blanks the slot's use action")
slot2._scripts.PostClick(slot2, "RightButton")
fails(FP.db.potionBar.slots[2].id == 13446 and cursor == nil, "Click with an item on the cursor places it in the slot")
fails(slot2:GetAttribute("type2") == "item", "Slot's use action is restored after placing")

-- Dropping on the '+' button fills the first free slot.
dropTime = 240
FP.db.potionBar.count = 8
FP.db.potionBar.collapseExtra = true
for s = 5, 8 do FP.db.potionBar.slots[s] = nil end
UI.UpdatePotionBar()
cursor = { id = 3928, link = "|Hitem:3928:|h[Superior Healing Potion]|h" }
_G.EZGGPotionAddBtn._scripts.OnReceiveDrag(_G.EZGGPotionAddBtn)
local filled
for s = 1, 8 do
    local sp = FP.db.potionBar.slots[s]
    if sp and sp.kind == "item" and sp.id == 3928 then filled = s end
end
fails(filled and _G["EZGGPotionBtn" .. filled]:IsShown(), "Dropping on + fills a free slot and shows it")

-- In combat nothing changes.
dropTime = 250
InCombatLockdown = function() return true end
local before = FP.db.potionBar.slots[2].id
cursor = { id = 3928, link = "|Hitem:3928:|h[Superior Healing Potion]|h" }
slot2._scripts.OnReceiveDrag(slot2)
fails(FP.db.potionBar.slots[2].id == before, "Drops are ignored in combat")
InCombatLockdown = function() return false end
cursor = nil
_G.GetTime = origGetTime

-- 13b. Drag a slot onto another to swap them; drop on + to move it to the first free slot.
do
    local cfg = FP.db.potionBar
    cfg.count = 8
    cfg.slots[1] = { kind = "auto", auto = "heal" }
    cfg.slots[2] = { kind = "item", id = 3928, name = "Superior Healing Potion" }
    cfg.slots[3] = nil
    UI.UpdatePotionBar()
    local over
    for i = 1, 10 do
        local b = _G["EZGGPotionBtn" .. i]
        if b then function b:IsMouseOver() return over == self end end
    end
    function _G.EZGGPotionAddBtn:IsMouseOver() return over == self end
    local s1, s2, s3 = _G.EZGGPotionBtn1, _G.EZGGPotionBtn2, _G.EZGGPotionBtn3
    local function drag(from, to)
        from._scripts.OnDragStart(from)
        over = to
        from._scripts.OnDragStop(from)
        over = nil
    end
    drag(s1, s2)
    fails(cfg.slots[1].kind == "item" and cfg.slots[1].id == 3928 and cfg.slots[2].kind == "auto" and cfg.slots[2].auto == "heal",
        "dragging slot 1 onto slot 2 swaps them, Auto slot included")
    drag(s2, s3)
    fails(cfg.slots[2] == nil and cfg.slots[3] and cfg.slots[3].auto == "heal", "dragging onto an empty slot moves it there")
    drag(s3, nil)
    fails(cfg.slots[3] and cfg.slots[3].auto == "heal", "dropping off the bar changes nothing")
    drag(s1, _G.EZGGPotionAddBtn)
    fails(cfg.slots[1] == nil and cfg.slots[2] and cfg.slots[2].id == 3928, "dropping on + moves it to the first free slot")
    -- Left-click is still the slot menu: a plain click, and a click that slipped into a tiny drag.
    local realPick, opened, realTime = UI.PickList, 0, GetTime
    GetTime = function() return 500 end -- well after the earlier drop tests
    UI.PickList = function() opened = opened + 1 end
    s2._scripts.PreClick(s2, "LeftButton")
    s2._scripts.PostClick(s2, "LeftButton")
    fails(opened == 1, "a plain left-click still opens the slot menu")
    drag(s2, s2)
    fails(opened == 2 and cfg.slots[2] and cfg.slots[2].id == 3928, "a click that slips into a tiny drag opens the menu too, and moves nothing")
    UI.PickList, GetTime = realPick, realTime
    local before = cfg.slots[2]
    InCombatLockdown = function() return true end
    drag(s2, s3)
    InCombatLockdown = function() return false end
    fails(cfg.slots[2] == before, "no slot swaps in combat")
    local pbar, moved = _G.EZGGPotionBar, false
    pbar.StartMoving = function() moved = true end
    pbar.StopMovingOrSizing = function() end
    IsShiftKeyDown = function() return true end
    drag(s2, s3)
    IsShiftKeyDown = nil
    pbar._dragging = nil
    fails(moved, "Shift+drag starts moving the bar")
    fails(cfg.slots[2] == before, "Shift+drag still moves the bar instead of swapping")
end

-- 14. Dock the actual three widgets, exercise relative anchors and independent scaling.
do
    function GameTooltip:IsOwned() return false end
    assert(loadfile(dir .. "/Dawn.lua"))("EZGG", FP)
    local L, dawn = FP.Layout, FP.Dawn
    local carrying = true
    dawn.Equipped = function() end
    dawn.InBags = function() if carrying then return 12846 end end
    dawn.InDawnZone = function() return false end
    pb:Show()
    mb:Show()
    dawn.Update()
    local db = EZGGDawnButton
    local function geometry(f, x, y)
        f._x, f._y = x, y
        function f:GetLeft() return self._x end
        function f:GetBottom() return self._y end
        function f:SetPoint(...) self.at = {...} end
        function f:GetPoint() return unpack(self.at) end
        function f:ClearAllPoints() self.at = nil end
    end
    geometry(pb, 500, 100)
    geometry(mb, 0, 0)
    geometry(db, 0, 0)
    L.SetUtilityDock(false)
    mb:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 150, 300)
    L.SaveHUD("mountBtn", mb)
    L.SetUtilityDock(true)
    fails(db.at[2] == pb and db.at[4] == -4 and mb.at[4] == -60, "Buttons align left of the bar")
    L.SetHUDScale("dawnBtn", db, 1.5)
    fails(mb.at[4] == -86, "Reserve scaled width without overlap")
    carrying = false
    dawn.Update()
    fails(mb.at[4] == -4, "Hide Dawn without leaving a gap")
    carrying = true
    dawn.Update()
    L.SetHUDScale("dawnBtn", db, 1)
    pb._x = 10
    L.RefreshUtilityDock()
    fails(mb.at[1] == "BOTTOMLEFT" and mb.at[4] == 60, "Dock flips at left edge")
    pb._x = 500
    L.RefreshUtilityDock()
    mb._x, mb._y = 180, 240
    mb:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 180, 240)
    L.SaveHUD("mountBtn", mb)
    fails(mb.at[2] == UIParent and db.at[2] == pb, "Dragging away detaches just Mount")
    mb._x, mb._y = 390, 103
    mb:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 390, 103)
    L.SaveHUD("mountBtn", mb)
    fails(mb.at[2] == pb and mb.at[4] == -60, "Drop near dock to snap back")
    pb:Hide()
    L.RefreshUtilityDock()
    fails(mb.at[2] == UIParent and mb.at[4] == 180, "Hidden bar restores saved free position")
    pb:Show()
    L.RefreshUtilityDock()
    InCombatLockdown = function() return true end
    local stopped = 0
    function mb:StopMovingOrSizing() stopped = stopped + 1 end
    mb._dragging = true
    mb._scripts.OnDragStop(mb)
    fails(stopped == 0, "Interrupted drag avoids protected movement")
    L.SetUtilityDock(false)
    fails(mb.at[2] == pb and db.at[2] == pb, "No movement in combat")
    InCombatLockdown = function() return false end
    fire("PLAYER_REGEN_ENABLED")
    fails(stopped == 1, "Interrupted drag stopped after combat")
    fails(mb.at[2] == UIParent and mb.at[4] == 180 and db.at[2] == UIParent, "Undock after combat")

    -- A third member, the Fishing button, lines up after Dawn and Mount, and can be dropped back anywhere along the row.
    local fb = CreateFrame("Button", "EZGGFishButton", UIParent)
    fb:SetSize(52, 52)
    geometry(fb, 0, 0)
    L.RegisterHUD({ key = "fishBtn", frameName = "EZGGFishButton", label = "EZGG: Fishing gear",
        defaultPoint = { "CENTER", "CENTER", 439, -116 }, getFrame = function() return fb end })
    fb:Show()
    L.SetUtilityDock(true)
    fails(db.at[2] == pb and mb.at[2] == pb and fb.at[2] == pb and fb.at[4] == mb.at[4] - 56, "Fishing button docks third in the row")
    fb._x, fb._y = 180, 400
    fb:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 180, 400)
    L.SaveHUD("fishBtn", fb)
    fails(fb.at[2] == UIParent and mb.at[2] == pb, "Dragging the Fishing button away detaches just it")
    fb._x, fb._y = 330, 102
    fb:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 330, 102)
    L.SaveHUD("fishBtn", fb)
    fails(fb.at[2] == pb, "Dropping it at the end of the row docks it again")
    -- Stacking: drop it just above the potion bar and it snaps on top.
    fb._x = 500 + (pb:GetWidth() - 52) / 2
    fb._y = 100 + pb:GetHeight() + 6
    fb:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", fb._x, fb._y)
    L.SaveHUD("fishBtn", fb)
    L.RefreshUtilityDock()
    fails(fb.at[1] == "BOTTOM" and fb.at[2] == pb and fb.at[3] == "TOP", "A dock button dropped on top of the bar stacks there")

    -- Full-edge magnetic attaching along a wide potion bar: top-left, top-right, bottom-left, bottom-center, custom offset, adjacent button, and live preview.
    local oldW = pb:GetWidth()
    pb:SetSize(360, pb:GetHeight())
    -- Top-left flush magnet
    fb._x, fb._y = 504, 100 + pb:GetHeight() + 8
    fb:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", fb._x, fb._y)
    L.BeginUtilityDrag("fishBtn", fb)
    fails(_G.EZGGSnapPreview and _G.EZGGSnapPreview:IsShown(), "Live snap preview appears over top-left of wide potion bar")
    L.SaveHUD("fishBtn", fb)
    fails(_G.EZGGSnapPreview and not _G.EZGGSnapPreview:IsShown(), "Live snap preview hides on drop")
    fails(fb.at[1] == "BOTTOMLEFT" and fb.at[2] == pb and fb.at[3] == "TOPLEFT" and fb.at[5] == 4, "Top-left drop snaps flush-left on top of potion bar")
    -- Drop a second button (Mount) right beside Fishing on top of the bar: snaps cleanly to Fishing's right edge
    fb._x, fb._y = 500, 100 + pb:GetHeight() + 4
    mb._x, mb._y = 558, 100 + pb:GetHeight() + 6
    mb:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", mb._x, mb._y)
    L.SaveHUD("mountBtn", mb)
    fails(mb.at[1] == "LEFT" and mb.at[2] == fb and mb.at[3] == "RIGHT", "Second button along top edge snaps cleanly beside Fishing")
    -- Top-right flush magnet
    db._x, db._y = 500 + 360 - 52 - 5, 100 + pb:GetHeight() + 7
    db:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", db._x, db._y)
    L.SaveHUD("dawnBtn", db)
    fails(db.at[1] == "BOTTOMRIGHT" and db.at[2] == pb and db.at[3] == "TOPRIGHT" and db.at[5] == 4, "Top-right drop snaps flush-right on top of potion bar")
    -- Bottom-left flush magnet
    db._x, db._y = 503, 100 - 52 - 10
    db:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", db._x, db._y)
    L.SaveHUD("dawnBtn", db)
    fails(db.at[1] == "TOPLEFT" and db.at[2] == pb and db.at[3] == "BOTTOMLEFT" and db.at[5] == -4, "Bottom-left drop snaps flush-left under potion bar")
    -- Bottom-center magnet
    db._x, db._y = 500 + (360 - 52) / 2 + 4, 100 - 52 - 8
    db:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", db._x, db._y)
    L.SaveHUD("dawnBtn", db)
    fails(db.at[1] == "TOP" and db.at[2] == pb and db.at[3] == "BOTTOM" and db.at[4] == 0 and db.at[5] == -4, "Bottom-center drop snaps centered under potion bar")
    -- Arbitrary offset along the bottom edge (not flush-left, center, or flush-right)
    db._x, db._y = 580, 100 - 52 - 6
    db:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", db._x, db._y)
    L.SaveHUD("dawnBtn", db)
    fails(db.at[1] == "TOP" and db.at[2] == pb and db.at[3] == "BOTTOM" and db.at[4] ~= 0 and db.at[5] == -4, "Off-center bottom drop snaps at chosen horizontal position along bar")
    -- Restore bar width & dock state before floating button tests
    pb:SetSize(oldW, pb:GetHeight())
    L.SetUtilityDock(true)
    fb:Hide()
    L.RefreshUtilityDock()

    assert(loadfile(dir.."/Buttons.lua"))("EZGG",FP)
    local a,b = FP.Buttons.Add(), FP.Buttons.Add()
    geometry(a,236,240)
    geometry(b,236,296)
    local function place(f,x,y)
        f._x,f._y=x,y
        f:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",x,y)
        L.SaveHUD(f.key,f)
    end
    mb._x,mb._y=180,240
    place(a,236,240)
    fails(a.at[2]==mb and a.at[1]=="LEFT","Snap to right of Mount")
    place(b,236,240)
    fails(b.at[2]==a and b.at[1]=="LEFT","Occupied edge extends the row")
    place(b,236,296)
    fails(b.at[2]==a and b.at[1]=="BOTTOM","Snap above another floating button")
    place(a,236,240)
    fails(a.at[2]~=b,"Can't snap a parent to its descendant")
    L.SetHUDScale(b.key,b,1.25)
    fails(b.at[4]==0 and b.at[5]==3.2,"Scaled gap")
    L.SetHUDScale(b.key,b,1)
    place(b,236,184)
    fails(b.at[1]=="TOP" and b.at[2]==a,"Snap below")
    place(b,124,240)
    fails(b.at[1]=="RIGHT" and b.at[2]==mb,"Snap left")
    IsAltKeyDown=function() return true end
    place(b,124,240)
    fails(b.at[2]==UIParent and not L.GetHUD(b.key).snap,"Alt skips snap")
    IsAltKeyDown=nil
    place(b,236,296)
    local oldCursor,oldClear,oldPick = GetCursorInfo,ClearCursor,FP.UI.PickList
    GetCursorInfo=function() return "item",13446 end
    ClearCursor=function() end
    a._scripts.OnReceiveDrag(a)
    fails(a:GetAttribute("item1")=="item:13446" and a:GetAttribute("type1")=="item","Bag drop")
    GetCursorInfo=function() return "spell",1,"spell",455 end
    a._scripts.OnReceiveDrag(a)
    fails(a:GetAttribute("spell1")==455 and not a:GetAttribute("item1"),"Spell ID replaces item")
    local menu
    FP.UI.PickList=function(_,entries) menu=entries end
    a._scripts.PostClick(a,"RightButton")
    InCombatLockdown=function() return true end
    menu[#menu].value()
    fails(a:IsShown() and not FP.Buttons.Add(),"No combat removal or creation")
    InCombatLockdown=function() return false end
    menu[#menu].value()
    fails(not a:IsShown() and b.at[2]==UIParent and not L.GetHUD(b.key).snap,"Removing middle preserves branch")
    fails(FP.Buttons.Add()==a and not a:GetAttribute("type1"),"Clean slot reuse")
    for i=3,12 do fails(FP.Buttons.Add(),"Add button "..i) end
    fails(not FP.Buttons.Add(),"Per-character cap")
    local panel=FP.Buttons.Manager(makeFrame("Frame"))
    a._scripts.PostClick(a,"RightButton")
    menu[4].value()
    fails(FP.db.floatingButtons[1].id=="Hub","Manager reflects an EZGG shortcut")
    menu[#menu].value()
    fails(not FP.db.floatingButtons[1],"Remove with manager open")
    panel:Hide()
    GetCursorInfo,ClearCursor,FP.UI.PickList=oldCursor,oldClear,oldPick
end

-- Every button follows the potion bar's click mode; drag moves one, Shift-drag moves the group.
do
    local L = FP.Layout
    local oldPick = FP.UI.PickList
    -- Snapping has its own tests above; here only which frame moves matters.
    local oldBegin, oldSave = L.BeginUtilityDrag, L.SaveHUD
    local saved
    L.BeginUtilityDrag = function() end
    L.SaveHUD = function(key) saved = key end
    local menuOpened
    FP.UI.PickList = function(_, entries) menuOpened = entries or true end
    FP.db.floatingButtons = {}
    local f = FP.Buttons.Add()
    local oldCursor, oldClear = GetCursorInfo, ClearCursor
    GetCursorInfo = function() return "item", 13446 end
    ClearCursor = function() end
    f._scripts.OnReceiveDrag(f)
    GetCursorInfo, ClearCursor = oldCursor, oldClear
    FP.db.buttonClick = "right"
    FP.Buttons.ApplyClickMode()
    fails(f:GetAttribute("type2") == "item" and f:GetAttribute("type1") == nil, "Right-click mode puts the item on right-click")
    menuOpened = nil
    f._scripts.PostClick(f, "LeftButton")
    fails(menuOpened, "Right-click mode: left-click opens the menu")
    FP.db.buttonClick = "both"
    FP.Buttons.ApplyClickMode()
    fails(f:GetAttribute("type1") == "item" and f:GetAttribute("type2") == "item" and f:GetAttribute("shift-type2") == "",
        "Either mode: both clicks use, Shift+Right-click doesn't")
    FP.db.buttonClick = nil
    FP.db.potionBar.useClick = "right"
    FP.Buttons.ApplyClickMode()
    fails(f:GetAttribute("type1") == "item" and f:GetAttribute("type2") == nil,
        "Default: left-click uses, like an action bar, while the potion bar stays right-click")
    menuOpened = nil
    f._scripts.PostClick(f, "RightButton")
    fails(menuOpened, "Default: right-click opens the menu")
    local clickLine
    for _, e in ipairs(type(menuOpened) == "table" and menuOpened or {}) do
        if type(e.text) == "string" and e.text:find("Click mode", 1, true) then clickLine = e end
    end
    fails(clickLine, "The floating button menu has the click mode line")
    if clickLine then
        clickLine.value()
        fails(FP.db.buttonClick == "right" and f:GetAttribute("type2") == "item" and FP.db.potionBar.useClick == "right",
            "Its click mode line switches the buttons, not the potion bar")
        FP.Layout.SetClickMode(nil)
    end

    -- Plain drag moves just this button (placed well away from everything else).
    f._x, f._y = 900, 700
    function f:GetLeft() return self._x end
    function f:GetBottom() return self._y end
    function f:SetPoint(...) self.at = {...} end
    function f:GetPoint() return unpack(self.at or { "CENTER", UIParent, "CENTER", 0, 0 }) end
    function f:ClearAllPoints() self.at = nil end
    local moved
    f.StartMoving = function(self) moved = self end
    f.StopMovingOrSizing = function() end
    IsShiftKeyDown = nil
    f._scripts.OnDragStart(f)
    fails(moved == f and f._dragging, "Drag moves the button itself")
    -- Letting go over the button must not use the item or open the menu.
    menuOpened = nil
    f._scripts.PreClick(f, "LeftButton")
    fails(f:GetAttribute("type1") == "", "Release after a drag blanks the action")
    f._scripts.PostClick(f, "LeftButton")
    fails(f:GetAttribute("type1") == "item" and not menuOpened, "Action restored after the release, no menu")
    f._scripts.OnDragStop(f)
    fails(not f._dragging, "Drag ends")

    -- Shift-drag on a docked button moves the potion bar with everything on it.
    local pbar = _G.EZGGPotionBar
    local mount = _G.EZGGMountButton
    local oldDock = mount._dockX
    mount._dockX = 4
    moved = nil
    pbar.StartMoving = function(self) moved = self end
    pbar.StopMovingOrSizing = function() end
    mount.StartMoving = function(self) moved = self end
    IsShiftKeyDown = function() return true end
    mount._scripts.OnDragStart(mount)
    IsShiftKeyDown = nil
    fails(moved == pbar and pbar._dragging, "Shift-drag on a docked button moves the bar")
    mount._scripts.OnDragStop(mount)
    fails(not pbar._dragging and not mount._dragging and L.JustDragged(mount), "Bar drop ends the drag; the release isn't a click")
    fails(saved == "potionBar", "The bar's new position is saved, not the button's")
    mount._dockX, mount._dragAt = oldDock, nil

    -- Locked layout: nothing moves.
    FP.db.counter = FP.db.counter or {}
    FP.db.counter.locked = true
    moved = nil
    f._scripts.OnDragStart(f)
    fails(moved == nil, "Locked: drag doesn't move")
    FP.db.counter.locked = nil
    FP.UI.PickList = oldPick
    L.BeginUtilityDrag, L.SaveHUD = oldBegin, oldSave
end

-- Both HUD menus share the same duration and suppression options.
do
    local picker, entries = UI.PickList
    UI.PickList = function(_, list) entries = list end
    local anchor = makeFrame("Button")
    UI.ShowAlertOptions(anchor)
    local function choose(label)
        for _, item in ipairs(entries) do
            if item.text and item.text:find(label, 1, true) then item.value(); return end
        end
        fails(false, "Missing alert option " .. label)
    end
    choose("6 seconds")
    choose("Quiet in combat")
    choose("Quest and profession chime")
    choose("Waypoint arrivals")
    fails(FP.db.alertDuration == 6 and FP.db.alertQuietCombat and FP.db.alertChime and FP.db.alertArrivals, "Alert menu updates saved settings")
    UI.PickList = picker
end

print("OK mount & counter & potions")
