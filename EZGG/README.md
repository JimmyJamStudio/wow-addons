# EZGG — One Addon Instead of Ten (WoW: Forever 1.60.1)

<p align="center">
  <img src="docs/logo-256.png" alt="EZGG Logo" width="128" height="128">
</p>

**Tired of installing 10+ separate addons just to play WoW: Forever?**

**EZGG** is an all-in-one, **100% standalone, zero-dependency** HUD and companion built specifically for **WoW: Forever 1.60.1 (`Interface: 16001`)**. It combines a sleek Quest & Crafting Tracker, open floating 128-angle 3D Waypoint Arrow, Auction House Market Analytics & Direct 2-Click Shopping Drawer, True 1-Button Cast & Reel Fishing, Profession Cooldown Pop-Up Bar, 1-Click Fast Skinning & Instant Auto-Loot, all 28 Classic + Forever Dungeons, Auto Mount-Speed Travel Gear Swap, Action-Bar Spell Rank Upgrader, Quick Potion & 3-State On-Use Gear Bar, Auto-Locked Profession Tools, and Forever Secrets into one unified 10-tab Hub — with **4 live window skins** including **Emerald Forged** and **Warcraft Classic**.

---

[Roadmap and live test checklist](docs/ROADMAP.md)

## Key Features

### First steps

Click **Start playing** to keep your current settings. Uncheck **Hide Blizzard and Questie quest lists** if you want to keep those lists visible. Questie map pins are unaffected.

- Use the minimap icon or `/ezgg` to open the Hub. It starts on **Home** and remembers your last tab.
- Use `/ezgg home` for quest counts, a dungeon suggestion, crafting progress and shortcuts. Use `/ezgg tour` for a five-step walkthrough or `/ezgg welcome` to reopen the first screen.
- Open **Settings → Simple & Search** and try **arrow**, **mount**, **fishing** or **loot**. Select a result or press Enter for the first match. Escape clears the search.
- Turn off **Show one-time tips in chat** there to silence discovery tips. The advanced sections remain available in the sidebar.

### Unified 10-Tab Hub & 4 Live Window Skins
- **One Seamless Workspace:** Switch between **Home**, **Dungeons**, **Raids**, **Attunements**, **Secrets**, **Crafting**, **Market**, **Gear & Macros**, **Tweaks**, and **Settings** from the docked Hub bar.
- **4 Live Window & HUD Skins (`/ezgg` → Settings → HUD & Style):** **Emerald Forged** (bronze & emerald corner trim, crest medallion, per-tab Warcraft backdrops), **Warcraft Classic** (warm dark-oak stone, burnished gold trim & titles, classic crimson-red Warcraft buttons, gold minimap ring), **Atmospheric Glass**, and **Clean Slate** — plus 4 one-click HUD presets and WoW Edit Mode positioning.

### Floating buttons

Use **Gear & Macros → Floating Buttons**, `/ezgg button` or **+ Floating button** in the minimap or potion bar menu to add up to 12 per character. Drag a bag item, spellbook spell or existing macro onto one. Left-click to use it, like an action bar. Right-click to choose an EZGG shortcut, clear the assignment, add another button or remove it. The mount, fishing and Argent Dawn buttons work the same way. To use right-click or either click instead, pick "Click mode" in any of these buttons' menus. The potion bar holds bag items, so it uses right-click like your bags and has its own click mode.

Drag a button next to another button, or onto any side of the potion bar, and release within 16 UI units to snap above, below, left or right with a four-unit gap. Along the bar it snaps flush left, centered, flush right or anywhere in between. Drag moves one button; Shift-drag moves the whole group, or the bar with everything on it. Pull a follower away to split the group, or hold Alt as you release to skip snapping. Ctrl-wheel resizes a button. You can also use `/ezgg move`. Edit assignments and positions outside combat.

Mount and Dawn also accept manual links. The potion bar can anchor a group. `/ezgg dock on` explicitly returns Mount and Dawn to their automatic row. `/ezgg dock off` disables that row while keeping manual snapping available.

### Raid readiness

