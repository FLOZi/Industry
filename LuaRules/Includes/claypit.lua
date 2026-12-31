--------------------------------------------------------------------------------
-- claypit.lua
--
-- The holes that are dug in a clay pit: where they can go, and what shape they are. Pure Lua, no Spring dependency.
-- production_works_bricks.lua digs them.
--
--   hole    { x, z, radius, depth, richness, dug }   radius and depth are what it will have when it is full grown, and
--           dug is how many loads have been had from it. It gives clay for ever, but grows no more after FULL loads
--           limit   what keeps it from being deeper, if anything does ("water" or "slope")
--           base    { y, across, down }: the even surface that it is dug from, a plane through its middle that is as near as can be
--                   to the ground as it was, but without the bumps. (A hole from before there was one has none: it
--                   follows the bumps)
--           bank    { dx, dz, width, height }: what was dug out, heaped along the rim, most of it to the side that dx, dz points to
--           outer   { x, z, radius }: a circle round it and its bank, that is its own
--
--   ClayPit.Place(options)                new holes for an area, the best places first
--   ClayPit.Stage(hole)                   how far it has grown, 0 to STAGES. It has another shape only when this changes
--   ClayPit.Size(hole)                    its radius and depth now
--   ClayPit.Outer(hole)                   all of it, as above, also if it has no bank
--   ClayPit.Ground(hole, x, z, height)    how high the ground is there now, if it was `height` to begin with
--
-- Folk have to be able to walk in and out, whichever way it lies. The steepest that they can climb is 25.5 degrees (maxSlope
-- in GameData/MoveDefs.lua, which the engine makes half as much again), a rise over run of 0.477. The sides are STEEP at
-- the most. How deep a hole can be is found by trying: its whole shape is measured as it grows, bumps and bank
-- and all, and nowhere may digging make the ground steeper than CLIMB.
--------------------------------------------------------------------------------

local FieldShape = VFS.Include("LuaRules/Includes/fieldshape.lua", nil, VFS.ZIP)

local ClayPit = {}

ClayPit.FULL = 80
ClayPit.STAGES = 20
ClayPit.MOST = 8 -- holes to a pit
ClayPit.MAX_RADIUS, ClayPit.MIN_RADIUS = 104, 28 -- elmos, with the bank
ClayPit.STEEP, ClayPit.CLIMB = 0.42, 0.44

local FROM_EDGE, FROM_THING, APART = 8, 16, 8
local STEP = 16 -- between the places that are looked at
local ABOVE_WATER, MIN_DEPTH = 2, 3

-- The sides are straight, but rounded over this much of the radius at the lip and again at the bottom. So the depth is
-- (1 - ROUND) x the radius x how steep they are
local ROUND = 0.2

local EVEN = 0.65 -- of the radius: inside this there is nothing left of the bumps, and outside it more and more
local BANK_FROM = 50 -- a hole with less room than this has no bank
local BANK_ROOM = 0.17 -- of the room: how far a hole is moved over, to have twice as much on one side for its bank
local BANK_LIP = 0.88 -- of the radius: where the bank begins
local BANK_STEEP = 0.34
local SQUARE = 8 -- elmos between the heights of the ground

function ClayPit.Stage(hole)
	return math.floor(math.min(hole.dug / ClayPit.FULL, 1) * ClayPit.STAGES)
end

-- (it widens quickly at first and deepens steadily, and so is never steeper than when it is full grown)
local function SizeAt(hole, stage)
	local grown = stage / ClayPit.STAGES
	return hole.radius * (0.45 + 0.55 * math.sqrt(grown)), hole.depth * grown, grown
end
function ClayPit.Size(hole)
	return SizeAt(hole, ClayPit.Stage(hole))
end

function ClayPit.Outer(hole)
	return hole.outer or hole
end

local function Smooth(t)
	t = math.max(0, math.min(t, 1))
	return t * t * (3 - 2 * t)
end

local function GroundAt(hole, stage, x, z, height)
	local radius, depth, grown = SizeAt(hole, stage)
	local dx, dz = x - hole.x, z - hole.z
	local distance = math.sqrt(dx * dx + dz * dz)
	local u, full, y = distance / radius, 1 - ROUND, height
	if u < 1 then
		if hole.base then
			local even = hole.base[1] + hole.base[2] * dx + hole.base[3] * dz
			y = y + (even - y) * Smooth((1 - u) / (1 - EVEN)) * math.min(grown * 2, 1)
		end
		if u < ROUND then
			y = y - depth * (1 - u * u / (2 * ROUND) / full)
		elseif u > full then
			y = y - depth * (1 - u) ^ 2 / (2 * ROUND) / full
		else
			y = y - depth * (1 - ROUND / 2 - u) / full
		end
	end
	if hole.bank and distance > 0 then
		-- as much of it as faces the way the bank does: all, half of it to each side, none at the back
		local bank = hole.bank
		local facing = (1 + (dx * bank[1] + dz * bank[2]) / distance) / 2
		local from = radius * BANK_LIP
		local width = radius - from + bank[3] * facing
		local t = (distance - from) / width
		if t > 0 and t < 1 then
			local lumps = 0.85 + 0.15 * math.sin(5 * math.atan2(dz, dx) + hole.x) -- it was tipped there a barrow at a time
			y = y + bank[4] * facing * lumps * math.min(grown * 2, 1) * (1 - math.cos(2 * math.pi * t)) / 2
		end
	end
	return y
