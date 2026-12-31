# Changelog

All notable changes to **EZGG** are documented in this file.

## [Unreleased]

## [0.3.54] - 2026-12-31

- The random mount button no longer leaves out some 100% mounts when "Epic (100%) only when available" is on: **Cerulean Prideclaw**, Mossmane Groverunner, Spectral Bear, Spectral Wolf Pack, Crimson Rooster, Verdant Sea Turtle, Pack Kodo and Venomhide Ravasaur. Their spell text doesn't give a speed.
- Striped Nightsaber (60%) no longer counts as a 100% mount.
- **Crafting → Raid Tier 1** is a new tab for Leatherworking, Blacksmithing and Tailoring. It lists every crafted Tier 1 piece by class and spec, with your own class first, and shows how much Malleable Essence of Nature you have. Click the pattern line for a map arrow to Aisarra Nightmeadow in Mount Hyjal, who sells all 72 patterns.
- The Raid Tier 1 tab also shows which armor slots you can learn. Legs come first at Friendly with Guardians of Hyjal. After that, each quest from Aisarra Nightmeadow opens one more slot of your choice, and the others stay locked until the next one. Patterns are marked **Can learn** or **Locked**, and the tab names the quest and reputation you need next. The Revered and Exalted steps are marked "likely" because they aren't confirmed in game yet.
- Tier pieces are also at the top of **All Recipes** and **Recipe Costs** when recipes are grouped by set. Before, priest and warrior pieces were at the bottom under "Other Recipes".
- Recipe searches now understand words like **tier 1**, **raid**, a class, a spec or a slot. Try "tier 1 druid legs".

## [0.3.53] - 2026-12-30

- The tracker merges duplicate dungeon headings and groups quests by wing in Dire Maul, Blackrock Spire, Stratholme and Maraudon.
- **Raid Tier 1** groups active armor quests below Field of Honor. Each row shows the armor slot, dungeon and objectives, then a turn-in waypoint when ready.
- Quest details in the tracker now include currency rewards such as Honor Points and Rank Points, along with reputation, spells, titles and skill points when available.
- Reputation turn-ins now show a green bag marker and a **Rep turn-in** tooltip until Exalted. Deadwood Tribal Beads now show where to turn them in for Barkskin Burrow reputation.
- **EZGG Market** groups auction and disenchant prices in a right-aligned column. Hold Shift on gear to see the estimate source, material chances and prices.
- Market prices and disenchant estimates now use WoW’s gold, silver, and copper icons.
- **Bank issue still under investigation.** EZGG now waits a frame before updating its Auction House panels and records more detail around bag changes. If the bank warning returns, type `/ezgg blocked` to see the latest report and `/reload` to clear the warning.

## [0.3.52] - 2026-12-29

- Fixed a Raid Prep error when adding supplies to the shopping list. Existing quantities count toward the order for your current faction.
- Added diagnostics for an intermittent bank problem that can block bag right-clicks. The issue remains open. Use `/ezgg blocked` to review recent events and `/reload` to clear the warning.
- **Field of Honor** groups weekly PvP quests in the tracker with live progress, catch-up weeks and turn-in directions. Right-click the header for a waypoint to Wizzik Dustfizz in Gadgetzan.
- Known disenchant exceptions now show **Cannot disenchant** on their tooltip. Type `/ezgg de` to check an item, set your own rule or restore its default.
- Gear tooltips show estimated **Disenchant (net)** value. Hold **Shift** while hovering to compare vendor and AH proceeds and inspect material chances and prices. Estimates use the item’s quality, type and level, then adjust with your recorded results.
- Right-click a tracked quest to share it with your party, including Pix Xizzix’s weekly **In Demand** quest in Booty Bay. Hover over a disabled Share option to see why it’s unavailable.
- **Market → Farm** compares crafting materials, including inexpensive cloth and scales. Filter by **Rises**, **Drops** or **All mats**, then sort by price change, unit price, supply, name or net proceeds for 20. The chart and price tiles show the same 14-day comparison. Type `/ezgg farm wool` to search directly.
- Click **Mats** in **Crafting → Profit** or **Recipe Costs** for changes in ingredient prices and the cost of one craft. Click an ingredient to open its Market chart.

## [0.3.51] - 2026-12-29

- **Home** shows your quest count, a suggested dungeon, crafting progress and profession cooldowns. Type `/ezgg home` for shortcuts or `/ezgg tour` for a five-step walkthrough. The Hub still remembers your last tab.
- **Settings → Simple & Search** puts everyday controls together. Search for a feature like fishing, travel gear or quest pins to jump to it. You can turn off one-time chat tips here.
- **The new welcome screen** lets you start playing right away and choose whether to keep the Blizzard and Questie quest lists visible. Reopen it with `/ezgg welcome`.
- **Crafting → Profit** keeps learnable recipes like Dawn Armor visible when prices are over a week old. Fresh estimates come first. Hover an **Old prices** row to see when the items were listed.
- **Market** retries a failed auction page once. If the scan remains incomplete, EZGG keeps the prices it received and warns you to scan again. The last full scan time stays unchanged.

- **New secret: the Scarlet Hearthstone toy.** `/ezgg secrets` shows where players found it, with an arrow to Tyr's Hand. Pin it and EZGG marks High General Abbendis when you target or hover over the rare. It checks itself off once you've learned the toy.
- **Six more secrets in `/ezgg secrets`:** the Ghost Katana, the Night Watchman's Torch, the Alcaz Operative Insignia and Traveler's Symbols toys, the Red Bag questline and the full Dawn Waker chain. The steps come from player guides, with arrows wherever the location is known.
- **More items EZGG tells you not to sell or delete:** Argent Dawn, Timbermaw, Thorium Brotherhood, Ravenholdt and Cenarion Circle turn-ins, Winterspring E'ko, the Cenarion Beacon, and anything an unfinished secret still needs. Rep items lose their mark once you're Exalted.
- **The Cache of Mau'ari can't be deleted by accident.** E'ko only drops while you carry it, so EZGG locks it. Use `/ezgg unlock` if you really want it gone.
- **Secrets remember items you've handed in,** so a finished step no longer opens again when the next one uses up its item.
- **Dungeon quests that are locked now say what comes first.** Unending Torment, for example, showed Master Apothecary Faranell as the giver when he has nothing for you yet: the chain starts from the Abominable Head that The Baron drops in Ruins of Lordaeron. Chains are numbered (1/5) and listed in the order you do them, in the tracker too.
- **Quests that start from an item name the item and what drops it**, in every leveling dungeon, instead of only "Inside dungeon". Quests that need a chain from outside the dungeon now list those steps, with arrows. City of Dalaran has three more Alliance quests.
- **EZGG records what items disenchant into**, to work out later whether something is worth more to a vendor or as materials. It saves the item and the materials, never your name.
- **Fairer drop chances:** EZGG now also counts your solo kills that had nothing on them. Leather skinned from an empty corpse no longer counts as a drop. `/ezgg collect` shows how many it has.
- Item text EZGG saves no longer includes the "Made by" line of crafted gear, which holds a player's name.
- **Lures: vendors now offer the strongest one your Fishing skill can use**, not the cheapest. You can also choose which lure to buy, from the arrow on the vendor panel or under Buy at vendors in `/ezgg`.
- **Turning the Argent Dawn button off no longer puts on your Carrot on a Stick.** If you rode with the Commission on, EZGG forgot which trinket it had replaced. It now remembers your real one, and never picks mount gear instead. Turning Dawn on while mounted now keeps it on when you dismount.
- **Mount gear could stop swapping for good.** If the trinket, gloves or boots you wore before a ride went to the bank or got sold, EZGG kept waiting to put them back and skipped every later swap. It now goes by what you're wearing. It also tries again if the game refuses a swap, and checks your gear when you zone in mounted.
- **EZGG saves the gear in your bags and your talents** when you log out or `/reload`, next to the bank gear it already kept, so you can compare sets outside the game. It stays on your computer.
- `/ezgg gear plan base` compares Hunter gear without enchants, so an unenchanted upgrade isn't hidden by the enchant on your old piece. On other classes the gear plan now says it only covers Hunters so far.
- `/ezgg talents` now lists the talents you've picked, and a respec is recorded right away.
- `/ezgg blocked` records more when EZGG gets in the way of the bank, to help find the cause of bag right-clicks failing.

## [0.3.50] - 2026-12-23

- **Auction prices are kept apart per ruleset and faction.** WoW: Forever doesn't give add-ons a server name, so characters on PvE and PvP shared one price history. Your existing prices go to the ruleset of the first character you log in with. If you've scanned on more than one ruleset, scan again on each to clear out mixed prices.
- **The gold view adds up characters of the same ruleset and faction**, and lists your other groups separately. Characters are saved by their full name, so two with the same first name no longer share a history. Log in once on each character to sort it.
- **The shopping list is per ruleset and faction**, and shows what another of your characters has already bought but not collected, so you don't buy it twice.

## [0.3.49] - 2026-12-23

- **Mount-speed gear now sets itself up for existing players too.** If you already had one Travel Gear slot set before 0.3.48, EZGG left your other slots empty and you still had to press Auto-detect. It now fills them and keeps your own picks. To keep a slot empty, press its **x** in `/ezgg gear`.

## [0.3.48] - 2026-12-23

- The **Fishing button** no longer depends on an older game function to swap your pole and weapons, which could leave it doing nothing. If the pole can't go on, EZGG now tells you.
- With **Hide Blizzard & Questie trackers** on, Questie's tracker no longer pops up after a login or `/reload`. With it off, EZGG no longer reopens a Questie tracker that you closed in Questie.
- The **keep and lock icons in your bags** no longer show up on empty or wrong slots after you open a bag.
- If your action bars suddenly jump to the top of the screen, EZGG tells you how to put them back and records what happened for a bug report (`/ezgg blocked`).
- **Mount-speed gear now swaps without any setup.** You used to have to press Auto-detect first. Now EZGG finds your Carrot on a Stick, Mithril Spurs boots, Riding Skill gloves and similar when you log in or mount up. It puts them on when you mount and swaps back when you dismount. It leaves slots you picked or cleared alone, and skips unbound bind-on-equip items.
- The Undermine Reals section now says which countdown is the **daily reset** and which is the **weekly** one.
- **Recipe sources** no longer name NPCs from later expansions. Eleven Dire Maul patterns that said "Thrallmar Peon" now say Knot Thimblejack's Cache, Major Recombobulator says the Gordok Tribute chest, and 38 other vendors, trainers and mobs that aren't in WoW: Forever are gone. Pristine Scorpid Leggings now shows its source: Spectral Researcher in Scholomance.
- **Hundreds of new WoW: Forever recipes** that said "Source unknown" now show where to get them. With Questie installed, EZGG looks up the vendor, quest, monster or chest in its data. Without it, EZGG still knows over 100 recipes, such as dungeon boss drops and faction rewards. Dungeon drops name the dungeon.
- **Horde characters** now see their own Merchant's Favor recipe vendors in The Barrens for over 300 recipes. EZGG only listed the Alliance's vendors.
- **Crafting profits** now show where else you can get a recipe that's on the Auction House, such as `AH 3g or drop: Sneed +18`. Hover for the monsters, vendors and quests with their zones, and Ctrl-click for an arrow when the spot is known.
- If only one monster is on record for a recipe, the tooltip says that others may drop it too.
- Recipes from quests now point to the quest giver. The location shown could be a different NPC's.

