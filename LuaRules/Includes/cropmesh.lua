--------------------------------------------------------------------------------
-- A patch of standing corn: cards, each a flat picture of a clump (UnitTextures/crops.png). Pure Lua, no Spring global:
-- LuaRules/Gadgets/gfx_crops.lua draws it over and over along the rows of a field, and Tools/art/crops/preview.py to look at it.
--   CropMesh.Make() returns vertices, indices, standing, where
--     vertices   CropMesh.FLOATS numbers each:
--                  x, z        where the foot of its card is: -0.5 to 0.5 across the row and along it
--                  ox, oz      from there to this corner, elmos (z along the row)
--                  up          how high it is, of the height of the crop
--                  u, v        on a cell of the picture (v up)
--                  kind, chance   0 stands, 1 lies across the top; and a number of its own, 0 to 1
--     standing   how many of the indices, from the first, are of what stands: those of the tops follow
-- The cards are in no order, so fewer of them, from the first, are a thinner crop: for far away.
--------------------------------------------------------------------------------

local CropMesh = { FLOATS = 9, CARDS = 26, TOPS = 9, CARD = 12, TOP = 11 } -- CARD and TOP: elmos wide, as a cell of the picture is

-- (a generator of our own, so that it is the same everywhere)
local function Random(seed)
	local state = seed
	return function(a, b)
		state = (state * 16807) % 2147483647
		return a + (b - a) * state / 2147483647
	end
end

function CropMesh.Make(seed)
	local R = Random(seed or 1852)
	local vertices, indices = {}, {}
	local count = 0
	local function Vertex(...)
		for _, n in ipairs({ ... }) do vertices[#vertices + 1] = n end
		count = count + 1
	end
	local function Quad(a)
		for _, i in ipairs({ 0, 1, 2, 1, 3, 2 }) do indices[#indices + 1] = a + i end
	end
	local sin, cos, pi = math.sin, math.cos, math.pi
	for i = 1, CropMesh.CARDS do
		-- spread evenly (a low-discrepancy sequence), turned any way
		local x, z = (i * 0.7548776662) % 1 - 0.5, (i * 0.5698402910) % 1 - 0.5
		local turn, lean, chance = i * 2.39996 + R(-0.4, 0.4), R(0.5, 2.6) * (i % 2 == 0 and 1 or -1), R(0, 1)
		local cx, cz = cos(turn), sin(turn)
		local first = count
		for row = 0, 2 do -- (bent in the middle by the wind)
			local up = row / 2
			for side = 0, 1 do
				local w = (side - 0.5) * CropMesh.CARD
				Vertex(x, z, cx * w - cz * lean * up, cz * w + cx * lean * up, up, side, up, 0, chance)
			end
		end
		Quad(first); Quad(first + 2)
	end
	local standing = #indices
	for i = 1, CropMesh.TOPS do
		local x, z = (i * 0.7548776662 + 0.3) % 1 - 0.5, (i * 0.5698402910 + 0.6) % 1 - 0.5
		local turn, chance = R(0, 2 * pi), R(0, 1)
		local cx, cz, tilt = cos(turn), sin(turn), R(-0.07, 0.07)
		local first = count
		for row = 0, 1 do
			for side = 0, 1 do
				local a, b = (side - 0.5) * CropMesh.TOP, (row - 0.5) * CropMesh.TOP
				Vertex(x, z, cx * a - cz * b, cz * a + cx * b, 0.84 + 0.1 * (i / CropMesh.TOPS) + tilt * (side * 2 - 1), side, row, 1, chance)
			end
		end
		Quad(first)
	end
	return vertices, indices, standing
end

return CropMesh
