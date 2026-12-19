# EZGG — CurseForge Listing & Full Feature Catalogue (v0.3.0)

Use this document when updating the **EZGG** project on **CurseForge** (and GitHub Releases). Everything below reflects **EZGG v0.3.0** for **WoW: Forever 1.60.1 (`Interface: 16001`)**.

---

## CurseForge Project Setup Metadata

| Field | Recommended Value |
|---|---|
| **Project Name** | `EZGG` |
| **Summary / Tagline** *(≤ 250 chars)* | `Tired of installing 10+ addons? EZGG packs Quest Tracker, 3D Waypoints, AH Market & 1-Click Shopping, All 28 Dungeons, Auto Mount-Gear Swap, Spell Rank Upgrader, Quick Potion/Trinket Bar, Crafting & Secrets into ONE zero-dependency WoW: Forever addon.` |
| **Primary Category** | `Quests & Leveling` |
| **Secondary Categories** | `Map & Minimap`, `Professions`, `Auction & Economy`, `Bags & Inventory` |
| **Tags / Keywords** | `all-in-one`, `quest tracker`, `waypoint arrow`, `auction house`, `shopping list`, `dungeon quests`, `attunements`, `mount gear swap`, `spell rank`, `crafting planner`, `item lock`, `forever`, `classic` |
| **Project Avatar / Icon** | `EZGG/docs/logo-256.png` (`256×256` transparent PNG) |
| **License** | `MIT License` |
| **Game Version / Interface** | `WoW: Forever 1.60.1` (`Interface: 16001`) |
| **Dependencies** | **None required** (100% standalone; optional QuestieDB / TomTom / Auctionator integration) |

---

## Copy-Paste CurseForge Description (Markdown)

> Copy everything below the line directly into your CurseForge project description box!

---

# EZGG — One Addon Instead of Ten (Built for WoW: Forever)

**Tired of installing, configuring, and troubleshooting 10+ separate addons just to play WoW: Forever?**

**EZGG** is built to shrink your addon list down as close to **1** as possible — packing your Quest Tracker, 3D Waypoint Arrow, Auction House Scanner & 1-Click Shopping List, All 28 Dungeon Quest Checklists, Auto Mount-Speed Gear Swapper, Action-Bar Spell Rank Upgrader, Quick Potion & Trinket Bar, Crafting Planner, Item Protection, and WoW: Forever Secrets into **one fast, cohesive, zero-dependency addon** built specifically for **WoW: Forever 1.60.1 (`Interface: 16001`)**.

Everything lives behind a single **9-Tab Unified Hub** (open via the sculpted **EZ GG Minimap button**, Tracker logo, Status Bar, Addon Compartment, or `/ezgg`):
**Dungeons · Raids · Attunements · Secrets · Crafting · Market · Gear & Macros · Tweaks · Settings**

And you choose how it looks — switch live in 1 click between **4 Window & HUD Skins**:
- **Emerald Forged** *(default)* — handcrafted bronze-and-emerald corner trim, overlapping EZ GG crest medallion, 3D beveled buttons, and per-tab painted Warcraft backdrops.
- **Warcraft Classic** — blends right into Blizzard's native Classic UI with warm dark-oak stone, burnished gold borders & titles, classic crimson-red Warcraft buttons, and a gold minimap ring.
- **Atmospheric Glass** — sleek frosted dark glass with midnight Azeroth mist.
- **Clean Slate** — ultra-minimal flat dark slate with zero extra chrome.

---

## Everyday Quality-of-Life That Just Works Automatically

These are the little things you used to need 5 separate addons for — EZGG handles them quietly in the background:

- **Automatic Mount-Speed Travel Gear Swap (`/ezgg gear`, `/ezgg travel`):**
  1-click **Auto-Detect** finds *Carrot on a Stick*, *Mithril Spurs* boots, *Riding Skill* gloves, and custom WoW: Forever mount-speed gear/enchants in your bags. Mount up → equips your speed gear. Dismount → puts your combat gear right back on. Get dazed or pull straight off your mount into combat? EZGG safely restores your real combat gear the instant combat ends — and **auto-locks** every swapped piece so you can never vendor or delete it by accident.
