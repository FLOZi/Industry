-- Mile markers: West Riding cast-iron mileposts. Where newcomers arrive, and later how
-- we trade with other towns: LuaRules/Gadgets/settlement_milestones.lua, and Docs/ROADMAP.md.
-- Not in the build menu: /luarules ind_spawn milestone [x z]

local milestone = Building:New{
	description			= "Mile Marker",
	script				= "Milestone.lua",
	objectName			= "building/milestone.s3o", -- half as big again as a real one. The front is +z
	buildTime			= 10,
	footprintX			= 1,
	footprintZ			= 1,
	yardmap				= "u", -- folk can walk through, nothing can be built on it
	levelGround			= false,
	maxSlope			= 30,
	-- a verge of long grass and road stone
	useBuildingGroundDecal		= true,
	buildingGroundDecalType		= "milestone_plate.png",
	buildingGroundDecalSizeX	= 3,
	buildingGroundDecalSizeY	= 3,
	collisionVolumeType	= "box",
	collisionVolumeScales	= "12 28 12",
	customParams = {
		object = "milestone", -- LuaRules/Gadgets/settlement_milestones.lua
		-- Towns are named from these, one of each: the makings of real West Riding names
		names = {
			[1] = {
				"Al", "Bat", "Bing", "Brad", "Brig", "Castle", "Cleck", "Dews", "El", "Far", "Feather",
				"Gar", "Guise", "Ha", "Hali", "Heb", "Heckmond", "Hems", "Holm", "Horb", "Hudders", "Ilk",
				"Keigh", "Kirk", "Knotting", "Liver", "Lud", "Mars", "Mir", "Mor", "Norman", "Oss", "Ot",
				"Oul", "Ponte", "Rip", "Roth", "Ship", "Slaith", "Sower", "Stan", "Tod", "Wake", "Wether",
			},
			[2] = {
				"bury", "by", "dale", "den", "field", "firth", "ford", "forth", "gate", "heaton", "holme",
				"house", "ley", "royd", "sedge", "shaw", "stone", "thwaite", "ton", "well", "wick", "wike",
				"worth",
			},
		},
		nobuild = true,
		normaltex = "unittextures/milestone_normal.png",
	},
}

return lowerkeys({
	["milestone"] = milestone,
})
