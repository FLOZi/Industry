function gadget:GetInfo()
	return {
		name = "Worker Manager",
		desc = "Manages worker command issuing",
		author = "FLOZi (C. Lawrence)",
		date = "30/10/2018",
		license = "GNU GPL v2",
		layer = -1,
		enabled = true
	}
end

if (gadgetHandler:IsSyncedCode()) then
--SYNCED

--------------------------------------------------------------------------------
-- Objects live in GG.State (LuaRules/Includes/state.lua). Read its header first:
--
--   * An object is plain data with its class as metatable, so it can be saved.
--   * obj.oid is its stable ID. Every field that refers to another object holds
--     that object's oid (workplaceOid, yardOid, taskOid, ...), never a unit ID.
--   * obj.unitID is the engine handle: transient, only used when calling Spring.
--
-- Fields that hold oids, for reference:
--   worker    workplaceOid, homeOid, taskOid, cartOid (the yard whose hand cart he has)
--   building  yardOid, costsTaskOid, buildTaskOid, workers[oid], idleWorkers[oid]
--   yard      sites[i].item                 (queue entries, see GG.pqueue), porterOid, cartWithOid
--   building  worksOid (production_sites.lua), and a works its anchorOid and parts[i]
--   task      yardOid, siteOid, workerIndex[oid], cmdQ[i].targetOid
--------------------------------------------------------------------------------

local State = GG.State
local pqueue = GG.pqueue
local Walls = VFS.Include("LuaRules/Includes/walls.lua") -- the yard's fence and shed

-- Runtime-only: what each crop does. Fields refer to it by name (cropName).
local CROPS = {
	wheat = {
		resource    = "wheat",
		sowingRate  = 1, -- how many worker ticks are required to sow each square
		growthRate  = 2, -- %/tick
		harvestRate = 1, -- how much is harvested per worker tick
		spoilRate   = 1, -- how quickly the crop deteriorates after harvesting window passes
	},
}
GG.Crops = CROPS

-- Returns the object for an engine unit ID. NOTE: the argument is a *unitID*. To look
-- an object up by its stable ID use GG.State.Get(oid).
local function GetObjectFromUnitID(unitID)
	return State.GetByUnit(unitID)
end
GG.GetObjectFromID = GetObjectFromUnitID

-- Forward declaration, defined below Task
local IssueStep


-- OBJECT
-- Anything that is also an engine unit and holds resources.
local Object = State.NewClass("object")
-- attributes
Object.Init = function(self)
	self.defName = ""
	self.resources = {}
end

