-- Compare the embedded LibProfessionDB data with what the game reported in a
-- ForeverPlannerDump SavedVariables file (C_TradeSkillUI, per profession).
--
-- Usage (from the ForeverPlanner folder):
--   luajit tools/verify-recipes.lua <path to ForeverPlannerDump.lua> [--write]
--
-- --write regenerates addon/ForeverPlanner/RecipeFixes.lua: the corrections
-- every player gets (reagents, crafted item, yield, learn requirement, recipes
-- the data lacks). The add-on also finds these at runtime when a profession
-- window opens; this file covers professions a player hasn't opened yet.
--
-- Checks: recipes missing on either side, reagents, crafted item, colour of
-- learned recipes at the scanned skill, learn requirements above the skill a
-- recipe was already learned at, multi-yield recipes and multi-point skill-ups.

local dumpPath, write = arg[1], arg[2] == "--write"
if not dumpPath then
    print("usage: luajit tools/verify-recipes.lua <ForeverPlannerDump.lua> [--write]")
    os.exit(2)
end
local here = (arg[0]:match("^(.*)[/\\]") or ".") .. "/"
local dataDir = here .. "../addon/ForeverPlanner/libs/LibProfessionDB/Data/Forever/"

-- A stand-in for the library: the data files only call these.
local lib = { recipes = {}, names = {}, hidden = {} }
function lib:IsGameVersion() return true end
function lib:LoadCore(prof, t) self.recipes[prof] = t end
function lib:LoadNames(prof, t) self.names[prof] = t end
function lib:LoadHiddenRecipes(t) for k in pairs(t) do self.hidden[k] = true end end
setmetatable(lib, { __index = function() return function() end end })
LibStub = setmetatable({}, { __call = function() return lib end })
function GetLocale() return "enUS" end

local PROFS = { "Alchemy", "Blacksmithing", "Cooking", "Enchanting", "Engineering",
                "Firstaid", "Leatherworking", "Tailoring" }
for _, p in ipairs(PROFS) do
    for _, f in ipairs({ "_core/" .. p .. ".lua", "enUS/" .. p .. ".lua" }) do
        local chunk = loadfile(dataDir .. f)
        if chunk then chunk() end
    end
end
local hiddenChunk = loadfile(dataDir .. "_core/HiddenRecipes.lua")
if hiddenChunk then hiddenChunk() end

local env = {}
local chunk = assert(loadfile(dumpPath))
setfenv(chunk, env)
chunk()
local db = env.ForeverPlannerDumpDB

