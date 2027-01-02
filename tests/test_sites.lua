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
	eq(part:Anchor().oid, mill.oid)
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
	eq(part:Anchor().oid, far.oid, "nearer `near`, but it was chosen from `far`")
	local second = order(w, State, near, 2000, 2100)
	eq(second:Anchor().oid, near.oid)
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
	eq(part:Anchor().oid, b.oid, "the nearer")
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
	eq(again:Anchor().oid, mill.oid)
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
	eq(place(2100):Anchor().oid, far.oid, "chosen from the far one")
	send(w, "indanchor 0")
	eq(place(2032):Anchor().oid, near.oid, "chosen from none: the nearest")
	send(w, "indanchor " .. yard.unitID) -- not an anchor
	eq(place(2048):Anchor().oid, near.oid, "a yard is not the anchor of a mill shed")
	send(w, "indanchor 99999") -- not a unit
	send(w, "indanchor garbage")
	eq(place(2064):Anchor().oid, near.oid)
end)

-- The rules themselves (the pure function the preview uses too)
local Rules = dofile("LuaRules/Includes/siterules.lua")
test("max: planned parts count, and the reason names them", function()
	local rules = Rules.FromParams({ partof = "mill", max = "2" }, "Windmill", "Mill Shed")
	eq(rules.max, 2)
	truthy(Rules.Try(rules, { 0, 0 }, 10, 0, 16, { count = 1 }).ok)
	local r = Rules.Try(rules, { 0, 0 }, 10, 0, 16, { count = 2 })
	eq(r.ok, false)
	eq(r.reason, "a Windmill takes 2 Mill Shed at most")
	truthy(Rules.Try(rules, { 0, 0 }, 10, 0, 16, {}).ok, "no count known: not checked")
end)

test("touches: a side along a side of the anchor, not a gap, a corner, or inside", function()
	local rules = Rules.FromParams({ touches = true }, "Windmill", "Mill Shed")
	local ctx = { anchorHalf = { 64, 72 }, partHalf = { 24, 24 } }
	-- anchor middle 0,0: its side is at x = 64, the part's half is 24, so a middle at 88 touches
	truthy(Rules.Try(rules, { 0, 0 }, 88, 0, 16, ctx).ok, "against the east side")
	truthy(Rules.Try(rules, { 0, 0 }, 88, 50, 16, ctx).ok, "slid along it")
	truthy(Rules.Try(rules, { 0, 0 }, -88, 0, 16, ctx).ok, "west")
	truthy(Rules.Try(rules, { 0, 0 }, 0, 96, 16, ctx).ok, "against the south side (72 + 24)")
	eq(Rules.Try(rules, { 0, 0 }, 104, 0, 16, ctx).ok, false, "a square away")
	eq(Rules.Try(rules, { 0, 0 }, 88, 96, 16, ctx).ok, false, "only the corners meet")
	local r = Rules.Try(rules, { 0, 0 }, 20, 0, 16, ctx)
	eq(r.ok, false, "inside it")
	eq(r.reason, "it has to touch the Windmill")
	truthy(Rules.Try(rules, { 0, 0 }, 500, 0, 16, {}).ok, "sizes not known: not checked")
	eq(Rules.FromParams({ touches = "true" }).touches, true, "customParams come as strings")
	eq(Rules.FromParams({}).touches, false)
end)

