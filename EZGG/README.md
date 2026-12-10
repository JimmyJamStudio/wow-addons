# EZGG — One Addon Instead of Ten (WoW: Forever 1.60.1)

<p align="center">
  <img src="docs/logo-256.png" alt="EZGG Logo" width="128" height="128">
</p>

**Tired of installing 10+ separate addons just to play WoW: Forever?**

**EZGG** is an all-in-one, **100% standalone, zero-dependency** HUD and companion built specifically for **WoW: Forever 1.60.1 (`Interface: 16001`)**. It combines a sleek Quest & Crafting Tracker, built-in 64-angle 3D Waypoint Arrow, Auction House Market Analytics & 1-Click Shopping List, all 28 Classic + Forever Dungeons, Auto Mount-Speed Travel Gear Swap, Action-Bar Spell Rank Upgrader, Quick Potion & Auto-Swap Trinket Bar, Item Locking, Crafting Planner, and Forever Secrets into one unified 8-tab Hub — with **4 live window skins** including **Emerald Forged** and **Warcraft Classic**.

---

## Key Features

### Unified 8-Tab Hub & 4 Live Window Skins
- **One Seamless Workspace:** Switch between **Dungeons**, **Attunements**, **Secrets**, **Crafting**, **Market**, **Gear & Macros**, **Tweaks**, and **Settings** from the docked Hub bar.
- **4 Live Window & HUD Skins (`/ezgg` → Settings → HUD & Style):** **Emerald Forged** (bronze & emerald corner trim, crest medallion, per-tab Warcraft backdrops), **Warcraft Classic** (warm dark-oak stone, burnished gold trim & titles, classic crimson-red Warcraft buttons, gold minimap ring), **Atmospheric Glass**, and **Clean Slate** — plus 4 one-click HUD presets and WoW Edit Mode positioning.

### Everyday Automation That Just Works
- **Auto Mount-Speed Travel Gear Swap (`/ezgg gear`, `/ezgg travel`):** Auto-detects *Carrot on a Stick*, *Mithril Spurs* boots, *Riding Skill* gloves, and custom Forever mount-speed gear — equips on mount, restores combat gear on dismount (or automatically after combat if dazed), and auto-locks every swapped piece.
- **Action Bar Spell Rank Checker & Auto-Upgrade Popup (`/ezgg ranks`):** Automatically scans your action bars & ranked macros after training new spells, offers a 1-click **`Upgrade All (N)`** popup out of combat, and lets you **Ignore** intentional downranks.
- **Quick Potion & Auto-Swap Trinket Bar (`/ezgg potions`):** Combat-safe expandable **2–8 slot** bar with bag-style Right-click use, class-aware Best Buff Food, and automatic swap-back for situational equippable trinkets/gadgets (like *Luffa* or *Nifty Stopwatch*).
- **Item Locking & Future-Quest Protection (`/ezgg lock`, `/ezgg keep`):** Gold bag padlocks, delete-dialog blocking, vendor buyback warnings, and automatic protection for Tier 0 pieces (needed for Tier 0.5), quest items, queued craft mats, and dungeon/raid keys.
- **Configurable Status Bar, Undermine Reals & Vendor Restock:** Tracks food, drink, ammo, pet food, potions, bandages, and live **Undermine Reals** with opt-in auto-sell junk, auto-repair, and 1-click vendor restock.

### Built-In 3D Waypoint Arrow & AH Market Suite (Zero External Dependencies)
- **64-Angle 3D Waypoint Arrow (`/way`):** Built-in 3D-perspective emerald directional arrow with live yard distance, smoothed ETA, multi-waypoint auto-advance queue, and Blizzard map pin sync — no TomTom required.
- **AH Market Analytics & Stock Charts (`/ezgg market`):** Full Modern `C_AuctionHouse` scan right from the docked **`EZGG Market | Scan AH | Shop (N)`** bar, 45-day daily price & volume charts, **Buy Low** deals, **Sell High** bag alerts, and live item tooltip prices — no Auctionator required.
- **1-Click Docked AH Shopping List Drawer:** Auto-syncs missing Crafting Queue mats + custom items, jumps Blizzard's AH straight to each item with **Blizzard's Commodity Quantity box pre-filled**, and auto-checks off purchased items immediately (`✓ Bought (in mail)`) with a 1-click **`Next Item ->`** button.

### All 28 WoW: Forever Dungeons, Attunements, Secrets & Map Patrols
- **All 28 Dungeons Lv 13–60 (`/ezgg dungeons`):** Complete quest checklists, prerequisite chains, Horde/Alliance/Class filtering, and HUD pinning for all **19 Classic dungeons** (RFC → Dire Maul) + all **9 WoW: Forever custom dungeons** (*Hall of Thanes, Ruins of Lordaeron, Excavation Site: Wetlands, City of Dalaran, The Drowned City, Krol'dok Stronghold, Alcaz Prison, Blackmaw Hold, The Shaper's Terrace*).
- **23 Dungeon Sets, Onyxia & Full 29-Step Tier 0.5 Chain (`/ezgg sets`, `/ezgg attune`, `/ezgg t05`)** + **WoW: Forever Secrets (`/ezgg secrets`):** Step-by-step guides, 1-click emotes, and radar for *Excitable Slime*, *Musical Gustjumper*, *Ta'shkal* (8-spot Figurine loop), *Cozy Sleeping Bag*, and more.
- **Smart Quest & Crafting Tracker + Patrol Routes:** Destination-zone grouping, `X/40` log counter, bag quest-starter buttons, Party Quest Sync, `(need X)` math-free crafting mat counts, combat-quiet quest marks, BRD Flame Keeper `TORCH!` beacon, **Un'Goro Devilsaur loops**, and **Rexxar's full patrol path** across Desolace, Feralas, and Stonetalon Mountains.

---

## Installation

### Option 1: CurseForge (Recommended)
Search for **EZGG** in the CurseForge app (under WoW: Forever `1.60.1`) and click **Install**.

### Option 2: Manual / Windows Installer
1. Download `EZGG-0.3.0.zip` (or `EZGG-0.3.0-Windows-Installer.zip`) from Releases.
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
# Syntax check, bytecode static linter, all 15 offline LuaJIT unit test suites, and release zips:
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
