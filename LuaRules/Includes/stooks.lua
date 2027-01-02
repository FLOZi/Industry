--------------------------------------------------------------------------------
-- stooks.lua
--
-- The sheaves of a harvest (synced only), for production_fields.lua. Behind the reapers sheaves lie along the rows. When all those of a
-- patch lie there they are set up, two at a time, in a stook of up to ten. Once the field is cut the stooks go as the wheat is carried off:
-- as many are left as there is wheat in the field's store, and those nearest the gate go first. Any left when it is sown again go as the
-- sowers come to them.
--
-- It is only for show: features that block nobody (Features/Stooks.lua). Nothing here is saved. It is all worked out from the field,
-- so it is put up again after a load. The one thing it keeps on the field is field.stooked: this crop was cut here, and on these rows.
--
--   Stooks.Update(field, stage)   at each tick of a field. stage: "cutting", "cut" or "sowing", or nil for none of them
--   Stooks.Clear(oid)             the field has gone, or changed its shape
--   Stooks.Reset()                all of them, and any the engine brought back or a reload left: they are put up afresh
--------------------------------------------------------------------------------

local Stooks = {}

local SHEAF = 13             -- elmos of row to a sheaf
local ALONG, ACROSS = 44, 48 -- elmos of field to a stook: three rows, and so ten sheaves or so
local FEWEST, MOST = 4, 10   -- fewer than that are carried to the next stook; more than that are not seen
local BEHIND = 9             -- elmos behind the reaper that a sheaf is left
local STEP = 3               -- ticks from one pair to the next, as they are set up
local SOWER = 30             -- elmos from a sown row at which a stook is taken away

