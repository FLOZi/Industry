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
-- A home is where folk live and eat. It has beds for customParams.residents, filled by the
-- starting town and then by newcomers (settlement_arrivals.lua); building one brings nobody. One of
-- them is its housekeeper (its one worker, who fetches the bread); the rest have no job until
-- a building has a vacancy, when they are taken on automatically.
-- A home can be the anchor of a site (customParams.site = what to call it: a farm, which is a laithe house and its fields:
-- production_fields.lua). Nobody is taken on to work in the home itself: its housekeeper is none of the site's folk.
-- Its customParams: residents = n, stores = { bread = capacity, firewood = capacity }, fires = n (below).
--
-- The housekeeper fetches bread for everyone, pulling it from the nearest building that offers it
-- (bakeries and, for now, warehouses: a home can refuse sources with CanFetchFrom later).
-- Every `eatTicks` ticks (10 frames each) each resident eats one bread if there is any:
-- a meal lowers that person's hunger a level, going without raises it (to MAX_HUNGER). Hungry
-- folk walk more slowly. Hunger belongs to the person. Starvation, disease and leaving town come later.
--
-- A home with anyone in it keeps a fire, which the housekeeper fetches fuel for in the same way, whichever of
-- food and fuel it is shorter of first. The fire is the household's: it burns no more for four than for one.
-- A row of several households burns `fires` times as much.
-- Every FIRE_TICKS ticks it wants another bundle of firewood (or other fuel, which may last longer: GG.Fuel in
-- production.lua). With one, the home gets a level warmer; without, a level colder (to MAX_COLD). Cold homes
-- make the town less desirable, so that fewer newcomers are drawn to it. More may come of it later.
--------------------------------------------------------------------------------

local State = GG.State
local Building = State.classes.building

local MAX_HUNGER = 3
local SLOW_PER_LEVEL = 0.1 -- each level of hunger takes this much off walking speed
local FOOD = "bread"

local FIRE_TICKS = 375 -- a little over two minutes, at a tick every 10 frames
local MAX_COLD = 3
local COLD_WORDS = { [0] = "warm", "chilly", "cold", "freezing" }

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
Home.hasWorks = false
Home.maxWorkers = 1 -- the housekeeper: the one resident who fetches the bread
Home.residentCount = 2
Home.mealClock = 0
Home.eatTicks = 250
Home.fireClock = 0 -- since it last wanted fuel
Home.fires = 1 -- how many cottages' worth of fuel it burns
Home.fireLasts = 1 -- what is burning now, beside firewood
Home.burning = "firewood" -- and which goods it is
Home.fireOut = false -- there was nothing to put on it
Home.cold = 0 -- 0 (warm) to MAX_COLD
Home.MAX_COLD = MAX_COLD -- (for settlement_arrivals.lua)
Home.breadEaten = 0 -- running total, for the record

Home.Init = function(self)
	self.residents = {} -- [workerOid] = true: everyone who lives and eats here
end

Home.Begin = function(cls, defName, ...)
	local obj = Building.Begin(cls, defName, ...)
	if obj then
		obj.residentCount = tonumber(UnitDefNames[obj.defName].customParams.residents) or 2
		obj.fires = tonumber(UnitDefNames[obj.defName].customParams.fires)
		if UnitDefNames[obj.defName].customParams.site then GG.Sites.Found(obj) end
	end
	return obj
end

-- How fast someone walks goes by how hungry they are, and by what they carry (`slow` and `carted` in goods.lua).
-- manager_workers.lua calls this when they take something up or put it down
local factors = {} -- factors[unitID] = what it is now
local function ApplyHunger(worker)
	if not worker.unitID then return end
	local factor = 1 - SLOW_PER_LEVEL * (worker.hunger or 0)
	for goods, amount in pairs(worker.resources) do
		if amount > 0 then factor = factor * GG.Goods.Slow(goods, worker.cart) end
	end
	if factors[worker.unitID] ~= factor then
		factors[worker.unitID] = factor
		SetSpeedFactor(worker.unitID, factor)
	end
end
GG.ApplyWalkingSpeed = ApplyHunger

-- Someone starts living here. The first to arrive keeps house (fetches the bread); the
-- others are free to take work wherever there is a vacancy.
Home.AddResident = function(self, worker)
	worker.homeOid = self.oid
	worker:SendInfo()
	self.residents[worker.oid] = true
	if self.workerCount < self.maxWorkers and not worker.workplaceOid then
		self:AssignWorker(worker)
	end
	ApplyHunger(worker)
	self:SendInfo()
