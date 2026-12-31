-- Unit scripts are synced, and can call only what the engine gives to synced Lua. The stubs in the other tests have whatever they
-- are given, so they do not notice (31 Dec: Cottage.lua called GetUnitSelectionVolumeData, which is unsynced).
-- synced_functions.txt is the names registered in rts/Lua/LuaSyncedRead.cpp and LuaSyncedCtrl.cpp of RecoilEngine (master, 31 Dec 2026).
-- From the repo root:  texlua tests/test_scripts_synced.lua
local known = { Echo = true, Log = true, UnitScript = true, MoveCtrl = true } -- (from elsewhere)
for name in assert(io.open("tests/synced_functions.txt")):read("*a"):gmatch("%S+") do known[name] = true end
local failed = 0
local function check(ok, what) if not ok then failed = failed + 1; print("FAIL " .. what) end end
check(known.GetUnitPosition and known.SetUnitCollisionVolumeData and not known.GetUnitSelectionVolumeData, "the list is right")
local n = 0
for file in io.popen("ls Scripts/*.lua"):lines() do
	local text = assert(io.open(file)):read("*a"):gsub("%-%-%[%[.-%]%]", ""):gsub("%-%-[^\n]*", "")
	n = n + 1
	for name in text:gmatch("Spring%.([%w_]+)") do check(known[name], file .. " calls Spring." .. name .. ", which synced Lua does not have") end
	check(not text:find("Spring%s*%["), file .. " looks up a Spring function by a name it makes: write it out, so that this test can see it")
end
check(n > 10, "there are scripts")
print(failed == 0 and "scripts synced: ok" or (failed .. " failed"))
os.exit(failed == 0 and 0 or 1)
