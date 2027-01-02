--------------------------------------------------------------------------------
-- The shape of a road: control points -> a smooth curve -> samples -> the pieces it is drawn from.
-- Pure Lua, no Spring global. The painter (roadpaint.lua AddRoad takes the SAMPLES as its polyline), the preview and the
-- drawn road all call Sample on the same control points, so the band that is painted and the band that is seen are
-- the same curve (the design rule: roadtiers.lua).
--
--   Geom.Sample(ctrl, step)       ctrl = { {x, z}, ... } (2 or more). The curve is a CENTRIPETAL Catmull-Rom spline
--                                 (alpha 0.5: it does not overshoot or loop, and makes no cusp, however unevenly the points
--                                 are spaced), through every control point. Returns samples = { {x, z}, ... } in order,
--                                 the first and last being the end points and each control point being a sample, no
--                                 two neighbours further apart than `step` (default 8) elmos; and the indices of the
--                                 control points among the samples. nil, reason if it cannot be made.
--   Geom.Length(samples)          along the samples
--   Geom.MinRadius(samples)       the tightest bend: radius in elmos (math.huge if straight), and where { x, z }
--   Geom.Extend(samples, by)      the samples with one more point at each end, `by` elmos on along the end's direction: a copy.
--                                 For DRAWING only. The painter paints every square whose middle is within half the width of the
--                                 samples, so the painted band has a rounded end reaching half a width past the end point; a drawn
--                                 band extended by half a width there covers it (the tool's preview and gfx_roads.lua do)
--   Geom.Ribbon(samples, half)    the band of half-width `half` as pieces to draw: { { corners = {x, z of start left,
--                                 end left, end right, start right}, offset =, length = }, ... }, neighbouring pieces
--                                 sharing their corners (no gap or overlap on a bend). `offset` is how far along the
--                                 curve the piece starts. A call for each layer of a road (the verge, the core) with the
--                                 same samples gives the same pieces, so that the layers line up.
--------------------------------------------------------------------------------

local Geom = {}

Geom.STEP = 8
Geom.ALPHA = 0.5       -- centripetal
Geom.PIECE = 32        -- elmos: the longest piece of ribbon (a straight one)
Geom.MAX_TURN = math.rad(10) -- the most a piece's end may be turned from its start

local sqrt, abs = math.sqrt, math.abs

local function Dist(a, b)
	return sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
end

-- One segment of the spline, P1 to P2, with P0 before and P3 after (Barry and Goldman's pyramid)
local function Segment(P0, P1, P2, P3)
	local function Knot(a, b) return math.max(Dist(a, b) ^ Geom.ALPHA, 1e-6) end
	local t0 = 0
	local t1 = t0 + Knot(P0, P1)
	local t2 = t1 + Knot(P1, P2)
	local t3 = t2 + Knot(P2, P3)
	return function(u)
		local t = t1 + (t2 - t1) * u
		local function Mix(a, b, ta, tb, w) -- a at ta, b at tb, at time w
			local f = (w - ta) / (tb - ta)
			return { a[1] + (b[1] - a[1]) * f, a[2] + (b[2] - a[2]) * f }
		end
		local A1 = Mix(P0, P1, t0, t1, t)
		local A2 = Mix(P1, P2, t1, t2, t)
		local A3 = Mix(P2, P3, t2, t3, t)
		local B1 = Mix(A1, A2, t0, t2, t)
		local B2 = Mix(A2, A3, t1, t3, t)
		return Mix(B1, B2, t1, t2, t)
	end
end

function Geom.Sample(ctrl, step)
	step = step or Geom.STEP
	if type(ctrl) ~= "table" or #ctrl < 2 then return nil, "a road needs at least two points" end
	for i, p in ipairs(ctrl) do
		if type(p[1]) ~= "number" or type(p[2]) ~= "number" or p[1] ~= p[1] or p[2] ~= p[2] or abs(p[1]) == math.huge or abs(p[2]) == math.huge then
			return nil, "point " .. i .. " is not a place"
		end
		if i > 1 and Dist(ctrl[i - 1], p) < 1e-6 then return nil, "points " .. (i - 1) .. " and " .. i .. " are the same place" end
	end
	local n = #ctrl
	local function At(i) -- the points, with one more at each end: the reflection of the next one, so that the end is not bent
		if i < 1 then return { 2 * ctrl[1][1] - ctrl[2][1], 2 * ctrl[1][2] - ctrl[2][2] } end
		if i > n then return { 2 * ctrl[n][1] - ctrl[n - 1][1], 2 * ctrl[n][2] - ctrl[n - 1][2] } end
		return ctrl[i]
	end
	local samples, at = { { ctrl[1][1], ctrl[1][2] } }, { 1 }
	for i = 1, n - 1 do
		local f = Segment(At(i - 1), ctrl[i], ctrl[i + 1], At(i + 2))
		local last = ctrl[i + 1]
		-- split where two neighbours would be further apart than `step`, by halving: nothing is skipped
		local function Refine(u0, p0, u1, p1, depth)
			if Dist(p0, p1) <= step or depth >= 16 then
				samples[#samples + 1] = p1
				return
			end
			local um = (u0 + u1) / 2
			local pm = f(um)
			Refine(u0, p0, um, pm, depth + 1)
			Refine(um, pm, u1, p1, depth + 1)
		end
		local first = ctrl[i]
		local pieces = math.max(math.ceil(Dist(first, last) / step), 2) + 2 -- (a start, so that a bulge between two near points is not missed)
		local prevU, prevP = 0, first
		for k = 1, pieces do
			local u = k / pieces
			local p = k == pieces and { last[1], last[2] } or f(u)
			Refine(prevU, prevP, u, p, 0)
			prevU, prevP = u, p
		end
		samples[#samples] = { last[1], last[2] } -- exactly the control point
		at[#at + 1] = #samples
	end
	return samples, at
end

function Geom.Length(samples)
	local sum = 0
	for i = 2, #samples do sum = sum + Dist(samples[i - 1], samples[i]) end
	return sum
end

function Geom.Extend(samples, by)
	local out = {}
	for i, p in ipairs(samples) do out[i] = { p[1], p[2] } end
	local n = #out
	if n < 2 or not by or by <= 0 then return out end
	local function Beyond(a, b) -- a point `by` on from a, away from b
		local d = Dist(a, b)
		return { a[1] + (a[1] - b[1]) / d * by, a[2] + (a[2] - b[2]) / d * by }
	end
	table.insert(out, 1, Beyond(samples[1], samples[2]))
	out[#out + 1] = Beyond(samples[n], samples[n - 1])
	return out
end

-- Points at every `spacing` elmos along the samples, ends included (the last gap is shorter)
local function Resample(samples, spacing)
	local out = { { samples[1][1], samples[1][2] } }
	local carry = 0
	for i = 2, #samples do
		local a, b = samples[i - 1], samples[i]
		local len = Dist(a, b)
		local at = spacing - carry
		while at <= len do
			local f = at / len
			out[#out + 1] = { a[1] + (b[1] - a[1]) * f, a[2] + (b[2] - a[2]) * f }
			at = at + spacing
		end
		carry = len - (at - spacing)
	end
	local last = samples[#samples]
	if Dist(out[#out], last) > 1e-6 then out[#out + 1] = { last[1], last[2] } end
	return out
end

-- Radius of the circle through three points (math.huge for a straight line)
local function Circum(a, b, c)
	local ab, bc, ca = Dist(a, b), Dist(b, c), Dist(c, a)
	local area2 = abs((b[1] - a[1]) * (c[2] - a[2]) - (c[1] - a[1]) * (b[2] - a[2])) -- twice the area
	if area2 < 1e-9 then return math.huge end
	return ab * bc * ca / (2 * area2)
end

function Geom.MinRadius(samples)
	-- taken between points 8 elmos apart however the samples are spaced (a spline's own samples bunch up where it was refined)
	local points = Resample(samples, 8)
	local best, where = math.huge, nil
	for i = 2, #points - 1 do
		local r = Circum(points[i - 1], points[i], points[i + 1])
		if r < best then best, where = r, { points[i][1], points[i][2] } end
	end
	return best, where
end

-- The samples with one more wherever a whole number of `every` elmos has been gone, and which those are
local function Marked(samples, every)
	local out, marks, gone = { samples[1] }, {}, 0
	for i = 2, #samples do
		local a, b = samples[i - 1], samples[i]
		local length = Dist(a, b)
		local at = (math.floor(gone / every + 1e-6) + 1) * every
		while at < gone + length - 1e-3 do
			local t = (at - gone) / length
			if t * length > 1e-3 then out[#out + 1] = { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t } end
			marks[#out] = true
			at = at + every
		end
		out[#out + 1] = b
		gone = gone + length
		if math.abs(gone - at) <= 1e-3 then marks[#out] = true end
	end
	return out, marks
end

-- The ribbon. A piece ends where it has gone `Geom.PIECE` elmos, or turned `Geom.MAX_TURN` since it started; and, if `every` is given,
-- wherever a whole number of that many elmos has been gone from the start (so that no piece goes over the end of a repeating picture)
function Geom.Ribbon(samples, half, every)
	local marks = {}
	if every and #samples > 1 then samples, marks = Marked(samples, every) end
	local n = #samples
	local pieces = {}
	if n < 2 then return pieces end
	local s, heading = { 0 }, {}
	for i = 2, n do
		s[i] = s[i - 1] + Dist(samples[i - 1], samples[i])
		heading[i - 1] = math.atan2(samples[i][2] - samples[i - 1][2], samples[i][1] - samples[i - 1][1])
	end
	-- the unit direction of the curve at sample i (the mean of the two segments' at a bend), and the miter scale
	local function Side(i)
		local a, b = heading[i - 1], heading[i]
		local dx, dz, scale
		if a and b then
			local turn = b - a
			while turn > math.pi do turn = turn - 2 * math.pi end
			while turn < -math.pi do turn = turn + 2 * math.pi end
			local mid = a + turn / 2
			dx, dz = math.cos(mid), math.sin(mid)
			scale = 1 / math.max(math.cos(turn / 2), 0.5)
		else
			local h = a or b
			dx, dz, scale = math.cos(h), math.sin(h), 1
		end
		-- left of the way it goes: (-dz, dx)
		return samples[i][1] - dz * half * scale, samples[i][2] + dx * half * scale,
			samples[i][1] + dz * half * scale, samples[i][2] - dx * half * scale
	end
	local from = 1
	while from < n do
		local to = from + 1
		local h0, turned = heading[from], 0
		while to < n and not marks[to] and s[to + 1] - s[from] <= Geom.PIECE + (marks[to + 1] and 1 or 0) do -- (a little over, sooner than leave a sliver)
			local d = heading[to] - h0
			while d > math.pi do d = d - 2 * math.pi end
			while d < -math.pi do d = d + 2 * math.pi end
			if abs(d) > Geom.MAX_TURN then break end
			to = to + 1
		end
		local lx1, lz1, rx1, rz1 = Side(from)
		local lx2, lz2, rx2, rz2 = Side(to)
		pieces[#pieces + 1] = { corners = { lx1, lz1, lx2, lz2, rx2, rz2, rx1, rz1 }, offset = s[from], length = s[to] - s[from] }
		from = to
	end
	return pieces
end

return Geom
