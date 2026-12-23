# Bank taint: open investigation

Status: **open**, as of v0.3.47 (22 December 2026).

## The problem

Sometimes, when the bank opens, a value in Blizzard's bank code picks up EZGG's taint. Once that happens:

- Right-clicking items in your bags can be refused ("EZGG tried to call UseContainerItem()") until `/reload`.
- On 22 December 2026, on the laptop, the action bars also jumped to the top of the screen during the same bank visit. A `/reload` puts them back. The bar jump has not been proven to come from the same taint, but it happened at the same moment.

It has only been seen on the laptop so far.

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
