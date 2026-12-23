# WoW: Forever reference notes

Facts about WoW: Forever that affect profession planning. Compiled 2026-12-01 from fan guides, Blizzard hotfix notes and our own client dumps.

**Trust order:** our client dump, then Blizzard posts, then data-mined guides, then other fan guides. Fan guides disagree often, so verify against a dump wherever one can answer the question. Entries marked **(unverified)** come from a single fan source.

## The game in brief

- Blizzard's Classic+ version, launched 2026-11-04. Client 1.60.1, interface 16001. Levels 1–60, profession skill to 300.
- New content: zones including Mount Hyjal, Zephras Isle and The Riverglades (sources disagree on the count), 9 dungeons and 1,000+ quests. There's also a new race (Skyborne) and new race/class pairings.
- Talents have a 16-point milestone per tree, and dual spec unlocks at level 40.
- **Legacy system:** account-wide points that buy per-character perks from a Legacy Tree. See below.
- Servers are one megaserver per ruleset, not named realms. That's why `GetRealmName()` returns an empty string.
- **The addon API is retail's, with modern combat restrictions.** Classic globals (`GetTradeSkillInfo`, `GetNumFactions`, `GetPetHappiness` and others) are missing, but the features still exist behind the retail namespaces. See "API facts."

## Legacy Tree (affects professions)

Stored in `C_Traits` as config system ID 45 (per Questie): config type 3, trees 1118 (empty), 1187, 1188 and 1189 (9 nodes each), currency traitCurrencyID 4225. The currency cap is shared across the three trees (Zugzug: 4 of 4 spent, all in 1187).

**Full node list, verified from the in-game dump 2026-12-01.** Effect text is the game's own description. Which rank that text describes is not verified yet: Working Overtime at 1/5 says 10%, Master Chef at 0/5 says 30%, Bountiful Harvest at 3/5 says 100%. Confirm per-rank values by watching a description change after spending a point.

**Tree 1187: professions and economy**

| Node | Ranks | Effect (game text) | Planner impact |
|---|---|---|---|
| Master Chef | 5 | Cooking recipes have a 30% chance to create an extra result | Fewer raw ingredients per food in shopping lists |
| Working Overtime | 5 | +10% chance of a skill increase from any primary, secondary or class tradeskill | Yellow and green crafts are worth more; fewer crafts per point |
| Bartering | 2 | Vendor gold prices −10% | Cheaper vendor reagents and recipes in shopping-list costs |
| Dedicated Study | 1 | +1 skill to your lowest primary or secondary tradeskill (more text once those are at 300) | Shifts the starting skill |
| Bountiful Harvest | 5 | 100% more likely to find Scarce materials from Mining, Herbalism and Skinning | Raises the value of gathering on farm routes |
| Performance Bonus | 3 | 15% chance of +100% Merchant's Favor on crate turn-ins (Azeroth Commerce Authority / Durotar Supply and Logistics) | Crate turn-ins: a possible future task type |
| Luremaster | 2 | With a lure active, 50% chance of an extra fish | More fish per hour; recommend lures when picked |
| (2 placeholder nodes) | 1 | "To be added in a future update" (spell 1317256) | — |

**Tree 1188: adventuring**: High Alert (2, stealth detection), Well Rested (5, rested XP +20%), Talented (5, talent points from level 5), Thrill of Adventure (5, heal on kill), **Field Guide** (3, Camp feature cooldown −25%), Frequent Flier (1, flight paths −50% and faster), **Field Medicine** (2, Recently Bandaged −10 s; matters for bandage planning), plus 2 placeholders.

**Tree 1189: support**: For Great Honor (5), **Gourmand** (3, food buff duration +100%; halves food restock needs), Permanence (2, long buffs last longer), The Quick and the Dead (2), **Reagent Economy** (1, class abilities no longer need vendor reagents; drop class reagents from restock), Reinforce (5, durability loss −20%), Diplomat (5, reputation +10%; shortens faction-recipe grinds), plus 2 placeholders.

Fan sites had Bountiful Harvest wrong (they described Dedicated Study). Trust the dump over guides.

- **Class talents** are a separate config: `C_ClassTalents.GetActiveConfigID()` → config type 4, named after the class, one tree (Hunter: tree 1091, 52 nodes, currency 3820, 36 points at level 44). Forever reworked the talents: Careful Aim, Lone Wolf, Sniper Shot, Summon Hawk and Strider Kick are new.
- **Budget:** about 16 Legacy Points spendable per character (Wowhead, via search summary). Points are account-wide, perks are per character.
- **Earning:** one source says tradeskill Legacy awards come at skill 150, 225 and 300, for non-gathering primary professions.
- **Prerequisites conflict:** Luremaster needs 5 other points (calculator) or 10 profession points (Icy Veins).

