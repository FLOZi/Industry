-- The trees: tree_<kind>_<stage>_<1 or 2>, for the kinds in LuaRules/Configs/trees.lua. A map's own are replaced
-- with these when a game starts (LuaRules/Gadgets/map_trees.lua), and coppices grow them (production_woodland.lua).
-- The models and their picture are made by Tools/art/trees.
local KINDS = VFS.Include("LuaRules/Configs/trees.lua")

-- stage = { model, what it is called, blocking, how much of its full height }
local STAGES = {
	-- these two stand on the map, and can be felled
	mature	= { "mature", "", true, 1 },
	pole	= { "pole", "", true, 0.76 },
	-- and these are only seen in a coppice
	sapling		= { "sapling", "Young ", false, 0.21 },
	regrowth	= { "regrowth", "Young ", false, 0.21 }, -- a sapling, beside the stump of the one before
	young		= { "young", "Young ", false, 0.46 },
	growing		= { "pole", "Growing ", false, 0.76 }, -- looks like the pole, but is not ready
}
-- and these where it is coppiced for firewood (the kinds that will grow again from the stool). The height is of
-- its poles when they are ready to cut
local COPPICED = {
	stool	= { "stool", "Stool of ", false, 0.06 },
	shoots	= { "coppice_1", "Coppiced ", false, 0.3 },
	regrown	= { "coppice_2", "Coppiced ", false, 0.64 },
	coppice	= { "coppice_3", "Coppiced ", true, 1 },
}
local NAMES = { pine = "Scots pine" }

local featureDefs = {}

local function Tree(name, model, description, blocking, trunk, height)
	local thick = math.max(trunk * 2, 4)
	featureDefs[name] = {
		description		= description,
		object			= "trees/" .. model .. ".s3o",
		footprintX		= 1,
		footprintZ		= 1,
		blocking		= blocking or false,
		-- only the trunk, so that nobody is caught on the leaves
		collisionVolumeType		= "cylY",
		collisionVolumeScales	= string.format("%.1f %.1f %.1f", thick, height, thick),
		collisionVolumeOffsets	= "0 0 0",
		upright			= true, -- or the engine would tilt it to match the ground
		noselect		= true,
		indestructible	= true,
		reclaimable		= false,
		damage			= 100,
		customParams = {
			treeshader = "yes", -- leaves are cut out, and it sways (cus_gl4.lua)
			normaltex = "unittextures/trees_normal.png",
		},
	}
	return featureDefs[name]
end

for kind, size in pairs(KINDS) do
	local called = NAMES[kind] or kind
	for stage, s in pairs(STAGES) do
		for i = 1, 2 do
			local description = (s[2] .. called):gsub("^%l", string.upper)
			Tree("tree_" .. kind .. "_" .. stage .. "_" .. i, kind .. "_" .. s[1] .. "_" .. i, description, s[3], size.trunk * s[4], size.height * s[4])
		end
	end
	if size.poles then
		for stage, s in pairs(COPPICED) do
			for i = 1, 2 do
				Tree("tree_" .. kind .. "_" .. stage .. "_" .. i, kind .. "_" .. s[1] .. "_" .. i, s[2] .. called, s[3], size.trunk, size.poles * s[4])
			end
		end
	end
	local felled = Tree("tree_" .. kind .. "_felled", kind .. "_felled", "Felled " .. called, false, size.trunk, 8)
	felled.upright = false -- it lies as the ground does
	felled.customParams.uniformbin = "treestill" -- and does not sway (cus_defs.lua)
end

return featureDefs
