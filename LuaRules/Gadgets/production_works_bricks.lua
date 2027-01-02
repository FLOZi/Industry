function gadget:GetInfo()
	return {
		name = "Brickworks and quarries",
		desc = "Clay pits and quarries that are dug into the ground, a press, yards where bricks dry, and clamps to fire them in",
		author = "FLOZi",
		date = "31 December 2026",
		license = "GNU GPL v2",
		layer = 2,
		enabled = true
	}
end

--------------------------------------------------------------------------------
-- NOTE: this file is named to load AFTER production.lua, production_areas.lua and production_sites.lua, which it
-- builds on (gadgets load in file name order).
--
--   clay  ->  formed bricks  ->  dried bricks  ->  bricks
--   (pit)     (brick press)      (drying yard)     (clamp or kiln, with fuel)
--
-- BRICK PRESS, the anchor. A producer whose folk get its input for themselves: they dig it, in ground marked out
-- with pegs as a coppice's is (production_areas.lua). Three of them stay at the press while there is clay to press (one for each
-- of its stations: to mould by hand, to pull the lever, and to turn the pug mill that mixes the clay), and
-- the others dig, and take the bricks to dry.
--
-- THE CLAY PIT is the ground marked out, and a press can have more than one. In each are several holes
-- (LuaRules/Includes/claypit.lua), as many as there is room for clear of trees and buildings and where there is clay below
-- (GG.Geology). A few are worked at a time in each, and more as time goes by. Each grows wider and deeper, up to a limit, with every load that is had from it. Clay does not run
-- out. Where it is richer it is dug sooner.
--
-- Digging changes the height of the ground, always worked out from the ground as the map has it, so that it comes to the
-- same however often it is done: see THE GROUND. Holes stay when their press is gone, or the ground is no longer
-- marked out. The `oldpits` object keeps those, and nothing can be built on them; a press that marks out the
-- same ground again takes them over.
--
-- QUARRY: the same digging, for stone, which is used as it comes. Slower to dig, and folk are slowed by the weight of it
-- (`slow` in goods.lua).
--
-- DRYING YARD: customParams.dries = { input =, output =, ticks = }. Nobody works there. Each lot of bricks that is brought
-- lies there for so long, and then is dry. customParams.stores[input] is the room for both sorts together.
--
-- CLAMP: a stack of bricks with fuel among them, that is lit and left. A producer (workpart) that takes a whole
-- batch and all its fuel at once (recipe.burns: as much as so many bundles of firewood), and then needs nobody:
-- recipe.work is how many ticks it burns. The kiln is a clamp too, with better numbers (Units/Bricks.lua).
--
-- Fields that hold oids:  brickpress, quarry areas[i], holes[i].areaOid (production_areas.lua)
--
-- To unsynced:
--   ClayHole      number, x, z, radius, dx, dz, kind   how it is now, the way its bank faces, and "clay" or "stone"
--   ClayHoleGone  number
--------------------------------------------------------------------------------

if (gadgetHandler:IsSyncedCode()) then
--SYNCED

local State = GG.State
local Task = GG.Task
local Producer = State.classes.producer
local Building = State.classes.building
local FieldShape = VFS.Include("LuaRules/Includes/fieldshape.lua", nil, VFS.ZIP)
local ClayPit = VFS.Include("LuaRules/Includes/claypit.lua", nil, VFS.ZIP)
local SiteRules = VFS.Include("LuaRules/Includes/siterules.lua", nil, VFS.ZIP)

local CMD_DIG = GG.CustomCommands.GetCmdID("CMD_DIG")

local FIRST_HOLES, LOADS_A_HOLE = 2, 40 -- how many holes are worked to begin with, and one more after each so many loads
local MIN_NORMAL_Y = math.cos(math.rad(9)) -- the steepest ground to dig in

local REACHED = 10 -- elmos from the place to dig
local STUCK_DIST, STUCK_FRAMES = 16, 300 -- not getting further than this in ten seconds...
local NEARLY = 40 -- ...will do if they are this near

local function Distance2(ax, az, bx, bz)
	return (ax - bx) ^ 2 + (az - bz) ^ 2
end


-- OLD PITS
local OldPits = State.NewClass("oldpits")
OldPits.Init = function(self)
	self.holes = {}
end

local function Old()
	local found
	State.ForEach(function(obj) if obj.type == "oldpits" then found = obj end end)
	return found
end

-- fn(hole) for all of them, worked or not
local function EachHole(fn)
	State.ForEach(function(obj)
		for _, hole in ipairs(obj.holes or {}) do fn(hole) end
	end)
