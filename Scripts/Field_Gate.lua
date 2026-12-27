-- The gate of a field: swings open for folk who are coming through, away from them, and
-- shuts behind them. Pieces: base (the posts) and its child gate (what swings), whose
-- origin is on the hinge line; and peg, which marks the spot until it is built. The front of the model (+z) is the outside of the field.
include "Building.lua"

local base, gate, peg = piece("base", "gate", "peg")

local OPEN_ANGLE = math.rad(85) -- it would hit its post at 97
local OPEN_SPEED, SHUT_SPEED = math.rad(130), math.rad(70) -- per second
local HALF_WIDTH = 14 -- elmos from the middle of the gate to its posts
local NOTICE = 48 -- how far in front of it, or behind, folk are when it starts to open
local CLEAR = 28 -- how far they have to be before it can shut: the reach of its swing
local CHECK_TIME, SHUT_DELAY = 200, 800 -- ms

local turned = 0 -- how far base has been turned from the way it was placed

-- Called by production_fields.lua when the field takes shape. heading: which way is out of
-- the field, as an angle from +z towards +x
function FaceOut(heading)
	turned = heading - Spring.GetUnitBuildFacing(unitID) * math.pi / 2
	Turn(base, y_axis, turned)
end

-- Looks for folk on the move near the gate. Returns
--   coming   1 if one is about to come through from the front, -1 from the back, or nil
--   near     is there one in the way of its swing?
local function LookOut()
	local x, _, z = Spring.GetUnitPosition(unitID)
	local heading = turned + Spring.GetUnitBuildFacing(unitID) * math.pi / 2
	local outX, outZ = math.sin(heading), math.cos(heading)
	local coming, near
	for _, otherID in ipairs(Spring.GetUnitsInCylinder(x, z, NOTICE + HALF_WIDTH)) do
		local vx, _, vz, speed = Spring.GetUnitVelocity(otherID)
		if otherID ~= unitID and speed and speed > 0.1 then -- (idle folk stand about by gates)
			local ox, _, oz = Spring.GetUnitPosition(otherID)
			ox, oz = ox - x, oz - z
			local front = ox * outX + oz * outZ
			local along = ox * outZ - oz * outX
			if math.abs(along) < HALF_WIDTH then
				near = near or math.abs(front) < CLEAR
				local side = front >= 0 and 1 or -1
				-- towards it, and not just walking past
				local towards = -side * (vx * outX + vz * outZ)
				if not coming and math.abs(front) < NOTICE and towards > speed * 0.4 then
					coming = side
				end
			end
		end
	end
	return coming, near
end

local function Watch()
	while select(5, Spring.GetUnitHealth(unitID)) < 1 do
		Sleep(500)
	end
	local open, quiet = false, 0
	while true do
		local coming, near = LookOut()
		if coming and not open then
			open = true
			Turn(gate, y_axis, coming * OPEN_ANGLE, OPEN_SPEED)
		end
		quiet = (coming or near) and 0 or quiet + CHECK_TIME
		if open and quiet >= SHUT_DELAY then
			open = false
			Turn(gate, y_axis, 0, SHUT_SPEED)
		end
		Sleep(CHECK_TIME)
	end
end

local CreateBuilding = script.Create
function script.Create()
	AppearWhenBuilt(peg, base, gate)
	StartThread(Watch)
	CreateBuilding()
end
