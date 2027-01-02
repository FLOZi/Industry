function gadget:GetInfo()
	return {
		name = "Fields: post preview",
		desc = "Shows what a field post would do to its field before it is placed, and fields still to be built",
		author = "FLOZi",
		date = "26 December 2026",
		license = "GNU GPL v2",
		layer = 0,
		enabled = true
	}
end

if (gadgetHandler:IsSyncedCode()) then
	return false
end
--UNSYNCED

--------------------------------------------------------------------------------
-- While a field post is being placed, draws the outline of the field that it would join, and the
-- same for the marker of a coppice or a clay pit:
--   white   the edges as they are
--   grey    the edge that would be split
--   green   the edges that would replace it
--   red     the same, if it is not allowed, with the reason by the cursor (and the outline
--           of another field that is in the way)
--
-- Fields with posts still to be built are shown all the time: a faint line wherever their
-- fence will be and is not yet. A coppice and a clay pit have none: the outline is shown while the building
-- that it belongs to, or any part of it (a marker, a saw pit), is selected.
--
-- The field is the one whose gate the post was chosen from: production_sites.lua says which that
-- is, as a game rules param.
--
-- With a post to place, pointing at a post that is there already joins that one to the field
-- instead, so that neighbours can share it. (The engine would only refuse to build on it, and
-- gives no order at all, so the click is taken here: see MousePress.)
--
-- production_fields.lua keeps it up to date:
--   FieldPlan      oid, formed, open, corners, outline, gateID, kind   see fieldplan.lua. formed and open
--                  are 0 or 1; corners and outline are text, "x z p x z p ...", with g for p at
--                  the gate; gateID is the gate's unit ID (or the shelter's)
--   FieldPlanGone  oid
--------------------------------------------------------------------------------

local FieldPlan = VFS.Include("LuaRules/Includes/fieldplan.lua", nil, VFS.ZIP)
local GroundLine = VFS.Include("LuaRules/Includes/groundline.lua", nil, VFS.ZIP)
local Edge, Outline = GroundLine.Edge, GroundLine.Outline

local GRID = 16
local POST_HEIGHT = 24

local WHITE = GroundLine.WHITE
local GREY  = { 0.7, 0.7, 0.7, 0.4 }
local GREEN = { 0.3, 1, 0.3, 0.95 }
local PLANNED = { 1, 0.95, 0.75, 0.35 }
local RED   = { 1, 0.25, 0.2, 0.95 }

local postDefID = UnitDefNames["field_post"].id
-- What is placed at the corners, and of what
local KIND = { [postDefID] = "field", [UnitDefNames["coppice_marker"].id] = "coppice", [UnitDefNames["clay_marker"].id] = "claypit",
	[UnitDefNames["quarry_marker"].id] = "quarry" }

local plans = {} -- in oid order. As fieldplan.lua has them, with planned = {{a, b}, ...}: see Planned

