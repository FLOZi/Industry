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

for _, folk in ipairs({ 4, 10 }) do
	test("one site: " .. folk .. " workers, up to 5 (never the porter) work on it", function()
		local w, State, yard = started(folk)
		w.Step(30)
		local s = site(w, yard, "mill", 1500, 1000)
		truthy(s, "site placed")
		local peak = 0
		for _ = 1, 60 do w.Step(10); peak = math.max(peak, busy(yard)) end
		eq(peak, math.min(folk - 1, 5), "workers busy at once, at most")
	end)
end

test("two sites share ten workers: all but the porter are busy", function()
	local w, State, yard = started(10)
	w.Step(30)
	truthy(site(w, yard, "mill", 1500, 1000)); truthy(site(w, yard, "cottage", 1000, 1500))
	local peak = 0
	for _ = 1, 60 do w.Step(10); peak = math.max(peak, busy(yard)) end
	eq(peak, 9)
end)

print(passed .. " passed, " .. failed .. " failed")
