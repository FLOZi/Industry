-- Walls for a building that cannot have a yardmap. The builder's yard is one: in the engine as we have it (2026.09.02) a building
-- that builds and has a yardmap IS a factory, which queues what it is asked for with no say in where it goes. (Later engines have
-- isFactory = false in the unitdef: with that the yard can have an ordinary yardmap, and all of this can go.)
--
-- So it says where its walls are in customParams.walls: like a yardmap with an "h" in front, but without the h. A letter is 8 elmos, the
-- first line is the back (-z), the left is -x: "o" is solid and "u" is not. They have to be TWO SQUARES THICK, for the reason given in
-- Units/Housing.lua. What blocks is unseen features (Features/Walls.lua), each two squares by two. The whole footprint is also kept
-- free of other buildings.
local Walls = {}
local BLOCK, SQUARE = "wall_block", 8

local plans = {} -- plans[defName] = { {dx, dz}, ... }: the middle of each block, for a building that faces south; or false
local standing = {} -- standing[unitID] = { feature IDs }

-- The blocks that cover the "o"s of a map and nothing else. Some lie partly on top of each other
function Walls.Blocks(map, nx, nz)
	assert(#map == nx * nz, "walls: " .. #map .. " letters for " .. nx .. " x " .. nz .. " squares")
	local function Solid(x, z) return x >= 1 and x <= nx and z >= 1 and z <= nz and map:sub((z - 1) * nx + x, (z - 1) * nx + x) == "o" end
	local covered, blocks = {}, {}
	local function Try(x, z) -- a block with its back left corner here
		if not (Solid(x, z) and Solid(x + 1, z) and Solid(x, z + 1) and Solid(x + 1, z + 1)) then return false end
		for i = 0, 1 do for j = 0, 1 do covered[(z + j) * 1000 + x + i] = true end end
		blocks[#blocks + 1] = { (x - nx / 2) * SQUARE, (z - nz / 2) * SQUARE }
		return true
	end
	for z = 1, nz do
		for x = 1, nx do
			if Solid(x, z) and not covered[z * 1000 + x] then
				assert(Try(x, z) or Try(x - 1, z) or Try(x, z - 1) or Try(x - 1, z - 1), "walls: only one square thick at " .. x .. ", " .. z)
			end
		end
	end
	return blocks
end

local function Plan(defName)
	if plans[defName] == nil then
		local ud = UnitDefNames[defName]
		local map = ud.customParams.walls
		plans[defName] = map and Walls.Blocks(map, ud.xsize, ud.zsize) or false
	end
	return plans[defName]
end

function Walls.Has(defName)
	return Plan(defName) and true or false
end

local function IsWall(featureID)
	local fd = FeatureDefs[Spring.GetFeatureDefID(featureID)]
	return fd and fd.customParams and fd.customParams.walls and true or false
end

local function Claimed(unitID)
	return "walls " .. unitID
end

-- Puts up a building's walls. (Again does no harm: a loaded game does, to be sure of them.) Returns true if they were not there
function Walls.Raise(unitID, defName, facing)
	local blocks = Plan(defName)
	if not blocks then return false end
	local there = standing[unitID]
	for _, id in ipairs(there or {}) do
		if not Spring.ValidFeatureID(id) then there = nil end
	end
	if there then return false end
	Walls.Clear(unitID)
	local ud = UnitDefNames[defName]
	local x, _, z = Spring.GetUnitPosition(unitID)
	local turned = (facing or 0) % 2 == 1
	local hx, hz = (turned and ud.zsize or ud.xsize) * 4, (turned and ud.xsize or ud.zsize) * 4
	-- any that are there already are nobody's: the engine brings them back with a game that it saved
	for _, id in ipairs(Spring.GetFeaturesInRectangle(x - hx, z - hz, x + hx, z + hz)) do
		if IsWall(id) then Spring.DestroyFeature(id) end
	end
	local list = {}
	for _, block in ipairs(blocks) do
		local dx, dz = block[1], block[2]
		for _ = 1, facing or 0 do dx, dz = dz, -dx end -- (south 0, east 1, north 2, west 3)
		list[#list + 1] = Spring.CreateFeature(BLOCK, x + dx, Spring.GetGroundHeight(x + dx, z + dz), z + dz, 0, -1)
	end
	standing[unitID] = list
	local xs, zs, size = {}, {}, GG.BuildingMask.SQUARE
	for sx = math.floor((x - hx) / size), math.ceil((x + hx) / size) - 1 do
		for sz = math.floor((z - hz) / size), math.ceil((z + hz) / size) - 1 do
			xs[#xs + 1], zs[#zs + 1] = sx, sz
		end
	end
	GG.BuildingMask.Claim(Claimed(unitID), xs, zs, { bars = { "normal" } })
	return true
end

function Walls.Clear(unitID)
	if not standing[unitID] then return end
	for _, id in ipairs(standing[unitID]) do
		if Spring.ValidFeatureID(id) then Spring.DestroyFeature(id) end
	end
	standing[unitID] = nil
	GG.BuildingMask.Release(Claimed(unitID))
end

-- Removes any that are nobody's (left behind by /luarules reload)
function Walls.RemoveStrays()
	local ours = {}
	for _, list in pairs(standing) do
		for _, id in ipairs(list) do ours[id] = true end
	end
	for _, id in ipairs(Spring.GetAllFeatures()) do
		if not ours[id] and IsWall(id) then Spring.DestroyFeature(id) end
	end
end

return Walls
