--------------------------------------------------------------------------------
-- claypit.lua
--
-- The holes that are dug in a clay pit: where they can go, and what shape they are. Pure Lua, no Spring dependency.
-- production_works_bricks.lua digs them.
--
--   hole    { x, z, radius, depth, richness, dug }   radius and depth are what it will have when it is full grown, and
--           limit is what keeps it from being deeper, if anything does ("water" or "slope"), and
--           dug is how many loads have been had from it. It gives clay for ever, but grows no more after FULL loads
--
--   ClayPit.Place(options)        new holes for an area, the best places first
--   ClayPit.Stage(hole)           how far it has grown, 0 to STAGES. It has another shape only when this changes
--   ClayPit.Size(hole)            its radius and depth now
--   ClayPit.Dip(hole, distance)   how far below the ground as it was, so far from the middle of it
--
-- Folk have to be able to walk in and out, whichever way it lies. The steepest that they can climb is 25.5 degrees (maxSlope
-- in GameData/MoveDefs.lua, which the engine makes half as much again), a rise over run of 0.477. The sides are STEEP at
-- the most, and less where the ground slopes already, so that the two together stay below CLIMB.
--------------------------------------------------------------------------------

local FieldShape = VFS.Include("LuaRules/Includes/fieldshape.lua", nil, VFS.ZIP)

local ClayPit = {}

ClayPit.FULL = 80
ClayPit.STAGES = 20
ClayPit.MOST = 8 -- holes to a pit
ClayPit.MAX_RADIUS, ClayPit.MIN_RADIUS = 88, 28 -- elmos
ClayPit.STEEP, ClayPit.CLIMB = 0.36, 0.43

local FROM_EDGE, FROM_THING, APART = 8, 16, 8
local STEP = 16 -- between the places that are looked at
local ABOVE_WATER, MIN_DEPTH = 2, 3

-- The sides are straight, but rounded over this much of the radius at the lip and again at the bottom. So the depth is
-- (1 - ROUND) x the radius x how steep they are
local ROUND = 0.2

-- options:
--   outline             the area
--   holes               those that are there already, in this area or not: new ones keep clear of them
--   things              { {x, z, half}, ... } to keep clear of: trees, buildings (half: half their size)
--   richness(x, z)      of the clay. 0: none
--   height(x, z)        of the ground
--   gentle(x, z)        is it flat enough to dig?
--   slope(x, z, radius) the steepest rise over run of the ground there, as it was. Left out: it is flat
--   x, z                where the folk come from: of places as good, the nearest
--   most                how many
function ClayPit.Place(options)
	local outline = options.outline
	local xMin, xMax, zMin, zMax = math.huge, -math.huge, math.huge, -math.huge
	for _, c in ipairs(outline) do
		xMin, xMax = math.min(xMin, c.x), math.max(xMax, c.x)
		zMin, zMax = math.min(zMin, c.z), math.max(zMax, c.z)
	end
	local places = {}
	for x = math.ceil(xMin / STEP) * STEP, xMax, STEP do
		for z = math.ceil(zMin / STEP) * STEP, zMax, STEP do
			local richness = FieldShape.Contains(outline, x, z) and options.richness(x, z) or 0
			if richness > 0 and options.gentle(x, z) then
				local room = ClayPit.MAX_RADIUS
				for i, a in ipairs(outline) do
					room = math.min(room, FieldShape.DistanceToEdge(x, z, a, outline[i % #outline + 1]) - FROM_EDGE)
				end
				for _, thing in ipairs(options.things) do
					local dx, dz = math.max(math.abs(x - thing.x) - thing.half, 0), math.max(math.abs(z - thing.z) - thing.half, 0)
					room = math.min(room, math.sqrt(dx * dx + dz * dz) - FROM_THING)
				end
				for _, hole in ipairs(options.holes) do
					room = math.min(room, math.sqrt((x - hole.x) ^ 2 + (z - hole.z) ^ 2) - hole.radius - APART)
				end
				places[#places + 1] = { x = x, z = z, room = room, richness = richness,
					far = (x - options.x) ^ 2 + (z - options.z) ^ 2 }
			end
		end
	end
	local new = {}
	while #new < options.most do
		local best
		for _, p in ipairs(places) do
			if p.room >= ClayPit.MIN_RADIUS and (not best or p.room > best.room or (p.room == best.room and p.far < best.far)) then
				best = p
			end
		end
		if not best then break end
		local hole = { x = best.x, z = best.z, radius = math.floor(best.room), richness = best.richness, dug = 0 }
		-- (not so deep that water would stand in it)
		local slope = options.slope and options.slope(hole.x, hole.z, hole.radius) or 0
		local steep, dry = math.min(ClayPit.STEEP, ClayPit.CLIMB - slope), options.height(hole.x, hole.z) - ABOVE_WATER
		hole.depth = math.min(hole.radius * steep * (1 - ROUND), dry)
		hole.limit = hole.depth == dry and "water" or steep < ClayPit.STEEP and "slope" or nil
		if hole.depth >= MIN_DEPTH then new[#new + 1] = hole end
		best.room = 0
		for _, p in ipairs(hole.depth >= MIN_DEPTH and places or {}) do
			p.room = math.min(p.room, math.sqrt((p.x - hole.x) ^ 2 + (p.z - hole.z) ^ 2) - hole.radius - APART)
		end
	end
	return new
end

function ClayPit.Stage(hole)
	return math.floor(math.min(hole.dug / ClayPit.FULL, 1) * ClayPit.STAGES)
end

-- (it widens quickly at first and deepens steadily, and so is never steeper than when it is full grown)
function ClayPit.Size(hole)
	local grown = ClayPit.Stage(hole) / ClayPit.STAGES
	return hole.radius * (0.45 + 0.55 * math.sqrt(grown)), hole.depth * grown
end

function ClayPit.Dip(hole, distance)
	local radius, depth = ClayPit.Size(hole)
	if distance >= radius then return 0 end
	local u, full = distance / radius, 1 - ROUND
	if u < ROUND then return depth * (1 - u * u / (2 * ROUND) / full) end
	if u > full then return depth * (1 - u) ^ 2 / (2 * ROUND) / full end
	return depth * (1 - ROUND / 2 - u) / full
end

return ClayPit
