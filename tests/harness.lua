-- A tiny stand-in for the Spring/Recoil engine, just enough to load the real gadgets
-- and run them for a few thousand frames. It is NOT the engine: it has no pathfinding,
-- no physics, and it moves units in straight lines. What it does reproduce is what the
-- state refactor cares about: unit IDs are handed out, freed on death and then REUSED,
-- callins fire in the order the engine fires them, and commands go through
-- AllowCommand / CommandFallback the way custom commands do.
--
-- Use:  local H = dofile("tests/harness.lua"); local world = H.New()
-- Run from the repository root.

local H = {}

local GADGETS = {
	"LuaRules/Gadgets/0_api_commands.lua",
	"LuaRules/Gadgets/api_building_mask.lua",
	"LuaRules/Gadgets/api_delay.lua",
	"LuaRules/Gadgets/api_goods.lua",
	"LuaRules/Gadgets/api_priorityQueue.lua",
	"LuaRules/Gadgets/api_state.lua",
	"LuaRules/Gadgets/cmd_deliver.lua",
	"LuaRules/Gadgets/cmd_remove.lua",
	"LuaRules/Gadgets/dev_commands.lua",
	"LuaRules/Gadgets/manager_workers.lua",
	"LuaRules/Gadgets/map_trees.lua",
	"LuaRules/Gadgets/world_geology.lua",
	"LuaRules/Gadgets/production.lua",
	"LuaRules/Gadgets/settlement.lua",
	"LuaRules/Gadgets/settlement_arrivals.lua",
	"LuaRules/Gadgets/settlement_milestones.lua",
	"LuaRules/Gadgets/game_setup.lua",
	"LuaRules/Gadgets/game_saveload.lua",
	"LuaRules/Gadgets/ui_goods_totals.lua",
	"LuaRules/Gadgets/ui_town_census.lua",
	"LuaRules/Gadgets/ui_town_name.lua",
	"LuaRules/Gadgets/production_areas.lua",
	"LuaRules/Gadgets/production_fields.lua",
	"LuaRules/Gadgets/production_sites.lua",
	"LuaRules/Gadgets/production_stations.lua",
	"LuaRules/Gadgets/production_woodland.lua",
	"LuaRules/Gadgets/production_works_bricks.lua",
	"LuaRules/Gadgets/world_roads.lua",
	"LuaRules/Gadgets/cmd_roads.lua",
	"LuaRules/Gadgets/spike_roads.lua",
}

local MOVE_SPEED = 8 -- elmos per frame

-- Runs a file with `env` as its global environment (Lua 5.1 and 5.2+)
local function RunFile(path, env)
	local chunk, err
	if setfenv then
		chunk, err = loadfile(path)
		if chunk then setfenv(chunk, env) end
	else
		chunk, err = loadfile(path, "t", env)
	end
	assert(chunk, err)
	return chunk()
end

-- The yard's walls, as they are in the game
function H.YardWalls()
	local file = assert(io.open("Units/Logistical.lua"))
	local text = file:read("a"); file:close()
	local walls = text:match("local YARD_WALLS = (.-)\n\nlocal")
	return assert((loadstring or load)("return " .. walls))()
end

