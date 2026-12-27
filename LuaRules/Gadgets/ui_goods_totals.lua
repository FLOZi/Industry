function gadget:GetInfo()
	return {
		name = "Goods totals",
		desc = "Tells the UI how much of each goods the town has in store",
		author = "FLOZi",
		date = "27 December 2026",
		license = "GNU GPL v2",
		layer = 0,
		enabled = true
	}
end

if (gadgetHandler:IsSyncedCode()) then
--SYNCED

-- The town's stock of a goods is what is held in its finished buildings (yard, warehouses,
-- producers, fields...). Goods being carried and materials already delivered to a building
-- site are not counted: they are on their way somewhere.
--
-- Sent as "bricks=20;timber=45;..." for every goods (zero too), when it changes and every
-- RESEND_FRAMES in any case, so that a UI loaded later catches up.

local State = GG.State
local CHECK_FRAMES = 30
local RESEND_FRAMES = 300

local last

local function Totals()
	local totals = {}
	for _, goods in ipairs(GG.Goods.List()) do totals[goods] = 0 end
	State.ForEach(function(o)
		if o.type ~= "worker" and o.finished and o.resources then
			for goods, amount in pairs(o.resources) do
				if totals[goods] then totals[goods] = totals[goods] + amount end
			end
		end
	end)
	return totals
end

GG.GoodsTotals = Totals

local function Encode(totals)
	local parts = {}
	for _, goods in ipairs(GG.Goods.List()) do
		parts[#parts + 1] = goods .. "=" .. totals[goods]
	end
	return table.concat(parts, ";")
end

function gadget:GameFrame(n)
	if n % CHECK_FRAMES ~= 0 then return end
	local text = Encode(Totals())
	if text ~= last or n % RESEND_FRAMES == 0 then
		last = text
		SendToUnsynced("SetGoodsTotalsEvent", text)
	end
end

else
-- UNSYNCED

local function HandleSetGoodsTotalsEvent(cmd, text)
	if Script.LuaUI("SetGoodsTotalsUIEvent") then
		Script.LuaUI.SetGoodsTotalsUIEvent(text)
	end
end

function gadget:Initialize()
	gadgetHandler:AddSyncAction("SetGoodsTotalsEvent", HandleSetGoodsTotalsEvent)
end

function gadget:Shutdown()
	gadgetHandler:RemoveSyncAction("SetGoodsTotalsEvent")
end

end
