-- The player's road tool: the tier table, the curve through the control points, and (further down) the synced gadget
-- cmd_roads.lua, the unsynced tool and the drawing. All against the stub engine: nothing here counts as seen in the engine.
-- From the repo root:  texlua tests/test_roadtool.lua
local Tiers = dofile("LuaRules/Includes/roadtiers.lua")
local Geom = dofile("LuaRules/Includes/roadgeom.lua")
local Grades = dofile("LuaRules/Includes/roadgrades.lua")

local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function near(a, b, eps, msg) if type(a) ~= "number" or math.abs(a - b) > (eps or 1e-9) then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function truthy(v, msg) if not v then error(msg or "expected truthy", 2) end end
local function dist(a, b) return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2) end

-- the tier table --------------------------------------------------------------------------------------------------
test("tiers: footpath is 32 wide, grade 200, no verge, free; road is 96 wide: a 4-square core of 201 and a 16 verge of 202 each side", function()
	local w, t, shoulder = Tiers.PaintArgs("footpath")
	eq(w, 32); eq(t, 200); eq(shoulder, nil, "a footpath has no verge")
	eq(Tiers.BY_NAME.footpath.cost, 0)
	w, t, shoulder = Tiers.PaintArgs("road")
	eq(w, 96); eq(t, 201); eq(shoulder.type, 202); eq(shoulder.width, 16)
	eq(w - 2 * shoulder.width, 64, "a core of four 16-elmo squares")
	eq(Tiers.BY_NAME.road.cost, 0)
	eq(Tiers.PaintArgs("nothing"), nil)
end)

