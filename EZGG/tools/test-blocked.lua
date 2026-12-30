-- Offline test of Blocked.lua (notice when the game blocks an action and blames EZGG).
--   luajit tools/test-blocked.lua addon/EZGG
local dir = (arg[1] or "addon/EZGG") .. "/"
local function fails(c, m) if not c then print("FAIL: " .. m); os.exit(1) end end

local handlers, printed = {}, {}
local FP = { db = {}, VERSION = "9.9.9" }
function FP:Print(m) printed[#printed + 1] = m end
function FP:On(ev, fn) handlers[ev] = fn end

-- Just enough frame API for the notice.
local function frame()
    local f = { shown = false, scripts = {} }
    function f:SetSize() end
    function f:SetPoint() end
    function f:SetFrameStrata() end
    function f:SetClampedToScreen() end
    function f:SetJustifyH() end
    function f:SetText(t) self.text = t end
    function f:CreateFontString() return frame() end
    function f:SetScript(k, fn) self.scripts[k] = fn end
    function f:Show() self.shown = true end
    function f:Hide() self.shown = false end
    return f
end
_G.UIParent = frame()
_G.CreateFrame = function() return frame() end
_G.time = function() return 1000 end
local reloaded = false
_G.ReloadUI = function() reloaded = true end

assert(loadfile(dir .. "Blocked.lua"))("EZGG", FP)
local B = FP.Blocked

fails(B.Describe("UseContainerItem()") == "using items from your bags", "names bag use: " .. B.Describe("UseContainerItem()"))
fails(B.Describe("PurchaseBankTab()") == "buying a bank tab", "names bank tab")
fails(B.Describe("Foo()"):find("Foo()", 1, true), "unknown action keeps its name")
fails(B.IsOwnFrame("EZGGMountButton:SetScale()") and not B.IsOwnFrame("UseContainerItem()"), "own frames told apart")

-- Another add-on's block: nothing.
handlers.ADDON_ACTION_FORBIDDEN("ADDON_ACTION_FORBIDDEN", "Questie", "UseContainerItem()")
fails(#printed == 0 and EZGGAccountDB == nil, "other add-ons are ignored")

-- EZGG's own frame refused in combat: logged, but a reload wouldn't help, so no notice.
handlers.ADDON_ACTION_BLOCKED("ADDON_ACTION_BLOCKED", "EZGG", "EZGGMountButton:SetScale()")
fails(#printed == 0 and #EZGGAccountDB.blocked == 1, "own-frame block is logged quietly")

-- Taint in Blizzard's code: one chat line, the notice, and Reload works.
handlers.ADDON_ACTION_FORBIDDEN("ADDON_ACTION_FORBIDDEN", "EZGG", "UseContainerItem()")
fails(#printed == 1 and printed[1]:find("/reload", 1, true) and printed[1]:find("bags", 1, true), "tells the player once: " .. tostring(printed[1]))
handlers.ADDON_ACTION_FORBIDDEN("ADDON_ACTION_FORBIDDEN", "EZGG", "UseContainerItem()")
fails(#printed == 1, "only once per session")
fails(B.notice and B.notice.shown, "the notice shows")
B.notice.reload.scripts.OnClick()
fails(reloaded, "Reload now reloads")
local last = EZGGAccountDB.blocked[#EZGGAccountDB.blocked]
fails(#EZGGAccountDB.blocked == 3 and last.fn == "UseContainerItem()" and last.v == "9.9.9" and last.t == 1000, "every case is logged")
for i = 1, 30 do handlers.ADDON_ACTION_BLOCKED("ADDON_ACTION_BLOCKED", "EZGG", "X" .. i) end
fails(#EZGGAccountDB.blocked == 20, "log keeps the last 20")


-- Watch: the bank's bankType picking up EZGG's taint is caught before anything is blocked.
local taintedBy = {}
_G.issecurevariable = function(t, k) local by = taintedBy[k]; return by == nil, by end
_G.BankPanel = { bankType = 1 }
_G.BankFrame = { TabIDToBankType = { [1] = 1 } }
local n0, l0 = #printed, #EZGGAccountDB.blocked
B.notice.shown = false
B.NoteEvent("GOSSIP_SHOW")
B.NoteEvent("BANKFRAME_OPENED")
B.CheckTaint()
B.NoteEvent("BANKFRAME_CLOSED")
B.CheckTaint()
for i = 1, 20 do B.NoteEvent("GOSSIP_SHOW") end
_G.ContainerFrame6 = {}
B.NoteEvent("BAG_OPEN", 0)
taintedBy.Items = "EZGG"
B.NoteEvent("AUCTION_HOUSE_SHOW")
B.CheckTaint()
taintedBy.Items = nil
taintedBy[1] = "EZGG"
-- The game's own values on the way to the bank: one EZGG tainted, one it tainted and cleared
-- (nil, so pairs() can't see it), one another add-on tainted.
_G.ContainerFrameSettingsManager = { isUsingCombinedBags = true }
_G.EventRegistry = { executingEvents = {}, deferredCallbacks = {} }
_G.HelpTip = { framePool = {} }
taintedBy.isUsingCombinedBags = "EZGG"
taintedBy["ContainerFrame.OpenBag"] = "EZGG"
taintedBy.framePool = "SomeOtherAddon"
B.NoteEvent("BANKFRAME_OPENED")
taintedBy.size = "EZGG" -- after the bank opened: not a cause
for i = 1, 20 do B.NoteEvent("UPDATE_MOUSEOVER_UNIT") end
B.NoteEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 8)
B.NoteEvent("CHAT_MSG_WHISPER", "someone's message")
B.CheckTaint()
fails(#printed == n0 and not B.notice.shown, "a clean bank says nothing")
taintedBy.bankType = "SomeOtherAddon"
B.CheckTaint()
fails(#printed == n0, "another add-on's taint is not ours to report")
taintedBy.bankType = "EZGG"
B.CheckTaint()
fails(#printed == n0 + 1 and printed[#printed]:find("bank", 1, true) and printed[#printed]:find("/reload", 1, true), "says so at once: " .. tostring(printed[#printed]))
fails(B.notice.shown and B.notice.body.text:find("bank window", 1, true), "the notice explains the bank")
local w = EZGGAccountDB.blocked[#EZGGAccountDB.blocked]
fails(w.e == "TAINTED" and w.fn == "BankPanel.bankType", "logged as tainted")
fails(#w.bagTrace == 2 and w.bagTrace[1].fields[1] == "ContainerFrame6.Items"
    and w.bagTrace[1].visit == 1 and w.bagTrace[1].before:find("BAG_OPEN(0)", 1, true)
    and w.bagTrace[1].stage == "AUCTION_HOUSE_SHOW"
    and w.bagTrace[2].fields[1] == "ContainerFrame6.size" and w.bagTrace[2].visit == 2,
    "first bag changes retain event context across bank visits")
fails(w.reads == "#2 ContainerFrameSettingsManager.isUsingCombinedBags,EventRegistry.deferredCallbacks.ContainerFrame.OpenBag,"
    .. "EventRegistry.executingEvents.ContainerFrame.OpenBag", "names what EZGG had tainted before the bank opened: " .. tostring(w.reads))
taintedBy.isUsingCombinedBags, taintedBy["ContainerFrame.OpenBag"], taintedBy.size = nil, nil, nil
taintedBy.bankType = nil
fails(B.BankReads() == "none", "nothing tainted: says so: " .. B.BankReads())
taintedBy.bankType = "EZGG"
fails(w.bank:find("#1 after-open(map=clean tab1=clean bankType=clean)", 1, true)
    and w.bank:find("#1 after-close(map=clean tab1=clean bankType=clean)", 1, true)
    and w.bank:find("#2 detected", 1, true), "second visit retains the clean first visit and close")
fails(B.notice.title.text:find("may fail", 1, true), "a warning does not claim a click failed")
fails(w.bank:find("GOSSIP_SHOW(map=clean tab1=clean bankType=clean)", 1, true)
    and w.bank:find("BANKFRAME_OPENED(map=clean tab1=EZGG bankType=clean)", 1, true)
    and w.bank:find("detected(map=clean tab1=EZGG bankType=EZGG)", 1, true),
    "bank input and output checks survive mouseover spam")
fails(w.before:find("PLAYER_INTERACTION_MANAGER_FRAME_SHOW(8)", 1, true), "keeps the events before it: " .. tostring(w.before))
fails(w.before:find("CHAT_MSG_WHISPER", 1, true) and not w.before:find("someone", 1, true), "event names only, never chat text")
B.CheckTaint()
fails(#printed == n0 + 1, "told once")
for i = 1, 40 do B.NoteEvent("E" .. i) end
B.PrintLog()
fails(#printed == n0 + 1 + 5, "/ezgg blocked prints the last five")
fails(printed[n0 + 2]:find("Tainted before the bank opened: #2 ContainerFrameSettingsManager", 1, true), "/ezgg blocked shows them: " .. printed[n0 + 2])
fails(EZGGAccountDB.blocked[1].reads == nil, "only the bank warning carries them")

-- Action bars that jump to the top are recorded, once, with what they were anchored to
UIParent.GetHeight = function() return 1000 end
UIParent.GetEffectiveScale = function() return 1 end
UIParent.GetName = function() return "UIParent" end
local bottom, editing = 20, false
_G.EditModeManagerFrame = { IsShown = function() return editing end }
_G.MainActionBar = {
    isMoved = true,
    IsShown = function() return true end,
    GetBottom = function() return bottom end,
    GetTop = function() return bottom + 40 end,
    GetEffectiveScale = function() return 1 end,
    GetPoint = function() return "TOP", UIParent, "TOP", 0, -10 end,
}
taintedBy.isMoved = "SomeAddon"
_G.MainStatusTrackingBarContainer = setmetatable({ IsShown = function() return false end, GetAlpha = function() return 0 end,
    GetHeight = function() return 17 end, GetNumPoints = function() return 1 end }, { __index = MainActionBar })
local n1 = #printed
B.CheckBars()
fails(#printed == n1, "bars at the bottom: nothing to say")
bottom = 940
B.CheckBars(); B.CheckBars()
fails(#printed == n1 + 1, "a jump is reported once")
local j = EZGGAccountDB.blocked[#EZGGAccountDB.blocked]
fails(j.e == "BARJUMP" and j.bars:find("MainActionBar TOP>UIParent.TOP", 1, true) and j.bars:find("isMoved=SomeAddon", 1, true),
    "logs the anchor and who tainted it: " .. tostring(j.bars))
fails(j.bars:find("MainStatusTrackingBarContainer TOP", 1, true) and j.bars:find("shown=false alpha=0 h=17 points=1", 1, true),
    "logs the XP bar the others can be snapped to: " .. j.bars)
bottom = 20; B.CheckBars()
editing = true; bottom = 940; B.CheckBars()
fails(#printed == n1 + 1, "moving bars in Edit Mode is not a jump")

print("OK blocked")
