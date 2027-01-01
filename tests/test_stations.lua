-- Folk who are seen at work in a building (production_stations.lua), and the saw they work (Saw_Pit.lua).
-- From the repo root:  texlua tests/test_stations.lua
local H = dofile("tests/harness.lua")
local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function truthy(v, msg) if not v then error(msg or "expected truthy", 2) end end

-- a shelter and its pit, with logs enough to saw, and two who work there
local function Pit(far, logs)
	local w = H.New()
	w.Start()
	local State = w.G.GG.State
	local shelter = State.classes.coppice:Begin("woodmans_shelter", 1900, 0, 1100, 0, true)
	local pit = State.classes.workpart:Begin("saw_pit", 1900, 0, 1230, 0, true)
	pit.stores = { logs = 1000, timber = 1000 }
	pit.resources.logs = logs or 1000
	local men = {}
	for i = 1, 2 do
		men[i] = State.classes.worker:Begin(1900 + (far or 30) + i * 4, 0, 1230 + 40)
		pit:AssignWorker(men[i])
	end
	return w, State, pit, men, shelter
end
local function Unit(w, worker) return w.units[worker.unitID] end
local function Outside(w, worker)
	local u = Unit(w, worker)
	return not u.on and u.y == 0 and (math.abs(u.x - 1900) >= 24 or math.abs(u.z - 1230) >= 24)
end

test("both are attached while they saw, the first at the first place, and they use their poses", function()
	local w, _, pit, men = Pit()
	w.Step(20)
	eq(Unit(w, men[1]).on, pit.unitID); eq(Unit(w, men[1]).piece, 11); eq(Unit(w, men[2]).piece, 12)
	eq(men[1]._tool, "saw"); eq(men[2]._tool, "pit"); truthy(men[1]._working and men[2]._working)
	w.Step(1000); truthy(pit:Stock("timber") > 10); eq(Unit(w, men[2]).on, pit.unitID)
end)

test("a model without the piece (a building from an older save): no error, and the work goes on", function()
	local w, _, pit, men = Pit()
	local all = w.G.Spring.GetUnitPieceMap
	w.G.Spring.GetUnitPieceMap = function(id) local map = all(id); map.pitman = nil; return map end
	w.Step(1000)
	eq(Unit(w, men[1]).piece, 11); eq(Unit(w, men[2]).on, nil, "the other stands outside"); eq(men[2]._station, nil)
	truthy(pit:Stock("timber") > 10)
end)

test("when one is called away he steps out on to the ground, and the other is on top", function()
	local w, _, pit, men = Pit()
	w.Step(20)
	local x, z = men[1]._station.x, men[1]._station.z
	men[1]:SetIdle(false); eq(Unit(w, men[1]).x, x); eq(Unit(w, men[1]).z, z); truthy(Outside(w, men[1])); eq(men[1]._tool, nil)
	w.Step(10); eq(Unit(w, men[2]).piece, 11); eq(men[2]._tool, "saw"); truthy(Outside(w, men[1]))
	men[1]:SetIdle(true); w.Step(10)
	eq(Unit(w, men[1]).piece, 12, "back, and under it"); eq(Unit(w, men[2]).piece, 11, "nobody changes places for him")
end)

test("fetching and carrying go on as ever, and nobody is ordered about while attached", function()
	local w, _, pit, men, shelter = Pit(nil, 3)
	pit.stores = { logs = 4, timber = 1000 }
	shelter.resources.logs = 8
	w.StepUntil(function() return pit:Stock("timber") >= 11 end, 20000, "all of it sawn") -- (the harness says if an order comes to one who is attached)
	w.Step(600); truthy(next(pit.idleWorkers))
end)

test("when there is nothing to saw they wait where they are, and nobody new goes in", function()
	local w, _, pit, men = Pit(nil, 0)
	w.Step(30); truthy(Outside(w, men[1]) and Outside(w, men[2]))
	pit.resources.logs = 1; w.Step(20); eq(Unit(w, men[1]).on, pit.unitID)
	w.StepUntil(function() return pit:Stock("logs") == 0 end, 300, "sawn"); w.Step(20)
	eq(Unit(w, men[1]).on, pit.unitID); eq(men[1]._tool, "saw"); eq(men[1]._working, nil)
end)

