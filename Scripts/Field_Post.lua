-- A post at the corner of a field: just a peg until it is built
include "Building.lua"

local base, peg = piece("base", "peg")

local CreateBuilding = script.Create
function script.Create()
	AppearWhenBuilt(peg, base)
	CreateBuilding()
end
