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

local function LayOutTown(x0, z0)
	local yard = Yard(x0, z0)

	local residents = {}
	for _, offset in ipairs(TOWN.cottages) do
		local home = Spawn("cottage", x0 + offset[1], z0 + offset[2], offset[3])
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
