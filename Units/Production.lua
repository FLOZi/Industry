-- The food chain: wheat (fields, see Logistical.lua) -> flour (mill) -> bread (bakehouse).
--
-- A producer's customParams:
--   recipe = { inputs = {goods = amount, ...}, output = goods, amount = n, work = w }
--       one batch uses `inputs` and makes `amount` of `output` after `work` worker-ticks
--       (a tick is 10 frames; each idle worker at the building gives one per tick)
--   stores = { goods = capacity }   room for the inputs and the output
--   fuelLasts = n     it needs a fire: a bundle of firewood does n batches (with room for a fuel in `stores`)
--   maxworkers = n    how many work here (2 if it does not say). See production_stations.lua for `stations`
--   costs  = { goods = amount }     what the yard delivers before the building is built
--
-- PLACEHOLDER MODELS: the bakery and the warehouse use building/test.s3o until there is real art.
-- Docs/ART.md says what a model needs to work in the engine.

-- A yardmap with every square blocked, for a footprint of x by z squares
-- ("o" is solid; "u" can be walked on but not built on; "y" would let folk walk through and
-- other buildings go on top)
local function SolidYardmap(x, z)
	return string.rep("o", x * z)
end

-- The windmill's, 8 by 9 squares, from the back: five rows for the tail to sweep over, then the
-- roundhouse (4 x 4) with room on both sides for the sails and the end of the tail's arc
local MILL_YARDMAP = string.rep("uuuuuuuu", 5) .. string.rep("uuoooouu", 4)

local mill = Building:New{
	description			= "Windmill",
	objectName			= "building/post_mill.s3o", -- the sails face +z; the steps and tailpole reach well behind it
	script				= "Post_Mill.lua",
	-- the engine tells only wind generators about the wind (script.WindChanged). The value is the
	-- most energy it makes a second: next to nothing, and nothing in the game uses energy
	windGenerator		= 0.001,
	buildTime			= 60,
	-- The body turns up to 35 degrees each way (Post_Mill.lua), and the footprint has room for the
	-- tail. The post is 40 elmos forward of the middle of it.
	footprintX			= 8,
	footprintZ			= 9,
	yardmap				= MILL_YARDMAP,
	-- the roundhouse and the body, for clicking on
	collisionVolumeType		= "cylY",
	collisionVolumeScales	= "60 93 60",
	collisionVolumeOffsets	= "0 0 40",
	-- whoever pushes it round (stations, below) is turned as their piece is, and outlives it
	holdSteady			= true,
	releaseHeld			= true,
	-- worn ground: the cart apron at the door (+x), the way to the steps, and the arc behind it
	-- where the tailpole is walked round
	useBuildingGroundDecal		= true,
	buildingGroundDecalType		= "post_mill_plate.png",
	buildingGroundDecalSizeX	= 9, -- in footprint squares, centred on the footprint
	buildingGroundDecalSizeY	= 14,
	customParams = {
		object = "producer",
		reserve = 1, -- squares kept clear round it for its parts (see production_sites.lua)
		-- the roundhouse, in elmos from the middle of the footprint: where folk go to be at the mill
		solid = { x = 0, z = 40, size = 64 },
		-- when the wind changes one of its folk pushes the tail round, to the west or to the east (of a mill that
		-- faces south): Post_Mill.lua says when, and production_stations.lua sees to it
		stations = {
			{ at = "push_west", pose = "push_west", called = true },
			{ at = "push_east", pose = "push_east", called = true },
		},
		normaltex = "unittextures/post_mill_normal.png",
		costs = {
			stone = 30,
			timber = 20,
		},
		stores = {
			wheat = 20,
			flour = 20,
		},
		recipe = {
			inputs = { wheat = 1 },
			output = "flour",
			amount = 1,
			work = 20,
		},
	},
}

