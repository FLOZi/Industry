function gadget:GetInfo()
	return {
		name = "Roads: ground texture",
		desc = "Draws the player's footpaths and roads on the ground (placeholder art: the scrub texture of the fields), from the same curve that is painted",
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
-- past the last point; the drawn one is extended by half a width there: Geom.Extend.)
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
-- THE ART IS A PLACEHOLDER, and swappable: ART below is the one table (per tier: layers, each a picture, an inset from the edge of
-- the band, a tint and how solid). The pictures are UnitTextures/scrub.png, the fields' band of scrubby dirt (no new art file). It is
-- listed in graphics.decals of GameData/Resources.lua a second time, as the seventh, so that the fields' own clean-up of their
-- decals (FieldsAfresh, which destroys any stray decal of textures 1 to 4) does not take these: HYPOTHESIS that the engine accepts
-- one file twice; if not, it falls back to the fields' texture with a line in the log.
--
-- Keeps GG.RoadView = { roads = { [id] = { tier, ctrl, samples } } } for gui_roads.lua, to point at a road to remove it.
--------------------------------------------------------------------------------

local Tiers = VFS.Include("LuaRules/Includes/roadtiers.lua", nil, VFS.ZIP)
local Geom = VFS.Include("LuaRules/Includes/roadgeom.lua", nil, VFS.ZIP)

local TEXTURE = "maindecal_7"          -- unittextures/scrub.png, the seventh of graphics.decals
local FALLBACK = "maindecal_2"         -- the fields' own copy of it
local WRAP = 64                        -- elmos of road to one length of the picture (as the fields' scrub band)
local HEIGHT_SPARE = 12
local MIN_PIECE = 0.5                  -- elmos: a piece shorter than this is not seen

-- Red, green and blue multiply the texture (0.5 leaves it as it is, 1 doubles it); the last is how solid it is over the grass.
-- inset: elmos in from the edge of the band (a number, or "verge": the tier's verge, 0 for a tier without one).
local TRODDEN = { 0.66, 0.61, 0.53, 1.00 }
local WORN    = { 0.56, 0.58, 0.45, 0.90 } -- the verge: greener, worn
local PACKED  = { 0.72, 0.67, 0.58, 1.00 } -- a road's core
local ART = {
	footpath = { { inset = 0, tint = TRODDEN } },
	road = { { inset = 0, tint = WORN }, { inset = "verge", tint = PACKED } },
	default = { { inset = 0, tint = TRODDEN } },
}

local roads = {}      -- roads[id] = { tier =, decals = {} }

-- GG.RoadView, shared with gui_roads.lua (nothing breaks if there is no GG here: the tool then cannot point at a road)
local function View(view)
	if type(GG) == "table" then GG.RoadView = view end
end
local function Mirror() return type(GG) == "table" and GG.RoadView or nil end
local texture = TEXTURE
local asked = false

-- Decals that are done with are hidden and used again, not destroyed: Recoil can go on showing one after DestroyGroundDecal
-- (its issue 1349: see gfx_fields.lua). They are drawn in order of ID; the lowest goes first.
local spare = {}
local sorted = true

local function NewDecal()
	if not sorted then
		table.sort(spare, function(a, b) return a > b end)
		sorted = true
	end
	local id = table.remove(spare) or Spring.CreateGroundDecal()
	if not id then return nil end -- ground decals are turned off
	if not Spring.SetGroundDecalTexture(id, texture, true) then
		if texture == TEXTURE then -- the seventh is not in the atlas: the fields' copy of the same picture
			texture = FALLBACK
			Spring.Echo("[industry] road: " .. TEXTURE .. " is not in the decal atlas (graphics.decals of GameData/Resources.lua): drawing with " .. FALLBACK)
			if Spring.SetGroundDecalTexture(id, texture, true) then
				Spring.SetGroundDecalNormal(id, 0, 1, 0)
				return id
			end
		end
		Spring.DestroyGroundDecal(id)
		return nil
	end
	Spring.SetGroundDecalNormal(id, 0, 1, 0) -- straight down, so that neighbours meet on any ground
	return id
end

local function Destroy(ids)
	for _, id in ipairs(ids or {}) do
		Spring.SetGroundDecalAlpha(id, 0, 0)
		spare[#spare + 1] = id
		sorted = false
	end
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

local function Place(id, piece, colour)
	local c = piece.corners
	Spring.SetGroundDecalQuadPosAndHeight(id, c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8], Reach(c) + HEIGHT_SPARE)
	Spring.SetGroundDecalTextureParams(id, WRAP, piece.offset) -- the picture carries on from one piece to the next
	Spring.SetGroundDecalTint(id, colour[1], colour[2], colour[3], 0.5)
	Spring.SetGroundDecalAlpha(id, colour[4], 0)
end

local function Remove(id)
	local road = roads[id]
	if not road then return end
	Destroy(road.decals)
	roads[id] = nil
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
	local road = { tier = tierName, decals = {} }
	local caps = Geom.Extend(samples, tier.width / 2) -- (what the painter's rounded ends reach)
	for _, layer in ipairs(ART[tierName] or ART.default) do
		local inset = layer.inset == "verge" and (tier.verge or 0) or layer.inset
		for _, piece in ipairs(Geom.Ribbon(caps, tier.width / 2 - inset)) do
			if piece.length >= MIN_PIECE then
				local decal = NewDecal()
				if not decal then
					Destroy(road.decals)
					Spring.Echo("[industry] road: can't draw #" .. id .. ": ground decals are off, or scrub.png is not in the decal atlas")
					roads[id] = nil
					return
				end
				Place(decal, piece, layer.tint)
				road.decals[#road.decals + 1] = decal
			end
		end
	end
	roads[id] = road
end

local function RoadGone(_, id)
	Remove(id)
end

-- The engine may bring back the decals that were there when it saved a game, and they are nobody's now (not with the fields' texture,
-- if that is the one in use: those are the fields' to clear)
local function RoadsAfresh()
	local ids = {}
	for id in pairs(roads) do ids[#ids + 1] = id end
	for _, id in ipairs(ids) do Remove(id) end
	if texture == TEXTURE then
		local known = {}
		for _, id in ipairs(spare) do known[id] = true end
		for _, id in ipairs(Spring.GetAllGroundDecals and Spring.GetAllGroundDecals() or {}) do
			if not known[id] and (Spring.GetGroundDecalTexture(id, true) or "") == TEXTURE then Destroy({ id }) end
		end
	end
end

function gadget:Update()
	if not asked then -- (what is sent as the game starts can come before there is anyone to hear it, and an engine load starts this half again)
		asked = true
		Spring.SendLuaRulesMsg("roadsplease")
	end
end

function gadget:Initialize()
	View({ roads = {} })
	gadgetHandler:AddSyncAction("RoadsAfresh", RoadsAfresh)
	gadgetHandler:AddSyncAction("RoadDraw", RoadDraw)
	gadgetHandler:AddSyncAction("RoadGone", RoadGone)
end

function gadget:Shutdown()
	local ids = {}
	for id in pairs(roads) do ids[#ids + 1] = id end
	for _, id in ipairs(ids) do Remove(id) end
	for _, id in ipairs(spare) do Spring.DestroyGroundDecal(id) end
	spare = {}
	View(nil)
	for _, name in ipairs({ "RoadsAfresh", "RoadDraw", "RoadGone" }) do
		gadgetHandler:RemoveSyncAction(name)
	end
end
