# Dev mode (design)

Status: **design draft, 17 December 2026.** Nothing is built yet.

EZGG needs one place for features and tools that are only for development. They should be on in your own client, and they should be off or missing in every build players download. Today, debug and test commands ship to players as ordinary slash commands, and nothing in the build checks for that.

## Two kinds of dev code

| Kind | Example | In a release |
| --- | --- | --- |
| **Dev-only features**: work in progress, or tools only you use | Activity planner, Collector analyzers | **Removed.** The files aren't in the zip. |
| **Diagnostics**: commands that help when a player reports a bug | `/ezgg gather debug`, `/ezgg selftest` | **Your choice for each one:** remove it, or keep it as a normal command |

## How it works

1. **Folder.** Dev-only code lives in `addon/EZGG/Dev/`. The first file, `Dev/Dev.lua`, sets `FP.DEV = true` and registers the `/ezgg dev` command.
2. **TOC block.** The TOC loads dev files between `#@do-not-package@` and `#@end-do-not-package@`. That's the same marker the CurseForge packager uses, so it keeps working if we switch packagers.
3. **Hooks in shipped code.** Shipped code never calls dev code directly. It offers three small hooks, and dev files fill them in:
   - `FP.DevMenu`: extra entries for the minimap menu, under a **Dev** heading
   - `FP.DevCommands`: extra `/ezgg` subcommands, checked before "unknown command"
   - `FP.DevHub`: an optional Hub tab
   
   In a release the hooks are empty and do nothing.
4. **Runtime switch.** In a dev build, `/ezgg dev off` hides every dev feature without editing files, so you can play exactly what players get. `/ezgg dev on` brings them back. The setting is saved per account in `EZGGAccountDB.dev`. In a release, `/ezgg dev` replies "Dev tools aren't included in release builds."
5. **Data.** Dev features keep their saved data under a `dev` key or their own key, such as `EZGGCharDB.planner` or `EZGGCollectedDB.sessions`. A release ignores it, and nothing breaks if it's there.

## Release guard

`tools/package.ps1` already runs syntax checks, lint and every offline test. CI (`ci.yml`) and releases (`release.yml`) both run it. It will also:

1. Leave `Dev/` out of the staged copy.
2. Remove the marked block from the staged TOC.
3. **Fail the build** if the staged addon still contains any of these:
   - a `Dev\` or `Dev/` path
   - `FP.DEV = true`
   - either marker
   - a file listed in the TOC that doesn't exist
4. Print `Dev features: N files excluded` so the build log shows what was removed.

`tools/test-package.lua`, a new offline test, builds a staging copy from a fixture with a dev file. It checks that the guard removes the file, and that a planted `FP.DEV = true` fails the build.

## What's dev-only today

Current shipped commands and tools that could go behind dev mode. **Nothing moves until you decide.**

| Today | What it does | Suggestion |
| --- | --- | --- |
| `/ezgg debug town`, `/ezgg debug quiver` (`Core.lua`) | Print merchant town check and bag types | Dev-only |
| `/ezgg collect drift`, `phantom`, `export` (`Collector.lua`) | Pin-drift analyzer, gated-quest report, JSON export | Dev-only. Plain data collection stays shipped. |
| `/ezgg queue test` (`Core.lua`) | Fake Dungeon Finder countdown for 30 seconds | Dev-only |
| Quest debug, `/ezgg quest debug` (`Goals.lua`) | Prints how a quest's waypoint was chosen | Diagnostic: keep, useful in bug reports |
| `/ezgg gather debug` (`Gather.lua`) | Shows what the node pop-up sees | Diagnostic: keep |
| `/ezgg selftest` (`Core.lua`) | Runs internal checks | Diagnostic: keep |
| `/ezgg debug party` (`PartyWatch.lua`) | Names the addon behind "You aren't in a party" | Diagnostic: keep. It helps players with addon conflicts. |
| ProfessionDB "(Dev: run tools/update-libs.ps1…)" message (`Core.lua`) | Tells a developer to refresh the embedded library | Dev-only. Players can't act on it. |
| `ForeverPlannerDump` addon | Captures skills, recipes and gear | Already separate and never shipped. Leave as is. |

New dev-only work goes in `Dev/` from the start. The first one is the [activity planner](ACTIVITY-PLANNER.md).

## Releasing a dev feature

1. Live checks pass and are recorded in the roadmap's verification log.
2. Move the file out of `Dev/`, and move its TOC line out of the marked block.
3. Replace its hook registration with a normal one, if needed.
4. Add player docs and a changelog entry, then bump the version as usual.

## Build order

1. `Dev/Dev.lua`, the three hooks and the `/ezgg dev` switch.
2. The `package.ps1` guard and `test-package.lua`.
3. Move the commands you choose from the table above.
4. Start the activity planner inside `Dev/`.

## Open questions

- Which commands in the table move to dev-only?
- Should a dev build show a small "DEV" tag on the minimap button, so it's never mistaken for a release when you take screenshots?
- Should the guard also block `print(` calls left in shipped files outside `FP:Print`?
