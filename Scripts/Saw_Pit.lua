-- The saw pit. Pieces: base; the building stages 1 (the pit), 2 (the shed's posts), 3 (its roof) and
-- 4 (boards, and the baulk that is being sawn); log1 to log3 and timber1 to timber4, what is in
-- store; saw; and two empty ones, sawyer (on the baulk) and pitman (down in the pit), where the two who work
-- here stand: customParams.stations in the unitdef, and LuaRules/Gadgets/production_stations.lua.
include "Building.lua"
include "Piles.lua"

local saw, sawyer, pitman = piece("saw", "sawyer", "pitman")
local piles = Piles{
	logs = { name = "log", from = { 1, 4, 8 } }, -- (it holds 10)
	timber = { name = "timber", from = { 1, 6, 12, 18 } }, -- (and 20)
}

-- One stroke up and down, in STEPS straight moves. The sawyers go by the same clock (the game's frame) and
-- the same steps: `saw` and `pit` in Tools/art/folk/walk.py, which has these numbers too.
local CYCLE, STEPS, STROKE = 48, 8, 2.3 -- frames; elmos each way from the middle
local STEP = CYCLE / STEPS
local FPS = 30
local SIG_SAW = 1
local function Height(step) return STROKE * math.sin(2 * math.pi * step / STEPS) end

local function Saw()
	SetSignalMask(SIG_SAW)
	local height = Height(1)
	while true do
		local into = Spring.GetGameFrame() % CYCLE
		local step = math.floor(into / STEP) + 1 -- the one we are in, and will be at the end of
		local left = step * STEP - into
		local change = math.abs(Height(step) - height)
		height = Height(step)
		if change > 0 then Move(saw, y_axis, height, change * FPS / left) end
		Sleep(left * 1000 / FPS)
	end
end

local working = false
-- Called by production.lua when the sawing starts or stops
function SetWorking(on)
	if on == working then return end
	working = on
	Signal(SIG_SAW)
	if on then
		StartThread(Saw)
	else
		Move(saw, y_axis, Height(1), STROKE * 2) -- where they hold it while they wait
	end
end

local CreateBuilding = script.Create
function script.Create()
	piles.Hide()
	Hide(saw) -- (it comes with the baulk)
	Move(saw, y_axis, Height(1))
	-- they face each other along the baulk, which lies along the x axis
	Turn(sawyer, y_axis, math.rad(90))
	Turn(pitman, y_axis, math.rad(-90))
	CreateBuilding()
	StartThread(function()
		while select(5, Spring.GetUnitHealth(unitID)) < 1 do Sleep(200) end
		Show(saw)
	end)
	piles.Watch()
end
