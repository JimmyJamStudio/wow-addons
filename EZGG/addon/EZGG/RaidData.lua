-- Raid readiness data: enchant ladders per spec and ammunition tiers. See docs/RAID.md
-- for sources. EZGG reads the enchant field of an equipped item's link (the permanent
-- SpellItemEnchantment ID) and finds it in the slot's ladder.
local _, FP = ...
local D = {}
FP.RaidData = D

---------------------------------------------------------------------------
-- Permanent enchants: key -> { enchant ID, label, where it comes from, group }
-- IDs were read from Wowhead Forever spell pages ("Enchant Item: ... (id)"), December
-- 2026. Several IDs are shared between slots (1887 is +7 Agility on bracers, gloves and
-- boots), so a ladder only ever compares IDs within one slot. Forever reused 1892 and 1893
-- for chest +10 Stamina and +10 Intellect, and gave gloves Greater Agility and Strength
-- (+10) new IDs. Every Enchanting ID here was also checked against the Forever client's
-- recipe data in libs/LibProfessionDB (its enchantId field), and arcanums, armor kits and
-- shoulder enchants against its enchant records, December 2026 (tools/test-raid.lua keeps
-- checking). Scopes and the shield spike aren't in that data.
---------------------------------------------------------------------------
local ENCH, LW, ENG = "Enchanting", "Leatherworking", "Engineering"
local DM = "Dire Maul (Shen'dralar)"
local LIBRAM = "Libram quest, Burning Steppes"
local E = {
    -- Bracers
    br_str9  = { 1885, "Superior Strength (+9)", ENCH, "wrist" },
    br_str7  = { 927,  "Greater Strength (+7)", ENCH, "wrist" },
    br_agi9  = { 7656, "Superior Agility (+9)", ENCH, "wrist" },
    br_agi7  = { 1887, "Greater Agility (+7)", ENCH, "wrist" },
    br_sta9  = { 1886, "Superior Stamina (+9)", ENCH, "wrist" },
    br_sta7  = { 929,  "Greater Stamina (+7)", ENCH, "wrist" },
    br_int9  = { 1901, "Superior Intellect (+9)", ENCH, "wrist" },
    br_int7  = { 1883, "Greater Intellect (+7)", ENCH, "wrist" },
    br_spi9  = { 1884, "Superior Spirit (+9)", ENCH, "wrist" },
    br_mp5   = { 2565, "Mana Regeneration (4 mp5)", ENCH, "wrist" },
    br_heal24 = { 2566, "Healing Power (+24)", ENCH, "wrist" },
    br_heal16 = { 8209, "Lesser Healing Power (+16)", ENCH, "wrist" },
    br_def9  = { 8214, "Superior Deflection (+9 Defense)", ENCH, "wrist" },
    br_def7  = { 923,  "Deflection (+7 Defense)", ENCH, "wrist" },
    br_sp16  = { 7665, "Greater Spellpower (+16)", ENCH, "wrist" },
    -- Chest
    ch_stats4 = { 1891, "Greater Stats (+4 all)", ENCH, "chest" },
    ch_stats3 = { 928,  "Stats (+3 all)", ENCH, "chest" },
    ch_sta10  = { 1892, "Major Stamina (+10)", ENCH, "chest" },
    ch_int10  = { 1893, "Major Intellect (+10)", ENCH, "chest" },
    ch_sta8   = { 908,  "Superior Stamina (+8)", ENCH, "chest" },
    ch_int8   = { 913,  "Superior Intellect (+8)", ENCH, "chest" },
    -- Gloves
    gl_agi15 = { 2564, "Superior Agility (+15)", ENCH, "hands" },
    gl_agi10 = { 8206, "Greater Agility (+10)", ENCH, "hands" },
    gl_agi7  = { 1887, "Agility (+7)", ENCH, "hands" },
    gl_str15 = { 2563, "Superior Strength (+15)", ENCH, "hands" },
    gl_str10 = { 8207, "Greater Strength (+10)", ENCH, "hands" },
    gl_str7  = { 927,  "Strength (+7)", ENCH, "hands" },
    gl_haste = { 931,  "Minor Haste (+1%)", ENCH, "hands" },
    gl_heal  = { 2617, "Healing Power (+35)", ENCH, "hands" },
    gl_fire  = { 2616, "Fire Power (+20)", ENCH, "hands" },
    gl_frost = { 2615, "Frost Power (+20)", ENCH, "hands" },
    gl_shadow = { 2614, "Shadow Power (+20)", ENCH, "hands" },
    gl_arcane = { 7647, "Arcane Power (+20)", ENCH, "hands" },
    gl_holy  = { 7646, "Holy Power (+20)", ENCH, "hands" },
    gl_nature = { 8213, "Natural Power (+20)", ENCH, "hands" },
    gl_threat = { 2613, "Threat (+2%)", ENCH, "hands" },
    -- Boots
    bt_agi7  = { 1887, "Greater Agility (+7)", ENCH, "feet" },
    bt_agi5  = { 904,  "Agility (+5)", ENCH, "feet" },
    bt_sta7  = { 929,  "Greater Stamina (+7)", ENCH, "feet" },
    bt_sta5  = { 852,  "Stamina (+5)", ENCH, "feet" },
    bt_spi5  = { 851,  "Spirit (+5)", ENCH, "feet" },
    bt_speed = { 8737, "Speed (+8% run speed)", ENCH .. ", Honored with your supply faction", "feet" },
    bt_minspeed = { 911, "Minor Speed", ENCH, "feet" },
    -- Cloak
    cl_dodge  = { 2622, "Dodge (+1%)", ENCH, "back" },
    cl_armor70 = { 1889, "Superior Defense (+70 armor)", ENCH, "back" },
    cl_armor60 = { 884,  "Greater Defense (+60 armor)", ENCH, "back" },
    cl_agi5   = { 7667, "Agility (+5)", ENCH, "back" },
    cl_agi3   = { 849,  "Lesser Agility (+3)", ENCH, "back" },
    cl_res5   = { 1888, "Greater Resistance (+5 all)", ENCH, "back" },
    -- Necklace (new in Forever)
    nk_str  = { 856,  "Strength (+5)", ENCH, "neck" },
    nk_agi  = { 904,  "Agility (+5)", ENCH, "neck" },
    nk_def  = { 925,  "Deflection (+5 Defense)", ENCH, "neck" },
    nk_heal = { 8219, "Healing Power (+11)", ENCH, "neck" },
    nk_sp   = { 8218, "Spell Power (+6)", ENCH, "neck" },
    -- Shield and held off-hand
    sh_sta9  = { 1886, "Greater Stamina (+9)", ENCH, "shield" },
    sh_spi9  = { 1890, "Superior Spirit (+9)", ENCH, "shield" },
    sh_block = { 863,  "Lesser Block (+2%)", ENCH, "shield" },
    sh_spike = { 1704, "Thorium Shield Spike", "Blacksmithing", "shield" },
    oh_wis   = { 7661, "Wisdom (+6 Int, +5 Spi)", ENCH, "oh" },
    oh_int9  = { 7659, "Superior Intellect (+9)", ENCH, "oh" },
    oh_spi12 = { 7660, "Excellent Spirit (+12)", ENCH, "oh" },
    sh_crit  = { 7664, "Critical Strike", ENCH, "shield" },
    -- One-hand weapons (also go on two-handers)
    wp_crusader = { 1900, "Crusader", ENCH, "mh" },
    wp_agi15  = { 2564, "Agility (+15)", ENCH, "mh" },
    wp_str15  = { 2563, "Strength (+15)", ENCH, "mh" },
    wp_sp30   = { 2504, "Spell Power (+30)", ENCH, "mh" },
    wp_heal55 = { 2505, "Healing Power (+55)", ENCH, "mh" },
    wp_int22  = { 2568, "Mighty Intellect (+22)", ENCH, "mh" },
    wp_spi22  = { 2567, "Mighty Spirit (+22)", ENCH, "mh" },
    wp_life   = { 1898, "Lifestealing", ENCH, "mh" },
    wp_fiery  = { 803,  "Fiery Weapon", ENCH, "mh" },
    wp_dmg5   = { 1897, "Superior Striking (+5)", ENCH, "mh" },
    wp_dmg4   = { 805,  "Greater Striking (+4)", ENCH, "mh" },
    wp_insight = { 8216, "Insight", ENCH, "mh" },
    wp_recovery = { 8721, "Recovery", ENCH, "mh" },
    wp_revelation = { 8217, "Revelation", ENCH, "mh" },
    -- Two-hand weapons
    tw_agi25  = { 2646, "Agility (+25)", ENCH, "2h" },
    tw_str25  = { 8215, "Strength (+25)", ENCH, "2h" },
    tw_dmg9   = { 1896, "Superior Impact (+9)", ENCH, "2h" },
    tw_sp55   = { 8211, "Mighty Spell Power (+55)", ENCH, "2h" },
    tw_heal100 = { 8212, "Mighty Healing Power (+100)", ENCH, "2h" },
    tw_sp65   = { 7662, "Spellblasting (+65)", ENCH, "2h" },
    tw_int9   = { 1904, "Major Intellect (+9)", ENCH, "2h" },
    tw_spi9   = { 1903, "Major Spirit (+9)", ENCH, "2h" },
    tw_agi15  = { 2618, "Lesser Agility (+15)", ENCH, "2h" },
    -- Head and legs: arcanums
    ar_rapid = { 2543, "Arcanum of Rapidity (+1% haste)", DM, "head" },
    ar_focus = { 2544, "Arcanum of Focus (+8 spell power)", DM, "head" },
    ar_prot  = { 2545, "Arcanum of Protection (+1% dodge)", DM, "head" },
    ar_vstr  = { 1506, "Lesser Arcanum of Voracity (+8 Str)", LIBRAM, "head" },
    ar_vsta  = { 1507, "Lesser Arcanum of Voracity (+8 Sta)", LIBRAM, "head" },
    ar_vagi  = { 1508, "Lesser Arcanum of Voracity (+8 Agi)", LIBRAM, "head" },
    ar_vint  = { 1509, "Lesser Arcanum of Voracity (+8 Int)", LIBRAM, "head" },
    ar_vspi  = { 1510, "Lesser Arcanum of Voracity (+8 Spi)", LIBRAM, "head" },
    ar_rum   = { 1483, "Lesser Arcanum of Rumination (+150 mana)", LIBRAM, "head" },
    ar_con   = { 1503, "Lesser Arcanum of Constitution (+100 health)", LIBRAM, "head" },
    ar_ten   = { 1504, "Lesser Arcanum of Tenacity (+125 armor)", LIBRAM, "head" },
    -- Armor kits (chest, legs, hands, feet)
    kit_wild     = { 8719, "Wild Leather Armor Kit (+10 Sta, +4 Def)", LW .. " 300", "kit" },
    kit_core     = { 2503, "Core Armor Kit (+3 Defense)", LW, "kit" },
    kit_rugged   = { 8490, "Rugged Armor Kit (+5 Sta, +40 armor)", LW, "kit" },
    kit_forceful = { 8491, "Forceful Rugged Armor Kit (+40 armor, +10 AP)", LW .. " 235", "kit" },
    kit_mystic   = { 8492, "Mystic Rugged Armor Kit (+40 armor, +6 spell power)", LW .. " 235", "kit" },
    -- Shoulders: items only, no Enchanting formula
    sd_chrom  = { 2488, "Chromatic Mantle of the Dawn (+5 all resist)", "Argent Dawn, Exalted", "shoulder" },
    sd_flame  = { 2483, "Flame Mantle of the Dawn (+5 fire resist)", "Argent Dawn, Revered", "shoulder" },
    sd_zgmight = { 2606, "Zandalar Signet of Might (+30 AP)", "Zandalar Tribe", "shoulder" },
    sd_zgmojo  = { 2605, "Zandalar Signet of Mojo (+18 spell power)", "Zandalar Tribe", "shoulder" },
    sd_zgseren = { 2604, "Zandalar Signet of Serenity (+33 healing)", "Zandalar Tribe", "shoulder" },
    sd_scmight = { 2717, "Might of the Scourge", "Argent Dawn", "shoulder" },
    sd_scpower = { 2721, "Power of the Scourge", "Argent Dawn", "shoulder" },
    sd_scres   = { 2715, "Resilience of the Scourge", "Argent Dawn", "shoulder" },
    sd_scfort  = { 2716, "Fortitude of the Scourge", "Argent Dawn", "shoulder" },
    -- Ranged scopes
    sc_sniper  = { 664,  "Sniper Scope (+7 damage)", ENG, "ranged" },
    sc_deadly  = { 663,  "Deadly Scope (+5 damage)", ENG, "ranged" },
    sc_biznicks = { 2523, "Biznicks 247x128 Accurascope (+3% hit)", ENG, "ranged" },
    sc_saft    = { 8720, "SAF-T Ultra Precision Scope (+2% crit)", ENG, "ranged" },
}
D.ENCHANTS = E