- **Automatic Spell Rank Checker & 1-Click Bar Upgrader (`/ezgg ranks`):**
  Visit your class trainer, learn new spells, and EZGG automatically scans your action bars **and** ranked macros for outdated ranks — popping up a clean **`Upgrade All (N)`** button out of combat so you never accidentally raid or level using Rank 3 *Arcane Shot* or *Frostbolt*. Want to keep *Frostbolt Rank 1* or *Flash Heal Rank 1*? Hit **Ignore** once and EZGG remembers forever.
- **Utility dock** — Group Mount and Argent Dawn with the potion bar. Drag either button away or use `/ezgg dock off` to restore individual positions. Shift-drag a docked button to move the whole bar. Run `/ezgg dock on` to bring them together.
- **Quick Potion & Auto-Swap Trinket Bar (`/ezgg potions`):**
  Compact, combat-safe **2–8 slot** bar (unused slots 5–8 auto-collapse behind a slim `+` tab) with bag-style Right-click use, **class-aware Best Buff Food**, bandages, and potions. Drop an equippable gadget like **Luffa**, **Nifty Stopwatch**, or **Tidal Charm** onto the bar: click once to equip, click again to use, and EZGG **automatically swaps your real trinket back on** and returns the gadget to your bag (even if you used it mid-combat!).
- **Hard Item Locking & Future-Quest Protection (`/ezgg lock`, `/ezgg keep`):**
  Gold padlocks in your bags, `LOCKED` / `DO NOT SELL` tooltips, automatic delete-confirmation blocking, and vendor buyback alerts protect your gear, Travel pieces, queued crafting mats, un-upgraded **Tier 0 pieces** needed for Tier 0.5, and endgame keys (*Drakefire Amulet*, *Seal of Ascension*, *Shadowforge Key*, *Crescent Key*).
- **Smart Status Bar, Auto-Sell Junk & Vendor Restock:**
  Tracks food, water, ammo, pet food, potions, bandages, and live **Undermine Reals** (with 1-click Booty Bay waypoint) — right-click to pick which counters show. Auto-sells grey junk safely (respecting all locks & keep items), auto-repairs, and offers 1-click restock at vendors.

---

## Built-In 128-Angle 3D Waypoint Arrow (`/way`) — No TomTom Needed
- **Smooth 3D-Perspective Emerald Arrow:** True 128-angle gold-rimmed directional arrow with live yard distance, smoothed ETA, arrival chime, and automatic next-waypoint queue advancement.
- **Native `/way` & Map Integration:** Supports `/way 45.2 61.8 Note`, `/way Elwynn Forest 42 65`, `/ezgg way`, native Blizzard map pin sync, and optional TomTom handoff if you still prefer TomTom.
- **Wired Into Everything:** 1-click arrows from Dungeons, Raid Attunements, Secrets, Writs, and Undermine Reals.

---

## Built-In AH Market Analytics, Stock Charts & 1-Click Shopping List (`/ezgg market`) — No Auctionator Needed
- **Docked AH Quick Bar (`EZGG Market | Scan AH | Shop (N)`):** Sits cleanly atop Blizzard's Auction House. Click **`Scan AH`** to scan prices & server supply volume right in place (zero 15-minute cooldown on Forever's Modern AH, plus automatic passive capture whenever you browse normally!).
- **45-Day Price & Volume Stock Charts:** Interactive daily price curves, supply volume histograms, 7-day average line, **Buy Low (`≤ -22%`) Deals**, **Sell High (`≥ +20%`) Bag Alerts**, **Low Supply** alerts, Watchlist, and live AH prices injected right into item tooltips and Crafting Goals.
- **1-Click Docked AH Shopping List Drawer:** Automatically pulls every missing non-vendor material from your **Crafting Queue** (with `[Bank: N]` hints and estimated gold cost) plus custom items you type or Shift-click in. Click any row — or **`Next Item ->`** — to jump Blizzard's AH straight to that exact item with **Blizzard's Commodity Quantity box pre-filled** to the exact amount you need. The second you click Buy, EZGG **auto-checks it off as `✓ Bought (in mail)`** so you can zip through a 6-reagent craft in seconds!

