-- The road speed spike's logic (LuaRules/Includes/roadpaint.lua, LuaRules/Gadgets/spike_roads.lua),
-- against the stub engine. It says nothing about the engine's own speeds: that is for the commands.
-- From the repo root:  texlua tests/test_roadpaint.lua
local H = dofile("tests/harness.lua")
local RoadPaint = dofile("LuaRules/Includes/roadpaint.lua")

local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function truthy(v, msg) if not v then error(msg or "expected truthy", 2) end end

-- a bare engine of our own: cells of 8, a map type of 3 in the left half
local function Engine(order)
	local e = { cells = {}, speeds = {}, sets = 0 }
	local function k(x, z) return math.floor(z / 8) * 4096 + math.floor(x / 8) end
	local function typeAt(x, z) return e.cells[k(x, z)] or (x < 400 and 3 or 0) end
	e.api = {
		SetMapSquareTerrainType = function(x, z, t) e.sets = e.sets + 1; local o = typeAt(x, z); e.cells[k(x, z)] = t; return o end,
		SetTerrainTypeData = function(i, a, b, c, d) e.speeds[i] = { a, b, c, d } end,
		GetTerrainTypeData = function(i) return "t" .. i, 0, 1, 1, 1, 1, true end,
		GetGroundInfo = function(x, z)
			local t = typeAt(x, z)
			if order == "last" then return "t" .. t, 0, 0, 1, 1, 1, 1, true, t end
			if order == "name" then return "t" .. t, 0, 0, 1, 1, 1, 1, true end
			return t, "t" .. t, 0, 0, 1, 1, 1, 1, true
		end,
	}
	e.typeAt = typeAt
	return e
end

test("DefineTypes sets all four classes of both road types", function()
	local e = Engine()
	RoadPaint.New(e.api).DefineTypes()
	for _, c in ipairs({ 1, 2, 3, 4 }) do eq(e.speeds[200][c], 1.5); eq(e.speeds[201][c], 2.5) end
end)

test("ReadType finds the index whichever way GetGroundInfo returns it", function()
	for _, order in ipairs({ "first", "last", "name" }) do
		local P = RoadPaint.New(Engine(order).api)
		eq(P.ReadType(100, 100), 3, order)
		eq(P.ReadType(500, 100), 0, order)
	end
end)

test("a rectangle: 4 x 3 squares", function()
	local e = Engine()
	local P = RoadPaint.New(e.api)
	eq(P.Paint(800, 800, 832, 824, 200), 12)
	eq(P.Count(), 12)
	eq(e.typeAt(804, 804), 200)
	eq(e.typeAt(836, 804), 0)
end)

test("a diagonal strip has no gaps and the right size", function()
	local e = Engine()
	local P = RoadPaint.New(e.api)
	local id, n = P.AddRoad({ { 800, 800 }, { 1000, 1000 } }, 24, 200)
	-- about length 283 x width 24 / 64 per square, plus the ends
	truthy(n > 100 and n < 160, "squares " .. n)
	for i = 0, 200, 4 do eq(e.typeAt(800 + i, 800 + i), 200, "on the line at " .. i) end
	eq(e.typeAt(900, 800), 0, "far off the line")
end)

test("restore returns every square to its old type, map types too", function()
	local e = Engine()
	local P = RoadPaint.New(e.api)
	P.AddRoad({ { 300, 100 }, { 500, 100 } }, 24, 200) -- over the 3/0 border
	truthy(P.Count() > 0)
	eq(e.typeAt(350, 100), 200)
	P.RestoreAll()
	eq(P.Count(), 0)
	eq(e.typeAt(350, 100), 3)
	eq(e.typeAt(450, 100), 0)
	eq(next(e.cells) ~= nil, true)
	for key, t in pairs(e.cells) do truthy(t == 3 or t == 0, "left " .. t) end
end)

test("overlapping paints restore to the ORIGINAL type", function()
	local e = Engine()
	local P = RoadPaint.New(e.api)
	P.AddRoad({ { 100, 100 }, { 300, 100 } }, 24, 200)
	P.AddRoad({ { 200, 50 }, { 200, 150 } }, 24, 201)
	eq(e.typeAt(200, 100), 201, "last paint wins")
	for _, c in pairs(P.painted) do eq(c.old, 3, "old is the map's type, not a road") end
	P.RestoreAll()
	eq(e.typeAt(200, 100), 3)
	eq(e.typeAt(150, 100), 3)
end)

