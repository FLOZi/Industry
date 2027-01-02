-- What makes one cottage unlike the next. In a model with options they are pieces named option_<slot>_<choice>_<stage>, such
-- as option_porch_hood_4: of each slot the building has one choice, and what goes with it is seen from that stage of the
-- building on (Scripts/Options.lua). A choice may have several pieces, or none at all ("none", "no").
--
-- Here are the choices and their odds, for each unitdef that has any: { slot, { choice, odds }, { choice, odds }... }. The odds are out
-- of what they add up to. A building is given its look when it is placed, and it is saved with it (building.look, a table of
-- slot = choice). The first choice stands in for one that is missing or no longer here.

local Looks = {}

Looks.cottage = {
	{ "door", { "green", 35 }, { "red", 25 }, { "wood", 25 }, { "blue", 15 } },
	{ "porch", { "none", 50 }, { "leanto", 25 }, { "hood", 25 } },
	{ "stack", { "mid", 65 }, { "none", 35 } }, -- the chimney in the middle: with "none" there are slates in its place
	{ "back", { "plain", 65 }, { "leanto", 35 } }, -- a lean-to along the back, under a roof that runs on down
	{ "gable", { "plain", 60 }, { "coped", 40 } },
	{ "butt", { "no", 65 }, { "yes", 35 } },
	{ "bench", { "no", 65 }, { "yes", 35 } },
}

Looks.weavers_cottages = { -- (as seen from the front)
	{ "doorl", { "red", 30 }, { "green", 30 }, { "wood", 25 }, { "blue", 15 } },
	{ "doorm", { "green", 35 }, { "red", 25 }, { "wood", 25 }, { "blue", 15 } },
	{ "doorr", { "wood", 30 }, { "green", 30 }, { "red", 25 }, { "blue", 15 } },
	{ "porch", { "leanto", 50 }, { "none", 50 } }, -- before the left hand door
	{ "endstack", { "yes", 65 }, { "no", 35 } }, -- the chimney at the right hand end
	{ "gable", { "plain", 60 }, { "coped", 40 } },
	{ "hoods", { "no", 65 }, { "yes", 35 } }, -- over the other two doors
	{ "butt", { "no", 65 }, { "yes", 35 } },
	{ "bench", { "no", 65 }, { "yes", 35 } },
}

Looks.laithe_house = Looks.weavers_cottages -- (it has their model, until it has its own)

local function Pick(slot)
	local total = 0
	for i = 2, #slot do total = total + slot[i][2] end
	local left = math.random(1, total)
	for i = 2, #slot do
		left = left - slot[i][2]
		if left <= 0 then return slot[i][1] end
	end
end

-- A look for a new building, or nil if they are all alike
function Looks.Random(defName)
	local slots = Looks[defName]
	if type(slots) ~= "table" then return nil end
	local look = {}
	for _, slot in ipairs(slots) do look[slot[1]] = Pick(slot) end
	return look
end

-- The look with every slot filled, and only with choices that there are
function Looks.Whole(defName, look)
	local whole = {}
	for _, slot in ipairs(Looks[defName] or {}) do
		local choice = slot[2][1]
		for i = 2, #slot do
			if look and look[slot[1]] == slot[i][1] then choice = slot[i][1] end
		end
		whole[slot[1]] = choice
	end
	return whole
end

return Looks