## [0.3.47] - 2026-12-22

### See what any recipe or enchant costs

- A new **Recipe Costs** tab in the Crafting window shows what the materials cost for any recipe or enchant, including professions you don't have. Search by name or effect (`crusader`, `boots agility`), or pick a profession to browse it.
- Prices come from your last Auction House scan, or from a vendor when that's cheaper. Hover for each material's price, what's left to buy with what you own, and what the finished item sells for. Materials in amber have no price yet.
- Press **+** to add the materials to your shopping list. `/ezgg cost crusader` opens the tab with a search.

### Compare your stats before and after a gear swap

- `/ezgg gear sample` saves your current stats, talents and equipped gear. Swap one item, keep your buffs the same and run it again to see what changed. EZGG keeps the last two samples per character, and a new level or talent build starts a new baseline. Take samples out of combat.

## [0.3.46] - 2026-12-21

### Find better buys and sells

- Choose **Buy** or **Sell** in Market to narrow down Movers, Bags, Watch or All. Try **Filters → Steady prices** to require five units and three days of history, hide old prices and spikes, and exclude moves over 100%.
- Left-click a filter value to advance or right-click to go back. EZGG remembers your filters. **Reset filters** keeps your search text, watchlist and price history.
- Hover over a result, the selected item or a shopping list item to see its tooltip. Auctions are grouped by item ID, so check random bonuses on the actual auction before buying.
- The seven-day typical price uses the median daily low. One extreme day has less influence, and sudden spikes sort below steady offers in Bags.
- Fixed overlapping search text and a shopping list issue that could leave **Next Item** stuck on “Searching AH...”.

### Plan Hunter gear swaps

- Open your bank once after updating, then run `/ezgg gear plan` to compare armor, rings and trinkets from your equipment, bags and bank. The planner targets 8% raid hit with your current talents and shows how much more hit could unlock a stronger setup.
- Estimates include enchants, Careful Aim and the Beaststalker three-piece bonus. Weapons stay fixed. Procs and other set bonuses are excluded. EZGG leaves your gear and talents unchanged.
- Use `/ezgg gear ranks` to compare Surefooted ranks. The gear summary now keeps fractional hit values.
- Removed the Auto Shot timer and `/ezgg shot` because the timing advice did not match Forever combat logs.

### Dungeon quests and crafting

- The tracker shows locked dungeon quests and their prerequisites when known. Inside pickups count as available once unlocked. Ragefire Chasm now shows all six Horde quests, including both satchel quests and the Hidden Enemies chain.
- Queue a recipe directly with **+** on the Profit tab. If the profession window is closed, click **Craft** once to open it and again to craft.

### Bag right-clicks

- EZGG now waits until after the game updates your bags to draw item markers. This may reduce blocked right-clicks after bank visits. If the issue returns, use `/reload` to restore clicks and `/ezgg blocked` to review recent warnings and blocked actions.
- Reopen these notes in brief with `/ezgg news`.

## [0.3.45] - 2026-12-19

### Added

- A "What's new" card after updating EZGG: a few short lines on what changed in how things work, so nobody is caught out. It shows once per account a few seconds after login (never in combat, never on a fresh install). `/ezgg news` shows it again.
- EZGG records your class's talent tree (names, ranks and tooltip text) at login, or on demand with `/ezgg talents`, so raid logs can be read with talent names. Raid logs list talents only as ID numbers. The record is account-wide and holds no character names.
- Floating buttons (mount, fishing, trinket and your own) snap to any edge of the Quick Potion Bar when you Shift-drag them. They snap flush left, centered, flush right or anywhere along the edge. A green "SNAP" or "DOCK" preview shows where a button will land; hold Alt to place it freely.