---

## All 28 WoW: Forever Dungeons (Lv 13–60), Tier 0 Sets, Attunements & Secrets
- **Complete Level 13–60 Dungeon Catalog (`/ezgg dungeons`):** Scrollable sidebar with **All / Classic / Forever** filters, Horde/Alliance/Class filtering, level-aware auto-selection, and prerequisite chains (`Chain:` + `Unlocks:`):
  - **19 Classic Dungeons:** Ragefire Chasm through Dire Maul (including all 9 class trinket books).
  - **9 WoW: Forever Custom Dungeons:** The Hall of Thanes, Ruins of Lordaeron, Excavation Site: Wetlands, City of Dalaran, The Drowned City, Krol'dok Stronghold, Alcaz Prison, Blackmaw Hold, and The Shaper's Terrace.
- **Dungeon Sets (Tier 0 & Auto Tier 0.5) (`/ezgg sets`):** Tracks all 23 Lv 52–60 Dungeon Sets + automatically surfaces active Tier 0.5 quests on your HUD.
- **Raid Attunements & Full 29-Step Tier 0.5 Chain (`/ezgg attune`, `/ezgg t05`):** Horde & Alliance **Onyxia's Lair** + full **Dungeon Set 2 (Tier 0.5)** chain (with unreleased MC/BWL tucked neatly behind an opt-in toggle).
- **WoW: Forever Secrets Tab (`/ezgg secrets`):** Step-by-step guides, Tracker pinning, 1-click **`/dance`** & **`/sing`** buttons, and live radar for **Excitable Slime**, **Musical Gustjumper**, **Ta'shkal** (Hunter 1.0 speed cat with 1-click 8-spot Figurine loop & Hyjal radar), **Cozy Sleeping Bag**, **Weevil K. Neevil**, **Worg Pup**, **Smolderweb Hatchling**, and **Mechanical Chicken**.

---

## Smart Quest & Crafting Tracker + World Map Patrol Routes
- **Destination-Zone Quest Grouping & `X/40` Log Counter:** Files cross-zone quests under the zone where your current objective or turn-in actually is, surfaces clickable **Bag Quest-Starter** buttons right on the tracker, and shares live progress with party members via **Party Quest Sync**.
- **Math-Free Crafting Tracker & Planner (`/ezgg craft`):** Recipe list grouped by gear set (`By Set: ON/OFF`), live Forever item & food buff tags (e.g. Spotted Yellowtail `+22 SP, +5% XP`), Writs & Favor tabs, and tracker rows showing the **exact missing count** (`Heavy Leather 12/40 (need 28)`) so you never do mental math.
- **Combat-Quiet Quest Marks, Ground Pickup Radar & World Map Patrols (`/ezgg marks`):** Marks needed quest mobs silently during combat, alerts cleanly on ground quest pickups (with live counts and zero post-loot double-popups), puts a glowing **`TORCH!` beacon** on BRD Lyceum Flame Keepers, and draws **Un'Goro Devilsaur patrol loops** AND **Rexxar's full patrol road** across **Desolace, Feralas & Stonetalon Mountains** right on your World Map!

---

## Slash Commands Quick Reference

