function gadget:GetInfo()
	return {
		name = "Game setup",
		desc = "Lays out the starting town (mod option 'start'): town, or yard only for testing",
		author = "Industry",
		date = "28 December 2026",
		license = "GNU GPL v2",
		layer = 0,
		enabled = true
	}
end

if not gadgetHandler:IsSyncedCode() then return end

local State = GG.State

--------------------------------------------------------------------------------
-- THE TOWN
--
-- Placed relative to the team's start position (the yard stands on it), in elmos; x is east
-- and z is south. A town starts finished and working: two cottages and a laithe house (a farm, with
-- its field) with four folk each (12 in all), every home's first resident keeping house, and the other nine given work, as
-- TOWN.jobs says (the one place to change the start allocation, and the folk count with it: the
-- homes' own `residents`, in Units/Housing.lua). Nobody is
-- recruited: every folk has a home, so every folk eats.
--
-- WHY THESE NUMBERS (31 Dec; the arithmetic is in Docs/ROADMAP.md, "The bread chain at the start"):
-- the mill and the bakehouse start with their stores full, so the bread chain has to run from the
-- first frame, and a bakehouse with nobody in it bakes nothing. Everybody eats a bread every 250
-- ticks (2500 frames), so 12 folk want 12 bread per meal. The bakehouse (3 places) bakes about 13
-- at most at the mill's distance (a bread is 30 worker-ticks of baking and half a 2-flour trip to
-- the mill), the mill (2 places) grinds 12 if its two bring five wheat at a time (with two it was 6: FLOZi's log, 1 Jan 2027;
-- on Moro River it stands twice as far from the field as is meant, as the ground nearer is steep), and the field (a harvest of 300
-- wheat) needs only two hands to stay far ahead of that. So: three at the bakehouse, two at the
-- mill, two on the field, two at the yard (a porter and a builder), and the three housekeepers.
-- More than 13 folk could not be fed by this layout, so the count stays at 12.
-- Housing more folk, a fourth home, would starve them until the bakehouse stands near the mill.
--------------------------------------------------------------------------------
-- (made for the Moro River map, where the river runs along the top left and the start
-- position is south-east of it: the field is on the left just below the river)
local TOWN = {
	-- { x, z, facing, unitdef }: 0 and 2 have the long side east-west, 1 and 3 north-south. The laithe house is between the
	-- field's gate and the bakehouse, where FLOZi drew it (2 Jan 2027). That is a hillside, so it is given level ground to stand on
	homes = { { -120, -140, 0, "cottage" }, { 290, 20, 3, "cottage" }, { -350, -75, 0, "laithe_house", level = true } },
	bakehouse = { 40, -140 }, -- beside the first cottage, its doors to the south
	mill = { -314, -20 }, -- (the middle of its footprint: the roundhouse is 40 south of that)
	-- a field is a gate and three posts, a rectangle with the gate at one corner. The gate is on
	-- the east side, towards the mill, and the field lies west and south of it.
	-- Its crop is already sown, and so far grown (%): sowing takes two hands some 7500 frames, and the
	-- town ate all it had to start with by f=8883, before any wheat was cut (FLOZi's log, 1 Jan 2027)
	field = { gate = { -440, 0 }, width = 320, depth = 240, grown = 20 },
	-- how many of the homes' other residents work where, in this order
	-- (the first cottage's three go to the bakehouse, which stands beside it, and two from the farm to its field)
	jobs = { { "bakehouse", 3 }, { "mill", 2 }, { "yard", 1 }, { "field", 2 }, { "yard", 1 } },
}

local BREAD_SHARE = 0.2 -- of what a cottage has room for, to start with

--------------------------------------------------------------------------------
-- WHERE THE BUILDINGS GO
-- The offsets above were laid out by eye on the Moro River map, and the second cottage stood on a
-- hillside of 22 to 34 degrees: folk climb 17 (GameData/MoveDefs.lua), so its four residents started on
-- ground that no path leaves, and "got nowhere" for good (infolog, 30 Dec: the unit at (9636, 1794) beside
-- the cottage at (9656, 1824), in every run). So each cottage is put where it is meant to be if the ground
-- there is good, and otherwise at the nearest spot that is: level all round it, with a level way to the
-- yard from where its folk start, clear of what else is in the town.
-- The same goes for the mill and the bakehouse (31 Dec). HYPOTHESIS, not yet seen in the engine: a building
-- that is not `levelGround = false` flattens the ground under its footprint, and on a hillside that leaves
-- a steep bank all round it. The mill, meant for a slope of 10 degrees on average (33 elmos of height over
-- its 128 x 144), stood on a mound whose banks were 28 to 49 degrees (infolog, f=9091: the folk at (8973, 1811)
-- could not get within the goal radius of the roundhouse). So a building must also stand where the
-- ground under it is nearly flat to begin with: MAX_HEIGHT_RANGE.
--------------------------------------------------------------------------------
local MAX_HEIGHT_RANGE = 6 -- elmos between the highest and lowest ground under a footprint
local MIN_NORMAL_Y = math.cos(math.rad(14)) -- a little less than the folk can climb
local MARGIN = 24 -- of level ground round a footprint
local CLEARANCE = 40 -- between one building and another
local SEARCH_STEP, SEARCH_MAX, SEARCH_DIRECTIONS = 32, 416, 24

local function Level(x, z)
	if x < 0 or z < 0 or x >= Game.mapSizeX or z >= Game.mapSizeZ then return false end
	local _, normalY = Spring.GetGroundNormal(x, z)
	return normalY >= MIN_NORMAL_Y
end

-- A building's footprint at x, z turned `facing`, as { x1, x2, z1, z2 }
local function Footprint(defName, x, z, facing)
	local ud = UnitDefNames[defName]
	local halfX, halfZ = ud.xsize * 4, ud.zsize * 4
	if (facing or 0) % 2 == 1 then halfX, halfZ = halfZ, halfX end
	return { x - halfX, x + halfX, z - halfZ, z + halfZ }
end

local function Overlap(a, b, gap)
	return a[1] < b[2] + gap and b[1] < a[2] + gap and a[3] < b[4] + gap and b[3] < a[4] + gap
end

-- Level at every 16 elmos of the rectangle, and at its far edges
local function LevelAll(r)
	local x = r[1]
	while true do
		local z = r[3]
		while true do
			if not Level(x, z) then return false end
			if z >= r[4] then break end
			z = math.min(z + 16, r[4])
		end
		if x >= r[2] then break end
		x = math.min(x + 16, r[2])
	end
	return true
end

-- Level all the way from a to b (in steps of 16)
local function LevelWay(ax, az, bx, bz)
	local steps = math.max(math.ceil(math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2) / 16), 1)
	for i = 0, steps do
		if not Level(ax + (bx - ax) * i / steps, az + (bz - az) * i / steps) then return false end
	end
	return true
end

-- Highest less lowest ground in the rectangle (at every 16 elmos, and at its far edges)
local function HeightRange(r)
	local low, high = math.huge, -math.huge
	local x = r[1]
	while true do
		local z = r[3]
		while true do
			local h = Spring.GetGroundHeight(x, z)
			low, high = math.min(low, h), math.max(high, h)
			if z >= r[4] then break end
			z = math.min(z + 16, r[4])
		end
		if x >= r[2] then break end
		x = math.min(x + 16, r[2])
	end
	return high - low
end

local folkDefID = UnitDefNames["folk_male"].id

-- Where folk go to reach a building that is not a home: the middle of each side, ARRIVE_OFF off it
local ARRIVE_OFF = 20
local function ApproachSpots(defName, x, z, facing)
	local f = Footprint(defName, x, z, facing)
	return { { x, f[3] - ARRIVE_OFF }, { f[2] + ARRIVE_OFF, z }, { x, f[4] + ARRIVE_OFF }, { f[1] - ARRIVE_OFF, z } }
end

local function Walkable(spot)
	return Level(spot[1], spot[2]) and Spring.TestMoveOrder(folkDefID, spot[1], Spring.GetGroundHeight(spot[1], spot[2]), spot[2])
end

-- Where a home's folk start, or where folk are to stand at any other building
local function StandingSpots(defName, x, z, facing)
	local residents = tonumber(UnitDefNames[defName].customParams.residents)
	if residents then return State.classes.home.MoveInSpots(defName, x, z, facing, residents) end
	return ApproachSpots(defName, x, z, facing)
end

local function Fits(defName, x, z, facing, reserved, yardX, yardZ)
	local footprint = Footprint(defName, x, z, facing)
	local around = { footprint[1] - MARGIN, footprint[2] + MARGIN, footprint[3] - MARGIN, footprint[4] + MARGIN }
	if not LevelAll(around) or HeightRange(footprint) > MAX_HEIGHT_RANGE then return false end
	for _, other in ipairs(reserved) do
		if Overlap(footprint, other, CLEARANCE) then return false end
	end
	local spots = StandingSpots(defName, x, z, facing)
	local nearest
	for _, spot in ipairs(spots) do
		if not Walkable(spot) then return false end
		if not nearest or (spot[1] - yardX) ^ 2 + (spot[2] - yardZ) ^ 2 < (nearest[1] - yardX) ^ 2 + (nearest[2] - yardZ) ^ 2 then nearest = spot end
	end
	-- a home's folk all leave from the first spot
	local from = UnitDefNames[defName].customParams.residents and spots[1] or nearest
	return LevelWay(from[1], from[2], yardX, yardZ)
end

-- Where to put a building meant for x, z: there, or the nearest place round it that suits (nil if there is none)
local function BuildingSpot(defName, x, z, facing, reserved, yardX, yardZ)
	local ud = UnitDefNames[defName]
	for r = 0, SEARCH_MAX, SEARCH_STEP do
		local directions = r == 0 and 1 or SEARCH_DIRECTIONS
		for i = 0, directions - 1 do
			local angle = 2 * math.pi * i / directions
			local px, _, pz = Spring.Pos2BuildPos(ud.id, x + r * math.cos(angle), 0, z + r * math.sin(angle), facing)
			if Fits(defName, px, pz, facing, reserved, yardX, yardZ) then return px, pz, r end
		end
	end
end

-- Level ground is made for it just where it is meant to be, if nothing is in the way and the hillside is not too steep for
-- that (world_groundpads.lua). Returns where, on the build grid, or nil
local MAX_LEVELLED = 40 -- elmos between the highest and lowest ground that will be made level
local function MakeLevel(defName, x, z, facing, reserved)
	local _
	x, _, z = Spring.Pos2BuildPos(UnitDefNames[defName].id, x, 0, z, facing)
	local footprint = Footprint(defName, x, z, facing)
	if footprint[1] < 0 or footprint[3] < 0 or footprint[2] > Game.mapSizeX or footprint[4] > Game.mapSizeZ then return nil end
	for _, other in ipairs(reserved) do
		if Overlap(footprint, other, CLEARANCE) then return nil end
	end
	local range = HeightRange(footprint)
	if range > MAX_LEVELLED or Spring.GetGroundHeight(x, z) < range then return nil end -- (or there might be water)
	if range > MAX_HEIGHT_RANGE then GG.GroundPads.Make(x, z, (footprint[2] - footprint[1]) / 2, (footprint[4] - footprint[3]) / 2) end
	return x, z
end

-- On the build grid, as if the player had placed it. CreateUnit does not see to that, and off
-- the grid a building does not line up with the squares it blocks or with its ground plate.
local function Spawn(defName, x, z, facing)
	local ud = UnitDefNames[defName]
	local class = State.classes[ud.customParams.object or ""]
	facing = facing or 0
	local _
	x, _, z = Spring.Pos2BuildPos(ud.id, x, 0, z, facing)
	return class:Begin(defName, x, Spring.GetGroundHeight(x, z), z, facing, true)
end

-- The town has been there a while: there is wood by the fire, and what the mill and the bakehouse work with
-- (or the bakehouse stands idle until the first harvest has been milled)
local function FillStores(building)
	for _, goods in ipairs(GG.Goods.List()) do
		local isInput = building.recipe and building.recipe.inputs[goods]
		if building:Free(goods) > 0 and (isInput or GG.Goods.Fuel(goods) > 0) then
			building:ReceiveResource(goods, building:Free(goods))
		end
	end
	return building
end

local function Yard(x, z)
	local yard = Spawn("log_buildersyard", x, z)
	yard:ReceiveResource("stone", 100) -- (and no bricks: those have to be made)
	yard:ReceiveResource("timber", 100)
	return yard
end

-- To the infolog, for each building: where its folk stand, whether the engine lets folk stand there, and
-- whether it finds them a path to the yard. Not yet run in the engine, so nothing about it counts as
-- verified (Spring.RequestPath's answer is only guessed at: its type is logged too).
local function WalkNotes(spots)
	local walk = {}
	for _, spot in ipairs(spots) do
		local _, ny = Spring.GetGroundNormal(spot[1], spot[2])
		walk[#walk + 1] = (Spring.TestMoveOrder(folkDefID, spot[1], Spring.GetGroundHeight(spot[1], spot[2]), spot[2]) and "walkable" or "NOT walkable")
			.. string.format(" (slope %.0f)", math.deg(math.acos(math.min(ny or 1, 1))))
	end
	return table.concat(walk, ", ")
end

local function PathNote(fromX, fromZ, yardX, yardZ)
	if not Spring.RequestPath then return "no Spring.RequestPath" end
	local p = Spring.RequestPath("folk", fromX, Spring.GetGroundHeight(fromX, fromZ), fromZ, yardX, Spring.GetGroundHeight(yardX, yardZ), yardZ)
	local points = (type(p) == "table" or type(p) == "userdata") and p.GetPathWayPoints and p:GetPathWayPoints()
	return type(p) .. (type(points) == "table" and string.format(", %d waypoints, the last at (%.0f, %.0f)", #points, (points[#points] or {})[1] or -1, (points[#points] or {})[3] or -1) or "")
end

local function CheckStart(homes, yardX, yardZ)
	for _, home in ipairs(homes) do
		local ok, err = pcall(function()
			local spots = State.classes.home.MoveInSpots(home.defName, home.xyz[1], home.xyz[3], home.facing, home.residentCount)
			local firstSpot, lastSpot = spots[1], spots[#spots]
			Spring.Echo(string.format("[industry] start check: %s at (%.0f, %.0f) facing %d: folk start at (%.0f, %.0f) to (%.0f, %.0f), %s; path to the yard: %s",
				home.defName, home.xyz[1], home.xyz[3], home.facing or 0, firstSpot[1], firstSpot[2], lastSpot[1], lastSpot[2], WalkNotes(spots), PathNote(firstSpot[1], firstSpot[2], yardX, yardZ)))
		end)
		if not ok then Spring.Echo("[industry] start check: failed: " .. tostring(err)) end
	end
end

-- The same for a building that is not a home: the spots on its four sides (N, E, S, W) where folk are to stand,
-- and the ground's height range under its footprint (what MAX_HEIGHT_RANGE is about)
local function CheckBuilding(building, yardX, yardZ)
	local ok, err = pcall(function()
		local x, z, facing = building.xyz[1], building.xyz[3], building.facing or 0
		local spots = ApproachSpots(building.defName, x, z, facing)
		Spring.Echo(string.format("[industry] start check: %s at (%.0f, %.0f): ground under it varies by %.1f elmos; folk stand at N (%.0f, %.0f) %s; path from there to the yard: %s",
			building.defName, x, z, HeightRange(Footprint(building.defName, x, z, facing)), spots[1][1], spots[1][2],
			WalkNotes(spots), PathNote(spots[1][1], spots[1][2], yardX, yardZ)))
	end)
	if not ok then Spring.Echo("[industry] start check: failed: " .. tostring(err)) end
end

local function LayOutTown(x0, z0)
	local yard = Yard(x0, z0)

	-- room taken so far (the buildings are added as they are placed)
	local reserved = { Footprint("log_buildersyard", x0, z0, 0) }
	reserved[#reserved + 1] = { x0 + TOWN.field.gate[1] - TOWN.field.width, x0 + TOWN.field.gate[1], z0 + TOWN.field.gate[2], z0 + TOWN.field.gate[2] + TOWN.field.depth }

	-- Where each building goes: the mill and the bakehouse first, as they are big and have fewer places to be.
	-- (The field stays where it is: nothing ties the mill to it but the walk, and a field is not levelled.)
	local function Site(what, defName, offset, facing)
		local wantX, wantZ = x0 + offset[1], z0 + offset[2]
		local px, _, pz = Spring.Pos2BuildPos(UnitDefNames[defName].id, wantX, 0, wantZ, facing or 0)
		local sx, sz, moved = BuildingSpot(defName, wantX, wantZ, facing or 0, reserved, x0, z0)
		if not sx then
			sx, sz, moved = px, pz, 0
			Spring.Echo(string.format("[industry] start: no level ground for the %s meant for (%.0f, %.0f); it stays there", what, wantX, wantZ))
		elseif moved > 0 then
			Spring.Echo(string.format("[industry] start: the %s meant for (%.0f, %.0f) is on ground that is steep or not level; it goes to (%.0f, %.0f), %d elmos off", what, wantX, wantZ, sx, sz, moved))
		end
		reserved[#reserved + 1] = Footprint(defName, sx, sz, facing or 0)
		return sx, sz
	end
	local millX, millZ = Site("mill", "mill", TOWN.mill)
	local bakeX, bakeZ = Site("bakehouse", "bakehouse", TOWN.bakehouse)

	local residents, homes = {}, {}
	for _, offset in ipairs(TOWN.homes) do
		local defName = offset[4]
		local what = defName == "cottage" and "cottage" or "farm"
		local wantX, wantZ = x0 + offset[1], z0 + offset[2]
		local cx, cz, moved
		if offset.level then
			cx, cz = MakeLevel(defName, wantX, wantZ, offset[3], reserved)
			moved = 0
		end
		if not cx then cx, cz, moved = BuildingSpot(defName, wantX, wantZ, offset[3], reserved, x0, z0) end
		if not cx then
			cx, cz, moved = wantX, wantZ, 0
			Spring.Echo(string.format("[industry] start: no level ground for the %s meant for (%.0f, %.0f); it stays there", what, wantX, wantZ))
		elseif moved > 0 then
			Spring.Echo(string.format("[industry] start: the %s meant for (%.0f, %.0f) is on ground that is steep or not level; it goes to (%.0f, %.0f), %d elmos off", what, wantX, wantZ, cx, cz, moved))
		end
		local home = Spawn(defName, cx, cz, offset[3])
		homes[#homes + 1] = home
		reserved[#reserved + 1] = Footprint(defName, home.xyz[1], home.xyz[3], offset[3])
		FillStores(home)
		home:ReceiveResource("bread", math.floor(home:Capacity("bread") * BREAD_SHARE))
		home:MoveIn() -- the first to arrive keeps house; the rest have no work yet
		local oids = {}
		for oid in pairs(home.residents) do oids[#oids + 1] = oid end
		table.sort(oids)
		for _, oid in ipairs(oids) do
			local worker = State.Get(oid)
			if not worker.workplaceOid then residents[#residents + 1] = worker end
		end
	end

	CheckStart(homes, x0, z0)

	local mill = FillStores(Spawn("mill", millX, millZ))
	local gx, gz = x0 + TOWN.field.gate[1], z0 + TOWN.field.gate[2]
	local w, d = TOWN.field.width, TOWN.field.depth
	local field = Spawn("field_gate", gx, gz)
	Spawn("field_post", gx - w, gz)
	Spawn("field_post", gx - w, gz + d)
	Spawn("field_post", gx, gz + d)
	if not field:StartCrop(TOWN.field.grown) then Spring.Echo("[industry] start: the field did not form, so it has no crop") end
	local bakehouse = FillStores(Spawn("bakehouse", bakeX, bakeZ))
	CheckBuilding(mill, x0, z0)
	CheckBuilding(bakehouse, x0, z0)

	local workplaces = { bakehouse = bakehouse, mill = mill, field = field, yard = yard }
	local next = 1
	for _, job in ipairs(TOWN.jobs) do
		for _ = 1, job[2] do
			local worker = residents[next]
			if not worker then return end
			next = next + 1
			local place = workplaces[job[1]]
			if place.workerCount < place.maxWorkers then place:AssignWorker(worker) end -- (else they wait for the labour pool)
		end
	end
end

-- Just the yard and ten folk with no homes: the old start, which most tests and quick
-- experiments want
local function LayOutYardOnly(x, z)
	local yard = Yard(x, z)
	for _ = 1, 10 do
		yard:AssignWorker(State.classes.worker:Begin())
	end
end

function gadget:GameStart()
	if GG.SaveLoad and GG.SaveLoad.loaded then
		return -- a loaded game brings its own town
	end
	local x, _, z = Spring.GetTeamStartPosition(0)
	local layout = (Spring.GetModOptions() or {}).start
	if layout == "yard" then
		LayOutYardOnly(x, z)
	else
		LayOutTown(x, z)
	end
end
