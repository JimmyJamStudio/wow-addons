-- Offline test of Gear.lua (equipped gear and hit, recorded) with stubbed WoW APIs.
--   luajit tools/test-gear.lua addon/EZGG
local dir = (arg[1] or "addon/EZGG"):gsub("[/\\]+$", "") .. "/"
local handlers, printed = {}, {}
local FP = { db = {} }
function FP:On(ev, fn) handlers[ev] = handlers[ev] or {}; table.insert(handlers[ev], fn) end
function FP:Print(m) printed[#printed + 1] = m end
function FP:Schedule(_, _, fn) fn() end
local function fails(c, m) if not c then print("FAIL: " .. m); os.exit(1) end end
function time() return 1797600000 end
function InCombatLockdown() return false end

local GRAY = { r = 0.5, g = 0.5, b = 0.5 }
local GREEN = { r = 0.1, g = 1, b = 0.1 }
-- slot -> item: id, name, tooltip lines { text, color }
local worn = {
    [10] = { 18349, "Gauntlets of Accuracy", { { "Gauntlets of Accuracy" }, { "Equip: Improves your chance to hit by 1%." } } },
    [7]  = { 12963, "Blademaster Leggings", { { "Blademaster Leggings" }, { "Equip: Improves your chance to hit by 1%." },
                                              { "Equip: Improves your chance to get a critical strike by 1%." } } },
    [11] = { 17713, "Blackstone Ring", { { "Blackstone Ring" }, { "Equip: Improves your chance to hit by 1%." } } },
    [5]  = { 50001, "Set Chest", { { "Set Chest" }, { "Set: Improves your chance to hit by 2%.", GREEN },
                                   { "Set: +40 Attack Power.", GRAY } } },
    [8]  = { 50002, "Set Boots", { { "Set Boots" }, { "Set: Improves your chance to hit by 2%.", GREEN } } },
    [13] = { 50003, "Unfinished Set Trinket", { { "Trinket" }, { "Set: Improves your chance to hit by 5%.", GRAY } } },
    [18] = { 50004, "Rated Bow", { { "Rated Bow" }, { "+10 Hit Rating" } } },
}
function GetInventoryItemID(_, slot) return worn[slot] and worn[slot][1] end
function GetItemInfo(id)
    for _, w in pairs(worn) do if w[1] == id then return w[2], "link", 3, 60 end end
end
C_TooltipInfo = { GetInventoryItem = function(_, slot)
    local w = worn[slot]
    if not w then return nil end
    local lines = {}
    for _, l in ipairs(w[3]) do lines[#lines + 1] = { leftText = l[1], leftColor = l[2] or GREEN } end
    return { lines = lines }
end }
function GetHitModifier() return 9.1 end
function GetRangedCritChance() return 14.25 end
function UnitRangedAttackPower() return 1200, 300, 0 end
function UnitStat(_, i) if i == 2 then return 300, 320 end end

assert(loadfile(dir .. "Gear.lua"))("EZGG", FP)
local G = FP.Gear

local rec, complete = G.Record()
fails(complete, "every tooltip read")
fails(rec.slots[10].hit == 1 and rec.slots[7].hit == 1, "gloves and legs give 1% each")
fails(rec.stats.hit == 9.1 and rec.stats.rap == 1500 and rec.stats.agi == 320, "stats recorded")
local h = G.HitSummary(rec)
-- 3 items x 1% + the active set bonus once (2%) = 5%; the gray set bonus doesn't count.
fails(h.total == 5, "hit from gear 5%, got " .. tostring(h.total))
fails(#h.sets == 1, "an active set bonus counted once")
fails(h.rating == 10, "hit rating noted apart")
fails(EZGGAccountDB.items[18349].n == "Gauntlets of Accuracy", "item text kept for the analyzer")
for _, v in pairs(EZGGAccountDB.items) do
    for _, l in ipairs(v.l) do fails(not l:find("Zugzug", 1, true), "no character names") end
end

G.Command()
local all = table.concat(printed, "\n")
fails(all:find("9.1%%") and all:find("Gauntlets of Accuracy") and not all:find("comes from talents"), "summary printed: " .. all)

-- Tooltips not loaded yet: recorded, but incomplete (login retries).
C_TooltipInfo = { GetInventoryItem = function() return nil end }
local _, ok = G.Record()
fails(ok == false, "missing tooltips reported")

-- Checking an item you don't wear, by link.
C_TooltipInfo = { GetItemByID = function(id)
    if id == 252483 then
        return { lines = { { leftText = "Dawn Armor" }, { leftText = "Equip: Improves your chance to get a critical strike by 1%." },
                           { leftText = "Equip: +40 Attack Power." }, { leftText = "Durability 100 / 100" } } }
    end
end }
printed = {}
G.Command("|cffa335ee|Hitem:252483::::::::60:::::|h[Dawn Armor]|h|r")
all = table.concat(printed, "\n")
fails(all:find("Dawn Armor") and all:find("hit .-0%%") and all:find("critical strike") and not all:find("Durability"),
    "item check prints the stat lines: " .. all)

-- A capped Hunter can move one point for free. The next two require a real
-- tradeoff. Replacing the wrist alone breaks the three-piece set bonus.
assert(loadfile(dir .. "HunterGear.lua"))("EZGG", FP)
FP.Talents = { Read = function() return 2, "HUNTER", {{talents={
    {name="Surefooted",rank=3}, {name="Careful Aim",rank=5}
}}} end }
FP.Items = { BagIDs = function() return {0} end }
FP.db.bank = {links={"item:22232"}, at=1000}
date = os.date
function UnitLevel() return 60 end
local gear = {
    [5]={"Chest","Beaststalker Armor (3/8)","Set: +30 Attack Power."},
    [8]={"Feet","Beaststalker Armor (3/8)","Set: +30 Attack Power."},
    [9]={"Wrist","Beaststalker Armor (3/8)","+15 Agility","Enchanted: Agility +7","Set: +30 Attack Power."},
    [6]={"Belt","+24 Agility","+14 Intellect"},
    [13]={"Crit","Equip: Improves your chance to get a critical strike by 1.0%."},
    [14]={"Tooth","+7 Agility"},
    [16]={"Other gear","Equip: Improves your chance to hit by 6.1%."},
    [22232]={"Girdle","+21 Agility","Equip: Improves your chance to hit by 1.0%."},
    [13213]={"Eye","Equip: Improves your chance to hit by 1.0%."},
    [13211]={"Bracers","+7 Agility","Equip: Improves your chance to hit by 1.0%.","(5) Set : +60 Attack Power."},
}
function GetInventoryItemID(_, s) return gear[s] and s end
function GetInventoryItemLink(_, s) return "item:" .. s end
local function tip(id)
    local lines = {}
    for i,t in ipairs(gear[id]) do lines[i] = {leftText=t} end
    return {lines=lines}
end
C_TooltipInfo = {GetInventoryItem=function(_,s) return tip(s) end,
    GetHyperlink=function(link) return tip(tonumber(link:match("%d+"))) end}
C_Container = {GetContainerNumSlots=function() return 2 end,
    GetContainerItemInfo=function(_,i) return {hyperlink=i==1 and "item:13213" or "item:13211"} end}
C_Item = {GetItemInfoInstant=function(link)
    return 1,nil,nil,link=="item:22232" and "INVTYPE_WAIST" or link=="item:13213" and "INVTYPE_TRINKET" or "INVTYPE_WRIST"
end, GetItemInfo=function() return "Gear" end}
printed = {}
G.Command("ranks")
all = table.concat(printed, "\n")
fails(all:find("2/3 · 8.1% hit · +0 ranged AP",1,true), "free point with fractional hit")
fails(all:find("1/3 · 8.1% hit · -14 ranged AP",1,true) and all:find("Tooth -> item:13213 (bags)",1,true), "swap the pet trinket")
fails(all:find("0/3 · 8.1% hit · -34 ranged AP",1,true) and all:find("Belt -> item:22232 (bank)",1,true)
    and not all:find("Wrist ->",1,true), "include Careful Aim and preserve set")
FP.Talents.Read = function() return 2, "HUNTER", {{talents={
    {name="Surefooted",rank=1}, {name="Careful Aim",rank=5}
}}} end
printed = {}
G.Command("plan")
all = table.concat(printed, "\n")
fails(all:find("Current talents · 8.1% hit",1,true) and all:find("Tooth -> item:13213",1,true)
    and not all:find("Surefooted") and all:find("+0.9% net hit",1,true), "plan keeps talents fixed and shows next hit budget")
FP.db.bank = nil
printed = {}
G.Command("ranks")
all = table.concat(printed, "\n")
fails(all:find("0/3 · 8.1% hit · -74 ranged AP",1,true), "without belt lose 30 set AP plus wrist enchant and agility")
-- Base mode removes a weapon hit enchant as well as stats on either side of a swap.
FP.Talents.Read = function() return 2, "HUNTER", {{talents={
    {name="Surefooted",rank=0}, {name="Careful Aim",rank=5}
}}} end
gear[16][3] = "Enchanted: Improves your chance to hit by 1.0%."
gear[13211][5] = "Enchanted: Agility +10"
printed = {}
G.Command("plan base")
all = table.concat(printed, "\n")
fails(all:find("6.1% hit now",1,true) and all:find("8.1% hit · -60 ranged AP",1,true)
    and all:find("Wrist -> item:13211",1,true), "ignore worn and bag enchants while retaining set loss")
-- The two measurements follow the character, including when another alt
-- has the same class. Missing spell APIs must not become fabricated zeros.
local power, rank = 11, 2
FP.Talents.Read = function() return 1, "MAGE", {{talents={{talentID=42,rank=rank}}}} end
function GetInventoryItemLink(_, s) return "|Hitem:"..s..":7|h[Gear]|h" end
function GetSpellBonusDamage(i) if i == 7 then return power end end
local first = {}
FP.db = first
G.Command("sample")
local before = first.gearSamples.latest
fails(before.build == "42=2" and before.slots[6].variant == "item:6:7", "talents and exact item captured")
fails(before.stats.ArcanePower == 11 and before.stats.ArcaneCrit == nil, "missing APIs stay unknown")
FP.db = {}
G.Command("sample")
fails(not FP.db.gearSamples.previous, "second mage has an independent baseline")
FP.db = first
power = 18
G.Command("sample")
fails(first.gearSamples.previous == before and printed[#printed]:find("ArcanePower +7.00",1,true), "compare the same build")
rank = 3
G.Command("sample")
fails(printed[#printed]:find("New baseline",1,true) and first.gearSamples.previous ~= before, "changed talents reset comparison")
local saved = first.gearSamples
InCombatLockdown = function() return true end
G.Command("sample")
fails(first.gearSamples == saved, "combat leaves both samples intact")
-- Other classes are told plainly
do
    local read = FP.Talents.Read
    InCombatLockdown = function() return false end
    FP.Talents.Read = function() return 2, "MAGE", {} end
    printed = {}
    G.Command("plan")
    fails(#printed == 1 and printed[1]:find("every class", 1, true), "not a Hunter: says so and points to /ezgg gear")
    FP.Talents.Read = read
end
-- Logout and /reload: bags, bank, worn links and talents, for comparing sets outside the game
do
    local LOC = { [13967] = "INVTYPE_FEET", [272397] = "INVTYPE_WAIST", [13444] = "", [4500] = "INVTYPE_BAG" }
    local function link(id) return "|cnIQ3:|Hitem:" .. id .. ":904::|h[Item " .. id .. "]|h|r" end
    local bag = { link(13967), link(13444), link(4500) }
    C_Item = { GetItemInfoInstant = function(l) local id = tonumber(l:match("item:(%d+)")) return id, "", "", LOC[id] end }
    C_Container = { GetContainerNumSlots = function(b) return b == 0 and 4 or 0 end,
                    GetContainerItemLink = function(_, s) return bag[s] end }
    C_TooltipInfo = { GetHyperlink = function() return { lines = { { leftText = "+20 Agility" }, { leftText = "|cff00ff00<Made by Some Player>|r" } } } end }
    GetInventoryItemLink = function(_, s) return s == 8 and link(16675) or nil end
    FP.Items = { BagIDs = function() return { 0, 1 } end }
    FP.db.bank = { at = 5, links = { link(272397) } }
    local readable = true
    FP.Talents = { Read = function()
        if not readable then return 0 end
        return 2, "HUNTER", { { talents = { { name = "Deadly Aspects", rank = 5, maxRank = 5 }, { name = "Frenzy", rank = 0 } } } }
    end }
    for _, fn in ipairs(handlers.PLAYER_LOGOUT) do fn() end
    local own = FP.db.ownedGear
    fails(#own.items == 2 and own.items[1].id == 13967 and own.items[1].from == "bags" and own.items[2].from == "bank"
        and own.bankAt == 5, "bag and bank gear only")
    fails(#own.items[1].lines == 1, "the crafter's name isn't saved")
    fails(own.items[1].lines[1] == "+20 Agility" and own.worn[8]:find("16675:904"), "stats and enchants kept")
    fails(#own.talents == 1 and own.talents[1].name == "Deadly Aspects", "picked talents only")
    readable = false
    G.SaveOwned()
    fails(#FP.db.ownedGear.talents == 1, "talents not readable at logout: last ones kept")
    bag, FP.db.bank = {}, nil
    GetInventoryItemLink = function() end
    G.SaveOwned()
    fails(#FP.db.ownedGear.items == 2, "nothing readable: last save kept")
end

print("OK gear")
