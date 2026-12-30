-- Disenchant estimates use the existing Market tooltip hooks and the active AH.
-- Run with luajit tools/test-disenchant.lua addon/EZGG
local dir = arg[1] or "addon/EZGG"
local FP, login = {db={}}, {}
function FP:On(event, fn)
    if event == "PLAYER_LOGIN" then login[#login+1] = fn end
end
local now, day = 1796800000, 86400
time = function() return now end
UnitFactionGroup = function() return "Horde" end
GetRealmName = function() return "Forever" end
local q, level, class, slot, bind, sub = 2, 22, 4, "INVTYPE_SHOULDER", 2, 1
C_Item = {
    GetItemInfo = function(id)
        if id == 4314 or id == "item:4314" then
            return "Shoulders", nil, q, level, 17, nil, nil, 1, slot, 1, 350, class, sub, bind
        end
    end,
}
local shift = false
IsShiftKeyDown = function() return shift end
local callback
Enum = {TooltipDataType={Item=0}}
TooltipDataProcessor = {AddTooltipPostCall=function(_,fn) callback=fn end}
assert(loadfile(dir.."/Market.lua"))("EZGG", FP)
assert(loadfile(dir.."/Disenchant.lua"))("EZGG", FP)
for _,f in ipairs(login) do f() end
local M = FP.Market
local function quote(id, price, age)
    M.RecordItemSnapshot(id, "Mat "..id, 1, 1, {price}, 10, 5, now-(age or 0)*day)
end
local function tooltip(data)
    local rows = {}
    local spacer
    callback({
        AddLine=function(_,s) spacer = #rows == 0 and s == " " end,
        AddDoubleLine=function(_,l,r) rows[#rows+1] = l.." "..r end,
    }, data or {id=4314})
    assert((#rows == 0 and not spacer) or spacer, "only visible Market sections get a leading gap")
    local raw = table.concat(rows,"\n")
    return raw:gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r",""), #rows, raw
end

-- Recorded totals are spread over all rolls. Do not multiply by chance again.
local history = {n=4, c=4, l=22, q=2, m={[10940]={3,15},[10998]={1,2}}}
EZGGCollectedDB = {disenchants={[4314]=history}}
quote(10940, 133, 2)
quote(10940, 133, 1)
quote(10940, 9000)
quote(10978, 365)
quote(10998, 879, 9)
assert(not M.DisenchantValue(4314).net and tooltip():find("Scan AH"), "old quotes cannot create a partial total")
quote(10998, 879)
local v = M.DisenchantValue(4314)
assert(v.net == 745 and v.samples == 4 and v.vendor == 350 and not v.ah, "material medians work without an item auction")
assert(v.mats[1].qty == 3.75 and v.mats[2].qty == (12*0.15*1.5+2)/16)
assert(math.abs(v.mats[2].chance-0.175)<0.00001 and math.abs(v.mats[3].chance-0.075)<0.00001)
local text, n = tooltip()
assert(n == 2 and text:find("^EZGG Market Shift for details") and text:find("Disenchant %(net%) ~ 7|T.-45|T.-CopperIcon"))
assert(not text:find("rolls") and not text:find("Horde AH"), "compact view keeps the source in Shift details")
quote(4314, 670)
shift = true
local raw
text, n, raw = tooltip()
assert(text:find("^EZGG Market") and select(2,text:gsub("EZGG","")) == 1)
assert(text:find("Horde AH") < text:find("Disenchant") and text:find("Base + your 4 rolls",1,true))
assert(raw:find("|cff55daffHorde AH") and raw:find("INV_Enchant_Disenchant") and text:find("Estimate source"))
assert(text:find("Vendor") and text:find("AH if tradable") and text:find("75%%  5 x") and text:find("17.5%%  1.68 x"))
assert(M.DisenchantValue(4314).ah == 637)
ITEM_SOULBOUND = "Soulbound"
assert(not tooltip({id=4314,lines={{leftText="Soulbound"}}}):find("AH if tradable"))
bind = 1
assert(not M.DisenchantValue(4314).ah)
bind = 2
local _,root = M.DB()
root.tooltips = false
assert(tooltip() == "")
root.tooltips = true
M.SetViewNeutral(true)
assert(not M.DisenchantValue(4314).net, "never borrow missing prices from the faction AH")
quote(10940, 200)
quote(10998, 500)
assert(not M.DisenchantValue(4314).net, "missing shard price cannot silently reduce the estimate")
quote(10978, 300)
assert(M.DisenchantValue(4314).net == math.floor((3.75*200 + 0.29375*500 + 0.075*300)*0.85+0.5) and tooltip():find("15%% cut"))
M.SetViewNeutral(false)

-- One result only nudges the estimate. At 12 matching rolls the prior and observations weigh equally.
history.n = 1
history.m = {[10940]={1,5}}
v = M.DisenchantValue(4314)
assert(v.samples == 1 and math.abs(v.mats[1].chance - 10/13) < 0.00001 and #v.mats == 3)
history.n, history.m = 12, {[10940]={12,60}}
v = M.DisenchantValue(4314)
assert(v.samples == 12 and v.mats[1].chance == 0.875 and v.mats[1].qty == 4.375)
history.m = {[10940]={1,5}}
history.n = 4
assert(not M.DisenchantValue(4314).samples, "incomplete collector data is ignored")
EZGGCollectedDB = nil
class = 2
assert(M.DisenchantValue(4314).net == math.floor((0.75*133+1.125*879+0.1*365)*0.95+0.5))
class, slot = 4, "INVTYPE_SHIELD"
assert(M.DisenchantValue(4314).mats[1].id == 10940)
for _, c in ipairs({2,4}) do
    class = c
    for _, l in ipairs({5,15,16,20,21,25,26,30,31,35,36,40,41,45,46,50,51,55,56,60,61,75}) do
        level = l
        local chances = 0
        for _,m in ipairs(M.DisenchantValue(4314).mats) do chances = chances + m.chance end
        assert(math.abs(chances - 1) < 0.00001)
    end
end
level = 22
q = 3
assert(M.DisenchantValue(4314).net == 347)
q,level = 4,65
quote(20725,100000)
assert(M.DisenchantValue(4314).net == 142500)
level = 39
assert(not M.DisenchantValue(4314), "unsupported epic level")
q,level = 3,15
assert(not M.DisenchantValue(4314), "no published yield for low-level rares")
q, level = 1, 22
assert(not M.DisenchantValue(4314), "common gear")
q, class = 2, 7
assert(not M.DisenchantValue(4314), "trade goods")
class, slot = 4, "INVTYPE_BODY"
assert(not M.DisenchantValue(4314), "shirts")
class, slot, sub = 2, "INVTYPE_2HWEAPON", 20
assert(not M.DisenchantValue(4314), "fishing poles")
class, slot, sub, bind = 4, "INVTYPE_FINGER", 1, 4
assert(not M.DisenchantValue(4314), "quest items")
bind = 2
assert(M.DisenchantValue(4314), "rings use armor bands")
C_Item.GetItemInfoInstant = function() return 4314,nil,nil,slot,1,class,sub end
C_Item.GetDetailedItemLevelInfo = function(link) assert(link == "item:4314"); return 55 end
assert(M.DisenchantValue(4314,"item:4314").mats[1].id == 11176, "specific item level overrides the base level")
slot = "INVTYPE_SHOULDER"
TooltipDataProcessor = nil
local legacy, shown
GameTooltip = {HookScript=function(_,event,fn) if event=="OnTooltipSetItem" then legacy=fn end end}
for _,f in ipairs(login) do f() end
legacy({GetItem=function() return "Shoulders","item:4314" end,
    AddDoubleLine=function(_,l) if l:find("Disenchant") then shown=true end end})
assert(shown, "legacy item tooltips use the second GetItem return value")
-- Check an exception before any item metadata or AH prices load.
local messages = {}
function FP:Print(s) messages[#messages+1] = s end
shift = false
local blocked = tooltip({id=4396})
assert(blocked:find("Cannot disenchant") and blocked:find("Engineering item") and not blocked:find("Scan AH"))
assert(tooltip({id=274444}):find("PvP insignia"))
assert(not M.DisenchantValue(4396))
shift = true
local gear = "|cff1eff00|Hitem:4314::::::::60:::::|h[Double-Stitched Woolen Shoulders]|h|r"
local material = "|cnIQ1:|Hitem:10940::::::::60:::::|h[Strange Dust]|h|r"
EZGGCollectedDB = {disenchants={[4314]={q=2,l=22,c=4,n=1,m={[10998]={1,2}}}}}
local original = M.DisenchantValue(4314).net
M.DisenchantCommand("block " .. gear)
assert(not M.DisenchantValue(4314) and tooltip():find("/ezgg de reset 4314"))
assert(not tooltip():find("Disenchant %(net%)") and tooltip():find("EZGG Market") and tooltip():find("Horde AH"))
M.DisenchantCommand("gives " .. gear .. " " .. material .. " 2")
local custom = M.DisenchantValue(4314)
assert(custom.custom and custom.net == 253 and #custom.mats == 1 and custom.mats[1].chance == 1)
assert(tooltip():find("Your rule") and tooltip():find("100%%  2 x"))
M.DisenchantCommand("gives 4314 10998 0")
M.DisenchantCommand("gives 4314 4314 1")
M.DisenchantCommand("block 4314oops")
assert(M.DisenchantValue(4314).net == 253, "malformed commands leave saved rules alone")
M.DisenchantCommand("list")
assert(messages[#messages]:find("4314") and messages[#messages]:find("10940"))
M.DisenchantCommand("4314")
assert(messages[#messages]:find("10940"))
M.SetViewNeutral(true)
assert(M.DisenchantValue(4314).net == 340, "personal rules carry between AH views, quotes and cuts stay local")
M.SetViewNeutral(false)
M.DisenchantCommand("reset " .. gear)
assert(M.DisenchantValue(4314).net == original and M.DisenchantValue(4314).samples == 1)
M.DisenchantCommand("normal 4396")
assert(not tooltip({id=4396}):find("Cannot disenchant"))
M.DisenchantCommand("reset 4396")
assert(tooltip({id=4396}):find("Cannot disenchant") and not root.disenchantRules)
print("OK disenchant")
