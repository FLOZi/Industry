function gadget:GetInfo()
	return {
		name = "Spike: roads",
		desc = "Phase 8 spike: does a painted terrain-type strip make folk walk faster? /luarules ind_road_probe, ind_road_paint, ind_road_clear, ind_road_race, ind_road_midwalk, ind_road_detour, ind_road_anchor (need /cheat)",
		author = "Industry",
		date = "30 December 2026",
		license = "GNU GPL v2",
		layer = 200, -- after the others; it only acts when a command is typed
		enabled = true
	}
end

--------------------------------------------------------------------------------
-- A DEV / REGRESSION HARNESS, to be run in the engine by the user: nothing here counts as verified until it has been.
-- It does nothing until a command is typed. The real thing is world_roads.lua: it normalises the speeds (no speed above
-- 1.0, see roadgrades.lua), owns GG.Roads (game_saveload.lua saves and repaints the roads through it) and makes the
-- RoadPaint object this gadget uses (GG.Roads.Paint). Without it (gadget off) this one falls back to its LEGACY
-- behaviour: its own RoadPaint, types 200 and 201 at the raw 1.5 and 2.5, and no GG.Roads (so no saved roads).
-- In a normalised world `norm` (below) is not needed: the world is already like that, and says so.
-- The logic is in LuaRules/Includes/roadpaint.lua; the tests are tests/test_roadpaint.lua.
--
--   /luarules ind_road_probe                  typemap cell size, the map's own types, the folk's movedef
--   /luarules ind_road_paint x1 z1 x2 z2 [width] [fast]   paint a strip (default width 24; fast: type 201)
--   /luarules ind_road_clear                  put every painted square back
--   /luarules ind_road_race [x1 z1 x2 z2]     two folk walk the same distance, one along a strip, one beside
--   /luarules ind_road_midwalk [along|across] [x1 z1 x2 z2]   a strip is painted in front of a folk
--                                             already walking, against a control folk
--   /luarules ind_road_detour [ratio=1.25] [fast] [norm] [width=32] [fp=N] [straight] [shoulder[=R]] [shoulderw=N] [x z | x1 z1 x2 z2]
--                                             does the pathfinder prefer a quicker road that is
--                                             longer? A -> B ordered over a dog-leg road A-C-B (ratio x as long), then again with no road
--                                             (fast: type 201, 2.5 x). Its first line names the pathfinder and the anchor state.
--                                             norm: only in the legacy world (see above); the real world is already normalised
--                                             width=N: the road's width in elmos (16..128, default 32 = two typemap cells)
--                                             fp=N: the test folk is folk_test_fp<N> (Units/SpikeFolk.lua, footprintX/Z = N, N = 1..3; the
--                                               real folk's own footprint is 1: fp=1 is a control). There is no per-unit footprint setter in Lua.
--                                             straight: the road runs straight along AB (no dog-leg: separates cornering from the rest)
--                                             shoulder / shoulder=R: a CROSS-SECTION: the outer cells of the band get a slower grade (type 202 for
--                                               fast, 203 for the track) so the pathfinder prefers the centreline. R = the shoulder's speed ratio to bare
--                                               ground, 1 < R < the road's own (default 1.8 for fast, 1.25 for the track). Put back to the default after the run.
--                                             shoulderw=N: the shoulder's width in elmos, 8..48, default 16 (one typemap cell). With shoulder only if
--                                               width - 2 x N is at least one cell (48 for 16-elmo cells); a narrower road is all core, and says so.
--                                             The verdict lines give "gain Gx of ideal Ix" and the share of samples fully on / straddling / off the road.
--   /luarules ind_road_anchor [on|off]        the heuristic anchor (below); no argument: report it
--
-- THE HEURISTIC ANCHOR. Recoil's HAPFS pathfinder (the default) estimates a route's cost as distance
-- x (1 / maxSpeedMod), maxSpeedMod being the map-wide MAXIMUM terrain speed per movedef, worked out ONCE
-- when the path manager is finalised, from the typemap as loaded. Our road types are painted later, so
-- the estimate over-rates roads and the search is biased to the straight line (ind_road_detour, 30 Dec:
-- folk went straight even when the road was quicker). So at Initialize, the earliest we can act, ONE
-- square far from play is painted with the fastest type we use (201) and left there: if that one-off
-- calculation runs after Initialize it sees a fast square and the estimate becomes admissible. (Whether it
-- does is unknown: compare ind_road_anchor on / off.) The square is NOT in the roads' bookkeeping
-- (ind_road_clear, RemoveRoad, save and load leave it alone); only Shutdown and `anchor off` restore it.
-- Mod option road_anchor=0 starts with it off. Roads must stay no faster than the anchor.
-- (31 Dec: the anchor did not help, the bound was already fixed. It is left OFF when world_roads.lua has normalised
-- the speeds, as then the fastest road is 1.0 = the map's own maximum; `ind_road_anchor on` still paints it.)
-- Replies go to chat and to the infolog ("[industry] road ...").
--------------------------------------------------------------------------------

local PREFIX = "industry_road "
local COMMANDS = {"probe", "paint", "clear", "race", "midwalk", "detour", "anchor"}

if gadgetHandler:IsSyncedCode() then
--SYNCED

local RoadPaint = VFS.Include("LuaRules/Includes/roadpaint.lua", nil, VFS.ZIP)

local FOLK = "folk_male"
local WALK = 800        -- elmos each folk walks
local APART = 100       -- elmos between the strip's line and the other folk's
local ARRIVED = 24      -- elmos from the goal: there
local TIMEOUT = 12000   -- frames
local LEG = 600         -- elmos: the detour experiment's straight line A -> B
local SAMPLE = 15       -- frames between the detour folk's position samples
local NEAR_C = 40       -- elmos from the dog-leg's corner: it followed the road
local ROAD_WIDTH = 32   -- elmos (two 16-elmo cells): the default of `width=`
local SHOULDER_W = 16   -- elmos: the default of `shoulderw=` (one typemap cell on each side)
local SHOULDER_W_MAX = 48
local FP_MAX = 3        -- the largest `fp=` (folk_test_fp1 .. 3, Units/SpikeFolk.lua)
local Paint             -- the RoadPaint object: world_roads.lua's (GG.Roads.Paint), or our own if that gadget is not there
local ownPaint = false  -- ... which then is ours to restore at Shutdown
local anchorAt          -- { x, z } of the heuristic anchor's square, chosen in Initialize

local function Reply(playerID, text)
	Spring.Echo("[industry] road " .. text)
	Spring.SendMessageToPlayer(playerID, "[industry] road " .. text)
end

local function Raw(...)
	local parts = {}
	for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
	return table.concat(parts, ", ")
end

local function SortedKeys(t)
	local keys = {}
	for k in pairs(t) do keys[#keys + 1] = k end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	return keys
end

local function YardPosition()
	local State = GG.State
	if State then
		local x, z
		State.ForEach(function(o)
			if not x and o.type == "yard" and o.unitID then
				local ux, _, uz = Spring.GetUnitPosition(o.unitID)
				x, z = ux, uz
			end
		end)
		if x then return x, z end
	end
	local x, _, z = Spring.GetTeamStartPosition(0)
	return x, z
end

-- The heuristic anchor ------------------------------------------------------------------------------

-- A square in a map corner that no gameplay uses: dry, flat, and one the folk's movedef can stand on
-- (the engine's max speed counts only squares the movedef can use, so a water or cliff square would
-- be useless). The corner farthest from the start position first, then insets of 8, 24 ... 200 elmos.
local function ChooseAnchor()
	local sx, sz = Game.mapSizeX, Game.mapSizeZ
	local px, _, pz = Spring.GetTeamStartPosition(0)
	px, pz = px or sx / 2, pz or sz / 2
	local corners = { { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 } }
	local function Corner(c, inset)
		return (c[1] > 0 and 0 or sx) + c[1] * inset, (c[2] > 0 and 0 or sz) + c[2] * inset
	end
	table.sort(corners, function(a, b)
		local ax, az = Corner(a, 0)
		local bx, bz = Corner(b, 0)
		return (ax - px) ^ 2 + (az - pz) ^ 2 > (bx - px) ^ 2 + (bz - pz) ^ 2
	end)
	local folkDef = UnitDefNames[FOLK]
	local best, bestNy
	for _, c in ipairs(corners) do
		for inset = 8, 200, 16 do
			local x, z = Corner(c, inset)
			local ok = Spring.GetGroundHeight(x, z) >= 0
			if ok and folkDef and Spring.TestMoveOrder then ok = Spring.TestMoveOrder(folkDef.id, x, Spring.GetGroundHeight(x, z), z) end
			if ok then
				local ny = 1
				if Spring.GetGroundNormal then local _, n = Spring.GetGroundNormal(x, z) ny = n or 1 end
				if ny >= 0.99 then return { x, z } end -- flat enough: take the first
				if not bestNy or ny > bestNy then best, bestNy = { x, z }, ny end
			end
		end
	end
	if best then return best end
	return { sx - 8, sz - 8 } -- nothing found (or the queries are not ready): the very corner
end

local function AnchorSpeed() return RoadPaint.SPEEDS[RoadPaint.ROAD_TYPE_FAST] end

-- Has world_roads.lua normalised the speeds (no speed above 1.0)? Then bare ground is at GG.Roads.GroundSpeed (0.4),
-- not 1.0, and the grades are at ratio / FASTEST.
local function Normalised() return GG.Roads and GG.Roads.Normalised and true or false end
local function GroundMod() return Normalised() and GG.Roads.GroundSpeed or 1 end

-- The grades table that world_roads.lua (and so its heal) reads: VFS.Include does not share tables between gadgets, so a
-- shoulder's ratio is changed in THAT one (GG.Roads.Grades); in the legacy world it is our own.
local function WorldGrades() return GG.Roads and GG.Roads.Grades or RoadPaint.GRADES end

-- Set the speed ratio of the shoulder of core type `coreType` (nil: back to the default), in the grades table and in the engine
-- (normalised world: ratio / FASTEST; legacy: the raw ratio). Returns true, or false and the reason.
local function SetShoulderRatio(coreType, ratio)
	local G = WorldGrades()
	local grade = G.SHOULDER_OF[coreType]
	if not grade then return false, "no shoulder grade for type " .. tostring(coreType) end
	local ok, why = G.SetRatio(grade.name, ratio or G.DEFAULT_RATIO[grade.name])
	if not ok then return false, why end
	local speed = Normalised() and G.Speed(grade.ratio) or grade.ratio
	if Spring.SetTerrainTypeData then Spring.SetTerrainTypeData(grade.type, speed, speed, speed, speed) end
	return true, grade
end

-- the typemap cell of the painter in use (this file's own RoadPaint copy never ran DetectCell)
local function CellStep() return Paint and Paint.Step and Paint.Step() or RoadPaint.ROAD_STEP end

local function AnchorState()
	local a = Paint and Paint.GetAnchor()
	return a and a.on and "ON" or "OFF"
end

local function AnchorOn()
	anchorAt = anchorAt or ChooseAnchor()
	local first = not Paint.GetAnchor()
	local a = Paint.AnchorOn(anchorAt[1], anchorAt[2], RoadPaint.ROAD_TYPE_FAST)
	if first then
		Spring.Echo(string.format("[industry] road spike: heuristic anchor painted at (%.0f, %.0f), type %d speed %s",
			a.x, a.z, a.type, tostring(AnchorSpeed())))
	end
	return a
end

-- The pathfinder in use, for the logs: the modoption that ModRules.lua reads, and what the engine says if it does
local function PathfinderText()
	local opts = Spring.GetModOptions() or {}
	local engine = Game and Game.pathFinderSystem
	if engine == nil and Spring.GetGameRulesParam then engine = Spring.GetGameRulesParam("pathFinderSystem") end
	local inferred = (opts.qtpfs == "1") and "QTPFS" or "HAPFS"
	return string.format("%s (qtpfs=%s%s)", inferred, tostring(opts.qtpfs),
		engine ~= nil and (", engine reports pathFinderSystem=" .. tostring(engine)) or ", inferred from the modoption")
end

local commands = {}

-- probe -----------------------------------------------------------------------------------------

commands.probe = function(playerID)
	local x, z = YardPosition()
	Reply(playerID, string.format("probe at the yard (%.0f, %.0f)", x, z))
	Reply(playerID, "functions: SetMapSquareTerrainType=" .. tostring(Spring.SetMapSquareTerrainType ~= nil)
		.. " SetTerrainTypeData=" .. tostring(Spring.SetTerrainTypeData ~= nil)
		.. " GetTerrainTypeData=" .. tostring(Spring.GetTerrainTypeData ~= nil)
		.. " GetGroundInfo=" .. tostring(Spring.GetGroundInfo ~= nil))
	if not (Spring.GetGroundInfo and Spring.GetTerrainTypeData and Spring.SetMapSquareTerrainType) then return end

	-- (1) cell size. Raw returns first, so the return order can be read off; then one square is
	-- painted with type 200 and put back, and the offsets that read 200 show how big a cell is.
	Reply(playerID, "GetGroundInfo at the yard, raw: " .. Raw(Spring.GetGroundInfo(x, z)))
	for _, d in ipairs({ 4, 8, 16 }) do
		Reply(playerID, string.format("  at x+%d: %s", d, Raw(Spring.GetGroundInfo(x + d, z))))
	end
	local index, mode = Paint.ReadType(x, z)
	Reply(playerID, "type index at the yard: " .. tostring(index) .. " (found by '" .. tostring(mode) .. "')")
	local bx, bz = math.floor(x / 16) * 16 + 1, math.floor(z / 16) * 16 + 1 -- inside a 16-aligned block, 1 elmo in
	local old = Spring.SetMapSquareTerrainType(bx, bz, RoadPaint.ROAD_TYPE)
	Reply(playerID, string.format("set type %d at (%d, %d): returned old type %s", RoadPaint.ROAD_TYPE, bx, bz, tostring(old)))
	for _, axis in ipairs({ "x", "z" }) do
		local hits = {}
		for off = -16, 31 do -- relative to the point painted
			local px, pz = bx, bz
			if axis == "x" then px = px + off else pz = pz + off end
			if Paint.ReadType(px, pz) == RoadPaint.ROAD_TYPE then hits[#hits + 1] = off end
		end
		Reply(playerID, string.format("cell along %s: offsets that read type %d: %s (a run of 8 = an 8-elmo cell, 16 = a 16-elmo cell)",
			axis, RoadPaint.ROAD_TYPE, #hits > 0 and (hits[1] .. " .. " .. hits[#hits] .. ", " .. #hits .. " of them") or "none"))
	end
	if type(old) == "number" then Spring.SetMapSquareTerrainType(bx, bz, old) end
	Reply(playerID, "  restored; reads type " .. tostring(Paint.ReadType(bx, bz)) .. " again (was " .. tostring(old) .. ")")

	-- (2) the map's own types: every index whose raw returns differ from index 0's
	Reply(playerID, "GetTerrainTypeData(0), raw: " .. Raw(Spring.GetTerrainTypeData(0)))
	Reply(playerID, "GetTerrainTypeData(1), raw: " .. Raw(Spring.GetTerrainTypeData(1)))
	local base = Raw(Spring.GetTerrainTypeData(0))
	local odd, shown = 0, 0
	for i = 1, RoadPaint.MAX_TYPE do
		if i ~= RoadPaint.ROAD_TYPE and i ~= RoadPaint.ROAD_TYPE_FAST then
			local row = Raw(Spring.GetTerrainTypeData(i))
			if row ~= base then
				odd = odd + 1
				if shown < 24 then
					shown = shown + 1
					Reply(playerID, "  type " .. i .. ": " .. row)
				end
			end
		end
	end
	Reply(playerID, odd .. " types differ from type 0 (" .. shown .. " shown). If the map's own types have speeds other than 1, folk speed varies off-road.")
	Reply(playerID, "our types after Initialize: 200 -> " .. Raw(Spring.GetTerrainTypeData(RoadPaint.ROAD_TYPE))
		.. " | 201 -> " .. Raw(Spring.GetTerrainTypeData(RoadPaint.ROAD_TYPE_FAST))
		.. (Normalised() and string.format(" (world normalised: want %.3f and %.3f among them, bare ground %.3f)",
			RoadPaint.GRADES.Speed(RoadPaint.SPEEDS[RoadPaint.ROAD_TYPE]), RoadPaint.GRADES.Speed(RoadPaint.SPEEDS[RoadPaint.ROAD_TYPE_FAST]), GroundMod())
			or " (legacy world, not normalised: want 1.5 and 2.5 among them)"))

	-- (3) the folk's movedef and its speedModClass
	local ud = UnitDefNames[FOLK]
	if ud then
		Reply(playerID, string.format("%s: speed=%s maxVelocity=%s moveDef=%s", FOLK, tostring(ud.speed), tostring(ud.maxVelocity), tostring(ud.moveDef)))
		if type(ud.moveDef) == "table" then
			for _, k in ipairs(SortedKeys(ud.moveDef)) do
				if type(ud.moveDef[k]) ~= "table" then Reply(playerID, "  moveDef." .. tostring(k) .. " = " .. tostring(ud.moveDef[k])) end
			end
		end
	end
	local classes = {}
	for k, v in pairs(Game and Game.speedModClasses or {}) do classes[#classes + 1] = tostring(k) .. "=" .. tostring(v) end
	table.sort(classes)
	Reply(playerID, "Game.speedModClasses: " .. (#classes > 0 and table.concat(classes, " ") or "(none)")
		.. ". The repo's GameData/MoveDefs.lua gives 'folk' no speedModClass (not changed here): the engine's default applies.")
	Reply(playerID, string.format("painted squares now: %d; read mode: %s; old-type mismatches: %d", Paint.Count(), tostring(Paint.readMode), Paint.mismatches))
end

-- paint / clear -----------------------------------------------------------------------------------

commands.paint = function(playerID, words)
	local n = {}
	local fast
	for _, w in ipairs(words) do
		if w == "fast" then fast = true elseif tonumber(w) then n[#n + 1] = tonumber(w) end
	end
	if #n < 4 then return Reply(playerID, "usage: ind_road_paint <x1> <z1> <x2> <z2> [width] [fast]") end
	local type_ = fast and RoadPaint.ROAD_TYPE_FAST or RoadPaint.ROAD_TYPE
	local id, squares = Paint.AddRoad({ { n[1], n[2] }, { n[3], n[4] } }, n[5] or 24, type_)
	Reply(playerID, string.format("road %d: type %d, %d squares painted (%d painted in all)", id, type_, squares, Paint.Count()))
end

commands.clear = function(playerID)
	local n = Paint.RestoreAll()
	Reply(playerID, n .. " squares restored to their old type; reads the same again if the numbers match (ind_road_probe)")
end

-- anchor -------------------------------------------------------------------------------------------------

commands.anchor = function(playerID, words)
	local what = words[1]
	if what == "on" then
		AnchorOn()
	elseif what == "off" then
		local a = Paint.AnchorOff()
		if a then Spring.Echo(string.format("[industry] road spike: heuristic anchor at (%.0f, %.0f) restored to type %s", a.x, a.z, tostring(a.old))) end
	elseif what then
		return Reply(playerID, "usage: ind_road_anchor [on|off]")
	end
	local a = Paint.GetAnchor()
	Reply(playerID, string.format("anchor %s%s; pathfinder %s", AnchorState(),
		a and string.format(" at (%.0f, %.0f), type %d speed %s, old type %s", a.x, a.z, a.type, tostring(AnchorSpeed()), tostring(a.old)) or " (never painted)",
		PathfinderText()))
end

-- the walks -----------------------------------------------------------------------------------------

-- Two parallel lines on level ground near the yard, WALK long and APART apart:
-- returns { a = {x, z}, b = {x, z}, off = {dx, dz} } (the second line is the first moved by off)
local function ChooseLine(words)
	local n = {}
	for _, w in ipairs(words) do if tonumber(w) then n[#n + 1] = tonumber(w) end end
	local function Build(x1, z1, x2, z2)
		local dx, dz = x2 - x1, z2 - z1
		local len = math.sqrt(dx * dx + dz * dz)
		return { a = { x1, z1 }, b = { x2, z2 }, off = { -dz / len * APART, dx / len * APART }, len = len }
	end
	if #n >= 4 then return Build(n[1], n[2], n[3], n[4]), "given" end
	-- No coordinates given: look over the WHOLE map (the ground near the yard may be all hills, as on
	-- Moro River) for the flattest pair of parallel lines, WALK long and APART apart. The height
	-- range is the cheap test, done everywhere; the few flattest then get the expensive ones
	-- (can folk walk it, is it dry, is it clear of buildings). Near the yard wins a near tie.
	local yx, yz = YardPosition()
	local folkDef = UnitDefNames[FOLK]
	local function Dry(px, pz, h)
		return h >= -4 and px >= 64 and pz >= 64 and px <= Game.mapSizeX - 64 and pz <= Game.mapSizeZ - 64
	end
	for _, walk in ipairs({ WALK, 500, 300 }) do
		local candidates = {}
		local STEP = 128
		for sx = 128, Game.mapSizeX - 128, STEP do
			for sz = 128, Game.mapSizeZ - 128, STEP do
				for deg = 0, 157, 22.5 do
					for side = -1, 1, 2 do
						local c, sn = math.cos(math.rad(deg)), math.sin(math.rad(deg))
						local line = Build(sx, sz, sx + c * walk, sz + sn * walk)
						line.off[1], line.off[2] = line.off[1] * side, line.off[2] * side
						local lo, hi, ok = math.huge, -math.huge, true
						for i = 0, 12 do
							for shift = 0, 1 do
								local px = line.a[1] + (line.b[1] - line.a[1]) * i / 12 + line.off[1] * shift
								local pz = line.a[2] + (line.b[2] - line.a[2]) * i / 12 + line.off[2] * shift
								local h = Spring.GetGroundHeight(px, pz)
								if not Dry(px, pz, h) then ok = false break end
								lo, hi = math.min(lo, h), math.max(hi, h)
							end
							if not ok then break end
						end
						if ok then
							local far = math.sqrt((sx - yx) ^ 2 + (sz - yz) ^ 2)
							candidates[#candidates + 1] = { line = line, range = hi - lo, score = (hi - lo) + far * 0.002 }
						end
					end
				end
			end
		end
		table.sort(candidates, function(p, q) return p.score < q.score end)
		for i = 1, math.min(#candidates, 400) do
			local cand = candidates[i]
			local line, ok = cand.line, true
			for k = 0, 25 do
				for shift = 0, 1 do
					local px = line.a[1] + (line.b[1] - line.a[1]) * k / 25 + line.off[1] * shift
					local pz = line.a[2] + (line.b[2] - line.a[2]) * k / 25 + line.off[2] * shift
					local h = Spring.GetGroundHeight(px, pz)
					if folkDef and Spring.TestMoveOrder and not Spring.TestMoveOrder(folkDef.id, px, h, pz) then ok = false end
					if ok and k % 5 == 0 and Spring.GetUnitsInCylinder and #Spring.GetUnitsInCylinder(px, pz, 48) > 0 then ok = false end
				end
				if not ok then break end
			end
			if ok then
				return line, string.format("scanned the whole map: %.0f elmos of height range over %d elmos; line (%.0f, %.0f) to (%.0f, %.0f), the other %.0f, %.0f away",
					cand.range, walk, line.a[1], line.a[2], line.b[1], line.b[2], line.off[1], line.off[2])
			end
		end
	end
	return nil, "no flat, dry, clear ground found anywhere: give coordinates (ind_road_race x1 z1 x2 z2)"
end

-- A flat, dry, clear patch for the detour: the triangle A, B, C (C over the midpoint of AB, offset
-- by the dog-leg's height for `ratio`), AB about `leg` long. Same filtering as ChooseLine: the height
-- range everywhere (cheap), then TestMoveOrder and no units near for the flattest few.
-- words: 4 numbers = A and B given; 2 numbers = A given, the direction scanned; none = whole map.
-- Returns { a =, b =, geom = RoadPaint.DogLeg(...) }, note   (or nil, reason)
local function ChooseArea(n, ratio)
	local folkDef = UnitDefNames[FOLK]
	local function Dry(px, pz, h)
		return h >= -4 and px >= 64 and pz >= 64 and px <= Game.mapSizeX - 64 and pz <= Game.mapSizeZ - 64
	end
	-- sample points over the triangle (its edges included)
	local function Points(a, b, c, k)
		local pts = {}
		for i = 0, k do
			for j = 0, k - i do
				local u, v = i / k, j / k
				pts[#pts + 1] = { a[1] + (b[1] - a[1]) * u + (c[1] - a[1]) * v, a[2] + (b[2] - a[2]) * u + (c[2] - a[2]) * v }
			end
		end
		return pts
	end
	local function Geometry(a, b)
		local geom = RoadPaint.DogLeg(a, b, ratio, 1)
		return geom
	end
	if #n >= 4 then
		local a, b = { n[1], n[2] }, { n[3], n[4] }
		local geom = Geometry(a, b)
		if not geom then return nil, "bad ratio or A = B" end
		return { a = a, b = b, geom = geom }, "given"
	end
	local yx, yz = YardPosition()
	for _, leg in ipairs({ LEG, 450, 300 }) do
		local starts = {}
		if #n >= 2 then
			starts[1] = { n[1], n[2] }
		else
			for sx = 128, Game.mapSizeX - 128, 128 do
				for sz = 128, Game.mapSizeZ - 128, 128 do starts[#starts + 1] = { sx, sz } end
			end
		end
		local candidates = {}
		for _, s in ipairs(starts) do
			for deg = 0, 337, 22.5 do
				local a = { s[1], s[2] }
				local b = { s[1] + math.cos(math.rad(deg)) * leg, s[2] + math.sin(math.rad(deg)) * leg }
				local geom = Geometry(a, b)
				if geom then
					local lo, hi, ok = math.huge, -math.huge, true
					for _, p in ipairs(Points(a, b, geom.c, 6)) do
						local h = Spring.GetGroundHeight(p[1], p[2])
						if not Dry(p[1], p[2], h) then ok = false break end
						lo, hi = math.min(lo, h), math.max(hi, h)
					end
					if ok then
						local far = math.sqrt((s[1] - yx) ^ 2 + (s[2] - yz) ^ 2)
						candidates[#candidates + 1] = { a = a, b = b, geom = geom, range = hi - lo, score = (hi - lo) + far * 0.002 }
					end
				end
			end
		end
		table.sort(candidates, function(p, q) return p.score < q.score end)
		for i = 1, math.min(#candidates, 300) do
			local cand, ok = candidates[i], true
			for k, p in ipairs(Points(cand.a, cand.b, cand.geom.c, 10)) do
				local h = Spring.GetGroundHeight(p[1], p[2])
				if folkDef and Spring.TestMoveOrder and not Spring.TestMoveOrder(folkDef.id, p[1], h, p[2]) then ok = false break end
				if k % 3 == 0 and Spring.GetUnitsInCylinder and #Spring.GetUnitsInCylinder(p[1], p[2], 48) > 0 then ok = false break end
			end
			if ok then
				return cand, string.format("scanned the map: %.0f elmos of height range over the triangle; A (%.0f, %.0f) B (%.0f, %.0f) C (%.0f, %.0f)",
					cand.range, cand.a[1], cand.a[2], cand.b[1], cand.b[2], cand.geom.c[1], cand.geom.c[2])
			end
		end
	end
	return nil, "no flat, dry, clear ground found: give coordinates (ind_road_detour x1 z1 x2 z2)"
end

local active = {} -- running experiments

local function Spawn(x, z, def)
	local id = Spring.CreateUnit(def or FOLK, x, Spring.GetGroundHeight(x, z), z, 0, 0)
	return id
end

local function Order(unitID, x, z)
	Spring.GiveOrderToUnit(unitID, CMD.MOVE, { x, Spring.GetGroundHeight(x, z), z }, {})
end

-- A folk of an experiment: raw unit, no State object. manager_workers, settlement and the others
-- key everything on State.GetByUnit(unitID) and ignore a unit without an object (their UnitDestroyed
-- handlers check `if object`), so raw units are safe and nothing counts them as residents.
local function NewFolk(label, from, goal, def)
	local id = Spawn(from[1], from[2], def)
	if not id then return nil end
	Order(id, goal[1], goal[2])
	return { label = label, id = id, from = from, goal = goal, peak = 0, deviation = 0 }
end

local function Progress(f, line)
	-- how far along the line (0..1) and how far to the side of it
	local x, _, z = Spring.GetUnitPosition(f.id)
	if not x then return nil end
	local dx, dz = f.goal[1] - f.from[1], f.goal[2] - f.from[2]
	local len2 = dx * dx + dz * dz
	local t = ((x - f.from[1]) * dx + (z - f.from[2]) * dz) / len2
	local px, pz = f.from[1] + dx * t, f.from[2] + dz * t
	return t, math.sqrt((x - px) ^ 2 + (z - pz) ^ 2), math.sqrt((x - f.goal[1]) ^ 2 + (z - f.goal[2]) ^ 2)
end

-- norm: HAPFS bounds its search with the map's fastest ground speed as read when the path manager was built
-- (1.0 on Moro), so a road above that is only half seen. `ind_road_detour norm` keeps every speed <= 1.0 instead:
-- the ground the test runs on is slowed to 1 / roadSpeed, the road type is set to 1.0, and the test folk are made
-- roadSpeed x faster, so the walking is the same and only what the pathfinder sees changes.
local function NormOff(e)
	if not e.norm then return end
	local o = e.norm.orig
	if o then Spring.SetTerrainTypeData(e.norm.ground, o[1], o[2], o[3], o[4]) end
	Paint.DefineTypes()
	e.norm = nil
end

local function Finish(e)
	NormOff(e)
	if e.shoulder then SetShoulderRatio(e.roadType, nil) end -- the shoulder's ratio back to its default
	for _, f in ipairs(e.folk) do
		if f.id and Spring.ValidUnitID(f.id) then Spring.DestroyUnit(f.id, false, true) end
	end
	if e.roadId then Paint.RemoveRoad(e.roadId) end
	for i, other in ipairs(active) do
		if other == e then table.remove(active, i) break end
	end
end

local function Fmt(frames) return frames and tostring(frames) or "no arrival" end

local function SpeedOf(f)
	local data = Spring.GetUnitMoveTypeData and Spring.GetUnitMoveTypeData(f.id)
	return data and data.maxSpeed
end

-- detour: one folk at a time, A -> B, first over the dog-leg road, then (road removed) over bare ground
local function DetourSpawn(e)
	e.phaseStart = Spring.GetGameFrame()
	local f = NewFolk(e.phase, e.a, e.b, e.folkDef)
	if not f then return false end
	f.samples, f.maxSide, f.maxFromAB, f.maxFromPath, f.minToC = 0, 0, 0, 0, math.huge
	f.onRoad, f.straddle, f.offRoad, f.centreOn, f.unknown = 0, 0, 0, 0, 0 -- the road coverage samples (DetourSample)
	f.centreCore, f.centreShoulder = 0, 0 -- ... of which the centre was on the core / on the shoulder (centreOn counts both)
	e.maxSpeed = e.maxSpeed or SpeedOf(f)
	if e.norm and e.maxSpeed and Spring.SetGroundMoveTypeData then
		local k = e.roadSpeed
		pcall(Spring.SetGroundMoveTypeData, f.id, "maxSpeed", e.maxSpeed * k)
		pcall(Spring.SetGroundMoveTypeData, f.id, "maxWantedSpeed", e.maxSpeed * k)
	end
	e.folk = { f }
	e.cur = f
	return true
end

-- The pathfinders learn of a typemap change over the following frames (HAPFS refreshes its coarse estimators block
-- by block, QTPFS re-tessellates in a queue), so a folk ordered on the frame of the paint (or of the removal) plans
-- against the OLD ground. Wait SETTLE frames between changing the road and spawning the folk.
local SETTLE = 450
local function DetourPhaseStart(e, phase)
	e.phase, e.phaseStart = phase, Spring.GetGameFrame()
	if phase == "road" then
		local shoulder = e.shoulder and { type = e.shoulder.type, width = e.shoulder.w } or nil
		e.roadId, e.squares, e.shoulderSquares, e.shoulderWhy = Paint.AddRoad(e.straight and { e.a, e.b } or { e.a, e.geom.c, e.b }, e.width, e.roadType, shoulder)
	end
	e.cur = nil
	e.settleUntil = Spring.GetGameFrame() + SETTLE
	return true
end

local function DetourSample(e, f)
	local x, _, z = Spring.GetUnitPosition(f.id)
	if not x then return end
	local g = e.geom
	f.samples = f.samples + 1
	local side = (x - e.a[1]) * g.n[1] + (z - e.a[2]) * g.n[2] -- towards C is positive
	f.maxSide = math.max(f.maxSide, side)
	f.maxFromAB = math.max(f.maxFromAB, RoadPaint.DistToSegment(x, z, e.a[1], e.a[2], e.b[1], e.b[2]))
	f.maxFromPath = math.max(f.maxFromPath, RoadPaint.DistToPath(x, z, { e.a, g.c, e.b }))
	f.minToC = math.min(f.minToC, math.sqrt((x - g.c[1]) ^ 2 + (z - g.c[2]) ^ 2))
	-- road coverage: the type under the folk's middle and under the four corners of its footprint (half = xsize x 4 elmos:
	-- the unitdef's footprint is in 8-elmo squares). All five on the road type: fully on; some: straddling; none: off.
	local half = e.half or 8
	local on, total = 0, 0
	for _, d in ipairs({ { 0, 0 }, { -half, -half }, { half, -half }, { -half, half }, { half, half } }) do
		local t = Paint.ReadType(x + d[1], z + d[2])
		local isShoulder = e.shoulder and t == e.shoulder.type
		total = total + 1
		if t == e.roadType or isShoulder then on = on + 1 end -- core and shoulder are both "road"
		if type(t) ~= "number" then f.unknown = f.unknown + 1 end
		if d[1] == 0 and t == e.roadType then f.centreOn = f.centreOn + 1; f.centreCore = f.centreCore + 1 end
		if d[1] == 0 and isShoulder then f.centreOn = f.centreOn + 1; f.centreShoulder = f.centreShoulder + 1 end
	end
	if on == total then f.onRoad = f.onRoad + 1 elseif on > 0 then f.straddle = f.straddle + 1 else f.offRoad = f.offRoad + 1 end
end

-- " with 16 shoulders at 1.8x" for the replies ("" if the road has none)
local function RoadText(e)
	if not (e.shoulder and e.shoulderSquares and e.shoulderSquares > 0) then return "" end
	return string.format(" with %d shoulders at %.3gx", e.shoulder.w, e.shoulder.ratio)
end

local function TickDetour(e, frame)
	if e.settleUntil then
		if frame < e.settleUntil then return end
		e.settleUntil = nil
		if not DetourSpawn(e) then
			Reply(e.playerID, "detour: could not create the " .. e.phase .. " folk")
			e.folk = {}
			return Finish(e)
		end
		return
	end
	local f = e.cur
	local t = frame - e.phaseStart
	if f.id and Spring.ValidUnitID(f.id) then
		if t % SAMPLE == 0 then DetourSample(e, f) end
		local x, _, z = Spring.GetUnitPosition(f.id)
		if x and not f.arrived and math.sqrt((x - e.b[1]) ^ 2 + (z - e.b[2]) ^ 2) <= ARRIVED then
			DetourSample(e, f)
			f.arrived = t
		end
	elseif f.arrived == nil then
		f.arrived = false
	end
	if f.arrived == nil and t < TIMEOUT then return end

	e.results[e.phase] = f
	-- clean up this phase: the folk, and the road
	if f.id and Spring.ValidUnitID(f.id) then Spring.DestroyUnit(f.id, false, true) end
	if e.roadId then Paint.RemoveRoad(e.roadId) e.roadId = nil end
	if e.phase == "road" then
		if not DetourPhaseStart(e, "control") then
			Reply(e.playerID, "detour: could not create the control folk")
			e.folk = {}
			return Finish(e)
		end
		Reply(e.playerID, string.format("detour: road run done (%s frames); road removed, control folk walking the same line over bare ground", Fmt(f.arrived)))
		return
	end

	local r, c, g = e.results.road, e.results.control, e.geom
	local pct = function(x) return g.h > 0 and x.maxSide / g.h * 100 or 0 end
	local nearC = r.minToC <= NEAR_C
	local verdict = RoadPaint.DetourVerdict(nearC, pct(r), pct(c))
	Reply(e.playerID, string.format("detour over: with road arrived %s frames, bare-ground control %s frames (AB %.0f elmos, dog-leg %.0f = %.2f x, C offset %.0f)",
		Fmt(r.arrived), Fmt(c.arrived), g.len, g.path, g.path / g.len, g.h))
	Reply(e.playerID, string.format("  with road: max side drift towards C %.0f elmos = %.0f%% of the offset, max from AB %.0f, max from the dog-leg %.0f, closest to C %.0f (%s)",
		r.maxSide, pct(r), r.maxFromAB, r.maxFromPath, r.minToC, nearC and "within " .. NEAR_C .. ", on the road" or "never near the corner"))
	Reply(e.playerID, string.format("  control: max side drift %.0f elmos = %.0f%%, max from AB %.0f, closest to C %.0f; %d + %d samples every %d frames",
		c.maxSide, pct(c), c.maxFromAB, c.minToC, r.samples, c.samples, SAMPLE))
	local v = e.maxSpeed
	local ground = GroundMod() -- (a normalised world: bare ground is slower than 1.0 and the folk's maxSpeed is for the fastest road)
	local function When(dist, mod) -- in frames if the folk's speed is known, and always in units of AB at speed 1
		return string.format("%.2f L%s", dist / g.len / mod, v and string.format(" (%.0f frames)", RoadPaint.Frames(dist, v, mod * ground)) or "")
	end
	local sp = e.roadSpeed
	Reply(e.playerID, string.format("  expected: straight at 1.0 = %s; straight at %.1f = %s; dog-leg at 1.0 = %s; dog-leg at %.1f = %s (the road is %s than straight on bare ground if followed)",
		When(g.len, 1), sp, When(g.len, sp), When(g.path, 1), sp, When(g.path, sp), g.path / sp < g.len and "quicker" or "slower"))
	-- the gain: bare-ground time / road time, against what the road would give if the folk walked its length at its full speed
	local roadLen = e.straight and g.len or g.path
	local ideal = g.len / (roadLen / sp)
	local gain = (r.arrived and c.arrived and r.arrived > 0) and (c.arrived / r.arrived) or nil
	local frac = function(n) return r.samples > 0 and n / r.samples * 100 or 0 end
	Reply(e.playerID, string.format("  gain %s of ideal %.2fx (%s road %d wide%s, %s, folk %s footprint %s; realised/ideal %s; mean speed along the road %s of the nominal %.2f; the ideal is the CORE grade)",
		gain and string.format("%.2fx", gain) or "?", ideal, e.straight and "straight" or "dog-leg", e.width, RoadText(e), e.roadType == RoadPaint.ROAD_TYPE and "1.5x" or "2.5x",
		e.folkDef or FOLK, e.fp and (e.fp .. "") or "default",
		gain and string.format("%.2f", gain / ideal) or "?",
		(r.arrived and c.arrived and r.arrived > 0) and string.format("%.2f", (roadLen / r.arrived) / (g.len / c.arrived)) or "?", sp))
	Reply(e.playerID, string.format("  road coverage over %d samples: %.0f%% fully on the road, %.0f%% straddling its edge, %.0f%% off it (centre on the road %.0f%%; footprint half-width %d elmos%s)",
		r.samples, frac(r.onRoad), frac(r.straddle), frac(r.offRoad), frac(r.centreOn), e.half or 8, r.unknown > 0 and (", " .. r.unknown .. " unreadable reads") or ""))
	if e.shoulder and e.shoulderSquares and e.shoulderSquares > 0 then
		Reply(e.playerID, string.format("  crown: folk centre on the CORE %.0f%%, on the SHOULDER %.0f%%, off the road %.0f%% of %d samples; max drift from the AB line %.0f elmos (half the width %.0f; no shoulder: about half the width)",
			frac(r.centreCore), frac(r.centreShoulder), 100 - frac(r.centreOn), r.samples, r.maxFromAB, e.width / 2))
	end
	local text = {
		followed = "FOLLOWED THE ROAD (the pathfinder prefers faster ground)",
		straight = "WENT STRAIGHT (pathfinder ignores the speed bonus: roads only make walking faster, they do not attract folk; we would have to route folk along roads ourselves with waypoints)",
		partly = "PARTLY (cut corners)",
	}
	if e.straight then
		Reply(e.playerID, string.format("detour verdict: STRAIGHT ROAD (nothing to follow; the gain above is the speed on a road that is walked end to end, corners excluded: %s)",
			gain and gain / ideal >= 0.95 and "ALL of the ideal, so the shortfall on the dog-leg is the corner (H2)"
			or "short of the ideal, so the cause is not the corner: see the road coverage line (H1 footprint / H3 wobble) or acceleration (H4)"))
	else
		Reply(e.playerID, "detour verdict: " .. text[verdict])
	end
	Finish(e)
end

local function Tick(e, frame)
	if e.kind == "detour" then return TickDetour(e, frame) end
	local t = frame - e.start
	for _, f in ipairs(e.folk) do
		if f.id and Spring.ValidUnitID(f.id) then
			local _, _, _, speed = Spring.GetUnitVelocity(f.id)
			if speed and speed > f.peak then f.peak = speed end
			local along, side, toGoal = Progress(f)
			if along then
				if side > f.deviation then f.deviation = side end
				if not f.crossed and along >= (e.markAt or 0.5) then f.crossed = t end
				if not f.arrived and toGoal <= ARRIVED then f.arrived = t end
			end
		else
			f.arrived = f.arrived or false
		end
	end
	-- midwalk: the strip goes down when the test folk has walked 40%
	if e.kind == "midwalk" and not e.painted then
		local along = Progress(e.folk[1])
		if along and along >= 0.4 then
			local a, b = e.line.a, e.line.b
			local pts
			if e.mode == "across" then
				local px, pz = a[1] + (b[1] - a[1]) * 0.6, a[2] + (b[2] - a[2]) * 0.6
				local ox, oz = e.line.off[1] / APART * 30, e.line.off[2] / APART * 30
				pts = { { px - ox, pz - oz }, { px + ox, pz + oz } }
			else
				pts = { { a[1] + (b[1] - a[1]) * 0.5, a[2] + (b[2] - a[2]) * 0.5 }, { b[1], b[2] } }
			end
			local squares
			e.roadId, squares = Paint.AddRoad(pts, e.width, RoadPaint.ROAD_TYPE)
			e.painted = t
			Reply(e.playerID, string.format("midwalk: %s strip painted at +%d frames, %d squares, with the folk %.0f%% of the way", e.mode, t, squares, along * 100))
		end
	end

	local done = true
	for _, f in ipairs(e.folk) do
		if f.arrived == nil then done = false end
	end
	if not done and t < TIMEOUT then return end

	local test, other = e.folk[1], e.folk[2]
	if e.kind == "race" then
		local verdict, ratio = RoadPaint.Interpret(test.arrived or nil, other.arrived or nil)
		Reply(e.playerID, string.format("race over: strip folk %s frames, off-strip folk %s frames (%d elmos each, line %.0f,%.0f -> %.0f,%.0f, off by %d)",
			Fmt(test.arrived), Fmt(other.arrived), e.line.len, e.line.a[1], e.line.a[2], e.line.b[1], e.line.b[2], APART))
		Reply(e.playerID, string.format("  ratio strip/off = %s; maxSpeed %s; peak speeds seen %.2f vs %.2f; side deviations %.0f vs %.0f elmos -> %s",
			ratio and string.format("%.2f", ratio) or "?", tostring(e.maxSpeed), test.peak, other.peak, test.deviation, other.deviation,
			verdict == "reacted" and "THE STRIP SPEEDS FOLK UP" or (verdict == "ignored" and "NO SPEED CHANGE" or verdict)))
	else
		local legT = test.arrived and test.crossed and (test.arrived - test.crossed)
		local legC = other.arrived and other.crossed and (other.arrived - other.crossed)
		local verdict, ratio
		if e.mode == "along" then
			verdict, ratio = RoadPaint.Interpret(legT, legC)
		else -- a short crossing: judged on the speed it reached
			ratio = other.peak > 0 and test.peak / other.peak or nil
			verdict = ratio and (ratio >= 1.15 and "reacted" or (ratio <= 1.03 and "ignored" or "unclear")) or "no result"
		end
		Reply(e.playerID, string.format("midwalk (%s): test folk arrived %s, control %s; leg after 50%%: %s vs %s frames; peak speeds %.2f vs %.2f; side deviation %.0f vs %.0f elmos",
			e.mode, Fmt(test.arrived), Fmt(other.arrived), Fmt(legT), Fmt(legC), test.peak, other.peak, test.deviation, other.deviation))
		Reply(e.playerID, string.format("  %s = %s (%s). 'reacted': the folk already en route sped up on the strip; 'ignored': it walked as if nothing was painted.",
			e.mode == "along" and "leg ratio test/control" or "peak speed ratio test/control", ratio and string.format("%.2f", ratio) or "?", verdict:upper()))
		Reply(e.playerID, "  (a folk that kept straight on its old path and sped up: reacted to speed only; deviation shows whether it re-pathed)")
	end
	Finish(e)
end

local function Begin(playerID, kind, words, mode)
	if #active > 0 then return Reply(playerID, "an experiment is still running") end
	local line, note = ChooseLine(words)
	if not line then return Reply(playerID, note or "no level ground found: give x1 z1 x2 z2") end
	local a, b, off = line.a, line.b, line.off
	local e = { kind = kind, playerID = playerID, line = line, mode = mode, width = 24, start = Spring.GetGameFrame(), folk = {} }
	local test = NewFolk("test", a, b)
	local other = NewFolk("control", { a[1] + off[1], a[2] + off[2] }, { b[1] + off[1], b[2] + off[2] })
	if not (test and other) then
		if test then Spring.DestroyUnit(test.id, false, true) end
		if other then Spring.DestroyUnit(other.id, false, true) end
		return Reply(playerID, "could not create the folk")
	end
	e.folk = { test, other }
	e.maxSpeed = SpeedOf(test)
	if kind == "race" then
		local squares
		e.roadId, squares = Paint.AddRoad({ { a[1], a[2] }, { b[1], b[2] } }, e.width, RoadPaint.ROAD_TYPE)
		Reply(playerID, string.format("race: %d squares painted along (%.0f, %.0f) -> (%.0f, %.0f), %d elmos, type %d; a second folk walks the line %d elmos off. %s",
			squares, a[1], a[2], b[1], b[2], line.len, RoadPaint.ROAD_TYPE, APART, note or ""))
	else
		Reply(playerID, string.format("midwalk (%s): control folk walks %d elmos off the line, with nothing painted; the strip goes down when the test folk is 40%% along. %s",
			mode, APART, note or ""))
	end
	active[#active + 1] = e
end

commands.race = function(playerID, words) Begin(playerID, "race", words) end

commands.midwalk = function(playerID, words)
	local mode = "along"
	for _, w in ipairs(words) do if w == "across" then mode = "across" end end
	Begin(playerID, "midwalk", words, mode)
end

commands.detour = function(playerID, words)
	if #active > 0 then return Reply(playerID, "an experiment is still running") end
	local n, ratio, fast, norm, straight, width, fp = {}, 1.25, false, false, false, ROAD_WIDTH, nil
	local shoulder, shoulderRatio, shoulderw = false, nil, nil
	local usage = "usage: ind_road_detour [ratio=1.25 (1 < ratio <= 3)] [fast] [norm] [width=32 (16..128)] [fp=N (1.." .. FP_MAX .. ")] [straight] [shoulder[=R] (1 < R < the road's own ratio; default 1.8 fast, 1.25 track)] [shoulderw=N (8.." .. SHOULDER_W_MAX .. ", default " .. SHOULDER_W .. ")] [x z | x1 z1 x2 z2]"
	for i, w in ipairs(words) do
		if w == "fast" then fast = true end
		if w == "norm" then norm = true end
		if w == "straight" then straight = true end
		if w == "shoulder" then shoulder = true end
		local sr, sw = w:match("^shoulder=(.*)$"), w:match("^shoulderw=(.*)$")
		if sr then shoulder, shoulderRatio = true, tonumber(sr) or 0 end
		if sw then shoulder, shoulderw = true, tonumber(sw) or 0 end
		local r = w:match("^ratio=([%d%.]+)$") or (words[i - 1] == "ratio" and w)
		local wd, f = w:match("^width=(.*)$"), w:match("^fp=(.*)$")
		if sr or sw then -- (done above)
		elseif wd then width = tonumber(wd) or 0
		elseif f then fp = tonumber(f) or 0
		elseif r then ratio = tonumber(r) or ratio
		elseif tonumber(w) and words[i - 1] ~= "ratio" then n[#n + 1] = tonumber(w) end
	end
	if ratio <= 1 or ratio > 3 or width < 16 or width > 128 or (fp and (fp < 1 or fp > FP_MAX or fp ~= math.floor(fp))) then return Reply(playerID, usage) end
	local shoulderGrade
	if shoulder then
		local G = WorldGrades()
		shoulderGrade = G.SHOULDER_OF[fast and RoadPaint.ROAD_TYPE_FAST or RoadPaint.ROAD_TYPE]
		local core = G.BY_NAME[shoulderGrade.shoulderOf].ratio
		if shoulderRatio and (shoulderRatio ~= shoulderRatio or shoulderRatio <= 1 or shoulderRatio >= core) then
			return Reply(playerID, string.format("shoulder=%s: the shoulder's ratio must be above 1 and below the road's own %.2f. %s", tostring(shoulderRatio), core, usage))
		end
		if shoulderw and (shoulderw < 8 or shoulderw > SHOULDER_W_MAX or shoulderw ~= shoulderw) then return Reply(playerID, usage) end
	end
	local folkDef, half = nil, nil
	if fp then
		folkDef = "folk_test_fp" .. fp
		if not UnitDefNames[folkDef] then return Reply(playerID, "fp=" .. fp .. ": no unit " .. folkDef .. " (Units/SpikeFolk.lua is missing from the game files)") end
	end
	local ud = UnitDefNames[folkDef or FOLK]
	half = ud and ud.xsize and ud.xsize * 4 or 8 -- the footprint's half-width in elmos (xsize counts 8-elmo squares)
	local area, note = ChooseArea(n, ratio)
	if not area then return Reply(playerID, note) end
	local e = { kind = "detour", playerID = playerID, a = area.a, b = area.b, geom = area.geom, results = {}, folk = {}, start = Spring.GetGameFrame(),
		straight = straight, width = width, fp = fp, folkDef = folkDef, half = half }
	e.roadType = fast and RoadPaint.ROAD_TYPE_FAST or RoadPaint.ROAD_TYPE
	e.roadSpeed = RoadPaint.SPEEDS[e.roadType]
	local shoulderNote = ""
	if shoulder then
		local ok, grade = SetShoulderRatio(e.roadType, shoulderRatio)
		if not ok then return Reply(playerID, "shoulder: " .. tostring(grade) .. ". " .. usage) end
		e.shoulder = { type = grade.type, ratio = grade.ratio, w = shoulderw or SHOULDER_W }
		if RoadPaint.ShoulderWidth(width, e.shoulder.w, CellStep()) then
			shoulderNote = string.format(" Cross-section: core type %d, shoulders %d elmos wide type %d at %.3gx bare ground (engine speed %.3f).",
				e.roadType, e.shoulder.w, grade.type, grade.ratio, Normalised() and WorldGrades().Speed(grade.ratio) or grade.ratio)
		else
			shoulderNote = string.format(" SHOULDER NOT USED: width %d is too narrow for 2 x %d shoulders and a core of at least one %d-elmo cell (width >= %d): all core.",
				width, e.shoulder.w, CellStep(), 2 * e.shoulder.w + CellStep())
		end
	end
	local normNote = ""
	if norm and Normalised() then
		Reply(playerID, string.format("detour: the world is already normalised by world_roads.lua (bare ground %.3f, road %d at %.3f, no speed above 1.0), so `norm` is not needed and is ignored",
			GroundMod(), e.roadType, RoadPaint.GRADES.Speed(e.roadSpeed)))
		norm = false
	end
	if norm then
		local ground = Paint.ReadType(area.a[1], area.a[2])
		local gc = Paint.ReadType(area.geom.c[1], area.geom.c[2])
		local gb = Paint.ReadType(area.b[1], area.b[2])
		if type(ground) ~= "number" then return Reply(playerID, "norm: cannot read the ground type at A") end
		local r = { Spring.GetTerrainTypeData(ground) }
		local orig = { r[3], r[4], r[5], r[6] }
		local s = 1 / e.roadSpeed
		Spring.SetTerrainTypeData(ground, s, s, s, s)
		Spring.SetTerrainTypeData(e.roadType, 1, 1, 1, 1)
		if e.shoulder then local sh = e.shoulder.ratio / e.roadSpeed; Spring.SetTerrainTypeData(e.shoulder.type, sh, sh, sh, sh) end
		e.norm = { ground = ground, orig = (type(orig[1]) == "number") and orig or nil }
		normNote = string.format(" NORM: ground type %d (was %s) set to %.3f, road type %d set to 1.0, test folk x%.2f; ground at A/C/B is %s/%s/%s.",
			ground, orig[1] and string.format("%.2f", orig[1]) or "unknown", s, e.roadType, e.roadSpeed, tostring(ground), tostring(gc), tostring(gb))
	end
	if not DetourPhaseStart(e, "road") then
		NormOff(e)
		if e.shoulder then SetShoulderRatio(e.roadType, nil) end
		if e.roadId then Paint.RemoveRoad(e.roadId) end
		return Reply(playerID, "could not create the folk")
	end
	Reply(playerID, string.format("detour: ratio %.2f, pathfinder %s, anchor %s, road type %d (speed %s); AB %.0f elmos, dog-leg via C (%.0f, %.0f) %.0f elmos long, offset %.0f; road of %d squares (width %d%s) painted %s; folk %s (footprint half-width %d) ordered A -> B. Then the same with no road. %s%s",
		ratio, PathfinderText(), AnchorState(), e.roadType, tostring(e.roadSpeed), e.geom.len, e.geom.c[1], e.geom.c[2], e.geom.path, e.geom.h, e.squares, e.width, RoadText(e),
		straight and "STRAIGHT A-B (no dog-leg; C is only used to pick flat ground)" or "A-C-B", folkDef or FOLK, half, note or "", shoulderNote))
	if norm then Reply(playerID, "detour:" .. normNote) end
	Reply(playerID, string.format("detour: folk spawn %d frames after each change of the road (the pathfinders catch up with a typemap change over the next frames)", SETTLE))
	active[#active + 1] = e
end

-- the engine's side ---------------------------------------------------------------------------------

function gadget:GameFrame(frame)
	for i = #active, 1, -1 do
		if active[i] then Tick(active[i], frame) end
	end
end

function gadget:Initialize()
	local S = Spring
	local world = GG.Roads -- world_roads.lua's (layer 5, so it has run)
	if world and world.Paint then
		Paint = world.Paint
		ownPaint = false
		Spring.Echo(string.format("[industry] road spike: using world_roads.lua's painter; world %s", Normalised() and "normalised (no `norm` needed)" or "NOT normalised"))
	else
		-- LEGACY: no world gadget. Our own painter and the raw speeds (1.5, 2.5); no GG.Roads, so no roads in saves
		Paint = RoadPaint.New({
			GetGroundInfo = S.GetGroundInfo,
			GetTerrainTypeData = S.GetTerrainTypeData,
			SetMapSquareTerrainType = S.SetMapSquareTerrainType,
			SetTerrainTypeData = S.SetTerrainTypeData,
		})
		ownPaint = true
		if S.SetTerrainTypeData and S.GetGroundInfo and S.SetMapSquareTerrainType then
			Paint.DefineTypes()
			local step = Paint.DetectCell(Game.mapSizeX / 2, Game.mapSizeZ / 2)
			Spring.Echo(string.format("[industry] road spike: LEGACY (no world_roads.lua): raw speeds 1.5 / 2.5, typemap cell taken as %d elmos (%s of them read the road type)", step, tostring(Paint.cellRun)))
		else
			Spring.Echo("[industry] road spike: the terrain-type functions are missing here: it will not work")
		end
	end
	-- the heuristic anchor, as early as we can (see the header); road_anchor=0 as a modoption leaves it off, and so does a
	-- normalised world (road_anchor=1 puts it on there)
	if Paint.AnchorOn and S.SetMapSquareTerrainType and S.GetGroundInfo then
		anchorAt = ChooseAnchor()
		local opt = (S.GetModOptions() or {}).road_anchor
		if opt == "0" or opt == 0 then
			Spring.Echo("[industry] road spike: heuristic anchor left off by the road_anchor=0 modoption (ind_road_anchor on)")
		elseif Normalised() and not (opt == "1" or opt == 1) then
			Spring.Echo("[industry] road spike: heuristic anchor left off: the world is normalised (ind_road_anchor on to paint it)")
		else
			AnchorOn()
		end
	end
end

-- the typemap may have been rebuilt by now: paint the anchor again, if it is on (idempotent)
function gadget:GameStart()
	if Paint and Paint.GetAnchor() and Paint.GetAnchor().on then Paint.AnchorOn(anchorAt[1], anchorAt[2], RoadPaint.ROAD_TYPE_FAST) end
end

function gadget:Shutdown()
	-- a reload must not leave road squares behind (the engine keeps the typemap)
	-- (world_roads.lua restores the roads and the speeds, and owns GG.Roads; the anchor is ours)
	if Paint then
		if ownPaint then Paint.RestoreAll() end
		Paint.AnchorOff()
	end
end

function gadget:RecvLuaMsg(msg, playerID)
	if msg:sub(1, #PREFIX) ~= PREFIX then
		return
	end
	if not Spring.IsCheatingEnabled() then
		return Reply(playerID, "dev commands need /cheat")
	end
	local words = {}
	for word in msg:sub(#PREFIX + 1):gmatch("%S+") do
		words[#words + 1] = word
	end
	local name = table.remove(words, 1)
	local run = name and commands[name]
	if not run then
		return Reply(playerID, "unknown command " .. tostring(name))
	end
	run(playerID, words)
	return true
end

for _, name in ipairs(COMMANDS) do
	assert(commands[name], "road command without a function: " .. name)
end

else
--UNSYNCED

local function Forward(name)
	return function(_, _, words)
		local args = {}
		for i, word in ipairs(words or {}) do args[i] = word end
		Spring.SendLuaRulesMsg(PREFIX .. name .. " " .. table.concat(args, " "))
		return true
	end
end

function gadget:Initialize()
	for _, name in ipairs(COMMANDS) do
		gadgetHandler:AddChatAction("ind_road_" .. name, Forward(name), "Industry road spike (needs /cheat)")
	end
end

function gadget:Shutdown()
	for _, name in ipairs(COMMANDS) do
		gadgetHandler:RemoveChatAction("ind_road_" .. name)
	end
end

end
