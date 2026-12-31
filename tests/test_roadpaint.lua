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

-- the typemap without the heuristic anchor's cell (the gadget paints that one at start, on purpose)
local function AnchorKey() return 1023 * 4096 + 1023 end -- (8184, 8184) in the stub's 8-elmo cells
local function Cells(w)
	local t = {}
	for k, v in pairs(w.terrain) do if k ~= AnchorKey() then t[k] = v end end
	return t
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
	truthy(text:find("0.600", 1, true) and text:find("1.000", 1, true), "the road types' normalised speeds are shown: " .. text)
	for _, t in pairs(Cells(w)) do eq(t, 0, "left a painted square") end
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
	for _, t in pairs(Cells(w)) do if t == 200 then painted = painted + 1 end end
	truthy(painted > 100, "strip painted: " .. painted)
	w.Step(400)
	local text = table.concat(w.replies, "\n")
	truthy(text:find("race over"), text)
	truthy(text:find("ratio strip/off = 1.00"), text) -- the stub has no terrain speeds
	eq(Fresh(w, base), 0, "test folk removed")
	for _, t in pairs(Cells(w)) do eq(t, 0, "strip not restored") end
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
		for _, t in pairs(Cells(w)) do eq(t, 0, "painted at the start") end
		w.Step(60)
		local mid = 0
		for _, t in pairs(Cells(w)) do if t == 200 then mid = mid + 1 end end
		truthy(mid > 0, "painted after 40%")
		w.Step(400)
		local text = table.concat(w.replies, "\n")
		truthy(text:find("midwalk %(" .. mode .. "%): test folk arrived"), text)
		eq(Fresh(w, base), 0)
		for _, t in pairs(Cells(w)) do eq(t, 0, "not restored") end
	end)
end

