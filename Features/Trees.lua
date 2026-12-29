-- For coppices: see LuaRules/Gadgets/production_woodland.lua. The trees themselves are the map's.
-- PLACEHOLDERS until there is art: a fence stake, and the test model.

return {
	-- Where a tree has been felled, or one has been planted, until it has grown
	coppice_stool = {
		description		= "Young tree",
		object			= "building/fence_stake.s3o",
		footprintX		= 1,
		footprintZ		= 1,
		blocking		= false,
		collisionVolumeType		= "cylY", -- (as fence_stake has)
		collisionVolumeScales	= "2 11 2",
		collisionVolumeOffsets	= "0 0 0",
		upright			= true,
		noselect		= true,
		indestructible	= true,
		reclaimable		= false,
		damage			= 100,
		customParams = {
			uniformbin = "fence", -- (it uses the fence's textures as well)
			normaltex = "unittextures/field_gate_normal.png",
		},
	},
	-- What is planted on a map with no trees to copy
	coppice_tree = {
		description		= "Tree",
		object			= "building/test.s3o",
		footprintX		= 1,
		footprintZ		= 1,
		blocking		= true,
		collisionVolumeType		= "box",
		collisionVolumeScales	= "16 80 16",
		collisionVolumeOffsets	= "0 40 0", -- (the model's middle is at its foot)
		upright			= true,
		indestructible	= true,
		reclaimable		= false,
		damage			= 100,
	},
}
