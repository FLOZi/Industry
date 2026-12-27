-- A post at the corner of a field: not seen until it is built
include "Building.lua"

local base = piece("base")

local CreateBuilding = script.Create
function script.Create()
	AppearWhenBuilt(base)
	CreateBuilding()
end
