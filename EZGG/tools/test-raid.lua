local dir=arg[1] or "addon/EZGG"
local bags,shop={},{}
local FP={db={cats={ammo={min=600,target=1600}}},On=function() end,Print=function() end,
    Items={BagIDs=function() return {} end,CountAll=function() return bags end,
        WantedAmmo=function() return 3 end,AmmoLabel=function() return "Bullets" end},
    Market={Shop=function() return shop end,
        AddShopItem=function(name,n,id) shop[#shop+1]={name=name,qty=n,id=id} return true end}}
function GetInventoryItemID(_,slot) return slot end
function GetInventoryItemLink(_,slot) return "item:1:"..(slot==18 and "8720" or "")..":0" end
function GetInventoryItemDurability(slot) return slot==4 and 15 or 30,30 end
local itemInfo=function(id) return id,nil,nil,id==17 and "INVTYPE_SHIELD",nil,6,id==1 and 3 or 2 end
function GetItemInfoInstant(id) return itemInfo(id) end
assert(loadfile(dir.."/RaidData.lua"))("EZGG",FP)
assert(loadfile(dir.."/Raid.lua"))("EZGG",FP)
local R=FP.Raid
local function find(rows,key)
    for _,r in ipairs(rows) do if r.name==key or r.id==key then return r end end
end
local sets={HUNTER={"Ranged","Survival"}, MAGE={"Caster"}, WARLOCK={"Caster"}, PRIEST={"Healer","Caster"},
    ROGUE={"Agility"}, SHAMAN={"Healer","Caster","Strength"}, PALADIN={"Healer","Tank","Strength"},
    DRUID={"Agility","Tank","Healer","Caster"}, WARRIOR={"Tank","Strength"}}
for class,roles in pairs(sets) do
    for _,role in ipairs(roles) do
        for raid=1,3 do
            for _,full in ipairs({false,true}) do
                local g,s=R.Scan(class,role,raid,full)
                assert(find(g,"Lowest durability").status=="50%")
                assert((find(g,"Drakefire Amulet")~=nil)==(raid==3))
                assert((find(g,"Off hand")~=nil)==full)
                assert((find(s,13444)~=nil)==(class~="ROGUE" and class~="WARRIOR"))
                local flasks=0
                for _,row in ipairs(s) do
                    if row.name:find("Flask") then
                        assert(raid~=3 or not row.name:find("Natural"))
                        flasks=flasks+1
                    end
                end
                assert(flasks==(full and 1 or 0))
            end
        end
    end
end
bags={[1]=700,[2]=5000,[16309]=1,[13928]=8}
local g,s=R.Scan("HUNTER","Ranged",3,false,{[250072]=true})
assert(find(g,"Drakefire Amulet").ok and find(g,"Ranged scope").ok)
assert(find(s,"Bullets").status=="700 / 600" and find(s,13928).ok)
GetInventoryItemLink=function() return "item:42::0" end
g,s=R.Scan("HUNTER","Ranged",1,true,{[250072]=true,[274274]=true})
assert(find(g,"Ranged scope").status=="Missing" and find(s,274273))
assert(not find(s,"Bullets").ok)
R.Queue(find(s,13928))
R.Queue(find(s,13928))
assert(#shop==1 and shop[1].qty==7, tostring(#shop).." "..tostring(shop[1] and shop[1].qty))
GetInventoryItemLink=function() end
g,s=R.Scan("MAGE","Caster",1,true)
assert(find(g,"Chest").status=="Unknown")
R.Queue(find(s,17020))
assert(#shop==1)

-- Every ladder key names a known enchant, and every spec has a role with a consumable kit.
local RD=FP.RaidData
local function keys(tier) return type(tier)=="table" and tier or {tier} end
for cls,specs in pairs(RD.SPECS) do
    for _,spec in ipairs(specs) do
        assert(({Strength=1,Agility=1,Caster=1,Healer=1,Tank=1,Ranged=1,Survival=1})[spec.role], cls.." "..spec.name.." role")
        for slot,ladder in pairs(spec.enchants) do
            local list = (slot=="mh" or slot=="oh") and ladder or {x=ladder}
            for _,l in pairs(list) do
                for _,tier in ipairs(l) do
                    for _,k in ipairs(keys(tier)) do assert(RD.ENCHANTS[k], cls.." "..spec.name.." "..slot.." unknown "..k) end
                end
            end
        end
    end
end

-- Ladder grading: gloves on a Marksmanship hunter.
local links={}
GetInventoryItemLink=function(_,slot) return links[slot] or "item:1::0" end
GetInventoryItemID=function(_,slot) return slot~=17 and slot or nil end
links[10]="item:1:8206:0"   -- Greater Agility (+10): the middle of three tiers
links[9]="item:1:7656:0"    -- Superior Agility (+9): best
links[5]="item:1:1892:0"    -- Major Stamina: enchanted, but not on the list
links[18]="item:1:663:0"    -- Deadly Scope: budget
g=R.Scan("HUNTER","Marksmanship",1,true)
local gl=find(g,"Gloves")
assert(gl.status=="Good" and not gl.ok and gl.current=="Greater Agility (+10)", gl.status)
assert(R.NextUpgrade(gl)=="Superior Agility (+15)")
assert(gl.best=="Superior Agility (+15)" and gl.bestSource=="Enchanting", "gear rows name the best enchant")
assert(find(g,"Head").best and find(g,"Head").best:find("Arcanum",1,true), "head names its arcanum")
assert(find(g,"Bracers").status=="Best" and find(g,"Bracers").ok)
assert(find(g,"Chest").status=="Other" and find(g,"Chest").current=="Major Stamina (+10)")
assert(find(g,"Ranged scope").status=="Budget")
links[18]="item:1:664:0"    -- Sniper Scope: good for hunters, below SAF-T and Biznicks
g=R.Scan("HUNTER","Marksmanship",1,true)
assert(find(g,"Ranged scope").status=="Good" and find(g,"Ranged scope").best:find("SAF-T",1,true))
links[8]="item:1:911:0"     -- Minor Speed counts as Best on hunter boots
links[7]="item:1:8491:0"    -- Forceful Rugged Armor Kit: hunter legs budget
g=R.Scan("HUNTER","Marksmanship",1,true)
assert(find(g,"Boots").status=="Best" and find(g,"Legs").status=="Budget")
assert(find(g,"Head").status=="Missing")
assert(not find(g,"Shoulders"), "no shoulder ladder for hunters")
-- Tanks audit shoulders; casters with a held off-hand get the Wisdom ladder.
g=R.Scan("WARRIOR","Protection",1,true)
assert(find(g,"Shoulders"))
GetInventoryItemID=function(_,slot) return slot end
itemInfo=function(id) return id,nil,nil,id==17 and "INVTYPE_HOLDABLE" or "INVTYPE_WEAPON",nil,id==17 and 4 or 2,0 end
links[17]="item:1:7661:0"
g=R.Scan("MAGE","Fire",1,true)
assert(find(g,"Off hand").status=="Best")

-- Ammo: Thorium or better counts, the best stack carried names the tier.
itemInfo=function(id) return id,nil,nil,nil,nil,6,2 end
FP.Items.WantedAmmo=function() return 2 end
FP.Items.AmmoLabel=function() return "Arrows" end
bags={[18042]=900,[11285]=5000,[274387]=200}
g,s=R.Scan("HUNTER","Marksmanship",1,false)
local ammo=s[1]
assert(ammo.status=="1100 / 600" and ammo.ok and ammo.have==274387, ammo.status)
assert(ammo.name:find("Best",1,true))
bags={[11285]=5000}
g,s=R.Scan("HUNTER","Marksmanship",1,false)
assert(s[1].status=="0 / 600" and not s[1].ok and s[1].name:find("Below minimum",1,true))
-- Ammo sub-rows: every tier that counts, plus weaker ammo carried; they carry the shortfall.
local subs={}
for _,r in ipairs(s) do if r.sub then subs[#subs+1]=r end end
assert(#subs==4 and subs[1].id==274387 and subs[1].tierWord=="Best" and subs[3].tierWord=="Minimum", #subs)
assert(subs[1].need==600 and subs[4].id==11285 and subs[4].need==0 and subs[4].have==5000, "jagged shown, not bought")
assert(s[2].sub and s[5].sub and not s[6].sub, "sub-rows sit right under the ammo row")

-- Hunter full kit: the shared raid list, pet food by diet, 3000 ammo.
bags={[8952]=12,[8957]=40}
GetPetFoodTypes=function() return "Meat","Bread" end
g,s=R.Scan("HUNTER","Marksmanship",2,true)
assert(find(s,13444).status=="0 / 15" and find(s,250341) and find(s,20520) and find(s,20747) and find(s,14530) and find(s,13457))
local pf=find(s,"Pet food")
assert(pf.status=="12 / 20" and pf.source:find("Roasted Quail",1,true) and not pf.source:find("Spotted",1,true), pf.status)
assert(s[1].status:find("/ 3000",1,true), s[1].status)
GetPetFoodTypes=nil
g,s=R.Scan("ROGUE","Agility",2,true)
assert(not find(s,"Pet food") and not find(s,250341), "other classes keep their own kit")
-- Spec detection follows the tree with the most points; shared trees pick the first plan.
GetTalentTabInfo=function(i) return "Tree"..i,"icon",({5,31,15})[i] end
assert(R.Specs("DRUID")[R.DetectSpec("DRUID")].name=="Feral Cat")
assert(R.Specs("HUNTER")[R.DetectSpec("HUNTER")].name=="Marksmanship")
GetTalentTabInfo=function(i) return i,"Tree"..i,"desc","icon",({0,0,41})[i] end
assert(R.Specs("PALADIN")[R.DetectSpec("PALADIN")].name=="Retribution")
-- Forever: no talent tabs; points come from the trait tree (Talents.lua).
GetTalentTabInfo=nil
FP.Talents={PointsByTree=function() return {5,35,6} end}
assert(R.Specs("HUNTER")[R.DetectSpec("HUNTER")].name=="Marksmanship", "trait tree points pick Marksmanship")
FP.Talents=nil
assert(R.DetectSpec("HUNTER")==1, "no talent data at all: first plan")

-- Prices: cost of the shortfall from the Market's lowest buyout; vendor reagents unpriced.
local prices={[13446]={5000,false},[18042]={2,true}}
FP.Market.Price=function(id) local p=prices[id] if p then return p[1],1000,p[2] end end
bags={[13446]=1,[11285]=5000}
g,s=R.Scan("HUNTER","Marksmanship",1,true)
local pot=find(s,13446)
assert(pot.unit==5000 and pot.cost==4*5000 and not pot.stale, tostring(pot.cost))
local ammo2=s[1]
assert(ammo2.buyID==18042 and ammo2.cost==2*ammo2.need and ammo2.stale, "ammo priced at Thorium")
assert(find(s,13444).unpriced and not find(s,13444).unit, "no price recorded")
g,s=R.Scan("MAGE","Fire",1,true)
assert(not find(s,17020).unit and not find(s,17020).unpriced, "vendor reagents aren't priced")
-- Every Enchanting enchant ID must be one the Forever client's recipe data applies to that
-- slot (catches classic IDs mixed in). Item-applied enchants (arcanums, kits, mantles,
-- scopes, spikes) aren't in that data.
do
    local core, names, records = nil, nil, {}
    _G.LibStub=function() return { IsGameVersion=function() return true end,
        LoadCore=function(_, _, t) core=t end, LoadBorrowed=function() end, LoadNames=function(_, _, t) names=t end,
        LoadEnchantsCore=function(_, t) for k,v in pairs(t) do records[k]=v end end, LoadEnchantsNames=function() end } end
    _G.GetLocale=function() return "enUS" end
    assert(loadfile(dir.."/libs/LibProfessionDB/Data/Forever/_core/Enchanting.lua"))()
    assert(loadfile(dir.."/libs/LibProfessionDB/Data/Forever/enUS/Enchanting.lua"))()
    _G.LibStub, _G.GetLocale=nil, nil
    -- enchant ID -> the effect texts of the recipes that apply it
    local applied={}
    for sp,r in pairs(core) do
        if r.enchantId then
            applied[r.enchantId]=applied[r.enchantId] or {}
            table.insert(applied[r.enchantId], (names[sp] and names[sp].effect or "").." "..(names[sp] and names[sp].name or ""))
        end
    end
    local n=0
    for key,e in pairs(RD.ENCHANTS) do
        if e[3]=="Enchanting" or e[3]:find("^Enchanting") then
            local fx=applied[e[1]]
            assert(fx, key.." ("..e[1]..") isn't an enchant the Forever client's Enchanting recipes apply")
            -- The amount in our label ("+10") must be the one Forever's recipe gives.
            local amount=e[2]:match("%(%+?(%d+)")
            if amount then
                -- Recipes with no number in their text ("Speed Increase") can't be compared.
                local hit, numbered=false, false
                for _,t in ipairs(fx) do
                    if t:find("%d") then numbered=true end
                    if t:find("%f[%d]"..amount.."%f[%D]") then hit=true end
                end
                hit = hit or not numbered
                assert(hit, key.." says "..amount.." but Forever's recipe says: "..table.concat(fx," / "))
            end
            n=n+1
        end
    end
    assert(n>70, "checked "..n)
    -- Arcanums, armor kits and shoulder enchants: the client's enchant records, right slot.
    local slotOf={head="HEAD",kit="LEGS",shoulder="SHOULDER"}
    local m=0
    for key,e in pairs(RD.ENCHANTS) do
        local want=slotOf[e[4]]
        if want and not (e[3]=="Enchanting" or e[3]:find("^Enchanting")) then
            local r=records[e[1]]
            assert(r, key.." ("..e[1]..") isn't in the Forever client's enchant records")
            local ok=false
            for _,sl in ipairs(r.slots or {}) do if sl==want then ok=true end end
            assert(ok, key.." doesn't go on "..want)
            m=m+1
        end
    end
    assert(m>=25, "checked "..m.." item enchants")
end
-- Exercise the real per-faction shopping list with no legacy root.shop.
assert(loadfile(dir.."/Market.lua"))("EZGG",FP)
GetRealmName=function() return "Forever" end
UnitFactionGroup=function() return "Horde" end
local row={id=13928,name="Grilled Squid",need=5}
FP.Market.AddShopItem(row.name,2,row.id)
R.Queue(row)
R.Queue(row)
assert(#FP.Market.Shop()==1 and FP.Market.Shop()[1].qty==5)
UnitFactionGroup=function() return "Alliance" end
assert(#FP.Market.Shop()==0)
R.Queue(row)
assert(FP.Market.Shop()[1].qty==5)
print("Raid checks passed")
