-- The info panel's labour buttons: the document calls widget:Priority('up'), so the function is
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

print(("info panel: %d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
