-- The log stack: a store for the coppice's logs. Pieces: base; the building stages 1 (the bearers) and
-- 2 (stakes and rolling poles); and log1 to log60, in the order they are stacked. It holds sixty, so there is a
-- log to be seen for each one in it.
include "Building.lua"
include "Piles.lua"

local HOLDS = 60
local from = {}
for i = 1, HOLDS do from[i] = i end
local piles = Piles{ logs = { name = "log", from = from } }

local CreateBuilding = script.Create
function script.Create()
	piles.Hide()
	CreateBuilding()
	piles.Watch()
end
