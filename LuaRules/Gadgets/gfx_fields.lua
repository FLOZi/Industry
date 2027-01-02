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
-- Where furrows stop inside the field are round patches of scrub, over the ends of them.
-- The engine draws decals in the order they were made: band, furrows, patches, gateway.
--
--   FieldFurrows  oid, state, growth (0-100), text, verge, gateway, ragged, crop   all about the field: replaces
--                 whatever was drawn before. A line per furrow, of 11 numbers: the strip's
--                 corners (x, z of start left, end left, end right, start right), the part
--                 worked (0-1), from its start (1) or its end (0), and skipped (1) or not (0)
--                 verge: a line for each piece of the band, just its corners
--                 gateway: the same for the patch there, or nothing
--                 ragged: a line for each round patch, with its x and z
--                 crop: its name, a key of GG.Crops
--   FieldWorked   oid, furrow, part, fromStart, skipped, unitID of who is at work on it (or -1)
--   FieldGrowth   oid, growth
--   FieldGone     oid
--   FieldsAfresh  forget them all: they are about to be sent again (a game was loaded)
--
-- The textures are unittextures/furrow.png, stubble.png, scrub.png, gateway.png and scrub_patch.png. Decals can only use what is in the engine's decal
-- atlas; graphics.decals in gamedata/resources.lua is what puts it there.
--------------------------------------------------------------------------------

-- What grows stands on top of all that: LuaRules/Includes/crops.lua, which is told the same. Where it can't be drawn, the colour of the
-- furrows shows how the crop is instead, as it did before there was any.

local Crops = VFS.Include("LuaRules/Includes/crops.lua", nil, VFS.ZIP)
local crops -- or nil if it can't be drawn

local TEXTURE = "maindecal_1" -- the engine's name for the first entry in graphics.decals
local SCRUB_TEXTURE = "maindecal_2"
local GATEWAY_TEXTURE = "maindecal_3"
local PATCH_TEXTURE = "maindecal_4"
local STUBBLE_TEXTURE = "maindecal_17"
-- The engine finds a normal map by the name of the picture, furrow_normal.png, and calls it normdecal_1. Those without one have what
-- the engine itself has for that
local NORMALS = { [TEXTURE] = "normdecal_1", [STUBBLE_TEXTURE] = "normdecal_17" }
local NO_NORMALS = "%FB_NORM%"
local PATCH_SIZE = 60 -- elmos across, with its faded edge
-- What is in furrow.png and scrub.png repeats every WRAP elmos, and is there six times over, with SPARE elmos more of it at each end that
-- are never drawn (Tools/art/fields/repeats.py). So no decal need go over the end of its picture, which tore a line across it: where the
-- engine's shader wraps round within a decal, it reads a far too small copy of the whole atlas for the pixels at the join.
local WRAP, LONG, SPARE = 64, 6 * 64, 4
local LONGEST = LONG - WRAP -- elmos: wherever in the first WRAP of the picture a decal starts, one this long fits in it
-- Each row is drawn EDGE elmos too wide on both sides, so that it lies over the one beside it, and its picture fades out there (Tools/art/
-- fields/furrows.py). The engine fades every decal out at its very edge: where two only met, the grass under them showed as a thin line.
local WIDE, EDGE = 16, 1
local HEIGHT_STEP, HEIGHT_SPARE = 32, 12

local FALLOW, SOWING, GROWING, HARVESTING = 0, 1, 2, 3 -- Field.state

-- Red, green and blue multiply the texture (0.5 leaves it as it is, 1 doubles it); the
-- last is how solid it is over the grass: the rows are all solid, or they would be seen twice where they lie over each other.
local STUBBLE = { 0.50, 0.50, 0.50, 1.00, texture = STUBBLE_TEXTURE } -- fallow, and after the harvest
local SOIL    = { 0.50, 0.50, 0.50, 1.00 } -- freshly sown
local SHOOTS  = { 0.48, 0.72, 0.36, 1.00 } -- half grown
local RIPE    = { 0.95, 0.95, 0.60, 1.00 } -- ready to cut
local SHOOTS_AT = 60 -- growth (%) at which it is greenest

