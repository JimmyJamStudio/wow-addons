local dir=arg[1] or "addon/EZGG"
local bags,shop={},{}
local FP={db={cats={ammo={min=600,target=1600}}},On=function() end,Print=function() end,
    Items={BagIDs=function() return {} end,CountAll=function() return bags end,
        WantedAmmo=function() return 3 end,AmmoLabel=function() return "Bullets" end},
    Market={DB=function() return {},{shop=shop} end,
        AddShopItem=function(name,n,id) shop[#shop+1]={name=name,qty=n,id=id} return true end}}
function GetInventoryItemID(_,slot) return slot end
function GetInventoryItemLink(_,slot) return "item:1:"..(slot==18 and "664" or "")..":0" end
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
bags={[1]=700,[2]=5000,[16309]=1,[13928]=6}
local g,s=R.Scan("HUNTER","Ranged",3,false,{[250072]=true})
assert(find(g,"Drakefire Amulet").ok and find(g,"Ranged scope").ok)
assert(find(s,"Bullets").status=="700 / 600" and find(s,13928).ok)
GetInventoryItemLink=function() return "item:42::0" end
g,s=R.Scan("HUNTER","Ranged",1,true,{[250072]=true,[274274]=true})
assert(find(g,"Ranged scope").status=="Missing" and find(s,274273))
assert(not find(s,"Bullets").ok)
R.Queue(find(s,13928))
R.Queue(find(s,13928))
assert(#shop==1 and shop[1].qty==4)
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
assert(find(g,"Bracers").status=="Best" and find(g,"Bracers").ok)
assert(find(g,"Chest").status=="Other" and find(g,"Chest").current=="Major Stamina (+10)")
assert(find(g,"Ranged scope").status=="Budget")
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

-- Spec detection follows the tree with the most points; shared trees pick the first plan.
GetTalentTabInfo=function(i) return "Tree"..i,"icon",({5,31,15})[i] end
assert(R.Specs("DRUID")[R.DetectSpec("DRUID")].name=="Feral Cat")
assert(R.Specs("HUNTER")[R.DetectSpec("HUNTER")].name=="Marksmanship")
GetTalentTabInfo=function(i) return i,"Tree"..i,"desc","icon",({0,0,41})[i] end
assert(R.Specs("PALADIN")[R.DetectSpec("PALADIN")].name=="Retribution")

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
print("Raid checks passed")
