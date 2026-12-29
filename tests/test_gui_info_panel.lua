-- The info panel's labour buttons: the document calls widget:Priority('up'), so the function is
-- given the widget table first and the action second. From the repo root:  texlua tests/test_gui_info_panel.lua
local sent, passed, failed = {}, 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end

Spring = {
	GetSelectedUnits = function() return { 42 } end,
	SendLuaRulesMsg = function(m) sent[#sent + 1] = m end,
	GetUnitRulesParam = function(_, name) if name == "priority" then return 3 end end,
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

print(("info panel: %d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