test("paint and clear commands", function()
	local w = H.New()
	w.Start()
	w.callAll("RecvLuaMsg", "industry_road paint 100 100 300 100 24 fast", 0)
	truthy(w.replies[#w.replies]:find("type 201"), w.replies[#w.replies])
	local n = 0
	for _, t in pairs(Cells(w)) do if t == 201 then n = n + 1 end end
	truthy(n > 50)
	w.callAll("RecvLuaMsg", "industry_road clear", 0)
	for _, t in pairs(Cells(w)) do eq(t, 0) end
end)

test("commands need /cheat", function()
	local w = H.New()
	w.Start()
	w.cheats = false
	w.callAll("RecvLuaMsg", "industry_road paint 100 100 300 100", 0)
	truthy(w.replies[#w.replies]:find("need /cheat"))
	for _, t in pairs(Cells(w)) do eq(t, 0) end
end)

test("the roads are in the save, and a load repaints them", function()
	local w = H.New()
	w.Start()
	local GG = w.G.GG
	w.callAll("RecvLuaMsg", "industry_road paint 100 100 300 100 24", 0)
	local before = 0
	for _, t in pairs(Cells(w)) do if t == 200 then before = before + 1 end end
	local text = GG.SaveLoad.Capture()
	truthy(text:find("roads="), "roads in the save")
	-- paint something else, then load: the saved road only
	w.callAll("RecvLuaMsg", "industry_road paint 600 600 700 600 24", 0)
	local ok, err = GG.SaveLoad.Restore(text)
	truthy(ok, err)
	local after = 0
	for k, t in pairs(Cells(w)) do if t == 200 then after = after + 1 end end
	eq(after, before, "only the saved road is painted")
	-- a save from before roads: they go
	local old = text:gsub(',roads=%b""', "")
	truthy(not old:find("roads="))
	truthy(GG.SaveLoad.Restore(old))
	for _, t in pairs(Cells(w)) do eq(t, 0) end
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
	for _, t in pairs(Cells(w)) do eq(t, 0, "restored") end
end)

-- the cross-section: a core and shoulders (typemap cell 16, as on Moro) -------------------------------------------------

-- a 16-elmo-cell engine of our own (type 3 left of x = 400), and RoadPaint.ROAD_STEP = 16 while fn runs
local function With16(fn)
	local e = { cells = {}, speeds = {} }
	local function k(x, z) return math.floor(z / 16) * 4096 + math.floor(x / 16) end
	local function typeAt(x, z) return e.cells[k(x, z)] or (x < 400 and 3 or 0) end
	e.typeAt = typeAt
	e.api = {
		SetMapSquareTerrainType = function(x, z, t) local o = typeAt(x, z); e.cells[k(x, z)] = t; return o end,
		SetTerrainTypeData = function(i, a, b, c, d) e.speeds[i] = { a, b, c, d } end,
		GetTerrainTypeData = function(i) return "t" .. i, 0, 1, 1, 1, 1, true end,
		GetGroundInfo = function(x, z) local t = typeAt(x, z); return t, "t" .. t, 0, 0, 1, 1, 1, 1, true end,
	}
	local saved = RoadPaint.ROAD_STEP
	RoadPaint.ROAD_STEP = 16
	local ok, err = pcall(fn, e)
	RoadPaint.ROAD_STEP = saved
	if not ok then error(err, 0) end
end
local function Snapshot(e) local t = {} for k, v in pairs(e.cells) do t[k] = v end return t end
local function Same(a, b) for k, v in pairs(a) do if b[k] ~= v then return false end end for k, v in pairs(b) do if a[k] ~= v then return false end end return true end

test("shoulder grades: 202 (1.8 of the fast road) and 203 (1.25 of the track), slower than their cores, FASTEST unchanged", function()
	local G = RoadPaint.GRADES
	eq(G.BY_NAME.fast_shoulder.type, 202); eq(G.BY_NAME.track_shoulder.type, 203)
	eq(G.SHOULDER_OF[201].type, 202); eq(G.SHOULDER_OF[200].type, 203)
	eq(G.RATIO[202], 1.8); eq(G.RATIO[203], 1.25)
	eq(G.FASTEST, 2.5)
	truthy(math.abs(G.Speed(1.8) - 0.72) < 1e-12 and math.abs(G.Speed(1.25) - 0.5) < 1e-12)
	eq(RoadPaint.SPEEDS[202], 1.8, "roadpaint reads the same table")
	-- changing a shoulder's ratio: in place, only a shoulder, only between bare ground and its core
	truthy(G.SetRatio("fast_shoulder", 1.4)); eq(RoadPaint.SPEEDS[202], 1.4); eq(G.FASTEST, 2.5)
	for _, bad in ipairs({ 1, 0.5, 2.5, 3, 0 / 0, "x" }) do truthy(not G.SetRatio("fast_shoulder", bad), tostring(bad)) end
	eq(RoadPaint.SPEEDS[202], 1.4, "a refused value changes nothing")
	truthy(not G.SetRatio("fast", 2), "a core's ratio is not changeable")
	truthy(not G.SetRatio("track_shoulder", 1.5), "a shoulder as fast as its core is refused")
end)

test("a 96-wide road with 16 shoulders: core inside (201), shoulder in the outer 16 (202), bare ground outside", function()
	With16(function(e)
		local P = RoadPaint.New(e.api)
		local id, n, sh = P.AddRoad({ { 500, 1000 }, { 1100, 1000 } }, 96, 201, { type = 202, width = 16 })
		for _, dz in ipairs({ -32, -16, 0, 16, 32 }) do eq(e.typeAt(800, 1000 + dz), 201, "core at " .. dz) end
		for _, dz in ipairs({ -48, 48 }) do eq(e.typeAt(800, 1000 + dz), 202, "shoulder at " .. dz) end
		for _, dz in ipairs({ -64, 64 }) do eq(e.typeAt(800, 1000 + dz), 0, "bare at " .. dz) end
		truthy(sh > 0 and sh < n, "shoulder squares " .. sh .. " of " .. n)
		local seen = 0
		for _, c in pairs(P.painted) do if c.type == 202 then seen = seen + 1 end end
		eq(seen, sh, "the count is the shoulder squares")
		eq(P.Count(), n)
	end)
end)

test("a road too narrow for a core of one cell between two shoulders has no shoulder, and says why", function()
	With16(function(e)
		local P = RoadPaint.New(e.api)
		local id, n, sh, why = P.AddRoad({ { 500, 1000 }, { 1100, 1000 } }, 40, 201, { type = 202, width = 16 })
		eq(sh, 0); truthy(why and why:find("too narrow", 1, true), tostring(why))
		for _, c in pairs(P.painted) do eq(c.type, 201) end
		local id2, n2, sh2 = P.AddRoad({ { 500, 1200 }, { 1100, 1200 } }, 48, 201, { type = 202, width = 16 }) -- exactly 3 cells
		truthy(sh2 > 0, "48 = three cells has shoulders")
		eq(e.typeAt(800, 1200), 201, "and a core")
		eq(RoadPaint.ShoulderWidth(47, 16), nil); eq(RoadPaint.ShoulderWidth(48, 16), 16); eq(RoadPaint.ShoulderWidth(96, 0), nil)
		-- no shoulder asked: exactly the old behaviour
		local P2 = RoadPaint.New(e.api)
		local _, m, s0 = P2.AddRoad({ { 500, 1400 }, { 1100, 1400 } }, 96, 201)
		eq(s0, 0)
	end)
end)

test("where two roads cross the core wins over a shoulder, whichever was painted first", function()
	With16(function(e)
		for order = 1, 2 do
			local P = RoadPaint.New(e.api)
			local A = { { 500, 1000 }, { 1100, 1000 } }  -- along x
			local B = { { 800, 600 }, { 800, 1400 } }    -- along z, across A
			local sa, sb = { type = 202, width = 16 }, { type = 202, width = 16 }
			local ida, idb
			if order == 1 then ida = P.AddRoad(A, 96, 201, sa); idb = P.AddRoad(B, 96, 201, sb)
			else idb = P.AddRoad(B, 96, 201, sb); ida = P.AddRoad(A, 96, 201, sa) end
			-- A's shoulder row (z 1048) inside B's core (|x - 800| <= 32): core
			eq(e.typeAt(800, 1048), 201, "A's shoulder under B's core, order " .. order)
			eq(e.typeAt(784, 1048), 201); eq(e.typeAt(816, 1048), 201)
			-- B's shoulder column (x 848) inside A's core
			eq(e.typeAt(848, 1000), 201, "B's shoulder inside A's core")
			-- the two shoulders meeting at the corner stay a shoulder
			eq(e.typeAt(848, 1048), 202, "corner of two shoulders")
			-- no shoulder cell has a core neighbour on both sides inside the junction square
			for dx = -32, 32, 16 do for dz = -32, 32, 16 do eq(e.typeAt(800 + dx, 1000 + dz), 201, "junction core " .. dx .. "," .. dz) end end
			-- removing B repaints A's cell under it as A's shoulder
			P.RemoveRoad(idb)
			eq(e.typeAt(800, 1048), 202, "A's shoulder again, order " .. order)
			eq(e.typeAt(800, 1000), 201)
			eq(e.typeAt(800, 700), 0)
			P.RemoveRoad(ida)
			eq(P.Count(), 0)
			for _, t in pairs(e.cells) do truthy(t == 3 or t == 0, "left " .. t) end
		end
	end)
end)

test("removing a shoulder road restores the old types, map's own types included, however the roads overlapped", function()
	With16(function(e)
		local P = RoadPaint.New(e.api)
		local a = P.AddRoad({ { 300, 1000 }, { 700, 1000 } }, 96, 201, { type = 202, width = 16 }) -- over the type-3 border
		local b = P.AddRoad({ { 500, 900 }, { 500, 1200 } }, 64, 200, { type = 203, width = 16 })
		truthy(P.Count() > 20)
		for _, c in pairs(P.painted) do truthy(c.old == 3 or c.old == 0, "old " .. tostring(c.old)) end
		P.RemoveRoad(a); P.RemoveRoad(b)
		eq(P.Count(), 0)
		eq(e.typeAt(350, 1000), 3); eq(e.typeAt(450, 1048), 0)
		for _, t in pairs(e.cells) do truthy(t == 3 or t == 0, "left " .. t) end
		-- RestoreAll too
		P.AddRoad({ { 300, 1000 }, { 700, 1000 } }, 96, 201, { type = 202, width = 16 })
		P.RestoreAll()
		for _, t in pairs(e.cells) do truthy(t == 3 or t == 0, "left after RestoreAll " .. t) end
		-- Restore of a rectangle takes all holders, core and shoulder alike
		P.AddRoad({ { 500, 1000 }, { 900, 1000 } }, 96, 201, { type = 202, width = 16 })
		P.Restore(400, 900, 1000, 1100)
		eq(P.Count(), 0)
		for _, t in pairs(e.cells) do truthy(t == 3 or t == 0, "left after Restore " .. t) end
	end)
end)

test("serialize keeps the cross-section; a fresh painter repaints the same squares; an old text has no shoulders; Reapply repaints them", function()
	With16(function(e)
		local P = RoadPaint.New(e.api)
		P.AddRoad({ { 500, 1000 }, { 1100, 1000 }, { 1100, 1300 } }, 96, 201, { type = 202, width = 16 })
		P.AddRoad({ { 500, 1600 }, { 900, 1600 } }, 64, 200) -- no shoulder
		P.AddRoad({ { 500, 1800 }, { 900, 1800 } }, 64, 200, { type = 203, width = 16 })
		local text = P.Serialize()
		truthy(text:find("st=202", 1, true) and text:find("sw=16.00", 1, true) and text:find("st=203", 1, true), text)
		eq(select(2, text:gsub("st=", "")), 2, "only the roads with a shoulder carry one")
		local before, n = Snapshot(e), P.Count()
		-- a load in the same session
		eq(P.Deserialize(text), 3); eq(P.Count(), n); truthy(Same(before, Snapshot(e)))
		eq(P.Serialize(), text)
		-- a fresh game
		With16(function(e2)
			local Q = RoadPaint.New(e2.api)
			eq(Q.Deserialize(text), 3); eq(Q.Count(), n); truthy(Same(before, Snapshot(e2)))
		end)
		-- the engine forgets the typemap: Reapply paints the shoulders as well
		for k in pairs(e.cells) do e.cells[k] = nil end
		eq(P.Reapply(), n)
		truthy(Same(before, Snapshot(e)))
		-- a text from before shoulders
		local old = text:gsub(",st=%d+,sw=[%d%.]+", "")
		truthy(not old:find("st="))
		eq(P.Deserialize(old), 3)
		for _, c in pairs(P.painted) do truthy(c.type ~= 202 and c.type ~= 203) end
	end)
end)

test("DogLeg: the dog-leg has the requested length ratio, C over the midpoint, either side", function()
	for _, ratio in ipairs({ 1.1, 1.25, 1.6, 2 }) do
		for _, side in ipairs({ 1, -1 }) do
			local g = RoadPaint.DogLeg({ 100, 200 }, { 700, 500 }, ratio, side)
			eq(math.floor(g.len + 0.5), 671)
			truthy(math.abs(g.path / g.len - ratio) < 1e-9, "ratio " .. g.path / g.len)
			local mx, mz = 400, 350
			truthy(math.abs((g.c[1] - mx) * (700 - 100) + (g.c[2] - mz) * (500 - 200)) < 1e-6, "C is over the midpoint")
			truthy(math.abs(math.sqrt((g.c[1] - mx) ^ 2 + (g.c[2] - mz) ^ 2) - g.h) < 1e-9)
			eq(RoadPaint.DistToPath(g.c[1], g.c[2], { { 100, 200 }, g.c, { 700, 500 } }), 0)
		end
	end
	eq(RoadPaint.DogLeg({ 0, 0 }, { 10, 0 }, 1), nil)
	eq(RoadPaint.DogLeg({ 0, 0 }, { 0, 0 }, 1.5), nil)
	-- the experiment's arithmetic: road at 1.5 beats straight at 1 for 1.25, not for 1.6
	truthy(1.25 / 1.5 < 1 and 1.6 / 1.5 > 1)
	truthy(math.abs(RoadPaint.Frames(600, 18, 1) - 1000) < 1e-9)
end)

test("DetourVerdict", function()
	eq(RoadPaint.DetourVerdict(true, 0, 0), "followed")
	eq(RoadPaint.DetourVerdict(false, 3, 2), "straight")
	eq(RoadPaint.DetourVerdict(false, 40, 2), "partly")
	eq(RoadPaint.DetourVerdict(false, 40, 35), "straight") -- the control wiggled as much
end)

for _, cmd in ipairs({ "detour", "detour ratio=1.6", "detour ratio 1.25 1000 2000", "detour 1000 2000 1600 2000" }) do
	test(cmd .. ": both phases run, one verdict, everything restored", function()
		local w, base = Run(cmd)
		local text = table.concat(w.replies, "\n")
		truthy(text:find("detour: ratio"), text)
		local mid = 0
		for _, t in pairs(Cells(w)) do if t == 200 then mid = mid + 1 end end
		truthy(mid > 50, "road painted in phase 1: " .. mid)
		eq(Fresh(w, base), 0, "no folk until the pathfinders have had time to see the road")
		w.Step(460)
		eq(Fresh(w, base), 1)
		local n = 0
		while n < 6000 and not table.concat(w.replies, "\n"):find("detour verdict") do w.Step(10) n = n + 10 end
		text = table.concat(w.replies, "\n")
		truthy(text:find("road run done"), "phase 2 started: " .. text)
		truthy(text:find("detour over"), text)
		truthy(text:find("detour verdict: WENT STRAIGHT"), text) -- the stub walks straight
		truthy(text:find("expected: straight at 1.0"), text)
		eq(Fresh(w, base), 0, "folk removed")
		for _, t in pairs(Cells(w)) do eq(t, 0, "road not restored") end
		-- another can start after this one
		w.replies = {}
		w.callAll("RecvLuaMsg", "industry_road detour", 0)
		truthy(not table.concat(w.replies, "\n"):find("still running"))
	end)
end

-- run a detour command to its verdict; returns the world, its replies and the width of road painted at the start
local function DetourRun(cmd)
	local w, base = Run(cmd)
	local first = table.concat(w.replies, "\n")
	local roadCells = 0
	for _, t in pairs(Cells(w)) do if t == 200 or t == 201 then roadCells = roadCells + 1 end end
	w.Step(460)
	local n = 0
	while n < 6000 and not table.concat(w.replies, "\n"):find("detour verdict") do w.Step(10) n = n + 10 end
	return w, table.concat(w.replies, "\n"), roadCells, base, first
end

test("detour width=: the road is that wide (more squares), and the reply says so", function()
	local _, t32, c32 = DetourRun("detour 1000 2000 1600 2000")
	local _, t64, c64 = DetourRun("detour width=64 1000 2000 1600 2000")
	truthy(t32:find("(width 32)", 1, true), t32)
	truthy(t64:find("(width 64)", 1, true), t64)
	truthy(c64 > c32 * 1.6, "wider road, more squares: " .. c32 .. " vs " .. c64)
end)

test("detour: the verdict lines give the gain against the ideal and the road coverage", function()
	local _, text = DetourRun("detour fast 1000 2000 1600 2000")
	truthy(text:find("gain [%d%.]+x of ideal 2%.00x"), text) -- ratio 1.25 at 2.5: 600 / (750 / 2.5) = 2.00
	truthy(text:find("realised/ideal", 1, true), text)
	local on, strad, off = text:match("road coverage over %d+ samples: (%d+)%% fully on the road, (%d+)%% straddling its edge, (%d+)%% off it")
	truthy(on, text)
	eq(tonumber(on) + tonumber(strad) + tonumber(off) >= 99, true, "shares add up")
	local _, t15 = DetourRun("detour 1000 2000 1600 2000")
	truthy(t15:find("of ideal 1%.20x"), t15) -- 600 / (750 / 1.5) = 1.2
end)

test("detour straight: the road runs along AB, no dog-leg, the ideal is the full ratio", function()
	local w, text, cells = DetourRun("detour straight fast width=48 1000 2000 1600 2000")
	truthy(text:find("painted STRAIGHT A-B", 1, true), text)
	truthy(text:find("of ideal 2%.50x"), text) -- 600 / (600 / 2.5)
	truthy(text:find("detour verdict: STRAIGHT ROAD", 1, true), text)
	-- 48 wide over 600 elmos in 16-elmo cells (8 here): about 6 x 75 squares, none at the dog-leg's C (z far from 2000)
	truthy(cells >= 6 * 75 and cells < 8 * 90, "straight strip: " .. cells)
	for _, t in pairs(Cells(w)) do eq(t, 0, "road not restored") end
end)

-- the cross-section options (16-elmo cells, as on Moro)
local function ShoulderRun(cmd)
	local w = H.New()
	w.Start()
	Walker(w)
	w.terrainCell = 16
	w.G.GG.Roads.Paint.DetectCell(2048, 2048)
	w.replies = {}
	w.callAll("RecvLuaMsg", "industry_road " .. cmd, 0)
	local first = table.concat(w.replies, "\n")
	local count = {}
	for _, t in pairs(Cells(w)) do count[t] = (count[t] or 0) + 1 end
	local speed = w.terrainSpeeds[202] and w.terrainSpeeds[202][2]
	local speed203 = w.terrainSpeeds[203] and w.terrainSpeeds[203][2]
	w.Step(460)
	local n = 0
	while n < 6000 and not table.concat(w.replies, "\n"):find("detour verdict") do w.Step(10) n = n + 10 end
	return w, table.concat(w.replies, "\n"), count, first, speed, speed203
end

test("detour shoulder: core and shoulder painted, 0.72 in the engine, the replies say 'with 16 shoulders at 1.8x', all restored", function()
	local w, text, count, first, speed = ShoulderRun("detour straight fast width=96 shoulder 1000 2000 1600 2000")
	truthy(count[201] and count[202] and count[201] > count[202] / 2, "core " .. tostring(count[201]) .. " shoulder " .. tostring(count[202]))
	truthy(first:find("road 96 wide", 1, true) or first:find("width 96 with 16 shoulders at 1.8x", 1, true), first)
	truthy(text:find("with 16 shoulders at 1.8x", 1, true), text)
	truthy(first:find("Cross-section", 1, true), first)
	truthy(math.abs(speed - 0.72) < 1e-9, "engine speed " .. tostring(speed))
	truthy(text:find("crown: folk centre on the CORE", 1, true), text)
	truthy(text:find("the ideal is the CORE grade", 1, true) and text:find("of ideal 2%.50x"), text)
	truthy(text:find("road coverage over", 1, true))
	for _, t in pairs(Cells(w)) do eq(t, 0, "road not restored") end
	truthy(math.abs(w.terrainSpeeds[202][2] - 0.72) < 1e-9, "the shoulder speed is back at the default")
end)

test("detour shoulder=R and shoulderw=N: the ratio and the width are used; the ratio is back at the default afterwards", function()
	local w, text, count, first, speed = ShoulderRun("detour straight fast width=96 shoulder=1.4 shoulderw=32 1000 2000 1600 2000")
	truthy(math.abs(speed - 0.56) < 1e-9, "1.4 / 2.5 = 0.56, got " .. tostring(speed))
	truthy(text:find("with 32 shoulders at 1.4x", 1, true), text)
	truthy(count[201] and count[202], "both painted")
	truthy(math.abs(w.terrainSpeeds[202][2] - 0.72) < 1e-9, "default again")
	for _, t in pairs(Cells(w)) do eq(t, 0) end
	-- the track's shoulder (203): default 1.25 -> 0.5
	local _, t2, c2, f2, _, s203 = ShoulderRun("detour straight width=48 shoulder 1000 2000 1600 2000")
	truthy(c2[200] and c2[203], "track core and its shoulder")
	truthy(math.abs(s203 - 0.5) < 1e-9, "203 at 0.5, got " .. tostring(s203))
	truthy(t2:find("with 16 shoulders at 1.25x", 1, true), t2)
end)

test("detour shoulder: a road too narrow for a core says so and is all core", function()
	local w, text, count, first = ShoulderRun("detour straight fast width=40 shoulder 1000 2000 1600 2000")
	truthy(first:find("SHOULDER NOT USED", 1, true), first)
	truthy(count[201] and not count[202], "all core")
	truthy(not text:find("with 16 shoulders", 1, true) and not text:find("crown:", 1, true), text)
end)

test("detour shoulder: bad values are refused with the usage, nothing painted, nothing changed", function()
	for _, cmd in ipairs({ "detour fast shoulder=x", "detour fast shoulder=1", "detour fast shoulder=2.5", "detour fast shoulder=3", "detour fast shoulder=0.5",
		"detour shoulder=1.5", "detour shoulder=1.6", "detour fast shoulderw=4", "detour fast shoulderw=60", "detour fast shoulder shoulderw=x" }) do
		local w, base = Run(cmd)
		local text = table.concat(w.replies, "\n")
		truthy(text:find("usage: ind_road_detour", 1, true) and text:find("shoulder", 1, true), cmd .. ": " .. text)
		for _, t in pairs(Cells(w)) do eq(t, 0, cmd .. " painted") end
		truthy(math.abs(w.terrainSpeeds[202][2] - 0.72) < 1e-9 and math.abs(w.terrainSpeeds[203][2] - 0.5) < 1e-9, cmd .. ": speeds untouched")
		eq(Fresh(w, base), 0, cmd .. ": no folk")
	end
end)

test("detour without shoulder: no shoulder text, no shoulder cells (the old behaviour)", function()
	local w, text, count = ShoulderRun("detour straight fast width=96 1000 2000 1600 2000")
	truthy(count[201] and not count[202], "core only")
	truthy(not text:find("shoulders at", 1, true) and not text:find("crown:", 1, true), text)
end)

test("detour fp=N: the test folk is folk_test_fpN, footprint half-width in the reply; the real folk is not touched", function()
	local w, base = Run("detour fp=2 1000 2000 1600 2000")
	local first = table.concat(w.replies, "\n")
	truthy(first:find("folk folk_test_fp2 (footprint half-width 16)", 1, true), first)
	w.Step(460)
	local spawned
	for id, u in pairs(w.units) do if u.def.name:find("^folk_test") then spawned = u.def.name end end
	eq(spawned, "folk_test_fp2")
	local n = 0
	while n < 6000 and not table.concat(w.replies, "\n"):find("detour verdict") do w.Step(10) n = n + 10 end
	truthy(table.concat(w.replies, "\n"):find("footprint 2;", 1, true), table.concat(w.replies, "\n"))
	local w2, base2 = Run("detour 1000 2000 1600 2000")
	w2.Step(460)
	eq(Fresh(w2, base2), 1)
	for id, u in pairs(w2.units) do if not base[id] and u.def.name:find("^folk_test") then error("a spike folk in the default run") end end
end)

test("detour: bad width / fp / ratio are refused with the usage, nothing painted", function()
	for _, cmd in ipairs({ "detour width=8", "detour width=500", "detour fp=0", "detour fp=9", "detour fp=1.5", "detour width=x" }) do
		local w = Run(cmd)
		local text = table.concat(w.replies, "\n")
		truthy(text:find("usage: ind_road_detour", 1, true) and text:find("width=", 1, true) and text:find("straight", 1, true), cmd .. ": " .. text)
		for _, t in pairs(Cells(w)) do eq(t, 0, cmd .. " painted") end
	end
end)

test("detour: the old syntax still works with the new options absent (ratio, fast, norm, coordinates)", function()
	local _, text = DetourRun("detour ratio=1.6 fast norm 1000 2000 1600 2000")
	truthy(text:find("detour verdict: WENT STRAIGHT", 1, true), text)
	truthy(text:find("(width 32)", 1, true), text)
end)

test("detour: a bad ratio is refused, and nothing is painted", function()
	local w = Run("detour ratio=0.9")
	truthy(table.concat(w.replies, "\n"):find("usage"), table.concat(w.replies, "\n"))
	for _, t in pairs(Cells(w)) do eq(t, 0) end
end)

test("detour: a second command while one runs is refused", function()
	local w = Run("detour")
	w.replies = {}
	w.callAll("RecvLuaMsg", "industry_road detour", 0)
	truthy(table.concat(w.replies, "\n"):find("still running"))
end)

test("anchor: left off in a normalised world, unless road_anchor=1", function()
	local w = H.New()
	w.Start()
	eq(w.terrain[AnchorKey()], nil, "no anchor")
	eq(w.Log("heuristic anchor painted"), 0)
	truthy(w.Log("heuristic anchor left off: the world is normalised") >= 1)
	local w2 = H.New({ modOptions = { road_anchor = "1" } })
	w2.Start()
	eq(w2.terrain[AnchorKey()], 201)
end)

test("anchor: painted once at start, outside the roads, logged once", function()
	local w = H.New({ modOptions = { road_anchor = "1" } })
	w.Start()
	eq(w.terrain[AnchorKey()], 201)
	eq(w.Log("heuristic anchor painted at %(8184, 8184%), type 201 speed 2.5"), 1)
	eq(w.G.GG.Roads.Paint, w.G.GG.Roads.Paint)
	eq(w.G.GG.Roads.Paint.Count(), 0, "not a road square")
	eq(w.G.GG.Roads.Serialize(), "{v=1,roads={}}")
end)

test("anchor: ind_road_clear and a load leave it; off restores the old type, on repaints", function()
	local w = H.New({ modOptions = { road_anchor = "1" } })
	w.Start()
	w.callAll("RecvLuaMsg", "industry_road paint 100 100 300 100 24", 0)
	w.callAll("RecvLuaMsg", "industry_road clear", 0)
	eq(w.terrain[AnchorKey()], 201, "clear left it")
	truthy(w.G.GG.SaveLoad.Restore(w.G.GG.SaveLoad.Capture()))
	eq(w.terrain[AnchorKey()], 201, "load left it")
	w.terrain[AnchorKey() + 0] = 201
	w.replies = {}
	w.callAll("RecvLuaMsg", "industry_road anchor off", 0)
	eq(w.terrain[AnchorKey()] or 0, 0, "old type back")
	truthy(table.concat(w.replies, "\n"):find("anchor OFF"), table.concat(w.replies, "\n"))
	w.callAll("RecvLuaMsg", "industry_road anchor on", 0)
	eq(w.terrain[AnchorKey()], 201)
	truthy(w.replies[#w.replies]:find("anchor ON"), w.replies[#w.replies])
	eq(w.Log("heuristic anchor painted"), 1, "logged once")
	w.callAll("RecvLuaMsg", "industry_road anchor sideways", 0)
	truthy(w.replies[#w.replies]:find("usage"))
end)

test("detour norm in a normalised world is not needed: said so, ignored, speeds untouched", function()
	local w = Run("detour norm 1000 2000 1600 2000")
	local text = table.concat(w.replies, "\n")
	truthy(text:find("already normalised by world_roads.lua", 1, true), text)
	truthy(not text:find("NORM: ground type", 1, true), text)
	truthy(math.abs(w.terrainSpeeds[0][2] - 0.4) < 1e-9, "ground still 0.4: " .. tostring(w.terrainSpeeds[0][2]))
	eq(w.terrainSpeeds[200][2], 0.6)
	w.Step(460)
	local k = 0
	while k < 6000 and not table.concat(w.replies, "\n"):find("detour verdict") do w.Step(10) k = k + 10 end
	truthy(table.concat(w.replies, "\n"):find("detour verdict", 1, true), "finished")
	truthy(math.abs(w.terrainSpeeds[0][2] - 0.4) < 1e-9, "ground still 0.4 afterwards")
	eq(w.terrainSpeeds[200][2], 0.6)
end)

-- the legacy spike, with no world_roads.lua: raw speeds, norm available, its own painter, no GG.Roads
local LEGACY = { without = { ["LuaRules/Gadgets/world_roads.lua"] = true } }

test("legacy (no world_roads.lua): raw 1.5 and 2.5, no GG.Roads", function()
	local w = H.New(LEGACY)
	w.Start()
	eq(w.terrainSpeeds[200][2], 1.5)
	eq(w.terrainSpeeds[201][2], 2.5)
	eq(w.terrainSpeeds[0][2], 1)
	eq(w.G.GG.Roads, nil, "the spike does not own GG.Roads")
end)

test("detour norm (legacy world): ground slowed to 1/road, road set to 1.0, folk boosted, all restored afterwards", function()
	local w, base = Run("detour norm 1000 2000 1600 2000", LEGACY)
	local text = table.concat(w.replies, "\n")
	truthy(text:find("NORM: ground type 0", 1, true), text)
	local g = w.terrainSpeeds[0]
	truthy(math.abs(g[2] - 1 / 1.5) < 1e-6, "ground kbot speed " .. tostring(g[2]))
	eq(w.terrainSpeeds[200][2], 1, "road type set to 1.0")
	w.Step(460)
	local k = 0
	while k < 6000 and not table.concat(w.replies, "\n"):find("detour verdict") do w.Step(10) k = k + 10 end
	truthy(table.concat(w.replies, "\n"):find("detour verdict", 1, true), "finished")
	eq(w.terrainSpeeds[0][2], 1, "ground restored")
	eq(w.terrainSpeeds[200][2], 1.5, "road type back to 1.5")
end)

test("detour fast paints type 201, and the first line names the pathfinder and the anchor", function()
	local w, base = Run("detour fast 1000 2000 1600 2000", { modOptions = { road_anchor = "1" } })
	local first = w.replies[1]
	truthy(first:find("detour: ratio 1.25", 1, true), first)
	truthy(first:find("pathfinder HAPFS (qtpfs=nil", 1, true), first)
	truthy(first:find("anchor ON", 1, true), first)
	truthy(first:find("road type 201 (speed 2.5)", 1, true), first)
	local n = 0
	for _, t in pairs(Cells(w)) do if t == 201 then n = n + 1 end end
	truthy(n > 50, "fast road painted: " .. n)
	local k = 0
	while k < 3000 and not table.concat(w.replies, "\n"):find("detour verdict") do w.Step(10) k = k + 10 end
	truthy(table.concat(w.replies, "\n"):find("straight at 2.5", 1, true))
	for _, t in pairs(Cells(w)) do eq(t, 0, "road not restored") end
	eq(w.terrain[AnchorKey()], 201, "anchor survived the detour")
end)

test("detour with the anchor off says so", function()
	local w = H.New()
	w.Start()
	Walker(w)
	w.callAll("RecvLuaMsg", "industry_road anchor off", 0)
	w.replies = {}
	w.callAll("RecvLuaMsg", "industry_road detour ratio=1.6 1000 2000 1600 2000", 0)
	truthy(w.replies[1]:find("anchor OFF", 1, true), w.replies[1])
	truthy(w.replies[1]:find("road type 200 (speed 1.5)", 1, true), w.replies[1])
end)

test("a junction takes the FASTER core, whichever road was laid first: a footpath over a road does not slow the road's core", function()
	With16(function(e)
		for order = 1, 2 do
			local P = RoadPaint.New(e.api)
			local road = { { 500, 1000 }, { 1100, 1000 } }                  -- 96 wide, 201 core, 202 verge
			local foot = { { 800, 700 }, { 800, 1300 } }                    -- 32 wide, 200, no verge, across it
			local idr, idf
			if order == 1 then idr = P.AddRoad(road, 96, 201, { type = 202, width = 16 }); idf = P.AddRoad(foot, 32, 200)
			else idf = P.AddRoad(foot, 32, 200); idr = P.AddRoad(road, 96, 201, { type = 202, width = 16 }) end
			for dz = -32, 32, 16 do eq(e.typeAt(800, 1000 + dz), 201, "the road's core under the footpath, order " .. order) end
			eq(e.typeAt(800, 800), 200, "the footpath outside the road"); eq(e.typeAt(800, 1200), 200)
			eq(e.typeAt(600, 1000), 201); eq(e.typeAt(600, 1048), 202, "its verge elsewhere")
			eq(e.typeAt(800, 1048), 200, "a footpath crossing the verge is a core there: it beats a shoulder (the road's core is untouched)")
			P.RemoveRoad(idf)
			eq(e.typeAt(800, 1000), 201); eq(e.typeAt(800, 1048), 202, "the verge is back"); eq(e.typeAt(800, 800), 0)
			P.RemoveRoad(idr)
			eq(P.Count(), 0)
			for _, t in pairs(e.cells) do truthy(t == 3 or t == 0, "left " .. t) end
		end
	end)
end)

test("a road with a note: saved as its note only, made again by the resolver with the SAME id (gaps in the ids kept), a spike road beside it as before", function()
	With16(function(e)
		local P = RoadPaint.New(e.api)
		local function Resolve(meta)
			local x1, z1, x2, z2, w = meta:match("^(%d+) (%d+) (%d+) (%d+) (%d+)$")
			if not x1 then return nil, "no" end
			return { { tonumber(x1), tonumber(z1) }, { tonumber(x2), tonumber(z2) } }, tonumber(w), 201, { type = 202, width = 16 }
		end
		P.SetResolver(Resolve)
		local a = P.AddRoad({ { 500, 1000 }, { 900, 1000 } }, 96, 201, { type = 202, width = 16 }, { meta = "500 1000 900 1000 96" })
		local spike = P.AddRoad({ { 500, 1400 }, { 900, 1400 } }, 48, 200)
		local c = P.AddRoad({ { 500, 1600 }, { 900, 1700 } }, 96, 201, { type = 202, width = 16 }, { meta = "500 1600 900 1700 96" })
		local d = P.AddRoad({ { 500, 1900 }, { 900, 1900 } }, 96, 201, { type = 202, width = 16 }, { meta = "500 1900 900 1900 96" })
		eq(a, 1); eq(spike, 2); eq(c, 3); eq(d, 4)
		P.RemoveRoad(a) -- a gap
		local text = P.Serialize()
		truthy(text:find('{id=3,m="500 1600 900 1700 96"}', 1, true), text)
		truthy(not text:find("pts={500.00,1600", 1, true), "a road with a note carries no polyline")
		local before, n = Snapshot(e), P.Count()
		local made, skipped = P.Deserialize(text)
		eq(made, 3); eq(skipped, 0); eq(P.Count(), n); truthy(Same(before, Snapshot(e)), "the same squares")
		truthy(P.roads[3] and P.roads[4] and not P.roads[1], "the ids of the roads with notes are kept")
		eq(P.roads[3].meta, "500 1600 900 1700 96")
		local text2 = P.Serialize() -- (a road without a note is numbered again, after the others: that text then holds)
		P.Deserialize(text2); eq(P.Serialize(), text2)
		-- a new road gets an id that is not taken
		local fresh = P.AddRoad({ { 500, 2100 }, { 900, 2100 } }, 32, 200)
		truthy(P.roads[fresh] and fresh ~= 3 and fresh ~= 4, "fresh id " .. fresh)
		-- an id that is taken is not given twice
		local again = P.AddRoad({ { 500, 2300 }, { 900, 2300 } }, 32, 200, nil, { id = 3 })
		truthy(again ~= 3)
		-- no resolver (the road tool's gadget is off): those roads are skipped and counted, the others come back
		local Q = RoadPaint.New(e.api)
		made, skipped = Q.Deserialize(text)
		eq(made, 1); eq(skipped, 2)
		-- a note that makes no road is skipped, not an error
		made, skipped = P.Deserialize('{v=1,roads={{id=1,m="rubbish"},{id=2,m=7}}}')
		eq(made, 0); eq(skipped, 1); eq(P.Count(), 0)
	end)
end)

print(string.format("road paint: %d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
