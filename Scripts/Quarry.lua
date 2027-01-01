-- The quarry. Pieces: base; the building stages 1 (the shelter's walls), 2 (its timbers), 3 (its roof of flags) and 4 (the
-- shear-legs, tools, sledge and waste); wheel, the grindstone; and stone1 to stone40, one for each that it holds.
include "Building.lua"
include "Piles.lua"

local HOLDS = 40
local from = {}
for i = 1, HOLDS do from[i] = i end
local piles = Piles{ stone = { name = "stone", from = from } }
local wheel = piece("wheel")

local function Built() return select(5, Spring.GetUnitHealth(unitID)) >= 1 end

local CreateBuilding = script.Create
function script.Create()
	piles.Hide()
	if not Built() then Hide(wheel) end
	CreateBuilding()
	while not Built() do Sleep(200) end
	Show(wheel)
	piles.Watch()
end