- EZGG records reputation automatically. Your standings are read at login, including factions in collapsed groups (which it closes again), and kept current. Every gain is saved with the kill or quest turn-in that earned it, so EZGG learns how much rep each mob and quest gives. `/ezgg rep` shows what you gained in the last hour, rep per kill and your standing. Gains are found by comparing values rather than reading chat, so it works in every language. The shared data stays anonymous, like the rest of the collected data.
- Gold per hour. A farming session starts by itself on your first kill or loot (or with `/ezgg session`) and shows its gold per hour on the status bar. It counts coin looted, quest gold and looted items at their AH price after the cut (or the vendor price when that's higher or the item is soulbound). Repairs and the potions, food and ammo you use are subtracted. Items priced from only a few AH listings are marked as a guess. Only active time counts: more than 5 minutes with nothing happening is a break, and 30 idle minutes end the session. Hover the status bar for the details (kills per hour, rep per hour, best loot). `/ezgg session stop` ends a session, `/ezgg session history` lists your last ones, and `/ezgg session auto` turns the auto-start off. Raids don't start a session or count toward one, because the guild takes the loot. A farming session that's running when you zone into a raid ends there and is saved. A session you start yourself with `/ezgg session start` counts in raids too, if you want to see what a raid costs you. Sessions that earned nothing aren't kept. The status bar's right-click menu hides the readout.
- Hunters get an Auto Shot timer: a bar that runs from one Auto Shot to the next. It's green while an Aimed Shot started now still finishes before your next Auto Shot is due, then amber when an Aimed Shot would delay it, so use instant shots instead. A white mark shows where the safe window ends. Swing timing comes from the game itself, the same source ForeverAuras uses, so it works in raids. Aimed Shot's cast time is read live, including haste from Quick Shots and Rapid Fire. It's off for now, because Forever guides say casts no longer delay Auto Shot, which would make the amber warning wrong. `/ezgg shot` turns it on to try it, and Edit Mode (`/ezgg move`) moves it.
- EZGG records your equipped gear: each item's name, item level and tooltip text, plus your hit, crit and attack power as the game reports them. It reads them at login and after you change gear, never in combat. `/ezgg gear` shows your hit chance and which items give it, with set bonuses counted once. Shift-click any item into `/ezgg gear`, or give its exact name from your AH scans, to see its hit, crit, attack power and agility before you buy it. The local raid log analyzer can name the item IDs it finds in a log, because item text is kept account-wide with no character names.
- Market charts show prices within the day. Scan the AH a few times a day and the new 48H view plots one point per hour you scanned in, kept for two days. The daily views still show one point per day (the day's lowest price), but today's point is now your latest scan, so a cheap listing that already sold no longer holds today's price down. Hovering today shows both the latest scan and the lowest seen today.
- Cooking profits count the Master Chef Legacy talent. Its chance of an extra result raises what a craft earns, and the tooltip shows the profit with your rank, without it, and at 5/5 if you haven't maxed it. Legacy talent values are now read from the talent's own tooltip at your rank, so Working Overtime's skill-up bonus uses the game's number too (10% per rank is only the fallback when the tooltip can't be read).
- `/ezgg debug party` finds out which addon makes the game say "You aren't in a party." While it's on, EZGG notes every message any addon sends to a party, raid or instance channel. When that line appears, EZGG names the addon that sent one just before. It's off until you turn it on, a `/reload` turns it off, and nothing is saved.

### Changed

- Drag moves one EZGG button, and Shift-drag moves the whole group, or the potion bar with everything on it. Letting go after a drag never uses the button.
- The mount, fishing, Argent Dawn and floating buttons have a click mode of their own. Left-click uses them, like an action bar, and right-click opens their menu, as before. To use right-click or either click instead, pick "Click mode" in any of their menus, or in Settings > Mount & UI. The potion bar keeps right-click, like your bags, with its own setting.
- EZGG's tracker now hides Blizzard's and Questie's on-screen quest lists by default, so the two no longer overlap. Questie's map and minimap pins stay. Characters that had it off get it switched on once; untick "Hide Blizzard / Questie tracker" in the tracker's ≡ menu to show them again.
- The status bar shows only icons and counts inside dungeons and raids, so it takes less of the screen. Hover it for the names. The right-click menu's new "Labels" row cycles between this, always showing labels, and icons only everywhere.
- Restock messages show your target, as in "Food 12/20", the same as the counter and vendor panel. The "time for a food upgrade" note names the vendor tier you could buy, says food and drink in one line, and no longer nags at 60 when you already carry the best vendor food.

### Fixed

- The Profit tab's recipes to learn are in two lists, each with the most profitable first. "Recipes you could learn now" holds recipes your skill allows, and "Recipes you could learn with a little more skill" holds the rest. Before, the two were one list, so a small profit could appear above a large one with nothing to say why.
- Long lists show every entry and scroll to the end instead of stopping at "...and 27 more". This covers every section of the Crafting window (including "Recipes you could learn" on the Profit tab), the Market window's item list after a full AH scan, the vendor restock panel, and the item lock picker in Gear & Macros.
- Talent recording works on Forever. Forever has no classic talent tabs: its class talents are one trait tree with the three trees side by side. EZGG now reads that tree, splits it into its three trees by position, and records each talent's ID, name, rank and description. Clients that don't report how many trees or talents they have are read directly. EZGG also tries again a few times after login, and `/ezgg talents` says why nothing was recorded.
- Raid readiness picks your spec from your talents on Forever. It was reading talents with a function Forever doesn't have, so it always picked the first spec (for example Beast Mastery for a Marksmanship hunter).
- Dying in Travel Gear no longer prints a confusing "Still in Travel Gear" warning. The game doesn't allow gear changes while you're dead, so EZGG now waits and puts your normal gear back on once you're alive. If a swap back still fails, the message says to type `/ezgg travel`.
- The status bar menu is shorter. Layout and Style are one row each that you click to cycle, the same as the quest tracker's menu. "Lock HUD position" is a checkbox. The Pix Xizzix rows sit under Undermine Reals. "EZGG menu..." is now "EZGG main menu" in both menus.
- The combat log helper and quest pins skip values the game hides from addons, instead of risking an error.
- World map quest pins redraw when the pins change, not only when their number does. They also look again after Questie finishes loading.

## [0.3.44] - 2026-12-17

### Added

- Quest details window: look up any quest from the tracker again. Open it by left-clicking a quest with no map target, Ctrl-clicking any quest, or choosing "Quest details" in its right-click menu. It shows:
  - the objectives with progress, and where to go;
  - the quest text;
  - the rewards: money, XP, items and reward choices (hover for the item, Shift-click to link).
  - Buttons for the arrow, linking in chat and sharing with your group.
  - An **Open Quest Log** button that opens Blizzard's Quest Log safely, with the quest picked. It's a secure button, so the game clicks the Quest Log button itself, the same way a `/click` macro does. That way it can't break bag right-clicks the way the old shortcut did. Secure buttons can't change in combat, so in combat it steps aside and the window shows which key opens the Quest Log.

### Changed

- Quest progress no longer shows twice. The game already prints each step mid-screen ("Boar slain: 3/10"), so EZGG's banner no longer repeats it with a "?" icon. Instead, EZGG shows one quiet "Ready to turn in" banner when a quest's last objective is done.

### Fixed

- The Quick Potion Bar now counts items in your reagent bag. A Demonic Rune kept there used to show 0 and couldn't be used from the bar. The Shopping List also counts materials in the reagent bag as already owned.

## [0.3.43] - 2026-12-17

### Added

- Crafting > Profit has a new "Recipes you could learn" section for each profession, Cooking and First Aid included. It lists recipes you don't know yet that would make a profit at current AH prices, using EZGG's built-in recipe database:
  - Each row says where to learn the recipe: its pattern on the AH or from a vendor with the price, or the trainer, quest or drop.
  - It shows how many crafts pay back the recipe's cost.
  - Recipes up to 25 skill points above yours are included, marked with the skill they need.
  - Left out: recipes only the other faction can get, other specializations' recipes, recipes that were never in the game, items whose price just spiked in one scan, and recipes that would take more than 20 crafts to pay for themselves.
  - Ctrl-click a row for an arrow to where you learn it, when EZGG knows the spot.

### Fixed

- Shopping List Quick Buy got stuck on "Searching AH..." for items the AH sells in separate stacks, which is how Forever lists many Classic trade goods such as Heavy Scorpid Scale. EZGG only understood items sold at one price for any amount. Now:
  - For stack-listed items, the button offers the cheapest stack per item, such as "Buy stack of 20 (1g 75s)". You never get offered your own stacks.
  - Click once to see the exact price, and again to buy it.
  - After each stack, EZGG counts it and offers the next one until you have enough.
  - If someone buys that stack first, EZGG picks the next cheapest.
  - If the AH sends no prices within 6 seconds, the button says so instead of searching forever.
- Shopping List rows were wider than the list, which cut off the small "ok" (mark as bought) and "x" (remove) buttons on the right. They fit now and explain themselves on mouseover.

## [0.3.42] - 2026-12-16

### Added

- Quest pins: a yellow "!" on the world map and minimap where you can pick up a quest, and a "?" where you can hand in a finished one, from EZGG's own Forever quest data. Hover a pin to see the giver and the quests there; click it to set the arrow. Quests you've done, quests too high for you and grey quests are left off (`/ezgg pins low` shows grey ones). With Questie on, EZGG only pins quests Questie doesn't have, such as Forever-only quests, so pins don't double up; `/ezgg pins all` pins every quest anyway. Turn the pins off in Options (HUD) or with `/ezgg pins off`.
- Data collector: NPCs now record their own faction (Horde, Alliance or neutral), so a later quest data update can keep the other faction's quest givers off your map.

### Fixed

- Travel Gear: you could stay in your riding gear after a loading screen. If you got dismounted during the load (a summon, a dungeon or battleground port, zoning in), nothing swapped your normal gear back until your first fight ended. EZGG now swaps back as soon as you load in on foot.
- Travel Gear: when the game quietly refused the swap back (for example mid-load or while casting), EZGG still counted it as done and forgot your normal gear, so the riding gear stayed on. It now checks the gear really changed, tries again twice, and then tells you which slots are still in Travel Gear.
- Travel Gear: hearthing straight off a mount. The Hearthstone cast dismounts you as it starts, and EZGG swapped your gear back in the middle of the cast and the teleport after it. Automatic swaps back now wait for a cast to end: a cancelled hearth swaps back at once, and one that goes through swaps back when you arrive. Clicking Restore Normal Gear still swaps straight away.
- Travel Gear no longer prints "Already wearing your normal combat gear" after fights and loading screens. The automatic check still runs quietly. The line only shows when you click Restore Normal Gear yourself.
- Bag right-click could stop working for the rest of the session ("EZGG tried to call the protected function UseContainerItem"; a new character's free bank tab could fail the same way). Opening the quest log from EZGG's tracker (right-click a zone header, Ctrl-click a quest, a quest without coordinates, or "Open in Quest Log") opened Blizzard's map from EZGG's code, even through the game's own map function. That left EZGG's taint on the game's window manager, so the next bank, vendor or mailbox opened your bags tainted and the game blocked every bag right-click until you reloaded. EZGG no longer opens Blizzard windows itself: those clicks now pick the quest in your quest log and tell you which key opens it. A new build check stops any Blizzard window opener from coming back into EZGG's code.
- Market price drops and rises are much less noisy. A scan only sees each item's cheapest listing, so one odd listing used to swing everything. On a real 7,658-item scan history, about 1 in 5 items were flagged as a deal and 4 in 10 were listed as dropping. Now:
  - The "recent average" is the middle price of the past days, not the mean. One silly day (a 55g grey among 5s days) no longer makes the normal price look like a "-99%" drop for two weeks.
  - A Buy or Sell signal, and a spot on the Movers list, needs a move bigger than that item's usual day-to-day swing. Items whose cheapest listing jumps around every day stop filling the list.
  - A price that doubles in one scan, to at least twice anything seen before, shows as **SPIKE?** instead of a Sell. That's usually the cheap ones being bought out and relisted high (a reset). The advice says to scan again another day before selling or farming for it, and spikes list below the real rises.
  - Items a vendor sells for less than the AH (from the vendor prices EZGG remembers) show as **VENDOR** and stay out of the Movers list.
  - A drop seen in only one scan is still a Buy, since you can buy it now. It notes that it may be just one cheap listing.

## [0.3.41] - 2026-12-16

### Added

- EZGG's own quest database: quest givers and turn-ins exactly where EZGG's data collector saw them on Forever. That's 217 quests, including 135 Forever-only quests that QuestieDB doesn't have. The quest tracker's "Turn in" line and its arrow use it first, so Forever-only quests now show where to hand them in (e.g. Open Season in Mount Hyjal: "Turn in here: Brerufa"), with no other addon needed. QuestieDB is still used as a fallback. Maintainers rebuild it with `tools/build-questdata.lua`; it ships no character, realm, class or race data.

- Data collector: vendors now record what each item costs, not just that it's sold. That covers the gold price (the full price, before reputation discounts), items per purchase, limited stock, and costs in items or currencies such as Undermine Reals or Honor. Vendors you visited before fill in the next time you open them.

### Fixed

- `tools/export-collected.ps1` read the per-character settings file when no path was given, and reported the collected data as empty. It now reads the account-wide file, and the summary counts vendor prices, limited stock and token costs.

## [0.3.40] - 2026-12-15

### Added

- Combat logging: when a boss fight ends, chat says whether it was a kill or a wipe, how long it took, the pull or wipe count for the session, and whether the fight is in your combat log (e.g. "Wipe on Time-Lost Battalion after 2:35 (2 wipes tonight). In your combat log."). It only shows if you're logging or have auto-log on; `/ezgg log messages` turns it off.
- Combat logging: with auto-log on, a boss pull starts the log if it got switched off.

### Fixed

- Combat logging: after a loading screen EZGG could start the log and still say "Couldn't start the combat log, type /combatlog", because the game briefly reported it as off. Typing /combatlog then switched the log off. EZGG now checks again over a few seconds before warning, and the warning points to `/ezgg log status` instead.

## [0.3.39] - 2026-12-15

### Added

- Combat logging: `/ezgg log` starts or stops WoW's combat log any time. Tick "Auto combat log in raids" in Raid readiness (or type `/ezgg log auto`) and EZGG starts the log when you enter a raid and stops it when you leave; `/ezgg log dungeons` adds dungeons. It turns on Advanced Combat Logging when it's off, which Warcraft Logs needs. A log you start yourself is never stopped for you. The file is `Logs\WoWCombatLog-<date>.txt` in your WoW folder.
- Party quest sync: the tracker has a Party quests section listing quests your teammates running EZGG are on that aren't in your Quest Log, even ones you've already done, with each teammate's progress by objective (e.g. "Bob: Kobold Vermin 3/10"). Turn it off in the tracker menu: Teammates' quests.
- Party quest sync: mob tooltips show which teammates still need to kill that mob and their count, for their quests too, not just yours.
- Quest names and objective text are only sent when a teammate asks for a quest they don't have, spaced out to stay under the game's addon message limit. Both of you need 0.3.39 for names; older versions still sync progress.
- Raid readiness: each slot that isn't at Best names the enchant to get after `->` (enchant, arcanum, armor kit, mantle or scope).
- Raid readiness: the ammo row lists every arrow or bullet tier underneath it, with how many you carry and what your shortfall would cost in each. Click one to add it to Market shopping.

- Raid readiness: hunters get their own Full prep list, from a raid list shared by players: 15 Swiftstrike Steak, 8 Elixir of the Mongoose, 15 Major Mana Potions, 5 Major Frenzy Potions, 5 Greater Mageblood Elixirs, 5 Dark Runes (or Demonic Runes), 2 Lesser Mana Oils (or Brilliant), 5 Greater Fire Protection Potions, 20 Heavy Runecloth Bandages, 20 pet food and 3000 arrows or bullets. Pet food counts the level 35 and 45 vendor foods your pet's diet allows.

### Changed

- Raid readiness: the Equipment column is wider so enchant names fit, and long supply lists switch to compact rows to stay on screen.
- Raid readiness: hunter enchants follow the same shared list. SAF-T and Biznicks scopes are Best and Sniper Scope is Good; Minor Speed is as good as +7 Agility on boots; a Forceful Rugged Armor Kit is the budget leg option under Lesser Arcanum of Voracity.
- Raid readiness: an alternative item (right-click) is packed in the same quantity as the item it replaces.
- Raid readiness: hunters can right-click Elixir of the Mongoose to pack Elixir of Cunning (+25 Agility and Intellect) instead.
- Raid readiness: held off-hands also accept Superior Intellect (+9) and Excellent Spirit (+12) as Best, and Shield Critical Strike is recognized.
- Raid readiness: Forceful and Mystic Rugged Armor Kits are labelled with their +40 armor too.

### Verified

- Every enchant ID in raid readiness was checked against the Forever client data EZGG ships (LibProfessionDB): Enchanting recipes by their enchant ID and stat amount, and arcanums, armor kits and shoulder enchants by their enchant records and slot. The tests now repeat this check, so a classic ID or value can't slip in. Gloves stay +15 / +10 / +7 Agility: in Forever, Enchant Gloves - Agility is +7 (it was +5 in classic) and Greater Agility is +10 (was +7). Scopes and the shield spike aren't in that data.

## [0.3.38] - 2026-12-15

### Added

- Raid readiness: Full prep now grades every enchant for your spec instead of only checking that a slot has one. Each slot has a ladder (Best, Good, Budget) from the Icy Veins and Wowhead Forever guides, with Forever's own enchants such as the necklace enchants, +15 Agility gloves and Speed boots. The slot shows your current enchant and its grade; hover it for every option, where it comes from and which one you have. Tank plans also check shoulders (Mantles of the Dawn), and casters with a held off-hand check it.
- Raid readiness: plans for all 27 specs plus Feral Bear and Shockadin. The spec follows your talents; click it to pick another plan, right-click to go back to your talents.
- Raid readiness: ammo tiers. Only Thorium Headed Arrows or Thorium Shells and better count toward your ammo, and the row names your best tier: Swiftfeather Arrow / Swiftstrike Shot (Best), Doomshot / Miniature Cannon Balls / Rockshard Pellets (Good) or Thorium (Minimum). Hover it for where each comes from.
- Raid readiness: price estimates from your Market scans. Each missing supply shows what the rest would cost at the lowest buyout seen, and the heading totals what's left to buy (plus how many items have no price yet). Hover a row for the price each and when it was seen; ~ marks an old price. Ammo is priced at the tier you carry, or Thorium if you have nothing that counts. Vendor reagents and enchants aren't priced.

### Changed

- Dungeons: the dungeon list is easier to read. Other-faction dungeons, out-leveled level ranges, quest counts and the faded Horde and Alliance tags are brighter.

## [0.3.37] - 2026-12-15

### Fixed

- Quick Potion Bar: the + on the bar's edge no longer disappears once your slots are full. It now stays until all 12 slots are used, and picking an item for the new slot raises Max slots to fit it. Closing the list without picking leaves the bar as it was. Dropping an item on the + grows the bar the same way.
- Gathering alerts: herbs and ore veins next to you could stay silent while skinnable corpses alerted fine. Herbs and veins are world objects, not creatures, and EZGG stopped when the game said the object wasn't a unit. It now reads the node anyway, and when the game doesn't name it, uses the name EZGG saved the last time you gathered that node. `/ezgg gather debug` prints what the game reports as you walk up to each node.

## [0.3.36] - 2026-12-15

### Added

- Quest tracker: holiday quests (Feast of Winter Veil, Hallow's End, Lunar Festival and the rest) now share one section at the top of the tracker instead of scattering across the zones they send you to. Each quest still shows where to go. Turn it off in the tracker menu: Holiday quests together.

## [0.3.35] - 2026-12-15

### Changed
- The Quick Potion Bar goes up to 12 slots (6 × 2 in the grid shape). Pick 12 under Options > Buttons, or keep clicking "Max slots" in the bar's slot menu.

## [0.3.34] - 2026-12-15

### Fixed
- Quick Potion Bar: a left-click where the mouse slips a few pixels no longer gets read as a tiny slot drag. It opens the slot menu like a normal click.

## [0.3.33] - 2026-12-15

### Added
- Quick Potion Bar: drag a slot onto another slot to swap them, onto an empty slot to move it, or onto **+** to move it to the first free slot. Auto slots (Best Water, Best Healing and the rest) move too. Shift+drag still moves the whole bar, and slots don't move during combat.

## [0.3.32] - 2026-12-15

### Added
- **Fishing button.** It joins the button dock beside Mount and Argent Dawn while you carry a Fishing Pole. One click puts on your best pole and every item in your bags that raises Fishing (any that beat what you're wearing), and remembers and locks the gear it took off so it can't be sold. Click again, or mount up, and your gear goes back on. If you mount with Travel Gear set up, slots Travel Gear covers are handed to it with your real gear, so dismounting brings back your normal gloves, not the fishing ones. Right-click for fishing options or to hide it (`/ezgg fish button` brings it back). `/ezgg fish`, the minimap menu and the Tweaks tab now swap the whole fishing set too.

### Changed
- The button dock row now fits a third button. Shift-drag any button onto the top of the dock to stack it there instead.

## [0.3.31] - 2026-12-15

### Fixed
- EZGG's page in Blizzard's Options (Esc > Options > AddOns > EZGG): the Move / Scale HUD button no longer covers the toggles heading, and the slash-command list no longer breaks a command across lines.

### Changed
- That page's tool buttons now match the Hub: Settings, Dungeons, Raid Prep, Attunements, Dungeon Sets, Secrets & Pets, Crafting, Market, Gear & Macros, Tweaks, Gold Ledger and Move / Scale HUD. They open in the Hub with its tab bar. Added a Quick Potion Bar toggle and refreshed the description and command list.

## [0.3.30] - 2026-12-14

### Changed
- The One-Button Fishing key is now shared by all your characters. Set it once (`/ezgg fish` or the Tweaks tab) and every character casts and reels with it while a Fishing Pole is equipped; without a pole the key keeps its normal job, such as Interact on F. A key a character already had is shared at its next login. Clearing the key clears it everywhere. Restart the client once so the game can save the shared key.

## [0.3.29] - 2026-12-14

### Added
- The Quick Potion Bar has an **Auto: Best Water / Drink** slot. It picks the best drink in your bags that your level can use, mage water first, and finds unlisted Forever drinks by their mana restore. Existing bars on mana users get it once in their first empty slot; remove it and it stays removed. The bar now goes up to 10 slots (5 × 2 in the grid shape).
- `/way debug` (or `/way why`) prints what the waypoint arrow can see: your map and position, the waypoint, and why it can or can't point.
- The Hub now includes Raids and a Floating Buttons manager under Gear & Macros. All nine tabs share dimensions and scale. Crafting has more space for materials, dungeon locations wrap more cleanly, and Market insights use the price badge's comparison period.
- The queue countdown temporarily moves clear of the Dungeon Finder ready dialog. It restores the previous HUD position when the invite ends.
- Create up to 12 floating buttons per character with `/ezgg button`. Assign items, spells, macros or EZGG shortcuts. Shift-drag buttons together in rows or columns, or hold Alt on release for free placement.
- Raid readiness (`/ezgg raid` or `/ezgg prep`) covers the three Forever launch raids and all nine classes with Minimum and Full prep, Hunter scope and ammo checks, role choices, enchant checks and Market shopping shortcuts.
- The movable alert banner now groups up to three distinct messages, prioritizes item protection and loot, and uses category colors and icons. Quest turn-ins include earned XP. The alert menu includes display time, quiet mode in combat, optional waypoint notices and an optional quest and profession chime.
- Mount and Argent Dawn now dock beside the Quick Potion Bar by default, with matching gold corner details and hover highlights. Shift-drag either button to detach it. Use `/ezgg dock off` for separate positions or `/ezgg dock on` to regroup.
- The tracker’s View menu now offers Obsidian styling and temporary focus modes. Instance focus is enabled by default. Outdoor and resting focus are opt-in. Expanding groups leaves the normal tracker settings intact.

### Changed
- Crafting > All Recipes lists every recipe, including name-only ones like Tooled Leather Bracers that never showed before. Each row shows the skill it needs, e.g. `[90]`. New Show (All / Not learned / Known) and Sort (Skill / Name) buttons, and search matches all your words in any order across the Crafting tabs.
- Market tabs size to their labels, so Movers, Bags, Watch and All always fit. When space is short the counts move into the tab's tooltip.
- Battleground focus now shows the current battleground’s missing Marks of Honor for both versions of **For Great Honor**. Once those marks are collected, the quest returns to its usual section.
- Focus mode uses category icons, brighter disclosure arrows and a shorter zone heading. The Obsidian tracker has a fine gold header divider.
- The built-in `/way` arrow now has a gold rim and a faceted crystal that shifts smoothly from emerald through gold to coral as you turn. It uses 128 angles for finer movement and clears the last heading when facing is unavailable.
- Right-click the arrow to toggle the emerald alignment glow and gold arrival pulse. Restart the client once to load the new effect texture.
- The tracker highlights the current zone and turn-ins and marks full section progress in gold. Minimal mode retains the plain presentation.
- Profession cooldown notifications and display updates share a single scan.

### Fixed
- A new character's free first bank tab could fail to buy itself (ADDON_ACTION_FORBIDDEN on `PurchaseBankTab`), leaving an empty bank until `/reload`. EZGG's buttons in Blizzard's Options no longer close that window from addon code, which tainted the game's window manager; the EZGG window opens above it instead. Opening a quest from the tracker always uses the game's taint-free map call.
- The waypoint arrow pauses in battlegrounds and dungeons, where the game hides your position, instead of freezing. Your waypoints are kept and the arrow returns when you leave. Waypoints on a map with the same name as yours (such as a battleground's two map IDs) still point.
- Unnamed waypoints display their location once. When map coordinates are missing, navigation checks for valid player world coordinates in the same instance. If position or facing is unavailable, the HUD explains why the arrow is muted.
- Holding Shift as the merchant opens skips auto-buy even when released quickly. Auto-buy combines overlapping targets, budgets across items and reports estimated costs.
- Travel gear restoration keeps unresolved slots for a later retry.
- Auction House Quick Buy waits for a response before accepting another confirmation. Confirmations and receipts show exact prices down to copper.
- Patrol lines return when reopening the same map, and hidden routes no longer repeat work each frame.
- Party Sync checks the group channel and roster and distinguishes characters with the same name on different realms.

## [0.3.28] - 2026-12-14

### Changed
- The World Map's patrol route button ("Rexxar route", "Devilsaur routes") now sits in the empty right end of the map's top bar instead of on the map, so it no longer covers map pins.

## [0.3.27] - 2026-12-14

### Added
- **Empty XP / Rep Bar Hidden (`Bars.lua`, `/ezgg xpbar`):** At the level cap with no faction watched, the game still draws the experience / reputation bar above your action bars as an empty strip. EZGG now hides it then, and it comes back when you watch a faction (or, below the cap, it stays as your XP bar). The setting under HUD & Widgets in the EZGG menu, or `/ezgg xpbar`, switches between hiding it when empty, always hiding it, and the game's default. The bar is made see-through rather than removed, so the action bars don't shift and the game never blocks your actions over it.

## [0.3.26] - 2026-12-14

### Changed
- **No Travel Gear Swaps in Battlegrounds and Arenas (`Macros.lua`):** Auto Travel Mode no longer puts your mount-speed gear on when you mount in a battleground or arena. There you're often knocked off your mount straight into a fight, and gear can't swap back until it ends, so you'd fight in Travel Gear; and a trinket you equip starts a 30-second cooldown, so swapping trinkets on every ride kept your PvP trinket unusable. Travel Gear still comes off when you dismount, and if you enter a battleground wearing it, your normal gear goes back on. To swap there anyway, tick "Also in battlegrounds & arenas" in Gear & Macros > Travel.

### Added
- **Battleground Rep Off the Rep Bar (`Queue.lua`):** Entering a battleground switches your reputation bar to its faction (Frostwolf Clan, Warsong Outriders, League of Arathor and the rest). EZGG now puts back the faction you were watching before, or no rep bar if you weren't watching one, and keeps it that way when you leave. If you were already watching a battleground faction when you went in, it's left alone. Turn it off with "Keep battleground rep off the rep bar" under HUD & Widgets in the EZGG menu.

## [0.3.25] - 2026-12-14

### Changed
- **Restock Counter Steps Aside in Battlegrounds and Arenas (`UI.lua`):** The counter sits at the top of the screen, right where battlegrounds show their score (flag captures, bases, reinforcements). It now hides while you're in a battleground or arena and comes back when you leave. To keep it, tick "Show the counter in battlegrounds & arenas" in Options under Restock & Alerts.

## [0.3.24] - 2026-12-14

### Added
- **Queue Pop Timers (`Queue.lua`, `/ezgg queue`):** When a battleground or arena queue pops, a bar counts down the time left to accept, one bar per invite, coloured by battleground (Alterac Valley blue, Warsong Gulch green, Arathi Basin gold, arenas red), and a Dungeon Finder bar if the game offers one. Click a bar to enter: it presses the Enter button on the game's own popup, as addons aren't allowed to accept an invite themselves. With two invites at once, only the one the game's popup is showing can be clicked from its bar. The time turns red with 15 seconds left, with one warning sound (`/ezgg queue sound` turns it off), and the game's taskbar icon flashes when a queue pops. During a fight, a bar that pops shows its timer but can't be clicked until the fight ends, as WoW won't let addons set up click buttons in combat; the game's popup works the whole time. Turn the bars off under HUD & Widgets in the EZGG menu; `/ezgg queue test` shows an example bar, and `/ezgg move` moves them.

## [0.3.23] - 2026-12-14

### Fixed
- **Argent Dawn Button Couldn't Switch Off (`Dawn.lua`):** If the Commission was already on before EZGG was watching (put on by hand, or before the button existed), clicking the button only said it didn't know which trinket to swap back. It now puts on your best trinket from your bags instead (highest item level), and says so; with no other trinket in your bags it just takes the Commission off. EZGG now also watches both trinket slots, so it knows what a Dawn trinket replaced however it went on, including when the game puts it in the other slot than asked.

## [0.3.22] - 2026-12-14

### Fixed
- **Grey Smudge on the Minimap Logo (`UI.lua`, `Media/logo-mini.tga`):** The logo's "EZ" fades from pale cream to gold, which at the minimap button's small size looked like a grey shadow across the E. The minimap button now uses a copy of the logo with the EZ in solid gold. (New image files load on a full game restart, not `/reload`.)

## [0.3.21] - 2026-12-14

### Changed
- **New Default HUD Layout (`Goals.lua`, `Theme.lua`, `UI.lua`, `Waypoint.lua`, `Dawn.lua`):** The default spots now follow a tried-and-tested layout that keeps the middle of the screen clear, instead of stacking the counter, alert banner and waypoint arrow at the top and the mount button and potion bar under your character. The restock counter sits on the top edge; the alert banner is upper middle; the waypoint arrow is low and centred, above the action bars; the goal tracker is on the right, about a third of the way down; the mount button is just right of your character with the Argent Dawn button beside it (it follows the mount button if you've moved that); and the Quick Potion Bar sits at the bottom, right of centre. Positions are measured from the nearest edge or the centre, so they land in the same place on any screen size. Anything you've already moved stays where you put it. The alert banner no longer slides under the waypoint arrow, as the two are now far apart.

## [0.3.20] - 2026-12-13

### Added
- **Argent Dawn On/Off Button (`Dawn.lua`, `/ezgg dawn`):** A button beside the mount button that shows while you carry the Argent Dawn Commission (the Seal or Rune of the Dawn are used first if you have them). Click it to put the trinket on in place of your weakest trinket (the lower item level, an empty slot first; right-click to always use the top or bottom slot), and click again to swap that trinket back. Gear can't change in combat, so a click during a fight waits for it to end (click again to cancel). It's grey when off, and glows gold when off in the Plaguelands, Scholomance or Stratholme, with a chat nudge on arrival, plus one when you leave with it still on. Shift+drag to move, Ctrl+wheel to resize; hide it from its right-click menu or under HUD & Widgets in the EZGG menu, and `/ezgg dawn` brings it back.

## [0.3.19] - 2026-12-13

### Added
- **Gathering Alerts (`Gather.lua`, `/ezgg gather`):** A pop-up and a ding when an herb, an ore vein or a skinnable corpse is right next to you, coloured by skill-up chance. Only for the gathering professions you have, and only when your skill is high enough (herb and ore skill levels for every Classic node are built in; corpses that need Herbalism or Mining count too). Each node or corpse alerts once. Toggles for herbs, ore, skinning and a chat line are in Options > Alerts & Marks. The game only tells addons about a node when it becomes your Soft-Interact target (about 10 yards), so this is a close-range nudge; the minimap's Find Herbs / Find Minerals still reach further. `/ezgg gather setup` turns Soft-Interact on all round you, with the game's icon floating over nearby nodes; gatherers who have it off get a one-time tip at login.

## [0.3.18] - 2026-12-13

### Fixed
- **Quest Mob Names in Lower Case (`QuestMarks.lua`):** When a quest mob was highlighted, the on-screen alert, the chat line, the mob's tooltip and the dungeon checklist showed the objective in lower case (*ravasaur matriarch*), while the quest name beside it was capitalised. Names are still matched without regard to case, but now show as the game writes them (*Ravasaur Matriarch*).
- **Lower-Case Labels (`CraftUI.lua`, `Dungeons.lua`, `Market.lua`, `MarketUI.lua`, `Profit.lua`, `Trade.lua`):** Short status labels now start with a capital letter: *Can make 3*, *Need 2 Thick Leather*, *Have 4 / 10*, *Buy*/*Farm*/*Craft*, *Known*, *Done*, *Ready*, *In bank* in the Crafting window; *Get now*, *In log*, *Turn in*, *Owned*, *Upgrade*, *Next* in the Dungeons and Attunements lists; *Old price* in the Market window and tooltips; and *Sells*, *Mats*, *Rising*, *Make 3* on Craft Profits rows.

## [0.3.17] - 2026-12-13

### Changed
- **Quest XP Says "XP" (`Theme.lua`, `Goals.lua`, `Attune.lua`, `Dungeons.lua`):** The number after a quest in the tracker, the Attunements list and the Dungeons quest list (*6.4k*) didn't say what it was. It now reads *6.4k XP*, in the soft purple tooltips already use for XP, instead of grey.

## [0.3.16] - 2026-12-13

### Fixed
- **Empty Boxes Instead of Symbols (`Theme.lua`, `CraftUI.lua`, `Secrets.lua`, `Undermine.lua`, `Dungeons.lua`, `Goals.lua`):** The game's fonts have no ▸ ▾ ● ✓ ★ ≡, so they showed as empty boxes: the expand/collapse arrows on the Crafting window's sections, the ticks and dots in the Secrets window and the Undermine Reals tracker, the pinned star, and "≡ menu" in tracker tooltips. They are now built-in game icons (plus/minus buttons, the ready-check tick, a yellow dot, the star raid marker), or plain words for the tracker menu. A new check in `tools/test-tooltips.lua` fails the build if any text uses a character the game's font can't draw.

## [0.3.15] - 2026-12-13

### Fixed
- **Market Window Status Text Running Into the Title (`MarketUI.lua`):** With the new *Gold* and *Craft profits* buttons, "7509 items · Last scan: 3h ago" overlapped the window title. The title is now *Market Analytics*, and the status text sits between the title and the buttons, cut short rather than overlapping if space runs out.

## [0.3.14] - 2026-12-13

### Fixed
- **Minimap Button Logo Still Off-Centre (`UI.lua`):** 0.3.13 moved the logo from low-right to slightly high-left of the ring. It now sits halfway between, on the ring's centre, and the logo and its backing use even sizes so their edges land on whole pixels instead of being rounded differently at different UI scales.

## [0.3.13] - 2026-12-13

### Added
- **Gold Ledger (`Ledger.lua`, `/ezgg gold`, or *Gold* in the Market window):** EZGG now notes every change to your gold and files it under where it came from, judged by what was open at the time: AH sales, AH refunds, AH purchases and deposits, vendor sales and purchases, repairs, loot, quests, training, flights, trades, mail and postage, bank slots, or *Other* when it can't tell. AH sales are read from the sale mail itself, so each one records the item, its sale price and the cut the Auction House took. The Gold view in the Market window shows money in, money out and the net for today, yesterday, the last 7 or 30 days, for this character or all your characters; an Auction House summary (sold for, AH cut, bought, deposits paid and lost, net); your best sellers; and the gold each character has. Daily detail is kept for 62 days and monthly totals for two years. AH sales count when you take the gold from the mail. Built into EZGG: no other addon needed.

### Fixed
- **Minimap Button Logo Off-Centre (`UI.lua`):** The EZGG logo and its dark backing sat 1px right and 2px low inside the minimap button's ring. They're now centred on the ring, where standard minimap buttons put their icons.

## [0.3.12] - 2026-12-13

### Added
- **Craft Profits (`Profit.lua`, `/ezgg profit`):** A new **Profit** tab in the Crafting window (also opened by *Craft profits* in the Market window) lists every recipe you know with what it earns at the prices EZGG has seen on the AH: the sale price after the 5% Auction House cut, minus the materials at the cheaper of the AH or a vendor. Recipes are grouped into *Money makers*, *Break even or a loss* and *Missing prices*, best earners first. Each row shows the sale price, material cost, how many are listed (amber when only a few are, so it may sell slowly), whether the price is rising or falling, and how many you can make right now. Hover for each material's price and where it comes from, and whether crafting beats selling the materials if you farmed them yourself; click for the item's price history, Shift-click to link it. EZGG reads your recipes from your own profession window and remembers vendor prices from every vendor you open, so it works without any other addon.

### Fixed
- **Neutral Auction House Mixed Into Your Faction's Prices (`Market.lua`, `MarketUI.lua`):** Booty Bay, Gadgetzan and Everlook share one neutral Auction House between the factions, with its own prices and a 15% cut, but EZGG saved a scan there as your faction's prices and history. Each house now keeps its own prices. EZGG uses the house you're standing at while an AH is open; otherwise a new switch next to the Market window's search box picks your faction's house or the neutral one. That choice also sets which prices and cut the Profit tab uses. Item tooltips show the other house's price on a second line when EZGG has one. Neutral scans saved before this update stay mixed into your faction's history, and the next faction-AH scan replaces those current prices.

## [0.3.11] - 2026-12-12

### Added
- **Undermine Reals Tracker & Pix Xizzix's Rewards (`Undermine.lua`, `/ezgg reals`):** A new tracker section from level 55 (or as soon as you hold Reals) shows the Reals you've earned today, your total against the carry cap, and when the daily reset comes. Inside a dungeon it lists the bosses that already paid you Reals today, so you know which ones still do; outside, it sums up today's dungeons. It warns you when you're at the cap. At level 60 it also reminds you to pick up the weekly *In Demand* quest from Pix Xizzix in Booty Bay, follows it while it's in your log, and shows it as done until the weekly reset. Click the section for Pix's full reward list (36 items, with icons, prices and what you can afford; hover for the item tooltip, Shift-click to link, Ctrl-click to try on), right-click for a map arrow to Pix. Built into EZGG: no other addon needed.

### Changed
- **Easier-to-Read Tooltips (`Theme.lua` and every window):** Tooltips had a lot of dim grey text, especially the "how to use" lines, which made them slow to read. All EZGG tooltips now share one style: lines that say what a click does (*Left-click: … · Right-click: … · Shift+Drag: …*) show the button in gold and what it does in near-white, and notes and explanations are a light blue-grey instead of dark grey.

### Fixed
- **"Create Auction" Stuck Greyed Out (`Market.lua`):** On WoW: Forever the game sometimes reports no deposit for an item, and Blizzard's Sell tab then errors every time the Auction House sends a request (`attempt to compare nil with number` in `CanPostItem`), so the Create Auction button never updates and stays greyed out. EZGG now treats an unknown deposit as 0 so the button check completes; the server still charges the real deposit when you post.
- **"You're Doing That Too Fast" While Selling During an AH Scan (`Market.lua`):** An EZGG Scan AH still running in the background used the same request budget as your posts, so the next post could be refused. The scan now pauses while you're on the Sell tab (it tells you so in chat) and carries on when you leave it.
- **Market "In Bags" Counting Bank Items and Already-Posted Items (`Market.lua`, `MarketUI.lua`):** The Market window's *In bags* count also included what EZGG last saw in your bank, and it didn't update when items left your bags. Bags and bank are now shown separately (*In bags: 3 · In bank: 5*), and the window refreshes as soon as you post, sell or bank something.

## [0.3.10] - 2026-12-12

### Fixed
- **Potion Bar Slot Picker Missing Potions (`UI.lua`):** The slot picker only listed the first 22 bag items A–Z, so potions late in the alphabet (like *Superior Healing Potion*) never showed up once your bags held enough consumables. It now lists everything, with potions first, then elixirs & flasks, bandages, food and the rest. Recipes no longer clutter the list.
- **Long Pick Lists (`UI.lua`):** Pop-up lists longer than 36 rows (the picker's settings rows were also cut off) now scroll with the mouse wheel or the *more above / below* rows instead of dropping what didn't fit.
- **Quest Alerts Overlapping the Waypoint Arrow (`Theme.lua`, `Waypoint.lua`):** Quest alerts popped up right on top of the Waypoint Arrow. While the alert banner is at its default spot it now sits just under the arrow whenever the arrow is up, and moves back when it goes away. Once you drag it somewhere yourself it stays exactly there.
- **Two "LOOT" Pop-Ups per Kill, Even for Corpses You Can't Loot (`QuestMarks.lua`):** A kill that drops a quest item showed both an alert banner and a separate Loot Reminder box with the same "LOOT ..." text. Now it's just the alert banner (plus the chat line and ding), and it stays up for 10 seconds instead of 4 so it's harder to miss; the Loot Reminder box is gone. It also no longer fires for a corpse that has nothing for you (tapped by another player, or not your loot under the group's loot rules). The loot bag on the target frame follows the same rule.
- **Can't Grab Some HUDs in Edit Mode (`Theme.lua`):** Overlapping Edit Mode handles all sat at the same level, so the Waypoint Arrow's handle took every drag meant for the Alert Banner underneath it. Smaller handles now sit on top of larger ones, so each has an edge you can grab.

### Added
- **Dungeon Quests in the Zone List Too (`Goals.lua`, `UI.lua`):** Quests from dungeons and attunements you track used to vanish from their zone in the tracker and appear only in the dungeon / attunement section, which was easy to miss. They now also show under their zone, tagged like *[Scholomance]* or *[Onyxia's Lair]*. On by default; turn it off with *Dungeon quests in zone list too* in the tracker's menu or in Settings for a shorter tracker.
- **Drag & Drop onto the Potion Bar (`UI.lua`):** Drag an item from your bags (or character sheet) onto a slot to put it there, or onto the `+` tab to fill the next free slot. Picking an item up and clicking a slot works too. Only usable items are taken (consumables and anything with a *Use:* effect); the item stays in your bag. Out of combat only.

## [0.3.9] - 2026-12-11

### Fixed
- **`ADDON_ACTION_BLOCKED` on `EZGGMountButton:SetScale()` in Edit Mode (`Theme.lua`, `UI.lua`):** Ctrl+Wheel resizing of the Mount button and Potion Bar is now saved (it wasn't, so opening Edit Mode tried to "restore" the size on a secure button), and entering Edit Mode no longer re-applies layout to secure buttons.
- **One-Button Fishing Key No Longer Hijacks Your Keybinds (`Fishing.lua`):** The fish key set from EZGG is now a temporary override that's only active while a Fishing Pole is equipped and out of combat — Mouse Wheel, number keys etc. keep their normal action the rest of the time. A key you bind in Blizzard's Key Bindings still works (and reels in too). A 0.3.8 fish key is moved over automatically (alts sharing account-wide bindings may need to set it once). Soft-Interact settings changed for bobbers are restored when you unequip the pole (unless you set them yourself via Fast Interact).
- **Fishing Polish (`Fishing.lua`):** A third quick right-click after a double-click cast no longer recasts; the *Set Fish Key* button no longer swallows Tweaks window scrolling; Swap Back no longer forgets a weapon that wasn't in your bags.
- **Travel Gear (`Macros.lua`):** "Normal gear not found in bags" now shows once instead of after every fight.
- **Waypoints (`Waypoint.lua`):** Switching to a location that can't take a map pin clears the old pin, and `/way` reads both coordinates on the same scale.
- **Warcraft Classic Skin Crash (`Theme.lua`):** Choosing the *Warcraft Classic* window skin no longer breaks checkboxes, the Settings panel, Tweaks/Welcome windows and tracker chevrons (the skin's accent color pointed at a missing palette entry). A failing style step can also no longer freeze every later HUD style change for the session.
- **Attunements Window Error (`Attune.lua`):** Fixed the Attunements / Tier 0.5 window erroring on any step that's ready to pick up.
- **Quest Mob Kill Detection & Target Badges (`Core.lua`):** Events now filter units per handler, so the hunter-pet health check no longer hides target/focus/boss health events from quest marks.
- **Profession Cooldowns Showing ~51 Days (`Crafting.lua`, `Goals.lua`, `UI.lua`):** Salt Shaker, Mooncloth and Transmute timers started before your PC booted no longer show ~51 days (WoW's 32-bit timer wrap) — in tracker text, the tracker's Salt Shaker button, the Potion Bar and the profession-cooldown pop-up bar; already-saved wrong timers heal themselves.
- **Tier 0.5 Tracker Row (`Attune.lua`, `Dungeons.lua`):** The auto Tier 0.5 row now says *Pick up* (quest giver), *T0.5 Quest* (objectives & farm zone) or *Turn in* correctly instead of swapping them, shows objective progress, points at your class's quest variant, and its arrow works. It now appears only while a Tier 0.5 quest is in your log. Bodley arrows point to his spot in Burning Steppes.
- **Secrets Progress (`Secrets.lua`):** "Pick up" steps count as done once the quest is in your log (Smolderweb, Weevil…), and Musical Gustjumper stays done after you learn the pet.
- **Quest Item Buttons in Combat (`Goals.lua`):** Tracker quest-item buttons fade out instead of staying clickable in the wrong place when the tracker hides or reflows during combat.
- **Crafting Scan Prompt (`Crafting.lua`):** Learning a recipe for a profession EZGG hasn't scanned yet no longer hides the "open it once so EZGG can scan" prompt.
- **AH Quick Buy Safety (`Market.lua`):** A double-click can no longer confirm a purchase at a locked price you haven't seen, you're warned when the price rises more than 10% after you click Buy, and the "Bought N x Item for …" confirmation prints again.
- **AH Shopping Drawer No Longer Re-Buys Mailed Items (`Market.lua`, `MarketUI.lua`):** Auction purchases waiting in your mailbox are now remembered across `/reload` and logout (per character) until they reach your bags, so the drawer stops offering to buy them again. Rows show "N in mail", custom shopping entries count down as purchases arrive (and clear at 0), and nothing stays stuck past the 30-day mail limit.
- **AH Full Scan Double Counting (`Market.lua`):** A full Auction House scan no longer counts earlier pages twice (which inflated volume and listing counts) or requests each next page twice.
- **Old Prices Shown as Deals (`Market.lua`):** Prices more than 7 days old are marked *old price* and never flagged as a deal or price move; crafting cost estimates ignore prices older than 45 days.
- **Selling Several Kept Items (`Keep.lua`):** Selling more than one item-locked item at once now warns about every one of them and offers to buy them all back.
- **Pickpocket Loot (`Collector.lua`):** Pick Pocket is no longer recorded as a kill and mob drop, and no longer causes the real corpse loot to be skipped.
- **Shift+Right-Click on the Potion Bar (`UI.lua`):** In *Either click* mode, Shift+Right-click now only opens the slot editor instead of also drinking the potion.
- **One-Button Fishing (`Fishing.lua`):** After a fight that starts while your bobber is out, the fish key reels in again instead of recasting; Auto-Lure skips lures your Fishing skill can't use yet instead of getting stuck.
- **Crafting Shopping List (`Goals.lua`):** Transmutes and Mooncloth (cooldown crafts) are no longer planned as "make N today", and looping recipes (Earth ↔ Life, Water ↔ Undeath) no longer double-count needs. Batch crafts and crafts in flight during `/reload` count down correctly.
- **Dungeon Waypoints (`Dungeons.lua`, `TradeData.lua`):** Haleh (Winterspring) steps get a zone and an arrow again, and dungeon-quest zones are no longer dropped from the built-in zone list (arrows without QuestieDB). Open-world dungeon prerequisite quests get their `[Dungeon pre]` tag.
- **Quest Mark Range Checks in Combat (`QuestMarks.lua`):** Item-range probes on hostile units are skipped in combat, where the client restricts them.
- **Fast Interact Keybind (`Tweaks.lua`):** A key the game refuses to bind is no longer reported as bound.
- **Collector Viewer (`Collector.lua`):** `/ezgg collect view` no longer errors on quests shared by a party member or started from an item.

### Improved
- **Smoother HUD (`UI.lua`, `Theme.lua`, `Waypoint.lua`, `Macros.lua`):** The Mount button no longer rescans your whole mount collection on every buff change, the Potion Bar tooltip-scans each item once per session instead of on every bag change and batches cooldown updates, the alert banner stops rebuilding itself every frame, the 3D arrow does far less work per frame, and *Upgrade All* spell ranks rescans once instead of per slot.
- **Faster Market Window (`Market.lua`, `MarketUI.lua`):** Price analysis is cached per item, the search box and AH browse updates are debounced, and bag counts are read once per refresh instead of once per item.
- **Fewer Tracker Rebuilds (`Goals.lua`, `Attune.lua`, `Secrets.lua`, `Dungeons.lua`, `QuestMarks.lua`):** A quest-log update now triggers one tracker rebuild instead of up to three, the tracker skips all work while hidden, Tier 0.5 work only runs when it's shown, Dungeons sidebar summaries are cached, and quest marks only rebuild when your quests or objectives actually change (and inspect just the new nameplate when a pack comes into view).
- **One Version Check (`Core.lua`):** Merged two duplicate peer version checks — you'll see a single "newer version available" notice.
- **Less Work Every GCD (`Crafting.lua`):** The profession-cooldown refresh only rebuilds the tracker and crafting window when a cooldown's state actually changes, instead of on every global cooldown in combat.
- **Smaller Market Data (`Market.lua`):** Price history older than 45 days, and items not seen on the AH for 45 days (watched items are kept), are pruned at login so `EZGGMarketDB` stops growing forever.
- **Release Checks (`.github/workflows`):** Every push and release now runs the Lua syntax check, lint and all offline tests on the build server, and a release only publishes when its tag matches the add-on version and is the newest tag.

## [0.3.8] - 2026-12-11

### Fixed
- **Blizzard Edit Mode Taint & Combat Safety (`Theme.lua`):** Fixed `[ADDON_ACTION_BLOCKED]` on `EZGGMountButton:SetScale()` when opening **Esc → Edit Mode** — switched EZGG's Edit Mode hook from Blizzard's `EventRegistry` to an isolated `EditModeManagerFrame` `OnShow`/`OnHide` post-hook deferred via `C_Timer.After(0)` so Edit Mode can never be tainted or block layout saving, and guarded all HUD scale/position updates against combat lockdown.
- **Removed Leftover Floating Skin/Fish Prompts (`UI.lua`):** Completely removed the leftover `EZGGSkinPrompt` and `EZGGFishButton` blocks (eliminating the `UI.lua:2039` `SetColorTexture` error for skinners) and upgraded the Tweaks `Set Interact Key` capture button to accept `MB4`/`MB5` mouse side buttons.

### Added & Improved
- **True 1-Button Cast & Reel Fishing (`Fishing.lua`, `Bindings.xml`, `Tweaks.lua`, `Core.lua`):**
  - **1-Key / 1-Mouse-Button (`MB4`, `MB5`, Middle-Click, Mouse Wheel, or any key):** Press when idle to cast **Fishing** (automatically applying your best bag lure first if **Auto-apply best Lure** is enabled and your pole has no lure active); while your bobber is in the water, EZGG dynamically overrides that **same exact button** to `INTERACTTARGET` so pressing it again on the splash reels in & auto-loots, then resets immediately back to Cast!
  - **Double Right-Click Anywhere on the Water:** When a Fishing Pole is equipped (out of combat), quick Double Right-Click casts when idle and reels in when bobbing — while single Right-Click + drag still turns your camera normally.
  - **Combat-Safe & Pole Swap (`/ezgg fish`):** Uses `SecureHandlerStateTemplate` (`[combat] -> self:ClearBindings()`) so entering combat can never leave a stuck bind, plus 1-click **`Equip Pole` / `Swap Back`** (remembers & restores your combat MH/OH weapons) in **Tweaks**, `/ezgg fish`, and the Minimap menu.
- **Crisp 32×32 Tracker & Menu Emblem (`Media/logo-sm.tga`, `Goals.lua`, `Theme.lua`, `UI.lua`):** Added a dedicated supersampled `32×32` small-size emblem with a solid metallic emerald rim so the tracker header (`21×21`) and menu icons stay razor-sharp without bilinear ring aliasing, plus a circular additive hover glow.

## [0.3.7] - 2026-12-11

### Fixed
- **Crafted / Trade-Good Quest Zone Grouping (`Goals.lua`):** Non-Quest items (Consumables like *Rugged Armor Kit*, Trade Goods like *Rugged Leather* / *Runecloth* / *Mithril Bar*, and multi-zone world drops) no longer hijack quests out of their Quest Log zone or display misleading `-> Tanaris` arrows when QuestieDB lists a random world-drop mob in another zone (e.g. *Leather for Inclement Weather* stays cleanly under *Mount Hyjal*). Also prioritized Quest Log zone over unrelated zones in objective spawn selection.
- **False "Quest Pickup Nearby" Alerts on Map / Tracker Hovers (`QuestMarks.lua`):** Hovering World Map pins, Quest Tracker entries, or Quest Log tooltips whose title matches a quest world object (such as *Bijou's Belongings*) no longer fires a false nearby pickup alert (including while on a flight path).
- **Collapsed Quest Log Banner False Positives (`Goals.lua`):** Stopped showing the `+ N collapsed Quest Log headers` warning when `C_QuestLog` already returns every quest in your log (as on WoW: Forever 1.60.1 / Midnight 12.0), and removed a duplicate warning block.

### Improved
- **Quick Potion & Gadget Bar 1-Click Clear at Top (`UI.lua`):** Moved **`None — Clear this slot (empty)`** (and **`None — Remove this slot from bar`** for auto-collapsing extra slots 5–8) to the very top of the slot picker popup so you never have to scroll past your bag items to clear a slot.
- **Hub Opens to Dungeons & Remembers Last Tab (`Theme.lua`, `UI.lua`, `Core.lua`):** Left-clicking the minimap button or typing `/ezgg` now opens straight to **`Dungeons`** (the first tab) instead of Settings, and remembers whichever Hub tab you visited last (`/ezgg options` / `settings` still jump directly to Settings).

## [0.3.6] - 2026-12-11

### Fixed
- **Critical Movement / Keybind Fix (Removed Floating Skinning Pop-Up):** Removed the floating `EZGGSkinPrompt` popup whose build-time `OnKeyDown` hook could swallow `WASD` movement and keybinds when visible (and could trigger combat protection warnings). Fast Skinning, Fishing bobbers, and quick pickups now run purely via the clean **1-Click Interact Keybind** card at the top of **Tweaks** (`/ezgg skin [key]` / `/ezgg interact [key]`) — bind `F`, Mouse Wheel, or `MB4`/`MB5` with zero floating popups or combat taint.
- **Buff Food Counted in Food Restock (`Items.lua`):** Expanded food detection to recognize Classic & WoW: Forever buff foods (such as *Tender Wolf Steak*, *Grilled Squid*, *Smoked Desert Dumplings*, *Nightfin Soup*, and custom Forever foods via secret-safe `C_TooltipInfo`) while keeping alcohol excluded, so you won't get false low-food alerts when carrying buff food.
- **Top Status Bar `Reals` Overflow:** Fixed the horizontal counter bar width calculation (`GetUnboundedStringWidth()` + per-icon padding) so right-edge counts like `Reals 32` never overflow past the bar border.
- **Market Filter Tab Selection:** Fixed clicking an empty Market Analytics filter tab bouncing immediately back to `All`; tabs now stay selected with a clear explanation when empty.

### Added & Improved
- **Market Analytics `Movers` Tab (Top Price Drops & Rises):** Replaced `Deals` with factual **`Movers`** showing **Top 10 Price Drops** and **Top 10 Price Rises (Good to Farm / Sell)** vs each item's rolling average, with independent **`Show 10 more`** / **`Show top 10`** controls and honest `PRICE DROP` / `PRICE RISE` badges.
- **Hub Scale & Readability Polish:**
  - Set default **Hub Scale** to **`Comfortable (108%)`** and added a 1-click **`Hub size:`** picker (`95%` / `100%` / `108%` / `115%` / `125%`) in **Settings → HUD & Style**.
  - **Full Warcraft Classic Theme Sync:** Tracker header, section bars, chevrons, progress fills, and Settings checkboxes now dynamically switch to warm burnished gold & dark oak when using the **Warcraft Classic** skin.
  - **Attunements & Tier 0.5 Readability + Cross-Links:** Added dark translucent step cards, left status accent bars, crisp uppercase badges (`NEXT`, `IN LOG`, `TURN IN`, `LATER`), higher-contrast typography, renamed window to **`Attunements & Tier 0.5`**, fixed the truncated `Tier 0.5 Quest Chain` tab label, and added direct **`Dungeon Sets` ↔ `Tier 0.5 Quest Chain`** jump buttons.
  - **Redesigned Dungeons Left Sidebar:** Taller 34px zebra-shaded rows with level-bracket coloring, right-aligned quest progress (`Done` / `3/10` / `10q`), colored `Horde`/`Alliance` tags, and cyan `[F]` Forever badges.
  - **Cleaned Settings Checkboxes:** Replaced leading `...` sentence-fragment labels in Alerts & Marks and Don't-Sell Guard with crisp standalone labels.
- **100% Anonymous Local Data Collector + `View / Export` Window:** Stripped `db.chars` so `EZGGCollectedDB` never records character or realm names, added a visible **100% Local & Private** notice + 2-click **`Clear Data`** button in **Settings → Add-ons**, and added a themed **`View / Export`** popup (`/ezgg collect view` / `export`) with a plain-English transparency preview and 1-click valid JSON export.
- **Upgraded New Player Quick-Start (`/ezgg welcome`):** Added 1-click Theme picker (`Emerald Forged`, `Warcraft Classic`, `Atmospheric Glass`, `Clean Slate`) alongside HUD Layout presets, universal Day-1 basics (EZGG Tracker, Don't-Sell Guard, Travel Gear), and a privacy reassurance line.

## [0.3.5] - 2026-12-10

### Added
- **Quest Hub Town Tags on Tracker:** Recognizes 28 major Classic & WoW: Forever quest hub towns (*Booty Bay*, *Gadgetzan*, *Everlook*, *Light's Hope*, *Cenarion Hold*, *Ratchet*, *Thorium Point*, *Kargath*, *Morgan's Vigil*, *Flame Crest*, *Theramore*, *Camp Mojache*, *Feathermoon*, *Marshal's Refuge*, etc.) and displays a crisp single-line hub tag right on zone headers (e.g. `Stranglethorn Vale · Booty Bay`) and turn-in lines (`Turn in: Pix Xizzix · Booty Bay`).
- **Collapsed Quest Log Header Detector:** Detects when Blizzard's Quest Log (`L`) has collapsed zone headers hiding quests from the WoW API and displays a 1-click **`+ N collapsed Quest Log header (click to expand)`** row at the bottom of the tracker so no active quest is ever silently missed.

### Fixed
- **Subzone `here` Matching & Live Quest Events:** Zone Quest Tracker now matches `GetSubZoneText()` (e.g. *Booty Bay* inside *Stranglethorn Vale*) so subzone quests float to the top as `here` instead of auto-collapsing, and listens to `QUEST_ACCEPTED`, `QUEST_REMOVED`, `QUEST_TURNED_IN`, and `ZONE_CHANGED_INDOORS` for instant tracker updates. Added an automated quest-completeness invariant test verifying every active quest in `C_QuestLog` appears in the tracker under both destination-zone and default-zone grouping.

## [0.3.4] - 2026-12-10

### Added
- **1-Click Fast Skinning Button & Instant Auto-Loot (`/ezgg skin`, Tweaks tab):**
  - Floating **`CLICK TO SKIN!`** pop-up appears automatically when a looted, skinnable corpse within your skill level is in range (only when you know **Skinning** and carry/equip a Skinning Knife, Finkle's Skinner, or Zulian Slicer).
  - Left-Click the pop-up directly out of combat to skin in 1 click (powered by Blizzard's combat-safe Restricted Environment `SecureHandlerEnterLeaveTemplate` + combat state driver so Left-Click can never get stuck), and tap your bound Interact Key (`[F]`) to skin even mid-combat!
  - Featured **Fast Skinning & Interact Key** card at the top of the **Tweaks** tab: click **`Set Skin Key`** and press any key or Mouse Wheel to bind `INTERACTTARGET` and enable wide Soft-Interact (`SoftTargetInteract = 3`, `SoftTargetInteractArc = 2`, `SoftTargetIconInteract = 1`) + 1-frame **Instant Fast Auto-Loot** (`LOOT_READY`).
- **On-Use Equipped & Bagged Gear on Quick Bar (`EQ -> USE -> BACK`):**
  - Quick Potion & Gadget Bar picker now scans all **equipped slots (1–19)** and bags for any activatable equipment (necks, trinkets, rings, helms, cloaks, boots, weapons, shields — including WoW: Forever custom gear via a tooltip `"Use:"` fallback) under a dedicated **`ON-USE EQUIPMENT (EQUIPPED & BAGS)`** section.
  - Added a clean **3-state `EQ -> USE -> BACK` lifecycle** + per-slot **`Auto-swap back after use: ON / OFF`** toggle (defaults to Manual for wear-and-keep items like *Amulet of Draconic Subversion*, *Drakefire Amulet*, *Spectral Essence*, *Argent Dawn Commission*, and *Onyxia Scale Cloak*; Auto for quick gadgets like *Luffa*) plus instant **`Alt + Click`** swap-back anytime.

## [0.3.3] - 2026-12-10

### Fixed
- **Zero-Taint Bag Overlays (`UseContainerItem` fix):** Moved bag padlock and quest-keep badges off Blizzard's secure `ContainerFrameItemButton` frames onto an external EZGG overlay host tracked in a weak table, and removed redundant `tt:Show()` calls inside `TooltipDataProcessor.AddTooltipPostCall` (`Keep.lua`, `Trade.lua`, `QuestMarks.lua`), fixing an `[ADDON_ACTION_FORBIDDEN] UseContainerItem()` taint block when right-clicking consumables in Combined Bags.

## [0.3.2] - 2026-12-10

### Added
- **Profession Cooldown Pop-Up Bar & Bank Reminders:** Smart bank-aware alerts for Leatherworking (**Salt Shaker / Refined Deeprock Salt**), Tailoring (**Mooncloth**), and Alchemy (**Transmutes**, including Forever's *Transmute: Legionite* & *Alchemist's Stone*). Notifies you what's missing or sitting in your bank (including right when you open your bank!), and pops up a floating **1-click Craft button** (supporting multiple professions side-by-side) as soon as all items are in your bags — then vanishes cleanly once crafted.
- **Auto-Locked Profession Tools & Crisp Gold Padlock Icon:** Automatically protects essential tools for your known professions (**Salt Shaker**, **Philosopher's / Alchemist's Stone**, **Arclight Spanner**, **Gyromatic Micro-Adjustor**, **Blacksmith Hammers**, **Mining Pick**, **Skinning Knives**, **Runed Enchanting Rods**, **Flint and Tinder**, and **Fishing Poles**) against accidental deletion and vendoring, with a crisp standalone gold padlock badge on bags and 1-click unlock override in **Gear & Macros → Locked Items** (or `/ezgg unlock [item]`).
- **AH Shopping Drawer Direct 2-Click Quick Buy & Auto-Populated Craft Goals:** Your active Craft Goals (e.g. *Blue Suede Shoes x5*) now auto-populate directly into the docked AH Shopping Drawer with all missing reagents, plus a direct **`Buy xN` → `CONFIRM xN`** Quick Buy flow using `C_AuctionHouse.StartCommoditiesPurchase` / `ConfirmCommoditiesPurchase` that checks items off immediately (`Bought (in mail)`).
- **Details-Style Tooltips, Outlined Typography & 2-Line Waypoint Arrow:** Upgraded Minimap and Quick Potion Bar tooltips to clean aligned cards, added crisp outlined titles, tab/button shadows, and warm amber-gold section pips across the Hub, and split long `"Quest: NPC"` waypoint labels into 2 clean lines (bold gold **NPC name** on line 1, **Quest name** on line 2, zero truncation).

### Fixed
- **Trade Mat Source Classification:** Fixed `Crafting.ReagentSource` misclassifying high-demand farm/AH mats (like *Rugged Leather*) as `"vendor"` when 1–2 obscure limited-stock NPCs sell a single unit; vendor-only items now sort cleanly below AH mats in the Shopping Drawer.

## [0.3.1] - 2026-12-10

### Added
- **Peer-to-Peer Update Notifications:** Quietly checks versions with guildmates and party/raid members running EZGG (over hidden `EZGGVer` addon comms) and prints a single non-spammy chat notice per session if a newer release is available.
- **Open Floating 3D Waypoint Arrow:** Redesigned the built-in 3D emerald waypoint arrow to float cleanly and borderlessly over the world (TomTom style) at the classic top-center position (`TOP, 0, -155`) with a larger `56×56` arrow, wider `220px` outlined title & distance text, hover-only close button, and Right-click options to reset position or re-enable a dark box backdrop.

### Fixed
- **Market UI & Shopping Drawer Font Glyphs:** Replaced non-ASCII symbols (`☆`, `★`, `○`, `→`, `✓`) with crisp Classic-safe labels so Market buttons, badges, and Shopping Drawer checkoffs never show missing-glyph boxes in WoW's Friz font.

## [0.3.0] - 2026-12-10

### Added
- **4 Live Window & HUD Skins (`/ezgg` → Settings → HUD & Style):**
  - **Emerald Forged (Default):** Handcrafted antique-bronze & emerald corner brackets, overlapping circular `EZ GG` crest medallion, 3D-beveled buttons, and per-tab painted Warcraft backdrops.
  - **Warcraft Classic:** Native Classic WoW styling with warm dark-oak stone, burnished gold borders & titles, classic crimson-red Warcraft buttons, warm brass HUD panels, and a gold minimap ring.
  - **Atmospheric Glass** & **Clean Slate** with instant 1-click live switching.
- **Built-In 64-Angle 3D Waypoint Arrow (`/way`, `/ezgg way`):** Smooth 3D-perspective emerald directional arrow (`arrow3d.tga`) with live yard distance, smoothed ETA, multi-waypoint auto-advance queue, arrival chime, Blizzard map pin sync, and optional TomTom handoff — zero TomTom required.
- **Built-In AH Market Analytics, Stock Charts & 1-Click Shopping List (`/ezgg market`):**
  - Unified docked AH bar (`EZGG Market | Scan AH | Shop (N)`) on Blizzard's Modern `C_AuctionHouse` (scans in place without popping the Hub, zero 15-min cooldown, strictly monotonic progress, plus passive browse capture).
  - 45-day daily price & supply volume stock charts, **Buy Low (`≤ -22%`) Deals**, **Sell High (`≥ +20%`) Bag Alerts**, Low Supply alerts, Watchlist, and live prices in item tooltips & Crafting Goals.
  - **1-Click Docked AH Shopping List Drawer:** Auto-syncs missing Crafting Queue mats + custom items, jumps Blizzard's AH straight to each item with **Blizzard's Commodity Quantity box pre-filled**, and auto-checks off bought items immediately (`✓ Bought (in mail)`) with a 1-click **`Next Item ->`** flow.
- **All 28 WoW: Forever Dungeons (Lv 13–60):** Expanded `/ezgg dungeons` with a scrollable left sidebar (`All / Classic / Forever` filters, Horde/Alliance/Class filtering, level+faction auto-select, and slash shortcuts) covering all **19 Classic dungeons** (Ragefire Chasm through Dire Maul) and all **9 WoW: Forever custom 5-man dungeons** (*The Hall of Thanes*, *Ruins of Lordaeron*, *Excavation Site: Wetlands*, *City of Dalaran*, *The Drowned City*, *Krol'dok Stronghold*, *Alcaz Prison*, *Blackmaw Hold*, and *The Shaper's Terrace*).
- **Rexxar World Map Patrol Route:** Draws Rexxar's full Onyxia-attunement patrol road across **Desolace, Feralas, and Stonetalon Mountains** right on the World Map (alongside Un'Goro Devilsaur loops) with an on-map toggle button and Settings checkbox.
- **Math-Free Crafting Tracker & Sculpted Minimap Button:** Missing crafting mats now show **`(need X)`** right beside `have/need` (e.g. `Heavy Leather 12/40 (need 28)`), and the minimap button uses Blizzard's sculpted circular `MiniMap-TrackingBorder` ring in EZGG emerald (or classic gold in Warcraft Classic skin).
- **Auto-Populated Tier 0.5 Set Quest on Tracker:** Accepting any Tier 0.5 upgrade quest automatically displays a compact class set section on the HUD tracker with live objectives, farm/turn-in zone, and clickable waypoint.
- **QuestieDB Phantom-Quest Detector & Community Credits:** Passive local collector logs server-verified `GOSSIP_SHOW` quest availability (`/ezgg collect phantom`), plus full Community Credits added in-game (`Settings → Add-ons`), `README.md`, and `CURSEFORGE.md`.

### Fixed
- **Quick Potion Bar Trinket Auto-Swap-Back:** Fixed cursor double-swap bug where equippable use-trinkets (e.g. *Luffa*) re-equipped themselves after use, added `EquipCursorItem` priority + clean `PickupInventoryItem` bag-drop fallback, Midnight 12.0 `issecretvalue()` cooldown guards, post-combat restore, and lock retries.
- **Ground Quest Pickups & Combat-Quiet Alerts:** Fixed duplicate/stale-count ground pickup popups (e.g. Hyjal Berries showing `10/30` right after looting `12/30`) via live `C_QuestLog.GetQuestObjectives` reads + a 1.8s post-loot grace window; silenced secondary mob marks & already-engaged mob banners during combat; condensed alert banners to a sleek Questie-style toast.
- **Midnight 12.0 Combat Hardening & Skin Switching:** Guarded `CheckInteractDistance` in `Collector.lua` & `QuestMarks.lua`, `pos:GetXY()` in `Goals.lua` & `Merchant.lua`, and `GetPlayerFacing()` in `Waypoint.lua`; fixed mutual recursion between `ApplyAllWindowSkins()` and `ApplyHUDStyles()`; removed overlapping `EZGG: goal mats` AH button.
- **Secrets Window Crash:** Fixed `Secrets.lua` scroll list creation using native `UIPanelScrollFrameTemplate` and fixed header/step text layout overlaps via the offline visual UI simulator.

## [0.2.0] - 2026-12-09

### Added
- **Full Rebrand to EZGG:** Unified 7-tab Hub UI (`Dungeons`, `Attunements`, `Secrets`, `Crafting`, `Gear & Macros`, `Tweaks`, `Settings`) with auto-fitting nav bar, custom EZ GG minimap logo, clickable Tracker Hub button, 5-category Settings sidebar, and **4 one-click HUD presets** (*Flagship Glass*, *Clean Minimal*, *Classic Crisp*, *Compact Pro*).
- **WoW: Forever Secrets Tab (`/ezgg secrets`):** Step-by-step guides, Tracker pinning, 1-click `/dance` & `/sing` emotes, and Ta'shkal Hunter helper (8-spot Felblood Scar loop + Mount Hyjal radar).
- **Quick Potion & Gadget Bar:** Expandable 2–8 slot bar with bag-style Right-click use, class-aware Best Buff Food, and trinket swap-back.
- **Travel Mode Mount-Speed Gear Swap & Item Locking (`/ezgg travel`, `/ezgg lock`):** Auto-detect & swap mount gear with combat-safe restore, bag padlocks, delete blocking, and Tier 0 / Tier 0.5 / key protection.
- **Crafting Buff Tags, Group by Set & Spell Rank Upgrader:** Live Forever food/item buff parsing (`+22 SP, +5% XP`), group-by-set recipe view, and auto-popup 1-click action bar spell rank upgrader.
- **Dark-Glass Quest Tracker Upgrades:** Destination-zone quest grouping, live `X/40` Quest Log counter, clickable bag quest-starter buttons, ground object radar (Soft-Interact + mouseover tooltips), and BRD Lyceum Flame Keeper `TORCH!` beacon.
- **Configurable Status Bar & Local Data Collector:** Live Undermine Reals counter + 100% local account-wide coordinate collector & QuestieDB drift analyzer.

## [0.1.0] - 2026-12-05

### Added
- Initial WoW: Forever 1.60.1 release: Restock Reminders & Auto-Buy, Crafting Planner & Goals, Craftsman's Writs & Merchant's Favor, Don't-Sell Guard, Quest-Kill Mob Marks & Loot Reminders, Visual & QoL Console Tweaks, and unified dark-slate + emerald UI theme.
