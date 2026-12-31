-- A row of three weavers' cottages. Pieces: base; the building stages 1 to 5; its options (Options.lua); faggot1 to faggot16, one for each
-- bundle of firewood it can hold, along the back; and smoke1 to smoke6, empty ones at the mouths of the chimney pots: two on the left
-- stack, three on the middle one and one on the right, which not all of them have. A pot of each smokes while there is a fire.
include "Building.lua"
include "Options.lua"
include "Piles.lua"
include "Hearth.lua"

local HOLDS = 16

local from = {}
for i = 1, HOLDS do from[i] = i end
local piles = Piles{ firewood = { name = "faggot", from = from } }

local CreateBuilding = script.Create
function script.Create()
	HideOptions()
	piles.Hide()
	CreateBuilding()
	piles.Watch()
end

function Mouths()
	local pots = { OnePot{ 1, 2 }, OnePot{ 3, 4, 5 } }
	if Choice("endstack") ~= "no" then pots[3] = OnePot{ 6 } end
	return pots
end
