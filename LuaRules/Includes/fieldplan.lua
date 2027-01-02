--------------------------------------------------------------------------------
-- fieldplan.lua
--
-- Decides which field a new post joins, where in its outline, and whether it may. Used by
-- production_fields.lua to place posts and by gui_fields.lua to preview them, so that the
-- two always agree. Pure Lua, no Spring dependency.
--
-- Coppices are laid out the same way, with markers for posts and no gate among the corners
-- (production_areas.lua), and so are clay pits. They may not overlap fields or each other. "Field" and "post" below
-- mean either.
--
--   plan   {oid, kind, formed, open, corners, outline}: what there is to know about a field
--            kind      "field", "coppice", "claypit" or "quarry". Left out: "field"
--            corners   {x, z} of every post placed so far, built or not, gate included:
--                      the middle of it, with gate = true
--            outline   {x, z} all round the field as it stands, if it has formed. The gate
--                      is two points here, its two posts: see Shape
--            open      can posts be added to it now?
--   plans  Array of them, in oid order
--   chosen The oid of the field whose gate the post was chosen from, if it was: it goes to that
--          one or none. Otherwise it is worked out: see Choose
--          FieldPlan.NO_MORE: the building it was chosen from can have no more areas (coppices and pits: production_areas.lua)
--   kind   of field that the post is for, as above
--   roadAt function(sx, sz) -> is there a road on that 16-elmo map square? (Optional, for Try and TryRemove: the
--          synced half asks the building mask, the preview what it was told.) A FIELD may not cover a road square;
--          a coppice or a clay pit may
--------------------------------------------------------------------------------

local FieldShape = VFS.Include("LuaRules/Includes/fieldshape.lua", nil, VFS.ZIP)

local FieldPlan = {}

-- From the middle of the gate to the middle of either of its posts, in the model
local GATE_HALF = 14.2

