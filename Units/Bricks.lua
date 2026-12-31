-- Bricks: clay (dug in a pit) -> formed bricks (brick press) -> dried bricks (drying yard) -> bricks (clamp), a composite
-- site. The press is the anchor: markers round some clay say where its folk may dig. See
-- LuaRules/Gadgets/production_works_bricks.lua, and Production.lua for what the customParams mean.
--
-- Nothing here is made of bricks but the kiln, which only does what the clamp does better: a town that has run out of
-- them has to be able to begin again.
--
-- PLACEHOLDER MODELS: all but the markers are the test model.

local function SolidYardmap(x, z)
	return string.rep("o", x * z)
end

local REACH = 40 -- squares from the press to its markers

local brick_press = Building:New{
	description			= "Brick Press",
	objectName			= "building/test.s3o",
	buildPic			= "test.png",
	buildTime			= 40,
	footprintX			= 3,
	footprintZ			= 3,
	yardmap				= SolidYardmap(3, 3),
	customParams = {
		object = "brickpress",
		geology = "clay", -- shown while it is placed (world_geology.lua)...
		geologyreach = REACH, -- ...and whether there is any near enough
		maxworkers = 4, -- two at the press, and two to dig and carry
		costs = {
			timber = 12,
		},
		stores = {
			clay = 10,
			formedbricks = 20,
		},
		recipe = {
			inputs = { clay = 1 },
			output = "formedbricks",
			amount = 2,
			work = 30,
		},
	},
}

local clay_marker = Building:New{
	description			= "Clay Pit Marker",
	objectName			= "building/field_post.s3o",
	buildPic			= "field_post.png",
	script				= "Coppice_Marker.lua",
	footprintX			= 1,
	footprintZ			= 1,
	yardmap				= "y", -- in nobody's way
	buildingMask		= 0, -- to add one to a pit, whose ground is kept clear of buildings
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
		object = "claymarker",
		normaltex = "unittextures/field_post_normal.png",
		geology = "clay",
		partof = "brick_press",
		within = REACH,
		nobuild = true,
	},
}

local drying_yard = Building:New{
	description			= "Drying Yard",
	objectName			= "building/test.s3o",
	buildPic			= "test.png",
	buildTime			= 20,
	footprintX			= 3,
	footprintZ			= 3,
	yardmap				= SolidYardmap(3, 3),
	buildingMask		= 0,
	customParams = {
		object = "dryingyard",
		partof = "brick_press",
		within = 16,
		max = 3,
		nobuild = true,
		costs = {
			timber = 6,
		},
		stores = {
			formedbricks = 40, -- wet and dry together
		},
		-- (a tick is a third of a second: two minutes)
		dries = { input = "formedbricks", output = "driedbricks", ticks = 360 },
	},
}

local clamp = Building:New{
	description			= "Brick Clamp",
	objectName			= "building/test.s3o",
	buildPic			= "test.png",
	script				= "Clamp.lua",
	buildTime			= 10,
	footprintX			= 3,
	footprintZ			= 3,
	yardmap				= SolidYardmap(3, 3),
	buildingMask		= 0,
	customParams = {
		object = "clamp",
		partof = "brick_press",
		within = 16,
		max = 2,
		nobuild = true,
		maxworkers = 2,
		costs = {
			timber = 2,
		},
		stores = {
			driedbricks = 20,
			firewood = 12,
			bricks = 36,
		},
		-- (two minutes, whoever is there. Some are always spoilt)
		recipe = {
			inputs = { driedbricks = 20 },
			output = "bricks",
			amount = 18,
			work = 360,
			burns = 6,
		},
	},
}

-- Twice the batch in two thirds of the time, for a third more fuel, and hardly any spoilt. How many there can be depends on the size
-- that its model comes to: 3, or 2 if it is a big one
local brick_kiln = Building:New{
	description			= "Brick Kiln",
	objectName			= "building/test.s3o",
	buildPic			= "test.png",
	script				= "Clamp.lua", -- (smoke)
	buildTime			= 60,
	footprintX			= 4,
	footprintZ			= 4,
	yardmap				= SolidYardmap(4, 4),
	buildingMask		= 0,
	customParams = {
		object = "clamp", -- it is worked in the same way
		partof = "brick_press",
		within = 16,
		max = 3,
		nobuild = true,
		maxworkers = 3,
		costs = {
			bricks = 40,
			timber = 6,
		},
		stores = {
			driedbricks = 40,
			firewood = 16,
			bricks = 78,
		},
		recipe = {
			inputs = { driedbricks = 40 },
			output = "bricks",
			amount = 39,
			work = 240,
			burns = 8,
		},
	},
}

return lowerkeys({
	["brick_press"] = brick_press,
	["clay_marker"] = clay_marker,
	["drying_yard"] = drying_yard,
	["clamp"] = clamp,
	["brick_kiln"] = brick_kiln,
})
