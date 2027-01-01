function gadget:GetInfo()
	return {
		name = "Stray ground decals",
		desc = "Clears the Lua ground decals that the engine's own save brings back, which nobody knows any more",
		author = "Industry",
		date = "1 January 2027",
		license = "GNU GPL v2",
		layer = -20000, -- before any gadget that makes ground decals
		enabled = true
	}
end

if gadgetHandler:IsSyncedCode() then return false end

--------------------------------------------------------------------------------
-- The engine's save (/save, a .ssf) has every ground decal in it, those made by Lua too, but not the unsynced Lua that made
-- them: that starts afresh, and makes its own again. So the old ones were there twice, and stayed when what they
-- belonged to had gone (the ground plate of a building site that was removed: FLOZi, 1 January 2027).
--
-- When this runs no gadget has made any yet, and widgets are not loaded, so every one there is belongs to nobody.
-- After /luarules reload there are none, as each gadget takes its own away. (A widget that makes ground decals
-- would lose them then; none does.) The engine's own, under finished buildings, are of another type and are left alone.
--------------------------------------------------------------------------------

function gadget:Initialize()
	if not (Spring.GetAllGroundDecals and Spring.GetGroundDecalType) then return end
	local count = 0
	for _, id in ipairs(Spring.GetAllGroundDecals()) do
		if Spring.GetGroundDecalType(id) == "lua" then
			Spring.SetGroundDecalAlpha(id, 0, 0) -- (first: the engine can go on showing one that has been destroyed)
			Spring.DestroyGroundDecal(id)
			count = count + 1
		end
	end
	if count > 0 then Spring.Echo("[decals] " .. count .. " old ground decals from the save cleared") end
end
