--------------------------------------------------------------------------------
-- trees.lua
--
-- What is a tree, and which of ours to have where. Synced.
--
-- Ours are the features in Features/Trees.lua: tree_<kind>_<stage>_<1 or 2>. A map's own trees are all replaced
-- with them when a game starts (map_trees.lua). Those are the features that the shaders' list,
-- ModelMaterials_GL4/known_feature_trees.lua, calls a tree of some kind. (It has bushes and ferns
-- as well, as they too blow in the wind.) Nothing is guessed: a map's names and values don't tell
-- a tree from a farmhouse.
--
-- If a map's trees are not recognised, add them to that list. The dev command
-- /luarules ind_trees lists what is on the map and what this makes of it.
--
--   Trees.Is(name)            can it be felled? (ours too, once it has grown)
--   Trees.IsForeign(name)     is it a tree, but not one of ours?
--   Trees.IsStage(name)       is it one that only a coppice shows: a young tree, or a felled one
--   Trees.Choose(x, z, name)  a grown tree of ours for this place. name: the map's own that was there, if any
--   Trees.Heading(x, z)       which way it faces
--   Trees.Grown(name)         the full grown one of that kind
--   Trees.Growing(name, part, cut)  what it looks like when it has done this part (0 to 1) of its growing. cut: it comes
--                             up beside the stump of the last. Second value: how far from the middle of the place it
--                             stands, the way it faces, so that it moves over bit by bit to where the last one was.
--                             Third: the stump, while that is still to be seen in the middle
--   Trees.Felled(name)
--   Trees.CanCoppice(name)    does this kind grow again from the stool, in many poles?
--   Trees.Coppiced(name, part)  what that looks like when it has done this part of its growing. 0: just cut
--------------------------------------------------------------------------------

local Trees = {}

local KINDS = VFS.Include("LuaRules/Configs/trees.lua", nil, VFS.ZIP)

local known = {
	coppice_tree = "tree", -- (in saves from before there were ours)
}
for name, kind in pairs(VFS.Include("ModelMaterials_GL4/known_feature_trees.lua", nil, VFS.ZIP)) do
	name = name:lower()
	-- (a few bushes are down as deciduous trees)
	if kind:lower():find("tree", 1, true) and not name:find("bush", 1, true) then known[name] = kind:lower() end
end

-- kind, stage and which of the two; or nil if it is not one of ours
local function Parts(name)
	local kind, stage, which = name:match("^tree_(%l+)_(%l+)_?(%d*)$")
	if kind and KINDS[kind] then return kind, stage, which ~= "" and which or "1" end
	return nil
end

function Trees.IsForeign(name)
	return known[name:lower()] ~= nil
end

function Trees.Is(name)
	local _, stage = Parts(name)
	return stage == "mature" or stage == "pole" or Trees.IsForeign(name)
end

function Trees.IsStage(name)
	local kind, stage = Parts(name)
	return kind ~= nil and stage ~= "mature" and stage ~= "pole"
end

function Trees.Grown(name)
	local kind, _, which = Parts(name)
	return kind and "tree_" .. kind .. "_mature_" .. which
end

function Trees.Felled(name)
	return "tree_" .. Parts(name) .. "_felled"
end

function Trees.CanCoppice(name)
	local kind = Parts(name)
	return kind ~= nil and KINDS[kind].poles ~= nil
end

local SHOOTS, REGROWN = 0.12, 0.5
function Trees.Coppiced(name, part)
	local kind, _, which = Parts(name)
	local stage = part >= 1 and "coppice" or part >= REGROWN and "regrown" or part >= SHOOTS and "shoots" or "stool"
	return "tree_" .. kind .. "_" .. stage .. "_" .. which
end

local YOUNG, HALF = 0.3, 0.62 -- the parts of its growing at which it looks older
function Trees.Growing(name, part, cut)
	local kind, _, which = Parts(name)
	local stage, over = "growing", 0.3
	if part < YOUNG then
		stage, over = "sapling", 1
	elseif part < HALF then
		stage, over = "young", 0.65
	end
	local stump = cut and stage == "sapling" and "tree_" .. kind .. "_stump_" .. which or nil
	return "tree_" .. kind .. "_" .. stage .. "_" .. which, cut and KINDS[kind].aside * over or 0, stump
end


-- WHICH TREE WHERE
-- It depends only on the place and the lie of the land, so that the same map has the same wood every time: a saved
-- game finds the trees it knew.

-- A number from 0 to 1 that seems to have nothing to do with x, z. (Kept under 2^24: the engine's numbers are floats)
local function Chance(x, z, salt)
	local a, b = math.floor(x) % 1009, math.floor(z) % 997
	local h = (a * 331 + b * 577 + salt * 101) % 1013
	h = (h * h + a * 17 + b * 31 + salt * 7) % 1013
	return h / 1013
end

-- The same, but it changes slowly from place to place: woods have more of one kind here, and of another there
local PATCH = 420 -- elmos
local function Patch(x, z, salt)
	local i, j = math.floor(x / PATCH), math.floor(z / PATCH)
	local u, v = x / PATCH - i, z / PATCH - j
	u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)
	local function At(k, l) return Chance((i + k) * 37 + 500, (j + l) * 53 + 500, salt) end
	return (At(0, 0) * (1 - u) + At(1, 0) * u) * (1 - v) + (At(0, 1) * (1 - u) + At(1, 1) * u) * v
end

-- how many of each there are to a hundred, more or less
local MIX = { { "oak", 38 }, { "birch", 25 }, { "ash", 14 }, { "hazel", 13 }, { "rowan", 10 } }
local WET = { { "alder", 72 }, { "ash", 14 }, { "birch", 14 } } -- by a stream or a pool
local WATER_NEAR = { 45, 90 } -- elmos
local OLD = 0.78 -- so many of them are full grown; the others are a size smaller

local function ByWater(x, z)
	for _, r in ipairs(WATER_NEAR) do
		for i = 0, 7 do
			local angle = i * math.pi / 4
			if Spring.GetGroundHeight(x + r * math.sin(angle), z + r * math.cos(angle)) < 0 then return true end
		end
	end
	return false
end

local function IsConifer(name)
	local kind = name and known[name:lower()]
	return kind and (kind:find("pine", 1, true) or kind:find("fir", 1, true) or kind:find("cedar", 1, true)) and true or false
end

function Trees.Choose(x, z, name)
	local kind
	if ByWater(x, z) then
		kind = WET
	elseif IsConifer(name) and Chance(x, z, 1) < Patch(x, z, 2) * 1.7 - 0.35 then
		kind = "pine" -- in plantations, with other trees between them: about half of a map that has only conifers
	else
		kind = MIX
	end
	if type(kind) == "table" then
		local total, weights = 0, {}
		for i, entry in ipairs(kind) do
			weights[i] = entry[2] * (0.2 + 1.6 * Patch(x, z, 10 + i))
			total = total + weights[i]
		end
		local at, i = Chance(x, z, 3) * total, 1
		while at > weights[i] and i < #kind do
			at = at - weights[i]
			i = i + 1
		end
		kind = kind[i][1]
	end
	return "tree_" .. kind .. (Chance(x, z, 4) < OLD and "_mature_" or "_pole_") .. (Chance(x, z, 5) < 0.5 and 1 or 2)
end

function Trees.Heading(x, z)
	return math.floor((Chance(x, z, 6) * 2 - 1) * 32000)
end

return Trees