-- Find every profession scan: a table with baseInfo and recipes.
local scans = {}
local function walk(t, depth)
    if depth > 6 then return end
    if type(t.baseInfo) == "table" and type(t.recipes) == "table" then
        scans[#scans + 1] = t
        return
    end
    for _, v in pairs(t) do
        if type(v) == "table" then walk(v, depth + 1) end
    end
end
walk(db, 0)

local COLOR = { [0] = "orange", [1] = "yellow", [2] = "green", [3] = "gray" }
local function ourColor(diff, skill)
    if skill < diff[2] then return "orange" end
    if skill < diff[3] then return "yellow" end
    if skill < diff[4] then return "green" end
    return "gray"
end

local totals = {}
local fixes = {}      -- fixes[prof][recipe] = { reagents, item, yield, req, name }
local function fix(prof, id, k, v)
    fixes[prof] = fixes[prof] or {}
    fixes[prof][id] = fixes[prof][id] or {}
    fixes[prof][id][k] = v
end
local function count(k) totals[k] = (totals[k] or 0) + 1 end

-- A learn requirement fix means "learned at this skill or lower". A later scan
-- at a higher skill can't see that any more, so keep the lowest one found.
do
    local old = loadfile(here .. "../addon/ForeverPlanner/RecipeFixes.lua")
    local FP = {}
    if old and pcall(old, "ForeverPlanner", FP) then
        for prof, list in pairs(FP.RECIPE_FIXES or {}) do
            for id, f in pairs(list) do
                if f.req then fix(prof, id, "req", f.req) end
            end
        end
    end
end

for _, scan in ipairs(scans) do
    local b = scan.baseInfo
    local prof, skill = b.professionID, (b.skillLevel or 0) + (b.skillModifier or 0)
    local data = lib.recipes[prof]
    print(string.format("\n== %s (%d), skill %d: %d recipes in game, %s in data ==",
        b.professionName or "?", prof or 0, skill, #scan.recipes,
        data and tostring((function() local n = 0 for _ in pairs(data) do n = n + 1 end return n end)()) or "none"))
    if data then
        local seen, problems = {}, {}
        local function note(kind, text) count(kind); problems[#problems + 1] = "  [" .. kind .. "] " .. text end
        for _, g in ipairs(scan.recipes) do
            local id = g.recipeID
            seen[id] = true
            local r = data[id]
            local want = {}
            for _, rg in ipairs(g.reagents or {}) do
                if rg.required ~= false then want[rg.id] = (want[rg.id] or 0) + rg.need end
            end
            if (g.quantityMin or 1) > 1 then fix(prof, id, "yield", g.quantityMin) end
            if not r then
                note("missing-in-data", string.format("%s (%d)", g.name or "?", id))
                if g.name and g.name ~= "" then
                    fix(prof, id, "name", g.name)
                    fix(prof, id, "reagents", want)
                    if g.outputItemID and g.outputItemID > 0 then fix(prof, id, "item", g.outputItemID) end
                end
            else
                local name = g.name or id
                if g.outputItemID and r.craftedItemId and g.outputItemID ~= r.craftedItemId then
                    note("output", string.format("%s: game makes %d, data says %d", name, g.outputItemID, r.craftedItemId))
                    fix(prof, id, "item", g.outputItemID)
                end
                local diffs = {}
                for rid, n in pairs(want) do
                    if (r.reagents or {})[rid] ~= n then diffs[#diffs + 1] = string.format("%d: game %d, data %s", rid, n, tostring((r.reagents or {})[rid])) end
                end
                for rid, n in pairs(r.reagents or {}) do
                    if not want[rid] then diffs[#diffs + 1] = string.format("%d: game none, data %d", rid, n) end
                end
                if #diffs > 0 and next(want) then
                    note("reagents", name .. ": " .. table.concat(diffs, "; "))
                    fix(prof, id, "reagents", want)
                end
                if (g.quantityMax or 1) > 1 or (g.quantityMin or 1) > 1 then
                    note("yield", string.format("%s makes %d-%d", name, g.quantityMin or 1, g.quantityMax or 1))
                end
                if (g.numSkillUps or 1) > 1 then
                    note("skillups", string.format("%s gives %d points", name, g.numSkillUps))
                end
                if g.learned then
                    if r.difficulty then
                        local game, ours = COLOR[g.relativeDifficulty], ourColor(r.difficulty, skill)
                        if game and game ~= ours then
                            note("color", string.format("%s: game %s, data %s (thresholds %s)", name, game, ours,
                                table.concat(r.difficulty, "/")))
                        end
                    end
                    local req = r.requiredSkill or 0
                    if req > skill then
                        note("learn-req", string.format("%s: learned at %d or lower, data says %d", name, skill, req))
                        local base = b.skillLevel or skill
                        local old = fixes[prof] and fixes[prof][id] and fixes[prof][id].req
                        fix(prof, id, "req", math.min(old or base, base))
                    end
                end
            end
        end
        for id, r in pairs(data) do
            if not seen[id] and not lib.hidden[id] then
                local n = lib.names[prof] and lib.names[prof][id]
                note("missing-in-game", string.format("%s (%d)", n and n.name or "?", id))
            end
        end
        table.sort(problems)
        for _, line in ipairs(problems) do print(line) end
    end
end

print("\n== Totals ==")
local keys = {}
for k in pairs(totals) do keys[#keys + 1] = k end
table.sort(keys)
for _, k in ipairs(keys) do print(string.format("  %-16s %d", k, totals[k])) end

if write then
    local function sortedKeys(t)
        local k = {}
        for key in pairs(t) do k[#k + 1] = key end
        table.sort(k)
        return k
    end
    local out = {
        "-- Forever Planner: corrections to LibProfessionDB's WoW Forever data, taken",
        "-- from the game itself. Generated by tools/verify-recipes.lua --write from a",
        "-- ForeverPlannerDump scan. Do not hand-edit; rerun the script instead.",
        "local _, FP = ...",
        "FP.RECIPE_FIXES = {",
    }
    local n = 0
    for _, prof in ipairs(sortedKeys(fixes)) do
        out[#out + 1] = string.format("    [%d] = {", prof)
        for _, id in ipairs(sortedKeys(fixes[prof])) do
            local f, parts = fixes[prof][id], {}
            if f.name then parts[#parts + 1] = string.format("name = %q", f.name) end
            if f.item then parts[#parts + 1] = "item = " .. f.item end
            if f.yield then parts[#parts + 1] = "yield = " .. f.yield end
            if f.req then parts[#parts + 1] = "req = " .. f.req end
            if f.reagents then
                local rs = {}
                for _, rid in ipairs(sortedKeys(f.reagents)) do rs[#rs + 1] = string.format("[%d] = %d", rid, f.reagents[rid]) end
                parts[#parts + 1] = "reagents = { " .. table.concat(rs, ", ") .. " }"
            end
            out[#out + 1] = string.format("        [%d] = { %s },", id, table.concat(parts, ", "))
            n = n + 1
        end
        out[#out + 1] = "    },"
    end
    out[#out + 1] = "}"
    local path = here .. "../addon/ForeverPlanner/RecipeFixes.lua"
    local fh = assert(io.open(path, "wb"))
    fh:write(table.concat(out, "\n"), "\n")
    fh:close()
    print(string.format("\nWrote %d fixes to %s", n, path))
end
