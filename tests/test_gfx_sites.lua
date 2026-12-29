-- texlua tests/test_gfx_sites.lua
-- Building sites: the outline and the ground plate. Real sites in the stub engine, and what they send
-- passed on to the real gfx_sites.lua, with stand-ins for gl and the decals.
local failed = 0
local function check(cond, msg) if not cond then failed = failed + 1; print("FAIL " .. msg) end end
local function near(a, b) return math.abs(a - b) < 0.01 end
local H = dofile("tests/harness.lua")

local function World(opts)
	opts = opts or {}
	local u = { decals = {}, echoes = 0 }
	local w = H.New({ capacity = 10 })
	u.w = w
	-- the cottage has a ground plate, and nothing else does
	w.def.cottage.customParams.groundplate = "res_cottage_plate.png"
	w.def.cottage.buildingDecalSizeX, w.def.cottage.buildingDecalSizeY = 8, 6
	local actions, read, nextID = {}, 0, 0
	local strip, lines, state = nil, {}, {}
	local lists, at, depth = {}, nil, 0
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
			CallList = function(id) assert(at and state.texture == "unittextures/site_marks.png"); u.marks[#u.marks + 1] = { at[1], at[2], at[3], corners = lists[id] } end,
			PushMatrix = function() depth = depth + 1 end, PopMatrix = function() depth = depth - 1; at = nil end,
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
			Echo = function() u.echoes = u.echoes + 1 end,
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
		lines = {}; state = {}; u.marks = {}
		u.gadget:DrawWorld()
		local plates = 0
		for _ in pairs(u.decals) do plates = plates + 1 end
		u.lines, u.touched = lines, state.touched
		check(#u.marks == 0 or (depth == 0 and state.texture == false and state.mask == false and state.culling == false and state.blending == true), "and after the marks")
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
local Marks = dofile("LuaRules/Configs/site_marks.lua")
local rods = 0
for _, m in ipairs(u.marks) do
	check(math.abs(m[1] - 1000) == 48 and math.abs(m[3] - 500) == 24 and near(m[2], m[1] / 10), "a mark stands on the ground at a corner")
	if m.corners == #Marks.rod / 8 then rods = rods + 1 else check(m.corners == #Marks.peg / 8, "the others are pegs") end
end
check(#u.marks == 4 and rods == 1, "a rod and three pegs mark it")
check(x1 == 952 and x2 == 1048 and z1 == 476 and z2 == 524, "round its footprint")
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
	local hx, hz = 48, 24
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
check(next(u.decals) == nil and u.deleted == 2, "it tidies up")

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

-- Without ground decals, or the picture
for _, opts in ipairs({ { noDecals = true }, { noTexture = true } }) do
	local v = World(opts)
	local site = v.Begin("cottage", 1000, 500)
	site:ReceiveResource("bricks", 4); site:BuildStep(1)
	v.Is(1, 0, "the outline does instead of a plate that can't be had")
	check((v.echoes > 0) == (opts.noTexture or false), "and it says if the picture is missing")
end

-- With real folk: placed with the yard, delivered to and built
local v = World()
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
