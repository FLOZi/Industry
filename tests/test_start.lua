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

test("the town: three cottages, a bakehouse, a mill, a field and the yard", function()
	local w, State = town()
	eq(#ofType(State, "home"), 3)
	for _, home in ipairs(ofType(State, "home")) do
		truthy(home.finished); eq(home.defName, "cottage"); eq(home.residentCount, 4)
	end
	eq(#ofType(State, "yard"), 1); eq(#all(State, function(o) return o.defName == "mill" end), 1)
	local bakehouse = named(State, "bakehouse")
	truthy(bakehouse and bakehouse.finished and not bakehouse.yearBuilt, "a bakehouse, from before the game began")
	eq(bakehouse.workerCount, 0, "with nobody in it yet")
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

test("the other nine are at work: two at the mill, four on the field, three at the yard", function()
	local w, State = town()
	eq(named(State, "mill").workerCount, 2)
	eq(ofType(State, "postfield")[1].workerCount, 4)
	eq(ofType(State, "yard")[1].workerCount, 3)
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
	local w, State = town()
	-- half sizes in elmos of the real footprints, as they are turned (Units/)
	local half = { cottage = { 48, 24 }, bakehouse = { 40, 24 }, mill = { 64, 72 }, log_buildersyard = { 56, 56 }, field_gate = { 24, 24 } }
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
	eq(table.concat(at, " "), "1288,1024 880,856 944,1304", "(the yard is at 1000, 1000)")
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

test("the infolog says, for each cottage, whether its folk can stand where they start", function()
	local w = town()
	local checks = 0
	for _, line in ipairs(w.log) do
		if line:find("start check: cottage", 1, true) then
			checks = checks + 1
			truthy(line:find("walkable", 1, true) and not line:find("NOT walkable", 1, true), line)
		end
		truthy(not line:find("start check: failed", 1, true), line)
	end
	eq(checks, 3)
	local w2 = town(hill(1180)) -- (the hill is only steep, not unwalkable, to the stub: it still checks)
	local told = 0
	for _, line in ipairs(w2.log) do if line:find("start check: cottage", 1, true) then told = told + 1 end end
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
	eq(ofType(State, "yard")[1].resources.bricks, 100); eq(ofType(State, "yard")[1].resources.timber, 100)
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
