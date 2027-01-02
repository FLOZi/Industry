function gadget:GetInfo()
	return {
		name = "Deliver",
		desc = "-",
		author = "FLOZi",
		date = "05 Sept 2018",
		license = "GNU GPL v2",
		layer = 1,
		enabled = true
	}
end

if (gadgetHandler:IsSyncedCode()) then
--SYNCED


-- Synced Read
local GetUnitDefID		= Spring.GetUnitDefID
local GetUnitPosition		= Spring.GetUnitPosition
local GetUnitsInCylinder	= Spring.GetUnitsInCylinder
local GetFeaturesInCylinder	= Spring.GetFeaturesInCylinder
local GetFeatureBlocking	= Spring.GetFeatureBlocking
local ValidUnitID		= Spring.ValidUnitID
local GetGroundHeight		= Spring.GetGroundHeight

-- Synced Ctrl
local SetUnitMoveGoal		= Spring.SetUnitMoveGoal
local GiveOrderToUnit		= Spring.GiveOrderToUnit


-- Commands
local CMD_DELIVER = GG.CustomCommands.GetCmdID("CMD_DELIVER")
local CMD_RETURN = GG.CustomCommands.GetCmdID("CMD_RETURN")
local CMD_BUILD = GG.CustomCommands.GetCmdID("CMD_BUILD")

local localCMDs = {}
if CMD_DELIVER then
	localCMDs[CMD_DELIVER] = true
	localCMDs[CMD_RETURN] = true
	localCMDs[CMD_BUILD] = true
end

-- Constants
local STOP_DIST = 5
local MIN_DIST2 = 20^2

-- Where to go to be at a building: x, z and half-width. Arriving is measured from the edge, not
-- from the centre: the centre of a building is inside it, where nothing can walk, so a worker
-- sent there stops at the wall and never counts as arrived.
-- It is the whole footprint, unless customParams.solid says which part of it is built on (the
-- windmill, whose footprint is mostly the ground its tail sweeps).
local solidParts = {} -- by unitDefID; false: all of it
local function Place(unitID)
	local x, _, z = GetUnitPosition(unitID)
	local defID = GetUnitDefID(unitID)
	local ud = UnitDefs[defID]
	if not ud then return x, z, 0, 0, 0 end
	local solid = solidParts[defID]
	if solid == nil then
		solid = ud.customParams and ud.customParams.solid and table.unserialize(ud.customParams.solid) or false
		solidParts[defID] = solid
	end
	if not solid then
		-- (the 4th and 5th: the half-width in x and in z as it stands, for the spot on its edge: a 128x64 shelter is not 128 square)
		local hx, hz = (ud.xsize or 0) * 4, (ud.zsize or 0) * 4
		if Spring.GetUnitBuildFacing(unitID) % 2 == 1 then hx, hz = hz, hx end
		return x, z, math.max(hx, hz) -- xsize is in 8-elmo squares
			, hx, hz
	end
	-- its place is given for a building that faces south (0); 1 is east, 2 north, 3 west
	local dx, dz = solid.x, solid.z
	for _ = 1, Spring.GetUnitBuildFacing(unitID) do dx, dz = dz, -dx end
	return x + dx, z + dz, solid.size / 2, solid.size / 2, solid.size / 2
end

-- rec = {x, z, half}: the target's centre and half-width
local function AtTarget(x, z, rec)
	local dx = math.max(math.abs(x - rec.x) - rec.half, 0)
	local dz = math.max(math.abs(z - rec.z) - rec.half, 0)
	return dx * dx + dz * dz < MIN_DIST2
end

-- The engine may stop a unit some way short of where it was sent (the goal is a radius, and
-- a crowded or awkward spot can end the move early), or it may crawl the last stretch. A
-- worker like that would otherwise take forever to count as arrived. So: close enough, or
-- hardly progressing for a while (less than STALL_DIST in STALL_FRAMES) and not far off.
local STALL_FRAMES = 90
local STALL_DIST = 8
local GIVE_UP_DIST = 150 -- elmos from the target's edge
local EDGE_GOAL_SLACK = 4 -- on top of the goal's radius (STOP_DIST)
local function Arrived(rec, x, z)
	if AtTarget(x, z, rec) then return true end
	-- Standing on the spot it was sent to (an edge goal: see EdgeGoal) is arriving, however the target's own
	-- box is drawn: the unit of 8 Jan stood on its goal 20.2 from a 20 elmo test and "got nowhere" (hypothesis: that was why)
	if rec.edgeX and rec.goalX == rec.edgeX and rec.goalZ == rec.edgeZ
		and (x - rec.edgeX) ^ 2 + (z - rec.edgeZ) ^ 2 <= (STOP_DIST + EDGE_GOAL_SLACK) ^ 2 then
		return true
	end
	local frame = Spring.GetGameFrame()
	if not rec.winFrame then
		rec.winX, rec.winZ, rec.winFrame = x, z, frame
		return false
	end
	if frame - rec.winFrame < STALL_FRAMES then return false end
	local mx, mz = x - rec.winX, z - rec.winZ
	local stalled = mx * mx + mz * mz < STALL_DIST * STALL_DIST
	rec.winX, rec.winZ, rec.winFrame = x, z, frame -- start a new window
	if not stalled then return false end
	local dx = math.max(math.abs(x - rec.x) - rec.half, 0)
	local dz = math.max(math.abs(z - rec.z) - rec.half, 0)
	return dx * dx + dz * dz < GIVE_UP_DIST * GIVE_UP_DIST
end

-- Sending a unit somewhere makes the engine plan a path, so the order is repeated only now
-- and then (in case it has been lost), not every time we are asked
local REISSUE_FRAMES = 60

