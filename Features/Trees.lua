-- The trees: tree_<kind>_<stage>_<1 or 2>, for the kinds in LuaRules/Configs/trees.lua. A map's own are replaced
-- with these when a game starts (LuaRules/Gadgets/map_trees.lua), and coppices grow them (production_woodland.lua).
-- The models and their picture are made by Tools/art/trees.
local KINDS = VFS.Include("LuaRules/Configs/trees.lua")

-- stage = { model, what it is called (seen when it is pointed at), blocking, how much of its full height }
local STAGES = {
	-- these two stand on the map, and can be felled
	mature	= { "mature", "%s", true, 1 },
	pole	= { "pole", "%s", true, 0.76 },
	-- and these are only seen in a coppice
	sapling		= { "sapling", "%s sapling", false, 0.21 },
	young		= { "young", "Young %s", false, 0.46 },
	growing		= { "pole", "Young %s", false, 0.76 }, -- looks like the pole, but is not ready
}
-- and these where it is coppiced for firewood (the kinds that will grow again from the stool). The height is of
-- its poles when they are ready to cut
local COPPICED = {
	stool	= { "stool", "%s stool", false, 0.06 },
	shoots	= { "coppice_1", "%s coppice", false, 0.3 },
	regrown	= { "coppice_2", "%s coppice", false, 0.64 },
	coppice	= { "coppice_3", "%s coppice", true, 1 },
}
local NAMES = { pine = "Scots pine" }

-- "%s sapling", "oak" to "Oak sapling"
local function Called(pattern, kind)
	return (pattern:format(NAMES[kind] or kind):gsub("^%l", string.upper))
end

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
		-- a click goes through it, to the folk behind. The engine doesn't tell what is pointed at either, then:
		-- the info panel finds trees for itself, by tipheight and tipradius
		noselect		= true,
		indestructible	= true,
		reclaimable		= false,
		damage			= 100,
		customParams = {
			treeshader = "yes", -- leaves are cut out, and it sways (cus_gl4.lua)
			normaltex = "unittextures/trees_normal.png",
			-- how much of it can be pointed at, to see its name: most of the leaves, not only the trunk
			tipheight = height,
			tipradius = math.max(height * 0.3, thick, 5),
		},
	}
	return featureDefs[name]
end

for kind, size in pairs(KINDS) do
	for stage, s in pairs(STAGES) do
		for i = 1, 2 do
			Tree("tree_" .. kind .. "_" .. stage .. "_" .. i, kind .. "_" .. s[1] .. "_" .. i, Called(s[2], kind), s[3], size.trunk * s[4], size.height * s[4])
		end
	end
	if size.poles then
		for stage, s in pairs(COPPICED) do
			for i = 1, 2 do
				Tree("tree_" .. kind .. "_" .. stage .. "_" .. i, kind .. "_" .. s[1] .. "_" .. i, Called(s[2], kind), s[3], size.trunk, size.poles * s[4])
			end
		end
		-- there is nothing left on it for the wind to move (cus_defs.lua)
		for i = 1, 2 do featureDefs["tree_" .. kind .. "_stool_" .. i].customParams.uniformbin = "treestill" end
	end
	-- where one was felled, with a sapling beside it for a while. A feature of its own, so that it keeps still
	for i = 1, 2 do
		local stump = Tree("tree_" .. kind .. "_stump_" .. i, kind .. "_stump_" .. i, Called("%s stump", kind), false, size.trunk, 3.2)
		stump.customParams.uniformbin = "treestill"
	end
	local felled = Tree("tree_" .. kind .. "_felled", kind .. "_felled", Called("Felled %s", kind), false, size.trunk, 8)
	felled.upright = false -- it lies as the ground does
	felled.customParams.uniformbin = "treestill" -- and does not sway (cus_defs.lua)
	felled.customParams.tiplength = size.height -- (along the +x of its model)
end

return featureDefs