test("someone far away is sent for, and only goes in when he gets there", function()
	local w, _, pit, men = Pit(1500)
	w.Step(20); truthy(not Unit(w, men[1]).on and Unit(w, men[1]).goal)
	w.StepUntil(function() return Unit(w, men[1]).on and Unit(w, men[2]).on end, 2000, "both there")
	truthy(math.abs(men[1]._station.x - 1900) < 60, "and that is where he will step out")
end)

test("let go, or the pit removed or lost: they are out, and on the ground", function()
	local w, _, pit, men = Pit()
	w.Step(20); pit:UnassignWorker(men[1].oid); truthy(Outside(w, men[1])); eq(men[1]._tool, nil)
	w.Step(20); truthy(Outside(w, men[1]))
	-- the engine lets go of them before it says that the building has died
	Unit(w, men[2]).on = nil
	w.G.Spring.DestroyUnit(pit.unitID); truthy(Outside(w, men[2])); eq(men[2]._station, nil); w.Step(50)
end)

test("with a third to carry, both stay at the saw while the logs come in, and he does not saw", function()
	local w, State, pit, men, shelter = Pit(nil, 3)
	eq(pit.maxWorkers, 3)
	pit.stores = { logs = 6, timber = 1000 }
	shelter.resources.logs = 1000; shelter.stores.logs = 1000
	local third = State.classes.worker:Begin(1960, 0, 1270)
	pit:AssignWorker(third)
	w.Step(20)
	local both, carried = 0, 0
	for _ = 1, 3000 do
		w.Step(1)
		if Unit(w, men[1]).on and Unit(w, men[2]).on then both = both + 1 end
		if third.taskOid then carried = carried + 1 end
	end
	truthy(both == 3000, "both there for " .. both .. " of 3000 frames"); truthy(carried > 100, "he was out for " .. carried)
	truthy(not third._station)
end)

test("three at the pit saw no faster than two", function()
	local w, State, pit = Pit()
	pit.stores.logs = 1000 -- (full, so nobody fetches)
	pit:AssignWorker(State.classes.worker:Begin(1960, 0, 1270))
	pit.recipe.work = 100000; w.Step(20)
	local before = pit.progress; w.Step(100); eq(pit.progress - before, 20)
end)

test("with only two, the one from the pit is sent and the one on top stays", function()
	local w, _, pit, men, shelter = Pit(nil, 1)
	shelter.resources.logs = 8; pit.stores = { logs = 4, timber = 1000 }
	w.Step(10)
	w.StepUntil(function() return men[1].taskOid or men[2].taskOid end, 2000, "someone sent")
	eq(men[1].taskOid, nil); truthy(men[2].taskOid)
end)

test("a pit from a save made before it had a third place has one after the load", function()
	local w, State, pit = Pit()
	pit.maxWorkers = nil
	truthy(w.G.GG.SaveLoad.Restore(w.G.GG.SaveLoad.Capture()))
	State.ForEach(function(o) if o.type == "workpart" then eq(o.maxWorkers, 3) end end)
end)

test("one who dies at his station leaves it to the other", function()
	local w, _, pit, men = Pit()
	w.Step(20); w.G.Spring.DestroyUnit(men[1].unitID); w.Step(20)
	eq(Unit(w, men[2]).piece, 11)
end)

test("without its shelter the pit stops, and they with it", function()
	local w, _, pit, men, shelter = Pit()
	w.Step(20); w.G.Spring.DestroyUnit(shelter.unitID); w.Step(20)
	eq(men[1]._working, nil); eq(men[1]._tool, "saw")
end)

test("a save has them outside, and after a load they go back in", function()
	local w, State, pit, men = Pit()
	w.Step(20)
	local saved = w.G.GG.SaveLoad.Capture()
	truthy(Unit(w, men[1]).on, "saving moves nobody"); eq(men[1].xyz[2], 0); eq(men[1].xyz[1], men[1]._station.x)
	truthy(not saved:find("_station", 1, true))
	truthy(w.G.GG.SaveLoad.Restore(saved))
	State.ForEach(function(o) if o.type == "worker" and o.workplaceOid then truthy(Outside(w, o)) end end)
	w.Step(40)
	local n = 0
	for _, u in pairs(w.units) do if u.on then n = n + 1 end end
	eq(n, 2)
end)

