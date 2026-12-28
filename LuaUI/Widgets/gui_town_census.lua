function widget:GetInfo()
	return {
		name    = "Industry town census",
		desc    = "RmlUi panel: folk, free beds, jobs filled and empty, with a drop-down of who works where",
		author  = "Industry",
		date    = "28 December 2026",
		license = "GNU GPL, v2 or later",
		layer   = 7,
		enabled = true,
	}
end

-- Beside the goods panel. ui_town_census.lua (a gadget) sends
-- "folk=12;beds=0;filled=11;empty=1;jobless=0;homeless=0|cottage=3;mill=2;..."; the summary is
-- always shown, and clicking it drops down the number of folk assigned to each kind of building.
-- Shares the "industry" RmlUi context with the other panels.

local FONT = "fonts/FreeSansBold.otf"

local context, document, handle
local shown = { summary = "", jobs = "", expanded = false, arrow = "[who v]" }

-- What a building is called on screen: its description ("Builder's Yard"), as in the info panel
-- and the build menu, else its human name, else its own name with the underscores taken out
local function Name(defName)
	local ud = UnitDefNames and UnitDefNames[defName]
	if ud then
		if ud.tooltip and ud.tooltip ~= "" then return ud.tooltip end
		if ud.humanName and ud.humanName ~= "" then return ud.humanName end
	end
	return (defName:gsub("_", " "))
end

local function Escape(text)
	return (tostring(text):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

local function Entry(label, amount)
	return string.format('<span class="g">%s <b>%d</b></span>', Escape(label), amount)
end

local function Markup(text)
	local head, tail = (text or ""):match("^(.-)|(.*)$")
	head = head or text or ""
	local v = {}
	for key, amount in head:gmatch("(%a+)=(%d+)") do v[key] = tonumber(amount) end
	local summary = Entry("Folk", v.folk or 0) .. Entry("Beds free", v.beds or 0)
		.. Entry("Jobs filled", v.filled or 0) .. Entry("Jobs empty", v.empty or 0)
	local jobs = {}
	local places = {}
	for defName, amount in (tail or ""):gmatch("([%w_]+)=(%d+)") do
		places[#places + 1] = { Name(defName), tonumber(amount) }
	end
	table.sort(places, function(a, b) return a[1] < b[1] end) -- by the name shown
	for _, place in ipairs(places) do jobs[#jobs + 1] = Entry(place[1], place[2]) end
	-- who is waiting: only shown when someone is
	if (v.jobless or 0) > 0 then jobs[#jobs + 1] = Entry("Jobless", v.jobless) end
	if (v.homeless or 0) > 0 then jobs[#jobs + 1] = Entry("Homeless", v.homeless) end
	return summary, table.concat(jobs)
end

local function SetTownCensusUI(text)
	if not handle then return end
	local summary, jobs = Markup(text)
	if summary ~= shown.summary then handle.summary = summary; shown.summary = summary end
	if jobs ~= shown.jobs then handle.jobs = jobs; shown.jobs = jobs end
end

-- (called from the document as widget:Toggle())
function widget.Toggle()
	if not handle then return end
	-- the handle first: it only sees a change if our own copy of the value is still the old one
	local expanded = not shown.expanded
	local arrow = expanded and "[who ^]" or "[who v]"
	handle.expanded = expanded; shown.expanded = expanded
	handle.arrow = arrow; shown.arrow = arrow
end

function widget:Initialize()
	if not RmlUi then return end
	pcall(RmlUi.LoadFontFace, FONT, true)
	context = RmlUi.GetContext and RmlUi.GetContext("industry") or nil
	context = context or RmlUi.CreateContext("industry")
	if not context then
		Spring.Echo("[industry] town census: could not create an RmlUi context")
		return
	end
	local _, vsy = Spring.GetViewGeometry()
	pcall(function() context.dp_ratio = math.max(vsy / 1080, 0.75) end)
	handle = context:OpenDataModel("industry_census", shown)
	if not handle then
		Spring.Echo("[industry] town census: could not open the data model")
		return
	end
	document = context:LoadDocument("LuaUI/Widgets/gui_town_census.rml", widget)
	if not document then
		Spring.Echo("[industry] town census: could not load the document")
		return
	end
	document:Show()
	widgetHandler:RegisterGlobal("SetTownCensusUIEvent", SetTownCensusUI)
	Spring.Echo("[industry] town census: ready")
end

function widget:Shutdown()
	if widgetHandler.DeregisterGlobal then widgetHandler:DeregisterGlobal("SetTownCensusUIEvent") end
	if context and handle then context:RemoveDataModel("industry_census") end
	if document then document:Close() end
	document, handle = nil, nil
end
