function widget:GetInfo()
	return {
		name    = "Industry site parts",
		desc    = "Placing the parts of a composite site: a preview with its range and the reason it is refused",
		author  = "Industry",
		date    = "29 December 2026",
		license = "GNU GPL, v2 or later",
		layer   = 5,
		enabled = true,
	}
end

-- The parts of an anchor building (the windmill's shed) are in its build menu but are not
-- engine build options: see production_sites.lua. So placing one is done here. gui_build_menu.lua
-- calls WG.siteParts.Begin(unitDefID) when one is chosen; then:
--   * a preview follows the pointer: the footprint, green where the part may go and red where
--     it may not, with the reason by the pointer, and a ring round the anchor for its range
--   * a left click places it (indpart ... to production_sites.lua, which checks it again),
--     keeping the part ready with shift held; a right click or escape puts it away
-- The rules are LuaRules/Includes/siterules.lua, the same file the gadget uses.

local SiteRules = VFS.Include("LuaRules/Includes/siterules.lua", nil, VFS.ZIP)

local SQUARE = 16
local GREEN = { 0.3, 1, 0.3, 0.95 }
local RED = { 1, 0.25, 0.2, 0.95 }
local RING = { 1, 1, 1, 0.5 }
local IGNORE_CLICK_SECONDS = 0.2 -- the click on the menu that chose the part is not a click on the map

local placing -- { defID = unitDefID, anchorID = unit ID, rules = {...}, since = clock }

local function DisplayName(ud)
	if ud.tooltip and ud.tooltip ~= "" then return ud.tooltip end
	return ud.humanName ~= "" and ud.humanName or ud.name
end

local function RulesOf(ud)
	local cp = ud.customParams or {}
	local anchorDef = cp.partof and UnitDefNames[cp.partof]
	return {
		within = tonumber(cp.within),
		anchorName = anchorDef and DisplayName(anchorDef) or nil,
	}
end

local function IsPart(unitDefID)
	local ud = UnitDefs[unitDefID]
	return ud and ud.customParams and ud.customParams.partof ~= nil
end

-- The parts the selected unit offers: its unitdef is the `partof` of theirs
local function Parts(unitID)
	local parts = {}
	local defID = unitID and Spring.GetUnitDefID(unitID)
	local anchor = defID and UnitDefs[defID]
	if not anchor then return parts end
	for id, ud in pairs(UnitDefs) do
		if ud.customParams and ud.customParams.partof == anchor.name then parts[#parts + 1] = id end
	end
	table.sort(parts)
	return parts
end

local function Begin(unitDefID)
	local anchorID = Spring.GetSelectedUnits()[1]
	if not (anchorID and IsPart(unitDefID)) then return end
	Spring.SetActiveCommand(nil) -- not the engine's placement as well
	placing = { defID = unitDefID, anchorID = anchorID, rules = RulesOf(UnitDefs[unitDefID]), since = os.clock() }
end

local function Stop() placing = nil end

-- Is the pointer over some UI of ours, or the minimap? Then a click is the UI's.
local function OverUI(mx, my)
	if Spring.IsAboveMiniMap and Spring.IsAboveMiniMap(mx, my) then return true end
	if not RmlUi then return false end
	local context = RmlUi.GetContext and RmlUi.GetContext("industry")
	if not context then return false end
	local ok, interacting = pcall(function() return context:IsMouseInteracting() end)
	if ok and interacting then return true end
	local ok2, element = pcall(function() return context.hover_element end)
	local tag = ok2 and element and element.tag_name
	return (tag and tag ~= "" and tag ~= "body" and not tag:find("^#")) and true or false
end

-- Where the part would go and what comes of it: x, y, z, result ({ok, reason}); nil if the
-- pointer is not on the ground
local function Aim()
	if not placing then return nil end
	local ax, ay, az = Spring.GetUnitPosition(placing.anchorID)
	if not ax then return nil end
	local mx, my = Spring.GetMouseState()
	local what, pos = Spring.TraceScreenRay(mx, my, true)
	if what ~= "ground" then return nil end
	local x, y, z = pos[1], pos[2], pos[3]
	if Spring.Pos2BuildPos then x, y, z = Spring.Pos2BuildPos(placing.defID, x, y, z, 0) end
	local result = SiteRules.Try(placing.rules, { ax, az }, x, z, SQUARE)
	if result.ok and Spring.TestBuildOrder(placing.defID, x, y, z, 0) == 0 then
		result = { ok = false, reason = "the ground is blocked" }
	end
	return x, y, z, result
end

function widget:Update()
	if not placing then return end
	-- the anchor has gone, or the player chose something of the engine's to place instead
	if not Spring.GetUnitDefID(placing.anchorID) or Spring.GetActiveCommand() then
		Stop()
	end
end

function widget:DrawWorld()
	if not placing then return end
	local ax, ay, az = Spring.GetUnitPosition(placing.anchorID)
	if not ax then return end
	gl.DepthTest(false)
	if placing.rules.within then
		gl.Color(RING[1], RING[2], RING[3], RING[4])
		gl.LineWidth(2)
		gl.DrawGroundCircle(ax, ay, az, placing.rules.within * SQUARE, 64)
	end
	local x, y, z, result = Aim()
	if x then
		local ud = UnitDefs[placing.defID]
		local hx, hz = ud.xsize * 4, ud.zsize * 4
		local c = result.ok and GREEN or RED
		gl.Color(c[1], c[2], c[3], c[4])
		gl.LineWidth(3)
		gl.BeginEnd(GL.LINE_LOOP, function()
			for _, corner in ipairs({ { -hx, -hz }, { hx, -hz }, { hx, hz }, { -hx, hz } }) do
				local cx, cz = x + corner[1], z + corner[2]
				gl.Vertex(cx, math.max(Spring.GetGroundHeight(cx, cz), 0) + 3, cz)
			end
		end)
	end
	gl.LineWidth(1)
	gl.Color(1, 1, 1, 1)
	gl.DepthTest(true)
end

function widget:DrawScreen()
	if not placing then return end
	local x, _, _, result = Aim()
	local mx, my = Spring.GetMouseState()
	local name = DisplayName(UnitDefs[placing.defID])
	if x and not result.ok then
		gl.Color(1, 0.4, 0.35, 1)
		gl.Text("Can't place " .. name .. " here: " .. result.reason, mx + 24, my - 24, 14, "o")
	else
		gl.Color(0.5, 1, 0.5, 1)
		gl.Text("Place " .. name .. " (right click to cancel)", mx + 24, my - 24, 14, "o")
	end
	gl.Color(1, 1, 1, 1)
end

function widget:MousePress(mx, my, button)
	if not placing then return false end
	if os.clock() - placing.since < IGNORE_CLICK_SECONDS or OverUI(mx, my) then return false end
	if button == 3 then
		Stop()
		return true
	elseif button == 1 then
		local x, _, z, result = Aim()
		if x and result.ok then
			Spring.SendLuaRulesMsg(string.format("indpart %d %d %d %d 0", placing.anchorID, placing.defID, x, z))
			local _, _, _, shift = Spring.GetModKeyState()
			if not shift then Stop() end
		end
		return true
	end
	return false
end

-- (a press this widget took is its to see the release of too)
function widget:MouseRelease() return false end

function widget:KeyPress(key)
	if placing and key == 27 then -- escape
		Stop()
		return true
	end
	return false
end

function widget:Initialize()
	WG.siteParts = { Parts = Parts, Begin = Begin, IsPart = IsPart }
end

function widget:Shutdown()
	WG.siteParts = nil
end
