function gadget:GetInfo()
	return {
		name = "Builder's yard: ground",
		desc = "Trodden mud, with cart ruts in at the gate, under builder's yards",
		author = "FLOZi",
		date = "28 December 2026",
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
-- A Lua ground decal, as for the fields (gfx_fields.lua), and not the engine's own ground plate
-- (buildingGroundDecalType, as the cottage has): the engine fades those by build progress, and
-- the yard is kept at 1% built. See Scripts/Building.lua.
--------------------------------------------------------------------------------

local TEXTURE = "maindecal_5" -- unittextures/yard_ground.png: the fifth in graphics.decals in gamedata/resources.lua
local HALF = 72 -- elmos: half of what the picture covers. The top of it is the back of the yard (-z)
local HEIGHT_STEP, HEIGHT_SPARE = 16, 12

local YARD = UnitDefNames["log_buildersyard"].id

local decals = {} -- decals[unitID] = decal ID

local function Remove(unitID)
	if decals[unitID] then
		Spring.DestroyGroundDecal(decals[unitID])
		decals[unitID] = nil
	end
end

function gadget:UnitCreated(unitID, unitDefID)
	if unitDefID ~= YARD then return end
	Remove(unitID)
	local id = Spring.CreateGroundDecal()
	if not id then return end -- ground decals are turned off
	if not Spring.SetGroundDecalTexture(id, TEXTURE, true) then
		Spring.DestroyGroundDecal(id)
		Spring.Echo("[yard] can't draw its ground: yard_ground.png is not in the decal atlas")
		return
	end
	local x, y, z = Spring.GetUnitPosition(unitID)
	local angle = (Spring.GetUnitBuildFacing(unitID) or 0) * math.pi / 2
	local c, s = math.cos(angle), math.sin(angle)
	local function Corner(dx, dz) return x + dx * c + dz * s, z - dx * s + dz * c end
	-- It has to reach the highest and lowest ground under it
	local reach = 0
	local middle = Spring.GetGroundHeight(x, z)
	for dx = -HALF, HALF, HEIGHT_STEP do
		for dz = -HALF, HALF, HEIGHT_STEP do
			reach = math.max(reach, math.abs(Spring.GetGroundHeight(x + dx, z + dz) - middle))
		end
	end
	local x1, z1 = Corner(-HALF, -HALF)
	local x2, z2 = Corner(HALF, -HALF)
	local x3, z3 = Corner(HALF, HALF)
	local x4, z4 = Corner(-HALF, HALF)
	Spring.SetGroundDecalNormal(id, 0, 1, 0)
	Spring.SetGroundDecalQuadPosAndHeight(id, x1, z1, x2, z2, x3, z3, x4, z4, reach + HEIGHT_SPARE)
	Spring.SetGroundDecalTextureParams(id, 2 * HALF, 0) -- the whole picture, once
	Spring.SetGroundDecalTint(id, 0.5, 0.5, 0.5, 0.5) -- as it is
	Spring.SetGroundDecalAlpha(id, 1, 0)
	decals[unitID] = id
end

function gadget:UnitDestroyed(unitID)
	Remove(unitID)
end

function gadget:Initialize()
	for _, unitID in ipairs(Spring.GetAllUnits()) do -- after /luarules reload
		self:UnitCreated(unitID, Spring.GetUnitDefID(unitID))
	end
end

function gadget:Shutdown()
	for unitID in pairs(decals) do
		Spring.DestroyGroundDecal(decals[unitID])
	end
	decals = {}
end
