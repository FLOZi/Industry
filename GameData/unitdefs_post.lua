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
local PARTS = {} -- { part = unitdef name, anchor = unitdef name }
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
	-- convert all customparams subtables back into strings for Spring
	if cp then
		if cp.baseclass == "Building" and not cp.nobuild then
			table.insert(OPTIONS, name)
		end
		-- A part of a composite site is offered by its anchor, which has to be a builder for the
		-- engine to show its build options. The order is never carried out by it: the order is
		-- refused after the site is placed (cmd_deliver.lua), and a yard builds the site.
		if cp.partof then
			PARTS[#PARTS + 1] = { part = name, anchor = cp.partof }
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

for _, p in ipairs(PARTS) do
	local anchor = UnitDefs[p.anchor]
	if anchor then
		anchor.builder = true
		anchor.builddistance = 9999999999999
		anchor.canbeassisted = false
		-- A builder that cannot move is treated as a factory: choosing a build option queues it
		-- there and then, with no position, and the player is never asked where. The yard has the
		-- same flag for the same reason (it also lets the engine take a placement order).
		anchor.canmove = true
		anchor.workertime = 1
		anchor.buildoptions = anchor.buildoptions or {}
		table.insert(anchor.buildoptions, p.part)
		anchor.customparams = anchor.customparams or {}
		anchor.customparams.anchor = "true"
	else
		Spring.Echo("unitdefs_post: " .. p.part .. " is a part of '" .. tostring(p.anchor) .. "', which there is no unitdef for")
	end
end