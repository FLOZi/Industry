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
end
check(defs.mill and defs.bakery, "mill and bakery are defined")
check(defs.mill.customparams.baseclass == "Building", "buildings from Production.lua are build options")

print(failed == 0 and "unitdefs: ok" or (failed .. " failed"))
os.exit(failed == 0 and 0 or 1)
