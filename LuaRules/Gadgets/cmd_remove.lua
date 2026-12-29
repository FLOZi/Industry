function gadget:GetInfo()
	return {
		name = "Remove",
		desc = "The info panel's Remove button: takes away something the player has put down",
		author = "FLOZi",
		date = "29 December 2026",
		license = "GNU GPL v2",
		layer = 2,
		enabled = true
	}
end

if (gadgetHandler:IsSyncedCode()) then
--SYNCED

--------------------------------------------------------------------------------
-- A class of object can be removed if it has the method
--   TryRemove()   returns true if it may go now, else false and why not, for the player
-- and it says so to the info panel with GG.Removable.Tell(self), from its SendInfo. What
-- follows from it going is seen to by its OnDestroyed, as however else it is lost.
--
-- Public unit rules params, for gui_info_panel.lua:
--   removable    1
--   anchorUnit   the unit it is a part of (-1: none), which is selected once it has gone (as the parts of a
--                composite site have: production_sites.lua)
--------------------------------------------------------------------------------

local State = GG.State

GG.Removable = {
	Tell = function(obj, anchor)
		if not obj.unitID then return end
		Spring.SetUnitRulesParam(obj.unitID, "removable", 1, { public = true })
		-- (said even if there is none: its anchor may have gone, and the ID be reused)
		Spring.SetUnitRulesParam(obj.unitID, "anchorUnit", anchor and anchor.unitID or -1, { public = true })
	end,
}

-- From gui_info_panel.lua:  indremove <unitID>
function gadget:RecvLuaMsg(msg, playerID)
	local unitID = msg:match("^indremove (%d+)$")
	if not unitID then return false end
	local _, _, spectator = Spring.GetPlayerInfo(playerID, false)
	if spectator then return true end
	local obj = State.GetByUnit(tonumber(unitID))
	if not (obj and obj.TryRemove) then return true end
	local ok, why = obj:TryRemove()
	if ok then
		if GG.Stations then GG.Stations.Clear(obj) end -- let them out first
		Spring.DestroyUnit(obj.unitID, false, true) -- (as if reclaimed: no explosion)
	else
		Spring.SendMessageToPlayer(playerID, "Can't remove that: " .. why)
	end
	return true
end


else
-- UNSYNCED
end
