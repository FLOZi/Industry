function gadget:GetInfo()
	return {
		name = "Production",
		desc = "Buildings that turn goods into other goods: mills, bakehouses, and the warehouses that back them up",
		author = "FLOZi",
		date = "25 December 2026",
		license = "GNU GPL v2",
		layer = 0,
		enabled = true
	}
end

if (gadgetHandler:IsSyncedCode()) then
--SYNCED

--------------------------------------------------------------------------------
-- NOTE: this file is named to load AFTER manager_workers.lua, whose classes it extends
-- (gadgets load in file name order).
--
-- A producer follows a recipe from its unitdef's customParams:
--
--   recipe = { inputs = { wheat = 2 }, output = "flour", amount = 1, work = 60 }
--   stores = { wheat = 20, flour = 20 }
--
-- Every tick (10 frames) it
--   * WORKS: if it holds the inputs and has room for the output, each idle worker at the
--     building adds one point of progress; at `work` points the inputs are used up and
--     `amount` of the output appears. No workers, no output: staffing decides the pace.
--   * SUPPLIES itself: if an input store has room, an idle worker is sent to fetch some
--     from the nearest building that offers it. A worker on an errand is not working.
--
-- Goods flow by being pulled: nothing is pushed to a producer. Buildings say what they
-- offer (Object.Offers); a producer's inputs are never offered.
--------------------------------------------------------------------------------

local State = GG.State
local Building = State.classes.building
local Task = GG.Task

local SUPPLY_TASK_NAME = "supply"


-- The idle worker to send out next: one who is not at a station if there is one (production_stations.lua),
-- or else whoever has the last of them, and last of all one on the way to a station on call. Not one who is at
-- such a station. Then the lowest oid, so the choice never depends on table order
local function FirstIdleWorker(building)
	local best, bestStation
	for oid in pairs(building.idleWorkers) do
		local worker = State.Get(oid)
		local station = worker and worker._station and worker._station.index or math.huge
		if building._sent and building._sent.oid == oid then station = 0 end
		if worker and GG.Stations and GG.Stations.Busy(worker) then
			-- leave them to it
		elseif not best or station > bestStation or (station == bestStation and oid < best) then
			best, bestStation = oid, station
		end
	end
	return best
end

local function Distance2(a, b)
	local dx, dz = a.xyz[1] - b.xyz[1], a.xyz[3] - b.xyz[3]
	return dx * dx + dz * dz
end

-- The nearest object that offers `goods` and has some unpromised. Buildings that make
-- the goods are preferred to warehouses (direct links first), then nearest wins.
local function FindSource(from, goods)
	local best, bestKey
	State.ForEach(function(obj)
		-- (a building can refuse some sources by defining CanFetchFrom(source, goods): homes
		-- will one day shop at shops and not at warehouses)
		if obj ~= from and obj.Offers and obj:Offers(goods) and obj:Available(goods) > 0
			and (not from.CanFetchFrom or from:CanFetchFrom(obj, goods)) then
			local key = { obj.isWarehouse and 1 or 0, Distance2(from, obj), obj.oid }
			if not bestKey or key[1] < bestKey[1]
				or (key[1] == bestKey[1] and (key[2] < bestKey[2] or (key[2] == bestKey[2] and key[3] < bestKey[3]))) then
				best, bestKey = obj, key
			end
		end
	end)
	return best
end

local function Count(set)
	local n = 0
	for _ in pairs(set) do n = n + 1 end
	return n
end

-- Somewhere with room for `goods`: a store of its own site's, if it is part of a composite one
-- (StorePart in production_sites.lua), or else a warehouse. The nearest, if there are several
local function FindStore(from, goods)
	local best, bestOwn, bestD
	State.ForEach(function(obj)
		if obj == from or not obj.finished or obj:Free(goods) <= 0 then return end
		local own = obj.TakesFrom and obj:TakesFrom(from) or false
		if not (own or obj.isWarehouse) then return end
		local d = Distance2(from, obj)
		if not best or (own and not bestOwn) or (own == bestOwn and (d < bestD or (d == bestD and obj.oid < best.oid))) then
			best, bestOwn, bestD = obj, own, d
		end
	end)
	return best
