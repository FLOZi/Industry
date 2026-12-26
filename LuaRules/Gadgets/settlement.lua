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
-- A home is a building whose "workers" are its residents (folk units that come with it).
-- Its customParams: residents = n, stores = { bread = capacity }.
--
-- Residents fetch their own bread, pulling it from the nearest building that offers it
-- (bakeries and, for now, warehouses: a home can refuse sources with CanFetchFrom later).
-- Every `eatTicks` ticks (10 frames each) each resident eats one bread. If there is not
-- enough, hunger rises one level (to MAX_HUNGER); a full meal lowers it one level. Hungry
-- residents walk more slowly. Starvation, disease and leaving town come later.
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
Home.maxWorkers = 2
Home.recruits = 2
Home.hunger = 0
Home.mealClock = 0
Home.eatTicks = 100
Home.breadEaten = 0 -- running total, for the record

Home.Begin = function(cls, defName, ...)
	local obj = Building.Begin(cls, defName, ...)
	if obj then
		local residents = tonumber(UnitDefNames[obj.defName].customParams.residents) or 2
		obj.maxWorkers = residents
		obj.recruits = residents
	end
	return obj
end

-- Walking speed for the current hunger
Home.SpeedFactor = function(self)
	return 1 - SLOW_PER_LEVEL * self.hunger
end

Home.ApplyHunger = function(self)
	for oid in pairs(self.workers) do
		local resident = State.Get(oid)
		if resident and resident.unitID then
			SetSpeedFactor(resident.unitID, self:SpeedFactor())
		end
	end
end

-- One meal: each resident eats one bread
Home.Eat = function(self)
	local residents = self.workerCount
	if residents == 0 then return end
	local eaten = math.min(residents, self:Stock(FOOD))
	if eaten > 0 then
		self:Consume(FOOD, eaten)
		self.breadEaten = self.breadEaten + eaten
	end
	if eaten < residents then
		self.hunger = math.min(self.hunger + 1, MAX_HUNGER)
	else
		self.hunger = math.max(self.hunger - 1, 0)
	end
	self:ApplyHunger()
end

Home.Tick = function(self)
	self.mealClock = self.mealClock + 1
	if self.mealClock >= self.eatTicks then
		self.mealClock = 0
		self:Eat()
	end
	GG.SupplyInputs(self, { [FOOD] = 1 }, false)
end

-- Residents who move in later (or are replaced) start at the home's current pace
Home.AssignWorker = function(self, worker)
	local result = Building.AssignWorker(self, worker)
	if worker and worker.unitID and self.hunger > 0 then
		SetSpeedFactor(worker.unitID, self:SpeedFactor())
	end
	return result
end

function gadget:UnitDestroyed(unitID)
	baseSpeed[unitID] = nil
end


else
-- UNSYNCED
end
