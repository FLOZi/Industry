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

Seen so far:
- Terrain-type speeds and the typemap (roads): folk walked 2.5x too fast after a reload. Fixed
  and tested against the stub in `58c75c5`: `world_roads.lua` reads speeds back on the first
  frame and every 30 frames after, and normalises and repaints when they are lost. **Not yet seen
  in the engine.** The log FLOZi sent (a reload that ends at `Loading Saved Game`) does not reach
  the new session. Expected in the new session's log: `roads: WARNING terrain speeds were lost`,
  then `healed: N road(s) ...`, and an `ind_road_detour` control of about 1045 frames (436 when it
  is broken).
- Clay pits (an engine heightmap): lost by the engine's load until the fields thread's `2df7530`
  (`GG.ClayPits.Afresh()` in `game_saveload.lua`). Not yet confirmed in the engine.

Still unchecked: the other items of the 10-item SURVEY in the roadmap's Phase 5. The likely
losses are building masks (`api_building_mask.lua:82`), game rules params, unit rules params
and tooltips, the hunger `maxSpeed`, and ground decals from unsynced gadgets.

What to do:
1. Ask FLOZi for one reload test that covers all of them: quick-save (`/save`), reload, then
   report: can you build on a field or clay pit (masks); do the units' tooltips and info panel
   still show; are decals, fences and carried goods drawn; do hungry folk walk slowly; do the
   custom commands (deliver, remove) still exist. Then paste the infolog **from the reloaded
   session**, not the one that ends at `Loading Saved Game`.
2. From that, decide on one generic mechanism rather than ten fixes. The roadmap's own suggestion
   is that `world_roads.lua`'s heal publishes a counter (`GG.Roads.Heals()`) others poll. A neater
   shape: a small `GG.Afresh` list that each gadget registers a re-apply function with, called
   from `game_saveload.lua` and from the first frame after a reload.
3. Add the stub-engine tests (the harness can already model lost terrain speeds with the
   `terrainSpeeds` option; extend it for the others) and record each result in the roadmap.

Also open here: `game_saveload.lua`'s Save callin runs but its `Spring.Echo` does not show in
the log. Four `Bandwidth limit was reached` warnings follow a quick-save: something sends a large
payload then. Both are minor.

## Task 2: things built but not yet seen in the engine

Each comes from "To confirm in the engine". Give FLOZi the check, wait for a log.

- **Starting allocation** (`e7549af`, `326d435`): `TOWN.jobs` in `game_setup.lua` is bakehouse 3,
  mill 2, field 2, yard 2 and 3 housekeepers (12). Look for the bakehouse at `workers 3/3` with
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
- A reloaded engine save writes a new infolog. Always ask for the one after `Loaded SYNCED gadget` lines (or their absence).

## Where things are

- `LuaRules/Gadgets/game_saveload.lua`: the project's own save system and the `Save`/`Load` callins.
- `LuaRules/Gadgets/game_setup.lua`: the start layout, `TOWN.jobs`.
- `LuaRules/Gadgets/cmd_deliver.lua`: deliveries, edge goals, `stuck:` dumps.
- `LuaRules/Gadgets/settlement.lua` and `manager_workers.lua`: labour pool, hunger, priorities.
- `tests/harness.lua`: the stub engine. Options: `groundHeight`, `mapSize`, `realMill`, `modOptions`,
  `terrainSpeeds`, `without`, `bakehouseFirewood`, `world.OldStartJobs()`.
- Dev commands: `/luarules ind_dump`, `ind_save`, `ind_load`, `ind_spawn`; the roads thread's
  `ind_road_detour` is a handy control for "are speeds right" (about 1045 frames bare).
