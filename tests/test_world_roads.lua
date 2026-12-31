-- The road speeds' normalisation (LuaRules/Includes/roadgrades.lua, RoadPaint.NormaliseSpeeds, LuaRules/Gadgets/world_roads.lua)
-- against the stub engine. It says nothing about the engine's own pathfinder: that is for ind_road_detour.
-- From the repo root:  texlua tests/test_world_roads.lua
local H = dofile("tests/harness.lua")
local RoadPaint = dofile("LuaRules/Includes/roadpaint.lua")
local Grades = dofile("LuaRules/Includes/roadgrades.lua")

local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function near(a, b, msg) if type(a) ~= "number" or math.abs(a - b) > 1e-9 then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function truthy(v, msg) if not v then error(msg or "expected truthy", 2) end end

-- a bare engine: 256 types, every one of speed 1 unless given; GetTerrainTypeData returns name, hardness, tank, kbot, hover, ship, receiveTracks
local function Engine(types)
	local e = { speeds = {}, names = {} }
	for i = 0, 255 do e.speeds[i] = { 1, 1, 1, 1 }; e.names[i] = "" end
	for i, t in pairs(types or {}) do e.speeds[i] = t.speeds; e.names[i] = t.name or "" end
	e.api = {
		GetTerrainTypeData = function(i) local s = e.speeds[i]; if not s then return end return e.names[i], 0.5, s[1], s[2], s[3], s[4], true end,
		SetTerrainTypeData = function(i, a, b, c, d) e.speeds[i] = { a, b, c, d } end,
	}
	function e.max() local m = 0 for _, s in pairs(e.speeds) do for c = 1, 4 do if s[c] > m then m = s[c] end end end return m end
	return e
end

local MORO = { [0] = { name = "grass", speeds = { 1, 1, 1, 1 } }, [3] = { name = "mud", speeds = { 0.5, 0.5, 0.8, 0.5 } },
	[5] = { name = "deep water", speeds = { 0, 0, 0, 1 } } }

test("the grades: one table, fastest 2.5, scale 0.4, the ratios kept", function()
	near(Grades.FASTEST, 2.5)
	near(Grades.SCALE, 0.4)
	near(Grades.RATIO[200], 1.5)
	near(Grades.RATIO[201], 2.5)
	eq(Grades.Speed(2.5), 1.0, "the fastest is exactly 1.0")
	near(RoadPaint.SPEEDS[200], 1.5); near(RoadPaint.SPEEDS[201], 2.5) -- roadpaint reads the same table
	eq(RoadPaint.ROAD_TYPE, 200); eq(RoadPaint.ROAD_TYPE_FAST, 201)
end)

test("every speed is <= 1.0 afterwards, the fastest grade exactly 1.0, in all four move classes", function()
	local e = Engine(MORO)
	local r = RoadPaint.NormaliseSpeeds(e.api)
	truthy(r.ok and not r.already)
	eq(e.max(), 1.0)
	for c = 1, 4 do
		eq(e.speeds[201][c], 1.0, "type 201 class " .. c)
		near(e.speeds[200][c], 0.6, "type 200 class " .. c)
		near(e.speeds[0][c], 0.4, "ground class " .. c)
	end
	eq(r.maxAfter, 1.0)
	near(r.ground, 0.4)
end)

test("the ratios between road grades and bare ground are what they were (1.5 and 2.5)", function()
	local e = Engine(MORO)
	RoadPaint.NormaliseSpeeds(e.api)
	near(e.speeds[200][2] / e.speeds[0][2], 1.5)
	near(e.speeds[201][2] / e.speeds[0][2], 2.5)
end)