end

-- The residents it comes with turn up just outside it: the middle of a solid building is no
-- place to start. South of it, clear of its footprint as it is turned (a cottage turned east or west is
-- twice as deep as one turned north or south, and used to leave them 8 elmos from its wall: crowded
-- there, they were pushed into it and could not path out), and spread along it, not stacked.
local MOVE_IN_MARGIN, MOVE_IN_SPACING = 28, 20
-- Where the folk of a home of this kind, standing at x, z and turned `facing`, start: a list of { x, z }
Home.MoveInSpots = function(defName, x, z, facing, n)
	local ud = UnitDefNames[defName]
	local halfZ = ((facing or 0) % 2 == 1 and ud.xsize or ud.zsize) * 4
	local spots = {}
	for i = 1, n do
		spots[i] = { x + (i - (n + 1) / 2) * MOVE_IN_SPACING, z + halfZ + MOVE_IN_MARGIN }
	end
	return spots
end

Home.MoveIn = function(self)
	for _, spot in ipairs(Home.MoveInSpots(self.defName, self.xyz[1], self.xyz[3], self.facing, self.residentCount)) do
		local worker = State.classes.worker:Begin(spot[1], Spring.GetGroundHeight(spot[1], spot[2]), spot[2])
		if not worker then break end
		self:AddResident(worker)
	end
end
-- Finishing a home does NOT call MoveIn: new folk come only through settlement_arrivals.lua (the
-- newcomers who walk in from the map edge and take a free bed). MoveIn is for the starting town
-- (game_setup.lua) and the ind_spawn dev command, which place homes finished.

-- A loaded game has made the units again: their walking speed is not saved, hunger is
Home.OnLoad = function(self)
	Building.OnLoad(self)
	GG.Fuel.MakeRoom(self, true)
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
-- a level, going without raises it. The hungriest eat first, so that when there is not enough it is not
-- the same person who goes without every time.
Home.Eat = function(self)
	local oids = {}
	for oid in pairs(self.residents) do
		if State.Get(oid) then oids[#oids + 1] = oid end
	end
	table.sort(oids, function(a, b)
		local ah, bh = State.Get(a).hunger, State.Get(b).hunger
		if ah ~= bh then return ah > bh end
		return a < b
	end)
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

-- How long until the fire wants more, in ticks
local function FireTicks(self)
	-- (once it is out, a big home gets colder no faster than a small one)
	return FIRE_TICKS * self.fireLasts / (self.fireOut and 1 or self.fires)
end

-- The fire wants fuel
Home.Stoke = function(self)
	local lasts, goods = GG.Fuel.Burn(self)
	self.fireClock = 0
	self.fireLasts = lasts or 1
	self.burning = goods or self.burning
	self.fireOut = not lasts
	self.cold = math.max(0, math.min(self.cold + (lasts and -1 or 1), MAX_COLD))
	self:SendInfo()
end

-- Tells the unit's script what is burning, if it wants to know (the cottage's chimney smokes). Told every tick: a script
-- that was just loaded finds out at once.
Home.ShowFire = function(self)
	local env = self.unitID and Spring.UnitScript.GetScriptEnv(self.unitID)
	if env and env.SetFire then
		local lit = self.finished and next(self.residents) and not self.fireOut and #GG.Fuel.Kinds(self) > 0
		Spring.UnitScript.CallAsUnit(self.unitID, env.SetFire, lit and self.burning or false)
	end
end

