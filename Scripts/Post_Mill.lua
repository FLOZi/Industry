-- The windmill: its sails turn while it is grinding, and its body turns into the wind.
-- Pieces: base; the building stages 1 (the roundhouse, and the post in it), 2 (its roof), 3 (the
-- body), 4 (steps and tailpole) and 5 (the sails, on their shaft); buck, which 3 to 5 hang from,
-- so that the body can turn on the post; and shaft, which leans the sails back.
-- The post is not in the middle of the footprint but 40 elmos forward of it (see Production.lua).
include "Building.lua"

local buck, shaft, sails = piece("buck", "shaft", "5")

local LEAN = math.rad(14.56) -- the model's sails are upright, for the sake of the spin axis
local SPEED = math.rad(60) -- per second: 10 turns a minute
local ACCEL, DECEL = SPEED / (4 * 30), SPEED / (6 * 30) -- per frame: up to speed in 4 s, stopped in 6
local LINGER = 4000 -- ms: how long it has to be idle before the sails slow down

local TURN_SPEED = math.rad(3) -- per second: it is pushed round by hand, with the tailpole
local ARC = math.rad(35) -- how far it can turn each way: as far as its footprint has room for the tail
local IGNORE = math.rad(5) -- nobody goes out to push it round by less than this

-- How far the body is turned for a wind from `wind`: most for one from the side, and not at all
-- for one from the front or from right behind. (A real mill can turn all the way, but then it
-- could not have neighbours. Cutting the angle short, or dividing it, would send it from one end
-- to the other whenever the wind crossed over behind it.)
local function Turned(wind)
	return ARC * math.sin(wind)
end

local working = false
local idleCount = 0

-- Called by production.lua when the mill starts work or stops. It often stops for a moment,
-- when both of its folk are out fetching or it waits for wheat, and the sails turn through that.
function SetWorking(on)
	if on == working then return end
	working = on
	if on then
		Spin(sails, z_axis, SPEED, ACCEL) -- anticlockwise, seen from the front
	else
		idleCount = idleCount + 1
		local count = idleCount
		StartThread(function()
			Sleep(LINGER)
			if not working and count == idleCount then StopSpin(sails, z_axis, DECEL) end
		end)
	end
end

local facing -- where the body is turned to, or on its way to; nil until the wind has first been felt

-- Called by the engine when the mill is made, when it is finished, and then every 15 s.
-- wind: where the wind comes from, in radians from the front of the unit, whichever way it faces
function script.WindChanged(wind)
	local angle = Turned(wind)
	if select(5, Spring.GetUnitHealth(unitID)) < 1 then
		facing = 0 -- it is built as it was placed, and turned once it is done
	elseif not facing then
		-- it was never a site: placed ready built, or loaded. So it has been in the wind already
		facing = angle
		Turn(buck, y_axis, angle)
	elseif math.abs(angle - facing) >= IGNORE then
		facing = angle
		Turn(buck, y_axis, angle, TURN_SPEED)
	end
end

local CreateBuilding = script.Create
function script.Create()
	Turn(shaft, x_axis, -LEAN)
	CreateBuilding()
end
