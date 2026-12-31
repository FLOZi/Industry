function gadget:GetInfo()
	return {
		name = "World roads",
		desc = "Road speeds in the engine's terrain types, scaled so none is above 1.0 (the pathfinder then routes folk over roads); owns GG.Roads (the painted roads, saved and loaded by game_saveload.lua)",
		author = "Industry",
		date = "31 December 2026",
		license = "GNU GPL v2",
		layer = 5, -- before spike_roads.lua (200), which uses what is made here
		enabled = true
	}
end

--------------------------------------------------------------------------------
-- WHAT THIS DOES (none of it counts as verified in the engine until the user has run it; ROADMAP.md says what to look for)
--
-- Recoil's HAPFS pathfinder bounds its search with the map's fastest terrain speed, read ONCE, when the path
-- manager is built (before any gadget runs): 1.0 on Moro. A road faster than that is mostly ignored by path planning
-- (the spike, 31 Dec 2026: folk walked straight even at 2.5 x), and with every speed <= 1.0 they follow the road.
-- So at Initialize, before anything is painted, this gadget
--   * reads every terrain type of the map (0..255) and divides its speed by FASTEST (the fastest grade's ratio,
--     2.5): bare ground goes from 1.0 to 1 / 2.5 = 0.4, a type that is 0 stays 0, all relative speeds are kept;
--   * sets each road grade (roadgrades.lua: type 200 = 1.5 x bare ground, type 201 = 2.5 x) to ratio / FASTEST:
--     0.6 and 1.0, in all four move classes;
--   * and the folk's maxVelocity is FASTEST x what it was (BaseClasses/Units/Folk.lua, from the same include), so
--     on bare ground they walk as they did, and on a road r x as fast as that.
-- The numbers come from LuaRules/Includes/roadgrades.lua, the one table. The logic is in LuaRules/Includes/roadpaint.lua
-- (NormaliseSpeeds), tested by tests/test_roadpaint.lua and tests/test_world_roads.lua.
--
-- It also owns GG.Roads for game_saveload.lua: Serialize / Load of the road polylines (the engine does not keep the
-- typemap), and Paint, the RoadPaint object that paints and restores squares. spike_roads.lua (the dev harness with
-- the /luarules ind_road_* commands) uses GG.Roads.Paint and does not make a GG.Roads of its own.
--
-- Everything is logged with the prefix "[industry] roads:".
--------------------------------------------------------------------------------

if not gadgetHandler:IsSyncedCode() then
	return
end
--SYNCED

local RoadPaint = VFS.Include("LuaRules/Includes/roadpaint.lua", nil, VFS.ZIP)
local Grades = RoadPaint.GRADES

local api    -- the engine functions the painting and the scaling use
local Paint  -- the RoadPaint object
local report -- what NormaliseSpeeds found and did

local function Log(text)
	Spring.Echo("[industry] roads: " .. text)
end

local function Speeds(t)
	return string.format("%.3f/%.3f/%.3f/%.3f", t[1], t[2], t[3], t[4])
end

-- Is the pathfinder QTPFS? Only the mod option is known for sure: ModRules.lua in this repo sets pathFinderSystem = 0
-- (HAPFS) and does not read it, but a local edit might (the spike ran QTPFS that way). What the engine reports is
-- logged as it is: its numbering has not been checked here.
local function PathfinderWarnings()
	local opts = Spring.GetModOptions() or {}
	local engine = Game and Game.pathFinderSystem
	if engine == nil and Spring.GetGameRulesParam then engine = Spring.GetGameRulesParam("pathFinderSystem") end
	local q = opts.qtpfs
	if q ~= nil and q ~= "" and q ~= "0" and q ~= 0 and q ~= false then
		Log("WARNING pathfinder is QTPFS, roads will not attract folk (mod option qtpfs=" .. tostring(q) .. "; QTPFS did not follow roads even normalised, the 31 Dec spike): leave qtpfs unset for HAPFS")
	end
	return string.format("pathfinder: mod option qtpfs=%s, engine reports pathFinderSystem=%s", tostring(q), tostring(engine))
