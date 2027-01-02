function gadget:GetInfo()
	return {
		name = "Settlement arrivals",
		desc = "Newcomers: folk drawn to the town by free housing and open jobs, who walk in from the map edge",
		author = "Industry",
		date = "28 December 2026",
		license = "GNU GPL v2",
		layer = 0,
		enabled = true
	}
end

if (gadgetHandler:IsSyncedCode()) then
--SYNCED

--------------------------------------------------------------------------------
-- NOTE: named to load AFTER settlement.lua, whose homes and job-finding it builds on.
--
-- Newcomers arrive homeless and jobless at the map edge (LuaRules/Configs/arrival_points.lua)
-- and walk to the middle of the town. A town that has something to offer draws them in:
--
--   free beds = places in finished homes that nobody lives in, less the homeless already here
--   free jobs = vacancies in finished workplaces, less the jobless already here
--
-- An excess of EITHER draws people (houses with nobody to work, or work with nobody to house
-- them), and it is for the player to put the other right; a town with neither draws nobody.
-- The more is on offer, the faster they come, up to a limit. The yard is not counted: it has
-- room for ten, but only has work when there are sites.
--
-- How attractive the town is overall (shops, pubs, doctors, baths, libraries, gas lighting...)
-- scales that rate. Those do not exist yet: other gadgets will add their factors with
-- GG.Desirability.Register(name, fn), fn() returning what the factor adds to (or, below zero,
-- takes from) a base of 1.
--
-- Settling: homeless folk move into free beds, nearest first. The jobless who have a home
-- are given work by settlement.lua. Folk with no home eat nothing and, for now, nothing
-- happens to them, but they do no work either.
--------------------------------------------------------------------------------

local State = GG.State
local Worker = State.classes.worker

local PER_SLOT_PER_MINUTE = 0.5 -- arrivals a minute for each free bed or job...
local MAX_PER_MINUTE = 4 -- ...up to this many a minute
local TICK_FRAMES = 10 -- State tickers run every 10 frames
local FRAMES_PER_MINUTE = 30 * 60
local SETTLE_FRAMES = 90
local EDGE = 64 -- how far in from the map edge the fallback arrival point is

--------------------------------------------------------------------------------
-- Desirability

