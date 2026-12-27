function gadget:GetInfo()
	return {
		name = "Fields: ground texture",
		desc = "Fills fields with ploughed furrows, coloured by what is growing in them",
		author = "FLOZi",
		date = "26 December 2026",
		license = "GNU GPL v2",
		layer = 0,
		enabled = true
	}
end

if (gadgetHandler:IsSyncedCode()) then
	return false
end
--UNSYNCED

--------------------------------------------------------------------------------
-- Each furrow is a strip of ground drawn with two Lua ground decals: the part that has
-- been worked, and the rest. The boundary between them follows the worker along the row.
--
-- Told what to draw by production_fields.lua:
-- Under the furrows, along the fence, on both sides, is a band of scrubby dirt. It shows
-- wherever they don't reach: beside a fence that is not parallel to them, and by the gate.
-- In the gateway is a patch of trodden ground, over the ends of the furrows that stop there.
-- The engine draws decals in the order they were made: the band, the furrows, the gateway.
--
--   FieldFurrows  oid, state, growth (0-100), text, verge, gateway   all about the field: replaces
--                 whatever was drawn before. A line per furrow, of 11 numbers: the strip's
--                 corners (x, z of start left, end left, end right, start right), the part
--                 worked (0-1), from its start (1) or its end (0), and skipped (1) or not (0)
--                 verge: a line for each piece of the band, just its corners
--                 gateway: the same for the patch there, or nothing
--   FieldWorked   oid, furrow, part, fromStart, skipped
--   FieldGrowth   oid, growth
--   FieldGone     oid
--
-- The textures are unittextures/furrow.png, scrub.png and gateway.png. Decals can only use what is in the engine's decal
-- atlas; graphics.decals in gamedata/resources.lua is what puts it there.
--------------------------------------------------------------------------------

local TEXTURE = "maindecal_1" -- the engine's name for the first entry in graphics.decals
local SCRUB_TEXTURE = "maindecal_2"
local GATEWAY_TEXTURE = "maindecal_3"
local WRAP = 64 -- elmos of furrow to one length of the texture
local HEIGHT_STEP, HEIGHT_SPARE = 32, 12

local FALLOW, SOWING, GROWING, HARVESTING = 0, 1, 2, 3 -- Field.state

-- Red, green and blue multiply the texture (0.5 leaves it as it is, 1 doubles it); the
-- last is how solid it is over the grass.
local STUBBLE = { 0.88, 0.80, 0.64, 0.65 } -- fallow, and after the harvest
local SOIL    = { 0.55, 0.50, 0.45, 0.95 } -- freshly sown
local SHOOTS  = { 0.52, 0.72, 0.36, 0.95 } -- half grown
local RIPE    = { 1.00, 0.95, 0.58, 0.95 } -- ready to cut
local SHOOTS_AT = 60 -- growth (%) at which it is greenest

local SCRUB   = { 0.68, 0.63, 0.55, 1.00 } -- by the fence, whatever the season
local TRODDEN = { 0.66, 0.61, 0.53, 1.00 } -- and in the gateway

local fields = {} -- fields[oid] = {state, growth, strips, verge, gateway}. The last two: decal IDs

local function Mix(a, b, t)
	local c = {}
	for i = 1, 4 do c[i] = a[i] + (b[i] - a[i]) * t end
	return c
end

local function Crop(growth)
	if growth < SHOOTS_AT then
		return Mix(SOIL, SHOOTS, growth / SHOOTS_AT)
	end
	return Mix(SHOOTS, RIPE, math.min((growth - SHOOTS_AT) / (100 - SHOOTS_AT), 1))
end

-- The colours of the worked part of a strip and the rest of it
local function Colours(field, strip)
	if strip.skipped or field.state == FALLOW then
		return STUBBLE, STUBBLE
	elseif field.state == SOWING then
		return SOIL, STUBBLE
	elseif field.state == GROWING then
		local crop = Crop(field.growth)
		return crop, crop
	else
		return STUBBLE, RIPE
	end
end

local function NewDecal(texture)
	local id = Spring.CreateGroundDecal()
	if not id then return nil end -- ground decals are turned off
	if not Spring.SetGroundDecalTexture(id, texture or TEXTURE, true) then
		Spring.DestroyGroundDecal(id)
		return nil
	end
	-- Straight down, not square to the slope, so that neighbours meet on any ground
	Spring.SetGroundDecalNormal(id, 0, 1, 0)
	return id
end

