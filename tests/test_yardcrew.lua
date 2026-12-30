-- How many of the yard's workers work on its sites at once.
-- From the repo root:  texlua tests/test_yardcrew.lua
local H = dofile("tests/harness.lua")
local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function truthy(v, msg) if not v then error(msg or "expected truthy", 2) end end

local function started(folk)
	local w = H.New({ capacity = 1 }); w.Start()
	local State = w.G.GG.State
	local yard
	State.ForEach(function(o) if o.type == "yard" then yard = o end end)
	local oids = {}
	for oid in pairs(yard.workers) do oids[#oids + 1] = oid end
	table.sort(oids)
	for i = folk + 1, #oids do w.G.Spring.DestroyUnit(State.Get(oids[i]).unitID) end
	yard.resources.bricks, yard.resources.timber = 100, 100
	return w, State, yard
end
local function site(w, yard, name, x, z)
	local ud = w.G.UnitDefNames[name]
	w.G.Spring.GiveOrderToUnit(yard.unitID, -ud.id, { x, 0, z, 0 }, {})
	local found
	w.G.GG.State.ForEach(function(o) if o.defName == name and o.yardOid == yard.oid then found = o end end)
	return found
end
local function busy(yard)
	local n = 0
	for oid in pairs(yard.workers) do if not yard.idleWorkers[oid] and oid ~= yard.porterOid then n = n + 1 end end
	return n
end

test("a site's crew is a property of its footprint: 1 for a post up to 9, never more", function()
	local w, State, yard = started(10)
	local Building = State.classes.building
	local function limit(defName)
		local b = Building:Begin(defName, 1000, 0, 1000, 0, true)
		return b:BuilderLimit()
	end
	eq(limit("field_post"), 1, "1x1")
	eq(limit("test"), 2, "2x2")
	eq(limit("field_gate"), 3, "3x3")
	eq(limit("cottage"), 5, "6x3")
	eq(limit("bigsite"), 9, "9x9")
	eq(limit("log_buildersyard"), 7, "7x7")
	eq(limit("crewsite"), 3, "customParams.maxBuilders overrides the footprint")
	local b = Building:Begin("bigsite", 1000, 0, 1000, 0, true)
	b.maxBuilders = 20
	eq(b:BuilderLimit(), 9, "an override is held to 9 too")
	b.maxBuilders = 4
	eq(b:BuilderLimit(), 4, "and an object's own wins")
end)

-- most at work on one site at once
local function peakOn(w, yard, name, x, z, steps)
	local s = site(w, yard, name, x, z)
	truthy(s, "site placed")
	local peak = 0
	for _ = 1, steps or 60 do w.Step(10); peak = math.max(peak, busy(yard)) end
	return peak, s
end

for _, folk in ipairs({ 4, 10 }) do
	test("one big site: " .. folk .. " workers, up to 9 (never the porter) work on it", function()
		local w, State, yard = started(folk)
		w.Step(30)
		local peak, s = peakOn(w, yard, "bigsite", 1500, 1000)
		eq(s:BuilderLimit(), 9)
		eq(peak, math.min(folk - 1, 9), "workers busy at once, at most")
	end)
end

test("a small site takes only as many as it is worth: a 2x2 two, a customParams crew of 3 three", function()
	local w, State, yard = started(10)
	w.Step(30)
	eq((peakOn(w, yard, "test", 1500, 1000)), 2)
	local w2, _, yard2 = started(10)
	w2.Step(30)
	eq((peakOn(w2, yard2, "crewsite", 1500, 1000)), 3)
end)

test("two sites share ten workers: all but the porter are busy", function()
	local w, State, yard = started(10)
	w.Step(30)
	truthy(site(w, yard, "bigsite", 1500, 1000)); truthy(site(w, yard, "cottage", 1000, 1500))
	local peak = 0
	for _ = 1, 60 do w.Step(10); peak = math.max(peak, busy(yard)) end
	eq(peak, 9)
end)

print(passed .. " passed, " .. failed .. " failed")
