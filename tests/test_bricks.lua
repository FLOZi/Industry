-- The brickworks: a press, a clay pit dug into the ground, a drying yard and a clamp.
-- From the repo root:  texlua tests/test_bricks.lua
local H = dofile("tests/harness.lua")
local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function truthy(v, msg) if not v then error(msg or "expected truthy", 2) end end

VFS = { ZIP = 1, Include = function(path) return dofile(path) end }
local ClayPit = dofile("LuaRules/Includes/claypit.lua")

local CLAY = { ["LuaRules/Configs/geology/testmap.lua"] = { { kind = "clay", richness = 1, 2000, 800, 3000, 800, 3000, 1800, 2000, 1800 } } }
local function started(opts)
	opts = opts or {}
	opts.capacity = 1
	opts.files = opts.files or CLAY
	opts.groundHeight = opts.groundHeight or function() return 100 end
	local w = H.New(opts)
	w.Start()
	local State, yard = w.G.GG.State, nil
	State.ForEach(function(o) if o.type == "yard" then yard = o end end)
	return w, State, yard
end
local function send(w, msg)
	for _, g in ipairs(w.gadgets) do
		if g.gadget.RecvLuaMsg and g.gadget:RecvLuaMsg(msg, 0) then return end
	end
	error("nobody took " .. msg)
