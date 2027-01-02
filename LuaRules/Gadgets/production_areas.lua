function gadget:GetInfo()
	return {
		name = "Marked-out areas",
		desc = "Ground that is marked out with pegs, for a building's folk to work: coppices, clay pits",
		author = "FLOZi",
		date = "31 December 2026",
		license = "GNU GPL v2",
		layer = 0,
		enabled = true
	}
end

if not (gadgetHandler:IsSyncedCode()) then return end
--SYNCED

--------------------------------------------------------------------------------
-- NOTE: named to load AFTER manager_workers.lua, whose Building it builds on, and before the gadgets that use it.
--
-- The markers are chosen from the building's menu, as posts are from a field's gate, and are the corners of the
-- ground that is its to work: three or more make an outline (LuaRules/Includes/fieldplan.lua). The building is not a
-- corner, and need not be inside. Markers are free and stand at once. They can be added at any time, and taken away
-- (the Remove button: cmd_remove.lua).
--
--   GG.Areas.Give(cls, kind)   makes a class of building one that has such an area. kind: as in fieldplan.lua
--        It has   markers    oids, in order round it
--                 outline    { {x, z}, ... }, and formed: whether there is one
--        It needs  Form()    called when the markers have changed. To call self:Outline() first
--   class areamarker           for the markers. Make a class of it for each kind, with
--        kind, anchorName, areaName   the last two for what the player is told
--        and in the unitdef customParams partof = the building, within = squares
--        Its areaOid is the building's
--   GG.Areas.Claim(name, area)                 keeps other buildings off it (and lets go of it, if it has not formed)
--   GG.Areas.NearBuilding(x, z, margin)        is there a building that near?
--------------------------------------------------------------------------------

local State = GG.State
local Building = State.classes.building
local FieldShape = VFS.Include("LuaRules/Includes/fieldshape.lua", nil, VFS.ZIP)
local FieldPlan = VFS.Include("LuaRules/Includes/fieldplan.lua", nil, VFS.ZIP)
local SiteRules = VFS.Include("LuaRules/Includes/siterules.lua", nil, VFS.ZIP)

local GRID = 16

local function Snap(x)
	return math.floor(x / GRID) * GRID + GRID / 2
end

local Area = {}
Area.formed = false

Area.Corners = function(self)
	local corners = {}
	for i, oid in ipairs(self.markers) do
		local xyz = State.Get(oid).xyz
		corners[i] = { x = xyz[1], z = xyz[3] }
	end
	return corners
end

Area.AddMarker = function(self, marker)
	local _, index = FieldPlan.Insert(self:Corners(), marker.xyz[1], marker.xyz[3])
	if not index then return false end
	table.insert(self.markers, index, marker.oid)
	marker.areaOid = self.oid
	self:Form()
	return true
end

Area.RemoveMarker = function(self, oid)
	for i = #self.markers, 1, -1 do
		if self.markers[i] == oid then table.remove(self.markers, i) end
	end
	self:Form()
end

-- The outline from the markers
Area.Outline = function(self)
	self.outline = FieldPlan.Shape(self:Corners()) or {}
	self.formed = #self.outline >= 3
end

-- The building has gone: the markers are nothing without it
Area.Unmark = function(self)
	local markers = self.markers
	self.markers, self.outline, self.formed = {}, {}, false
	for _, oid in ipairs(markers) do
		local unitID = State.UnitOf(oid)
		if unitID then Spring.DestroyUnit(unitID, false, true) end
	end
end

local function Give(cls, kind)
	for name, value in pairs(Area) do cls[name] = value end
	cls.Init = function(self)
		self.markers, self.outline = {}, {}
	end
	-- For fieldplan.lua and the preview
	cls.Plan = function(self)
		return { oid = self.oid, kind = kind, formed = self.formed, open = true, corners = self:Corners(), outline = self.outline }
	end
end

local function Claim(name, area)
	if area and area.formed then
		local xs, zs = FieldShape.Squares(area.outline, GG.BuildingMask.SQUARE)
		GG.BuildingMask.Claim(name, xs, zs, { bars = { "normal" } })
	else
		GG.BuildingMask.Release(name)
	end
end

local function NearBuilding(x, z, margin)
	local near = false
	State.ForEach(function(obj)
		if near or not obj.workers or obj.areaOid then return end
		local ud = UnitDefNames[obj.defName]
		local half = SiteRules.Half(ud.xsize * 4, ud.zsize * 4, obj.facing)
		near = math.abs(obj.xyz[1] - x) < half[1] + margin and math.abs(obj.xyz[3] - z) < half[2] + margin
	end)
	return near
end


-- AREAMARKER
-- As a field's post is, this is a part in the menu (customParams.partof) but not a sitepart:
-- it can be placed before the building is built.
local Marker = State.NewClass("areamarker", Building)
Marker.maxWorkers = 0
Marker.hasWorks = false -- (a corner of an area, and the area is the building's)
Marker.luaPlaced = true

local function Refuse(reason)
	Spring.Echo("[areas] can't place that marker: " .. reason)
	return nil
end

Marker.Begin = function(cls, defName, x, y, z, facing)
	if not x then return nil end
	x, z = Snap(x), Snap(z)
	if type(defName) ~= "string" then defName = UnitDefs[defName].name end
	local cp = UnitDefNames[defName].customParams
	local chosen = GG.Sites.Chosen(cp.partof)
	local result = FieldPlan.Try(GG.FieldPlans(), x, z, false, chosen and chosen.oid, cls.kind)
	if not result.ok then return Refuse(result.reason) end
	local area = State.Get(result.plan.oid)
	local rules = GG.Sites.WorksOf(area):Rules(defName)
	rules.anchorName = cls.anchorName
	result = SiteRules.Try(rules, { area.xyz[1], area.xyz[3] }, x, z, GRID)
	if not result.ok then return Refuse(result.reason) end
	local marker = Building.Begin(cls, defName, x, y, z, 0, true) -- finished: there is nothing to build
	if marker then
		area:AddMarker(marker)
		marker:SendInfo() -- (now that it has one)
	end
	return marker
end

Marker.InfoLines = function(self)
	return { "a corner of the " .. self.areaName }
end

Marker.SendInfo = function(self)
	Building.SendInfo(self)
	GG.Removable.Tell(self, State.Get(self.areaOid))
end

-- For the Remove button: see cmd_remove.lua
Marker.TryRemove = function(self)
	local result = FieldPlan.TryRemove(GG.FieldPlans(), { self.areaOid }, self.xyz[1], self.xyz[3])
	return result.ok, result.reason
end

Marker.OnDestroyed = function(self)
	local area = State.Get(self.areaOid)
	if area then area:RemoveMarker(self.oid) end
end

GG.Areas = { Give = Give, Claim = Claim, NearBuilding = NearBuilding }
