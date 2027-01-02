function gadget:GetInfo()
	return {
		name = "Road tool (synced half)",
		desc = "The player's footpaths and roads: laid and removed instantly, no builders, no goods. Adds Lay, RemoveId, RemoveAt, List, Test and Afresh to GG.Roads",
		author = "Industry",
		date = "31 December 2026",
		license = "GNU GPL v2",
		layer = 10, -- after world_roads.lua (5), whose GG.Roads and painter this uses
		enabled = true
	}
end

if not gadgetHandler:IsSyncedCode() then
	return
end
--SYNCED

--------------------------------------------------------------------------------
-- THE PLAYER ROAD TOOL, synced half (stub-tested only: nothing here counts as seen in the engine).
--
-- The tool (gui_roads.lua, unsynced) collects control points and sends them as a LuaRules message. EVERYTHING is checked again
-- here: the client is never trusted. Messages (prefix "indroad "):
--   indroad lay <tier> x z x z ...            lay a road (instant: no builders, no goods)
--   indroad check <token> <tier> x z x z ...  the preview: would it be allowed? answered with RoadCheck (to unsynced)
--   indroad remove x z                        take away the road whose band is nearest to the point
--   indroad list                              print them (console)
--   indroad tool footpath|road|remove|off     turns the tool on or off for that player: the unsynced half is told (RoadToolSet). For
--                                             a menu button, which is in a widget and cannot reach an unsynced gadget itself
--   roadsplease                               an unsynced half that has just started (an engine load restarts it) asks for the lot
--
-- What a road IS (the design rule of FLOZi, 31 Dec 2026: the painted band equals the visible road):
--   * a tier (LuaRules/Includes/roadtiers.lua: footpath 32 wide, grade 200, no verge; road 96 wide, 4 squares of 201 and a verge
--     of one square of 202 each side) and CONTROL POINTS, whole elmos. The curve through them (roadgeom.lua, a centripetal
--     Catmull-Rom spline sampled every 8 elmos or less) is the polyline given to the painter (roadpaint.lua AddRoad), and the
--     unsynced half draws the SAME samples (it runs the same Sample on the same points).
--   * the painter keeps it as one of its roads, with a NOTE "tier;x,z;x,z;..." (AddRoad's extra.meta). The painter saves
--     the note instead of a polyline and, on a load, calls the resolver set below to make the road again, with the same id.
--     So the saved text holds the tier and the control points only; the width, grade and verge are read from the tier table
--     when it is loaded.
--
-- Refusals (the preview goes red, the lay is refused with a reason in the console and the log): fewer than 2 or more than
-- LIMITS.maxPoints points, points nearer than LIMITS.minSpacing, longer than LIMITS.maxLength, a bend tighter than the tier's
-- minRadius (the drawn band would fold), off the map, and any 16-elmo square of the band that
--   * is under a building or a building site (the footprint of anything that cannot move),
--   * is a field, a hole dug in a clay pit or a square reserved for a part: a claim other than those of CROSSABLE bars a normal
--     building there (GG.BuildingMask.BarredExcept(x, z, CROSSABLE): the mask knows who claimed). Not a reason: another road's
--     claim (roads may cross and merge), and those of a coppice's marked-out area ("coppice <oid>") and of a clay pit's or a
--     quarry's zone ("claypit <oid>"): roads may go through those (FLOZi, 1 Jan 2027). Folk walk through them, and what they
--     do with a road is theirs to see to: no tree is planted on a road square (production_woodland.lua), no hole is dug on one
--     (production_works_bricks.lua), and the holes that are dug claim their squares ("pitholes <oid>", "oldpits <oid>"),
--     so that a road is refused through those,
--   * is steeper than 25 degrees (folk's maxSlope 17 in GameData/MoveDefs.lua, which the engine makes half as much again: 25.5; the engine's own normal at the middle of the square),
--     under water (ground below 0; folk's own limit is a depth of 5), or of a terrain type that neither tanks nor kbots can cross
--     (speed 0 on the map: painting a road over it would make it passable).
--     (Not Spring.TestMoveOrder: HYPOTHESIS that it also counts blocking features and units, which would refuse a road for a tree or
--     for folk standing on it.)
-- Trees are NOT a reason: blocking features inside the band are counted and reported.
--
-- WHAT A ROAD KEEPS OFF (1 Jan 2027, stub-tested only): each road claims every square of its band, core and verge, on the building mask
-- as "road <id>" with { bars = { "normal" } }: no ordinary building can be placed there (the engine's own preview and
-- Spring.TestBuildOrder say so). A part, a post, a gate or a marker has buildingMask 0 and is NOT kept off (see the roadmap). The claims
-- come from the roads the painter holds (SyncClaims): made when a road is laid, released when it is removed, made again after a game is
-- loaded (GG.Roads.Load is wrapped; Afresh and the second-by-second Sync do it too), and a claim for a road that is no longer held
-- is released. The engine keeps the masks across its own save, and the Lua heap keeps this table, so nothing is done for that load.
--
-- Where roads cross, the painter lets the faster core win (roadpaint.lua), so a footpath over a road never slows the road's
-- core, and taking one road away gives the squares back to what is left. Removing takes the WHOLE road (one lay command).
--------------------------------------------------------------------------------

local Tiers = VFS.Include("LuaRules/Includes/roadtiers.lua", nil, VFS.ZIP)
local Geom = VFS.Include("LuaRules/Includes/roadgeom.lua", nil, VFS.ZIP)
local RoadPaint = VFS.Include("LuaRules/Includes/roadpaint.lua", nil, VFS.ZIP) -- (our own copy of the module: for StripCells and DistToPath)

local LIMITS = Tiers.LIMITS
local PREFIX = "indroad "
local MAX_NORMAL_Y = math.cos(math.rad(17 * 1.5)) -- what folk climb: maxSlope 17 (GameData/MoveDefs.lua), which the engine makes half as much again, 25.5 degrees (as claypit.lua)
local FOOTPRINT_REACH = 192 -- elmos: the biggest building's half-diagonal, to find buildings that reach into the band from outside its box
local MAX_BAD_SHOWN = 60 -- squares named to the preview

local loadWas, loadWrapper -- GG.Roads.Load as world_roads.lua made it, and ours round it
local landSpeed = {} -- terrain type -> can folk cross it (speed of tanks or kbots above 0)

local function Log(text)
	Spring.Echo("[industry] road: " .. text)
end

local function Say(playerID, text)
	if playerID then Spring.SendMessageToPlayer(playerID, "[industry] road: " .. text) end
end

local function Round(v) return math.floor(v + 0.5) end

local function Paint() return GG.Roads and GG.Roads.Paint end

local ROAD_OWNER = "road " -- the owner of a road's claim is "road <id>"
-- Owners whose claims on the building mask do not stop a road, as the names their claims are made under begin (production_woodland.lua,
-- production_works_bricks.lua)
local CROSSABLE = { ROAD_OWNER, "coppice ", "claypit " }

-- The map squares (16 elmos, the building mask's) that a painter cell (ROAD_STEP elmos) covers: a list of { sx, sz }
local function CellSquares(ix, iz, step, size)
	local list = {}
	for sx = math.floor(ix * step / size), math.floor(((ix + 1) * step - 1) / size) do
		for sz = math.floor(iz * step / size), math.floor(((iz + 1) * step - 1) / size) do
			list[#list + 1] = { sx, sz }
		end
	end
	return list
end

-- Can folk cross this kind of ground? (the map's own speeds for the land move classes; the types of roads are never 0)
local function Crossable(type_)
	if type_ == nil then return true end
	local known = landSpeed[type_]
	if known == nil then
		local r = { Spring.GetTerrainTypeData(type_) } -- name, hardness, tank, kbot, hover, ship, receiveTracks
		known = not (type(r[3]) == "number" and type(r[4]) == "number" and r[3] <= 0 and r[4] <= 0)
		landSpeed[type_] = known
	end
	return known
end

-- The painter's cell: ours is a separate copy of the module, which has not detected it
local function Step()
	local P = Paint()
	local step = P and P.Step and P.Step() or RoadPaint.ROAD_STEP
	RoadPaint.ROAD_STEP = step
	return step
end

-- The note a road is kept under, and what it makes ---------------------------------------------------------------------

local function Meta(tier, ctrl)
	local parts = { tier }
	for _, p in ipairs(ctrl) do parts[#parts + 1] = string.format("%d,%d", p[1], p[2]) end
	return table.concat(parts, ";")
end

local function ParseMeta(meta)
	local tier, rest = meta:match("^(%l+);(.+)$")
	if not (tier and Tiers.BY_NAME[tier]) then return nil, "no such tier" end
	local ctrl = {}
	for x, z in rest:gmatch("(%-?%d+),(%-?%d+)") do ctrl[#ctrl + 1] = { tonumber(x), tonumber(z) } end
	if #ctrl < LIMITS.minPoints then return nil, "too few points" end
	return tier, ctrl
end

local parsed = {} -- meta -> { tier =, ctrl =, samples = } (a road never changes: its note is its key)
local function Parsed(meta)
	local p = parsed[meta]
	if p == nil then
		local tier, ctrl = ParseMeta(meta)
		if tier then
			local samples = Geom.Sample(ctrl, LIMITS.sampleStep)
			p = samples and { tier = tier, ctrl = ctrl, samples = samples } or false
		else
			p = false
		end
		parsed[meta] = p
	end
	return p or nil
end

-- What the painter calls to make a road with a note again (a load): points, width, type, shoulder
local function Resolve(meta)
	local p = Parsed(meta)
	if not p then return nil, "cannot make a road from " .. tostring(meta) end
	local width, type_, shoulder = Tiers.PaintArgs(p.tier)
	return p.samples, width, type_, shoulder
end

-- Checking -------------------------------------------------------------------------------------------------------------

-- The squares (typemap cells) of the band: { [key] = {ix, iz} }
local function BandCells(samples, width)
	local cells, keyOf = {}, function(ix, iz) return iz * 4096 + ix end
	for _, c in ipairs(RoadPaint.StripCells(samples, width)) do cells[keyOf(c[1], c[2])] = { c[1], c[2] } end
	return cells, keyOf
end

-- Everything that can be wrong with a band: returns ok, reason, info = { squares =, trees =, bad = "x z x z ..." }
local function CheckBand(samples, tier)
	local step = Step()
	local cells, keyOf = BandCells(samples, tier.width)
	local info = { squares = 0, trees = 0 }
	local mapX, mapZ = Game.mapSizeX, Game.mapSizeZ
	local flagged, bad = {}, {}
	local counts = { off = 0, building = 0, marked = 0, water = 0, steep = 0, walk = 0 }
	local names = {}
	local minx, maxx, minz, maxz = math.huge, -math.huge, math.huge, -math.huge
	local function Flag(key, kind, cell)
		if flagged[key] then return end
		flagged[key] = kind
		counts[kind] = counts[kind] + 1
		bad[#bad + 1] = cell
	end

	for key, c in pairs(cells) do
		info.squares = info.squares + 1
		local cx, cz = c[1] * step + step / 2, c[2] * step + step / 2
		minx, maxx, minz, maxz = math.min(minx, cx), math.max(maxx, cx), math.min(minz, cz), math.max(maxz, cz)
		if c[1] < 0 or c[2] < 0 or (c[1] + 1) * step > mapX or (c[2] + 1) * step > mapZ then Flag(key, "off", c) end
	end
	-- (the painter's cells start at 0 and are not made for ground below it: the band's own edge is what is measured)
	local half, edge = tier.width / 2, 0
	for _, p in ipairs(samples) do
		if p[1] - half < 0 or p[2] - half < 0 or p[1] + half > mapX or p[2] + half > mapZ then edge = edge + 1 end
	end
	if counts.off > 0 or edge > 0 then
		return false, string.format("it runs off the map (%d squares)", math.max(counts.off, 1)), info
	end

	-- buildings and sites: the footprint of anything that cannot move, by the squares it covers
	local reach = FOOTPRINT_REACH
	for _, unitID in ipairs(Spring.GetUnitsInRectangle(minx - reach, minz - reach, maxx + reach, maxz + reach) or {}) do
		local ud = UnitDefs[Spring.GetUnitDefID(unitID)]
		if ud and (ud.speed or 0) == 0 then
			local ux, _, uz = Spring.GetUnitPosition(unitID)
			local hx, hz = (ud.xsize or 0) * 4, (ud.zsize or 0) * 4 -- xsize is in 8-elmo squares
			if (Spring.GetUnitBuildFacing(unitID) or 0) % 2 == 1 then hx, hz = hz, hx end
			local named = false
			for ix = math.floor((ux - hx) / step), math.floor((ux + hx - 0.001) / step) do
				for iz = math.floor((uz - hz) / step), math.floor((uz + hz - 0.001) / step) do
					local key = keyOf(ix, iz)
					if cells[key] then
						Flag(key, "building", cells[key])
						if not named then named = true; names[ud.name] = true end
					end
				end
			end
		end
	end

	-- the building mask (fields, dug holes, squares kept for parts: not a coppice's or a clay pit's ground), and the ground itself
	local square = GG.BuildingMask and GG.BuildingMask.SQUARE or 16
	for key, c in pairs(cells) do
		if not flagged[key] then
			local cx, cz = c[1] * step + step / 2, c[2] * step + step / 2
			local kept = false -- barred by something that is not a road: roads may cross and merge
			if GG.BuildingMask and GG.BuildingMask.BarredExcept then
				for _, sq in ipairs(CellSquares(c[1], c[2], step, square)) do
					if GG.BuildingMask.BarredExcept(sq[1], sq[2], CROSSABLE) then kept = true; break end
				end
			end
			if kept then
				Flag(key, "marked", c)
			else
				local height = Spring.GetGroundHeight(cx, cz)
				local _, ny = Spring.GetGroundNormal(cx, cz)
				if height < 0 then
					Flag(key, "water", c)
				elseif ny and ny < MAX_NORMAL_Y then
					Flag(key, "steep", c)
				elseif not Crossable((Paint().ReadType(cx, cz))) then
					Flag(key, "walk", c)
				end
			end
		end
	end

	-- trees: counted, not refused (blocking features inside the band)
	for _, featureID in ipairs(Spring.GetFeaturesInRectangle(minx - half - step, minz - half - step, maxx + half + step, maxz + half + step) or {}) do
		local fd = FeatureDefs[Spring.GetFeatureDefID(featureID)]
		if Spring.GetFeatureBlocking(featureID) and not (fd and fd.customParams and fd.customParams.walls) then -- (a yard's fence is not a tree)
			local fx, _, fz = Spring.GetFeaturePosition(featureID)
			if RoadPaint.DistToPath(fx, fz, samples) <= half then info.trees = info.trees + 1 end
		end
	end

	local problems = {}
	if counts.building > 0 then
		local list = {}
		for name in pairs(names) do list[#list + 1] = name end
		table.sort(list)
		problems[#problems + 1] = string.format("%d square%s under a building or site (%s)", counts.building, counts.building == 1 and "" or "s", table.concat(list, ", "))
	end
	if counts.marked > 0 then problems[#problems + 1] = string.format("%d square%s of a field, a dug clay hole or ground kept for a building site", counts.marked, counts.marked == 1 and "" or "s") end
	if counts.steep > 0 then problems[#problems + 1] = string.format("%d square%s too steep for folk (over 25 degrees)", counts.steep, counts.steep == 1 and "" or "s") end
	if counts.water > 0 then problems[#problems + 1] = string.format("%d square%s of water", counts.water, counts.water == 1 and "" or "s") end
	if counts.walk > 0 then problems[#problems + 1] = string.format("%d square%s of ground folk cannot cross", counts.walk, counts.walk == 1 and "" or "s") end
	if #problems > 0 then
		table.sort(bad, function(a, b) return a[2] * 4096 + a[1] < b[2] * 4096 + b[1] end)
		local shown = {}
		for i = 1, math.min(#bad, MAX_BAD_SHOWN) do shown[i] = string.format("%d %d", bad[i][1] * step + step / 2, bad[i][2] * step + step / 2) end
		info.bad = table.concat(shown, " ")
		return false, table.concat(problems, "; "), info
	end
	return true, nil, info
end

-- The control points as whole elmos, checked: returns the plan { tier =, ctrl =, samples =, length = } or nil, reason
local function Plan(tierName, points)
	local tier = type(tierName) == "string" and Tiers.BY_NAME[tierName]
	if not tier then return nil, "there is no such kind of road: " .. tostring(tierName) end
	if type(points) ~= "table" or #points < LIMITS.minPoints then return nil, "a road needs at least " .. LIMITS.minPoints .. " points" end
	if #points > LIMITS.maxPoints then return nil, string.format("%d points: the most is %d (lay it as two roads)", #points, LIMITS.maxPoints) end
	local ctrl = {}
	for i, p in ipairs(points) do
		local x, z = tonumber(p[1]), tonumber(p[2])
		if not x or not z or x ~= x or z ~= z or x == math.huge or z == math.huge or x == -math.huge or z == -math.huge then return nil, "point " .. i .. " is not a place" end
		x, z = Round(x), Round(z)
		if x < 0 or z < 0 or x >= Game.mapSizeX or z >= Game.mapSizeZ then return nil, "point " .. i .. " is off the map" end
		ctrl[i] = { x, z }
		if i > 1 then
			local d = math.sqrt((x - ctrl[i - 1][1]) ^ 2 + (z - ctrl[i - 1][2]) ^ 2)
			if d < LIMITS.minSpacing then return nil, string.format("points %d and %d are only %.0f elmos apart (at least %d)", i - 1, i, d, LIMITS.minSpacing) end
		end
	end
	local samples, why = Geom.Sample(ctrl, LIMITS.sampleStep)
	if not samples then return nil, why end
	local length = Geom.Length(samples)
	if length > LIMITS.maxLength then return nil, string.format("%.0f elmos long: the most is %d (lay it as two roads)", length, LIMITS.maxLength) end
	local radius, where = Geom.MinRadius(samples)
	if radius < tier.minRadius then
		return nil, string.format("a bend of radius %.0f at (%.0f, %.0f) is too tight for a %s (at least %d)", radius, where[1], where[2], tier.name, tier.minRadius)
	end
	return { tier = tier, ctrl = ctrl, samples = samples, length = length }
end

-- Would it be allowed? ok, reason, info (squares, trees, bad squares, length)
local function Test(tierName, points)
	if not Paint() then return false, "roads are not available (world_roads.lua is not running)" end
	local plan, why = Plan(tierName, points)
	if not plan then return false, why end
	local ok, reason, info = CheckBand(plan.samples, plan.tier)
	info.length = plan.length
	return ok, reason, info
end

-- The unsynced half is told what to draw ---------------------------------------------------------------------------------

local ROAD_CLAIM = { bars = { "normal" } }

local sent = {} -- id -> the note of what the unsynced half was last told is there

local function ToolRoads() -- id -> note, of the roads with one (the painter's: a road laid by the spike has none)
	local list = {}
	local P = Paint()
	for id, road in pairs(P and P.roads or {}) do
		if road.meta then list[id] = road.meta end
	end
	return list
end

-- The building mask ------------------------------------------------------------------------------------------------------

local claimed = {} -- id -> the note of the road whose squares are claimed as "road <id>"

local function ClaimName(id) return ROAD_OWNER .. id end

-- The squares of a road as the painter holds it: xs, zs, and how many
local function RoadSquares(road, size)
	local step, xs, zs, seen = Step(), {}, {}, {}
	for _, key in ipairs(road.keys) do
		for _, sq in ipairs(CellSquares(key % 4096, math.floor(key / 4096), step, size)) do
			local k = sq[1] * 4096 + sq[2]
			if not seen[k] then
				seen[k] = true
				xs[#xs + 1], zs[#zs + 1] = sq[1], sq[2]
			end
		end
	end
	return xs, zs, #xs
end

-- Makes the claims right for the roads the painter holds: a claim for each, and none for a road that is gone (a removal, a
-- game that was loaded). all: claim every road again, whether or not it was claimed before (a load: the claims are derived from the
-- roads held, whatever this table remembers). Returns the roads claimed, the claims released, and the squares of those claimed.
local function SyncClaims(all)
	local Mask, P = GG.BuildingMask, Paint()
	if not (Mask and P) then return 0, 0, 0 end
	local now = ToolRoads()
	local made, released, squares = 0, 0, 0
	local gone = {}
	for id in pairs(claimed) do
		if now[id] == nil then gone[#gone + 1] = id end
	end
	table.sort(gone)
	for _, id in ipairs(gone) do
		Mask.Release(ClaimName(id))
		claimed[id] = nil
		released = released + 1
	end
	local ids = {}
	for id in pairs(now) do ids[#ids + 1] = id end
	table.sort(ids)
	for _, id in ipairs(ids) do
		if all or claimed[id] ~= now[id] then -- (a new road, or the same number made again for another: the new claim takes the old one's place)
			local xs, zs, n = RoadSquares(P.roads[id], Mask.SQUARE)
			Mask.Claim(ClaimName(id), xs, zs, ROAD_CLAIM)
			claimed[id] = now[id]
			made, squares = made + 1, squares + n
		end
	end
	return made, released, squares
end

-- A road's squares for the field preview (gui_fields.lua keeps fields off roads, and can only ask what it is told): runs, as
-- "z x1 x2 z x1 x2 ...", of the squares that the road claims on the building mask
local function BandText(xs, zs)
	local list = {}
	for i, x in ipairs(xs) do list[i] = { x, zs[i] } end
	table.sort(list, function(a, b) if a[2] ~= b[2] then return a[2] < b[2] end return a[1] < b[1] end)
	local out, i = {}, 1
	while i <= #list do
		local z, first, last = list[i][2], list[i][1], list[i][1]
		i = i + 1
		while i <= #list and list[i][2] == z and list[i][1] <= last + 1 do
			last = math.max(last, list[i][1])
			i = i + 1
		end
		out[#out + 1] = z .. " " .. first .. " " .. last
	end
	return table.concat(out, " ")
end

local function Sync()
	SyncClaims()
	local now = ToolRoads()
	local ids = {}
	for id in pairs(sent) do ids[#ids + 1] = id end
	table.sort(ids)
	for _, id in ipairs(ids) do
		if now[id] ~= sent[id] then
			SendToUnsynced("RoadGone", id)
			SendToUnsynced("RoadBandGone", id)
			sent[id] = nil
		end
	end
	ids = {}
	for id in pairs(now) do ids[#ids + 1] = id end
	table.sort(ids)
	for _, id in ipairs(ids) do
		if sent[id] == nil then
			local p = Parsed(now[id])
			if p then
				local text = {}
				for i, c in ipairs(p.ctrl) do text[i] = c[1] .. " " .. c[2] end
				SendToUnsynced("RoadDraw", id, p.tier, table.concat(text, " "))
				local Mask, P = GG.BuildingMask, Paint()
				if Mask and P and P.roads[id] then
					local xs, zs = RoadSquares(P.roads[id], Mask.SQUARE)
					SendToUnsynced("RoadBand", id, BandText(xs, zs))
				end
				sent[id] = now[id]
			end
		end
	end
end

-- What the painter's roads are now claims the building mask too; said in the log when that was not by a lay or a removal
local function SyncAndSay(why)
	local made, released, squares = SyncClaims(true)
	if made > 0 or released > 0 then
		Log(string.format("building mask after %s: %d road%s claimed (%d squares), %d claim%s released", why, made, made == 1 and "" or "s", squares, released, released == 1 and "" or "s"))
	end
end

-- Forget what was told and tell it all again: a game was loaded (game_saveload.lua Resend), or the unsynced half started again
local function Afresh()
	sent = {}
	SendToUnsynced("RoadsAfresh")
	SendToUnsynced("RoadBandsAfresh")
	SyncAndSay("a load (Afresh)")
	Sync()
end

-- The API ----------------------------------------------------------------------------------------------------------------

-- Lays a road. tierName: "footpath" or "road". points: { {x, z}, ... }. Returns id, or nil and the reason.
local function Lay(tierName, points)
	local P = Paint()
	if not P then return nil, "roads are not available (world_roads.lua is not running)" end
	local ok, reason, info = Test(tierName, points)
	if not ok then return nil, reason end
	local count = 0
	for id in pairs(ToolRoads()) do count = count + 1 end
	if count >= LIMITS.maxRoads then return nil, string.format("there are %d roads already (the most is %d)", count, LIMITS.maxRoads) end
	local plan = Plan(tierName, points)
	local width, type_, shoulder = Tiers.PaintArgs(plan.tier)
	-- one note per road: its tier and its control points; the painter paints the SAME samples as are drawn
	local id, squares = P.AddRoad(plan.samples, width, type_, shoulder, { meta = Meta(tierName, plan.ctrl) })
	Sync()
	local claimSquares = GG.BuildingMask and claimed[id] and select(3, RoadSquares(P.roads[id], GG.BuildingMask.SQUARE)) or 0
	Log(string.format("laid #%d %s, %d control points, %.0f elmos long, %d squares painted, %d building-mask squares claimed", id, tierName, #plan.ctrl, plan.length, squares, claimSquares))
	if info.trees > 0 then
		Log(string.format("#%d has %d blocking feature%s (trees) inside its band: not refused", id, info.trees, info.trees == 1 and "" or "s"))
	end
	return id
end

local function RoadOf(id)
	local P = Paint()
	local road = P and P.roads[id]
	if road and road.meta then return road end
end

-- Takes a road away (the whole of it) and gives its squares back to what is under them: nil and a reason, or true
local function RemoveId(id)
	local P = Paint()
	local road = RoadOf(id)
	if not road then return nil, "there is no road #" .. tostring(id) end
	local p = Parsed(road.meta)
	local squares = P.RemoveRoad(id)
	local wasClaimed = claimed[id] ~= nil
	Sync()
	Log(string.format("removed #%d %s, %d control points, %d squares let go%s", id, p and p.tier or "?", p and #p.ctrl or 0, squares, wasClaimed and ", building-mask claim released" or ""))
	return true
end

-- The road whose band the point is in, the nearest to its middle (the road laid last if equal): id, or nil and a reason
local function RoadAt(x, z)
	local best, bestD
	for id, meta in pairs(ToolRoads()) do
		local p = Parsed(meta)
		if p then
			local d = RoadPaint.DistToPath(x, z, p.samples)
			if d <= Tiers.BY_NAME[p.tier].width / 2 and (not best or d < bestD or (d == bestD and id > best)) then best, bestD = id, d end
		end
	end
	if not best then return nil, "no road there" end
	return best
end

local function RemoveAt(x, z)
	local id, why = RoadAt(x, z)
	if not id then return nil, why end
	local ok, reason = RemoveId(id)
	if not ok then return nil, reason end
	return id
end

local function List()
	local out = {}
	local P = Paint()
	local ids = {}
	for id in pairs(ToolRoads()) do ids[#ids + 1] = id end
	table.sort(ids)
	for _, id in ipairs(ids) do
		local p = Parsed(P.roads[id].meta)
		if p then
			local ctrl = {}
			for i, c in ipairs(p.ctrl) do ctrl[i] = { c[1], c[2] } end
			out[#out + 1] = { id = id, tier = p.tier, points = ctrl, length = Geom.Length(p.samples), squares = #P.roads[id].keys }
		end
	end
	return out
end

-- Messages from the tool ---------------------------------------------------------------------------------------------------

local function Numbers(text)
	local list = {}
	for token in text:gmatch("%S+") do
		local n = tonumber(token)
		if not n then return nil end
		list[#list + 1] = n
	end
	return list
end

local function PointsOf(numbers)
	if not numbers or #numbers % 2 ~= 0 or #numbers > 2 * LIMITS.maxPoints + 2 then return nil end
	local points = {}
	for i = 1, #numbers, 2 do points[#points + 1] = { numbers[i], numbers[i + 1] } end
	return points
end

function gadget:RecvLuaMsg(msg, playerID)
	if msg == "roadsplease" then
		Afresh()
		return true
	end
	if msg:sub(1, #PREFIX) ~= PREFIX then return false end
	local verb, rest = msg:sub(#PREFIX + 1):match("^(%l+) ?(.*)$")
	if verb == "lay" then
		local tier, numbers = rest:match("^(%l+) (.+)$")
		local points = tier and PointsOf(Numbers(numbers))
		local id, reason
		if not points then
			reason = "the message could not be read"
		else
			id, reason = Lay(tier, points)
		end
		if not id then
			Log("refused: " .. tostring(reason))
			Say(playerID, "refused: " .. tostring(reason))
		end
	elseif verb == "check" then
		local token, tier, numbers = rest:match("^(%d+) (%l+) (.+)$")
		local points = tier and PointsOf(Numbers(numbers))
		if points then
			local ok, reason, info = Test(tier, points)
			SendToUnsynced("RoadCheck", playerID, tonumber(token), ok and 1 or 0, reason or "", info and info.squares or 0, info and info.trees or 0, info and info.bad or "")
		end
	elseif verb == "remove" then
		local x, z = rest:match("^(%-?%d+%.?%d*) (%-?%d+%.?%d*)$")
		x, z = tonumber(x), tonumber(z)
		if not (x and z) then
			Say(playerID, "refused: the message could not be read")
		else
			local id, reason = RemoveAt(x, z)
			if not id then
				Log("refused: " .. tostring(reason))
				Say(playerID, "refused: " .. tostring(reason))
			else
				Say(playerID, "removed road #" .. id)
			end
		end
	elseif verb == "tool" then
		local mode = rest:match("^(%l+)$")
		if mode and (mode == "off" or mode == "remove" or Tiers.BY_NAME[mode]) then
			SendToUnsynced("RoadToolSet", playerID, mode)
		else
			Say(playerID, "refused: the tool takes " .. table.concat(Tiers.NAMES, ", ") .. ", remove or off")
		end
	elseif verb == "list" then
		local roads = List()
		Say(playerID, #roads .. " road" .. (#roads == 1 and "" or "s"))
		for _, r in ipairs(roads) do
			Say(playerID, string.format("  #%d %s, %d points, %.0f elmos, %d squares", r.id, r.tier, #r.points, r.length, r.squares))
		end
	else
		return false
	end
	return true
end

function gadget:GameFrame(frame)
	-- roads that the painter lost or was given without us (a load, the spike's ind_road_clear): told to the unsynced half
	if frame % 30 == 0 and Paint() then Sync() end
end

function gadget:Initialize()
	if not (GG.Roads and GG.Roads.Paint) then
		Log("WARNING the road tool has no painter (world_roads.lua is not running): it will refuse every road")
		return
	end
	GG.Roads.Paint.SetResolver(Resolve)
	GG.Roads.Lay, GG.Roads.RemoveId, GG.Roads.RemoveAt, GG.Roads.List = Lay, RemoveId, RemoveAt, List
	GG.Roads.Test, GG.Roads.Afresh, GG.Roads.Tiers = Test, Afresh, Tiers
	-- a game loaded with game_saveload.lua: the painter makes its roads again (GG.Roads.Load) and the claims follow at once
	local Load = GG.Roads.Load
	GG.Roads.Load = function(text)
		local made, skipped = Load(text)
		SyncAndSay("a load")
		return made, skipped
	end
	loadWrapper, loadWas = GG.Roads.Load, Load
	-- (a gadget that is loaded after a load: the roads are held already)
	Sync()
end

function gadget:Shutdown()
	local ids = {}
	for id in pairs(claimed) do ids[#ids + 1] = id end
	table.sort(ids)
	for _, id in ipairs(ids) do
		if GG.BuildingMask then GG.BuildingMask.Release(ClaimName(id)) end
		claimed[id] = nil
	end
	if GG.Roads and loadWrapper and GG.Roads.Load == loadWrapper then GG.Roads.Load = loadWas end
	loadWas, loadWrapper = nil, nil
	if GG.Roads then
		if GG.Roads.Paint and GG.Roads.Paint.SetResolver then GG.Roads.Paint.SetResolver(nil) end
		GG.Roads.Lay, GG.Roads.RemoveId, GG.Roads.RemoveAt, GG.Roads.List = nil, nil, nil, nil
		GG.Roads.Test, GG.Roads.Afresh, GG.Roads.Tiers = nil, nil, nil
	end
end
