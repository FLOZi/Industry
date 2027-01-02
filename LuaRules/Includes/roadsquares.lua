--------------------------------------------------------------------------------
-- roadsquares.lua
--
-- Which map squares (of 16 elmos) have a road on them, for whatever draws a preview. Synced asks the building mask. Pure Lua.
-- cmd_roads.lua sends each road's squares to gui_fields.lua, which passes them on to gui_site_parts.lua.
--
--   local roads = RoadSquares.New()
--   roads.Set(id, text)    a road's squares, in place of what there was for that id: "z x1 x2 z x1 x2 ...", runs along x
--   roads.Drop(id)
--   roads.Clear()
--   roads.At(sx, sz)       is there a road on that square?
--------------------------------------------------------------------------------

local RoadSquares = {}

local function Key(x, z) return x * 4096 + z end

function RoadSquares.New()
	local bands = {} -- bands[id] = list of keys
	local count = {} -- count[key] = how many roads are on the square
	local roads = {}

	function roads.Drop(id)
		for _, key in ipairs(bands[id] or {}) do
			count[key] = count[key] - 1
			if count[key] == 0 then count[key] = nil end
		end
		bands[id] = nil
	end

	function roads.Set(id, text)
		roads.Drop(id)
		local keys = {}
		for z, x1, x2 in text:gmatch("(%-?%d+) (%-?%d+) (%-?%d+)") do
			for x = tonumber(x1), tonumber(x2) do
				local key = Key(x, tonumber(z))
				keys[#keys + 1] = key
				count[key] = (count[key] or 0) + 1
			end
		end
		bands[id] = keys
	end

	function roads.Clear()
		bands, count = {}, {}
	end

	function roads.At(sx, sz)
		return count[Key(sx, sz)] ~= nil
	end

	return roads
end

return RoadSquares
