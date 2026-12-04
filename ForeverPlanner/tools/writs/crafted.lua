-- Print craftedItemId <TAB> profID <TAB> recipeID <TAB> recipe name <TAB> learn skill <TAB> orange threshold
local here = (arg[0]:match("^(.*)[/\\]") or ".") .. "/"
local dir = here .. "../../addon/ForeverPlanner/libs/LibProfessionDB/Data/Forever/"
local lib = { recipes = {}, names = {} }
function lib:IsGameVersion() return true end
function lib:LoadCore(p, t) self.recipes[p] = t end
function lib:LoadNames(p, t) self.names[p] = t end
setmetatable(lib, { __index = function() return function() end end })
LibStub = setmetatable({}, { __call = function() return lib end })
function GetLocale() return "enUS" end
for _, p in ipairs({ "Alchemy", "Blacksmithing", "Cooking", "Enchanting", "Engineering", "Firstaid", "Leatherworking", "Tailoring" }) do
    for _, f in ipairs({ "_core/" .. p .. ".lua", "enUS/" .. p .. ".lua" }) do
        local c = loadfile(dir .. f); if c then c() end
    end
end
for prof, rs in pairs(lib.recipes) do
    for id, r in pairs(rs) do
        if r.craftedItemId then
            local nm = lib.names[prof] and lib.names[prof][id]
            if type(nm) == "table" then nm = nm.name end
            local d = r.difficulty or {}
            print(table.concat({ r.craftedItemId, prof, id, tostring(nm or ""), tostring(r.requiredSkill or d[1] or ""), tostring(d[1] or "") }, "\t"))
        end
    end
end