-- the real script of the pit, on made up pieces
test("the saw goes up and down in step with the poses of those who hold it", function()
	local frame, threads, height, from, start, arrive = 0, {}, 0, 0, 0, 0
	local current, built, stock = nil, 1, { logs = 5, timber = 0 }
	local hidden, names = {}, { base = true, saw = true, sawyer = true, pitman = true }
	for i = 1, 4 do names["" .. i] = true; names["timber" .. i] = true; if i < 4 then names["log" .. i] = true end end
	local function At() return frame >= arrive and height or from + (height - from) * (frame - start) / (arrive - start) end
	local env
	env = setmetatable({
		script = {}, unitID = 1, unitDef = { name = "saw_pit", customParams = { costs = "{bricks=5,timber=5}" } }, x_axis = 1, y_axis = 2, z_axis = 3,
		table = setmetatable({ unserialize = function() return { bricks = 5, timber = 5 } end }, { __index = table }),
		piece = function(...)
			local list = { ... }
			for i, name in ipairs(list) do list[i] = names[name] and name or false end
			return (unpack or table.unpack)(list)
		end,
		Show = function(p) hidden[p] = nil end, Hide = function(p) assert(p); hidden[p] = true end, Turn = function() end,
		Move = function(p, axis, to, speed)
			assert(p == "saw" and axis == 2)
			from, start = At(), frame
			height, arrive = to, speed and frame + math.abs(to - from) * 30 / speed or frame
		end,
		SetSignalMask = function(mask) current.mask = mask end,
		Signal = function(mask) for _, t in ipairs(threads) do if t.mask == mask then t.co = nil end end end,
		Sleep = function(ms) coroutine.yield(math.max(math.floor(ms / 33), 1)) end,
		StartThread = function(fn) threads[#threads + 1] = { co = coroutine.create(fn), at = frame } end,
		GG = { GetObjectFromID = function() return { Stock = function(_, goods) return stock[goods] end } end },
		Spring = { GetUnitHealth = function() return 1, 1, 0, 0, built end, SetUnitHealth = function() end, GetGameFrame = function() return frame end, SetUnitBlocking = function() end },
	}, { __index = _G })
	env.include = function(name)
		if setfenv then setfenv(assert(loadfile("Scripts/" .. name)), env)() else assert(loadfile("Scripts/" .. name, "t", env))() end
	end
	env.include("Saw_Pit.lua")
	local function Run(n)
		for _ = 1, n do
			for _, t in ipairs(threads) do
				if t.co and t.at <= frame then
					current = t
					local ok, wait = coroutine.resume(t.co)
					assert(ok, wait)
					if t.co and coroutine.status(t.co) == "dead" then t.co = nil else t.at = frame + (wait or 1) end
				end
			end
			frame = frame + 1
		end
	end
	built = 0.01
	env.StartThread(env.script.Create); Run(60)
	truthy(hidden.saw and hidden["4"], "no saw at a pit that is being dug")
	built = 1; Run(60)
	truthy(not hidden.saw); truthy(not hidden.log1 and not hidden.log2 and hidden.log3 and hidden.timber1, "five logs, no timber")
	Run(7); env.SetWorking(true); Run(60)
	for _ = 1, 96 do
		Run(1)
		truthy(math.abs(At() - 2.3 * math.sin(2 * math.pi * frame / 48)) < 0.25, "at frame " .. frame .. " it is at " .. At())
	end
	env.SetWorking(false); Run(60); local still = At(); Run(20); eq(At(), still)
	-- and the poses are as long as that, and as many
	for _, folk in pairs(dofile("LuaRules/Configs/folk_walk.lua")) do
		for _, name in ipairs({ "saw", "pit" }) do
			local work, frames = folk.work[name], 0
			for _, pose in ipairs(work) do frames = frames + pose.frames end
			eq(work.cycle, 48); eq(frames, 48); eq(#work, 8)
		end
	end
end)

print(string.format("stations: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
