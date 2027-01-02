function widget:GetInfo()
	return {
		name    = "Industry info panel",
		desc    = "RmlUi panel: the selected building's name, stock, and its workers or residents; and the hover tooltip",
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
local TIP_WIDTH = 300 -- the tooltip's max-width in the .rml, in pixels
local TIP_LINE, TIP_EDGES = 18, 12 -- about how high a line of it is, and its padding and border, in dp
local HINT_TITLE, HINT_BODY = "Industry", "Select a building"
local shown = { title = HINT_TITLE, body = HINT_BODY, tip = "", tipX = "0px", tipY = "0px" } -- always visible, so a missing panel means a render problem, not no data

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

-- A progress bar: a label with the percentage, and a bar under it
local function Bar(label, fraction)
	local pct = math.floor(math.max(0, math.min(fraction, 1)) * 100 + 0.5)
	return string.format('<div class="barlabel">%s %d%%</div><div class="bar"><div class="fill" style="width: %d%%;"></div></div>',
		Escape(label), pct, pct)
end

-- Build progress (0..1) while the unit is still a building site, nil once it is finished:
-- the bar is only for sites. beingBuilt comes from GetUnitIsBeingBuilt where the engine has it.
local function ConstructionProgress(unitID)
	local _, _, _, _, progress = Spring.GetUnitHealth(unitID)
	if not progress or progress >= 1 then return nil end
	if Spring.GetUnitIsBeingBuilt then
		local beingBuilt = Spring.GetUnitIsBeingBuilt(unitID)
		if not beingBuilt then return nil end
	end
	return progress
end

-- The labour controls of a building that takes workers. They are public rules params (see Building.SendInfo): an anchor has
-- its site's priority, which says how soon the labour pool fills it; where a site has several places to work, each can be
-- switched off; and there is a button to fill a place here now.
local function PriorityControls(unitID)
	local priority = Spring.GetUnitRulesParam(unitID, "priority")
	local switch = Spring.GetUnitRulesParam(unitID, "switch")
	if switch == -1 then switch = nil end
	if not (priority or switch) then return nil end
	local fill = '<span class="button fill-now" onclick="widget:Priority(\'fill\')">Fill now</span></div>'
	local html = '<div class="gap"></div>'
	if priority then
		html = html .. '<div class="labour">' .. (switch and "Site" or "Labour") .. ' priority '
			.. '<span class="button" onclick="widget:Priority(\'down\')">[ - ]</span> '
			.. '<b>' .. (priority == 0 and "off" or tostring(priority)) .. '</b> '
			.. '<span class="button" onclick="widget:Priority(\'up\')">[ + ]</span>'
			.. (switch and '</div>' or fill)
	end
	if switch then
		html = html .. '<div class="labour">Work here '
			.. '<span class="button" onclick="widget:Priority(\'switch\')">[ <b>' .. (switch == 1 and "on" or "off") .. '</b> ]</span>' .. fill
	end
	return html
end

-- (called from the document as widget:Priority('up'), which hands the widget over first, then the
-- action: the first selected unit is the building)
function widget.Priority(a, b)
	local action = type(a) == "string" and a or b
	if type(action) ~= "string" then return end
	local unitID = Spring.GetSelectedUnits()[1]
	if unitID then Spring.SendLuaRulesMsg("indprio " .. unitID .. " " .. action) end
end

-- How many of a coppice's trees are for firewood, and not for logs: a choice of five. The gadget
-- (production_woodland.lua) says what it is now, in quarters.
local function FirewoodControl(unitID)
	local share = Spring.GetUnitRulesParam(unitID, "firewoodShare")
	if not share then return nil end
	local steps = {}
	for quarters = 0, 4 do
		steps[#steps + 1] = string.format('<span class="step%s" onclick="widget:Firewood(\'%d\')">%d%%</span>',
			quarters == share and " chosen" or "", quarters, quarters * 25)
	end
	return '<div class="gap"></div><div class="labour">Trees for firewood, not logs</div><div class="labour">' .. table.concat(steps) .. '</div>'
end

function widget.Firewood(a, b)
	local quarters = type(a) == "string" and a or b
	local unitID = Spring.GetSelectedUnits()[1]
	if unitID and type(quarters) == "string" then Spring.SendLuaRulesMsg("indfirewood " .. unitID .. " " .. quarters) end
end

-- The button for something that can be taken away again: a coppice's marker, a field's post. The gadget
-- (cmd_remove.lua) says what can be, and has the last word.
local function RemoveControl(unitID)
	if Spring.GetUnitRulesParam(unitID, "removable") ~= 1 then return nil end
	return '<div class="gap"></div><div class="labour"><span class="button" onclick="widget:Remove()">Remove</span></div>'
end

local removing -- { unitID, anchorID }: asked for, and not gone yet

function widget.Remove()
	local unitID = Spring.GetSelectedUnits()[1]
	if not unitID then return end
	removing = { unitID = unitID, anchorID = Spring.GetUnitRulesParam(unitID, "anchorUnit") }
	Spring.SendLuaRulesMsg("indremove " .. unitID)
end

-- Once it has gone, back to what it was a part of, unless something else has been selected
local function AfterRemoving()
	if not removing then return end
	local selected = Spring.GetSelectedUnits()[1]
	if selected and selected ~= removing.unitID then
		removing = nil
	elseif not Spring.ValidUnitID(removing.unitID) or Spring.GetUnitIsDead(removing.unitID) then
		if removing.anchorID and removing.anchorID >= 0 and Spring.ValidUnitID(removing.anchorID) then
			Spring.SelectUnitArray({ removing.anchorID })
		end
		removing = nil
	end
end

-- The goods, for what they are called and which of them burn. Without the file there are only their keys
local gotGoods, Goods = pcall(function() return VFS.Include("LuaRules/Includes/goods.lua", nil, VFS.ZIP) end)
if not gotGoods then Goods = nil end

local function GoodsName(goods)
	return Goods and Goods.Name(goods) or goods
end

-- A table from a unitdef's customParams, where it is text
local function FromText(text)
	local chunk = text and (loadstring or load)("return " .. text)
	local ok, value = pcall(chunk or error)
	return ok and type(value) == "table" and value or nil
end

-- What a building must have before it can make the next batch: { goods = amount }, and none for one that
-- makes nothing. Read from its unitdef: the recipe's inputs; and for the fire, as many bundles as a clamp
-- burns at a firing, or one to keep an oven in
local needs = {} -- needs[unitDefID] = { goods = amount }
local function Needs(unitDefID)
	if needs[unitDefID] then return needs[unitDefID] end
	local wanted = {}
	local ud = UnitDefs[unitDefID]
	local cp = ud and ud.customParams or {}
	local recipe = FromText(cp.recipe)
	if recipe then
		for goods, amount in pairs(recipe.inputs or {}) do wanted[goods] = amount end
		local burns = recipe.burns or cp.fuellasts and 1
		for goods in pairs(burns and FromText(cp.stores) or {}) do
			local fuel = Goods and Goods.Fuel(goods) or 0
			if fuel > 0 then wanted[goods] = math.ceil(burns / fuel) end
		end
	end
	needs[unitDefID] = wanted
	return wanted
end

-- What a unit has in stock, a line of plain text for each goods, by name: for the panel and the
-- tooltip. Empty if it holds nothing, or if there is no data. `wanted` (see Needs): these are listed even
-- when there are none, with how many it takes: "Firewood (2 of 6 needed)", and "Firewood: 12 (6 needed)" once there are enough
local function StockLines(unitID, wanted)
	local resources = WG.industry and WG.industry.resources[unitID] or {}
	local list = {}
	for goods, amount in pairs(resources) do
		if amount > 0 then list[#list + 1] = goods end
	end
	for goods in pairs(WG.industry and wanted or {}) do
		if (resources[goods] or 0) <= 0 then list[#list + 1] = goods end
	end
	table.sort(list, function(a, b) return GoodsName(a) < GoodsName(b) end)
	local lines = {}
	for i, goods in ipairs(list) do
		local amount, need = resources[goods] or 0, wanted and wanted[goods]
		if need and amount < need then
			lines[i] = string.format("%s (%d of %d needed)", GoodsName(goods), amount, need)
		else
			lines[i] = GoodsName(goods) .. ": " .. amount .. (need and " (" .. need .. " needed)" or "")
		end
	end
	return lines
end

-- What to show for the first selected unit: its name, then whatever the gadgets have told us
-- about it (stock, workers or residents). Returns nil when nothing is selected. The body is a
-- block per line, so that bars can sit between them.
local function Describe()
	local data = WG.industry
	local unitID = Spring.GetSelectedUnits()[1]
	if not unitID then return nil end
	local ud = UnitDefs[Spring.GetUnitDefID(unitID)]
	local title = ud and DisplayName(ud) or "?"
	if ud and ud.name:find("^folk") then
		title = Spring.GetUnitTooltip(unitID) or title -- a person's own name
	end
	-- a building site: how far it has got
	local buildProgress = ConstructionProgress(unitID)
	local stock = StockLines(unitID, not buildProgress and Needs(Spring.GetUnitDefID(unitID)) or nil)
	local lines = data and data.info[unitID]
	local parts = {}
	if buildProgress then
		parts[#parts + 1] = Bar("Under construction", buildProgress)
	end
	for _, line in ipairs(stock) do
		parts[#parts + 1] = "<div>" .. Escape(line) .. "</div>"
	end
	local first = true
	for _, line in ipairs(lines or {}) do
		local label, fraction = line:match("^~bar|([^|]*)|([%d%.]+)$")
		if label then
			parts[#parts + 1] = Bar(label, tonumber(fraction) or 0)
		else
			if first and #stock > 0 then parts[#parts + 1] = '<div class="gap"></div>' end
			first = false
			parts[#parts + 1] = "<div>" .. Escape(line) .. "</div>"
		end
	end
	local controls = PriorityControls(unitID)
	if #parts == 0 then parts[1] = "<div>(nothing stored)</div>" end
	if controls then parts[#parts + 1] = controls end
	local firewood = FirewoodControl(unitID)
	if firewood then parts[#parts + 1] = firewood end
	local remove = RemoveControl(unitID)
	if remove then parts[#parts + 1] = remove end
	return Escape(title), table.concat(parts)
end

-- Is the pointer over some piece of UI (ours, or the engine's minimap)? Then there is no tooltip.
local function OverUI(mx, my)
	if Spring.IsAboveMiniMap and Spring.IsAboveMiniMap(mx, my) then return true end
	if not context then return false end
	local ok, interacting = pcall(function() return context:IsMouseInteracting() end)
	if ok and interacting then return true end
	local ok2, element = pcall(function() return context.hover_element end)
	-- the context's root and the documents' bodies are just the empty screen
	local tag = ok2 and element and element.tag_name
	if tag and tag ~= "" and tag ~= "body" and not tag:find("^#") then return true end
	return false
end

-- The text for a unit or feature under the pointer, built here: the engine's own tooltip is
-- switched off (gui_hide_engine_ui.lua) and may then give nothing at all
local function TipLines(kind, id)
	local lines = {}
	if kind == "unit" then
		local ud = UnitDefs[Spring.GetUnitDefID(id)]
		if not ud then return lines end
		if ud.name:find("^folk") then
			lines[1] = Spring.GetUnitTooltip(id) or DisplayName(ud) -- a person's own name
		else
			lines[1] = DisplayName(ud)
		end
		local health, maxHealth = Spring.GetUnitHealth(id)
		if health and maxHealth and maxHealth > 0 then
			lines[#lines + 1] = string.format("Health %d / %d", health, maxHealth)
		end
		for _, line in ipairs(StockLines(id)) do lines[#lines + 1] = line end
	else
		local fd = FeatureDefs[Spring.GetFeatureDefID(id)]
		if fd then
			lines[1] = (fd.tooltip and fd.tooltip ~= "") and fd.tooltip or fd.name
		end
	end
	return lines
end

-- TREES UNDER THE POINTER
-- The engine doesn't tell of them, as they are noselect (Features/Trees.lua): a click goes through them, to
-- the folk and buildings behind. So we look for them, by the customParams that say how big they are. Whatever
-- has none (a fence, say) has no tooltip.
local TALLEST = 130 -- elmos. More than any tree, even on a slope
local FURTHEST = 600 -- how far before the ground that is pointed at we look, when the camera is low
local ASIDE = 120 -- a felled tree reaches so far from its place

-- How near the line from p to p + d comes to the one from q to q + e, squared. Neither is endless
local function Apart(px, py, pz, dx, dy, dz, qx, qy, qz, ex, ey, ez)
	local rx, ry, rz = px - qx, py - qy, pz - qz
	local dd, ee, de = dx * dx + dy * dy + dz * dz, ex * ex + ey * ey + ez * ez, dx * ex + dy * ey + dz * ez
	local dr, er = dx * rx + dy * ry + dz * rz, ex * rx + ey * ry + ez * rz
	local function Clamp(x) return math.max(0, math.min(x, 1)) end
	local across = dd * ee - de * de
	local s = across > 0.0001 * dd * ee and Clamp((de * er - dr * ee) / across) or 0
	local t = Clamp((de * s + er) / ee)
	s = Clamp((de * t - dr) / dd)
	local x, y, z = rx + dx * s - ex * t, ry + dy * s - ey * t, rz + dz * s - ez * t
	return x * x + y * y + z * z
end

-- The tree that is pointed at, or nil. Of several, the one whose middle is nearest to the pointer
local function TreeAt(mx, my)
	local what, ground = Spring.TraceScreenRay(mx, my, true)
	if what ~= "ground" then return nil end
	local x, y, z = ground[1], ground[2], ground[3]
	local cx, cy, cz = Spring.GetCameraPosition()
	-- the last of the line from the camera to the ground, where it is low enough to meet a tree
	local dx, dy, dz = cx - x, cy - y, cz - z
	local part = math.min(1, TALLEST / math.max(dy, 1), FURTHEST / math.max(math.sqrt(dx * dx + dz * dz), 1))
	dx, dy, dz = dx * part, dy * part, dz * part
	if dx * dx + dy * dy + dz * dz < 1 then return nil end
	local best, bestApart = nil, 1
	for _, id in ipairs(Spring.GetFeaturesInRectangle(math.min(x, x + dx) - ASIDE, math.min(z, z + dz) - ASIDE,
			math.max(x, x + dx) + ASIDE, math.max(z, z + dz) + ASIDE)) do
		local cp = FeatureDefs[Spring.GetFeatureDefID(id)].customParams or {}
		local radius, height, length = tonumber(cp.tipradius), tonumber(cp.tipheight), tonumber(cp.tiplength)
		if radius and height then
			local fx, fy, fz = Spring.GetFeaturePosition(id)
			local ex, ey, ez = 0, height, 0
			if length then -- it lies on the ground
				local angle = Spring.GetFeatureHeading(id) * math.pi / 32768
				ex, ey, ez = length * math.cos(angle), 0, -length * math.sin(angle)
			end
			local apart = Apart(x, y, z, dx, dy, dz, fx, fy, fz, ex, ey, ez) / (radius * radius)
			if apart < bestApart then best, bestApart = id, apart end
		end
	end
	return best
end

local tipDebug = 0 -- how many times we have said why a tooltip was hidden (a few is enough)

local function Hover()
	local mx, my = Spring.GetMouseState()
	-- only for a unit, a feature or a tree under the pointer, not the ground or the sky
	local kind, id = Spring.TraceScreenRay(mx, my)
	if kind ~= "unit" and kind ~= "feature" then kind, id = "feature", TreeAt(mx, my) end
	if not id then return "", 0, 0 end
	if OverUI(mx, my) then
		if tipDebug < 5 then
			tipDebug = tipDebug + 1
			local ok, interacting = pcall(function() return context:IsMouseInteracting() end)
			local ok2, element = pcall(function() return context.hover_element end)
			Spring.Echo(string.format("[industry] tooltip hidden: pointer is over UI (minimap %s, interacting %s, hover element %s)",
				tostring(Spring.IsAboveMiniMap and Spring.IsAboveMiniMap(mx, my)), tostring(ok and interacting),
				tostring(ok2 and element and (element.tag_name .. "#" .. tostring(element.id)))))
		end
		return "", 0, 0
	end
	local lines = TipLines(kind, id)
	if #lines == 0 then return "", 0, 0 end
	for i, line in ipairs(lines) do lines[i] = Escape(line) end
	local vsx, vsy = Spring.GetViewGeometry()
	local x = mx + 16
	if x + TIP_WIDTH > vsx then x = mx - 16 - TIP_WIDTH end
	-- below the pointer, or above it if the list would go off the bottom of the screen
	local height = (#lines * TIP_LINE + TIP_EDGES) * math.max(vsy / 1080, 0.75) -- (dp_ratio, as below)
	local y = vsy - my + 20
	if y + height > vsy then y = math.max(vsy - my - 8 - height, 0) end
	return table.concat(lines, "<br/>"), x, y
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
	AfterRemoving()
	local title, body = Describe()
	title, body = title or HINT_TITLE, body or HINT_BODY
	if title ~= shown.title then handle.title = title; shown.title = title end
	if body ~= shown.body then handle.body = body; shown.body = body end
	local tip, x, y = Hover()
	if tip ~= shown.tip then handle.tip = tip; shown.tip = tip end
	if tip ~= "" then
		local px, py = string.format("%dpx", x), string.format("%dpx", y)
		if px ~= shown.tipX then handle.tipX = px; shown.tipX = px end
		if py ~= shown.tipY then handle.tipY = py; shown.tipY = py end
	end
end

function widget:Shutdown()
	if context and handle then context:RemoveDataModel("industry_info") end
	if document then document:Close() end
	document, handle = nil, nil
end