function H.New(opts)
	opts = opts or {}
	local world = { frame = 0, log = {}, replies = {}, unsynced = {}, gadgets = {}, units = {} }

	-- Globals shared by every gadget (the engine's, plus GG)
	-- Synced Lua has no rawget/rawset (they would get around the SYNCED table proxy), so
	-- code relying on them must fail here as it does in the engine.
	local MISSING = { rawget = true, rawset = true }
	local G = setmetatable({}, { __index = function(_, k)
		if not MISSING[k] then return _G[k] end
	end })
	G._G = G
	G.GG = {}
	G.unpack = unpack or table.unpack
	G.loadstring = loadstring or load
	world.G = G

	local YARD_WALLS = H.YardWalls()
	-- Unit definitions ------------------------------------------------------------
	local defs = {
		{ name = "folk_male", xsize = 2, zsize = 2, customParams = { carryweight = tostring((opts.capacity or 10) * 5), names = "{{'Adam','Bert'},{'Smith','Jones'}}" } },
		-- spike-only folk of other footprints (Units/SpikeFolk.lua; xsize in 8-elmo squares)
		{ name = "folk_test_fp1", xsize = 2, zsize = 2, customParams = { carryweight = "50" } },
		{ name = "folk_test_fp2", xsize = 4, zsize = 4, customParams = { carryweight = "50" } },
		{ name = "folk_test_fp3", xsize = 6, zsize = 6, customParams = { carryweight = "50" } },
		{ name = "folk_female", xsize = 2, zsize = 2, customParams = { carryweight = tostring((opts.capacity or 10) * 5), names = "{{'Ada','Betsy'},{'Smith','Jones'}}" } },
		-- (its cart takes 3 loads in the game)
		{ name = "log_buildersyard", xsize = 14, zsize = 14, buildTime = 1, customParams = { object = "yard", walls = YARD_WALLS, cart = "2", keeps = "{bricks=100,timber=100}", stores = "{stone=500,bricks=500,timber=500}" } },
		{ name = "test", xsize = 4, zsize = 4, buildTime = opts.buildTime or 5, customParams = { object = "building", costs = "{bricks=10}" } },
		{ name = "mixedtest", xsize = 4, zsize = 4, buildTime = opts.buildTime or 5, customParams = { object = "building", costs = "{bricks=6,timber=5}" } },
		{ name = "mill", xsize = opts.realMill and 16 or 4, zsize = opts.realMill and 18 or 4, -- (opts.realMill: the windmill's real footprint, 128 x 144)
			 buildTime = opts.buildTime or 5, customParams = { object = "producer", costs = "{bricks=4}",
			stores = "{wheat=6,flour=6}", recipe = "{inputs={wheat=2},output='flour',amount=1,work=6}" } },
		-- only part of its footprint is solid, as the real windmill's
		{ name = "tailmill", xsize = 16, zsize = 18, buildTime = opts.buildTime or 5, customParams = { object = "producer", costs = "{bricks=4}",
			stores = "{wheat=6,flour=6}", recipe = "{inputs={wheat=2},output='flour',amount=1,work=6}", solid = "{x=0,z=40,size=64}" } },
		-- and one whose tail is pushed round, over ground that can be walked on (test_tailpole.lua)
		{ name = "pushmill", xsize = 16, zsize = 18, solidPart = { x = 0, z = 40, half = 32 }, buildTime = opts.buildTime or 5, customParams = { object = "producer", costs = "{bricks=4}",
			stores = "{wheat=6,flour=6}", recipe = "{inputs={wheat=2},output='flour',amount=1,work=6}", solid = "{x=0,z=40,size=64}",
			stations = "{{at='push_west',pose='push_west',called=true},{at='push_east',pose='push_east',called=true}}" } },
		{ name = "bakery", xsize = 4, zsize = 4, buildTime = opts.buildTime or 5, customParams = { object = "producer", costs = "{bricks=4}",
			stores = "{flour=6,bread=6}", recipe = "{inputs={flour=1},output='bread',amount=2,work=6}" } },
		-- (opts.fuel: homes and the bakehouse need a fire)
		{ name = "bakehouse", xsize = 10, zsize = 6, buildTime = opts.buildTime or 5, customParams = { object = "producer", costs = "{bricks=4}",
			maxworkers = opts.fuel and "3" or nil, fuellasts = opts.fuel and "2" or nil,
			stores = opts.fuel and ("{flour=6,bread=6,firewood=" .. (opts.bakehouseFirewood or 4) .. "}") or "{flour=6,bread=6}", recipe = "{inputs={flour=1},output='bread',amount=2,work=6}" } },
		{ name = "field_4", xsize = 4, zsize = 4, buildTime = opts.buildTime or 5, customParams = { object = "field", costs = "{bricks=4}", stores = "{wheat=16}" } },
		{ name = "warehouse", xsize = 5, zsize = 4, buildTime = opts.buildTime or 5, customParams = { object = "warehouse", costs = "{bricks=4}",
			stores = "{bricks=100,timber=100,logs=100,wheat=100,flour=100,bread=100,firewood=100}" } },
		{ name = "field_gate", xsize = 6, zsize = 6, walkable = true, buildTime = opts.buildTime or 5, customParams = { object = "postfield", costs = "{timber=2}" } },
		{ name = "milestone", xsize = 2, zsize = 2, walkable = true, buildTime = 10, customParams = { object = "milestone", names = "{{'Wake','Oul','Castle','Dews','Den','Hudders'},{'field','ton','ford','den','ley','stone'}}" } },
		{ name = "field_post", xsize = 2, zsize = 2, buildingMask = 0, buildTime = opts.buildTime or 5, customParams = { object = "fieldpost", partof = "field_gate", costs = "{timber=1}" } },
		{ name = "cottage", xsize = 12, zsize = 8, buildTime = opts.buildTime or 5, customParams = { object = "home", costs = "{bricks=4}",
			residents = tostring(opts.residents or 2), stores = opts.fuel and "{bread=6,firewood=4}" or "{bread=6}" } },
		-- a windmill is an anchor: its parts are in its build menu (see production_sites.lua)
		{ name = "anchormill", xsize = 4, zsize = 4, buildTime = opts.buildTime or 5, customParams = { object = "producer", reserve = "1", costs = "{bricks=4}",
			stores = "{wheat=6,flour=6}", recipe = "{inputs={wheat=2},output='flour',amount=1,work=6}" } },
		{ name = "mill_shed", xsize = 2, zsize = 2, buildTime = opts.buildTime or 5, customParams = { object = "sitepart", partof = "anchormill", within = "12", max = "2", costs = "{bricks=2}" } },
		{ name = "mill_beam", xsize = 6, zsize = 2, buildTime = opts.buildTime or 5, customParams = { object = "sitepart", partof = "anchormill", within = "12", touches = "true", costs = "{bricks=2}" } },
		{ name = "woodmans_shelter", xsize = 6, zsize = 6, buildTime = opts.buildTime or 5, customParams = { object = "coppice", areas = "3", costs = "{timber=2}", stores = "{logs=8,firewood=8}" } },
		{ name = "coppice_marker", xsize = 2, zsize = 2, walkable = true, buildingMask = 0, buildTime = 0, customParams = { object = "coppicemarker", partof = "woodmans_shelter", within = "40", nobuild = "true" } },
		{ name = "log_stack", xsize = 6, zsize = 6, buildingMask = 0, buildTime = opts.buildTime or 5, customParams = { object = "storepart", partof = "woodmans_shelter", within = "12", max = "1", costs = "{timber=1}", stores = "{logs=12}" } },
		{ name = "wood_store", xsize = 6, zsize = 6, buildingMask = 0, buildTime = opts.buildTime or 5, customParams = { object = "storepart", partof = "woodmans_shelter", within = "12", max = "1", costs = "{timber=2}", stores = "{firewood=24}" } },
		{ name = "drying_shed", xsize = 6, zsize = 6, buildingMask = 0, buildTime = opts.buildTime or 5, customParams = { object = "storepart", partof = "woodmans_shelter", within = "12", max = "1", costs = "{timber=2}", stores = "{timber=12}" } },
		{ name = "saw_pit", xsize = 6, zsize = 6, buildingMask = 0, buildTime = opts.buildTime or 5, customParams = { object = "workpart", partof = "woodmans_shelter", within = "12", max = "2", costs = "{timber=1}",
			stores = "{logs=4,timber=6}", recipe = "{inputs={logs=1},output='timber',amount=1,work=6}", maxworkers = "3",
			stations = "{{at='sawyer',pose='saw'},{at='pitman',pose='pit'}}" } },
		{ name = "brick_press", xsize = 6, zsize = 6, buildTime = opts.buildTime or 5, customParams = { object = "brickpress", areas = "2", geology = "clay", geologyreach = "40", maxworkers = "5", costs = "{timber=2}",
			stations = "{{at='moulder',pose='mould'},{at='presser',pose='lever'},{at='pugman',pose='push_west'}}",
			stores = "{clay=10,formedbricks=20}", recipe = "{inputs={clay=1},output='formedbricks',amount=2,work=30}" } },
		{ name = "clay_marker", xsize = 2, zsize = 2, walkable = true, buildingMask = 0, buildTime = 0, customParams = { object = "claymarker", partof = "brick_press", within = "40", nobuild = "true" } },
		{ name = "quarry", xsize = 12, zsize = 8, buildTime = opts.buildTime or 5, customParams = { object = "quarry", areas = "2", geology = "stone", geologyreach = "40", maxworkers = "4", costs = "{timber=2}", stores = "{stone=40}" } },
		{ name = "quarry_marker", xsize = 2, zsize = 2, walkable = true, buildingMask = 0, buildTime = 0, customParams = { object = "quarrymarker", partof = "quarry", within = "40", nobuild = "true" } },
		{ name = "drying_yard", xsize = 6, zsize = 6, buildingMask = 0, buildTime = opts.buildTime or 5, customParams = { object = "dryingyard", partof = "brick_press", within = "16", max = "3", costs = "{timber=2}",
			stores = "{formedbricks=40}", dries = "{input='formedbricks',output='driedbricks',ticks=60}" } },
		{ name = "brick_kiln", xsize = 8, zsize = 8, buildingMask = 0, buildTime = opts.buildTime or 5, customParams = { object = "clamp", partof = "brick_press", within = "16", max = "2", maxworkers = "3", costs = "{bricks=2,timber=2}",
			stores = "{driedbricks=40,firewood=16,bricks=78}", recipe = "{inputs={driedbricks=40},output='bricks',amount=39,work=40,burns=8}" } },
		{ name = "clamp", xsize = 6, zsize = 6, buildingMask = 0, buildTime = opts.buildTime or 5, customParams = { object = "clamp", partof = "brick_press", within = "16", max = "2", maxworkers = "2", costs = "{timber=2}",
			stores = "{driedbricks=20,firewood=12,bricks=36}", recipe = "{inputs={driedbricks=20},output='bricks',amount=18,work=60,burns=6}" } },
		{ name = "mill_wheel", xsize = 4, zsize = 4, minWaterDepth = 5, maxWaterDepth = 40, buildTime = opts.buildTime or 5, customParams = { object = "sitepart", partof = "anchormill", within = "12", costs = "{bricks=2}" } },
		-- sites of other sizes, for how many builders each gets (test_yardcrew.lua)
		{ name = "bigsite", xsize = 18, zsize = 18, buildTime = 600, customParams = { object = "building", costs = "{bricks=4}" } },
		{ name = "crewsite", xsize = 4, zsize = 4, buildTime = 600, customParams = { object = "building", costs = "{bricks=4}", maxBuilders = "3" } },
		{ name = "bigtest", xsize = 4, zsize = 4, buildTime = opts.buildTime or 5, customParams = { object = "building", costs = "{bricks=25}" } },
	}
	G.UnitDefs, G.UnitDefNames = {}, {}
	for i, d in ipairs(defs) do
		d.id = i
		G.UnitDefs[i] = d
		G.UnitDefNames[d.name] = d
	end
	world.def = G.UnitDefNames

	-- Spring ----------------------------------------------------------------------
	local units, freeIDs, nextID = world.units, {}, 1
	local function newUnitID()
		if #freeIDs > 0 then
			table.sort(freeIDs)
			return table.remove(freeIDs, 1) -- lowest free ID first: reuse is the common case
		end
		nextID = nextID + 1
		return nextID - 1
	end

	local function callAll(name, ...)
		for _, g in ipairs(world.gadgets) do
			if g.gadget[name] then g.gadget[name](g.gadget, ...) end
		end
	end
	world.callAll = callAll

	local S = {}
	G.Spring = S
	S.Echo = function(...)
		local parts = {}
		for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
		world.log[#world.log + 1] = table.concat(parts, " ")
		if opts.verbose then print(world.log[#world.log]) end
	end
	S.GetModOptions = function() -- tests default to the bare yard; opts.modOptions adds more (strings, as the engine gives them)
		local o = { start = opts.start or "yard" }
		for k, v in pairs(opts.modOptions or {}) do o[k] = v end
		return o
	end
	local startPos = opts.startPos or { 1000, 1000 }
	S.GetTeamStartPosition = function() return startPos[1], 0, startPos[2] end
	S.GetUnitsInCylinder = function() return {} end
	S.GetUnitVelocity = function() return 0, 0, 0, 0 end
	S.GetGameFrame = function() return world.frame end
	S.CreateUnit = function(defName, x, y, z, facing, team, build)
		local d = G.UnitDefNames[defName]
		assert(d, "no such unit def " .. tostring(defName))
		if opts.maxUnits then -- the engine refuses units over the team's limit
			local n = 0
			for _ in pairs(units) do n = n + 1 end
			if n >= opts.maxUnits then return nil end
		end
		local id = newUnitID()
		units[id] = { id = id, defID = d.id, def = d, team = team or 0, x = x, y = y or 0, z = z, facing = facing or 0, building = build or world.createAsSite }
		callAll("UnitCreated", id, d.id, team or 0)
		if not build then callAll("UnitFinished", id, d.id, team or 0) end
		return id
	end
	S.DestroyUnit = function(id)
		local u = units[id]
		if not u then return end
		callAll("UnitDestroyed", id, u.defID, u.team)
		units[id] = nil
		freeIDs[#freeIDs + 1] = id
	end
	-- an attached unit is where its piece is (here: at the middle of the building, unless world.PiecePos says where:
	-- (unitID, piece) -> x, y, z), and can't walk
	S.GetUnitPieceMap = function() return { sawyer = 11, pitman = 12, push_west = 13, push_east = 14, moulder = 15, presser = 16, pugman = 17 } end
	S.GetUnitPiecePosDir = function(id, piece) return world.PiecePos(id, piece) end
	local function Hold(u)
		if world.PiecePos and units[u.on] then u.x, u.y, u.z = world.PiecePos(u.on, u.piece) end
	end
	S.UnitAttach = function(id, passenger, piece)
		local u, b = assert(units[passenger]), assert(units[id])
		assert(piece, "no such piece")
		u.on, u.piece, u.x, u.y, u.z, u.goal = id, piece, b.x, -9, b.z, nil
		Hold(u)
	end
	S.UnitDetach = function(id) assert(units[id]); units[id].on, units[id].piece = nil, nil end
	S.GetUnitTransporter = function(id) return units[id] and units[id].on end
	-- (nil: as it is, as in the engine)
	S.SetUnitBlocking = function(id, blocking, solid)
		if solid ~= nil then units[id].passable = not solid end
		if blocking ~= nil then units[id].offMap = not blocking or units[id].passable end
	end
	S.GetUnitsInRectangle = function(x1, z1, x2, z2)
		local list = {}
		for id, u in pairs(units) do if u.x >= x1 and u.x <= x2 and u.z >= z1 and u.z <= z2 then list[#list + 1] = id end end
		table.sort(list); return list
	end
	S.SetUnitPosition = function(id, x, z)
		assert(not units[id].on, "it would be put back on its piece")
		units[id].x, units[id].y, units[id].z = x, 0, z
	end
	S.ValidUnitID = function(id) return units[id] ~= nil end
	S.GetUnitIsDead = function(id) return units[id] == nil end
	S.GetUnitBuildFacing = function(id) return units[id] and units[id].facing end
	S.GetUnitDefID = function(id) return units[id] and units[id].defID end
	S.GetUnitPosition = function(id)
		local u = units[id]
		if u then return u.x, u.y, u.z end
	end
	S.GetUnitSeparation = function(a, b)
		local ua, ub = units[a], units[b]
		return math.sqrt((ua.x - ub.x) ^ 2 + (ua.z - ub.z) ^ 2)
	end
	S.GetAllUnits = function()
		local ids = {}
		for id in pairs(units) do ids[#ids + 1] = id end
		table.sort(ids)
		return ids
	end
	S.SetUnitTooltip = function(id, text) units[id].tooltip = text end
	S.GetUnitRulesParam = function(id, name) return units[id] and (units[id].rulesParams or {})[name] end
	S.SetUnitRulesParam = function(id, name, value)
		units[id].rulesParams = units[id].rulesParams or {}
		units[id].rulesParams[name] = value
	end
	S.GetTeamMaxUnits = function() return opts.maxUnits or 32000 end
	S.GetTeamUnitCount = function()
		local n = 0
		for _ in pairs(units) do n = n + 1 end
		return n
	end
	S.SetUnitHealth = function(id, t)
		units[id].health = t
		if t.build and t.build >= 1 then units[id].building = nil end -- which finishes a site
	end
	S.RemoveObjectDecal = function(id) assert(units[id]).noPlate = true end -- the engine's ground plate
	S.AddObjectDecal = function(id) assert(units[id]).noPlate = nil end
	S.GetUnitIsBeingBuilt = function(id) return units[id] and units[id].building and true or false end
	-- opts.stopShort: units end their move that far outside the radius asked for, as the engine can
	S.SetUnitMoveGoal = function(id, x, y, z, radius) world.moveGoals = (world.moveGoals or 0) + 1; units[id].goal = { x = x, z = z, radius = radius + (opts.stopShort or 0) } end
	-- world.heights["x z"]: what the ground has been changed to there, every 8 elmos. (In between: as at the nearest)
	world.heights = {}
	local ground = opts.groundHeight or function() return 0 end
	S.SetHeightMapFunc = function(fn, ...) world.inHeightMapFunc = true; fn(...); world.inHeightMapFunc = false end
	S.SetHeightMap = function(x, z, y)
		assert(world.inHeightMapFunc and x % 8 == 0 and z % 8 == 0, "SetHeightMap")
		world.heights[string.format("%d %d", x, z)] = y ~= ground(x, z) and y or nil
	end
	S.GetGroundHeight = function(x, z)
		return next(world.heights) and world.heights[string.format("%d %d", math.floor(x / 8 + 0.5) * 8, math.floor(z / 8 + 0.5) * 8)] or ground(x, z)
	end -- (opts.groundHeight(x, z): a test can make slopes and mounds)
	-- as CGameHelper::Pos2BuildPos: a 16-elmo grid, half a step over for an odd footprint
	S.Pos2BuildPos = function(defID, x, y, z, facing)
		local ud = G.UnitDefs[defID]
		local xs, zs = ud.xsize, ud.zsize
		if (facing or 0) % 2 == 1 then xs, zs = zs, xs end
		local function snap(v, size)
			if size % 4 >= 2 then return math.floor(v / 16) * 16 + 8 end
			return math.floor((v + 8) / 16) * 16
		end
		return snap(x, xs), 0, snap(z, zs)
	end
	S.GetGroundOrigHeight = ground
	S.GetGroundNormal = opts.groundNormal or function() return 0, 1, 0, 0 end -- (opts.groundNormal(x, z): a test can make hills)
	S.GetGroundBlocked = function() return false end
	-- world.features[id] = {x, z, blocking, def}; put them there yourself
	world.features = {}
	G.FeatureDefs = { { name = "treetype0", xsize = 2, zsize = 2 }, { name = "rock", xsize = 6, zsize = 4 } }
	G.FeatureDefNames = { treetype0 = { id = 1 }, rock = { id = 2 } }
	for name, fd in pairs(RunFile("Features/Trees.lua", setmetatable({ VFS = { Include = dofile } }, { __index = _G }))) do
		local id = #G.FeatureDefs + 1
		G.FeatureDefs[id] = { name = name, xsize = 2, zsize = 2, blocking = fd.blocking }
		G.FeatureDefNames[name] = { id = id }
	end
	for name, fd in pairs(dofile("Features/Fences.lua")) do
		local id = #G.FeatureDefs + 1
		G.FeatureDefs[id] = { name = name, xsize = 2, zsize = 2, customParams = { fence = tostring(fd.customParams.fence) } }
		G.FeatureDefNames[name] = { id = id }
	end
	for name, fd in pairs(dofile("Features/Walls.lua")) do
		local id = #G.FeatureDefs + 1
		G.FeatureDefs[id] = { name = name, xsize = 2, zsize = 2, customParams = { walls = tostring(fd.customParams.walls) }, blocks = fd.blocking }
		G.FeatureDefNames[name] = { id = id }
	end
	local nextFeature = 10000
	S.CreateFeature = function(name, x, y, z, heading, team)
		assert(G.FeatureDefNames[name], "no such feature def " .. tostring(name))
		assert(heading >= -32768 and heading <= 32767 and team == -1)
		nextFeature = nextFeature + 1
		world.features[nextFeature] = { x = x, y = y, z = z, heading = heading, blocking = G.FeatureDefs[G.FeatureDefNames[name].id].blocks or false, def = G.FeatureDefNames[name].id }
		return nextFeature
	end
	-- the features that are not part of the yard's walls
	world.Unwalled = function()
		local list = {}
		for id, f in pairs(world.features) do if G.FeatureDefs[f.def].name ~= "wall_block" then list[id] = f end end
		return list
	end
	world.UnwalledMasks = function()
		local list = {}
		for key, mask in pairs(world.masks) do
			local x, z = key:match("^(%-?%d+),(%-?%d+)$")
			if not G.GG.BuildingMask.BarredBy(tonumber(x), tonumber(z), "walls ") then list[key] = mask end
		end
		return list
	end
	S.DestroyFeature = function(id) assert(world.features[id]); world.features[id] = nil end
	S.GetFeatureHeading = function(id) return world.features[id].heading or 0 end
	S.ValidFeatureID = function(id) return world.features[id] ~= nil end
	S.SetFeatureHeadingAndUpDir = function(id, heading, x, y, z)
		assert(math.abs(x * x + y * y + z * z - 1) < 0.001)
		world.features[id].heading, world.features[id].up = heading, { x, y, z }
	end
	S.GetAllFeatures = function()
		local ids = {}
		for id in pairs(world.features) do ids[#ids + 1] = id end
		table.sort(ids)
		return ids
	end
	S.GetHeadingFromVector = function(x, z) return math.floor((math.atan2 or math.atan)(x, z) * 32767 / math.pi) end
	S.GetPlayerInfo = function(id) return "player", true, false end
	S.GetFeaturesInRectangle = function(x1, z1, x2, z2)
		local ids = {}
		for id, f in pairs(world.features) do
			if f.x >= x1 and f.x <= x2 and f.z >= z1 and f.z <= z2 then ids[#ids + 1] = id end
		end
		table.sort(ids)
		return ids
	end
	S.GetFeatureBlocking = function(id) return world.features[id].blocking end
	S.GetFeatureDefID = function(id) return world.features[id].def end
	S.GetFeaturePosition = function(id) return world.features[id].x, 0, world.features[id].z end
	world.masks = {} -- masks["x,z"], by 16-elmo square; 1 unless set
	S.SetSquareBuildingMask = function(x, z, mask)
		assert(x >= 0 and z >= 0 and x < (opts.mapSize or 8192) / 16 and z < (opts.mapSize or 8192) / 16, "square is off the map")
		world.masks[("%d,%d"):format(x, z)] = mask
	end
	-- only the building mask, not slope or what is in the way. 0: blocked, 2: open
	S.TestBuildOrder = function(defID, x, y, z, facing)
		local ud = G.UnitDefs[defID]
		local w, h = ud.xsize / 2, ud.zsize / 2
		if facing % 2 == 1 then w, h = h, w end
		for ix = math.floor((x - w * 8) / 16 + 0.5), math.floor((x + w * 8) / 16 + 0.5) - 1 do
			for iz = math.floor((z - h * 8) / 16 + 0.5), math.floor((z + h * 8) / 16 + 0.5) - 1 do
				local mask = world.masks[("%d,%d"):format(ix, iz)] or 1
				if (ud.buildingMask or 1) == 1 and mask % 2 == 0 then return 0 end
			end
		end
		return 2
	end
	S.TestMoveOrder = opts.testMoveOrder or function() return true end -- (opts.testMoveOrder(defID, x, y, z): a test can make ground unwalkable)
	-- Typemap, as far as the road spike needs: cells of 8 elmos, type 0 unless set. world.terrain[iz*4096+ix] = type;
	-- world.terrainSpeeds[type] = {tank, kbot, hover, ship}. GetGroundInfo returns the index first, then the name
	-- (as newer engines do); opts.groundInfoOrder = "last" gives it Zero-K's way round (name, ..., index) and
	-- "name" the old one (name, ..., receiveTracks: no index).
	world.terrainCell = opts.terrainCell -- (opts.terrainCell = 16: the typemap cell, set before the gadgets start; nil: 8)
	world.terrain, world.terrainSpeeds = {}, { [0] = { 1, 1, 1, 1 }, [1] = { 1, 1, 1, 1 } }
	for i, v in pairs(opts.terrainSpeeds or {}) do world.terrainSpeeds[i] = v end -- (the map's own types, before the gadgets' Initialize)
	local function cell(x, z) local c = world.terrainCell or 8 return math.floor(z / c) * 4096 + math.floor(x / c) end
	S.SetMapSquareTerrainType = function(x, z, t)
		local k = cell(x, z)
		local old = world.terrain[k] or 0
		world.terrain[k] = t
		return old
	end
	S.SetTerrainTypeData = function(i, tank, kbot, hover, ship) world.terrainSpeeds[i] = { tank, kbot, hover, ship } end
	S.GetTerrainTypeData = function(i)
		local sp = world.terrainSpeeds[i] or { 1, 1, 1, 1 }
		return "type" .. i, 0.5, sp[1], sp[2], sp[3], sp[4], true
	end
	S.GetGroundInfo = function(x, z)
		local t = world.terrain[cell(x, z)] or 0
		local order = opts.groundInfoOrder
		if order == "last" then return "type" .. t, 0, 0.5, 1, 1, 1, 1, true, t end
		if order == "name" then return "type" .. t, 0, 0.5, 1, 1, 1, 1, true end
		return t, "type" .. t, 0, 0.5, 1, 1, 1, 1, true
	end
	G.Game = { mapSizeX = opts.mapSize or 8192, mapSizeZ = opts.mapSize or 8192, mapName = opts.mapName or "Test Map" }
	G.CMD = G.CMD or { STOP = 0, MOVE = 10 }
	S.InsertUnitCmdDesc = function() end
	S.FindUnitCmdDesc = function() return nil end
	world.markers = {}
	S.MarkerAddLine = function(...)
		world.markerLines = (world.markerLines or 0) + 1
		world.markers[world.markerLines] = { ... }
	end
	G.CMDTYPE = { ICON_UNIT = 15 }
	S.IsCheatingEnabled = function() return world.cheats ~= false end
	S.SendMessageToPlayer = function(_, text) world.replies[#world.replies + 1] = text end
	S.SetCustomCommandDrawData = function() end
	S.SetGameRulesParam = function(name, value) world.gameRules = world.gameRules or {}; world.gameRules[name] = value end
	-- walking speed, as far as hunger is concerned: units start at 1.6 and it can be changed
	S.GetUnitMoveTypeData = function(id) return units[id] and { maxSpeed = units[id].maxSpeed or (opts.moveSpeed and opts.moveSpeed * 30) or 1.6 } end
	S.MoveCtrl = { SetRotation = function() end, SetRotationVelocity = function() end,
		SetGroundMoveTypeData = function(id, key, value) if units[id] and key == "maxSpeed" then units[id].maxSpeed = value end end }
	-- world.scripts[unitID] = the environment of its script, for tests that run some
	world.scripts = {}
	S.UnitScript = {
		GetScriptEnv = function(id) return world.scripts[id] end,
		CallAsUnit = function(id, fn, ...) if world.scripts[id] then return fn(...) end end,
	}
	S.GiveOrderToUnit = function(id, cmdID, params, options)
		local u = units[id]
		if not u then return false end
		if cmdID == G.CMD.STOP then u.order, u.goal = nil, nil return true end
		params = { G.unpack(params or {}) }
		-- The engine may drop a unit-target custom command that has more than one parameter
		-- (it checks the count for that command type), without calling AllowCommand and
		-- while saying true. Assume it does, so nothing may rely on extra parameters.
		if cmdID >= 1000 and #params > 1 and not opts.looseParams then
			return true
		end
		for _, g in ipairs(world.gadgets) do
			local allow = g.gadget.AllowCommand
			if allow and not allow(g.gadget, id, u.defID, u.team, cmdID, params, options or {}) then
				-- opts.lenient: an engine that does not report refusals (we can't be sure
				-- that Spring does), so nothing may depend on this return value
				return opts.lenient and true or false
			end
		end
		u.order = { cmdID = cmdID, params = params }
		return true
	end
	G.SendToUnsynced = function(...) world.unsynced[#world.unsynced + 1] = { ... } end
	G.Script = {}
	G.VFS = {
		ZIP = 1,
		Include = function(path, env)
			if opts.files and opts.files[path] then return opts.files[path] end -- (opts.files = { [path] = what it returns })
			return RunFile(path, env or G)
		end,
		FileExists = function(path)
			if opts.files and opts.files[path] then return true end
			local file = io.open(path)
			if file then file:close() end
			return file ~= nil
		end,
	}

	-- Gadget handler ----------------------------------------------------------------
	G.gadgetHandler = {
		IsSyncedCode = function() return true end,
		RegisterCMDID = function() end,
		AddSyncAction = function() end,
	}

	-- Load the shared includes the way LuaRules/main.lua does, then the gadgets
	RunFile("LuaRules/Includes/utilities.lua", G)
	for _, path in ipairs(GADGETS) do
	  if not (opts.without and opts.without[path]) then -- (opts.without = { [path] = true }: that gadget is not loaded)
		local env = setmetatable({ gadget = {} }, { __index = G })
		RunFile(path, env)
		local info = env.gadget:GetInfo()
		world.gadgets[#world.gadgets + 1] = { path = path, gadget = env.gadget, layer = info.layer or 0 }
	  end
	end
	-- callins run in layer order (stable on load order); loading stays in file order
	local loadOrder = {}
	for i, g in ipairs(world.gadgets) do loadOrder[g] = i end
	table.sort(world.gadgets, function(a, b)
		if a.layer ~= b.layer then return a.layer < b.layer end
		return loadOrder[a] < loadOrder[b]
	end)
	callAll("Initialize")

	-- Simulation ----------------------------------------------------------------------
	-- Buildings block movement: a unit cannot step into another building's footprint
	-- (it can leave one it already stands in), so it stops at the edge, as in the engine.
	local function inFootprint(b, x, z)
		local half, part = b.def.xsize * 4, b.def.solidPart
		if part then
			local dx, dz = part.x, part.z
			for _ = 1, b.facing do dx, dz = dz, -dx end
			return math.abs(x - b.x - dx) < part.half and math.abs(z - b.z - dz) < part.half
		end
		return math.abs(x - b.x) < half and math.abs(z - b.z) < half
	end
	local function blocked(u, x, z)
		for _, b in pairs(units) do
			if b ~= u and b.def.xsize >= 4 and not b.def.walkable and inFootprint(b, x, z) and not inFootprint(b, u.x, u.z) then
				return true
			end
		end
		return false
	end

	local function stepUnit(u)
		if u.on then
			assert(not u.order, "an order for someone who is attached")
			assert(not u.goal, "sent somewhere while attached")
			Hold(u)
			return
		end
		-- move toward the goal that was set this frame
		-- (a goal stays until it is reached or replaced, as in the engine)
		local goal = u.goal
		if goal then
			local dx, dz = goal.x - u.x, goal.z - u.z
			local d = math.sqrt(dx * dx + dz * dz)
			if d <= (goal.radius or 0) then u.goal = nil end
			-- opts.crawlWithin: ground near buildings that slows units to a crawl
			local MOVE_SPEED = opts.moveSpeed or MOVE_SPEED
			if opts.crawlWithin then
				for _, b in pairs(units) do
					if b ~= u and b.def.xsize >= 4 and b.def.name ~= "log_buildersyard" then
						local half = b.def.xsize * 4
						local ex, ez = math.max(math.abs(u.x - b.x) - half, 0), math.max(math.abs(u.z - b.z) - half, 0)
						if math.sqrt(ex * ex + ez * ez) < opts.crawlWithin then MOVE_SPEED = 0.04 break end
					end
				end
			end
			if d > (goal.radius or 0) then
				local nx, nz
				if d <= MOVE_SPEED then
					nx, nz = goal.x, goal.z
				else
					nx, nz = u.x + dx / d * MOVE_SPEED, u.z + dz / d * MOVE_SPEED
				end
				-- no pathfinding: straight at the goal, else slide along the wall
				if not blocked(u, nx, nz) then
					u.x, u.z = nx, nz
					u.side = nil
				elseif u.side and not blocked(u, u.x + u.side, u.z) then
					u.x = u.x + u.side -- still going round a wall, the way it started
				elseif not blocked(u, nx, u.z) and math.abs(nx - u.x) > 0.5 then
					u.x = nx
				elseif not blocked(u, u.x, nz) and math.abs(nz - u.z) > 0.5 then
					u.z = nz
				else
					-- head-on against a wall: walk along it, towards the goal's side, to
					-- its corner (a pathfinder would go round)
					u.side = (goal.x >= u.x) and MOVE_SPEED or -MOVE_SPEED
					if not blocked(u, u.x + u.side, u.z) then u.x = u.x + u.side end
				end
			end
		end
	end

	function world.Step(n)
		for _ = 1, n or 1 do
			world.frame = world.frame + 1
			callAll("GameFrame", world.frame)
			for _, id in ipairs(S.GetAllUnits()) do
				local u = units[id]
				if u and u.order then
					local order = u.order
					for _, g in ipairs(world.gadgets) do
						local fallback = g.gadget.CommandFallback
						if fallback then
							local used, finished = fallback(g.gadget, id, u.defID, u.team, order.cmdID, order.params, {})
							if used then
								if finished and u.order == order then u.order = nil end
								break
							end
						end
					end
				end
				if units[id] then stepUnit(units[id]) end
			end
		end
	end

	-- Steps until pred() is true; errors after `limit` frames
	function world.StepUntil(pred, limit, what)
		for _ = 1, limit or 5000 do
			if pred() then return world.frame end
			world.Step(1)
		end
		error("timed out waiting for " .. (what or "condition") .. " at frame " .. world.frame, 2)
	end

	function world.Log(pattern)
		local n = 0
		for _, line in ipairs(world.log) do if line:find(pattern) then n = n + 1 end end
		return n
	end

	-- A town starts with stone and timber, and no bricks. Most of the tests are from before that, and the things they build are of
	-- brick: so the yard is given some, unless opts.asInGame
	function world.Start()
		callAll("GameStart")
		if opts.asInGame then return end
		world.G.GG.State.ForEach(function(o)
			if o.type == "yard" and o:Stock("bricks") == 0 and o:Capacity("bricks") >= 100 then o.resources.bricks = 100 end
		end)
	end

	-- The starting town's jobs as they were before 31 Dec (nobody in the bakehouse, four on the field, three at the yard),
	-- for the tests whose fixtures are built on an empty bakehouse (labour, arrivals). Call it after Start.
	function world.OldStartJobs()
		local State = world.G.GG.State
		local bakehouse, field, yard
		State.ForEach(function(o)
			if o.defName == "bakehouse" then bakehouse = o elseif o.type == "postfield" then field = o elseif o.type == "yard" then yard = o end
		end)
		local gone = {}
		for oid in pairs(bakehouse.workers) do gone[#gone + 1] = oid end
		table.sort(gone)
		for _, oid in ipairs(gone) do
			bakehouse:UnassignWorker(oid)
			State.Get(oid):Dismissed()
		end
		local jobless = {}
		State.ForEach(function(o) if o.type == "worker" and o.homeOid and not o.workplaceOid then jobless[#jobless + 1] = o end end)
		table.sort(jobless, function(a, b) return a.oid < b.oid end)
		for _, worker in ipairs(jobless) do
			local place = field.workerCount < 4 and field or yard
			if place.workerCount < (place == field and 4 or 3) then place:AssignWorker(worker) end
		end
	end

	-- Types a dev command as a player would (via /ind_xxx -> Lua message); returns the last reply
	function world.Command(text)
		world.replies = {}
		callAll("RecvLuaMsg", "industry " .. text, 0)
		return world.replies[#world.replies], world.replies
	end

	return world
end

return H