local function Points(text)
	local points = {}
	for x, z, kind in text:gmatch("(%S+) (%S+) (%S+)") do
		points[#points + 1] = { x = tonumber(x), z = tonumber(z), gate = kind == "g" or nil }
	end
	return points
end

local function Drop(oid)
	for i = #plans, 1, -1 do
		if plans[i].oid == oid then table.remove(plans, i) end
	end
end

-- The edges that a field will have once all its posts are built, but does not have now
local function Planned(plan)
	local function Key(a, b) -- the same whichever way round it goes
		if b.x < a.x or (b.x == a.x and b.z < a.z) then a, b = b, a end
		return table.concat({ a.x, a.z, b.x, b.z }, " ")
	end
	local standing = {}
	for i, a in ipairs(plan.outline) do
		standing[Key(a, plan.outline[i % #plan.outline + 1])] = true
	end
	local edges = {}
	local points = FieldPlan.Shape(plan.corners) or plan.corners
	for i, a in ipairs(points) do
		local b = points[i % #points + 1]
		if (#points > 2 or i < #points) and not standing[Key(a, b)] then
			edges[#edges + 1] = { a, b }
		end
	end
	return edges
end

local function OnPlan(_, oid, formed, open, corners, outline, gateID, kind)
	Drop(oid)
	local plan = { oid = oid, gateID = gateID, kind = kind, formed = formed == 1, open = open == 1,
		corners = Points(corners), outline = Points(outline) }
	plan.planned = Planned(plan)
	plans[#plans + 1] = plan
	table.sort(plans, function(a, b) return a.oid < b.oid end)
end

local function OnPlanGone(_, oid)
	Drop(oid)
end

-- Where the roads are, as map squares (cmd_roads.lua sends each road's, as "z x1 x2 z x1 x2 ...": runs of squares along x), so that a
-- field that would cover one is shown red. Synced has the last word: see production_fields.lua
--   RoadBand      id, text     a road's squares (replaces what there was for that id)
--   RoadBandGone  id
--   RoadBandsAfresh            forget them all: they are about to be sent again
local bands = {}      -- bands[id] = list of square keys
local roadCount = {}  -- roadCount[key] = how many roads are on the square
local function SquareKey(x, z) return x * 4096 + z end

local function OnBandGone(_, id)
	for _, key in ipairs(bands[id] or {}) do
		roadCount[key] = roadCount[key] - 1
		if roadCount[key] == 0 then roadCount[key] = nil end
	end
	bands[id] = nil
end

local function OnBand(_, id, text)
	OnBandGone(nil, id)
	local keys = {}
	for z, x1, x2 in text:gmatch("(%-?%d+) (%-?%d+) (%-?%d+)") do
		for x = tonumber(x1), tonumber(x2) do
			local key = SquareKey(x, tonumber(z))
			keys[#keys + 1] = key
			roadCount[key] = (roadCount[key] or 0) + 1
		end
	end
	bands[id] = keys
end

local function OnBandsAfresh()
	bands, roadCount = {}, {}
end

local function RoadAt(sx, sz)
	return roadCount[SquareKey(sx, sz)] ~= nil
end

-- The post that is pointed at, if there is one: its unit ID
local JOIN_REACH = 12 -- elmos: a little more than the square it stands on
local function PostAt(mx, my)
	local what, unitID = Spring.TraceScreenRay(mx, my)
	if what == "unit" and Spring.GetUnitDefID(unitID) == postDefID then return unitID end
	local ground, pos = Spring.TraceScreenRay(mx, my, true)
	if ground ~= "ground" then return nil end
	local best, bestDistance
	for _, id in ipairs(Spring.GetUnitsInCylinder(pos[1], pos[3], JOIN_REACH)) do
		if Spring.GetUnitDefID(id) == postDefID then
			local x, _, z = Spring.GetUnitPosition(id)
			local distance = (x - pos[1]) ^ 2 + (z - pos[3]) ^ 2
			if not best or distance < bestDistance then best, bestDistance = id, distance end
		end
	end
	return best
end

local function Snap(x)
	return math.floor(x / GRID) * GRID + GRID / 2
end

-- The oid of the field whose gate the posts are being chosen from, if any (production_sites.lua)
local function Chosen()
	local gateID = Spring.GetGameRulesParam("siteAnchor") or 0
	for _, plan in ipairs(gateID ~= 0 and plans or {}) do
		if plan.gateID == gateID then return plan.oid end
	end
end

-- Is this unit, or a part of it, the first of those selected?
local function IsSelected(unitID)
	local selected = Spring.GetSelectedUnits()[1]
	return selected and (selected == unitID or Spring.GetUnitRulesParam(selected, "anchorUnit") == unitID)
end

-- What is being placed, and what would come of it: x, z, result (from FieldPlan.Try), and the
-- unit ID of the post if it is one to join; or nil if it is nothing to do with us
local function Aim()
	local _, cmdID = Spring.GetActiveCommand()
	if not cmdID then return nil end
	local mx, my = Spring.GetMouseState()
	local kind = KIND[-cmdID]
	if not kind then return nil end
	local unitID = kind == "field" and PostAt(mx, my)
	if unitID then
		local x, _, z = Spring.GetUnitPosition(unitID)
		x, z = Snap(x), Snap(z)
		return x, z, FieldPlan.Try(plans, x, z, true, Chosen(), kind, RoadAt), unitID
	else
		local what, pos = Spring.TraceScreenRay(mx, my, true)
		if what ~= "ground" then return nil end
		local x, z = Snap(pos[1]), Snap(pos[3])
		local result = FieldPlan.Try(plans, x, z, false, Chosen(), kind, RoadAt)
		if result.ok and Spring.TestBuildOrder(-cmdID, x, pos[2], z, 0) == 0 then
			result.ok, result.reason = false, "the ground is blocked"
		end
		return x, z, result
	end
	return nil
end

local function PostVertices(x, z)
	local y = math.max(Spring.GetGroundHeight(x, z), 0)
	gl.Vertex(x, y, z)
	gl.Vertex(x, y + POST_HEIGHT, z)
end

function gadget:DrawWorld()
	local x, z, result = Aim()
	gl.DepthTest(true) -- (hidden behind hills and buildings, unlike the preview)
	for _, plan in ipairs(plans) do
		if not (result and result.plan == plan) then -- the preview draws that one
			for _, edge in ipairs(plan.planned) do
				Edge(edge[1], edge[2], PLANNED, 2)
			end
			if plan.kind ~= "field" and plan.formed and IsSelected(plan.gateID) then
				Outline(plan.outline, PLANNED, 2)
			end
		end
	end
	gl.LineWidth(1)
	gl.Color(1, 1, 1, 1)
	if not x then return end
	local colour = result.ok and GREEN or RED
	gl.DepthTest(false)
	if result.other then
		Outline(result.other, RED, 2)
	end
	if result.shape then
		local corners, n, at = result.shape, #result.shape, result.index
		local before, after = corners[(at - 2) % n + 1], corners[at % n + 1]
		for i, a in ipairs(corners) do
			local j = i % n + 1
			if i ~= at and j ~= at then
				Edge(a, corners[j], WHITE, 2)
			end
		end
		if #result.plan.corners > 2 then -- (it was closed already, so an edge has been split)
			Edge(before, after, GREY, 1)
		end
		Edge(before, corners[at], colour, 3)
		if n > 2 then
			Edge(corners[at], after, colour, 3)
		end
	elseif result.plan then -- it does not fit anywhere
		Outline(FieldPlan.Shape(result.plan.corners) or result.plan.corners, WHITE, 2)
	end
	gl.Color(colour[1], colour[2], colour[3], colour[4])
	gl.LineWidth(3)
	gl.BeginEnd(GL.LINES, PostVertices, x, z)
	gl.LineWidth(1)
	gl.Color(1, 1, 1, 1)
	gl.DepthTest(true)
end

function gadget:DrawScreen()
	local x, _, result, postID = Aim()
	if not x or (result.ok and not postID) then return end
	local mx, my = Spring.GetMouseState()
	if result.ok then
		gl.Color(0.5, 1, 0.5, 1)
		gl.Text("Join this post to the field", mx + 24, my - 24, 14, "o")
	else
		gl.Color(1, 0.4, 0.35, 1)
		gl.Text((postID and "Can't join this post: " or "Can't place that here: ") .. result.reason, mx + 24, my - 24, 14, "o")
	end
	gl.Color(1, 1, 1, 1)
end

-- A click on an existing post with a new one to place. Any other click is the engine's.
function gadget:MousePress(mx, my, button)
	if button ~= 1 then return false end
	local _, cmdID = Spring.GetActiveCommand()
	if cmdID ~= -postDefID then return false end
	local x, _, result, postID = Aim()
	if not (x and postID) then return false end
	if result.ok then
		-- (not Spring.GiveOrder: the engine refuses orders from the unsynced half of LuaRules)
		Spring.SendLuaRulesMsg("joinpost " .. postID)
		local _, _, _, shift = Spring.GetModKeyState()
		if not shift then Spring.SetActiveCommand(nil) end -- as after placing one
	end
	return true
end

-- Says when there is a post to place, so that no field is sown meanwhile
local saidPlacing = false
function gadget:Update()
	local _, cmdID = Spring.GetActiveCommand()
	local placing = cmdID == -postDefID
	if placing ~= saidPlacing then
		saidPlacing = placing
		Spring.SendLuaRulesMsg("placingposts " .. (placing and 1 or 0))
	end
end

-- Does nothing, but has to be here. After a press that a gadget takes, the gadget handler gives
-- it every click until the button is released, and it is only told of that if some gadget has
-- this call-in. Without it no click after the first ever reaches the game again.
function gadget:MouseRelease(mx, my, button)
end

function gadget:Initialize()
	gadgetHandler:RegisterGlobal("RoadOnSquare", RoadAt) -- for gui_site_parts.lua
	gadgetHandler:AddSyncAction("FieldPlan", OnPlan)
	gadgetHandler:AddSyncAction("FieldPlanGone", OnPlanGone)
	gadgetHandler:AddSyncAction("RoadBand", OnBand)
	gadgetHandler:AddSyncAction("RoadBandGone", OnBandGone)
	gadgetHandler:AddSyncAction("RoadBandsAfresh", OnBandsAfresh)
end

function gadget:Shutdown()
	gadgetHandler:DeregisterGlobal("RoadOnSquare")
	gadgetHandler:RemoveSyncAction("FieldPlan")
	gadgetHandler:RemoveSyncAction("FieldPlanGone")
	gadgetHandler:RemoveSyncAction("RoadBand")
	gadgetHandler:RemoveSyncAction("RoadBandGone")
	gadgetHandler:RemoveSyncAction("RoadBandsAfresh")
end
