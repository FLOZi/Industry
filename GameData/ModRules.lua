--Wiki: http://springrts.com/wiki/Modrules.lua

local modRules = {
	construction = {
		constructiondecay = false,
	},
	--[[ Example:
	flankingBonus = {
		defaultMode					=	0,
	},
	experience = {
		powerScale					=	1.5,
		healthScale					=	1.5,
		reloadScale					=	1.5,
		experienceMult			=	1.25,
	},
	sensors = {
		los = {
			losMipLevel				=	3,
			airMipLevel				=	5,
		},
	},
	nanospray = {
		allow_team_colours	=	false,
	},--]]
	system = {
		pathFinderSystem = 0,
	},
}

return modRules