Open `/ezgg raid` or `/ezgg prep` for Minimum and Full prep on all nine classes. Switch raids and roles, inspect enchants, choose supplies and send shortages to the Market list. See the [raid checklist and sources](docs/RAID.md).

### Everyday Automation That Just Works
- **Auto Mount-Speed Travel Gear Swap (`/ezgg gear`, `/ezgg travel`):** Auto-detects *Carrot on a Stick*, *Mithril Spurs* boots, *Riding Skill* gloves, and custom Forever mount-speed gear — equips on mount, restores combat gear on dismount (or automatically after combat if dazed), and auto-locks every swapped piece.
- **Utility dock** — Mount and Argent Dawn sit beside the Quick Potion Bar by default whenever available. Drag the bar, or Shift-drag a docked button, to move the dock. Drag a button to detach it. Drop a button beside the bar to snap it back. Ctrl-scroll over a widget to resize it independently. Use `/ezgg dock off` to restore individual positions and `/ezgg dock on` to regroup both buttons. You can also toggle docking in a potion slot's menu. Layout changes wait until combat ends.
- **Quick Potion & 3-State On-Use Gear Bar (`/ezgg potions`):** Combat-safe expandable **2–8 slot** bar with bag-style Right-click use, drag & drop from your bags, class-aware Best Buff Food, and **all equipped & bagged on-use gear** (necks, trinkets, rings, helms, cloaks, weapons). Features a 3-state **`EQ -> USE -> BACK`** flow with per-slot Auto vs Manual swap-back (auto-swaps *Luffa* right after use; keeps disguises like *Amulet of Draconic Subversion* equipped until Click 3 or `Alt+Click`!).
- **Profession Cooldown Pop-Up Bar & Bank Reminders (`/ezgg craft`):** Tracks **Salt Shaker** (3d), **Mooncloth** (4d), and **Alchemy Transmutes** (incl. Forever's *Legionite* & *Alchemist's Stone*), alerts you what's missing or sitting in your bank (including right when you open your bank!), and pops up a floating **1-click Craft button** (multi-profession side-by-side!) as soon as all mats are in your bags — then vanishes once crafted.
- **True 1-Button Cast & Reel Fishing (`/ezgg fish`, Tweaks tab):** Bind any key or mouse button (`MB4`, `MB5`, Middle-Click, Mouse Wheel) to cast **Fishing** (auto-applying your best bag lure first) and dynamically switch that **same button** to `INTERACTTARGET` while bobbing to reel in & auto-loot — plus optional **Double Right-Click anywhere on the water** (while single Right-Click + drag still turns your camera normally) and a **Fishing button** (shown while you carry a pole) that puts on your pole plus every fishing item in your bags, locks your own gear, and puts it back when you click again or mount up.
- **1-Click Fast Skinning & Instant Fast Auto-Loot (`/ezgg skin`, Tweaks tab):** One-click Interact Keybind card (`F`, Mouse Wheel, `MB4`/`MB5`) with wide Soft-Interact and 1-frame **Instant Fast Auto-Loot** for instant combat-safe skinning, bobber reeling, and pickups with zero floating popups or taint.
- **Action Bar Spell Rank Checker & Auto-Upgrade Popup (`/ezgg ranks`):** Automatically scans your action bars & ranked macros after training new spells, offers a 1-click **`Upgrade All (N)`** popup out of combat, and lets you **Ignore** intentional downranks.
- **Auto-Locked Profession Tools & Zero-Taint Bag Padlocks (`/ezgg lock`, `/ezgg keep`):** Automatically locks essential tools for your learned professions (*Salt Shaker*, *Philosopher's/Alchemist's Stone*, *Arclight Spanner*, *Runed Enchanting Rods*, *Blacksmith Hammers*, *Mining Pick*, *Skinning Knives*, *Fishing Poles*) with crisp gold bag padlocks, delete blocking, vendor buyback warnings, and 1-click unlock override — plus automatic protection for Tier 0 pieces, quest items, queued craft mats, and dungeon/raid keys.
- **Configurable Status Bar, Undermine Reals & Peer Update Pings:** Tracks food, drink, ammo, pet food, potions, bandages, and live **Undermine Reals** with opt-in auto-sell junk, auto-repair, 1-click vendor restock, and quiet guild/party version checks.

