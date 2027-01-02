function gadget:GetInfo()
	return {
		name = "Fields",
		desc = "Fields of any shape: a gate and posts, built by folk, with furrows inside",
		author = "FLOZi",
		date = "25 December 2026",
		license = "GNU GPL v2",
		layer = 2,
		enabled = true
	}
end

if (gadgetHandler:IsSyncedCode()) then
--SYNCED

--------------------------------------------------------------------------------
-- NOTE: this file is named to load AFTER manager_workers.lua, whose classes it extends
-- (gadgets load in file name order).
--
-- A field is a part of a farm: its gate is chosen from the menu of a laithe house (customParams.partof, within and max, as the
-- parts of any site: production_sites.lua). The farm takes on the folk, and has them in the fields where there is something to do:
-- PostField.Use, and Share in settlement.lua. All of them can be in one field. A gate that the dev commands or a test make where there is no farm is a place of work
-- by itself; the yard is not to build one.
--
-- Place a gate, then posts. The gate is the field's object and its first corner; each
-- post is another corner. Once everything placed is built, and there are at least three
-- corners, the field forms: it gets an outline and furrows (LuaRules/Includes/fieldshape.lua).
--
-- * A corner's place in the outline is settled when it is placed, not when it is built,
--   so the shape does not depend on which builder finishes first.
-- * More posts can be added while the field is fallow: when it first forms, and for
--   FALLOW_TICKS after each harvest. It stays fallow, with its old outline, until every
--   post it is waiting for is built, and for as long as the player has a post to place.
-- * Posts are in the gate's build menu, as the parts of a composite site are in their anchor's
--   (customParams.partof: see production_sites.lua, though a post is not a sitepart), and join
--   the field of the gate they were chosen from. Placed any other way (the dev commands, a
--   test) a post joins the latest field that has not formed yet, or else the nearest fallow
--   one. It is refused if it would make the field overlap another: see
--   LuaRules/Includes/fieldplan.lua. gui_fields.lua shows this before it is placed.
-- * Neighbouring fields can share a post: "placing" a post on one that is there already adds
--   that one to the field.
-- * A post can be taken away while every field it belongs to is fallow (the Remove button:
--   cmd_remove.lua). Its timber is lost.
--
-- Sowing and harvesting are done on foot, at a walk. A worker claims a furrow, goes to its
-- nearer end and walks it (CMD_WORK), then claims the next: the nearest one left in the
-- same patch of ground, or else the nearest anywhere in the field. When there are none
-- left it goes back to the gate. Work done is kept in the furrow, so a worker who dies or
-- is called away leaves a part-worked furrow for the next. The wheat goes straight into
-- the field's store as it is cut; if that is full, the harvest waits for it to be fetched.
--
-- The furrows are laid when the field forms, and again before each sowing in case something
-- has been built there. Furrows that can't be walked to from the gate are left out, and
-- one that a worker gets stuck on the way to is skipped until the next sowing.
--
-- A furrow (see fieldshape.lua) also has:
--   patch      from FieldShape.MarkPatches
--   done       elmos worked so far, from x1, z1
--   workerOid  who claimed it. Only counts while that worker says the same: see ClaimedBy
--   skipped    given up on until the next sowing
--
-- Nothing can be built on a formed field, fallow or not, but its posts. The engine sees to
-- that: each map square a field covers is given a building mask that ordinary buildings
-- (buildingMask 1, the default) don't match, so they show as blocked there.
--
-- Round a formed field is a fence (LuaRules/Includes/fence.lua). It is only for show, but
-- folk with business in the field go in and out by the gate, and round the outside to get to
-- it: see THE GATE. Anyone else who happens to be passing walks straight through.
--
-- Fields that hold oids:
--   postfield  posts[i]      the corners in order round the field, itself included
--              furrows[i].workerOid
--   fieldpost  fieldOids[i]  the fields this post is a corner of
--------------------------------------------------------------------------------

local State = GG.State
local Building = State.classes.building
local Field = State.classes.field
local FieldShape = VFS.Include("LuaRules/Includes/fieldshape.lua", nil, VFS.ZIP)
local FieldPlan = VFS.Include("LuaRules/Includes/fieldplan.lua", nil, VFS.ZIP)

local Fence = VFS.Include("LuaRules/Includes/fence.lua", nil, VFS.ZIP)
local Stooks = VFS.Include("LuaRules/Includes/stooks.lua", nil, VFS.ZIP) -- (only for show)

local Task = GG.Task

local CMD_WORK = GG.CustomCommands.GetCmdID("CMD_WORK")

local GRID = 16 -- elmos: a 1x1 footprint
local FALLOW, SOWING, GROWING, HARVESTING = 0, 1, 2, 3 -- Field.state
local FARM_HANDS = 8 -- how many can work in a field that belongs to a farm
local FALLOW_TICKS = 180 -- a minute, at a tick every 10 frames. TODO: seasons should decide this
local PLACING_GRACE = 30 -- ticks left at least, once the player has put the post tool away
local ELMOS_PER_WHEAT = 16 -- of furrow, so a 16x16 elmo square gives one, as in the square fields
local FEATURE_CLEARANCE = 8 -- elmos left unworked around a tree or rock: half a row
local VERGE, VERGE_OUTSIDE = 24, 14 -- elmos of scrubby ground inside the fence, and outside it
local MAX_SCRUB_DEPTH = 5 -- none in water deeper than this: it stops where the fence does
-- Patches of it where furrows stop short inside the field: how far from the fence, and apart
local RAGGED_AWAY, RAGGED_APART = 14, 20
-- The trodden patch in the gateway, in elmos: along the fence, into the field, and outside it
-- (gateway.png is drawn for these proportions)
local GATEWAY_WIDTH, GATEWAY_DEPTH, GATEWAY_OUTSIDE = 100, 52, 10
local MIN_NORMAL_Y = math.cos(math.rad(20)) -- ground steeper than this is not worked


-- Walking furrows, in elmos
-- A worker on a furrow is always sent to a point on it LEAD_DIST ahead, moved on at every
-- check, rather than straight to the far end: that keeps pulling it back onto the row.
-- Shorter holds the row more tightly, but it has to be well over what folk walk between
-- checks (about 9: 15 frames at 0.6) or they will arrive and stop each time.
local LEAD_DIST = 48
local GOAL_RADIUS = 4
local ARRIVE_DIST = 8 -- near enough to the start of a furrow to begin on it
local NEARLY_DIST, NEARLY_FRAMES = 16, 45 -- or this near for this long (someone is in the way)
local END_DIST = 12 -- near enough to the far end to call it done
local MAX_STRAY = 12 -- further than this to the side of a furrow is not working it
local STUCK_DIST, STUCK_FRAMES = 16, 300 -- not getting further than this in ten seconds

