# Bank taint: open investigation

Status: **open**, last updated 29 December 2026. The bank bug and the bar jump now look like two separate problems.

## The problem

Sometimes, when the bank opens, a value in Blizzard's bank code picks up EZGG's taint. Once that happens:

- Right-clicking items in your bags can be refused ("EZGG tried to call UseContainerItem()") until `/reload`.
- On 22 December 2026, on the laptop, the action bars also jumped to the top of the screen during the same bank visit. A `/reload` puts them back. The bar jump has not been proven to come from the same taint, but it happened at the same moment.

The bank bug is **not** laptop-only. The desktop's log has it too, all on v0.3.45: `UseContainerItem()` refused on 20 December, and `BankPanel.bankType` tainted twice on 21 December. The bar jump has only been seen on the laptop.

### The action bar jump may be a separate problem

It happened again late on 22 December 2026 (before 23:55), and that time there was no new `TAINTED` entry in the log and nothing in BugGrabber. A `/reload` did not keep the bars in place; opening Edit Mode put them back, so the saved layout is fine and something moved the bars at runtime. What the player was doing just before is not known.

It happened a third time shortly after midnight on 23 December, while walking back from the general goods vendor. The player had not reloaded since the recorder below was added, so nothing was logged.

A fourth time, before 00:32 on 23 December, right after picking up a weekly quest from an NPC. That session had been loaded at 23:54, again before the recorder existed. The recorder has been running since the 00:32 reload.

Pattern so far: the bank, a general goods vendor and a quest giver, so each jump the player could describe followed talking to an NPC. TabsMover has saved positions for the gossip, quest, merchant and bank windows, so playing with it turned off for a while is a cheap test. That is not evidence against it.

**Fifth time, recorded (00:39 on 23 December, getting off a boat):**

```
MultiBarBottomLeft  BOTTOMLEFT>MainStatusTrackingBarContainer.TOPLEFT 0,4   top=1080 combat=false taint[bar:none edit:none]
MultiBarBottomRight BOTTOMRIGHT>MainStatusTrackingBarContainer.TOPRIGHT 0,4 top=1080 combat=false taint[bar:none edit:none]
```

- The bars kept their anchors. What moved is the XP / rep bar they are snapped to. No tainted values were found on the bars or on Edit Mode's manager.
- No NPC was involved this time.
- The laptop's saved "Overall" layout snaps Action Bars 2 and 3 to the XP bar. The "Hunter 60" layout does not, which may be why the desktop never shows this.
- Still unknown: why the XP bar moves. `Bars.lua` makes it see-through at the level cap with no faction watched (alpha only, plus an `OnShow` hook). Players report similar jumps on the Blizzard forums, some with no add-ons, and also fix them by opening Edit Mode.
- The recorder now logs the XP bar too: anchor, taint, shown, alpha, height.
- To test EZGG's part: `/ezgg xpbar` until it says "game default", then play as normal.
- Workaround: in Edit Mode, move Action Bars 2 and 3 so they are not snapped to the XP bar, and save.

