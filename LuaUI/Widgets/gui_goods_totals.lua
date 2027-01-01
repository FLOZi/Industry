function widget:GetInfo()
	return {
		name    = "Industry goods totals",
		desc    = "RmlUi panel: the town's stock of stone, bricks and timber, with a drop-down for every goods",
		author  = "FLOZi",
		date    = "27 December 2026",
		license = "GNU GPL, v2 or later",
		layer   = 7,
		enabled = true,
	}
end

-- Phase 4: the goods panel. ui_goods_totals.lua (a gadget) sends the stock of every goods as
-- "bricks=20;timber=45;..."; the construction goods are always shown, and clicking the row
-- drops down the full list. Shares the "industry" RmlUi context with the other panels.

local FONT = "fonts/FreeSansBold.otf"
local CONSTRUCTION = { "stone", "bricks", "timber" } -- what a builder needs, so always on show

local context, document, handle
local totals, order = {}, {} -- goods -> amount, and the goods in the order they were sent
local shown = { summary = "", all = "", expanded = false, arrow = "[all v]" }

local NAMES = { formedbricks = "Formed bricks", driedbricks = "Dried bricks" }
local function Name(goods)
	if NAMES[goods] then return NAMES[goods] end
	return (goods:gsub("^%l", string.upper))
end

-- "Name 20" for one goods; the amount in a bold colour (see the .g rule in the document)
local function Entry(goods)
	return string.format('<span class="g">%s <b>%d</b></span>', Name(goods), totals[goods] or 0)
end

-- The summary row is the construction goods. The drop-down is a line of all the other goods
-- (not these again).
local function Markup()
	local summary, all = {}, {}
	local isConstruction = {}
	for _, goods in ipairs(CONSTRUCTION) do
		isConstruction[goods] = true
		summary[#summary + 1] = Entry(goods)
	end
	for _, goods in ipairs(order) do
		if not isConstruction[goods] then all[#all + 1] = Entry(goods) end
	end
	return table.concat(summary), table.concat(all)
end

local function Refresh()
	if not handle then return end
	local summary, all = Markup()
	if summary ~= shown.summary then handle.summary = summary; shown.summary = summary end
	if all ~= shown.all then handle.all = all; shown.all = all end
end

local function SetGoodsTotalsUI(text)
	totals, order = {}, {}
	for goods, amount in (text or ""):gmatch("(%a+)=(%d+)") do
		totals[goods] = tonumber(amount)
		order[#order + 1] = goods
	end
	Refresh()
end

-- (called from the document as widget:Toggle())
function widget.Toggle()
	if not handle then return end
	-- the handle first: it only sees a change if our own copy of the value is still the old one
	local expanded = not shown.expanded
	local arrow = expanded and "[all ^]" or "[all v]"
	handle.expanded = expanded; shown.expanded = expanded
	handle.arrow = arrow; shown.arrow = arrow
end

function widget:Initialize()
	if not RmlUi then return end
	pcall(RmlUi.LoadFontFace, FONT, true)
	context = RmlUi.GetContext and RmlUi.GetContext("industry") or nil
	context = context or RmlUi.CreateContext("industry")
	if not context then
		Spring.Echo("[industry] goods panel: could not create an RmlUi context")
		return
	end
	local _, vsy = Spring.GetViewGeometry()
	pcall(function() context.dp_ratio = math.max(vsy / 1080, 0.75) end)
	handle = context:OpenDataModel("industry_goods", shown)
	if not handle then
		Spring.Echo("[industry] goods panel: could not open the data model")
		return
	end
	document = context:LoadDocument("LuaUI/Widgets/gui_goods_totals.rml", widget)
	if not document then
		Spring.Echo("[industry] goods panel: could not load the document")
		return
	end
	document:Show()
	widgetHandler:RegisterGlobal("SetGoodsTotalsUIEvent", SetGoodsTotalsUI)
	Refresh()
	Spring.Echo("[industry] goods panel: ready")
end

function widget:Shutdown()
	if widgetHandler.DeregisterGlobal then widgetHandler:DeregisterGlobal("SetGoodsTotalsUIEvent") end
	if context and handle then context:RemoveDataModel("industry_goods") end
	if document then document:Close() end
	document, handle = nil, nil
end