### Built-In 3D Waypoint Arrow & AH Market Suite (Zero External Dependencies)
- **Open Floating 128-Angle 3D Waypoint Arrow (`/way`):** Gold-rimmed arrow with a soft alignment glow and a brief arrival pulse (toggle both by right-clicking the arrow), with smart 2-line **NPC / Quest** titles, live yard distance, smoothed ETA, multi-waypoint auto-advance queue, and Blizzard map pin sync — no TomTom required.
- **AH Market Analytics & Stock Charts (`/ezgg market`):** Full Modern `C_AuctionHouse` scan right from the docked **`EZGG Market | Scan AH | Shop (N)`** bar, 45-day daily price & volume charts, **`Movers`** (Top 10 Price Drops & Top 10 Price Rises to farm/sell), **Sell High** bag alerts, and live item tooltip prices — no Auctionator required.
- **Disenchant value** — Hover over gear for average material proceeds after the AH cut. Hold **Shift** as you hover to compare vendor and auction values and inspect each material’s chance, average quantity when it drops and median price. EZGG uses the selected AH’s recent daily lows. Scan again if any prices are missing. The [Forever item-level bands and estimated yields](https://legacyofwarcraft.com/db/forever/professions/disenchanting.html) start with the weight of 12 disenchants. Each result you record for that exact item adds one. Individual items may have restrictions. Toggle this with **Market → Tooltips**.
- **Disenchant exceptions** — EZGG flags individual items such as the [Mechanical Dragonling](https://www.wowhead.com/forever/item=4396/mechanical-dragonling) and [Greater Insignia of the Horde](https://www.wowhead.com/forever/item=274444/greater-insignia-of-the-horde). Type `/ezgg de` followed by a Shift-clicked item link or ID to check the rule. Use `/ezgg de block <item>` to mark an exception, `/ezgg de normal <item>` to try the usual estimate, or `/ezgg de gives <item> <material> <count>` for a fixed result. Personal rules apply across your characters. Use `/ezgg de list` to review them and `/ezgg de reset <item>` to restore the default without losing observed drops.
- **Recipe Costs (`/ezgg cost crusader`):** What the materials cost for any recipe or enchant, even for professions you don't have. Search by name or effect, or browse a profession. Prices come from your last AH scan or a vendor, whichever is cheaper, and **+** puts the materials on your shopping list.
- **What to farm** — Open **Market → Farm** or type `/ezgg farm`. Search with `/ezgg farm turtle` or `/ezgg farm wool`. Choose **Rises** for materials above their usual price or **Drops** for those below it. EZGG uses the median of earlier daily lows over 14 days. **All mats** also includes flat prices, old quotes and materials without enough history. **Top moves** puts thin supply and possible spikes lower down. You can also sort by percentage change, unit price, supply, name or **Net 20** (estimated proceeds from selling 20 after the AH cut). Supply counts units listed for sale.
- **Material prices** — Click **Mats** beside a recipe in **Profit** or **Recipe Costs** to see each ingredient's price change and the difference in cost per craft. EZGG uses the cheaper vendor or auction price for totals. Click a material with auction history to open its chart.
- **Crafted Raid Tier 1 (`/ezgg craft` → Raid Tier 1):** Every crafted Tier 1 piece for Leatherworking, Blacksmithing and Tailoring by class and spec, which armor slots you can learn, and a map arrow to the pattern vendor.
- **Craft Profits (`/ezgg profit`, or *Craft profits* in the Market window):** Every recipe you know, priced from your last AH scan: what it sells for after the 5% AH cut, what the materials cost (the cheaper of the AH or a vendor), and the profit per craft, best earners first. Hover for the breakdown, how many you can make right now, and whether crafting beats selling the materials you farmed. Reads your recipes from your own profession window, so no other addon is needed.
- **Recipes you could learn now** shows unlearned recipes with estimated profit, fresh prices first. **Old prices** means at least one price is over a week old. Hover to see when items were listed. A scan only refreshes items it finds. If Market says **Incomplete scan**, click **Scan AH** again.
- **Gold Ledger (`/ezgg gold`, or *Gold* in the Market window):** Money in and out by source (AH sales with item and AH cut, vendors, loot, quests, repairs, flights, training, deposits...) for today, yesterday, 7 or 30 days, per character or across all of them, plus net AH profit, best sellers and every character's gold.
- **Gathering Alerts (`/ezgg gather`, Options > Alerts & Marks):** A pop-up and a ding when an herb, an ore vein or a skinnable corpse is right next to you, for the gathering professions you have and only when your skill is high enough, coloured by skill-up chance (orange, yellow, green, grey). Uses the game's Soft-Interact (about 10 yards; `/ezgg gather setup` turns it on, with the game's icon floating over the node).
- **Queue Pop Timers (`/ezgg queue`):** A countdown bar for each battleground, arena or Dungeon Finder invite, coloured by battleground. Click a bar to enter (it presses the Enter button on the game's popup). The time turns red with a warning sound at 15 seconds. `/ezgg queue test` shows an example to place with `/ezgg move`.
- **Argent Dawn On/Off Button (`/ezgg dawn`):** Shows while you carry the Argent Dawn Commission (or the Seal / Rune of the Dawn). Click to put it on in place of your weakest trinket (lowest item level, or the slot you choose on right-click); click again to swap that trinket back. Clicks during a fight wait for it to end, and the button glows gold in the Plaguelands, Scholomance and Stratholme when it's off.
- **Direct 2-Click AH Shopping Drawer:** Auto-populates your active Craft Goals + missing mats + custom items, jumps Blizzard's AH straight to each item with quantity pre-filled, and lets you buy directly from the drawer (**`Buy xN` → `CONFIRM xN`**) with instant **`Bought (in mail)`** checkoff and **`Next Item ->`**.

### All 28 WoW: Forever Dungeons, Attunements, Secrets & Map Patrols
- **All 28 Dungeons Lv 13–60 (`/ezgg dungeons`):** Complete quest checklists, prerequisite chains, Horde/Alliance/Class filtering, and HUD pinning for all **19 Classic dungeons** (RFC → Dire Maul) + all **9 WoW: Forever custom dungeons** (*Hall of Thanes, Ruins of Lordaeron, Excavation Site: Wetlands, City of Dalaran, The Drowned City, Krol'dok Stronghold, Alcaz Prison, Blackmaw Hold, The Shaper's Terrace*).
- **23 Dungeon Sets, Onyxia & Full 29-Step Tier 0.5 Chain (`/ezgg sets`, `/ezgg attune`, `/ezgg t05`)** + **WoW: Forever Secrets (`/ezgg secrets`):** Step-by-step guides, 1-click emotes, and radar for *Excitable Slime*, *Musical Gustjumper*, *Ta'shkal* (8-spot Figurine loop), *Cozy Sleeping Bag*, and more.
- **Notifications** — Open `/ezgg` → Settings → HUD & Style → Alert style. Use **Test alert** to preview a quest turn-in and `/ezgg move` to position or scale the banner. Choose 2, 4, 6 or 8 seconds. Gathering and timed loot messages retain their own durations. **Quiet in combat** suppresses routine banners and their sounds while keeping loot reminders and item protection visible. Quest turn-ins show earned XP when available. Waypoint banners and the quest and profession chime are opt-in. The chime respects **Sound on warnings**.
- **Obsidian tracker and focus modes** — Open the tracker’s three-line menu to change the skin or focus settings. Instance focus starts on. In battlegrounds, dungeons and raids it puts local objectives first and groups other tasks below. Click a group to expand it. Outdoor questing and resting focus are optional. Minimal mode keeps its transparent background.
- **Field of Honor** — At level 60, the tracker points you to Wizzik Dustfizz in Gadgetzan for the first unfinished week among [the eight documented PvP quests](https://www.wowhead.com/forever/guide/pvp-overview-ranking-rewards). Active weeks appear together with progress and turn-ins. Right-click the header for directions or a quest for sharing options. Toggle the section in **Tracker menu → Quests → Field of Honor (weekly PvP)**.
- **Quest sharing** — Right-click an active quest on the tracker and choose **Share quest with party**. This works on dungeon, attunement, Secrets and weekly quest rows too. If sharing is unavailable, hover over the option for details or choose **Link in chat**.
- **Smart Quest & Crafting Tracker + Patrol Routes:** Destination-zone grouping, `X/40` log counter, bag quest-starter buttons, Party Quest Sync (including teammates' quests you don't have, like Questie), `(need X)` math-free crafting mat counts, combat-quiet quest marks, BRD Flame Keeper `TORCH!` beacon, **Un'Goro Devilsaur loops**, and **Rexxar's full patrol path** across Desolace, Feralas, and Stonetalon Mountains.

---

## Installation

### Option 1: CurseForge (Recommended)
Search for **EZGG** in the CurseForge app (under WoW: Forever `1.60.1`) and click **Install**.

### Option 2: Manual / Windows Installer
1. Download `EZGG-0.3.54.zip` (or `EZGG-0.3.54-Windows-Installer.zip`) from Releases.
2. Extract the `EZGG` folder into `World of Warcraft\_forever_\Interface\AddOns\EZGG`.
3. Launch WoW: Forever and run `/ezgg` (or click the sculpted **EZ GG** button on your minimap).

---

## Optional Companion Add-ons (None Required!)

EZGG runs **100% standalone**, and integrates seamlessly if installed alongside:

| Add-on | Extra Capability |
| --- | --- |
| **Questie / QuestieDB** | Enriches NPC/object/waypoint data while keeping all Questie map pins untouched. |
| **TomTom** | Optional arrow handoff if you prefer TomTom over EZGG's built-in 3D Waypoint Arrow. |
| **Auctionator** | Optional shopping export alongside EZGG's built-in Market scanner & Shopping Drawer. |
| **LibDataBroker displays** | Launcher button on Titan Panel, Bazooka, or ChocolateBar. |

---

## Development & Verification

```powershell
# Syntax check, bytecode static linter, all offline LuaJIT unit test suites, and release zips:
pwsh -NoProfile -File EZGG\tools\package.ps1

# Offline Visual UI Simulator & Layout Overlap Audit:
luajit EZGG\tools\ui-sim.lua EZGG\addon\EZGG EZGG\dist\previews\dump.json
```

## Bug Reports, Feedback & Links

- **Website & Guide:** https://jimmyjamstudio.com/ezgg/
- **CurseForge:** https://www.curseforge.com/wow/addons/ezgg
- **GitHub Issues:** https://github.com/JimmyJamStudio/wow-addons/issues
- **Email:** hello@jimmyjamstudio.com

---

## License, Credits & Acknowledgements

- **EZGG** — MIT License (see [LICENSE](LICENSE)).
- **LibProfessionDB-1.0** (embedded) — by Pimptasty, MIT License.
- **LibStub** (embedded) — Public Domain.

### Community Inspirations & Thanks
Huge thanks to the Classic & WoW: Forever addon creators whose work inspired features in EZGG:
- **Questie & QuestieDB** *(Aero, Logon, Muehe, BreakBB & the Questie Team)* — WoW: Forever 1.60.1 quest/NPC data ecosystem and compact quest alert design.
- **TomTom** *(Cladhaire & Ludovicus)* & **HereBeDragons-2.0** *(Nevcairiel)* — inspired EZGG's 3D-perspective directional waypoint arrow and `/way` workflow.
- **Auctionator** *(plusmouse & Borjamacare)* & **TradeSkillMaster (TSM)** — inspired EZGG's AH scanner, price/volume analytics, shopping list, and tooltip pricing.
- **GearQuest Forever** — inspired the atmospheric painted backdrops and framed crest medallion look of EZGG's *Emerald Forged* skin.
- **AtlasQuest, Attune, ItemRack, Carrot, RankSentinel & Deadly Boss Mods (DBM)** — inspired dungeon quest checklists, attunement chains, Travel Mode mount-gear swaps, spell rank upgrades, and classic item range calibration.
