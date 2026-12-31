--------------------------------------------------------------------------------
-- Road grades: the ONE table of terrain-type speeds for roads, and the scale that follows from it.
-- Pure Lua, no Spring global, so that gamedata (BaseClasses/Units/Folk.lua, through VFS.Include),
-- the gadgets (world_roads.lua, spike_roads.lua, roadpaint.lua) and the tests all read the same numbers.
--
-- WHY A SCALE. Recoil's HAPFS pathfinder bounds its search with the map's fastest terrain speed,
-- read ONCE when the path manager is built (before any gadget runs): 1.0 on Moro. A road faster than
-- that is mostly ignored by path planning (Moro, real HAPFS, 31 Dec 2026: folk walked straight even at
-- 2.5 x; with every speed <= 1.0 they followed the road). So nothing may exceed 1.0:
--   * the fastest grade is made exactly 1.0, every other grade and every terrain type of the map is
--     divided by the same number (Grades.FASTEST), bare ground (1.0 on Moro) becoming 1 / FASTEST;
--   * the folk's maxVelocity is multiplied by FASTEST in their unit definition, so on bare ground they
--     walk exactly as before, and on a road of ratio r they walk r x as fast as before.
-- `ratio` below is relative to bare ground (as before the scale); the speed set in the engine is
-- ratio / FASTEST.
--------------------------------------------------------------------------------

local Grades = {}

-- The grades, slowest first. type: the terrain type index (nothing on Moro uses 200 and 201).
Grades.LIST = {
	{ name = "track", type = 200, ratio = 1.5 },
	{ name = "fast", type = 201, ratio = 2.5 },
}

local fastest = 1 -- (bare ground counts: a grade below 1.0 would not change the maximum)
for _, grade in ipairs(Grades.LIST) do
	if grade.ratio > fastest then fastest = grade.ratio end
end

Grades.FASTEST = fastest   -- the ratio of the fastest grade: the folk's speed factor
Grades.SCALE = 1 / fastest -- what every terrain speed on the map is multiplied by; bare ground's speed afterwards

-- The speed to set in the engine for a ratio to bare ground (a division, so the fastest is exactly 1.0)
function Grades.Speed(ratio) return ratio / fastest end

-- type -> ratio, for the code that looks a grade up by its type
Grades.RATIO = {}
Grades.BY_NAME = {}
for _, grade in ipairs(Grades.LIST) do
	Grades.RATIO[grade.type] = grade.ratio
	Grades.BY_NAME[grade.name] = grade
end

return Grades
