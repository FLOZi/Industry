function gadget:GetInfo()
	return {
		name = "Roads: ground texture",
		desc = "Draws the player's footpaths and roads on the ground (trodden earth, and broken stone on a bed of bare earth), from the same curve that is painted",
		author = "Industry",
		date = "31 December 2026",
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
-- A road is a chain of short Lua ground decals, each a piece of the ribbon round the curve (roadgeom.lua Ribbon: pieces of at most
-- 32 elmos, turned by at most 10 degrees, neighbours sharing their corners, so a bend is smooth). The curve is made here from
-- the control points with the SAME Sample that cmd_roads.lua gives the painter, and the band is as wide as the tier says
-- (roadtiers.lua): what is painted into the typemap is what is drawn. (The painter's band has a rounded end reaching half a width
-- past the last point; the drawn one goes as far or a little further, but peters out: see below.)
--
-- Told what to draw by cmd_roads.lua (stub-tested only):
--   RoadDraw     id, tier, text     a road ("x z x z ..." are its control points): replaces whatever was drawn for that id
--   RoadGone     id
--   RoadsAfresh  forget them all: they are about to be sent again (a game was loaded)
-- and it asks for all of them ("roadsplease") at the first frame, because the engine's own load restarts this half
-- without the synced half sending anything: ground decals made here are LOST then (Phase 5's survey, item 6), so they are
-- drawn again from what the synced side holds. game_saveload.lua's Resend calls GG.Roads.Afresh() for the same reason after
-- ind_load, and cmd_roads.lua notices roads that came or went without a message.
--
-- The art is the one table ART below: for each tier its layers, each a picture (PICTURES), an inset from the edge of the band, and
-- where in the order it is drawn. The pictures are made by Tools/art/roads/build.py, and are found by their place in graphics.decals
-- of GameData/Resources.lua. If one is not in the decal atlas, the fields' scrub is drawn instead, with a line in the log.
--
-- The ends. One in the open peters out (FLOZi: no round ends): the last of it is a picture of its own (`fade`), which starts some way
-- before the last point and goes some way past it, thinning to patches and then to nothing. One that is on another road, or that meets
-- the end of one, does not, or there would be a gap: it is whole up to the last point, with a round end (`cap`) to fill the corner.
-- So how a road ends depends on the others, and is looked at again whenever one comes or goes.
--
-- What lies on what, where roads meet: every road's bed of earth, then the footpaths, then every road's stone; so no verge crosses
-- another road's stone, and a path opens onto the road. Within each, the round ends first, under everything, and the road that was
-- there first on top, so that it runs on unbroken past one that joins it. Decals are drawn in order of ID, so when a road comes or
-- goes all of them are dealt out again, lowest first (Layout), and only those that have changed are touched.
--
-- Keeps GG.RoadView = { roads = { [id] = { tier, ctrl, samples } } } for gui_roads.lua, to point at a road to remove it.
--------------------------------------------------------------------------------

local Tiers = VFS.Include("LuaRules/Includes/roadtiers.lua", nil, VFS.ZIP)
local Geom = VFS.Include("LuaRules/Includes/roadgeom.lua", nil, VFS.ZIP)

-- A picture repeats every LONG elmos of road, and has SPARE more of itself at each end that is never drawn. So no piece may go over the
-- repeat (Ribbon breaks there): where the engine's shader wraps round within a piece it reads a far too small copy of the whole atlas
-- for the pixels at the join, which is a tear across the road; and at the very edge of a picture what is next to it in the atlas comes in.
-- (LONG and SPARE are as in Tools/art/roads/build.py.)
local LONG, SPARE = 128, 4
local HEIGHT_SPARE = 12
local MIN_PIECE = 0.02                 -- elmos: a piece shorter than this is not seen

-- band: the picture that repeats along the road; cap: a round end; fade: where it peters out, from `back` elmos before the last point to
-- `reach` past it (PETER in Tools/art/roads/build.py). The pictures are places in graphics.decals of GameData/Resources.lua
local PICTURES = {
	footpath = { band = "maindecal_7",  cap = "maindecal_11", fade = "maindecal_14", back = 36, reach = 24 },
	verge    = { band = "maindecal_9",  cap = "maindecal_12", fade = "maindecal_15", back = 30, reach = 54 },
	stone    = { band = "maindecal_10", cap = "maindecal_13", fade = "maindecal_16", back = 40, reach = 24 },
}
local LEAD = 7                         -- elmos that the band goes on under the start of the fade, which comes in over it
local MEET = 8                         -- elmos: two ends of one road that are as near as this meet
-- Red, green and blue multiply the picture (0.5 leaves it as it is, 1 doubles it); the last is how solid it is over the grass.
local AS_IT_IS = { 0.50, 0.50, 0.50, 1.00 }
-- inset: elmos in from the edge of the band (a number, or "verge": the tier's verge, 0 for a tier without one).
-- order: a layer is drawn over those of lower order, whichever road they are of
local ART = {
	footpath = { { picture = "footpath", inset = 0, order = 2, tint = AS_IT_IS } },
	road = { { picture = "verge", inset = 0, order = 1, tint = AS_IT_IS }, { picture = "stone", inset = "verge", order = 3, tint = AS_IT_IS } },
	default = { { picture = "footpath", inset = 0, order = 2, tint = AS_IT_IS } },
}
local OURS = {}
for _, picture in pairs(PICTURES) do OURS[picture.band], OURS[picture.cap], OURS[picture.fade] = true, true, true end

local FALLBACK = "maindecal_2"         -- the fields' scrub, for a picture that is not in the atlas: as the roads were before they had any
local FALLBACK_WRAP = 392               -- (LONG and twice SPARE in gfx_fields.lua)
local FALLBACK_TINT = { 0.66, 0.61, 0.53, 1.00 }

local roads = {}      -- roads[id] = { tier =, samples =, box =, ends = "which are joined", pieces = { { corners =, offset =, long =, reach =, layer =, kind =, road = id }, ... } }

-- GG.RoadView, shared with gui_roads.lua (nothing breaks if there is no GG here: the tool then cannot point at a road)
local function View(view)
	if type(GG) == "table" then GG.RoadView = view end
end
local function Mirror() return type(GG) == "table" and GG.RoadView or nil end
local asked = false
local changed = false -- Layout is to be done

-- Decals that are done with are hidden and used again, not destroyed: Recoil can go on showing one after DestroyGroundDecal
-- (its issue 1349: see gfx_fields.lua). They are drawn in order of ID.
local pool = {}       -- every decal we have, the lowest ID first
local shown = {}      -- shown[decal] = the piece it shows
local missing = {}    -- missing[texture] = true: not in the atlas, and the log has been told

local function Hide(decal)
	Spring.SetGroundDecalAlpha(decal, 0, 0)
	shown[decal] = nil
end

-- A decal is a box, centred on the ground at its middle; it has to reach the highest and lowest ground under it, and no further
local function Reach(c)
	local cx, cz = (c[1] + c[3] + c[5] + c[7]) / 4, (c[2] + c[4] + c[6] + c[8]) / 4
	local middle = Spring.GetGroundHeight(cx, cz)
	local reach = 0
	for i = 0, 2 do
		for j = 0, 4 do
			local s, t = i / 2, j / 4
			local lx, lz = c[1] + (c[3] - c[1]) * s, c[2] + (c[4] - c[2]) * s
			local rx, rz = c[7] + (c[5] - c[7]) * s, c[8] + (c[6] - c[8]) * s
			reach = math.max(reach, math.abs(Spring.GetGroundHeight(lx + (rx - lx) * t, lz + (rz - lz) * t) - middle))
		end
	end
	return reach
end

local function Place(decal, piece)
	local c, picture, tint = piece.corners, PICTURES[piece.layer.picture], piece.layer.tint
	local texture = picture[piece.kind]
	local wrap = piece.long + 2 * SPARE -- (how much road the whole picture would cover)
	local offset = SPARE + piece.offset - piece.long * math.floor((piece.offset + 0.01) / piece.long)
	if missing[texture] or not Spring.SetGroundDecalTexture(decal, texture, true) then
		if not missing[texture] then
			missing[texture] = true
			Spring.Echo("[industry] road: " .. texture .. " is not in the decal atlas (graphics.decals of GameData/Resources.lua): drawing with " .. FALLBACK)
		end
		Spring.SetGroundDecalTexture(decal, FALLBACK, true)
		wrap, offset, tint = FALLBACK_WRAP, piece.offset, FALLBACK_TINT
	end
	Spring.SetGroundDecalNormal(decal, 0, 1, 0) -- straight down, so that neighbours meet on any ground
	Spring.SetGroundDecalQuadPosAndHeight(decal, c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8], piece.reach + HEIGHT_SPARE)
	Spring.SetGroundDecalTextureParams(decal, wrap, offset) -- the picture carries on from one piece to the next
	Spring.SetGroundDecalTint(decal, tint[1], tint[2], tint[3], 0.5)
	Spring.SetGroundDecalAlpha(decal, tint[4], 0)
	shown[decal] = piece
end

-- The round end at samples[i], where the one before it is samples[j]: as wide as the band and half as long, from there outward
local function Cap(samples, i, j, half)
	local p, q = samples[i], samples[j]
	local dx, dz = p[1] - q[1], p[2] - q[2]
	local length = math.sqrt(dx * dx + dz * dz)
	if length == 0 then return nil end
	dx, dz = dx / length * half, dz / length * half
	local lx, lz, rx, rz = p[1] - dz, p[2] + dx, p[1] + dz, p[2] - dx
	return { corners = { lx, lz, lx + dx, lz + dz, rx + dx, rz + dz, rx, rz }, offset = 0, length = half }
end

-- The line from `from` to `to` elmos along it; backwards, if asked
local function Cut(line, from, to, backwards)
	local out, gone = {}, 0
	local function Add(p) if backwards then table.insert(out, 1, p) else out[#out + 1] = p end end
	for i = 2, #line do
		local a, b = line[i - 1], line[i]
		local length = math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
		if length > 0 and gone + length > from and gone < to then
			local s, t = math.max((from - gone) / length, 0), math.min((to - gone) / length, 1)
			if #out == 0 then Add({ a[1] + (b[1] - a[1]) * s, a[2] + (b[2] - a[2]) * s }) end
			Add({ a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t })
		end
		gone = gone + length
	end
	return out
end

-- Is the end of a road, samples[i], on another that is as wide or wider (or at its own other end)?
local function Joined(id, road, i)
	local p, other = road.samples[i], road.samples[#road.samples + 1 - i]
	if (p[1] - other[1]) ^ 2 + (p[2] - other[2]) ^ 2 <= MEET * MEET then return true end
	local width = Tiers.BY_NAME[road.tier].width
	for otherID, r in pairs(roads) do
		local half = Tiers.BY_NAME[r.tier].width / 2
		local box = r.box
		if otherID ~= id and half * 2 >= width and p[1] >= box[1] - half and p[1] <= box[3] + half and p[2] >= box[2] - half and p[2] <= box[4] + half then
			for _, q in ipairs(r.samples) do
				if (p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2 <= half * half then return true end
			end
		end
	end
	return false
end

-- The pieces of a road, given which of its ends are joined to another
local function Pieces(id, road, joinedFirst, joinedLast)
	local pieces, samples, tier = {}, road.samples, Tiers.BY_NAME[road.tier]
	local n = #samples
	for _, layer in ipairs(ART[road.tier] or ART.default) do
		local picture = PICTURES[layer.picture]
		local half = tier.width / 2 - (layer.inset == "verge" and (tier.verge or 0) or layer.inset)
		local function Add(piece, kind, long)
			if not piece or piece.length < MIN_PIECE then return end
			piece.layer, piece.kind, piece.long, piece.road, piece.number, piece.reach = layer, kind, long, id, #pieces + 1, Reach(piece.corners)
			pieces[piece.number] = piece
		end
		-- the line, on past the ends that are in the open
		local line = Geom.Extend(samples, picture.reach)
		if joinedLast then line[#line] = nil end
		if joinedFirst then table.remove(line, 1) end
		local length = Geom.Length(line)
		local long = picture.back + picture.reach
		local fade = math.min(long, length / 2) -- (on a very short road only the last of it)
		for _, piece in ipairs(Geom.Ribbon(Cut(line, joinedFirst and 0 or fade - LEAD, joinedLast and length or length - fade + LEAD), half, LONG)) do
			Add(piece, "band", LONG)
		end
		for e, joined in ipairs({ joinedFirst, joinedLast }) do
			if joined then
				Add(Cap(samples, e == 1 and 1 or n, e == 1 and 2 or n - 1, half), "cap", half)
			else
				for _, piece in ipairs(Geom.Ribbon(e == 1 and Cut(line, 0, fade, true) or Cut(line, length - fade, length), half)) do
					piece.offset = piece.offset + long - fade
					Add(piece, "fade", long)
				end
			end
		end
	end
	return pieces
end

local RANK = { cap = 1, band = 2, fade = 3 }

-- Deals the decals out to the pieces of all the roads, in the order that they are to lie on one another
local function Layout()
	local pieces = {}
	for id, road in pairs(roads) do
		local first, last = Joined(id, road, 1), Joined(id, road, #road.samples)
		local ends = tostring(first) .. tostring(last)
		if road.ends ~= ends then
			road.ends, road.pieces = ends, Pieces(id, road, first, last)
		end
		for _, piece in ipairs(road.pieces) do pieces[#pieces + 1] = piece end
	end
	table.sort(pieces, function(a, b)
		if a.layer.order ~= b.layer.order then return a.layer.order < b.layer.order end
		if a.kind ~= b.kind then return RANK[a.kind] < RANK[b.kind] end
		if a.road ~= b.road then return a.road > b.road end
		return a.number < b.number
	end)
	while #pool < #pieces do
		local decal = Spring.CreateGroundDecal()
		if not decal then
			Spring.Echo("[industry] road: can't draw #" .. pieces[#pool + 1].road .. ": ground decals are off")
			break
		end
		pool[#pool + 1] = decal
	end
	table.sort(pool)
	for i, decal in ipairs(pool) do
		local piece = pieces[i]
		if not piece then
			if shown[decal] then Hide(decal) end
		elseif shown[decal] ~= piece then
			Place(decal, piece)
		end
	end
end

local function Remove(id)
	if roads[id] then
		roads[id] = nil
		changed = true
	end
	if Mirror() then Mirror().roads[id] = nil end
end

local function Numbers(text)
	local n = {}
	for number in (text or ""):gmatch("%S+") do n[#n + 1] = tonumber(number) end
	return n
end

local function RoadDraw(_, id, tierName, text)
	Remove(id)
	local tier = Tiers.BY_NAME[tierName]
	local n = Numbers(text)
	local ctrl = {}
	for i = 1, #n - 1, 2 do ctrl[#ctrl + 1] = { n[i], n[i + 1] } end
	local samples = tier and Geom.Sample(ctrl, Tiers.LIMITS.sampleStep)
	if not samples then return end
	if Mirror() then Mirror().roads[id] = { tier = tierName, ctrl = ctrl, samples = samples } end
	local box = { math.huge, math.huge, -math.huge, -math.huge }
	for _, p in ipairs(samples) do
		box[1], box[2], box[3], box[4] = math.min(box[1], p[1]), math.min(box[2], p[2]), math.max(box[3], p[1]), math.max(box[4], p[2])
	end
	roads[id] = { tier = tierName, samples = samples, box = box } -- (its pieces are made in Layout)
	changed = true
end

local function RoadGone(_, id)
	Remove(id)
end

-- The engine may bring back the decals that were there when it saved a game, and they are nobody's now
local function RoadsAfresh()
	local ids, known = {}, {}
	for id in pairs(roads) do ids[#ids + 1] = id end
	for _, id in ipairs(ids) do Remove(id) end
	for _, decal in ipairs(pool) do
		known[decal] = true
		Hide(decal)
	end
	for _, decal in ipairs(Spring.GetAllGroundDecals and Spring.GetAllGroundDecals() or {}) do
		if not known[decal] and OURS[Spring.GetGroundDecalTexture(decal, true) or ""] then
			Hide(decal)
			pool[#pool + 1] = decal
		end
	end
end

function gadget:Update()
	if not asked then -- (what is sent as the game starts can come before there is anyone to hear it, and an engine load starts this half again)
		asked = true
		Spring.SendLuaRulesMsg("roadsplease")
	end
	if changed then -- (once for all that came together, as they do after a load)
		changed = false
		Layout()
	end
end

function gadget:Initialize()
	View({ roads = {} })
	gadgetHandler:AddSyncAction("RoadsAfresh", RoadsAfresh)
	gadgetHandler:AddSyncAction("RoadDraw", RoadDraw)
	gadgetHandler:AddSyncAction("RoadGone", RoadGone)
end

function gadget:Shutdown()
	for _, decal in ipairs(pool) do
		Hide(decal)
		Spring.DestroyGroundDecal(decal)
	end
	pool, roads = {}, {}
	View(nil)
	for _, name in ipairs({ "RoadsAfresh", "RoadDraw", "RoadGone" }) do
		gadgetHandler:RemoveSyncAction(name)
	end
end
