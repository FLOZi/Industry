# Getting art into the game

The scripts that make the models and textures, and draw previews of them, are in `Tools/art/`: see its
`README.md`. This page is about what the engine and the game need.

Models live in `Objects3d/` and are named in a unitdef's `objectName`, e.g.
`objectName = "building/test.s3o"`. The warehouse still uses the placeholder
`building/test.s3o`. The cottage (`res_cottage.s3o`) and the windmill (`post_mill.s3o`), both made
from Rhino models, and the field gate and post have their own textured models. So has the builder's yard, whose piles of stone, bricks and
timber (`stone1` to `stone5`, `brick1` to `brick5`, `timber1` to `timber5`) show what is in store: see
`Scripts/Builders_Yard.lua`. The aqueduct and the terrace (`res_terrace.s3o`) have their own
models, but those are untextured and have no usable UVs yet. The old `field_N` placeholder fields (disabled) use
`empty.s3o`, which is invisible.

## A building model needs

- **Format:** `.s3o`, Spring's own model format, with its texture(s) next to it
  (conventionally `Objects3d/` plus `UnitTextures/`). Converters exist for Blender
  (the Spring/Recoil Blender s3o import and export add-ons).
- **A root piece.** Name it `base`. Scripts attach to the pieces by name (`Scripts/Building.lua`
  is the building script; check which piece names it expects before adding animation).
- **Scale and footprint.** One footprint square is 16 elmos (the engine doubles
  `footprintX`/`Z` into 8-elmo map squares), and 8 elmos is a metre, which makes folk 1.7 m tall.
  The unitdef says how many squares
  the building occupies (`footprintX`, `footprintZ`) and which are blocked (`yardmap`), so
  model to that outline. The mill is 8 x 9, the bakehouse 5 x 3, the warehouse 5 x 4,
  a cottage 6 x 4 and a terrace 4 x 6. (The terrace's placeholder model fills only half its
  footprint each way, and `test.s3o` is 16 elmos across.)
  Walls must sit on the edge of the footprint: workers deliver to the edge, not the middle.
  In a yardmap `o` is solid, `u` can be walked on but not built on, and `y` is open ground for both, so never for a building. Homes have a
  fine one (`h`, then a letter for every 8 elmos): solid walls, doors two squares wide and floors to walk on, one way in to each dwelling.
  Outer walls must be two squares thick, or the pathfinder, which looks at every second one, plans ways through them.
  The builder's yard has none yet, as the engine would take it for a factory: `ENGINE_READS_ISFACTORY` in `Units/Logistical.lua`.
- **Volumes.** Give a building a box to be hit (`collisionVolumeType = "box"`, scales and offsets, which are from the model's middle) that fits
  its body. `unitdefs_post.lua` makes the one to be clicked on from it, 6 elmos wider and deeper and 4 taller, unless the unitdef has its own.
- **Building stages.** Pieces named `1`, `2`, `3`... appear in turn as it is built (the cottage:
  walls, gables, roof, then doors and windows). Any other pieces are always there.
- **Textures.** Units are drawn by the GL4 custom unit shaders (`LuaRules/Gadgets/cus_gl4.lua`),
  which read them like this:
  - texture 1: colour; its alpha is team colour, so 0 unless you want some.
  - texture 2: red glows, green is metalness, blue is roughness (0 is polished: stone and wood
    want about 225 of 255), and alpha below half is a hole.
  - normal map (optional): name it in the unitdef's customParams, for example
    `normaltex = "unittextures/town_stone_normal.png"`. Green is up in the picture (the OpenGL
    way), and it is best not to mirror the texture on the model: the shader ignores that, and lights the bumps
    from the wrong side.
- **Ground plate** (every new building should have one): `buildingGroundDecalType` is a picture in `UnitTextures/` with
  alpha, drawn on the ground under the building and turned with it. The bottom of the picture is
  the front (+z). `buildingGroundDecalSizeX`/`Y` are in footprint squares; make it a little larger
  than the footprint and fade it out before the edge. See `res_cottage_plate.png` (8 x 6).
  The engine would fade it in as the building goes up. Instead, all of it is there from the first
  delivery: until the building is finished `gfx_sites.lua` draws it, as a Lua ground decal in the same place, and
  `Building.ShowSite` (`manager_workers.lua`) takes the engine's own away meanwhile and gives it back at the
  end. Nothing has to be done for this for a new building: `unitdefs_post.lua` passes the picture's name on.
  Before the first delivery there is only a white outline of the footprint, with a peg at three corners
  and a surveyor's ranging rod at the fourth (`site_marks.lua` and `site_marks.png`, made by
  `Tools/art/sitemarks/build.py`; `LuaRules/Includes/shapes.lua` draws them). The rod's flag is bent by
  a vertex shader (`FLAG_MOVES` in `gfx_sites.lua`): waves run along it, it flies downwind (`Spring.GetWind`), and more
  wind makes them wider and faster. Its cloth is a grid lying along x. Without the shader it is still, and the infolog
  says so. Other shapes can be made to move the same way: see `moves` in `shapes.lua`. The outline goes when work
  begins, or for a building with no plate, when it is finished.
  The engine rounds the plate's middle down to a multiple of 8 elmos, but a building created by
  Lua stands exactly where it was put, so the two can be up to 8 elmos apart each way: keep
  anything meant to be indoors more than 8 elmos (say 9 or 10) inside the walls. 12 pixels an
  elmo is plenty; the atlas does not shrink pictures, but it has only four mip levels.
  The builder's yard has a Lua ground decal instead (`yard_ground.png`, `gfx_yard.lua`), because
  it is kept at 1% built and its plate would hardly be seen.
