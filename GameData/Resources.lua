-- Wiki: http://springrts.com/wiki/Resources.lua

local	resources = {
	graphics = {
		-- Spring Defaults
		trees = {
			bark		= 'Bark.bmp',
			leaf		= 'bleaf.bmp',
			gran1		= 'gran.bmp',
			gran2		= 'gran2.bmp',
			birch1		= 'birch1.bmp',
			birch2		= 'birch2.bmp',
			birch3		= 'birch3.bmp',
		},
		maps = {
			detailtex	= 'detailtex2.bmp',
			watertex	= 'ocean.jpg',
		},
		-- Textures for Lua ground decals. The engine names them by position: maindecal_1, ...
		decals = {
			'unittextures/furrow.png', -- LuaRules/Gadgets/gfx_fields.lua relies on this being first
			'unittextures/scrub.png', -- on this being second
			'unittextures/gateway.png', -- on this being third
			'unittextures/scrub_patch.png', -- and on this being fourth
			'unittextures/yard_ground.png', -- LuaRules/Gadgets/gfx_yard.lua relies on this being fifth
			'unittextures/clay_hole.png', -- LuaRules/Gadgets/production_works_bricks.lua relies on this being sixth
			'unittextures/footpath.png', -- LuaRules/Gadgets/gfx_roads.lua relies on this being seventh
			'unittextures/stone_hole.png', -- LuaRules/Gadgets/production_works_bricks.lua relies on this being eighth
			'unittextures/road_verge.png', -- LuaRules/Gadgets/gfx_roads.lua relies on this being ninth
			'unittextures/road_stone.png', -- tenth
			'unittextures/footpath_end.png', -- eleventh
			'unittextures/road_verge_end.png', -- twelfth
			'unittextures/road_stone_end.png', -- thirteenth
			'unittextures/footpath_fade.png', -- fourteenth
			'unittextures/road_verge_fade.png', -- fifteenth
			'unittextures/road_stone_fade.png', -- sixteenth
			'unittextures/stubble.png', -- and gfx_fields.lua on this being seventeenth
		},
		groundfx = {
			groundflash	= 'groundflash.tga',
			groundring	= 'groundring.tga',
			seismic		= 'circles.tga',
		},
		projectiletextures = {
			circularthingy		= 'circularthingy.tga',
			laserend			= 'laserend.tga',
			laserfalloff		= 'laserfalloff.tga',
			randdots			= 'randdots.tga',
			smoketrail			= 'smoketrail.tga',
			wake				= 'wake.tga',
			flare				= 'flare.tga',
			explo				= 'explo.tga',
			explofade			= 'explofade.tga',
			heatcloud			= 'explo.tga',
			flame				= 'flame.tga',
			muzzleside			= 'muzzleside.tga',
			muzzlefront			= 'muzzlefront.tga',
			largebeam			= 'largelaserfalloff.tga',
		},
	}
}

local VFSUtils = VFS.Include('gamedata/VFSUtils.lua')

local function AutoAdd(subDir, map, filter)
	local dirList = RecursiveFileSearch("bitmaps/" .. subDir)
	for _, fullPath in ipairs(dirList) do
		local path, key, ext = fullPath:match("bitmaps/(.*/(.*)%.(.*))")
		if not fullPath:match("/%.svn") then
			local subTable = resources["graphics"][subDir] or {}
			resources["graphics"][subDir] = subTable
			if not filter or filter == ext then
				if not map then
					table.insert(subTable, path)
				else -- a mapped subtable
					subTable[key] = path
				end
			end
		end
	end
end

-- Add mod projectiletextures
AutoAdd("projectiletextures", true)

return resources
