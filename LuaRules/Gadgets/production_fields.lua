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
-- Place a gate, then posts. The gate is the field's object and its first corner; each
-- post is another corner. Once everything placed is built, and there are at least three
-- corners, the field forms: it gets an outline and furrows (LuaRules/Includes/fieldshape.lua).
--
-- * A corner's place in the outline is settled when it is placed, not when it is built,
--   so the shape does not depend on which builder finishes first.
-- * More posts can be added while the field is fallow: when it first forms, and for
--   FALLOW_TICKS after each harvest. It stays fallow, with its old outline, until every
--   post it is waiting for is built.
-- * A new post joins the latest field that has not formed yet, or else the nearest
--   fallow one.
-- * Neighbouring fields can share a post: the yard's "Join Post" command adds a post that
--   already exists to the field that a new post there would have joined.
--
-- Fields that hold oids:
--   postfield  posts[i]      the corners in order round the field, itself included
--   fieldpost  fieldOids[i]  the fields this post is a corner of
--------------------------------------------------------------------------------

local State = GG.State
local Building = State.classes.building
local Field = State.classes.field
local FieldShape = VFS.Include("LuaRules/Includes/fieldshape.lua", nil, VFS.ZIP)

local CMD_JOIN_POST = GG.CustomCommands.GetCmdID("CMD_JOIN_POST")

local GRID = 16 -- elmos: a 1x1 footprint
local FALLOW, SOWING, HARVESTING = 0, 1, 3 -- Field.state
local FALLOW_TICKS = 180 -- a minute, at a tick every 10 frames. TODO: seasons should decide this
local ELMOS_PER_WHEAT = 16 -- of furrow, so a 16x16 elmo square gives one, as in the square fields
local MIN_NORMAL_Y = math.cos(math.rad(20)) -- ground steeper than this is not worked

-- To the centre of a grid square, as the engine does for a 1x1 building
local function Snap(x)
	return math.floor(x / GRID) * GRID + GRID / 2
end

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
PostField.formed = false
PostField.fallowTicks = 0 -- how long it has been fallow
PostField.Init = function(self)
	self.posts = {}
	self.outline = {} -- {x, z} of each corner, once formed
	self.furrows = {} -- see fieldshape.lua
end

PostField.Begin = function(cls, defName, x, y, z, facing, noBuild)
	if x then x, z = Snap(x), Snap(z) end
	local field = Field.Begin(cls, defName, x, y, z, facing, noBuild)
	if field then
		field.posts[1] = field.oid
	end
	return field
end

-- The corners placed so far (built or not), in order
PostField.Corners = function(self)
	local corners = {}
	for i, oid in ipairs(self.posts) do
		local xyz = State.Get(oid).xyz
		corners[i] = { x = xyz[1], z = xyz[3] }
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
	local _, index = FieldShape.Insert(self:Corners(), x, z)
	return index
end

PostField.AddPost = function(self, post)
	local index = self:IndexFor(post.xyz[1], post.xyz[3])
	if not index then return false end
	table.insert(self.posts, index, post.oid)
	table.insert(post.fieldOids, self.oid)
	self:TryForm()
	return true
end

-- A post is gone. The field re-forms without it if it still can.
PostField.RemovePost = function(self, postOid)
	Remove(self.posts, postOid)
	-- Leaving out a corner can make edges cross. If so, go round again from the gate; a
	-- post that no longer fits anywhere is left standing on its own.
	if #self.posts >= 3 and not FieldShape.IsSimple(self:Corners()) then
		local old = self.posts
		self.posts = {}
		for _, oid in ipairs(old) do
			local post = State.Get(oid)
			local index = self:IndexFor(post.xyz[1], post.xyz[3])
			if index then
				table.insert(self.posts, index, oid)
			elseif post.fieldOids then
				Remove(post.fieldOids, self.oid)
			end
		end
	end
	if self.formed then
		self.formed = false
		self.outline, self.furrows = {}, {}
		self.stores.wheat = nil
	end
	if self:TryForm() then
		self.yield = math.min(self.yield, self.stores.wheat)
	else -- no longer a field: whatever was growing is lost
		self.state, self.yield, self.growth = FALLOW, 0, 0
	end
end

