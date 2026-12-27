function gadget:GetInfo()
	return {
		name = "Save and Load",
		desc = "Saves the game state, and puts the world back together from it: GG.SaveLoad, plus the engine's /save and /loadgame",
		author = "Industry",
		date = "27 December 2026",
		license = "GNU GPL v2",
		layer = 1, -- after api_delay, whose frame count GG.Delay relies on
		enabled = true
	}
end

--------------------------------------------------------------------------------
-- WHAT IS SAVED
--
-- Everything in GG.State (see LuaRules/Includes/state.lua): every building, folk, task and
-- field, with stock, hunger, reservations and where each task's workers have got to, and
-- where each of the folk stands. Written as one Lua table text.
--
-- WHAT IS NOT, AND HOW LOADING MAKES UP FOR IT
--
--   * Units. They are made again from the objects (same unitdef, same place; a site gets
--     the same build progress) and bound to them.
--   * Orders. Every worker on a task is given the step it was on again, so a walk or a
--     pick-up starts over. Workers with no task stand where they were.
--   * Reservations ("this stock is promised to a trip", "this space to a delivery").
--     Trips that were under way start over, so what they had promised is let go.
--   * Anything GG.Delay was going to do. Cleared; nothing in it is worth keeping.
--   * What a gadget keeps in local tables. Fields draw themselves again from their
--     objects, see production_fields.lua.
--
-- HOW IT IS USED
--
--   GG.SaveLoad.Capture()          -> the text
--   GG.SaveLoad.Restore(text)      -> true, or nil and the reason (nothing changed then)
--   GG.SaveLoad.Quick(slot) / GG.SaveLoad.QuickLoad(slot)   keep a save in memory, for the
--                                  dev commands ind_save and ind_load
--
-- The engine's /save <name> and /loadgame call gadget:Save and gadget:Load below, which write
-- the same text into the save file.
--------------------------------------------------------------------------------

if not gadgetHandler:IsSyncedCode() then return end

local State = GG.State
local FORMAT = 1

local SaveLoad = { slots = {}, loaded = false }
GG.SaveLoad = SaveLoad

-- Set by Restore, acted on at the next frame: the first orders are given only once the
-- frame counter GG.Delay counts from is right again
local resumePending = false

local function Sorted(list)
	table.sort(list)
	return list
end

