# EZGG data collection (testers)

Testers' EZGG data goes to Cloudflare after they close the game, so quest, NPC, drop, vendor, price and raid data can be combined across players. This is the tester setup, not the public version.

WoW add-ons can't use the internet. EZGG saves its data to SavedVariables when you log out or `/reload`, and a separate uploader on the tester's PC sends it.

| Part | Where |
| --- | --- |
| Worker that accepts uploads (`ezgg-data`) | `src/index.js` |
| D1 database `ezgg-data`: testers and a record of every upload | `schema.sql` |
| R2 bucket `ezgg-uploads`: the uploaded files, gzip-compressed | |
| Uploader for testers | `../tools/uploader/` |

## What gets sent

| Kind | Content | Who |
| --- | --- | --- |
| `world` | `EZGGCollectedDB` without `pins` (your own map notes): quests, NPCs, drops, vendors and what items disenchant into | everyone |
| `market` | `EZGGMarketDB.realms`, `.vendor`, `.version` (AH and vendor prices, not shopping or watch lists) | everyone |
| `account` | `EZGGAccountDB.talents`, `.items` (talent trees and item text) | everyone |
| `gear` | `EZGGCharDB.gear`, one per character, under an anonymous ID | everyone |
| `combatlog` | `Logs\WoWCombatLog*.txt` written after setup | testers who said yes |
| `full-account`, `full-char` | The whole EZGG files, as a backup | owner only |

Never sent by testers: gold (`EZGGLedgerDB`), settings, shopping lists, map pins, character or account names. Accounts and characters show up only as IDs made from a random value kept on the tester's PC. Combat logs do contain the names of everyone in the group, so they are opt-in.

The Worker refuses a kind the code isn't allowed, skips a file it already has, and allows 300 uploads per tester per day.

## First deploy

```powershell
cd EZGG/cloud
npx wrangler login
npx wrangler d1 create ezgg-data          # copy the database_id into wrangler.toml
npx wrangler r2 bucket create ezgg-uploads
npx wrangler d1 execute ezgg-data --remote --file schema.sql
npx wrangler deploy                       # prints the https://ezgg-data.<you>.workers.dev address
```

Put that address in `$DefaultEndpoint` at the top of `tools/uploader/EZGG-Uploader.ps1`.

## Adding a tester

```powershell
pwsh EZGG/cloud/add-tester.ps1 -Name Bob                # prints Bob's upload code once
pwsh EZGG/cloud/add-tester.ps1 -Name James -Role owner  # your own code: also backs up everything
pwsh EZGG/cloud/add-tester.ps1 -Name Bob -Disable       # turns Bob's code off
```

Give the tester the two files in `tools/uploader/` (`EZGG-Uploader.ps1` and `Install EZGG Uploader.bat`) and their code. They double-click the .bat and paste the code. Every 15 minutes a background task checks whether WoW: Forever is closed and sends anything new.

On their PC: `EZGG-Uploader.ps1 -Preview` shows exactly what would be sent, `-Status` shows the last uploads, `-Uninstall` removes it all.

## Looking at the data

```powershell
npx wrangler d1 execute ezgg-data --remote --command "SELECT t.name, u.kind, u.bytes, u.received_at FROM uploads u JOIN testers t ON t.id = u.tester_id ORDER BY u.id DESC LIMIT 20"
npx wrangler r2 object get ezgg-uploads/<r2_key> --remote --file upload.gz
```

Uploads are stored exactly as sent. Combining them (for example rebuilding `QuestData.lua` from everyone's world data) is a separate step that reads from here.

## Testing locally

`npx wrangler dev` runs the Worker with a local D1 and R2 in `.wrangler/`. Use `--local` with the `d1 execute` and `add-tester.ps1` commands, and point the uploader at `http://127.0.0.1:8787` with `-Endpoint`. `pwsh tools/uploader/test-uploader.ps1` checks the SavedVariables handling offline; `package.ps1` runs it too.
