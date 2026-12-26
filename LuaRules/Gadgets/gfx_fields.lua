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
--   FieldFurrows  oid, state, growth (0-100), text   everything about the field: replaces
--                 whatever was drawn before. A line per furrow, of 11 numbers: the strip's
--                 corners (x, z of start left, end left, end right, start right), the part
--                 worked (0-1), from its start (1) or its end (0), and skipped (1) or not (0)
--   FieldWorked   oid, furrow, part, fromStart, skipped
--   FieldGrowth   oid, growth
--   FieldGone     oid
--
-- The texture is unittextures/furrow.png. Decals can only use what is in the engine's decal
-- atlas; graphics.decals in gamedata/resources.lua is what puts it there.
--------------------------------------------------------------------------------

local TEXTURE = "maindecal_1" -- the engine's name for the first entry in graphics.decals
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

local fields = {} -- fields[oid] = {state, growth, strips}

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

local function NewDecal()
	local id = Spring.CreateGroundDecal()
	if not id then return nil end -- ground decals are turned off
	if not Spring.SetGroundDecalTexture(id, TEXTURE, true) then
		Spring.DestroyGroundDecal(id)
		return nil
	end
	-- Straight down, not square to the slope, so that neighbours meet on any ground
	Spring.SetGroundDecalNormal(id, 0, 1, 0)
	return id
end

-- Puts a decal over the part of the strip from `from` to `to` (0-1)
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
	Spring.SetGroundDecalTextureParams(id, WRAP, strip.offset + strip.length * from)
	Spring.SetGroundDecalTint(id, colour[1], colour[2], colour[3], 0.5)
	Spring.SetGroundDecalAlpha(id, colour[4], 0)
end

local function Draw(field, strip)
	if not strip.decals then return end
	local worked, rest = Colours(field, strip)
	local a, b = strip.decals[1], strip.decals[2]
	if worked == rest then -- all one colour: no need for both
		Place(a, strip, 0, 1, worked)
		Place(b, strip, 0, 0, rest)
	elseif strip.fromStart then
		Place(a, strip, 0, strip.part, worked)
		Place(b, strip, strip.part, 1, rest)
	else
		Place(a, strip, 1 - strip.part, 1, worked)
		Place(b, strip, 0, 1 - strip.part, rest)
	end
end

local function Remove(oid)
	local field = fields[oid]
	if not field then return end
	for _, strip in ipairs(field.strips) do
		for _, id in ipairs(strip.decals or {}) do
			Spring.DestroyGroundDecal(id)
		end
	end
	fields[oid] = nil
end

local function FieldFurrows(_, oid, state, growth, text)
	Remove(oid)
	local field = { state = state, growth = growth, strips = {} }
	for line in text:gmatch("[^\n]+") do
		local n = {}
		for number in line:gmatch("%S+") do n[#n + 1] = tonumber(number) end
		local index = #field.strips + 1
		local strip = {
			corners = n,
			part = n[9], fromStart = n[10] == 1, skipped = n[11] == 1,
			length = math.sqrt((n[3] + n[5] - n[1] - n[7]) ^ 2 + (n[4] + n[6] - n[2] - n[8]) ^ 2) / 2,
			offset = index * 37 % WRAP, -- so that the repeats in neighbouring rows don't line up
		}
		local a = NewDecal()
		local b = a and NewDecal()
		if b then strip.decals = { a, b } end
		field.strips[index] = strip
		Draw(field, strip)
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
