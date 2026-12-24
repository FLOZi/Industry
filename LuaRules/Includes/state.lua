--------------------------------------------------------------------------------
-- state.lua
--
-- Stable object IDs and the single, serialisable game-state table.
--
-- Pure Lua 5.1, no dependency on Spring, so it can be tested outside the engine
-- (see tests/). Published to gadgets as GG.State by LuaRules/Gadgets/api_state.lua
--
-- SHAPE
--
--   campaign = {
--     version     = 1,
--     currentTown = 1,
--     towns = {
--       [1] = {
--         id = 1, name = "Home",
--         nextOid = 1,            -- next object ID to hand out (never reused)
--         objects = { [oid] = obj, ... },
--         tickers = { oid, ... }, -- objects whose :Tick() runs periodically
--       },
--     },
--   }
--
-- CONVENTIONS
--
--   oid      Stable object ID, allocated by State.Create. Unique within a town, never
--            reused, survives save/load. Refer to other objects by oid, never by unitID.
--   unitID   The engine handle. NOT game data: it is not saved, it changes on load, and
--            the engine reuses unit IDs after a unit dies. Look it up (obj.unitID or
--            State.UnitOf(oid)) at the moment you call the engine. Do not store it in
--            object fields, and do not capture it across a delayed call.
--   fields   Plain data only: numbers, strings, booleans, nested tables. No functions,
--            no direct references to other objects, no table shared between two places
--            (State.Serialize refuses these and says where). Keys starting with "_" and
--            the names in State.TRANSIENT are runtime-only and are skipped when saving.
--   classes  Methods live on the class (State.NewClass). An instance is plain data with
--            the class as its metatable, so it can be saved and restored. Class-level
--            defaults are fine for scalars, but NEVER assign nil to a field that has a
--            class default (the default would read back through): use false, or set the
--            field in Init, instead. Mutable defaults (tables) belong in Init, never on
--            the class, or every instance would share one table.
--
-- SAVE FORMAT
--
--   State.Serialize() returns a Lua table literal with sorted keys, so the same state
--   always produces the same text. State.Deserialize() parses it in an empty
--   environment (no globals reachable), checks it, and only then replaces the live
--   state; on any problem it returns nil, message and leaves the live state untouched.
--   To change the data model, bump State.VERSION and add State.migrations[oldVersion].
--
--   Not saved, by design: engine unit IDs, pending GG.Delay calls, and anything in a
--   gadget's own local tables. After Deserialize, re-create the units and
--   State.Bind(obj, unitID) each one.
--------------------------------------------------------------------------------

local State = {}

State.VERSION = 1

-- Field names that are never saved (in addition to anything starting with "_").
State.TRANSIENT = { unitID = true }

-- migrations[n] upgrades a version-n root table to version n+1 and returns it.
State.migrations = {}

-- typeName -> class
State.classes = {}
local classes = State.classes

local campaign
local byUnit = {}   -- unitID -> oid, current town only, runtime only


--------------------------------------------------------------------------------
-- Campaign / towns
--------------------------------------------------------------------------------

local function NewTown(id, name)
	return { id = id, name = name, nextOid = 1, objects = {}, tickers = {} }
end

-- Throws away everything and starts a fresh single-town campaign.
function State.Reset()
	campaign = {
		version     = State.VERSION,
		currentTown = 1,
		towns       = { [1] = NewTown(1, "Home") },
	}
	byUnit = {}
	return campaign
end

function State.Campaign()
	return campaign
end

-- The town with this ID, or the current town if none is given.
function State.Town(townID)
	return campaign.towns[townID or campaign.currentTown]
end


--------------------------------------------------------------------------------
-- Classes
--------------------------------------------------------------------------------

-- Makes (or, on a gadget reload, replaces) the class called typeName. Instances of an
-- older class table of the same name keep working but do not see later changes.
function State.NewClass(typeName, parent)
	assert(type(typeName) == "string" and typeName ~= "", "State.NewClass needs a type name")
	local cls = {}
	cls.__index = cls
	cls.typeName = typeName
	cls.parent = parent
	if parent then
		setmetatable(cls, { __index = parent })
	end
	classes[typeName] = cls
	return cls
end


--------------------------------------------------------------------------------
-- Objects
--------------------------------------------------------------------------------