local factors = {} -- [i] = { name, fn }
GG.Desirability = {
	Register = function(name, fn)
		for _, f in ipairs(factors) do
			if f[1] == name then f[2] = fn; return end
		end
		factors[#factors + 1] = { name, fn }
	end,
	-- 1, plus what each factor adds; never below 0
	Value = function()
		local value = 1
		for _, f in ipairs(factors) do value = value + (f[2]() or 0) end
		return math.max(value, 0)
	end,
}

local COLD_PUTS_OFF = 0.5 -- if every home were freezing, it would be this much less
-- What the cold takes off how desirable the town is: by how cold its homes are, on average
GG.Desirability.Register("cold", function()
	local homes, cold = 0, 0
	State.ForEach(function(o)
		if o.type == "home" and o.finished and o.unitID and next(o.residents) then
			homes, cold = homes + 1, cold + o.cold
		end
	end)
	return homes > 0 and -COLD_PUTS_OFF * cold / (homes * State.classes.home.MAX_COLD) or 0
end)

--------------------------------------------------------------------------------
-- Where they come from and where they gather

local function Normalise(name)
	return (tostring(name or ""):lower():gsub("[^%w]", ""))
end

local arrivalPoint
local function ArrivalPoint()
	if arrivalPoint then return arrivalPoint[1], arrivalPoint[2], arrivalPoint.marker end
	local configured = VFS.Include("LuaRules/Configs/arrival_points.lua")
	local point = type(configured) == "table" and configured[Normalise(Game.mapName)]
	if not point then
		-- the edge of the map nearest the start position, level with it
		local sx, _, sz = Spring.GetTeamStartPosition(0)
		local w, h = Game.mapSizeX, Game.mapSizeZ
		local best = { sx, { EDGE, sz } } -- west
		local function consider(d, p) if d < best[1] then best = { d, p } end end
		consider(w - sx, { w - EDGE, sz })
		consider(sz, { sx, EDGE })
		consider(h - sz, { sx, h - EDGE })
		point = best[2]
	end
	arrivalPoint = point
	return point[1], point[2], point.marker -- (marker: where its mile marker goes, if the map's entry says)
end

-- They gather by the yard if there is one, else at the start position
local function GatherPoint()
	local yard
	State.ForEach(function(o) if o.type == "yard" and o.finished and (not yard or o.oid < yard.oid) then yard = o end end)
	if yard and yard.xyz then return yard.xyz[1], yard.xyz[3] end
	local x, _, z = Spring.GetTeamStartPosition(0)
	return x, z
end

local function WalkTo(worker, x, z)
	if worker.unitID and CMD and CMD.MOVE then
		Spring.GiveOrderToUnit(worker.unitID, CMD.MOVE, { x, Spring.GetGroundHeight(x, z), z }, 0)
	end
end

-- Somewhere in the open near the middle of the town, a little different for each
local function Gather(worker)
	local x, z = GatherPoint()
	WalkTo(worker, x + math.random(-80, 80), z + math.random(60, 140))
end

--------------------------------------------------------------------------------
-- The census

-- How many beds and jobs are free, and how many folk are waiting for them
local function Census()
	local c = { beds = 0, jobs = 0, homeless = 0, jobless = 0 }
	State.ForEach(function(o)
		if o.type == "worker" then
			if o.unitID then
				if not o.homeOid then c.homeless = c.homeless + 1 end
				if not o.workplaceOid then c.jobless = c.jobless + 1 end
			end
		elseif o.type == "home" and o.finished and o.unitID then
			c.beds = c.beds + math.max(o.residentCount - o:ResidentCount(), 0)
		elseif o.type == "works" and o.priority ~= 0 and o:Anchor() and o:Anchor().type ~= "yard" then -- (0: not hiring, no job on offer)
			local count, places = o:Staff()
			c.jobs = c.jobs + places - count
		end
	end)
	c.freeBeds = math.max(c.beds - c.homeless, 0)
	c.freeJobs = math.max(c.jobs - c.jobless, 0)
	c.pull = math.max(c.freeBeds, c.freeJobs)
	return c
end

-- Arrivals a minute for a census
local function Rate(c)
	return math.min(c.pull * PER_SLOT_PER_MINUTE, MAX_PER_MINUTE) * GG.Desirability.Value()
end

--------------------------------------------------------------------------------
-- The town's arrivals: one object, saved with the game

local Arrivals = State.NewClass("arrivals")
Arrivals.owed = 0 -- of a newcomer: one arrives each time it reaches 1
Arrivals.total = 0 -- how many have come, for the record

-- The town's one arrivals object: made when there is none (a new game, or one saved before there
-- were arrivals)
local function Find()
	local found
	State.ForEach(function(o) if o.type == "arrivals" then found = o end end)
	if not found then
		found = State.Create(Arrivals)
		State.AddTicker(found.oid)
	end
	return found
end

-- One newcomer, at the map edge, on their way in. Returns them (nil if no unit could be made).
local function Arrive()
	local x, z = ArrivalPoint()
	local worker = Worker:Begin(x, Spring.GetGroundHeight(x, z), z)
	if worker then
		Gather(worker)
	end
	return worker
end

Arrivals.Tick = function(self)
	local c = Census()
	if c.pull == 0 then
		self.owed = 0
		return
	end
	self.owed = self.owed + Rate(c) * TICK_FRAMES / FRAMES_PER_MINUTE
	if self.owed >= 1 then
		self.owed = self.owed - 1
		if Arrive() then
			self.total = self.total + 1
		end
	end
end

--------------------------------------------------------------------------------
-- Settling in: the homeless take the nearest free bed

local function Settle()
	local homeless = {}
	State.ForEach(function(o)
		if o.type == "worker" and o.unitID and not o.homeOid then homeless[#homeless + 1] = o end
	end)
	if #homeless == 0 then return end
	table.sort(homeless, function(a, b) return a.oid < b.oid end)
	local homes = {}
	State.ForEach(function(o)
		if o.type == "home" and o.finished and o.unitID and o:ResidentCount() < o.residentCount then
			homes[#homes + 1] = o
		end
	end)
	table.sort(homes, function(a, b) return a.oid < b.oid end)
	for _, worker in ipairs(homeless) do
		local wx, _, wz = Spring.GetUnitPosition(worker.unitID)
		local best, bestD
		for _, home in ipairs(homes) do
			if home:ResidentCount() < home.residentCount then
				local d = (home.xyz[1] - wx) ^ 2 + (home.xyz[3] - wz) ^ 2
				if not bestD or d < bestD then best, bestD = home, d end
			end
		end
		if not best then return end
		best:AddResident(worker)
		-- on their way to the door, just outside it. (Not if they are on an errand: this would take its order away, and they would stand
		-- there with their load for ever)
		local ud = UnitDefNames[best.defName]
		if not worker.taskOid then WalkTo(worker, best.xyz[1], best.xyz[3] + math.max(ud.xsize, ud.zsize) * 4 + 8) end
	end
end

--------------------------------------------------------------------------------

function gadget:GameFrame(n)
	if n % SETTLE_FRAMES == 0 then
		Find()
		Settle()
	end
end

-- A loaded game has made the units again: those still looking for a home walk on to the town
local baseOnLoad = Worker.OnLoad
Worker.OnLoad = function(self)
	if baseOnLoad then baseOnLoad(self) end
	if not self.homeOid then Gather(self) end
end

GG.Arrivals = {
	Census = Census,
	Rate = Rate,
	Arrive = Arrive,
	Point = ArrivalPoint,
	Settle = Settle,
	Find = Find,
}

else
-- UNSYNCED
end
