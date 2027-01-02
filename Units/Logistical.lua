-- WALLS FOR THE YARD, FOR WHEN THE ENGINE IS UPDATED. In 2026.09.02 a building that builds and has a yardmap IS a factory, which queues what it
-- is asked for with no say in where: so the yard has no yardmap, and folk walk through its fence. Later engines read isFactory = false
-- from the unitdef. Once the game runs on one that does, set this to true and test it: the list is in Docs/ROADMAP.md (Builder's yard).
local ENGINE_READS_ISFACTORY = false
-- 8 elmos to a letter, as the homes have it (see Units/Housing.lua): the fence, two squares thick, with the gateway in front, and the shed on
-- the left. They are at B and X0 to Z1 in Tools/art/yard/build.py.
local YARD_YARDMAP = "h"
	.. "oooooooooooooo"
	.. "oooooooooooooo"
	.. "oouuuuuuuuuuoo"
	.. "oouuuuuuuuuuoo"
	.. "oooooouuuuuuoo" -- the shed
	.. "oooooouuuuuuoo"
	.. "oooooouuuuuuoo"
	.. "oooooouuuuuuoo"
	.. "oooooouuuuuuoo"
	.. "oooooouuuuuuoo"
	.. "oooooouuuuuuoo"
	.. "oouuuuuuuuuuoo"
	.. "oooooooouuuooo" -- the gateway
	.. "oooooooouuuooo"

local log_buildersyard = Yard:New{
	description			= "Builder's Yard",
	objectName			= "building/log_buildersyard.s3o",
	script				= "Builders_Yard.lua", -- shows its stock as piles of bricks and timber
	builddistance		= 9999999999999,
	isFactory			= false,
	yardmap				= ENGINE_READS_ISFACTORY and YARD_YARDMAP or nil,
	buildTime			= 100,
	customParams = {
		normaltex = "unittextures/log_buildersyard_normal.png",
		costs = {
			stone = 100,
			timber = 100,
		},
		stores = {
			stone = 500,
			bricks = 500,
			timber = 500,
		},
		-- its porter fetches these until there is this much (and enough for its sites besides)
		keeps = {
			stone = 100,
			bricks = 100,
			timber = 100,
		},
		walled = ENGINE_READS_ISFACTORY or nil, -- it has that yardmap (Scripts/Building.lua, cmd_deliver.lua)
		cart = 3, -- its porter has a hand cart, which takes this many times what folk carry
	},	
}

local test = Yard:New{
	description			= "Test Unit",
	objectName			= "building/test.s3o",
	buildTime			= 100,
	yardmap = [[yy
				yy]],
	footprintX = 2,
	footprintZ = 2,
	customParams = {
		nobuild = true,
		costs = {
			bricks = 10,
			--timber = 5,
		},
	},	
}
local test2 = test:New{
	description			= "Big Test Unit",
	objectName			= "building/test2.s3o",
	footprintX = 20,
	footprintZ = 10,
	yardmap = [[yyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyy]],
	customParams = {
		nobuild = true,
	},
}

local aqueduct = Yard:New{
	objectName			= "building/aqueduct.s3o",
	footprintX = 3,
	footprintZ = 10,
	flattenGround = false,
	customParams = {
		nobuild = true,
	}
}

local returnable = {
	["log_buildersyard"] = log_buildersyard,
	["test"] = test,
	["test2"] = test2,
	["aqueduct"] = aqueduct,
}
local fields = {}
for j = 1, 6 do
	local i = 2 ^ j
	local yard = ""
	for k = 1, i*i do
		yard = yard .. "y"
	end
	fields[i] = Yard:New{
		footprintX = i,
		footprintZ = i,
		yardmap = yard,
		objectName			= "building/empty.s3o",
		useBuildingGroundDecal  = true,
		buildingGroundDecalType = "field.jpg",
		buildingGroundDecalSizeX = i,
		buildingGroundDecalSizeY = i,
		buildTime = i,
		customParams = {
			object = "field",
			costs = {
				bricks = i,
				--timber = i,
			},
			stores = {
				wheat = i * i, -- one per square
			},
		},
	}
	--returnable["field_" .. i] = fields[i]
end
	
return lowerkeys(returnable)