-- Creates an instance of cls with a fresh oid and registers it in the current town.
-- Each class's own Init(self) runs, parent first, to set up per-instance tables.
function State.Create(cls)
	assert(cls and cls.typeName, "State.Create needs a class made with State.NewClass")
	local town = State.Town()
	local oid = town.nextOid
	town.nextOid = oid + 1

	local obj = setmetatable({}, cls)
	obj.type = cls.typeName
	obj.oid = oid

	local chain = {}
	local c = cls
	while c do
		chain[#chain + 1] = c
		c = c.parent
	end
	-- (No rawget: it does not exist in Spring's synced Lua.) A class that does not define
	-- its own Init reads its parent's through the metatable, so only call an Init that
	-- differs from the one the parent provides.
	for i = #chain, 1, -1 do
		local class = chain[i]
		local init = class.Init
		if init and init ~= (class.parent and class.parent.Init) then
			init(obj)
		end
	end

	town.objects[oid] = obj
	return obj
end

function State.Get(oid)
	if oid == nil then
		return nil
	end
	return State.Town().objects[oid]
end

-- Calls fn(obj) for every object in the current town, in ascending oid order.
function State.ForEach(fn)
	local objects = State.Town().objects
	local oids = {}
	for oid in pairs(objects) do
		oids[#oids + 1] = oid
	end
	table.sort(oids)
	for i = 1, #oids do
		local obj = objects[oids[i]]
		if obj then
			fn(obj)
		end
	end
end

-- Removes the object, its unit binding and any ticker entry. References to its oid
-- elsewhere are left alone and will simply stop resolving (State.Get returns nil).
function State.Remove(oid)
	local town = State.Town()
	local obj = town.objects[oid]
	if not obj then
		return false
	end
	State.Unbind(obj)
	town.objects[oid] = nil
	State.RemoveTicker(oid)
	return true
end


--------------------------------------------------------------------------------
-- Engine handles
--------------------------------------------------------------------------------

function State.Bind(obj, unitID)
	assert(unitID ~= nil, "State.Bind needs a unitID")
	if obj.unitID then
		byUnit[obj.unitID] = nil
	end
	local previous = byUnit[unitID]
	if previous and previous ~= obj.oid then
		-- The engine handed out a unit ID that an object still claims: it missed a
		-- UnitDestroyed. Drop the stale claim rather than let two objects share a unit.
		local stale = State.Get(previous)
		if stale then
			stale.unitID = nil
		end
	end
	obj.unitID = unitID
	byUnit[unitID] = obj.oid
end

function State.Unbind(obj)
	if obj.unitID then
		if byUnit[obj.unitID] == obj.oid then
			byUnit[obj.unitID] = nil
		end
		obj.unitID = nil
	end
end

function State.GetByUnit(unitID)
	if unitID == nil then
		return nil
	end
	return State.Get(byUnit[unitID])
end

function State.UnitOf(oid)
	local obj = State.Get(oid)
	return obj and obj.unitID
end


--------------------------------------------------------------------------------
-- Tickers
--------------------------------------------------------------------------------

function State.AddTicker(oid)
	local tickers = State.Town().tickers
	for i = 1, #tickers do
		if tickers[i] == oid then
			return false
		end
	end
	tickers[#tickers + 1] = oid
	return true
end

function State.RemoveTicker(oid)
	local tickers = State.Town().tickers
	for i = #tickers, 1, -1 do
		if tickers[i] == oid then
			table.remove(tickers, i)
		end
	end
end

-- Calls fn(obj) for each ticker, in the order they were added. Works on a snapshot,
-- so fn may add or remove tickers.
function State.ForEachTicker(fn)
	local town = State.Town()
	local snapshot = {}
	for i = 1, #town.tickers do
		snapshot[i] = town.tickers[i]
	end
	for i = 1, #snapshot do
		local obj = town.objects[snapshot[i]]
		if obj then
			fn(obj)
		end
	end
end


--------------------------------------------------------------------------------
-- Serialising
--------------------------------------------------------------------------------

local function IsTransient(key)
	return type(key) == "string" and (State.TRANSIENT[key] or key:sub(1, 1) == "_")
end

local function FormatNumber(n, path)
	if n ~= n or n == math.huge or n == -math.huge then
		error("cannot save a non-finite number at " .. path, 0)
	end
	if n == math.floor(n) and n > -2^53 and n < 2^53 then
		return string.format("%d", n)
	end
	return string.format("%.17g", n) -- enough digits to read back the exact same number
end

local function KeyLess(a, b)
	local ta, tb = type(a), type(b)
	if ta == tb then
		return a < b
	end
	return ta == "number" -- numbers sort before strings
end

local function Write(value, indent, path, seen, out)
	local t = type(value)
	if t == "number" then
		out[#out + 1] = FormatNumber(value, path)
	elseif t == "string" then
		out[#out + 1] = string.format("%q", value)
	elseif t == "boolean" then
		out[#out + 1] = value and "true" or "false"
	elseif t == "table" then
		if seen[value] then
			error("table appears twice, at " .. seen[value] .. " and " .. path ..
			      " (shared tables and cycles cannot be saved; copy it)", 0)
		end
		seen[value] = path

		local keys = {}
		for k in pairs(value) do
			if not IsTransient(k) then
				local kt = type(k)
				if kt ~= "number" and kt ~= "string" then
					error("cannot save a " .. kt .. " key at " .. path, 0)
				end
				keys[#keys + 1] = k
			end
		end
		table.sort(keys, KeyLess)

		if #keys == 0 then
			out[#out + 1] = "{}"
		else
			local pad = string.rep("\t", indent + 1)
			out[#out + 1] = "{\n"
			for i = 1, #keys do
				local k = keys[i]
				local keyText
				if type(k) == "number" then
					keyText = FormatNumber(k, path)
				else
					keyText = string.format("%q", k)
				end
				out[#out + 1] = pad .. "[" .. keyText .. "] = "
				Write(value[k], indent + 1, path .. "." .. tostring(k), seen, out)
				out[#out + 1] = ",\n"
			end
			out[#out + 1] = string.rep("\t", indent) .. "}"
		end
	else
		error("cannot save a " .. t .. " value at " .. path, 0)
	end
end

-- Returns the whole campaign as text, or raises an error naming the offending field.
function State.Serialize()
	local out = {}
	Write(campaign, 0, "state", {}, out)
	return table.concat(out)
end

-- Compiles src so that it can see no globals at all.
local function CompileSandboxed(src)
	if setfenv then -- Lua 5.1 (Spring)
		local chunk, err = loadstring(src, "state")
		if not chunk then
			return nil, err
		end
		setfenv(chunk, {})
		return chunk
	end
	return load(src, "state", "t", {}) -- Lua 5.2+ (tests)
end

-- Parses a table literal with no access to globals. Guards against code in a save
-- file, not against one that is merely enormous.
function State.ParseTable(str)
	if type(str) ~= "string" then
		return nil, "expected a string"
	end
	local chunk, err = CompileSandboxed("return " .. str)
	if not chunk then
		return nil, err
	end
	local ok, value = pcall(chunk)
	if not ok then
		return nil, value
	end
	if type(value) ~= "table" then
		return nil, "not a table"
	end
	return value
end

local function Validate(root)
	if type(root.version) ~= "number" then
		return "no version"
	end
	if type(root.towns) ~= "table" then
		return "no towns"
	end
	if type(root.towns[root.currentTown]) ~= "table" then
		return "current town " .. tostring(root.currentTown) .. " does not exist"
	end
	for townID, town in pairs(root.towns) do
		if type(town) ~= "table" or type(town.objects) ~= "table" then
			return "town " .. tostring(townID) .. " is malformed"
		end
		local highest = 0
		for oid, obj in pairs(town.objects) do
			if type(oid) ~= "number" or type(obj) ~= "table" then
				return "town " .. tostring(townID) .. " has a malformed object entry"
			end
			if obj.oid ~= oid then
				return "object stored at oid " .. oid .. " says its oid is " .. tostring(obj.oid)
			end
			if not classes[obj.type] then
				return "unknown object type '" .. tostring(obj.type) .. "' at oid " .. oid
			end
			if oid > highest then
				highest = oid
			end
		end
		if type(town.nextOid) ~= "number" or town.nextOid <= highest then
			return "town " .. tostring(townID) .. " would reuse an oid (nextOid is not past " .. highest .. ")"
		end
		town.tickers = town.tickers or {}
		for _, oid in ipairs(town.tickers) do
			if not town.objects[oid] then
				return "town " .. tostring(townID) .. " ticks oid " .. tostring(oid) .. ", which does not exist"
			end
		end
	end
end

-- Replaces the live state with the saved one. Returns true, or nil and a reason, in
-- which case the live state is exactly as it was. Units are not restored: afterwards,
-- create each unit again and State.Bind(obj, unitID).
function State.Deserialize(str)
	local root, err = State.ParseTable(str)
	if not root then
		return nil, "could not read state: " .. tostring(err)
	end

	if type(root.version) == "number" then
		if root.version > State.VERSION then
			return nil, "state is version " .. root.version .. ", this game reads up to " .. State.VERSION
		end
		while root.version < State.VERSION do
			local migrate = State.migrations[root.version]
			if not migrate then
				return nil, "no migration from state version " .. root.version
			end
			local from = root.version
			root = migrate(root)
			if type(root) ~= "table" or root.version ~= from + 1 then
				return nil, "migration from version " .. from .. " did not produce version " .. (from + 1)
			end
		end
	end

	local problem = Validate(root)
	if problem then
		return nil, "state is invalid: " .. problem
	end

	for _, town in pairs(root.towns) do
		for _, obj in pairs(town.objects) do
			obj.unitID = nil
			setmetatable(obj, classes[obj.type])
		end
	end

	campaign = root
	byUnit = {}
	State.ForEach(function(obj)
		if obj.OnRestore then
			obj:OnRestore()
		end
	end)
	return true
end

State.Reset()

return State