-- methods
-- Creates the unit and the object that goes with it. Called on the class,
-- e.g. Yard:Begin("log_buildersyard", x, y, z, 0, true)
Object.Begin = function(cls, defName, x, y, z, facing, noBuild)
	local obj = State.Create(cls)
	if type(defName) ~= "string" then -- TODO: get rid of this crap
		defName = UnitDefs[defName].name
	end
	obj.defName = defName
	if not x then
		x, y, z = Spring.GetTeamStartPosition(0)
	end
	obj.xyz = {x, y, z}
	obj.facing = facing or 0

	-- The object is bound to its unit only once the unit exists, so the callins
	-- fired from inside CreateUnit (UnitCreated, UnitFinished) do not find it yet.
	local unitID = Spring.CreateUnit(defName, x, y, z, obj.facing, 0, (not noBuild) and cls.buildSite)
	if not unitID then
		Spring.Echo("[manager_workers] CreateUnit failed for " .. defName)
		State.Remove(obj.oid)
		return nil
	end
	State.Bind(obj, unitID)
	-- Placed finished must mean finished. The engine can report a unit as being built for a moment
	-- after CreateUnit (it does for every one at game start, and then they work), and a unit left
	-- that way has all its commands off and shows "under construction": so complete it. (Not
	-- logged: it is the usual case.)
	if noBuild and Spring.GetUnitIsBeingBuilt and Spring.GetUnitIsBeingBuilt(unitID) then
		Spring.SetUnitHealth(unitID, { build = 1 })
	end

	local ud = UnitDefNames[defName]
	local cp = ud.customParams
	obj.buildTime = ud.buildTime
	obj.buildLeft = ud.buildTime
	if cp.costs then
		obj.costs = table.unserialize(cp.costs)
		obj.needs = table.unserialize(cp.costs)
	end
	obj.stores = table.unserialize(cp.stores)
	if noBuild then -- placed finished (not through a site): it works from the start
		obj.costs, obj.needs = nil, nil -- nothing is owed to it
		obj.finished = true
		State.AddTicker(obj.oid)
		obj:SendInfo() -- (it says what it is: a workplace's priority, for one)
	end
	obj:ShowSite()

	return obj
end

-- STORAGE
-- obj.stores[goods] is how much of that goods the object can hold (from the unitdef's
-- `stores`; for workers, what they can carry). Anything not listed cannot be held.
Object.Stock = function(self, goods)
	return self.resources[goods] or 0
end
Object.Capacity = function(self, goods)
	return self.stores and self.stores[goods] or 0
end
-- Space that is promised to loads already on their way counts as taken, so two workers
-- are never sent to fill the same gap.
Object.Incoming = function(self, goods)
	return self.incoming and self.incoming[goods] or 0
end
Object.Free = function(self, goods)
	return math.max(self:Capacity(goods) - self:Stock(goods) - self:Incoming(goods), 0)
end
-- Stock that is promised to a worker on the way to collect it
Object.Outgoing = function(self, goods)
	return self.outgoing and self.outgoing[goods] or 0
end
-- What can still be promised to someone else
Object.Available = function(self, goods)
	return math.max(self:Stock(goods) - self:Outgoing(goods), 0)
end

-- Reservations. Each Reserve is paired with a Release (when the load is picked up or
-- dropped, or its worker dies). Both fail rather than over-promise.
Object.ReserveIncoming = function(self, goods, amount)
	if amount <= 0 or self:Free(goods) < amount then return false end
	self.incoming = self.incoming or {}
	self.incoming[goods] = self:Incoming(goods) + amount
	return true
end
Object.ReleaseIncoming = function(self, goods, amount)
	if not self.incoming then return end
	self.incoming[goods] = math.max(self:Incoming(goods) - amount, 0)
	if self.incoming[goods] == 0 then self.incoming[goods] = nil end
end
Object.ReserveOutgoing = function(self, goods, amount)
	if amount <= 0 or self:Available(goods) < amount then return false end
	self.outgoing = self.outgoing or {}
	self.outgoing[goods] = self:Outgoing(goods) + amount
	return true
end
Object.ReleaseOutgoing = function(self, goods, amount)
	if not self.outgoing then return end
	self.outgoing[goods] = math.max(self:Outgoing(goods) - amount, 0)
	if self.outgoing[goods] == 0 then self.outgoing[goods] = nil end
end
-- Would ReceiveResource take this much? Materials a site is waiting for are consumed
-- on arrival, so they never count against its storage. (Once it is finished they are goods like
-- any other: a saw pit is built of timber, and then makes it.)
local function IsMaterial(object, goods)
	return not object.finished and object.costs and object.costs[goods] ~= nil
end
Object.CanReceive = function(self, goods, amount)
	if IsMaterial(self, goods) then
		return true
	end
	return self:Free(goods) >= amount
end

-- Returns true if the goods were taken, false if not (unknown goods, or no room).
Object.ReceiveResource = function(self, resource, amount)
	if not GG.Goods.Valid(resource) then
		Spring.Echo("[manager_workers] unknown goods '" .. tostring(resource) .. "'")
		return false
	end
	if not self:CanReceive(resource, amount) then
		return false
	end
	--Spring.Echo(self.oid .. "(" .. self.defName .. ") received " .. amount .. " " .. resource)
	if IsMaterial(self, resource) then -- if for construction deduct from costs
		self.costs[resource] = math.max(self.costs[resource] - amount, 0)
		self:SendInfo() -- the delivered/required lines
		self:ShowSite()
		local remain = 0
		for _, cost in pairs(self.costs) do
			remain = remain + cost
		end
		if remain <= 0 then
			Spring.Echo(self.defName, "All costs satisfied! Commence building.")
			self.readyToBuild = true
			local costsTask = State.Get(self.costsTaskOid)
			if costsTask then
				costsTask:Finish()
			end
		end
	else -- otherwise add to our stockpile
		self.resources[resource] = (self.resources[resource] or 0) + amount
		SendToUnsynced("SetUnitResourceEvent", self.unitID, resource, self.resources[resource])
	end
	return true
end

-- toOid is the *oid* of the receiving object. All or nothing: returns false, moving
-- nothing, if this object does not hold enough, the receiver has no room, or it is gone.
Object.TransferResource = function(self, toOid, resource, amount)
	-- TODO: sanity check on separation?
	local to = State.Get(toOid)
	if not to or self:Stock(resource) < amount or not to:CanReceive(resource, amount) then
		return false
	end
	self.resources[resource] = self.resources[resource] - amount
	SendToUnsynced("SetUnitResourceEvent", self.unitID, resource, self.resources[resource])
	to:ReceiveResource(resource, amount)
	return true
end

-- Uses goods up (eaten, or made into something else): the opposite of ReceiveResource
Object.Consume = function(self, goods, amount)
	self.resources[goods] = math.max(self:Stock(goods) - amount, 0)
	SendToUnsynced("SetUnitResourceEvent", self.unitID, goods, self.resources[goods])
end

-- Does this object hand out this goods to anyone who comes for it? (Producers offer what
-- they make, warehouses everything; what a building needs as input is never offered.)
Object.Offers = function(self, goods)
	return false
end

-- Called just before the object is removed because its unit has died
Object.OnDestroyed = function(self)
end

-- Called every 10 frames for objects in the ticker list. Most objects do nothing.
Object.Tick = function(self)
end

-- What a selected building lists under its stock (see gui_info_panel.lua): its workers, or for
-- a home its residents. Objects that have InfoLines send it whenever it changes.
Object.SendInfo = function(self)
	if self.unitID and self.InfoLines then
		SendToUnsynced("SetUnitInfoEvent", self.unitID, table.concat(self:InfoLines(), "\n"))
	end
end

-- Shows on the ground how far a building site has got: see Building.ShowSite
Object.ShowSite = function(self)
end

GG.Object = Object


-- WORKER
-- For Scripts/Folk.lua as well
GG.Folk = {
	looks = VFS.Include("LuaRules/Configs/folk_looks.lua"),
	walk = VFS.Include("LuaRules/Configs/folk_walk.lua"),
	carried = VFS.Include("LuaRules/Configs/carried.lua"),
}
GG.BuildingLooks = VFS.Include("LuaRules/Configs/building_looks.lua")
local SEXES = { "folk_male", "folk_female" } -- as many of one as of the other, and they do the same work

local Worker = State.NewClass("worker", Object)
-- attributes
Worker.Init = function(self)
	self.name = ""
	-- workplaceOid, taskOid: set when assigned, nil otherwise
end
Worker.idle = true
Worker.hunger = 0 -- 0 (fed) .. 3, see settlement.lua; homeOid: the home they live in and eat at, if any
Worker.step = 0 -- counts the task steps this worker has been given, see IssueStep

-- methods
Worker.SetName = function(self, newName)
	self.name = newName
	--Spring.Echo("Hello, my name is " .. newName)
end

-- Folk made on top of one another are pushed apart by the engine, at up to walking speed and without
-- a word to their scripts. So: x, z if nobody is standing there, or else the nearest place that is
-- clear and can be walked to. (self: a unit who may be standing there: their own is not in their way)
local ELBOW_ROOM, FURTHEST_RING = 18, 3 -- elmos (they are 16 across); rings of places to try
local function ClearSpot(x, z, self)
	local folkDefID = UnitDefNames[SEXES[1]].id
	for ring = 0, FURTHEST_RING do
		local places = math.max(ring * 6, 1)
		for i = 1, places do
			local angle = 2 * math.pi * i / places
			local px, pz = x + ring * ELBOW_ROOM * math.sin(angle), z + ring * ELBOW_ROOM * math.cos(angle)
			local near = Spring.GetUnitsInCylinder(px, pz, ELBOW_ROOM - 1)
			if (#near == 0 or (#near == 1 and near[1] == self))
				and Spring.TestMoveOrder(folkDefID, px, Spring.GetGroundHeight(px, pz), pz) then
				return px, pz
			end
		end
	end
	return x, z
end
GG.Folk.ClearSpot = ClearSpot

Worker.Begin = function(cls, x, y, z)
	if not x then x, y, z = Spring.GetTeamStartPosition(0) end
	local px, pz = ClearSpot(x, z)
	if px ~= x or pz ~= z then x, y, z = px, Spring.GetGroundHeight(px, pz), pz end
	local worker = Object.Begin(cls, SEXES[math.random(1, #SEXES)], x,y,z)
	if not worker then
		return nil
	end
	local cp = UnitDefNames[worker.defName].customParams
	worker:SetStores()
	local names = table.unserialize(cp.names)
	worker:SetName(names[1][math.random(1, #names[1])] .. " " .. names[2][math.random(1, #names[2])])
	Spring.SetUnitTooltip(worker.unitID, worker:Tooltip())
	worker.look = GG.Folk.looks.Random(worker.defName)
	worker:Dress()
	worker:SendInfo() -- (so even someone with no work and no home says so)
	return worker
end

-- A worker carries one kind of goods at a time, as many as its carry weight allows
Worker.SetStores = function(self)
	local carryWeight = tonumber(UnitDefNames[self.defName].customParams.carryweight) or 0
	self.stores = {}
	for _, goods in ipairs(GG.Goods.List()) do
		self.stores[goods] = GG.Goods.Load(carryWeight, goods)
	end
end

-- THE HAND CART. The yard has one (customParams.cart: how many times a usual load it takes), and its porter
-- has it for each errand: see Yard.LendCart. worker.cart is true while he does. It goes back when he has
-- handed over his load, or if the errand comes to nothing. Whoever still has a load keeps the cart that it is in.
local carts = {} -- carts[defName] = customParams.cart, or false (not saved: so that a change to it reaches old games)
local function CartLoads(defName)
	if carts[defName] == nil then
		carts[defName] = tonumber(UnitDefNames[defName].customParams.cart) or false
	end
	return carts[defName]
end
-- How many usual loads they can take at once: 1 for anyone without a cart
Worker.Loads = function(self)
	local yard = self.cart and State.Get(self.cartOid)
	return yard and CartLoads(yard.defName) or 1
end
Worker.Capacity = function(self, goods)
	return math.floor(Object.Capacity(self, goods) * self:Loads())
end
local function EmptyHanded(worker)
	for _, amount in pairs(worker.resources) do
		if amount > 0 then return false end
	end
	return true
end
-- Forgets the cart. The yard need not be told: see Yard.CartIn
local function GiveBackCart(worker)
	worker.cart, worker.cartOid = nil, nil
end

-- What they carry is seen (worker.barrow: what they have now is in a barrow, as it was dug: saved, and gone when it is empty): their arms are held for it (Scripts/Folk.lua), and gfx_carried.lua draws it
Worker.ShowLoad = function(self)
	local load, amount
	for _, goods in ipairs(GG.Goods.List()) do
		if self:Stock(goods) > 0 and GG.Folk.carried[goods] then
			load, amount = goods, self:Stock(goods)
			break
		end
	end
	local seenAs = load
	if not load then
		self.barrow = nil -- it is empty: they have left it
	elseif self.barrow and not self.cart and GG.Folk.carried["barrow_" .. load] then
		seenAs = "barrow_" .. load
	end
	local still = false
	if not load and self._tool and not self.cart then seenAs, amount, still = self._tool, 1, not self._working end
	local held = self.cart and GG.Folk.carried.handcart or seenAs and GG.Folk.carried[seenAs] -- (what is in a cart is not in their arms)
	local env = Spring.UnitScript.GetScriptEnv(self.unitID)
	if env and env.Carry then
		Spring.UnitScript.CallAsUnit(self.unitID, env.Carry, held and held.pose, still)
	end
	SendToUnsynced("FolkCarry", self.unitID, seenAs, amount, self.cart and true or nil)
	if GG.ApplyWalkingSpeed then GG.ApplyWalkingSpeed(self) end -- (some things are heavy: settlement.lua)
end
-- Has them take up a tool from carried.lua, and be at work with it or only have it with them. nil: put it
-- away. That is done for them when a step or a job is over. It is only for show, and is not seen while
-- they have a load. (Not saved: whoever is at work says so again.)
Worker.Use = function(self, tool, working)
	working = tool and working or nil
	if self._tool == tool and self._working == working then return end
	self._tool, self._working = tool, working
	self:ShowLoad()
end
Worker.ReceiveResource = function(self, ...)
	local taken = Object.ReceiveResource(self, ...)
	if taken then self:ShowLoad() end
	return taken
end
Worker.TransferResource = function(self, ...)
	local given = Object.TransferResource(self, ...)
	if given then
		if self.cart and EmptyHanded(self) then GiveBackCart(self) end
		self:ShowLoad()
	end
	return given
end

-- Puts on the unit what worker.look says. Call it again if that changes
Worker.Dress = function(self)
	local env = Spring.UnitScript.GetScriptEnv(self.unitID)
	if env and env.Dress then
		Spring.UnitScript.CallAsUnit(self.unitID, env.Dress, self.look)
	end
end

-- Steps out of the building they are seen at work in, if they are: see production_stations.lua
Worker.LeaveStation = function(self)
end

Worker.Assign = function(self, buildingOid)
	self.workplaceOid = buildingOid
	local home = State.Get(self.homeOid)
	if home then home:SendInfo() end -- it lists where its residents work
	self:SendInfo()
end

-- What a selected person shows under their name: where they work and where they live
local function PlaceName(oid)
	local place = State.Get(oid)
	if not place then return nil end
	local ud = UnitDefNames[place.defName]
	if not ud then return place.defName end
	-- as the panel names a unit: its description ("Windmill"), else its human name, else its own name
	if ud.tooltip and ud.tooltip ~= "" then return ud.tooltip end
	if ud.humanName and ud.humanName ~= "" then return ud.humanName end
	return ud.name
end
Worker.InfoLines = function(self)
	local work, home = PlaceName(self.workplaceOid), PlaceName(self.homeOid)
	local job = work and ((State.Get(self.workplaceOid).type == "home") and "housekeeper at " .. work or "works at " .. work)
	return { "Occupation: " .. (job or "jobless"), "Residence: " .. (home and ("lives at " .. home) or "homeless") }
end
-- A person's place of work was let go: say so (the building has already sent its own list)
Worker.Dismissed = function(self)
	self.workplaceOid = nil
	self:SendInfo()
end
-- The unit's tooltip, which the UI shows as their name. Set again after a load (SaveLoad.Resend in game_saveload.lua)
Worker.Tooltip = function(self)
	return self.name
end
-- Called when a loaded game has made this worker's unit again
Worker.OnLoad = function(self)
	self:SetStores() -- (there may be goods now that there were not when it was saved)
	self.look = self.look or GG.Folk.looks.Random(self.defName) -- (a save from before folk had looks)
	self:Dress()
	self:ShowLoad()
end
Worker.SetIdle = function(self, idle)
	--Spring.Echo("Worker", self.name, "is now idle")
	self.idle = idle
	if not idle then self:LeaveStation() end
	self:Use(nil)
	local building = State.Get(self.workplaceOid)
	if building then
		building.idleWorkers[self.oid] = idle or nil
	end
end

Worker.TaskAllocated = function(self, task)
	self.taskOid = task.oid
	self:SetIdle(false)
end

Worker.TaskNextCmd = function(self)
	self:Use(nil)
	local task = State.Get(self.taskOid)
	if task then
		task:NextCommand(self.oid)
	end
end

Worker.TaskFinished = function(self)
	self.taskOid = nil
	if self.cart and EmptyHanded(self) then -- the errand came to nothing
		GiveBackCart(self)
		self:ShowLoad()
	end
	self:SetIdle(true)
end


-- TASK
-- A list of commands that a group of workers each work through, repeating until the
-- task is finished. Not a unit.
local Task = State.NewClass("task")
Task.allocated = 0
Task.finished = false
Task.Init = function(self)
	self.name = ""
	-- cmdQ[i] = {cmd = "CMD_NAME", targetOid = oid or nil, sourceOid = oid or nil, goods = "name" or nil}
	-- (sourceOid and goods are for CMD_DELIVER fetching from a building.)
	-- Targets are oids and become unit IDs only when the order is given to the engine.
	self.cmdQ = {}
	self.workerIndex = {} -- [workerOid] = index into cmdQ of that worker's current command
end

Task.Create = function(cls, cmdQ, limit, name)
	local task = State.Create(cls)
	task.cmdQ = cmdQ
	task.limit = limit
	task.name = name
	return task
end

-- How long (in frames) before a refused step is tried again
local RETRY_FRAMES = 30
-- A one-off job (a supply errand) that has been refused this many times is dropped: what
-- it was for has probably been taken care of by someone else. Standing tasks never give up.
local GIVE_UP_TRIES = 4

-- What a step was for is gone before it was begun. A one-off job goes on to its next step (home, with
-- whatever they have), or its worker would stand there for good, and with the yard's cart if he is its porter.
-- A standing task is finished by whatever it belonged to.
local function SkipStep(workerOid, taskOid)
	local task = State.Get(taskOid)
	if task and task.once and task.workerIndex[workerOid] then task:NextCommand(workerOid) end
end

-- Resolves oids to unit IDs at the moment the order is given, so nothing here can go
-- stale across the delay (or a save/load) in between.
-- Only acts while the worker is still on the task that issued the step. If the engine
-- refuses the order (say the yard is out of stock, or the site is full), try again
-- shortly: the refusal is usually temporary. The retries stop by themselves when the
-- task finishes, the worker dies, or the target is gone.
-- step is the worker's step counter when this step was chosen: if the worker has been
-- given another step since, this one is out of date and must not interrupt it.
IssueStep = function(workerOid, taskOid, step, cmdName, targetOid, sourceOid, goods, tries)
	local worker = State.Get(workerOid)
	if not worker or not worker.unitID or worker.taskOid ~= taskOid or worker.step ~= step then
		return
	end
	local targetUnitID, sourceUnitID
	if targetOid then
		targetUnitID = State.UnitOf(targetOid)
		if not targetUnitID then
			SkipStep(workerOid, taskOid)
			return -- target no longer exists
		end
		if sourceOid then
			sourceUnitID = State.UnitOf(sourceOid)
			if not sourceUnitID then
				SkipStep(workerOid, taskOid)
				return -- source no longer exists
			end
		end
	end
	-- Only an order that cmd_deliver says it accepted counts as given. Neither the return
	-- value of GiveOrderToUnit nor the order queue is trusted: an order the engine drops
	-- (or refuses without saying) must be retried, or the worker would stand there for good.
	local deliver = GG.Deliver
	local accepted
	if sourceUnitID then
		accepted = deliver.Fetch(worker.unitID, targetUnitID, sourceUnitID, goods)
	else
		deliver.result[worker.unitID] = nil
		Spring.GiveOrderToUnit(worker.unitID, GG.CustomCommands.GetCmdID(cmdName), targetUnitID and {targetUnitID} or table.empty, table.empty)
		accepted = deliver.result[worker.unitID] == true
	end
	if not accepted then
		tries = (tries or 0) + 1
		local task = State.Get(taskOid)
		if task and task.once and tries >= GIVE_UP_TRIES then
			task:Finish()
		else
			GG.Delay.DelayCall(IssueStep, {workerOid, taskOid, step, cmdName, targetOid, sourceOid, goods, tries}, RETRY_FRAMES)
		end
	end
end

Task.NextCommand = function(self, workerOid)
	local nextIndex = self.workerIndex[workerOid] + 1
	if nextIndex > #self.cmdQ then
		if self.once then
			self:Finish() -- a one-off job: that was the last step
			return
		end
		nextIndex = 1 -- commands can repeat without the task being finished
	end
	local nextCmd = self.cmdQ[nextIndex]
	--Spring.Echo(workerOid, "NextCommand", nextCmd.cmd)
	local worker = State.Get(workerOid)
	worker.step = worker.step + 1
	GG.Delay.DelayCall(IssueStep, {workerOid, self.oid, worker.step, nextCmd.cmd, nextCmd.targetOid, nextCmd.sourceOid, nextCmd.goods}, 10)
	self.workerIndex[workerOid] = nextIndex
end

-- After a game is loaded the workers stand still with no orders: give each the step it was
-- on again. Whatever it had begun (a walk, a pick-up) starts over, which is what a retry does
-- anyway.
Task.Resume = function(self)
	if self.finished then return end
	local oids = {}
	for workerOid in pairs(self.workerIndex) do oids[#oids + 1] = workerOid end
	table.sort(oids)
	for _, workerOid in ipairs(oids) do
		local worker = State.Get(workerOid)
		local index = self.workerIndex[workerOid]
		if not worker then
			self:ReleaseWorker(workerOid)
		elseif index < 1 or not self.cmdQ[index] then
			self.workerIndex[workerOid] = 0
			self:NextCommand(workerOid)
		else
			local cmd = self.cmdQ[index]
			worker.step = worker.step + 1
			GG.Delay.DelayCall(IssueStep, {workerOid, self.oid, worker.step, cmd.cmd, cmd.targetOid, cmd.sourceOid, cmd.goods}, 10)
		end
	end
end

Task.AllocateWorker = function(self, workerOid)
	-- Allocation tracking
	if self.allocated == self.limit then return false end
	self.allocated = self.allocated + 1
	-- Start the worker on the task
	self.workerIndex[workerOid] = 0
	self:NextCommand(workerOid)
	local worker = State.Get(workerOid)
	worker:TaskAllocated(self)
end

-- A worker leaves the task for good (it died): free its place
Task.ReleaseWorker = function(self, workerOid)
	if self.workerIndex[workerOid] then
		self.workerIndex[workerOid] = nil
		self.allocated = self.allocated - 1
	end
end

Task.Finish = function(self)
	-- let the workers know
	for workerOid in pairs(self.workerIndex) do
		local worker = State.Get(workerOid)
		if worker then
			worker:TaskFinished()
		end
	end
	-- cleanup
	self.allocated = 0
	self.workerIndex = {}
	self.finished = true
	-- let the yard know
	local yard = State.Get(self.yardOid)
	if yard then
		yard:TaskFinished(self)
	end
	-- a finished task is done with: drop it, and the site's reference to it
	local site = State.Get(self.siteOid)
	if site then
		if site.costsTaskOid == self.oid then site.costsTaskOid = nil end
		if site.buildTaskOid == self.oid then site.buildTaskOid = nil end
	end
	State.Remove(self.oid)
end


-- BUILDING
local Building = State.NewClass("building", Object)
-- attributes
Building.maxWorkers = 2 -- probably overriden by most buildings?
-- How many of the yard's folk work one site at once belongs to the site: Building.BuilderLimit.
-- maxBuilders is only an override (nil: not set), read before the unitdef's customParams.maxBuilders
Building.maxBuilders = nil
Building.workerCount = 0
Building.buildTime = 0
Building.buildLeft = 0
Building.buildSite = true
-- Its site is wholly ours, so the engine's yard is not given the build order as well. It would never do anything about it, as the
-- yard is kept at 1% built (Scripts/Building.lua), but would show it as a ghost for ever, even once the site had gone
Building.luaPlaced = true
Building.readyToBuild = false
Building.inProgress = false
Building.finished = false
Building.off = false -- the player has switched off this part of a site: nobody is posted to it (settlement.lua)
Building.MAX_PRIORITY = 5
Building.hasWorks = true -- it is a place of work, and so the anchor of a `works` (production_sites.lua). false: a part of another's, or a home
Building.marksSite = true -- false: it has a look of its own until it is built, as a field and its posts do
Building.Init = function(self)
	self.workers = {} -- [workerOid] = true
	self.idleWorkers = {} -- [workerOid] = true
	-- yardOid, costsTaskOid, buildTaskOid: set when the building becomes a site
end
Building.Begin = function(cls, ...)
	local obj = Object.Begin(cls, ...)
	if obj then
		if obj.hasWorks then GG.Sites.Found(obj) end
		obj.look = GG.BuildingLooks.Random(obj.defName) -- nil if they are all alike
		obj:Dress()
	end
	return obj
end
-- Has the unit show the options that this building has (LuaRules/Configs/building_looks.lua). Call it again if self.look changes
Building.Dress = function(self)
	local env = self.look and self.unitID and Spring.UnitScript.GetScriptEnv(self.unitID)
	if env and env.Dress then
		Spring.UnitScript.CallAsUnit(self.unitID, env.Dress, GG.BuildingLooks.Whole(self.defName, self.look))
	end
end

-- methods
-- Worker methods
Building.AssignWorker = function (self, worker)
	if self.workerCount < self.maxWorkers then
		worker:Assign(self.oid)
		self.workers[worker.oid] = true
		self.workerCount = self.workerCount + 1
		self.idleWorkers[worker.oid] = true
		self:SendInfo()
		--Spring.Echo("Building " .. self.defName .. " now has " .. self.workerCount .. " workers")
	else
		Spring.Echo("Building " .. self.oid .. "tried to AssignWorker but has maximum (" .. self.maxWorkers .. ")")
	end
end
Building.UnassignWorker = function (self, workerOid)
	if self.workerCount > 0 then
		self.workers[workerOid] = nil
		self.workerCount = self.workerCount - 1
		--Spring.Echo("Building " .. self.oid .. " now has " .. self.workerCount .. " workers")
		-- TODO: call Worker:SetIdle() to remove from idle queue?
		self.idleWorkers[workerOid] = nil
		local worker = State.Get(workerOid)
		if worker then worker:LeaveStation() end
		self:SendInfo()
	else
		Spring.Echo("Building " .. self.oid .. " tried to UnassignWorker but already has 0")
	end
end

-- Does the labour pool give this building workers, and can the player set how soon?
Building.TakesWorkers = function(self)
	return self.finished and self.unitID and self.maxWorkers > 0 and self.type ~= "home" and true or false
end

-- Who the labour pool fills first (settlement.lua): 0 to MAX_PRIORITY, and 0 is no workers. It is that of the whole site
Building.Priority = function(self)
	local works = GG.Sites.WorksOf(self)
	return works and works.priority or 3
end
Building.SetPriority = function(self, priority)
	local works = GG.Sites.WorksOf(self)
	if not works then return end
	works.priority = math.max(0, math.min(math.floor(priority), self.MAX_PRIORITY))
	local anchor = works:Anchor()
	if anchor then anchor:SendInfo() end
end

-- How many more could be taken on here
Building.Vacancies = function(self)
	return self.off and 0 or math.max(self.maxWorkers - self.workerCount, 0)
end

-- How many folk with no errand there would be something for here, at this moment: at the work itself, or to send out. What a
-- site shares its folk out by, so only the kinds of building that have parts, or are parts, need to say
Building.Use = function(self)
	return self.maxWorkers
end

-- For the UI's buttons, public rules params: an anchor has the site's `priority`; and where a site has several places to
-- work, each of them has `switch`, 1 on and 0 off (-1: there is only the one)
local baseSendInfo = Object.SendInfo
Building.SendInfo = function(self)
	baseSendInfo(self)
	if self.unitID and self:TakesWorkers() then
		local works = GG.Sites.WorksOf(self)
		if works then
			local isAnchor = works.anchorOid == self.oid
			if isAnchor then Spring.SetUnitRulesParam(self.unitID, "priority", works.priority, { public = true }) end
			local switch = (isAnchor and #works:Workplaces() < 2) and -1 or self.off and 0 or 1
			Spring.SetUnitRulesParam(self.unitID, "switch", switch, { public = true })
		end
	end
end

Building.InfoLines = function(self)
	local oids = {}
	for oid in pairs(self.workers) do oids[#oids + 1] = oid end
	table.sort(oids)
	local lines = {}
	-- a site: how much of what it needs has arrived
	if not self.finished and self.costs then
		local required = table.unserialize(UnitDefNames[self.defName].customParams.costs)
		local names = {}
		for goods in pairs(required) do names[#names + 1] = goods end
		table.sort(names)
		for _, goods in ipairs(names) do
			local delivered = required[goods] - (self.costs[goods] or 0)
			lines[#lines + 1] = GG.Goods.Name(goods) .. " delivered " .. delivered .. "/" .. required[goods]
		end
	end
	local works = GG.Sites.WorksOf(self)
	if works and works.anchorOid == self.oid and #works:Workplaces() > 1 then
		lines[#lines + 1] = string.format("on the whole site %d/%d", works:Staff())
	end
	lines[#lines + 1] = "workers " .. self.workerCount .. "/" .. self.maxWorkers .. (self.off and ", switched off" or "")
	for _, oid in ipairs(oids) do
		local worker = State.Get(oid)
		if worker then lines[#lines + 1] = worker.name end
	end
	return lines
end

-- How far a site has got, as gfx_sites.lua knows it: "placed", "delivered" (some of its materials are
-- there) or "building". nil if it is not a site. Worked out from what is saved anyway.
Building.SiteStage = function(self)
	if self.finished or not (self.buildSite and self.marksSite and self.unitID) then return nil end
	if self.buildLeft < self.buildTime then return "building" end
	local required = self.costs and table.unserialize(UnitDefNames[self.defName].customParams.costs) or table.empty
	for goods, amount in pairs(required) do
		if (self.costs[goods] or 0) < amount then return "delivered" end
	end
	return "placed"
end

-- Until work begins there is nothing on a site but pegs, so folk walk over it. The ground is still taken: nothing else can be placed there.
-- (The engine keeps the two apart: a building whose solid-object bit is off stays on the blocking map, which is what the test for placing
-- looks at, and is passed over by the pathfinder and by collisions.) When the walls begin, whoever is where one will be is put beside it.
Building.SetSolid = function(self, solid)
	if not self.unitID or solid == not self._walkedOver then return end
	if not solid then
		self._walkedOver = true
		Spring.SetUnitBlocking(self.unitID, nil, false)
		return
	end
	self._walkedOver = nil
	Spring.SetUnitBlocking(self.unitID, false, true) -- off and on again, so that the pathfinder hears of it
	Spring.SetUnitBlocking(self.unitID, true, true)
	self:ClearWalls()
end

local OUT_STEP, OUT_MOST, OUT_WAYS = 8, 96, 16 -- elmos from where they are, and directions tried
Building.ClearWalls = function(self)
	local ud = UnitDefNames[self.defName]
	local x, _, z = Spring.GetUnitPosition(self.unitID)
	local hx, hz = ud.xsize * 4, ud.zsize * 4
	if Spring.GetUnitBuildFacing(self.unitID) % 2 == 1 then hx, hz = hz, hx end
	for _, unitID in ipairs(Spring.GetUnitsInRectangle(x - hx, z - hz, x + hx, z + hz)) do
		local worker = State.GetByUnit(unitID)
		if worker and worker.type == "worker" then
			local defID = Spring.GetUnitDefID(unitID)
			local ux, _, uz = Spring.GetUnitPosition(unitID)
			local function Fits(px, pz) return Spring.TestMoveOrder(defID, px, Spring.GetGroundHeight(px, pz), pz) end
			local dist = Fits(ux, uz) and OUT_MOST or 0 -- (on the floor, or where nothing is built)
			while dist < OUT_MOST do
				dist = dist + OUT_STEP
				for i = 0, OUT_WAYS - 1 do
					local angle = 2 * math.pi * i / OUT_WAYS
					local px, pz = ux + dist * math.sin(angle), uz + dist * math.cos(angle)
					if (math.abs(px - x) > hx or math.abs(pz - z) > hz) and Fits(px, pz) then
						Spring.SetUnitPosition(unitID, px, pz)
						dist = OUT_MOST
						break
					end
				end
			end
		end
	end
end

-- Tells gfx_sites.lua when that changes, or whatever it is if `again`. From the first delivery
-- until it is finished gfx_sites.lua draws the ground plate, as the engine would fade its own in with
-- the building: so the engine's is taken away meanwhile, or the plate's soft edges would be drawn
-- twice, and jump when ours goes.
Building.ShowSite = function(self, again)
	local stage = self:SiteStage()
	if stage == self._siteStage and not again then return end
	local was = self._siteStage
	self._siteStage = stage
	if again then self._walkedOver = nil end -- (a loaded game has made the unit again, and solid)
	self:SetSolid(stage ~= "placed" and stage ~= "delivered")
	if stage then
		if stage ~= "placed" then Spring.RemoveObjectDecal(self.unitID) end
		SendToUnsynced("SiteStage", self.unitID, stage)
	elseif was and self.unitID then -- finished
		Spring.AddObjectDecal(self.unitID)
		SendToUnsynced("SiteStage", self.unitID, "finished")
	end
end

-- How many folk the yard puts on this site at once: a number of its own, not the yard's.
--   1. self.maxBuilders, if set (an override on a class or object; tests use it)
--   2. the unitdef's customParams.maxBuilders
--   3. from the footprint: ceil(sqrt(area)) in 16-elmo squares, from 1 (a 1x1 field post) to
--      MAX_BUILDERS = 9 (a yard of ten less the porter). 1x1 gets 1, 1x3 2, 2x2 2, 3x3 3, a 5x3
--      bakehouse 4, a 6x3 cottage 5, an 8x9 windmill 9 (anything over 64 squares).
-- Footprint area is xsize * zsize / 4: the unitdef's xsize and zsize are in 8-elmo squares.
Building.MAX_BUILDERS = 9
Building.BuilderLimit = function(self)
	local limit = self.maxBuilders
	local ud = UnitDefNames[self.defName]
	if not limit and ud and ud.customParams then limit = tonumber(ud.customParams.maxBuilders) end
	if not limit then
		local area = ud and ud.xsize and ud.zsize and ud.xsize * ud.zsize / 4 or 1
		limit = math.ceil(math.sqrt(area))
	end
	return math.max(1, math.min(math.floor(limit), self.MAX_BUILDERS))
end

-- Building site construction methods
Building.BuildStep = function(self, amount)
	local env = Spring.UnitScript.GetScriptEnv(self.unitID)
	if env and env.AddUnitBuildProgress then
		Spring.UnitScript.CallAsUnit(self.unitID, env.AddUnitBuildProgress, (amount/self.buildTime)*100)
	end
	self.buildLeft = self.buildLeft - amount
	if self.buildLeft <= 0 then
		local yard = State.Get(self.yardOid)
		if yard then
			yard:RemoveSite(self.oid)
		end
		self.finished = true
		State.AddTicker(self.oid)
		self.yearBuilt = GG.Year and GG.Year() or nil
		self:ShowYear()
		self:OnBuilt()
		self:SendInfo() -- no longer a site
		local buildTask = State.Get(self.buildTaskOid)
		if buildTask then
			buildTask:Finish()
		end
	end
	self:ShowSite()
end
-- Called once, when construction is complete
Building.OnBuilt = function(self)
end
-- Tells the unit's script the year it was built, if it has a date stone (Scripts/DateStone.lua).
-- yearBuilt is nil for a building that was there from the start, and for all of them until there
-- is a calendar: whatever keeps one should set GG.Year to a function that returns the year.
Building.ShowYear = function(self)
	local env = self.finished and self.unitID and Spring.UnitScript.GetScriptEnv(self.unitID)
	if env and env.SetYear then
		Spring.UnitScript.CallAsUnit(self.unitID, env.SetYear, self.yearBuilt)
	end
end
-- A loaded game has made its unit again. (A class with its own OnLoad should call this too.)
Building.OnLoad = function(self)
	self:ShowYear()
	self.look = self.look or GG.BuildingLooks.Random(self.defName) -- (saved before there were any)
	self:Dress()
end
Building.SetYard = function (self, yardOid)
	self.yardOid = yardOid
end


-- YARD (subclass of Building)
-- One of its folk is the porter, as one of a cottage's is its housekeeper: he keeps the yard in
-- bricks and timber and does nothing else. If he built as well, everyone could be waiting at
-- a site for timber, with nobody left to go for it.
local Yard = State.NewClass("yard", Building)
-- attributes
Yard.maxWorkers = 10
-- porterOid: which of the workers is the porter. nil if there are fewer than two: he would build
Yard.Init = function(self)
	-- Priority queue of sites, a plain array of {item = siteOid, p = priority} that
	-- GG.pqueue works on. The best (lowest priority value) site is last.
	self.sites = {}
end

-- Its fence and shed are in folk's way, but it can't have a yardmap as other buildings do, so its walls are things of their own:
-- see LuaRules/Includes/walls.lua. The unit itself blocks nothing. They are there once work has begun on it, as another's walls are.
Yard.SetSolid = function(self, solid)
	if not solid then return Building.SetSolid(self, false) end
	self._walkedOver = nil
	if self.unitID then Spring.SetUnitBlocking(self.unitID, false, false) end
end
Yard.ShowSite = function(self, again)
	Building.ShowSite(self, again)
	if not self.unitID then return end
	local stage = self:SiteStage()
	if stage == "placed" or stage == "delivered" then
		Walls.Clear(self.unitID)
	elseif Walls.Raise(self.unitID, self.defName, self.facing) then
		Spring.SetUnitBlocking(self.unitID, false, false)
		self:ClearWalls() -- (whoever stands where one is now)
	end
end

local function PriorityFunction(dist, cost, priority)
	return dist * cost * (priority or 1)
end

-- Gives up to count of the yard's idle workers to the task
local function AllocateIdleWorkers(yard, task, count)
	for _ = 1, count do
		local workerOid = next(yard.idleWorkers)
		if workerOid and workerOid == yard.porterOid then workerOid = next(yard.idleWorkers, workerOid) end
		if not workerOid then break end -- no more idle workers
		if task:AllocateWorker(workerOid) == false then break end -- task is full
	end
end

-- method
Yard.AddSite = function(self, siteOid)
	local site = State.Get(siteOid)
	local costs = site.costs or table.empty
	local total = 0
	for _, amount in pairs(costs) do total = total + amount end
	local priority = PriorityFunction(Spring.GetUnitSeparation(self.unitID, site.unitID), total)
	Spring.Echo("Adding site " .. siteOid .. " to yard " .. self.oid .. " priority " .. priority)
	site.yardOid = self.oid
	site:SendInfo() -- what it needs, from the start
	pqueue.insert(self.sites, siteOid, priority)

	local costsTask = Task:Create({
		{cmd = "CMD_RETURN"}, -- first: loads are picked up at the yard, and an idle worker may be elsewhere
		{cmd = "CMD_DELIVER", targetOid = siteOid},
	}, site:BuilderLimit(), "costs")
	costsTask.yardOid = self.oid
	costsTask.siteOid = siteOid
	site.costsTaskOid = costsTask.oid
	AllocateIdleWorkers(self, costsTask, site:BuilderLimit())

	local buildTask = Task:Create({
		{cmd = "CMD_BUILD", targetOid = siteOid},
	}, site:BuilderLimit(), "build")
	buildTask.yardOid = self.oid
	buildTask.siteOid = siteOid
	site.buildTaskOid = buildTask.oid
end

Yard.TaskFinished = function(self, task)
	if task.name == "costs" then
		local site = State.Get(task.siteOid)
		local buildTask = site and State.Get(site.buildTaskOid)
		if buildTask then
			AllocateIdleWorkers(self, buildTask, task.limit)
		end
	elseif task.name == "build" then
		Spring.Echo("Build task completed")
	end
end

-- Keeps a porter as long as there are two or more to choose from. A new one is someone with
-- nothing to do, so with everyone busy it waits until somebody is done.
Yard.AppointPorter = function(self)
	local before = self.porterOid
	if self.porterOid and not self.workers[self.porterOid] then self.porterOid = nil end -- he died, or left
	if self.workerCount < 2 then
		self.porterOid = nil
	elseif not self.porterOid then
		for oid in pairs(self.idleWorkers) do
			if not self.porterOid or oid < self.porterOid then self.porterOid = oid end
		end
	end
	if self.porterOid ~= before then self:SendInfo() end
end

-- From the unitdef, not saved: so that a change to it reaches old games
local keeps = {} -- keeps[defName] = {goods = amount}
local function Keeps(defName)
	if not keeps[defName] then
		keeps[defName] = table.unserialize(UnitDefNames[defName].customParams.keeps or "{}")
	end
	return keeps[defName]
end

-- How much of a goods the yard wants to have: what its unitdef says it keeps (customParams.keeps),
-- and whatever its sites are still to be brought, so that a big one is not short
Yard.Wanted = function(self, goods)
	local wanted = Keeps(self.defName)[goods] or 0
	for _, entry in ipairs(self.sites) do
		local site = State.Get(entry.item)
		wanted = wanted + (site and site.needs and site.needs[goods] or 0)
	end
	return math.min(wanted, self:Capacity(goods))
end

-- Goods the yard is short of that can be had, shortest first: { { goods, share, source }, ... }
local function Shortages(yard)
	local list = {}
	for _, goods in ipairs(GG.Goods.List()) do
		local wanted = yard:Wanted(goods)
		local share = wanted > 0 and (yard:Stock(goods) + yard:Incoming(goods)) / wanted or 1
		if share < 1 then
			local source = GG.FindSource(yard, goods)
			if source then list[#list + 1] = { goods = goods, share = share, source = source } end
		end
	end
	table.sort(list, function(a, b)
		if a.share ~= b.share then return a.share < b.share end
		return a.goods < b.goods
	end)
	return list
end

-- Temporary porters: while the porter is out, a yard badly short of something (below HELP_BELOW of
-- what it wants) borrows a worker who has nothing to do, for one errand; they go home after (their
-- task is the usual one-off haul, so taskOid is set and the labour pool's Donor leaves them be).
-- At most one errand a goods, and HELPERS at once. Who, in order: the yard's own idle folk when no
-- site is waiting for hands; idle folk of a building
-- that matters less than the yard (a lower priority: the others are at work, idle is how a producer
-- or a field works). Never the porter, nor anyone with a task, nor the jobless, nor a housekeeper (a
-- kind of porter, who fetches the food of the home and nothing else).
local HELP_BELOW = 0.5
local HELPERS = 2

local function HelperRank(yard, worker)
	if worker.oid == yard.porterOid or worker.taskOid or not worker.idle or not worker.unitID then return nil end
	local place = State.Get(worker.workplaceOid)
	if not place or not place.finished or not place.idleWorkers[worker.oid] or place.porterOid == worker.oid then return nil end
	if place == yard then return #yard.sites == 0 and 1 or nil end
	if GG.Stations and GG.Stations.Busy(worker) then return nil end -- (pushing a windmill round)
	if place.type == "home" then return nil end -- housekeepers are a kind of porter: of the home's food only
	if place:Priority() < yard:Priority() then return 3 end
	return nil
end

-- The best idle worker to borrow, or nil
Yard.FindHelper = function(self)
	local best, bestKey
	State.ForEach(function(o)
		if o.type == "worker" then
			local rank = HelperRank(self, o)
			if rank then
				local x, _, z = Spring.GetUnitPosition(o.unitID)
				local dx, dz = x - self.xyz[1], z - self.xyz[3]
				local key = { rank, dx * dx + dz * dz, o.oid }
				if not bestKey or key[1] < bestKey[1] or (key[1] == bestKey[1] and (key[2] < bestKey[2]
					or (key[2] == bestKey[2] and key[3] < bestKey[3]))) then
					best, bestKey = o, key
				end
			end
		end
	end)
	return best
end

-- The borrowed errands in hand: { [goods] = true }, and how many
local function HelperErrands(yard)
	local goods, n = {}, 0
	State.ForEach(function(o)
		if o.type == "task" and o.helpsYardOid == yard.oid and not o.finished then
			goods[o.helpsGoods] = true
			n = n + 1
		end
	end)
	return goods, n
end

-- The yard's hand cart: is it there? (Scripts/Builders_Yard.lua asks, to show it.) Whoever had it may have died, or
-- have given it back: so it is they who say whether they have it, and the yard only knows whom to ask.
Yard.CartIn = function(self)
	if not CartLoads(self.defName) then return false end
	local worker = State.Get(self.cartWithOid)
	return not (worker and worker.cart and worker.cartOid == self.oid)
end
-- For an errand as its porter. If it is out (someone who was the porter until just now has it), he goes without
Yard.LendCart = function(self, worker)
	if worker.cart or not self:CartIn() then return end
	self.cartWithOid = worker.oid
	worker.cart, worker.cartOid = true, self.oid
	worker:ShowLoad()
end

-- Sends the porter for whatever the yard is shortest of, of what there is to be had. (A yard with
-- one worker sends him, when he has nothing to build.) With the porter busy and a goods well short,
-- an idle worker from elsewhere is borrowed for one trip (see above).
Yard.Supply = function(self)
	if not GG.FindSource then return end
	local porterOid = self.porterOid or (self.workerCount == 1 and #self.sites == 0 and next(self.idleWorkers)) or nil
	local short = Shortages(self)
	if #short == 0 then return end
	if porterOid and self.idleWorkers[porterOid] then
		GG.StartHaul(self, porterOid, self.oid, short[1].source.oid, short[1].goods)
		self:LendCart(State.Get(porterOid))
		return
	end
	local busyGoods, n = HelperErrands(self)
	if n >= HELPERS then return end
	for _, entry in ipairs(short) do
		if entry.share < HELP_BELOW and not busyGoods[entry.goods] then
			local helper = self:FindHelper()
			if not helper then return end
			local task = GG.StartHaul(self, helper.oid, self.oid, entry.source.oid, entry.goods)
			task.helpsYardOid, task.helpsGoods = self.oid, entry.goods
			return
		end
	end
end

Yard.InfoLines = function(self)
	local lines = Building.InfoLines(self)
	local porter = self.porterOid and State.Get(self.porterOid)
	for i, line in ipairs(lines) do
		if porter and line == porter.name then
			lines[i] = line .. " - porter"
			break
		end
	end
	return lines
end

-- Sites placed while everyone was busy wait here for a worker to become free. Checked on
-- every tick rather than when a worker goes idle, so it also covers new workers, a worker
-- replaced, and a loaded game. Best priority first (the end of the array).
Yard.Tick = function(self)
	self:AppointPorter()
	self:Supply()
	for i = #self.sites, 1, -1 do
		if not next(self.idleWorkers) then return end
		local site = State.Get(self.sites[i].item)
		local task = site and State.Get(site.readyToBuild and site.buildTaskOid or site.costsTaskOid)
		if task and task.allocated < task.limit then
			AllocateIdleWorkers(self, task, task.limit - task.allocated)
		end
	end
end

Yard.CurrentSite = function(self)
	local siteOid, p = pqueue.peek(self.sites)
	return State.Get(siteOid), p
end

-- Takes the given site out of the queue (not necessarily the current one)
Yard.RemoveSite = function(self, siteOid)
	for i = #self.sites, 1, -1 do
		if self.sites[i].item == siteOid then
			table.remove(self.sites, i)
			Spring.Echo("Site is finished, remove it", siteOid)
			return true
		end
	end
	return false
end


-- FIELD (Subclass of Building)
local Field = State.NewClass("field", Building)

-- attributes
--Field.rotation = {"wheat", "turnip", "barley", "clover"}
Field.marksSite = false
Field.cropName = "wheat" -- a key of CROPS
Field.yieldMult = 1 -- for +/- effects like manure, disease etc
Field.yield = 0 -- each 'square' produces 1 so a 16x16 produces 256 if all is sown and harvested
Field.state = 0 -- 0 fallow, 1 sowing, 2 growing, 3 harvesting, 4 spoiling
Field.growth = 0
Field.maxWorkers = 5

Field.Offers = function(self, goods)
	return self.finished and CROPS[self.cropName].resource == goods
end

-- The crop cycle, one step per tick (10 frames), on timers: no seasons yet.
--   1 sowing:     each idle worker at the field sows `sowingRate` squares per tick, up to
--                 the field's size. (yield counts what is standing in the field.)
--   2 growing:    `growthRate` percent per tick. No workers needed.
--   3 harvesting: each idle worker cuts `harvestRate` per tick into the field's store,
--                 which is where the crop is offered from. A full store pauses the harvest.
--                 When it is all cut, the field is sown again.
-- (4, spoiling, is not used yet.)
Field.Tick = function (self)
	local crop = CROPS[self.cropName]
	local squares = self:Capacity(crop.resource) -- one per square
	local workers = 0
	for _ in pairs(self.idleWorkers) do workers = workers + 1 end
	if self.state == 0 then
		self.state = 1
	end
	if self.state == 1 then
		self.yield = math.min(self.yield + workers * crop.sowingRate, squares)
		if self.yield >= squares then
			self.state = 2
			self.growth = 0
		end
	elseif self.state == 2 then
		self.growth = self.growth + crop.growthRate
		if self.growth >= 100 then
			self.state = 3
		end
	elseif self.state == 3 then
		local cut = math.min(workers * crop.harvestRate, self.yield, self:Free(crop.resource))
		if cut > 0 then
			self.yield = self.yield - cut
			self:ReceiveResource(crop.resource, cut * self.yieldMult)
		end
		if self.yield <= 0 then
			self.yield = 0
			self.state = 1
		end
	end
	-- a nearly full store sends its excess to a warehouse, if there is one (production.lua)
	if GG.HaulExcess then
		GG.HaulExcess(self, crop.resource, math.max(math.floor(squares / 4), 1))
	end
end


-- Make available globally
GG.AllocateIdleWorkers = AllocateIdleWorkers
GG.Task = Task
GG.ObjectFactory = State.classes -- [typeName] = class, e.g. GG.ObjectFactory["yard"]:Begin(...)


function gadget:Initialize()
	-- A fresh game state. (api_state has already made one; this keeps a gadget reload
	-- from leaving objects behind that this gadget's classes no longer match.)
	State.Reset()
	Walls.RemoveStrays()
end

local function TickObject(object)
	object:Tick()
end

function gadget:GameFrame(n)
	if n % 10 == 0 then
		State.ForEachTicker(TickObject)
	end
end

-- The engine reuses unit IDs, so a dead unit must stop owning its ID.
function gadget:UnitDestroyed(unitID)
	Walls.Clear(unitID)
	local object = State.GetByUnit(unitID)
	if object then
		local costsTaskOid, buildTaskOid = object.costsTaskOid, object.buildTaskOid
		local task, workplace
		if object.type == "worker" then
			-- don't leave a dead worker in its workplace's lists
			workplace = State.Get(object.workplaceOid)
			if workplace then
				workplace:UnassignWorker(object.oid)
				Spring.Echo(string.format("[industry] %s of %s %d is dead or gone; it has %d of %d now", tostring(object.name), workplace.defName, workplace.oid,
					workplace.workerCount, workplace.maxWorkers))
			end
			local home = State.Get(object.homeOid)
			if home and home.residents then
				home.residents[object.oid] = nil
				home:SendInfo()
			end
			task = State.Get(object.taskOid)
		end
		local yard = State.Get(object.yardOid)
		if yard then
			yard:RemoveSite(object.oid)
		end
		if GG.Stations then GG.Stations.Clear(object) end
		object:OnDestroyed()
		GG.Sites.Left(object)
		State.Remove(object.oid)
		-- A worker that dies mid-task leaves a gap: free its place and give it to an idle worker
		if task then
			task:ReleaseWorker(object.oid)
			local yard = State.Get(task.yardOid)
			if task.once then
				task:Finish() -- a one-off job dies with its worker; the owner will start another
			elseif yard and not task.finished then
				AllocateIdleWorkers(yard, task, 1)
			end
		end
		-- A site that dies mid-construction leaves tasks pointing at nothing. Finish them
		-- (after the site is gone, so the yard does not start a build task for it) to
		-- release their workers.
		for _, taskOid in ipairs({costsTaskOid or false, buildTaskOid or false}) do
			local task = State.Get(taskOid)
			if task then
				task:Finish()
			end
		end
	end
end


else -- UNSYNCED

local function HandleSetUnitResourceEvent(cmd, unitID, resource, amount)
	--Spring.Echo("UNSYNCED", unitID, resource, amount)
	if Script.LuaUI("SetUnitResourceUIEvent") then
		Script.LuaUI.SetUnitResourceUIEvent(unitID, resource, amount)
	end
end

local function HandleSetUnitInfoEvent(cmd, unitID, text)
	if Script.LuaUI("SetUnitInfoUIEvent") then
		Script.LuaUI.SetUnitInfoUIEvent(unitID, text)
	end
end

function gadget:Initialize()
	gadgetHandler:AddSyncAction("SetUnitResourceEvent", HandleSetUnitResourceEvent)
	gadgetHandler:AddSyncAction("SetUnitInfoEvent", HandleSetUnitInfoEvent)
end

end
