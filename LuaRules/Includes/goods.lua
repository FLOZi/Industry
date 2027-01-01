--------------------------------------------------------------------------------
-- goods.lua
--
-- The goods that exist in the game (what can be stored, carried and consumed).
-- Pure Lua, no Spring dependency. Published as GG.Goods by api_goods.lua.
--
-- Anything that names a goods ("bricks") should be checked with Goods.Valid, so a typo
-- is caught where it is made instead of quietly becoming a new kind of goods.
--
-- A goods that can be burnt has `fuel`: how long one lasts, beside a bundle of firewood. Homes and ovens burn
-- whatever fuel they have room for (customParams.stores), so a new one needs no more than that.
--
-- One that is hard work to carry has `slow`: how fast folk walk with it, 1 being as they do without. And `carted`: how
-- fast with the hand cart full of it (if it does not say, as if they carried it).
--
-- To add a goods, add an entry to Goods.defs. A goods has a weight; a worker has a carry
-- weight, so how much goes on one trip is carry weight / goods weight (rounded down, and
-- at least one if the worker can carry it at all).
--------------------------------------------------------------------------------

local Goods = {}

Goods.defs = {
	stone  = { name = "Stone",  weight = 5, slow = 0.65, carted = 0.85 }, -- undressed, as it comes from the quarry
	bricks = { name = "Bricks", weight = 1.25 }, -- four to a hod
	clay   = { name = "Clay",   weight = 5 },
	formedbricks = { name = "Formed Bricks", weight = 2.5 }, -- pressed, and still wet
	driedbricks = { name = "Dried Bricks", weight = 1.25 }, -- to be fired
	logs   = { name = "Logs",   weight = 5 },
	timber = { name = "Timber", weight = 5 },
	wheat  = { name = "Wheat",  weight = 1 }, -- five to a load: with two, the millers could not feed twelve
	flour  = { name = "Flour",  weight = 2 },
	bread  = { name = "Bread",  weight = 1 },
	firewood = { name = "Firewood", weight = 2, fuel = 1 }, -- by the bundle
}

function Goods.Valid(goods)
	return type(goods) == "string" and Goods.defs[goods] ~= nil
end

-- Display name, falling back to the key
function Goods.Name(goods)
	local def = Goods.defs[goods]
	return def and def.name or tostring(goods)
end

function Goods.Weight(goods)
	local def = Goods.defs[goods]
	return def and def.weight or 1
end

-- How many of a goods fit in a carry weight (0 if even one is too heavy)
function Goods.Load(carryWeight, goods)
	return math.floor((carryWeight or 0) / Goods.Weight(goods))
end

-- How long one lasts as fuel (0: it doesn't burn)
function Goods.Fuel(goods)
	local def = Goods.defs[goods]
	return def and def.fuel or 0
end

-- How fast folk walk with it, beside how they do without. inCart: they have it in the hand cart
function Goods.Slow(goods, inCart)
	local def = Goods.defs[goods]
	return def and (inCart and def.carted or def.slow) or 1
end

-- The goods keys in a stable order
function Goods.List()
	local list = {}
	for goods in pairs(Goods.defs) do
		list[#list + 1] = goods
	end
	table.sort(list)
	return list
end

-- Position of a goods in Goods.List(), for passing it in a numeric command parameter
function Goods.Index(goods)
	for i, g in ipairs(Goods.List()) do
		if g == goods then return i end
	end
	return nil
end

return Goods