end


-- DIGGER
-- A building whose folk dig something out of ground that is marked out for it: a class for the press and the quarry to
-- build on. Each says what it digs and how
local Digger = State.NewClass("digger", Producer)
Digger.digs = "clay" -- the goods, and the kind of ground (geology.lua): they have the same names
Digger.digFrames = 300 -- for a load, where the ground is ordinary
Digger.digTool = "digging" -- in carried.lua
Digger.goTool = "barrow" -- and what they have with them on the way there
Digger.digHow = "digging" -- for the player

-- Makes a class of them. kind: of area, as in fieldplan.lua
local function NewDigger(typeName, kind)
	local cls = State.NewClass(typeName, Digger)
	GG.Areas.Give(cls, kind)
	local InitArea = cls.Init
	cls.Init = function(self)
		InitArea(self)
		self.holes = {}
	end
	return cls
end
Digger.nextHole = 1

-- Roads (cmd_roads.lua) claim their squares on the building mask as "road <id>": holes are kept off them, as off buildings
local function RoadAt(sx, sz)
	return GG.BuildingMask.BarredBy(sx, sz, "road ")
end

-- What is in the way of digging
local function Things(outline)
	local xMin, xMax, zMin, zMax = math.huge, -math.huge, math.huge, -math.huge
	for _, c in ipairs(outline) do
		xMin, xMax = math.min(xMin, c.x), math.max(xMax, c.x)
		zMin, zMax = math.min(zMin, c.z), math.max(zMax, c.z)
	end
	local things = {}
	for _, id in ipairs(Spring.GetFeaturesInRectangle(xMin - 32, zMin - 32, xMax + 32, zMax + 32)) do
		local x, _, z = Spring.GetFeaturePosition(id)
		things[#things + 1] = { x = x, z = z, half = 0 }
	end
	State.ForEach(function(obj)
		if obj.workers and obj.xyz and not obj.areaOid then
			local ud = UnitDefNames[obj.defName]
			local half = SiteRules.Half(ud.xsize * 4, ud.zsize * 4, obj.facing)
			things[#things + 1] = { x = obj.xyz[1], z = obj.xyz[3], half = math.max(half[1], half[2]) }
		end
	end)
	-- each square of a road that a hole could reach (it is at most MAX_RADIUS, and keeps its distance from a thing)
	local size = GG.BuildingMask.SQUARE
	local reach = ClayPit.MAX_RADIUS + 16
	for sx = math.floor((xMin - reach) / size), math.floor((xMax + reach) / size) do
		for sz = math.floor((zMin - reach) / size), math.floor((zMax + reach) / size) do
			if RoadAt(sx, sz) then things[#things + 1] = { x = (sx + 0.5) * size, z = (sz + 0.5) * size, half = size / 2 } end
		end
	end
	return things
end

local function Gentle(x, z)
	local _, y = Spring.GetGroundNormal(x, z)
	return y >= MIN_NORMAL_Y
end

-- What was dug out of a hole. (Those from before there were quarries do not say)
local function KindOf(hole) return hole.kind or "clay" end

-- The markers have changed: keeps the holes that are still inside, lets go of the others, and finds places for more
Digger.Form = function(self)
	local mine, left = {}, {}
	local old = Old()
	for _, hole in ipairs(self.holes) do
		if hole.dug > 0 then -- (else it is only a place for one, and they are chosen afresh)
			local list = self:AreaAt(hole.x, hole.z) and mine or left
			list[#list + 1] = hole
		end
	end
	for _, hole in ipairs(old and old.holes or {}) do
		local list = self:AreaAt(hole.x, hole.z) and KindOf(hole) == self.digs
			and GG.Geology.Richness(self.digs, hole.x, hole.z) > 0 and mine or left
		if list == mine then hole.number = nil end
		list[#list + 1] = hole
	end
	if #left > 0 and not old then old = State.Create(OldPits) end
	if old then old.holes = left end
	self.holes = mine
	local many = {} -- [area's oid] = the holes there
	for _, hole in ipairs(mine) do
		hole.areaOid = self:AreaAt(hole.x, hole.z).oid
		many[hole.areaOid] = (many[hole.areaOid] or 0) + 1
	end
	for _, area in ipairs(self:Formed()) do
		local all = {}
		EachHole(function(hole) all[#all + 1] = hole end)
		for _, hole in ipairs(ClayPit.Place({ outline = area.outline, holes = all, things = Things(area.outline),
			richness = function(x, z) return GG.Geology.Richness(self.digs, x, z) end,
			height = Spring.GetGroundOrigHeight, gentle = Gentle, x = self.xyz[1], z = self.xyz[3], most = ClayPit.MOST - (many[area.oid] or 0) })) do
			hole.kind, hole.areaOid = self.digs, area.oid
			mine[#mine + 1] = hole
		end
	end
	for _, hole in ipairs(mine) do
		if not hole.number then
			hole.number = self.nextHole
			self.nextHole = self.nextHole + 1
		end
	end
	self:SendInfo()
end

-- Nobody is taken on until there is somewhere to dig
Digger.TakesWorkers = function(self)
	return #self.holes > 0 and Producer.TakesWorkers(self)
end

Digger.InfoLines = function(self)
	local lines = Producer.InfoLines(self)
	local line
	if not self.formed then
		line = "mark out some " .. self.digs .. ": " .. self:ToMark()
	elseif #self.holes == 0 then
		line = "nowhere to dig here: no " .. self.digs .. ", or too little room for a hole"
	else
		line = self.digHow .. " in " .. self:Open() .. " of " .. #self.holes .. " places"
	end
	table.insert(lines, 1, line)
	local more = self.formed and self:ToMark()
	if more then table.insert(lines, 2, more) end
	return lines
end

-- Those of the holes that are worked now: the first so many in each area
Digger.OpenHoles = function(self)
	local loads, seen, open = {}, {}, {}
	for _, hole in ipairs(self.holes) do loads[hole.areaOid] = (loads[hole.areaOid] or 0) + hole.dug end
	for _, hole in ipairs(self.holes) do
		local n = (seen[hole.areaOid] or 0) + 1
		seen[hole.areaOid] = n
		if n <= FIRST_HOLES + math.floor(loads[hole.areaOid] / LOADS_A_HOLE) then open[#open + 1] = hole end
	end
	return open
end

Digger.Open = function(self) return #self:OpenHoles() end

Digger.HoleOf = function(self, worker)
	for _, hole in ipairs(worker.hole and self.holes or {}) do
		if hole.number == worker.hole then return hole end
	end
	return nil
end

-- Is this one out digging, or on the way there?
local function IsDigging(press, worker)
	return worker and worker.hole and worker.taskOid and worker.workplaceOid == press.oid or false
end

-- Is there room for another load of clay, with those that folk have in hand or are off to get?
Digger.HasRoom = function(self)
	local coming = 0
	for oid in pairs(self.workers) do
		local worker = State.Get(oid)
		if worker and worker:Stock(self.digs) > 0 then
			coming = coming + worker:Stock(self.digs)
		elseif IsDigging(self, worker) then
			coming = coming + worker.stores[self.digs]
		end
	end
	return self:Stock(self.digs) + self:Incoming(self.digs) + coming + 1 <= self:Capacity(self.digs)
end

-- (one load more is enough to say so: there is nearly always room for several)
Digger.Use = function(self)
	local output = self.recipe and self.recipe.output or self.digs
	local n = (self:CanWork() and self:Hands() or 0) + (self:HasRoom() and self.maxWorkers or 0) + (GG.CanHaul(self, output) and 1 or 0)
	return math.min(n, self.maxWorkers)
end

-- Finds the worker a hole to dig in: of those being worked, one with the fewest folk in it, and then the least dug
Digger.Claim = function(self, worker)
	worker.hole = nil
	local folk = {}
	for oid in pairs(self.workers) do
		local other = State.Get(oid)
		if IsDigging(self, other) then folk[other.hole] = (folk[other.hole] or 0) + 1 end
	end
	local best, bestKey
	for _, hole in ipairs(self:OpenHoles()) do
		local key = (folk[hole.number] or 0) * 1e5 + hole.dug
		if not best or key < bestKey then best, bestKey = hole, key end
	end
	worker.hole = best and best.number
	return best
end

-- Sends the idle workers out to dig, but for those who are wanted at the press. First those with no place there, lowest oid first
Digger.SendWorkers = function(self)
	local idle = {}
	for oid in pairs(self.idleWorkers) do idle[#idle + 1] = oid end
	local at = {} -- the place they have (production_stations.lua)
	for _, oid in ipairs(idle) do
		local station = State.Get(oid)._station
		at[oid] = station and station.index or math.huge
	end
	table.sort(idle, function(a, b)
		if at[a] ~= at[b] then return at[a] > at[b] end
		return a < b
	end)
	local spare = #idle - (self:CanWork() and self:Hands() or 0)
	for _, oid in ipairs(idle) do
		local worker = State.Get(oid)
		local steps
		if worker:Stock(self.digs) > 0 then
			steps = self:Free(self.digs) >= worker:Stock(self.digs) and { { cmd = "CMD_RETURN" } }
		elseif spare > 0 and self:HasRoom() and self:Claim(worker) then
			steps = { { cmd = "CMD_DIG", targetOid = self.oid }, { cmd = "CMD_RETURN" } }
		end
		if steps then
			spare = spare - 1
			local task = Task:Create(steps, 1, "digging")
			task.once = true
			task.buildingOid = self.oid
			task:AllocateWorker(oid)
		end
	end
end

Digger.OnDestroyed = function(self)
	self:Unmark()
	self:Form() -- (nothing is marked out now: lets go of the holes)
	Producer.OnDestroyed(self)
end


-- BRICK PRESS
local Press = NewDigger("brickpress", "claypit")

Press.Tick = function(self)
	if not self.recipe then return end
	self:Work()
	-- (they are no use here, and it is a long time before they are dry)
	GG.HaulExcess(self, self.recipe.output, math.floor(self:Capacity(self.recipe.output) * 3 / 4))
	self:SendWorkers()
end


-- QUARRY
-- Its folk have nothing to do but dig: stone is used as it comes out, undressed
local Quarry = NewDigger("quarry", "quarry")
Quarry.digs = "stone"
Quarry.digFrames = 900
Quarry.digTool = "picking"
Quarry.goTool = "barrowpick"
Quarry.digHow = "quarrying"

Quarry.CanWork = function(self) return false end

Quarry.Offers = function(self, goods)
	return self.finished and goods == self.digs
end

Quarry.Tick = function(self)
	GG.HaulExcess(self, self.digs, math.floor(self:Capacity(self.digs) / 4)) -- (to a store of its own, or a warehouse, if there is one)
	self:SendWorkers()
	local open = self:Open()
	if open ~= self.lastOpen then
		self.lastOpen = open
		self:SendInfo()
	end
end


-- CLAYMARKER, QUARRYMARKER
local Marker = State.NewClass("claymarker", State.classes.areamarker)
Marker.kind, Marker.anchorName, Marker.areaName = "claypit", "brick press", "clay pit"
local QuarryMarker = State.NewClass("quarrymarker", State.classes.areamarker)
QuarryMarker.kind, QuarryMarker.anchorName, QuarryMarker.areaName = "quarry", "quarry", "quarry"


-- DRYING YARD
local StorePart = State.classes.storepart
local Drying = State.NewClass("dryingyard", StorePart)
Drying.Init = function(self)
	self.lots = {} -- { amount, left }: left, in ticks. The oldest first
end

local dries = {} -- by defName
Drying.Dries = function(self)
	dries[self.defName] = dries[self.defName] or table.unserialize(UnitDefNames[self.defName].customParams.dries)
	return dries[self.defName]
end

Drying.Capacity = function(self, goods)
	local d = self:Dries()
	return (goods == d.input or goods == d.output) and self.stores[d.input] or 0
end

Drying.Free = function(self, goods)
	local d = self:Dries()
	if goods ~= d.input then return 0 end
	return math.max(self.stores[goods] - self:Stock(goods) - self:Stock(d.output) - self:Incoming(goods), 0)
end

Drying.Offers = function(self, goods)
	return self.finished and goods == self:Dries().output
end

Drying.ReceiveResource = function(self, goods, amount)
	local wet = self.finished and goods == self:Dries().input
	if not StorePart.ReceiveResource(self, goods, amount) then return false end
	if wet then self.lots[#self.lots + 1] = { amount, self:Dries().ticks } end
	return true
end

Drying.Tick = function(self)
	local d = self:Dries()
	local dry = 0
	for i = #self.lots, 1, -1 do
		local lot = self.lots[i]
		lot[2] = lot[2] - 1
		if lot[2] <= 0 then
			dry = dry + lot[1]
			table.remove(self.lots, i)
		end
	end
	if dry > 0 then
		self:Consume(d.input, dry)
		self.resources[d.output] = self:Stock(d.output) + dry
		SendToUnsynced("SetUnitResourceEvent", self.unitID, d.output, self.resources[d.output])
	end
	local wet = self:Stock(d.input)
	if wet ~= self.lastWet or dry > 0 then
		self.lastWet = wet
		self:SendInfo()
	end
end

Drying.InfoLines = function(self)
	local lines = {}
	for _, line in ipairs(Building.InfoLines(self)) do
		if not line:find("^workers ") then lines[#lines + 1] = line end
	end
	if self.finished then
		local d = self:Dries()
		lines[#lines + 1] = "drying " .. self:Stock(d.input) .. ", room for " .. self.stores[d.input] .. " bricks in all"
		if not self:Anchor() then lines[#lines + 1] = "nothing more comes in: its press is gone" end
	end
	return lines
end


-- CLAMP
local WorkPart = State.classes.workpart
local Clamp = State.NewClass("clamp", WorkPart)
Clamp.lit = false

-- As much as so many bundles of firewood, of whatever it has
local function FuelIn(building)
	local fuel = 0
	for _, goods in ipairs(GG.Fuel.Kinds(building)) do fuel = fuel + building:Stock(goods) * GG.Goods.Fuel(goods) end
	return fuel
end

Clamp.HasFire = function(self)
	return self.lit or FuelIn(self) >= self.recipe.burns
end

Clamp.CanWork = function(self)
	return self.lit or WorkPart.CanWork(self)
end

-- One is enough to light it, and nobody is needed while it burns
Clamp.AtWorkUse = function(self)
	return not self.lit and self:CanWork() and 1 or 0
end

Clamp.Light = function(self)
	for goods, amount in pairs(self.recipe.inputs) do self:Consume(goods, amount) end
	local burnt = 0
	while burnt < self.recipe.burns do burnt = burnt + (GG.Fuel.Burn(self) or self.recipe.burns) end
	self.lit, self.progress = true, 0
	self:SendInfo()
end

Clamp.Work = function(self)
	if not self.lit and self:CanWork() and GG.Stations.CountAtWork(self) > 0 then self:Light() end
	self:ShowWorking(self.lit)
	if not self.lit then return end
	self.progress = self.progress + 1
	local step = math.floor(self.progress / self.recipe.work * 20)
	if step ~= self.lastInfoStep then
		self.lastInfoStep = step
		self:SendInfo()
	end
	if self.progress >= self.recipe.work then
		self.lit, self.progress = false, 0
		self:ReceiveResource(self.recipe.output, self.recipe.amount) -- (there was room when it was lit, and nobody brings any)
		self:SendInfo()
	end
end

Clamp.InfoLines = function(self)
	local lines = WorkPart.InfoLines(self)
	if self.finished then table.insert(lines, 2, self.lit and "burning: nobody is needed till it is done" or "it is lit when it has what it needs") end
	return lines
end


-- CMD_DIG, given to a digger with the press as the target
-- Runtime only: digging[unitID] = { hole, tx, tz: where they will stand; x, z, frame: where they were when they
-- last got anywhere; since: when they began to dig }
local digging = {}

local function AllowDig(unitID, pressID)
	local worker, press = State.GetByUnit(unitID), State.GetByUnit(pressID)
	return worker and worker.type == "worker" and press and press.digs
		and worker.workplaceOid == press.oid and #press.holes > 0 or false
end

-- Returns true when the worker is finished here
local function DigStep(unitID, pressID)
	if not AllowDig(unitID, pressID) then return true end
	local worker, press = State.GetByUnit(unitID), State.GetByUnit(pressID)
	if worker:Stock(press.digs) > 0 then return true end -- (a game saved on the way home)
	local hole = press:HoleOf(worker) or press:Claim(worker)
	if not hole then return true end
	local x, _, z = Spring.GetUnitPosition(unitID)
	local frame = Spring.GetGameFrame()
	local job = digging[unitID]
	if not job or job.hole ~= hole then
		-- each of them somewhere of their own, in the bottom of it
		local angle, out = worker.oid * 2.4, ClayPit.Size(hole) * 0.4
		job = { hole = hole, tx = hole.x + math.cos(angle) * out, tz = hole.z + math.sin(angle) * out, x = x, z = z, frame = frame }
		digging[unitID] = job
	end
	local d = Distance2(x, z, job.tx, job.tz)
	if not job.since then
		if d <= REACHED ^ 2 then
			job.since = frame
		elseif Distance2(x, z, job.x, job.z) > STUCK_DIST ^ 2 then
			job.x, job.z, job.frame = x, z, frame
		elseif frame - job.frame > STUCK_FRAMES then
			if d > NEARLY ^ 2 then return true end
			job.since = frame
		end
	end
	worker:Use(job.since and press.digTool or press.goTool or nil, job.since ~= nil)
	if job.since then
		if frame - job.since < press.digFrames / hole.richness then return false end
		local load = worker.stores[press.digs]
		worker.barrow = true -- (for stone; clay is always in one)
		if worker:ReceiveResource(press.digs, load) then hole.dug = hole.dug + load end
		return true
	end
	if not job.sent or frame - job.sent >= 60 then -- (each order plans a path)
		job.sent = frame
		Spring.SetUnitMoveGoal(unitID, job.tx, Spring.GetGroundHeight(job.tx, job.tz), job.tz, 4)
	end
	return false
end

function gadget:AllowCommand(unitID, unitDefID, teamID, cmdID, cmdParams, cmdOptions)
	if cmdID == CMD_DIG then
		local allowed = AllowDig(unitID, cmdParams[1])
		GG.Deliver.result[unitID] = allowed -- see cmd_deliver.lua
		return allowed
	end
	return true
end

function gadget:CommandFallback(unitID, unitDefID, teamID, cmdID, cmdParams, cmdOptions)
	if cmdID ~= CMD_DIG then return false end
	if not DigStep(unitID, cmdParams[1]) then return true, false end
	digging[unitID] = nil
	local worker = State.GetByUnit(unitID)
	if worker then
		worker.hole = nil
		worker:TaskNextCmd() -- back to the press
	end
	return true, true
end

function gadget:UnitDestroyed(unitID)
	digging[unitID] = nil
end


-- THE GROUND
-- What has been done to it is kept here and not saved. Every so often it is made to match the holes there are: a
-- game that is loaded brings others, and those that it doesn't have are filled in.
local SQUARE = 8 -- elmos between the heights that make up the ground
local SWEEP_FRAMES = 10

local shaped = {} -- shaped[hole] = { stage, number: what unsynced knows it by }
local nextNumber = 1
local claims = {} -- claims[name] = what the claim on the building mask was made for

-- The heights of the ground over the hole and its bank, as HeightAt(x, z, how high it was) has them
local function SetGround(hole, HeightAt)
	local outer = ClayPit.Outer(hole)
	Spring.SetHeightMapFunc(function()
		for x = math.ceil((outer.x - outer.radius) / SQUARE) * SQUARE, outer.x + outer.radius, SQUARE do
			for z = math.ceil((outer.z - outer.radius) / SQUARE) * SQUARE, outer.z + outer.radius, SQUARE do
				if Distance2(x, z, outer.x, outer.z) < outer.radius ^ 2 then
					Spring.SetHeightMap(x, z, HeightAt(x, z, Spring.GetGroundOrigHeight(x, z)))
				end
			end
		end
	end)
end

local function AsItWas(_, _, height) return height end

local function FillIn(hole)
	SetGround(hole, AsItWas)
	SendToUnsynced("ClayHoleGone", shaped[hole].number)
	shaped[hole] = nil
end

local function Dig(hole)
	SetGround(hole, function(x, z, height) return ClayPit.Ground(hole, x, z, height) end)
	local is = shaped[hole]
	if not is then
		is = { number = nextNumber }
		nextNumber = nextNumber + 1
		shaped[hole] = is
	end
	is.stage = ClayPit.Stage(hole)
	local bank = hole.bank or { 1, 0 }
	SendToUnsynced("ClayHole", is.number, hole.x, hole.z, (ClayPit.Size(hole)), bank[1], bank[2], KindOf(hole))
end

local function ClaimGround()
	local wanted = {}
	State.ForEach(function(obj)
		for _, area in ipairs(obj.digs and obj:Formed() or {}) do
			local corners = {}
			for i, c in ipairs(area.outline) do corners[i] = c.x .. " " .. c.z end
			local name, key = "claypit " .. area.oid, table.concat(corners, " ")
			wanted[name] = true
			if claims[name] ~= key then
				claims[name] = key
				GG.Areas.Claim(name, area)
			end
		end
		if obj.digs and #obj.holes > 0 then
			-- the holes that have been dug (not a place for one: roads may cross the zone, and a hole is not put on a road): a road is refused
			-- through them, as the zone's own claim ("claypit") is one that a road may cross
			local xs, zs = {}, {}
			for _, hole in ipairs(obj.holes) do
				if hole.dug > 0 then
					local outer, size = ClayPit.Outer(hole), GG.BuildingMask.SQUARE
					for sx = math.floor((outer.x - outer.radius) / size), math.floor((outer.x + outer.radius) / size) do
						for sz = math.floor((outer.z - outer.radius) / size), math.floor((outer.z + outer.radius) / size) do
							local dx = math.max(math.abs(outer.x - (sx + 0.5) * size) - size / 2, 0)
							local dz = math.max(math.abs(outer.z - (sz + 0.5) * size) - size / 2, 0)
							if dx * dx + dz * dz < outer.radius ^ 2 then xs[#xs + 1], zs[#zs + 1] = sx, sz end
						end
					end
				end
			end
			local name, key = "pitholes " .. obj.oid, table.concat(xs, " ") .. "/" .. table.concat(zs, " ")
			if #xs > 0 then wanted[name] = true end
			if #xs > 0 and claims[name] ~= key then
				claims[name] = key
				GG.BuildingMask.Claim(name, xs, zs, { bars = { "normal" } })
			end
		elseif obj.type == "oldpits" and #obj.holes > 0 then
			local xs, zs, size = {}, {}, GG.BuildingMask.SQUARE
			for _, hole in ipairs(obj.holes) do
				local outer = ClayPit.Outer(hole)
				for sx = math.floor((outer.x - outer.radius) / size), math.floor((outer.x + outer.radius) / size) do
					for sz = math.floor((outer.z - outer.radius) / size), math.floor((outer.z + outer.radius) / size) do
						xs[#xs + 1], zs[#zs + 1] = sx, sz
					end
				end
			end
			local name, key = "oldpits " .. obj.oid, table.concat(xs, " ") .. "/" .. table.concat(zs, " ")
			wanted[name] = true
			if claims[name] ~= key then
				claims[name] = key
				GG.BuildingMask.Claim(name, xs, zs, { bars = { "normal" } })
			end
		end
	end)
	local gone = {}
	for name in pairs(claims) do if not wanted[name] then gone[#gone + 1] = name end end
	table.sort(gone)
	for _, name in ipairs(gone) do
		claims[name] = nil
		GG.BuildingMask.Release(name)
	end
end

-- Is any part of the hole, or its bank, on a square with a road? Those that are only a place for one (nothing dug yet) are chosen
-- again when that is so: a road may be laid through a pit zone, but no hole is dug onto it
local function OnRoad(hole)
	local outer, size = ClayPit.Outer(hole), GG.BuildingMask.SQUARE
	for sx = math.floor((outer.x - outer.radius) / size), math.floor((outer.x + outer.radius) / size) do
		for sz = math.floor((outer.z - outer.radius) / size), math.floor((outer.z + outer.radius) / size) do
			local dx = math.max(math.abs(outer.x - (sx + 0.5) * size) - size / 2, 0)
			local dz = math.max(math.abs(outer.z - (sz + 0.5) * size) - size / 2, 0)
			if dx * dx + dz * dz < outer.radius ^ 2 and RoadAt(sx, sz) then return true end
		end
	end
	return false
end

local function KeepHolesOffRoads()
	local again = {}
	State.ForEach(function(obj)
		if obj.digs and obj.formed then
			for _, hole in ipairs(obj.holes) do
				if hole.dug == 0 and OnRoad(hole) then again[#again + 1] = obj; break end
			end
		end
	end)
	for _, obj in ipairs(again) do
		Spring.Echo("[bricks] " .. obj.type .. " " .. obj.oid .. ": a road crosses a place for a hole: the holes are chosen again")
		obj:Form()
	end
end

local function Sweep()
	local there = {}
	KeepHolesOffRoads()
	EachHole(function(hole) if hole.dug > 0 then there[hole] = true end end)
	local gone = {}
	for hole in pairs(shaped) do if not there[hole] then gone[#gone + 1] = hole end end
	table.sort(gone, function(a, b) return shaped[a].number < shaped[b].number end)
	for _, hole in ipairs(gone) do FillIn(hole) end -- (before the others, as they can be in the same places)
	EachHole(function(hole)
		if there[hole] and not (shaped[hole] and shaped[hole].stage == ClayPit.Stage(hole)) then Dig(hole) end
	end)
	ClaimGround()
end

function gadget:GameFrame(n)
	if n % SWEEP_FRAMES == 0 then Sweep() end
end

function gadget:Initialize()
	Spring.SetCustomCommandDrawData(CMD_DIG, "Digging", {0.8,0.4,0.1,.8}, false)
end

function gadget:Shutdown()
	for hole in pairs(shaped) do SetGround(hole, AsItWas) end
end

-- After a load by the engine, which brings back all that synced Lua knew (`shaped` too), but not the pictures on the ground,
-- and may not show the ground as it is. Setting it to the height it has already does nothing, so it is filled in first.
local function Afresh()
	local holes = {}
	for hole in pairs(shaped) do holes[#holes + 1] = hole end
	table.sort(holes, function(a, b) return shaped[a].number < shaped[b].number end)
	for _, hole in ipairs(holes) do
		SetGround(hole, AsItWas)
		shaped[hole].stage = nil
	end
	Sweep()
end

GG.ClayPits = {
	Sweep = Sweep,
	Afresh = Afresh, -- (from game_saveload.lua)
	-- Is there a hole, or the place for one, under a building here? half: { x, z }, of its size
	InWay = function(x, z, half)
		local found = false
		EachHole(function(hole)
			local outer = ClayPit.Outer(hole)
			local dx = math.max(math.abs(x - outer.x) - half[1], 0)
			local dz = math.max(math.abs(z - outer.z) - half[2], 0)
			found = found or dx * dx + dz * dz < outer.radius ^ 2
		end)
		return found
	end,
	-- For the dev command: each hole of every pit and quarry is as if so many more loads had been had from it.
	-- Returns a line about each
	DigMore = function(loads)
		local lines = {}
		State.ForEach(function(obj)
			for _, hole in ipairs(obj.digs and obj.holes or {}) do
				hole.dug = hole.dug + loads
				local radius, depth = ClayPit.Size(hole)
				lines[#lines + 1] = string.format("hole %d: radius %d of %d, depth %.1f of %.1f%s", hole.number, radius, hole.radius, depth, hole.depth,
					hole.limit and " (no deeper because of the " .. hole.limit .. ")" or "")
			end
		end)
		Sweep()
		return lines
	end,
}


else
--UNSYNCED

-- Bare clay in each hole and on its bank. As in gfx_fields.lua, decals that are done with are hidden and used again: the engine
-- can go on showing one that has been destroyed
-- unittextures/clay_hole.png and stone_hole.png: the sixth and the eighth in graphics.decals in GameData/Resources.lua
local TEXTURES = { clay = "maindecal_6", stone = "maindecal_8" }
local WIDER = 1.55 -- than the hole: the picture has the hole in its middle, and the bank to the right (Tools/art/claypit/hole.py)
local HEIGHT_SPARE = 45

local decals, spare = {}, {}
local failed = false

local function OnHole(_, number, x, z, radius, dx, dz, kind)
	if failed then return end
	local id = decals[number] or table.remove(spare) or Spring.CreateGroundDecal()
	if not id then return end -- ground decals are turned off
	if not decals[number] and not Spring.SetGroundDecalTexture(id, TEXTURES[kind], true) then
		Spring.Echo("[brickworks] can't draw the holes: clay_hole.png or stone_hole.png is not in the decal atlas")
		Spring.DestroyGroundDecal(id)
		failed = true
		return
	end
	decals[number] = id
	local half = radius * WIDER
	local low, high = math.huge, -math.huge
	for dx = -half, half, half / 4 do
		for dz = -half, half, half / 4 do
			local y = Spring.GetGroundHeight(x + dx, z + dz)
			low, high = math.min(low, y), math.max(high, y)
		end
	end
	Spring.SetGroundDecalNormal(id, 0, 1, 0)
	-- its corners, turned so that the right of the picture is the way the bank faces
	local ax, az, bx, bz = dx * half, dz * half, -dz * half, dx * half
	Spring.SetGroundDecalQuadPosAndHeight(id, x - ax - bx, z - az - bz, x + ax - bx, z + az - bz, x + ax + bx, z + az + bz, x - ax + bx, z - az + bz, high - low + HEIGHT_SPARE)
	Spring.SetGroundDecalTextureParams(id, 2 * half, 0) -- the whole picture, once
	Spring.SetGroundDecalTint(id, 0.5, 0.5, 0.5, 0.5) -- as it is
	Spring.SetGroundDecalAlpha(id, 1, 0)
end

local function OnHoleGone(_, number)
	local id = decals[number]
	if not id then return end
	decals[number] = nil
	Spring.SetGroundDecalAlpha(id, 0, 0)
	spare[#spare + 1] = id
end

function gadget:Initialize()
	gadgetHandler:AddSyncAction("ClayHole", OnHole)
	gadgetHandler:AddSyncAction("ClayHoleGone", OnHoleGone)
end

function gadget:Shutdown()
	gadgetHandler:RemoveSyncAction("ClayHole")
	gadgetHandler:RemoveSyncAction("ClayHoleGone")
	for _, id in pairs(decals) do Spring.DestroyGroundDecal(id) end
	for _, id in ipairs(spare) do Spring.DestroyGroundDecal(id) end
end

end
