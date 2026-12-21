-- EZGG: restock status, reminders and their triggers
local _, FP = ...
local R = {}
FP.Restock = R

local HEARTHSTONE = 8690
local ALERT_COOLDOWN = 120   -- seconds between repeats of the same reminder
local FOOD_LAG = 15          -- warn when your best food is this many levels behind you

R.counts, R.items = {}, {}
local lastAlert = {}
local wasLow = {}
local wasResting
local bankOpen = false

---------------------------------------------------------------------------
-- Status
---------------------------------------------------------------------------
-- One row per enabled category or tracked item:
-- { key, label, short, count, min, target, bank, low, out }
function R.Rows(includeDisabled)
    local rows = {}
    local bank = FP.db.bank and FP.db.bank.counts or {}
    local function add(key, label, short, cfg)
        if not cfg or (not cfg.enabled and not includeDisabled) then return end
        local count = R.counts[key] or 0
        local target, auto = cfg.target or 0, false
        if key == "ammo" and cfg.fillQuiver ~= false then
            local cap = FP.Items.AmmoCapacity(R.items.ammo)
            if cap then target, auto = cap, true end
        end
        rows[#rows + 1] = {
            key = key, label = label, short = short, cfg = cfg, autoTarget = auto,
            count = count, min = cfg.min or 0, target = math.max(target, cfg.min or 0),
            bank = bank[key] or 0,
            low = cfg.enabled and count < (cfg.min or 0),
            out = cfg.enabled and count <= (cfg.min or 0) / 4,
        }
    end
    for _, cat in ipairs(FP.CATEGORIES) do
        local label, short = cat.label, cat.short
        if cat.key == "ammo" then label = FP.Items.AmmoLabel(); short = label end
        if cat.key == "petfood" and FP.db.pet and FP.db.pet.name then
            label = "Pet food (" .. FP.db.pet.name .. ")"
        end
        add(cat.key, label, short, FP.db.cats[cat.key])
    end
    local ids = {}
    for id in pairs(FP.db.tracked) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local name = FP.Items.Name(id)
        add("item:" .. id, name, name, FP.db.tracked[id])
    end
    return rows
end

