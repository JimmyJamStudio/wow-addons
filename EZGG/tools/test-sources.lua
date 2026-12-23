-- Offline test of SourceFixes.lua against the real embedded LibProfessionDB data.
--   luajit tools/test-sources.lua addon/EZGG
local dir = arg[1] or "addon/EZGG"
local function fails(c, m) if not c then io.stderr:write("FAIL: " .. tostring(m) .. "\n"); os.exit(1) end end
local lib = { sources = {}, sourceNames = {} }
function lib:LoadSourceNames(t) for id, n in pairs(t) do self.sourceNames[id] = n end end
function lib:LoadSources(t) for id, k in pairs(t) do self.sources[id] = self.sources[id] or {}; for a, b in pairs(k) do self.sources[id][a] = b end end end
setmetatable(lib, { __index = function() return function() end end }) -- other loaders: not needed here
function LibStub() return lib end
local core = dir .. "/libs/LibProfessionDB/Data/Forever/_core/"
assert(loadfile(core .. "Sources.lua"))()
assert(loadfile(core .. "SourceNames.lua"))()

local FP = {}
assert(loadfile(dir .. "/SourceFixes.lua"))("EZGG", FP)
local before = 0
for _ in pairs(lib.sources) do before = before + 1 end
local salt = lib.sources[2158].dn
FP.ApplySourceFixes(lib)
FP.ApplySourceFixes(lib) -- twice is the same as once

for spell, kinds in pairs(lib.sources) do
    for _, key in ipairs({ "t", "v", "d" }) do
        for _, id in ipairs(kinds[key] or {}) do
            fails(not FP.SOURCE_FIXES.notInForever[id], "recipe " .. spell .. " still lists NPC " .. id)
        end
        fails(not kinds[key] or #kinds[key] > 0, "no empty lists")
    end
end
for spell in pairs(FP.SOURCE_FIXES.replace) do
    local s = lib.sources[spell]
    fails(s and not s.d and #s.c == 1 and lib.sourceNames[s.c[1]], "recipe " .. spell .. " comes from a named chest")
end
fails(lib.sourceNames[lib.sources[22927].c[1]]:find("Knot Thimblejack", 1, true), "Hide of the Wild: Knot Thimblejack's Cache")
fails(lib.sources[19075].d[2] == 7027, "Heavy Scorpid Leggings still drops from Blackrock Slayer")
fails(#lib.sources[10003].t > 0, "a specialization recipe keeps its real trainers")
fails(lib.sources[2158].dn == salt, "untouched totals stay the same")
local after = 0
for _ in pairs(lib.sources) do after = after + 1 end
fails(after == before + 1, "no recipe entry disappears, one is added")
fails(lib.sources[1254967].d[1] == 10499 and lib.sourceNames[10499]:find("Spectral Researcher", 1, true), "Pristine Scorpid Leggings drops from Spectral Researcher")
print("OK sources")