-- Something that belongs to the windmill (a composite site): offered when the windmill is
-- selected, not in the yard's menu, and placed within 12 squares of it. It has to stand in the
-- water, a stream a few elmos deep (the unitdef's own depth tags, which the engine checks). A
-- placeholder: it uses the test model until there is art for a real part.
--
-- DISABLED: a test part, defined here but not in the table returned at the end of the file, so
-- it is not in the game and the windmill has no part. To re-enable it, add it back to that table:
--   ["mill_waterwheel"] = mill_waterwheel,
local mill_waterwheel = Building:New{
	description			= "Waterwheel",
	objectName			= "building/test.s3o",
	buildTime			= 30,
	footprintX			= 1,
	footprintZ			= 3,
	yardmap				= SolidYardmap(1, 3), -- footprintX x footprintZ
	buildingMask		= 0, -- can go on the ground the mill reserves (production_sites.lua)
	--minWaterDepth		= 5, -- in water at least this deep, but a stream, not the deep
	--maxWaterDepth		= 40,
	customParams = {
		object = "sitepart",
		partof = "mill", -- its anchor (unitdefs_post.lua puts it in the yard's build options)
		within = 12, -- squares from the middle of the mill (see siterules.lua)
		max = 2, -- no more than this many to a mill
		nobuild = true, -- not in the yard's menu
		costs = {
			bricks = 10,
			timber = 5,
		},
	},
}

-- The town's own oven, where everybody's bread is baked
local bakehouse = Building:New{
	description			= "Communal Bakehouse",
	objectName			= "building/communal_bakehouse.s3o", -- the doors face +z, the date stone +x
	script				= "Bakehouse.lua",
	buildTime			= 50,
	footprintX			= 5,
	footprintZ			= 3,
	yardmap				= SolidYardmap(5, 3),
	-- the walls and roof, for clicking on, without the chimney
	collisionVolumeType		= "box",
	collisionVolumeScales	= "80 44 48",
	collisionVolumeOffsets	= "0 -8 0", -- (from the model's middle, 30 up)
	-- trodden earth, flags at the door and the bench, ashes and bark at the back
	useBuildingGroundDecal		= true,
	buildingGroundDecalType		= "communal_bakehouse_plate.png",
	buildingGroundDecalSizeX	= 7, -- in footprint squares: a margin of 1 at the ends and 1.5 front and back
	buildingGroundDecalSizeY	= 6,
	customParams = {
		object = "producer",
		maxworkers = 3, -- one to bake, and two for flour, firewood and taking the bread away
		fuelLasts = 5,
		normaltex = "unittextures/town_stone_normal.png",
		uniformbin = "stonebuilding", -- each a little unlike the next (cus_defs.lua)
		costs = {
			stone = 20,
			timber = 10,
		},
		stores = {
			flour = 20,
			bread = 20,
			firewood = 20,
		},
		recipe = {
			inputs = { flour = 1 },
			output = "bread",
			amount = 1,
			work = 30,
		},
	},
}

-- Replaced by the bakehouse, and kept out of the build menu until it is a different thing: a baker's
-- own shop. It is still here so that games saved with one can be loaded.
local bakery = Building:New{
	description			= "Bakery",
	objectName			= "building/test.s3o",
	buildTime			= 50,
	footprintX			= 3,
	footprintZ			= 3,
	yardmap				= SolidYardmap(3, 3),
	customParams = {
		nobuild = true,
		object = "producer",
		costs = {
			bricks = 20,
			timber = 10,
		},
		stores = {
			flour = 20,
			bread = 20,
		},
		recipe = {
			inputs = { flour = 1 },
			output = "bread",
			amount = 1,
			work = 30,
		},
	},
}

-- NOT IN THE BUILD MENU for now (1 January 2027): a young town may have no need of one. The idea is a small one of stone later on, and
-- then much larger ones of brick. (It can still be made with ind_spawn)
local warehouse = Building:New{
	description			= "Warehouse",
	objectName			= "building/test.s3o",
	buildTime			= 80,
	footprintX			= 5,
	footprintZ			= 4,
	yardmap				= SolidYardmap(5, 4),
	customParams = {
		object = "warehouse",
		nobuild = true,
		costs = {
			stone = 20,
			timber = 30,
		},
		stores = {
			stone = 200,
			bricks = 200,
			timber = 200,
			logs = 200,
			wheat = 200,
			flour = 200,
			firewood = 200,
			bread = 200,
		},
	},
}

return lowerkeys({
	["warehouse"] = warehouse,
	["mill"] = mill,
	["bakehouse"] = bakehouse,
	["bakery"] = bakery,
	-- ["mill_waterwheel"] = mill_waterwheel, -- disabled test part (see above)
})
