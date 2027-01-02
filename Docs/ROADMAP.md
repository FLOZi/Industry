# Roadmap

Proposed task order. Each phase should leave something playable. Written 24 Dec 2026, after
the stable-ID / state-table refactor; reorder freely.

## Where things stand

Playable: the builder's yard, fields (gate and posts), a windmill, bakehouse, warehouse, cottage
and terrace, and folk who fetch, build, produce, eat and get hungry. A HUD (info panel, build
menu, goods totals) and save/load work in the engine. Phases 0-7 are done (a few of Phase 7's items are still being ticked off in "To confirm in the engine").

Placeholder art: the warehouse uses `test.s3o`; the terrace has an
untextured model; their build pictures are name-text images. See `Docs/ART.md`.

Not yet in the repo: features (trees), sounds, bitmaps and icons. Testing uses an existing
map picked from outside the repo.

## Threads (31 Dec 2026)

Several Claude threads work in this repo at once. Add only your own files' hunks to a commit.
- Roads: `roadgrades.lua`, `roadpaint.lua`, `world_roads.lua`, `spike_roads.lua`, road width and the shoulder, Phase 8, and the player's road tool (`roadtiers.lua`, `roadgeom.lua`, `cmd_roads.lua`, `gui_roads.lua`, `gfx_roads.lua`).
- Fields: `production_fields.lua`, `Units/Fields.lua`, `gui_fields.lua`, `fieldplan.lua`, milestones, `api_building_mask.lua`, clay pits and the brickworks.
- Art: models, yardmaps, textures, `Docs/ART.md`. A jam caused by a building's yardmap is theirs.
- Bugfix: jams that are not yardmap or road, the start layout and allocation, delivery goals, and the engine-side state lost when an engine save is loaded (Phase 5's survey). Brief: `Docs/BUGFIX_THREAD.md`.
- Canals and rail (from 2 Jan 2027; boats, the aqueduct, `game_trains.lua`, whatever canal and rail tools they need). Brief: `Docs/CANALS_RAIL_THREAD.md`. The roads thread is finished as of the same day.

## To confirm in the engine

Nothing counts as verified until it has been seen in the engine; the tests use a stub. Tick a
box when you have seen it work, and add a line when something new is built. Not worrying about
loading saves from older versions for now.

Jams ("got nowhere") and slow deliveries, 31 Dec (read from three infologs; none of it seen in the engine yet):
- [x] (2 Jan: 71495 frames of a new town, and no `got nowhere`) The east cottage stood on a 22-34 degree hillside (folk climb 17), so its folk could never leave: `game_setup.lua` now
      moves a cottage to the nearest level spot, and says so (`[industry] start: ...`). Look for the move, and for no jam at (9636, 1794).
- [x] (2 Jan: 71495 frames of a new town, and no `got nowhere`) The mill's jam at (8973, 1811) explained (31 Dec, from the map's heights; the engine's own slopes there, s28 with s39 and s49 beyond, are
      not the map's 11): HYPOTHESIS, not confirmed: a building that is not `levelGround = false` flattens the ground under its footprint and
      leaves a bank round it. The mill (128 x 144) was meant for a 10 degree hillside (33 elmos of height under it). `game_setup.lua` now puts
      the mill, the bakehouse and the cottages where the ground under them varies by 6 elmos or less (on Moro: mill (9040, 1784) -> (9136, 1944),
      bakehouse (9392, 1660) -> (9208, 1768), first cottage (9232, 1656) -> (9312, 1944); the field, gate (8920, 1800), and the other two cottages stay).
      Look for the `[industry] start: the mill meant for ...` lines and for `start check: mill / bakehouse` (ground varies by <= 6, four walkable sides),
      and for no jam at (8973, 1811) or by the first cottage (9195-9215, 1696-1724, which was probably the same thing).
      And `cmd_deliver.lua`: a target whose middle folk cannot stand on is gone to at a spot 12 elmos off its edge (radius 5): a stuck report should no longer say goalRadius 37 with the goal inside a footprint.
      A building the player places on a slope is not covered: it is flattened too (same hypothesis), with banks round it.
- [x] (2 Jan: 71495 frames of a new town, and no `got nowhere`) Never explained, and not seen since the cottage was moved: folk by the first cottage (9195-9215, 1696-1724). Their
      `[industry]   stuck:` lines (ground, features, buildings, move data, path) say what is there; `start check:` lines say whether each cottage's folk can walk to the yard.
- [x] (2 Jan) A long, narrow building (the woodmans shelter, 128 x 64, f=21875) was gone to at a square ring of its longer side: the goal (8732, 2356) was 44 off its
      short side, and the unit that stood on it (5 off) was 20.2 from the square arrival test (limit 20), so it "got nowhere". HYPOTHESIS from the code and log numbers:
      `cmd_deliver.lua` now rings the real rectangle (12 off) and counts standing on the edge goal as arrived. Look for no `got nowhere` at a building's edge, and a `stuck:` goal ~12 off.
- "slow delivery" counted as slow any trip over 2400 frames; the starving walk at 0.7 (12.6 of 18 elmos a second), so long hauls qualified. It now only reports folk who were not walking.

Worker allocation (Phase 7; the buttons crashed on first try, fixed in `fb17a10`):
- [x] [ - ], [ + ] and Fill now in the info panel work, and the number shown updates
- [x] A higher priority fills first; 0 shows "off": the building takes no new workers and its
      idle ones are let go (they go to other buildings that are hiring). `ind_spawn` staffs what it
      spawns with up to 2 new workers of its own, which a newcomer does not
- [x] Fill now takes a jobless person first, then an idle worker from a lower-priority
      building, never a housekeeper
- [x] The priority survives a save and a load
- [x] Raising a building's priority also rebalances the existing workforce: with no one jobless,
      a building with places empty draws idle workers (two per building every 3 seconds) from
      buildings of lower priority, without having to switch them off. Not a worker in the
      middle of a job, nor the porter; nothing moves between equal priorities
- [x] The census's "Jobless" and Fill now agree: the census counts only homed folk with no workplace
      and no errand (the homeless are shown apart), and when the rest are out on a housekeeping
      errand Fill now says so

New folk:
- [x] Finishing a cottage brings nobody: the folk who live in it are the starting town's and then
      newcomers who walk in from the mile marker (`settlement_arrivals.lua`) and take a free bed.
      `ind_spawn cottage` still places one with its residents (a dev shortcut)

Builder's yard walls, WHEN THE ENGINE IS UPDATED (folk walk through its fence until then: a yardmap makes a builder a factory in 2026.09.02, and
`isFactory = false`, which is set, is only read by later engines). Set `ENGINE_READS_ISFACTORY` to true in `Units/Logistical.lua`, and then:
- [ ] The infolog says nothing of the yard's yardmap or of `isFactory`
- [ ] Placing buildings from the yard works as before (the ghost, the queue, a site's parts): it is not a factory
- [ ] Folk go round the fence and the shed, in and out by the gateway, and nobody is stuck at a wall; the porter's hand cart too
- [ ] The same for a second yard that is built, and after a save and load

Builder's yard crew:
- [x] How many work one site at once is the site's own (`Building:BuilderLimit()`): from its footprint,
      ceil(sqrt(squares)) from 1 (a field post) to 9 (a big site, all but the porter): a cottage five, a
      windmill nine; `customParams.maxBuilders` in a unitdef overrides it. With ten workers and one
      big site, nine (not the porter) fetch and build at once. If they crowd it, set its `maxBuilders`.
      `ind_sites` shows "carriers n/limit"
- [ ] Temporary porters: with the porter out on a trip and the yard under half of a goods it wants
      (and a source for it), an idle worker is borrowed for one trip (at most two at once, one a goods):
      the yard's own idle folk when no site is waiting, then idle folk of a building of lower
      priority than the yard. Never a housekeeper (a kind of porter of the home's food only). They
      go home after, the porter stays the porter, and the rebalancing does not take them mid-trip.
      (Hard to test: left as it is to see in play. The user's intent is wider: any worker, in any
      building, who is doing nothing should fetch what the yard lacks; e.g. with no site building,
      most of the yard's ten fill it with bricks and timber when there are any.)
- [x] Selecting a person shows "Occupation: works at <building> / housekeeper at <home> / jobless" and
      "Residence: lives at <home> / homeless", and updates when they are hired, let go or rehoused
- [ ] Housekeeping: with the housekeeper out, a jobless resident fetches the home's bread (one
      errand at a time) and is jobless again after; the labour pool does not hire them mid-errand

Building sites (`gfx_sites.lua`):
- [x] A white outline of the footprint as soon as a building is placed, at all four facings, on a slope
      too, and it does not flicker. Is it too strong next to a field's faint one? (`GroundLine.WHITE`)
- [x] A peg at three corners and a ranging rod with a flag at the fourth (the front left, seen from the south),
      lit, until the first delivery. Is the rod too thin from far off? (`Tools/art/sitemarks/build.py`)
- [x] The rod's flag waves, more towards its free end, and light moves on it; seen from both sides. It flies
      downwind (the way chimney smoke drifts) and turns slowly when the wind changes, without a jump. Two sites'
      flags do not keep step. It stops when paused. No "does not move" line in the infolog. Too lively, or
      not enough? (`STRONG_WIND`, `SLOW_WAVES` and `FAST_WAVES` in `gfx_sites.lua`)
- [x] What folk carry looks as it did: its drawing has moved to `LuaRules/Includes/shapes.lua`
- [x] The ground plate is there, all of it, at the first delivery (cottage, bakehouse, windmill), and the
      outline goes at the first hammering. With no plate (terrace, warehouse) it stays until it is finished
- [x] Nothing jumps when the building is finished and the engine's own plate takes over
- [x] After a load, sites look as they did. For some 10 seconds a plate's soft edges may be a little stronger
- [x] Removing or destroying a site leaves nothing behind

The timber yard's models, and folk at their stations:
- [x] The shelter and saw pit go up in four stages, stand right at all four facings, and have their ground
- [x] Logs and timber appear and go with the stock (and still do at the builder's yard, whose script changed)
- [x] Two sawyers: one on the baulk, one in the pit up to the chest, facing each other, hands on the saw and in
      time with it. (The pit has a third worker, who does the fetching and carrying, so that both are at the
      saw nearly all the time.) With one of them away, the other is on top
- [x] Called away, they step out beside the pit and walk off at once: not stuck, not sliding, not walking on the spot
- [x] Removing the pit with both in it leaves both alive and on the ground
- [x] Save and load while they saw: they come back beside it, and go in again

The windmill is pushed round into the wind by one of its folk:
- [x] When the wind changes (looked at every 15 s; a change of less than 5 degrees in the mill is let be), one of the two walks to
      the end of the tail and pushes it round, hands on the pole, facing the way it goes. The mill does not move before
      they are there. Look at it both ways round, and with the mill at all four facings
- [x] Their feet do not slide, sink or float (it is level under the tail; on a steep slope look at the very ends of the arc),
      and the legs stop with the tail. Too fast or too slow? (`TURN_SPEED` in `Scripts/Post_Mill.lua`: both go by it)
- [x] Done, they are let go where they stand and walk back to the mill: not stuck, not jumping, no steps on the spot
- [x] The other goes on working, and the sails turn as before. With both out fetching, or none, the mill waits
- [x] Nobody gets stuck on the way to the tail or behind the steps
- [x] Removing the mill in the middle of a push leaves them alive and on the ground
- [x] Save and load in the middle of a push: they are beside the tail and go on with it. Other mills are turned at once
- [x] The saw pit is as it was

The game's own trees:
- [x] At the start every tree on the map is one of ours (the infolog says how many were replaced), leaves cut out, not black or
      square, and they sway. None of the map's are left, and no bushes or rocks have gone
- [x] The mixture looks right: oak and birch mostly, alder by water, pine in patches if the map has conifers. (Change `MIX` in
      `LuaRules/Includes/trees.lua`)
- [x] It runs as fast as before with the whole map in view: ours are some 550 to 800 triangles full grown. (Fine
      on Moro River, its 1700 pines replaced as well)
- [x] In a coppice: a felled trunk while logs are fetched, a sapling by the stump, then two older stages, then full
      grown. It does not change shade or jump about on the way (`/luarules ind_trees grow` hurries them)
- [x] After loading our own save, an engine save, and one from before this, the trees are ours and as they were
- [x] Folk walk between them without being caught

Composite sites (Phase 7). The windmill's only part, the Waterwheel, is disabled (not returned by
`Units/Production.lua`) while the user is satisfied with composites; anything below that needs a part
in the game waits for one to be enabled (add it back to the return table):
- [x] Rotating a part with the usual keys, with a part that is not square (both test parts are
      square), in the rules and in the preview outline
- [x] Two anchors: a part belongs to the one chosen, and `max` counts per anchor (seen with
      two fields on the piece system; not yet seen with two mills)
- [x] Shift places several in a row; right click or Esc puts the part away and the anchor is
      selected again
- [x] The message when there is no builder's yard, and the nearest of two yards builds the part
- [x] Losing the anchor: destroy the mill; its parts stay but go idle ("idle: its Windmill is
      gone"); a save and load keeps a part's mill
- [x] Water: our depth reading against the engine's near the edges of a stream
- [x] Dev-spawned parts (`Spring.CreateUnit`) are not checked for water or the mask: expected,
      not a bug; see whether it matters

Loading:
- [x] After loading an engine save the builder's yard (and every building) shows its goods and
      info again and is not dimmed (the widget asks again, `indresync`; finished units the engine
      returns as building sites are completed). Seen 29 Dec. Still to look at: the town name, the
      census and fields after a load
- [x] After the panel's engine load you are the player, not a spectator (the load script names
      the local player, `MyPlayerName`). Seen 29 Dec
- [x] `ind_spawn` of a second yard: it has no goods (`ind_give` goes to the first yard), as expected

Cottages with options (`building_looks.lua`, `Scripts/Options.lua`):
- [x] A new town's cottages differ: doors, porches, chimneys, copings, water butts, benches. No holes in a roof without a middle stack
- [x] One being built gains them with its stages: porch walls with the walls, its roof and the copings with the roof, the rest last
- [x] After a save and a load each looks as it did
- [x] The firewood by the wall goes up and down with the stock, and smoke comes only from pots that are there
- [x] The preview when placing one shows every option at once: fine
- [x] Cottages are one square deeper (6 x 4). About one in three has a lean-to along the back; it goes up with the rest, can be clicked on,
      (folk walked through every home: see below). The placement preview shows the lean-to and porch, whichever comes
- [x] The new town's three cottages still have room round them
- [x] Weavers' cottages (`weavers_cottages`): in the yard's build menu, with a picture; 33 bricks and 22 timber, ten residents. Five stages:
      ground floor, upper floor, gables and timbers, slates, and the rest
- [x] Three of its pots smoke, one on each stack, while there is a fire. It burns two bundles while a cottage burns one (`fires`)
- [x] One housekeeper keeps ten folk in bread and firewood: HYPOTHESIS. If not, let a home have more housekeepers
- [x] No Lua or shader errors in the infolog (31 Dec), and cottages with a lean-to look right
- [x] Units, trees and shadows all look as they did before the shader was changed
- [x] Cottages and the bakehouse lean, sag and vary in colour a little, and are the same after a load. Shadows go with them. Too much or
      too little? (`stonebuilding` in `LuaRules/Configs/cus_defs.lua`)
- [x] One being built does not jump or change colour as it goes up, or when it is finished
- [x] Stage 2 has chimney breasts under the stacks, tops to the gables and the roof's timbers
- [x] The cottage is clicked on by a box round it, a little larger than itself, and so are the other buildings with a box
- [x] Homes are solid (their yardmaps were open ground), and folk go round them, fetch and deliver as before
- [x] Nobody is stuck at a wall: seen once at the weavers' cottages. The pathfinder looks at every second square, so it saw no wall where one
      was a single square thick. They are two thick now. In an infolog: `got nowhere`, and the `stuck:` lines after it
- [x] Folk walk over a site until work on its walls begins, and nobody is caught in one when it does (`Building.SetSolid`, `ClearWalls`). Nothing
      else can be placed on a site meanwhile
- [x] Buildings differ enough in shape and colour (`stonebuilding`: 2.3 and 0.14)
- [x] Weavers' cottages have options: door colours, porch, right-hand stack, copings, hoods, water butt, bench. None floats, or is missing
      as they go up; no hole in the roof without that stack, and no smoke where it would be; the same after a load
- [x] Their firewood is seen at the back, a faggot for each bundle, up to 16
- [x] The coppice marker's build picture reads well

Newcomers and the town:
- [x] Newcomers on a map other than Moro River arrive at the nearest map edge to the team start
- [x] The census's "Jobs filled" and "Jobs empty" are every place in town between them: the yard, housekeepers
      and buildings that are switched off count in both. (What draws newcomers is as it was: not those.)

Confirmed on 29 Dec 2026: folk at work with their tools, stock in the hover tooltip, Phase 6 (starting town and newcomers), the census panel, the town
name and its prompt, composite sites (placing from the mill's menu through the yard, the
`within` and `max` rules, the reserved strip round the mill, the field refusal, the strip after a
load, `touches`, the waterwheel in water and the reasons), overwriting saves, and loading an
engine save from the panel.

Fields and coppices (the fields thread's list):
- [ ] The starting town has a laithe house (the weavers' cottages' model for now) between the field's gate and the bakehouse, with four of the 12 folk; the hillside
      there is made level for it: it looks natural enough, folk come and go by the front, and after a load in a new session it is the same
- [ ] A gate is not in the yard's menu but in the laithe house's: four fields at most, within 40 squares. The gate's menu has the posts, as before
- [ ] The farm's panel has its residents, "workers on the farm n/m", the priority, and Fill now, which finds someone for its fields. Places: 5, and 2 more
      for each further field. A field has on/off and Fill now
- [ ] With two fields, everyone goes to the one that is ripe (8 at most in one), and then to the next; one person can keep two going
- [ ] A new laithe house can be built by the yard, and gets its people like any home
- [ ] Several areas: with a coppice marked out, a marker chosen from the shelter begins another (up to 3; a brick press and a quarry 2 each);
      with shift held, all those placed go to the same one
- [ ] A marker has a menu of its own, with a marker in it: that adds a corner to its own area, and the preview shows that outline
- [ ] The shelter's folk fell and plant in all its coppices; a press's folk dig in both pits, a couple of holes in each from the start
- [ ] Removing a second area's markers gives up that one only; after a quick and an engine load all are there, outlines too
- [x] Moro River's stone is west of the road now (x 8024-8488, z 2536-2912): a quarry at about (7925, 2645) stands just outside it, and
      the old place is free for a woodman's shelter; to check: the holes are deep enough there (`ind_dig 80` says what limits them)
- [x] Hiring by the site: an anchor has `Site priority`, and "on the whole site n/m"; its parts have none; each place to work on a site
      has `Work here [ on ]` and Fill now. A building by itself (bakehouse, windmill, field) is as it was
- [x] At a brickworks with a clamp: somebody goes to the clamp when there are dried bricks or a kiln to fill, and back to digging
      while it burns; nobody walks to and fro for nothing, or stands idle while another part is short
- [x] The same at a woodman's shelter with a saw pit
- [x] Switching the clamp off sends its folk to the press, or lets them go if that is full; Fill now brings someone from the press, who stays a minute
- [x] A site's folk are where they were after a quick and an engine load, and its priority and switches too
- [ ] Someone sent to the clamp by Fill now is still there after a quick load, for what is left of the minute (they went back at once)
- [x] After an engine load: the outline of a coppice, pit or quarry is seen when its building is selected, and the preview works as a marker or a post is placed
- [x] A part (wood store, saw pit, clamp) can't be placed on a road: red, with the reason by the pointer
- [x] Sites, first step (nothing should look different): parts are still placed from their anchor, and work, for the quarry, the brickworks
      and the shelter; markers too; a lost anchor still leaves its parts idle
- [x] `/luarules ind_works` lists the sites with their parts; `ind_works <n> 10 clamp 4` widens the ring when a part of that site is placed,
      lets it have four clamps, and still holds after a quick load and an engine one
- [x] The top of the screen: goods, then the town's name in the middle, then the census, then the save panel, none over another
- [x] A new game starts with 100 stone, 100 timber and no bricks; the goods bar shows all three on one line; the yard has no piles of stone yet
- [x] The quarry: placing it shows the stone south-west of Moro River's town; marked out and dug as a clay pit is, with a picture of
      ledges; the stone goes to the yard, a block at a time, by folk who walk slowly with it
- [x] Cottages, weavers' cottages, bakehouse, windmill and saw pit are built of stone; terrace and kiln of brick. No warehouse in the menu
- [x] Bricks are moved four at a time (formed ones two), and sites are still finished to the last brick
- [x] Clay pits (a new one: holes there already keep their shape): brown, darker at the bottom, with a bank of spoil along the downhill
      side; the picture sits on the hole and the bank is where the picture has it; mostly deeper than before (`ind_dig 80`)
- [x] Folk still walk in and out of them on every side, over the bank too
- [x] A brick kiln can be built from the press's menu for 40 bricks and 6 timber; it is filled, lit, smokes and is emptied as the clamp is
- [x] Placing a brick press shows the clay, a ring for its markers' reach, and says whether there is clay in it
- [x] The clay pit: marked out like a coppice (outline seen with the press or a marker selected); nothing else can be built on it
- [x] Folk dig in several places; the ground goes down smoothly (`ind_dig 20`, a few times, to hurry it), with bare clay in the
      bottom; they walk in and out of a full-grown hole, and nobody gets stuck at the edge
- [x] The frame rate as a hole grows, and folk elsewhere don't stop or wander as it does
- [x] Press, drying yard, clamp: formed bricks are taken to dry, dried ones to the clamp with firewood; it smokes for two
      minutes with nobody at it; the bricks go to the builder's yard or a warehouse
- [x] Folk fetch firewood for the clamp (they did not at first), and it is lit
- [x] Holes are up to twice as deep, or as deep as the water or the slope allows (`ind_dig 0` says which); folk still walk in and out
- [x] A save and a load (quick, and the engine's from the panel, which lost them at first): the holes are as they were; loading one from before digging fills them in
- [x] Coppices work as before (their markers share code with the clay pit's now)
- [x] The ground (`/cheat`, then `/luarules ind_ground`): on Moro River the deposits shown are in sensible places, with
      clay within reach of the town; the three kinds are readable, also where they overlap; the frame rate is as it was
- [x] `ind_ground draw clay`: left clicks go round it, a right click ends it and it stays; `undo`; `list` prints the file
- [x] A sapling sways and the stump beside it does not (it is a feature of its own now)
- [x] Trees: a bare stool and its shadow keep still; pointing at a tree names it ("Oak stool", "Felled oak"), a unit in front
      or behind comes first, fences have no name, and clicks still go through trees. The frame rate in thick woodland
- [x] A new town: the mill has 20 wheat, the bakehouse 20 flour, and each cottage 2 bread
- [x] Firewood: the shelter's panel has five steps from 0% to 100%, and the coppice changes to match as trees are cut
      (stools, shoots, poles); folk carry faggots; the shelter holds firewood as well as logs
- [x] Housekeepers fetch firewood as well as bread, from a shelter or a warehouse; a home's panel says how warm it is
- [x] The bakehouse has three places, uses firewood, and stops without any ("no fuel for the fire")
- [x] Balance: does the town's first wood last until a shelter is working? One shelter's 25% for the first town?
- ~~An old save: homes and the bakehouse have firewood when it is loaded~~ (FLOZi: ignore checks of older saves for now)
- [x] Log stack and drying shed are in the shelter's menu, one of each; the shelter's logs go to
      the stack once it is three quarters full, the pit's third worker takes timber to the shed, the pit fetches
      from the stack too, and the porter from the shed
- [x] They have their models: right at all four facings, with their ground. The stack has a log for each one in it, and
      the shed's boards rise with the timber. Empty, there are the stakes, and the bearers
- ~~Bricks and timber taken to a warehouse that the yard built are added to its stock~~ (dropped)

Road speed spike (Phase 8; `spike_roads.lua`, `roadpaint.lua`; not yet run in the engine). With /cheat, in this order,
and paste the chat/infolog lines back:
- [x] (RETIRED 2 Jan 2027: the later engine runs on 30-31 Dec and 1-2 Jan answered what it asked) `/luarules ind_road_probe`: (1) the typemap's cell size: CONFIRMED 16 elmos on Moro (startup log 30 Dec: "typemap cell taken as 16 elmos"), roads are 16-elmo cells, so a narrow road is one cell wide at best; ("cell along x/z": a run of 8 = 8 elmos); (2) the map's
      own types ("N types differ from type 0": do any have speeds other than 1?); (3) the folk movedef's
      speedModClass (the repo gives `folk` none; the probe prints `moveDef.*` and `Game.speedModClasses`); and the raw
      return order of GetGroundInfo / GetTerrainTypeData, and that types 200 and 201 read 1.5 and 2.5
- [x] `/luarules ind_road_race` (or with `x1 z1 x2 z2`): (4) does a painted strip change walking speed? YES, run on Moro
      30 Dec: strip 873 frames vs 1312 off it, ratio 0.67 = 1/1.5, peak 0.90 vs 0.60 (maxSpeed 18); type 200 works
- [x] `ind_road_midwalk` (and `... across`): (5) REACTED, run on Moro 30 Dec after the cell fix. Strip down at 40% of the
      walk (547 frames at the unpainted 0.60/frame, so the line was clean): the test folk then walked at 0.90 and arrived
      at 1090 vs 1312 for the control (0.4 x 1312 + 0.6 x 875 = 1050, near enough); across a 60-elmo strip: peak 0.90 and
      1295 vs 1312. Speed on newly painted squares changes at once for a folk already on its way; side deviation 2 elmos,
      so it did not re-path (the strip lay on its line). NOT yet tested: does the pathfinder PREFER roads (a detour
      that is quicker on a road), which is what makes roads useful
- [x] (RETIRED 2 Jan 2027: the later engine runs on 30-31 Dec and 1-2 Jan answered what it asked) `/luarules ind_road_detour [ratio=1.25] [x z | x1 z1 x2 z2]`: (7) does the pathfinder PREFER faster ground? One folk
      is ordered A -> B over a dog-leg road A-C-B (ratio x as long as AB, type 200, 32 wide), then again over bare ground.
      Run it as is (1.25: the road is quicker, 0.83 of straight) and with `ratio=1.6` (slower: straight is right). Paste back
      the "detour over / with road / control / expected / detour verdict" lines. Read: FOLLOWED THE ROAD = it came within 40
      of C, folk are drawn to roads; WENT STRAIGHT = roads only speed walking, we must route folk by waypoints; PARTLY = it
      cut the corner (max drift towards C is given as % of the offset). Compare arrival frames with the "expected" times
      30 Dec result: WENT STRAIGHT at 1.25 and 1.6. Suspect: HAPFS's heuristic uses the map's max terrain speed, taken once
      from the typemap as loaded, so a road painted later is over-rated. `spike_roads` now paints one far corner square
      at type 201 at Initialize (the "heuristic anchor"; `ind_road_anchor on|off`, modoption `road_anchor=0` for off).
      Matrix, each line prints pathfinder + anchor state: (a) `ind_road_detour` (anchor ON); (b) `ind_road_anchor off`,
      `ind_road_detour`; (c) `ind_road_anchor on`, `ind_road_detour fast` (0.5 L vs L); (d) repeat all with mod option
      `qtpfs=1`. ON follows and OFF goes straight => the max-speed heuristic was the cause: keep the anchor in the real
      roads gadget and keep road speeds <= 2.5. Neither follows => the pathfinder does not draw folk to roads at this
      gain: route folk along roads ourselves with waypoints. Check the anchor's cell is passable ("anchor painted at")
      RESULT, HAPFS, Moro, 31 Dec: the anchor does NOT help (anchor ON and OFF identical: 983 vs 1037 frames, same drift as
      the control; ratio 1.6 straight too): the path manager was finalised at 14.2 s of the log, the gadget painted the
      anchor at 15.2 s, so the max speed was already fixed. `detour fast` (2.5): PARTLY, 767 vs 1037 frames, drift 73% of the
      offset vs 46% control, came within 76 elmos of C: the pathfinder does react to a big advantage, only biased.
      Next: keep every speed <= the map's own maximum (1.0) by scaling ground DOWN (x0.667) and the folk up (x1.5)']
      QTPFS (set in modrules.lua; the log's "HAPFS" label is wrong there): 1.25 and 1.6 straight too (949 vs 967,
      983 vs 998 frames, drift ~0), anchor irrelevant; `fast` road run 942 frames = bare-ground speed, i.e. straight, the
      control run was cut off. CAVEAT, all runs above: the folk were spawned and ordered on the frame the road was
      painted, before either pathfinder had seen the change, so NO verdict so far is valid. Fixed: the detour now waits
      450 frames after painting and after removing the road before spawning. REDO the whole matrix (HAPFS and QTPFS).
      REDONE on QTPFS with the 450-frame settle, 31 Dec: ratio 1.25 (road 1.5) 948 vs 967 frames, drift 0; ratio 1.6 954 vs 975,
      drift 0; ratio 1.25 FAST (2.5) 941 vs 967, drift 0. All WENT STRAIGHT, where a followed fast road would take ~500
      frames: QTPFS does not route over the road even at 2.5x. (HAPFS with the settle is still to run, but its earlier
      unsettled `fast` run was only a partial pull.) HAPFS with the settle (31 Dec, real HAPFS log): `fast` 766 vs 1037 frames, drift 73% vs 46%, PARTLY, same as unsettled.
      RESULT norm, real HAPFS, 31 Dec: FOLLOWED THE ROAD, both road 1.5 (ground 0.667, road 1.0) and `fast` 2.5 (ground 0.4,
      road 1.0): drift 92% of the offset, within 18 elmos of the corner, max 22 from the dog-leg; the same run without norm
      went straight (46% = control). So the cause WAS the max-speed heuristic: keep every type speed <= the map's initial
      max (1.0) and HAPFS routes over roads. NO road graph needed for roads. Caveat: arrival times (1348 vs 1553; 1595 vs
      2582) are ~1/ground-speed of the bare times, i.e. the test folk speed boost (SetGroundMoveTypeData maxSpeed) did NOT
      take effect; irrelevant to the verdict, but in the real thing scale the folk's unitdef speed instead. Cottage
      relocation (`start:` line) and the three `start check:` lines all fine in the same run.
      QTPFS with norm (31 Dec, `using QTPFS`): WENT STRAIGHT at 1.5 and at 2.5, drift 0%, so QTPFS does not route over roads even
      when normalised. Stay on HAPFS (modrules pathFinderSystem 0, no qtpfs mod option). Same run: no "got nowhere" at all.
      BUILT 31 Dec (code and stub tests only; NOT yet run in the engine): `world_roads.lua` owns GG.Roads and, at Initialize,
      divides every one of the map's 256 terrain types by 2.5 (ground 1.0 -> 0.4, type 200 = 0.6, type 201 = 1.0; one table,
      `roadgrades.lua`), and the folk's maxVelocity is x2.5 (0.6 -> 1.5 elmos/frame) in `BaseClasses/Units/Folk.lua`; log lines `[industry] roads: ...`.
      `spike_roads.lua` is now only the harness (`norm` is ignored there: the world is already normalised; the anchor is off by default).
      TO CONFIRM IN THE ENGINE: (a) `[industry] roads: normalised:` in the infolog, no WARNING lines; (b) folk walk speed on bare ground
      unchanged: a 600-elmo walk still ~1037 frames (`ind_road_detour` control line); (c) `ind_road_detour` WITHOUT norm now says FOLLOWED THE ROAD
      CONFIRMED IN THE ENGINE 31 Dec (user log): (a) normalised line present, no WARNING, Moro's 256 types were all 1.0 before scaling; (b) bare control 1045 frames (was ~1037);
      (c) `ind_road_detour` and `fast` without norm: FOLLOWED THE ROAD, drift 92%/91%, within 20 elmos of the corner; (d) hunger 3 shows max speed 31.5 of 45.0 (0.7, unchanged).
      Road gain is smaller than the ratio: with road 923 frames (1.13x vs bare, ideal 1.2x) at 1.5, 681 frames (1.53x, ideal 2x) at 2.5. Cause unknown (footprint straddling a 32-wide road? corner?): try a wider road in the spike.
      BUILT 31 Dec (stub tests only, NOT run in the engine) to find why: `ind_road_detour` takes `width=N` (road width, default 32), `fp=N` (test folk `folk_test_fpN`, Units/SpikeFolk.lua, N=1..3; footprint 1 IS the real folk's, so fp=1 is a control and only BIGGER ones exist: no smaller footprint, no per-unit setter) and `straight` (road along AB, ideal = the full ratio). Verdict lines add `gain Gx of ideal Ix` and `road coverage: x% fully on / y% straddling / z% off`.
      RUN (each prints a "gain" and a "road coverage" line; paste them back): `ind_road_detour fast` (baseline, 681 frames before), `... fast width=48`, `... fast width=64`, `... fast fp=1`, `... fast fp=2`, `... fast straight`, `... fast straight width=64`, `ind_road_detour straight` (1.5: ideal 667 frames), `ind_road_detour fp=2`.
      READ: gain improves with width (or fp=1/2 differ from default) and coverage shows much "straddling" => H1, footprint over the road's edge: build roads wider. straight reaches ~100% of ideal but the dog-leg does not => H2 corners (turn rate, braking at C). straight also short of ideal with coverage ~100% fully on => H4 (acceleration, or the engine's speed mod is not a plain multiplier); short with much "off"/"straddling" => H3 wobble.
      Compare also bare control frames (should stay ~1045) and "mean speed along the road ... of the nominal" (1.0 = full speed).
      Start layout confirmed: mill (9136,1944), bakehouse (9208,1768), first cottage (9312,1944) logged, ground under them varies by 0.0 (they level their footprint), no stuck at the old mill bank.
      ROAD WIDTH RESULT 31 Dec (engine, 2.5x grade, dog-leg, real folk): width 32 = 681 frames (gain 1.53x of ideal 2.00, folk centre on the road 63% of samples),
      48 = 559 (1.87x, centre 92%), 64 = 522 (2.00x of 2.00, centre 100%). Footprint made NO difference: folk_test_fp1 and fp2 both 681 at width 32, so speed is read from the cell under the
      unit's CENTRE, not its footprint (H1 refuted). The shortfall is the centre spending time off a narrow band (mean speed = share on road x 2.5 + rest x 1.0 fits: 0.63*2.5+0.37 = 1.95 vs 1.92 measured).
      Straight road, no dog-leg: 32 wide 633 frames (1.65x of 2.50, centre 47%), 64 wide 553 (1.89x, centre 62%); 1.5 grade straight 32: 797 (1.31x of 1.50). So even 64 does not keep the centre
      on a long straight diagonal road (drift up to 36 elmos from AB): cause unknown (estimator block 32 elmos? diagonal cell painting?). DESIGN RULE (user, 31 Dec): never a speed-up that is not visually represented, so the painted band must equal the visible road width. Tiers: footpath/dirt track 32 wide at the 1.5x grade (loss of gain accepted: 1.31x of 1.50 straight, 1.13x of 1.20 dog-leg), cobbles/scoria/real roads 64 or wider at 2.5x. Painted width is to live next to the speed in roadgrades.lua. TO RUN: `ind_road_detour fast straight width=96`, `... width=128` (does wider keep helping on a straight diagonal? 64 gave only 0.76 of ideal) and `ind_road_detour straight width=48` (1.5x grade).
      STRAIGHT-ROAD WIDTH RESULTS 31 Dec (fresh start, control 1045): 2.5x grade, gain of ideal 2.50: 32 wide 633 frames (1.65x, 0.66), 64 = 553 (1.89x, 0.76), 96 = 497 (2.10x, 0.84, centre on road 79%),
      128 = 573 (1.82x, 0.73, centre 59%): NOT monotonic, wider than 96 is worse. 1.5x grade: 32 = 797 (1.31x, 0.87), 48 = 729 (1.43x, 0.96 = all of the ideal, centre 82%). Max sideways drift from the AB line is about HALF the
      road width every time (20, 36, 48, 67 elmos at 32, 64, 96, 128; 28 at 48): on a uniform-speed band the pathfinder has no reason to stay central and bows to the C side. A dog-leg constrains it (64 wide = full 2.00x).
      CROSS-SECTION / CROWN (built 31 Dec, NOT verified in the engine): the core keeps the full grade, the outer `shoulderw` elmos (default 16 = one cell) of the band get a slower grade, so the pathfinder should prefer the centreline
      and folk wobble within about +-16 elmos instead of drifting to an edge; a worn verge is visually honest (the painted band still equals the visible road). Types: 202 = shoulder of the fast road, 1.8x bare ground -> engine speed 0.72;
      203 = shoulder of the track, 1.25x -> 0.50 (roadgrades.lua; normalised and healed like 200/201; a shoulder is always below its core so FASTEST stays 2.5 and no speed is above 1.0). Painting: cells whose centre is within shoulderw of the
      band's edge are shoulder, the rest core; a core never narrower than one cell, so shoulders only if width >= 2 x shoulderw + 16 (48 with the defaults), else all core (the reply says so). Where roads cross, a core beats a shoulder.
      Spike options: `shoulder` (default ratio) or `shoulder=R` (1 < R < the road's own ratio), `shoulderw=N` (8..48). The shoulder ratio is put back to its default after each run. Ideal in the verdict is still the CORE grade.
      TO RUN, each from a FRESH start (check the control is ~1045 frames), in this order: (1) `ind_road_detour fast straight width=96 shoulder` (baseline without: 0.84); (2) `... fast straight width=64 shoulder` (0.76);
      (3) `... fast straight width=128 shoulder` (0.73); (4) `... fast straight width=96 shoulder=1.4` (steeper crown); (5) `ind_road_detour fast width=96 shoulder` (dog-leg, must not get worse); (6) `ind_road_detour straight width=48 shoulder` (1.5x grade, 203 at 1.25x; baseline 0.96).
      HOW TO READ IT: the new `crown:` line gives the share of samples with the folk's centre on the core / shoulder / off, and max drift from AB. If realised/ideal rises and the max drift falls well below half the width, the crown works. If the folk still
      drift to an edge (centre mostly on the shoulder, drift about half the width), the pathfinder's coarse blocks (32 elmos) cannot resolve a 16-elmo shoulder: try `shoulderw=32` (needs width >= 80), and the crown should be 32 wide.
      CROWN RESULTS (31 Dec, SEEN IN THE ENGINE, fresh start, control 1045, no WARNING; shoulders 16 wide, 1.8x on the fast road unless stated; baseline = the same road with no shoulder):
      straight 2.5x: 64 wide = 481 frames, 2.17x, 0.87 (was 0.76), centre core 64% / shoulder 36%, max drift 20 (was 36); 96 = 457, 2.29x, 0.91 (was 0.84), core 74%, drift 36 (was 48);
      128 = 444, 2.35x, 0.94 (was 0.73), core 83%, drift 48 (was 67). So the crown works: max drift is now that of a road 32 narrower, the loss against the ideal is 6-13%, and 128 is no longer worse than 96.
      Dog-leg 2.5x, 96 wide: 522 frames, 2.00x of 2.00, 1.00, FOLLOWED THE ROAD, centre 100% on the core: no worse than before. The 96 straight run was done twice: 457 frames both times (deterministic).
      1.5x track, 48 wide, 203 at 1.25x: 745 frames, 1.40x, 0.94 (baseline 0.96 = 729): NO gain, marginally worse (the core is one cell, folk on the shoulder 62%). `shoulderw=32` at width 80 is identical (745,
      core is one cell again). So a crown does nothing for a track or footpath: leave them without one. Not run: `shoulder=1.4`. Not yet asked: does the visible road need a worn verge for the 16 elmos
      of slower ground (FLOZi's rule: no speed-up that is not shown)? Decision for FLOZi: real roads 64 wide with a 16 verge (0.87) or 96 (0.91); 128 (0.94) is eight folk wide.
      Open: try 96 on the straight run; spike-only test folk log `folk_looks.lua:75 attempt to index field '?'` (folk_test_fp* have no looks entry): harmless, fix if it bothers.
      (and `fast`); (d) hunger slowdown unchanged (`/luarules ind_dump` on a cottage, "max speed X of Y": 45.0 of 45.0 at hunger 0, 40.5 at hunger 1); (e) a slow-delivery report
      does not appear for ordinary walks. Untested: canals/rail (own types, same rule: add a grade). Decision pending: route folk along roads ourselves
      (own road graph + waypoints) only if (c) fails.
- [x] (RETIRED 2 Jan 2027: the later engine runs on 30-31 Dec and 1-2 Jan answered what it asked) `/luarules ind_road_paint x1 z1 x2 z2 [width] [fast]`, then `/luarules ind_road_clear`: (6) the squares come back
      (probe again: "reads type ... again"), and with a road painted, `ind_save` then `ind_load` (and the engine's
      /save and a load) repaints it from the saved polylines (the engine does not keep typemap changes)
- [x] BUG 31 Dec (user's log, quick-save then reload): after the engine's own save is loaded folk walk 2.5x too fast and roads give nothing (`ind_road_detour` control 436 frames, was 1045; gain 1.00x of ideal 2.50x).
      CAUSE (hypothesis from the log: no `Loaded SYNCED gadget` and no `[industry] roads:` lines after the reload): terrain speeds and the typemap are engine state, back at the map's after the restart, while the synced Lua state (and the folk's x2.5 unit definition) came back without `Initialize`.
      FIX BUILT 31 Dec (stub tests only): `world_roads.lua` checks on the first frame and every 30 frames; if type 0 reads as the map's value it logs `[industry] roads: WARNING terrain speeds were lost (engine save loaded?): normalising again` (rate-limited, max 5 heals), normalises as at start and repaints the roads it holds (`healed: N road(s) ...`); lost grades or typemap alone are put back too.
      CONFIRMED IN THE ENGINE 1 Jan 2027 (FLOZi's log, `/save`, loaded from the panel): one WARNING 19 frames after the load, `healed: 1 road(s) and 27 painted squares`,
      then `ind_road_detour` control 1045 frames and 923 with the road, as from a fresh start. (The typemap itself is in the engine's save, by its source: only the speeds are lost.)
- [x] Folk have their names in the info panel after an engine save is loaded (1 Jan)
- [x] A building site whose ground plate shows when `/save` is used, removed after the load: the plate goes too. It stayed behind (FLOZi, 1 Jan: the save
      brings back Lua's decals, which nobody knows any more). `gfx_stray_decals.lua` now clears them all before any gadget makes its own, and logs
      `[decals] N old ground decals from the save cleared`. Confirmed 1 Jan (48 cleared)
- [x] Raise the yard's priority to 4 in a new town: the bakehouse, mill and field go down to one worker each, and no further, and bread is still made.
      (FLOZi saw the bakehouse at 0 of 3, 1 Jan, having "almost certainly" raised the yard: with room for ten, it drew everyone idle from the rest, and equals do not
      draw from each other, so nobody came back. DECIDED by FLOZi: a higher priority may not empty another building; it keeps its last worker unless it is switched off.
      `Donor` in `settlement.lua`, so Fill now keeps to it too. Stub-tested.) The log says who left where, and why (`... left bakehouse 22 (priority 3), which has 2 of 3
      now: taken on by ...`), and `ind_dump` gives the frame, the jobless, and each building's priority
      One baker alone makes 4 or 5 loaves a meal by the sum in Phase 6, and 12 folk want 12: raising the yard for long still means hunger, more slowly
      Confirmed 1 Jan: at yard 4 the log has bakehouse 1/3, mill 1/2, field 1/5
- [x] Among equals the emptiest is hired for first, by the share of its places filled (DECIDED by FLOZi, 1 Jan; the yard is still last): switch the bakehouse off, and on
      again at once, and it gets 2 of its 3 back. If it is off for long they have found other work, and equals still do not draw from each other. Confirmed 1 Jan (one came back at once; only idle hands are let go)
- [x] (confirmed 1 Jan) Place a cottage and press Ctrl+D on it: no ghost of it is left when the yard is selected (nor once one is finished). The engine was given the yard's order for a home as well
      as our making the site, and never acts on it, as the yard is kept at 1% built; now it is refused, as for every other building (`luaPlaced`)
- Bread at the start, from FLOZi's log of 1 Jan (nothing raised before f=9180): 3/3 bakers throughout, but not hunger 0. Loaves eaten or in a store, less the 6 at the start: 16 by
  f=4338, 22 by f=6077 and 40 by f=8883, where 12 folk want 12 every 2500 frames. All the flour had gone by f=8883, with no wheat cut yet (the harvest was on at f=10876). The same person goes
  short each time, as a home feeds its residents in the order they were made (`Home.Eat`): resident 16 was at hunger 3 with most at 0. And resident 6, a baker, had not
  moved from the cottage in any dump: an idle worker counts as working wherever they stand (`Producer.Work`). FLOZi decided all three, 1 Jan: below
- [x] (1 Jan, FLOZi's log: nobody above 1 in four dumps to f=12865) The hungriest in a home eat first (the most important of the three, FLOZi): when bread is short, `ind_dump` shows its residents within a level of each other, not one at 3
- [x] (1 Jan: all cut and 262 wheat in store by f=9348; but hunger not 0, see the next but one) The town's field starts with its crop sown and 20% grown (`TOWN.field.grown`): it is being cut by about f=500, and there is flour throughout. Hunger 0 over the first five meals?
- [x] (1 Jan, and nobody was let off) At a producer only those who are there count as working, and the rest are sent for (`AtWork`, `production_stations.lua`): at a new start the bakers and millers walk to work at once.
      No `can't get to ... counted as at work all the same` in the infolog: that is someone let off after seven tries that got them no nearer
- [x] (2 Jan) Nobody is sent for less than they can carry once the store is half full (`SupplyInputs`): bread meets 12 a meal, and hunger stays at 0. In the log of 1 Jan 48 loaves were
      baked by f=12865, 9.3 a meal, with the bakehouse at 18 of 20 flour and two of its three out: each loaf made room for one flour, and someone walked to the mill for it.
      By the sum in Phase 6 that is 9.3 a meal with loads of 1, and 13.6 with loads of 2
- [x] (2 Jan: 0 at f=8522, 12122, 15722 and 19322, at 13 loaves a meal, till the firewood was gone) Hunger stays at 0 for twelve, for ten minutes and more (`ind_dump 2m 4m 6m 8m 12m`). The next log of 1 Jan: 0 to f=13173, and two at 1 by f=16773. 15 loaves a meal while there
      was flour from the start, then 6 a meal with 250 wheat in the field: the mill was dry in two dumps of four, one of its two walking and the other waiting for him, for two wheat a
      trip. Now both go when it is dry (`SupplyInputs`), and a load is five wheat (`goods.lua`: weight 1, was 2). In a stub slowed down till it made 6 a meal like the
      engine: 8 to 9 with the first alone, 13 to 14 with both. The firewood at the start makes 100 loaves,
      which at that rate lasts ten and a half minutes: none left at f=19322, no loaf after that, and everybody hungry by f=26522 with the mill and the bakehouse full of flour.
      So a woodman's shelter has to be giving firewood by then (8 timber, and the trees that stand there can be felled at once)
- [x] (2 Jan) An engine save from before the game was given more pictures: the plates under finished buildings are right after a load, and the log says `N ground plates given their own picture
      again`. FLOZi saw dark ones with hard edges under the brickworks, 1 Jan. By the engine's source the save has where in the atlas a decal's picture was, and not which it was
- Lua error in FLOZi's old save, 1 Jan (`production_stations.lua:144`, UnitAttach given nil), when the press went to work again: hypothesis, a building in a save keeps the number of pieces its model had, and
      the press has one more since, so `presser`, the last, was missing. The gadget now puts up with that; a game saved with the older code will not
- [x] (2 Jan: no home short while there was bread to be had) Homes think of each other (DECIDED by FLOZi, 1 Jan): a housekeeper whose home has a loaf each for the next meal leaves the bread while any other home has not (`Home.LeavesIt`; firewood too)
- [x] (2 Jan) One worker alone at a clamp or kiln lights it. They stopped fetching firewood at the first bundle, and a clamp takes 6 (found and fixed in the stub).
      It was NOT what stopped FLOZi's brickworks; see the next
- [x] (2 Jan) A building whose store has no room for the next batch says so: "no room for more bricks till some are taken". FLOZi's stopped brickworks (save of
      1 Jan 2027, frame 945181): the clamp had its fuel and both workers, but 30 of 36 bricks, and a firing makes 18. Nobody took them: the yard keeps 100
      (`keeps`) and had 110, with no sites. So the drying yard and the press filled up behind it. Not the reload. DECIDED by FLOZi, 1 Jan: a surplus goes to a
      warehouse, when there is one again (not yet; till then the player can build another yard, which keeps 100 more)
- [x] (1 Jan) The panel says what the next batch takes: "Dried Bricks (10 of 20 needed)", "Firewood (0 of 6 needed)" though there is none, and "Firewood: 12 (6 needed)" once there
      is enough (asked for by FLOZi, 1 Jan; `Needs` in `gui_info_panel.lua`). And goods go by their names there and in the tooltip, not their keys ("driedbricks")
- [x] (1 Jan) `ind_dump 120 240 6m`: dumps in so many seconds or minutes of game time from now. `ind_dump stop` forgets them

Player road tool (1 Jan 2027; `cmd_roads.lua`, `gui_roads.lua`, `gfx_roads.lua`, `roadtiers.lua`, `roadgeom.lua`; stub-tested, and the 1 Jan 2027 log (FLOZi: fresh start, lay, refusals, remove seen; save and reload done) confirms what is ticked below). From a FRESH start (a reload after an engine quick-save
invalidates road speeds until the heal runs). The infolog should list `Loaded SYNCED gadget:` lines for "Road tool (synced half)" and `Loaded UNSYNCED gadget:` for "Road tool (unsynced half)" and "Roads: ground texture",
`[industry] roads: normalised:` with no WARNING, and no `[industry] road tool: cannot draw the preview`. Coordinates are those of the map; click open, level ground near the town.
- [x] The road panel (`gui_road_tool.lua/.rml`, bottom right). CONFIRMED by FLOZi 2 Jan: the ready line, the overlap, the buttons, the console commands moving the panel, Remove, and (by my reading of his numbered replies, he named only the console commands as missed) the clicks on the panel's own buttons adding no point. The labels "Footpath (1.5x)" / "Road (2.5x)" and Escape ending the tool: CONFIRMED by FLOZi 2 Jan (after he pulled). Infolog: `[industry] road panel: ready` (any other `road panel:` line is a failure: see its text). At 1680x978 it overlaps nothing: the top bar (goods, town name, census, save panel), the info panel and build menu at the bottom left, and the hint line at the bottom middle are all clear of it, and the build menu is unchanged (no road entry).
      Buttons "Footpath (1.5x)", "Road (2.5x)" (the speed-up over bare ground, read from `roadtiers.lua` and `roadgrades.lua`; the width is not shown, the player sees it as the band is placed), "Remove", "Off"; "Off" is lit at the start. Each of the three sets the mode: the button lights (gold text and border) and the bottom hint line appears, as for the console command; clicking the lit one turns the tool off (hint gone, "Off" lit).
      `/luarules ind_road_tool road` and `... off` typed in the console light and unlight the panel too. Escape ENDS the tool in any mode (FLOZi's decision, 2 Jan): the line is thrown away, the hint goes, "Off" lights; with no tool on Escape is the engine's.
      Remove from the panel: pointing at a road turns it orange and a click takes it away. With the tool on, a click on the map still adds a point, a click on the panel's own buttons adds NO point, and a click beside the panel reaches the map (nothing swallowed outside its rectangle).
- [x] `/cheat`, `/luarules ind_road_detour`: the control is still about 1045 frames bare (the road tool must not change speeds). Confirmed 1 Jan: control 1045 (log), gadgets loaded, `roads: normalised` with no WARNING.
- [x] (FLOZi confirmed 1 Jan; log: `laid #2 footpath, 5 control points, 1350 elmos long, 172 squares painted`) `/luarules ind_road_tool footpath`: a line "[industry] road tool: Footpath: click to add a point (0 so far) | ..." in the console, a hint line at the bottom of the screen. Left click three points about 150 elmos apart
      in a bend. The preview is a GREEN band, 2 squares (32 elmos) wide, curving smoothly through the points and the cursor; no verge. Backspace takes the last point back; Enter: infolog
      `[industry] road: laid #1 footpath, 3 control points, L elmos long, S squares painted`. The ground now shows a dirt band of the same width and curve (a footpath is trodden earth, a road pale broken stone with a verge of bare earth), and it stays when the tool is still on.
      Does it look like the preview (width, ends)? The drawn ends reach half a width past the last point, as the painter's do.
- [x] (FLOZi confirmed 1 Jan; log: `laid #3 road, 2 control points, 1547 elmos long, 608 squares painted`) `/luarules ind_road_tool road`: the preview is 96 wide (6 squares) with a lighter verge strip 16 each side; right-click lays it (`laid #2 road ...`). The ground shows a paler core over a greener verge.
      Curve through 4 or more points: smooth, no kinks, no gaps between pieces; a very tight bend is RED at once ("too tight for a road").
- [x] (FLOZi confirmed 1 Jan; the log has no `refused:` lines, as a red preview stops the click before the synced gadget; trees and the 17 v 25.5 slope question not settled) Refusals, each: the preview goes red, the reason is by the cursor, Enter logs `[industry] road: refused: <reason>` and prints it in the console, and NOTHING is painted: (a) through the mill or the yard ("N squares under a building or site (...)");
      (b) through the starting field ("N squares of a field, a dug clay hole or ground kept for a building site"; from 1 Jan evening a coppice's marked-out ground and a clay pit's zone are NOT refused any more: see ROADS, FIELDS AND LAND); (c) up a steep hillside ("too steep for folk (over 25 degrees)"): does the engine's own slope agree with
      the centre-of-square test (a road that is allowed and then folk will not climb it, or the reverse)?; (d) into water ("of water"); (e) off the edge of the map.
      Trees: a road through them is NOT refused; the log says `#N has T blocking features (trees) inside its band: not refused`. Do folk walk round the trees on it, and does a tree stand in the drawn road? (HYPOTHESIS: the pathfinder treats
      blocking features as blocked squares and goes round.)
- [x] (CONFIRMED by FLOZi 2 Jan) Speed: a folk walk along the laid road is quicker than beside it (the spike's numbers: road 1.8 to 2.5 x): `ind_road_detour` style, or just watch.
- [x] (log: `removed #2 footpath, 5 control points, 172 squares let go`, and `ind_road_list` showing `#3 road, 2 points, 1547 elmos, 608 squares`) `/luarules ind_road_tool remove`: pointing at a road turns it ORANGE (the whole road), a click removes all of it: infolog `[industry] road: removed #N road, K control points, S squares let go`, the decals are gone, a click on bare
      ground says `refused: no road there`. `/luarules ind_road_list` lists what is left.
- [x] (CONFIRMED by FLOZi 2 Jan) A junction: lay a footpath across a road, then remove the road: the footpath stays whole, and the squares where they crossed are footpath again. Lay the footpath FIRST and then the road: the road's core is 201 at the crossing
      (the painter's faster-core rule; `ind_road_probe` reads a square's type).
- [x] (CONFIRMED by FLOZi 2 Jan (his word, all of the checks (a) to (g))) ROADS KEEP BUILDINGS OFF (stub-tested only). Lay a road and a footpath. Infolog: `[industry] road: laid #N ..., S building-mask squares claimed`. (a) Try to place a cottage ON the road: the engine's preview is red, and a click gives `Can't build ... there: the ground is blocked` (not a road-specific text); a yard (`log_buildersyard`) order the same. Beside the band (a square clear of it) it is allowed.
      (b) A field: can the gate and corner posts be placed on the road (EXPECTED yes: posts have buildingMask 0)? What a field does over a road is now decided: see ROADS, FIELDS AND LAND below. A clay pit and a coppice: their markers too are allowed on a road.
      (c) Cross a road with a road, and lay a footpath along a road: allowed, no "of a field" refusal. Lay a road through a field: refused with "N squares of a field, a dug clay hole or ground kept for a building site" (through a coppice's ground or a clay pit's zone it is allowed now: see below). (d) Remove one of two crossing roads, try a cottage on the other's squares (refused) and on the removed one's own (allowed); remove the other, build on both.
      (e) Remove a road (`removed #N ..., building-mask claim released`), build a cottage on its freed squares: allowed. (f) `/save roads` (engine save), quit, load: roads drawn, and a cottage on a road is refused as before (the engine KEEPS masks: no `building mask after` line is expected, the Lua heap keeps the claims). (g) (CONFIRMED by FLOZi 2 Jan: log `building mask after a load: 2 roads claimed (655 squares), 0 claims released`, a cottage on a restored road is refused again, and the roads are redrawn) `ind_save t`, remove the roads, `ind_load t`: `[industry] road: building mask after a load: N road(s) claimed (S squares), 0 claims released`, and a cottage on a road is refused; with a road laid AFTER the save and the save loaded: that road's claim goes (`... 1 claim released`), and building on it is allowed.
- [x] ROADS, FIELDS AND LAND (FLOZi's decisions of 1 Jan 2027, evening; stub-tested; all seven in-engine checks below CONFIRMED by FLOZi 2 Jan 2027 (his numbered replies, each 'yep', including the pit-hole stop, `chosen again`, coppice and pit zone allowed, trees, and the freed squares), `tests/test_roads_and_land.lua`). What is allowed and refused now:
      FIELDS, FURROWS AND PIT HOLES ARE KEPT OFF ROADS. A field whose area would cover any road square (a square the field touches at all) is refused at the post that would make it so: the preview is RED with "it would cover a road (fields are kept off roads)", and the synced half refuses the same
      (`[fields] can't place that post: it would cover a road ...`). Posts and gates are NOT changed (buildingMask 0): a gate or a post may stand on a road, but a field cannot form with a corner on one. A field that was waiting for its posts to be built when a road was laid over its ground does not form: `[fields] field N: not formed, it would cover a road ...` once.
      Furrows skip road squares as they skip buildings (only reachable for a road laid after the field formed: roads are refused through a formed field). A clay pit's holes keep 16 elmos from road squares, as from buildings; a place for a hole that a road is laid through is chosen again: `[bricks] brickpress N: a road crosses a place for a hole: the holes are chosen again`. A hole already dug is not moved, and a road is refused through it.
      ROADS MAY GO THROUGH a coppice's marked-out ground and a clay pit's (or quarry's) zone; refused through a field, a dug clay hole (`pitholes`/`oldpits` claims) or a square kept for a site part, all with "N squares of a field, a dug clay hole or ground kept for a building site". Laying a coppice area or a pit zone over a road is allowed (markers stand on a road).
      Trees in a coppice a road crosses: no place to plant is made on a road square, none is planted, and a tree that is felled there does not come up again (its place is lost); the map's own trees that stood there stay until felled.
      - [x] Draw a field (gate, then posts) so that it would cover a road: the preview goes red near the road with the road reason; the third post clicked anyway is refused (log line above). The same field moved clear of the road (one square of gap, 16 elmos) is green and forms.
      - [x] A field beside a road, formed: its furrows stop at its own fence and none run on the road.
      - [x] Lay a road, then mark out a clay pit across it: the holes (`/luarules ind_dig 20` digs every hole a little, then the holes show) stop at the road; dig one beside the road and see the hole and its bank stop 16 elmos short of the band. Lay a road through an existing pit zone whose holes are not dug yet: the log line above, and the holes move.
      - [x] Lay a road through a coppice's marked-out ground, and through a clay pit zone: allowed (no `refused:` line). Through the starting field (or a dug hole): refused, preview red, text as above. Lay the coppice's markers over an existing road: allowed.
      - [x] Woodmen in a coppice with a road across it: no tree is planted on the road, and a felled one there does not grow again (`count` in the info panel shows fewer places). Do the map's trees on the road stand still, and do folk go round them?
      - [x] Remove the road: the squares are free for a field, and a field can be drawn over them.
- [x] (CONFIRMED by FLOZi 2 Jan) `/luarules ind_save t`, remove the roads, `/luarules ind_load t`: both roads are back, painted and drawn (`[industry] road:` lines are not repeated; the drawing comes back by RoadsAfresh).
- [x] (CONFIRMED by FLOZi 2 Jan (the roads drawn again, listed, and the control after the engine-save reload)) PART CONFIRMED 1 Jan (log: `roads: WARNING terrain speeds were lost`, then `healed: 1 road(s) and 608 painted squares held in Lua state, 608 squares painted again`, 25 frames after the load; no `maindecal_7` warning; no synced gadget `Initialize` after the load, as expected). STILL OPEN: are the roads DRAWN again, does `ind_road_list` still list them, and the control after the reload. Engine save and reload with roads: `/save roads` (or the panel's Save), quit, start the engine on `Saves/roads.ssf`. Infolog of the NEW session: `[industry] roads: WARNING terrain speeds were lost` then `healed: 2 road(s) and N painted squares`.
      Are the roads DRAWN again (gfx_roads asks `roadsplease` at its first frame)? `/luarules ind_road_list` still lists them? If the drawing is missing but the list is there, the decals are the part that is lost. The roads' pictures
      are `maindecal_7` and 9 to 16 (`GameData/Resources.lua`): if the log says one `is not in the decal atlas ... drawing with maindecal_2`, its file was not found or the atlas is full.
      Then `ind_road_detour` control about 1045 frames (436 = the heal did not run).
- [x] (CONFIRMED by FLOZi 2 Jan) The save panel's `.isave` save and load (same session, no restart) keeps the roads.

Confirmed on 30 Dec 2026: a save made partway through felling and one made with goods in hand (quick and
engine), a post that two fields share going from both, no building on a field after a load, the
bakehouse's smoke, date stone and decal, the mile marker, builders crossing fields without sticking,
clicking on posts and markers, carried goods seen after an engine load, a field with no workers staying
fallow, and nothing left of a field's old shape.

Confirmed on 29 Dec 2026: posts from the gate's menu (from a peg, the further of two gates, sharing a
post), coppice markers and their Remove button, felling and planting, which features are trees, the
saw pit's timber fetched by the porter, and removing a post (refused with a crop in).

## Phase 0: test bed (no new art)

- Debug commands: spawn goods and units, skip time.
- Fix the `utilities.lua` double-include: it re-wraps `Spring.MoveCtrl.SetRotation` and
  `SetRotationVelocity` with a sign flip on every include (three includes today).
- Fix the `TransferResource` quirk (it creates resources if the sender has too few) and the
  stale `deliverys[unitID]` left behind when a delivery is rejected.

## Phase 1: goods and storage (no new art) - done

- `GG.Goods` (`LuaRules/Includes/goods.lua`) lists the goods; anything unknown is refused.
  Add a goods by adding an entry there.
- Objects hold only what their unitdef's `stores` allows; workers carry up to their
  `capacity`. Folk carry by weight: each goods has a weight, each folk a `carryweight`. Transfers are all-or-nothing and never create goods.
- A refused task step (yard out of stock, site full) is retried every 30 frames while the
  worker is still on the task.
- Abandoned deliveries: leftover cargo is deposited at the workplace on arrival. A worker
  that dies mid-task releases its reservation and its place in the task is refilled. The
  load it was carrying is lost.
- `game_resources.lua` removed.

Carried into later phases: delivery is still hard-wired to bricks (`TODO` in `cmd_deliver`);
a delivery to a storage target does not reserve space for loads still on their way;
a dead worker is not replaced by a new one; retries never give up.

## Phase 2: first production chain (done, confirmed in the engine)

The food chain: wheat field, mill, bakehouse, plus warehouses.

- **Goods:** flour and bread added.
- **Logistics:** everything is pulled. A building that has room for an input and an idle
  worker sends that worker to fetch it from the nearest building that offers it (producers
  offer what they make, warehouses everything; direct producers are preferred to
  warehouses). The one push is overflow: a nearly full output store has a worker haul the
  excess to the nearest warehouse. Stock and space are reserved for each trip.
- **Fields:** sow, grow and harvest on timers (no seasons until Phase 9), staffed by the
  idle workers present. A full store pauses the harvest.
- **Producers:** a recipe from the unitdef; work advances with the number of idle workers,
  so staffing sets the pace. A worker on a supply errand is not working.
- **Orders:** refusals are detected by the command gadget itself rather than the return
  value of `GiveOrderToUnit`; one-off errands give up after four refusals.
- **Unitdefs:** `mill`, `bakehouse`, `warehouse` in `Units/Production.lua`; the mill has its own
  model with turning sails and the bakehouse one with a chimney that smokes; the warehouse still
  has the placeholder. (`bakery` is the old placeholder, kept for saved games: a separate
  baker's shop is planned.) `Docs/ART.md` says what real models need.
- **Dev:** `/luarules ind_eat <goods> <n>` stands in for the folk eating; `ind_spawn` now staffs
  what it spawns; `ind_dump` lists every store.

Not done, carried forward: timber (since done: see Phase 7), spoilage, a worker's supply errands are lost on
save/load until Phase 5, and a producer whose workplace is destroyed strands its workers.

## Phase 3: homes and demand

- A house class with residents living in it, and folk needs (food first, fuel later) that
  consume goods. This is what makes a chain matter.
- New unitdefs and models: cottage and terrace, plus a female and a child folk unit (or at
  least tint variants).

Status: done, confirmed in the engine (cottages, eating, the hunger slowdown, the labour pool).
- `cottage` (2 residents) and `terrace` (4) in `Units/Housing.lua`; residents are folk
  assigned to the home. Every 250 ticks each resident eats 1 bread; a missed meal raises the
  home's hunger (0..3), each level taking 10% off its residents' walking speed (it was 20% when
  they walked faster).
- Homes pull bread like producers do (`GG.SupplyInputs`), from a bakehouse or a warehouse. The
  `CanFetchFrom` hook lets a building restrict its sources (later: shops only).
- Folk are men and women, half and half, who do the same work for now; no children yet. They walk at
  0.6 elmos a frame (it was 1.6), so everything on foot takes 2.7 times as long as it did: rates have not
  been looked at since. See Folk in `ART.md`. Confirmed in the engine.
  What they carry is drawn on them (`gfx_carried.lua`), and their arms are held for it: confirmed. Tools and
  the motions for them: confirmed, and good enough for now (the scythe on slopes, and where the axe lands, are rough).
- Every folk can have a `homeOid` (where they live and eat) and a `workplaceOid`. Hunger
  (0..3) belongs to the person; a home feeds all its residents each meal, whatever they do.
  A home's one worker is its housekeeper, who fetches the bread (until shops exist). The
  other residents start jobless and the labour pool (`Employ`, in `settlement.lua`) puts them
  into vacancies at finished buildings, nearest first. The player will later be able to
  weight or enforce allocations.
- The builder's yard has a porter in the same way: with two workers or more, one of them only
  fetches bricks and timber, until the yard has what its unitdef `keeps` (100 of each) and enough
  for its sites besides, whichever it is shortest of first (`Yard.Supply`). He takes them from
  whoever makes them, or a warehouse. Warehouses may get porters later. Stub tests only.
  The yard has one hand cart (`customParams.cart = 3`: how many usual loads it takes), which the porter,
  or a lone worker sent as porter, has from setting out until he has unloaded. Nobody else uses it:
  temporary porters and builders carry by hand. He may bring nearly three loads more than the yard keeps. Stone slows
  him to 85% in the cart, and to 65% in the arms (`goods.lua`).
  Stub tests only: not yet seen in the engine.
- Buildings bring no folk with them (the old `recruits` hack is gone). Newcomers arrive
  homeless and jobless at the map edge, drawn by free beds and open jobs, and move into free
  housing (`settlement_arrivals.lua`, Phase 6).
- Carrying is by weight: each goods has a weight (`goods.lua`) and each folk a `carryweight`
  (5), so a trip takes 1 brick or plank, 2 wheat or flour, or 5 loaves. One goods type per
  trip; mixed loads are possible later but complicate delivery.
- Selecting a building lists its workers (a home lists residents, hunger and jobs) via
  the info panel (`gui_info_panel.lua`, Phase 4).
- The cottage has a textured model with four building stages, 96 x 40 elmos on a 6 x 4 footprint (it was 6 x 3
  until 31 Dec), with room for a porch and a lean-to. The terrace (`res_terrace.s3o`, 4 x 6) is still an untextured placeholder.
- Deferred: starvation, disease vulnerability, residents getting fed up and leaving, shops,
  other needs (fuel).
- `ind_dump` lists each home's residents with hunger, job and max speed.

## Phase 4: RmlUi HUD (done, confirmed in the engine)

- A goods panel, a build menu and a building info panel, all RmlUi widgets in `LuaUI/Widgets/`
  sharing one context (`"industry"`). The engine's own build menu, resource bars and tooltip
  are hidden (`gui_hide_engine_ui.lua`, and a layout handler in `gui_build_menu.lua`).
- **Info panel** (`gui_info_panel.lua/.rml`, bottom left): the selected unit's name, stock,
  and the lines the gadgets send (`Object.SendInfo`: workers, a home's residents and hunger).
  Lines starting `~bar|label|fraction` are progress bars: construction (hidden once built),
  a producer's working/waiting, a home's next meal, a gate field's crop stage. A site also
  lists what has been delivered out of what it needs. A hover tooltip names the unit or
  feature under the pointer, with a unit's health and what it has in stock, but not when the
  pointer is over any UI. A tree shows only its name ("Oak stool"), and a fence nothing.
- **Build menu** (`gui_build_menu.lua/.rml`): the selected builder's build commands in a
  fixed-size four-column grid, each with its build pic, name and cost. Options the town
  cannot afford are dimmed (still clickable). Pics are in `UnitPics/`, drawn from the
  models (`Tools/art/unitpics.sh`), or the name in text where there is no textured model.
- **Goods totals** (`gui_goods_totals.lua`, with the gadget `ui_goods_totals.lua`): bricks and
  timber always on show at top centre, a drop-down for every other goods.
- **Save panel** (`gui_save_load.lua`): see Phase 5.
- Nothing is written over units in the world any more. `cmd_distIcon.lua` still keeps the stock and
  info lines that the gadgets send, for the panels (`WG.industry`).
- Lessons about RmlUi in Recoil, learned the hard way: there is no default stylesheet, so
  every document needs `div { display: block; }`; build pics load with a leading slash
  (`/unitpics/name.png`); set the data-model handle before the local copy or a change is not
  seen; `onclick="widget:Method(arg)"` runs against the widget table; an RmlUi `<input>` let
  keys through to the engine's hotkeys, so the save panel draws and edits its own text field.
- The widget handler in `LuaUI/` (`main.lua`, `widgets.lua`) is copied from MC:Legacy. Recoil's
  own default handler also works; the jK one this game began with lacks `ConfigLayoutHandler`.
- Not done: more bars (warehouses), hunger shown over folk, and blocking placement of
  unaffordable buildings (they are only dimmed).

## Phase 5: save/load completion

- Respawn units, rebind them to their objects (`State.Bind`), resume tasks and write the file.
  Cheaper to do now, before there is much content.
- Check first whether Recoil's savegame callin suits this or whether we need file I/O of our own.

Status: done apart from loading an engine save from inside the game (`game_saveload.lua`;
`ind_save`/`ind_load`, the engine's save file and the in-game load are confirmed working).
- `/luarules ind_save [name]` and `ind_load [name]` keep the game in memory: quick save and
  load for testing. Loading destroys the units of the old game, makes the new ones from the
  objects (folk where they stood, sites with their build progress), clears pending
  `GG.Delay` calls and trip reservations, and next frame gives each worker on a task the step
  it was on again.
- `gadget:Save(zip)` / `gadget:Load(zip)` write and read the same text as `industry.lua` in an
  engine savegame made with `/luasave` (`.slsf`; not tried). `/save <name>` writes `Saves/<name>.ssf`, which
  is another kind: the engine keeps the whole of synced Lua and its own state, and calls neither hook (read in
  its source, 2026.09.02), so they print nothing. Starting the engine on that file loads it (confirmed). There is no `/load` or `/loadgame`, and `/reloadgame` does not load a save.
- Save panel (`gui_save_load.lua`): a name field and Save and Load. Save writes both
  `Saves/<name>.isave` (our own text, loaded back into the running game with no restart:
  same map and game only) and the engine's `Saves/<name>.ssf` (loads from any session), and asks
  before overwriting. Load lists both. Loading an engine save from the panel calls
  `Spring.Restart("", script)` with a start script `[GAME] { SaveFile=Saves/<name>.ssf; }`. (The
  first attempt, `Spring.Restart(path, "")`, dropped to the menu: the engine ignores Restart's
  command line and an empty script means menu.) Confirmed. It reloads in the same process, so `infolog.txt` carries on.
- Not saved: which way a unit faces (folk), anything a gadget keeps in local tables, and a
  worker's progress through a step (it starts the step again). A worker part-way through a
  field furrow is untested.
- What an engine save (`.ssf`) leaves out. Read in the engine's source (2026.09.02) and tried by FLOZi on 1 Jan 2027; it answers the
  survey of 31 Dec. Synced `Initialize` is not run again on a load; unsynced gadgets and widgets start afresh.
  - THE CODE IS IN IT TOO: synced Lua comes back with the functions it was saved with (`creg_Proto`, `SerializeLuaState.cpp`), while unit definitions, models and unsynced Lua are
    those of now. So no change to synced gadgets or unit scripts reaches a game loaded from a `.ssf`, and one saved before a model changed may have the wrong pieces. To carry a game over
    to new code: load it, `ind_save name`, start a new game and `ind_load name` (that text save is only data). Not yet tried for this
  - LOST: terrain types' speeds (`world_roads.lua` puts them back: confirmed) and unit tooltips (`SaveLoad.Resend` does: confirmed).
  - KEPT, and seen: building masks (no building on a field after the load), fences.
  - KEPT, by the source only: game and unit rules params, `maxSpeed` (hunger; all were at 0 in the test), the heights of the ground
    (clay pits), the typemap, features. `GG.ClayPits.Afresh` is still wanted, for the bare clay.
  - Ground decals are KEPT (a plate left behind was seen), though the unsynced gadgets that made them have forgotten them and make more.
    `gfx_stray_decals.lua` clears the old ones first: stub-tested only.
  - Sent again by `SaveLoad.Resend`, when the widget asks (`indresync`): stock, info, carried goods (seen), site outlines and plates.
  - No general mechanism is needed: two things are lost, and each has its cure. Anything new that Lua sets in the engine: check that
    its class is saved (`CR_MEMBER` in the engine's source), and if not, set it in `Resend`.

## Phase 6: starting town and newcomers

- A new town starts with pre-spawned houses with folk in them, some with jobs at the existing
  buildings and some not, instead of the ten folk the yard spawns now (and the `recruits`
  hack, which gives buildings workers who have no home and so never eat).
- Newcomers arrive in the town homeless and jobless, and move into free housing and fill
  vacancies. Open positions raise the rate at which they arrive.
- Everyone belongs to a home, so everyone eats. Allocation stays automatic (the labour pool).

Status: done, confirmed in the engine.
- The starting town is written (`game_setup.lua`, mod option `start`). Three cottages of four
  residents each (12 folk), a rectangular field (a gate and three posts, 320 x 240), a mill,
  a bakehouse and the builder's yard, laid out around the team's start position. Each cottage's first resident is
  its housekeeper; the other nine are assigned at the start (`TOWN.jobs` in `game_setup.lua`): three to the bakehouse, two to the
  mill, two to the field, two to the yard (see "The bread chain at the start" below). The mill has
  wheat in store, the bakehouse flour, and it and the homes firewood; each home has a little bread (a fifth of its room for it). `start = yard` gives the old bare yard with ten homeless folk,
  which most tests use.
- Newcomers (`settlement_arrivals.lua`). Free beds (places in finished homes, less the
  homeless already here) and open jobs (vacancies in finished workplaces other than the yard,
  less the jobless already here) each draw people; the larger of the two sets the rate, half a
  newcomer a minute per free place, up to four a minute. An excess of either is for the player to
  put right: houses with no work, or work with no houses, both fill the town with folk waiting.
  Folk with no home do not work (the labour pool needs a home) and eat nothing. The rate is
  scaled by `GG.Desirability.Value()`, 1 for now: shops, pubs, doctors, baths, libraries and gas
  lighting will register their factors with `GG.Desirability.Register(name, fn)`. They come in
  at the map's arrival point (`LuaRules/Configs/arrival_points.lua`, per map; a map not listed
  gets the nearest edge point), walk to the yard, take the nearest free bed, and the labour pool
  does the rest (the yard last, so that the field and mill fill first). `/luarules ind_census`
  and `ind_arrive [n]` are the dev commands. The same numbers are on screen in the census panel
  (`gui_town_census.lua`, with the gadget `ui_town_census.lua`), beside the goods panel: folk,
  beds free, jobs filled and empty, and a drop-down of folk by workplace type. The town's `arrivals` object is saved with the game.
- The town starts with three open jobs (the field has five places and two workers), so newcomers turn up, homeless, until the
  player builds them homes. (It was four open jobs on purpose, with the bakehouse empty: that left everyone hungry, below.)
- The bread chain at the start (31 Dec; HYPOTHESIS until FLOZi sees it in the engine). The log (f=25918): all 12 folk at hunger 3, cottages
  at bread 0/10, the bakehouse full of flour and wood with `workers 0`, the mill full with two idle. Cause: `game_setup.lua` gave the
  bakehouse nobody (Phase 6 wanted it to draw newcomers), and the labour pool only moves idle workers between buildings of *different*
  priority, so the mill's two sat idle for good (its flour store was full because nothing took flour). Arithmetic, from the unitdefs
  (30 frames a second, a tick is 10 frames): a meal is every 250 ticks = 2500 frames and each folk eats one bread, so 12 folk want 12
  a meal. Bread costs 30 worker-ticks of baking plus half a 2-flour trip (carry 5, flour weighs 2) to the mill, about 390 elmos away
  (round trip 520 frames at 1.5 elmos a frame). Three bakers give B <= 13.4 breads a meal, from (3 - 260B/2500) x 250 >= 30B. The
  mill (flour 20 ticks, 2 wheat a trip from a field 130 elmos off) needs 1.4 of its 2 places for 12 flour. The field (15 rows of 320 elmos
  = 300 wheat a harvest) is far ahead of that with two hands. So 12 folk can be fed with about 10% to spare, 16 could not (the bakehouse
  would need 3.6 hands; it has 3), which is why the count stays at 12 and no fourth cottage was added. A bakehouse nearer the mill
  (200 elmos: B <= 17) is the lever if more folk are wanted. Each cottage starts with 2 bread; the first bread is baked within about
  500 frames, well before the first meal at f=2500. Check in `ind_dump`: bakehouse `workers 3/3`, bread in the cottages, every
  resident hunger 0, mill workers not idle, over the first few meals. Not checked: the real walking times and the field's yield.
- Not in this phase: starvation, disease, folk leaving, and the player weighting or
  enforcing who works where.

## Phase 7: composite sites and worker allocation (done 30 Dec 2026)

Composites and worker allocation (priorities, Fill now, and rebalancing of the existing workforce) are done. Decisions: Fill now and the priority buttons
are the control over who works where (no per-worker assignment); parts that need other parts wait for Phase 8 (a part that must not be near a road was dropped on 2 Jan 2027: no use case; a part may not stand ON a road, and that is done); the waterwheel (disabled for now) keeps its test model, and the coppice's art is the
art thread's.

- Placement rules for multi-part industrial sites. Decide first between `buildingMask` and
  Lua-side placement validation. (Fields now use the mask to keep buildings off, see
  `api_building_mask.lua`: it is per map square, and Lua can set but not read it.)
- Design notes from the fields thread (its recommendations, not yet agreed). Fields already use
  both the mask and Lua (commits c65e05e, 3f45605):
  - Split: the mask answers "may this kind of building stand on this ground?" (field squares
    are 2, normal ones 1, posts have `buildingMask = 0`; the engine's preview shows it with no
    extra code). Lua (`fieldplan.lua`) answers anything about relationships: which site a part
    joins, crossing edges, overlap, "touches water", "within n squares of the mill", "one chimney
    per site", and the reason shown to the player.
  - Limits: Lua can set the mask but not read it; it is per 16-elmo square and 16 bits; a unit's
    mask is fixed in its unitdef; `Spring.CreateUnit` ignores it (the starting town, loading and
    `ind_spawn` bypass it).
  - Keeping them in step: one owner of the mask (done: `api_building_mask.lua`. `GG.BuildingMask.Claim(owner,
    xs, zs, { bars = {...}, gives = {...} })` and `Release(owner)` count the claims on each square
    and combine them; fields use it, and a new kind of building is a line in its `BITS`); claims
    are derived, never saved, so whoever makes one makes it again after a load and releases any
    that are not in the loaded game (fields: `Protect` and the check in `GameFrame`); one pure rule function
    (`FieldPlan.Try`, in `LuaRules/Includes`) for both preview and order, with the position
    snapped the same way and facing included; the synced check has the final say.
  - Enforcement: the class's `Begin` returns nil to refuse (the yard's `AllowCommand` in
    `cmd_deliver.lua` already calls it after `TestBuildOrder`). Loading does not call `Begin`.
    Preview: an unsynced gadget like `gui_fields.lua` draws the red and the reason, since the
    engine's preview only knows the mask.
  - For composite sites: one anchor unit owns the site, parts hold its oid; parts are real units
    built by folk (`luaPlaced = true`); check against planned parts as well as finished ones.
    Differently: let the player choose which site a part joins (or highlight it); rules as data
    in customParams (`partOf`, `within`, `touches`, `max`); decide what happens to parts when
    the anchor goes; use the mask only to reserve empty ground, and yardmap squares for ground
    inside one building's own footprint (walkable, not buildable, as on the windmill).
- Decided for composite sites:
  - Anchor loss: if the anchor building goes, its parts stop working (no production) but stay
    where they are. A "demolish site" option may come later; it is not needed now.
  - Site choice: the parts are in the build menu of the anchor unit (select the mill, and its wheel,
    chimney and so on are offered), not the yard's, so a part always belongs to the anchor it was
    chosen from and there is no ambiguity between two nearby mills. The yards still allocate
    builders to the construction in the usual way.
- First slice, confirmed in the engine (yard-built, engine-placed; see below): the windmill is an anchor
  and the placeholder `Waterwheel` (test model) was its part (disabled now: see below).
  - An anchor has no engine build options: it has a yardmap, and to the engine a building with a
    yardmap and build options is a factory (choosing an option queues it there and then, with no
    say in where; `canMove` does not change that). Nor does our own click handling work, so the
    YARD builds the parts and the engine places them. The yard has them as build options
    (`unitdefs_post.lua`), the build menu hides them from the yard's list and offers them from
    the selected anchor instead, and choosing one (`gui_site_parts.lua`) says which anchor
    (`indanchor <unit>`), selects the nearest yard and starts the engine's placement for it;
    afterwards it tells us it is done and selects the anchor again. The yard's build order
    reaches `cmd_deliver.lua` as any yard's does, and `SitePart.Begin` checks the rules and
    refuses (the order is dropped) if the part may not go there. The widget also draws a ring for
    the range and a red outline with the reason where the rules refuse, over the engine's ghost.
  - The class is `sitepart` (`production_sites.lua`). Its `Begin` checks the rules with
    `SiteRules.Try` (`LuaRules/Includes/siterules.lua`, pure Lua), which reads them from the part's
    customParams: `partof`, `within` (squares from the middle of the anchor; the waterwheel has 12). A
    part chosen from an anchor belongs to that anchor; one placed another way (dev spawn, tests)
    goes to the nearest anchor of its kind, or is refused.
  - The anchor's oid is saved on the part. With the anchor gone the part stays but is not
    `Working()`, and its info says so.
  - More rules, in `siterules.lua`, from the part's customParams: `touches` (a side of the part
    along a side of the anchor, to a quarter square) and `max` (how many of the part one anchor
    may have, planned ones counted; the waterwheel has 2). The preview counts them through a public
    `anchorUnit` rules param on each part. Stub-tested only; `touches` has no unitdef using it
    yet, so it is untried in the engine.
  - Reserved ground: an anchor with customParams `reserve = n` claims the squares round its
    footprint (n beyond it) through `GG.BuildingMask` as `"site <oid>"`, barring ordinary
    buildings so that parts have room. The claims are made again by a sweep every 30 frames, so
    after a load too, and let go when the anchor is not in the game; the mill reserves 1. A part
    has `buildingMask = 0` to be allowed there, as a field's posts are, which would let it onto a
    field, so `SitePart.Begin` refuses a part on any field square.
  - A field's gate offers its posts the same way (`partof = "field_gate"`), finished or not, and a
    post joins the field of the gate it was chosen from. Posts are not `sitepart`s: a post can
    belong to several fields (`fieldOids`), and `FieldPlan.Try` has their rules. They use only the
    menu, `GG.Sites.Chosen` and the `siteAnchor` rules param. Stub tests only.
  - DISABLED: the Waterwheel is not in the game for now: the user is satisfied that composite sites
    work well enough. Its definition stays in `Units/Production.lua` (now a 1 x 3 footprint with a
    matching yardmap and the water depths commented out, as edited for a rotation test) but is not in
    the table the file returns; add it back there to re-enable it. The windmill has no part while
    it is off, and the unitdef tests skip its checks (the stub tests have their own parts). What
    follows describes it as it was.
  - The Waterwheel (`mill_waterwheel`, once the Mill Shed) is a made-up part for testing the
    rules, not the GDD's steam engine (that needs a goods chain that is a long way off), so it
    keeps its test model. It has to stand in a stream, 5 to 40 elmos deep (`minWaterDepth`,
    `maxWaterDepth`; change them to suit the map), and within 12 squares of the mill. The
    `touches` rule, confirmed in the engine on the shed, is no longer used by any unitdef.
    Rotation is the usual Recoil keys: the facing comes with the order and the rules use the
    footprint as turned (`SiteRules.Half`), the preview too.
  - Water, "must be in" or "must not be in": the engine does the refusing, from the unitdef tags
    `minWaterDepth` and `maxWaterDepth` (its preview, `TestBuildOrder` and so `cmd_deliver.lua`'s
    check all take them into account). We add the reason: `SiteRules.Depths` samples the ground
    under the footprint every 8 elmos, `SiteRules.WaterReason` says "it has to stand in water at
    least 5 deep" or "it can't stand in water deeper than 40", the preview and `SitePart.Begin`
    use it, and `cmd_deliver.lua` asks `GG.Sites.WhyBlocked` when the engine refuses. The
    engine's own measure of the depth over a footprint is not known, so the reason can disagree
    with it at the edges; `Spring.CreateUnit` ignores the tags as it does the mask. Stub tests
    only.
  - Left for Phase 8: parts that need other parts. (A part that must not be near a road: dropped 2 Jan 2027, no use case beyond "not on a road", which is done.)
- The coppice, a second composite site (`production_woodland.lua`, `Units/Timber.lua`; stub tests
  only):
  - The anchor is a woodman's shelter (3 folk, holds 30 logs). Coppice markers, from its menu, are
    free and stand at once; three or more round some trees make the coppice, laid out by the same
    rules as a field (`FieldPlan.Try` with a `kind`). Coppices and fields may not overlap.
  - The map's trees inside are felled one at a time, for three loads of logs each, and grow again
    in about four minutes, each in a time of its own. Every third job is planting a gap instead.
    `LuaRules/Includes/trees.lua` takes for trees those in `ModelMaterials_GL4/known_feature_trees.lua`;
    `/luarules ind_trees` lists what it makes of a map.
  - A saw pit (2 to a shelter, 2 sawyers and one to fetch and carry, within 12 squares) makes one timber from one log. It is
    a `workpart` (`production_sites.lua`): a part that is a producer as well, with its own folk and
    stores. It takes logs from its own shelter or a warehouse, never another coppice's.
  - Map features are not saved. The coppice's list of trees is, and the map is put right from it
    after a load.
  - A marker is taken away with Remove in the info panel (`cmd_remove.lua`: any class of object can
    have the button, by having a `TryRemove`). It is refused if the outline would then cross itself
    or overlap something. Young trees left outside are lost. A field's posts have the same button,
    while every field they belong to is fallow; the timber is lost. Stub tests only for the posts.
  - A log stack (60 logs), a wood store (90 bundles of firewood) and a drying shed (60 timber), one of each to a shelter, hold more than the
    shelter and pits have room for: `storepart` in `production_sites.lua`, for any composite site to use. The
    site's folk fill them before a warehouse, and never a neighbour's; nobody works at them. The log stack is
    the design document's log pond (that was for docks, not a small inland yard). Drying is only for show.
  - Firewood: the player sets how many quarters of the trees are for it (25% to start with). Those are cut from the
    stool, sooner than tall trees and for three loads of two bundles; the rest are felled for logs. A change
    is made as each tree is next cut. Pines don't coppice, and are the last to be chosen.
  - It is fuel (`fuel` in `goods.lua`; `GG.Fuel` in `production.lua`), and so will coal be: anything with room for a fuel
    burns it. Homes burn a bundle every two minutes or so, for the household; without, they get colder (0 to 3),
    and the average takes up to 0.5 off desirability, and so off how many newcomers come. A producer with
    `fuelLasts = n` needs one for every n batches: the bakehouse, 5. The starting town has full stores of it.
  - Not yet: ways of cutting (coppice or
    clear) other than for firewood, a wood store, and a steam sawmill (with the
    other steam engine parts).
- New unitdefs and models: a few sub-buildings (for example a mill with a wheel, a yard and a
  chimney) so the placement rules can be tested.
- Worker allocation: the player can weight which buildings the labour pool fills first, or
  fix who works where. The automatic allocation of Phase 3 stays the default.
  Done (stub tests only): each workplace has a priority, 0 to 5 and 3 to start with, set with
  [ - ] and [ + ] in the info panel (`indprio <unitID> up|down` to `settlement.lua`). The labour
  pool fills the highest first, the yard last among equals. 0 is "no workers": no new ones, not a
  job on offer (so it draws no newcomers), and the idle workers it has are let go (those with a job
  in hand, once it is done; not the yard's porter), to be hired by buildings that are. "Fill now" gives a building a worker at once: a jobless
  person, else an idle worker (not a housekeeper, not one with a job in hand) from a building of
  lower priority. Priority is saved with the building (`Building.priority`).
  Decided enough: no further control over who works where.

## Sites (the fields thread, agreed 2 January 2027)

- Done: every place of work is a site (`works` in `production_sites.lua`): an anchor, its parts, and the limits on them, which can be raised.
- Done: the site does the hiring (`settlement.lua`): one priority to a site, it posts its folk to its parts, which can be switched on and off and have "fill now".
  The last worker of a site is never drawn away; a part of it may stand empty.
- Then: several areas (coppices, pits, fields) to a site, each with its own corners; and the farm, a farmhouse with fields.
- Later: upgrades (the level, reach and limits are there for them), and a wage for the site once there is money.

## What is in the ground, and bricks (the fields thread)

- Done: deposits of clay, coal and stone, each a polygon that can lie over others (`geology.lua`, `world_geology.lua`:
  `GG.Geology.Richness(kind, x, z)`). A map's are in `LuaRules/Configs/geology/<map>.lua` (its README says how to draw
  them in the game); a map without a file has them made up, the same every time. A building with
  `customParams.geology = "clay"` has them shown while it is placed. Nothing runs out, for now.
- Done: the brickworks (`production_works_bricks.lua`). A brick press (the anchor), a clay pit marked out
  like a coppice (`production_areas.lua`, shared by both) in which folk dig several holes that grow wider and deeper
  (`claypit.lua`: shape and limits), drying yards and clamps. None of it costs bricks.
- Done: the kiln, a faster clamp that needs less fuel, and costs bricks.
- Done: stone, which a town is built of at first (agreed 1 January 2027). The quarry (`Units/Quarry.lua`) digs as the brick press does, for undressed
  stone. It is slow to dig and slows whoever carries it; bricks go four to a hod. Each building has one walling material. Warehouses are out of the
  menu (`nobuild`) until a town has a need of them: perhaps a small one of stone, then large, extensible ones of brick.
- Later: parts of the quarry that dress stone; semi-detached houses (brick, and a little stone); the player's manor house, of stone.
- Done, to be checked in the engine: models for the press (three at work in it), drying yard, clamp and kiln, by `Tools/art/bricks/`.
- Done, to be checked in the engine: a spade and a barrow for those who dig clay, and the drawing of the porter's hand cart.
- Next: coal to burn. A horse at the pug mill. Done, to be checked in the engine: the quarry's model, and a pick and barrow for its folk.

## Phase 8: transport

- Spike: speed (30 Dec 2026). Roads would be terrain types 200 (dirt track, 1.5 x) and 201 (2.5 x), set for all four
  speedModClasses and painted over the typemap by `LuaRules/Includes/roadpaint.lua` (remembers each square's old type,
  restores it, serialises the polylines: they are in the save and repainted on a load). `spike_roads.lua` has the
  commands (see "To confirm in the engine"). Tested against the stub only: whether the strip speeds folk is for the engine.
- Roads first. Spike how a road changes folk speed before committing to a design. A site rule
  that a part may not stand on a road (see Phase 7's rules, `siterules.lua`) came with them; "not near" a road was dropped on 2 Jan 2027 (no use case).
- DECISION (FLOZi, 31 Dec 2026, from the crown runs): a true road is 96 elmos wide (6 squares: a 4-square core and a verge of one square each side, 1.8x on the
  verge), wide enough for a horse and cart, or two folk abreast each way. A footpath is 32 (one-way, partial speed-up), tracks 48 or more without a crown (a crown does nothing for them).
  The verge must be drawn as a worn edge (the design rule: no speed-up that is not shown).
- THE PLAYER'S ROAD TOOL (FLOZi's decisions, 31 Dec 2026; BUILT 1 Jan 2027, stub-tested only: nothing here has been seen in the engine). No builders, no yard, no goods; laid and removed at once.
  `/luarules ind_road_tool footpath|road|remove|off` (no cheat), `ind_road_list`. Left click adds a control point, Backspace takes one back, Enter or right-click lays (2 points or more), Escape throws the line
  away; remove mode: click a road, all of it goes. The curve is a centripetal Catmull-Rom spline through the points, sampled every 8 elmos or less (`roadgeom.lua`); the painter gets those samples, the preview
  and `gfx_roads.lua` draw the same ones, so painted = drawn. The ONE table of tiers is `roadtiers.lua` (footpath 32, grade 200, no verge; road 96 = 4-square core of 201 + 16 verge of 202 each side; an unread `cost`;
  a third tier is one line). The road record is the tier and the control points (whole elmos) as the painter's note; a save holds only those and the load makes the road again with the same id.
  Synced half `cmd_roads.lua` (`GG.Roads.Lay/RemoveId/RemoveAt/List/Test/Afresh`; messages `indroad lay|check|remove|list|tool`), unsynced `gui_roads.lua` (tool, preview) and `gfx_roads.lua` (decals, placeholder art: the fields' scrub picture).
  Limits I chose (to confirm): 2 to 24 points, 16 elmos between points, 1600 elmos long, 256 roads, a bend no tighter than radius 24 (footpath) or 56 (road), so the drawn band cannot fold.
  Refused (red preview, reason in the console and the log): a band square under a building or site footprint, on what the building mask bars (a field, clay pit, coppice, reserved part square), over 25 degrees (the 25.5 folk climb; FLOZi chose 25 on 1 Jan, was 17), under water,
  a map terrain type of speed 0 for folk (a road over it would make it passable), or off the map. (Not `TestMoveOrder`: HYPOTHESIS that it counts trees and folk too. LuaRules/Includes/claypit.lua says the engine's real climb limit is 25.5 degrees, 1.5 x
  the movedef's 17; the tool uses 17 as asked: say if it should be 25.) Trees are counted and reported, not refused. Where roads cross, the faster core wins whichever was laid first (painter change), so a footpath never slows a road's core
  (it does turn the road's verge squares under it into track: a core beats a shoulder); taking one road away gives its squares back to what is left under them, exactly.
  NOT DONE: costs (Phase 9), canals and rail, icons (the panel's buttons are text).
  THE PANEL (1 Jan 2027, FLOZi's decision: NOT in the build menu, a UI element of its own; stub-tested only): `LuaUI/Widgets/gui_road_tool.lua` and `.rml`, bottom right, 150dp wide: Footpath, Road, Remove, Off. A click sends `indroad tool <mode>`; the synced gadget relays it (`RoadToolSet`); the unsynced tool
  switches and calls `Script.LuaUI.RoadToolModeUI(mode)` (gui_roads.lua's one change: `Report()` at the end of its command handler); the widget lights what it is told and never what it clicked, so the console command moves it too. The lit button, clicked again, turns the tool off.
  Roads BLOCK ORDINARY BUILDINGS (1 Jan 2027, asked for by FLOZi after the bugfix thread's finding that the engine KEEPS the masks across an engine-save load, so worry (b) that stood here, a lost mask needing a central reload, is gone; stub-tested only): each laid road claims every 16-elmo square of its band, core and verge, on `GG.BuildingMask` as `"road <id>"`
  with `{ bars = { "normal" } }`, and lets them go when it is removed (`cmd_roads.lua` `SyncClaims`). The claims come from the roads the painter holds: made on a lay, made again after `GG.Roads.Load` (wrapped) and `Afresh` (`game_saveload.lua` calls both), and a claim for a road the painter no longer holds is released (a load without it, the second-by-second sync, `Shutdown`).
  Shared squares need no care: the mask counts claims, so at a junction removing one road leaves the other's bar. The tool's own check asks `GG.BuildingMask.BarredExcept(x, z, "road ")` (new, `api_building_mask.lua`: each square keeps its claims by owner), not `Get`: a road may cross or run along a road, but a square that a field, clay pit, coppice or reserved part ALSO claims still refuses it, whether or not a road is on it.
  What is NOT kept off a road, because its `buildingMask` is 0: fence posts and gates (`Units/Fields.lua`), coppice and clay pit markers, and site parts (`Production.lua`, `Bricks.lua`, `Timber.lua`, `Quarry.lua`). `gui_fields.lua` asks `TestBuildOrder` with the post's own mask (0: allowed), and the post and marker `Begin`s use `FieldPlan.Try`, which knows nothing of roads, so a post may stand on a road and a field, pit or coppice may then be formed over one, its claim on top of the road's (furrows and pit holes are not kept off road squares as they are kept off buildings). A site part only refuses a field's squares (`production_sites.lua`). Not changed: FLOZi has not asked for a rule. Dev spawns, the start layout and a load's respawns use `Spring.CreateUnit`, which ignores the mask.
  The yard's `AllowCommand` (`cmd_deliver.lua`) refuses a building whose `TestBuildOrder` is 0 with "Can't build X there: the ground is blocked": the same text for a road, a field, a pit, a coppice (only water has its own reason), and the engine's own preview shows it red. A road laid by the spike (`ind_road_*`, no note) is not claimed.
- Then canals and boats, then rail.
- New unitdefs and models: road pieces, canal segments, a lock, bridges, track pieces
  (straight, curve, points), a locomotive and wagons, and a wharf or station. Boats and the
  aqueduct already exist.

## Phase 9: time and money

- Calendar and seasons (fields need them; date stones do too: set `GG.Year` to a function that
  returns the year, and new bakehouses will carry it), a treasury, and the external-trade stub (the
  ledger).

## Phase 10: multiple towns

- Spring restarts between towns, with trade routes linking them.
- The only phase that needs a second map.
- Mile markers (`Units/Milestones.lua`): one stands at the arrival point
  (`LuaRules/Configs/arrival_points.lua`), where newcomers come in. They are to be what the player
  uses to set up trade with other regions and to go to another region's map.
- Done: our town and four others have generated names, much as folk do: the first and last parts of
  real West Yorkshire names, mixed (wake-, oul-, castle- with -field, -ton, -ford, and so on). They
  are saved with the marker (`settlement_milestones.lua`), with how far off each town is.
- The town's name is shown left of the goods bar, and a new game opens a box asking for it: the
  made-up name filled in, to keep, type over, or replace with another made-up one
  (`gui_town_name.lua`, `ui_town_name.lua`). The choice is kept in the town record and written on
  the markers; a loaded game is not asked.
