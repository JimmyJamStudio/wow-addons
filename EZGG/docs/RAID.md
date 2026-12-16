# Raid readiness · Forever

Reviewed 15 December 2026. Open `/ezgg raid`, `/ezgg prep` or Raid readiness under Planner on the minimap menu. The first visit opens Hyjal Summit on Minimum. The character remembers the last raid, view, spec and item choices. The spec button follows your talents (the tree with the most points) and says (auto). Click it to pick another plan, such as Feral Bear or Shockadin, which share a tree with Feral Cat and Retribution. Right-click to follow your talents again.

## Getting ready

- **Minimum** shows the main hand, lowest durability, class supplies, five servings of food and two each of the suggested health and applicable mana potions. Hunters also see the ranged enhancement and matching ammunition. Repair before leaving. These are starter targets for planning, and your raid leader may want more.
- **Full prep** grades the enchant on head, neck, cloak, chest, bracers, gloves, legs, boots, main hand, an equipped off-hand, shoulders for plans that list them, and a hunter's scope. Each slot has a ladder for your spec, best first: **Best**, **Good** and **Budget** (two-step ladders skip Good). **Other** means the item is enchanted but not with anything on your spec's list, and **Missing** means it isn't enchanted. Only Best counts as ready. A slot at Best shows its enchant in grey; any other slot shows the Best enchant to get in blue after `->` (an enchant, arcanum, armor kit, mantle or scope, as named). Hover a slot for the item tooltip plus every option on the ladder, where it comes from, and which one is yours. Full prep also raises supply targets and suggests an elixir, an optional flask and selected combat or protection potions. A missing optional item does not prevent entry.
- Ammunition counts only Thorium Headed Arrows or Thorium Shells and better. The row names the best tier you carry: **Best** is Swiftfeather Arrow or Swiftstrike Shot, **Good** is Doomshot, Miniature Cannon Balls or Rockshard Pellets, **Minimum** is Thorium. Lower ammo, such as Jagged Arrows, shows as Below minimum and doesn't count. Ammo EZGG doesn't know counts. Under the ammo row, one smaller row per tier that counts (and any weaker ammo you carry) shows how many you have and what the shortfall would cost in it; click one to add the shortfall to Market shopping.
- Supplies show price estimates from your Market scans: each missing item shows what the rest would cost at the lowest buyout seen, and the heading totals what's left to buy, plus how many items have no price yet. Hover a row for the price each and when it was seen. A ~ marks a price older than Market's stale limit. Ammo is priced at the tier you carry, or Thorium if you carry nothing that counts. Class reagents come from vendors and aren't priced, and enchants are services, so they have no auction price.
- Hover gear to see the actual tooltip. Verify temporary enhancements, active buffs and pet settings yourself. Only carried stock of the selected item ID counts. Bank stock, alternative items and buffs already consumed do not count.
- Right-click a starred item to select an alternative. Click a missing consumable to add the difference to the shared custom Market list. Existing custom orders count toward that difference. Changing a choice leaves prior shopping entries intact. No automatic orders or purchases. Collect shards yourself and check reagent vendors for class supplies.

## Launch raids