function R.Shortages()
    local out = {}
    for _, row in ipairs(R.Rows()) do
        if row.low then out[#out + 1] = row end
    end
    return out
end

-- What a vendor should offer: anything below "keep at least", plus anything
-- below the top-up percentage of "restock to" (so you can top up while you're
-- at a vendor anyway, without being nagged about it elsewhere).
function R.VendorNeeds()
    local out = {}
    local pct = (FP.db.topUp or 80) / 100
    for _, row in ipairs(R.Rows()) do
        if row.low or row.count < math.floor(row.target * pct) then out[#out + 1] = row end
    end
    return out
end

local function listText(rows)
    local parts = {}
    for _, row in ipairs(rows) do
        parts[#parts + 1] = string.format("%s %d/%d", row.label, row.count, row.target)
    end
    return table.concat(parts, ", ")
end

local function bankText(rows)
    local parts = {}
    for _, row in ipairs(rows) do
        if row.bank > 0 then parts[#parts + 1] = string.format("%d %s", row.bank, row.label:lower()) end
    end
    if #parts == 0 then return nil end
    return "Your bank has " .. table.concat(parts, ", ") .. "."
end

-- Warn when carried food or drink is behind the highest vendor tier for your
-- level (e.g., level 45 is the top vendor tier at 60, so don't nag at 60).
function R.LevelNotes()
    local level = UnitLevel("player")
    if level < 20 then return {} end
    local behind = {}
    for _, key in ipairs({ "food", "drink" }) do
        local cfg = FP.db.cats[key]
        -- No nagging when you picked a specific item to buy.
        if cfg and cfg.enabled and not cfg.prefer and (R.counts[key] or 0) > 0 then
            local best = FP.Items.BestMinLevel(R.items[key])
            local expected = FP.Items.ExpectedVendorRank and FP.Items.ExpectedVendorRank(key, level)
            if best and level - best >= FOOD_LAG and (not expected or best < expected) then
                behind[#behind + 1] = { key = key, best = math.max(best, 1), expected = expected }
            end
        end
    end
    if #behind == 0 then return {} end
    local function tierNote(exp)
        return exp and string.format(" (level %d is available)", exp)
            or string.format("; you're %d", level)
    end
    if #behind == 2 and behind[1].expected == behind[2].expected then
        local a, b = behind[1], behind[2]
        if a.best == b.best then
            return { string.format("Your best %s and %s are for level %d%s. Time for an upgrade.",
                a.key, b.key, a.best, tierNote(a.expected)) }
        end
        return { string.format("Your best %s is for level %d and %s is for level %d%s. Time for an upgrade.",
            a.key, a.best, b.key, b.best, tierNote(a.expected)) }
    end
    local notes = {}
    for _, item in ipairs(behind) do
        notes[#notes + 1] = string.format("Your best %s is for level %d%s. Time for an upgrade.",
            item.key, item.best, tierNote(item.expected))
    end
    return notes
end

---------------------------------------------------------------------------
-- Alerts
---------------------------------------------------------------------------
function R.Alert(kind, chatText, screenText, loud)
    local now = GetTime()
    if lastAlert[kind] and now - lastAlert[kind] < ALERT_COOLDOWN then return end
    lastAlert[kind] = now
    FP:Print(chatText)
    if FP.db.screenAlert and screenText then
        if FP.ScreenAlert then
            FP.ScreenAlert(screenText, nil, "restock")
        elseif RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo then
            RaidNotice_AddMessage(RaidWarningFrame, screenText, ChatTypeInfo["RAID_WARNING"])
        end
    end
    if loud and FP.db.sound and SOUNDKIT and SOUNDKIT.RAID_WARNING
        and (not FP.AlertSoundAllowed or FP.AlertSoundAllowed("restock")) then
        PlaySound(SOUNDKIT.RAID_WARNING)
    end
end

local function shortScreenText(rows)
    local parts = {}
    for _, row in ipairs(rows) do parts[#parts + 1] = string.format("%s %d/%d", row.short, row.count, row.target) end
    return "Restock: " .. table.concat(parts, " · ")
end

-- Could you fix this shortage in the town you're in? A vendor here sells it,
-- or the bank has some. Tracked items and lures we can't look up, so yes.
function R.CanGetHere(row)
    if row.bank > 0 or not FP.Items.PICKABLE[row.key] then return true end
    return FP.Merchant and FP.Merchant.SellersText and FP.Merchant.SellersText(row.key) ~= nil
end

function R.CityReminder()
    if not FP.db.triggers.city then return end
    local short = R.Shortages()
    local notes = R.LevelNotes()
    if #short == 0 and #notes == 0 then return end
    local text
    -- Only pop up on screen for things you can actually get here: a vendor in
    -- this zone sells it, or your bank has it. The rest is a chat note.
    local here = {}
    if #short > 0 then
        local parts = {}
        for _, row in ipairs(short) do
            local where = FP.Merchant and FP.Merchant.SellersText and FP.Merchant.SellersText(row.key)
            local s = string.format("%s %d/%d", row.label, row.count, row.target)
            if where then
                s = s .. " (" .. where .. ")"
                here[#here + 1] = row
            elseif R.CanGetHere(row) then
                here[#here + 1] = row
            else
                s = s .. " (no seller known here)"
            end
            parts[#parts + 1] = s
        end
        text = "You're in town. Restock: " .. table.concat(parts, ", ") .. "."
        local b = bankText(short)
        if b then text = text .. " " .. b end
    else
        text = "You're in town."
    end
    if #notes > 0 then text = text .. " " .. table.concat(notes, " ") end
    R.Alert("city", text, #here > 0 and shortScreenText(here) or nil, false)
end

function R.LeavingWarning(how)
    if not FP.db.triggers.leaving then return end
    local short = R.Shortages()
    if #short == 0 then return end
    local here = {}
    for _, row in ipairs(short) do
        if R.CanGetHere(row) then here[#here + 1] = row end
    end
    if #here > 0 then
        R.Alert("leaving", how .. " while short on " .. listText(short) .. ".", "Still short! " .. shortScreenText(here), true)
    else
        -- Nothing here could have fixed it: a quiet note, no horn.
        R.Alert("leaving", how .. " while short on " .. listText(short) .. ". No vendor here sells it that I know of.", nil, false)
    end
end

-- A category just crossed below its minimum.
local function checkLow()
    for _, row in ipairs(R.Rows()) do
        local before = wasLow[row.key]
        wasLow[row.key] = row.low
        if row.low and before == false and FP.db.triggers.low then
            local detail = row.target > row.min
                and string.format("%d/%d, min %d", row.count, row.target, row.min)
                or string.format("%d/%d", row.count, row.target)
            R.Alert("low:" .. row.key,
                string.format("Running low on %s (%s).", row.label:lower(), detail),
                string.format("Low: %s %d/%d", row.short, row.count, row.target), false)
        end
    end
end

---------------------------------------------------------------------------
-- Bank
---------------------------------------------------------------------------
local function scanBank()
    local counts, items = FP.Items.Count(FP.Items.BankBagIDs())
    local any = false
    for _ in pairs(counts) do any = true; break end
    -- An empty result while the bank "looks open" usually means it hadn't
    -- loaded yet; keep the old snapshot rather than wiping it.
    local slots = 0
    for _, bag in ipairs(FP.Items.BankBagIDs()) do
        slots = slots + ((C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerNumSlots(bag)) or 0)
    end
    if slots == 0 and not any then return false end
    -- Preserve per-copy enchant and suffix data alongside the ID totals.
    local links = {}
    local all = FP.Items.CountAll(FP.Items.BankBagIDs(), links)
    FP.db.bank = { at = time(), counts = counts, items = items, all = all, links = links }
    return true
end

local function bankReminder()
    if not (FP.db.triggers.bank and FP.db.bank) then return end
    local short = R.Shortages()
    local parts = {}
    for _, row in ipairs(short) do
        local have = FP.db.bank.items[row.key]
        if have then
            local names = {}
            for id, n in pairs(have) do names[#names + 1] = string.format("%s x%d", FP.Items.Name(id), n) end
            table.sort(names)
            parts[#parts + 1] = row.label .. ": " .. table.concat(names, ", ")
        end
    end
    if #parts > 0 then
        R.Alert("bank", "Your bank has what your bags are missing. " .. table.concat(parts, "; ") .. ".", nil, false)
    end
end

local function onBankOpened()
    bankOpen = true
    FP:Schedule("bank", 0.5, function()
        if scanBank() then
            bankReminder()
            FP:Refresh()
        end
    end)
end

local function onBankClosed()
    -- Last look before it closes, so items taken out aren't counted twice.
    if bankOpen and scanBank() then FP:Refresh() end
    bankOpen = false
end

local BANKER = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.Banker or 8
FP:On("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(_, kind) if kind == BANKER then onBankOpened() end end)
FP:On("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(_, kind) if kind == BANKER then onBankClosed() end end)
FP:On("BANKFRAME_OPENED", onBankOpened)
FP:On("BANKFRAME_CLOSED", onBankClosed)
-- Forever's bank is tabs (bags 6-14), which report changes as bag updates.
local function rescanBank() if bankOpen then FP:Schedule("bank", 0.5, function() scanBank(); FP:Refresh() end) end end
FP:On("PLAYERBANKSLOTS_CHANGED", rescanBank)
FP:On("BAG_UPDATE_DELAYED", rescanBank)

---------------------------------------------------------------------------
-- Pet happiness: 1 unhappy, 2 content, 3 happy
---------------------------------------------------------------------------
local lastHappiness
local petDied = false
local HAPPINESS = { "unhappy", "content", "happy" }

local function petAlert(happiness, loud)
    if not FP.db.triggers.pet then return end
    local name = UnitName("pet") or "Your pet"
    local food = (R.counts.petfood or 0) > 0 and "" or " You have no pet food in your bags."
    R.Alert("pet", string.format("%s is %s now. Feed them to keep the damage bonus.%s", name, HAPPINESS[happiness] or "less happy", food),
        string.format("Feed %s", name), loud)
end

local function checkPet()
    if not (UnitExists("pet") and C_PetInfo and C_PetInfo.GetPetHappiness) then lastHappiness = nil; return end
    -- Dying costs happiness, but you can't feed a dead pet (or one while
    -- you're dead). Wait until it's revived and you're both alive.
    if UnitIsDeadOrGhost("pet") or UnitIsDeadOrGhost("player") then
        if UnitIsDeadOrGhost("pet") then petDied = true end
        lastHappiness = nil
        return
    end
    local ok, happiness = pcall(C_PetInfo.GetPetHappiness)
    if not ok or type(happiness) ~= "number" then return end
    if petDied then
        -- Just revived: one quiet reminder if it needs food.
        petDied = false
        if happiness < 3 then petAlert(happiness, false) end
    elseif lastHappiness and happiness < lastHappiness and happiness < 3 then
        petAlert(happiness, happiness == 1)
    end
    lastHappiness = happiness
end

---------------------------------------------------------------------------
-- Refresh: recount bags and update every view
---------------------------------------------------------------------------
function FP:Refresh()
    if not FP.db then return end
    if not FP.db.pet or UnitExists("pet") then FP.Items.UpdatePet() end
    R.counts, R.items = FP.Items.Count(FP.Items.BagIDs())
    checkLow()
    if FP.UI then FP.UI.Update() end
    if FP.Merchant then FP.Merchant.Update() end
    if FP.Goals then FP:Schedule("goals", 0.3, FP.Goals.Update) end
end

local function refreshSoon()
    FP:Schedule("refresh", 0.3, function() FP:Refresh() end)
end

-- Resting in a town or inn, as opposed to at a campfire or sleeping bag.
local townRest = false

local function isTown()
    local t = FP.Merchant and FP.Merchant.InTown and FP.Merchant.InTown()
    if t == nil then return true end   -- can't tell (no QuestieDB, scan not done): assume town
    return t
end

-- Just started resting: town reminder, unless it's a campfire.
local function arrived()
    if not IsResting() then return end
    townRest = isTown()
    if townRest then
        FP:Refresh()
        R.CityReminder()
    end
end

function FP:OnLogin()
    wasResting = IsResting()
    FP:Refresh()
    -- Learn where the inns are (background, a few seconds).
    if FP.Merchant and FP.Merchant.ScanInns then FP.Merchant.ScanInns() end
    -- The pet usually appears a moment after login.
    C_Timer.After(3, function() FP:Refresh() end)
    -- Logging in at an inn or in a city counts as arriving in town.
    if wasResting then FP:Schedule("city", 6, arrived) end
    checkPet()
end

FP:On("BAG_UPDATE_DELAYED", function()
    refreshSoon()
    if bankOpen then FP:Schedule("bank", 0.5, function() scanBank(); FP:Refresh() end) end
end)
FP:On("PLAYER_EQUIPMENT_CHANGED", refreshSoon)
FP:On("PLAYER_LEVEL_UP", refreshSoon)
FP:On("GET_ITEM_INFO_RECEIVED", function()
    if FP.Items.missing then refreshSoon() end
end)
FP:On("UNIT_PET", function(_, unit)
    if unit ~= "player" then return end
    FP.Items.UpdatePet()
    lastHappiness = nil
    refreshSoon()
    FP:Schedule("pet", 1, checkPet)
end)
FP:On("UNIT_HAPPINESS", function() FP:Schedule("pet", 0.5, checkPet) end)
FP:On("UNIT_HEALTH", function()
    if UnitIsDeadOrGhost("pet") then petDied = true; lastHappiness = nil end
end, "pet")
FP:On("PET_UI_UPDATE", function() FP:Schedule("pet", 0.5, checkPet) end)

FP:On("PLAYER_UPDATE_RESTING", function()
    local now = IsResting()
    if now and not wasResting then
        townRest = false
        FP:Schedule("city", 2, arrived)
    elseif wasResting and not now then
        if townRest then R.LeavingWarning("Leaving town") end
        townRest = false
    end
    wasResting = now
end)

FP:On("UNIT_SPELLCAST_START", function(_, unit, _, spellID)
    if spellID == HEARTHSTONE and IsResting() and townRest then R.LeavingWarning("Hearthing out") end
end, "player")

---------------------------------------------------------------------------
-- /ezgg status
---------------------------------------------------------------------------
function R.PrintStatus()
    FP:Refresh()
    FP:Print("Restock status (bags, plus bank from your last visit):")
    for _, row in ipairs(R.Rows(true)) do
        local color = not row.cfg.enabled and "|cff808080" or (row.out and "|cffff4040") or (row.low and "|cffffd200") or "|cffffffff"
        local bank = row.bank > 0 and string.format(" (+%d in bank)", row.bank) or ""
        local state = row.cfg.enabled and string.format("keep %d, restock to %d%s", row.min, row.target,
            row.autoTarget and " (full quiver)" or "") or "off"
        DEFAULT_CHAT_FRAME:AddMessage(string.format("  %s%s: %d%s|r  [%s]", color, row.label, row.count, bank, state))
    end
    for _, note in ipairs(R.LevelNotes()) do DEFAULT_CHAT_FRAME:AddMessage("  " .. note) end
    local ammo = FP.db.cats.ammo
    if ammo and ammo.enabled and ammo.fillQuiver ~= false and not FP.Items.AmmoCapacity(R.items.ammo) then
        DEFAULT_CHAT_FRAME:AddMessage("  Arrows: no quiver detected, so the restock target is your own number. /ezgg debug quiver shows what each bag slot holds.")
    end
    if FP.db.cats.petfood and FP.db.cats.petfood.enabled then
        local pet = FP.db.pet
        local set = FP.Items.PetFoodSet()
        local n = 0
        for _ in pairs(set or {}) do n = n + 1 end
        if not pet then
            DEFAULT_CHAT_FRAME:AddMessage("  Pet food: no pet seen yet. Summon your pet once.")
        elseif not set then
            DEFAULT_CHAT_FRAME:AddMessage(string.format("  Pet food: %s eats %s, but QuestieDB's pet food table isn't available.",
                pet.name or "your pet", table.concat(pet.foodTypes, ", ")))
        else
            DEFAULT_CHAT_FRAME:AddMessage(string.format("  Pet food: %s eats %s (%d known foods).",
                pet.name or "your pet", table.concat(pet.foodTypes, ", "), n))
        end
    end
end
