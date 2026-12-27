-- texlua tests/test_fieldshape.lua
local F = dofile("LuaRules/Includes/fieldshape.lua")
local failed = 0
local function check(cond, msg) if not cond then failed = failed + 1; print("FAIL " .. msg) end end
local function near(a, b, tol) return math.abs(a - b) <= (tol or 0.01) end
local function P(...)
	local t, out = { ... }, {}
	for i = 1, #t, 2 do out[#out + 1] = { x = t[i], z = t[i + 1] } end
	return out
end

local square = P(0, 0, 320, 0, 320, 320, 0, 320)
local dented = P(0, 0, 400, 0, 400, 300, 200, 100, 0, 300) -- a notch in the bottom edge

-- outlines
check(F.Area(square) == 320 * 320 and F.Perimeter(square) == 1280, "area and perimeter")
check(near(F.Area(P(0, 0, 0, 100, 100, 0)), 5000), "area does not depend on the way round")
check(F.IsSimple(square) and F.IsSimple(dented), "square and concave outlines are fine")
check(not F.IsSimple(P(0, 0, 100, 100, 100, 0, 0, 100)), "a bow tie is not")
check(not F.IsSimple(P(0, 0, 100, 0)), "two posts are not a field")
check(not F.IsSimple(P(0, 0, 50, 0, 100, 0)), "three posts in a line are not")
check(not F.IsSimple(P(0, 0, 100, 0, 100, 100, 100, 0)), "nor is a repeated post")
check(not F.IsSimple(P(0, 0, 200, 0, 100, 0, 100, 100)), "nor an edge that folds back")
check(F.Contains(square, 10, 10) and not F.Contains(square, -10, 10), "contains")
check(not F.Contains(dented, 200, 200) and F.Contains(dented, 50, 200), "the notch is outside")

check(F.DistanceTo(square, 10, 10) == 0 and F.DistanceTo(square, 350, 100) == 30, "distance to a field")

