-- Claims on ground, and the engine's building mask that comes of them.
-- From the repo root:  texlua tests/test_building_mask.lua
local H = dofile("tests/harness.lua")
local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function started() local w = H.New(); w.Start(); return w, w.G.GG.BuildingMask end
local FIELD = { bars = { "normal" }, gives = { "field" } }

test("a claim sets the engine's mask, and releasing it puts it back", function()
	local w, M = started()
	eq(M.Get(5, 6), 1)
	M.Claim("a", { 5, 5 }, { 6, 7 }, FIELD)
	eq(w.masks["5,6"], 2); eq(w.masks["5,7"], 2); eq(M.Get(5, 6), 2); eq(M.Get(6, 5), 1, "not the wrong way round")
	M.Release("a")
	eq(w.masks["5,6"], 1); eq(w.masks["5,7"], 1); eq(M.Get(5, 6), 1)
	M.Release("a"); M.Release("nobody") -- nothing to do
end)

test("a shared square is freed only when the last claim on it goes", function()
	local w, M = started()
	M.Claim("a", { 1, 2 }, { 1, 1 }, FIELD)
	M.Claim("b", { 2, 3 }, { 1, 1 }, FIELD)
	M.Release("a")
	eq(w.masks["1,1"], 1); eq(w.masks["2,1"], 2)
	M.Release("b")
	eq(w.masks["2,1"], 1)
end)

test("claims of different kinds are combined: any gives it, unless one bars it", function()
	local w, M = started()
	M.Claim("lets", { 4 }, { 4 }, { gives = { "field" } })
	eq(M.Get(4, 4), 3, "ordinary buildings too")
	M.Claim("bars", { 4 }, { 4 }, { bars = { "normal", "field" } })
	eq(M.Get(4, 4), 0, "nothing at all")
	M.Release("bars"); eq(M.Get(4, 4), 3)
	M.Release("lets"); eq(M.Get(4, 4), 1)
end)

test("a new claim takes the place of the old, and never opens a square that is in both", function()
	local w, M = started()
	M.Claim("a", { 1, 2 }, { 1, 1 }, FIELD)
	local set = {}
	local real = w.G.Spring.SetSquareBuildingMask
	w.G.Spring.SetSquareBuildingMask = function(x, z, mask) set[#set + 1] = x .. "=" .. mask; real(x, z, mask) end
	M.Claim("a", { 2, 3 }, { 1, 1 }, FIELD)
	eq(table.concat(set, " "), "1=1 3=2")
	M.Release("a")
	eq(M.Get(2, 1), 1); eq(M.Get(3, 1), 1)
end)

test("squares off the map, or listed twice, do no harm", function()
	local w, M = started()
	M.Claim("a", { -1, 512, 0, 0 }, { 0, 0, 0, 0 }, FIELD) -- (the stub fails if one is off the map)
	eq(M.Get(0, 0), 2)
	M.Release("a"); eq(M.Get(0, 0), 1)
end)

test("a misspelt kind is an error, and claims nothing", function()
	local w, M = started()
	eq(pcall(M.Claim, "a", { 1 }, { 1 }, { bars = { "nromal" } }), false)
	eq(M.Get(1, 1), 1)
end)

test("BarredExcept: is normal barred by a claim whose owner does not begin with the prefix (who barred it, which Get cannot say)", function()
	local w, M = started()
	eq(M.BarredExcept(3, 3, "road "), false, "nobody's square")
	M.Claim("road 1", { 3, 4 }, { 3, 3 }, { bars = { "normal" } })
	eq(M.Get(3, 3), 0); eq(M.BarredExcept(3, 3, "road "), false, "only a road bars it")
	M.Claim("field 2", { 4, 5 }, { 3, 3 }, { bars = { "normal" }, gives = { "field" } })
	eq(M.BarredExcept(3, 3, "road "), false); eq(M.BarredExcept(4, 3, "road "), true, "a field on a road's square"); eq(M.BarredExcept(5, 3, "road "), true)
	M.Claim("field 2", { 5 }, { 3 }, { bars = { "normal" } }) -- the field moves off the road's square
	eq(M.BarredExcept(4, 3, "road "), false, "a new claim takes the old one's place")
	M.Claim("road 1", { 3, 4 }, { 3, 3 }, { bars = { "normal" } }) -- the same owner again, the same squares: still its own
	eq(M.BarredExcept(4, 3, "road "), false); eq(M.BarredExcept(4, 3, "field "), true)
	M.Claim("lets 1", { 3 }, { 3 }, { gives = { "field" } })
	eq(M.BarredExcept(3, 3, "road "), false, "a claim that only gives bars nothing")
	M.Release("road 1"); eq(M.BarredExcept(3, 3, "field "), false); eq(M.Get(3, 3), 3)
	M.Release("field 2"); M.Release("lets 1")
	eq(M.BarredExcept(5, 3, "road "), false)
end)

test("BarredBy: the other way round; and a list of prefixes for BarredExcept", function()
	local w, M = started()
	eq(M.BarredBy(3, 3, "road "), false, "nobody's square")
	M.Claim("road 1", { 3 }, { 3 }, { bars = { "normal" } })
	M.Claim("coppice 2", { 3, 4 }, { 3, 3 }, { bars = { "normal" } })
	M.Claim("lets 1", { 5 }, { 3 }, { gives = { "field" } })
	eq(M.BarredBy(3, 3, "road "), true); eq(M.BarredBy(4, 3, "road "), false, "a coppice's square is not a road's")
	eq(M.BarredBy(4, 3, "coppice "), true); eq(M.BarredBy(5, 3, "lets "), false, "a claim that only gives bars nothing")
	eq(M.BarredBy(3, 3, { "coppice ", "road " }), true, "a list: any of them")
	eq(M.BarredExcept(3, 3, { "road ", "coppice " }), false, "both are in the list: nothing else bars it")
	eq(M.BarredExcept(4, 3, { "road ", "claypit " }), true, "a coppice is not in this list")
	M.Claim("field 3", { 3 }, { 3 }, { bars = { "normal" } })
	eq(M.BarredExcept(3, 3, { "road ", "coppice " }), true, "and a field on the same square still bars it")
	M.Release("field 3"); eq(M.BarredExcept(3, 3, { "road ", "coppice " }), false)
	M.Release("road 1"); M.Release("coppice 2"); M.Release("lets 1")
end)

test("nothing else sets the mask", function()
	local p = io.popen("grep -l 'Spring.SetSquareBuildingMask(' -r LuaRules Scripts")
	eq(p:read("*a"), "LuaRules/Gadgets/api_building_mask.lua\n"); p:close()
end)

print(("building_mask: %d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