local SCRUB   = { 0.68, 0.63, 0.55, 1.00 } -- by the fence, whatever the season
local TRODDEN = { 0.66, 0.61, 0.53, 1.00 } -- and in the gateway

local fields = {} -- fields[oid] = {state, growth, strips, verge, patches}. The last two: decal IDs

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
	elseif crops and crops:Working() then -- it is the ground that is seen, between what stands on it
		if field.state == GROWING then return SOIL, SOIL end
		return STUBBLE, SOIL
	elseif field.state == GROWING then
		local crop = Crop(field.growth)
		return crop, crop
	else
		return STUBBLE, RIPE
	end
end

-- Decals that are done with are hidden and used again, not destroyed: Recoil can go on showing one after
-- DestroyGroundDecal (its issue 1349), so that a field that had shrunk was still seen at its old size.
-- They are drawn in order of ID, and a field is made from the bottom up, so the lowest goes first.
local spare = {} -- decal IDs
local sorted = true -- highest first?

local function NewDecal(texture)
	if not sorted then
		table.sort(spare, function(a, b) return a > b end)
		sorted = true
	end
	local id = table.remove(spare) or Spring.CreateGroundDecal()
	if not id then return nil end -- ground decals are turned off
	if not Spring.SetGroundDecalTexture(id, texture or TEXTURE, true) then
		Spring.DestroyGroundDecal(id)
		return nil
	end
	Spring.SetGroundDecalTexture(id, NO_NORMALS, false) -- (it may have been a row before)
	Spring.SetGroundDecalRotation(id, 0)
	-- Straight down, not square to the slope, so that neighbours meet on any ground
	Spring.SetGroundDecalNormal(id, 0, 1, 0)
	return id
end

-- The length of a strip, down the middle, from its corners
local function Length(n)
	return math.sqrt((n[3] + n[5] - n[1] - n[7]) ^ 2 + (n[4] + n[6] - n[2] - n[8]) ^ 2) / 2
end

-- The corners of a row with EDGE more on each side (a slanting end goes on as it was)
local function Widen(n)
	local by = EDGE / WIDE
	local sx, sz, ex, ez = (n[1] - n[7]) * by, (n[2] - n[8]) * by, (n[3] - n[5]) * by, (n[4] - n[6]) * by
	local c = { n[1] + sx, n[2] + sz, n[3] + ex, n[4] + ez, n[5] - ex, n[6] - ez, n[7] - sx, n[8] - sz }
	-- a side that is (nearly) a point would be turned inside out
	local dx, dz = n[3] + n[5] - n[1] - n[7], n[4] + n[6] - n[2] - n[8]
	for _, k in ipairs({ { 1, 3 }, { 7, 5 } }) do
		local i, j = k[1], k[2]
		if (c[j] - c[i]) * dx + (c[j + 1] - c[i + 1]) * dz <= 0 then
			local x, z = (c[i] + c[j]) / 2, (c[i + 1] + c[j + 1]) / 2
			c[i], c[i + 1], c[j], c[j + 1] = x, z, x, z
		end
	end
	return c
end

