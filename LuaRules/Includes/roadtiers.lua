--------------------------------------------------------------------------------
-- Road tiers: the ONE table of what the player can lay, and how wide, and which grade it is painted with.
-- Pure Lua, no Spring global (the tool, the preview, the synced gadget, the painter call and the drawing all read it,
-- and so do the tests). A third tier (a cobbled road, say) is one more line in LIST: nothing else names a tier.
--
-- DESIGN RULE (FLOZi, 31 Dec 2026): the painted band must EQUAL the visible road. A tier's `width` is the whole band, in
-- elmos, painted into the typemap AND drawn; its `verge` (a worn edge of the slower shoulder grade, this much on each side)
-- is part of that width and is drawn as a verge. A footpath is NOT a narrower road: it has no verge.
--
--   name       what the tool, the console and the save say
--   label      what the player reads
--   width      the whole band, elmos (a multiple of the 16-elmo typemap cell is best: 32 = 2 squares, 96 = 6)
--   grade      the name of the grade of the core (roadgrades.lua: "track" 200 = 1.5 x, "fast" 201 = 2.5 x)
--   verge      elmos of shoulder grade on each side (roadgrades.lua gives the shoulder of the core's grade), or nil
--   cost       NOTHING READS THIS YET (money comes in Phase 9). Tracks will probably always be free
--   minRadius  the tightest bend of the middle line, elmos: below it the inside edge of the drawn band would fold on itself
--              (it must be more than half the width)
--
-- The tool's limits are in LIMITS. They are my choice (not FLOZi's): see the report of the road tool.
--------------------------------------------------------------------------------

local function IncludeGrades()
	local path = "LuaRules/Includes/roadgrades.lua"
	if VFS and VFS.Include then return VFS.Include(path, nil, VFS.ZIP) end
	return dofile(path)
end
local Grades = IncludeGrades()

local Tiers = {}

Tiers.LIST = {
	{ name = "footpath", label = "Footpath", width = 32, grade = "track", verge = nil, cost = 0, minRadius = 24 },
	{ name = "road",     label = "Road",     width = 96, grade = "fast",  verge = 16,  cost = 0, minRadius = 56 },
}

Tiers.LIMITS = {
	minPoints = 2,        -- control points the player clicks
	maxPoints = 24,       -- (a laid road is one lay command; more than this is two roads)
	minSpacing = 16,      -- elmos between neighbouring control points (one typemap cell): nearer ones are a double click
	maxLength = 1600,     -- elmos along the curve (100 squares): a band of up to 6 x 100 squares, some 190 drawn pieces
	maxRoads = 256,       -- roads held at once
	sampleStep = 8,       -- the curve is sampled so that no two neighbouring samples are further apart than this
}

Tiers.BY_NAME = {}
Tiers.NAMES = {}
for i, tier in ipairs(Tiers.LIST) do
	Tiers.BY_NAME[tier.name] = tier
	Tiers.NAMES[i] = tier.name
end

-- The arguments of RoadPaint's AddRoad for a tier: width, type of the core, and shoulder (nil, or { type =, width = }).
-- The widths and types are read from here and the grades, never written again anywhere.
function Tiers.PaintArgs(tier)
	if type(tier) == "string" then tier = Tiers.BY_NAME[tier] end
	if not tier then return nil end
	local core = Grades.BY_NAME[tier.grade]
	local shoulder
	if tier.verge and tier.verge > 0 then
		local grade = Grades.SHOULDER_OF[core.type]
		if grade then shoulder = { type = grade.type, width = tier.verge } end
	end
	return tier.width, core.type, shoulder
end

Tiers.GRADES = Grades

return Tiers
