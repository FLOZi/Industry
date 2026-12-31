-- For homes whose chimneys smoke while there is a fire in the hearth. Include this after Building.lua, and set
--   Mouths = function() return { piece, ... } end   the pots that smoke, one or more; asked each time the fire is lit
-- The pots are empty pieces, smoke1, smoke2 and so on, at their mouths.

local PUFF = 520 -- ms between puffs from a pot, give or take
-- What the smoke of each fuel looks like. One that is not here smokes as wood does
local SMOKES = { firewood = "hearth_smoke" }

local burning = false -- the goods on the fire, or false
local smoking = 0 -- how many pots are

-- One of these numbers of pots: neighbours differ, and it is the same one after a game is loaded
function OnePot(numbers)
	local x, _, z = Spring.GetUnitPosition(unitID)
	return piece("smoke" .. numbers[1 + math.floor(x / 16 + z / 16) % #numbers])
end

local function Smoke(mouth)
	Sleep(math.random(0, PUFF)) -- so that a street does not puff in step
	while burning do
		local x, y, z = Spring.GetUnitPiecePosDir(unitID, mouth)
		Spring.SpawnCEG(SMOKES[burning] or SMOKES.firewood, x, y, z)
		Sleep(PUFF + math.random(0, 260))
	end
	smoking = smoking - 1
end

-- Called by settlement.lua every tick, with the goods that is burning, or false if the fire is out
function SetFire(goods)
	burning = goods
	if goods and smoking == 0 then
		for _, mouth in ipairs(Mouths()) do
			smoking = smoking + 1
			StartThread(Smoke, mouth)
		end
	end
end
