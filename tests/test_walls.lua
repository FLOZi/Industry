-- The walls of the builder's yard (LuaRules/Includes/walls.lua): its fence and shed, which folk can't walk through.
-- From the repo root:  texlua tests/test_walls.lua
local H = dofile("tests/harness.lua")

local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function truthy(v, msg) if not v then error(msg or "expected truthy", 2) end end

local N = 14 -- squares of 8 elmos
-- which squares of a yard at yx, yz are blocked by what stands there: [row][column], the row nearest the back first
local function Blocked(w, yx, yz)
	local grid, count = {}, 0
	for z = 1, N do grid[z] = {} end
	for _, f in pairs(w.features) do
		if f.blocking then
			count = count + 1
			for i = -1, 0 do for j = -1, 0 do
				local x, z = (f.x - yx) / 8 + N / 2 + i + 1, (f.z - yz) / 8 + N / 2 + j + 1
				eq(x % 1, 0, "on the grid"); truthy(x >= 1 and x <= N and z >= 1 and z <= N, "outside the yard")
				grid[z][x] = true
			end end
		end
	end
	return grid, count
end
local function World(facing, opts)
	local w = H.New(opts)
	w.Start()
	local State = w.G.GG.State
	for id, u in pairs(w.units) do if u.def.name == "log_buildersyard" then w.G.Spring.DestroyUnit(id) end end
	local yard = State.classes.yard:Begin("log_buildersyard", 1000, 0, 1000, facing or 0, true)
	return w, yard
end
local MAP = H.YardWalls()
local function Letter(x, z) return MAP:sub((z - 1) * N + x, (z - 1) * N + x) end

test("the map fits the yard, and the gateway is the only way in", function()
	eq(#MAP, N * N); truthy(not MAP:find("[^ou]"))
	-- what can be walked on is all one piece, and it reaches the edge only in front, across three squares
	local edge = 0
	for i = 1, N do
		truthy(Letter(i, 1) == "o" and Letter(1, i) == "o" and Letter(N, i) == "o")
		truthy(Letter(i, 2) == "o" and Letter(2, i) == "o" and Letter(N - 1, i) == "o", "two thick")
		if Letter(i, N) == "u" then edge = edge + 1; eq(Letter(i, N - 1), "u") end
	end
	eq(edge, 3)
	local todo, seen, n = { { 9, N } }, { [N * 100 + 9] = true }, 0
	while #todo > 0 do
		local x, z = table.unpack(table.remove(todo)); n = n + 1
		for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
			local a, b = x + d[1], z + d[2]
			if a >= 1 and a <= N and b >= 1 and b <= N and Letter(a, b) == "u" and not seen[b * 100 + a] then seen[b * 100 + a] = true; todo[#todo + 1] = { a, b } end
		end
	end
	local _, floor = MAP:gsub("u", "")
	eq(n, floor)
end)

test("what blocks is just what the map says, whichever way the yard faces", function()
	for facing = 0, 3 do
		local w = World(facing)
		local grid = Blocked(w, 1000, 1000)
		for z = 1, N do for x = 1, N do
			local dx, dz = x - N / 2 - .5, z - N / 2 - .5
			for _ = 1, facing do dx, dz = dz, -dx end
			eq(grid[dz + N / 2 + .5][dx + N / 2 + .5] or false, Letter(x, z) == "o", "facing " .. facing .. ", " .. x .. " " .. z)
		end end
	end
end)

test("the unit itself blocks nothing, and no building goes in the yard", function()
	local w, yard = World()
	truthy(w.units[yard.unitID].passable or w.units[yard.unitID].offMap)
	truthy(w.G.GG.BuildingMask.Get(62, 62) == 0, "kept free"); eq(w.G.GG.BuildingMask.Get(50, 62), 1)
end)

test("they go with the yard, and a second look puts up nothing new", function()
	local w, yard = World()
	local _, n = Blocked(w, 1000, 1000); truthy(n > 20)
	yard:ShowSite(true); yard:ShowSite(true)
	local _, again = Blocked(w, 1000, 1000); eq(again, n)
	w.G.Spring.DestroyUnit(yard.unitID)
	local _, left = Blocked(w, 1000, 1000); eq(left, 0); eq(w.G.GG.BuildingMask.Get(62, 62), 1)
end)

test("some that the engine brought back with a game are replaced", function()
	local w, yard = World()
	local _, n = Blocked(w, 1000, 1000)
	w.G.Spring.CreateFeature("wall_block", 1020, 0, 1052, 0, -1) -- in the gateway
	for id in pairs(w.features) do if w.features[id].x == 1000 - 48 then w.G.Spring.DestroyFeature(id) break end end
	yard:ShowSite(true)
	local grid, now = Blocked(w, 1000, 1000)
	eq(now, n); truthy(not grid[N][9])
end)

test("a yard that is being built has none until work begins", function()
	local w = World()
	local yard = w.G.GG.State.classes.yard:Begin("log_buildersyard", 2000, 0, 2000, 0)
	local function Near() local n = 0; for _, f in pairs(w.features) do if f.blocking and f.x > 1500 then n = n + 1 end end; return n end
	truthy(not yard.finished); eq(yard:SiteStage() == "building" and 0 or Near(), 0)
	yard.buildLeft = yard.buildTime / 2
	yard:ShowSite(); truthy(Near() > 20)
end)

test("whoever has business there stops outside the fence: nobody is sent to the middle", function()
	local w = H.New({ capacity = 1 })
	w.Start()
	local State, yard = w.G.GG.State, nil
	State.ForEach(function(o) if o.type == "yard" then yard = o end end)
	yard.resources.bricks, yard.resources.timber = 100, 98
	State.classes.warehouse:Begin("warehouse", 1400, 0, 1000, 0, true).resources.timber = 90 -- (for the porter to fetch)
	local beside = 0
	for _ = 1, 3000 do
		w.Step(2)
		for _, u in pairs(w.units) do
			if u.goal then
				local dx, dz = math.abs(u.goal.x - yard.xyz[1]), math.abs(u.goal.z - yard.xyz[3])
				truthy(dx > 1 or dz > 1, "sent to the middle of the yard")
				if math.max(dx, dz) == 68 then beside = beside + 1 end
			end
		end
	end
	truthy(beside > 0)
end)

print(string.format("walls: %d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
