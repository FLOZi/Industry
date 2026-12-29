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
	showNanoFrame		= false, -- until it is built it is a peg in the ground, drawn like anything else
	collisionVolumeType	= "box",
	collisionVolumeScales	= "16 32 16", -- roomier than the models, to be easy to click on
}

local field_gate = FieldCorner:New{
	description			= "Field Gate",
	objectName			= "building/field_gate.s3o",
	script				= "Field_Gate.lua",
	-- Room for the gate at any angle and for its swing. An odd number of squares, so that its
	-- middle, a corner of the field, is in line with the posts.
	footprintX			= 3,
	footprintZ			= 3,
	yardmap				= "uuu uuu uuu", -- folk can walk through, nothing can be built on it
	buildTime			= 10,
	customParams = {
		object = "postfield",
		normaltex = "unittextures/field_gate_normal.png",
		costs = {
			timber = 2,
		},
	},
}

local field_post = FieldCorner:New{
	description			= "Field Post",
	objectName			= "building/field_post.s3o",
	script				= "Field_Post.lua",
	-- Folk can walk through, as they can through the fence on either side, and nothing can be built
	-- on it. When it was solid ("o") they got caught on it.
	yardmap				= "u",
	buildingMask		= 0, -- can go on a field, where buildings can't: see production_fields.lua
	buildTime			= 5,
	customParams = {
		object = "fieldpost",
		partof = "field_gate", -- chosen from the gate's menu, and joins its field
		normaltex = "unittextures/field_post_normal.png",
		costs = {
			timber = 1,
		},
	},
}

return lowerkeys({
	["field_gate"] = field_gate,
	["field_post"] = field_post,
})