-- The length of a strip, down the middle, from its corners
local function Length(n)
	return math.sqrt((n[3] + n[5] - n[1] - n[7]) ^ 2 + (n[4] + n[6] - n[2] - n[8]) ^ 2) / 2
end

-- Cuts any slanting ends off a strip. The engine draws a decal as two triangles, and skews the
-- texture to suit the slant of an end over the whole of a triangle, which is most of the
-- length: a long strip has to be square at both ends, or it looks smeared.
-- Returns an array of 1 to 3 pieces: {corners, length, offset, from, to}. from and to are
-- how far along the strip it is (0-1).
local MIN_SLANT = 1 -- elmos
local function Split(c, offset)
	local length = Length(c)
	local dx, dz = (c[3] + c[5] - c[1] - c[7]) / 2 / length, (c[4] + c[6] - c[2] - c[8]) / 2 / length
	local function Along(i) return c[i] * dx + c[i + 1] * dz end
	local l1, l2, r2, r1 = Along(1), Along(3), Along(5), Along(7) -- left and right, start and end
	local start = (l1 + r1) / 2
	local a, b = math.max(l1, r1), math.min(l2, r2) -- square between these
	if length < 1 or b - a < 8 then -- too short to be worth it
		return { { corners = c, length = length, offset = offset, from = 0, to = 1 } }
	end
	local function Left(at) local t = (at - l1) / (l2 - l1); return c[1] + (c[3] - c[1]) * t, c[2] + (c[4] - c[2]) * t end
	local function Right(at) local t = (at - r1) / (r2 - r1); return c[7] + (c[5] - c[7]) * t, c[8] + (c[6] - c[8]) * t end
	local pieces = {}
	local function Add(from, to, x1, z1, x2, z2, x3, z3, x4, z4)
		pieces[#pieces + 1] = { corners = { x1, z1, x2, z2, x3, z3, x4, z4 }, length = to - from,
			offset = offset + from - start, from = (from - start) / length, to = (to - start) / length }
	end
	local slant1, slant2 = math.abs(l1 - r1) > MIN_SLANT, math.abs(l2 - r2) > MIN_SLANT
	local x1, z1 = c[1], c[2]
	local x4, z4 = c[7], c[8]
	if slant1 then
		x1, z1 = Left(a)
		x4, z4 = Right(a)
		Add(start, a, c[1], c[2], x1, z1, x4, z4, c[7], c[8])
	end
	local x2, z2 = c[3], c[4]
	local x3, z3 = c[5], c[6]
	if slant2 then
		x2, z2 = Left(b)
		x3, z3 = Right(b)
	end
	local finish = start + length
	Add(slant1 and a or start, slant2 and b or finish, x1, z1, x2, z2, x3, z3, x4, z4)
	if slant2 then Add(b, finish, x2, z2, c[3], c[4], c[5], c[6], x3, z3) end
	return pieces
end

-- Puts a decal over the part of a piece from `from` to `to` (0-1)
local function Place(id, strip, from, to, colour)
	if to - from < 0.001 then
		Spring.SetGroundDecalAlpha(id, 0, 0)
		return
	end
	local c = strip.corners
	local function Along(i, j, t) return c[i] + (c[j] - c[i]) * t end
	local lx1, lz1, lx2, lz2 = Along(1, 3, from), Along(2, 4, from), Along(1, 3, to), Along(2, 4, to)
	local rx1, rz1, rx2, rz2 = Along(7, 5, from), Along(8, 6, from), Along(7, 5, to), Along(8, 6, to)

	-- A decal is a box, centred on the ground at its middle. It has to reach the highest and
	-- lowest ground under it, and no further: the taller it is, the more it costs to draw.
	local ax, az, bx, bz = (lx1 + rx1) / 2, (lz1 + rz1) / 2, (lx2 + rx2) / 2, (lz2 + rz2) / 2
	local middle = Spring.GetGroundHeight((ax + bx) / 2, (az + bz) / 2)
	local length = math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2)
	local samples = math.max(math.ceil(length / HEIGHT_STEP), 1)
	local reach = 0
	for s = 0, samples do
		local t = s / samples
		reach = math.max(reach, math.abs(Spring.GetGroundHeight(ax + (bx - ax) * t, az + (bz - az) * t) - middle))
	end

	Spring.SetGroundDecalQuadPosAndHeight(id, lx1, lz1, lx2, lz2, rx2, rz2, rx1, rz1, reach + HEIGHT_SPARE)
	-- the texture carries on from one part of the strip to the other
	Spring.SetGroundDecalTextureParams(id, strip.wrap or WRAP, strip.offset + strip.length * from)
	Spring.SetGroundDecalTint(id, colour[1], colour[2], colour[3], 0.5)
	Spring.SetGroundDecalAlpha(id, colour[4], 0)
