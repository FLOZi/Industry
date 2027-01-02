-- A farm: a laithe house, its fields, and the folk they share (production_fields.lua, production_sites.lua, settlement.lua).
-- From the repo root:  texlua tests/test_farm.lua
local H = dofile("tests/harness.lua")

local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function truthy(v, msg) if not v then error(msg or "expected truthy", 2) end end
local function send(w, msg)
	for _, g in ipairs(w.gadgets) do
		if g.gadget.RecvLuaMsg and g.gadget:RecvLuaMsg(msg, 0) then return end
	end
	error("nobody took " .. msg)
end
local function started()
	local w = H.New({ capacity = 10 }); w.Start()
	local State, yard = w.G.GG.State, nil
	State.ForEach(function(o) if o.type == "yard" then yard = o end end)
	yard:SetPriority(1)
	return w, State, yard, State.classes.home:Begin("laithe_house", 2000, 0, 2000, 0, true)
end
-- A gate ordered from the yard, chosen from `from`'s menu; or nil if it was refused
local function order(w, yard, from, x, z)
	local State, new = w.G.GG.State, nil
	local before = State.Town().nextOid
	if from then send(w, "indanchor " .. from.unitID) end
	w.G.Spring.GiveOrderToUnit(yard.unitID, -w.def.field_gate.id, { x, 0, z, 0 }, {})
	send(w, "indanchor 0")
	State.ForEach(function(o) if o.oid >= before and o.type == "postfield" then new = o end end)
	return new
end
-- A field that is there already, 160 x 160
local function field(w, x, z)
	local classes = w.G.GG.State.classes
	local gate = classes.postfield:Begin("field_gate", x, 0, z, 0, true)
	send(w, "indanchor " .. gate.unitID)
	for _, p in ipairs({ { 160, 0 }, { 160, 160 }, { 0, 160 } }) do classes.fieldpost:Begin("field_post", x + p[1], 0, z + p[2], 0, true) end
	send(w, "indanchor 0")
	truthy(gate.formed)
	return gate
end
local function hire(w, place, n)
	for i = 1, n do place:AssignWorker(w.G.GG.State.classes.worker:Begin(place.xyz[1] + 20, 0, place.xyz[3] - 20 - i)) end
end
local function info(o) return table.concat(o:InfoLines(), "|") end

test("a gate is a part of a farm: near enough, and four at most", function()
	local w, State, yard = started()
	local farm
	State.ForEach(function(o) if o.defName == "laithe_house" then farm = o end end)
	eq(order(w, yard, farm, 2000 + 41 * 16, 2000), nil); truthy(w.Log("too far from the") == 1)
	for i = 1, 4 do
		local gate = order(w, yard, farm, 1700 + i * 100, 2300)
		truthy(gate, "gate " .. i); eq(gate:Farm(), farm)
	end
	eq(order(w, yard, farm, 2200, 2300), nil, "a fifth"); truthy(w.Log("4 field_gate at most") == 1)
	w.G.Spring.DestroyUnit(farm.unitID)
	eq(order(w, yard, nil, 1000, 2600), nil); truthy(w.Log("there is no laithe_house") == 1)
end)

test("the farm has the priority and the places; its housekeeper is not one of them", function()
	local w, State, yard, farm = started()
	local works = w.G.GG.Sites.WorksOf(farm)
	local function param(o, name) return (w.units[o.unitID].rulesParams or {})[name] end
	eq(param(farm, "priority"), nil, "nothing to work at yet")
	farm:MoveIn(); eq(farm.workerCount, 1)
	local a = field(w, 1800, 2300)
	w.Step(40)
	local count, places = works:Staff(); eq(places, 5)
	eq(param(farm, "priority"), 3); eq(param(farm, "switch"), -1); eq(param(a, "priority"), nil); eq(param(a, "switch"), 1)
	truthy(info(farm):find("workers on the farm %d/5"), info(farm))
	local b = field(w, 2100, 2300); eq(select(2, works:Staff()), 7)
	send(w, "indprio " .. farm.unitID .. " up"); eq(b:Priority(), 4)
	send(w, "indprio " .. farm.unitID .. " switch"); eq(farm.off, false)
	send(w, "indprio " .. b.unitID .. " switch"); eq(b.off, true); eq(select(2, works:Staff()), 5)
	eq(farm.workerCount, 1, "she stays at home")
end)

