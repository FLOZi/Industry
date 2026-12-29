--------------------------------------------------------------------------------
-- trees.lua
--
-- Which of a map's features are trees that can be felled: those that the shaders' list,
-- ModelMaterials_GL4/known_feature_trees.lua, calls a tree of some kind. (It has bushes and ferns
-- as well, as they too blow in the wind.) Nothing is guessed: a map's names and values don't tell
-- a tree from a farmhouse.
--
-- If a map's trees are not recognised, add them to that list. The dev command
-- /luarules ind_trees lists what is on the map and what this makes of it.
--------------------------------------------------------------------------------

local Trees = {}

local known = {
	coppice_tree = true, -- ours, for a map that has none (Features/Trees.lua)
}
for name, kind in pairs(VFS.Include("ModelMaterials_GL4/known_feature_trees.lua", nil, VFS.ZIP)) do
	name = name:lower()
	-- (a few bushes are down as deciduous trees)
	if kind:lower():find("tree", 1, true) and not name:find("bush", 1, true) then known[name] = true end
end

-- name: a feature def's
function Trees.Is(name)
	return known[name:lower()] or false
end

return Trees
