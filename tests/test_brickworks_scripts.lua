-- The scripts of the brickworks (Brick_Press.lua, Drying_Yard.lua, Clamp.lua), with the pieces that their models really have.
-- From the repo root:  texlua tests/test_brickworks_scripts.lua
local passed, failed = 0, 0
local function check(ok, msg) if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. msg) end end

-- names of the pieces in an .s3o, and which piece each is part of
local function Pieces(model)
	local f = assert(io.open("Objects3d/Building/" .. model .. ".s3o", "rb")); local d = f:read("*a"); f:close()
	local names = {}
	local function piece(at, parent)
		local name, kids, list = string.unpack("<i4i4i4", d, at + 1)
		name = string.unpack("z", d, name + 1); names[name] = parent or true
		for i = 0, kids - 1 do piece(string.unpack("<i4", d, list + 4 * i + 1), name) end
	end
	piece((string.unpack("<i4", d, 37)))
	return names
end

UnitDefs = {}
local defs = {}
do -- as the engine would read them
	local env = setmetatable({ Building = { New = function(_, t) return t end }, lowerkeys = function(t) return t end }, { __index = _G })
	defs = assert(loadfile("Units/Bricks.lua", "t", env))()
end

local function Unit(name, built)
	local def = defs[name]
	local names = Pieces(def.objectName:match("([^/]+)%.s3o"))
	local u = { names = names, hidden = {}, stock = {}, turn = {}, move = {}, spin = {}, built = built, frame = 0, puffs = 0 }
	local threads, current = {}, nil
	local function real(p) assert(names[p], "no piece " .. tostring(p)); return p end
	local env
	env = setmetatable({
		script = {}, unitID = 1, x_axis = 1, y_axis = 2, z_axis = 3, unitDef = { name = name, customParams = { costs = def.customParams.costs, stores = def.customParams.stores } },
		table = setmetatable({ unserialize = function(t) return t end }, { __index = table }),
		piece = function(...)
			local list = { ... }
			for i, n in ipairs(list) do list[i] = names[n] and n or false end
			return (unpack or table.unpack)(list)
		end,
		Show = function(p) u.hidden[real(p)] = nil end, Hide = function(p) u.hidden[real(p)] = true end,
		Turn = function(p, axis, to, speed) assert(not speed or speed > 0 and speed < 20); u.turn[real(p) .. axis] = to end,
		Move = function(p, axis, to, speed) assert(not speed or speed > 0 and speed < 40); u.move[real(p) .. axis] = to end,
		Spin = function(p, axis, speed) u.spin[real(p)] = speed end, StopSpin = function(p) u.spin[real(p)] = nil end,
		SetSignalMask = function(mask) current.mask = mask end,
		Signal = function(mask) for _, t in ipairs(threads) do if t.mask == mask then t.co = nil end end end,
		Sleep = function(ms) coroutine.yield(math.max(math.floor(ms / 33), 1)) end,
		StartThread = function(fn, ...) local args = { ... }; threads[#threads + 1] = { co = coroutine.create(function() fn((unpack or table.unpack)(args)) end), at = u.frame } end,
		GG = { GetObjectFromID = function() return { Stock = function(_, goods) return u.stock[goods] or 0 end, recipe = u.recipe, progress = u.progress } end },
		Spring = { GetUnitHealth = function() return 1, 1, 0, 0, u.built end, SetUnitHealth = function() end, GetGameFrame = function() return u.frame end,
			GetUnitPiecePosDir = function(_, p) real(p); return 0, 0, 0 end, SpawnCEG = function() u.puffs = u.puffs + 1 end },
	}, { __index = _G })
	env.include = function(file) assert(loadfile("Scripts/" .. file, "t", env))() end
	env.include(def.script)
	u.env = env
	u.Run = function(n)
		for _ = 1, n do
			for _, t in ipairs(threads) do
				if t.co and t.at <= u.frame then
					current = t
					local ok, wait = coroutine.resume(t.co)
					assert(ok, wait)
					if t.co and coroutine.status(t.co) == "dead" then t.co = nil elseif t.co then t.at = u.frame + (wait or 1) end
				end
			end
			u.frame = u.frame + 1
		end
	end
	u.Seen = function(kind) -- how many of them
		local n = 0
		for p in pairs(names) do if p:match("^(.-)%d*$") == kind and p ~= "" and not u.hidden[p] then n = n + 1 end end
		return n
	end
	env.StartThread(env.script.Create)
	u.Run(40)
	return u
end

-- THE MODELS
for name, def in pairs(defs) do
	if name ~= "clay_marker" then
		local names = Pieces(def.objectName:match("([^/]+)%.s3o"))
		check(names["1"], name .. " has a stage")
		for _, file in ipairs({ "UnitTextures/" .. def.buildingGroundDecalType, "UnitPics/" .. def.buildPic }) do
			local f = io.open(file, "rb"); check(f, "no " .. file); if f then f:close() end
		end
		for _, s in ipairs(def.customParams.stations or {}) do check(names[s.at], name .. " has no " .. s.at) end
		check(not (def.customParams.costs.bricks and name ~= "brick_kiln"), name .. " costs bricks")
	end
end
check(Pieces("brick_press").pugman == "sweep", "whoever goes round is carried by the sweep")

-- THE PRESS
local u = Unit("brick_press", 1)
u.stock = { clay = 4, formedbricks = 7 }; u.Run(40)
check(u.Seen("clay") == 4 and u.Seen("formed") == 7, "what is in store is seen: " .. u.Seen("clay") .. ", " .. u.Seen("formed"))
u.env.Manned(1, true); u.Run(100); check(not u.spin.sweep and math.abs(u.turn.lever3 - math.rad(5)) < 1e-6, "one at the bench: the rest is still")
u.env.Manned(2, true); local lowest = 0
for _ = 1, 100 do u.Run(1); lowest = math.min(lowest, u.turn.lever3) end
check(math.abs(lowest + math.rad(19)) < 1e-6 and not u.spin.sweep, "two: the lever goes down")
u.env.Manned(3, true); check(u.spin.sweep > 0, "three: the pug mill turns")
u.env.Manned(3, false); u.Run(100); check(not u.spin.sweep and math.abs(u.turn.lever3 - math.rad(5)) < 1e-6, "nothing to do: all still, and the lever up")
-- in step with whoever pulls it
for _, folk in pairs(dofile("LuaRules/Configs/folk_walk.lua")) do
	local frames = 0
	for _, pose in ipairs(folk.work.lever) do frames = frames + pose.frames; check(pose.frames == 8, "steps of the lever") end
	check(#folk.work.lever == 10 and frames == 80 and folk.work.lever.cycle == 80, "a pull of the lever")
end
-- the clay in the pug mill
u.recipe, u.progress = { work = 45 }, 0
u.stock = { clay = 0 }; u.Run(40); local empty = u.move.pug2; check(empty < -4, "no clay: the mill is nearly empty")
u.stock = { clay = 3 }; u.Run(40); check(u.move.pug2 == empty, "with nobody to turn it, it stays so")
u.env.Manned(3, true); u.Run(40); check(u.move.pug2 == 0, "a load goes in")
u.progress = 15; u.Run(40); local third = u.move.pug2; u.progress = 30; u.Run(40)
check(third < 0 and u.move.pug2 < third and u.move.pug2 > empty, "and sinks as it is used")
u.env.Manned(2, true); u.progress = 40; local was = u.move.pug2; u.Run(40); check(u.move.pug2 == was, "still, while the others work and nobody turns it")
u.env.Manned(3, true); u.progress = 0; u.Run(40); check(u.move.pug2 == 0, "then the next")
check(u.spin.pug > 0 and u.spin.pug < u.spin.sweep, "it is dragged round after the knives"); u.env.Manned(0, false); check(not u.spin.pug, "and stops with them")
u = Unit("brick_press", 0.01)
check(u.hidden.sweep and u.hidden.lever and u.hidden["5"], "no machines on a site")
u.built = 1; u.Run(40); check(not u.hidden.sweep and not u.hidden.lever and not u.hidden.plunger, "and there when it is done")

-- THE DRYING YARD
u = Unit("drying_yard", 1)
u.stock = { formedbricks = 12 }; u.Run(40); check(u.Seen("formed") == 12 and u.Seen("dried") == 0, "twelve wet ones")
u.stock = { formedbricks = 20 }; u.Run(40)
u.stock = { formedbricks = 8, driedbricks = 12 }; u.Run(40)
check(u.Seen("formed") == 8 and u.Seen("dried") == 12, "twelve are dry")
for i = 1, 12 do check(not u.hidden["dried" .. i] and u.hidden["formed" .. i], "each where it was put: " .. i) end
u.stock = { formedbricks = 8, driedbricks = 7 }; u.Run(40); check(u.Seen("dried") == 7 and u.hidden.dried1 and not u.hidden.formed13, "five taken, and no other has moved")
u.stock = { formedbricks = 33, driedbricks = 7 }; u.Run(40); check(u.Seen("formed") == 33 and u.Seen("dried") == 7, "full")
for i = 1, 40 do check((u.hidden["formed" .. i] == nil) ~= (u.hidden["dried" .. i] == nil), "one brick in a place: " .. i) end

-- THE CLAMP AND THE KILN
for name, n in pairs({ clamp = 20, brick_kiln = 40 }) do
	local def = defs[name].customParams
	u = Unit(name, 1)
	check(def.stores.driedbricks == n and u.hidden.burning, name .. " is not alight")
	local function total() return u.Seen("dried") + u.Seen("red") end
	u.stock = { driedbricks = 8, firewood = 5 }; u.Run(40); check(u.Seen("dried") == 8 and u.Seen("faggot") == 5 and u.Seen("pile") == 0, name .. " is being filled")
	u.stock = { driedbricks = 0, firewood = 0 }; u.env.SetWorking(true); u.Run(200)
	check(not u.hidden.burning and total() == 0 and u.puffs > 10, name .. " burns: " .. u.puffs)
	if name == "brick_kiln" then check(not u.hidden.fire, "fire in the holes") end
	local before = u.puffs
	u.stock = { bricks = def.recipe.amount }; u.env.SetWorking(false); u.Run(60)
	check(u.hidden.burning and u.puffs <= before + 1 and u.Seen("red") == def.recipe.amount and u.Seen("pile") == 0, name .. " is opened")
	u.stock.driedbricks = n; u.Run(40); local pile = u.Seen("pile")
	check(u.Seen("dried") == n and u.Seen("red") == 0 and pile > 0, name .. ": the red ones are set down beside it")
	u.stock.bricks = def.stores.bricks; u.Run(40); check(u.Seen("pile") > pile and u.Seen("pile") == (name == "clamp" and 10 or 18), name .. " as full as can be")
	for i = 1, n do check(u.hidden["dried" .. i] or u.hidden["red" .. i], name .. ": one brick in a place: " .. i) end
end

-- THE QUARRY
defs.quarry = assert(loadfile("Units/Quarry.lua", "t", setmetatable({ Building = { New = function(_, t) return t end }, lowerkeys = function(t) return t end }, { __index = _G })))().quarry
u = Unit("quarry", 1)
u.stock = { stone = 23 }; u.Run(40); check(u.Seen("stone") == 23, "a stone for each: " .. u.Seen("stone"))
u.stock = { stone = defs.quarry.customParams.stores.stone }; u.Run(40); check(u.Seen("stone") == 40, "full")
u = Unit("quarry", 0.01); check(u.hidden.wheel and u.Seen("stone") == 0, "a site has no grindstone")
u.built = 1; u.Run(40); check(not u.hidden.wheel, "till it is done")

print(string.format("brickworks scripts: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
