-- Static bytecode linter for EZGG Lua files (LuaJIT 2.1 / Lua 5.1).
-- Walks every function & nested closure using LuaJIT's jit.util bytecode API to catch:
--   1. Accidental global writes (GSET) outside an explicit allowlist.
--   2. Unknown/misspelled global reads (GGET) outside Lua 5.1 stdlib & WoW Forever APIs.
--
-- Usage: luajit tools/lint-lua.lua addon/EZGG/*.lua

local jutil = require("jit.util")
local vmdef = require("jit.vmdef")
local bit   = require("bit")

local function setOf(list)
    local s = {}
    for _, v in ipairs(list) do s[v] = true end
    return s
end

-- Globals intentionally written by EZGG
local ALLOWED_GSET = setOf({
    "EZGG",
    "EZGGCharDB",
    "EZGGCollectedDB",
    "EZGGMarketDB", "EZGGLedgerDB", "EZGGAccountDB",
    "EZGG_OnAddonCompartmentClick",
    "SLASH_EZGG1",
    "SLASH_EZGG2",
    "SLASH_EZGG3",
})

-- Lua 5.1 standard library + WoW Forever 1.60.1 (Midnight 12.0) + optional companion globals
local ALLOWED_GGET = setOf({
    -- Lua 5.1 builtins
    "_G", "_VERSION", "assert", "collectgarbage", "dofile", "error", "getfenv",
    "getmetatable", "ipairs", "load", "loadfile", "loadstring", "module", "next",
    "pairs", "pcall", "print", "rawequal", "rawget", "rawset", "require", "select",
    "setfenv", "setmetatable", "tonumber", "tostring", "type", "unpack", "xpcall",
    "coroutine", "debug", "io", "math", "os", "package", "string", "table",
    "bit", "date", "time", "difftime", "tinsert", "tremove", "wipe", "strsplit",
    "strtrim", "strjoin", "format", "strmatch", "strfind", "gsub", "strlower", "strupper",
    "ceil", "floor", "abs", "min", "max", "mod", "random",

    -- Core WoW UI & frame globals
    "CreateFrame", "UIParent", "WorldFrame", "GameTooltip", "ItemRefTooltip", "GetMouseFoci", "GetMouseFocus", "MouseIsOver",
    "DEFAULT_CHAT_FRAME", "UISpecialFrames", "StaticPopupDialogs", "StaticPopup_Show",
    "StaticPopup_Hide", "SlashCmdList", "Enum", "Settings", "SettingsPanel", "WorldMapFrame",
    "InterfaceOptions_AddCategory", "ShowUIPanel", "HideUIPanel", "CloseSpecialWindows",
    "PlaySound", "PlaySoundFile", "PlayerHasToy", "SOUNDKIT", "ChatTypeInfo", "RaidWarningFrame",
    "RaidNotice_AddMessage", "Minimap", "MerchantFrame", "AuctionHouseFrame",
    "AuctionFrame", "QuestLogFrame", "QuestWatchFrame", "WatchFrame",
    "ObjectiveTrackerFrame", "QuestWatch_Update", "WatchFrame_Update",
    "QuestLog_OpenToQuest", "QuestLog_Update", "QuestLog_UpdateQuestDetails",
    "GetQuestUiMapID", "ToggleQuestLog", "AbandonQuest", "ChatEdit_InsertLink", "ChatFrame_OpenChat", "EditModeManagerFrame",
    "OKAY", "CANCEL", "YES", "NO", "CLOSE", "ACCEPT", "DECLINE", "NONE",
    "BACKPACK_CONTAINER", "NUM_BAG_SLOTS", "BANK_CONTAINER", "NUM_BANKBAGSLOTS",
    "REAGENTBANK_CONTAINER", "NUM_REAGENTBAG_SLOTS", "NUM_TOTAL_EQUIPPED_BAG_SLOTS",
    "BANK_PANEL_TAB_COUNT", "ITEM_QUALITY_COLORS", "RAID_CLASS_COLORS",

    -- C_* namespaces
    "C_AddOns", "C_Bank", "C_ChatInfo", "C_Container", "C_CurrencyInfo", "C_CVar",
    "C_EquipmentSet", "C_GossipInfo", "C_Item", "C_Macro", "C_Map", "C_Minimap", "C_MerchantFrame",
    "C_MountJournal", "C_NamePlate", "C_PetInfo", "C_QuestInfoSystem", "C_QuestLog", "C_Reputation",
    "C_Spell", "C_SpellBook", "C_StableInfo", "C_SuperTrack", "C_Timer", "C_TooltipInfo",
    "C_TradeSkillUI", "C_Traits", "C_ClassTalents", "C_UI", "C_VignetteInfo",
    "GetHitModifier", "GetCombatRatingBonus", "CR_HIT_RANGED", "GetCritChance", "GetRangedCritChance",
    "UnitRangedAttackPower", "UnitStat",
    "TooltipDataProcessor", "EventRegistry", "UiMapPoint", "CreateVector2D", "GetPlayerFacing",
    "ContainerFrameCombinedBags", "ContainerFrame_Update", "NUM_CONTAINER_FRAMES",
    "LE_PARTY_CATEGORY_INSTANCE", "INVSLOT_RANGED", "issecretvalue", "issecurevariable", "ERR_NOT_IN_GROUP",

    -- WoW API functions
    "hooksecurefunc", "geterrorhandler", "seterrorhandler", "securecall", "debugstack", "SendChatMessage",
    "InCombatLockdown", "IsLoggedIn", "GetTime", "GetBuildInfo", "GetLocale",
    "GetCursorPosition", "GetScreenWidth", "GetScreenHeight", "GetAddOnMetadata",
    "GetAddOnInfo", "IsAddOnLoaded",
    "GetCVar", "SetCVar", "GetCVarBool", "GetCVarDefault", "ConsoleExec", "ReloadUI",
    "IsShiftKeyDown", "IsControlKeyDown", "IsAltKeyDown", "IsModifierKeyDown",
    "IsMounted", "Dismount", "IsResting", "IsIndoors", "IsOutdoors", "IsSwimming",
    "IsFalling", "IsFlying", "IsFlyableArea", "IsInInstance", "IsInGroup", "IsInRaid", "IsInGuild",
    "UnitName", "UnitClass", "UnitRace", "UnitFactionGroup", "UnitLevel", "UnitSex",
    "UnitGUID", "UnitExists", "UnitIsDead", "UnitIsDeadOrGhost", "UnitIsGhost",
    "UnitIsEnemy", "UnitIsFriend", "UnitCanAttack", "UnitIsPlayer", "UnitIsUnit",
    "ItemLocation", "GetLootSlotInfo",
    "UnitIsTapDenied", "UnitAffectingCombat", "UnitClassification", "UnitCreatureType", "UnitReaction", "CanLootUnit", "UnitOnTaxi",
    "UnitCreatureFamily", "UnitPlayerControlled", "UnitInParty", "UnitInRaid",
    "UnitThreatSituation", "UnitDistanceSquared", "IsItemInRange", "CheckInteractDistance",
    "UnitHealth", "UnitHealthMax", "UnitPower", "UnitPowerMax", "UnitPowerType", "UnitXP", "UnitXPMax",
    "GetPetHappiness", "GetPetFoodTypes", "HasPetUI", "GetRealZoneText", "GetZoneText",
    "GetSubZoneText", "GetMinimapZoneText", "GetBindLocation", "GetInstanceInfo",
    "GetQuestResetTime", "C_DateAndTime", "DressUpItemLink",
    "InRepairMode", "PutItemInBackpack", "PutItemInBag", "ContainerIDToInventoryID", "GetMaxBattlefieldID", "MAX_BATTLEFIELD_QUEUES", "GetBattlefieldPortExpiration", "GetBattlefieldStatus", "GetLFGProposal", "FlashClientIcon", "LFGDungeonReadyDialog", "STATICPOPUP_NUMDIALOGS", "PVPReadyDialog", "GetWatchedFactionInfo", "SetWatchedFactionIndex", "IsXPUserDisabled", "GetMaxPlayerLevel", "UnitPosition", "MAX_PLAYER_LEVEL", "GetInboxHeaderInfo", "GetInboxInvoiceInfo",
    "GetRealmName", "GetNormalizedRealmName", "UnitFullName", "UnitNameUnmodified", "C_GameRules", "GetInventoryItemDurability", "GetTalentTabInfo", "GetNumTalentTabs", "GetNumTalents", "GetTalentInfo", "GetTalentLink", "GetPetFoodTypes", "LoggingCombat", "BreakUpLargeNumbers", "IsTradeskillTrainer", "time", "date",
    "C_AuctionHouse", "GetAuctionItemInfo", "GetNumAuctionItems", "QueryAuctionItems", "CanSendAuctionQuery",
    "EZGGMarketDB", "EZGGLedgerDB", "EZGGAccountDB",
    "GetItemInfo", "GetItemInfoInstant", "GetItemCount", "GetItemIcon", "GetItemQualityColor",
    "GetItemCooldown", "GetItemSpell", "IsEquippedItem",
    "GetInventoryItemID", "GetInventoryItemLink", "GetInventoryItemTexture", "GetInventorySlotInfo", "GetInventoryItemCooldown", "GetWeaponEnchantInfo", "UnitChannelInfo", "UnitCastingInfo", "GetBindingText",
    "GetCoinTextureString", "GetMoney", "GetMerchantNumItems", "GetMerchantItemInfo",
    "GetMerchantItemLink", "GetMerchantItemID", "GetMerchantItemCostInfo", "GetMerchantItemCostItem",
    "GetMerchantItemMaxStack", "BuyMerchantItem", "GetNumBuybackItems", "GetBuybackItemInfo",
    "GetBuybackItemLink", "BuybackItem", "UseContainerItem", "PickupContainerItem",
    "GetCursorInfo", "ClearCursor", "CursorHasItem", "EquipCursorItem",
    "PickupInventoryItem", "EquipItemByName",
    "GetContainerNumSlots", "GetContainerItemID", "GetContainerItemLink", "GetContainerItemInfo",
    "GetNumLootItems", "GetLootSourceInfo", "GetLootSlotLink", "LootSlot", "IsModifiedClick",
    "GetBindingKey", "SetBinding", "SaveBindings", "GetCurrentBindingSet", "RegisterStateDriver",
    "SetOverrideBinding", "SetOverrideBindingClick", "ClearOverrideBindings", "IsMouselooking", "CombatLogGetCurrentEventInfo",
    "GetProfessions", "GetProfessionInfo", "GetNumSkillLines", "GetSkillLineInfo",
    "GetSpellInfo", "GetSpellDescription", "GetSpellCooldown", "GetSpellTexture", "GetSpellSubtext",
    "GetNumSpellTabs", "GetSpellTabInfo", "GetSpellBookItemInfo", "GetSpellBookItemName",
    "PickupSpell", "PickupSpellBookItem", "BOOKTYPE_SPELL", "GetActionInfo", "PlaceAction",
    "IsPlayerSpell", "IsSpellKnown", "IsUsableSpell", "CastSpellByID", "CastSpellByName",
    "GetNumQuestLogEntries", "GetQuestLogTitle", "GetQuestLogIndexByID",
    "GetQuestLogLeaderBoard", "GetQuestLogSpecialItemInfo", "GetQuestLogRewardXP",
    "GetQuestDifficultyColor", "GetQuestTagInfo", "GetQuestLink", "GetQuestID", "GetTitleText", "IsQuestComplete",
    "IsQuestFlaggedCompleted", "SelectQuestLogEntry", "SetAbandonQuest",
    "QuestLogPushQuest", "GetQuestLogPushable", "GetNumQuestLeaderBoards", "ExpandQuestHeader",
    "GetRaidTargetIndex", "SetRaidTarget", "CanBeRaidTarget", "GetUnitSpeed",
    "GetNumMacros", "GetMacroIndexByName", "GetMacroInfo", "CreateMacro", "EditMacro",
    "DeleteMacro", "PickupMacro", "MAX_ACCOUNT_MACROS", "MAX_CHARACTER_MACROS",
    "GetNumFactions", "GetFactionInfo", "GetFactionInfoByID", "ExpandFactionHeader", "CollapseFactionHeader", "ReputationFrame", "DoEmote",

    -- Addon SavedVariables & optional companion globals
    "EZGG", "EZGGCharDB", "EZGGCollectedDB", "EZGG_OnAddonCompartmentClick",
    "LibStub", "LibQuestieDB", "Auctionator", "TomTom", "Questie_BaseFrame",
    "Questie", "QuestieDB", "ProfessionDB", "AddonCompartmentFrame",
})

local function opName(ins)
    local op = bit.band(ins, 0xff)
    return string.sub(vmdef.bcnames, op * 6 + 1, op * 6 + 6):gsub("%s+$", "")
end

local function inspectProto(fn, file, issues)
    local info = jutil.funcinfo(fn)
    if not info or not info.bytecodes then return end

    for pc = 1, info.bytecodes - 1 do
        local ins = jutil.funcbc(fn, pc)
        if ins then
            local op = opName(ins)
            if op == "GGET" or op == "GSET" then
                local d = bit.rshift(ins, 16)
                local name = jutil.funck(fn, -d - 1)
                if type(name) == "string" then
                    local pcInfo = jutil.funcinfo(fn, pc)
                    local line = (pcInfo and pcInfo.currentline) or info.linedefined or 0
                    if op == "GSET" then
                        if not ALLOWED_GSET[name] then
                            issues[#issues + 1] = string.format("%s:%d: unexpected global write (GSET) '%s'", file, line, name)
                        end
                    elseif op == "GGET" then
                        if not ALLOWED_GGET[name] then
                            issues[#issues + 1] = string.format("%s:%d: unknown global read (GGET) '%s'", file, line, name)
                        end
                    end
                end
            end
        end
    end

    -- Recurse into nested function prototypes in the GC constant table (negative indices).
    local k = -1
    while true do
        local v = jutil.funck(fn, k)
        if v == nil then break end
        if type(v) == "proto" then
            inspectProto(v, file, issues)
        end
        k = k - 1
    end
end

if #arg == 0 then
    io.stderr:write("Usage: luajit lint-lua.lua <file1.lua> [file2.lua ...]\n")
    os.exit(2)
end

-- Blizzard window openers. Called from addon code they show the window through the game's
-- window manager under EZGG's taint; the next window it opens (bank, vendor, mail) opens your
-- bags tainted and every bag right-click is blocked until /reload. C_Map.OpenWorldMap counts:
-- its WORLD_MAP_OPEN event is synchronous, so Blizzard's map code runs inside our call.
local WINDOW_OPENERS = {
    "C_Map%.OpenWorldMap", "ShowUIPanel", "HideUIPanel", "ToggleWorldMap", "OpenWorldMap",
    "ToggleQuestLog", "QuestLog_OpenToQuest", "QuestMapFrame_OpenToQuestDetails",
    "CloseAllWindows", "ToggleFrame", "WorldMapFrame:Show", "WorldMapFrame:Hide",
    "QuestLogFrame:Show", "QuestLogFrame:Hide",
}

-- The same, matched by function name however it's reached (an alias like `local T = C_TradeSkillUI`
-- then `T.OpenTradeSkill`, or `pcall(T.OpenRecipe, id)`). Opening a profession window from addon
-- code was the cause of "EZGG tried to call UseContainerItem()": the queue's Craft button opened it.
local WINDOW_OPENER_NAMES = {
    "OpenTradeSkill", "OpenRecipe", "CloseTradeSkill", "ShowUIPanel", "HideUIPanel",
    "OpenAllBags", "CloseAllBags", "ToggleAllBags", "ToggleBackpack", "OpenBag", "CloseBag", "ToggleBag",
    "OpenToCategory",
}

local function inspectSource(path, issues)
    local fh = io.open(path, "r")
    if not fh then return end
    local lineNum = 0
    for line in fh:lines() do
        lineNum = lineNum + 1
        local code = line:gsub("%-%-.*$", "")
        for _, pat in ipairs(WINDOW_OPENERS) do
            if code:find("[^%w_.:]" .. pat .. "[%s,)(]") or code:find("^" .. pat .. "[%s,)(]") then
                issues[#issues + 1] = string.format("%s:%d: opens a Blizzard window from addon code (%s): taints the window manager and later blocks bag clicks", path, lineNum, (pat:gsub("%%", "")))
            end
        end
        for _, name in ipairs(WINDOW_OPENER_NAMES) do
            local at = code:find("%f[%w_]" .. name .. "%s*[,)(]")
            if at and not code:find("function%s+[%w_.:]*" .. name .. "%s*%(") then
                issues[#issues + 1] = string.format("%s:%d: opens or closes a Blizzard window from addon code (%s): taints the window manager and later blocks bag clicks", path, lineNum, name)
            end
        end
        -- Lua 5.1 trap: `local ok, val = cond and pcall(...)` truncates pcall's return values to 1 (val is always nil!).
        if code:find("local%s+[%w_]+%s*,%s*[%w_]+%s*=.*and%s+pcall%s*%(") then
            issues[#issues + 1] = string.format("%s:%d: multi-return truncated by 'and pcall(...)' (second local will always be nil!)", path, lineNum)
        end
    end
    fh:close()
end

local allIssues = {}
local checked = 0
for _, path in ipairs(arg) do
    local fn, err = loadfile(path)
    if not fn then
        allIssues[#allIssues + 1] = string.format("%s: syntax error: %s", path, tostring(err))
    else
        checked = checked + 1
        inspectProto(fn, path, allIssues)
        inspectSource(path, allIssues)
    end
end

if #allIssues > 0 then
    for _, msg in ipairs(allIssues) do
        io.stderr:write("LINT: " .. msg .. "\n")
    end
    io.stderr:write(string.format("Found %d lint issue(s) across %d file(s).\n", #allIssues, checked))
    os.exit(1)
end

print(string.format("%d Lua files passed static global/lint checks cleanly.", checked))
