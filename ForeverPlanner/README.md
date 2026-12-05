# Forever Planner (working name)

A WoW: Forever helper that reads what your character actually has (skills, known recipes, bags, bank, gear, reputation, pet) and turns it into a task list across professions, tuned to your class and level.

Existing addons each cover one piece: profession guides (Mastercraft Forever), bag trackers (Torvin's Logbook), to-do lists (EzNotebook) and supply checklists (Before You Go). This project connects the pieces.

## Features (planned)

- **Leveling routes per profession.** The cheapest path to the next skill-up, built from mats you already own.
- **Crafts you can make right now.** Recipes you have the mats for, ranked by skill-up chance (orange/yellow) and by usefulness to your class.
- **Linked professions.** For example: fishing feeds cooking, which feeds the best buff food for your level and spec, which also counts toward pet food for hunters.
- **Goal-driven shopping lists.** Pick a goal like "fish 40 X", "craft 20 potions" or "reach 225 Leatherworking." The tool subtracts what's in your bags and bank, then lists each missing item with where to get it: farm zone or mob, vendor, or auction house price via Auctionator.
- **Farm guide with map markers.** Pick a goal such as "cook 20 Tender Wolf Steak." The planner splits it into farm items (Tender Wolf Meat) and buy items (Soothing Spices at a cooking-supply vendor), then:
  - **Ranks farm spots.** Each candidate is zone + mob, scored on how well the mob's level fits yours, drop rate (QuestieDB's Wowhead rates), how many spawn and how close together, travel distance, and **bonus loot for your other professions** (wolves are skinnable, so you also get leather for Leatherworking and skill-ups for Skinning).
  - **Puts markers on the world map and minimap** at every spawn of the chosen mobs (HereBeDragons pins, as Questie uses), drawn as a shaded farm area rather than hundreds of dots.
  - **TomTom arrow** to the nearest cluster, then on to the next one as you clear it.
  - **Live progress** such as "Tender Wolf Meat 7/20," which shifts to "go buy 20 Soothing Spices" and then "cook at any fire" as each step is done.
  - The same flow works for fishing (pools, schools and coastline from our own catch log), herbs and ore (node spawns from QuestieDB), and vendor runs.
- **Faction recipes.** Recipes gated behind reputation, with your current standing, how far you are from the required standing and where to buy them.
- **Class-aware picks.** Gear, food and consumables are scored against the class and spec you're playing. It works for every class.
- **Restock reminders.** You set minimums for food, pet food, ammo and reagents. When you drop below one, it tells you to farm, craft or buy, and checks the bank first.
  - **Opt-in per category.** For example: food, drink, pet food, ammo, bandages, potions, lures, class reagents. Each gets an on/off toggle and a "keep at least N" setting. Sensible defaults come from your class and level, for example drink for mana users.
  - **Fires at the right moment, not only when you run low:**
    - entering a city or inn (rested area), where you can actually shop
    - talking to a vendor who sells something you're short on. This could highlight it, or offer a one-click "buy up to N"; auto-buy would be opt-in only.
    - talking to a banker when the bank holds what your bags are missing
    - hearthing or leaving town while still short, as a last-chance warning
  - **A small always-visible counter** you can turn on, for example "Food 12 · Drink 4 · Pet 18 · Arrows 1,767". Items go yellow when low and red when nearly out.
  - **Choose what to buy** (built 2026-12-01). Each category has a *Buy at vendors* picker in `/fp`, and a ▼ button on the vendor panel. The default is the best item for your level. A pick is remembered for every vendor, and a vendor that doesn't sell it falls back to the best for your level. Choices come from items you've seen at vendors or carried.
  - **Smart levels:** suggests the best food and drink for your current level, and points out when your stack has fallen behind (for example, the food you carry is from 15 levels ago).

- **Class macros.** A Macros tab with a library per class. Each entry has a description, a check that you know the spells, and an **Install** button. The button creates the macro (per character) and puts it on your cursor to drop on your action bar.
  - Hunter starters: aspect swap (Hawk ⇄ Cheetah), pet attack plus Hunter's Mark, Feign Death, Mend Pet.
  - **Weapon swap builder:** pick the two-hander and the main-hand/off-hand pair from your bags. It writes a one-button toggle macro using exact item names, and it warns when you lack the free bag slot needed to go from dual wield back to the two-hander.
  - Players can add their own macros to the library, for example a Maraudon Princess farming macro once we find a trustworthy one.

