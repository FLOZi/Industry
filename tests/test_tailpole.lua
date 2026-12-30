-- The windmill is turned into the wind by one of its own folk, who pushes the tail round: the real scripts of the
-- mill (Post_Mill.lua) and of the folk (Folk.lua), on the pieces of the real models, with production_stations.lua.
-- From the repo root:  texlua tests/test_tailpole.lua
local H = dofile("tests/harness.lua")
local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function truthy(v, msg) if not v then error(msg or "expected truthy", 2) end end
local function near(a, b, by, msg) if math.abs(a - b) > by then error((msg or "") .. " expected about " .. b .. " got " .. a, 2) end end

-- The pieces of an .s3o: names in order, and [name] = { parent, x, y, z }
local function Model(path)
	local f = assert(io.open(path, "rb"))
	local d = f:read("*a")
	f:close()
	local function int(at) local a, b, c, e = d:byte(at + 1, at + 4); return a + b * 256 + c * 65536 + e * 16777216 end
	local function float(at)
		local n = int(at)
		if n == 0 then return 0 end
		local sign = n >= 2147483648 and -1 or 1
		return sign * (1 + n % 8388608 / 8388608) * 2 ^ (math.floor(n / 8388608) % 256 - 127)
	end
	local names, pieces = {}, {}
	local function Walk(at, parent)
		local name = d:match("^[^%z]*", int(at) + 1)
		names[#names + 1] = name
		pieces[name] = { parent = parent, x = float(at + 40), y = float(at + 44), z = float(at + 48), number = #names }
		for i = 0, int(at + 4) - 1 do Walk(int(int(at + 8) + 4 * i), name) end
	end
	Walk(int(36))
	return names, pieces
end
local MILL_NAMES, MILL = Model("Objects3d/Building/post_mill.s3o")
local FOLK = {} -- [defName] = { names, pieces }
for defName, file in pairs({ folk_male = "folk_man", folk_female = "folk_woman" }) do
	local names, pieces = Model("Objects3d/Folk/" .. file .. ".s3o")
	FOLK[defName] = { names = names, pieces = pieces }
end

local PIECE = { [13] = "push_west", [14] = "push_east" } -- (as the harness numbers them)
local X, Z = 1500, 1500
local TURN = 4 -- degrees a second, in Post_Mill.lua

-- Runs a unit's script. s.at[piece .. axis] = where it is turned (and moved) to at this frame
local function Script(w, file, unitID, unitDef, names, built)
	local s = { at = {}, to = {}, step = {}, threads = {} }
	local current, pieces = nil, {}
	for i, name in ipairs(names) do pieces[name] = i end
	local function Set(key, to, speed)
		s.to[key], s.step[key] = to, speed and speed / 30
		if not speed then s.at[key] = to end
	end
	local env
	env = setmetatable({
		script = {}, unitID = unitID, unitDef = unitDef, x_axis = 1, y_axis = 2, z_axis = 3,
		piece = function(...)
			local list = { ... }
			for i, name in ipairs(list) do list[i] = pieces[name] or false end
			return (unpack or table.unpack)(list)
		end,
		Show = function() end, Hide = function() end, Spin = function() s.spinning = true end, StopSpin = function() s.spinning = false end,
		Turn = function(p, axis, to, speed) assert(p and speed ~= 0); Set(names[p] .. axis, to, speed) end,
		Move = function(p, axis, to, speed) assert(p and speed ~= 0); Set(names[p] .. "move" .. axis, to, speed) end,
		SetSignalMask = function(mask) current.mask = mask end,
		Signal = function(mask) for _, t in ipairs(s.threads) do if t.mask == mask then t.co = nil end end end,
		Sleep = function(ms) coroutine.yield(math.max(math.floor(ms / 33), 1)) end,
		StartThread = function(fn, ...)
			local args = { ... }
			s.threads[#s.threads + 1] = { co = coroutine.create(function() fn((unpack or table.unpack)(args)) end), at = w.frame }
		end,
		GG = setmetatable({ Folk = w.G.GG.Folk }, { __index = w.G.GG }),
	}, { __index = w.G })
	env.Spring = setmetatable({
		GetUnitHealth = function() return 1, 1, 0, 0, built and built() or 1 end, SetUnitHealth = function() end, SetUnitNanoPieces = function() end,
		GetUnitPieceMap = function() return pieces end,
		GetUnitVelocity = function() return 0, 0, 0, 0 end, -- as it is for someone attached
		UnitScript = { GetPieceRotation = function(p) return 0, (s.at[names[p] .. 2] or 0) % (2 * math.pi), 0 end },
	}, { __index = w.G.Spring })
	env.include = function(name)
		if setfenv then setfenv(assert(loadfile("Scripts/" .. name)), env)() else assert(loadfile("Scripts/" .. name, "t", env))() end
	end
	env.include(file)
	s.env = env
	env.StartThread(env.script.Create)
	function s.Run() -- a frame
		for i = 1, #s.threads do
			local t = s.threads[i]
			if t.co and t.at <= w.frame then
				current = t
				local co = t.co
				local ok, wait = coroutine.resume(co)
				assert(ok, wait)
				if coroutine.status(co) == "dead" then t.co = nil else t.at = w.frame + wait end
			end
		end
		for i = #s.threads, 1, -1 do if not s.threads[i].co then table.remove(s.threads, i) end end
		for key, to in pairs(s.to) do
			local from, step = s.at[key] or 0, s.step[key]
			if from ~= to and step then
				s.at[key] = math.abs(to - from) <= step and to or from + (to > from and step or -step)
			end
		end
	end
	return s
end

-- A mill and those who work there, standing at its front (x, z from the middle of its solid part).
-- opts: folk (2), facing, build (a site), folkScripts, wheat
local function World(opts)
	opts = opts or {}
	local w = H.New(opts)
	w.Start()
	w.scriptOf = {}
	w.sent = 0
	local State, S = w.G.GG.State, w.G.Spring
	function w.Angle(id) return math.deg(w.scriptOf[id].at.buck2 or 0) end
	w.PiecePos = function(id, piece)
		local b, p, buck = w.units[id], MILL[PIECE[piece]], MILL.buck
		local a = w.scriptOf[id].at.buck2 or 0
		local x, z = buck.x + p.x * math.cos(a) + p.z * math.sin(a), buck.z - p.x * math.sin(a) + p.z * math.cos(a)
		for _ = 1, b.facing do x, z = z, -x end
		return b.x + x, 0, b.z + z
	end
	-- the engine makes a unit's script, and tells it of the wind, before anyone else hears of the unit
	local create, destroy, goal, step = S.CreateUnit, S.DestroyUnit, S.SetUnitMoveGoal, w.Step
	w.wind = 0
	function w.Blow(degrees) -- where it comes from: degrees from the front of the mill
		w.wind = degrees
		for id, s in pairs(w.scriptOf) do if w.units[id].def.name == "pushmill" then s.env.script.WindChanged(math.rad(degrees)) end end
	end
	S.CreateUnit = function(defName, x, y, z, facing, team, build)
		local id = create(defName, x, y, z, facing, team, build)
		local file = defName == "pushmill" and "Post_Mill.lua" or opts.folkScripts and defName:find("^folk") and "Folk.lua"
		if id and file then
			local ud = w.G.UnitDefNames[defName]
			local s = Script(w, file, id, { name = defName, speed = 18, customParams = ud.customParams }, FOLK[defName] and FOLK[defName].names or MILL_NAMES, function() return w.units[id].building and 0.5 or 1 end)
			w.scriptOf[id], w.scripts[id] = s, s.env
			if defName == "pushmill" then w.newMill = s end
		end
		return id
	end
	S.DestroyUnit = function(id, ...) destroy(id, ...); w.scriptOf[id], w.scripts[id] = nil, nil end
	S.SetUnitMoveGoal = function(id, ...) w.sent = w.sent + 1; w.lastGoal = { ... }; return goal(id, ...) end
	function w.Step(n)
		for _ = 1, n or 1 do
			if w.newMill then w.newMill.env.script.WindChanged(math.rad(w.wind)); w.newMill = nil end -- (the frame after it was made)
			step(1)
			for _, s in pairs(w.scriptOf) do s.Run() end
		end
	end
	function w.StepUntil(pred, limit, what)
		for _ = 1, limit do if pred() then return end; w.Step(1) end
		error("timed out waiting for " .. what, 2)
	end
	local mill = State.classes.producer:Begin("pushmill", X, 0, Z, opts.facing or 0, not opts.build)
	mill.stores = { wheat = 100000, flour = 100000 }
	mill.resources.wheat = opts.wheat or 100000
	local folk = {}
	for i = 1, opts.folk or 2 do
		local x, z = 45, 40 + i * 5
		for _ = 1, opts.facing or 0 do x, z = z, -x end
		folk[i] = State.classes.worker:Begin(X + x, 0, Z + z)
		mill:AssignWorker(folk[i])
	end
	w.Step(15)
	return w, mill, folk, State
end
local function Unit(w, worker) return w.units[worker.unitID] end
local function Pusher(w, folk) for _, f in ipairs(folk) do if f.unitID and Unit(w, f).on then return f end end end
-- the place of a piece of the mill now
local function At(w, mill, piece) local x, _, z = w.PiecePos(mill.unitID, piece); return x, z end

test("the places are at the end of the tailpole, one on each side, and the model has all it had", function()
	eq(MILL.push_west.parent, "buck"); eq(MILL.push_east.parent, "buck")
	near(MILL.push_west.x, 6.4, 0.01); near(MILL.push_east.x, -6.4, 0.01); near(MILL.push_west.z, -103, 0.01); eq(MILL.push_west.y, 0)
	eq(#MILL_NAMES, 10)
	for _, name in ipairs({ "base", "1", "2", "3", "4", "5", "buck", "shaft" }) do truthy(MILL[name], name) end
end)

for _, case in ipairs({ { 90, 35, "push_west" }, { -90, -35, "push_east" } }) do
	for facing = 0, 3 do
		test("the wind goes round to " .. case[1] .. ", mill facing " .. facing .. ": one walks to the tail and pushes it there", function()
			local w, mill, folk = World({ facing = facing })
			eq(w.Angle(mill.unitID), 0); truthy(not Pusher(w, folk))
			w.Blow(case[1]); w.Step(20)
			eq(w.Angle(mill.unitID), 0, "not before someone is there")
			w.StepUntil(function() return Pusher(w, folk) end, 600, "someone at the tail")
			local man = Pusher(w, folk)
			eq(PIECE[Unit(w, man).piece], case[3]); eq(man._tool, case[3]); truthy(man._working)
			-- the side he is on is behind the pole, for the way it goes
			local ax, az = At(w, mill, Unit(w, man).piece)
			w.Step(90)
			near(w.Angle(mill.unitID), (case[1] > 0 and 1 or -1) * TURN * 3, 0.5, "it goes at its speed")
			local bx, bz = At(w, mill, Unit(w, man).piece)
			near(math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2), math.rad(TURN) * 3 * 103.2, 1)
			local other = folk[1] == man and folk[2] or folk[1]
			truthy(not Unit(w, other).on and other.idle, "the other is at work")
			w.StepUntil(function() return not Unit(w, man).on end, 400, "done")
			near(w.Angle(mill.unitID), case[2], 0.01)
			-- just where he was, on the ground, and then on his way back
			local x, z = At(w, mill, case[1] > 0 and 13 or 14)
			near(Unit(w, man).x, x, 12); near(Unit(w, man).z, z, 12); eq(Unit(w, man).y, 0); eq(man._tool, nil); truthy(man.idle)
			w.Step(200); truthy(not Unit(w, man).goal, "back"); eq(mill._sent, nil); eq(mill.howFar, nil)
			near(w.Angle(mill.unitID), case[2], 0.01, "and there it stays")
		end)
	end
end

test("with nobody it waits, without end and without fuss, and turns when somebody comes", function()
	local w, mill, folk, State = World({ folk = 0 })
	w.Blow(90)
	local logged = #w.log
	w.Step(3000); eq(w.Angle(mill.unitID), 0); eq(w.sent, 0); eq(#w.log, logged)
	folk[1] = State.classes.worker:Begin(X + 45, 0, Z + 40); mill:AssignWorker(folk[1])
	w.StepUntil(function() return w.Angle(mill.unitID) > 34.99 end, 2000, "turned")
end)

test("those who are out on an errand are left to it, and the first to be back goes", function()
	local w, mill, folk = World()
	for _, f in ipairs(folk) do f.taskOid = 999; f:SetIdle(false) end
	w.Blow(90); w.Step(300)
	eq(w.sent, 0); truthy(not Pusher(w, folk)); eq(w.Angle(mill.unitID), 0)
	folk[2].taskOid = nil; folk[2]:SetIdle(true)
	w.StepUntil(function() return Pusher(w, folk) end, 600, "he went"); eq(Pusher(w, folk), folk[2])
end)

test("called away on the way there: another is sent", function()
	local w, mill, folk = World()
	w.Blow(90); w.Step(20)
	local first = w.G.GG.State.Get(mill._sent.oid)
	first.taskOid = 999; first:SetIdle(false)
	w.StepUntil(function() return Pusher(w, folk) end, 600, "the other"); truthy(Pusher(w, folk) ~= first)
end)

for _, how in ipairs({ "called away", "let go", "dead" }) do
	test(how .. " in the middle: the body stops at once where it is, and another goes on with it", function()
		local w, mill, folk = World()
		w.Blow(90)
		w.StepUntil(function() return w.Angle(mill.unitID) > 10 end, 1000, "a third of the way")
		w.Step(3) -- (between two ticks)
		local man, id = Pusher(w, folk), nil
		id = man.unitID
		local x, z = Unit(w, man).x, Unit(w, man).z
		local angle = w.Angle(mill.unitID)
		if how == "called away" then man.taskOid = 999; man:SetIdle(false)
		elseif how == "let go" then mill:UnassignWorker(man.oid); man:Dismissed()
		else w.G.Spring.DestroyUnit(id) end
		if how ~= "dead" then truthy(not Unit(w, man).on); eq(Unit(w, man).x, x); eq(Unit(w, man).z, z); eq(Unit(w, man).y, 0) end
		w.Step(5); eq(w.Angle(mill.unitID), angle)
		local other = folk[1] == man and folk[2] or folk[1]
		w.StepUntil(function() return Unit(w, other).on end, 1000, "the other")
		near(w.Angle(mill.unitID), angle, 0.3)
		w.StepUntil(function() return w.Angle(mill.unitID) > 34.99 end, 1000, "turned")
	end)
end

test("one who pushes is not sent on errands, and one on the way there only if there is nobody else", function()
	local w, mill, folk, State = World({ wheat = 6 })
	local field = State.classes.warehouse:Begin("warehouse", X + 400, 0, Z, 0, true)
	field.resources.wheat = 100
	mill.stores = { wheat = 6, flour = 1000 }
	w.Blow(90); w.Step(1)
	w.StepUntil(function() return mill._sent end, 50, "sent")
	local sent = mill._sent.oid
	while not Pusher(w, folk) do eq(State.Get(sent).taskOid, nil); w.Step(1) end
	eq(Pusher(w, folk).oid, sent)
	mill.resources.wheat = 0 -- everybody would fetch now
	for _ = 1, 200 do w.Step(1); if State.Get(sent).taskOid then error("sent off from the tail") end end
	truthy(folk[1].taskOid or folk[2].taskOid, "the other fetches")
end)

test("the wind goes back again before anyone is there: the turn is dropped, and so is his walk", function()
	local w, mill, folk = World()
	w.Blow(90); w.Step(14); truthy(mill._sent)
	w.Blow(2); w.Step(400)
	eq(mill._sent, nil); truthy(not Pusher(w, folk)); eq(w.Angle(mill.unitID), 0)
	for _, f in ipairs(folk) do truthy(Unit(w, f).z > Z - 20, "he is back at the mill") end
	w.Blow(10); w.StepUntil(function() return mill._sent end, 11, "a small turn")
	w.Blow(6); w.Step(20); eq(mill._sent, nil, "now not enough to go out for")
end)

test("the wind changes in the middle: he goes on, stops, or goes round to the other side of the pole", function()
	local w, mill, folk = World()
	w.Blow(90)
	w.StepUntil(function() return w.Angle(mill.unitID) > 10 end, 1000, "under way")
	local man, before = Pusher(w, folk), w.Angle(mill.unitID)
	w.Blow(50); w.Step(1); truthy(w.Angle(mill.unitID) > before, "without a pause"); eq(Pusher(w, folk), man)
	w.StepUntil(function() return not Unit(w, man).on end, 1000, "there"); near(w.Angle(mill.unitID), 35 * math.sin(math.rad(50)), 0.01)
	w.Blow(90); w.StepUntil(function() return Pusher(w, folk) end, 1000, "again"); w.Step(10)
	man = Pusher(w, folk)
	w.Blow(-90); w.Step(11)
	truthy(not Pusher(w, folk) or PIECE[Unit(w, man).piece] == "push_east", "nobody pulls it")
	w.StepUntil(function() local p = Pusher(w, folk); return p and PIECE[Unit(w, p).piece] == "push_east" end, 200, "round the end of it")
	w.StepUntil(function() return w.Angle(mill.unitID) < 0 end, 1000, "on the way back")
	local at = w.Angle(mill.unitID)
	w.Blow(math.deg(math.asin(at / 35))); w.Step(11)
	near(w.Angle(mill.unitID), at, 0.01, "it is well as it is"); truthy(not Pusher(w, folk))
end)

test("the way to the tail is blocked: he tries now and then, and nothing is said", function()
	local w, mill, folk = World()
	local move = w.G.Spring.SetUnitMoveGoal
	w.G.Spring.SetUnitMoveGoal = function(id, ...) move(id, ...); w.units[id].goal = nil end
	w.Blow(90)
	local logged = #w.log
	w.Step(9000)
	truthy(w.sent > 5 and w.sent < 60, "sent " .. w.sent .. " times in five minutes"); eq(#w.log, logged); eq(w.Angle(mill.unitID), 0)
	w.G.Spring.SetUnitMoveGoal = move
	w.StepUntil(function() return w.Angle(mill.unitID) > 34.99 end, 3000, "turned after all")
end)

test("stopped a little short of it, that will do", function()
	local w, mill = World({ stopShort = 14 })
	w.Blow(90); w.StepUntil(function() return w.Angle(mill.unitID) > 34.99 end, 1500, "turned")
end)

for _, how in ipairs({ "removed", "destroyed", "destroyed, and he was thrown clear by the engine" }) do
	test("the mill is " .. how .. " in the middle: he is alive, on the ground, and where he was", function()
		local w, mill, folk = World()
		w.Blow(90); w.StepUntil(function() return w.Angle(mill.unitID) > 10 end, 1000, "under way")
		local man = Pusher(w, folk)
		local u = Unit(w, man)
		local x, z = u.x, u.z
		if how == "removed" then w.G.GG.Stations.Clear(mill) end
		if how:find("thrown") then u.on, u.x, u.z = nil, u.x + 50, u.z - 50 end
		w.G.Spring.DestroyUnit(mill.unitID)
		truthy(Unit(w, man) == u and not u.on); eq(u.y, 0); near(u.x, x, 3); near(u.z, z, 3); eq(man._station, nil); eq(man._tool, nil)
		w.Step(100)
	end)
end

test("placed finished or loaded, it is turned at once and with nobody; a site is not turned until it is built", function()
	local w, mill, folk = World()
	w.wind = 90
	local second = w.G.GG.State.classes.producer:Begin("pushmill", X + 600, 0, Z, 0, true)
	w.Step(2); near(w.Angle(second.unitID), 35, 0.01); w.Step(30); eq(second._sent, nil)
	w, mill, folk = World({ build = true })
	w.Blow(90); w.Step(100); eq(w.Angle(mill.unitID), 0); eq(mill._sent, nil); eq(w.sent, 0)
end)

test("a save while it is waiting is turned at once by the load, as ever", function()
	local w, mill, _, State = World({ folk = 0 })
	w.Blow(90); w.Step(50); eq(w.Angle(mill.unitID), 0)
	truthy(w.G.GG.SaveLoad.Restore(w.G.GG.SaveLoad.Capture())); w.Step(2)
	State.ForEach(function(o) if o.type == "producer" then near(w.Angle(o.unitID), 35, 0.01) end end)
end)

test("a save in the middle of a push loads with him beside the tail, and he goes on with it", function()
	local w, mill, folk, State = World()
	w.Blow(90); w.StepUntil(function() return w.Angle(mill.unitID) > 10 end, 1000, "under way"); w.Step(7)
	local man, angle = Pusher(w, folk), w.Angle(mill.unitID)
	local x, z, oid, millOid = Unit(w, man).x, Unit(w, man).z, man.oid, mill.oid
	local saved = w.G.GG.SaveLoad.Capture()
	truthy(Unit(w, man).on, "saving moves nobody"); eq(man.xyz[1], x); eq(man.xyz[2], 0); eq(man.xyz[3], z)
	truthy(not saved:find("_sent", 1, true) and not saved:find("_station", 1, true))
	truthy(w.G.GG.SaveLoad.Restore(saved))
	man, mill = State.Get(oid), State.Get(millOid)
	near(Unit(w, man).x, x, 0.1); truthy(not Unit(w, man).on)
	w.Step(1); near(w.Angle(mill.unitID), angle, 1.5, "as far as it had got")
	w.Step(15); truthy(Unit(w, man).on, "at it again")
	w.StepUntil(function() return w.Angle(mill.unitID) > 34.99 end, 1000, "turned")
end)

test("the mill makes as much as one that nobody turns, and both of its folk are hands", function()
	local made = {}
	for i, wind in ipairs({ 0, 90 }) do
		local w, mill = World()
		eq(mill:Hands(), math.huge)
		for turn = 1, 10 do w.Blow(turn % 2 == 0 and -wind or wind); w.Step(450) end
		made[i] = mill:Stock("flour")
		truthy(wind == 0 or w.sent > 10, "it was turned all the while"); truthy(w.scriptOf[mill.unitID].spinning)
	end
	truthy(made[1] > 100); eq(made[2], made[1])
end)

test("the saw pit has its two places, and none on call", function()
	local w = World()
	local pit = { defName = "saw_pit" }
	eq(#w.G.GG.Stations.Of(pit), 2); eq(w.G.GG.Stations.Of({ defName = "pushmill" }), false)
end)

-- where the ankle is, forward of the hips' place and up, from the turns of a leg
local function Ankle(s, MAN, side)
	local hip, knee, foot = MAN[side .. "thigh"], MAN[side .. "leg"], MAN[side .. "foot"]
	local function Turned(y, z, a) return y * math.cos(a) - z * math.sin(a), y * math.sin(a) + z * math.cos(a) end
	local y, z = Turned(foot.y, foot.z, s.at[side .. "leg1"] or 0)
	y, z = Turned(y + knee.y, z + knee.z, s.at[side .. "thigh1"] or 0)
	return z + hip.z, y + hip.y + MAN.pelvis.y + (s.at.pelvismove2 or 0)
end

for _, sex in ipairs({ "folk_male", "folk_female" }) do for _, way in ipairs({ 90, -90 }) do
	test("legs and body agree: the feet of a " .. sex .. " are on the ground and do not slide, wind from " .. way, function()
		local w, mill, folk
		repeat w, mill, folk = World({ folkScripts = true, folk = 1 }) until folk[1].defName == sex
		w.Step(30); w.Blow(way)
		w.StepUntil(function() return Pusher(w, folk) end, 600, "at the tail")
		local man = folk[1]
		local s, u = w.scriptOf[man.unitID], Unit(w, man)
		w.Step(30)
		local last, x, z = {}, u.x, u.z
		local slid, walked, steps, highest = 0, 0, 0, 0
		while true do
			w.Step(1)
			if not Unit(w, man).on then break end
			local d = math.sqrt((u.x - x) ^ 2 + (u.z - z) ^ 2)
			x, z = u.x, u.z
			if d < 0.01 then break end
			local low = {}
			for _, side in ipairs({ "l", "r" }) do
				local fwd, up = Ankle(s, FOLK[man.defName].pieces, side)
				low[side] = up
				-- a foot that is flat on the ground goes back as fast as he goes forward
				if last[side] and up < 1 and fwd < last[side] - 0.02 then slid, walked, steps = slid + (last[side] - fwd - d), walked + d, steps + 1 end
				last[side] = fwd
			end
			highest = math.max(highest, math.min(low.l, low.r))
		end
		truthy(steps > 100, "he walked: " .. steps)
		truthy(math.abs(slid) < 0.08 * walked, sex .. " slid " .. slid .. " in " .. walked)
		truthy(highest < 1.5 and highest > 0.5, "one foot is always down: " .. highest)
		w.Step(72)
		truthy(s.at.torso1 == 0 and s.at.lthigh1 == 0 and s.at.pelvismove2 == 0, "and stands up straight when it is done")
	end)
end end

test("if the mill stands still, so do his legs", function()
	local w, _, folk = World({ folkScripts = true, folk = 1 })
	w.Step(30)
	local s = w.scriptOf[folk[1].unitID]
	Unit(w, folk[1]).on = 9999 -- held by something that does not move
	s.env.Carry("push_west"); w.Step(60)
	local a = s.at.lthigh1
	w.Step(60); eq(s.at.lthigh1, a); truthy(s.at.torso1 > 0.4, "bent to it")
end)

print(string.format("tailpole: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
