-- The drying yard: a place on its shelves for each of the bricks it holds, wet and dry together. Pieces: base; the building stages 1 to 4;
-- and for each place formed1, formed2... (wet: dark) and dried1, dried2... (pale). Each brick dries where it was put.
include "Building.lua"

local EVERY = 1000 -- ms between looks at the stock
local wetPieces, dryPieces = {}, {}
while piece("formed" .. (#wetPieces + 1)) do
	local i = #wetPieces + 1
	wetPieces[i], dryPieces[i] = piece("formed" .. i), piece("dried" .. i)
end

local places = {} -- places[i] = nil, "wet" or "dry"
local order = {} -- order[i] = when it came, for the wet ones: those that came first are dry first
local came = 0
local counts = { wet = 0, dry = 0 }

local function Set(i, state)
	if places[i] then
		Hide(places[i] == "wet" and wetPieces[i] or dryPieces[i])
		counts[places[i]] = counts[places[i]] - 1
	end
	places[i] = state
	if state then
		Show(state == "wet" and wetPieces[i] or dryPieces[i])
		counts[state] = counts[state] + 1
	end
end

-- The first place that is empty; or of those in this state the one that came first
local function Empty()
	for i = 1, #wetPieces do if not places[i] then return i end end
end
local function Oldest(state)
	local best
	for i = 1, #wetPieces do
		if places[i] == state and (not best or order[i] < order[best]) then best = i end
	end
	return best
end

-- Called with what is in store
local function Lay(wet, dry)
	while counts.dry > dry do Set(Oldest("dry"), nil) end -- taken to be fired
	while counts.dry < dry and counts.wet > wet do Set(Oldest("wet"), "dry") end -- dried where they were
	while counts.wet > wet do Set(Oldest("wet"), nil) end
	for state, amount in pairs({ dry = dry, wet = wet }) do
		while counts[state] < amount do
			local i = Empty()
			if not i then return end
			came = came + 1
			order[i] = state == "dry" and came - 1e6 or came -- (after a load: dry ones have been here longest)
			Set(i, state)
		end
	end
end

local CreateBuilding = script.Create
function script.Create()
	for i = 1, #wetPieces do Hide(wetPieces[i]) Hide(dryPieces[i]) end
	CreateBuilding()
	while true do
		local building = GG.GetObjectFromID(unitID)
		if building then Lay(building:Stock("formedbricks"), building:Stock("driedbricks")) end
		Sleep(EVERY)
	end
end
