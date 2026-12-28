-- Fences: stakes, and rails from each to the next. Put up round fields by
-- LuaRules/Includes/fence.lua. They only look like a fence: folk can walk through them.
--
-- The rails run along the front (+z) of their model. A model can't be stretched, so there is
-- one for every 2 elmos of length and the fence uses whichever fits: fence_rails_04,
-- fence_rails_06 ... fence_rails_32.

local SHORTEST, LONGEST, STEP = 4, 32, 2 -- the same as in fence.lua

local function FencePart(name)
	return {
		description		= "Fence",
		object			= "building/" .. name .. ".s3o",
		footprintX		= 1,
		footprintZ		= 1,
		blocking		= false,
		upright			= true, -- or the engine would tilt it to match the ground
		noselect		= true,
		indestructible	= true,
		reclaimable		= false,
		damage			= 100,
		customParams = {
			fence = 1,
			uniformbin = "fence", -- LuaRules/Configs/cus_defs.lua
			normaltex = "unittextures/field_gate_normal.png", -- (they use the gate's textures)
		},
	}
end

local featureDefs = {
	fence_stake = FencePart("fence_stake"),
}
for length = SHORTEST, LONGEST, STEP do
	local name = string.format("fence_rails_%02d", length)
	featureDefs[name] = FencePart(name)
end

return featureDefs
