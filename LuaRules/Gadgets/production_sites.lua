function gadget:GetInfo()
	return {
		name = "Composite sites",
		desc = "Parts that belong to an anchor building, chosen from its build menu and placed by rule",
		author = "Industry",
		date = "29 December 2026",
		license = "GNU GPL v2",
		layer = 0,
		enabled = true
	}
end

if (gadgetHandler:IsSyncedCode()) then
--SYNCED

--------------------------------------------------------------------------------
-- NOTE: named to load AFTER production.lua, whose Building classes it builds on.
--
-- A composite site is an anchor building with parts that belong to it: a mill and its chimney,
-- say. The anchor is an ordinary building with a unitdef flag, and the parts are real units
-- built by folk, as any building is. What is different:
--
--   * The parts are in the ANCHOR's build menu, but the YARD builds them, and the engine places
--     them as it does any building (its ghost and grid). An anchor has a yardmap, and a building
--     with a yardmap and build options is a factory to the engine, which queues what it is asked
--     for with no say in where: so the anchor has no build options. Instead the yard has the
--     parts as options (hidden from its own menu), and choosing one from the anchor's menu
--     (gui_site_parts.lua) selects the nearest yard, starts the engine's placement for it, and
--     tells us which anchor it was chosen from:
--         indanchor <anchor's unit ID>     (0 when done; or a marker's, for another in the same area: production_areas.lua)
--     The yard's build order then reaches cmd_deliver.lua, which makes the site through
--     SitePart.Begin, which checks the rules and refuses (the order is dropped) if it may not go
--     there. A part is its anchor's by that choice: there is no guessing which of two nearby
--     mills it joins.
--   * The part's rules are data in its customParams (partof, within: see siterules.lua), and one
--     function, SiteRules.Try, checks them, here when the site is placed.
--   * If the anchor is lost the parts stay where they are but stop working (SitePart.Working).
--     (A "demolish site" is for later.)
--
--   * An anchor can reserve ground round it (customParams.reserve, in squares) for its parts:
--     see RESERVED GROUND below.
--
-- THE SITE ITSELF is an object of its own, of class `works` (in the code a "site" is a building that is going up, so it has
-- another name there). Every place of work has one: it is made with the anchor and goes with it, and a building with no
-- parts is a works of one. It knows its parts, and it is asked how far off they may be and how many of each there
-- can be. The unitdefs say what those are to begin with (customParams within and max), and a works can have more.
--
--   building.worksOid   the works that a building is of, anchor or part. Once the anchor is gone it finds nothing
--   works               anchorOid
--                       parts       oids, in the order they were placed, planned ones too
--                       level       1 to begin with
--                       priority    how soon the labour pool fills its places (settlement.lua): 0 to 5. 0: no workers
--                       moreReach   squares further off that all its parts may be
--                       maxOf       [defName] = the most of that part, where it is not what the unitdef says
--     :Workplaces()   those of its buildings where folk can work now, the anchor first
--     :Staff()        how many work there in all, and how many places there are (not those of parts that are switched off).
--                     If the anchor has customParams.hands, no more places than that for the first of them, and
--                     customParams.morehands for each of the rest: a farm, all of whose folk can be in one field
--     :Anchor()  :Add(part)  :Count(defName)  :Rules(defName)  :Allow(reach, defName, max)
--   GG.Sites.WorksOf(building), GG.Sites.SameWorks(a, b)
--
-- To the UI: the rules params siteWithin<unitdef ID> and siteMax<unitdef ID> of the anchor, for parts whose rules are
-- not their unitdef's (gui_site_parts.lua).
--
-- Parts that are placed any other way (the dev spawn commands, a test) belong to the nearest
-- anchor of the right kind, if there is one in range; with none they are refused.
--------------------------------------------------------------------------------

local State = GG.State
local Building = State.classes.building
local SiteRules = VFS.Include("LuaRules/Includes/siterules.lua", nil, VFS.ZIP)
local FieldPlan = VFS.Include("LuaRules/Includes/fieldplan.lua", nil, VFS.ZIP)
local SQUARE = 16

-- WORKS
local Works = State.NewClass("works")
Works.level = 1
Works.moreReach = 0
Works.priority = 3
Works.Init = function(self)
	self.parts = {}
	self.maxOf = {}
end

