-- The builder's yard: the stone, bricks and timber stacked in it are what it has in store. Pieces: base,
-- the building stages 1 (the shed), 2 (its roof) and 3 (the fence and the clutter), and five
-- piles of each goods, stone1 to stone5, brick1 to brick5 and timber1 to timber5, some stacked on earlier ones;
-- and cart, the porter's hand cart, seen while nobody is out with it.
include "Building.lua"
include "Piles.lua"

-- how much there must be for each pile to be seen (the yard holds 500 of each)
local SEEN_FROM = { 1, 50, 100, 200, 350 }
local piles = Piles{ stone = { name = "stone", from = SEEN_FROM }, bricks = { name = "brick", from = SEEN_FROM }, timber = { name = "timber", from = SEEN_FROM } }

local cart = piece("cart")
local function WatchCart()
	while true do
		local yard = GG.GetObjectFromID(unitID)
		if yard and yard.finished and yard.CartIn and yard:CartIn() then Show(cart) else Hide(cart) end
		Sleep(300)
	end
end

local CreateBuilding = script.Create
function script.Create()
	piles.Hide()
	Hide(cart)
	CreateBuilding()
	StartThread(WatchCart)
	piles.Watch()
end
