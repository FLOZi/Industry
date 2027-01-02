-- The widget that places the parts of a site (LuaUI/Widgets/gui_site_parts.lua), with a stand-in for the engine.
-- There is no Script.LuaRules here because LuaUI has none.   From the repo root:  texlua tests/test_gui_site_parts.lua
local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end

local ANCHOR, YARD, MARKER = 10, 20, 30
local selected, active, aim, sent, drawn, text, params, globals, count
local function def(id, name, cp, size) return { id = id, name = name, tooltip = name, customParams = cp, xsize = size or 6, zsize = size or 6 } end
UnitDefs = { def(1, "shelter", {}), def(2, "log_buildersyard", {}),
	def(3, "store", { partof = "shelter", within = "16", max = "2" }), def(4, "marker", { partof = "shelter", within = "40", corner = "1" }, 2) }
UnitDefNames = {}
for _, ud in ipairs(UnitDefs) do UnitDefNames[ud.name] = ud end
Script, WG, VFS = {}, {}, { ZIP = 1, Include = function(path) return dofile(path) end }
GL = { LINE_LOOP = 1 }
gl = setmetatable({
	Text = function(t) text = t end, BeginEnd = function(_, fn) drawn = true; fn() end,
}, { __index = function() return function() end end })
widgetHandler = { RegisterGlobal = function(_, name, fn) globals[name] = fn end, DeregisterGlobal = function(_, name) globals[name] = nil end }
Spring = {
	Echo = function() end, GetMyTeamID = function() return 0 end, GetTeamUnits = function() return { ANCHOR, YARD } end,
	GetUnitDefID = function(id) return id == ANCHOR and 1 or id == YARD and 2 or id == MARKER and 4 or nil end,
	GetUnitPosition = function(id) return 1000, 0, 1000 end, GetSelectedUnits = function() return { selected } end,
	SelectUnitArray = function(t) selected = t[1] end, SendLuaRulesMsg = function(m) sent[#sent + 1] = m end,
	GetTeamUnitsByDefs = function() local t = {}; for i = 1, count do t[i] = 100 + i end; return t end,
	GetUnitRulesParam = function(id, name) if name == "anchorUnit" then return ANCHOR end if name == "addsTo" then return id == MARKER and 1 or nil end return params[name] end,
	GetGroundHeight = function() return 50 end, GetMouseState = function() return 0, 0 end,
	TraceScreenRay = function() return "ground", { aim[1], 50, aim[2] } end,
	GetActiveCmdDescs = function() return { { id = -3 }, { id = -4 } } end,
	SetActiveCommand = function(i) active = ({ -3, -4 })[i] end, GetActiveCommand = function() return 1, active end,
}
local function place(defID)
	selected, sent, params, globals, count, aim, active = ANCHOR, {}, {}, {}, 0, { 1100, 1000 }, nil
	widget = {}
	assert(loadfile("LuaUI/Widgets/gui_site_parts.lua"))()
	widget:Initialize()
	WG.siteParts.Begin(defID); widget:Update()
	eq(active, -defID); eq(selected, YARD); eq(sent[1], "indanchor " .. ANCHOR)
end
-- the reason that it gives there, or nil if it may go there
local function why(x, z)
	aim, drawn, text = { x, z }, false, nil
	widget:DrawWorld(); widget:DrawScreen()
	eq(drawn, text ~= nil, "the outline is red and the reason is given, or neither")
	return text
end

test("a part: where it may go, and why not", function()
	place(3)
	eq(why(1100, 1000), nil)
	eq(why(1400, 1000):find("too far") ~= nil, true)
	params.siteWithin3 = 40
	selected = ANCHOR; active = nil; widget:Update(); WG.siteParts.Begin(3); widget:Update()
	eq(why(1400, 1000), nil, "a site that is let have more")
	count = 2; eq(why(1100, 1000):find("2 store at most") ~= nil, true)
end)

test("a part is not for a road, as it hears of them", function()
	place(3)
	globals.SiteRoadsUI("set", 7, "62 60 80")
	eq(why(1100, 1000):find("road") ~= nil, true); eq(why(1100, 1200), nil)
	globals.SiteRoadsUI("drop", 7); eq(why(1100, 1000), nil)
	globals.SiteRoadsUI("set", 7, "62 60 80"); globals.SiteRoadsUI("clear"); eq(why(1100, 1000), nil)
end)

test("a marker can stand on one", function()
	place(4)
	globals.SiteRoadsUI("set", 7, "62 60 80")
	eq(why(1100, 1000), nil); eq(why(1100, 1700):find("too far") ~= nil, true)
	active = nil; widget:Update(); eq(sent[#sent], "indanchor 0"); eq(selected, ANCHOR)
	widget:Shutdown(); eq(globals.SiteRoadsUI, nil)
end)

test("a marker's own menu has another marker, for the same piece of ground", function()
	place(3)
	active = nil; widget:Update()
	local parts = WG.siteParts.Parts(MARKER)
	eq(#parts, 1); eq(parts[1], 4); eq(#WG.siteParts.Parts(ANCHOR), 2); eq(#WG.siteParts.Parts(YARD), 0)
	selected = MARKER; WG.siteParts.Begin(4); widget:Update()
	eq(active, -4); eq(sent[#sent], "indanchor " .. MARKER)
	active = nil; widget:Update(); eq(sent[#sent], "indanchor 0"); eq(selected, MARKER)
end)

print(("site parts: %d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
