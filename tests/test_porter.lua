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
	truthy(yard:Stock("bricks") < 108, "and no more than a full cart over"); eq(yard:Stock("timber"), 101) -- (by twos)
	eq(warehouse:Stock("bricks") + yard:Stock("bricks"), 187); eq(warehouse:Stock("timber"), 84)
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

-- a cottage with its two residents; the housekeeper is the one with a workplace
local function cottage(w, State, x, z)
	local home = w.G.GG.ObjectFactory["home"]:Begin("cottage", x, 0, z, 0, true)
	home:MoveIn()
	local keeper
	for oid in pairs(home.residents) do if State.Get(oid).workplaceOid == home.oid then keeper = State.Get(oid) end end
	return home, keeper
end
local function helpTasks(State, yard)
	local n = 0
	State.ForEach(function(o) if o.type == "task" and o.helpsYardOid == yard.oid and not o.finished then n = n + 1 end end)
	return n
end

test("temporary porters: a housekeeper is a porter of the home's food only, never borrowed by the yard", function()
	local w, State, yard = started(2, 0, 0)
	local home, keeper = cottage(w, State, 1600, 1100)
	w.Step(30)
	for _ = 1, 100 do
		w.Step(10)
		local t = State.Get(keeper.taskOid)
		truthy(not t or not t.helpsYardOid, "the housekeeper was borrowed for the yard")
	end
	eq(keeper.workplaceOid, home.oid, "and is still the housekeeper")
end)

test("temporary porters: never the porter, never one with a job in hand, one errand a goods", function()
	local w, State, yard = started(3, 0, 0)
	cottage(w, State, 1600, 1100); cottage(w, State, 1700, 1200); cottage(w, State, 1800, 1300)
	w.Step(30)
	local peak = 0
	for _ = 1, 200 do
		w.Step(10)
		peak = math.max(peak, helpTasks(State, yard))
		local t = State.Get(State.Get(yard.porterOid).taskOid)
		truthy(not t or not t.helpsYardOid, "the porter's own errands are not helper errands")
	end
	truthy(peak >= 1 and peak <= 2, "helper errands at once: " .. peak)
end)

test("temporary porters: a worker on an errand is not taken by the labour pool's rebalancing", function()
	local w, State, yard = started(1, 0, 0) -- his one man hauls; nobody else of the yard's is free
	local mill = w.G.GG.ObjectFactory["producer"]:Begin("mill", 1300, 0, 1300, 0, true)
	mill:SetPriority(1) -- matters less than the yard (3): its idle man may be borrowed
	local man = State.classes.worker:Begin(1310, 0, 1310)
	mill:AssignWorker(man)
	local rival = w.G.GG.ObjectFactory["producer"]:Begin("mill", 1500, 0, 1500, 0, true)
	rival:SetPriority(5)
	w.StepUntil(function() return man.taskOid ~= nil end, 4000, "the mill's man is borrowed")
	truthy(State.Get(man.taskOid).helpsYardOid == yard.oid)
	for _ = 1, 10 do w.G.GG.Labour.Employ(); w.Step(5) end
	eq(man.workplaceOid, mill.oid, "not drawn off to the rival while on the errand")
	w.StepUntil(function() return man.taskOid == nil end, 8000, "errand over")
end)

test("temporary porters: saved and loaded in the middle of an errand, they finish it and go home", function()
	local w, State, yard = started(1, 0, 0)
	local mill = w.G.GG.ObjectFactory["producer"]:Begin("mill", 1300, 0, 1300, 0, true)
	mill:SetPriority(1)
	local man = State.classes.worker:Begin(1310, 0, 1310)
	mill:AssignWorker(man)
	w.StepUntil(function() return man.taskOid ~= nil end, 4000, "borrowed")
	local oid = man.oid
	truthy(w.G.GG.SaveLoad.Restore(w.G.GG.SaveLoad.Capture()))
	man = State.Get(oid)
	w.StepUntil(function() return man.taskOid == nil and man.idle end, 8000, "errand finished after the load")
	eq(man.workplaceOid, mill.oid)
	truthy(State.Get(man.workplaceOid).idleWorkers[oid], "idle at the mill")
end)

test("housekeeping: with the housekeeper out, a jobless resident fetches the home's bread, then is jobless again", function()
	local w, State, yard = started(1, 0, 0)
	local home, keeper = cottage(w, State, 1600, 1100)
	local store = State.classes.warehouse:Begin("warehouse", 1400, 0, 1400, 0, true)
	store.resources.bread = 5
	local jobless = State.classes.worker:Begin(1600, 0, 1130)
	home:AddResident(jobless) -- the housekeeper's place is taken: no work
	truthy(not jobless.workplaceOid, "jobless")
	keeper:SetIdle(false) -- the housekeeper is out
	home.eatTicks = 100000 -- no one eats it meanwhile
	local errand, keeperWorked
	for _ = 1, 600 do
		w.Step(5)
		for oid in pairs(home.residents) do
			local r = State.Get(oid)
			if r.taskOid and not r.workplaceOid then errand = true end
		end
		if keeper.taskOid then keeperWorked = true end
		if home:Stock("bread") >= 5 then break end
	end
	truthy(errand, "the jobless resident took the errand")
	truthy(not keeperWorked, "the housekeeper was out")
	eq(jobless.workplaceOid, nil, "and stays jobless")
	truthy(home:Stock("bread") >= 1, "the bread came home")
end)

print(("porter: %d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
