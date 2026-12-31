--------------------------------------------------------------------------------
-- Roads, speed spike (Phase 8): paint the engine's terrain-type map so folk walk faster on a
-- strip. Pure Lua (no Spring global): the engine functions come in through `api`, so the
-- tests can give it a stub.  Used by LuaRules/Gadgets/spike_roads.lua.
--
--   local Paint = RoadPaint.New{ GetGroundInfo =, GetTerrainTypeData =,
--                                SetMapSquareTerrainType =, SetTerrainTypeData = }
--
--   Paint.DefineTypes()                       set the speed of ROAD_TYPE and ROAD_TYPE_FAST (all 4 classes)
--   Paint.Paint(x1, z1, x2, z2, type)         a rectangle of squares (not remembered as a road)
--   Paint.AddRoad(points, width, type)        a strip along a polyline { {x,z}, ... }: painted, and
--                                             remembered as a road; returns its id
--   Paint.RemoveRoad(id)                      restore what only that road covered
--   Paint.Restore(x1, z1, x2, z2)             restore the squares inside a rectangle
--   Paint.RestoreAll()                        every painted square back to its original type
--   Paint.Serialize() / Paint.Deserialize(s)  the road polylines (never the squares); Deserialize
--                                             restores everything, then repaints from the text
--   Paint.Count()                             painted squares
--   Paint.AnchorOn(x, z, type) / AnchorOff() / GetAnchor()   ONE square held at `type`, outside the road
--                                             bookkeeping: RestoreAll, Serialize, Deserialize never touch it;
--                                             AnchorOff puts back the type it had (see spike_roads.lua)
--
-- The typemap is NOT kept by the engine's save: repaint from Serialize's text after a load.
-- A square remembers the type it had BEFORE ANY paint (`old`), however many paints overlap it, and
-- the number of holders (roads or rectangles) covering it, so restoring puts the original back.
--------------------------------------------------------------------------------

local RoadPaint = {}

RoadPaint.ROAD_STEP = 8        -- elmos: the typemap's cell. Set by P.DetectCell at start (8, 16 or 32): painting
                               -- two 8-elmo steps of one bigger cell would remember the road itself as the "old" type
RoadPaint.ROAD_TYPE = 200      -- a dirt track: 1.5 x
RoadPaint.ROAD_TYPE_FAST = 201 -- 2.5 x
RoadPaint.SPEEDS = { [200] = 1.5, [201] = 2.5 }
RoadPaint.MAX_TYPE = 255

local ROW = 4096 -- key = iz * ROW + ix (maps up to 32768 elmos)

local function Pack(...) return { n = select("#", ...), ... } end

-- A table of the text, read with nothing in reach
local function ReadTable(text)
	local env = {}
	local chunk
	if setfenv then
		chunk = loadstring("return " .. text)
		if chunk then setfenv(chunk, env) end
	else
		chunk = load("return " .. text, "roads", "t", env)
	end
	if not chunk then return nil end
	local ok, value = pcall(chunk)
	if ok and type(value) == "table" then return value end
end

local function DistToSegment(px, pz, ax, az, bx, bz)
	local dx, dz = bx - ax, bz - az
	local len2 = dx * dx + dz * dz
	local t = 0
	if len2 > 0 then
		t = math.max(0, math.min(1, ((px - ax) * dx + (pz - az) * dz) / len2))
	end
	local cx, cz = ax + t * dx, az + t * dz
	return math.sqrt((px - cx) ^ 2 + (pz - cz) ^ 2)
end

