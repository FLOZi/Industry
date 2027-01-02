# Bugfix thread: handover (31 Dec 2026)

Written for a new Claude thread that takes the general bugs and the save/load problems off the
roads thread. Read `Docs/ROADMAP.md` ("Where things stand", "To confirm in the engine" and
Phase 5) first. Nothing here counts as verified until FLOZi has seen it in the engine.

## The project

"Industry": a single-player Settlers 2 / Tropico / Anno-style city builder on Recoil (engine
2026.09.02), set in Victorian Yorkshire, on the `1944_Moro_River_V1` map. Folk are real units,
goods are a Lua construct, the UI is RmlUi. Repo: `https://github.com/FLOZi/Industry`, which says
"repository moved" but takes pushes.

## How to work (FLOZi's standing rules)

- One change, one commit, pushed to `main`. No branches for small things.
- `git pull --rebase --autostash origin main` before `git push origin HEAD:main`.
- Never `git add -A`. Other threads and agents edit the same working tree at the same time: add
  the paths you changed, and commit only your own hunks if a file holds someone else's edits.
- After a roadmap edit run `wc -l Docs/ROADMAP.md` and check the change is the size you meant.
  (A past edit blew the file up.)
- Do not worry about loading saves from older versions.
- Never call `Spring.SetSquareBuildingMask` directly: use `GG.BuildingMask.Claim/Release/Get`.
- A custom command with more than one parameter may be dropped by `Spring.GiveOrderToUnit`.
- RmlUi click handlers receive `(widgetTable, arg)`. Synced Lua has no `rawget`/`rawset`.
- Say "hypothesis" about anything not read from a log or seen in the engine. Do not predict
  results of an engine run; hand FLOZi exact in-engine commands and wait.
- Tests: `texlua` (Lua 5.3) and a stub engine in `tests/harness.lua`. All of them:
  `for t in tests/test_*.lua; do texlua $t 2>&1 | grep -A3 FAIL; done` (about 5 minutes).
  Run the few that touch your files while working. No package installs are possible in the
  workspace.
- Logs come from Windows (`H:/Spring Content/...`, GTX 960). Frame rate is 30 a second.

## Who owns what

- Roads thread: `roadgrades.lua`, `roadpaint.lua`, `world_roads.lua`, `spike_roads.lua`, the shoulder
  option, road width, Phase 8.
- Fields thread: `production_fields.lua`, `Units/Fields.lua`, `gui_fields.lua`, `fieldplan.lua`,
  the milestones gadget, `api_building_mask.lua`, the clay pits and brickworks.
- Art thread: models, yardmaps, textures, `Docs/ART.md`. Jams caused by a building's yardmap
  (the weavers' cottages' one-square walls) are theirs.
- This thread: jams and stuck folk that are not a yardmap or road problem, the starting layout
  and allocation, delivery goals, and engine-side state lost on a load. If a fix needs a file
  another thread owns, make the smallest change and say so in the commit message.

## Task 1: engine-side state lost when an engine save is loaded

The engine's save (`/save` or the panel's Save, `Saves/<name>.ssf`) stores the Lua heap, units,
features and the like, and starting the engine on that file restores them. **The synced gadgets'
`Initialize` does not run again**, so anything a gadget set in the engine from Lua (not kept
by the engine) goes back to the map's defaults while the Lua tables still say it was done.

**Mostly done (1 Jan 2027).** What the engine keeps and loses is in the roadmap's Phase 5, from its source and FLOZi's test:
- Terrain-type speeds are lost, and healed by `world_roads.lua`: confirmed (control 1045 frames after a reload).
- Unit tooltips are lost, and with them folk's names in the info panel: set again by `SaveLoad.Resend`. Confirmed.
- Masks, rules params, `maxSpeed`, heights and the typemap are in the save. No `GG.Afresh` list is needed.
- Lua's ground decals come back with nobody to own them (a removed site's plate stayed): `gfx_stray_decals.lua` clears them. Confirmed.

