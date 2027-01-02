
function ResourceGain(resource, amount)
	--Spring.Echo("Hey, I gained", resource, amount)
end

local costs = table.unserialize(unitDef.customParams.costs)
local pCents = {}
pCents.stone = 0
pCents.bricks = 0
pCents.timber = 0
local stage = 1

-- The pieces named 1, 2, 3... appear in turn as it is built. Any others are always there.
-- TODO: read & cache in lushelper
local parts = {}
while piece(tostring(#parts + 1)) do
	parts[#parts + 1] = piece(tostring(#parts + 1))
end
local numParts = #parts

local function ShowStages(built) -- 0 to 1
	while parts[stage] and built >= stage/numParts do
		Show(parts[stage])
		stage = stage + 1
	end
	if OnStage then OnStage(stage - 1) end -- (Options.lua, if it has any)
end

function AddUnitBuildProgress(toAdd)
	local curr = select(5, Spring.GetUnitHealth(unitID)) * 100
	curr = curr + (toAdd or 1)
	-- many small steps may not add up to quite all of it, and then it would never be finished
	if curr > 99.9 and curr < 100 then curr = 100 end
	--Spring.Echo("My current buildprogress", curr, curr/100, stage/numParts, stage)
	Spring.SetUnitHealth(unitID, {build = curr/100})
	ShowStages(curr/100)
end


function ConstructGain(resource, amountRequired)
	pCents[resource] = 1 - amountRequired/costs[resource]
end

-- For a building too small to go up in stages: until it is built only the marker (a peg in the
-- ground) is seen, and then only the pieces. Call it first thing in script.Create.
function AppearWhenBuilt(marker, ...)
	local pieces = {...}
	local function IsBuilt()
		return select(5, Spring.GetUnitHealth(unitID)) >= 1
	end
	if IsBuilt() then
		Hide(marker)
		return
	end
	for _, p in ipairs(pieces) do Hide(p) end
	StartThread(function()
		while not IsBuilt() do Sleep(100) end
		Hide(marker)
		for _, p in ipairs(pieces) do Show(p) end
	end)
end

--[[local function Cheat()
	while select(5, Spring.GetUnitHealth(unitID)) < 1 do 
		Spring.Echo("Cheat!")
		--GG.Resources.ConstructUnitResource(unitID, nil, "bricks", 2)
		--GG.Resources.ConstructUnitResource(unitID, nil, "timber", 1)
		AddUnitBuildProgress(unitID, 10)
		Sleep(2000)
	end
end]]

--[[local function BuildUp()
	local stage = 1
	while select(5, Spring.GetUnitHealth(unitID)) < 1 do -- build percent left
		local buildProgress = select(5, Spring.GetUnitHealth(unitID))
		if buildProgress > stage/numParts then
			Show(piece(tostring(stage)))
			stage = stage + 1
		end
		--Spring.Echo("My buildprogress is", buildProgress)
		Sleep(500)
	end
	-- for cheated units, force everything to be visible TODO: remove this depending on final model hiearchy and 'scaffolds'
	for i = 1, numParts do
		Show(piece(tostring(i)))
	end
end]]

function script.Create()
	Sleep(32)
	local buildProgress = select(5, Spring.GetUnitHealth(unitID))
	--Spring.Echo("BP", buildProgress)
	local isSite = buildProgress < 1
	if isSite then
		for i = 1, numParts do
			local j = piece(tostring(i))
			Hide(j)
		end
		ShowStages(buildProgress) -- a loaded game may have it half built already
	elseif OnStage then
		OnStage(numParts)
	end
	--StartThread(BuildUp)
	if unitDef.name == "log_buildersyard" and not unitDef.customParams.walled then -- (see Units/Logistical.lua)
		Spring.SetUnitBlocking(unitID, false, false)
	end
	-- One that is created finished must stay so: the engine fades a building's ground plate by
	-- its build progress. The yard has always been left at 1%, and still is.
	if unitDef.name == "log_buildersyard" then
		Spring.SetUnitHealth(unitID, {build = 1/100})
	elseif isSite and not unitDef.name:find("field") then
		Spring.SetUnitHealth(unitID, {build = math.max(buildProgress, 1/100)}) -- prevent decay
	end
	--StartThread(Cheat)
end