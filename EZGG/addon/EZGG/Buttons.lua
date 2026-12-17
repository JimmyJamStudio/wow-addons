-- Per-character floating action buttons. Never create or rebind protected
-- frames in combat. Reuse the same frame when a deleted slot is filled again.
local _, FP = ...
local T, L = FP.Theme, FP.Layout
local B = { limit = 12 }
FP.Buttons = B
local frames = {}
local manager
local shortcuts = {
    { "Hub", "EZGG Hub", T.ICON.LOGO, function() FP.UI.ToggleHub() end },
    { "Raid", "Raid readiness", "Interface\\Icons\\INV_BannerPVP_02", function() FP.Raid.Toggle() end },
    { "Gear", "Dungeon sets", T.ICON.SETS, function() FP.Dungeons.Show("sets") end },
    { "Craft", "Crafting planner", T.ICON.CRAFT, function() FP.CraftUI.Toggle() end },
    { "Goals", "Goal tracker", T.ICON.ATTUNE, function() FP.Goals.ToggleTracker() end },
}
local byName = {}
for _,entry in ipairs(shortcuts) do byName[entry[1]] = entry end

local function config()
    FP.db.floatingButtons = FP.db.floatingButtons or {}
    return FP.db.floatingButtons
end

local function blocked()
    if InCombatLockdown and InCombatLockdown() then
        FP:Print("Edit floating buttons after combat.")
        return true
    end
end

local function paint(b)
    local a = config()[b.index]
    if not a then return end
    local icon, text, dim
    if a.kind == "item" then
        local count = (C_Item and C_Item.GetItemCount) or GetItemCount
        local texture = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
        icon = texture and texture(a.id)
        local n = count and count(a.id) or 0
        text, dim = tostring(n), n == 0
    elseif a.kind == "spell" then
        local texture = (C_Spell and C_Spell.GetSpellTexture) or GetSpellTexture
        icon = texture and texture(a.id)
    elseif a.kind == "macro" then
        local name, image = GetMacroInfo(a.id)
        icon, text, dim = image, "M", not name
    elseif a.kind == "shortcut" then
        local entry = byName[a.id]
        if entry then icon, text = entry[3], entry[1] end
    else
        text = "|cff33f29e+|r"
    end
    b.icon:SetTexture(icon or (a.kind and 134400 or nil))
    b.icon:SetDesaturated(dim or false)
    b.text:ClearAllPoints()
    if a.kind then b.text:SetPoint("BOTTOMRIGHT",-5,5)
    else b.text:SetPoint("CENTER") end
    b.text:SetText(text or "")
end

local function bind(b, a)
    config()[b.index] = a
    b:SetAttribute("type1", nil)
    b:SetAttribute("item1", nil)
    b:SetAttribute("spell1", nil)
    b:SetAttribute("macro1", nil)
    if a.kind == "spell" or a.kind == "item" or a.kind == "macro" then
        b:SetAttribute(a.kind.."1", a.kind == "item" and ("item:"..a.id) or a.id)
        b:SetAttribute("type1", a.kind)
    end
    paint(b)
    if manager and manager:IsShown() then manager:refresh() end
end

local function drop(b)
    if blocked() then return end
    local kind, id, _, spellID = GetCursorInfo()
    if kind == "spell" then
        id = spellID -- first cursor value is a spellbook index
    elseif kind == "macro" then
        id = GetMacroInfo(id) -- store the name so reordered slots cannot change the action
    elseif kind ~= "item" then
        id = nil
    end
    if not id then
        FP:Print("Drag a bag item, spellbook spell or macro onto the button.")
        return
    end
    bind(b, {kind=kind, id=id})
    ClearCursor()
end

local function remove(b)
    if blocked() or L.active then return end
    bind(b,{})
    b:Hide()
    b:ClearAllPoints()
    config()[b.index] = nil
    L.RemoveFloating(b.key)
    if manager and manager:IsShown() then manager:refresh() end
end

