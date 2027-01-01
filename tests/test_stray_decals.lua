-- texlua tests/test_stray_decals.lua
-- The Lua ground decals that an engine save brings back: runs the real gfx_stray_decals.lua with a stand-in for the engine
local failed = 0
local function check(cond, msg) if not cond then failed = failed + 1; print("FAIL " .. msg) end end

local function Run(decals, without)
	local said = {}
	local env = setmetatable({
		gadget = {}, gadgetHandler = { IsSyncedCode = function() return false end, RemoveCallIn = function() end },
		UnitDefs = { { customParams = { groundplate = "clamp_plate.png" } }, { customParams = {} } },
		Spring = {
			GetAllGroundDecals = function() local ids = {}; for id in pairs(decals) do ids[#ids + 1] = id end return ids end,
			GetGroundDecalType = function(id) return decals[id].type end,
			SetGroundDecalAlpha = function(id, alpha) decals[id].alpha = alpha end,
			DestroyGroundDecal = function(id) assert(decals[id].alpha == 0, "hidden first"); decals[id] = nil end,
			GetGroundDecalOwner = function(id) return decals[id].owner end,
			GetUnitDefID = function(unitID) return ({ [50] = 1, [51] = 2 })[unitID] end,
			GetGroundDecalTexture = function(id, main) return decals[id][main and "main" or "norm"] end,
			SetGroundDecalTexture = function(id, name, main)
				if name:find("_normal") then return false end -- (there is none)
				decals[id][main and "main" or "norm"] = name
				return true
			end,
			Echo = function(text) said[#said + 1] = text end,
		},
	}, { __index = _G })
	if without then env.Spring[without] = nil end
	local path = "LuaRules/Gadgets/gfx_stray_decals.lua"
	if setfenv then setfenv(assert(loadfile(path)), env)() else assert(loadfile(path, "t", env))() end
	env.gadget:Initialize(); env.gadget:Update()
	return said, env.gadget:GetInfo().layer
end

local decals = { [3] = { type = "lua", alpha = 1 }, [4] = { type = "plate", alpha = 1 }, [9] = { type = "lua", alpha = 1 }, [10] = { type = "track", alpha = 1 } }
local said, layer = Run(decals)
check(not decals[3] and not decals[9], "those made by Lua go")
check(decals[4] and decals[4].alpha == 1 and decals[10], "and the engine's own stay")
check(#said == 1 and said[1]:find("2 old"), "it says how many")
check(#Run({}) == 0, "a new game: nothing to say")
check(#Run({ [1] = { type = "lua" } }, "GetAllGroundDecals") == 0, "no error in an engine without the call")

-- The engine's plates: the picture that the unitdef says, whatever the save made of it
decals = { [1] = { type = "plate", owner = 50, main = "maindecal_8", norm = "x" }, [2] = { type = "plate", owner = 50, main = "clamp_plate.png", norm = "its own" },
	[3] = { type = "plate", owner = 51, main = "a" }, [4] = { type = "plate", main = "b" }, [5] = { type = "plate", owner = 40000, main = "c" } }
said = Run(decals)
check(decals[1].main == "clamp_plate.png" and decals[1].norm == "%FB_NORM%", "the wrong picture is put right, and its bumps")
check(decals[2].norm == "its own", "one that is right is left alone")
check(decals[3].main == "a" and decals[4].main == "b" and decals[5].main == "c", "no plate in the unitdef, no owner, a feature's")
check(#said == 1 and said[1]:find("1 ground plates"), "it says how many")

-- It has to come before every gadget that makes them
local list = io.popen("grep -l CreateGroundDecal LuaRules/Gadgets/*.lua")
for path in list:lines() do
	local other = tonumber(assert(io.open(path)):read("*a"):match("layer%s*=%s*(%-?%d+)")) or 0
	check(layer < other, path .. " starts before the old decals are cleared")
end
list:close()

print(failed == 0 and "stray_decals: ok" or failed .. " failed")
os.exit(failed == 0 and 0 or 1)
