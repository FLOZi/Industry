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
--     0.6 and 1.0, in all four move classes,
--     and the SHOULDER grades the same way (202 = 1.8 x -> 0.72, the verge of the fast road; 203 = 1.25 x -> 0.5, of the track:
--     the outer cells of a road's cross-section, painted by roadpaint.lua AddRoad; never above their core, so FASTEST is unchanged);
--   * and the folk's maxVelocity is FASTEST x what it was (BaseClasses/Units/Folk.lua, from the same include), so
--     on bare ground they walk as they did, and on a road r x as fast as that.
-- The numbers come from LuaRules/Includes/roadgrades.lua, the one table. The logic is in LuaRules/Includes/roadpaint.lua
-- (NormaliseSpeeds), tested by tests/test_roadpaint.lua and tests/test_world_roads.lua.
--
-- It also owns GG.Roads for game_saveload.lua: Serialize / Load of the road polylines (the engine does not keep the
-- typemap), and Paint, the RoadPaint object that paints and restores squares. spike_roads.lua (the dev harness with
-- the /luarules ind_road_* commands) uses GG.Roads.Paint and does not make a GG.Roads of its own.
--
-- SELF-HEALING AFTER THE ENGINE'S OWN SAVE IS LOADED (hypothesis from the 31 Dec log, not yet confirmed by a fix run)
-- The terrain-type speeds and the typemap are the ENGINE's state, set from Lua. A quick-save and reload restarts the engine
-- process: the map's speeds and typemap are back at the map's, while the synced Lua state came back from the save's Lua
-- heap WITHOUT gadget:Initialize running again (no "Loaded SYNCED gadget" lines in the reloaded session, and game_saveload's
-- gadget:Save / gadget:Load printed nothing either). So folk (unit definition x FASTEST) walked 2.5 x too fast on bare
-- ground and roads gave no gain. Hence Check, below: on the first frame and every CHECK_EVERY frames it reads type 0 and the
-- grades (a few Lua calls), and
--   * if type 0's kbot speed reads as the UNSCALED map value (what we read x FASTEST), the engine lost it: log one WARNING,
--     NormaliseSpeeds again (the engine is at the map defaults, so it works as at the start; its `already` test looks at the
--     grades, which are lost too), take the new report as `report` (so Shutdown restores the right things), and repaint
--     everything the Paint object holds (Paint.Reapply). The roads live in Paint's Lua tables: if the heap kept them they come
--     back; if it did not, the log line says "0 squares" and the polylines would have to come from game_saveload's text;
--   * if only the grades are wrong, set the grades again (nothing is scaled again);
--   * if the typemap alone is lost (one painted square no longer reads its type), repaint;
--   * if type 0 reads as neither the scaled nor the unscaled value, somebody else changed it: say so once and touch nothing.
-- Scaling twice is impossible: types are only scaled when type 0 reads as unscaled, and then it reads as scaled. At most
-- MAX_HEALS heals are done and each WARNING is rate-limited, so a speed that something keeps resetting cannot spam the log.
--
-- THE PATHFINDER'S BOUND (hypothesis; HAPFS source not read here). HAPFS reads the map's fastest speed once, when the
-- path manager is built: after the map is loaded, before gadgets run, so with the map's own speeds (1.0 on Moro) in a new
-- game AND in a reloaded one. Lowering speeds afterwards only makes the bound looser (still an upper bound: the search stays
-- admissible, a little slower); raising was what failed in the spike. The new speeds are at most 1.0 = that bound, exactly
-- the order of events at a fresh start, which is the case that worked (control 1045 frames). Not confirmed for a mid-game
-- change: the engine should refresh its path caches for a typemap or terrain-data change (the spike saw them catch up over the
-- next frames), which the post-heal ind_road_detour run will show.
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
	if GG.Roads and report.ok then -- (a heal: the numbers other gadgets read)
		GG.Roads.Normalised, GG.Roads.Scale, GG.Roads.GroundSpeed, GG.Roads.Report = true, report.scale, report.ground, report
	end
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
	for _, g in ipairs(report.grades) do grades[#grades + 1] = string.format("%d %s %.2f x -> %.3f", g.type, g.name, g.ratio, g.speed) end
	if report.already then
		Log("speeds were already normalised (a Lua reload: the engine kept them), nothing changed; grades " .. table.concat(grades, ", "))
	else
		Log(string.format("normalised: every map type's speed x %.4f (1/%.1f; bare ground type 0 now %.3f), grades %s, all four move classes; the folk's walking speed is x %.1f in their unit definition. Highest speed now %.3f",
			report.scale, report.fastest, report.ground, table.concat(grades, ", "), report.fastest, report.maxAfter))
	end
end

-- SELF-HEALING (see the header) ---------------------------------------------------------------------------------

local CHECK_EVERY = 30     -- frames between checks (a second): 3 GetTerrainTypeData calls and one GetGroundInfo
local WARN_GAP = 900       -- frames between two warnings of the same kind
local MAX_HEALS = 5        -- then give up (and say so once)
local SPEED_EPS = 1e-4
local KBOT = 4             -- GetTerrainTypeData returns name, hardness, tank, kbot, hover, ship, receiveTracks

local checked = false      -- the first-frame check has been done
local heals = 0
local lastWarn = {}        -- kind -> frame
local gaveUp = false

local function Warn(kind, frame, text)
	if lastWarn[kind] and frame - lastWarn[kind] < WARN_GAP then return end
	lastWarn[kind] = frame
	Log(text)
end

local function KbotSpeed(index)
	local r = { api.GetTerrainTypeData(index) }
	return type(r[KBOT]) == "number" and r[KBOT] or nil
end

local function GradesRight()
	for _, g in ipairs(Grades.LIST) do
		local s = KbotSpeed(g.type)
		if not s or math.abs(s - Grades.Speed(g.ratio)) > SPEED_EPS then return false end
	end
	return true
end

-- Returns what it did: nil (nothing wrong), "speeds", "grades" or "typemap"
local function Check(frame)
	if not (api and Paint and report and report.ok) or Grades.FASTEST <= 1 then return nil end
	local ground = KbotSpeed(0)
	if not ground then return nil end
	if math.abs(ground - report.ground) <= SPEED_EPS then
		if not GradesRight() then
			if heals >= MAX_HEALS then return nil end
			heals = heals + 1
			Warn("grades", frame, "WARNING the road grades' speeds were lost (engine save loaded?): set again; bare ground is untouched, nothing scaled")
			for _, g in ipairs(Grades.LIST) do
				local s = Grades.Speed(g.ratio)
				api.SetTerrainTypeData(g.type, s, s, s, s)
			end
			Paint.Reapply()
			return "grades"
		end
		if Paint.Probe() == false then
			if heals >= MAX_HEALS then return nil end
			heals = heals + 1
			local n = Paint.Reapply()
			Warn("typemap", frame, string.format("WARNING the typemap lost the roads (engine save loaded?): %d squares painted again", n))
			return "typemap"
		end
		return nil
	end
	if math.abs(ground - report.ground * Grades.FASTEST) > SPEED_EPS then
		Warn("unexpected", frame, string.format("WARNING bare ground's speed reads %.4f: neither the normalised %.4f nor the map's %.4f; somebody else changed it, left alone",
			ground, report.ground, report.ground * Grades.FASTEST))
		return nil
	end
	-- the engine is at the map's speeds again: the process was restarted, the Lua state was not
	if heals >= MAX_HEALS then
		if not gaveUp then
			gaveUp = true
			Log(string.format("WARNING terrain speeds were lost %d times already: not normalising again", heals))
		end
		return nil
	end
	heals = heals + 1
	Warn("speeds", frame, "WARNING terrain speeds were lost (engine save loaded?): normalising again")
	Normalise()
	local roads, cells = 0, Paint.Count()
	for _ in pairs(Paint.roads) do roads = roads + 1 end
	local painted = Paint.Reapply()
	Log(string.format("healed: %d road(s) and %d painted squares held in Lua state, %d squares painted again%s", roads, cells, painted,
		cells == 0 and " (none held: if roads existed before the load, the Lua heap did not keep them)" or ""))
	return "speeds"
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
		Grades = Grades, -- THE grades table of this gadget: the spike changes a shoulder's ratio through it (Grades.SetRatio), so the heal follows
		Normalised = report and report.ok or false,
		Scale = report and report.ok and report.scale or 1,       -- what every terrain speed was multiplied by
		GroundSpeed = report and report.ok and report.ground or 1, -- bare ground's speed (type 0, kbot) now
		Report = report,
		Check = function() return Check(Spring.GetGameFrame()) end, -- (for tests and the dev console)
		Heals = function() return heals end,
	}
end

function gadget:GameFrame(frame)
	if not checked then
		checked = true
		Check(frame)
	elseif frame % CHECK_EVERY == 0 then
		Check(frame)
	end
end

function gadget:Shutdown()
	-- a reload must not leave road squares or scaled speeds behind (the engine keeps both)
	if Paint then Paint.RestoreAll() end
	if report and report.ok and not report.already and api then RoadPaint.RestoreSpeeds(api, report) end
	GG.Roads = nil
end
