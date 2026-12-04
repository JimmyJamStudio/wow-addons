-- Print every trade-company recipe LibProfessionDB has a Merchant's Favor price for:
-- spellID <TAB> profID <TAB> name <TAB> cost <TAB> learn skill
local here = (arg[0]:match("^(.*)[/\\]") or ".") .. "/"
local dir = here .. "../../addon/ForeverPlanner/libs/LibProfessionDB/Data/Forever/"
local FAVOR = 3402
local lib = { recipes = {}, names = {}, costs = {} }
function lib:IsGameVersion() return true end
function lib:LoadCore(p, t) self.recipes[p] = t end
function lib:LoadNames(p, t) self.names[p] = t end
function lib:LoadVendorCosts(t) for k, v in pairs(t) do self.costs[tonumber(k)] = v end end
setmetatable(lib, { __index = function() return function() end end })
LibStub = setmetatable({}, { __call = function() return lib end })
function GetLocale() return "enUS" end
for _, p in ipairs({ "Alchemy", "Blacksmithing", "Cooking", "Enchanting", "Engineering", "Firstaid", "Leatherworking", "Tailoring" }) do
    for _, f in ipairs({ "_core/" .. p .. ".lua", "enUS/" .. p .. ".lua" }) do
        local c = loadfile(dir .. f); if c then c() end
    end
end
local c = loadfile(dir .. "_core/VendorSources.lua"); if c then c() end
for spell, byNpc in pairs(lib.costs) do
    local cost
    for _, list in pairs(byNpc) do
        for _, k in ipairs(list) do if k.c == FAVOR then cost = k.n end end
    end
    if cost then
        for prof, rs in pairs(lib.recipes) do
            local r = rs[spell]
            if r then
                local nm = lib.names[prof] and lib.names[prof][spell]
                if type(nm) == "table" then nm = nm.name end
                print(table.concat({ spell, prof, tostring(nm or ""), cost, tostring(r.requiredSkill or (r.difficulty or {})[1] or "") }, "\t"))
            end
        end
    end
end