-- The outline that a field with these corners has. The gate counts as one corner until now;
-- here it becomes a piece of the boundary, set square across the corner it stands on, with
-- the fence joining its two posts.
-- Returns the outline, and the index in it of the first of the gate's posts (the second is
-- next); or nil if there are too few corners, or the edges would cross.
function FieldPlan.Shape(corners)
	local n = #corners
	if n < 3 then return nil end
	local outline, gateAt = {}, nil
	for i, c in ipairs(corners) do
		if c.gate then
			local a, b = corners[(i - 2) % n + 1], corners[i % n + 1]
			local lengthA = math.sqrt((a.x - c.x) ^ 2 + (a.z - c.z) ^ 2)
			local lengthB = math.sqrt((b.x - c.x) ^ 2 + (b.z - c.z) ^ 2)
			local dx = (b.x - c.x) / lengthB - (a.x - c.x) / lengthA
			local dz = (b.z - c.z) / lengthB - (a.z - c.z) / lengthA
			local length = math.sqrt(dx * dx + dz * dz)
			if length < 0.001 then return nil end -- the fence doubles back on itself
			-- to the nearest 1/16, so that it is the same number however it is passed about
			dx = math.floor(dx / length * GATE_HALF * 16 + 0.5) / 16
			dz = math.floor(dz / length * GATE_HALF * 16 + 0.5) / 16
			gateAt = #outline + 1
			outline[gateAt] = { x = c.x - dx, z = c.z - dz }
			outline[gateAt + 1] = { x = c.x + dx, z = c.z + dz }
		else
			outline[#outline + 1] = { x = c.x, z = c.z }
		end
	end
	if not FieldShape.IsSimple(outline) then return nil end
	return outline, gateAt
end

-- Adds a post to a field's corners, where there is room for it with the gate as wide as it
-- is. Returns the new corners and the index of the post, or nil if it does not fit.
function FieldPlan.Insert(corners, x, z)
	return FieldShape.Insert(corners, x, z, function(new) return FieldPlan.Shape(new) ~= nil end)
end

local function KindOf(plan) return plan.kind or "field" end

-- The map squares are those of the building mask
local SQUARE = 16
FieldPlan.SQUARE = SQUARE
FieldPlan.ON_ROAD = "it would cover a road (fields are kept off roads)"

-- Does this outline cover a square with a road on it? (Any square it covers any part of: see FieldShape.Squares.)
function FieldPlan.CoversRoad(outline, roadAt)
	if not roadAt or #outline < 3 then return false end
	local xs, zs = FieldShape.Squares(outline, SQUARE)
	for i, sx in ipairs(xs) do
		if roadAt(sx, zs[i]) then return true end
	end
	return false
end

-- What to say when there is no field for a post, or the one there is is not open
local NONE = {
	field = "place a gate first (posts can only be added to a fallow field)",
	coppice = "build a woodman's shelter first",
	claypit = "build a brick press first",
	quarry = "build a quarry first",
}
local NAMES = { claypit = "clay pit" }
FieldPlan.NO_MORE = -1
local function NameOf(kind) return NAMES[kind] or kind end

local function HasCorner(plan, x, z)
	for _, c in ipairs(plan.corners) do
		if c.x == x and c.z == z then return true end
	end
	return false
end

-- The field that a post at x, z joins: the latest that has not formed yet, or else the
-- nearest that is open. joining: the post is there already, so not one that it belongs to; and
-- if it belongs to the one that is being laid out, none at all, and returns why as well.
function FieldPlan.Choose(plans, x, z, joining, chosen, kind)
	kind = kind or "field"
	if chosen == FieldPlan.NO_MORE then
		return nil, "it has as many as it can (to add to one, select one of its markers first)"
	end
	for _, plan in ipairs(chosen and plans or {}) do
		if plan.oid == chosen and KindOf(plan) == kind then
			if not plan.open then
				return nil, "there is a crop in this field (posts can only be added while it is fallow)"
			elseif joining and HasCorner(plan, x, z) then
				return nil, "it is one of this field's posts already"
			end
			return plan
		end
	end
	local forming, nearest, nearestDistance
	for _, plan in ipairs(plans) do
		if plan.open and KindOf(plan) == kind then
			if not plan.formed then
				forming = plan
			elseif not (joining and HasCorner(plan, x, z)) then
				local distance = FieldShape.DistanceTo(plan.outline, x, z)
				if not nearest or distance < nearestDistance then
					nearest, nearestDistance = plan, distance
				end
			end
		end
	end
	if forming and joining and HasCorner(forming, x, z) then
		return nil, "it is one of this field's posts already"
	end
	return forming or nearest
end

-- Would `plan` overlap another field if it had this shape? If so returns why not, and the shape
-- of the one in the way
local function Overlapped(plans, plan, shape)
	for _, other in ipairs(plans) do
		if other ~= plan then
			-- as it is now, and as it will be when the posts it is waiting for are up
			for _, otherShape in ipairs({ other.outline, FieldPlan.Shape(other.corners) or {} }) do
				if #otherShape >= 3 and FieldShape.Overlap(shape, otherShape) then
					return "it would overlap " .. (KindOf(other) == KindOf(plan) and "another " or "a ") .. NameOf(KindOf(other)), otherShape
				end
			end
		end
	end
	return nil
end

-- What would come of a post at x, z? Returns a table:
--   ok       may it be placed?
--   reason   if not, why not
--   plan     the field it would join, if there is one
--   shape    the outline the field would have: see Shape. With fewer than three corners
--            it is just the corners, and not closed
--   index    which point of it is the post
--   other    the shape of the field that is in the way, if that is the reason
function FieldPlan.Try(plans, x, z, joining, chosen, kind, roadAt)
	kind = kind or "field"
	local plan, why = FieldPlan.Choose(plans, x, z, joining, chosen, kind)
	if not plan then
		return { ok = false, reason = why or joining and "place a gate first, for the field that is to share it"
			or NONE[kind] }
	end
	local corners, index = FieldPlan.Insert(plan.corners, x, z)
	if not corners then
		return { ok = false, reason = "the " .. NameOf(kind) .. "'s edges would cross", plan = plan }
	end
	-- Inside another, even if there are too few corners yet to overlap it. (Neighbouring fields
	-- can share a fence, and a post on it may count as inside: those wait for the test below.)
	for _, other in ipairs(plans) do
		if other ~= plan and (kind ~= "field" or KindOf(other) ~= "field") and #other.outline >= 3
			and FieldShape.Contains(other.outline, x, z) then
			return { ok = false, reason = "that is inside " .. (KindOf(other) == kind and "another " or "a ") .. NameOf(KindOf(other)),
				plan = plan, other = other.outline }
		end
	end
	local shape, gateAt = corners, nil
	if #corners >= 3 then
		shape, gateAt = FieldPlan.Shape(corners)
		if gateAt and gateAt < index then index = index + 1 end -- (the gate is two points)
	end
	if #corners >= 3 then
		local reason, other = Overlapped(plans, plan, shape)
		if reason then
			return { ok = false, reason = reason, plan = plan, shape = shape, index = index, other = other }
		end
		if kind == "field" and FieldPlan.CoversRoad(shape, roadAt) then
			return { ok = false, reason = FieldPlan.ON_ROAD, plan = plan, shape = shape, index = index }
		end
	end
	return { ok = true, plan = plan, shape = shape, index = index }
end

-- Could these fields (a list of oids) do without their post at x, z? A post can belong to several,
-- and then they all change at once: each new shape has to fit with the others' new shapes, not
-- those they have now. Where the outline goes in at the post, taking it away makes the field
-- bigger. Returns a table: ok, and reason if not. With fewer than three corners left there is no
-- outline, and so nothing in the way.
function FieldPlan.TryRemove(plans, oids, x, z, roadAt)
	local leaving = {}
	for _, oid in ipairs(oids) do leaving[oid] = true end
	local after, changed = {}, {} -- the plans as they would be, and those of them that are not as now
	for i, plan in ipairs(plans) do
		after[i] = plan
		if leaving[plan.oid] then
			if not plan.open then
				return { ok = false, reason = "there is a crop in the field (posts can only be removed while it is fallow)" }
			end
			local new = { oid = plan.oid, kind = plan.kind, corners = {}, outline = plan.outline }
			for _, c in ipairs(plan.corners) do
				if c.x ~= x or c.z ~= z then new.corners[#new.corners + 1] = c end
			end
			for _, c in ipairs(plan.outline) do
				if c.x == x and c.z == z then new.outline = {} end -- (else the post is still to be added to it)
			end
			after[i] = new
			changed[#changed + 1] = new
		end
	end
	for _, plan in ipairs(changed) do
		if #plan.corners >= 3 then
			local shape = FieldPlan.Shape(plan.corners)
			if not shape then return { ok = false, reason = "the " .. NameOf(KindOf(plan)) .. "'s edges would cross" } end
			local reason = Overlapped(after, plan, shape)
			if reason then return { ok = false, reason = reason } end
			if KindOf(plan) == "field" and FieldPlan.CoversRoad(shape, roadAt) then return { ok = false, reason = FieldPlan.ON_ROAD } end
		end
	end
	return { ok = true }
end

return FieldPlan