end

-- Sends one idle worker of `building` to fetch `goods` from `source` for `target`
local function StartHaul(building, workerOid, targetOid, sourceOid, goods)
	local task = Task:Create({
		{cmd = "CMD_DELIVER", targetOid = targetOid, sourceOid = sourceOid, goods = goods},
		{cmd = "CMD_RETURN"},
	}, 1, SUPPLY_TASK_NAME)
	task.once = true
	task.buildingOid = building.oid
	task:AllocateWorker(workerOid)
	return task
end


-- The one push in the system: when the store for `goods` has less than `keepFree` room
-- left, an idle worker carries some to a store of the site's or a warehouse (FindStore). (Everything else is pulled.)
local function HaulExcess(building, goods, keepFree)
	if building:Capacity(goods) - building:Stock(goods) >= keepFree then return end
	if building:Available(goods) <= 0 then return end
	local workerOid = FirstIdleWorker(building)
	if not workerOid then return end
	local store = FindStore(building, goods)
	if store then
		StartHaul(building, workerOid, store.oid, building.oid, goods)
	end
end
-- Is there any that it would do to take away? (for Building.Use)
local function CanHaul(building, goods)
	return building:Available(goods) > 0 and FindStore(building, goods) ~= nil
end
GG.HaulExcess = HaulExcess
GG.CanHaul = CanHaul
GG.StartHaul = StartHaul


-- WAREHOUSE
-- Holds any goods. Producers send their excess here, and consumers can fetch from here
-- when no producer has any to spare.
local Warehouse = State.NewClass("warehouse", Building)
Warehouse.maxWorkers = 2
Warehouse.luaPlaced = true -- solid, so the yard's engine builder would "assist" the site for free
Warehouse.isWarehouse = true
-- A save from before there was some kind of goods has no room for it
Warehouse.OnLoad = function(self)
	Building.OnLoad(self)
	for goods, room in pairs(table.unserialize(UnitDefNames[self.defName].customParams.stores)) do
		self.stores[goods] = self.stores[goods] or room
	end
end
Warehouse.Offers = function(self, goods)
	return self.finished and GG.Goods.Valid(goods)
end


-- PRODUCER
local Fuel -- see FUEL, below
local Producer = State.NewClass("producer", Building)
Producer.maxWorkers = 2
Producer.luaPlaced = true -- as for warehouses
Producer.progress = 0
Producer.fire = 0 -- how many more batches the fire will do, if it needs one

-- How many work here, if the unitdef says (customParams.maxworkers). Not left to the save, so that a
-- change to the unitdef counts in games that were saved before it
Producer.SetPlaces = function(self)
	local cp = UnitDefNames[self.defName].customParams
	self.maxWorkers = tonumber(cp.maxworkers) or nil
	self.fuelLasts = tonumber(cp.fuellasts) or nil -- how many batches a bundle of firewood does, if it needs a fire
end

Producer.OnLoad = function(self)
	Building.OnLoad(self)
	Fuel.MakeRoom(self, true)
	self:SetPlaces()
	if GG.Stations then GG.Stations.Resume(self) end
end

Producer.Begin = function(cls, defName, ...)
	local obj = Building.Begin(cls, defName, ...)
	if obj then
		obj:SetPlaces()
		local recipe = UnitDefNames[obj.defName].customParams.recipe -- (defName may be a unitdef ID)
		obj.recipe = recipe and table.unserialize(recipe) -- (a quarry has none)
	end
	return obj
end

Producer.Offers = function(self, goods)
	return self.finished and self.recipe ~= nil and self.recipe.output == goods
end

Producer.CanWork = function(self)
	local r = self.recipe
	for goods, amount in pairs(r.inputs) do
		if self:Stock(goods) < amount then return false end
	end
	return self:HasFire() and not self:NoRoom()
end

