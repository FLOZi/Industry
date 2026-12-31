-- SPIKE ONLY (LuaRules/Gadgets/spike_roads.lua, `ind_road_detour fp=N`): copies of folk_male that differ in nothing but the
-- footprint (footprintX/Z = N), same moveDef ("folk"), speed and script, so that the road spike can tell whether a unit's
-- footprint straddling the edge of a narrow road costs it speed. Nothing in the game spawns them; the real folk are in Folk.lua.
-- (The engine's footprint is footprintX x 16 elmos, minimum 1: folk_male's own is 1, which the engine reports as 2 x 2 squares
-- of 8 elmos. So fp=1 is the SAME footprint as folk_male, a control; fp=2 and fp=3 are bigger. A SMALLER one does not exist.)
local function Test(n)
	return Folk:New{
		description		= "Spike test folk, footprint " .. n,
		objectName		= "folk/folk_man.s3o",
		buildPic		= "folk_male.png",
		footprintX		= n,
		footprintZ		= n,
		customParams = { normaltex = "unittextures/folk_normal.png" },
	}
end

return lowerkeys({
	["folk_test_fp1"] = Test(1),
	["folk_test_fp2"] = Test(2),
	["folk_test_fp3"] = Test(3),
})
