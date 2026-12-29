-- Composite sites: parts chosen from an anchor's build menu, placed by rule, built by a yard.
-- From the repo root:  texlua tests/test_sites.lua
local H = dofile("tests/harness.lua")
local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function truthy(v, msg) if not v then error(msg or "expected truthy", 2) end end

local function started(opts)
	local w = H.New(opts or {})
	w.Start()
	return w, w.G.GG.State
end
local function ofType(State, t)
	local list = {}
	State.ForEach(function(o) if o.type == t then list[#list + 1] = o end end)
	table.sort(list, function(a, b) return a.oid < b.oid end)
	return list
end
local function anchor(w, x, z)
	local State = w.G.GG.State
	return State.classes.producer:Begin("anchormill", x, 0, z, 0, true)
end
-- What the player does, as gui_site_parts.lua does it: says which anchor the part was chosen
-- from, then the engine's placement gives the nearest yard the build order. Returns the new
-- site (nil if refused).
local function send(w, msg)
	for _, g in ipairs(w.gadgets) do
		if g.gadget.RecvLuaMsg and g.gadget:RecvLuaMsg(msg, 0) then return true end
	end
	return false
end
local function nearestYard(State, x, z)
	local best, bestD
	State.ForEach(function(o)
		if o.type == "yard" and o.finished and o.unitID then
			local d = (o.xyz[1] - x) ^ 2 + (o.xyz[3] - z) ^ 2
			if not bestD or d < bestD then best, bestD = o, d end
		end
	end)
	return best
end
local function order(w, State, from, x, z)
	local before = {}
	State.ForEach(function(o) before[o.oid] = true end)
	send(w, "indanchor " .. from.unitID)
	local yard = nearestYard(State, x, z)
	if yard then w.G.Spring.GiveOrderToUnit(yard.unitID, -w.def.mill_shed.id, { x, 0, z, 0 }, {}) end
	send(w, "indanchor 0")
	local site
	State.ForEach(function(o) if not before[o.oid] and o.type == "sitepart" then site = o end end)
	return site
end

test("a part ordered from the anchor is the anchor's, and the yard builds it", function()
	local w, State = started()
	local yard = ofType(State, "yard")[1]
	local mill = anchor(w, 2000, 2000)
	local part = order(w, State, mill, 2100, 2000)
	truthy(part, "placed")
	eq(part.anchorOid, mill.oid)
	eq(part.yardOid, yard.oid, "the yard builds it")
	eq(#yard.sites, 1)
	w.StepUntil(function() return part.finished end, 6000, "built")
	truthy(part:Working(), "and working: its anchor stands")
end)

test("a part too far from its anchor is refused, with the reason", function()
	local w, State = started()
	local mill = anchor(w, 2000, 2000)
	local site = order(w, State, mill, 2000 + 13 * 16, 2000)
	eq(site, nil, "13 squares is too far")
	eq(#ofType(State, "sitepart"), 0, "nothing is left behind")
	truthy(order(w, State, mill, 2000 + 11 * 16, 2000), "11 squares is near enough ")
end)

test("a part belongs to the anchor it was chosen from, not the nearest", function()
	local w, State = started()
	local near = anchor(w, 2000, 2000)
	local far = anchor(w, 2250, 2000)
	local part = order(w, State, far, 2100, 2000) -- 100 from `near`, 150 from `far`: allowed by both
	eq(part.anchorOid, far.oid, "nearer `near`, but it was chosen from `far`")
	local second = order(w, State, near, 2000, 2100)
	eq(second.anchorOid, near.oid)
end)

test("the nearest yard builds it", function()
	local w, State = started()
	local mill = anchor(w, 3000, 3000)
	local yard2 = State.classes.yard:Begin("log_buildersyard", 3200, 0, 3000, 0, true)
	local part = order(w, State, mill, 3100, 3000)
	eq(part.yardOid, yard2.oid)
end)

test("with no yard there is no one to build it: refused", function()
	local w, State = started()
	local mill = anchor(w, 2000, 2000)
	for _, y in ipairs(ofType(State, "yard")) do w.G.Spring.DestroyUnit(y.unitID) end
	eq(order(w, State, mill, 2100, 2000), nil)
	eq(#ofType(State, "sitepart"), 0)
end)

test("placed some other way, a part goes to the nearest anchor of its kind, or is refused", function()
	local w, State = started()
	local SitePart = State.classes.sitepart
	eq(SitePart:Begin("mill_shed", 2100, 0, 2000, 0, true), nil, "no mill at all")
	local a = anchor(w, 2000, 2000)
	local b = anchor(w, 2600, 2000)
	local part = SitePart:Begin("mill_shed", 2500, 0, 2000, 0, true)
	eq(part.anchorOid, b.oid, "the nearer")
	eq(SitePart:Begin("mill_shed", 2300, 0, 3000, 0, true), nil, "but not out of range of both")
	local mill_not_anchor = State.classes.producer:Begin("mill", 1000, 0, 2500, 0, true)
	eq(SitePart:Begin("mill_shed", 1050, 0, 2500, 0, true), nil, "an ordinary mill is not an anchor")
end)

test("if the anchor is lost its parts stay but stop working", function()
	local w, State = started()
	local mill = anchor(w, 2000, 2000)
	local part = order(w, State, mill, 2100, 2000)
	w.StepUntil(function() return part.finished end, 6000, "built")
	truthy(part:Working())
	w.G.Spring.DestroyUnit(mill.unitID)
	truthy(State.Get(part.oid), "the part is still there")
	truthy(part.unitID and w.units[part.unitID], "and its unit")
	eq(part:Working(), false)
	local text = table.concat(part:InfoLines(), "\n")
	truthy(text:find("idle: its"), text)
end)

test("a saved game keeps the part's anchor", function()
	local w, State = started()
	local mill = anchor(w, 2000, 2000)
	local part = order(w, State, mill, 2100, 2000)
	local text = w.G.GG.SaveLoad.Capture()
	truthy(w.G.GG.SaveLoad.Restore(text))
	local again = ofType(State, "sitepart")[1]
	eq(again.anchorOid, mill.oid)
	w.StepUntil(function() return again.finished end, 6000, "and it is still built")
	truthy(again:Working())
end)

test("the anchor chosen is forgotten when the placement ends, and only an anchor of the right kind counts", function()
	local w, State = started()
	local near = anchor(w, 2000, 2000)
	local far = anchor(w, 2250, 2000)
	local yard = ofType(State, "yard")[1]
	local give = w.G.Spring.GiveOrderToUnit
	local function place(x)
		give(yard.unitID, -w.def.mill_shed.id, { x, 0, 2000, 0 }, {})
		local list = ofType(State, "sitepart")
		return list[#list]
	end
	send(w, "indanchor " .. far.unitID)
	eq(place(2100).anchorOid, far.oid, "chosen from the far one")
	send(w, "indanchor 0")
	eq(place(2116).anchorOid, near.oid, "chosen from none: the nearest")
	send(w, "indanchor " .. yard.unitID) -- not an anchor
	eq(place(2132).anchorOid, near.oid, "a yard is not the anchor of a mill shed")
	send(w, "indanchor 99999") -- not a unit
	send(w, "indanchor garbage")
	eq(place(2148).anchorOid, near.oid)
end)

print(("sites: %d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
