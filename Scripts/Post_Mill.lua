-- The windmill: its sails turn while it is grinding, and its body turns into the wind.
-- Pieces: base; the building stages 1 (the roundhouse, and the post in it), 2 (its roof), 3 (the
-- body), 4 (steps and tailpole) and 5 (the sails, on their shaft); buck, which 3 to 5 hang from,
-- so that the body can turn on the post; and shaft, which leans the sails back.
include "Building.lua"

local buck, shaft, sails = piece("buck", "shaft", "5")

local LEAN = math.rad(14.56) -- the model's sails are upright, for the sake of the spin axis
local SPEED = math.rad(60) -- per second: 10 turns a minute
local ACCEL, DECEL = SPEED / (4 * 30), SPEED / (6 * 30) -- per frame: up to speed in 4 s, stopped in 6
local LINGER = 4000 -- ms: how long it has to be idle before the sails slow down

local TURN_SPEED = math.rad(3) -- per second: it is pushed round by hand, with the tailpole
local IGNORE = math.rad(15) -- nobody goes out to push it for a smaller shift of the wind than this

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
-- wind: where the wind comes from, in radians from the front of the unit (so whichever way the
-- mill was placed, it is the angle for buck)
function script.WindChanged(wind)
	if select(5, Spring.GetUnitHealth(unitID)) < 1 then
		facing = 0 -- it is built as it was placed, and turned once it is done
	elseif not facing then
		-- it was never a site: placed ready built, or loaded. So it has been in the wind already
		facing = wind
		Turn(buck, y_axis, wind)
	else
		local shift = (wind - facing + math.pi) % (2 * math.pi) - math.pi
		if math.abs(shift) >= IGNORE then
			facing = wind
			Turn(buck, y_axis, wind, TURN_SPEED) -- (goes the shorter way round)
		end
	end
end

local CreateBuilding = script.Create
function script.Create()
	Turn(shaft, x_axis, -LEAN)
	CreateBuilding()
end