-- Anyone who works in a fenced field, or is fetching from it or bringing something to it,
-- uses its gate: returns where to go next to do so, or nil to go straight there.
local function WayByGate(unitID, rec)
	if not GG.WayByGate then return nil end -- (production_fields.lua is not loaded)
	local worker = GG.State.GetByUnit(unitID)
	local x, _, z = GetUnitPosition(unitID)
	for _, oid in ipairs({ worker and worker.workplaceOid or 0, rec.sourceOid or 0, rec.targetOid or 0 }) do
		local field = GG.State.Get(oid)
		if field then
			local gx, gz = GG.WayByGate(field, rec, x, z, rec.x, rec.z)
			if gx then return gx, gz end
		end
	end
	return nil
end

-- What is standing within `radius` of x, z, for the infolog
local function WhatIsNear(unitID, x, z, radius)
	local near = {}
	for _, id in ipairs(GetUnitsInCylinder(x, z, radius) or {}) do
		if id ~= unitID then
			local ud = UnitDefs[GetUnitDefID(id)]
			local ux, _, uz = GetUnitPosition(id)
		near[#near + 1] = string.format("%s#%d at (%.0f, %.0f)", ud and ud.name or "?", id, ux or -1, uz or -1)
		end
	end
	return #near > 0 and table.concat(near, ", ", 1, math.min(#near, 12)) or "nothing"
end

-- Someone who is caught on something, too far off to count as arrived, would stay there for good:
-- the engine gives up on a move that gets nowhere, but only after some 8 seconds, and each repeat of
-- the order (REISSUE_FRAMES) starts that count again, with the same path. So whoever has got nowhere
-- for a while is sent to a spot to one side first, and then on their way from there.
-- (STUCK_FRAMES has to be more than two of Arrived's windows, or this would keep someone who is
-- held up close to the target from counting as arrived.)
local STUCK_DIST, STUCK_FRAMES = 16, 240 -- not getting further than this in eight seconds
local ASIDE_FRAMES = 240 -- and this long at most to get to that spot
local ASIDE_NEAR = 10 -- near enough to it
local ASIDE_DIST, ASIDE_MORE, ASIDE_MOST = 40, 16, 104 -- how far away it is: more at each try
local ASIDE_ANGLES = { 90, -90, 135, -135, 180 } -- from the way they were going; the next one at each try

-- WHAT IS AROUND SOMEONE WHO GOT NOWHERE. "Within 40 elmos: nothing" says only that no unit is that close; the
-- jams in the infologs of 30 Dec had nothing else to go on (one at the east cottage, which proved to be on a
-- hillside; two at the cottage by the yard and at the mill that are still unexplained). So, for the first
-- few at each place (a 64-elmo square) and each unit, and only so many in a game, what is round them in the
-- engine's own eyes: the ground in eight directions (. walkable, s too steep, x the engine refuses it for
-- some other reason), what feature and building is near and how the buildings are turned, what the
-- engine's move says of itself, and whether it can find a path from here to where they are going. Every
-- engine call is one that may not be there, so all of it is guarded and a failure only shortens the report.
local DUMPS_PER_PLACE, DUMPS_PER_UNIT, DUMPS_IN_ALL, PLACE_SIZE = 2, 3, 30, 64
local dumped = { places = {}, units = {}, total = 0 }
local DIRECTIONS = { { "N", 0, -1 }, { "NE", 1, -1 }, { "E", 1, 0 }, { "SE", 1, 1 }, { "S", 0, 1 }, { "SW", -1, 1 }, { "W", -1, 0 }, { "NW", -1, -1 } }
local MAX_NORMAL_Y = math.cos(math.rad(17)) -- what folk climb (GameData/MoveDefs.lua)

local function GroundSymbol(defID, x, z)
	if x < 0 or z < 0 or x >= Game.mapSizeX or z >= Game.mapSizeZ then return "edge" end
	local _, ny = Spring.GetGroundNormal(x, z)
	if ny and ny < MAX_NORMAL_Y then return string.format("s%.0f", math.deg(math.acos(math.min(ny, 1)))) end
	if Spring.TestMoveOrder and not Spring.TestMoveOrder(defID, x, GetGroundHeight(x, z), z) then return "x" end
	return "."
end

local function Say(text) Spring.Echo("[industry]   stuck: " .. text) end

