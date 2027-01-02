--------------------------------------------------------------------------------
-- siterules.lua
--
-- Whether a part of a composite site may stand where it is being put. Pure Lua with no
-- Spring dependency, so the placement preview can use it as well as the gadget that places
-- the part (production_sites.lua), and the two agree.
--
-- A part's rules are data, in its unitdef's customParams:
--   partof    the unitdef name of the anchor building it belongs to
--   within    the most squares (of 16 elmos) its middle may be from the middle of the anchor
--   touches   true: it has to stand against the anchor, a side of it along a side of the anchor
--   max       the most of this part one anchor may have (planned and finished)
--
--   SiteRules.FromParams(customParams, anchorName, partName) -> rules
--   SiteRules.Try(rules, anchor, x, z, square, context)
--     rules    { within, touches, max, anchorName, partName }
--     anchor   { x, z } the middle of the anchor, in elmos
--     x, z     where the part's middle would be
--     square   the size of a map square (16)
--     context  what only the caller knows, and a rule is skipped without what it needs:
--                count        how many of this part the anchor has already (for max)
--                anchorHalf   { x, z } half the anchor's footprint, in elmos (for touches)
--                partHalf     { x, z } the same for the part
--                onRoad       true: some of it would be on a road
--                depths       { shallowest, deepest } of the water under the part, in elmos, 0
--                             for dry land (SiteRules.Depths), for the water rule
--   returns { ok = true } or { ok = false, reason = "..." }
--
-- Water: the unitdef's own tags minWaterDepth and maxWaterDepth ("must be in water" and "must
-- not be"). The engine refuses the placement itself; this says why. FromParams reads them from
-- the unitdef table when it is given one (the engine's defaults are huge numbers: no limit).
--------------------------------------------------------------------------------

local SiteRules = {}

local function Flag(v) return v == true or v == "true" or v == "1" or v == 1 end

-- A footprint's half sizes (elmos) as it stands: turned a quarter or three quarters (facing 1
-- or 3), its width and depth swap
function SiteRules.Half(hx, hz, facing)
	if (facing or 0) % 2 == 1 then return { hz, hx } end
	return { hx, hz }
end

local NO_LIMIT = 1e5 -- the engine's defaults for the water depth tags are larger than this
local function Limit(v)
	v = tonumber(v)
	if v and math.abs(v) < NO_LIMIT then return v end
end

function SiteRules.FromParams(cp, anchorName, partName, ud)
	return {
		minWaterDepth = ud and Limit(ud.minWaterDepth),
		maxWaterDepth = ud and Limit(ud.maxWaterDepth),
		partof = cp.partof,
		within = tonumber(cp.within),
		max = tonumber(cp.max),
		touches = Flag(cp.touches),
		anchorName = anchorName,
		partName = partName,
	}
end

-- How deep the water is under a footprint: { shallowest, deepest }. `height(x, z)` is the ground
-- height (below 0 is under water); half = { half width, half depth } of the footprint, in elmos
function SiteRules.Depths(height, x, z, half)
	local shallowest, deepest
	local function sample(sx, sz)
		local depth = math.max(-height(sx, sz), 0)
		if not shallowest or depth < shallowest then shallowest = depth end
		if not deepest or depth > deepest then deepest = depth end
	end
	local nx, nz = math.max(math.ceil(half[1] / 4), 1), math.max(math.ceil(half[2] / 4), 1) -- every 8 elmos
	for i = -nx, nx do
		for j = -nz, nz do
			sample(x + half[1] * i / nx, z + half[2] * j / nz)
		end
	end
	return { shallowest, deepest }
end

-- Is any square of a footprint true of Is(sx, sz)? x, z: its middle; half: as above
function SiteRules.AnySquare(x, z, half, square, Is)
	for sx = math.floor((x - half[1]) / square), math.ceil((x + half[1]) / square) - 1 do
		for sz = math.floor((z - half[2]) / square), math.ceil((z + half[2]) / square) - 1 do
			if Is(sx, sz) then return true end
		end
	end
	return false
end

-- Why this depth of water is no good for these limits, or nil if it is
function SiteRules.WaterReason(minDepth, maxDepth, depths)
	if minDepth and depths[1] < minDepth then
		return string.format("it has to stand in water at least %d deep (here at least part is %d)", minDepth, depths[1])
	end
	if maxDepth and depths[2] > maxDepth then
		return string.format("it can't stand in water deeper than %d (here it is %d)", maxDepth, depths[2])
	end
end

function SiteRules.Try(rules, anchor, x, z, square, context)
	square = square or 16
	context = context or {}
	local anchorName = rules.anchorName or "building it belongs to"
	if rules.max and context.count and context.count >= rules.max then
		return { ok = false, reason = string.format("a %s takes %d %s at most", anchorName, rules.max, rules.partName or "of these") }
	end
	if rules.within then
		local dx, dz = x - anchor[1], z - anchor[2]
		local squares = math.sqrt(dx * dx + dz * dz) / square
		if squares > rules.within then
			return { ok = false, reason = string.format("too far from the %s (%d squares at most, this is %d)",
				anchorName, rules.within, math.ceil(squares)) }
		end
	end
	if rules.touches and context.anchorHalf and context.partHalf then
		local reachX = context.anchorHalf[1] + context.partHalf[1]
		local reachZ = context.anchorHalf[2] + context.partHalf[2]
		local dx, dz = math.abs(x - anchor[1]), math.abs(z - anchor[2])
		local tolerance = square / 4
		-- a side along a side: touching across one axis, and level with the anchor along the other
		local acrossX = dx >= reachX - tolerance and dx <= reachX + tolerance and dz < reachZ
		local acrossZ = dz >= reachZ - tolerance and dz <= reachZ + tolerance and dx < reachX
		if not (acrossX or acrossZ) then
			return { ok = false, reason = string.format("it has to touch the %s", anchorName) }
		end
	end
	if context.onRoad then return { ok = false, reason = "it can't go on a road" } end
	if (rules.minWaterDepth or rules.maxWaterDepth) and context.depths then
		local why = SiteRules.WaterReason(rules.minWaterDepth, rules.maxWaterDepth, context.depths)
		if why then return { ok = false, reason = why } end
	end
	return { ok = true }
end

-- The limits a unitdef table puts on water depth: min, max (nil for none)
function SiteRules.WaterLimits(ud)
	return Limit(ud.minWaterDepth), Limit(ud.maxWaterDepth)
end

return SiteRules