test("the shoulder grades (202, 203) are normalised too: 0.72 and 0.5, never above their cores, nothing above 1.0, 201 still exactly 1.0", function()
	local e = Engine(MORO)
	local r = RoadPaint.NormaliseSpeeds(e.api)
	for c = 1, 4 do
		near(e.speeds[202][c], 0.72, "fast shoulder class " .. c)
		near(e.speeds[203][c], 0.5, "track shoulder class " .. c)
		truthy(e.speeds[202][c] < e.speeds[201][c] and e.speeds[203][c] < e.speeds[200][c], "slower than the core")
		truthy(e.speeds[202][c] > e.speeds[0][c] and e.speeds[203][c] > e.speeds[0][c], "faster than bare ground")
	end
	eq(e.max(), 1.0); eq(e.speeds[201][2], 1.0)
	eq(#r.grades, 4, "the report lists four grades")
	-- 202 and 203 are ours: not scaled as map types, not reported as map types
	for _, t in ipairs(r.own) do truthy(t.type ~= 202 and t.type ~= 203) end
	-- a changed shoulder ratio (the spike's shoulder=R) is normalised the same way, and FASTEST stays
	local G = RoadPaint.GRADES
	truthy(G.SetRatio("fast_shoulder", 1.4))
	local e2 = Engine(MORO)
	RoadPaint.NormaliseSpeeds(e2.api)
	near(e2.speeds[202][2], 0.56); eq(e2.max(), 1.0); eq(G.FASTEST, 2.5)
	-- run again on what it left: recognised (the shoulders count in that test)
	truthy(RoadPaint.NormaliseSpeeds(e2.api).already)
	e2.speeds[202] = { 1, 1, 1, 1 }
	truthy(not RoadPaint.NormaliseSpeeds(e2.api).already, "a lost shoulder grade is not 'already'")
end)

test("the map's own types are scaled by the same factor: relative speeds kept, speed 0 stays 0, unnamed types too", function()
	local e = Engine(MORO)
	local r = RoadPaint.NormaliseSpeeds(e.api)
	near(e.speeds[3][1], 0.2); near(e.speeds[3][3], 0.32)
	near(e.speeds[3][2] / e.speeds[0][2], 0.5, "mud is still half of grass")
	eq(e.speeds[5][1], 0, "impassable stays 0"); eq(e.speeds[5][2], 0)
	near(e.speeds[5][4], 0.4, "ships on deep water scaled")
	near(e.speeds[77][2], 0.4, "an unused type")
	eq(#r.own, 3, "the map's own types are reported: grass, mud, water")
	eq(r.own[2].name, "mud"); near(r.own[2].before[1], 0.5); near(r.own[2].after[1], 0.2)
	eq(#r.above, 0); eq(r.maxBefore, 1.0)
end)

test("a map type above 1.0 is reported (the bound is the real max), and still scaled", function()
	local types = { [0] = { name = "grass", speeds = { 1, 1, 1, 1 } }, [9] = { name = "road", speeds = { 1, 1.5, 1, 1 } } }
	local e = Engine(types)
	local r = RoadPaint.NormaliseSpeeds(e.api)
	eq(#r.above, 1); eq(r.above[1].type, 9); eq(r.above[1].speed, 1.5); eq(r.maxBefore, 1.5)
	near(e.speeds[9][2], 0.6)
	eq(e.max(), 1.0)
end)

test("run again on what it left (a Lua reload): recognised, nothing changed", function()
	local e = Engine(MORO)
	RoadPaint.NormaliseSpeeds(e.api)
	local r = RoadPaint.NormaliseSpeeds(e.api)
	truthy(r.ok and r.already)
	near(e.speeds[0][2], 0.4, "not scaled twice"); near(e.speeds[3][2], 0.2); eq(e.speeds[201][2], 1.0)
end)

test("RestoreSpeeds puts the map's speeds back, and the grades to the default", function()
	local e = Engine(MORO)
	local r = RoadPaint.NormaliseSpeeds(e.api)
	RoadPaint.RestoreSpeeds(e.api, r)
	eq(e.speeds[0][2], 1); eq(e.speeds[3][3], 0.8); eq(e.speeds[5][4], 1)
	eq(e.speeds[200][2], 1); eq(e.speeds[201][2], 1)
end)

test("unreadable type 0: nothing is set, and it says so", function()
	local sets = 0
	local r = RoadPaint.NormaliseSpeeds({ GetTerrainTypeData = function() return end, SetTerrainTypeData = function() sets = sets + 1 end })
	eq(r.ok, false); eq(sets, 0)
end)

-- the gadget -----------------------------------------------------------------------------------------------

local function Lines(w, pattern)
	local out = {}
	for _, line in ipairs(w.log) do if line:find(pattern, 1, true) then out[#out + 1] = line end end
	return out
end

local function Gadget(w, name)
	for _, g in ipairs(w.gadgets) do if g.path:find(name, 1, true) then return g.gadget end end
end

test("at Initialize the typemap is normalised before anything is painted, and one 'roads:' line says what was set", function()
	local w = H.New({ terrainSpeeds = { [3] = { 0.5, 0.5, 0.5, 0.5 } } })
	near(w.terrainSpeeds[0][2], 0.4); near(w.terrainSpeeds[3][2], 0.2)
	near(w.terrainSpeeds[200][4], 0.6); eq(w.terrainSpeeds[201][1], 1.0)
	local lines = Lines(w, "[industry] roads: normalised:")
	eq(#lines, 1, "one line")
	truthy(lines[1]:find("200 track 1.50 x -> 0.600", 1, true) and lines[1]:find("201 fast 2.50 x -> 1.000", 1, true), lines[1])
	truthy(lines[1]:find("bare ground type 0 now 0.400", 1, true), lines[1])
	truthy(lines[1]:find("Highest speed now 1.000", 1, true), lines[1])
	eq(#Lines(w, "WARNING"), 0, "no warning for the plain case")
	local first, cell
	for i, line in ipairs(w.log) do
		if not first and line:find("[industry] roads: normalised:", 1, true) then first = i end
		if not cell and line:find("typemap cell taken as", 1, true) then cell = i end -- (DetectCell paints one square and puts it back)
	end
	truthy(first and cell and first < cell, "the speeds are set before the first paint")
	for k, t in pairs(w.terrain) do eq(t, 0, "a square left painted at start: " .. tostring(k)) end
end)

test("a map type above 1.0 gives a loud warning naming the real maximum", function()
	local w = H.New({ terrainSpeeds = { [9] = { 1, 1.5, 1, 1 } } })
	local lines = Lines(w, "[industry] roads: WARNING 1 map terrain type(s) were ABOVE 1.0 initially")
	eq(#lines, 1)
	truthy(lines[1]:find("9", 1, true) and lines[1]:find("1.500", 1, true), lines[1])
	near(w.terrainSpeeds[9][2], 0.6)
end)

test("mod option qtpfs set: the gadget warns that roads will not attract folk; unset: no warning", function()
	local w = H.New({ modOptions = { qtpfs = "1" } })
	eq(#Lines(w, "[industry] roads: WARNING pathfinder is QTPFS, roads will not attract folk"), 1)
	local w2 = H.New()
	eq(#Lines(w2, "WARNING pathfinder is QTPFS"), 0)
	local w3 = H.New({ modOptions = { qtpfs = "0" } })
	eq(#Lines(w3, "WARNING pathfinder is QTPFS"), 0)
end)

test("GG.Roads has one owner: world_roads.lua; the spike uses its painter and never makes one", function()
	local w = H.New()
	w.Start()
	local roads = w.G.GG.Roads
	truthy(roads and roads.Paint and roads.Serialize and roads.Load and roads.Normalised)
	near(roads.Scale, 0.4); near(roads.GroundSpeed, 0.4)
	local owners = {}
	for _, dir in ipairs({ "LuaRules/Gadgets", "LuaRules/Includes" }) do
		local p = io.popen('grep -ln "GG.Roads *=" ' .. dir .. "/*.lua")
		for line in p:lines() do owners[#owners + 1] = line end
		p:close()
	end
	eq(#owners, 1, "files that assign GG.Roads: " .. table.concat(owners, " "))
	truthy(owners[1]:find("world_roads.lua", 1, true), owners[1])
end)

test("a second Initialize (a reload) does not scale twice; Shutdown puts the map's speeds back", function()
	local w = H.New()
	w.Start()
	local g = Gadget(w, "world_roads.lua")
	g:Initialize()
	near(w.terrainSpeeds[0][2], 0.4, "ground")
	truthy(#Lines(w, "already normalised") >= 1)
	g:Shutdown()
	eq(w.G.GG.Roads, nil)
	-- (the first Initialize's report did the setting, and it is that one that restores: the second found it already done)
end)

test("Shutdown after one Initialize restores the speeds", function()
	local w = H.New()
	w.Start()
	Gadget(w, "world_roads.lua"):Shutdown()
	eq(w.terrainSpeeds[0][2], 1); eq(w.terrainSpeeds[200][2], 1); eq(w.terrainSpeeds[201][2], 1)
end)

test("saved roads go through GG.Roads and come back", function()
	local w = H.New()
	w.Start()
	local id = w.G.GG.Roads.Paint.AddRoad({ { 200, 200 }, { 600, 200 } }, 32, 200)
	truthy(id)
	local text = w.G.GG.Roads.Serialize()
	w.G.GG.Roads.Paint.RestoreAll()
	eq(w.G.GG.Roads.Paint.Count(), 0)
	w.G.GG.Roads.Load(text)
	truthy(w.G.GG.Roads.Paint.Count() > 20)
end)


-- self-healing after the engine's own save is loaded (the engine process restarts: speeds and typemap back at the map's, the Lua state kept)

local function Restart(w, mapSpeeds)
	for k in pairs(w.terrainSpeeds) do w.terrainSpeeds[k] = nil end
	w.terrainSpeeds[0], w.terrainSpeeds[1] = { 1, 1, 1, 1 }, { 1, 1, 1, 1 }
	for i, v in pairs(mapSpeeds or {}) do w.terrainSpeeds[i] = v end
	for k in pairs(w.terrain) do w.terrain[k] = nil end
end

local function Painted(w, kind)
	local n = 0
	for _, t in pairs(w.terrain) do if t == kind then n = n + 1 end end
	return n
end

local function ShoulderWorld()
	local w = H.New({ terrainSpeeds = { [3] = { 0.5, 0.5, 0.8, 0.5 } } })
	w.Start()
	w.G.GG.Roads.Paint.AddRoad({ { 200, 200 }, { 600, 200 } }, 96, 201, { type = 202, width = 16 })
	return w
end

local function RoadWorld()
	local w = H.New({ terrainSpeeds = { [3] = { 0.5, 0.5, 0.8, 0.5 } } })
	w.Start()
	w.G.GG.Roads.Paint.AddRoad({ { 200, 200 }, { 600, 200 } }, 32, 200)
	return w
end

test("nothing lost: the periodic check changes nothing and says nothing", function()
	local w = RoadWorld()
	local cells = Painted(w, 200)
	truthy(cells > 20)
	w.Step(300)
	eq(#Lines(w, "WARNING"), 0); eq(#Lines(w, "healed"), 0); eq(#Lines(w, "normalised:"), 1, "not normalised again")
	near(w.terrainSpeeds[0][2], 0.4); near(w.terrainSpeeds[3][2], 0.2); eq(w.terrainSpeeds[201][2], 1.0)
	eq(Painted(w, 200), cells); eq(w.G.GG.Roads.Heals(), 0)
end)

test("an engine restart: one warning, normalised once (scale x0.4 not x0.16), the roads painted again, nothing more afterwards", function()
	local w = RoadWorld()
	w.Step(1)
	local cells = Painted(w, 200)
	Restart(w, { [3] = { 0.5, 0.5, 0.8, 0.5 } })
	eq(Painted(w, 200), 0)
	w.Step(29) -- frame 30: the next check
	local warn = Lines(w, "WARNING terrain speeds were lost (engine save loaded?): normalising again")
	eq(#warn, 1, "one warning")
	near(w.terrainSpeeds[0][2], 0.4); near(w.terrainSpeeds[3][2], 0.2); near(w.terrainSpeeds[3][3], 0.32)
	near(w.terrainSpeeds[200][2], 0.6); eq(w.terrainSpeeds[201][2], 1.0); eq(w.terrainSpeeds[77][2], 0.4)
	eq(Painted(w, 200), cells, "every road square painted again")
	local healed = Lines(w, "healed:")
	eq(#healed, 1); truthy(healed[1]:find("1 road(s)", 1, true) and not healed[1]:find("none held", 1, true), healed[1])
	eq(#Lines(w, "normalised:"), 2, "the start and the heal")
	w.Step(600)
	eq(#Lines(w, "WARNING"), 1, "no spam"); eq(w.G.GG.Roads.Heals(), 1)
	near(w.terrainSpeeds[0][2], 0.4, "not scaled again")
	near(w.G.GG.Roads.GroundSpeed, 0.4)
end)

test("Shutdown after a heal puts the map's speeds and the typemap back", function()
	local w = RoadWorld()
	w.Step(1)
	Restart(w, { [3] = { 0.5, 0.5, 0.8, 0.5 } })
	w.Step(29)
	Gadget(w, "world_roads.lua"):Shutdown()
	eq(w.terrainSpeeds[0][2], 1); near(w.terrainSpeeds[3][2], 0.5); near(w.terrainSpeeds[3][3], 0.8)
	eq(w.terrainSpeeds[200][2], 1); eq(w.terrainSpeeds[201][2], 1)
	eq(Painted(w, 200), 0)
end)

test("a heal on the very first frame (the first check runs at once)", function()
	local w = RoadWorld()
	Restart(w, { [3] = { 0.5, 0.5, 0.8, 0.5 } })
	w.Step(1)
	eq(#Lines(w, "normalising again"), 1)
	near(w.terrainSpeeds[0][2], 0.4)
end)

test("repeated losses: healed each time (up to the cap), the warning rate-limited, then it gives up once", function()
	local w = RoadWorld()
	w.Step(1)
	for i = 1, 5 do
		Restart(w); w.Step(30)
		near(w.terrainSpeeds[0][2], 0.4, "heal " .. i)
	end
	eq(#Lines(w, "normalising again"), 1, "rate-limited: one warning inside 900 frames")
	Restart(w); w.Step(30); Restart(w); w.Step(30)
	eq(#Lines(w, "not normalising again"), 1)
	eq(w.terrainSpeeds[0][2], 1, "past the cap it leaves it")
end)

test("only the typemap lost: the roads are painted again, speeds untouched", function()
	local w = RoadWorld()
	w.Step(1)
	local cells = Painted(w, 200)
	for k in pairs(w.terrain) do w.terrain[k] = nil end
	w.Step(29)
	eq(#Lines(w, "WARNING the typemap lost the roads"), 1)
	eq(Painted(w, 200), cells)
	eq(#Lines(w, "normalising again"), 0); near(w.terrainSpeeds[0][2], 0.4)
end)

test("only the grades lost: they are set again and bare ground is not scaled twice", function()
	local w = RoadWorld()
	w.Step(1)
	w.terrainSpeeds[200] = { 1, 1, 1, 1 }; w.terrainSpeeds[201] = { 1, 1, 1, 1 }
	w.Step(29)
	eq(#Lines(w, "WARNING the road grades"), 1)
	near(w.terrainSpeeds[0][2], 0.4); near(w.terrainSpeeds[200][2], 0.6); eq(w.terrainSpeeds[201][2], 1.0)
end)

test("shoulders: set at Initialize, painted by AddRoad, and an engine restart heals the speeds AND repaints the shoulders", function()
	local w = ShoulderWorld()
	near(w.terrainSpeeds[202][2], 0.72); near(w.terrainSpeeds[203][2], 0.5); eq(w.terrainSpeeds[201][2], 1.0)
	local core, shoulder = Painted(w, 201), Painted(w, 202)
	truthy(core > 20 and shoulder > 10, core .. " core, " .. shoulder .. " shoulder")
	w.Step(1)
	Restart(w, { [3] = { 0.5, 0.5, 0.8, 0.5 } })
	eq(Painted(w, 202), 0)
	w.Step(29)
	eq(#Lines(w, "normalising again"), 1)
	near(w.terrainSpeeds[0][2], 0.4); near(w.terrainSpeeds[202][2], 0.72); near(w.terrainSpeeds[203][2], 0.5); eq(w.terrainSpeeds[201][2], 1.0)
	eq(Painted(w, 201), core, "the core painted again"); eq(Painted(w, 202), shoulder, "and the shoulders")
	for _, s in pairs(w.terrainSpeeds) do for c = 1, 4 do truthy(s[c] <= 1.0, "no speed above 1.0") end end
end)

test("shoulders: only the typemap lost -> repainted with shoulders; only a shoulder grade lost -> set again", function()
	local w = ShoulderWorld()
	w.Step(1)
	local core, shoulder = Painted(w, 201), Painted(w, 202)
	for k in pairs(w.terrain) do w.terrain[k] = nil end
	w.Step(29)
	eq(#Lines(w, "WARNING the typemap lost the roads"), 1)
	eq(Painted(w, 201), core); eq(Painted(w, 202), shoulder)
	w.terrainSpeeds[202] = { 1, 1, 1, 1 } -- the grades heal also checks the shoulders
	w.Step(30)
	eq(#Lines(w, "WARNING the road grades"), 1)
	near(w.terrainSpeeds[202][2], 0.72); near(w.terrainSpeeds[0][2], 0.4)
end)

test("shoulders: a ratio changed through GG.Roads.Grades is what the heal sets again (one table, one source)", function()
	local w = ShoulderWorld()
	w.Step(1)
	local G = w.G.GG.Roads.Grades
	truthy(G and G.SetRatio, "the gadget exposes its grades")
	truthy(G.SetRatio("fast_shoulder", 1.4))
	-- (the spike also sets the engine's speed: ratio / FASTEST)
	w.terrainSpeeds[202] = { G.Speed(1.4), G.Speed(1.4), G.Speed(1.4), G.Speed(1.4) }
	w.Step(30)
	eq(#Lines(w, "WARNING the road grades"), 0, "no heal: the new ratio is the right one")
	w.terrainSpeeds[202] = { 1, 1, 1, 1 }
	w.Step(30)
	near(w.terrainSpeeds[202][2], 0.56, "set again to the changed ratio, not the default 0.72")
	eq(G.FASTEST, 2.5)
end)

test("Shutdown puts the shoulder grades' speeds and the shoulder cells back", function()
	local w = ShoulderWorld()
	w.Step(1)
	Gadget(w, "world_roads.lua"):Shutdown()
	eq(w.terrainSpeeds[202][2], 1); eq(w.terrainSpeeds[203][2], 1)
	eq(Painted(w, 201), 0); eq(Painted(w, 202), 0)
end)

test("bare ground at some other speed: warned once, left alone", function()
	local w = RoadWorld()
	w.Step(1)
	w.terrainSpeeds[0] = { 0.7, 0.7, 0.7, 0.7 }
	w.Step(300)
	eq(#Lines(w, "neither the normalised"), 1)
	near(w.terrainSpeeds[0][2], 0.7)
end)

print(string.format("world roads: %d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