-- Cuts any slanting ends off a strip. The engine draws a decal as two triangles, and skews the
-- texture to suit the slant of an end over the whole of a triangle, which is most of the
-- length: a long strip has to be square at both ends, or it looks smeared.
-- It is cut as well wherever it would be too long for its picture.
-- Returns an array of pieces: {corners, length, offset, from, to}. from and to are
-- how far along the strip it is (0-1).
-- None of the pieces comes to a point: the engine divides by the lengths of the sides, and
-- draws nothing at all if one is 0. A slanting end is cut off POINT elmos further in instead.
local MIN_SLANT = 1 -- elmos
local POINT = 2
local function Split(c, offset)
	local length = Length(c)
	local dx, dz = (c[3] + c[5] - c[1] - c[7]) / 2 / length, (c[4] + c[6] - c[2] - c[8]) / 2 / length
	local function Along(i) return c[i] * dx + c[i + 1] * dz end
	local l1, l2, r2, r1 = Along(1), Along(3), Along(5), Along(7) -- left and right, start and end
	local start = (l1 + r1) / 2
	local slant1, slant2 = math.abs(l1 - r1) > MIN_SLANT, math.abs(l2 - r2) > MIN_SLANT
	local a = math.max(l1, r1) + (slant1 and POINT or 0) -- square between these
	local b = math.min(l2, r2) - (slant2 and POINT or 0)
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
	local from, to = slant1 and a or start, slant2 and b or finish
	local parts = math.max(math.ceil((to - from) / LONGEST - 1e-6), 1)
	for i = 1, parts do
		local s, t = (i - 1) / parts, i / parts
		Add(from + (to - from) * s, from + (to - from) * t,
			x1 + (x2 - x1) * s, z1 + (z2 - z1) * s, x1 + (x2 - x1) * t, z1 + (z2 - z1) * t,
			x4 + (x3 - x4) * t, z4 + (z3 - z4) * t, x4 + (x3 - x4) * s, z4 + (z3 - z4) * s)
	end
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

	-- Never a triangle: see POINT
	local dx, dz = (lx2 + rx2 - lx1 - rx1), (lz2 + rz2 - lz1 - rz1)
	local both = math.max(math.sqrt(dx * dx + dz * dz), 0.01)
	if math.abs(lx2 - lx1) + math.abs(lz2 - lz1) < 0.1 then lx2, lz2 = lx1 + dx / both / 2, lz1 + dz / both / 2 end
	if math.abs(rx2 - rx1) + math.abs(rz2 - rz1) < 0.1 then rx2, rz2 = rx1 + dx / both / 2, rz1 + dz / both / 2 end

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

	if strip.row then
		-- The engine takes a normal map to lie along x, whichever way the corners are, and turned by the decal's rotation. That turns the
		-- corners as well, about the middle of them: so they are turned back first.
		local ca, sa = dx / both, dz / both
		local turn = math.acos(math.max(math.min(ca, 1), -1)) * (sa < 0 and -1 or 1)
		local mx, mz = (lx1 + lx2 + rx1 + rx2) / 4, (lz1 + lz2 + rz1 + rz2) / 4
		local function Back(x, z) x, z = x - mx, z - mz; return mx + x * ca + z * sa, mz + z * ca - x * sa end
		lx1, lz1 = Back(lx1, lz1); lx2, lz2 = Back(lx2, lz2); rx1, rz1 = Back(rx1, rz1); rx2, rz2 = Back(rx2, rz2)
		Spring.SetGroundDecalRotation(id, turn)
		local texture = colour.texture or TEXTURE
		if Spring.SetGroundDecalTexture(id, texture, true) then Spring.SetGroundDecalTexture(id, NORMALS[texture], false) end
	end
	Spring.SetGroundDecalQuadPosAndHeight(id, lx1, lz1, lx2, lz2, rx2, rz2, rx1, rz1, reach + HEIGHT_SPARE)
	-- the texture carries on from one part of the strip to the other
	local at = strip.offset + strip.length * from
	if strip.wrap then
		Spring.SetGroundDecalTextureParams(id, strip.wrap, at) -- the whole picture, once
	else
		Spring.SetGroundDecalTextureParams(id, LONG + 2 * SPARE, SPARE + at % WRAP)
	end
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
	for _, id in ipairs(ids or {}) do
		Spring.SetGroundDecalAlpha(id, 0, 0)
		spare[#spare + 1] = id
		sorted = false
	end
end

local function Remove(oid, keep) -- keep: what stands there, as it is about to be told of it afresh
	local field = fields[oid]
	if not field then return end
	for _, strip in ipairs(field.strips) do Destroy(strip.decals) end
	Destroy(field.verge)
	Destroy(field.patches)
	if crops and not keep then crops:Gone(oid) end
	fields[oid] = nil
end

local function Numbers(line)
	local n = {}
	for number in line:gmatch("%S+") do n[#n + 1] = tonumber(number) end
	return n
end

local function FieldFurrows(_, oid, state, growth, text, verge, gateway, ragged, crop)
	Remove(oid, true)
	local field = { state = state, growth = growth, strips = {}, verge = {}, patches = {} }
	local count, rows = 0, {}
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
			pieces = Split(Widen(n), index * 37 % WRAP), -- (so that the repeats in neighbouring rows don't line up)
			part = n[9], fromStart = n[10] == 1, skipped = n[11] == 1,
		}
		for _, piece in ipairs(strip.pieces) do piece.row = true end
		rows[index] = { corners = n, part = strip.part, fromStart = strip.fromStart, skipped = strip.skipped }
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
	local function Picture(texture, corners, colour) -- the whole of it, once
		local id = NewDecal(texture)
		if not id then return end
		local length = Length(corners)
		Place(id, { corners = corners, length = length, offset = 0, wrap = length }, 0, 1, colour)
		field.patches[#field.patches + 1] = id
	end
	for line in (ragged or ""):gmatch("[^\n]+") do
		local n = Numbers(line)
		local turn = #field.patches * 2.4 -- (so that they don't all look the same)
		local c, s = math.cos(turn) * PATCH_SIZE / 2, math.sin(turn) * PATCH_SIZE / 2
		local x, z = n[1], n[2]
		Picture(PATCH_TEXTURE, { x - c + s, z - s - c, x + c + s, z + s - c, x + c - s, z + s + c, x - c - s, z - s + c }, SCRUB)
	end
	local corners = Numbers(gateway or "")
	if corners[8] then Picture(GATEWAY_TEXTURE, corners, TRODDEN) end
	field.rows = rows
	fields[oid] = field
	if crops then crops:Field(oid, state, growth, crop, rows) end
	if field.strips[1] and not field.strips[1].decals then
		Spring.Echo("[fields] can't draw furrows: ground decals are off, or furrow.png is not in the decal atlas")
	end
end

local function FieldWorked(_, oid, index, part, fromStart, skipped, unitID)
	local field = fields[oid]
	local strip = field and field.strips[index]
	if strip then
		strip.part, strip.fromStart, strip.skipped = part, fromStart == 1, skipped == 1
		Draw(field, strip)
		local row = field.rows[index]
		row.part, row.fromStart, row.skipped = strip.part, strip.fromStart, strip.skipped
		if crops then crops:Worked(oid, index, unitID) end
	end
end

local function FieldGrowth(_, oid, growth)
	local field = fields[oid]
	if field then
		field.growth = growth
		for _, strip in ipairs(field.strips) do Draw(field, strip) end
		if crops then crops:Growth(oid, growth) end
	end
end

local function FieldGone(_, oid)
	Remove(oid)
end

-- The engine may bring back the decals that were there when it saved a game, and they are nobody's now
local OURS = { [TEXTURE] = true, [STUBBLE_TEXTURE] = true, [SCRUB_TEXTURE] = true, [GATEWAY_TEXTURE] = true, [PATCH_TEXTURE] = true }
local function FieldsAfresh()
	local oids = {}
	for oid in pairs(fields) do oids[#oids + 1] = oid end
	for _, oid in ipairs(oids) do Remove(oid) end
	local known = {}
	for _, id in ipairs(spare) do known[id] = true end
	for _, id in ipairs(Spring.GetAllGroundDecals and Spring.GetAllGroundDecals() or {}) do
		if not known[id] and OURS[Spring.GetGroundDecalTexture(id, true) or ""] then Destroy({ id }) end
	end
end

function gadget:Initialize()
	crops = Crops.New()
	gadgetHandler:AddSyncAction("FieldsAfresh", FieldsAfresh)
	gadgetHandler:AddSyncAction("FieldFurrows", FieldFurrows)
	gadgetHandler:AddSyncAction("FieldWorked", FieldWorked)
	gadgetHandler:AddSyncAction("FieldGrowth", FieldGrowth)
	gadgetHandler:AddSyncAction("FieldGone", FieldGone)
end

function gadget:DrawWorldPreUnit()
	if crops then crops:Draw() end
end

function gadget:Shutdown()
	local oids = {}
	for oid in pairs(fields) do oids[#oids + 1] = oid end
	for _, oid in ipairs(oids) do Remove(oid) end
	if crops then crops:Delete() end
	for _, id in ipairs(spare) do Spring.DestroyGroundDecal(id) end
	for _, name in ipairs({ "FieldsAfresh", "FieldFurrows", "FieldWorked", "FieldGrowth", "FieldGone" }) do
		gadgetHandler:RemoveSyncAction(name)
	end
end