**Likely cause (27 December, from reading Blizzard's code, not yet confirmed in game):**

- When Edit Mode applies a layout, it first parks an XP bar that is in its default place at the top left of the screen (`EditModeSystemMixin:ApplySystemAnchor`). A second step (`UpdateBottomActionBarPositions`) moves it back down, but only for bars that are **shown**.
- At level 60 with no faction watched, the game hides the XP bar. So it stays at the top, and any action bar snapped to it goes there too.
- Opening Edit Mode shows the XP bar, so it gets placed properly. That matches the fix players use.
- This depends on the layout and the level, not on the laptop. "Overall", "Shaman Laptop" and "Leveling" all snap bars to the XP bar. "Hunter 60" does not.
- TabsMover is unlikely: its built-in list has no action bars and no XP bar. Check `extra` in the laptop's `SavedVariables\TabsMover.lua`; it is empty on the desktop.
- To confirm: the next `BARJUMP` entry should show `MainStatusTrackingBarContainer TOPLEFT>UIParent.TOPLEFT 0,0` with `shown=false`. If it shows something else, this explanation is wrong.
- Not known: what makes the game apply the layout again at those moments.

`Blocked.lua` now watches the bottom action bars. When one jumps to the top of the screen outside Edit Mode it logs a `BARJUMP` entry: the anchor, whether you were in combat, tainted values on the bar and on Edit Mode's manager, and the events just before. Read it with `/ezgg blocked`.

## What is already fixed

| Commit | Fix |
| --- | --- |
| 9975989 | EZGG no longer opens profession windows from add-on code. Craft buttons use a secure opener instead. That was the first cause of blocked bag right-clicks. |
| 760d3f8 | `Blocked.lua` checks `BankPanel.bankType` four times a second and warns in chat (with a Reload button) the moment it turns EZGG-tainted. `/ezgg blocked` prints the log. |
| cc220a2 | Bag markers are drawn later, never inside Blizzard's `UpdateItems`. The bank log follows repeat visits. |

## Evidence from 22 December 2026

`EZGGAccountDB.blocked` on the laptop (WoW 1.60.1, build 71619), at 21:51:

```
e = TAINTED, fn = BankPanel.bankType, v = 0.3.47
before: ... PLAYER_INTERACTION_MANAGER_FRAME_SHOW(3) ... GOSSIP_SHOW COMPANION_UPDATE
        GLOBAL_MOUSE_DOWN BANKFRAME_OPENED PLAYER_INTERACTION_MANAGER_FRAME_SHOW(8)
bank:   #1 BANKFRAME_OPENED(map=clean tab1=clean bankType=clean) page=clean
        #1 after-open(map=clean tab1=clean bankType=EZGG) page=clean
        #1 detected(map=clean tab1=clean bankType=EZGG) page=clean
```

- This was the first bank visit of that session. The player talked to the banker (gossip), clicked the bank option, and the bank opened.
- `bankType` was clean when EZGG's `BANKFRAME_OPENED` handler ran. At the next check (0.25 s or less later) it was EZGG-tainted. So the write that carries EZGG's taint happens while Blizzard handles `PLAYER_INTERACTION_MANAGER_FRAME_SHOW(8)` (Banker), after EZGG's handlers ran.
- The `BankFrame.TabIDToBankType` map and its first entry stayed clean. The value written is clean, so what's tainted is the execution that writes it: some Blizzard code on that path read an EZGG-tainted value first.
- `!BugGrabber` recorded nothing for this, since no action was blocked yet.

## Ruled out

- **EZGG's bank handlers.** Restock, Goals, Crafting, Keep, Market, Ledger, Session and Collector all only schedule work for later, or record data. None of them touches the bank frame.
- **Writing onto Blizzard's bag buttons.** Keep.lua keeps its markers in its own weak table, on its own host frame, and never sets fields on the item buttons.
- **TabsMover.** It moves the bank, bag and merchant windows, but taint it caused would be reported as TabsMover, not EZGG.
- **The XP bar.** Bars.lua only changes the XP/rep bar's alpha, which is not layout.

## Checked against Blizzard's code (27 December)

The source for this exact build is public: `Gethe/wow-ui-source`, branch `forever`. No export from the game is needed.

The bank opens in this order: `BankFrame_Open`, `ShowUIPanel`, `BankFrame:OnShow`, `OpenAllBags`, then `SetTab`, which writes `bankType`. So a tainted value read anywhere in the bag opening is enough.

- **`UISpecialFrames`: ruled out.** Blizzard only reads it through `securecall`, which keeps the taint in.
- **Bag markers calling `EnumerateValidItems`: unlikely.** It can write the bag's `size`, but only when that is empty, and Blizzard sets it before showing a bag. EZGG only looks at bags that are shown.
- **Bag-marker host frames: unlikely.** Keep.lua puts a child frame inside each bag, but Blizzard's bag and bank code never walks a bag's children.
- **Values Blizzard clears again.** `CallbackRegistry:TriggerEvent` sets and clears `executingEvents[event]` without protection. If EZGG's code is running at that moment, the cleared value may stay tainted. No EZGG code was found that sets off one of the bank's own events.
- **Game settings and the watched faction.** Changing them from EZGG (nameplate range, fishing, Advanced Combat Logging, the battleground rep bar) fires events at once, so Blizzard's handlers run inside EZGG's code. Still possible, but no link to the bank was found.

## Suspects left

1. The last two points above: values Blizzard clears again, and game settings or the watched faction.
2. **WorldFrame `OnMouseDown` hooks** in UI.lua and Fishing.lua, plus the `GLOBAL_MOUSE_DOWN` handlers in UI.lua and Macros.lua. A mouse click came just before the bank opened.

## Evidence from 27–28 December 2026 (`v0.3.50`, desktop)

Four new `TAINTED` entries in `EZGGAccountDB.blocked` narrowed the origin down to **the very first bag open of a session**, inside `ContainerFrameCombinedBags:Show()`:

- **27 Dec 00:14 (`reads = #1 none`)**: No bags had opened before the bank visit. All watched bag fields were clean at `BANKFRAME_OPENED`, yet `BankPanel.bankType` turned `EZGG` on `#1 after-open`.
- **28 Dec 12:19 (`reads` before bank)**: `BackpackTokenFrame.Tokens`, `BagItemSearchBox.anchorBag`, `ContainerFrame6.Items`, `ContainerFrame6.size`, `ContainerFrameSettingsManager.bagsShown` — notably **`ContainerFrameCombinedBags.size`, `.Items`, and `.shownSlots` were still clean!**
- **27 Dec 21:45 & 28 Dec 13:49 (`reads` before bank)**: All of the above **plus** `ContainerFrameCombinedBags.Items`, `.shownSlots`, and `.size`.

Comparing `28 Dec 12:19` against Blizzard's `Mainline/ContainerFrame.lua` (`forever` branch) pinpoints the exact transition:
1. Inside `ContainerFrame_GenerateFrame(ContainerFrameCombinedBags, 0, 0)`, line 1300 (`SetBagSize`) and line 1303 (`UpdateItemSlots`) ran **clean**.
2. Execution flipped to `EZGG`-tainted inside line 1304 (`ContainerFrameCombinedBags:Show()`)—before line 1313 (`UpdateSearchBox` → `BagItemSearchBox.anchorBag`), line 1314 (`UpdateContainerFrameAnchors` → `ContainerFrameSettingsManager.bagsShown`), line 1317 (`CheckUpdateDynamicContents` → `BackpackTokenFrame.Tokens`), and the immediately following `OpenBag(5)` (`ContainerFrame6.size` / `.Items`).
3. On subsequent bag opens, `bagsShown` is already tainted, so `ContainerFrameCombinedBags.size / shownSlots / Items` pick up taint too. When the bank later opens, `BankFrame:OnShow` calls `OpenAllBags()` and then `SetTab()` writes `BankPanel.bankType` tainted.

## 29 December 2026, desktop v0.3.51

At 15:33:21 local time, visit 2 recorded interaction 67. Before opening, EZGG already affected BackpackTokenFrame.Tokens, ContainerFrame6.Items and size, and ContainerFrameSettingsManager.bagsShown. BankPanel.bankType changed between BANKFRAME_OPENED and the first after-open sample. No mouse-down event appeared between those points. Clean Up remains unconfirmed. Repeating the sequence after reloading produced no warning and no new taint.log entry.

The local recorder now saves the first EZGG-affected sample for each of eight bag fields in the bank warning's bagTrace, with time, visit and recent events. Samples can narrow the interval but cannot identify the instruction that wrote a value. Consecutive identical gossip checks now share one entry.

## 29 December 2026, desktop v0.3.52

The first saved bagTrace puts the first affected sample 65 seconds before bank visit 1. All times are local.

- 19:16:03, after the auction house opened (interaction 21), a poll found EZGG on the three combined bag fields, both ContainerFrame6 fields, BackpackTokenFrame.Tokens and BagItemSearchBox.anchorBag.
- 19:16:27, after a purchase and auction house close, a poll first found ContainerFrameSettingsManager.bagsShown affected.
- 19:17:08, the bank opened (interaction 8). All eight fields were already affected. BankPanel.bankType was clean at BANKFRAME_OPENED and attributed to EZGG at after-open.

This predates any cleanup click during that bank visit. The polls do not identify a specific writer. The native taint log had no new entries. As a precaution, auction dock and sell frame setup now wait until the next frame. The recorder samples at auction and interaction events and around the deferred UI work.

## Next steps

1. On the next natural occurrence, inspect the saved bagTrace and compare the first affected fields with the bank opening. If native logging was enabled, check `Logs\taint.log` for the first relevant read.
2. Once the exact field/hook is named in `taint.log`, fix the root write/hook in EZGG.

Logs live in `WTF\Account\<account>\SavedVariables\EZGG.lua` (`EZGGAccountDB.blocked`) and `!BugGrabber.lua`. `tools/check-bugs.ps1 -WowRoot <WoW _forever_ folder>` scans the BugGrabber records.
