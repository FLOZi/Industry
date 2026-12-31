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

-- The grades, slowest first. type: the terrain type index (nothing on Moro uses 200..203).
-- shoulderOf: the grade this one is the worn VERGE of (a road's outer cells, the crown's slope: see roadpaint.lua AddRoad).
-- A shoulder is slower than its core, so the pathfinder prefers the centreline, and never faster than it (so it can
-- never raise FASTEST). Its ratio is the default; the spike changes it at run time with Grades.SetRatio.
Grades.LIST = {
	{ name = "track", type = 200, ratio = 1.5 },
	{ name = "fast", type = 201, ratio = 2.5 },
	{ name = "fast_shoulder", type = 202, ratio = 1.8, shoulderOf = "fast" },   -- 1.8 / 2.5 = 0.72 in the engine
	{ name = "track_shoulder", type = 203, ratio = 1.25, shoulderOf = "track" }, -- 1.25 / 2.5 = 0.50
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
Grades.SHOULDER_OF = {} -- core type -> the shoulder grade { name, type, ratio, shoulderOf } of that core
for _, grade in ipairs(Grades.LIST) do
	Grades.RATIO[grade.type] = grade.ratio
	Grades.BY_NAME[grade.name] = grade
end
Grades.DEFAULT_RATIO = {} -- name -> the ratio in the table above (SetRatio changes `ratio`, never this)
for _, grade in ipairs(Grades.LIST) do
	Grades.DEFAULT_RATIO[grade.name] = grade.ratio
	if grade.shoulderOf then Grades.SHOULDER_OF[Grades.BY_NAME[grade.shoulderOf].type] = grade end
end

-- Change a SHOULDER's ratio (to bare ground) at run time, in place, so that RATIO, Speed, NormaliseSpeeds and the
-- heal all follow. Only a shoulder, and only 1 < ratio < its core's ratio: that keeps FASTEST (and so the folk's
-- unit definition and the pathfinder's 1.0 bound) unchanged. Returns true, or false and the reason.
function Grades.SetRatio(name, ratio)
	local grade = Grades.BY_NAME[name]
	if not grade or not grade.shoulderOf then return false, "only a shoulder grade's ratio can be changed" end
	local core = Grades.BY_NAME[grade.shoulderOf]
	if type(ratio) ~= "number" or ratio ~= ratio or ratio <= 1 or ratio >= core.ratio then
		return false, string.format("a shoulder's ratio must be above 1 and below its core's %.2f", core.ratio)
	end
	grade.ratio = ratio
	Grades.RATIO[grade.type] = ratio
	return true
end

return Grades
