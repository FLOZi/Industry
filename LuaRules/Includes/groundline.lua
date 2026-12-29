--------------------------------------------------------------------------------
-- Lines drawn on the ground: the outlines of fields (gui_fields.lua) and of building sites
-- (gfx_sites.lua). Unsynced, and only to be called while the world is being drawn.
-- Whoever draws them puts the colour and the line width back afterwards.
--
--   GroundLine.Edge(a, b, colour, width)          a line from a to b, each { x =, z = }
--   GroundLine.Outline(points, colour, width)     all round a list of them
--------------------------------------------------------------------------------

local GroundLine = {}

GroundLine.WHITE = { 1, 1, 1, 0.8 }

local LINE_STEP, LINE_HEIGHT = 16, 3 -- lines follow the ground, this far above it

local function EdgeVertices(a, b)
	local steps = math.max(math.ceil(math.sqrt((b.x - a.x) ^ 2 + (b.z - a.z) ^ 2) / LINE_STEP), 1)
	for i = 0, steps do
		local x, z = a.x + (b.x - a.x) * i / steps, a.z + (b.z - a.z) * i / steps
		gl.Vertex(x, math.max(Spring.GetGroundHeight(x, z), 0) + LINE_HEIGHT, z)
	end
end

function GroundLine.Edge(a, b, colour, width)
	gl.Color(colour[1], colour[2], colour[3], colour[4])
	gl.LineWidth(width)
	gl.BeginEnd(GL.LINE_STRIP, EdgeVertices, a, b)
end

function GroundLine.Outline(points, colour, width)
	for i, a in ipairs(points) do
		if #points > 2 or i < #points then
			GroundLine.Edge(a, points[i % #points + 1], colour, width)
		end
	end
end

return GroundLine
