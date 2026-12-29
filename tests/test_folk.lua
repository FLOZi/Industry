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
		seen[name] = int(at + 28) > 0
		for i = 0, int(at + 4) - 1 do Walk(int(int(at + 8) + 4 * i)) end
	end
	Walk(int(36))
	return names, seen, d
end

local FILES = { folk_male = "Objects3d/Folk/folk_man.s3o", folk_female = "Objects3d/Folk/folk_woman.s3o" }
local SPEED = 0.6

-- The real script, on a unit with the model's pieces
local function Unit(defName, names, unitID)
	local u = { angle = {}, hidden = {}, speed = SPEED, frame = 0, takes = {}, drop = 0 }
	local pieces, threads = {}, {}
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
			u.turned = u.frame
		end,
		Move = function(p, axis, to, speed) assert(p == pieces.pelvis and axis == 2 and speed > 0); u.drop = to end,
		SetSignalMask = function() end,
		Signal = function() threads = {} end,
		Sleep = function(ms) u.takes[#u.takes + 1] = math.floor(ms / 33); coroutine.yield(math.max(math.floor(ms / 33), 1)) end,
		StartThread = function(fn) threads[#threads + 1] = { co = coroutine.create(fn), at = u.frame } end,
		Spring = {
			GetUnitPieceMap = function() return pieces end,
			GetUnitVelocity = function() return 0, 0, u.speed, u.speed end,
			SetUnitNanoPieces = function() end,
		},
	}, { __index = _G })
	if setfenv then setfenv(assert(loadfile("Scripts/Folk.lua")), env)() else assert(loadfile("Scripts/Folk.lua", "t", env))() end
	u.env = env
	env.script.Create()
	function u.Run(frames)
		for _ = 1, frames do
			for _, t in ipairs(threads) do
				if t.co and t.at <= u.frame then
					local ok, wait = coroutine.resume(t.co)
					assert(ok, wait)
					if coroutine.status(t.co) == "dead" then t.co = nil else t.at = u.frame + wait end
				end
			end
			u.frame = u.frame + 1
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
		check((name:find("_", 1, true) ~= nil) == seen[name], defName .. ": only what is seen has a _ in its name: " .. name)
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
	check(count == (defName == "folk_male" and 144 or 648), defName .. ": looks: " .. count)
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
