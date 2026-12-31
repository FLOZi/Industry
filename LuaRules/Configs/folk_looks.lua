-- What folk look like. In their models the joints (pelvis, torso, lleg...) are empty, and what is
-- seen hangs from them in pieces named <what>_<look>, such as hair_2 or torso_jacket. Everyone has
-- all of them, and Scripts/Folk.lua hides those they are not wearing.
--
-- A look is a table of numbers, one for each of `choices`, and is saved with the person
-- (worker.look). For a new choice add it to `choices` and `Pieces`; a save made before it has
-- no number for it, and the first is taken. Trades or classes that dress differently can be done here
-- too: change the numbers for the clothes, keep hair and beard, and call worker:Dress().

local function Both(list, ...) -- the same for the left and the right
	for _, name in ipairs({ ... }) do
		list[#list + 1] = "l" .. name
		list[#list + 1] = "r" .. name
	end
end

local Looks = {}

Looks.folk_male = {
	-- { name, how many, odds }: the odds are out of what they add up to; without them all are as likely
	-- hats: cap, felt, none, and flat caps in three cloths (half of all men)
	choices = { { "hair", 4 }, { "beard", 2 }, { "hat", 6, { 2, 4, 4, 4, 3, 3 } }, { "top", 3 }, { "legs", 2 } },
	Pieces = function(look)
		local top = ({ "waistcoat1", "waistcoat2", "jacket" })[look.top]
		local legs = "trousers" .. look.legs
		local hat = ({ "cap", "felt", false, "flat1", "flat2", "flat3" })[look.hat] -- false: bare-headed
		-- under a flat cap only the hair at the sides and back is there: the rest would not be seen
		local hair = hat and hat:find("flat", 1, true) and "sides_" or "hair_"
		local list = { "head_man", hair .. look.hair, "torso_" .. top, "pelvis_" .. legs }
		Both(list, "uparm_" .. top, "loarm_" .. top, "thigh_" .. legs, "leg_" .. legs, "foot_boot")
		if look.beard == 2 then list[#list + 1] = "beard_" .. look.hair end
		if hat then list[#list + 1] = "hat_" .. hat end
		return list
	end,
}

Looks.folk_female = {
	choices = { { "hair", 4 }, { "hat", 3 }, { "top", 2 }, { "skirt", 3 }, { "apron", 3 }, { "shawl", 3 } },
	Pieces = function(look)
		local top = "bodice" .. look.top
		local list = { "head_woman", "hair_" .. look.hair, "torso_" .. top, "skirt_" .. look.skirt }
		Both(list, "uparm_" .. top, "loarm_" .. top, "leg_stocking", "foot_boot")
		list[#list + 1] = ({ "hat_bonnet", "hat_cap" })[look.hat]
		if look.apron < 3 then list[#list + 1] = "apron_" .. look.apron end
		if look.shawl < 3 then list[#list + 1] = "shawl_" .. look.shawl end
		return list
	end,
}
Looks.folk_builder = Looks.folk_male

-- A number from 1 to `count`, by the odds if there are any
local function Pick(count, odds)
	if not odds then return math.random(1, count) end
	local total = 0
	for _, odd in ipairs(odds) do total = total + odd end
	local left = math.random(1, total)
	for i, odd in ipairs(odds) do
		left = left - odd
		if left <= 0 then return i end
	end
end

-- A look for someone new
function Looks.Random(defName)
	local look = {}
	for _, choice in ipairs(Looks[defName].choices) do
		look[choice[1]] = Pick(choice[2], choice[3])
	end
	return look
end

-- The pieces someone with this look shows: worn[piece name] = true
function Looks.Worn(defName, look)
	local whole = {}
	for _, choice in ipairs(Looks[defName].choices) do
		local n = look and look[choice[1]]
		whole[choice[1]] = n and n >= 1 and n <= choice[2] and n or 1
	end
	local worn = {}
	for _, name in ipairs(Looks[defName].Pieces(whole)) do worn[name] = true end
	return worn
end

return Looks
