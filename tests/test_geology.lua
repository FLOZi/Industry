-- texlua tests/test_geology.lua
-- What is in the ground: reading and writing a map's file, making deposits up, shading, the lookup, the dev command,
-- and the overlay (the real unsynced half, fed what the synced half sends)
local H = dofile("tests/harness.lua")
local failed = 0
local function check(cond, msg) if not cond then failed = failed + 1; print("FAIL " .. msg) end end
VFS = { ZIP = 1, Include = function(path) return dofile(path) end }
local Geology = dofile("LuaRules/Includes/geology.lua")
local Shape = dofile("LuaRules/Includes/fieldshape.lua")

-- Reading, writing and asking
local list = {
	{ kind = "clay", richness = 1.5, 1000, 1000, 2000, 1000, 2000, 2000, 1000, 2000 },
	{ kind = "clay", 1500, 1500, 2500, 1500, 2500, 2500, 1500, 2500 },
	{ kind = "coal", 1500, 1500, 2500, 1500, 2500, 2500, 1500, 2500 },
}
local deposits, problems = Geology.Read(list)
check(#deposits == 3 and #problems == 0, "a good file is read")
check(Geology.Richness(deposits, "clay", 1100, 1100) == 1.5 and Geology.Richness(deposits, "clay", 2400, 2400) == 1, "how rich it is")
check(Geology.Richness(deposits, "clay", 1700, 1700) == 1.5, "the richer of two that overlap")
check(Geology.Richness(deposits, "coal", 1700, 1700) == 1, "another kind in the same place")
check(Geology.Richness(deposits, "stone", 1700, 1700) == 0 and Geology.Richness(deposits, "clay", 100, 100) == 0, "none")
local again = Geology.Read(assert((loadstring or load)(table.concat(Geology.Write(deposits), "\n")))())
check(#again == 3 and again[1].richness == 1.5 and again[3].kind == "coal" and again[2].outline[3].x == 2500, "what is written is read back")
local good, bad = Geology.Read({
	{ kind = "gold", 0, 0, 9, 0, 9, 9 }, { kind = "clay", 0, 0, 9, 0 }, { kind = "clay", 0, 0, 9, 0, 9 },
	{ kind = "clay", 0, 0, 100, 100, 100, 0, 0, 100 } })
check(#good == 0 and #bad == 4, "what is wrong is left out, and said")

-- Shading
local square = deposits[1].outline
for _, angle in ipairs({ 0, 45, -45 }) do
	local lines = Geology.Hatch(square, math.rad(angle), 50)
	check(#lines > 10, "there are lines at " .. angle)
	for _, l in ipairs(lines) do
		check(Shape.Contains(square, (l[1] + l[3]) / 2, (l[2] + l[4]) / 2), "a line is inside at " .. angle)
		for _, c in ipairs(l) do check(c > 999.9 and c < 2000.1, "and ends at the edge") end
	end
end

-- Making them up
local function Hills(x, z) return 100 * math.sin(x / 900) + 100 * math.cos(z / 1100) + 60 end
local function Make(seed, size, height)
	return Geology.Generate({ seed = seed, sizeX = size, sizeZ = size, height = height, startX = size / 2, startZ = size / 2 })
end
for seed = 1, 60 do
	for _, size in ipairs({ 4096, 10240 }) do
		local made = Make(seed, size, Hills)
		local count, near, nearStone = { clay = 0, coal = 0, stone = 0 }, false, false
		for _, d in ipairs(made) do
			count[d.kind] = count[d.kind] + 1
			check(Geology.Check(d.outline) and d.richness >= 0.75 and d.richness <= 1.5, "a sound one, seed " .. seed)
			for _, c in ipairs(d.outline) do
				check(c.x > 0 and c.z > 0 and c.x < size and c.z < size, "on the map, seed " .. seed)
				if d.kind == "stone" and math.sqrt((c.x - size / 2) ^ 2 + (c.z - size / 2) ^ 2) < 2000 then nearStone = true end
				if d.kind == "clay" and math.sqrt((c.x - size / 2) ^ 2 + (c.z - size / 2) ^ 2) < 2000 then near = true end
			end
		end
		check(nearStone, "stone near the town, seed " .. seed .. ", size " .. size)
		check(near, "clay near the town, seed " .. seed .. ", size " .. size)
		if size == 10240 then check(count.clay >= 3 and count.coal >= 2 and count.stone >= 2, "some of each, seed " .. seed) end
	end
end
check(table.concat(Geology.Write(Make(7, 8192, Hills))) == table.concat(Geology.Write(Make(7, 8192, Hills))), "the same every time")
check(table.concat(Geology.Write(Make(7, 8192, Hills))) ~= table.concat(Geology.Write(Make(8, 8192, Hills))), "another map, others")
check(#Make(1, 8192, function() return -50 end) == 0, "none in the sea")

-- In the game
local w = H.New({ capacity = 1, mapName = "Some Map V2", files = { ["LuaRules/Configs/geology/somemapv2.lua"] = list } })
w.Start()
check(w.G.GG.Geology.Richness("clay", 1100, 1100) == 1.5, "the map's file is used")
local made = H.New({ capacity = 1 })
made.Start(); made.Step(1)
local first = table.concat(Geology.Write(made.G.GG.Geology.Deposits()))
check(#made.G.GG.Geology.Deposits() > 0, "and without one they are made up")
made.G.GG.SaveLoad.Quick("g")
local StartPosition = made.G.Spring.GetTeamStartPosition
made.G.Spring.GetTeamStartPosition = function() return 0, 0, 0 end
made.G.GG.Geology.Load("100 100")
check(table.concat(Geology.Write(made.G.GG.Geology.Deposits())) ~= first, "they go by where the town is")
check(made.G.GG.SaveLoad.QuickLoad("g") and table.concat(Geology.Write(made.G.GG.Geology.Deposits())) == first, "and a saved game brings the same ones back")
made.G.Spring.GetTeamStartPosition = StartPosition
local moro, wrong = Geology.Read(dofile("LuaRules/Configs/geology/1944mororiverv1.lua"))
check(#moro == 17 and #wrong == 0, "Moro River's file is sound")
do -- there is a quarry to be had by the town. The heights of the ground there are not known to the tests (those in
	-- tests/fixtures/moro_start_heights.lua begin further east), so this is on flat ground: it says that there is room for the
	-- holes, not how deep they can be on the map
	local ClayPit = dofile("LuaRules/Includes/claypit.lua")
	local quarry = { x = 7925, z = 2645, half = 48 } -- about where FLOZi would have it, and half its longer side
	local REACH = 40 * 16 -- of its markers, in elmos (Units/Quarry.lua)
	local stone = moro[#moro]
	check(stone.kind == "stone", "the last is the stone by the town")
	for i, d in ipairs(moro) do
		if d.kind == "clay" then check(not Shape.Overlap(stone.outline, d.outline), "it is clear of the clay, deposit " .. i) end
	end
	for _, c in ipairs(stone.outline) do
		check(math.sqrt((c.x - quarry.x) ^ 2 + (c.z - quarry.z) ^ 2) <= REACH, "a marker can be put at each corner of it")
	end
	local away = Shape.DistanceTo(stone.outline, quarry.x, quarry.z) - quarry.half
	check(away > 16 and away < 100, "the quarry is beside it, not on it: " .. away)
	local holes = ClayPit.Place({ outline = stone.outline, holes = {}, things = { quarry },
		richness = function(x, z) return Geology.Richness(moro, "stone", x, z) end,
		height = function() return 100 end, gentle = function() return true end, x = quarry.x, z = quarry.z, most = 8 })
	local good = 0
	for _, h in ipairs(holes) do if h.radius > 60 then good = good + 1 end end
	check(good >= 3, "with room for some good holes: " .. #holes .. ", " .. good .. " of them wide")
	if os.getenv("SHOW") then for _, h in ipairs(holes) do print(h.x, h.z, h.radius, h.depth, h.limit) end end
end

local actions, active, aim, lines, colour, strip = {}, nil, { 0, 0 }, 0, nil, nil
local env
env = setmetatable({
	gadget = {},
	UnitDefs = { [7] = { customParams = { geology = "clay" } }, [8] = { customParams = {} }, [9] = { customParams = { geology = "clay", geologyreach = "40" } } },
	VFS = { ZIP = 1, Include = function(path) return w.G.VFS.Include(path, env) end },
	GL = { LINE_STRIP = 3 },
	gl = {
		DepthTest = function() end, LineWidth = function() end, DeleteList = function() end,
		Color = function() end, Vertex = function() end,
		BeginEnd = function(_, fn, ...) lines = lines + 1; fn(...) end,
		CreateList = function(fn, ...) local args = { ... }; return function() fn(args[1]) end end,
		CallList = function(l) l() end, DrawGroundCircle = function() end,
		Text = function(text) colour = text end,
	},
	Spring = {
		GetActiveCommand = function() if active then return 1, active end return 0 end,
		GetMouseState = function() return 1, 1 end,
		TraceScreenRay = function() return "ground", { aim[1], 0, aim[2] } end,
		GetGroundHeight = function() return 0 end,
		SendLuaRulesMsg = function(msg)
			for _, g in ipairs(w.gadgets) do
				if g.gadget.RecvLuaMsg and g.gadget:RecvLuaMsg(msg, 0) then return end
			end
			error("nobody took " .. msg)
		end,
	},
	gadgetHandler = {
		IsSyncedCode = function() return false end,
		AddSyncAction = function(_, name, fn) actions[name] = fn end,
		RemoveSyncAction = function() end,
	},
}, { __index = _G })
local path, chunk = "LuaRules/Gadgets/world_geology.lua", nil
if setfenv then chunk = setfenv(assert(loadfile(path)), env) else chunk = assert(loadfile(path, "t", env)) end
chunk()
env.gadget:Initialize()
local read = #w.unsynced
local function draw()
	while read < #w.unsynced do
		read = read + 1
		local m = w.unsynced[read]
		if actions[m[1]] then actions[m[1]]((table.unpack or unpack)(m)) end
	end
	lines = 0
	env.gadget:DrawWorld()
	return lines
end
local function command(text) w.callAll("RecvLuaMsg", "industry ground " .. text, 0) end

env.gadget:Update()
check(draw() == 0, "nothing is shown to begin with")
active = -8; check(draw() == 0, "nor for a building that wants nothing from the ground")
active = -7; local clay = draw(); check(clay > 20, "the clay is, for one that wants clay")
active = -9
aim = { 700, 1500 }; draw(); env.gadget:DrawScreen(); check(colour == "There is clay in reach", "it says that there is some in reach")
aim = { 300, 1500 }; env.gadget:DrawScreen(); check(colour == "No clay in reach of here", "or too little of it")
active = nil; command(""); local all = draw(); check(all > clay, "all of them when asked")
command(""); check(draw() == 0, "and hidden again")

command("draw stone 2")
local before = draw()
for _, c in ipairs({ { 5000, 5000 }, { 5503, 5000 }, { 5500, 5500 } }) do
	aim = c
	check(env.gadget:MousePress(1, 1, 1), "the click is taken")
end
check(draw() > before, "it is drawn as it is clicked round")
check(env.gadget:MousePress(1, 1, 3), "a right click ends it")
check(w.G.GG.Geology.Richness("stone", 5400, 5100) == 2, "and there is stone there")
check(not env.gadget:MousePress(1, 1, 1), "clicks are the game's again")
check(draw() > all, "and it is shown")
command("draw clay"); draw(); aim = { 100, 100 }; env.gadget:MousePress(1, 1, 1); env.gadget:MousePress(1, 1, 3)
check(#w.G.GG.Geology.Deposits() == 4, "one corner makes nothing")
command("undo"); check(w.G.GG.Geology.Richness("stone", 5400, 5100) == 0, "undone")
command("list")
command("clear"); draw(); check(#w.G.GG.Geology.Deposits() == 0, "cleared")

print(failed == 0 and "PASS test_geology" or failed .. " failed")
os.exit(failed == 0 and 0 or 1)
