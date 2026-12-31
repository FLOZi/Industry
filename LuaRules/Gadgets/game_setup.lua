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
-- and z is south. A town starts finished and working: three cottages with four folk each (12
-- in all), every cottage's first resident keeping house, and the other nine given work:
-- two at the mill, four on the field, three at the yard. Nobody is recruited: every folk has a
-- home, so every folk eats.
-- The bakehouse is there but nobody works in it: its three open jobs are what first draws newcomers,
-- and they will need somewhere to live.
--------------------------------------------------------------------------------
-- (made for the Moro River map, where the river runs along the top left and the start
-- position is south-east of it: the field is on the left just below the river)
local TOWN = {
	-- { x, z, facing }: 0 and 2 have the cottage's long side east-west, 1 and 3 north-south
	cottages = { { -120, -140, 0 }, { 290, 20, 3 }, { -60, 300, 2 } },
	bakehouse = { 40, -140 }, -- beside the first cottage, its doors to the south
	mill = { -314, -20 }, -- (the middle of its footprint: the roundhouse is 40 south of that)
	-- a field is a gate and three posts, a rectangle with the gate at one corner. The gate is on
	-- the east side, towards the mill, and the field lies west and south of it.
	field = { gate = { -440, 0 }, width = 320, depth = 240 },
	-- how many of the cottages' other residents work where, in this order
	jobs = { { "mill", 2 }, { "field", 4 }, { "yard", 3 } },
}

local BREAD_SHARE = 0.2 -- of what a cottage has room for, to start with

--------------------------------------------------------------------------------
-- WHERE THE COTTAGES GO
-- The offsets above were laid out by eye on the Moro River map, and the second cottage stood on a
-- hillside of 22 to 34 degrees: folk climb 17 (GameData/MoveDefs.lua), so its four residents started on
-- ground that no path leaves, and "got nowhere" for good (infolog, 30 Dec: the unit at (9636, 1794) beside
-- the cottage at (9656, 1824), in every run). So each cottage is put where it is meant to be if the ground
-- there is good, and otherwise at the nearest spot that is: level all round it, with a level way to the
-- yard from where its folk start, clear of what else is in the town.
--------------------------------------------------------------------------------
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

local folkDefID = UnitDefNames["folk_male"].id
local function CottageFits(defName, x, z, facing, reserved, yardX, yardZ)
	local footprint = Footprint(defName, x, z, facing)
	local around = { footprint[1] - MARGIN, footprint[2] + MARGIN, footprint[3] - MARGIN, footprint[4] + MARGIN }
	if not LevelAll(around) then return false end
	for _, other in ipairs(reserved) do
		if Overlap(footprint, other, CLEARANCE) then return false end
	end
	local residents = tonumber(UnitDefNames[defName].customParams.residents) or 2
	for _, spot in ipairs(State.classes.home.MoveInSpots(defName, x, z, facing, residents)) do
		if not (Level(spot[1], spot[2]) and Spring.TestMoveOrder(folkDefID, spot[1], Spring.GetGroundHeight(spot[1], spot[2]), spot[2])) then
			return false
		end
	end
	local first = State.classes.home.MoveInSpots(defName, x, z, facing, 1)[1]
	return LevelWay(first[1], first[2], yardX, yardZ)
end

-- Where to put a cottage meant for x, z: there, or the nearest place round it that suits (nil if there is none)
local function CottageSpot(defName, x, z, facing, reserved, yardX, yardZ)
	local ud = UnitDefNames[defName]
	for r = 0, SEARCH_MAX, SEARCH_STEP do
		local directions = r == 0 and 1 or SEARCH_DIRECTIONS
		for i = 0, directions - 1 do
			local angle = 2 * math.pi * i / directions
			local px, _, pz = Spring.Pos2BuildPos(ud.id, x + r * math.cos(angle), 0, z + r * math.sin(angle), facing)
			if CottageFits(defName, px, pz, facing, reserved, yardX, yardZ) then return px, pz, r end
		end
	end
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
	yard:ReceiveResource("bricks", 100)
	yard:ReceiveResource("timber", 100)
	return yard
end

