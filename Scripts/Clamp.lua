-- The brick clamp, and the kiln: bricks are stacked in it, it is lit and burns with nobody there, and then is opened.
-- Pieces: base; the building stages; dried1, dried2... and red1, red2..., the same places in the stack, a brick for each in store, before and
-- after they are fired; pile1, pile2..., red ones set down beside it when there is no room in the stack; faggot1...; burning, its covering of
-- old bricks and daub, and fire, what is seen in its fire-holes (the kiln's: the clamp's are in its covering); and smoke1..., where smoke comes from.
include "Building.lua"
include "Piles.lua"

local PUFF = 200 -- ms between puffs, give or take a little
local EVERY = 1000 -- ms between looks at the stock

local function All(name)
	local list = {}
	while piece(name .. (#list + 1)) do list[#list + 1] = piece(name .. (#list + 1)) end
	return list
end
local dried, red, pile, mouths = All("dried"), All("red"), All("pile"), All("smoke")
local covering, fire = piece("burning"), piece("fire")
local inPile = table.unserialize(unitDef.customParams.stores).bricks / #pile -- bricks for each piece of it

local faggots = {}
for i = 1, #All("faggot") do faggots[i] = i end
local piles = Piles{ firewood = { name = "faggot", from = faggots } }

local burning = false
local seen = {} -- seen[piece] = it is shown

local function See(p, on)
	on = on and true or false
	if seen[p] == on then return end
	seen[p] = on
	if on then Show(p) else Hide(p) end
end

-- New bricks go in from the bottom, and those that are fired are on top of them till they are taken, or set down beside it
local function Stack()
	local building = GG.GetObjectFromID(unitID)
	if not building then return end
	local new, done = building:Stock("driedbricks"), building:Stock("bricks")
	local left = burning and 0 or math.min(done, math.max(#dried - new, 0))
	for i = 1, #dried do
		See(dried[i], not burning and i <= new)
		See(red[i], not burning and i > new and i <= new + left)
	end
	for i = 1, #pile do See(pile[i], done - left > (i - 1) * inPile) end
end

local function Smoke()
	while burning do
		local x, y, z = Spring.GetUnitPiecePosDir(unitID, mouths[math.random(#mouths)])
		Spring.SpawnCEG("chimney_smoke", x, y, z)
		Sleep(PUFF + math.random(0, 150))
	end
end

-- Called by production_works_bricks.lua every tick
function SetWorking(on)
	if on == burning then return end
	burning = on
	See(covering, on)
	if fire then See(fire, on) end
	Stack()
	if on then StartThread(Smoke) end
end

local CreateBuilding = script.Create
function script.Create()
	piles.Hide()
	for _, list in ipairs({ dried, red, pile, { covering } }) do
		for _, p in ipairs(list) do See(p, false) end
	end
	if fire then See(fire, false) end
	CreateBuilding()
	StartThread(piles.Watch)
	while true do
		Stack()
		Sleep(EVERY)
	end
end
