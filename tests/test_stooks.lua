-- Sheaves and stooks behind the reapers (LuaRules/Includes/stooks.lua), with the real field.
-- From the repo root:  texlua tests/test_stooks.lua
local H = dofile("tests/harness.lua")
local F = dofile("LuaRules/Includes/fieldshape.lua")
local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function truthy(v, msg) if not v then error(msg or "expected truthy", 2) end end

local function Field(w, points, workers)
	local gate
	for i, p in ipairs(points) do
		local obj = w.G.GG.ObjectFactory[i == 1 and "postfield" or "fieldpost"]:Begin(i == 1 and "field_gate" or "field_post", p[1], 0, p[2], 0, true)
		gate = gate or obj
	end
	for _ = 1, workers do gate:AssignWorker(w.G.GG.State.classes.worker:Begin(points[1][1] + 20, 0, points[1][2] + 20)) end
	w.Step(20)
	return gate
end
-- what stands there: lying sheaves, stooks, sheaves in stooks
local function Seen(w)
	local lying, stooks, inThem = {}, {}, 0
	for _, f in pairs(w.features) do
		local name = w.G.FeatureDefs[f.def].name
		if name == "sheaf_wheat" then lying[#lying + 1] = f end
		local many = tonumber(name:match("^stook_wheat_(%d+)$"))
		if many then stooks[#stooks + 1] = f; inThem = inThem + many end
	end
	return lying, stooks, inThem
end
local SHAPE = { { 1200, 1200 }, { 1520, 1200 }, { 1600, 1400 }, { 1520, 1520 }, { 1200, 1520 } }
local function Ripe(workers)
	local w = H.New({ capacity = 1 }); w.Start()
	local gate = Field(w, SHAPE, workers or 3)
	truthy(gate.formed)
	gate:StartCrop(99.9)
	w.StepUntil(function() return gate.state == 3 end, 3000, "ripe")
	return w, gate
end
local function Done(gate) local d, n = 0, 0; for _, f in ipairs(gate.furrows) do d, n = d + f.done, n + f.length end; return d / n end

test("sheaves lie only where it is cut, and stand in stooks when all of a patch is", function()
	local w, gate = Ripe()
	eq(#Seen(w), 0, "nothing yet")
	w.StepUntil(function() return Done(gate) > 0.5 end, 60000, "half cut")
	local lying, stooks, inThem = Seen(w)
	truthy(#lying > 5 and #stooks > 3, #lying .. " lie, " .. #stooks .. " stooks")
	for _, s in ipairs(lying) do
		local cut = false
		for _, f in ipairs(gate.furrows) do
			local dx, dz = (f.x2 - f.x1) / f.length, (f.z2 - f.z1) / f.length
			local at, off = (s.x - f.x1) * dx + (s.z - f.z1) * dz, math.abs((s.x - f.x1) * dz - (s.z - f.z1) * dx)
			if off < 1 and at >= 0 and at <= f.done then cut = true end
		end
		truthy(cut, "a sheaf in the standing corn")
	end
	-- one for every 13 elmos or so that has been cut
	local long = 0; for _, f in ipairs(gate.furrows) do long = long + f.done end
	truthy(math.abs((#lying + inThem) / (long / 13) - 1) < 0.25, (#lying + inThem) .. " sheaves for " .. long .. " elmos")
end)

local function Cut()
	local w, gate = Ripe()
	w.StepUntil(function() return gate.state == 0 end, 90000, "all cut")
	gate.fallowTicks = -1e6
	w.Step(900)
	return w, gate
end
test("after the harvest they stand all over the field, in stooks alone", function()
	local w, gate = Cut()
	gate.resources.wheat = gate:Capacity("wheat")
	local lying, stooks = Seen(w)
	eq(#lying, 0, "none still lie")
	local area = F.Area(gate.outline)
	truthy(#stooks > area / 48 / 44 * 0.55 and #stooks < area / 48 / 44 * 1.2, #stooks .. " stooks on " .. area / 48 / 44 .. " patches")
	for _, s in ipairs(stooks) do truthy(F.Contains(gate.outline, s.x, s.z) and not s.blocking, "in the field") end
end)

test("they go as the wheat does, those nearest the gate first, and never come back", function()
	local w, gate = Cut()
	local all = gate:Capacity("wheat")
	local _, _, before = Seen(w)
	gate.resources.wheat = math.floor(all / 2); w.Step(1500)
	local _, stooks, half = Seen(w)
	local _, full = nil, 0
	truthy(half < before and half > 0, before .. " then " .. half)
	local nearest = math.huge
	for _, s in ipairs(stooks) do nearest = math.min(nearest, (s.x - 1200) ^ 2 + (s.z - 1200) ^ 2) end
	truthy(nearest > 100 ^ 2, "the near ones went first: " .. math.sqrt(nearest))
	gate.resources.wheat = all; w.Step(600)
	local _, _, again = Seen(w); eq(again, half)
	gate.resources.wheat = 0; w.Step(3000)
	local _, _, none = Seen(w); eq(none, 0)
end)

test("the sowers clear what is left, and a new field has none", function()
	local w, gate = Cut()
	gate.resources.wheat = gate:Capacity("wheat"); w.Step(30)
	gate.fallowTicks = 1000
	w.StepUntil(function() return gate.state == 1 and Done(gate) > 0.3 end, 60000, "sowing")
	local _, _, some = Seen(w); truthy(some > 0, "not all at once")
	w.StepUntil(function() return gate.state == 2 end, 90000, "sown")
	w.Step(20)
	local _, _, none = Seen(w); eq(none, 0)
	w = H.New({ capacity = 1 }); w.Start()
	gate = Field(w, SHAPE, 0); gate.resources.wheat = 10; w.Step(60)
	_, _, none = Seen(w); eq(none, 0, "it was never cut")
end)

test("the same after a load, in the middle of it and after it; and they go with the field", function()
	local w, gate = Ripe()
	w.StepUntil(function() return Done(gate) > 0.5 end, 60000, "half cut")
	local lying, stooks = Seen(w)
	local text = w.G.GG.SaveLoad.Capture()
	w.Step(3000)
	truthy(w.G.GG.SaveLoad.Restore(text)); w.Step(20)
	local lying2, stooks2 = Seen(w)
	truthy(math.abs(#stooks2 - #stooks) <= 3 and #lying2 <= #lying + 2 and #stooks2 > 0, #stooks2 .. " of " .. #stooks .. " stooks, " .. #lying2 .. " of " .. #lying .. " sheaves")
	gate = w.G.GG.State.Get(gate.oid)
	w.G.Spring.DestroyUnit(gate.unitID); w.Step(30)
	lying, stooks = Seen(w); eq(#lying + #stooks, 0, "gone with its gate")
end)

print(string.format("stooks: %d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
