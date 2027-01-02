function gadget:GetInfo()
	return {
		name = "Dev Commands",
		desc = "Chat commands for testing (need /cheat): /luarules ind_give, ind_spawn, ind_workers, ind_eat, ind_dump, ind_sites, ind_roundtrip, ind_fields, ind_save, ind_load, ind_census, ind_arrive, ind_year, ind_trees, ind_ground, ind_dig, ind_works",
		author = "Industry",
		date = "24 December 2026",
		license = "GNU GPL v2",
		layer = 100,
		enabled = true
	}
end

--------------------------------------------------------------------------------
-- Usage (all need cheating enabled, i.e. /cheat first, and are typed as /luarules ind_<name>):
--
--   /luarules ind_give <goods> <amount> [unitdef]  add goods to the first yard, or to the first building
--                                  of another kind      /ind_give timber 50 warehouse
--   /luarules ind_spawn <unitdef> [x z]     spawn a finished unit, built through its object class
--                                  (at the mouse cursor if x z are left out)
--   /luarules ind_workers [n]               spawn n workers (default 1), assigned to the first
--                                  building with room for them
--   /luarules ind_eat <goods> <amount>      remove goods from the buildings holding it (the folk
--                                  do not eat yet): to watch a chain keep producing
--   /luarules ind_sites                     every construction site: what it still needs and who
--                                  is carrying and building
--   /luarules ind_dump                      print what the state holds
--   /luarules ind_roundtrip                 save the state and load it straight back: catches
--                                  anything that cannot be saved, using the real game state
--
--   /luarules ind_save [name]              keep the game in memory under a name (default "quick")
--   /luarules ind_load [name]               put the game back as it was then: units, folk, tasks.
--                                  Lost when the game is closed; the engine's /save (load by starting the engine on the .ssf, or the panel Load button)
--                                  keep a file (see game_saveload.lua)
--
--   /luarules ind_census                    what draws newcomers: free beds and jobs, the folk waiting
--                                  for them, how fast they are coming and where they come in
--   /luarules ind_arrive [n]                bring n newcomers in now (default 1), whatever the census says
--
--   /luarules ind_year [year]               make it this year for buildings finished from now on (their
--                                  date stones), until there is a calendar; no year: as it was
--
--   /luarules ind_fields                    list the fields made with posts, and draw their outlines
--                                  and furrows as map marks (/clearmapmarks removes them)
--
--   /luarules ind_trees [grow]              which of the map's features are taken for trees, and how
--                                  each coppice is doing; grow: whatever is growing in them is grown
--
--   /luarules ind_ground [draw <kind> [richness] | undo | clear | list]   show or hide what is in the ground; or draw
--                                  it, and print the file for the map (LuaRules/Configs/geology/README.md)
--
--   /luarules ind_dig [loads]               the holes in every clay pit, as if so many more loads (20; 0 only
--                                  tells) had been dug from each, and how big they are
--
--   /luarules ind_works                     every site (an anchor and its parts, or a building by itself) and what it has
--   /luarules ind_works <n> <reach> [<part> <max>]   let site n have its parts <reach> squares further off, and up to <max> of a part
--
-- To skip time, use the engine's own /setminspeed and /setmaxspeed.
--
-- The unsynced half only turns chat into a Lua message; the synced half does the work.
--------------------------------------------------------------------------------

local PREFIX = "industry "
-- Every command, for the unsynced half to register. Each needs a commands.<name> below.
local COMMANDS = {"give", "spawn", "workers", "eat", "dump", "sites", "roundtrip", "fields", "save", "load", "census", "arrive", "year", "trees", "ground", "dig", "works"}

if gadgetHandler:IsSyncedCode() then
--SYNCED

local State = GG.State

local function Reply(playerID, text)
	Spring.SendMessageToPlayer(playerID, "[industry] " .. text)
end

local function FirstObjectOfType(typeName)
	local found
	State.ForEach(function(obj)
		if not found and obj.type == typeName then
			found = obj
		end
	end)
	return found
end

local commands = {}

