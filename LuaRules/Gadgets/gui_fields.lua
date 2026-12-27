function gadget:GetInfo()
	return {
		name = "Fields: post preview",
		desc = "Shows what a field post would do to its field before it is placed",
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
-- While a field post is being placed, or Join Post is being aimed at one, draws the
-- outline of the field that it would join:
--   white   the edges as they are
--   grey    the edge that would be split
--   green   the edges that would replace it
--   red     the same, if it is not allowed, with the reason by the cursor (and the outline
--           of another field that is in the way)
--
-- production_fields.lua keeps it up to date:
--   FieldPlan      oid, formed, open, corners, outline   see fieldplan.lua. formed and open
--                  are 0 or 1; the last two are text, "x z p x z p ...", with g for p at the gate
--   FieldPlanGone  oid
--------------------------------------------------------------------------------

local FieldPlan = VFS.Include("LuaRules/Includes/fieldplan.lua", nil, VFS.ZIP)

local GRID = 16
local LINE_STEP, LINE_HEIGHT = 16, 3 -- lines follow the ground, this far above it
local POST_HEIGHT = 24

local WHITE = { 1, 1, 1, 0.8 }
local GREY  = { 0.7, 0.7, 0.7, 0.4 }
local GREEN = { 0.3, 1, 0.3, 0.95 }
local RED   = { 1, 0.25, 0.2, 0.95 }

local postDefID = UnitDefNames["field_post"].id

local plans = {} -- in oid order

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

local function OnPlan(_, oid, formed, open, corners, outline)
	Drop(oid)
	plans[#plans + 1] = { oid = oid, formed = formed == 1, open = open == 1,
		corners = Points(corners), outline = Points(outline) }
	table.sort(plans, function(a, b) return a.oid < b.oid end)
end

local function OnPlanGone(_, oid)
	Drop(oid)
end

local function Snap(x)
	return math.floor(x / GRID) * GRID + GRID / 2
end

-- What is being placed, and what would come of it: x, z, result (from FieldPlan.Try), or
-- nil if it is nothing to do with us
local function Aim()
	local _, cmdID = Spring.GetActiveCommand()
	if not cmdID then return nil end
	local mx, my = Spring.GetMouseState()
	if cmdID == -postDefID then
		local what, pos = Spring.TraceScreenRay(mx, my, true)
		if what ~= "ground" then return nil end
		local x, z = Snap(pos[1]), Snap(pos[3])
		local result = FieldPlan.Try(plans, x, z)
		if result.ok and Spring.TestBuildOrder(postDefID, x, pos[2], z, 0) == 0 then
			result.ok, result.reason = false, "the ground is blocked"
		end
		return x, z, result
	elseif cmdID == Spring.GetGameRulesParam("CMD_JOIN_POST") then
		local what, unitID = Spring.TraceScreenRay(mx, my)
		if what ~= "unit" or Spring.GetUnitDefID(unitID) ~= postDefID then return nil end
		local x, _, z = Spring.GetUnitPosition(unitID)
		x, z = Snap(x), Snap(z)
		return x, z, FieldPlan.Try(plans, x, z, true)
	end
	return nil
end

local function EdgeVertices(a, b)
	local steps = math.max(math.ceil(math.sqrt((b.x - a.x) ^ 2 + (b.z - a.z) ^ 2) / LINE_STEP), 1)
	for i = 0, steps do
		local x, z = a.x + (b.x - a.x) * i / steps, a.z + (b.z - a.z) * i / steps
		gl.Vertex(x, math.max(Spring.GetGroundHeight(x, z), 0) + LINE_HEIGHT, z)
	end
end

local function Edge(a, b, colour, width)
	gl.Color(colour[1], colour[2], colour[3], colour[4])
	gl.LineWidth(width)
	gl.BeginEnd(GL.LINE_STRIP, EdgeVertices, a, b)
end

local function PostVertices(x, z)
	local y = math.max(Spring.GetGroundHeight(x, z), 0)
	gl.Vertex(x, y, z)
	gl.Vertex(x, y + POST_HEIGHT, z)
end

local function Outline(points, colour, width)
	for i, a in ipairs(points) do
		if #points > 2 or i < #points then
			Edge(a, points[i % #points + 1], colour, width)
		end
	end
end

function gadget:DrawWorld()
	local x, z, result = Aim()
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
	local x, _, result = Aim()
	if x and not result.ok then
		local mx, my = Spring.GetMouseState()
		gl.Color(1, 0.4, 0.35, 1)
		gl.Text("Can't place a post here: " .. result.reason, mx + 24, my - 24, 14, "o")
		gl.Color(1, 1, 1, 1)
	end
end

function gadget:Initialize()
	gadgetHandler:AddSyncAction("FieldPlan", OnPlan)
	gadgetHandler:AddSyncAction("FieldPlanGone", OnPlanGone)
end

function gadget:Shutdown()
	gadgetHandler:RemoveSyncAction("FieldPlan")
	gadgetHandler:RemoveSyncAction("FieldPlanGone")
end
