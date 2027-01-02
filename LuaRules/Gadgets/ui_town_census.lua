function gadget:GetInfo()
	return {
		name = "Town census",
		desc = "Tells the UI how many folk the town has, the free beds and jobs, and who works where",
		author = "Industry",
		date = "28 December 2026",
		license = "GNU GPL v2",
		layer = 0,
		enabled = true
	}
end

if (gadgetHandler:IsSyncedCode()) then
--SYNCED

-- NOTE: named to load after settlement_arrivals.lua, whose census it reports.
--
-- Sent as "folk=12;beds=0;filled=11;empty=1;jobless=0;homeless=0|cottage=3;mill=2;..." when it
-- changes and every RESEND_FRAMES in any case, so that a UI loaded later catches up. After the
-- bar: how many folk are assigned to each kind of building, by unitdef name.
--   folk     everyone in the town
--   beds     free places in finished homes
--   filled   folk who have a workplace (a housekeeper's is her home)
--   empty    every other place there is: in finished workplaces, the yard and those that are switched off
--            (priority 0) included, and for a housekeeper in each home. So filled and empty are all the
--            jobs in town. (Not all of them draw newcomers: see settlement_arrivals.lua)

local State = GG.State
local CHECK_FRAMES = 30
local RESEND_FRAMES = 300

local last

local function Report()
	local c = GG.Arrivals.Census()
	local folk, filled, empty = 0, 0, 0
	local byBuilding = {}
	State.ForEach(function(o)
		if o.type == "worker" and o.unitID then
			folk = folk + 1
			local building = o.workplaceOid and State.Get(o.workplaceOid)
			if building then
				filled = filled + 1
				byBuilding[building.defName] = (byBuilding[building.defName] or 0) + 1
			end
		elseif o.type == "works" then
			local count, places = o:Staff()
			empty = empty + places - count
		elseif o.type == "home" and o.finished and o.unitID then
			empty = empty + o:Vacancies() -- (its housekeeper)
		end
	end)
	-- jobless as Fill now counts them (homed, no workplace, no errand), not the pull's raw count
	local free = GG.Labour and GG.Labour.Jobless() or {}
	local names = {}
	for name in pairs(byBuilding) do names[#names + 1] = name end
	table.sort(names)
	local jobs = {}
	for _, name in ipairs(names) do jobs[#jobs + 1] = name .. "=" .. byBuilding[name] end
	return string.format("folk=%d;beds=%d;filled=%d;empty=%d;jobless=%d;homeless=%d|%s",
		folk, c.beds, filled, empty, #free, c.homeless, table.concat(jobs, ";"))
end

GG.TownReport = Report

function gadget:GameFrame(n)
	if n % CHECK_FRAMES ~= 0 then return end
	local text = Report()
	if text ~= last or n % RESEND_FRAMES == 0 then
		last = text
		SendToUnsynced("SetTownCensusEvent", text)
	end
end

else
-- UNSYNCED

local function HandleSetTownCensusEvent(cmd, text)
	if Script.LuaUI("SetTownCensusUIEvent") then
		Script.LuaUI.SetTownCensusUIEvent(text)
	end
end

function gadget:Initialize()
	gadgetHandler:AddSyncAction("SetTownCensusEvent", HandleSetTownCensusEvent)
end

function gadget:Shutdown()
	gadgetHandler:RemoveSyncAction("SetTownCensusEvent")
end

end
