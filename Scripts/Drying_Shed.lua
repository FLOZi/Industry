-- The drying shed: a store for the coppice's timber. Pieces: base; the building stages 1 (posts), 2 (roof
-- timbers), 3 (slates) and 4 (the gables, and bearers for the stacks); and timber1 to timber12: the lower halves of
-- six stacks of boards, and then the upper.
include "Building.lua"
include "Piles.lua"

local from = {} -- (it holds 60: five to a half stack)
for i = 1, 12 do from[i] = 5 * i - 4 end
local piles = Piles{ timber = { name = "timber", from = from } }

local CreateBuilding = script.Create
function script.Create()
	piles.Hide()
	CreateBuilding()
	piles.Watch()
end
