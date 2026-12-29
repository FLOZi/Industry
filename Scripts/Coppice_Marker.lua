-- A corner of a coppice: the peg of the field post's model, and never the post
include "Building.lua"

local base = piece("base")

local CreateBuilding = script.Create
function script.Create()
	Hide(base)
	CreateBuilding()
end