-- adding posts
local o = {}
for _, p in ipairs(P(0, 0, 320, 0, 320, 320)) do o = F.Insert(o, p.x, p.z) end
check(#o == 3 and F.IsSimple(o), "three posts make a field")
check(F.Insert(P(0, 0, 100, 0), 50, 0) == nil, "a third post in line is refused")
local out, at = F.Insert(square, 160, -80)
check(at == 2 and #out == 5 and F.Area(out) > F.Area(square), "a post outside pushes the edge out")
check(#square == 4, "the original is untouched")
local dent, at2 = F.Insert(square, 160, 80)
check(at2 == 2 and F.Area(dent) < F.Area(square), "a post inside dents the edge in")
check(F.Insert(square, 320, 0) == nil, "a post on top of a post is refused")
local corner = F.Insert(square, 400, -80)
check(corner and F.IsSimple(corner), "a post beyond a corner")

-- furrows
local f, total = F.Furrows(square, { margin = 0 })
check(#f == 20 and near(total, 6400), "a 320 square is 20 rows of 320")
check(near(f[1].x1, f[2].x2) and near(f[1].x2, f[2].x1), "alternate rows run opposite ways")
check(near(f[1].z1, 8) and near(f[20].z1, 312), "rows sit half a spacing inside the edge")
f, total = F.Furrows(square)
check(near(total, 20 * 304), "a margin at each end")
f = F.Furrows(P(0, 0, 320, 0, 320, 100, 0, 100), { across = true })
check(#f == 20 and near(f[1].x1, f[1].x2), "across the longest edge")

f = F.Furrows(dented, { margin = 0 })
local split, inside = false, true
for i, a in ipairs(f) do
	if f[i + 1] and f[i + 1].row == a.row then split = true end
	for s = 1, 9 do
		inside = inside and F.Contains(dented, a.x1 + (a.x2 - a.x1) * s / 10, a.z1 + (a.z2 - a.z1) * s / 10)
	end
end
check(split and inside, "rows split round the notch and never enter it")

f = F.Furrows(square, { usable = function(x, z) return x < 100 or x > 200 end })
local clear = #f == 40
for _, a in ipairs(f) do
	clear = clear and (math.max(a.x1, a.x2) < 100 or math.min(a.x1, a.x2) > 200)
end
check(clear, "furrows stop at bad ground and carry on beyond it")
f, total = F.Furrows(square, { usable = function() return false end })
check(#f == 0 and total == 0, "nothing usable, no furrows")

-- squares covered
local function squares(outline)
	local xs, zs = F.Squares(outline, 16)
	local set = {}
	for i = 1, #xs do
		local key = xs[i] .. "," .. zs[i]
		check(not set[key], "a square is listed once")
		set[key] = true
	end
	return set, #xs
end
local _, n = squares(square)
check(n == 400, "a field along the grid lines covers just the squares inside")
_, n = squares(P(8, 8, 328, 8, 328, 328, 8, 328))
check(n == 441, "through the middle of the squares, where posts stand, it covers those too: " .. n)
_, n = squares({})
check(n == 0, "no outline, no squares")
math.randomseed(3)
for f = 1, 60 do
	local shape = {}
	for _ = 1, 8 do shape = F.Insert(shape, math.random(0, 25) * 16 + 8, math.random(0, 25) * 16 + 8) or shape end
	local set = squares(shape)
	for ix = -1, 27 do
		for iz = -1, 27 do
			local any = false -- by brute force
			for sx = 0.25, 15.75, 0.5 do
				for sz = 0.25, 15.75, 0.5 do
					if not any and F.Contains(shape, ix * 16 + sx, iz * 16 + sz) then any = true end
				end
			end
			check(not any or set[ix .. "," .. iz], "field " .. f .. " covers " .. ix .. "," .. iz)
			if set[ix .. "," .. iz] and not any then
				check(F.DistanceTo(shape, ix * 16 + 8, iz * 16 + 8) < 11.4, "field " .. f .. " is nowhere near " .. ix .. "," .. iz)
			end
		end
	end
end

-- overlapping
local function overlap(a, b)
	local r = F.Overlap(a, b)
	check(r == F.Overlap(b, a), "overlap is the same both ways")
	return r
end
local function box(x, z, w, h) return P(x, z, x + w, z, x + w, z + h, x, z + h) end
check(overlap(box(0, 0, 100, 100), box(50, 50, 100, 100)), "corners overlap")
check(overlap(box(0, 0, 100, 100), box(20, 20, 20, 20)), "one inside the other")
check(overlap(box(0, 0, 100, 100), box(0, 0, 100, 100)), "the same field twice")
check(overlap(box(0, 0, 100, 100), P(100, 100, 100, 0, 0, 0)), "half of it, edges and corners shared")
check(overlap(box(0, 40, 300, 20), box(140, 0, 20, 100)), "a cross")
check(overlap(box(0, 0, 100, 100), box(50, 0, 100, 100)), "side by side in the same row")
check(not overlap(box(0, 0, 100, 100), box(100, 0, 100, 100)), "sharing an edge is fine")
check(not overlap(box(0, 0, 100, 100), box(100, 30, 100, 20)), "or part of one")
check(not overlap(box(0, 0, 100, 100), box(100, 100, 50, 50)), "or a corner")
check(not overlap(box(0, 0, 100, 100), box(200, 0, 50, 50)), "nowhere near")
check(not overlap(dented, P(0, 300, 200, 100, 400, 300)), "filling a dent exactly")
check(overlap(dented, P(0, 300, 200, 84, 400, 300)), "and a little more than fills it")
math.randomseed(4)
for t = 1, 400 do
	local s = {}
	for k = 1, 2 do
		s[k] = {}
		for _ = 1, 6 do s[k] = F.Insert(s[k], math.random(0, 9) * 16 + 7000, math.random(0, 9) * 16 + 7000) or s[k] end
	end
	if #s[1] > 2 and #s[2] > 2 then
		local both = 0 -- by brute force
		for x = 7001, 7143, 2 do
			for z = 7001.3, 7143, 2 do
				if F.Contains(s[1], x, z) and F.Contains(s[2], x, z) then both = both + 1 end
			end
		end
		local r = overlap(s[1], s[2])
		if both > 0 then check(r, "random pair " .. t .. " overlap") end
		if r and both == 0 then -- only a sliver could slip between the samples
			local n = 0
			for x = 7000.1, 7144, 0.35 do
				for z = 7000.17, 7144, 0.35 do
					if F.Contains(s[1], x, z) and F.Contains(s[2], x, z) then n = n + 1 end
				end
			end
			check(n > 0, "random pair " .. t .. " do not overlap")
		end
	end
end

-- a fence nearly in line with the furrows cuts them off short, not into slivers
for _, f in ipairs(F.Furrows(P(0, 0, 640, 40, 640, 400, 0, 400))) do
	local q = f.strip
	local ux, uz = q[3] - q[1], q[4] - q[2]
	local length = math.sqrt(ux * ux + uz * uz)
	ux, uz = ux / length, uz / length
	for _, e in ipairs({ { 1, 7 }, { 3, 5 } }) do
		local lean = math.abs((q[e[1]] - q[e[2]]) * ux + (q[e[1] + 1] - q[e[2] + 1]) * uz)
		check(lean < 2 * 16 + 0.1, "a furrow ends in a sliver " .. lean .. " long")
	end
end

-- the band by the fence
local function inQuad(q, x, z)
	return F.Contains({ { x = q[1], z = q[2] }, { x = q[3], z = q[4] }, { x = q[5], z = q[6] }, { x = q[7], z = q[8] } }, x, z)
end
local band = F.Verge(square, 24, 10)
check(#band == 4, "a piece for each edge")
for _, q in ipairs(band) do
	check(math.abs(F.DistanceTo(square, q[1], q[2]) - 10 * math.sqrt(2)) < 0.01 and not F.Contains(square, q[1], q[2]), "it goes round the outside too")
	check(F.Contains(square, q[5], q[6]), "and the inside")
end
band = F.Verge(square, 24, 10, function(x) return math.abs(x - 160) > 20 end)
check(#band == 6, "broken where a river goes through")
-- the patch in the gateway
local g = F.Gateway(square, 160, 0, 0, -1, 100, 52, 10) -- the top edge, so out is up
check(g[1] == 110 and g[2] == -10 and g[3] == 210 and g[4] == -10 and g[6] == 52 and g[8] == 52, "in front of the gate and behind it")
check((g[3] - g[1]) * (g[8] - g[2]) - (g[4] - g[2]) * (g[7] - g[1]) > 0, "the same way round as the rest")
g = F.Gateway(square, 0, 160, -1, 0, 100, 52, 10)
check((g[3] - g[1]) * (g[8] - g[2]) - (g[4] - g[2]) * (g[7] - g[1]) > 0 and g[5] == 52 and g[7] == 52, "whichever side it is on")
g = F.Gateway(P(0, 0, 400, 0, 400, 40, 0, 40), 200, 0, 0, -1, 100, 52, 10)
check(g[6] < 48 and g[3] - g[1] < 95, "smaller in a narrow field, but for its faded edge")

math.randomseed(9)
local bare, left = 0, 0
for n = 1, 150 do
	local shape = {}
	for _ = 1, 7 do shape = F.Insert(shape, math.random(0, 40) * 16 + 8, math.random(0, 40) * 16 + 8) or shape end
	local verge, furrows = F.Verge(shape, 24, 14), F.Furrows(shape)
	for _, q in ipairs(verge) do
		check((q[3] - q[1]) * (q[8] - q[2]) - (q[4] - q[2]) * (q[7] - q[1]) > -0.5, "field " .. n .. ": the band goes round the right way")
		for s = 0, 10 do -- its sides stay in the field
			local x, z = q[7] + (q[5] - q[7]) * s / 10, q[8] + (q[6] - q[8]) * s / 10
			check(F.Contains(shape, x, z) or F.DistanceTo(shape, x, z) < 4, "field " .. n .. ": the band sticks out")
		end
	end
	for _ = 1, 150 do
		local x, z = math.random() * 656, math.random() * 656
		if F.Contains(shape, x, z) then
			local furrowed, scrub = false, false
			for _, f in ipairs(furrows) do furrowed = furrowed or inQuad(f.strip, x, z) end
			if not furrowed then
				left = left + 1
				for _, q in ipairs(verge) do scrub = scrub or inQuad(q, x, z) end
				if not scrub then bare = bare + 1 end
			end
		end
	end
end
check(left > 100 and bare / left < 0.05, "nearly all the ground that is not ploughed is covered: " .. bare .. " of " .. left .. " bare")

-- the way round the outside
check(F.WayRound(square, -50, -50, 400, -50, 20) == nil, "nothing in the way")
local wx, wz = F.WayRound(square, -50, 100, 160, -30, 20)
check(math.abs(wx + 14.14) < 0.1 and math.abs(wz + 14.14) < 0.1, "round the nearest corner")
check(F.WayRound(square, -50, 100, 160, -30, 20, function(x, z) return x > 0 or z > 0 end) ~= nil, "or another, if that one can't be used")
check(F.WayRound(square, -50, 100, 160, -30, 20, function() return false end) == nil, "or there is no way")
math.randomseed(4)
for n = 1, 1000 do
	local shape = {}
	for _ = 1, 9 do shape = F.Insert(shape, math.random(0, 40) * 16 + 8, math.random(0, 40) * 16 + 8) or shape end
	local x, z, tx, tz
	repeat x, z = math.random(-100, 750), math.random(-100, 750) until not F.Contains(shape, x, z)
	repeat tx, tz = math.random(-100, 750), math.random(-100, 750) until not F.Contains(shape, tx, tz)
	-- walk it, as folk do: a step at a time, asking again on the way
	local steps, crossed = 0, 0
	while (x - tx) ^ 2 + (z - tz) ^ 2 > 64 and steps < 1000 do
		steps = steps + 1
		local gx, gz = F.WayRound(shape, x, z, tx, tz, 20)
		gx, gz = gx or tx, gz or tz
		local d = math.sqrt((gx - x) ^ 2 + (gz - z) ^ 2)
		local s = math.min(12 / math.max(d, 0.01), 1)
		x, z = x + (gx - x) * s, z + (gz - z) * s
		if F.Contains(shape, x, z) then crossed = crossed + 1 end
	end
	check(steps < 1000, "walk " .. n .. " gets there")
	check(crossed == 0, "walk " .. n .. " keeps out of the field")
end

-- patches, and which of them can be reached
f = F.Furrows(square)
check(F.MarkPatches(f) == 1, "an open field is one patch")
local bank = F.Furrows(square, { usable = function(x, z) return math.abs(x - z) > 40 end })
check(F.MarkPatches(bank) == 2, "a river corner to corner makes two")
local function river(x, z) return math.abs(x - z) > 20 end
local got = F.ReachablePatches(bank, 300, 10, river)
local ways = 0
for _ in pairs(got) do ways = ways + 1 end
check(ways == 1, "only the near bank can be reached")
for _, a in ipairs(bank) do
	if got[a.patch] then check(a.x1 > a.z1, "and it is the near one") end
end
local function ford(x, z) return river(x, z) or x > 500 end
got = F.ReachablePatches(bank, 300, 10, ford)
check(got[1] and got[2], "both can by a ford outside the field")
got = F.ReachablePatches(bank, 300, 10, ford, 64)
check(not (got[1] and got[2]), "but not one beyond the margin")
check(next(F.ReachablePatches({}, 0, 0, river)) == nil and F.MarkPatches({}) == 0, "no furrows, no patches")

-- Random fields, grown a post at a time on the 16-elmo grid
math.randomseed(1)
for n = 1, 500 do
	local shape = {}
	for _ = 1, 12 do
		shape = F.Insert(shape, math.random(0, 60) * 16, math.random(0, 60) * 16) or shape
	end
	check(F.IsSimple(shape), "random field " .. n .. " is simple")
	local fs, length = F.Furrows(shape, { margin = 0, minLength = 0, spacing = 4 })
	check(near(length * 4 / F.Area(shape), 1, 0.05), "random field " .. n .. ": furrows cover the area")
	for _, f in ipairs(F.Furrows(shape)) do
		for c = 1, 7, 2 do
			check(F.DistanceTo(shape, f.strip[c], f.strip[c + 1]) < 0.1, "random field " .. n .. ": a strip sticks out by "
				.. F.DistanceTo(shape, f.strip[c], f.strip[c + 1]))
		end
	end
	for _, a in ipairs(fs) do
		if not F.Contains(shape, (a.x1 + a.x2) / 2, (a.z1 + a.z2) / 2) and a.length > 0.1 then
			check(false, "random field " .. n .. ": a furrow is outside")
		end
	end
end

print(failed == 0 and "fieldshape: ok" or (failed .. " failed"))
os.exit(failed == 0 and 0 or 1)
