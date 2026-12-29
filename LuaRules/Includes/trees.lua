--------------------------------------------------------------------------------
-- trees.lua
--
-- Which of a map's features are trees that can be felled. Maps don't say, so it is worked out
-- from the feature's name and description, and from what it is worth: wood is energy to the
-- engine, and rocks and wrecks are metal. Pure Lua, no Spring dependency.
--
-- If a map's trees are not recognised (or something else is), add the feature's name to IS or
-- ISNT. The dev command /luarules ind_trees lists what is on the map and what this makes of it.
--------------------------------------------------------------------------------

local Trees = {}

-- By feature name, in lower case: these are settled
local IS = {
}
local ISNT = {
	coppice_stool = true, -- where one has been felled (Features/Trees.lua)
}

-- Anywhere in the name or description
local PARTS = { "tree" }
-- As whole words
local WORDS = {}
for word in ([[pine oak birch palm fir spruce cypress cedar willow poplar olive beech larch ash elm
	alder hazel maple chestnut sycamore hornbeam lime rowan aspen conifer]]):gmatch("%a+") do
	WORDS[word], WORDS[word .. "s"] = true, true
end
-- Not trees, whatever else they are called: a tree stump, say
local NOT_WORDS = {}
for word in ([[stump log dead fallen burnt bush shrub grass fern flower rock stone wreck debris geovent vent
	fence]]):gmatch("%a+") do
	NOT_WORDS[word], NOT_WORDS[word .. "s"] = true, true
end

-- fd: an entry of FeatureDefs
function Trees.Is(fd)
	local name = (fd.name or ""):lower()
	if IS[name] then return true end
	if ISNT[name] or (fd.customParams and fd.customParams.fence) then return false end
	local text = name .. " " .. (fd.tooltip or ""):lower()
	for word in text:gmatch("%a+") do
		if NOT_WORDS[word] then return false end
	end
	for _, part in ipairs(PARTS) do
		if text:find(part, 1, true) then return true end
	end
	for word in text:gmatch("%a+") do
		if WORDS[word] then return true end
	end
	return (fd.energy or 0) > 0 and (fd.metal or 0) <= 0
end

return Trees
