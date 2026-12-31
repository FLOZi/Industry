function gadget:GetInfo()
	return {
		name = "Woodland",
		desc = "Coppices: a woodman's shelter, markers round some trees, and folk who fell them and plant more",
		author = "FLOZi",
		date = "29 December 2026",
		license = "GNU GPL v2",
		layer = 2,
		enabled = true
	}
end

if (gadgetHandler:IsSyncedCode()) then
--SYNCED

--------------------------------------------------------------------------------
-- NOTE: this file is named to load AFTER manager_workers.lua, production.lua and
-- production_sites.lua, which it builds on (gadgets load in file name order).
--
-- The woodman's shelter is the coppice's object. Markers are chosen from its menu, as posts are
-- from a field's gate, and are the corners of the ground that is its to work: three or more
-- make an outline (LuaRules/Includes/fieldplan.lua). The shelter is not a corner, and need not be
-- inside. Markers are free and stand at once. They can be added at any time, and taken away
-- (the Remove button: cmd_remove.lua). Trees then outside are let go: those not grown are lost.
--
-- Inside the outline is a list of places where a tree is or could be. Each goes round:
--   GAP       nothing there: room for a tree, to be planted
--   GROWING   planted or felled, growing for tree.needs ticks
--   STANDING  can be felled
--   LYING     felled: tree.logs still to be carried away. Then another comes up beside the stump
-- They start as the map's own trees (LuaRules/Includes/trees.lua says what is one) and as gaps
-- wherever there is room between them. Regrowth is staggered: trees are felled one by one, and
-- each takes a time of its own.
--
-- A woodman goes to the nearest tree nobody else has claimed, fells it, and carries home one
-- load of what it gives; the rest are fetched like that too. Every PLANT_EVERY-th job is a gap to plant
-- instead, or any job if there is no tree to fell or no room for what they would give.
--
-- FIREWOOD. The player sets how many of the trees are for firewood, in quarters (coppice.firewood, 0 to 4; the
-- info panel). Which ones is worked out from their places (Assign), so that the same ones are when it is set
-- back. Such a tree is felled for firewood, and grows again from the stool in many poles (coppiced), sooner
-- than a tall one. The others are felled for logs. What is there already is not lost when this is changed: a
-- tree is seen to in the new way when it is next cut. Poles meant for logs are cut for firewood that once, or left
-- to grow tall if there is no room for it.
--
-- A tree has:
--   x, z, def, heading   where, the name of its feature def when it is grown, and which way it faces
--   cut                  true: there was another here before it, and it comes up beside the stump
--   firewood             true: it is one of those that are for firewood
--   coppiced             true: it is growing, or stands, in poles from the stool
--   goods                what it was felled for, while it lies: "logs" or "firewood"
--   state, grown, needs, logs (loads still lying there, of either), work (frames spent on the job in hand)
--   workerOid            who has claimed it. Only counts while they say the same: see ClaimedBy
--   skip                 ticks for which nobody goes to it, as someone could not get there
--   lost                 nothing will grow here again: there is a building
--
-- What a growing tree looks like, and what grows where, is in LuaRules/Includes/trees.lua. The map's own trees have been
-- replaced with ours (map_trees.lua) by the time this sees them.
--
-- THE MAP'S TREES are features, which are not in our saves, so the trees above are what counts
-- and the features are made to match: see THE FEATURES.
--
-- Fields that hold oids:
--   coppice        markers[i], trees[i].workerOid
--   coppicemarker  coppiceOid
--------------------------------------------------------------------------------

local State = GG.State
local Building = State.classes.building
local Task = GG.Task
local FieldShape = VFS.Include("LuaRules/Includes/fieldshape.lua", nil, VFS.ZIP)
local FieldPlan = VFS.Include("LuaRules/Includes/fieldplan.lua", nil, VFS.ZIP)
local SiteRules = VFS.Include("LuaRules/Includes/siterules.lua", nil, VFS.ZIP)
local Trees = VFS.Include("LuaRules/Includes/trees.lua", nil, VFS.ZIP)

local CMD_FELL = GG.CustomCommands.GetCmdID("CMD_FELL")

