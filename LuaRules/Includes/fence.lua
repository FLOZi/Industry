--------------------------------------------------------------------------------
-- fence.lua
--
-- The fences round fields (synced only). Each is a row of features that block nothing: see
-- Features/Fences.lua. Used by production_fields.lua.
--
-- Neighbouring fields share posts, and so may share the fence between two of them: it is put
-- up once, and stays until neither needs it. Nothing here is saved with the game. Fields put
-- their fences up again when it is loaded.
--
-- TODO: to make fences stop folk (or only 'osses), give the map squares under them a terrain
-- type that can't be crossed: Spring.SetTerrainTypeData, with 0 for the kinds of unit to stop,
-- and Spring.SetMapSquareTerrainType. Raise and Drop are the places to do it.
--------------------------------------------------------------------------------

local Fence = {}

local SPACING = 24 -- elmos between stakes, at most
local SHORTEST, LONGEST, STEP = 4, 32, 2 -- the panels there are: the same as in Features/Fences.lua
local RAILS_HEIGHT = 6 -- of the middle rail
local MAX_DEPTH = 5 -- no fence where the water is deeper than this

local edges = {} -- edges[key] = {count, features}: how many fields use it, and its panels
local used = {} -- used[owner] = array of keys

-- The panels for a straight piece of fence, as an array of {x, y, z, length, pitch}: where
-- each starts, the length of the rails to use, and how much they climb (radians)
function Fence.Panels(x1, z1, x2, z2)
	local panels = {}
	local length = math.sqrt((x2 - x1) ^ 2 + (z2 - z1) ^ 2)
	if length < SHORTEST then return panels end
	local n = math.ceil(length / SPACING - 0.001)
	local x, z, y = x1, z1, Spring.GetGroundHeight(x1, z1)
	for i = 1, n do
		local nextX, nextZ = x1 + (x2 - x1) * i / n, z1 + (z2 - z1) * i / n
		local nextY = Spring.GetGroundHeight(nextX, nextZ)
		if math.min(y, nextY) >= -MAX_DEPTH then
			local along = math.sqrt((length / n) ^ 2 + (nextY - y) ^ 2)
			local model = math.ceil(along / STEP - 0.01) * STEP -- the next size up: the end is behind a stake
			panels[#panels + 1] = { x = x, y = y, z = z,
				length = math.min(math.max(model, SHORTEST), LONGEST),
				pitch = math.atan2(nextY - y, length / n) }
		end
		x, y, z = nextX, nextY, nextZ
	end
	return panels
end

local function Raise(x1, z1, x2, z2)
	local features = {}
	local function Add(name, x, y, z, heading)
		local id = Spring.CreateFeature(name, x, y, z, heading, -1)
		features[#features + 1] = id
		return id
	end
	local length = math.sqrt((x2 - x1) ^ 2 + (z2 - z1) ^ 2)
	local dx, dz = (x2 - x1) / length, (z2 - z1) / length
	local heading = Spring.GetHeadingFromVector(dx, dz)
	for _, p in ipairs(Fence.Panels(x1, z1, x2, z2)) do
		if p.x ~= x1 or p.z ~= z1 then -- there is a post at the corner
			Add("fence_stake", p.x, p.y, p.z, heading)
		end
		-- Tilting the rails swings them back past the stake, by this much at the height of
		-- the middle one, so they stand that much further along.
		local c, s = math.cos(p.pitch), math.sin(p.pitch)
		local x, z = p.x + dx * s * RAILS_HEIGHT, p.z + dz * s * RAILS_HEIGHT
		local id = Add(string.format("fence_rails_%02d", p.length), x, Spring.GetGroundHeight(x, z), z, heading)
		-- (Not SetFeaturePieceMatrix: Recoil checks the matrix it is given and then ignores it.)
		if id and Spring.SetFeatureHeadingAndUpDir then
			Spring.SetFeatureHeadingAndUpDir(id, heading, -dx * s, c, -dz * s)
		end
	end
	return features
end

local function Drop(key)
	local edge = edges[key]
	edge.count = edge.count - 1
	if edge.count > 0 then return end
	edges[key] = nil
	for _, id in ipairs(edge.features) do
		if Spring.ValidFeatureID(id) then Spring.DestroyFeature(id) end
	end
end

-- Fences the outline ({x, z} all round) for this owner, in place of whatever it had before.
-- gateAt: the edge to leave open, as the index of the corner it starts from
function Fence.Set(owner, outline, gateAt)
	local old, keys = used[owner] or {}, {}
	for i, a in ipairs(outline) do
		if i ~= gateAt then
			local b = outline[i % #outline + 1]
			-- the same way round for either neighbour
			if b.x < a.x or (b.x == a.x and b.z < a.z) then a, b = b, a end
			local key = string.format("%.2f %.2f %.2f %.2f", a.x, a.z, b.x, b.z)
			if not edges[key] then
				edges[key] = { count = 0, features = Raise(a.x, a.z, b.x, b.z) }
			end
			edges[key].count = edges[key].count + 1
			keys[#keys + 1] = key
		end
	end
	used[owner] = #keys > 0 and keys or nil
	for _, key in ipairs(old) do Drop(key) end -- last, so that what has not changed is left alone
end

function Fence.Clear(owner)
	Fence.Set(owner, {})
end

-- Removes any left behind by something that did not clear up after itself
function Fence.RemoveStrays()
	for _, id in ipairs(Spring.GetAllFeatures()) do
		local fd = FeatureDefs[Spring.GetFeatureDefID(id)]
		if fd and fd.customParams and fd.customParams.fence then Spring.DestroyFeature(id) end
	end
end

return Fence
