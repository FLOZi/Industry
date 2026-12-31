-- Homes. A home's residents are folk units that come with it; they fetch the bread they
-- eat from bakeries (and warehouses). See LuaRules/Gadgets/settlement.lua.
--
-- customParams:
--   residents = n                   folk who live there
--   stores    = { goods = n }       how much bread it keeps, and firewood for the hearth
--   costs     = { goods = amount }  what the yard delivers before it is built
--
-- Models (a footprint square is 16 elmos, a metre 8; see Docs/ART.md):
--   building/res_cottage.s3o   96 x 48 elmos, all of its 6 x 3 footprint. The door faces +z.
--   building/res_terrace.s3o   a placeholder, 32 x 48: only half as wide and as deep as its
--                              4 x 6 footprint. No textures or UVs yet.

local function SolidYardmap(x, z)
	return string.rep("y", x * z)
end

local cottage = Building:New{
	description			= "Cottage",
	objectName			= "building/res_cottage.s3o",
	script				= "Cottage.lua",
	buildTime			= 40,
	footprintX			= 6,
	footprintZ			= 3,
	yardmap				= SolidYardmap(6, 3),
	collisionVolumeType		= "box", -- up to the ridge: the chimneys and a porch stick out
	collisionVolumeScales	= "98 40 44",
	collisionVolumeOffsets	= "0 0 0", -- (from the model's middle, 20 up)
	-- worn ground, the path to the door and (seen while it is being built) the floor
	useBuildingGroundDecal		= true,
	buildingGroundDecalType		= "res_cottage_plate.png",
	buildingGroundDecalSizeX	= 8, -- in footprint squares: a margin of 1 at the ends and 1.5 front and back
	buildingGroundDecalSizeY	= 6,
	customParams = {
		object = "home",
		normaltex = "unittextures/town_stone_normal.png",
		uniformbin = "stonebuilding", -- each a little unlike the next (cus_defs.lua)
		residents = 4,
		costs = {
			bricks = 15,
			timber = 10,
		},
		stores = {
			bread = 10,
			firewood = 8,
		},
	},
}

local terrace = Building:New{
	description			= "Terrace",
	objectName			= "building/res_terrace.s3o",
	buildTime			= 70,
	footprintX			= 4,
	footprintZ			= 6,
	yardmap				= SolidYardmap(4, 6),
	customParams = {
		object = "home",
		residents = 4,
		costs = {
			bricks = 30,
			timber = 20,
		},
		stores = {
			bread = 20,
			firewood = 8,
		},
	},
}

return lowerkeys({
	["cottage"] = cottage,
	["terrace"] = terrace,
})
