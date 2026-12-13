-- Offline unit tests for EZGG's shared tooltip style (Theme.lua: FormatHint, AddTipBody, BrightenGrays).
--   luajit tools/test-tooltips.lua addon/EZGG
local dir = arg[1] or "addon/EZGG"
local function fails(c, m) if not c then print("FAIL: " .. m); os.exit(1) end end

local FP = { db = {} }
function FP:On() end
function FP:Schedule() end
_G.CreateFrame = function() return setmetatable({}, { __index = function() return function() end end }) end
_G.UIParent = _G.CreateFrame()
assert(loadfile(dir .. "/Theme.lua"))("EZGG", FP)
local T = FP.Theme

local function plain(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

-- Hint lines: keys gold, actions bright, separators kept
local h = T.FormatHint("Left-click: Open EZGG Hub  ·  Right-click: choose items & layout  ·  Drag: move.")
fails(h:find("|cffffd24aLeft-click:|r", 1, true) and h:find("|cffffd24aRight-click:|r", 1, true)
    and h:find("|cffffd24aDrag:|r", 1, true), "every key is gold: " .. h)
fails(h:find("|cffeef1f5Open EZGG Hub|r", 1, true), "actions are near-white")
fails(plain(h) == "Left-click: Open EZGG Hub  ·  Right-click: choose items & layout  ·  Drag: move.", "text is unchanged: " .. plain(h))
-- Old dim colour codes inside a hint are replaced, sentence-style hints split on "  "
local h2 = T.FormatHint("|cff8a909eClick: change how many.  x: remove the goal.|r")
fails(not h2:find("8a909e", 1, true) and h2:find("|cffffd24ax:|r", 1, true), "sentence hints split and recoloured: " .. h2)
-- Not hints
fails(T.IsHintLine("Left-click: open") and T.IsHintLine("|cff8a909eShift+Drag: Move bar|r") and T.IsHintLine("Click to open Secrets guide."),
    "click/drag lines are hints")
fails(not T.IsHintLine("Origin: Tanaris (Quest Log)") and not T.IsHintLine("Reward XP: 4,200 XP")
    and not T.IsHintLine("Opens the profession first if it isn't open; then click again."), "ordinary lines are not hints")
-- A key with a slash is not split as a key
fails(not T.FormatHint("/ezgg reals: open"):find("ffd24a", 1, true), "slash commands are not styled as a key")

-- Dim inline greys get brighter, other colours stay
fails(T.BrightenGrays("|cff9d9d9dPin it again|r |cff33f29eok|r") == "|cffc4c9d2Pin it again|r |cff33f29eok|r", "greys brightened, green kept")

-- AddTipBody: notes in the readable note colour, hints styled, blank lines kept
local added = {}
local tt = { AddLine = function(_, text, r, g, b, wrap) added[#added + 1] = { text = text, r = r, g = g, b = b, wrap = wrap } end }
T.AddTipBody(tt, "Stop tracking this dungeon.\n\n|cff9d9d9dTurn it back on in Dungeon quests.|r\n|cff8a909eLeft-click: collapse section|r")
fails(#added == 4, "one tooltip line per body line, got " .. #added)
fails(added[1].r == T.TIP_NOTE[1] and added[1].wrap == true, "note lines use the readable note colour and wrap")
fails(added[2].text == " ", "blank line kept")
fails(added[3].text:find("c4c9d2", 1, true) and not added[3].text:find("9d9d9d", 1, true), "dim grey note brightened")
fails(added[4].text:find("|cffffd24aLeft-click:|r", 1, true), "hint line styled")
local lum = 0.3 * T.TIP_NOTE[1] + 0.59 * T.TIP_NOTE[2] + 0.11 * T.TIP_NOTE[3]
fails(lum >= 0.8, "note colour is bright enough to read on a dark tooltip")

-- Number icons (file IDs) work in IconTag
fails(T.IconTag(134400, 12):find("|T134400:12:12", 1, true), "IconTag accepts a file ID")
print("OK tooltips")