| Command | Action |
|---|---|
| `/ezgg` *(or `/ez`)* | Open EZGG Hub & Settings |
| `/way <x> <y> [note]` | Set EZGG's built-in 3D Waypoint Arrow (`/way clear` to clear) |
| `/ezgg dungeons` | Open All 28 Dungeons & Tier 0 Sets (`/ezgg rfc` .. `/ezgg dm`, `/ezgg thanes`, `/ezgg shapers`, `/ezgg sets`) |
| `/ezgg market` *(or `/ezgg ah`)* | Open AH Market Analytics & Stock Charts |
| `/ezgg attune` / `/ezgg t05` | Open Raid Attunements & 29-Step Tier 0.5 Chain |
| `/ezgg secrets` | Open WoW: Forever Secrets & Hidden Pets |
| `/ezgg craft` / `/ezgg queue` | Open Crafting Planner, Queue, Writs & Favor |
| `/ezgg gear` / `/ezgg travel` | Open Travel Gear & Item Locks / manually toggle Travel Gear |
| `/ezgg ranks` | Open Action Bar Spell Rank Checker & Upgrader |
| `/ezgg potions` | Toggle the Quick Potion & Auto-Swap Trinket Bar |
| `/ezgg lock [item]` | Lock / unlock an item against selling & deleting |
| `/ezgg macros` / `/ezgg tweaks` | Open Class Macros & Weapon Swap / Visual & QoL Tweaks |
| `/ezgg tracker` / `/ezgg move` | Toggle Quest & Crafting Tracker / HUD Edit Mode |
| `/ezgg marks` / `/ezgg sync` | Quest Mob Marks & Patrol Routes / Force Party Sync |
| `/ezgg collect` | 100% Local Forever World Data Collector & QuestieDB Drift Check |

---

## Optional Companion Addons (None Required!)
EZGG runs **100% standalone**, and still plays nicely if you also run:
- **Questie / QuestieDB** — enriches NPC/object/waypoint data while keeping all Questie map pins untouched.
- **TomTom** — optional arrow handoff if you prefer TomTom over EZGG's built-in 3D Waypoint Arrow.
- **Auctionator** — optional shopping export alongside EZGG's built-in Market scanner & Shopping Drawer.

---

## Bug Reports, Feedback & Links
Found a bug, have a feature idea, or want a WoW: Forever quest/secret added?
- **Website & Guide:** https://jimmyjamstudio.com/ezgg/
- **GitHub Issues:** https://github.com/JimmyJamStudio/wow-addons/issues *(attach any BugSack/Lua error + `/ezgg selftest` output if you have it!)*
- **Email:** hello@jimmyjamstudio.com
- Or drop a comment right here on CurseForge!

---

## Credits & Community Acknowledgements
EZGG is built from scratch in Lua for **WoW: Forever**, and stands on the shoulders of an incredible Classic WoW addon community. Huge credit and thanks to the authors & projects whose ideas and open-source libraries inspired or support EZGG:

- **LibProfessionDB-1.0** *(Pimptasty, MIT License)* & **LibStub** *(Public Domain)* — embedded open-source profession/recipe database and library loader.
- **Questie & QuestieDB** *(Aero, Logon, Muehe, BreakBB & the Questie Team)* — WoW: Forever 1.60.1 quest/NPC data ecosystem and compact quest notification inspiration.
- **TomTom** *(Cladhaire & Ludovicus)* & **HereBeDragons-2.0** *(Nevcairiel)* — inspired EZGG's 3D-perspective directional waypoint arrow and `/way` workflow.
- **Auctionator** *(plusmouse & Borjamacare)* & **TradeSkillMaster (TSM)** — inspired EZGG's Auction House scanner, market analytics, shopping list, and tooltip pricing.
- **GearQuest Forever** — inspired the handcrafted atmospheric painted backdrops and framed crest medallion aesthetic of EZGG's *Emerald Forged* window skin.
- **AtlasQuest, Attune, ItemRack, Carrot, RankSentinel & Deadly Boss Mods (DBM)** — inspired dungeon prerequisite checklists, attunement chains, Travel Mode mount-gear swapping, spell rank checking, and classic item range-band calibration.

---

## Copy-Paste CurseForge Changelog (v0.3.0)

