-- Folk have one of each: a first name and a surname
local SURNAMES = {
	"Adamson",
	"Burton",
	"Clarkson",
	"Faulkner",
	"Goldrick",
	"Lawrence",
	"Sheard",
	"Wilkinson",
}

local Folk_Male = Folk:New{
	description			= "Men Folk",
	--iconType			= "rifle",
	objectName			= "folk/folk_man.s3o",
	customParams = {
		normaltex = "unittextures/folk_normal.png",
		names = {
			[1] = {
				"Adam",
				"Bertrand",
				"Clarence",
				"David",
				"Edward",
				"Florian",
				"George",
				"Harrison",
				"Isembard",
				"Johnathon",
				"Karl",
				"Lawrence",
				"Merrit",
				"Nigel",
				"Oscar",
				"Phineas",
				"Raymond",
				"Sterling",
				"Thaddeus",
				"Victor",
				"Warren",
			},
			[2] = SURNAMES,
		},
	},	
}

local Folk_Female = Folk:New{
	description			= "Women Folk",
	objectName			= "folk/folk_woman.s3o",
	customParams = {
		normaltex = "unittextures/folk_normal.png",
		names = {
			[1] = {
				"Ada",
				"Betsy",
				"Charlotte",
				"Dinah",
				"Eliza",
				"Fanny",
				"Grace",
				"Hannah",
				"Isabella",
				"Jemima",
				"Keziah",
				"Lydia",
				"Martha",
				"Nancy",
				"Olive",
				"Phoebe",
				"Rachel",
				"Sarah",
				"Tabitha",
				"Violet",
				"Winifred",
			},
			[2] = SURNAMES,
		},
	},
}

local builder = Folk_Male:New{
	builder = true,
	workerTime = 1,
	terraformSpeed = 100,
	
	buildOptions = {
		"test",
		"log_buildersyard",
	},
}

local boat = Folk:New{
	objectName			= "folk/boat.s3o",
	script 				= "boat.lua",
	maxVelocity			= 1.6,
	holdSteady = true,
	isFirePlatform = true,
}

local boat2 = boat:New{
	objectName			= "folk/boat2.s3o",
	script = "",
}

return lowerkeys({
	["folk_male"] = Folk_Male,
	["folk_female"] = Folk_Female,
	["folk_builder"] = builder,
	["boat"] = boat,
	["boat2"] = boat2,
})
