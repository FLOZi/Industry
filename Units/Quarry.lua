-- The quarry: stone, which the first buildings of a town are made of. Its folk dig where markers say, as the brick press's
-- do for clay. See LuaRules/Gadgets/production_works_bricks.lua.
--
-- What comes out is undressed stone. Parts that saw and dress it are to come later.
--
-- It costs no stone: a town that has run out has to be able to begin again.
--
-- The model is made by Tools/art/quarry/. What is in store is seen, a piece for each stone. There is a hand crane to go with it,
-- Objects3d/Building/quarry_crane.s3o, which no unit uses yet: for a part that dresses stone, perhaps, or that loads it.

local REACH = 40 -- squares from the quarry to its markers

local quarry = Building:New{
	description			= "Quarry",
	objectName			= "building/quarry.s3o",
	buildPic			= "quarry.png",
	script				= "Quarry.lua",
	buildTime			= 40,
	footprintX			= 6,
	footprintZ			= 4,
	yardmap				= string.rep("o", 6 * 4),
	collisionVolumeType	= "box",
	collisionVolumeScales	= "96 28 64",
	collisionVolumeOffsets	= "0 3 0", -- (from the model's middle, 11 up)
	useBuildingGroundDecal	= true,
	buildingGroundDecalType	= "quarry_plate.png",
	buildingGroundDecalSizeX	= 7, -- in footprint squares, centred on the footprint
	buildingGroundDecalSizeY	= 5,
	customParams = {
		object = "quarry",
		areas = 2, -- at most, of ground marked out for it (production_areas.lua)
		normaltex = "unittextures/quarry_works_normal.png",
		geology = "stone", -- shown while it is placed (world_geology.lua)...
		geologyreach = REACH, -- ...and whether there is any near enough
		maxworkers = 4,
		costs = {
			timber = 12,
		},
		stores = {
			stone = 40,
		},
	},
}

local quarry_marker = Building:New{
	description			= "Quarry Marker",
	objectName			= "building/field_post.s3o",
	buildPic			= "quarry_marker.png",
	script				= "Coppice_Marker.lua",
	footprintX			= 1,
	footprintZ			= 1,
	yardmap				= "y", -- in nobody's way
	buildingMask		= 0, -- to add one to a quarry, whose ground is kept clear of buildings
	levelGround			= false,
	maxSlope			= 40,
	showNanoFrame		= false,
	collisionVolumeType	= "box", -- the peg, which is a little to one side
	collisionVolumeScales	= "4 8 2",
	collisionVolumeOffsets	= "1.5 -2.5 0", -- (from the model's middle, 6.5 up)
	selectionVolumeType	= "box", -- easier to click on than that
	selectionVolumeScales	= "16 32 16",
	selectionVolumeOffsets	= "0 0 0",
	customParams = {
		object = "quarrymarker",
		corner = true, -- of an area: it can stand on a road (gui_site_parts.lua)
		normaltex = "unittextures/field_post_normal.png",
		geology = "stone",
		partof = "quarry",
		within = REACH,
		nobuild = true,
	},
}

return lowerkeys({
	["quarry"] = quarry,
	["quarry_marker"] = quarry_marker,
})