-- What is fetched for the home, the shortest first (food, if they are equal)
Home.Wants = function(self)
	local wants = { { goods = FOOD } }
	for _, goods in ipairs(GG.Fuel.Kinds(self)) do wants[#wants + 1] = { goods = goods } end
	for i, want in ipairs(wants) do
		local room = self:Capacity(want.goods)
		want.order = i
		want.share = room > 0 and (self:Stock(want.goods) + self:Incoming(want.goods)) / room or 1
	end
	table.sort(wants, function(a, b)
		if a.share ~= b.share then return a.share < b.share end
		return a.order < b.order
	end)
	return wants
end

-- What a home has to have of these goods for the time being: a loaf each for the next meal, and a fire
Home.Needs = function(self, goods)
	if goods ~= FOOD then return self.fires end
	local n = 0
	for _ in pairs(self.residents) do n = n + 1 end
	return n
end

-- Is it short of them, counting what is on its way?
Home.Lacks = function(self, goods)
	return self:Stock(goods) + self:Incoming(goods) < self:Needs(goods)
end

-- Homes think of each other: one that has enough for now leaves the rest for any that has not, and fills its
-- store when they all have (FLOZi, 1 Jan: one cottage had 8 loaves, and the people of another went hungry)
Home.LeavesIt = function(self, goods)
	if self:Lacks(goods) then return false end
	local leaves = false
	State.ForEach(function(o)
		if o ~= self and o.type == "home" and o.finished and next(o.residents) and o:Capacity(goods) > 0 and o:Lacks(goods) then leaves = true end
	end)
	return leaves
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
		string.format("~bar|%s. Fire|%.2f", (COLD_WORDS[self.cold]:gsub("^%l", string.upper)),
			next(self.residents) and not self.fireOut and math.max(1 - self.fireClock / FireTicks(self), 0) or 0),
		"residents " .. #oids .. "/" .. self.residentCount }
	local site = UnitDefNames[self.defName].customParams.site
	if site and self:RunsSite() then
		table.insert(lines, 3, string.format("workers on the %s %d/%d", site, GG.Sites.WorksOf(self):Staff()))
	end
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
	if next(self.residents) and #GG.Fuel.Kinds(self) > 0 then
		self.fireClock = self.fireClock + 1
		local relight = false -- (it went out, and there is something to burn again)
		if self.fireOut then
			for _, goods in ipairs(GG.Fuel.Kinds(self)) do relight = relight or self:Stock(goods) >= 1 end
		end
		if relight or self.fireClock >= FireTicks(self) then self:Stoke() end
	end
	self:ShowFire()
	-- the timers move their bars by a twentieth at a time
	local step = math.floor(self.mealClock / self.eatTicks * 20) + 100 * math.floor(self.fireClock / FireTicks(self) * 20)
	if step ~= self.lastInfoStep then
		self.lastInfoStep = step
		self:SendInfo()
	end
	for _, want in ipairs(self:Wants()) do
		if next(self.idleWorkers) and not self:LeavesIt(want.goods) then
			GG.SupplyInputs(self, { [want.goods] = 1 }, false)
		end
	end
	self:Housekeep()
end

-- Anyone at home with nothing to do can keep house: with the housekeeper out (or none), a jobless
-- resident goes to fetch the food or fuel, one errand at a time. (They are porters of the home's own things only.)
Home.Housekeep = function(self)
	if not self.finished or next(self.idleWorkers) or not GG.FindSource then return end
	local source, goods
	for _, want in ipairs(self:Wants()) do
		goods = want.goods
		source = self:Free(goods) > 0 and not self:LeavesIt(goods) and GG.FindSource(self, goods) or nil
		if source then break end
	end
	if not source then return end
	local best
	for oid in pairs(self.residents) do
		local w = State.Get(oid)
		if w and w.unitID and not w.workplaceOid and not w.taskOid and (not best or oid < best.oid) then best = w end
	end
	if best then GG.StartHaul(self, best.oid, self.oid, source.oid, goods) end
end

--------------------------------------------------------------------------------
-- Work for the jobless: folk with a home but no workplace take vacancies, the nearest first.
--
-- It is the SITE that takes folk on (a `works`: production_sites.lua), and shares them out among its buildings. A building with no parts is a
-- site by itself.
--
-- The player sets how soon a site is filled with its priority (0 to 5, 3 to start with): the highest first, the yard last among equals
-- (it has room for ten, so would take everyone before the rest had a hand), then the emptiest of them. Priority 0
-- is "no workers": no new ones, it is not a job on offer (so it draws no newcomers), and the idle
-- ones it has are let go. A site with places empty that matters more than another draws that
-- one's idle workers, two at a time each sweep (Employ), so the workforce follows the priorities. The
-- last worker of a site is never drawn away (but a part of one can be left with nobody).
--
-- WITHIN A SITE (Share): each building says how many folk without an errand it has a use for (Building.Use). Those it has no use for go to
-- where there are too few. Where there is something to do and nobody at all, someone comes from where there are two or more. Only
-- folk with nothing in hand are moved, and whoever has just been posted stays for a while. If nowhere is short, everyone
-- stays where they are. worker.workplaceOid is the building that they are posted to.
--
-- A building of a site with several can be switched off (building.off): its folk go to the others, or are let go if those are full.
--
-- "Fill now" gets someone for a place in one building at once: from elsewhere on its site, or else a jobless person, or else an idle
-- worker from a site of lower priority. They stay there for a minute, whatever else there is to do.

local EMPLOY_FRAMES = 90
local SHARE_FRAMES = 30
local STAY_FRAMES, FILLED_STAY_FRAMES = 300, 1800 -- how long someone stays who was posted there; and who was sent by Fill now

local function EachWorks(fn)
	State.ForEach(function(o) if o.type == "works" then fn(o) end end)
end

local function Distance2(unitA, unitB)
	local ax, _, az = Spring.GetUnitPosition(unitA)
	local bx, _, bz = Spring.GetUnitPosition(unitB)
	return (ax - bx) ^ 2 + (az - bz) ^ 2
end

-- Folk with a home, no workplace and no errand: the ones Fill now and Employ can hire, and what
-- the town census shows as jobless (the homeless are counted apart: they do not work until they
-- have a bed). `errands` is how many more homed folk have no workplace but are out on an errand.
local function Jobless()
	local jobless, errands = {}, 0
	State.ForEach(function(o)
		if o.type == "worker" and o.homeOid and not o.workplaceOid and o.unitID then
			if o.taskOid then errands = errands + 1 else jobless[#jobless + 1] = o end
		end
	end)
	table.sort(jobless, function(a, b) return a.oid < b.oid end)
	return jobless, errands
end

-- In the log: who was taken from where, and why
local function SayLeft(building, worker, why)
	Spring.Echo(string.format("[industry] %s left %s %d (priority %d), which has %d of %d now: %s", worker.name, building.defName, building.oid,
		building:Priority(), building.workerCount, building.maxWorkers, why))
end

-- Has nothing to do or in hand, and can be given another place? (Not the porter, who is the yard's own, nor someone who pushes a windmill round)
local function IsFree(building, worker)
	if not (worker and worker.unitID) or worker.taskOid or worker.oid == building.porterOid then return false end
	return not (GG.Stations and GG.Stations.Busy(worker))
end
local function EmptyHanded(worker)
	for _, amount in pairs(worker.resources) do
		if amount > 0 then return false end
	end
	return true
end

-- The free folk of a building, by oid
local function FreeFolk(building)
	local list = {}
	for oid in pairs(building.idleWorkers) do
		local w = State.Get(oid)
		if IsFree(building, w) then list[#list + 1] = w end
	end
	table.sort(list, function(a, b) return a.oid < b.oid end)
	return list
end

-- Lets go the workers a building has that are doing nothing (one with a job in hand is let go once he has finished it); they are jobless then, and go
-- to the vacancies of sites that are hiring
local function Release(building)
	for _, w in ipairs(FreeFolk(building)) do
		building:UnassignWorker(w.oid)
		w:Dismissed()
		SayLeft(building, w, "let go, as it is switched off")
	end
end

-- An idle worker from a site that matters less than that of `building` (strictly lower priority),
-- the nearest to it, or nil. Not the last that a site
-- has: it may be slowed down for another's sake, but not stopped (only priority 0 does that).
local function Donor(building)
	local best, bestD
	local works = GG.Sites.WorksOf(building)
	EachWorks(function(other)
		if other == works or other.priority >= works.priority or other:Staff() <= 1 then return end
		for _, from in ipairs(other:Workplaces()) do
			for _, w in ipairs(FreeFolk(from)) do
				local d = Distance2(w.unitID, building.unitID)
				if not bestD or d < bestD then best, bestD = w, d end
			end
		end
	end)
	return best
end

local function TakeFrom(donor, building)
	local from = State.Get(donor.workplaceOid)
	from:UnassignWorker(donor.oid)
	donor:Dismissed()
	building:AssignWorker(donor)
	SayLeft(from, donor, string.format("taken on by %s %d (priority %d)", building.defName, building.oid, building:Priority()))
end

-- To another building of the same site, to stay for so many frames at least
local function Post(worker, building, stay)
	State.Get(worker.workplaceOid):UnassignWorker(worker.oid)
	building:AssignWorker(worker)
	worker.staysUntil = Spring.GetGameFrame() + stay
end

local function Idle(building)
	local n = 0
	for _ in pairs(building.idleWorkers) do n = n + 1 end
	return n
end

-- Where on a site the next one is wanted most, of the buildings with a place empty: where there is something to do and too few to do it, first if there is
-- nobody, and then the emptiest. nil if it has no places empty
local function NextPlace(works)
	local best, bestKey
	for i, building in ipairs(works:Workplaces()) do
		if building:Vacancies() > 0 then
			local short = building:Use() > Idle(building)
			local key = { short and 0 or 1, building.workerCount / building.maxWorkers, i }
			if not bestKey or key[1] < bestKey[1] or key[1] == bestKey[1] and (key[2] < bestKey[2] or key[2] == bestKey[2] and key[3] < bestKey[3]) then
				best, bestKey = building, key
			end
		end
	end
	return best
end

-- Is it too soon to move them on? (It is saved, so that a quick load does not undo a Fill now. A game can be loaded into one
-- whose frames are far behind: nobody stays longer than they could have been told to.)
local function Stays(worker, frame)
	local left = (worker.staysUntil or 0) - frame
	return left > 0 and left <= FILLED_STAY_FRAMES
end

-- Moves the folk of a site to where they are of use
local function Share(works)
	local places = works:Workplaces()
	if #places == 0 then return end
	if #places == 1 and places[1].oid == works.anchorOid then
		places[1].off = false -- (there is no switch for a building by itself)
		return
	end
	local frame = Spring.GetGameFrame()
	local function Movable(building)
		local list = {}
		for _, w in ipairs(FreeFolk(building)) do
			if EmptyHanded(w) and (building.off or not Stays(w, frame)) then list[#list + 1] = w end
		end
		return list
	end
	for _, building in ipairs(places) do
		for _, w in ipairs(building.off and Movable(building) or {}) do
			local to = NextPlace(works)
			if to then
				Post(w, to, STAY_FRAMES)
			else
				building:UnassignWorker(w.oid)
				w:Dismissed()
				SayLeft(building, w, "let go, as it is switched off, and the rest of the site is full")
			end
		end
	end
	local use = {}
	for _, building in ipairs(places) do use[building] = building.off and 0 or building:Use() end
	for _, to in ipairs(places) do
		local nobody = to.workerCount == 0
		while to:Vacancies() > 0 and use[to] > Idle(to) do
			local best, bestD
			for _, from in ipairs(places) do
				if from ~= to and (Idle(from) > use[from] or nobody and from.workerCount > 1) then
					for _, w in ipairs(Movable(from)) do
						-- (those there is no use for before the others, and then the nearest)
						local d = Distance2(w.unitID, to.unitID) + (Idle(from) > use[from] and 0 or 1e9)
						if not bestD or d < bestD then best, bestD = w, d end
					end
				end
			end
			if not best then break end
			Post(best, to, STAY_FRAMES)
			nobody = false
		end
	end
end

-- Sites that are hiring, the most important first: { { works =, count =, places = }, ... }. Of the same priority, the yard is last and the rest go by
-- how few of their places are filled, so one that has nobody is the first to get someone
local function Hiring()
	local vacancies = {}
	EachWorks(function(works)
		local count, places = works:Staff()
		if works.priority ~= 0 and count < places then
			vacancies[#vacancies + 1] = { works = works, fill = count / places, yard = works:Anchor().type == "yard" }
		end
	end)
	table.sort(vacancies, function(a, b)
		if a.works.priority ~= b.works.priority then return a.works.priority > b.works.priority end
		if a.yard ~= b.yard then return b.yard end
		if a.fill ~= b.fill then return a.fill < b.fill end
		return a.works.anchorOid < b.works.anchorOid
	end)
	return vacancies
end

local MOVES_PER_SWEEP = 2 -- how many a site that matters more draws from those that matter less, each time

local function Employ()
	EachWorks(function(works)
		if works.priority == 0 then
			for _, building in ipairs(works:Workplaces()) do Release(building) end
		end
	end)
	-- the folk of a part whose anchor is gone: nobody employs them any more
	State.ForEach(function(o)
		if o.worksOid and o.workerCount and o.workerCount > 0 and not GG.Sites.WorksOf(o) then Release(o) end
	end)
	-- people out of work first, to the most important sites
	local jobless = Jobless()
	while #jobless > 0 do
		local hiring = Hiring()[1] -- (again for each: who is the emptiest changes)
		local building = hiring and NextPlace(hiring.works)
		if not building then break end
		local best, bestD
		for i, w in ipairs(jobless) do
			local d = Distance2(w.unitID, building.unitID)
			if not bestD or d < bestD then best, bestD = i, d end
		end
		building:AssignWorker(table.remove(jobless, best))
	end
	-- then, with no one left out of work, the places still empty in the most important sites
	-- draw idle workers from those that matter less, a few at a time, so that the workforce
	-- follows the priorities without anything having to be switched off
	for _, hiring in ipairs(Hiring()) do
		for _ = 1, MOVES_PER_SWEEP do
			local building = NextPlace(hiring.works)
			local donor = building and Donor(building)
			if not donor then break end
			TakeFrom(donor, building)
		end
	end
end

-- What an anchor shows of its site changes with its parts
local told = {} -- told[works' oid] = text. Runtime only
local function TellAnchors()
	EachWorks(function(works)
		local places = works:Workplaces()
		local text = #places .. " " .. table.concat({ works:Staff() }, " ")
		if told[works.oid] ~= text then
			told[works.oid] = text
			local anchor = works:Anchor()
			if anchor then anchor:SendInfo() end
		end
	end)
end

-- One place in `building`, now. Returns true, or false and why
local function FillNow(building)
	if not building.AssignWorker or not building:TakesWorkers() then return false, "that building takes no workers" end
	if building.off then return false, "it is switched off" end
	if building.workerCount >= building.maxWorkers then return false, "it has all its workers" end
	-- from elsewhere on the site, if there is anyone with nothing in hand: best someone there is no use for
	local best, bestD
	for _, from in ipairs(GG.Sites.WorksOf(building):Workplaces()) do
		if from ~= building then
			local spare = Idle(from) > from:Use()
			for _, w in ipairs(FreeFolk(from)) do
				local d = Distance2(w.unitID, building.unitID) + (spare and 0 or 1e9)
				if EmptyHanded(w) and (not bestD or d < bestD) then best, bestD = w, d end
			end
		end
	end
	if best then
		Post(best, building, FILLED_STAY_FRAMES)
		return true
	end
	local count, places = GG.Sites.WorksOf(building):Staff()
	if count >= places then return false, "the whole site has all its workers" end -- (a farm: each of its fields has room for them all)
	local free, errands = Jobless()
	for _, w in ipairs(free) do
		local d = Distance2(w.unitID, building.unitID)
		if not bestD or d < bestD then best, bestD = w, d end
	end
	-- or, if no one is out of work, an idle worker from a site that matters less
	local donor = not best and Donor(building)
	if best then
		building:AssignWorker(best)
	elseif donor then
		best = donor
		TakeFrom(donor, building)
	elseif errands > 0 then
		return false, ("the %d jobless %s out on an errand just now; try again in a moment"):format(errands, errands == 1 and "is" or "are")
	else
		return false, "no one is free to take on (no one is jobless, and no building that matters less has an idle worker to spare)"
	end
	best.staysUntil = Spring.GetGameFrame() + FILLED_STAY_FRAMES
	return true
end

GG.Labour = { Jobless = Jobless, Employ = Employ, FillNow = FillNow, Share = Share }

-- From gui_info_panel.lua:  indprio <unitID> up | down | fill | switch
-- up and down are for the whole site, and fill and switch for that building of it
function gadget:RecvLuaMsg(msg, playerID)
	local unitID, action = msg:match("^indprio (%d+) (%a+)$")
	if not unitID then return false end
	local _, _, spectator = Spring.GetPlayerInfo(playerID, false)
	if spectator then return true end
	local building = State.GetByUnit(tonumber(unitID))
	if not (building and building.TakesWorkers and (building:TakesWorkers() or building:RunsSite())) then return true end
	local works = GG.Sites.WorksOf(building)
	if not works then return true end
	if not building:TakesWorkers() then -- (a farmhouse: no one works in it, but in one of its fields)
		if action == "switch" then return true end
		if action == "fill" then building = NextPlace(works) or works:Workplaces()[1] end
	end
	if action == "up" then
		building:SetPriority(works.priority + 1)
	elseif action == "down" then
		building:SetPriority(works.priority - 1)
		if works.priority == 0 then
			for _, place in ipairs(works:Workplaces()) do Release(place) end
		end
	elseif action == "switch" then
		if #works:Workplaces() < 2 and works.anchorOid == building.oid then return true end -- (one by itself has priority 0 for that)
		building.off = not building.off
		building:SendInfo()
		Share(works)
	elseif action == "fill" then
		local ok, why = FillNow(building)
		if not ok and Spring.SendMessageToPlayer then Spring.SendMessageToPlayer(playerID, "Fill now: " .. why) end
	end
	return true
end

function gadget:GameFrame(n)
	if n % EMPLOY_FRAMES == 0 then Employ() end
	if n % SHARE_FRAMES == 0 then
		EachWorks(Share)
		TellAnchors()
	end
end

function gadget:UnitDestroyed(unitID)
	baseSpeed[unitID] = nil
	factors[unitID] = nil
end


else
-- UNSYNCED
end
