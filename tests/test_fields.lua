-- texlua tests/test_fields.lua
-- Gates, posts and field forming, through the real gadgets against the stub engine
local H = dofile("tests/harness.lua")
local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function truthy(v, msg) if not v then error(msg or "expected truthy", 2) end end

local function count(State, typeName)
	local n = 0
	State.ForEach(function(o) if o.type == typeName then n = n + 1 end end)
	return n
end

local function started()
	local w = H.New({ capacity = 1 })
	w.Start()
	local State, yard = w.G.GG.State, nil
	State.ForEach(function(o) if o.type == "yard" then yard = o end end)
	-- order the yard to place something; returns the new object, or nil if it was refused
	local function place(defName, x, z)
		if defName == "field_gate" and not w.G.GG.Sites.AnchorFor(defName, x, z, 0) then -- a gate has to have a farm
			State.classes.home:Begin("laithe_house", x - 300, 0, z - 200, 0, true)
		end
		local before = State.Town().nextOid
		eq(w.G.Spring.GiveOrderToUnit(yard.unitID, -w.def[defName].id, { x, 0, z, 0 }, {}), false, "the engine must not build it too:")
		local new
		State.ForEach(function(o) if o.oid >= before and (o.type == "postfield" or o.type == "fieldpost") then new = o end end)
		return new
	end
	-- the same, but already built
	local function spawn(defName, x, z)
		return w.G.GG.ObjectFactory[defName == "field_gate" and "postfield" or "fieldpost"]:Begin(defName, x, 0, z, 0, true)
	end
	local function join(post)
		for _, g in ipairs(w.gadgets) do
			if g.gadget.RecvLuaMsg and g.gadget:RecvLuaMsg("joinpost " .. post.unitID, 0) then return end
		end
	end
	return w, State, yard, place, spawn, join
end

-- A formed 320x320 field with its gate at x, z
local function square(spawn, x, z)
	local gate = spawn("field_gate", x, z)
	return gate, spawn("field_post", x + 320, z), spawn("field_post", x + 320, z + 320), spawn("field_post", x, z + 320)
end