end

local function Normalise()
	report = RoadPaint.NormaliseSpeeds(api)
	if not report.ok then
		Log("WARNING could not read terrain type 0 (GetTerrainTypeData returned no speeds): speeds NOT normalised, roads will be ignored by path planning")
		return
	end
	Log(string.format("map terrain types: %d with a name or a speed other than 1 (of %d; %d unreadable); fastest of them before scaling: %.3f",
		#report.own, RoadPaint.MAX_TYPE + 1, #report.unreadable, report.maxBefore))
	for n, t in ipairs(report.own) do
		if n == 25 then Log(string.format("  ... and %d more map types, all scaled the same way", #report.own - 24)) end
		if n <= 24 then Log(string.format("  map type %d %q speeds tank/kbot/hover/ship %s -> %s", t.type, tostring(t.name), Speeds(t.before), report.already and "(already scaled)" or Speeds(t.after))) end
	end
	if #report.above > 0 then
		local list = {}
		for _, t in ipairs(report.above) do list[#list + 1] = string.format("%d %q %.3f", t.type, tostring(t.name), t.speed) end
		Log(string.format("WARNING %d map terrain type(s) were ABOVE 1.0 initially (%s): the pathfinder's bound is the map's real maximum %.3f, not 1.0. "
			.. "Everything is still scaled by 1/%.3f (the folk's unit definition assumes that), so no speed exceeds 1.0 now and the search stays admissible, but the bound is looser than it could be",
			#report.above, table.concat(list, "; "), report.maxBefore, report.fastest))
	end
	local grades = {}
	for _, g in ipairs(report.grades) do grades[#grades + 1] = string.format("%d %s %.1f x -> %.3f", g.type, g.name, g.ratio, g.speed) end
	if report.already then
		Log("speeds were already normalised (a Lua reload: the engine kept them), nothing changed; grades " .. table.concat(grades, ", "))
	else
		Log(string.format("normalised: every map type's speed x %.4f (1/%.1f; bare ground type 0 now %.3f), grades %s, all four move classes; the folk's walking speed is x %.1f in their unit definition. Highest speed now %.3f",
			report.scale, report.fastest, report.ground, table.concat(grades, ", "), report.fastest, report.maxAfter))
	end
end

function gadget:Initialize()
	local S = Spring
	api = {
		GetGroundInfo = S.GetGroundInfo,
		GetTerrainTypeData = S.GetTerrainTypeData,
		SetMapSquareTerrainType = S.SetMapSquareTerrainType,
		SetTerrainTypeData = S.SetTerrainTypeData,
	}
	local pathfinder = PathfinderWarnings()
	if not (S.GetTerrainTypeData and S.SetTerrainTypeData and S.GetGroundInfo and S.SetMapSquareTerrainType) then
		Log("WARNING the terrain-type functions are missing here: no roads, speeds not normalised")
		return
	end
	-- before anything is painted, and before anyone has walked
	Normalise()
	Paint = RoadPaint.New(api)
	local step = Paint.DetectCell(Game.mapSizeX / 2, Game.mapSizeZ / 2)
	Log(string.format("typemap cell taken as %d elmos (%s of them read the road type); %s", step, tostring(Paint.cellRun), pathfinder))

	GG.Roads = {
		Serialize = function() return Paint.Serialize() end, -- game_saveload.lua: the road polylines go in the save
		Load = function(text) return Paint.Deserialize(text) end, -- ... and are painted again from it
		Paint = Paint,
		Normalised = report and report.ok or false,
		Scale = report and report.ok and report.scale or 1,       -- what every terrain speed was multiplied by
		GroundSpeed = report and report.ok and report.ground or 1, -- bare ground's speed (type 0, kbot) now
		Report = report,
	}
end

function gadget:Shutdown()
	-- a reload must not leave road squares or scaled speeds behind (the engine keeps both)
	if Paint then Paint.RestoreAll() end
	if report and report.ok and not report.already and api then RoadPaint.RestoreSpeeds(api, report) end
	GG.Roads = nil
end
