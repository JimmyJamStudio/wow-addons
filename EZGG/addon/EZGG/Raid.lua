-- Pack for a raid, on demand. See docs/RAID.md for sources and limitations.
local _, FP = ...
local R, T, RD = {}, FP.Theme, FP.RaidData
FP.Raid = R

local raids = {
    { "Hyjal Summit  ·  20", "No attunement. Natural flasks gain their bonus here." },
    { "Barrow Deeps  ·  10", "For the inner door, coordinate Brooch of the Wardens fragments with your group." },
    { "Onyxia's Lair  ·  40", "Bring your Drakefire Amulet. Use /ezgg attune to review the quest chain." },
}
-- Before-pull reminder and class reagents. Specs and their enchants are in RaidData.lua.
local classes = {
    HUNTER = { "Check pet happiness, food, Growl and selected ammo." },
    WARRIOR = { "Check stance, shield swap and temporary weapon buffs." },
    ROGUE = { "Check poison charges and your assigned interrupts.", {5140,"Flash Powder",10} },
    MAGE = { "Prepare water and confirm your decurse assignment.", {17020,"Arcane Powder",10} },
    WARLOCK = { "Prepare Healthstones and confirm Soulstone and curse assignments.", {6265,"Soul Shard",10} },
    PRIEST = { "Coordinate Fortitude groups and dispels.", {17029,"Sacred Candle",10} },
    PALADIN = { "Confirm blessings and aura assignments.", {21177,"Symbol of Kings",20} },
    SHAMAN = { "Check totems, weapon imbues and your group assignment.", {17030,"Ankh",3} },
    DRUID = { "Coordinate Innervate and Rebirth targets.", {17026,"Wild Thornroot",10}, {17038,"Ironwood Seed",5} },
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
local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant

local alternatives = {
    [250072]={13928,"Grilled Squid",10}, [13452]={9187,"Elixir of Greater Agility",3},
    [13446]={3928,"Superior Healing Potion",5}, [13444]={13443,"Superior Mana Potion",5},
    [274274]={274273,"Flask of Natural Accuracy",1},
}

---------------------------------------------------------------------------
-- Specs
---------------------------------------------------------------------------
function R.Specs(class) return RD.SPECS[class] or {} end

-- Points spent in a talent tree. Classic Era returns name, icon, points; later clients
-- return id, name, description, icon, points.
local function treePoints(i)
    if not GetTalentTabInfo then return 0 end
    local r = { pcall(GetTalentTabInfo, i) }
    if not r[1] then return 0 end
    if type(r[2]) == "string" then return tonumber(r[4]) or 0 end
    return tonumber(r[6]) or 0
end

-- Index of the spec matching the tree with the most points (the first plan on that tree).
function R.DetectSpec(class)
    local best, most = nil, 0
    for t = 1, 3 do
        local p = treePoints(t)
        if p > most then best, most = t, p end
    end
    for i, s in ipairs(R.Specs(class)) do
        if s.tree == best then return i end
    end
    return 1
end

-- A spec table, a spec name, or a consumable role ("Caster", "Tank"...) -> spec table.
local function resolvePlan(class, plan)
    if type(plan) == "table" then return plan end
    local specs = R.Specs(class)
    for _, s in ipairs(specs) do if s.name == plan then return s end end
    for _, s in ipairs(specs) do if s.role == plan then return s end end
    return specs[1]
end

---------------------------------------------------------------------------
-- Enchant ladders
---------------------------------------------------------------------------
local TIER_COLOR = { Best = "|cff50efb0", Good = "|cffc6e86a", Budget = "|cffffd24a",
    Minimum = "|cffffd24a", Other = "|cffc0c4cc" }

function R.TierName(i, n)
    if i == 1 then return "Best" end
    if i == n then return "Budget" end
    return "Good"
end

local function tierKeys(tier) return type(tier) == "table" and tier or { tier } end

-- Tier index of an enchant ID on a ladder, or nil when it isn't on it.
function R.Grade(ladder, id)
    for i, tier in ipairs(ladder or {}) do
        for _, k in ipairs(tierKeys(tier)) do
            local e = RD.ENCHANTS[k]
            if e and e[1] == id then return i end
        end
    end
end

-- The ladder for a slot, given what's equipped there (one- or two-hander, shield...).
local function ladderFor(plan, key, slot)
    local l = plan and plan.enchants and plan.enchants[key]
    if not l or (key ~= "mh" and key ~= "oh") then return l end
    local id = GetInventoryItemID("player", slot)
    if not id then return nil end
    local _, _, _, loc, _, kind = instant(id)
    if key == "mh" then return loc == "INVTYPE_2HWEAPON" and l.two or l.one end
    if loc == "INVTYPE_SHIELD" then return l.shield end
    if loc == "INVTYPE_HOLDABLE" then return l.holdable end
    if kind == 2 then return l.weapon end
end

---------------------------------------------------------------------------
-- Scan
---------------------------------------------------------------------------
-- Price a supply row from the Market's last scan: unit price (lowest buyout), when it was
-- seen, and the cost of what's still missing. Vendor and collected reagents aren't priced.
local function price(row, id, need)
    local M = FP.Market
    if not (id and M and M.Price) or row.source then return end
    local ok, unit, seen, stale = pcall(M.Price, id)
    if not ok or not unit or unit <= 0 then row.unpriced = need > 0 or nil return end
    row.unit, row.seen, row.stale = unit, seen, stale
    row.cost = need * unit
end

-- plan: a spec from RaidData (or its name, or a consumable role).
function R.Scan(class, plan, raid, full, choices)
    plan = resolvePlan(class, plan)
    local role = plan and plan.role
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
    local function check(slot, name, applicable, ladder)
        local id = GetInventoryItemID("player",slot)
        local link = GetInventoryItemLink("player",slot)
        local enchant = link and link:match("item:%d+:(%d*):")
        local eid = tonumber(enchant) or 0
        local row = { name=name, slot=slot, ladder=ladder, plan=plan and plan.name, eid=eid>0 and eid or nil }
        if eid > 0 then row.current = RD.EnchantLabel(slot, eid) or ("Enchant #"..eid) end
        if not id then row.status = "Empty"
        elseif applicable == false then row.status = "Check type"
        elseif not enchant then row.status = "Unknown"
        elseif eid == 0 then row.status = "Missing"
        elseif ladder then
            row.tier = R.Grade(ladder, eid)
            row.status = row.tier and R.TierName(row.tier, #ladder) or "Other"
            row.ok = row.tier == 1
            row.color = TIER_COLOR[row.status]
        else
            row.status, row.ok = "Enhanced", true
        end
        gear[#gear+1] = row
    end
    if class=="HUNTER" then
        local wanted = FP.Items.WantedAmmo()
        check(18,"Ranged scope", not not wanted, plan and plan.enchants.ranged)
        if wanted then
            local known = {}
            for _, a in ipairs(RD.AMMO[wanted] or {}) do known[a[1]] = a end
            -- Ammo below the Thorium minimum doesn't count. Ammo EZGG doesn't know does.
            local total, best = 0, nil
            for id,n in pairs(bags) do
                local _,_,_,_,_,kind,sub = instant(id)
                if kind==6 and sub==wanted then
                    local a = known[id]
                    if not a or a[3] <= 3 then total = total + n end
                    if a and (not best or a[3] < best[3]) then best = a end
                end
            end
            local ammo = FP.db.cats and FP.db.cats.ammo
            local target = ammo and (full and ammo.target or ammo.min) or (full and 2000 or 1000)
            if target<1 then target=full and 2000 or 1000 end
            local word = best and (RD.AMMO_TIERS[best[3]] or "Below minimum") or nil
            supplies[1] = { name=FP.Items.AmmoLabel()..(word and (" |cff8a909e·|r "..(TIER_COLOR[word] or "|cffff9a5a")..word.."|r") or ""),
                status=total.." / "..target, ok=total>=target, ammo=RD.AMMO[wanted], have=best and best[1],
                current=best and best[2], need=math.max(0,target-total),
                -- Price the shortfall at the tier you use, or Thorium when you have nothing that counts.
                buyID=(best and best[3]<=3) and best[1] or (wanted==2 and 18042 or 15997) }
        end
    end
    if full then
        for _, s in ipairs(RD.SLOTS) do
            local ladder = ladderFor(plan, s.key, s.slot)
            if s.key == "oh" then
                local off = GetInventoryItemID("player",17)
                if off then
                    local _,_,_,loc,_,kind = instant(off)
                    if ladder or kind==2 or loc=="INVTYPE_SHIELD" then check(17,"Off hand",nil,ladder) end
                end
            elseif s.key ~= "shoulder" or ladder then
                check(s.slot, s.name, nil, ladder)
            end
        end
    else
        local equipped = GetInventoryItemID("player",16)
        gear[#gear+1]={name="Main hand",slot=16,status=equipped and "Equipped" or "Empty",ok=equipped}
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
    local kit = class=="HUNTER" and kits.Agility or kits[role] or kits.Strength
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
    for i=2,#classes[class] do
        pack(classes[class][i])
        supplies[#supplies].source=class=="WARLOCK" and "Collect before the raid." or "Visit a reagent vendor."
    end
    for _,row in ipairs(supplies) do price(row, row.buyID or row.id, row.need or 0) end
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

-- The next step up the ladder from a row's tier: the first entry of the tier above.
function R.NextUpgrade(row)
    local l = row.ladder
    if not l or row.tier == 1 then return nil end
    local above = row.tier and (row.tier - 1) or #l
    local e = RD.ENCHANTS[tierKeys(l[above])[1]]
    return e and e[2], e and e[3]
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local win, db, class
local function plan()
    local specs = R.Specs(class)
    for _, s in ipairs(specs) do if s.name == db.spec then return s, false end end
    return specs[R.DetectSpec(class)], true
end

local function label(parent,x,y,w,right,small)
    local fs=parent:CreateFontString(nil,"OVERLAY",small and "GameFontHighlightSmall" or "GameFontHighlight")
    fs:SetPoint("TOPLEFT",x,-y)
    fs:SetWidth(w)
    fs:SetJustifyH(right and "RIGHT" or "LEFT")
    fs:SetWordWrap(false)
    return fs
end

-- Auction prices: "~" marks a price older than the Market's stale limit.
local function gold(copper, stale)
    local t = FP.Market.FormatGold(copper, true)
    return stale and ("|cff8a909e~|r"..t) or t
end

local function priceText(row)
    if not row.unit then
        return row.unpriced and "No auction price yet. Scan the auction house in Market." or nil
    end
    local t = "About "..gold(row.unit, row.stale).." each"
    if (row.need or 0) > 0 then t = t..",  "..gold(row.cost, row.stale).." for the "..row.need.." you need" end
    return t.."  |cff8a909e(seen "..FP.Market.FormatAge(row.seen)..")|r"
end

-- The ladder under an equipped item's tooltip: every tier, yours marked.
local function addLadder(row)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("EZGG · "..(row.plan or "").." "..row.name:lower().." enchants", 0.31, 0.94, 0.69)
    local n = #row.ladder
    for i, tier in ipairs(row.ladder) do
        local name = R.TierName(i, n)
        for j, k in ipairs(tierKeys(tier)) do
            local e = RD.ENCHANTS[k]
            if e then
                local yours = row.tier == i and row.eid == e[1]
                GameTooltip:AddDoubleLine((j == 1 and (TIER_COLOR[name]..name.."|r  ") or "       or  ")..e[2]
                    ..(yours and "  |cff50efb0< yours|r" or ""), e[3], 0.92, 0.95, 0.98, 0.6, 0.65, 0.72)
            end
        end
    end
    if row.current and not row.tier then
        GameTooltip:AddLine("Yours: "..row.current.." (not on this spec's list)", 0.75, 0.77, 0.80, true)
    end
end

local function addAmmo(row)
    GameTooltip:AddLine(" ")
    for _, a in ipairs(row.ammo) do
        local word = RD.AMMO_TIERS[a[3]] or "Below minimum"
        GameTooltip:AddDoubleLine((TIER_COLOR[word] or "|cffff9a5a")..word.."|r  "..a[2]
            ..(a[1] == row.have and "  |cff50efb0< yours|r" or ""), "", 0.92, 0.95, 0.98)
        GameTooltip:AddLine("     "..a[4], 0.6, 0.65, 0.72, true)
    end
    GameTooltip:AddLine("Thorium or better counts toward the total. Bring about 1000 per hour of raid.", 0.85, 0.88, 0.94, true)
    local p = priceText(row)
    if p then GameTooltip:AddLine(" ") GameTooltip:AddLine(p, 0.92, 0.95, 0.98, true) end
end

local function tooltip(b)
    local row=b.data
    if row.slot and GetInventoryItemID("player",row.slot) then
        GameTooltip:SetOwner(b,"ANCHOR_RIGHT")
        GameTooltip:SetInventoryItem("player",row.slot)
        if row.ladder then addLadder(row) end
        GameTooltip:Show()
    elseif row.ammo then
        GameTooltip:SetOwner(b,"ANCHOR_RIGHT")
        GameTooltip:AddLine(row.name:gsub(" |c.*$",""), 1, 1, 1)
        GameTooltip:AddLine("In bags / suggested quantity", 0.85, 0.88, 0.94)
        addAmmo(row)
        GameTooltip:Show()
    elseif row.id then
        local tip=row.name.."\nIn bags / suggested quantity"
        if row.source then tip=tip.."\n"..row.source
        elseif row.need>0 then tip=tip.."\nClick to add the shortage to Market shopping." end
        if row.other then tip=tip.."\nRight-click to switch to "..row.other end
        local p=priceText(row)
        if p then tip=tip.."\n"..p end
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
    if row.slot==18 then return row.current and ("Scope: "..row.current) or "Hover to see the scope ladder." end
    if row.ladder then
        local nextName = R.NextUpgrade(row)
        return nextName and ("Next: "..nextName) or "Best enchant for your spec."
    end
    if row.slot==16 then return "Check your raid gear after travelling." end
    if row.name=="Drakefire Amulet" then return "Required for entry. Check /ezgg attune." end
    if row.name=="Lowest durability" then
        return row.ok and "All equipped items repaired." or "Check repairs before leaving town."
    end
    if row.ammo then
        return row.current and (row.current.." · hover for the tiers") or "Thorium Headed Arrows or Shells at least."
    end
    if not row.id then return "Uses your ammo restock minimum." end
    if row.source then return row.source end
    if row.need>0 then return "Click to add "..row.need.." to Market shopping." end
    return row.other and ("Alternative  ·  "..row.other) or "Starter quantity packed."
end

local function column(pool,rows,x,width,heading)
    local ready,total,unpriced=0,0,0
    for i,row in ipairs(rows) do
        local b=pool[i]
        if not b then
            b=CreateFrame("Button",nil,win)
            pool[i]=b
            b.detail=label(b,8,25,width-16,false,true)
            T.RowHighlight(b,i)
            b.nameText=label(b,8,5,width-(pool.priced and 222 or 112))
            b.state=label(b,width-106,5,98,true)
            if pool.priced then b.cost=label(b,width-216,5,104,true) end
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
        local d=detail(row)
        if row.unit and (row.need or 0)>0 then d=d.."  ·  "..gold(row.unit,row.stale).." each" end
        b.detail:SetText(db.full and "" or ("|cffabb9cc"..d.."|r"))
        b.data=row
        local cur = row.ladder and row.current and ("  |cff8a909e"..row.current.."|r") or ""
        b.nameText:SetText(row.name..(row.other and " |cff8eb9ce*|r" or "")..cur)
        b.state:SetText((row.color or (row.ok and "|cff50efb0" or "|cffffc366"))..row.status.."|r")
        if b.cost then
            b.cost:SetText((row.cost or 0)>0 and gold(row.cost,row.stale) or row.unpriced and "|cff7c8594no price|r" or "")
            total=total+(row.cost or 0)
            if row.unpriced then unpriced=unpriced+1 end
        end
        if row.ok then ready=ready+1 end
        b:Show()
    end
    for i=#rows+1,#pool do pool[i]:Hide() end
    local cost=""
    if pool.priced and (total>0 or unpriced>0) then
        cost="     |cff8a909eTo buy|r  "..(total>0 and gold(total) or "|cff7c8594--|r")
            ..(unpriced>0 and ("  |cff7c8594+ "..unpriced.." unpriced|r") or "")
    end
    heading:SetText("|cff50efb0"..pool.title.."|r   |cffb3bfd0"..ready.." / "..#rows.."|r"..cost)
end

function R.Update()
    if not win or not win:IsShown() then return end
    local p, auto = plan()
    local gear,supplies=R.Scan(class,p,db.raid,db.full,db.choices)
    for i,b in ipairs(win.raids) do b:SetActive(db.raid==i) end
    win.minimum:SetActive(not db.full)
    win.full:SetActive(db.full)
    win.role:SetText(UnitClass("player").."  /  "..p.name..(auto and "  |cff8a909e(auto)|r" or "")
        ..(#R.Specs(class)>1 and "  >" or ""))
    win.note:SetText(raids[db.raid][2])
    column(win.gear,gear,22,354,win.left)
    column(win.bags,supplies,396,508,win.right)

    win.hint:SetText(db.full and "Best = top enchant for your spec. Hover a slot for every option, cheapest last. Flasks are optional."
        or "Suggested starter quantities. Check your group's requirements before leaving town.")
end

local function build()
    db=FP.db.raidPrep or {}
    FP.db.raidPrep=db
    class=select(2,UnitClass("player"))
    db.choices=db.choices or {}
    db.role=nil -- replaced by db.spec (nil = follow your talents)
    if not raids[db.raid] then db.raid=1 end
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
    win.role:RegisterForClicks("LeftButtonUp","RightButtonUp")
    win.role:SetScript("OnClick",function(_,button)
        local specs=R.Specs(class)
        if button=="RightButton" then
            db.spec=nil
        else
            local cur=plan()
            for i,s in ipairs(specs) do
                if s==cur then db.spec=specs[i%#specs+1].name break end
            end
        end
        R.Update()
    end)
    win.role:SetScript("OnEnter",function(self)
        T.ShowTip(self,"ANCHOR_BOTTOM","Click for the next spec plan.\nRight-click to follow your talents again.")
    end)
    win.role:SetScript("OnLeave",function() GameTooltip:Hide() end)
    win.minimum=T.Button(win,249,25,"Minimum")
    win.minimum:SetPoint("TOPLEFT",396,-102)
    win.minimum:SetScript("OnClick",function() db.full=false R.Update() end)
    win.full=T.Button(win,249,25,"Full prep")
    win.full:SetPoint("TOPLEFT",655,-102)
    win.full:SetScript("OnClick",function() db.full=true R.Update() end)
    win.gear,win.bags={title="Equipment"},{title="Supplies in bags",priced=true}
    win.left=label(win,29,136,265)
    win.right=label(win,403,136,480)
    local function footer(y,text,small)
        local fs=label(win,0,0,870,false,small)
        fs:ClearAllPoints()
        fs:SetPoint("BOTTOMLEFT",26,y)
        fs:SetText(text)
        return fs
    end
    footer(77,"|cffffcf79Before pull|r   "..classes[class][1])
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
FP:On("CHARACTER_POINTS_CHANGED",changed)
