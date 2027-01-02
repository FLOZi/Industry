# How the art is made

These scripts make the game's models, textures, normal maps and ground decals. The game does not
use them. What a model has to be like for the engine is in `Docs/ART.md`.

They need Python 3 with numpy, opencv (`cv2`), Pillow and scipy, and gcc. From the top of the repo:

    python3 Tools/art/bakehouse/build.py     # model, textures, normals
    python3 Tools/art/bakehouse/plate.py     # ground decal
    python3 Tools/art/preview.py communal_bakehouse --plate communal_bakehouse_plate.png 7 6
    python3 Tools/art/check.py bakehouse     # what is different from the game's own files
    cp -r Tools/art/out/{Objects3d,UnitTextures,UnitPics} .    # put it in the game

Everything is written to `Tools/art/out/` (not in the repo), laid out as the game is, and nothing
touches the game's files until you copy it. On 29 December 2026 every script made exactly the
file that is in the game, so `check.py` shows only what you have changed. (The random numbers are
seeded. Another version of numpy or opencv may give small differences.) The last line copies all
of `out/`, so empty it first if there are things in it that you do not want.

## What is where

| Folder | Makes |
|---|---|
| `artlib/` | What the rest share (below) |
| `cottage/` | `res_cottage`. `build.py` needs the Rhino file; then run `chimneys.py` (it adds the mouths of the chimney pots, for smoke), and what is in `town/`. A new model from here goes to `town/cottage_plain.s3o` first |
| `windmill/` | `post_mill`. `build.py` needs the Rhino file; then run `pushers.py` (it adds to the model where folk stand to push the tail). `colours.py` is its paint, and can be run alone on the game's picture. `plate.py` reads the model from the game. `sheet.py` to see it pushed (`--film` too) |
| `yard/` | `log_buildersyard`: `build.py` (takes its bricks, bark and some boards from `brick_works.png` in the game), `ground.py` its mud, `sheet.py` to look at it |
| `town/` | `atlas.py`: puts the cottage's and bakehouse's sheets together as `town_stone.png`. Run it after building either. `options.py`: the cottage's options and its firewood (`options_sheet.py` to look at them); run `atlas.py` after it, and last of all `subdivide.py`, for the shader. `variation.py`: runs the shader's own code for making buildings differ, checks it, and draws a sheet |
| `weavers/` | `res_weavers`, the weavers' cottages: `build.py`, then `town/atlas.py` and `town/subdivide.py`; `plate.py` its ground, `sheet.py` to look at it |
| `bakehouse/` | `communal_bakehouse`: **the best one to copy for a new building** |
| `timber/` | The timber yard, on one picture: `woodmans_shelter`, `saw_pit`, `log_stack` and `drying_shed`. `plate.py` their ground, `sheet.py` to see the first two with folk (`--film` too), `stores.py` the others, `firewood.py` the shelter's firewood, `woodstore.py` the wood store |
| `horse/` | The horse, a Clydesdale in cart harness (its model is in the game, but no unit has it yet): `shape.py` its flesh and pieces, `build.py`, `walk.py` (`--film`), `sheet.py`; `mill.py` puts it at the pug mill. |
| `quarry/` | The quarry, `quarry`, and a hand crane that could be a part of it, `quarry_crane`, on one picture: `build.py`, `plate.py` their ground, `sheet.py` to see them with folk, `marker_pic.py` the marker's build picture. The crane is in the game's files, but no unit uses it yet |
| `bricks/` | The brickworks, on one picture: `brick_press`, `drying_yard`, `brick_clamp` and `brick_kiln` (a Scotch kiln). `build.py` makes them, `plate.py` their ground, `sheet.py` draws them all with folk, `film.py` the three at work at the press, `marker_pic.py` the clay marker's build picture |
| `trees/` | The trees: `paint_leaves.py`, then `grow.py` (all the models, in `out/Objects3d/trees`, and `LuaRules/Configs/trees.lua`), `sheet.py` to see them |
| `milestone/` | `milestone`, `letters.py` its lettering and `LuaRules/Configs/milestone_letters.lua` |
| `roads/` | The ground of the footpath and the road, and their ends: `build.py`. `sheet.py` lays them on grass, with folk and carts. |
| `crops/` | Standing corn: `paint.py` its picture; `preview.py` runs the game's shaders in Chrome, and `compile.py` checks them as desktop OpenGL. |
| `crops/` (sheaves) | `sheaves.py`: the sheaf and the stooks; `sheaves_sheet.py` and `harvest.py` draw them |
| `fields/` | Gate, post and fences: run `post_model`, `post_texture`, `gate_model`, `gate_texture`, then `peg` (it adds to what they wrote), and `fence_model`. Also the scrub and gateway decals `furrows.py` the rows' soil and stubble with their normal maps (`furrow_sheet.py` to look at them, lit as the engine does it). `repeats.py`: how `scrub.py` makes its long picture |
| `folk/` | The man and the woman: `build.py` (models and the texture they share), then `walk.py` (`LuaRules/Configs/folk_walk.lua`; `--film` for a film of it too). `folk_sheet.py` draws them, and `flat_cap_sheet.py` the flat caps, with a crowd picked by the game's own odds |
| `carried/` | What folk carry, and push (`carts.py`; `carts_sheet.py` to see the barrow, hand cart and spade in use, `--film` too): `build.py` (`carried_models.lua` and the picture), and `sheet.py` to see it carried (`--film` too) |
| `title/` | The title picture, INDUSTRY over the three masters: `title.py` (title screen, square advert, logo and loading screen; `--game` to put the last in `LuaIntro/Images/title.jpg`). `LuaIntro/Addons/main.lua` draws it, with the bar |
| `sitemarks/` | The pegs, ranging rod and flag at a new building site: `build.py` (`site_marks.lua` and the picture; `--sheet` to see them, `--film` for the flag in the wind) |

