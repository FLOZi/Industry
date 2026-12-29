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
--   returns { ok = true } or { ok = false, reason = "..." }
--------------------------------------------------------------------------------

local SiteRules = {}

local function Flag(v) return v == true or v == "true" or v == "1" or v == 1 end

-- A footprint's half sizes (elmos) as it stands: turned a quarter or three quarters (facing 1
-- or 3), its width and depth swap
function SiteRules.Half(hx, hz, facing)
	if (facing or 0) % 2 == 1 then return { hz, hx } end
	return { hx, hz }
end

function SiteRules.FromParams(cp, anchorName, partName)
	return {
		partof = cp.partof,
		within = tonumber(cp.within),
		max = tonumber(cp.max),
		touches = Flag(cp.touches),
		anchorName = anchorName,
		partName = partName,
	}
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
	return { ok = true }
end

return SiteRules
