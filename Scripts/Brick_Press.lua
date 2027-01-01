-- The brick press. Pieces: base; the building stages 1 (posts), 2 (roof timbers), 3 (slates), 4 (boards, and the pug mill, which
-- mixes the clay) and 5 (the moulder's bench and the press); clay1.. and formed1.., what is in store; sweep, the beam, post and
-- knives of the pug mill, and pug, the clay in it; lever and plunger, of the press; and three empty ones, moulder, presser and pugman (who goes round with the sweep),
-- where those who work here stand: customParams.stations in the unitdef, and production_stations.lua.
include "Building.lua"
include "Piles.lua"

local sweep, pug, lever, plunger = piece("sweep", "pug", "lever", "plunger")
local moulder, presser, pugman = piece("moulder", "presser", "pugman")

local function UpTo(n)
	local from = {}
	for i = 1, n do from[i] = i end
	return from
end
local piles = Piles{
	clay = { name = "clay", from = UpTo(10) },
	formedbricks = { name = "formed", from = UpTo(20) },
}

-- One pull of the lever: how far down it is at the end of each step, in degrees. Whoever has hold of it goes by the same clock (the
-- game's frame) and the same steps: LEVER in Tools/art/folk/walk.py, which has these numbers too.
local DOWN = { -5, 0, 10, 19, 19, 11, 2, -5, -5, -5 }
local STEP = 8 -- frames
local FULCRUM = 3.2 -- elmos from the pin to the plunger
local FPS = 30
local SIG_LEVER = 1

-- The pug mill. Their legs go by how fast they are really taken round (Push in Folk.lua): about 8 elmos a second
local SWEEP = math.rad(24) -- per second
local ACCEL = SWEEP / 20 -- per frame

-- The clay in the mill: a load goes in, and it sinks as the load is made into bricks (elmos below where the model has it).
-- Only while someone turns the mill: with nobody there it stays as it is, and catches up when they are back
local DEPTH = 4.9 -- PUG in Tools/art/bricks/build.py
local FILL, SINK = 3, 1 -- elmos a second
local LOOK = 300 -- ms

local pulling, turning = false, false

local function WatchPug()
	local level = DEPTH
	while true do
		local building = GG.GetObjectFromID(unitID)
		if turning and building and building.recipe then -- (not while it is a site)
			local used = math.min(building.progress / building.recipe.work, 1)
			if used == 0 and building:Stock("clay") == 0 then used = 1 end -- nothing in it, and no more to come
			local to = DEPTH * used
			if to ~= level then
				Move(pug, y_axis, -to, to < level and FILL or SINK)
				level = to
			end
		end
		Sleep(LOOK)
	end
end

local function LeverTo(step, seconds)
	local before = DOWN[(step - 2) % #DOWN + 1]
	local angle, was = math.rad(DOWN[step]), math.rad(before)
	if angle == was then return end
	Turn(lever, z_axis, -angle, math.abs(angle - was) / seconds)
	local down, up = FULCRUM * math.sin(angle), FULCRUM * math.sin(was)
	Move(plunger, y_axis, -down, math.abs(down - up) / seconds)
end

local function Pull()
	SetSignalMask(SIG_LEVER)
	while true do
		local into = Spring.GetGameFrame() % (#DOWN * STEP)
		local step = math.floor(into / STEP) + 1
		local left = step * STEP - into
		LeverTo(step, left / FPS)
		Sleep(left * 1000 / FPS)
	end
end

-- Called by production_stations.lua every tick. count: how many of the stations have someone at them, from the first.
-- working: something is being made
function Manned(count, working)
	local pull, turn = working and count >= 2, working and count >= 3
	if pull ~= pulling then
		pulling = pull
		Signal(SIG_LEVER)
		if pull then
			StartThread(Pull)
		else -- where they hold it while they wait
			Turn(lever, z_axis, math.rad(-DOWN[1]), math.rad(40))
			Move(plunger, y_axis, -FULCRUM * math.sin(math.rad(DOWN[1])), 2)
		end
	end
	if turn ~= turning then
		turning = turn
		if turn then
			Spin(sweep, y_axis, SWEEP, ACCEL) -- anticlockwise from above, with the post on their left
			Spin(pug, y_axis, SWEEP / 2, ACCEL / 2) -- it is dragged round after the knives
		else
			StopSpin(sweep, y_axis, ACCEL)
			StopSpin(pug, y_axis, ACCEL / 2)
		end
	end
end

local CreateBuilding = script.Create
function script.Create()
	piles.Hide()
	local isSite = select(5, Spring.GetUnitHealth(unitID)) < 1
	if isSite then
		for _, p in ipairs({ sweep, pug, lever, plunger }) do Hide(p) end
	end
	Turn(lever, z_axis, math.rad(-DOWN[1]))
	Move(pug, y_axis, -DEPTH)
	Turn(presser, y_axis, math.rad(-90))
	-- along the way they are taken, more or less: not square to the beam, as they are some way behind it
	Turn(pugman, y_axis, math.rad(170))
	CreateBuilding()
	if isSite then
		StartThread(function()
			while select(5, Spring.GetUnitHealth(unitID)) < 1 do Sleep(200) end
			for _, p in ipairs({ sweep, pug, lever, plunger }) do Show(p) end
		end)
	end
	StartThread(WatchPug)
	piles.Watch()
end