end

function ClayPit.Ground(hole, x, z, height)
	return GroundAt(hole, ClayPit.Stage(hole), x, z, height)
end

-- The plane through the ground there, by least squares
local function Plane(x, z, radius, Height)
	local n, sum, sumX, sumZ, sq = 0, 0, 0, 0, 0
	for dx = -math.floor(radius / 16) * 16, radius, 16 do
		for dz = -math.floor(radius / 16) * 16, radius, 16 do
			if dx * dx + dz * dz <= radius * radius then
				local y = Height(x + dx, z + dz)
				n, sum, sumX, sumZ, sq = n + 1, sum + y, sumX + y * dx, sumZ + y * dz, sq + dx * dx
			end
		end
	end
	return { sum / n, sumX / sq, sumZ / sq } -- (the places are the same on all sides, so that nothing else comes into it)
end

-- What is wrong with it, as deep as it is: "slope", "water" or nil
local function Fault(hole, was, x0, z0, n)
	for stage = 5, ClayPit.STAGES, 5 do
		local now = {}
		for i = 1, n * n do
			local x, z = x0 + (i - 1) % n * SQUARE, z0 + math.floor((i - 1) / n) * SQUARE
			now[i] = GroundAt(hole, stage, x, z, was[i])
			if now[i] < ABOVE_WATER and now[i] < was[i] - 0.1 then return "water" end
		end
		local function Steep(h, a, b, c) return math.sqrt((h[b] - h[a]) ^ 2 + (h[c] - h[a]) ^ 2) / SQUARE end
		for row = 0, n - 2 do
			for i = row * n + 1, row * n + n - 1 do -- each square is two triangles
				local j = i + n + 1
				local a, b = Steep(now, i, i + 1, i + n), Steep(now, j, j - 1, j - n)
				if a > ClayPit.CLIMB and a > Steep(was, i, i + 1, i + n) + 0.01 then return "slope" end
				if b > ClayPit.CLIMB and b > Steep(was, j, j - 1, j - n) + 0.01 then return "slope" end
			end
		end
	end
	return nil
end

-- A hole for a round place with so much room, or nil if it would be too shallow to be worth it
local function Shape(place, options)
	local room = math.floor(place.room)
	local hole = { x = place.x, z = place.z, radius = room, richness = place.richness, dug = 0 }
	hole.base = Plane(hole.x, hole.z, room, options.height)
	if room >= BANK_FROM then
		-- Downhill, where it is least work to tip it. If there is hardly a down, away from the press
		local dx, dz = -hole.base[2], -hole.base[3]
		if dx * dx + dz * dz < 0.03 ^ 2 then dx, dz = place.x - options.x, place.z - options.z end
		local length = math.sqrt(dx * dx + dz * dz)
		if length > 0 then dx, dz = dx / length, dz / length else dx, dz = 1, 0 end
		local over = room * BANK_ROOM
		hole.outer = { x = place.x, z = place.z, radius = room }
		hole.x, hole.z, hole.radius = place.x - dx * over, place.z - dz * over, room - over
		hole.base = Plane(hole.x, hole.z, hole.radius, options.height)
		local width = 2 * over
		hole.bank = { dx, dz, width, BANK_STEEP * (width + hole.radius * (1 - BANK_LIP)) / math.pi }
	end
	local x0, z0 = math.floor((place.x - room) / SQUARE) * SQUARE, math.floor((place.z - room) / SQUARE) * SQUARE
	local n = math.ceil(2 * room / SQUARE) + 2
	local was = {}
	for i = 1, n * n do was[i] = options.height(x0 + (i - 1) % n * SQUARE, z0 + math.floor((i - 1) / n) * SQUARE) end
	for steep = ClayPit.STEEP, 0.04, -0.02 do
		hole.depth = hole.radius * steep * (1 - ROUND)
		if hole.depth < MIN_DEPTH then return nil end
		local fault = Fault(hole, was, x0, z0, n)
		if not fault then return hole end
		hole.limit = fault
	end
	return nil
end

-- options:
--   outline             the area
--   holes               those that are there already, in this area or not: new ones keep clear of them
--   things              { {x, z, half}, ... } to keep clear of: trees, buildings (half: half their size)
--   richness(x, z)      of the clay. 0: none
--   height(x, z)        of the ground, as it was to begin with
--   gentle(x, z)        is it flat enough to dig?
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
					local outer = ClayPit.Outer(hole)
					room = math.min(room, math.sqrt((x - outer.x) ^ 2 + (z - outer.z) ^ 2) - outer.radius - APART)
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
		local hole, room = Shape(best, options), math.floor(best.room)
		if hole then
			new[#new + 1] = hole
			for _, p in ipairs(places) do
				p.room = math.min(p.room, math.sqrt((p.x - best.x) ^ 2 + (p.z - best.z) ^ 2) - room - APART)
			end
		end
		best.room = 0
	end
	return new
end

return ClayPit
