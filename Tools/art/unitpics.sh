#!/bin/sh
# Makes all the build menu pictures that are not placeholders, in out/UnitPics/:
#   sh Tools/art/unitpics.sh && cp Tools/art/out/UnitPics/*.png UnitPics/
# A model with a ground decal is given its own (and the size from its unitdef).
cd "$(dirname "$0")" || exit 1
pic() { name=$1; shift; python3 preview.py "$@" --pic "$name" || exit 1; }

pic bakehouse        communal_bakehouse --plate communal_bakehouse_plate.png 7 6
pic cottage          res_cottage        --plate res_cottage_plate.png 8 6 --fill .92
pic weavers_cottages res_weavers        --plate res_weavers_plate.png 9 6 --fill .94
pic mill             post_mill          --plate post_mill_plate.png 9 14 --turn shaft x -14.56
pic milestone        milestone          --plate milestone_plate.png 3 3
pic woodmans_shelter woodmans_shelter   --plate woodmans_shelter_plate.png 9 5 --fill .96
pic saw_pit          saw_pit            --plate saw_pit_plate.png 7 5
pic log_stack        log_stack          --plate log_stack_plate.png 5 3
pic drying_shed      drying_shed        --plate drying_shed_plate.png 7 5
pic wood_store       wood_store         --plate wood_store_plate.png 5 3
pic brick_press      brick_press        --plate brick_press_plate.png 9 6 --fill .96
pic drying_yard      drying_yard        --plate drying_yard_plate.png 7 5 --fill .94
pic clamp            brick_clamp        --plate brick_clamp_plate.png 5 5
pic brick_kiln       brick_kiln         --plate brick_kiln_plate.png 7 5 --fill .92
pic quarry           quarry             --plate quarry_plate.png 7 5 --fill .94
# the yard's ground is a Lua decal (gfx_yard.lua), 144 elmos across
pic log_buildersyard log_buildersyard   --plate yard_ground.png 9 9 --fill .96
# these have none of their own: the scrub that grows along a fence
pic field_gate       field_gate         --plate scrub_patch.png 5 3
pic field_post       field_post         --plate scrub_patch.png 1.8 1.8 --fill .8
# only a peg, so it is shown with what it marks out
python3 timber/marker_pic.py || exit 1
python3 bricks/marker_pic.py || exit 1
python3 quarry/marker_pic.py || exit 1