commands.give = function(playerID, words)
	local goods, amount = words[1], tonumber(words[2])
	if not goods or not amount then
		return Reply(playerID, "usage: give <goods> <amount>")
	end
	local place = words[3] or "yard"
	local yard
	if words[3] then
		State.ForEach(function(o) if not yard and o.defName == place and o.unitID and o.finished then yard = o end end)
	else
		yard = FirstObjectOfType("yard")
	end
	if not yard then
		return Reply(playerID, "there is no " .. place)
	end
	if not GG.Goods.Valid(goods) then
		return Reply(playerID, "unknown goods '" .. goods .. "' (known: " .. table.concat(GG.Goods.List(), ", ") .. ")")
	end
	local given = math.min(amount, yard:Free(goods))
	if given <= 0 or not yard:ReceiveResource(goods, given) then
		return Reply(playerID, place .. " has no room for " .. goods .. " (" .. yard:Stock(goods) .. "/" .. yard:Capacity(goods) .. ")")
	end
	Reply(playerID, place .. " now holds " .. yard:Stock(goods) .. "/" .. yard:Capacity(goods) .. " " .. goods
		.. (given < amount and (" (only " .. given .. " fitted)") or ""))
end

commands.spawn = function(playerID, words)
	local defName = words[1]
	local def = defName and UnitDefNames[defName]
	if not def then
		return Reply(playerID, "unknown unit " .. tostring(defName))
	end
	local x, z = tonumber(words[2]), tonumber(words[3])
	if not (x and z) then
		local _
		x, _, z = Spring.GetTeamStartPosition(0)
	end
	local y = Spring.GetGroundHeight(x, z)
	local class = State.classes[def.customParams and def.customParams.object or ""]
	if class and class.Begin then
		-- built through its class, so it exists as an object; noBuild: spawn it finished
		local obj = class:Begin(defName, x, y, z, 0, true)
		if not obj then
			return Reply(playerID, "could not create " .. defName)
		end
		-- spawned finished, so nobody has been through its door: staff it, to save waiting for newcomers
		if obj.MoveIn then
			obj:MoveIn()
		elseif obj.AssignWorker and obj.type ~= "worker" then
			for _ = 1, math.min(2, obj.maxWorkers) do
				obj:AssignWorker(State.classes.worker:Begin(x + 40, y, z + 40))
			end
		end
		Reply(playerID, defName .. " created as object " .. obj.oid)
	else
		local unitID = Spring.CreateUnit(defName, x, y, z, 0, 0)
		Reply(playerID, defName .. " created as unit " .. tostring(unitID) .. " (no object class)")
	end
end

commands.census = function(playerID)
	local c = GG.Arrivals.Census()
	local x, z = GG.Arrivals.Point()
	Reply(playerID, string.format("beds %d free of %d, jobs %d open; waiting: %d homeless, %d jobless",
		c.freeBeds, c.beds, c.freeJobs, c.homeless, c.jobless))
	Reply(playerID, string.format("%.1f newcomers a minute (desirability %.1f), %d so far; they come in at %d, %d",
		GG.Arrivals.Rate(c), GG.Desirability.Value(), GG.Arrivals.Find().total, x, z))
end

commands.arrive = function(playerID, words)
	local made = 0
	for _ = 1, math.floor(tonumber(words[1]) or 1) do
		if GG.Arrivals.Arrive() then made = made + 1 end
	end
	GG.Arrivals.Find().total = GG.Arrivals.Find().total + made
	Reply(playerID, made .. " newcomers on their way in")
end

commands.year = function(playerID, words)
	local year = tonumber(words[1])
	GG.Year = year and function() return year end or nil
	Reply(playerID, year and ("buildings finished from now on are dated " .. year) or "buildings are not dated")
end

