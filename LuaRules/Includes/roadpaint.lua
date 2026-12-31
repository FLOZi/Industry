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
--   Paint.AddRoad(points, width, type, shoulder, extra)   a strip along a polyline { {x,z}, ... }: painted, and
--                                             remembered as a road; returns its id, its square count, its shoulder
--                                             square count. shoulder (optional) = { type =, width = elmos }: the
--                                             CROSS-SECTION: squares whose centre is within `width` of the strip's edge
--                                             get that type, the inside keeps `type` (see RoadPaint.ShoulderWidth)
--                                             extra (optional) = { id =, meta = }: the id to give it (if free), and a note,
--                                             a string that is saved INSTEAD of the polyline (the road tool's control
--                                             points and tier: Paint.SetResolver says how to make the road from it again)
--   Paint.SetResolver(fn)                     fn(meta) -> points, width, type, shoulder (or nil, reason): how a road that was
--                                             saved with a note is made again by Deserialize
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
-- its holders (roads or rectangles) covering it, so restoring puts the original back. Where holders overlap, a CORE
-- hold beats a SHOULDER hold (a junction's core never keeps a shoulder type); among holds of the same kind the FASTER
-- grade wins (a footpath laid over a road does not slow the road's core), and of equal grades the latest paint. Removing a holder repaints the square for those left.
--------------------------------------------------------------------------------

local RoadPaint = {}

RoadPaint.ROAD_STEP = 8        -- elmos: the typemap's cell. Set by P.DetectCell at start (8, 16 or 32): painting
                               -- two 8-elmo steps of one bigger cell would remember the road itself as the "old" type
-- The grades (types and their speed ratios to bare ground) are in LuaRules/Includes/roadgrades.lua, the one table
-- that the unit definitions and world_roads.lua read as well
local function IncludeGrades()
	local path = "LuaRules/Includes/roadgrades.lua"
	if VFS and VFS.Include then return VFS.Include(path, nil, VFS.ZIP) end
	return dofile(path)
end
local Grades = IncludeGrades()
RoadPaint.GRADES = Grades
RoadPaint.ROAD_TYPE = Grades.BY_NAME.track.type      -- a dirt track: 1.5 x bare ground
RoadPaint.ROAD_TYPE_FAST = Grades.BY_NAME.fast.type  -- 2.5 x
RoadPaint.SPEEDS = Grades.RATIO -- type -> ratio to bare ground (what the speeds were before they were scaled)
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
-- cell[3] is true for a SHOULDER cell when `shoulderw` (elmos, see ShoulderWidth) is given: its centre is further than
-- reach - shoulderw from the polyline, i.e. in the outer `shoulderw` of the band.
function RoadPaint.StripCells(points, width, shoulderw)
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
			local d = math.huge
			if #points == 1 then
				d = DistToSegment(cx, cz, points[1][1], points[1][2], points[1][1], points[1][2])
			end
			for i = 1, #points - 1 do
				d = math.min(d, DistToSegment(cx, cz, points[i][1], points[i][2], points[i + 1][1], points[i + 1][2]))
			end
			if d <= reach then cells[#cells + 1] = { ix, iz, shoulderw and d > reach - shoulderw or nil } end
		end
	end
	return cells
end

-- The shoulder width really used for a band of `width` with a wanted `shoulderw` (elmos), or nil, reason.
-- The rule: the core is never narrower than one typemap cell, so there are shoulders only if
-- width - 2 x shoulderw >= one cell (with 16-elmo cells and a 16 shoulder: width >= 48 = three cells); a narrower road
-- is all core (no shoulder), and the caller is told.
function RoadPaint.ShoulderWidth(width, shoulderw, step)
	step = step or RoadPaint.ROAD_STEP -- (another gadget's copy of this module has not detected the cell: P.Step() says it)
	if not shoulderw or shoulderw <= 0 then return nil, "no shoulder asked" end
	if (width or 0) - 2 * shoulderw < step then
		return nil, string.format("width %s is too narrow for 2 x %s shoulders and a core of at least one %d-elmo cell: all core", tostring(width), tostring(shoulderw), step)
	end
	return shoulderw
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

-- NORMALISING THE WORLD'S SPEEDS (roadgrades.lua says why). api: GetTerrainTypeData, SetTerrainTypeData.
-- Reads every terrain type 0..MAX_TYPE (GetTerrainTypeData returns name, hardness, tank, kbot, hover, ship,
-- receiveTracks), divides the speed of each by Grades.FASTEST (a speed of 0 stays 0), and sets every grade
-- to ratio / FASTEST (the fastest exactly 1.0), all four move classes. Meant to run once, in Initialize, before
-- anything is painted. Returns a report:
--   ok          false if type 0 could not be read (nothing was set)
--   already     true if the grades already read as normalised (a Lua reload: the engine keeps the data), nothing was set
--   fastest, scale
--   maxAfter    the highest speed of any type afterwards (1.0: the fastest grade)
--   maxBefore   the highest speed of any type that is not one of ours; above: those over 1.0 { type, name, speed }
--   own         the map's own types { type, name, before = {4}, after = {4} } (named ones, or any speed other than 1)
--   grades      { type, name, ratio, speed }
--   ground      type 0's speed after (the kbot one)
--   original    type -> { 4 speeds } of every type set: RoadPaint.RestoreSpeeds puts them back
--   unreadable  types whose data could not be read (left alone)
local EPSILON = 1e-6

function RoadPaint.NormaliseSpeeds(api)
	local Grades = RoadPaint.GRADES
	local report = { ok = false, already = false, fastest = Grades.FASTEST, scale = Grades.SCALE,
		maxBefore = 0, above = {}, own = {}, grades = {}, original = {}, unreadable = {} }
	local isGrade = {}
	for _, grade in ipairs(Grades.LIST) do isGrade[grade.type] = grade end

	local data = {}
	for i = 0, RoadPaint.MAX_TYPE do
		local r = Pack(api.GetTerrainTypeData(i))
		if type(r[3]) == "number" and type(r[4]) == "number" and type(r[5]) == "number" and type(r[6]) == "number" then
			data[i] = { name = r[1], speeds = { r[3], r[4], r[5], r[6] } }
		else
			report.unreadable[#report.unreadable + 1] = i
		end
	end
	if not data[0] then return report end

	-- a reload of the gadget finds the grades as it left them (and put back at its Shutdown, so this is a second line)
	local already = true
	for _, grade in ipairs(Grades.LIST) do
		local d, want = data[grade.type], Grades.Speed(grade.ratio)
		for c = 1, 4 do
			if not d or math.abs(d.speeds[c] - want) > EPSILON then already = false end
		end
	end
	report.already = already

	for i, d in pairs(data) do
		if not isGrade[i] then
			for c = 1, 4 do
				if d.speeds[c] > report.maxBefore then report.maxBefore = d.speeds[c] end
				if d.speeds[c] > 1 + EPSILON then
					report.above[#report.above + 1] = { type = i, name = d.name, speed = d.speeds[c] }
					break
				end
			end
		end
	end
	table.sort(report.above, function(a, b) return a.type < b.type end)

	local function Set(i, speeds)
		report.original[i] = { data[i] and data[i].speeds[1], data[i] and data[i].speeds[2], data[i] and data[i].speeds[3], data[i] and data[i].speeds[4] }
		api.SetTerrainTypeData(i, speeds[1], speeds[2], speeds[3], speeds[4])
	end
	for i = 0, RoadPaint.MAX_TYPE do
		local d = data[i]
		if d and not isGrade[i] then
			local after = {}
			for c = 1, 4 do after[c] = d.speeds[c] / Grades.FASTEST end -- (0 stays 0)
			local named = type(d.name) == "string" and d.name ~= ""
			local plain = d.speeds[1] == 1 and d.speeds[2] == 1 and d.speeds[3] == 1 and d.speeds[4] == 1
			if named or not plain then report.own[#report.own + 1] = { type = i, name = d.name, before = d.speeds, after = after } end
			if not already then Set(i, after) end
		end
	end
	for _, grade in ipairs(Grades.LIST) do
		local speed = Grades.Speed(grade.ratio)
		report.grades[#report.grades + 1] = { type = grade.type, name = grade.name, ratio = grade.ratio, speed = speed }
		if not already then Set(grade.type, { speed, speed, speed, speed }) end
	end
	report.ground = already and data[0].speeds[2] or data[0].speeds[2] / Grades.FASTEST
	report.maxAfter = math.max(already and report.maxBefore or report.maxBefore / Grades.FASTEST, Grades.Speed(Grades.FASTEST))
	report.ok = true
	return report
end

-- Puts back what NormaliseSpeeds changed (a type with nothing recorded is set to 1: the engine's default)
function RoadPaint.RestoreSpeeds(api, report)
	for i, o in pairs(report and report.original or {}) do
		local s = o[1] and o or { 1, 1, 1, 1 }
		api.SetTerrainTypeData(i, s[1], s[2], s[3], s[4])
	end
end

function RoadPaint.New(api)
	local P = {}
	local painted = {}   -- key -> { ix =, iz =, old = type before any paint, refs = holders }
	local count = 0
	local roads = {}     -- id -> { points =, width =, type =, keys = {} }
	local nextRoad = 1
	local anchor         -- the heuristic anchor (AnchorOn), kept apart from `painted` and `roads`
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

	-- The grades' speeds. `speeds` (optional): type -> speed to set; the default is the raw ratios (1.5, 2.5),
	-- the LEGACY un-normalised world of the spike; world_roads.lua sets the normalised ones (NormaliseSpeeds).
	function P.DefineTypes(speeds)
		for index, ratio in pairs(RoadPaint.SPEEDS) do
			local speed = speeds and speeds[index] or ratio
			-- all four speedModClasses (tank, kbot, hover, ship), so it works whichever folk use
			api.SetTerrainTypeData(index, speed, speed, speed, speed)
		end
	end

	local function CellCentre(c)
		return c.ix * RoadPaint.ROAD_STEP + RoadPaint.ROAD_STEP / 2, c.iz * RoadPaint.ROAD_STEP + RoadPaint.ROAD_STEP / 2
	end

	-- The type a square shows: a CORE hold's if there is one, else a shoulder's; of holds of that kind the one of the
	-- fastest grade (RoadPaint.SPEEDS; a type that is not a grade counts as 0), and of equals the latest. So where a footpath
	-- crosses a road the junction keeps the road's core, whichever was laid first, and takes it back when the road goes.
	local function Resolve(c)
		local best, bestRatio
		for i = #c.holds, 1, -1 do -- (latest first)
			local h = c.holds[i]
			local ratio = RoadPaint.SPEEDS[h.type] or 0
			if h.shoulder then ratio = ratio - 1000 end -- every core beats every shoulder
			if not best or ratio > bestRatio then best, bestRatio = h, ratio end
		end
		return best and best.type
	end

	local function Hold(cell, type_, shoulder)
		local ix, iz = cell[1], cell[2]
		local key = iz * ROW + ix
		local c = painted[key]
		local hold = { type = type_, shoulder = shoulder and true or false }
		local cx, cz = ix * RoadPaint.ROAD_STEP + RoadPaint.ROAD_STEP / 2, iz * RoadPaint.ROAD_STEP + RoadPaint.ROAD_STEP / 2
		if not c then
			local seen = P.ReadType(cx, cz)
			local old = api.SetMapSquareTerrainType(cx, cz, type_)
			if type(old) ~= "number" then old = seen end
			if seen ~= nil and old ~= seen then P.mismatches = P.mismatches + 1 end
			c = { ix = ix, iz = iz, old = old or 0, refs = 0, holds = {} }
			painted[key] = c
			count = count + 1
			c.holds[1] = hold
			c.type = type_
		else
			c.holds[#c.holds + 1] = hold
			local want = Resolve(c)
			if want ~= c.type then api.SetMapSquareTerrainType(cx, cz, want) end -- over a painted square: its old type is kept
			c.type = want -- what it shows (Reapply, Probe)
		end
		c.refs = #c.holds
		return key, hold
	end

	-- One holder lets go (`hold`; nil: the latest). The square shows what the rest hold, or its old type if none are left.
	local function Release(key, hold)
		local c = painted[key]
		if not c then return end
		local at = #c.holds
		if hold then
			at = nil
			for i, h in ipairs(c.holds) do if h == hold then at = i break end end
			if not at then return end
		end
		table.remove(c.holds, at)
		c.refs = #c.holds
		local cx, cz = CellCentre(c)
		if c.refs <= 0 then
			api.SetMapSquareTerrainType(cx, cz, c.old)
			painted[key] = nil
			count = count - 1
		else
			local want = Resolve(c)
			if want ~= c.type then api.SetMapSquareTerrainType(cx, cz, want) end
			c.type = want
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

	-- shoulder: nil, or { type =, width = elmos } (width after RoadPaint.ShoulderWidth: a band too narrow has none).
	-- Returns the id, the number of squares, and how many of them are shoulder (and the reason if none was made though asked).
	function P.AddRoad(points, width, type_, shoulder, extra)
		type_ = type_ or RoadPaint.ROAD_TYPE
		width = width or 24
		local copy = {}
		for i, p in ipairs(points) do copy[i] = { p[1], p[2] } end
		local sw, why
		if shoulder and shoulder.type then
			sw, why = RoadPaint.ShoulderWidth(width, shoulder.width)
		end
		local road = { points = copy, width = width, type = type_, keys = {}, holds = {} }
		if extra and type(extra.meta) == "string" then road.meta = extra.meta end
		if sw then road.shoulderType, road.shoulderWidth = shoulder.type, sw end
		local shoulders = 0
		for _, cell in ipairs(RoadPaint.StripCells(copy, width, sw)) do
			local isShoulder = cell[3] and true or false
			local key, hold = Hold(cell, isShoulder and shoulder.type or type_, isShoulder)
			road.keys[#road.keys + 1] = key
			road.holds[#road.holds + 1] = hold
			if isShoulder then shoulders = shoulders + 1 end
		end
		local id = extra and tonumber(extra.id)
		if not id or id < 1 or id % 1 ~= 0 or roads[id] then id = nextRoad end -- (a wanted id that is taken is not given)
		nextRoad = math.max(nextRoad, id + 1)
		roads[id] = road
		return id, #road.keys, shoulders, why
	end

	local resolver
	function P.SetResolver(fn) resolver = fn end

	function P.RemoveRoad(id)
		local road = roads[id]
		if not road then return 0 end
		for i, key in ipairs(road.keys) do Release(key, road.holds[i]) end
		roads[id] = nil
		return #road.keys
	end

	function P.Restore(x1, z1, x2, z2)
		local n = 0
		for _, cell in ipairs(RoadPaint.RectCells(x1, z1, x2, z2)) do
			local key = cell[2] * ROW + cell[1]
			local c = painted[key]
			if c then
				while painted[key] do Release(key) end -- all holders go
				n = n + 1
			end
		end
		return n
	end

	function P.RestoreAll()
		local n = 0
		for key, c in pairs(painted) do
			local cx, cz = CellCentre(c)
			api.SetMapSquareTerrainType(cx, cz, c.old)
			painted[key] = nil
			n = n + 1
		end
		for id in pairs(roads) do roads[id] = nil end
		count, nextRoad = 0, 1
		return n
	end

	function P.Count() return count end
	function P.Step() return RoadPaint.ROAD_STEP end -- the typemap cell this painter works in (DetectCell sets it)

	-- The engine's typemap is engine-side state: a process restart (the engine's own save loaded) puts it back to the
	-- map's, while this Lua state (what is painted, the roads) may live on. Reapply paints every held square as it
	-- was last painted (the `old` types stay the ones first seen: the map's own, which is what the typemap holds again
	-- after such a restart) and puts the anchor back if it is on. Returns the number of squares painted.
	function P.Reapply()
		local n = 0
		for _, c in pairs(painted) do
			api.SetMapSquareTerrainType(c.ix * RoadPaint.ROAD_STEP + RoadPaint.ROAD_STEP / 2, c.iz * RoadPaint.ROAD_STEP + RoadPaint.ROAD_STEP / 2, c.type or RoadPaint.ROAD_TYPE)
			n = n + 1
		end
		if anchor and anchor.on then api.SetMapSquareTerrainType(anchor.x, anchor.z, anchor.type) end
		return n
	end

	-- One held square: does the typemap still read what was painted there? true / false, or nil if nothing is held
	-- (or it cannot be read). One GetGroundInfo call: cheap enough to ask every second or so.
	function P.Probe()
		local _, c = next(painted)
		if not c then return nil end
		local seen = P.ReadType(c.ix * RoadPaint.ROAD_STEP + RoadPaint.ROAD_STEP / 2, c.iz * RoadPaint.ROAD_STEP + RoadPaint.ROAD_STEP / 2)
		if seen == nil then return nil end
		return seen == (c.type or RoadPaint.ROAD_TYPE)
	end

	-- The heuristic anchor: one square at a fixed type, kept apart from `painted` and `roads` so that
	-- clearing, saving and loading roads never restore it. Calling AnchorOn again repaints the same
	-- square (the old type stays the one first seen).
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
			if r.meta then
				out[#out + 1] = string.format("{id=%d,m=%q}", id, r.meta) -- (made again from the note: see SetResolver)
			else
				local pts = {}
				for _, p in ipairs(r.points) do pts[#pts + 1] = string.format("%.2f,%.2f", p[1], p[2]) end
				local cross = r.shoulderType and string.format(",st=%d,sw=%.2f", r.shoulderType, r.shoulderWidth) or "" -- (absent: no shoulder; old texts have none)
				out[#out + 1] = string.format("{type=%d,width=%.2f%s,pts={%s}}", r.type, r.width, cross, table.concat(pts, ","))
			end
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
		local made, skipped = 0, 0
		-- roads with an id of their own first (the numbers of the others are then the ones that are left)
		local order = {}
		for _, r in ipairs(data.roads) do if type(r) == "table" and r.id then order[#order + 1] = r end end
		for _, r in ipairs(data.roads) do if type(r) == "table" and not r.id then order[#order + 1] = r end end
		for _, r in ipairs(order) do
			if type(r.m) == "string" then
				local points, width, type_, shoulder = nil, nil, nil, nil
				if resolver then
					local ok, a, b, c, d = pcall(resolver, r.m)
					if ok then points, width, type_, shoulder = a, b, c, d end
				end
				if points and #points >= 2 and width and type_ then
					P.AddRoad(points, width, type_, shoulder, { id = tonumber(r.id), meta = r.m })
					made = made + 1
				else
					skipped = skipped + 1 -- (no resolver, or the note makes no road)
				end
			elseif type(r.pts) == "table" and #r.pts >= 2 and #r.pts % 2 == 0 then
				local points = {}
				for i = 1, #r.pts, 2 do points[#points + 1] = { r.pts[i], r.pts[i + 1] } end
				local st, sw = tonumber(r.st), tonumber(r.sw)
				P.AddRoad(points, tonumber(r.width), tonumber(r.type), st and sw and { type = st, width = sw } or nil)
				made = made + 1
			end
		end
		P.skipped = skipped
		return made, skipped
	end

	return P
end

return RoadPaint
