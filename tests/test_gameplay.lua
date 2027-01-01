-- Runs the real gadgets against the stub engine in tests/harness.lua.
-- From the repo root:  texlua tests/test_gameplay.lua
local H = dofile("tests/harness.lua")

local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function truthy(v, msg) if not v then error(msg or "expected truthy", 2) end end

local function countType(State, typeName)
	local n = 0
	State.ForEach(function(o) if o.type == typeName then n = n + 1 end end)
	return n
end

-- A started game: one yard and its ten workers
local function started(opts)
	local w = H.New(opts)
	-- These tests count the trips, with a brick as heavy as a plank. (It is a quarter of that now: see "four bricks to a hod")
	if not (opts and opts.realBricks) then w.G.GG.Goods.defs.bricks.weight = 5 end
	w.Start()
	local State = w.G.GG.State
	State.classes.building.maxBuilders = 2 -- these tests follow two builders; test_yardcrew.lua has the real cap
	local yard
	State.ForEach(function(o) if o.type == "yard" then yard = o end end)
	return w, State, yard
end

-- Orders the yard to place a site; returns the new site object
local function placeSite(w, State, yard, defName, x, z)
	local before = {}
	State.ForEach(function(o) before[o.oid] = true end)
	w.G.Spring.GiveOrderToUnit(yard.unitID, -w.def[defName].id, { x, 0, z, 0 }, {}) -- (false: the engine is not left with it)
	local site
	State.ForEach(function(o) if not before[o.oid] and o.type == "building" then site = o end end)
	return assert(site, "yard refused the site")
end

test("game start: yard, ten workers, correct types", function()
	local w, State, yard = started()
	eq(countType(State, "worker"), 10)
	eq(countType(State, "yard"), 1)
	eq(yard.workerCount, 10)
	State.ForEach(function(o)
		if o.type == "worker" then
			eq(o.workplaceOid, yard.oid)
			truthy(o.unitID and State.GetByUnit(o.unitID) == o, "worker bound to its unit")
		end
	end)
	truthy(yard.type ~= "worker")
end)

