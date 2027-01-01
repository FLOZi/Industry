--------------------------------------------------------------------------------
-- geology.lua
--
-- What is in the ground: clay, coal and stone, in deposits with an outline each (as fields and coppices have).
-- Deposits of different kinds can lie over one another, and often should: hereabouts clay and coal come from
-- the same measures. Pure Lua, no Spring dependency. world_geology.lua has the ones of the map that is played.
--
--   deposit   { kind =, richness =, outline = { {x =, z =}, ... } }
--             richness: how fast it can be got out, 1 being ordinary. Nothing runs out
--
--   Geology.Read(list)                      deposits from a map's file (LuaRules/Configs/geology/). Also what is
--                                           wrong with any that were left out: a list of text
--   Geology.Write(deposits)                 the text of such a file, as a list of lines
--   Geology.Check(outline)                  true, or nil and what is wrong with it
--   Geology.Richness(deposits, kind, x, z)  of the richest deposit of that kind there. 0: none
--   Geology.Generate(options)               deposits for a map that has no file: the same every time
--   Geology.Hatch(outline, angle, apart)    the lines to shade it with: { {ax, az, bx, bz}, ... }
--------------------------------------------------------------------------------

local FieldShape = VFS.Include("LuaRules/Includes/fieldshape.lua", nil, VFS.ZIP)

local Geology = {}

Geology.KINDS = { "clay", "coal", "stone" }
local isKind = {}
for _, kind in ipairs(Geology.KINDS) do isKind[kind] = true end
function Geology.IsKind(kind) return isKind[kind] or false end

function Geology.Check(outline)
	if #outline < 3 then return nil, "it needs three corners or more" end
	if not FieldShape.IsSimple(outline) then return nil, "its edges cross" end
	return true
end

