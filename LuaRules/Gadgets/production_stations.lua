function gadget:GetInfo()
	return {
		name = "Stations",
		desc = "Places in a building where those who work there are seen at work",
		author = "FLOZi",
		date = "29 December 2026",
		license = "GNU GPL v2",
		layer = 0, -- after production.lua
		enabled = true
	}
end

if not (gadgetHandler:IsSyncedCode()) then
	return false
end

--------------------------------------------------------------------------------
-- customParams.stations of a producer: a list of { at = piece, pose = name }
--   at    a piece of the building's model where one of its workers stands. The way the piece is turned
--         is the way they face, if the unitdef has holdSteady = true (it should; and releaseHeld = true, or
--         the engine kills them with the building)
--   pose  an entry in LuaRules/Configs/carried.lua: how they move there, and with what in hand
--
-- They are the building's own idle workers (idle: with no errand, so at work), attached to it with
-- Spring.UnitAttach, and they go with the piece if that moves. The stations are filled from the first in the
-- list. No more of them can work than there are stations (Producer.Hands), and the first to be sent on an errand is
-- whoever has none. Otherwise it is only for show: whoever is still on the way here counts as at work. As soon as they have anything else to do they step out to where they
-- came from, on foot again.
--
-- worker._station = { oid = building's, index, x, z (where they were standing) }. Not saved: a save has them at x, z,
-- and the next tick after a load puts them back.
--------------------------------------------------------------------------------

local State = GG.State
local Worker = State.classes.worker

local NEAR = 30 -- elmos from the building's edge: they are here
local CALL_FRAMES = 150 -- how often someone who is not here is sent for

local stationsOf = {} -- [defName] = list, or false
local function StationsOf(building)
	local defName = building.defName
	if stationsOf[defName] == nil then
		local text = UnitDefNames[defName].customParams.stations
		stationsOf[defName] = text and table.unserialize(text) or false
	end
	return stationsOf[defName]
end

-- Back on their own feet. Does nothing for anyone who is not at a station
Worker.LeaveStation = function(self)
	local station = self._station
	if not station then return end
	self._station = nil
	local unitID = self.unitID
	if not unitID or not Spring.ValidUnitID(unitID) or Spring.GetUnitIsDead(unitID) then return end
	Spring.UnitDetach(unitID)
	-- the engine leaves them where they were: inside the building
	local x, z = GG.Folk.ClearSpot(station.x, station.z)
	Spring.SetUnitPosition(unitID, x, z)
	self:Use(nil)
end

local function Near(building, x, z)
	local bx, bz, half = GG.Deliver.Place(building.unitID)
	return math.max(math.abs(x - bx), math.abs(z - bz)) <= half + NEAR
end

local function TakeStation(worker, building, index, station)
	local held = worker._station
	if not held then
		local x, _, z = Spring.GetUnitPosition(worker.unitID)
		if not Near(building, x, z) then
			-- just taken on, and still somewhere else in the town
			local frame = Spring.GetGameFrame()
			if frame >= (worker._called or 0) then
				worker._called = frame + CALL_FRAMES
				local bx, bz, half = GG.Deliver.Place(building.unitID)
				Spring.SetUnitMoveGoal(worker.unitID, bx, 0, bz, half + 5)
			end
			return false
		end
		Spring.GiveOrderToUnit(worker.unitID, CMD.STOP, {}, 0) -- or they would walk on when they step out
		held = { oid = building.oid, x = x, z = z }
		worker._station = held
	end
	if held.index ~= index then
		held.index = index
		Spring.UnitAttach(building.unitID, worker.unitID, Spring.GetUnitPieceMap(building.unitID)[station.at])
	end
	return true
end

-- Every tick of a building with stations. working: something is being made
local function Update(building, working)
	local stations = StationsOf(building)
	if not stations then return end
	local idle = {}
	for oid in pairs(building.idleWorkers) do
		local worker = State.Get(oid)
		if worker and worker.unitID then idle[#idle + 1] = worker end
	end
	-- those who are at one already come first, so that nobody is turned out of it, and in the same order
	table.sort(idle, function(a, b)
		local i, j = a._station and a._station.index or math.huge, b._station and b._station.index or math.huge
		if i ~= j then return i < j end
		return a.oid < b.oid
	end)
	local filled = 0
	for _, worker in ipairs(idle) do
		local station = stations[filled + 1]
		if not station then break end
		-- (nobody goes to a station when there is nothing to do there, but they wait at it)
		if (working or worker._station) and TakeStation(worker, building, filled + 1, station) then
			filled = filled + 1
			worker:Use(station.pose, working)
		end
	end
end

-- Everyone out, because it is going to be removed. (If it goes any other way, the engine lets them out: releaseHeld.
-- They are sent out again then, and this time to somewhere sensible.)
local function Clear(building)
	for oid in pairs(building.workers or {}) do
		local worker = State.Get(oid)
		if worker then worker:LeaveStation() end
	end
end

GG.Stations = { Of = StationsOf, Update = Update, Clear = Clear }