-- Is its store too full for what it would make next?
Producer.NoRoom = function(self)
	local r = self.recipe
	return r ~= nil and self:Capacity(r.output) - self:Stock(r.output) < r.amount
end

-- Is there a fire for the next batch, or something to make one with (or no need of any)?
Producer.HasFire = function(self)
	if not self.fuelLasts or self.fire >= 1 then return true end
	for _, goods in ipairs(Fuel.Kinds(self)) do
		if self:Stock(goods) >= 1 then return true end
	end
	return false
end

-- The info panel draws a line starting "~bar|label|fraction" as a progress bar. Resent when
-- the bar would move by a twentieth, not on every tick.
local function Fraction(self)
	return self.recipe and math.min(self.progress / self.recipe.work, 1) or 0
end

Producer.InfoLines = function(self)
	local lines = Building.InfoLines(self)
	if self.recipe and self.finished then
		local label = self:CanWork() and "Working" or "Waiting"
		table.insert(lines, 1, string.format("~bar|%s|%.2f", label, Fraction(self)))
		if not self:HasFire() then table.insert(lines, 2, "no fuel for the fire") end
		if self:NoRoom() and label == "Waiting" then
			table.insert(lines, 2, "no room for more " .. GG.Goods.Name(self.recipe.output):lower() .. " till some are taken")
		end
	end
	return lines
end

-- Tells the unit's script, if it wants to know (the windmill's sails turn, the bakehouse's chimney smokes). Told every tick:
-- the script ignores what it knows already, and one that was just loaded finds out at once.
-- And has its folk stand where they work, if there are places for that (production_stations.lua).
Producer.ShowWorking = function(self, working)
	local env = Spring.UnitScript.GetScriptEnv(self.unitID)
	if env and env.SetWorking then
		Spring.UnitScript.CallAsUnit(self.unitID, env.SetWorking, working)
	end
	if GG.Stations then GG.Stations.Update(self, working) end
end

-- How many can be at the work itself: one for each station, if it has them (it takes two to a saw, and a
-- third has nothing to hold). Anyone more is there to fetch and carry. (Stations on call are not among these)
Producer.Hands = function(self)
	local stations = GG.Stations and GG.Stations.Of(self)
	return stations and #stations or math.huge
end

Producer.Work = function(self)
	local r = self.recipe
	local could = self:CanWork()
	local atWork = GG.Stations and GG.Stations.CountAtWork(self) or Count(self.idleWorkers) -- (not those still on their way)
	self:ShowWorking(could and atWork > 0)
	if not could then
		if self.lastInfoState ~= false then self.lastInfoState = false; self:SendInfo() end
		return
	end
	self.progress = self.progress + math.min(atWork, self:Hands())
	local step = math.floor(Fraction(self) * 20)
	if step ~= self.lastInfoStep or self.lastInfoState ~= true then
		self.lastInfoStep, self.lastInfoState = step, true
		self:SendInfo()
	end
	if self.progress >= r.work then
		self.progress = self.progress - r.work
		for goods, amount in pairs(r.inputs) do
			self:Consume(goods, amount)
		end
		if self.fuelLasts then
			while self.fire < 1 do self.fire = self.fire + (Fuel.Burn(self) or 1) * self.fuelLasts end
			self.fire = self.fire - 1
		end
		self:ReceiveResource(r.output, r.amount)
	end
end

-- FUEL
-- What a building burns is any goods with `fuel` (goods.lua) that it has room for.
Fuel = {}
GG.Fuel = Fuel

