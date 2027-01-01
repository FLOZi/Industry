-- texlua tests/test_folk.lua
-- What folk wear (folk_looks.lua) and how they walk (folk_walk.lua, Folk.lua), against the real models
local failed = 0
local function check(cond, msg) if not cond then failed = failed + 1; print("FAIL " .. msg) end end
local H = dofile("tests/harness.lua")
local Looks, Walks = dofile("LuaRules/Configs/folk_looks.lua"), dofile("LuaRules/Configs/folk_walk.lua")

-- The pieces of an .s3o: list of names, and seen[name] = it has something to see
local function Model(path)
	local f = assert(io.open(path, "rb"))
	local d = f:read("*a")
	f:close()
	local function int(at) local a, b, c, e = d:byte(at + 1, at + 4); return a + b * 256 + c * 65536 + e * 16777216 end
	local function str(at) return d:match("^[^%z]*", at + 1) end
	local names, seen = {}, {}
	local function Walk(at)
		local name = str(int(at))
		names[#names + 1] = name
		seen[name] = int(at + 28) > 0 and int(at + 28) / 3 -- how many triangles
		for i = 0, int(at + 4) - 1 do Walk(int(int(at + 8) + 4 * i)) end
	end
	Walk(int(36))
	return names, seen, d
end

local FILES = { folk_male = "Objects3d/Folk/folk_man.s3o", folk_female = "Objects3d/Folk/folk_woman.s3o" }
local SPEED = 0.6

-- The real script, on a unit with the model's pieces
local function Unit(defName, names, unitID)
	local u = { turns = {}, angle = {}, hidden = {}, speed = SPEED, frame = 0, takes = {}, drop = 0, x = 0, push = 0 }
	local pieces, threads = {}, {}
	local current
	for i, name in ipairs(names) do pieces[name] = i end
	u.pieces = pieces
	local env
	env = setmetatable({
		script = {}, unitID = unitID or 7, unitDef = { name = defName, speed = SPEED * 30 }, x_axis = 1, y_axis = 2, z_axis = 3,
		GG = { Folk = { looks = Looks, walk = Walks } },
		piece = function(name) return assert(pieces[name], name) end,
		Show = function(p) u.hidden[assert(p)] = nil end,
		Hide = function(p) u.hidden[assert(p)] = true end,
		Turn = function(p, axis, angle, speed)
			assert(p and (axis == 1 or axis == 2) and speed > 0 and speed < 100, "a turn of a piece, at some speed")
			u.angle[p] = angle
			u.turns[p .. "/" .. axis] = angle
			u.turned = u.frame
		end,
		Move = function(p, axis, to, speed) assert(p == pieces.pelvis and axis == 2 and speed > 0); u.drop = to end,
		SetSignalMask = function(mask) current.mask = mask end,
		Signal = function(mask) for _, t in ipairs(threads) do if t.mask == mask then t.co = nil end end end,
		Sleep = function(ms)
			if current.mask then u.takes[#u.takes + 1] = math.floor(ms / 33) end
			 coroutine.yield(math.max(math.floor(ms / 33), 1))
		end,
		StartThread = function(fn, arg) threads[#threads + 1] = { co = coroutine.create(function() fn(arg) end), at = u.frame } end,
		Spring = {
			GetUnitPieceMap = function() return pieces end,
			GetUnitVelocity = function() return 0, 0, u.speed, u.speed end,
			GetUnitPosition = function() return u.x, 0, 0 end,
			GetUnitTransporter = function() return u.on end,
			GetGameFrame = function() return u.frame end,
			SetUnitNanoPieces = function() end,
		},
	}, { __index = _G })
	if setfenv then setfenv(assert(loadfile("Scripts/Folk.lua")), env)() else assert(loadfile("Scripts/Folk.lua", "t", env))() end
	u.env = env
	env.StartThread(env.script.Create)
	function u.Run(frames)
		for _ = 1, frames do
			for _, t in ipairs(threads) do
				if t.co and t.at <= u.frame then
					local co = t.co
					current = t
					local ok, wait = coroutine.resume(co)
					assert(ok, wait)
					if coroutine.status(co) == "dead" then t.co = nil else t.at = u.frame + wait end
				end
			end
			u.frame = u.frame + 1
			u.x = u.x + u.push
		end
	end
	return u
end

for defName, path in pairs(FILES) do
	local names, seen, data = Model(path)
	local has = {}
	for _, name in ipairs(names) do has[name] = true end
	for _, texture in ipairs({ "folk.png", "folk2.png" }) do
		check(data:find(texture, 1, true), defName .. " uses " .. texture)
		local f = io.open("UnitTextures/" .. texture, "rb")
		check(f, texture .. " exists")
		if f then f:close() end
	end
	for _, name in ipairs(names) do
		check((name:find("_", 1, true) ~= nil) == (seen[name] ~= false), defName .. ": only what is seen has a _ in its name: " .. name)
	end
	for _, name in ipairs({ "lhand", "rhand", "lshoulder", "rshoulder", "carry", "back" }) do
		check(has[name], defName .. " has a place for goods: " .. name)
	end

	-- every look there can be
	local u = Unit(defName, names)
	local choices, used, count = Looks[defName].choices, {}, 0
	local function Each(i, look)
		if i > #choices then
			count = count + 1
			local worn, n = Looks.Worn(defName, look), 0
			for name in pairs(worn) do
				n = n + 1
				used[name] = true
				if not seen[name] then check(false, defName .. " has no piece " .. name) end
			end
			u.env.Dress(look)
			local showing = 0
			for name, p in pairs(u.pieces) do
				if seen[name] and not u.hidden[p] then
					showing = showing + 1
					if not worn[name] then check(false, name .. " should be hidden") end
				end
			end
			if showing ~= n then check(false, "all that is worn is shown") end
			return
		end
		for k = 1, choices[i][2] do look[choices[i][1]] = k; Each(i + 1, look) end
	end
	Each(1, {})
	check(count == (defName == "folk_male" and 288 or 648), defName .. ": looks: " .. count)
	for name in pairs(seen) do check(not seen[name] or used[name], defName .. ": somebody wears " .. name) end
	check(next(Looks.Worn(defName, {})) and next(Looks.Worn(defName, { hair = 99 })), "a look with something missing or unknown will do")

	-- the walk
	local walk = Walks[defName]
	for _, pose in ipairs(walk.poses) do
		for _, list in ipairs({ pose.x, pose.y }) do
			for name in pairs(list) do check(has[name] and not seen[name], defName .. " turns a joint: " .. name) end
		end
	end
	for _, speed in ipairs({ SPEED, SPEED * 0.8, SPEED * 0.4 }) do
		u = Unit(defName, names)
		u.speed = speed
		u.env.script.StartMoving()
		u.Run(60) -- (the first pose or two are at the usual speed)
		u.takes = {}
		u.Run(600)
		local cycles = #u.takes / #walk.poses
		check(math.abs(cycles * walk.cycle / (600 * speed) - 1) < 0.03, defName .. ": strides cover the ground at " .. speed)
	end
	u.env.script.StartMoving() -- again, as the engine may
	u.Run(30)
	u.env.script.StopMoving()
	local last = u.frame
	u.Run(100)
	check(u.turned == last and u.drop == 0, "and stops")
	for _, angle in pairs(u.angle) do check(angle == 0, "standing straight") end
	u.speed = 0
	u.env.script.StartMoving()
	u.Run(200)
	check(u.turned > last, "held up, it marks time")

	-- arms that hold something do not swing, and drop when it is put down
	for pose, arms in pairs(walk.hold) do
		u = Unit(defName, names)
		u.env.Carry(pose)
		local function Held() for name, a in pairs(arms) do if math.abs(u.turns[u.pieces[name] .. "/1"] - math.rad(a)) > 1e-9 then return false end end return true end
		check(Held(), defName .. " holds: " .. pose)
		u.env.script.StartMoving()
		for _ = 1, 40 do u.Run(1); if not Held() then check(false, "still held on the way") break end end
		check(math.abs(u.angle[u.pieces.lthigh]) > 0 or math.abs(u.angle[u.pieces.rthigh]) > 0, "walking")
		u.env.script.StopMoving()
		check(Held(), "and after")
		u.env.Carry(nil)
		for name in pairs(arms) do check(u.turns[u.pieces[name] .. "/1"] == 0, "put down") end
	end

	-- at work: the body goes through the poses, walking or not, and straightens up afterwards
	for pose, work in pairs(walk.work) do
		for _, p in ipairs(work) do
			check(p.frames >= 1, pose .. ": poses take time")
			for axis, list in pairs({ x = p.x, y = p.y }) do
				for name in pairs(list) do
					check(has[name] and not seen[name], defName .. " turns a joint: " .. name)
					check(work[1][axis][name], pose .. ": the first pose has all that moves: " .. name)
				end
			end
		end
		for _, moving in ipairs({ false, true }) do
			u = Unit(defName, names)
			if moving then u.env.script.StartMoving() end
			u.env.Carry(pose, true)
			local first = u.turns[u.pieces.ruparm .. "/1"]
			u.Run(60)
			check(first == math.rad(work[1].x.ruparm) and u.turns[u.pieces.ruparm .. "/1"] == first, "ready, but not at work: " .. pose)
			u.env.Carry(pose)
			local places = {}
			for _ = 1, 200 do
				u.Run(1)
				for _, name in ipairs({ "torso", "ruparm" }) do
					for axis = 1, 2 do places[name .. axis .. tostring(u.turns[u.pieces[name] .. "/" .. axis])] = true end
				end
			end
			local n = 0
			for _ in pairs(places) do n = n + 1 end
			local own, count = {}, 0 -- as many as its own poses have, and how it started
			for _, p in ipairs(work) do
				for axis, list in pairs({ p.x, p.y }) do
					for _, name in ipairs({ "torso", "ruparm" }) do
						local key = name .. axis .. tostring(list[name])
						if not own[key] then own[key] = true; count = count + 1 end
					end
				end
			end
			check(n >= 5 and n <= count + 4, pose .. ": works, and the walk does not get in the way: " .. n)
			if moving then check(u.turns[u.pieces.lthigh .. "/1"] ~= 0, "the legs go on walking"); u.env.script.StopMoving() end
			u.env.Carry(nil)
			u.Run(100)
			for _, angle in pairs(u.turns) do check(angle == 0, pose .. ": straight again") end
		end
	end

	-- pushing is a walk too: all the same joints in every pose (test_tailpole.lua has them do it)
	for pose, push in pairs(walk.push) do
		check(push.cycle > 0 and #push == 6, pose .. ": as many poses as the walk")
		for _, p in ipairs(push) do
			for name in pairs(p.x) do check(has[name] and not seen[name] and push[1].x[name], defName .. " turns a joint: " .. name) end
			for name in pairs(push[1].x) do check(p.x[name], pose .. ": in every pose: " .. name) end
		end
	end

	-- an ordinary walk and stop, wherever the watch for pushes is in its round
	for extra = 0, 7 do
		u = Unit(defName, names)
		u.Run(20)
		u.push = SPEED
		u.env.script.StartMoving()
		u.Run(30 + extra)
		u.push = 0
		u.env.script.StopMoving()
		local stopped = u.frame
		u.Run(60)
		check(u.turned <= stopped, "no false step after stopping")
	end

	-- pushed by others, which the engine does not tell the script
	u = Unit(defName, names)
	u.speed = 0
	u.Run(60)
	check(not u.turned, "nobody touches them: they stand still")
	u.push = 0.4
	u.Run(60)
	check(u.turned and u.turned > 100, "pushed along, they take steps")
	u.push = 0
	u.Run(60)
	last = u.turned
	u.Run(60)
	check(u.turned == last and u.drop == 0, "and stop when it does")
	for _, angle in pairs(u.angle) do check(angle == 0, "standing straight again") end
end

-- Hats: the odds, what goes under a flat cap, and the numbers in saves from before there were any
do
	local _, triangles = Model(FILES.folk_male)
	for _, defName in ipairs({ "folk_male", "folk_female" }) do
		for _, choice in ipairs(Looks[defName].choices) do
			check(not choice[3] or #choice[3] == choice[2], defName .. ": odds for each " .. choice[1])
		end
	end
	local function Hat(look)
		for name in pairs(Looks.Worn("folk_male", look)) do if name:find("^hat_") then return name end end
		return "none"
	end
	check(Hat({ hat = 1 }) == "hat_cap" and Hat({ hat = 2 }) == "hat_felt" and Hat({ hat = 3 }) == "none", "the old numbers mean what they did")
	math.randomseed(1851)
	local MANY, had = 20000, {}
	for _ = 1, MANY do
		local look = Looks.Random("folk_male")
		local hat = Hat(look)
		had[hat] = (had[hat] or 0) + 1
	end
	for hat, share in pairs({ hat_cap = 0.1, hat_felt = 0.2, none = 0.2, hat_flat1 = 0.2, hat_flat2 = 0.15, hat_flat3 = 0.15 }) do
		check(math.abs((had[hat] or 0) / MANY - share) < 0.015, hat .. ": as common as it should be: " .. (had[hat] or 0) / MANY)
	end
	for hat = 4, 6 do
		for hair = 1, 4 do
			for top = 1, 3 do
				local worn, n = Looks.Worn("folk_male", { hair = hair, beard = 2, hat = hat, top = top, legs = 1 }), 0
				for name in pairs(worn) do n = n + triangles[name] end
				check(n >= 700 and n <= 900, "triangles seen in a flat cap: " .. n)
				check(worn["sides_" .. hair] and not worn["hair_" .. hair], "no crown of hair to come through it")
			end
		end
	end
end

-- Nobody is made on top of somebody else
do
	local w = H.New({})
	local spots = {}
	w.G.Spring.GetUnitsInCylinder = function(x, z, r)
		local ids = {}
		for id, s in pairs(spots) do if (s[1] - x) ^ 2 + (s[2] - z) ^ 2 < r * r then ids[#ids + 1] = id end end
		return ids
	end
	w.G.Spring.TestMoveOrder = function(_, x) return x > 490 end -- a wall on one side
	for i = 1, 10 do
		local worker = w.G.GG.State.classes.worker:Begin(500, 0, 500)
		local x, z = worker.xyz[1], worker.xyz[3]
		check(i > 1 or (x == 500 and z == 500), "the first is where they were put")
		check(x > 490 and math.abs(x - 500) < 60 and math.abs(z - 500) < 60, "near by, and not in the wall")
		for _, s in ipairs(spots) do check((s[1] - x) ^ 2 + (s[2] - z) ^ 2 >= 16 ^ 2, "with room round them") end
		spots[i] = { x, z }
	end
end

-- Work with others: whenever each began, they are at the same pose at the same time. And someone who is
-- attached to a building did not walk there
do
	local names = Model(FILES.folk_male)
	local a, b = Unit("folk_male", names, 7), Unit("folk_male", names, 12)
	a.Run(5); a.env.Carry("saw"); b.Run(31); b.env.Carry("saw"); a.Run(100); b.Run(74)
	for _ = 1, 100 do
		a.Run(1); b.Run(1)
		check(a.frame == b.frame and a.turns[a.pieces.ruparm .. "/1"] == b.turns[b.pieces.ruparm .. "/1"], "in step at " .. a.frame)
	end
	local thigh = a.pieces.lthigh .. "/1"
	local before = a.turns[thigh]
	a.x, a.on = a.x + 40, 3; a.Run(20); check(a.turns[thigh] == before, "put in the pit, not walking")
	a.x, a.on = a.x - 40, nil; a.Run(20); check(a.turns[thigh] == before, "nor when let out")
	a.env.script.StartMoving(); a.Run(5); a.on = 3; a.Run(60); check(a.turns[thigh] == 0, "and stops if they were")
end

-- In the game: men and women, each with a look that is kept in a save
local w = H.New({})
local State = w.G.GG.State
local sexes = {}
for _ = 1, 60 do
	local worker = State.classes.worker:Begin(500, 0, 500)
	sexes[worker.defName] = (sexes[worker.defName] or 0) + 1
	check(worker.look and worker.look.hair, "someone new has a look")
end
check((sexes.folk_male or 0) > 10 and (sexes.folk_female or 0) > 10, "there are men and women")
local before = {}
State.ForEach(function(o) if o.type == "worker" then before[o.oid] = { o.defName, o.name, o.look.hair, o.look.hat, o.look.top } end end)
local someone = next(before)
State.Get(someone).look = nil -- as in a save from before there were looks
local SaveLoad = w.G.GG.SaveLoad
check(SaveLoad.Restore(SaveLoad.Capture()), "it loads")
for oid, was in pairs(before) do
	local o = State.Get(oid)
	check(o and o.defName == was[1] and o.name == was[2] and o.look, "the same person")
	check(oid == someone or (o.look.hair == was[3] and o.look.hat == was[4] and o.look.top == was[5]), "in the same clothes")
end

print(failed == 0 and "folk: ok" or (failed .. " failed"))
os.exit(failed == 0 and 0 or 1)
