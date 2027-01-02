-- Newcomers: free beds and open jobs draw folk in from the map edge.
-- From the repo root:  texlua tests/test_arrivals.lua
local H = dofile("tests/harness.lua")

local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function truthy(v, msg) if not v then error(msg or "expected truthy", 2) end end

local function started(opts)
	opts = opts or {}
	opts.residents = opts.residents or 4
	local w = H.New(opts)
	w.Start()
	if opts.start == "town" then w.OldStartJobs() end -- (these fixtures are built on an empty bakehouse: see harness.lua)
	local GG = w.G.GG
	return w, GG.State, GG.Arrivals
end
local function all(State, pred)
	local list = {}
	State.ForEach(function(o) if pred(o) then list[#list + 1] = o end end)
	table.sort(list, function(a, b) return a.oid < b.oid end)
	return list
end
local function folk(State) return all(State, function(o) return o.type == "worker" end) end
-- the town's bakehouse starts with nobody in it: this takes its two jobs off the offer
local function closeBakehouse(State)
	State.ForEach(function(o) if o.defName == "bakehouse" then o:SetPriority(0) end end)
end
-- a finished building, placed as the game's start does: with nobody in it
local function placeBuilding(w, defName, x, z)
	local State = w.G.GG.State
	local class = State.classes[w.G.UnitDefNames[defName].customParams.object]
	return class:Begin(defName, x, 0, z, 0, true)
end

test("a town with nothing on offer draws nobody", function()
	local w, State, Arrivals = started({ start = "yard" })
	local c = Arrivals.Census()
	eq(c.beds, 0); eq(c.jobs, 0, "the yard's ten places are not jobs on offer")
	w.Step(6000)
	eq(#folk(State), 10, "the yard's ten, and no one else")
	eq(Arrivals.Find().total, 0)
end)

test("free beds draw newcomers until they are full, who come in at the map edge", function()
	local w, State, Arrivals = started({ start = "town" })
	local before = #folk(State)
	local home = placeBuilding(w, "cottage", 1800, 1800)
	eq(Arrivals.Census().beds, 4)
	w.StepUntil(function() return #folk(State) > before end, 3000, "someone arrives")
	local first = folk(State)[#folk(State)]
	local x = w.G.Spring.GetUnitPosition(first.unitID)
	truthy(x < 200, "at the west edge, which is the map edge nearest the start: " .. x)
	w.Step(100)
	eq(first.homeOid, home.oid, "who has a bed waiting, so takes it")
	w.Step(9000)
	eq(#folk(State), before + 4, "four beds, four newcomers: then no more come")
	eq(home:ResidentCount(), 4)
	eq(Arrivals.Find().total, 4)
	eq(Arrivals.Census().pull, 0 + Arrivals.Census().freeJobs)
end)

test("open jobs draw newcomers too, but folk without a home do not work", function()
	local w, State, Arrivals = started({ start = "town" })
	closeBakehouse(State)
	local field = all(State, function(o) return o.type == "postfield" end)[1]
	local mill = placeBuilding(w, "mill", 1500, 1000)
	local jobs = mill.maxWorkers + 1 -- and the field has a place free
	eq(Arrivals.Census().jobs, jobs)
	w.Step(9000)
	eq(#folk(State), 12 + jobs, "one for each place, then no more")
	local homeless = all(State, function(o) return o.type == "worker" and not o.homeOid end)
	eq(#homeless, jobs)
	eq(mill.workerCount, 0, "a mill is not worked by folk with nowhere to live")
	eq(field.workerCount, 4)
	-- put the bed right and they settle and take the work
	local home = placeBuilding(w, "cottage", 1800, 1800)
	w.Step(900)
	eq(home:ResidentCount(), jobs, "the three move in")
	eq(home.workerCount, 1, "one of them keeps house")
	eq(mill.workerCount, 2, "the mill is the emptiest, so both others work there")
	eq(field.workerCount, 4, "and the field waits")
end)

test("the starting town's empty bakehouse draws folk, who bake once they have a home", function()
	local w, State, Arrivals = started({ start = "town" })
	local bakehouse = all(State, function(o) return o.defName == "bakehouse" end)[1]
	eq(bakehouse.workerCount, 0)
	eq(Arrivals.Census().freeJobs, 3, "two there and one in the field")
	w.Step(9000)
	eq(#folk(State), 12 + 3)
	eq(bakehouse.workerCount, 0, "nowhere to live yet")
	placeBuilding(w, "cottage", 1800, 1800)
	w.StepUntil(function() return bakehouse.workerCount > 0 end, 3000, "someone to bake")
end)

test("the pull is the larger of free beds and free jobs, less those waiting", function()
	local w, State, Arrivals = started({ start = "town" })
	local base = Arrivals.Census()
	placeBuilding(w, "cottage", 1800, 1800) -- +4 beds
	local c = Arrivals.Census()
	eq(c.beds, base.beds + 4); eq(c.freeBeds, base.freeBeds + 4)
	eq(c.pull, math.max(c.freeBeds, c.freeJobs))
	-- a newcomer already waiting for a bed takes one of them out of the count
	State.classes.worker:Begin(1000, 0, 1000)
	eq(Arrivals.Census().freeBeds, c.freeBeds - 1)
end)

test("the more on offer, the faster they come, up to a limit; desirability scales it", function()
	local w, State, Arrivals = started({ start = "yard" })
	local rate = function(pull) return Arrivals.Rate({ pull = pull }) end
	eq(rate(0), 0)
	truthy(rate(2) > rate(1) and rate(4) > rate(2), "more slots, faster")
	eq(rate(1000), rate(100), "but only up to a limit")
	local plain = rate(2)
	w.G.GG.Desirability.Register("shops", function() return 1 end)
	eq(w.G.GG.Desirability.Value(), 2)
	eq(rate(2), plain * 2, "an attractive town draws them faster")
	w.G.GG.Desirability.Register("shops", function() return -5 end)
	eq(w.G.GG.Desirability.Value(), 0, "never below nothing")
	eq(rate(2), 0)
end)

test("work goes to the other buildings before the yard", function()
	local w, State, Arrivals = started({ start = "town" })
	closeBakehouse(State)
	local field = all(State, function(o) return o.type == "postfield" end)[1]
	local yard = all(State, function(o) return o.type == "yard" end)[1]
	eq(field.workerCount, 4); eq(yard.workerCount, 3)
	local home = placeBuilding(w, "cottage", 1800, 1800)
	w.StepUntil(function() return home:ResidentCount() == 4 end, 9000, "the beds fill")
	w.Step(900)
	eq(field.workerCount, 5, "the field's vacancy is filled first")
	truthy(yard.workerCount > 3, "and the rest go to the yard")
end)

test("where they come in: the map's road if it is listed, else the nearest edge", function()
	local w, State, Arrivals = started({ start = "yard" })
	local x, z = Arrivals.Point()
	eq(x, 64); eq(z, 1000, "level with the start, on the nearest edge (west)")
	local w2, _, Arrivals2 = started({ start = "yard", mapName = "1944_Moro_River_V1" })
	local x2, z2 = Arrivals2.Point()
	eq(x2, 10180); eq(z2, 3256)
	local w3, _, Arrivals3 = started({ start = "yard", mapName = "1944 Moro River V1" })
	eq((Arrivals3.Point()), 10180, "spaces or underscores, it is the same map")
end)

test("newcomers walk to the middle of the town, near the yard", function()
	local w, State, Arrivals = started({ start = "yard" })
	local n = Arrivals.Arrive()
	truthy(n and n.unitID)
	local order = w.units[n.unitID].order
	truthy(order, "ordered somewhere")
	local p = order.params
	truthy(math.abs(p[1] - 1000) <= 100 and math.abs(p[3] - 1000) <= 200, "to the yard: " .. p[1] .. ", " .. p[3])
end)

test("a saved game keeps its arrivals; a game saved before there were any gets them", function()
	local w, State, Arrivals = started({ start = "town" })
	placeBuilding(w, "cottage", 1800, 1800)
	w.StepUntil(function() return Arrivals.Find().total >= 1 end, 3000, "one arrives")
	local total = Arrivals.Find().total
	local text = w.G.GG.SaveLoad.Capture()
	w.Step(600)
	local ok, report = w.G.GG.SaveLoad.Restore(text)
	truthy(ok, report)
	eq(Arrivals.Find().total, total, "the count is back as it was")
	w.Step(9000)
	eq(Arrivals.Find().total, 4, "and it carries on until the home is full")
	-- an older save has no arrivals object at all
	State.Remove(Arrivals.Find().oid)
	w.Step(100)
	truthy(Arrivals.Find(), "made again")
end)

test("dev commands: census says what draws them, arrive brings some at once", function()
	local w, State, Arrivals = started({ start = "town" })
	local _, replies = w.Command("census")
	truthy(replies[1]:find("beds 0 free of 0"), replies[1])
	truthy(replies[1]:find("jobs 3 open"), replies[1])
	truthy(replies[2]:find("1.5 newcomers a minute"), replies[2])
	local before = #folk(State)
	truthy(w.Command("arrive 3"):find("3 newcomers"))
	eq(#folk(State), before + 3)
	eq(Arrivals.Find().total, 3)
end)

test("the UI is told: folk, beds, jobs filled and empty, and who works where", function()
	local w, State, Arrivals = started({ start = "town" })
	w.Step(60)
	local text
	for _, m in ipairs(w.unsynced) do if m[1] == "SetTownCensusEvent" then text = m[2] end end
	eq(text, "folk=12;beds=0;filled=12;empty=10;jobless=0;homeless=0|cottage=2;field_gate=4;laithe_house=1;log_buildersyard=3;mill=2")
	placeBuilding(w, "cottage", 1800, 1800)
	w.Step(60)
	for _, m in ipairs(w.unsynced) do if m[1] == "SetTownCensusEvent" then text = m[2] end end
	truthy(text:find("beds=4"), text)
	truthy(text:find("filled=12;empty=11;"), "a place for a housekeeper as well: " .. text)
	-- every place is one or the other, whether or not the building is hiring
	State.ForEach(function(o) if o.type == "yard" then o:SetPriority(0) end end)
	truthy(w.G.GG.TownReport():find("empty=11;"), "switched off, but still empty")
	local pull = Arrivals.Census().jobs
	State.classes.coppice:Begin("woodmans_shelter", 2600, 0, 2600, 0, true)
	truthy(w.G.GG.TownReport():find("empty=11;"), "no work at a shelter with no trees marked out")
	eq(Arrivals.Census().jobs, pull, "nor does it draw anyone")
end)

print(("arrivals: %d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