test("fill now at the farm finds someone for its fields, and no more than it has places for", function()
	local w, State, yard, farm = started()
	local a = field(w, 1800, 2300)
	local house = State.classes.home:Begin("cottage", 1500, 0, 1700, 0, true)
	for i = 1, 8 do local f = State.classes.worker:Begin(1500, 0, 1760 + i); f.homeOid = house.oid end
	send(w, "indprio " .. farm.unitID .. " fill"); eq(a.workerCount, 1); eq(farm.workerCount, 0)
	for _ = 1, 6 do send(w, "indprio " .. farm.unitID .. " fill") end
	eq(a.workerCount, 5); truthy(w.replies[#w.replies]:find("whole site has all"), w.replies[#w.replies])
end)

test("they all turn out for the field that is ripe, and go where the next work is", function()
	local w, State, yard, farm = started()
	farm.priority = 0
	local a, b = field(w, 1800, 2300), field(w, 2100, 2300)
	local works = w.G.GG.Sites.WorksOf(farm)
	hire(w, a, 3); hire(w, b, 3); works.priority = 1
	truthy(a:StartCrop(99.5) and b:StartCrop(1))
	local most = 0
	w.StepUntil(function() most = math.max(most, a.workerCount); return a:Stock("wheat") > 20 end, 6000, "cut")
	truthy(most >= 6, "everyone: " .. most)
	w.StepUntil(function() a.resources.wheat = 0; return a.state == 0 end, 30000, "all in")
	b.growth = 100; send(w, "indprio " .. a.unitID .. " switch") -- (or some would stay to sow it)
	w.StepUntil(function() return b.workerCount >= 5 end, 6000, "then the other")
end)

test("one person keeps two fields going: a field is sown though nobody is posted to it", function()
	local w, State, yard, farm = started()
	local a, b = field(w, 1800, 2300), field(w, 2100, 2300)
	w.G.GG.Sites.WorksOf(farm).priority = 1
	yard:SetPriority(5) -- (nobody else comes)
	hire(w, a, 1); truthy(a:StartCrop(1)); eq(b.workerCount, 0)
	w.StepUntil(function() return b.state == 2 end, 60000, "sown")
	eq(a.workerCount + b.workerCount, 1)
end)

test("switched off, a farm's only field lies fallow; on again, it is sown", function()
	local w, State, yard, farm = started()
	local a = field(w, 1800, 2300); hire(w, a, 2)
	send(w, "indprio " .. a.unitID .. " switch"); eq(a.off, true); eq(a.workerCount, 0)
	w.Step(4000); eq(a.off, true); eq(a.state, 0)
	send(w, "indprio " .. a.unitID .. " switch"); hire(w, a, 1)
	w.StepUntil(function() return a.state == 1 end, 3000, "sown")
end)

test("it is all there after a load; and with the house gone its fields are idle", function()
	local w, State, yard, farm = started()
	local a = field(w, 1800, 2300); hire(w, a, 2); w.Step(40)
	truthy(w.G.GG.SaveLoad.Restore(w.G.GG.SaveLoad.Capture())); w.Step(40)
	a, farm = State.Get(a.oid), State.Get(farm.oid)
	eq(a:Farm(), farm); eq(w.G.Spring.GetUnitRulesParam(a.unitID, "anchorUnit"), farm.unitID)
	w.G.Spring.DestroyUnit(farm.unitID); w.Step(3000)
	eq(a:TakesWorkers(), false); eq(a.workerCount, 0); truthy(info(a):find("its farm is gone"))
end)

test("open jobs: a farm offers its places once, and not those of each field", function()
	local w, State, yard, farm = started()
	local before = w.G.GG.Arrivals.Census().jobs
	field(w, 1800, 2300); field(w, 2100, 2300)
	eq(w.G.GG.Arrivals.Census().jobs - before, 7)
end)

print(("farm: %d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