end
local function press(w, x, z) return w.G.GG.State.classes.brickpress:Begin("brick_press", x or 1900, 0, z or 1100, 0, true) end
-- All the markers of a building with areas, in order
local function markersOf(w, o)
	local list = {}
	for _, oid in ipairs(o.areas) do for _, m in ipairs(w.G.GG.State.Get(oid).markers) do list[#list + 1] = m end end
	return list
end
-- What to choose the next marker from: one that is there, or the building
local function menuOf(w, o)
	local first = markersOf(w, o)[1]
	return first and w.G.GG.State.UnitOf(first) or o.unitID
end
local function mark(w, p, x, z, from)
	local yard
	w.G.GG.State.ForEach(function(o) if o.type == "yard" then yard = o end end)
	local before = #markersOf(w, p)
	send(w, "indanchor " .. (from or menuOf(w, p)))
	w.G.Spring.GiveOrderToUnit(yard.unitID, -w.def.clay_marker.id, { x, 0, z, 0 }, {})
	send(w, "indanchor 0")
	return #markersOf(w, p) > before
end
local function pit(w, p, x1, z1, x2, z2)
	x1, z1, x2, z2 = x1 or 2040, z1 or 904, x2 or 2408, z2 or 1304
	return mark(w, p, x1, z1) and mark(w, p, x2, z1) and mark(w, p, x2, z2) and mark(w, p, x1, z2)
end
local function staff(w, b, n)
	for i = 1, n do b:AssignWorker(w.G.GG.State.classes.worker:Begin(b.xyz[1] + 40, 0, b.xyz[3] + 40 + i)) end
end
local function says(obj, text)
	return table.concat(obj:InfoLines(), "\n"):find(text, 1, true)
end
local function lowest(w)
	local low = 0
	for key, y in pairs(w.heights) do low = math.min(low, y - 100) end
	return low
end

test("where holes go: on the clay, clear of each other, the edge and what is in the way", function()
	local outline = { { x = 0, z = 0 }, { x = 600, z = 0 }, { x = 600, z = 500 }, { x = 0, z = 500 } }
	local function place(more)
		local o = { outline = outline, holes = {}, things = {}, richness = function() return 1 end, height = function() return 100 end,
			gentle = function() return true end, x = -100, z = 250, most = 8 }
		for k, v in pairs(more or {}) do o[k] = v end
		return ClayPit.Place(o)
	end
	local holes = place({ things = { { x = 300, z = 250, half = 32 } } })
	truthy(#holes >= 4, "several: " .. #holes)
	for i, h in ipairs(holes) do
		truthy(not h.bank or h.radius < h.outer.radius)
		h = ClayPit.Outer(h)
		truthy(h.radius >= ClayPit.MIN_RADIUS and h.radius <= ClayPit.MAX_RADIUS)
		truthy(math.min(h.x, h.z, 600 - h.x, 500 - h.z) >= h.radius, "inside")
		truthy(math.max(math.abs(h.x - 300), math.abs(h.z - 250)) - 32 >= h.radius * 0.7, "clear of the building")
		for j = 1, i - 1 do
			local other = ClayPit.Outer(holes[j])
			truthy(math.sqrt((h.x - other.x) ^ 2 + (h.z - other.z) ^ 2) >= h.radius + other.radius, "apart")
		end
	end
	eq(#place({ richness = function() return 0 end }), 0, "no clay")
	eq(#place({ gentle = function() return false end }), 0, "too steep")
	eq(#place({ height = function() return 4 end }), 0, "it would flood")
	for _, h in ipairs(place({ richness = function(x) return x < 300 and 2 or 0 end })) do truthy(h.x < 300 and h.richness == 2) end
	eq(#place({ most = 0 }), 0)
	for _, h in ipairs(place({ height = function(x) return 100 + x * 0.15 end })) do
		truthy(h.limit == "slope" and h.depth < h.radius * 0.8 * ClayPit.STEEP, "less steep on a slope")
		truthy(not h.bank or h.bank[1] < -0.99, "and its bank is downhill")
	end
	local wet = 0
	for _, h in ipairs(place({ height = function() return 15 end })) do
		truthy(h.depth <= 14, "not down to the water") -- (its very middle is between the points that make up the ground)
		if h.limit == "water" and h.depth > 10 then wet = wet + 1 end
	end
	truthy(wet >= 3, "but near it")
end)

test("three are seen at work at the press, and the others dig", function()
	local w = started()
	local p = press(w); pit(w, p); p.resources.clay = 9; staff(w, p, 5)
	w.Step(60)
	local at, digging = {}, 0
	for oid in pairs(p.workers) do
		local worker = w.G.GG.State.Get(oid)
		if worker._station then at[worker._station.index] = worker._tool else digging = digging + 1 end
	end
	eq(p:Hands(), 3); eq(at[1], "mould"); eq(at[2], "lever"); eq(at[3], "push_west"); eq(digging, 2)
end)

test("the shape of a hole: it only ever gets deeper, can be walked out of, and keeps to its own ground", function()
	local grounds = {
		flat = function() return 100 end,
		slope = function(x, z) return 100 + x * 0.1 - z * 0.05 end,
		bumpy = function(x, z) return 100 + x * 0.05 + 3 * math.sin(x / 13) * math.cos(z / 17) end,
	}
	for name, was in pairs(grounds) do
		local holes = ClayPit.Place({ outline = { { x = 0, z = 0 }, { x = 300, z = 0 }, { x = 300, z = 300 }, { x = 0, z = 300 } }, holes = {}, things = {},
			richness = function() return 1 end, gentle = function() return true end, height = was, x = -100, z = 150, most = 1 })
		local hole = holes[1]
		truthy(hole and hole.bank, name)
		local outer, last = hole.outer, 1000
		for dug = 0, ClayPit.FULL, 4 do
			hole.dug = dug
			local function now(x, z) return ClayPit.Ground(hole, x, z, was(x, z)) end
			local middle = now(hole.x, hole.z)
			truthy(middle <= last + 0.5, name .. ": deeper"); last = middle
			for x = -8, 304, 8 do for z = -8, 304, 8 do
				local function steep(h) return math.sqrt((h(x + 8, z) - h(x, z)) ^ 2 + (h(x, z + 8) - h(x, z)) ^ 2) / 8 end
				truthy(steep(now) <= math.max(0.46, steep(was) + 0.03), name .. ": too steep, " .. steep(now)) -- (0.477 is what folk can climb)
				if (x - outer.x) ^ 2 + (z - outer.z) ^ 2 >= outer.radius ^ 2 then
					truthy(math.abs(now(x, z) - was(x, z)) < 0.3, name .. ": past its edge by " .. now(x, z) - was(x, z))
				end
			end end
		end
		truthy(was(hole.x, hole.z) - last > (name == "bumpy" and 14 or 20), name .. ": deep, " .. was(hole.x, hole.z) - last)
		local x, z = hole.x + hole.bank[1] * (hole.radius + 8), hole.z + hole.bank[2] * (hole.radius + 8)
		truthy(ClayPit.Ground(hole, x, z, was(x, z)) - was(x, z) > 2.5, name .. ": it has a bank")
	end
end)

test("a pit is marked out like a coppice, and only then is anyone taken on", function()
	local w = started()
	local p = press(w)
	truthy(not p:TakesWorkers() and says(p, "0 markers of at least 3"))
	truthy(pit(w, p)); w.Step(10)
	truthy(p.formed and #p.holes >= 2 and p:TakesWorkers() and says(p, "digging in 2 of "), "it has places to dig")
	eq(next(w.heights), nil, "nothing has been dug yet")
	eq(w.G.GG.BuildingMask.Get(math.floor(2200 / 16), math.floor(1100 / 16)), 0, "nothing can be built there")
	eq(w.G.GG.State.classes.clamp:Begin("clamp", p.holes[1].x, 0, p.holes[1].z, 0, true), nil, "not even a part")
	truthy(not mark(w, p, 2700, 1100), "too far off")
end)

test("a press can have two pits, and both are dug", function()
	local w, State = started()
	local p = press(w)
	truthy(pit(w, p, 2040, 904, 2312, 1096)); local one = p:Open(); truthy(one > 0)
	for _, at in ipairs({ { 2040, 1128 }, { 2312, 1128 }, { 2312, 1400 } }) do truthy(mark(w, p, at[1], at[2], p.unitID)) end
	eq(#p:Formed(), 2); eq(p:InHand(), nil)
	local open = {}
	for _, hole in ipairs(p:OpenHoles()) do
		eq(p:AreaAt(hole.x, hole.z).oid, hole.areaOid); open[hole.areaOid] = (open[hole.areaOid] or 0) + 1
	end
	truthy(open[p.areas[1]] and open[p.areas[2]], "each has holes that are worked from the start"); truthy(p:Open() > one)
	for _, hole in ipairs(p.holes) do for _, other in ipairs(p.holes) do truthy(hole == other or hole.number ~= other.number) end end
	for i = 1, 4 do p:AssignWorker(State.classes.worker:Begin(1940, 0, 1140 + i)) end
	w.StepUntil(function()
		local dug = {}
		for _, hole in ipairs(p.holes) do if hole.dug > 0 then dug[hole.areaOid] = true end end
		return dug[p.areas[1]] and dug[p.areas[2]]
	end, 20000, "both are dug")
end)

test("where there is no clay it says so", function()
	local w = started()
	local p = press(w, 1500, 2500)
	truthy(pit(w, p, 1540, 2400, 1900, 2700))
	eq(#p.holes, 0); truthy(not p:TakesWorkers() and says(p, "nowhere to dig"))
end)

test("they dig, the ground goes down, and bricks are pressed", function()
	local w = started()
	local p = press(w); pit(w, p); staff(w, p, 4)
	w.Step(6000)
	local dug = 0
	for _, h in ipairs(p.holes) do dug = dug + h.dug end
	truthy(dug >= 5, "dug " .. dug)
	truthy(p:Stock("formedbricks") > 0, "pressed")
	truthy(p:Stock("clay") <= p:Capacity("clay"))
	truthy(lowest(w) < -0.5, "it goes down: " .. lowest(w))
	truthy(p.holes[1].dug > 0 and p.holes[2].dug > 0, "more than one at once")
end)

test("the whole chain, from the ground to the builder's yard", function()
	local w, State, yard = started()
	local p = press(w); pit(w, p); staff(w, p, 4)
	local drying = State.classes.dryingyard:Begin("drying_yard", 1900, 0, 1200, 0, true)
	local clamp = State.classes.clamp:Begin("clamp", 1800, 0, 1200, 0, true)
	truthy(drying and clamp); staff(w, clamp, 2)
	truthy(not drying:TakesWorkers(), "nobody works in the yard")
	local lit, bricks = false, 0
	for _ = 1, 400 do
		w.Step(100)
		if clamp.lit and not lit then
			lit = true
			truthy(says(clamp, "burning"))
			clamp.resources.firewood = 0
		elseif not lit then
			clamp.resources.firewood = 12 -- (somebody else's business)
		end
		bricks = math.max(bricks, clamp:Stock("bricks"))
		truthy(drying:Stock("formedbricks") + drying:Stock("driedbricks") <= 40, "no more than there is room for")
		if bricks > 0 then break end
	end
	truthy(lit and bricks > 0 and bricks <= 18, "bricks: " .. bricks)
	truthy(clamp:Offers("bricks") and not clamp:Offers("driedbricks") and not p:Offers("clay") and not drying:Offers("formedbricks"))
	w.Step(100)
	truthy(not clamp.lit, "no more, without fuel")
end)

test("bricks are dry when their time is up, and not before", function()
	local w, State = started()
	local p = press(w)
	local d = State.classes.dryingyard:Begin("drying_yard", 1900, 0, 1200, 0, true)
	truthy(d:ReceiveResource("formedbricks", 5)); w.Step(300)
	truthy(d:ReceiveResource("formedbricks", 3)); w.Step(200)
	eq(d:Stock("driedbricks"), 0); w.Step(120)
	eq(d:Stock("driedbricks"), 5); eq(d:Stock("formedbricks"), 3); eq(d:Available("driedbricks"), 5)
	eq(d:Free("formedbricks"), 32); truthy(not d:ReceiveResource("formedbricks", 33))
	w.Step(300); eq(d:Stock("driedbricks"), 8)
	truthy(d:TakesFrom(p) and not d:TakesFrom(press(w, 1500, 1500)), "from its own press")
end)

test("a game that is loaded has its own holes, half-dried bricks and burning clamp", function()
	local w, State = started()
	local p = press(w); pit(w, p); w.Step(10)
	local d = State.classes.dryingyard:Begin("drying_yard", 1900, 0, 1200, 0, true)
	local c = State.classes.clamp:Begin("clamp", 1800, 0, 1200, 0, true)
	d:ReceiveResource("formedbricks", 4)
	c.resources = { driedbricks = 20, firewood = 6 }; staff(w, c, 1); w.Step(20)
	truthy(c.lit)
	w.G.GG.SaveLoad.Quick("before")
	p.holes[1].dug = 80; w.Step(10)
	local deep = lowest(w)
	truthy(deep < -5)
	w.G.GG.SaveLoad.Quick("after")
	truthy(w.G.GG.SaveLoad.QuickLoad("before")); w.Step(10)
	eq(next(w.heights), nil, "filled in again")
	truthy(w.G.GG.SaveLoad.QuickLoad("after")); w.Step(10)
	eq(lowest(w), deep, "and dug again")
	d, c, p = State.Get(d.oid), State.Get(c.oid), State.Get(p.oid)
	truthy(c.lit and p.formed and #p.holes > 1)
	truthy(#d.lots == 1); w.Step(700); truthy(#d.lots == 0 and d:Stock("formedbricks") == 0, "they dried"); truthy(c:Stock("bricks") > 0 or not c.lit, "it burns out")
end)

test("holes stay when the press goes, nothing is built on them, and another press takes them over", function()
	local w, State = started()
	local p = press(w); pit(w, p); w.Step(10)
	local hole = p.holes[1]
	hole.dug = 80; w.Step(10)
	local deep, x, z = lowest(w), hole.x, hole.z
	w.G.Spring.DestroyUnit(p.unitID); w.Step(20)
	eq(lowest(w), deep, "still there")
	eq(w.G.GG.BuildingMask.Get(math.floor(x / 16), math.floor(z / 16)), 0)
	eq(w.G.GG.BuildingMask.Get(math.floor(2200 / 16), math.floor(890 / 16)), 1, "the rest is free")
	State.ForEach(function(o) truthy(o.type ~= "claymarker") end)
	w.G.GG.SaveLoad.Quick("q"); truthy(w.G.GG.SaveLoad.QuickLoad("q")); w.Step(10)
	eq(lowest(w), deep, "after a load too")
	local new = press(w); pit(w, new); w.Step(10)
	eq(new.holes[1].dug, 80); eq(new.holes[1].x, x); eq(lowest(w), deep)
	local numbers = {}
	for _, h in ipairs(new.holes) do truthy(h.number and not numbers[h.number]); numbers[h.number] = true end
end)

test("taking a marker away lets go of the holes outside, and keeps the others", function()
	local w, State = started()
	local p = press(w); pit(w, p); w.Step(10)
	for _, h in ipairs(p.holes) do h.dug = 10 end
	local n = #p.holes
	State.ForEach(function(o) if o.type == "claymarker" and o.xyz[1] > 2300 and o.xyz[3] > 1200 then send(w, "indremove " .. o.unitID) end end)
	w.Step(10)
	eq(#markersOf(w, p), 3); truthy(n > 0)
	local total = 0
	State.ForEach(function(o) for _, h in ipairs(o.holes or {}) do if h.dug == 10 then total = total + 1 end end end)
	eq(total, n, "none is lost")
end)

test("folk fetch the clamp's firewood as well as its bricks", function()
	local w, State = started()
	local p = press(w)
	local drying = State.classes.dryingyard:Begin("drying_yard", 1900, 0, 1200, 0, true)
	local clamp = State.classes.clamp:Begin("clamp", 1800, 0, 1200, 0, true)
	local shelter = State.classes.coppice:Begin("woodmans_shelter", 1700, 0, 1100, 0, true)
	shelter.resources.firewood = 8
	drying.resources.driedbricks = 20
	staff(w, clamp, 2)
	for _ = 1, 300 do w.Step(20); if clamp.lit then break end end
	truthy(clamp.lit, "it is lit: " .. clamp:Stock("driedbricks") .. " bricks, " .. clamp:Stock("firewood") .. " firewood")
end)

test("after the engine has loaded a game, the ground and the pictures on it are made again", function()
	local w = started()
	local p = press(w); pit(w, p); w.Step(10)
	p.holes[1].dug = 80; w.Step(10)
	local deep = lowest(w)
	w.heights = {} -- (as if it had not been shown)
	local before = #w.unsynced
	send(w, "indresync")
	eq(lowest(w), deep)
	local told = 0
	for i = before + 1, #w.unsynced do if w.unsynced[i][1] == "ClayHole" then told = told + 1 end end
	eq(told, 1)
end)

test("a clamp with no room for what it would make is not lit, and says why", function()
	local w, State = started()
	press(w)
	local clamp = State.classes.clamp:Begin("clamp", 1800, 0, 1200, 0, true)
	staff(w, clamp, 2)
	clamp.resources = { driedbricks = 20, firewood = 12, bricks = 30 } -- as in FLOZi's save of 1 Jan 2027
	w.Step(600)
	truthy(not clamp.lit); truthy(says(clamp, "no room for more bricks"))
	clamp:Consume("bricks", 12)
	w.Step(20); truthy(clamp.lit); truthy(not says(clamp, "no room"), "not while it burns")
end)

test("one alone at a clamp fetches all the firewood it takes, and lights it", function()
	local w, State = started()
	press(w)
	local drying = State.classes.dryingyard:Begin("drying_yard", 1900, 0, 1200, 0, true)
	local clamp = State.classes.clamp:Begin("clamp", 1800, 0, 1200, 0, true)
	local shelter = State.classes.coppice:Begin("woodmans_shelter", 1700, 0, 1100, 0, true)
	shelter.resources.firewood = 20
	drying.resources.driedbricks = 20
	staff(w, clamp, 1)
	for _ = 1, 600 do w.Step(20); if clamp.lit then break end end
	truthy(clamp.lit, "it is lit: " .. clamp:Stock("driedbricks") .. " bricks, " .. clamp:Stock("firewood") .. " firewood")
end)

test("bricks are taken from the clamp to the builder's yard, and to a warehouse", function()
	for _, where in ipairs({ "yard", "warehouse" }) do
		local w, State, yard = started()
		press(w)
		local clamp = State.classes.clamp:Begin("clamp", 1800, 0, 1200, 0, true)
		clamp.resources.bricks = 18
		local to = yard
		if where == "yard" then
			yard.resources.bricks = 0
			if yard.workerCount == 0 then staff(w, yard, 1) end
		else
			to = State.classes.warehouse:Begin("warehouse", 1600, 0, 1300, 0, true)
			staff(w, clamp, 2)
		end
		local before = to:Stock("bricks")
		for _ = 1, 100 do w.Step(100); if to:Stock("bricks") > before + 2 then break end end
		truthy(to:Stock("bricks") > before + 2 and clamp:Stock("bricks") < 18, where .. ": " .. to:Stock("bricks") .. ", left " .. clamp:Stock("bricks"))
	end
end)

test("a kiln is filled, fired and emptied like a clamp, and there can be two", function()
	local w, State = started()
	press(w)
	local drying = State.classes.dryingyard:Begin("drying_yard", 1900, 0, 1200, 0, true)
	local shelter = State.classes.coppice:Begin("woodmans_shelter", 1700, 0, 1000, 0, true)
	shelter.resources.firewood = 8
	drying.resources.driedbricks = 40
	local kiln = State.classes.clamp:Begin("brick_kiln", 1800, 0, 1200, 0, true)
	staff(w, kiln, 3)
	for _ = 1, 600 do w.Step(20); if kiln:Stock("bricks") > 0 then break end end
	eq(kiln:Stock("bricks"), 39); eq(kiln:Stock("driedbricks"), 0); eq(kiln:Stock("firewood"), 0)
	truthy(kiln:Offers("bricks") and not kiln.lit)
	truthy(State.classes.clamp:Begin("brick_kiln", 1700, 0, 1200, 0, true))
	eq(State.classes.clamp:Begin("brick_kiln", 1800, 0, 1300, 0, true), nil, "no more than two")
	truthy(State.classes.clamp:Begin("clamp", 1900, 0, 1300, 0, true), "a clamp is counted apart")
end)

test("a quarry: stone is dug as clay is, but slowly, and is a weight to carry to the yard", function()
	local w, State, yard = started({ files = { ["LuaRules/Configs/geology/testmap.lua"] = {
		{ kind = "stone", 2000, 800, 3000, 800, 3000, 1800, 2000, 1800 }, { kind = "clay", 1000, 800, 1900, 800, 1900, 1800, 1000, 1800 } } } })
	local q = State.classes.quarry:Begin("quarry", 1940, 0, 1100, 0, true)
	truthy(not q:TakesWorkers() and says(q, "mark out some stone"))
	local function peg(x, z)
		local before = #markersOf(w, q)
		send(w, "indanchor " .. menuOf(w, q))
		w.G.Spring.GiveOrderToUnit(yard.unitID, -w.def.quarry_marker.id, { x, 0, z, 0 }, {})
		send(w, "indanchor 0")
		return #markersOf(w, q) > before
	end
	truthy(peg(2040, 904) and peg(2408, 904) and peg(2408, 1304) and peg(2040, 1304))
	truthy(#q.holes > 1 and q:TakesWorkers() and q:Formed()[1].kind == "quarry"); eq(q.holes[1].kind, "stone")
	staff(w, q, 4)
	yard.resources.stone = 0
	local slow, usual
	local seen = {} -- what they are seen with
	for _ = 1, 400 do
		w.Step(50)
		State.ForEach(function(o)
			if o.type == "worker" and o.unitID then
				local speed = w.units[o.unitID].maxSpeed
				if o:Stock("stone") > 0 then slow = speed or slow else usual = speed or usual end
			end
		end)
	end
	for _, m in ipairs(w.unsynced) do if m[1] == "FolkCarry" and m[3] then seen[m[3]] = true end end
	truthy(seen.barrowpick and seen.picking and seen.barrow_stone, "a pick in a barrow, then at work, then the stone in it")
	truthy(q:Stock("stone") > 2, "stone: " .. q:Stock("stone"))
	truthy(lowest(w) < 0, "the ground goes down")
	if slow and usual then truthy(slow < usual, "slowed by it") end
	truthy(q:Offers("stone") and not q:Offers("clay"))
	-- a clay hole is no use to a quarry
	local before = #w.unsynced
	q.holes[1].dug = 80; w.Step(20)
	local kind
	for i = before + 1, #w.unsynced do if w.unsynced[i][1] == "ClayHole" then kind = w.unsynced[i][8] end end
	eq(kind, "stone", "it has a picture of its own")
	w.G.GG.SaveLoad.Quick("q"); truthy(w.G.GG.SaveLoad.QuickLoad("q")); w.Step(20)
	q = State.Get(q.oid); truthy(q.formed and q.holes[1].dug >= 80)
end)

print(passed .. " passed, " .. failed .. " failed")
os.exit(failed == 0 and 0 or 1)
