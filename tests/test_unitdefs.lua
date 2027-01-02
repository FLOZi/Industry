-- Loads the real unit definitions the way the engine's defs loader does (stubbed just
-- enough to run unitdefs_pre.lua), then checks what the gadgets will read from them.
-- From the repo root:  texlua tests/test_unitdefs.lua
local failed = 0
local function check(cond, msg) if not cond then failed = failed + 1; print("FAIL " .. msg) end end

-- stand-ins for what the engine provides to the defs loader
local function lowerkeys(t)
	local changes = {}
	for k, v in pairs(t) do
		if type(v) == "table" then lowerkeys(v) end
		if type(k) == "string" and k ~= k:lower() then changes[#changes + 1] = k end
	end
	for _, k in ipairs(changes) do t[k:lower()] = t[k]; t[k] = nil end
	return t
end
local function files(dir)
	local list = {}
	local p = io.popen('ls "' .. dir .. '"/*.lua 2>/dev/null')
	for line in p:lines() do list[#list + 1] = line end
	p:close()
	return list
end
Spring = { GetModOptions = function() return {} end, Log = function() end, Echo = function() end }
VFS = { ZIP = 1 }
VFS.Include = function(path)
	if path:find("system.lua") then return { lowerkeys = lowerkeys } end
	if path:find("sidedata") then return {} end
	if path:find("VFSUtils") then return end
	return dofile(path)
end
RecursiveFileSearch = function(dir)
	-- the loader asks for lower-case directory names; ours are capitalised on disk
	local real = dir:gsub("baseclasses", "BaseClasses"):gsub("/units", "/Units"):gsub("/weapons", "/Weapons"):gsub("/features", "/Features")
	return files(real)
end
dofile("GameData/unitdefs_pre.lua")

local defs = {}
for _, file in ipairs(files("Units")) do
	local ok, result = pcall(dofile, file)
	check(ok, file .. " loads: " .. tostring(result))
	if ok then for name, def in pairs(result) do defs[name] = def end end
end

-- what unitdefs_post does to customParams: tables become strings
local function serialize(cp)
	local out = {}
	for k, v in pairs(cp or {}) do out[k] = type(v) == "table" and table.serialize(v) or v end
	return out
end
dofile("LuaRules/Includes/utilities.lua")
loadstring = loadstring or load

local Goods = dofile("LuaRules/Includes/goods.lua")
local function goodsOk(t, what)
	for goods, n in pairs(t or {}) do
		check(Goods.Valid(goods), what .. ": '" .. tostring(goods) .. "' is a known goods")
		check(type(n) == "number" and n > 0, what .. ": " .. goods .. " is a positive number")
	end
end

for name, def in pairs(defs) do
	local cp = serialize(def.customparams)
	if cp.stores then goodsOk(table.unserialize(cp.stores), name .. " stores") end
	if cp.costs then goodsOk(table.unserialize(cp.costs), name .. " costs") end
	if cp.object == "producer" then
		local r = table.unserialize(cp.recipe)
		check(r and r.inputs and r.output and r.amount and r.work, name .. " has a full recipe")
		goodsOk(r.inputs, name .. " inputs")
		local stores = table.unserialize(cp.stores)
		check(Goods.Valid(r.output) and (stores[r.output] or 0) >= r.amount, name .. " can store a batch of its output")
		for goods, n in pairs(r.inputs) do
			check((stores[goods] or 0) >= n, name .. " can store a batch of " .. goods)
		end
		check(def.footprintx and def.footprintz and def.yardmap and #def.yardmap == def.footprintx * def.footprintz, name .. " yardmap matches footprint")
	end
	if cp.object == "producer" or cp.object == "warehouse" then
		check(def.yardmap and (cp.solid or not def.yardmap:find("[^o]")), name .. " is solid, or says which part is")
	end
end
do -- the yard: a yardmap would make it a factory, until the engine reads isFactory. The one it will have is ready
	local yard = defs.log_buildersyard
	local file = io.open("Units/Logistical.lua"); local text = file:read("*a"); file:close()
	local map = (loadstring or load)("return " .. text:match("local YARD_YARDMAP = (.-)\n\nlocal"))()
	local on = text:find("ENGINE_READS_ISFACTORY = true", 1, true) ~= nil
	check(yard.isfactory == false and (yard.yardmap ~= nil) == on and (serialize(yard.customparams).walled ~= nil) == on, "the yard has walls only if the engine lets it")
	check(#map == 1 + 14 * 14 and not map:sub(2):find("[^ou]") and map:sub(-6, -4) == "uuu", "the yard's map fits it")
end
for name, def in pairs(defs) do
	local cp = serialize(def.customparams)
	if cp.object == "home" then
		check(tonumber(cp.residents) and tonumber(cp.residents) > 0, name .. " says how many residents")
		local stores = table.unserialize(cp.stores)
		check(stores and (stores.bread or 0) >= tonumber(cp.residents), name .. " can store a meal for everyone")
		-- (with an "h" there are four letters to a square)
		local fine = def.yardmap:sub(1, 1) == "h"
		local map, nx, nz = def.yardmap:sub(fine and 2 or 1), def.footprintx * (fine and 2 or 1), def.footprintz * (fine and 2 or 1)
		check(#map == nx * nz, name .. " yardmap matches footprint")
		check(not map:find("[^ou]"), name .. ": nothing can be built on it (\"y\" can be, and walked through)")
		-- it is walked into by its doors alone, and nobody can walk through it: what is walked on inside is joined to one side only, the front
		local function At(x, z) return x >= 1 and x <= nx and z >= 1 and z <= nz and map:sub((z - 1) * nx + x, (z - 1) * nx + x) == "u" end
		local floor, seen = 0, {}
		for z = 1, nz do for x = 1, nx do
			if At(x, z) and not seen[z * 100 + x] then
				local todo, out, size = { { x, z } }, {}, 0
				seen[z * 100 + x] = true
				while #todo > 0 do
					local c = table.remove(todo); if c[2] < nz then size = size + 1 end
					if c[2] == nz then out.front = true elseif c[2] == 1 then out.back = true elseif c[1] == 1 or c[1] == nx then out.side = true end
					for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
						local i, j = c[1] + d[1], c[2] + d[2]
						if At(i, j) and not seen[j * 100 + i] then seen[j * 100 + i] = true; todo[#todo + 1] = { i, j } end
					end
				end
				check(not (out.front and out.back) and not out.side and (out.front or out.back), name .. ": no way through it, and no room without a door")
				if out.front then floor = floor + size end
			end
		end end
		if fine then
			check(floor >= 28, name .. " has room inside: " .. floor)
			-- As the engine's pathfinder sees it: every second square, starting from the first or the second each way, and across a corner
			-- only if both ways round it are clear. The way in is by the doors, and with those shut there is none
			local function Inside(px, pz, shut)
				local function Free(x, z)
					if x < 1 or x > nx or z < 1 or z > nz then return x > -6 and x < nx + 7 and z > -6 and z < nz + 7 end
					return At(x, z) and not (shut and (z == nz - 1 or z == nz - 2))
				end
				local todo, been, inside = { { px - 4, pz - 4 } }, {}, 0
				while #todo > 0 do
					local c = table.remove(todo)
					if c[1] > 2 and c[1] < nx - 1 and c[2] > 3 and c[2] < nz - 2 then inside = inside + 1 end
					for dx = -2, 2, 2 do for dz = -2, 2, 2 do
						local x, z = c[1] + dx, c[2] + dz
						if not been[z * 100 + x] and Free(x, z) and (dx == 0 or dz == 0 or (Free(x, c[2]) and Free(c[1], z))) then
							been[z * 100 + x] = true; todo[#todo + 1] = { x, z }
						end
					end end
				end
				return inside
			end
			for px = 1, 2 do for pz = 1, 2 do
				check(Inside(px, pz, false) > 0, name .. ": the pathfinder finds the way in")
				check(Inside(px, pz, true) == 0, name .. ": the pathfinder sees no way through its walls")
			end end
		end
	end
end
check(defs.cottage and defs.terrace, "cottage and terrace are defined")
check(tonumber(defs.cottage.customparams.residents) == 4, "a cottage houses four, so the starting town of three has twelve folk")
check(defs.mill and defs.bakehouse and defs.bakery, "mill, bakehouse and (for old saves) bakery are defined")
check(not defs.bakehouse.customparams.nobuild and defs.bakery.customparams.nobuild, "the bakehouse is built, the old bakery no longer")
check(defs.mill.customparams.baseclass == "Building", "buildings from Production.lua are build options")

-- fields made with a gate and posts
local gate, post = defs.field_gate, defs.field_post
check(gate and gate.customparams.object == "postfield" and post and post.customparams.object == "fieldpost", "gate and post have their own classes")
for name, def in pairs({ gate = gate, post = post }) do
	check(def.customparams.baseclass == "Building" and not def.builder, "a " .. name .. " is a Building and builds nothing")
end
check(gate.objectname == "building/field_gate.s3o" and gate.script == "Field_Gate.lua", "the gate has its own model, and a script to swing it")
check(post.objectname == "building/field_post.s3o" and post.script == "Field_Post.lua", "the post has its own")
for _, name in ipairs({ "field_gate", "field_post" }) do
	local f = io.open("Objects3d/Building/" .. name .. ".s3o", "rb")
	check(f and f:read("*a"):find("peg%z") and defs[name].shownanoframe == false, name .. " has a peg to mark the site")
	if f then f:close() end
end
check(post.footprintx == 1 and post.footprintz == 1 and post.yardmap == "u", "a post is 1x1 and can be walked through")
check(gate.footprintx == 3 and gate.footprintz == 3 and gate.yardmap:gsub("%s", "") == ("u"):rep(9), "a gate is 3x3 and can be walked through")
check(post.buildingmask == 0, "a post can go on a field")
check(post.customparams.partof == "field_gate", "and is chosen from the gate's menu")
for name, def in pairs(defs) do
	check(name == "field_post" or name == "saw_pit" or name == "log_stack" or name == "wood_store" or name == "drying_shed" -- (which SitePart.Begin keeps off fields)
		or name == "drying_yard" or name == "clamp" or name == "brick_kiln"
		or name == "coppice_marker" or name == "clay_marker" or name == "quarry_marker" -- (FieldPlan.Try does)
		or (def.buildingmask or 1) == 1, name .. " can't be built on a field")
end
check(gate.customparams.costs.timber == 2 and post.customparams.costs.timber == 1, "the gate's costs are its own")

local G = dofile("LuaRules/Includes/goods.lua")
local cw = tonumber(defs.folk_male.customparams.carryweight)
check(cw and G.Load(cw, "bricks") == 4 and G.Load(cw, "stone") == 1 and G.Load(cw, "bread") == 5, "folk carry four bricks, one stone, or five loaves")
check(G.Slow("stone") < 1 and G.Slow("bricks") == 1, "and stone slows them")
-- homes use their own models
for name, size in pairs({ cottage = { 6, 4 }, terrace = { 4, 6 } }) do
	local def = defs[name]
	check(def.objectname == "building/res_" .. name .. ".s3o", name .. " has its own model")
	check(def.footprintx == size[1] and def.footprintz == size[2], name .. "'s size")
	local f = io.open("Objects3d/Building/" .. def.objectname:match("[^/]+$"), "rb") -- (the engine ignores case; this does not)
	check(f ~= nil, name .. "'s model file exists")
	if f then
		local data = f:read("*a")
		f:close()
		if name == "cottage" then
			for _, texture in ipairs({ "town_stone.png", "town_stone2.png" }) do
				check(data:find(texture, 1, true), "the cottage uses " .. texture)
				local t = io.open("UnitTextures/" .. texture, "rb")
				check(t ~= nil, texture .. " exists")
				if t then t:close() end
			end
		end
	end
end
-- the farm: a laithe house, the anchor of its fields
do
	local farm, cp = defs.laithe_house, gate.customparams
	check(farm.customparams.object == "home" and farm.customparams.site == "farm", "a home, and the anchor of a site")
	check(farm.customparams.hands >= 1 and farm.customparams.morehands >= 1, "it has places for its folk")
	check(cp.partof == "laithe_house" and cp.max == 4 and cp.within == 40 and cp.corner, "gates are chosen from its menu, four at most")
	check(io.open("UnitPics/" .. farm.buildpic, "rb"), "it has a picture")
end
-- the weavers' cottages
do
	local def = defs.weavers_cottages
	check(def.footprintx == 7 and def.footprintz == 4, "7 x 4")
	check(def.buildinggrounddecalsizex == 9 and def.buildinggrounddecalsizey == 6, "its ground goes all round it")
	for _, file in ipairs({ "Scripts/" .. def.script, "UnitTextures/" .. def.buildinggrounddecaltype, "UnitPics/weavers_cottages.png" }) do
		local g = io.open(file, "rb"); check(g, file .. " exists"); if g then g:close() end
	end
	local f = assert(io.open("Objects3d/Building/res_weavers.s3o", "rb")); local data = f:read("*a"); f:close()
	for i = 1, 5 do check(data:find("%z" .. i .. "%z"), "it has stage " .. i) end
	for i = 1, 6 do check(data:find("smoke" .. i .. "%z"), "and pot " .. i) end
	check(data:find("town_stone.png", 1, true), "it shares the town's stone")
	local new, old = def.customparams, defs.cottage.customparams
	local each, was = new.costs.stone / new.residents, old.costs.stone / old.residents
	check(each < was and each > was * .8 and new.costs.stone > 2 * old.costs.stone, "a little cheaper for each, and dear all at once")
end
-- what things are made of: a young town builds in stone, and brick is for later
for _, name in ipairs({ "cottage", "weavers_cottages", "bakehouse", "mill", "saw_pit", "warehouse" }) do
	local costs = defs[name].customparams.costs
	check(costs.stone and not costs.bricks, "the " .. name .. " is made of stone")
end
for _, name in ipairs({ "terrace", "brick_kiln" }) do
	local costs = defs[name].customparams.costs
	check(costs.bricks and not costs.stone and costs.timber < costs.bricks / 4, "the " .. name .. " is made of brick, with little timber")
end
check(defs.warehouse.customparams.nobuild, "there are no warehouses to be built, for now")
do
	local quarry, marker, yard = defs.quarry.customparams, defs.quarry_marker.customparams, defs.log_buildersyard.customparams
	check(quarry.costs.timber and not quarry.costs.stone and not quarry.costs.bricks, "a quarry takes only timber")
	check(marker.partof == "quarry" and marker.nobuild and marker.within == quarry.geologyreach, "its markers are part of it, and can be as far off as it shows")
	check(yard.stores.stone and yard.keeps.stone, "the yard holds stone, and its porter fetches it")
end
-- the brickworks
do
	local press, marker, yard, clamp = defs.brick_press, defs.clay_marker, defs.drying_yard, defs.clamp
	local kiln = defs.brick_kiln
	for _, def in pairs({ press, marker, yard, clamp }) do
		check(not (def.customparams.costs and def.customparams.costs.bricks), "nothing that a town needs to begin making bricks takes bricks")
		check(def == marker or def.yardmap == ("o"):rep(def.footprintx * def.footprintz), "its yardmap fits its footprint")
	end
	check(press.customparams.geologyreach == marker.customparams.within, "the press shows how far off its markers can be")
	for _, def in pairs({ marker, yard, clamp, kiln }) do check(def.customparams.partof == "brick_press" and def.customparams.nobuild, "a part of the press") end
	local k, c = kiln.customparams.recipe, clamp.customparams.recipe
	check(kiln.customparams.costs.bricks > 0, "a kiln has to be earned")
	check(kiln.yardmap == ("o"):rep(kiln.footprintx * kiln.footprintz), "the kiln's yardmap fits its footprint")
	check(k.amount / k.work > c.amount / c.work and k.burns / k.amount < c.burns / c.amount
		and k.amount / k.inputs.driedbricks > c.amount / c.inputs.driedbricks, "a kiln is faster, burns less for each brick and spoils fewer")
	check(kiln.customparams.stores.driedbricks >= k.inputs.driedbricks and kiln.customparams.stores.bricks >= k.amount
		and kiln.customparams.stores.firewood >= k.burns, "it has room for a batch")
	check(yard.customparams.stores.formedbricks >= k.inputs.driedbricks, "and one yard can dry one")
	local r, stores = clamp.customparams.recipe, clamp.customparams.stores
	check(stores.driedbricks >= r.inputs.driedbricks and stores.bricks >= r.amount and stores.firewood >= r.burns, "a clamp has room for a batch")
	check(yard.customparams.dries.input == press.customparams.recipe.output and r.inputs[yard.customparams.dries.output], "each makes what the next wants")
end
-- the coppice and its parts
do
	local shelter, marker, pit = defs.woodmans_shelter, defs.coppice_marker, defs.saw_pit
	check(shelter and shelter.customparams.object == "coppice" and (shelter.buildingmask or 1) == 1, "the shelter is a coppice")
	for name, def in pairs({ marker = marker, pit = pit }) do
		check(def.customparams.partof == "woodmans_shelter" and def.customparams.nobuild, "the " .. name .. " is a part of it")
	end
	local pic = io.open("UnitPics/coppice_marker.png", "rb") -- (found by its name)
	check(pic, "the marker has a build picture")
	if pic then pic:close() end
	for name, def in pairs({ woodmans_shelter = shelter, saw_pit = pit }) do
		local x, z = def.footprintx, def.footprintz
		check(def.yardmap == ("o"):rep(x * z), name .. "'s yardmap fits its footprint")
		check(def.buildinggrounddecalsizex >= x and def.buildinggrounddecalsizey >= z, name .. "'s ground goes all round it")
		check(def.usebuildinggrounddecal, name .. " has a ground plate")
		local f = assert(io.open("Objects3d/Building/" .. def.objectname:match("[^/]+$"), "rb"))
		local data = f:read("*a")
		f:close()
		for _, file in ipairs({ "Scripts/" .. def.script, "UnitTextures/" .. def.buildinggrounddecaltype, "UnitPics/" .. name .. ".png",
			"UnitTextures/timber_works.png", "UnitTextures/timber_works2.png", "UnitTextures/" .. def.customparams.normaltex:match("[^/]+$") }) do
			local g = io.open(file, "rb")
			check(g, file .. " exists")
			if g then g:close() end
		end
		check(data:find("timber_works.png", 1, true), name .. " uses the timber yard's picture")
		local pieces = { "1", "2", "3", "4", "log1", "log2", "log3" }
		for _, more in ipairs(name == "saw_pit" and { "timber1", "timber4", "saw" } or { "log5" }) do pieces[#pieces + 1] = more end
		for _, station in ipairs(def.customparams.stations or {}) do pieces[#pieces + 1] = station.at end
		for _, piece in ipairs(pieces) do check(data:find(piece .. "%z"), name .. " has a piece " .. piece) end
	end
	for name, goods in pairs({ log_stack = "logs", wood_store = "firewood", drying_shed = "timber" }) do
		local def = defs[name]
		local cp = serialize(def.customparams)
		check(cp.object == "storepart" and cp.partof == "woodmans_shelter" and cp.nobuild, "the " .. name .. " is a store of the shelter's")
		check(def.yardmap == ("o"):rep(def.footprintx * def.footprintz), name .. "'s yardmap fits its footprint")
		local each = goods ~= "timber" -- there is a piece for each one
		local maker = each and shelter or pit
		check(table.unserialize(cp.stores)[goods] > table.unserialize(serialize(maker.customparams).stores)[goods], name .. " holds more than where they are made")
		check(def.usebuildinggrounddecal and def.buildinggrounddecalsizex > def.footprintx and def.buildinggrounddecalsizey > def.footprintz, name .. "'s ground goes all round it")
		for _, file in ipairs({ "UnitPics/" .. name .. ".png", "Scripts/" .. def.script, "UnitTextures/" .. def.buildinggrounddecaltype }) do
			local f = io.open(file, "rb")
			check(f, file .. " exists")
			if f then f:close() end
		end
		local f = assert(io.open("Objects3d/Building/" .. name .. ".s3o", "rb"))
		local data = f:read("*a")
		f:close()
		check(data:find("timber_works.png", 1, true), name .. " uses the timber yard's picture")
		-- what is in it is seen: run the script with this much in stock, and see what shows
		local holds, count = table.unserialize(cp.stores)[goods], 12
		if each then count = holds end
		local pieceName = ({ logs = "log", firewood = "faggot", timber = "timber" })[goods]
		local known = {}
		local function Seen(stock)
			local hidden, all = {}, 0
			local env
			env = setmetatable({
				script = {}, unitID = 1, unitDef = { name = name, customParams = cp },
				piece = function(p) 
					if known[p] == nil then known[p] = data:find(p .. "\0", 1, true) ~= nil end -- (a slow search: once for each)
					return known[p] and p or nil
				end,
				Show = function(p) hidden[p] = nil end, Hide = function(p) hidden[assert(p)] = true end,
				Sleep = function() coroutine.yield() end, StartThread = function() end,
				GG = { GetObjectFromID = function() return { Stock = function(_, what) return what == goods and stock or 0 end } end },
				Spring = { GetUnitHealth = function() return 1, 1, 0, 0, 1 end, SetUnitHealth = function() end },
			}, { __index = _G })
			env.include = function(file) assert(loadfile("Scripts/" .. file, "t", env))() end
			env.include(def.script)
			local co = coroutine.create(env.script.Create)
			for _ = 1, 4 do assert(coroutine.resume(co)) end
			for i = 1, count do if not hidden[pieceName .. i] then all = all + 1 end end
			return all
		end
		check(Seen(0) == 0 and Seen(1) == 1 and Seen(holds - (each and 1 or 5)) == count - 1 and Seen(holds) == count, name .. " shows how much is in it")
		if each then for n = 0, holds do check(Seen(n) == n, name .. ", a piece for each one: " .. n) end end
	end
	check(pit.customparams.maxworkers == 3, "two at the saw, and one to fetch and carry")
	check(#pit.customparams.stations == 2 and pit.holdsteady and pit.releaseheld, "two stand in the pit, facing as they should, and live if it goes")
	check(#table.unserialize(serialize(pit.customparams).stations) == 2, "and the game can read where")
	for _, station in ipairs(pit.customparams.stations) do
		local thing = dofile("LuaRules/Configs/carried.lua")[station.pose]
		check(thing and dofile("LuaRules/Configs/folk_walk.lua").folk_male.work[thing.pose], "there is a pose " .. station.pose)
	end
	check(not marker.customparams.costs, "a marker is free")
	check(io.open("Scripts/" .. marker.script, "rb"), "and has a script")
	local cp = serialize(pit.customparams)
	local recipe, stores = table.unserialize(cp.recipe), table.unserialize(cp.stores)
	check(recipe.output == "timber" and recipe.inputs.logs and stores.logs and stores.timber, "logs in, timber out")
	check(table.unserialize(serialize(defs.warehouse.customparams).stores).logs, "a warehouse holds logs")
	local seen = 0
	VFS = VFS or {}
	local include = VFS.Include
	VFS.Include = dofile
	local called = {
		mature = "%s", pole = "%s", sapling = "%s sapling", stump = "%s stump", young = "Young %s", growing = "Young %s",
		stool = "%s stool", shoots = "%s coppice", regrown = "%s coppice", coppice = "%s coppice", felled = "Felled %s",
	}
	for name, def in pairs(dofile("Features/Trees.lua")) do
		seen = seen + 1
		local f = io.open("Objects3d/" .. def.object, "rb")
		check(f, name .. " has a model: " .. def.object)
		if f then
			local data = f:read("*a")
			f:close()
			check(data:find("trees.png", 1, true) and data:find("trees2.png", 1, true), name .. " uses the trees' picture")
		end
		check(def.customParams.treeshader == "yes" and def.customParams.normaltex, name .. " is drawn as a tree")
		check((def.customParams.uniformbin == "treestill") == (name:find("_felled$") ~= nil or name:find("_stool_") ~= nil or name:find("_stump_") ~= nil), name .. ": all but the felled, the stools and the stumps sway")
		local kind, stage = name:match("^tree_(%l+)_(%l+)")
		local expected = called[stage]:format(kind == "pine" and "Scots pine" or kind):gsub("^%l", string.upper)
		check(def.description == expected, name .. " is called " .. expected .. ", not " .. tostring(def.description))
		check(def.noselect and def.customParams.tipheight > 0 and def.customParams.tipradius >= 5, name .. " can be pointed at, but not clicked")
		check((def.customParams.tiplength ~= nil) == (stage == "felled"), name .. ": only the felled lie down")
		check(def.blocking == (name:find("_mature_") ~= nil or name:find("_pole_") ~= nil or name:find("^tree_%l+_coppice_") ~= nil), name .. ": only the grown ones are in the way")
	end
	VFS.Include = include
	check(seen == 7 * (6 * 2 + 1) + 6 * 4 * 2, "seven kinds, two of each at every stage, and one felled; and all but the pine coppiced: " .. seen)
	for _, texture in ipairs({ "trees", "trees2", "trees_normal" }) do
		local f = io.open("UnitTextures/" .. texture .. ".png", "rb")
		check(f, texture .. " exists")
		if f then f:close() end
	end
end
-- collision volumes fit the models: round all of what stands above ground (within half an elmo), and
-- not much more. Without one, or if it is no bigger than 1 1 1, the engine uses a sphere
do
	-- the extent of an s3o's pieces, relative to the model's middle. only: that piece alone
	local function Extent(path, only)
		local f = assert(io.open(path, "rb")); local d = f:read("*a"); f:close()
		local _, _, mx, my, mz, root = string.unpack("<fffffI4", d, 17)
		local mid = { mx, my, mz }
		local lo, hi = { 1e9, 1e9, 1e9 }, { -1e9, -1e9, -1e9 }
		local function Piece(at, ox, oy, oz)
			local name, children, childAt, vertices, vertexAt = string.unpack("<I4I4I4I4I4", d, at + 1)
			local x, y, z = string.unpack("<fff", d, at + 41)
			local o = { ox + x, oy + y, oz + z }
			if not only or string.unpack("z", d, name + 1) == only then
				for i = 0, vertices - 1 do
					local v = { string.unpack("<fff", d, vertexAt + 32 * i + 1) }
					for k = 1, 3 do
						local p = v[k] + o[k]
						if k == 2 then p = math.max(p, 0) end
						lo[k], hi[k] = math.min(lo[k], p - mid[k]), math.max(hi[k], p - mid[k])
					end
				end
			end
			for i = 0, children - 1 do Piece((string.unpack("<I4", d, childAt + 4 * i + 1)), o[1], o[2], o[3]) end
		end
		Piece(root, 0, 0, 0)
		return lo, hi
	end
	local function Three(text)
		local t = {}
		for n in (text or "0 0 0"):gmatch("%S+") do t[#t + 1] = tonumber(n) end
		return t
	end
	local function Fits(name, object, kind, scales, offsets, only)
		local lo, hi = Extent("Objects3d/Building/" .. object:lower():gsub("^building/", ""), only)
		scales, offsets = Three(scales), Three(offsets)
		check(#scales == 3 and #offsets == 3 and (kind == "box" or kind == "cylY"), name .. " has a collision volume")
		for k = 1, 3 do
			local a, b = offsets[k] - scales[k] / 2, offsets[k] + scales[k] / 2
			check(a <= lo[k] + 0.5 and b >= hi[k] - 0.5, name .. "'s volume is round its model, axis " .. k)
			-- (the gate's is a cylinder, for whichever way it faces)
			check(name == "field_gate" or (a >= lo[k] - 1 and b <= hi[k] + 1), name .. "'s volume is no bigger than it need be, axis " .. k)
		end
	end
	local pieceOf = { field_post = "base", coppice_marker = "peg" } -- what is seen of it
	for _, name in ipairs({ "field_gate", "field_post", "coppice_marker" }) do
		local def = defs[name]
		Fits(name, def.objectname, def.collisionvolumetype, def.collisionvolumescales, def.collisionvolumeoffsets, pieceOf[name])
		check(Three(def.selectionvolumescales)[1] >= 16 and def.selectionvolumeoffsets, name .. " is easy to click on")
	end
	-- (not the trees: only their trunks are to be bumped into)
	for name, fd in pairs(dofile("Features/Fences.lua")) do
		Fits(name, fd.object, fd.collisionVolumeType, fd.collisionVolumeScales, fd.collisionVolumeOffsets)
	end
end
-- the windmill
check(defs.mill.objectname == "building/post_mill.s3o" and defs.mill.script == "Post_Mill.lua", "the mill has its own model and script")
check(defs.mill.windgenerator > 0 and defs.mill.windgenerator < 0.01, "the mill is told about the wind, and makes no energy to speak of")
do
	local f = io.open("Objects3d/Building/post_mill.s3o", "rb")
	check(f ~= nil, "the mill's model exists")
	local data = f and f:read("*a") or ""
	if f then f:close() end
	for _, texture in ipairs({ "post_mill.png", "post_mill2.png" }) do
		check(data:find(texture, 1, true), "the mill uses " .. texture)
		local t = io.open("UnitTextures/" .. texture, "rb")
		check(t ~= nil, texture .. " exists")
		if t then t:close() end
	end
	-- whoever pushes it round has a place on each side of the tail, and a way of doing it
	check(defs.mill.holdsteady and defs.mill.releaseheld, "they face as they should, and live if it goes")
	local stations = table.unserialize(serialize(defs.mill.customparams).stations)
	check(#stations == 2 and not defs.mill.customparams.maxworkers, "two places, and still two workers")
	for _, station in ipairs(stations) do
		check(station.called == true and data:find(station.at .. "%z"), "wanted only now and then, at a piece it has: " .. station.at)
		for who, walk in pairs(dofile("LuaRules/Configs/folk_walk.lua")) do check(walk.push[dofile("LuaRules/Configs/carried.lua")[station.pose].pose], who .. " can " .. station.pose) end
	end
	-- its solid part is where the roundhouse is, and its yardmap says the same
	local x, z, map = defs.mill.footprintx, defs.mill.footprintz, defs.mill.yardmap
	check(#map == x * z, "the mill's yardmap fits its footprint")
	local solid = table.unserialize(serialize(defs.mill.customparams).solid)
	for row = 1, z do
		for col = 1, x do
			local dx, dz = (col - 0.5 - x / 2) * 16 - solid.x, (row - 0.5 - z / 2) * 16 - solid.z
			local inside = math.max(math.abs(dx), math.abs(dz)) < solid.size / 2
			check(map:sub((row - 1) * x + col, (row - 1) * x + col) == (inside and "o" or "u"), "the mill's yardmap at " .. col .. ", " .. row)
		end
	end
	for _, name in ipairs({ "base", "buck", "shaft", "1", "2", "3", "4", "5" }) do
		check(data:find(name .. "\0", 1, true), "the mill has a piece " .. name)
	end
end
-- the bakehouse
do
	local def = defs.bakehouse
	check(def.footprintx == 5 and def.footprintz == 3 and def.yardmap == ("o"):rep(15), "the bakehouse is 5 x 3 and solid")
	local f = io.open("Objects3d/Building/communal_bakehouse.s3o", "rb")
	local data = f and f:read("*a") or ""
	if f then f:close() end
	check(def.objectname == "building/communal_bakehouse.s3o" and #data > 0, "the bakehouse has its own model")
	for _, texture in ipairs({ "town_stone.png", "town_stone2.png" }) do
		check(data:find(texture, 1, true), "the bakehouse uses " .. texture)
		local t = io.open("UnitTextures/" .. texture, "rb")
		check(t ~= nil, texture .. " exists")
		if t then t:close() end
	end
	local pieces = { "base", "1", "2", "3", "4", "smoke", "year1_1", "year2_8", "year2_9" }
	for i = 0, 9 do pieces[#pieces + 1] = "year3_" .. i; pieces[#pieces + 1] = "year4_" .. i end
	for _, name in ipairs(pieces) do check(data:find(name .. "\0", 1, true), "the bakehouse has a piece " .. name) end
	check(dofile("effects/chimney_smoke.lua").chimney_smoke.puff.properties, "there is smoke for its chimney")
end
-- the builder's yard
check(defs.log_buildersyard.script == "Builders_Yard.lua", "the yard has its own script")
do
	local f = io.open("Objects3d/Building/log_buildersyard.s3o", "rb")
	local data = f and f:read("*a") or ""
	if f then f:close() end
	for _, texture in ipairs({ "log_buildersyard.png", "log_buildersyard2.png" }) do
		check(data:find(texture, 1, true), "the yard uses " .. texture)
		local t = io.open("UnitTextures/" .. texture, "rb")
		check(t ~= nil, texture .. " exists")
		if t then t:close() end
	end
	for i = 1, 5 do
		check(data:find("brick" .. i .. "\0", 1, true) and data:find("timber" .. i .. "\0", 1, true), "the yard has pile " .. i .. " of each")
	end
end
-- the mile marker: its lettering is on pieces that can be hidden
check(defs.milestone.objectname == "building/milestone.s3o" and defs.milestone.customparams.nobuild == true, "the mile marker has its own model, and is not in the build menu")
check(defs.milestone.customparams.object == "milestone" and not defs.milestone.customparams.costs, "the mile marker takes no workers and costs nothing")
check(#defs.milestone.yardmap == defs.milestone.footprintx * defs.milestone.footprintz, "the mile marker's yardmap fits")
do
	local f = io.open("Objects3d/Building/milestone.s3o", "rb")
	check(f ~= nil, "the mile marker's model exists")
	local data = f and f:read("*a") or ""
	if f then f:close() end
	for _, texture in ipairs({ "milestone.png", "milestone2.png" }) do
		check(data:find(texture, 1, true), "the mile marker uses " .. texture)
		local t = io.open("UnitTextures/" .. texture, "rb")
		check(t ~= nil, texture .. " exists")
		if t then t:close() end
	end
	for _, name in ipairs({ "base", "names_road", "names_left", "names_right" }) do
		check(data:find(name .. "\0", 1, true), "the mile marker has a piece " .. name)
	end
end
-- normal maps, for the unit shaders (LuaRules/Gadgets/cus_gl4.lua)
local function CheckNormal(name, path)
	local f = path and io.open((path:gsub("^unittextures/", "UnitTextures/")), "rb")
	check(f ~= nil, name .. "'s normal map exists: " .. tostring(path))
	if f then f:close() end
end
for _, name in ipairs({ "cottage", "mill", "log_buildersyard", "field_gate", "field_post", "milestone" }) do
	CheckNormal(name, defs[name].customparams.normaltex)
end
for name, def in pairs(dofile("Features/Fences.lua")) do CheckNormal(name, def.customParams.normaltex) end
-- the fence is drawn as the gate and posts are
local bins = dofile("LuaRules/Configs/cus_defs.lua")
for name, def in pairs(dofile("Features/Fences.lua")) do
	check(bins[def.customParams.uniformbin] ~= nil, name .. "'s uniform bin exists")
end
for k, v in pairs(bins.defaultunit) do check(bins.fence[k] == v, "fences match units: " .. k) end
-- ground plates: the picture is there, and covers the footprint
for name, def in pairs(defs) do
	if def.usebuildinggrounddecal and def.buildinggrounddecaltype:find("_plate") then
		local f = io.open("UnitTextures/" .. def.buildinggrounddecaltype, "rb")
		check(f ~= nil, name .. "'s ground plate exists")
		if f then f:close() end
		check(def.buildinggrounddecalsizex >= def.footprintx and def.buildinggrounddecalsizey >= def.footprintz, name .. "'s ground plate covers its footprint")
	end
end
check(defs.cottage.buildinggrounddecaltype == "res_cottage_plate.png", "the cottage has a ground plate")
check(defs.mill.buildinggrounddecaltype == "post_mill_plate.png", "the mill has a ground plate")
-- fence panels: a model for each, of the length it says
local fences = 0
for name, def in pairs(dofile("Features/Fences.lua")) do
	fences = fences + 1
	check(def.blocking == false and def.reclaimable == false and def.upright, name .. " is only for show")
	local f = io.open("Objects3d/Building/" .. def.object:match("[^/]+$"), "rb")
	check(f ~= nil, name .. "'s model file exists")
	if f then
		local data = f:read("*a")
		f:close()
		check(data:find("field_gate.png", 1, true), name .. " has its texture")
	end
end
check(fences == 16, "a stake, and rails of every length from 4 to 32")
-- A composite site's parts. The yard builds them: an anchor has a yardmap, and a building with
-- a yardmap and build options is a factory to the engine, so it has none
do
	-- The windmill's test part, mill_waterwheel, is disabled (Units/Production.lua does not return
	-- it), so there are no checks of its rules here; add them back with it. Any part that is
	-- in the game still has to belong to a unitdef that is there, and be kept out of the yard's menu.
	check(defs.mill_waterwheel == nil, "the waterwheel is disabled: it is not in the game")
	for name, def in pairs(defs) do
		if def.customparams and def.customparams.object == "sitepart" then
			check(defs[def.customparams.partof], name .. "'s anchor is a unitdef")
			check(def.customparams.nobuild, name .. " is not in the yard's menu")
		end
	end
	local post = {}
	for name, def in pairs(defs) do post[name] = def end
	local saved = UnitDefs
	UnitDefs = post
	local ok, err = pcall(dofile, "GameData/unitdefs_post.lua")
	check(ok, "unitdefs_post runs: " .. tostring(err))
	UnitDefs = saved
	if ok then
		local function has(list, name) for _, v in ipairs(list or {}) do if v == name then return true end end end
		check(post.mill.buildoptions == nil and not post.mill.builder, "the mill is not a builder: with a yardmap it would be a factory")
		check(has(post.log_buildersyard.buildoptions, "mill") and not has(post.log_buildersyard.buildoptions, "mill_waterwheel"), "the yard builds the mill, and no part of it while the waterwheel is disabled")
		for name, def in pairs(post) do
			if def.customparams and def.customparams.object == "sitepart" then
				check(has(post.log_buildersyard.buildoptions, name), "the yard builds the part " .. name .. " (the build menu hides it there, and offers it from the anchor)")
			end
		end
	end
end

-- unitdefs_post.lua: gfx_sites.lua finds the picture of a building's ground plate in its customParams
do
	UnitDefs = defs
	dofile("GameData/unitdefs_post.lua")
	for name, def in pairs(defs) do
		local plate = def.customparams and def.customparams.groundplate
		check(plate == (def.usebuildinggrounddecal and def.buildinggrounddecaltype or nil), name .. " says what its ground plate is, if it has one")
		check(not plate or io.open("UnitTextures/" .. plate, "rb"), name .. " has the picture")
	end
	check(defs.cottage.customparams.groundplate == "res_cottage_plate.png", "the cottage has its own")
end

-- the folk's speed: roads are scaled so that none is above 1.0 (LuaRules/Includes/roadgrades.lua), so a folk's
-- maxVelocity is FASTEST x the old 0.6 elmos a frame, and the ground it walks on is SCALE (= 1 / FASTEST) of normal
do
	local Grades = dofile("LuaRules/Includes/roadgrades.lua")
	check(math.abs(Grades.FASTEST - 2.5) < 1e-12 and math.abs(Grades.SCALE - 0.4) < 1e-12, "the grades give a scale of 0.4 (fastest 2.5)")
	for _, name in ipairs({ "folk_male", "folk_female", "folk_builder" }) do
		local def = defs[name]
		check(def and def.movementclass == "folk", name .. " is of the folk movement class")
		check(math.abs(def.maxvelocity * Grades.SCALE - 0.6) < 1e-9, name .. ": maxVelocity x scale is the old 0.6 elmos a frame (18 a second): " .. tostring(def and def.maxvelocity))
		check(math.abs(def.maxvelocity - 1.5) < 1e-9, name .. " has maxVelocity 1.5")
		check(math.abs(tonumber(def.customparams.groundspeedmod) - Grades.SCALE) < 1e-12, name .. " says what bare ground's speed is (groundspeedmod)")
	end
	check(defs.boat.maxvelocity == 1.6, "the boat is moved by its script, not by the terrain: its speed is untouched")
end

-- the shader settings that units ask for exist, and the options in them are the shader's
do
	local bins = dofile("LuaRules/Configs/cus_defs.lua")
	for name, def in pairs(defs) do
		local bin = def.customparams and def.customparams.uniformbin
		check(not bin or bins[bin], name .. "'s uniformbin is in cus_defs.lua")
	end
	check(defs.cottage.customparams.uniformbin == "stonebuilding" and defs.bakehouse.customparams.uniformbin == "stonebuilding", "cottages and bakehouses differ")
	local stone, plain = bins.stonebuilding, bins.defaultunit
	check(stone.bitOptions == plain.bitOptions + 256 + 8192 and stone.baseVertexDisplacement > 0 and stone.colourVariation > 0, "in shape and in colour")
	for _, file in ipairs({ "vert", "frag" }) do
		local f = assert(io.open("ModelMaterials_GL4/templates/cus_gl4." .. file .. ".glsl")); local s = f:read("*a"); f:close()
		check(s:find("#define OPTION_VARY_SHAPE 8\n", 1, true) and s:find("#define OPTION_VARY_COLOUR 13\n", 1, true), "the " .. file .. " shader has the same numbers for them")
	end
	check(defs.weavers_cottages.customparams.uniformbin == "stonebuilding", "and the weavers'")
	-- it bends them by the place in the piece: so what is seen has to have its origin at the model's; and there must be points to bend
	for _, model in ipairs({ "res_cottage", "communal_bakehouse", "res_weavers" }) do
		local f = assert(io.open("Objects3d/Building/" .. model .. ".s3o", "rb")); local d = f:read("*a"); f:close()
		local int = function(at) return (string.unpack("<i4", d, at + 1)) end
		local longest = 0
		local function Walk(at)
			local verts, vp, n, tp = int(at + 12), int(at + 16), int(at + 28), int(at + 32)
			local ox, oy, oz = string.unpack("<fff", d, at + 41)
			check(n == 0 or (ox == 0 and oy == 0 and oz == 0), model .. ": a piece that is seen is at the origin")
			for t = 0, n / 3 - 1 do
				local p = {}
				for k = 0, 2 do p[k] = { string.unpack("<fff", d, vp + 32 * int(tp + 4 * (3 * t + k)) + 1) } end
				for k = 0, 2 do local a, b = p[k], p[(k + 1) % 3]; longest = math.max(longest, (a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2) end
			end
			for i = 0, int(at + 4) - 1 do Walk(int(int(at + 8) + 4 * i)) end
		end
		Walk(int(36))
		check(longest <= 15.01 ^ 2, model .. ": Tools/art/town/subdivide.py has divided its long edges: " .. longest ^ 0.5)
	end
end

-- volumes, as unitdefs_post leaves them (last, as it turns customParams into strings)
do
	UnitDefs = defs
	VFS = VFS or {}
	local include = VFS.Include
	VFS.Include = function(path) return dofile(path) end
	dofile("GameData/unitdefs_post.lua")
	VFS.Include = include
	local function xyz(text) local x, y, z = tostring(text):match("(%S+)%s+(%S+)%s+(%S+)"); return tonumber(x), tonumber(y), tonumber(z) end
	for _, name in ipairs({ "cottage", "weavers_cottages", "bakehouse", "woodmans_shelter", "saw_pit", "log_stack", "wood_store", "drying_shed", "milestone", "log_buildersyard" }) do
		local ud = defs[name]
		local x, y, z = xyz(ud.collisionvolumescales)
		local sx, sy, sz = xyz(ud.selectionvolumescales)
		check(ud.collisionvolumetype == "box" and ud.selectionvolumetype == "box", name .. " has boxes")
		check(sx and sx > x and sy > y and sz > z and sx <= x + 8, name .. "'s box to click on is slightly larger")
		if name ~= "cottage" then check(ud.selectionvolumeoffsets == ud.collisionvolumeoffsets, "and in the same place") end
	end
	local _, _, deep = xyz(defs.cottage.selectionvolumescales); local _, _, back = xyz(defs.cottage.selectionvolumeoffsets)
	check(back - deep / 2 <= -31 and back + deep / 2 >= 23, "a cottage's lean-to can be clicked on")
	check(defs.field_post.selectionvolumescales == "16 32 16", "one with a selection volume of its own keeps it")
	-- the cottage's box stands on the ground and reaches the ridge
	local f = assert(io.open("Objects3d/Building/res_cottage.s3o", "rb")); local d = f:read("*a"); f:close()
	local mid = string.unpack("<f", d, 29)
	local _, y = xyz(defs.cottage.collisionvolumescales); local _, up = xyz(defs.cottage.collisionvolumeoffsets)
	check(math.abs(mid + up - y / 2) < 1 and math.abs(mid + up + y / 2 - 39.2) < 2, "the cottage's box goes from the ground to the ridge")
end

print(failed == 0 and "unitdefs: ok" or (failed .. " failed"))
os.exit(failed == 0 and 0 or 1)
