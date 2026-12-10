# WoW add-ons

Jimmy Jam Studio's World of Warcraft add-ons. Each add-on project lives in its own folder.

| Project | What it is | Game |
| --- | --- | --- |
| [EZGG](EZGG/) | All-in-One Forever HUD & Companion: Quest & Dungeon Tracker, Party Sync, Travel Gear Swap, Item Locks, Crafting & Queue, Restock | WoW: Forever |

## Layout

Each project folder holds its own README, docs and tools. The in-game add-on folders live under `<project>/addon/`.

## Keeping embedded libraries current

Add-ons embed their libraries so players install one thing. Each project with embedded libraries has a `tools/update-libs.ps1`:

- `pwsh <project>/tools/update-libs.ps1 -Check` reports whether the embedded copy matches the version installed in the game. Your add-on manager keeps the installed one up to date.
- `pwsh <project>/tools/update-libs.ps1` refreshes the embedded copy. Commit the result.
- The pre-commit hook in `.githooks/` runs the check and warns without blocking the commit. Enable it once per clone with `git config core.hooksPath .githooks`.
- In game, `/ezgg version` shows the embedded and installed versions.

Run the check before every release.

## Checking Lua syntax

`pwsh tools/check-lua.ps1` parses every add-on Lua file with LuaJIT, which uses Lua 5.1 syntax like WoW. Embedded libraries are skipped. The pre-commit hook runs it and stops a commit that has a syntax error. Install LuaJIT once with `winget install DEVCOM.LuaJIT`.

This only catches syntax errors. Runtime errors, such as calling a missing function, still show up only in game, so keep BugSack handy.

## Working on an add-on in game

Link each add-on folder into the game's `Interface\AddOns` with a directory junction, so edits go live after a `/reload`. New files need a full game restart. For example, in PowerShell:

```powershell
$addons = "D:\Warcraft\World of Warcraft\_forever_\Interface\AddOns"
New-Item -ItemType Junction -Path "$addons\EZGG" -Target "D:\GitHub\wow-addons\EZGG\addon\EZGG"
```
