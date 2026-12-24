-- texlua tests/test_utilities.lua
local failed = 0
local function check(cond, msg) if not cond then failed = failed + 1; print("FAIL " .. msg) end end

local calls = {}
Spring = { MoveCtrl = {
	SetRotation = function(id, x, y, z) calls[#calls + 1] = { "rot", x, y, z } end,
	SetRotationVelocity = function(id, x, y, z) calls[#calls + 1] = { "vel", x, y, z } end,
} }
loadstring = loadstring or load
unpack = unpack or table.unpack

-- included once per place that wants the table helpers: the sign flip must not stack
for _ = 1, 3 do dofile("LuaRules/Includes/utilities.lua") end
Spring.MoveCtrl.SetRotation(1, 1, 2, 3)
Spring.MoveCtrl.SetRotationVelocity(1, 0, 5, 0)
check(calls[1][2] == -1 and calls[1][3] == -2 and calls[1][4] == -3, "SetRotation flipped exactly once")
check(calls[2][3] == -5, "SetRotationVelocity flipped exactly once")

-- no MoveCtrl (unitdefs Lua state): loads cleanly and creates nothing
Spring = {}
dofile("LuaRules/Includes/utilities.lua")
check(Spring.MoveCtrl == nil, "does not invent MoveCtrl")

print(failed == 0 and "utilities: ok" or (failed .. " failed"))
os.exit(failed == 0 and 0 or 1)