-- Going through the gate, in elmos
local GATE_AWAY = 20 -- they go to this far in front of the middle of it, then this far behind
local GATE_CLEAR = 12 -- past it by this much is through it
local GATE_LANE = 10 -- within this of its middle, to the side, is lined up to go through
local GATE_AHEAD = 44 -- and if no further than this from it, need not stop in front first
local ROUND_CORNERS = 20 -- how far from the corners of a field to go round it
local GATE_STUCK_FRAMES = 300 -- if they get nowhere for this long, they stop trying to use it

-- To the centre of a grid square, as the engine does for a 1x1 building or a 3x3 one
local function Snap(x)
	return math.floor(x / GRID) * GRID + GRID / 2
end

-- Roads (cmd_roads.lua) claim their squares on the building mask as "road <id>": fields, and their furrows, are kept off them
local function RoadAt(sx, sz)
	return GG.BuildingMask.BarredBy(sx, sz, "road ")
end

local roadSaid = {} -- roadSaid[oid] = how many posts it had when it was last said that a road stops it. Runtime only

local function Refuse(reason)
	Spring.Echo("[fields] can't place that post: " .. reason)
	return nil
end

local function Remove(list, value)
	for i = #list, 1, -1 do
		if list[i] == value then table.remove(list, i) end
	end
end


-- POSTFIELD
-- A field with corners. The object is the gate.
local PostField = State.NewClass("postfield", Field)
PostField.luaPlaced = true
PostField.hasWorks = false -- it joins its farm's: see Begin
PostField.formed = false
PostField.fallowTicks = 0 -- how long it has been fallow
PostField.unreachable = 0 -- how many furrows were left out as there is no way to them
PostField.sheaf = 0 -- cut, but not yet a whole unit of wheat (or no room for it)
PostField.Init = function(self)
	self.posts = {}
	self.outline = {} -- {x, z} all round it, once formed: the posts, and both ends of the gate
	self.furrows = {} -- see fieldshape.lua
	self.verge = {} -- the ground along the fence: see FieldShape.Verge
	self.ragged = {} -- where furrows stop inside the field: see FieldShape.RaggedEdges
end

PostField.Begin = function(cls, defName, x, y, z, facing, noBuild)
	if x then x, z = Snap(x), Snap(z) end
	local farm, why = nil, nil
	if x then
		if type(defName) ~= "string" then defName = UnitDefs[defName].name end
		farm, why = GG.Sites.AnchorFor(defName, x, z, facing)
		if not farm and not noBuild then
			Spring.Echo("[fields] can't place that gate: " .. why)
			return nil
		end
	end
	local field = Field.Begin(cls, defName, x, y, z, facing, noBuild)
	if field then
		field.posts[1] = field.oid
		if farm then
			GG.Sites.WorksOf(farm):Add(field)
			field.maxWorkers = FARM_HANDS
		else
			GG.Sites.Found(field)
		end
		field:SendInfo() -- (now that it has one)
	end
	return field
end

-- The farm that it is a field of, or nil
PostField.Farm = function(self)
	local works = GG.Sites.WorksOf(self)
	local anchor = works and works:Anchor()
	return anchor ~= self and anchor or nil
end

PostField.SendInfo = function(self)
	Field.SendInfo(self)
	local farm = self:Farm()
	if self.unitID and farm then Spring.SetUnitRulesParam(self.unitID, "anchorUnit", farm.unitID, { public = true }) end
end

PostField.TakesWorkers = function(self)
	return GG.Sites.WorksOf(self) ~= nil and Field.TakesWorkers(self)
end

-- Is there anyone to work it? Wherever on the farm they are now: they come when there is something to do
PostField.HasHands = function(self)
	local works = GG.Sites.WorksOf(self)
	return works ~= nil and not self.off and (works:Staff()) > 0
end

-- The corners placed so far (built or not), in order
PostField.Corners = function(self)
	local corners = {}
	for i, oid in ipairs(self.posts) do
		local xyz = State.Get(oid).xyz
		corners[i] = { x = xyz[1], z = xyz[3], gate = oid == self.oid or nil }
	end
	return corners
end

-- Is every corner placed so far built?
PostField.AllBuilt = function(self)
	for _, oid in ipairs(self.posts) do
		if not State.Get(oid).finished then return false end
	end
	return true
end

PostField.CanChange = function(self)
	return not self.formed or self.state == FALLOW
end

-- Where in self.posts a corner at x, z would go, or nil if it does not fit
PostField.IndexFor = function(self, x, z)
	local _, index = FieldPlan.Insert(self:Corners(), x, z)
	return index
end

PostField.AddPost = function(self, post)
	local index = self:IndexFor(post.xyz[1], post.xyz[3])
	if not index then return false end
	table.insert(self.posts, index, post.oid)
	table.insert(post.fieldOids, self.oid)
	post:SendInfo() -- (it says which gate it belongs to)
	self:TryForm()
	return true
end

-- Is there a post at x, z in the outline as it stands?
PostField.HasCorner = function(self, x, z)
	for _, c in ipairs(self.outline) do
		if c.x == x and c.z == z then return true end
	end
	return false
end

-- A post is gone. The field re-forms without it if it still can.
PostField.RemovePost = function(self, postOid)
	local xyz = State.Get(postOid).xyz
	-- One that was still to be added to a formed field: that stays as it is, even if there are
	-- others it is waiting for
	local keep = self.formed and not self:HasCorner(xyz[1], xyz[3])
	Remove(self.posts, postOid)
	-- Leaving out a corner can make edges cross. If so, go round again from the gate; a
	-- post that no longer fits anywhere is left standing on its own.
	if #self.posts >= 3 and not FieldPlan.Shape(self:Corners()) then
		local old = self.posts
		keep = false
		self.posts = {}
		for _, oid in ipairs(old) do
			local post = State.Get(oid)
			local index = self:IndexFor(post.xyz[1], post.xyz[3])
			if index then
				table.insert(self.posts, index, oid)
			elseif post.fieldOids then
				Remove(post.fieldOids, self.oid)
				post:SendInfo()
			end
		end
	end
	if self.formed and not keep then
		self.formed = false
		self.outline, self.furrows, self.verge, self.ragged = {}, {}, {}, {}
		self.stores.wheat = nil
	end
	if not self:TryForm() and not keep then -- no longer a field: whatever was growing is lost
		self.state, self.yield, self.growth = FALLOW, 0, 0
		self:Protect()
		self.infoKey = nil -- (so that the crop bar comes back when it forms again)
		self:SendInfo()
	end