- **Origin** at the centre of the footprint, at ground level.
- **Moving parts** (windmill sails): make them separate pieces so a script can spin them.
  They are cosmetic; nothing in the game logic needs them.
- **Hiding pieces:** `Hide` leaves a piece's children in view. To hide or show them too, call
  `GG.RecursiveHide(unitID, piece, true or false)` (`LuaRules/Gadgets/lus_helper.lua`),
  or just `RecursiveHide(piece, true or false)` in a unit script.
- **Poly budget:** up to about 1500 triangles for an ordinary building, more for a special one
  (the bakehouse has 1086, the windmill 799; a town has only one or two builder's yards, which have about 11,700 when full). A town will have
  hundreds of buildings, so keep small and common things low: a field post has 88.

## The windmill

`post_mill.s3o`, after Stevington Windmill, is an example of moving parts and cut-outs:

- Pieces: `base` > `1`, `2` and `buck` (empty) > `3`, `4`, `shaft` (empty) > `5`, the sails, and
  `push_west` and `push_east` (empty), where someone stands to push the tail round.
  They are upright in the model, so that they spin about z, and `Scripts/Post_Mill.lua` leans the
  shaft back. Turning `buck` turns the body with its steps, tailpole and sails.
- The body turns slowly towards the wind once it is built (`script.WindChanged`), up to 35 degrees
  each way. The engine calls that only for units with a `windGenerator` in their unitdef.
- It only turns while one of its own folk is there to push the tail (a station on call: see "Folk at work in a
  building"). With nobody free it waits. One placed ready built, or loaded, is turned at once with nobody.
- `TURN_SPEED` in `Scripts/Post_Mill.lua` (4 degrees a second: the end of the tail goes at 0.24 elmos a frame, where
  folk walk at 0.6) is the only number for how fast: whoever pushes goes by how fast they are really taken.
- `Tools/art/windmill/pushers.py` adds the two pieces to the model, without the Rhino file. Where they are, and how
  high the pole is there, is `POLE` in `Tools/art/folk/walk.py`. If the tailpole changes, `pushers.py` says so.
  `sheet.py` there draws them at it (`--film` too).
- The footprint, 8 x 9, has room for the tail to swing: its end is 109 elmos from the post. So the
  post is not in the middle of the footprint but 40 elmos forward of it (the offsets of `1`, `2`
  and `buck`). Only the 4 x 4 under the roundhouse is solid. Folk can walk on the rest, and nothing
  can be built there. `customParams.solid` tells `cmd_deliver.lua` where the solid part is, so that
  folk go to the door and not to the edge of the footprint.
- The ground plate's middle is the middle of the footprint too, and has the track of the tail.
- The sails turn while it is grinding: `production.lua` calls `SetWorking(true or false)` in the
  script of any producer that has one.
- Its colours are FLOZi's choice (2 January 2027): tarred boards, roof too, white sails, and red tile on the roundhouse, so that it stands out from the town's
  stone and goes with the tower mills to come. `Tools/art/windmill/colours.py` paints them, and does not need the Rhino file.
- The lattice is a flat panel whose holes are where the second texture's alpha is below half. The
  holes are not quite 0 there, so that the panel does not vanish in the distance. A panel to be
  seen from both sides needs both modelled.
- The build pictures in `UnitPics/` (128 x 128, `<NAME>.png`) are drawn from the models by
  `Tools/art/unitpics.sh`: add a line there for a new building. Those of units without a textured
  model are still placeholders. The coppice marker's (`Tools/art/timber/marker_pic.py`) has its peg larger
  than it is beside the trees.

## The communal bakehouse

`communal_bakehouse.s3o` has the cottage's stone and slates, a brick chimney and a date stone.

- `smoke` is an empty piece at the mouth of the chimney. `Scripts/Bakehouse.lua` lets puffs of
  `effects/chimney_smoke.lua` out there while it is baking. Any chimney can use the same.
- The cottage and bakehouse share one 2048 x 2048 sheet, `town_stone.png`: the cottage has the top left quarter and the bakehouse
  the top right, the bottom left is for options, and the bottom right is free, for variations. Their scripts still make a sheet each;
  `Tools/art/town/atlas.py` puts them together and points the models there.
- **Options** make one building unlike the next: pieces named `option_<slot>_<choice>_<stage>`, such as `option_porch_hood_4`. The
  choices and their odds are in `LuaRules/Configs/building_looks.lua`, the look is saved with the building (`building.look`), and a
  script that includes `Scripts/Options.lua` shows them. The homes have them: `Tools/art/town/options.py` makes the
  cottage's and `Tools/art/weavers/build.py` those of the weavers' cottages.
  All of them are seen at once in the engine's own placement preview.
- **Each stone building is a little unlike the next**, in shape and colour, by the shader: `customParams.uniformbin = "stonebuilding"`
  (`LuaRules/Configs/cus_defs.lua`: `baseVertexDisplacement` is the most a point moves, in elmos, and `colourVariation` how much lighter,
  darker, warmer or cooler). It goes by where the building stands, so it is the same after a load. The code is between the
  `<building variation>` lines of the two templates in `ModelMaterials_GL4/templates`. A model for it needs its long edges divided
  (`Tools/art/town/subdivide.py`, run last), what is seen at the model's origin, and anything hidden under a roof 2 elmos below it.
- **There are no whole variations of a building** (decided 31 Dec): options and the shader do it, and what is really different is a building
  of its own, with its own place in the menu. The cottage's lean-to is an option too, so its footprint is 6 x 4: 40 elmos of house, with
  room for a porch in front and the lean-to behind. The engine's placement preview shows every option at once.
- The cottage's firewood is seen by its wall, a faggot for each bundle (`faggot1` to `faggot8`).
- The weavers' cottages (`Tools/art/weavers/`) share `town_stone.png` too: most of theirs is its bottom right quarter, and their gables are under
  the options. They have `smoke1` to `smoke6`, and a pot on each stack smokes
  (one stack is an option), and `faggot1` to `faggot16` at the back.
- The cottage has `smoke1` to `smoke4`, one for each pot, and `Scripts/Hearth.lua` smokes from one of them while the hearth
  is lit. `settlement.lua` tells it which fuel is burning (`SetFire`), and `SMOKES` there says which effect that has:
  only `effects/hearth_smoke.lua` so far, for wood. For coal, add a darker one.
- The date stone on the +x gable is blank, and its figures are pieces: `year3_4` is a 4 in the third
  place. `Scripts/DateStone.lua` shows four of them: 1837, or the year it was built once there is
  a calendar (`GG.Year`). Other buildings can have a stone by including it.

## The mile marker

`milestone.s3o` is a West Riding cast-iron milepost, half as big again as a real one (13.6 elmos).
The iron of it (`base`) is blank. The lettering is on panels just in front, cut out by the second
texture's alpha, each a piece of its own:

- `names_road`: the road round the hood, and the place the marker stands in.
- `names_left`, `names_right`: the towns each way, with their miles.

The names on them are placeholders. In the game `settlement_milestones.lua` hides these pieces and
draws the marker's own names in the same places, with the letters on `milestone_letters.png`
(`LuaRules/Configs/milestone_letters.lua` says where each is). Long names are narrowed to fit. If
the shape of the marker changes, so must the sizes at the top of that gadget's unsynced half.

`milestone_plate.png` is the ground round it, 3 x 3 squares: grass at its foot, road stone in front.

## Folk

`folk_man.s3o` and `folk_woman.s3o` (the units `folk_male` and `folk_female`) are made of rigid pieces and
share one texture, `folk.png`. They may not be the final art: skinned models would be better, when it is
clearer how well Recoil does them. 700 to 960 triangles are seen at once
(the most is a bearded man in a waistcoat and the older cap; in a flat cap, 899).

- **The skeleton** is empty pieces: `ground` > `pelvis` > `torso` > `head`, `luparm` > `lloarm`; and `pelvis` >
  `lthigh` > `lleg` > `lfoot` (and the same with `r`). The woman has a `skirt` under `pelvis` as well.
- **What is seen** hangs from it in pieces named `<what>_<look>`: `hair_2`, `torso_jacket`. Only these have a
  `_` in their names. Everybody has every look, and `Scripts/Folk.lua` (`Dress`) hides what they don't wear.
- **Which look:** `LuaRules/Configs/folk_looks.lua`. It is picked at random and saved with the person
  (`worker.look`). For somebody to change clothes, change that and call `worker:Dress()`.
  A choice can have odds; without them everything is as likely. Add new ones at the end, or the numbers in saves change.
- **Men's hats:** a flat cap for half of them (`hat_flat1` grey herringbone 20%, `hat_flat2` brown check 15%, `hat_flat3` drab
  tweed 15%), a round felt hat 20%, bare heads 20%, and the older cap with a band (`hat_cap`) 10%. Under a flat cap `sides_N` is
  shown and not `hair_N`: the same hair without its crown, which would not be seen.
- **The walk** is six poses in `LuaRules/Configs/folk_walk.lua`, made by `Tools/art/folk/walk.py`. Each lasts as
  long as the unit takes to cover its share of the stride, so feet do not slide at any speed.
- **Goods and tools** are not in the models, as there will be too many. `lhand`, `rhand`, `lshoulder`,
  `rshoulder`, `carry` (at the chest) and `back` are empty pieces to draw them at: see below.

## What folk carry

`LuaRules/Gadgets/gfx_carried.lua` draws goods on a piece of whoever has them. No units or features are made.
`Worker.ShowLoad` tells it when a load is taken up or put down, and has the arms held for it (`Carry` in
`Scripts/Folk.lua`). They are lit by the sun, but cast no shadows and none fall on them.

- `LuaRules/Configs/carried.lua`: for each goods, the piece it is on, the pose, and the shapes.
- `LuaRules/Configs/carried_models.lua` and `carried.png`: the shapes and their picture, made by
  `Tools/art/carried/build.py`. A shape is in the space of its piece. 36 to 330 triangles each.
- The poses are `hold` in `folk_walk.lua`: `HOLD` in `Tools/art/folk/walk.py` says where the hands go, and it
  works out the arms.

`LuaRules/Includes/shapes.lua` draws the shapes, for this and for the marks at building sites.

For a new goods: a shape in `build.py`, an entry in `carried.lua`, and a pose if none will do.

**Tools** go the same way: a hammer (building), a seed basket (sowing), a scythe (the harvest), an axe (felling),
and planting, which is by hand. Whatever does the job calls `worker:Use("scythe", working)`; with `working` false they
have it with them but are not at it yet. It is put away by itself when the step or job is over. The motions are
`work` in `folk_walk.lua`, from `work()` in `walk.py`: poses in turn, for the arms, body and head only, so that folk can
walk at the same time. Tools for two hands hang from `carry` and are swung by turning the body.

**Carts** (`carts.lua`, from `Tools/art/carried/carts.py`) are pushed: a barrow (clay) and the yard porter's hand cart. An entry in `carried.lua` with
`cart` has one drawn in the unit's own space, in front of them, tipped so that its wheel is on the ground, and the wheel turns as far as they go. `models` are
what is in it. `beside` stands one on its legs by whoever is at work (the diggers' barrow, which they throw the clay into). Those who dig stone bring it home in a
barrow (`Worker.barrow`, `barrow_stone`), though others carry it in their arms. `handcart` is for
`Worker.cart`, whatever the goods: a new goods that the yard keeps needs shapes of its own in it (`loads`). The cart in the yard is the piece
`cart` of `log_buildersyard.s3o`, seen while `Yard.CartIn` says so. `carts_sheet.py` draws them all in use.

## Folk at work in a building

A building can have **stations**: places where the folk who work there are seen at it (`LuaRules/Gadgets/production_stations.lua`,
for producers). The saw pit has two. For each one:

- an empty piece in the model, at their feet. The building's script turns it the way they face (or moves it: they go
  with it). Someone who stands in a pit is sunk into the ground, and the ground hides the rest;
- an entry in the unitdef's `customParams.stations`: `{ at = piece, pose = name }`, the first to be filled first. The unitdef
  also needs `holdSteady = true` (they face as the piece does) and `releaseHeld = true` (they outlive the building);
- the pose, in `carried.lua` and in `work()` in `walk.py`.

They are the building's own workers, attached with `Spring.UnitAttach`. Called away on an errand, they step out to where they
came in from. Work that must keep time with something in the building has a `cycle`: everyone takes their place in it
from the game's frame, so nothing is sent between them (`Scripts/Saw_Pit.lua` and the poses `saw` and `pit`).

A station with `called = true` is **on call**: only wanted now and then, when the building's script says so (`OnCall` in
`Scripts/Post_Mill.lua`; `production_stations.lua` says what the script has to have). It is on open ground, and whoever is
nearest of the idle workers walks to it, is attached there, and is let go where they are when it is done. It is not a
place at the work itself, so it makes no difference to how many can work there. (Keys in a unitdef's tables reach
the game in small letters: `called`, not `onCall`.)

