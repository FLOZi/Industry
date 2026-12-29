function gadget:GetInfo()
	return {
		name = "Building sites: outline and ground",
		desc = "A white outline and a surveyor's pegs where a building will be, and its ground plate from the first delivery",
		author = "FLOZi",
		date = "29 December 2026",
		license = "GNU GPL v2",
		layer = 0,
		enabled = true
	}
end

if (gadgetHandler:IsSyncedCode()) then
	return false
end
--UNSYNCED

--------------------------------------------------------------------------------
-- Building.ShowSite (manager_workers.lua) says how far each building site has got, and again for all of
-- them after a game is loaded:
--   SiteStage  unitID, stage
--     placed      nothing has been delivered: only the outline, a peg at three of its corners and a
--                 ranging rod with a flag at the fourth (site_marks.lua, made by Tools/art/sitemarks)
--     delivered   some of its materials are there: its ground plate as well
--     building    work has begun: only the ground plate. With no plate to show where it will be, the
--                 outline stays until it is finished
--     finished    nothing: the engine draws the plate from here on, and it costs us no more
-- Fields and their posts have looks of their own (gui_fields.lua) and are never heard of here.
--
-- The plate is a Lua ground decal, as the engine fades a building's own in by its build progress. (Making
-- the engine's more solid with SetGroundDecalAlpha is no way round that: it takes no notice of changes in
-- progress of less than 5%, so a new site's may stay at nothing at all.) It is put exactly where the engine puts its own (MoveSolidObject in
-- GroundDecalHandler.cpp), so that nothing is seen to change when the engine takes over.
--------------------------------------------------------------------------------

local SiteRules = VFS.Include("LuaRules/Includes/siterules.lua", nil, VFS.ZIP)
local GroundLine = VFS.Include("LuaRules/Includes/groundline.lua", nil, VFS.ZIP)
local Shapes = VFS.Include("LuaRules/Includes/shapes.lua", nil, VFS.ZIP)
local MARKS = VFS.Include("LuaRules/Configs/site_marks.lua")

local SQUARE = 8 -- elmos: the engine's own squares, which xsize is in
local LINE_WIDTH = 2
local HEIGHT_SPARE = 25 -- as the engine has it

local sites = {} -- sites[unitID] = { x, y, z, radius, corners, plate = decal ID or nil, outlined, marked }
local drawer

-- Its ground plate, or nil if it has none (or ground decals are turned off)
local function MakePlate(unitID, ud)
	local texture = ud.customParams.groundplate -- (put there by unitdefs_post.lua)
	if not texture then return nil end
	local id = Spring.CreateGroundDecal()
	if not id then return nil end
	if not Spring.SetGroundDecalTexture(id, texture, true) then
		Spring.DestroyGroundDecal(id)
		Spring.Echo("[sites] can't draw the ground of " .. ud.name .. ": " .. texture .. " is not in the decal atlas")
		return nil
	end
	local x, _, z = Spring.GetUnitPosition(unitID)
	x, z = math.floor(x / SQUARE) * SQUARE, math.floor(z / SQUARE) * SQUARE
	local hx, hz = ud.buildingDecalSizeX * SQUARE, ud.buildingDecalSizeY * SQUARE -- (half of it: they are in footprint squares)
	local middle, reach = Spring.GetGroundHeight(x, z), 0
	for _, c in ipairs({ { -hx, -hz }, { hx, -hz }, { hx, hz }, { -hx, hz } }) do
		reach = math.max(reach, math.abs(Spring.GetGroundHeight(x + c[1], z + c[2]) - middle))
	end
	Spring.SetGroundDecalQuadPosAndHeight(id, x - hx, z - hz, x + hx, z - hz, x + hx, z + hz, x - hx, z + hz, reach + HEIGHT_SPARE)
	Spring.SetGroundDecalRotation(id, -(Spring.GetUnitBuildFacing(unitID) or 0) * math.pi / 2)
	Spring.SetGroundDecalTint(id, 0.5, 0.5, 0.5, 0.5) -- as it is
	Spring.SetGroundDecalAlpha(id, 1, 0)
	return id
end

local function NewSite(unitID, ud)
	local x, y, z = Spring.GetUnitPosition(unitID)
	local half = SiteRules.Half(ud.xsize * SQUARE / 2, ud.zsize * SQUARE / 2, Spring.GetUnitBuildFacing(unitID))
	local hx, hz = half[1], half[2]
	return {
		x = x, y = y, z = z, radius = math.sqrt(hx * hx + hz * hz),
		corners = { { x = x - hx, z = z - hz }, { x = x + hx, z = z - hz }, { x = x + hx, z = z + hz }, { x = x - hx, z = z + hz } },
	}
end

local function Remove(unitID)
	local site = sites[unitID]
	if not site then return end
	if site.plate then Spring.DestroyGroundDecal(site.plate) end
	sites[unitID] = nil
end

local function SiteStage(_, unitID, stage)
	if stage == "finished" or not Spring.ValidUnitID(unitID) then
		Remove(unitID)
		return
	end
	local ud = UnitDefs[Spring.GetUnitDefID(unitID)]
	local site = sites[unitID] or NewSite(unitID, ud)
	sites[unitID] = site
	if stage ~= "placed" and not site.plate then
		site.plate = MakePlate(unitID, ud)
	end
	site.marked = stage == "placed"
	site.outlined = stage ~= "building" or not site.plate
end

function gadget:UnitDestroyed(unitID)
	Remove(unitID)
end

-- The rod is at the corner nearest to the usual view, and its flag flies east
local ROD_CORNER = 4
local function DrawMarks()
	local drawing = false
	for _, site in pairs(sites) do
		if site.marked and Spring.IsSphereInView(site.x, site.y, site.z, site.radius) then
			if not drawing then
				drawing = true
				drawer:Begin()
			end
			for i, corner in ipairs(site.corners) do
				gl.PushMatrix()
				gl.Translate(corner.x, math.max(Spring.GetGroundHeight(corner.x, corner.z), 0), corner.z)
				drawer:Draw(i == ROD_CORNER and "rod" or "peg")
				gl.PopMatrix()
			end
		end
	end
	if drawing then drawer:End() end
end

function gadget:DrawWorld()
	if not next(sites) then return end
	gl.DepthTest(true) -- (hidden behind hills and buildings, as the fields' lines are)
	for _, site in pairs(sites) do
		if site.outlined and Spring.IsSphereInView(site.x, site.y, site.z, site.radius) then
			GroundLine.Outline(site.corners, GroundLine.WHITE, LINE_WIDTH)
		end
	end
	gl.LineWidth(1)
	gl.Color(1, 1, 1, 1)
	DrawMarks()
end

function gadget:Initialize()
	gadgetHandler:AddSyncAction("SiteStage", SiteStage)
	drawer = Shapes.New(MARKS, "unittextures/site_marks.png", "sites")
end

function gadget:Shutdown()
	gadgetHandler:RemoveSyncAction("SiteStage")
	for _, site in pairs(sites) do
		if site.plate then Spring.DestroyGroundDecal(site.plate) end
	end
	sites = {}
	drawer:Delete()
end
