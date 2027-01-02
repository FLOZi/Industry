function gadget:GetInfo()
	return {
		name = "Save and Load",
		desc = "Saves the game state, and puts the world back together from it: GG.SaveLoad, plus the engine's /save and loading of .ssf files",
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
--     Trips that were under way start over, so what they had promised is let go. Folk who had
--     picked up their load still have it, and go on from there (cmd_deliver.lua).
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
-- The engine's /save <name> (a .ssf) does NOT come through here: the engine keeps all of synced Lua as it is, and calls
-- neither gadget:Save nor gadget:Load. Only its /luasave (a .slsf) does. What a .ssf leaves out is in Docs/ROADMAP.md, Phase 5.
--------------------------------------------------------------------------------

if not gadgetHandler:IsSyncedCode() then
	-- UNSYNCED: pass the synced side's results on to the save panel widget (gui_save_load.lua)
	local function HandleSaveFile(_, name, text)
		if Script.LuaUI("IndustrySaveFileUI") then
			Script.LuaUI.IndustrySaveFileUI(name, text)
		end
	end
	local function HandleLoadResult(_, ok, message)
		if Script.LuaUI("IndustryLoadResultUI") then
			Script.LuaUI.IndustryLoadResultUI(ok, message)
		end
	end
	function gadget:Initialize()
		gadgetHandler:AddSyncAction("IndustrySaveFile", HandleSaveFile)
		gadgetHandler:AddSyncAction("IndustryLoadResult", HandleLoadResult)
	end
	return
end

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
			if obj._station then -- inside a building: where they will step out to
				x, z = obj:StepsOutAt()
				y = Spring.GetGroundHeight(x, z)
			end
			if x then
				obj.xyz = { x, y, z }
			end
		end
	end
	-- the road spike's polylines (spike_roads.lua): the engine does not keep the typemap, so they are painted again on a load
	local roads = GG.Roads and GG.Roads.Serialize() or ""
	local geology = GG.Geology and GG.Geology.Serialize() or "" -- where the town began: what is in the ground goes by that
	return string.format("{format=%d,frame=%d,state=%q,roads=%q,geology=%q}", FORMAT, Spring.GetGameFrame(), State.Serialize(), roads, geology)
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
	-- A finished building must stand finished. If the engine hands it back as a building site
	-- (it has done, when units were made while a save was loading), its commands are all off and
	-- the panel shows it "under construction": complete it, and say so.
	if not site and Spring.GetUnitIsBeingBuilt and Spring.GetUnitIsBeingBuilt(unitID) then
		SaveLoad.completed = (SaveLoad.completed or 0) + 1 -- (reported once, after the load)
		Spring.SetUnitHealth(unitID, { build = 1 })
	end
	if site and obj.buildTime and obj.buildTime > 0 then
		Spring.SetUnitHealth(unitID, { build = math.max(1 - obj.buildLeft / obj.buildTime, 0) })
	end
	return true
end

-- Tells the UI what each unit holds and shows (the info panel and build menu read it from the
-- widget, which only hears it as it changes). The engine loads a save before the widgets are
-- listening, so what Restore sent then is lost: the widget asks again when it starts ("indresync").
function SaveLoad.Resend()
	if GG.Fields then GG.Fields.Afresh() end
	if GG.Sites then GG.Sites.Afresh() end
	if GG.ClayPits then GG.ClayPits.Afresh() end
	if GG.Roads and GG.Roads.Afresh then GG.Roads.Afresh() end -- the road tool's drawing (cmd_roads.lua): sent again
	for _, obj in ipairs(Objects()) do
		if obj.unitID then
			local goods = {}
			for name in pairs(obj.resources or {}) do goods[#goods + 1] = name end
			for _, name in ipairs(Sorted(goods)) do
				SendToUnsynced("SetUnitResourceEvent", obj.unitID, name, obj.resources[name])
			end
			obj:SendInfo()
			-- the engine's own save leaves tooltips out, and a person's name is read from theirs
			if obj.Tooltip then Spring.SetUnitTooltip(obj.unitID, obj:Tooltip()) end
			if obj.ShowLoad then obj:ShowLoad() end -- what folk are seen to carry: gfx_carried.lua
			obj:ShowSite(true) -- the outlines and ground plates of building sites: gfx_sites.lua
		end
	end
end

-- Replaces the game with the one in text. The old game's units go only once the new state
-- has been read, so a bad file changes nothing.
function SaveLoad.Restore(text)
	SaveLoad.completed = nil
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
	-- and its roads: put the typemap back, then paint the saved ones (none, from an older save)
	if GG.Roads then GG.Roads.Load(file.roads) end
	if GG.Geology then GG.Geology.Load(file.geology) end

	-- The old units go first, so both games never count against the team's unit limit.
	-- (Deserialize has forgotten which unit was whose, so the gadgets ignore these deaths.)
	for _, unitID in ipairs(Sorted(old)) do
		if Spring.ValidUnitID(unitID) then
			Spring.DestroyUnit(unitID, false, true)
		end
	end

	if GG.GroundPads then GG.GroundPads.Apply() end -- (before the buildings are put on them)

	local failed = {}
	local objects = Objects()
	for _, obj in ipairs(objects) do
		obj.incoming, obj.outgoing = nil, nil -- see the notes at the top
		if obj.costs and obj.needs then -- (needs leaves out what was on its way to the site)
			obj.needs = {}
			for goods, amount in pairs(obj.costs) do obj.needs[goods] = amount end
		end
		if type(obj.defName) == "string" and obj.defName ~= "" and obj.xyz then
			if not Respawn(obj) then
				failed[#failed + 1] = obj.oid
			end
		end
	end

	if SaveLoad.completed then
		Spring.Echo("[industry] load: " .. SaveLoad.completed .. " finished units came back as building sites, and were completed")
		SaveLoad.completed = nil
	end

	-- with every unit back: what each object shows, and what it must set on its unit
	SaveLoad.Resend()
	for _, obj in ipairs(objects) do
		if obj.unitID and obj.OnLoad then obj:OnLoad() end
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

-- The save panel's saves, kept as files by the widget -----------------------------------
-- Save:  the widget sends  "indsave <name>";  we answer with the text for it to write.
-- Load:  the widget sends the file as  "indload <name> <i> <n> <hex>"  chunks (a chat message
--        can't be that long, and hex keeps any byte safe in one); when the last arrives we
--        Restore it. Loading this way needs no restart of the engine.

local PREFIX_SAVE, PREFIX_LOAD = "indsave ", "indload "
local incoming = nil -- { name, n, got, parts } while a load is arriving

local function ValidName(name)
	return type(name) == "string" and name:match("^[%w_%-]+$") ~= nil
end

local function Unhex(hex)
	return (hex:gsub("%x%x", function(h) return string.char(tonumber(h, 16)) end))
end

function gadget:RecvLuaMsg(msg, playerID)
	if msg == "indresync" then
		SaveLoad.Resend()
		return true
	elseif msg:sub(1, #PREFIX_SAVE) == PREFIX_SAVE then
		local name = msg:sub(#PREFIX_SAVE + 1)
		if not ValidName(name) then return true end
		local text = SaveLoad.Capture()
		SendToUnsynced("IndustrySaveFile", name, text)
		return true
	elseif msg:sub(1, #PREFIX_LOAD) == PREFIX_LOAD then
		local name, i, n, hex = msg:sub(#PREFIX_LOAD + 1):match("^([%w_%-]+) (%d+) (%d+) (%x*)$")
		i, n = tonumber(i), tonumber(n)
		if not (name and i and n and n >= 1 and i >= 1 and i <= n) then
			SendToUnsynced("IndustryLoadResult", false, "bad load message")
			return true
		end
		if i == 1 then
			incoming = { name = name, n = n, got = 0, parts = {} }
		end
		if not incoming or incoming.name ~= name or incoming.n ~= n or incoming.got + 1 ~= i then
			incoming = nil
			SendToUnsynced("IndustryLoadResult", false, "the save arrived out of order")
			return true
		end
		incoming.got = i
		incoming.parts[i] = hex
		if i == n then
			local text = Unhex(table.concat(incoming.parts))
			incoming = nil
			local ok, result = SaveLoad.Restore(text)
			if ok then
				SendToUnsynced("IndustryLoadResult", true, "Loaded '" .. name .. "'")
			else
				SendToUnsynced("IndustryLoadResult", false, "Could not load '" .. name .. "': " .. tostring(result))
			end
		end
		return true
	end
	return false
end

-- The engine's /luasave, and loading what it makes ----------------------------------------------
-- Not yet tried in the engine. (/save doesn't call these: see the top.)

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
