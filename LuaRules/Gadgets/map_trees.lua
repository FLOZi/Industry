function gadget:GetInfo()
	return {
		name = "The map's trees",
		desc = "Replaces the trees that come with a map with the game's own",
		author = "FLOZi",
		date = "30 December 2026",
		license = "GNU GPL v2",
		layer = -5, -- before anything that looks for trees
		enabled = true
	}
end

if not (gadgetHandler:IsSyncedCode()) then
	return false
end

--------------------------------------------------------------------------------
-- The engine puts the map's features there before the gadgets are loaded, so this is done before anyone has
-- seen them. It is done again at the first frame, because a game saved by the engine has its features
-- only then: there it only finds anything to do if it was saved before this was written.
--
-- Which tree goes where depends only on the place (LuaRules/Includes/trees.lua). Nothing is saved, and
-- our own saves need nothing: they are loaded on a map that has been through this already.
--------------------------------------------------------------------------------

local Trees = VFS.Include("LuaRules/Includes/trees.lua", nil, VFS.ZIP)

-- Some maps have two trees all but in one place, a big one and a small one say. Ours have wide crowns, and would
-- look like one tree drawn twice: only the first of them is replaced
local APART = 22 -- elmos
local function RoomFor(x, z)
	for _, id in ipairs(Spring.GetFeaturesInRectangle(x - APART, z - APART, x + APART, z + APART)) do
		local name = FeatureDefs[Spring.GetFeatureDefID(id)].name
		if Trees.Is(name) and not Trees.IsForeign(name) then
			local fx, _, fz = Spring.GetFeaturePosition(id)
			if (fx - x) ^ 2 + (fz - z) ^ 2 < APART ^ 2 then return false end
		end
	end
	return true
end

local function ReplaceAll()
	local count, dropped = 0, 0
	for _, id in ipairs(Spring.GetAllFeatures()) do
		local name = FeatureDefs[Spring.GetFeatureDefID(id)].name
		if Trees.IsForeign(name) then
			local x, _, z = Spring.GetFeaturePosition(id)
			Spring.DestroyFeature(id) -- (first, or it would be in the way of the new one)
			if RoomFor(x, z) then
				-- facing any way: many maps have them all the same, and the shader goes by this for their size and shade
				Spring.CreateFeature(Trees.Choose(x, z, name), x, Spring.GetGroundHeight(x, z), z, Trees.Heading(x, z), -1)
				count = count + 1
			else
				dropped = dropped + 1
			end
		end
	end
	if count + dropped > 0 then Spring.Echo("[trees] " .. count .. " of the map's trees replaced, and " .. dropped .. " too close to another taken away") end
end

local first = true
function gadget:GameFrame()
	if not first then return end
	first = false
	ReplaceAll()
end

function gadget:Initialize()
	ReplaceAll()
end

GG.MapTrees = { ReplaceAll = ReplaceAll }
