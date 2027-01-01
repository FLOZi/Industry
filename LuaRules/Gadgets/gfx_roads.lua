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
-- past the last point; so has the drawn one: a picture of its own, half a width long, round, one at each end.)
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
-- What lies on what, where roads meet: every road's bed of earth, then the footpaths, then every road's stone; so no verge crosses
-- another road's stone, and a path opens onto the road. Within each, the round ends first, under everything, and the road that was
-- there first on top, so that it runs on unbroken past one that joins it. Decals are drawn in order of ID, so when a road comes or
-- goes all of them are dealt out again, lowest first (Layout), and only those that have changed are touched.
--
-- Keeps GG.RoadView = { roads = { [id] = { tier, ctrl, samples } } } for gui_roads.lua, to point at a road to remove it.
--------------------------------------------------------------------------------

local Tiers = VFS.Include("LuaRules/Includes/roadtiers.lua", nil, VFS.ZIP)
local Geom = VFS.Include("LuaRules/Includes/roadgeom.lua", nil, VFS.ZIP)

local LONG = 128                       -- elmos of road to one length of a picture (LONG in Tools/art/roads/build.py)
local HEIGHT_SPARE = 12
local MIN_PIECE = 0.5                  -- elmos: a piece shorter than this is not seen

-- band: the picture that repeats along the road; cap: its round end. Places in graphics.decals of GameData/Resources.lua
local PICTURES = {
	footpath = { band = "maindecal_7",  cap = "maindecal_11" },
	verge    = { band = "maindecal_9",  cap = "maindecal_12" },
	stone    = { band = "maindecal_10", cap = "maindecal_13" },
}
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
for _, picture in pairs(PICTURES) do OURS[picture.band], OURS[picture.cap] = true, true end

local FALLBACK = "maindecal_2"         -- the fields' scrub, for a picture that is not in the atlas: as the roads were before they had any
local FALLBACK_WRAP = 64
local FALLBACK_TINT = { 0.66, 0.61, 0.53, 1.00 }

local roads = {}      -- roads[id] = { tier =, pieces = { { corners =, offset =, reach =, layer =, cap =, road = id }, ... } }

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
	local texture = piece.cap and picture.cap or picture.band
	local wrap = piece.cap and 0 or LONG -- (0: the whole picture, once)
	if missing[texture] or not Spring.SetGroundDecalTexture(decal, texture, true) then
		if not missing[texture] then
			missing[texture] = true
			Spring.Echo("[industry] road: " .. texture .. " is not in the decal atlas (graphics.decals of GameData/Resources.lua): drawing with " .. FALLBACK)
		end
		Spring.SetGroundDecalTexture(decal, FALLBACK, true)
		wrap, tint = FALLBACK_WRAP, FALLBACK_TINT
	end
	Spring.SetGroundDecalNormal(decal, 0, 1, 0) -- straight down, so that neighbours meet on any ground
	Spring.SetGroundDecalQuadPosAndHeight(decal, c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8], piece.reach + HEIGHT_SPARE)
	Spring.SetGroundDecalTextureParams(decal, wrap, piece.offset) -- the picture carries on from one piece to the next
	Spring.SetGroundDecalTint(decal, tint[1], tint[2], tint[3], 0.5)
	Spring.SetGroundDecalAlpha(decal, tint[4], 0)
	shown[decal] = piece
end

-- Deals the decals out to the pieces of all the roads, in the order that they are to lie on one another
local function Layout()
	local pieces = {}
	for _, road in pairs(roads) do
		for _, piece in ipairs(road.pieces) do pieces[#pieces + 1] = piece end
	end
	table.sort(pieces, function(a, b)
		if a.layer.order ~= b.layer.order then return a.layer.order < b.layer.order end
		if a.cap ~= b.cap then return a.cap end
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

-- The two ends: a square as wide as the band and half as long, from the last point outward
local function Caps(samples, half)
	local caps = {}
	for _, e in ipairs({ { 1, 2 }, { #samples, #samples - 1 } }) do
		local p, q = samples[e[1]], samples[e[2]]
		local dx, dz = p[1] - q[1], p[2] - q[2]
		local length = math.sqrt(dx * dx + dz * dz)
		if length > 0 then
			dx, dz = dx / length * half, dz / length * half
			local lx, lz, rx, rz = p[1] - dz, p[2] + dx, p[1] + dz, p[2] - dx
			caps[#caps + 1] = { corners = { lx, lz, lx + dx, lz + dz, rx + dx, rz + dz, rx, rz }, offset = 0, length = half }
		end
	end
	return caps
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
	local road = { tier = tierName, pieces = {} }
	local function Add(piece, layer, cap)
		piece.layer, piece.cap, piece.road, piece.number, piece.reach = layer, cap, id, #road.pieces + 1, Reach(piece.corners)
		road.pieces[piece.number] = piece
	end
	for _, layer in ipairs(ART[tierName] or ART.default) do
		local half = tier.width / 2 - (layer.inset == "verge" and (tier.verge or 0) or layer.inset)
		for _, piece in ipairs(Geom.Ribbon(samples, half)) do
			if piece.length >= MIN_PIECE then Add(piece, layer, false) end
		end
		for _, cap in ipairs(Caps(samples, half)) do Add(cap, layer, true) end
	end
	roads[id] = road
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
