-- The info panel's buttons, and the stock shown in it and in the hover tooltip. The document calls widget:Priority('up'), so the function is
-- given the widget table first and the action second. From the repo root:  texlua tests/test_gui_info_panel.lua
local sent, passed, failed = {}, 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end

local selected, gone = 42, nil
local params = { priority = 3 }
UnitDefs = { { name = "thing", tooltip = "Thing" } }
Spring = {
	GetSelectedUnits = function() return { selected } end,
	SelectUnitArray = function(t) selected = t[1] end,
	ValidUnitID = function(id) return id ~= gone end,
	GetUnitIsDead = function() return false end,
	GetUnitDefID = function() return 1 end,
	GetUnitHealth = function() return 1, 1, 0, 0, 1 end,
	GetUnitTooltip = function() end,
	GetMouseState = function() return 0, 0 end,
	TraceScreenRay = function() end,
	GetViewGeometry = function() return 1920, 1080 end,
	Echo = function() end,
	SendLuaRulesMsg = function(m) sent[#sent + 1] = m end,
	GetUnitRulesParam = function(_, name) return params[name] end,
}
VFS = { Include = function(path) return dofile(path) end }
WG = {}
widget = {}
local chunk = assert(loadfile("LuaUI/Widgets/gui_info_panel.lua"))
chunk()

test("the buttons' calls, as the document makes them (the widget first)", function()
	for _, action in ipairs({ "up", "down", "fill" }) do
		sent = {}
		widget:Priority(action) -- as onclick="widget:Priority('up')" does
		eq(sent[1], "indprio 42 " .. action)
	end
end)

test("called with the action alone, too; with none, nothing is sent", function()
	sent = {}
	widget.Priority("up")
	eq(sent[1], "indprio 42 up")
	sent = {}
	widget.Priority(widget)
	widget.Priority()
	eq(#sent, 0)
end)

test("a Remove button on what can be removed, and then what it was a part of is selected", function()
	local model = {}
	RmlUi = { LoadFontFace = function() end, GetContext = function() return {
		OpenDataModel = function() return model end, RemoveDataModel = function() end,
		LoadDocument = function() return { Show = function() end, Close = function() end } end } end }
	widget:Initialize()
	widget:Update(); eq(model.body:find("widget:Remove"), nil, "not on everything")
	params = { removable = 1, anchorUnit = 7 }
	widget:Update(); eq(model.body:find("widget:Remove()", 1, true) ~= nil, true, "the button")
	sent = {}
	widget:Remove(); eq(sent[1], "indremove 42")
	widget:Update(); eq(selected, 42, "still there (refused, say)")
	gone, selected = 42, nil
	widget:Update(); eq(selected, 7)
	selected = nil; widget:Update(); eq(selected, nil, "once")
	-- something else was selected in the meantime
	gone, selected = nil, 43; widget:Remove()
	selected = 50; widget:Update(); gone, selected = 43, nil
	widget:Update(); eq(selected, nil)
	sent = {}; widget:Remove(); eq(#sent, 0, "nothing selected")
end)

-- cmd_distIcon.lua keeps the stock and the panel's widget shows it, so both are run here. The
-- model is a stand-in that counts what is assigned to it: every assignment redraws the document.
local function Hovering()
	local globals, writes, values = {}, {}, {}
	widgetHandler = {
		RegisterGlobal = function(_, name, fn) globals[name] = fn end,
		DeregisterGlobal = function() end,
	}
	Spring.GetConfigInt = function() return 0 end
	Spring.SendCommands = function() end
	local model = setmetatable({}, {
		__index = values,
		__newindex = function(_, k, v) values[k] = v; writes[k] = (writes[k] or 0) + 1 end,
	})
	RmlUi = { LoadFontFace = function() end, GetContext = function() return {
		OpenDataModel = function() return model end, RemoveDataModel = function() end,
		IsMouseInteracting = function() return false end,
		LoadDocument = function() return { Show = function() end, Close = function() end } end } end }
	WG, params, selected, gone = {}, {}, nil, nil
	widget = {}; assert(loadfile("LuaUI/Widgets/cmd_distIcon.lua"))()
	local data = widget
	data:Initialize()
	widget = {}; assert(loadfile("LuaUI/Widgets/gui_info_panel.lua"))()
	widget:Initialize()
	Spring.TraceScreenRay = function() return "unit", 42 end
	return model, writes, globals.SetUnitResourceUIEvent, data, globals.SetUnitInfoUIEvent
end

test("one priority for a site, and a switch for each place to work in it", function()
	local model = Hovering()
	selected = 42
	local function body(p) params = p; widget:Update(); return model.body end
	local one = body({ priority = 3, switch = -1 })
	eq(one:find("Labour priority") ~= nil and one:find("Fill now") ~= nil and not one:find("Work here"), true, "a building by itself")
	local anchor = body({ priority = 2, switch = 1 })
	eq(anchor:find("Site priority") ~= nil and anchor:find("Work here") ~= nil and anchor:find("<b>on</b>") ~= nil, true, "an anchor")
	eq(select(2, anchor:gsub("Fill now", "")), 1)
	local part = body({ switch = 0 })
	eq(not part:find("priority") and part:find("<b>off</b>") ~= nil and part:find("Fill now") ~= nil, true, "a part")
	eq(select(2, part:gsub("<div", "")), select(2, part:gsub("</div>", "")), "tidy")
	eq(select(2, anchor:gsub("<div", "")), select(2, anchor:gsub("</div>", "")))
	sent = {}; widget:Priority("switch"); eq(sent[1], "indprio 42 switch")
end)

test("the tooltip lists what a unit holds, by name, without what it has none of", function()
	local model, _, SetStock, _, SetInfo = Hovering()
	widget:Update(); eq(model.tip, "Thing<br/>Health 1 / 1", "nothing stored")
	SetStock(42, "timber", 3); SetStock(42, "bricks", 1); SetStock(42, "flour", 0); SetStock(43, "wheat", 9)
	SetInfo(42, "Workers: 2")
	widget:Update(); eq(model.tip, "Thing<br/>Health 1 / 1<br/>Bricks: 1<br/>Timber: 3")
	selected = 42
	widget:Update(); eq(model.body, '<div>Bricks: 1</div><div>Timber: 3</div><div class="gap"></div><div>Workers: 2</div>', "the panel")
end)

test("the panel says how much is needed for the next batch, also of what there is none of", function()
	local model, _, SetStock = Hovering()
	local health = Spring.GetUnitHealth
	UnitDefs[1].customParams = { recipe = '{ inputs = { driedbricks = 20 }, output = "bricks", amount = 18, work = 360, burns = 6 }',
		stores = "{ driedbricks = 20, firewood = 12, bricks = 36 }" }
	-- (a widget that has not read this unitdef yet)
	widget = {}; assert(loadfile("LuaUI/Widgets/gui_info_panel.lua"))(); widget:Initialize()
	selected = 42
	widget:Update(); eq(model.body, "<div>Dried Bricks (0 of 20 needed)</div><div>Firewood (0 of 6 needed)</div>")
	SetStock(42, "driedbricks", 10); SetStock(42, "firewood", 12); SetStock(42, "bricks", 30)
	widget:Update(); eq(model.body, "<div>Bricks: 30</div><div>Dried Bricks (10 of 20 needed)</div><div>Firewood: 12 (6 needed)</div>")
	eq(model.tip, "Thing<br/>Health 1 / 1<br/>Bricks: 30<br/>Dried Bricks: 10<br/>Firewood: 12", "the tooltip: only what there is")
	Spring.GetUnitHealth = function() return 1, 1, 0, 0, 0.5 end
	widget:Update(); eq(model.body:find("needed"), nil, "nor a building site")
	Spring.GetUnitHealth = health
	UnitDefs[1].customParams = { recipe = '{ inputs = { flour = 1 }, output = "bread", amount = 1, work = 30 }', fuellasts = "5",
		stores = "{ flour = 20, firewood = 20, bread = 20 }" }
	widget = {}; assert(loadfile("LuaUI/Widgets/gui_info_panel.lua"))(); widget:Initialize()
	SetStock(42, "driedbricks", 0); SetStock(42, "bricks", 0); SetStock(42, "firewood", 0); SetStock(42, "flour", 3)
	widget:Update(); eq(model.body, "<div>Firewood (0 of 1 needed)</div><div>Flour: 3 (1 needed)</div>", "a bakehouse")
	UnitDefs[1].customParams = nil
end)

test("the tooltip follows the stock while the pointer stays, and is left alone otherwise", function()
	local model, writes, SetStock, data = Hovering()
	SetStock(42, "bricks", 1)
	for _ = 1, 5 do widget:Update() end
	eq(writes.tip, 1, "assigned once")
	SetStock(42, "bricks", 2)
	for _ = 1, 5 do widget:Update() end
	eq(model.tip, "Thing<br/>Health 1 / 1<br/>Bricks: 2"); eq(writes.tip, 2)
	SetStock(42, "bricks", 0)
	widget:Update(); eq(model.tip, "Thing<br/>Health 1 / 1", "all gone")
	SetStock(42, "bricks", 4); data:UnitDestroyed(42)
	widget:Update(); eq(model.tip, "Thing<br/>Health 1 / 1", "a unit that has its ID later starts with nothing")
end)

test("a coppice: five steps from all logs to all firewood", function()
	local model = Hovering()
	selected, gone, params = 42, nil, { firewoodShare = 1 }
	widget:Update()
	local _, steps = model.body:gsub("widget:Firewood", ""); eq(steps, 5)
	eq(model.body:match('chosen"[^>]*>(%d+%%)<'), "25%")
	sent = {}; widget.Firewood(widget, "3"); eq(sent[1], "indfirewood 42 3")
	params = {}; widget:Update(); eq(model.body:find("Firewood"), nil)
end)

test("one of the folk: their own name, and what they carry", function()
	local model, _, SetStock = Hovering()
	UnitDefs[1].name, Spring.GetUnitTooltip = "folk_male", function() return "Amos Holroyd" end
	SetStock(42, "bread", 5)
	widget:Update(); eq(model.tip, "Amos Holroyd<br/>Health 1 / 1<br/>Bread: 5")
	UnitDefs[1].name, Spring.GetUnitTooltip = "thing", function() end
end)

test("the tooltip is above the pointer when there is no room for it below", function()
	local model, _, SetStock = Hovering()
	local mouse = Spring.GetMouseState
	local function top() widget:Update() return tonumber((model.tipY:gsub("px", ""))) end
	for _, goods in ipairs({ "bricks", "timber", "logs", "bread" }) do SetStock(42, goods, 1) end
	Spring.GetMouseState = function() return 500, 600 end
	eq(top(), 1080 - 600 + 20, "below")
	Spring.GetMouseState = function() return 500, 30 end -- (y is from the bottom)
	local y = top()
	eq(y + 6 * 18 + 12 < 1080 - 30, true, "clear of the pointer"); eq(y > 800, true, "but near it")
	Spring.GetMouseState = mouse
end)

-- A camera to the south of the ground that is pointed at (at, 0, at), looking down at 45 degrees. The engine
-- finds no unit there, and does not tell of the trees
local function Trees(features)
	local model = Hovering()
	local at = { 1000, 1000 }
	FeatureDefs = {
		{ name = "tree_oak_mature_1", tooltip = "Oak", customParams = { tipheight = "92", tipradius = "28" } },
		{ name = "tree_oak_stool_1", tooltip = "Oak stool", customParams = { tipheight = "3", tipradius = "8.6" } },
		{ name = "tree_oak_felled", tooltip = "Felled oak", customParams = { tipheight = "8", tipradius = "8.6", tiplength = "92" } },
		{ name = "fence_stake", tooltip = "Fence", customParams = { fence = "1" } },
	}
	Spring.TraceScreenRay = function(_, _, onlyCoords)
		if onlyCoords then return "ground", { at[1], 0, at[2] } end
		return "ground", { at[1], 0, at[2] }
	end
	Spring.GetCameraPosition = function() return at[1], 2000, at[2] + 2000 end
	Spring.GetFeaturesInRectangle = function(x1, z1, x2, z2)
		local ids = {}
		for id, f in ipairs(features) do if f.x >= x1 and f.x <= x2 and f.z >= z1 and f.z <= z2 then ids[#ids + 1] = id end end
		return ids
	end
	Spring.GetFeatureDefID = function(id) return features[id].def end
	Spring.GetFeaturePosition = function(id) return features[id].x, 0, features[id].z end
	Spring.GetFeatureHeading = function(id) return features[id].heading or 0 end
	return function(x, z) at[1], at[2] = x, z; widget:Update(); return model.tip end
end

test("a tree is named, and nothing more, wherever it is pointed at", function()
	local Tip = Trees({ { def = 1, x = 1000, z = 1000 } })
	eq(Tip(1000, 1000), "Oak", "at its foot")
	eq(Tip(1000, 920), "Oak", "at its top, which hides the ground behind it")
	eq(Tip(1000, 800), "", "over it"); eq(Tip(1000, 1080), "", "before it"); eq(Tip(1060, 1000), "", "beside it")
end)

test("a stool between trees, a felled tree along its trunk, and not a fence", function()
	local Tip = Trees({ { def = 1, x = 1000, z = 1000 }, { def = 2, x = 1000, z = 1040 }, { def = 4, x = 1500, z = 1500 },
		{ def = 3, x = 2000, z = 2000 }, { def = 3, x = 3000, z = 3000, heading = 16384 } })
	eq(Tip(1000, 1040), "Oak stool"); eq(Tip(1000, 980), "Oak")
	eq(Tip(1500, 1500), "", "a fence")
	eq(Tip(2080, 2000), "Felled oak"); eq(Tip(1950, 2000), "", "the other way")
	eq(Tip(3000, 2920), "Felled oak", "turned"); eq(Tip(3080, 3000), "")
end)

test("a unit before the trees round it, and no tree when the pointer is on the sky", function()
	local Tip = Trees({ { def = 1, x = 1000, z = 1000 } })
	local trace = Spring.TraceScreenRay
	Spring.TraceScreenRay = function(_, _, onlyCoords) if onlyCoords then return trace(0, 0, true) end return "unit", 42 end
	eq(Tip(1000, 1000), "Thing<br/>Health 1 / 1")
	Spring.TraceScreenRay = function() end
	eq(Tip(1000, 1000), "")
end)

test("without cmd_distIcon.lua there is no stock, and no error", function()
	local model = Hovering()
	WG.industry = nil; selected = 42
	widget:Update(); eq(model.tip, "Thing<br/>Health 1 / 1"); eq(model.body, "<div>(nothing stored)</div>")
end)

print(("info panel: %d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
