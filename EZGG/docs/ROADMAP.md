# EZGG roadmap

Review baseline — 14 December 2026, after v0.3.28. Checkboxes track implementation in the working tree. Release and live verification are separate steps. Keep the HUD lightweight, preserve existing bindings and respect the player's skin, scale and layout.

## 1. Reliability

| Work | Offline regression | In-game acceptance check |
| --- | --- | --- |
| [x] Capture Shift when the vendor opens | test-merchant | Release Shift immediately after opening. No automatic purchases should occur. |
| [x] Combine eligible restock targets by item, use one wallet and label estimates | test-merchant | Track food twice with targets of 10 and 20. With empty bags expect 20, subject to vendor lot size. Check limited funds and full bags. |
| [x] Retain unresolved travel gear slots | test-travel | Bank one original piece. Restore the others, retrieve it and verify the next restore completes. |
| [x] Lock Quick Buy while awaiting the server | test-market | Verify a second click cannot confirm again. Check failure, closing the AH, and reopening. Use the mock for duplicate-click tests to avoid spending gold. |
| [x] Show exact confirmation totals and receipts | test-market | Inspect 100g 99s 99c at normal and large UI scale without confirming. |
| [x] Restore hidden patrol lines and skip redundant hides | test-questmarks | Reopen Un'Goro at the same zoom, switch to another zone, then return. Check Rexxar too. |
| [x] Validate group channel and roster, retain realm in peer keys | test-tracker | Check party, raid, instance, duplicate names and leaving a group. |
| [x] Share a profession cooldown snapshot | test-crafting | Verify one ready notification and a matching craft button after cooldown expiry. |

Open: EZGG taint reaches the bank window when it opens (bag right-clicks fail; once the action bars also jumped). Evidence, what's ruled out and next steps: [BANK-TAINT.md](BANK-TAINT.md).

Follow-up ideas include reconciling vendor receipts with bag changes and profiling busy maps and cooldown events on a live client. Offline counts alone cannot establish a frame-rate gain.

## 2. HUD polish

- [x] Gold-rimmed waypoint with 128 headings, blended heading colors and muted unavailable state. Keep distance, ETA, queue and TomTom handoff.
- [ ] Waypoint label: show the actual target (the NPC, object or place) rather than the quest name. Your note, 17 December 2026.
- [x] Add a soft emerald glow when aligned and a short gold pulse at arrival. Check both the final stop and a queued transition. Keep the arrow steady for aiming. A two-pixel idle float is an optional experiment.
- [x] Refine the quest tracker. Make the current zone, turn-ins and section progress easy to scan. Test narrow widths, long titles, minimal mode, all four skins, collapsed sections, combat and quest item clicks.
- [x] Consolidate quest, arrival, profession, restock and discovery alerts at the saved banner position. Prioritize urgent messages, deduplicate repeats and respect sound preferences.
- [ ] Verify the notification entrance and fade in WoW. Check a quest turn-in at level cap and one with XP, test the optional chime and quiet combat mode, and check that the banner clears the waypoint and raid warnings at your UI scale.
- [ ] Extend the existing layout editor with widget previews, resizing, snapping and a reset for individual widgets. Verify saved positions across resolutions.

### Alterac Valley follow-up

- [x] Surface For Great Honor in battleground focus while the current mark is needed. Test both quest IDs in Alterac Valley, Arathi Basin, Warsong Gulch and Darkspear Islands.
- [ ] Verify live progress after receiving the last required mark and confirm the quest moves back under its usual heading.

