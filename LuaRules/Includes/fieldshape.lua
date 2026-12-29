--------------------------------------------------------------------------------
-- fieldshape.lua
--
-- The geometry of a field: an outline of posts, and the furrows that fill it.
-- Pure Lua, no Spring dependency. Knows nothing of units, workers or crops.
--
--   outline  Array of {x = , z = }, in order around the field (either way round), at
--            least 3. The last point joins back to the first. May be concave, but its
--            edges must not cross or touch (IsSimple).
--   furrow   {x1, z1, x2, z2, length, row, strip}: a line to walk from (x1, z1) to (x2, z2).
--            Alternate rows run opposite ways, so the end of one is near the start of
--            the next. A row that crosses a dent or bad ground gives several furrows.
--            strip is the ground it covers, for drawing: the x, z of four corners, going
--            round. It is one row wide and reaches the outline, cut off along the edge there.
--
-- Nothing here changes its arguments. Results depend only on the arguments (ties are
-- broken by index), so synced code can use all of it.
--------------------------------------------------------------------------------

local FieldShape = {}

local sqrt, abs, floor, huge = math.sqrt, math.abs, math.floor, math.huge
local EPSILON = 0.001

local function Distance(ax, az, bx, bz)
	return sqrt((bx - ax) ^ 2 + (bz - az) ^ 2)
end

-- Distance from a point to the segment a-b
local function DistanceToEdge(x, z, a, b)
	local dx, dz = b.x - a.x, b.z - a.z
	local len2 = dx * dx + dz * dz
	local t = len2 > 0 and ((x - a.x) * dx + (z - a.z) * dz) / len2 or 0
	t = math.max(0, math.min(1, t))
	return Distance(x, z, a.x + t * dx, a.z + t * dz)
end

FieldShape.DistanceToEdge = DistanceToEdge

-- Which side of the line a-b is c on? > 0, < 0, or 0 if in line
local function Side(a, b, c)
	return (b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x)
end

-- c is known to be in line with a-b: is it between them?
local function Between(a, b, c)
	return math.min(a.x, b.x) <= c.x and c.x <= math.max(a.x, b.x)
		and math.min(a.z, b.z) <= c.z and c.z <= math.max(a.z, b.z)
end

-- Do the segments a-b and c-d cross or touch?
local function SegmentsMeet(a, b, c, d)
	local s1, s2 = Side(a, b, c), Side(a, b, d)
	local s3, s4 = Side(c, d, a), Side(c, d, b)
	if ((s1 > 0 and s2 < 0) or (s1 < 0 and s2 > 0))
		and ((s3 > 0 and s4 < 0) or (s3 < 0 and s4 > 0)) then
		return true
	end
	return (s1 == 0 and Between(a, b, c)) or (s2 == 0 and Between(a, b, d))
		or (s3 == 0 and Between(c, d, a)) or (s4 == 0 and Between(c, d, b))
end