-- To the infolog, for each cottage: where its folk start, whether the engine lets folk stand there, and
-- whether it finds them a path to the yard. Not yet run in the engine, so nothing about it counts as
-- verified (Spring.RequestPath's answer is only guessed at: its type is logged too).
local function CheckStart(homes, yardX, yardZ)
	for _, home in ipairs(homes) do
		local ok, err = pcall(function()
			local spots = State.classes.home.MoveInSpots(home.defName, home.xyz[1], home.xyz[3], home.facing, home.residentCount)
			local firstSpot, lastSpot = spots[1], spots[#spots]
			local walk = {}
			for _, spot in ipairs(spots) do
				local _, ny = Spring.GetGroundNormal(spot[1], spot[2])
				walk[#walk + 1] = (Spring.TestMoveOrder(folkDefID, spot[1], Spring.GetGroundHeight(spot[1], spot[2]), spot[2]) and "walkable" or "NOT walkable")
					.. string.format(" (slope %.0f)", math.deg(math.acos(math.min(ny or 1, 1))))
			end
			local path = "no Spring.RequestPath"
			if Spring.RequestPath then
				local p = Spring.RequestPath("folk", firstSpot[1], Spring.GetGroundHeight(firstSpot[1], firstSpot[2]), firstSpot[2],
					yardX, Spring.GetGroundHeight(yardX, yardZ), yardZ)
				local points = (type(p) == "table" or type(p) == "userdata") and p.GetPathWayPoints and p:GetPathWayPoints()
				path = type(p) .. (type(points) == "table" and string.format(", %d waypoints, the last at (%.0f, %.0f)", #points, (points[#points] or {})[1] or -1, (points[#points] or {})[3] or -1) or "")
			end
			Spring.Echo(string.format("[industry] start check: cottage at (%.0f, %.0f) facing %d: folk start at (%.0f, %.0f) to (%.0f, %.0f), %s; path to the yard: %s",
				home.xyz[1], home.xyz[3], home.facing or 0, firstSpot[1], firstSpot[2], lastSpot[1], lastSpot[2], table.concat(walk, ", "), path))
		end)
		if not ok then Spring.Echo("[industry] start check: failed: " .. tostring(err)) end
	end
end

local function LayOutTown(x0, z0)
	local yard = Yard(x0, z0)

	-- room taken by what is not a cottage (the cottages are added as they are placed)
	local reserved = { Footprint("log_buildersyard", x0, z0, 0) }
	local function Reserve(defName, x, z, facing)
		local px, _, pz = Spring.Pos2BuildPos(UnitDefNames[defName].id, x, 0, z, facing or 0)
		reserved[#reserved + 1] = Footprint(defName, px, pz, facing or 0)
	end
	Reserve("bakehouse", x0 + TOWN.bakehouse[1], z0 + TOWN.bakehouse[2])
	Reserve("mill", x0 + TOWN.mill[1], z0 + TOWN.mill[2])
	reserved[#reserved + 1] = { x0 + TOWN.field.gate[1] - TOWN.field.width, x0 + TOWN.field.gate[1], z0 + TOWN.field.gate[2], z0 + TOWN.field.gate[2] + TOWN.field.depth }

	local residents, homes = {}, {}
	for _, offset in ipairs(TOWN.cottages) do
		local wantX, wantZ = x0 + offset[1], z0 + offset[2]
		local cx, cz, moved = CottageSpot("cottage", wantX, wantZ, offset[3], reserved, x0, z0)
		if not cx then
			cx, cz, moved = wantX, wantZ, 0
			Spring.Echo(string.format("[industry] start: no level ground for the cottage meant for (%.0f, %.0f); it stays there", wantX, wantZ))
		elseif moved > 0 then
			Spring.Echo(string.format("[industry] start: the cottage meant for (%.0f, %.0f) is on ground the folk cannot walk on; it goes to (%.0f, %.0f), %d elmos off", wantX, wantZ, cx, cz, moved))
		end
		local home = Spawn("cottage", cx, cz, offset[3])
		homes[#homes + 1] = home
		reserved[#reserved + 1] = Footprint("cottage", home.xyz[1], home.xyz[3], offset[3])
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

	local mill = FillStores(Spawn("mill", x0 + TOWN.mill[1], z0 + TOWN.mill[2]))
	local gx, gz = x0 + TOWN.field.gate[1], z0 + TOWN.field.gate[2]
	local w, d = TOWN.field.width, TOWN.field.depth
	local field = Spawn("field_gate", gx, gz)
	Spawn("field_post", gx - w, gz)
	Spawn("field_post", gx - w, gz + d)
	Spawn("field_post", gx, gz + d)
	FillStores(Spawn("bakehouse", x0 + TOWN.bakehouse[1], z0 + TOWN.bakehouse[2]))

	local workplaces = { mill = mill, field = field, yard = yard }
	local next = 1
	for _, job in ipairs(TOWN.jobs) do
		for _ = 1, job[2] do
			local worker = residents[next]
			if not worker then return end
			next = next + 1
			workplaces[job[1]]:AssignWorker(worker)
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
