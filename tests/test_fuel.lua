-- Fires: what homes and the bakehouse burn, and what the cold does.
-- From the repo root:  texlua tests/test_fuel.lua
local H = dofile("tests/harness.lua")
local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function truthy(v, msg) if not v then error(msg or "expected truthy", 2) end end

local FIRE = 3750 -- frames that a bundle lasts a home
local function started(opts)
	opts = opts or {}
	if opts.fuel == nil then opts.fuel = true end
	opts.capacity = opts.capacity or 1
	local w = H.New(opts)
	w.Start()
	return w, w.G.GG.State
end
local function home(w, x, z)
	local h = w.G.GG.State.classes.home:Begin("cottage", x or 1600, 0, z or 1600, 0, true)
	h:MoveIn(); h.resources.bread = 6
	return h
end
local function store(w, goods, n)
	local s = w.G.GG.State.classes.warehouse:Begin("warehouse", 1700, 0, 1750, 0, true)
	s.resources[goods] = n
	return s
end

test("a home burns a bundle at a time, for the household", function()
	local w = started()
	local h = home(w); h.resources.firewood = 3
	w.Step(FIRE + 20); eq(h:Stock("firewood"), 2, "one for two residents"); eq(h.cold, 0)
	truthy(table.concat(h:InfoLines(), "\n"):find("~bar|Warm. Fire|0.9"), h:InfoLines()[2])
	local empty = w.G.GG.State.classes.home:Begin("cottage", 2200, 0, 2200, 0, true)
	empty.resources.firewood = 3; for _ = 1, 800 do empty:Tick() end; eq(empty:Stock("firewood"), 3, "nobody home, no fire")
end)

test("a row of several households burns more, but gets cold no faster", function()
	local w = started()
	w.def.cottage.customParams.fires = "2"
	local h = home(w); eq(h.fires, 2); h.resources.firewood = 4
	w.Step(FIRE + 20); eq(h:Stock("firewood"), 2, "two while another home burns one"); eq(h.cold, 0)
	h.resources.firewood = 0; w.Step(FIRE / 2 + 20); eq(h.cold, 1, "out")
	w.Step(FIRE / 2 + 20); eq(h.cold, 1, "no colder yet"); w.Step(FIRE / 2 + 20); eq(h.cold, 2)
end)

test("with nothing to burn it gets colder, and fewer are drawn to the town; and warm again", function()
	local w = started()
	local D = w.G.GG.Desirability
	eq(D.Value(), 1)
	local h = home(w)
	w.Step(FIRE + 20); eq(h.cold, 1); truthy(D.Value() < 1)
	w.Step(FIRE * 4); eq(h.cold, 3, "and no colder"); eq(D.Value(), 0.5)
	truthy(table.concat(h:InfoLines(), "\n"):find("Freezing. Fire|0.00"))
	local other = home(w, 2200, 2200); eq(D.Value(), 0.75, "by how cold they are on average")
	h.resources.firewood = 4
	w.Step(20); eq(h.cold, 2, "lit as soon as there is something to burn"); eq(h:Stock("firewood"), 3)
	w.Step(FIRE * 2 + 40); eq(h.cold, 0)
	truthy(h.residents)
end)

test("its script is told what is burning, for the chimney to smoke", function()
	local w = started()
	local h, told = home(w), nil
	h.resources.firewood = 1
	w.scripts[h.unitID] = { SetFire = function(goods) told = goods end }
	w.Step(20); eq(told, "firewood")
	w.Step(FIRE * 2 + 20); eq(told, false, "it went out")
	h.resources.firewood = 2; w.Step(20); eq(told, "firewood", "lit again")
	local empty = w.G.GG.State.classes.home:Begin("cottage", 2200, 0, 2200, 0, true)
	local other; w.scripts[empty.unitID] = { SetFire = function(goods) other = goods end }
	empty:Tick(); eq(other, false, "nobody home, no fire")
end)

test("a cottage keeps its look through a save and a load, and its script is told", function()
	local w = started()
	local h = home(w); truthy(h.look and h.look.door and h.look.porch, "it has one from the start")
	h.look.door, h.look.stack = "blue", "none"
	truthy(w.G.GG.SaveLoad.Restore(w.G.GG.SaveLoad.Capture())); w.Step(5)
	local again; w.G.GG.State.ForEach(function(o) if o.defName == "cottage" and o.xyz[1] == h.xyz[1] and o.xyz[3] == h.xyz[3] then again = o end end)
	eq(again.look.door, "blue"); eq(again.look.stack, "none")
	local told; w.scripts[again.unitID] = { Dress = function(look) told = look end }
	again:OnLoad(); eq(told.door, "blue"); eq(told.gable, again.look.gable)
	eq(store(w, "bread", 1).look, nil, "a warehouse has none")
end)

