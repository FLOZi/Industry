-- texlua tests/test_gfx_carried.lua
-- What folk are seen to carry: the lists of shapes, the real gfx_carried.lua with a stand-in for gl, and
-- the messages it gets in the game
local failed = 0
local function check(cond, msg) if not cond then failed = failed + 1; print("FAIL " .. msg) end end
local H = dofile("tests/harness.lua")
local Things, Models = dofile("LuaRules/Configs/carried.lua"), dofile("LuaRules/Configs/carried_models.lua")
local Carts = dofile("LuaRules/Configs/carts.lua")
math.atan2 = math.atan2 or math.atan
local Goods, Walks = dofile("LuaRules/Includes/goods.lua"), dofile("LuaRules/Configs/folk_walk.lua")

for goods in pairs(Goods.defs) do check(Things[goods], goods .. " can be seen when carried") end
local data = {}
for _, name in ipairs({ "folk_man", "folk_woman" }) do data[name] = assert(io.open("Objects3d/Folk/" .. name .. ".s3o", "rb")):read("*a") end
for name, thing in pairs(Things) do
	for file, d in pairs(data) do check(d:find(thing.at .. "\0", 1, true), file .. " has a piece for " .. name .. ": " .. thing.at) end
	for who, walk in pairs(Walks) do check(walk.hold[thing.pose] or walk.work[thing.pose] or walk.push[thing.pose], who .. " can hold " .. name) end
	for _, model in ipairs(thing.models) do check(Models[model], name .. " has a shape " .. model) end
	if thing.each then check(Models[thing.each .. "_1"], name .. " has shapes for each") end
	for _, cart in ipairs({ thing.cart or false, thing.beside or false }) do
		if cart then check(Carts[cart] and Models[Carts[cart].body] and Models[Carts[cart].wheel], name .. " has a cart " .. cart) end
	end
	for goods, each in pairs(thing.loads or {}) do
		check(Goods.defs[goods] and Models[each .. "_" .. 3 * Goods.Load(5, goods)], "a hand cart shows three loads of " .. goods)
	end
