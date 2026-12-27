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
local JOIN = w.G.GG.CustomCommands.GetCmdID("CMD_JOIN_POST")

local actions, read, active, aim, hover = {}, 0, nil, { 0, 0 }, nil
local lines, text, colour, strip -- what was drawn last
local env = setmetatable({
	gadget = {},
	UnitDefNames = w.G.UnitDefNames,
	VFS = { ZIP = 1, Include = function(path) return w.G.VFS.Include(path) end },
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
	Spring = {
		GetActiveCommand = function() if active then return 1, active end return 0 end,
		GetMouseState = function() return 100, 100 end,
		TraceScreenRay = function(_, _, onlyCoords)
			if onlyCoords then return "ground", { aim[1], 0, aim[2] } end
			if hover then return "unit", hover end
			return "ground", { aim[1], 0, aim[2] }
		end,
		TestBuildOrder = function(...) return w.G.Spring.TestBuildOrder(...) end,
		GetGameRulesParam = function(name) return name == "CMD_JOIN_POST" and JOIN or nil end,
		GetUnitDefID = function(id) return w.units[id].def.id end,
		GetUnitPosition = function(id) return w.G.Spring.GetUnitPosition(id) end,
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
active, hover = JOIN, shared.unitID
draw(0, 0); check(green() == 1 and not text, "joining a post is previewed too")
hover = second.unitID
draw(0, 0); check(#lines == 0, "but only on a post")
hover = nil
draw(0, 0); check(#lines == 0, "not on open ground")
active = POST
spawn("field_post", 1840, 1520); step()
draw(1360, 1360)
check(red() == 2 + 5 and green() == 0 and text and text:find("overlap"), "red, with the field that is in the way")

-- what it shows is what happens, wherever you click
math.randomseed(5)
local yes, no = 0, 0
for _ = 1, 150 do
	local x, z = math.random(1050, 2100), math.random(1050, 1700)
	draw(x, z)
	local allowed = green() > 0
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
env.gadget:Shutdown()
check(next(actions) == nil, "nothing left after a reload")

print(failed == 0 and "gui_fields: ok" or (failed .. " failed"))
os.exit(failed == 0 and 0 or 1)
