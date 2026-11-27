# Atlas+ by iblame._

An improved Atlas for Bee Swarm Simulator.

## Load it

```lua
loadstring(game:HttpGet("https://gist.githubusercontent.com/saucierauto1/c4b96bf48d16eafd92071f936b0f2adf/raw/"))()
```

The gist file is too big to edit on github.com, so each new version goes into a new secret gist (or load from this repo if it is public).

## What's new compared with Atlas

- **Auto Progression actually works:** egg hatching fixed, hive slot loop fixed, no more crash on the Present step.
- **Gifted Hive** (Toys → Gifted Hive): write a hive recipe like `Music 3, Baby 4, Frosty rest, Bubble rest` and it uses Royal Jelly, eggs and Star Treats to build it. It always keeps the first gifted bee of each type, mythics and event bees. Set a later recipe for when you have more bees.
- **Puffshroom chase:** farms puffs anywhere, then moves every alt into the 15 Bee Zone once a puff at your chosen level spawns there, with alts splitting the fields.
- **Ignore Everything And Farm Puff:** every alt drops everything for an Epic, Legendary or Mythic puff.
- **Tween speed** up to 40.

## To run Auto Progression

Turn on **Farming → Autofarm**, **Toys → Toys → Auto Toys** and **Toys → Progression → Auto Progression**.

## Item tracker

`itemtracker.lua` is a separate script: it tracks every item you gain and use per session, with per-hour rates and an optional Discord webhook.

## Developing

- `./tools/check.sh` compile-checks both scripts.
- `python3 tools/test_gifted.py` tests the Gifted Hive logic on mock hives.
- See `CLAUDE.md` for a map of the code.