The Rhino files (`Farm_Cottage_Only.3dm`, `Post_Mill_Only.3dm`) are FLOZi's and are not in the
repo: put them in `Tools/art/source/`.

In `artlib/`:

- `paint.py`: stone walls with openings, stone slates, dressed stone, a sash window, a plank door.
  **Use these for anything that should match the cottage and bakehouse.** Planks, bricks and
  casement windows are in `bakehouse/build.py`; boards seen one by one, and the door made of them (`leaf`), in `yard/build.py`.
- `shapes.py`: boxes, beams and round things, with their place on the texture.
- `occlusion.py`: how open to the sky a point is, for the shade painted into the textures.
- `material.py`: normal map and roughness, worked out from the painted colours.
- `rhino.py`: reads the meshes in a Rhino file. `render.py`: draws the previews.

## A new building, step by step

1. Decide the footprint (a square is 16 elmos, 8 elmos a metre, a man 13.6 elmos tall).
2. Copy `bakehouse/model.py`: `UV` is where each part goes on the 1024 x 1024 texture, 7 pixels to
   an elmo, and the rest is the shape. Pieces `1`, `2`, `3`... are the stages of building. The
   inside is seen while it is being built, so walls need insides.
3. Copy `bakehouse/build.py`: it paints the texture, bakes in the shade, makes normals and roughness,
   and writes the `.s3o`.
4. Copy `bakehouse/plate.py` (or `cottage/plate.py`) for the ground decal.
5. `preview.py`. Look for textures that are stretched, things poking through roofs, and shade
   painted where it does not belong. Give it a man for scale (it does).
6. Add a line to `unitpics.sh`, which makes the build menu pictures, and run it.
7. Copy it in, write the unitdef (`Units/`), and add its pieces and textures to
   `tests/test_unitdefs.lua`.

The style of these scripts is dense: they were written quickly, to be run and not read. Change numbers
and look at the preview; don't expect to follow every line.