end

local function Draw(field, strip)
	if not strip.decals then return end
	local worked, rest = Colours(field, strip)
	-- how far along the strip the colour changes, and what it is before and after
	local change, before, after = strip.part, worked, rest
	if not strip.fromStart then
		change, before, after = 1 - strip.part, rest, worked
	end
	if worked == rest then change = 1 end -- all one colour: no need for both
	for i, piece in ipairs(strip.pieces) do
		local at = math.min(math.max((change - piece.from) / (piece.to - piece.from), 0), 1)
		Place(strip.decals[2 * i - 1], piece, 0, at, before)
		Place(strip.decals[2 * i], piece, at, 1, after)
	end
end

local function Destroy(ids)
	for _, id in ipairs(ids or {}) do Spring.DestroyGroundDecal(id) end
end

local function Remove(oid)
	local field = fields[oid]
	if not field then return end
	for _, strip in ipairs(field.strips) do Destroy(strip.decals) end
	Destroy(field.verge)
	Destroy(field.gateway)
	fields[oid] = nil
end

local function Numbers(line)
	local n = {}
	for number in line:gmatch("%S+") do n[#n + 1] = tonumber(number) end
	return n
end

local function FieldFurrows(_, oid, state, growth, text, verge, gateway)
	Remove(oid)
	local field = { state = state, growth = growth, strips = {}, verge = {}, gateway = {} }
	local count = 0
	for line in verge:gmatch("[^\n]+") do
		count = count + 1
		for _, piece in ipairs(Split(Numbers(line), count * 23 % WRAP)) do
			local id = NewDecal(SCRUB_TEXTURE)
			if not id then break end
			Place(id, piece, 0, 1, SCRUB)
			field.verge[#field.verge + 1] = id
		end
	end
	for line in text:gmatch("[^\n]+") do
		local n = Numbers(line)
		local index = #field.strips + 1
		local strip = {
			pieces = Split(n, index * 37 % WRAP), -- (so that the repeats in neighbouring rows don't line up)
			part = n[9], fromStart = n[10] == 1, skipped = n[11] == 1,
		}
		local decals = {}
		for i = 1, 2 * #strip.pieces do decals[i] = NewDecal() end
		if #decals == 2 * #strip.pieces then
			strip.decals = decals
		else
			Destroy(decals)
		end
		field.strips[index] = strip
		Draw(field, strip)
	end
	local corners = Numbers(gateway or "")
	local id = corners[8] and NewDecal(GATEWAY_TEXTURE)
	if id then
		local length = Length(corners)
		Place(id, { corners = corners, length = length, offset = 0, wrap = length }, 0, 1, TRODDEN) -- the whole picture, once
		field.gateway[1] = id
	end
	fields[oid] = field
	if field.strips[1] and not field.strips[1].decals then
		Spring.Echo("[fields] can't draw furrows: ground decals are off, or furrow.png is not in the decal atlas")
	end
end

local function FieldWorked(_, oid, index, part, fromStart, skipped)
	local field = fields[oid]
	local strip = field and field.strips[index]
	if strip then
		strip.part, strip.fromStart, strip.skipped = part, fromStart == 1, skipped == 1
		Draw(field, strip)
	end
end

local function FieldGrowth(_, oid, growth)
	local field = fields[oid]
	if field then
		field.growth = growth
		for _, strip in ipairs(field.strips) do Draw(field, strip) end
	end
end

local function FieldGone(_, oid)
	Remove(oid)
end

function gadget:Initialize()
	gadgetHandler:AddSyncAction("FieldFurrows", FieldFurrows)
	gadgetHandler:AddSyncAction("FieldWorked", FieldWorked)
	gadgetHandler:AddSyncAction("FieldGrowth", FieldGrowth)
	gadgetHandler:AddSyncAction("FieldGone", FieldGone)
end

function gadget:Shutdown()
	local oids = {}
	for oid in pairs(fields) do oids[#oids + 1] = oid end
	for _, oid in ipairs(oids) do Remove(oid) end
	for _, name in ipairs({ "FieldFurrows", "FieldWorked", "FieldGrowth", "FieldGone" }) do
		gadgetHandler:RemoveSyncAction(name)
	end
end
