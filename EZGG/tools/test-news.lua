-- Offline test for News.lua: when the "What's new" card shows and which entries it lists.
-- Usage: luajit tools/test-news.lua addon/EZGG
local dir = arg[1] or "addon/EZGG"
local failures = 0
local function fails(cond, msg)
    if not cond then
        failures = failures + 1
        print("FAIL: " .. msg)
    end
end

local handlers = {}
local FP = { db = {} }
function FP:On(ev, fn) handlers[ev] = handlers[ev] or {}; table.insert(handlers[ev], fn) end
local function fire(ev, ...) for _, fn in ipairs(handlers[ev] or {}) do fn(ev, ...) end end

assert(loadfile(dir .. "/News.lua"))("EZGG", FP)
local N = FP.News
local update = N.Pending("0.3.45", "0.3.46")
fails(#update == 1 and update[1].version == "0.3.46" and #update[1].items == 4,
    "the 0.3.46 upgrade shows one four-item card")
update = N.Pending("0.3.46", "0.3.47")
fails(#update == 1 and update[1].version == "0.3.47" and #update[1].items == 3,
    "the 0.3.47 upgrade shows one three-item card")
update = N.Pending("0.3.47", "0.3.48")
fails(#update == 1 and update[1].version == "0.3.48" and #update[1].items == 3,
    "the 0.3.48 upgrade shows one three-item card")
update = N.Pending("0.3.49", "0.3.50")
fails(#update == 1 and update[1].version == "0.3.50" and #update[1].items == 3,
    "the 0.3.50 upgrade shows one three-item card")
update = N.Pending("0.3.50", "0.3.51")
fails(#update == 1 and update[1].version == "0.3.51" and #update[1].items == 3,
    "the 0.3.51 upgrade shows one three-item card")
update = N.Pending("0.3.51", "0.3.52")
fails(#update == 1 and update[1].version == "0.3.52" and #update[1].items == 4,
    "the 0.3.52 upgrade shows one four-item card")
update = N.Pending("0.3.52", "0.3.53")
fails(#update == 1 and update[1].version == "0.3.53" and #update[1].items == 4,
    "the 0.3.53 upgrade shows one four-item card")
update = N.Pending("0.3.53", "0.3.54")
fails(#update == 1 and update[1].version == "0.3.54" and #update[1].items == 3,
    "the 0.3.54 upgrade shows one three-item card")
local shown
N.ENTRIES = {
    { version = "0.3.47", items = { { "C", "c" } } },
    { version = "0.3.46", items = { { "B", "b" } } },
    { version = "0.3.45", items = { { "A", "a" } } },
}

-- Version order
fails(N.Newer("0.3.45", "0.3.44"), "0.3.45 is newer than 0.3.44")
fails(N.Newer("0.4.0", "0.3.99"), "0.4.0 is newer than 0.3.99")
fails(N.Newer("0.3.10", "0.3.9"), "0.3.10 is newer than 0.3.9 (numbers, not text)")
fails(not N.Newer("0.3.45", "0.3.45"), "same version is not newer")

-- Pending: newer than seen, not newer than the running version
local p = N.Pending("0.3.45", "0.3.46")
fails(#p == 1 and p[1].version == "0.3.46", "only the card between seen and running")
p = N.Pending("0.3.40", "0.3.47")
fails(#p == 3 and p[1].version == "0.3.47", "newest first after skipping updates")
fails(#N.Pending("0.3.47", "0.3.47") == 0, "nothing new when already seen")

-- Where to start
fails(N.StartingPoint(nil, nil, false, "0.3.47") == nil, "fresh install shows nothing")
fails(N.StartingPoint(nil, "0.3.44", false, "0.3.47") == "0.3.44", "update on this character starts from its old version")
fails(N.StartingPoint(nil, nil, true, "0.3.47") == "0.0.0", "new character on an account that used EZGG still sees the news")
fails(N.StartingPoint("0.3.46", "0.3.40", true, "0.3.47") == "0.3.46", "account-wide seen version wins")

-- Login flow. In combat the card waits in N.waiting instead of drawing, so no UI is needed.
EZGGAccountDB = nil
FP.db = { lastVersion = "0.3.45" }
FP.VERSION = "0.3.47"
fire("ADDON_LOADED", "EZGG")
InCombatLockdown = function() return true end
N.Show()
fails(N.waiting and #N.waiting == 2 and N.waiting[1].version == "0.3.47", "updating from 0.3.45 queues 0.3.46 and 0.3.47 until combat ends")
fails(EZGGAccountDB.newsSeen == "0.3.47", "marked as seen for the whole account")
N.waiting = nil
N.Show()
fails(N.waiting == nil, "not shown again on the next login")

-- Fresh install
EZGGAccountDB, EZGGMarketDB, EZGGLedgerDB = nil, nil, nil
FP.db = {}
fire("ADDON_LOADED", "EZGG")
N.Show()
fails(N.waiting == nil and EZGGAccountDB.newsSeen == "0.3.47", "fresh install: nothing shown, current version marked seen")

if failures > 0 then
    print(failures .. " failed")
    os.exit(1)
end
print("OK news")
