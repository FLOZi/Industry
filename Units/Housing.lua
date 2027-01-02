-- Homes. A home's residents are folk units that come with it; they fetch the bread they
-- eat from bakeries (and warehouses). See LuaRules/Gadgets/settlement.lua.
--
-- customParams:
--   residents = n                   folk who live there
--   fires     = n                   how many bundles of firewood it burns while a cottage burns one (1)
--   stores    = { goods = n }       how much bread it keeps, and firewood for the hearth
--   costs     = { goods = amount }  what the yard delivers before it is built
--
-- Models (a footprint square is 16 elmos, a metre 8; see Docs/ART.md):
--   building/res_cottage.s3o   96 x 40 elmos, in a 6 x 4 footprint: a porch in front, and
--                              a lean-to behind, have the rest of it. The door faces +z.
--   building/res_weavers.s3o   112 x 40 elmos, in a 7 x 4 footprint: a porch in front, and firewood
--                              behind, have the rest of it.
--   building/res_terrace.s3o   a placeholder, 32 x 48: only half as wide and as deep as its
--                              4 x 6 footprint. No textures or UVs yet.

-- YARDMAPS. "o" is solid; "u" can be walked on but not built on ("y", which all of these had until 31 Dec 2026, lets folk walk
-- through walls and buildings go on top). With an "h" in front there are four letters to a footprint square, 8 elmos each. The first line
-- is the back (-z) and the left is -x, as seen from the front. Walls are solid; doors, two squares wide, and floors can be walked on, so
-- that folk may rest at home some day. There is one way in to each dwelling, so nobody takes a short cut through one.
-- THE OUTER WALLS HAVE TO BE TWO SQUARES THICK. The engine's pathfinder looks at every second square (PATH_NODE_SPACING), and which ones
-- depends on where the building stands: it plans a way straight through a wall of one square, and whoever takes it is stuck there.
local function SolidYardmap(x, z)
	return string.rep("o", x * z)
end

local COTTAGE_YARDMAP = "h"
	.. "oooooooooooo" -- the lean-to, whether it has one or not
	.. "oooooooooooo"
	.. "oouuuuuuuuoo"
	.. "oouuuuuuuuoo"
	.. "oouuuuuuuuoo"
	.. "ooooouuooooo" -- the door
	.. "ooooouuooooo"
	.. "uuuuuuuuuuuu" -- in front of it, or in the porch

local WEAVERS_YARDMAP = "h"
	.. "uuuuuuuuuuuuuu"
	.. "oooooooooooooo" -- (the back door is shut)
	.. "oooooooooooooo"
	.. "oouuouuuuouuoo" -- (the walls between them are one square: there is nothing to go through them for)
	.. "oouuouuuuouuoo"
	.. "oouuouuooouuoo" -- the doors: the first is by way of the porch
	.. "oouuouuooouuoo"
	.. "oouuuuuuuuuuuu" -- the porch, with its door on the right

local cottage = Building:New{
	description			= "Cottage",
	objectName			= "building/res_cottage.s3o",
	script				= "Cottage.lua",
	buildTime			= 40,
	footprintX			= 6,
	footprintZ			= 4,
	yardmap				= COTTAGE_YARDMAP,
	collisionVolumeType		= "box", -- up to the ridge: the chimneys, a porch and a lean-to stick out
	collisionVolumeScales	= "98 40 44",
	collisionVolumeOffsets	= "0 0 0", -- (from the model's middle, 20 up)
	selectionVolumeType		= "box", -- to click on: with room for a lean-to, whether it has one or not (only unsynced Lua can change it)
	selectionVolumeScales	= "104 44 56",
	selectionVolumeOffsets	= "0 0 -4",
	-- worn ground, the path to the door and (seen while it is being built) the floor
	useBuildingGroundDecal		= true,
	buildingGroundDecalType		= "res_cottage_plate.png",
	buildingGroundDecalSizeX	= 8, -- in footprint squares: a margin of 1 all round
	buildingGroundDecalSizeY	= 6,
	customParams = {
		object = "home",
		normaltex = "unittextures/town_stone_normal.png",
		uniformbin = "stonebuilding", -- each a little unlike the next (cus_defs.lua)
		residents = 4,
		costs = {
			stone = 15,
			timber = 10,
		},
		stores = {
			bread = 10,
			firewood = 8,
		},
	},
}

-- A row of three under one roof. Dear all at once, but a little cheaper for each who lives there than cottages are, and it
-- takes far less ground: 10 residents for 2.2 times a cottage's cost (FLOZi, 31 Dec 2026)
local weavers_cottages = Building:New{
	description			= "Weavers' Cottages",
	objectName			= "building/res_weavers.s3o",
	script				= "Weavers_Cottages.lua",
	buildTime			= 80,
	footprintX			= 7,
	footprintZ			= 4,
	yardmap				= WEAVERS_YARDMAP,
	collisionVolumeType		= "box", -- up to the ridge: the chimneys and the porch stick out
	collisionVolumeScales	= "114 50 44",
	collisionVolumeOffsets	= "0 -1 0", -- (from the model's middle, 26 up)
	useBuildingGroundDecal		= true,
	buildingGroundDecalType		= "res_weavers_plate.png",
	buildingGroundDecalSizeX	= 9, -- in footprint squares: a margin of 1 all round
	buildingGroundDecalSizeY	= 6,
	customParams = {
		object = "home",
		normaltex = "unittextures/town_stone_normal.png",
		uniformbin = "stonebuilding",
		residents = 10,
		fires = 2, -- three hearths, but not all of them lit all day
		costs = {
			stone = 33,
			timber = 22,
		},
		stores = {
			bread = 25,
			firewood = 16,
		},
	},
}

-- A farm: house and barn under one roof, and the anchor of its fields (Fields.lua, production_fields.lua). The barn is for show until there is
-- livestock or hay. THE MODEL IS A STAND-IN, the weavers' cottages': one of its own is to come
local laithe_house = Building:New{
	description			= "Laithe House",
	objectName			= "building/res_weavers.s3o",
	script				= "Weavers_Cottages.lua",
	buildPic			= "laithe_house.png",
	buildTime			= 70,
	footprintX			= 7,
	footprintZ			= 4,
	yardmap				= WEAVERS_YARDMAP,
	collisionVolumeType		= "box",
	collisionVolumeScales	= "114 50 44",
	collisionVolumeOffsets	= "0 -1 0",
	useBuildingGroundDecal		= true,
	buildingGroundDecalType		= "res_weavers_plate.png",
	buildingGroundDecalSizeX	= 9,
	buildingGroundDecalSizeY	= 6,
	customParams = {
		object = "home",
		normaltex = "unittextures/town_stone_normal.png",
		uniformbin = "stonebuilding",
		residents = 4,
		site = "farm", -- it is the anchor of one...
		hands = 5, -- ...which has this many places for the first field...
		morehands = 2, -- ...and for each of the others
		costs = {
			stone = 24,
			timber = 18,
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
			bricks = 20, -- cheap and quick to put up: hardly any timber, and no stone
			timber = 4,
		},
		stores = {
			bread = 20,
			firewood = 8,
		},
	},
}

return lowerkeys({
	["cottage"] = cottage,
	["weavers_cottages"] = weavers_cottages,
	["laithe_house"] = laithe_house,
	["terrace"] = terrace,
})
