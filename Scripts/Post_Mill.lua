-- The windmill: its sails turn while it is grinding. Pieces: base; the building stages 1 (the
-- roundhouse, and the post in it), 2 (its roof), 3 (the body), 4 (steps and tailpole) and
-- 5 (the sails, on their shaft); buck, which 3 to 5 hang from, so that the body could be
-- turned into the wind; and shaft, which leans the sails back.
include "Building.lua"

local shaft, sails = piece("shaft", "5")

local LEAN = math.rad(14.56) -- the model's sails are upright, for the sake of the spin axis
local SPEED = math.rad(60) -- per second: 10 turns a minute
local ACCEL, DECEL = SPEED / (4 * 30), SPEED / (6 * 30) -- per frame: up to speed in 4 s, stopped in 6
local LINGER = 4000 -- ms: how long it has to be idle before the sails slow down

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

local CreateBuilding = script.Create
function script.Create()
	Turn(shaft, x_axis, -LEAN)
	CreateBuilding()
end