[Blizzard's Forever hub](https://worldofwarcraft.blizzard.com/en-us/forever) and the [Forever raid index](https://www.foreverwiki.net/raids/) cover the three level 60 raids.

- [Hyjal Summit](https://www.wowhead.com/forever/guide/raids/hyjal-summit-overview) · 20 players. No entry attunement.
- [Barrow Deeps](https://www.wowhead.com/forever/guide/raids/barrow-deeps-overview) · 10 players. Coordinate the Brooch of the Wardens for the inner door.
- [Onyxia's Lair](https://www.foreverwiki.net/raids/) · 40 players. EZGG looks for Drakefire Amulet 16309 in your bags or neck slot. See `/ezgg attune` for the chain. Full prep suggests fire protection and avoids the Hyjal-specific flask bonuses.

## Class coverage

| Class | Plans | Additional checks and reminders |
| --- | --- | --- |
| Hunter | Beast Mastery, Marksmanship, Survival | Scope ladder, ammo tier and count (Full prep asks for at least 3000), pet and Growl. Full prep uses a hunter raid list shared by players: steak, Mongoose, mana potions, Frenzy, Greater Mageblood, Dark Runes, Lesser Mana Oil, fire protection, Heavy Runecloth Bandages and 20 pet food for your pet's diet |
| Warrior | Arms, Fury, Protection | Stance, shield swap, weapon buff |
| Rogue | Assassination, Combat, Subtlety | Flash Powder, poison, interrupts |
| Mage | Arcane, Fire, Frost | Arcane Powder, water, decurse |
| Warlock | Affliction, Demonology, Destruction | Soul Shards, stones, curses |
| Priest | Discipline, Holy, Shadow | Sacred Candles, Fortitude, dispels |
| Paladin | Holy, Protection, Retribution, Shockadin | Symbols of Kings, blessings, aura |
| Shaman | Elemental, Enhancement, Restoration | Ankhs, totems, imbues |
| Druid | Balance, Feral Cat, Feral Bear, Restoration | Wild Thornroot, Ironwood Seed, Innervate, Rebirth |

Role templates use the [Icy Veins class overview](https://www.icy-veins.com/wow-forever/choosing-your-main/) and [RaidDex role consumables](https://raiddex.com/en/wow-forever/guides/raid-consumables). Reagent examples appear on the [Forever vendor list](https://www.wowhead.com/forever/npc=8361/chepi). Item IDs were checked against local QuestieDB Forever data. Quantities are EZGG presets, independent of guide rankings or raid duration.

For Hunters, prioritize Swiftstrike Steak and Elixir of the Mongoose when affordable. Greater Agility is an alternative. [Ranged Hunter consumables](https://www.icy-veins.com/wow-forever/marksmanship-hunter-ranged-dps-pve-consumables-consumables) favor Natural Aggression for Hyjal while [Survival](https://www.icy-veins.com/wow-forever/survival-hunter-melee-dps-pve-consumables-consumables) favors Natural Swiftness. The [ranged gear guide](https://www.icy-veins.com/wow-forever/marksmanship-hunter-ranged-dps-pve-gear-best-in-slot) lists Sniper Scope. Check current prices before deciding whether a flask fits your budget.

## Enchant ladders

The ladders are in `addon/EZGG/RaidData.lua`. EZGG reads the permanent enchant ID from each equipped item's link and finds it on the slot's ladder, so it works in any language.

- **Best** picks follow the "Best Enchants" table on each spec's Icy Veins Forever best-in-slot page (`https://www.icy-veins.com/wow-forever/<spec>-<class>-<role>-pve-gear-best-in-slot`), read 15 December 2026. Where a slot lists equal options, all of them count as Best. Lower tiers come from the same page's Affordable Pre-Raid set or the next rank of the same stat.
- Caster and healer picks also follow Wowhead Forever's enchant guides (`https://www.wowhead.com/forever/guide/classes/<class>/<spec>/enchants-consumables-pve-dps` or `-pve-healer`). Icy Veins couldn't be read directly for these, so they're less certain than the physical specs. Check the tooltip ladder against your guide.
- Every guide page is pre-raid. Expect changes once raid-tier enchants are known.
- Gloves Superior Agility (+15) sits above Greater Agility (+10) even though the guides list Greater: it is strictly better where you can get it.
- Grand Crusader and Grand Sorcerer appear to be Season of Discovery recipes, not Forever, and aren't listed.
- Shoulders take only item enchants in Forever. Only plans whose guide names a shoulder enchant (tanks: Mantles of the Dawn; Arcane and Fire mages: Chromatic Mantle) audit shoulders.

Enchant IDs come from Wowhead Forever spell pages ("Enchant Item: ... (id)"). Some differ from classic: gloves Greater Agility and Greater Strength are +10 with IDs 8206 and 8207, chest 1892 and 1893 are now +10 Stamina and +10 Intellect, Rugged Armor Kit is 8490, and the necklace enchants are new. Every Enchanting ID was also checked against the Forever client's recipe data that ships in `libs/LibProfessionDB` (each recipe's `enchantId`), which confirmed cloak Greater Resistance (1888) and gave the off-hand Superior Intellect (7659) and Excellent Spirit (7660) and Shield Critical Strike (7664) IDs. In Forever, Enchant Gloves - Agility is +7 (classic +5) and Greater Agility is +10 (classic +7). Arcanums, armor kits, shoulder enchants and scopes are applied by items, so that data can't confirm their IDs. Not listed for lack of a confirmed ID: Iron Counterweight and the Frost, Arcane, Nature and Shadow Mantles of the Dawn.

## Ammunition

[Swiftfeather Arrow](https://www.wowhead.com/forever/item=274387) and [Swiftstrike Shot](https://www.wowhead.com/forever/item=274388) (+24.5 dps) are Forever's best ammo. Engineering 300 makes them from the schematic you choose in the Mount Hyjal quest [Choice Ammunition](https://www.wowhead.com/forever/quest=96414/choice-ammunition), with Heavy Thorium Bars. [Icy Veins](https://www.icy-veins.com/wow-forever/marksmanship-hunter-ranged-dps-pve-consumables-consumables) lists them as best, Doomshot (Lower Blackrock Spire) and Rockshard Pellets (Blackrock Depths) as a minor gain, and Thorium as the budget choice, and suggests about 1000 per hour of raid.

## Combat logging

WoW only writes a combat log after `/combatlog`, and stops at logout; the Advanced Combat Logging setting only adds detail. EZGG can do it for you:

- `/ezgg log` starts or stops the log. `/ezgg log on` and `/ezgg log off` do one or the other, and `/ezgg log status` shows the state.
- **Auto combat log in raids** (the switch in Raid readiness, or `/ezgg log auto`) starts the log when you zone into a raid and stops it when you leave. `/ezgg log dungeons` adds 5-player dungeons.
- Starting a log turns on Advanced Combat Logging if it's off (Warcraft Logs needs it).
- EZGG only stops a log it started for that instance, even after a `/reload`. A log you started yourself keeps running.
- When a boss fight ends, a chat line says kill or wipe, how long it took, the session's pull or wipe count, and whether the fight is in your log. It shows only while you're logging or have auto-log on; `/ezgg log messages` turns it off. With auto-log on, a pull also restarts the log if it was switched off.
- Right after a loading screen the game can report the log as off for a moment even though it started. EZGG checks again for a few seconds before it warns. If it does warn, check `/ezgg log status` before typing `/combatlog`, because `/combatlog` switches the log on and off.
- Upload `Logs\WoWCombatLog-<date>.txt` from your WoW folder with the Warcraft Logs uploader.