```markdown
## EZGG v0.3.0 — All-in-One Visual & Feature Overhaul (WoW: Forever 1.60.1)

### Major New Features
- **4 Live Window & HUD Skins (`/ezgg` → Settings → HUD & Style):**
  - **Emerald Forged (Default):** Handcrafted bronze-and-emerald corner brackets, overlapping circular `EZ GG` crest medallion, 3D beveled buttons, and per-tab Warcraft backdrop art.
  - **Warcraft Classic:** Blends natively into Blizzard's Classic UI with warm dark-oak stone, burnished gold borders & titles, classic crimson-red Warcraft buttons, and a gold minimap ring.
  - **Atmospheric Glass** & **Clean Slate** also available with instant 1-click live switching.
- **Built-In 128-Angle 3D Waypoint Arrow (`/way` & `/ezgg way`):** True 3D-perspective emerald directional arrow with live yard distance, smoothed ETA, multi-waypoint auto-advance queue, and native Blizzard pin sync — zero TomTom required!
- **Built-In AH Market Analytics, Stock Charts & 1-Click Shopping List (`/ezgg market`):**
  - Full Modern `C_AuctionHouse` scan right from the docked **`EZGG Market | Scan AH | Shop (N)`** bar (scans in place without opening the Hub, zero 15-min cooldown, plus passive browse capture).
  - 45-day daily price & supply volume stock charts, Buy Low (`≤ -22%`) Deals, Sell High (`≥ +20%`) Bag Alerts, Watchlist, and live prices in item tooltips & Crafting Goals.
  - **1-Click Docked AH Shopping List Drawer:** Auto-syncs missing Crafting Queue mats + custom items, jumps Blizzard's AH straight to each item with the **exact remaining quantity pre-filled**, and auto-checks off bought items immediately (`✓ Bought (in mail)`) with a 1-click **`Next Item ->`** flow.
- **All 28 WoW: Forever Dungeons (Lv 13–60):** Complete scrollable sidebar covering all 19 Classic dungeons (RFC → Dire Maul) + all 9 WoW: Forever custom dungeons (*Hall of Thanes, Ruins of Lordaeron, Excavation Site: Wetlands, City of Dalaran, The Drowned City, Krol'dok Stronghold, Alcaz Prison, Blackmaw Hold, The Shaper's Terrace*) with `All / Classic / Forever` filters and Horde/Alliance/Class filtering.
- **Rexxar World Map Patrol Route:** Draws Rexxar's full Onyxia-attunement patrol road across **Desolace, Feralas, and Stonetalon Mountains** right on your World Map (alongside Un'Goro Devilsaur loops) with an on-map toggle button.
- **Math-Free Crafting Tracker:** Missing crafting reagents now display **`(need X)`** right beside `have/need` (e.g. `Heavy Leather 12/40 (need 28)`).
- **Sculpted Classic Minimap Button:** Matches Blizzard's standard circular minimap button silhouette & bevel, forged in EZGG's emerald metallic finish (or classic gold in Warcraft Classic skin).

### Fixes & Midnight 12.0 Combat Hardening
- **Quick Potion Bar Auto-Swap-Back Fix:** Fixed a cursor double-swap bug where equippable use-trinkets (like *Luffa*) re-equipped themselves right after use, plus added Midnight 12.0 `issecretvalue()` cooldown guards and post-combat restore retries.
- **Ground Quest Pickup & Combat-Quiet Alerts:** Fixed duplicate/stale-count ground pickup popups (e.g. Hyjal Berries showing `10/30` right after looting `12/30`) using live objective reads + a 1.8s post-loot grace window; silenced secondary mob marks & already-engaged mob alerts during combat; condensed alert banners to a sleek Questie-style toast.
- **Combat Safety:** Guarded `CheckInteractDistance` in `Collector.lua` & `QuestMarks.lua`, `pos:GetXY()` in `Goals.lua` & `Merchant.lua`, and `GetPlayerFacing()` in `Waypoint.lua` against Midnight 12.0 combat lockdown & secret values.
- **Community Credits:** Added full acknowledgements in-game (`Settings → Add-ons`), `README.md`, and CurseForge listing.
```
