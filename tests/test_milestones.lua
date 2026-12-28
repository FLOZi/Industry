-- texlua tests/test_milestones.lua
-- The mile markers: the names of towns, the one where newcomers arrive, and what is written on it
local H = dofile("tests/harness.lua")
local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function truthy(v, msg) if not v then error(msg or "expected truthy", 2) end end

local function started(opts)
	local w = H.New(opts)
	w.Start()
	w.Step(100)
	return w, w.G.GG.State
end
local function markers(State)
	local list = {}
	State.ForEach(function(o) if o.type == "milestone" then list[#list + 1] = o end end)
	table.sort(list, function(a, b) return a.oid < b.oid end)
	return list
end
local function towns(o) return { o.left[1], o.left[2], o.right[1], o.right[2] } end
local function text(w, o) return w.units[o.unitID].rulesParams.milestone end

test("one stands by the arrival point, and only one", function()
	local w, State = started()
	w.Step(400)
	local list = markers(State)
	eq(#list, 1)
	truthy(list[1].atArrivals)
	local x, z = w.G.GG.Arrivals.Point()
	local u = w.units[list[1].unitID]
	truthy(math.abs(u.x - x) <= 16 and math.abs(u.z - z) <= 80, "close by it")
	truthy(math.abs(u.x - x) + math.abs(u.z - z) > 24, "but not on it")
end)

test("it moves over if that ground is taken", function()
	local w0, S0 = started()
	local u0 = w0.units[markers(S0)[1].unitID]
	local w = H.New()
	local sx, sz = math.floor(u0.x / 16), math.floor(u0.z / 16)
	for x = sx - 1, sx + 1 do for z = sz - 1, sz + 1 do w.masks[("%d,%d"):format(x, z)] = 0 end end
	w.Start(); w.Step(100)
	local u = w.units[markers(w.G.GG.State)[1].unitID]
	truthy(math.abs(u.x - u0.x) > 16 or math.abs(u.z - u0.z) > 16)
	truthy(math.abs(u.x - u0.x) <= 48 and math.abs(u.z - u0.z) <= 48)
end)

test("five different towns, the nearer first, no letter doubled in the join", function()
	for _ = 1, 20 do
		local w, State = started()
		local o = markers(State)[1]
		local seen = { [o.place] = true }
		for _, t in ipairs(towns(o)) do truthy(not seen[t.name], t.name .. " twice"); seen[t.name] = true end
		truthy(o.left[1].quarters < o.left[2].quarters and o.right[1].quarters < o.right[2].quarters)
		truthy(not seen.Oulley and not seen.Denden, "a bad join")
		eq(w.G.GG.Milestones.Place(), o.place)
	end
end)

test("another marker is in the same town, with other neighbours", function()
	local w, State = started()
	w.Command("spawn milestone 1500 1000")
	w.Step(100)
	local a, b = markers(State)[1], markers(State)[2]
	eq(a.place, b.place)
	for _, s in ipairs(towns(a)) do for _, t in ipairs(towns(b)) do truthy(s.name ~= t.name) end end
end)

test("the names are saved with the game", function()
	local w, State = started()
	local before = text(w, markers(State)[1])
	truthy(w.G.GG.SaveLoad.Restore(w.G.GG.SaveLoad.Capture()))
	w.Step(400)
	local list = markers(State)
	eq(#list, 1)
	eq(text(w, list[1]), before)
end)

--------------------------------------------------------------------------------
-- What is written on it, by the real unsynced half

local env = setmetatable({
	gadget = {}, UnitDefNames = { milestone = { id = 7 } }, Spring = {}, gl = {}, GL = {},
	gadgetHandler = { IsSyncedCode = function() return false end },
	VFS = { Include = function(path) return dofile(path) end },
}, { __index = _G })
local chunk
if setfenv then chunk = setfenv(assert(loadfile("LuaRules/Gadgets/settlement_milestones.lua")), env)
else chunk = assert(loadfile("LuaRules/Gadgets/settlement_milestones.lua", "t", env)) end
chunk()
local function corners(words)
	local list = {}
	env.gadget.Write(words, function(x, y, z, s, t) list[#list + 1] = { x, y, z, s, t } end)
	return list
end

test("every letter is on the picture, and on its own face of the marker", function()
	for _, words in ipairs({ "Ot|Alby|6|Ripon|28|Elton|7|Oulby|29",
		"Heckmondthwaite|Knottingthwaite|25|Featherthwaite|67|Heckmondheaton|23|Hudderthwaite|66" }) do
		local list = corners(words)
		eq(#list % 4, 0)
		for _, v in ipairs(list) do
			local x, y, z = v[1], v[2], v[3]
			truthy(v[4] >= 0 and v[4] <= 1 and v[5] >= 0 and v[5] <= 1)
			if z == -0.29 then
				truthy(y > 7.86 - .2 and math.sqrt(x * x + math.max(y - 9.9, 0) ^ 2) < 3.03 + .1, ("off the hood at %.2f %.2f"):format(x, y))
			else
				truthy(math.abs(x) > .1 and math.abs(x) < 3.75, "off the side at " .. x)
				truthy(y > 1 and y < 6.2, "off the side at height " .. y)
				-- in front of the side it is on
				truthy(z > 2.65 - math.abs(x) * 2.55 / 3.75, "sunk in the side")
			end
		end
	end
end)

test("a letter for every one in the names it can be given", function()
	local glyphs = dofile("LuaRules/Configs/milestone_letters.lua")
	lowerkeys = function(t) return t end
	Building = { New = function(_, t) return t end }
	local def = dofile("Units/Milestones.lua").milestone
	truthy(def.customParams.object == "milestone")
	local kinds = 0
	for _, list in ipairs(def.customParams.names) do
		for _, part in ipairs(list) do
			kinds = kinds + 1
			for c in part:upper():gmatch(".") do truthy(glyphs[c], "no letter " .. c) end
		end
	end
	truthy(kinds > 40)
end)

print(("milestones: %d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
