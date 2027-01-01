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
-- whoever has none. Whoever is still on the way here is not at work yet (AtWork, below). As soon as they have anything else to do they step out to where they
-- came from, on foot again.
--
-- worker._station = { oid = building's, index, x, z (where they were standing) }. Not saved: a save has them at x, z,
-- and the next tick after a load puts them back.
--
-- The building's script may have  Manned(count, working)  which is called every tick, with how many stations have someone at them,
-- so that what nobody has hold of keeps still (Brick_Press.lua).
--
-- ON CALL: a station with  called = true  is only wanted now and then (the windmill's: someone to push its tail
-- round). It is on open ground, and is not a place at the work itself: it doesn't count for Producer.Hands, and
-- whoever is at it, or on their way to it from the building, counts as at work like anyone else who is not out. The building's script has the say. It has
--   OnCall(at)      called every tick, and whenever that changes. at: the piece where someone now is, or nil.
--                   Returns the piece where someone is wanted, or nil, and how far the job has got (a number)
--   Resume(howFar)  after a load, if someone was at it when the game was saved
-- One of the idle workers is sent there on foot (never anyone who is out on an errand), and is attached when they
-- are beside it. They are the last to be sent on an errand while they are on their way, and are not sent on one
-- at all while they are at it. When it is done they are let go just where they are, and walk back to the building.
--
-- worker._station is as above, but with onCall = piece, and x, z where they are now, as they move
-- building._sent = { oid = worker's, at = piece, frame = when last sent, from = how far off they
-- were then, tries = how often they have got no nearer }: who is on their way
-- building.howFar: what OnCall last said, if someone is at it. This one is saved
--------------------------------------------------------------------------------

local State = GG.State
local Worker = State.classes.worker

local NEAR = 30 -- elmos from the building's edge: they are here
local CALL_FRAMES = 150 -- how often someone who is not here is sent for
-- On call:
local BESIDE = 12 -- elmos from the place: they are there
local NEARLY = 24 -- that will do as well, if they have got no nearer since they were last sent
local NEARER = 16 -- than this
local GIVE_UP, REST_FRAMES = 6, 900 -- sent again this often and got no nearer: let it be for so long

local stationsOf, onCallOf = {}, {} -- [defName] = list, or false
local function StationsOf(building)
	local defName = building.defName
	if stationsOf[defName] == nil then
		local text = UnitDefNames[defName].customParams.stations
		local always, onCall = {}, {}
		for _, station in ipairs(text and table.unserialize(text) or always) do
			local list = station.called and onCall or always
			list[#list + 1] = station
		end
		stationsOf[defName] = #always > 0 and always
		onCallOf[defName] = #onCall > 0 and onCall
	end
	return stationsOf[defName], onCallOf[defName]
end

-- Tells the building's script who is at its station on call (nil: nobody), and asks where it wants someone
local function Ask(building, at)
	building.howFar = nil
	local unitID = building.unitID
	if not unitID or not Spring.ValidUnitID(unitID) or Spring.GetUnitIsDead(unitID) then return nil end
	local env = Spring.UnitScript.GetScriptEnv(unitID)
	if not (env and env.OnCall) then return nil end
	local wanted, howFar = Spring.UnitScript.CallAsUnit(unitID, env.OnCall, at)
	if at then building.howFar = howFar end
	return wanted
end

-- Where they will be when they step out: x, z. From one on call that is where they are
Worker.StepsOutAt = function(self)
	local station, unitID = self._station, self.unitID
	-- (if the building has just been lost, the engine has let go of them already, and may have put them anywhere)
	if station.onCall and unitID and Spring.ValidUnitID(unitID) and Spring.GetUnitTransporter(unitID) then
		local x, _, z = Spring.GetUnitPosition(unitID)
		station.x, station.z = x, z
	end
	return station.x, station.z
end

-- Back on their own feet. Does nothing for anyone who is not at a station
Worker.LeaveStation = function(self)
	local station = self._station
	if not station then return end
	local x, z = self:StepsOutAt()
	self._station = nil
	local building = station.onCall and State.Get(station.oid)
	if building then Ask(building, nil) end -- it stops at once
	local unitID = self.unitID
	if not unitID or not Spring.ValidUnitID(unitID) or Spring.GetUnitIsDead(unitID) then return end
	Spring.UnitDetach(unitID)
	-- the engine leaves them where they were: inside the building
	x, z = GG.Folk.ClearSpot(x, z, station.onCall and unitID)
	Spring.SetUnitPosition(unitID, x, z)
	self:Use(nil)
end

local function Near(building, x, z)
	local bx, bz, half = GG.Deliver.Place(building.unitID)
	return math.max(math.abs(x - bx), math.abs(z - bz)) <= half + NEAR
end

-- AT WORK
-- Is this one, who has no errand, at the building? If not they are sent for (just taken on, and still somewhere else
-- in the town, or at home when the game starts). One who gets no nearer, however often they are sent, is let off and
-- counts as there: better that than a building that stops for good because its door is hard to get to.
-- Runtime only: coming[oid] = { oid = building's, frame = when last sent, from = how far off they were then, tries, letBe }
local coming = {}
local function AtWork(worker, building)
	if worker._station then
		coming[worker.oid] = nil
		return true
	end
	local x, _, z = Spring.GetUnitPosition(worker.unitID)
	if Near(building, x, z) then
		coming[worker.oid] = nil
		return true
	end
	if building._sent and building._sent.oid == worker.oid then return coming[worker.oid] == nil end -- on the way to a station on call: at work, if they had got here
	local on = coming[worker.oid]
	if not on or on.oid ~= building.oid then
		on = { oid = building.oid, tries = 0, frame = -CALL_FRAMES, from = math.huge }
		coming[worker.oid] = on
	end
	if on.letBe then return true end
	local frame = Spring.GetGameFrame()
	if frame - on.frame >= CALL_FRAMES then
		local bx, bz, half = GG.Deliver.Place(building.unitID)
		local far = math.sqrt((x - bx) ^ 2 + (z - bz) ^ 2)
		on.tries = far > on.from - NEARER and on.tries + 1 or 0
		on.frame, on.from = frame, far
		if on.tries > GIVE_UP then
			on.letBe = true
			Spring.Echo(string.format("[industry] %s can't get to %s %d, and is %d elmos off: counted as at work all the same",
				tostring(worker.name), building.defName, building.oid, math.floor(far)))
			return true
		end
		Spring.SetUnitMoveGoal(worker.unitID, bx, 0, bz, half + 5)
	end
	return false
end

-- The piece of the building's model where a station is. nil if it has none of that name: a building in an engine save keeps as
-- many pieces as its model had when it was made, so one that has been given more since lacks the last of them
local function PieceOf(building, station)
	return Spring.GetUnitPieceMap(building.unitID)[station.at]
end

local function TakeStation(worker, building, index, station)
	local held = worker._station
	local piece = PieceOf(building, station)
	if not piece then return false end -- (they work all the same, outside)
	if not held then
		local x, _, z = Spring.GetUnitPosition(worker.unitID)
		if not Near(building, x, z) then return false end -- (on the way: AtWork sends for them)
		Spring.GiveOrderToUnit(worker.unitID, CMD.STOP, {}, 0) -- or they would walk on when they step out
		held = { oid = building.oid, x = x, z = z }
		worker._station = held
	end
	if held.index ~= index then
		held.index = index
		Spring.UnitAttach(building.unitID, worker.unitID, piece)
	end
	return true
end

local function Idle(building)
	local idle = {}
	for oid in pairs(building.idleWorkers) do
		local worker = State.Get(oid)
		if worker and worker.unitID then idle[#idle + 1] = worker end
	end
	return idle
end

-- How many of those who have no errand are at the building. The rest are sent for
local function CountAtWork(building)
	local n = 0
	for _, worker in ipairs(Idle(building)) do
		if AtWork(worker, building) then n = n + 1 end
	end
	return n
end

-- The stations that are always there. working: something is being made
local function Fill(building, stations, working)
	local idle = Idle(building)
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
	local env = Spring.UnitScript.GetScriptEnv(building.unitID)
	if env and env.Manned then Spring.UnitScript.CallAsUnit(building.unitID, env.Manned, filled, working) end
end

-- ON CALL

local function GoBack(worker, building)
	local x, z, half = GG.Deliver.Place(building.unitID)
	Spring.SetUnitMoveGoal(worker.unitID, x, 0, z, half + 5)
end

-- The one who was sent, if they are still free to go; or else whoever is nearest is sent now
local function Sent(building, at, x, z)
	local sent = building._sent
	if sent and sent.at == at and building.idleWorkers[sent.oid] then return State.Get(sent.oid) end
	building._sent = nil
	local best, bestD
	for _, worker in ipairs(Idle(building)) do
		if not worker._station then
			local wx, _, wz = Spring.GetUnitPosition(worker.unitID)
			local d = (wx - x) ^ 2 + (wz - z) ^ 2
			if not best or d < bestD or (d == bestD and worker.oid < best.oid) then best, bestD = worker, d end
		end
	end
	if best then building._sent = { oid = best.oid, at = at, tries = 0, frame = -CALL_FRAMES, from = math.huge } end
	return best
end

-- Gets someone to the place that is wanted, and attaches them once they are beside it
local function Call(building, station)
	local frame = Spring.GetGameFrame()
	if frame < (building._letBe or 0) then return end
	local piece = PieceOf(building, station)
	if not piece then return end
	local x, _, z = Spring.GetUnitPiecePosDir(building.unitID, piece)
	local worker = Sent(building, station.at, x, z)
	if not worker then return end
	local sent, unitID = building._sent, worker.unitID
	local wx, _, wz = Spring.GetUnitPosition(unitID)
	local far = math.sqrt((wx - x) ^ 2 + (wz - z) ^ 2)
	if far <= (sent.tries > 0 and NEARLY or BESIDE) then
		building._sent = nil
		Spring.GiveOrderToUnit(unitID, CMD.STOP, {}, 0)
		worker._station = { oid = building.oid, index = 1, onCall = station.at, x = x, z = z }
		Spring.UnitAttach(building.unitID, unitID, piece)
		worker:Use(station.pose, true)
		Ask(building, station.at)
	elseif frame - sent.frame >= CALL_FRAMES then
		sent.tries = far > sent.from - NEARER and sent.tries + 1 or 0
		if sent.tries > GIVE_UP then
			building._sent, building._letBe = nil, frame + REST_FRAMES
			GoBack(worker, building)
			return
		end
		sent.frame, sent.from = frame, far
		Spring.SetUnitMoveGoal(unitID, x, 0, z, 4)
	end
end

local function Answer(building, stations)
	local there
	for _, worker in ipairs(Idle(building)) do
		if worker._station and worker._station.onCall then there = worker end
	end
	local wanted = Ask(building, there and there._station.onCall)
	if there then
		if wanted == there._station.onCall then
			there:StepsOutAt() -- (to know it, should the building be lost)
			return
		end
		there:LeaveStation()
		if not wanted then GoBack(there, building) end
	end
	local sent = building._sent
	if sent and sent.at ~= wanted then
		building._sent = nil
		if not wanted and building.idleWorkers[sent.oid] then GoBack(State.Get(sent.oid), building) end
	end
	for _, station in ipairs(stations) do
		if station.at == wanted then Call(building, station) end
	end
end

-- Not to be sent on an errand now: they are at a station on call
local function Busy(worker)
	return worker._station ~= nil and worker._station.onCall ~= nil
end

-- Every tick of a producer. working: something is being made
local function Update(building, working)
	local stations, onCall = StationsOf(building)
	if stations then Fill(building, stations, working) end
	if onCall then Answer(building, onCall) end
end

-- After a load: the job that someone was at goes on from where it was
local function Resume(building)
	local env = building.howFar and Spring.UnitScript.GetScriptEnv(building.unitID)
	if env and env.Resume then Spring.UnitScript.CallAsUnit(building.unitID, env.Resume, building.howFar) end
end

-- Everyone out, because it is going to be removed. (If it goes any other way, the engine lets them out: releaseHeld.
-- They are sent out again then, and this time to somewhere sensible.)
local function Clear(building)
	for oid in pairs(building.workers or {}) do
		local worker = State.Get(oid)
		if worker then worker:LeaveStation() end
	end
end

GG.Stations = { Of = StationsOf, Update = Update, Clear = Clear, Busy = Busy, Resume = Resume, CountAtWork = CountAtWork }