test("the housekeeper fetches fuel and bread, whichever is shorter", function()
	local w = started()
	local s = store(w, "firewood", 50); s.resources.bread = 50
	local h = home(w); h.resources.bread = 0
	w.StepUntil(function() return h:Stock("bread") >= 4 and h:Stock("firewood") >= 3 end, 6000, "some of both")
	h.resources.bread, h.resources.firewood = 6, 0
	eq(h:Wants()[1].goods, "firewood"); h.resources.bread, h.resources.firewood = 1, 4; eq(h:Wants()[1].goods, "bread")
	-- with no housekeeper someone with no job goes, for either
	local keeper = w.G.GG.State.Get((next(h.workers))); w.G.Spring.DestroyUnit(keeper.unitID)
	h.resources.bread, h.resources.firewood = 6, 0
	for oid in pairs(h.residents) do local r = w.G.GG.State.Get(oid); if r then truthy(not r.workplaceOid or r.workplaceOid == h.oid) end end
	w.StepUntil(function() return h:Stock("firewood") >= 2 end, 6000, "firewood")
end)

test("the bakehouse bakes nothing without fuel, and a bundle does several batches", function()
	local w, State = started()
	local b = State.classes.producer:Begin("bakehouse", 1600, 0, 1600, 0, true)
	eq(b.maxWorkers, 3)
	for i = 1, 3 do b:AssignWorker(State.classes.worker:Begin(1600 + 20 * i, 0, 1660)) end
	b.resources.flour = 6
	w.Step(1500); eq(b:Stock("bread"), 0); truthy(table.concat(b:InfoLines(), "\n"):find("no fuel for the fire"))
	b.resources.firewood = 1
	w.StepUntil(function() return b:Stock("bread") == 4 end, 3000, "two batches")
	w.Step(1500); eq(b:Stock("bread"), 4, "and the fire is out"); eq(b:Stock("firewood"), 0); eq(b:Stock("flour"), 4)
	local s = store(w, "firewood", 50)
	w.StepUntil(function() return b:Stock("bread") + s:Stock("bread") == 6 end, 6000, "they fetch some")
	-- one baker alone sees to flour as well as the fire
	b.resources.bread, b.resources.flour, b.resources.firewood = 0, 0, 4; s.resources.flour = 50
	while b.workerCount > 1 do w.G.Spring.DestroyUnit(State.UnitOf((next(b.workers)))) end
	w.StepUntil(function() return b:Stock("bread") >= 4 end, 9000, "bread")
end)

test("a game from before there were fires: room for fuel, and a full store of it", function()
	local old, OldState = started({ fuel = false })
	home(old); OldState.classes.producer:Begin("bakehouse", 1200, 0, 1700, 0, true)
	local text = old.G.GG.SaveLoad.Capture()
	local w, State = started()
	truthy(w.G.GG.SaveLoad.Restore(text))
	local seen = 0
	State.ForEach(function(o)
		if o.defName == "cottage" or o.defName == "bakehouse" then
			seen = seen + 1
			eq(o:Capacity("firewood"), 4); eq(o:Stock("firewood"), 4)
		end
	end)
	eq(seen, 2)
	-- but one saved since then keeps what it had
	State.ForEach(function(o) if o.defName == "cottage" then o.resources.firewood = 1; o.cold = 2 end end)
	truthy(w.G.GG.SaveLoad.Restore(w.G.GG.SaveLoad.Capture()))
	State.ForEach(function(o) if o.defName == "cottage" then eq(o:Stock("firewood"), 1); eq(o.cold, 2) end end)
end)

test("the starting town has wood by its fires, and new homes have none", function()
	local w, State = started({ start = "town" })
	State.ForEach(function(o)
		if o.type == "home" or o.defName == "bakehouse" then eq(o:Stock("firewood"), o:Capacity("firewood"), o.defName) end
	end)
	eq(State.classes.home:Begin("cottage", 2600, 0, 2600, 0, true):Stock("firewood"), 0)
end)

print(("fuel: %d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
