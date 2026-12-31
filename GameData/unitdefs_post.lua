-- USEFUL FUNCTIONS & INCLUDES
VFS.Include("LuaRules/Includes/utilities.lua", nil, VFS.ZIP)

local function RecursiveReplaceStrings(t, name, replacedMap)
	if (replacedMap[t]) then
		return  -- avoid recursion / repetition
	end
	replacedMap[t] = true
	local changes = {}
	for k, v in pairs(t) do
		if (type(v) == 'string') then
			t[k] = v:gsub("<NAME>", name)
		end
		if (type(v) == 'table') then
			RecursiveReplaceStrings(v, name, replacedMap)
		end
	end 
end

local function ReplaceStrings(t, name)
	local replacedMap = {}
	RecursiveReplaceStrings(t, name, replacedMap)
end

local BUILDYARD
local OPTIONS = {}
-- Process ALL the units!
for name, ud in pairs(UnitDefs) do
	if name == "log_buildersyard" then 
		BUILDYARD = ud 
		BUILDYARD["buildoptions"] = {}
	end
	-- Replace all occurences of <NAME> with the respective values
	ReplaceStrings(ud, ud.unitname or name)
	--Spring.Echo(name)
	local cp = ud.customparams
	-- A building with a box to be hit has a slightly larger one to be clicked on, unless it says otherwise
	if cp and cp.baseclass == "Building" and ud.collisionvolumetype == "box" and not ud.selectionvolumescales then
		local x, y, z = tostring(ud.collisionvolumescales):match("^%s*(%S+)%s+(%S+)%s+(%S+)%s*$")
		ud.selectionvolumetype = "box"
		ud.selectionvolumescales = string.format("%g %g %g", x + 6, y + 4, z + 6)
		ud.selectionvolumeoffsets = ud.collisionvolumeoffsets
	end
	-- convert all customparams subtables back into strings for Spring
	if cp then
		-- The engine does not tell Lua the name of a building's ground plate: gfx_sites.lua needs it
		if ud.usebuildinggrounddecal then
			cp.groundplate = ud.buildinggrounddecaltype
		end
		-- The yard builds the parts of composite sites too, so the engine places them (its ghost,
		-- its grid) and the order goes to a yard. The build menu hides them from the yard's own
		-- list and offers them from their anchor instead (gui_site_parts.lua); an anchor itself
		-- has no build options, which with a yardmap would make it a factory to the engine.
		if (cp.baseclass == "Building" and not cp.nobuild) or cp.partof then
			table.insert(OPTIONS, name)
		end
		for k, v in pairs (cp) do
			if type(v) == "table" or type(v) == "boolean" then
				cp[k] = table.serialize(v)
			end
		end
	end
	
end

for name, ud in pairs(UnitDefs) do
	--table.insert(BUILDYARD["buildoptions"], name)
end
BUILDYARD["buildoptions"] = OPTIONS