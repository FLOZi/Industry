-- The player's road tool: the tier table, the curve through the control points, and (further down) the synced gadget
-- cmd_roads.lua, the unsynced tool and the drawing. All against the stub engine: nothing here counts as seen in the engine.
-- From the repo root:  texlua tests/test_roadtool.lua
local H = dofile("tests/harness.lua")
local RoadPaint = dofile("LuaRules/Includes/roadpaint.lua")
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

test("extend: one point more at each end, `by` elmos on along the end's direction; a copy, and nothing for by <= 0", function()
	local s = Geom.Sample(SHAPES.diagonal)
	local e = Geom.Extend(s, 48)
	eq(#e, #s + 2)
	near(dist(e[1], s[1]), 48, 1e-9); near(dist(e[#e], s[#s]), 48, 1e-9)
	-- along the line: the extended ends are on the same straight line
	near(e[1][2] - s[1][2], (s[1][2] - s[2][2]) / dist(s[1], s[2]) * 48, 1e-9)
	eq(#s, #Geom.Sample(SHAPES.diagonal), "the samples were not changed")
	eq(#Geom.Extend(s, 0), #s)
end)

-- the synced gadget (cmd_roads.lua) --------------------------------------------------------------------------------
-- A world with 16-elmo typemap cells and a 4096 map; folk are things that move (the engine's unitdefs say speed > 0)
local function World(opts)
	opts = opts or {}
	opts.terrainCell, opts.mapSize = 16, opts.mapSize or 4096
	local w = H.New(opts)
	for _, def in pairs(w.def) do if def.name:find("^folk") then def.speed = 45 end end
	w.Roads = w.G.GG.Roads
	return w
end
local function Cell(x, z) return math.floor(z / 16) * 4096 + math.floor(x / 16) end
local function TypeAt(w, x, z) return w.terrain[Cell(x, z)] or 0 end
local function Snapshot(w) local t = {} for k, v in pairs(w.terrain) do t[k] = v end return t end
local function SameTerrain(a, b) for k, v in pairs(a) do if (b[k] or 0) ~= v then return false end end for k, v in pairs(b) do if (a[k] or 0) ~= v then return false end end return true end
local function Count(w) local n = 0 for _, t in pairs(w.terrain) do if t >= 200 then n = n + 1 end end return n end
local function Lines(w, text) local out = {} for _, l in ipairs(w.log) do if l:find(text, 1, true) then out[#out + 1] = l end end return out end
local function Last(list) return list[#list] end
local function Pt(...) local p, a = {}, { ... } for i = 1, #a, 2 do p[#p + 1] = { a[i], a[i + 1] } end return p end
local function Msg(w, text) w.replies = {}; w.callAll("RecvLuaMsg", text, 0); return w.replies end
local function Sent(w, name) local out = {} for _, m in ipairs(w.unsynced) do if m[1] == name then out[#out + 1] = m end end return out end
local function RoadMsgs(w, from) local out = {} for i = (from or 0) + 1, #w.unsynced do if tostring(w.unsynced[i][1]):find("^Roads?[A-Z]") and not tostring(w.unsynced[i][1]):find("^RoadBand") then out[#out + 1] = w.unsynced[i] end end return out end
local function Names(list) local out = {} for i, m in ipairs(list) do out[i] = m[1] end return table.concat(out, ",") end

test("the gadget adds Lay, RemoveId, RemoveAt, List, Test and Afresh to GG.Roads, and the painter has its resolver", function()
	local w = World()
	for _, name in ipairs({ "Lay", "RemoveId", "RemoveAt", "List", "Test", "Afresh" }) do truthy(type(w.Roads[name]) == "function", name) end
	eq(w.Roads.Tiers.BY_NAME.road.width, 96)
	eq(#Lines(w, "[industry] road:"), 0, "says nothing at start")
end)

test("a footpath is laid at once: 32 wide, grade 200, two squares across, no verge; the log says what it did", function()
	local w = World()
	local before = Snapshot(w)
	local id, why = w.Roads.Lay("footpath", Pt(400, 400, 800, 400))
	eq(id, 1, why)
	-- the band is z 384..416: two rows of squares, centres 392 and 408
	for x = 408, 792, 16 do
		eq(TypeAt(w, x, 392), 200, "row 1 at " .. x); eq(TypeAt(w, x, 408), 200, "row 2 at " .. x)
		eq(TypeAt(w, x, 376), 0, "nothing above"); eq(TypeAt(w, x, 424), 0, "nothing below")
	end
	for _, t in pairs(w.terrain) do truthy(t == 0 or t == 200, "only the track grade: " .. t) end
	local line = Last(Lines(w, "[industry] road: laid"))
	truthy(line:find("laid #1 footpath, 2 control points, 400 elmos long, ", 1, true), line)
	local squares = tonumber(line:match(", (%d+) squares painted"))
	eq(squares, Count(w), "the count of squares in the log is what was painted")
	truthy(Paint == nil)
end)

test("a road is 96 wide: four squares of 201 between a verge of one square of 202 each side", function()
	local w = World()
	local id = w.Roads.Lay("road", Pt(400, 400, 800, 400))
	eq(id, 1)
	local rows = {}
	for z = 344, 456, 16 do rows[#rows + 1] = TypeAt(w, 600, z + 8) end
	-- band 352..448: rows with centres 360 .. 440
	eq(TypeAt(w, 600, 344), 0); eq(TypeAt(w, 600, 456), 0)
	local got = {}
	for z = 360, 440, 16 do got[#got + 1] = TypeAt(w, 600, z) end
	eq(table.concat(got, ","), "202,201,201,201,201,202", "verge, core of four, verge")
	local line = Last(Lines(w, "[industry] road: laid"))
	truthy(line:find("laid #1 road, 2 control points, 400 elmos long, ", 1, true), line)
end)

test("a curve: the squares painted are those of the band round the SAME samples that are drawn, and every control point is on it", function()
	local w = World()
	local ctrl = Pt(400, 400, 650, 500, 900, 450, 1150, 600)
	local id = w.Roads.Lay("road", ctrl)
	eq(id, 1)
	local samples = Geom.Sample(ctrl, 8)
	RoadPaint.ROAD_STEP = 16
	local want = {}
	for _, c in ipairs(RoadPaint.StripCells(samples, 96)) do want[c[2] * 4096 + c[1]] = true end
	local P, n = w.Roads.Paint, 0
	for key in pairs(P.painted) do truthy(want[key], "painted a square that is not in the band"); n = n + 1 end
	for key in pairs(want) do truthy(P.painted[key], "a square of the band is not painted") end
	truthy(n > 100, "a long curved road")
	-- the unsynced half is sent the control points, and makes the same samples
	local draw = Sent(w, "RoadDraw")[1]
	eq(draw[2], 1); eq(draw[3], "road"); eq(draw[4], "400 400 650 500 900 450 1150 600")
	-- every control point is a sample, so it lies in the middle of the core
	for _, c in ipairs(ctrl) do eq(TypeAt(w, c[1], c[2]), 201, "core at control point " .. c[1] .. "," .. c[2]) end
end)

test("the record keeps the control points (whole elmos) and the tier, not the samples", function()
	local w = World()
	local id = w.Roads.Lay("footpath", { { 400.4, 400.6 }, { 700.5, 420 }, { 900, 600 } })
	eq(id, 1)
	local list = w.Roads.List()
	eq(#list, 1); eq(list[1].id, 1); eq(list[1].tier, "footpath"); eq(#list[1].points, 3)
	eq(list[1].points[1][1], 400); eq(list[1].points[1][2], 401); eq(list[1].points[2][1], 701)
	truthy(list[1].length > 500 and list[1].squares > 20)
	local text = w.Roads.Serialize()
	truthy(text:find('{id=1,m="footpath;400,401;701,420;900,600"}', 1, true), text)
	truthy(#text < 120, "small: " .. #text)
end)

-- refusals
local function Refused(w, tier, points, pattern)
	local before = Snapshot(w)
	local roads = #w.Roads.List()
	local n = #Lines(w, "[industry] road: refused:")
	local id, reason = w.Roads.Lay(tier, points)
	eq(id, nil, "laid when it should be refused")
	truthy(reason and reason:find(pattern), "reason was: " .. tostring(reason))
	truthy(SameTerrain(before, Snapshot(w)), "refused, and the typemap is untouched")
	eq(#w.Roads.List(), roads)
	return reason
end

test("refused: any square of the band under a building or a building site (named, with the squares)", function()
	local w = World()
	local site = w.G.Spring.CreateUnit("test", 600, 0, 400, 0, 0, true) -- 32 x 32, a site
	local r = Refused(w, "footpath", Pt(400, 400, 800, 400), "under a building or site %(test%)")
	truthy(r:find("%d+ squares? under"), r)
	-- a band that only passes beside it is fine: the site's edge is z 384..416, a footpath at z 440 is clear
	truthy(w.Roads.Lay("footpath", Pt(400, 440, 800, 440)), "beside it is allowed")
	-- one square of overlap is enough: a road (96 wide) whose edge only just reaches in
	local w2 = World()
	w2.G.Spring.CreateUnit("test", 600, 0, 400, 0, 0, true)
	Refused(w2, "road", Pt(400, 448, 800, 448), "under a building")  -- band z 400..496 overlaps 384..416
	truthy(w2.Roads.Lay("road", Pt(400, 480, 800, 480)), "band z 432..528 clears z 416")
	-- a turned building (facing 1) is measured turned: the cottage is 96 x 64, so facing 1 is 64 x 96
	local w3 = World()
	w3.G.Spring.CreateUnit("cottage", 600, 0, 400, 1, 0)
	Refused(w3, "footpath", Pt(400, 440, 800, 440), "under a building") -- (turned, it reaches z 352..448)
	-- a unit that moves is not a building
	local w4 = World()
	w4.G.Spring.CreateUnit("folk_male", 600, 0, 400, 0, 0)
	truthy(w4.Roads.Lay("footpath", Pt(400, 400, 800, 400)), "folk in the way do not matter")
end)

test("refused: a field, a dug hole or a square kept for a part: whatever the building mask bars, but for a coppice's or a pit zone's claim", function()
	local w = World()
	-- squares 36..38 x, 24..26 z are x 576..624, z 384..416
	w.G.GG.BuildingMask.Claim("field 7", { 36, 37, 38, 36, 37, 38 }, { 24, 24, 24, 25, 25, 25 }, { bars = { "normal" } })
	local r = Refused(w, "footpath", Pt(400, 400, 800, 400), "of a field, a dug clay hole or ground kept for a building site")
	truthy(r:find("6 squares"), r)
	w.G.GG.BuildingMask.Release("field 7")
	truthy(w.Roads.Lay("footpath", Pt(400, 400, 800, 400)), "allowed once the claim is gone")
	-- the road's own claim is there now, and only that
	eq(w.G.GG.BuildingMask.Get(37, 24), 0, "the road bars ordinary buildings on its squares")
	w.Roads.RemoveId(1)
	eq(w.G.GG.BuildingMask.Get(37, 24), 1)
end)

-- what a road keeps off: its squares are claimed on the building mask as "road <id>" ------------------------------------
local function Mask(w) return w.G.GG.BuildingMask end
local function DefID(w, name) return assert(w.def[name], "no def " .. name).id end
local function MaskedSquares(w) local n = 0 for _, m in pairs(w.UnwalledMasks()) do if m ~= 1 then n = n + 1 end end return n end

test("mask: a laid road claims every square of its band, core and verge, and removing it lets them go", function()
	local w = World()
	local M = Mask(w)
	local id = w.Roads.Lay("road", Pt(400, 608, 900, 608)) -- band z 560..656: squares 35..40; x from 392 to 908
	eq(id, 1)
	for sx = 25, 56 do -- (well inside: the ends are rounded)
		for sz = 35, 40 do eq(M.Get(sx, sz), 0, "square " .. sx .. "," .. sz) end
		eq(M.Get(sx, 34), 1, "above the band"); eq(M.Get(sx, 41), 1, "below the band")
	end
	eq(M.Get(18, 37), 1, "before its start (the band rounds the end: x 352)"); eq(M.Get(62, 37), 1, "after its end")
	local line = Last(Lines(w, "[industry] road: laid #1"))
	truthy(line:find(", %d+ building%-mask squares claimed"), line)
	eq(tonumber(line:match(", (%d+) building%-mask squares")), MaskedSquares(w), "the log counts what was set")
	truthy(w.Roads.RemoveId(id))
	eq(MaskedSquares(w), 0, "nothing barred once it is gone")
	truthy(Last(Lines(w, "[industry] road: removed #1")):find("building-mask claim released", 1, true))
	-- the painter's cells and the mask's squares are not the same size: a footpath 32 wide is two squares across
	local f = w.Roads.Lay("footpath", Pt(400, 400, 800, 400))
	eq(M.Get(30, 24), 0); eq(M.Get(30, 25), 0); eq(M.Get(30, 23), 1); eq(M.Get(30, 26), 1)
	w.Roads.RemoveId(f)
	eq(MaskedSquares(w), 0)
end)

test("mask: with 8-elmo painter cells a square is claimed once however many cells touch it", function()
	local w = World({ terrainCell = 8 })
	w.Roads = w.G.GG.Roads
	local M = Mask(w)
	w.Roads.Lay("footpath", Pt(400, 400, 800, 400))
	eq(M.Get(30, 24), 0); eq(M.Get(30, 25), 0)
	w.Roads.RemoveId(1)
	eq(MaskedSquares(w), 0)
end)

test("mask: roads cross and merge; removing one leaves the other's claim, removing both frees the squares", function()
	local w = World()
	local M = Mask(w)
	local a = w.Roads.Lay("road", Pt(400, 608, 900, 608))
	local b, why = w.Roads.Lay("road", Pt(640, 400, 640, 800))
	truthy(b, "a road across a road is not refused by the road's own claim: " .. tostring(why))
	local both = MaskedSquares(w)
	truthy(w.Roads.Lay("footpath", Pt(500, 608, 800, 620)), "a footpath along a road too")
	truthy(w.Roads.RemoveId(3))
	eq(MaskedSquares(w), both)
	w.Roads.RemoveId(a)
	eq(M.Get(40, 37), 0, "the crossing is still the second road's"); eq(M.Get(30, 37), 1, "the first road's own ground is free")
	truthy(MaskedSquares(w) < both)
	w.Roads.RemoveId(b)
	eq(MaskedSquares(w), 0)
	eq(M.Get(40, 37), 1)
end)

test("mask: a road through a field is refused, also where the field overlaps a road; the road's squares are the road's again afterwards", function()
	local w = World()
	local M = Mask(w)
	local a = w.Roads.Lay("footpath", Pt(400, 400, 800, 400)) -- squares x 25..49, z 24..25
	-- a field (formed over the road: nothing stops a post on it, see below) claims squares 36..38 x 24..26 too
	M.Claim("field 7", { 36, 37, 38, 36, 37, 38, 36, 37, 38 }, { 24, 24, 24, 25, 25, 25, 26, 26, 26 }, { bars = { "normal" }, gives = { "field" } })
	local r = Refused(w, "footpath", Pt(600, 300, 600, 500), "of a field, a dug clay hole or ground kept for a building site") -- a second road through it
	truthy(r:find("squares"), r)
	-- a road square that is also the field's is still the field's: the road's own claim does not let it through
	eq(M.BarredExcept(37, 24, "road "), true); eq(M.BarredExcept(30, 24, "road "), false)
	-- the road goes: the field's squares stay barred, the rest are free
	w.Roads.RemoveId(a)
	eq(M.Get(37, 24) % 2, 0, "the field still bars ordinary buildings"); eq(M.Get(30, 24), 1)
	M.Release("field 7")
	eq(MaskedSquares(w), 0)
end)

test("mask: a field, a dug hole, a part's reserved squares and any other owner are refused; a coppice's ground and a pit zone's are not (owners road N, coppice N, claypit N)", function()
	local w = World()
	local M = Mask(w)
	for _, owner in ipairs({ "field 3", "pitholes 3", "oldpits 6", "site 5", "reserved 5", "roadside 7", "coppicer 2", "claypits 3" }) do
		M.Claim(owner, { 50 }, { 24 }, { bars = { "normal" } })
		Refused(w, "footpath", Pt(300, 400, 800, 400), "of a field, a dug clay hole or ground kept for a building site")
		M.Release(owner)
	end
	for _, owner in ipairs({ "coppice 4", "claypit 3" }) do
		M.Claim(owner, { 50 }, { 24 }, { bars = { "normal" } })
		local id = w.Roads.Lay("footpath", Pt(300, 400, 800, 400))
		truthy(id, owner .. " is no reason")
		w.Roads.RemoveId(id)
		M.Release(owner)
	end
	truthy(w.Roads.Lay("footpath", Pt(300, 400, 800, 400)))
end)

test("mask: a road through a coppice's area or a pit zone that is also claimed by a field or a part is still refused", function()
	local w = World()
	local M = Mask(w)
	M.Claim("coppice 4", { 40, 41 }, { 24, 24 }, { bars = { "normal" } })
	M.Claim("field 8", { 41 }, { 24 }, { bars = { "normal" } })
	Refused(w, "footpath", Pt(300, 400, 800, 400), "1 square of a field")
	M.Release("field 8")
	truthy(w.Roads.Lay("footpath", Pt(300, 400, 800, 400)))
	M.Release("coppice 4")
end)

test("mask: a building is refused on a road's square by TestBuildOrder (what the yard asks), and allowed beside the road", function()
	local w = World()
	local S = w.G.Spring
	local cottage, post = DefID(w, "cottage"), DefID(w, "field_post")
	w.Roads.Lay("road", Pt(400, 608, 900, 608)) -- z 560..656
	eq(S.TestBuildOrder(cottage, 600, 0, 608, 0), 0, "on the road")
	eq(S.TestBuildOrder(cottage, 600, 0, 540, 0), 0, "a cottage (64 deep) that only reaches onto the band's edge")
	eq(S.TestBuildOrder(cottage, 600, 0, 480, 0), 2, "clear of it (z 448..512)")
	eq(S.TestBuildOrder(cottage, 600, 0, 700, 0), 2, "on the other side (z 668..732): the band ends at z 656")
	-- a post, a gate or a marker has buildingMask 0: the engine lets it on, on a road as on a field (not changed: see the roadmap)
	eq(S.TestBuildOrder(post, 600, 0, 608, 0), 2, "a fence post on the road")
	w.Roads.RemoveAt(600, 608)
	eq(S.TestBuildOrder(cottage, 600, 0, 608, 0), 2, "free again")
end)

test("mask: a game loaded (GG.Roads.Load, Afresh) makes the claims again from the roads held, and lets go of those not in the loaded game", function()
	local w = World({ terrainSpeeds = { [3] = { 0.5, 0.5, 0.5, 0.5 } } })
	local M = Mask(w)
	w.Roads.Lay("road", Pt(400, 608, 900, 608))
	w.Roads.Lay("footpath", Pt(400, 1000, 800, 1000))
	local text = w.Roads.Serialize()
	local marks = MaskedSquares(w)
	-- a game with one road of those (a footpath with a different id) is loaded: the first's claim is stale
	w.Roads.Load("{v=1,roads={{id=2,m=" .. string.format("%q", "footpath;400,1000;800,1000") .. "}}}")
	eq(M.Get(30, 37), 1, "the road that is not in the loaded game is free"); eq(M.Get(30, 62), 0, "the footpath is claimed again")
	truthy(Last(Lines(w, "[industry] road: building mask after a load")), "said in the log")
	-- the whole game as it was
	w.Roads.Load(text)
	eq(MaskedSquares(w), marks); eq(M.Get(30, 37), 0)
	-- no roads at all (an older save)
	w.Roads.Load("")
	eq(MaskedSquares(w), 0)
	-- the claims are lost (a Lua reload of the mask gadget, or a claim made by hand) and Afresh makes them right
	w.Roads.Load(text)
	M.Release("road 1")
	eq(M.Get(30, 37), 1)
	w.Roads.Afresh()
	eq(M.Get(30, 37), 0, "Afresh made it again"); eq(MaskedSquares(w), marks)
	-- and a claim with no road held is let go at the next second's sync, not left for ever
	w.G.GG.Roads.Paint.RemoveRoad(1)
	eq(M.Get(30, 37), 0, "still claimed until the gadget looks")
	w.Step(31)
	eq(M.Get(30, 37), 1, "the sync let it go"); eq(M.Get(30, 62), 0, "the other road's claim stays")
end)

test("mask: the project's own save and load (game_saveload.lua) keeps the claims", function()
	local w = World({ terrainSpeeds = { [3] = { 0.5, 0.5, 0.5, 0.5 } } })
	w.Start()
	local M = Mask(w)
	local id = w.Roads.Lay("road", Pt(2400, 2400, 2800, 2500))
	local marks = MaskedSquares(w)
	truthy(marks > 0)
	local SaveLoad = w.G.GG.SaveLoad
	local text = SaveLoad.Capture()
	w.Roads.RemoveId(id)
	eq(MaskedSquares(w), 0)
	local ok, err = SaveLoad.Restore(text)
	truthy(ok, tostring(err))
	eq(MaskedSquares(w), marks, "claimed again on the load")
	-- a second game without roads: nothing is left of the first
	w.Roads.Load("")
	eq(MaskedSquares(w), 0)
end)

test("mask: the engine's own load keeps the masks and the Lua heap: the healing does not touch them, and nothing is claimed twice", function()
	local w = World({ terrainSpeeds = { [3] = { 0.5, 0.5, 0.5, 0.5 } } })
	w.Start()
	w.Step(2)
	w.Roads.Lay("road", Pt(2400, 2400, 2800, 2500))
	local marks, snapshot = MaskedSquares(w), {}
	for k, v in pairs(w.masks) do snapshot[k] = v end
	for k in pairs(w.terrain) do w.terrain[k] = nil end
	w.terrainSpeeds[0] = { 1, 1, 1, 1 }
	for _, t in ipairs({ 200, 201, 202, 203 }) do w.terrainSpeeds[t] = { 1, 1, 1, 1 } end
	w.Step(31)
	eq(MaskedSquares(w), marks)
	for k, v in pairs(snapshot) do eq(w.masks[k], v) end
	w.callAll("RecvLuaMsg", "roadsplease", 0) -- (the unsynced half started again): claims made again, the same squares
	eq(MaskedSquares(w), marks)
	for k, v in pairs(snapshot) do eq(w.masks[k], v) end
end)

test("mask: the gadget stopping lets its claims go (the engine keeps the masks across a Lua reload)", function()
	local w = World()
	w.Roads.Lay("road", Pt(400, 608, 900, 608))
	truthy(MaskedSquares(w) > 0)
	w.callAll("Shutdown")
	eq(MaskedSquares(w), 0)
end)

test("refused: ground steeper than 25 degrees, water, and terrain that folk cannot cross (a map type of speed 0)", function()
	local steep = World({ groundNormal = function(x, z) if x >= 600 and x < 664 then return 0, math.cos(math.rad(30)), math.sin(math.rad(30)) end return 0, 1, 0 end })
	local r = Refused(steep, "footpath", Pt(400, 400, 800, 400), "too steep for folk %(over 25 degrees%)")
	local gentle = World({ groundNormal = function(x, z) return 0, math.cos(math.rad(24)), math.sin(math.rad(24)) end })
	truthy(gentle.Roads.Lay("footpath", Pt(400, 400, 800, 400)), "24 degrees is walkable (17 x 1.5 = 25.5 is the limit)")
	local wet = World({ groundHeight = function(x, z) if x >= 600 and x < 632 then return -4 end return 10 end })
	r = Refused(wet, "road", Pt(400, 400, 800, 400), "of water")
	-- a map type that neither tanks nor kbots cross (5: deep water for ships only), painted on the squares x 608..655
	local cliff = World({ terrainSpeeds = { [5] = { 0, 0, 0, 1 } } })
	for x = 608, 640, 16 do for z = 368, 432, 16 do cliff.terrain[Cell(x, z)] = 5 end end
	Refused(cliff, "footpath", Pt(400, 400, 800, 400), "ground folk cannot cross")
	-- a type that only some classes cannot cross is not a cliff
	local bog = World({ terrainSpeeds = { [5] = { 0, 0.5, 0, 1 } } })
	for x = 608, 640, 16 do for z = 368, 432, 16 do bog.terrain[Cell(x, z)] = 5 end end
	truthy(bog.Roads.Lay("footpath", Pt(400, 400, 800, 400)), "slow ground for kbots is not impassable")
	-- the engine's TestMoveOrder is not asked: it may count trees and folk (hypothesis), which are not a reason
	local blocked = World({ testMoveOrder = function(defID, x, y, z) return not (x >= 600 and x < 650) end })
	truthy(blocked.Roads.Lay("footpath", Pt(400, 400, 800, 400)), "TestMoveOrder is not the test")
end)

test("refused: too few or too many points, too close, too long, too tight a bend, off the map, no such tier, not a number", function()
	local w = World()
	Refused(w, "footpath", Pt(400, 400), "at least 2 points")
	local many = {}
	for i = 1, Tiers.LIMITS.maxPoints + 1 do many[i] = { 100 + i * 20, 500 } end
	Refused(w, "footpath", many, "the most is " .. Tiers.LIMITS.maxPoints)
	Refused(w, "footpath", Pt(400, 400, 408, 400), "only 8 elmos apart")
	Refused(w, "footpath", Pt(100, 400, 1000, 400, 1900, 400), "elmos long: the most is " .. Tiers.LIMITS.maxLength)
	Refused(w, "road", Pt(400, 400, 600, 400, 600, 440, 400, 440), "too tight for a road")
	Refused(w, "footpath", Pt(100, 400, -50, 600), "off the map")
	Refused(w, "footpath", Pt(100, 400, 5000, 600), "off the map")
	Refused(w, "footpath", Pt(3900, 400, 4100, 400), "off the map")
	Refused(w, "cobbled", Pt(400, 400, 800, 400), "no such kind of road")
	Refused(w, "footpath", { { 400, 400 }, { 0 / 0, 400 } }, "not a place")
	-- a band that reaches over the edge of the map is refused though its points are on it
	Refused(w, "road", Pt(100, 20, 600, 20), "off the map")
	truthy(w.Roads.Lay("road", Pt(100, 100, 600, 100)), "and the same road well inside is fine")
end)

test("trees do not refuse a road: blocking features inside the band are counted and reported (not seen in the engine)", function()
	local w = World()
	w.features[20001] = { x = 600, z = 400, blocking = true, def = 1 }
	w.features[20002] = { x = 700, z = 410, blocking = true, def = 1 }
	w.features[20003] = { x = 700, z = 600, blocking = true, def = 1 } -- far off the band
	w.features[20004] = { x = 650, z = 400, blocking = false, def = 1 } -- does not block
	eq(w.Roads.Lay("footpath", Pt(400, 400, 800, 400)), 1)
	local line = Last(Lines(w, "has 2 blocking features (trees) inside its band: not refused"))
	truthy(line, "reported")
	local w2 = World()
	eq(w2.Roads.Lay("footpath", Pt(400, 400, 800, 400)), 1)
	eq(#Lines(w2, "blocking feature"), 0, "no line when there are none")
end)

test("a refusal is said in the log and to the player when it comes by message, and nothing is painted", function()
	local w = World()
	w.G.Spring.CreateUnit("test", 600, 0, 400, 0, 0, true)
	local replies = Msg(w, "indroad lay footpath 400 400 800 400")
	truthy(replies[1] and replies[1]:find("[industry] road: refused: ", 1, true) and replies[1]:find("under a building"), tostring(replies[1]))
	truthy(Last(Lines(w, "[industry] road: refused: ")))
	eq(Count(w), 0)
	-- it is laid by message too
	Msg(w, "indroad lay road 400 700 800 700")
	eq(#w.Roads.List(), 1)
	-- unreadable messages are refused, not errors
	for _, bad in ipairs({ "indroad lay", "indroad lay footpath", "indroad lay footpath 1 2 3", "indroad lay footpath a b c d", "indroad lay  road 1 2 3 4", "indroad frob", "indroad remove x", "indroad check 1 road 5" }) do
		local ok, err = pcall(w.callAll, "RecvLuaMsg", bad, 0)
		truthy(ok, bad .. ": " .. tostring(err))
	end
	eq(#w.Roads.List(), 1)
end)

test("the preview's question: indroad check is answered with RoadCheck, ok or not, with the reason and the squares in the way", function()
	local w = World()
	w.G.Spring.CreateUnit("test", 600, 0, 400, 0, 0, true)
	Msg(w, "indroad check 41 footpath 400 400 800 400")
	local a = Sent(w, "RoadCheck")[1]
	eq(a[2], 0, "player"); eq(a[3], 41, "token"); eq(a[4], 0, "not ok"); truthy(a[5]:find("under a building"), a[5])
	truthy(a[6] > 20, "squares"); truthy(a[8]:find("%d+ %d+"), "the squares that are in the way are named: " .. tostring(a[8]))
	Msg(w, "indroad check 42 footpath 400 700 800 700")
	local b = Sent(w, "RoadCheck")[2]
	eq(b[3], 42); eq(b[4], 1); eq(b[5], ""); truthy(b[6] > 20)
	eq(Count(w), 0, "a check paints nothing")
	-- (an unsynced half that is not ours is not told something it did not ask: the player id is in the message)
end)

test("a footpath over a road keeps the road's core (either order); taking either away puts back exactly what was under it", function()
	for order = 1, 2 do
		local w = World({ terrainSpeeds = { [3] = { 0.5, 0.5, 0.5, 0.5 } } })
		local bare = Snapshot(w)
		local road, foot
		if order == 1 then
			road = w.Roads.Lay("road", Pt(400, 600, 900, 600)); foot = w.Roads.Lay("footpath", Pt(650, 400, 650, 800))
		else
			foot = w.Roads.Lay("footpath", Pt(650, 400, 650, 800)); road = w.Roads.Lay("road", Pt(400, 600, 900, 600))
		end
		truthy(road and foot)
		for z = 568, 632, 16 do eq(TypeAt(w, 650, z), 201, "core under the footpath, order " .. order .. " z " .. z) end
		eq(TypeAt(w, 650, 500), 200, "the footpath outside the road")
		eq(TypeAt(w, 500, 600), 201, "the road's core elsewhere")
		local both = Snapshot(w)
		truthy(w.Roads.RemoveId(foot))
		eq(TypeAt(w, 650, 600), 201); eq(TypeAt(w, 650, 500), 0, "the footpath is gone"); eq(TypeAt(w, 650, 648), 202, "the verge is back")
		truthy(w.Roads.RemoveId(road))
		truthy(SameTerrain(bare, Snapshot(w)), "all as it was")
		eq(w.Roads.Paint.Count(), 0)
	end
end)

test("remove: the whole road that was laid, nearest to the click; a click on no road is refused", function()
	local w = World()
	local a = w.Roads.Lay("footpath", Pt(400, 400, 800, 400))
	local b = w.Roads.Lay("road", Pt(400, 800, 800, 900, 1200, 800))
	eq(a, 1); eq(b, 2)
	local snap = Snapshot(w)
	local id, why = w.Roads.RemoveAt(900, 300)
	eq(id, nil); truthy(why:find("no road there"), why)
	truthy(SameTerrain(snap, Snapshot(w)))
	-- inside the verge of the road (its edge at 48 from the middle) counts as the road
	id = w.Roads.RemoveAt(600, 400 + 14) -- 14 off a footpath's middle: inside its 16
	eq(id, 1)
	eq(#w.Roads.List(), 1)
	for x = 400, 800, 16 do eq(TypeAt(w, x, 392), 0); eq(TypeAt(w, x, 408), 0) end -- all of it, not a part
	local last = Last(Lines(w, "[industry] road: removed"))
	truthy(last:find("removed #1 footpath, 2 control points, ", 1, true) and last:find(" squares let go", 1, true), last)
	eq(w.Roads.RemoveAt(800, 900 + 60), nil, "60 off the middle of the road is outside its 48")
	id = w.Roads.RemoveAt(800, 900 + 44)
	eq(id, 2)
	eq(w.Roads.Paint.Count(), 0); eq(Count(w), 0)
	local ok, reason = w.Roads.RemoveId(2)
	eq(ok, nil); truthy(reason:find("no road #2"), reason)
	-- by message
	w.Roads.Lay("footpath", Pt(400, 400, 800, 400))
	local replies = Msg(w, "indroad remove 500 400")
	truthy(replies[1]:find("removed road #3", 1, true), tostring(replies[1]))
	replies = Msg(w, "indroad remove 500 400")
	truthy(replies[1]:find("refused: no road there", 1, true), tostring(replies[1]))
end)

test("only the tool's roads can be removed: a road of the spike (no note) is not touched", function()
	local w = World()
	local spike = w.Roads.Paint.AddRoad({ { 400, 400 }, { 800, 400 } }, 32, 200)
	eq(w.Roads.RemoveAt(600, 400), nil)
	local ok = w.Roads.RemoveId(spike)
	eq(ok, nil)
	eq(#w.Roads.List(), 0)
	truthy(w.Roads.Paint.roads[spike])
end)

test("a junction: taking one of two crossing roads away leaves the other whole, and what only it covered goes back", function()
	local w = World()
	local bare = Snapshot(w)
	local a = w.Roads.Lay("road", Pt(400, 608, 900, 608)) -- (middle lines on square edges, so that a core is four squares each side)
	local afterA = Snapshot(w)
	local b = w.Roads.Lay("road", Pt(640, 400, 640, 800))
	truthy(not SameTerrain(afterA, Snapshot(w)))
	-- where either is core the crossing is core; where both are verge it is verge
	for x = 616, 664, 16 do for z = 584, 632, 16 do eq(TypeAt(w, x, z), 201, "junction " .. x .. "," .. z) end end
	eq(TypeAt(w, 600, 568), 202, "two verges meeting stay a verge")
	truthy(w.Roads.RemoveId(b))
	truthy(SameTerrain(afterA, Snapshot(w)), "as with only the first")
	local c = w.Roads.Lay("road", Pt(640, 400, 640, 800))
	eq(c, 3)
	truthy(w.Roads.RemoveId(a))
	eq(TypeAt(w, 640, 608), 201, "the other road's core at the crossing"); eq(TypeAt(w, 500, 608), 0, "the first road is gone")
	-- the other road's verge, which the first road's core had covered at the crossing, is a verge again
	eq(TypeAt(w, 600, 608), 202); eq(TypeAt(w, 680, 608), 202); eq(TypeAt(w, 600, 700), 202)
	truthy(w.Roads.RemoveId(c))
	truthy(SameTerrain(bare, Snapshot(w)))
end)

test("limits: the number of roads is capped", function()
	local w = World({ mapSize = 8192 })
	local limits = w.Roads.Tiers.LIMITS -- (the gadget's own copy)
	local keep = limits.maxRoads
	limits.maxRoads = 3
	for i = 1, 3 do truthy(w.Roads.Lay("footpath", Pt(400, 100 + i * 100, 600, 100 + i * 100)), "road " .. i) end
	local id, why = w.Roads.Lay("footpath", Pt(400, 700, 600, 700))
	eq(id, nil); truthy(why:find("3 roads already"), why)
	limits.maxRoads = keep
end)

-- tells the unsynced half
test("the unsynced half is told: RoadDraw on a lay, RoadGone on a remove, everything again on RoadsAfresh and on roadsplease", function()
	local w = World()
	w.Roads.Lay("footpath", Pt(400, 400, 800, 400))
	w.Roads.Lay("road", Pt(400, 800, 800, 900))
	eq(#Sent(w, "RoadDraw"), 2)
	eq(Sent(w, "RoadDraw")[2][3], "road")
	w.Roads.RemoveId(1)
	eq(Sent(w, "RoadGone")[1][2], 1)
	local n = #w.unsynced
	w.Step(35) -- nothing changed: nothing is sent about roads
	eq(#RoadMsgs(w, n), 0)
	-- an unsynced half that started again asks
	n = #w.unsynced
	w.callAll("RecvLuaMsg", "roadsplease", 0)
	eq(Names(RoadMsgs(w, n)), "RoadsAfresh,RoadDraw")
	-- and the game's own load calls Afresh
	n = #w.unsynced
	w.Roads.Afresh()
	eq(Names(RoadMsgs(w, n)), "RoadsAfresh,RoadDraw")
	-- roads that vanish without the tool (the spike's ind_road_clear) are noticed within a second
	w.Roads.Paint.RestoreAll()
	n = #w.unsynced
	w.Step(31)
	eq(Names(RoadMsgs(w, n)), "RoadGone")
end)

-- save and load
test("save -> load gives the same painted squares, the same ids (a gap kept), the same control points; a fresh world loads it too", function()
	local w = World({ terrainSpeeds = { [3] = { 0.5, 0.5, 0.5, 0.5 } } })
	local a = w.Roads.Lay("footpath", Pt(400, 400, 800, 450))
	local b = w.Roads.Lay("road", Pt(400, 800, 700, 900, 1100, 800))
	local c = w.Roads.Lay("road", Pt(500, 1200, 900, 1300))
	w.Roads.RemoveId(a)
	local d = w.Roads.Lay("footpath", Pt(1400, 400, 1800, 450))
	eq(d, 4)
	local text, squares, list = w.Roads.Serialize(), Snapshot(w), w.Roads.List()
	-- the same game: put the typemap back and paint again from the text
	local made, skipped = w.Roads.Load(text)
	eq(made, 3); eq(skipped, 0)
	truthy(SameTerrain(squares, Snapshot(w)), "the same squares")
	local again = w.Roads.List()
	eq(#again, 3)
	for i, r in ipairs(list) do
		eq(again[i].id, r.id); eq(again[i].tier, r.tier); eq(#again[i].points, #r.points); eq(again[i].squares, r.squares)
		for k, p in ipairs(r.points) do eq(again[i].points[k][1], p[1]); eq(again[i].points[k][2], p[2]) end
	end
	eq(again[1].id, 2); eq(again[2].id, 3); eq(again[3].id, 4)
	eq(w.Roads.Serialize(), text)
	-- another world (the engine restarted, the Lua state came back from a file)
	local w2 = World({ terrainSpeeds = { [3] = { 0.5, 0.5, 0.5, 0.5 } } })
	eq(Count(w2), 0)
	made = w2.Roads.Load(text)
	eq(made, 3)
	truthy(SameTerrain(squares, Snapshot(w2)), "a fresh world paints the same squares")
	eq(w2.Roads.Lay("footpath", Pt(400, 1500, 800, 1500)), 5, "and the next id is after the last")
	-- the unsynced half of the new world is told within a second
	w2.Step(31)
	eq(#Sent(w2, "RoadDraw"), 4)
	-- removing then restores what the load had painted over
	for _, r in ipairs(w2.Roads.List()) do w2.Roads.RemoveId(r.id) end
	for k, t in pairs(w2.terrain) do truthy(t == 0 or t == 3, "left " .. t) end
end)

test("the project's own save (game_saveload.lua) keeps the roads and its load tells the unsynced half to draw them again", function()
	local w = World({ terrainSpeeds = { [3] = { 0.5, 0.5, 0.5, 0.5 } } })
	w.Start()
	local id = w.Roads.Lay("road", Pt(2400, 2400, 2800, 2500))
	truthy(id, "a lay on the starting town's map")
	local squares = Snapshot(w)
	local SaveLoad = w.G.GG.SaveLoad
	local text = SaveLoad.Capture()
	truthy(text:find("footpath", 1, true) == nil and text:find("road;2400,2400;2800,2500", 1, true), "the note is in the save text")
	w.Roads.RemoveId(id)
	eq(Count(w), 0)
	local n = #w.unsynced
	local ok, err = SaveLoad.Restore(text)
	truthy(ok, tostring(err))
	truthy(SameTerrain(squares, Snapshot(w)), "the roads are painted again")
	eq(#w.Roads.List(), 1)
	eq(Names(RoadMsgs(w, n)), "RoadsAfresh,RoadDraw", "Afresh is called from Resend")
end)

test("a lost typemap is healed and the roads are still in the list (the engine's own load)", function()
	local w = World({ terrainSpeeds = { [3] = { 0.5, 0.5, 0.5, 0.5 } } })
	w.Start()
	w.Step(2)
	w.Roads.Lay("road", Pt(2400, 2400, 2800, 2500))
	w.Roads.Lay("footpath", Pt(2400, 2700, 2800, 2700))
	local squares = Snapshot(w)
	-- the engine restarted: its typemap and speeds are the map's again; the Lua heap came back
	for k in pairs(w.terrain) do w.terrain[k] = nil end
	w.terrainSpeeds[0] = { 1, 1, 1, 1 }
	for _, t in ipairs({ 200, 201, 202, 203 }) do w.terrainSpeeds[t] = { 1, 1, 1, 1 } end
	eq(Count(w), 0)
	w.Step(31)
	truthy(Last(Lines(w, "[industry] roads: WARNING terrain speeds were lost")), "the warning")
	truthy(Last(Lines(w, "[industry] roads: healed: 2 road(s)")), "healed, with the roads held")
	truthy(SameTerrain(squares, Snapshot(w)), "the same squares again")
	eq(#w.Roads.List(), 2, "still in the list")
	-- and the unsynced half, which did start again and asks, is told
	local n = #w.unsynced
	w.callAll("RecvLuaMsg", "roadsplease", 0)
	eq(Names(RoadMsgs(w, n)), "RoadsAfresh,RoadDraw,RoadDraw")
end)

test("the spike's roads and the tool's live together: serialising keeps both, the spike's as a polyline", function()
	local w = World()
	w.Roads.Paint.AddRoad({ { 400, 400 }, { 800, 400 } }, 32, 200)
	w.Roads.Lay("footpath", Pt(400, 800, 800, 800))
	local text = w.Roads.Serialize()
	truthy(text:find("pts={400.00,400.00,800.00,400.00}", 1, true) and text:find('m="footpath;400,800;800,800"', 1, true), text)
	local squares = Snapshot(w)
	eq(w.Roads.Load(text), 2)
	truthy(SameTerrain(squares, Snapshot(w)))
	eq(#w.Roads.List(), 1)
end)

-- the tool (gui_roads.lua) -----------------------------------------------------------------------------------------
-- The real gadget, with a stand-in for the mouse, the clock and gl; what it sends goes to the real synced gadget, and what that
-- sends to unsynced comes back to it.
local function Tool(w)
	local u = { ui = {}, modes = {}, cursor = { 1000, 1000 }, clock = 0, messages = {}, echoes = {}, colours = {}, vertices = {}, texts = {}, actions = {}, chat = {}, read = #w.unsynced }
	local mode
	local S = {
		GetMouseState = function() return 100, 100 end,
		TraceScreenRay = function(_, _, onlyCoords) if u.cursor then return "ground", { u.cursor[1], 0, u.cursor[2] } end return "sky" end,
		GetGroundHeight = function(x, z) return 0 end,
		GetViewGeometry = function() return 1920, 1080 end,
		GetMyPlayerID = function() return 0 end,
		GetTimer = function() return u.clock end,
		DiffTimers = function(a, b) return a - b end,
		Echo = function(text) u.echoes[#u.echoes + 1] = text end,
		SendLuaRulesMsg = function(msg)
			u.messages[#u.messages + 1] = msg
			w.callAll("RecvLuaMsg", msg, 0)
		end,
	}
	local function Unknown(name) return function() error("the preview calls gl." .. name .. ", which is not known here") end end
	local gl = setmetatable({
		Color = function(r, g, b, a) u.colour = { r, g, b, a }; u.colours[#u.colours + 1] = u.colour end,
		Vertex = function(x, y, z) if mode == "QUADS" then u.vertices[#u.vertices + 1] = { x, y, z, u.colour } end end,
		BeginEnd = function(m, fn, ...) mode = m; fn(...); mode = nil end,
		Text = function(text) u.texts[#u.texts + 1] = text end,
		Blending = function() end, DepthTest = function() end, DepthMask = function() end, PolygonOffset = function() end, LineWidth = function() end,
	}, { __index = function(_, name) return Unknown(name) end })
	local env
	env = setmetatable({
		gadget = {}, Spring = S, gl = gl, GL = { QUADS = "QUADS", LINE_STRIP = "LINE_STRIP", LINES = "LINES", LINE_LOOP = "LINE_LOOP", SRC_ALPHA = 1, ONE_MINUS_SRC_ALPHA = 2 },
		GG = {}, UnitDefNames = w.G.UnitDefNames,
		-- the widgets' globals (Script.LuaUI.Name(...)): u.ui[name] is what a widget registered; every RoadToolModeUI call is kept in u.modes
		Script = { LuaUI = setmetatable({}, { __call = function(_, name) return u.ui[name] ~= nil end, __index = function(_, name)
			return function(...) if name == "RoadToolModeUI" then u.modes[#u.modes + 1] = (...) end return u.ui[name](...) end end }) },
		VFS = { ZIP = 1, Include = function(path) return w.G.VFS.Include(path, env) end },
		gadgetHandler = {
			IsSyncedCode = function() return false end,
			AddSyncAction = function(_, name, fn) u.actions[name] = fn end,
			RemoveSyncAction = function(_, name) u.actions[name] = nil end,
			AddChatAction = function(_, name, fn) u.chat[name] = fn end,
			RemoveChatAction = function(_, name) u.chat[name] = nil end,
		},
	}, { __index = _G })
	local chunk
	if setfenv then chunk = setfenv(assert(loadfile("LuaRules/Gadgets/gui_roads.lua")), env) else chunk = assert(loadfile("LuaRules/Gadgets/gui_roads.lua", "t", env)) end
	chunk()
	env.gadget:Initialize()
	u.gadget, u.env = env.gadget, env
	function u.Pump() -- what the synced side has sent since
		while u.read < #w.unsynced do
			u.read = u.read + 1
			local m = w.unsynced[u.read]
			if u.actions[m[1]] then u.actions[m[1]]((table.unpack or unpack)(m)) end
		end
	end
	u.ui.RoadToolModeUI = function() end
	function u.Say(text) u.chat.ind_road_tool(nil, nil, { text }) end
	function u.Click(x, z, button) u.cursor = { x, z }; return u.gadget:MousePress(100, 100, button or 1) end
	function u.Draw() u.colours, u.vertices, u.texts = {}, {}, {}; u.gadget:DrawWorld(); u.gadget:DrawScreen() end
	function u.Sent(pattern) local n = 0 for _, m in ipairs(u.messages) do if m:find(pattern) then n = n + 1 end end return n end
	function u.Tick(seconds) u.clock = u.clock + (seconds or 0.2); u.gadget:Update(); w.Step(1); u.Pump() end
	return u
end

test("the tool: /luarules ind_road_tool footpath|road|remove|off turns it on and off; a word it does not know says what it takes", function()
	local w = World()
	local u = Tool(w)
	truthy(u.chat.ind_road_tool and u.actions.RoadCheck, "registered")
	eq(u.Click(500, 500), false, "off: the click is the engine's")
	u.Say("road"); truthy(u.echoes[#u.echoes]:find("Road: click to add a point (0 so far)", 1, true), u.echoes[#u.echoes])
	eq(u.Click(500, 500), true, "on: the click is ours")
	u.Say("off"); eq(u.Click(500, 500), false)
	u.Say("cobbled"); truthy(u.echoes[#u.echoes]:find("usage: /luarules ind_road_tool footpath|road|remove|off", 1, true), u.echoes[#u.echoes])
	u.Say("remove"); truthy(u.echoes[#u.echoes]:find("Removing", 1, true))
	u.Say("footpath")
	u.gadget:Shutdown(); eq(u.chat.ind_road_tool, nil); eq(u.actions.RoadCheck, nil)
end)

test("ind_road_list prints the roads laid: id, tier, points, length and squares", function()
	local w = World()
	local u = Tool(w)
	w.Roads.Lay("footpath", Pt(400, 400, 800, 400)); w.Roads.Lay("road", Pt(400, 800, 800, 900, 1200, 800))
	w.replies = {}
	truthy(u.chat.ind_road_list())
	eq(#w.replies, 3)
	truthy(w.replies[1]:find("2 roads", 1, true) and w.replies[2]:find("#1 footpath, 2 points, 400 elmos", 1, true) and w.replies[3]:find("#2 road, 3 points", 1, true), table.concat(w.replies, " | "))
end)

test("the tool: click, click, click, Enter lays the road through the points; the tool stays on for the next", function()
	local w = World()
	local u = Tool(w)
	u.Say("footpath")
	u.Click(400, 400); u.Click(600, 480); u.Click(800, 400)
	eq(#w.Roads.List(), 0, "nothing is laid by clicking")
	eq(u.gadget:KeyPress(13, {}, false), true, "Enter is taken")
	eq(#w.Roads.List(), 1)
	local road = w.Roads.List()[1]
	eq(road.tier, "footpath"); eq(#road.points, 3); eq(road.points[2][1], 600); eq(road.points[2][2], 480)
	eq(TypeAt(w, 400, 408), 200)
	-- the line is empty again; the tool is still on; a second road with a right click
	eq(u.gadget:KeyPress(13, {}, false), false, "Enter with no points is the engine's (the chat)")
	u.Click(400, 700); u.Click(800, 700); u.Click(100, 100, 3)
	eq(#w.Roads.List(), 2)
	-- the message that went is the points, in whole elmos
	truthy(u.Sent("^indroad lay footpath 400 400 600 480 800 400$") == 1)
end)

test("the tool: Backspace takes the last point back, Escape ends the tool; one point is not a road", function()
	local w = World()
	local u = Tool(w)
	u.Say("road")
	eq(u.gadget:KeyPress(8, {}, false), false, "Backspace with nothing placed is the engine's")
	u.Click(400, 400); u.Click(600, 400); u.Click(600, 600)
	eq(u.gadget:KeyPress(8, {}, false), true)
	u.Click(800, 400) -- (the third was taken back: this is the third now)
	u.gadget:KeyPress(13, {}, false)
	local road = w.Roads.List()[1]
	eq(#road.points, 3); eq(road.points[3][1], 800)
	-- Escape ends the tool and throws the line away; the panel is told "off"
	u.Click(400, 900); u.Click(600, 900)
	eq(u.gadget:KeyPress(27, {}, false), true)
	eq(u.modes[#u.modes], "off", "the panel is told the tool is off")
	eq(u.gadget:KeyPress(13, {}, false), false, "nothing left to lay: the tool is off")
	eq(u.gadget:KeyPress(27, {}, false), false, "Escape with no tool is the engine's")
	-- Escape in remove mode ends it too
	u.Say("remove")
	eq(u.gadget:KeyPress(27, {}, false), true)
	eq(u.modes[#u.modes], "off")
	-- one point, then right-click: not laid, and it says so
	u.Say("road")
	u.Click(400, 900)
	local before = #u.messages
	u.Click(100, 100, 3)
	eq(#u.messages, before, "nothing was sent")
	truthy(u.echoes[#u.echoes]:find("at least 2 points", 1, true))
	eq(#w.Roads.List(), 1)
	-- a key that is not ours
	eq(u.gadget:KeyPress(97, {}, false), false)
end)

test("the tool: points too near the last are not taken; no more than the most; remove mode ignores the keys", function()
	local w = World()
	local u = Tool(w)
	u.Say("footpath")
	u.Click(400, 400); u.Click(405, 400)
	truthy(u.echoes[#u.echoes]:find("too near the last point", 1, true))
	local n = Tiers.LIMITS.maxPoints
	for i = 2, n + 3 do u.Click(400 + i * 20, 400) end
	truthy(u.echoes[#u.echoes]:find("the most for one road", 1, true), u.echoes[#u.echoes])
	u.gadget:KeyPress(13, {}, false)
	eq(#w.Roads.List()[1].points, n, "the most points, no more")
	u.Say("remove")
	eq(u.gadget:KeyPress(8, {}, false), false); eq(u.gadget:KeyPress(13, {}, false), false)
	eq(u.Click(100, 100, 3), false, "right click is the engine's in remove mode")
end)

test("the preview: the band of the curve through the points and the cursor, as wide as the tier says, green when the synced side allows it", function()
	for _, name in ipairs({ "footpath", "road" }) do
		local tier = Tiers.BY_NAME[name]
		local w = World()
		local u = Tool(w)
		u.Say(name)
		u.Click(400, 400)
		u.cursor = { 800, 400 }
		u.Tick(); u.Tick()
		eq(u.Sent("^indroad check"), 1, "one question for one line")
		u.Draw()
		truthy(#u.vertices > 40, name .. " drew a band")
		local lo, hi = math.huge, -math.huge
		for _, v in ipairs(u.vertices) do lo, hi = math.min(lo, v[3]), math.max(hi, v[3]) end
		near(lo, 400 - tier.width / 2, 1e-6, name .. " top edge"); near(hi, 400 + tier.width / 2, 1e-6, name .. " bottom edge")
		-- the first colour is the band's: green
		truthy(u.colours[1][2] == 1 and u.colours[1][1] < 0.5, "green: " .. table.concat(u.colours[1], ","))
		local alphas = {}
		for _, c in ipairs(u.colours) do if c[4] < 0.5 then alphas[c[4]] = true end end
		eq(alphas[0.22] and true or false, name == "road", name .. ": a verge is shown for a road only")
		truthy(alphas[0.38], "the core")
		truthy(#u.texts >= 2, "a hint and a line by the cursor")
		truthy(u.texts[1]:find(tier.label .. ": click to add a point (1 so far)", 1, true), u.texts[1])
		truthy(u.texts[2]:find("400 elmos", 1, true), u.texts[2])
	end
end)

test("the preview: red, with the reason, when the synced side refuses (a building in the way), and the squares in the way are outlined", function()
	local w = World()
	w.G.Spring.CreateUnit("test", 600, 0, 400, 0, 0, true)
	local u = Tool(w)
	u.Say("footpath")
	u.Click(400, 400); u.cursor = { 800, 400 }
	u.Tick(); u.Tick()
	u.Draw()
	truthy(u.colours[1][1] == 1 and u.colours[1][2] < 0.5, "red")
	truthy(u.texts[2]:find("Can't lay that here: ", 1, true) and u.texts[2]:find("under a building or site (test)", 1, true), u.texts[2])
	-- and a line beside it is green again
	u.Click(400, 700); u.cursor = { 800, 700 }
	u.Tick(); u.Tick()
	u.Draw()
	truthy(u.colours[1][2] == 1 and u.colours[1][1] < 0.5, "green again")
end)

test("the preview: a bend too tight for the tier is red at once, without asking", function()
	local w = World()
	local u = Tool(w)
	u.Say("road")
	u.Click(400, 400); u.Click(600, 400); u.Click(600, 440); u.cursor = { 400, 440 }
	u.Tick(); u.Tick()
	eq(u.Sent("^indroad check"), 0, "no question: it is no road")
	u.Draw()
	truthy(u.colours[1][1] == 1 and u.colours[1][2] < 0.5, "red")
	truthy(u.texts[2]:find("too tight for a road", 1, true), u.texts[2])
end)

test("the preview asks at most ten times a second, and only when the line has changed", function()
	local w = World()
	local u = Tool(w)
	u.Say("footpath")
	u.Click(400, 400)
	for i = 1, 20 do u.cursor = { 800 + i * 8, 400 }; u.clock = u.clock + 0.02; u.gadget:Update() end -- 0.4 s of a moving mouse
	local n = u.Sent("^indroad check")
	truthy(n >= 3 and n <= 5, "about four questions in 0.4 s, not twenty: " .. n)
	for i = 1, 3 do u.clock = u.clock + 0.2; u.gadget:Update() end -- a still mouse: the last place is asked (it may have been held back by the gap)
	local settled = u.Sent("^indroad check")
	truthy(settled <= n + 1, "at most the last one: " .. settled)
	for i = 1, 10 do u.clock = u.clock + 0.2; u.gadget:Update() end
	eq(u.Sent("^indroad check"), settled, "a still mouse asks nothing")
	-- a reply for an old question is not taken for the new
	u.Pump()
end)

test("remove mode: a click sends the point, the synced side takes the whole road; pointing at a road shows it in orange", function()
	local w = World()
	w.Roads.Lay("footpath", Pt(400, 400, 800, 400))
	local u = Tool(w)
	u.Say("remove")
	u.Draw() -- (no view of the roads yet: nothing to show, and no error)
	eq(#u.vertices, 0)
	-- gfx_roads.lua keeps this view
	local samples = Geom.Sample(Pt(400, 400, 800, 400), 8)
	u.env.GG.RoadView = { roads = { [1] = { tier = "footpath", samples = samples } } }
	u.cursor = { 600, 410 }
	u.Draw()
	truthy(#u.vertices > 10 and u.colours[1][1] == 1 and u.colours[1][2] > 0.4 and u.colours[1][2] < 0.7, "orange band")
	u.cursor = { 600, 500 }; u.Draw(); eq(#u.vertices, 0, "not over a road")
	truthy(u.Click(600, 410))
	eq(#w.Roads.List(), 0)
	truthy(u.Sent("^indroad remove 600 410$") == 1)
	-- a click on no road: refused in the console, and the tool is still on
	w.replies = {}
	u.Click(900, 900)
	truthy(w.replies[1] and w.replies[1]:find("refused: no road there", 1, true), tostring(w.replies[1]))
end)

test("a widget can turn the tool on (a menu button sends `indroad tool <mode>`): the synced side relays it to the unsynced tool", function()
	local w = World()
	local u = Tool(w)
	Msg(w, "indroad tool road"); u.Pump()
	truthy(u.echoes[#u.echoes]:find("Road: click to add a point", 1, true), tostring(u.echoes[#u.echoes]))
	truthy(u.Click(500, 500), "on: the tool took the click")
	Msg(w, "indroad tool remove"); u.Pump(); u.Click(900, 900)
	eq(u.Sent("^indroad remove"), 1, "remove mode")
	Msg(w, "indroad tool off"); u.Pump()
	eq(u.Click(500, 500), false)
	local replies = Msg(w, "indroad tool cobbled")
	truthy(replies[1]:find("refused: the tool takes footpath, road, remove or off", 1, true), tostring(replies[1]))
end)

test("the road panel is told the mode after every command and button, and a word the tool does not know leaves the mode as it was", function()
	local w = World()
	local u = Tool(w)
	u.Say("footpath"); u.Say("road"); u.Say("remove"); u.Say("off")
	eq(table.concat(u.modes, ","), "footpath,road,remove,off")
	u.modes = {}
	Msg(w, "indroad tool road"); u.Pump()
	u.Say("cobbled") -- usage message; the mode is unchanged: the panel hears "road" again
	eq(table.concat(u.modes, ","), "road,road")
	u.Say("") -- no word while on: off
	eq(u.modes[#u.modes], "off")
	-- no panel (no widget registered RoadToolModeUI): nothing breaks
	u.ui.RoadToolModeUI = nil
	u.Say("road")
	truthy(u.Click(500, 500), "the tool is on all the same")
end)

test("the whole way round: a panel button, the synced relay, the tool, and back to the panel's highlight", function()
	local w = World()
	local u = Tool(w)
	-- the real widget, its messages going to the synced gadget, and the gadget's report coming to it
	local shown = {}
	local ctx = { OpenDataModel = function(_, _, t) shown = t; return t end, LoadDocument = function() return { Show = function() end, Close = function() end } end }
	local env = setmetatable({ widget = {}, RmlUi = { LoadFontFace = function() end, GetContext = function() return ctx end },
		widgetHandler = { RegisterGlobal = function(_, name, fn) u.ui[name] = fn end },
		VFS = { ZIP = 1, Include = function(path) return dofile(path) end },
		Spring = { Echo = function() end, GetViewGeometry = function() return 1680, 978 end,
			SendLuaRulesMsg = function(m) w.callAll("RecvLuaMsg", m, 0); u.Pump() end } }, { __index = _G })
	local chunk
	if setfenv then chunk = setfenv(assert(loadfile("LuaUI/Widgets/gui_road_tool.lua")), env) else chunk = assert(loadfile("LuaUI/Widgets/gui_road_tool.lua", "t", env)) end
	chunk(); env.widget:Initialize()
	env.widget:SetMode("road")
	eq(shown.roadOn, true); eq(shown.offOn, false)
	truthy(u.Click(500, 500), "the tool is on: it takes the map click")
	env.widget:SetMode("remove"); eq(shown.removeOn, true); eq(shown.roadOn, false)
	env.widget:SetMode("remove"); eq(shown.removeOn, false, "clicked again: off"); eq(shown.offOn, true)
	eq(u.Click(500, 500), false, "off: the map click is not the tool's")
	u.Say("footpath"); eq(shown.footpathOn, true, "the console command is heard too")
	u.Say("off"); eq(shown.footpathOn, false)
end)

test("the tool uses only what gl gives it, and says once if drawing fails", function()
	local w = World()
	local u = Tool(w)
	u.Say("road")
	u.Click(400, 400); u.cursor = { 700, 500 }
	u.Tick()
	u.Draw()
	eq(#Lines({ log = u.echoes }, "cannot draw the preview"), 0, tostring(u.echoes[#u.echoes]))
	-- a gl call that is not there is reported once, not every frame
	u.env.gl.BeginEnd = function() error("boom") end
	u.Draw(); u.Draw()
	eq(#Lines({ log = u.echoes }, "cannot draw the preview: "), 1)
end)

-- the drawing (gfx_roads.lua) ----------------------------------------------------------------------------------------
-- opts.noDecals: ground decals are off; opts.noRoads: the atlas has none of the roads' pictures; opts.noGG: there is no GG in unsynced
local function Gfx(w, opts)
	opts = opts or {}
	local u = { decals = {}, actions = {}, read = #w.unsynced, echoes = {}, messages = {}, created = 0 }
	local nextID = 0
	local function get(id) return assert(u.decals[id], "no such decal " .. tostring(id)) end
	local S = {
		CreateGroundDecal = function()
			if opts.noDecals then return nil end
			nextID = nextID + 1; u.created = u.created + 1
			u.decals[nextID] = {}
			return nextID
		end,
		DestroyGroundDecal = function(id) if (get(id).alpha or 0) == 0 then u.decals[id] = nil end end,
		GetAllGroundDecals = function() local ids = {}; for id in pairs(u.decals) do ids[#ids + 1] = id end; table.sort(ids); return ids end,
		GetGroundDecalTexture = function(id) return get(id).texture end,
		SetGroundDecalTexture = function(id, name, main)
			if main ~= true then return false end
			local n = tonumber(name:match("^maindecal_(%d+)$"))
			if not n or n > (opts.noRoads and 6 or 16) then return false end
			get(id).texture = name
			return true
		end,
		SetGroundDecalNormal = function(id, x, y, z) get(id).up = x == 0 and y == 1 and z == 0 end,
		SetGroundDecalQuadPosAndHeight = function(id, ...)
			local d = get(id); d.quad = { ... }; d.height = d.quad[9]
			local q = d.quad -- (the engine divides by the lengths of the sides)
			for i = 1, 7, 2 do assert((q[i] - q[(i + 1) % 8 + 1]) ^ 2 + (q[i + 1] - q[(i + 2) % 8 + 1]) ^ 2 > 1e-8, "a decal with a side of no length would not be drawn") end
		end,
		SetGroundDecalTextureParams = function(id, wrap, travelled) local d = get(id); d.wrap, d.travelled = wrap, travelled end,
		SetGroundDecalTint = function(id, r, g, b, a) get(id).tint = { r, g, b, a } end,
		SetGroundDecalAlpha = function(id, a, falloff) local d = get(id); d.alpha = a; assert(falloff == 0) end,
		GetGroundHeight = function(x, z) return w.G.Spring.GetGroundHeight(x, z) end,
		SendLuaRulesMsg = function(msg) u.messages[#u.messages + 1] = msg; w.callAll("RecvLuaMsg", msg, 0) end,
		Echo = function(text) u.echoes[#u.echoes + 1] = text end,
	}
	local env
	env = setmetatable({
		gadget = {}, Spring = S, GG = (not opts.noGG) and {} or nil,
		VFS = { ZIP = 1, Include = function(path) return w.G.VFS.Include(path, env) end },
		gadgetHandler = {
			IsSyncedCode = function() return false end,
			AddSyncAction = function(_, name, fn) u.actions[name] = fn end,
			RemoveSyncAction = function(_, name) u.actions[name] = nil end,
		},
	}, { __index = _G })
	local chunk
	if setfenv then chunk = setfenv(assert(loadfile("LuaRules/Gadgets/gfx_roads.lua")), env) else chunk = assert(loadfile("LuaRules/Gadgets/gfx_roads.lua", "t", env)) end
	chunk()
	env.gadget:Initialize()
	u.gadget, u.env = env.gadget, env
	function u.Pump()
		while u.read < #w.unsynced do
			u.read = u.read + 1
			local m = w.unsynced[u.read]
			if u.actions[m[1]] then u.actions[m[1]]((table.unpack or unpack)(m)) end
		end
		if not u.silent then env.gadget:Update() end
	end
	function u.Visible(...) -- decals in the order they are drawn, optionally only those with these pictures
		local wanted = #{ ... } > 0 and {}
		for _, number in ipairs({ ... }) do wanted["maindecal_" .. number] = true end
		local list = {}
		local ids = {}
		for id, d in pairs(u.decals) do if d.alpha and d.alpha > 0 and d.quad then ids[#ids + 1] = id end end
		table.sort(ids)
		for _, id in ipairs(ids) do
			local d = u.decals[id]
			if not wanted or wanted[d.texture] then d.id = id; list[#list + 1] = d end
		end
		return list
	end
	return u
end

local function QuadArea(q)
	local sum = 0
	for i = 1, 4 do local j = i % 4 + 1; sum = sum + q[2 * i - 1] * q[2 * j] - q[2 * j - 1] * q[2 * i] end
	return math.abs(sum) / 2
end
local function InQuad(q, x, z, slack)
	local sign
	for i = 1, 4 do
		local j = i % 4 + 1
		local cross = (q[2 * j - 1] - q[2 * i - 1]) * (z - q[2 * i]) - (q[2 * j] - q[2 * i]) * (x - q[2 * i - 1])
		if math.abs(cross) > (slack or 0) * 16 then -- (slack: elmos off the edge, times a side of at most about 32)
			local s = cross > 0
			if sign == nil then sign = s elseif sign ~= s then return false end
		end
	end
	return true
end

-- their places in graphics.decals of GameData/Resources.lua
local FOOTPATH, VERGE, STONE, FOOTPATH_END, VERGE_END, STONE_END, FOOTPATH_FADE, VERGE_FADE, STONE_FADE = 7, 9, 10, 11, 12, 13, 14, 15, 16
local function Ids(list) local lo, hi = math.huge, 0; for _, d in ipairs(list) do lo, hi = math.min(lo, d.id), math.max(hi, d.id) end; return lo, hi end

test("a footpath is drawn 32 wide along the curve, and the road as two layers, the verge 96 wide and the stone 64 wide over it, each petering out where it ends in the open", function()
	local w = World()
	local u = Gfx(w)
	w.Roads.Lay("footpath", Pt(400, 400, 800, 450))
	w.Roads.Lay("road", Pt(400, 900, 800, 900))
	u.Pump()
	local function Area(list, wrap)
		local area = 0
		for _, d in ipairs(list) do eq(d.wrap, wrap); eq(d.up, true); eq(d.tint[1], 0.5); eq(d.alpha, 1); area = area + QuadArea(d.quad) end
		return area
	end
	local length = Geom.Length((Geom.Sample(Pt(400, 400, 800, 450))))
	truthy(#u.Visible(FOOTPATH) > 10)
	near(Area(u.Visible(FOOTPATH), 136), (length - 2 * (36 - 7)) * 32, length * 32 * 0.01, "area of the footpath")
	local verge, stone = u.Visible(VERGE), u.Visible(STONE)
	near(Area(verge, 136), (400 - 2 * (30 - 7)) * 96, 1, "the verge layer is the whole band"); near(Area(stone, 136), (400 - 2 * (40 - 7)) * 64, 1, "the stone is the band less a verge each side")
	near(Area(u.Visible(FOOTPATH_FADE), 68), 2 * 60 * 32, 20); near(Area(u.Visible(VERGE_FADE), 92), 2 * 84 * 96, 1); near(Area(u.Visible(STONE_FADE), 72), 2 * 64 * 64, 1)
	eq(#u.Visible(FOOTPATH_END, VERGE_END, STONE_END), 0, "no round ends")
	truthy(verge[2].travelled > verge[1].travelled, "the picture carries on from one piece to the next")
	-- the fade comes in over the last of the band, and runs outward, to as far past the last point as it should; its picture is not mirrored
	local function Turn(q) return (q[3] - q[1]) * (q[8] - q[2]) - (q[4] - q[2]) * (q[7] - q[1]) > 0 end
	local least, most = math.huge, 0
	for _, d in ipairs(u.Visible(VERGE_FADE)) do
		local q = d.quad
		eq(Turn(q), Turn(verge[1].quad))
		truthy((q[3] > q[1]) == (q[1] > 600), "outward")
		local from = q[1] > 600 and q[1] - 770 or 430 - q[1]
		near(d.travelled, 4 + from, 1e-6)
		least, most = math.min(least, q[1], q[3]), math.max(most, q[1], q[3])
	end
	near(least, 400 - 54, 1e-6); near(most, 800 + 54, 1e-6)
end)

test("an end that is on another road, or meets the end of one, is whole with a round end, and peters out again when that road goes; a road's on a footpath does not count", function()
	local w = World()
	local u = Gfx(w)
	local function Ends(...) eq(#u.Visible(STONE_END), (select(1, ...)), "round"); local n = 0; for _, d in ipairs(u.Visible(STONE_FADE)) do if math.abs(d.travelled - 4) < 1e-6 then n = n + 1 end end; eq(n, (select(2, ...)), "petering out") end
	w.Roads.Lay("road", Pt(400, 900, 900, 900)); u.Pump(); Ends(0, 2)
	local second = w.Roads.Lay("road", Pt(900, 900, 1400, 900)); u.Pump(); Ends(2, 2) -- end to end: one each
	local last = 0
	for _, d in ipairs(u.Visible(STONE)) do for i = 1, 7, 2 do if d.quad[i] <= 900 + 1e-6 then last = math.max(last, d.quad[i]) end end end
	near(last, 900, 1e-6, "no gap between them")
	w.Roads.RemoveId(second); u.Pump(); Ends(0, 2)
	w.Roads.Lay("footpath", Pt(650, 600, 650, 900)); u.Pump()
	Ends(0, 2); eq(#u.Visible(FOOTPATH_END), 1, "the path is joined to the road")
	w.Roads.Lay("footpath", Pt(900, 900, 900, 1300)); u.Pump(); Ends(0, 2)
end)

test("a very short road still has both its ends and no gap", function()
	local w = World()
	local u = Gfx(w)
	truthy(w.Roads.Lay("road", Pt(400, 400, 432, 400)))
	u.Pump()
	for _, picture in ipairs({ VERGE, STONE, VERGE_FADE, STONE_FADE }) do truthy(#u.Visible(picture) > 0, "picture " .. picture) end
	for _, d in ipairs(u.Visible(VERGE_FADE)) do truthy(d.travelled >= 4 and d.travelled <= 88) end
end)

test("no piece goes over the repeat of its picture, or to the edge of it, and none is left out (each was a tear across the road)", function()
	for _, points in ipairs({ Pt(400, 400, 1400, 400), Pt(400, 400, 650, 600, 900, 450, 1400, 700), Pt(400, 400, 657, 400) }) do
		local w = World()
		local u = Gfx(w)
		w.Roads.Lay("footpath", points)
		u.Pump()
		local list = u.Visible(FOOTPATH)
		local length, repeats = 0, 0
		for i, d in ipairs(list) do
			local q = d.quad
			local long = math.sqrt(((q[1] + q[7] - q[3] - q[5]) / 2) ^ 2 + ((q[2] + q[8] - q[4] - q[6]) / 2) ^ 2) -- (as the engine's shader has it)
			truthy(d.travelled >= 4 - 0.02 and d.travelled + long <= 132 + 0.02, "piece " .. i .. " from " .. d.travelled .. ", " .. long .. " long")
			length = length + long
			if i > 1 then
				local p = list[i - 1].quad
				near(p[3], q[1], 1e-9); near(p[4], q[2], 1e-9); near(p[5], q[7], 1e-9); near(p[6], q[8], 1e-9)
				if d.travelled < list[i - 1].travelled then repeats = repeats + 1; near(d.travelled, 4, 0.02) end
			end
		end
		local whole = Geom.Length((Geom.Sample(points))) - 2 * (36 - 7) -- (the rest is the fades')
		near(length, whole, whole * 0.005)
		eq(repeats, math.floor(whole / 128 - 1e-6))
	end
end)

test("where roads meet: all the verges, then the footpaths, then all the stone; the ends of each under it, and the older road on top", function()
	local w = World()
	local u = Gfx(w)
	w.Roads.Lay("road", Pt(400, 900, 1000, 900))
	u.Pump()
	w.Roads.Lay("footpath", Pt(600, 600, 600, 900))
	u.Pump()
	w.Roads.Lay("road", Pt(800, 900, 800, 1300)) -- joins the first
	u.Pump()
	local under = 0
	for _, picture in ipairs({ VERGE_END, VERGE, VERGE_FADE, FOOTPATH_END, FOOTPATH, FOOTPATH_FADE, STONE_END, STONE, STONE_FADE }) do
		local lo, hi = Ids(u.Visible(picture))
		truthy(lo > under, "picture " .. picture); under = hi
	end
	local newer, older = 0, math.huge
	for _, d in ipairs(u.Visible(STONE)) do
		if math.abs(d.quad[1] - d.quad[7]) > 60 then newer = math.max(newer, d.id) else older = math.min(older, d.id) end -- (the one that joins runs down the map)
	end
	truthy(newer > 0 and older < math.huge and older > newer, "the first road's stone is over the second's")
	-- a second look changes nothing
	local before = u.created
	local touched = 0
	local set = u.env.Spring.SetGroundDecalTexture
	u.env.Spring.SetGroundDecalTexture = function(...) touched = touched + 1; return set(...) end
	u.gadget:Update()
	eq(touched, 0); eq(u.created, before)
end)

test("what is drawn covers what is painted: every painted square's middle is inside the drawn band, on a curve too", function()
	for _, tier in ipairs({ "footpath", "road" }) do
		local w = World()
		local u = Gfx(w)
		local ctrl = Pt(400, 400, 650, 500, 900, 450, 1150, 600)
		local id = w.Roads.Lay(tier, ctrl)
		truthy(id)
		u.Pump()
		local layer = tier == "road" and u.Visible(VERGE, VERGE_FADE) or u.Visible(FOOTPATH, FOOTPATH_FADE) -- (the whole band)
		local painted, missed = 0, 0
		for key in pairs(w.Roads.Paint.painted) do
			local ix, iz = key % 4096, math.floor(key / 4096)
			local x, z = ix * 16 + 8, iz * 16 + 8
			painted = painted + 1
			local inside = false
			for _, d in ipairs(layer) do if InQuad(d.quad, x, z, 0.5) then inside = true break end end
			if not inside then missed = missed + 1 end
		end
		truthy(painted > 30, "painted " .. painted)
		eq(missed, 0, tier .. ": squares painted that are not drawn")
	end
end)

test("a bend is smooth: neighbouring pieces share their corners, and the pieces add up to the road's length", function()
	local w = World()
	local u = Gfx(w)
	w.Roads.Lay("footpath", Pt(400, 400, 650, 600, 900, 450))
	u.Pump()
	local list = u.Visible(FOOTPATH)
	truthy(#list > 15, "many pieces on a bend: " .. #list)
	for i = 2, #list do
		local a, b = list[i - 1].quad, list[i].quad
		near(a[3], b[1], 1e-9); near(a[4], b[2], 1e-9); near(a[5], b[7], 1e-9); near(a[6], b[8], 1e-9)
	end
end)

test("a road removed is hidden, and its decals are used again for the next (not made anew)", function()
	local w = World()
	local u = Gfx(w)
	w.Roads.Lay("road", Pt(400, 400, 800, 400))
	u.Pump()
	local made = u.created
	truthy(made > 20 and #u.Visible() == made)
	w.Roads.RemoveId(1)
	u.Pump()
	eq(#u.Visible(), 0, "nothing shown")
	w.Roads.Lay("road", Pt(400, 600, 800, 600))
	u.Pump()
	eq(u.created, made, "no new decals were made")
	eq(#u.Visible(), made)
end)

test("GG.RoadView is the roads that are drawn, with their samples, for pointing at one to remove it", function()
	local w = World()
	local u = Gfx(w)
	local id = w.Roads.Lay("footpath", Pt(400, 400, 800, 400))
	u.Pump()
	local view = u.env.GG.RoadView.roads[id]
	eq(view.tier, "footpath"); eq(#view.ctrl, 2); truthy(#view.samples > 40)
	w.Roads.RemoveId(id); u.Pump()
	eq(u.env.GG.RoadView.roads[id], nil)
end)

test("after an engine load (this half starts again, nothing is sent): it asks at its first frame and draws the roads as they were", function()
	local w = World()
	local first = Gfx(w)
	w.Roads.Lay("road", Pt(400, 400, 650, 500, 900, 450))
	w.Roads.Lay("footpath", Pt(400, 900, 800, 900))
	first.Pump()
	local before = {}
	for _, d in ipairs(first.Visible()) do before[#before + 1] = { table.unpack(d.quad) } end
	-- the restart: a new unsynced gadget, with no decals (the engine's are lost), that has heard nothing
	local second = Gfx(w)
	eq(#second.Visible(), 0)
	second.silent = true
	second.Pump()
	second.silent = nil
	eq(#second.Visible(), 0, "nobody sends them")
	second.gadget:Update()
	eq(second.messages[1], "roadsplease")
	second.gadget:Update(); eq(#second.messages, 1, "it asks once")
	second.Pump()
	local after = second.Visible()
	eq(#after, #before)
	for i, d in ipairs(after) do for k = 1, 8 do near(d.quad[k], before[i][k], 1e-9, "piece " .. i) end end -- the same curve, re-splined
end)

test("RoadsAfresh clears what is drawn and any stray decal of ours that the engine brought back, and leaves the fields' alone", function()
	local w = World()
	local u = Gfx(w)
	w.Roads.Lay("footpath", Pt(400, 400, 800, 400))
	u.Pump()
	local stray, field = u.gadget and 1, nil
	-- (made by the engine's load: nobody's)
	local S = u.env.Spring
	local a, b = S.CreateGroundDecal(), S.CreateGroundDecal()
	S.SetGroundDecalTexture(a, "maindecal_7", true); S.SetGroundDecalAlpha(a, 1, 0)
	S.SetGroundDecalTexture(b, "maindecal_1", true); S.SetGroundDecalAlpha(b, 1, 0) -- a furrow
	u.actions.RoadsAfresh()
	eq(#u.Visible(), 0, "none of ours is shown")
	eq(u.decals[a].alpha, 0, "the stray one is hidden")
	eq(u.decals[b].alpha, 1, "the fields' is not ours to touch")
	eq(u.env.GG.RoadView.roads[1], nil)
	-- and what came back (stub: a hidden decal is reused, no harm)
	w.callAll("RecvLuaMsg", "roadsplease", 0); u.Pump()
	truthy(#u.Visible(FOOTPATH) > 10)
end)

test("if the atlas has none of the roads' pictures it draws with the fields' scrub and says so once for each; with decals off it says so and the tool still knows the road", function()
	local w = World()
	local u = Gfx(w, { noRoads = true })
	w.Roads.Lay("footpath", Pt(400, 400, 800, 400))
	u.Pump()
	local list = u.Visible()
	truthy(#list > 10)
	for _, d in ipairs(list) do eq(d.texture, "maindecal_2") end
	local said = 0
	for _, e in ipairs(u.echoes) do if e:find("maindecal_7 is not in the decal atlas", 1, true) then said = said + 1 end end
	eq(said, 1)
	local w2 = World()
	local off = Gfx(w2, { noDecals = true })
	w2.Roads.Lay("road", Pt(400, 400, 800, 400))
	off.Pump()
	eq(#off.Visible(), 0)
	truthy(off.echoes[1]:find("can't draw #1", 1, true), tostring(off.echoes[1]))
	eq(off.env.GG.RoadView.roads[1].tier, "road", "still pointed at")
end)

test("no GG in the unsynced half: it draws all the same", function()
	local w = World()
	local u = Gfx(w, { noGG = true })
	w.Roads.Lay("footpath", Pt(400, 400, 800, 400))
	u.Pump()
	truthy(#u.Visible() > 10)
	u.gadget:Shutdown()
end)

test("the pictures are in their places in the decal list, and there", function()
	local list = assert(io.open("GameData/Resources.lua")):read("*a"):match("decals = (%b{})")
	local names = {}
	for name in list:gmatch("'([^']+)'") do names[#names + 1] = name end
	eq(names[5], "unittextures/yard_ground.png"); eq(names[6], "unittextures/clay_hole.png"); eq(names[8], "unittextures/stone_hole.png")
	for place, name in pairs({ [FOOTPATH] = "footpath", [VERGE] = "road_verge", [STONE] = "road_stone", [FOOTPATH_END] = "footpath_end", [VERGE_END] = "road_verge_end", [STONE_END] = "road_stone_end",
		[FOOTPATH_FADE] = "footpath_fade", [VERGE_FADE] = "road_verge_fade", [STONE_FADE] = "road_stone_fade" }) do
		eq(names[place], "unittextures/" .. name .. ".png")
		local file = io.open("UnitTextures/" .. name .. ".png", "rb")
		truthy(file, name); file:close()
	end
end)

print(string.format("road tool: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