end

-- Not under water, nor too steep
local function IsFarmland(x, z)
	if Spring.GetGroundHeight(x, z) < 0 then return false end
	local _, normalY = Spring.GetGroundNormal(x, z)
	return normalY >= MIN_NORMAL_Y
end

-- Returns function(x, z) -> can this spot, in a field with this outline, be worked?
local function MakeUsable(outline)
	-- What is in the way, as rectangles, sorted into BIN-elmo squares of the map so that each
	-- spot need only be tested against what is near it (there may be a wood in the field)
	local BIN = 64
	local bins = {}
	local function Key(bx, bz) return (bx + 64) * 4096 + bz + 64 end
	local function Add(x, z, halfX, halfZ)
		local rect = { x = x, z = z, halfX = halfX, halfZ = halfZ }
		for bx = math.floor((x - halfX) / BIN), math.floor((x + halfX) / BIN) do
			for bz = math.floor((z - halfZ) / BIN), math.floor((z + halfZ) / BIN) do
				local key = Key(bx, bz)
				bins[key] = bins[key] or {}
				table.insert(bins[key], rect)
			end
		end
	end

	-- Buildings by their footprints, not the engine's blocking map: some don't block (a yard)
	State.ForEach(function(obj)
		if obj.workers and obj.type ~= "fieldpost" then -- (gates too: they need room to swing)
			local ud = UnitDefNames[obj.defName]
			local halfX, halfZ = ud.xsize * 4, ud.zsize * 4
			if (tonumber(obj.facing) or 0) % 2 == 1 then halfX, halfZ = halfZ, halfX end
			Add(obj.xyz[1], obj.xyz[3], halfX, halfZ)
		end
	end)

	-- Trees and rocks, with some room around them. Features that don't block are ploughed over.
	local xMin, xMax, zMin, zMax = math.huge, -math.huge, math.huge, -math.huge
	for _, c in ipairs(outline) do
		xMin, xMax = math.min(xMin, c.x), math.max(xMax, c.x)
		zMin, zMax = math.min(zMin, c.z), math.max(zMax, c.z)
	end
	for _, featureID in ipairs(Spring.GetFeaturesInRectangle(xMin - BIN, zMin - BIN, xMax + BIN, zMax + BIN)) do
		if Spring.GetFeatureBlocking(featureID) then
			local fd = FeatureDefs[Spring.GetFeatureDefID(featureID)]
			local x, _, z = Spring.GetFeaturePosition(featureID)
			local half = math.max(fd.xsize, fd.zsize) * 4 + FEATURE_CLEARANCE -- whichever way it faces
			Add(x, z, half, half)
		end
	end

	return function(x, z)
		if not IsFarmland(x, z) then return false end
		-- a road on the square (a field is not formed over one, but one may have been laid since: see TryForm)
		if RoadAt(math.floor(x / GG.BuildingMask.SQUARE), math.floor(z / GG.BuildingMask.SQUARE)) then return false end
		if Spring.GetGroundBlocked(x, z) == "feature" then return false end
		for _, r in ipairs(bins[Key(math.floor(x / BIN), math.floor(z / BIN))] or {}) do
			if math.abs(x - r.x) < r.halfX and math.abs(z - r.z) < r.halfZ then return false end
		end
		return true
	end
end

local folkDefID = UnitDefNames["folk_male"].id
local function Walkable(x, z)
	return x >= 0 and z >= 0 and x < Game.mapSizeX and z < Game.mapSizeZ
		and Spring.TestMoveOrder(folkDefID, x, Spring.GetGroundHeight(x, z), z)
end

