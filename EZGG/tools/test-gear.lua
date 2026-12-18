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
fails(all:find("9.1%%") and all:find("Gauntlets of Accuracy") and all:find("4.1%% comes from talents"), "summary printed: " .. all)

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

print("OK gear")