-- Area enclosed, in square elmos
function FieldShape.Area(outline)
	local sum = 0
	for i, a in ipairs(outline) do
		local b = outline[i % #outline + 1]
		sum = sum + a.x * b.z - b.x * a.z
	end
	return abs(sum) / 2
end

-- Total length of the edges (what a wall or hedge around the field would need)
function FieldShape.Perimeter(outline)
	local sum = 0
	for i, a in ipairs(outline) do
		local b = outline[i % #outline + 1]
		sum = sum + Distance(a.x, a.z, b.x, b.z)
	end
	return sum
end

-- Is this a usable outline? At least 3 points, some area, and no edges that cross,
-- touch, or double back on themselves.
function FieldShape.IsSimple(outline)
	local n = #outline
	if n < 3 or FieldShape.Area(outline) < EPSILON then
		return false
	end
	for i = 1, n do
		local a, b = outline[i], outline[i % n + 1]
		local c = outline[(i + 1) % n + 1]
		if a.x == b.x and a.z == b.z then
			return false -- two posts in the same place
		end
		-- the next edge shares b, so it may only fail by folding back along this one
		if Side(a, b, c) == 0 and (a.x - b.x) * (c.x - b.x) + (a.z - b.z) * (c.z - b.z) > 0 then
			return false
		end
		for j = i + 2, n do
			if not (i == 1 and j == n) then -- the last edge is next to the first
				if SegmentsMeet(a, b, outline[j], outline[j % n + 1]) then
					return false
				end
			end
		end
	end
	return true
end

-- Is the point inside the outline?
function FieldShape.Contains(outline, x, z)
	local inside = false
	for i, a in ipairs(outline) do
		local b = outline[i % #outline + 1]
		if (a.z > z) ~= (b.z > z) and x < a.x + (z - a.z) / (b.z - a.z) * (b.x - a.x) then
			inside = not inside
		end
	end
	return inside
end

-- How far the point is from the field: 0 inside, else the distance to the nearest edge
function FieldShape.DistanceTo(outline, x, z)
	if FieldShape.Contains(outline, x, z) then return 0 end
	local best = huge
	for i, a in ipairs(outline) do
		best = math.min(best, DistanceToEdge(x, z, a, outline[i % #outline + 1]))
	end
	return best
end

-- Every square of a `size`-elmo grid that the field covers any part of (one it only touches
-- does not count). Returns two arrays, the squares' x and z numbers, from 0.
function FieldShape.Squares(outline, size)
	local rows = {} -- rows[iz] = {[ix] = true}
	local function Mark(iz, x1, x2)
		rows[iz] = rows[iz] or {}
		for ix = floor((x1 + EPSILON) / size), floor((x2 - EPSILON) / size) do
			rows[iz][ix] = true
		end
	end
	local zMin, zMax = huge, -huge
	-- squares that an edge goes through
	for i, a in ipairs(outline) do
		local b = outline[i % #outline + 1]
		if a.z > b.z then a, b = b, a end
		zMin, zMax = math.min(zMin, a.z), math.max(zMax, b.z)
		for iz = floor((a.z + EPSILON) / size), floor((b.z - EPSILON) / size) do
			local z1, z2 = math.max(a.z, iz * size), math.min(b.z, (iz + 1) * size)
			local x1 = a.x + (b.x - a.x) * (z1 - a.z) / (b.z - a.z)
			local x2 = a.x + (b.x - a.x) * (z2 - a.z) / (b.z - a.z)
			Mark(iz, math.min(x1, x2), math.max(x1, x2))
		end
	end
	-- and those inside, a row at a time. The line is a hair off the middle of the row, as
	-- that is just where posts stand, and an edge lying along it would be missed.
	for iz = floor(zMin / size), floor(zMax / size) do
		for _, z in ipairs({ (iz + 0.5) * size - 0.01, (iz + 0.5) * size + 0.01 }) do
			local crossings = {}
			for i, a in ipairs(outline) do
				local b = outline[i % #outline + 1]
				if (a.z > z) ~= (b.z > z) then
					crossings[#crossings + 1] = a.x + (z - a.z) / (b.z - a.z) * (b.x - a.x)
				end
			end
			table.sort(crossings)
			for k = 1, #crossings, 2 do
				Mark(iz, crossings[k], crossings[k + 1])
			end
		end
	end
	local xs, zs = {}, {}
	for iz = floor(zMin / size), floor(zMax / size) do
		local list = {}
		for ix in pairs(rows[iz] or {}) do list[#list + 1] = ix end
		table.sort(list)
		for _, ix in ipairs(list) do
			xs[#xs + 1], zs[#zs + 1] = ix, iz
		end
	end
	return xs, zs
end

-- Does going round `a` with the inside of it on one hand ever have the inside of b there
-- too? Its edges are looked at piece by piece, cut wherever they touch a corner of b.
local function InsideMeets(a, b)
	local turn = 0
	for i, p in ipairs(a) do
		local q = a[i % #a + 1]
		turn = turn + (p.x * q.z - q.x * p.z)
	end
	turn = turn > 0 and 1 or -1
	for i, p in ipairs(a) do
		local q = a[i % #a + 1]
		local length = Distance(p.x, p.z, q.x, q.z)
		local dx, dz = (q.x - p.x) / length, (q.z - p.z) / length
		local cuts = { 0, length }
		for _, c in ipairs(b) do
			if Side(p, q, c) == 0 and Between(p, q, c) then
				cuts[#cuts + 1] = Distance(p.x, p.z, c.x, c.z)
			end
		end
		table.sort(cuts)
		for k = 1, #cuts - 1 do
			if cuts[k + 1] - cuts[k] > 0.1 then
				local t = (cuts[k] + cuts[k + 1]) / 2
				local x, z = p.x + dx * t - dz * turn * 0.05, p.z + dz * t + dx * turn * 0.05
				if FieldShape.Contains(b, x, z) then return true end
			end
		end
	end
	return false
end

-- Do two outlines overlap? Sharing a corner or an edge, or part of one, does not count.
function FieldShape.Overlap(a, b)
	for i, p in ipairs(a) do
		local q = a[i % #a + 1]
		for j, r in ipairs(b) do
			local s = b[j % #b + 1]
			local s1, s2, s3, s4 = Side(p, q, r), Side(p, q, s), Side(r, s, p), Side(r, s, q)
			if ((s1 > 0 and s2 < 0) or (s1 < 0 and s2 > 0)) and ((s3 > 0 and s4 < 0) or (s3 < 0 and s4 > 0)) then
				return true -- two edges cross
			end
		end
	end
	return InsideMeets(a, b) or InsideMeets(b, a)
end

-- Adds a post by splitting the nearest edge that can take it without edges crossing.
-- A post outside the field pushes the boundary out, one inside dents it in.
-- Returns the new outline and the index of the new post, or nil if no edge can take it.
-- With fewer than 3 posts there is no field yet, so the post just goes on the end.
--   accept   (optional) function(new outline) -> boolean: anything else it has to satisfy
function FieldShape.Insert(outline, x, z, accept)
	local function Fits(new)
		return FieldShape.IsSimple(new) and (not accept or accept(new))
	end
	local n = #outline
	local post = { x = x, z = z }
	local function With(index)
		local new = {}
		for i = 1, n do new[i] = outline[i] end
		table.insert(new, index, post)
		return new
	end

	if n < 2 then
		if n == 1 and outline[1].x == x and outline[1].z == z then return nil end
		return With(n + 1), n + 1
	elseif n == 2 then
		local new = With(3)
		if Fits(new) then return new, 3 end
		return nil
	end

	local edges = {}
	for i, a in ipairs(outline) do
		local b = outline[i % n + 1]
		edges[i] = {
			index = i,
			dist = DistanceToEdge(x, z, a, b),
			-- a post beyond a corner is equally near both its edges: take the shorter detour
			detour = Distance(a.x, a.z, x, z) + Distance(x, z, b.x, b.z) - Distance(a.x, a.z, b.x, b.z),
		}
	end
	table.sort(edges, function(p, q)
		if p.dist ~= q.dist then return p.dist < q.dist end
		if p.detour ~= q.detour then return p.detour < q.detour end
		return p.index < q.index
	end)
	for _, edge in ipairs(edges) do
		local new = With(edge.index + 1)
		if Fits(new) then
			return new, edge.index + 1
		end
	end
	return nil
end

-- Unit vector along the longest edge: the way the furrows run, since long furrows mean
-- fewer turns.
function FieldShape.Direction(outline)
	local best, dx, dz = 0, 1, 0
	for i, a in ipairs(outline) do
		local b = outline[i % #outline + 1]
		local length = Distance(a.x, a.z, b.x, b.z)
		if length > best + EPSILON then
			best, dx, dz = length, (b.x - a.x) / length, (b.z - a.z) / length
		end
	end
	return dx, dz
end

-- Fills the outline with furrows. Returns an array of furrows and their total length.
-- options (all optional):
--   spacing    elmos between rows (16)
--   margin     elmos left clear at each end of a furrow, to turn in (8)
--   minLength  shorter furrows are dropped (16)
--   across     true to run at right angles to the longest edge
--   usable     function(x, z) -> boolean: can this spot be worked? (slope, water,
--              buildings). Tested every `step` elmos; furrows stop at bad ground.
--   step       (8)
function FieldShape.Furrows(outline, options)
	options = options or {}
	local spacing = options.spacing or 16
	local margin = options.margin or 8
	local minLength = options.minLength or 16
	local usable = options.usable
	local step = options.step or 8

	-- Work in (u, v): u along the rows, v across them
	local dx, dz = FieldShape.Direction(outline)
	if options.across then dx, dz = -dz, dx end
	local us, vs = {}, {}
	local vMin, vMax = huge, -huge
	for i, p in ipairs(outline) do
		us[i] = p.x * dx + p.z * dz
		vs[i] = p.z * dx - p.x * dz
		vMin, vMax = math.min(vMin, vs[i]), math.max(vMax, vs[i])
	end

	local furrows, total = {}, 0
	local rows = floor((vMax - vMin) / spacing + EPSILON)
	local first = vMin + ((vMax - vMin) - (rows - 1) * spacing) / 2 -- share the slack

	-- Where the boundary meets the line at v, starting from edge i and following it round any
	-- bends. If it turns back before it gets there, returns the point where it does. (u, v)
	local n = #outline
	local function EdgeAt(i, v)
		for _ = 1, n do
			local j = i % n + 1
			local lo, hi = math.min(vs[i], vs[j]), math.max(vs[i], vs[j])
			if v >= lo and v <= hi and lo < hi then
				return us[i] + (v - vs[i]) / (vs[j] - vs[i]) * (us[j] - us[i]), v
			end
			local up = v > hi
			local forward = (vs[j] > vs[i]) == up -- is it the end of the edge that is nearer to v?
			local corner = forward and j or i
			local beyond = forward and j % n + 1 or (i - 2) % n + 1
			if vs[beyond] == vs[corner] or (vs[beyond] > vs[corner]) ~= up then
				return us[corner], vs[corner]
			end
			i = forward and j or beyond -- (edge i is the one from corner i to the next)
		end
		return us[i], vs[i]
	end

	-- How far along the row at v a furrow can go towards the crossing c, where the row runs into
	-- edge c.edge. out: 1 if that is up the row, -1 if down. Where the fence is nearly in line
	-- with the row only a sliver of it is inside by then, so it stops short of that, when one
	-- side of the row has been cut off by LEAN more than the middle.
	local LEAN = spacing
	local function Limit(c, v, out)
		local ua, ub = EdgeAt(c.edge, v - spacing / 2), EdgeAt(c.edge, v + spacing / 2)
		local near = out * math.min(out * ua, out * ub)
		return out * math.min(out * c.u, out * near + LEAN)
	end

	-- edge1, edge2: the edges that the furrow runs up to, or nil at an end that stops at
	-- bad ground
	local function Add(u1, u2, v, row, edge1, edge2)
		local length = u2 - u1
		if length < minLength then return end
		local va, vb = v - spacing / 2, v + spacing / 2
		-- the ends of the strip's two sides, (ua, va) and (ub, vb), at the start (1) and end (2)
		local function End(u, edge, side)
			if edge then return EdgeAt(edge, side) end
			return u, side
		end
		local ua1, va1 = End(u1, edge1, va)
		local ua2, va2 = End(u2, edge2, va)
		local ub1, vb1 = End(u1, edge1, vb)
		local ub2, vb2 = End(u2, edge2, vb)
		-- no end leans by more than LEAN each way: see Limit
		ua1, ub1 = math.max(ua1, ub1 - 2 * LEAN), math.max(ub1, ua1 - 2 * LEAN)
		ua2, ub2 = math.min(ua2, ub2 + 2 * LEAN), math.min(ub2, ua2 + 2 * LEAN)
		if ua1 > ua2 then ua1, ua2 = (ua1 + ua2) / 2, (ua1 + ua2) / 2 end -- a sharp corner
		if ub1 > ub2 then ub1, ub2 = (ub1 + ub2) / 2, (ub1 + ub2) / 2 end
		local strip = {
			ua1 * dx - va1 * dz, ua1 * dz + va1 * dx, ua2 * dx - va2 * dz, ua2 * dz + va2 * dx,
			ub2 * dx - vb2 * dz, ub2 * dz + vb2 * dx, ub1 * dx - vb1 * dz, ub1 * dz + vb1 * dx,
		}
		if row % 2 == 0 then u1, u2 = u2, u1 end
		furrows[#furrows + 1] = {
			x1 = u1 * dx - v * dz, z1 = u1 * dz + v * dx,
			x2 = u2 * dx - v * dz, z2 = u2 * dz + v * dx,
			length = length, row = row, strip = strip,
		}
		total = total + length
	end

	for row = 1, rows do
		local v = first + (row - 1) * spacing
		local crossings = {}
		for i = 1, #outline do
			local j = i % #outline + 1
			if (vs[i] > v) ~= (vs[j] > v) then
				crossings[#crossings + 1] = { u = (EdgeAt(i, v)), edge = i }
			end
		end
		table.sort(crossings, function(p, q)
			if p.u ~= q.u then return p.u < q.u end
			return p.edge < q.edge
		end)

		local from = #furrows + 1
		for k = 1, #crossings, 2 do
			local u1, u2 = Limit(crossings[k], v, -1) + margin, Limit(crossings[k + 1], v, 1) - margin
			local edge1, edge2 = crossings[k].edge, crossings[k + 1].edge
			if not usable then
				Add(u1, u2, v, row, edge1, edge2)
			elseif u2 > u1 then
				local samples = math.max(1, math.ceil((u2 - u1) / step))
				local start, last
				for s = 0, samples do
					local u = u1 + (u2 - u1) * s / samples
					if usable(u * dx - v * dz, u * dz + v * dx) then
						start = start or u
						last = u
					elseif start then
						Add(start, last, v, row, start == u1 and edge1 or nil, nil)
						start = nil
					end
				end
				if start then Add(start, last, v, row, start == u1 and edge1 or nil, edge2) end
			end
		end
		-- a row walked backwards meets its pieces in the opposite order too
		if row % 2 == 0 then
			local to = #furrows
			while from < to do
				furrows[from], furrows[to] = furrows[to], furrows[from]
				from, to = from + 1, to - 1
			end
		end
	end
	return furrows, total
end

-- A band along the outline, for the ground by the fence that is too awkward a
-- shape to plough. One piece for each edge, or more if there is bad ground on the way.
--   width     how far it reaches into the field
--   outside   and how far out of it
--   usable    (optional) function(x, z) -> boolean, as for Furrows
-- Returns an array of pieces, each the x, z of four corners: along the fence, then back
-- along the inside, always the same way round.
function FieldShape.Verge(outline, width, outside, usable)
	local STEP = 16
	local n = #outline
	local turn = 0
	for i, p in ipairs(outline) do
		local q = outline[i % n + 1]
		turn = turn + (p.x * q.z - q.x * p.z)
	end
	-- Go round so that the inside is always on the same hand
	local points = {}
	for i = 1, n do
		points[i] = turn > 0 and outline[i] or outline[n + 1 - i]
	end
	local dx, dz = {}, {}
	for i, p in ipairs(points) do
		local q = points[i % n + 1]
		local length = Distance(p.x, p.z, q.x, q.z)
		dx[i], dz[i] = (q.x - p.x) / length, (q.z - p.z) / length
	end
	-- The point `w` in from both the edges that meet at corner i (less at a sharp one), or out
	-- from them if it is negative
	local function Inner(i, w)
		local k = (i - 2) % n + 1 -- the edge before it
		local mx, mz = -dz[k] - dz[i], dx[k] + dx[i]
		local length = sqrt(mx * mx + mz * mz)
		if length < 0.01 then return points[i].x, points[i].z end
		local reach = w * math.min(2 / length, 1.8)
		return points[i].x + mx / length * reach, points[i].z + mz / length * reach
	end

	local pieces = {}
	for i, a in ipairs(points) do
		local j = i % n + 1
		local b = points[j]
		local edgeLength = Distance(a.x, a.z, b.x, b.z)
		local steps = math.max(math.ceil(edgeLength / STEP), 1)
		local w = width
		local ax, az, bx, bz
		local oax, oaz = Inner(i, -outside)
		local obx, obz = Inner(j, -outside)
		-- narrower, if the field is too narrow for it here
		while w >= 2 do
			ax, az = Inner(i, w)
			bx, bz = Inner(j, w)
			if (bx - ax) * dx[i] + (bz - az) * dz[i] < 0 then -- a short edge: it comes to a point
				ax, az = (ax + bx) / 2, (az + bz) / 2
				bx, bz = ax, az
			end
			local fits = true
			for s = 0, steps do
				fits = fits and FieldShape.Contains(outline, ax + (bx - ax) * s / steps, az + (bz - az) * s / steps)
			end
			if fits then break end
			w = w * 0.75
		end
		if w >= 2 then
			-- Beside a sharp corner a short edge can fold over: that one stays inside the fence
			local ox, oz = obx - oax, obz - oaz
			if ox * dx[i] + oz * dz[i] < 0 or ox * (az - oaz) - oz * (ax - oax) < 0 or ox * (bz - obz) - oz * (bx - obx) < 0 then
				oax, oaz, obx, obz = a.x, a.z, b.x, b.z
			end
			local function Add(t1, t2)
				pieces[#pieces + 1] = {
					oax + (obx - oax) * t1, oaz + (obz - oaz) * t1, oax + (obx - oax) * t2, oaz + (obz - oaz) * t2,
					ax + (bx - ax) * t2, az + (bz - az) * t2, ax + (bx - ax) * t1, az + (bz - az) * t1,
				}
			end
			local start
			for s = 1, steps do
				local t = (s - 0.5) / steps
				local ox, oz = a.x + (b.x - a.x) * t, a.z + (b.z - a.z) * t
				local ix, iz = ax + (bx - ax) * t, az + (bz - az) * t
				local good = not usable or usable((ox + ix) / 2, (oz + iz) / 2)
				if good and not start then
					start = s - 1
				elseif not good and start then
					Add(start / steps, (s - 1) / steps)
					start = nil
				end
			end
			if start then Add(start / steps, 1) end
		end
	end
	return pieces
end

-- Where the furrows stop inside the field, rather than at the fence: at a steep bank, a river, a
-- tree. For patches of scrub over the edge of the ploughing, which would else be a hard one.
--   away     nothing this near to the fence, which has the band
--   apart    how far apart they are, at least
--   skip     (optional) function(x, z) -> true to have none there
-- Returns an array of {x, z}.
function FieldShape.RaggedEdges(outline, furrows, away, apart, skip)
	local SPACING = 16
	local dx, dz = FieldShape.Direction(outline)
	local function Point(u, v) return u * dx - v * dz, u * dz + v * dx end
	local byRow, all = {}, {}
	for i, f in ipairs(furrows) do
		local u1, u2 = f.x1 * dx + f.z1 * dz, f.x2 * dx + f.z2 * dz
		local r = { row = f.row, from = math.min(u1, u2), to = math.max(u1, u2), v = f.z1 * dx - f.x1 * dz }
		all[i] = r
		byRow[f.row] = byRow[f.row] or {}
		table.insert(byRow[f.row], r)
	end
	local function Ploughed(row, u)
		for _, r in ipairs(byRow[row] or {}) do
			if u > r.from - SPACING / 2 and u < r.to + SPACING / 2 then return true end
		end
		return false
	end

	local points = {}
	-- beyondU, beyondV is on the unploughed side
	local function Try(u, v, beyondU, beyondV)
		local x, z = Point(u, v)
		local bx, bz = Point(beyondU, beyondV)
		if not FieldShape.Contains(outline, bx, bz) then return end
		for i, a in ipairs(outline) do
			if DistanceToEdge(bx, bz, a, outline[i % #outline + 1]) < away then return end
		end
		if skip and skip(x, z) then return end
		for _, p in ipairs(points) do
			if (p.x - x) ^ 2 + (p.z - z) ^ 2 < apart * apart then return end
		end
		points[#points + 1] = { x = x, z = z }
	end
	for _, r in ipairs(all) do -- the ends first, then along the sides
		Try(r.from - 4, r.v, r.from - SPACING, r.v)
		Try(r.to + 4, r.v, r.to + SPACING, r.v)
	end
	for _, r in ipairs(all) do
		for side = -1, 1, 2 do
			for u = r.from + SPACING / 2, r.to, SPACING do
				if not Ploughed(r.row + side, u) then
					Try(u, r.v + side * SPACING * 0.6, u, r.v + side * SPACING)
				end
			end
		end
	end
	return points
end

-- The patch of trodden ground in the gateway: a rectangle, `outside` elmos of it outside the
-- fence. Its edges are meant to fade out, so it may reach past a corner a little, but it is
-- made smaller where the field is narrow. (outX, outZ) is the way out through the gate at x, z.
-- Returns its corners as Verge does: along the outside, then back along the inside.
function FieldShape.Gateway(outline, x, z, outX, outZ, width, depth, outside)
	local ax, az = -outZ, outX -- along the fence, with the inside on the same hand as in Verge
	local scale = 1
	local function Inside(across, inwards)
		return FieldShape.Contains(outline, x + (ax * across * width / 2 - outX * inwards * depth) * scale,
			z + (az * across * width / 2 - outZ * inwards * depth) * scale)
	end
	while scale > 0.45 and not (Inside(0.55, 0.15) and Inside(-0.55, 0.15)
		and Inside(0.55, 0.6) and Inside(-0.55, 0.6) and Inside(0, 0.85)) do
		scale = scale - 0.1
	end
	local half, inwards, out = width / 2 * scale, depth * scale, outside * scale
	return {
		x - ax * half + outX * out, z - az * half + outZ * out, x + ax * half + outX * out, z + az * half + outZ * out,
		x + ax * half - outX * inwards, z + az * half - outZ * inwards, x - ax * half - outX * inwards, z - az * half - outZ * inwards,
	}
end

-- Marks each furrow with furrow.patch, a number shared by all those that can be reached
-- from one another by stepping from row to row. (Good ground either side of a river, say,
-- makes two patches.) Returns the number of patches.
function FieldShape.MarkPatches(furrows)
	if #furrows == 0 then return 0 end
	local f = furrows[1]
	local dx, dz = (f.x2 - f.x1) / f.length, (f.z2 - f.z1) / f.length
	local parent, from, to, byRow = {}, {}, {}, {}
	for i, f in ipairs(furrows) do
		local u1, u2 = f.x1 * dx + f.z1 * dz, f.x2 * dx + f.z2 * dz
		parent[i], from[i], to[i] = i, math.min(u1, u2), math.max(u1, u2)
		byRow[f.row] = byRow[f.row] or {}
		table.insert(byRow[f.row], i)
	end
	local function Root(i)
		while parent[i] ~= i do i = parent[i] end
		return i
	end
	for i, f in ipairs(furrows) do
		for _, j in ipairs(byRow[f.row + 1] or {}) do
			if from[i] < to[j] and from[j] < to[i] then -- side by side somewhere
				local a, b = Root(i), Root(j)
				parent[math.max(a, b)] = math.min(a, b)
			end
		end
	end
	local number, count = {}, 0
	for i, f in ipairs(furrows) do
		local root = Root(i)
		if not number[root] then
			count = count + 1
			number[root] = count
		end
		f.patch = number[root]
	end
	return count
end

-- Which patches can be walked to from x, z? Spreads out over a grid of `cell` elmos from
-- there until every patch is found or there is nowhere left to go.
--   walkable   function(x, z) -> boolean: can folk stand here?
--   margin     how far beyond the furrows to look for a way round (512)
-- Returns {[patch] = true}. Call MarkPatches first.
function FieldShape.ReachablePatches(furrows, x, z, walkable, margin)
	local CELL = 16
	-- One number for each cell. The engine's Lua numbers are 32-bit floats, exact only up to
	-- 2^24, so the multiplier can't be much bigger. 64: cells may be a little off the map.
	local function Key(cx, cz)
		return (cx + 64) * 4096 + cz + 64
	end
	margin = margin or 512
	local reached, wanted, left = {}, {}, 0
	local ix, iz = floor(x / CELL), floor(z / CELL)
	local xMin, xMax, zMin, zMax = ix, ix, iz, iz
	local counted = {}
	for _, f in ipairs(furrows) do
		if not counted[f.patch] then
			counted[f.patch] = true
			left = left + 1
		end
		for _, t in ipairs({ 0, 0.5, 1 }) do
			local cx = floor((f.x1 + (f.x2 - f.x1) * t) / CELL)
			local cz = floor((f.z1 + (f.z2 - f.z1) * t) / CELL)
			local key = Key(cx, cz)
			wanted[key] = wanted[key] or {}
			wanted[key][f.patch] = true
			xMin, xMax = math.min(xMin, cx), math.max(xMax, cx)
			zMin, zMax = math.min(zMin, cz), math.max(zMax, cz)
		end
	end
	local extra = floor(margin / CELL)
	xMin, xMax, zMin, zMax = xMin - extra, xMax + extra, zMin - extra, zMax + extra

	local queueX, queueZ, head = { ix }, { iz }, 1
	local seen = { [Key(ix, iz)] = true }
	local function Try(cx, cz)
		if cx < xMin or cx > xMax or cz < zMin or cz > zMax then return end
		local key = Key(cx, cz)
		if seen[key] then return end
		seen[key] = true
		if walkable((cx + 0.5) * CELL, (cz + 0.5) * CELL) then
			queueX[#queueX + 1], queueZ[#queueZ + 1] = cx, cz
		end
	end
	while left > 0 and queueX[head] do
		local cx, cz = queueX[head], queueZ[head]
		head = head + 1
		for patch in pairs(wanted[Key(cx, cz)] or {}) do
			if not reached[patch] then
				reached[patch] = true
				left = left - 1
			end
		end
		Try(cx + 1, cz)
		Try(cx - 1, cz)
		Try(cx, cz + 1)
		Try(cx, cz - 1)
	end
	return reached
end

-- Does the straight line from x1, z1 to x2, z2 cross the boundary?
local function Crosses(outline, x1, z1, x2, z2)
	local function Side(ax, az, bx, bz, px, pz) return (bx - ax) * (pz - az) - (bz - az) * (px - ax) end
	for i, a in ipairs(outline) do
		local b = outline[i % #outline + 1]
		local s1, s2 = Side(a.x, a.z, b.x, b.z, x1, z1), Side(a.x, a.z, b.x, b.z, x2, z2)
		if (s1 >= 0) ~= (s2 >= 0) then
			local t1, t2 = Side(x1, z1, x2, z2, a.x, a.z), Side(x1, z1, x2, z2, b.x, b.z)
			if (t1 >= 0) ~= (t2 >= 0) then return true end
		end
	end
	return false
end

-- Where to go next on the shortest way from x, z to tx, tz (both outside) that keeps out of
-- the outline: a point `clearance` beyond one of its corners. Returns nil if there is nothing
-- in the way, or no way round. walkable: optional function(x, z) -> can that point be used?
function FieldShape.WayRound(outline, x, z, tx, tz, clearance, walkable)
	if not Crosses(outline, x, z, tx, tz) then return nil end
	local n = #outline
	local spots = { { x = tx, z = tz, far = 0 } } -- far: how far it is from there to the end; next: the spot after it
	for i, c in ipairs(outline) do
		local a, b = outline[(i - 2) % n + 1], outline[i % n + 1]
		local la, lb = Distance(a.x, a.z, c.x, c.z), Distance(b.x, b.z, c.x, c.z)
		local dx = (c.x - a.x) / la + (c.x - b.x) / lb
		local dz = (c.z - a.z) / la + (c.z - b.z) / lb
		local length = sqrt(dx * dx + dz * dz)
		if length > 0.01 then -- (nobody need turn at a corner that is hardly a bend)
			local sx, sz = c.x + dx / length * clearance, c.z + dz / length * clearance
			if not FieldShape.Contains(outline, sx, sz) and (not walkable or walkable(sx, sz)) then
				spots[#spots + 1] = { x = sx, z = sz, far = math.huge }
			end
		end
	end
	-- Work back from the end, nearest first, until reaching a spot that can be walked straight to
	-- from the start by the shortest way
	local best, bestLength = nil, math.huge
	while true do
		local at
		for _, s in ipairs(spots) do
			if not s.done and s.far < math.huge and (not at or s.far < at.far) then at = s end
		end
		if not at or at.far >= bestLength then break end
		at.done = true
		local length = at.far + Distance(x, z, at.x, at.z)
		if length < bestLength and not Crosses(outline, x, z, at.x, at.z) then
			best, bestLength = at, length
		end
		for _, s in ipairs(spots) do
			if not s.done then
				local far = at.far + Distance(at.x, at.z, s.x, s.z)
				if far < s.far and not Crosses(outline, at.x, at.z, s.x, s.z) then s.far, s.next = far, at end
			end
		end
	end
	if not best then return nil end
	-- One that they have as good as reached: on to the next, even if the corner still hides it.
	-- (Leaving it out instead can send them back and forth between two ways round.)
	if best.next and Distance(x, z, best.x, best.z) < clearance / 2 then best = best.next end
	return best.x, best.z
end

return FieldShape
