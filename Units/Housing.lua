-- Homes. A home's residents are folk units that come with it; they fetch the bread they
-- eat from bakeries (and warehouses). See LuaRules/Gadgets/settlement.lua.
--
-- customParams:
--   residents = n                   folk who live there
--   stores    = { bread = n }       how much bread it keeps
--   costs     = { goods = amount }  what the yard delivers before it is built
--
-- PLACEHOLDER MODELS: building/test.s3o. See Docs/ART.md.

local function SolidYardmap(x, z)
	return string.rep("y", x * z)
end

local cottage = Building:New{
	description			= "Cottage",
	objectName			= "building/test.s3o",
	buildTime			= 40,
	footprintX			= 3,
	footprintZ			= 3,
	yardmap				= SolidYardmap(3, 3),
	customParams = {
		object = "home",
		residents = 2,
		costs = {
			bricks = 15,
			timber = 10,
		},
		stores = {
			bread = 10,
		},
	},
}

local terrace = Building:New{
	description			= "Terrace",
	objectName			= "building/test.s3o",
	buildTime			= 70,
	footprintX			= 5,
	footprintZ			= 3,
	yardmap				= SolidYardmap(5, 3),
	customParams = {
		object = "home",
		residents = 4,
		costs = {
			bricks = 30,
			timber = 20,
		},
		stores = {
			bread = 20,
		},
	},
}

return lowerkeys({
	["cottage"] = cottage,
	["terrace"] = terrace,
})