end
check(Models["loaf_" .. Goods.Load(5, "bread")], "there are as many loaves as somebody can carry")
for name, m in pairs(Models) do
	check(#m > 0 and #m % 24 == 0, name .. " is whole triangles")
	for i = 1, #m, 8 do
		local n = m[i + 3] ^ 2 + m[i + 4] ^ 2 + m[i + 5] ^ 2
		if math.abs(n - 1) > 0.05 then check(false, name .. ": a normal is not of length 1") break end
		if m[i + 6] < 0 or m[i + 6] > 1 or m[i + 7] < 0 or m[i + 7] > 1 then check(false, name .. ": off the picture") break end
	end
	for i = 1, #m, 24 do -- each triangle faces the way its corners' normals do
		local function P(k) return m[i + k * 8], m[i + k * 8 + 1], m[i + k * 8 + 2] end
		local ax, ay, az = P(0); local bx, by, bz = P(1); local cx, cy, cz = P(2)
		local ux, uy, uz, vx, vy, vz = bx - ax, by - ay, bz - az, cx - ax, cy - ay, cz - az
		local x, y, z = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
		local nx, ny, nz = 0, 0, 0
		for k = 0, 2 do nx, ny, nz = nx + m[i + k * 8 + 3], ny + m[i + k * 8 + 4], nz + m[i + k * 8 + 5] end
		if x * nx + y * ny + z * nz < -0.02 then check(false, name .. ": a triangle is inside out") break end
	end
end
check(io.open("UnitTextures/carried.png", "rb"), "the picture exists")

-- The gadget
local function Run(noShader)
	local u = { drawn = {}, depth = 0, on = {}, alive = { [5] = true, [6] = true } }
	local actions, made, lists = {}, 0, {}
	local gl = {}
	local function Remember(name) gl[name] = function(...) u.on[name] = (...) end end
	for _, name in ipairs({ "DepthTest", "DepthMask", "Culling", "Blending", "UseShader" }) do Remember(name) end
	for _, name in ipairs({ "Color", "Normal", "TexCoord", "UniformMatrix", "DeleteTexture", "DeleteShader" }) do gl[name] = function() end end
	gl.Uniform = function(loc, a, b, c) assert(loc and a and b and c) end
	gl.Texture = function(_, name) u.on.Texture = name end
	gl.Vertex = function(x, y, z) assert(x and y and z); u.corners = u.corners + 1 end
	gl.BeginEnd = function(_, fn, ...) fn(...) end
	gl.CreateList = function(fn, ...) made = made + 1; u.corners = 0; fn(...); lists[made] = u.corners; return made end
	gl.DeleteList = function(id) assert(lists[id]); lists[id] = nil end
	gl.Translate = function(x, y, z) assert(x and y and z and u.unit) end
	gl.Rotate = function(a, x) assert(x == 1 and u.unit); u.turned[#u.turned + 1] = a end
	gl.CallList = function(id) assert(u.unit and (u.piece or u.pushed) and u.on.Texture, "drawn on a piece"); u.drawn[#u.drawn + 1] = { u.unit, u.piece, assert(lists[id]) } end
	gl.PushMatrix = function() u.depth = u.depth + 1 end
	gl.PopMatrix = function() u.depth = u.depth - 1; if u.depth == 0 then u.unit, u.piece = nil, nil end end
	gl.UnitMultMatrix = function(id) u.unit = id end
	gl.UnitPieceMultMatrix = function(id, p) assert(u.unit == id, "the unit's place first"); u.piece = p end
	gl.CreateShader = function() return not noShader and 9 or nil end
	gl.GetShaderLog = function() return "no" end
	gl.GetUniformLocation = function() return 1 end
	gl.GetSun = function() return 0.3, 0.8, 0.5 end
	local env
	env = setmetatable({
		gadget = {}, gl = gl, GL = { TRIANGLES = 4, LEQUAL = 1, BACK = 2 },
		VFS = { Include = function(path) return setfenv and setfenv(assert(loadfile(path)), env)() or assert(loadfile(path, "t", env))() end },
		gadgetHandler = { IsSyncedCode = function() return false end, AddSyncAction = function(_, n, f) actions[n] = f end, RemoveSyncAction = function(_, n) actions[n] = nil end },
		Spring = {
			ValidUnitID = function(id) return u.alive[id] end,
			GetUnitPieceMap = function() return { rshoulder = 3, carry = 4, ground = 1 } end,
			GetUnitViewPosition = function() return 100, 20, u.z or 200 end, GetUnitVectors = function() return { 0, 0, 1 }, { 0, 1, 0 }, { -1, 0, 0 } end,
			GetGroundHeight = function(_, z) return 20 + (u.slope or 0) * (z - (u.z or 200)) end,
			IsUnitInView = function(id) return u.hidden ~= id end, IsUnitIcon = function() return false end, Echo = function() u.said = true end,
		},
	}, { __index = _G })
	local path = "LuaRules/Gadgets/gfx_carried.lua"
	if setfenv then setfenv(assert(loadfile(path)), env)() else assert(loadfile(path, "t", env))() end
	u.gadget = env.gadget
	u.gadget:Initialize()
	u.Carry = function(...) actions.FolkCarry("FolkCarry", ...) end
	u.Draw = function() u.drawn, u.turned = {}, {}; u.gadget:DrawWorld(); check(u.depth == 0, "matrices are put back"); return #u.drawn end
	u.lists = lists
	return u
end
for _, noShader in ipairs({ false, true }) do
	local u = Run(noShader)
	check(u.Draw() == 0 and next(u.on) == nil, "nothing carried, nothing touched")
	u.Carry(5, "bricks", 1)
	check(u.Draw() == 1 and u.drawn[1][1] == 5 and u.drawn[1][2] == 3 and u.drawn[1][3] == #Models.hod / 8, "a hod on the shoulder")
	check(u.on.Texture == false and u.on.DepthMask == false and u.on.DepthTest == false and u.on.Culling == false and u.on.Blending == true and (noShader or u.on.UseShader == 0), "the state is put back")
	u.Carry(6, "bread", 3)
	check(u.Draw() == 5, "and a basket with three loaves")
	u.Carry(6, "bread", 99)
	check(u.Draw() == 7, "no more loaves than there is room for")
	u.hidden = 6
	check(u.Draw() == 1, "not when out of sight")
	u.hidden = nil
	u.Carry(5, nil, nil)
	check(u.Draw() == 6, "put down")
	u.gadget:UnitDestroyed(6)
	check(u.Draw() == 0, "gone with its bearer")
	-- what is pushed
	u.pushed = true
	u.Carry(5, "clay", 1)
	check(u.Draw() == 3 and u.turned[1] == 0, "a barrow, the clay in it and its wheel")
	u.z = 200 + math.pi * Carts.barrow.radius / 2; u.Draw()
	check(math.abs(u.turned[2] - 90) < 1e-6, "pushed a quarter of the way round its wheel: " .. u.turned[2])
	u.slope = 0.5; u.Draw(); check(u.turned[1] < -20, "tipped up where the ground rises")
	u.slope = nil; u.z = 900; u.Draw(); check(math.abs(u.turned[2] - 90) < 1e-6, "its wheel does not spin when they are put somewhere else")
	u.Carry(5, "digging", 1); check(u.Draw() == 3, "a spade, and the barrow stood beside")
	u.Carry(5, nil, nil, true); check(u.Draw() == 2, "the hand cart, empty")
	u.Carry(5, "bricks", 12, true); check(u.Draw() == 14, "and with twelve bricks")
	u.Carry(5, "flour", 4, true); check(u.Draw() == 2, "a goods it has no shapes for")
	u.Carry(5, nil, nil); check(u.Draw() == 0, "left at the yard")
	u.pushed = nil
	u.Carry(6, "no such thing", 1); u.Carry(77, "bricks", 1)
	check(u.Draw() == 0, "nothing unknown, and nobody who is not there")
	check(noShader == (u.said or false), "it says if there is no shader")
	u.gadget:Shutdown()
	check(next(u.lists) == nil, "it tidies up")
end

-- In the game: told when a load is taken up, and when it is put down
local w = H.New({ capacity = 1 })
local State = w.G.GG.State
local worker = State.classes.worker:Begin(500, 0, 500)
local other = State.classes.worker:Begin(600, 0, 500)
local function Last()
	for i = #w.unsynced, 1, -1 do if w.unsynced[i][1] == "FolkCarry" then return w.unsynced[i][2], w.unsynced[i][3], w.unsynced[i][4] end end
end
check(worker:ReceiveResource("bricks", 1), "takes a brick")
local id, what, n = Last()
check(id == worker.unitID and what == "bricks" and n == 1, "and is seen to")
check(worker:TransferResource(other.oid, "bricks", 1), "hands it on")
id, what = Last()
check(id == worker.unitID and what == nil, "and is seen without it")
local text = w.G.GG.SaveLoad.Capture()
w.unsynced = {}
check(w.G.GG.SaveLoad.Restore(text), "it loads")
local seen
for _, m in ipairs(w.unsynced) do if m[1] == "FolkCarry" and m[3] == "bricks" then seen = m[2] end end
check(seen and seen == State.Get(other.oid).unitID, "after a load they are seen with it again")

print(failed == 0 and "gfx_carried: ok" or (failed .. " failed"))
os.exit(failed == 0 and 0 or 1)
