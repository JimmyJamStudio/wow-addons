-- Pack for a raid, on demand. See docs/RAID.md for sources and limitations.
local _, FP = ...
local R, T = {}, FP.Theme
FP.Raid = R

local raids = {
    { "Hyjal Summit  ·  20", "No attunement. Natural flasks gain their bonus here." },
    { "Barrow Deeps  ·  10", "For the inner door, coordinate Brooch of the Wardens fragments with your group." },
    { "Onyxia's Lair  ·  40", "Bring your Drakefire Amulet. Use /ezgg attune to review the quest chain." },
}
-- First role is the default. Hybrids can switch without changing talents.
local classes = {
    HUNTER = { {"Ranged","Survival"}, "Check pet happiness, food, Growl and selected ammo. Sniper Scope is one option." },
    WARRIOR = { {"Strength","Tank"}, "Check stance, shield swap and temporary weapon buffs." },
    ROGUE = { {"Agility"}, "Check poison charges and your assigned interrupts.", {5140,"Flash Powder",10} },
    MAGE = { {"Caster"}, "Prepare water and confirm your decurse assignment.", {17020,"Arcane Powder",10} },
    WARLOCK = { {"Caster"}, "Prepare Healthstones and confirm Soulstone and curse assignments.", {6265,"Soul Shard",10} },
    PRIEST = { {"Healer","Caster"}, "Coordinate Fortitude groups and dispels.", {17029,"Sacred Candle",10} },
    PALADIN = { {"Healer","Strength","Tank"}, "Confirm blessings and aura assignments.", {21177,"Symbol of Kings",20} },
    SHAMAN = { {"Healer","Caster","Strength"}, "Check totems, weapon imbues and your group assignment.", {17030,"Ankh",3} },
    DRUID = { {"Agility","Tank","Healer","Caster"}, "Coordinate Innervate and Rebirth targets.", {17026,"Wild Thornroot",10}, {17038,"Ironwood Seed",5} },
}
local titans = {13510,"Flask of the Titans",1}
local wisdom = {13511,"Flask of Distilled Wisdom",1}
local aggression = {274274,"Flask of Natural Aggression",1}
local frenzy = {250943,"Major Frenzy Potion",5}
local kits = {
    Agility = { {250072,"Swiftstrike Steak",10}, {13452,"Elixir of the Mongoose",3}, frenzy },
    Strength = { {20452,"Smoked Desert Dumplings",10}, {250351,"Elixir of the Grizzly",3}, frenzy },
    Caster = { {13935,"Baked Salmon",10}, {13454,"Greater Arcane Elixir",3}, {13512,"Flask of Supreme Power",1} },
    Healer = { {249870,"Sage's Tea",10}, {250333,"Greater Cleric's Elixir",3}, wisdom },
    Tank = { {250068,"Savory Turtle Stew",10}, {250329,"Elixir of the Phalanx",3}, titans, {13455,"Greater Stoneshield Potion",3} },
}
local slots = {
    {1,"Head"}, {2,"Neck"}, {15,"Cloak"}, {5,"Chest"}, {9,"Bracers"},
    {10,"Gloves"}, {7,"Legs"}, {8,"Boots"}, {16,"Main hand"},
}
local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant

local alternatives = {
    [250072]={13928,"Grilled Squid",10}, [13452]={9187,"Elixir of Greater Agility",3},
    [13446]={3928,"Superior Healing Potion",5}, [13444]={13443,"Superior Mana Potion",5},
    [274274]={274273,"Flask of Natural Accuracy",1},
}