-- Which enchant groups can sit on each inventory slot.
D.SLOT_GROUPS = {
    [1] = { "head" }, [2] = { "neck" }, [3] = { "shoulder" }, [5] = { "chest", "kit" },
    [7] = { "head", "kit" }, [8] = { "feet", "kit" }, [9] = { "wrist" }, [10] = { "hands", "kit" },
    [15] = { "back" }, [16] = { "mh", "2h" }, [17] = { "shield", "oh", "mh" }, [18] = { "ranged" },
}

-- Name of an enchant ID as it would be on that slot, or nil.
function D.EnchantLabel(slot, id)
    if not id then return nil end
    local groups = D.SLOT_GROUPS[slot] or {}
    for _, g in ipairs(groups) do
        for _, e in pairs(E) do
            if e[1] == id and e[4] == g then return e[2] end
        end
    end
    return nil
end

---------------------------------------------------------------------------
-- Ladders. A ladder lists tiers best first; a tier is a key or a list of equally good
-- keys. Three tiers read Best / Good / Budget, two read Best / Budget.
-- Best picks follow the Icy Veins Forever "Best Enchants" tables and the Wowhead Forever
-- enchant guides; lower tiers are their Affordable sets or the next rank of the same stat.
---------------------------------------------------------------------------
local wristStr  = { "br_str9", "br_str7" }
local wristAgi  = { "br_agi9", "br_agi7" }
local wristSP   = { "br_sp16", "br_heal16" }
local wristHeal = { "br_heal24", "br_heal16" }
local chestStats = { "ch_stats4", "ch_stats3" }
local chestCaster = { "kit_mystic", "ch_int10" }
local handsAgi  = { "gl_agi15", "gl_agi10", "gl_agi7" }
local handsStr  = { "gl_str15", "gl_str10", "gl_str7" }
local feetAgi   = { "bt_agi7", "bt_agi5" }
local feetSpeed = { "bt_speed", "bt_minspeed" }
local backAgi   = { "cl_agi5", "cl_agi3" }
local backCaster = { "cl_res5", "cl_armor60" }
local neckStr, neckAgi = { "nk_str" }, { "nk_agi" }
local neckSP, neckHeal = { "nk_sp" }, { "nk_heal" }
local caster1h = { { "wp_revelation", "wp_sp30" } }
local caster2h = { "tw_sp65", "tw_sp55" }
local healer1h = { "wp_insight", "wp_heal55" }
local healer2h = { { "tw_heal100", "wp_insight" } }
local wisdom = { { "oh_wis", "oh_int9", "oh_spi12" } }
local shoulderTank = { "sd_chrom", "sd_flame" }
local healerShield = { "sh_spi9", "sh_sta9" }

