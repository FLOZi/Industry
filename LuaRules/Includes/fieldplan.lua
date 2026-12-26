--------------------------------------------------------------------------------
-- fieldplan.lua
--
-- Decides which field a new post joins, where in its outline, and whether it may. Used by
-- production_fields.lua to place posts and by gui_fields.lua to preview them, so that the
-- two always agree. Pure Lua, no Spring dependency.
--
--   plan   {oid, formed, open, corners, outline}: what there is to know about a field
--            corners   {x, z} of every post placed so far, built or not, gate included
--            outline   {x, z} of its corners as it stands, if it has formed
--            open      can posts be added to it now?
--   plans  Array of them, in oid order
--------------------------------------------------------------------------------

local FieldShape = VFS.Include("LuaRules/Includes/fieldshape.lua", nil, VFS.ZIP)

local FieldPlan = {}

local function HasCorner(plan, x, z)
	for _, c in ipairs(plan.corners) do
		if c.x == x and c.z == z then return true end
	end
	return false
end

-- The field that a post at x, z joins: the latest that has not formed yet, or else the
-- nearest that is open. joining: the post is there already, so not one that it belongs to.
function FieldPlan.Choose(plans, x, z, joining)
	local forming, nearest, nearestDistance
	for _, plan in ipairs(plans) do
		if plan.open and not (joining and HasCorner(plan, x, z)) then
			if not plan.formed then
				forming = plan
			else
				local distance = FieldShape.DistanceTo(plan.outline, x, z)
				if not nearest or distance < nearestDistance then
					nearest, nearestDistance = plan, distance
				end
			end
		end
	end
	return forming or nearest
end

-- What would come of a post at x, z? Returns a table:
--   ok       may it be placed?
--   reason   if not, why not
--   plan     the field it would join, if there is one
--   corners  that field's corners with the post among them, if it fits
--   index    which of them is the post
--   other    the shape of the field that is in the way, if that is the reason
function FieldPlan.Try(plans, x, z, joining)
	local plan = FieldPlan.Choose(plans, x, z, joining)
	if not plan then
		return { ok = false, reason = joining and "there is no other field to join it to"
			or "place a gate first (posts can only be added to a fallow field)" }
	end
	local corners, index = FieldShape.Insert(plan.corners, x, z)
	if not corners then
		return { ok = false, reason = "the field's edges would cross", plan = plan }
	end
	if #corners >= 3 then
		for _, other in ipairs(plans) do
			if other ~= plan then
				-- as it is now, and as it will be when the posts it is waiting for are up
				for _, shape in ipairs({ other.outline, other.corners }) do
					if #shape >= 3 and FieldShape.Overlap(corners, shape) then
						return { ok = false, reason = "it would overlap another field", plan = plan,
							corners = corners, index = index, other = shape }
					end
				end
			end
		end
	end
	return { ok = true, plan = plan, corners = corners, index = index }
end

return FieldPlan
