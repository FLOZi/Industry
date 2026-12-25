--------------------------------------------------------------------------------
-- goods.lua
--
-- The goods that exist in the game (what can be stored, carried and consumed).
-- Pure Lua, no Spring dependency. Published as GG.Goods by api_goods.lua.
--
-- Anything that names a goods ("bricks") should be checked with Goods.Valid, so a typo
-- is caught where it is made instead of quietly becoming a new kind of goods.
--
-- To add a goods, add an entry to Goods.defs.
--------------------------------------------------------------------------------

local Goods = {}

Goods.defs = {
	bricks = { name = "Bricks" },
	timber = { name = "Timber" },
	wheat  = { name = "Wheat" },
	flour  = { name = "Flour" },
	bread  = { name = "Bread" },
}

function Goods.Valid(goods)
	return type(goods) == "string" and Goods.defs[goods] ~= nil
end

-- Display name, falling back to the key
function Goods.Name(goods)
	local def = Goods.defs[goods]
	return def and def.name or tostring(goods)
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
