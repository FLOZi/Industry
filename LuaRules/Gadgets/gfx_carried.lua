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
--   FolkCarry  unitID, name, amount, cart   from Worker.ShowLoad: name is in carried.lua, or nil for empty hands. cart: they have
--                                           the hand cart, and name is what is in it, if anything is
-- What is pushed (carts.lua) is drawn in the unit's own space and not at a piece. It is tipped about their hands so that
-- its wheel is on the ground, and the wheel turns as far as they have gone.
-- LuaRules/Includes/shapes.lua draws them.
--------------------------------------------------------------------------------

local THINGS = VFS.Include("LuaRules/Configs/carried.lua")
local MODELS = VFS.Include("LuaRules/Configs/carried_models.lua")
local Shapes = VFS.Include("LuaRules/Includes/shapes.lua", nil, VFS.ZIP)

local CARTS = VFS.Include("LuaRules/Configs/carts.lua")
local BESIDE_X, BESIDE_Z = 6.5, -7 -- elmos to their left, and behind: where a barrow is set down (the spade is swung that way)
local JUMP = 30 -- elmos between two drawings: they were put there, and did not walk

-- carrying[unitID] = { piece = number, shapes = { names in MODELS }, cart = one of CARTS, beside = another,
-- x, z = where they were when it was last drawn, rolled = degrees its wheel has turned }
local carrying = {}
local drawer

-- The names of the shapes to draw for this many of something
local function Names(thing, amount, each)
	local names = {}
	for _, name in ipairs(thing.models) do names[#names + 1] = name end
	each = each or thing.each
	if each then
		for i = 1, amount do
			local name = each .. "_" .. i
			if not MODELS[name] then break end -- (as many as there is room for)
			names[#names + 1] = name
		end
	end
	return names
end

local function FolkCarry(_, unitID, name, amount, cart)
	local thing = name and THINGS[name]
	local each
	if cart then
		thing = THINGS.handcart
		each = name and thing.loads[name]
	end
	if not thing or not Spring.ValidUnitID(unitID) then
		carrying[unitID] = nil
		return
	end
	local piece = Spring.GetUnitPieceMap(unitID)[thing.at]
	local before = carrying[unitID]
	carrying[unitID] = piece and { piece = piece, shapes = Names(thing, amount or 1, each), cart = thing.cart and CARTS[thing.cart],
		beside = thing.beside and CARTS[thing.beside], rolled = before and before.rolled or 0, x = before and before.x, z = before and before.z }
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

local function DrawWheel(cart, rolled)
	gl.Translate(0, cart.axle.y, cart.axle.z)
	gl.Rotate(rolled, 1, 0, 0)
	drawer:Draw(cart.wheel)
end

-- Where a place in their space is in the world: to their left, and in front. Returns how far it is below the ground too
local function Place(unitID, left, front)
	local x, y, z = Spring.GetUnitViewPosition(unitID)
	local f, _, r = Spring.GetUnitVectors(unitID) -- (r: to their right)
	x, y, z = x + f[1] * front - r[1] * left, y + f[2] * front - r[2] * left, z + f[3] * front - r[3] * left
	return x, z, Spring.GetGroundHeight(x, z) - y, f
end

local function DrawCart(unitID, load)
	local cart = load.cart
	local axle, hands = cart.axle, cart.hands
	local x, z, rise, f = Place(unitID, 0, axle.z)
	if load.x then
		local gone = (x - load.x) * f[1] + (z - load.z) * f[3]
		if math.abs(gone) < JUMP then load.rolled = (load.rolled + math.deg(gone / cart.radius)) % 360 end
	end
	load.x, load.z = x, z
	gl.Translate(0, hands.y, hands.z)
	gl.Rotate(-math.deg(math.atan2(rise, axle.z - hands.z)), 1, 0, 0)
	gl.Translate(0, -hands.y, -hands.z)
	drawer:Draw(cart.body)
	for _, name in ipairs(load.shapes) do drawer:Draw(name) end
	DrawWheel(cart, load.rolled)
end

local function DrawBeside(unitID, load)
	local cart = load.beside
	local axle = cart.axle
	local _, _, rise = Place(unitID, BESIDE_X, BESIDE_Z + axle.z)
	gl.PushMatrix()
	gl.UnitMultMatrix(unitID)
	gl.Translate(BESIDE_X, rise, BESIDE_Z)
	gl.PushMatrix()
	gl.Translate(0, axle.y, axle.z)
	gl.Rotate(cart.rest, 1, 0, 0) -- on its legs
	gl.Translate(0, -axle.y, -axle.z)
	drawer:Draw(cart.body)
	gl.PopMatrix()
	DrawWheel(cart, load.rolled)
	gl.PopMatrix()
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
			if load.cart then
				DrawCart(unitID, load)
			else
				gl.UnitPieceMultMatrix(unitID, load.piece)
				for _, name in ipairs(load.shapes) do drawer:Draw(name) end
			end
			gl.PopMatrix()
			if load.beside then DrawBeside(unitID, load) end
		end
	end
	if drawing then drawer:End() end
end
