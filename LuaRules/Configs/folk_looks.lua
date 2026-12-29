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
	choices = { { "hair", 4 }, { "beard", 2 }, { "hat", 3 }, { "top", 3 }, { "legs", 2 } }, -- { name, how many }
	Pieces = function(look)
		local top = ({ "waistcoat1", "waistcoat2", "jacket" })[look.top]
		local legs = "trousers" .. look.legs
		local list = { "head_man", "hair_" .. look.hair, "torso_" .. top, "pelvis_" .. legs }
		Both(list, "uparm_" .. top, "loarm_" .. top, "thigh_" .. legs, "leg_" .. legs, "foot_boot")
		if look.beard == 2 then list[#list + 1] = "beard_" .. look.hair end
		list[#list + 1] = ({ "hat_cap", "hat_felt" })[look.hat] -- or bare-headed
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

-- A look for someone new
function Looks.Random(defName)
	local look = {}
	for _, choice in ipairs(Looks[defName].choices) do
		look[choice[1]] = math.random(1, choice[2])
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
