function gadget:GetInfo()
	return {
		name = "Settlement",
		desc = "Homes: folk who live in them, eat bread, and slow down when hungry",
		author = "FLOZi",
		date = "26 December 2026",
		license = "GNU GPL v2",
		layer = 0,
		enabled = true
	}
end

if (gadgetHandler:IsSyncedCode()) then
--SYNCED

--------------------------------------------------------------------------------
-- NOTE: named to load AFTER manager_workers.lua and production.lua, which it builds on.
--
-- A home is where folk live and eat. Residents come with it (customParams.residents). One of
-- them is its housekeeper (its one worker, who fetches the bread); the rest have no job until
-- a building has a vacancy, when they are taken on automatically.
-- Its customParams: residents = n, stores = { bread = capacity }.
--
-- The housekeeper fetches bread for everyone, pulling it from the nearest building that offers it
-- (bakeries and, for now, warehouses: a home can refuse sources with CanFetchFrom later).
-- Every `eatTicks` ticks (10 frames each) each resident eats one bread if there is any:
-- a meal lowers that person's hunger a level, going without raises it (to MAX_HUNGER). Hungry
-- folk walk more slowly. Hunger belongs to the person. Starvation, disease and leaving town come later.
--------------------------------------------------------------------------------

local State = GG.State
local Building = State.classes.building

local MAX_HUNGER = 3
local SLOW_PER_LEVEL = 0.2 -- each level of hunger takes this much off walking speed
local FOOD = "bread"

local baseSpeed = {} -- unitID -> its normal speed, read the first time it is changed

-- Sets a unit's walking speed as a fraction of normal (1 = normal)
local function SetSpeedFactor(unitID, factor)
	if not (Spring.GetUnitMoveTypeData and Spring.MoveCtrl and Spring.MoveCtrl.SetGroundMoveTypeData) then
		return -- not available: hunger has no effect on speed
	end
	if not baseSpeed[unitID] then
		local data = Spring.GetUnitMoveTypeData(unitID)
		baseSpeed[unitID] = data and data.maxSpeed
	end
	if baseSpeed[unitID] then
		Spring.MoveCtrl.SetGroundMoveTypeData(unitID, "maxSpeed", baseSpeed[unitID] * factor)
	end
end

local Home = State.NewClass("home", Building)
Home.maxWorkers = 1 -- the housekeeper: the one resident who fetches the bread
Home.residentCount = 2
Home.mealClock = 0
Home.eatTicks = 250
Home.breadEaten = 0 -- running total, for the record

Home.Init = function(self)
	self.residents = {} -- [workerOid] = true: everyone who lives and eats here
end

Home.Begin = function(cls, defName, ...)
	local obj = Building.Begin(cls, defName, ...)
	if obj then
		obj.residentCount = tonumber(UnitDefNames[obj.defName].customParams.residents) or 2
	end
	return obj
end

-- Walking speed for a hunger level
local function SpeedFactor(hunger)
	return 1 - SLOW_PER_LEVEL * hunger
end

local function ApplyHunger(resident)
	if resident.unitID then
		SetSpeedFactor(resident.unitID, SpeedFactor(resident.hunger))
	end
end

-- Someone starts living here. The first to arrive keeps house (fetches the bread); the
-- others are free to take work wherever there is a vacancy.
Home.AddResident = function(self, worker)
	worker.homeOid = self.oid
	self.residents[worker.oid] = true
	if self.workerCount < self.maxWorkers and not worker.workplaceOid then
		self:AssignWorker(worker)
	end
	ApplyHunger(worker)
	self:SendInfo()
end

-- The residents it comes with turn up just outside it: the middle of a solid building is no
-- place to start
Home.MoveIn = function(self)
	local ud = UnitDefNames[self.defName]
	local x, z = self.xyz[1], self.xyz[3] + math.max(ud.xsize, ud.zsize) * 4 + 8
	for _ = 1, self.residentCount do
		local worker = State.classes.worker:Begin(x, Spring.GetGroundHeight(x, z), z)
		if not worker then break end
		self:AddResident(worker)
	end
end
Home.OnBuilt = Home.MoveIn

