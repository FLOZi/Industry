-- Fences: stakes, and rails from each to the next. Put up round fields by
-- LuaRules/Includes/fence.lua. They only look like a fence: folk can walk through them.
--
-- The rails run along the front (+z) of their model. A model can't be stretched, so there is
-- one for every 2 elmos of length and the fence uses whichever fits: fence_rails_04,
-- fence_rails_06 ... fence_rails_32.

local SHORTEST, LONGEST, STEP = 4, 32, 2 -- the same as in fence.lua

-- volume: {type, scales, offsets} of the collision volume, which fits the model. (Without one the
-- engine uses a sphere round the whole model: 36 elmos in radius for the longest rails.)
local function FencePart(name, volume)
	return {
		description		= "Fence",
		object			= "building/" .. name .. ".s3o",
		footprintX		= 1,
		footprintZ		= 1,
		blocking		= false,
		collisionVolumeType		= volume[1],
		collisionVolumeScales	= volume[2],
		collisionVolumeOffsets	= volume[3], -- from the model's middle, 5.5 up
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
	fence_stake = FencePart("fence_stake", { "cylY", "2 11 2", "0 0 0" }),
}
for length = SHORTEST, LONGEST, STEP do
	local name = string.format("fence_rails_%02d", length)
	-- (they start at the stake, and go 0.8 past it at both ends)
	featureDefs[name] = FencePart(name, { "box", string.format("2.4 7.2 %.1f", length + 1.6), string.format("0 0.5 %d", length / 2) })
end

return featureDefs
