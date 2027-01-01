-- texlua tests/test_stray_decals.lua
-- The Lua ground decals that an engine save brings back: runs the real gfx_stray_decals.lua with a stand-in for the engine
local failed = 0
local function check(cond, msg) if not cond then failed = failed + 1; print("FAIL " .. msg) end end

local function Run(decals, without)
	local said = {}
	local env = setmetatable({
		gadget = {}, gadgetHandler = { IsSyncedCode = function() return false end },
		Spring = {
			GetAllGroundDecals = function() local ids = {}; for id in pairs(decals) do ids[#ids + 1] = id end return ids end,
			GetGroundDecalType = function(id) return decals[id].type end,
			SetGroundDecalAlpha = function(id, alpha) decals[id].alpha = alpha end,
			DestroyGroundDecal = function(id) assert(decals[id].alpha == 0, "hidden first"); decals[id] = nil end,
			Echo = function(text) said[#said + 1] = text end,
		},
	}, { __index = _G })
	if without then env.Spring[without] = nil end
	local path = "LuaRules/Gadgets/gfx_stray_decals.lua"
	if setfenv then setfenv(assert(loadfile(path)), env)() else assert(loadfile(path, "t", env))() end
	env.gadget:Initialize()
	return said, env.gadget:GetInfo().layer
end

local decals = { [3] = { type = "lua", alpha = 1 }, [4] = { type = "plate", alpha = 1 }, [9] = { type = "lua", alpha = 1 }, [10] = { type = "track", alpha = 1 } }
local said, layer = Run(decals)
check(not decals[3] and not decals[9], "those made by Lua go")
check(decals[4] and decals[4].alpha == 1 and decals[10], "and the engine's own stay")
check(#said == 1 and said[1]:find("2 old"), "it says how many")
check(#Run({}) == 0, "a new game: nothing to say")
check(#Run({ [1] = { type = "lua" } }, "GetAllGroundDecals") == 0, "no error in an engine without the call")

-- It has to come before every gadget that makes them
local list = io.popen("grep -l CreateGroundDecal LuaRules/Gadgets/*.lua")
for path in list:lines() do
	local other = tonumber(assert(io.open(path)):read("*a"):match("layer%s*=%s*(%-?%d+)")) or 0
	check(layer < other, path .. " starts before the old decals are cleared")
end
list:close()

print(failed == 0 and "stray_decals: ok" or failed .. " failed")
os.exit(failed == 0 and 0 or 1)