test("folk build a gate and posts, and the field forms once they are all done", function()
	local w, State, yard, place = started()
	local gate = place("field_gate", 1200, 1200)
	local posts = { place("field_post", 1500, 1200), place("field_post", 1500, 1500), place("field_post", 1200, 1500),
		place("field_post", 1100, 1350), place("field_post", 1350, 1100), place("field_post", 1600, 1350) }
	eq(#posts, 6); eq(#gate.posts, 7)
	eq(gate.xyz[1], 1208, "snapped to the middle of a grid square")
	while not gate.formed do
		w.Step(1)
		if w.frame > 20000 then error("never formed") end
	end
	for _, post in ipairs(posts) do truthy(post.finished, "every post is built first") end
	eq(#gate.outline, 7 + 1, "the gate is two of them"); truthy(#gate.furrows > 10)
	truthy(gate:Capacity("wheat") > 200, "it can hold what it grows")
	w.Step(600)
	eq(yard.resources.timber, 100 - 2 - 6, "timber paid")
	eq(count(State, "task"), 0); eq(#yard.sites, 0)
end)

test("neither posts nor a gate bring folk with them", function()
	local w, State, _, place = started()
	local gate = place("field_gate", 1200, 1200)
	local post = place("field_post", 1500, 1200)
	w.callAll("UnitFinished", post.unitID, w.def.field_post.id, 0)
	eq(count(State, "worker"), 10)
	w.callAll("UnitFinished", gate.unitID, w.def.field_gate.id, 0)
	eq(count(State, "worker"), 10, "the field's workers are newcomers")
end)

test("no gate, no posts; and a post that does not fit is refused", function()
	local w, State, yard, place = started()
	eq(place("field_post", 1500, 1200), nil, "no field to join")
	eq(#yard.sites, 0); eq(count(State, "fieldpost"), 0)
	local gate = place("field_gate", 1200, 1200)
	truthy(place("field_post", 1400, 1200))
	eq(place("field_post", 1600, 1200), nil, "three corners in a line")
	eq(#gate.posts, 2)
end)

test("a post is added to a formed field only while it is fallow", function()
	local w, State, yard, place, spawn = started()
	local gate = square(spawn, 1200, 1200)
	truthy(gate.formed); eq(#gate.outline, 4 + 1)
	gate.state = 2 -- growing
	eq(place("field_post", 1360, 1100), nil, "refused while a crop is in")
	gate.state = 0
	local before = gate:Capacity("wheat")
	local post = place("field_post", 1360, 1100)
	truthy(post); eq(#gate.posts, 5)
	truthy(gate.formed); eq(#gate.outline, 4 + 1, "the old outline stays until it is built")
	w.StepUntil(function() return post.finished end, 5000, "post built")
	eq(#gate.outline, 5 + 1); truthy(gate:Capacity("wheat") > before)
end)

test("a new gate takes the next posts, even right beside another field", function()
	local w, State, yard, place, spawn = started()
	local first = square(spawn, 1200, 1200)
	local second = spawn("field_gate", 1600, 1200)
	spawn("field_post", 1552, 1520) -- nearer to the first field
	eq(#second.posts, 2); eq(#first.posts, 4)
end)

test("a post joins the nearest of several fallow fields", function()
	local w, State, yard, place, spawn = started()
	local a = square(spawn, 1200, 1200)
	local b = square(spawn, 2200, 1200)
	spawn("field_post", 2360, 1100)
	eq(#a.posts, 4); eq(#b.posts, 5)
end)

-- What gui_site_parts.lua says when a post is chosen from a gate's menu (or, with none, is put away)
local function choose(w, gate)
	for _, g in ipairs(w.gadgets) do
		if g.gadget.RecvLuaMsg and g.gadget:RecvLuaMsg("indanchor " .. (gate and gate.unitID or 0), 0) then return end
	end
	error("nobody took the message")
end

test("a post joins the field whose gate it was chosen from, wherever it is", function()
	local w, State, yard, place, spawn, join = started()
	local a, _, a3 = square(spawn, 1200, 1200)
	local b = square(spawn, 2200, 1200)
	local new = place("field_gate", 1200, 2400) -- not built yet, and would get the next post
	choose(w, a)
	truthy(place("field_post", 1840, 1360), "nearer to the second field"); eq(#a.posts, 5); eq(#b.posts, 4); eq(#new.posts, 1)
	choose(w, new)
	truthy(not new.finished)
	truthy(place("field_post", 1520, 2400), "a gate still to be built has posts already"); eq(#new.posts, 2)
	join(a3); eq(#new.posts, 3, "an existing post is shared with it too"); eq(#a3.fieldOids, 2)
	join(a3); eq(#new.posts, 3, "once")
	b.state = 2; choose(w, b)
	eq(place("field_post", 2360, 1100), nil, "a crop is in, and it does not go to another field instead")
	eq(#a.posts, 5); eq(#new.posts, 3)
	choose(w, nil)
	truthy(place("field_post", 1360, 2560)); eq(#new.posts, 4, "with none chosen it is worked out, as before")
end)

test("only the field that posts are being chosen for waits to be sown", function()
	local w, State, yard, place, spawn = started()
	local a, b = square(spawn, 1200, 1200), square(spawn, 2200, 1200)
	for _, f in ipairs({ a, b }) do f:AssignWorker(State.classes.worker:Begin(f.xyz[1] + 20, 0, f.xyz[3] + 20)) end
	for _, g in ipairs(w.gadgets) do if g.gadget.RecvLuaMsg then g.gadget:RecvLuaMsg("placingposts 1", 0) end end
	choose(w, a)
	w.Step(2000)
	eq(a.state, 0, "waits"); truthy(b.state ~= 0, "the other does not")
end)

test("neighbours share posts", function()
	local w, State, yard, place, spawn, join = started()
	local a, a2, a3 = square(spawn, 1200, 1200)
	local b = spawn("field_gate", 1840, 1360)
	join(a2); join(a3)
	truthy(b.formed); eq(#b.outline, 3 + 1); eq(#a2.fieldOids, 2)
	join(a2)
	eq(#b.posts, 3, "joining twice changes nothing"); eq(#a.posts, 4)
	w.G.Spring.DestroyUnit(a2.unitID)
	eq(#a.outline, 3 + 1, "the first field re-forms without it")
	eq(b.formed, false, "the second no longer has enough"); eq(#b.furrows, 0); eq(b:Capacity("wheat"), 0)
end)

test("losing the gate loses the field, not the posts", function()
	local w, State, yard, place, spawn, join = started()
	local a, a2 = square(spawn, 1200, 1200)
	w.G.Spring.DestroyUnit(a.unitID)
	eq(count(State, "postfield"), 0); eq(count(State, "fieldpost"), 3); eq(#a2.fieldOids, 0)
	local b = spawn("field_gate", 1200, 1200)
	join(a2); eq(#b.posts, 2, "they can be used again")
	w.Step(50)
end)

test("a post destroyed while it is being built does not hold the field up", function()
	local w, State, yard, place = started()
	local gate = place("field_gate", 1200, 1200)
	place("field_post", 1500, 1200); place("field_post", 1500, 1500)
	local doomed = place("field_post", 1200, 1500)
	w.Step(30)
	w.G.Spring.DestroyUnit(doomed.unitID)
	w.StepUntil(function() return gate.formed end, 8000, "formed without it")
	eq(#gate.outline, 3 + 1)
	w.Step(600)
	eq(count(State, "task"), 0)
end)

test("losing a corner that kept the edges apart still leaves a sound outline", function()
	math.randomseed(2)
	local F = dofile("LuaRules/Includes/fieldshape.lua")
	for _ = 1, 40 do
		local w, State, yard, place, spawn = started()
		local gate = spawn("field_gate", 1500, 1500)
		local posts = {}
		for _ = 1, 12 do posts[#posts + 1] = spawn("field_post", math.random(60, 125) * 16, math.random(60, 125) * 16) end
		while #posts > 0 do
			w.G.Spring.DestroyUnit(table.remove(posts, math.random(#posts)).unitID)
			eq(gate.formed, #gate.posts >= 3)
			truthy(not gate.formed or F.IsSimple(gate.outline))
		end
	end
end)

test("furrows keep off buildings, water and steep ground", function()
	local w, State, yard, place, spawn = started()
	w.G.GG.ObjectFactory["building"]:Begin("test", 1368, 0, 1368, 0, true)
	w.G.Spring.GetGroundHeight = function(x) return x < 1260 and -5 or 0 end
	w.G.Spring.GetGroundNormal = function(_, z) if z > 1460 then return 0.6, 0.8, 0 end return 0, 1, 0 end
	local gate = square(spawn, 1200, 1200)
	truthy(#gate.furrows > 0)
	for _, f in ipairs(gate.furrows) do
		for s = 0, 10 do
			local x, z = f.x1 + (f.x2 - f.x1) * s / 10, f.z1 + (f.z2 - f.z1) * s / 10
			truthy(x >= 1260, "water"); truthy(z <= 1460, "slope")
			truthy(not (math.abs(x - 1368) < 16 and math.abs(z - 1368) < 16), "building")
		end
	end
end)

test("fields survive a save and load, and the dev command draws them", function()
	local w, State, yard, place, spawn = started()
	local gate = square(spawn, 1200, 1200)
	truthy(w.Command("roundtrip"):find("round trip ok"))
	local again = State.Get(gate.oid)
	truthy(again ~= gate and again.formed); eq(#again.furrows, #gate.furrows)
	truthy(w.Command("fields"):find("formed, open to new posts, corners built 4/4"))
	eq(w.markerLines, 4 + 1 + #gate.furrows)
	w.Step(100)
	truthy(again.fallowTicks > 0, "and it still ticks")
end)

test("a field lies fallow, is sown, grows, is cut, and lies fallow again", function()
	local w, State, yard, place, spawn = started()
	local gate = square(spawn, 1200, 1200)
	w.Command("workers 5")
	eq(gate.workerCount, 5)
	w.Step(1700); eq(gate.state, 0, "fallow for a minute")
	w.StepUntil(function() return gate.state == 1 end, 200, "sowing")
	eq(place("field_post", 1360, 1100), nil, "too late to change it")
	w.StepUntil(function() return gate.state == 3 end, 6000, "harvest")
	w.StepUntil(function() return gate.state == 0 end, 6000, "fallow again")
	eq(gate:Stock("wheat"), gate:Capacity("wheat"), "one full crop")
	-- and it waits for a post that is slow to be built
	yard.resources.timber = 0
	local post = place("field_post", 1360, 1100)
	truthy(post)
	w.Step(4000)
	eq(gate.state, 0, "still fallow"); eq(#gate.outline, 4 + 1)
	yard.resources.timber = 5
	w.StepUntil(function() return gate.state == 1 end, 6000, "sown once the post is in")
	eq(#gate.outline, 5 + 1)
end)

test("the drawn lines follow the ground", function()
	local w, State, yard, place, spawn = started()
	square(spawn, 1200, 1200)
	local function height(x) return 40 * math.sin(x / 60) + 50 end
	w.G.Spring.GetGroundHeight = height
	w.Command("fields")
	for _, m in ipairs(w.markers) do
		for s = 0, 10 do
			local t = s / 10
			local off = math.abs(m[2] + (m[5] - m[2]) * t - height(m[1] + (m[4] - m[1]) * t))
			truthy(off < 6, "a line is " .. off .. " off the ground")
		end
	end
end)

test("a crop is lost only if the field is", function()
	local w, State, yard, place, spawn = started()
	local gate, a, b = square(spawn, 1200, 1200)
	gate.state, gate.yield = 3, gate:Capacity("wheat")
	w.G.Spring.DestroyUnit(a.unitID)
	eq(gate.state, 3)
	truthy(math.abs(gate.yield - gate:Capacity("wheat")) < 1, "cut down to the smaller field")
	eq(gate.furrows[1].done, 0, "and all still to be cut")
	w.G.Spring.DestroyUnit(b.unitID)
	eq(gate.formed, false); eq(gate.state, 0); eq(gate.yield, 0)
end)

-- As the info panel's Remove button does; returns what the player is told, if it is refused
local function remove(w, post)
	local before = #w.replies
	w.callAll("RecvLuaMsg", "indremove " .. post.unitID, 0)
	return w.replies[before + 1]
end
local function param(w, obj, name) return w.G.Spring.GetUnitRulesParam(obj.unitID, name) end

test("the Remove button takes a post away, but only from a fallow field", function()
	local w, State, yard, place, spawn = started()
	local gate, a, b = square(spawn, 1200, 1200)
	eq(param(w, a, "removable"), 1); eq(param(w, a, "anchorUnit"), gate.unitID, "selected afterwards")
	eq(param(w, gate, "removable"), nil, "the gate has no button")
	remove(w, gate); truthy(State.Get(gate.oid))
	for state = 1, 3 do
		gate.state = state
		truthy((remove(w, a) or ""):find("there is a crop in the field")); eq(#gate.posts, 4)
	end
	gate.state = 0
	truthy(w.G.GG.SaveLoad.Restore(w.G.GG.SaveLoad.Capture()))
	gate, a, b = State.Get(gate.oid), State.Get(a.oid), State.Get(b.oid)
	eq(param(w, a, "removable"), 1, "still there after a load"); eq(param(w, a, "anchorUnit"), gate.unitID)
	w.Step(400)
	yard = State.Get(yard.oid)
	local timber = yard.resources.timber
	eq(remove(w, a), nil); eq(State.Get(a.oid), nil); truthy(gate.formed); eq(#gate.outline, 3 + 1)
	-- too few corners: no field, and nothing left of it
	eq(remove(w, b), nil); eq(gate.formed, false); eq(#gate.posts, 2); eq(#gate.furrows, 0)
	w.Step(400)
	eq(yard.resources.timber, timber, "no refund")
	eq(next(w.features), nil, "no fence"); for _, mask in pairs(w.masks) do eq(mask, 1) end
	local info
	for _, m in ipairs(w.unsynced) do if m[1] == "SetUnitInfoEvent" and m[2] == gate.unitID then info = m[3] end end
	truthy(not info:find("~bar"), "nor of its crop bar")
	truthy(place("field_post", 1520, 1360)); w.StepUntil(function() return gate.formed end, 8000, "formed again")
end)

test("removing a post that would leave a mess is refused", function()
	local w, State, yard, place, spawn = started()
	-- the gate, a notch in the bottom side, and another field reaching up into it
	local gate = spawn("field_gate", 1200, 1200)
	spawn("field_post", 1520, 1200); spawn("field_post", 1520, 1520); spawn("field_post", 1200, 1520)
	local notch = spawn("field_post", 1360, 1400)
	eq(#gate.posts, 5)
	local other = spawn("field_gate", 1300, 1700)
	spawn("field_post", 1420, 1700); truthy(spawn("field_post", 1360, 1450)); truthy(other.formed)
	truthy((remove(w, notch) or ""):find("it would overlap another field")); eq(#gate.posts, 5)
	-- a post that keeps two edges apart
	w, State, yard, place, spawn = started()
	gate = spawn("field_gate", 1200, 1200)
	local top = spawn("field_post", 1520, 1200)
	spawn("field_post", 1520, 1520)
	local inner = spawn("field_post", 1360, 1300) -- on the same side as `top` of a line from the gate to the last
	spawn("field_post", 1250, 1560)
	eq(#gate.posts, 5); truthy(gate.formed)
	truthy((remove(w, top) or ""):find("the field's edges would cross")); eq(#gate.posts, 5)
	eq(remove(w, inner), nil); eq(#gate.posts, 4)
	eq(remove(w, top), nil, "nothing for it to cross now"); eq(#gate.outline, 3 + 1)
end)

test("a post that fields share goes from all of them at once, if they all allow it", function()
	local w, State, yard, place, spawn, join = started()
	-- side by side, sharing a fence with a kink in it that goes into the first
	local one = spawn("field_gate", 1200, 1200)
	local top, bottom = spawn("field_post", 1520, 1200), spawn("field_post", 1520, 1520)
	spawn("field_post", 1200, 1520)
	local kink = spawn("field_post", 1440, 1360)
	local two = spawn("field_gate", 1840, 1360)
	join(top); join(kink); join(bottom)
	truthy(one.formed and two.formed); eq(#kink.fieldOids, 2); eq(#two.posts, 4)
	eq(param(w, kink, "anchorUnit"), one.unitID, "the first of them")
	two.state = 2
	truthy((remove(w, kink) or ""):find("there is a crop in the field"), "either's crop will do")
	two.state = 0
	eq(remove(w, kink), nil, "the first grows only into what the second gives up")
	eq(#one.outline, 4 + 1); eq(#two.outline, 3 + 1)
	truthy(not dofile("LuaRules/Includes/fieldshape.lua").Overlap(one.outline, two.outline))
	-- with the first gate gone the shared posts belong to the second, and the others to nobody
	local loose = State.Get(one.posts[4])
	w.G.Spring.DestroyUnit(one.unitID)
	eq(param(w, top, "anchorUnit"), two.unitID); eq(param(w, loose, "anchorUnit"), -1, "none")
	eq(remove(w, loose), nil); eq(State.Get(loose.oid), nil, "and can still be tidied away")
end)

test("a post can be removed while it is being built, and the field stays as it was", function()
	local w, State, yard, place, spawn = started()
	local gate = square(spawn, 1200, 1200); w.Step(400)
	local fence = 0; for _ in pairs(w.features) do fence = fence + 1 end
	local timber = yard.resources.timber
	local first, second = place("field_post", 1360, 1100), place("field_post", 1620, 1360)
	truthy(first and second); eq(param(w, first, "removable"), 1)
	w.StepUntil(function() return first.readyToBuild end, 8000, "its timber")
	truthy(not first.finished and not second.finished)
	local outline = gate.outline
	eq(remove(w, first), nil)
	truthy(gate.formed, "still a field while it waits for the other"); eq(gate.outline, outline); eq(#gate.posts, 5)
	local now = 0; for _ in pairs(w.features) do now = now + 1 end
	eq(now, fence, "the fence is not touched")
	w.StepUntil(function() return second.finished end, 8000, "the other"); eq(#gate.outline, 5 + 1)
	w.Step(600)
	eq(count(State, "task"), 0); eq(#yard.sites, 0)
	eq(yard.resources.timber, timber - 2, "its timber is lost")
	State.ForEach(function(o) if o.type == "worker" then eq(o:Stock("timber"), 0); truthy(o.idle) end end)
end)

-- A formed field with n workers, about to be sown
local function lastBar(w, gate)
	local text
	for _, m in ipairs(w.unsynced) do
		if m[1] == "SetUnitInfoEvent" and m[2] == gate.unitID then text = m[3] end
	end
	if not text then return nil end
	local label, fraction = text:match("^~bar|([^|]+)|([%d%.]+)")
	return label, tonumber(fraction)
end

test("a gate field's info shows its crop stage and how far along it is", function()
	local w, State, yard, place, spawn = started()
	local gate = square(spawn, 1200, 1200)
	w.Command("workers 5")
	w.Step(900)
	local label, fraction = lastBar(w, gate)
	eq(label, "Fallow"); truthy(fraction > 0.2 and fraction < 1, "fallow part way: " .. tostring(fraction))
	w.StepUntil(function() return gate.state == 1 end, 1500, "sowing")
	w.Step(10)
	eq(lastBar(w, gate), "Sowing")
	w.StepUntil(function() return gate.state == 2 end, 6000, "growing")
	w.Step(10)
	local grow, f1 = lastBar(w, gate)
	eq(grow, "Growing")
	w.Step(300)
	local _, f2 = lastBar(w, gate)
	truthy(f2 > f1, "growing bar moves: " .. f1 .. " then " .. f2)
	w.StepUntil(function() return gate.state == 3 end, 6000, "harvest")
	w.Step(10)
	eq(lastBar(w, gate), "Harvesting")
end)

local function staffed(spawn, w, State, x, z, n)
	local gate = square(spawn, x, z)
	for _ = 1, n do gate:AssignWorker(State.classes.worker:Begin(x + 20, 0, z + 20)) end
	gate.fallowTicks = 1000
	w.StepUntil(function() return gate.state == 1 end, 50, "sowing")
	return gate
end
local function done(gate)
	local sum = 0
	for _, f in ipairs(gate.furrows) do sum = sum + f.done end
	return sum
end

test("workers walk every furrow, one worker to each", function()
	local w, State, yard, place, spawn = started()
	local gate = staffed(spawn, w, State, 1200, 1200, 5)
	local visited, most = {}, 0
	while gate.state == 1 do
		w.Step(1)
		local out, claimed = 0, {}
		for oid in pairs(gate.workers) do
			local worker = State.Get(oid)
			if worker.furrow then
				out = out + 1
				truthy(not claimed[worker.furrow], "two workers on furrow " .. worker.furrow)
				claimed[worker.furrow] = true
				local f = gate.furrows[worker.furrow]
				local x, _, z = w.G.Spring.GetUnitPosition(worker.unitID)
				if f and math.abs((z - f.z1) * (f.x2 - f.x1) - (x - f.x1) * (f.z2 - f.z1)) / f.length < 12 then
					visited[f.row] = math.max(visited[f.row] or 0, f.done)
				end
			end
		end
		most = math.max(most, out)
		if w.frame > 20000 then error("never sown") end
	end
	eq(most, 5, "all five were out at once")
	for _, f in ipairs(gate.furrows) do truthy((visited[f.row] or 0) > f.length * 0.8, "row " .. f.row .. " was walked") end
	truthy(math.abs(gate.yield - done(gate) / 16) < 0.01, "what is standing is what was sown")
	w.Step(400) -- (the crop takes 500)
	for oid in pairs(gate.workers) do truthy(gate.idleWorkers[oid], "back at the gate with nothing to do") end
	eq(count(State, "task"), 0)
end)

test("a worker knocked off its row comes back to it, and misses nothing", function()
	local w, State, yard, place, spawn = started()
	local gate = staffed(spawn, w, State, 1200, 1200, 1)
	local worker = State.Get(next(gate.workers))
	local f
	local function aside()
		local x, _, z = w.G.Spring.GetUnitPosition(worker.unitID)
		return math.abs((z - f.z1) * (f.x2 - f.x1) - (x - f.x1) * (f.z2 - f.z1)) / f.length
	end
	w.StepUntil(function()
		f = gate.furrows[worker.furrow or 0]
		return f and f.done > 60 and f.done < 100
	end, 3000, "on a row")
	truthy(aside() < 3, "on the row to begin with")
	local unit = w.units[worker.unitID]
	unit.x, unit.z = unit.x + 14, unit.z + 14 -- the rows run along an axis, so 14 to the side
	w.Step(1)
	truthy(aside() > 8, "knocked off")
	w.StepUntil(function() return f.done > 220 end, 200, "further along the same row")
	truthy(aside() < 2, "back on it, not on a slant to the far end: " .. aside())
	w.StepUntil(function() return f.done == f.length end, 200, "finished")
end)

test("a worker who can't quite reach the start begins anyway", function()
	local w, State, yard, place, spawn = started()
	local gate = staffed(spawn, w, State, 1200, 1200, 1)
	local worker = State.Get(next(gate.workers))
	local move = w.G.Spring.SetUnitMoveGoal
	local held = 0
	w.G.Spring.SetUnitMoveGoal = function(id, x, y, z, r)
		local f = gate.furrows[worker.furrow or 0]
		if f and f.done == 0 and x == f.x1 and z == f.z1 then r = 12; held = held + 1 end -- stopped short
		return move(id, x, y, z, r)
	end
	w.StepUntil(function() return gate.state == 2 end, 60000, "sown")
	truthy(held > 45)
	-- tools (only for show: see carried.lua)
	eq(worker._tool, nil, "sown, and the seed basket is put away")
	local seeds, scythe = 0, 0
	for _, m in ipairs(w.unsynced) do if m[1] == "FolkCarry" and m[3] == "seedlip" then seeds = seeds + 1 end end
	truthy(seeds > 1, "in hand, and in use")
	w.StepUntil(function() scythe = scythe + (worker._tool == "scythe" and worker._working and 1 or 0) return scythe > 100 end, 60000, "mowing")
	for _, f in ipairs(gate.furrows) do truthy(not f.skipped, "nothing skipped") end
end)

-- map squares covered by square(): 21 x 21, and 10 that the ends of the gate reach into
local SQUARE = 21 * 21 + 10
local function blocked(w)
	local n = 0
	for _, mask in pairs(w.masks) do if mask ~= 1 then n = n + 1 end end
	return n
end

test("nothing but posts can be built on a field, fallow or not", function()
	local w, State, yard, place, spawn = started()
	local function build(name, x, z)
		local before = State.Town().nextOid
		w.G.Spring.GiveOrderToUnit(yard.unitID, -w.def[name].id, { x, 0, z, 0 }, {})
		return State.Town().nextOid > before
	end
	local gate = spawn("field_gate", 1200, 1200)
	spawn("field_post", 1520, 1200)
	eq(blocked(w), 0, "two posts are not a field")
	spawn("field_post", 1520, 1520); spawn("field_post", 1200, 1520)
	eq(blocked(w), SQUARE)
	truthy(not build("test", 1360, 1360), "in the middle")
	truthy(not build("mill", 1200, 1360), "across the edge")
	truthy(not build("field_gate", 1360, 1360), "another field's gate")
	truthy(build("test", 1360, 1600), "beside it is fine")
	gate.state = 2
	truthy(not build("test", 1360, 1360), "under crop")
	gate.state = 0
	truthy(build("field_post", 1360, 1300), "but a post can dent it")
	eq(#gate.posts, 5)
	-- the dent is given back once the post is in
	w.StepUntil(function() return #gate.outline == 5 + 1 end, 5000, "post built")
	truthy(build("test", 1360, 1232), "in the dent")
end)

test("a field gives its ground back when it goes, but not what a neighbour shares", function()
	local w, State, yard, place, spawn, join = started()
	local a, a2, a3 = square(spawn, 1200, 1200)
	local b = spawn("field_gate", 1840, 1360)
	join(a2); join(a3)
	local both = blocked(w)
	w.G.Spring.DestroyUnit(b.unitID)
	eq(blocked(w), SQUARE, "only the first field's")
	truthy(both > SQUARE)
	w.G.Spring.DestroyUnit(a2.unitID)
	truthy(blocked(w) > 0 and blocked(w) < SQUARE, "a smaller field")
	w.G.Spring.DestroyUnit(a3.unitID)
	eq(blocked(w), 0, "no longer a field")
end)

test("the masks are right after a load, and after the gadgets are reloaded", function()
	local w, State, yard, place, spawn = started()
	local before = State.Serialize()
	square(spawn, 1200, 1200)
	eq(blocked(w), SQUARE)
	truthy(w.Command("roundtrip"):find("round trip ok"))
	w.Step(30); eq(blocked(w), SQUARE)
	truthy(State.Deserialize(before))
	w.Step(60)
	eq(blocked(w), 0, "a game from before there was a field")
	square(spawn, 1600, 1600)
	truthy(blocked(w) > 0)
	w.callAll("Shutdown")
	eq(blocked(w), 0)
end)

test("a field that a load takes away leaves the claims of others alone, even with its old oid", function()
	local w, State, yard, place, spawn = started()
	local before = State.Serialize()
	local gate = square(spawn, 1200, 1200)
	truthy(State.Deserialize(before))
	w.G.GG.BuildingMask.Claim("site " .. gate.oid, { 5 }, { 5 }, { bars = { "normal" } })
	w.Step(60)
	eq(blocked(w), 1, "the field's are gone, and the other is not")
end)

test("furrows leave room around trees and rocks, but not what doesn't block", function()
	local w, State, yard, place, spawn = started()
	local function field(features)
		for id in pairs(w.features) do w.features[id] = nil end
		for id, f in pairs(features) do w.features[id] = f end
		local gate = square(spawn, 1200, 1200)
		local furrows, wheat = gate.furrows, gate:Capacity("wheat")
		w.G.Spring.DestroyUnit(gate.unitID)
		return furrows, wheat
	end
	local clear, all = field({})
	local bush = field({ { x = 1368, z = 1368, blocking = false, def = 1 } })
	eq(#bush, #clear, "a bush is ploughed over")
	-- nearest any strip comes to a point, along the axes
	local function gap(furrows, x, z)
		local best = math.huge
		for _, f in ipairs(furrows) do
			local s = f.strip
			local x1, x2 = math.min(s[1], s[3], s[5], s[7]), math.max(s[1], s[3], s[5], s[7])
			local z1, z2 = math.min(s[2], s[4], s[6], s[8]), math.max(s[2], s[4], s[6], s[8])
			best = math.min(best, math.max(x1 - x, x - x2, z1 - z, z - z2))
		end
		return best
	end
	local trees, less = field({ { x = 1368, z = 1368, blocking = true, def = 1 } })
	truthy(#trees > #clear, "rows are split")
	truthy(less < all and less > all * 0.9, "for a little less wheat")
	truthy(gap(trees, 1368, 1368) >= 8 and gap(trees, 1368, 1368) <= 24, "room round a tree: " .. gap(trees, 1368, 1368))
	local rocks = field({ { x = 1300, z = 1400, blocking = true, def = 2 } })
	truthy(gap(rocks, 1300, 1400) >= 24, "more round a rock: " .. gap(rocks, 1300, 1400))
	local edge = field({ { x = 1190, z = 1360, blocking = true, def = 2 } })
	truthy(gap(edge, 1190, 1360) >= 23, "one just outside the fence counts too: " .. gap(edge, 1190, 1360))
	-- a wood, some way from the origin of the map, is still quick and still right
	local wood = {}
	math.randomseed(6)
	for i = 1, 200 do wood[i] = { x = math.random(1200, 1520), z = math.random(1200, 1520), blocking = true, def = 1 } end
	for _, f in ipairs(field(wood)) do
		for s = 0, 20 do
			local x, z = f.x1 + (f.x2 - f.x1) * s / 20, f.z1 + (f.z2 - f.z1) * s / 20
			for _, tree in ipairs(wood) do
				truthy(math.max(math.abs(x - tree.x), math.abs(z - tree.z)) >= 8, "a furrow goes through a tree")
			end
		end
	end
end)

test("furrows keep out of the way of the gate", function()
	local w, State, yard, place, spawn, join = started()
	local gate, a, b = square(spawn, 1200, 1200)
	eq(gate.xyz[1], a.xyz[1] - 320, "in line with the posts"); eq(gate.xyz[3], a.xyz[3])
	for _, f in ipairs(gate.furrows) do
		for s = 0, 40 do
			local x, z = f.x1 + (f.x2 - f.x1) * s / 40, f.z1 + (f.z2 - f.z1) * s / 40
			truthy(math.max(math.abs(x - gate.xyz[1]), math.abs(z - gate.xyz[3])) >= 23.9, "a furrow under the gate")
		end
	end
end)

test("the fence joins the gate's posts, not the middle of it", function()
	local w, State, yard, place, spawn = started()
	local heading
	w.G.Spring.UnitScript.GetScriptEnv = function() return { FaceOut = true } end
	w.G.Spring.UnitScript.CallAsUnit = function(_, _, h) heading = h end
	math.randomseed(8)
	local formed = 0
	for _ = 1, 40 do
		local gate = spawn("field_gate", 1500, 1500)
		local cx, cz = gate.xyz[1], gate.xyz[3]
		for _ = 1, 6 do
			local x, z = math.random(1100, 1900), math.random(1100, 1900)
			if math.max(math.abs(x - cx), math.abs(z - cz)) > 48 then spawn("field_post", x, z) end
		end
		if gate.formed then
			formed = formed + 1
			-- where the model's posts are, once it has been turned: 14.2 either way along its x
			local ax, az = 14.2 * math.cos(heading), -14.2 * math.sin(heading)
			local found = {}
			for i, p in ipairs(gate.outline) do
				for side = -1, 1, 2 do
					if math.abs(p.x - cx - side * ax) < 0.1 and math.abs(p.z - cz - side * az) < 0.1 then found[side] = i end
				end
				truthy(p.x ~= cx or p.z ~= cz, "the middle is not a corner")
			end
			truthy(found[1] and found[-1], "both gateposts are on the outline")
			local apart = math.abs(found[1] - found[-1])
			truthy(apart == 1 or apart == #gate.outline - 1, "next to each other")
		end
		local ids = {}
		State.ForEach(function(o) if o.type == "fieldpost" or o.type == "postfield" then ids[#ids + 1] = o.unitID end end)
		for _, id in ipairs(ids) do w.G.Spring.DestroyUnit(id) end
	end
	truthy(formed > 30)
end)

test("the gate faces out of the field, square to its corner", function()
	local w, State, yard, place, spawn = started()
	local atan2 = math.atan2 or math.atan -- (texlua)
	local heading
	w.G.Spring.UnitScript.GetScriptEnv = function() return { FaceOut = true } end
	w.G.Spring.UnitScript.CallAsUnit = function(_, _, h) heading = h end
	local function facing(points)
		local gate
		for i, p in ipairs(points) do
			gate = spawn(i == 1 and "field_gate" or "field_post", p[1], p[2]) and gate or State.Get(State.Town().nextOid - 1)
		end
		return math.sin(heading), math.cos(heading), gate
	end
	local function is(x, z, points, msg)
		heading = nil
		local hx, hz, gate = facing(points)
		local length = math.sqrt(x * x + z * z)
		truthy(math.abs(hx - x / length) < 0.03 and math.abs(hz - z / length) < 0.03, msg .. ": " .. hx .. "," .. hz)
		State.ForEach(function(o) if o.type == "postfield" then w.G.Spring.DestroyUnit(o.unitID) end end)
	end
	is(-1, -1, { { 1200, 1200 }, { 1520, 1200 }, { 1520, 1520 }, { 1200, 1520 } }, "top left corner")
	is(-1, -1, { { 1200, 1200 }, { 1200, 1520 }, { 1520, 1520 }, { 1520, 1200 } }, "the other way round")
	is(1, 1, { { 1520, 1520 }, { 1200, 1520 }, { 1200, 1200 }, { 1520, 1200 } }, "bottom right")
	is(0, -1, { { 1360, 1200 }, { 1520, 1216 }, { 1360, 1520 }, { 1200, 1216 } }, "nearly straight fence")
	is(0, -1, { { 1360, 1232 }, { 1200, 1200 }, { 1200, 1680 }, { 1520, 1680 }, { 1520, 1200 } }, "at the bottom of a dent")
end)

test("a field can't be laid out over another", function()
	local w, State, yard, place, spawn, join = started()
	local a, a2, a3 = square(spawn, 1200, 1200)
	local b = spawn("field_gate", 1840, 1200)
	truthy(place("field_post", 1840, 1520))
	eq(place("field_post", 1360, 1360), nil, "into the middle of the first")
	eq(place("field_post", 1104, 1360), nil, "or right across it")
	eq(#b.posts, 2)
	join(a2)
	eq(#b.posts, 3, "sharing a post is fine")
	join(a3)
	eq(#b.posts, 4, "and an edge")
	-- one that has not formed yet is in the way too
	local c = spawn("field_gate", 2200, 1200)
	eq(b.formed, false, "still waiting for a post")
	place("field_post", 2200, 1520)
	eq(place("field_post", 1700, 1360), nil)
end)

-- The engine's Lua has 32-bit float numbers: whole numbers are only exact up to 16,777,216.
-- texlua's are 64-bit, so there this only proves the squares are right, not that they
-- would be in the engine; see tests/README.md.
test("fields work the same far from the map's origin", function()
	local near, far
	for _, at in ipairs({ 1200, 7200 }) do
		local w, State, yard, place, spawn = started()
		local gate = square(spawn, at, at)
		local n = blocked(w)
		w.G.Spring.DestroyUnit(gate.unitID)
		local result = n .. " squares, " .. #gate.furrows .. " furrows, " .. gate.unreachable .. " unreachable, "
			.. blocked(w) .. " left blocked"
		if near then far = result else near = result end
	end
	eq(far, near)
end)

test("a field at the very edge of the map", function()
	local w, State, yard, place, spawn = started()
	local gate = spawn("field_gate", 8184, 8184)
	spawn("field_post", 8000, 8184); spawn("field_post", 8184, 8000)
	truthy(gate.formed); truthy(blocked(w) > 0)
end)

test("no workers, no sowing", function()
	local w, State, yard, place, spawn = started()
	local gate = square(spawn, 1200, 1200)
	w.Step(3000)
	eq(gate.state, 0, "it stays fallow"); eq(gate.yield, 0)
	truthy(gate:CanChange(), "and can be reshaped")
	gate:AssignWorker(State.classes.worker:Begin(1220, 0, 1220))
	w.Step(20); eq(gate.state, 1, "until there is someone to sow it")
	for oid in pairs(gate.workers) do w.G.Spring.DestroyUnit(State.UnitOf(oid)) end
	w.Step(20); eq(gate.state, 0, "or if they leave before any is sown")
	gate:AssignWorker(State.classes.worker:Begin(1220, 0, 1220))
	w.StepUntil(function() return gate.yield > 0 end, 3000, "some sown")
	for oid in pairs(gate.workers) do w.G.Spring.DestroyUnit(State.UnitOf(oid)) end
	w.Step(20); eq(gate.state, 1, "but what is sown is a crop")
end)

test("fences that the engine brings back with a saved game are taken away, and only those", function()
	local w, State, yard, place, spawn = started()
	square(spawn, 1200, 1200); w.Step(400)
	local function fences() local n = 0; for _, f in pairs(w.features) do if w.G.FeatureDefs[f.def].name:find("^fence") then n = n + 1 end end; return n end
	local before = fences(); truthy(before > 10)
	w.G.Spring.CreateFeature("fence_stake", 1300, 0, 1200, 0, -1)
	w.callAll("RecvLuaMsg", "indresync", 0)
	eq(fences(), before)
end)

test("a furrow is finished by someone else if its worker dies", function()
	local w, State, yard, place, spawn = started()
	local gate = staffed(spawn, w, State, 1200, 1200, 2)
	local victim
	w.StepUntil(function()
		for oid in pairs(gate.workers) do
			local worker = State.Get(oid)
			local f = worker.furrow and gate.furrows[worker.furrow]
			if f and f.done > 100 and f.done < 200 then victim = worker; return true end
		end
	end, 3000, "a part-worked furrow")
	local index = victim.furrow
	local part = gate.furrows[index].done
	w.G.Spring.DestroyUnit(victim.unitID)
	eq(gate.furrows[index].done, part, "the work is kept"); eq(gate:ClaimedBy(index), nil)
	w.StepUntil(function() return gate.state == 2 end, 30000, "sown")
	truthy(math.abs(gate.yield - gate:Capacity("wheat")) < 1, "all of it, none twice")
end)

test("a full store stops the harvest until some is fetched", function()
	local w, State, yard, place, spawn = started()
	local gate = staffed(spawn, w, State, 1200, 1200, 5)
	local full = gate:Capacity("wheat")
	gate:ReceiveResource("wheat", full - 50)
	w.StepUntil(function() return gate:Free("wheat") == 0 end, 30000, "store full")
	w.Step(1000)
	eq(gate.state, 3)
	for oid in pairs(gate.workers) do truthy(gate.idleWorkers[oid], "waiting at the gate") end
	eq(gate:Stock("wheat"), full, "no more than it holds")
	gate.resources.wheat = 0
	w.StepUntil(function() return gate.state == 0 end, 30000, "harvest finished")
	truthy(gate:Stock("wheat") + 50 >= full - 1 and gate:Stock("wheat") + 50 <= full, "nothing lost or invented: " .. gate:Stock("wheat"))
end)

test("a full store is emptied into a warehouse by the field's own folk", function()
	local w, State, yard, place, spawn = started()
	local store = w.G.GG.ObjectFactory["warehouse"]:Begin("warehouse", 1100, 0, 1500, 0, true)
	local gate = staffed(spawn, w, State, 1200, 1200, 5)
	gate:ReceiveResource("wheat", gate:Capacity("wheat"))
	w.StepUntil(function() return gate.state == 3 end, 30000, "harvest")
	w.StepUntil(function() return store:Stock("wheat") > 5 end, 10000, "hauling")
end)

test("furrows across a river with no way over are left out", function()
	local w, State, yard, place, spawn = started()
	local function dry(x) return x < 1340 or x > 1380 end
	w.G.Spring.GetGroundHeight = function(x) return dry(x) and 0 or -20 end
	w.G.Spring.TestMoveOrder = function(_, x) return dry(x) end
	local gate = square(spawn, 1200, 1200)
	truthy(#gate.furrows > 0); truthy(gate.unreachable > 0)
	for _, f in ipairs(gate.furrows) do truthy(f.x1 < 1340 and f.x2 < 1340, "only the gate's side") end
	truthy(gate:Capacity("wheat") < 200, "and the field holds only what grows there")
	-- a bridge: found when it is next sown
	gate:AssignWorker(State.classes.worker:Begin(1220, 0, 1220))
	w.G.Spring.TestMoveOrder = function(_, x, _, z) return dry(x) or z < 1100 end
	gate.fallowTicks = 1000
	w.Step(20)
	eq(gate.unreachable, 0)
end)

test("a worker who gets stuck skips the furrow, and the field carries on", function()
	local w, State, yard, place, spawn = started()
	local gate = staffed(spawn, w, State, 1200, 1200, 2)
	-- a wall nobody told the field about, across the middle of a few rows
	w.G.GG.ObjectFactory["building"]:Begin("test", 1368, 0, 1368, 0, true)
	local move = w.G.Spring.SetUnitMoveGoal
	w.G.Spring.SetUnitMoveGoal = function(id, x, y, z, r)
		local ux, _, uz = w.G.Spring.GetUnitPosition(id)
		if math.abs(uz - 1368) < 20 and math.abs(ux - 1368) < 30 then x, z = ux, uz end -- can't get by
		return move(id, x, y, z, r)
	end
	w.StepUntil(function() return gate.state == 2 end, 60000, "sown")
	local skipped = 0
	for _, f in ipairs(gate.furrows) do if f.skipped then skipped = skipped + 1 end end
	truthy(skipped > 0 and skipped < 6, skipped .. " skipped")
	truthy(gate.yield < gate:Capacity("wheat"), "a smaller crop")
	w.G.Spring.SetUnitMoveGoal = move
	w.StepUntil(function() return gate.state == 0 end, 60000, "harvested all the same")
	truthy(gate:Stock("wheat") < gate:Capacity("wheat"))
end)

test("a post lost while folk are out working does not confuse them", function()
	local w, State, yard, place, spawn = started()
	local gate, a = square(spawn, 1200, 1200)
	for _ = 1, 5 do gate:AssignWorker(State.classes.worker:Begin(1220, 0, 1220)) end
	gate.fallowTicks = 1000
	w.Step(400)
	w.G.Spring.DestroyUnit(a.unitID)
	w.StepUntil(function() return gate.state == 2 end, 30000, "sown")
	truthy(math.abs(gate.yield - gate:Capacity("wheat")) < 1)
	-- and losing the gate leaves nobody working
	gate.growth = 99
	w.Step(200)
	w.G.Spring.DestroyUnit(gate.unitID)
	w.Step(1000)
	eq(count(State, "task"), 0)
end)

test("work goes on after a save and load, and where refusals are not reported", function()
	local w = H.New({ capacity = 1, lenient = true })
	w.Start()
	local State = w.G.GG.State
	local gate = w.G.GG.ObjectFactory["postfield"]:Begin("field_gate", 1200, 0, 1200, 0, true)
	for _, p in ipairs({ { 1520, 1200 }, { 1520, 1520 }, { 1200, 1520 } }) do
		w.G.GG.ObjectFactory["fieldpost"]:Begin("field_post", p[1], 0, p[2], 0, true)
	end
	for _ = 1, 3 do gate:AssignWorker(State.classes.worker:Begin(1220, 0, 1220)) end
	gate.fallowTicks = 1000
	w.Step(500)
	truthy(done(gate) > 0)
	truthy(w.Command("roundtrip"):find("round trip ok"))
	gate = State.Get(gate.oid)
	w.StepUntil(function() return gate.state == 2 end, 30000, "sown")
	truthy(math.abs(gate.yield - gate:Capacity("wheat")) < 1)
end)

test("the food chain runs from a gate field: wheat to the mill to the bakery", function()
	local w, State, yard, place, spawn = started()
	local gate = square(spawn, 1200, 1200)
	w.Command("workers 5")
	local function producer(defName, x, z)
		local P = w.G.GG.ObjectFactory["producer"]:Begin(defName, x, 0, z, 0, true)
		for _ = 1, 2 do P:AssignWorker(w.G.GG.ObjectFactory["worker"]:Begin(x + 40, 0, z + 40)) end
		return P
	end
	local mill, bakery = producer("mill", 1800, 1200), producer("bakery", 1800, 1600)
	truthy(gate:Offers("wheat") and not gate:Offers("flour"), "the gate offers wheat")
	w.StepUntil(function() return gate:Stock("wheat") > 0 end, 20000, "first wheat harvested")
	w.StepUntil(function() return mill:Stock("flour") > 0 end, 6000, "the mill fetched wheat from the gate")
	w.StepUntil(function() return bakery:Stock("bread") > 0 end, 6000, "bread")
	local _, replies = w.Command("dump")
	local seen = false
	for _, r in ipairs(replies) do if r:find("postfield") and r:find("crop") and r:find("wheat=") then seen = true end end
	truthy(seen, "ind_dump shows the gate field's crop and store")
end)

-- the fence standing: its rails, and where the middle one begins and ends, less its height; and
-- how many stakes there are
local function panels(w)
	local list, stakes = {}, 0
	for id, f in pairs(w.features) do
		local name = w.G.FeatureDefs[f.def].name
		if name == "fence_stake" then
			stakes = stakes + 1
			truthy(f.up == nil, "stakes stand upright")
		elseif name:find("^fence_rails") then
			local length = tonumber(name:match("%d+$"))
			local a, up = f.heading * math.pi / 32767, f.up
			local s = -(up[1] * math.sin(a) + up[3] * math.cos(a)) -- sin of the climb; up[2] is the cos
			local x, z = f.x - math.sin(a) * 6 * s, f.z - math.cos(a) * 6 * s
			local y = f.y + 6 * up[2] - 6
			list[#list + 1] = { id = id, x = x, y = y, z = z, length = length,
				x2 = x + math.sin(a) * length * up[2], z2 = z + math.cos(a) * length * up[2], y2 = y + length * s }
		end
	end
	table.sort(list, function(a, b) return a.id < b.id end)
	return list, stakes
end

test("a fence goes round the field, up hill and down, with a gap for the gate", function()
	local w, State, yard, place, spawn = started()
	local F = w.G.VFS.Include("LuaRules/Includes/fieldshape.lua")
	w.G.Spring.GetGroundHeight = function(x, z) return 100 + 12 * math.sin(x / 40) + 9 * math.cos(z / 50) end
	local gate = spawn("field_gate", 1200, 1200)
	eq(#panels(w), 0, "not until it is a field")
	spawn("field_post", 1520, 1200); spawn("field_post", 1600, 1480); local c = spawn("field_post", 1200, 1520)
	eq(#panels(w), 0, "the posts first, then the fence")
	w.Step(24); local some = #panels(w)
	truthy(some >= 4 and some <= 8, some .. " so far")
	for _, p in ipairs(panels(w)) do truthy((p.x - 1208) ^ 2 + (p.z - 1208) ^ 2 < 130 ^ 2, "from the gate outwards, both ways") end
	w.Step(400)
	local list, stakes = panels(w)
	local total = 0
	eq(stakes, #list - 4, "one between each pair, and none where there is a post")
	for _, p in ipairs(list) do
		total = total + math.sqrt((p.x2 - p.x) ^ 2 + (p.z2 - p.z) ^ 2)
		truthy(F.DistanceTo(gate.outline, p.x, p.z) < 0.1 and F.DistanceTo(gate.outline, p.x2, p.z2) < 2.1, "along the boundary")
		truthy(math.abs(p.y2 - w.G.Spring.GetGroundHeight(p.x2, p.z2)) < 1.5, "the rails end where the next begin")
		truthy(math.abs(p.y - w.G.Spring.GetGroundHeight(p.x, p.z)) < 1.5, "and start at the right height")
		truthy((p.x - gate.xyz[1]) ^ 2 + (p.z - gate.xyz[3]) ^ 2 > 13.5 ^ 2, "not across the gate")
	end
	local round = F.Perimeter(gate.outline) - 28.4
	truthy(total > round - 1 and total < round + 2 * #list, "all the way round: " .. total .. " of " .. round)
	-- a new corner: only the fence that it changes is put up afresh
	local before = {}
	for _, p in ipairs(list) do before[p.id] = true end
	spawn("field_post", 1400, 1600); w.Step(400)
	local kept = 0
	for _, p in ipairs(panels(w)) do if before[p.id] then kept = kept + 1 end end
	truthy(kept > 20 and kept < #list, kept .. " left alone")
	w.Command("roundtrip"); w.Step(20)
	local n = #panels(w)
	w.G.Spring.DestroyUnit(State.Get(gate.oid).unitID)
	truthy(n > 0); eq(#panels(w), 0, "gone with the field")
end)

test("neighbours share a fence, and it outlives either of them", function()
	local w, State, yard, place, spawn, join = started()
	local one, b, c = square(spawn, 1200, 1200)
	w.Step(400)
	local n = #panels(w)
	local two = spawn("field_gate", 1840, 1200)
	join(b); join(c); w.Step(400)
	truthy(two.formed)
	local seen = {}
	for _, p in ipairs(panels(w)) do
		local key = p.x .. "," .. p.z .. "," .. math.floor(p.x2) .. "," .. math.floor(p.z2)
		truthy(not seen[key], "two in one place"); seen[key] = true
	end
	w.G.Spring.DestroyUnit(two.unitID)
	eq(#panels(w), n, "the first still has all of its fence")
	eq(select(2, panels(w)), n - 4)
	for _, g in ipairs(w.gadgets) do if g.path:find("production_fields") then g.gadget:Shutdown() end end
	eq(next(w.features), nil, "cleared when the gadgets are reloaded")
end)

test("no fence across deep water", function()
	local w, State, yard, place, spawn = started()
	w.G.Spring.GetGroundHeight = function(x) return math.abs(x - 1360) < 40 and -30 or 10 end
	square(spawn, 1200, 1200); w.Step(400)
	truthy(#panels(w) > 30)
	for _, p in ipairs(panels(w)) do truthy(math.abs(p.x - 1360) >= 40 and math.abs(p.x2 - 1360) > 37) end
end)

test("a field lost while its fence is going up leaves none behind", function()
	local w, State, yard, place, spawn = started()
	local gate = square(spawn, 1200, 1200)
	w.Step(50)
	truthy(#panels(w) > 0)
	w.G.Spring.DestroyUnit(gate.unitID); w.Step(400)
	eq(next(w.features), nil)
end)

test("loading a game from before the field formed takes its fence and masks away", function()
	local w, State, yard, place, spawn = started()
	local gate = place("field_gate", 1200, 1200)
	place("field_post", 1520, 1200); place("field_post", 1520, 1520)
	w.Command("save")
	w.StepUntil(function() return gate.formed end, 20000, "the field")
	w.Step(400); truthy(#panels(w) > 0)
	w.Command("load"); w.Step(31)
	gate = State.Get(gate.oid)
	truthy(gate and not gate.formed)
	eq(next(w.features), nil, "no fence")
	for _, mask in pairs(w.masks) do eq(mask, 1) end
	w.StepUntil(function() return gate.formed end, 20000, "the field, again")
	w.Step(400); truthy(#panels(w) > 0)
end)

test("a building whose class is missing is refused, not left to the engine", function()
	local w, State, yard = started()
	w.Step(100) -- (the mile marker is up)
	State.classes.fieldpost = nil
	local units, objects = #w.G.Spring.GetAllUnits(), State.Town().nextOid
	w.G.Spring.GiveOrderToUnit(yard.unitID, -w.def.field_post.id, { 1208, 0, 1208, 0 }, {})
	w.Step(30)
	eq(#w.G.Spring.GetAllUnits(), units); eq(State.Town().nextOid, objects)
	truthy(table.concat(w.log, "\n"):find("no class 'fieldpost'", 1, true), "and says why")
end)

-- Every place a unit crosses the boundary, as how far that is from the middle of the gate
local function crossings(w, gate, ids)
	local F = w.G.VFS.Include("LuaRules/Includes/fieldshape.lua")
	local was, far, count = {}, 0, 0
	return function()
		for _, id in ipairs(ids) do
			local x, _, z = w.G.Spring.GetUnitPosition(id)
			if x then
				local now = F.Contains(gate.outline, x, z)
				if was[id] ~= nil and was[id] ~= now then
					count = count + 1
					far = math.max(far, math.sqrt((x - gate.xyz[1]) ^ 2 + (z - gate.xyz[3]) ^ 2))
				end
				was[id] = now
			end
		end
		return far, count
	end
end

test("field workers come and go by the gate", function()
	local w, State, yard, place, spawn = started()
	-- the gate half way along the top, so that the way to most rows is not through it
	local gate = spawn("field_gate", 1360, 1200)
	spawn("field_post", 1520, 1200); spawn("field_post", 1520, 1520); spawn("field_post", 1200, 1520); spawn("field_post", 1200, 1200)
	local store = w.G.GG.ObjectFactory["warehouse"]:Begin("warehouse", 1000, 0, 1360, 0, true)
	local ids = {}
	for i = 1, 4 do
		local worker = State.classes.worker:Begin(1100 + i * 100, 0, 1100)
		gate:AssignWorker(worker); ids[i] = worker.unitID
	end
	gate.fallowTicks = 1000
	local look = crossings(w, gate, ids)
	w.StepUntil(function() look() return gate.state == 2 end, 40000, "sown")
	local far, count = look()
	truthy(count >= 4 and far < 20, count .. " crossings, up to " .. far .. " from the middle of the gate")
	truthy(math.abs(gate.yield - gate:Capacity("wheat")) < 1, "and none of the furrows were given up on")
	-- and out again, with wheat for the warehouse, and home round the corner of the field
	gate.growth = 99
	w.StepUntil(function()
		look()
		return store:Stock("wheat") > 5
	end, 60000, "wheat in the warehouse")
	far, count = look()
	truthy(count > 6 and far < 20, count .. " crossings, up to " .. far)
end)

test("folk who fetch from a field go round it to the gate, and round it again to leave", function()
	local w, State, yard, place, spawn = started()
	local gate = spawn("field_gate", 1360, 1200)
	spawn("field_post", 1520, 1200); spawn("field_post", 1520, 1520); spawn("field_post", 1200, 1520); spawn("field_post", 1200, 1200)
	local mill = w.G.GG.ObjectFactory["producer"]:Begin("mill", 1360, 0, 1700, 0, true) -- behind it
	local ids = {}
	for i = 1, 2 do
		local worker = State.classes.worker:Begin(1300 + i * 40, 0, 1760)
		mill:AssignWorker(worker); ids[i] = worker.unitID
	end
	gate:ReceiveResource("wheat", 20)
	local look = crossings(w, gate, ids)
	w.StepUntil(function() look() return mill:Stock("flour") > 1 end, 20000, "flour")
	local far, count = look()
	truthy(count == 0 or far < 30, count .. " crossings, up to " .. far)
end)

test("a gate that can't be got through does not hold anyone up", function()
	local w, State, yard, place, spawn = started()
	local gate = spawn("field_gate", 1360, 1200)
	spawn("field_post", 1520, 1200); spawn("field_post", 1520, 1520); spawn("field_post", 1200, 1520); spawn("field_post", 1200, 1200)
	for i = 1, 2 do gate:AssignWorker(State.classes.worker:Begin(1300, 0, 1000)) end
	local move = w.G.Spring.SetUnitMoveGoal
	w.G.Spring.SetUnitMoveGoal = function(id, x, y, z, r)
		if z < 1200 then x, _, z = w.G.Spring.GetUnitPosition(id) end -- there is no getting to the front of it
		return move(id, x, y, z, r)
	end
	gate.fallowTicks = 1000
	w.StepUntil(function() return gate.state == 2 end, 40000, "sown")
	for _, f in ipairs(gate.furrows) do truthy(not f.skipped) end
end)

print(("fields: %d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
