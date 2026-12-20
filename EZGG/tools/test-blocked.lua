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

print("OK blocked")
