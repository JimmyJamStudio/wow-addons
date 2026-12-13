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
-- The game's fonts cover Latin-1 and the usual typography (— · • … ’ “ ” › «»), nothing more:
-- ▸ ▾ ● ✓ ★ ≡ and friends show as empty boxes. Use the T.ICON_* textures instead.
-- Comments may use anything.
do
    local EXTRA = { [0x2013] = true, [0x2014] = true, [0x2018] = true, [0x2019] = true, [0x201C] = true,
                    [0x201D] = true, [0x2022] = true, [0x2026] = true, [0x2039] = true, [0x203A] = true,
                    [0x20AC] = true, [0x2122] = true }
    local function codepoints(str)
        local out, i = {}, 1
        while i <= #str do
            local c = str:byte(i)
            local n, cp = 1, c
            if c >= 0xF0 then n, cp = 4, c % 0x08
            elseif c >= 0xE0 then n, cp = 3, c % 0x10
            elseif c >= 0xC0 then n, cp = 2, c % 0x20 end
            for k = 1, n - 1 do cp = cp * 64 + ((str:byte(i + k) or 0x80) % 0x40) end
            out[#out + 1] = cp
            i = i + n
        end
        return out
    end
    local toc = assert(io.open(dir .. "/EZGG.toc", "r"))
    local bad = {}
    for line in toc:lines() do
        local f = line:match("^([%w_]+%.lua)%s*$")
        if f then
            local fh = io.open(dir .. "/" .. f, "r")
            if fh then
                local n = 0
                for src in fh:lines() do
                    n = n + 1
                    local code = src:match("^%s*%-%-") and "" or (src:gsub("%s%-%-%s.*$", ""))
                    for _, cp in ipairs(codepoints(code)) do
                        if cp > 0xFF and not EXTRA[cp] then
                            bad[#bad + 1] = string.format("%s:%d U+%04X", f, n, cp)
                            break
                        end
                    end
                end
                fh:close()
            end
        end
    end
    toc:close()
    fails(#bad == 0, "Characters the game's font can't draw (use T.ICON_*):\n  " .. table.concat(bad, "\n  "))
    fails(T.ICON_CHECK:find("^|T") and T.ICON_EXPAND:find("^|T") and T.ICON_STAR:find("^|T"), "Theme icons are texture tags")
end

print("OK tooltips")