local GRID = 16
local GAP, GROWING, STANDING, LYING = 0, 1, 2, 3
local LOGS_PER_TREE = 3
local GROW_TICKS = 720 -- four minutes, at a tick every 10 frames...
local GROW_SPREAD = 0.3 -- ...give or take this much of it
local FIREWOOD_PER_TREE = 3 -- loads, of two bundles
local COPPICE_TICKS = 480 -- how long poles take to grow, give or take as much
local FELL_FRAMES, CUT_FRAMES, PLANT_FRAMES, LOAD_FRAMES = 450, 300, 150, 30 -- (CUT: to cut a stool's poles)
local PLANT_EVERY = 3

-- Where trees are planted, in elmos
local SPACING = 56 -- between one and the next
local CLEARANCE = 44 -- at least, from the trees that are there
local FROM_EDGE = 16 -- and from the outline
local FROM_BUILDING = 24
local JITTER = 8 -- off the line, so that it does not look like an orchard
local MIN_NORMAL_Y = math.cos(math.rad(30))

local REACH = 14 -- elmos from the edge of a tree to the folk working at it
local REACHED = 26 -- and this near will do
local STUCK_DIST, STUCK_FRAMES = 16, 300 -- not getting further than this in ten seconds
local SKIP_TICKS = 180

local folkDefID = UnitDefNames["folk_male"].id

local function Snap(x)
	return math.floor(x / GRID) * GRID + GRID / 2
end

local function Distance2(ax, az, bx, bz)
	return (ax - bx) ^ 2 + (az - bz) ^ 2
end

local function Remove(list, value)
	for i = #list, 1, -1 do
		if list[i] == value then table.remove(list, i) end
	end
end


-- THE FEATURES
-- What has been done to the map's features is kept here, not saved: to load a game, all of it is
-- undone, so that the map is as it was at the start, and then made to match the game loaded.

local live = setmetatable({}, { __mode = "k" }) -- live[tree] = its feature's ID
local stumps = setmetatable({}, { __mode = "k" }) -- stumps[tree] = that of the stump beside a sapling
local looks = setmetatable({}, { __mode = "k" }) -- looks[tree] = the name of what was last made to show it
local created = {} -- created[featureID] = true: those that were not on the map
local removed = {} -- {def, x, y, z, heading}: those that were

local function DestroyFeature(id)
	if not Spring.ValidFeatureID(id) then return end
	if created[id] then
		created[id] = nil
	else
		local x, y, z = Spring.GetFeaturePosition(id)
		removed[#removed + 1] = { def = FeatureDefs[Spring.GetFeatureDefID(id)].name, x = x, y = y, z = z,
			heading = Spring.GetFeatureHeading(id) }
	end
	Spring.DestroyFeature(id)
end

local function CreateFeature(def, x, z, heading)
	local id = Spring.CreateFeature(def, x, Spring.GetGroundHeight(x, z), z, heading, -1)
	if id then created[id] = true end
	return id
end

local function UndoFeatures()
	local ids = {}
	for id in pairs(created) do ids[#ids + 1] = id end
	table.sort(ids)
	for _, id in ipairs(ids) do
		if Spring.ValidFeatureID(id) then Spring.DestroyFeature(id) end
	end
	for _, f in ipairs(removed) do
		Spring.CreateFeature(f.def, f.x, f.y, f.z, f.heading, -1)
	end
	created, removed = {}, {}
end

-- Any that this has lost track of (the gadget was reloaded after an error, or the engine loaded
-- its own save of the map)
local function RemoveStrayStages()
	for _, id in ipairs(Spring.GetAllFeatures()) do
		if Trees.IsStage(FeatureDefs[Spring.GetFeatureDefID(id)].name) then Spring.DestroyFeature(id) end
	end
end

local function IsTree(featureID)
	return Trees.Is(FeatureDefs[Spring.GetFeatureDefID(featureID)].name)
end

-- What it is to look like now: a feature def's name, or nil for nothing, and how far it stands from the middle of
-- its place, the way it faces
local function Look(tree)
	if tree.coppiced then
		if tree.state == GROWING then return Trees.Coppiced(tree.def, math.min(tree.grown / math.max(tree.needs, 1), 0.99)), 0 end
		return Trees.Coppiced(tree.def, tree.state == STANDING and 1 or 0), 0
	elseif tree.state == GROWING then
		return Trees.Growing(tree.def, tree.grown / math.max(tree.needs, 1), tree.cut)
	elseif tree.state == LYING then
		return Trees.Felled(tree.def), 0
	elseif tree.state == STANDING then
		return tree.def, 0
	end
	return nil
end

local function Hide(tree)
	if live[tree] then DestroyFeature(live[tree]) end
	if stumps[tree] then DestroyFeature(stumps[tree]) end
	live[tree], stumps[tree] = nil, nil
end

-- Shows the tree as it is now
local function Show(tree)
	Hide(tree)
	local def, over, stump = Look(tree)
	looks[tree] = def
	if def then
		local angle = tree.heading * math.pi / 32768
		live[tree] = CreateFeature(def, tree.x + over * math.sin(angle), tree.z + over * math.cos(angle), tree.heading)
		if stump then stumps[tree] = CreateFeature(stump, tree.x, tree.z, tree.heading) end
	end
end

-- Finds the map's own tree for one in a loaded game. If it has been felled by then, it goes
local function Match(tree)
	local own
	for _, id in ipairs(Spring.GetFeaturesInRectangle(tree.x - 4, tree.z - 4, tree.x + 4, tree.z + 4)) do
		if IsTree(id) then own = own or id end
	end
	live[tree], stumps[tree] = own, nil
	if tree.state == LYING and not tree.goods then tree.goods = "logs" end -- (a save from before there was firewood)
	-- (a save from when the map's own trees were used)
	if tree.def and not Trees.Grown(tree.def) then
		tree.def = Trees.Grown(own and FeatureDefs[Spring.GetFeatureDefID(own)].name or Trees.Choose(tree.x, tree.z, tree.def))
		tree.cut = tree.state ~= STANDING
	end
	if not (own and tree.state == STANDING and not tree.coppiced) then Show(tree) end
end


-- COPPICE
local Coppice = State.NewClass("coppice", Building)
Coppice.luaPlaced = true
Coppice.maxWorkers = 3
Coppice.formed = false
Coppice.firewood = 1 -- how many quarters of the trees are for firewood
Coppice.jobs = 0 -- how many have been given out
Coppice.Init = function(self)
	self.markers = {} -- in order round it
	self.outline = {}
	self.trees = {}
end

-- known[coppice] = true: its trees and the features agree. By object, not oid: a game that is
-- loaded brings new ones, and they are not here
local known = {}
local function ClaimName(oid) return "coppice " .. oid end
local claimed = {} -- [oid] = true: has a claim on the building mask

local function ClaimGround(coppice)
	if coppice.formed then
		local xs, zs = FieldShape.Squares(coppice.outline, GG.BuildingMask.SQUARE)
		GG.BuildingMask.Claim(ClaimName(coppice.oid), xs, zs, { bars = { "normal" } })
		claimed[coppice.oid] = true
	elseif claimed[coppice.oid] then
		GG.BuildingMask.Release(ClaimName(coppice.oid))
		claimed[coppice.oid] = nil
	end
end

local function EachCoppice(fn)
	State.ForEach(function(obj) if obj.type == "coppice" then fn(obj) end end)
end

-- A game has been loaded: puts the map's trees and the building mask right for it
local function Rebuild()
	UndoFeatures()
	RemoveStrayStages()
	for oid in pairs(claimed) do GG.BuildingMask.Release(ClaimName(oid)) end
	known, claimed = {}, {}
	EachCoppice(function(coppice)
		known[coppice] = true
		-- (saves from when farmhouses and the like were taken for trees)
		for i = #coppice.trees, 1, -1 do
			local tree = coppice.trees[i]
			tree.workerOid = nil -- (their places in the list may change: they are claimed afresh)
			if tree.def and not Trees.Is(tree.def) then table.remove(coppice.trees, i) end
		end
		for _, tree in ipairs(coppice.trees) do Match(tree) end
		coppice:Assign()
		ClaimGround(coppice)
	end)
end

local function RebuildIfLoaded()
	local loaded = false
	EachCoppice(function(coppice) loaded = loaded or not known[coppice] end)
	for coppice in pairs(known) do loaded = loaded or State.Get(coppice.oid) ~= coppice end
	if loaded then Rebuild() end
end

Coppice.Begin = function(cls, defName, x, y, z, facing, noBuild)
	RebuildIfLoaded() -- (so that being new is not taken for having been loaded)
	local coppice = Building.Begin(cls, defName, x, y, z, facing, noBuild)
	if coppice then known[coppice] = true end
	return coppice
end

Coppice.Offers = function(self, goods)
	return self.finished and (goods == "logs" or goods == "firewood")
end

Coppice.OnLoad = function(self)
	Building.OnLoad(self)
	GG.Fuel.MakeRoom(self)
end

-- Says which trees are for firewood: the right number of those there are, always in the same order. Pines come
-- last, as they don't grow again from the stool.
Coppice.Assign = function(self)
	local order = {}
	for _, tree in ipairs(self.trees) do
		if tree.state ~= GAP then
			local h = (math.floor(tree.x) % 1009 * 331 + math.floor(tree.z) % 997 * 577) % 1013
			order[#order + 1] = { tree = tree, key = (h * h + h * 17) % 1013 + (Trees.CanCoppice(tree.def) and 0 or 2000), i = #order }
		end
	end
	table.sort(order, function(a, b)
		if a.key ~= b.key then return a.key < b.key end
		return a.i < b.i
	end)
	local many = math.floor(#order * self.firewood / 4 + 0.5)
	for i, entry in ipairs(order) do entry.tree.firewood = i <= many or nil end
end

-- How many quarters of the trees are for firewood
Coppice.SetFirewood = function(self, quarters)
	self.firewood = math.max(0, math.min(math.floor(quarters), 4))
	self:Assign()
	self:SendInfo()
end

Coppice.SendInfo = function(self)
	Building.SendInfo(self)
	if self.unitID and self.finished then
		Spring.SetUnitRulesParam(self.unitID, "firewoodShare", self.firewood, { public = true })
	end
end

-- Nobody is taken on until there is a wood to work in
Coppice.TakesWorkers = function(self)
	return self.formed and Building.TakesWorkers(self)
end

Coppice.Corners = function(self)
	local corners = {}
	for i, oid in ipairs(self.markers) do
		local xyz = State.Get(oid).xyz
		corners[i] = { x = xyz[1], z = xyz[3] }
	end
	return corners
end

-- For fieldplan.lua and the preview
Coppice.Plan = function(self)
	return { oid = self.oid, kind = "coppice", formed = self.formed, open = true,
		corners = self:Corners(), outline = self.outline }
end

Coppice.AddMarker = function(self, marker)
	local _, index = FieldPlan.Insert(self:Corners(), marker.xyz[1], marker.xyz[3])
	if not index then return false end
	table.insert(self.markers, index, marker.oid)
	marker.coppiceOid = self.oid
	self:Form()
	return true
end

Coppice.RemoveMarker = function(self, oid)
	Remove(self.markers, oid)
	self:Form()
end

-- The outline from the markers, and the trees from the outline
Coppice.Form = function(self)
	self.outline = FieldPlan.Shape(self:Corners()) or {}
	self.formed = #self.outline >= 3
	self:FindTrees()
	self:Assign()
	ClaimGround(self)
	self:SendInfo()
end

local function NewTree(x, z, def, heading, state)
	return { x = x, z = z, def = def, heading = heading, state = state, grown = 0, needs = 0, logs = 0, work = 0, skip = 0 }
end

-- What grows here, to plant more of: as the nearest tree of the coppice, or failing that any on
-- the map
Coppice.Species = function(self, x, z)
	local best, bestD
	for _, tree in ipairs(self.trees) do
		local d = tree.state ~= GAP and tree.def and Distance2(tree.x, tree.z, x, z)
		if d and (not best or d < bestD) then best, bestD = tree.def, d end
	end
	if best then return best end
	for _, id in ipairs(Spring.GetAllFeatures()) do
		if IsTree(id) then
			local fx, _, fz = Spring.GetFeaturePosition(id)
			local d = Distance2(fx, fz, x, z)
			if not best or d < bestD then best, bestD = Trees.Grown(FeatureDefs[Spring.GetFeatureDefID(id)].name), d end
		end
	end
	return best or Trees.Grown(Trees.Choose(x, z))
end

local function NearBuilding(x, z)
	local near = false
	State.ForEach(function(obj)
		if near or not obj.workers or obj.type == "coppicemarker" then return end
		local ud = UnitDefNames[obj.defName]
		local half = SiteRules.Half(ud.xsize * 4, ud.zsize * 4, obj.facing)
		near = math.abs(obj.xyz[1] - x) < half[1] + FROM_BUILDING and math.abs(obj.xyz[3] - z) < half[2] + FROM_BUILDING
	end)
	return near
end

-- Could a tree be planted here?
local function IsRoom(x, z)
	local y = Spring.GetGroundHeight(x, z)
	if y < 0 then return false end
	local _, normalY = Spring.GetGroundNormal(x, z)
	return normalY >= MIN_NORMAL_Y and not Spring.GetGroundBlocked(x, z)
		and Spring.TestMoveOrder(folkDefID, x, y, z) and not NearBuilding(x, z)
end

-- Makes the list of trees fit the outline: those outside it are let go, the map's trees inside it
-- are added, and gaps wherever there is room
Coppice.FindTrees = function(self)
	local trees = {}
	for _, tree in ipairs(self.trees) do
		tree.workerOid = nil -- (their places in the list have changed: they are claimed afresh)
		if self.formed and FieldShape.Contains(self.outline, tree.x, tree.z) then
			if tree.state ~= GAP then trees[#trees + 1] = tree end
		elseif tree.state ~= STANDING and live[tree] then
			Hide(tree) -- nobody is going to tend it
		elseif tree.coppiced then
			tree.coppiced = nil -- it goes on to grow into a tree, one that anybody can fell
			Show(tree)
		end
	end
	self.trees = trees
	if not self.formed then return end

	local xMin, xMax, zMin, zMax = math.huge, -math.huge, math.huge, -math.huge
	for _, c in ipairs(self.outline) do
		xMin, xMax = math.min(xMin, c.x), math.max(xMax, c.x)
		zMin, zMax = math.min(zMin, c.z), math.max(zMax, c.z)
	end
	local ours = {}
	for _, tree in ipairs(trees) do
		if live[tree] then ours[live[tree]] = true end
	end
	for _, id in ipairs(Spring.GetFeaturesInRectangle(xMin, zMin, xMax, zMax)) do
		if not ours[id] and IsTree(id) then
			local x, _, z = Spring.GetFeaturePosition(id)
			if FieldShape.Contains(self.outline, x, z) then
				local tree = NewTree(x, z, Trees.Grown(FeatureDefs[Spring.GetFeatureDefID(id)].name), Spring.GetFeatureHeading(id), STANDING)
				live[tree] = id
				trees[#trees + 1] = tree
			end
		end
	end

	-- gaps, in rows, every other one half a step along
	local row = 0
	for z0 = zMin + SPACING / 2, zMax, SPACING do
		row = row + 1
		for x0 = xMin + (row % 2) * SPACING / 2 + SPACING / 4, xMax, SPACING do
			local x, z = x0 + math.random(-JITTER, JITTER), z0 + math.random(-JITTER, JITTER)
			local room = FieldShape.Contains(self.outline, x, z)
			for i, a in ipairs(room and self.outline or {}) do
				room = room and FieldShape.DistanceToEdge(x, z, a, self.outline[i % #self.outline + 1]) >= FROM_EDGE
			end
			for _, tree in ipairs(room and trees or {}) do
				room = room and Distance2(tree.x, tree.z, x, z) >= CLEARANCE ^ 2
			end
			if room and IsRoom(x, z) then
				trees[#trees + 1] = NewTree(x, z, nil, math.random(-32000, 32000), GAP)
			end
		end
	end
end

-- cut: from beside the stump of the last one, and not planted
local function StartGrowing(tree, cut)
	tree.goods = nil
	tree.coppiced = cut and tree.firewood and Trees.CanCoppice(tree.def) or nil
	tree.cut = cut or nil
	tree.state, tree.grown, tree.logs, tree.work = GROWING, 0, 0, 0
	tree.needs = math.floor((tree.coppiced and COPPICE_TICKS or GROW_TICKS) * (1 + GROW_SPREAD * (2 * math.random() - 1)))
	Show(tree)
end

-- What will be had from it, or is being: "logs" or "firewood"
local function GoodsOf(tree)
	return tree.goods or (tree.firewood or tree.coppiced) and "firewood" or "logs"
end

-- Can a tree come up here now? Not on top of somebody. Second value: nor will it ever, as there
-- is a building there
local function IsClear(x, z)
	for _, unitID in ipairs(Spring.GetUnitsInCylinder(x, z, 24)) do
		local obj = State.GetByUnit(unitID)
		if obj and obj.type == "worker" then return false end
	end
	return not NearBuilding(x, z), true
end

Coppice.Grow = function(self)
	local firewoodRoom = self:HasRoom("firewood")
	for i, tree in ipairs(self.trees) do
		if tree.skip > 0 then tree.skip = tree.skip - 1 end
		if tree.state == GROWING then
			tree.grown = tree.grown + 1
			if tree.grown >= tree.needs then
				local clear, never = IsClear(tree.x, tree.z)
				if clear then
					tree.state = STANDING
					Show(tree)
				elseif never then
					tree.state, tree.lost = GAP, true
					Show(tree)
				end
			elseif looks[tree] ~= Look(tree) then
				Show(tree) -- it has grown enough to look older
			end
		elseif tree.state == STANDING and not (live[tree] and Spring.ValidFeatureID(live[tree])) then
			StartGrowing(tree, true) -- something else has done away with it
		elseif tree.state == STANDING and tree.coppiced and not tree.firewood and not firewoodRoom and not self:ClaimedBy(i) then
			-- poles that are to be a tall tree, and nowhere to put them: the best is left to grow on
			StartGrowing(tree, true)
			tree.grown = math.floor(tree.needs * 0.4)
			Show(tree)
		end
	end
end


-- THE WORK

local WOOD = { "logs", "firewood" }

local function Load(worker, goods)
	return worker.stores[goods] or 0
end

-- What a woodman has in hand, and how much of it
local function InHand(worker)
	for _, goods in ipairs(WOOD) do
		if worker:Stock(goods) > 0 then return goods, worker:Stock(goods) end
	end
	return nil, 0
end

-- The worker on this tree, if there is one. Both have to agree, and the worker has to be on a
-- job, so a claim lapses by itself if they die or are given something else to do.
Coppice.ClaimedBy = function(self, index)
	local worker = State.Get(self.trees[index].workerOid)
	if worker and worker.tree == index and worker.taskOid and worker.workplaceOid == self.oid then
		return worker
	end
	return nil
end

Coppice.TreeOf = function(self, worker)
	local tree = self.trees[worker.tree or 0]
	return tree and tree.workerOid == worker.oid and tree or nil
end

-- Is there room for another load of logs, or of firewood, with those that folk have in hand or are off to get?
-- load: how much that is (firewood comes in more than one to a load)
Coppice.HasRoom = function(self, goods, load)
	local coming = 0
	for oid in pairs(self.workers) do
		local worker = State.Get(oid)
		local tree = worker and self:TreeOf(worker)
		if worker and InHand(worker) then
			coming = coming + worker:Stock(goods)
		elseif tree and tree.state ~= GAP and GoodsOf(tree) == goods and self:ClaimedBy(worker.tree) then
			coming = coming + Load(worker, goods)
		end
	end
	return self:Stock(goods) + self:Incoming(goods) + coming + (load or 1) <= self:Capacity(goods)
end

-- Finds the worker at x, z a tree to see to, or nil if there is nothing to do
Coppice.Claim = function(self, worker, x, z)
	worker.tree = nil
	local hasRoom = { logs = self:HasRoom("logs"), firewood = self:HasRoom("firewood", Load(worker, "firewood")) }
	local best = {} -- best[GAP], best[LYING]: the nearest of each. (Trees are LYING here too)
	local bestD = {}
	for i, tree in ipairs(self.trees) do
		local job = tree.state == GAP and GAP or tree.state ~= GROWING and hasRoom[GoodsOf(tree)] and LYING or nil
		if job and tree.skip <= 0 and not tree.lost and not self:ClaimedBy(i) then
			local d = Distance2(tree.x, tree.z, x, z)
			if not best[job] or d < bestD[job] then best[job], bestD[job] = i, d end
		end
	end
	local planting = (self.jobs + 1) % PLANT_EVERY == 0
	local index = planting and best[GAP] or best[LYING] or best[GAP]
	if not index then return nil end
	self.jobs = self.jobs + 1
	worker.tree = index
	self.trees[index].workerOid = worker.oid
	self.trees[index].work = 0
	return self.trees[index]
end

-- Sends out every idle worker that there is something for, lowest oid first
Coppice.SendWorkers = function(self)
	local idle = {}
	for oid in pairs(self.idleWorkers) do idle[#idle + 1] = oid end
	table.sort(idle)
	for _, oid in ipairs(idle) do
		local worker = State.Get(oid)
		local x, _, z = Spring.GetUnitPosition(worker.unitID)
		local steps
		local goods, amount = InHand(worker)
		if goods then
			steps = self:Free(goods) >= amount and { { cmd = "CMD_RETURN" } }
		elseif self:Claim(worker, x, z) then
			steps = { { cmd = "CMD_FELL", targetOid = self.oid }, { cmd = "CMD_RETURN" } }
		end
		if steps then
			local task = Task:Create(steps, 1, "woodland")
			task.once = true
			task.buildingOid = self.oid
			task:AllocateWorker(oid)
		end
	end
end

Coppice.Count = function(self)
	local count = { [GAP] = 0, [GROWING] = 0, [STANDING] = 0, [LYING] = 0 }
	for _, tree in ipairs(self.trees) do
		if not tree.lost then count[tree.state] = count[tree.state] + 1 end
	end
	return count
end

Coppice.InfoLines = function(self)
	local lines = Building.InfoLines(self)
	if self.formed then
		local count = self:Count()
		table.insert(lines, 1, "trees " .. count[STANDING] .. ", growing " .. (count[GROWING] + count[LYING])
			.. ", room for " .. count[GAP] .. " more")
		local many = 0
		for _, tree in ipairs(self.trees) do if tree.firewood then many = many + 1 end end
		table.insert(lines, 2, many .. " of them for firewood")
	else
		table.insert(lines, 1, "mark out some trees: " .. #self.markers .. " markers of at least 3")
	end
	return lines
end

Coppice.Tick = function(self)
	RebuildIfLoaded()
	if not self.formed then return end
	self:Grow()
	for _, goods in ipairs(WOOD) do
		GG.HaulExcess(self, goods, math.max(math.floor(self:Capacity(goods) / 4), 1))
	end
	self:SendWorkers()
	local info = self:InfoLines()[1]
	if info ~= self.lastInfo then
		self.lastInfo = info
		self:SendInfo()
	end
end

Coppice.OnDestroyed = function(self)
	known[self] = nil
	self.formed = false
	local markers = self.markers
	self.markers, self.outline = {}, {}
	self:FindTrees() -- (lets go of them all)
	ClaimGround(self)
	for _, oid in ipairs(markers) do -- they are nothing without it
		local unitID = State.UnitOf(oid)
		if unitID then Spring.DestroyUnit(unitID, false, true) end
	end
end


-- COPPICEMARKER
-- As a field's post is, this is a part in the menu (customParams.partof) but not a sitepart:
-- it can be placed before the shelter is built.
local Marker = State.NewClass("coppicemarker", Building)
Marker.maxWorkers = 0
Marker.luaPlaced = true

local function Refuse(reason)
	Spring.Echo("[woodland] can't place that marker: " .. reason)
	return nil
end

Marker.Begin = function(cls, defName, x, y, z, facing)
	if not x then return nil end
	x, z = Snap(x), Snap(z)
	RebuildIfLoaded()
	if type(defName) ~= "string" then defName = UnitDefs[defName].name end
	local cp = UnitDefNames[defName].customParams
	local chosen = GG.Sites.Chosen(cp.partof)
	local result = FieldPlan.Try(GG.FieldPlans(), x, z, false, chosen and chosen.oid, "coppice")
	if not result.ok then return Refuse(result.reason) end
	local coppice = State.Get(result.plan.oid)
	local rules = SiteRules.FromParams(cp, "shelter", "marker")
	result = SiteRules.Try(rules, { coppice.xyz[1], coppice.xyz[3] }, x, z, GRID)
	if not result.ok then return Refuse(result.reason) end
	local marker = Building.Begin(cls, defName, x, y, z, 0, true) -- finished: there is nothing to build
	if marker then
		coppice:AddMarker(marker)
		marker:SendInfo() -- (now that it has a coppice)
	end
	return marker
end

Marker.InfoLines = function(self)
	return { "a corner of the coppice" }
end

Marker.SendInfo = function(self)
	Building.SendInfo(self)
	GG.Removable.Tell(self, State.Get(self.coppiceOid))
end

-- For the Remove button: see cmd_remove.lua
Marker.TryRemove = function(self)
	local result = FieldPlan.TryRemove(GG.FieldPlans(), { self.coppiceOid }, self.xyz[1], self.xyz[3])
	return result.ok, result.reason
end

Marker.OnDestroyed = function(self)
	local coppice = State.Get(self.coppiceOid)
	if coppice then coppice:RemoveMarker(self.oid) end
end


-- CMD_FELL, given to a woodman with the shelter as the target
-- Runtime only: walking[unitID] = {tree, x, z, frame, last}. x, z, frame: where it was when it
-- last got anywhere. last: the frame up to which its work has been counted, once it is there.
local walking = {}
local TOOLS = { [GAP] = "planting", [STANDING] = "axe" } -- see carried.lua. To pick up logs, none

local function AllowFell(unitID, shelterID)
	local worker, coppice = State.GetByUnit(unitID), State.GetByUnit(shelterID)
	return worker and worker.type == "worker" and coppice and coppice.type == "coppice"
		and worker.workplaceOid == coppice.oid and coppice.formed or false
end

-- Does the job at the tree. Returns true once the worker is done here
local function WorkAt(coppice, worker, tree)
	if tree.state == GAP then
		if tree.work < PLANT_FRAMES then return false end
		if NearBuilding(tree.x, tree.z) then
			tree.lost = true -- something has been built there since
			return true
		end
		tree.def = coppice:Species(tree.x, tree.z)
		StartGrowing(tree)
		coppice:Assign() -- (there is one more)
		return true
	elseif tree.state == STANDING then
		if tree.work < (tree.coppiced and CUT_FRAMES or FELL_FRAMES) then return false end
		tree.goods = GoodsOf(tree)
		tree.state, tree.logs, tree.work = LYING, tree.goods == "logs" and LOGS_PER_TREE or FIREWOOD_PER_TREE, 0
		Show(tree)
		return false
	elseif tree.state == LYING then
		if tree.work < LOAD_FRAMES then return false end
		local amount = Load(worker, tree.goods)
		if tree.goods == "logs" then
			amount = math.min(tree.logs, amount)
			if amount > 0 and worker:ReceiveResource("logs", amount) then tree.logs = tree.logs - amount end
		elseif amount > 0 and worker:ReceiveResource("firewood", amount) then
			tree.logs = tree.logs - 1
		end
		if tree.logs <= 0 then StartGrowing(tree, true) end
		return true
	end
	return true
end

-- Returns true when the worker is finished here
local function FellStep(unitID, shelterID)
	if not AllowFell(unitID, shelterID) then return true end
	local worker, coppice = State.GetByUnit(unitID), State.GetByUnit(shelterID)
	if InHand(worker) then return true end -- (a game saved on the way home)
	local x, _, z = Spring.GetUnitPosition(unitID)
	local frame = Spring.GetGameFrame()
	local tree = coppice:TreeOf(worker) or coppice:Claim(worker, x, z)
	if not tree then return true end
	local walk = walking[unitID]
	if not walk or walk.tree ~= tree then
		walk = { tree = tree, x = x, z = z, frame = frame }
		walking[unitID] = walk
	end

	local half = 0
	if tree.state == STANDING then
		local fd = FeatureDefs[live[tree] and Spring.ValidFeatureID(live[tree]) and Spring.GetFeatureDefID(live[tree]) or 0]
		half = fd and math.max(fd.xsize, fd.zsize) * 4 or 0
	end
	if not walk.last and Distance2(x, z, tree.x, tree.z) <= (half + REACHED) ^ 2 then walk.last = frame end
	-- an axe is in hand on the way there; nobody walks bent double to plant
	worker:Use((walk.last or tree.state == STANDING) and TOOLS[tree.state] or nil, walk.last ~= nil)
	if walk.last then
		tree.work = tree.work + frame - walk.last
		walk.last = frame
		return WorkAt(coppice, worker, tree)
	end

	if Distance2(x, z, walk.x, walk.z) > STUCK_DIST ^ 2 then
		walk.x, walk.z, walk.frame = x, z, frame
	elseif frame - walk.frame > STUCK_FRAMES then
		tree.skip = SKIP_TICKS -- can't get to it: try something else for a while
		return true
	end
	if not walk.sent or frame - walk.sent >= 60 then -- (each order plans a path)
		walk.sent = frame
		Spring.SetUnitMoveGoal(unitID, tree.x, Spring.GetGroundHeight(tree.x, tree.z), tree.z, half + REACH)
	end
	return false
end

function gadget:AllowCommand(unitID, unitDefID, teamID, cmdID, cmdParams, cmdOptions)
	if cmdID == CMD_FELL then
		local allowed = AllowFell(unitID, cmdParams[1])
		GG.Deliver.result[unitID] = allowed -- see cmd_deliver.lua
		return allowed
	end
	return true
end

function gadget:CommandFallback(unitID, unitDefID, teamID, cmdID, cmdParams, cmdOptions)
	if cmdID ~= CMD_FELL then return false end
	if not FellStep(unitID, cmdParams[1]) then return true, false end
	walking[unitID] = nil
	local worker = State.GetByUnit(unitID)
	if worker then
		worker.tree = nil
		worker:TaskNextCmd() -- back to the shelter
	end
	return true, true
end

function gadget:UnitDestroyed(unitID)
	walking[unitID] = nil
end

function gadget:GameFrame(n)
	if n % 10 == 0 then RebuildIfLoaded() end
end

function gadget:Initialize()
	RemoveStrayStages()
	Spring.SetCustomCommandDrawData(CMD_FELL, "Felling", {1,0.5,0,.8}, false)
end

-- When the gadgets are reloaded, coppices and all, the map should have its trees back
function gadget:Shutdown()
	UndoFeatures()
end

-- From gui_info_panel.lua:  indfirewood <unitID> <quarters, 0 to 4>
function gadget:RecvLuaMsg(msg, playerID)
	local unitID, quarters = msg:match("^indfirewood (%d+) ([0-4])$")
	if not unitID then return false end
	local _, _, spectator = Spring.GetPlayerInfo(playerID, false)
	local coppice = not spectator and State.GetByUnit(tonumber(unitID))
	if coppice and coppice.type == "coppice" then coppice:SetFirewood(tonumber(quarters)) end
	return true
end

-- For the dev command: what a map's features are taken for, and hurrying the trees along
GG.Woodland = {
	IsTree = Trees.Is,
	Check = RebuildIfLoaded, -- (for the tests: it is seen to every 10 frames)
	GrowAll = function()
		EachCoppice(function(coppice)
			for _, tree in ipairs(coppice.trees) do
				if tree.state == GROWING then tree.grown = tree.needs end
			end
		end)
	end,
}


else
-- UNSYNCED
end