local function WorksOf(building)
	return building and building.worksOid and State.Get(building.worksOid) or nil
end

-- (also true of two parts whose anchor is gone: they were of the same one)
local function SameWorks(a, b)
	return a.worksOid ~= nil and a.worksOid == b.worksOid
end

Works.Anchor = function(self)
	local anchor = State.Get(self.anchorOid)
	return anchor and anchor.unitID and anchor or nil
end

Works.Workplaces = function(self)
	local list = {}
	local function Take(building)
		if building and building:TakesWorkers() then list[#list + 1] = building end
	end
	Take(self:Anchor())
	for _, oid in ipairs(self.parts) do Take(State.Get(oid)) end
	return list
end

Works.Staff = function(self)
	local count, places, open = 0, 0, 0
	for _, building in ipairs(self:Workplaces()) do
		count = count + building.workerCount
		places = places + math.max(building.off and 0 or building.maxWorkers, building.workerCount)
		if not building.off then open = open + 1 end
	end
	local anchor = self:Anchor()
	local cp = anchor and UnitDefNames[anchor.defName].customParams
	if cp and cp.hands then
		places = math.max(math.min(places, open > 0 and cp.hands + (open - 1) * (cp.morehands or 0) or 0), count)
	end
	return count, places
end

Works.Add = function(self, part)
	part.worksOid = self.oid
	self.parts[#self.parts + 1] = part.oid
end

-- Made with a building, unless it is a part, or nobody's place of work (Building.hasWorks): manager_workers.lua
local function Found(building)
	local works = State.Create(Works)
	works.anchorOid = building.oid
	building.worksOid = works.oid
end

-- A building is gone: manager_workers.lua
local function Left(building)
	local works = WorksOf(building)
	if not works then return end
	if works.anchorOid == building.oid then
		State.Remove(works.oid)
		return
	end
	for i = #works.parts, 1, -1 do
		if works.parts[i] == building.oid then table.remove(works.parts, i) end
	end
end

local SitePart = State.NewClass("sitepart", Building)
SitePart.maxWorkers = 0
SitePart.hasWorks = false -- it joins its anchor's
SitePart.luaPlaced = true -- solid: the engine's builder must not build it as well

local lastRefusal
local function Refuse(reason)
	lastRefusal = reason
	Spring.Echo("[sites] can't place that here: " .. reason)
	return nil
end

local function DisplayName(ud)
	return (ud.tooltip and ud.tooltip ~= "") and ud.tooltip or ud.name
end

-- The rules for a part: its customParams, ready for SiteRules
local function RulesOf(defName)
	local ud = UnitDefNames[defName]
	local anchorDef = ud.customParams.partof and UnitDefNames[ud.customParams.partof]
	return SiteRules.FromParams(ud.customParams, anchorDef and DisplayName(anchorDef), DisplayName(ud), ud)
end

-- How many of a part there are, planned ones too
Works.Count = function(self, defName)
	local count = 0
	for _, oid in ipairs(self.parts) do
		local part = State.Get(oid)
		if part and part.defName == defName then count = count + 1 end
	end
	return count
end

-- The rules for a part here
Works.Rules = function(self, defName)
	local rules = RulesOf(defName)
	if rules.within then rules.within = rules.within + self.moreReach end
	rules.max = self.maxOf[defName] or rules.max
	return rules
end

-- What the UI has to know of them
Works.Tell = function(self)
	local anchor = self:Anchor()
	if not anchor or (self.moreReach == 0 and not next(self.maxOf)) then return end -- (as the unitdefs say)
	for id, ud in pairs(UnitDefs) do
		if ud.customParams and ud.customParams.partof == anchor.defName then
			local rules = self:Rules(ud.name)
			if rules.within then Spring.SetUnitRulesParam(anchor.unitID, "siteWithin" .. id, rules.within, { public = true }) end
			if rules.max then Spring.SetUnitRulesParam(anchor.unitID, "siteMax" .. id, rules.max, { public = true }) end
		end
	end
end

-- Lets it have parts `reach` squares further off than the unitdefs say, and, if defName is given, up to `max` of that part
Works.Allow = function(self, reach, defName, max)
	self.moreReach = reach or self.moreReach
	if defName then self.maxOf[defName] = max end
	self:Tell()
end

-- What SiteRules needs to know of this anchor and part besides where: how many of the part it
-- has (planned ones too) and how big each is
local function ContextOf(anchor, defName, facing, x, z)
	local anchorDef, partDef = UnitDefNames[anchor.defName], UnitDefNames[defName]
	return {
		count = WorksOf(anchor):Count(defName),
		anchorHalf = SiteRules.Half(anchorDef.xsize * 4, anchorDef.zsize * 4, anchor.facing), -- xsize is in 8-elmo squares
		partHalf = SiteRules.Half(partDef.xsize * 4, partDef.zsize * 4, facing),
		depths = SiteRules.Depths(Spring.GetGroundHeight, x, z, SiteRules.Half(partDef.xsize * 4, partDef.zsize * 4, facing)),
		-- (a part can go on ground that is barred to others, as its own site has kept some for it: but not on a road)
		onRoad = not partDef.customParams.corner and SiteRules.AnySquare(x, z, SiteRules.Half(partDef.xsize * 4, partDef.zsize * 4, facing), SQUARE, function(sx, sz)
			return GG.BuildingMask.BarredBy(sx, sz, "road ")
		end),
	}
end

-- Why a building may not stand here, when it is the water (the engine refuses, saying nothing of
-- why: cmd_deliver.lua asks). nil if the water is no reason.
local function WhyBlocked(defID, x, z, facing)
	local ud = UnitDefs[defID]
	local minDepth, maxDepth = SiteRules.WaterLimits(ud)
	if not (minDepth or maxDepth) then return nil end
	local depths = SiteRules.Depths(Spring.GetGroundHeight, x, z, SiteRules.Half(ud.xsize * 4, ud.zsize * 4, facing))
	return SiteRules.WaterReason(minDepth, maxDepth, depths)
end

-- The nearest finished anchor of the kind a part belongs to
local function NearestAnchor(partof, x, z)
	local best, bestD
	State.ForEach(function(o)
		if o.defName == partof and o.finished and o.unitID then
			local d = (o.xyz[1] - x) ^ 2 + (o.xyz[3] - z) ^ 2
			if not bestD or d < bestD then best, bestD = o, d end
		end
	end)
	return best
end

-- The anchor the player chose the part from (gui_site_parts.lua tells us before the yard's
-- build order, as the order itself says only which yard)
local chosenOid

-- The chosen anchor, if it is of the kind `partof` and has a unit: finished or not (a part may
-- be placed against an anchor still being built, if its class allows: SitePart.Begin does not,
-- and checks for itself)
local function Chosen(partof)
	local anchor = chosenOid and State.Get(chosenOid)
	if anchor and anchor.defName == partof and anchor.unitID then return anchor end
end

-- What an unsynced gadget can read: the chosen anchor's unit ID, 0 for none
-- siteArea: the oid of the area that a marker would go to, 0 if it has none, or FieldPlan.NO_MORE (production_areas.lua)
local chosenArea = 0
local function Publish(from)
	local anchor, area = from, nil
	if from and from.areaOid then -- a marker
		area = State.Get(from.areaOid)
		anchor = area and area:Anchor()
	elseif from and from.areas then
		area = from:InHand()
	end
	chosenOid = anchor and anchor.oid or nil
	chosenArea = area and area.oid or anchor and anchor.areas and FieldPlan.NO_MORE or 0
	Spring.SetGameRulesParam("siteAnchor", anchor and anchor.unitID or 0, { public = true })
	Spring.SetGameRulesParam("siteArea", chosenArea, { public = true })
end

-- The area for markers chosen from an anchor of this kind, as above, or nil
local function ChosenArea(partof)
	return Chosen(partof) and chosenArea ~= 0 and chosenArea or nil
end

function gadget:Initialize()
	Publish(nil)
end

function gadget:RecvLuaMsg(msg, playerID)
	local unitID = msg:match("^indanchor (%d+)$")
	if not unitID then return false end
	local _, _, spectator = Spring.GetPlayerInfo(playerID, false)
	if spectator then return true end
	Publish(State.GetByUnit(tonumber(unitID))) -- 0, or not a unit of ours: none
	return true
end

-- The anchor that a part placed here would belong to, or nil and why it may not go here. `anchorOid` is the building it was chosen from; without one it goes to the
-- nearest anchor of the right kind.
local function AnchorFor(defName, x, z, facing, anchorOid)
	local rules = RulesOf(defName)
	local chosen = Chosen(rules.partof)
	if chosen and not chosen.finished then chosen = nil end -- a part needs a finished anchor
	local anchor = anchorOid and State.Get(anchorOid) or chosen or NearestAnchor(rules.partof, x, z)
	if not anchor or anchor.defName ~= rules.partof or not anchor.unitID then
		return nil, "there is no " .. tostring(rules.anchorName) .. " for it to belong to"
	end
	rules = WorksOf(anchor):Rules(defName)
	local result = SiteRules.Try(rules, { anchor.xyz[1], anchor.xyz[3] }, x, z, SQUARE, ContextOf(anchor, defName, facing, x, z))
	if not result.ok then return nil, result.reason end
	return anchor
end

-- Places a part. Returns nil (and says why) if it may not go there
SitePart.Begin = function(cls, defName, x, y, z, facing, noBuild, anchorOid)
	if not x then return nil end
	defName = UnitDefs[defName] and UnitDefs[defName].name or defName -- (a unitdef ID, from the build order)
	local anchor, why = AnchorFor(defName, x, z, facing, anchorOid)
	if not anchor then return Refuse(why) end
	-- (its buildingMask is 0 so that it can go on the ground its anchor reserves: which lets it on
	-- a field too, and the field is the field's)
	local ud = UnitDefNames[defName]
	local half = SiteRules.Half(ud.xsize * 4, ud.zsize * 4, facing)
	if SiteRules.AnySquare(x, z, half, SQUARE, function(sx, sz) return math.floor(GG.BuildingMask.Get(sx, sz) / 2) % 2 == 1 end) then
		return Refuse("it can't go on a field")
	end
	if GG.ClayPits and GG.ClayPits.InWay(x, z, half) then return Refuse("they dig for clay there") end
	local part = Building.Begin(cls, defName, x, y, z, facing, noBuild)
	if part then WorksOf(anchor):Add(part) end
	return part
end

-- The building this is a part of, while there is one
SitePart.Anchor = function(self)
	local works = WorksOf(self)
	return works and works:Anchor()
end

-- The widget counts a part's anchor's parts to show the same refusals as we give
SitePart.SendInfo = function(self)
	Building.SendInfo(self)
	local anchor = self:Anchor()
	if self.unitID and anchor then
		Spring.SetUnitRulesParam(self.unitID, "anchorUnit", anchor.unitID, { public = true })
	end
end

-- A part works while its anchor stands
SitePart.Working = function(self)
	return self.finished and self:Anchor() ~= nil
end

SitePart.InfoLines = function(self)
	local lines = Building.InfoLines(self)
	if self.finished and not self:Anchor() then
		lines[#lines + 1] = "idle: its " .. tostring(RulesOf(self.defName).anchorName) .. " is gone"
	end
	return lines
end

-- WORKPART
-- A part that makes something (a saw pit): a producer, with its own folk and its own stores (see
-- production.lua for its customParams), as well as a part.
local Producer = State.classes.producer
local WorkPart = State.NewClass("workpart", Producer)
WorkPart.hasWorks = false
WorkPart.Anchor = SitePart.Anchor
WorkPart.Working = SitePart.Working

WorkPart.Begin = function(cls, defName, ...)
	local part = SitePart.Begin(cls, defName, ...)
	if part then
		part:SetPlaces()
		part.recipe = table.unserialize(UnitDefNames[part.defName].customParams.recipe)
		part:SendInfo() -- (now that it has one)
	end
	return part
end

WorkPart.SendInfo = SitePart.SendInfo

WorkPart.InfoLines = function(self)
	local lines = Producer.InfoLines(self)
	if self.finished and not self:Anchor() then
		lines[#lines + 1] = "idle: its " .. tostring(RulesOf(self.defName).anchorName) .. " is gone"
	end
	return lines
end

-- What another site's anchor makes, or has in its stores, is for its own parts
WorkPart.CanFetchFrom = function(self, source, goods)
	if source.TakesFrom then return SameWorks(source, self) end
	return source.defName ~= UnitDefNames[self.defName].customParams.partof or SameWorks(source, self)
end

WorkPart.TakesWorkers = function(self)
	return self:Anchor() ~= nil and Producer.TakesWorkers(self)
end

WorkPart.Tick = function(self)
	if self:Working() then
		Producer.Tick(self)
	elseif self.finished then
		self:ShowWorking(false) -- (its anchor may have gone in the middle of the work)
	end
end

-- STOREPART
-- A part that holds goods for the rest of its site (a stack of logs, a shed for timber), over and above
-- what the buildings that make them have room for: customParams.stores says what and how much. Nobody
-- works there. The folk of its anchor and of the anchor's other parts bring what they have no room for,
-- before they think of a warehouse (FindStore in production.lua), and any building that may use the
-- site's goods can fetch from it, the yard too.
local StorePart = State.NewClass("storepart", SitePart)

StorePart.Offers = function(self, goods)
	return self.finished and self:Capacity(goods) > 0 -- (even if its anchor is gone: so that it can be emptied)
end

-- Will it take goods from this building? Only from its own site, while there is one
StorePart.TakesFrom = function(self, building)
	return self:Anchor() ~= nil and SameWorks(building, self)
end

StorePart.InfoLines = function(self)
	local lines = {}
	for _, line in ipairs(Building.InfoLines(self)) do
		if not line:find("^workers ") then lines[#lines + 1] = line end
	end
	if self.finished then
		for _, goods in ipairs(GG.Goods.List()) do
			if self:Capacity(goods) > 0 then
				lines[#lines + 1] = "room for " .. self:Capacity(goods) .. " " .. GG.Goods.Name(goods):lower()
			end
		end
		if not self:Anchor() then
			lines[#lines + 1] = "nothing more comes in: its " .. tostring(RulesOf(self.defName).anchorName) .. " is gone"
		end
	end
	return lines
end

-- RESERVED GROUND
-- An anchor may keep ground round it clear (customParams.reserve: how many squares beyond its
-- footprint), so that parts that have to touch it have somewhere to go. Nothing ordinary can be
-- built there (api_building_mask.lua); a part has buildingMask 0, like a field's posts, and can.
-- The claims are derived from the anchors, never saved: this makes them again after a load, and
-- lets go of those of anchors that have gone.
local reserved = {} -- reserved[oid] = what the claim was made for
local function ReserveName(oid) return "site " .. oid end

local function ReserveSquares(anchor, margin)
	local ud = UnitDefNames[anchor.defName]
	local x, z = anchor.xyz[1], anchor.xyz[3]
	local half = SiteRules.Half(ud.xsize * 4, ud.zsize * 4, anchor.facing)
	local hx, hz = half[1], half[2]
	local x0, x1 = math.floor((x - hx) / SQUARE) - margin, math.ceil((x + hx) / SQUARE) - 1 + margin
	local z0, z1 = math.floor((z - hz) / SQUARE) - margin, math.ceil((z + hz) / SQUARE) - 1 + margin
	local xs, zs = {}, {}
	for sx = x0, x1 do
		for sz = z0, z1 do
			xs[#xs + 1], zs[#zs + 1] = sx, sz
		end
	end
	return xs, zs, table.concat({ x0, x1, z0, z1 }, ",")
end

local function SweepReserved()
	local seen = {}
	State.ForEach(function(o)
		local ud = o.defName and o.unitID and UnitDefNames[o.defName]
		local margin = ud and tonumber(ud.customParams.reserve)
		if margin then
			seen[o.oid] = true
			local xs, zs, key = ReserveSquares(o, margin)
			if reserved[o.oid] ~= key then
				reserved[o.oid] = key
				GG.BuildingMask.Claim(ReserveName(o.oid), xs, zs, { bars = { "normal" } })
			end
		end
	end)
	for oid in pairs(reserved) do
		if not seen[oid] then
			reserved[oid] = nil
			GG.BuildingMask.Release(ReserveName(oid))
		end
	end
end

function gadget:GameFrame(frame)
	if frame % 30 == 0 then SweepReserved() end
end

GG.SiteRules = SiteRules
GG.Sites = {
	Sweep = SweepReserved, Chosen = Chosen, ChosenArea = ChosenArea, WhyBlocked = WhyBlocked, AnchorFor = AnchorFor,
	Found = Found, Left = Left, WorksOf = WorksOf, SameWorks = SameWorks,
	Afresh = function() -- after a load: the units are new, and know nothing (game_saveload.lua)
		State.ForEach(function(o) if o.type == "works" then o:Tell() end end)
	end,
}

else
-- UNSYNCED
end
