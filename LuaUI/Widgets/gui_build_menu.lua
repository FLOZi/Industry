function widget:GetInfo()
	return {
		name    = "Industry build menu",
		desc    = "RmlUi build menu: what the selected builder can build, with costs; click to place",
		author  = "FLOZi",
		date    = "27 December 2026",
		license = "GNU GPL, v2 or later",
		layer   = 6,
		enabled = true,
		handler = true, -- full access to the widget handler, which installing a layout handler needs
	}
end

-- Phase 4: the build menu. It lists the build commands of the selected unit (the builders yard)
-- as a grid; clicking one makes it the active command, so the next click on the map places it.
-- Shares the "industry" RmlUi context with gui_info_panel.lua.

local FONT = "fonts/FreeSansBold.otf"
local HIDE_ENGINE_MENU = true -- the engine's own command and build menu overlaps this one
local CHECK_FRAMES = 6

local context, document, handle
local shown = { visible = false, items = "" }
local lastKey = ""
local frame = 0

-- What a unit is called on screen: its description ("Windmill"), else its human name, else the
-- unit's own name ("mill")
local function DisplayName(ud)
	if ud.tooltip and ud.tooltip ~= "" then return ud.tooltip end
	if ud.humanName and ud.humanName ~= "" then return ud.humanName end
	return ud.name
end

