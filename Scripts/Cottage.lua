-- A cottage: one of its chimneys smokes while there is a fire in the hearth. Pieces: base; the building stages 1 to 4;
-- and smoke1 to smoke4, empty ones at the mouths of the chimney pots.
include "Building.lua"

local POTS = 4
local PUFF = 520 -- ms between puffs, give or take
-- What the smoke of each fuel looks like. One that is not here smokes as wood does
local SMOKES = { firewood = "hearth_smoke" }

local burning = false -- the goods on the fire, or false
local smoking = false

-- Which pot: neighbours differ, and it is the same one after a game is loaded
local function Pot()
	local x, _, z = Spring.GetUnitPosition(unitID)
	return piece("smoke" .. 1 + math.floor(x / 16 + z / 16) % POTS)
end

local function Smoke()
	Sleep(math.random(0, PUFF)) -- so that a street does not puff in step
	local mouth = Pot()
	while burning do
		local x, y, z = Spring.GetUnitPiecePosDir(unitID, mouth)
		Spring.SpawnCEG(SMOKES[burning] or SMOKES.firewood, x, y, z)
		Sleep(PUFF + math.random(0, 260))
	end
	smoking = false
end

-- Called by settlement.lua every tick, with the goods that is burning, or false if the fire is out
function SetFire(goods)
	burning = goods
	if goods and not smoking then
		smoking = true
		StartThread(Smoke)
	end
end
