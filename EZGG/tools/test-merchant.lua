-- Offline test of Items.lua vendor tiers + Merchant.lua warnings and opt-in Auto-Buy.
--   luajit tools/test-merchant.lua addon/EZGG
local dir = (arg[1] or "addon/EZGG") .. "/"

local function fails(c, m)
    if not c then
        print("FAIL: " .. m)
        os.exit(1)
    end
end

-- Stub WoW globals
local playerLevel = 50
local playerMoney = 500000 -- 50g
local shiftDown = false
local merchantStock = {}   -- { { id, name, price, stackCount, numAvailable, isPurchasable, isUsable } }
local purchases = {}       -- { { index, qty } }

-- Item database for stubbed GetItemInfo / GetItemInfoInstant / GetItemSpell
-- [id] = { name, itemLevel, minLevel, classID, subClassID, spell, maxStack }
local ITEM_DB = {
    [4599] = { "Cured Ham Steak",       45, 35, 0, 5, "Food",  20 },
    [3771] = { "Wild Hog Shank",        35, 25, 0, 5, "Food",  20 },
    [8952] = { "Roasted Quail",         55, 45, 0, 5, "Food",  20 },
    [1708] = { "Sweet Nectar",          35, 25, 0, 5, "Drink", 20 },
    [8766] = { "Morning Glory Dew",     55, 45, 0, 5, "Drink", 20 },
    [8079] = { "Conjured Crystal Water",65, 55, 0, 5, "Drink", 20 },
    [99001]= { "Forever Feast Bread",   60, 50, 0, 5, "Food",  20 },
    [11285]= { "Jagged Arrow",          45, 40, 6, 2, nil,    200 },
    [3030] = { "Razor Arrow",           30, 25, 6, 2, nil,    200 },
    [19001]= { "Hunter Bow",            50, 45, 2, 2, nil,      1 },
}

