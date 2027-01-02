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
-- A building can have several areas, as many as its unitdef says (customParams.areas; 1 if it does not). Each is an
-- object of its own, of class `area`, that has its corners and its outline. What is done there (trees, holes) is the building's
-- affair: it keeps one list for all of them.
--
-- The markers are chosen from the building's menu, as posts are from a field's gate, and are the corners of an area:
-- three or more make an outline (LuaRules/Includes/fieldplan.lua). The building is not a corner, and need not be inside.
-- Markers are free and stand at once. They can be added at any time, and taken away (the Remove button: cmd_remove.lua).
--
-- WHICH AREA a marker goes to is settled when it is chosen (GG.Sites.ChosenArea), and holds for as many as are then placed
-- with shift held:
--   from the building's menu   the area in hand, which has no outline yet. There always is one, with no corners to begin
--                              with, unless the building has all it can
--   from a marker's own menu   that marker's area
--
--   area   kind         as in fieldplan.lua
--          anchorOid    the building
--          markers      oids, in order round it
--          outline      { {x, z}, ... }, and formed: whether there is one
--
--   GG.Areas.Give(cls, kind)   makes a class of building one that has such areas
--        It has   areas         oids
--                 formed        whether any of them has an outline
--                 :Formed()     those that do     :AreaAt(x, z)   the one of those that this is in
--                 :InHand()     the one in hand, nil if there can be no more
--                 :ToMark()     for the player: what there is still to mark out, or nil
--                 :Unmark()     does away with them all
--        It needs  Form()       called when the markers have changed
--   class areamarker           for the markers. Make a class of it for each kind, with
--        kind, anchorName, areaName   the last two for what the player is told
--        and in the unitdef customParams partof = the building, within = squares
--        Its areaOid is that of its area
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

-- AREA
local Area = State.NewClass("area")
Area.formed = false
Area.Init = function(self)
	self.markers, self.outline = {}, {}
end

Area.Anchor = function(self)
	return State.Get(self.anchorOid)
end

Area.Corners = function(self)
	local corners = {}
	for i, oid in ipairs(self.markers) do
		local xyz = State.Get(oid).xyz
		corners[i] = { x = xyz[1], z = xyz[3] }
	end
	return corners
end

-- For fieldplan.lua and the preview
Area.Plan = function(self)
	return { oid = self.oid, kind = self.kind, anchorOid = self.anchorOid, formed = self.formed, open = true,
		corners = self:Corners(), outline = self.outline }
end

-- The markers have changed
Area.Reshape = function(self)
	self.outline = FieldPlan.Shape(self:Corners()) or {}
	self.formed = #self.outline >= 3
	local anchor = self:Anchor()
	if anchor then anchor:TidyAreas(); anchor:Form() end
end

Area.AddMarker = function(self, marker)
	local _, index = FieldPlan.Insert(self:Corners(), marker.xyz[1], marker.xyz[3])
	if not index then return false end
	table.insert(self.markers, index, marker.oid)
	marker.areaOid = self.oid
	self:Reshape()
	return true
end

Area.RemoveMarker = function(self, oid)
	for i = #self.markers, 1, -1 do
		if self.markers[i] == oid then table.remove(self.markers, i) end
	end
	self:Reshape()
end


-- WHAT A BUILDING WITH AREAS HAS
local Holder = {}
Holder.formed = false

local function AreasOf(self)
	local areas = {}
	for i, oid in ipairs(self.areas) do areas[i] = State.Get(oid) end
	return areas
end

Holder.MaxAreas = function(self)
	return tonumber(UnitDefNames[self.defName].customParams.areas) or 1
end

Holder.Formed = function(self)
	local formed = {}
	for _, area in ipairs(AreasOf(self)) do
		if area.formed then formed[#formed + 1] = area end
	end
	return formed
end

Holder.AreaAt = function(self, x, z)
	for _, area in ipairs(AreasOf(self)) do
		if area.formed and FieldShape.Contains(area.outline, x, z) then return area end
	end
	return nil
end

-- Of those with no outline, the one with the most corners
Holder.InHand = function(self)
	local best
	for _, area in ipairs(AreasOf(self)) do
		if not area.formed and (not best or #area.markers > #best.markers) then best = area end
	end
	return best
end

-- Sees to it that there is one in hand if there can be, and not two with no corners
Holder.TidyAreas = function(self)
	local inHand = self:InHand()
	for i = #self.areas, 1, -1 do
		local area = State.Get(self.areas[i])
		if area ~= inHand and #area.markers == 0 then
			table.remove(self.areas, i)
			State.Remove(area.oid)
		end
	end
	if not inHand and #self.areas < self:MaxAreas() then
		local area = State.Create(Area)
		area.kind, area.anchorOid = self.areaKind, self.oid
		self.areas[#self.areas + 1] = area.oid
	end
	self.formed = #self:Formed() > 0
end

Holder.ToMark = function(self)
	local inHand = self:InHand()
	local n = inHand and #inHand.markers or 0
	if self.formed and n == 0 then return nil end
	return (self.formed and "another is begun: " or "") .. n .. " markers of at least 3"
end

-- The building has gone: the markers are nothing without it
Holder.Unmark = function(self)
	local areas = AreasOf(self)
	self.areas, self.formed = {}, false
	for _, area in ipairs(areas) do State.Remove(area.oid) end
	for _, area in ipairs(areas) do
		for _, oid in ipairs(area.markers) do
			local unitID = State.UnitOf(oid)
			if unitID then Spring.DestroyUnit(unitID, false, true) end
		end
	end
end

local function Give(cls, kind)
	for name, value in pairs(Holder) do cls[name] = value end
	cls.areaKind = kind
	cls.Init = function(self)
		self.areas = {}
	end
	cls.Begin = function(...)
		local building = cls.parent.Begin(...)
		if building then building:TidyAreas() end
		return building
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
	local result = FieldPlan.Try(GG.FieldPlans(), x, z, false, GG.Sites.ChosenArea(cp.partof), cls.kind)
	if not result.ok then return Refuse(result.reason) end
	local area = State.Get(result.plan.oid)
	local anchor = area:Anchor()
	local rules = GG.Sites.WorksOf(anchor):Rules(defName)
	rules.anchorName = cls.anchorName
	result = SiteRules.Try(rules, { anchor.xyz[1], anchor.xyz[3] }, x, z, GRID)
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
	local area = State.Get(self.areaOid)
	GG.Removable.Tell(self, area and area:Anchor())
	-- (it has a menu: another of its kind, for the same area. See gui_site_parts.lua)
	if self.unitID then Spring.SetUnitRulesParam(self.unitID, "addsTo", 1, { public = true }) end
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