test("tiers: one table; every tier's grade exists, a verge leaves a core of at least one square, a bend is wider than half the band", function()
	truthy(#Tiers.LIST >= 2)
	for i, tier in ipairs(Tiers.LIST) do
		eq(Tiers.NAMES[i], tier.name); eq(Tiers.BY_NAME[tier.name], tier)
		truthy(Grades.BY_NAME[tier.grade], tier.name .. "'s grade")
		truthy(tier.width % 16 == 0, tier.name .. " is a whole number of squares")
		truthy(tier.width - 2 * (tier.verge or 0) >= 16, tier.name .. " keeps a core")
		truthy(tier.minRadius > tier.width / 2, tier.name .. " minRadius")
		truthy(tier.cost ~= nil, tier.name .. " has a cost field")
	end
	local L = Tiers.LIMITS
	truthy(L.minPoints == 2 and L.maxPoints > L.minPoints and L.maxLength > 0 and L.sampleStep <= 8 and L.minSpacing > 0)
end)

test("tiers: a third tier is only a line in the table (its width and shoulder are read from there)", function()
	local before = #Tiers.LIST
	local extra = { name = "cobbled", label = "Cobbled", width = 128, grade = "fast", verge = 16, cost = 0, minRadius = 72 }
	Tiers.LIST[#Tiers.LIST + 1] = extra; Tiers.BY_NAME.cobbled = extra
	local w, t, s = Tiers.PaintArgs("cobbled")
	eq(w, 128); eq(t, 201); eq(s.type, 202)
	Tiers.LIST[before + 1] = nil; Tiers.BY_NAME.cobbled = nil
end)

-- the curve ---------------------------------------------------------------------------------------------------
local SHAPES = {
	straight = { { 100, 100 }, { 300, 100 } },
	diagonal = { { 100, 100 }, { 340, 260 } },
	dogleg = { { 100, 100 }, { 300, 150 }, { 400, 400 } },
	s_bend = { { 100, 100 }, { 200, 180 }, { 300, 100 }, { 400, 200 }, { 500, 120 } },
	uneven = { { 100, 100 }, { 116, 100 }, { 420, 130 }, { 436, 170 }, { 800, 200 } }, -- 16 and 300 apart: where uniform splines loop
	hairpin = { { 100, 100 }, { 300, 100 }, { 300, 140 }, { 100, 140 } },
	gentle = { { 100, 100 }, { 300, 100 }, { 500, 200 }, { 700, 200 } },
	diagonalDown = { { 500, 500 }, { 380, 590 }, { 260, 700 }, { 150, 900 } },
}

local function MaxChord(s) local m = 0 for i = 2, #s do m = math.max(m, dist(s[i - 1], s[i])) end return m end

test("curve: passes through every control point exactly, first and last are the end points", function()
	for name, ctrl in pairs(SHAPES) do
		local s, at = Geom.Sample(ctrl)
		eq(#at, #ctrl, name)
		for i, k in ipairs(at) do
			eq(s[k][1], ctrl[i][1], name .. " point " .. i .. " x"); eq(s[k][2], ctrl[i][2], name .. " point " .. i .. " z")
		end
		eq(at[1], 1); eq(at[#at], #s)
	end
end)

test("curve: sampled every 8 elmos or less, whatever the shape (and every 4 when asked)", function()
	for name, ctrl in pairs(SHAPES) do
		local s = Geom.Sample(ctrl)
		truthy(MaxChord(s) <= 8 + 1e-9, name .. " chord " .. MaxChord(s))
		truthy(#s >= Geom.Length(s) / 8, name .. " has about a sample per 8 elmos")
		local s4 = Geom.Sample(ctrl, 4)
		truthy(MaxChord(s4) <= 4 + 1e-9, name .. " at 4")
	end
end)

test("curve: two points are a straight line, and a straight road has no bend", function()
	local s = Geom.Sample(SHAPES.straight)
	for _, p in ipairs(s) do near(p[2], 100, 1e-9) end
	near(Geom.Length(s), 200, 1e-6)
	eq(Geom.MinRadius(s), math.huge)
	local d = Geom.Sample(SHAPES.diagonal)
	near(Geom.Length(d), dist(SHAPES.diagonal[1], SHAPES.diagonal[2]), 1e-6)
end)

test("curve: does not overshoot (centripetal): stays near the control polygon, makes no loop and no cusp, however unevenly spaced", function()
	for name, ctrl in pairs(SHAPES) do
		local s = Geom.Sample(ctrl)
		-- nowhere further from the control polygon than a quarter of the longest leg
		local longest = 0
		for i = 2, #ctrl do longest = math.max(longest, dist(ctrl[i - 1], ctrl[i])) end
		for _, p in ipairs(s) do
			local best = math.huge
			for i = 2, #ctrl do
				local a, b = ctrl[i - 1], ctrl[i]
				local dx, dz = b[1] - a[1], b[2] - a[2]
				local t = math.max(0, math.min(1, ((p[1] - a[1]) * dx + (p[2] - a[2]) * dz) / (dx * dx + dz * dz)))
				best = math.min(best, dist(p, { a[1] + t * dx, a[2] + t * dz }))
			end
			truthy(best <= longest / 4, name .. " strays " .. best .. " from its control polygon")
		end
		-- no cusp: no two neighbouring segments turn back on each other
		for i = 2, #s - 1 do
			local ax, az, bx, bz = s[i][1] - s[i - 1][1], s[i][2] - s[i - 1][2], s[i + 1][1] - s[i][1], s[i + 1][2] - s[i][2]
			truthy(ax * bx + az * bz > 0, name .. " has a cusp at sample " .. i)
		end
	end
end)

test("curve: deterministic (the same control points give the same samples), so the painted and the drawn road are one curve", function()
	local a, b = Geom.Sample(SHAPES.s_bend), Geom.Sample(SHAPES.s_bend)
	eq(#a, #b)
	for i = 1, #a do eq(a[i][1], b[i][1]); eq(a[i][2], b[i][2]) end
end)

test("curve: refuses what it cannot make", function()
	local s, why = Geom.Sample({ { 1, 1 } }); eq(s, nil); truthy(why:find("two points"))
	s, why = Geom.Sample({ { 1, 1 }, { 1, 1 } }); eq(s, nil); truthy(why:find("same place"))
	s, why = Geom.Sample({ { 1, 1 }, { 0 / 0, 5 } }); eq(s, nil); truthy(why:find("not a place"))
	s, why = Geom.Sample({}); eq(s, nil)
end)

test("bend radius: a circle's quarter is measured as its radius; a hairpin and a zigzag are too tight for a road, a gentle bend is not", function()
	local R = 100
	local ctrl = {}
	for k = 0, 4 do local a = k * math.pi / 8; ctrl[#ctrl + 1] = { 500 + R * math.cos(a), 500 + R * math.sin(a) } end
	local r = Geom.MinRadius((Geom.Sample(ctrl)))
	truthy(r > 0.6 * R and r < 1.25 * R, "radius of a circle of 100 read as " .. r) -- (the ends bend a little tighter: an end has no neighbour to turn towards)
	truthy(Geom.MinRadius((Geom.Sample(SHAPES.hairpin))) < Tiers.BY_NAME.road.minRadius, "a hairpin is too tight for a road")
	truthy(Geom.MinRadius((Geom.Sample(SHAPES.gentle))) > Tiers.BY_NAME.road.minRadius, "a gentle bend is fine for a road")
	truthy(Geom.MinRadius((Geom.Sample(SHAPES.s_bend))) < Tiers.BY_NAME.road.minRadius, "a zigzag of 100 x 80 is too tight for a road")
end)

-- the ribbon ----------------------------------------------------------------------------------------------------
local function Area(c) -- of the quadrilateral (shoelace)
	local sum = 0
	for i = 1, 4 do
		local j = i % 4 + 1
		sum = sum + c[2 * i - 1] * c[2 * j] - c[2 * j - 1] * c[2 * i]
	end
	return math.abs(sum) / 2
end

test("ribbon: a straight road of width W and length L is pieces that add to L x W, every piece W wide and at most 32 long", function()
	for _, tier in ipairs(Tiers.LIST) do
		local s = Geom.Sample(SHAPES.diagonal)
		local pieces = Geom.Ribbon(s, tier.width / 2)
		local area, length = 0, 0
		for _, p in ipairs(pieces) do
			local c = p.corners
			near(dist({ c[1], c[2] }, { c[7], c[8] }), tier.width, 1e-6, "start edge")
			near(dist({ c[3], c[4] }, { c[5], c[6] }), tier.width, 1e-6, "end edge")
			truthy(p.length <= Geom.PIECE + 1e-6)
			area = area + Area(c); length = length + p.length
		end
		near(length, Geom.Length(s), 1e-6)
		near(area, Geom.Length(s) * tier.width, 1e-3, tier.name .. " area")
	end
end)

test("ribbon: on a bend neighbouring pieces share their corners (no gap), start where the last ended, and the layers of a road line up", function()
	local s = Geom.Sample(SHAPES.s_bend)
	local outer, inner = Geom.Ribbon(s, 48), Geom.Ribbon(s, 32)
	eq(#outer, #inner, "the same pieces for the verge and the core")
	truthy(#outer > 8, "a bend takes many pieces")
	for i = 2, #outer do
		local a, b = outer[i - 1].corners, outer[i].corners
		near(a[3], b[1]); near(a[4], b[2]); near(a[5], b[7]); near(a[6], b[8])
		near(outer[i].offset, outer[i - 1].offset + outer[i - 1].length, 1e-9)
		near(outer[i].offset, inner[i].offset, 1e-12)
	end
	near(outer[1].offset, 0)
end)

test("ribbon: its edges are half the width from the curve (on a gentle bend: within a miter's reach)", function()
	local s = Geom.Sample(SHAPES.dogleg)
	for _, piece in ipairs(Geom.Ribbon(s, 48)) do
		local c = piece.corners
		for _, k in ipairs({ 1, 3, 5, 7 }) do
			local best = math.huge
			for _, p in ipairs(s) do best = math.min(best, dist(p, { c[k], c[k + 1] })) end
			truthy(best >= 40 and best <= 48 / math.cos(math.rad(10)) + 1, "corner at distance " .. best)
		end
	end
end)

print(string.format("road tool: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