local plots = {} -- plots[oid] = { furrows = (the field's, to know them by), stooks = {}, pairs = how many there will be, tick = n }
-- stooks[i] = { x, z, heading, sheaves = { {x, z, furrow, heading, id, lain}, ... }, full = sheaves when it is done, has = sheaves now, id, near = to the gate }

-- A number from 0 to 1 that is always the same for a place
local function Chance(x, z, n)
	local v = math.sin(x * 12.9898 + z * 78.233 + n * 37.719) * 437.585
	return v - math.floor(v)
end

local function Destroy(id)
	if id and Spring.ValidFeatureID(id) then Spring.DestroyFeature(id) end
end

local function Create(name, x, z, heading)
	return Spring.CreateFeature(name, x, Spring.GetGroundHeight(x, z), z, math.floor(heading), -1)
end

-- Where the sheaves and stooks of a field are to be. The same however much of it has been cut, and from whichever end
function Stooks.Plan(furrows, gateX, gateZ)
	local sheaves = {}
	local ux, uz
	for i, f in ipairs(furrows) do
		if not f.skipped and f.length >= SHEAF then
			local dx, dz = (f.x2 - f.x1) / f.length, (f.z2 - f.z1) / f.length
			if not ux then
				ux, uz = dx, dz
				if ux < 0 or (ux == 0 and uz < 0) then ux, uz = -ux, -uz end
			end
			local n = math.floor(f.length / SHEAF)
			for k = 1, n do
				local at = f.length * (k - 0.5) / n
				sheaves[#sheaves + 1] = { x = f.x1 + dx * at, z = f.z1 + dz * at, furrow = i }
			end
		end
	end
	local cells, list = {}, {}
	if not ux then return list end
	local u0, v0 = math.huge, math.huge
	for _, s in ipairs(sheaves) do
		s.u, s.v = s.x * ux + s.z * uz, s.z * ux - s.x * uz
		u0, v0 = math.min(u0, s.u), math.min(v0, s.v)
	end
	for _, s in ipairs(sheaves) do
		local key = math.floor((s.u - u0 + 1) / ALONG) * 4096 + math.floor((s.v - v0 + 1) / ACROSS)
		local cell = cells[key]
		if not cell then
			cell = { sheaves = {} }
			cells[key] = cell
			list[#list + 1] = cell
		end
		cell.sheaves[#cell.sheaves + 1] = s
	end
	local function Middle(cell)
		local x, z = 0, 0
		for _, s in ipairs(cell.sheaves) do x, z = x + s.x, z + s.z end
		return x / #cell.sheaves, z / #cell.sheaves
	end
	-- a few at the edge are carried to the next one
	local stooks = {}
	for _, cell in ipairs(list) do
		cell.x, cell.z = Middle(cell)
		if #cell.sheaves >= FEWEST then stooks[#stooks + 1] = cell end
	end
	for _, cell in ipairs(list) do
		if #cell.sheaves < FEWEST then
			local best, bestD = nil, (1.5 * ALONG) ^ 2
			for _, other in ipairs(stooks) do
				local d = (other.x - cell.x) ^ 2 + (other.z - cell.z) ^ 2
				if d < bestD then best, bestD = other, d end
			end
			if best then
				for _, s in ipairs(cell.sheaves) do best.sheaves[#best.sheaves + 1] = s end
			elseif #cell.sheaves >= 2 then
				stooks[#stooks + 1] = cell
			end
		end
	end
	for _, stook in ipairs(stooks) do
		-- on a row, at the sheaf that is nearest the middle: in the middle there might be a rock
		local best, bestD
		for _, s in ipairs(stook.sheaves) do
			local d = (s.x - stook.x) ^ 2 + (s.z - stook.z) ^ 2
			if not best or d < bestD then best, bestD = s, d end
			-- across the way the scythe went, more or less
			s.heading = (math.atan2(ux, uz) / math.pi + (Chance(s.x, s.z, 1) - 0.5) * 0.35) * 32767
			s.heading = (s.heading + 32767) % 65534 - 32767
		end
		stook.x, stook.z = best.x, best.z
		stook.heading = (Chance(stook.x, stook.z, 2) - 0.5) * 3600 -- north and south, so that the sun gets to both sides
		stook.full, stook.has = math.min(math.floor(#stook.sheaves / 2) * 2, MOST), 0
		stook.near = (stook.x - gateX) ^ 2 + (stook.z - gateZ) ^ 2
	end
	table.sort(stooks, function(a, b) return a.near < b.near end)
	return stooks
end

local function IsCut(furrows, s)
	local f = furrows[s.furrow]
	if f.skipped then return nil end
	local at = ((s.x - f.x1) * (f.x2 - f.x1) + (s.z - f.z1) * (f.z2 - f.z1)) / f.length
	return f.done >= math.min(at + BEHIND, f.length)
end

-- Has so many sheaves in it from now on
local function Set(crop, stook, many)
	if many == stook.has then return end
	Destroy(stook.id)
	stook.id, stook.has = nil, many
	if many > 0 then stook.id = Create("stook_" .. crop .. "_" .. many, stook.x, stook.z, stook.heading) end
end

local function PickUp(stook, many)
	for _, s in ipairs(stook.sheaves) do
		if many <= 0 then return end
		if s.id then
			Destroy(s.id)
			s.id, many = nil, many - 1
		end
	end
end

function Stooks.Clear(oid)
	for _, stook in ipairs(plots[oid] and plots[oid].stooks or {}) do
		Destroy(stook.id)
		PickUp(stook, #stook.sheaves)
	end
	plots[oid] = nil
end

-- One tick of reaping: sheaves where it is cut, and the next pair set up where they all are. now: all at once (a game was loaded)
local function Reap(crop, plot, furrows, now)
	for i, stook in ipairs(plot.stooks) do
		if not stook.done then
			local all = true
			for _, s in ipairs(stook.sheaves) do
				if not s.lain then
					local cut = IsCut(furrows, s)
					if cut == false then
						all = false
					else
						s.lain = true
						stook.bound = (stook.bound or 0) + (cut and 1 or 0)
						-- (nothing was cut where a row was given up)
						if cut and not now then s.id = Create("sheaf_" .. crop, s.x, s.z, s.heading) end
					end
				end
			end
			if all then stook.full = math.min(stook.full, math.floor((stook.bound or 0) / 2) * 2) end
			if now and not all then
				for _, s in ipairs(stook.sheaves) do if s.lain and not s.id and IsCut(furrows, s) then s.id = Create("sheaf_" .. crop, s.x, s.z, s.heading) end end
			elseif all and now then
				Set(crop, stook, stook.full)
				stook.done = true
			elseif all and (plot.tick + i) % STEP == 0 then
				if stook.has < stook.full then
					PickUp(stook, 2)
					Set(crop, stook, stook.has + 2)
				end
				if stook.has >= stook.full then
					PickUp(stook, #stook.sheaves)
					stook.done = true
				end
			end
		end
	end
end

-- share: how much of the harvest is still in the field's store, 0 to 1
local function Cart(crop, plot, share, now)
	local whole, left = 0, 0 -- pairs of sheaves
	for _, stook in ipairs(plot.stooks) do
		if not stook.done then return end -- they are still setting them up
		whole, left = whole + stook.full / 2, left + stook.has / 2
	end
	local take = left - math.ceil(whole * share - 0.001)
	if not now then take = math.min(take, 1) end
	for _, stook in ipairs(plot.stooks) do
		if take <= 0 then return end
		local n = math.min(take, stook.has / 2)
		if n > 0 then
			Set(crop, stook, stook.has - 2 * n)
			take = take - n
		end
	end
end

local function NearSown(furrows, stook)
	for _, f in ipairs(furrows) do
		if f.done > 0 then
			local dx, dz = (f.x2 - f.x1) / f.length, (f.z2 - f.z1) / f.length
			local at = math.max(0, math.min(f.done, (stook.x - f.x1) * dx + (stook.z - f.z1) * dz))
			if (f.x1 + dx * at - stook.x) ^ 2 + (f.z1 + dz * at - stook.z) ^ 2 < SOWER ^ 2 then return true end
		end
	end
	return false
end

function Stooks.Update(field, stage, share)
	local oid, crop = field.oid, field.cropName
	local plot = plots[oid]
	if not stage then
		if plot then Stooks.Clear(oid) end
		return
	end
	if stage == "sowing" then -- (the rows are new ones)
		if not plot then return end
		local any = false
		for _, stook in ipairs(plot.stooks) do
			PickUp(stook, #stook.sheaves)
			if stook.has > 0 and NearSown(field.furrows, stook) then Set(crop, stook, 0) end
			any = any or stook.has > 0
		end
		if not any then plots[oid] = nil end
		return
	end
	if not FeatureDefNames["sheaf_" .. crop] then return end
	if stage == "cutting" then field.stooked = true end
	if not field.stooked then -- it has never been cut, or not in this shape
		if plot then Stooks.Clear(oid) end
		return
	end
	local now = false
	if not plot or plot.furrows ~= field.furrows then
		Stooks.Clear(oid)
		plot = { furrows = field.furrows, tick = 0, stooks = Stooks.Plan(field.furrows, field.xyz[1], field.xyz[3]) }
		plots[oid] = plot
		now = true
	end
	plot.tick = plot.tick + 1
	Reap(crop, plot, field.furrows, now)
	if stage == "cut" then Cart(crop, plot, share or 0, now) end
end

function Stooks.Reset()
	for oid in pairs(plots) do plots[oid] = nil end
	for _, id in ipairs(Spring.GetAllFeatures()) do
		local fd = FeatureDefs[Spring.GetFeatureDefID(id)]
		if fd and fd.customParams and fd.customParams.stook then Spring.DestroyFeature(id) end
	end
end

return Stooks