local function rogue(name, tree, feet)
    return { name = name, tree = tree, role = "Agility", enchants = {
        head = { "ar_vagi", "ar_rapid" }, legs = { "ar_vagi", "ar_rapid" }, neck = neckAgi,
        back = backAgi, chest = chestStats, wrist = wristAgi, hands = handsAgi, feet = feet,
        mh = { one = { "wp_crusader", "wp_agi15" } }, oh = { weapon = { "wp_crusader", "wp_agi15" } },
    } }
end

-- Hunter scope, boots and legs also follow a hunter raid list shared by players (Dec 2026):
-- SAF-T or Biznicks over Sniper, Minor Speed as good as +7 Agility on boots, and a
-- Forceful Rugged Armor Kit as the budget leg option.
local hunterScope = { { "sc_saft", "sc_biznicks" }, "sc_sniper", "sc_deadly" }
local function hunter(name, tree, role, melee1h)
    return { name = name, tree = tree, role = role, enchants = {
        head = { "ar_vagi", "ar_rapid" }, legs = { "ar_vagi", "ar_rapid", "kit_forceful" }, neck = neckAgi,
        back = backAgi, chest = chestStats, wrist = wristAgi, hands = handsAgi,
        feet = { { "bt_agi7", "bt_speed", "bt_minspeed" }, "bt_agi5" },
        mh = { one = melee1h, two = { "tw_agi25", "tw_agi15" } }, oh = { weapon = { "wp_agi15" } },
        ranged = hunterScope,
    } }
