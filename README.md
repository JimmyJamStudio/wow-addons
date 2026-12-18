# WoW add-ons

Jimmy Jam Studio's World of Warcraft add-ons. Each add-on project lives in its own folder.

| Project | What it is | Game |
| --- | --- | --- |
| [EZGG](EZGG/) | All-in-One Forever HUD & Companion: Quest & Dungeon Tracker, Party Sync, Travel Gear Swap, Item Locks, Crafting & Queue, Restock | WoW: Forever |

## Setting up another computer

1. Clone the repo: `git clone https://github.com/JimmyJamStudio/wow-addons.git`
2. Turn on the commit checks once: `git config core.hooksPath .githooks`
3. Install LuaJIT for the tests and syntax checks: `winget install DEVCOM.LuaJIT`
4. Link the add-on into the game, using that computer's paths (see [Working on an add-on in game](#working-on-an-add-on-in-game)). If an `EZGG` folder from CurseForge is already in `Interface\AddOns`, move it out first.
5. Check everything: `pwsh EZGG/tools/package.ps1` runs every test and builds the zips in `EZGG/dist/`.

Saved data (`WTF\...\SavedVariables\EZGG*.lua`) isn't in git. A new computer starts with empty AH prices and history unless you copy those files across while the game is closed.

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