## Profession changes compared with Classic Era

Counts are client rows from wowforeverguides.com, comparing Forever 1.60.1.70862 with Era 1.15.9. Rows aren't exactly recipes.

- **Every profession:** recipe skill thresholds are often **lower** than in Era. Leatherworking dropped by a median of 25 points (max 35), Tailoring by a median of 35 (max 110). **Never use Era guide numbers; use the client's difficulty colors from the dump.**
- **Every profession:** each one has 3 camp objects, the first at skill 20. Advanced camp blueprints drop from dungeon bosses. Gathering professions have crafting menus too.
- **Reagent bag:** a slot next to the 5 bags, with 4-slot gathering bags early. This is bag ID 5 in our dump.
- **Professions per character:** 2 primary, plus Cooking, First Aid and Fishing.
- **Cooking:** 48 new rows. New food types: Intellect, Strength, Soothing and Delightful Drinks.
  - Crafted food can grant a small XP bonus as well as stats.
  - Seasoned Wolf Kabob uses Mild Spices.
  - Clam recipes are now "Stamina Food" (Nov 23).
  - Murloc Fin Soup was raised a food tier (Nov 23).
  - Journeyman Campfire Kit needs Cooking 90 to place.
  - Nyalah Brightfire on Zephras Isle sells cooking supplies.
- **Fishing:**
  - New Uncommon and Rare fish, caught with the Fishing Rack or Fishing Hut camp buffs.
  - Unique Fish are prepared with the Chef's Knife.
  - Camp objects: the Fish Bowl gives the same effect as Blessing of Kings, and the Fishing Rack provides lures for everyone (Nov 16).
  - Lures are unchanged from Classic (+25 up to +100). Bright Baubles give +75; Zugzug carries 6.
  - Some fish foods grant Fishing skill, for example Rockscale Cod (+12) and Filet of Redgill (+18).
  - The Stranglethorn fishing tournament now has many winners per ruleset.
- **First Aid:** took over all 6 Healing Potions (Minor to Major) from Alchemy. Also new: tourniquets, poultices, Potent Anti-Venom and Dense Runecloth Bandage.
- **Leatherworking:** 281 new rows and 198 Era recipes lowered.
  - Biggest new groups: boots 36, gauntlets 31, belts 27, legguards 25.
  - New mats: Pristine Leather, Fel Leather, Pristine Hide, Malleable Essence of Nature.
  - The Tanning Rack camp object needs skill 125 (was 140).
  - Pattern: Centaur Hoofwarmers is learnable (Nov 23).
- **Skinning:** some special mobs drop higher-level skinning materials. A few creatures that shouldn't be skinnable no longer are.
- **Alchemy:** lost the healing potions. Six oils and Ghost Dye now make 2. Makes the dyes and Sulfuric Acid.
- **Tailoring:** bags cost more bolts (Nov 11). Cerulean and Magenta Dye are major reagents.
- **Blacksmithing:** gained mail groups. Six Era recipes are missing.
- **Engineering:** explosive yields changed, and fireworks make 5.
- **Enchanting:** most formulas use fewer mats. New relics, staves and off-hand enchants.
- **Mining:** Smelt Azerothium and Smelt Heavy Thorium. Ore respawns faster when more players are nearby.
- **Herbalism:** Cultivation, and the Seed Hybridizer camp system.

## Pets

