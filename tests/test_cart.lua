-- The yard's hand cart: its porter brings several loads at once: two, in these tests.
-- From the repo root:  texlua tests/test_cart.lua
local H = dofile("tests/harness.lua")
local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function truthy(v, msg) if not v then error(msg or "expected truthy", 2) end end

-- The yard with `folk` workers, full but for its timber, and a warehouse with `inWarehouse` timber. A usual load of timber is 1
local function started(folk, timber, inWarehouse)
	local w = H.New({ capacity = 1 }); w.Start()
	local State = w.G.GG.State
	local yard
	State.ForEach(function(o) if o.type == "yard" then yard = o end end)
	local oids = {}
	for oid in pairs(yard.workers) do oids[#oids + 1] = oid end
	table.sort(oids)
	for i = folk + 1, #oids do w.G.Spring.DestroyUnit(State.Get(oids[i]).unitID) end
	yard.resources.bricks, yard.resources.timber = 100, timber
	local warehouse = State.classes.warehouse:Begin("warehouse", 1400, 0, 1000, 0, true)
	warehouse.resources.timber = inWarehouse or 90
	return w, State, yard, warehouse
end
local function carter(State)
	local found
	State.ForEach(function(o) if o.type == "worker" and o.cart then truthy(not found, "two with the cart"); found = o end end)
	return found
end
local function out(w, State, yard)
	w.StepUntil(function() return carter(State) and yard:Incoming("timber") > 0 end, 2000, "he sets out")
	return carter(State)
end
local function laden(w, State, yard)
	local man = out(w, State, yard)
	w.StepUntil(function() return man:Stock("timber") > 0 end, 5000, "he loads up")
	return man
end
local function timberInAll(State)
	local n = 0
	State.ForEach(function(o) if o.Stock then n = n + o:Stock("timber") end end)
	return n
end
local function nothingPromised(State)
	State.ForEach(function(o)
		if o.Stock then eq(o:Incoming("timber"), 0, "incoming"); eq(o:Outgoing("timber"), 0, "outgoing") end
	end)
end
-- what gfx_carried.lua was last told of someone
local function shown(w, unitID)
	for i = #w.unsynced, 1, -1 do
		local m = w.unsynced[i]
		if m[1] == "FolkCarry" and m[2] == unitID then return m[3], m[4], m[5] end
	end
end

test("the porter has it out and back, and brings two loads", function()
	local w, State, yard, warehouse = started(3, 98)
	truthy(yard:CartIn())
	local man = out(w, State, yard)
	eq(man.oid, yard.porterOid); eq(man.cart, true); eq(yard:CartIn(), false)
	eq(yard:Incoming("timber"), 2); eq(warehouse:Outgoing("timber"), 2); eq(warehouse:Available("timber"), 88)
	local load, amount, cart = shown(w, man.unitID)
	eq(load, nil); eq(amount, nil); eq(cart, true, "an empty cart is seen")
	laden(w, State, yard)
	eq(man:Stock("timber"), 2); eq(warehouse:Stock("timber"), 88); eq(warehouse:Outgoing("timber"), 0)
	load, amount, cart = shown(w, man.unitID)
	eq(load, "timber"); eq(amount, 2); eq(cart, true)
	w.StepUntil(function() return yard:Stock("timber") == 100 end, 5000, "home")
	eq(man.cart, nil); eq(man:Capacity("timber"), 1, "as before"); truthy(yard:CartIn())
	load, amount, cart = shown(w, man.unitID)
	eq(load, nil); eq(cart, nil)
	w.Step(300); nothingPromised(State); truthy(yard.idleWorkers[man.oid])
end)

test("no more than there is, nor than there is room for", function()
	local w, State, yard, warehouse = started(3, 50, 1)
	out(w, State, yard); eq(yard:Incoming("timber"), 1); eq(warehouse:Outgoing("timber"), 1)
	w.StepUntil(function() return yard:Stock("timber") == 51 end, 5000, "home"); w.Step(300)
	nothingPromised(State); truthy(yard:CartIn())
	w, State, yard = started(3, 50)
	yard.stores.timber = 51
	out(w, State, yard); eq(yard:Incoming("timber"), 1)
	w.StepUntil(function() return yard:Stock("timber") == 51 end, 5000, "home"); w.Step(300)
	nothingPromised(State)
end)

test("the only worker of a yard has it too, when he is sent as porter", function()
	local w, State, yard = started(1, 98)
	local man = laden(w, State, yard)
	eq(yard.porterOid, nil); eq(man:Stock("timber"), 2)
	w.StepUntil(function() return yard:Stock("timber") == 100 end, 5000, "home")
	eq(man.cart, nil)
end)

test("those who help him out, and builders, carry as ever", function()
	local w, State, yard = started(3, 0)
	local helped
	for _ = 1, 150 do
		w.Step(10)
		State.ForEach(function(o)
			local task = o.type == "worker" and State.Get(o.taskOid)
			if task and o.oid ~= yard.porterOid then
				helped = helped or task.helpsYardOid ~= nil
				eq(o.cart, nil); truthy(o:Stock("timber") <= 1, "a usual load")
			end
		end)
	end
	truthy(helped, "somebody helped")
	w, State, yard = started(3, 100)
	w.Step(30)
	w.G.Spring.GiveOrderToUnit(yard.unitID, -w.G.UnitDefNames.bigtest.id, { 1300, 0, 1300, 0 }, {})
	local carried
	for _ = 1, 100 do
		w.Step(10)
		for oid in pairs(yard.workers) do
			local o = State.Get(oid)
			if oid ~= yard.porterOid then
				carried = carried or o:Stock("bricks") > 0
				eq(o.cart, nil); truthy(o:Stock("bricks") <= 4, "a hod")
			end
		end
	end
	truthy(carried, "the builders carried bricks")
end)

test("if he dies the cart is the next porter's, and nothing stays promised", function()
	for _, stage in ipairs({ out, laden }) do
		local w, State, yard, warehouse = started(3, 98, 2)
		local man = stage(w, State, yard)
		local load = man:Stock("timber")
		w.G.Spring.DestroyUnit(man.unitID)
		truthy(yard:CartIn()); nothingPromised(State)
		eq(warehouse:Stock("timber"), 2 - load)
		w.Step(1500)
		eq(yard:Stock("timber"), 100 - load, "only what he had with him is lost"); nothingPromised(State)
	end
end)

test("the source goes: before he has his orders, on the way there, and on the way back", function()
	local w, State, yard, warehouse = started(3, 98)
	w.StepUntil(function() return carter(State) end, 2000, "chosen")
	eq(yard:Incoming("timber"), 0, "no orders yet")
	local man = carter(State)
	w.G.Spring.DestroyUnit(warehouse.unitID)
	w.Step(600)
	eq(man.cart, nil); truthy(yard:CartIn()); eq(man.taskOid, nil); truthy(yard.idleWorkers[man.oid]); nothingPromised(State)

	w, State, yard, warehouse = started(3, 98)
	man = out(w, State, yard)
	w.G.Spring.DestroyUnit(warehouse.unitID)
	w.Step(1500)
	eq(man.cart, nil); truthy(yard:CartIn()); truthy(yard.idleWorkers[man.oid]); nothingPromised(State); eq(yard:Stock("timber"), 98)

	w, State, yard, warehouse = started(3, 98)
	man = laden(w, State, yard)
	w.G.Spring.DestroyUnit(warehouse.unitID)
	w.StepUntil(function() return yard:Stock("timber") == 100 end, 5000, "he brings it all the same")
	eq(man.cart, nil); nothingPromised(State)
end)

test("the yard goes: what he had is still his, once, and nothing stays promised", function()
	for _, stage in ipairs({ out, laden }) do
		local w, State, yard, warehouse = started(3, 98)
		local man = stage(w, State, yard)
		local load = man:Stock("timber")
		w.G.Spring.DestroyUnit(yard.unitID)
		w.Step(1500)
		eq(man:Stock("timber"), load); eq(timberInAll(State), 90); nothingPromised(State)
		eq(man:Capacity("timber"), 1)
	end
end)

test("no longer the porter, or working elsewhere: he finishes the errand, and the next porter goes without till then", function()
	for _, stage in ipairs({ out, laden }) do
		local w, State, yard = started(3, 50)
		local man = stage(w, State, yard)
		local mill = w.G.GG.ObjectFactory["producer"]:Begin("mill", 1300, 0, 1300, 0, true)
		yard:UnassignWorker(man.oid); man:Dismissed()
		mill:AssignWorker(man); mill.idleWorkers[man.oid] = nil -- (he is not idle yet)
		local other
		w.StepUntil(function()
			local porter = yard.porterOid ~= man.oid and State.Get(yard.porterOid)
			if porter and porter.taskOid and man.cart then other = true; eq(porter.cart, nil, "there is only one") end
			return man.cart == nil
		end, 5000, "he is done with it")
		truthy(other, "the new porter was out meanwhile")
		eq(man:Stock("timber"), 0); eq(man:Capacity("timber"), 1)
		w.StepUntil(function() return man.taskOid == nil end, 5000, "at his new place")
		truthy(mill.idleWorkers[man.oid]); eq(timberInAll(State), 140)
		w.StepUntil(function() return carter(State) end, 5000, "the new porter has the cart")
		eq(carter(State).oid, yard.porterOid)
	end
end)

test("saved and loaded, on the way there and on the way back", function()
	for _, stage in ipairs({ out, laden }) do
		local w, State, yard, warehouse = started(3, 98)
		local oid = stage(w, State, yard).oid
		truthy(w.G.GG.SaveLoad.Restore(w.G.GG.SaveLoad.Capture()))
		State.ForEach(function(o) if o.type == "yard" then yard = o end end)
		local man = State.Get(oid)
		eq(man.cart, true); eq(yard:CartIn(), false)
		local _, _, cart = shown(w, man.unitID); eq(cart, true, "and it is seen")
		w.StepUntil(function() return yard:Stock("timber") == 100 end, 8000, "home")
		w.Step(300); eq(man.cart, nil); truthy(yard:CartIn()); eq(timberInAll(State), 188); nothingPromised(State)
	end
end)

test("a yard with no cart: as it was", function()
	local w, State, yard = started(3, 98)
	w.G.UnitDefNames.log_buildersyard.customParams.cart = nil
	eq(yard:CartIn(), false)
	w.StepUntil(function() return yard:Incoming("timber") > 0 end, 2000, "he sets out")
	eq(yard:Incoming("timber"), 1); eq(carter(State), nil)
end)

test("the cart decides how he holds his arms, not the goods, nor a tool; and stone is less of a weight in it", function()
	local w, State, yard = started(3, 100)
	w.Step(300)
	local man = State.Get(yard.porterOid)
	local pose, factor
	local UnitScript, MoveCtrl = w.G.Spring.UnitScript, w.G.Spring.MoveCtrl
	local GetScriptEnv = UnitScript.GetScriptEnv
	UnitScript.GetScriptEnv = function(id)
		if id == man.unitID then return { Carry = function(p) pose = p end } end
		return GetScriptEnv(id)
	end
	UnitScript.CallAsUnit = function(_, fn, ...) return fn(...) end
	local carried = w.G.GG.Folk.carried
	local handcart = carried.handcart
	MoveCtrl.SetGroundMoveTypeData = function(id, key, value) if id == man.unitID and key == "maxSpeed" then factor = value end end
	man.resources.stone = 1; man:ShowLoad()
	eq(pose, carried.stone.pose); local slow = factor; truthy(slow, "stone slows him")
	man.resources.stone = 0; man:ShowLoad(); local free = factor; truthy(free > slow)

	yard:LendCart(man)
	carried.handcart = nil; man:ShowLoad(); eq(pose, nil, "until there is such a pose: as before")
	carried.handcart = { pose = "cart" }; man:ShowLoad(); eq(pose, "cart")
	man:Use("hammer", true); eq(pose, "cart"); eq((shown(w, man.unitID)), nil, "no hammer"); man:Use(nil)
	eq(man:Capacity("stone"), 2)
	man:ReceiveResource("stone", 2); eq(pose, "cart"); truthy(factor > slow and factor < free, "on wheels"); truthy(math.abs(factor / free - 0.85) < 0.001)
	man:TransferResource(yard.oid, "stone", 2); eq(pose, nil); eq(factor, free); eq(man.cart, nil)
	carried.handcart = handcart
end)

print(("cart: %d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
