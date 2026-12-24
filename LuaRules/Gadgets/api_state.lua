function gadget:GetInfo()
	return {
		name      = "API State",
		desc      = "Stable object IDs and the serialisable game state (GG.State, see LuaRules/Includes/state.lua)",
		author    = "Industry",
		date      = "24 December 2026",
		license   = "GNU GPL v2",
		layer     = -10000,
		enabled   = true
	}
end

-- synced only
if not gadgetHandler:IsSyncedCode() then return end

-- Gadgets load in file order, and this file sorts before the ones that use GG.State
-- (cmd_deliver, manager_workers), like the other api_* gadgets.
GG.State = VFS.Include("LuaRules/Includes/state.lua", nil, VFS.ZIP)
