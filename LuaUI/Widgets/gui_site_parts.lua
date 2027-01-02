function widget:GetInfo()
	return {
		name    = "Industry site parts",
		desc    = "Choosing the parts of a composite site from the anchor, and showing their range",
		author  = "Industry",
		date    = "29 December 2026",
		license = "GNU GPL, v2 or later",
		layer   = 5,
		enabled = true,
	}
end

-- The parts of an anchor building (the windmill's shed) are in its build menu, but the YARD
-- builds them and the engine places them: an anchor has a yardmap, and a building with a
-- yardmap and build options is a factory to the engine (see production_sites.lua). So when
-- gui_build_menu.lua calls WG.siteParts.Begin(unitDefID) with the anchor selected, this:
--   1. tells production_sites.lua which anchor it was chosen from (indanchor <unit ID>)
--   2. selects the nearest yard, which has the part as a build option
--   3. makes the part the active command, so the engine's own placement takes over
--   4. while it is active, draws a ring round the anchor for its range, and the reason by the
--      pointer if the spot is refused (the same SiteRules the gadget checks again)
--   5. when the placement ends (placed without shift held, or cancelled), says so
--      (indanchor 0) and selects the anchor again
--
-- A marker of a coppice or a pit (rules param addsTo) offers one thing: another marker, for the same piece of ground. Then
-- indanchor has the marker's unit ID, and it is the marker that is selected again.

local SiteRules = VFS.Include("LuaRules/Includes/siterules.lua", nil, VFS.ZIP)

-- Where the roads are, as gui_fields.lua passes it on. After a load, or if LuaUI is started again, it all comes once more ("indresync")
local roads = VFS.Include("LuaRules/Includes/roadsquares.lua", nil, VFS.ZIP).New()
local function SiteRoads(what, id, text)
	if what == "set" then roads.Set(id, text) elseif what == "drop" then roads.Drop(id) else roads.Clear() end
end

local SQUARE = 16
local RING = { 1, 1, 1, 0.5 }
local WAIT_FRAMES = 30 -- how long to wait for the yard's commands to arrive after selecting it

local pending -- chosen, waiting for the yard's command list: { defID, anchorID, fromID, yardID, waited }
local placing -- the engine's placement is on: { defID, anchorID, fromID, rules }. fromID: what it was chosen from, the anchor or a marker

local function DisplayName(ud)
	if ud.tooltip and ud.tooltip ~= "" then return ud.tooltip end
	return ud.humanName ~= "" and ud.humanName or ud.name
end

local function IsPart(unitDefID)
	local ud = UnitDefs[unitDefID]
	return ud and ud.customParams and ud.customParams.partof ~= nil
end

local function IsMarker(unitID)
	return Spring.GetUnitRulesParam(unitID, "addsTo") == 1
end

-- The parts the unit offers: its unitdef is the `partof` of theirs
local function Parts(unitID)
	local parts = {}
	local defID = unitID and Spring.GetUnitDefID(unitID)
	if defID and IsMarker(unitID) then return { defID } end
	local anchor = defID and UnitDefs[defID]
	if not anchor then return parts end
	for id, ud in pairs(UnitDefs) do
		if ud.customParams and ud.customParams.partof == anchor.name then parts[#parts + 1] = id end
	end
	table.sort(parts)
	return parts
end

-- The team's yard nearest to the anchor. (Not filtered by build progress: the yard's unit may
-- report less than 1 though the game counts it as finished; the engine refuses an order to a
-- yard that is still being built, and says so.)
local function NearestYard(anchorID)
	local yardDef = UnitDefNames.log_buildersyard
	if not yardDef then return nil, "there is no unitdef log_buildersyard" end
	local ax, _, az = Spring.GetUnitPosition(anchorID)
	local best, bestD, seen = nil, nil, 0
	for _, id in ipairs(Spring.GetTeamUnits(Spring.GetMyTeamID()) or {}) do
		if Spring.GetUnitDefID(id) == yardDef.id then
			seen = seen + 1
			local x, _, z = Spring.GetUnitPosition(id)
			if x then
				local d = (x - ax) ^ 2 + (z - az) ^ 2
				if not bestD or d < bestD then best, bestD = id, d end
			end
		end
	end
	return best, "this team (" .. tostring(Spring.GetMyTeamID()) .. ") has " .. seen .. " yards"
end

local function Finish()
	if not (placing or pending) then return end
	local fromID = (placing or pending).fromID
	placing, pending = nil, nil
	Spring.SendLuaRulesMsg("indanchor 0")
	-- back to the anchor, if the yard is still what is selected
	if Spring.GetUnitDefID(fromID) then Spring.SelectUnitArray({ fromID }) end
end

local function Begin(unitDefID)
	local fromID = Spring.GetSelectedUnits()[1]
	if not (fromID and IsPart(unitDefID)) then return end
	local anchorID = IsMarker(fromID) and Spring.GetUnitRulesParam(fromID, "anchorUnit") or fromID
	if not Spring.GetUnitDefID(anchorID) then return end
	local yardID, note = NearestYard(anchorID)
	if not yardID then
		Spring.Echo("Can't build " .. DisplayName(UnitDefs[unitDefID]) .. ": there is no builder's yard to build it with (" .. tostring(note) .. ")")
		return
	end
	Spring.SendLuaRulesMsg("indanchor " .. fromID)
	Spring.SelectUnitArray({ yardID })
	placing = nil
	pending = { defID = unitDefID, anchorID = anchorID, fromID = fromID, yardID = yardID, waited = 0 }
end

-- What SiteRules needs besides where: how many of this part the anchor has (each says which
-- unit is its anchor, public, in production_sites.lua) and the sizes of both
local function Context(x, z)
	local count = 0
	for _, id in ipairs(Spring.GetTeamUnitsByDefs(Spring.GetMyTeamID(), { placing.defID }) or {}) do
		if Spring.GetUnitRulesParam(id, "anchorUnit") == placing.anchorID then count = count + 1 end
	end
	local anchorDef = UnitDefs[Spring.GetUnitDefID(placing.anchorID)]
	local partDef = UnitDefs[placing.defID]
	local anchorFacing = Spring.GetUnitBuildFacing and Spring.GetUnitBuildFacing(placing.anchorID) or 0
	return {
		count = count,
		anchorHalf = SiteRules.Half(anchorDef.xsize * 4, anchorDef.zsize * 4, anchorFacing),
		partHalf = SiteRules.Half(partDef.xsize * 4, partDef.zsize * 4, placing.facing),
		depths = SiteRules.Depths(Spring.GetGroundHeight, x, z, SiteRules.Half(partDef.xsize * 4, partDef.zsize * 4, placing.facing)),
		-- (a post or a marker may stand on one: gui_fields.lua has the say of those)
		onRoad = not partDef.customParams.corner
			and SiteRules.AnySquare(x, z, SiteRules.Half(partDef.xsize * 4, partDef.zsize * 4, placing.facing), SQUARE, roads.At),
	}
end

-- Where the pointer is on the ground, snapped as the engine snaps it, and whether a part may go
-- there by our rules: x, y, z, result
local function Aim()
	local ax, _, az = Spring.GetUnitPosition(placing.anchorID)
	if not ax then return nil end
	local mx, my = Spring.GetMouseState()
	local what, pos = Spring.TraceScreenRay(mx, my, true)
	if what ~= "ground" then return nil end
	local x, y, z = pos[1], pos[2], pos[3]
	placing.facing = Spring.GetBuildFacing and Spring.GetBuildFacing() or 0 -- the usual rotate keys
	if Spring.Pos2BuildPos then x, y, z = Spring.Pos2BuildPos(placing.defID, x, y, z, placing.facing) end
	return x, y, z, SiteRules.Try(placing.rules, { ax, az }, x, z, SQUARE, Context(x, z))
end

function widget:Update()
	if pending then
		-- the yard's commands arrive a moment after it is selected
		pending.waited = pending.waited + 1
		for index, desc in ipairs(Spring.GetActiveCmdDescs() or {}) do
			if type(desc) == "table" and desc.id == -pending.defID then
				Spring.SetActiveCommand(index, 1, true, false, false, false, false, false)
				local ud = UnitDefs[pending.defID]
				local cp = ud.customParams
				local anchorDef = cp.partof and UnitDefNames[cp.partof]
				placing = {
					defID = pending.defID,
					anchorID = pending.anchorID,
					fromID = pending.fromID,
					rules = SiteRules.FromParams(cp, anchorDef and DisplayName(anchorDef), DisplayName(ud), ud),
				}
				-- a site can have more than the unitdefs say: its anchor tells (production_sites.lua)
				placing.rules.within = Spring.GetUnitRulesParam(placing.anchorID, "siteWithin" .. placing.defID) or placing.rules.within
				placing.rules.max = Spring.GetUnitRulesParam(placing.anchorID, "siteMax" .. placing.defID) or placing.rules.max
				pending = nil
				return
			end
		end
		if pending.waited > WAIT_FRAMES then
			Spring.Echo("Can't build that: the builder's yard has no such option")
			Finish()
		end
	elseif placing then
		local _, cmdID = Spring.GetActiveCommand()
		-- placed (without shift), cancelled, or the anchor is gone
		if cmdID ~= -placing.defID or not Spring.GetUnitDefID(placing.anchorID) then
			Finish()
		end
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
	if x and not result.ok then -- the engine's ghost is green: ours is red where the rules refuse
		local ud = UnitDefs[placing.defID]
		local half = SiteRules.Half(ud.xsize * 4, ud.zsize * 4, placing.facing)
		local hx, hz = half[1], half[2]
		gl.Color(1, 0.25, 0.2, 0.95)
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
	if x and not result.ok then
		local mx, my = Spring.GetMouseState()
		gl.Color(1, 0.4, 0.35, 1)
		gl.Text("Can't place " .. DisplayName(UnitDefs[placing.defID]) .. " here: " .. result.reason, mx + 24, my - 24, 14, "o")
		gl.Color(1, 1, 1, 1)
	end
end

function widget:Initialize()
	widgetHandler:RegisterGlobal("SiteRoadsUI", SiteRoads)
	WG.siteParts = { Parts = Parts, Begin = Begin, IsPart = IsPart }
end

function widget:Shutdown()
	Finish()
	widgetHandler:DeregisterGlobal("SiteRoadsUI")
	WG.siteParts = nil
end
