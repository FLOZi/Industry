function widget:GetInfo()
	return {
		name = "1944 Icon Distance",
		desc = "Sets Icon Distance to a suitable level for Spring: 1944",
		author = "Craig Lawrence",
		date = "09-12-2008",
		license = "Public Domain",
		layer = 1,
		enabled = true
	}
end

local unitIconDist = 0

local unitResources = {}
local unitInfo = {} -- unitID -> its info lines (workers, or a home's residents), from the gadgets
WG.industry = { resources = unitResources, info = unitInfo } -- for the info panel (gui_info_panel.lua)


local function SetUnitResourceUI(unitID, resource, amount)
	--Spring.Echo("LUAUI", unitID, resource, amount)
	if not unitResources[unitID] then unitResources[unitID] = {} end
	unitResources[unitID][resource] = amount
end

local function SetUnitInfoUI(unitID, text)
	local lines = {}
	for line in (text or ""):gmatch("[^\n]+") do lines[#lines + 1] = line end
	unitInfo[unitID] = lines
end

-- Once the game is running, ask for everything again: after an engine load the gadgets sent it
-- before this widget was listening (see SaveLoad.Resend in game_saveload.lua), and a reloaded
-- widget has forgotten it
local asked = false
function widget:Update()
	if not asked and Spring.GetGameFrame() > 0 then
		asked = true
		Spring.SendLuaRulesMsg("indresync")
	end
end

function widget:UnitDestroyed(unitID)
	unitResources[unitID] = nil
	unitInfo[unitID] = nil
end

function widget:Initialize()
	unitIconDist = Spring.GetConfigInt('UnitIconDist')
	Spring.SendCommands("disticon 2500")
	
	widgetHandler:RegisterGlobal("SetUnitResourceUIEvent", SetUnitResourceUI)
	widgetHandler:RegisterGlobal("SetUnitInfoUIEvent", SetUnitInfoUI)
end

function widget:Shutdown()
	Spring.SetConfigInt('UnitIconDist', unitIconDist)
	widgetHandler:DeregisterGlobal("SetUnitResourceUIEvent")
	widgetHandler:DeregisterGlobal("SetUnitInfoUIEvent")
end

local function ResourceCounter(resourceTable, height)
	gl.PushMatrix()
	gl.Billboard()
	for resource, amount in pairs(resourceTable) do
		if amount > 0 then
			gl.Text(resource .. ": " .. amount, 0, height + 8, 20, "c")
			height = height + 16
		end
	end
	gl.PopMatrix()
end

-- The selected buildings' lists, to the right of the building, a line each, first line on top
local function InfoLines(lines, height)
	gl.PushMatrix()
	gl.Billboard()
	for i, line in ipairs(lines) do
		-- "~bar|Working|0.30" is a progress bar for the info panel; here it is plain text
		local label, fraction = line:match("^~bar|(.-)|([%d%.]+)$")
		if label then
			line = string.format("%s %d%%", label, math.floor((tonumber(fraction) or 0) * 100 + 0.5))
		end
		gl.Text(line, 60, height + 8 - (i - 1) * 16, 14, "o")
	end
	gl.PopMatrix()
end

function widget:DrawWorldPreUnit()
	for _, unitID in ipairs(Spring.GetSelectedUnits()) do
		if unitInfo[unitID] and Spring.IsUnitVisible(unitID) then
			gl.DrawFuncAtUnit(unitID, true, InfoLines, unitInfo[unitID], math.max(Spring.GetUnitHeight(unitID), 0))
		end
	end
	for _,unitID in ipairs(Spring.GetAllUnits()) do
		if (Spring.IsUnitVisible(unitID)) then
			if unitResources[unitID] then
				gl.DrawFuncAtUnit(unitID, true, ResourceCounter, unitResources[unitID], math.max(Spring.GetUnitHeight(unitID), 0))
			end
		end
	end
end