-- Those goods, in a stable order
function Fuel.Kinds(building)
	local kinds = {}
	for _, goods in ipairs(GG.Goods.List()) do
		if GG.Goods.Fuel(goods) > 0 and building:Capacity(goods) > 0 then kinds[#kinds + 1] = goods end
	end
	return kinds
end

-- Puts one on the fire. Returns how long it lasts, beside firewood, and which goods it is, or nil if there is none
function Fuel.Burn(building)
	for _, goods in ipairs(Fuel.Kinds(building)) do
		if building:Stock(goods) >= 1 then
			building:Consume(goods, 1)
			return GG.Goods.Fuel(goods), goods
		end
	end
	return nil
end

-- A game that was saved before a building burnt anything has no room there for fuel. It is given it, and filled
-- if `full`, so that nobody goes cold because the game has changed.
function Fuel.MakeRoom(building, full)
	for goods, room in pairs(table.unserialize(UnitDefNames[building.defName].customParams.stores) or {}) do
		if GG.Goods.Fuel(goods) > 0 and not building.stores[goods] then
			building.stores[goods] = room
			if building.finished and full then building.resources[goods] = room end
		end
	end
end

-- Fetch missing inputs, one errand per input goods per tick, while workers are free.
-- keepWorking: always leave this many idle workers behind to work while there is input to work with
-- (fetching all the time makes nothing). When it has run dry everyone fetches, also if some is on its way: whoever stayed
-- would only stand there till it came. And with its store half full, nobody
-- is sent for less than they can carry: a full store would have someone walk to the mill for one flour after every loaf.
local function SupplyInputs(building, inputs, keepWorking)
	for _, goods in ipairs(GG.Goods.List()) do
		local batch = inputs[goods]
		if batch and building:Free(goods) > 0 then
			local workerOid = FirstIdleWorker(building)
			if not workerOid then return end
			if keepWorking and Count(building.idleWorkers) <= keepWorking
				and building:Stock(goods) >= batch then
				workerOid = nil -- (but it may still be short of something else)
			end
			local source = workerOid and FindSource(building, goods)
			if source and keepWorking
				and building:Stock(goods) + building:Incoming(goods) >= math.max(batch, building:Capacity(goods) / 2)
				and math.min(building:Free(goods), source:Available(goods)) < (State.Get(workerOid).stores[goods] or 1) then
				source = nil
			end
			if source then
				StartHaul(building, workerOid, building.oid, source.oid, goods)
			end
		end
	end
end
GG.SupplyInputs = SupplyInputs

-- What to fetch: { goods = how much of it is a batch }
Producer.Inputs = function(self)
	local inputs = self.recipe.inputs
	if self.fuelLasts or self.recipe.burns then -- (burns: a clamp, production_works_bricks.lua)
		inputs = {}
		for goods, amount in pairs(self.recipe.inputs) do inputs[goods] = amount end
		-- (a clamp burns many at once: until it has those, whoever works there alone has to go on fetching)
		local short = self.recipe.burns and not self:HasFire()
		for _, goods in ipairs(Fuel.Kinds(self)) do
			inputs[goods] = short and math.ceil(self.recipe.burns / GG.Goods.Fuel(goods)) or 1
		end
	end
	return inputs
end

Producer.Supply = function(self)
	local hands = self:Hands()
	SupplyInputs(self, self:Inputs(), hands < math.huge and hands or 1)
end

-- Those at the work, one to fetch each goods that it has room for and that can be had, and one to clear away what it has made
Producer.Use = function(self)
	if not self.recipe then return self.maxWorkers end
	local n = self:AtWorkUse()
	for goods in pairs(self:Inputs()) do
		if self:Free(goods) > 0 and FindSource(self, goods) then n = n + 1 end
	end
	if CanHaul(self, self.recipe.output) then n = n + 1 end
	return math.min(n, self.maxWorkers)
end
Producer.AtWorkUse = function(self)
	return self:CanWork() and math.min(self:Hands(), self.maxWorkers) or 0
end

Producer.Tick = function(self)
	if not self.recipe then return end
	self:Work()
	self:Supply()
	-- With a hand to spare from the work it is cleared away in good time, else only when it is nearly in the way
	local keepFree = self.recipe.amount * 2
	if Count(self.idleWorkers) > self:Hands() then
		keepFree = math.max(keepFree, math.floor(self:Capacity(self.recipe.output) / 4))
	end
	HaulExcess(self, self.recipe.output, keepFree)
end

GG.FindSource = FindSource


else
-- UNSYNCED
end