Pushing is a walk of its own, `push` in `folk_walk.lua` (from `push()` in `walk.py`): the body bent, the hands on the thing,
and the legs going by how far they are taken, so that the feet do not slide and stop when it does.

## Furrows

A field's rows are Lua ground decals (`gfx_fields.lua`): `furrow.png` for soil and `stubble.png` for what has been cut or lies fallow, by `Tools/art/fields/furrows.py`.

- A Lua decal can have a normal map: the engine looks for `<name>_normal.png` beside each picture in `graphics.decals`, and calls it `normdecal_<number>`. Green is
  up in the picture. It takes the map to lie along x unless the decal is turned (`SetGroundDecalRotation`), and that turns the corners too, so they are
  turned back first.
- The engine fades every decal to nothing at its very edge. Two that only meet let the ground between them show as a thin line: so a row is drawn an elmo too wide on each
  side, over its neighbours, with a picture that fades there, and is solid, or the overlap would be seen.
- A picture can't be wider than 4096 pixels, the size of a page of the atlas.

## The builder's yard

`log_buildersyard.s3o` (7 x 7 squares, `Tools/art/yard/`) was made again on 2 January 2027, with what was learnt at the brickworks: a shed of the town's
stone and stone slates, with two doors, a loft hatch and a hoist, a lean-to of boards, and a fence. Pieces `1` walls and doors, `2` roofs, `3` the fence and
what stands about, `cart`, and five piles of each goods.

