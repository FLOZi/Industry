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
-- and Spring.SetMapSquareTerrainType. RaisePanel and Drop are the places to do it.
--------------------------------------------------------------------------------

local Fence = {}

local SPACING = 24 -- elmos between stakes, at most
local SHORTEST, LONGEST, STEP = 4, 32, 2 -- the panels there are: the same as in Features/Fences.lua
local RAILS_HEIGHT = 6 -- of the middle rail
local MAX_DEPTH = 5 -- no fence where the water is deeper than this

-- edges[key] = {count, features, x, z, dx, dz}: how many fields use it, what has been put up
-- of it so far, where it starts and which way it runs
local edges = {}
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

local function Add(edge, name, x, y, z, heading)
	local id = Spring.CreateFeature(name, x, y, z, heading, -1)
	edge.features[#edge.features + 1] = id
	return id
end

-- Puts up one panel of an edge, with the stake it starts from
local function RaisePanel(edge, p)
	if edge.count == 0 then return end -- it was dropped before its turn came
	local dx, dz = edge.dx, edge.dz
	local heading = Spring.GetHeadingFromVector(dx, dz)
	if p.x ~= edge.x or p.z ~= edge.z then -- there is a post at the corner
		Add(edge, "fence_stake", p.x, p.y, p.z, heading)
	end
	-- Tilting the rails swings them back past the stake, by this much at the height of
	-- the middle one, so they stand that much further along.
	local c, s = math.cos(p.pitch), math.sin(p.pitch)
	local x, z = p.x + dx * s * RAILS_HEIGHT, p.z + dz * s * RAILS_HEIGHT
	local id = Add(edge, string.format("fence_rails_%02d", p.length), x, Spring.GetGroundHeight(x, z), z, heading)
	-- (Not SetFeaturePieceMatrix: Recoil checks the matrix it is given and then ignores it.)
	if id and Spring.SetFeatureHeadingAndUpDir then
		Spring.SetFeatureHeadingAndUpDir(id, heading, -dx * s, c, -dz * s)
	end
end

-- Fences still going up: each is {first, last, [i] = {edge, panel}}, in order round the field
-- from one side of the gate to the other. They are put up from both ends, to meet in the middle.
local rising = {}

-- Puts up the next panels of every fence that is going up. Call every Fence.STEP_FRAMES.
Fence.STEP_FRAMES = 8
function Fence.Step()
	for i = #rising, 1, -1 do
		local rise = rising[i]
		if rise.first <= rise.last then RaisePanel(rise[rise.first].edge, rise[rise.first].panel) end
		if rise.first < rise.last then RaisePanel(rise[rise.last].edge, rise[rise.last].panel) end
		rise.first, rise.last = rise.first + 1, rise.last - 1
		if rise.first > rise.last then table.remove(rising, i) end
	end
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
--   gateAt     the edge to leave open, as the index of the corner it starts from
--   gradually  put up what is new a panel at a time (see Step), not all at once
function Fence.Set(owner, outline, gateAt, gradually)
	local old, keys = used[owner] or {}, {}
	local n = #outline
	local rise = {}
	for k = 1, n do
		local i = ((gateAt or 0) + k - 1) % n + 1 -- starting next to the gate
		if i ~= gateAt then
			local a, b = outline[i], outline[i % n + 1]
			-- the same way round for either neighbour
			local flipped = b.x < a.x or (b.x == a.x and b.z < a.z)
			if flipped then a, b = b, a end
			local key = string.format("%.2f %.2f %.2f %.2f", a.x, a.z, b.x, b.z)
			local edge = edges[key]
			if not edge then
				local length = math.sqrt((b.x - a.x) ^ 2 + (b.z - a.z) ^ 2)
				edge = { count = 0, features = {}, x = a.x, z = a.z, dx = (b.x - a.x) / length, dz = (b.z - a.z) / length }
				edges[key] = edge
				local panels = Fence.Panels(a.x, a.z, b.x, b.z)
				for j = 1, #panels do
					rise[#rise + 1] = { edge = edge, panel = panels[flipped and #panels + 1 - j or j] }
				end
			end
			edge.count = edge.count + 1
			keys[#keys + 1] = key
		end
	end
	used[owner] = #keys > 0 and keys or nil
	for _, key in ipairs(old) do Drop(key) end -- last, so that what has not changed is left alone
	if gradually then
		rise.first, rise.last = 1, #rise
		if #rise > 0 then rising[#rising + 1] = rise end
	else
		for _, r in ipairs(rise) do RaisePanel(r.edge, r.panel) end
	end
end

function Fence.Clear(owner)
	Fence.Set(owner, {})
end

-- Removes any that are not part of a fence here: left behind by something that did not clear up after
-- itself, or brought back by the engine with a game it saved
function Fence.RemoveStrays()
	local ours = {}
	for _, edge in pairs(edges) do
		for _, id in ipairs(edge.features) do ours[id] = true end
	end
	for _, id in ipairs(Spring.GetAllFeatures()) do
		local fd = FeatureDefs[Spring.GetFeatureDefID(id)]
		if not ours[id] and fd and fd.customParams and fd.customParams.fence then Spring.DestroyFeature(id) end
	end
end

return Fence
