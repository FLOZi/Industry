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
--                 ranging rod at the fourth (site_marks.lua, made by Tools/art/sitemarks), whose flag
--                 flies in the wind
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
local drawer, flagDrawer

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

--------------------------------------------------------------------------------
-- The flag on the rod. The idea is from Spring: 1944's flags (ModelMaterials/0_flags.lua), which had
-- waves run along them in the vertex shader; this is a shader of our own. It flies downwind, and more
-- wind makes it wave wider and faster, and hang less.
--------------------------------------------------------------------------------

local WRAP = 20 * math.pi -- ten turns of the first wave are 17 of the second, so nothing is seen when phase starts again
local FLAG_MOVES = [[
	uniform float phase;  // how far the waves have run, 0 to WRAP
	uniform float breeze; // 0 (still air) to 1
	const float POLE = 0.25;   // where the cloth begins, and how long it is: as in Tools/art/sitemarks/build.py,
	const float LENGTH = 4.95; // which has all of this again to draw it with
	void Move(inout vec4 place, inout vec3 normal) {
		float along = place.x - POLE;
		float u = along / LENGTH; // 0 at the pole, 1 at the free end
		// two waves across the cloth, running to the free end, and slanted, so that it is not too regular
		float a = 1.5 * along + 0.25 * place.y - phase;
		float b = 2.6 * along - 0.45 * place.y - 1.7 * phase;
		float wave = sin(a) + 0.35 * sin(b);
		float waveAlong = 1.5 * cos(a) + 0.91 * cos(b); // (its slopes)
		float waveUp = 0.25 * cos(a) - 0.1575 * cos(b);
		// none at the pole, and more towards the end
		float size = mix(0.2, 0.5, breeze);
		float grow = size * u * (1.5 - 0.5 * u);
		float growAlong = size * (1.5 - u) / LENGTH;
		// it hangs, and so reaches less far
		float sag = mix(0.5, 0.08, breeze);
		place.x -= 0.6667 * sag * sag * u * u * u * LENGTH;
		place.y -= sag * u * u * LENGTH;
		place.z = grow * wave;
		// the normal is square to both slopes; the back of the cloth is triangles of its own, facing -z
		vec3 slopeAlong = vec3(1.0 - 2.0 * sag * sag * u * u, -2.0 * sag * u, growAlong * wave + grow * waveAlong);
		vec3 slopeUp = vec3(0.0, 1.0, grow * waveUp);
		normal = normalize(cross(slopeAlong, slopeUp)) * sign(normal.z);
	}
]]
local STRONG_WIND = 20 -- the wind's strength at which breeze is 1 (maps have 5 to 25 unless they say otherwise)
local SLOW_WAVES, FAST_WAVES = 0.09, 0.33 -- how far the waves run in a frame (radians), in still air and a strong wind
local TURN_TIME = 60 -- frames: about how long the flag takes to follow the wind
local LONG_AGO = 150 -- frames: if none has been drawn for as long as this it need not turn, but starts as the wind is

local wind = { heading = 0, breeze = 0, phase = 0 } -- heading in radians, for gl.Rotate: 0 flies east. at = when it was last worked out

-- Follow the wind. By the game's time, so that it stops when paused; phase is added to and not worked
-- out from the time, or the waves would jump when their speed changes.
local function UpdateWind()
	local now = Spring.GetGameFrame() + Spring.GetFrameTimeOffset()
	local passed = now - (wind.at or -math.huge)
	if passed <= 0 and passed > -LONG_AGO then return end -- (paused, or drawn a moment ahead of the frame that came next)
	local _, _, _, strength, dx, _, dz = Spring.GetWind()
	local breeze = math.min(strength / STRONG_WIND, 1)
	local heading = (dx == 0 and dz == 0) and wind.heading or math.atan2(-dz, dx)
	wind.at = now
	if math.abs(passed) >= LONG_AGO then
		wind.heading, wind.breeze = heading, breeze
		return
	end
	local share = 1 - math.exp(-passed / TURN_TIME)
	local turn = (heading - wind.heading + math.pi) % (2 * math.pi) - math.pi -- the short way round
	wind.heading = (wind.heading + turn * share) % (2 * math.pi)
	wind.breeze = wind.breeze + (breeze - wind.breeze) * share
	wind.phase = (wind.phase + passed * (SLOW_WAVES + (FAST_WAVES - SLOW_WAVES) * wind.breeze)) % WRAP
end

local ROD_CORNER = 4 -- the nearest to the usual view
local function StandAt(corner)
	gl.Translate(corner.x, math.max(Spring.GetGroundHeight(corner.x, corner.z), 0), corner.z)
end

local function DrawMarks()
	local marked = {}
	for _, site in pairs(sites) do
		if site.marked and Spring.IsSphereInView(site.x, site.y, site.z, site.radius) then marked[#marked + 1] = site end
	end
	if #marked == 0 then return end

	drawer:Begin()
	for _, site in ipairs(marked) do
		for i, corner in ipairs(site.corners) do
			gl.PushMatrix()
			StandAt(corner)
			drawer:Draw(i == ROD_CORNER and "rod" or "peg")
			gl.PopMatrix()
		end
	end
	drawer:End()

	UpdateWind()
	flagDrawer:Begin()
	flagDrawer:Set("breeze", wind.breeze)
	for _, site in ipairs(marked) do
		gl.PushMatrix()
		StandAt(site.corners[ROD_CORNER])
		gl.Rotate(math.deg(wind.heading), 0, 1, 0)
		flagDrawer:Set("phase", (wind.phase + site.x * 0.37 + site.z * 0.61) % WRAP) -- (so that no two keep step)
		flagDrawer:Draw("flag")
		gl.PopMatrix()
	end
	flagDrawer:End()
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
	flagDrawer = Shapes.New(MARKS, "unittextures/site_marks.png", "sites' flags", FLAG_MOVES)
end

function gadget:Shutdown()
	gadgetHandler:RemoveSyncAction("SiteStage")
	for _, site in pairs(sites) do
		if site.plate then Spring.DestroyGroundDecal(site.plate) end
	end
	sites = {}
	drawer:Delete()
	flagDrawer:Delete()
end
