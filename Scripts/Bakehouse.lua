-- The communal bakehouse: its chimney smokes while it is baking, and it has a date stone.
-- Pieces: base; the building stages 1 (walls and oven), 2 (gables and chimney), 3 (roof) and 4
-- (doors, windows and the rest); smoke, an empty one at the mouth of the chimney; and the figures
-- of the date (see DateStone.lua).
include "Building.lua"
include "DateStone.lua"

local mouth = piece("smoke")

local PUFF = 230 -- ms between puffs, give or take a little
local LINGER = 8000 -- ms: how long the fire smokes on when the baking stops

local working = false
local smoking = false
local idleCount = 0

local function Smoke()
	while smoking do
		local x, y, z = Spring.GetUnitPiecePosDir(unitID, mouth)
		Spring.SpawnCEG("chimney_smoke", x, y, z)
		Sleep(PUFF + math.random(0, 120))
	end
end

-- Called by production.lua when the baking starts or stops. It often stops for a moment, when
-- everyone is out fetching flour, and the fire does not go out for that.
function SetWorking(on)
	if on == working then return end
	working = on
	idleCount = idleCount + 1
	if on then
		if not smoking then
			smoking = true
			StartThread(Smoke)
		end
	else
		local count = idleCount
		StartThread(function()
			Sleep(LINGER)
			if count == idleCount then smoking = false end
		end)
	end
end

local CreateBuilding = script.Create
function script.Create()
	BlankYear()
	CreateBuilding()
	ShowDefaultYear()
end