test("RemoveRoad keeps what another road still covers; Restore a rectangle", function()
	local e = Engine()
	local P = RoadPaint.New(e.api)
	local a = P.AddRoad({ { 100, 100 }, { 300, 100 } }, 24, 200)
	local b = P.AddRoad({ { 200, 100 }, { 400, 100 } }, 24, 200)
	P.RemoveRoad(a)
	eq(e.typeAt(150, 100), 3, "only the first covered it")
	eq(e.typeAt(250, 100), 200, "both covered it")
	P.RemoveRoad(b)
	eq(P.Count(), 0)
	eq(e.typeAt(250, 100), 3)
	P.Paint(1000, 1000, 1016, 1016, 200)
	eq(P.Restore(1000, 1000, 1008, 1008), 1)
	eq(P.Count(), 3)
end)

test("serialize keeps polylines, and a copy repaints the same squares", function()
	local e = Engine()
	local P = RoadPaint.New(e.api)
	P.AddRoad({ { 800, 800 }, { 1000, 900 }, { 1000, 1100 } }, 24, 200)
	P.AddRoad({ { 100, 100 }, { 300, 100 } }, 16, 201)
	local text = P.Serialize()
	truthy(not text:find("ix"), "no squares in the text")
	local n = P.Count()
	local before = {}
	for k, v in pairs(e.cells) do before[k] = v end
	-- same engine, a load in the same session: restores, then repaints
	eq(P.Deserialize(text), 2)
	eq(P.Count(), n)
	for k, v in pairs(before) do eq(e.cells[k], v) end
	-- a fresh game (typemap clean): a new painter repaints from the text
	local e2 = Engine()
	local Q = RoadPaint.New(e2.api)
	eq(Q.Deserialize(text), 2)
	eq(Q.Count(), n)
	eq(Q.Serialize(), text)
	-- loading a save with no roads clears them
	eq(Q.Deserialize(nil), 0)
	eq(Q.Count(), 0)
	truthy(not Q.Deserialize("{{{"), "garbage is refused")
end)

test("Interpret", function()
	eq((RoadPaint.Interpret(600, 1000)), "reacted")
	eq((RoadPaint.Interpret(1000, 1000)), "ignored")
	eq((RoadPaint.Interpret(930, 1000)), "unclear")
	eq((RoadPaint.Interpret(nil, 1000)), "no result")
end)

-- the gadget, in the stub --------------------------------------------------------------------------------

-- the stub turns no MOVE order into walking: do it here
local function Walker(w)
	local S, real = w.G.Spring, w.G.Spring.GiveOrderToUnit
	S.GiveOrderToUnit = function(id, cmd, params, opts)
		if cmd == w.G.CMD.MOVE then
			w.units[id].goal = { x = params[1], z = params[3], radius = 8 }
			return true
		end
		return real(id, cmd, params, opts)
	end
end

