-- The yard's porter, who keeps it in bricks and timber.
-- From the repo root:  texlua tests/test_porter.lua
local H = dofile("tests/harness.lua")
local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function truthy(v, msg) if not v then error(msg or "expected truthy", 2) end end

-- the yard with `folk` of its ten workers, `bricks` and `timber` in it, and a warehouse with more
local function started(folk, bricks, timber, inWarehouse)
	local w = H.New({ capacity = 1 }); w.Start()
	local State = w.G.GG.State
	local yard
	State.ForEach(function(o) if o.type == "yard" then yard = o end end)
	local oids = {}
	for oid in pairs(yard.workers) do oids[#oids + 1] = oid end
	table.sort(oids)
	for i = folk + 1, #oids do w.G.Spring.DestroyUnit(State.Get(oids[i]).unitID) end
	yard.resources.bricks, yard.resources.timber = bricks, timber
	local warehouse = State.classes.warehouse:Begin("warehouse", 1400, 0, 1000, 0, true)
	warehouse.resources.bricks, warehouse.resources.timber = inWarehouse or 90, inWarehouse or 90
	return w, State, yard, warehouse
end
local function site(w, yard, name, x, z)
	local ud = w.G.UnitDefNames[name]
	w.G.Spring.GiveOrderToUnit(yard.unitID, -ud.id, { x, 0, z, 0 }, {})
	local found
	w.G.GG.State.ForEach(function(o) if o.defName == name and o.yardOid == yard.oid then found = o end end)
	return found
end

test("one of them is the porter, and stays it", function()
	local w, State, yard = started(4, 100, 100)
	w.Step(30)
	local porter = yard.porterOid
	truthy(porter and yard.workers[porter])
	w.Step(600); eq(yard.porterOid, porter)
	local text = table.concat(yard:InfoLines(), "\n")
	truthy(text:find(State.Get(porter).name .. " - porter", 1, true), text)
	local _, n = text:gsub("porter", ""); eq(n, 1)
end)

test("he fetches what is short, up to what the yard keeps", function()
	local w, State, yard, warehouse = started(4, 97, 95)
	w.StepUntil(function() return yard:Stock("bricks") >= 100 and yard:Stock("timber") >= 100 end, 20000, "stocked")
	w.Step(2000)
	eq(yard:Stock("bricks"), 100, "and no more"); eq(yard:Stock("timber"), 100)
	eq(warehouse:Stock("bricks"), 87); eq(warehouse:Stock("timber"), 85)
	for oid in pairs(yard.workers) do truthy(yard.idleWorkers[oid], "all done") end
end)

test("the shortest first", function()
	local w, State, yard = started(4, 50, 10)
	w.StepUntil(function() return yard:Stock("timber") >= 15 end, 20000, "timber")
	eq(yard:Stock("bricks"), 50)
end)

test("nowhere to get them: he waits, and nothing is wrong", function()
	local w, State, yard = started(4, 0, 0, 0)
	w.Step(1000)
	truthy(yard.idleWorkers[yard.porterOid])
end)

test("he does not build, and the others do", function()
	local w, State, yard = started(3, 100, 100)
	w.Step(30)
	local porter = yard.porterOid
	local a = site(w, yard, "test", 1300, 1300)
	local b = site(w, yard, "test", 900, 900)
	for _ = 1, 100 do
		w.Step(20)
		local task = State.Get(State.Get(porter).taskOid)
		truthy(not task or task.name == "supply", "the porter is on " .. tostring(task and task.name))
	end
	w.StepUntil(function() return a.finished and b.finished end, 20000, "built")
end)

test("a site that the yard has not enough for is still finished", function()
	-- without a porter, everyone would stand at the site waiting for bricks
	local w, State, yard = started(3, 2, 0)
	w.Step(30)
	local a = site(w, yard, "test", 1300, 1300)
	w.StepUntil(function() return a.finished end, 60000, "built")
end)

test("a site's needs count, on top of what is kept", function()
	local w, State, yard = started(3, 100, 100)
	eq(yard:Wanted("bricks"), 100)
	local a = site(w, yard, "bigtest", 1300, 1300)
	eq(yard:Wanted("bricks"), 125); eq(yard:Wanted("timber"), 100)
	eq(yard:Wanted("wheat"), 0)
end)

test("with only one worker there is no porter: he builds, and fetches when there is nothing to build", function()
	local w, State, yard = started(1, 98, 100)
	w.Step(30); eq(yard.porterOid, nil)
	w.StepUntil(function() return yard:Stock("bricks") >= 100 end, 20000, "fetched")
	local a = site(w, yard, "test", 1300, 1300)
	w.StepUntil(function() return a.finished end, 60000, "built")
end)

test("if he dies someone else takes over", function()
	local w, State, yard = started(3, 90, 100)
	w.Step(100)
	local porter = yard.porterOid
	w.G.Spring.DestroyUnit(State.Get(porter).unitID)
	w.Step(60)
	truthy(yard.porterOid and yard.porterOid ~= porter and yard.workers[yard.porterOid])
	w.StepUntil(function() return yard:Stock("bricks") >= 100 end, 30000, "still stocked")
	eq(yard:Incoming("bricks"), 0)
end)

test("saved and loaded in the middle of a trip", function()
	local w, State, yard = started(3, 90, 100)
	w.Step(100)
	local porter = yard.porterOid
	truthy(w.G.GG.SaveLoad.Restore(w.G.GG.SaveLoad.Capture()))
	State.ForEach(function(o) if o.type == "yard" then yard = o end end)
	w.Step(30); eq(yard.porterOid, porter)
	w.StepUntil(function() return yard:Stock("bricks") >= 100 end, 30000, "stocked")
end)

print(("porter: %d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