-- Fills the outline with fresh furrows, leaving out any there is no way to
PostField.LayFurrows = function(self)
	local all = FieldShape.Furrows(self.outline, { usable = MakeUsable(self.outline) })
	FieldShape.MarkPatches(all)
	local reached = FieldShape.ReachablePatches(all, self.xyz[1], self.xyz[3], Walkable)
	self.furrows = {}
	self.stooked = nil -- (nothing has been cut on these: stooks.lua)
	local length = 0
	for _, furrow in ipairs(all) do
		if reached[furrow.patch] then
			furrow.done = 0
			self.furrows[#self.furrows + 1] = furrow
			length = length + furrow.length
		end
	end
	self.unreachable = #all - #self.furrows
	-- only for show: it is drawn under the furrows, so it is seen where they don't reach
	self.verge = FieldShape.Verge(self.outline, VERGE, VERGE_OUTSIDE, function(x, z)
		return Spring.GetGroundHeight(x, z) >= -MAX_SCRUB_DEPTH
	end)
	self.ragged = FieldShape.RaggedEdges(self.outline, self.furrows, RAGGED_AWAY, RAGGED_APART, function(x, z)
		return (x - self.xyz[1]) ^ 2 + (z - self.xyz[3]) ^ 2 < GATEWAY_DEPTH ^ 2 -- the gateway has its own
			or Spring.GetGroundHeight(x, z) < -MAX_SCRUB_DEPTH
	end)
	self.stores.wheat = math.floor(length / ELMOS_PER_WHEAT)
	return length
end

PostField.TryForm = function(self)
	if #self.posts < 3 or not self:AllBuilt() then return false end
	local outline, gateAt = FieldPlan.Shape(self:Corners())
	if not outline then return false end
	if FieldPlan.CoversRoad(outline, RoadAt) then
		-- (a road was laid over ground that posts were waiting on: roads may cross unformed fields, whose posts claim nothing)
		if roadSaid[self.oid] ~= #self.posts then
			roadSaid[self.oid] = #self.posts
			Spring.Echo("[fields] field " .. self.oid .. ": not formed, " .. FieldPlan.ON_ROAD)
		end
		return false
	end
	self.outline = outline
	-- which way is out through the gate, as an angle from +z towards +x
	local a, b = outline[gateAt], outline[gateAt + 1]
	local outX, outZ = (a.z - b.z) / 32, (b.x - a.x) / 32
	if FieldShape.Contains(outline, self.xyz[1] + outX, self.xyz[3] + outZ) then
		outX, outZ = -outX, -outZ
	end
	self.heading = math.atan2(outX, outZ)
	local length = self:LayFurrows()
	self.formed = true
	if self.state ~= FALLOW then
		-- It changed shape with a crop in it (a post was lost). Keep what was standing, as far
		-- as it still fits, by calling the first furrows worked and the rest not.
		self.yield = math.min(self.yield, length / ELMOS_PER_WHEAT)
		local worked = self.yield * ELMOS_PER_WHEAT
		if self.state == HARVESTING then worked = length - worked end
		for _, furrow in ipairs(self.furrows) do
			furrow.done = math.min(furrow.length, worked)
			worked = worked - furrow.done
		end
	end
	self.fallowTicks = 0 -- time to add another post, if it is fallow
	self:Protect(true)
	Spring.Echo("[fields] field " .. self.oid .. ": " .. #self.posts .. " corners, " .. #self.furrows .. " furrows"
		.. (self.unreachable > 0 and (", " .. self.unreachable .. " more out of reach") or ""))
	return true
end

-- A whole crop, already sown and this far grown (%): for the town that is there at the start (game_setup.lua)
PostField.StartCrop = function(self, growth)
	if not self.formed then return false end
	local length = self:LayFurrows()
	for _, furrow in ipairs(self.furrows) do furrow.done = furrow.length end
	self.yield = length / ELMOS_PER_WHEAT
	self.growth = growth
	self.state = GROWING
	return true
end

PostField.Plan = function(self)
	return { oid = self.oid, kind = "field", formed = self.formed, open = self:CanChange(),
		corners = self:Corners(), outline = self.outline }
end

-- Every field, as fieldplan.lua wants them, and whatever else is laid out like one: anything
-- with a Plan method (coppices: production_woodland.lua)
local function Plans()
	local plans = {}
	State.ForEach(function(obj) -- (goes up in oid order)
		if obj.Plan then plans[#plans + 1] = obj:Plan() end
	end)
	return plans
end
GG.FieldPlans = Plans

-- The field whose gate the player is choosing posts from, if any (production_sites.lua)
local function Chosen()
	return GG.Sites and GG.Sites.Chosen("field_gate")
end

-- What would come of a post at x, z: see FieldPlan.Try
local function Try(x, z, joining)
	local chosen = Chosen()
	return FieldPlan.Try(Plans(), x, z, joining, chosen and chosen.oid, "field", RoadAt)
end

-- Tells gui_fields.lua about any field whose plan has changed.
-- Runtime only: sentPlans[oid] = what was last sent, as text
local sentPlans = {}
local function SendPlans()
	local function Text(points)
		local t = {}
		for i, p in ipairs(points) do t[i] = p.x .. " " .. p.z .. (p.gate and " g" or " p") end
		return table.concat(t, " ")
	end
	local present = {}
	for _, plan in ipairs(Plans()) do
		local formed, open = plan.formed and 1 or 0, plan.open and 1 or 0
		local corners, outline = Text(plan.corners), Text(plan.outline)
		local gateID = State.UnitOf(plan.anchorOid or plan.oid) or 0
		local text = table.concat({ formed, open, corners, outline, gateID }, "|") -- (its kind never changes)
		present[plan.oid] = true
		if sentPlans[plan.oid] ~= text then
			sentPlans[plan.oid] = text
			SendToUnsynced("FieldPlan", plan.oid, formed, open, corners, outline, gateID, plan.kind)
		end
	end
	for oid in pairs(sentPlans) do
		if not present[oid] then
			sentPlans[oid] = nil
			SendToUnsynced("FieldPlanGone", oid)
		end
	end
end

-- KEEPING BUILDINGS OFF
-- Each field claims the map squares it covers (api_building_mask.lua): no ordinary building can go
-- there. A unit whose buildingMask is 0 can go anywhere: posts. (Something with 2 could be built
-- only on fields.)
local FIELD_CLAIM = { bars = { "normal" }, gives = { "field" } }

-- covered[oid] = the outline that field's claim was made for. Runtime only, and not reset by
-- loading a game
local covered = {}

local function ClaimName(oid) return "field " .. oid end

local function Uncover(oid)
	covered[oid] = nil
	GG.BuildingMask.Release(ClaimName(oid))
end

-- Keeps buildings off the field as it is now (or lets them back, if it has no outline), and
-- fences it. justFormed: the fence goes up bit by bit; otherwise (after a load) all at once
PostField.Protect = function(self, justFormed)
	if covered[self.oid] == self.outline then return end
	covered[self.oid] = self.outline
	local xs, zs = FieldShape.Squares(self.outline, GG.BuildingMask.SQUARE)
	GG.BuildingMask.Claim(ClaimName(self.oid), xs, zs, FIELD_CLAIM)
	Fence.Set(self.oid, self.outline, self:GateEdge(), justFormed)
	self:FaceOut()
end

-- Which edge of the outline is the gate: the index of the corner it starts from
PostField.GateEdge = function(self)
	for i, a in ipairs(self.outline) do
		local b = self.outline[i % #self.outline + 1]
		if math.abs((a.x + b.x) / 2 - self.xyz[1]) < 0.1 and math.abs((a.z + b.z) / 2 - self.xyz[3]) < 0.1 then
			return i
		end
	end
	return nil
end

-- Turns the gate to lie along its piece of the boundary, facing out of the field. (Only how
-- it looks: see Scripts/Field_Gate.lua.) Called when the outline changes, and after a load.
PostField.FaceOut = function(self)
	local env = Spring.UnitScript.GetScriptEnv(self.unitID)
	if self.formed and self.heading and env and env.FaceOut then
		Spring.UnitScript.CallAsUnit(self.unitID, env.FaceOut, self.heading)
	end
end

PostField.OnBuilt = function(self)
	self:TryForm()
end

-- DRAWING: tells gfx_fields.lua what the field looks like
-- Runtime only: shown[oid] = {furrows, state, growth}, as last sent. The furrows table is
-- compared by identity, so a field that has been laid afresh, or loaded, is sent again.
local shown = {}
local function Corners8(c)
	return string.format("%.1f %.1f %.1f %.1f %.1f %.1f %.1f %.1f", c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8])
end
local GROWTH_STEP = 5 -- how often to redraw a growing field, in %

-- The part of the furrow that has been worked, which end of its strip that is measured
-- from (1 the start, 0 the end: workers can begin at either), and whether it was skipped
local function Progress(furrow)
	local s = furrow.strip
	local fromStart = (furrow.x2 - furrow.x1) * (s[3] - s[1]) + (furrow.z2 - furrow.z1) * (s[4] - s[2]) >= 0
	-- The strip goes on past both ends of the furrow, to the fence: it is where they have got to on the strip that counts
	local part = 0
	if furrow.done >= furrow.length then
		part = 1
	elseif furrow.done > 0 then
		local ax, az, bx, bz = (s[1] + s[7]) / 2, (s[2] + s[8]) / 2, (s[3] + s[5]) / 2, (s[4] + s[6]) / 2
		if not fromStart then ax, az, bx, bz = bx, bz, ax, az end
		local long2 = (bx - ax) ^ 2 + (bz - az) ^ 2
		local t = furrow.done / furrow.length
		local x, z = furrow.x1 + (furrow.x2 - furrow.x1) * t, furrow.z1 + (furrow.z2 - furrow.z1) * t
		if long2 > 1 then part = math.max(math.min(((x - ax) * (bx - ax) + (z - az) * (bz - az)) / long2, 1), 0) end
	end
	return part, fromStart and 1 or 0, furrow.skipped and 1 or 0
end

PostField.Show = function(self)
	local last = shown[self.oid]
	local growth = math.min(math.floor(self.growth / GROWTH_STEP) * GROWTH_STEP, 100)
	if not last or last.furrows ~= self.furrows or last.state ~= self.state then
		local lines = {}
		for i, furrow in ipairs(self.furrows) do
			local s = furrow.strip
			lines[i] = string.format("%.1f %.1f %.1f %.1f %.1f %.1f %.1f %.1f %.3f %d %d",
				s[1], s[2], s[3], s[4], s[5], s[6], s[7], s[8], Progress(furrow))
		end
		local verge = {}
		for i, v in ipairs(self.verge or {}) do verge[i] = Corners8(v) end -- (there is none in an older save)
		local ragged = {}
		for i, p in ipairs(self.ragged or {}) do ragged[i] = string.format("%.1f %.1f", p.x, p.z) end
		local gateway = ""
		if self.formed and self.heading then
			gateway = Corners8(FieldShape.Gateway(self.outline, self.xyz[1], self.xyz[3],
				math.sin(self.heading), math.cos(self.heading), GATEWAY_WIDTH, GATEWAY_DEPTH, GATEWAY_OUTSIDE))
		end
		SendToUnsynced("FieldFurrows", self.oid, self.state, growth, table.concat(lines, "\n"),
			table.concat(verge, "\n"), gateway, table.concat(ragged, "\n"), self.cropName)
	elseif self.state == GROWING and last.growth ~= growth then
		SendToUnsynced("FieldGrowth", self.oid, growth)
	end
	shown[self.oid] = { furrows = self.furrows, state = self.state, growth = growth }
end

-- worker: who is at work on it, if anyone is
PostField.ShowFurrow = function(self, furrow, worker)
	for i, f in ipairs(self.furrows) do
		if f == furrow then
			local part, fromStart, skipped = Progress(furrow)
			SendToUnsynced("FieldWorked", self.oid, i, part, fromStart, skipped, worker and worker.unitID or -1)
			return
		end
	end
end

PostField.OnDestroyed = function(self)
	Uncover(self.oid)
	Fence.Clear(self.oid)
	Stooks.Clear(self.oid)
	shown[self.oid] = nil
	SendToUnsynced("FieldGone", self.oid)
	for _, oid in ipairs(self.posts) do
		local post = State.Get(oid)
		if post and post.fieldOids then
			Remove(post.fieldOids, self.oid)
			post:SendInfo() -- (it may have another gate to belong to)
		end
	end
end

PostField.Crop = function(self)
	return GG.Crops[self.cropName]
end

local function IsDone(furrow)
	return furrow.skipped or furrow.done >= furrow.length
end

-- The worker on this furrow, if there is one. Both have to agree, and the worker has to be
-- on a job, so a claim lapses by itself if the worker dies or is given something else to do.
PostField.ClaimedBy = function(self, index)
	local worker = State.Get(self.furrows[index].workerOid)
	if worker and worker.furrow == index and worker.taskOid and worker.workplaceOid == self.oid then
		return worker
	end
	return nil
end

-- The furrow this worker has claimed and not finished, or nil
PostField.FurrowOf = function(self, worker)
	local furrow = self.furrows[worker.furrow or 0]
	if furrow and furrow.workerOid == worker.oid and not IsDone(furrow) then
		return furrow
	end
	return nil
end

-- Finds the worker at x, z its next furrow: in `patch` if there is one, then the nearest.
-- Returns nil if there is nothing left to claim.
PostField.Claim = function(self, worker, x, z, patch)
	worker.furrow = nil
	local best, bestAway, bestDist, bestFlip
	for i, f in ipairs(self.furrows) do
		if not IsDone(f) and not self:ClaimedBy(i) then
			local t = f.done / f.length
			local dist = (f.x1 + (f.x2 - f.x1) * t - x) ^ 2 + (f.z1 + (f.z2 - f.z1) * t - z) ^ 2
			local flip = false
			if f.done == 0 then -- not begun: either end will do
				local dist2 = (f.x2 - x) ^ 2 + (f.z2 - z) ^ 2
				if dist2 < dist then dist, flip = dist2, true end
			end
			local away = (patch and f.patch ~= patch) and 1 or 0
			if not best or away < bestAway or (away == bestAway and dist < bestDist) then
				best, bestAway, bestDist, bestFlip = i, away, dist, flip
			end
		end
	end
	if not best then return nil end
	local furrow = self.furrows[best]
	if bestFlip then
		furrow.x1, furrow.z1, furrow.x2, furrow.z2 = furrow.x2, furrow.z2, furrow.x1, furrow.z1
	end
	furrow.workerOid = worker.oid
	worker.furrow = best
	return furrow
end

-- Puts whole units of what has been cut into the store, as far as there is room
PostField.Bank = function(self)
	local goods = self:Crop().resource
	local amount = math.min(math.floor(self.sheaf + 0.001), self:Free(goods))
	if amount > 0 and self:ReceiveResource(goods, amount) then
		self.sheaf = math.max(self.sheaf - amount, 0)
	end
end

-- Is there work for folk to do in the furrows now? Not if there is nowhere to put the wheat.
PostField.CanWork = function(self)
	return self.formed and (self.state == SOWING or (self.state == HARVESTING and self.sheaf + 0.001 < 1))
end

-- A worker has worked the next `distance` elmos of the furrow
PostField.WorkFurrow = function(self, furrow, distance, worker)
	distance = math.min(distance, furrow.length - furrow.done)
	furrow.done = furrow.done + distance
	local amount = distance / ELMOS_PER_WHEAT
	if self.state == SOWING then
		self.yield = self.yield + amount
	elseif self.state == HARVESTING then
		self.yield = math.max(self.yield - amount, 0)
		self.sheaf = self.sheaf + amount * self.yieldMult
		self:Bank()
	end
	self:ShowFurrow(furrow, worker)
end

-- Gives up on a furrow until the next sowing, and on what grew or would have grown there
PostField.SkipFurrow = function(self, furrow)
	local lost = self.state == SOWING and furrow.done or furrow.length - furrow.done
	self.yield = math.max(self.yield - lost / ELMOS_PER_WHEAT, 0)
	furrow.skipped = true
	self:ShowFurrow(furrow)
	Spring.Echo("[fields] field " .. self.oid .. ": a worker got stuck, so a furrow has been skipped")
end

PostField.AllDone = function(self)
	for _, furrow in ipairs(self.furrows) do
		if not IsDone(furrow) then return false end
	end
	return true
end

-- How many could be given something to do: a furrow each, and wheat to take to a store
PostField.Use = function(self)
	local n = self.formed and GG.CanHaul(self, self:Crop().resource) and 1 or 0
	if not self:CanWork() then return n end
	for i, furrow in ipairs(self.furrows) do
		if n >= self.maxWorkers then break end
		if not IsDone(furrow) and not self:ClaimedBy(i) then n = n + 1 end
	end
	return math.min(n, self.maxWorkers)
end

-- Sends every idle worker there is a furrow for out to work, lowest oid first
PostField.SendWorkers = function(self)
	local idle = {}
	for oid in pairs(self.idleWorkers) do idle[#idle + 1] = oid end
	table.sort(idle)
	for _, oid in ipairs(idle) do
		local worker = State.Get(oid)
		local x, _, z = Spring.GetUnitPosition(worker.unitID)
		if not self:Claim(worker, x, z) then return end
		local task = Task:Create({
			{ cmd = "CMD_WORK", targetOid = self.oid },
			{ cmd = "CMD_RETURN" },
		}, 1, "furrows")
		task.once = true
		task.buildingOid = self.oid
		task:AllocateWorker(oid)
	end
end

-- How far along a furrow job is: the share of the furrows' length that has been walked
local function FurrowsDone(self)
	local done, total = 0, 0
	for _, furrow in ipairs(self.furrows) do
		if not furrow.skipped then
			done = done + math.min(furrow.done, furrow.length)
			total = total + furrow.length
		end
	end
	return total > 0 and done / total or 0
end

-- The crop stage for the info panel, as a "~bar|label|fraction" line (see production.lua)
local STAGE_LABEL = { [FALLOW] = "Fallow", [SOWING] = "Sowing", [GROWING] = "Growing", [HARVESTING] = "Harvesting" }
PostField.Progress = function(self)
	if self.state == FALLOW then return math.min(self.fallowTicks / FALLOW_TICKS, 1) end
	if self.state == GROWING then return math.min(self.growth / 100, 1) end
	return FurrowsDone(self)
end

PostField.InfoLines = function(self)
	local lines = Building.InfoLines(self)
	if self.finished and not GG.Sites.WorksOf(self) then lines[#lines + 1] = "nobody works it: its farm is gone" end
	if self.formed then
		table.insert(lines, 1, string.format("~bar|%s|%.2f", STAGE_LABEL[self.state] or "?", self:Progress()))
	end
	return lines
end

-- Is the player placing posts? The field they are for is not sown while they are, nor any
-- if it is not known which that is: gui_fields.lua says when.
-- Runtime only: it says so again if the gadgets are reloaded.
local placing = false

PostField.Tick = function(self)
	self:Protect() -- does nothing unless the game has just been loaded
	if not self.formed then
		self:Show()
		Stooks.Update(self, nil)
		return
	end
	local crop = self:Crop()
	if self.state == FALLOW then
		self.fallowTicks = self.fallowTicks + 1
		if placing and (Chosen() or self) == self then self.fallowTicks = math.min(self.fallowTicks, FALLOW_TICKS - PLACING_GRACE) end
		-- (with nobody to sow it, it stays fallow, and so can still be reshaped)
		if self.fallowTicks >= FALLOW_TICKS and self:AllBuilt() and self:HasHands() then
			self:LayFurrows()
			self.yield = 0
			self.state = SOWING
		end
	elseif self.state == SOWING then
		if self:AllDone() then
			self.growth = 0
			self.state = GROWING
		elseif not self:HasHands() and FurrowsDone(self) == 0 then
			self.state = FALLOW -- they left before they had sown any
		end
	elseif self.state == GROWING then
		self.growth = self.growth + crop.growthRate
		if self.growth >= 100 then
			for _, furrow in ipairs(self.furrows) do
				furrow.done = 0 -- (those skipped at sowing stay skipped: nothing grew there)
			end
			self.sheaf = 0
			self.state = HARVESTING
		end
	elseif self.state == HARVESTING then
		self:Bank()
		if self:AllDone() and self:CanWork() then -- all cut, and all put away
			self.yield, self.sheaf = 0, 0
			self.fallowTicks = 0
			self.state = FALLOW
		end
	end
	-- a nearly full store sends its excess to a warehouse, if there is one (production.lua).
	-- This comes first, or a harvest that is waiting for room would never get it.
	if GG.HaulExcess then
		GG.HaulExcess(self, crop.resource, math.max(math.floor(self:Capacity(crop.resource) / 4), 1))
	end
	if self:CanWork() then
		self:SendWorkers()
	end
	-- the panel's crop bar, redrawn when the stage changes or it moves by a twentieth
	local key = self.state * 100 + math.floor(self:Progress() * 20)
	if key ~= self.infoKey then
		self.infoKey = key
		self:SendInfo()
	end
	self:Show()
	local stage = self.state == HARVESTING and "cutting" or self.state == FALLOW and "cut" or self.state == SOWING and "sowing" or nil
	Stooks.Update(self, stage, math.min(self:Stock(crop.resource) / math.max(self:Capacity(crop.resource), 1), 1))
end


-- THE GATE
-- Folk with business in a field go round the outside of it and in or out by the gate. What
-- follows is asked at every check on the way and works from where they are by then. `trip` is
-- a table that lasts as long as the trip does: here it gets
--   wayX, wayZ, wayFrame  where they were when they last got anywhere
--   direct                they got nowhere for too long, so go straight there from now on

local function GivenUp(trip, x, z)
	local frame = Spring.GetGameFrame()
	if not trip.wayFrame or (x - trip.wayX) ^ 2 + (z - trip.wayZ) ^ 2 > STUCK_DIST ^ 2 then
		trip.wayX, trip.wayZ, trip.wayFrame = x, z, frame
	elseif frame - trip.wayFrame > GATE_STUCK_FRAMES then
		trip.direct = true
	end
	return trip.direct
end

-- From x, z to tx, tz, both outside the field: where to go next to keep out of it, or nil if
-- it is not in the way
local function RoundField(field, x, z, tx, tz)
	return FieldShape.WayRound(field.outline, x, z, tx, tz, ROUND_CORNERS, Walkable)
end

-- Someone at x, z has to go in (or out) by the field's gate. Returns where to go next, or nil
-- if they are through, or there is no way to use it.
local function ThroughGate(field, x, z, goingOut)
	local outX, outZ = math.sin(field.heading), math.cos(field.heading)
	local side = goingOut and 1 or -1 -- which side of it they want to be
	local gx, gz = field.xyz[1], field.xyz[3]
	local past = ((x - gx) * outX + (z - gz) * outZ) * side
	local lane = math.abs((x - gx) * outZ - (z - gz) * outX) < GATE_LANE
	if FieldShape.Contains(field.outline, x, z) ~= goingOut and not (lane and math.abs(past) < GATE_CLEAR) then
		return nil
	end
	local function Spot(distance)
		return gx + outX * side * distance, gz + outZ * side * distance
	end
	local nearX, nearZ = Spot(-GATE_AWAY)
	local farX, farZ = Spot(GATE_AWAY)
	if not (Walkable(nearX, nearZ) and Walkable(farX, farZ)) then return nil end
	if lane and past > -GATE_AHEAD then return farX, farZ end
	if not goingOut then
		local rx, rz = RoundField(field, x, z, nearX, nearZ)
		if rx then return rx, rz end
	end
	return nearX, nearZ
end

-- For cmd_deliver.lua: someone at x, z is on their way to tx, tz, and works in this field or is
-- fetching from it or bringing something to it. Returns where to go next, or nil if they can
-- go straight there.
GG.WayByGate = function(field, trip, x, z, tx, tz)
	if field.type ~= "postfield" or not (field.formed and field.heading) then return nil end
	if trip.direct or GivenUp(trip, x, z) then return nil end
	local inside = FieldShape.Contains(field.outline, x, z)
	if tx == field.xyz[1] and tz == field.xyz[3] then -- to the gate, which can be reached from either side
		if inside then return nil end
		return RoundField(field, x, z, tx + math.sin(field.heading) * 4, tz + math.cos(field.heading) * 4)
	elseif FieldShape.Contains(field.outline, tx, tz) then
		return nil
	end
	local gx, gz = ThroughGate(field, x, z, true)
	if gx then return gx, gz end
	if inside then return nil end -- there is no way out by the gate
	return RoundField(field, x, z, tx, tz)
end


-- CMD_WORK, given to a worker with its field's gate as the target
-- Runtime only: walking[unitID] = {furrow, entered, started, nearly, x, z, frame}. entered:
-- it is in the field, and stays so for the whole job. started: it has reached the furrow. nearly: the frame it got within NEARLY_DIST of the start. x, z, frame: where it was when it last got anywhere.
local walking = {}
local TOOLS = { [SOWING] = "seedlip", [HARVESTING] = "scythe" } -- see carried.lua

local function AllowWork(unitID, gateID)
	local worker, field = State.GetByUnit(unitID), State.GetByUnit(gateID)
	return worker and worker.type == "worker" and field and field.type == "postfield"
		and worker.workplaceOid == field.oid and field:CanWork() or false
end

-- Returns true when the worker is finished here
local function WorkStep(unitID, gateID)
	if not AllowWork(unitID, gateID) then return true end
	local worker, field = State.GetByUnit(unitID), State.GetByUnit(gateID)
	local x, _, z = Spring.GetUnitPosition(unitID)
	local frame = Spring.GetGameFrame()

	local furrow = field:FurrowOf(worker) or field:Claim(worker, x, z)
	if not furrow then return true end
	local walk = walking[unitID]
	if not walk or walk.furrow ~= furrow then
		walk = { furrow = furrow, entered = walk and walk.entered, started = false, x = x, z = z, frame = frame }
		walking[unitID] = walk
	end
	worker:Use(TOOLS[field.state], walk.started) -- (in hand on the way there)
	if not walk.entered then
		local gx, gz
		if field.heading and not GivenUp(walk, x, z) then
			gx, gz = ThroughGate(field, x, z, false)
		end
		if gx then
			walk.x, walk.z, walk.frame = x, z, frame -- (it is not the furrow that it might be stuck on)
			Spring.SetUnitMoveGoal(unitID, gx, Spring.GetGroundHeight(gx, gz), gz, GOAL_RADIUS)
			return false
		end
		walk.entered = true
	end

	-- where it is along the furrow, and how far to the side
	local dx, dz = (furrow.x2 - furrow.x1) / furrow.length, (furrow.z2 - furrow.z1) / furrow.length
	local along = (x - furrow.x1) * dx + (z - furrow.z1) * dz
	local aside = math.abs((z - furrow.z1) * dx - (x - furrow.x1) * dz)
	if not walk.started then
		local away = math.max(math.abs(along - furrow.done), aside)
		walk.nearly = away < NEARLY_DIST and (walk.nearly or frame) or nil
		walk.started = away < ARRIVE_DIST or (walk.nearly ~= nil and frame - walk.nearly >= NEARLY_FRAMES)
	end
	if walk.started and aside < MAX_STRAY and along > furrow.done then
		if furrow.length - along < END_DIST then along = furrow.length end
		field:WorkFurrow(furrow, along - furrow.done, worker)
	end

	if (x - walk.x) ^ 2 + (z - walk.z) ^ 2 > STUCK_DIST ^ 2 then
		walk.x, walk.z, walk.frame = x, z, frame
	elseif frame - walk.frame > STUCK_FRAMES then
		-- Back to the gate, rather than on to the next: if it is the worker that is trapped,
		-- not the furrow that is blocked, it would give up on the whole field one by one.
		field:SkipFurrow(furrow)
		return true
	end
	if not field:CanWork() then return true end -- the store is full
	if IsDone(furrow) then
		furrow = field:Claim(worker, x, z, furrow.patch)
		if not furrow then return true end
		walk = { furrow = furrow, entered = true, started = false, x = x, z = z, frame = frame }
		walking[unitID] = walk
	end

	-- to where the work begins, or if it is there already, to a point a little way ahead
	local to = furrow.done
	if walk.started then
		to = math.min(math.max(along, furrow.done) + LEAD_DIST, furrow.length)
	end
	local t = to / furrow.length
	local gx, gz = furrow.x1 + (furrow.x2 - furrow.x1) * t, furrow.z1 + (furrow.z2 - furrow.z1) * t
	Spring.SetUnitMoveGoal(unitID, gx, Spring.GetGroundHeight(gx, gz), gz, GOAL_RADIUS)
	return false
end

-- Loading a game replaces every object without destroying the old ones. Fields that are in
-- the loaded game put themselves right (Tick); this clears away any that are not.
function gadget:GameFrame(n)
	if n % 5 == 0 then
		SendPlans()
	end
	if n % Fence.STEP_FRAMES == 0 then
		Fence.Step()
	end
	if n % 30 ~= 0 then return end
	local gone = {}
	for oid in pairs(covered) do
		local field = State.Get(oid)
		-- (or it has not formed in the loaded game: it may not tick, to see to this itself)
		if not field or field.type ~= "postfield" or (#covered[oid] > 0 and not field.formed) then gone[#gone + 1] = oid end
	end
	table.sort(gone)
	for _, oid in ipairs(gone) do
		Uncover(oid)
		Fence.Clear(oid)
		shown[oid] = nil
		SendToUnsynced("FieldGone", oid)
	end
end

-- When the gadgets are reloaded, fields and all, their fences would be left standing
function gadget:Shutdown()
	Stooks.Reset()
	local oids = {}
	for oid in pairs(covered) do oids[#oids + 1] = oid end
	for _, oid in ipairs(oids) do
		Uncover(oid)
		Fence.Clear(oid)
	end
end

function gadget:CommandFallback(unitID, unitDefID, teamID, cmdID, cmdParams, cmdOptions)
	if cmdID ~= CMD_WORK then
		return false
	end
	if not WorkStep(unitID, cmdParams[1]) then
		return true, false
	end
	walking[unitID] = nil
	local worker = State.GetByUnit(unitID)
	if worker then
		worker.furrow = nil
		worker:TaskNextCmd() -- back to the gate
	end
	return true, true
end

function gadget:UnitDestroyed(unitID)
	walking[unitID] = nil
end


-- FIELDPOST
local FieldPost = State.NewClass("fieldpost", Building)
FieldPost.luaPlaced = true
FieldPost.marksSite = false
FieldPost.maxWorkers = 0
FieldPost.hasWorks = false
FieldPost.Init = function(self)
	self.fieldOids = {}
end

-- Returns nil, creating nothing, if there is no field for the post or it does not fit
FieldPost.Begin = function(cls, defName, x, y, z, facing, noBuild)
	if not x then return nil end
	x, z = Snap(x), Snap(z)
	local result = Try(x, z)
	if not result.ok then
		return Refuse(result.reason)
	end
	local field = State.Get(result.plan.oid)
	local post = Building.Begin(cls, defName, x, y, z, facing, noBuild)
	if post then
		field:AddPost(post)
	end
	return post
end

FieldPost.OnBuilt = function(self)
	for _, oid in ipairs(self.fieldOids) do
		State.Get(oid):TryForm()
	end
end

-- For the info panel's Remove button: see cmd_remove.lua. Of several fields, the first one's gate
-- is what is selected afterwards
FieldPost.SendInfo = function(self)
	Building.SendInfo(self)
	GG.Removable.Tell(self, State.Get(self.fieldOids[1]))
end

FieldPost.TryRemove = function(self)
	local result = FieldPlan.TryRemove(Plans(), self.fieldOids, self.xyz[1], self.xyz[3], RoadAt)
	return result.ok, result.reason
end

FieldPost.OnDestroyed = function(self)
	local fieldOids = self.fieldOids
	self.fieldOids = {}
	for _, oid in ipairs(fieldOids) do
		State.Get(oid):RemovePost(self.oid)
	end
end

FieldPost.Join = function(self)
	local result = Try(self.xyz[1], self.xyz[3], true)
	if not result.ok then
		return Refuse(result.reason)
	end
	local field = State.Get(result.plan.oid)
	field:AddPost(self)
	return field
end


-- After a game is loaded (game_saveload.lua): has every field drawn again. An engine load brings back
-- the old fences and may bring back the old drawings, and they are nobody's
GG.Fields = {
	Afresh = function()
		Fence.RemoveStrays()
		Stooks.Reset()
		shown = {}
		SendToUnsynced("FieldsAfresh")
		-- and the plans: an engine load brings sentPlans back too, but gui_fields.lua knows of none
		for oid in pairs(sentPlans) do SendToUnsynced("FieldPlanGone", oid) end
		sentPlans = {}
	end,
}

function gadget:Initialize()
	Fence.RemoveStrays()
	Stooks.Reset()
	Spring.SetCustomCommandDrawData(CMD_WORK, "Working", {1,0.5,0,.8}, false)
end

local function JoinPost(postID)
	local post = postID and State.GetByUnit(postID)
	if post and post.type == "fieldpost" then post:Join() end
end

-- From gui_fields.lua:
--   joinpost <unitID>   a new post was "placed" on one that is there already
--   placingposts 1|0    the player has picked the post tool, or put it away
function gadget:RecvLuaMsg(msg, playerID)
	local postID = msg:match("^joinpost (%d+)$")
	local isPlacing = msg:match("^placingposts ([01])$")
	if not (postID or isPlacing) then return false end
	local _, _, spectator = Spring.GetPlayerInfo(playerID, false)
	if spectator then return true end
	if postID then
		JoinPost(tonumber(postID))
	else
		placing = isPlacing == "1"
	end
	return true
end

function gadget:AllowCommand(unitID, unitDefID, teamID, cmdID, cmdParams, cmdOptions)
	if cmdID == CMD_WORK then
		local allowed = AllowWork(unitID, cmdParams[1])
		GG.Deliver.result[unitID] = allowed and true or false -- an order IssueStep gives must be acknowledged: see cmd_deliver.lua
		return allowed
	end
	return true
end


else
-- UNSYNCED
end
