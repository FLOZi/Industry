-- Folk ----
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
	maxVelocity			= 0.6, -- 2.2 m/s: a brisk walk. Their steps keep to it (Scripts/Folk.lua)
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
		carryweight			= 5, -- see goods.lua: one brick or plank, 2 wheat or flour, 5 bread
		--soundcategory 		= "<SIDE>/Folk",
	},
}


return {
	Folk = Folk,
	-- Basic Types
}
