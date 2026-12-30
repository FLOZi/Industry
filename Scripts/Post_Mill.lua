-- The windmill: its sails turn while it is grinding, and its body turns into the wind.
-- Pieces: base; the building stages 1 (the roundhouse, and the post in it), 2 (its roof), 3 (the
-- body), 4 (steps and tailpole) and 5 (the sails, on their shaft); buck, which 3 to 5 hang from,
-- so that the body can turn on the post; shaft, which leans the sails back; and two empty ones at the end of
-- the tailpole, push_west and push_east, where someone stands to push it that way (west and east for a mill
-- that faces south): customParams.stations in the unitdef, and LuaRules/Gadgets/production_stations.lua.
-- The post is not in the middle of the footprint but 40 elmos forward of it (see Production.lua).
include "Building.lua"

local buck, shaft, sails = piece("buck", "shaft", "5")
local pushWest, pushEast = piece("push_west", "push_east")

local LEAN = math.rad(14.56) -- the model's sails are upright, for the sake of the spin axis
local SPEED = math.rad(60) -- per second: 10 turns a minute
local ACCEL, DECEL = SPEED / (4 * 30), SPEED / (6 * 30) -- per frame: up to speed in 4 s, stopped in 6
local LINGER = 4000 -- ms: how long it has to be idle before the sails slow down

-- Per second. It is pushed round by hand, with the tailpole, by someone who walks behind it. This is the only number
-- for how fast: their legs go by how fast they are really taken along (Push in Folk.lua), some 7 elmos a second
local TURN_SPEED = math.rad(4)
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

-- It is turned by one of the mill's own folk, and only while they are there to push. If nobody is, it waits as it is.
local felt = false -- the wind, yet
local goal -- where it is to be turned to, or nil if it is well as it is
local pushing = false -- it is on its way there

-- Where it is now, from -pi to pi
local function Facing()
	local _, angle = Spring.UnitScript.GetPieceRotation(buck)
	return (angle + math.pi) % (2 * math.pi) - math.pi
end

local function Stop()
	if pushing then Turn(buck, y_axis, Facing()) end
	pushing = false
end

-- Called by the engine when the mill is made, when it is finished, and then every 15 s.
-- wind: where the wind comes from, in radians from the front of the unit, whichever way it faces
function script.WindChanged(wind)
	local angle = Turned(wind)
	if select(5, Spring.GetUnitHealth(unitID)) < 1 then
		felt = true -- it is built as it was placed, and turned once it is done
	elseif not felt then
		-- it was never a site: placed ready built, or loaded. So it has been in the wind already
		felt = true
		Turn(buck, y_axis, angle)
	elseif not (pushing and math.abs(angle - goal) < IGNORE) then -- (or else it is as good as where it is going)
		local at = Facing()
		local before = goal
		goal = math.abs(angle - at) >= IGNORE and angle or nil
		if pushing and goal and (goal > at) == (before > at) then
			Turn(buck, y_axis, goal, TURN_SPEED) -- further, or not so far
		else
			Stop()
		end
	end
end

-- Called by production_stations.lua every tick, and when someone comes or goes. at: the piece where someone is
-- pushing, or nil. Returns the piece where someone should be, or nil, and where the body has got to
function OnCall(at)
	local angle = Facing()
	if goal and math.abs(goal - angle) < 0.001 then goal, pushing = nil, false end
	if not goal then return nil end
	-- turning it to the left (more) takes the tail to the west
	local wanted = goal > angle and "push_west" or "push_east"
	if at ~= wanted then
		Stop()
	elseif not pushing then
		pushing = true
		Turn(buck, y_axis, goal, TURN_SPEED)
	end
	return wanted, angle
end

-- After a load, if it was being pushed when the game was saved: it goes on from there
function Resume(angle)
	goal = goal or (felt and Facing()) or nil
	felt, pushing = true, false
	Turn(buck, y_axis, angle)
	if goal and math.abs(goal - angle) < IGNORE then goal = nil end
end

local CreateBuilding = script.Create
function script.Create()
	Turn(shaft, x_axis, -LEAN)
	Turn(pushWest, y_axis, math.rad(-90))
	Turn(pushEast, y_axis, math.rad(90))
	CreateBuilding()
end