local function StuckSurroundings(unitID, rec, x, z)
	local defID = GetUnitDefID(unitID)
	local ud = UnitDefs[defID]
	local _, ny = Spring.GetGroundNormal(x, z)
	local ring = {}
	for _, d in ipairs(DIRECTIONS) do
		local len = math.sqrt(d[2] * d[2] + d[3] * d[3])
		ring[#ring + 1] = string.format("%s %s %s", d[1], GroundSymbol(defID, x + d[2] / len * 24, z + d[3] / len * 24), GroundSymbol(defID, x + d[2] / len * 56, z + d[3] / len * 56))
	end
	Say(string.format("ground here %s, normal y %.3f, height %.1f; ground 24 and 56 elmos off: %s", GroundSymbol(defID, x, z), ny or -1, GetGroundHeight(x, z), table.concat(ring, "; ")))

	if GetFeaturesInCylinder then
		local list = {}
		for _, id in ipairs(GetFeaturesInCylinder(x, z, 80) or {}) do
			local fd = FeatureDefs[Spring.GetFeatureDefID(id)]
			local fx, _, fz = Spring.GetFeaturePosition(id)
			list[#list + 1] = string.format("%s at (%.0f, %.0f)%s", fd and fd.name or "?", fx, fz, GetFeatureBlocking(id) and " blocking" or "")
		end
		Say("features within 80: " .. (#list > 0 and table.concat(list, ", ", 1, math.min(#list, 10)) or "none"))
	end

	local buildings = {}
	for _, id in ipairs(GetUnitsInCylinder(x, z, 160) or {}) do
		local bd = UnitDefs[GetUnitDefID(id)]
		if id ~= unitID and bd and (bd.speed or 0) == 0 then
			local bx, _, bz = GetUnitPosition(id)
			local facing = Spring.GetUnitBuildFacing(id) or 0
			local w, d = bd.xsize * 8, bd.zsize * 8
			if facing % 2 == 1 then w, d = d, w end
			buildings[#buildings + 1] = string.format("%s#%d at (%.0f, %.0f) facing %d, %dx%d elmos, so x %.0f-%.0f z %.0f-%.0f, yardmap %s, unit blocking %s",
				bd.name, id, bx, bz, facing, w, d, bx - w / 2, bx + w / 2, bz - d / 2, bz + d / 2,
				bd.yardmap and string.sub(tostring(bd.yardmap), 1, 1) .. "..." or "?",
				Spring.GetUnitBlocking and tostring((Spring.GetUnitBlocking(id))) or "?")
		end
	end
	Say("buildings within 160: " .. (#buildings > 0 and table.concat(buildings, "; ", 1, math.min(#buildings, 6)) or "none"))

	local data = Spring.GetUnitMoveTypeData and Spring.GetUnitMoveTypeData(unitID)
	if data then
		local keys = {}
		for k, v in pairs(data) do if type(v) ~= "table" then keys[#keys + 1] = k end end
		table.sort(keys)
		local parts = {}
		for _, k in ipairs(keys) do parts[#parts + 1] = k .. "=" .. tostring(data[k]) end
		Say("the engine's move data: " .. table.concat(parts, " "))
	end
	local vx, _, vz, speed = Spring.GetUnitVelocity(unitID)
	Say(string.format("velocity (%.2f, %.2f), %.2f a frame; the unit's footprint %s x %s, move class %s",
		vx or 0, vz or 0, speed or 0, tostring(ud and ud.xsize), tostring(ud and ud.zsize), tostring(ud and ud.moveDef and ud.moveDef.name or (ud and ud.moveDef))))

	if Spring.RequestPath then
		local moveDef = ud and ud.moveDef and (ud.moveDef.name or ud.moveDef.id) or "folk"
		local path = Spring.RequestPath(moveDef, x, GetGroundHeight(x, z), z, rec.x, GetGroundHeight(rec.x, rec.z), rec.z)
		local points
		if type(path) == "table" or type(path) == "userdata" then
			local get = path.GetPathWayPoints
			if get then points = get(path) end
		end
		Say(string.format("path from here to the target: %s%s", type(path),
			type(points) == "table" and string.format(", %d waypoints, the last at (%.0f, %.0f)", #points, (points[#points] or {})[1] or -1, (points[#points] or {})[3] or -1) or ""))
	end
end

-- Rate limited: see above
local function ReportSurroundings(unitID, rec, x, z)
	local place = math.floor(x / PLACE_SIZE) .. "," .. math.floor(z / PLACE_SIZE)
	if dumped.total >= DUMPS_IN_ALL or (dumped.places[place] or 0) >= DUMPS_PER_PLACE or (dumped.units[unitID] or 0) >= DUMPS_PER_UNIT then return end
	dumped.total = dumped.total + 1
	dumped.places[place] = (dumped.places[place] or 0) + 1
	dumped.units[unitID] = (dumped.units[unitID] or 0) + 1
	local ok, err = pcall(StuckSurroundings, unitID, rec, x, z)
	if not ok then Say("(the rest could not be found out: " .. tostring(err) .. ")") end
end

local function StepAside(unitID, rec, x, z, frame)
	local try = rec.asideTries or 0
	rec.asideTries = try + 1
	rec.direct = true -- if it was on the way to a field's gate, no more of that: see WayByGate
	rec.goalX = nil -- whatever comes next, the order is given afresh
	rec.edgeChecked = nil -- and the spot to stand at is found afresh, from where it is now
	rec.hereX = nil
	Spring.Echo(string.format("[industry] unit %d got nowhere at (%.0f, %.0f) on its way to (%.0f, %.0f), so it steps aside (try %d). Within 40 elmos: %s",
		unitID, x, z, rec.x, rec.z, rec.asideTries, WhatIsNear(unitID, x, z, 40)))
	ReportSurroundings(unitID, rec, x, z)
	local ahead = math.atan2(rec.x - x, rec.z - z)
	local dist = math.min(ASIDE_DIST + try * ASIDE_MORE, ASIDE_MOST)
	for i = 0, #ASIDE_ANGLES - 1 do
		local angle = ahead + math.rad(ASIDE_ANGLES[(try + i) % #ASIDE_ANGLES + 1])
		local ax, az = x + math.sin(angle) * dist, z + math.cos(angle) * dist
		if ax >= 0 and az >= 0 and ax < Game.mapSizeX and az < Game.mapSizeZ
			and Spring.TestMoveOrder(GetUnitDefID(unitID), ax, GetGroundHeight(ax, az), az) then
			rec.asideX, rec.asideZ, rec.asideUntil = ax, az, frame + ASIDE_FRAMES
			SetUnitMoveGoal(unitID, ax, 0, az, STOP_DIST)
			return
		end
	end
end

-- Sees to anyone who is stuck. Returns true while they are stepping aside
local function GettingUnstuck(unitID, rec, frame)
	local x, _, z = GetUnitPosition(unitID)
	if rec.asideUntil then
		if frame < rec.asideUntil and (x - rec.asideX) ^ 2 + (z - rec.asideZ) ^ 2 > ASIDE_NEAR ^ 2 then return true end
		rec.asideUntil = nil
	end
	if not rec.hereX or (x - rec.hereX) ^ 2 + (z - rec.hereZ) ^ 2 > STUCK_DIST ^ 2 then
		rec.hereX, rec.hereZ, rec.hereFrame = x, z, frame
	elseif frame - rec.hereFrame > STUCK_FRAMES then
		StepAside(unitID, rec, x, z, frame)
	end
	return rec.asideUntil ~= nil
end

-- WHERE TO STAND AT A BUILDING WHOSE MIDDLE CANNOT BE STOOD ON. The goal is the middle of the target (its solid part), with
-- a radius of its half-width and a little: but when that middle is in a footprint the engine refuses, the closest the
-- engine's path can bring someone may be farther from the middle than that, and then they have done all they can and
-- never arrive (the mill of 31 Dec: the roundhouse is 64 across, the radius 37, and the folk beside it, 68 from its middle
-- on a bank, were told "failed" with one waypoint, their own place). So then the goal is a spot just off the edge, the nearest one
-- to them that folk can stand on, and the radius is a small one. (Not yet seen in the engine.)
local EDGE_OFF, EDGE_STEP = 12, 16

local function CanStand(defID, x, z)
	if x < 0 or z < 0 or x >= Game.mapSizeX or z >= Game.mapSizeZ then return false end
	local _, ny = Spring.GetGroundNormal(x, z)
	if ny and ny < MAX_NORMAL_Y then return false end
	return not Spring.TestMoveOrder or Spring.TestMoveOrder(defID, x, GetGroundHeight(x, z), z)
end

-- Returns x, z of the spot, or nil to go to the middle as before (it can be stood on, or no spot on the edge can). Kept in rec
-- until the unit has had to step aside, when it is found afresh from where it is then.
local function EdgeGoal(unitID, rec, x, z)
	if rec.edgeChecked then return rec.edgeX, rec.edgeZ end
	rec.edgeChecked = true
	local defID = GetUnitDefID(unitID)
	-- (the middle of the yard can be stood on, but it has a fence round it: whoever brings something over that would otherwise be
	-- sent round to the gateway first, or nowhere at all if the gateway is shut off by something)
	local target = rec.targetOid and GG.State.Get(rec.targetOid)
	local def = target and UnitDefNames[target.defName]
	local fenced = def and def.customParams.walls
	if not fenced and CanStand(defID, rec.x, rec.z) then return nil end
	-- the footprint as it is (a rectangle: x 8592-8720 z 2400-2464 for the shelter), not a square of its longer side, which put
	-- the ring 44 elmos off its short sides and its corners 76 off the middle both ways
	local hx, hz = rec.half, rec.half
	local tid = rec.targetOid and GG.State.UnitOf(rec.targetOid)
	if tid and ValidUnitID(tid) then
		local _, _, _, px, pz = Place(tid)
		if px and pz and px > 0 and pz > 0 and math.max(px, pz) == rec.half then hx, hz = px, pz end
	end
	local reachX, reachZ = hx + EDGE_OFF, hz + EDGE_OFF
	local best, bestD
	local function try(px, pz)
		local d = (px - x) ^ 2 + (pz - z) ^ 2
		if (not bestD or d < bestD) and CanStand(defID, px, pz) then best, bestD = { px, pz }, d end
	end
	for t = -reachX, reachX, EDGE_STEP do
		try(rec.x + t, rec.z - reachZ); try(rec.x + t, rec.z + reachZ)
	end
	for t = -reachZ, reachZ, EDGE_STEP do
		try(rec.x - reachX, rec.z + t); try(rec.x + reachX, rec.z + t)
	end
	if best then rec.edgeX, rec.edgeZ = best[1], best[2] end
	return rec.edgeX, rec.edgeZ
end

local function GoTo(unitID, rec)
	local frame = Spring.GetGameFrame()
	if GettingUnstuck(unitID, rec, frame) then return end
	local radius = STOP_DIST
	local x, z = WayByGate(unitID, rec)
	if not x then
		local ux, _, uz = GetUnitPosition(unitID)
		x, z = EdgeGoal(unitID, rec, ux, uz)
		if not x then
			x, z, radius = rec.x, rec.z, rec.half + STOP_DIST
		end
	end
	if rec.goalX == x and rec.goalZ == z and frame - rec.goalFrame < REISSUE_FRAMES then return end
	rec.goalX, rec.goalZ, rec.goalFrame = x, z, frame
	SetUnitMoveGoal(unitID, x, 0, z, radius)
end

-- A trip that takes suspiciously long says where everyone is, once in a while, so that a
-- worker that cannot get where it is going shows up in the infolog. Taking long is not slow
-- if the folk are walking all the time: the town is a thousand elmos across, and the starving
-- walk at 0.7 of normal (settlement.lua), which is 1000 elmos in 2400 frames. So what is told
-- is a trip that took long AND had them walking at less than SLOW_SHARE of their top speed on
-- average (standing, or held up, or going back and forth).
-- (Spring.GetUnitVelocity is in elmos a frame and maxSpeed in elmos a second: the report used
-- to print the one beside the other, and so showed 0.42 of 12.6 for folk who were going full tilt.)
local SLOW_FRAMES = 2400
local SLOW_SHARE = 0.6
local GAME_SPEED = 30
local function ReportIfSlow(unitID, delivery, x, z)
	local frame = Spring.GetGameFrame()
	if not delivery.started then
		delivery.started, delivery.walked = frame, 0
	end
	if delivery.lastX then
		delivery.walked = delivery.walked + math.sqrt((x - delivery.lastX) ^ 2 + (z - delivery.lastZ) ^ 2)
	end
	delivery.lastX, delivery.lastZ = x, z
	if frame - delivery.started >= SLOW_FRAMES and frame - (delivery.reported or 0) >= SLOW_FRAMES then
		delivery.reported = frame
		local data = Spring.GetUnitMoveTypeData and Spring.GetUnitMoveTypeData(unitID)
		-- (maxSpeed is for the fastest road; bare ground is groundspeedmod of it: roadgrades.lua)
		local unitDef = UnitDefs[GetUnitDefID(unitID)]
		local groundMod = tonumber(unitDef and unitDef.customParams and unitDef.customParams.groundspeedmod) or 1
		local top = data and data.maxSpeed and data.maxSpeed / GAME_SPEED * groundMod -- elmos a frame
		local elapsed = frame - delivery.started
		if top and delivery.walked >= SLOW_SHARE * top * elapsed then return end -- long, not slow
		local rec = delivery.stage == "toSource" and delivery.src or delivery
		local dx = math.max(math.abs(x - rec.x) - rec.half, 0)
		local dz = math.max(math.abs(z - rec.z) - rec.half, 0)
		local _, _, _, speed = Spring.GetUnitVelocity(unitID)
		local _, ny = Spring.GetGroundNormal(x, z)
		local worker = GG.State.GetByUnit(unitID)
		local normal = unitDef and unitDef.speed and unitDef.speed * groundMod
		Spring.Echo("[industry]   near the stuck unit (100 elmos): " .. WhatIsNear(unitID, x, z, 100))
		Spring.Echo(string.format("[industry] slow delivery: unit %d (%s) for %d frames at (%.0f, %.0f); target at (%.0f, %.0f) half %d, %.0f from its edge; walked %.0f elmos in that (%.2f a frame; its top is %s, normal %s); moving at %.2f a frame now; hunger %s; ground normal y %.3f, ground height %.0f",
			unitID, tostring(delivery.stage or "site"), elapsed, x, z, rec.x, rec.z, rec.half, math.sqrt(dx * dx + dz * dz),
			delivery.walked, delivery.walked / elapsed, top and string.format("%.2f", top) or "?", normal and string.format("%.2f", normal / GAME_SPEED) or "?",
			speed or -1, worker and tostring(worker.hunger) or "?", ny or -1, Spring.GetGroundHeight(x, z)))
	end
end
local WAYPOINT_DIST = 100
local DELIVER_TIME = 3000 -- time in ms to deliver an item once inside

-- Variables
-- Per-worker progress through the current command, keyed by the worker's unitID (that
-- is what the engine hands us). Each record names its target by oid, not unit ID: the
-- engine reuses unit IDs, so a unit ID that outlives its unit can end up pointing at
-- a different building.
local deliverys = {} -- deliverys[unitID] = {targetOid, baseOid, x, z, resource, amount}
local buildsites = {} -- buildsites[unitID] = {targetOid, x, z}
local returning = {} -- returning[unitID] = {targetOid, x, z}

-- Is the object still there, with a live unit behind it?
local function IsAlive(oid)
	local unitID = GG.State.UnitOf(oid)
	return unitID ~= nil and ValidUnitID(unitID) and not Spring.GetUnitIsDead(unitID)
end


-- Picks what to carry to a site: its first missing material (in goods order) that the
-- base holds. Returns the goods and the amount, or nil if there is nothing to bring.
local function ChooseGoods(target, base, carryWeight)
	for _, goods in ipairs(GG.Goods.List()) do
		local need = target.needs[goods] or 0
		if need > 0 then
			local amount = math.min(GG.Goods.Load(carryWeight, goods), need, base:Stock(goods)) -- (the last few are better than none)
			if amount > 0 then
				return goods, amount
			end
		end
	end
	return nil
end


-- Fetching: CMD_DELIVER with params {target, source, goods index}. The worker walks to
-- the source, picks the goods up there, and carries them to the target. The stock at the
-- source and the space at the target are reserved for the whole trip, so nobody else is
-- promised them. delivery.stage is "toSource" and then "carry".
-- What a worker has in hand: the goods and how much, or nil
local function Carrying(worker)
	for goods, amount in pairs(worker.resources) do
		if amount > 0 then return goods, amount end
	end
	return nil
end

local function AllowFetch(unitID, worker, cp, targetID, sourceID, goods)
	local target = GG.GetObjectFromID(targetID)
	local source = GG.GetObjectFromID(sourceID)
	if not target or not source or not goods or target == source then
		return false
	end
	-- A game saved while it was on the way back with its load: it has been to the source already
	local held, heldAmount = Carrying(worker)
	if held then
		if held ~= goods or not target:ReserveIncoming(goods, heldAmount) then return false end
		local tx, tz, targetHalf = Place(targetID)
		deliverys[unitID] = {
			stage = "carry",
			sourceOid = source.oid,
			targetOid = target.oid, x = tx, z = tz, half = targetHalf,
			resource = goods, amount = heldAmount, inReserved = true,
		}
		returning[unitID] = nil
		worker.idle = false
		return true
	end
	local load = math.floor(GG.Goods.Load(tonumber(cp.carryweight), goods) * worker:Loads()) -- (more than one, with a cart)
	local amount = math.min(load, source:Available(goods), target:Free(goods))
	if amount <= 0 or not worker:CanReceive(goods, amount) then
		return false -- nothing to fetch, or nowhere to put it (the task retries)
	end
	if not source:ReserveOutgoing(goods, amount) then return false end
	if not target:ReserveIncoming(goods, amount) then
		source:ReleaseOutgoing(goods, amount)
		return false
	end
	local sx, sz, sourceHalf = Place(sourceID)
	local tx, tz, targetHalf = Place(targetID)
	deliverys[unitID] = {
		stage = "toSource",
		sourceOid = source.oid, src = { x = sx, z = sz, half = sourceHalf, targetOid = source.oid },
		targetOid = target.oid, x = tx, z = tz, half = targetHalf,
		resource = goods, amount = amount,
		outReserved = true, inReserved = true, -- which reservations are still held
	}
	returning[unitID] = nil
	worker.idle = false
	return true
end

-- Gives back whatever a fetch still has reserved (it finished, was abandoned, or its worker died)
local function ReleaseFetch(delivery)
	if delivery.outReserved then
		local source = GG.State.Get(delivery.sourceOid)
		if source then source:ReleaseOutgoing(delivery.resource, delivery.amount) end
		delivery.outReserved = false
	end
	if delivery.inReserved then
		local target = GG.State.Get(delivery.targetOid)
		if target then target:ReleaseIncoming(delivery.resource, delivery.amount) end
		delivery.inReserved = false
	end
end


-- Callins

-- GiveOrderToUnit's own return value cannot be relied on, so what happened to an order is
-- recorded here: GG.Deliver.result[unitID] is true if this gadget accepted it, false if it
-- refused it, and nil if it never saw it (the engine dropped it first). Whoever gives an
-- order clears the entry, gives the order, and looks straight after: AllowCommand runs
-- inside GiveOrderToUnit. Only an accepted order counts as given.
--
-- A fetch's source and goods are not command parameters: the engine checks the number of
-- parameters of a unit-target command and may drop an order with more than one. They go
-- in GG.Deliver.pending[workerUnitID] for the length of the call, via GG.Deliver.Fetch.
GG.Deliver = { result = {}, pending = {}, Place = Place }
local AllowDeliveryCommand

function gadget:AllowCommand(unitID, unitDefID, teamID, cmdID, cmdParams, cmdOptions)
	local allowed = AllowDeliveryCommand(unitID, unitDefID, teamID, cmdID, cmdParams, cmdOptions)
	if localCMDs[cmdID] then
		GG.Deliver.result[unitID] = allowed and true or false
	end
	return allowed
end

-- Sends a worker to collect `goods` from the source and bring it to the target (unit IDs).
-- Returns whether the order was accepted.
GG.Deliver.Fetch = function(workerUnitID, targetUnitID, sourceUnitID, goods)
	GG.Deliver.pending[workerUnitID] = { sourceID = sourceUnitID, goods = goods }
	GG.Deliver.result[workerUnitID] = nil
	GiveOrderToUnit(workerUnitID, CMD_DELIVER, { targetUnitID }, {})
	GG.Deliver.pending[workerUnitID] = nil
	return GG.Deliver.result[workerUnitID] == true
end

AllowDeliveryCommand = function(unitID, unitDefID, teamID, cmdID, cmdParams, cmdOptions)
	if cmdID == CMD_DELIVER then
		--Spring.Echo("CMD_DELIVER issued to", unitID, deliverys[unitID])
		local ud = UnitDefs[unitDefID]
		local cp = ud.customParams
		if cp and cp.carryweight and not deliverys[unitID] then
			local targetID = cmdParams[1]
			local target = GG.GetObjectFromID(targetID)
			local worker = GG.GetObjectFromID(unitID)
			--if not worker.idle then return false end
			local fetch = GG.Deliver.pending[unitID]
			if fetch then
				return AllowFetch(unitID, worker, cp, targetID, fetch.sourceID, fetch.goods)
			end
			if not target or not IsAlive(worker.workplaceOid) then
				return false -- nothing to deliver to, or nowhere to collect from
			end
			local carryWeight = tonumber(cp.carryweight) -- units always carry a full load, or what is left to deliver
			local base = GG.State.Get(worker.workplaceOid)
			-- Check everything before recording anything: a rejected order must leave no
			-- trace (a stale deliverys[unitID] would block every later delivery).
			local resource, amount
			local held, heldAmount = Carrying(worker)
			if held and target.needs then
				-- a game saved while it was on its way here: it has its load
				resource, amount = held, heldAmount
				if (target.needs[resource] or 0) < amount then return false end
			elseif target.needs then
				-- a site: bring whichever of its missing materials the base can supply
				resource, amount = ChooseGoods(target, base, carryWeight)
				if not resource then
					return false -- all allocated already, or nothing to pick up (the task retries)
				end
			else
				-- a store, with no source named: takes bricks from the base (how the first
				-- tests did it; anything else is a fetch)
				resource = "bricks"
				amount = math.min(GG.Goods.Load(carryWeight, resource), base:Stock(resource))
				if amount <= 0 or not target:CanReceive(resource, amount) then
					return false -- nothing to pick up, or the target has no room
				end
			end
			if not (held and target.needs) and not worker:CanReceive(resource, amount) then
				return false -- already carrying, or cannot carry that much
			end
			local x, z, half = Place(targetID)
			local delivery = {}
			delivery.targetOid = target.oid
			delivery.baseOid = worker.workplaceOid --GG.Workers.GetWorkerBase(unitID)
			delivery.x = x
			delivery.z = z
			delivery.half = half
			delivery.resource = resource
			delivery.amount = amount
			deliverys[unitID] = delivery
			returning[unitID] = nil
			if target.needs then
				target.needs[resource] = target.needs[resource] - amount
				delivery.reserved = amount -- given back if the worker dies before arriving
				--Spring.Echo("target", targetID, "needs ", target.needs[resource], resource)
			end
			--Spring.Echo("Transfer", delivery.resource, delivery.amount, "from base", delivery.baseOid, "to worker", worker.name, worker.oid)
			--GG.Resources.TransferUnitResource(delivery.base, unitID, delivery.resource, delivery.amount)
			if not (held and target.needs) then
				base:TransferResource(worker.oid, delivery.resource, delivery.amount)
			end
			worker.idle = false
			--Spring.Echo("CMD_DELIVER issued to", unitID, "no really")
			return true
		else
			-- Only allow CMD_DELIVER for units with carrying capacity
			return false
		end
	elseif cmdID == CMD_RETURN then
		--Spring.Echo("CMD_RETURN issued to", unitID)
		local worker = GG.GetObjectFromID(unitID)
		-- (the jobless, who fetch the food of their home, go back to it)
		local baseOid = worker.workplaceOid or worker.homeOid
		local base = GG.State.UnitOf(baseOid) --GG.Workers.GetWorkerBase(unitID)
		if not base then
			return false -- nowhere to go home to
		end
		local x, z, half = Place(base)
		local params = {}
		params.targetOid = baseOid
		params.x = x
		params.z = z
		params.half = half
		returning[unitID] = params
		deliverys[unitID] = nil
		worker.idle = false
		return true
	elseif cmdID == CMD_BUILD then
		--Spring.Echo("CMD_BUILD issued to", unitID)
		local worker = GG.GetObjectFromID(unitID)
		local targetID = cmdParams[1]
		local target = GG.GetObjectFromID(targetID)
		if not target then
			return false -- not something that can be built
		end
		local x, z, half = Place(targetID)
		local buildsite = {}
		buildsite.targetOid = target.oid
		buildsite.x = x
		buildsite.z = z
		buildsite.half = half
		buildsites[unitID] = buildsite
		worker.idle = false
		return true
	elseif UnitDefs[unitDefID].name == "log_buildersyard" then
		if cmdID < 0 then
			local ud = UnitDefs[-cmdID]
			local cp = ud.customParams
			local yard = GG.GetObjectFromID(unitID)
			-- The engine makes this test too, but only after we have placed the site
			local x, y, z, facing = unpack(cmdParams)
			if x and Spring.TestBuildOrder(-cmdID, x, y, z, facing or 0) == 0 then
				local why = GG.Sites and GG.Sites.WhyBlocked(-cmdID, x, z, facing or 0) -- the water, if it is that
				Spring.Echo("Can't build " .. ud.name .. " there: " .. (why or "the ground is blocked"))
				return false
			end
			-- Refused, not an error: after an error here the engine lets the order through, and the
			-- yard builds it (and whatever is queued after it) by itself, with no object to go with it
			local class = GG.ObjectFactory[cp.object]
			if not class then
				Spring.Echo("Can't build " .. ud.name .. ": there is no class '" .. tostring(cp.object)
					.. "'. The gadget that makes it did not load: look for \"Failed to load\" near the top of infolog.txt")
				return false
			end
			local site = class:Begin(-cmdID,unpack(cmdParams))
			if not site then
				return false -- it can't go there
			end
			if site.finished then
				return false -- it is there at once (a coppice's marker): nothing to build
			end
			site:SetYard(yard.oid)
			yard:AddSite(site.oid)
			if site.luaPlaced then
				return false -- placed: the yard must not try to build it as well
			end
		end
		return true
	else
		-- Allow any other command
		return true
	end
end

local function GoHome(unitID)
	--Spring.Echo("DELIVERED! I'mma goin' home")
	deliverys[unitID] = nil
	GG.Delay.DelayCall(Spring.GiveOrderToUnit, {unitID, GG.CustomCommands.GetCmdID("CMD_RETURN"), {}, {}}, 5)
	--[[x, _, z = GetUnitPosition(delivery.home)
	delivery.x = x
	delivery.z = z
	delivery.outbound = false
	delivery.inbound = true -- switch states to head home]]
end

-- Whatever a worker is still carrying goes back to its workplace. Normally that is
-- nothing; it is the load of a delivery that was abandoned (target destroyed).
local function DepositCargo(worker)
	for goods, amount in pairs(worker.resources) do
		if amount > 0 then
			worker:TransferResource(worker.workplaceOid, goods, amount)
		end
	end
end

--[[function gadget:UnitIdle(unitID, unitDefID)
	if UnitDefs[unitDefID].speed > 0 then
		Spring.Echo(unitID, "is IDLE!")
		GG.Delay.DelayCall(Spring.GiveOrderToUnit, {unitID, GG.CustomCommands.GetCmdID("CMD_RETURN"), {}, {}}, 5)
	end
end]]


function gadget:CommandFallback(unitID, unitDefID, teamID, cmdID, cmdParams, cmdOptions)
	--Spring.Echo("CommandFallback",unitID, unitDefID, teamID, cmdID, cmdParams, cmdOptions)
	if not localCMDs[cmdID] then
		-- It was a different command, do nothing
		return false
	end
	local ud = UnitDefs[unitDefID]
	local cp = ud and ud.customParams
	if not cp or not cp.carryweight then
		-- Don't take any action, the unit shouldn't be able to seliver 
		--(we consider that they didn't get a delivery command)
		return false
	end
	if cmdID == CMD_DELIVER then
		local delivery = deliverys[unitID]
		if not delivery then
			return true, true -- nothing recorded (e.g. after a load): done
		end
		local x, y, z = GetUnitPosition(unitID)
		if delivery.stage == "toSource" then
			local source, target = GG.State.Get(delivery.sourceOid), GG.State.Get(delivery.targetOid)
			if not (IsAlive(delivery.sourceOid) and IsAlive(delivery.targetOid)) then
				ReleaseFetch(delivery) -- one end is gone: nothing was picked up yet
				deliverys[unitID] = nil
				GoHome(unitID)
				return true, true
			end
			if not Arrived(delivery.src, x, z) then
				ReportIfSlow(unitID, delivery, x, z)
				GoTo(unitID, delivery.src)
				return true, false
			end
			-- at the source: the promised stock becomes the worker's load
			local worker = GG.GetObjectFromID(unitID)
			source:ReleaseOutgoing(delivery.resource, delivery.amount)
			delivery.outReserved = false
			if not source:TransferResource(worker.oid, delivery.resource, delivery.amount) then
				ReleaseFetch(delivery)
				deliverys[unitID] = nil
				GoHome(unitID)
				return true, true
			end
			delivery.stage = "carry"
			delivery.winFrame, delivery.goalFrame = nil, nil -- a new leg: counted afresh
			GoTo(unitID, delivery)
			return true, false
		end
		-- target still exists? =>
		if IsAlive(delivery.targetOid) then
			-- unit arrived at target?=>
						if Arrived(delivery, x, z) then -- arrived, transfer resource
				--Spring.Echo("I arrived! Better transfer resources", delivery.resource, delivery.amount)
				--GG.Resources.TransferUnitResource(unitID, delivery.target, delivery.resource, delivery.amount)
				local worker = GG.GetObjectFromID(unitID)
				delivery.reserved = nil -- arrived: the reservation is used up
				if delivery.inReserved then
					-- the promised space becomes space to put the load in
					GG.State.Get(delivery.targetOid):ReleaseIncoming(delivery.resource, delivery.amount)
					delivery.inReserved = false
				end
				worker:TransferResource(delivery.targetOid, delivery.resource, delivery.amount)
				if delivery.stage then -- a fetch: finished with it
					deliverys[unitID] = nil
					if not worker.taskOid then GoHome(unitID) end
				end
				--GoHome(unitID)
				if worker.taskOid then
					worker:TaskNextCmd()
				end
				return true, true
			else -- not there yet, move closer
				ReportIfSlow(unitID, delivery, x, z)
				GoTo(unitID, delivery)
				return true, false -- used, not finished
			end
		else -- target no longer exists, rtb with cargo
			ReleaseFetch(delivery)
			GoHome(unitID)
			return true, true
		end
	elseif cmdID == CMD_RETURN then
		if returning[unitID] then -- returning home
			local delivery = returning[unitID] -- TODO rename
			local x, y, z = GetUnitPosition(unitID)
			if IsAlive(delivery.targetOid) then
				-- unit arrived at target?=>
				if Arrived(delivery, x, z) then -- arrived home, delivery complete
					returning[unitID] = nil
					local worker = GG.GetObjectFromID(unitID)
					DepositCargo(worker)
					if worker.taskOid then
						worker:TaskNextCmd()
					else -- no task to go back to (e.g. it was abandoned): available again
						worker:SetIdle(true)
					end
					return true, true -- used, finished
				else -- not there yet, move closer
					GoTo(unitID, delivery)
					--Spring.MarkerAddPoint(delivery.x, 0, delivery.z)
					--Spring.Echo("brap")
					return true, false
				end
			else -- home base no longer exists, now what? probably go there first and find out, then nearest warehouse? or force all workers home before decomissioning? (exploitable?)
				Spring.Echo("Ummm, my home base no longer exists, halp please")
			end
		end
	elseif cmdID == CMD_BUILD then
		local delivery = buildsites[unitID]
		if not delivery then
			return true, true -- nothing recorded to build: done
		end
		local x, y, z = GetUnitPosition(unitID)
		-- TODO: work until tired, rather than until the building is finished
		if IsAlive(delivery.targetOid) then
			-- unit arrived at target?=>
						if Arrived(delivery, x, z) then -- arrived, now build
				local site = GG.State.Get(delivery.targetOid)
				if site and site.readyToBuild then
					if site.buildLeft > 0 then
						local worker = GG.GetObjectFromID(unitID)
						if worker and worker.Use then worker:Use("hammer", true) end
						site:BuildStep(1)
						return true, false -- used, not yet finished check again
					end
				end
				buildsites[unitID] = nil
				GoHome(unitID)
				return true, true -- built (or nothing to build): handled, finished
			else -- not there yet, move closer
				ReportIfSlow(unitID, delivery, x, z)
				GoTo(unitID, delivery)
				--Spring.MarkerAddPoint(delivery.x, 0, delivery.z)
				--Spring.Echo("brap")
				return true, false
			end
		else -- the site is gone
			buildsites[unitID] = nil
			GoHome(unitID)
			return true, true
		end
	else
		return false, true
	end
end

function gadget:UnitDestroyed(unitID)
	-- A worker that dies on its way to a site takes its load with it, but the site's
	-- reservation for that load is given back, so another worker can bring it.
	local delivery = deliverys[unitID]
	if delivery and delivery.reserved then
		local target = GG.State.Get(delivery.targetOid)
		if target and target.needs then
			target.needs[delivery.resource] = target.needs[delivery.resource] + delivery.reserved
		end
	end
	if delivery and delivery.stage then
		ReleaseFetch(delivery)
	end
	deliverys[unitID] = nil
	returning[unitID] = nil
	buildsites[unitID] = nil
	GG.Deliver.result[unitID] = nil
	GG.Deliver.pending[unitID] = nil
end

function gadget:UnitCreated(unitID, unitDefID, teamID)
	local ud = UnitDefs[unitDefID]
	local cp = ud.customParams

end

function gadget:Initialize()
	-- Fake UnitCreated events for existing units. (for '/luarules reload')
	local allUnits = Spring.GetAllUnits()
	for i=1,#allUnits do
		local unitID = allUnits[i]
		gadget:UnitCreated(unitID, Spring.GetUnitDefID(unitID))
	end
	Spring.SetCustomCommandDrawData(CMD_RETURN, "Returning", {1,0.5,0,.8}, false)
	Spring.SetCustomCommandDrawData(CMD_DELIVER, "Delivery", {1,0.5,0,.8}, false)
end


else

-- UNSYNCED

end
