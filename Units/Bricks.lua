-- Bricks: clay (dug in a pit) -> formed bricks (brick press) -> dried bricks (drying yard) -> bricks (clamp), a composite
-- site. The press is the anchor: markers round some clay say where its folk may dig. See
-- LuaRules/Gadgets/production_works_bricks.lua, and Production.lua for what the customParams mean.
--
-- Nothing here is made of bricks but the kiln, which only does what the clamp does better: a town that has run out of
-- them has to be able to begin again.
--
-- The models and the picture they share are made by Tools/art/bricks/. What is in store is seen, a piece for each.

local function SolidYardmap(x, z)
	return string.rep("o", x * z)
end

local REACH = 40 -- squares from the press to its markers

-- What the four buildings have in common. height: of the model, and middle: how high up its middle is (build.py has it)
local function Works(name, x, z, height, middle, t)
	t.objectName				= "building/" .. name .. ".s3o"
	t.footprintX				= x
	t.footprintZ				= z
	t.yardmap					= SolidYardmap(x, z)
	t.collisionVolumeType		= "box"
	t.collisionVolumeScales		= string.format("%d %d %d", x * 16, height, z * 16)
	t.collisionVolumeOffsets	= string.format("0 %.1f 0", height / 2 - middle)
	t.useBuildingGroundDecal	= true
	t.buildingGroundDecalType	= name .. "_plate.png"
	t.buildingGroundDecalSizeX	= x + 1 -- in footprint squares, centred on the footprint
	t.buildingGroundDecalSizeY	= z + 1
	t.customParams.normaltex	= "unittextures/brick_works_normal.png"
	return Building:New(t)
end

-- Wide enough for a horse to go round the pug mill, some day, and for an engine and its chimney
local brick_press = Works("brick_press", 8, 5, 32, 14, {
	description			= "Brick Press",
	script				= "Brick_Press.lua",
	buildPic			= "brick_press.png",
	buildTime			= 40,
	-- those who work here stand in it (stations, below), turned as their pieces are, and outlive it
	holdSteady			= true,
	releaseHeld			= true,
	customParams = {
		object = "brickpress",
		areas = 2, -- at most, of ground marked out for it (production_areas.lua)
		geology = "clay", -- shown while it is placed (world_geology.lua)...
		geologyreach = REACH, -- ...and whether there is any near enough
		-- where they are seen at work, the first one first (production_stations.lua, and Brick_Press.lua)
		stations = {
			{ at = "moulder", pose = "mould" },
			{ at = "presser", pose = "lever" },
			{ at = "pugman", pose = "push_west" },
		},
		maxworkers = 5, -- three at the press, and two to dig and carry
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
			work = 45, -- (shared by the three)
		},
	},
})

local clay_marker = Building:New{
	description			= "Clay Pit Marker",
	objectName			= "building/field_post.s3o",
	buildPic			= "clay_marker.png",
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
		corner = true, -- of an area: it can stand on a road (gui_site_parts.lua)
		normaltex = "unittextures/field_post_normal.png",
		geology = "clay",
		partof = "brick_press",
		within = REACH,
		nobuild = true,
	},
}

local drying_yard = Works("drying_yard", 6, 4, 28, 12, {
	description			= "Drying Yard",
	buildPic			= "drying_yard.png",
	script				= "Drying_Yard.lua",
	buildTime			= 20,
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
})

local clamp = Works("brick_clamp", 4, 4, 20, 10, {
	description			= "Brick Clamp",
	buildPic			= "clamp.png",
	script				= "Clamp.lua",
	buildTime			= 10,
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
})

-- Twice the batch in two thirds of the time, for a third more fuel, and hardly any spoilt. A Scotch kiln: thick walls, open at the
-- top, with fire-holes along both sides
local brick_kiln = Works("brick_kiln", 6, 4, 32, 16, {
	description			= "Brick Kiln",
	buildPic			= "brick_kiln.png",
	script				= "Clamp.lua",
	buildTime			= 60,
	buildingMask		= 0,
	customParams = {
		object = "clamp", -- it is worked in the same way
		partof = "brick_press",
		within = 16,
		max = 2,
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
})

return lowerkeys({
	["brick_press"] = brick_press,
	["clay_marker"] = clay_marker,
	["drying_yard"] = drying_yard,
	["clamp"] = clamp,
	["brick_kiln"] = brick_kiln,
})
