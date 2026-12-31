-- For buildings with options (LuaRules/Configs/building_looks.lua). Include this after Building.lua, and call HideOptions() first
-- thing in script.Create. Pieces named option_<slot>_<choice>_<stage> are seen if that is the building's choice, once it is
-- built up to that stage.

local options = {} -- { piece, slot, choice, stage }
for name, number in pairs(Spring.GetUnitPieceMap(unitID)) do
	local slot, choice, stage = name:match("^option_(%a+)_(%a+)_(%d+)$")
	if slot then options[#options + 1] = { number, slot, choice, tonumber(stage) } end
end

local look -- nil until the game has said (Building.Dress in manager_workers.lua)
local reached = 0

local function ShowOptions()
	for _, option in ipairs(options) do
		if look and look[option[2]] == option[3] and option[4] <= reached then Show(option[1]) else Hide(option[1]) end
	end
end
HideOptions = ShowOptions

function Dress(newLook)
	look = newLook
	ShowOptions()
end

-- What it has in this slot, or nil if that is not known yet
function Choice(slot)
	return look and look[slot]
end

-- Building.lua calls this as the stages are reached
function OnStage(stage)
	reached = stage
	ShowOptions()
end
