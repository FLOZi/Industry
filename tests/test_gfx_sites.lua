-- texlua tests/test_gfx_sites.lua
-- Building sites: the outline and the ground plate. Real sites in the stub engine, and what they send
-- passed on to the real gfx_sites.lua, with stand-ins for gl and the decals.
local failed = 0
local function check(cond, msg) if not cond then failed = failed + 1; print("FAIL " .. msg) end end
local function near(a, b) return math.abs(a - b) < 0.01 end
local H = dofile("tests/harness.lua")

local Marks = dofile("LuaRules/Configs/site_marks.lua")
local function World(opts)
	opts = opts or {}
	local u = { decals = {}, echoes = 0, flagCorners = #Marks.flag / 8 }
	local w = H.New({ capacity = 10 })
	u.w = w
	-- the cottage has a ground plate, and nothing else does
	w.def.cottage.customParams.groundplate = "res_cottage_plate.png"
	w.def.cottage.buildingDecalSizeX, w.def.cottage.buildingDecalSizeY = 8, 6
	local actions, read, nextID = {}, 0, 0
	local strip, lines, state = nil, {}, {}
	local lists, at, depth = {}, nil, 0
	local turned, shader, sent -- by gl.Rotate; in use; its uniforms
	u.frame, u.offset, u.wind = 1000, 0, { 10, 1, 0 } -- wind: strength, and the way it blows (x, z)
	u.shaders = {}
	local S = w.G.Spring
	local env
	env = setmetatable({
		gadget = {}, UnitDefs = w.G.UnitDefs, GL = { LINE_STRIP = 3, TRIANGLES = 4, LEQUAL = 1, BACK = 2 },
		VFS = { ZIP = 1, Include = function(path) return w.G.VFS.Include(path, env) end },
		gl = {
			DepthTest = function(on) state.depth, state.touched = on, true end,
			LineWidth = function(n) state.width, state.touched = n, true end,
			Color = function(r, g, b, a) state.colour, state.touched = { r, g, b, a }, true end,
			BeginEnd = function(_, fn, ...) strip = {}; fn(...); if u.listing then return end; lines[#lines + 1] = { points = strip, colour = state.colour, width = state.width, depth = state.depth } end,
			Vertex = function(x, y, z) strip[#strip + 1] = { x, y, z } end,
			Normal = function() end, TexCoord = function() end, DepthMask = function(on) state.mask = on end,
			Culling = function(on) state.culling = on end, Blending = function(on) state.blending = on end,
			Texture = function(_, name) state.texture = name end, DeleteTexture = function() end,
			CreateList = function(fn, ...) u.listing = true; fn(...); u.listing = nil; lists[#lists + 1] = #strip; return #lists end,
			DeleteList = function(id) assert(lists[id]); u.deleted = (u.deleted or 0) + 1 end,
			CallList = function(id)
				assert(at and state.texture == "unittextures/site_marks.png")
				local seen = lists[id] == u.flagCorners and u.flags or u.marks
				local m = { at[1], at[2], at[3], corners = lists[id], turned = turned, shader = shader }
				for k, v in pairs(sent or {}) do m[k] = v end
				seen[#seen + 1] = m
			end,
			Rotate = function(degrees, x, y, z) assert(at and x == 0 and y == 1 and z == 0); turned = degrees end,
			CreateShader = opts.shaders and function(t)
				if t.vertex:find("Move(place, normal);", 1, true) and opts.shaders == "still" then return nil end
				u.shaders[#u.shaders + 1] = t
				return #u.shaders
			end,
			DeleteShader = function(id) assert(u.shaders[id]); u.shaders[id] = false end,
			GetShaderLog = function() return "a log" end,
			UseShader = function(id) shader = id ~= 0 and id or nil; sent = {}; state.shader = id end,
			GetUniformLocation = function(id, name) return u.shaders[id].vertex:find("%f[%w]" .. name .. "%f[%W]") and name or u.shaders[id].fragment:find(name) and name or -1 end,
			Uniform = function(name, v) assert(shader and name ~= -1 and v); sent[name] = v end,
			UniformMatrix = function() assert(shader) end,
			GetSun = function() return 0.5, 0.7, 0.5 end,
			PushMatrix = function() depth = depth + 1 end, PopMatrix = function() depth = depth - 1; at, turned = nil, nil end,
			Translate = function(...) at = { ... } end,
		},
		gadgetHandler = { IsSyncedCode = function() return false end,
			AddSyncAction = function(_, n, f) actions[n] = f end, RemoveSyncAction = function(_, n) actions[n] = nil end },
		Spring = {
			ValidUnitID = S.ValidUnitID, GetUnitDefID = S.GetUnitDefID, GetUnitPosition = S.GetUnitPosition, GetUnitBuildFacing = S.GetUnitBuildFacing,
			GetGroundHeight = function(x) return x / 10 end, -- a slope
			IsSphereInView = function(x, y, z, r) assert(x and y and z and r); return not u.away end,
			CreateGroundDecal = function()
				if opts.noDecals then return nil end
				nextID = nextID + 1; u.decals[nextID] = {}
				return nextID
			end,
			DestroyGroundDecal = function(id) assert(u.decals[id]); u.decals[id] = nil end,
			SetGroundDecalTexture = function(id, name) u.decals[id].texture = name; return not opts.noTexture end,
			SetGroundDecalQuadPosAndHeight = function(id, ...) u.decals[id].quad = { ... } end,
			SetGroundDecalRotation = function(id, r) u.decals[id].rot = r end,
			SetGroundDecalTint = function() end,
			SetGroundDecalAlpha = function(id, a, fall) u.decals[id].alpha = a; assert(fall == 0) end,
			Echo = function(text) u.echoes = u.echoes + 1; u.said = text end,
			GetGameFrame = function() return u.frame end, GetFrameTimeOffset = function() return u.offset end,
			GetWind = function() u.asked = (u.asked or 0) + 1; local w = u.wind; return w[2] * w[1], 0, w[3] * w[1], w[1], w[2], 0, w[3] end,
		},
	}, { __index = _G })
	local path = "LuaRules/Gadgets/gfx_sites.lua"
	if setfenv then setfenv(assert(loadfile(path)), env)() else assert(loadfile(path, "t", env))() end
	u.gadget = env.gadget
	u.gadget:Initialize()
	-- a unit that dies is gone from the unsynced side at once, before what is sent after it
	local destroy = S.DestroyUnit
	local function pass()
		while read < #w.unsynced do
			read = read + 1
			local m = w.unsynced[read]
			if actions[m[1]] then actions[m[1]]((table.unpack or unpack)(m)) end
		end
	end
	S.DestroyUnit = function(id, ...) pass(); u.gadget:UnitDestroyed(id); destroy(id, ...) end
	-- what is seen now: lines in the outlines, and ground plates
	function u.See()
		pass()
		lines = {}; state = {}; u.marks, u.flags = {}, {}
		u.gadget:DrawWorld()
		local plates = 0
		for _ in pairs(u.decals) do plates = plates + 1 end
		u.lines, u.touched = lines, state.touched
		check(#u.marks == 0 or (depth == 0 and state.texture == false and state.mask == false and state.culling == false and state.blending == true), "and after the marks")
		check(not shader and #u.flags == #u.marks / 4, "and no shader is left in use; a flag for every rod")
		check(#lines == 0 or (state.width == 1 and state.colour[4] == 1), "the state is put back")
		return #lines, plates
	end
	function u.Is(outlines, plates, msg)
		local n, p = u.See()
		check(n == outlines * 4 and p == plates, msg .. " (" .. n / 4 .. " outlines, " .. p .. " plates)")
	end
	function u.Plate() local _, d = next(u.decals); return d end
	function u.Begin(name, x, z, facing, noBuild)
		return w.G.GG.ObjectFactory[w.def[name].customParams.object]:Begin(name, x, 0, z, facing or 0, noBuild)
	end
	return u
end

-- One with a plate, from start to finish
local u = World()
local w = u.w
u.Is(0, 0, "nothing to begin with")
check(not u.touched, "and no drawing is done at all")
local home = u.Begin("cottage", 1000, 500)
u.Is(1, 0, "an outline as soon as it is placed")
local function Extent()
	local x1, x2, z1, z2 = 1e9, -1e9, 1e9, -1e9
	for _, l in ipairs(u.lines) do
		check(l.colour[1] == 1 and l.colour[3] == 1 and l.colour[4] == 0.8 and l.width == 2 and l.depth == true, "white, as a field's")
		for i, p in ipairs(l.points) do
			x1, x2, z1, z2 = math.min(x1, p[1]), math.max(x2, p[1]), math.min(z1, p[3]), math.max(z2, p[3])
			check(near(p[2], p[1] / 10 + 3), "it follows the ground")
			local q = l.points[i - 1]
			check(not q or (p[1] - q[1]) ^ 2 + (p[3] - q[3]) ^ 2 < 16.1 ^ 2, "in short steps")
		end
	end
	return x1, x2, z1, z2
end
local x1, x2, z1, z2 = Extent()
local rods = 0
for _, m in ipairs(u.marks) do
	check(math.abs(m[1] - 1000) == 48 and math.abs(m[3] - 500) == 32 and near(m[2], m[1] / 10), "a mark stands on the ground at a corner")
	if m.corners == #Marks.rod / 8 then rods = rods + 1 else check(m.corners == #Marks.peg / 8, "the others are pegs") end
end
check(#u.marks == 4 and rods == 1, "a rod and three pegs mark it")
check(u.flags[1][1] == 952 and u.flags[1][3] == 532 and u.flags[1][2] == 95.2, "and its flag is on the rod")
check(x1 == 952 and x2 == 1048 and z1 == 468 and z2 == 532, "round its footprint")
u.away = true
u.Is(0, 0, "not drawn out of sight"); u.away = nil
check(#u.marks == 0, "nor are the marks")
check(not w.units[home.unitID].noPlate, "the engine's plate is left alone")

home:ReceiveResource("bricks", 1)
u.Is(1, 1, "the plate comes with the first delivery")
check(#u.marks == 0, "and the marks go")
local d = u.Plate()
check(d.texture == "res_cottage_plate.png" and d.alpha == 1 and near(d.rot, 0), "its own, solid")
check(d.quad[1] == 936 and d.quad[2] == 448 and d.quad[5] == 1064 and d.quad[6] == 544, "where the engine would put it")
check(near(d.quad[9], 6.4 + 25), "and as deep")
check(w.units[home.unitID].noPlate, "in place of the engine's")
home:ReceiveResource("bricks", 1)
u.See()
check(u.Plate() == d, "the next one changes nothing")
home:ReceiveResource("bricks", 2)
u.Is(1, 1, "nor the last")
home:BuildStep(1)
u.Is(0, 1, "the outline goes when work begins")
local sent = #w.unsynced
home:BuildStep(1)
for i = sent + 1, #w.unsynced do check(w.unsynced[i][1] ~= "SiteStage", "nothing is sent for every step") end
for _ = 1, 3 do home:BuildStep(1) end
check(home.finished and not w.units[home.unitID].noPlate, "when it is finished the engine has it back")
u.Is(0, 0, "and we draw nothing")
check(not u.touched, "nor do anything")

-- One without a plate
local shop = u.Begin("bakehouse", 2000, 2000)
shop:ReceiveResource("bricks", 4); shop:BuildStep(1)
u.Is(1, 0, "with no plate the outline stays while it is built")
for _ = 1, 4 do shop:BuildStep(1) end
u.Is(0, 0, "until it is finished")

-- Placed finished, and what has a look of its own
u.Begin("cottage", 3000, 500, 0, true); u.Begin("bakehouse", 3000, 1000, 0, true)
u.Begin("laithe_house", 3800, 3800, 0, true) -- (a gate has to have a farm)
local gate = u.Begin("field_gate", 4000, 4000)
check(gate and u.Begin("field_post", 4320, 4000), "a gate and a post")
gate:ReceiveResource("timber", 1)
u.Is(0, 0, "none for what is placed finished, nor for fields")
check(not w.units[gate.unitID].noPlate, "nor is anything done to them")

-- Turned, and lost
for facing = 0, 3 do
	local turned = u.Begin("cottage", 1003, 1501, facing) -- (not on the grid)
	turned:ReceiveResource("bricks", 1)
	u.Is(1, 1, "one at facing " .. facing)
	x1, x2, z1, z2 = Extent()
	local hx, hz = 48, 32
	if facing % 2 == 1 then hx, hz = hz, hx end
	check(x1 == 1003 - hx and x2 == 1003 + hx and z1 == 1501 - hz and z2 == 1501 + hz, "the outline turns with it")
	d = u.Plate()
	check(near(d.rot, -facing * math.pi / 2) and d.quad[1] == 936 and d.quad[2] == 1448, "and the plate, its middle on the engine's grid")
	w.G.Spring.DestroyUnit(turned.unitID)
	u.Is(0, 0, "all of it goes with the site")
end

-- A save and a load, with a site at each stage and a finished building
local placed, delivered, building = u.Begin("cottage", 1000, 3000), u.Begin("cottage", 1500, 3000), u.Begin("cottage", 2000, 3000)
delivered:ReceiveResource("bricks", 1)
building:ReceiveResource("bricks", 4); building:BuildStep(1)
u.Is(2, 2, "three sites")
local text = w.G.GG.SaveLoad.Capture()
check(w.G.GG.SaveLoad.Restore(text), "it loads")
u.Is(2, 2, "and they look the same")
check(#u.marks == 4, "one of them marked")
local State = w.G.GG.State
check(not w.units[State.UnitOf(placed.oid)].noPlate and w.units[State.UnitOf(delivered.oid)].noPlate and w.units[State.UnitOf(building.oid)].noPlate, "with the engine's plates away")
w.G.GG.SaveLoad.Resend()
u.Is(2, 2, "told again, nothing changes")
building = State.Get(building.oid)
for _ = 1, 4 do building:BuildStep(1) end
u.Is(2, 1, "the loaded one can be finished")
u.gadget:Shutdown()
check(next(u.decals) == nil and u.deleted == 3, "it tidies up")

-- The shapes
check(io.open("UnitTextures/site_marks.png", "rb"), "their picture exists")
for name, m in pairs(Marks) do
	check(#m > 0 and #m % 24 == 0, name .. " is whole triangles")
	for i = 1, #m, 8 do
		check(math.abs(m[i + 3] ^ 2 + m[i + 4] ^ 2 + m[i + 5] ^ 2 - 1) < 0.05, name .. ": a normal is of length 1")
		check(m[i + 6] >= 0 and m[i + 6] <= 1 and m[i + 7] >= 0 and m[i + 7] <= 1, name .. ": on the picture")
	end
	for i = 1, #m, 24 do -- each triangle faces the way its normal does, or it would not be seen
		local ux, uy, uz = m[i + 8] - m[i], m[i + 9] - m[i + 1], m[i + 10] - m[i + 2]
		local vx, vy, vz = m[i + 16] - m[i], m[i + 17] - m[i + 1], m[i + 18] - m[i + 2]
		check((uy * vz - uz * vy) * m[i + 3] + (uz * vx - ux * vz) * m[i + 4] + (ux * vy - uy * vx) * m[i + 5] > 0, name .. ": a triangle is inside out")
	end
end

-- The flag: flat along x for its shader, which has the same sizes written in it
local v = World({ shaders = true })
local moves = v.shaders[2].vertex
local pole, length = tonumber(moves:match("POLE = ([%d.]+)")), tonumber(moves:match("LENGTH = ([%d.]+)"))
local x1, x2 = 1e9, -1e9
for i = 1, #Marks.flag, 8 do x1, x2 = math.min(x1, Marks.flag[i]), math.max(x2, Marks.flag[i]) end
check(near(x1, pole) and near(x2, pole + length), "the shader knows where the cloth begins and ends")
check(#v.shaders == 2 and v.echoes == 0 and not v.shaders[1].vertex:find("Move"), "the rod's shader has nothing of the flag's")

-- In the wind
v.See()
check(not v.asked, "with no sites nobody asks about the wind")
v.Begin("cottage", 1000, 500)
v.Begin("cottage", 1500, 500)
local function Flags() v.See(); table.sort(v.flags, function(a, b) return a[1] < b[1] end); return v.flags[1], v.flags[2] end
local a, b = Flags()
check(v.marks[1].shader == 1 and not v.marks[1].phase and a.shader == 2, "the flag has a shader of its own")
check(a.sun and a.ambient and a.diffuse, "and the same light")
check(near(a.breeze, 0.5) and near(a.turned, 0), "it starts as the wind is")
check(math.abs(a.phase - b.phase) > 0.1, "two do not keep step")
local before = a.phase
check(Flags().phase == before, "paused, it stops")
v.offset = 0.5
local half = Flags().phase - before
v.frame, v.offset = 1001, 0
local whole = Flags().phase - before
check(half > 0 and math.abs(whole - 2 * half) < 1e-6, "it moves smoothly between frames")
v.offset = -0.3
check(near(Flags().phase - before, whole), "and never back"); v.offset = 0
v.wind = { 40, 0, -1 } -- north, a quarter turn, and strong
v.frame = 1002
a = Flags()
check(a.turned > 0 and a.turned < 3 and a.breeze > 0.5 and a.breeze < 0.52 and a.phase - before < 2.2 * whole, "a change of wind does not make it jump")
for _ = 1, 600 do v.frame = v.frame + 1; a = Flags(); check(a.phase >= 0 and a.phase < 20 * math.pi + 1e-6, "the phase stays small") end
check(near(a.turned, 90) and near(a.breeze, 1), "in time it flies downwind, and no more than its fill")
before = a.phase; v.frame = v.frame + 1
check((Flags().phase - before) % (20 * math.pi) > 1.5 * whole, "and faster")
v.wind = { 0, 1, -0.1 } -- by the short way, from north to east and past it
v.frame = v.frame + 1; a = Flags()
check(a.turned < 90 and a.turned > 85, "it turns back")
v.wind = { 10, 0.1, 1 }; v.frame = v.frame + 3000
check(near(Flags().turned % 360, math.deg(math.atan(-1 / 0.1)) % 360), "after a long time unseen it starts afresh")
v.wind = { 0, 0, 0 }; v.frame = v.frame + 1
a = Flags(); check(a.turned == a.turned and a.breeze == a.breeze, "no wind at all does no harm")
v.frame = 5; Flags()
local asked = v.asked
v.away = true; v.See(); v.away = nil
check(v.asked == asked, "out of sight it costs nothing")
check(v.w.G.GG.SaveLoad.Restore(v.w.G.GG.SaveLoad.Capture()), "it loads")
v.See()
check(#v.flags == 2 and v.flags[1].shader == 2 and v.flags[1].phase, "and they fly after a load")
v.w.G.GG.State.ForEach(function(o) if o.costs and not o.finished then o:ReceiveResource("bricks", 1) end end)
asked = v.asked; v.See()
check(#v.flags == 0 and v.asked == asked, "with the first deliveries they go")
v.gadget:Shutdown()
check(v.shaders[1] == false and v.shaders[2] == false, "the shaders are deleted")

-- Without the flag's shader
v = World({ shaders = "still" })
check(v.echoes == 1 and v.said:find("does not move") and v.said:find("a log"), "it says why")
v.Begin("cottage", 1000, 500); v.See()
check(#v.flags == 1 and v.flags[1].shader and not v.flags[1].phase and v.flags[1].sun, "it is still, but lit")

-- Without ground decals, or the picture
for _, opts in ipairs({ { noDecals = true }, { noTexture = true } }) do
	local v = World(opts)
	local site = v.Begin("cottage", 1000, 500)
	site:ReceiveResource("bricks", 4); site:BuildStep(1)
	v.Is(1, 0, "the outline does instead of a plate that can't be had")
	check((v.echoes > 0) == (opts.noTexture or false), "and it says if the picture is missing")
end

-- With real folk: placed with the yard, delivered to and built
v = World()
v.w.Start()
local yard
v.w.G.GG.State.ForEach(function(o) if o.type == "yard" then yard = o end end)
local site = v.Begin("cottage", 1400, 1000)
site:SetYard(yard.oid); yard:AddSite(site.oid)
v.Is(1, 0, "placed")
v.w.StepUntil(function() return site.costs.bricks < 4 end, 5000, "a delivery")
v.Is(site.buildLeft == site.buildTime and 1 or 0, 1, "delivered")
v.w.StepUntil(function() return site.finished end, 9000, "the building")
v.Is(0, 0, "finished")

print(failed == 0 and "gfx_sites: ok" or failed .. " failed")
os.exit(failed == 0 and 0 or 1)