function Geology.Read(list)
	local deposits, problems = {}, {}
	for n, entry in ipairs(list) do
		local outline = {}
		for i = 1, #entry - 1, 2 do outline[#outline + 1] = { x = entry[i], z = entry[i + 1] } end
		local ok, why = Geology.Check(outline)
		if #entry % 2 == 1 then ok, why = nil, "it has an x without a z" end
		if not isKind[entry.kind] then ok, why = nil, "there is no kind of ground called " .. tostring(entry.kind) end
		if ok then
			deposits[#deposits + 1] = { kind = entry.kind, richness = entry.richness or 1, outline = outline }
		else
			problems[#problems + 1] = "deposit " .. n .. ": " .. why
		end
	end
	return deposits, problems
end

function Geology.Write(deposits)
	local lines = { "return {" }
	for _, deposit in ipairs(deposits) do
		local corners = {}
		for i, c in ipairs(deposit.outline) do corners[i] = string.format("%d, %d", c.x, c.z) end
		lines[#lines + 1] = string.format("\t{ kind = \"%s\", richness = %g, %s },", deposit.kind, deposit.richness, table.concat(corners, ",  "))
	end
	lines[#lines + 1] = "}"
	return lines
end

function Geology.Richness(deposits, kind, x, z)
	local best = 0
	for _, deposit in ipairs(deposits) do
		if deposit.kind == kind and deposit.richness > best and FieldShape.Contains(deposit.outline, x, z) then
			best = deposit.richness
		end
	end
	return best
end

-- GENERATING
-- Coal is anywhere that is not too steep, and each time with clay partly over it. There is more clay on low ground,
-- and stone on high ground that is not too steep to quarry. There is always stone and clay not far from where the town starts.
--
-- (Its own dice, so as to be the same whatever else has been thrown. The engine's Lua has whole numbers only as
-- far as 2^24, so they are small ones.)
local function Dice(seed)
	local s = seed % 6075
	return function(low, high)
		s = (s * 106 + 1283) % 6075
		return low + (high - low) * s / 6075
	end
end

local TRIES = 60 -- places looked at for each deposit...
local CHOICE = 10 -- ...and of those that will do, how many the best is taken from
local APART = 200 -- elmos between two of a kind, at least
local CORNERS = 9
local ROUND = 8
local EDGE = 64

-- options:
--   seed                 a whole number
--   sizeX, sizeZ         of the map
--   height(x, z)         of the ground, as the map has it. Below 0 is water
--   startX, startZ       where the town starts
function Geology.Generate(options)
	local sizeX, sizeZ, height = options.sizeX, options.sizeZ, options.height
	local dice = Dice(options.seed)
	local along = dice(0, math.pi) -- the way the measures run: deposits are longer that way
	local deposits, circles = {}, {}

	local function Slope(x, z)
		return math.abs(height(x + 64, z) - height(x - 64, z)) + math.abs(height(x, z + 64) - height(x, z - 64))
	end
	-- Is there land here, and nothing of this kind too near?
	local function Free(kind, x, z, radius)
		if x < radius or z < radius or x > sizeX - radius or z > sizeZ - radius or height(x, z) < 0 then return false end
		for _, c in ipairs(circles) do
			if c.kind == kind and (c.x - x) ^ 2 + (c.z - z) ^ 2 < (c.radius + radius + APART) ^ 2 then return false end
		end
		return true
	end
	local function Add(kind, x, z, radius)
		local outline = {}
		for i = 1, CORNERS do
			local a = (i - 1) / CORNERS * 2 * math.pi
			local r = radius * dice(0.65, 0.95)
			local u, v = math.cos(a) * r * 1.05, math.sin(a) * r * 0.75
			local px, pz = x + u * math.cos(along) - v * math.sin(along), z + u * math.sin(along) + v * math.cos(along)
			outline[i] = {
				x = math.floor(math.max(EDGE, math.min(px, sizeX - EDGE)) / ROUND + 0.5) * ROUND,
				z = math.floor(math.max(EDGE, math.min(pz, sizeZ - EDGE)) / ROUND + 0.5) * ROUND,
			}
		end
		circles[#circles + 1] = { kind = kind, x = x, z = z, radius = radius }
		if Geology.Check(outline) then
			deposits[#deposits + 1] = { kind = kind, richness = math.floor(dice(0.75, 1.55) * 4) / 4, outline = outline }
		end
	end
	-- Looks for the best place for one, as `rate` has it (the lowest), and puts it there
	local function Place(kind, radius, rate, pick)
		local best, bestX, bestZ
		local seen = 0
		for _ = 1, TRIES do
			local x, z = pick(radius)
			if Free(kind, x, z, radius) then
				seen = seen + 1
				local r = rate(x, z)
				if not best or r < best then best, bestX, bestZ = r, x, z end
				if seen >= CHOICE then break end
			end
		end
		if best then Add(kind, bestX, bestZ, radius) end
		return bestX, bestZ
	end
	local function Anywhere(radius) return dice(radius, sizeX - radius), dice(radius, sizeZ - radius) end
	local function Low(x, z) return height(x, z) + Slope(x, z) end
	local function High(x, z) return 2 * Slope(x, z) - height(x, z) end

	-- what the town needs first, near it: stone, and then clay for a brickworks
	local function NearTown()
		local a, r = dice(0, 2 * math.pi), dice(900, 1800)
		return options.startX + math.cos(a) * r, options.startZ + math.sin(a) * r
	end
	Place("stone", dice(300, 400), Slope, NearTown)
	Place("clay", dice(350, 500), Low, NearTown)
	local area = sizeX * sizeZ / 10240 ^ 2 -- 1: a map of 20 x 20
	for _ = 1, math.max(math.floor(4 * area + 0.5), 1) do
		local radius = dice(450, 700)
		local x, z = Place("coal", radius, Slope, Anywhere)
		if x then
			Place("clay", dice(350, 550), Low, function()
				local a = dice(0, 2 * math.pi)
				return x + math.cos(a) * radius * 0.7, z + math.sin(a) * radius * 0.7
			end)
		end
	end
	for _ = 1, math.max(math.floor(2 * area + 0.5), 1) do Place("clay", dice(350, 550), Low, Anywhere) end
	for _ = 1, math.max(math.floor(4 * area + 0.5), 1) do Place("stone", dice(300, 500), High, Anywhere) end
	return deposits
end

-- SHADING
function Geology.Hatch(outline, angle, apart)
	local lines = {}
	local cos, sin = math.cos(angle), math.sin(angle)
	local turned, low, high = {}, math.huge, -math.huge -- turned so that the lines run along u
	for i, c in ipairs(outline) do
		local v = -c.x * sin + c.z * cos
		turned[i] = { u = c.x * cos + c.z * sin, v = v }
		low, high = math.min(low, v), math.max(high, v)
	end
	for n = math.ceil(low / apart), math.floor(high / apart) do
		local v, at = n * apart, {}
		for i, a in ipairs(turned) do
			local b = turned[i % #turned + 1]
			if (a.v > v) ~= (b.v > v) then at[#at + 1] = a.u + (v - a.v) / (b.v - a.v) * (b.u - a.u) end
		end
		table.sort(at)
		for i = 1, #at - 1, 2 do
			lines[#lines + 1] = { at[i] * cos - v * sin, at[i] * sin + v * cos, at[i + 1] * cos - v * sin, at[i + 1] * sin + v * cos }
		end
	end
	return lines
end

return Geology
