function widget:GetInfo()
	return {
		name = "1944 Icon Distance",
		desc = "Sets the icon distance, and keeps every unit's stock and info lines for the panels",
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
-- For the info panel and hover tooltip (gui_info_panel.lua) and the build menu (gui_build_menu.lua).
-- Nothing is drawn here: this widget only keeps what the gadgets send.
WG.industry = { resources = unitResources, info = unitInfo }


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
		-- (a game that was loaded can come back with us a spectator: this says)
		local spectating = Spring.GetSpectatingState()
		Spring.Echo(string.format("[industry] you are player %s, team %s, %s", tostring(Spring.GetMyPlayerID()),
			tostring(Spring.GetMyTeamID()), spectating and "SPECTATING" or "playing"))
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
