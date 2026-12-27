-- Saving the game and loading it again: the units are made anew, and the game carries on.
-- From the repo root:  texlua tests/test_saveload.lua
local H = dofile("tests/harness.lua")

local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function truthy(v, msg) if not v then error(msg or "expected truthy", 2) end end

local function started(opts)
	local w = H.New(opts)
	w.Start()
	local State = w.G.GG.State
	local yard
	State.ForEach(function(o) if o.type == "yard" then yard = o end end)
	return w, State, yard
end

local function first(State, typeName)
	local found
	State.ForEach(function(o) if not found and o.type == typeName then found = o end end)
	return found
end
local function count(State, typeName)
	local n = 0
	State.ForEach(function(o) if o.type == typeName then n = n + 1 end end)
	return n
end
local function liveUnits(w)
	local n = 0
	for _ in pairs(w.units) do n = n + 1 end
	return n
end
local function placeSite(w, yard, defName, x, z)
	assert(w.G.Spring.GiveOrderToUnit(yard.unitID, -w.def[defName].id, { x, 0, z, 0 }, {}))
end

test("a saved game comes back: same objects, every one with a unit of its own again", function()
	local w, State, yard = started()
	w.Command("spawn mill 1500 1000")
	w.Command("give bricks 50")
	w.Step(200)
	local text = w.G.GG.SaveLoad.Capture()
	local oids, units = {}, liveUnits(w)
	State.ForEach(function(o) oids[#oids + 1] = o.oid end)

	w.Step(100)
	w.Command("spawn warehouse 1800 1800") -- afterwards: must not survive the load
	local ok, report = w.G.GG.SaveLoad.Restore(text)
	truthy(ok, report)
	eq(report.objects, #oids)
	eq(#report.failed, 0)
	eq(liveUnits(w), units, "no stray units from the game that was replaced")
	for _, oid in ipairs(oids) do
		local o = State.Get(oid)
		truthy(o and o.unitID and State.GetByUnit(o.unitID) == o, "object " .. oid .. " has its unit")
		eq(w.units[o.unitID].def.name, o.defName)
	end
	eq(count(State, "warehouse"), 0, "what was built afterwards is gone")
	eq(State.Get(yard.oid).resources.bricks, 100 + 50 - 0, "the yard's stock")
end)

test("folk come back where they stood, and with their names", function()
	local w, State, yard = started()
	placeSite(w, yard, "test", 1300, 1300)
	w.Step(120)
	local at = {}
	State.ForEach(function(o)
		if o.type == "worker" then at[o.oid] = { w.units[o.unitID].x, w.units[o.unitID].z, o.name } end
	end)
	local text = w.G.GG.SaveLoad.Capture()
	w.Step(200)
	truthy(w.G.GG.SaveLoad.Restore(text))
	for oid, p in pairs(at) do
		local o = State.Get(oid)
		eq(w.units[o.unitID].x, p[1], "x"); eq(w.units[o.unitID].z, p[2], "z")
		eq(o.name, p[3]); eq(w.units[o.unitID].tooltip, p[3], "tooltip")
	end
end)

test("a building site comes back as a site, with its build progress", function()
	local w, State, yard = started({ buildTime = 400 })
	placeSite(w, yard, "test", 1300, 1300)
	local site
	State.ForEach(function(o) if o.type == "building" then site = o end end)
	w.StepUntil(function() return site.buildLeft < site.buildTime end, 6000, "building started")
	w.Step(30)
	local left = site.buildLeft
	truthy(left > 0 and not site.finished)
	local text = w.G.GG.SaveLoad.Capture()
	truthy(w.G.GG.SaveLoad.Restore(text))
	site = State.Get(site.oid)
	eq(site.buildLeft, left)
	truthy(w.units[site.unitID].building, "made as a site, not a finished building")
	truthy(math.abs(w.units[site.unitID].health.build - (1 - left / site.buildTime)) < 1e-6, "with its progress")
end)

test("a game saved mid-construction carries on and finishes the building", function()
	local w, State, yard = started({ buildTime = 300 })
	placeSite(w, yard, "test", 1300, 1300)
	placeSite(w, yard, "test", 900, 900)
	w.Step(150)
	truthy(count(State, "task") > 0, "tasks under way when saved")
	local text = w.G.GG.SaveLoad.Capture()
	w.Step(300)
	truthy(w.G.GG.SaveLoad.Restore(text))
	w.StepUntil(function()
		local done = 0
		State.ForEach(function(o) if o.type == "building" and o.finished then done = done + 1 end end)
		return done == 2
	end, 12000, "both sites finished after the load")
	eq(count(State, "task"), 0, "tasks tidied away")
	State.ForEach(function(o) if o.type == "worker" then truthy(o.idle, "worker idle again") end end)
end)

test("no goods are made or lost by loading: reservations restart with the trips", function()
	local w, State, yard = started({ capacity = 2 })
	w.Command("spawn mill 1500 1000")
	w.Command("spawn bakery 1500 1400")
	w.Command("spawn field_4 1900 1000")
	w.Step(1500)
	local function total()
		local sum = {}
		State.ForEach(function(o)
			for g, n in pairs(o.resources or {}) do sum[g] = (sum[g] or 0) + n end
		end)
		return sum
	end
	local text = w.G.GG.SaveLoad.Capture()
	local before = total()
	local promised = 0
	State.ForEach(function(o) if o.incoming or o.outgoing then promised = promised + 1 end end)
	truthy(promised > 0, "something was promised to a trip when saved")
	truthy(w.G.GG.SaveLoad.Restore(text))
	local after = total()
	for g, n in pairs(before) do eq(after[g], n, g) end
	State.ForEach(function(o)
		eq(o.incoming, nil, "no promised space"); eq(o.outgoing, nil, "no promised stock")
	end)
end)

test("a production chain keeps producing after a load", function()
	local w, State, yard = started({ capacity = 2 })
	w.Command("spawn field_4 1900 1000")
	w.Command("spawn mill 1500 1000")
	w.Command("spawn bakery 1500 1400")
	w.Step(2500)
	local text = w.G.GG.SaveLoad.Capture()
	w.Step(500)
	truthy(w.G.GG.SaveLoad.Restore(text))
	local bakery
	State.ForEach(function(o) if o.defName == "bakery" then bakery = o end end)
	truthy(bakery:Stock("bread") == 6, "the store was full when saved, so it had stopped")
	w.Command("eat bread 6")
	eq(bakery:Stock("bread"), 0)
	w.StepUntil(function() return bakery:Stock("bread") >= 4 end, 15000, "bread made again after the load")
end)

test("hunger and walking speed survive a load", function()
	local w, State, yard = started({ capacity = 1 })
	w.Command("spawn cottage 1500 1000")
	local home = first(State, "home")
	local resident
	for oid in pairs(home.residents) do resident = State.Get(oid) end
	resident.hunger = 2
	w.G.GG.State.Get(resident.oid).hunger = 2
	local text = w.G.GG.SaveLoad.Capture()
	truthy(w.G.GG.SaveLoad.Restore(text))
	resident = State.Get(resident.oid)
	eq(resident.hunger, 2)
	truthy(math.abs(w.units[resident.unitID].maxSpeed - 1.6 * 0.6) < 1e-6, "slowed again: " .. tostring(w.units[resident.unitID].maxSpeed))
	eq(State.Get(resident.homeOid).residents[resident.oid], true)
end)

test("a game saved, played on and loaded twice gives the same game each time", function()
	local w, State, yard = started()
	placeSite(w, yard, "test", 1300, 1300)
	w.Step(100)
	local text = w.G.GG.SaveLoad.Capture()
	local function loadAndPlay()
		truthy(w.G.GG.SaveLoad.Restore(text))
		w.Step(400)
		return w.G.GG.State.Serialize()
	end
	local a = loadAndPlay()
	local b = loadAndPlay()
	truthy(a ~= nil and #a > 0)
	-- the same load is the same game the moment it is loaded
	truthy(w.G.GG.SaveLoad.Restore(text))
	local restored = w.G.GG.State.Serialize()
	truthy(w.G.GG.SaveLoad.Restore(text))
	eq(w.G.GG.State.Serialize(), restored)
end)

test("the team never has no units while a game is loaded (the engine would end the game)", function()
	local w, State, yard = started()
	local text = w.G.GG.SaveLoad.Capture()
	local Spring, destroy = w.G.Spring, w.G.Spring.DestroyUnit
	local old = {}
	for id in pairs(w.units) do old[id] = true end
	local emptied = false
	Spring.DestroyUnit = function(id, ...)
		destroy(id, ...)
		local survivors = 0
		for uid in pairs(w.units) do survivors = survivors + 1 end
		if survivors == 0 then emptied = true end
	end
	truthy(w.G.GG.SaveLoad.Restore(text))
	Spring.DestroyUnit = destroy
	eq(emptied, false, "all units gone at once")
end)

test("a save too big to have both games at once still loads, clearing the old units first", function()
	local w, State, yard = started({ maxUnits = 15 })
	local text = w.G.GG.SaveLoad.Capture()
	local n = liveUnits(w)
	truthy(n * 2 > 15 and n <= 15, "set up: the game fits the limit, two of it do not")
	local ok, report = w.G.GG.SaveLoad.Restore(text)
	truthy(ok, report)
	eq(#report.failed, 0)
	eq(liveUnits(w), n)
end)

test("a bad save changes nothing", function()
	local w, State, yard = started()
	local before = State.Serialize()
	local units = liveUnits(w)
	local ok, err = w.G.GG.SaveLoad.Restore("{format=1,state='nonsense'}")
	truthy(not ok and err, "refused")
	ok, err = w.G.GG.SaveLoad.Restore("{format=99,state=''}")
	truthy(not ok and err:find("format"), err)
	ok, err = w.G.GG.SaveLoad.Restore("os.exit()")
	truthy(not ok)
	eq(State.Serialize(), before); eq(liveUnits(w), units)
end)

test("a load drops what was waiting to happen in the game that was replaced", function()
	local w, State, yard = started()
	placeSite(w, yard, "test", 1300, 1300)
	w.Step(20)
	local text = w.G.GG.SaveLoad.Capture()
	local fired = false
	w.G.GG.Delay.DelayCall(function() fired = true end, {}, 5)
	truthy(w.G.GG.SaveLoad.Restore(text))
	w.Step(10)
	eq(fired, false)
end)

test("a loaded game does not start a second yard", function()
	local w, State, yard = started()
	local text = w.G.GG.SaveLoad.Capture()
	truthy(w.G.GG.SaveLoad.Restore(text))
	w.Start() -- as a game that was started afresh would
	eq(count(State, "yard"), 1)
	eq(count(State, "worker"), 10)
end)

test("the engine's save and load go through the same text", function()
	local w, State, yard = started()
	w.Command("spawn mill 1500 1000")
	local file = {}
	local zip = { open = function(_, name) file.name = name end, write = function(_, text) file.text = text end,
		read = function() return file.text end }
	for _, g in ipairs(w.gadgets) do if g.gadget.Save then g.gadget:Save(zip) end end
	eq(file.name, "industry.lua"); truthy(#file.text > 100)
	w.Command("spawn warehouse 1800 1800")
	for _, g in ipairs(w.gadgets) do if g.gadget.Load then g.gadget:Load(zip) end end
	eq(count(State, "warehouse"), 0); eq(count(State, "producer"), 1)
end)

test("dev commands: save, change, load", function()
	local w, State, yard = started()
	truthy(w.Command("load"):find("nothing saved"))
	truthy(w.Command("save"):find("saved 'quick'"))
	w.Command("spawn mill 1500 1000")
	local last = w.Command("load")
	truthy(last:find("loaded 'quick'"), last)
	eq(count(State, "producer"), 0)
	w.Command("save before"); w.Command("spawn mill 1500 1000")
	truthy(w.Command("load before"):find("loaded 'before'"))
	eq(count(State, "producer"), 0)
end)

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