function UnitLevel(unit) return unit == "player" and playerLevel or 1 end
function UnitGUID() return "Creature-0-1-1-1-12345-0000" end
function UnitName() return "Test Innkeeper" end
function UnitExists() return false end
function UnitFactionGroup() return "Horde" end
function GetMoney() return playerMoney end
function IsShiftKeyDown() return shiftDown end
function GetInventoryItemID(_, slot) if slot == 18 then return 19001 end end
function strsplit(sep, s)
    local out = {}
    for part in string.gmatch(s or "", "([^" .. sep .. "]+)") do out[#out + 1] = part end
    return unpack(out)
end

C_Item = {
    GetItemInfoInstant = function(id)
        local d = ITEM_DB[id]
        if not d then return nil end
        return id, nil, nil, nil, nil, d[4], d[5]
    end,
    GetItemInfo = function(id)
        local d = ITEM_DB[id]
        if not d then return nil end
        return d[1], "|Hitem:" .. id .. "|h[" .. d[1] .. "]|h", 1, d[2], d[3], nil, nil, d[7]
    end,
    GetItemSpell = function(id)
        local d = ITEM_DB[id]
        return d and d[6] or nil
    end,
}
GetItemInfoInstant = C_Item.GetItemInfoInstant
GetItemInfo = C_Item.GetItemInfo
GetItemSpell = C_Item.GetItemSpell

C_MerchantFrame = {
    GetItemInfo = function(index)
        local s = merchantStock[index]
        if not s then return nil end
        return {
            name = s.name, price = s.price, stackCount = s.stackCount or 1,
            numAvailable = s.numAvailable or -1, isPurchasable = true,
            isUsable = s.isUsable ~= false, hasExtendedCost = false,
        }
    end,
}
function GetMerchantNumItems() return #merchantStock end
function GetMerchantItemID(i) return merchantStock[i] and merchantStock[i].id end
function GetMerchantItemMaxStack(i)
    local s = merchantStock[i]
    local d = s and ITEM_DB[s.id]
    return (d and d[7]) or 20
end
function BuyMerchantItem(index, qty)
    purchases[#purchases + 1] = { index = index, qty = qty or 1 }
end
C_Timer = { After = function(_, fn) fn() end }

-- Minimal UI widget stubs so Merchant.lua's panel build() & Update() are exercised too
local createdFrames = {}
local function makeWidget(kind, name)
    local w = { _kind = kind, _name = name, _shown = true, _text = "", _warning = false, _enabled = true }
    function w:SetSize() end
    function w:SetWidth() end
    function w:SetHeight() end
    function w:SetPoint() end
    function w:ClearAllPoints() end
    function w:SetFrameStrata() end
    function w:SetJustifyH() end
    function w:SetWordWrap() end
    function w:SetScript() end
    function w:SetText(t) self._text = t or "" end
    function w:GetText() return self._text end
    function w:SetShown(v) self._shown = v and true or false end
    function w:Show() self._shown = true end
    function w:Hide() self._shown = false end
    function w:IsShown() return self._shown end
    function w:Enable() self._enabled = true end
    function w:Disable() self._enabled = false end
    function w:SetWarning(v) self._warning = v and true or false end
    function w:CreateFontString() return makeWidget("FontString") end
    if name then createdFrames[name] = w end
    return w
end
function CreateFrame(kind, name) return makeWidget(kind, name) end

-- Stub FP namespace
local handlers = {}
local printed = {}
local FP = {
    db = {
        triggers = { vendor = true },
        topUp = 80,
        tracked = {},
        seen = {},
        pet = { name = "Wolf", level = 50, foodTypes = { "Meat" } },
        autoBuy = {
            enabled = false,
            onlyBest = true,
            onlyLow = false,
            cats = { ammo = true, food = true, drink = true, petfood = false },
        },
        cats = {
            food  = { enabled = true, min = 10, target = 20 },
            drink = { enabled = true, min = 10, target = 20 },
            ammo  = { enabled = true, min = 1000, target = 2000 },
        },
    },
    Theme = {
        C = { BG = {}, BORDER_MED = {}, ACCENT = {} },
        Backdrop = function() end,
        Button = function(_, _, _, text) local b = makeWidget("Button"); b:SetText(text); return b end,
    },
    UI = { Update = function() end, HidePickList = function() end },
    Money = function(c) return tostring(c) .. "c" end,
}
function FP:On(ev, fn) handlers[ev] = handlers[ev] or {}; table.insert(handlers[ev], fn); return true end
function FP:Print(m) printed[#printed + 1] = m end
function FP:Schedule(_, _, fn) fn() end
function FP:Refresh() end
local function fire(ev) for _, fn in ipairs(handlers[ev] or {}) do fn(ev) end end

local needs = {}
FP.Restock = {
    VendorNeeds = function() return needs end,
    Shortages = function() return {} end,
    Alert = function() end,
}

assert(loadfile(dir .. "Items.lua"))("EZGG", FP)
assert(loadfile(dir .. "Merchant.lua"))("EZGG", FP)
local I, M = FP.Items, FP.Merchant

-- 1. Baseline expected vendor ranks at level 50
fails(I.ExpectedVendorRank("food", 50) == 45, "lvl 50 food expects 45")
fails(I.ExpectedVendorRank("drink", 50) == 45, "lvl 50 drink expects 45")
fails(I.ExpectedVendorRank("ammo", 50) == 40, "lvl 50 ammo expects 40")
fails(I.ExpectedVendorRank("petfood", 50) == 45, "lvl 50 petfood expects ilvl 45")
fails(I.ExpectedVendorRank("food", 30) == 25, "lvl 30 food expects 25")
fails(I.ExpectedVendorRank("food", 4) == 0, "lvl 4 food expects 0")
fails(I.RankLabel("food", 0) == "lvl 1", "rank 0 displays as lvl 1")
fails(I.RankLabel("petfood", 45) == "ilvl 45", "petfood displays as ilvl")

-- Level 60 pet expects ilvl 55
FP.db.pet.level = 60
fails(I.ExpectedVendorRank("petfood", 60) == 55, "lvl 60 petfood expects ilvl 55")
FP.db.pet.level = 50

-- 2. Conjured water seen in bags (not vendor) must NOT inflate expected vendor drink rank
I.Remember("drink", 8079, I.Classify(8079), false)
fails(I.ExpectedVendorRank("drink", 50) == 45, "bag-only mage water does not inflate vendor tier")

-- 3. Low-level vendor at player level 50: lvl 25 food/drink flagged belowBest, lvl 40 arrows OK
merchantStock = {
    { id = 3771, name = "Wild Hog Shank", price = 500, stackCount = 5 },
    { id = 1708, name = "Sweet Nectar",   price = 500, stackCount = 5 },
    { id = 11285, name = "Jagged Arrow",  price = 200, stackCount = 200 },
}
needs = {
    { key = "food",  label = "Food",   count = 5,   min = 10, target = 20,   low = true,  cfg = FP.db.cats.food },
    { key = "drink", label = "Drink",  count = 5,   min = 10, target = 20,   low = true,  cfg = FP.db.cats.drink },
    { key = "ammo",  label = "Arrows", count = 800, min = 1000, target = 2000, low = true, cfg = FP.db.cats.ammo },
}
local offers = M.Offers()
fails(#offers == 3, "3 offers returned")
local byKey = {}
for _, o in ipairs(offers) do byKey[o.row.key] = o end
fails(byKey.food.belowBest == true and byKey.food.rank == 25 and byKey.food.expectedRank == 45, "lvl 25 food flagged belowBest")
fails(byKey.drink.belowBest == true and byKey.drink.rank == 25 and byKey.drink.expectedRank == 45, "lvl 25 drink flagged belowBest")
fails(byKey.ammo.belowBest == false and byKey.ammo.rank == 40 and byKey.ammo.expectedRank == 40, "lvl 40 arrows are max tier")

-- 4. Auto-buy OFF by default -> buys nothing on MERCHANT_SHOW
purchases = {}
fire("MERCHANT_SHOW")
fails(#purchases == 0, "auto-buy disabled buys nothing")
fire("MERCHANT_CLOSED")

-- 5. Auto-buy ON with onlyBest = true -> buys lvl 40 arrows, skips lvl 25 food & drink
FP.db.autoBuy.enabled = true
FP.db.autoBuy.onlyBest = true
purchases, printed = {}, {}
fire("MERCHANT_SHOW")
fails(#purchases == 6, "bought 6 lots of 200 arrows = 1200 (got " .. #purchases .. ")")
for _, p in ipairs(purchases) do fails(p.index == 3, "only bought arrows, not low-tier food/drink") end
local sawBought, sawSkipped = false, false
for _, msg in ipairs(printed) do
    if msg:find("Auto%-buy requested 1200 Jagged Arrow") then sawBought = true end
    if msg:find("Skipped auto%-buy:") and msg:find("Food") and msg:find("Drink") then sawSkipped = true end
end
fails(sawBought, "printed auto-bought summary")
fails(sawSkipped, "printed skipped low-tier notice")
-- MERCHANT_UPDATE must not re-buy
fire("MERCHANT_UPDATE")
fails(#purchases == 6, "MERCHANT_UPDATE does not double-buy")
fire("MERCHANT_CLOSED")

-- 6. Shift held skips auto-buy
shiftDown = true
purchases, printed = {}, {}
local schedule, delayed = FP.Schedule
function FP:Schedule(_, _, fn) delayed = fn end
fire("MERCHANT_SHOW")
shiftDown = false
FP.Schedule = schedule
delayed()
fails(#purchases == 0, "Shift at open skips auto-buy even when released before stock loads")
shiftDown = false
fire("MERCHANT_CLOSED")

-- 7. Explicit user pick: respected even if below max tier, skipped if vendor lacks pick
FP.db.cats.food.prefer = 3771 -- explicitly picked Wild Hog Shank
local o2 = M.Offers()
local foodO
for _, o in ipairs(o2) do if o.row.key == "food" then foodO = o end end
fails(foodO.picked == true and foodO.belowBest == false and foodO.pickedBelowBest == true, "explicit pick clears belowBest and sets pickedBelowBest")
fails(M.CanAutoBuy(foodO) == true, "auto-buy honors explicit pick")

FP.db.cats.food.prefer = 8952 -- picked Roasted Quail (not sold by this vendor)
local o3 = M.Offers()
for _, o in ipairs(o3) do if o.row.key == "food" then foodO = o end end
fails(foodO.pickMissing == true, "pickMissing set when vendor lacks pick")
local okPick, whyPick = M.CanAutoBuy(foodO)
fails(okPick == false and whyPick == "pick-missing", "onlyBest skips when pick is missing")
FP.db.cats.food.prefer = nil

-- 8. onlyLow = true skips top-up offers where row.low is false
FP.db.autoBuy.onlyLow = true
needs[3].low = false
local o4 = M.Offers()
local ammoO
for _, o in ipairs(o4) do if o.row.key == "ammo" then ammoO = o end end
local okLow, whyLow = M.CanAutoBuy(ammoO)
fails(okLow == false and whyLow == "not-low", "onlyLow skips non-low top-up")
FP.db.autoBuy.onlyLow = false
needs[3].low = true

-- 9. onlyBest = false allows auto-buying low-tier food/drink
FP.db.autoBuy.onlyBest = false
local o5 = M.Offers()
for _, o in ipairs(o5) do
    fails(M.CanAutoBuy(o) == true, "onlyBest=false allows " .. o.row.key)
end
FP.db.autoBuy.onlyBest = true

-- 10. Unlimited higher-tier Forever vendor item automatically teaches higher tier
merchantStock = {
    { id = 99001, name = "Forever Feast Bread", price = 1000, stackCount = 5, numAvailable = -1 },
}
M.Stock()
fails(I.ExpectedVendorRank("food", 50) == 50, "unlimited lvl 50 vendor food raises expected tier to 50")

-- 11. Buff food (e.g. Tender Wolf Steak) & custom Forever foods count as food; booze does not!
ITEM_DB[18045] = { "Tender Wolf Steak",     50, 40, 0, 5, "Well Fed", 20 }
ITEM_DB[99002] = { "Forever Spiced Essence", 60, 55, 0, 5, "Custom Buff", 20 }
ITEM_DB[21151] = { "Rumsey Rum Black Label", 1,  0, 0, 5, "Rumsey Rum Black Label", 20 }
_G.C_TooltipInfo = {
    GetItemByID = function(id)
        if id == 99002 then
            return { lines = { { leftText = "Use: Restores 2148 health over 30 sec. Must remain seated while eating." } } }
        elseif id == 21151 then
            return { lines = { { leftText = "Use: Increases Stamina by 15 for 15 min. Strong alcohol." } } }
        end
        return nil
    end,
}
local cSteak = I.Classify(18045)
fails(cSteak and cSteak.cats.food == true, "Tender Wolf Steak (Well Fed) must count as food")
local cCustom = I.Classify(99002)
fails(cCustom and cCustom.cats.food == true, "Custom Forever food detected via C_TooltipInfo must count as food")
local cRum = I.Classify(21151)
fails(cRum and not cRum.cats.food and not cRum.cats.drink, "Alcohol (Rumsey Rum) must NOT falsely count as food or drink")

FP.db.autoBuy.onlyLow, FP.db.autoBuy.onlyBest = false, false
FP.db.autoBuy.cats.food, FP.db.autoBuy.cats.drink = true, true
playerMoney, purchases = 250, {}
local function offer(id, key, n)
    return { id=id, index=id, row={key=key}, info={price=10,name=key}, buys=n, per=1 }
end
local bought = M.AutoBuy({offer(1,"food",10), offer(1,"food",20), offer(2,"drink",20)})
fails(#bought == 2 and bought[1].qty == 20 and bought[2].qty == 5, "Shared targets and one wallet")
-- Carried bags include the reagent bag even when the client leaves NUM_TOTAL_EQUIPPED_BAG_SLOTS unset.
do
    local realEnum, realTotal, realNum = _G.Enum, _G.NUM_TOTAL_EQUIPPED_BAG_SLOTS, _G.NUM_BAG_SLOTS
    _G.Enum = { BagIndex = { ReagentBag = 5 } }
    _G.NUM_TOTAL_EQUIPPED_BAG_SLOTS, _G.NUM_BAG_SLOTS = nil, 4
    local ids = FP.Items.BagIDs()
    assert(#ids == 6 and ids[1] == 0 and ids[5] == 4 and ids[6] == 5, "BagIDs adds the reagent bag (5) after bags 0-4")
    _G.NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5
    ids = FP.Items.BagIDs()
    assert(#ids == 6 and ids[6] == 5, "BagIDs doesn't list the reagent bag twice")
    _G.Enum, _G.NUM_TOTAL_EQUIPPED_BAG_SLOTS, _G.NUM_BAG_SLOTS = realEnum, realTotal, realNum
end

-- Lures: the strongest one your Fishing skill can use, not the cheapest; or your pick
do
    local skill = 300
    FP.Fishing = { Skill = function() return skill end, LURES = {
        { id = 6533, bonus = 100, req = 100, name = "Aquadynamic Fish Attractor" },
        { id = 6532, bonus = 75, req = 100, name = "Bright Baubles" },
        { id = 6530, bonus = 50, req = 50, name = "Nightcrawlers" },
        { id = 6529, bonus = 25, req = 0, name = "Shiny Bauble" } } }
    for _, l in ipairs(FP.Fishing.LURES) do ITEM_DB[l.id] = { l.name, 10, 0, 0, 8, "Lure", 20 } end
    FP.db.cats.lure = { enabled = true, min = 3, target = 10 }
    FP.Restock.VendorNeeds = function()
        return { { key = "lure", label = "Fishing lures", count = 6, target = 10, cfg = FP.db.cats.lure } }
    end
    playerMoney = 500000
    merchantStock = {
        { id = 6530, name = "Nightcrawlers", price = 100 },
        { id = 6532, name = "Bright Baubles", price = 250 },
        { id = 6529, name = "Shiny Bauble", price = 50 },
        { id = 6533, name = "Aquadynamic Fish Attractor", price = 203, numAvailable = 1 },
    }
    local function pick() local o = M.Offers()[1]; return o and o.id, o end
    local id, o = pick()
    fails(id == 6532 and o.buys == 4, "skill 300: 4 Bright Baubles, got " .. tostring(id))
    merchantStock[4].numAvailable = 5
    fails(pick() == 6533, "enough Attractors in stock: the strongest one")
    merchantStock[4].numAvailable = 1
    skill = 60
    fails(pick() == 6530, "skill 60: Nightcrawlers")
    skill = 1
    fails(pick() == 6529, "skill 1: Shiny Bauble")
    skill = nil
    fails(pick() == 6532, "skill unknown: goes by what the vendor says you can use")
    skill = 300
    FP.db.cats.lure.prefer = 6530
    id, o = pick()
    fails(id == 6530 and o.picked, "your pick wins")
    fails(FP.db.seen.lure[6532].l == 75, "vendor lures are remembered with their bonus")
    FP.db.cats.lure.prefer = nil
    merchantStock = { merchantStock[4] }
    id, o = pick()
    fails(id == 6533 and o.buys == 1, "only a limited one here: still offered")
end

print("OK: merchant tier warnings & auto-buy tests passed")
