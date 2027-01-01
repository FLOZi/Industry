-- texlua tests/test_roads_and_land.lua
-- What roads and fields, clay pits and coppices do to one another (FLOZi, 1 Jan 2027): fields, furrows and pit holes are kept off
-- roads; roads may cross coppice areas and clay pit zones, but not a field (or a dug hole). All against the stub engine: nothing
-- here counts as seen in the engine.
local H = dofile("tests/harness.lua")
local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function truthy(v, msg) if not v then error(msg or "expected truthy", 2) end end
local function Pt(...) local p, a = {}, { ... } for i = 1, #a, 2 do p[#p + 1] = { a[i], a[i + 1] } end return p end
local function Lines(w, text) local out = {} for _, l in ipairs(w.log) do if l:find(text, 1, true) then out[#out + 1] = l end end return out end

local function World(opts)
	opts = opts or {}
	opts.terrainCell, opts.mapSize = 16, opts.mapSize or 4096
	opts.capacity = opts.capacity or 1
	local w = H.New(opts)
	for _, def in pairs(w.def) do if def.name:find("^folk") then def.speed = 45 end end
	w.Roads = w.G.GG.Roads
	w.Start()
	w.M = w.G.GG.BuildingMask
	w.State = w.G.GG.State
	return w
end
local function spawn(w, name, x, z)
	return w.G.GG.ObjectFactory[name == "field_gate" and "postfield" or "fieldpost"]:Begin(name, x, 0, z, 0, true)
end
-- the road: a footpath along z 400 (squares z 24..25), x 400..800 (squares 25..49)
local function Road(w) return assert(w.Roads.Lay("footpath", Pt(400, 400, 800, 400))) end

-- FIELDS ------------------------------------------------------------------------------------------------------------
test("a field's third post is refused when the field would cover a road square: the reason names roads; the posts already up stay", function()
	local w = World()
	Road(w)
	local gate = spawn(w, "field_gate", 500, 300)
	truthy(gate, "a gate may stand anywhere: it covers nothing on its own")
	truthy(spawn(w, "field_post", 820, 300))
	local before = #Lines(w, "it would cover a road")
	eq(spawn(w, "field_post", 820, 620), nil, "the triangle covers the road")
	eq(#Lines(w, "it would cover a road"), before + 1)
	truthy(Lines(w, "fields are kept off roads")[1], "the text names roads")
	eq(#gate.posts, 2, "the gate and the post that fit")
	eq(gate.formed, false)
end)

test("beside a road is fine, and the field forms; a field over the road is refused by squares, not only by the middle", function()
	local w = World()
	Road(w) -- squares z 24..25: z 384..416
	-- a field at z 416..736 only touches the road's last square row edge: its top edge is at z 416 = the edge of square 26
	local gate = spawn(w, "field_gate", 500, 432)
	spawn(w, "field_post", 820, 432); spawn(w, "field_post", 820, 752); spawn(w, "field_post", 500, 752)
	w.Step(10)
	truthy(gate.formed, "clear of the road (gate at z 440, its squares start at 26)")
	-- the same, 16 higher: its top edge is in the road's last row
	local w2 = World()
	Road(w2)
	spawn(w2, "field_gate", 500, 408)
	spawn(w2, "field_post", 820, 408)
	eq(spawn(w2, "field_post", 820, 728), nil, "covers a road square")
end)

test("a corner added to a formed field is refused if it would take the field over a road; one that stays clear is fine", function()
	local w = World()
	local gate = spawn(w, "field_gate", 500, 600)
	spawn(w, "field_post", 820, 600); spawn(w, "field_post", 820, 920); spawn(w, "field_post", 500, 920)
	w.Step(10)
	truthy(gate.formed)
	Road(w) -- z 384..416, clear of the field (z 600..920)
	local said = #Lines(w, "it would cover a road")
	eq(spawn(w, "field_post", 660, 300), nil, "a corner out to the north pulls an edge across the road")
	eq(#Lines(w, "it would cover a road"), said + 1)
	truthy(spawn(w, "field_post", 660, 500), "a corner that stays clear (z 500 is below the road's last row at 416)")
end)

test("the control: the same triangle is fine without a road", function()
	local w = World()
	spawn(w, "field_gate", 500, 300); spawn(w, "field_post", 820, 300)
	truthy(spawn(w, "field_post", 820, 620))
end)

test("a road laid over the planned ground of a field that is not formed yet (roads may cross unformed fields): the field does not form over it", function()
	local w = World()
	local gate = spawn(w, "field_gate", 500, 300)
	spawn(w, "field_post", 820, 300)
	Road(w)
	-- the post goes up by other means (a site, built later): the field must not form
	local post = w.G.GG.ObjectFactory.fieldpost:Begin("field_post", 820, 0, 620, 0, true)
	eq(post, nil, "refused at the placing")
	-- a post that was placed before the road and finishes after it: TryForm is the last check
	local w2 = World()
	local g2 = spawn(w2, "field_gate", 500, 300)
	local p2 = spawn(w2, "field_post", 820, 300)
	local p3 = w2.G.GG.ObjectFactory.fieldpost:Begin("field_post", 820, 0, 620, 0, false) -- a site: not built yet
	truthy(p3, "placed before the road")
	Road(w2)
	p3.finished = true
	g2:TryForm()
	eq(g2.formed, false, "not formed over the road")
	truthy(Lines(w2, "not formed, it would cover a road")[1])
	local again = #Lines(w2, "not formed")
	g2:TryForm()
	eq(#Lines(w2, "not formed"), again, "said once")
end)

test("a field formed first: the road through it is refused; the other order too; removing the road frees the squares for a field", function()
	local w = World()
	local gate = spawn(w, "field_gate", 500, 300)
	spawn(w, "field_post", 820, 300); spawn(w, "field_post", 820, 620); spawn(w, "field_post", 500, 620)
	w.Step(10)
	truthy(gate.formed)
	local id, reason = w.Roads.Lay("footpath", Pt(400, 400, 900, 400))
	eq(id, nil); truthy(reason:find("field"), reason)
	local w2 = World()
	local road = Road(w2)
	spawn(w2, "field_gate", 500, 300); spawn(w2, "field_post", 820, 300)
	eq(spawn(w2, "field_post", 820, 620), nil)
	w2.Roads.RemoveId(road)
	truthy(spawn(w2, "field_post", 820, 620), "the squares are free again")
end)

-- FURROWS -----------------------------------------------------------------------------------------------------------
test("furrows are not laid on road squares (a road claim inside a formed field: its furrows are laid again round it)", function()
	local w = World()
	local gate = spawn(w, "field_gate", 500, 300)
	spawn(w, "field_post", 820, 300); spawn(w, "field_post", 820, 620); spawn(w, "field_post", 500, 620)
	w.Step(10)
	truthy(gate.formed)
	local function total() local n = 0 for _, f in ipairs(gate.furrows) do n = n + f.length end return n end
	local whole = total()
	-- squares 30..33 x, 22..25 z: x 480..544, z 352..416, in the middle of the field
	local xs, zs = {}, {}
	for x = 30, 33 do for z = 22, 25 do xs[#xs + 1], zs[#zs + 1] = x, z end end
	w.M.Claim("road 99", xs, zs, { bars = { "normal" } })
	gate:LayFurrows()
	truthy(total() < whole, "shorter: " .. total() .. " of " .. whole)
	local function onRoad(x, z) return x >= 480 and x < 544 and z >= 352 and z < 416 end
	for _, f in ipairs(gate.furrows) do
		for t = 0, f.length, 4 do
			local x, z = f.x1 + (f.x2 - f.x1) * t / f.length, f.z1 + (f.z2 - f.z1) * t / f.length
			truthy(not onRoad(x, z), ("a furrow at %.1f, %.1f is on the road"):format(x, z))
		end
	end
	w.M.Release("road 99")
	gate:LayFurrows()
	eq(total(), whole, "the road is gone: the furrows are whole again")
end)

print(("roads and land: %d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
