function gadget:GetInfo()
	return {
		name = "Stray ground decals",
		desc = "Puts right the ground decals that the engine's own save brings back",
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
-- would lose them then; none does.) The engine's own, under finished buildings, are of another type.
--
-- Those stay, but may have the wrong picture. All the pictures are in one big one (the atlas), and what the save has is whereabouts
-- in it a decal's own was. When the game has been given more of them since, they are somewhere else, and a building
-- stands on a piece of another picture (dark plates with hard edges under the brickworks: FLOZi, 1 January 2027). So each is given its own again, by name.
--------------------------------------------------------------------------------

local function Plates()
	local count = 0
	for _, id in ipairs(Spring.GetAllGroundDecals()) do
		local owner = Spring.GetGroundDecalType(id) == "plate" and Spring.GetGroundDecalOwner(id)
		local ud = owner and UnitDefs[Spring.GetUnitDefID(owner) or 0] -- (not a feature's: their IDs come after the units')
		local texture = ud and ud.customParams.groundplate -- (put there by unitdefs_post.lua)
		if texture and Spring.GetGroundDecalTexture(id, true) ~= texture and Spring.SetGroundDecalTexture(id, texture, true) then
			-- and its bumps: as the engine names them, or none
			if not Spring.SetGroundDecalTexture(id, (texture:gsub("(%.[^.]*)$", "_normal%1")), false) then
				Spring.SetGroundDecalTexture(id, "%FB_NORM%", false)
			end
			count = count + 1
		end
	end
	if count > 0 then Spring.Echo("[decals] " .. count .. " ground plates given their own picture again") end
end

-- Once, when everything has been loaded
function gadget:Update()
	gadgetHandler:RemoveCallIn("Update")
	if Spring.GetAllGroundDecals and Spring.GetGroundDecalOwner then Plates() end
end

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
