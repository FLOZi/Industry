-- A row of three weavers' cottages. Pieces: base; the building stages 1 to 5; and smoke1 to smoke6, empty ones at the mouths of the
-- chimney pots: two on the left stack, three on the middle one and one on the right. A pot of each smokes while there is a fire.
include "Building.lua"
include "Hearth.lua"

function Mouths()
	return { OnePot{ 1, 2 }, OnePot{ 3, 4, 5 }, OnePot{ 6 } }
end
