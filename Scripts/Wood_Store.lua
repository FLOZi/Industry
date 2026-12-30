-- The wood store: for the coppice's firewood. Pieces: base; the building stages 1 (posts and beams), 2 (rafters), 3 (slates)
-- and 4 (the back, the slats and all the rest); and faggot1 to faggot90, in the order they are stacked: there is one to be
-- seen for each bundle in it.
include "Building.lua"
include "Piles.lua"

local HOLDS = 90
local from = {}
for i = 1, HOLDS do from[i] = i end
local piles = Piles{ firewood = { name = "faggot", from = from } }

local CreateBuilding = script.Create
function script.Create()
	piles.Hide()
	CreateBuilding()
	piles.Watch()
end
