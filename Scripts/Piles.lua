-- For buildings where what they have in store is seen: piles that appear and go with the stock.
-- After including Building.lua and this:
--   local piles = Piles{ logs = { name = "log", from = { 1, 5, 12 } } }
-- the pieces log1, log2 and log3 are seen when there are at least 1, 5 and 12 logs.
--   piles.Hide()    first thing in script.Create
--   piles.Watch()   last thing there: it never returns

local EVERY = 1000 -- ms between looks at the stock

function Piles(kinds)
	local list, shown = {}, {}
	for goods, kind in pairs(kinds) do
		list[goods], shown[goods] = {}, 0
		for i = 1, #kind.from do list[goods][i] = piece(kind.name .. i) end
	end

	local function ShowStock(goods, amount)
		local from, count = kinds[goods].from, 0
		while from[count + 1] and amount >= from[count + 1] do count = count + 1 end
		for i = shown[goods] + 1, count do Show(list[goods][i]) end
		for i = count + 1, shown[goods] do Hide(list[goods][i]) end
		shown[goods] = count
	end

	return {
		Hide = function()
			for _, pieces in pairs(list) do
				for _, p in ipairs(pieces) do Hide(p) end
			end
		end,
		-- Looks, rather than being told, so that loading a game needs nothing special
		Watch = function()
			while true do
				local building = GG.GetObjectFromID(unitID)
				if building then
					for goods in pairs(list) do ShowStock(goods, building:Stock(goods)) end
				end
				Sleep(EVERY)
			end
		end,
	}
end
