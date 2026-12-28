-- Mile markers: West Riding cast-iron mileposts. Only the model so far. What they are for is in
-- Docs/ROADMAP.md, phase 10; how their lettering can be changed is in Docs/ART.md.
-- Not in the build menu: /luarules ind_spawn milestone [x z]

local milestone = Building:New{
	description			= "Mile Marker",
	objectName			= "building/milestone.s3o", -- half as big again as a real one. The front is +z
	buildTime			= 10,
	footprintX			= 1,
	footprintZ			= 1,
	yardmap				= "u", -- folk can walk through, nothing can be built on it
	levelGround			= false,
	maxSlope			= 30,
	collisionVolumeType	= "box",
	collisionVolumeScales	= "12 28 12",
	customParams = {
		object = "object", -- not "building": that takes two workers, and it would count as jobs to fill
		nobuild = true,
		normaltex = "unittextures/milestone_normal.png",
	},
}

return lowerkeys({
	["milestone"] = milestone,
})