commands.workers = function(playerID, words)
	local count = math.floor(tonumber(words[1]) or 1)
	local Worker = State.classes.worker
	-- the first building with room for more workers
	local home
	State.ForEach(function(obj)
		if not home and obj.AssignWorker and obj.workerCount < obj.maxWorkers then
			home = obj
		end
	end)
	local made = 0
	for _ = 1, count do
		if home and home.workerCount >= home.maxWorkers then
			home = nil -- full now: the rest are spawned unassigned
		end
		local worker = Worker:Begin()
		if not worker then break end
		made = made + 1
		if home then
			home:AssignWorker(worker)
		end
	end
	Reply(playerID, made .. " worker(s) created" .. (home and (", assigned to object " .. home.oid) or ", not all assigned"))
end

-- ind_dump                now
-- ind_dump 120 240 6m     in so many seconds (or minutes) of game time from now: as many as you like, commas or not. 0: now
-- ind_dump stop           forgets those still to come
local toCome = {} -- { frame, playerID }, the soonest first
local Dump
local GAME_FPS = 30
commands.dump = function(playerID, words)
	if #words == 0 then return Dump(playerID) end
	if words[1] == "stop" then
		Reply(playerID, #toCome .. " dump(s) to come forgotten")
		toCome = {}
		return
	end
	local frames = {}
	for word in table.concat(words, " "):gmatch("[^%s,]+") do
		local n, unit = word:match("^(%d+%.?%d*)([sm]?)$")
		if not n then return Reply(playerID, "usage: ind_dump [seconds, or minutes as 2m] ..., or ind_dump stop; not '" .. word .. "'") end
		frames[#frames + 1] = Spring.GetGameFrame() + math.floor(tonumber(n) * (unit == "m" and 60 or 1) * GAME_FPS)
	end
	table.sort(frames)
	for _, frame in ipairs(frames) do toCome[#toCome + 1] = { frame = frame, playerID = playerID } end
	table.sort(toCome, function(a, b) return a.frame < b.frame end)
	Reply(playerID, "dumps to come at frames " .. table.concat(frames, ", "))
end

function gadget:GameFrame(frame)
	while toCome[1] and frame >= toCome[1].frame do
		Dump(table.remove(toCome, 1).playerID)
	end
end

Dump = function(playerID)
	local counts, total = {}, 0
	State.ForEach(function(obj)
		counts[obj.type] = (counts[obj.type] or 0) + 1
		total = total + 1
	end)
	local parts = {}
	for typeName, n in pairs(counts) do
		parts[#parts + 1] = typeName .. "=" .. n
	end
	table.sort(parts)
	local jobless, errands = {}, 0
	if GG.Labour then jobless, errands = GG.Labour.Jobless() end
	Reply(playerID, total .. " objects: " .. table.concat(parts, " ") .. "; frame " .. Spring.GetGameFrame()
		.. ", jobless " .. #jobless .. " and " .. errands .. " more on an errand")
	-- every building that holds goods
	State.ForEach(function(obj)
		if obj.type ~= "worker" and obj.resources and (next(obj.resources) or obj.type == "home") then -- (tasks have none; homes show even when empty, being hungry)
			local stock = {}
			for goods, amount in pairs(obj.resources) do
				stock[#stock + 1] = goods .. "=" .. amount .. "/" .. obj:Capacity(goods)
			end
			table.sort(stock)
			local extra = (obj.type == "field" or obj.type == "postfield") and (" crop " .. obj.state .. " (0 fallow, 1 sow, 2 grow, 3 harvest) standing " .. obj.yield .. " growth " .. obj.growth) or ""
			if obj.type == "home" then
				extra = " residents " .. obj:ResidentCount() .. ", bread eaten " .. obj.breadEaten .. ", next meal in "
					.. (obj.eatTicks - obj.mealClock) .. " ticks"
			end
			if obj.type == "producer" then
				local idle = 0
				for _ in pairs(obj.idleWorkers) do idle = idle + 1 end
				extra = " idle " .. idle .. " progress " .. obj.progress .. "/" .. obj.recipe.work
					.. " finished " .. tostring(obj.finished)
			end
			Reply(playerID, obj.type .. " " .. obj.oid .. " (" .. obj.defName .. ") stock: " .. table.concat(stock, " ")
				.. ", workers " .. obj.workerCount .. "/" .. obj.maxWorkers .. " priority " .. obj:Priority() .. (obj.off and " OFF" or "") .. extra)
			if obj.type == "home" then
				local oids = {}
				for oid in pairs(obj.residents) do oids[#oids + 1] = oid end
				table.sort(oids)
				for _, oid in ipairs(oids) do
					local resident = State.Get(oid)
					local uid = resident and resident.unitID
					if uid then
						local data = Spring.GetUnitMoveTypeData and Spring.GetUnitMoveTypeData(uid)
						local normal = UnitDefs[Spring.GetUnitDefID(uid)].speed
						local x, _, z = Spring.GetUnitPosition(uid)
						local job = resident.workplaceOid and State.Get(resident.workplaceOid)
						Reply(playerID, string.format("    resident %d (unit %d): hunger %d/3, works at %s, max speed %s of %s, at (%.0f, %.0f)",
							oid, uid, resident.hunger, job and (job.defName .. " " .. job.oid) or "nothing", data and string.format("%.1f", data.maxSpeed) or "?", string.format("%.1f", normal or 0), x or 0, z or 0))
					end
				end
			end
		end
	end)
end

-- Every construction site: what it still needs, who is working on it, how far from the yard
commands.sites = function(playerID, words)
	local n = 0
	State.ForEach(function(site)
		if site.buildSite and not site.finished and site.defName then
			n = n + 1
			local yard = State.Get(site.yardOid)
			local dist = yard and math.floor(Spring.GetUnitSeparation(yard.unitID, site.unitID)) or -1
			local needs = {}
			for goods, amount in pairs(site.needs or {}) do needs[#needs + 1] = goods .. "=" .. amount end
			table.sort(needs)
			local costs = State.Get(site.costsTaskOid)
			local build = State.Get(site.buildTaskOid)
			Reply(playerID, "site " .. site.oid .. " (" .. site.defName .. ") " .. dist .. " elmos from its yard, still needs "
				.. (#needs > 0 and table.concat(needs, " ") or "nothing") .. ", ready to build: " .. tostring(site.readyToBuild and true or false)
				.. ", carriers " .. (costs and costs.allocated .. "/" .. costs.limit or "-")
				.. ", builders " .. (build and build.allocated .. "/" .. build.limit or "-"))
		end
	end)
	if n == 0 then Reply(playerID, "no construction sites") end
end

-- Stands in for the folk eating, until there are homes (Phase 3): takes goods away from
-- the buildings that hold them, to see the chain keep running.
commands.eat = function(playerID, words)
	local goods, amount = words[1], math.floor(tonumber(words[2]) or 0)
	if not GG.Goods.Valid(goods) or amount <= 0 then
		return Reply(playerID, "usage: eat <goods> <amount> (known: " .. table.concat(GG.Goods.List(), ", ") .. ")")
	end
	local left = amount
	State.ForEach(function(obj)
		if left > 0 and obj.resources and obj.type ~= "worker" and obj.type ~= "yard" and obj:Available(goods) > 0 then
			local take = math.min(left, obj:Available(goods))
			obj.resources[goods] = obj:Stock(goods) - take
			SendToUnsynced("SetUnitResourceEvent", obj.unitID, goods, obj.resources[goods])
			left = left - take
		end
	end)
	Reply(playerID, "ate " .. (amount - left) .. " " .. goods)
end

-- Draws a map mark line that follows the ground: split wherever a straight line would be
-- more than DRAPE_ERROR elmos above or below it, so flat ground still takes only one mark
local DRAPE_STEP, DRAPE_ERROR = 16, 3
local function DrapeLine(x1, z1, x2, z2)
	local y1, y2 = Spring.GetGroundHeight(x1, z1), Spring.GetGroundHeight(x2, z2)
	local samples = math.ceil(math.sqrt((x2 - x1) ^ 2 + (z2 - z1) ^ 2) / DRAPE_STEP)
	local worst, wx, wz = DRAPE_ERROR, nil, nil
	for i = 1, samples - 1 do
		local t = i / samples
		local x, z = x1 + (x2 - x1) * t, z1 + (z2 - z1) * t
		local off = math.abs(Spring.GetGroundHeight(x, z) - (y1 + (y2 - y1) * t))
		if off > worst then
			worst, wx, wz = off, x, z
		end
	end
	if wx then
		DrapeLine(x1, z1, wx, wz)
		DrapeLine(wx, wz, x2, z2)
	else
		Spring.MarkerAddLine(x1, y1, z1, x2, y2, z2, true)
	end
end

commands.fields = function(playerID)
	local count = 0
	State.ForEach(function(obj)
		if obj.type ~= "postfield" then return end
		count = count + 1
		local built = 0
		for _, oid in ipairs(obj.posts) do
			if State.Get(oid).finished then built = built + 1 end
		end
		Reply(playerID, "field " .. obj.oid .. ": " .. (obj.formed and "formed" or "not formed") .. (obj:CanChange() and ", open to new posts" or ", under crop") .. ", corners built "
			.. built .. "/" .. #obj.posts .. ", furrows " .. #obj.furrows .. " (+" .. obj.unreachable .. " out of reach)"
			.. ", " .. (({[0] = "fallow", "sowing", "growing", "harvesting"})[obj.state] or "?")
			.. ", standing " .. math.floor(obj.yield) .. ", workers " .. obj.workerCount .. ", wheat "
			.. obj:Stock("wheat") .. "/" .. obj:Capacity("wheat"))
		for i, a in ipairs(obj.outline) do
			local b = obj.outline[i % #obj.outline + 1]
			DrapeLine(a.x, a.z, b.x, b.z)
		end
		for _, f in ipairs(obj.furrows) do
			DrapeLine(f.x1, f.z1, f.x2, f.z2)
		end
	end)
	if count == 0 then Reply(playerID, "there are no fields made with posts") end
end

commands.trees = function(playerID, words)
	if words[1] == "grow" then GG.Woodland.GrowAll() end
	local counts, names = {}, {}
	for _, id in ipairs(Spring.GetAllFeatures()) do
		local defID = Spring.GetFeatureDefID(id)
		if not counts[defID] then names[#names + 1] = defID end
		counts[defID] = (counts[defID] or 0) + 1
	end
	table.sort(names)
	for _, defID in ipairs(names) do
		local fd = FeatureDefs[defID]
		Reply(playerID, (GG.Woodland.IsTree(fd.name) and "tree: " or "not a tree: ") .. fd.name .. " (" .. tostring(fd.tooltip) .. ") x "
			.. counts[defID] .. ", metal " .. tostring(fd.metal) .. ", energy " .. tostring(fd.energy))
	end
	if #names == 0 then Reply(playerID, "there are no features on this map") end
	State.ForEach(function(obj)
		if obj.type == "coppice" then
			Reply(playerID, "coppice " .. obj.oid .. ": " .. obj:InfoLines()[1] .. "; workers " .. obj.workerCount
				.. ", logs " .. obj:Stock("logs") .. "/" .. obj:Capacity("logs"))
		end
	end)
end

commands.ground = function(playerID, words)
	GG.Geology.Command(words, function(text) Reply(playerID, text) end)
end

commands.dig = function(playerID, words)
	for _, line in ipairs(GG.ClayPits.DigMore(tonumber(words[1]) or 20)) do Reply(playerID, line) end
end

commands.works = function(playerID, words)
	local function Say(works)
		local anchor, parts = State.Get(works.anchorOid), {}
		local staff, places = works:Staff()
		for i, oid in ipairs(works.parts) do
			local part = State.Get(oid)
			parts[i] = part.defName .. " " .. oid .. (part.maxWorkers > 0 and string.format(" (%d/%d%s)", part.workerCount, part.maxWorkers, part.off and ", off" or "") or "")
		end
		Reply(playerID, string.format("site %d: %s %d (%d/%d%s), priority %d, %d/%d in all, level %d, %d squares further, parts: %s", works.oid, anchor.defName, anchor.oid,
			anchor.workerCount, anchor.maxWorkers, anchor.off and ", off" or "", works.priority, staff, places, works.level,
			works.moreReach, #parts > 0 and table.concat(parts, ", ") or "none"))
	end
	if not words[1] then
		State.ForEach(function(obj) if obj.type == "works" then Say(obj) end end)
		return
	end
	local works, part, max = State.Get(tonumber(words[1])), words[3], tonumber(words[4])
	if not works or works.type ~= "works" or not tonumber(words[2]) or part and not (UnitDefNames[part] and max) then
		return Reply(playerID, "usage: ind_works [<n> <squares further> [<part> <the most of it>]]. ind_works alone lists them")
	end
	works:Allow(tonumber(words[2]), part, max)
	Say(works)
end

commands.roundtrip = function(playerID)
	local unitOf = {}
	State.ForEach(function(obj) unitOf[obj.oid] = obj.unitID end)
	local ok, text = pcall(State.Serialize)
	if not ok then
		return Reply(playerID, "cannot be saved: " .. tostring(text))
	end
	local loaded, err = State.Deserialize(text)
	if not loaded then
		return Reply(playerID, "cannot be loaded back: " .. tostring(err))
	end
	-- the units never went away, so reattach them
	local objects = 0
	State.ForEach(function(obj)
		objects = objects + 1
		if unitOf[obj.oid] then
			State.Bind(obj, unitOf[obj.oid])
		end
	end)
	Reply(playerID, "round trip ok: " .. #text .. " bytes, " .. objects .. " objects")
end

commands.save = function(playerID, words)
	local name = words[1] or "quick"
	local ok, size = pcall(GG.SaveLoad.Quick, name)
	if not ok then
		return Reply(playerID, "cannot be saved: " .. tostring(size))
	end
	Reply(playerID, "saved '" .. name .. "': " .. size .. " bytes at frame " .. Spring.GetGameFrame())
end

commands.load = function(playerID, words)
	local name = words[1] or "quick"
	local ok, result = GG.SaveLoad.QuickLoad(name)
	if not ok then
		return Reply(playerID, "cannot load: " .. tostring(result))
	end
	Reply(playerID, "loaded '" .. name .. "' (saved at frame " .. tostring(result.frame) .. "): "
		.. result.objects .. " objects" .. (#result.failed > 0 and (", " .. #result.failed .. " units not made") or ""))
end

-- A command that is not in the list can't be typed, and the other way round
for _, name in ipairs(COMMANDS) do
	assert(commands[name], "dev command without a function: " .. name)
end
for name in pairs(commands) do
	assert(table.contains(COMMANDS, name), "dev command missing from COMMANDS: " .. name)
end

function gadget:RecvLuaMsg(msg, playerID)
	if msg:sub(1, #PREFIX) ~= PREFIX then
		return -- not ours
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

else
--UNSYNCED

local function Forward(name)
	return function(_, _, words)
		local args = {}
		for i, word in ipairs(words or {}) do
			args[i] = word
		end
		-- spawn defaults to where the mouse is pointing
		if name == "spawn" and #args < 3 then
			local mx, my = Spring.GetMouseState()
			-- With onlyCoords this returns "ground", {x, y, z} (or nil if the cursor is off the map)
			local what, pos = Spring.TraceScreenRay(mx, my, true)
			local x, z
			if type(pos) == "table" then
				x, z = pos[1], pos[3]
			end
			if x then
				args[2], args[3] = tostring(x), tostring(z)
			end
		end
		Spring.SendLuaRulesMsg(PREFIX .. name .. " " .. table.concat(args, " "))
		return true
	end
end

function gadget:Initialize()
	for _, name in ipairs(COMMANDS) do
		gadgetHandler:AddChatAction("ind_" .. name, Forward(name), "Industry dev command (needs /cheat)")
	end
end

function gadget:Shutdown()
	for _, name in ipairs(COMMANDS) do
		gadgetHandler:RemoveChatAction("ind_" .. name)
	end
end

end