function R.Scan(class, role, raid, full, choices)
    local gear, supplies = {}, {}
    local bags = FP.Items.CountAll(FP.Items.BagIDs())
    local function pack(item)
        local key = item[1]
        local alt = alternatives[key]
        if alt and choices and choices[key] then item,alt=alt,item end
        local id, name, target = unpack(item)
        if not full then target=math.max(1,math.floor(target/2)) end
        local n = bags[id] or 0
        supplies[#supplies+1] = { name=name, id=id, status=n.." / "..target, ok=n>=target,
            need=math.max(0,target-n), key=key, other=alt and alt[2] }
    end
    local function check(slot, name, applicable)
        local id = GetInventoryItemID("player",slot)
        local link = GetInventoryItemLink("player",slot)
        local enchant = link and link:match("item:%d+:(%d*):")
        local ok = (tonumber(enchant) or 0)>0 and applicable~=false
        local status = not id and "Empty" or applicable==false and "Check type"
            or not enchant and "Unknown" or ok and "Enhanced" or "Missing"
        gear[#gear+1] = {name=name, slot=slot, ok=ok, status=status}
    end
    if class=="HUNTER" then
        local wanted = FP.Items.WantedAmmo()
        check(18,"Ranged scope", not not wanted)
        if wanted then
            local total = 0
            for id,n in pairs(bags) do
                local _,_,_,_,_,kind,sub = instant(id)
                if kind==6 and sub==wanted then total=total+n end
            end
            local ammo = FP.db.cats and FP.db.cats.ammo
            local target = ammo and (full and ammo.target or ammo.min) or (full and 2000 or 1000)
            if target<1 then target=full and 2000 or 1000 end
            supplies[1] = {name=FP.Items.AmmoLabel(), status=total.." / "..target, ok=total>=target}
        end
    end
    if full then
        for _,slot in ipairs(slots) do check(unpack(slot)) end
    else
        local equipped = GetInventoryItemID("player",16)
        gear[#gear+1]={name="Main hand",slot=16,status=equipped and "Equipped" or "Empty",ok=equipped}
    end
    local off = GetInventoryItemID("player",17)
    if full and off then
        local _,_,_,loc,_,kind = instant(off)
        if kind==2 or loc=="INVTYPE_SHIELD" then check(17,"Off hand") end
    end
    local lowest
    if GetInventoryItemDurability then
        for slot=1,18 do
            local cur,max = GetInventoryItemDurability(slot)
            if cur and max and max>0 then lowest=math.min(lowest or 100,math.floor(100*cur/max)) end
        end
    end
    gear[#gear+1] = {name="Lowest durability",status=lowest and lowest.."%" or "Unknown",ok=lowest==100}
    if raid==3 then
        local has = (bags[16309] or 0)>0 or GetInventoryItemID("player",2)==16309
        table.insert(gear,1,{name="Drakefire Amulet",status=has and "Carried" or "Required",ok=has})
    end
    pack({13446,"Major Healing Potion",5})
    if class~="WARRIOR" and class~="ROGUE" then pack({13444,"Major Mana Potion",5}) end
    local kit = class=="HUNTER" and kits.Agility or kits[role]
    pack(kit[1])
    if full then
        for i=2,#kit do pack(kit[i]) end
    end
    if full and (class=="HUNTER" or role=="Strength" or role=="Agility") then
        if raid==3 then pack(class=="HUNTER" and wisdom or titans)
        elseif role=="Survival" then pack({274276,"Flask of Natural Swiftness",1})
        else pack(aggression) end
    end
    if full and raid==3 then pack({13457,"Greater Fire Protection Potion",3}) end
    for i=3,#classes[class] do
        pack(classes[class][i])
        supplies[#supplies].source=class=="WARLOCK" and "Collect before the raid." or "Visit a reagent vendor."
    end
    return gear,supplies
end

-- Only top up the user's custom list, never buy anything or reduce an existing order.
function R.Queue(row)
    if not row.id or row.source or row.need<=0 then return end
    local _,root = FP.Market.DB()
    local n = row.need
    for _,item in ipairs(root.shop) do
        if item.id==row.id or item.name==row.name then n=n-(tonumber(item.qty) or 1) end
    end
    if n<=0 then FP:Print(row.name.." already on your shopping list.")
    elseif FP.Market.AddShopItem(row.name,n,row.id) then
        FP:Print("Added "..n.." x "..row.name.." to your shopping list.")
    end
end

local win, db, class, profile
local function label(parent,x,y,w,right,small)
    local fs=parent:CreateFontString(nil,"OVERLAY",small and "GameFontHighlightSmall" or "GameFontHighlight")
    fs:SetPoint("TOPLEFT",x,-y)
    fs:SetWidth(w)
    fs:SetJustifyH(right and "RIGHT" or "LEFT")
    fs:SetWordWrap(false)
    return fs
end

local function tooltip(b)
    local row=b.data
    if row.slot and GetInventoryItemID("player",row.slot) then
        GameTooltip:SetOwner(b,"ANCHOR_RIGHT")
        GameTooltip:SetInventoryItem("player",row.slot)
        GameTooltip:Show()
    elseif row.id then
        local tip=row.name.."\nIn bags / suggested quantity"
        if row.source then tip=tip.."\n"..row.source
        elseif row.need>0 then tip=tip.."\nClick to add the shortage to Market shopping." end
        if row.other then tip=tip.."\nRight-click to switch to "..row.other end
        T.ShowTip(b,"ANCHOR_RIGHT",tip)
    end
end

local function rowClick(b,button)
    local row=b.data
    if button=="RightButton" and row.other then
        db.choices[row.key]=not db.choices[row.key]
        R.Update()
        tooltip(b)
    elseif button=="LeftButton" and row.id then
        R.Queue(row)
    end
end

local function detail(row)
    if row.slot==18 then return "Hover to verify your scope bonus." end
    if row.slot==16 then return "Check your raid gear after travelling." end
    if row.name=="Drakefire Amulet" then return "Required for entry. Check /ezgg attune." end
    if row.name=="Lowest durability" then
        return row.ok and "All equipped items repaired." or "Check repairs before leaving town."
    end
    if not row.id then return "Uses your ammo restock minimum." end
    if row.source then return row.source end
    if row.need>0 then return "Click to add "..row.need.." to Market shopping." end
    return row.other and ("Alternative  ·  "..row.other) or "Starter quantity packed."
end

local function column(pool,rows,x,width,heading)
    local ready=0
    for i,row in ipairs(rows) do
        local b=pool[i]
        if not b then
            b=CreateFrame("Button",nil,win)
            pool[i]=b
            b.detail=label(b,8,25,width-16,false,true)
            T.RowHighlight(b,i)
            b.nameText=label(b,8,5,width-112)
            b.state=label(b,width-106,5,98,true)
            b:RegisterForClicks("LeftButtonUp","RightButtonUp")
            b:SetScript("OnEnter",tooltip)
            b:SetScript("OnLeave",function() GameTooltip:Hide() end)
            b:SetScript("OnClick",rowClick)
        end
        local h=db.full and 24 or 49
        if b.rowHeight~=h then
            b:ClearAllPoints()
            b:SetSize(width,h)
            b:SetPoint("TOPLEFT",x,-155-(i-1)*h)
            b.rowHeight=h
        end
        b.detail:SetText(db.full and "" or ("|cffabb9cc"..detail(row).."|r"))
        b.data=row
        b.nameText:SetText(row.name..(row.other and " |cff8eb9ce*|r" or ""))
        b.state:SetText((row.ok and "|cff50efb0" or "|cffffc366")..row.status.."|r")
        if row.ok then ready=ready+1 end
        b:Show()
    end
    for i=#rows+1,#pool do pool[i]:Hide() end
    heading:SetText("|cff50efb0"..pool.title.."|r   |cffb3bfd0"..ready.." / "..#rows.."|r")
end

function R.Update()
    if not win or not win:IsShown() then return end
    local role=profile[1][db.role]
    local gear,supplies=R.Scan(class,role,db.raid,db.full,db.choices)
    for i,b in ipairs(win.raids) do b:SetActive(db.raid==i) end
    win.minimum:SetActive(not db.full)
    win.full:SetActive(db.full)
    win.role:SetText(UnitClass("player").."  /  "..role..(#profile[1]>1 and "  >" or ""))
    win.note:SetText(raids[db.raid][2])
    column(win.gear,gear,22,354,win.left)
    column(win.bags,supplies,396,508,win.right)

    win.hint:SetText(db.full and "Enhanced = permanent effect present. Verify the exact bonus. Flasks are optional."
        or "Suggested starter quantities. Check your group's requirements before leaving town.")
end

local function build()
    db=FP.db.raidPrep or {}
    FP.db.raidPrep=db
    class=select(2,UnitClass("player"))
    profile=classes[class]
    db.choices=db.choices or {}
    if not raids[db.raid] then db.raid=1 end
    if not profile[1][db.role] then db.role=1 end
    win=T.Window("EZGGRaidPrep",T.HUB_W,T.HUB_H,"Raid readiness")
    win.raids={}
    for i,raid in ipairs(raids) do
        local b=T.Button(win,288,26,raid[1])
        b:SetPoint("TOPLEFT",22+(i-1)*297,-48)
        b:SetScript("OnClick",function() db.raid=i R.Update() end)
        win.raids[i]=b
    end
    win.note=label(win,25,81,866,false,true)
    win.role=T.Button(win,354,25)
    win.role:SetPoint("TOPLEFT",22,-102)
    win.role:SetScript("OnClick",function() db.role=db.role%#profile[1]+1 R.Update() end)
    win.minimum=T.Button(win,249,25,"Minimum")
    win.minimum:SetPoint("TOPLEFT",396,-102)
    win.minimum:SetScript("OnClick",function() db.full=false R.Update() end)
    win.full=T.Button(win,249,25,"Full prep")
    win.full:SetPoint("TOPLEFT",655,-102)
    win.full:SetScript("OnClick",function() db.full=true R.Update() end)
    win.gear,win.bags={title="Equipment"},{title="Supplies in bags"}
    win.left=label(win,29,136,265)
    win.right=label(win,403,136,480)
    local function footer(y,text,small)
        local fs=label(win,0,0,870,false,small)
        fs:ClearAllPoints()
        fs:SetPoint("BOTTOMLEFT",26,y)
        fs:SetText(text)
        return fs
    end
    footer(77,"|cffffcf79Before pull|r   "..profile[2])
    win.hint=footer(51,"",true)
    footer(27,"|cff8eb9ce*|r Right-click to change item. Click missing consumables to add them to Market shopping.",true)
    T.AttachHub(win,"raids")
    win:HookScript("OnShow",R.Update)
end

function R.Show()
    if not win then build() end
    win:Show()
end

function R.Toggle()
    if not win then build() end
    if win:IsShown() then win:Hide() else win:Show() end
end

local function changed()
    if win and win:IsShown() then FP:Schedule("raidPrep",0.15,R.Update) end
end
FP:On("BAG_UPDATE_DELAYED",changed)
FP:On("PLAYER_EQUIPMENT_CHANGED",changed)
FP:On("UNIT_INVENTORY_CHANGED",changed,"player")
FP:On("UPDATE_INVENTORY_DURABILITY",changed)
