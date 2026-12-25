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

-- Arriving is measured from the edge of the target's footprint, not from its centre:
-- the centre of a building is inside it, where nothing can walk, so a worker sent there
-- stops at the wall and never counts as arrived.
local function HalfSize(unitID)
	local ud = UnitDefs[Spring.GetUnitDefID(unitID)]
	return ud and math.max(ud.xsize or 0, ud.zsize or 0) * 4 or 0 -- xsize is in 8-elmo squares
end

-- rec = {x, z, half}: the target's centre and half-width
local function AtTarget(x, z, rec)
	local dx = math.max(math.abs(x - rec.x) - rec.half, 0)
	local dz = math.max(math.abs(z - rec.z) - rec.half, 0)
	return dx * dx + dz * dz < MIN_DIST2
end

local function GoTo(unitID, rec)
	SetUnitMoveGoal(unitID, rec.x, 0, rec.z, rec.half + STOP_DIST)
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
local function ChooseGoods(target, base, capacity)
	for _, goods in ipairs(GG.Goods.List()) do
		local need = target.needs[goods] or 0
		if need > 0 then
			local amount = math.min(capacity, need)
			if base:Stock(goods) >= amount then
				return goods, amount
			end
		end
	end
	return nil
end


-- Callins

function gadget:AllowCommand(unitID, unitDefID, teamID, cmdID, cmdParams, cmdOptions)
	if cmdID == CMD_DELIVER then
		--Spring.Echo("CMD_DELIVER issued to", unitID, deliverys[unitID])
		local ud = UnitDefs[unitDefID]
		local cp = ud.customParams
		if cp and cp.capacity and not deliverys[unitID] then
			local targetID = cmdParams[1]
			local target = GG.GetObjectFromID(targetID)
			local worker = GG.GetObjectFromID(unitID)
			--if not worker.idle then return false end
			if not target or not IsAlive(worker.workplaceOid) then
				return false -- nothing to deliver to, or nowhere to collect from
			end
			local capacity = tonumber(cp.capacity) -- units always carry a full load, or what is left to deliver
			local base = GG.State.Get(worker.workplaceOid)
			-- Check everything before recording anything: a rejected order must leave no
			-- trace (a stale deliverys[unitID] would block every later delivery).
			local resource, amount
			if target.needs then
				-- a site: bring whichever of its missing materials the base can supply
				resource, amount = ChooseGoods(target, base, capacity)
				if not resource then
					return false -- all allocated already, or nothing to pick up (the task retries)
				end
			else
				-- a store: carries what it is told to, as cmdParams[3], an index into
				-- GG.Goods.List(). (Bricks if not told: how the first tests did it.)
				resource = GG.Goods.List()[cmdParams[3] or 0] or "bricks"
				amount = math.min(capacity, base:Stock(resource))
				if amount <= 0 or not target:CanReceive(resource, amount) then
					return false -- nothing to pick up, or the target has no room
				end
			end
			if not worker:CanReceive(resource, amount) then
				return false -- already carrying, or cannot carry that much
			end
			local x,y,z = GetUnitPosition(targetID)
			local delivery = {}
			delivery.targetOid = target.oid
			delivery.baseOid = worker.workplaceOid --GG.Workers.GetWorkerBase(unitID)
			delivery.x = x
			delivery.z = z
			delivery.half = HalfSize(targetID)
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
			base:TransferResource(worker.oid, delivery.resource, delivery.amount)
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
		local base = GG.State.UnitOf(worker.workplaceOid) --GG.Workers.GetWorkerBase(unitID)
		if not base then
			return false -- nowhere to go home to
		end
		local x,y,z = GetUnitPosition(base)
		local params = {}
		params.targetOid = worker.workplaceOid
		params.x = x
		params.z = z
		params.half = HalfSize(base)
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
		local x,y,z = GetUnitPosition(targetID)
		local buildsite = {}
		buildsite.targetOid = target.oid
		buildsite.x = x
		buildsite.z = z
		buildsite.half = HalfSize(targetID)
		buildsites[unitID] = buildsite
		worker.idle = false
		return true
	elseif UnitDefs[unitDefID].name == "log_buildersyard" then
		if cmdID < 0 then
			local ud = UnitDefs[-cmdID]
			local cp = ud.customParams
			local yard = GG.GetObjectFromID(unitID)
			local site = GG.ObjectFactory[cp.object]:Begin(-cmdID,unpack(cmdParams))
			site:SetYard(yard.oid)
			yard:AddSite(site.oid)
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
	if not cp or not cp.capacity then
		-- Don't take any action, the unit shouldn't be able to seliver 
		--(we consider that they didn't get a delivery command)
		return false
	end
	if cmdID == CMD_DELIVER then
		local delivery = deliverys[unitID]
		-- unit already on a delivery? => (should always be true if this point is reached)
		--if delivery then 
		--Spring.Echo("CommandFallback found a CMD_DELIVERY")
		local x, y, z = GetUnitPosition(unitID)
		-- target still exists? =>
		if IsAlive(delivery.targetOid) then
			-- unit arrived at target?=>
						if AtTarget(x, z, delivery) then -- arrived, transfer resource
				--Spring.Echo("I arrived! Better transfer resources", delivery.resource, delivery.amount)
				--GG.Resources.TransferUnitResource(unitID, delivery.target, delivery.resource, delivery.amount)
				local worker = GG.GetObjectFromID(unitID)
				delivery.reserved = nil -- arrived: the reservation is used up
				worker:TransferResource(delivery.targetOid, delivery.resource, delivery.amount)
				--GoHome(unitID)
				if worker.taskOid then
					worker:TaskNextCmd()
				end
				return true, true
			else -- not there yet, move closer
				GoTo(unitID, delivery)
				return true, false -- used, not finished
			end
		else -- target no longer exists, rtb with cargo
			GoHome(unitID)
			return true, true
		end
	elseif cmdID == CMD_RETURN then
		if returning[unitID] then -- returning home
			local delivery = returning[unitID] -- TODO rename
			local x, y, z = GetUnitPosition(unitID)
			if IsAlive(delivery.targetOid) then
				-- unit arrived at target?=>
				if AtTarget(x, z, delivery) then -- arrived home, delivery complete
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
						if AtTarget(x, z, delivery) then -- arrived, now build
				local site = GG.State.Get(delivery.targetOid)
				if site and site.readyToBuild then
					if site.buildLeft > 0 then
						site:BuildStep(1)
						return true, false -- used, not yet finished check again
					end
				end
				buildsites[unitID] = nil
				GoHome(unitID)
				return true, true -- built (or nothing to build): handled, finished
			else -- not there yet, move closer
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
	deliverys[unitID] = nil
	returning[unitID] = nil
	buildsites[unitID] = nil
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