test("a site is built from placement to completion", function()
	local w, State, yard = started()
	local site = placeSite(w, State, yard, "test", 1200, 1200)
	truthy(site, "site created")
	eq(site.yardOid, yard.oid)
	eq(#yard.sites, 1)
	eq(yard.sites[1].item, site.oid)
	truthy(site.costsTaskOid and State.Get(site.costsTaskOid), "costs task exists")
	truthy(site.buildTaskOid and State.Get(site.buildTaskOid), "build task exists")

	w.StepUntil(function() return site.finished end, 4000, "site finished")
	truthy(site.readyToBuild)
	eq(site.costs.bricks, 0)
	eq(#yard.sites, 0, "finished site left the yard queue")
	eq(countType(State, "task"), 0, "tasks cleaned up")
	eq(site.costsTaskOid, nil); eq(site.buildTaskOid, nil)
	State.ForEach(function(o)
		if o.type == "worker" then
			truthy(o.idle, "worker " .. o.oid .. " idle") ; eq(o.taskOid, nil)
		end
	end)

	-- the engine reports the site finished: no folk come with it, newcomers fill its vacancies
	w.callAll("UnitFinished", site.unitID, site.defName and w.def[site.defName].id, 0)
	eq(site.workerCount, 0)
end)

test("a site that needs more than one material gets all of them", function()
	local w, State, yard = started({ capacity = 4 })
	local site = placeSite(w, State, yard, "mixedtest", 1200, 1200)
	w.StepUntil(function() return site.finished end, 6000, "mixed site finished")
	eq(site.costs.bricks, 0); eq(site.costs.timber, 0)
	eq(yard.resources.bricks, 100 - 6, "exactly the bricks it needed left the yard")
	eq(yard.resources.timber, 100 - 5, "and exactly the timber (no over-delivery)")
end)

-- Folk carry one brick per trip, so a site costing 10 takes ten round trips. The yard is
-- 7x7 squares: its centre is unreachable, so arriving has to be judged from its edge.
test("building with the real carry capacity: ten round trips to a big yard", function()
	local w, State, yard = started({ capacity = 1 })
	local site = placeSite(w, State, yard, "test", 1200, 1200)
	w.StepUntil(function() return site.finished end, 6000, "site finished")
	w.Step(600) -- the builders walk home
	eq(yard.resources.bricks, 90)
	eq(countType(State, "task"), 0)
	for _, u in pairs(w.units) do
		if u.def.name:find("^folk_") then eq(u.order, nil, "worker unit " .. u.id .. " has no order left") end
	end
	State.ForEach(function(o) if o.type == "worker" then truthy(o.idle, "worker " .. o.oid .. " idle") end end)
end)

test("two sites at once", function()
	local w, State, yard = started()
	local a = placeSite(w, State, yard, "test", 1200, 1200)
	local b = placeSite(w, State, yard, "bigtest", 800, 1200)
	w.StepUntil(function() return a.finished and b.finished end, 8000, "both sites finished")
	eq(#yard.sites, 0)
	eq(countType(State, "task"), 0)
end)

test("more sites than workers: every site is built in the end", function()
	local w, State, yard = started({ capacity = 1 })
	local sites = {}
	for i = 1, 8 do sites[i] = placeSite(w, State, yard, "test", 700 + i * 60, 1200) end
	w.StepUntil(function()
		for _, site in ipairs(sites) do if not site.finished then return false end end
		return true
	end, 20000, "all eight sites finished")
	w.Step(600)
	eq(#yard.sites, 0)
	eq(countType(State, "task"), 0)
	eq(yard.resources.bricks, 20, "ten bricks each, none lost or invented")
	State.ForEach(function(o) if o.type == "worker" then truthy(o.idle, "worker " .. o.oid .. " idle") end end)
end)

test("loads are only picked up at the yard", function()
	local w, State, yard = started({ capacity = 1 })
	for i = 1, 8 do placeSite(w, State, yard, "test", 700 + i * 60, 1300) end
	local carried = {}
	for _ = 1, 8000 do
		w.Step(1)
		State.ForEach(function(o)
			if o.type == "worker" then
				local has = o:Stock("bricks") > 0
				if has and not carried[o.oid] then
					local x, _, z = w.G.Spring.GetUnitPosition(o.unitID)
					truthy(math.max(math.abs(x - 1000), math.abs(z - 1000)) < 90, "picked up at " .. x .. "," .. z)
				end
				carried[o.oid] = has
			end
		end)
	end
end)

test("save and restore mid-construction, then carry on", function()
	local w, State, yard = started()
	local a = placeSite(w, State, yard, "test", 1200, 1200)
	w.Step(50) -- partway: tasks exist, workers walking
	truthy(countType(State, "task") > 0)

	local before = State.Serialize()
	local unitOf = {}
	State.ForEach(function(o) unitOf[o.oid] = o.unitID end)

	local ok, err = State.Deserialize(before)
	truthy(ok, err)
	eq(State.Serialize(), before, "restore is lossless")
	State.ForEach(function(o) eq(o.unitID, nil, "unit IDs are not saved") end)
	-- (the real game would respawn units here; the stub's are still alive, so rebind)
	State.ForEach(function(o) if unitOf[o.oid] then State.Bind(o, unitOf[o.oid]) end end)

	-- the restored objects, classes and tasks still work
	local a2 = State.Get(a.oid)
	truthy(a2 and a2 ~= a)
	yard = State.Get(yard.oid)
	local b = placeSite(w, State, yard, "test", 900, 900)
	truthy(b.oid > a.oid, "oids keep counting up after a restore")
	w.StepUntil(function() return a2.finished and b.finished end, 8000, "sites finished after restore")
	eq(countType(State, "task"), 0)
end)

-- The engine reuses unit IDs. With oids, a stale reference resolves to nothing instead
-- of to whatever now holds the ID; what needs checking is that the fallout is tidied up.
test("a site destroyed mid-delivery (its unit ID then reused) is cleaned up, nothing leaks to the new owner of the ID", function()
	local w, State, yard = started()
	local S = w.G.Spring
	local site = placeSite(w, State, yard, "test", 1400, 1400)
	-- run until a worker has picked up bricks and is on its way
	w.StepUntil(function()
		local on
		State.ForEach(function(o) if o.type == "worker" and o.taskOid then on = on or o end end)
		return on and w.frame > 30
	end, 500, "a worker on the delivery")

	local deadUnit, deadOid = site.unitID, site.oid
	S.DestroyUnit(deadUnit) -- site demolished mid-delivery
	eq(State.Get(deadOid), nil, "the site's object is gone")
	eq(State.UnitOf(deadOid), nil)

	-- the engine hands the same unit ID to something unrelated
	local imposterUnit = S.CreateUnit("bigtest", 1400, 0, 1400, 0, 0, true)
	eq(imposterUnit, deadUnit, "test setup: unit ID was reused")
	local imposter = w.G.GG.ObjectFactory["building"]:Begin("bigtest", 1400, 0, 1400, 0) -- a site, so it is owed its costs
	truthy(imposter)
	local costsBefore = imposter.costs.bricks

	w.Step(600)
	eq(imposter.resources.bricks, nil, "nothing was delivered to the imposter")
	eq(imposter.costs.bricks, costsBefore, "imposter's costs untouched")
	eq(countType(State, "task"), 0, "dead site's tasks were cleaned up")
	State.ForEach(function(o)
		if o.type == "worker" then truthy(o.idle, "worker " .. o.oid .. " idle again") end
	end)
	eq(#yard.sites, 0)
	eq(yard.resources.bricks, 100, "the load picked up for the demolished site went back to the yard")
	State.ForEach(function(o)
		if o.type == "worker" then eq(o.resources.bricks or 0, 0, "worker " .. o.oid .. " carries nothing") end
	end)
end)

test("finishing a build sends each builder home once", function()
	local w, State, yard = started()
	local site = placeSite(w, State, yard, "test", 1200, 1200)
	w.StepUntil(function() return site.finished end, 4000, "site finished")
	local returns = 0
	local give = w.G.Spring.GiveOrderToUnit
	w.G.Spring.GiveOrderToUnit = function(id, cmd, ...)
		if w.G.GG.CustomCommands.names[cmd] == "CMD_RETURN" then returns = returns + 1 end
		return give(id, cmd, ...)
	end
	w.Step(300)
	eq(returns, 2, "one RETURN for each of the two builders")
	for _, u in pairs(w.units) do
		if u.def.name:find("^folk_") then eq(u.order, nil, "worker unit " .. u.id .. " has no order left") end
	end
end)

test("a site destroyed mid-build: builders go home and are free again", function()
	local w, State, yard = started()
	local site = placeSite(w, State, yard, "test", 1200, 1200)
	w.StepUntil(function() return site.readyToBuild and site.buildLeft < site.buildTime end, 4000, "building under way")
	local function hammers()
		local n = 0
		State.ForEach(function(o) if o.type == "worker" and o._tool == "hammer" and o._working then n = n + 1 end end)
		return n
	end
	truthy(hammers() > 0, "whoever builds has a hammer")
	w.G.Spring.DestroyUnit(site.unitID)
	w.Step(400)
	eq(hammers(), 0, "and puts it away")
	eq(countType(State, "task"), 0)
	State.ForEach(function(o)
		if o.type == "worker" then truthy(o.idle, "worker " .. o.oid .. " idle") end
	end)
	for _, u in pairs(w.units) do
		if u.def.name:find("^folk_") then eq(u.order, nil, "worker unit " .. u.id .. " has no order left") end
	end
end)

test("a refused step is retried: a worker waits for stock, then delivers", function()
	local w, State, yard = started()
	yard.resources.bricks = 0 -- nothing to carry yet
	local site = placeSite(w, State, yard, "test", 1200, 1200)
	w.Step(200)
	truthy(not site.readyToBuild, "nothing could be delivered")
	eq(site.needs.bricks, 10, "nothing reserved while refused")
	truthy(State.Get(site.costsTaskOid), "the task is still waiting")
	local waiting = 0
	State.ForEach(function(o) if o.type == "worker" and o.taskOid then waiting = waiting + 1 end end)
	eq(waiting, 2, "both workers still on the task")

	yard.resources.bricks = 100 -- stock arrives
	w.StepUntil(function() return site.finished end, 4000, "site finished once stocked")
	eq(countType(State, "task"), 0)
end)

-- We cannot be sure Spring.GiveOrderToUnit reports an AllowCommand refusal. These run
-- against a harness whose GiveOrderToUnit always says true, as the pessimistic engine would.
test("lenient engine: a refused step is still retried", function()
	local w, State, yard = started({ lenient = true })
	yard.resources.bricks = 0
	local site = placeSite(w, State, yard, "test", 1200, 1200)
	w.Step(200)
	truthy(not site.readyToBuild, "nothing could be delivered")
	eq(site.needs.bricks, 10, "nothing reserved while refused")
	yard.resources.bricks = 100
	w.StepUntil(function() return site.finished end, 4000, "site finished once stocked")
	eq(countType(State, "task"), 0)
end)

test("lenient engine: a one-off errand that keeps being refused is dropped and its worker freed", function()
	local w, State, yard = started({ lenient = true, capacity = 2 })
	local farm = w.G.GG.ObjectFactory["field"]:Begin("field_4", 1300, 0, 1300, 0, true)
	farm.resources.wheat = 16
	farm.Tick = function() end
	local mill = w.G.GG.ObjectFactory["producer"]:Begin("mill", 1500, 0, 1000, 0, true)
	local wk = w.G.GG.ObjectFactory["worker"]:Begin(1520, 0, 1020)
	mill:AssignWorker(wk)
	w.Step(35) -- the supply task is created at the first tick; its order is issued 10 frames later
	truthy(wk.taskOid, "on an errand")
	farm.resources.wheat = 0 -- the wheat is gone before the order can be given
	w.StepUntil(function() return wk.taskOid == nil end, 600, "errand dropped")
	truthy(wk.idle, "worker free again")
	eq(countType(State, "task"), 0)
	eq(mill:Incoming("wheat"), 0)
end)

test("lenient engine: the production chain still runs", function()
	local w, State, yard = started({ lenient = true, capacity = 2 })
	local farm = w.G.GG.ObjectFactory["field"]:Begin("field_4", 1300, 0, 1300, 0, true)
	farm.resources.wheat = 16
	farm.Tick = function() end
	local mill = w.G.GG.ObjectFactory["producer"]:Begin("mill", 1500, 0, 1000, 0, true)
	for _ = 1, 2 do mill:AssignWorker(w.G.GG.ObjectFactory["worker"]:Begin(1520, 0, 1020)) end
	w.StepUntil(function() return mill:Stock("flour") >= 3 end, 6000, "flour")
end)

test("no order is given to a worker whose task has already finished", function()
	local w, State, yard = started()
	local site = placeSite(w, State, yard, "test", 1200, 1200)
	w.StepUntil(function() return site.finished end, 4000, "site finished")
	local stray = 0
	local give = w.G.Spring.GiveOrderToUnit
	w.G.Spring.GiveOrderToUnit = function(id, cmd, ...)
		-- the builders' trip home is expected; a task step (deliver, build) is not
		if w.G.GG.CustomCommands.names[cmd] ~= "CMD_RETURN" then stray = stray + 1 end
		return give(id, cmd, ...)
	end
	w.Step(300) -- any leftover delayed steps would fire here
	eq(stray, 0, "no stray task steps")
end)

test("a rejected delivery leaves no trace: the worker can deliver elsewhere", function()
	local w, State, yard = started()
	local S = w.G.Spring
	local CMD_DELIVER = w.G.GG.CustomCommands.GetCmdID("CMD_DELIVER")
	-- build sites directly (no tasks), so only the orders below drive the workers
	local a = w.G.GG.ObjectFactory["building"]:Begin("test", 1200, 0, 1200, 0, false)
	local b = w.G.GG.ObjectFactory["building"]:Begin("test", 900, 0, 1200, 0, false)
	local first, second
	State.ForEach(function(o)
		if o.type == "worker" then
			if not first then first = o elseif not second then second = o end
		end
	end)
	truthy(S.GiveOrderToUnit(first.unitID, CMD_DELIVER, { a.unitID }, {}), "first delivery accepted")
	eq(a.needs.bricks, 0, "site's needs fully reserved")
	eq(S.GiveOrderToUnit(second.unitID, CMD_DELIVER, { a.unitID }, {}), false, "second is turned away: site is full")
	truthy(S.GiveOrderToUnit(second.unitID, CMD_DELIVER, { b.unitID }, {}), "...and can still deliver to another site")
end)

test("resources are conserved: transfers never create any", function()
	local w, State, yard = started()
	local S = w.G.Spring
	local CMD_DELIVER = w.G.GG.CustomCommands.GetCmdID("CMD_DELIVER")
	eq(yard.resources.bricks, 100)
	local site = placeSite(w, State, yard, "test", 1200, 1200)
	w.StepUntil(function() return site.finished end, 4000, "site finished")
	eq(yard.resources.bricks, 90, "the 10 bricks the site cost came out of the yard")
	eq(site.costs.bricks, 0)
	eq(site.resources.bricks, nil, "and were consumed, not duplicated")

	-- a base that has none refuses the order, and nothing is reserved
	yard.resources.bricks = 0
	local other = w.G.GG.ObjectFactory["building"]:Begin("test", 900, 0, 1200, 0, false)
	local worker
	State.ForEach(function(o) if o.type == "worker" then worker = o end end) -- the last: never used above
	eq(S.GiveOrderToUnit(worker.unitID, CMD_DELIVER, { other.unitID }, {}), false, "yard has no bricks")
	eq(yard.resources.bricks, 0, "yard stock untouched")
	eq(other.needs.bricks, 10, "nothing reserved at the site")
	eq(worker.resources.bricks or 0, 0, "worker picked up nothing")
	-- and the primitive itself
	yard.resources.bricks = 5
	eq(yard:TransferResource(worker.oid, "bricks", 6), false)
	eq(yard:TransferResource(worker.oid, "bricks", 5), true)
	eq(worker.resources.bricks, 5)
end)

test("storage limits: capacity, partial give, all-or-nothing transfers", function()
	local w, State, yard = started()
	local S = w.G.Spring
	local CMD_DELIVER = w.G.GG.CustomCommands.GetCmdID("CMD_DELIVER")
	eq(yard:Capacity("bricks"), 500); eq(yard:Free("bricks"), 400)
	eq(yard:Capacity("wheat"), 0, "a yard stores no wheat")
	eq(yard:ReceiveResource("wheat", 1), false)

	truthy(w.Command("give bricks 450"):find("only 400 fitted"))
	eq(yard.resources.bricks, 500)
	truthy(w.Command("give bricks 1"):find("no room"))
	eq(yard.resources.bricks, 500)

	-- workers carry up to their capacity (10 in the test defs) and no more
	local worker
	State.ForEach(function(o) if o.type == "worker" then worker = o end end)
	eq(worker:Capacity("timber"), 10)
	eq(yard:TransferResource(worker.oid, "bricks", 11), false, "more than a worker can carry")
	eq(yard.resources.bricks, 500, "nothing left the yard")
	eq(yard:TransferResource(worker.oid, "bricks", 10), true)
	eq(worker:TransferResource(yard.oid, "bricks", 10), true, "and back again")
	eq(yard.resources.bricks, 500)

	-- a transfer to a receiver that is full moves nothing
	yard.resources.bricks = 495
	local other = w.G.GG.ObjectFactory["yard"]:Begin("log_buildersyard", 800, 0, 800, 0, true)
	other.resources.bricks = 495
	eq(yard:TransferResource(other.oid, "bricks", 10), false)
	eq(yard.resources.bricks, 495); eq(other.resources.bricks, 495)

	-- an order to deliver somewhere with no room is refused outright
	other.resources.bricks = 495
	eq(S.GiveOrderToUnit(worker.unitID, CMD_DELIVER, { other.unitID }, {}), false, "target has no room")
	eq(yard.resources.bricks, 495, "nothing picked up")
	other.resources.bricks = 100
	truthy(S.GiveOrderToUnit(worker.unitID, CMD_DELIVER, { other.unitID }, {}), "...and has room")
end)

test("reservations: promised space and stock are not offered twice", function()
	local w, State, yard = started()
	local other = w.G.GG.ObjectFactory["yard"]:Begin("log_buildersyard", 800, 0, 800, 0, true)
	other.resources.bricks = 490 -- room for 10
	eq(other:Free("bricks"), 10)
	eq(other:ReserveIncoming("bricks", 6), true)
	eq(other:Free("bricks"), 4, "6 of the 10 are promised")
	eq(other:ReserveIncoming("bricks", 5), false, "cannot promise more than is free")
	eq(other:Free("bricks"), 4, "a refused reservation changes nothing")
	eq(other:CanReceive("bricks", 5), false)
	other:ReleaseIncoming("bricks", 6)
	eq(other:Free("bricks"), 10); eq(other.incoming.bricks, nil, "released fully: no entry left")
	other:ReleaseIncoming("bricks", 3) -- releasing what was never reserved is harmless
	eq(other:Free("bricks"), 10)

	eq(yard:Available("bricks"), 100)
	eq(yard:ReserveOutgoing("bricks", 70), true)
	eq(yard:Available("bricks"), 30)
	eq(yard:Stock("bricks"), 100, "reserving does not move anything")
	eq(yard:ReserveOutgoing("bricks", 31), false)
	eq(yard:ReserveOutgoing("timber", 0), false, "nothing to reserve")
	yard:ReleaseOutgoing("bricks", 70)
	eq(yard:Available("bricks"), 100)

	-- reservations are plain data: they survive a save and load
	other:ReserveIncoming("bricks", 4)
	yard:ReserveOutgoing("timber", 9)
	local saved = State.Serialize()
	State.Deserialize(saved)
	local other2, yard2
	State.ForEach(function(o) if o.type == "yard" then if o.oid == other.oid then other2 = o else yard2 = o end end end)
	eq(other2:Free("bricks"), 6); eq(yard2:Available("timber"), 91)
end)

-- Two yards stand in for a source and a store until the producers exist
local function fetchSetup(opts)
	local w, State, yard = started(opts)
	local store = w.G.GG.ObjectFactory["yard"]:Begin("log_buildersyard", 1000, 0, 1400, 0, true)
	store.resources.bricks = 40
	local workers = {}
	State.ForEach(function(o) if o.type == "worker" then workers[#workers + 1] = o end end)
	table.sort(workers, function(a, b) return a.oid < b.oid end)
	local idx = w.G.GG.Goods.Index("bricks")
	local CMD_DELIVER = w.G.GG.CustomCommands.GetCmdID("CMD_DELIVER")
	-- fetch bricks from `store` to `yard` (the workers' own workplace)
	local function order(worker) return w.G.GG.Deliver.Fetch(worker.unitID, yard.unitID, store.unitID, "bricks") end
	return w, State, yard, store, workers, order
end

test("fetch: a worker collects from one building and delivers to another, reserving both ends", function()
	local w, State, yard, store, workers, order = fetchSetup({ capacity = 4 })
	local wk = workers[1]
	truthy(order(wk), "order accepted")
	eq(store:Available("bricks"), 36, "stock promised")
	eq(yard:Free("bricks"), 500 - 100 - 4, "space promised") -- yard started with 100 bricks of 500
	eq(store:Stock("bricks"), 40, "nothing has moved yet")
	w.StepUntil(function() return wk:Stock("bricks") == 4 end, 600, "picked up")
	eq(store:Stock("bricks"), 36); eq(store:Outgoing("bricks"), 0, "pick-up used the promise")
	eq(yard:Stock("bricks"), 100, "not delivered yet")
	w.StepUntil(function() return yard:Stock("bricks") == 104 end, 900, "delivered")
	eq(yard:Incoming("bricks"), 0, "delivery used the promise")
	eq(wk:Stock("bricks"), 0)
	w.StepUntil(function() return wk.idle end, 600, "worker home and idle")
end)

test("fetch: refused when there is nothing to fetch, no room, or the worker is already loaded", function()
	local w, State, yard, store, workers, order = fetchSetup({ capacity = 4 })
	store.resources.bricks = 0
	eq(order(workers[1]), false, "nothing to fetch")
	eq(yard:Incoming("bricks"), 0); eq(store:Outgoing("bricks"), 0, "and nothing left reserved")
	store.resources.bricks = 40
	yard.resources.bricks = 500
	eq(order(workers[1]), false, "target full")
	eq(store:Outgoing("bricks"), 0)
	yard.resources.bricks = 100
	workers[2].resources.timber = 1
	eq(order(workers[2]), false, "already carrying something")
	eq(store:Outgoing("bricks"), 0)
	-- the last bit of stock goes to one worker; the next is refused
	store.resources.bricks = 5
	truthy(order(workers[3]))
	truthy(order(workers[4]), "the last 1 is still promised")
	eq(order(workers[5]), false, "all promised")
	eq(store:Outgoing("bricks"), 5)
end)

test("fetch: a worker dying on the way gives its reservations back", function()
	local w, State, yard, store, workers, order = fetchSetup({ capacity = 4 })
	truthy(order(workers[1]))
	w.Step(3)
	w.G.Spring.DestroyUnit(workers[1].unitID)
	eq(store:Outgoing("bricks"), 0, "stock no longer promised"); eq(yard:Incoming("bricks"), 0, "space no longer promised")
	eq(store:Stock("bricks"), 40, "nothing was taken")

	-- ...and also after the pick-up: the load dies with it, the space is free again
	truthy(order(workers[2]))
	w.StepUntil(function() return workers[2]:Stock("bricks") == 4 end, 600, "picked up")
	w.G.Spring.DestroyUnit(workers[2].unitID)
	eq(yard:Incoming("bricks"), 0); eq(store:Stock("bricks"), 36)
end)

test("fetch: the source or the target destroyed mid-trip releases the reservations and sends the worker home", function()
	local w, State, yard, store, workers, order = fetchSetup({ capacity = 4 })
	truthy(order(workers[1]))
	w.Step(3)
	w.G.Spring.DestroyUnit(store.unitID)
	w.Step(2)
	eq(yard:Incoming("bricks"), 0, "target space released")
	w.StepUntil(function() return workers[1].idle end, 800, "worker back home")
	eq(workers[1]:Stock("bricks"), 0)

	local store2 = w.G.GG.ObjectFactory["yard"]:Begin("log_buildersyard", 1000, 0, 1400, 0, true)
	store2.resources.bricks = 40
	local dest = w.G.GG.ObjectFactory["yard"]:Begin("log_buildersyard", 1400, 0, 1000, 0, true)
	truthy(w.G.GG.Deliver.Fetch(workers[2].unitID, dest.unitID, store2.unitID, "bricks"))
	w.StepUntil(function() return workers[2]:Stock("bricks") == 4 end, 600, "picked up")
	w.G.Spring.DestroyUnit(dest.unitID) -- the target goes while the load is carried
	w.StepUntil(function() return workers[2].idle end, 1500, "worker gave up and went home")
	eq(store2:Outgoing("bricks"), 0)
	eq(workers[2]:Stock("bricks"), 0, "the load went back to the workplace")
	eq(yard:Stock("bricks"), 104)
end)

-- A finished producer with workers (spawned finished, as the dev command does)
local function makeProducer(w, State, defName, x, z, workers)
	local P = w.G.GG.ObjectFactory["producer"]:Begin(defName, x, 0, z, 0, true)
	for _ = 1, workers or 2 do
		P:AssignWorker(w.G.GG.ObjectFactory["worker"]:Begin(x + 20, 0, z + 20))
	end
	return P
end
local function makeFarm(w, wheat, x, z)
	local f = w.G.GG.ObjectFactory["field"]:Begin("field_4", x or 1300, 0, z or 1300, 0, true)
	f.resources.wheat = wheat
	f.Tick = function() end -- the field's own growing is not under test here
	return f
end

test("producer: fetches its input from a field, turns it into output, and stops when the store is full", function()
	local w, State, yard = started({ capacity = 2 })
	local farm = makeFarm(w, 16)
	local mill = makeProducer(w, State, "mill", 1500, 1000)
	w.StepUntil(function() return mill:Stock("flour") >= 1 end, 3000, "first flour")
	truthy(farm:Stock("wheat") < 16, "the wheat came from the field")
	w.StepUntil(function() return mill:Stock("flour") == 6 end, 6000, "flour store full")
	local wheatAtFull = farm:Stock("wheat") + mill:Stock("wheat")
	w.Step(600)
	eq(mill:Stock("flour"), 6, "full store: no more output")
	eq(farm:Stock("wheat") + mill:Stock("wheat"), wheatAtFull, "and no wheat used or moved")
	eq(mill:Incoming("wheat"), 0, "no reservations left hanging")
	eq(farm:Outgoing("wheat"), 0)
end)

test("a building that is only partly solid is entered at that part, whichever way it faces", function()
	for facing, at in pairs({ [0] = { 0, 40 }, { 40, 0 }, { 0, -40 }, { -40, 0 } }) do
		local w, State, yard = started({ capacity = 2 })
		local farm = makeFarm(w, 16)
		local mill = w.G.GG.ObjectFactory["producer"]:Begin("tailmill", 1500, 0, 1000, facing, true)
		mill:AssignWorker(w.G.GG.ObjectFactory["worker"]:Begin(1700, 0, 1200))
		local worker = State.Get(next(mill.workers))
		local seen
		w.StepUntil(function()
			local goal = w.units[worker.unitID].goal
			if goal and goal.x == 1500 + at[1] and goal.z == 1000 + at[2] then seen = goal end
			return mill:Stock("flour") >= 1
		end, 6000, "flour")
		truthy(seen, "goes to the solid part, facing " .. facing)
		eq(seen.radius, 32 + 5)
	end
end)

test("a building whose middle folk cannot stand on is gone to at its edge, at the nearest spot they can stand on", function()
	-- the roundhouse (the solid part, 64 across, its middle at 1500, 1040) is refused by the engine, as the real one is
	local function refused(x, z, sides) return (math.abs(x - 1500) <= 32 and math.abs(z - 1040) <= 32) or (sides and x > 1520) end
	for _, sides in ipairs({ false, true }) do -- (true: and steep banks east of it, as round the mill on 31 Dec)
		local w, State, yard = started({ capacity = 2, testMoveOrder = function(_, x, y, z) return not refused(x, z, sides) end })
		local farm = makeFarm(w, 16)
		local mill = w.G.GG.ObjectFactory["producer"]:Begin("tailmill", 1500, 0, 1000, 0, true)
		mill:AssignWorker(w.G.GG.ObjectFactory["worker"]:Begin(1700, 0, 1200))
		local worker = State.Get(next(mill.workers))
		local seen
		w.StepUntil(function()
			local goal = w.units[worker.unitID].goal
			if goal and goal.radius ~= 32 + 5 and math.abs(goal.x - 1500) <= 44 and math.abs(goal.z - 1040) <= 44 then seen = seen or goal end
			return mill:Stock("flour") >= 1
		end, 6000, "flour, though the middle of the mill cannot be stood on")
		truthy(seen, "sent to a spot on its edge, not to its middle")
		eq(seen.radius, 5)
		eq(math.max(math.abs(seen.x - 1500), math.abs(seen.z - 1040)), 44, "just off the edge of the roundhouse")
		truthy(not refused(seen.x, seen.z, sides), "where folk can stand")
		if sides then truthy(seen.x <= 1520, "on the side that is not a bank: " .. seen.x) end
	end
end)

test("folk walk over a site until its walls begin, and whoever is in the way of one then is put beside it", function()
	local cx, cz, built = 1500, 1300, false
	-- (its walls: 16 thick, and what is inside can be stood on)
	local function wall(x, z) local dx, dz = math.abs(x - cx), math.abs(z - cz); return dx <= 48 and dz <= 32 and (dx >= 32 or dz >= 16) end
	local w, State = started({ capacity = 1, testMoveOrder = function(_, x, y, z) return not (built and wall(x, z)) end })
	local site = State.classes.home:Begin("cottage", cx, 0, cz, 0)
	local unit = w.units[site.unitID]
	truthy(unit.passable and not unit.offMap, "walked over, but the ground is taken")
	local folk = {}
	for i, at in ipairs({ { 1540, 1300 }, { 1500, 1275 }, { 1500, 1300 }, { 1600, 1300 } }) do
		folk[i] = State.classes.worker:Begin(at[1], 0, at[2]); local u = w.units[folk[i].unitID]; u.x, u.z = at[1], at[2]
	end
	site:ReceiveResource("bricks", 4); truthy(unit.passable, "still, with all of it delivered")
	built = true; site:BuildStep(1)
	truthy(not unit.passable and not unit.offMap, "solid")
	local at = function(i) local u = w.units[folk[i].unitID]; return u.x, u.z end
	for i = 1, 2 do
		local x, z = at(i)
		truthy(math.abs(x - cx) > 48 or math.abs(z - cz) > 32, "out of the wall, and out of the house: " .. x .. ", " .. z)
		truthy((x - ({ 1540, 1500 })[i]) ^ 2 + (z - ({ 1300, 1275 })[i]) ^ 2 <= 32 ^ 2, "and no farther than it has to be")
	end
	eq(at(3), 1500, "whoever is inside can use the door"); eq(at(4), 1600)
	-- a loaded game: the unit is made again, and solid
	unit.passable = nil; site:ShowSite(true); truthy(not unit.passable)
	local other = State.classes.home:Begin("cottage", 1800, 0, cz, 0); w.units[other.unitID].passable = nil
	other:ShowSite(true); truthy(w.units[other.unitID].passable, "walked over again")
	truthy(not w.units[State.classes.home:Begin("cottage", 2100, 0, cz, 0, true).unitID].passable, "one placed finished is solid")
end)

test("a long, narrow building is gone to at its own edge, not at a square of its longer side, and standing there is arriving", function()
	-- the cottage is 96 x 64 elmos; refused whole, as the shelter of 8 Jan (128 x 64) was: its ring was 44 off its short sides
	local cx, cz = 1500, 1300
	local function refused(x, z) return math.abs(x - cx) <= 48 and math.abs(z - cz) <= 32 end
	local w, State, yard = started({ capacity = 1, testMoveOrder = function(_, x, y, z) return not refused(x, z) end })
	local before = {}
	State.ForEach(function(o) before[o.oid] = true end)
	w.G.Spring.GiveOrderToUnit(yard.unitID, -w.def.cottage.id, { cx, 0, cz, 0 }, {})
	local site
	State.ForEach(function(o) if not before[o.oid] and o.type ~= "task" and o.unitID then site = site or o end end)
	truthy(site, "a site")
	local goals, asides, echo = {}, 0, w.G.Spring.Echo
	w.G.Spring.Echo = function(text, ...)
		if tostring(text):find("steps aside") then asides = asides + 1 end
		return echo(text, ...)
	end
	w.StepUntil(function()
		for _, u in pairs(w.units) do
			local g = u.goal
			if g and g.radius == 5 and math.abs(g.x - cx) <= 76 and math.abs(g.z - cz) <= 76 then goals[#goals + 1] = g end
		end
		return site.finished
	end, 9000, "built")
	truthy(#goals > 0, "sent to spots on its edge")
	for _, g in ipairs(goals) do
		local off = math.max(math.abs(g.x - cx) - 48, math.abs(g.z - cz) - 32)
		truthy(off >= 11 and off <= 13, string.format("12 off the footprint, not off a square of 96: (%d, %d) is %d off", g.x, g.z, off))
	end
	eq(asides, 0, "nobody got nowhere while standing at it")
end)

test("producer: more workers make it faster, none make it stop", function()
	local function flourAfter(workers, frames)
		local w, State = started({ capacity = 2 })
		makeFarm(w, 16)
		local mill = makeProducer(w, State, "mill", 1500, 1000, workers)
		-- stock up so only staffing limits the pace
		mill.resources.wheat = 6
		w.Step(frames)
		return mill:Stock("flour")
	end
	local one, two, none = flourAfter(1, 300), flourAfter(2, 300), flourAfter(0, 300)
	eq(none, 0, "nobody to work")
	truthy(one > 0, "one worker works")
	truthy(two > one, "two workers are faster (" .. one .. " vs " .. two .. ")")
end)

test("producer: fetching input does not starve the work (one worker works while another fetches)", function()
	local w, State, yard = started({ capacity = 1 })
	makeFarm(w, 16).resources.wheat = 16
	local mill = makeProducer(w, State, "mill", 1800, 1000)
	mill.stores.wheat = 40 -- a big input store: always something to fetch
	mill.recipe.work = 20 -- as the real mill
	w.Step(1000)
	truthy(mill:Stock("flour") >= 1, "the mill produced while still fetching (flour " .. mill:Stock("flour") .. ")")
	-- with a single worker, the same: fetch only when about to run dry, otherwise work
	local w2, State2 = started({ capacity = 1 })
	makeFarm(w2, 16).resources.wheat = 16
	local mill2 = makeProducer(w2, State2, "mill", 1800, 1000, 1)
	mill2.stores.wheat = 40
	mill2.recipe.work = 20
	w2.Step(6000)
	truthy(mill2:Stock("flour") >= 2, "one worker still gets work done (flour " .. mill2:Stock("flour") .. ")")
end)

test("producer: with nothing to work with everyone fetches, and nobody waits for the other to come back", function()
	local w, State = started({ capacity = 2 })
	makeFarm(w, 16, 2600, 1000)
	local mill = makeProducer(w, State, "mill", 1500, 1000)
	mill.resources.wheat, mill.stores.wheat = 0, 40
	local most = 0
	w.StepUntil(function()
		local out = mill.workerCount; for _ in pairs(mill.idleWorkers) do out = out - 1 end
		most = math.max(most, out)
		return mill:Stock("wheat") > 0
	end, 6000, "wheat")
	eq(most, mill.workerCount, "all of them out")
end)

test("producer: a chain, field to mill to bakery", function()
	local w, State, yard = started({ capacity = 2 })
	makeFarm(w, 16)
	local mill = makeProducer(w, State, "mill", 1500, 1000)
	local bakery = makeProducer(w, State, "bakery", 1500, 1400)
	w.StepUntil(function() return bakery:Stock("bread") >= 4 end, 12000, "bread")
	truthy(mill:Offers("flour") and not mill:Offers("wheat"), "mill offers flour, not its input")
	truthy(not bakery:Offers("flour"), "bakery does not offer its input")
end)

test("producer: a worker that dies on an errand does not leave the producer stuck", function()
	local w, State, yard = started({ capacity = 2 })
	local farm = makeFarm(w, 16)
	local mill = makeProducer(w, State, "mill", 1500, 1000)
	local killed
	w.StepUntil(function()
		for oid in pairs(mill.workers) do
			local wk = State.Get(oid)
			if wk and not wk.idle and mill:Incoming("wheat") > 0 then killed = killed or wk end
		end
		return killed
	end, 400, "somebody on an errand")
	for oid in pairs(mill.workers) do -- (so that nobody else goes)
		if oid ~= killed.oid then mill:UnassignWorker(oid) end
	end
	w.G.Spring.DestroyUnit(killed.unitID)
	truthy(killed, "a worker was out on an errand")
	eq(mill:Incoming("wheat"), 0, "dead worker's promise given back")
	eq(farm:Outgoing("wheat"), 0)
	local tasks = 0
	State.ForEach(function(o) if o.type == "task" then tasks = tasks + 1 end end)
	eq(tasks, 0, "the supply task went with its worker")
end)

test("field cycle: sow, grow, harvest into the store, sow again; stops when the store is full", function()
	local w, State, yard = started()
	local f = w.G.GG.ObjectFactory["field"]:Begin("field_4", 1300, 0, 1300, 0, true)
	for _ = 1, 2 do f:AssignWorker(w.G.GG.ObjectFactory["worker"]:Begin(1320, 0, 1320)) end
	w.Step(10)
	eq(f.state, 1, "starts by sowing")
	truthy(f.yield > 0 and f.yield < 16, "partly sown")
	w.StepUntil(function() return f.state == 2 end, 400, "sown, now growing")
	eq(f.yield, 16, "every square sown")
	local g1 = f.growth
	w.Step(100)
	truthy(f.growth > g1, "growing")
	eq(f:Stock("wheat"), 0, "nothing to harvest yet")
	w.StepUntil(function() return f.state == 3 end, 1000, "ready to harvest")
	w.StepUntil(function() return f.state == 1 end, 400, "harvested, sown again")
	eq(f:Stock("wheat"), 16, "the whole crop is in the store")
	-- the store is full: the next crop grows but cannot be cut
	w.StepUntil(function() return f.state == 3 end, 2000, "second crop ready")
	w.Step(300)
	eq(f.state, 3, "waiting to harvest")
	eq(f:Stock("wheat"), 16, "store still full")
	eq(f.yield, 16, "crop left standing")
	-- someone takes some wheat: harvesting resumes
	f.resources.wheat = 10
	w.StepUntil(function() return f:Stock("wheat") == 16 end, 200, "harvest resumed")
	w.Step(1)
end)

test("field cycle: growing needs no workers, sowing and harvesting do", function()
	local w, State, yard = started()
	local f = w.G.GG.ObjectFactory["field"]:Begin("field_4", 1300, 0, 1300, 0, true)
	w.Step(300)
	eq(f.yield, 0, "nobody to sow")
	f.state, f.yield = 2, 16
	w.StepUntil(function() return f.state == 3 end, 1000, "grew by itself")
	w.Step(200)
	eq(f:Stock("wheat"), 0, "nobody to harvest")
	eq(f.yield, 16)
end)

test("warehouse: a nearly full producer sends its excess there, and consumers can pull from it", function()
	local w, State, yard = started({ capacity = 2 })
	local mill = makeProducer(w, State, "mill", 1500, 1000)
	local wh = w.G.GG.ObjectFactory["warehouse"]:Begin("warehouse", 1500, 0, 1600, 0, true)
	for _ = 1, 2 do wh:AssignWorker(w.G.GG.ObjectFactory["worker"]:Begin(1520, 0, 1620)) end
	mill.resources.flour = 18 -- of 20: less than two batches of room
	w.StepUntil(function() return wh:Stock("flour") > 0 end, 1500, "excess reached the warehouse")
	w.Step(2000)
	truthy(mill:Capacity("flour") - mill:Stock("flour") >= 2, "the mill has room again")
	truthy(wh:Stock("flour") > 0 and wh:Stock("flour") <= 18)
	eq(mill:Outgoing("flour"), 0); eq(wh:Incoming("flour"), 0, "nothing left reserved")
	-- a bakery pulls flour: the mill is the direct link and goes first
	local bakery = makeProducer(w, State, "bakery", 1500, 1400)
	w.StepUntil(function() return bakery:Stock("flour") > 0 end, 2000, "bakery got flour")
	local viaMill = mill:Stock("flour")
	-- with the mill empty, the warehouse is used
	mill.resources.flour = 0
	bakery.resources.flour = 0
	local before = wh:Stock("flour")
	w.StepUntil(function() return wh:Stock("flour") < before end, 3000, "bakery fetched from the warehouse")
end)

test("warehouse: with none, nothing is hauled and nothing breaks", function()
	local w, State, yard = started({ capacity = 2 })
	local mill = makeProducer(w, State, "mill", 1500, 1000)
	mill.resources.flour = 20
	w.Step(300)
	eq(mill:Stock("flour"), 20)
	eq(countType(State, "task"), 0)
end)

-- Homes
local function makeHome(w, x, z)
	local H = w.G.GG.ObjectFactory["home"]:Begin("cottage", x, 0, z, 0, true)
	H:MoveIn()
	return H
end
local function speedOf(w, resident) return w.G.Spring.GetUnitMoveTypeData(resident.unitID).maxSpeed end
local function residents(State, home)
	local list = {}
	for oid in pairs(home.residents) do list[#list + 1] = State.Get(oid) end
	table.sort(list, function(a, b) return a.oid < b.oid end)
	return list
end

test("home: residents move in, one keeps house, the rest are jobless", function()
	local w, State, yard = started({ capacity = 1 })
	local home = makeHome(w, 1500, 1000)
	eq(home:ResidentCount(), 2)
	eq(home.workerCount, 1, "one housekeeper")
	local list = residents(State, home)
	eq(list[1].homeOid, home.oid)
	eq(list[1].workplaceOid, home.oid, "the housekeeper works at home")
	eq(list[2].workplaceOid, nil, "the other has no job")
end)

test("home: the housekeeper fetches bread from a bakery, and everyone eats it", function()
	local w, State, yard = started({ capacity = 1 })
	local bakery = makeProducer(w, State, "bakery", 1800, 1400)
	bakery.resources.bread = 6
	local home = makeHome(w, 1500, 1000)
	eq(home:Offers("bread"), false, "a home gives nothing away")
	w.StepUntil(function() return home:Stock("bread") >= 2 end, 3000, "bread fetched")
	home.eatTicks = 20; home.mealClock = 0
	w.Step(210) -- one meal
	eq(home.breadEaten, 2, "two residents ate one bread each")
	for _, r in ipairs(residents(State, home)) do eq(r.hunger, 0, "well fed") end
end)

test("home: no bread means hunger and slower walking, per person; food brings the pace back", function()
	local w, State, yard = started({ capacity = 1 })
	local home = makeHome(w, 1500, 1000)
	home.eatTicks = 10
	local r = residents(State, home)[2]
	eq(speedOf(w, r), 1.6, "normal pace")
	w.Step(110); eq(r.hunger, 1)
	truthy(math.abs(speedOf(w, r) - 1.6 * 0.9) < 1e-6, "slower when hungry")
	w.Step(500); eq(r.hunger, 3, "hunger stops rising at the maximum")
	truthy(math.abs(speedOf(w, r) - 1.6 * 0.7) < 1e-6)
	home.resources.bread = 6
	w.Step(110); eq(r.hunger, 2, "a meal helps one level at a time")
	w.Step(250); eq(r.hunger, 0)
	truthy(math.abs(speedOf(w, r) - 1.6) < 1e-6, "back to normal")
end)

test("home: a resident with a job elsewhere still eats at home, and goes hungry on his own", function()
	local w, State, yard = started({ capacity = 1 })
	local home = makeHome(w, 1500, 1000)
	home.eatTicks = 10
	home.resources.bread = 1 -- one loaf for two people
	local list = residents(State, home)
	w.Step(110)
	eq(list[1].hunger + list[2].hunger, 1, "one fed, one hungry")
	eq(math.max(list[1].hunger, list[2].hunger), 1)
end)

test("a worker counts at a producer only once they are there, and is sent for", function()
	local w, State, yard = started({ capacity = 1 })
	w.Command("spawn mill 1500 1000")
	local mill, man
	State.ForEach(function(o) if o.defName == "mill" then mill = o elseif o.type == "worker" then man = man or o end end)
	for oid in pairs(mill.workers) do mill:UnassignWorker(oid) end
	yard:UnassignWorker(man.oid)
	mill.resources.wheat = mill:Capacity("wheat")
	local unit = w.units[man.unitID]
	unit.x, unit.z = 1500, 1900
	mill:AssignWorker(man)
	w.Step(20)
	eq(mill.progress, 0, "still on the way"); truthy(unit.goal, "sent for")
	w.StepUntil(function() return mill.progress > 0 end, 2000, "at work")
	truthy(math.abs(unit.z - 1000) < 120, "and there by then")
end)

test("a worker who can't get to their work is let off in the end, so that the work does not stop for good", function()
	local w, State, yard = started({ capacity = 1, moveSpeed = 0.001 })
	w.Command("spawn mill 1500 1000")
	local mill, man
	State.ForEach(function(o) if o.defName == "mill" then mill = o elseif o.type == "worker" then man = man or o end end)
	for oid in pairs(mill.workers) do mill:UnassignWorker(oid) end
	yard:UnassignWorker(man.oid)
	mill.resources.wheat = mill:Capacity("wheat")
	w.units[man.unitID].x, w.units[man.unitID].z = 1500, 1900
	mill:AssignWorker(man)
	w.Step(600); eq(mill.progress, 0); eq(mill:Stock("flour"), 0)
	w.Step(900); truthy(mill.progress > 0 or mill:Stock("flour") > 0)
end)

test("producer: with its store half full nobody is sent for less than they can carry", function()
	local w, State, yard = started({ capacity = 2 })
	makeFarm(w, 16)
	local mill = makeProducer(w, State, "mill", 1500, 1000)
	mill.stores.wheat = 40
	local load
	for oid in pairs(mill.workers) do load = State.Get(oid).stores.wheat end
	truthy(load > 1)
	for oid in pairs(mill.workers) do State.Get(oid).taskOid = nil end
	mill.CanWork = function() return false end -- (so that nothing is used up)
	mill.resources.wheat = mill:Capacity("wheat") - load + 1
	w.Step(200); eq(mill:Incoming("wheat"), 0, "room for less than a load")
	mill.resources.wheat = mill:Capacity("wheat") - load
	w.StepUntil(function() return mill:Incoming("wheat") == load end, 100, "room for one")
end)

test("homes: one that has enough for the next meal leaves the bread for one that has not", function()
	local w, State, yard = started({ capacity = 1 })
	local near, far = makeHome(w, 1500, 1000), makeHome(w, 1500, 1600)
	for _, home in ipairs({ near, far }) do home.eatTicks = 1e6; home.resources.firewood = home:Capacity("firewood") end
	local people = near:Needs("bread")
	truthy(people >= 2)
	near.resources.bread, far.resources.bread = people, 0
	truthy(near:LeavesIt("bread") and not far:LeavesIt("bread"))
	far.incoming = { bread = people }
	truthy(not near:LeavesIt("bread"), "what is on its way there counts")
	far.incoming = nil
	near.resources.bread = people - 1
	truthy(not near:LeavesIt("bread"), "not when they are short themselves")
	near.resources.bread, far.resources.bread = people, people
	truthy(not near:LeavesIt("bread"), "all have enough: fill the stores")
end)

test("dev commands: dumps at set times, in seconds or minutes, as many as are asked for", function()
	local w = started()
	local function Dumps() local n = 0; for _, r in ipairs(w.replies) do if r:find("objects: ") then n = n + 1 end end return n end
	local at = w.frame
	truthy(w.Command("dump 10, 20 1m"):find(string.format("frames %d, %d, %d", at + 300, at + 600, at + 1800), 1, true))
	w.Step(299); eq(Dumps(), 0); w.Step(1); eq(Dumps(), 1)
	w.Step(300); eq(Dumps(), 2); w.Step(1199); eq(Dumps(), 2); w.Step(1); eq(Dumps(), 3)
	w.Step(3000); eq(Dumps(), 3, "and no more")
	truthy(w.Command("dump soon"):find("usage"))
	w.Command("dump 10"); truthy(w.Command("dump stop"):find("^%[industry%] 1 ")); w.Step(400); eq(Dumps(), 0)
	w.Command("dump"); eq(Dumps(), 1, "now")
end)

test("home: the hungriest eat first, so nobody goes short at every meal", function()
	local w, State, yard = started({ capacity = 1 })
	local home = makeHome(w, 1500, 1000)
	local list = residents(State, home)
	truthy(#list >= 2)
	local worst = 0
	for meal = 1, 12 do
		home.resources.bread = #list - 1 -- always one too few
		home:Eat()
		for _, r in ipairs(list) do worst = math.max(worst, r.hunger) end
	end
	eq(worst, 1, "they take it in turns")
	-- and the hungriest is the one who gets the only loaf
	list[1].hunger, list[#list].hunger = 1, 3
	home.resources.bread = 1
	home:Eat()
	eq(list[#list].hunger, 2); eq(list[1].hunger, 2)
end)

test("the jobless take a vacancy at a finished building, nearest first", function()
	local w, State, yard = started({ capacity = 1 })
	local near = makeProducer(w, State, "mill", 1500, 1300)
	local far = makeProducer(w, State, "mill", 2800, 2800)
	for _, m in ipairs({ near, far }) do
		for oid in pairs(m.workers) do m:UnassignWorker(oid); State.Get(oid).workplaceOid = nil end
	end
	local home = makeHome(w, 1500, 1000)
	w.Step(200)
	local list = residents(State, home)
	eq(list[2].workplaceOid, near.oid, "the jobless resident took the nearer mill")
	eq(list[1].workplaceOid, home.oid, "the housekeeper keeps house")
end)

test("a supply errand carries a bigger load than a trip to a building site", function()
	local w, State, yard = started({ capacity = 1, fetchCapacity = 5 })
	local bakery = makeProducer(w, State, "bakery", 1800, 1400)
	bakery.resources.bread = 12
	local home = makeHome(w, 1500, 1000)
	local frames = 0
	while home:Stock("bread") < 5 and frames < 6000 do w.Step(10); frames = frames + 10 end
	truthy(frames < 300, "five loaves took " .. frames .. " frames: more than one trip")
	local site = placeSite(w, State, yard, "test", 1200, 1200)
	w.Step(40)
	local mostCarried = 0
	State.ForEach(function(o) if o.type == "worker" then for _, n in pairs(o.resources) do mostCarried = math.max(mostCarried, n) end end end)
	eq(mostCarried, 1, "a site still gets one item per trip")
end)

test("four bricks to a hod, and the last few are brought too", function()
	local w, State, yard = started({ capacity = 1, realBricks = true })
	yard.resources.bricks = 10 -- (the site takes 10: two hods, and two over)
	local site = placeSite(w, State, yard, "test", 1200, 1200)
	local most = 0
	w.StepUntil(function()
		State.ForEach(function(o) if o.type == "worker" then most = math.max(most, o:Stock("bricks")) end end)
		return site.finished
	end, 20000, "built")
	eq(most, 4); eq(yard:Stock("bricks"), 0)
	-- and when there are fewer in the yard than they could carry, and fewer than it needs
	yard.resources.bricks = 3
	local other = placeSite(w, State, yard, "test", 1500, 1200)
	w.StepUntil(function() return other.costs.bricks == 7 end, 5000, "three of them there")
	yard.resources.bricks = 7
	w.StepUntil(function() return other.finished end, 20000, "built when there are more")
end)

test("what a folk carries depends on the weight of the goods", function()
	local w, State, yard = started({ capacity = 1 }) -- carry weight 5
	local G = w.G.GG.Goods
	eq(G.Load(5, "bricks"), 1); eq(G.Load(5, "timber"), 1)
	eq(G.Load(5, "wheat"), 5); eq(G.Load(5, "flour"), 2); eq(G.Load(5, "bread"), 5)
	eq(G.Load(4, "bricks"), 0, "too heavy to lift")
	local worker
	State.ForEach(function(o) if o.type == "worker" and not worker then worker = o end end)
	eq(worker:Capacity("bread"), 5)
	eq(worker:Capacity("bricks"), 1)
	eq(worker:Capacity("wheat"), 5)
end)

local function lastInfo(w, unitID)
	local text
	for _, m in ipairs(w.unsynced) do
		if m[1] == "SetUnitInfoEvent" and m[2] == unitID then text = m[3] end
	end
	return text
end

test("a building tells the UI who works there", function()
	local w, State, yard = started({ capacity = 1 })
	local mill = makeProducer(w, State, "mill", 1500, 1000, 2)
	local text = lastInfo(w, mill.unitID)
	truthy(text and text:find("workers 2/2"), tostring(text))
	for oid in pairs(mill.workers) do truthy(text:find(State.Get(oid).name, 1, true), "lists " .. State.Get(oid).name) end
	local oid = next(mill.workers)
	mill:UnassignWorker(oid)
	truthy(lastInfo(w, mill.unitID):find("workers 1/2"), "updates when someone leaves")
end)

test("a site's info says how much has been delivered out of how much is needed", function()
	local w, State, yard = started({ capacity = 1, buildTime = 400 })
	local site = placeSite(w, State, yard, "mixedtest", 1300, 1300)
	truthy(lastInfo(w, site.unitID):find("Bricks delivered 0/6", 1, true), tostring(lastInfo(w, site.unitID)))
	truthy(lastInfo(w, site.unitID):find("Timber delivered 0/5", 1, true))
	w.StepUntil(function() return site.costs.bricks < 6 end, 3000, "first delivery")
	local text = lastInfo(w, site.unitID)
	local got = 6 - site.costs.bricks
	truthy(text:find("Bricks delivered " .. got .. "/6", 1, true), text)
	w.StepUntil(function() return site.readyToBuild end, 6000, "all delivered")
	truthy(lastInfo(w, site.unitID):find("Bricks delivered 6/6", 1, true), lastInfo(w, site.unitID))
	truthy(lastInfo(w, site.unitID):find("Timber delivered 5/5", 1, true))
	w.StepUntil(function() return site.finished end, 8000, "built")
	truthy(not lastInfo(w, site.unitID):find("delivered", 1, true), "a finished building lists no deliveries")
end)

test("a producer's info carries a progress bar that moves as it works", function()
	local w, State, yard = started({ capacity = 1 })
	local mill = makeProducer(w, State, "mill", 1500, 1000, 2)
	mill.resources.wheat = 10
	w.Step(10)
	local text = lastInfo(w, mill.unitID)
	local label, fraction = text:match("^~bar|(%a+)|([%d%.]+)")
	eq(label, "Working", text)
	local first = tonumber(fraction)
	w.Step(10) -- one more tick of work (the test mill needs three)
	local _, later = lastInfo(w, mill.unitID):match("^~bar|(%a+)|([%d%.]+)")
	truthy(tonumber(later) ~= first, "the bar moved: " .. first .. " then " .. tostring(later))
	mill.resources.wheat = 0
	w.Step(300) -- nothing to grind
	eq(lastInfo(w, mill.unitID):match("^~bar|(%a+)|"), "Waiting")
end)

test("a home lists its residents with hunger in brackets, and where they work", function()
	local w, State, yard = started({ capacity = 1 })
	local home = makeHome(w, 1500, 1000)
	home.eatTicks = 10
	local list = residents(State, home)
	local text = lastInfo(w, home.unitID)
	truthy(text:find("residents 2/2"), text)
	truthy(text:find(list[1].name .. " (0) - housekeeper", 1, true), text)
	truthy(text:find(list[2].name .. " (0) - jobless", 1, true), text)
	w.Step(110) -- no bread: hungry
	text = lastInfo(w, home.unitID)
	truthy(text:find(list[2].name .. " (1) - jobless", 1, true), "hunger shown: " .. text)
	local mill = makeProducer(w, State, "mill", 1500, 1300, 0)
	w.Step(200)
	truthy(lastInfo(w, home.unitID):find(list[2].name .. " (3) - mill", 1, true), "job shown: " .. lastInfo(w, home.unitID))
end)

local function lastTotals(w)
	local text
	for _, m in ipairs(w.unsynced) do
		if m[1] == "SetGoodsTotalsEvent" then text = m[2] end
	end
	local totals = {}
	for goods, amount in (text or ""):gmatch("(%a+)=(%d+)") do totals[goods] = tonumber(amount) end
	return totals, text
end

test("goods totals add up the stock of finished buildings, and say so for every goods", function()
	local w, State, yard = started({ capacity = 1 })
	local bakery = makeProducer(w, State, "bakery", 1800, 1400, 0) -- nobody to carry it off
	bakery.resources.bread = 6
	local warehouse = w.G.GG.ObjectFactory["warehouse"]:Begin("warehouse", 2200, 0, 1400, 0, true)
	warehouse.resources.bread = 4
	warehouse.resources.timber = 7
	w.Step(35)
	local totals, text = lastTotals(w)
	eq(totals.bread, 10, "bread in two buildings: " .. tostring(text))
	eq(totals.timber, 7 + (yard.resources.timber or 0))
	eq(totals.flour, 0, "goods with none are listed too")
	for _, goods in ipairs(w.G.GG.Goods.List()) do truthy(totals[goods] ~= nil, goods .. " listed") end
end)

test("goods totals leave out what folk carry and what building sites hold", function()
	local w, State, yard = started({ capacity = 1 })
	local site = placeSite(w, State, yard, "test", 1400, 1200)
	local before = lastTotals(w).bricks
	w.Step(60)
	local totals = lastTotals(w)
	local sum = 0
	State.ForEach(function(o)
		if o.type ~= "worker" and o.finished and o.resources then sum = sum + (o.resources.bricks or 0) end
	end)
	eq(totals.bricks, sum, "only finished buildings count")
end)

test("a home's info has a meal timer bar that fills up and starts again at each meal", function()
	local w, State, yard = started({ capacity = 1 })
	local home = makeHome(w, 1500, 1000)
	home.eatTicks = 100
	w.Step(10)
	local label, fraction = lastInfo(w, home.unitID):match("^~bar|([^|]+)|([%d%.]+)")
	eq(label, "Next meal")
	w.Step(500)
	local _, later = lastInfo(w, home.unitID):match("^~bar|([^|]+)|([%d%.]+)")
	truthy(tonumber(later) >= 0 and tonumber(later) <= 1, "a fraction: " .. tostring(later))
	w.Step(520) -- past a meal: the timer has been round again
	local seen = {}
	for _, m in ipairs(w.unsynced) do
		if m[1] == "SetUnitInfoEvent" and m[2] == home.unitID then seen[m[3]:match("^~bar|[^|]+|([%d%.]+)")] = true end
	end
	truthy(seen["0.00"] and seen["0.95"], "the bar went from empty to nearly full")
end)

test("a cottage built at the yard brings no one: it makes no new folk, only arrivals do", function()
	local w, State, yard = started({ capacity = 1 })
	local before = countType(State, "worker")
	local kept = w.G.Spring.GiveOrderToUnit(yard.unitID, -w.def.cottage.id, { 1400, 0, 1200, 0 }, {})
	truthy(not kept, "the engine's yard is not left with the order: it would show it as a ghost for ever")
	local site
	State.ForEach(function(o) if o.type == "home" then site = o end end)
	truthy(site, "a home site exists")
	w.StepUntil(function() return site.finished end, 8000, "cottage built")
	w.Step(300)
	eq(countType(State, "worker"), before, "no new folk are made when it is finished")
	-- (the yard's ten have no home, so two of them settle in: that is the arrivals' Settle, not the cottage)
	truthy(site:ResidentCount() <= 2)
	-- a newcomer (settlement_arrivals) is the only way for the town to grow
	local newcomer = w.G.GG.Arrivals.Arrive()
	truthy(newcomer, "a newcomer arrived")
	eq(countType(State, "worker"), before + 1)
end)

test("a resident who dies leaves the home's books", function()
	local w, State, yard = started({ capacity = 1 })
	local home = makeHome(w, 1500, 1000)
	local r = residents(State, home)[2]
	w.G.Spring.DestroyUnit(r.unitID)
	eq(home:ResidentCount(), 1)
end)

test("home: a warehouse will do when there is no bakery, and a home can refuse sources", function()
	local w, State, yard = started({ capacity = 1 })
	local wh = w.G.GG.ObjectFactory["warehouse"]:Begin("warehouse", 1800, 0, 1400, 0, true)
	wh.resources.bread = 20
	local home = makeHome(w, 1500, 1000)
	w.StepUntil(function() return home:Stock("bread") >= 1 end, 3000, "fetched from the warehouse")

	local w2, State2 = started({ capacity = 1 })
	local wh2 = w2.G.GG.ObjectFactory["warehouse"]:Begin("warehouse", 1800, 0, 1400, 0, true)
	wh2.resources.bread = 20
	local home2 = makeHome(w2, 1500, 1000)
	home2.CanFetchFrom = function(self, source) return not source.isWarehouse end
	w2.Step(3000)
	eq(home2:Stock("bread"), 0, "shops only: the warehouse is off limits")
end)

test("home: eating with nobody home does nothing", function()
	local w, State, yard = started({ capacity = 1 })
	local home = w.G.GG.ObjectFactory["home"]:Begin("cottage", 1500, 0, 1000, 0, true)
	home.eatTicks = 5
	w.Step(100)
	eq(home.breadEaten, 0, "nobody to go hungry")
end)

test("unknown goods are refused, and the dev command says what is known", function()
	local w, State, yard = started()
	eq(yard:ReceiveResource("brciks", 5), false)
	eq(yard.resources.brciks, nil, "no phantom goods")
	eq(yard:ReceiveResource("bricks", 5), true)
	local reply = w.Command("give brciks 5")
	truthy(reply:find("unknown goods") and reply:find("bread, bricks, clay, driedbricks, firewood, flour, formedbricks, logs, stone, timber, wheat"), reply)
end)

test("a worker dying mid-delivery: reservation released, place in the task refilled", function()
	local w, State, yard = started()
	local site = placeSite(w, State, yard, "test", 1400, 1400)
	w.Step(40) -- pickups done, workers on their way
	local carrier
	State.ForEach(function(o) if o.type == "worker" and (o.resources.bricks or 0) > 0 then carrier = o end end)
	truthy(carrier, "a worker is carrying bricks")
	eq(site.needs.bricks, 0, "the site's needs are reserved")
	local task = State.Get(site.costsTaskOid)
	eq(task.allocated, 2)

	w.G.Spring.DestroyUnit(carrier.unitID)
	eq(site.needs.bricks, 10, "reservation given back")
	eq(task.workerIndex[carrier.oid], nil, "the dead worker no longer holds a place")
	eq(task.allocated, 2, "and an idle worker has taken it")
	eq(yard.resources.bricks, 90, "the dead worker's load is lost")

	w.StepUntil(function() return site.finished end, 6000, "site finished anyway")
	eq(countType(State, "task"), 0)
	eq(yard.resources.bricks, 80, "a second load was fetched")
end)

test("a dead worker leaves its workplace", function()
	local w, State, yard = started()
	local victim
	State.ForEach(function(o) if o.type == "worker" then victim = victim or o end end)
	local unitID, oid = victim.unitID, victim.oid
	w.G.Spring.DestroyUnit(unitID)
	eq(State.Get(oid), nil)
	eq(yard.workerCount, 9)
	eq(yard.workers[oid], nil)
	eq(yard.idleWorkers[oid], nil)
	eq(State.GetByUnit(unitID), nil)
end)

test("unit IDs are looked up, not stored in object cross-references", function()
	local w, State, yard = started()
	local site = placeSite(w, State, yard, "test", 1200, 1200)
	-- every field that is a cross-reference is an oid that resolves
	truthy(State.Get(site.yardOid) == yard)
	truthy(State.Get(site.costsTaskOid).siteOid == site.oid)
	-- and the whole state serialises with no unit IDs in it
	truthy(not State.Serialize():find("unitID"))
end)

test("tickers: the yard ticks, a bad tick doesn't corrupt the list", function()
	local w, State, yard = started()
	local n = 0
	State.ForEachTicker(function() n = n + 1 end)
	eq(n, 1)
	w.Step(30) -- three ticks of Object.Tick (no-op for a yard) must not error
end)

test("dev commands: give, spawn, workers, dump, roundtrip", function()
	local w, State, yard = started()
	local last = w.Command("give bricks 50")
	truthy(last:find("150/500 bricks"), last)
	eq(yard.resources.bricks, 150)

	last = w.Command("spawn test 1300 1300")
	truthy(last:find("created as object"), last)
	local site
	State.ForEach(function(o) if o.type == "building" then site = o end end)
	truthy(site and site.unitID, "spawned building is an object bound to a unit")
	eq(site.xyz[1], 1300)

	-- spawning staffed it; the yard is full too (10/10), so new workers have nowhere to go
	eq(site.workerCount, 2)
	last = w.Command("workers 2")
	truthy(last:find("2 worker"), last)
	eq(site.workerCount, 2)
	eq(yard.workerCount, 10)

	last = w.Command("dump")
	local _, replies = w.Command("dump")
	truthy(replies[1]:find("worker=14"), replies[1])
	truthy(replies[2]:find("bricks=150/500"), replies[2])

	last = w.Command("roundtrip")
	truthy(last:find("round trip ok"), last)
	local again = State.Get(site.oid)
	truthy(again ~= site and again.unitID == site.unitID, "units reattached after the round trip")

	truthy(w.Command("spawn nonsense"):find("unknown unit"))
	truthy(w.Command("frobnicate"):find("unknown command"))
	truthy(w.Command("give bricks"):find("usage"))
end)

test("dev commands: spawning a producer staffs it, eat removes goods, dump lists stock", function()
	local w, State, yard = started({ capacity = 2 })
	w.Command("spawn field_4 1300 1300")
	w.Command("spawn mill 1500 1000")
	local mill
	State.ForEach(function(o) if o.defName == "mill" then mill = o end end)
	eq(mill.workerCount, 2, "spawned finished and staffed")
	mill.resources.flour = 7
	local reply = w.Command("eat flour 5")
	truthy(reply:find("ate 5 flour"), reply)
	eq(mill:Stock("flour"), 2)
	truthy(w.Command("eat flour 9"):find("ate 2 flour"), "only what exists")
	truthy(w.Command("eat cheese 1"):find("usage"))
	local _, replies = w.Command("dump")
	local seen = false
	for _, r in ipairs(replies) do if r:find("producer") and r:find("mill") then seen = true end end
	truthy(seen, "dump lists the mill")
end)

test("dev commands: dump lists each resident's hunger and speed", function()
	local w, State, yard = started({ capacity = 1 })
	local home = makeHome(w, 1500, 1000)
	home.eatTicks = 10
	w.Step(110) -- no bread: hungry
	local _, replies = w.Command("dump")
	local lines = 0
	for _, r in ipairs(replies) do
		if r:find("resident") and r:find("hunger 1/3") and r:find("max speed 1.4 of") then lines = lines + 1 end
	end
	eq(lines, home:ResidentCount(), "one line per resident, showing the slowed speed")
end)

test("dev commands: dump and eat cope with tasks under way", function()
	local w, State, yard = started()
	placeSite(w, State, yard, "test", 1200, 1200)
	truthy(countType(State, "task") > 0)
	local _, replies = w.Command("dump")
	truthy(replies[2]:find("bricks="), replies[2])
	truthy(w.Command("eat bread 5"):find("ate 0 bread"))
end)

test("a new building brings no folk, and the engine is not asked to build a solid one", function()
	local w, State, yard = started()
	local ordered = w.G.Spring.GiveOrderToUnit(yard.unitID, -w.def.mill.id, { 1200, 0, 1200, 0 }, {})
	eq(ordered, false, "the build order stops at Lua:")
	local mill
	State.ForEach(function(o) if o.type == "producer" then mill = o end end)
	truthy(mill and mill.yardOid == yard.oid, "but the site is placed")
	w.callAll("UnitFinished", mill.unitID, w.def.mill.id, 0)
	truthy(mill.recipe, "with its recipe")
	eq(mill.workerCount, 0, "it has vacancies, for newcomers to fill")
end)

test("workers the engine stops short of a site still deliver and build", function()
	local w, State, yard = started({ capacity = 1, stopShort = 45 })
	local site = placeSite(w, State, yard, "test", 1200, 1200)
	w.StepUntil(function() return site.finished end, 8000, "built despite the workers stopping 45 elmos out")
	eq(countType(State, "task"), 0)
	-- and ones that are stopped far away do not count as arrived
	local w2, State2, yard2 = started({ capacity = 1, stopShort = 200 })
	local site2 = placeSite(w2, State2, yard2, "test", 1200, 1200)
	w2.Step(1500)
	eq(site2.costs.bricks, 10, "nothing delivered from 200 elmos away")
end)

test("workers crawling the last stretch to a site still deliver and build in good time", function()
	-- ground near buildings slows folk to 1/200 of their speed (as seen in the engine)
	local w, State, yard = started({ capacity = 1, crawlWithin = 100 })
	local site = placeSite(w, State, yard, "test", 1200, 1200)
	w.StepUntil(function() return site.finished end, 6000, "built despite the crawl")
end)

test("a worker the engine leaves 120 elmos short still delivers", function()
	local w, State, yard = started({ capacity = 1, stopShort = 120 })
	local site = placeSite(w, State, yard, "test", 1200, 1200)
	w.StepUntil(function() return site.finished end, 6000, "built though workers stop 120 elmos short")
end)

test("move orders are not repeated every frame", function()
	local w, State, yard = started({ capacity = 1 })
	placeSite(w, State, yard, "test", 1800, 1800) -- a long way off
	w.Step(400)
	local calls = w.moveGoals or 0
	truthy(calls > 0 and calls < 120, "move goals set " .. calls .. " times in 400 frames")
end)

-- A spot that holds anyone who comes to it for as long as they are trying to go on or back, as a post
-- did, but not if they are sent off to one side
local function snagged(freeSideways, extra)
	local o = { capacity = 1 }
	for k, v in pairs(extra or {}) do o[k] = v end
	local w, State, yard = started(o)
	local site = placeSite(w, State, yard, "test", yard.xyz[1] + 1000, yard.xyz[3])
	local snagX, snagZ = yard.xyz[1] + 500, yard.xyz[3]
	local caught, asides, at = 0, 0, {}
	local echo = w.G.Spring.Echo
	w.G.Spring.Echo = function(text, ...)
		if tostring(text):find("steps aside") then asides = asides + 1 end
		return echo(text, ...)
	end
	local function step()
		for id, u in pairs(w.units) do at[id] = { u.x, u.z } end
		w.Step()
		for id, u in pairs(w.units) do
			local was, goal = at[id], u.goal
			if goal and was and u.def.name:find("^folk_") and (was[1] - snagX) ^ 2 + (was[2] - snagZ) ^ 2 < 12 ^ 2
				and not (freeSideways and math.abs(goal.x - was[1]) < math.abs(goal.z - was[2])) then
				u.x, u.z = was[1], was[2]
				caught = caught + 1
			end
		end
	end
	return step, site, yard, State, function() return caught, asides end, w
end

test("folk who get caught on something on the way step aside and carry on, there and back", function()
	local step, site, yard, State, count = snagged(true)
	for _ = 1, 30000 do
		if site.finished then break end
		step()
	end
	local caught, asides = count()
	truthy(caught > 0, "they were caught")
	truthy(asides > 0, "and stepped aside")
	truthy(site.finished, "and the site was built all the same")
	for _ = 1, 3000 do step() end
	State.ForEach(function(o) if o.type == "worker" then truthy(o.idle, "worker " .. o.oid .. " is home again") end end)
end)

test("someone who can't be got out is tried again now and then, not all the time", function()
	local step, _, _, _, count = snagged(false)
	for _ = 1, 6000 do step() end
	local _, asides = count()
	truthy(asides > 4 and asides < 40, asides .. " tries in 6000 frames")
end)

local function slowReports(w)
	local lines = {}
	for _, line in ipairs(w.log) do if line:find("slow delivery:", 1, true) then lines[#lines + 1] = line end end
	return lines
end

test("a long walk at full speed is not reported as a slow delivery", function()
	-- 0.3 elmos a frame (9 a second): 1500 elmos take 5000 frames, but they never stop
	local w, State, yard = started({ capacity = 1, moveSpeed = 0.3 })
	placeSite(w, State, yard, "test", yard.xyz[1] + 1500, yard.xyz[3])
	w.Step(6000)
	eq(#slowReports(w), 0, slowReports(w)[1])
end)

test("folk held up for a long time are reported, with how far they walked and how hungry they were", function()
	local step, _, _, _, _, w = snagged(false, { moveSpeed = 0.4 })
	for _ = 1, 4500 do step() end
	local lines = slowReports(w)
	truthy(#lines > 0, "reported")
	truthy(lines[1]:find("walked %d+ elmos in that") and lines[1]:find("hunger %d"), lines[1])
end)

test("someone who got nowhere has what is round them logged, a few times at most", function()
	local step, _, _, _, _, w = snagged(false)
	for _ = 1, 20000 do step() end
	local ground, broken, asides = 0, 0, 0
	for _, line in ipairs(w.log) do
		if line:find("stuck: ground here", 1, true) then ground = ground + 1 end
		if line:find("could not be found out", 1, true) then broken = broken + 1 end
		if line:find("steps aside", 1, true) then asides = asides + 1 end
	end
	truthy(asides > 3, "they got nowhere " .. asides .. " times")
	truthy(ground >= 1 and ground <= 3, ground .. " reports of the surroundings (one unit: three at most)")
	eq(broken, 0, "and nothing the stub engine lacks broke it")
end)

test("nobody steps aside while all is well", function()
	local w, State, yard = started({ capacity = 1 })
	local asides, echo = 0, w.G.Spring.Echo
	w.G.Spring.Echo = function(text, ...)
		if tostring(text):find("steps aside") then asides = asides + 1 end
		return echo(text, ...)
	end
	local site = placeSite(w, State, yard, "test", 1800, 1800)
	w.StepUntil(function() return site.finished end, 20000, "built")
	w.Step(1500)
	eq(asides, 0)
end)

test("dev commands: sites lists what a site still needs", function()
	local w, State, yard = started({ capacity = 1 })
	local _, none = w.Command("sites")
	truthy(none[1]:find("no construction sites"))
	placeSite(w, State, yard, "mixedtest", 1200, 1200)
	local _, replies = w.Command("sites")
	truthy(replies[1]:find("mixedtest") and replies[1]:find("bricks=6") and replies[1]:find("timber=5") and replies[1]:find("carriers 2/2"), replies[1])
end)

test("dev commands refuse without cheats, and ignore other messages", function()
	local w, State, yard = started()
	w.cheats = false
	truthy(w.Command("give bricks 50"):find("need /cheat"))
	eq(yard.resources.bricks, 100)
	w.callAll("RecvLuaMsg", "something else entirely", 0) -- not ours: no reply, no error
end)

test("a unit placed finished that the engine returns as a site is completed", function()
	local w, State = started()
	w.createAsSite = true -- the engine makes every unit a building site
	local yard = State.classes.yard:Begin("log_buildersyard", 3000, 0, 3000, 0, true)
	w.createAsSite = nil
	truthy(yard.finished)
	truthy(not w.units[yard.unitID].building, "the unit stands finished")
end)

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
