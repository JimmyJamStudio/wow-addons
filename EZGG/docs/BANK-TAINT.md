# Bank taint: open investigation

Status: **open**, as of v0.3.47 (22 December 2026).

## The problem

Sometimes, when the bank opens, a value in Blizzard's bank code picks up EZGG's taint. Once that happens:

- Right-clicking items in your bags can be refused ("EZGG tried to call UseContainerItem()") until `/reload`.
- On 22 December 2026, on the laptop, the action bars also jumped to the top of the screen during the same bank visit. A `/reload` puts them back. The bar jump has not been proven to come from the same taint, but it happened at the same moment.

It has only been seen on the laptop so far.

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
- **TabsMover.** It moves the bank, bag and merchant windows, but taint it caused would be reported as TabsMover, not EZGG. The player also uses it on the desktop without this problem.
- **The XP bar.** Bars.lua only changes the XP/rep bar's alpha, which is not layout.

## Suspects, not yet checked against Blizzard's code

1. **`tinsert(UISpecialFrames, ...)`** in Theme.lua (every EZGG window) and UI.lua (`EZGGPickList`). Blizzard's `CloseSpecialWindows` walks that table. If the window manager calls it while it switches from gossip to bank, it reads EZGG's entries.
2. **Bag-marker host frames.** Keep.lua creates a child frame inside each Blizzard ContainerFrame (`CreateFrame("Frame", nil, container)`). Opening the bank opens the bags first. Check whether the container layout code reads anything from children it walks.
3. **WorldFrame `OnMouseDown` hooks** in UI.lua and Fishing.lua, plus the `GLOBAL_MOUSE_DOWN` handlers in UI.lua and Macros.lua. A mouse click came just before the bank opened.

## Next steps

1. Get Blizzard's interface code for this client build. Launch WoW with `-console`, then at the login screen press the backquote key (`` ` ``) and run `exportInterfaceFiles code`. The files land in `_forever_\BlizzardInterfaceCode`. Trace everything that runs from `PLAYER_INTERACTION_MANAGER_FRAME_SHOW` (Banker) to the line that sets `BankPanel.bankType`, including `ShowUIPanel` and `OpenAllBags`. List every global or table field it reads.
2. Compare that list with what EZGG writes: the `UISpecialFrames` entries, child frames of Blizzard frames, and hooks.
3. To isolate a suspect without a code change, the player can test with the suspect turned off. For example, untick "Show keep badges on bag slots" in EZGG's settings, then do several bank visits on the laptop. With the badges off and no locked items in the bags, Keep.lua creates no host frames inside the bags.
4. When it happens again, before `/reload`: run `/ezgg blocked` and `/bugsack show`. If you can, also note what was open (bags, EZGG windows, map) and whether a mount, pet or fishing was involved.

Logs live in `WTF\Account\<account>\SavedVariables\EZGG.lua` (`EZGGAccountDB.blocked`) and `!BugGrabber.lua`. `tools/check-bugs.ps1 -WowRoot <WoW _forever_ folder>` scans the BugGrabber records.