- [x] Add the Obsidian tracker with dimmer secondary headings, right-aligned group counts and shorter zone titles when space runs out. Keep the previous style selectable.
- [x] Default to instance focus. Prioritize local objectives and matching tracked dungeons, fold other sections and restore normal settings on exit. Offer independent outdoor and resting modes.
- [x] Remove duplicate coordinates from unnamed waypoints and try same-instance world coordinates when the usual map position is missing.
- [ ] Verify in a live battleground. Check the tracker menu, expand each group, leave and compare normal height and collapse states. Try an unnamed waypoint before and after the gates open. Confirm a valid distance or a muted arrow with an availability message.
- [x] Group Mount and Dawn beside the potion bar by default. Match the brass trim, hover feedback and square icons. Keep existing cooldown swipes and separate scale controls. Support snap-back, individual detachment and restoring saved positions.
- [x] Add category icons, a gold header line and brighter expansion arrows. Drop the redundant location tag in focus mode.
- [x] Add 12 optional floating buttons per character with saved bindings, four-way snapping and group movement. Cover mixed scales, occupied edges, detachment, combat restrictions and slot reuse in test-mount.
- [ ] Verify spellbook, bag and macro drops in Forever. Try a row and a column beside a manually placed Mount, reload, change scale, drag the first button, then remove a middle one. Confirm normal clicks work during combat for item and spell actions.
- [ ] Check the dock in game with row, grid and vertical potion layouts. Drag a button out and back, Shift-drag a docked button to move the bar, hide Dawn, scale the buttons separately, test the left edge and verify positions after reload. Try `/ezgg dock off` in combat and verify it takes effect after combat ends.
- [ ] Live check of the button click mode: a floating Hearthstone, the mount and the fishing button use on left-click and open their menu on right-click, while the potion bar stays right-click. Switch the buttons to Right-click and Either from a button's menu and check again. Dragging a button and letting go over it must not use it or open its menu.

## 3. Hub polish

- [x] Keep all nine tabs at 926 × 586 and share the Hub scale. Include Raid readiness and manage up to 12 floating buttons from Gear & Macros. Give Crafting materials and equipped gear more width, separate wrapped dungeon locations, and show the Market comparison period.
- [x] Protect the Dungeon Finder countdown from overlap with the ready dialog. Test below, above, different scales, no overlap and restoration with test-queue.
- [ ] Live check on the next real dungeon invite. Verify the time, native Join button, EZGG click target and subsequent HUD position. Check a real invite because the preview has no Blizzard dialog.
- [ ] Switch between all nine tabs at normal and large scale. Check a long Scholomance location, Leatherworking material list, Market item with a large drop and button assignments after reload.

- [ ] **Dungeons** — illustrated headers, readable quest-state icons with text, gold completion marks, clearer rewards and locations. Build a readiness checklist for missing prerequisites, available quests, supplies and party coverage. Link each gap to a useful next action.
- [ ] **Secrets** — collectible artwork or model previews, a connected step list, highlighted next objective, collapsible completed instructions and completion seals. Keep manual overrides and waypoint actions accessible.
- [ ] **Market** — label each comparison period, surface stale data, add configurable price alerts and a basket estimate before purchase. Before a big purchase, flag an item whose price has just moved a lot or is likely to fall soon (for example mana potions after the 17 December patch doubled drops). Show crafting margins after fees and distinguish estimates from locked totals.
- [ ] **Settings and Tweaks** — group related controls, shorten clipped instructions, make unavailable options understandable, and test keyboard bindings and reset behavior.
- [ ] **First run** — optional playstyle presets with a preview, clear opt-ins for purchases and gear changes, and a skip option. Preserve existing users' choices.

## 4. Raid readiness

- [x] [Minimum and Full prep](RAID.md) for all nine classes and three launch raids. Offline coverage includes role changes, item alternatives, ammo matching, amulet detection and repeated shopping clicks.
- [ ] Live verification before Hyjal Summit. Compare the scope row with an equipped item tooltip, swap ranged types, repair, change food, and confirm the Market quantity and saved choices after reload.
- [ ] Follow up on raid-night feedback about quantities, buff uptime, class-specific alternatives and individual boss needs. Keep guild preferences separate from entry requirements.

## 5. EZGG's own world data (replacing Questie, RareScanner and item databases)