- Doors, gates, shutters and the fence are made of boards (`upright`, `leaf`): each has its own thickness, and a whole board from the picture.
- Everything in a pile is whole: `stone_block` is the size of the one folk carry, and each of its faces has a place in the picture with its own worn edges;
  bricks are the brickworks' (`bricks`, as `stack` there); sawn boards lie in layers on sticks.
- Its picture is 2048 x 2048, 14 pixels an elmo.

## The timber yard

`woodmans_shelter.s3o` (8 x 4 squares), `saw_pit.s3o` (6 x 4), `log_stack.s3o` (4 x 2), `wood_store.s3o` (4 x 2) and `drying_shed.s3o` (6 x 4) share one picture, `timber_works.png`, which has room for later parts
(from y = 772 down). The logs and timber seen at them are what they have in store: `Scripts/Piles.lua`, which the
builder's yard uses too. The log stack has a piece for each of the sixty logs it holds, and the wood store one for each of its ninety bundles of firewood. The ground can't have a hole in it, so the pit is a low wall round a dark floor.

## The brickworks

`brick_press.s3o` (8 x 5 squares), `drying_yard.s3o` (6 x 4), `brick_clamp.s3o` (4 x 4) and `brick_kiln.s3o` (6 x 4, a Scotch kiln) share
`brick_works.png`, and are made by `Tools/art/bricks/`. A brick in store is a piece, in three colours at the same place: `formed1`...
(wet), `dried1`... and `red1`...

