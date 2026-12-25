function gadget:GetInfo()
	return {
		name      = "API Goods",
		desc      = "The goods that exist in the game (GG.Goods, see LuaRules/Includes/goods.lua)",
		author    = "Industry",
		date      = "25 December 2026",
		license   = "GNU GPL v2",
		layer     = -10000,
		enabled   = true
	}
end

-- synced only
if not gadgetHandler:IsSyncedCode() then return end

GG.Goods = VFS.Include("LuaRules/Includes/goods.lua", nil, VFS.ZIP)