- Hunter pet happiness and feeding exist. The 1.60.1 FrameXML has `PetHappiness.lua`.
- **Verified 2026-12-01:** `C_PetInfo.GetPetHappiness()` returns `happiness (1–3), damage %, loyaltyRate`, the same as the classic `GetPetHappiness`. Zugzug's pet returned `3, 125, 20`. `Enum.PowerType.Happiness` = 27, with UnitPowerMax 1000, but UnitPower returned nil. `C_StableInfo.GetStablePetInfo(1)` gives `happinessLevel`, `loyaltyName` ("Best Friend"), `level`, `familyName`, `petAbilities` and more. `C_PetInfo.CanPetEatItem(itemID)` exists, which makes for an easy pet-food check.
- `C_PetInfo.GetPetFoodTypes()` returns localized names, for example `{"Meat", "Fish"}` for a cat.
- Food types come from `C_PetInfo.GetPetFoodTypes()`. The stable knows the current pet in slot 1 via `C_StableInfo`, even while it's dismissed.
- Pets refuse food about 30+ item levels below their own level (Questie's assumption).
- Questie ships a PetFood DB: `LibQuestieDB.Support.Get("PetFood")`.

## API facts (from our dumps)

- **Present:** `C_TradeSkillUI` (`GetAllRecipeIDs` lists unlearned recipes too, plus `GetRecipeInfo` and `GetRecipeSchematic`), `C_Reputation`, `GetProfessions`/`GetProfessionInfo`, `C_Container`, `C_Traits`, `C_ClassTalents`, `C_Bank`, `C_PetInfo`, `C_StableInfo`, `GetNormalizedRealmName`.
- **Missing:** `GetTradeSkillInfo`, `GetNumTradeSkills`, `GetTradeSkillLine`, `GetNumFactions`, `GetFactionInfo`, `GetSkillLineInfo`, `GetNumSkillLines`, `GetNumTalentTabs`, `GetPetHappiness`, `GetPetFoodTypes`, `GetSpecialization`.
- **Events that fail to register:** `PLAYERBANKBAGSLOTS_CHANGED`, `TRADE_SKILL_UPDATE`, `CRAFT_SHOW`, `CRAFT_UPDATE`.
- **Bag IDs:** Backpack 0, Bag_1–4 = 1–4, ReagentBag 5, Keyring −1, CharacterBankTab_1–9 = 6–14, AccountBankTab_1–9 = 15–23. Each purchased bank tab is its own container; Zugzug has tab 6 (48 slots) and tab 7.
- `Enum.PlayerInteractionType.Banker` = 8. The bank only reads while it's open; detect it with `C_PlayerInteractionManager.IsInteractingWithNpcOfType(8)`.
- `relativeDifficulty`: 0 = orange (optimal), 1 = yellow, 2 = green, 3 = gray (trivial).
- Recipe items new in Forever start at about 248000. Recipe items from about 210000 to 243000 are Season of Discovery leftovers that the client, QuestieDB and LibProfessionDB still carry (Scarlet Augur's, Gneuro-Linked and so on): don't show sources for them. Other Forever items also have high IDs, for example Riverglades Marsh Gas 274922 and Riverweed 265806.

## Data sources (researched 2026-12-01)

| Need | Best source | Licence | Notes |
|---|---|---|---|
| Recipes, reagents, skill colours, teaching items | **LibProfessionDB** ([CurseForge](https://www.curseforge.com/wow/addons/libprofessiondb), v1.10.1, by Pmptasty) | MIT (sidebar; read the full text) | Forever data comes from the 1.60.1 client files: 2,517 recipes across 12 professions, difficulty `{orange, yellow, green, grey}`, teaching items (~70% coverage). LibStub `LibProfessionDB-1.0`. **Recipe sources for Forever are borrowed from Vanilla** (`IsBorrowed`), apart from 9 Alliance vendors; Horde vendors are missing. `SourceFixes.lua` adds the seven Horde twins in The Barrens, and fills unknown recipes from QuestieDB at runtime. Some data came from AllTheThings and unnamed community DBs, so check provenance before redistributing it. |
| Where items come from (vendors, mob drops, nodes, fishing schools, containers, quests), NPC/object spawn coords | **QuestieDB** (installed; `_G.LibQuestieDB`, `ItemDB`/`NpcDB`/`ObjectDB`/`QuestDB`) | GPLv3 intent; historic contributions unclear ("all rights reserved when in doubt") | Built as a library for other addons: the contract check is `LibQuestieDB.RequireContract(n)`, field names are public via `LibQuestieDB.Meta`. Item fields include `vendors`, `npcDrops`, `objectDrops`, `itemDrops`, `questRewards` and `teachesSpell` (recipe item → recipe spell = recipeID). About 44k items, 33k NPCs and 15k objects. Classic drop rates come from Wowhead (`support/Forever/DropTables`). **Use it as a runtime dependency; don't copy its data.** |
| Pet food by family and level | QuestieDB `support/Forever/PetFood/petFoodForever.lua` | as above | Generated from the 1.60.1.71091 client, Forever item IDs included |
| Where an unlearned recipe comes from, in the player's own client | `C_TradeSkillUI.GetRecipeSourceText(recipeID)` | n/a | **Returns nothing on Forever** (checked 2026-12-01: 0 of 654 unlearned recipes). Use LibProfessionDB sources plus QuestieDB instead. |
| Reputation requirement of a recipe item | In-game tooltip scan (`C_TooltipInfo.GetItemByID`, "Requires <faction> - <standing>") | n/a | Neither library has reputation requirements |
| Fishing zone minimum skill (old zones) | [warcraft.wiki.gg: Fishing skill requirements by zone](https://warcraft.wiki.gg/wiki/Fishing_skill_requirements_by_zone); emulator `skill_fishing_base_level` tables (TrinityCore/AzerothCore/CMaNGOS) | wiki CC BY-SA; emulator DBs GPL | Formula below the requirement: `chance = max(1, (skill/areaSkill)^2 * 100)` (TrinityCore docs). Forever left the gathering rows unchanged, so old zones probably match Classic. |
| Fishing in the new zones (Riverglades, Zephras Isle, Hyjal) | **Nothing published.** Plan: the addon logs catches (zone, subzone, item, skill, junk vs fish) and we build the table ourselves, eventually from opt-in user exports | n/a | Guides: Zephras Isle at skill 1–55 (Raw Brilliant Smallfish, Longjaw Mud Snapper); Riverglades mid-level (Mithril Head Trout, Firefin Snapper); trainer Krix in Powderfuse Port. Low confidence. |

**Licensing plan for release:** depend on QuestieDB and LibProfessionDB as separately installed libraries (`## OptionalDeps`) instead of copying their data. Releasing our own addon as GPLv3 keeps the option of shipping derived tables later.

## Still unknown

- Per-rank values of Legacy nodes (the text doesn't say which rank it describes).
- Fishing zone skill requirements on Forever, and the names and locations of new fish.
- Which reputation factions sell recipes, and at what standing. `C_TradeSkillUI` lists unlearned recipes, but not their sources.
- Whether `IsPlayerSpell(recipeID)` reports known recipes without opening the profession window.
- Whether `C_TooltipInfo.GetUnit(unit)` includes Blizzard's quest-objective lines on mobs in Forever 1.60.1 (if so, `QuestMarks.lua` can detect quest-drop and kill-credit mobs live without QuestieDB).
- **Onyxia attunement, to confirm in game (noted 2026-12-02).** `Attune.lua` follows QuestieDB's Forever data, which has no Forever-specific changes for either chain. Confirm these while doing the questline (Zugzug, Horde, starts at 55):
  - **New Horde starter quest?** One search summary claimed a new level-60 Horde starter. No guide we read and nothing in QuestieDB supports it. Check what starts the chain: is Warlord's Command (4903) still from Warlord Goretooth in Kargath at 55?
  - **Seal of Ascension still the UBRS key? Probably yes.** One guide says Forever dropped it as a reward, but QuestieDB still has quests 4742/4743, and the user's reading and in-game chat (2026-12-02) say UBRS still needs the key. The add-on now treats it as needed by one player per group. Confirm at the door.
  - **Icemaw.** QuestieDB says the Skull of Scryer (quest 6582) can also drop from NPC 269004 "Icemaw", which isn't in Classic and has no spawn data. Note where it is if seen.
  - **Rewards.** Guides say the Chipped Drakefire Amulet is gone and Warlord's Command's reward changed. Note what each quest gives.
  - **Everything else:** quest IDs, NPC locations and levels. The window warns if QuestieDB's names or levels change; the game's own quest IDs are the final word.

## Sources

- [Warcraft Tavern: Fishing (Forever)](https://www.warcrafttavern.com/forever/guides/fishing/)
- [WoW Forever Guides: profession changes vs Classic Era client data](https://wowforeverguides.com/professions/changes)
- [Blizzard: WoW Forever hotfixes (Nov 2026)](https://worldofwarcraft.blizzard.com/en-us/news/24315281)
- [Wowhead: Legacy system overview](https://www.wowhead.com/forever/guide/legacy-system-overview-rewards)
- [Wowhead: Professions overview](https://www.wowhead.com/forever/guide/professions/overview)
- [Icy Veins: Legacy system](https://www.icy-veins.com/wow-forever/legacy-system)
- [WoW Forever Legacy Talent Calculator](https://wowforever.gg/en/talents/legacy/)
- [Space4Games: Legacy points](https://space4games.com/en/games-en/wow-forever-legacy-points/)
- [WoW Forever Wiki: Legacy talents](https://www.wow--forever.wiki/en/talents/wow-forever-legacy-talents)
- [games.gg: Forever professions guide](https://games.gg/world-of-warcraft/guides/wow-forever-professions-guide-every-profession-and-whats-changed/)
- Leads not yet read: Blizzard's Legacy article (news/24307383) and the Deep Dive recap (news/24303313).
