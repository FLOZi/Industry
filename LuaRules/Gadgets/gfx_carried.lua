function gadget:GetInfo()
	return {
		name = "Carried things",
		desc = "Draws what folk carry, on a piece of their model",
		author = "FLOZi",
		date = "29 December 2026",
		license = "GNU GPL v2",
		layer = 0,
		enabled = true
	}
end

if (gadgetHandler:IsSyncedCode()) then
	return false
end
--UNSYNCED

--------------------------------------------------------------------------------
-- There are no units or features for these, and nothing of them in the models of folk: they are shapes
-- in LuaRules/Configs/carried_models.lua, all on one picture. LuaRules/Configs/carried.lua says which are drawn
-- for what, and at which piece. Tools can be shown in the same way.
--   FolkCarry  unitID, name, amount   from Worker.ShowLoad: name is in carried.lua, or nil for empty hands
-- LuaRules/Includes/shapes.lua draws them.
--------------------------------------------------------------------------------

local THINGS = VFS.Include("LuaRules/Configs/carried.lua")
local MODELS = VFS.Include("LuaRules/Configs/carried_models.lua")
local Shapes = VFS.Include("LuaRules/Includes/shapes.lua", nil, VFS.ZIP)

local carrying = {} -- carrying[unitID] = { piece = number, shapes = { names in MODELS } }
local drawer

-- The names of the shapes to draw for this many of something
local function Names(thing, amount)
	local names = {}
	for _, name in ipairs(thing.models) do names[#names + 1] = name end
	if thing.each then
		for i = 1, amount do
			local name = thing.each .. "_" .. i
			if not MODELS[name] then break end -- (as many as there is room for)
			names[#names + 1] = name
		end
	end
	return names
end

local function FolkCarry(_, unitID, name, amount)
	local thing = name and THINGS[name]
	if not thing or not Spring.ValidUnitID(unitID) then
		carrying[unitID] = nil
		return
	end
	local piece = Spring.GetUnitPieceMap(unitID)[thing.at]
	carrying[unitID] = piece and { piece = piece, shapes = Names(thing, amount or 1) }
end

function gadget:Initialize()
	gadgetHandler:AddSyncAction("FolkCarry", FolkCarry)
	drawer = Shapes.New(MODELS, "unittextures/carried.png", "carried")
end

function gadget:Shutdown()
	gadgetHandler:RemoveSyncAction("FolkCarry")
	drawer:Delete()
end

function gadget:UnitDestroyed(unitID)
	carrying[unitID] = nil
end

function gadget:DrawWorld()
	local drawing = false
	for unitID, load in pairs(carrying) do
		if Spring.IsUnitInView(unitID) and not Spring.IsUnitIcon(unitID) then
			if not drawing then
				drawing = true
				drawer:Begin()
			end
			gl.PushMatrix()
			gl.UnitMultMatrix(unitID)
			gl.UnitPieceMultMatrix(unitID, load.piece)
			for _, name in ipairs(load.shapes) do drawer:Draw(name) end
			gl.PopMatrix()
		end
	end
	if drawing then drawer:End() end
end
