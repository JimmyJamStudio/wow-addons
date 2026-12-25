-- Offline unit tests for EZGG Secrets.lua (LuaJIT 2.1 / Lua 5.1).
-- Usage: luajit tools/test-secrets.lua addon/EZGG
local dir = arg[1] or "addon/EZGG"

local waypoints = {}
local FP = {
    db = {},
    Theme = { IconTag = function() return "" end },
    Goals = { Update = function() end },
    Trade = {
        Waypoint = function(title, npc, area, x, y, zone)
            waypoints[#waypoints + 1] = { title = title, npc = npc, area = area, x = x, y = y, zone = zone }
        end,
    },
}
function FP:Print() end
function FP:On() return true end
function FP:Schedule(_, _, fn) if fn then fn() end end

local doneQuests = {}
local logQuests = {}
local bags = {}
local faction = "Horde"

_G.UnitFactionGroup = function() return faction end
_G.UnitClass = function() return "Hunter", "HUNTER" end
_G.C_QuestLog = {
    IsQuestFlaggedCompleted = function(id) return doneQuests[id] == true end,
    IsOnQuest = function(id) return logQuests[id] == true end,
}
_G.C_Item = {
    GetItemCount = function(id) return bags[id] or 0 end,
}

local chunk, err = loadfile(dir .. "/Secrets.lua")
assert(chunk, err)
chunk("EZGG", FP)
local S = FP.Secrets
assert(S, "FP.Secrets missing")

-- 1. Catalog integrity: all 15 secrets present with valid steps & Forever zones
local cat = S.Catalog()
assert(#cat == 15, "expected 15 curated secrets")
for _, sec in ipairs(cat) do
    assert(sec.key and sec.title and #sec.steps >= 3, "invalid secret: " .. tostring(sec.key))
end

-- 2. Excitable Slime progression: bag item -> manual /dance -> WRIGGLE. quest -> full completion
local slime = S.ByKey("excitable_slime")
assert(slime, "Excitable Slime missing")
local st = S.State(slime)
assert(st.done == false and st.doneCount == 0 and st.nextIdx == 1)

bags[278265] = 1 -- Nutritious Slime Sludge
st = S.State(slime)
assert(st.doneCount == 1 and st.steps[1].done == true and st.nextIdx == 2)

-- Completing WRIGGLE. (97583) automatically completes the whole secret (including manual step 2!)
doneQuests[97583] = true
st = S.State(slime)
assert(st.done == true and st.doneCount == 3 and st.nextIdx == nil)

-- 3. Cozy Sleeping Bag switches step 1/2 order cleanly between Horde and Alliance
doneQuests = {}
bags = {}
local bagH = S.ByKey("cozy_sleeping_bag")
assert(bagH.steps[1].quests[1] == 79008 and bagH.steps[1].where[1][1] == 17) -- Barrens first for Horde
faction = "Alliance"
local bagA = S.ByKey("cozy_sleeping_bag")
assert(bagA.steps[1].quests[1] == 79007 and bagA.steps[1].where[1][1] == 40) -- Westfall first for Alliance
faction = "Horde"

-- 4. Pinning to on-screen Tracker produces header + next step + clickable waypoint
S.SetTracked("tashkal", true)
assert(S.IsTracked("tashkal") == true)
local lines, keys, meta = S.TrackerLines()
assert(#lines == 2, "pinned secret should produce header + next step row")
assert(keys[1] == "tashkal" and meta[1].progCur == 0 and meta[1].progMax == 3)
assert(meta[2] and type(meta[2].click) == "function")
meta[2].click()
assert(#waypoints == 1 and waypoints[1].area == 616 and waypoints[1].x == 47.5, "Hyjal waypoint should fire")

-- 5. Unpinning removes it from TrackerLines
S.SetTracked("tashkal", false)
lines = S.TrackerLines()
assert(#lines == 0)

-- 6. Manual step toggle & Mark Done work for non-quest secrets (Musical Gustjumper)
local frog = S.ByKey("musical_gustjumper")
S.ToggleStepManual("musical_gustjumper", 1)
st = S.State(frog)
assert(st.doneCount == 1 and st.nextIdx == 2)
S.SetSecretDone("musical_gustjumper", true)
st = S.State(frog)
assert(st.done == true and st.doneCount == 3)

-- 6b. "Pick up" steps count as done while their quest is in the log (Smolderweb step 1 used
--     to stay the active step for the whole quest).
doneQuests, logQuests, bags = {}, {}, {}
local web = S.ByKey("smolderweb")
st = S.State(web)
assert(st.nextIdx == 1 and not st.steps[1].done, "Smolderweb starts at the pickup step")
logQuests[4862] = true -- En-Ay-Es-Tee-Why accepted
st = S.State(web)
assert(st.steps[1].done == true, "pickup step done once its quest is in the log")
assert(st.nextIdx == 2 and st.doneCount == 1, "next step is collecting the eggs, got " .. tostring(st.nextIdx))
assert(st.steps[3].active == true and not st.steps[3].done, "turn-in step shows the quest as active, not done")
bags[12530] = 15 -- all eggs
st = S.State(web)
assert(st.nextIdx == 3 and st.doneCount == 2, "eggs collected -> turn in next")
logQuests[4862] = nil; doneQuests[4862] = true
st = S.State(web)
assert(st.done == true and st.doneCount == 3, "turning in completes Smolderweb")
-- Weevil: the pickup step's quest is the same one the last step turns in.
doneQuests, logQuests, bags = {}, {}, {}
local weevil = S.ByKey("weevil_neevil")
logQuests[93176] = true
st = S.State(weevil)
assert(st.steps[1].done and not st.steps[5].done and st.steps[5].active and st.nextIdx == 2,
    "Weevil pickup done while My Little Friends is in the log; turn-in step still open")
-- Non-pickup quest steps (Cozy Sleeping Bag chain) are NOT done just by being in the log.
local cozy = S.ByKey("cozy_sleeping_bag")
logQuests[79192] = true
st = S.State(cozy)
assert(not st.steps[2].done and st.steps[2].active, "a quest step that isn't a pickup stays active while in the log")
doneQuests, logQuests, bags = {}, {}, {}

-- 6c. Musical Gustjumper has no completion quest: once its reward item is seen, it stays done
--     even after learning the pet consumes the item.
FP.db.secrets.done.musical_gustjumper = nil
FP.db.secrets.steps.musical_gustjumper = nil
st = S.State(frog)
assert(st.done == false, "Gustjumper not done without the frog")
bags[268109] = 1
st = S.State(frog)
assert(st.done == true, "Gustjumper done with the frog in bags")
bags[268109] = nil -- learned the pet: the item is gone
st = S.State(frog)
assert(st.done == true and st.doneCount == 3, "Gustjumper stays done after the frog item is consumed")
S.SetSecretDone("musical_gustjumper", false)
st = S.State(frog)
assert(st.done == false, "Mark not done still resets it")
-- Secrets with a completion quest don't persist from the item (the quest flag is authoritative).
bags[12529] = 1
st = S.State(web)
assert(st.done == true and not FP.db.secrets.done.smolderweb, "item-based done isn't persisted when a doneQuest exists")
bags = {}

-- 6d. Scarlet Hearthstone: learning a toy uses up the item, so the toy itself marks it done.
local hearth = S.ByKey("scarlet_hearthstone")
st = S.State(hearth)
assert(not st.done and st.nextIdx == 1, "Scarlet Hearthstone starts open, also without PlayerHasToy")
bags[284164] = 1 -- looted, not learned yet
st = S.State(hearth)
assert(not st.done and st.nextIdx == 3 and st.doneCount == 2, "looted: learning it is next")
bags = {}
_G.PlayerHasToy = function(id) return id == 284164 end
st = S.State(hearth)
assert(st.done and st.doneCount == 3, "done once the toy is learned")
_G.PlayerHasToy = function() return false end
assert(not S.State(hearth).done, "open for a player without the toy")
assert(S.MatchSecretMob(10828, "High General Abbendis") == nil, "Abbendis isn't marked unless pinned")
S.SetTracked("scarlet_hearthstone", true)
local ab = S.MatchSecretMob(10828, "High General Abbendis")
assert(ab and ab[1].badge == "RARE!", "Abbendis is marked while pinned")
S.SetTracked("scarlet_hearthstone", false)

-- 6e. Ghost Katana: the Phantasmal Blade is handed in, and its step stays done.
doneQuests, logQuests, bags = {}, {}, {}
local kat = S.ByKey("ghost_katana")
logQuests[93450] = true
assert(S.State(kat).nextIdx == 2, "katana: dying is next once the quest is accepted")
bags[258735] = 1
assert(S.State(kat).nextIdx == 3, "katana: hand in the blade next")
bags = {}
assert(S.State(kat).nextIdx == 3, "katana: the step stays done after the blade is gone")
doneQuests[96060] = true
assert(S.State(kat).done, "katana: done after Tempered Expectations")

-- 6f. Dawn Waker: the three reagents can be done in any order.
doneQuests, logQuests, bags = {}, {}, {}
local dawn = S.ByKey("dawn_waker")
S.ToggleStepManual("dawn_waker", 10)
st = S.State(dawn)
assert(st.steps[10].done and st.steps[7].done and not st.steps[8].done and not st.steps[9].done,
    "one reagent doesn't tick off the other two, but Mordent is done")
bags[282699] = 1
st = S.State(dawn)
assert(st.steps[8].done and st.steps[9].done and st.steps[11].done, "a later step ticks off all three")
S.SetSecretDone("dawn_waker", false)
bags = {}
assert(S.State(dawn).doneCount == 0, "Mark not done clears remembered steps")

-- 6g. Alcaz: any State Secrets turn-in counts; the toy finishes it. Factions get their own turn-in.
local alc = S.ByKey("alcaz_insignia")
doneQuests[96379] = true
assert(S.State(alc).steps[4].done, "the neutral turn-in counts")
_G.PlayerHasToy = function(id) return id == 279471 end
assert(S.State(alc).done, "Alcaz done once the toy is learned")
_G.PlayerHasToy = function() return false end
assert(alc.steps[4].where[1][1] == 1637, "Horde turns in at Orgrimmar")
faction = "Alliance"
assert(S.ByKey("alcaz_insignia").steps[4].where[1][1] == 1519, "Alliance turns in at Stormwind")
faction = "Horde"

-- 6h. The torch has no single completion quest: either version finishes it.
doneQuests = { [99267] = true }
assert(S.State(S.ByKey("night_watch_torch")).done, "torch done from its quest")
doneQuests = {}

-- 6j. Items unfinished secrets still need; finishing a secret lets its items go.
do
    S.SetSecretDone("ghost_katana", false)
    local ids, names = S.KeepItems()
    assert(ids[258734] and ids[264908] and ids[279450][1].need == 6, "katana, ring and insignia are kept")
    assert(names["ancient hilt"], "items without a known ID are kept by name")
    assert(ids[280612], "the torch is kept for Dawn Waker")
    S.SetSecretDone("ghost_katana", true)
    S.SetSecretDone("dawn_waker", true)
    ids, names = S.KeepItems()
    assert(not ids[258734] and not ids[264908] and not names["ancient hilt"], "finished secrets free their items")
    S.SetSecretDone("ghost_katana", false)
    S.SetSecretDone("dawn_waker", false)
end

-- 6i. Every step with coordinates points at a zone the arrow knows.
do
    local zfp = {}
    assert(loadfile(dir .. "/TradeData.lua"))("EZGG", zfp)
    for _, sec in ipairs(S.Catalog()) do
        for i, step in ipairs(sec.steps) do
            local pts = { step.where }
            for _, p in ipairs(step.allPoints or {}) do pts[#pts + 1] = p end
            for _, p in ipairs(pts) do
                assert(p[1], sec.key .. " step " .. i .. " has no zone")
                if p[2] then assert(zfp.ZONES[p[1][1]], sec.key .. " step " .. i .. ": arrow doesn't know " .. p[1][2]) end
            end
        end
    end
end

-- 7. Ta'shkal Hunter radar matches Corrupted Cat Figurine, Lonely Lantern & Ta'shkal in Hyjal!
_G.C_Map = { GetBestMapForUnit = function() return 2482 end } -- Mount Hyjal
local figHit = S.MatchSecretObject(nil, "Corrupted Cat Figurine")
assert(figHit and figHit[1] and figHit[1].secret == "tashkal", "Hunter in Hyjal auto-matches Corrupted Cat Figurine")
local lanHit = S.MatchSecretObject(660408, nil)
assert(lanHit and lanHit[1] and lanHit[1].secret == "tashkal", "Hunter in Hyjal auto-matches Lonely Lantern")
local catHit = S.MatchSecretMob(268231, "Ta'shkal")
assert(catHit and catHit[1] and catHit[1].badge == "TAME!", "Hunter in Hyjal auto-matches Ta'shkal with TAME! beacon")
local tash = S.ByKey("tashkal")
assert(tash.steps[1].allPoints and #tash.steps[1].allPoints == 8, "Ta'shkal Step 1 ships all 8 Felblood Scar figurine coords")

-- 8. Full UI build & render smoke test against REAL Theme.lua (catches missing Theme helpers!)
local function makeMockObj(kind, name)
    local o = { _shown = true, _w = 200, _h = 20, _scripts = {}, _text = "" }
    function o:SetSize(w, h) self._w, self._h = w, h end
    function o:SetWidth(w) self._w = w end
    function o:SetHeight(h) self._h = h end
    function o:GetWidth() return self._w end
    function o:GetHeight() return self._h end
    function o:GetStringWidth() return #self._text * 6 end
    function o:GetStringHeight() return 24 end
    function o:SetPoint() end
    function o:SetAllPoints() end
    function o:ClearAllPoints() end
    function o:SetFrameStrata() end
    function o:SetFrameLevel() end
    function o:GetFrameLevel() return 1 end
    function o:SetClampedToScreen() end
    function o:SetMovable() end
    function o:EnableMouse() end
    function o:EnableMouseWheel() end
    function o:RegisterForDrag() end
    function o:RegisterForClicks() end
    function o:SetScript(ev, fn) self._scripts[ev] = fn end
    function o:HookScript(ev, fn) self._scripts[ev] = fn end
    function o:Show() self._shown = true end
    function o:Hide() self._shown = false end
    function o:SetShown(v) self._shown = v and true or false end
    function o:IsShown() return self._shown end
    function o:SetEnabled(v) self._enabled = v end
    function o:Enable() self._enabled = true end
    function o:Disable() self._enabled = false end
    function o:IsEnabled() return self._enabled ~= false end
    function o:SetFontString(fs) self._fs = fs end
    function o:GetFontString() return self._fs end
    function o:SetNormalFontObject() end
    function o:SetHighlightFontObject() end
    function o:SetDisabledFontObject() end
    function o:SetAlpha() end
    function o:SetColorTexture() end
    function o:SetTexture() end
    function o:SetTexCoord() end
    function o:SetVertexColor() end
    function o:SetText(t) self._text = tostring(t or "") end
    function o:SetTextColor() end
    function o:SetJustifyH() end
    function o:SetWordWrap() end
    function o:SetScrollChild(c) self._child = c end
    function o:CreateTexture() return makeMockObj("Texture") end
    function o:CreateFontString() return makeMockObj("FontString") end
    if name then _G[name] = o end
    return o
end
_G.tinsert = table.insert
_G.UIParent = makeMockObj("Frame", "UIParent")
_G.UISpecialFrames = {}
_G.CreateFrame = function(kind, name) return makeMockObj(kind, name) end
local themeChunk, tErr = loadfile(dir .. "/Theme.lua")
assert(themeChunk, tErr)
themeChunk("EZGG", FP)
S.Show("excitable_slime")
S.Show("tashkal")
S.Show("cozy_sleeping_bag")
S.Show("dawn_waker")
S.Show("travelers_symbols")
assert(_G.EZGGSecretsFrame and _G.EZGGSecretsFrame:IsShown(), "Secrets window builds & opens cleanly with real Theme.lua")
assert(_G.EZGGSecretsFrame.sideBody and _G.EZGGSecretsFrame.stepBody, "Sidebar and step scroll bodies created cleanly")

print("OK: all Secrets unit tests passed!")
