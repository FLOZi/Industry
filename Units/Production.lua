-- The food chain: wheat (fields, see Logistical.lua) -> flour (mill) -> bread (bakery).
--
-- A producer's customParams:
--   recipe = { inputs = {goods = amount, ...}, output = goods, amount = n, work = w }
--       one batch uses `inputs` and makes `amount` of `output` after `work` worker-ticks
--       (a tick is 10 frames; each idle worker at the building gives one per tick)
--   stores = { goods = capacity }   room for the inputs and the output
--   costs  = { goods = amount }     what the yard delivers before the building is built
--
-- PLACEHOLDER MODELS: all of these use building/test.s3o until there is real art.
-- Docs/ART.md says what a model needs to work in the engine.

-- A yardmap with every square blocked, for a footprint of x by z squares
local function SolidYardmap(x, z)
	return string.rep("y", x * z)
end

local mill = Building:New{
	description			= "Windmill",
	objectName			= "building/test.s3o",
	buildTime			= 60,
	footprintX			= 4,
	footprintZ			= 4,
	yardmap				= SolidYardmap(4, 4),
	customParams = {
		object = "producer",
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

return lowerkeys({
	["mill"] = mill,
	["bakery"] = bakery,
})
