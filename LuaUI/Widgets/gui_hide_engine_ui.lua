function widget:GetInfo()
	return {
		name    = "Hide engine UI",
		desc    = "Hides the engine's resource bars and tooltip, which our own panels replace",
		author  = "FLOZi",
		date    = "27 December 2026",
		license = "GNU GPL, v2 or later",
		layer   = -10,
		enabled = true,
		handler = true, -- Spring.SendCommands from a widget needs it
	}
end

-- The engine's command menu is hidden by gui_build_menu.lua, which replaces it. Everything
-- hidden here comes back when this widget is turned off.

local HIDE = { "resbar", "tooltip" }

function widget:Initialize()
	for _, command in ipairs(HIDE) do Spring.SendCommands(command .. " 0") end
end

function widget:Shutdown()
	for _, command in ipairs(HIDE) do Spring.SendCommands(command .. " 1") end
end