## Parked

- **Custom map areas** (drawing your own farm spot). Back-burnered 2026-12-01, possibly skipped. The automatic spots from spawn data should cover this.

## Plan

1. **Dump addon** (`addon/ForeverPlannerDump`, done). A dev tool that writes a snapshot to SavedVariables so we can see what Forever's API exposes.
2. **In-game addon** (`addon/ForeverPlanner`, in progress). It reads everything live, so players never need to `/reload`. An outside planner was dropped in favor of building straight in-game (2026-12-01).
   - **v0.1 restock reminders** (built, untested in game): the categories above with keep-at-least and restock-to numbers, reminders in cities and inns, a vendor panel with Buy buttons, bank awareness, warnings when leaving town or hearthing out, running-low warnings, pet happiness warnings, the on-screen counter and `/fp track` for any item. Pet food uses QuestieDB's PetFood table.
   - **Crafting planner** (`/fp craft`, built 2026-12-01, untested in game): per-profession tabs with *Ready to craft* (skill-ups makeable from bags + bank, with chance and expected points), *Skill-ups missing materials* (with buy / farm / craft tags from QuestieDB), and *Learn next* (unlearned recipes that give skill-ups now or within 15 points, with trainer/vendor/drop sources from LibProfessionDB). Colours come from LibProfessionDB thresholds, which matched the game for 754 of 755 recipes. Learned recipes are cached each time a profession window opens. Working Overtime is assumed to add +10% per rank.
   - **Craft goals** (`/fp goals`, built 2026-12-02, untested in game). Press **+** on any recipe (or search for one) and choose how many to craft. You get:
     - a shopping list from bags + bank that also makes in-between items you can craft (for example Cured Heavy Hide)
     - an on-screen tracker with "enough" and "ready to craft" alerts
     - Buy buttons on the vendor panel for vendor-sold materials
     - an auction house button that hands the rest to Auctionator's "Forever Planner" shopping list

     Crafting a goal's recipe counts it down by the items you receive, and recipes that make several per craft need fewer crafts.

     **Craft buttons** (2026-12-02, untested in game): each goal, and each in-between item you make yourself, has a **Craft N** button in the Goals tab and on the on-screen tracker (the tracker shows it only when your bags hold enough). It crafts as many as are still needed and your bags allow, in one go. The game only crafts while that profession is open and each craft needs a click, so if the profession isn't open, the first click opens it and the second crafts. Materials in the bank don't count until you take them out.
   - **Recipe data is checked against the game** (2026-12-02). Opening a profession window compares it with LibProfessionDB once per session and saves corrections. Corrections found in development ship in `RecipeFixes.lua` (see "Development" below).
   - **Attunements** (`/fp attune`, built 2026-12-02, untested in game): every Onyxia attunement step for your faction, with the NPC, place, level and what to do. Progress comes from the game's own quest-completed flags, quest objectives show live, and clicking a step sets a TomTom arrow. "Show on the tracker" puts the next step on the on-screen tracker. The Seal of Ascension (the Upper Blackrock Spire key, needed by one player per group) is listed too. Steps come from QuestieDB's Forever data (quest IDs, NPCs, coordinates, levels); guides report Blizzard kept the chain unchanged from Classic. With QuestieDB installed, the add-on rechecks names and levels against it when the window opens. `tools/test-attune.lua` tests the step logic offline.
   - **Craftsman's Writs and Merchant's Favor** (`/fp writs`, `/fp favor`, built 2026-12-04, untested in game). Two new planner tabs:
     - **Writs:** the writs in your bags with their customer and place (click for a TomTom arrow, **Arrows** for all), whether you have, can craft or must buy the item, and "done today" (each order once a day). Below that, all 150 orders by tier, searchable by order, item, customer, zone, profession or tier. **Nearest** sorts them by distance from you (yards, same continent first); **Search AH** searches the auction house (Auctionator) for the first 10 listed that you don't hold, and shift-clicking an order searches for that one. Hovering any writ (bags, AH, chat link) shows its customer, place, the item and your stock.
     - **Favor:** your trade-company standing and Merchant's Favor, the trade camp, and every trade-company recipe for your professions with its price, skill and Honored gate (search for any profession), plus the other rewards (quills, receipts, certificates, pet, mount).
     - Data: `TradeData.lua`, generated with [docs/WRITS.md](docs/WRITS.md) and `docs/data/writs.json` by `tools/writs/build-writs.ps1` from QuestieDB (writs, customers, vendors), LibProfessionDB (prices) and the wow.gg catalog (`tools/writs/honored.txt`). `tools/test-trade.lua` tests it offline.
   - **Don't-sell guard** (`/fp keep`, built 2026-12-04, untested in game). Items you still need get a "don't sell" line on their tooltip and a small **!** in the default bags: quest turn-ins (objectives of quests in your log, kept until you turn the quest in), the item each Craftsman's Writ in your bags asks for, and craft-goal materials. If you sell one at a vendor anyway and are left with fewer than you need, it warns in chat (with sound) and offers a **Buy back** button. Selling spares above what you need is fine. Each part has an on/off checkbox in `/fp` options. Quest items are matched by name, so this needs no other add-ons; with QuestieDB it also knows quest items you haven't picked up yet. `tools/test-keep.lua` tests it offline.
   - **Quest-kill mob marks & alerts** (`/fp marks`, built 2026-12-05). Automatically marks enemies needed for unfinished kill quests (and, with QuestieDB, quest-item drop quests) with floating raid icons above their nameplates (cycling Skull, Cross, Star, etc. closest-first, or a fixed icon you pick) and also requests native server marks in open-world parties. Fires a single ding + banner per quest objective per area visit, plays a configurable ding on a cooldown (default 15s) when new mobs get marked, shows silent on-screen progress updates on kills/drops, moves Skull automatically if another player tags or aggros a mob, and optionally raises `nameplateMaxDistance` out of combat. Also alerts via Soft-Interact (`PLAYER_SOFT_INTERACT_CHANGED`) when you walk near clickable quest ground pickups (tablets, crates, documents). Inside dungeons/raids, raid-icon marking turns off automatically so tank/leader marks are never touched — instead you get a dungeon-entry quest checklist in chat (kills, boss drops, and ground pickups), a personal Target Frame badge (sword for kills, loot bag for drops), and a post-kill **"LOOT `<Boss>`!"** reminder pill (with ding) that auto-clears once you loot the quest item. Every piece is toggleable in `/fp` options. Works on its own for direct kill and object quests; with QuestieDB it also matches exact NPC and GameObject IDs. `tools/test-questmarks.lua` tests it offline.
   - **Visual & QoL console tweaks** (`/fp tweaks`, built 2026-12-05). A scrollable window (also linked from `/fp` options and the main menu) with curated safe WoW console commands for visuals/camera (max zoom, view distance, ground clutter, weather, water ripples, particle density, clear ghost screen, fullscreen glow) and gameplay/questing (max nameplate distance, enemy nameplates, Soft-Interact for ground pickups, instant quest text, auto loot). Shows each CVar's live value, exact `/console` command, and one-click **Apply** / **Reset** buttons (out of combat; opt-in only).
   - **Unified UI theme pass** (`Theme.lua`, built 2026-12-05). Replaced all Blizzard red beveled buttons, Classic checkboxes, and default close buttons with a cohesive flat dark-slate + emerald design system across every window and HUD bar (`UI.lua`, `CraftUI.lua`, `Attune.lua`, `Macros.lua`, `Merchant.lua`, `Goals.lua`, `Tweaks.lua`, `QuestMarks.lua`): flat tab strips with emerald active underlines, slim profession skill progress bar, color-coded `buy`/`farm`/`craft`/`gather` tags, alternating row tinting, wider crafting columns to prevent clipping, compact grouped popup menu with status dots, and crisp HUD borders.
   - **Next:** straighten out the current features.
     - **Test in game:** the overhauled UI across every window, the minimap button, the "All known" view, recipe fixes and multi-yield goals, the `/fpdev` capture window and the attunement window.
     - **Attunement facts to confirm** while doing the questline: see "Still unknown" in [docs/FOREVER-NOTES.md](docs/FOREVER-NOTES.md).
     - **Quality-of-life changes:** to be listed as they turn up in play.
     - **Public release (some day):** final name, a release page listing the optional add-ons above ("Works with"), packaging that ships `addon/ForeverPlanner` only, and a test pass with no other add-ons installed.
   - **Later, all classes and professions:** built-in restock categories for every class's reagents (Rogue poisons and Flash Powder, Mage runes, Priest candles, Shaman Ankhs, Warlock soul shards, Druid seeds), class macros beyond Hunter, and verifying every crafting profession against the game (only Leatherworking, Cooking and First Aid are verified so far). Then the farm guide (map markers and TomTom), faction recipes, and a **standalone quest-drop DB** (recommend QuestieDB for now; later add `C_TooltipInfo.GetUnit` quest-line scanning if Forever exposes it, plus a self-learning `npcID -> itemID` drop log from `LOOT_READY`/`GetLootSourceInfo` so drop-mob marking works without QuestieDB and on brand-new Forever quests). Forever only for now; other WoW versions come later.
