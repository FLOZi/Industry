-- The food chain: wheat (fields, see Logistical.lua) -> flour (mill) -> bread (bakery).
--
-- A producer's customParams:
--   recipe = { inputs = {goods = amount, ...}, output = goods, amount = n, work = w }
--       one batch uses `inputs` and makes `amount` of `output` after `work` worker-ticks
--       (a tick is 10 frames; each idle worker at the building gives one per tick)
--   stores = { goods = capacity }   room for the inputs and the output
--   costs  = { goods = amount }     what the yard delivers before the building is built
--
-- PLACEHOLDER MODELS: all but the mill use building/test.s3o until there is real art.
-- Docs/ART.md says what a model needs to work in the engine.

-- A yardmap with every square blocked, for a footprint of x by z squares
-- ("o" is solid; "y" would let folk walk through and other buildings go on top)
local function SolidYardmap(x, z)
	return string.rep("o", x * z)
end

local mill = Building:New{
	description			= "Windmill",
	objectName			= "building/post_mill.s3o", -- the sails face +z; the steps and tailpole reach well behind it
	script				= "Post_Mill.lua",
	-- the engine tells only wind generators about the wind (script.WindChanged). The value is the
	-- most energy it makes a second: next to nothing, and nothing in the game uses energy
	windGenerator		= 0.001,
	buildTime			= 60,
	footprintX			= 4,
	footprintZ			= 4,
	yardmap				= SolidYardmap(4, 4),
	-- worn ground: the cart apron at the door (+x), the way to the steps, and the arc behind it
	-- where the tailpole is walked round
	useBuildingGroundDecal		= true,
	buildingGroundDecalType		= "post_mill_plate.png",
	buildingGroundDecalSizeX	= 9, -- in footprint squares. It is centred on the mill, so to reach
	buildingGroundDecalSizeY	= 15, -- the end of the tailpole behind it is as long in front (and empty)
	customParams = {
		object = "producer",
		normaltex = "unittextures/post_mill_normal.png",
		costs = {
			bricks = 30,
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

local bakery = Building:New{
	description			= "Bakery",
	objectName			= "building/test.s3o",
	buildTime			= 50,
	footprintX			= 3,
	footprintZ			= 3,
	yardmap				= SolidYardmap(3, 3),
	customParams = {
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

local warehouse = Building:New{
	description			= "Warehouse",
	objectName			= "building/test.s3o",
	buildTime			= 80,
	footprintX			= 5,
	footprintZ			= 4,
	yardmap				= SolidYardmap(5, 4),
	customParams = {
		object = "warehouse",
		costs = {
			bricks = 20,
			timber = 30,
		},
		stores = {
			bricks = 200,
			timber = 200,
			wheat = 200,
			flour = 200,
			bread = 200,
		},
	},
}

return lowerkeys({
	["warehouse"] = warehouse,
	["mill"] = mill,
	["bakery"] = bakery,
})