end

local function mage(name, tree, hands, chest, shoulder)
    return { name = name, tree = tree, role = "Caster", enchants = {
        head = { "ar_focus" }, legs = { "ar_focus", "kit_mystic" }, shoulder = shoulder,
        neck = neckSP, back = backCaster, chest = chest or chestCaster, wrist = wristSP,
        hands = hands, feet = { { "kit_mystic", "bt_speed" } },
        mh = { one = caster1h, two = caster2h }, oh = { holdable = wisdom },
    } }
end

local function warlock(name, tree, hands)
    return { name = name, tree = tree, role = "Caster", enchants = {
        head = { "ar_focus" }, legs = { "ar_focus", "kit_mystic" }, neck = neckSP,
        back = backCaster, chest = chestCaster, wrist = wristSP, hands = hands,
        feet = { { "bt_speed", "kit_mystic" } },
        mh = { one = caster1h, two = caster2h }, oh = { holdable = wisdom },
    } }
end

-- Specs per class, in talent-tree order. tree = the talent tab that marks the spec; role =
-- the consumable kit (see Raid.lua). Where two plans share a tree, the first is the default.
D.SPECS = {
    WARRIOR = {
        { name = "Arms", tree = 1, role = "Strength", enchants = {
            head = { "ar_rapid", "ar_vstr" }, legs = { "ar_rapid", { "ar_vstr", "kit_forceful" } },
            neck = neckStr, back = backAgi, chest = chestStats, wrist = wristStr, hands = handsStr,
            feet = feetSpeed, mh = { two = { "wp_crusader", "tw_str25" }, one = { "wp_crusader", "wp_str15" } },
        } },
        { name = "Fury", tree = 2, role = "Strength", enchants = {
            head = { "ar_rapid", "ar_vstr" }, legs = { "ar_rapid", "ar_vstr" },
            neck = neckStr, back = backAgi, chest = chestStats, wrist = wristStr, hands = handsStr,
            feet = feetSpeed, mh = { one = { "wp_crusader", "wp_str15" }, two = { "wp_crusader", "tw_str25" } },
            oh = { weapon = { "wp_crusader", "wp_str15" } },
        } },
        { name = "Protection", tree = 3, role = "Tank", enchants = {
            head = { { "ar_vsta", "ar_vagi", "ar_vstr" }, "ar_con" },
            legs = { { "kit_wild", "ar_vsta", "ar_vstr" }, "ar_con" },
            shoulder = shoulderTank, neck = { { "nk_def", "nk_agi", "nk_str" } },
            back = { { "cl_armor70", "cl_agi5" }, "cl_armor60" },
            chest = { { "kit_wild", "ch_stats4" }, "ch_stats3" },
            wrist = { { "br_sta9", "br_str9" }, { "br_sta7", "br_str7" } },
            hands = { { "kit_wild", "gl_str15" }, { "kit_rugged", "kit_forceful", "gl_str10" } },
            feet = { { "kit_wild", "bt_speed" }, "bt_minspeed" },
            mh = { one = { "wp_crusader", "wp_recovery" } },
            oh = { shield = { { "sh_sta9", "sh_spike" }, "sh_block" } },
        } },
    },
    ROGUE = {
        rogue("Assassination", 1, { "bt_speed", { "bt_agi7", "bt_minspeed" } }),
        rogue("Combat", 2, { "bt_speed", { "bt_agi7", "bt_minspeed" } }),
        rogue("Subtlety", 3, { { "bt_speed", "bt_agi7" }, "bt_minspeed" }),
    },
    HUNTER = {
        hunter("Beast Mastery", 1, "Ranged", { "wp_agi15" }),
        hunter("Marksmanship", 2, "Ranged", { "wp_agi15" }),
        hunter("Survival", 3, "Survival", { "wp_crusader", "wp_agi15" }),
    },
    DRUID = {
        { name = "Balance", tree = 1, role = "Caster", enchants = {
            head = { "ar_focus" }, legs = { { "ar_focus", "kit_mystic" } }, neck = neckSP,
            back = backCaster, chest = chestCaster, wrist = wristSP,
            hands = { "gl_arcane", "gl_nature" }, feet = { "kit_mystic" },
            mh = { one = caster1h, two = caster2h }, oh = { holdable = wisdom },
        } },
        { name = "Feral Cat", tree = 2, role = "Agility", enchants = {
            head = { "ar_vagi" }, legs = { "ar_vagi" }, neck = neckAgi, back = backAgi,
            chest = chestStats, wrist = wristAgi, hands = handsStr, feet = feetAgi,
            mh = { two = { "tw_dmg9", { "tw_agi25", "tw_str25" } }, one = { "wp_agi15" } },
        } },
        { name = "Feral Bear", tree = 2, role = "Tank", enchants = {
            head = { { "ar_vagi", "ar_vsta" } }, legs = { { "kit_wild", "kit_rugged", "ar_vagi" } },
            neck = { { "nk_def", "nk_agi" } }, back = { { "cl_armor70", "cl_agi5" }, "cl_armor60" },
            chest = { { "kit_wild", "kit_rugged", "ch_stats4" }, "ch_stats3" },
            wrist = { { "br_def9", "br_agi9" }, { "br_def7", "br_agi7" } }, hands = handsStr,
            feet = { { "kit_wild", "kit_rugged", "bt_agi7" }, "bt_agi5" },
            mh = { two = { "wp_crusader", "wp_recovery" }, one = { "wp_crusader", "wp_recovery" } },
        } },
        { name = "Restoration", tree = 3, role = "Healer", enchants = {
            head = { { "ar_vint", "ar_vspi" }, "ar_focus" }, legs = { { "ar_vint", "ar_vspi" }, "ar_focus" },
            neck = { "nk_heal", "nk_sp" }, back = backCaster, chest = { "ch_stats4", "kit_mystic" },
            wrist = wristHeal, hands = { { "gl_heal", "kit_mystic" } }, feet = { "bt_speed", "bt_spi5" },
            mh = { one = healer1h, two = healer2h }, oh = { holdable = wisdom },
        } },
    },
    SHAMAN = {
        { name = "Elemental", tree = 1, role = "Caster", enchants = {
            head = { "ar_focus" }, legs = { "ar_focus", "kit_mystic" }, neck = neckSP,
            back = backCaster, chest = chestCaster, wrist = wristSP, hands = { "gl_nature", "kit_mystic" },
            feet = { "kit_mystic" }, mh = { one = caster1h, two = caster2h }, oh = { holdable = wisdom },
        } },
        { name = "Enhancement", tree = 2, role = "Strength", enchants = {
            head = { "ar_rapid", "ar_vstr" }, legs = { "ar_rapid", "ar_vstr" }, neck = neckStr,
            back = backAgi, chest = chestStats, wrist = wristStr, hands = { "gl_haste", "gl_str10" },
            feet = feetAgi, mh = { two = { "wp_crusader", "tw_str25" }, one = { "wp_crusader", "wp_str15" } },
            oh = { weapon = { "wp_crusader", "wp_str15" } },
        } },
        { name = "Restoration", tree = 3, role = "Healer", enchants = {
            head = { "ar_focus", { "ar_vint", "ar_vspi" } }, legs = { "ar_focus", { "ar_vint", "ar_vspi" } },
            neck = neckHeal, back = backCaster, chest = { { "ch_stats4", "kit_mystic" }, "ch_stats3" },
            wrist = wristHeal, hands = { { "gl_haste", "kit_mystic" } }, feet = { "bt_speed", "bt_spi5" },
            mh = { one = healer1h, two = healer2h }, oh = { shield = healerShield, holdable = wisdom },
        } },
    },
    PALADIN = {
        { name = "Holy", tree = 1, role = "Healer", enchants = {
            head = { "ar_focus" }, legs = { "ar_focus" }, neck = neckHeal, back = backCaster,
            chest = { "ch_int10", "kit_mystic" }, wrist = wristHeal, hands = { "kit_mystic", "gl_haste" },
            feet = feetSpeed, mh = { one = { "wp_revelation", "wp_heal55" }, two = { "tw_heal100", "wp_revelation" } },
            oh = { shield = healerShield, holdable = wisdom },
        } },
        { name = "Protection", tree = 2, role = "Tank", enchants = {
            head = { "ar_focus", "kit_mystic" }, legs = { "ar_focus", "kit_mystic" }, shoulder = shoulderTank,
            neck = { { "nk_def", "nk_sp" } }, back = { { "cl_agi5", "cl_armor70" }, "cl_armor60" },
            chest = { { "ch_stats4", "kit_mystic" }, "ch_stats3" },
            wrist = { { "br_def9", "br_sp16" }, "br_def7" }, hands = { { "kit_mystic", "gl_holy" } },
            feet = { "kit_mystic" }, mh = { one = { "wp_crusader" } },
            oh = { shield = { "sh_spike", "sh_block" } },
        } },
        { name = "Retribution", tree = 3, role = "Strength", enchants = {
            head = { "ar_rapid", "ar_vstr" }, legs = { "ar_rapid", "ar_vstr" },
            neck = { { "nk_sp", "nk_str" } }, back = backAgi, chest = chestStats,
            wrist = { { "br_sp16", "br_str9" }, "br_str7" }, hands = handsStr,
            feet = { { "kit_mystic", "bt_speed" } },
            mh = { two = { "wp_crusader", "tw_str25" }, one = { "wp_crusader", "wp_str15" } },
        } },
        { name = "Shockadin", tree = 3, role = "Caster", enchants = {
            head = { { "ar_rapid", "ar_focus" } }, legs = { { "ar_rapid", "ar_focus" } }, neck = neckSP,
            back = backAgi, chest = chestStats, wrist = { "br_sp16" }, hands = { "gl_holy" },
            feet = { "kit_mystic" }, mh = { two = caster2h, one = { "wp_sp30" } },
        } },
    },
    MAGE = {
        mage("Arcane", 1, { "kit_mystic" }, nil, { "sd_chrom" }),
        mage("Fire", 2, { { "kit_mystic", "gl_haste" } }, nil, { "sd_chrom" }),
        mage("Frost", 3, { { "gl_frost", "kit_mystic" } }, { { "ch_int10", "kit_mystic" } }),
    },
    WARLOCK = {
        warlock("Affliction", 1, { "kit_mystic" }),
        warlock("Demonology", 2, { "gl_haste", "kit_mystic" }),
        warlock("Destruction", 3, { "gl_haste", "kit_mystic" }),
    },
    PRIEST = {
        { name = "Discipline", tree = 1, role = "Healer", enchants = {
            head = { "ar_focus", { "ar_vint", "ar_vspi" } }, legs = { { "ar_vint", "ar_vspi", "ar_focus" } },
            neck = neckHeal, back = backCaster, chest = { "ch_stats4", "kit_mystic" }, wrist = wristHeal,
            hands = { "gl_haste", "kit_mystic" }, feet = feetSpeed,
            mh = { one = healer1h, two = healer2h }, oh = { holdable = wisdom },
        } },
        { name = "Holy", tree = 2, role = "Healer", enchants = {
            head = { { "ar_focus", "ar_vint", "ar_vspi" } }, legs = { { "ar_vint", "ar_vspi" }, "ar_focus" },
            neck = neckHeal, back = { { "cl_res5", "cl_armor70" }, "cl_armor60" }, chest = chestStats,
            wrist = wristHeal, hands = { "gl_haste" }, feet = feetSpeed,
            mh = { one = { "wp_insight" }, two = healer2h }, oh = { holdable = wisdom },
        } },
        { name = "Shadow", tree = 3, role = "Caster", enchants = {
            head = { "ar_focus" }, legs = { "ar_focus", "kit_mystic" }, neck = neckSP,
            back = backCaster, chest = { "kit_mystic", "ch_int10" }, wrist = wristSP,
            hands = { "kit_mystic" }, feet = { "kit_mystic", "bt_speed" },
            mh = { one = caster1h, two = caster2h }, oh = { holdable = wisdom },
        } },
    },
}

