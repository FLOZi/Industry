-- The harvest as it stands in a field: a sheaf where it was bound, and stooks of two to ten of them. Put there and taken away by
-- LuaRules/Includes/stooks.lua. They block nobody, and are only to be looked at: the wheat itself is in the field's store.
-- The models are made by Tools/art/crops/sheaves.py.
local featureDefs = {}

local function Standing(model, description, high, lies)
	featureDefs[model] = {
		description		= description,
		object			= "building/" .. model .. ".s3o",
		footprintX		= 1,
		footprintZ		= 1,
		blocking		= false,
		collisionVolumeType		= "box",
		collisionVolumeScales	= lies and "10 2 3" or ("10 " .. high .. " 14"),
		collisionVolumeOffsets	= "0 0 0",
		upright			= not lies, -- one that lies follows the ground
		noselect		= true,
		indestructible	= true,
		reclaimable		= false,
		damage			= 100,
		customParams = {
			stook = 1,
			treeshader = "yes", uniformbin = "treestill", -- the ears are cut out, and it does not sway (LuaRules/Configs/cus_defs.lua)
			normaltex = "unittextures/stook_wheat_normal.png",
		},
	}
end

Standing("sheaf_wheat", "Sheaf of wheat", 2, true)
for many = 2, 10, 2 do Standing("stook_wheat_" .. many, "Stook of wheat", 10) end

return featureDefs
