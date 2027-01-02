-- What folk cannot walk through where the engine's own way to say so (a yardmap) won't do: a block of 16 x 16 elmos with
-- nothing to see. LuaRules/Includes/walls.lua puts them where a unitdef's customParams.walls says.
return {
	wall_block = {
		description		= "",
		-- (no object: the engine has features without a model, and draws nothing for them)
		footprintX		= 1,
		footprintZ		= 1,
		blocking		= true,
		crushResistance	= 100000, -- (or whoever is heavy enough walks through it)
		mass			= 100000,
		collisionVolumeType		= "box",
		collisionVolumeScales	= "1 1 1", -- (nothing to point at)
		upright			= true,
		noselect		= true,
		indestructible	= true,
		reclaimable		= false, -- (or buildings could be placed on it)
		damage			= 100000,
		customParams = {
			walls = 1,
		},
	},
}
