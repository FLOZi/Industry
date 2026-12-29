-- The woodman's shelter: an open shed with a hut at one end, and the logs in front are what it has
-- in store. Pieces: base; the building stages 1 (posts), 2 (roof timbers), 3 (slates) and 4 (boards
-- and all the rest); and log1 to log5, the later ones on top of the earlier.
include "Building.lua"
include "Piles.lua"

local piles = Piles{ logs = { name = "log", from = { 1, 5, 12, 20, 28 } } } -- (it holds 30)

local CreateBuilding = script.Create
function script.Create()
	piles.Hide()
	CreateBuilding()
	piles.Watch()
end