local function menu(b,anchor)
    if blocked() then return end
    local entries = {
        { header = "Floating button "..b.index.." / "..B.limit },
        { text = "|cff33f29e+ New floating button|r", value = B.Add },
        { header = "Assign EZGG shortcut" },
    }
    for _,entry in ipairs(shortcuts) do
        local name = entry[1]
        entries[#entries+1] = { text=entry[2], value=function()
            if not blocked() then bind(b,{kind="shortcut",id=name}) end
        end }
    end
    entries[#entries+1] = { divider=true }
    entries[#entries+1] = { text="Clear assignment", value=function()
        if not blocked() then bind(b,{}) end
    end }
    entries[#entries+1] = { text="|cffff977eRemove button|r", value=function() remove(b) end }
    FP.UI.PickList(anchor or b, entries, function(fn) fn() end)
end

local function tooltip(b)
    local a = config()[b.index]
    GameTooltip:SetOwner(b,"ANCHOR_TOP")
    if a.kind == "item" then GameTooltip:SetHyperlink("item:"..a.id)
    elseif a.kind == "spell" then GameTooltip:SetSpellByID(a.id)
    elseif a.kind == "macro" then GameTooltip:AddLine("Macro  "..a.id)
    elseif byName[a.id] then GameTooltip:AddLine(byName[a.id][2])
    else GameTooltip:AddLine("Floating button "..b.index,0.2,0.95,0.62) end
    GameTooltip:AddLine("Drop an item, spell or macro. Right-click for options.",0.9,0.93,1,true)
    GameTooltip:AddLine("Shift-drag to snap  ·  Alt to skip  ·  Ctrl-wheel to resize",0.7,0.8,0.9,true)
    GameTooltip:Show()
end

local function create(i)
    local name, key = "EZGGFloatingButton"..i, "float"..i
    local b = CreateFrame("Button",name,UIParent,"SecureActionButtonTemplate")
    frames[i] = b
    b.index, b.key = i, key
    b:SetSize(52,52)
    b:SetFrameStrata("MEDIUM")
    b:SetMovable(true)
    b:SetClampedToScreen(true)
    b:EnableMouse(true)
    b:EnableMouseWheel(true)
    b:RegisterForDrag("LeftButton")
    b:RegisterForClicks("LeftButtonUp","RightButtonUp")
    b:SetAttribute("useOnKeyDown",false)
    b:SetAttribute("shift-type1","")
    T.Backdrop(b,T.C.HUD_BG,T.C.ACCENT_BORDER,T.C.ACCENT)
    b.icon = b:CreateTexture(nil,"ARTWORK")
    b.icon:SetPoint("TOPLEFT",5,-5)
    b.icon:SetPoint("BOTTOMRIGHT",-5,5)
    b.icon:SetTexCoord(0.08,0.92,0.08,0.92)
    T.UtilityTrim(b)
    b.text = b:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
    b.text:SetShadowColor(0,0,0,1)
    b.text:SetShadowOffset(1,-1)
    local hl = b:CreateTexture(nil,"HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(0.20,0.95,0.62,0.16)
    b:SetScript("OnReceiveDrag",drop)
    b:SetScript("OnEnter",tooltip)
    b:SetScript("OnLeave",function() GameTooltip:Hide() end)
    b:SetScript("OnDragStart",function(self)
        if not IsShiftKeyDown() or blocked() or (FP.db.counter and FP.db.counter.locked) then return end
        self._dragging = true
        self:StartMoving()
        if L.BeginUtilityDrag then L.BeginUtilityDrag(key, self) end
    end)
    b:SetScript("OnDragStop",function(self) L.FinishUtilityDrag(key,self) end)
    b:SetScript("OnMouseWheel",function(self,delta)
        if IsControlKeyDown() and not blocked() then
            L.SetHUDScale(key,self,self:GetScale()+delta*0.05)
        end
    end)
    b:SetScript("PostClick",function(self,button)
        if self._dragging or (self._dragAt and GetTime()-self._dragAt<0.2) then return end
        local a = config()[i]
        if button=="RightButton" or not a.kind then menu(self)
        elseif a.kind=="shortcut" and byName[a.id] and not blocked() then byName[a.id][4]() end
    end)
    L.RegisterHUD({
        key=key, label="Button "..i, frameName=name, floating=true,
        getFrame=function() if config()[i] then return b end end,
        defaultPoint={"CENTER","CENTER",((i-1)%6-2.5)*58,-100-math.floor((i-1)/6)*58},
    })
    return b
end

local function show(i,a)
    local b = frames[i] or create(i)
    bind(b,a)
    L.ApplyHUD(b.key,b)
    b:Show()
    return b
end

local function add(preferred)
    if blocked() then return end
    if L.active then FP:Print("Finish Move Mode before adding a button.") return end
    for i=1,B.limit do
        if not config()[i] and (not preferred or preferred==i) then
            local b = show(i,{})
            FP:Print("Button "..i.." created. Drop an item, spell or macro, or right-click for shortcuts.")
            return b
        end
    end
    FP:Print("All "..B.limit.." floating buttons are in use. Right-click one to change or remove it.")
end

function B.Add() return add() end

-- Use ordinary preview rows. Protected actions always stay on the HUD.
function B.Manager(win)
    manager = CreateFrame("Frame",nil,win)
    manager:SetPoint("TOPLEFT",16,-82)
    manager:SetPoint("BOTTOMRIGHT",-16,12)
    local function label(parent,x,y,width)
        local fs=parent:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
        fs:SetPoint("TOPLEFT",x,-y)
        fs:SetWidth(width)
        fs:SetWordWrap(false)
        fs:SetJustifyH("LEFT")
        return fs
    end
    local summary=label(manager,0,4,670)
    label(manager,0,28,880):SetText("Drop a spell, macro or bag item on a button. Shift-drag to snap, hold Alt to place freely, or Ctrl-scroll to resize.")
    local move=T.Button(manager,128,24,"Move buttons",{primary=true})
    move:SetPoint("TOPRIGHT",-4,0)
    move:SetScript("OnClick",function()
        if blocked() then return end
        win:Hide()
        L.SetEditMode(true,false)
    end)
    local rows={}
    for i=1,B.limit do
        local r=CreateFrame("Frame",nil,manager)
        rows[i]=r
        r:SetSize(436,60)
        r:SetPoint("TOPLEFT",((i-1)%2)*450,-56-math.floor((i-1)/2)*69)
        T.Backdrop(r,T.C.HUD_BG,T.C.BORDER_MED)
        r.icon=r:CreateTexture(nil,"ARTWORK")
        r.icon:SetPoint("LEFT",10,0)
        r.icon:SetSize(38,38)
        r.icon:SetTexCoord(0.08,0.92,0.08,0.92)
        r.title=label(r,60,13,255)
        r.info=label(r,60,33,255)
        r.edit=T.Button(r,90,24,"Add",{small=true})
        r.edit:SetPoint("RIGHT",-12,0)
        r.edit:SetScript("OnClick",function(self)
            if config()[i] then menu(frames[i],self) else add(i) end
        end)
        r:EnableMouse(true)
        r:SetScript("OnReceiveDrag",function()
            if blocked() then return end
            local b=config()[i] and frames[i] or add(i)
            if b then drop(b) end
        end)
    end
    function manager:refresh()
        local used=0
        for i,r in ipairs(rows) do
            local a,b=config()[i],frames[i]
            local title,info="Available","Create a button or drop an action here"
            if a and b then
                used=used+1
                local saved=L.GetHUD(b.key)
                local target=saved and saved.snap and L.huds[saved.snap.to]
                info=target and ("Attached to "..target.label) or "Free placement"
                title="Unassigned"
                if a.kind=="item" then title=FP.Items.Name(a.id)
                elseif a.kind=="spell" then
                    local get=(C_Spell and C_Spell.GetSpellName) or GetSpellInfo
                    title=get and get(a.id)
                elseif a.kind=="macro" then title="Macro  "..a.id
                elseif byName[a.id] then title=byName[a.id][2] end
                title=title or tostring(a.id)
            end
            r.icon:SetTexture(a and b and b.icon:GetTexture() or T.ICON.LOGO_SM)
            r.icon:SetAlpha(a and 1 or 0.35)
            r.title:SetText(string.format("|cff33f29e%02d|r   %s",i,title))
            r.info:SetText("|cffadbacc"..info.."|r")
            r.edit:SetText(a and "Options" or "+ Add")
        end
        summary:SetText(string.format("|cff33f29eFLOATING BUTTONS|r    %d / %d used on this character",used,B.limit))
    end
    manager:SetScript("OnShow",manager.refresh)
    manager:refresh()
    return manager
end

local pending
local function restore()
    if InCombatLockdown and InCombatLockdown() then pending=true return end
    pending=nil
    for i=1,B.limit do
        local a=config()[i]
        if a then show(i,a) end
    end
    L.RefreshUtilityDock()
end
FP:On("PLAYER_LOGIN",restore)
FP:On("PLAYER_REGEN_ENABLED",function() if pending then restore() end end)
local function repaint()
    for _,b in pairs(frames) do if b:IsShown() then paint(b) end end
end
FP:On("BAG_UPDATE_DELAYED",repaint)
FP:On("UPDATE_MACROS",repaint)