-- Returns function(x, z) -> can this spot be worked?
local function MakeUsable()
	-- Footprints, not the engine's blocking map: some buildings don't block (a yard)
	local rects = {}
	State.ForEach(function(obj)
		if obj.workers and obj.type ~= "postfield" and obj.type ~= "fieldpost" then
			local ud = UnitDefNames[obj.defName]
			local halfX, halfZ = ud.xsize * 4, ud.zsize * 4
			if (tonumber(obj.facing) or 0) % 2 == 1 then halfX, halfZ = halfZ, halfX end
			rects[#rects + 1] = { x = obj.xyz[1], z = obj.xyz[3], halfX = halfX, halfZ = halfZ }
		end
	end)
	return function(x, z)
		if Spring.GetGroundHeight(x, z) < 0 then return false end
		local _, normalY = Spring.GetGroundNormal(x, z)
		if normalY < MIN_NORMAL_Y then return false end
		if Spring.GetGroundBlocked(x, z) == "feature" then return false end
		for _, r in ipairs(rects) do
			if math.abs(x - r.x) < r.halfX and math.abs(z - r.z) < r.halfZ then return false end
		end
		return true
	end
end

PostField.TryForm = function(self)
	if #self.posts < 3 or not self:AllBuilt() then return false end
	local outline = self:Corners()
	if not FieldShape.IsSimple(outline) then return false end
	local furrows, length = FieldShape.Furrows(outline, { usable = MakeUsable() })
	self.outline = outline
	self.furrows = furrows
	self.stores.wheat = math.floor(length / ELMOS_PER_WHEAT)
	self.formed = true
	self.fallowTicks = 0 -- time to add another post, if it is fallow
	Spring.Echo("[fields] field " .. self.oid .. ": " .. #outline .. " corners, " .. #furrows .. " furrows")
	return true
end

PostField.OnBuilt = function(self)
	self:TryForm()
end

PostField.OnDestroyed = function(self)
	for _, oid in ipairs(self.posts) do
		local post = State.Get(oid)
		if post and post.fieldOids then
			Remove(post.fieldOids, self.oid)
		end
	end
end

PostField.Tick = function(self)
	if not self.formed then return end
	if self.state == FALLOW then
		self.fallowTicks = self.fallowTicks + 1
		if self.fallowTicks < FALLOW_TICKS or not self:AllBuilt() then return end
		self.state = SOWING
	end
	local before = self.state
	Field.Tick(self)
	if before == HARVESTING and self.state == SOWING then -- all cut: rest it first
		self.state = FALLOW
		self.fallowTicks = 0
	end
end


-- The field that a post at x, z would join (leaving out any that has postOid already)
local function FindField(x, z, postOid)
	local forming, nearest, nearestDistance
	State.ForEach(function(obj)
		if obj.type == "postfield" and obj:CanChange() and not (postOid and table.contains(obj.posts, postOid)) then
			if not obj.formed then
				forming = obj -- ForEach goes up in oid order, so the last is the latest
			else
				local distance = FieldShape.DistanceTo(obj.outline, x, z)
				if not nearest or distance < nearestDistance then
					nearest, nearestDistance = obj, distance
				end
			end
		end
	end)
	return forming or nearest
end


-- FIELDPOST
local FieldPost = State.NewClass("fieldpost", Building)
FieldPost.luaPlaced = true
FieldPost.maxWorkers = 0
FieldPost.maxBuilders = 1
FieldPost.recruits = 0
FieldPost.Init = function(self)
	self.fieldOids = {}
end

-- Returns nil, creating nothing, if there is no field for the post or it does not fit
FieldPost.Begin = function(cls, defName, x, y, z, facing, noBuild)
	if not x then return nil end
	x, z = Snap(x), Snap(z)
	local field = FindField(x, z)
	if not field then
		return Refuse("place a gate first (posts can only be added to a fallow field)")
	elseif not field:IndexFor(x, z) then
		return Refuse("the field's edges would cross")
	end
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

FieldPost.OnDestroyed = function(self)
	local fieldOids = self.fieldOids
	self.fieldOids = {}
	for _, oid in ipairs(fieldOids) do
		State.Get(oid):RemovePost(self.oid)
	end
end

FieldPost.Join = function(self)
	local x, z = self.xyz[1], self.xyz[3]
	local field = FindField(x, z, self.oid)
	if not field then
		return Refuse("there is no other field to join it to")
	elseif not field:AddPost(self) then
		return Refuse("the field's edges would cross")
	end
	return field
end


-- JOIN POST COMMAND, given to a builder's yard with a post as its target
local joinPostDesc = {
	id = CMD_JOIN_POST,
	type = CMDTYPE.ICON_UNIT,
	name = "Join\nPost",
	action = "joinpost",
	tooltip = "Join Post: make an existing post a corner of another field as well",
}

function gadget:UnitCreated(unitID, unitDefID)
	if UnitDefs[unitDefID].name == "log_buildersyard" and not Spring.FindUnitCmdDesc(unitID, CMD_JOIN_POST) then
		Spring.InsertUnitCmdDesc(unitID, joinPostDesc)
	end
end

function gadget:Initialize()
	for _, unitID in ipairs(Spring.GetAllUnits()) do
		gadget:UnitCreated(unitID, Spring.GetUnitDefID(unitID))
	end
end

function gadget:AllowCommand(unitID, unitDefID, teamID, cmdID, cmdParams, cmdOptions)
	if cmdID ~= CMD_JOIN_POST then
		return true
	end
	local post = State.GetByUnit(cmdParams[1])
	if UnitDefs[unitDefID].name == "log_buildersyard" and post and post.type == "fieldpost" then
		post:Join()
	end
	return false -- dealt with here: nothing for the engine to queue
end


else
-- UNSYNCED
end
