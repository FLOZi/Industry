-- texlua tests/test_gui_fields.lua
-- The post preview: runs fields in the stub engine, passes what they send to unsynced on to
-- the real gui_fields.lua, and checks that what it draws is what then happens.
local H = dofile("tests/harness.lua")
local failed = 0
local function check(cond, msg) if not cond then failed = failed + 1; print("FAIL " .. msg) end end

local w = H.New({ capacity = 1 })
w.Start()
local State, yard = w.G.GG.State, nil
State.ForEach(function(o) if o.type == "yard" then yard = o end end)

local actions, read, active, aim, hover = {}, 0, nil, { 0, 0 }, nil
local orders, messages, shift = 0, 0, false
local lines, text, colour, strip -- what was drawn last
local selected -- the unit that is selected
local env
local passedOn = {} -- to LuaUI
env = setmetatable({
	gadget = {},
	UnitDefNames = w.G.UnitDefNames,
	VFS = { ZIP = 1, Include = function(path) return w.G.VFS.Include(path, env) end },
	GL = { LINE_STRIP = 3, LINES = 1 },
	gl = {
		DepthTest = function() end, LineWidth = function() end,
		Color = function(r, g, b, a) colour = { r, g, b, a } end,
		BeginEnd = function(mode, fn, ...)
			strip = {}
			fn(...)
			if mode == 3 then lines[#lines + 1] = { colour = colour, points = strip } end
		end,
		Vertex = function(x, y, z) strip[#strip + 1] = { x, y, z } end,
		Text = function(s) text = s end,
	},
	Script = { LuaUI = setmetatable({ SiteRoadsUI = function(...) passedOn[#passedOn + 1] = { ... } end }, { __call = function(t, name) return rawget(t, name) ~= nil end }) },
	Spring = {
		GetActiveCommand = function() if active then return 1, active end return 0 end,
		GetMouseState = function() return 100, 100 end,
		TraceScreenRay = function(_, _, onlyCoords)
			if onlyCoords then return "ground", { aim[1], 0, aim[2] } end
			if hover then return "unit", hover end
			return "ground", { aim[1], 0, aim[2] }
		end,
		TestBuildOrder = function(...) return w.G.Spring.TestBuildOrder(...) end,
		GetGameRulesParam = function(name) return w.gameRules[name] end,
		GetUnitDefID = function(id) return w.units[id].def.id end,
		GetUnitsInCylinder = function(x, z, r)
			local list = {}
			for id, un in pairs(w.units) do
				local ux, _, uz = w.G.Spring.GetUnitPosition(id)
				if ux and (ux - x) ^ 2 + (uz - z) ^ 2 <= r * r then list[#list + 1] = id end
			end
			return list
		end,
		SendLuaRulesMsg = function(msg)
			if msg:find("^joinpost") then orders = orders + 1 end
			messages = messages + 1
			for _, g in ipairs(w.gadgets) do
				if g.gadget.RecvLuaMsg and g.gadget:RecvLuaMsg(msg, 0) then return end
			end
			error("nobody took the message " .. msg)
		end,
		GetModKeyState = function() return false, false, false, shift end,
		SetActiveCommand = function(index) assert(index == nil); active = nil end,
		GetUnitPosition = function(id) return w.G.Spring.GetUnitPosition(id) end,
		GetSelectedUnits = function() return { selected } end,
		GetUnitRulesParam = function(...) return w.G.Spring.GetUnitRulesParam(...) end,
		GetGroundHeight = function(x, z) return x / 100 end,
	},
	gadgetHandler = {
		IsSyncedCode = function() return false end,
		AddSyncAction = function(_, name, fn) actions[name] = fn end,
		RemoveSyncAction = function(_, name) actions[name] = nil end,
	},
}, { __index = _G })
local path, chunk = "LuaRules/Gadgets/gui_fields.lua", nil
if setfenv then chunk = setfenv(assert(loadfile(path)), env) else chunk = assert(loadfile(path, "t", env)) end
chunk()
env.gadget:Initialize()

local function step(n)
	w.Step(n or 5)
	while read < #w.unsynced do
		read = read + 1
		local m = w.unsynced[read]
		if actions[m[1]] then actions[m[1]]((table.unpack or unpack)(m)) end
	end
end
local function draw(x, z)
	aim = { x, z }
	lines, text = {}, nil
	env.gadget:DrawWorld()
	env.gadget:DrawScreen()
end
local function count(r, g) -- lines drawn in a colour
	local n = 0
	for _, l in ipairs(lines) do if l.colour[1] == r and l.colour[2] == g then n = n + 1 end end
	return n
end
local function planned() return count(1, 0.95) end
local function white() return count(1, 1) end
local function grey() return count(0.7, 0.7) end
local function green() return count(0.3, 1) end
local function red() return count(1, 0.25) end
local function spawn(name, x, z)
	return w.G.GG.ObjectFactory[name == "field_gate" and "postfield" or "fieldpost"]:Begin(name, x, 0, z, 0, true)
end

local POST = -w.def.field_post.id
draw(1200, 1200); check(#lines == 0 and not text, "nothing is drawn when nothing is being placed")
active = -w.def.mill.id
draw(1200, 1200); check(#lines == 0 and not text, "nor for another building")
active = POST
draw(1200, 1200); check(text and text:find("place a gate first"), "no gate yet")

local gate = spawn("field_gate", 1200, 1200); step()
draw(1520, 1200); check(green() == 1 and #lines == 1 and not text, "one line from the gate")
spawn("field_post", 1520, 1200); step()
draw(1520, 1520); check(green() == 2 and white() == 1 + 1 and grey() == 0, "the third corner closes it")
draw(1680, 1200); check(text and text:find("cross"), "three in a line")
spawn("field_post", 1520, 1520); spawn("field_post", 1200, 1520); step()
draw(1360, 1100)
check(green() == 2 and white() == 3 + 1 and grey() == 1 and not text, "a fourth edge is split")
for _, l in ipairs(lines) do
	for i, p in ipairs(l.points) do
		check(math.abs(p[2] - p[1] / 100 - 3) < 0.01, "the lines follow the ground")
		check(i == 1 or (p[1] - l.points[i - 1][1]) ^ 2 + (p[3] - l.points[i - 1][3]) ^ 2 <= 16.1 ^ 2, "in short steps")
	end
end

gate.state = 2; step()
draw(1360, 1100); check(text and text:find("fallow"), "not while there is a crop in it")
gate.state = 0; step()

-- sharing posts, and overlapping
local shared = State.GetByUnit(State.UnitOf(gate.posts[2]))
local second = spawn("field_gate", 1840, 1200); step()
active, hover = POST, shared.unitID
draw(0, 0); check(green() == 1 and text:find("^Join"), "joining a post is previewed too")
hover = second.unitID
draw(1840, 1520); check(green() == 1 and not text, "but only on a post")
hover = nil
spawn("field_post", 1840, 1520); step()
draw(1360, 1360)
check(red() == 2 + 5 and green() == 0 and text and text:find("overlap"), "red, with the field that is in the way")

-- what it shows is what happens, wherever you click
math.randomseed(5)
local yes, no = 0, 0
for _ = 1, 150 do
	local x, z = math.random(1050, 2100), math.random(1050, 1700)
	draw(x, z)
	local allowed = green() > 0 and not (text and text:find("^Join")) -- (joining is tested below)
	local before = State.Town().nextOid
	w.G.Spring.GiveOrderToUnit(yard.unitID, POST, { x, 0, z, 0 }, {})
	local placed = State.Town().nextOid > before
	check(placed == allowed, "preview says " .. tostring(allowed) .. " but the game says " .. tostring(placed) .. " at " .. x .. "," .. z)
	if placed then
		yes = yes + 1
		for oid = before, State.Town().nextOid - 1 do -- take it away again
			local obj = State.Get(oid)
			if obj and obj.type == "fieldpost" then w.G.Spring.DestroyUnit(obj.unitID) end
		end
	else
		no = no + 1
	end
	step()
end
check(yes > 10 and no > 10, "a fair mix: " .. yes .. " allowed, " .. no .. " refused")

-- a post to place, pointed at one that is there: that one is joined instead
do
	local one = spawn("field_gate", 3200, 1200)
	local a, b = spawn("field_post", 3520, 1200), spawn("field_post", 3520, 1520)
	step()
	local two = spawn("field_gate", 3840, 1200); step()
	active, hover = POST, nil
	-- A click as the engine's gadget handler (gadgets.lua) passes it on. Returns true if it was
	-- taken, so that the engine does nothing with it.
	local owner
	local function press(x, z, button)
		aim = { x, z }
		local taken = true
		if owner then
			env.gadget:MousePress(100, 100, button or 1)
		else
			taken = env.gadget:MousePress(100, 100, button or 1)
			if taken then owner = env.gadget end
		end
		if env.gadget.MouseRelease then -- (the handler is not told otherwise)
			if owner then owner:MouseRelease(100, 100, button or 1) end
			owner = nil
		end
		return taken
	end
	draw(3528 + 6, 1208 - 5)
	check(green() == 1 and text and text:find("^Join this post"), "offers to join it: " .. tostring(text))
	check(not press(3700, 1300) and orders == 0 and active, "a click anywhere else is left to the engine")
	check(not press(3528, 1208, 3) and orders == 0, "and so is the right button")
	shift = true
	check(press(3528 + 6, 1208 - 5) and orders == 1 and active, "a click joins it, and shift keeps the command")
	step(); check(#two.posts == 2 and (two.posts[1] == a.oid or two.posts[2] == a.oid), "it is the new field's now, as well")
	draw(3528, 1208); check(text and text:find("already", 1, true), "not twice: " .. tostring(text))
	check(press(3528, 1208) and orders == 1, "nothing is ordered then")
	draw(3840, 1700); check(green() > 0 and not press(3840, 1700), "and the next post can be placed: the click goes to the engine")
	shift = false
	hover = b.unitID -- pointing at the post itself, with the ground behind it somewhere else
	draw(3600, 1400); check(text and text:find("^Join this post"), "the post counts as well as the ground at its foot")
	check(press(3600, 1400) and orders == 2 and not active, "without shift that is the end of the command")
	step(); check(two.formed and one.formed and #two.posts == 3, "and the new field shares a side with the old")
	hover = nil

	for _, f in ipairs({ one, two }) do f:AssignWorker(State.classes.worker:Begin(f.xyz[1] + 20, 0, f.xyz[3] + 20)) end
	-- nothing is sown while there is a post to place
	active = POST
	env.gadget:Update(); local said = messages; env.gadget:Update()
	check(said == messages, "said once, not every frame")
	step(1800 * 2); check(two.state == 0 and one.state == 0 and two.formed, "still fallow after two minutes")
	active = -w.def.cottage.id; env.gadget:Update()
	step(250); check(two.state == 0, "a few seconds' grace, to pick it up again")
	step(150); check(two.state == 1 and one.state == 1, "and then they are sown, with some other tool in hand")
	active = nil; env.gadget:Update()
	gate.state, gate.fallowTicks = 0, 0 -- (so was the first field, which is needed again)

	w.G.Spring.DestroyUnit(two.unitID); w.G.Spring.DestroyUnit(one.unitID); step()
end

active = POST
do -- chosen from a gate's menu: that field's outline is the one shown, and the one joined
	hover = nil
	local far = spawn("field_gate", 3200, 2400); step()
	env.Spring.SendLuaRulesMsg("indanchor " .. gate.unitID)
	draw(1360, 1100); check(green() == 2 and grey() == 1 and not text, "the first field's, though another is being laid out")
	gate.state = 2; step()
	draw(1360, 1100); check(text and text:find("crop in this field"), "refused, not given to another")
	gate.state = 0; step()
	env.Spring.SendLuaRulesMsg("indanchor " .. far.unitID)
	draw(1360, 1100); check(green() == 1 and grey() == 0 and not text, "one line, from the far gate")
	env.Spring.SendLuaRulesMsg("indanchor 0")
	w.G.Spring.DestroyUnit(far.unitID); step()
end
-- a field still to be built is marked out, whether or not anything is being placed
active = nil
draw(0, 0); check(planned() == 1 and #lines == 1, "one line, from the second gate to its only post: " .. planned())
active = POST
draw(1840, 1700); check(planned() == 0, "not under the preview of the same field")
active = nil
w.G.Spring.DestroyUnit(second.unitID); step()
draw(0, 0); check(#lines == 0, "nothing to show for a field that is all built")
local slow = w.G.GG.ObjectFactory["fieldpost"]:Begin("field_post", 1360, 0, 1100, 0); step()
check(slow and not slow.finished, "a site")
draw(0, 0); check(planned() >= 2 and planned() < 6 and #lines == planned(), "only the edges that will change: " .. planned())
slow.finished = true; gate:TryForm(); step()
draw(0, 0); check(#lines == 0, "gone once it is built")
active = POST

w.G.Spring.DestroyUnit(gate.unitID); step()
draw(1360, 1100); check(text and text:find("place a gate first"), "fields that have gone are forgotten")

-- a coppice's markers are previewed in the same way
do
	local MARKER = -w.def.coppice_marker.id
	active = MARKER
	draw(5000, 3000); check(text and text:find("woodman's shelter first"), "no shelter yet")
	local shelter = State.classes.coppice:Begin("woodmans_shelter", 4900, 0, 3000, 0, true); step()
	local function mark(x, z)
		draw(x, z)
		local allowed = not text
		w.G.Spring.GiveOrderToUnit(yard.unitID, MARKER, { x, 0, z, 0 }, {}); step()
		return allowed
	end
	check(mark(5000, 3000) and mark(5304, 3000) and #State.Get(shelter.areas[1]).markers == 2, "two are placed")
	draw(5304, 3304); check(green() == 2 and white() == 1 and not text, "the third closes it")
	check(mark(5304, 3304) and shelter.formed, "and does")
	-- chosen from the shelter: another is begun. From one of its markers: that one is added to
	env.Spring.SendLuaRulesMsg("indanchor " .. shelter.unitID)
	draw(5000, 3304); check(#lines <= 1 and white() == 0 and not text, "the first of another: " .. #lines)
	env.Spring.SendLuaRulesMsg("indanchor " .. State.UnitOf(State.Get(shelter.areas[1]).markers[1]))
	draw(5000, 3304); check(green() == 2 and grey() == 1 and not text, "a corner more")
	env.Spring.SendLuaRulesMsg("indanchor 0")
	active = nil
	draw(0, 0); check(#lines == 0, "a coppice is not marked out all the time")
	selected = shelter.unitID
	draw(0, 0); check(planned() == 3, "but it is while its shelter is selected")
	selected = State.UnitOf(State.Get(shelter.areas[1]).markers[1])
	draw(0, 0); check(planned() == 3, "or one of its markers")
	selected = yard.unitID
	draw(0, 0); check(planned() == 0, "and not something else")
	active = POST
	local field = spawn("field_gate", 4800, 3100); step()
	draw(5200, 3100); check(text and text:find("inside a coppice"), "a post can't go in it")
end
-- a field that would cover a road is red, with the reason; it is green again when the road is gone (the road's squares come from cmd_roads.lua)
do
	active = POST
	local road = w.G.GG.Roads and w.G.GG.Roads.Lay("footpath", { { 2000, 2000 }, { 2500, 2000 } })
	check(road, "a road to keep fields off"); step()
	local g = spawn("field_gate", 2100, 1800); spawn("field_post", 2420, 1800); step()
	draw(2420, 2120); check(red() >= 1 and green() == 0 and text and text:find("road"), "a field over the road is red and says so: " .. tostring(text))
	check(w.G.GG.ObjectFactory.fieldpost:Begin("field_post", 2420, 0, 2120, 0, true) == nil, "and the synced half agrees")
	draw(2420, 1940); check(green() >= 1 and not text, "a post that leaves the road clear is green")
	w.G.GG.Roads.RemoveId(road); step()
	draw(2420, 2120); check(green() >= 1 and not text, "the road is gone: green again: " .. tostring(text))
	w.G.Spring.DestroyUnit(g.unitID); step()
end
do -- that road was passed on to LuaUI as well, which has no way to ask
	local set, dropped
	for _, p in ipairs(passedOn) do
		if p[1] == "set" then set = p[2]; check(p[3]:find("^%d+ %d+ %d+") ~= nil, "with its squares") elseif p[1] == "drop" then dropped = p[2] end
	end
	check(set and dropped == set, "the road was passed on, and that it had gone")
end
env.gadget:Shutdown()
check(next(actions) == nil, "nothing left after a reload")

print(failed == 0 and "gui_fields: ok" or (failed .. " failed"))
os.exit(failed == 0 and 0 or 1)
