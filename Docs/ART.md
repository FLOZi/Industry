# Getting art into the game

Models live in `Objects3d/` and are named in a unitdef's `objectName`, e.g.
`objectName = "building/test.s3o"`. The mill, bakery and warehouse still use the placeholder
`building/test.s3o`. The builder's yard, the field gate and post, the aqueduct, and the cottage
and terrace (`res_cottage.s3o`, `res_terrace.s3o`, 4 x 6) have their own models, but those are
untextured and have no usable UVs yet. The old `field_N` placeholder fields (disabled) use
`empty.s3o`, which is invisible.

## A building model needs

- **Format:** `.s3o`, Spring's own model format, with its texture(s) next to it
  (conventionally `Objects3d/` plus `UnitTextures/`). Converters exist for Blender
  (the Spring/Recoil Blender s3o import and export add-ons).
- **A root piece.** Name it `base`. Scripts attach to the pieces by name (`Scripts/Building.lua`
  is the building script; check which piece names it expects before adding animation).
- **Scale and footprint.** One footprint square is 8 elmos. The unitdef says how many squares
  the building occupies (`footprintX`, `footprintZ`) and which are blocked (`yardmap`), so
  model to that outline. The mill is 4 x 4, the bakery 3 x 3, the warehouse 5 x 4, a cottage or terrace 4 x 6.
  Walls must sit on the edge of the footprint: workers deliver to the edge, not the middle.
- **Origin** at the centre of the footprint, at ground level.
- **Moving parts** (windmill sails): make them separate pieces so a script can spin them.
  They are cosmetic; nothing in the game logic needs them.
- **Poly budget:** keep it low. A town will have hundreds of buildings.

## A windmill, specifically

1. Body and sails as separate pieces (`base` > `body` > `sails`).
2. Export as `.s3o` into `Objects3d/building/mill.s3o` with its texture.
3. Point `objectName` of `mill` in `Units/Production.lua` at it (and check the footprint).
4. Optional: replace the placeholder build picture, `UnitPics/mill.png` (128 x 128; the
   `buildPic` default is `<NAME>.png`, and the build menu shows it).

## Not yet decided

- Trees (timber) and non-rectangular fields are open design questions; no art is needed for
  them yet.