local function Ids(w) local t = {} for id in pairs(w.units) do t[id] = true end return t end
local function Count(w) local n = 0 for _ in pairs(w.units) do n = n + 1 end return n end
-- raw units (no State object: the game's own newcomers have one) that exist now and did not in `before`
local function Fresh(w, before)
	local n = 0
	for id in pairs(w.units) do
		if not before[id] and not w.G.GG.State.GetByUnit(id) then n = n + 1 end
	end
	return n
end

test("probe replies and leaves the typemap as it was", function()
	local w = H.New()
	w.Start()
	w.Command("x") -- (sanity: the other dev commands are unaffected by ours)
	local _, replies = (function() w.replies = {} w.callAll("RecvLuaMsg", "industry_road probe", 0) return nil, w.replies end)()
	local text = table.concat(replies, "\n")
	truthy(text:find("cell along x"), text)
	truthy(text:find("12 .. 12") == nil)
	truthy(text:find("1.5") and text:find("2.5"), "the road types' speeds are shown")
	for _, t in pairs(w.terrain) do eq(t, 0, "left a painted square") end
end)

local function Run(cmd, opts)
	local w = H.New(opts)
	w.Start()
	Walker(w)
	local base = Ids(w)
	w.replies = {}
	w.callAll("RecvLuaMsg", "industry_road " .. cmd, 0)
	return w, base
end

test("race: two folk walk, both arrive, and everything is cleaned up", function()
	local w, base = Run("race 1000 2000 1800 2000")
	eq(Fresh(w, base), 2)
	local painted = 0
	for _, t in pairs(w.terrain) do if t == 200 then painted = painted + 1 end end
	truthy(painted > 100, "strip painted: " .. painted)
	w.Step(400)
	local text = table.concat(w.replies, "\n")
	truthy(text:find("race over"), text)
	truthy(text:find("ratio strip/off = 1.00"), text) -- the stub has no terrain speeds
	eq(Fresh(w, base), 0, "test folk removed")
	for _, t in pairs(w.terrain) do eq(t, 0, "strip not restored") end
end)

test("race with no coordinates picks a line near the yard", function()
	local w, base = Run("race")
	truthy(table.concat(w.replies, "\n"):find("race:"), table.concat(w.replies, "\n"))
	w.Step(600)
	truthy(table.concat(w.replies, "\n"):find("race over"))
	eq(Fresh(w, base), 0)
end)

for _, mode in ipairs({ "along", "across" }) do
	test("midwalk " .. mode .. ": strip painted mid-walk, then reported and removed", function()
		local w, base = Run("midwalk " .. mode .. " 1000 2000 1800 2000")
		for _, t in pairs(w.terrain) do eq(t, 0, "painted at the start") end
		w.Step(60)
		local mid = 0
		for _, t in pairs(w.terrain) do if t == 200 then mid = mid + 1 end end
		truthy(mid > 0, "painted after 40%")
		w.Step(400)
		local text = table.concat(w.replies, "\n")
		truthy(text:find("midwalk %(" .. mode .. "%): test folk arrived"), text)
		eq(Fresh(w, base), 0)
		for _, t in pairs(w.terrain) do eq(t, 0, "not restored") end
	end)
end

test("paint and clear commands", function()
	local w = H.New()
	w.Start()
	w.callAll("RecvLuaMsg", "industry_road paint 100 100 300 100 24 fast", 0)
	truthy(w.replies[#w.replies]:find("type 201"), w.replies[#w.replies])
	local n = 0
	for _, t in pairs(w.terrain) do if t == 201 then n = n + 1 end end
	truthy(n > 50)
	w.callAll("RecvLuaMsg", "industry_road clear", 0)
	for _, t in pairs(w.terrain) do eq(t, 0) end
end)

test("commands need /cheat", function()
	local w = H.New()
	w.Start()
	w.cheats = false
	w.callAll("RecvLuaMsg", "industry_road paint 100 100 300 100", 0)
	truthy(w.replies[#w.replies]:find("need /cheat"))
	for _, t in pairs(w.terrain) do eq(t, 0) end
end)

test("the roads are in the save, and a load repaints them", function()
	local w = H.New()
	w.Start()
	local GG = w.G.GG
	w.callAll("RecvLuaMsg", "industry_road paint 100 100 300 100 24", 0)
	local before = 0
	for _, t in pairs(w.terrain) do if t == 200 then before = before + 1 end end
	local text = GG.SaveLoad.Capture()
	truthy(text:find("roads="), "roads in the save")
	-- paint something else, then load: the saved road only
	w.callAll("RecvLuaMsg", "industry_road paint 600 600 700 600 24", 0)
	local ok, err = GG.SaveLoad.Restore(text)
	truthy(ok, err)
	local after = 0
	for k, t in pairs(w.terrain) do if t == 200 then after = after + 1 end end
	eq(after, before, "only the saved road is painted")
	-- a save from before roads: they go
	local old = text:gsub(',roads=%b""', "")
	truthy(not old:find("roads="))
	truthy(GG.SaveLoad.Restore(old))
	for _, t in pairs(w.terrain) do eq(t, 0) end
end)

test("race with no coordinates: scans the whole map and says where it chose", function()
	local w, base = Run("race")
	eq(Fresh(w, base), 2)
	local text = table.concat(w.replies, "\n")
	truthy(text:find("scanned the whole map", 1, true), text)
	w.Step(600)
end)

test("a 16-elmo typemap: roads paint and restore cleanly (the engine's cell was bigger than the step)", function()
	local w = H.New()
	w.Start()
	w.terrainCell = 16
	local RP = w.G.GG.Roads.Paint
	local step = RP.DetectCell(2048, 2048)
	eq(step, 16, "cell detected")
	local id = RP.AddRoad({ { 1000, 1000 }, { 1600, 1100 } }, 24)
	local id2 = RP.AddRoad({ { 1000, 1010 }, { 1600, 1110 } }, 24)
	RP.RemoveRoad(id)
	RP.RemoveRoad(id2)
	for _, t in pairs(w.terrain) do eq(t, 0, "restored") end
end)

print(string.format("road paint: %d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