3. **Optional web companion** fed by an export string.

## Libraries and credits

- **LibProfessionDB-1.0** by Pimptasty, from ProfessionDB, MIT licence. It provides the recipe data and skill-up colours. It's **embedded** in `addon/ForeverPlanner/libs/LibProfessionDB`, so players don't need to install ProfessionDB, Ace3 or VersionCheck. Only the library and its WoW Forever data are included; ProfessionDB's VersionCheck hook is left out. Refresh it from the installed ProfessionDB with `tools/update-libs.ps1`. If the standalone ProfessionDB is installed too, LibStub keeps the newer version and the data merges harmlessly.
- **LibStub**, public domain.
## Works with (all optional)

Forever Planner needs no other add-ons. It checks for each of these before using it, and every feature still works without them. `/fp addons` shows in game which ones you have.

| Add-on | What it adds | Without it |
| --- | --- | --- |
| **Auctionator** | Auction house prices on shopping lists. The Goals tab's AH button and the Writs tab's **Search AH** hand items to Auctionator (a "Forever Planner" shopping list, or a search when the AH is open). | Items to buy are listed by name in chat; search the AH yourself. |
| **TomTom** | An on-screen arrow to writ customers, trade vendors and attunement NPCs. | The game's own map pin if the client supports it, otherwise the coordinates in chat. |
| **QuestieDB** | Where items come from (vendor, drop, crafted), the full pet food list, inn detection outside capitals, a check of the attunement steps against its data, and exact NPC IDs for quest-kill and quest-drop mob marks. | Missing materials are tagged "farm"; pet food is checked only while your pet is out; rested-area reminders fire in capitals only; quest-kill marks match kill quests by mob name (drop mobs wait for QuestieDB or our future standalone drop log); zone names and map positions still work (they ship with the add-on). |
| **A data broker display** (Titan Panel, ChocolateBar, Bazooka) | A Forever Planner launcher on your bar. | The minimap button (`/fp minimap`), the counter or the tracker open the same menu. |
| **ProfessionDB** | Nothing extra: its recipe library is already embedded. If you have a newer copy installed, its data is used. | Uses the embedded copy. |

