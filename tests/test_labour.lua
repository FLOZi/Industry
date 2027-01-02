-- Work allocation: the priority of each building, and "fill now".
-- From the repo root:  texlua tests/test_labour.lua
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
		if g.gadget.RecvLuaMsg and g.gadget:RecvLuaMsg(msg, 0) then return true end
	end
	return false
end
local function ofType(State, t)
	local list = {}
	State.ForEach(function(o) if o.type == t then list[#list + 1] = o end end)
	table.sort(list, function(a, b) return a.oid < b.oid end)
	return list
end
local function place(w, defName, x, z)
	local State = w.G.GG.State
	return State.classes[w.G.UnitDefNames[defName].customParams.object]:Begin(defName, x, 0, z, 0, true)
end
-- the town, with room for `beds` more folk who have no work yet. Its empty bakehouse takes nobody
-- (unless `baking`), so that the field's is the only vacancy
local function town(beds, baking)
	local w = H.New({ start = "town", residents = 4 }); w.Start(); w.OldStartJobs()
	local State = w.G.GG.State
	State.ForEach(function(o) if o.defName == "bakehouse" and not baking then o:SetPriority(0) end end)
	if beds then place(w, "cottage", 1800, 1800) end
	return w, State
end
-- a home with `n` residents who are not its housekeeper, so have no work
local function rehouse(w, State, n)
	local home = ofType(State, "home")[4]
	home:AddResident(State.classes.worker:Begin(1800, 0, 1800)) -- the housekeeper
	local folk = {}
	for i = 1, n do
		folk[i] = State.classes.worker:Begin(1800, 0, 1800)
		home:AddResident(folk[i])
	end
	return home, folk
end
-- everyone in work is in the middle of a job, so only newcomers move (priorities also rebalance
-- idle workers; those tests are their own)
local function busy(State)
	State.ForEach(function(o) if o.type == "worker" and o.workplaceOid then o.taskOid = 999999 end end)
end
local function rulesParam(w, b) return (w.units[b.unitID].rulesParams or {}).priority end

test("every workplace starts at 3, and the UI can read it", function()
	local w, State = town(nil, true)
	w.Step(30)
	for _, o in ipairs(ofType(State, "producer")) do eq(o:Priority(), 3); eq(rulesParam(w, o), 3) end
	local home = ofType(State, "home")[1]
	eq(rulesParam(w, home), nil, "homes have no priority to set")
	local post = ofType(State, "fieldpost")[1]
	eq(rulesParam(w, post), nil, "nor field posts: no one works at them")
end)

test("the buttons: up and down, within 0 and 5", function()
	local w, State = town()
	local mill = ofType(State, "producer")[1]
	for _ = 1, 4 do send(w, "indprio " .. mill.unitID .. " up") end
	eq(mill:Priority(), 5); eq(rulesParam(w, mill), 5)
	for _ = 1, 7 do send(w, "indprio " .. mill.unitID .. " down") end
	eq(mill:Priority(), 0); eq(rulesParam(w, mill), 0)
	truthy(send(w, "indprio 99999 up"), "a unit that is not one: ignored")
	local home = ofType(State, "home")[1]
	send(w, "indprio " .. home.unitID .. " up")
	eq(home:Priority(), 3, "a home is not a workplace")
end)

test("newcomers go to the highest priority first", function()
	local w, State = town(true)
	local mill = place(w, "mill", 1500, 1000) -- a second mill: 2 vacancies, besides the field's 1
	local field = ofType(State, "postfield")[1]
	field:SetPriority(5)
	mill:SetPriority(4)
	-- one newcomer with a home and nothing to do
	rehouse(w, State, 1)
	busy(State)
	w.Step(200)
	eq(field.workerCount, 5, "the field is first")
	eq(mill.workerCount, 0)
end)

test("the yard still comes last among equals, but not ahead of a higher priority", function()
	local w, State = town(true)
	local yard = ofType(State, "yard")[1]
	local field = ofType(State, "postfield")[1]
	field:SetPriority(2)
	yard:SetPriority(4)
	rehouse(w, State, 1)
	busy(State)
	w.Step(200)
	eq(yard.workerCount, 4, "now the yard is wanted most")
	eq(field.workerCount, 4)
end)

test("priority 0 takes no one, and is not a job on offer", function()
	local w, State = town(true)
	local field = ofType(State, "postfield")[1]
	eq(w.G.GG.Arrivals.Census().jobs, 1)
	field:SetPriority(0)
	eq(w.G.GG.Arrivals.Census().jobs, 0, "the field is not hiring")
	rehouse(w, State, 2)
	w.Step(600)
	eq(field.workerCount, 0, "its idle workers were let go")
	eq(ofType(State, "yard")[1].workerCount, 9, "they, and the two newcomers, went to the yard, which was hiring")
end)

test("fill now: a jobless person comes at once", function()
	local w, State = town(true)
	local field = ofType(State, "postfield")[1]
	field:SetPriority(0) -- so that the labour pool leaves it alone
	local _, folk = rehouse(w, State, 1)
	truthy(send(w, "indprio " .. field.unitID .. " fill"))
	eq(field.workerCount, 5)
	eq(folk[1].workplaceOid, field.oid)
end)

test("fill now: with no one jobless, an idle worker from a building of lower priority", function()
	local w, State = town()
	local field = ofType(State, "postfield")[1]
	local mill = ofType(State, "producer")[1]
	-- the same priority: no one is taken, and the player is told
	send(w, "indprio " .. field.unitID .. " fill")
	eq(field.workerCount, 4)
	truthy(w.replies[#w.replies]:find("no one is free"), w.replies[#w.replies])
	field:SetPriority(5)
	for oid in pairs(mill.workers) do State.Get(oid).taskOid = nil; State.Get(oid):SetIdle(true) end
	local others = 0
	for _, o in ipairs(ofType(State, "yard")) do others = others + o.workerCount end
	others = others + mill.workerCount
	send(w, "indprio " .. field.unitID .. " fill")
	eq(field.workerCount, 5)
	local after = mill.workerCount
	for _, o in ipairs(ofType(State, "yard")) do after = after + o.workerCount end
	eq(after, others - 1, "one came from elsewhere")
end)

test("fill now: not a worker in the middle of a job, nor a housekeeper, nor a full building", function()
	local w, State = town()
	local field = ofType(State, "postfield")[1]
	field:SetPriority(5)
	for _, o in ipairs(ofType(State, "yard")) do for oid in pairs(o.workers) do State.Get(oid).taskOid = 999 end end
	for _, o in ipairs(ofType(State, "producer")) do for oid in pairs(o.workers) do State.Get(oid).taskOid = 999 end end
	send(w, "indprio " .. field.unitID .. " fill")
	eq(field.workerCount, 4, "everyone idle is a housekeeper or has work in hand")
	local mill = ofType(State, "producer")[1]
	local before = mill.workerCount
	send(w, "indprio " .. mill.unitID .. " fill")
	eq(mill.workerCount, before, "full already")
	truthy(w.replies[#w.replies]:find("all its workers"), w.replies[#w.replies])
end)

test("a saved game keeps its priorities", function()
	local w, State = town()
	local mill = ofType(State, "producer")[1]
	mill:SetPriority(5)
	local text = w.G.GG.SaveLoad.Capture()
	mill:SetPriority(1)
	truthy(w.G.GG.SaveLoad.Restore(text))
	local again = ofType(State, "producer")[1]
	eq(again:Priority(), 5)
	eq(rulesParam(w, again), 5)
end)

test("priority 0 lets go the workers who are idle, and they find work elsewhere", function()
	local w, State = town()
	local field = ofType(State, "postfield")[1]
	local mill = ofType(State, "producer")[1]
	w.Step(100)
	local before = field.workerCount
	truthy(before >= 2, "the field has workers to let go")
	local ids = {}
	for oid in pairs(field.workers) do ids[#ids + 1] = oid end
	send(w, "indprio " .. field.unitID .. " down")
	send(w, "indprio " .. field.unitID .. " down")
	send(w, "indprio " .. field.unitID .. " down")
	eq(field:Priority(), 0)
	local idle = 0
	for _, oid in ipairs(ids) do if not State.Get(oid).workplaceOid then idle = idle + 1 end end
	truthy(idle > 0, "the idle ones were let go at once")
	truthy(field.workerCount < before)
	w.Step(300)
	eq(field.workerCount, 0, "none are taken back while it is off")
	for _, oid in ipairs(ids) do
		local worker = State.Get(oid)
		truthy(worker.workplaceOid ~= field.oid or worker.taskOid, "a worker is not on the off field unless he is finishing a job")
	end
	-- on again: nobody is out of work, so it has to ask (fill now), of a building that matters less
	field:SetPriority(3)
	ofType(State, "yard")[1]:SetPriority(1)
	send(w, "indprio " .. field.unitID .. " fill")
	eq(field.workerCount, 1, "hiring again")
end)

test("raising a priority rebalances: a building with places empty draws idle workers from those that matter less", function()
	local w, State = town()
	local mill2 = place(w, "mill", 1500, 1000) -- 2 empty places, the same priority as everything
	local function idleAll()
		State.ForEach(function(o)
			if o.type == "worker" and o.workplaceOid then o.taskOid = nil; o:SetIdle(true) end
		end)
	end
	idleAll()
	w.Step(300)
	eq(mill2.workerCount, 0, "equal priorities: nobody is moved")
	mill2:SetPriority(5)
	idleAll()
	w.Step(95)
	eq(mill2.workerCount, 2, "two came in one sweep, the most it takes")
	local sources = 0
	State.ForEach(function(o) if o ~= mill2 and o.workerCount ~= nil and o.worksOid and o:Priority() < 5 then sources = sources + o.workerCount end end)
	-- with every place full the rest leaves alone
	w.Step(300)
	eq(mill2.workerCount, mill2.maxWorkers, "it fills to its places over the next sweeps")
	-- and a worker doing a job is not taken
	local before = mill2.workerCount
	mill2:SetPriority(3)
	local field = ofType(State, "postfield")[1]
	field:SetPriority(5)
	for oid in pairs(mill2.workers) do State.Get(oid).taskOid = 999999 end
	w.Step(300)
	eq(mill2.workerCount, before, "those in the middle of a job stay")
end)

test("rebalancing never takes the housekeeper or porter, nor from a building of equal or higher priority", function()
	local w, State = town()
	local yard = ofType(State, "yard")[1]
	local mill2 = place(w, "mill", 1500, 1000)
	mill2:SetPriority(5)
	State.ForEach(function(o) if o.type == "worker" and o.workplaceOid then o.taskOid = nil; o:SetIdle(true) end end)
	w.Step(600)
	truthy(yard.porterOid == nil or State.Get(yard.porterOid).workplaceOid == yard.oid, "the porter is still the yard's")
	local higher = ofType(State, "postfield")[1]
	higher:SetPriority(5)
	local had = higher.workerCount
	w.Step(300)
	truthy(higher.workerCount >= had, "an equal priority is not taken from")
end)

test("raising the yard slows the bread chain, but leaves everywhere its last worker", function()
	local w = H.New({ start = "town", residents = 4, fuel = true, asInGame = true }); w.Start()
	local State = w.G.GG.State
	local yard = ofType(State, "yard")[1]
	local bakehouse
	State.ForEach(function(o) if o.defName == "bakehouse" then bakehouse = o end end)
	eq(bakehouse.workerCount, 3)
	local baked, Receive = 0, bakehouse.ReceiveResource
	bakehouse.ReceiveResource = function(self, goods, amount, ...)
		if goods == "bread" then baked = baked + amount end
		return Receive(self, goods, amount, ...)
	end
	local before = yard.workerCount
	send(w, "indprio " .. yard.unitID .. " up")
	for _ = 1, 40 do
		w.Step(50)
		for _, o in ipairs(ofType(State, "producer")) do truthy(o.workerCount >= 1, o.defName .. " was emptied") end
		truthy(ofType(State, "postfield")[1].workerCount >= 1, "the field was emptied")
	end
	eq(bakehouse.workerCount, 1, "the rest went"); truthy(yard.workerCount > before, "to the yard")
	baked = 0
	-- (there is no woodman in the starting town, and little flour: this is only about the baker)
	bakehouse.resources.firewood, bakehouse.resources.flour = bakehouse:Capacity("firewood"), bakehouse:Capacity("flour")
	w.Step(1000)
	truthy(baked > 0, "and one baker alone still bakes")
	-- nor does Fill now take the last
	State.ForEach(function(o) if o.type == "worker" and not o.workplaceOid then o.taskOid = 999999 end end) -- (no one is free)
	local count = bakehouse.workerCount
	for _ = 1, 10 do send(w, "indprio " .. yard.unitID .. " fill") end
	eq(bakehouse.workerCount, count, "not by Fill now either")
end)

test("among equals the emptiest is hired for first", function()
	local w = H.New({ start = "town", residents = 4, fuel = true, asInGame = true }); w.Start()
	local State = w.G.GG.State
	local bakehouse
	State.ForEach(function(o) if o.defName == "bakehouse" then bakehouse = o end end)
	local field = ofType(State, "postfield")[1]
	eq(field.workerCount, 2); eq(select(2, w.G.GG.Sites.WorksOf(field):Staff()), 5)
	truthy(field.oid < bakehouse.oid, "the field was there first")
	State.ForEach(function(o) if o.type == "worker" then o.taskOid = nil end end)
	for _ = 1, 3 do send(w, "indprio " .. bakehouse.unitID .. " down") end -- off: everyone goes
	eq(bakehouse.workerCount, 0)
	for _ = 1, 3 do send(w, "indprio " .. bakehouse.unitID .. " up") end -- and on again before they have found other work
	w.G.GG.Labour.Employ()
	eq(bakehouse.workerCount, 2, "0 of 3, then 1 of 3 (the field has 2 of 5)"); eq(field.workerCount, 3, "then the field's turn")
end)

test("switching a building off still lets its last worker go", function()
	local w, State = town(nil, true)
	w.Step(30)
	local mill = ofType(State, "producer")[1]
	State.ForEach(function(o) if o.type == "worker" then o.taskOid = nil end end)
	for _ = 1, 3 do send(w, "indprio " .. mill.unitID .. " down") end
	w.Step(200)
	eq(mill.workerCount, 0)
end)

test("the census's jobless are the folk Fill now can take; errands and the homeless are told apart", function()
	local w, State = town(true)
	busy(State)
	local field = ofType(State, "postfield")[1]
	field:SetPriority(5)
	local function jobless() return tonumber(w.G.GG.TownReport():match("jobless=(%d+)")) end
	local base = jobless()
	-- a newcomer with no bed is homeless, not jobless: not shown, not hired
	local newcomer = State.classes.worker:Begin(1500, 0, 1500)
	eq(jobless(), base, "a homeless newcomer is not in the jobless count")
	truthy(w.G.GG.TownReport():find("homeless=%d"), "report has homeless")
	-- one with a bed and no work is jobless, and Fill now takes them
	local home = rehouse(w, State, 0)
	home:AddResident(newcomer)
	eq(jobless(), base + 1)
	-- the same, out on an errand: neither counted nor taken, and Fill now says why
	newcomer.taskOid = 999999
	eq(jobless(), base)
	local ok, why = w.G.GG.Labour.FillNow(field)
	if not ok then truthy(why:find("errand") or why:find("no one"), "a reason: " .. tostring(why)) end
	newcomer.taskOid = nil
	eq(jobless(), base + 1)
	local free = w.G.GG.Labour.Jobless()
	eq(#free, jobless(), "census and Fill now count the same folk")
end)

test("a person's info: occupation and residence, or jobless and homeless", function()
	local w, State = town(true)
	local function shown(worker)
		local text
		for _, m in ipairs(w.unsynced) do if m[1] == "SetUnitInfoEvent" and m[2] == worker.unitID then text = m[3] end end
		return text
	end
	local newcomer = State.classes.worker:Begin(1000, 0, 1000)
	truthy(shown(newcomer) and shown(newcomer):find("Occupation: jobless", 1, true), "sent as soon as they exist")
	local lines = newcomer:InfoLines()
	eq(lines[1], "Occupation: jobless")
	eq(lines[2], "Residence: homeless")
	local home = ofType(State, "home")[4]
	local person = State.classes.worker:Begin(1800, 0, 1800)
	home:AddResident(person) -- (the home's housekeeper's place may be free: then they keep house)
	truthy(shown(person):find("Residence: lives at", 1, true), shown(person))
	local mill = ofType(State, "producer")[1]
	local other = State.classes.worker:Begin(1800, 0, 1800)
	home:AddResident(other)
	if other.workplaceOid then State.Get(other.workplaceOid):UnassignWorker(other.oid); other:Dismissed() end
	truthy(shown(other):find("Occupation: jobless", 1, true), shown(other))
	mill.maxWorkers = mill.workerCount + 1
	mill:AssignWorker(other)
	truthy(shown(other):find("Occupation: works at", 1, true), shown(other))
	mill:UnassignWorker(other.oid); other:Dismissed()
	truthy(shown(other):find("Occupation: jobless", 1, true), shown(other))
end)

-- A brickworks with a clay pit, a drying yard and a clamp, and n folk of its own. The town has nobody to spare
local function brickworks(n)
	local w = H.New({ capacity = 1, groundHeight = function() return 100 end, files = { ["LuaRules/Configs/geology/testmap.lua"] = {
		{ kind = "clay", 2000, 800, 3000, 800, 3000, 1800, 2000, 1800 } } } })
	w.Start()
	local State = w.G.GG.State
	local yard = ofType(State, "yard")[1]
	local press = State.classes.brickpress:Begin("brick_press", 1900, 0, 1100, 0, true)
	send(w, "indanchor " .. press.unitID)
	for _, at in ipairs({ { 2040, 904 }, { 2408, 904 }, { 2408, 1304 }, { 2040, 1304 } }) do
		w.G.Spring.GiveOrderToUnit(yard.unitID, -w.def.clay_marker.id, { at[1], 0, at[2], 0 }, {})
	end
	send(w, "indanchor 0")
	local drying = State.classes.dryingyard:Begin("drying_yard", 1900, 0, 1200, 0, true)
	local clamp = State.classes.clamp:Begin("clamp", 1800, 0, 1200, 0, true)
	truthy(drying and clamp and #press.holes > 1)
	for i = 1, n do press:AssignWorker(State.classes.worker:Begin(1940, 0, 1140 + i)) end
	return w, State, press, clamp, drying, w.G.GG.Sites.WorksOf(press)
end

test("a site has one priority, and its parts none; each can be switched", function()
	local w, State, press, clamp, drying, works = brickworks(3)
	w.Step(40)
	local function param(o, name) return (w.units[o.unitID].rulesParams or {})[name] end
	eq(param(press, "priority"), 3); eq(param(clamp, "priority"), nil)
	eq(param(press, "switch"), 1); eq(param(clamp, "switch"), 1); eq(param(ofType(State, "yard")[1], "switch"), -1)
	truthy(table.concat(press:InfoLines(), "|"):find("on the whole site 3/7", 1, true), table.concat(press:InfoLines(), "|"))
	send(w, "indprio " .. press.unitID .. " up"); eq(clamp:Priority(), 4)
	local yard = ofType(State, "yard")[1]
	send(w, "indprio " .. yard.unitID .. " switch"); eq(yard.off, false, "not for a building by itself")
	local count, places = works:Staff(); eq(count, 3); eq(places, 7)
	send(w, "indprio " .. clamp.unitID .. " switch"); eq(clamp.off, true); eq(param(clamp, "switch"), 0)
	count, places = works:Staff(); eq(places, 5, "no jobs at what is switched off"); eq(clamp:Vacancies(), 0)
end)

test("folk go to the clamp when there is something to do there, and back when there is not", function()
	local w, State, press, clamp, drying, works = brickworks(3)
	clamp.resources.firewood = 12
	w.Step(600)
	eq(clamp.workerCount, 0, "nothing to do there yet")
	drying.resources.driedbricks = 20
	w.StepUntil(function() return clamp.workerCount > 0 end, 400, "someone goes")
	truthy(press.workerCount > 0, "and not all of them")
	w.StepUntil(function() return clamp.lit end, 9000, "it is lit")
	drying.resources.driedbricks = 0; drying.lots = {}; drying.resources.formedbricks = 40 -- (nothing comes of these: no lots)
	clamp.resources.firewood = 12; clamp.recipe.work = 1e6
	w.StepUntil(function() return clamp.workerCount == 0 end, 3000, "back to the pit while it burns")
	eq(works:Staff(), 3, "nobody was lost")
end)

test("three folk run a whole brickworks by themselves", function()
	local w, State, press, clamp = brickworks(3)
	local got = 0
	for _ = 1, 600 do
		clamp.resources.firewood = 12 -- (somebody else's business)
		w.Step(100)
		if clamp:Stock("bricks") > 0 then got = clamp:Stock("bricks"); break end
	end
	truthy(got > 0, "bricks were made")
end)

test("switched off: its folk go to the rest of the site, and nobody comes", function()
	local w, State, press, clamp, drying, works = brickworks(2)
	for _ = 1, 2 do clamp:AssignWorker(State.classes.worker:Begin(1800, 0, 1240)) end
	send(w, "indprio " .. clamp.unitID .. " switch")
	eq(clamp.workerCount, 0); eq(press.workerCount, 4)
	drying.resources.driedbricks = 20; clamp.resources.firewood = 12
	w.Step(600); eq(clamp.workerCount, 0, "though there is work")
	send(w, "indprio " .. clamp.unitID .. " fill"); eq(clamp.workerCount, 0)
	truthy(w.replies[#w.replies]:find("switched off"))
	send(w, "indprio " .. clamp.unitID .. " switch")
	w.StepUntil(function() return clamp.workerCount > 0 end, 2000, "on again")
	w.G.GG.SaveLoad.Quick("s"); clamp.off = true; truthy(w.G.GG.SaveLoad.QuickLoad("s")); eq(State.Get(clamp.oid).off, false)
end)

test("fill now brings someone from the same site, and they stay a while", function()
	local w, State, press, clamp, drying, works = brickworks(3)
	w.Step(40)
	for oid in pairs(press.workers) do local o = State.Get(oid); o.taskOid = nil; o.resources = {}; o:SetIdle(true) end
	send(w, "indprio " .. clamp.unitID .. " fill")
	eq(clamp.workerCount, 1); eq(press.workerCount, 2)
	w.Step(600); w.G.GG.SaveLoad.Quick("s"); truthy(w.G.GG.SaveLoad.QuickLoad("s"))
	clamp = State.Get(clamp.oid)
	w.Step(900); eq(clamp.workerCount, 1, "though there is nothing to do, and after a quick load")
	w.StepUntil(function() return clamp.workerCount == 0 end, 3000, "then back")
end)

test("another site may take all but the last of a site, wherever on it they are", function()
	local w, State, press, clamp, drying, works = brickworks(1)
	clamp:AssignWorker(State.classes.worker:Begin(1800, 0, 1240))
	local yard = ofType(State, "yard")[1]
	local mill = place(w, "mill", 1500, 2000)
	mill:SetPriority(5); yard:SetPriority(5); works.priority = 1
	for _ = 1, 30 do
		State.ForEach(function(o) if o.type == "worker" then o.taskOid = nil; o.resources = {}; o:SetIdle(true) end end)
		w.G.GG.Labour.Employ()
	end
	eq(works:Staff(), 1, "one is left on the site, and not one in each building")
end)

test("the folk of a part whose anchor is gone are let go", function()
	local w, State, press, clamp = brickworks(0)
	local who = State.classes.worker:Begin(1800, 0, 1240); clamp:AssignWorker(who)
	w.G.Spring.DestroyUnit(press.unitID); w.Step(200)
	eq(clamp.workerCount, 0); truthy(who.workplaceOid ~= clamp.oid)
end)

print(("labour: %d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
