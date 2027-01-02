-- texlua tests/test_gfx_fields.lua
-- The furrow decals: runs a field in the stub engine and passes what it sends to unsynced
-- on to the real gfx_fields.lua, with a stand-in for the engine's ground decals.
local H = dofile("tests/harness.lua")
local F = dofile("LuaRules/Includes/fieldshape.lua")
local failed = 0
local function check(cond, msg) if not cond then failed = failed + 1; print("FAIL " .. msg) end end

-- opts.noDecals: ground decals turned off
local function Unsynced(world, opts)
	opts = opts or {}
	local u = { decals = {}, actions = {}, read = 0, echoes = 0 }
	local nextID = 0
	local function get(id) return assert(u.decals[id], "no such decal") end
	local S = {
		CreateGroundDecal = function()
			if opts.noDecals then return nil end
			nextID = nextID + 1
			u.decals[nextID] = {}
			return nextID
		end,
		-- (as Recoil's can: one that was showing goes on being shown)
		DestroyGroundDecal = function(id) if (get(id).alpha or 0) == 0 then u.decals[id] = nil end end,
		GetAllGroundDecals = function() local ids = {}; for id in pairs(u.decals) do ids[#ids + 1] = id end; return ids end,
		GetGroundDecalTexture = function(id) return get(id).texture end,
		SetGroundDecalTexture = function(id, name, main)
			if not main then
				assert(name == "%FB_NORM%" or name:find("^normdecal_%d+$"))
				get(id).normal = name
				return true
			end
			if name == "maindecal_17" and opts.noStubble then return false end -- (the game has not been started again since there was one)
			get(id).texture = name
			get(id).id = id
			return name:find("^maindecal_[1234]$") ~= nil or name == "maindecal_17"
		end,
		SetGroundDecalRotation = function(id, turn) get(id).turn = turn end,
		SetGroundDecalNormal = function(id, x, y, z) get(id).up = x == 0 and y == 1 and z == 0 end,
		SetGroundDecalQuadPosAndHeight = function(id, ...) local d = get(id); d.quad = { ... }; d.height = d.quad[9]
			-- its vertex shader turns the corners about the middle of them: GroundDecalsVertProg.glsl
			local p = d.quad
			local mx, mz, ca, sa = (p[1] + p[3] + p[5] + p[7]) / 4, (p[2] + p[4] + p[6] + p[8]) / 4, math.cos(d.turn or 0), math.sin(d.turn or 0)
			for i = 1, 7, 2 do local x, z = p[i] - mx, p[i + 1] - mz; p[i], p[i + 1] = mx + ca * x - sa * z, mz + sa * x + ca * z end
			if d.texture == "maindecal_1" or d.texture == "maindecal_17" then
				-- the normal map lies along the row, and its green is up in the picture
				local long, up = (p[3] + p[5] - p[1] - p[7]) * ca + (p[4] + p[6] - p[2] - p[8]) * sa, (p[1] + p[3] - p[5] - p[7]) * sa - (p[2] + p[4] - p[6] - p[8]) * ca
				assert(long > 0 and up > 0 and math.abs((p[3] + p[5] - p[1] - p[7]) * sa - (p[4] + p[6] - p[2] - p[8]) * ca) < 0.01, "the light would be wrong")
				-- the row itself, without the elmo on each side that lies over its neighbours
				d.wide = { (table.unpack or unpack)(p) }
				for i = 0, 1 do for _, k in ipairs({ { 1, 7 }, { 3, 5 } }) do
					local a, b = d.wide[k[1] + i], d.wide[k[2] + i]; p[k[1] + i], p[k[2] + i] = a + (b - a) / 18, b - (b - a) / 18
				end end
			else
				assert(d.normal == "%FB_NORM%" and (d.turn or 0) == 0)
			end
			local q = d.quad -- (the engine divides by the lengths of the sides)
			for i = 1, 7, 2 do assert((q[i] - q[(i + 1) % 8 + 1]) ^ 2 + (q[i + 1] - q[(i + 2) % 8 + 1]) ^ 2 > 1e-8, "a decal with a side of no length would not be drawn") end
		end,
		SetGroundDecalTextureParams = function(id, wrap, travelled) local d = get(id); d.wrap, d.travelled = wrap, travelled end,
		SetGroundDecalTint = function(id, r, g, b, a) get(id).tint = { r, g, b, a } end,
		SetGroundDecalAlpha = function(id, a, falloff) local d = get(id); d.alpha = a; assert(falloff == 0) end,
		GetConfigInt = function() return 0 end, HaveAdvShading = function() return true, true end, GetTimer = function() return 0 end, DiffTimers = function() return 0 end,
		GetGroundHeight = function(...) return world.G.Spring.GetGroundHeight(...) end,
		Echo = function(text) if text:find("ground decals", 1, true) then u.echoes = u.echoes + 1 end end,
	}
	local env = setmetatable({
		gadget = {}, Spring = S, gl = opts.gl or false, GL = { ARRAY_BUFFER = 1, ELEMENT_ARRAY_BUFFER = 2, TRIANGLES = 3, LEQUAL = 4 }, UnitDefs = { { canMove = true }, { canMove = false } },
		gadgetHandler = {
			IsSyncedCode = function() return false end,
			AddSyncAction = function(_, name, fn) u.actions[name] = fn end,
			RemoveSyncAction = function(_, name) u.actions[name] = nil end,
		},
	}, { __index = _G })
	env.VFS = { ZIP = 1, LoadFile = function(file) local f = assert(io.open(file)); local text = f:read('*a'); f:close(); return text end, Include = function(file)
		if setfenv then return setfenv(assert(loadfile(file)), env)() end
		return assert(loadfile(file, "t", env))()
	end }
	local path = "LuaRules/Gadgets/gfx_fields.lua"
	local chunk
	if setfenv then chunk = setfenv(assert(loadfile(path)), env) else chunk = assert(loadfile(path, "t", env)) end
	chunk()
	env.gadget:Initialize()
	u.gadget, u.env = env.gadget, env
	function u.Sync() -- passes on everything sent since last time
		while u.read < #world.unsynced do
			u.read = u.read + 1
			local m = world.unsynced[u.read]
			if u.actions[m[1]] then u.actions[m[1]]((table.unpack or unpack)(m)) end
		end
	end
	function u.Visible(scrub, texture) -- the furrows, or the band under them
		texture = texture or scrub and "maindecal_2" or nil
		local list = {}
		for _, d in pairs(u.decals) do
			if d.alpha and d.alpha > 0 and (d.texture == texture or not texture and (d.texture == "maindecal_1" or d.texture == "maindecal_17")) then list[#list + 1] = d end
		end
		return list
	end
	return u
end

-- No decal goes over the end of its picture, or into the 4 elmos to spare at each end of it: that tears a line across it
local function Fits(d)
	local q = d.quad
	local long = math.sqrt((q[3] + q[5] - q[1] - q[7]) ^ 2 + (q[4] + q[6] - q[2] - q[8]) ^ 2) / 2
	return d.travelled >= 4 and d.travelled + long <= 388.01
end

local function QuadArea(q)
	return F.Area({ { x = q[1], z = q[2] }, { x = q[3], z = q[4] }, { x = q[5], z = q[6] }, { x = q[7], z = q[8] } })
end
local function Covered(u, green)
	local sum = 0
	for _, d in ipairs(u.Visible()) do
		if not green or green(d.tint, d.texture) then sum = sum + QuadArea(d.quad) end
	end
	return sum
end

local function Field(w, points, workers)
	local gate
	for i, p in ipairs(points) do
		local class = i == 1 and "postfield" or "fieldpost"
		local obj = w.G.GG.ObjectFactory[class]:Begin(i == 1 and "field_gate" or "field_post", p[1], 0, p[2], 0, true)
		gate = gate or obj
	end
	for _ = 1, workers do gate:AssignWorker(w.G.GG.State.classes.worker:Begin(points[1][1] + 20, 0, points[1][2] + 20)) end
	return gate
end

-- How many decals it takes to draw these strips: slanting ends are cut off
local function Pieces(list)
	local count = 0
	for _, f in ipairs(list) do
		local q = f.strip or f
		local ux, uz = q[3] + q[5] - q[1] - q[7], q[4] + q[6] - q[2] - q[8]
		local length = math.sqrt(ux * ux + uz * uz)
		local function Lean(i, j) return ((q[i] - q[j]) * ux + (q[i + 1] - q[j + 1]) * uz) / length end
		local a, b = math.abs(Lean(1, 7)), math.abs(Lean(3, 5))
		local square = length / 2 - (a > 1 and a / 2 + 2 or 0) - (b > 1 and b / 2 + 2 or 0)
		if length / 2 - a / 2 - b / 2 - (a > 1 and 2 or 0) - (b > 1 and 2 or 0) >= 8 then
			count = count + math.max(math.ceil(square / 320 - 1e-6), 1) + (a > 1 and 1 or 0) + (b > 1 and 1 or 0)
		else
			count = count + 1
		end
	end
	return count
end

local w = H.New({ capacity = 1 })
w.Start()
local u = Unsynced(w)
local function run(pred, limit)
	for _ = 1, limit or 40000 do
		if pred() then return end
		w.Step(1); u.Sync()
	end
	error("timed out at frame " .. w.frame)
end

local gate = Field(w, { { 1200, 1200 }, { 1520, 1200 }, { 1600, 1400 }, { 1520, 1520 }, { 1200, 1520 } }, 3)
w.Step(20); u.Sync()
local area = F.Area(gate.outline)
check(gate.formed and gate.state == 0, "a fallow field")
check(#u.Visible() == Pieces(gate.furrows) and Pieces(gate.furrows) > #gate.furrows, "only as many decals as it takes, when it is all one colour")
for _, scrub in ipairs({ true, false }) do
	for _, d in ipairs(u.Visible(scrub)) do
		local q = d.quad
		local ux, uz = q[3] + q[5] - q[1] - q[7], q[4] + q[6] - q[2] - q[8]
		local length = math.sqrt(ux * ux + uz * uz)
		local lean = math.max(math.abs((q[1] - q[7]) * ux + (q[2] - q[8]) * uz), math.abs((q[3] - q[5]) * ux + (q[4] - q[6]) * uz)) / length
		check(lean < 1.1 or length / 2 < 40, "a long decal with a slanting end would look smeared: " .. lean .. " in " .. length / 2)
	end
end
check(math.abs(Covered(u) / area - 1) < 0.06, "they cover the field: " .. Covered(u) / area)
for _, d in ipairs(u.Visible()) do
	check(d.up and d.wrap == 392 and Fits(d) and d.tint[4] == 0.5 and d.height > 0 and d.height < 40, "set up properly")
	local q = d.quad
	local cross = (q[5] - q[1]) * (q[8] - q[4]) - (q[6] - q[2]) * (q[7] - q[3]) -- of the diagonals: an end piece may be a triangle
	check(cross > 0, "corners go round the way the engine needs (TL, TR, BR, BL)")
	for i = 1, 7, 2 do check(F.DistanceTo(gate.outline, q[i], q[i + 1]) < 0.2, "a corner sticks out of the field") end
end

-- each row lies an elmo over its neighbours, and nothing is seen through it (or where they lie over each other would be)
for _, d in ipairs(u.Visible()) do
	local a, b = d.wide, d.quad
	local out = math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2) -- (further at a slanting end, as it goes on along the slant)
	check(out > 0.5 and out < 3 and d.alpha == 1 and d.normal == "normdecal_17", "no wider than its picture, or not solid")
end
do
	local old = Unsynced(w, { noStubble = true }) -- (the engine was not started again since stubble.png came)
	old.Sync()
	check(#old.Visible() == #u.Visible() and old.Visible()[1].texture == "maindecal_1", "drawn as soil until then")
end

-- the band by the fence
check(#u.Visible(true) == Pieces(gate.verge) and #gate.verge == #gate.outline, "scrub along each edge")
local patch = u.Visible(nil, "maindecal_3")
check(#patch == 1 and math.abs(patch[1].wrap - math.sqrt((patch[1].quad[3] - patch[1].quad[1]) ^ 2 + (patch[1].quad[4] - patch[1].quad[2]) ^ 2)) < 0.1,
	"one patch in the gateway, with the whole picture once")
for _, d in ipairs(u.Visible()) do check(d.id < patch[1].id, "over the furrows") end
local lowest = math.huge
for _, d in ipairs(u.Visible()) do lowest = math.min(lowest, d.id) end
for _, d in ipairs(u.Visible(true)) do
	check(d.id < lowest, "made before any furrow, so drawn under them")
	check(d.up and d.wrap == 392 and Fits(d) and d.height < 40, "set up properly")
end

-- the soil follows the workers
gate.fallowTicks = 1000
run(function() return gate.state == 1 and gate.yield > gate:Capacity("wheat") / 2 end)
local function soil(_, texture) return texture == "maindecal_1" end
local sown = 0
for _, f in ipairs(gate.furrows) do sown = sown + f.done / f.length * QuadArea(f.strip) end
check(math.abs(Covered(u, soil) - sown) < 60, "ground sown is drawn as soil: " .. Covered(u, soil) .. " / " .. sown)
check(math.abs(Covered(u) / area - 1) < 0.06, "and the rest still as stubble")
for oid in pairs(gate.workers) do
	local worker = w.G.GG.State.Get(oid)
	local f = gate.furrows[worker.furrow or 0]
	if f and f.done > 20 and f.done < f.length - 20 then
		local x, z = f.x1 + (f.x2 - f.x1) * f.done / f.length / 2, f.z1 + (f.z2 - f.z1) * f.done / f.length / 2
		local behind
		for _, d in ipairs(u.Visible()) do
			local q = d.quad
			if F.Contains({ { x = q[1], z = q[2] }, { x = q[3], z = q[4] }, { x = q[5], z = q[6] }, { x = q[7], z = q[8] } }, x, z) then behind = d end
		end
		check(behind and soil(behind.tint, behind.texture), "it is the ground behind the worker that is sown, not in front")
	end
end

run(function() return gate.state == 2 and gate.growth >= 60 end)
check(#u.Visible() == Pieces(gate.furrows), "a growing field is all one colour again")
for _, d in ipairs(u.Visible()) do check(d.tint[2] > d.tint[1] and d.tint[2] > d.tint[3], "green") end
run(function() return gate.state == 3 end)
local function ripe(t, texture) return t[1] > 0.9 and texture == "maindecal_1" end
u.Sync()
check(Covered(u, ripe) / area > 0.9, "ripe")
run(function() return gate.state == 0 end)
w.Step(1); u.Sync()
check(Covered(u, ripe) == 0 and #u.Visible() == Pieces(gate.furrows), "all stubble after the harvest")

-- loaded games, lost posts, lost fields
local count = 0
for _ in pairs(u.decals) do count = count + 1 end
check(count == 2 * Pieces(gate.furrows) + Pieces(gate.verge) + 1, "no decals left behind by redrawing")
check(w.Command("roundtrip"):find("round trip ok"), "loads")
w.Step(10); u.Sync()
gate = w.G.GG.State.Get(gate.oid)
check(#u.Visible() == Pieces(gate.furrows), "drawn again after a load")
local posts = { gate.posts[2], gate.posts[3], gate.posts[4] }
for i, oid in ipairs(posts) do
	w.G.Spring.DestroyUnit(w.G.GG.State.UnitOf(oid))
	w.Step(10); u.Sync()
	check(#u.Visible() == (gate.formed and Pieces(gate.furrows) or 0), "as it is now, with nothing left of its old shape, " .. i)
end
local other = Field(w, { { 2200, 1200 }, { 2520, 1200 }, { 2200, 1520 } }, 0)
w.Step(10); u.Sync()
check(#u.Visible() == Pieces(other.furrows) and #other.furrows > 0, "another field")
w.G.Spring.DestroyUnit(other.unitID); u.Sync()
check(#u.Visible() == 0 and #u.Visible(true) == 0 and #u.Visible(nil, "maindecal_3") == 0, "gone with its gate")

-- hills: the box reaches the ground all the way along
w = H.New(); w.Start()
w.G.Spring.GetGroundHeight = function(x, z) return 60 + 50 * math.sin(x / 90) end
u = Unsynced(w)
Field(w, { { 1200, 1200 }, { 1840, 1200 }, { 1840, 1520 }, { 1200, 1520 } }, 0)
w.Step(10); u.Sync()
for _, d in ipairs(u.Visible()) do
	local q = d.quad
	local mid = w.G.Spring.GetGroundHeight((q[1] + q[3] + q[5] + q[7]) / 4)
	for s = 0, 40 do
		local x = q[1] + (q[3] - q[1]) * s / 40
		check(math.abs(w.G.Spring.GetGroundHeight(x) - mid) <= d.height, "a decal misses the ground")
	end
end
u.gadget:Shutdown()
check(next(u.decals) == nil and next(u.actions) == nil, "nothing left after a reload")

-- rows too long for one decal: cut, with no gap, and the picture goes on from one to the next
w = H.New(); w.Start()
u = Unsynced(w)
local wide = Field(w, { { 1000, 1200 }, { 1900, 1200 }, { 1900, 1420 }, { 1000, 1420 } }, 0)
w.Step(10); u.Sync()
check(wide.formed and #u.Visible() > #wide.furrows, "rows cut: " .. #u.Visible() .. " for " .. #wide.furrows)
check(math.abs(Covered(u) / F.Area(wide.outline) - 1) < 0.07, "no gaps: " .. Covered(u) / F.Area(wide.outline))
local function Long(q) return math.sqrt((q[3] + q[5] - q[1] - q[7]) ^ 2 + (q[4] + q[6] - q[2] - q[8]) ^ 2) / 2 end
for _, scrub in ipairs({ true, false }) do
	local joins = 0
	for _, d in ipairs(u.Visible(scrub)) do
		check(Fits(d), "a decal over the end of its picture: from " .. d.travelled)
		for _, e in ipairs(u.Visible(scrub)) do
			local p, q = d.quad, e.quad
			if d ~= e and Long(p) > 200 and Long(q) > 200 and math.abs(p[3] - q[1]) + math.abs(p[4] - q[2]) + math.abs(p[5] - q[7]) + math.abs(p[6] - q[8]) < 1e-6 then
				joins = joins + 1
				local off = (d.travelled + Long(p) - e.travelled) % 64
				check(math.min(off, 64 - off) < 0.01, "the picture jumps at a join: " .. off)
			end
		end
	end
	check(joins > 0, "joins")
end

-- a steep bank in the middle: the edge of the ploughing is softened
w = H.New(); w.Start()
w.G.Spring.GetGroundNormal = function(x, z) return 0, (math.abs(x - 1500) < 50 and math.abs(z - 1360) < 40) and 0.5 or 1, 0 end
u = Unsynced(w)
local bank = Field(w, { { 1200, 1200 }, { 1840, 1200 }, { 1840, 1520 }, { 1200, 1520 } }, 0)
w.Step(10); u.Sync()
local patches = u.Visible(nil, "maindecal_4")
check(#patches == #bank.ragged and #patches > 8 and #patches < 40, #patches .. " patches")
for _, d in ipairs(patches) do
	local x, z = (d.quad[1] + d.quad[5]) / 2, (d.quad[2] + d.quad[6]) / 2
	check(math.abs(x - 1500) < 75 and math.abs(z - 1360) < 65 and (math.abs(x - 1500) > 25 or math.abs(z - 1360) > 20), "round the edge of the bank")
end
for _, d in ipairs(u.Visible()) do for _, p in ipairs(patches) do check(d.id < p.id, "over the furrows") end end
w.G.Spring.DestroyUnit(bank.unitID); u.Sync()
for _, texture in ipairs({ "maindecal_1", "maindecal_2", "maindecal_3", "maindecal_4" }) do
	check(#u.Visible(nil, texture) == 0, "all gone with the field: " .. texture)
end
-- the engine brings back a drawing that was there when it saved: nobody's now
u.decals[9999] = { alpha = 1, texture = "maindecal_1" }
u.decals[9998] = { alpha = 1, texture = "maindecal_5" }
w.callAll("RecvLuaMsg", "indresync", 0); u.Sync()
check(u.decals[9999].alpha == 0 and u.decals[9998].alpha == 1, "ours is hidden, and not the yard's")

-- standing corn: the same field, with graphics that can draw it
local function Graphics()
	local g = { vbos = {}, draws = {}, uniforms = {}, live = 0 }
	-- as the engine has them: what the shaders declare, and how it may be set
	local size = { float = 1, vec2 = 2, vec3 = 3, vec4 = 4 }
	local declared, at = {}, {}
	g.gl = setmetatable({
		LuaShader = false, GetWaterRendering = function() return 0.1, 0.1, 0.1 end,
		CreateShader = function(source)
			assert(source.vertex:find("timeInfo", 1, true) and source.fragment:find("sunDir", 1, true) and not source.vertex:find("//__", 1, true), "the engine's definitions are in them")
			for _, text in ipairs({ source.vertex, source.fragment }) do
				for kind, name, array in text:gmatch("\nuniform (%w+) (%w+)%[?(%d*)%]?;") do
					at[#at + 1] = name; declared[name] = { loc = #at, size = size[kind], array = tonumber(array) }
				end
			end
			for name in pairs(source.uniformInt) do assert(declared[name], "no " .. name .. " in the shaders") end
			g.live = g.live + 1
			return 1, 1
		end,
		DeleteShader = function() g.live = g.live - 1 end, GetShaderLog = function() return "" end,
		GetActiveUniforms = function() local t = {}; for name, d in pairs(declared) do t[#t + 1] = { name = name .. (d.array and "[0]" or "") } end; return t end,
		GetUniformLocation = function(_, name) return declared[name] and declared[name].loc end,
		UseShader = function(shader) g.active = shader ~= 0 end,
		Uniform = function(loc, ...) local d = declared[at[loc]]; assert(g.active and not d.array and select("#", ...) == d.size, "set wrongly: " .. at[loc]); g.uniforms[at[loc]] = { ... } end,
		UniformArray = function(loc, kind, t) local d = declared[at[loc]]; assert(g.active and kind == 2 and d.size == 1 and #t <= d.array, "the engine sends arrays of single floats"); local c = {}; for i, v in ipairs(t) do c[i] = v end; g.uniforms[at[loc]] = c end,
		GetVBO = function()
			g.live = g.live + 1
			return { Define = function(v, n, layout) v.size, v.layout = n, layout end, Delete = function() g.live = g.live - 1 end,
				Upload = function(v, data, attribute, first, from, to)
					if first then assert(v.data and not attribute and (from - 1) / 8 == first and to / 8 <= v.size and to > from, "a part of it"); for i = from, to do v.data[i] = data[i] end; return end
					local per = 0; if type(v.layout) == "table" then for _, a in ipairs(v.layout) do per = per + a.size end else per = 1 end
					assert(#data == per * v.size, "the data does not fit: " .. #data .. " for " .. v.size .. " of " .. per); v.data = {}; for i, x in ipairs(data) do v.data[i] = x end end }
		end,
		GetVAO = function()
			g.live = g.live + 1
			return { AttachVertexBuffer = function(a, v) a.v = v end, AttachInstanceBuffer = function(a, v) a.i = v end, AttachIndexBuffer = function(a, v) a.e = v end, Delete = function() g.live = g.live - 1 end,
				DrawElements = function(a, mode, count, first, instances) assert(mode == 3 and first + count <= a.e.size and instances == a.i.size and a.i.data, "drawn wrongly")
					g.draws[#g.draws + 1] = { count = count, data = a.i.data, n = instances, crop = g.uniforms.crop, looks = g.uniforms.looks, folk = g.uniforms.folk } end }
		end,
	}, { __index = function() return function() end end })
	return g
end
w = H.New(); w.Start()
local g = Graphics()
u = Unsynced(w, { gl = g.gl })
local S, seconds, camera = u.env.Spring, 0, 600
S.GetGameSeconds = function() return seconds end
S.GetCameraPosition = function() return 1500, camera, 1400 end
S.IsSphereInView = function() return true end
S.HaveShadows = function() return true end
S.GetUnitsInRectangle = function() return { 7, 8 } end
S.GetUnitDefID = function(id) return id == 7 and 1 or 2 end
S.GetUnitViewPosition = function() return 1300, 0, 1300 end
local corn = Field(w, { { 1200, 1200 }, { 1620, 1200 }, { 1700, 1400 }, { 1520, 1520 }, { 1200, 1520 } }, 3)
w.Step(20); u.Sync()
local function Look() g.draws = {}; seconds = seconds + 1; u.gadget:DrawWorldPreUnit(); return g.draws[1], g.draws[2] end
-- how much of the field is covered, and how much of that has been worked
local function Patches(d)
	local all, worked = 0, 0
	for i = 0, d.n - 1 do
		local p = {}; for k = 1, 8 do p[k] = d.data[i * 8 + k] end
		check(math.abs(p[3] ^ 2 + p[4] ^ 2 - 1) < 1e-4 and p[6] > 0 and p[6] <= 24.1, "a patch has a direction and a length")
		check(F.DistanceTo(corn.outline, p[1], p[2]) < 0.2 or F.Contains(corn.outline, p[1], p[2]), "it stands in the field")
		local part = math.max(math.min(p[8], 0.5) - math.max(p[7], -0.5), 0)
		all = all + math.abs(p[5]) * p[6]; worked = worked + math.abs(p[5]) * p[6] * part
	end
	return all, worked
end
local first, second = Look()
local acre = F.Area(corn.outline)
local all, worked = Patches(first)
check(math.abs(all / acre - 1) < 0.08, "it covers the field: " .. all / acre)
check(worked == 0 and first.looks[1] == 1 and first.looks[2] == 1 and not second, "stubble all over while it is fallow")
check(first.folk[1] == 1300 and first.folk[2] == 1300 and first.folk[3] > 0 and first.folk[6] == 0, "folk part it, and buildings do not")
local function Until(pred) for _ = 1, 40000 do if pred() then return end; w.Step(1); u.Sync() end; error("timed out") end
local function Done() local d, n = 0, 0; for _, f in ipairs(corn.furrows) do d = d + f.done / f.length * QuadArea(f.strip); n = n + QuadArea(f.strip) end; return d / n end
corn.fallowTicks = 1000
Until(function() return corn.state == 1 and Done() > 0.5 end)
first = Look(); all, worked = Patches(first)
check(first.looks[1] == 0 and first.looks[2] == 1 and math.abs(worked / all - Done()) < 0.05, "nothing stands where they have sown: " .. worked / all .. " of " .. Done())
Until(function() return corn.state == 2 and corn.growth >= 50 end)
for _ = 1, 8 do first, second = Look() end
check(second and first.looks[1] == 2 and first.looks[2] == 2 and math.abs(first.crop[3] - 0.5) < 0.06 and first.crop[2] == 11, "half grown wheat: " .. first.crop[3])
for _, d in ipairs(u.Visible()) do check(soil(d.tint, d.texture), "on bare soil") end
Until(function() return corn.state == 3 and Done() > 0.4 end)
for _ = 1, 8 do first = Look() end
all, worked = Patches(first)
check(first.looks[1] == 1 and first.looks[2] == 2 and first.crop[3] == 1 and math.abs(worked / all - Done()) < 0.05, "stubble behind the reapers, and ripe corn in front: " .. worked / all .. " of " .. Done())
-- the edge of it goes with the reapers, in every frame: stubble under their feet, and corn still standing a little way on
local function Cut(x, z) -- is this spot worked? nil if no patch is there
	for i = 0, first.n - 1 do
		local p = {}; for k = 1, 8 do p[k] = first.data[i * 8 + k] end
		local along, across = (x - p[1]) * p[3] + (z - p[2]) * p[4], (x - p[1]) * p[4] - (z - p[2]) * p[3]
		if math.abs(along) <= p[6] / 2 and math.abs(across) <= math.abs(p[5]) / 2 then return along / p[6] >= p[7] and along / p[6] < p[8] end
	end
end
S.GetUnitViewPosition = function(id) return w.G.Spring.GetUnitPosition(id) end
local looked, farthest = 0, 0
for _ = 1, 400 do
	if corn.state ~= 3 then break end
	w.Step(1); u.Sync(); g.draws = {}; u.gadget:DrawWorldPreUnit(); first = g.draws[1]
	for oid in pairs(corn.workers) do
		local worker = w.G.GG.State.Get(oid)
		local f = corn.furrows[worker.furrow or 0]
		if f and f.done > 20 and f.done < f.length - 40 then
			local x, _, z = w.G.Spring.GetUnitPosition(worker.unitID)
			local dx, dz = (f.x2 - f.x1) / f.length, (f.z2 - f.z1) / f.length
			local along = (x - f.x1) * dx + (z - f.z1) * dz
			if math.abs((x - f.x1) * dz - (z - f.z1) * dx) < 6 and along > f.done - 1 then
				looked = looked + 1
				farthest = math.max(farthest, along - f.done)
				check(Cut(x, z) ~= false, "a reaper stands in corn that is not cut")
				check(Cut(x + dx * 16, z + dz * 16) ~= true, "it is cut too far ahead of a reaper")
			end
		end
	end
end
check(looked > 50 and farthest > 3, "looked at reapers at work: " .. looked .. ", up to " .. farthest .. " past what the field had been told")
local near = first.count
camera = 9000; check(Look().count < near / 2, "thinner far away")
w.G.Spring.DestroyUnit(corn.unitID); u.Sync()
check(not Look() and g.live == 3, "gone with its gate: only the shapes are left")
u.gadget:Shutdown(); check(g.live == 0, "and nothing after a reload")

-- whatever goes wrong with it, the fields go on: in making it, and in drawing it
for _, fault in ipairs({ "CreateShader", "DrawElements", "no shader" }) do
	w = H.New(); w.Start()
	g = Graphics()
	if fault == "CreateShader" then g.gl.CreateShader = function() error("boom") end end
	if fault == "no shader" then g.gl.CreateShader = function() return nil end end
	u = Unsynced(w, { gl = g.gl })
	u.env.Spring.GetGameSeconds = function() error("boom") end
	local other = Field(w, { { 1200, 1200 }, { 1520, 1200 }, { 1520, 1520 }, { 1200, 1520 } }, 3)
	w.Step(20); u.Sync()
	u.gadget:DrawWorldPreUnit(); u.gadget:DrawWorldPreUnit()
	other.fallowTicks = 1000
	run = function(pred) for _ = 1, 40000 do if pred() then return end; w.Step(1); u.Sync() end; error("timed out") end
	run(function() return other.state == 2 and other.growth >= 60 end)
	for _, d in ipairs(u.Visible()) do check(d.tint[2] > d.tint[1], "the furrows show the crop instead: " .. fault) end
	u.gadget:Shutdown()
end

-- decals turned off: no errors, one message
w = H.New(); w.Start()
u = Unsynced(w, { noDecals = true })
Field(w, { { 1200, 1200 }, { 1840, 1200 }, { 1840, 1520 } }, 0)
w.Step(10); u.Sync()
check(u.echoes == 1, "says why there is nothing to see")

print(failed == 0 and "gfx_fields: ok" or (failed .. " failed"))
os.exit(failed == 0 and 0 or 1)
