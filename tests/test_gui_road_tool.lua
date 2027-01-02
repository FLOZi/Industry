-- The road tool's panel (LuaUI/Widgets/gui_road_tool.lua and .rml): the message a button sends, the mode the panel shows, the log lines,
-- and that the document is well formed and every function and data name it uses exists. Stub engine: nothing here is seen in the engine.
-- From the repo root:  texlua tests/test_gui_road_tool.lua
local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function truthy(v, msg) if not v then error(msg or "not true", 2) end end

local function ReadFile(path) local f = assert(io.open(path, "rb")); local t = f:read("*all"); f:close(); return t end

-- A widget loaded against stubs. opts: noContext, noModel, noDocument, noRmlUi, tiers (what VFS.Include gives back, or "error")
local function Load(opts)
	opts = opts or {}
	local u = { echoes = {}, sent = {}, globals = {}, model = nil, shown = 0, removed = {} }
	local doc = { Show = function() u.shown = u.shown + 1 end, Close = function() u.closed = true end }
	local ctx = {
		OpenDataModel = function(_, name, t) u.modelName = name; if opts.noModel then return nil end u.model = t; return t end,
		LoadDocument = function(_, path) u.docPath = path; if opts.noDocument then return nil end return doc end,
		RemoveDataModel = function(_, name) u.removed[#u.removed + 1] = name end,
	}
	local env = setmetatable({
		widget = {},
		widgetHandler = { RegisterGlobal = function(_, name, fn) u.globals[name] = fn end, DeregisterGlobal = function(_, name) u.globals[name] = nil end },
		RmlUi = not opts.noRmlUi and { LoadFontFace = function() end, GetContext = function() return not opts.noContext and ctx or nil end, CreateContext = function() return nil end } or nil,
		VFS = { ZIP = 1, Include = function(path)
			if opts.tiers == "error" then error("no such file " .. path) end
			if opts.tiers then return opts.tiers end
			return dofile(path)
		end },
		Spring = {
			Echo = function(t) u.echoes[#u.echoes + 1] = t end,
			SendLuaRulesMsg = function(m) u.sent[#u.sent + 1] = m end,
			GetViewGeometry = function() return 1680, 978 end,
		},
	}, { __index = _G })
	local path = "LuaUI/Widgets/gui_road_tool.lua"
	local chunk
	if setfenv then chunk = setfenv(assert(loadfile(path)), env) else chunk = assert(loadfile(path, "t", env)) end
	chunk()
	u.widget, u.env = env.widget, env
	u.widget:Initialize()
	return u
end

test("ready: the log line, the document, the data model, and the global the unsynced tool calls", function()
	local u = Load()
	eq(u.echoes[#u.echoes], "[industry] road panel: ready")
	eq(u.docPath, "LuaUI/Widgets/gui_road_tool.rml")
	eq(u.modelName, "industry_roads")
	eq(u.shown, 1)
	truthy(u.globals.RoadToolModeUI, "RoadToolModeUI registered")
	u.widget:Shutdown()
	eq(u.globals.RoadToolModeUI, nil, "deregistered")
	eq(u.removed[1], "industry_roads"); truthy(u.closed)
end)

test("labels carry the speed-up of the tiers (read from roadtiers.lua and roadgrades.lua: 1.5x and 2.5x today), not the widths", function()
	local u = Load()
	local Tiers = dofile("LuaRules/Includes/roadtiers.lua")
	local Grades = dofile("LuaRules/Includes/roadgrades.lua")
	eq(u.model.footpathLabel, string.format("Footpath (%gx)", Grades.BY_NAME[Tiers.BY_NAME.footpath.grade].ratio))
	eq(u.model.roadLabel, string.format("Road (%gx)", Grades.BY_NAME[Tiers.BY_NAME.road.grade].ratio))
	eq(u.model.footpathLabel, "Footpath (1.5x)"); eq(u.model.roadLabel, "Road (2.5x)")
	eq(u.model.removeLabel, "Remove")
end)

test("a button sends `indroad tool <mode>`, the widget table first as the document calls it (and the string alone works too)", function()
	local u = Load()
	for _, mode in ipairs({ "footpath", "road", "remove", "off" }) do
		u.sent = {}
		u.widget:SetMode(mode)
		eq(u.sent[1], "indroad tool " .. mode)
	end
	u.sent = {}
	u.widget.SetMode("road")
	eq(u.sent[1], "indroad tool road")
	u.widget.SetMode(nil, 5); u.widget:SetMode("cobbled")
	eq(#u.sent, 1, "unknown modes send nothing")
	truthy(u.echoes[#u.echoes]:find("road panel: a button asked for a mode it does not know", 1, true), u.echoes[#u.echoes])
end)

test("the highlight follows what the tool says, not what was clicked; clicking the mode that is on asks for off", function()
	local u = Load()
	eq(u.model.offOn, true, "starts off")
	u.widget:SetMode("road")
	eq(u.model.roadOn, false, "a click alone highlights nothing")
	u.globals.RoadToolModeUI("road")
	eq(u.model.roadOn, true); eq(u.model.offOn, false); eq(u.model.footpathOn, false)
	u.sent = {}
	u.widget:SetMode("road")
	eq(u.sent[1], "indroad tool off", "the active one toggles off")
	u.widget:SetMode("footpath")
	eq(u.sent[2], "indroad tool footpath")
	-- the tool goes off by itself (the /luarules command, a reload): the panel hears it
	u.globals.RoadToolModeUI("footpath"); eq(u.model.footpathOn, true); eq(u.model.roadOn, false)
	u.globals.RoadToolModeUI("remove"); eq(u.model.removeOn, true); eq(u.model.footpathOn, false)
	u.globals.RoadToolModeUI("off"); eq(u.model.removeOn, false); eq(u.model.offOn, true)
	u.sent = {}
	u.widget:SetMode("off"); eq(u.sent[1], "indroad tool off")
end)

test("a mode it does not know is said, and changes nothing", function()
	local u = Load()
	u.globals.RoadToolModeUI("road")
	u.globals.RoadToolModeUI("cobbled")
	eq(u.model.roadOn, true)
	truthy(u.echoes[#u.echoes]:find("road panel: told a mode it does not know: cobbled", 1, true), u.echoes[#u.echoes])
end)

test("every failure path says so and the panel is not 'ready'", function()
	local function NotReady(u, text)
		for _, e in ipairs(u.echoes) do eq(e:find("road panel: ready", 1, true), nil, "said ready") end
		truthy(u.echoes[#u.echoes]:find("[industry] road panel: " .. text, 1, true), tostring(u.echoes[#u.echoes]))
	end
	NotReady(Load({ noRmlUi = true }), "no RmlUi")
	NotReady(Load({ noContext = true }), "could not create an RmlUi context")
	NotReady(Load({ noModel = true }), "could not open the data model")
	NotReady(Load({ noDocument = true }), "could not load the document")
	-- the tiers unreadable: the panel still works, without speed-ups, and says so
	local u = Load({ tiers = "error" })
	truthy(u.echoes[1]:find("could not read the road tiers or grades", 1, true), u.echoes[1])
	eq(u.echoes[#u.echoes], "[industry] road panel: ready")
	eq(u.model.footpathLabel, "Footpath"); eq(u.model.roadLabel, "Road")
end)

-- the document ---------------------------------------------------------------------------------------------------------
local rml = ReadFile("LuaUI/Widgets/gui_road_tool.rml")

test("the rml is well formed: tags nest and close, one root", function()
	local text = rml:gsub("<style>.-</style>", "<style></style>")
	local stack, ids = {}, {}
	local pos, roots = 1, 0
	while true do
		local s, e, closing, tag, attrs, selfclose = text:find("<(/?)([%w]+)([^>]*)(/?)>", pos)
		if not s then break end
		if closing == "/" then
			eq(stack[#stack], tag, "closing </" .. tag .. "> with <" .. tostring(stack[#stack]) .. "> open")
			stack[#stack] = nil
		elseif selfclose ~= "/" then
			if #stack == 0 then roots = roots + 1 end
			stack[#stack + 1] = tag
		end
		for id in attrs:gmatch('id="([^"]*)"') do
			eq(ids[id], nil, "id " .. id .. " twice"); ids[id] = true
		end
		pos = e + 1
	end
	eq(#stack, 0, "unclosed: " .. table.concat(stack, ","))
	eq(roots, 1, "one root")
	eq(select(2, text:gsub('"', '"')) % 2, 0, "quotes balance")
end)

test("every widget function the document calls, and every data name it reads, exists; and the panel is its own document (no build menu)", function()
	local u = Load()
	local called = 0
	for fn, arg in rml:gmatch('onclick="widget:(%w+)%(([^)]*)%)"') do
		truthy(type(u.widget[fn]) == "function", "widget." .. fn .. " missing")
		if fn == "SetMode" then
			local mode = arg:match("^'(%l+)'$")
			truthy(mode, "SetMode argument " .. arg)
			u.sent = {}
			u.widget[fn](u.widget, mode)
			eq(u.sent[1], "indroad tool " .. mode)
		end
		called = called + 1
	end
	eq(called, 4, "four buttons")
	local used = 0
	for name in rml:gmatch("{{(%w+)}}") do truthy(u.model[name] ~= nil, "data '" .. name .. "' is not in the model"); used = used + 1 end
	for name in rml:gmatch('data%-class%-%w+="(%w+)"') do truthy(u.model[name] ~= nil, "data '" .. name .. "' is not in the model"); used = used + 1 end
	eq(used, 8)
	eq(rml:match('data%-model="([%w_]+)"'), u.modelName, "the body's model is the one the widget opens")
	truthy(not rml:find("build_menu", 1, true) and not ReadFile("LuaUI/Widgets/gui_build_menu.lua"):find("indroad", 1, true), "the build menu knows nothing of roads")
end)

test("the panel takes clicks only inside itself: the page ignores the pointer, the panel does not", function()
	local body = rml:match("body%s*(%b{})")
	truthy(body and body:find("pointer%-events:%s*none"), "body must be pointer-events: none")
	local panel = rml:match("#roads%s*(%b{})")
	truthy(panel and panel:find("pointer%-events:%s*auto"), "#roads must be pointer-events: auto")
	truthy(panel:find("right:%s*12dp") and panel:find("bottom:%s*12dp"), "bottom right")
end)

print(string.format("road tool panel: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
