function gadget:GetInfo()
	return {
		name      = "API Building Mask",
		desc      = "Who may build on which ground (GG.BuildingMask): the one place that sets the engine's building mask",
		author    = "Industry",
		date      = "29 December 2026",
		license   = "GNU GPL v2",
		layer     = -10000,
		enabled   = true
	}
end

-- synced only
if not gadgetHandler:IsSyncedCode() then return end

--------------------------------------------------------------------------------
-- The engine lets a unit be placed on a map square (16 elmos) only if the square's mask has every
-- bit of the unitdef's buildingMask, on every square of its footprint. Squares start as 1 and
-- unitdefs too; a unit with 0 can go anywhere. The engine's own build preview shows it, and
-- Spring.TestBuildOrder takes it into account. Spring.CreateUnit does not.
--
-- Lua can set a mask but not read it back, so NOTHING ELSE MAY CALL Spring.SetSquareBuildingMask.
-- Instead, whatever wants some ground claims it:
--
--   GG.BuildingMask.Claim(owner, xs, zs, claim)
--       owner    whose claim it is: what sort of thing and its oid, such as "field 12". (Not the
--                oid alone: a game that is loaded can use the same one for something else.) It has
--                one claim at a time: a new one takes the place of the old
--       xs, zs   the map squares, as FieldShape.Squares gives them (those off the map are ignored)
--       claim    { bars = {names}, gives = {names} }: the kinds of building (see BITS) kept off
--                these squares, and those let on
--   GG.BuildingMask.Release(owner)
--   GG.BuildingMask.Get(x, z)       the mask of a square, as it was last set
--   GG.BuildingMask.BarredExcept(x, z, prefix)
--                                   is "normal" barred on the square by a claim whose owner does NOT begin
--                                   with prefix? (Get cannot say who barred it: the road tool asks
--                                   with "road " to tell a road's claim from a field's.) prefix can be a list
--                                   of them: the owner begins with none of them
--   GG.BuildingMask.BarredBy(x, z, prefix)
--                                   the other way round: is "normal" barred there by a claim whose owner
--                                   begins with prefix? (Fields, furrows, pit holes and trees ask with "road ")
--
-- Claims can share squares. A kind is let on a square if any claim gives it and none bars it;
-- "normal" needs no giving.
--
-- Claims are not saved. Whoever makes one makes it again after a load, from its own saved state,
-- and has to release any it had that are not in the loaded game (the engine keeps the masks).
--------------------------------------------------------------------------------

-- What a unitdef's buildingMask can ask for. Each is a power of two, up to 32768
local BITS = {
	normal = 1, -- any building that does not say otherwise
	field = 2, -- for something that can only be built on a field. Nothing is, yet
}
local NAMES = {}
for name in pairs(BITS) do NAMES[#NAMES + 1] = name end
table.sort(NAMES)

local SQUARE = 16

local claims = {} -- claims[owner] = { keys, bars, gives }
-- squares[key] = { x, z, mask, bars = {[name] = how many claims}, gives = {the same}, owners = {[owner] = claim} }.
-- Those that nobody claims are not here, and have mask 1
local squares = {}

-- (The engine's Lua numbers are 32-bit floats, exact only up to 2^24: no bigger multiplier)
local function SquareKey(x, z)
	return x * 4096 + z
end

local function Count(square, claim, by)
	for _, kind in ipairs({ "bars", "gives" }) do
		for _, name in ipairs(claim[kind]) do
			square[kind][name] = (square[kind][name] or 0) + by
		end
	end
	square.claims = square.claims + by
end

local function Update(key)
	local square = squares[key]
	local mask = 0
	for _, name in ipairs(NAMES) do
		if (name == "normal" or (square.gives[name] or 0) > 0) and (square.bars[name] or 0) == 0 then
			mask = mask + BITS[name]
		end
	end
	if mask ~= square.mask then
		square.mask = mask
		Spring.SetSquareBuildingMask(square.x, square.z, mask)
	end
	if square.claims == 0 then squares[key] = nil end
end

local function Names(list)
	local copy = {}
	for i, name in ipairs(list or {}) do
		if not BITS[name] then error("[building mask] no such kind of building: " .. tostring(name), 3) end
		copy[i] = name
	end
	return copy
end

local function Claim(owner, xs, zs, claim)
	local new = { keys = {}, bars = Names(claim.bars), gives = Names(claim.gives) }
	local old = claims[owner]
	local mine = {}
	for i, x in ipairs(xs) do
		local z = zs[i]
		local key = SquareKey(x, z)
		if x >= 0 and z >= 0 and x < Game.mapSizeX / SQUARE and z < Game.mapSizeZ / SQUARE and not mine[key] then
			mine[key] = true
			new.keys[#new.keys + 1] = key
			squares[key] = squares[key] or { x = x, z = z, mask = BITS.normal, claims = 0, bars = {}, gives = {}, owners = {} }
			Count(squares[key], new, 1)
			squares[key].owners[owner] = new
		end
	end
	claims[owner] = new
	-- the old claim goes only now, so that a square in both is not opened in between
	if old then
		for _, key in ipairs(old.keys) do
			Count(squares[key], old, -1)
			if squares[key].owners[owner] == old then squares[key].owners[owner] = nil end -- (not if the new claim is on it too)
			if not mine[key] then Update(key) end
		end
	end
	for _, key in ipairs(new.keys) do Update(key) end
end

local function Release(owner)
	if not claims[owner] then return end
	Claim(owner, {}, {}, {})
	claims[owner] = nil
end

-- Is "normal" barred on a square by a claim of an owner that begins with one of the prefixes (by = true), or with
-- none of them (by = false)? prefix: a string or a list of them
local function Barred(x, z, prefix, by)
	local square = squares[SquareKey(x, z)]
	if not square then return false end
	local list = type(prefix) == "table" and prefix or { prefix }
	for owner, claim in pairs(square.owners) do
		local begins = false
		for _, p in ipairs(list) do
			if owner:sub(1, #p) == p then begins = true end
		end
		if begins == by then
			for _, name in ipairs(claim.bars) do
				if name == "normal" then return true end
			end
		end
	end
	return false
end

GG.BuildingMask = {
	SQUARE = SQUARE,
	Claim = Claim,
	Release = Release,
	Get = function(x, z)
		local square = squares[SquareKey(x, z)]
		return square and square.mask or BITS.normal
	end,
	BarredExcept = function(x, z, prefix)
		return Barred(x, z, prefix, false)
	end,
	BarredBy = function(x, z, prefix)
		return Barred(x, z, prefix, true)
	end,
}

-- The engine remembers the masks when the gadgets are reloaded, and the claims are forgotten
function gadget:Shutdown()
	local owners = {}
	for owner in pairs(claims) do owners[#owners + 1] = owner end
	for _, owner in ipairs(owners) do Release(owner) end
end
