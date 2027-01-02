-- Timber: logs (coppice) -> timber (saw pit), a composite site. The woodman's shelter is the
-- anchor: markers put round the trees say which are its to fell, and a saw pit beside it makes
-- timber of the logs. A log stack and a drying shed hold more of each than those two have room for. See LuaRules/Gadgets/production_woodland.lua, and Production.lua for what
-- the customParams mean. The two buildings share one picture, timber_works.png (Tools/art/timber).

-- A yardmap with every square blocked, for a footprint of x by z squares
local function SolidYardmap(x, z)
	return string.rep("o", x * z)
end

local woodmans_shelter = Building:New{
	description			= "Woodman's Shelter",
	objectName			= "building/woodmans_shelter.s3o",
	script				= "Woodmans_Shelter.lua",
	buildTime			= 30,
	footprintX			= 8,
	footprintZ			= 4,
	yardmap				= SolidYardmap(8, 4),
	collisionVolumeType		= "box",
	collisionVolumeScales	= "128 36 64",
	collisionVolumeOffsets	= "0 2 0", -- (from the model's middle, 13 up)
	-- trodden earth, bark and chips
	useBuildingGroundDecal		= true,
	buildingGroundDecalType		= "woodmans_shelter_plate.png",
	buildingGroundDecalSizeX	= 9, -- in footprint squares, centred on the footprint
	buildingGroundDecalSizeY	= 5,
	customParams = {
		normaltex = "unittextures/timber_works_normal.png",
		object = "coppice",
		areas = 3, -- at most, of ground marked out for it (production_areas.lua)
		costs = {
			timber = 8,
		},
		stores = {
			logs = 30,
			firewood = 30,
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
		corner = true, -- of an area: it can stand on a road (gui_site_parts.lua)
		normaltex = "unittextures/field_post_normal.png",
		partof = "woodmans_shelter",
		within = 40, -- squares from the shelter
		nobuild = true,
	},
}

local saw_pit = Building:New{
	description			= "Saw Pit",
	objectName			= "building/saw_pit.s3o",
	script				= "Saw_Pit.lua",
	buildTime			= 40,
	footprintX			= 6,
	footprintZ			= 4,
	yardmap				= SolidYardmap(6, 4),
	collisionVolumeType		= "box",
	collisionVolumeScales	= "96 36 64",
	collisionVolumeOffsets	= "0 2 0", -- (from the model's middle, 13 up)
	-- trodden earth and sawdust
	useBuildingGroundDecal		= true,
	buildingGroundDecalType		= "saw_pit_plate.png",
	buildingGroundDecalSizeX	= 7, -- in footprint squares, centred on the footprint
	buildingGroundDecalSizeY	= 5,
	-- its sawyers stand in it (stations, below), turned as their pieces are, and outlive it
	holdSteady			= true,
	releaseHeld			= true,
	buildingMask		= 0, -- it can go in among the trees
	customParams = {
		object = "workpart",
		normaltex = "unittextures/timber_works_normal.png",
		-- where the two sawyers are seen at work, the first one first (production_stations.lua)
		stations = {
			{ at = "sawyer", pose = "saw" },
			{ at = "pitman", pose = "pit" },
		},
		maxworkers = 3, -- the third is to fetch and carry, so that both can stay at the saw
		partof = "woodmans_shelter",
		within = 12,
		max = 2,
		nobuild = true,
		costs = {
			stone = 5,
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

-- Stores for the site, over and above what the shelter and the pit hold (StorePart in
-- production_sites.lua). One of each: it is a small yard, for local needs. What is in them is seen: Log_Stack.lua, Drying_Shed.lua, Wood_Store.lua.
-- height: of the model, which has its middle a third of the way up. Its ground is a square wider than it is, each way
local function Store(description, name, script, x, z, height, buildTime, timber, stores)
	return Building:New{
		description			= description,
		objectName			= "building/" .. name .. ".s3o",
		script				= script,
		buildTime			= buildTime,
		footprintX			= x,
		footprintZ			= z,
		yardmap				= SolidYardmap(x, z),
		collisionVolumeType		= "box",
		collisionVolumeScales	= (x * 16) .. " " .. height .. " " .. (z * 16),
		collisionVolumeOffsets	= string.format("0 %.1f 0", height / 6),
		useBuildingGroundDecal		= true,
		buildingGroundDecalType		= name .. "_plate.png",
		buildingGroundDecalSizeX	= x + 1, -- in footprint squares, centred on the footprint
		buildingGroundDecalSizeY	= z + 1,
		buildingMask		= 0, -- it can go in among the trees
		customParams = {
			object = "storepart",
			normaltex = "unittextures/timber_works_normal.png",
			partof = "woodmans_shelter",
			within = 12,
			max = 1,
			nobuild = true,
			costs = {
				timber = timber,
			},
			stores = stores,
		},
	}
end

local log_stack = Store("Log Stack", "log_stack", "Log_Stack.lua", 4, 2, 18, 10, 2, { logs = 60 })
local drying_shed = Store("Drying Shed", "drying_shed", "Drying_Shed.lua", 6, 4, 40, 30, 10, { timber = 60 })
local wood_store = Store("Wood Store", "wood_store", "Wood_Store.lua", 4, 2, 24, 30, 10, { firewood = 90 })

return lowerkeys({
	["wood_store"] = wood_store,
	["log_stack"] = log_stack,
	["drying_shed"] = drying_shed,
	["woodmans_shelter"] = woodmans_shelter,
	["coppice_marker"] = coppice_marker,
	["saw_pit"] = saw_pit,
})
