-- EZGG: /ezgg debug party. Which addon makes the game say "You aren't in a party."?
-- The game answers a message sent to a group channel (party, raid, instance) while you aren't
-- in one with that line, but never says who sent it. While this is on, every send to a group
-- channel is noted with the addon that made it (from the call stack), and when the line shows
-- up EZGG names the senders from the last few seconds. Off until you turn it on; a /reload
-- turns it off. Nothing is saved.
local _, FP = ...
local PW = {}
FP.PartyWatch = PW

local WINDOW = 3     -- seconds before the error that count as "just before"
local KEEP = 30      -- sends remembered
local GROUP_CH = { PARTY = true, RAID = true, INSTANCE_CHAT = true, RAID_WARNING = true }

PW.on = false
PW.sends = {}
local hooked = false

local function now() return (GetTime and GetTime()) or 0 end

local function plainString(v)
    if type(v) ~= "string" then return nil end
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end

-- The addon folder of the code that called the send, from the call stack. Frames inside
-- this file are skipped, so EZGG is named only when another EZGG file sent the message.
function PW.CallerAddon(stack)
    stack = stack or (debugstack and debugstack(2, 16, 0)) or ""
    for line in stack:gmatch("[^\n]+") do
        local addon, file = line:match("AddOns[/\\]([^/\\]+)[/\\]([^:%]\"]+)")
        if addon and not (addon == "EZGG" and file == "PartyWatch.lua") then return addon end
    end
    return "unknown (game code or a macro)"
end

function PW.Note(kind, prefix, channel, stack)
    if not PW.on then return end
    channel = plainString(channel)
    if not (channel and GROUP_CH[channel:upper()]) then return end
    local grouped = IsInGroup and IsInGroup() or false
    local list = PW.sends
    list[#list + 1] = { t = now(), kind = kind, prefix = plainString(prefix) or "?",
                        channel = channel:upper(), addon = PW.CallerAddon(stack), grouped = grouped }
    while #list > KEEP do table.remove(list, 1) end
end

local function hookSends()
    if hooked or not hooksecurefunc then return end
    hooked = true
    local CI = C_ChatInfo
    if CI and CI.SendAddonMessage then
        pcall(hooksecurefunc, CI, "SendAddonMessage", function(prefix, _, channel) PW.Note("addon", prefix, channel) end)
    end
    if CI and CI.SendAddonMessageLogged then
        pcall(hooksecurefunc, CI, "SendAddonMessageLogged", function(prefix, _, channel) PW.Note("addon", prefix, channel) end)
    end
    if CI and CI.SendChatMessage then
        pcall(hooksecurefunc, CI, "SendChatMessage", function(_, channel) PW.Note("chat", "chat", channel) end)
    end
    if SendChatMessage then
        pcall(hooksecurefunc, "SendChatMessage", function(_, channel) PW.Note("chat", "chat", channel) end)
    end
end

function PW.IsNotInGroupLine(msg)
    msg = plainString(msg)
    if not msg then return false end
    if ERR_NOT_IN_GROUP and msg == ERR_NOT_IN_GROUP then return true end
    return msg:find("aren't in a party", 1, true) ~= nil or msg:find("not in a party", 1, true) ~= nil
end

-- The line appeared: name the senders from the last few seconds.
function PW.Report()
    local t, seen, found = now(), {}, 0
    for i = #PW.sends, 1, -1 do
        local s = PW.sends[i]
        if t - s.t > WINDOW then break end
        local key = s.addon .. "\031" .. s.prefix .. "\031" .. s.channel
        if not seen[key] then
            seen[key] = true
            found = found + 1
            FP:Print(string.format("|cffffd240Party check:|r %s sent %s to %s%s.",
                s.addon, s.kind == "chat" and "a chat message" or ("an addon message (" .. s.prefix .. ")"),
                s.channel:lower(), s.grouped and "" or " while you weren't in a group"))
        end
    end
    if found == 0 then
        FP:Print("|cffffd240Party check:|r no addon sent a group message just before that. It came from a game action, like a ready check, a loot setting or a /p you typed.")
    end
end

local function onSystem(_, msg)
    if PW.on and PW.IsNotInGroupLine(msg) then PW.Report() end
end
FP:On("CHAT_MSG_SYSTEM", onSystem)
FP:On("UI_ERROR_MESSAGE", function(_, _, msg) onSystem(nil, msg) end)

function PW.Toggle()
    PW.on = not PW.on
    if PW.on then
        hookSends()
        PW.sends = {}
        FP:Print("|cff33f29eParty check on.|r When \"You aren't in a party\" appears, EZGG names the addon that caused it. /reload or /ezgg debug party turns it off.")
    else
        FP:Print("Party check off.")
    end
    return PW.on
end
