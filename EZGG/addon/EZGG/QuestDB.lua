-- EZGG's own quest database: where quests start and turn in on WoW: Forever, as EZGG's data
-- collector saw them. The data is generated into QuestData.lua (tools/build-questdata.lua); this
-- is the lookup side. Works with no other addon installed; QuestieDB is only a fallback.
local _, FP = ...
local QD = {}
FP.QuestDB = QD

local function data() return FP.QuestData end

function QD.MapName(map)
    if not map then return nil end
    if C_Map and C_Map.GetMapInfo then
        local ok, info = pcall(C_Map.GetMapInfo, map)
        if ok and type(info) == "table" and type(info.name) == "string" and info.name ~= "" then return info.name end
    end
    local D = data()
    return D and D.maps and D.maps[map] or nil
end

-- { kind = "npc"|"object", id, name, map (uiMapID), x, y (0-100), zone }
local function place(p)
    if type(p) ~= "table" then return nil end
    local D = data()
    local isObj = p[1] == "o"
    local names = D and (isObj and D.objects or D.npcs)
    return {
        kind = isObj and "object" or "npc", id = p[2],
        name = names and names[p[2]] or nil,
        map = p[3], x = p[4], y = p[5], zone = QD.MapName(p[3]),
    }
end

local function entry(qid)
    local D = data()
    return D and D.quests and qid and D.quests[qid] or nil
end

-- { id, title, level, seenAt, start = place|nil, turnIn = place|nil } or nil
function QD.Quest(qid)
    local q = entry(qid)
    if not q then return nil end
    return {
        id = qid, title = q[1], level = q[2] or nil, seenAt = q[3] or nil,
        start = place(q[4] or nil), turnIn = place(q[5] or nil),
    }
end

function QD.Start(qid)
    local q = entry(qid)
    return q and place(q[4] or nil) or nil
end

function QD.TurnIn(qid)
    local q = entry(qid)
    return q and place(q[5] or nil) or nil
end

-- "Horde" / "Alliance" for a quest giver NPC that belongs to one side, nil if neutral or unknown
function QD.Side(npcID)
    local D = data()
    local s = D and D.sides and npcID and D.sides[npcID]
    return (s == "H" and "Horde") or (s == "A" and "Alliance") or nil
end

-- Every quest id in the data (unordered)
function QD.Each()
    local D = data()
    return pairs(D and D.quests or {})
end

function QD.Count()
    local D = data()
    local n = 0
    for _ in pairs(D and D.quests or {}) do n = n + 1 end
    return n
end