test("a mill takes only as many sheds as its max, planned ones too", function()
	local w, State = started()
	local mill = anchor(w, 2000, 2000)
	truthy(order(w, State, mill, 2100, 2000))
	truthy(order(w, State, mill, 2100, 2100), "the second, while the first is still a site")
	eq(order(w, State, mill, 2000, 2150), nil, "the third")
	eq(#ofType(State, "sitepart"), 2)
	local other = anchor(w, 2000, 3000)
	truthy(order(w, State, other, 2100, 3000), "another mill has its own")
end)

test("the preview can count them: a part says which unit is its anchor", function()
	local w, State = started()
	local mill = anchor(w, 2000, 2000)
	local part = order(w, State, mill, 2100, 2000)
	eq((w.units[part.unitID].rulesParams or {}).anchorUnit, mill.unitID)
end)

-- Reserved ground
local function maskAround(w, x, z) return w.G.GG.BuildingMask.Get(math.floor(x / 16), math.floor(z / 16)) end
test("an anchor keeps ordinary buildings off the ground round it, and lets it go when it is lost", function()
	local w, State = started()
	local mill = anchor(w, 2000, 2000) -- 4 x 4 of 8 elmos: 32 wide, so 2 squares, and 1 more round it
	w.Step(31)
	eq(maskAround(w, 2000, 2000), 0, "under it")
	eq(maskAround(w, 2000 + 16 + 8, 2000), 0, "the square beyond its side")
	eq(maskAround(w, 2000 + 16 + 16 + 8, 2000), 1, "but not two beyond")
	w.G.Spring.DestroyUnit(mill.unitID)
	w.Step(31)
	eq(maskAround(w, 2000 + 16 + 8, 2000), 1, "open again")
end)

test("loading a game without the anchor lets its ground go, and with it keeps it", function()
	local w, State = started()
	local before = w.G.GG.SaveLoad.Capture()
	local mill = anchor(w, 2000, 2000)
	w.Step(31)
	eq(maskAround(w, 2000 + 24, 2000), 0)
	local with = w.G.GG.SaveLoad.Capture()
	truthy(w.G.GG.SaveLoad.Restore(before))
	w.Step(31)
	eq(maskAround(w, 2000 + 24, 2000), 1, "the loaded game has no mill")
	truthy(w.G.GG.SaveLoad.Restore(with))
	w.Step(31)
	eq(maskAround(w, 2000 + 24, 2000), 0, "and this one has")
end)

test("a part can stand on the ground its anchor reserves, but not on a field", function()
	local w, State = started()
	local mill = anchor(w, 2200, 2000)
	w.Step(31)
	truthy(order(w, State, mill, 2240, 2100), "partly on the square reserved beyond the mill's side")
	w.G.GG.BuildingMask.Claim("field 99", { 140, 141, 140, 141 }, { 125, 125, 126, 126 }, { bars = { "normal" }, gives = { "field" } })
	eq(order(w, State, mill, 2256, 2000), nil, "on a field (it is in range of the mill: 56 elmos)")
	truthy(order(w, State, mill, 2330, 2000), "and off it")
end)

test("GG.Sites.Chosen: the chosen anchor of the kind, finished or not, and it is published", function()
	local w, State = started({ buildTime = 600 })
	local Sites = w.G.GG.Sites
	local mill = State.classes.producer:Begin("anchormill", 2000, 0, 2000, 0, false) -- a site, not built
	truthy(mill.unitID and not mill.finished)
	eq(w.gameRules.siteAnchor, 0, "none to start with")
	eq(Sites.Chosen("anchormill"), nil)
	send(w, "indanchor " .. mill.unitID)
	eq(Sites.Chosen("anchormill"), mill, "unfinished, but chosen")
	eq(Sites.Chosen("mill"), nil, "of another kind")
	eq(w.gameRules.siteAnchor, mill.unitID, "published for unsynced code")
	eq(State.classes.sitepart:Begin("mill_shed", 2100, 0, 2000, 0, true), nil, "but a part of ours needs it finished")
	send(w, "indanchor 0")
	eq(Sites.Chosen("anchormill"), nil)
	eq(w.gameRules.siteAnchor, 0)
end)

test("rotation: the rules use the footprint as it is turned", function()
	truthy(Rules.Half(24, 8, 0)[1] == 24 and Rules.Half(24, 8, 1)[1] == 8 and Rules.Half(24, 8, 2)[1] == 24 and Rules.Half(24, 8, 3)[2] == 24)
	local w, State = started()
	local mill = anchor(w, 2000, 2000) -- half 16 each way; the beam is 48 x 16: half 24 x 8
	local yard = ofType(State, "yard")[1]
	local function place(x, z, facing)
		local before = #ofType(State, "sitepart")
		send(w, "indanchor " .. mill.unitID)
		w.G.Spring.GiveOrderToUnit(yard.unitID, -w.def.mill_beam.id, { x, 0, z, facing }, {})
		send(w, "indanchor 0")
		return #ofType(State, "sitepart") > before
	end
	eq(place(2024, 2000, 0), false, "lying east-west, 24 from the middle is inside the mill")
	truthy(place(2040, 2000, 0), "against the east side: 16 + 24")
	eq(place(2040, 2020, 1), false, "turned, it is 8 from the side to its middle: too far out")
	truthy(place(2024, 2020, 1), "turned, against the east side: 16 + 8")
end)

test("water: the depths under a footprint, and the reason it is no good", function()
	local flat = function() return -10 end
	local d = Rules.Depths(flat, 100, 100, { 24, 8 })
	eq(d[1], 10); eq(d[2], 10)
	local slope = function(x) return -(x - 50) / 2 end -- 0 at x = 50, 25 at x = 100, 50 at x = 150
	d = Rules.Depths(slope, 100, 100, { 20, 20 })
	eq(d[1], 15, "shallowest at the near edge"); eq(d[2], 35, "deepest at the far edge")
	eq(Rules.Depths(function() return 30 end, 0, 0, { 8, 8 })[2], 0, "dry land is depth 0")
	eq(Rules.WaterReason(5, 40, { 10, 20 }), nil)
	truthy(Rules.WaterReason(5, 40, { 0, 0 }):find("at least 5 deep"), "dry land")
	truthy(Rules.WaterReason(5, 40, { 3, 20 }):find("at least 5 deep"), "a part dry")
	truthy(Rules.WaterReason(5, 40, { 10, 60 }):find("deeper than 40"), "too deep")
	eq(Rules.WaterReason(nil, nil, { 0, 0 }), nil, "no limits")
	-- the engine's defaults are no limits
	local rules = Rules.FromParams({}, "Windmill", "Waterwheel", { minWaterDepth = -10e6, maxWaterDepth = 10e6 })
	eq(rules.minWaterDepth, nil); eq(rules.maxWaterDepth, nil)
	rules = Rules.FromParams({}, "Windmill", "Waterwheel", { minWaterDepth = 5, maxWaterDepth = 40 })
	eq(rules.minWaterDepth, 5)
end)

test("a part that must stand in water: refused on land and in the deep, with the reason", function()
	local w, State = started()
	local mill = anchor(w, 2200, 2000)
	local yard = ofType(State, "yard")[1]
	w.G.Spring.GetGroundHeight = function(x, z) return x > 2150 and -10 or 20 end -- a stream east of 2150, land to its west
	local function place(x)
		local before = #ofType(State, "sitepart")
		send(w, "indanchor " .. mill.unitID)
		w.G.Spring.GiveOrderToUnit(yard.unitID, -w.def.mill_wheel.id, { x, 0, 2000, 0 }, {})
		send(w, "indanchor 0")
		return #ofType(State, "sitepart") > before
	end
	eq(place(2100), false, "on dry land")
	truthy(place(2300), "in a stream 10 deep")
	w.G.Spring.GetGroundHeight = function() return -60 end
	eq(place(2300), false, "in the deep")
	-- what cmd_deliver says when the engine refuses it
	w.G.Spring.GetGroundHeight = function() return 20 end
	local why = w.G.GG.Sites.WhyBlocked(w.def.mill_wheel.id, 2100, 2000, 0)
	truthy(why and why:find("at least 5 deep"), tostring(why))
	eq(w.G.GG.Sites.WhyBlocked(w.def.cottage.id, 2100, 2000, 0), nil, "a building with no limits has no water reason")
end)

test("every place of work is a site, with its parts; a home is not", function()
	local w, State = started()
	local Sites = w.G.GG.Sites
	local function check()
		local seen = {}
		State.ForEach(function(o)
			if o.type == "works" then
				truthy(o:Anchor() and not seen[o.anchorOid], "one to an anchor, and its anchor stands"); seen[o.anchorOid] = true
				eq(Sites.WorksOf(o:Anchor()), o)
			elseif o.TakesWorkers and o.type ~= "home" and o.unitID then
				truthy(Sites.WorksOf(o), o.type .. " " .. o.oid .. " is of a site")
			elseif o.type == "home" then
				eq(o.worksOid, nil)
			end
		end)
	end
	check()
	local mill = anchor(w, 2000, 2000)
	local a, b = order(w, State, mill, 2100, 2000), order(w, State, mill, 2000, 2100)
	local works = Sites.WorksOf(mill)
	truthy(a and b); eq(#works.parts, 2); eq(works:Count("mill_shed"), 2); eq(works.level, 1)
	truthy(Sites.SameWorks(a, b) and Sites.SameWorks(a, mill) and not Sites.SameWorks(a, ofType(State, "yard")[1]))
	check()
	w.G.Spring.DestroyUnit(a.unitID)
	eq(#works.parts, 1); eq(works.parts[1], b.oid)
	w.G.GG.SaveLoad.Quick("s"); truthy(w.G.GG.SaveLoad.QuickLoad("s")); check()
	mill, b = State.Get(mill.oid), State.Get(b.oid)
	eq(b:Anchor(), mill); eq(#Sites.WorksOf(mill).parts, 1)
	local n = #ofType(State, "works")
	w.G.Spring.DestroyUnit(mill.unitID)
	eq(#ofType(State, "works"), n - 1, "it goes with its anchor"); eq(b:Anchor(), nil); eq(Sites.WorksOf(b), nil)
	w.G.Spring.DestroyUnit(b.unitID) -- and the part can go after it
	check()
end)

test("a site can be let have more than the unitdefs say, and the others do not", function()
	local w, State = started()
	local Sites = w.G.GG.Sites
	local mill, other = anchor(w, 2000, 2000), anchor(w, 3000, 3000)
	local def = w.def.mill_shed
	local function param(o, name) return w.G.Spring.GetUnitRulesParam(o.unitID, name .. def.id) end
	local most = Sites.WorksOf(mill):Rules("mill_shed").max
	eq(order(w, State, mill, 2000 + 13 * 16, 2000), nil, "too far to begin with"); eq(param(mill, "siteWithin"), nil)
	w.Command("works " .. mill.worksOid .. " 6 mill_shed 1")
	truthy(order(w, State, mill, 2000 + 13 * 16, 2000), "not any more")
	eq(order(w, State, mill, 2100, 2000), nil, "but one is the most now")
	eq(param(mill, "siteWithin"), 18); eq(param(mill, "siteMax"), 1); eq(param(other, "siteWithin"), nil)
	eq(Sites.WorksOf(other):Rules("mill_shed").max, most); eq(order(w, State, other, 3000 + 13 * 16, 3000), nil)
	w.G.GG.SaveLoad.Quick("s"); truthy(w.G.GG.SaveLoad.QuickLoad("s"))
	eq(param(State.Get(mill.oid), "siteWithin"), 18, "the UI is told again after a load")
	w.Command("works"); w.Command("works 1 2 nonsense")
end)

test("a part is kept off a road, but not off ground that is barred for some other reason", function()
	local w, State = started()
	local mill = anchor(w, 2000, 2000)
	local function bar(owner) w.G.GG.BuildingMask.Claim(owner, { 131, 132 }, { 125, 125 }, { bars = { "normal" } }) end
	bar("road 1")
	local function place() return State.classes.sitepart:Begin("mill_shed", 2104, 0, 2008, 0, true, mill.oid) end -- (the order is refused before it comes to us: this def has no buildingMask of 0)
	eq(place(), nil, "on the road")
	w.G.GG.BuildingMask.Release("road 1"); bar("site 99")
	truthy(place(), "on reserved ground")
end)

test("after an engine load the outlines are sent again", function()
	local w, State = started()
	local s = State.classes.coppice:Begin("woodmans_shelter", 2000, 0, 2000, 0, true)
	w.Step(60)
	local before = #w.unsynced
	w.Step(60)
	local function plans()
		local n = 0
		for i = before + 1, #w.unsynced do if w.unsynced[i][1] == "FieldPlan" and w.unsynced[i][2] == s.areas[1] then n = n + 1 end end
		return n
	end
	eq(plans(), 0, "not for nothing")
	send(w, "indresync"); w.Step(60)
	eq(plans(), 1)
end)

print(("sites: %d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
