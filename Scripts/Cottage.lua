-- A cottage: one of its chimneys smokes while there is a fire in the hearth, and its firewood is seen by the wall. Pieces:
-- base; the building stages 1 to 4; its options (Options.lua); faggot1 to faggot8, one for each bundle of firewood it can hold; and
-- smoke1 to smoke4, empty ones at the mouths of the chimney pots, from left to right (2 and 3 are on the middle stack).
include "Building.lua"
include "Options.lua"
include "Piles.lua"
include "Hearth.lua"

local ALL_POTS, END_POTS = { 1, 2, 3, 4 }, { 1, 4 }
local HOLDS = 8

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
	return { OnePot(Choice("stack") == "none" and END_POTS or ALL_POTS) }
end
