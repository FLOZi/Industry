-- The woodman's shelter: an open shed with a hut at one end, and the logs in front are what it has
-- in store. Pieces: base; the building stages 1 (posts), 2 (roof timbers), 3 (slates) and 4 (boards
-- and all the rest); log1 to log5, the later ones on top of the earlier; and faggot1 to faggot30, a bundle of
-- firewood for each one in store.
include "Building.lua"
include "Piles.lua"

local each = {}
for i = 1, 30 do each[i] = i end
local piles = Piles{
	logs = { name = "log", from = { 1, 5, 12, 20, 28 } }, -- (it holds 30)
	firewood = { name = "faggot", from = each },
}

local CreateBuilding = script.Create
function script.Create()
	piles.Hide()
	CreateBuilding()
	piles.Watch()
end