local function Escape(text)
	return (tostring(text):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

-- The unitdef's costs as { goods = amount } (a serialized table in customParams)
local function Costs(ud)
	local raw = ud.customParams and ud.customParams.costs
	if not raw then return {} end
	local fn = loadstring("return " .. raw)
	local ok, costs = pcall(fn or function() return nil end)
	if not ok or type(costs) ~= "table" then return {} end
	return costs
end

-- One entry of the menu for a unitdef: { id, name, cost, short, pic }. `stock` is what the selected
-- unit has in store, to show what is lacking in red; a part of a composite site is paid for from
-- the yard that builds it, not from the anchor that is selected, so nothing is lacking for it.
local function Option(unitDefID, stock, isPart)
	local ud = UnitDefs[unitDefID]
	local costs = Costs(ud)
	local names, parts, short = {}, {}, false
	for goods in pairs(costs) do names[#names + 1] = goods end
	table.sort(names)
	for _, goods in ipairs(names) do
		local text = Escape(goods .. " " .. costs[goods])
		if not isPart and (stock[goods] or 0) < costs[goods] then
			short = true
			text = '<span class="lack">' .. text .. '</span>' -- what is missing, in red
		end
		parts[#parts + 1] = text
	end
	return {
		id = unitDefID,
		name = DisplayName(ud),
		cost = table.concat(parts, ", "),
		short = short,
		pic = ud.buildpicname or (ud.name .. ".png"),
	}
end

-- The build commands the selection offers, and the parts of it if it is an anchor (see
-- gui_site_parts.lua): { {id, name, cost, short, pic}, ... } in name order
local function BuildOptions()
	local options = {}
	-- what the builder has in store: the first selected unit's stock, as cmd_distIcon.lua has it
	local builder = Spring.GetSelectedUnits()[1]
	local stock = builder and WG.industry and WG.industry.resources[builder] or {}
	for _, desc in ipairs(Spring.GetActiveCmdDescs() or {}) do
		-- (the parts of a composite site are the yard's options, but are offered by their anchor)
		if type(desc) == "table" and type(desc.id) == "number" and desc.id < 0 and UnitDefs[-desc.id]
			and not (WG.siteParts and WG.siteParts.IsPart(-desc.id)) then
			options[#options + 1] = Option(-desc.id, stock, false)
		end
	end
	if builder and WG.siteParts then
		for _, id in ipairs(WG.siteParts.Parts(builder)) do
			options[#options + 1] = Option(id, stock, true)
		end
	end
	table.sort(options, function(a, b) return a.name < b.name end)
	return options
end

local function Markup(options)
	local out = {}
	for _, o in ipairs(options) do
		-- onclick runs against the widget table, so it is widget:Build(id). The picture's path
		-- starts with a slash so that it is not taken as relative to this document.
		-- an option the builder cannot pay for yet is dimmed (the cost is already marked up)
		out[#out + 1] = string.format('<div class="item%s" onclick="widget:Build(%d)"><img src="/unitpics/%s"/><div class="name">%s</div><div class="cost">%s</div></div>',
			o.short and " short" or "", o.id, Escape(o.pic), Escape(o.name), o.cost)
	end
	return table.concat(out)
end

-- Makes the unit the active command, as if its button in the engine's menu was pressed
-- (called from the document as widget:Build(id))
function widget.Build(a, b)
	local unitDefID = tonumber(a) or tonumber(b)
	if not unitDefID then return end
	if WG.siteParts and WG.siteParts.IsPart(unitDefID) then -- a part of the selected anchor
		WG.siteParts.Begin(unitDefID)
		return
	end
	for index, desc in ipairs(Spring.GetActiveCmdDescs() or {}) do
		if type(desc) == "table" and desc.id == -unitDefID then
			Spring.SetActiveCommand(index, 1, true, false, false, false, false, false)
			return
		end
	end
end

-- A layout handler that lays out no buttons at all, so the engine draws no command menu. It
-- still passes the command list to the widget handler, so widgets keep seeing the commands.
local function EmptyLayout(xIcons, yIcons, cmdCount, commands)
	widgetHandler.commands = commands
	widgetHandler.commands.n = cmdCount
	widgetHandler:CommandsChanged()
	return "", xIcons, yIcons, {}, {}, {}, {}, {}, {}, {}, { [1337] = 9001 }
end

function widget:Initialize()
	if not RmlUi then return end
	pcall(RmlUi.LoadFontFace, FONT, true)
	context = RmlUi.GetContext and RmlUi.GetContext("industry") or nil
	context = context or RmlUi.CreateContext("industry")
	if not context then
		Spring.Echo("[industry] build menu: could not create an RmlUi context")
		return
	end
	local _, vsy = Spring.GetViewGeometry()
	pcall(function() context.dp_ratio = math.max(vsy / 1080, 0.75) end)
	handle = context:OpenDataModel("industry_build", shown)
	if not handle then
		Spring.Echo("[industry] build menu: could not open the data model")
		return
	end
	document = context:LoadDocument("LuaUI/Widgets/gui_build_menu.rml", widget)
	if not document then
		Spring.Echo("[industry] build menu: could not load the document")
		return
	end
	document:Show()
	if HIDE_ENGINE_MENU then
		-- a layout handler takes over the command buttons, and this one shows none
		local ok, err = pcall(function()
			widgetHandler:ConfigLayoutHandler(EmptyLayout)
			Spring.ForceLayoutUpdate()
		end)
		Spring.Echo(ok and "[industry] build menu: engine menu hidden" or ("[industry] build menu: could not hide the engine menu: " .. tostring(err)))
	end
	Spring.Echo("[industry] build menu: ready")
end

function widget:Update()
	if not handle then return end
	frame = frame + 1
	if frame % CHECK_FRAMES ~= 0 then return end
	local options = BuildOptions()
	local items = Markup(options)
	local visible = #options > 0
	-- only assign what changed: each assignment re-renders
	if items ~= shown.items then handle.items = items; shown.items = items end
	if visible ~= shown.visible then handle.visible = visible; shown.visible = visible end
end

function widget:Shutdown()
	if HIDE_ENGINE_MENU and handle then
		pcall(function()
			widgetHandler:ConfigLayoutHandler(nil)
			Spring.ForceLayoutUpdate()
		end)
	end
	if context and handle then context:RemoveDataModel("industry_build") end
	if document then document:Close() end
	document, handle = nil, nil
end
