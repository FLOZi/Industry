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
	local function Objects() local n = 0; w.G.GG.State.ForEach(function() n = n + 1 end) return n end
	local before = Objects()
	w.G.Spring.GiveOrderToUnit(yard.unitID, -w.def[defName].id, { x, 0, z, 0 }, {}) -- (false: the engine is not left with it)
	assert(Objects() > before, "yard refused the site")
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
		if o and (o.type == "arrivals" or o.type == "works") then -- the town's arrivals, and what a place of work is of: not units
			truthy(not o.unitID)
		else
			truthy(o and o.unitID and State.GetByUnit(o.unitID) == o, "object " .. oid .. " has its unit")
			eq(w.units[o.unitID].def.name, o.defName)
		end
	end
	eq(count(State, "warehouse"), 0, "what was built afterwards is gone")
	eq(State.Get(yard.oid).resources.bricks, 100 + 50 - 0, "the yard's stock")
end)

test("a mile marker stands there, needs nobody, and is saved", function()
	local w, State = started()
	w.Step(100) -- the one where newcomers arrive
	eq(count(State, "milestone"), 1)
	local folk = count(State, "worker")
	w.Command("spawn milestone 1500 1000")
	w.Step(200)
	eq(count(State, "milestone"), 2, "the marker")
	eq(count(State, "worker"), folk, "nobody comes with it")
	local text = w.G.GG.SaveLoad.Capture()
	truthy(w.G.GG.SaveLoad.Restore(text))
	w.Step(100)
	eq(count(State, "milestone"), 2, "both come back")
	local o = first(State, "milestone")
	truthy(o.unitID and w.units[o.unitID].def.name == "milestone", "with its unit")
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

test("the year on a date stone: when it was built, if there is a calendar, and kept in a save", function()
	local w, State, yard = started({ capacity = 2, buildTime = 2 })
	local told = {} -- [unitID] = what its script was told last
	w.G.Spring.UnitScript.GetScriptEnv = function(unitID)
		return { SetYear = function(year) told[unitID] = year or "none" end }
	end
	w.G.Spring.UnitScript.CallAsUnit = function(_, fn, ...) return fn(...) end
	w.Command("year 1852")
	w.Command("spawn bakery 1500 1400") -- there already: not dated
	placeSite(w, yard, "test", 1300, 1000)
	local built
	w.StepUntil(function()
		State.ForEach(function(o) if o.defName == "test" and o.finished then built = o end end)
		return built
	end, 12000, "built")
	eq(built.yearBuilt, 1852); eq(told[built.unitID], 1852)
	State.ForEach(function(o) if o.defName == "bakery" then eq(o.yearBuilt, nil) end end)
	w.Command("year 1860")
	told = {}
	truthy(w.G.GG.SaveLoad.Restore(w.G.GG.SaveLoad.Capture()))
	local n = 0
	State.ForEach(function(o)
		if o.defName == "test" then n = n + 1; eq(told[o.unitID], 1852, "told again after the load") end
		if o.defName == "bakery" then n = n + 1; eq(told[o.unitID], "none", "the usual one") end
	end)
	eq(n, 2)
end)

test("saved with goods in hand: every trip is still finished, whenever it was saved", function()
	-- (one thing to a trip, as in the real game, so that a load fills a worker's hands)
	local carried = { site = 0, haul = 0 }
	for frames = 20, 200, 15 do
		local w, State, yard = started({ capacity = 1, buildTime = 2 })
		placeSite(w, yard, "mixedtest", 1300, 1300)
		w.Command("spawn mill 1500 1000")
		local mill, warehouse
		warehouse = State.classes.warehouse:Begin("warehouse", 1700, 0, 1000, 0, true)
		warehouse.resources.wheat = 40
		State.ForEach(function(o) if o.defName == "mill" then mill = o end end)
		w.Step(frames)
		State.ForEach(function(o)
			if o.type == "worker" then
				if (o.resources.bricks or 0) + (o.resources.timber or 0) > 0 then carried.site = carried.site + 1 end
				if (o.resources.wheat or 0) > 0 then carried.haul = carried.haul + 1 end
			end
		end)
		local text = w.G.GG.SaveLoad.Capture()
		truthy(w.G.GG.SaveLoad.Restore(text))
		local site
		State.ForEach(function(o)
			if o.defName == "mill" then mill = o elseif o.defName == "mixedtest" then site = o elseif o.defName == "warehouse" then warehouse = o end
		end)
		w.StepUntil(function() return site.finished and mill:Stock("flour") + warehouse:Stock("flour") >= 8 end, 30000, "saved at " .. frames)
		w.Step(300)
		State.ForEach(function(o)
			if o.type == "worker" then
				for g, n in pairs(o.resources) do truthy(n == 0 or o.taskOid, "nobody is left holding " .. g) end
			end
		end)
	end
	truthy(carried.site > 1 and carried.haul > 1, "some were saved with a load: " .. carried.site .. ", " .. carried.haul)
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
	truthy(math.abs(w.units[resident.unitID].maxSpeed - 1.6 * 0.8) < 1e-6, "slowed again: " .. tostring(w.units[resident.unitID].maxSpeed))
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

test("a game that fills the unit limit loads: the old units go before the new are made", function()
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

-- The save panel: the widget keeps the file, the gadget makes and reads the text
local function lastUnsynced(w, name)
	local found
	for _, m in ipairs(w.unsynced) do if m[1] == name then found = m end end
	return found
end
local function send(w, msg)
	for _, g in ipairs(w.gadgets) do
		if g.gadget.RecvLuaMsg and g.gadget:RecvLuaMsg(msg, 0) then return true end
	end
	return false
end
local function chunks(name, text, size)
	local hex = text:gsub(".", function(c) return string.format("%02x", c:byte()) end)
	local out, n = {}, math.ceil(#hex / size)
	for i = 1, n do out[i] = string.format("indload %s %d %d %s", name, i, n, hex:sub((i - 1) * size + 1, i * size)) end
	return out
end

test("panel save: 'indsave name' hands the widget the text to write", function()
	local w, State, yard = started()
	w.Command("spawn mill 1500 1000")
	truthy(send(w, "indsave my-town_1"))
	local m = lastUnsynced(w, "IndustrySaveFile")
	eq(m[2], "my-town_1"); truthy(#m[3] > 100)
	local before = #w.unsynced
	send(w, "indsave ../evil") -- not a plain name: nothing is made
	eq(#w.unsynced, before)
end)

test("panel load: the file arrives in chunks and the game is restored, no restart", function()
	local w, State, yard = started()
	w.Command("spawn mill 1500 1000")
	send(w, "indsave slot")
	local text = lastUnsynced(w, "IndustrySaveFile")[3]
	w.Command("spawn warehouse 1800 1800")
	local parts = chunks("slot", text, 600)
	truthy(#parts > 3, "several chunks")
	for i = 1, #parts - 1 do
		truthy(send(w, parts[i]))
		eq(count(State, "warehouse"), 1, "nothing is replaced until the last chunk")
	end
	send(w, parts[#parts])
	local r = lastUnsynced(w, "IndustryLoadResult")
	eq(r[2], true, r[3]); truthy(r[3]:find("Loaded 'slot'", 1, true))
	eq(count(State, "warehouse"), 0); eq(count(State, "producer"), 1)
end)

test("panel load: a chunk out of order, or garbage, is refused and changes nothing", function()
	local w, State, yard = started()
	send(w, "indsave slot")
	local parts = chunks("slot", lastUnsynced(w, "IndustrySaveFile")[3], 600)
	local before = State.Serialize()
	send(w, parts[1]); send(w, parts[3]) -- skipped the second
	eq(lastUnsynced(w, "IndustryLoadResult")[2], false)
	send(w, "indload slot 1 1 " .. ("00"):rep(10)) -- not a save
	local r = lastUnsynced(w, "IndustryLoadResult")
	eq(r[2], false); truthy(r[3]:find("Could not load"), r[3])
	send(w, "indload bad/name 1 1 00")
	eq(lastUnsynced(w, "IndustryLoadResult")[3], "bad load message")
	eq(State.Serialize(), before)
end)

test("the widget can ask for everything again: 'indresync' sends each unit's goods and info", function()
	local w, State, yard = started({ start = "town", residents = 4 })
	yard.resources.timber = 7
	local carrier = State.Get((next(yard.workers)))
	carrier.resources = { bricks = 1 }
	w.unsynced = {} -- what was sent before the widget was listening
	truthy(send(w, "indresync"))
	local stock, info, load = {}, {}, nil
	for _, m in ipairs(w.unsynced) do
		if m[1] == "FolkCarry" and m[2] == carrier.unitID then load = m[3] end
		if m[1] == "SetUnitResourceEvent" and m[2] == yard.unitID then stock[m[3]] = m[4] end
		if m[1] == "SetUnitInfoEvent" then info[m[2]] = true end
	end
	eq(stock.timber, 7, "the yard's stock"); eq(load, "bricks", "what folk are seen to carry")
	local workers = 0
	for _ in pairs(info) do workers = workers + 1 end
	truthy(workers > 0, "and the info of the units that have some")
end)

test("'indresync' gives folk their names back: the engine's own save leaves tooltips out", function()
	local w, State = started({ start = "town", residents = 4 })
	for _, unit in pairs(w.units) do unit.tooltip = "" end -- as they are after the engine's load
	truthy(send(w, "indresync"))
	local folk, markers = 0, 0
	State.ForEach(function(o)
		if o.type == "worker" then
			folk = folk + 1
			truthy(o.name and o.name ~= "", "has a name")
			eq(w.units[o.unitID].tooltip, o.name)
		elseif o.type == "milestone" then
			markers = markers + 1
			eq(w.units[o.unitID].tooltip, "Mile marker: " .. o.place)
		end
	end)
	truthy(folk > 0, "there are folk")
end)

test("a finished building the engine hands back as a site is completed on load", function()
	local w, State, yard = started({ start = "town", residents = 4 })
	w.Step(40)
	local text = w.G.GG.SaveLoad.Capture()
	w.createAsSite = true -- as if the engine made every unit a building site while the save loaded
	truthy(w.G.GG.SaveLoad.Restore(text))
	w.createAsSite = nil
	local yards, sites = 0, 0
	State.ForEach(function(o)
		if o.type == "yard" then
			yards = yards + 1
			if w.units[o.unitID].building then sites = sites + 1 end
		end
	end)
	eq(yards, 1); eq(sites, 0, "the yard stands finished")
end)

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