-- Squares (list of {ix, iz}) whose centre is within `width`/2 of the polyline. At least half a
-- diagonal of a square, so a thin strip leaves no gaps on a diagonal.
function RoadPaint.StripCells(points, width)
	local reach = math.max((width or RoadPaint.ROAD_STEP) / 2, RoadPaint.ROAD_STEP * 0.71)
	local minx, maxx, minz, maxz = math.huge, -math.huge, math.huge, -math.huge
	for _, p in ipairs(points) do
		minx, maxx = math.min(minx, p[1]), math.max(maxx, p[1])
		minz, maxz = math.min(minz, p[2]), math.max(maxz, p[2])
	end
	local cells = {}
	for iz = math.max(math.floor((minz - reach) / RoadPaint.ROAD_STEP), 0), math.floor((maxz + reach) / RoadPaint.ROAD_STEP) do
		for ix = math.max(math.floor((minx - reach) / RoadPaint.ROAD_STEP), 0), math.floor((maxx + reach) / RoadPaint.ROAD_STEP) do
			local cx, cz = ix * RoadPaint.ROAD_STEP + RoadPaint.ROAD_STEP / 2, iz * RoadPaint.ROAD_STEP + RoadPaint.ROAD_STEP / 2
			local near = false
			if #points == 1 then
				near = DistToSegment(cx, cz, points[1][1], points[1][2], points[1][1], points[1][2]) <= reach
			end
			for i = 1, #points - 1 do
				if DistToSegment(cx, cz, points[i][1], points[i][2], points[i + 1][1], points[i + 1][2]) <= reach then
					near = true
					break
				end
			end
			if near then cells[#cells + 1] = { ix, iz } end
		end
	end
	return cells
end

function RoadPaint.RectCells(x1, z1, x2, z2)
	local cells = {}
	local ax, bx, az, bz = math.min(x1, x2), math.max(x1, x2), math.min(z1, z2), math.max(z1, z2)
	for iz = math.max(math.floor(az / RoadPaint.ROAD_STEP), 0), math.floor((bz - 0.001) / RoadPaint.ROAD_STEP) do
		for ix = math.max(math.floor(ax / RoadPaint.ROAD_STEP), 0), math.floor((bx - 0.001) / RoadPaint.ROAD_STEP) do
			cells[#cells + 1] = { ix, iz }
		end
	end
	if #cells == 0 then cells[1] = { math.max(math.floor(ax / RoadPaint.ROAD_STEP), 0), math.max(math.floor(az / RoadPaint.ROAD_STEP), 0) } end
	return cells
end

-- What the experiment makes of two leg times (frames) for the same walk: the test folk's against
-- the control's
function RoadPaint.Interpret(testFrames, controlFrames)
	if not (testFrames and controlFrames) or controlFrames <= 0 then return "no result", nil end
	local ratio = testFrames / controlFrames
	if ratio <= 0.90 then return "reacted", ratio end
	if ratio >= 0.97 then return "ignored", ratio end
	return "unclear", ratio
end

RoadPaint.DistToSegment = DistToSegment

-- Distance from a point to a polyline { {x,z}, ... }
function RoadPaint.DistToPath(px, pz, points)
	local best = math.huge
	for i = 1, #points - 1 do
		best = math.min(best, DistToSegment(px, pz, points[i][1], points[i][2], points[i + 1][1], points[i + 1][2]))
	end
	return best
end

-- The dog-leg A -> C -> B for the detour experiment: C stands over the midpoint of AB, `h` to the
-- side (left of A->B when `side` is 1, right when -1), so that |AC| + |CB| = ratio x |AB| (ratio > 1).
-- Returns { c = {x, z}, h =, len =, path =, n = {nx, nz} } (n: unit vector from the line towards C), or nil.
function RoadPaint.DogLeg(a, b, ratio, side)
	local dx, dz = b[1] - a[1], b[2] - a[2]
	local len = math.sqrt(dx * dx + dz * dz)
	if len <= 0 or not ratio or ratio <= 1 then return nil end
	local h = len / 2 * math.sqrt(ratio * ratio - 1)
	local nx, nz = -dz / len * (side or 1), dx / len * (side or 1)
	local c = { (a[1] + b[1]) / 2 + nx * h, (a[2] + b[2]) / 2 + nz * h }
	local path = math.sqrt((c[1] - a[1]) ^ 2 + (c[2] - a[2]) ^ 2) + math.sqrt((b[1] - c[1]) ^ 2 + (b[2] - c[2]) ^ 2)
	return { c = c, h = h, len = len, path = path, n = { nx, nz } }
end

-- Frames to walk `dist` elmos at `perSecond` elmos/s (the unit's maxSpeed) on ground of speed `mod`
function RoadPaint.Frames(dist, perSecond, mod)
	return dist / (perSecond / 30 * mod)
end

-- What the detour run makes of itself. nearC: the folk came within reach of the dog-leg's corner;
-- sidePct: its furthest drift towards C, as % of C's offset; controlPct: the same for the run with
-- no road (the pathfinder's own wiggle). Returns "followed", "straight" or "partly".
function RoadPaint.DetourVerdict(nearC, sidePct, controlPct)
	if nearC then return "followed" end
	if sidePct >= math.max(15, (controlPct or 0) + 10) then return "partly" end
	return "straight"
end

function RoadPaint.New(api)
	local P = {}
	local painted = {}   -- key -> { ix =, iz =, old = type before any paint, refs = holders }
	local count = 0
	local roads = {}     -- id -> { points =, width =, type =, keys = {} }
	local nextRoad = 1
	P.painted, P.roads = painted, roads
	P.mismatches = 0     -- times SetMapSquareTerrainType's old type disagreed with what ReadType saw
	P.readMode = nil     -- how the type index was found in GetGroundInfo's returns (set on first read)

	-- Type names, to find an index when GetGroundInfo gives only a name (old engines)
	local nameToIndex
	local function IndexByName(name)
		if not nameToIndex then
			nameToIndex = {}
			for i = 0, RoadPaint.MAX_TYPE do
				local r = Pack(api.GetTerrainTypeData(i))
				for j = 1, r.n do
					if type(r[j]) == "string" and nameToIndex[r[j]] == nil then nameToIndex[r[j]] = i end
				end
			end
		end
		return nameToIndex[name]
	end

	-- The terrain type index at a point, whichever return of GetGroundInfo it is in:
	--   first = integer and second = string -> new engines (index, name, ...)
	--   first = string, last = integer      -> Zero-K's compat order (name, ..., index)
	--   first = string, last not a number   -> old engines (name, ..., receiveTracks): the index is
	--                                          found by matching the name in GetTerrainTypeData
	-- Returns index, mode (or nil, "unreadable"). Not proven in the engine: ind_road_probe prints the raw returns.
	function P.ReadType(x, z)
		local r = Pack(api.GetGroundInfo(x, z))
		local mode, index
		if type(r[1]) == "number" and type(r[2]) == "string" then
			mode, index = "first", r[1]
		elseif type(r[1]) == "string" and r.n >= 2 and type(r[r.n]) == "number" and r[r.n] % 1 == 0
			and r[r.n] >= 0 and r[r.n] <= RoadPaint.MAX_TYPE then
			mode, index = "last", r[r.n]
		elseif type(r[1]) == "string" then
			mode, index = "name", IndexByName(r[1])
		end
		if index == nil then return nil, "unreadable" end
		P.readMode = P.readMode or mode
		return index, mode
	end

	-- How big is one typemap cell here? Paint one point, see how many elmos around it read the road
	-- type, put it back. Only before anything is painted.
	function P.DetectCell(x, z)
		if next(painted) then return RoadPaint.ROAD_STEP end
		local bx, bz = math.floor(x / 64) * 64 + 1, math.floor(z / 64) * 64 + 1
		local old = api.SetMapSquareTerrainType(bx, bz, RoadPaint.ROAD_TYPE)
		if type(old) ~= "number" then old = P.ReadType(bx, bz) end
		local run = 0
		for off = -32, 63 do
			if P.ReadType(bx + off, bz) == RoadPaint.ROAD_TYPE then run = run + 1 end
		end
		if type(old) == "number" then api.SetMapSquareTerrainType(bx, bz, old) end
		local step = (run >= 24 and 32) or (run >= 12 and 16) or 8
		RoadPaint.ROAD_STEP = step
		P.cellRun = run
		return step
	end

	function P.DefineTypes()
		for index, speed in pairs(RoadPaint.SPEEDS) do
			-- all four speedModClasses (tank, kbot, hover, ship), so it works whichever folk use
			api.SetTerrainTypeData(index, speed, speed, speed, speed)
		end
	end

	local function Hold(cell, type_)
		local ix, iz = cell[1], cell[2]
		local key = iz * ROW + ix
		local c = painted[key]
		local cx, cz = ix * RoadPaint.ROAD_STEP + RoadPaint.ROAD_STEP / 2, iz * RoadPaint.ROAD_STEP + RoadPaint.ROAD_STEP / 2
		if not c then
			local seen = P.ReadType(cx, cz)
			local old = api.SetMapSquareTerrainType(cx, cz, type_)
			if type(old) ~= "number" then old = seen end
			if seen ~= nil and old ~= seen then P.mismatches = P.mismatches + 1 end
			c = { ix = ix, iz = iz, old = old or 0, refs = 0 }
			painted[key] = c
			count = count + 1
		else
			api.SetMapSquareTerrainType(cx, cz, type_) -- over a painted square: its old type is kept
		end
		c.refs = c.refs + 1
		return key
	end

	local function Release(key)
		local c = painted[key]
		if not c then return end
		c.refs = c.refs - 1
		if c.refs <= 0 then
			api.SetMapSquareTerrainType(c.ix * RoadPaint.ROAD_STEP + RoadPaint.ROAD_STEP / 2, c.iz * RoadPaint.ROAD_STEP + RoadPaint.ROAD_STEP / 2, c.old)
			painted[key] = nil
			count = count - 1
		end
	end

	function P.Paint(x1, z1, x2, z2, type_)
		local n = 0
		for _, cell in ipairs(RoadPaint.RectCells(x1, z1, x2, z2)) do
			Hold(cell, type_ or RoadPaint.ROAD_TYPE)
			n = n + 1
		end
		return n
	end

	function P.AddRoad(points, width, type_)
		type_ = type_ or RoadPaint.ROAD_TYPE
		width = width or 24
		local copy = {}
		for i, p in ipairs(points) do copy[i] = { p[1], p[2] } end
		local road = { points = copy, width = width, type = type_, keys = {} }
		for _, cell in ipairs(RoadPaint.StripCells(copy, width)) do
			road.keys[#road.keys + 1] = Hold(cell, type_)
		end
		local id = nextRoad
		nextRoad = nextRoad + 1
		roads[id] = road
		return id, #road.keys
	end

	function P.RemoveRoad(id)
		local road = roads[id]
		if not road then return 0 end
		for _, key in ipairs(road.keys) do Release(key) end
		roads[id] = nil
		return #road.keys
	end

	function P.Restore(x1, z1, x2, z2)
		local n = 0
		for _, cell in ipairs(RoadPaint.RectCells(x1, z1, x2, z2)) do
			local key = cell[2] * ROW + cell[1]
			local c = painted[key]
			if c then
				c.refs = 1 -- all holders go
				Release(key)
				n = n + 1
			end
		end
		return n
	end

	function P.RestoreAll()
		local n = 0
		for key, c in pairs(painted) do
			api.SetMapSquareTerrainType(c.ix * RoadPaint.ROAD_STEP + RoadPaint.ROAD_STEP / 2, c.iz * RoadPaint.ROAD_STEP + RoadPaint.ROAD_STEP / 2, c.old)
			painted[key] = nil
			n = n + 1
		end
		for id in pairs(roads) do roads[id] = nil end
		count, nextRoad = 0, 1
		return n
	end

	function P.Count() return count end

	-- The heuristic anchor: one square at a fixed type, kept apart from `painted` and `roads` so that
	-- clearing, saving and loading roads never restore it. Calling AnchorOn again repaints the same
	-- square (the old type stays the one first seen).
	local anchor
	function P.AnchorOn(x, z, type_)
		type_ = type_ or RoadPaint.ROAD_TYPE_FAST
		if not anchor then
			local seen = P.ReadType(x, z)
			local old = api.SetMapSquareTerrainType(x, z, type_)
			if type(old) ~= "number" then old = seen end
			anchor = { x = x, z = z, type = type_, old = old or 0 }
		else
			api.SetMapSquareTerrainType(anchor.x, anchor.z, anchor.type)
		end
		anchor.on = true
		return anchor
	end

	function P.AnchorOff()
		if anchor and anchor.on then
			api.SetMapSquareTerrainType(anchor.x, anchor.z, anchor.old)
			anchor.on = false
		end
		return anchor
	end

	function P.GetAnchor() return anchor end

	function P.Serialize()
		local ids = {}
		for id in pairs(roads) do ids[#ids + 1] = id end
		table.sort(ids)
		local out = {}
		for _, id in ipairs(ids) do
			local r = roads[id]
			local pts = {}
			for _, p in ipairs(r.points) do pts[#pts + 1] = string.format("%.2f,%.2f", p[1], p[2]) end
			out[#out + 1] = string.format("{type=%d,width=%.2f,pts={%s}}", r.type, r.width, table.concat(pts, ","))
		end
		return "{v=1,roads={" .. table.concat(out, ",") .. "}}"
	end

	-- Restores every square, then paints the roads in the text. nil, reason if it cannot be read
	-- (nothing is changed then). nil or "" is "no roads".
	function P.Deserialize(text)
		local data
		if text == nil or text == "" then
			data = { roads = {} }
		else
			data = ReadTable(text)
			if not (data and type(data.roads) == "table") then return nil, "cannot read the roads" end
		end
		P.RestoreAll()
		local made = 0
		for _, r in ipairs(data.roads) do
			if type(r.pts) == "table" and #r.pts >= 2 and #r.pts % 2 == 0 then
				local points = {}
				for i = 1, #r.pts, 2 do points[#points + 1] = { r.pts[i], r.pts[i + 1] } end
				P.AddRoad(points, tonumber(r.width), tonumber(r.type))
				made = made + 1
			end
		end
		return made
	end

	return P
end

return RoadPaint
