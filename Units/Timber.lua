-- Timber: logs (coppice) -> timber (saw pit), a composite site. The woodman's shelter is the
-- anchor: markers put round the trees say which are its to fell, and a saw pit beside it makes
-- timber of the logs. See LuaRules/Gadgets/production_woodland.lua, and Production.lua for what
-- the customParams mean.
--
-- PLACEHOLDER MODELS: the shelter and the saw pit are the test model.

local woodmans_shelter = Building:New{
	description			= "Woodman's Shelter",
	objectName			= "building/test.s3o",
	buildTime			= 30,
	footprintX			= 3,
	footprintZ			= 3,
	yardmap				= string.rep("o", 9),
	customParams = {
		object = "coppice",
		costs = {
			timber = 8,
		},
		stores = {
			logs = 30,
		},
	},
}

-- One corner of the coppice: the peg that marks where a field post will go. It costs nothing and
-- is there at once, so that a town with no timber left can still get at its trees.
local coppice_marker = Building:New{
	description			= "Coppice Marker",
	objectName			= "building/field_post.s3o",
	script				= "Coppice_Marker.lua",
	footprintX			= 1,
	footprintZ			= 1,
	yardmap				= "y", -- in nobody's way
	buildingMask		= 0, -- to add one to a coppice, whose ground is kept clear of buildings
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
		object = "coppicemarker",
		normaltex = "unittextures/field_post_normal.png",
		partof = "woodmans_shelter",
		within = 40, -- squares from the shelter
		nobuild = true,
	},
}

local saw_pit = Building:New{
	description			= "Saw Pit",
	objectName			= "building/test.s3o",
	buildTime			= 40,
	footprintX			= 3,
	footprintZ			= 3,
	yardmap				= string.rep("o", 9),
	buildingMask		= 0, -- it can go in among the trees
	customParams = {
		object = "workpart",
		partof = "woodmans_shelter",
		within = 12,
		max = 2,
		nobuild = true,
		costs = {
			bricks = 5,
			timber = 5,
		},
		stores = {
			logs = 10,
			timber = 20,
		},
		-- (a pair of sawyers makes one in about 7 seconds)
		recipe = {
			inputs = { logs = 1 },
			output = "timber",
			amount = 1,
			work = 40,
		},
	},
}

return lowerkeys({
	["woodmans_shelter"] = woodmans_shelter,
	["coppice_marker"] = coppice_marker,
	["saw_pit"] = saw_pit,
})
