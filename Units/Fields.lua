-- Fields fenced off by posts. The gate is the field itself (goods come and go through
-- it) and one corner of its outline; each post is another corner. See
-- LuaRules/Gadgets/production_fields.lua

-- Anything that stands at a corner of a field
local FieldCorner = Building:New{
	footprintX			= 1,
	footprintZ			= 1,
	levelGround			= false,
	maxSlope			= 30,
	maxDamage			= 500,
	collisionVolumeType	= "box",
	collisionVolumeScales	= "16 32 16", -- the models are empty: this is what can be clicked on
}

local field_gate = FieldCorner:New{
	description			= "Field Gate",
	objectName			= "building/empty.s3o", -- TODO: needs a field gate model
	yardmap				= "u", -- folk can walk through, nothing can be built on it
	buildTime			= 10,
	customParams = {
		object = "postfield",
		costs = {
			timber = 2,
		},
	},
}

local field_post = FieldCorner:New{
	description			= "Field Post",
	objectName			= "building/empty.s3o", -- TODO: needs a field post model
	yardmap				= "o",
	buildingMask		= 0, -- can go on a field, where buildings can't: see production_fields.lua
	buildTime			= 5,
	customParams = {
		object = "fieldpost",
		costs = {
			timber = 1,
		},
	},
}

return lowerkeys({
	["field_gate"] = field_gate,
	["field_post"] = field_post,
})
