-- The brick clamp: it smokes while it burns. (Of the test model: there is no piece for the smoke to come from yet)
include "Building.lua"

local PUFF = 200 -- ms between puffs, give or take a little
local HEIGHT, ACROSS = 20, 14 -- elmos: how high up it comes out, and how far from the middle

local burning = false

local function Smoke()
	while burning do
		local x, y, z = Spring.GetUnitPosition(unitID)
		Spring.SpawnCEG("chimney_smoke", x + math.random(-ACROSS, ACROSS), y + HEIGHT, z + math.random(-ACROSS, ACROSS))
		Sleep(PUFF + math.random(0, 150))
	end
end

-- Called by production_works_bricks.lua every tick
function SetWorking(on)
	if on == burning then return end
	burning = on
	if on then StartThread(Smoke) end
end