EZGG's data collector records quest givers and turn-ins, NPC and object spots, drops with kill counts and vendor stock on Forever. That data gets shipped with EZGG so nothing else is needed. Forever has quests, NPCs and items the classic databases don't know.

- [x] Vendor prices: gold, items per purchase, limited stock and token or currency costs (Undermine Reals, Honor).
- [x] Quest data file: `tools/build-questdata.lua` turns the collected givers and turn-ins into `QuestData.lua`, read through `QuestDB.lua`. The tracker's "Turn in" line and arrow use it first, and QuestieDB only as a fallback. Forever-only quests now get a turn-in location.
- [ ] Live check: complete a Forever-only quest (e.g. Open Season in Mount Hyjal). The tracker should say "Turn in here: <NPC>" and a click should set the arrow on the Mount Hyjal map.
- [x] Quest giver pins: "!" on the world map and minimap for quests you can pick up, and "?" for turn-ins, drawn from EZGG's data. With Questie on, only quests Questie doesn't have.
- [ ] Giver factions in the shipped data: the collector records each NPC's faction from 0.3.42; rebuild the quest data once givers have been seen again.
- [ ] Class quests: the data can't tell a class quest from an open one yet, so class quests show for every class.
- [ ] Objective locations from EZGG's data: which mobs and objects count for which quest objective, so objective spawns work without QuestieDB.
- [ ] Rare spawns: record rare and rare-elite spots and sightings, then alert when one is up (RareScanner-style).
- [ ] Item lookups: drop rates per mob, vendor sources and prices on item tooltips. Use each NPC's `rate` (solo kills, empty corpses included), not `kills`/`drops`: those skip empty corpses, so chances come out too high.
- [ ] Live check: disenchant a few items and kill some mobs alone, then `/ezgg collect`. The disenchant and empty-kill counts should match what you did, with no "item wasn't clear".
- [ ] Vendor or disenchant: compare vendor price, disenchant value and AH price (after the cut) on item tooltips. Value = chance x amount x material price, from `EZGGCollectedDB.disenchants`, using the median of recent daily lows.

## Later candidates

- [ ] **Dev mode.** One `Dev/` folder and `/ezgg dev` switch for dev-only features and tools. `package.ps1` removes them from release zips and fails the build if any remain. Design: [DEV-MODE.md](DEV-MODE.md).
- [ ] **Activity planner (dev-only).** Rank activities by how far they move your goals per hour, compare buying with farming, and combine goals in one trip. Kept out of release packages until reviewed. Design: [ACTIVITY-PLANNER.md](ACTIVITY-PLANNER.md).
- [ ] Character profiles for copying HUD layouts and settings. Keep inventory, purchases, quest progress and gear identities character-specific.
- [ ] Daily overview of ready crafts, incomplete goals, supply shortages and watched market opportunities. Link to existing screens and keep it optional.
- [ ] Evaluate a compact readiness score alongside the dungeon checklist. Keep blockers visible even if the score is high.

## Verification log

14 December 2026 — After queue and Hub changes, 88 Lua files parsed and 27 offline scripts passed. The simulator exported 12 snapshots with no layout warnings, including the floating button manager and both raid modes.

14 December 2026 — 85 Lua files passed syntax checks. All 26 offline scripts passed. The nine simulator snapshots, including the Alterac Valley tracker and two notification previews, produced no layout warnings. These checks cover mocked game events and layout only. The live checks above remain open.

## Release checklist

- [ ] Run the Lua syntax check and all 26 offline scripts. Re-render the UI simulator snapshots and review them at intended display sizes.
- [ ] Complete the live checks above on WoW Forever. Check BugSack, keyboard and mouse controls, and combat transitions. Record results and any deferred work here.
- [ ] Correct the CurseForge shopping drawer note. Selecting a row searches, Buy locks a quote, Confirm submits the order and server success marks it bought.
- [ ] Update player documentation and changelog, check embedded libraries, then version and package when ready for release.
