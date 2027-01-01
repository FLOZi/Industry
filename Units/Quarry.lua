-- The quarry: stone, which the first buildings of a town are made of. Its folk dig where markers say, as the brick press's
-- do for clay. See LuaRules/Gadgets/production_works_bricks.lua.
--
-- What comes out is undressed stone. Parts that saw and dress it are to come later.
--
-- It costs no stone: a town that has run out has to be able to begin again.
--
-- PLACEHOLDER MODEL: the quarry is the test model.

local REACH = 40 -- squares from the quarry to its markers

local quarry = Building:New{
	description			= "Quarry",
	objectName			= "building/test.s3o",
	buildPic			= "test.png",
	buildTime			= 40,
	footprintX			= 3,
	footprintZ			= 3,
	yardmap				= string.rep("o", 9),
	customParams = {
		object = "quarry",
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
	buildPic			= "field_post.png",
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
