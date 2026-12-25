# Getting art into the game

Models live in `Objects3d/` and are named in a unitdef's `objectName`, e.g.
`objectName = "building/test.s3o"`. Every building currently uses the placeholder
`building/test.s3o` (or `empty.s3o`, which is invisible, for fields).

## A building model needs

- **Format:** `.s3o`, Spring's own model format, with its texture(s) next to it
  (conventionally `Objects3d/` plus `UnitTextures/`). Converters exist for Blender
  (the Spring/Recoil Blender s3o import and export add-ons).
- **A root piece.** Name it `base`. Scripts attach to the pieces by name (`Scripts/Building.lua`
  is the building script; check which piece names it expects before adding animation).
- **Scale and footprint.** One footprint square is 8 elmos. The unitdef says how many squares
  the building occupies (`footprintX`, `footprintZ`) and which are blocked (`yardmap`), so
  model to that outline. The mill is 4 x 4, the bakery 3 x 3, the warehouse 5 x 4.
  Walls must sit on the edge of the footprint: workers deliver to the edge, not the middle.
- **Origin** at the centre of the footprint, at ground level.
- **Moving parts** (windmill sails): make them separate pieces so a script can spin them.
  They are cosmetic; nothing in the game logic needs them.
- **Poly budget:** keep it low. A town will have hundreds of buildings.

## A windmill, specifically

1. Body and sails as separate pieces (`base` > `body` > `sails`).
2. Export as `.s3o` into `Objects3d/building/mill.s3o` with its texture.
3. Point `objectName` of `mill` in `Units/Production.lua` at it (and check the footprint).
4. Optional: add a build picture, `UnitPics/mill.png` (the `buildPic` default is `<NAME>.png`).

## Not yet decided

- Trees (timber) and non-rectangular fields are open design questions; no art is needed for
  them yet.
