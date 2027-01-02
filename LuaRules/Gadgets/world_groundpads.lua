function gadget:GetInfo()
	return {
		name = "Ground pads",
		desc = "Level ground for a building that is to stand on a hillside, sloping off to the ground as it was",
		author = "FLOZi",
		date = "2 January 2027",
		license = "GNU GPL v2",
		layer = 0,
		enabled = true
	}
end

if not gadgetHandler:IsSyncedCode() then return end
--SYNCED

--------------------------------------------------------------------------------
-- The engine levels the ground under a building's footprint and no further, which on a hillside leaves banks that folk can't
-- climb right at its walls. A pad is level for a little way round it as well, and then goes over into the hillside
-- bit by bit. It is always worked out from the ground as the map has it.
--
--   GG.GroundPads.Make(x, z, halfX, halfZ)   for a building with its front to the south. Before the building is made
--   GG.GroundPads.Apply()                    after a load, before the units are made: does what is not done already
--------------------------------------------------------------------------------

local State = GG.State
local SQUARE = 8 -- elmos between the heights that make up the ground
local SIDE, FRONT = 8, 16 -- elmos that are level beyond the footprint
local BLEND = 96 -- and from there to where the ground is as it was
local LIFT = 3 -- above the ground in the middle: less of a bank in front, where the hill goes up, and more behind

-- class groundpad: x1, x2, z1, z2 (what is level), height
local Pad = State.NewClass("groundpad")

local function HeightAt(pad, x, z)
	local dx = math.max(pad.x1 - x, x - pad.x2, 0)
	local dz = math.max(pad.z1 - z, z - pad.z2, 0)
	local t = math.min(math.sqrt(dx * dx + dz * dz) / BLEND, 1)
	local was = Spring.GetGroundOrigHeight(x, z)
	return pad.height + (was - pad.height) * t * t * (3 - 2 * t)
end

local function Shape(pad)
	Spring.SetHeightMapFunc(function()
		for x = math.max(math.ceil((pad.x1 - BLEND) / SQUARE) * SQUARE, 0), math.min(pad.x2 + BLEND, Game.mapSizeX), SQUARE do
			for z = math.max(math.ceil((pad.z1 - BLEND) / SQUARE) * SQUARE, 0), math.min(pad.z2 + BLEND, Game.mapSizeZ), SQUARE do
				Spring.SetHeightMap(x, z, HeightAt(pad, x, z))
			end
		end
	end)
end

-- (an engine save has the ground in it, and after a quick load it is still there: what has been built on the slopes since is left alone)
local function IsThere(pad)
	return math.abs(Spring.GetGroundHeight(pad.x1, pad.z1) - pad.height) < 0.5
		and math.abs(Spring.GetGroundHeight(pad.x2, pad.z2) - pad.height) < 0.5
end

GG.GroundPads = {
	Make = function(x, z, halfX, halfZ)
		local pad = State.Create(Pad)
		pad.x1, pad.x2, pad.z1, pad.z2 = x - halfX - SIDE, x + halfX + SIDE, z - halfZ - SIDE, z + halfZ + FRONT
		pad.height = Spring.GetGroundOrigHeight(x, z) + LIFT
		Shape(pad)
		return pad
	end,
	Apply = function()
		State.ForEach(function(o)
			if o.type == "groundpad" and not IsThere(o) then Shape(o) end
		end)
	end,
}