-- Every object, in oid order
local function Objects()
	local list = {}
	State.ForEach(function(obj) list[#list + 1] = obj end)
	table.sort(list, function(a, b) return a.oid < b.oid end)
	return list
end

function SaveLoad.Capture()
	for _, obj in ipairs(Objects()) do
		-- folk are the only ones who move; a building is where it was put
		if obj.type == "worker" and obj.unitID then
			local x, y, z = Spring.GetUnitPosition(obj.unitID)
			if x then
				obj.xyz = { x, y, z }
			end
		end
	end
	return string.format("{format=%d,frame=%d,state=%q}", FORMAT, Spring.GetGameFrame(), State.Serialize())
end

-- Makes the unit for an object and binds them. Returns false if the engine would not.
local function Respawn(obj)
	local x, y, z = obj.xyz[1], obj.xyz[2], obj.xyz[3]
	local site = obj.buildSite and not obj.finished and true or false
	local unitID = Spring.CreateUnit(obj.defName, x, y, z, obj.facing or 0, 0, site)
	if not unitID then
		return false
	end
	State.Bind(obj, unitID)
	if site and obj.buildTime and obj.buildTime > 0 then
		Spring.SetUnitHealth(unitID, { build = math.max(1 - obj.buildLeft / obj.buildTime, 0) })
	end
	if obj.type == "worker" then
		Spring.SetUnitTooltip(unitID, obj.name)
	end
	return true
end

-- Replaces the game with the one in text. The old game's units go only once the new state
-- has been read, so a bad file changes nothing.
function SaveLoad.Restore(text)
	local file, err = State.ParseTable(text)
	if not file then
		return nil, "cannot read the save: " .. tostring(err)
	end
	if file.format ~= FORMAT or type(file.state) ~= "string" then
		return nil, "not a save this game knows (format " .. tostring(file.format) .. ")"
	end

	local old = {}
	State.ForEach(function(obj)
		if obj.unitID then old[#old + 1] = obj.unitID end
	end)

	local ok, reason = State.Deserialize(file.state)
	if not ok then
		return nil, reason
	end

	-- the old game is gone: its delayed calls name its units and objects
	GG.Delay.Clear()

	-- (Deserialize has forgotten which unit was whose, so the gadgets ignore these deaths.)
	local function DestroyOld()
		for _, unitID in ipairs(Sorted(old)) do
			if Spring.ValidUnitID(unitID) then
				Spring.DestroyUnit(unitID, false, true)
			end
		end
		old = {}
	end

	local failed = {}
	local objects = Objects()
	local needed = 0
	for _, obj in ipairs(objects) do
		if type(obj.defName) == "string" and obj.defName ~= "" and obj.xyz then needed = needed + 1 end
	end
	-- Normally the old units go only after the new ones stand, so the team is never without
	-- units (a game end rule that counts them would fire). But both sets at once may not fit
	-- under the team's unit limit, and then the engine would refuse some of the new ones.
	if Spring.GetTeamUnitCount(0) + needed > Spring.GetTeamMaxUnits(0) then
		Spring.Echo("[industry] load: too many units to have both games at once, clearing the old one first")
		DestroyOld()
	end

	for _, obj in ipairs(objects) do
		obj.incoming, obj.outgoing = nil, nil -- see the notes at the top
		if type(obj.defName) == "string" and obj.defName ~= "" and obj.xyz then
			if not Respawn(obj) then
				failed[#failed + 1] = obj.oid
			end
		end
	end

	DestroyOld()

	-- with every unit back: what each object shows, and what it must set on its unit
	for _, obj in ipairs(objects) do
		if obj.unitID then
			local goods = {}
			for name in pairs(obj.resources or {}) do goods[#goods + 1] = name end
			for _, name in ipairs(Sorted(goods)) do
				SendToUnsynced("SetUnitResourceEvent", obj.unitID, name, obj.resources[name])
			end
			obj:SendInfo()
			if obj.OnLoad then obj:OnLoad() end
		end
	end

	SaveLoad.loaded = true
	resumePending = true
	local report = { frame = file.frame, objects = #objects, failed = failed }
	if #failed > 0 then
		Spring.Echo("[industry] load: the engine would not make the units for objects " .. table.concat(failed, ", "))
	end
	return true, report
end

function SaveLoad.Quick(slot)
	local text = SaveLoad.Capture()
	SaveLoad.slots[slot or "quick"] = text
	return #text
end

function SaveLoad.QuickLoad(slot)
	local text = SaveLoad.slots[slot or "quick"]
	if not text then
		return nil, "nothing saved in '" .. (slot or "quick") .. "'"
	end
	return SaveLoad.Restore(text)
end

function gadget:GameFrame(n)
	if not resumePending then return end
	resumePending = false
	local tasks = {}
	State.ForEach(function(obj)
		if obj.type == "task" then tasks[#tasks + 1] = obj end
	end)
	table.sort(tasks, function(a, b) return a.oid < b.oid end)
	for _, task in ipairs(tasks) do
		task:Resume()
	end
end

-- The engine's own /save and /loadgame ------------------------------------------------
-- Not yet tried in the engine: if /save prints nothing, the callin is not reaching here.

function gadget:Save(zip)
	local text = SaveLoad.Capture()
	zip:open("industry.lua")
	zip:write(text)
	Spring.Echo("[industry] saved " .. #text .. " bytes")
end

function gadget:Load(zip)
	zip:open("industry.lua")
	local text = zip:read("*all")
	local ok, result = SaveLoad.Restore(text)
	if ok then
		Spring.Echo("[industry] loaded " .. result.objects .. " objects")
	else
		Spring.Echo("[industry] load failed: " .. tostring(result))
	end
end
