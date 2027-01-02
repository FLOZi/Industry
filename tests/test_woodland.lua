-- Coppices: a woodman's shelter, markers round some trees, and a saw pit.
-- From the repo root:  texlua tests/test_woodland.lua
local H = dofile("tests/harness.lua")
local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function truthy(v, msg) if not v then error(msg or "expected truthy", 2) end end

local GAP, GROWING, STANDING, LYING = 0, 1, 2, 3

local function send(w, msg)
	for _, g in ipairs(w.gadgets) do
		if g.gadget.RecvLuaMsg and g.gadget:RecvLuaMsg(msg, 0) then return end
	end
	error("nobody took " .. msg)
end
local function features(w, name)
	local n = 0
	for _, f in pairs(w.features) do if w.G.FeatureDefs[f.def].name:find(name) then n = n + 1 end end
	return n
end
-- (patterns for it)
local GROWN = "^tree_%l+_[mp][ao][tl][ue]" -- mature or pole
local FELLED, YOUNG = "^tree_%l+_felled$", "^tree_%l+_[syg][aor]%l+_%d$" -- sapling, young, growing (and not stool or stump)
-- six map trees in a row, well clear of the yard at 1000, 1000, and one a long way off
local function started(opts)
	opts = opts or {}
	opts.capacity = opts.capacity or 1
	local w = H.New(opts)
	w.Start()
	for i = 1, 6 do w.features[i] = { x = 2000 + i * 40, y = 0, z = 1100, blocking = true, def = 1, heading = i } end
	w.features[7] = { x = 4000, y = 0, z = 4000, blocking = true, def = 1 }
	w.features[8] = { x = 2100, y = 0, z = 1150, blocking = true, def = 2 } -- a rock
	w.G.GG.MapTrees.ReplaceAll()
	local State, yard = w.G.GG.State, nil
	State.ForEach(function(o) if o.type == "yard" then yard = o end end)
	return w, State, yard
end
local function shelter(w, x, z)
	return w.G.GG.State.classes.coppice:Begin("woodmans_shelter", x or 1900, 0, z or 1100, 0, true)
