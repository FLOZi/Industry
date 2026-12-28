-- The builder's yard: the bricks and timber stacked in it are what it has in store. Pieces: base,
-- the building stages 1 (the shed), 2 (its roof) and 3 (the fence and the clutter), and five
-- piles of each goods, brick1 to brick5 and timber1 to timber5, some stacked on earlier ones.
include "Building.lua"

local EVERY = 1000 -- ms between looks at the stock
-- how much there must be for each pile to be seen (the yard holds 500 of each)
local SEEN_FROM = { 1, 50, 100, 200, 350 }

local piles = { bricks = {}, timber = {} }
for i = 1, #SEEN_FROM do
	piles.bricks[i] = piece("brick" .. i)
	piles.timber[i] = piece("timber" .. i)
end
local shown = { bricks = 0, timber = 0 }

local function ShowStock(goods, amount)
	local count = 0
	while SEEN_FROM[count + 1] and amount >= SEEN_FROM[count + 1] do count = count + 1 end
	for i = shown[goods] + 1, count do Show(piles[goods][i]) end
	for i = count + 1, shown[goods] do Hide(piles[goods][i]) end
	shown[goods] = count
end

local CreateBuilding = script.Create
function script.Create()
	for _, list in pairs(piles) do
		for _, pile in ipairs(list) do Hide(pile) end
	end
	CreateBuilding()
	-- Looks, rather than being told, so that loading a game needs nothing special
	while true do
		local yard = GG.GetObjectFromID(unitID)
		if yard then
			for goods in pairs(piles) do ShowStock(goods, yard:Stock(goods)) end
		end
		Sleep(EVERY)
	end
end
