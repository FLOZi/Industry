-- Folk ----
-- Road speeds are scaled so that none is above 1.0 (LuaRules/Includes/roadgrades.lua): the folk's speed on
-- bare ground stays 0.6 elmos a frame, from a maxVelocity that many times larger
local RoadGrades = VFS.Include("LuaRules/Includes/roadgrades.lua", nil, VFS.ZIP)
local WALK = 0.6 -- elmos a frame on bare ground: 2.2 m/s, a brisk walk. Their steps keep to it (Scripts/Folk.lua)

local Folk = Unit:New{
	airSightDistance	= 2000,
	acceleration		= 0.375,
	brakeRate			= 0.9,
	buildCostMetal		= 65, -- used only for power XP calcs
	canMove				= true,
	category			= "FOLK",
	--corpse				= "<SIDE>soldier_dead",
	footprintX			= 1,
	footprintZ			= 1,
	mass				= 50,
	maxDamage			= 100, -- default only, <SIDE>Folk.lua should overwrite
	maxVelocity			= WALK * RoadGrades.FASTEST, -- (on ground of speed 1 / FASTEST: WALK)
	movementClass		= "folk",
	radardistance		= 650,
	repairable			= false,
	script				= "Folk.lua",
	seismicDistance		= 1400,
	seismicSignature	= 0, -- required, not default
	sightDistance		= 650,
	stealth				= true,
	turnRate			= 1010,
	upright				= true,
	
	customParams = {
		groundspeedmod		= RoadGrades.SCALE, -- the speed of bare ground (maxVelocity x this = WALK): what the scripts and reports compare with
		carryweight			= 5, -- see goods.lua: one brick or plank, 2 wheat or flour, 5 bread
		--soundcategory 		= "<SIDE>/Folk",
	},
}


return {
	Folk = Folk,
	-- Basic Types
}