`game_saveload.lua`'s Save callin is silent because `/save` never calls it: only `/luasave` does. Still open, and minor: four
`Bandwidth limit was reached` warnings after a quick-save (none in the log of 1 Jan).

## Task 2: things built but not yet seen in the engine

**Done (2 Jan 2027)**, but for what needs more of a town than the start: a clamp with one worker lights, "no room for more bricks till some are taken",
nobody `got nowhere` at the edge of a woodman's shelter, temporary porters, and a jobless resident who fetches the bread. They are in the roadmap.

Each comes from "To confirm in the engine". Give FLOZi the check, wait for a log.

- **Starting allocation** (`e7549af`, `326d435`): `TOWN.jobs` in `game_setup.lua` is bakehouse 3,
  mill 2, field 2, yard 2 and 3 housekeepers (12). (FLOZi saw it at 0/3 on 1 Jan, after raising the yard: a building now keeps its last worker, confirmed. Hunger at 0 confirmed 2 Jan, while the firewood lasts.) Look for the bakehouse at `workers 3/3` with
  `ind_dump`, bread in the cottages, and hunger 0 at about frames 2500, 5000 and 7500. Earlier
  every folk reached hunger 3 with the bakehouse unstaffed.
- **Edge-goal arrival** (`c916b7f`): `cmd_deliver.lua` rings the real rectangle 12 elmos off a
  building and counts standing on that edge goal as arrived. Look for no `got nowhere` at a
  building's edge, and a `stuck:` goal about 12 off the footprint.
- **Start layout** is confirmed (mill (9136,1944), bakehouse (9208,1768); no stuck dump there).
- Cluster A, near (9200,1700), was not seen again. The cottage jam at (9054-9106, 2184), by
  the weavers' cottages (9064,2160), is the one-square-wall yardmap problem: the art thread has
  it. Check it is gone after their change; if folk still jam, the log's `stuck:` lines are the
  evidence.
- Unconfirmed from earlier: temporary porters, housekeeping, the folk info panel's names, and
  probe items 2, 3 and 6 of the probe checklist.

## Reading the log

- `[industry] unit N got nowhere at (x, z) on its way to (gx, gz), so it steps aside (try K)` and
  the `stuck:` lines under it (ground, features, buildings, move data, path) are the diagnostics
  from `cmd_deliver.lua`. Footprints in `stuck:` are the engine's, in 16-elmo squares; yardmap letters are 8 elmos.
- Speeds: `GetUnitVelocity` is elmos per frame; `maxSpeed` in the move data is elmos a second.
  Folk `maxVelocity` is 1.5 a frame (45 a second); the ground is 0.4 and the hunger slowdown 0.7.
- The pathfinder must be HAPFS (the engine log says `using HAPFS`). Do not switch to QTPFS.
- Loading an engine save from the panel goes on in the same `infolog.txt`. The reloaded game begins after `Loading Saved Game`, with
  `Loading Unsynced LuaRules`. Ask for the log after the game has been quit, or it may be cut short.

## Where things are

- `LuaRules/Gadgets/game_saveload.lua`: the project's own save system and the `Save`/`Load` callins.
- `LuaRules/Gadgets/game_setup.lua`: the start layout, `TOWN.jobs`.
- `LuaRules/Gadgets/cmd_deliver.lua`: deliveries, edge goals, `stuck:` dumps.
- `LuaRules/Gadgets/settlement.lua` and `manager_workers.lua`: labour pool, hunger, priorities.
- `tests/harness.lua`: the stub engine. Options: `groundHeight`, `mapSize`, `realMill`, `modOptions`,
  `terrainSpeeds`, `without`, `bakehouseFirewood`, `world.OldStartJobs()`.
- Dev commands: `/luarules ind_dump`, `ind_save`, `ind_load`, `ind_spawn`; the roads thread's
  `ind_road_detour` is a handy control for "are speeds right" (about 1045 frames bare).