end
-- All the markers of a building with areas, in order
local function markersOf(w, o)
	local list = {}
	for _, oid in ipairs(o.areas) do for _, m in ipairs(w.G.GG.State.Get(oid).markers) do list[#list + 1] = m end end
	return list
end
-- What to choose the next marker from: one that is there, or the building
local function menuOf(w, o)
	local first = markersOf(w, o)[1]
	return first and w.G.GG.State.UnitOf(first) or o.unitID
end
local function mark(w, coppice, x, z, from)
	local yard
	w.G.GG.State.ForEach(function(o) if o.type == "yard" then yard = o end end)
	local before = #markersOf(w, coppice)
	send(w, "indanchor " .. (from or menuOf(w, coppice)))
	w.G.Spring.GiveOrderToUnit(yard.unitID, -w.def.coppice_marker.id, { x, 0, z, 0 }, {})
	send(w, "indanchor 0")
	return #markersOf(w, coppice) > before
end
local function wood(w, coppice, x1, z1, x2, z2)
	coppice:SetFirewood(0) -- all for logs, but in the tests of firewood
	x1, z1, x2, z2 = x1 or 2008, z1 or 1064, x2 or 2264, z2 or 1240
	return mark(w, coppice, x1, z1) and mark(w, coppice, x2, z1) and mark(w, coppice, x2, z2) and mark(w, coppice, x1, z2)
end
local function staff(w, building, n)
	for i = 1, n do
		building:AssignWorker(w.G.GG.State.classes.worker:Begin(building.xyz[1] + 40, 0, building.xyz[3] + 40 + i))
	end
end
local function count(coppice, state) return coppice:Count()[state] end

test("which features are trees: those on the shaders' list, and nothing by guesswork", function()
	local w = started()
	local Is = w.G.GG.Woodland.IsTree
	for _, name in ipairs({ "treetype3", "artMapleBasicLo", "finPine1Lo", "finPine2Lo", "finPineBigHi", "finPineMediumHi", "finPineSmallHi", "finPineTallHi", "finPineVar1Hi", "finPineVar1Lo", "finPineVar2Hi", "finPineVar2Lo",
		"finPineWeird1Hi", "finPineWeird1Lo", "finPineWeird2Hi", "finPineWeird2Lo", "finPineWeird3Hi", "finPineWeird3Lo", "artoakoldlo", "btreeblo-1", "ad0_aleppo_2", "AD0_Aleppo_2", "artoakbighi", "palmetto_1", "coppice_tree", "tree_oak_mature_1", "tree_hazel_pole_2" }) do truthy(Is(name), name) end
	for _, name in ipairs({ "rock3", "farmhouse", "pine_farmhouse", "ad0_bush_2_l", "ad0_bushes_l_1", "artbush1hi", "artBush1Lo", "fence_stake", "tree_oak_sapling_1", "tree_oak_felled", "tree_oak_growing_1", "tree_elm_mature_1" }) do
		truthy(not Is(name), name)
	end
end)

test("markers stand at once, cost nothing, and make the outline; the trees in it are found", function()
	local w, State, yard = started()
	local s = State.classes.coppice:Begin("woodmans_shelter", 1900, 0, 1100, 0) -- not built yet
	local timber = yard:Stock("timber")
	truthy(not s.finished and wood(w, s))
	eq(yard:Stock("timber"), timber); eq(#yard.sites, 0, "nothing for the yard to do")
	truthy(s.formed); eq(count(s, STANDING), 6); truthy(count(s, GAP) > 0, "and room for more")
	for _, t in ipairs(s.trees) do
		truthy(t.x > 2008 and t.x < 2264 and t.z > 1064 and t.z < 1240, "inside")
		for _, o in ipairs(s.trees) do truthy(t == o or (t.x - o.x) ^ 2 + (t.z - o.z) ^ 2 >= (t.state == GAP and 40 or 39) ^ 2, "apart") end
	end
	eq(s:TakesWorkers(), false, "not until it is built")
	w.Step(5); eq(w.G.Spring.TestBuildOrder(w.def.cottage.id, 2136, 0, 1150, 0), 0, "nothing can be built there")
end)

test("where markers may go", function()
	local w, State = started()
	local yard
	State.ForEach(function(o) if o.type == "yard" then yard = o end end)
	w.G.Spring.GiveOrderToUnit(yard.unitID, -w.def.coppice_marker.id, { 1500, 0, 1500, 0 }, {})
	truthy(w.Log("build a woodman's shelter first") == 1)
	local s = shelter(w)
	eq(mark(w, s, 1900 + 41 * 16, 1100), false, "too far off")
	truthy(wood(w, s))
	local field = State.classes.postfield:Begin("field_gate", 1200, 0, 2000, 0, true)
	for _, p in ipairs({ { 1520, 2000 }, { 1520, 2320 }, { 1200, 2320 } }) do
		truthy(State.classes.fieldpost:Begin("field_post", p[1], 0, p[2], 0, true), "a post goes to the field and not the coppice")
	end
	truthy(field.formed)
	local other = shelter(w, 1400, 1800)
	eq(mark(w, other, 1360, 2160), false, "in a field, though it is the first")
	truthy(w.Log("inside a field") == 1)
	truthy(mark(w, other, 1100, 1900) and mark(w, other, 1700, 1900))
	eq(mark(w, other, 1400, 2500), false, "over a field"); truthy(w.Log("overlap a field") == 1)
	eq(mark(w, other, 2136, 1150), false, "in the other coppice"); truthy(w.Log("inside another coppice") == 1)
	-- and a field may not go over a coppice
	local gate = State.classes.postfield:Begin("field_gate", 1960, 0, 1032, 0, true)
	State.classes.fieldpost:Begin("field_post", 2320, 0, 1032, 0, true)
	eq(State.classes.fieldpost:Begin("field_post", 2320, 0, 1300, 0, true), nil, "over the coppice")
	truthy(not gate.formed and w.Log("overlap a coppice") == 1)
end)

test("trees are felled, the logs carried home, and they grow again, one here and one there", function()
	local w, State = started()
	local s = shelter(w)
	truthy(wood(w, s)); staff(w, s, 2)
	local gaps = count(s, GAP)
	w.StepUntil(function() return s:Stock("logs") >= 3 end, 6000, "logs")
	local last, axe, logs = {}, 0, 0
	for _, m in ipairs(w.unsynced) do
		if m[1] == "FolkCarry" then
			if m[3] == "axe" then axe = axe + 1 end
			if m[3] == "logs" then logs = logs + 1; truthy(last[m[2]] ~= "axe", "the axe is put down first") end
			last[m[2]] = m[3]
		end
	end
	truthy(axe > 0 and logs > 0, "seen with an axe, and then with the logs")
	truthy(features(w, GROWN) < 7, "a tree has gone from the map")
	truthy(features(w, FELLED) + features(w, YOUNG) >= 1)
	w.StepUntil(function() return count(s, GAP) < gaps end, 1000, "some to be planted")
	w.Step(20000)
	eq(s:Stock("logs"), 8, "full, and no more"); eq(s:Capacity("logs"), 8)
	w.StepUntil(function() return count(s, GROWING) + count(s, GAP) == 0 end, 20000, "all grown")
	local lying = count(s, LYING) -- felled, and no room for the last of the logs
	truthy(lying <= 2); eq(count(s, STANDING), 6 + gaps - lying)
	eq(features(w, GROWN), 7 + gaps - lying); eq(features(w, FELLED), lying); eq(features(w, YOUNG), 0)
	for oid in pairs(s.workers) do eq(State.Get(oid):Stock("logs"), 0) end
	-- all felled at about the same time, they do not come back at the same time
	local needs = {}
	for _, t in ipairs(s.trees) do needs[t.needs] = true; truthy(t.needs == 0 or (t.needs > 500 and t.needs < 940)) end
	local kinds = 0
	for _ in pairs(needs) do kinds = kinds + 1 end
	truthy(kinds > 3)
end)

test("a tree gives three loads, no more and no fewer", function()
	local w, State = started()
	local s = shelter(w)
	truthy(wood(w, s))
	for _, t in ipairs(s.trees) do if t.state == GAP then t.lost = true end end
	s.stores.logs = 1000; staff(w, s, 3)
	w.StepUntil(function() return count(s, GROWING) == 6 end, 30000, "all felled")
	w.StepUntil(function() return next(s.idleWorkers) and s.workerCount == 3 and s:Stock("logs") == 18 end, 3000, "all home")
end)

local STOOL, POLES = "^tree_%l+_stool_%d$", "^tree_%l+_coppice_%d$"
local function forFirewood(s) local n = 0; for _, t in ipairs(s.trees) do if t.firewood then n = n + 1 end end; return n end

test("how many trees are for firewood is set in quarters, and always the same ones", function()
	local w, State = started()
	local s = shelter(w)
	eq(s.firewood, 1, "a quarter to start with")
	truthy(wood(w, s)); eq(forFirewood(s), 0)
	local function which() local t = {}; for i, tree in ipairs(s.trees) do t[i] = tree.firewood and "f" or "-" end; return table.concat(t) end
	send(w, "indfirewood " .. s.unitID .. " 2"); eq(forFirewood(s), 3)
	eq(w.G.Spring.GetUnitRulesParam(s.unitID, "firewoodShare"), 2)
	local half = which()
	send(w, "indfirewood " .. s.unitID .. " 4"); eq(forFirewood(s), 6)
	send(w, "indfirewood " .. s.unitID .. " 2"); eq(which(), half)
	send(w, "indfirewood 99999 2")
	truthy(table.concat(s:InfoLines(), "\n"):find("3 of them for firewood"))
end)

test("all for firewood: felled once, then cut again and again from the stool", function()
	local w, State = started()
	local s = shelter(w)
	truthy(wood(w, s)); s:SetFirewood(4)
	for _, t in ipairs(s.trees) do if t.state == GAP then t.lost = true end end
	s.stores.firewood = 1000; staff(w, s, 3)
	w.StepUntil(function() return count(s, GROWING) == 6 end, 30000, "all felled")
	w.StepUntil(function() return s:Stock("firewood") == 6 * 3 * 1 * w.G.GG.Goods.Load(5, "firewood") end, 3000, "three loads from each")
	eq(s:Stock("logs"), 0)
	for _, t in ipairs(s.trees) do truthy(t.lost or t.coppiced and t.needs < 640, "sooner than a tall tree") end
	truthy(features(w, STOOL) > 0 or features(w, "_shoots_") > 0)
	w.StepUntil(function() return s:Stock("firewood") >= 60 end, 30000, "cut again")
	for _, t in ipairs(s.trees) do truthy(t.lost or t.coppiced) end
end)

test("some of each; and a change is made as each tree is next cut", function()
	local w, State = started()
	local s = shelter(w)
	truthy(wood(w, s)); s:SetFirewood(2)
	for _, t in ipairs(s.trees) do if t.state == GAP then t.lost = true end end
	s.stores.firewood, s.stores.logs = 1000, 1000; staff(w, s, 3)
	w.StepUntil(function() return count(s, GROWING) == 6 end, 30000, "all felled"); w.Step(600)
	eq(s:Stock("logs"), 9); eq(s:Stock("firewood"), 18)
	local tall, poles = 0, 0
	for _, t in ipairs(s.trees) do if t.coppiced then poles = poles + 1 elseif not t.lost then tall = tall + 1 end end
	eq(tall, 3); eq(poles, 3)
	s:SetFirewood(0)
	for _, t in ipairs(s.trees) do if t.coppiced then poles = poles - 1 end end
	eq(poles, 0, "they are as they were for now")
	w.Command("trees grow")
	w.StepUntil(function() for _, t in ipairs(s.trees) do if t.coppiced then return false end end return true end, 30000, "tall trees again")
	w.StepUntil(function() return s:Stock("firewood") == 36 end, 3000, "the poles were cut for firewood that once")
end)

test("poles that are to be tall trees are left to grow on, if there is no room for the firewood", function()
	local w, State = started()
	local s = shelter(w)
	truthy(wood(w, s)); s:SetFirewood(4); staff(w, s, 3); s.stores.firewood = 1000
	w.StepUntil(function() return features(w, "_shoots_") >= 3 end, 30000, "shoots")
	s.stores.firewood = 0
	w.Command("trees grow"); w.Step(11)
	truthy(features(w, POLES) > 0)
	s:SetFirewood(0)
	w.StepUntil(function() return s:Stock("logs") >= 3 end, 60000, "logs all the same")
end)

test("a coppice in poles is as it was after a load, and is let go as trees", function()
	local w, State = started()
	local s = shelter(w)
	truthy(wood(w, s)); s:SetFirewood(3); staff(w, s, 3); s.stores.firewood = 1000
	w.StepUntil(function() return features(w, "_shoots_") > 0 end, 30000, "shoots")
	w.Command("trees grow"); w.Step(11); truthy(features(w, POLES) > 0)
	local function look() local l = {}; for _, f in pairs(w.features) do l[#l + 1] = ("%s %d %d"):format(w.G.FeatureDefs[f.def].name, f.x, f.z) end; table.sort(l); return table.concat(l, "\n") end
	local text, was = w.G.GG.SaveLoad.Capture(), look()
	w.Step(3000)
	truthy(w.G.GG.SaveLoad.Restore(text)); w.G.GG.Woodland.Check(); eq(look(), was)
	State.ForEach(function(o) if o.type == "coppice" then s = o end end)
	eq(s.firewood, 3)
	w.G.Spring.DestroyUnit(s.unitID); w.Step(5)
	eq(features(w, POLES) + features(w, STOOL) + features(w, "_shoots_") + features(w, "_regrown_"), 0, "nothing but trees left standing")
end)

test("logs go to the coppice's own saw pit, and the porter fetches the timber", function()
	local w, State, yard = started()
	local s = shelter(w)
	local pit = State.classes.workpart:Begin("saw_pit", 1900, 0, 1230, 0, true)
	truthy(pit); eq(pit:Anchor().oid, s.oid); eq(pit.recipe.output, "timber")
	local near = shelter(w, 1700, 1230) -- another coppice's, just as near
	near.resources.logs = 8
	staff(w, pit, 2); w.Step(1500)
	eq(pit:Stock("timber"), 0, "not from the neighbour's"); eq(near:Stock("logs"), 8)
	yard.resources.timber = 0
	truthy(wood(w, s)); staff(w, s, 3)
	w.StepUntil(function() return yard:Stock("timber") >= 5 end, 30000, "timber at the yard")
	w.G.Spring.DestroyUnit(s.unitID); w.Step(600)
	eq(pit:Working(), false); eq(pit:TakesWorkers(), false); local had = pit.progress
	w.Step(600); eq(pit.progress, had, "idle without its shelter")
	truthy(table.concat(pit:InfoLines(), "\n"):find("is gone"))
end)

test("the saw pit is built by the yard, chosen from the shelter; never more than two", function()
	local w, State, yard = started()
	local s = shelter(w)
	local function order(x, z)
		send(w, "indanchor " .. s.unitID)
		w.G.Spring.GiveOrderToUnit(yard.unitID, -w.def.saw_pit.id, { x, 0, z, 0 }, {})
		send(w, "indanchor 0")
	end
	order(1900, 1230); order(1900, 970); order(1800, 1100)
	local pits = {}
	State.ForEach(function(o) if o.type == "workpart" then pits[#pits + 1] = o end end)
	eq(#pits, 2)
	w.StepUntil(function() return pits[1].finished and pits[2].finished end, 10000, "built")
	-- built of timber, and it makes timber: that is for the store, not more building material
	for _, pit in ipairs(pits) do pit.resources.logs = 4; staff(w, pit, 2) end
	local before = 0
	State.ForEach(function(o) if o.unitID and o.type ~= "worker" then before = before + o:Stock("timber") end end)
	w.Step(3000)
	local after = 0
	State.ForEach(function(o) if o.unitID then after = after + o:Stock("timber") end end)
	eq(after - before, 8, "one timber for each of the logs, none lost")
end)

test("a log stack and a drying shed: the site's own stores fill first, and are drawn on", function()
	local w, State, yard = started()
	local s = shelter(w)
	local parts = State.classes
	local stack = parts.storepart:Begin("log_stack", 1900, 0, 970, 0, true)
	local shed = parts.storepart:Begin("drying_shed", 1790, 0, 1230, 0, true)
	truthy(stack and shed); eq(stack:Anchor().oid, s.oid)
	eq(parts.storepart:Begin("log_stack", 1790, 0, 970, 0, true), nil, "one to a shelter")
	local house = parts.warehouse:Begin("warehouse", 1700, 0, 1100, 0, true) -- nearer than either
	local other = shelter(w, 1650, 1300) -- somebody else's coppice, with a stack of its own
	local others = parts.storepart:Begin("log_stack", 1650, 0, 1400, 0, true, other.oid)
	truthy(others); others.resources.logs = 12
	yard.resources.timber = 500 -- (so that the porter leaves the timber where it is)
	truthy(wood(w, s)); staff(w, s, 3)
	w.StepUntil(function() return stack:Stock("logs") == 12 end, 60000, "the stack to fill")
	truthy(house:Stock("logs") <= 2, "before the warehouse (but for any sent while the last were on their way to the stack)")
	w.StepUntil(function() return house:Stock("logs") > 0 end, 60000, "and then the warehouse")
	-- a pit draws on the stack as well as the shelter
	for oid in pairs(s.workers) do w.G.Spring.DestroyUnit(State.UnitOf(oid)) end
	local pit = parts.workpart:Begin("saw_pit", 1900, 0, 1230, 0, true)
	house.resources.logs = 0
	staff(w, pit, 2)
	w.StepUntil(function() return s:Stock("logs") == 0 and stack:Stock("logs") == 0 end, 60000, "both used up")
	eq(others:Stock("logs"), 12, "but not another coppice's")
	truthy(shed:Stock("timber") >= 6, "and the timber goes to the shed: " .. shed:Stock("timber"))
	truthy(house:Stock("timber") == 0 or shed:Free("timber") <= 1, "and to the warehouse only when that is full: " .. house:Stock("timber") .. ", room in the shed for " .. shed:Free("timber"))
	-- the yard fetches from the shed
	local had = shed:Stock("timber"); pit.resources.timber = 0; yard.resources.timber = 90
	w.StepUntil(function() return shed:Stock("timber") < had end, 5000, "the porter")
	-- without the shelter nothing more goes in, and it is all still to be had
	truthy(not table.concat(shed:InfoLines(), "\n"):find("workers"))
	w.G.Spring.DestroyUnit(s.unitID)
	eq(shed:TakesFrom(pit), false); eq(shed:Offers("timber"), true); eq(shed:Offers("logs"), false)
	truthy(table.concat(shed:InfoLines(), "\n"):find("is gone"))
end)

test("a wood store: firewood goes there once the shelter is nearly full, before a warehouse, and is there to be fetched", function()
	local w, State = started()
	local s = shelter(w)
	local store = State.classes.storepart:Begin("wood_store", 1900, 0, 970, 0, true)
	truthy(store); eq(store:Anchor().oid, s.oid); eq(store:Stock("firewood"), 0)
	eq(State.classes.storepart:Begin("wood_store", 1790, 0, 970, 0, true), nil, "one to a shelter")
	local house = State.classes.warehouse:Begin("warehouse", 1700, 0, 1100, 0, true)
	truthy(wood(w, s)); s:SetFirewood(4); staff(w, s, 3)
	w.StepUntil(function() return store:Stock("firewood") > 0 end, 60000, "some in the store")
	eq(house:Stock("firewood"), 0, "before the warehouse")
	eq(store:Offers("firewood"), true); eq(store:Offers("logs"), false)
end)

test("the stores survive a save and load, and are built by the yard", function()
	local w, State, yard = started()
	local s = shelter(w)
	send(w, "indanchor " .. s.unitID)
	w.G.Spring.GiveOrderToUnit(yard.unitID, -w.def.log_stack.id, { 1900, 0, 970, 0 }, {})
	send(w, "indanchor 0")
	local function find() local f; State.ForEach(function(o) if o.type == "storepart" then f = o end end); return f end
	w.StepUntil(function() return find() and find().finished end, 10000, "built")
	find().resources.logs = 5
	truthy(w.G.GG.SaveLoad.Restore(w.G.GG.SaveLoad.Capture())); w.Step(20)
	eq(find():Stock("logs"), 5); truthy(find():Anchor()); eq(w.G.GG.GoodsTotals().logs, 5, "and counted in the town's stock")
end)

test("a warehouse that was built keeps the materials that are brought to it", function()
	local w, State, yard = started()
	local site
	w.G.Spring.GiveOrderToUnit(yard.unitID,
		-w.def.warehouse.id, { 1300, 0, 1300, 0 }, {})
	State.ForEach(function(o) if o.type == "warehouse" and not o.finished then site = o end end)
	w.StepUntil(function() return site.finished end, 10000, "built")
	truthy(site:ReceiveResource("bricks", 3)); eq(site:Stock("bricks"), 3)
	eq(site:ReceiveResource("bricks", 1000), false, "nor is there endless room for them")
end)

test("a coppice from when farmhouses were taken for trees lets go of them", function()
	local w, State = started()
	local s = shelter(w)
	truthy(wood(w, s)); local n = #s.trees
	table.insert(s.trees, 2, { x = 2100, z = 1150, def = "rock", heading = 0, state = STANDING, grown = 0, needs = 0, logs = 0, work = 0, skip = 0 })
	truthy(w.G.GG.SaveLoad.Restore(w.G.GG.SaveLoad.Capture())); w.G.GG.Woodland.Check()
	State.ForEach(function(o) if o.type == "coppice" then s = o end end)
	eq(#s.trees, n); eq(features(w, "rock"), 1, "and it is still there"); eq(count(s, STANDING), 6)
end)

test("more markers can be added, and losing one gives up the trees that are left out", function()
	local w, State = started()
	local s = shelter(w)
	truthy(mark(w, s, 2008, 1064) and mark(w, s, 2136, 1064))
	eq(s.formed, false)
	truthy(mark(w, s, 2136, 1240) and mark(w, s, 2008, 1240))
	eq(count(s, STANDING), 3); staff(w, s, 3); w.Step(300)
	truthy(mark(w, s, 2264, 1150)); truthy(count(s, STANDING) + count(s, LYING) > 3, "with folk at work in it")
	w.StepUntil(function() return s:Stock("logs") > 3 end, 8000, "logs")
	for _ = 1, 3 do w.G.Spring.DestroyUnit(State.UnitOf(markersOf(w, s)[1])) end
	eq(s.formed, false); eq(#s.trees, 0); eq(features(w, FELLED) + features(w, YOUNG), 0, "nobody tends them now")
	w.Step(1000)
	eq(w.G.Spring.TestBuildOrder(w.def.cottage.id, 2136, 0, 1150, 0), 2, "it can be built on again")
end)

test("the Remove button takes a marker away, unless that makes a mess of the outline", function()
	local w, State = started()
	local s = shelter(w)
	-- a notch in the top side, with a field reaching into it
	local corners = { { 2008, 1064 }, { 2264, 1064 }, { 2264, 1400 }, { 2008, 1400 } }
	for _, c in ipairs(corners) do truthy(mark(w, s, c[1], c[2])) end
	truthy(mark(w, s, 2136, 1304)); eq(#markersOf(w, s), 5)
	local function at(x, z)
		local found
		State.ForEach(function(o) if o.type == "coppicemarker" and o.xyz[1] == x and o.xyz[3] == z then found = o end end)
		return found
	end
	local notch = at(2136, 1304)
	eq(w.G.Spring.GetUnitRulesParam(notch.unitID, "removable"), 1); eq(w.G.Spring.GetUnitRulesParam(notch.unitID, "anchorUnit"), s.unitID)
	local gate = State.classes.postfield:Begin("field_gate", 2056, 0, 1560, 0, true)
	truthy(State.classes.fieldpost:Begin("field_post", 2216, 0, 1560, 0, true))
	truthy(State.classes.fieldpost:Begin("field_post", 2136, 0, 1352, 0, true), "the field goes up into the notch")
	send(w, "indremove " .. notch.unitID)
	eq(#markersOf(w, s), 5, "it would overlap the field"); truthy(w.replies[#w.replies]:find("overlap a field"), w.replies[#w.replies])
	send(w, "indremove " .. s.unitID); truthy(State.Get(s.oid), "the shelter has no such button")
	send(w, "indremove 99999")
	w.G.Spring.DestroyUnit(gate.unitID)
	-- (saved and loaded, the button is still there)
	truthy(w.G.GG.SaveLoad.Restore(w.G.GG.SaveLoad.Capture()))
	State.ForEach(function(o) if o.type == "coppice" then s = o end end)
	notch = at(2136, 1304)
	eq(w.G.Spring.GetUnitRulesParam(notch.unitID, "removable"), 1); eq(w.G.Spring.GetUnitRulesParam(notch.unitID, "anchorUnit"), s.unitID)
	send(w, "indremove " .. notch.unitID)
	eq(#markersOf(w, s), 4); truthy(s.formed); eq(#s:Formed()[1].outline, 4)
	send(w, "indremove " .. at(2264, 1400).unitID); eq(#s:Formed()[1].outline, 3)
	send(w, "indremove " .. at(2264, 1064).unitID); eq(s.formed, false, "two are not enough"); eq(#s.trees, 0)
	truthy(mark(w, s, 2264, 1240) and s.formed, "and it can be put somewhere else")
end)

test("a shelter can have several coppices, and its folk see to them all", function()
	local w, State, yard = started()
	local s = shelter(w)
	local function put(x, z) w.G.Spring.GiveOrderToUnit(yard.unitID, -w.def.coppice_marker.id, { x, 0, z, 0 }, {}) end
	-- with shift held, all four go to the one that was begun
	send(w, "indanchor " .. s.unitID)
	put(2008, 1064); put(2130, 1064); put(2130, 1240); put(2008, 1240)
	send(w, "indanchor 0")
	eq(#s:Formed(), 1); eq(#s:Formed()[1].markers, 4); eq(count(s, STANDING), 3)
	-- chosen from the shelter again: another
	truthy(mark(w, s, 2146, 1064, s.unitID)); eq(#s:Formed()[1].markers, 4)
	truthy(table.concat(s:InfoLines(), "|"):find("another is begun: 1 markers", 1, true))
	truthy(mark(w, s, 2264, 1064, s.unitID) and mark(w, s, 2264, 1240, s.unitID)); eq(#s:Formed(), 2)
	-- and from one of its markers: that one
	local second = s:Formed()[2]
	truthy(mark(w, s, 2146, 1240, State.UnitOf(second.markers[2]))); eq(#second.markers, 4); eq(count(s, STANDING), 6)
	eq(w.G.Spring.TestBuildOrder(w.def.cottage.id, 2070, 0, 1150, 0), 0); eq(w.G.Spring.TestBuildOrder(w.def.cottage.id, 2200, 0, 1150, 0), 0)
	eq(mark(w, s, 2200, 1150, s.unitID), false, "a third may not begin in the second"); truthy(w.Log("inside another coppice") == 1)
	-- a third, and no more
	for _, p in ipairs({ { 2008, 1304 }, { 2264, 1304 }, { 2264, 1400 } }) do truthy(mark(w, s, p[1], p[2], s.unitID)) end
	eq(#s:Formed(), 3); eq(s:InHand(), nil)
	eq(mark(w, s, 1800, 1300, s.unitID), false); truthy(w.Log("as many as it can") == 1)
	truthy(mark(w, s, 2008, 1400, State.UnitOf(s:Formed()[3].markers[1])), "but it can be added to")
	-- it is all there after a load
	truthy(w.G.GG.SaveLoad.Restore(w.G.GG.SaveLoad.Capture())); w.Step(20)
	s = State.Get(s.oid); eq(#s:Formed(), 3); eq(count(s, STANDING), 6)
	s:SetFirewood(0); staff(w, s, 3)
	local cut = {}
	w.StepUntil(function()
		s.resources.logs = 0
		for _, t in ipairs(s.trees) do if t.state == LYING then cut[s:AreaAt(t.x, t.z).oid] = true end end
		return cut[s.areas[1]] and cut[s.areas[2]]
	end, 30000, "trees are felled in both")
	-- one is given up: its ground is free, and the others are as they were
	local third = State.Get(s.areas[3])
	for _ = 1, 4 do w.G.Spring.DestroyUnit(State.UnitOf(third.markers[1])) end
	eq(#s:Formed(), 2); eq(#s.areas, 3, "the third is in hand again"); eq(State.Get(s.areas[3]).formed, false)
	w.G.Spring.DestroyUnit(s.unitID)
	local left = 0
	State.ForEach(function(o) if o.type == "area" or o.type == "coppicemarker" then left = left + 1 end end)
	eq(left, 0, "nothing is left of them")
end)

test("losing the shelter takes the markers with it", function()
	local w, State = started()
	local s = shelter(w)
	truthy(wood(w, s)); staff(w, s, 2); w.Step(1000)
	w.G.Spring.DestroyUnit(s.unitID); w.Step(500)
	State.ForEach(function(o) truthy(o.type ~= "coppicemarker" and o.type ~= "coppice") end)
	eq(features(w, FELLED) + features(w, YOUNG), 0)
	eq(w.G.Spring.TestBuildOrder(w.def.cottage.id, 2136, 0, 1150, 0), 2)
end)

-- the state of the wood, from the map: what stands where
local function map(w)
	local list = {}
	for _, f in pairs(w.features) do list[#list + 1] = ("%s %.1f %.1f"):format(w.G.FeatureDefs[f.def].name, f.x, f.z) end
	table.sort(list)
	return table.concat(list, "\n")
end
local function find(State) local s; State.ForEach(function(o) if o.type == "coppice" then s = o end end); return s end

test("the map's trees are ours from the start, the same ones every time, and nothing else is touched", function()
	local w = started()
	eq(features(w, "treetype0"), 0); eq(features(w, GROWN), 7); eq(features(w, "^rock$"), 1)
	local first = map(w)
	w.Step(50); eq(map(w), first, "and once is enough")
	eq(map((started())), first)
	-- two in one place would look like one drawn twice
	local d = H.New(); d.Start()
	for i, x in ipairs({ 2040, 2050, 2100 }) do d.features[i] = { x = x, y = 0, z = 1100, def = 1, heading = 0 } end
	d.Step(1); eq(features(d, "treetype0"), 0); eq(features(d, GROWN), 2)
	-- those that come with a game saved by the engine
	local v = H.New(); v.Start()
	v.features[1] = { x = 2040, y = 0, z = 1100, def = 1, heading = 0 }
	v.Step(1); eq(features(v, "treetype0"), 0); eq(features(v, GROWN), 1)
	v.features[2] = { x = 3040, y = 0, z = 1100, def = 1, heading = 0 }
	v.Step(100); eq(features(v, "treetype0"), 1, "it only looks once")
end)

test("a mixture of kinds: pine only for conifers, alder only by water", function()
	local w = started()
	local T = w.G.VFS.Include("LuaRules/Includes/trees.lua")
	local function Wood(name)
		local n, all = {}, 0
		for x = 100, 8000, 90 do
			for z = 100, 8000, 90 do
				local kind = T.Choose(x, z, name):match("^tree_(%l+)_")
				n[kind] = (n[kind] or 0) + 1
				all = all + 1
			end
		end
		for k in pairs(n) do n[k] = n[k] / all end
		return n
	end
	local plain, conifers = Wood("treetype0"), Wood("finpinebighi")
	for kind, share in pairs({ oak = 0.38, birch = 0.25, ash = 0.14, hazel = 0.13, rowan = 0.10 }) do
		truthy(math.abs(plain[kind] - share) < 0.08, kind .. " " .. plain[kind])
	end
	eq(plain.pine, nil); eq(plain.alder, nil)
	truthy(conifers.pine > 0.35 and conifers.pine < 0.7, "pine " .. conifers.pine); truthy(conifers.oak > 0.08)
	w.G.Spring.GetGroundHeight = function(x) return x < 2000 and -5 or 10 end
	local by, far = {}, {}
	for z = 100, 8000, 20 do
		local a, b = T.Choose(2040, z, "ad0_aleppo_2"):match("^tree_(%l+)_"), T.Choose(2200, z, "treetype0"):match("^tree_(%l+)_")
		by[a] = (by[a] or 0) + 1; far[b] = (far[b] or 0) + 1
	end
	truthy(by.alder > 200 and not by.pine and not by.oak); eq(far.alder, nil)
end)

test("a tree grows in stages: beside the stump if it was cut, in the middle if it was planted", function()
	local w = started()
	local T = w.G.VFS.Include("LuaRules/Includes/trees.lua")
	local function seen(cut)
		local list, last = {}, nil
		for i = 0, 99 do
			local name, over, stump = T.Growing("tree_ash_mature_2", i / 100, cut)
			eq(stump, cut and name:find("sapling") and "tree_ash_stump_2" or nil, "a stump by the sapling, if it was cut")
			truthy(not stump or w.G.FeatureDefNames[stump])
			truthy(w.G.FeatureDefNames[name], name); truthy(cut or over == 0)
			if name ~= last then list[#list + 1] = name:match("_(%l+)_2$") .. (over > 0 and " " .. over or ""); last = name end
		end
		return table.concat(list, ", ")
	end
	eq(seen(false), "sapling, young, growing"); truthy(seen(true):find("^sapling 8.%d+, young 5.%d+, growing 2.%d+$"), seen(true))
	truthy(w.G.FeatureDefNames[T.Felled("tree_pine_pole_1")])
	-- and so they do in the wood, all of one kind and facing one way
	local s = shelter(w); truthy(wood(w, s)); staff(w, s, 3)
	local tree
	w.StepUntil(function() for _, t in ipairs(s.trees) do if t.state == GROWING and t.cut then tree = t end end return tree end, 9000, "one felled")
	local kind, stages, heading = tree.def:match("^tree_%l+_"), {}, nil
	local stumps = {} -- [stage] = true: there was one then
	for _ = 1, 1200 do
		w.Step(10)
		if tree.state == STANDING then break end
		for _, f in pairs(w.features) do
			local name = w.G.FeatureDefs[f.def].name
			if (f.x - tree.x) ^ 2 + (f.z - tree.z) ^ 2 < 200 and name ~= "rock" then
				eq(name:match("^tree_%l+_"), kind); eq(f.heading, tree.heading)
				if name:find("_stump_") then
					eq(f.x, tree.x); eq(f.z, tree.z, "in the middle"); stumps[tree.grown / tree.needs < 0.3] = true
				elseif stages[#stages] ~= name:match("_(%l+)_%d$") then stages[#stages + 1] = name:match("_(%l+)_%d$") end
			end
		end
	end
	eq(table.concat(stages, " "), "sapling young growing"); eq(tree.state, STANDING)
	eq(stumps[true], true, "a stump beside the sapling"); eq(stumps[false], nil, "and gone when it is older")
end)

test("a save from when the map's own trees were used", function()
	local w, State = started()
	local s = shelter(w)
	truthy(wood(w, s)); staff(w, s, 3); w.Step(2500)
	local before = #s.trees
	for _, t in ipairs(s.trees) do if t.def then t.def, t.cut = "treetype0", nil end end
	truthy(w.G.GG.SaveLoad.Restore(w.G.GG.SaveLoad.Capture())); w.G.GG.Woodland.Check(); s = find(State)
	eq(#s.trees, before)
	for _, t in ipairs(s.trees) do truthy(t.state == GAP or t.def:find("^tree_%l+_mature_"), tostring(t.def)) end
	eq(features(w, "treetype0"), 0); w.Step(3000)
end)

test("loading a game puts the trees back as they were, at any point, and work goes on", function()
	for frames = 100, 1900, 150 do
		local w, State = started()
		local s = shelter(w)
		truthy(wood(w, s)); staff(w, s, 3); w.Step(frames)
		local text, then_, logs = w.G.GG.SaveLoad.Capture(), map(w), s:Stock("logs")
		w.StepUntil(function() return map(w) ~= then_ end, 12000, "it to move on")
		w.Step(2000)
		truthy(w.G.GG.SaveLoad.Restore(text)); s = find(State)
		w.G.GG.Woodland.Check()
		eq(map(w), then_, "saved at " .. frames)
		eq(w.G.Spring.TestBuildOrder(w.def.cottage.id, 2136, 0, 1150, 0), 0)
		w.StepUntil(function() return s:Stock("logs") >= logs + 3 or s:Stock("logs") == 8 end, 8000, "work after a load, saved at " .. frames)
		-- the same save, on the map as it is when the engine has just been started
		local v = started()
		truthy(v.G.GG.SaveLoad.Restore(text)); v.G.GG.Woodland.Check()
		eq(map(v), then_, "in a fresh engine, saved at " .. frames)
	end
end)

test("loading a game from before the coppice gives the map its trees back", function()
	local w, State = started()
	local before, fresh = w.G.GG.SaveLoad.Capture(), map(w)
	local s = shelter(w)
	truthy(wood(w, s)); staff(w, s, 3); w.Step(4000)
	truthy(map(w) ~= fresh)
	truthy(w.G.GG.SaveLoad.Restore(before)); w.Step(20)
	eq(map(w), fresh); eq(w.G.Spring.TestBuildOrder(w.def.cottage.id, 2136, 0, 1150, 0), 2)
end)

test("a map with no trees can still be planted", function()
	local w = started()
	w.features = {}
	w.G.Spring.GetAllFeatures = function() return {} end
	local s = shelter(w)
	truthy(wood(w, s)); staff(w, s, 2)
	eq(count(s, STANDING), 0); truthy(count(s, GAP) > 3)
	w.Step(3000); truthy(count(s, GROWING) > 1)
	w.Command("trees grow"); w.Step(50)
	truthy(features(w, GROWN) > 0)
	w.StepUntil(function() return s:Stock("logs") > 0 end, 9000, "logs from what was planted")
end)

test("a tree nobody can get to is left for later, and a woodman who dies is replaced", function()
	local w, State = started()
	local s = shelter(w)
	truthy(wood(w, s))
	local real = w.G.Spring.SetUnitMoveGoal
	w.G.Spring.SetUnitMoveGoal = function(id, x, y, z, r)
		if math.abs(x - 2040) < 1 and math.abs(z - 1100) < 1 then return end -- the nearest tree
		return real(id, x, y, z, r)
	end
	staff(w, s, 1)
	w.StepUntil(function() return s:Stock("logs") >= 2 end, 9000, "logs from the others")
	w.StepUntil(function() for i in ipairs(s.trees) do if s:ClaimedBy(i) then return true end end end, 2000, "a claim")
	w.G.Spring.DestroyUnit(State.UnitOf(next(s.workers)))
	for i in ipairs(s.trees) do eq(s:ClaimedBy(i), nil) end
	staff(w, s, 1); local had = s:Stock("logs")
	w.StepUntil(function() return s:Stock("logs") > had end, 9000, "someone else goes on")
end)

print(("woodland: %d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
