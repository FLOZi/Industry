-- texlua tests/test_gate_script.lua
-- Runs the real unit scripts (Field_Gate.lua and Building.lua) with folk walking by
local failed = 0
local function check(cond, msg) if not cond then failed = failed + 1; print("FAIL " .. msg) end end

-- A script for a unit with these pieces, standing at 0, 0. u.Run(ms, each) lets time pass
local function Unit(file, pieces, opts)
	local u = { angle = {}, turns = {}, hidden = {}, folk = {}, build = opts.build or 1, time = 0 }
	local threads = {}
	local env
	local function Load(name)
		local path = "Scripts/" .. name
		if setfenv then return setfenv(assert(loadfile(path)), env)() end
		return assert(loadfile(path, "t", env))()
	end
	env = setmetatable({
		script = {}, unitID = 1, unitDefID = 1, unitDef = { name = opts.name or "field_gate", customParams = { costs = "{timber=2}" } },
		y_axis = 2, include = Load,
		piece = function(...)
			local list = {}
			for i, name in ipairs({ ... }) do list[i] = pieces[name] end
			return (table.unpack or unpack)(list)
		end,
		Show = function(p) assert(p, "no such piece"); u.hidden[p] = nil end,
		Hide = function(p) assert(p, "no such piece"); u.hidden[p] = true end,
		Turn = function(p, axis, angle, speed)
			assert(p and axis == 2)
			u.angle[p] = angle
			u.turns[#u.turns + 1] = { piece = p, angle = angle, speed = speed, time = u.time }
		end,
		Sleep = function(ms) coroutine.yield(ms) end,
		StartThread = function(fn, ...) local args = { ... }; threads[#threads + 1] = { co = coroutine.create(function() return fn(unpack(args)) end), at = u.time } end,
		Spring = {
			GetUnitHealth = function() return 1, 1, 0, 0, u.build end,
			SetUnitHealth = function(_, t) u.build = t.build end,
			GetUnitBuildFacing = function() return opts.facing or 0 end,
			SetUnitBlocking = function() end,
			GetUnitPosition = function(id) if id == 1 then return 0, 0, 0 end local f = u.folk[id]; return f.x, 0, f.z end,
			GetUnitVelocity = function(id)
				if id == 1 then return 0, 0, 0, 0 end
				local f = u.folk[id]
				return f.vx, 0, f.vz, math.sqrt(f.vx ^ 2 + f.vz ^ 2)
			end,
			GetUnitsInCylinder = function(_, _, r)
				local ids = { 1 }
				for id, f in pairs(u.folk) do if f.x ^ 2 + f.z ^ 2 < r * r then ids[#ids + 1] = id end end
				return ids
			end,
		},
	}, { __index = _G })
	table.unserialize = table.unserialize or function() return { timber = 2 } end
	Load(file)
	u.env = env
	env.StartThread(env.script.Create)
	function u.Run(ms, each)
		local stop = u.time + ms
		while u.time < stop do
			for i = 1, #threads do
				local t = threads[i]
				while t.co and t.at <= u.time do
					local ok, wait = coroutine.resume(t.co)
					assert(ok, wait)
					if coroutine.status(t.co) == "dead" then t.co = nil else t.at = t.at + wait end
				end
			end
			if each then each() end
			u.time = u.time + 1000 / 30
			for _, f in pairs(u.folk) do f.x, f.z = f.x + f.vx, f.z + f.vz end
		end
	end
	return u
end
local BASE, GATE, PEG = 1, 2, 3
local function Gate(opts) return Unit("Field_Gate.lua", { base = BASE, gate = GATE, peg = PEG }, opts or {}) end
local function open(u) return math.abs(u.angle[GATE] or 0) > 1 end

-- walking through, each way
for _, way in ipairs({ 1, -1 }) do
	local u = Gate()
	u.folk[2] = { x = 3, z = 90 * way, vx = 0, vz = -1.6 * way }
	local through, opened
	u.Run(6000, function()
		local z = u.folk[2].z * way
		if z > 50 then check(not open(u), "still shut at a distance") end
		if z > 0 and z < 6 then
			through = true
			check(open(u) and u.angle[GATE] * way > 0, "open, and away from whoever is coming")
			opened = u.time - u.turns[1].time
			check(opened > 600, "with time to get out of the way: " .. opened)
		end
		if z < 0 and z > -24 then check(open(u), "not shut on them") end
	end)
	check(through, "they came through")
	check(not open(u) and #u.turns == 2, "opened once and shut once")
end

-- facing another way: placed facing east, and turned by the field
local u = Gate({ facing = 1 })
u.env.FaceOut(math.pi / 2 + 0.5)
check(math.abs(u.angle[BASE] - 0.5) < 1e-6, "turned from the way it was placed")
local h = math.pi / 2 + 0.5
u.folk[2] = { x = 60 * math.sin(h), z = 60 * math.cos(h), vx = -1.6 * math.sin(h), vz = -1.6 * math.cos(h) }
u.Run(1000)
check(open(u) and u.angle[GATE] > 0, "opens inwards for someone from outside")

-- who it takes no notice of
u = Gate(); u.folk[2] = { x = 0, z = 10, vx = 0, vz = 0 }; u.Run(3000)
check(#u.turns == 0, "someone standing about")
u = Gate(); u.folk[2] = { x = -60, z = 12, vx = 1.6, vz = 0 }; u.Run(3000)
check(#u.turns == 0, "someone walking past")
u = Gate(); u.folk[2] = { x = 22, z = 60, vx = 0, vz = -1.6 }; u.Run(3000)
check(#u.turns == 0, "someone going round the end")
u = Gate(); u.folk[2] = { x = 0, z = 5, vx = 0, vz = 1.6 }; u.Run(3000)
check(#u.turns == 0, "someone walking away")

-- a stream of folk: held open, not flapping
u = Gate()
for i = 1, 8 do u.folk[i + 1] = { x = 0, z = 40 + i * 30, vx = 0, vz = -1.6 } end
u.Run(12000)
check(#u.turns == 2 and not open(u), "opened once for all of them: " .. #u.turns)

-- not until it is built, and Building.lua copes with having no numbered pieces
u = Gate({ build = 0 })
u.folk[2] = { x = 0, z = 60, vx = 0, vz = -1.6 }
u.Run(1); check(u.hidden[BASE] and u.hidden[GATE] and not u.hidden[PEG], "only a peg from the very first")
u.Run(3000); check(#u.turns == 0, "stays shut while it is being built")
check(u.hidden[BASE] and u.hidden[GATE] and not u.hidden[PEG], "nor seen")
for _ = 1, 10 do u.env.AddUnitBuildProgress(10.001) end
u.Run(200); check(u.build >= 1 and not u.hidden[BASE] and not u.hidden[GATE] and u.hidden[PEG], "built: all there, and the peg gone")
u.folk[2] = { x = 0, z = 60, vx = 0, vz = -1.6 }
u.Run(2000); check(open(u), "then it works")

u = Gate({ build = 0 }); u.Run(100)
for _ = 1, 10 do u.env.AddUnitBuildProgress(9.99999) end
u.Run(200); check(u.build >= 1 and not u.hidden[GATE], "finished even if the steps fall a hair short")

-- a post is the same
u = Unit("Field_Post.lua", { base = 1, peg = 2 }, { build = 0 })
u.Run(500); check(u.hidden[1] and not u.hidden[2], "a post is not seen until it is built")
u.build = 1; u.Run(200); check(not u.hidden[1] and u.hidden[2], "and then it is")
u = Unit("Field_Post.lua", { base = 1, peg = 2 }, { build = 1 })
u.Run(1); check(not u.hidden[1] and u.hidden[2], "one placed ready built is seen at once")

-- Building.lua: numbered pieces still appear one by one
u = Unit("Building.lua", { base = 1, ["1"] = 2, ["2"] = 3 }, { build = 0 })
u.Run(100)
check(u.hidden[2] and u.hidden[3] and not u.hidden[1], "numbered pieces are hidden to begin with")
for _ = 1, 6 do u.env.AddUnitBuildProgress(10) end
check(not u.hidden[2] and u.hidden[3], "the first half shows after half the work")

for _ = 1, 4 do u.env.AddUnitBuildProgress(10) end
check(not u.hidden[3], "and the last when it is finished")

-- one loaded half built carries on from there
local four = { base = 1, ["1"] = 2, ["2"] = 3, ["3"] = 4, ["4"] = 5 }
u = Unit("Building.lua", four, { build = 0.6, name = "cottage" })
u.Run(100)
check(math.abs(u.build - 0.6) < 1e-9, "keeps its progress: " .. u.build)
check(not u.hidden[2] and not u.hidden[3] and u.hidden[4] and u.hidden[5], "two stages of four are up")
for _ = 1, 4 do u.env.AddUnitBuildProgress(10) end
check(u.build >= 1 and not u.hidden[4] and not u.hidden[5], "and it is finished off")
u = Unit("Building.lua", four, { build = 0, name = "cottage" }); u.Run(100)
u.env.AddUnitBuildProgress(60)
check(not u.hidden[2] and not u.hidden[3] and u.hidden[4], "a big step can put up two stages")

-- one created finished stays finished, or its ground plate would not be seen
u = Unit("Building.lua", four, { build = 1, name = "cottage" }); u.Run(100)
check(u.build == 1 and not u.hidden[2] and not u.hidden[5], "finished from the start: " .. u.build)
u = Unit("Building.lua", four, { build = 0, name = "cottage" }); u.Run(100)
check(u.build == 0.01, "a new site starts at 1%")

-- Post_Mill.lua: the sails lean back, and turn while it works
local mill = { base = 1, ["1"] = 2, ["2"] = 3, ["3"] = 4, ["4"] = 5, ["5"] = 6, buck = 7, shaft = 8, push_west = 9, push_east = 10 }
u = Unit("Post_Mill.lua", mill, { build = 1, name = "mill" })
u.env.x_axis, u.env.z_axis = 1, 3
u.env.Turn = function(p, axis, angle) u.leans = u.leans or {}; u.leans[p] = { p, axis, angle }; u.lean = u.leans[8] end
u.env.Spin = function(p, axis, speed) assert(p == 6 and axis == 3); u.spin = speed end
u.env.StopSpin = function(p, axis) assert(p == 6 and axis == 3); u.spin = 0 end
u.Run(100)
check(u.lean and u.lean[1] == 8 and u.lean[2] == 1 and u.lean[3] < 0, "the shaft is tilted up at the front")
check(u.leans[9][3] < -1.5 and u.leans[10][3] > 1.5 and u.leans[9][2] == 2, "whoever pushes faces the way the tail goes")
check(not u.spin, "still, to begin with")
u.env.SetWorking(false); u.Run(5000); check(not u.spin, "and while there is nothing to grind")
u.env.SetWorking(true); check(u.spin and u.spin > 0, "turns when it grinds")
u.env.SetWorking(false); u.Run(2000); check(u.spin > 0, "keeps going through a short break")
u.env.SetWorking(true); u.Run(3000); check(u.spin > 0, "back at work before the sails slowed")
u.env.SetWorking(false); u.Run(3000); check(u.spin > 0, "each break is counted from its own start")
u.Run(2000); check(u.spin == 0, "stops in a long one")

-- and its body turns into the wind, with someone to push it (test_tailpole.lua has the whole of that)
local BUCK = 7
local function Near(a, b) return math.abs((a - b + math.pi) % (2 * math.pi) - math.pi) < 1e-3 end
local function Mill(facing, build)
	local u = Unit("Post_Mill.lua", mill, { build = build, name = "mill", facing = facing })
	u.env.x_axis, u.env.z_axis = 1, 3
	u.env.Turn = function(p, axis, angle, speed)
		if p ~= BUCK then return end
		assert(axis == 2)
		u.angle[p] = angle
		u.turns[#u.turns + 1] = { angle = angle, speed = speed }
	end
	u.env.Spring.UnitScript = { GetPieceRotation = function(p) return 0, (u.angle[p] or 0) % (2 * math.pi), 0 end }
	-- someone is always there, and strong: it is where it is sent at once
	function u.Push() u.env.OnCall(u.env.OnCall(nil)) end
	u.env.Spin = function(_, _, speed) u.spin = speed end
	u.env.StopSpin = function() u.spin = 0 end
	-- What the engine does (CUnit::UpdateWind) when the wind comes from `from`, an angle from +z
	-- (south) towards +x (east), as headings are
	function u.Blow(from)
		local heading = ({ [0] = 0, 16384, 32767, -16384 })[facing] * math.pi / 32768
		u.env.script.WindChanged((math.atan2 or math.atan)(math.sin(from), math.cos(from)) - heading, 0.001)
		if u.build >= 1 then u.Push() end
	end
	-- which way the sails look, in the world
	function u.Looks() return facing * math.pi / 2 + (u.angle[BUCK] or 0) end
	return u
end
local ARC = math.rad(35)
for facing = 0, 3 do
	local front = facing * math.pi / 2
	for _, case in ipairs({ { 0, 0 }, { 90, 35 }, { -90, -35 }, { 180, 0 }, { 30, 17.5 }, { -150, -17.5 } }) do
		-- ready built, or loaded: told of the wind before script.Create has finished
		u = Mill(facing, 1)
		u.Blow(front + math.rad(case[1]))
		check(Near(u.Looks(), front + math.rad(case[2])), "turned " .. case[2] .. " for a wind " .. case[1] .. " from the front, facing " .. facing)
		check(#u.turns == 1 and not u.turns[1].speed, "and is so at once")
		u.Run(100); check(#u.turns == 1, "it is left so")
	end
	-- a wind going all the way round, a little at a time
	u = Mill(facing, 1); u.Blow(front)
	local last = 0
	for deg = 5, 720, 5 do
		u.Blow(front + math.rad(deg))
		local angle = u.angle[BUCK]
		check(math.abs(angle) <= ARC + 1e-6, "never further than its arc")
		check(math.abs(angle - last) < math.rad(10), "and never from one end to the other: " .. deg)
		last = angle
	end
	check(#u.turns > 10 and u.turns[2].speed > 0 and u.turns[2].speed <= math.rad(5), "slowly")
end
-- small shifts are let be, unless they add up
u = Mill(0, 1); u.Blow(0); u.Blow(math.rad(6)); u.Blow(math.rad(-6)); check(#u.turns == 1, "small shifts are let be")
u.Blow(math.rad(12)); check(#u.turns == 2, "small shifts the same way add up")
-- a site
u = Mill(1, 0); u.Blow(0); u.Run(100)
for _ = 1, 9 do u.env.AddUnitBuildProgress(10); u.Blow(math.rad(u.build * 300)) end
check(#u.turns == 0, "it does not turn while it is being built")
u.env.AddUnitBuildProgress(10); u.Blow(0)
check(u.build >= 1 and #u.turns == 1 and Near(u.angle[BUCK], -ARC), "it takes up the wind when it is done")
check(u.turns[1].speed, "and is seen to turn")
-- the sails are not disturbed
u.env.SetWorking(true); u.Blow(math.rad(90))
check(#u.turns == 2 and u.spin > 0, "it turns while it grinds, and the sails go on")
u.env.SetWorking(false); u.Run(5000); u.Blow(math.rad(180))
check(#u.turns == 3 and u.spin == 0, "and while it does not")

-- Bakehouse.lua: the chimney smokes while it bakes, and it has a date
local bakehouse = { base = 1, ["1"] = 2, ["2"] = 3, ["3"] = 4, ["4"] = 5, smoke = 6, year1_1 = 11, year2_8 = 28, year2_9 = 29 }
for i = 0, 9 do bakehouse["year3_" .. i], bakehouse["year4_" .. i] = 30 + i, 40 + i end
local function Bakehouse(build)
	local u = Unit("Bakehouse.lua", bakehouse, { build = build, name = "bakehouse" })
	u.puffs = 0
	u.env.Spring.GetUnitPiecePosDir = function(_, p) assert(p == 6); return 10, 86, 20, 0, 0, 1 end
	u.env.Spring.SpawnCEG = function(name, x, y, z) assert(name == "chimney_smoke" and x == 10 and y == 86 and z == 20); u.puffs = u.puffs + 1 end
	function u.Reads()
		local text = ""
		for place = 1, 4 do for i = 0, 9 do
			local p = bakehouse["year" .. place .. "_" .. i]
			if p and not u.hidden[p] then text = text .. i end
		end end
		return text
	end
	return u
end
u = Bakehouse(1); u.Run(100); check(u.Reads() == "1837", "there before the game began: " .. u.Reads())
u.env.SetYear(1852); check(u.Reads() == "1852", "or in 1852: " .. u.Reads())
u.env.SetYear(1900); check(u.Reads() == "1900", "or in 1900: " .. u.Reads())
u.env.SetYear(12); check(u.Reads() == "1837", "a year it has no figures for: " .. u.Reads())
u = Bakehouse(1); u.env.SetYear(1861); u.Run(100); check(u.Reads() == "1861", "told before it is ready, as after a load: " .. u.Reads())
u = Bakehouse(0); u.Run(100)
for _ = 1, 9 do u.env.AddUnitBuildProgress(10) end
u.Run(100); check(u.Reads() == "", "a site has no date yet")
u.env.AddUnitBuildProgress(10); u.env.SetYear(nil); check(u.Reads() == "1837", "and without a calendar, the usual one")
u = Bakehouse(1); u.Run(3000); u.env.SetWorking(false); u.Run(1000); check(u.puffs == 0, "no smoke without a fire")
u.env.SetWorking(true); u.Run(10000); check(u.puffs > 25 and u.puffs < 50, "smokes as it bakes: " .. u.puffs)
local before = u.puffs
for _ = 1, 5 do u.env.SetWorking(false); u.Run(2000); u.env.SetWorking(true); u.Run(2000) end
check(u.puffs - before > 50 and u.puffs - before < 100, "through short breaks, and no thicker for them: " .. u.puffs - before)
u.env.SetWorking(false); u.Run(9000); before = u.puffs; u.Run(5000); check(u.puffs == before, "stops when the fire is out")

-- Woodmans_Shelter.lua: a faggot for each bundle of firewood
do
	local names, stock = { base = 1, ["1"] = 2, ["2"] = 3, ["3"] = 4, ["4"] = 5 }, { logs = 0, firewood = 0 }
	for i = 1, 5 do names["log" .. i] = 10 + i end
	for i = 1, 30 do names["faggot" .. i] = 100 + i end
	local s = Unit("Woodmans_Shelter.lua", names, { build = 1, name = "woodmans_shelter" })
	s.env.GG = { GetObjectFromID = function() return { Stock = function(_, goods) return stock[goods] end } end }
	local function seen() local n = 0; for i = 1, 30 do if not s.hidden[100 + i] then n = n + 1 end end return n end
	for _, n in ipairs({ 0, 1, 17, 30, 4 }) do stock.firewood = n; s.Run(1500); check(seen() == n, n .. " bundles: " .. seen() .. " seen") end
	check(s.hidden[11], "and no logs for them")
	local f = assert(io.open("Objects3d/Building/woodmans_shelter.s3o", "rb")); local d = f:read("*a"); f:close()
	for i = 1, 30 do check(d:find("faggot" .. i .. "\0", 1, true), "the shelter has a piece faggot" .. i) end
end

-- Cottage.lua: its options, its firewood, and one chimney that smokes while there is a fire
do
	local Looks = dofile("LuaRules/Configs/building_looks.lua")
	-- the pieces that the model really has
	local f = assert(io.open("Objects3d/Building/res_cottage.s3o", "rb")); local d = f:read("*a"); f:close()
	local cottage, name = {}, {}
	for n in d:gmatch("[%w_]+%z") do
		n = n:sub(1, -2)
		if n:match("^option_%a+_%a+_%d$") or n:match("^faggot%d$") or n:match("^smoke%d$") or n:match("^[1-4]$") or n == "base" then
			if not cottage[n] then name[#name + 1] = n; cottage[n] = #name end
		end
	end
	for i = 1, 4 do check(cottage["smoke" .. i] and cottage[tostring(i)], "the cottage has its stages and pots") end
	for i = 1, 8 do check(cottage["faggot" .. i], "and faggot" .. i) end

	local stock = 0
	local function Cottage(x, build)
		local env
		local u = Unit("Building.lua", cottage, { build = build or 1, name = "cottage" })
		u.puffs, u.pots, u.kinds = 0, {}, {}
		u.env.Spring.GetUnitPieceMap = function() return cottage end
		u.env.Spring.GetUnitPosition = function() return x, 0, 48.5 end
		u.env.Spring.GetUnitPiecePosDir = function(_, p) u.pots[name[p]] = true; return 10, 48, 20, 0, 0, 1 end
		u.env.Spring.SpawnCEG = function(n) u.puffs = u.puffs + 1; u.kinds[n] = true end
		u.env.GG = { GetObjectFromID = function() return { Stock = function(_, goods) return goods == "firewood" and stock or 0 end } end }
		u.env.include("Cottage.lua")
		u.env.StartThread(u.env.script.Create)
		u.Run(1)
		function u.Seen(what) return not u.hidden[cottage[what]] end
		function u.Options()
			local list = {}
			for n in pairs(cottage) do if n:find("^option") and u.Seen(n) then list[#list + 1] = n:match("^option_(.*)$") end end
			table.sort(list); return table.concat(list, " ")
		end
		return u
	end

	-- options
	local u = Cottage(100); check(u.Options() == "", "none until it is told")
	u.env.Dress({ door = "red", porch = "hood", stack = "none", gable = "coped", butt = "no", bench = "yes" }); u.Run(100)
	check(u.Options() == "bench_yes_4 door_red_4 gable_coped_3 porch_hood_4 stack_none_3", u.Options())
	u.env.Dress(Looks.Whole("cottage", {})); check(u.Options() == "back_plain_4 door_green_4 stack_mid_3 stack_mid_4", "the plainest: " .. u.Options())
	-- a site: each from its stage on
	u = Cottage(100, 0.01); u.env.Dress({ door = "wood", porch = "leanto", stack = "mid", gable = "plain", butt = "yes", bench = "no" }); u.Run(100)
	check(u.Options() == "" and not u.Seen("1"), "a site has none")
	u.env.AddUnitBuildProgress(30); check(u.Options() == "porch_leanto_1" and u.Seen("1") and not u.Seen("2"), "walls: " .. u.Options())
	u.env.AddUnitBuildProgress(50); check(u.Options() == "porch_leanto_1 porch_leanto_3 stack_mid_3", "roof: " .. u.Options())
	u.env.AddUnitBuildProgress(30); check(u.Options() == "butt_yes_4 door_wood_4 porch_leanto_1 porch_leanto_3 stack_mid_3 stack_mid_4", "done: " .. u.Options())
	-- a lean-to goes up with the rest
	u = Cottage(100, 0.01); u.env.Dress(Looks.Whole("cottage", { back = "leanto" })); u.Run(100)
	u.env.AddUnitBuildProgress(30); check(u.Seen("option_back_leanto_1") and not u.Seen("option_back_leanto_2"), "its walls")
	u.env.AddUnitBuildProgress(80); check(u.Seen("option_back_leanto_4") and not u.Seen("option_back_plain_4"), "and no gutter where the roofs meet")
	-- every choice that has pieces is in the config, every slot has a piece, and the odds come out
	local known = {}
	for _, slot in ipairs(Looks.cottage) do
		for i = 2, #slot do known[slot[1] .. "_" .. slot[i][1]] = true end
		check(table.concat(name, " "):find("option_" .. slot[1] .. "_", 1, true), "there is something to see for " .. slot[1])
	end
	for _, n in ipairs(name) do
		local what = n:match("^option_(%a+_%a+)_%d$")
		check(not what or known[what], "somebody has " .. n)
	end
	math.randomseed(1855)
	local had = {}
	for _ = 1, 10000 do local look = Looks.Random("cottage"); had[look.door] = (had[look.door] or 0) + 1; had["porch " .. look.porch] = (had["porch " .. look.porch] or 0) + 1 end
	check(math.abs(had.green - 3500) < 200 and math.abs(had.blue - 1500) < 200 and math.abs(had["porch none"] - 5000) < 200, "by the odds")
	check(Looks.Random("bakehouse") == nil, "a building with no options has no look")
	check(Looks.Whole("cottage", { door = "purple" }).door == "green", "a choice that is not there")

	-- a faggot for each bundle of firewood
	u = Cottage(100); u.env.Dress(Looks.Whole("cottage", {}))
	for _, n in ipairs({ 0, 1, 5, 8, 3 }) do
		stock = n; u.Run(1500)
		local seen = 0; for i = 1, 8 do if u.Seen("faggot" .. i) then seen = seen + 1 end end
		check(seen == n, n .. " bundles, " .. seen .. " seen")
	end

	-- smoke
	local before
	do -- (the weavers' cottages: a pot on each stack, their options, and the wood at the back)
		local f = assert(io.open("Objects3d/Building/res_weavers.s3o", "rb")); local d = f:read("*a"); f:close()
		local pieces, names, pots = {}, {}, {}
		for n in d:gmatch("[%w_]+%z") do
			n = n:sub(1, -2)
			if (n:match("^option_%a+_%a+_%d$") or n:match("^faggot%d+$") or n:match("^smoke%d$") or n:match("^[1-5]$")) and not pieces[n] then names[#names + 1] = n; pieces[n] = #names end
		end
		local function Row(look, build)
			local w = Unit("Building.lua", pieces, { build = build or 1, name = "cottage" })
			w.env.Spring.GetUnitPieceMap = function() return pieces end
			w.env.Spring.GetUnitPosition = function() return 532, 0, 48.5 end
			w.env.Spring.GetUnitPiecePosDir = function(_, p) pots[names[p]] = (pots[names[p]] or 0) + 1; return 0, 60, 0, 0, 0, 1 end
			w.env.Spring.SpawnCEG = function() end
			w.env.GG = { GetObjectFromID = function() return { Stock = function(_, goods) return goods == "firewood" and stock or 0 end } end }
			w.env.include("Weavers_Cottages.lua"); w.env.StartThread(w.env.script.Create); w.Run(1)
			w.env.Dress(Looks.Whole("weavers_cottages", look)); pots = {}
			function w.Seen(what) return pieces[what] and not w.hidden[pieces[what]] end
			return w
		end
		stock = 11
		local w = Row({}); w.Run(1500)
		local seen = 0; for i = 1, 16 do check(pieces["faggot" .. i], "faggot" .. i); if w.Seen("faggot" .. i) then seen = seen + 1 end end
		check(seen == 11, "eleven bundles at the back: " .. seen)
		check(w.Seen("option_porch_leanto_1") and w.Seen("option_endstack_yes_3") and w.Seen("option_doorm_green_5") and not w.Seen("option_doorm_red_5"), "as it was before there were options")
		for _ = 1, 10 do w.env.SetFire("firewood"); w.Run(333) end
		local n = 0; for _, puffs in pairs(pots) do n = n + 1; check(puffs < 8, "thin smoke from each: " .. puffs) end
		check(n == 3 and pots.smoke6 and (pots.smoke1 or pots.smoke2), "three pots smoke: " .. n)
		w.env.SetFire(false); w.Run(1000); pots = {}; w.Run(2000); check(not next(pots), "and none when the fire is out")
		w.env.SetFire("firewood"); w.Run(1000); n = 0; for _ in pairs(pots) do n = n + 1 end; check(n == 3, "and all again: " .. n)
		w = Row({ endstack = "no", porch = "none" }); w.Run(100); w.env.SetFire("firewood"); w.Run(3000)
		n = 0; for _ in pairs(pots) do n = n + 1 end
		check(n == 2 and not pots.smoke6, "no smoke where there is no stack"); check(w.Seen("option_endstack_no_4") and not w.Seen("option_endstack_yes_5") and not w.Seen("option_porch_leanto_1"), "nor a porch")
		w = Row({}, 0.01); w.Run(100); check(not w.Seen("option_porch_leanto_1"), "a site has none")
		w.env.AddUnitBuildProgress(20); check(w.Seen("option_porch_leanto_1") and not w.Seen("option_porch_leanto_4"), "the porch goes up with the walls")
		-- every piece is somebody's, and every choice that should be seen is
		local known, all = {}, table.concat(names, " ")
		for _, slot in ipairs(Looks.weavers_cottages) do
			check(all:find("option_" .. slot[1] .. "_", 1, true), "there is something to see for " .. slot[1])
			for i = 2, #slot do
				known[slot[1] .. "_" .. slot[i][1]] = true
				if slot[1]:find("^door") then check(all:find("option_" .. slot[1] .. "_" .. slot[i][1] .. "_5", 1, true), "a door for " .. slot[1] .. " " .. slot[i][1]) end
			end
		end
		for _, name in ipairs(names) do local what = name:match("^option_(%a+_%a+)_%d$"); check(not what or known[what], "somebody has " .. name) end
		stock = 0
	end
	u = Cottage(100); u.Run(5000); u.env.SetFire(false); u.Run(1000); check(u.puffs == 0, "a cold hearth does not smoke")
	for _ = 1, 30 do u.env.SetFire("firewood"); u.Run(333) end
	check(u.puffs > 10 and u.puffs < 21, "thin smoke while it burns: " .. u.puffs)
	check(next(u.pots) and not next(u.pots, next(u.pots)), "from one pot")
	check(u.kinds.hearth_smoke and dofile("effects/hearth_smoke.lua").hearth_smoke.puff.properties, "wood smoke")
	u.env.SetFire(false); u.Run(1000); before = u.puffs; u.Run(3000); check(u.puffs == before, "none when the fire is out")
	u.env.SetFire("peat"); u.Run(3000); check(u.puffs > before, "a fuel with no smoke of its own smokes as wood does")
	local all, ends = {}, {}
	for i = 0, 7 do
		local c = Cottage(100 + 16 * i); c.env.Dress(Looks.Whole("cottage", {})); c.env.SetFire("firewood"); c.Run(3000); all[next(c.pots)] = true
		c = Cottage(100 + 16 * i); c.env.Dress(Looks.Whole("cottage", { stack = "none" })); c.env.SetFire("firewood"); c.Run(3000); ends[next(c.pots)] = true
	end
	check(all.smoke1 and all.smoke2 and all.smoke3 and all.smoke4, "neighbours smoke from different pots")
	check(ends.smoke1 and ends.smoke4 and not ends.smoke2 and not ends.smoke3, "and none from a stack that is not there")
end

-- Builders_Yard.lua: piles for what is in store
local yardPieces = { base = 1, cart = 5, ["1"] = 2, ["2"] = 3, ["3"] = 4 }
for i = 1, 5 do yardPieces["brick" .. i], yardPieces["timber" .. i], yardPieces["stone" .. i] = 10 + i, 20 + i, 30 + i end
local stock = { bricks = 100, timber = 0, stone = 100 }
u = Unit("Builders_Yard.lua", yardPieces, { build = 1, name = "log_buildersyard" })
u.env.GG = { GetObjectFromID = function() return nil end }
local function piles(first) local n = 0; for i = 1, 5 do if not u.hidden[first + i] then n = n + 1 end end return n end
u.Run(500)
check(piles(10) == 0 and piles(20) == 0, "no piles before it is known what is in store")
u.env.GG = { GetObjectFromID = function() return { Stock = function(_, goods) return stock[goods] end } end }
u.Run(1500); check(piles(10) == 3 and piles(20) == 0, "100 bricks: three piles; no timber: none")
check(piles(30) == 3, "and three of stone")
check(not u.hidden[2] and not u.hidden[4], "the yard itself is all there")
stock.bricks, stock.timber = 20, 500
u.Run(1500); check(piles(10) == 1 and not u.hidden[11] and piles(20) == 5, "bricks used, timber brought in")
stock.bricks = 0; u.Run(1500); check(piles(10) == 0, "all gone")
check(u.hidden[5], "no cart to be seen at a yard that has none")
local inYard = true
u.env.GG = { GetObjectFromID = function() return { Stock = function(_, goods) return stock[goods] end, finished = true, CartIn = function() return inYard end } end }
u.Run(1500); check(not u.hidden[5], "the porter's cart stands in the yard")
inYard = false; u.Run(1500); check(u.hidden[5], "and is gone when he is out with it")

print(failed == 0 and "gate_script: ok" or (failed .. " failed"))
os.exit(failed == 0 and 0 or 1)
