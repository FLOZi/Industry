-- texlua tests/test_gfx_yard.lua
-- The ground under the builder's yard: runs the real gfx_yard.lua with a stand-in for the engine
local failed = 0
local function check(cond, msg) if not cond then failed = failed + 1; print("FAIL " .. msg) end end

-- The fifth texture in graphics.decals is the one it asks for
local list = assert(io.open("GameData/Resources.lua")):read("*a"):match("decals = (%b{})")
local names = {}
for name in list:gmatch("'([^']+)'") do names[#names + 1] = name end
check(names[5] == "unittextures/yard_ground.png", "yard_ground.png is the fifth decal texture")
check(io.open("UnitTextures/yard_ground.png", "rb") ~= nil, "yard_ground.png exists")

local YARD = 7
local function Run(units, opts)
	opts = opts or {}
	local u = { decals = {}, count = 0, echoes = 0 }
	local nextID = 0
	local env = setmetatable({
		gadget = {}, UnitDefNames = { log_buildersyard = { id = YARD } },
		gadgetHandler = { IsSyncedCode = function() return false end },
		Spring = {
			GetAllUnits = function() local ids = {}; for id in pairs(units) do ids[#ids + 1] = id end return ids end,
			GetUnitDefID = function(id) return units[id].def end,
			GetUnitPosition = function(id) return units[id].x, 0, units[id].z end,
			GetUnitBuildFacing = function(id) return units[id].facing end,
			GetGroundHeight = function(x) return x / 10 end, -- a slope
			CreateGroundDecal = function()
				if opts.noDecals then return nil end
				nextID = nextID + 1; u.decals[nextID] = {}; u.count = u.count + 1
				return nextID
			end,
			DestroyGroundDecal = function(id) assert(u.decals[id]); u.decals[id] = nil; u.count = u.count - 1 end,
			SetGroundDecalTexture = function(id, name) u.decals[id].texture = name; return not opts.noTexture end,
			SetGroundDecalNormal = function() end,
			SetGroundDecalQuadPosAndHeight = function(id, ...) u.decals[id].quad = { ... } end,
			SetGroundDecalTextureParams = function(id, wrap) u.decals[id].wrap = wrap end,
			SetGroundDecalTint = function() end,
			SetGroundDecalAlpha = function(id, alpha) u.decals[id].alpha = alpha end,
			Echo = function() u.echoes = u.echoes + 1 end,
		},
	}, { __index = _G })
	local path = "LuaRules/Gadgets/gfx_yard.lua"
	if setfenv then setfenv(assert(loadfile(path)), env)() else assert(loadfile(path, "t", env))() end
	u.gadget = env.gadget
	u.gadget:Initialize()
	return u
end
local function near(a, b) return math.abs(a - b) < 0.01 end

local units = { [1] = { def = YARD, x = 1000, z = 500, facing = 0 }, [2] = { def = 3, x = 0, z = 0, facing = 0 } }
local u = Run(units)
check(u.count == 1, "one decal, for the yard only")
local d = u.decals[1]
check(d.texture == "maindecal_5" and d.alpha == 1 and d.wrap == 144, "the whole picture, solid")
local q = d.quad -- the corners of the picture: top left, top right, bottom right, bottom left, and the height
check(near(q[1], 928) and near(q[2], 428) and near(q[5], 1072) and near(q[6], 572), "facing south, it is the right way up")
check(q[9] > 7.2, "tall enough for the slope")
units[3] = { def = YARD, x = 0, z = 0, facing = 1 }
u.gadget:UnitCreated(3, YARD)
q = u.decals[2].quad
-- facing east the front (the bottom of the picture) is at +x, and its right is at -z
check(near(q[5], 72) and near(q[6], -72) and near(q[7], 72) and near(q[8], 72), "it turns with the yard")
u.gadget:UnitDestroyed(1); u.gadget:UnitDestroyed(2)
check(u.count == 1, "goes with the yard")
u.gadget:Shutdown()
check(u.count == 0, "nothing left behind")
check(Run(units, { noDecals = true }).count == 0, "no error with ground decals off")
local v = Run({ [1] = units[1] }, { noTexture = true })
check(v.count == 0 and v.echoes == 1, "says so if the texture is missing")

print(failed == 0 and "gfx_yard: ok" or failed .. " failed")
os.exit(failed == 0 and 0 or 1)
