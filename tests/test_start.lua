-- The starting town: three cottages, a field, a mill and the yard, everyone housed and working.
-- From the repo root:  texlua tests/test_start.lua
local H = dofile("tests/harness.lua")

local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function truthy(v, msg) if not v then error(msg or "expected truthy", 2) end end

local function town(opts)
	opts = opts or {}
	opts.start = "town"; opts.residents = 4
	if opts.fuel == nil then opts.fuel = true end -- (the real bakehouse has three places and burns firewood)
	opts.asInGame = true
	local w = H.New(opts)
	w.Start()
	return w, w.G.GG.State
end
local function all(State, pred)
	local list = {}
	State.ForEach(function(o) if pred(o) then list[#list + 1] = o end end)
	table.sort(list, function(a, b) return a.oid < b.oid end)
	return list
end
local function ofType(State, t) return all(State, function(o) return o.type == t end) end
local function named(State, defName) return all(State, function(o) return o.defName == defName end)[1] end

test("the town: two cottages, a farm, a bakehouse, a mill, a field and the yard", function()
	local w, State = town()
	eq(#ofType(State, "home"), 3)
	for _, home in ipairs(ofType(State, "home")) do
		truthy(home.finished); eq(home.residentCount, 4)
	end
	eq(#all(State, function(o) return o.defName == "cottage" end), 2)
	local farm, field = named(State, "laithe_house"), ofType(State, "postfield")[1]
	eq(field:Farm(), farm, "the field is the farm's")
	local atHome = 0
	for oid in pairs(field.workers) do if State.Get(oid).homeOid == farm.oid then atHome = atHome + 1 end end
	eq(atHome, 2, "and its folk live there")
	eq(#ofType(State, "yard"), 1); eq(#all(State, function(o) return o.defName == "mill" end), 1)
	local bakehouse = named(State, "bakehouse")
	truthy(bakehouse and bakehouse.finished and not bakehouse.yearBuilt, "a bakehouse, from before the game began")
	eq(bakehouse.workerCount, 3, "and its three places are filled from the start")
	eq(#ofType(State, "postfield"), 1); eq(#ofType(State, "fieldpost"), 3)
	eq(#all(State, function(o) return o.defName == "terrace" end), 0, "no terraces")
end)

test("the mill has wheat to grind and the bakehouse flour to bake, but nothing is made yet", function()
	local w, State = town()
	local mill, bakehouse = named(State, "mill"), named(State, "bakehouse")
	eq(mill:Stock("wheat"), mill:Capacity("wheat")); eq(mill:Stock("flour"), 0)
	eq(bakehouse:Stock("flour"), bakehouse:Capacity("flour")); eq(bakehouse:Stock("bread"), 0)
	for _, home in ipairs(ofType(State, "home")) do
		eq(home:Stock("bread"), math.floor(home:Capacity("bread") * 0.2), "a little bread in each cottage"); truthy(home:Stock("bread") > 0)
	end
end)

test("twelve folk, all housed: every home full, one housekeeper each", function()
	local w, State = town()
	local folk = ofType(State, "worker")
	eq(#folk, 12)
	for _, f in ipairs(folk) do truthy(f.homeOid and State.Get(f.homeOid), "folk " .. f.oid .. " has a home") end
	for _, home in ipairs(ofType(State, "home")) do
		eq(home:ResidentCount(), 4)
		eq(home.workerCount, 1, "its housekeeper")
		local keeper = State.Get(next(home.workers))
		eq(keeper.homeOid, home.oid, "who lives there")
	end
end)

test("the other nine are at work: three at the bakehouse, two at the mill, two on the field, two at the yard", function()
	local w, State = town()
	eq(named(State, "bakehouse").workerCount, 3)
	eq(named(State, "mill").workerCount, 2)
	eq(ofType(State, "postfield")[1].workerCount, 2)
	eq(ofType(State, "yard")[1].workerCount, 2)
	local jobless = all(State, function(o) return o.type == "worker" and not o.workplaceOid end)
	eq(#jobless, 0, "nobody is left without a job")
	for _, f in ipairs(ofType(State, "worker")) do
		local place = State.Get(f.workplaceOid)
		truthy(place and place.workers[f.oid], "folk " .. f.oid .. " is on its workplace's list")
	end
end)

test("laid out: the field to the west, the mill by it, the cottages around the yard, turned different ways", function()
	local w, State = town()
	local yard = ofType(State, "yard")[1]
	local gate = ofType(State, "postfield")[1]
	local west = 0
	for _, p in ipairs(ofType(State, "fieldpost")) do
		truthy(p.xyz[1] <= gate.xyz[1], "no post is east of the gate")
		if p.xyz[1] < gate.xyz[1] then west = west + 1 end
	end
	eq(west, 2, "the field lies west of its gate")
	truthy(gate.xyz[1] < yard.xyz[1], "the gate is west of the yard")
	local mill = named(State, "mill")
	truthy(mill.xyz[1] < yard.xyz[1], "the mill is west of the yard too")
	truthy(mill.xyz[1] > gate.xyz[1], "the gate is on the side towards the mill")
	truthy(mill.xyz[1] - gate.xyz[1] < 200, "and near it")
	local facings, spots = {}, {}
	for _, home in ipairs(ofType(State, "home")) do
		facings[home.facing] = true
		spots[#spots + 1] = home.xyz
		truthy(math.abs(home.xyz[1] - mill.xyz[1]) > 30 or math.abs(home.xyz[3] - mill.xyz[3]) > 30, "not on the mill")
	end
	local n = 0
	for _ in pairs(facings) do n = n + 1 end
	truthy(n >= 2, "the cottages do not all face one way")
end)

test("no building stands on another", function()
	local w, State = town({ realMill = true })
	-- half sizes in elmos of the real footprints, as they are turned (Units/)
	local half = { cottage = { 48, 32 }, laithe_house = { 56, 32 }, bakehouse = { 40, 24 }, mill = { 64, 72 }, log_buildersyard = { 56, 56 }, field_gate = { 24, 24 } }
	local list = all(State, function(o) return half[o.defName] and o.unitID end)
	eq(#list, 7)
	for i, a in ipairs(list) do
		for j = i + 1, #list do
			local b = list[j]
			local ha, hb = half[a.defName], half[b.defName]
			local ax, az = ha[1 + a.facing % 2], ha[2 - a.facing % 2]
			local bx, bz = hb[1 + b.facing % 2], hb[2 - b.facing % 2]
			truthy(math.abs(a.xyz[1] - b.xyz[1]) >= ax + bx + 16 or math.abs(a.xyz[3] - b.xyz[3]) >= az + bz + 16,
				a.defName .. " and " .. b.defName .. " have room to walk between them")
		end
	end
end)

test("residents start clear of their cottage, however it is turned, and not stacked", function()
	local w, State = town()
	for _, home in ipairs(ofType(State, "home")) do
		local hx, hz = 48, 24
		if home.facing % 2 == 1 then hx, hz = hz, hx end
		local seen = {}
		for oid in pairs(home.residents) do
			local f = State.Get(oid)
			local x, z = f.xyz[1], f.xyz[3]
			truthy(math.abs(x - home.xyz[1]) >= hx + 16 or math.abs(z - home.xyz[3]) >= hz + 16,
				"folk " .. oid .. " is 16 elmos or more from the walls of the cottage turned " .. home.facing)
			truthy(not seen[x .. "," .. z], "not on the same spot as another")
			seen[x .. "," .. z] = true
		end
	end
end)

-- A hillside to the east of the yard (at 1000, 1000 on the test map), steeper than folk climb (17 degrees)
local function hill(fromX)
	return {
		groundNormal = function(x) if x >= fromX then return 0, 0.8, 0.6, 0 end return 0, 1, 0, 0 end, -- 37 degrees
		testMoveOrder = function(_, x) return x < fromX end,
	}
end

test("on level ground the cottages stand where the layout says", function()
	local w, State = town()
	local at = {}
	for _, home in ipairs(ofType(State, "home")) do at[#at + 1] = home.xyz[1] .. "," .. home.xyz[3] end
	table.sort(at)
	eq(table.concat(at, " "), "1296,1024 600,880 880,864", "(the yard is at 1000, 1000)")
	for _, line in ipairs(w.log) do truthy(not line:find("start: the cottage"), line) end
end)

test("a cottage meant for a hillside folk cannot climb goes to level ground, with its folk", function()
	local w, State = town(hill(1180))
	local homes = ofType(State, "home")
	eq(#homes, 3)
	local moved = false
	for _, home in ipairs(homes) do
		local hx = 48
		if home.facing % 2 == 1 then hx = 24 end
		truthy(home.xyz[1] + hx + 24 < 1180, "cottage " .. home.oid .. " and the ground round it are on the level side, at " .. home.xyz[1])
		for oid in pairs(home.residents) do
			local f = State.Get(oid)
			truthy(f.xyz[1] < 1180, "folk " .. oid .. " starts on level ground, at " .. f.xyz[1])
		end
		eq(home:ResidentCount(), 4)
		if home.facing == 3 then moved = true end
	end
	truthy(moved, "the cottage that was turned west is still there")
	local told = false
	for _, line in ipairs(w.log) do if line:find("start: the cottage meant for %(1290, 1020%)") then told = true end end
	truthy(told, "and the infolog says so")
	-- clear of one another and of the yard and bakehouse
	for i, a in ipairs(homes) do
		local fa = { a.xyz[1] - (a.facing % 2 == 1 and 24 or 48), a.xyz[1] + (a.facing % 2 == 1 and 24 or 48), a.xyz[3] - (a.facing % 2 == 1 and 48 or 24), a.xyz[3] + (a.facing % 2 == 1 and 48 or 24) }
		truthy(not (fa[1] < 1056 and fa[2] > 944 and fa[3] < 1056 and fa[4] > 944), "cottage " .. a.oid .. " is not on the yard")
		for j = i + 1, #homes do
			local b = homes[j]
			truthy(math.abs(a.xyz[1] - b.xyz[1]) >= 48 or math.abs(a.xyz[3] - b.xyz[3]) >= 48, "cottages " .. a.oid .. " and " .. b.oid .. " are apart")
		end
	end
end)

-- The mill (128 x 144) and the bakehouse are put where the ground under them is nearly flat, as the cottages are put where
-- it is level (31 Dec: the mill stood on a 10 degree hillside, and whatever the engine did to the ground there left banks of 28 to
-- 49 degrees all round it, so that folk could not get near).
local function footprintOf(w, o, half)
	local hx, hz = half[1], half[2]
	if o.facing % 2 == 1 then hx, hz = hz, hx end
	return { o.xyz[1] - hx, o.xyz[1] + hx, o.xyz[3] - hz, o.xyz[3] + hz }
end
local function heightRange(height, f)
	local low, high = math.huge, -math.huge
	for x = f[1], f[2], 8 do
		for z = f[3], f[4], 8 do
			local h = height(x, z)
			low, high = math.min(low, h), math.max(high, h)
		end
	end
	return high - low
end

test("a mill meant for a hillside of ground that is not flat goes to ground that is, and says so", function()
	-- a gentle slope (6 degrees: the folk's own limit is 17) west of x = 800, level to the east of it; the mill is meant for (686, 980)
	local function height(x) return x < 800 and (800 - x) * 0.1 or 0 end
	local w, State = town({ realMill = true, groundHeight = height })
	local mill = named(State, "mill")
	truthy(mill.xyz[1] ~= 686 or mill.xyz[3] ~= 980, "it is not where the layout says: " .. mill.xyz[1] .. ", " .. mill.xyz[3])
	truthy(heightRange(height, footprintOf(w, mill, { 64, 72 })) <= 6, "the ground under it is flat to within 6 elmos")
	local told = false
	for _, line in ipairs(w.log) do if line:find("start: the mill meant for %(686, 980%)") and line:find("elmos off", 1, true) then told = true end end
	truthy(told, "and the infolog says so")
		local gate = ofType(State, "postfield")[1]
	eq(gate.xyz[1], 568, "the field stays where it was meant to be (the yard is at 1000, 1000)")
	eq(w.Log("tried to AssignWorker"), 0)
	eq(named(State, "mill").workerCount, 2, "and it has its two workers")
end)

test("on level ground the mill and the bakehouse stand where the layout says, and the infolog checks the ground round them", function()
	local w, State = town({ realMill = true })
	local mill, bakehouse = named(State, "mill"), named(State, "bakehouse")
	eq(mill.xyz[1] .. "," .. mill.xyz[3], "688,984"); eq(bakehouse.xyz[1] .. "," .. bakehouse.xyz[3], "1048,856")
	local checks = {}
	for _, line in ipairs(w.log) do
		truthy(not line:find("start: the mill") and not line:find("start: the bakehouse"), line)
		if line:find("start check: mill", 1, true) or line:find("start check: bakehouse", 1, true) then checks[#checks + 1] = line end
	end
	eq(#checks, 2)
	for _, line in ipairs(checks) do truthy(not line:find("NOT walkable", 1, true), line) end
end)

-- The Moro River map's own ground round the start (tests/fixtures/moro_start_heights.lua, read from the .smf)
local function moroTown()
	local fx = dofile("tests/fixtures/moro_start_heights.lua")
	local function v(i, j) local row = fx.rows[j + 1]; return (row and row[i + 1] or 0) / 10 end
	local function height(x, z)
		local fi, fj = (x - fx.x0) / fx.step, (z - fx.z0) / fx.step
		local i, j = math.floor(fi), math.floor(fj)
		local a, b = fi - i, fj - j
		return v(i, j) * (1 - a) * (1 - b) + v(i + 1, j) * a * (1 - b) + v(i, j + 1) * (1 - a) * b + v(i + 1, j + 1) * a * b
	end
	local function normal(x, z)
		local dx, dz = (height(x + 8, z) - height(x - 8, z)) / 16, (height(x, z + 8) - height(x, z - 8)) / 16
		local len = math.sqrt(dx * dx + 1 + dz * dz)
		return -dx / len, 1 / len, -dz / len, 0
	end
	local w, State = town({ realMill = true, mapSize = 10240, startPos = { 9359, 1802 }, groundHeight = height, groundNormal = normal,
		testMoveOrder = function(_, x, y, z) local _, ny = normal(x, z); return ny >= math.cos(math.rad(17)) end })
	return w, State, height
end

test("on the Moro River map the mill is off its hillside, on flat ground south of where it was meant to be, with its field where it was", function()
	local w, State, height = moroTown()
	local mill = named(State, "mill")
	-- meant for (9045, 1782), where the ground under it falls 34 elmos
	truthy(mill.xyz[3] > 1900 and mill.xyz[3] < 2100, "south of the hillside, 100 to 300 elmos down the map: z " .. mill.xyz[3])
	truthy(math.abs(mill.xyz[1] - 9045) < 200, "and not far to either side: x " .. mill.xyz[1])
	truthy(heightRange(height, footprintOf(w, mill, { 64, 72 })) <= 6, "flat under it")
	local gate = ofType(State, "postfield")[1]
	eq(math.floor(gate.xyz[1]) .. "," .. math.floor(gate.xyz[3]), "8920,1800", "the field is where it was")
	-- the bakehouse and every cottage are on ground that is flat to within 6 elmos too (the cottages were not, by the old rule)
	truthy(heightRange(height, footprintOf(w, named(State, "bakehouse"), { 40, 24 })) <= 6, "the bakehouse")
	for _, home in ipairs(ofType(State, "home")) do
		-- (the farm is on a hillside, on ground that is made level for it)
		local now = function(x, z) return w.G.Spring.GetGroundHeight(x, z) end
		if home.defName == "laithe_house" then
			eq(home.xyz[1] .. "," .. home.xyz[3], "9016,1728", "between the field's gate and the bakehouse")
			truthy(heightRange(height, footprintOf(w, home, { 56, 32 })) > 15, "a hillside")
			truthy(heightRange(now, footprintOf(w, home, { 64, 40 })) < 0.01, "level")
			-- it goes over into the hill with no step in front of it: folk can climb 17 degrees, and go round what is steeper
			local function open(x, z)
				local dx, dz = (now(x + 8, z) - now(x - 8, z)) / 16, (now(x, z + 8) - now(x, z - 8)) / 16
				return math.sqrt(dx * dx + dz * dz) < math.tan(math.rad(17))
			end
			for _, to in ipairs({ { 9352, 1872 }, { 8928, 1824 } }) do -- the yard's side, and the field's gate
				local seen, queue = { ["9016 1784"] = true }, { { 9016, 1784 } }
				truthy(open(9016, 1784))
				for _, p in ipairs(queue) do
					for _, d in ipairs({ { 8, 0 }, { -8, 0 }, { 0, 8 }, { 0, -8 } }) do
						local x, z = p[1] + d[1], p[2] + d[2]
						if not seen[x .. " " .. z] and x > 8700 and x < 9500 and z > 1768 and z < 2200 and open(x, z) then
							seen[x .. " " .. z] = true; queue[#queue + 1] = { x, z }
						end
					end
				end
				truthy(seen[to[1] .. " " .. to[2]], "there is a way to " .. to[1] .. ", " .. to[2])
			end
			-- as it is after a load in a new game, where the ground is the map's again
			w.heights = {}; truthy(w.G.GG.SaveLoad.Restore(w.G.GG.SaveLoad.Capture()))
			truthy(heightRange(now, footprintOf(w, home, { 64, 40 })) < 0.01, "level again")
		end
		truthy(heightRange(now, footprintOf(w, home, { 48, 32 })) <= 6, "the home at " .. home.xyz[1] .. ", " .. home.xyz[3])
	end
	-- none on another
	local half = { cottage = { 48, 32 }, laithe_house = { 56, 32 }, bakehouse = { 40, 24 }, mill = { 64, 72 }, log_buildersyard = { 56, 56 } }
	local list = all(State, function(o) return half[o.defName] and o.unitID end)
	for i, a in ipairs(list) do
		local fa = footprintOf(w, a, half[a.defName])
		for j = i + 1, #list do
			local fb = footprintOf(w, list[j], half[list[j].defName])
			truthy(fa[2] + 16 <= fb[1] or fb[2] + 16 <= fa[1] or fa[4] + 16 <= fb[3] or fb[4] + 16 <= fa[3], a.defName .. " and " .. list[j].defName .. " are clear of each other")
		end
	end
	local told = false
	for _, line in ipairs(w.log) do if line:find("start: the mill meant for", 1, true) then told = true end end
	truthy(told, "the infolog says the mill moved")
end)

test("the infolog says, for each cottage, whether its folk can stand where they start", function()
	local w = town()
	local checks = 0
	for _, line in ipairs(w.log) do
		if line:find("start check: cottage", 1, true) or line:find("start check: laithe_house", 1, true) then
			checks = checks + 1
			truthy(line:find("walkable", 1, true) and not line:find("NOT walkable", 1, true), line)
		end
		truthy(not line:find("start check: failed", 1, true), line)
	end
	eq(checks, 3)
	local w2 = town(hill(1180)) -- (the hill is only steep, not unwalkable, to the stub: it still checks)
	local told = 0
	for _, line in ipairs(w2.log) do if line:find("start check: cottage", 1, true) or line:find("start check: laithe_house", 1, true) then told = told + 1 end end
	eq(told, 3)
end)

test("the field is formed (a rectangle, not a square), and nothing is owed to any building", function()
	local w, State = town()
	local gate = ofType(State, "postfield")[1]
	truthy(gate.formed, "formed"); eq(#gate.outline, 4 + 1, "gate and three posts")
	-- the first two points are the two ends of the gate; the rest are the posts
	local xs, zs = { [gate.xyz[1]] = true }, { [gate.xyz[3]] = true }
	for i = 3, #gate.outline do
		local p = gate.outline[i]
		xs[p.x or p[1]] = true; zs[p.z or p[2]] = true
	end
	local nx, nz = 0, 0
	for _ in pairs(xs) do nx = nx + 1 end
	for _ in pairs(zs) do nz = nz + 1 end
	eq(nx, 2, "two columns"); eq(nz, 2, "two rows")
	local width = math.abs((gate.outline[3].x or gate.outline[3][1]) - gate.xyz[1])
	truthy(width > 300, "a real field, 320 wide")
	State.ForEach(function(o) if o.unitID then eq(o.costs, nil, o.defName .. " is not a site") end end)
	eq(ofType(State, "yard")[1].resources.stone, 100); eq(ofType(State, "yard")[1].resources.bricks or 0, 0); eq(ofType(State, "yard")[1].resources.timber, 100)
end)

test("the field's crop is growing already: it is cut without being sown first", function()
	local w = H.New({ start = "town", residents = 4, fuel = true, asInGame = true }); w.Start()
	local field
	w.G.GG.State.ForEach(function(o) if o.type == "postfield" then field = o end end)
	eq(field.state, 2, "growing"); eq(field.growth, 20)
	local length = 0
	for _, furrow in ipairs(field.furrows) do length = length + furrow.length end
	eq(field.yield, length / 16, "a whole crop")
	local seen = {}
	w.StepUntil(function() seen[field.state] = true; return field:Stock("wheat") > 0 end, 2500, "wheat in store")
	assert(seen[3] and not seen[0] and not seen[1], "straight to the harvest")
	w.StepUntil(function() return field.state == 0 end, 60000, "all cut")
	eq(field.yield, 0)
	w.StepUntil(function() return field.state == 1 end, 3000, "and sown again, as ever")
end)

test("the town runs: nobody is reassigned, no errors, everyone gets somewhere", function()
	local w, State = town({ capacity = 2 })
	local before = {}
	for _, f in ipairs(ofType(State, "worker")) do before[f.oid] = f.workplaceOid end
	w.Step(2000)
	for _, f in ipairs(ofType(State, "worker")) do eq(f.workplaceOid, before[f.oid], "folk " .. f.oid .. " keeps its job") end
	eq(w.Log("tried to AssignWorker"), 0)
	truthy(ofType(State, "postfield")[1].state ~= nil)
end)

test("the bread chain runs from the start: the bakehouse bakes, the cottages get bread, nobody goes hungry (stub engine: hypothesis for the real one)", function()
	local w, State = town({ capacity = 2, bakehouseFirewood = 40, realMill = true }) -- (the real one holds 20, a bundle for five batches)
	local bakehouse = named(State, "bakehouse")
	truthy(bakehouse.workerCount > 0, "workers in the bakehouse")
	-- three meals (eatTicks 250 ticks of 10 frames)
	w.StepUntil(function() return ofType(State, "home")[1].breadEaten >= 4 end, 9000, "a first meal")
	w.Step(7500)
	local homes = ofType(State, "home")
	for _, home in ipairs(homes) do
		truthy(home.breadEaten >= 4 * 3, "cottage " .. home.oid .. " has eaten at least three full meals: " .. home.breadEaten)
	end
	for _, f in ipairs(ofType(State, "worker")) do eq(f.hunger, 0, "folk " .. f.oid .. " is not hungry") end
	truthy(bakehouse:Stock("bread") + homes[1]:Stock("bread") + homes[2]:Stock("bread") + homes[3]:Stock("bread") > 0, "and there is bread about")
end)

test("a town can be saved and loaded", function()
	local w, State = town()
	w.Step(300)
	local text = w.G.GG.SaveLoad.Capture()
	truthy(w.G.GG.SaveLoad.Restore(text))
	eq(#ofType(State, "worker"), 12); eq(#ofType(State, "home"), 3)
	eq(named(State, "mill").workerCount, 2)
	w.Step(300)
end)

test("wherever the start position is, every building is on the build grid", function()
	for _, start in ipairs({ { 1000, 1000 }, { 1003.7, 1012.2 }, { 1015.9, 991.1 } }) do
		local w, State = town({ startPos = start })
		local n = 0
		State.ForEach(function(o)
			if o.type == "worker" or not o.unitID then return end
			n = n + 1
			local ud = w.G.UnitDefNames[o.defName]
			local x, _, z = w.G.Spring.Pos2BuildPos(ud.id, o.xyz[1], 0, o.xyz[3], o.facing)
			eq(o.xyz[1], x, o.defName .. " x"); eq(o.xyz[3], z, o.defName .. " z")
		end)
		eq(n, 10, "yard, three cottages, bakehouse, mill, gate and three posts")
		-- the field is still a true rectangle
		local gate = ofType(State, "postfield")[1]
		local on = 0
		for _, p in ipairs(ofType(State, "fieldpost")) do
			if p.xyz[1] == gate.xyz[1] or p.xyz[3] == gate.xyz[3] then on = on + 1 end
		end
		eq(on, 2, "two posts in line with the gate"); truthy(gate.formed, "formed")
	end
end)

test("the bare yard start is still there for tests", function()
	local w = H.New({}); w.Start()
	local State = w.G.GG.State
	eq(#ofType(State, "worker"), 10); eq(#ofType(State, "home"), 0)
end)

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