-- A loaded game has made the units again: their walking speed is not saved, hunger is
Home.OnLoad = function(self)
	local oids = {}
	for oid in pairs(self.residents) do oids[#oids + 1] = oid end
	table.sort(oids)
	for _, oid in ipairs(oids) do
		local resident = State.Get(oid)
		if resident then ApplyHunger(resident) end
	end
end

Home.ResidentCount = function(self)
	local n = 0
	for _ in pairs(self.residents) do n = n + 1 end
	return n
end

-- One meal: each resident eats one bread if there is any. A meal lowers that person's hunger
-- a level, going without raises it.
Home.Eat = function(self)
	local oids = {}
	for oid in pairs(self.residents) do oids[#oids + 1] = oid end
	table.sort(oids)
	for _, oid in ipairs(oids) do
		local resident = State.Get(oid)
		if resident then
			if self:Stock(FOOD) >= 1 then
				self:Consume(FOOD, 1)
				self.breadEaten = self.breadEaten + 1
				resident.hunger = math.max(resident.hunger - 1, 0)
			else
				resident.hunger = math.min(resident.hunger + 1, MAX_HUNGER)
			end
			ApplyHunger(resident)
		end
	end
	self:SendInfo()
end

-- Listed when the home is selected: each resident, their hunger in brackets, and their job
Home.InfoLines = function(self)
	if not self.finished then
		return Building.InfoLines(self) -- a site: what has been delivered
	end
	local oids = {}
	for oid in pairs(self.residents) do oids[#oids + 1] = oid end
	table.sort(oids)
	-- ~bar lines are progress bars, see production.lua
	local lines = { string.format("~bar|Next meal|%.2f", math.min(self.mealClock / self.eatTicks, 1)),
		"residents " .. #oids .. "/" .. self.residentCount }
	for _, oid in ipairs(oids) do
		local resident = State.Get(oid)
		if resident then
			local job = resident.workplaceOid and State.Get(resident.workplaceOid)
			lines[#lines + 1] = resident.name .. " (" .. resident.hunger .. ") - "
				.. (job and (job == self and "housekeeper" or job.defName) or "jobless")
		end
	end
	return lines
end

Home.Tick = function(self)
	self.mealClock = self.mealClock + 1
	if self.mealClock >= self.eatTicks then
		self.mealClock = 0
		self:Eat()
	end
	-- the meal timer moves the bar by a twentieth at a time
	local step = math.floor(self.mealClock / self.eatTicks * 20)
	if step ~= self.lastInfoStep then
		self.lastInfoStep = step
		self:SendInfo()
	end
	GG.SupplyInputs(self, { [FOOD] = 1 }, false)
end

--------------------------------------------------------------------------------
-- Work for the jobless: folk with a home but no workplace take vacancies, nearest first.
-- (Later: weights and enforced allocations from the player.)

local EMPLOY_FRAMES = 90

local function Employ()
	local jobless = {}
	State.ForEach(function(o)
		if o.type == "worker" and o.homeOid and not o.workplaceOid and o.unitID then jobless[#jobless + 1] = o end
	end)
	if #jobless == 0 then return end
	table.sort(jobless, function(a, b) return a.oid < b.oid end)
	local vacancies = {}
	State.ForEach(function(o)
		if o.type ~= "worker" and o.type ~= "home" and o.AssignWorker and o.finished and o.unitID
			and o.workerCount < o.maxWorkers then
			vacancies[#vacancies + 1] = o
		end
	end)
	-- the yard last: it has room for ten, so that work would fill it before anywhere else got a hand
	table.sort(vacancies, function(a, b)
		local ay, by = a.type == "yard", b.type == "yard"
		if ay ~= by then return by end
		return a.oid < b.oid
	end)
	for _, building in ipairs(vacancies) do
		local bx, _, bz = Spring.GetUnitPosition(building.unitID)
		while building.workerCount < building.maxWorkers and #jobless > 0 do
			local best, bestD
			for i, w in ipairs(jobless) do
				local x, _, z = Spring.GetUnitPosition(w.unitID)
				local d = (x - bx) ^ 2 + (z - bz) ^ 2
				if not bestD or d < bestD then best, bestD = i, d end
			end
			building:AssignWorker(table.remove(jobless, best))
		end
		if #jobless == 0 then return end
	end
end

function gadget:GameFrame(n)
	if n % EMPLOY_FRAMES == 0 then Employ() end
end

function gadget:UnitDestroyed(unitID)
	baseSpeed[unitID] = nil
end


else
-- UNSYNCED
end