-- Ladder slot keys -> inventory slot and display name, in the order rows are shown.
D.SLOTS = {
    { key = "head", slot = 1, name = "Head" },
    { key = "neck", slot = 2, name = "Neck" },
    { key = "shoulder", slot = 3, name = "Shoulders" },
    { key = "back", slot = 15, name = "Cloak" },
    { key = "chest", slot = 5, name = "Chest" },
    { key = "wrist", slot = 9, name = "Bracers" },
    { key = "hands", slot = 10, name = "Gloves" },
    { key = "legs", slot = 7, name = "Legs" },
    { key = "feet", slot = 8, name = "Boots" },
    { key = "mh", slot = 16, name = "Main hand" },
    { key = "oh", slot = 17, name = "Off hand" },
}

---------------------------------------------------------------------------
-- Ammunition, best first. Forever added Swiftfeather Arrow and Swiftstrike Shot (+24.5 dps,
-- Engineering 300 from the schematic you pick in the Mount Hyjal quest Choice Ammunition).
-- Thorium (+17.5) is the raid minimum. IDs checked against Wowhead Forever tooltips.
---------------------------------------------------------------------------
D.AMMO_TIERS = { "Best", "Good", "Minimum" }
D.AMMO = {
    [2] = { -- arrows
        { 274387, "Swiftfeather Arrow", 1, "+24.5 dps · Engineering 300 (Choice Ammunition schematic)" },
        { 12654,  "Doomshot", 2, "+20 dps · Lower Blackrock Spire, Shadow Hunter Vosh'gajin · Bind on pickup" },
        { 18042,  "Thorium Headed Arrow", 3, "+17.5 dps · Trade 200 Thorium Shells in Ironforge or Orgrimmar" },
        { 19316,  "Ice Threaded Arrow", 4, "+16.5 dps · Alterac Valley reputation" },
        { 11285,  "Jagged Arrow", 4, "+13 dps · Ammo vendors" },
    },
    [3] = { -- bullets
        { 274388, "Swiftstrike Shot", 1, "+24.5 dps · Engineering 300 (Choice Ammunition schematic)" },
        { 13377,  "Miniature Cannon Balls", 2, "+20.5 dps · Stratholme, Cannon Master Willey · Bind on pickup" },
        { 11630,  "Rockshard Pellets", 2, "+18 dps · Blackrock Depths, Lord Roccor" },
        { 15997,  "Thorium Shells", 3, "+17.5 dps · Engineering 285" },
        { 19317,  "Ice Threaded Bullet", 4, "+16.5 dps · Alterac Valley reputation" },
        { 10513,  "Mithril Gyro-Shot", 4, "+15 dps · Engineering" },
        { 11284,  "Accurate Slugs", 4, "+13 dps · Ammo vendors" },
    },
}
