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
function GetItemInfoInstant(id) return id,nil,nil,id==17 and "INVTYPE_SHIELD",nil,6,id==1 and 3 or 2 end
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
print("Raid checks passed")
