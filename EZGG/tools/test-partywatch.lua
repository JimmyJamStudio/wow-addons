-- Offline test of PartyWatch.lua (/ezgg debug party) with stubbed WoW APIs.
--   luajit tools/test-partywatch.lua addon/EZGG
local dir = (arg[1] or "addon/EZGG"):gsub("[/\\]+$", "") .. "/"
local handlers, printed = {}, {}
local FP = { db = {} }
function FP:On(ev, fn) handlers[ev] = handlers[ev] or {}; table.insert(handlers[ev], fn) end
function FP:Print(m) printed[#printed + 1] = m end
local function fire(ev, ...) for _, fn in ipairs(handlers[ev] or {}) do fn(ev, ...) end end
local function fails(c, m) if not c then print("FAIL: " .. m); os.exit(1) end end
local function last() return printed[#printed] or "" end

local clock = 100
function GetTime() return clock end
local grouped = false
function IsInGroup() return grouped end
ERR_NOT_IN_GROUP = "You aren't in a party."

-- hooksecurefunc stand-in: run the original, then the hook.
function hooksecurefunc(a, b, c)
    local tbl, name, fn = a, b, c
    if type(a) == "string" then tbl, name, fn = _G, a, b end
    local orig = tbl[name]
    tbl[name] = function(...) local r = { orig(...) }; fn(...); return unpack(r) end
end
local sent = {}
C_ChatInfo = { SendAddonMessage = function(prefix, msg, ch) sent[#sent + 1] = { prefix, ch } end }
function SendChatMessage() end

-- The stack a send from another addon would leave.
local fakeStack = "[string \"@Interface/AddOns/EZGG/PartyWatch.lua\"]:52: in function <...>\n"
    .. "[string \"@Interface/AddOns/Questie/Modules/Comms.lua\"]:310: in function 'SendMessage'\n"
function debugstack() return fakeStack end

assert(loadfile(dir .. "PartyWatch.lua"))("EZGG", FP)
local PW = FP.PartyWatch

-- Off by default: nothing hooked, nothing noted, the line passes by quietly.
C_ChatInfo.SendAddonMessage("QuestieComms", "x", "PARTY")
fire("CHAT_MSG_SYSTEM", ERR_NOT_IN_GROUP)
fails(#printed == 0 and #PW.sends == 0, "off by default")

PW.Toggle()
fails(PW.on and last():find("Party check on", 1, true), "turns on")

-- A party message while solo, then the game's line: the sender is named.
printed = {}
C_ChatInfo.SendAddonMessage("QuestieComms", "hello", "PARTY")
fails(#sent == 2, "the original send still runs")
clock = clock + 0.4
fire("CHAT_MSG_SYSTEM", ERR_NOT_IN_GROUP)
fails(#printed == 1 and last():find("Questie sent an addon message (QuestieComms) to party while you weren't in a group", 1, true),
    "names the addon: " .. last())

-- The same sender twice is named once.
printed = {}
C_ChatInfo.SendAddonMessage("QuestieComms", "a", "PARTY")
C_ChatInfo.SendAddonMessage("QuestieComms", "b", "PARTY")
fire("CHAT_MSG_SYSTEM", ERR_NOT_IN_GROUP)
fails(#printed == 1, "duplicates folded")

-- Guild and whisper messages don't count; old sends are forgotten.
printed = {}
C_ChatInfo.SendAddonMessage("DBMv4", "x", "GUILD")
clock = clock + 10
fire("UI_ERROR_MESSAGE", 51, ERR_NOT_IN_GROUP)
fails(last():find("no addon sent a group message", 1, true), "nothing recent: says it was a game action")

-- Other system lines are ignored.
printed = {}
fire("CHAT_MSG_SYSTEM", "Barbara Oppenheimer has come online.")
fails(#printed == 0, "unrelated system lines ignored")

-- The stack reader skips this file and falls back when nothing matches.
fails(PW.CallerAddon("[string \"@Interface\\AddOns\\DBM-Core\\DBM-Core.lua\"]:9: in x") == "DBM-Core", "reads Windows paths")
fails(PW.CallerAddon("[C]: in function 'x'"):find("unknown", 1, true), "unknown when no addon frame")

PW.Toggle()
fails(not PW.on, "turns off")
print("OK partywatch")