For a release page, these are the "recommended" add-ons, Auctionator and TomTom first.

## Using the addon

`/fp` opens the options. `/fp status` lists every category. `/fp track [item] 10 20` restocks any item, such as class reagents. Click the counter or the goal tracker for a menu of every window; drag to move them. `/fp minimap` adds an optional minimap button.

The game API reports what you have, not where things come from. Source data has to ship with the tool. Candidate data sources already installed: QuestieDB, AtlasLootClassic_Crafting and Auctionator prices. Check their licenses before reusing any of them.

## Development

`addon/ForeverPlannerDump` is a **local dev tool and is never shipped**: releases contain `addon/ForeverPlanner` only. It's linked into `_forever_\Interface\AddOns\ForeverPlannerDump` with a directory junction, so edits go live after a `/reload`.

**Turning it on or off:** at character select, click **AddOns** and tick or untick **Forever Planner Dump**. In game, the dev window's **Turn dev tools off** button disables it for that character and reloads.

**Checking recipe data against the game:**

1. In game, type `/fpdev` and click **Capture all**. It opens each crafting profession in turn, saves its recipes, closes it and reloads to write the file. The window reopens afterwards with a summary. If a profession won't open by itself, open it by hand and capture again.
2. On the PC, run `pwsh ForeverPlanner/tools/dev-sync.ps1`. It compares the capture with the embedded data, regenerates `addon/ForeverPlanner/RecipeFixes.lua` and syntax-checks everything. With `-Watch` it keeps running and syncs after every reload.
3. Review the `RecipeFixes.lua` diff and commit it.

Bags, skills, gear, reputation, talents and pet are captured automatically at login, and the bank when you visit a banker. `/fpd` prints what's captured. Output goes to `WTF\Account\<account>\SavedVariables\ForeverPlannerDump.lua`.
