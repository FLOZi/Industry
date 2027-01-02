function widget:GetInfo()
	return {
		name    = "Industry road tool panel",
		desc    = "RmlUi panel: Footpath, Road, Remove and Off buttons for the player's road tool (not part of the build menu)",
		author  = "Industry",
		date    = "1 January 2027",
		license = "GNU GPL, v2 or later",
		layer   = 9,
		enabled = true,
	}
end

-- A small panel of its own, bottom right, for the road tool (LuaRules/Gadgets/gui_roads.lua; FLOZi's decision: the tool is NOT in the build menu).
-- A button sends "indroad tool <mode>" (LuaRules message); the synced gadget cmd_roads.lua relays it to the unsynced tool, which
-- switches and then calls Script.LuaUI.RoadToolModeUI(mode) ("footpath", "road", "remove" or "off"). The panel highlights what that
-- says and nothing else: it never assumes its own click worked, so /luarules ind_road_tool changes it too.
-- Clicking the mode that is on turns the tool off. The speed-ups in the labels ('Footpath (1.5x)') are read from LuaRules/Includes/roadtiers.lua and roadgrades.lua.
-- Stub-tested only. Shares the "industry" RmlUi context with the other panels.

local FONT = "fonts/FreeSansBold.otf"
local MODES = { "footpath", "road", "remove", "off" }
local IS_MODE = {}
for _, mode in ipairs(MODES) do IS_MODE[mode] = true end

local context, document, handle
-- (what the document shows; our own copy, so that a value is only given to the handle when it has changed)
local shown = {
	footpathLabel = "Footpath", roadLabel = "Road", removeLabel = "Remove", offLabel = "Off",
	footpathOn = false, roadOn = false, removeOn = false, offOn = true,
}
local mode = "off"

local function Say(text)
	Spring.Echo("[industry] road panel: " .. text)
end

-- "Footpath (1.5x)": the tier's label and how many times quicker than bare ground its core grade is, from the tiers and the
-- grades (the width is not shown: the player sees it as the band is placed). Without the tables the plain words stay
local function Labels()
	local ok, Tiers, Grades = pcall(function()
		return VFS.Include("LuaRules/Includes/roadtiers.lua", nil, VFS.ZIP), VFS.Include("LuaRules/Includes/roadgrades.lua", nil, VFS.ZIP)
	end)
	if not ok or type(Tiers) ~= "table" or type(Tiers.BY_NAME) ~= "table" or type(Grades) ~= "table" or type(Grades.BY_NAME) ~= "table" then
		Say("could not read the road tiers or grades (" .. tostring(ok and "no table" or Tiers) .. "): the buttons have no speed-ups")
		return
	end
	for _, name in ipairs({ "footpath", "road" }) do
		local tier = Tiers.BY_NAME[name]
		local grade = tier and Grades.BY_NAME[tier.grade]
		if grade and type(grade.ratio) == "number" then
			shown[name .. "Label"] = string.format("%s (%gx)", tostring(tier.label or name), grade.ratio)
		else
			Say("the road tiers have no '" .. name .. "' with a grade: its button has no speed-up")
		end
	end
end

local function Show(now)
	mode = now
	if not handle then return end
	for _, name in ipairs(MODES) do
		local on = name == now
		if shown[name .. "On"] ~= on then
			handle[name .. "On"] = on; shown[name .. "On"] = on
		end
	end
end

-- From the unsynced road tool (gui_roads.lua), through Script.LuaUI: the mode it is in now
local function RoadToolMode(now)
	if not IS_MODE[now] then
		Say("told a mode it does not know: " .. tostring(now))
		return
	end
	Show(now)
end

-- (called from the document as widget:SetMode('road'): the widget first, then the argument, so take whichever is the string)
function widget.SetMode(a, b)
	local want = type(a) == "string" and a or b
	if not IS_MODE[want] then
		Say("a button asked for a mode it does not know: " .. tostring(want))
		return
	end
	if want == mode then want = "off" end -- the mode that is on, clicked again, turns the tool off
	Spring.SendLuaRulesMsg("indroad tool " .. want)
end

function widget:Initialize()
	if not RmlUi then
		Say("no RmlUi here: no panel")
		return
	end
	pcall(RmlUi.LoadFontFace, FONT, true)
	context = RmlUi.GetContext and RmlUi.GetContext("industry") or nil
	context = context or RmlUi.CreateContext("industry")
	if not context then
		Say("could not create an RmlUi context")
		return
	end
	local _, vsy = Spring.GetViewGeometry()
	pcall(function() context.dp_ratio = math.max(vsy / 1080, 0.75) end)
	Labels()
	handle = context:OpenDataModel("industry_roads", shown)
	if not handle then
		Say("could not open the data model")
		return
	end
	document = context:LoadDocument("LuaUI/Widgets/gui_road_tool.rml", widget)
	if not document then
		Say("could not load the document")
		return
	end
	document:Show()
	widgetHandler:RegisterGlobal("RoadToolModeUI", RoadToolMode)
	Say("ready")
end

function widget:Shutdown()
	if widgetHandler.DeregisterGlobal then widgetHandler:DeregisterGlobal("RoadToolModeUI") end
	if context and handle then context:RemoveDataModel("industry_roads") end
	if document then document:Close() end
	document, handle = nil, nil
end
