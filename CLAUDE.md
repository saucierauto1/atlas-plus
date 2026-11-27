# Atlas+ by iblame._

An improved version of the Atlas script for Bee Swarm Simulator (Roblox), run through an executor with `loadstring`. The owner is iblame._ (GitHub `saucierauto1`). They write in English and Swedish, test in-game on alt accounts (often a cloud phone), and report bugs with screenshots of the Atlas Console.

## Files

- `atlas.lua` — the whole script (~69k lines, decompiled/deobfuscated Luau, so names like `v134` and `remoteData` are decompiler leftovers).
- `itemtracker.lua` — a standalone item tracker (own GUI, session gained/used/per hour, Discord webhook).
- `tools/check.sh` — compile-checks both scripts with the Luau compiler (downloads it to `tools/bin/` on first run).
- `tools/test_gifted.py` + `tools/gifted_mocks.lua` — runs the Gifted Hive decision logic against mock hives.

Always run `./tools/check.sh` after editing, and `python3 tools/test_gifted.py` after touching Gifted Hive. Nothing can be tested in-game from here, so say so plainly.

## Where things are in atlas.lua (approximate line numbers, re-grep before editing)

| Area | Find it with |
|---|---|
| Default config (`cfg`) | `^local cfg = {` (~131); sections `gifted = {` (~418), `puffshrooms = {` (~607) |
| GUI title "Atlas+ by iblame._" | `local title = "Atlas+` (~1657) |
| Game module wrappers | `^gameApi.Setup = function` (~1187); `gameApi:Event`, `gameApi:Cache`, `gameApi:CanBuy` |
| Movement | `goTo = function` (~7153); tween speed slider `tweenSpeedSlider` (~67752) |
| Puffshroom chase / zone mode / ignore-everything | `^local puffChase = {` (~56007), `findPuffshroom`, `farmPuffshroom`, `puffChase.idle` |
| Sprouts | `local function findSprout` (~57376) |
| Auto Progression | `remoteData = {` (~62858): default route, `giftedInfo`, Gifted Hive methods, `HatchEgg`, `Handle` (~63510) |
| Main farm loop | `local function v134` (~64184), `autofarmLoop` (~64723) |
| Puffshroom GUI | `Puffshrooms.AddSwitch("Farm Puffshrooms"` (~65704) |
| Gifted Hive GUI | `local GiftedHive = toys.AddFolder` (~66758) |

## Conventions

- Hive data: `gameApi:Cache().Honeycomb["x1"]["y1"] = { Type = "Basic", Traits = {...} }`; inventory counts in `playerData.Eggs[key]` (keys like `RoyalJelly`, `StarTreat`, `Basic`, `TabbyBee`). Items you have never owned are **nil**, not 0 — always use `(x or 0)`.
- Items are used on a cell with `gameApi:Event("ConstructHiveCellFromEgg", x, y, key, 1, false)`, then the cache is updated with `gameApi:CacheSet`.
- `error("return", 0)` is how a step ends a farm-loop pass early; other errors are logged as `[Warn]` and the loop restarts, so a bug in progression silently blocks everything after it.
- Multi-select dropdowns with `{ Blacklist = true }` save the **unticked** items; without it they save the ticked ones.
- Auto Progression only runs with Autofarm **and** Toys → Auto Toys **and** Toys → Progression → Auto Progression on.
- Keep changes surgical (Python find/replace with exact-count asserts worked well); the file is too large to rewrite.

## What has been changed from original Atlas

- Tween speed up to 40.
- Puffshroom chase: chase mode (farm anywhere) and zone mode (all alts move into the 15 Bee Zone + Strawberry Field once a puff at or above the set level spawns there, split fields through shared claim files in `atlas/puffchase/`, juggle zone sprouts). Accounts never switch puffs mid-farm for a higher rarity and finish puffs in their own field first.
- "Ignore Everything And Farm Puff" for Epic/Legendary/Mythic (every account drops everything for it).
- Deobfuscation left loops like `for _, x in v147, v148, v149 do` (iterating nil); fixed in the Blender ingredient check and the Nectar planter "Farm In Field". Grep for that shape if a `[Warn] attempt to call a nil value` shows up.
- Auto Progression fixes: `HatchEgg` was broken by deobfuscation (never hatched); hive-slot buying looped forever (now checks full cost, only buys when the hive is full, verifies, backs off 10 min on failure and logs the game's reply); the route's Present step crashed when the account had no Present item.
- Gifted Hive (inside Auto Progression): a hive recipe such as `Music 3, Baby 4, Frosty rest, Bubble rest`, a later recipe from N bees, always keeps the first gifted of each type, mythics and event bees; Royal Jelly the worst unkept bee, re-roll filler while a numbered bee is still missing; Silver/Gold/Diamond/Mythic eggs fill empty slots or replace weaker unkept bees; Star Treats only on ticked event bees (Tabby first).

## Open items

- Hive slot purchase: the game replied `false` to `{ Category = "HiveSlot", Amount = 1 }` even with enough honey and a full hive. It now also tries `Type = "HiveSlot"` and logs honey/cost/distance/the game's CanPurchase result on separate lines; use those lines to find the real requirement.
- Confirm eggs can replace an occupied cell (if not, the console shows "failed to use … on cell").
- The owner wants to "go deeper" with later recipes and progression once the early hive works.
