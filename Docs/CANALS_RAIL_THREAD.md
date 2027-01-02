# Canals and rail thread: handover (2 Jan 2027)

Written for a new Claude thread that takes canals, boats and rail off the roads thread, which
has got too long. Read `Docs/ROADMAP.md` first ("Threads", "Where things stand", Phase 8 and the
"Player road tool" notes, and Phase 8's "Then canals and boats, then rail"). Nothing here counts
as verified until FLOZi has seen it in the engine: say "hypothesis" or "stub-tested only".

## The project and how to work

Same as `Docs/BUGFIX_THREAD.md` ("The project" and "How to work"): one change, one commit, pushed
to `main`; `git pull --rebase --autostash origin main` first; never `git add -A`; check
`wc -l Docs/ROADMAP.md` after a roadmap edit; never call `Spring.SetSquareBuildingMask` (use
`GG.BuildingMask`); stub tests with `texlua`; hand FLOZi exact in-engine commands and wait for a
log; do not predict engine results. Work can be given to background agents with a full brief.

## Who owns what

- Roads thread (the one you came from): the road files in the roadmap's Threads list. Roads are
  done and confirmed in the engine as of 2 Jan 2027. You may read them freely and copy their
  patterns; if you must change one, make the smallest change and say so in the commit message.
- Fields thread: `api_building_mask.lua`, fields, clay pits and the brickworks.
- Art thread: models, yardmaps, textures. You need art for canal pieces, a lock, bridges, track
  pieces, a locomotive, wagons and a wharf or station: `Docs/ART.md` is how to ask.
- Bugfix thread: jams, the start layout, and engine state lost on an engine save.

## What exists

- `LuaRules/Gadgets/game_trains.lua`: FLOZi's 2020 prototype ("Choo Choooo!", a fixed HEIGHT = 80
  "TODO: remove and track ground"). He described it as rudimentary and needing considerable
  revision; a train moves by `MoveCtrl`, which handles bridges fine. Read it before deciding
  anything about rail.
- Boats and the aqueduct already exist as unitdefs (the roadmap says so). Read how they are
  defined and what they do today. Whether a canal is water that boats float on (a channel dug in
  the ground, or the typemap of a ship move class) is open: see below.
- Goods are a Lua construct and folk are real units; carried goods are drawn by `gfx_carried.lua`.
  How a canal boat or a train would carry goods between places is a design question for FLOZi.

## What the roads taught us (all engine-confirmed unless marked)

- The pathfinder must be HAPFS (the log says `[IPathManager::GetInstance] using HAPFS`). QTPFS
  never followed roads. A unit's speed on a typemap cell is read from the cell under its CENTRE,
  not its footprint. Cells are 16 elmos on Moro.
- No terrain speed anywhere may be above 1.0, because HAPFS bounds its coarse search by the
  map-wide maximum speed modifier, read before gadgets run. So the map's ground is slowed to
  1/fastest, the fastest road is 1.0, and the folk's own speed in their unit definition is scaled
  by the inverse (`roadgrades.lua`: `FASTEST`, `SCALE`, `Grades`; `roadpaint.lua`
  `NormaliseSpeeds`). A new grade for a canal towpath or a rail bed goes in that one table of
  grades, never a speed set elsewhere. Untested: whether boats or trains need their own grade at
  all (MoveCtrl units ignore the typemap; ship move classes use their own speeds).
- FLOZi's rule: no speed-up that is not visibly represented. The painted band must equal the
  drawn one.
- Pathfinders catch up with a typemap change over the next frames: test folk spawn about 450
  frames after a change.
- After an engine save is loaded the synced gadgets' `Initialize` does NOT run again, and
  anything set in the engine from Lua that the engine does not keep is lost (terrain speeds and
  the typemap were; masks, rules params and `maxSpeed` are kept). `world_roads.lua` notices and
  heals this (`[industry] roads: WARNING terrain speeds were lost` then `healed: ...`). Anything
  you set in the engine from Lua needs the same: keep the state in the Lua heap and re-make it.
  `game_saveload.lua`'s `Resend` calls each gadget's `Afresh`.
- Custom commands with more than one parameter can be dropped by `Spring.GiveOrderToUnit`: use
  `Spring.SendLuaRulesMsg` (roads: `indroad ...`).

## The road tool is the pattern to copy

`roadtiers.lua` (one table of what the player can lay: width, grade, limits, cost 0),
`roadgeom.lua` (a smooth curve through control points and the ribbon along it), `cmd_roads.lua`
(synced: re-validates every client message, lays and removes, saves only the tier and control
points, claims the squares on the building mask as `road N`, `Afresh`), `gui_roads.lua` (the
mouse tool: green or red preview with a reason, Backspace, Enter or right-click, Escape ends it),
`gfx_roads.lua` (drawn as short decals along the curve, redrawn after a load), and the panel
`gui_road_tool.lua/.rml` (bottom right, not the build menu; the tool reports its mode to it).
Decals stay for now: the art thread's view is that they keep sharp close up and removal just
hides them, and painting into the map texture is only worth a look if many roads slow the game.

FLOZi's decisions for roads, which probably carry over: the tool is separate from the builders
and the yard; laying is instant; the line is a smooth curve through control points; it is free
for now (money comes in Phase 9); it is refused over buildings, sites, fields, pits, steep
ground (over 25 degrees) and water (a canal wants the opposite of the last one: decide it);
overlapping lines merge and removal takes the whole piece away; fields, furrows and pit holes
are kept off roads, and roads may cross coppice and pit zones.

## Open questions to settle with FLOZi first

1. What is a canal in this engine? A channel dug into the height map (so water and boats
   follow), a typemap for a ship move class, or a Lua construct that boats follow with `MoveCtrl`
   (as trains do)? Each has different save, heal and pathfinder costs. Spike first, as the roads
   did, then decide.
2. Do boats and trains use the pathfinder, or follow a Lua-owned graph? (Roads ended by working
   with the pathfinder; a graph is only needed where that fails.)
3. What moves along them: goods in bulk between warehouses, wharves and stations, and how do
   folk load and unload (porters, as the builder's yard has)?
4. Locks, bridges, aqueducts, points and junctions: what the tool lets the player place, and
   what each does to the land around it.
5. How they cross roads, and whether the mask claim (`"canal N"`, `"rail N"`) keeps ordinary
   buildings off, as roads do.
6. The roadmap's order is canals and boats, then rail: confirm it.

## First steps I would take

1. Read this, the roadmap, `game_trains.lua` and the boat and aqueduct unitdefs; ask FLOZi the
   questions above that the code does not answer.
2. Write a spike (a dev gadget like `spike_roads.lua`, not the tool) for the canal choice and
   give FLOZi exact in-engine commands; record the results in the roadmap.
3. Only then design the tool on the road tool's pattern, each change one commit.
