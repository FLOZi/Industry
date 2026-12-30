function gadget:GetInfo()
	return {
		name = "Spike: roads",
		desc = "Phase 8 spike: does a painted terrain-type strip make folk walk faster? /luarules ind_road_probe, ind_road_paint, ind_road_clear, ind_road_race, ind_road_midwalk (need /cheat)",
		author = "Industry",
		date = "30 December 2026",
		license = "GNU GPL v2",
		layer = 200, -- after the others; it only acts when a command is typed
		enabled = true
	}
end

--------------------------------------------------------------------------------
-- A SPIKE, to be run in the engine by the user: nothing here counts as verified until it has been.
-- It does nothing until a command is typed, except to set the speeds of terrain types 200 and 201
-- (nothing on the map uses them) and to repaint saved roads after a load (GG.Roads, game_saveload.lua).
-- The logic is in LuaRules/Includes/roadpaint.lua; the tests are tests/test_roadpaint.lua.
--
--   /luarules ind_road_probe                  typemap cell size, the map's own types, the folk's movedef
--   /luarules ind_road_paint x1 z1 x2 z2 [width] [fast]   paint a strip (default width 24; fast: type 201)
--   /luarules ind_road_clear                  put every painted square back
--   /luarules ind_road_race [x1 z1 x2 z2]     two folk walk the same distance, one along a strip, one beside
--   /luarules ind_road_midwalk [along|across] [x1 z1 x2 z2]   a strip is painted in front of a folk
--                                             already walking, against a control folk
-- Replies go to chat and to the infolog ("[industry] road ...").
--------------------------------------------------------------------------------

local PREFIX = "industry_road "
local COMMANDS = {"probe", "paint", "clear", "race", "midwalk"}

if gadgetHandler:IsSyncedCode() then
--SYNCED

local RoadPaint = VFS.Include("LuaRules/Includes/roadpaint.lua", nil, VFS.ZIP)

local FOLK = "folk_male"
local WALK = 800        -- elmos each folk walks
local APART = 100       -- elmos between the strip's line and the other folk's
local ARRIVED = 24      -- elmos from the goal: there
local TIMEOUT = 12000   -- frames
local Paint             -- the RoadPaint object, made in Initialize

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
		.. " | 201 -> " .. Raw(Spring.GetTerrainTypeData(RoadPaint.ROAD_TYPE_FAST)) .. " (want 1.5 and 2.5 among them)")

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

local active = {} -- running experiments

local function Spawn(x, z)
	local id = Spring.CreateUnit(FOLK, x, Spring.GetGroundHeight(x, z), z, 0, 0)
	return id
end

local function Order(unitID, x, z)
	Spring.GiveOrderToUnit(unitID, CMD.MOVE, { x, Spring.GetGroundHeight(x, z), z }, {})
end

-- A folk of an experiment: raw unit, no State object. manager_workers, settlement and the others
-- key everything on State.GetByUnit(unitID) and ignore a unit without an object (their UnitDestroyed
-- handlers check `if object`), so raw units are safe and nothing counts them as residents.
local function NewFolk(label, from, goal)
	local id = Spawn(from[1], from[2])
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

local function Finish(e)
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

local function Tick(e, frame)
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

-- the engine's side ---------------------------------------------------------------------------------

function gadget:GameFrame(frame)
	for i = #active, 1, -1 do
		if active[i] then Tick(active[i], frame) end
	end
end

function gadget:Initialize()
	local S = Spring
	Paint = RoadPaint.New({
		GetGroundInfo = S.GetGroundInfo,
		GetTerrainTypeData = S.GetTerrainTypeData,
		SetMapSquareTerrainType = S.SetMapSquareTerrainType,
		SetTerrainTypeData = S.SetTerrainTypeData,
	})
	if S.SetTerrainTypeData and S.GetGroundInfo and S.SetMapSquareTerrainType then
		Paint.DefineTypes()
		local step = Paint.DetectCell(Game.mapSizeX / 2, Game.mapSizeZ / 2)
		Spring.Echo(string.format("[industry] road spike: typemap cell taken as %d elmos (%s of them read the road type)", step, tostring(Paint.cellRun)))
	else
		Spring.Echo("[industry] road spike: the terrain-type functions are missing here: it will not work")
	end
	-- for game_saveload.lua: the road polylines go in the save, and are painted again from it
	GG.Roads = {
		Serialize = function() return Paint.Serialize() end,
		Load = function(text) return Paint.Deserialize(text) end,
		Paint = Paint,
	}
end

function gadget:Shutdown()
	-- a reload must not leave road squares behind (the engine keeps the typemap)
	if Paint then Paint.RestoreAll() end
	GG.Roads = nil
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
