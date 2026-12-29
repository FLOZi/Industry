--------------------------------------------------------------------------------
-- siterules.lua
--
-- Whether a part of a composite site may stand where it is being put. Pure Lua with no
-- Spring dependency, so the placement preview can use it as well as the gadget that places
-- the part (production_sites.lua), and the two agree.
--
-- A part's rules are data, in its unitdef's customParams:
--   partof   the unitdef name of the anchor building it belongs to
--   within   the most squares (of 16 elmos) its middle may be from the middle of the anchor
--
--   SiteRules.Try(rules, anchor, x, z, square)
--     rules   { within = n, ... }
--     anchor  { x, z } the middle of the anchor, in elmos
--     x, z    where the part's middle would be
--     square  the size of a map square (16)
--   returns { ok = true } or { ok = false, reason = "..." }
--------------------------------------------------------------------------------

local SiteRules = {}

function SiteRules.Try(rules, anchor, x, z, square)
	square = square or 16
	if rules.within then
		local dx, dz = x - anchor[1], z - anchor[2]
		local squares = math.sqrt(dx * dx + dz * dz) / square
		if squares > rules.within then
			return { ok = false, reason = string.format("too far from the %s (%d squares at most, this is %d)",
				rules.anchorName or "building it belongs to", rules.within, math.ceil(squares)) }
		end
	end
	return { ok = true }
end

return SiteRules