- **Press** (`Brick_Press.lua`): three stations. Who moulds at the bench goes by themselves (`mould`), the lever and whoever pulls it keep time by the
  game's frame (`lever`; the numbers are `LEVER` in `walk.py`, and in the script), and the third pushes the pug mill's beam round (`push_west`, as at the
  windmill's tail): `pugman` is a piece of `sweep`, which spins. `Manned` tells the script how many are there, so that what nobody holds keeps
  still. The ring is wide enough for a horse, for later. The clay in the mill is the piece `pug`: it sinks as a load is used
  (the recipe's progress), and the next one fills it again.
- **Drying yard** (`Drying_Yard.lua`): each brick has a place, and dries where it was put.
- **Clamp and kiln** (`Clamp.lua`): `burning` is what covers them while they burn, `fire` the kiln's fire-holes (the clamp's are in its
  covering). Both glow: that is the red of `brick_works2.png`. When new bricks need the room, those that are fired are set down beside it (`pile1`...).

- A brick is 1.85 x .93 x .64 elmos everywhere. `stack` in `build.py` lays whole ones on every side of a pile, so that joints come at its edges; one brick by
  itself has a picture with no joints (`onewet`...). `brick_works.png` is 2048 x 2048, as he looks at it from close to.
- The ground under a building is not quite flat, as seen: a floor .7 elmos high was half under the turf (1 January 2027). Make floors about 2
  high, with sides that go 4 down (`floor` in `build.py`), and look at each building empty as well as full.

## Roads and footpaths

The ground of them is three pictures (`footpath`, `road_verge`, `road_stone`), each with two kinds of end: `_fade`, where it peters out in the open, and
`_end`, a round one, for an end that meets another road. `Tools/art/roads/build.py` makes them at 12 pixels an elmo, and `LuaRules/Gadgets/gfx_roads.lua`
draws them as Lua ground decals. Along the picture is along the road, and it repeats every 128 elmos (`LONG` there and in the gadget); across it is the
whole width of that layer, with its edges frayed by its alpha.
Each has 4 elmos more of itself at either end that is never drawn (`SPARE`), and no piece of road goes over the repeat: a decal whose picture wraps round
INSIDE it has a line torn across it, as the engine picks a far too small copy of the whole atlas for the pixels at the join.
A road is macadam: small broken stone with its own dust rolled in where the wheels go, and no tar. Under it, and 16 elmos wider at each side, is its bed of
bare earth, and that is its verge. Where roads meet, all the verges are drawn first, then the footpaths, then all the stone; in each, the older road is on top.
They are found by their places in `graphics.decals` of `GameData/Resources.lua` (7 and 9 to 16): add new pictures to the end of that list.

## Standing corn

`LuaRules/Includes/crops.lua` draws what grows in a field, for `gfx_fields.lua`, which draws the ground under it. Each row is covered with patches of cards
(`cropmesh.lua`) as instances, and the shaders in `LuaRules/Shaders/crops.*` make of them, by how the field is and how far along each row they have
worked: stubble in its drilled lines, young corn, green ears, ripe ones. It blows in the engine's wind, and folk part it. It has nothing to do with the engine's
grass, which has one picture for all. Shadows fall on it, but it casts none. If it can't be drawn, the log says why, and the colour of the furrows shows
the crop, as before. Anything that goes wrong in it switches it off and no more: an error as a gadget starts would take all of unsynced LuaRules with it.

The picture, `crops.png`, is made by `Tools/art/crops/paint.py`, in cells 12 elmos wide and high: wheat (which stands 11 elmos, to a man's chest, as it did before
dwarf kinds) and barley (9). The lowest row of cells is free. Nothing can sow barley yet: a field's `cropName` would have to be a key of `GG.Crops`.
`preview.py` runs the real shaders in Chrome, and `compile.py` compiles them as desktop OpenGL with the engine's definitions: run it after any change.

## Sheaves and stooks

`Features/Stooks.lua`, models and picture by `Tools/art/crops/sheaves.py` (`sheaves_sheet.py` and `harvest.py` to look at them). Behind the reapers sheaves lie
along the rows; once a patch of 44 x 48 elmos is cut they are set up two at a time in a stook of up to ten, which stands north and south, as they did for
the sun. Then the stooks go as the wheat is carried from the field's store, nearest the gate first, and sowers clear any that are left.
`LuaRules/Includes/stooks.lua` works it all out from the field, and nothing of it is saved but `field.stooked`. They are features that block nobody, like the
fences. A stook is 1240 triangles, and a large field has some fifty. For barley: another `KIND` in `sheaves.py`, and the same names with `barley` in the features.

## The horse

`Objects3d/Folk/horse.s3o`, made by `Tools/art/horse/`: a Clydesdale of 17 hands. No unit uses it yet. Joints: `body`, `neck`, `head`, `tail`, and each side
(`l`, `r`) `arm`, `shin`, `foot` in front and `thigh`, `gaskin`, `hock`, `toe` behind. `harness`, `bridle` and `traces` can be hidden; the traces end in a bar at
11.95 elmos behind its middle. `LuaRules/Configs/horse_walk.lua` is its walk. When there is a unitdef, FLOZi wants a base class of Horse, which may or may not extend
Folk, as there may be other horses (one to pull a carriage, say).

## The quarry

`quarry.s3o` (6 x 4 squares) is made by `Tools/art/quarry/`, with a piece for each of its 40 stones (`Quarry.lua`). `quarry_crane.s3o` goes with it, on
the same picture: a timber derrick worked by hand, 5 x 5 squares. NO UNIT USES IT YET: FLOZi wants it kept, perhaps for the part that dresses stone, or one that
loads trains or boats. `slew` turns on the mast and carries `crank`, `hoist` and the places `winder1` and `winder2`. Its ground is made by `plate.py`.

## Trees

`Tools/art/trees` grows them: `species.py` (the kinds, and their sizes), `paint_leaves.py` (the picture they share, `trees.png`; the
alpha of `trees2.png` cuts out the leaves), `grow.py` (the models, and `LuaRules/Configs/trees.lua`), `sheet.py` (to look at them).
Oak, birch, ash, alder, rowan, hazel and Scots pine, two of each. A tree has the same limbs at every age, so that one stage looks
like the last grown older.

- `Features/Trees.lua` makes a feature for each stage. `treeshader = "yes"` has the shader cut the leaves out and sway them.
  What has been felled, the bare stool and the stump beside a sapling (a feature of its own for this) are in the `treestill` bin (`cus_defs.lua`), which does not sway.
- Its `description` is the name in the hover tooltip ("Oak", "Oak sapling", "Young oak", "Oak stool", "Oak coppice", "Oak stump", "Felled oak").
  `tipheight` and `tipradius` say how much of the tree can be pointed at. Trees are `noselect`, so `gui_info_panel.lua` looks for them itself.
- `LuaRules/Gadgets/map_trees.lua` replaces the map's own when a game starts, and `LuaRules/Includes/trees.lua` says which goes where.
- The shader gives each tree a size (10% either way) and shade of its own. It goes by the way the tree faces, which it keeps as it grows.
- Leaves are lit as part of the round crown and not as flat cards: their normals point outwards.
- A tree that is coppiced for firewood has its own shapes: stool, shoots, regrown, and poles to cut (`<kind>_stool_1`,
  `<kind>_coppice_1_1` to `3_1`). A Scots pine has none.

## Not yet decided

- How the firewood a warehouse holds is to be seen (it is not yet). At the shelter there is a faggot for each bundle, `faggot1` to `faggot30`.

## Clay pits

The ground of each hole is `UnitTextures/clay_hole.png`, made by `Tools/art/claypit/hole.py`: a Lua decal (`production_works_bricks.lua`) that grows with
the hole, and is turned so that the right of the picture lies on the bank of spoil. The shape of the ground is in `LuaRules/Includes/claypit.lua`.
