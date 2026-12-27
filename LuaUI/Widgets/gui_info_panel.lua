function widget:GetInfo()
	return {
		name    = "Industry info panel",
		desc    = "RmlUi panel: the selected building's name, stock, and its workers or residents",
		author  = "FLOZi",
		date    = "27 December 2026",
		license = "GNU GPL, v2 or later",
		layer   = 5,
		enabled = true,
	}
end

-- The first RmlUi widget (Phase 4), a spike to find out what works. It reads the same data
-- cmd_distIcon.lua gets from the gadgets (WG.industry), so that widget has to be running too.
-- Needs the engine's RmlUi; without it the widget does nothing.

local FONT = "fonts/FreeSansBold.otf" -- ships with the engine

local context, document, handle
local HINT_TITLE, HINT_BODY = "Industry", "Select a building"
local shown = { title = HINT_TITLE, body = HINT_BODY } -- always visible, so a missing panel means a render problem, not no data

local function Escape(text)
	return (tostring(text):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

-- What to show for the first selected unit: its name, then whatever the gadgets have told us
-- about it (stock, workers or residents). Returns nil when nothing is selected.
local function Describe()
	local data = WG.industry
	local unitID = Spring.GetSelectedUnits()[1]
	if not unitID then return nil end
	local ud = UnitDefs[Spring.GetUnitDefID(unitID)]
	local title = ud and (ud.humanName ~= "" and ud.humanName or ud.name) or "?"
	if ud and ud.name:find("^folk") then
		title = Spring.GetUnitTooltip(unitID) or title -- a person's own name
	end
	local resources, lines = data and data.resources[unitID], data and data.info[unitID]
	local parts, goods = {}, {}
	for name, amount in pairs(resources or {}) do
		if amount > 0 then goods[#goods + 1] = name end
	end
	table.sort(goods)
	for _, name in ipairs(goods) do
		parts[#parts + 1] = Escape(name) .. ": " .. resources[name]
	end
	if #goods > 0 and lines and #lines > 0 then parts[#parts + 1] = "" end
	for _, line in ipairs(lines or {}) do parts[#parts + 1] = Escape(line) end
	if #parts == 0 then parts[1] = "(nothing stored)" end
	return Escape(title), table.concat(parts, "<br/>")
end

function widget:Initialize()
	if not RmlUi then
		Spring.Echo("[industry] info panel: this engine has no RmlUi")
		return
	end
	pcall(RmlUi.LoadFontFace, FONT, true)
	context = RmlUi.GetContext and RmlUi.GetContext("industry") or nil
	context = context or RmlUi.CreateContext("industry")
	if not context then
		Spring.Echo("[industry] info panel: could not create an RmlUi context")
		return
	end
	local _, vsy = Spring.GetViewGeometry()
	pcall(function() context.dp_ratio = math.max(vsy / 1080, 0.75) end)
	handle = context:OpenDataModel("industry_info", shown)
	if not handle then
		Spring.Echo("[industry] info panel: could not open the data model")
		return
	end
	document = context:LoadDocument("LuaUI/Widgets/gui_info_panel.rml", widget)
	if not document then
		Spring.Echo("[industry] info panel: could not load the document")
		return
	end
	document:Show()
	Spring.Echo("[industry] info panel: ready" .. (WG.industry and "" or " (but cmd_distIcon is not running, so there is no data)"))
end

-- Checked every frame (it is cheap): the model is only touched when the text changed, so a
-- new selection shows at once, and so does a change in the building's stock or workers.
function widget:Update()
	if not handle then return end
	local title, body = Describe()
	title, body = title or HINT_TITLE, body or HINT_BODY
	if title ~= shown.title then handle.title = title; shown.title = title end
	if body ~= shown.body then handle.body = body; shown.body = body end
end

function widget:Shutdown()
	if context and handle then context:RemoveDataModel("industry_info") end
	if document then document:Close() end
	document, handle = nil, nil
end
