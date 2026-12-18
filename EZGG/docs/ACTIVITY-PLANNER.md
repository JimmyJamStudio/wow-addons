# Activity planner (design, dev-only)

Status: **design draft, 17 December 2026.** Nothing is built yet. This feature is dev-only until it is reviewed for release (see [Dev-only gate](#dev-only-gate)).

## Purpose

You tell EZGG what you want to get done, and it suggests what to do next. Goals have a priority and an optional deadline. The planner ranks activities by how much they move your goals forward per hour, after travel, cost and difficulty. It looks for activities that cover several goals in one trip. It also tells you when buying something is cheaper than farming it.

The question it answers: *"I have two hours tonight. What should I do?"*

## The example this came from

These were the goals on the level 60 hunter on 17 December 2026:

| Goal | Priority | Note |
| --- | --- | --- |
| Leatherworking 281 → 300 | High | About 20 Wicked Leather Belts, about 280 Rugged Leather |
| Major Mana Potions for raid night | High | Deadline: the next raid |
| Reputation (Timbermaw, the Hyjal bag faction, others) | Normal | |
| Gold | Normal | About 280g went on AH purchases between Dec 13 and 17 |

Working through it by hand gave these answers. The planner should reach them on its own:

1. **Buy the potions instead of farming them.** They cost about 2g each. Harpies dropped about 1 in 20 kills, so an hour of farming earns less than buying.
2. **Buy runecloth instead of farming it.** It costs 5s.
3. **Winterspring covers four goals in one loop:** Rugged Leather from skinning, Timbermaw rep and runecloth from the Winterfall furbolgs, mana potions, and Firewater worth about 1g each.
4. **The Salt Shaker cooldown is the best single gold source.** Refined salt sells for about 15g from 3 copper of materials. It should be scheduled whenever it's ready.
5. **One purchase unlocks the cheapest skill path:** Pattern: Wicked Leather Belt, about 5g.

## Concepts

### Goals

| Kind | Progress measured in | Where it comes from |
| --- | --- | --- |
| Profession skill | Skill points | `Crafting.lua` already picks recipes and works out materials per point. The planner turns a skill goal into an item goal for those materials, plus any recipe to buy. |
| Reputation | Rep points | New: rep per kill and per turn-in item, measured in sessions |
| Items | Count | Bags and bank (`Items.lua`), the AH price (`Market.lua`) and drop rates (Collector) |
| Gold | Copper | The ledger (`Ledger.lua`) and loot value at AH prices |
| Raid prep | Items and gold | The Minimum or Full prep missing list from `Raid.lua` becomes item goals |
| Cooldown | A one-off task | `profCDs` (for example `lw_salt`) and the price of what it makes |

Each goal has a **priority** (Must 8, High 4, Normal 2, Low 1) and an optional **deadline**. A goal due within 48 hours counts double. An overdue goal counts triple.

### Activities

An activity is something you can do in a block of time:

- **Farm loop:** a zone and a set of mobs, with skinning and gathering turned on or off. The mob list, spawn areas and elite flags come from `EZGGCollectedDB.npcs`.
- **Dungeon run:** an instance, with group size from `DungeonData.lua`.
- **Cooldown:** fixed short duration, available from its ready time.
- **Crafting batch:** turns materials into skill points or goods.
- **AH trip:** buy items that are cheaper than farming them.

### Rates

Every activity has **yields per hour**: items, rep, gold, skill points. Each rate carries a confidence label:

| Label | Rule | Shown as |
| --- | --- | --- |
| Measured | ≥ 100 looted kills, or ≥ 1 hour of timed sessions | Plain number |
| Rough | 20–99 kills | `~` before the number |
| Guess | < 20 kills | `?`, with the source of the guess in the tooltip |

Thin data gets pulled toward a pooled rate: `(drops + 20 × p0) / (kills + 20)`. Here `p0` is the drop rate of that item across mobs of a similar type and level. This stops cases like "2 kills, 1 potion" from ranking first.

Kills per hour are measured in sessions. Until there's data, the defaults are 40/h for normal mobs and 15/h for elites, adjusted from your own sessions as they come in.

## Scoring

For each activity `A` over a time budget of `T` hours (including travel):

```
progress_g(A) = min(1, rate_g(A) × T / remaining_g)        -- share of goal g finished
score(A)      = Σ_g  weight_g × urgency_g × progress_g(A)
                ─────────────────────────────────────────  × difficulty(A)
                           T + travel(A)
```

- `difficulty` is 1.0 for normal mobs solo and 0.7 for packs with elites solo, which covers the Ashen Acolytes with level 59 elite priests. It is 0.5 for content that needs a group when you're solo, and 1.0 when you're grouped. Deaths recorded in sessions lower it.
- `travel` uses measured flight and walking times. Until those exist, it uses a flat 10 minutes between zones.

### Buy or farm

Your **hourly wage** `W` is the gold per hour of your best gold-only activity, either measured or the default. For an item goal with AH price `p` and drop rate `r` per hour:

- if `p < W / r`, suggest **buying**, and add `p × count` to the gold goal instead
- otherwise rank farming it like any other activity

This is the check that turned "farm mana potions" into "buy them at 2g".

### Combining

A farm loop is measured as a whole: one session in Winterspring records leather, rep, potions and Firewater together. Rates are never added up from separate sessions, because that would count the same hour twice. Before there's a combined measurement, the estimate is per-kill yields × the estimated kills per hour, marked as Guess.

### Building a plan

1. Pick the best-scoring activity.
2. Subtract its expected progress from the goals.
3. Score the remaining activities again, adding travel from the last location.
4. Insert cooldowns at their ready time, and an AH trip when there's something to buy.
5. Stop when the time budget is used. Show 3–5 steps.

Every step explains its score, for example: *"Winterspring loop · 2h · ~60% of LW leather, ~+2,100 Timbermaw, ~8 Major Mana, ~25g/h · Rough."*

## Data to add

What's recorded today, and what's missing:

| Data | Today | Needed |
| --- | --- | --- |
| Kills and drops per mob | `npcs[id].kills/drops`, counted when looted | Kills per hour need the combat log (`CombatLog.lua`). Mobs with no loot don't count yet. |
| Skinning yields | Recorded, but mixed into `drops`. Rugged Leather and Pristine Hide from yetis and dragonkin show it. | Keep skinning apart, as `skins[itemID]` per mob, so "drops per kill" and "leather per skin" aren't blended |
| Herb and ore nodes | Gather spells are seen (`GATHER_SPELLS`) | Count nodes per hour and yield per node, per zone |
| Rep | **Built (`Rep.lua`).** Standings per character, and every gain credited to the kill or quest turn-in that earned it (`npcs[id].rep`, `quests[id].rep`) | Turn-in items (beads, feathers) aren't credited separately yet. They count as quest turn-ins. |
| Time and sessions | Built: `Session.lua` (gold per hour) | Start, end, zone, main mob, active time (a gap over 5 minutes is a break), coin, item value, costs, kills and rep, for each of your last 50 sessions in `EZGGCharDB.session.hist`. The planner reads these for measured rates. |
| Travel | Flight cost only (ledger `flight`) | Flight durations from taxi start and end. Walking time between zones. |
| Difficulty | Elite flag (`rec.c`) | Deaths per session, and whether you were grouped |
| Prices | `EZGGMarketDB` history | Already there |
| Patch changes | Not handled | An optional "use data since" date per item family (herbs, Black Lotus, mana potions, food) for the 17 December patch. Off for now: we're collecting fresh data first. |

All new data stays local and anonymous, like the rest of the Collector. It must not touch combat or cost noticeable CPU.

## Making it work for every player

The planner has to help someone who installed EZGG yesterday. It can't depend on a chat bot, a website, or months of their own data. Everything below runs inside the addon.

### The answers come from rules, not a chat bot

The scoring above is plain arithmetic, so the addon can work out every suggestion itself. The explanation is built from fixed sentence templates filled in with numbers, so it reads like advice without any AI:

> **Winterspring · about 2h · Rough**
> Covers 3 of your goals: ~60% of the leather for LW 300, ~+2,100 Timbermaw, ~25g/h.
> **Buy, don't farm:** Major Mana Potion. The AH has it for 1.99g. Farming one takes about 3 minutes, worth 1.25g of your time.

Each sentence comes from a known part of the score: goal progress, buy or farm, travel, confidence. Hovering a number shows how it was worked out.

### Goals filled in from the game

Players pick goals. They don't type them:

| Goal | How it's filled in |
| --- | --- |
| Profession skill | Lists your professions with current skill. You pick a target (default 300). |
| Reputation | Lists the factions your character has, with standing. You pick the standing you want. |
| Item | Shift-click an item, or drag it in. Crafting goals and raid prep add theirs automatically. |
| Raid ready | Pick the raid. Raid readiness supplies the missing list. |
| Gold | A target, or "keep at least X". |

Templates cover common goals in one click: "Raid ready for Tuesday", "Level a profession", "Exalted with…".

### Data a new player doesn't have yet

1. **Shipped starting data.** A build tool, like `tools/build-questdata.lua` does for quests, packs anonymous totals from collected data into the addon. That means kills, drops and skins per mob, nodes per zone, and rep per kill, with no character, realm or guild. A new player starts with **Rough** or **Guess** rates instead of nothing.
2. **Their own sessions** take over as they play: their numbers replace the shipped ones mob by mob, and the confidence labels change.
3. **Their own prices** come from their AH scans. If they've never scanned, the planner says so and ranks only on things it can count, like rep, skill points and item quantities.

### What it reads automatically

No setup:
- professions and skill
- known recipes
- reputation standings
- spec (from talents)
- bags and bank
- gold
- cooldowns
- AH prices from the last scan

### Settings that change the answers

- **Raid loot goes to the guild:** guild raids don't count toward material goals. This is on by default, because most guilds collect raid materials.
- **Grouped content:** the planner suggests dungeons only when you're in a group, or when you turn on "I can find groups".
- **Time budget** and **gold reserve:** for example, "never plan to spend below 100g".

### What an addon can't do

- No prices from other realms, and no outside data. Everything comes from what this player, or the shipped data, has seen.
- It doesn't know how busy a zone is, or how fast items sell. It shows how many are listed instead.
- It can't buy or sell by itself. As in Market, every purchase needs a click.

## Screens

The planner opens from the Planner menu as **Activity planner**, and only in dev builds.

- **Left:** goals list. Use "Add goal" to pick a kind (skill, faction, item, gold, raid prep), then set the target, priority and deadline.
- **Right:** ranked activities with their confidence labels. Click one to expand its per-goal breakdown and the buy-or-farm comparison.
- **Bottom:** time budget (1h / 2h / evening) and a **Start session** button.
- **Session HUD:** a small timer with live rates (kills/h, gold/h, rep/h), which can be docked with the existing widgets.
- **Goal tracker:** planner goals appear as progress lines next to craft goals.

## Dev-only gate

The planner stays out of every shipped build until we decide to release it. It uses EZGG's general [dev mode](DEV-MODE.md):

- Its code lives in `addon/EZGG/Dev/`, and the TOC loads it inside the `#@do-not-package@` block.
- It adds its menu entry and commands through the `FP.DevMenu` and `FP.DevCommands` hooks.
- `package.ps1` removes it from release zips and fails the build if anything is left behind.
- `/ezgg dev off` hides it in your own client.
- Goals are saved in `EZGGCharDB.planner` and sessions in `EZGGCollectedDB.sessions`. A release ignores both.

## Phases

1. **Gate.** Build [dev mode](DEV-MODE.md) first: the `Dev/` folder, hooks, packager guard and its offline test.
2. **Sessions.** Timed sessions, kills per hour from the combat log, skinning yields, nodes, rep, deaths and flight times. Saved, and visible in a simple dev panel.
3. **Model.** A pure Lua module for goals, rates (with confidence), scoring, buy-or-farm and plan building. Tested offline against [`tools/fixtures/planner-2026-12-17.json`](../tools/fixtures/planner-2026-12-17.json). That's real, anonymous data from patch day: two AH scans six hours apart, the leatherworking recipes, drop counts and the goals. Its `expected` list holds the answers the planner must reach. One of them matters most: the Blue Dragonscale Helm looked best in the first scan and lost money in the second, because only 9 were listed. Rankings must use multi-day medians and flag thin listings.
4. **Window.** The planner window, session HUD and tracker lines. Checked in the UI simulator at normal and large scale.
5. **Plans.** Time budgets, multi-step routes and cooldown insertion.
6. **Release review.** Decide what ships, and update player docs and the changelog.

## Open questions

- Are the priority weights (8 / 4 / 2 / 1) and the deadline multipliers about right? Or should priority be a simple ordering instead?
- Should plans cover one character or the account? For example, gold on alts, or having an alt do the salt cooldown.
- What's the default time budget?
- Which Forever-specific reputations matter, and how do you gain them? For example, the Mount Hyjal bag faction: kills, turn-ins, or both?
- Should "Start session" be manual only, or should EZGG offer to start one when you've been killing in one zone for a few minutes?
